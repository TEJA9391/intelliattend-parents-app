import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intelli_attend_faculty/Core/Network/api_client.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Core/Services/key_enrollment_service.dart';
import 'package:intelli_attend_faculty/Services/permission_service.dart';
import 'package:intelli_attend_faculty/Services/time_sync_service.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';
import 'package:intelli_attend_faculty/Services/persistence_service.dart';

enum SecurityState { checking, permissionsMissing, authenticating, ready, compromised }

class SecurityController extends ChangeNotifier with WidgetsBindingObserver {
  static SecurityController? _instance;

  /// App stays unlocked (fingerprint/biometric app lock disabled).
  bool _isLocked = false;
  bool get isLocked => _isLocked;

  final bool _isAuthenticating = false;
  bool get isAuthenticating => _isAuthenticating;

  bool _isCompromised = false;
  bool get isCompromised => _isCompromised;

  String _violationReason = '';
  String get violationReason => _violationReason;

  final bool _bypassDetected = false;
  bool get bypassDetected => _bypassDetected;

  String? _deviceFingerprint;
  String? get deviceFingerprint => _deviceFingerprint;

  bool _initialCheckComplete = false;
  AppLifecycleState _lifecycleState = WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
  AppLifecycleState get lifecycleState => _lifecycleState;

  bool get biometricLockEnabled => false;

  SecurityState get state {
    if (_isCompromised) return SecurityState.compromised;
    if (!_initialCheckComplete) return SecurityState.checking;
    if (_isAuthenticating) return SecurityState.authenticating;
    if (_isLocked) return SecurityState.permissionsMissing;
    return SecurityState.ready;
  }

  bool _notificationsOk = false;
  bool _autoTimeOk = true;
  bool _autoTimeZoneOk = true;
  bool _timezoneIndiaOk = true;

  bool _getCachedPermission(String key, {bool defaultValue = false}) {
    if (PersistenceService.isInitialized) {
      return PersistenceService.prefs.getBool('security_pillar_$key') ?? defaultValue;
    }
    return defaultValue;
  }

  bool get notificationsOk => _initialCheckComplete ? _notificationsOk : _getCachedPermission('notifications');
  bool get autoTimeOk => _initialCheckComplete ? _autoTimeOk : _getCachedPermission('autoTime', defaultValue: true);
  bool get autoTimeZoneOk => _initialCheckComplete ? _autoTimeZoneOk : _getCachedPermission('autoTimeZone', defaultValue: true);
  bool get timezoneIndiaOk => _initialCheckComplete ? _timezoneIndiaOk : _getCachedPermission('timezoneIndia', defaultValue: true);

  bool get arePermissionsOk => notificationsOk;

