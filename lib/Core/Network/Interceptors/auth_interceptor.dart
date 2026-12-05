import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intelli_attend_faculty/Core/Services/force_logout_service.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';
import 'package:intelli_attend_faculty/main.dart';

/// Interceptor to automatically attach the Firebase ID Token to every request,
/// and to translate server-side session termination (401/403) into a hard
/// client-side logout via ForceLogoutService.
class AuthInterceptor extends Interceptor {
  final Dio _dio;

  AuthInterceptor(this._dio);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      String? token;

      if (user != null) {
        try {
          token = await user.getIdToken();

          if (token == null) {
            token = await user.getIdToken(true);
          }
        } on FirebaseAuthException catch (e) {
          if (kDebugMode) {
            debugPrint('[Auth] FirebaseAuthException: ${e.code}');
          }
          if (e.code == 'user-token-expired' || e.code == 'invalid-credential') {
            try {
              token = await user.getIdToken(true);
            } catch (_) {}
          }
        } catch (e) {
          if (kDebugMode) debugPrint('[Auth] Error: $e');
        }
      }

      // Fall back to the server-issued parent session token. This keeps the
      // app authenticated even when Firebase is temporarily unavailable, and
      // lets the server revoke/expire the parent session independently.
      if (token == null || token.isEmpty) {
        try {
          token = await ParentSecureStorage.getSessionToken();
        } catch (_) {}
      }

      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
        if (kDebugMode) {
          debugPrint('[Auth] Token attached (${options.path})');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Auth] Global Error: $e');
    }

    return handler.next(options);
  }

  /// Server-driven logout translation.
  /// 401 → expired token → refresh and retry, or session revoked / device mismatch
  /// 403 → account blocked / proxy attempt / hardware violation
  /// Pattern matches the Student app interceptor; keep them in sync.
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final statusCode = err.response?.statusCode;

    if (statusCode == 401) {
      final detail = _extractDetail(err);

      // Check for security revocation first (don't retry these)
      if (_isSecurityRevocation(detail)) {
        ForceLogoutService().execute(
          reason: ForceLogoutReason.sessionRevoked,
          message: detail,
        );
        return handler.next(err);
      }

      // Check for device/hardware mismatch (don't retry)
      if (detail?.toLowerCase().contains('hardware') == true ||
          detail?.toLowerCase().contains('device') == true) {
        ForceLogoutService().execute(
          reason: ForceLogoutReason.deviceMismatch,
          message: detail,
        );
        return handler.next(err);
      }

      // Attempt token refresh and retry once for 401s (likely expired token)
      if (err.requestOptions.extra['_auth_retried'] != true) {
        if (kDebugMode) {
          debugPrint('[Auth] 401 received; attempting token refresh and retry');
        }
        try {
          final user = FirebaseAuth.instance.currentUser;
          if (user != null) {
            final newToken = await user.getIdToken(true);
            if (newToken != null) {
              err.requestOptions.extra['_auth_retried'] = true;
              err.requestOptions.headers['Authorization'] = 'Bearer $newToken';
              final response = await _dio.fetch(err.requestOptions);
              return handler.resolve(response);
            }
          }
        } catch (refreshError) {
          if (kDebugMode) {
            debugPrint('[Auth] Token refresh + retry failed: $refreshError');
          }
        }
      }

      // Refresh + retry failed. Fall through to ForceLogout.
      ForceLogoutService().execute(
        reason: ForceLogoutReason.sessionRevoked,
        message: detail ?? 'Session expired. Please login again.',
      );
      return handler.next(err);
    }

    if (statusCode == 403) {
      final detail = _extractDetail(err);
      final errorCode = _extractErrorCode(err);
      if (kDebugMode) {
        debugPrint('[Auth] 403 Forbidden ($errorCode) — $detail');
      }

      if (errorCode == 'TENANT_SUSPENDED' ||
          detail?.toUpperCase().contains('TENANT_SUSPENDED') == true) {
        _showGlobalNotice(
          detail?.isNotEmpty == true
              ? detail!
              : 'Your school portal is currently suspended. Please contact administration.',
        );
        return handler.next(err);
      }

      if (errorCode == 'MODULE_NOT_ENABLED' ||
          detail?.toUpperCase().contains('MODULE_NOT_ENABLED') == true) {
        _showGlobalNotice(
          detail?.isNotEmpty == true
              ? detail!
              : 'This feature is not enabled for your school.',
        );
        return handler.next(err);
      }

      if (detail?.toUpperCase().contains('ACCOUNT_SUSPENDED') == true ||
          detail?.toUpperCase().contains('BLOCKED') == true ||
          detail?.toLowerCase().contains('suspend') == true) {
        ForceLogoutService().execute(
          reason: ForceLogoutReason.accountBlocked,
          message: detail,
        );
        return handler.next(err);
      }

      if (detail?.toUpperCase().contains('DEVICE_MISMATCH') == true ||
          detail?.toUpperCase().contains('PROXY') == true ||
          detail?.toLowerCase().contains('hardware') == true) {
        ForceLogoutService().execute(
          reason: ForceLogoutReason.deviceMismatch,
          message: detail,
        );
        return handler.next(err);
      }
    }

    return handler.next(err);
  }

  String _extractErrorCode(DioException err) {
    try {
      final data = err.response?.data;
      if (data is Map) {
        return (data['error_code'] ?? data['code'] ?? '')
            .toString()
            .trim()
            .toUpperCase();
      }
    } catch (_) {}
    return '';
  }

  void _showGlobalNotice(String message) {
    try {
      final ctx = IntelliAttendApp.navigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(ctx);
      if (messenger == null) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
    } catch (_) {}
  }

  String? _extractDetail(DioException err) {
    try {
      final data = err.response?.data;
      if (data is Map) {
        return data['message'] as String? ?? 
               data['detail'] as String? ?? 
               data['error'] as String?;
      }
      if (data is String) {
        return data;
      }
    } catch (_) {}
    return err.message;
  }

  bool _isSecurityRevocation(String? detail) {
    if (detail == null) return false;
    final lower = detail.toLowerCase();
    return lower.contains('revoked') ||
           lower.contains('terminated') ||
           lower.contains('session has been revoked');
  }
}
