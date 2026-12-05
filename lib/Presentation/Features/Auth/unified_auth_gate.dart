import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Core/config/app_config.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';
import 'package:intelli_attend_faculty/Theme/app_theme.dart';
import 'package:intelli_attend_faculty/Services/time_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Parent/Screens/parent_main_navigation_screen.dart';
import '../Parent/Screens/parent_name_verification_screen.dart';

/// Boot phase state machine.
enum _BootPhase {
  initial,
  login,
  pending,
  parentNameVerification,
  dashboard,
}

/// Server verdict for the locally cached credential.
enum _SessionState { valid, pending, invalid }

class _SessionCheck {
  final _SessionState state;
  final String? message;

  const _SessionCheck(this.state, [this.message]);

  bool get isValid => state == _SessionState.valid;
}

/// Boot gate for the parent app.
///
/// It is the only authority on whether the dashboard may open. A local
/// "verified" flag is never sufficient: release builds require a live Firebase
/// session (or a server-issued token) that the server still accepts.
class UnifiedAuthGate extends StatefulWidget {
  final Future<void> persistenceFuture;
  final Future<void> firebaseReady;

  const UnifiedAuthGate({
    Key? key,
    required this.persistenceFuture,
    required this.firebaseReady,
  }) : super(key: key);

  @override
  State<UnifiedAuthGate> createState() => _UnifiedAuthGateState();
}

class _UnifiedAuthGateState extends State<UnifiedAuthGate> {
  _BootPhase _phase = _BootPhase.initial;
  String? _verifiedParentName;
  String? _bootMessage;
  bool _isBooting = false;

  @override
  void initState() {
    super.initState();
    _startBootSequence();
  }

  Future<void> _startBootSequence() async {
    if (_isBooting) return;
    _isBooting = true;
    try {
      await _runBootSequence();
    } finally {
      // The gate is re-runnable: "Check again", a successful login, or a
      // forced logout must be able to re-evaluate the session.
      _isBooting = false;
    }
  }

  Future<void> _runBootSequence() async {
    if (mounted && _phase != _BootPhase.initial) {
      setState(() => _phase = _BootPhase.initial);
    }

    try {
      await widget.persistenceFuture;
    } catch (_) {}

    // Firebase must be initialized before we inspect currentUser.
    try {
      await widget.firebaseReady;
    } catch (_) {}

    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await ParentSecureStorage.migrateLegacyPreferences(prefs);
    bool identityVerified = await ParentSecureStorage.isIdentityVerified();
    _verifiedParentName = await ParentSecureStorage.getParentFullName();

    final currentUser = FirebaseAuth.instance.currentUser;
    final bool hasFirebaseSession = currentUser != null;
    final String? verifiedAccountUid =
        await ParentSecureStorage.getVerifiedAccountUid();

    // The local verification flag is bound to the Firebase account that
    // completed onboarding. A different account on the same device never
    // inherits the previous parent's cached children or dashboard.
    if (identityVerified &&
        currentUser != null &&
        verifiedAccountUid != null &&
        verifiedAccountUid != currentUser.uid) {
      await ParentSecureStorage.clearAll();
      await ParentSecureStorage.setIdentityVerified(false);
      identityVerified = false;
      _verifiedParentName = null;
    }

    final bool hasParentSession =
        await ParentSecureStorage.hasValidSession();
    final bool hasDebugVerified = AppConfig.allowOfflineDemoAuth &&
        identityVerified &&
        _verifiedParentName != null &&
        _verifiedParentName!.trim().isNotEmpty;
    final bool hasSession =
        hasFirebaseSession || hasParentSession || hasDebugVerified;

    if (!hasSession) {
      if (!mounted) return;
      setState(() {
        _phase = _BootPhase.parentNameVerification;
        _bootMessage = null;
      });
      _scheduleTimeSync();
      return;
    }

    if (hasDebugVerified && !hasFirebaseSession && !hasParentSession) {
      if (!mounted) return;
      setState(() => _phase = _BootPhase.dashboard);
      _scheduleTimeSync();
      return;
    }

    final check = await _verifyServerSession(hasFirebaseSession);
    if (!mounted) return;

    if (check.state == _SessionState.pending) {
      // Authenticated, but the school has not activated/linked the guardian
      // record. Never grant dashboard access from a local flag.
      await ParentSecureStorage.setIdentityVerified(false);
      await ParentSecureStorage.setVerifiedAccountUid(null);
      await ParentSecureStorage.clearSessionToken();
      if (!mounted) return;
      setState(() {
        _phase = _BootPhase.pending;
        _bootMessage = check.message;
      });
      _scheduleTimeSync();
      return;
    }

    if (!check.isValid) {
      await _clearRejectedSession();
      if (!mounted) return;
      setState(() {
        _phase = _BootPhase.parentNameVerification;
        _bootMessage = check.message;
      });
      _scheduleTimeSync();
      return;
    }

    // Legacy installs verified before UID binding existed: trust the
    // already-verified local state once and bind it to the current account.
    if (identityVerified && currentUser != null && verifiedAccountUid == null) {
      await ParentSecureStorage.setVerifiedAccountUid(currentUser.uid);
    }

    if (!identityVerified ||
        _verifiedParentName == null ||
        _verifiedParentName!.trim().isEmpty) {
      // First login or previously incomplete onboarding: the verification
      // screen re-checks the server and fetches the authoritative guardian.
      setState(() => _phase = _BootPhase.parentNameVerification);
    } else {
      setState(() => _phase = _BootPhase.dashboard);
    }
    _scheduleTimeSync();
  }

