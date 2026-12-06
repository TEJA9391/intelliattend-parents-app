import 'dart:io';

import 'package:flutter/services.dart';

/// Ref-counted window screen-capture guard backed by `FLAG_SECURE` on Android.
///
/// Keeps general app screens screenshotable and screen-recordable while
/// protecting sensitive ID Card / Gate Pass screens when mounted.
class ScreenProtectionService {
  ScreenProtectionService._();

  static const MethodChannel _channel =
      MethodChannel('com.intelliattend.parent/security');

  static int _activeLocks = 0;

  static Future<void> acquire() async {
    _activeLocks++;
    if (_activeLocks == 1) {
      await _setNativeProtection(true);
    }
  }

  static Future<void> release() async {
    if (_activeLocks > 0) {
      _activeLocks--;
    }
    if (_activeLocks == 0) {
      await _setNativeProtection(false);
    }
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
