# iOS Compatibility — IntelliAttend Parent

## Baseline (verified from code)

- **Deployment target**: iOS 13.0 (Xcode project + Podfile platform commented).
- **Flutter**: 3.44.6 stable → supports iOS 13+.
- **Plugins requiring native iOS work**: firebase_core/auth/messaging, flutter_local_notifications, permission_handler, geocoding (new), camera, image_picker, video_player, audioplayers, record, file_picker, path_provider, shared_preferences, flutter_secure_storage, connectivity_plus, device_info_plus, package_info_plus, url_launcher, open_filex, printing/pdf, share_plus.
- **Permissions declared**: need to verify `Info.plist` usage descriptions (camera, microphone, location, notifications, photos). Not yet audited.
- **Push**: APNs via Firebase; background fetch / remote notifications entitlements to verify.
- **Biometrics**: `USE_BIOMETRIC` (Android); iOS Face ID/Touch ID via `local_auth`? — not present in pubspec (only Android biometric). Verify.
- **Deep links / universal links**: not configured (no associated domains found in baseline).
- **App Transport Security**: HTTPS enforced by API client; verify no ATS exceptions.

## Compatibility matrix

| iOS | Claimed | Verified |
|---|---|---|
| 13.x | min | Not built (no macOS in this environment) |
| 14.x | yes | Not built |
| 15.x | yes | Not built |
| 16.x | yes | Not built |
| 17.x | yes | Not built |
| 18.x | yes | Not built |

## Known risks
1. **No macOS/Xcode available in this dev environment** — iOS builds cannot be executed here. All iOS claims are unverified.
2. `permission_handler` on iOS requires `Info.plist` descriptions; missing ones cause runtime crashes.
3. `geocoding` plugin on iOS uses `CLGeocoder` — works on device, may fail on simulator for some addresses.
4. `printing`/`pdf` share flow uses iOS share sheet — verify.
5. Dark-mode status bar handling is Android-only (`applySystemBarTheme`); iOS uses `SystemUiOverlayStyle` via Flutter — verify `AnnotatedRegion` usage.
6. Safe area / Dynamic Island: `flutter_map` and custom headers must respect `MediaQuery.padding`. Verify on notched devices.

## Gaps to address
- Run `flutter build ios` on macOS (not possible here) → document as unverified.
- Add iOS permission descriptions to `Info.plist`.
- Verify APNs entitlements and Firebase iOS config (`GoogleService-Info.plist`).
- Test on iPhone simulator + physical device.

## Status
Baseline from project config. **iOS validation is unexecuted** in this environment (no macOS/Xcode). Must be completed before release.