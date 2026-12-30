import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Deployment-specific configuration that must not be hard-coded in the
/// client. Values are read from the build-time `.env` file.
class AppConfig {
  AppConfig._();

  /// Demo/offline auth fallback is debug-only. Release builds can NEVER enable
  /// it, even if `--dart-define=ALLOW_DEMO_LOGIN=true` is accidentally passed
  /// by CI. Profile builds require the explicit opt-in define.
  static const bool allowOfflineDemoAuth =
      kDebugMode || (!kReleaseMode && bool.fromEnvironment('ALLOW_DEMO_LOGIN'));

  static String get allowedEmailDomain =>
      (dotenv.env['ALLOWED_EMAIL_DOMAIN'] ?? '').trim().toLowerCase();

  static bool isEmailAllowed(String email) {
    final domain = allowedEmailDomain;
    if (domain.isEmpty) return email.contains('@');
    return email.trim().toLowerCase().endsWith('@$domain');
  }

  static String get emailHint =>
      allowedEmailDomain.isEmpty ? 'name@example.com' : 'name@$allowedEmailDomain';

  static String get emailRequirementMessage => allowedEmailDomain.isEmpty
      ? 'Enter your full email address.'
      : 'Enter your full university email (e.g. $emailHint).';

  /// Minimum password policy for account creation and changes.
  ///
  /// Length is the dominant factor; the character-class check is a lightweight
  /// guard against trivially guessable values until a breached-password check
  /// is enforced server-side.
  static String? validateNewPassword(String password) {
    if (password.length < 10) {
      return 'Password must be at least 10 characters.';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password)) {
      return 'Password must include at least one letter and one number.';
    }
    return null;
  }
}
