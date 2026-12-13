import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// TLS certificate pinning shared by the REST client and WebSocket client.
///
/// Pins are SHA-256 fingerprints of the DER-encoded leaf certificate. The
/// pinned host is explicit so a malicious `API_BASE_URL` override cannot
/// silently redirect credentials to an unpinned endpoint.
class CertificatePinning {
  CertificatePinning._();

  static const String _pinsKey = 'PINNED_CERT_FINGERPRINTS';
  static const String _hostKey = 'PINNED_API_HOST';

  static String _env(String key) {
    try {
      return dotenv.env[key] ?? '';
    } catch (_) {
      // dotenv is loaded by main() before any network use. Keep the validator
      // crash-free in tests/background isolates; no pins means no pin check.
      return '';
    }
  }

  static List<String> get _pins {
    final raw = _env(_pinsKey);
    return raw
        .split(',')
        .map(_normalize)
        .where((pin) => pin.length == 64)
        .toList(growable: false);
  }

  static String? get pinnedHost {
    final raw = _env(_hostKey).trim().toLowerCase();
    return raw.isEmpty ? null : raw;
  }

  /// True when the build carries at least one usable SHA-256 pin.
  static bool get hasPins => _pins.isNotEmpty;

  /// True when this build has at least one pin and a host to apply it to.
  static bool get isConfigured => _pins.isNotEmpty && pinnedHost != null;

  static String _normalize(String value) {
    var pin = value.trim().toLowerCase().replaceAll(':', '').replaceAll(' ', '');
    if (pin.startsWith('sha256/')) pin = pin.substring(7);
    return pin;
  }

  /// Called by Dio's [IOHttpClientAdapter.validateCertificate] for every
  /// TLS handshake, after the platform has already validated the chain.
  ///
  /// Returns false for a pinned host on any mismatch. Hosts other than the
  /// configured API host are rejected outright once pinning is configured,
  /// which prevents runtime base-URL redirects from exfiltrating tokens.
  static bool validate(X509Certificate? certificate, String host, int port) {
    final expectedHost = pinnedHost;

    if (expectedHost == null || _pins.isEmpty) {
      // Fail closed in release builds even if called outside ApiClient.
      if (kReleaseMode) {
        debugPrint(
          '[CertPinning] Refusing TLS without PINNED_CERT_FINGERPRINTS in release.',
        );
        return false;
      }
      return true;
    }

    if (host.toLowerCase() != expectedHost) {
      debugPrint('[CertPinning] Rejected unpinned host: $host');
      return false;
    }
    if (certificate == null) return false;

    try {
      final fingerprint = sha256.convert(certificate.der).toString();
      final matched = _pins.contains(fingerprint);
      if (!matched) {
        debugPrint('[CertPinning] Fingerprint mismatch for $host');
        debugPrint('[CertPinning]   Presented: $fingerprint');
      }
      return matched;
    } catch (e) {
      debugPrint('[CertPinning] Validation error: $e');
      return false;
    }
  }

  /// Builds a client for APIs that cannot use Dio's per-handshake validator
  /// (notably `WebSocket.connect(customClient:)`).
  ///
  /// Certificate chains that fail platform trust are never accepted, even if
  /// their fingerprint were pinned: a pin supplements, not replaces, PKI.
  static HttpClient createHttpClient() {
    final client = HttpClient();
    client.badCertificateCallback = (cert, host, port) => false;
    return client;
  }

  static bool _isDebugCleartextAllowed(Uri uri) {
    if (!kDebugMode) return false;
    final h = uri.host.toLowerCase();
    if (h == 'localhost' || h == '127.0.0.1' || h == '10.0.2.2') {
      return true;
    }
    return RegExp(
      r'^(192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+|172\.(1[6-9]|2\d|3[0-1])\.\d+\.\d+)$',
    ).hasMatch(h);
  }

