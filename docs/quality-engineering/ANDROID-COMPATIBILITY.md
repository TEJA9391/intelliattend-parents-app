# Android Compatibility — IntelliAttend Parent

## Baseline (verified from code)

- **minSdk**: 26 (`android/app/build.gradle.kts`).
- **targetSdk**: `flutter.targetSdkVersion` (Flutter 3.44.6 → API 36).
- **compileSdk**: `flutter.compileSdkVersion`.
- **Java/Kotlin**: 17; core library desugaring enabled (2.0.3).
- **Application ID**: `com.intelliattend.parent`; namespace `com.intelliattend.faculty`.
- **Permissions** (AndroidManifest): POST_NOTIFICATIONS, USE_BIOMETRIC, VIBRATE, RECEIVE_BOOT_COMPLETED, WAKE_LOCK, CAMERA, RECORD_AUDIO, INTERNET, REQUEST_INSTALL_PACKAGES, MODIFY_AUDIO_SETTINGS, ACCESS_FINE/COARSE_LOCATION, READ/WRITE_EXTERNAL_STORAGE (maxSdk 28), READ_MEDIA_IMAGES.
- **Native**: `MainActivity` extends `FlutterFragmentActivity`; Play Integrity, rootbeer, Firebase BoM 32.7.0.
- **Notifications**: Android ETA notification channel `intelliattend/eta_notification` (Kotlin `EtaNotification.kt` + XML layouts/drawables). POST_NOTIFICATIONS requested at runtime.
- **Lifecycle handling**: `applySystemBarTheme()` reads night mode; nav/status bar colors set from system theme (black in dark, white in light). No forced white bar in dark mode (fixed earlier).
- **Dark-mode launch**: `values-night/colors.xml` launch_background_color = #000000; `values-night/styles.xml` black window + Android 12+ splash black.
- **Edge-to-edge**: `windowLayoutInDisplayCutoutMode = shortEdges`, fullscreen launch.

## Compatibility matrix (claimed vs verified)

| Android | Claimed | Verified |
|---|---|---|
| 8.0 (API 26) | minSdk | Build not run on API 26 device |
| 9 (API 28) | minSdk+ | Not tested |
| 10 (API 29) | yes | Not tested |
| 11 (API 30) | yes | Not tested |
| 12 (API 31–32) | yes (splash API) | Partially (splash resources present) |
| 13 (API 33) | yes | Not tested |
| 14 (API 34) | yes | Not tested |
| 15 (API 35) | yes | Not tested |

## Manufacturer-specific risks (unverified)
- Xiaomi/Redmi: aggressive battery optimization may kill FCM/background location; needs OEM-specific guidance.
- Samsung: One UI permission dialogs; biometric prompt differences.
- Predictive back (Android 14+): not explicitly handled — risk of default back behavior.

## Gaps to address
1. Runtime permission rationale flows (location, camera, notifications) — verify just-in-time prompts.
2. Background location policy compliance (foreground service type not declared for location).
3. `REQUEST_INSTALL_PACKAGES` usage (app update service) — must be justified for Play review.
4. Release signing requires `key.properties` (fail-closed) — good.
5. ProGuard/R8 minification in release — verify no missing keep rules for plugins.

## Status
Baseline from manifest/gradle inspection. Device matrix not executed (only `513eca4e` / 23049PCD8I used during development).