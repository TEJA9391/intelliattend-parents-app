import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../Core/Network/api_client.dart';
import '../Presentation/Features/Parent/Models/parent_models.dart';
import 'parent_secure_storage.dart';
import 'time_sync_service.dart';

/// Signed, expiring Campus Gate Pass payload ready for QR rendering.
class SignedGatePass {
  final String payloadJson;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final bool hasHardwareSignature;
  final bool isServerIssued;

  const SignedGatePass({
    required this.payloadJson,
    required this.issuedAt,
    required this.expiresAt,
    required this.hasHardwareSignature,
    this.isServerIssued = true,
  });
}

/// Fetches server-signed, expiring Gate Pass QR payloads from
/// `GET /api/v1/parent/students/{childId}/gate-pass` and caches still-valid
/// server tokens in encrypted storage for offline read fallback.
class GatePassTokenService {
  GatePassTokenService._();

  /// Generates a clean deterministic Gate Pass ID from the student's roll/id.
  static String resolveGatePassId(ChildProfile child) {
    final cleanRoll = child.rollNumber
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9_-]'), '');
    final cleanChildId = child.id
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9_-]'), '');
    if (cleanRoll.length >= 6 && cleanRoll.length <= 16) return cleanRoll;
    if (cleanRoll.isNotEmpty) return 'STU-${cleanRoll.padLeft(3, '0')}';
    return cleanChildId.length >= 6 ? cleanChildId : 'STU-001';
  }

  /// Canonical string format matching the backend HMAC contract.
  static String canonicalPayload({
    required String gatePassId,
    required String studentId,
    required String rollNumber,
    required int iat,
    required int exp,
    required String nonce,
  }) {
    return 'v2|$gatePassId|$studentId|$rollNumber|$iat|$exp|$nonce';
  }

  /// Computes HMAC-SHA256 over canonical fields for verification tests.
  static String computeHmac({
    required String gatePassId,
    required String studentId,
    required String rollNumber,
    required int iat,
    required int exp,
    required String nonce,
    required List<int> keyBytes,
  }) {
    final msg = canonicalPayload(
      gatePassId: gatePassId,
      studentId: studentId,
      rollNumber: rollNumber,
      iat: iat,
      exp: exp,
      nonce: nonce,
    );
    return Hmac(sha256, keyBytes)
        .convert(utf8.encode(msg))
        .toString()
        .substring(0, 32);
  }

  /// Fetches the authoritative server-signed Gate Pass QR payload and caches
  /// valid responses in encrypted storage for temporary offline viewing.
  /// Returns `null` if offline with no valid cached server pass.
  static Future<SignedGatePass?> buildSignedPass(ChildProfile child) async {
    final nowSec = TimeSyncService.syncedNowMs ~/ 1000;

    // 1. Fetch server-signed gate pass
    try {
      final res = await ApiClient()
          .dio
          .get('/api/v1/parent/students/${child.id}/gate-pass');
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['data'] is Map ? res.data['data'] : res.data;
        final map = Map<String, dynamic>.from(raw as Map);
        final parsed = parseServerPass(map, nowSec);
        if (parsed != null) {
          await ParentSecureStorage.writeGatePassCache(
            child.id,
            parsed.payloadJson,
          );
          return parsed;
        }
      }
    } catch (_) {}

    // 2. Fallback read cache only (never generate client-side HMAC secrets)
    try {
      final cachedRaw = await ParentSecureStorage.readGatePassCache(child.id);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map) {
          final parsed = parseServerPass(
            Map<String, dynamic>.from(decoded),
            nowSec,
          );
          if (parsed != null) return parsed;
        }
      }
    } catch (_) {}

    return null;
  }

  static SignedGatePass? parseServerPass(
    Map<String, dynamic> map,
    int nowEpochSec,
  ) {
    final iatVal = map['iat'];
    final expVal = map['exp'];
    final iat = iatVal is num ? iatVal.toInt() : int.tryParse('$iatVal');
    final exp = expVal is num ? expVal.toInt() : int.tryParse('$expVal');
    if (exp == null ||
        exp <= nowEpochSec + 60 ||
        map['pass'] != 'CAMPUS_GATE_PASS' ||
        (map['hmac']?.toString().isEmpty ?? true)) {
      return null;
    }
    return SignedGatePass(
      payloadJson: jsonEncode(map),
      issuedAt: DateTime.fromMillisecondsSinceEpoch((iat ?? nowEpochSec) * 1000),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(exp * 1000),
      hasHardwareSignature:
          map['sig'] != null && map['sig'].toString().isNotEmpty,
      isServerIssued: true,
    );
  }

  /// Constant-time verification of a decoded Gate Pass QR payload and expiry.
  static bool verifyPayload({
    required Map<String, dynamic> payload,
    required List<int> keyBytes,
    int? nowEpochSec,
  }) {
    if (payload['pass'] != 'CAMPUS_GATE_PASS') return false;
    final iat = payload['iat'];
    final exp = payload['exp'];
    final id = payload['id']?.toString();
    final studentId = payload['student_id']?.toString();
    final rollNumber = payload['roll_number']?.toString();
    final nonce = payload['nonce']?.toString();
    final providedHmac = payload['hmac']?.toString();

    if (iat is! int ||
        exp is! int ||
        id == null ||
        studentId == null ||
        rollNumber == null ||
        nonce == null ||
        providedHmac == null) {
      return false;
    }

    final now = nowEpochSec ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    if (exp <= now || exp < iat) return false;

    final expectedHmac = computeHmac(
      gatePassId: id,
      studentId: studentId,
      rollNumber: rollNumber,
      iat: iat,
      exp: exp,
      nonce: nonce,
      keyBytes: keyBytes,
    );

    if (providedHmac.length != expectedHmac.length) return false;
    var diff = 0;
    for (var i = 0; i < expectedHmac.length; i++) {
      diff |= providedHmac.codeUnitAt(i) ^ expectedHmac.codeUnitAt(i);
    }
    return diff == 0;
  }
}
