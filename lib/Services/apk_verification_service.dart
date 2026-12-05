import 'dart:io';

import 'package:flutter/services.dart';

/// Bridges to the native APK verifier.
///
/// The native side checks the downloaded archive's package name, signing
/// certificate and versionCode against the installed app. This is deliberately
/// fail-closed: any platform error means the APK is not installed.
class ApkVerificationService {
  static const MethodChannel _channel =
      MethodChannel('com.intelliattend.parent/security');

  static Future<bool> verifyDownloadedApk(String path) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'verifyApkSignature',
        {'path': path},
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isDebugBuild() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isDebugBuild') ?? false;
    } catch (_) {
      return false;
    }
  }
}
