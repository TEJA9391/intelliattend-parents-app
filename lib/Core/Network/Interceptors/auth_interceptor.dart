import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intelli_attend_faculty/Core/Services/force_logout_service.dart';
import 'package:intelli_attend_faculty/Core/Services/hardware_service.dart';
import 'package:intelli_attend_faculty/Services/parent_secure_storage.dart';
import 'package:intelli_attend_faculty/main.dart';

/// Interceptor to attach the Firebase ID Token to outgoing requests and handle
/// hourly expiry via `getIdToken(true)` + single retry on 401.
///
/// Never signs the user out on network errors, 5xx responses, or a single 401.
/// Only signs out if `getIdToken(true)` itself fails with `user-disabled`,
/// `user-not-found`, or `requires-recent-login`.
class AuthInterceptor extends Interceptor {
  static const Set<String> _fatalAuthErrorCodes = {
    'user-disabled',
    'user-not-found',
    'requires-recent-login',
  };

  final Dio _dio;
  Future<String?>? _inFlightRefresh;

  AuthInterceptor(this._dio);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    try {
      String? token;

      // Preserve the freshly minted token when replaying a 401-retried request.
      final existingAuth = options.headers['Authorization']?.toString();
      if (options.extra['_auth_retried'] == true &&
          existingAuth != null &&
          existingAuth.isNotEmpty) {
        token = existingAuth;
      } else {
        final user = FirebaseAuth.instance.currentUser;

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

        // Fall back to the server-issued parent session token when available.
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
      }

      await _attachSessionHeaders(
        options,
        hasAuthToken: token != null && token.isNotEmpty,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[Auth] Global Error: $e');
    }

    return handler.next(options);
  }

  Future<void> _attachSessionHeaders(
    RequestOptions options, {
    required bool hasAuthToken,
  }) async {
    try {
      final snapshot = await HardwareService.getDeviceSnapshot();
      if (snapshot.deviceId.isNotEmpty &&
          snapshot.deviceId != 'error' &&
          snapshot.deviceId != 'unknown') {
        options.headers['X-Device-ID'] = snapshot.deviceId;
      }
    } catch (_) {}

    if (hasAuthToken) {
      try {
        final authSessionId = await ParentSecureStorage.getAuthSessionId();
        if (authSessionId != null && authSessionId.isNotEmpty) {
          options.headers['X-Session-ID'] = authSessionId;
        }
      } catch (_) {}
    }
  }

  Future<String?> _refreshIdTokenCoalesced(User user) {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final future = user.getIdToken(true).whenComplete(() {
      _inFlightRefresh = null;
    });
    _inFlightRefresh = future;
    return future;
  }

  /// On 401, force-refresh the Firebase ID token once and retry the request.
  /// Only triggers ForceLogout when `getIdToken(true)` throws `user-disabled`,
  /// `user-not-found`, or `requires-recent-login`.
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final statusCode = err.response?.statusCode;

    if (statusCode == 401) {
      final errorCode = _extractErrorCode(err);
      if (errorCode == 'SESSION_REVOKED') {
        unawaited(
          ForceLogoutService().execute(
            reason: ForceLogoutReason.sessionRevoked,
            message: 'This device was signed out from another device',
          ),
        );
        return handler.next(err);
      }

      if (err.requestOptions.extra['_auth_retried'] == true) {
        return handler.next(err);
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        return handler.next(err);
      }

      if (kDebugMode) {
        debugPrint('[Auth] 401 received; refreshing token and retrying once');
      }

      String? newToken;
      try {
        newToken = await _refreshIdTokenCoalesced(user);
      } on FirebaseAuthException catch (e) {
        if (kDebugMode) {
          debugPrint('[Auth] getIdToken(true) FirebaseAuthException: ${e.code}');
        }
        if (_fatalAuthErrorCodes.contains(e.code)) {
          ForceLogoutService().execute(
            reason: ForceLogoutReason.sessionRevoked,
            message: e.message ?? 'Your session is no longer valid. Please sign in again.',
          );
        }
        return handler.next(err);
      } catch (refreshError) {
        if (kDebugMode) {
          debugPrint('[Auth] Token refresh skipped (transient error): $refreshError');
        }
        return handler.next(err);
      }

      if (newToken == null || newToken.isEmpty) {
        return handler.next(err);
      }

      err.requestOptions.extra['_auth_retried'] = true;
      err.requestOptions.headers['Authorization'] = 'Bearer $newToken';
      try {
        final response = await _dio.fetch(err.requestOptions);
        return handler.resolve(response);
      } on DioException catch (retryErr) {
        return handler.next(retryErr);
      } catch (_) {
        return handler.next(err);
      }
    }

    if (statusCode == 403) {
      final detail = _extractDetail(err);
      final errorCode = _extractErrorCode(err);
      if (kDebugMode) {
        debugPrint('[Auth] 403 Forbidden ($errorCode) — $detail');
      }

      if (errorCode == 'PARENT_ROLE_REQUIRED' ||
          detail?.toUpperCase().contains('PARENT_ROLE_REQUIRED') == true) {
        if (err.requestOptions.extra['show_gate_notice'] == true) {
          _showGlobalNotice(
            detail?.isNotEmpty == true
                ? detail!
                : 'A parent account is required to access this portal.',
          );
        }
        return handler.next(err);
      }

      if (errorCode == 'GUARDIAN_NOT_LINKED' ||
          detail?.toUpperCase().contains('GUARDIAN_NOT_LINKED') == true) {
        if (err.requestOptions.extra['show_gate_notice'] == true) {
          _showGlobalNotice(
            detail?.isNotEmpty == true
                ? detail!
                : 'Your guardian profile is not linked to a student yet.',
          );
        }
        return handler.next(err);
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
          errorCode.contains('_G_FEES') ||
          errorCode.contains('_G_NOTIFY') ||
          detail?.toUpperCase().contains('MODULE_NOT_ENABLED') == true ||
          detail?.toUpperCase().contains('_G_FEES') == true ||
          detail?.toUpperCase().contains('_G_NOTIFY') == true) {
        if (kDebugMode) {
          debugPrint('[Auth] Module gate active ($errorCode)');
        }
        return handler.next(err);
      }
      return handler.next(err);
    }

    if (statusCode == 404) {
      final errorCode = _extractErrorCode(err);
      if (errorCode == 'STUDENT_NOT_FOUND' && kDebugMode) {
        debugPrint('[Auth] 404 STUDENT_NOT_FOUND (${err.requestOptions.path})');
      }
      return handler.next(err);
    }

    return handler.next(err);
  }

  String _extractErrorCode(DioException err) {
    try {
      final data = err.response?.data;
      if (data is Map) {
        final direct = (data['error_code'] ?? data['code'] ?? '')
            .toString()
            .trim()
            .toUpperCase();
        if (direct.isNotEmpty) return direct;
        final detail = data['detail'];
        if (detail is Map) {
          return (detail['error_code'] ?? detail['code'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
        }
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
}