  SecurityController() {
    _instance = this;
    _clearLegacyBiometricLock();
    _performInitialSecurityCheck();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _clearLegacyBiometricLock() async {
    _isLocked = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey('biometric_lock_enabled')) {
        await prefs.setBool('biometric_lock_enabled', false);
      }
    } catch (_) {}
  }

  static Future<void> enableDefaultLockForVerifiedParent() async {}

  Future<void> setBiometricLockEnabled(bool enabled) async {
    await _clearLegacyBiometricLock();
    _safeNotify();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;

    if (state == AppLifecycleState.resumed) {
      HardwareService.clearCache();
      Future.delayed(const Duration(milliseconds: 100), () async {
        await _performInitialSecurityCheck();
        await TimeSyncService.compensateDrift();
        await performSecurityAudit();
      });
    }
  }

  void unlock() {
    _isLocked = false;
    _safeNotify();
  }

  void lock() {}

  static void resetAll() {
    final inst = _instance;
    if (inst == null) return;
    inst._isLocked = false;
    inst._isCompromised = false;
    inst._violationReason = '';
    inst._initialCheckComplete = false;
    inst._checkPermissionsSilently();
    inst._safeNotify();
  }

  Future<bool> authenticate() async {
    _isLocked = false;
    _safeNotify();
    return true;
  }

  void _safeNotify() {
    if (!hasListeners) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hasListeners) notifyListeners();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _performInitialSecurityCheck() async {
    try {
      final snapshot = await HardwareService.getDeviceSnapshot();
      _deviceFingerprint = snapshot.fingerprint;

      if (snapshot.isRooted) {
        _isCompromised = true;
        _violationReason = "SEC_ROOT_DETECTED";
        await executeScorchedEarth('SEC_ROOT_DETECTED');
        _initialCheckComplete = true;
        _safeNotify();
        return;
      }

      await _checkPermissionsSilently();
      _initialCheckComplete = true;
      _safeNotify();
    } catch (e) {
      _initialCheckComplete = true;
      _safeNotify();
      debugPrint('Security Init Error: $e');
    }
  }

  Future<void> performSecurityAudit() async {
    if (!wasCompromised) {
      final snapshot = await HardwareService.getDeviceSnapshot();
      if (snapshot.isRooted) {
        _isCompromised = true;
        _violationReason = "SEC_ROOT_DETECTED";
        await executeScorchedEarth('SEC_ROOT_DETECTED');
        _safeNotify();
        return;
      }
    }

    await _checkPermissionsSilently();
  }

  bool get wasCompromised => _isCompromised;

  Future<bool> verifyIntegrityOnScan() async {
    try {
      final snapshot = await HardwareService.getDeviceSnapshot(forceRefresh: true);
      if (snapshot.isRooted) {
        _isCompromised = true;
        _violationReason = 'SEC_ROOT_DETECTED_SCAN';
        await executeScorchedEarth('SEC_ROOT_DETECTED_SCAN');
        _safeNotify();
        return false;
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> autoRequestPermissions() async {
    if (arePermissionsOk) return;
    debugPrint('🔒 Security: Auto-Requesting Pillars...');
    await PermissionService().requestAll();
    await _checkPermissionsSilently();
  }

  Future<void> _checkPermissionsSilently() async {
    final service = PermissionService();
    _notificationsOk = await service.isNotificationGranted();
    _autoTimeOk = await HardwareService.isAutoTimeEnabled();
    _autoTimeZoneOk = await HardwareService.isAutoTimeZoneEnabled();
    _timezoneIndiaOk = _isIndiaTimezone();
    _safeNotify();
  }

  bool _isIndiaTimezone() {
    final int offsetMin = DateTime.now().timeZoneOffset.inMinutes;
    return offsetMin == 330;
  }

  Future<void> executeScorchedEarth(String reason) async {
    try {
      final monotonic = await HardwareService.getMonotonicTime();
      final deviceId = _deviceFingerprint ?? 'unknown';

      String? sig;
      String? pub;

      if (await HardwareService.isKeyPairGenerated()) {
        pub = await HardwareService.getPublicKey();
        sig = await HardwareService.signPayload('$reason:$monotonic');
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final isRooted = reason.toUpperCase().contains('ROOT');
        final isTampered =
            reason.toUpperCase().contains('TAMPER') || !isRooted;
        try {
          await ApiClient().dio.post(
            '/api/v1/parent/device/compromised',
            options: Options(headers: {
              'Content-Type': 'application/json',
              'X-Device-ID': deviceId,
            }),
            data: {
              'device_id': deviceId,
              'rooted': isRooted,
              'tampered': isTampered,
              'reason': reason,
              'details': {
                'email': user.email,
                'monotonic_timestamp_ms': monotonic,
                'public_key': pub ?? '',
                'signature': sig ?? '',
              },
            },
          );
        } catch (_) {}
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {}
      }

      // A compromised device must not keep cached child data, health records,
      // JWTs or the Hive key. The overlay blocks the UI; this removes the data
      // so a restart cannot reveal it.
      try {
        await PersistenceService().clearAllData();
      } catch (_) {}
      try {
        await ParentSecureStorage.clearAll();
      } catch (_) {}

      await HardwareService.deleteKeyPair();
      await KeyEnrollmentService.revoke();
    } catch (_) {}
  }
}
