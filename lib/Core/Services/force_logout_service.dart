import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Core/Services/key_enrollment_service.dart';
import 'package:intelli_attend_faculty/Services/faculty_service.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';
import 'package:intelli_attend_faculty/Services/persistence_service.dart';
import 'package:intelli_attend_faculty/Services/websocket_service.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Auth/login_screen.dart';
import 'package:intelli_attend_faculty/main.dart';

/// Reasons the server may force-eject this client. Mirrors the Student app
/// enum so audit logs and UX strings stay aligned across roles.
enum ForceLogoutReason {
  sessionRevoked,
  deviceMismatch,
  accountBlocked,
  securityViolation,
  adminForceLogout,
  multipleDevicesDetected,
  appDeprecated,
}

/// Server-driven logout pipeline.
///
/// Triggered from the auth/security interceptors when a 401/403 indicates
/// the server has terminated this session (Redis kill switch, BLOCKED
/// status, device-mismatch, etc). Wipes every piece of local state in a
/// fixed order, then routes to the LoginScreen with a reason message.
///
/// Faculty version differs from Student: there is no PendingScansService
/// because faculty never queue offline scans.
class ForceLogoutService {
  static final ForceLogoutService _instance = ForceLogoutService._internal();
  factory ForceLogoutService() => _instance;
  ForceLogoutService._internal();

  static BuildContext? _navigatorContext;
  static bool _isExecuting = false;
  static String? _pendingNotice;

  /// Consumes any logout reason message once UnifiedAuthGate lands on login.
  static String? consumePendingNotice() {
    final msg = _pendingNotice;
    _pendingNotice = null;
    return msg;
  }

  /// Wired from `main.dart` `MaterialApp.builder` so the service can navigate
  /// from outside the widget tree (interceptor callbacks have no context).
  static void setNavigatorContext(BuildContext context) {
    _navigatorContext = context;
  }

  /// Performs a fail-closed teardown of the local session.
  ///
  /// This is the single choke point for server-side revocation, device
  /// mismatch, account suspension, security violations and mandatory updates.
  /// It must never silently no-op: if cleanup fails we still navigate away and
  /// leave the app on the unauthenticated gate.
  Future<void> execute({
    required ForceLogoutReason reason,
    String? message,
  }) async {
    if (_isExecuting) return;
    _isExecuting = true;

    final notice = (message == null || message.trim().isEmpty)
        ? _defaultMessage(reason)
        : message.trim();

    try {
      await wipeLocalState();

      _pendingNotice = notice;
      _navigateToLogin(notice);
    } finally {
      _isExecuting = false;
    }
  }

  /// Shared wipe function used by both server-driven force logout (401) and
  /// user-initiated logout. Clears all local session state in a fixed order.
  /// Does NOT perform network calls or navigation — callers handle those.
  Future<void> wipeLocalState() async {
    // 1. Stop realtime traffic first so queued callbacks cannot repopulate
    //    state while we are wiping it.
    try {
      WebSocketService().disconnect();
    } catch (_) {}

    // 2. Revoke the Firebase session. Server-issued parent tokens are cleared
    //    by ParentSecureStorage below.
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    // 3. Wipe encrypted and plaintext persistence, including the Hive
    //    encryption key, JWTs, cached children, health records and drafts.
    try {
      await PersistenceService.clearBackendToken();
    } catch (_) {}
    try {
      await PersistenceService().clearAllData();
    } catch (_) {}
    try {
      await ParentSecureStorage.clearAll();
    } catch (_) {}
    try {
      await FacultyService.resetToDefaults();
    } catch (_) {}

    // 4. Remove the hardware-bound signing key. A revoked or compromised
    //    device must re-enroll before it can sign requests again.
    try {
      await HardwareService.deleteKeyPair();
    } catch (_) {}
    try {
      HardwareService.clearCache();
    } catch (_) {}
    try {
      await KeyEnrollmentService.clearLocalState();
    } catch (_) {}

    // 5. Remove the local login flag explicitly in case prefs.clear() was
    //    partially blocked by the platform.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('is_logged_in');
    } catch (_) {}
  }

  String _defaultMessage(ForceLogoutReason reason) {
    switch (reason) {
      case ForceLogoutReason.sessionRevoked:
        return 'This device was signed out from another device';
      case ForceLogoutReason.deviceMismatch:
        return 'Security violation: Device mismatch detected. Use your registered device.';
      case ForceLogoutReason.accountBlocked:
        return 'Your account has been suspended due to a security violation. Contact administration.';
      case ForceLogoutReason.securityViolation:
        return 'Your session was terminated for security reasons.';
      case ForceLogoutReason.adminForceLogout:
        return 'An administrator has terminated your session. Please log in again.';
      case ForceLogoutReason.multipleDevicesDetected:
        return 'Login detected on another device. You have been signed out.';
      case ForceLogoutReason.appDeprecated:
        return 'This app version is no longer supported. Please update to the latest version.';
    }
  }

  void _navigateToLogin(String message) {
    final nav = IntelliAttendApp.navigatorKey.currentState ??
        (_navigatorContext != null && _navigatorContext!.mounted
            ? Navigator.maybeOf(_navigatorContext!, rootNavigator: true)
            : null);
    if (nav == null) {
      debugPrint('⚠️ ForceLogoutService: No navigator state, cannot redirect to login');
      return;
    }

    try {
      // `/login` rebuilds UnifiedAuthGate, which re-runs the authenticated
      // boot sequence and cannot be bypassed with a back gesture.
      nav.pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
    } catch (_) {
      nav.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => LoginScreen(initialError: message),
          settings: const RouteSettings(name: 'LoginScreen'),
        ),
        (route) => false,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = IntelliAttendApp.navigatorKey.currentContext ?? _navigatorContext;
      if (ctx == null || !ctx.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(ctx);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
    });
  }
}
