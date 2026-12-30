import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Data/Services/messaging_identity.dart';
import 'board_readiness_notifier.dart';
import 'chat_notification_service.dart';
import 'chat_realtime_service.dart';
import 'faculty_hydration_service.dart';
import 'notification_service.dart';
import 'parent_secure_storage.dart';
import 'parent_transit_notification_guard.dart';

const Set<String> _parentFcmTypes = {
  'gate_scan_alert',
  'bus_transit_update',
  'attendance_alert',
  'leave_status_updated',
  'broadcast',
  'emergency',
  'academic',
  'attendance',
  'parent_notification',
};

bool _isParentNotificationPayload(Map<String, dynamic> data) {
  final type = (data['type'] ?? '').toString().toLowerCase();
  final notifType = (data['notification_type'] ?? '').toString().toLowerCase();
  return _parentFcmTypes.contains(type) ||
      _parentFcmTypes.contains(notifType) ||
      notifType.isNotEmpty;
}

Future<void> _showParentBackgroundAlert(
  RemoteMessage message,
  Map<String, dynamic> data,
) async {
  final studentId =
      (data['student_id'] ?? data['child_id'] ?? 'parent').toString();
  final type = (data['type'] ?? data['notification_type'] ?? 'parent')
      .toString()
      .trim()
      .toLowerCase();
  if (type == 'bus_transit_update') {
    SyncFcmHandler.notifyTransitPayloadOnly(studentId, data);
    // Never announce "Bus Live Tracking Active" / RFID tap unless the server
    // payload confirms the child is on the bus after a real RFID scan.
    if (!ParentTransitNotificationGuard.isConfirmedOnBus(data)) {
      return;
    }
    final stageKey = (data['stage'] ??
            data['status'] ??
            data['direction'] ??
            ((data['is_on_bus'] == true ||
                    data['is_on_bus']?.toString().toLowerCase() == 'true')
                ? 'boarded'
                : 'updated'))
        .toString()
        .trim()
        .toLowerCase();
    if (!SyncFcmHandler.claimTransitNotification(studentId, stageKey)) {
      return;
    }
  }
  final pickup = (data['pickup_location'] ?? '').toString().trim();
  final defaultBusTitle = pickup.isNotEmpty
      ? 'Bus Started from $pickup'
      : 'Bus Live Tracking Active';
  final title = message.notification?.title ??
      data['title']?.toString() ??
      (type == 'bus_transit_update' ? defaultBusTitle : 'IntelliAttend Parent');
  final body = message.notification?.body ??
      data['body']?.toString() ??
      data['message']?.toString() ??
      (type == 'bus_transit_update'
          ? 'Your ward tapped RFID on the bus. Tap to view live map.'
          : 'New campus update available.');
  final service = NotificationService();
  await service.init();
  await service.showSystemNotification(
    id: (type.hashCode ^ studentId.hashCode) & 0x7fffffff,
    title: title,
    body: body,
    payload: '$type:$studentId',
  );
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}

  final data = message.data;
  final type = data['type'] ?? '';
  final action = data['action'] ?? '';

  if (type == 'SILENT_SYNC_PING' && action == 'INVALIDATE_LOCAL_DB') {
    debugPrint("FCM Background: Sync ping received — invalidating local DB");
    await FacultyHydrationService().syncIfNeeded();
  }

  if (type == 'SESSION_PREPARING') {
    await _showClassNotification(data, 'Class Preparing', 'is about to start');
    final slotId = data['slot_id'] ?? '';
    if (slotId.isNotEmpty) {
      BoardReadinessNotifier.instance.markReady(slotId);
    }
    return;
  }

  if (type == 'BOARD_RECOVERED') {
    await _showClassNotification(data, 'Board Reconnected', 'board is ready — swipe to start');
    final slotId = data['slot_id'] ?? '';
    if (slotId.isNotEmpty) {
      BoardReadinessNotifier.instance.markReady(slotId);
    }
    return;
  }

  if (type == 'SESSION_LATE_START') {
    final sessionId = data['session_id'] ?? '';
    final subjectName = data['subject_name'] ?? '';
    final endTime = data['end_time'] ?? '';
    debugPrint("FCM Background: SESSION_LATE_START — $subjectName ends at $endTime");
    final notificationService = NotificationService();
    await notificationService.init();
    await notificationService.showSystemNotification(
      id: 8889,
      title: 'Attendance Not Taken',
      body: subjectName.isNotEmpty
          ? '$subjectName is ending at $endTime — no attendance recorded yet'
          : 'Class ending soon — no attendance recorded yet',
      payload: 'session_late_start:$sessionId',
    );
    return;
  }

  if (type == 'chat_message') {
    await _showChatNotificationBackground(data);
    return;
  }

  if (type == 'incoming_call') {
    await _showIncomingCallBackground(message, data);
    return;
  }

  if (_isParentNotificationPayload(data)) {
    // When FCM carries a notification block, Android Play Services displays
    // it directly in background/killed state. Render locally only for
    // data-only pushes so notifications never duplicate.
    if (message.notification == null) {
      await _showParentBackgroundAlert(message, data);
    }
    return;
  }
}

