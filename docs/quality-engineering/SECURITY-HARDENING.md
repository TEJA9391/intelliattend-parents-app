# Security Hardening — IntelliAttend Parent (OWASP MASVS-aligned)

## Baseline (verified from code)

### Authentication & session
- Dev/session login + verify-session endpoints; `ParentSecureStorage` (flutter_secure_storage) for tokens.
- Identity bound to Firebase UID — different account on same device does not inherit cached children.
- Play Integrity API + rootbeer-lib included (app attestation + root detection as risk signal).
- Biometric permission declared (Android USE_BIOMETRIC); iOS Face ID not in pubspec (verify need).

### Network
- HTTPS base URL (`https://api.intelliattend.app`); Dio client; no `badCertificateCallback` found in baseline grep (verify no disable).
- No cleartext traffic declared? Verify `android:usesCleartextTraffic` not set in manifest (default false for API 28+).

### Local data
- Sensitive creds in `flutter_secure_storage` (encrypted).
- Cached student/transit data in SharedPreferences/Hive — verify encryption for sensitive fields.
- No secrets/API keys in Flutter source (grep confirmed none committed; `.env` gitignored but modified locally — must not be committed).

### Guardian/child authorization
- Child list scoped to logged-in guardian via backend; client never trusts foreign child id in API calls (uses `widget.child.id` from controller).
- Support contacts, fees, transit all use parent-scoped endpoints.

### App protection
- Release build fail-closed on missing `key.properties` (no debug-keystore fallback).
- R8/ProGuard minify + shrink resources in release.
- Debug-only configs: verify no `debuggable=true` in release manifest.

### Push/notification privacy
- ETA notification contains bus/driver info on lock screen — potential privacy leak; consider `visibility`/`lockscreen` settings.
- FCM data messages may include location — verify payload minimization.

## Gaps / actions
1. Run MobSF + OWASP ZAP (authorized) — not done.
2. Verify no hardcoded creds (done by grep — none found).
3. Verify certificate pinning — not implemented; assess need.
4. Verify screenshot protection on sensitive screens (ID card) — `FLAG_SECURE` toggled via SECURITY_CHANNEL (claimed; verify).
5. Verify clipboard protection — not audited.
6. Verify jailbreak/root detection is a signal, not auth bypass — yes.

## Status
Baseline from code inspection. Dynamic security testing not performed.