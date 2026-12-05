import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';

/// Hardware Keypair Lifecycle Service
///
/// Two-phase enrollment:
///   Phase 1 (boot-time, pre-DI): Generates the hardware keypair in
///   Android KeyStore / iOS Secure Enclave. Local-only, no network.
///   Safe to call from main.dart with `unawaited()`.
///
///   Phase 2 (post-auth): Sends the device ID, public key, attestation certs,
///   and Play Integrity token to `/api/v1/parent/device/enrollment` (or
///   `/api/v1/device/enrollment`).
class KeyEnrollmentService {
  static const String _prefsKey = 'keystore_enrolled_v2';
  static const String _syncedPrefsKey = 'keystore_server_synced_v1';

  static bool _enrolled = false;
  static bool get isEnrolled => _enrolled;

  /// Phase 1 (boot-time, pre-DI). Generates the hardware keypair once and
  /// persists the enrolled flag. Does NOT reach out to the server.
  static Future<bool> enroll() async {
    if (_enrolled) return true;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefsKey) == true) {
      _enrolled = true;
      if (kDebugMode) {
        debugPrint('[KeyEnrollment] Already enrolled (disk)');
      }
      return true;
    }

    try {
      final generated = await HardwareService.generateKeyPair();
      if (!generated) {
        if (kDebugMode) {
          debugPrint('[KeyEnrollment] Key pair generation failed');
        }
        return false;
      }
      await prefs.setBool(_prefsKey, true);
      _enrolled = true;
      if (kDebugMode) {
        debugPrint('[KeyEnrollment] Hardware key pair enrolled successfully');
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[KeyEnrollment] Enrollment failed: $e');
      }
      return false;
    }
  }

  /// Phase 2 (post-auth). Registers the hardware public key and Play Integrity
  /// attestation with the backend enrollment endpoints.
  static Future<bool> synchronizeWithServer({bool force = false}) async {
    try {
      if (!_enrolled) {
        await enroll();
      }
      final publicKey = await HardwareService.getPublicKey();
      if (publicKey == null || publicKey.isEmpty) {
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      if (!force && prefs.getBool(_syncedPrefsKey) == true) {
        return true;
      }

      final nonce = 'enroll_${DateTime.now().millisecondsSinceEpoch}';
      final snapshot = await HardwareService.getDeviceSnapshot(
        nonce: nonce,
        forceRefresh: true,
      );
      List<String>? certChain;
      try {
        certChain = await HardwareService.getAttestationCertChain();
      } catch (_) {}

      final body = <String, dynamic>{
        'device_id': snapshot.deviceId,
        'public_key': publicKey,
        'attestation_cert_chain': certChain ?? const <String>[],
        if (snapshot.integrityToken != null)
          'integrity_token': snapshot.integrityToken,
      };

      final dio = ApiClient().dio;
      Response<dynamic> res;
      try {
        res = await dio.post('/api/v1/parent/device/enrollment', data: body);
      } on DioException catch (e) {
        if (e.response?.statusCode == 404) {
          res = await dio.post('/api/v1/device/enrollment', data: body);
        } else {
          rethrow;
        }
      }

      final ok = res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 300;
      if (ok) {
        await prefs.setBool(_syncedPrefsKey, true);
      }
      return ok;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[KeyEnrollment] Server sync skipped/failed: $e');
      }
      return false;
    }
  }

  /// Revokes the enrolled hardware key on the server and deletes the local keypair.
  static Future<void> revoke() async {
    try {
      final snapshot = await HardwareService.getDeviceSnapshot();
      if (snapshot.deviceId.isNotEmpty && snapshot.deviceId != 'error') {
        try {
          await ApiClient()
              .dio
              .delete('/api/v1/parent/device/enrollment/${snapshot.deviceId}');
        } on DioException catch (e) {
          if (e.response?.statusCode == 404) {
            await ApiClient()
                .dio
                .delete('/api/v1/device/enrollment/${snapshot.deviceId}');
          }
        }
      }
    } catch (_) {}

    await HardwareService.deleteKeyPair();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove(_syncedPrefsKey);
    _enrolled = false;
    if (kDebugMode) {
      debugPrint('[KeyEnrollment] Hardware key pair revoked');
    }
  }
}