/// Killed/background chat push: the background isolate cannot read the Hive
/// mute/active state, so it always alerts. Foreground delivery is handled by
/// [ChatNotificationService], which applies mute + open-conversation rules.
Future<void> _showChatNotificationBackground(Map<String, dynamic> data) async {
  final conversationId = data['conversation_id']?.toString();
  if (conversationId == null || conversationId.isEmpty) return;
  final senderId = data['sender_id']?.toString();
  if (senderId == null || MessagingIdentity.isSelf(senderId)) return;

  final text = data['text']?.toString().trim() ?? '';
  final body = text.isNotEmpty
      ? text
      : (data['content_summary']?.toString().trim().isNotEmpty == true
          ? data['content_summary'].toString().trim()
          : (data['body']?.toString().trim().isNotEmpty == true
              ? data['body'].toString().trim()
              : (data['message']?.toString().trim().isNotEmpty == true
                  ? data['message'].toString().trim()
                  : 'New message')));
  final senderName = data['sender_name']?.toString() ?? 'New message';
  final title = data['title']?.toString() ?? senderName;

  final service = NotificationService();
  await service.init();
  await service.showChatNotification(
    conversationId: conversationId,
    senderName: senderName,
    message: body,
    title: title,
  );
}

Future<void> _showIncomingCallBackground(
  RemoteMessage message,
  Map<String, dynamic> data,
) async {
  final senderId =
      (data['sender_id'] ?? data['caller_id'] ?? data['peer_id'] ?? '')
          .toString()
          .trim();
  if (senderId.isNotEmpty && MessagingIdentity.isSelf(senderId)) return;

  final callId = (data['call_id'] ?? data['id'] ?? '').toString().trim();
  final callerName = (data['peer_name'] ??
          data['caller_name'] ??
          data['sender_name'] ??
          message.notification?.title ??
          'Faculty')
      .toString()
      .trim();
  final isVideo = data['call_type']?.toString().toLowerCase() == 'video';
  final convId = (data['conversation_id'] ?? '').toString().trim();

  final service = NotificationService();
  await service.init();
  await service.showSystemNotification(
    id: (callId.isNotEmpty ? callId.hashCode : senderId.hashCode) & 0x7fffffff,
    title: 'Incoming ${isVideo ? 'Video' : 'Voice'} Call',
    body: message.notification?.body ?? '$callerName is calling you',
    payload: convId.isNotEmpty ? 'chat:$convId' : 'incoming_call:$callId',
  );
}

Future<void> _showClassNotification(Map<String, dynamic> data, String title, String verb) async {
  final sessionId = data['session_id'] ?? '';
  final subjectName = data['subject_name'] ?? '';
  final startTime = data['start_time'] ?? '';
  final notificationService = NotificationService();
  await notificationService.init();
  await notificationService.showSystemNotification(
    id: 8888,
    title: title,
    body: subjectName.isNotEmpty
        ? '$subjectName $verb${startTime.isNotEmpty ? " at $startTime" : ""}'
        : 'Your next class session $verb',
    payload: 'session_preparing:$sessionId',
  );
}

