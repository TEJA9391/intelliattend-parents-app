import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Services/force_logout_service.dart';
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

/// Boot gate for the parent app.
///
/// Waits for Firebase Auth to restore its persisted state on cold launch,
/// opens Home directly when a verified session exists, and never bounces a
/// signed-in parent back to Login when offline or on transient server errors.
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

    // Firebase must be initialized before waiting on authStateChanges().
    try {
      await widget.firebaseReady;
    } catch (_) {}

    // Fast boot: Firebase restores currentUser synchronously on most launches.
    // Only wait briefly for the stream when there is no restored user yet.
    User? currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      try {
        currentUser = await FirebaseAuth.instance
            .authStateChanges()
            .first
            .timeout(const Duration(seconds: 1));
      } catch (_) {}
    }

    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await ParentSecureStorage.migrateLegacyPreferences(prefs);
    bool identityVerified = await ParentSecureStorage.isIdentityVerified();
    _verifiedParentName = await ParentSecureStorage.getParentFullName();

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

    // Server revalidation when online + token exists. Only a real 401
    // clears the session; timeouts / no-network / 5xx never log the user
    // out. Cached profile is display-only, never proof of auth.
    bool sessionRevokedByServer = false;
    if (hasParentSession) {
      bool online = false;
      try {
        final results = await Connectivity().checkConnectivity();
        online = results.any((r) => r != ConnectivityResult.none);
      } catch (_) {
        online = false;
      }
      if (online) {
        try {
          final dio = ApiClient().dio;
          await dio.get('/api/v1/parent/auth/verify-session');
        } on DioException catch (e) {
          if (e.response?.statusCode == 401) {
            sessionRevokedByServer = true;
            await ParentSecureStorage.clearAll();
            await ParentSecureStorage.setIdentityVerified(false);
            _verifiedParentName = null;
          }
          // other status codes / timeouts: keep cached access, never log out
        } catch (_) {
          // network/timeout: keep cached access, never log out
        }
      }
    }

    final bool hasDebugVerified = AppConfig.allowOfflineDemoAuth &&
        identityVerified &&
        _verifiedParentName != null &&
        _verifiedParentName!.trim().isNotEmpty;
    final bool hasSession = !sessionRevokedByServer &&
        (hasFirebaseSession || hasParentSession || hasDebugVerified);

    if (!hasSession) {
      final pendingLogoutNotice = ForceLogoutService.consumePendingNotice();
      if (!mounted) return;
      setState(() {
        _phase = _BootPhase.parentNameVerification;
        _bootMessage = pendingLogoutNotice;
      });
      _scheduleTimeSync();
      return;
    }

    // Legacy installs verified before UID binding existed: trust the
    // already-verified local state once and bind it to the current account.
    if (identityVerified && currentUser != null && verifiedAccountUid == null) {
      await ParentSecureStorage.setVerifiedAccountUid(currentUser.uid);
    }

    final cachedChildrenRaw = await ParentSecureStorage.readLinkedChildrenJson();
    final bool hasCachedProfile =
        (_verifiedParentName != null && _verifiedParentName!.trim().isNotEmpty) ||
        (cachedChildrenRaw != null && cachedChildrenRaw.trim().isNotEmpty);

    // Stay logged in and open Home directly when Firebase has a persisted user
    // (after account verification / with cached profile) or a valid local/demo
    // session. Background refresh of /api/v1/parent/auth/me and cached
    // guardian/students runs asynchronously in ParentController.
    if (hasDebugVerified ||
        (identityVerified && (hasFirebaseSession || hasParentSession)) ||
        (hasFirebaseSession && hasCachedProfile)) {
      if (!identityVerified && hasFirebaseSession && hasCachedProfile) {
        await ParentSecureStorage.setIdentityVerified(true);
      }
      if (!mounted) return;
      setState(() => _phase = _BootPhase.dashboard);
      _scheduleTimeSync();
      return;
    }

    // Onboarding verification was not completed yet (e.g. phone OTP done before
    // confirming guardian name & children). Keep the Firebase user signed in and
    // let them finish verification without signing out.
    if (!mounted) return;
    setState(() => _phase = _BootPhase.parentNameVerification);
    _scheduleTimeSync();
  }

  void _scheduleTimeSync() {
    try {
      TimeSyncService.bootstrap();
    } catch (_) {}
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
    return _buildSplash();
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

  Widget _buildSplash({String statusText = ''}) {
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
            if (statusText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                statusText,
                style: GoogleFonts.inter(
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  fontSize: 16,
                ),
              ),
            ],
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
