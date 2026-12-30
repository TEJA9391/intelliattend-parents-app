import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:intelli_attend_faculty/Core/Models/websocket_event.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Network/certificate_pinning.dart';
import 'package:intelli_attend_faculty/Core/Services/force_logout_service.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Data/Services/messaging_identity.dart';
import 'package:intelli_attend_faculty/Services/faculty_service.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';

class WebSocketService {
  static final WebSocketService _instance = WebSocketService._internal();
  factory WebSocketService() => _instance;
  WebSocketService._internal();

  WebSocket? _ws;
  bool _isClosed = false;
  String? _sessionId;
  String? _facultyEmail;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  int _reconnectDelaySec = 1;
  bool _refreshTokenOnReconnect = false;
  static const int _maxReconnectDelay = 30;
  static const Duration _heartbeatInterval = Duration(seconds: 30);

  final StreamController<WebSocketEvent> _eventController =
      StreamController<WebSocketEvent>.broadcast();
  final StreamController<WsConnectionState> _connectionStateController =
      StreamController<WsConnectionState>.broadcast();

  Stream<WebSocketEvent> get events => _eventController.stream;
  Stream<WsConnectionState> get connectionState =>
      _connectionStateController.stream;
  WsConnectionState get currentState => _currentState;
  bool get isConnected => _currentState == WsConnectionState.connected;
  String? get sessionId => _sessionId;
  String? get facultyEmail => _facultyEmail;

  WsConnectionState _currentState = WsConnectionState.disconnected;

  void _setState(WsConnectionState state) {
    _currentState = state;
    if (!_isClosed) {
      _connectionStateController.add(state);
    }
  }

  void connectAndJoinRoom({
    required String sessionId,
    String? facultyEmail,
  }) {
    final cleanSessionId =
        sessionId.trim().isEmpty ? null : sessionId.trim();
    if ((_currentState == WsConnectionState.connected ||
            _currentState == WsConnectionState.connecting) &&
        _sessionId == cleanSessionId) {
      debugPrint('[WS] Already connected/connecting to session $cleanSessionId');
      return;
    }

    _isClosed = false;
    _sessionId = cleanSessionId;
    _facultyEmail = facultyEmail ?? MessagingIdentity.currentUserId;
    _reconnectDelaySec = 1;
    _refreshTokenOnReconnect = false;
    _connect();
  }

  void _connect() {
    if (_isClosed) return;

    _setState(
        _reconnectDelaySec > 1 ? WsConnectionState.reconnecting : WsConnectionState.connecting);

    _doConnect().then((_) {}).catchError((e) {
      debugPrint('[WS] Connection failed: $e');
      if (_isClosed || _isSessionRevokedError(e)) {
        disconnect();
        return;
      }
      _refreshTokenOnReconnect = true;
      _handleDisconnect();
    });
  }

