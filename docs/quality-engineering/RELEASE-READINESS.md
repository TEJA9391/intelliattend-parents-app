# Release Readiness — IntelliAttend Parent

## Baseline (verified)

### Android
- Debug build: ✅ succeeds (`flutter build apk --debug`).
- Release build: not attempted (requires `key.properties`).
- Signing: fail-closed (throws if release task without key.properties) — good.
- R8/ProGuard minify + shrink resources enabled in release.
- Core library desugaring enabled.

### iOS
- Not built (no macOS/Xcode in this environment).
- CocoaPods: `ios/Podfile` platform commented (defaults); verify `pod install` succeeds on macOS.

## Pre-release checklist
- [ ] `flutter analyze` — 0 errors (currently: only info/warnings on changed files).
- [ ] `flutter test` — run and capture results.
- [ ] Release APK/AAB build with real `key.properties`.
- [ ] ProGuard keep rules verified for all plugins.
- [ ] Android 12+ splash resources (values-night-v31) verified.
- [ ] iOS: build, signing, entitlements, Info.plist descriptions, APNs.
- [ ] Store listing assets, privacy policy, data safety form.
- [ ] Remove debug-only configs from release.
- [ ] Verify no secrets in repo (`git grep` for keys — done, none found).

## Status
Debug build verified. Release/iOS not verified.