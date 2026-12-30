import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelli_attend_faculty/Core/Network/certificate_pinning.dart';
import 'package:intelli_attend_faculty/Core/config/app_config.dart';
import 'package:intelli_attend_faculty/Core/Models/websocket_event.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Models/parent_models.dart';
import 'package:intelli_attend_faculty/Services/app_update_service.dart';
import 'package:intelli_attend_faculty/Services/fee_payment_service.dart';
import 'package:intelli_attend_faculty/Services/gate_pass_token_service.dart';
import 'package:intelli_attend_faculty/Services/leave_pin_guard.dart';
import 'package:intelli_attend_faculty/Services/parent_logout_credentials.dart';
import 'package:intelli_attend_faculty/Services/parent_transit_notification_guard.dart';
import 'package:intelli_attend_faculty/Services/parent_authorization_guard.dart';

void main() {
  setUpAll(() {
    // Pin/web-socket helpers read build-time dotenv values. Initialize an
    // empty environment so the pure URL/validation logic is testable.
    dotenv.testLoad(fileInput: '');
  });

  group('FeePaymentService URI & Redirect Validation', () {
    test('accepts official app scheme and exact/subdomain HTTPS hosts', () {
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('intelliattend://payment-callback?status=success&fee_id=f1'),
        ),
        isTrue,
      );
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('https://intelliattend.com/payment-callback?status=paid'),
        ),
        isTrue,
      );
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('https://pay.intelliattend.com/payment/complete'),
        ),
        isTrue,
      );
    });

    test('rejects cleartext HTTP and spoofed hostnames', () {
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('http://intelliattend.com/payment-callback?status=success'),
        ),
        isFalse,
      );
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('https://evil-intelliattend.com/payment-callback'),
        ),
        isFalse,
      );
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('https://intelliattend.com.attacker.org/payment-callback'),
        ),
        isFalse,
      );
      expect(
        FeePaymentService.isTrustedPaymentCallbackUri(
          Uri.parse('https://intelliattend.com/profile'),
        ),
        isFalse,
      );
    });

    test('sanitizeTrustedUrl enforces HTTPS and allowed hosts', () {
      expect(
        FeePaymentService.sanitizeTrustedUrl(
          'https://intelliattend.com/receipts/rec-1.pdf',
        ),
        'https://intelliattend.com/receipts/rec-1.pdf',
      );
      expect(
        FeePaymentService.sanitizeTrustedUrl(
          'https://api.intelliattend.app/api/v1/receipt.pdf',
        ),
        'https://api.intelliattend.app/api/v1/receipt.pdf',
      );
      expect(
        FeePaymentService.sanitizeTrustedUrl('http://intelliattend.com/rec.pdf'),
        isNull,
      );
      expect(
        FeePaymentService.sanitizeTrustedUrl('javascript:alert(1)'),
        isNull,
      );
      expect(
        FeePaymentService.sanitizeTrustedUrl('https://attacker.com/rec.pdf'),
        isNull,
      );
    });
  });

  group('GatePassTokenService Signing & Expiry Verification', () {
    const child = ChildProfile(
      id: 'child_1',
      name: 'Aarav Boora',
      rollNumber: '14',
      program: 'Class 10',
      semester: 'Section A',
      avatarUrl: 'preset:aarav',
      bloodGroup: 'O+ve',
      mentorName: 'Mrs. Sunita Sharma',
      mentorPhone: '+91 98450 12345',
      overallAttendance: 94.6,
    );
    final testKey = utf8.encode('test-device-gate-pass-key-32-bytes!');

    Map<String, dynamic> makeValidPayload({
      required int iat,
      required int exp,
      String nonce = '0123456789abcdef',
    }) {
      final gatePassId = GatePassTokenService.resolveGatePassId(child);
      final mac = GatePassTokenService.computeHmac(
        gatePassId: gatePassId,
        studentId: child.id,
        rollNumber: child.rollNumber,
        iat: iat,
        exp: exp,
        nonce: nonce,
        keyBytes: testKey,
      );
      return {
        'v': 2,
        'id': gatePassId,
        'student_id': child.id,
        'roll_number': child.rollNumber,
        'pass': 'CAMPUS_GATE_PASS',
        'iat': iat,
        'exp': exp,
        'nonce': nonce,
        'hmac': mac,
      };
    }

    test('verifies untampered payload within validity window', () {
      const iat = 1796000000;
      const exp = iat + 86400;
      final payload = makeValidPayload(iat: iat, exp: exp);

      expect(
        GatePassTokenService.verifyPayload(
          payload: payload,
          keyBytes: testKey,
          nowEpochSec: iat + 60,
        ),
        isTrue,
      );
    });

    test('rejects expired gate pass', () {
      const iat = 1796000000;
      const exp = iat + 86400;
      final payload = makeValidPayload(iat: iat, exp: exp);

      expect(
        GatePassTokenService.verifyPayload(
          payload: payload,
          keyBytes: testKey,
          nowEpochSec: exp,
        ),
        isFalse,
      );
      expect(
        GatePassTokenService.verifyPayload(
          payload: payload,
          keyBytes: testKey,
          nowEpochSec: exp + 100,
        ),
        isFalse,
      );
    });

    test('rejects tampered fields and wrong HMAC key', () {
      const iat = 1796000000;
      const exp = iat + 86400;
      final payload = makeValidPayload(iat: iat, exp: exp);

      final tamperedStudent = Map<String, dynamic>.from(payload)
        ..['student_id'] = 'child_99';
      expect(
        GatePassTokenService.verifyPayload(
          payload: tamperedStudent,
          keyBytes: testKey,
          nowEpochSec: iat + 60,
        ),
        isFalse,
      );

      final tamperedExpiry = Map<String, dynamic>.from(payload)
        ..['exp'] = exp + 999999;
      expect(
        GatePassTokenService.verifyPayload(
          payload: tamperedExpiry,
          keyBytes: testKey,
          nowEpochSec: iat + 60,
        ),
        isFalse,
      );

      final wrongKey = utf8.encode('different-attacker-key-value-here');
      expect(
        GatePassTokenService.verifyPayload(
          payload: payload,
          keyBytes: wrongKey,
          nowEpochSec: iat + 60,
        ),
        isFalse,
      );
    });
  });

  group('Parent API Contract Parsing', () {
    test('ChildProfile.fromJson parses nested mentor and class/section fields', () {
      final child = ChildProfile.fromJson({
        'id': 'stu_1',
        'name': 'Aarav Boora',
        'roll_number': '14',
        'class_name': 'Class 10',
        'section': 'Section A',
        'overall_attendance': 94.6,
        'mentor': {
          'id': 'm_1',
          'name': 'Mrs. Sunita Sharma',
          'phone': '+91 98450 12345',
        },
      });
      expect(child.id, 'stu_1');
      expect(child.program, 'Class 10');
      expect(child.semester, 'Section A');
      expect(child.mentorName, 'Mrs. Sunita Sharma');
      expect(child.mentorPhone, '+91 98450 12345');
    });

    test('PeriodAttendance.fromJson derives timeMarked from check_in_time and method', () {
      final period = PeriodAttendance.fromJson({
        'period_number': 'Period 1',
        'subject_name': 'Mathematics',
        'subject_code': 'MTH-10',
        'start_time': '09:00 AM',
        'end_time': '09:45 AM',
        'room': '10-A',
        'faculty_name': 'Mrs. Sunita Sharma',
        'status': 'present',
        'check_in_method': 'RFID Gate',
        'check_in_time': '09:02 AM',
      });
      expect(period.status, PeriodStatus.present);
      expect(period.timeMarked, '09:02 AM via RFID Gate');
    });

    test('WebSocketEvent.fromJson maps parent real-time event types', () {
      expect(
        WebSocketEvent.fromJson({'type': 'bus_transit_update'}).type,
        WsEventType.busTransitUpdate,
      );
      expect(
        WebSocketEvent.fromJson({'type': 'gate_scan_alert'}).type,
        WsEventType.gateScanAlert,
      );
      expect(
        WebSocketEvent.fromJson({'type': 'attendance_alert'}).type,
        WsEventType.attendanceAlert,
      );
      expect(
        WebSocketEvent.fromJson({'type': 'leave_status_updated'}).type,
        WsEventType.leaveStatusUpdated,
      );
      expect(
        WebSocketEvent.fromJson({'notification_type': 'broadcast'}).type,
        WsEventType.parentNotification,
      );
    });
  });

  group('Password Policy', () {
    test('rejects short, letter-only, and number-only passwords', () {
      expect(AppConfig.validateNewPassword('short1'), isNotNull);
      expect(AppConfig.validateNewPassword('onlyletters'), isNotNull);
      expect(AppConfig.validateNewPassword('1234567890'), isNotNull);
    });

    test('accepts 10+ characters with a letter and a number', () {
      expect(AppConfig.validateNewPassword('Parent2026!'), isNull);
      expect(AppConfig.validateNewPassword('a123456789'), isNull);
    });
  });

  group('WebSocket URL Sanitization', () {
    test('appends the ticket to relative paths', () {
      final url = CertificatePinning.buildWebSocketUrl(
        apiBaseUrl: 'https://api.example.com',
        wsPath: '/ws',
        ticket: 'tkt_123',
      );
      expect(url, 'wss://api.example.com/ws?ticket=tkt_123');
    });

    test('rejects cross-origin absolute WebSocket URLs', () {
      expect(
        () => CertificatePinning.buildWebSocketUrl(
          apiBaseUrl: 'https://api.example.com',
          wsPath: 'wss://evil.example.com/ws',
          ticket: 'tkt_123',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects cleartext WebSocket scheme', () {
      expect(
        () => CertificatePinning.buildWebSocketUrl(
          apiBaseUrl: 'https://api.example.com',
          wsPath: 'ws://api.example.com/ws',
          ticket: 'tkt_123',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('OTA Update URL Validation', () {
    test('accepts trusted HTTPS release origins and rejects untrusted/HTTP URLs', () {
      expect(
        AppUpdateService.isTrustedUpdateDownloadUrl(
          'https://github.com/TEJA9391/intelliattend-parents-app/releases/download/v2.4.0/app-release.apk',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedUpdateDownloadUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/app-release.apk',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedUpdateDownloadUrl(
          'https://api.intelliattend.app/releases/parent.apk',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedUpdateDownloadUrl(
          'http://github.com/TEJA9391/intelliattend-parents-app/releases/app-release.apk',
        ),
        isFalse,
      );
      expect(
        AppUpdateService.isTrustedUpdateDownloadUrl(
          'https://evil.example.com/app-release.apk',
        ),
        isFalse,
      );
    });
  });

  group('Payload Child Authorization Guard', () {
    test('accepts only authorized child IDs and rejects blanks/spoofed IDs', () {
      const authorized = ['stu_1', 'stu_2'];
      expect(ParentAuthorizationGuard.isAuthorizedChild('stu_1', authorized), isTrue);
      expect(ParentAuthorizationGuard.isAuthorizedChild(' stu_2 ', authorized), isTrue);
      expect(ParentAuthorizationGuard.isAuthorizedChild('stu_99', authorized), isFalse);
      expect(ParentAuthorizationGuard.isAuthorizedChild('', authorized), isFalse);
      expect(ParentAuthorizationGuard.isAuthorizedChild('   ', authorized), isFalse);
    });

    test('defers to server while authorized child list is still empty', () {
      expect(ParentAuthorizationGuard.isAuthorizedChild('stu_1', const []), isTrue);
      expect(ParentAuthorizationGuard.isAuthorizedChild('', const []), isFalse);
    });
  });

  group('Leave PIN Hashing & Lockout', () {
    test('stores a salted SHA-256 record, never the raw PIN', () {
      final record = LeavePinGuard.createRecord('1234');
      final parts = record.split(':');
      expect(parts.length, 3);
      expect(parts[0], 'v2');
      expect(parts[1].length, 32);
      expect(parts[2].length, 64);
      expect(record.contains('1234'), isFalse);
      expect(LeavePinGuard.isRecordedHash(record), isTrue);
    });

    test('verifies correct PIN and rejects wrong PIN with salt variance', () {
      final a = LeavePinGuard.createRecord('4821');
      final b = LeavePinGuard.createRecord('4821');
      expect(a, isNot(b));
      expect(LeavePinGuard.verifyPin('4821', a), isTrue);
      expect(LeavePinGuard.verifyPin('4821', b), isTrue);
      expect(LeavePinGuard.verifyPin('4822', a), isFalse);
      expect(LeavePinGuard.verifyPin('', a), isFalse);
      expect(LeavePinGuard.verifyPin('4821', null), isFalse);
    });

    test('supports one-time verification of legacy plaintext PINs', () {
      expect(LeavePinGuard.verifyPin('9911', '9911'), isTrue);
      expect(LeavePinGuard.verifyPin('9912', '9911'), isFalse);
      expect(LeavePinGuard.verifyPin('9911', 'corrupted'), isFalse);
    });

    test('computes lockout remaining time and readable countdown', () {
      expect(LeavePinGuard.remainingLockoutDuration(null), isNull);
      expect(
        LeavePinGuard.remainingLockoutDuration(10000, nowMs: 15000),
        isNull,
      );
      expect(
        LeavePinGuard.remainingLockoutDuration(70000, nowMs: 10000),
        const Duration(seconds: 60),
      );
      expect(LeavePinGuard.formatRemaining(const Duration(seconds: 65)), '1m 06s');
      expect(LeavePinGuard.formatRemaining(const Duration(seconds: 9)), '10s');
    });
  });

  group('Certificate Pinning Configuration', () {
    test('empty dotenv leaves production pinning unconfigured (fail-closed)', () {
      expect(CertificatePinning.isConfigured, isFalse);
      expect(CertificatePinning.pinnedHost, isNull);
    });
  });

  group('Bus Live-Tracking Notification Guard', () {
    test('allows only confirmed on-bus RFID states', () {
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'is_on_bus': true,
          'stage': 'boarded',
        }),
        isTrue,
      );
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'is_on_bus': 'true',
          'stage': 'in_transit',
        }),
        isTrue,
      );
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({'stage': 'boarded'}),
        isTrue,
      );
    });

    test('suppresses live tracking without RFID tap or on arrival', () {
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'type': 'bus_transit_update',
        }),
        isFalse,
      );
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'is_on_bus': false,
          'stage': 'in_transit',
        }),
        isFalse,
      );
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'is_on_bus': true,
          'stage': 'reached_school',
        }),
        isFalse,
      );
      expect(
        ParentTransitNotificationGuard.isConfirmedOnBus({
          'is_on_bus': 'false',
          'stage': 'boarded',
        }),
        isFalse,
      );
    });
  });

  group('Logout Credential Snapshot', () {
    test('captures session_id and Bearer token independently of local wipe', () {
      const credentials = ParentLogoutCredentials(
        deviceId: 'dev_1',
        fcmToken: 'fcm_token_1',
        authSessionId: 'sess_1',
        sessionToken: 'server_jwt',
        idToken: 'firebase_id_token',
      );
      expect(credentials.toLogoutBody(), {
        'fcm_token': 'fcm_token_1',
        'device_id': 'dev_1',
        'session_id': 'sess_1',
      });
      expect(credentials.authorizationToken, 'Bearer firebase_id_token');
    });

    test('falls back to server session token when Firebase token is absent', () {
      const credentials = ParentLogoutCredentials(
        sessionToken: 'server_jwt',
      );
      expect(credentials.authorizationToken, 'Bearer server_jwt');
      expect(credentials.toLogoutBody().containsKey('session_id'), isFalse);
    });
  });
}