  Future<void> _doConnect() async {
    await _ws?.close();
    _ws = null;

    // On reconnect after a socket close (e.g. 1008), force-refresh the Firebase
    // ID token before requesting a new WebSocket ticket. Never log out on
    // socket close or transient token/network failures.
    String? firebaseToken;
    bool isFirebaseToken = false;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        firebaseToken = await user.getIdToken(_refreshTokenOnReconnect);
      } catch (_) {
        try {
          firebaseToken = await user.getIdToken();
        } catch (_) {}
      }
      if (firebaseToken != null && firebaseToken.isNotEmpty) {
        isFirebaseToken = true;
      }
    }
    if (firebaseToken == null || firebaseToken.isEmpty) {
      try {
        firebaseToken = await ParentSecureStorage.getSessionToken();
      } catch (_) {}
    }

    final authSessionId = await ParentSecureStorage.getAuthSessionId();
    final deviceId = await _resolveDeviceId();
    final wsUrl = await _buildAuthenticatedWsUrl(
      firebaseToken: firebaseToken,
      authSessionId: authSessionId,
      deviceId: deviceId,
    );
    final headers = _buildAuthHeaders(
      firebaseToken,
      isFirebaseToken: isFirebaseToken,
      authSessionId: authSessionId,
      deviceId: deviceId,
    );

    if (kDebugMode) {
      final uri = Uri.tryParse(wsUrl);
      debugPrint('[WS] Connecting: ${uri?.scheme}://${uri?.host}${uri?.path}');
    }
    final ws = await CertificatePinning.connectPinnedWebSocket(
      wsUrl,
      headers: headers,
    );
    if (_isClosed) {
      await ws.close();
      return;
    }

    _ws = ws;
    _reconnectDelaySec = 1;
    _refreshTokenOnReconnect = false;
    _setState(WsConnectionState.connected);

    _startHeartbeat();

    ws.listen(
      _onMessage,
      onError: (error) {
        if (kDebugMode) debugPrint('[WS] Error: $error');
        _refreshTokenOnReconnect = true;
        _handleDisconnect();
      },
      onDone: () {
        final closeCode = ws.closeCode;
        if (kDebugMode) {
          debugPrint('[WS] Connection closed (code: $closeCode)');
        }
        if (closeCode == 4001) {
          _handleSessionRevoked();
          return;
        }
        _refreshTokenOnReconnect = true;
        _handleDisconnect();
      },
      cancelOnError: false,
    );
  }

  Future<String?> _resolveDeviceId() async {
    try {
      final snapshot = await HardwareService.getDeviceSnapshot();
      if (snapshot.deviceId.isNotEmpty &&
          snapshot.deviceId != 'error' &&
          snapshot.deviceId != 'unknown') {
        return snapshot.deviceId;
      }
    } catch (_) {}
    return null;
  }

  bool _isSessionRevokedError(Object error) {
    if (error is! DioException) return false;
    if (error.response?.statusCode != 401) return false;
    final data = error.response?.data;
    if (data is Map) {
      final directCode = (data['error_code'] ?? data['code'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (directCode == 'SESSION_REVOKED') return true;
      final detail = data['detail'];
      if (detail is Map) {
        final detailCode = (detail['error_code'] ?? detail['code'] ?? '')
            .toString()
            .trim()
            .toUpperCase();
        return detailCode == 'SESSION_REVOKED';
      }
    }
    return false;
  }

  Map<String, dynamic> _buildAuthHeaders(
    String? firebaseToken, {
    bool isFirebaseToken = true,
    String? authSessionId,
    String? deviceId,
  }) {
    final headers = <String, dynamic>{};
    if (firebaseToken != null && firebaseToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $firebaseToken';
      if (isFirebaseToken) {
        headers['X-Token-Type'] = 'firebase';
      }
    }
    if (authSessionId != null && authSessionId.isNotEmpty) {
      headers['X-Session-ID'] = authSessionId;
    }
    if (deviceId != null && deviceId.isNotEmpty) {
      headers['X-Device-ID'] = deviceId;
    }
    return headers;
  }

  /// Obtains a fresh short-lived single-use WS ticket from
  /// `/api/v1/parent/websocket/ticket` or `/api/v1/faculty/websocket/ticket`
  /// passing `auth_session_id` and `device_id`, and builds `/ws?ticket=...`.
  ///
  /// Single-use tickets are never cached or reused across reconnects.
  Future<String> _buildAuthenticatedWsUrl({
    String? firebaseToken,
    String? authSessionId,
    String? deviceId,
  }) async {
    final apiBaseUrl = ApiClient().baseUrl;
    final reqOptions = (firebaseToken != null && firebaseToken.isNotEmpty)
        ? Options(headers: {'Authorization': 'Bearer $firebaseToken'})
        : null;
    final hasClassSession = _sessionId != null && _sessionId!.isNotEmpty;
    final isParentVerified = await ParentSecureStorage.isIdentityVerified();
    final isFacultyTicket = hasClassSession ||
        (!isParentVerified && FacultyService.isRegistered.value);
    final ticketEndpoint = isFacultyTicket
        ? '/api/v1/faculty/websocket/ticket'
        : '/api/v1/parent/websocket/ticket';
    final ticketPayload = <String, dynamic>{
      if (authSessionId != null && authSessionId.isNotEmpty)
        'auth_session_id': authSessionId,
      if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
    };

    Response<dynamic> res;
    try {
      res = await ApiClient().dio.post(
            ticketEndpoint,
            data: ticketPayload,
            options: reqOptions,
          );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (!isFacultyTicket && (code == 404 || code == 405)) {
        res = await ApiClient().dio.post(
              '/api/v1/websocket/ticket',
              data: ticketPayload,
              options: reqOptions,
            );
      } else {
        rethrow;
      }
    }
    if (res.statusCode == null ||
        res.statusCode! < 200 ||
        res.statusCode! >= 300 ||
        res.data is! Map) {
      throw StateError('WebSocket ticket endpoint rejected the request');
    }

    final raw = res.data['data'] is Map ? res.data['data'] : res.data;
    final data = Map<String, dynamic>.from(raw as Map);
    final rawUrl = data['url']?.toString().trim() ?? '';
    final wsPath = data['ws_path']?.toString().trim() ?? '/ws';
    final ticket = data['ticket']?.toString().trim() ?? '';
    final baseUri = Uri.tryParse(apiBaseUrl);
    final rawUri = rawUrl.isNotEmpty ? Uri.tryParse(rawUrl) : null;
    final useRawUrl = rawUri != null &&
        (!rawUri.hasScheme ||
            baseUri == null ||
            rawUri.host.toLowerCase() == baseUri.host.toLowerCase());
    final targetPathOrUrl = useRawUrl ? rawUrl : wsPath;
    if (ticket.isEmpty && !targetPathOrUrl.contains('ticket=')) {
      throw StateError('WebSocket ticket was not issued');
    }

    final url = CertificatePinning.buildWebSocketUrl(
      apiBaseUrl: apiBaseUrl,
      wsPath: targetPathOrUrl,
      ticket: ticket,
    );

    // The attendance room identifier is not an authorization token, but it
    // still belongs in the ticket-scoped URL rather than a separate credential.
    if (_sessionId != null && _sessionId!.isNotEmpty) {
      final uri = Uri.parse(url);
      return uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          'session_id': _sessionId!,
        },
      ).toString();
    }
    return url;
  }

  void _onMessage(dynamic message) {
    if (message == 'pong') return;

    try {
      final Map<String, dynamic> data = jsonDecode(message);
      final eventType = data['type']?.toString() ?? data['event']?.toString() ?? '';

      if (eventType == 'heartbeat' || eventType == 'pong') return;

      final event = WebSocketEvent.fromJson(data);
      _eventController.add(event);

      final reasonCode =
          data['reason']?.toString().trim().toUpperCase() ?? '';
      if (event.type == WsEventType.sessionRevoked ||
          reasonCode == 'SESSION_REVOKED') {
        _handleSessionRevoked();
      }
    } catch (e) {
      debugPrint('[WS] Parse error: $e');
    }
  }

  void _handleSessionRevoked() {
    disconnect();
    unawaited(
      ForceLogoutService().execute(
        reason: ForceLogoutReason.sessionRevoked,
        message: 'This device was signed out from another device',
      ),
    );
  }

  void _handleDisconnect() {
    if (_isClosed) return;

    _ws = null;
    _heartbeatTimer?.cancel();
    _setState(WsConnectionState.disconnected);

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: _reconnectDelaySec), () {
      _connect();
    });

    _reconnectDelaySec =
        (_reconnectDelaySec * 2).clamp(1, _maxReconnectDelay);
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (_ws?.readyState == WebSocket.open) {
        _ws!.add(jsonEncode({'type': 'ping'}));
      }
    });
  }

  void sendJson(Map<String, dynamic> message) {
    if (_ws?.readyState == WebSocket.open) {
      _ws!.add(jsonEncode(message));
      debugPrint('[WS] Sent: $message');
    } else {
      debugPrint('[WS] Cannot send: not connected');
    }
  }

  void sendMarkAttendance({
    required String sessionId,
    required String studentId,
    String? facultyEmail,
  }) {
    sendJson({
      'type': 'mark_attendance',
      'session_id': sessionId,
      'student_id': studentId,
      'faculty_email': facultyEmail ?? _facultyEmail ?? MessagingIdentity.currentUserId,
    });
  }

  // ── Messaging / Chat helpers ─────────────────────────────────────────

  /// Sends a chat message over the socket. Falls back silently when the socket
  /// is not open; the outbox (MessagingRepository) retries via REST.
  void sendChatMessage({
    required String conversationId,
    required String messageId,
    required String text,
    required String messageType,
    List<Map<String, dynamic>>? attachments,
    String? replyToMessageId,
    String? localId,
  }) {
    sendJson({
      'type': 'chat_message',
      'conversation_id': conversationId,
      'message_id': messageId,
      'local_id': localId,
      'text': text,
      'message_type': messageType,
      'attachments': attachments ?? const [],
      'reply_to_message_id': replyToMessageId,
      'sender_id': _facultyEmail ?? MessagingIdentity.currentUserId,
    });
  }

  /// Broadcasts a typing indicator for a conversation.
  void sendTyping({required String conversationId, bool isTyping = true}) {
    sendJson({
      'type': 'typing',
      'conversation_id': conversationId,
      'is_typing': isTyping,
      'sender_id': _facultyEmail ?? MessagingIdentity.currentUserId,
    });
  }

  /// Sends a read receipt for one or more messages.
  void sendReadReceipt({
    required String conversationId,
    List<String>? messageIds,
    String? messageId,
  }) {
    sendJson({
      'type': 'message_read',
      'conversation_id': conversationId,
      'message_ids': messageIds ?? (messageId == null ? const [] : [messageId]),
      'reader_id': _facultyEmail ?? MessagingIdentity.currentUserId,
    });
  }

  /// Sends a presence update (online + last seen).
  void sendPresence({bool isOnline = true}) {
    sendJson({
      'type': 'presence_update',
      'sender_id': _facultyEmail ?? MessagingIdentity.currentUserId,
      'is_online': isOnline,
    });
  }

  /// Broadcasts voice-note recording state for the given peer.
  void sendRecording({required String peerId, bool isRecording = true}) {
    sendJson({
      'type': 'presence_update',
      'sender_id': _facultyEmail ?? MessagingIdentity.currentUserId,
      'is_online': true,
      'is_recording': isRecording,
    });
  }

  /// Sends a call signalling event (ringing, accept, reject, end, mute...).
  void sendCallSignal({
    required String conversationId,
    required String callId,
    required String action,
    Map<String, dynamic>? payload,
  }) {
    sendJson({
      'type': 'call_event',
      'conversation_id': conversationId,
      'call_id': callId,
      'action': action,
      'sender_id': _facultyEmail ?? MessagingIdentity.currentUserId,
      if (payload != null) 'payload': payload,
    });
  }

  /// Opens a lightweight messaging-only socket (no attendance session).
  /// Idempotent: reuses the current socket when already connected.
  void connectMessaging({String? facultyEmail}) {
    if ((_currentState == WsConnectionState.connected ||
            _currentState == WsConnectionState.connecting) &&
        _sessionId == null) {
      return;
    }
    _isClosed = false;
    _sessionId = null;
    _facultyEmail = facultyEmail ?? MessagingIdentity.currentUserId;
    _reconnectDelaySec = 1;
    _refreshTokenOnReconnect = false;
    _connect();
  }

  void disconnect() {
    _isClosed = true;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _ws?.close();
    _ws = null;
    _sessionId = null;
    _facultyEmail = null;
    _currentState = WsConnectionState.disconnected;
    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(WsConnectionState.disconnected);
    }
    _reconnectDelaySec = 1;
    _refreshTokenOnReconnect = false;
  }

  void dispose() {
    disconnect();
    _eventController.close();
    _connectionStateController.close();
  }
}
