/// Snapshot of logout credentials captured BEFORE any local wipe begins.
///
/// Prevents the concurrency race where clearing session storage or signing out
/// of Firebase removes `session_id` / `fcm_token` / Authorization before the
/// server-side revocation calls are built.
class ParentLogoutCredentials {
  const ParentLogoutCredentials({
    this.deviceId = '',
    this.fcmToken = '',
    this.authSessionId,
    this.sessionToken,
    this.idToken,
  });

  final String deviceId;
  final String fcmToken;
  final String? authSessionId;
  final String? sessionToken;
  final String? idToken;

  Map<String, dynamic> toLogoutBody() => {
    'fcm_token': fcmToken,
    'device_id': deviceId,
    if (authSessionId != null && authSessionId!.isNotEmpty)
      'session_id': authSessionId,
  };

  /// Bearer credential for the server logout request, independent of
  /// FirebaseAuth.instance.currentUser (which wipeLocalState signs out).
  String? get authorizationToken {
    final token = (idToken?.trim().isNotEmpty == true)
        ? idToken
        : (sessionToken?.trim().isNotEmpty == true)
            ? sessionToken
            : null;
    return (token == null || token.isEmpty) ? null : 'Bearer $token';
  }
}
