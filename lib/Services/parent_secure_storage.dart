import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Presentation/Features/Parent/Models/parent_models.dart';
import 'time_sync_service.dart';

/// Encrypted storage wrapper for sensitive guardian PII, child linkages,
/// medical/health records, and device-bound signing secrets.
class ParentSecureStorage {
  ParentSecureStorage._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // v11+ uses AES-GCM + RSA-OAEP by default on Android.
    aOptions: const AndroidOptions(),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock,
    ),
  );

  static const String _keyIdentityVerified = 'parent_identity_verified';
  static const String _keyFullName = 'parent_full_name';
  static const String _keyPhone = 'parent_phone';
  static const String _keyEmail = 'parent_email';
  static const String _keyCity = 'parent_city';
  static const String _keyRelationship = 'guardian_relationship';
  static const String _keyEmergencyPhone = 'emergency_contact_phone';
  static const String _keyGuardianSyncPending = 'guardian_sync_pending';
  static const String _keyLinkedChildren = 'parent_linked_children_v1';
  static const String _keyVisibleChildIds = 'parent_visible_child_ids_v1';
  static const String _keyHealthChildIds = 'parent_health_child_ids_v1';
  static const String _keySessionToken = 'parent_session_token_v1';
  static const String _keySessionExpiresAt = 'parent_session_expires_at_v1';
  static const String _keyAuthSessionId = 'auth_session_id_v1';
  static const String _keyVerifiedAccountUid = 'parent_verified_account_uid';
  static const String _keyLeaveConfirmPin = 'parent_leave_confirm_pin_v1';
  static const String _keyLeaveConfirmPinV2 = 'parent_leave_confirm_pin_v2';
  static const String _keyLeavePinFailures = 'parent_leave_pin_failures_v1';
  static const String _keyLeavePinLockoutUntil =
      'parent_leave_pin_lockout_until_v1';
  static const String _keyFcmToken = 'parent_fcm_token_v1';

  static String? _cachedAuthSessionId;

  static const List<String> _sessionKeys = [
    _keySessionToken,
    _keySessionExpiresAt,
    _keyAuthSessionId,
  ];

  static const List<String> legacyGuardianPrefKeys = [
    _keyIdentityVerified,
    _keyFullName,
    _keyPhone,
    _keyEmail,
    _keyCity,
    _keyRelationship,
    _keyEmergencyPhone,
    _keyGuardianSyncPending,
    _keyLinkedChildren,
    _keyVisibleChildIds,
  ];

  static const List<String> _legacyHealthPrefixes = [
    'health_blood_',
    'health_allergies_',
    'health_conditions_',
    'health_meds_',
    'health_directives_',
    'health_ins_provider_',
    'health_ins_policy_',
    'health_opd_',
    'health_doc_name_',
    'health_doc_phone_',
    'health_hospital_',
    'health_donor_',
    'health_diet_',
    'health_height_',
    'health_weight_',
    'health_sensory_',
    'health_sync_pending_',
  ];

  static Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ParentSecureStorage] Read failed ($key): $e');
      }
      return null;
    }
  }

  static Future<void> _write(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ParentSecureStorage] Write failed ($key): $e');
      }
    }
  }

  static Future<bool> isIdentityVerified() async =>
      (await _read(_keyIdentityVerified)) == 'true';

  /// Stores the server-issued parent session token.
  ///
  /// A local `isIdentityVerified` flag is never sufficient on its own: every
  /// authenticated launch must present either a live Firebase session or this
  /// token. `expiresAt` is optional, but when supplied it is enforced offline.
  static Future<void> setSessionToken(
    String token, {
    DateTime? expiresAt,
  }) async {
    await _write(_keySessionToken, token.trim());
    await _write(
      _keySessionExpiresAt,
      expiresAt?.toUtc().toIso8601String(),
    );
  }

  static Future<String?> getSessionToken() => _read(_keySessionToken);

  static Future<DateTime?> getSessionExpiresAt() async {
    final raw = await _read(_keySessionExpiresAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  static Future<bool> hasValidSession() async {
    final token = await getSessionToken();
    if (token == null || token.trim().isEmpty) return false;
    final expiry = await getSessionExpiresAt();
    // Use the server-anchored monotonic clock so a user changing the device's
    // wall clock cannot extend an expired cached session.
    final now = DateTime.fromMillisecondsSinceEpoch(
      TimeSyncService.syncedNowMs,
      isUtc: true,
    );
    if (expiry != null && !expiry.isAfter(now)) {
      return false;
    }
    return true;
  }

  static Future<void> setAuthSessionId(String? sessionId) async {
    final normalized = sessionId?.trim();
    final effective =
        (normalized == null || normalized.isEmpty) ? null : normalized;
    _cachedAuthSessionId = effective;
    await _write(_keyAuthSessionId, effective);
  }

  static Future<String?> getAuthSessionId() async {
    if (_cachedAuthSessionId != null && _cachedAuthSessionId!.isNotEmpty) {
      return _cachedAuthSessionId;
    }
    final stored = (await _read(_keyAuthSessionId))?.trim();
    _cachedAuthSessionId =
        (stored == null || stored.isEmpty) ? null : stored;
    return _cachedAuthSessionId;
  }

  static Future<void> clearAuthSessionId() async {
    _cachedAuthSessionId = null;
    await _write(_keyAuthSessionId, null);
  }

  static Future<void> clearSessionToken() async {
    _cachedAuthSessionId = null;
    await Future.wait(_sessionKeys.map((key) => _write(key, null)));
  }

  static Future<void> setIdentityVerified(bool verified) =>
      _write(_keyIdentityVerified, verified ? 'true' : 'false');

  /// Binds the local verification flag to the Firebase account that completed
  /// guardian verification, so a different signed-in account on the same
  /// device can never inherit another parent's cached dashboard.
  static Future<void> setVerifiedAccountUid(String? uid) =>
      _write(_keyVerifiedAccountUid, uid?.trim());

  static Future<String?> getVerifiedAccountUid() =>
      _read(_keyVerifiedAccountUid);

  static Future<String?> getParentFullName() => _read(_keyFullName);

  static Future<void> setParentFullName(String name) =>
      _write(_keyFullName, name);

  static Future<String> getParentPhone() async =>
      (await _read(_keyPhone)) ?? '';

  static Future<void> setParentPhone(String phone) => _write(_keyPhone, phone);

  static Future<Map<String, String>> readGuardianDetails() async {
    final values = await Future.wait([
      _read(_keyFullName),
      _read(_keyPhone),
      _read(_keyEmail),
      _read(_keyCity),
      _read(_keyRelationship),
      _read(_keyEmergencyPhone),
      _read(_keyGuardianSyncPending),
    ]);
    return {
      'full_name': values[0] ?? '',
      'phone': values[1] ?? '',
      'email': values[2] ?? '',
      'city': values[3] ?? '',
      'relationship': values[4] ?? '',
      'emergency_phone': values[5] ?? '',
      'sync_pending': values[6] ?? 'false',
    };
  }

  static Future<void> writeGuardianDetails({
    String? fullName,
    String? phone,
    String? email,
    String? city,
    String? relationship,
    String? emergencyPhone,
    bool? syncPending,
  }) async {
    final ops = <Future<void>>[];
    if (fullName != null) ops.add(_write(_keyFullName, fullName));
    if (phone != null) ops.add(_write(_keyPhone, phone));
    if (email != null) ops.add(_write(_keyEmail, email));
    if (city != null) ops.add(_write(_keyCity, city));
    if (relationship != null) ops.add(_write(_keyRelationship, relationship));
    if (emergencyPhone != null) {
      ops.add(_write(_keyEmergencyPhone, emergencyPhone));
    }
    if (syncPending != null) {
      ops.add(_write(_keyGuardianSyncPending, syncPending ? 'true' : 'false'));
    }
    await Future.wait(ops);
  }

  static Future<bool> isGuardianSyncPending() async =>
      (await _read(_keyGuardianSyncPending)) == 'true';

  static Future<void> setGuardianSyncPending(bool pending) =>
      _write(_keyGuardianSyncPending, pending ? 'true' : 'false');

  static Future<String?> readLinkedChildrenJson() =>
      _read(_keyLinkedChildren);

  static Future<void> writeLinkedChildrenJson(String? json) =>
      _write(_keyLinkedChildren, json);

  static Future<List<String>> readVisibleChildIds() async {
    final raw = await _read(_keyVisibleChildIds);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> writeVisibleChildIds(List<String> ids) =>
      _write(_keyVisibleChildIds, jsonEncode(ids));

  static Future<StudentHealthRecord?> readHealthRecord(String childId) async {
    final raw = await _read('parent_health_record_$childId');
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return StudentHealthRecord.fromJson(
          childId,
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> writeHealthRecord(
      String childId, StudentHealthRecord record) async {
    await _write('parent_health_record_$childId', jsonEncode(record.toJson()));
    await _trackHealthChildId(childId);
  }

  static Future<bool> isHealthSyncPending(String childId) async =>
      (await _read('parent_health_sync_pending_$childId')) == 'true';

  static Future<void> setHealthSyncPending(String childId, bool pending) =>
      _write('parent_health_sync_pending_$childId', pending ? 'true' : 'false');

  static Future<String?> readGatePassCache(String childId) =>
      _read('parent_gate_pass_cache_$childId');

  static Future<void> writeGatePassCache(String childId, String? json) =>
      _write('parent_gate_pass_cache_$childId', json);

  static Future<void> _trackHealthChildId(String childId) async {
    final existing = await _readTrackedHealthChildIds();
    if (!existing.contains(childId)) {
      await _write(_keyHealthChildIds, jsonEncode([...existing, childId]));
    }
  }

  static Future<List<String>> _readTrackedHealthChildIds() async {
    final raw = await _read(_keyHealthChildIds);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Migrates legacy plaintext SharedPreferences guardian & health records
  /// into encrypted storage and removes the legacy plaintext keys.
  static Future<void> migrateLegacyPreferences(
    SharedPreferences prefs, {
    List<String> childIds = const [],
  }) async {
    try {
      if (prefs.containsKey(_keyIdentityVerified) &&
          (await _read(_keyIdentityVerified)) == null) {
        await setIdentityVerified(prefs.getBool(_keyIdentityVerified) ?? false);
      }
      for (final stringKey in const [
        _keyFullName,
        _keyPhone,
        _keyEmail,
        _keyCity,
        _keyRelationship,
        _keyEmergencyPhone,
        _keyLinkedChildren,
      ]) {
        final legacyVal = prefs.getString(stringKey);
        if (stringKey == _keyFullName &&
            legacyVal == 'Mr. & Mrs. Sharma' &&
            prefs.getBool('profile_dummy_purged_v1') != true) {
          continue;
        }
        if (legacyVal != null &&
            legacyVal.isNotEmpty &&
            (await _read(stringKey)) == null) {
          await _write(stringKey, legacyVal);
        }
      }
      if (prefs.containsKey(_keyGuardianSyncPending) &&
          (await _read(_keyGuardianSyncPending)) == null) {
        await setGuardianSyncPending(
            prefs.getBool(_keyGuardianSyncPending) ?? false);
      }
      final legacyVisible = prefs.getStringList(_keyVisibleChildIds);
      if (legacyVisible != null &&
          legacyVisible.isNotEmpty &&
          (await _read(_keyVisibleChildIds)) == null) {
        await writeVisibleChildIds(legacyVisible);
      }

      for (final childId in childIds) {
        final existingSecure = await readHealthRecord(childId);
        final legacyPending = prefs.getBool('health_sync_pending_$childId');
        if (legacyPending != null &&
            (await _read('parent_health_sync_pending_$childId')) == null) {
          await setHealthSyncPending(childId, legacyPending);
        }
        if (existingSecure == null) {
          final blood = prefs.getString('health_blood_$childId') ?? '';
          final allergies = prefs.getString('health_allergies_$childId') ?? '';
          final conditions = prefs.getString('health_conditions_$childId') ?? '';
          final meds = prefs.getString('health_meds_$childId') ?? '';
          final directives = prefs.getString('health_directives_$childId') ?? '';
          final insProvider =
              prefs.getString('health_ins_provider_$childId') ?? '';
          final insPolicy = prefs.getString('health_ins_policy_$childId') ?? '';
          final opd = prefs.getString('health_opd_$childId') ?? '';
          final docName = prefs.getString('health_doc_name_$childId') ?? '';
          final docPhone = prefs.getString('health_doc_phone_$childId') ?? '';
          final hospital = prefs.getString('health_hospital_$childId') ?? '';
          final isDonor = prefs.getBool('health_donor_$childId') ?? false;
          final diet = prefs.getString('health_diet_$childId') ?? '';
          final height = prefs.getString('health_height_$childId') ?? '';
          final weight = prefs.getString('health_weight_$childId') ?? '';
          final sensory = prefs.getString('health_sensory_$childId') ?? '';

          final migrated = StudentHealthRecord(
            childId: childId,
            bloodGroup: blood,
            allergies: allergies,
            chronicConditions: conditions,
            dailyMedications: meds,
            criticalDirectives: directives,
            insuranceProvider: insProvider,
            insurancePolicyNumber: insPolicy,
            campusClinicOpdId: opd,
            primaryDoctorName: docName,
            primaryDoctorPhone: docPhone,
            preferredHospital: hospital,
            isOrganDonor: isDonor,
            dietaryNeeds: diet,
            heightCm: height,
            weightKg: weight,
            sensoryAids: sensory,
          );
          if (!migrated.isEmpty || isDonor) {
            await writeHealthRecord(childId, migrated);
          }
        }
        for (final prefix in _legacyHealthPrefixes) {
          await prefs.remove('$prefix$childId');
        }
      }

      for (final key in legacyGuardianPrefKeys) {
        await prefs.remove(key);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ParentSecureStorage] Migration warning: $e');
      }
    }
  }

  /// Encrypted FCM token with one-time migration from legacy plaintext prefs.
  static Future<String?> readFcmToken() async {
    final secure = await _read(_keyFcmToken);
    if (secure != null && secure.isNotEmpty) return secure;
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString('fcm_token');
      if (legacy != null && legacy.isNotEmpty) {
        await _write(_keyFcmToken, legacy);
        await prefs.remove('fcm_token');
        return legacy;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> writeFcmToken(String? token) =>
      _write(_keyFcmToken, token?.trim().isEmpty == true ? null : token);

  /// Legacy plaintext PIN readback used only for one-time migration to a hash.
  static Future<String?> readLegacyLeaveConfirmPin() => _read(_keyLeaveConfirmPin);

  static Future<void> clearLegacyLeaveConfirmPin() =>
      _write(_keyLeaveConfirmPin, null);

  /// Salted hash record (`v2:<salt>:<sha256>`), never a raw PIN.
  static Future<String?> readLeaveConfirmPinRecord() =>
      _read(_keyLeaveConfirmPinV2);

  static Future<void> writeLeaveConfirmPinRecord(String record) =>
      _write(_keyLeaveConfirmPinV2, record);

  static Future<int> readLeavePinFailures() async {
    final raw = await _read(_keyLeavePinFailures);
    return int.tryParse(raw ?? '') ?? 0;
  }

  static Future<void> writeLeavePinFailures(int count) =>
      _write(_keyLeavePinFailures, count.toString());

  static Future<int?> readLeavePinLockoutUntil() async {
    final raw = await _read(_keyLeavePinLockoutUntil);
    return int.tryParse(raw ?? '');
  }

  static Future<void> writeLeavePinLockoutUntil(int? epochMs) =>
      _write(_keyLeavePinLockoutUntil, epochMs?.toString());

  /// Clears all encrypted parent identity, linkage, health, and cached gate-pass keys.
  static Future<void> clearAll({List<String> childIds = const []}) async {
    _cachedAuthSessionId = null;
    final trackedHealthIds = await _readTrackedHealthChildIds();
    final allChildIds = {...childIds, ...trackedHealthIds};
    final keysToDelete = <String>[
      ...legacyGuardianPrefKeys,
      ..._sessionKeys,
      _keyVerifiedAccountUid,
      _keyLeaveConfirmPin,
      _keyLeaveConfirmPinV2,
      _keyLeavePinFailures,
      _keyLeavePinLockoutUntil,
      _keyFcmToken,
      _keyHealthChildIds,
      _keyLinkedChildren,
      _keyVisibleChildIds,
      for (final id in allChildIds) ...[
        'parent_health_record_$id',
        'parent_health_sync_pending_$id',
        'parent_gate_pass_cache_$id',
      ],
    ];
    await Future.wait(keysToDelete.map((k) => _write(k, null)));
  }
}
