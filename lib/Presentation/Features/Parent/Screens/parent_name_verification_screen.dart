import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../Core/Network/api_client.dart';
import '../../../../Core/Services/hardware_service.dart';
import '../../../../Core/config/app_config.dart';
import '../../../../Services/parent_secure_storage.dart';
import '../../../../Services/sync_fcm_handler.dart';
import '../../../../Theme/app_theme.dart';
import '../Models/parent_models.dart';

enum _VerificationStep { details, otpVerify, confirmChildren }

class ParentNameVerificationScreen extends StatefulWidget {
  final Function(String parentName) onVerified;
  final String? initialName;
  final String? initialError;

  const ParentNameVerificationScreen({
    super.key,
    required this.onVerified,
    this.initialName,
    this.initialError,
  });

  @override
  State<ParentNameVerificationScreen> createState() =>
      _ParentNameVerificationScreenState();
}

class _ParentNameVerificationScreenState
    extends State<ParentNameVerificationScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  _VerificationStep _step = _VerificationStep.details;
  bool _isLoading = false;
  bool _usedOfflineFallback = false;
  String? _errorMessage;
  String _enteredParentName = '';
  String _enteredPhone = '';
  String _e164Phone = '';
  String? _verificationId;
  int? _resendToken;
  int _resendCooldown = 0;
  Timer? _resendTimer;
  String? _verifiedSessionId;
  String? _pendingSessionToken;
  DateTime? _pendingSessionExpiresAt;
  Map<String, dynamic>? _matchedGuardian;
  List<ChildProfile> _matchedChildren = [];

  @override
  void initState() {
    super.initState();
    _errorMessage = widget.initialError;
    if (widget.initialName != null && widget.initialName!.trim().isNotEmpty) {
      _nameController.text = widget.initialName!.trim();
    }
    _prefillSavedPhone();
  }

  Future<void> _prefillSavedPhone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await ParentSecureStorage.migrateLegacyPreferences(prefs);
      final phone = await ParentSecureStorage.getParentPhone();
      if (phone.isNotEmpty && mounted && _phoneController.text.isEmpty) {
        _phoneController.text = phone;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    _phoneFocusNode.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _otpValue => _otpControllers.map((c) => c.text).join();

  String get _maskedPhone {
    final digits = _digitsOnly(_enteredPhone);
    if (digits.length >= 4) {
      final last4 = digits.substring(digits.length - 4);
      return '+91 •••••• $last4';
    }
    return _enteredPhone;
  }

  String _toE164Phone(String rawPhone) {
    final trimmed = rawPhone.trim();
    final digits = _digitsOnly(trimmed);
    if (trimmed.startsWith('+') && digits.length >= 10) {
      return '+$digits';
    }
    if (digits.length == 10) {
      return '+91$digits';
    }
    if (digits.length == 12 && digits.startsWith('91')) {
      return '+$digits';
    }
    return '+$digits';
  }

  void _startResendCooldown([int seconds = 30]) {
    _resendTimer?.cancel();
    if (mounted) setState(() => _resendCooldown = seconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  void _clearOtpBoxes() {
    for (final c in _otpControllers) {
      c.clear();
    }
  }

  String _digitsOnly(String value) => value.replaceAll(RegExp(r'\D'), '');

  /// Compares the typed guardian name with the server-authoritative record,
  /// ignoring case, punctuation and whitespace differences.
  bool _nameMatchesRecord(String typed, String recorded) {
    if (recorded.trim().isEmpty) return true;
    String normalize(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return normalize(typed) == normalize(recorded);
  }

  /// Compares the last 10 digits so "+91 93910 55878" and "9391055878" match.
  bool _phoneMatchesRecord(String typed, String recorded) {
    if (recorded.trim().isEmpty) return true;
    String tail(String value) {
      final digits = _digitsOnly(value);
      return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    }

    return tail(typed) == tail(recorded);
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _errorMessage = message;
    });
  }

  void _showStatusError(String status, Map<String, dynamic> data) {
    final detail = (data['message'] ?? data['detail'] ?? '').toString().trim();
    if (status == 'registration_required' ||
        status == 'not_found' ||
        status == 'pending' ||
        status == 'inactive') {
      _showError(
        'Your parent account is not active or is not linked to a student yet. Please contact the school office.',
      );
      return;
    }
    if (status == 'device_mismatch' || status == 'device_missing') {
      _showError(
        'This device is not the one registered to your parent account. Contact the school office to reset it.',
      );
      return;
    }
    if (status == 'suspended') {
      _showError(
        'Your parent account has been suspended. Please contact the school office.',
      );
      return;
    }
    _showError(
      detail.isNotEmpty && detail.length > 3
          ? detail
          : 'The school server could not verify this parent account.',
    );
  }

  List<ChildProfile> _buildOfflineFallbackChildren(String surname) {
    return [
      ChildProfile(
        id: 'child_1',
        name: 'Aarav $surname',
        rollNumber: '14',
        program: 'Class 10',
        semester: 'Section A',
        avatarUrl: 'preset:aarav',
        bloodGroup: 'O+ve',
        mentorName: 'Mrs. Sunita Sharma',
        mentorPhone: '+91 98450 12345',
        overallAttendance: 94.6,
      ),
      ChildProfile(
        id: 'child_2',
        name: 'Ananya $surname',
        rollNumber: '22',
        program: 'Class 7',
        semester: 'Section B',
        avatarUrl: 'preset:ananya',
        bloodGroup: 'B+ve',
        mentorName: 'Mrs. Kavita Reddy',
        mentorPhone: '+91 98450 67890',
        overallAttendance: 91.2,
      ),
      ChildProfile(
        id: 'child_3',
        name: 'Rohan $surname',
        rollNumber: '08',
        program: 'Class 4',
        semester: 'Section C',
        avatarUrl: 'preset:aarav',
        bloodGroup: 'A+ve',
        mentorName: 'Mrs. Meera Roy',
        mentorPhone: '+91 98450 44556',
        overallAttendance: 96.4,
      ),
    ];
  }

  Future<void> _handleVerifyAccount() async {
    if (_isLoading) return;
    final rawName = _nameController.text.trim();
    final rawPhone = _phoneController.text.trim();
    final phoneDigits = _digitsOnly(rawPhone);

    if (rawName.isEmpty) {
      setState(() => _errorMessage = 'Please enter your full name.');
      return;
    }

    final words =
        rawName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length < 2) {
      setState(() {
        _errorMessage =
            'Please enter your full name with surname (e.g. Rajesh Sharma) so school records can match your children.';
      });
      return;
    }

    if (phoneDigits.length < 10) {
      setState(() {
        _errorMessage =
            'Please enter your registered 10-digit phone number to verify your parent record.';
      });
      return;
    }

    final e164 = _toE164Phone(rawPhone);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _usedOfflineFallback = false;
      _enteredParentName = rawName;
      _enteredPhone = rawPhone;
      _e164Phone = e164;
    });

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null &&
        currentUser.phoneNumber != null &&
        _phoneMatchesRecord(rawPhone, currentUser.phoneNumber!)) {
      await _verifySessionWithServer(rawName, rawPhone);
      return;
    }

    await _sendFirebasePhoneOtp();
  }

  Future<void> _sendFirebasePhoneOtp({bool isResend = false}) async {
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: _e164Phone,
        timeout: const Duration(seconds: 60),
        forceResendingToken: isResend ? _resendToken : null,
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            await FirebaseAuth.instance.signInWithCredential(credential);
            await _verifySessionWithServer(_enteredParentName, _enteredPhone);
          } catch (e) {
            debugPrint('[ParentAuth] Auto phone verification failed: $e');
            if (!mounted) return;
            _showError('Phone verification failed. Please enter the OTP manually.');
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('[ParentAuth] verifyPhoneNumber failed (${e.code}): ${e.message}');
          if (AppConfig.allowOfflineDemoAuth) {
            _clearOtpBoxes();
            _startResendCooldown(30);
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _usedOfflineFallback = true;
              _errorMessage = null;
              _step = _VerificationStep.otpVerify;
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _otpFocusNodes.first.requestFocus();
            });
            return;
          }
          _showError(
            e.message ?? 'Could not send OTP to $_maskedPhone. Please try again.',
          );
        },
        codeSent: (String verificationId, int? resendToken) {
          _verificationId = verificationId;
          _resendToken = resendToken;
          _clearOtpBoxes();
          _startResendCooldown(30);
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _usedOfflineFallback = false;
            _errorMessage = null;
            _step = _VerificationStep.otpVerify;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _otpFocusNodes.first.requestFocus();
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      debugPrint('[ParentAuth] verifyPhoneNumber exception: $e');
      if (AppConfig.allowOfflineDemoAuth) {
        _clearOtpBoxes();
        _startResendCooldown(30);
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _usedOfflineFallback = true;
          _errorMessage = null;
          _step = _VerificationStep.otpVerify;
        });
        return;
      }
      _showError('Unable to start phone verification. Please check your connection.');
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (_isLoading) return;
    final otp = _otpValue.trim();
    if (otp.length != 6) {
      setState(() => _errorMessage = 'Please enter the 6-digit OTP.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    if (_usedOfflineFallback && AppConfig.allowOfflineDemoAuth) {
      if (await _tryDevServerLogin(_enteredParentName, _enteredPhone)) {
        return;
      }
      final words = _enteredParentName
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      final surname = words.isNotEmpty ? words.last : 'Parent';
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _matchedGuardian = null;
        _matchedChildren = _buildOfflineFallbackChildren(surname);
        _step = _VerificationStep.confirmChildren;
      });
      return;
    }

    final verificationId = _verificationId;
    if (verificationId == null || verificationId.isEmpty) {
      _showError('OTP session expired. Please request a new code.');
      return;
    }

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: otp,
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      _showError(
        e.code == 'invalid-verification-code'
            ? 'Invalid 6-digit OTP code. Please check and try again.'
            : (e.message ?? 'OTP verification failed. Please try again.'),
      );
      return;
    } catch (_) {
      _showError('OTP verification failed. Please try again.');
      return;
    }

    await _verifySessionWithServer(_enteredParentName, _enteredPhone);
  }

  Future<Map<String, dynamic>> _buildDevicePayload() async {
    final device = await HardwareService.getDeviceSnapshot(forceRefresh: true);
    final platformName = Platform.isIOS ? 'ios' : 'android';
    final modelLabel = '${device.manufacturer} ${device.model}'.trim();
    return {
      'device_id': device.deviceId,
      'device_fingerprint': device.fingerprint,
      'device_model': modelLabel.isNotEmpty ? modelLabel : device.model,
      'platform': platformName,
      'app_version': device.appVersion,
      'device_info': {
        'device_id': device.deviceId,
        'device_fingerprint': device.fingerprint,
        'brand': device.brand,
        'manufacturer': device.manufacturer,
        'model': device.model,
        'platform': platformName,
        'os_version': device.osVersion,
        'biometrics_enabled': device.hasScreenLock,
        'is_rooted': device.isRooted,
        'app_version': device.appVersion,
      },
    };
  }

  Future<bool> _tryDevServerLogin(String rawName, String rawPhone) async {
    if (!AppConfig.allowOfflineDemoAuth) return false;
    try {
      final payload = await _buildDevicePayload();
      payload['name'] = rawName;
      payload['phone'] = rawPhone;
      final response = await ApiClient().dio.post(
        '/api/v1/parent/auth/dev-login',
        data: payload,
      );
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : const <String, dynamic>{};
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : body;
      final sessionToken =
          (data['session_token'] ?? body['session_token'])?.toString().trim();
      final sessionId =
          (data['session_id'] ?? body['session_id'])?.toString().trim();
      final expiresInRaw = data['expires_in'] ?? body['expires_in'];
      final expiresInSec = expiresInRaw is num ? expiresInRaw.toInt() : 7200;
      final userMap = data['user'] is Map
          ? Map<String, dynamic>.from(data['user'] as Map)
          : null;
      final guardian = data['guardian'] is Map
          ? Map<String, dynamic>.from(data['guardian'] as Map)
          : userMap;
      final rawStudents = data['students'] is List
          ? data['students'] as List
          : (data['children'] is List
              ? data['children'] as List
              : const []);
      final children = rawStudents
          .whereType<Map>()
          .map((e) => ChildProfile.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id.isNotEmpty && c.name.isNotEmpty)
          .toList();
      if (sessionToken == null ||
          sessionToken.isEmpty ||
          guardian == null ||
          children.isEmpty) {
        return false;
      }
      final recordedName =
          (guardian['name'] ?? userMap?['name'] ?? '').toString().trim();
      final recordedPhone =
          (guardian['phone'] ?? userMap?['phone'] ?? '').toString().trim();
      if (!mounted) return false;
      setState(() {
        _isLoading = false;
        _usedOfflineFallback = false;
        _verifiedSessionId =
            (sessionId != null && sessionId.isNotEmpty) ? sessionId : null;
        _pendingSessionToken = sessionToken;
        _pendingSessionExpiresAt =
            DateTime.now().toUtc().add(Duration(seconds: expiresInSec));
        _enteredParentName = recordedName.isNotEmpty ? recordedName : rawName;
        _enteredPhone = recordedPhone.isNotEmpty ? recordedPhone : rawPhone;
        _matchedGuardian = guardian;
        _matchedChildren = children;
        _step = _VerificationStep.confirmChildren;
      });
      return true;
    } catch (e) {
      debugPrint('[ParentAuth] dev-login unavailable: $e');
      return false;
    }
  }

  Future<void> _verifySessionWithServer(String rawName, String rawPhone) async {
    final words =
        rawName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (await _tryDevServerLogin(rawName, rawPhone)) return;
      _showError('Your sign-in session has expired. Please try again.');
      return;
    }

    try {
      final idToken = await user.getIdToken(true);
      if (idToken == null || idToken.isEmpty) {
        _showError('Your sign-in session is no longer valid. Please try again.');
        return;
      }

      final payload = await _buildDevicePayload();
      payload['token'] = idToken;
      final response = await ApiClient().dio.post(
        '/api/v1/parent/auth/verify-session',
        data: payload,
      );

      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : const <String, dynamic>{};
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : body;

      final status =
          (data['status'] ?? data['auth_status'] ?? '').toString().toLowerCase();
      final isVerifiedStatus = status == 'authenticated' ||
          status == 'active' ||
          status == 'verified' ||
          status == 'ok' ||
          data['authenticated'] == true ||
          data['valid'] == true;
      if (!isVerifiedStatus) {
        _showStatusError(status, data);
        return;
      }

      final userMap = data['user'] is Map
          ? Map<String, dynamic>.from(data['user'] as Map)
          : null;
      final guardian = data['guardian'] is Map
          ? Map<String, dynamic>.from(data['guardian'] as Map)
          : userMap;
      final rawSessionId =
          (data['session_id'] ?? body['session_id'] ?? guardian?['session_id'])
              ?.toString()
              .trim();
      final verifiedSessionId =
          (rawSessionId != null && rawSessionId.isNotEmpty)
              ? rawSessionId
              : null;
      if (guardian != null &&
          verifiedSessionId != null &&
          guardian['session_id'] == null) {
        guardian['session_id'] = verifiedSessionId;
      }
      final rawStudents = data['students'] is List
          ? data['students'] as List
          : (data['children'] is List
              ? data['children'] as List
              : (data['items'] is List ? data['items'] as List : const []));
      final children = rawStudents
          .whereType<Map>()
          .map((e) => ChildProfile.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id.isNotEmpty && c.name.isNotEmpty)
          .toList();

      if (guardian == null || children.isEmpty) {
        _showError(
          'Your account is signed in, but the school has not linked any students to it yet. Please contact the school office.',
        );
        return;
      }

      final recordedName =
          (guardian['name'] ?? userMap?['name'] ?? '').toString().trim();
      final recordedPhone =
          (guardian['phone'] ?? userMap?['phone'] ?? '').toString().trim();
      if (!_nameMatchesRecord(rawName, recordedName)) {
        _showError(
          'The name you entered does not match the guardian record linked to this account.',
        );
        return;
      }
      if (!_phoneMatchesRecord(rawPhone, recordedPhone)) {
        _showError(
          'The phone number you entered does not match the guardian record linked to this account.',
        );
        return;
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _usedOfflineFallback = false;
        _verifiedSessionId = verifiedSessionId;
        _enteredParentName = recordedName.isNotEmpty ? recordedName : rawName;
        _enteredPhone = recordedPhone.isNotEmpty ? recordedPhone : rawPhone;
        _matchedGuardian = guardian;
        _matchedChildren = children;
        _step = _VerificationStep.confirmChildren;
      });
      return;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final respData = e.response?.data;
      final errorCode = respData is Map
          ? (respData['error_code'] ?? respData['code'] ?? respData['error'] ?? '')
              .toString()
              .toUpperCase()
          : '';
      final detail = respData is Map
          ? (respData['detail'] ?? respData['message'] ?? '').toString().trim()
          : '';

      if (errorCode == 'PARENT_ROLE_REQUIRED' ||
          errorCode == 'GUARDIAN_NOT_LINKED' ||
          errorCode == 'STUDENT_NOT_FOUND') {
        _showError(
          detail.isNotEmpty
              ? detail
              : errorCode == 'PARENT_ROLE_REQUIRED'
                  ? 'This account does not have a parent portal role.'
                  : 'No linked student profile was found for this guardian.',
        );
        return;
      }
      if (code == 401 || code == 403) {
        _showError(
          detail.isNotEmpty
              ? detail
              : 'Your phone number is not authorized for a parent account.',
        );
        return;
      }
      if (code != null && code != 404 && code != 501 && code < 500) {
        _showError(
          detail.isNotEmpty
              ? detail
              : 'The school server could not verify this parent account.',
        );
        return;
      }
      debugPrint('[ParentAuth] verify-session unavailable ($code $errorCode): $detail');
    } catch (e) {
      debugPrint('[ParentAuth] verify-session failed: $e');
    }

    // Demo fallback only when debug or explicitly enabled via build flag.
    if (!AppConfig.allowOfflineDemoAuth) {
      _showError(
        'Unable to verify your parent record with the school server. Check your connection and try again.',
      );
      return;
    }

    if (await _tryDevServerLogin(rawName, rawPhone)) {
      return;
    }

    final surname = words.isNotEmpty ? words.last : 'Parent';
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _usedOfflineFallback = true;
      _verifiedSessionId = null;
      _pendingSessionToken = null;
      _pendingSessionExpiresAt = null;
      _enteredParentName = rawName;
      _enteredPhone = rawPhone;
      _matchedGuardian = null;
      _matchedChildren = _buildOfflineFallbackChildren(surname);
      _step = _VerificationStep.confirmChildren;
    });
  }

  Future<void> _handleConfirmChildren() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final uid = FirebaseAuth.instance.currentUser?.uid;
    final hasServerToken =
        _pendingSessionToken != null && _pendingSessionToken!.isNotEmpty;
    if (!_usedOfflineFallback &&
        !hasServerToken &&
        (uid == null || uid.isEmpty)) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Your sign-in session has expired. Please request a new OTP.';
      });
      return;
    }

    try {
      await ParentSecureStorage.writeGuardianDetails(
        fullName: _enteredParentName,
        phone: _enteredPhone,
      );

      if (_matchedChildren.isNotEmpty) {
        await ParentSecureStorage.writeLinkedChildrenJson(
          jsonEncode(_matchedChildren.map((c) => c.toJson()).toList()),
        );
      } else {
        await ParentSecureStorage.writeLinkedChildrenJson(null);
      }

      if (_matchedGuardian != null) {
        final email = (_matchedGuardian!['email'] ?? '').toString().trim();
        await ParentSecureStorage.writeGuardianDetails(
          email: email.isNotEmpty ? email : null,
          syncPending: false,
        );
      } else {
        await ParentSecureStorage.setGuardianSyncPending(false);
      }

      // Scrub any legacy plaintext guardian keys from SharedPreferences.
      final prefs = await SharedPreferences.getInstance();
      for (final key in ParentSecureStorage.legacyGuardianPrefKeys) {
        await prefs.remove(key);
      }

      if (!_usedOfflineFallback &&
          _verifiedSessionId != null &&
          _verifiedSessionId!.isNotEmpty) {
        await ParentSecureStorage.setAuthSessionId(_verifiedSessionId);
      }
      if (!_usedOfflineFallback &&
          _pendingSessionToken != null &&
          _pendingSessionToken!.isNotEmpty) {
        await ParentSecureStorage.setSessionToken(
          _pendingSessionToken!,
          expiresAt: _pendingSessionExpiresAt,
        );
      }

      if (uid != null && uid.isNotEmpty) {
        await ParentSecureStorage.setVerifiedAccountUid(uid);
      }
      await ParentSecureStorage.setIdentityVerified(true);

      if (!mounted) return;
      if (!_usedOfflineFallback) {
        unawaited(SyncFcmHandler.registerCurrentToken());
      }
      setState(() => _isLoading = false);
      widget.onVerified(_enteredParentName);
    } catch (e) {
      debugPrint('[ParentAuth] Failed to persist verified guardian: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Your account was verified, but secure storage failed. Please restart the app and try again.';
      });
    }
  }

  void _handleRejectChildren() {
    setState(() {
      _verifiedSessionId = null;
      _step = _VerificationStep.details;
      _errorMessage =
          'Please check your name and registered phone number against school records.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: _step != _VerificationStep.details
            ? IconButton(
                tooltip: 'Back',
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: AppTheme.text(context),
                ),
                onPressed: () {
                  setState(() {
                    _errorMessage = null;
                    _step = _VerificationStep.details;
                  });
                },
              )
            : null,
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: switch (_step) {
            _VerificationStep.details =>
              _buildNameInputView(context, isDark),
            _VerificationStep.otpVerify =>
              _buildOtpVerifyView(context, isDark),
            _VerificationStep.confirmChildren =>
              _buildChildrenConfirmationView(context, isDark),
          },
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFEF4444),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFEF4444),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // View 1: Name & Phone Input View
  Widget _buildNameInputView(BuildContext context, bool isDark) {
    final ctaBg = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final ctaFg = isDark ? const Color(0xFF042F2E) : Colors.white;
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        key: const ValueKey('name_input_view'),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Clean Brand Emblem + Eyebrow
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2DD4BF).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF2DD4BF).withValues(alpha: 0.28),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Image.asset(
                      'assets/images/logo_square.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.verified_user_rounded,
                        color: Color(0xFF14B8A6),
                        size: 24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'INTELLIATTEND',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: const Color(0xFF14B8A6),
                      ),
                    ),
                    Text(
                      'Parent Portal',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: subColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 28),

            // Title & Subtitle
            Text(
              'Verify your account',
              style: GoogleFonts.inter(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: AppTheme.text(context),
                letterSpacing: -0.6,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Enter the guardian name and phone number on file. We verify them against your school\'s live records before linking any student.',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: subColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),

            // Error Banner
            if (_errorMessage != null) _buildErrorBanner(_errorMessage!),

            // Field 1: Full Name
            _buildCleanInputField(
              context,
              isDark: isDark,
              label: 'Full Name (with Surname)',
              controller: _nameController,
              icon: Icons.person_outline_rounded,
              hint: 'e.g. Rajesh Sharma',
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _phoneFocusNode.requestFocus(),
            ),
            const SizedBox(height: 18),

            // Field 2: Registered Phone
            _buildCleanInputField(
              context,
              isDark: isDark,
              label: 'Registered Phone Number',
              controller: _phoneController,
              focusNode: _phoneFocusNode,
              icon: Icons.phone_outlined,
              hint: 'e.g. +91 98450 12345',
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _handleVerifyAccount(),
            ),
            const SizedBox(height: 14),

            // Security note
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: subColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Verified against your school\'s server-side guardian records. Access is denied if they do not match.',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: subColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),

            // Primary CTA
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleVerifyAccount,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ctaBg,
                  foregroundColor: ctaFg,
                  disabledBackgroundColor: ctaBg.withValues(alpha: 0.6),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isLoading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: ctaFg,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Continue',
                            style: GoogleFonts.inter(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.1,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward_rounded, size: 19),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // View 2: 6-digit OTP Verification View
  Widget _buildOtpVerifyView(BuildContext context, bool isDark) {
    final ctaBg = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final ctaFg = isDark ? const Color(0xFF042F2E) : Colors.white;
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final boxFill = isDark ? const Color(0xFF141417) : const Color(0xFFF8FAFC);
    final idleBorder =
        isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFCBD5E1);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        key: const ValueKey('otp_verify_view'),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: ctaBg.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sms_outlined, size: 15, color: ctaBg),
                  const SizedBox(width: 6),
                  Text(
                    'OTP VERIFICATION',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: ctaBg,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Enter 6-digit code',
              style: GoogleFonts.inter(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: AppTheme.text(context),
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'We sent a verification code to $_maskedPhone for $_enteredParentName.',
              style: GoogleFonts.inter(
                fontSize: 14,
                color: subColor,
                height: 1.5,
              ),
            ),
            if (_usedOfflineFallback && AppConfig.allowOfflineDemoAuth) ...[
              const SizedBox(height: 8),
              Text(
                'Temporary preview mode: Phone Auth unavailable — enter any 6 digits to continue.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: const Color(0xFFF59E0B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 24),
            if (_errorMessage != null) _buildErrorBanner(_errorMessage!),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(6, (index) {
                return SizedBox(
                  width: 46,
                  height: 56,
                  child: TextField(
                    controller: _otpControllers[index],
                    focusNode: _otpFocusNodes[index],
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.text(context),
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      filled: true,
                      fillColor: boxFill,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: idleBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: idleBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: ctaBg, width: 1.8),
                      ),
                    ),
                    onChanged: (value) {
                      if (value.length > 1) {
                        final digits = _digitsOnly(value);
                        for (int i = 0; i < 6; i++) {
                          _otpControllers[i].text =
                              i < digits.length ? digits[i] : '';
                        }
                        final nextIdx =
                            digits.length >= 6 ? 5 : digits.length;
                        _otpFocusNodes[nextIdx].requestFocus();
                        setState(() => _errorMessage = null);
                        return;
                      }
                      if (value.isNotEmpty && index < 5) {
                        _otpFocusNodes[index + 1].requestFocus();
                      } else if (value.isEmpty && index > 0) {
                        _otpFocusNodes[index - 1].requestFocus();
                      }
                      if (_errorMessage != null) {
                        setState(() => _errorMessage = null);
                      }
                    },
                    onSubmitted: (_) {
                      if (index == 5) _handleVerifyOtp();
                    },
                  ),
                );
              }),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleVerifyOtp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ctaBg,
                  foregroundColor: ctaFg,
                  disabledBackgroundColor: ctaBg.withValues(alpha: 0.6),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isLoading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: ctaFg,
                        ),
                      )
                    : Text(
                        'Verify OTP',
                        style: GoogleFonts.inter(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: (_isLoading || _resendCooldown > 0)
                    ? null
                    : () async {
                        setState(() {
                          _isLoading = true;
                          _errorMessage = null;
                        });
                        await _sendFirebasePhoneOtp(isResend: true);
                      },
                child: Text(
                  _resendCooldown > 0
                      ? 'Resend code in ${_resendCooldown}s'
                      : 'Resend OTP',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _resendCooldown > 0 ? subColor : ctaBg,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCleanInputField(
    BuildContext context, {
    required bool isDark,
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    FocusNode? focusNode,
    bool autofocus = false,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    final fillColor =
        isDark ? const Color(0xFF141417) : const Color(0xFFF8FAFC);
    final idleBorder =
        isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFCBD5E1);
    final focusColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final hintColor =
        isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    OutlineInputBorder outline(Color color, [double width = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
            ),
          ),
        ),
        TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          textInputAction: textInputAction,
          cursorColor: focusColor,
          style: GoogleFonts.inter(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.text(context),
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: fillColor,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: outline(idleBorder),
            enabledBorder: outline(idleBorder),
            focusedBorder: outline(focusColor, 1.8),
            prefixIcon: Icon(icon, color: focusColor, size: 21),
            hintText: hint,
            hintStyle: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: hintColor,
            ),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Close',
                    icon: Icon(Icons.close_rounded, size: 18, color: hintColor),
                    onPressed: () {
                      controller.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {
            if (_errorMessage != null) _errorMessage = null;
          }),
          onSubmitted: onSubmitted,
        ),
      ],
    );
  }

  // View 3: Children Confirmation View
  Widget _buildChildrenConfirmationView(BuildContext context, bool isDark) {
    final ctaBg = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final ctaFg = isDark ? const Color(0xFF042F2E) : Colors.white;
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return SingleChildScrollView(
      key: const ValueKey('children_confirmation_view'),
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Match badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_rounded,
                  size: 15,
                  color: Color(0xFF10B981),
                ),
                const SizedBox(width: 6),
                Text(
                  '${_matchedChildren.length} ${_matchedChildren.length == 1 ? 'STUDENT' : 'STUDENTS'} LINKED',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: const Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Greeting
          Text(
            'Welcome, $_enteredParentName',
            style: GoogleFonts.inter(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppTheme.text(context),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),

          // Prompt
          Text(
            _matchedChildren.length == 1
                ? 'Confirm that this student belongs to your account:'
                : 'Confirm that these ${_matchedChildren.length} students belong to your account:',
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: subColor,
            ),
          ),
          if (_usedOfflineFallback) ...[
            const SizedBox(height: 6),
            Text(
              'Debug demo data • Not a school-verified account. Release builds never use this fallback.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: subColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 20),

          // Dynamic Child Cards
          for (final child in _matchedChildren) ...[
            _buildChildCard(
              context,
              isDark: isDark,
              name: child.name,
              rollNumber: child.rollNumber,
              program: child.program,
              semester: child.semester,
              mentor: child.mentorName,
              avatarUrl: child.avatarUrl,
              bloodGroup: child.bloodGroup,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 14),

          // Button 1: Confirm & Continue
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleConfirmChildren,
              style: ElevatedButton.styleFrom(
                backgroundColor: ctaBg,
                foregroundColor: ctaFg,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: ctaFg,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Confirm & Continue',
                          style: GoogleFonts.inter(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),

          // Button 2: Edit details
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              onPressed: _handleRejectChildren,
              style: OutlinedButton.styleFrom(
                foregroundColor: subColor,
                side: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : const Color(0xFFCBD5E1),
                  width: 1.2,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Not my children? Edit name or phone',
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildChildCard(
    BuildContext context, {
    required bool isDark,
    required String name,
    required String rollNumber,
    required String program,
    required String semester,
    required String mentor,
    required String avatarUrl,
    required String bloodGroup,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                backgroundImage: avatarUrl.startsWith('http')
                    ? NetworkImage(avatarUrl)
                    : null,
                onBackgroundImageError:
                    avatarUrl.startsWith('http') ? (_, __) {} : null,
                child: avatarUrl.startsWith('http')
                    ? null
                    : const Icon(
                        Icons.person_rounded,
                        color: Color(0xFF2DD4BF),
                        size: 28,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.text(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Active',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      program,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surface(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF2DD4BF)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Roll: $rollNumber • $semester',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.text(context),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.school_outlined, size: 14, color: Color(0xFF2DD4BF)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Class Advisor: $mentor',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

