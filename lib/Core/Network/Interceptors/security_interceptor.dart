import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';

/// Interceptor to automatically attach secure device identifiers to every
/// outgoing request.
class SecurityInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    try {
      final deviceData = await HardwareService.getDeviceSnapshot();

      options.headers['X-Device-ID'] = deviceData.deviceId;
      options.headers['X-Device-Fingerprint'] = deviceData.fingerprint;
      options.headers['X-Device-Model'] = deviceData.model;
      options.headers['X-App-Version'] = deviceData.appVersion;

      if (kDebugMode) {
        debugPrint('[Security] Device headers attached');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('SecurityInterceptor Error: $e');
    }

    return handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode &&
        (err.response?.statusCode == 403 || err.response?.statusCode == 426)) {
      debugPrint(
        '[Security] HTTP ${err.response?.statusCode}: ${_extractDetail(err)}',
      );
    }
    return handler.next(err);
  }

  String? _extractDetail(DioException err) {
    try {
      final data = err.response?.data;
      if (data is Map) {
        return data['message'] as String? ?? data['detail'] as String?;
      }
      if (data is String) {
        return data;
      }
    } catch (_) {}
    return err.message;
  }
}