  void _scheduleTimeSync() {
    try {
      TimeSyncService.bootstrap();
    } catch (_) {}
  }

  /// Revalidates the cached credential against the server.
  ///
  /// Explicit 401/403 revocations fail closed. A missing/undecodable opaque
  /// token or an unreachable server falls back to the locally enforced expiry
  /// so the parent is not locked out while offline. Pending/suspended accounts
  /// are reported separately because they must not be treated as a transient
  /// network failure.
  Future<_SessionCheck> _verifyServerSession(bool hasFirebaseSession) async {
    try {
      String? idToken;
      if (hasFirebaseSession) {
        try {
          idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
        } catch (_) {}
      }
      if (idToken == null || idToken.isEmpty) {
        final stored = await ParentSecureStorage.getSessionToken();
        if (stored != null && stored.split('.').length == 3) {
          idToken = stored;
        }
      }
      if (idToken == null || idToken.isEmpty) {
        // Opaque server-issued token: expiry is enforced locally by
        // ParentSecureStorage.hasValidSession().
        return const _SessionCheck(_SessionState.valid);
      }

      final device = await HardwareService.getDeviceSnapshot();
      final response = await ApiClient().dio.post(
        '/api/v1/parent/auth/verify-session',
        data: {
          'token': idToken,
          'role': 'parent',
          'device_info': {
            'device_id': device.deviceId,
            'device_fingerprint': device.fingerprint,
            'brand': device.brand,
            'manufacturer': device.manufacturer,
            'model': device.model,
            'os_version': device.osVersion,
            'biometrics_enabled': device.hasScreenLock,
            'is_rooted': device.isRooted,
            'app_version': device.appVersion,
          },
        },
        // Handle 401/403 here rather than letting the auth interceptor start a
        // global logout while the gate is still resolving.
        options: Options(
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      final statusCode = response.statusCode ?? 0;
      if (statusCode == 401 || statusCode == 403) {
        debugPrint('[AuthGate] Server rejected cached session ($statusCode)');
        return const _SessionCheck(
          _SessionState.invalid,
          'Your session is no longer valid. Please sign in again.',
        );
      }
      // 404/501: endpoint not deployed yet. 5xx/429: transient. Rely on the
      // locally stored token expiry rather than logging the parent out, while
      // failing closed on unexpected 4xx client/session rejections (e.g. 400/422).
      if (statusCode == 404 ||
          statusCode == 501 ||
          statusCode == 429 ||
          statusCode >= 500) {
        return const _SessionCheck(_SessionState.valid);
      }
      if (statusCode != 200) {
        return const _SessionCheck(
          _SessionState.invalid,
          'Your session could not be verified. Please sign in again.',
        );
      }

      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : body;
      final status =
          (data['status'] ?? data['auth_status'] ?? '').toString().toLowerCase();

      if (data['valid'] == false || data['authenticated'] == false) {
        return const _SessionCheck(_SessionState.invalid);
      }
      if (status.isEmpty) {
        // A 200 from the verification endpoint must carry an explicit verdict.
        // Accept legacy boolean envelopes, otherwise fail closed rather than
        // treating an unrecognized payload as proof of a valid session.
        if (data['valid'] == true || data['authenticated'] == true) {
          return const _SessionCheck(_SessionState.valid);
        }
        return const _SessionCheck(
          _SessionState.invalid,
          'The school server returned an unrecognized response. Please sign in again.',
        );
      }
      if (status == 'authenticated' || status == 'active') {
        return const _SessionCheck(_SessionState.valid);
      }
      if (status == 'registration_required' ||
          status == 'not_found' ||
          status == 'pending' ||
          status == 'inactive') {
        return const _SessionCheck(
          _SessionState.pending,
          'Your parent account is not active or is not linked to a student yet. Please contact the school office.',
        );
      }
      if (status == 'device_mismatch' || status == 'device_missing') {
        return const _SessionCheck(
          _SessionState.invalid,
          'This device is not the one registered to your parent account. Contact the school office to reset it.',
        );
      }
      if (status == 'suspended') {
        return const _SessionCheck(
          _SessionState.invalid,
          'Your parent account has been suspended. Please contact the school office.',
        );
      }
      if (status == 'invalid' ||
          status == 'revoked' ||
          status == 'unauthenticated') {
        return const _SessionCheck(
          _SessionState.invalid,
          'Your session is no longer valid. Please sign in again.',
        );
      }
      // Unknown verdicts never grant access.
      return const _SessionCheck(
        _SessionState.invalid,
        'The school server could not confirm this session. Please sign in again.',
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        return const _SessionCheck(_SessionState.invalid);
      }
      debugPrint('[AuthGate] Session revalidation unavailable: $code');
      return const _SessionCheck(_SessionState.valid);
    } catch (e) {
      debugPrint('[AuthGate] Session revalidation error: $e');
      return const _SessionCheck(_SessionState.valid);
    }
  }

  Future<void> _clearRejectedSession() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    await ParentSecureStorage.clearSessionToken();
    await ParentSecureStorage.setIdentityVerified(false);
    await ParentSecureStorage.setVerifiedAccountUid(null);
    _verifiedParentName = null;
  }

  Future<void> _handleSignOutToLogin() async {
    await _clearRejectedSession();
    if (!mounted) return;
    setState(() {
      _phase = _BootPhase.parentNameVerification;
      _bootMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _BootPhase.pending) {
      return _buildPendingScreen();
    }
    if (_phase == _BootPhase.login ||
        _phase == _BootPhase.parentNameVerification) {
      return ParentNameVerificationScreen(
        initialName: _verifiedParentName,
        initialError: _bootMessage,
        onVerified: (parentName) {
          if (!mounted) return;
          setState(() {
            _verifiedParentName = parentName;
            _bootMessage = null;
            _phase = _BootPhase.dashboard;
          });
        },
      );
    }
    if (_phase == _BootPhase.dashboard) {
      return ParentMainNavigationScreen(initialParentName: _verifiedParentName);
    }
    return _buildSplash(statusText: "Starting IntelliAttend Parent...");
  }

  Widget _buildPendingScreen() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final subColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.hourglass_top_rounded,
                    color: Color(0xFFF59E0B),
                    size: 34,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'Account pending',
                  style: GoogleFonts.inter(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text(context),
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _bootMessage ??
                      'Your parent account is not active yet. Please contact the school office.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    height: 1.5,
                    color: subColor,
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isBooting ? null : _startBootSequence,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Check again',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _isBooting ? null : _handleSignOutToLogin,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: subColor,
                      side: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.16)
                            : const Color(0xFFCBD5E1),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Sign in with another account',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSplash({required String statusText}) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 240,
              height: 200,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 32),
            Text(
              "IntelliAttend Parent",
              style: GoogleFonts.inter(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            if (statusText.isNotEmpty)
              Text(
                statusText,
                style: GoogleFonts.inter(
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  fontSize: 16,
                ),
              ),
            const SizedBox(height: 48),
            Container(
              width: 120,
              height: 6,
              decoration: BoxDecoration(
                color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: const LinearProgressIndicator(
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF84CC16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
