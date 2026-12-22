import 'dart:io';

import 'package:flutter/services.dart';

/// Window screen-capture guard backed by `FLAG_SECURE` on Android.
///
/// Protects sensitive ID Card / Gate Pass screens when mounted and protects
/// the whole parent portal from task-switch/recents previews while backgrounded.
class ScreenProtectionService {
  ScreenProtectionService._();

  static const MethodChannel _channel =
      MethodChannel('com.intelliattend.parent/security');

  static int _activeLocks = 0;
  static bool _backgroundLocked = false;
  static bool _nativeProtected = false;

  static Future<void> acquire() async {
    _activeLocks++;
    await _sync();
  }

  static Future<void> release() async {
    if (_activeLocks > 0) {
      _activeLocks--;
    }
    await _sync();
  }

  static Future<void> acquireBackground() async {
    if (_backgroundLocked) return;
    _backgroundLocked = true;
    await _sync();
  }

  static Future<void> releaseBackground() async {
    if (!_backgroundLocked) return;
    _backgroundLocked = false;
    await _sync();
  }

  static Future<void> _sync() async {
    final shouldProtect = _activeLocks > 0 || _backgroundLocked;
    if (shouldProtect == _nativeProtected) return;
    _nativeProtected = shouldProtect;
    await _setNativeProtection(shouldProtect);
  }

  static Future<void> _setNativeProtection(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>(
        'setScreenProtection',
        {'enabled': enabled},
      );
    } catch (_) {}
  }
}