class SyncFcmHandler {
  static bool _initialized = false;
  static final StreamController<Map<String, dynamic>> _parentEventController =
      StreamController<Map<String, dynamic>>.broadcast();
  static final StreamController<String> _transitTapController =
      StreamController<String>.broadcast();
  static String? _pendingTransitChildId;
  static final Map<String, Map<String, dynamic>> _cachedTransitPayloads = {};
  static final Map<String, DateTime> _recentTransitClaims = {};

  static Stream<Map<String, dynamic>> get parentEvents =>
      _parentEventController.stream;
  static Stream<String> get transitTaps => _transitTapController.stream;

  static String? consumePendingTransitChildId() {
    final id = _pendingTransitChildId;
    _pendingTransitChildId = null;
    return id;
  }

  static bool claimTransitNotification(String childId, String stageKey) {
    final cleanChild = childId.trim();
    final cleanStage = stageKey.trim().toLowerCase();
    if (cleanChild.isEmpty || cleanStage.isEmpty) return true;
    final key = '${cleanChild}_$cleanStage';
    final now = DateTime.now();
    final prev = _recentTransitClaims[key];
    if (prev != null && now.difference(prev) < const Duration(seconds: 8)) {
      return false;
    }
    _recentTransitClaims[key] = now;
    return true;
  }

  static void notifyTransitPayloadOnly(
    String childId,
    Map<String, dynamic> payload,
  ) {
    final clean = childId.trim();
    if (clean.isNotEmpty && payload.isNotEmpty) {
      _cachedTransitPayloads[clean] = Map<String, dynamic>.from(payload);
    }
  }

  static void notifyTransitTap(
    String childId, {
    Map<String, dynamic>? payload,
  }) {
    final clean = childId.trim();
    if (clean.isEmpty) return;
    if (payload != null && payload.isNotEmpty) {
      _cachedTransitPayloads[clean] = Map<String, dynamic>.from(payload);
    }
    _pendingTransitChildId = clean;
    if (!_transitTapController.isClosed) {
      _transitTapController.add(clean);
    }
  }

  static Map<String, dynamic>? consumeTransitPayload(String childId) {
    return _cachedTransitPayloads.remove(childId.trim());
  }