  /// Parses a server-supplied WebSocket path and refuses cross-origin
  /// redirects. A ticket is a bearer credential and must never be sent to a
  /// different host than the pinned API host.
  static String buildWebSocketUrl({
    required String apiBaseUrl,
    required String wsPath,
    required String ticket,
  }) {
    final base = Uri.parse(apiBaseUrl);
    final normalized = wsPath.trim();
    if (normalized.isEmpty) {
      throw const FormatException('Empty WebSocket path');
    }

    final parsed = Uri.tryParse(normalized);
    if (parsed == null) {
      throw const FormatException('Invalid WebSocket path');
    }

    final queryParameters = <String, String>{
      ...parsed.queryParameters,
      if (!parsed.queryParameters.containsKey('ticket')) 'ticket': ticket,
    };

    if (parsed.hasScheme) {
      final expectedHost = pinnedHost ?? base.host.toLowerCase();
      if (parsed.host.toLowerCase() != expectedHost) {
        throw StateError('WebSocket host is not allowed');
      }
      // Cleartext WebSockets are tolerated only for local development.
      final isLocalDebugWs =
          parsed.scheme == 'ws' && _isDebugCleartextAllowed(parsed);
      if (parsed.scheme != 'wss' && !isLocalDebugWs) {
        throw StateError('Insecure WebSocket scheme refused');
      }
      return parsed.replace(queryParameters: queryParameters).toString();
    }

    final path = parsed.path.isEmpty
        ? '/ws'
        : (parsed.path.startsWith('/') ? parsed.path : '/${parsed.path}');
    final targetScheme =
        (base.scheme == 'http' && _isDebugCleartextAllowed(base))
            ? 'ws'
            : 'wss';
    return base
        .replace(
          scheme: targetScheme,
          path: path,
          queryParameters: queryParameters,
          fragment: null,
        )
        .toString();
  }

  /// Connects a WebSocket with pre-handshake TLS certificate pinning.
  ///
  /// For `wss://`, the TLS handshake completes and [validate] checks the leaf
  /// SHA-256 fingerprint and pinned host BEFORE any HTTP upgrade headers
  /// (including the WS ticket or Bearer token) are transmitted.
  static Future<WebSocket> connectPinnedWebSocket(
    String wsUrl, {
    Map<String, dynamic>? headers,
  }) async {
    final uri = Uri.parse(wsUrl);
    if (uri.scheme == 'ws') {
      if (!_isDebugCleartextAllowed(uri)) {
        throw StateError('Insecure WebSocket scheme refused');
      }
      return WebSocket.connect(wsUrl, headers: headers);
    }
    if (uri.scheme != 'wss') {
      throw StateError('Unsupported WebSocket scheme: ${uri.scheme}');
    }

    final port = uri.hasPort ? uri.port : 443;
    final socket = await SecureSocket.connect(
      uri.host,
      port,
      onBadCertificate: (_) => false,
    );

    if (!validate(socket.peerCertificate, uri.host, port)) {
      socket.destroy();
      throw const HandshakeException(
        'TLS certificate pin mismatch for WebSocket.',
      );
    }

    try {
      final rng = Random.secure();
      final keyBytes = List<int>.generate(16, (_) => rng.nextInt(256));
      final wsKey = base64Encode(keyBytes);
      final expectedAccept = base64Encode(
        sha1
            .convert(utf8.encode('${wsKey}258EAFA5-E914-47DA-95CA-C5AB0DC85B11'))
            .bytes,
      );

      final pathAndQuery =
          (uri.path.isEmpty ? '/' : uri.path) + (uri.hasQuery ? '?${uri.query}' : '');
      final hostHeader = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;

      final req = StringBuffer()
        ..write('GET $pathAndQuery HTTP/1.1\r\n')
        ..write('Host: $hostHeader\r\n')
        ..write('Upgrade: websocket\r\n')
        ..write('Connection: Upgrade\r\n')
        ..write('Sec-WebSocket-Key: $wsKey\r\n')
        ..write('Sec-WebSocket-Version: 13\r\n');

      if (headers != null) {
        headers.forEach((k, v) {
          final cleanKey = k.replaceAll(RegExp(r'[\r\n:]'), '').trim();
          final cleanVal = v.toString().replaceAll(RegExp(r'[\r\n]'), '').trim();
          if (cleanKey.isNotEmpty && cleanVal.isNotEmpty) {
            req.write('$cleanKey: $cleanVal\r\n');
          }
        });
      }
      req.write('\r\n');

      socket.add(utf8.encode(req.toString()));
      await socket.flush();

      final headerEnd = <int>[13, 10, 13, 10]; // \r\n\r\n
      final buffer = <int>[];
      final completer = Completer<Uint8List>();
      late StreamSubscription<Uint8List> sub;

      int findHeaderEnd() {
        for (int i = 0; i <= buffer.length - 4; i++) {
          if (buffer[i] == headerEnd[0] &&
              buffer[i + 1] == headerEnd[1] &&
              buffer[i + 2] == headerEnd[2] &&
              buffer[i + 3] == headerEnd[3]) {
            return i;
          }
        }
        return -1;
      }

      sub = socket.listen(
        (chunk) {
          buffer.addAll(chunk);
          if (buffer.length > 32768) {
            if (!completer.isCompleted) {
              completer.completeError(
                const HttpException('WebSocket handshake response too large'),
              );
            }
            return;
          }
          final idx = findHeaderEnd();
          if (idx != -1 && !completer.isCompleted) {
            sub.pause();
            final headerBytes = Uint8List.fromList(buffer.sublist(0, idx));
            final leftover = Uint8List.fromList(buffer.sublist(idx + 4));
            final headerStr = ascii.decode(headerBytes, allowInvalid: true);
            final lines = headerStr.split('\r\n');
            final statusLine = lines.isNotEmpty ? lines.first : '';
            if (!statusLine.contains(' 101 ')) {
              completer.completeError(
                HttpException('WebSocket upgrade rejected: $statusLine'),
              );
              return;
            }
            String? acceptHeader;
            for (final line in lines.skip(1)) {
              final colon = line.indexOf(':');
              if (colon > 0) {
                final name = line.substring(0, colon).trim().toLowerCase();
                if (name == 'sec-websocket-accept') {
                  acceptHeader = line.substring(colon + 1).trim();
                  break;
                }
              }
            }
            if (acceptHeader != expectedAccept) {
              completer.completeError(
                const HttpException('Invalid Sec-WebSocket-Accept header'),
              );
              return;
            }
            completer.complete(leftover);
          }
        },
        onError: (Object e, StackTrace st) {
          if (!completer.isCompleted) completer.completeError(e, st);
        },
        onDone: () {
          if (!completer.isCompleted) {
            completer.completeError(
              const HttpException('Socket closed during WebSocket handshake'),
            );
          }
        },
      );

      final leftover = await completer.future.timeout(
        const Duration(seconds: 15),
      );
      final wrapped = _PinnedUpgradeSocket(socket, sub, leftover);
      return WebSocket.fromUpgradedSocket(wrapped, serverSide: false);
    } catch (e) {
      socket.destroy();
      rethrow;
    }
  }

