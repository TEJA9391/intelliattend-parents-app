import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:intelli_attend_faculty/Core/Models/websocket_event.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Network/certificate_pinning.dart';
import 'package:intelli_attend_faculty/Data/Services/messaging_identity.dart';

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
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        firebaseToken = await user.getIdToken(_refreshTokenOnReconnect);
      } catch (_) {
        try {
          firebaseToken = await user.getIdToken();
        } catch (_) {}
      }
    }

    final wsUrl = await _buildAuthenticatedWsUrl(firebaseToken: firebaseToken);
    final headers = _buildAuthHeaders(firebaseToken);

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
        if (kDebugMode) {
          debugPrint('[WS] Connection closed (code: ${ws.closeCode})');
        }
        _refreshTokenOnReconnect = true;
        _handleDisconnect();
      },
      cancelOnError: false,
    );
  }

  Map<String, dynamic> _buildAuthHeaders(String? firebaseToken) {
    final headers = <String, dynamic>{};
    if (firebaseToken != null && firebaseToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $firebaseToken';
      headers['X-Token-Type'] = 'firebase';
    }
    return headers;
  }

  /// Obtains a fresh short-lived single-use WS ticket from
  /// `POST /api/v1/parent/websocket/ticket` and builds `/ws?ticket=...`.
  ///
  /// Single-use tickets are never cached or reused across reconnects.
  Future<String> _buildAuthenticatedWsUrl({String? firebaseToken}) async {
    final apiBaseUrl = ApiClient().baseUrl;
    final reqOptions = (firebaseToken != null && firebaseToken.isNotEmpty)
        ? Options(headers: {'Authorization': 'Bearer $firebaseToken'})
        : null;

    final res = await ApiClient().dio.post(
          '/api/v1/parent/websocket/ticket',
          options: reqOptions,
        );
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
    final targetPathOrUrl = rawUrl.isNotEmpty ? rawUrl : wsPath;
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
    } catch (e) {
      debugPrint('[WS] Parse error: $e');
    }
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
    _setState(WsConnectionState.disconnected);
    _reconnectDelaySec = 1;
    _refreshTokenOnReconnect = false;
  }

  void dispose() {
    disconnect();
    _eventController.close();
    _connectionStateController.close();
  }
}