  /// Immediately registers the current device FCM token after login.
  static Future<void> registerCurrentToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _uploadFcmToken(token);
      }
    } catch (_) {}
  }

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final messaging = FirebaseMessaging.instance;
    try {
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final data = message.data;
      final type = data['type'] ?? '';

      if (type == 'SILENT_SYNC_PING' && data['action'] == 'INVALIDATE_LOCAL_DB') {
        debugPrint("FCM Foreground: Sync ping received — invalidating local DB");
        FacultyHydrationService().syncIfNeeded();
        return;
      }

      if (type == 'SESSION_PREPARING') {
        _showClassNotification(data, 'Class Preparing', 'is about to start');
        final slotId = data['slot_id'] ?? '';
        if (slotId.isNotEmpty) {
          BoardReadinessNotifier.instance.markReady(slotId);
        }
        return;
      }

      if (type == 'BOARD_RECOVERED') {
        _showClassNotification(data, 'Board Reconnected', 'board is ready — swipe to start');
        final slotId = data['slot_id'] ?? '';
        if (slotId.isNotEmpty) {
          BoardReadinessNotifier.instance.markReady(slotId);
        }
        return;
      }

      if (type == 'SESSION_LATE_START') {
        final sessionId = data['session_id'] ?? '';
        final subjectName = data['subject_name'] ?? '';
        final endTime = data['end_time'] ?? '';
        debugPrint("FCM Foreground: SESSION_LATE_START — $subjectName ends at $endTime");
        NotificationService().showSystemNotification(
          id: 8889,
          title: 'Attendance Not Taken',
          body: subjectName.isNotEmpty
              ? '$subjectName is ending at $endTime — no attendance recorded yet'
              : 'Class ending soon — no attendance recorded yet',
          payload: 'session_late_start:$sessionId',
        );
        return;
      }

      // Foreground chat pushes are merged with the WebSocket stream: mute,
      // open-conversation and FCM/WS dedup are handled by the coordinator.
      if (type == 'chat_message') {
        ChatNotificationService.instance.handleRemoteChatMessage(data);
        return;
      }

      if (type == 'incoming_call') {
        ChatRealtimeService.instance
            .handleRemoteCallSignal(Map<String, dynamic>.from(data));
        return;
      }

      if (_isParentNotificationPayload(data)) {
        _parentEventController.add(Map<String, dynamic>.from(data));
        _showParentBackgroundAlert(message, data);
      }
    });

    // Killed state: the app was launched by tapping a notification.
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      final conversationId = initialMessage.data['conversation_id']?.toString();
      if (conversationId != null && conversationId.isNotEmpty) {
        if (kDebugMode) {
          debugPrint('FCM: initial message opens chat $conversationId');
        }
        NotificationService.onPayloadTap?.call('chat:$conversationId');
      } else if (_isParentNotificationPayload(initialMessage.data)) {
        _parentEventController
            .add(Map<String, dynamic>.from(initialMessage.data));
        final notifType =
            (initialMessage.data['type'] ?? initialMessage.data['notification_type'] ?? '')
                .toString()
                .toLowerCase();
        if (notifType == 'bus_transit_update') {
          final studentId =
              (initialMessage.data['student_id'] ?? initialMessage.data['child_id'] ?? '')
                  .toString();
          if (studentId.isNotEmpty) {
            notifyTransitTap(
              studentId,
              payload: Map<String, dynamic>.from(initialMessage.data),
            );
          }
        }
      }
    }

    // App in background/tray: user taps the notification to deep-link in.
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final conversationId = message.data['conversation_id']?.toString();
      if (conversationId != null && conversationId.isNotEmpty) {
        NotificationService.onPayloadTap?.call('chat:$conversationId');
      } else if (_isParentNotificationPayload(message.data)) {
        _parentEventController.add(Map<String, dynamic>.from(message.data));
        final notifType =
            (message.data['type'] ?? message.data['notification_type'] ?? '')
                .toString()
                .toLowerCase();
        if (notifType == 'bus_transit_update') {
          final studentId =
              (message.data['student_id'] ?? message.data['child_id'] ?? '')
                  .toString();
          if (studentId.isNotEmpty) {
            notifyTransitTap(
              studentId,
              payload: Map<String, dynamic>.from(message.data),
            );
          }
        }
      }
    });

    final token = await messaging.getToken();
    if (token != null) {
      await _uploadFcmToken(token);
    }

    messaging.onTokenRefresh.listen(_uploadFcmToken);
    if (kDebugMode) debugPrint('SyncFcmHandler initialized');
  }

  static Future<void> _uploadFcmToken(String token) async {
    const maxAttempts = 3;
    final platform = Platform.isIOS ? 'ios' : 'android';
    String? deviceId;
    try {
      final snapshot = await HardwareService.getDeviceSnapshot();
      if (snapshot.deviceId.isNotEmpty && snapshot.deviceId != 'error') {
        deviceId = snapshot.deviceId;
      }
    } catch (_) {}

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        await ParentSecureStorage.writeFcmToken(token);

        final user = FirebaseAuth.instance.currentUser;
        final hasSession =
            user != null || await ParentSecureStorage.hasValidSession();
        if (hasSession) {
          final payload = <String, dynamic>{
            'fcm_token': token,
            'token': token,
            'platform': platform,
            if (deviceId != null) 'device_id': deviceId,
          };
          try {
            await ApiClient().dio.post(
                  '/api/v1/parent/device/fcm-token',
                  data: payload,
                );
          } on DioException catch (e) {
            final code = e.response?.statusCode;
            if (code == 404 || code == 405) {
              await ApiClient().dio.post(
                    '/api/v1/device/register-token',
                    data: {'token': token, 'platform': platform},
                  );
            } else {
              rethrow;
            }
          }
        }
        if (kDebugMode) debugPrint('FCM token registered.');
        return;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('FCM token upload attempt $attempt/$maxAttempts failed: $e');
        }
        if (attempt < maxAttempts) {
          await Future.delayed(Duration(seconds: attempt * 2));
        }
      }
    }
  }
}
