import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';

/// Salted hashing and attempt throttling for the local 4-digit Parent PIN.
///
/// Only used as a fallback when Android hardware/keyguard authentication is
/// unavailable. The raw PIN is never persisted — legacy plaintext values are
/// migrated to a salted SHA-256 record on first read.
class LeavePinGuard {
  LeavePinGuard._();

  static const String recordPrefix = 'v2';
  static const int maxAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 1);

  static String _randomHex(int bytes) {
    final values = List<int>.generate(bytes, (_) => Random.secure().nextInt(256));
    return values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String hashPin(String pin, {required String salt}) =>
      sha256.convert(utf8.encode('$recordPrefix:$salt:$pin')).toString();

  static String createRecord(String pin) {
    final salt = _randomHex(16);
    return '$recordPrefix:$salt:${hashPin(pin, salt: salt)}';
  }

  static bool isRecordedHash(String? record) {
    if (record == null) return false;
    final parts = record.split(':');
    return parts.length == 3 && parts[0] == recordPrefix;
  }

  static bool verifyPin(String pin, String? record) {
    if (record == null || pin.length != 4) return false;
    if (isRecordedHash(record)) {
      final parts = record.split(':');
      return _constantTimeEquals(hashPin(pin, salt: parts[1]), parts[2]);
    }
    // One-time verification of a legacy plaintext PIN before migration.
    if (RegExp(r'^\d{4}$').hasMatch(record)) {
      return _constantTimeEquals(pin, record);
    }
    return false;
  }

  /// Loads the stored PIN record, transparently upgrading any legacy plaintext
  /// value to a salted hash and deleting the legacy key.
  static Future<String?> loadOrMigrateRecord() async {
    final existing = await ParentSecureStorage.readLeaveConfirmPinRecord();
    if (existing != null) return existing;

    final legacy = await ParentSecureStorage.readLegacyLeaveConfirmPin();
    if (legacy == null) return null;

    if (RegExp(r'^\d{4}$').hasMatch(legacy)) {
      await ParentSecureStorage.writeLeaveConfirmPinRecord(createRecord(legacy));
    }
    await ParentSecureStorage.clearLegacyLeaveConfirmPin();
    return ParentSecureStorage.readLeaveConfirmPinRecord();
  }

  static Duration? remainingLockoutDuration(
    int? lockoutUntilMs, {
    int? nowMs,
  }) {
    if (lockoutUntilMs == null) return null;
    final remaining = lockoutUntilMs - (nowMs ?? DateTime.now().millisecondsSinceEpoch);
    return remaining > 0 ? Duration(milliseconds: remaining) : null;
  }

  static Future<Duration?> getRemainingLockout() async {
    final until = await ParentSecureStorage.readLeavePinLockoutUntil();
    final remaining = remainingLockoutDuration(until);
    if (remaining == null && until != null) {
      await ParentSecureStorage.writeLeavePinLockoutUntil(null);
    }
    return remaining;
  }

  /// Records a failed attempt. Returns true once the lockout threshold is hit.
  static Future<bool> registerFailedAttempt({
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final failures = await ParentSecureStorage.readLeavePinFailures();
    final next = failures + 1;
    if (next >= maxAttempts) {
      await ParentSecureStorage.writeLeavePinFailures(0);
      await ParentSecureStorage.writeLeavePinLockoutUntil(
        now + lockoutDuration.inMilliseconds,
      );
      return true;
    }
    await ParentSecureStorage.writeLeavePinFailures(next);
    return false;
  }

  static Future<void> resetFailures() async {
    await ParentSecureStorage.writeLeavePinFailures(0);
    await ParentSecureStorage.writeLeavePinLockoutUntil(null);
  }

  static String formatRemaining(Duration duration) {
    final totalSeconds = duration.inSeconds + 1;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return minutes > 0
        ? '${minutes}m ${seconds.toString().padLeft(2, '0')}s'
        : '${seconds}s';
  }
}
