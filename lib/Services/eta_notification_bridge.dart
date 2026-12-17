import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Throttled bridge to Android native ETA notification.
/// No-op on non-Android platforms.
class EtaNotificationBridge {
  EtaNotificationBridge._();
  static final EtaNotificationBridge instance = EtaNotificationBridge._();

  static const MethodChannel _ch =
      MethodChannel('intelliattend/eta_notification');

  String? _lastKey;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get _supported => !kIsWeb && Platform.isAndroid;

  /// Push an update only when ETA minute, progress percent, or status changes.
  /// [force] bypasses throttle (used for completion/stop transitions).
  Future<void> update({
    required String title,
    required String statusText,
    required String etaLabel,
    required String etaSubLabel,
    required String etaCaption,
    required int progressPercent, // 0..100
    required String driverName,
    required String driverPhone,
    required bool completed,
    required bool isHomeTrip,
    bool force = false,
  }) async {
    if (!_supported) return;

    final key =
        '$statusText|$etaLabel|$etaSubLabel|$progressPercent|$completed|$driverName|$driverPhone|$isHomeTrip';
    final now = DateTime.now();
    if (!force) {
      if (key == _lastKey) return;
      // Extra guard: never more than once per 2s even if key changes rapidly.
      if (now.difference(_lastSentAt).inMilliseconds < 2000) return;
    }
    _lastKey = key;
    _lastSentAt = now;

    try {
      await _ch.invokeMethod('update', {
        'title': title,
        'statusText': statusText,
        'etaLabel': etaLabel,
        'etaSubLabel': etaSubLabel,
        'etaCaption': etaCaption,
        'progressPercent': progressPercent.clamp(0, 100),
        'driverName': driverName,
        'driverPhone': driverPhone,
        'completed': completed,
        'isHomeTrip': isHomeTrip,
      });
    } catch (e) {
      debugPrint('[EtaNotificationBridge] update failed: $e');
    }
  }

  Future<void> stop() async {
    if (!_supported) return;
    _lastKey = null;
    try {
      await _ch.invokeMethod('stop');
    } catch (e) {
      debugPrint('[EtaNotificationBridge] stop failed: $e');
    }
  }

  /// Reset throttle state (e.g. on trip restart).
  void reset() {
    _lastKey = null;
    _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  }
}