  /// Decodes the pin list for diagnostics/tests.
  static List<String> get configuredPins => List.unmodifiable(_pins);

  static String pinForPem(String pem) {
    final body = pem
        .replaceAll(RegExp(r'-----BEGIN CERTIFICATE-----'), '')
        .replaceAll(RegExp(r'-----END CERTIFICATE-----'), '')
        .replaceAll(RegExp(r'\s'), '');
    return sha256.convert(base64Decode(body)).toString();
  }
}

/// Forwards a pinned [SecureSocket] to [WebSocket.fromUpgradedSocket] without
/// dropping any initial frame bytes that arrived in the same packet as `101`.
class _PinnedUpgradeSocket extends Stream<Uint8List> implements Socket {
  final SecureSocket _inner;
  final StreamSubscription<Uint8List> _sub;
  final Uint8List _leftover;

  _PinnedUpgradeSocket(this._inner, this._sub, this._leftover);

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    late final StreamController<Uint8List> controller;
    controller = StreamController<Uint8List>(
      onListen: () {
        if (_leftover.isNotEmpty) {
          controller.add(_leftover);
        }
        _sub.onData(controller.add);
        _sub.onError(controller.addError);
        _sub.onDone(controller.close);
        _sub.resume();
      },
      onPause: _sub.pause,
      onResume: _sub.resume,
      onCancel: () => _sub.cancel(),
    );
    return controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  Encoding get encoding => _inner.encoding;

  @override
  set encoding(Encoding value) => _inner.encoding = value;

  @override
  void add(List<int> data) => _inner.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _inner.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _inner.addStream(stream);

  @override
  Future<dynamic> close() => _inner.close();

  @override
  Future<dynamic> get done => _inner.done;

  @override
  Future<dynamic> flush() => _inner.flush();

  @override
  void write(Object? object) => _inner.write(object);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _inner.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => _inner.writeCharCode(charCode);

  @override
  void writeln([Object? object = '']) => _inner.writeln(object);

  @override
  InternetAddress get address => _inner.address;

  @override
  void destroy() {
    _sub.cancel();
    _inner.destroy();
  }

  @override
  Uint8List getRawOption(RawSocketOption option) => _inner.getRawOption(option);

  @override
  int get port => _inner.port;

  @override
  InternetAddress get remoteAddress => _inner.remoteAddress;

  @override
  int get remotePort => _inner.remotePort;

  @override
  bool setOption(SocketOption option, bool enabled) =>
      _inner.setOption(option, enabled);

  @override
  void setRawOption(RawSocketOption option) => _inner.setRawOption(option);
}
