import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'Interceptors/security_interceptor.dart';
import 'Interceptors/auth_interceptor.dart';
import 'certificate_pinning.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient({String? customBaseUrl}) {
    _instance._init(customBaseUrl: customBaseUrl);
    return _instance;
  }
  ApiClient._internal();

  static const _defaultBaseUrl = 'http://192.168.0.106:8000';

  String _baseUrl = '';
  String get baseUrl => _baseUrl;

  late final Dio dio;

  void _init({String? customBaseUrl}) {
    if (_baseUrl.isNotEmpty) return;

    _baseUrl = customBaseUrl ?? dotenv.env['API_BASE_URL'] ?? _defaultBaseUrl;
    if (kReleaseMode && _baseUrl.startsWith('http://')) {
      _baseUrl = _baseUrl.replaceFirst('http://', 'https://');
    }

    if (kReleaseMode) {
      // A release build without a pinned origin or without a pin would
      // silently disable MITM protection. Refuse to start instead.
      final parsedHost = Uri.tryParse(_baseUrl)?.host.toLowerCase();
      final expectedHost = CertificatePinning.pinnedHost;
      if (!_baseUrl.startsWith('https://') ||
          expectedHost == null ||
          parsedHost != expectedHost ||
          !CertificatePinning.hasPins) {
        throw StateError(
          'Release configuration error: API_BASE_URL must be HTTPS and match '
          'PINNED_API_HOST, and PINNED_CERT_FINGERPRINTS must be set.',
        );
      }
    }

    dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
      ),
    );

    _setupCertPinning();

    dio.interceptors.add(RetryInterceptor(dio));
    dio.interceptors.add(AuthInterceptor(dio));
    dio.interceptors.add(SecurityInterceptor());

    if (kDebugMode) {
      dio.interceptors.add(LogInterceptor(
        requestHeader: false, requestBody: true, responseBody: true, error: true,
      ));
    }
  }

  void _setupCertPinning() {
    try {
      final adapter = dio.httpClientAdapter;
      if (adapter is IOHttpClientAdapter) {
        // Unlike `badCertificateCallback`, `validateCertificate` runs for
        // every TLS handshake, including otherwise-valid public certificates.
        // This is what makes the pin an actual pin rather than a fallback.
        adapter.validateCertificate = CertificatePinning.validate;
        adapter.createHttpClient = CertificatePinning.createHttpClient;
      } else if (kReleaseMode) {
        throw StateError('No certificate-pinning-capable HTTP adapter.');
      }
    } catch (e) {
      if (kReleaseMode) rethrow;
      debugPrint('[CertPinning] Setup skipped ($e)');
    }
  }

  void updateBaseUrl(String newUrl) {
    var effective = newUrl.trim();
    if (effective.isEmpty) return;
    if (kReleaseMode && effective.startsWith('http://')) {
      effective = effective.replaceFirst('http://', 'https://');
    }

    // Never let a runtime setting (or remote config) redirect bearer tokens
    // to a host that is not the certificate-pinned API origin.
    final pinnedHost = CertificatePinning.pinnedHost;
    if (kReleaseMode && pinnedHost != null) {
      final host = Uri.tryParse(effective)?.host.toLowerCase();
      if (host != pinnedHost) {
        throw ArgumentError(
          'API host override is not permitted in release builds.',
        );
      }
    }

    _baseUrl = effective;
    if (dio.options.baseUrl != effective) {
      dio.options.baseUrl = effective;
    }
  }

}


class RetryInterceptor extends Interceptor {
  final Dio _dio;
  static const _maxRetries = 2;

  RetryInterceptor(this._dio);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final retries = err.requestOptions.extra['retry_count'] as int? ?? 0;

    if (retries >= _maxRetries) {
      return handler.next(err);
    }

    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError) {
      if (!kReleaseMode) {
        final rawFallbacks =
            dotenv.env['API_FALLBACK_URL'] ?? 'http://127.0.0.1:8000';
        final candidates = rawFallbacks
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && e != _dio.options.baseUrl);
        final probeDio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 3),
        ));
        try {
          for (final fallback in candidates) {
            try {
              final probe = await probeDio.get('$fallback/api/v1/health');
              final body = probe.data;
              final isHealthy = probe.statusCode == 200 &&
                  body is Map &&
                  body['status'] == 'ok';
              if (isHealthy) {
                ApiClient().updateBaseUrl(fallback);
                err.requestOptions.baseUrl = fallback;
                break;
              }
            } catch (_) {}
          }
        } finally {
          probeDio.close();
        }
      }
      await Future.delayed(Duration(seconds: (retries + 1) * 2));
      err.requestOptions.extra['retry_count'] = retries + 1;
      try {
        final response = await _dio.fetch(err.requestOptions);
        return handler.resolve(response);
      } catch (_) {}
    }
    return handler.next(err);
  }
}
