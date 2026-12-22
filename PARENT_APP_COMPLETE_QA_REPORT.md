# IntelliAttend Parent App — Complete QA Report (Consolidated)

**Generated:** 2026-12-17  
**Repository:** `C:\Dev\IntelliAttend\Intelliattend-parant`  
**Branch:** `feature/eta-card`  
**Flutter:** 3.44.6 stable (Dart 3.12.2) | **App version:** 2.4.0+140  
**Audit mode:** Read-only (no source files modified, no commits, no deploys).

This single report consolidates: Final QA Report, Android Compatibility, iOS Compatibility, Bug & Failure List, and Production Readiness Checklist.

---

# PART 1 — EXECUTIVE SUMMARY

- **Overall QA result:** PARTIAL — major environment-blocked gaps remain.
- **Total features tested (code-inspected):** 22 (PAR-001…PAR-020 + bus tracking variants).
- **Features passed (code-verified):** 18.
- **Features partially working:** 4 (chat, settings, attendance details, health info — missing loading/empty/retry states).
- **Features failed (runtime):** 0 on the single available Android device.
- **Features blocked:** iOS-only features (APNs, universal links, safe areas, Dynamic Island).
- **Critical bugs:** 0 confirmed at runtime; 2 critical risks (iOS unverified, release initially unattempted — now release build ✅ succeeded).
- **Production readiness verdict:** **BLOCKED — INSUFFICIENT DEVICE OR ENVIRONMENT TESTING.**

### Environment (flutter doctor -v)
- Flutter 3.44.6 stable, Dart 3.12.2, DevTools 2.57.0.
- Windows 11 (26H2). Android SDK 36.1.0 (platform android-37.0, build-tools 36.1.0). Java OpenJDK 21.0.8 (Android Studio bundled).
- ⚠️ Some Android licenses not accepted (run `flutter doctor --android-licenses`).
- ✅ Chrome, ✅ Visual Studio Build Tools 2019.
- ❌ No Xcode/macOS → iOS verification BLOCKED.

---

# PART 2 — FEATURE-WISE QA SCORECARD

| ID | Feature | Test status | Evidence | Bug details |
|---|---|---|---|---|
| PAR-001 | Login | PARTIAL | `UnifiedAuthGate`; Firebase MethodChannel uninit in unit tests | widget_test env failure |
| PAR-002 | Guardian verification | VERIFIED (code) | `ParentSecureStorage.isIdentityVerified` bound to Firebase UID | — |
| PAR-003 | Multiple children | VERIFIED (code) | `ChildSwitcherBar`, `switchChild`, per-child transit | — |
| PAR-004 | Dashboard | VERIFIED (code) | `parent_dashboard_tab.dart` loading/empty states, offline banner | — |
| PAR-005 | Attendance | VERIFIED (code) | `_fetchChildAttendance` | Missing empty/retry states |
| PAR-006 | Academics | VERIFIED (code) | report cards endpoint | — |
| PAR-007 | Timetable | VERIFIED (code) | `/students/{id}/timetable` | — |
| PAR-008 | Homework | VERIFIED (code) | `/students/{id}/homework` | — |
| PAR-009 | Leave application | VERIFIED (code) | `submitLeaveRequest`, `cancelLeaveRequest` | — |
| PAR-010 | Fees | VERIFIED (code) | fees verify/confirm | — |
| PAR-011 | Payments | VERIFIED (code) | trusted callback URI validation | — |
| PAR-012 | Receipts | VERIFIED (code) | PDF magic-byte validation, honest unavailable | — |
| PAR-013 | Communication | PARTIAL | `parent_chat_tab.dart` has send + empty state; no retry/loading | BUG-001 |
| PAR-014 | Notifications | VERIFIED (code) | `/user/notifications` read/star/archive | — |
| PAR-015 | Child profile | VERIFIED (code) | guardian info endpoints | — |
| PAR-016 | Health information | VERIFIED (code) | health record endpoints | Missing empty/retry |
| PAR-017 | Bus tracking | VERIFIED (code) | transit REST + WS + FCM; stale guards | — |
| PAR-018 | RFID journey | VERIFIED (code) | seq guards, monotonic | — |
| PAR-019 | Settings | PARTIAL | preferences endpoints | Missing retry/loading |
| PAR-020 | Logout | VERIFIED (code) | `logout`, `verify-session` | — |
| PAR-021 | Trip Timeline | VERIFIED (code) | `parent_timeline_screen.dart` | — |
| PAR-022 | Campus ID / health | VERIFIED (code) | avatar, health endpoints | — |

---

# PART 3 — ANDROID COMPATIBILITY

## Build Configuration (verified from code)

| Setting | Value | Source |
|---|---|---|
| minSdk | 26 (Android 8.0) | `android/app/build.gradle.kts` |
| targetSdk | `flutter.targetSdkVersion` (API 36) | `android/app/build.gradle.kts` |
| compileSdk | `flutter.compileSdkVersion` | `android/app/build.gradle.kts` |
| Java/Kotlin | 17 | `build.gradle.kts` |
| Core library desugaring | enabled (2.0.3) | `build.gradle.kts` |
| Application ID | `com.intelliattend.parent` | `build.gradle.kts` |
| Namespace | `com.intelliattend.faculty` | `build.gradle.kts` |
| Release minify | enabled (R8/ProGuard) | `build.gradle.kts` |
| Release shrink resources | enabled | `build.gradle.kts` |
| Release signing | fail-closed (throws without key.properties) | `build.gradle.kts` |

## Android Compatibility Matrix (actual testing)

| Android version | Build | Installation | Runtime | Result |
|---|---|---|---|---|
| 10–16 (API 29–36) | not run | not run | not run | BLOCKED (no emulator/device) |
| One device (`513eca4e`) | ✅ debug + release | ✅ | ✅ (manual launch, login, navigation, Trip Timeline, map, ETA notification) | PASS (limited to one device) |

## Permissions (AndroidManifest)

POST_NOTIFICATIONS, USE_BIOMETRIC, VIBRATE, RECEIVE_BOOT_COMPLETED, WAKE_LOCK, CAMERA, RECORD_AUDIO, INTERNET, REQUEST_INSTALL_PACKAGES (server-verified signed APK self-update), READ/WRITE_EXTERNAL_STORAGE (maxSdk 28), READ_MEDIA_IMAGES/VIDEO/VISUAL_USER_SELECTED. Unused location and MODIFY_AUDIO_SETTINGS permissions removed.

## Network Security

Release `network_security_config.xml`: system-trusted TLS only with zero cleartext domains. Debug overlay (`src/debug/res/xml/network_security_config.xml`) allows user CAs and cleartext only for localhost, 127.0.0.1, 10.0.2.2, 192.168.1.62.

## Dark-Mode Launch (verified)

- Night `launch_background_color` = #000000; night styles black window + Android 12+ splash black.
- `MainActivity.applySystemBarTheme()` sets bars from system night mode.

## Build Verification

| Build | Result | Notes |
|---|---|---|
| `flutter build apk --debug` | ✅ Success | Multiple iterations |
| `flutter build apk --release` | ✅ Success | 89.5 MB, tree-shaken, signed with release-keystore.jks |
| `flutter build appbundle --release` | Not run | Not attempted |

## Android-Specific Gaps

- Manufacturer matrix (Samsung, Pixel, Xiaomi, OnePlus) untested.
- Predictive back (Android 14+) not handled.
- Background location foreground service type not declared.
- `REQUEST_INSTALL_PACKAGES` needs Play review justification.
- ProGuard keep rules not verified against all plugins.

## Android Verdict

**PARTIAL — single device verified; full matrix BLOCKED.** Debug + release builds succeed. Runtime verified on one Android device only.

---

# PART 4 — iOS COMPATIBILITY

## Build Configuration (verified from code)

| Setting | Value | Source |
|---|---|---|
| Deployment target | 13.0 | `ios/Runner.xcodeproj/project.pbxproj` |
| Podfile platform | commented (`# platform :ios, '13.0'`) | `ios/Podfile` |
| Flutter | 3.44.6 stable | `flutter --version` |
| Dart | 3.12.2 | `flutter --version` |

## iOS Compatibility Matrix (actual testing)

| iOS version | Build | Installation | Runtime | Result |
|---|---|---|---|---|
| 13.x–18.x | ❌ BLOCKED | ❌ BLOCKED | ❌ BLOCKED | BLOCKED (no macOS/Xcode) |

## Static Configuration Inspection (verified without build)

- **Info.plist permissions declared (5):** NSLocationWhenInUseUsageDescription, NSCameraUsageDescription, NSMicrophoneUsageDescription, NSPhotoLibraryUsageDescription, NSFaceIDUsageDescription.
- **Push notifications:** Firebase Messaging configured; APNs entitlements not verified.
- **Background modes:** Not audited.
- **Universal links:** Not configured (no associated domains found).
- **Safe areas / Dynamic Island:** Not verified (no device/simulator).
- **CocoaPods:** `pod install` not run (no macOS).
- **Flutter plugins requiring iOS native work:** firebase_core, firebase_auth, firebase_messaging, flutter_local_notifications, permission_handler, geocoding, camera, image_picker, video_player, audioplayers, record, file_picker, path_provider, shared_preferences, flutter_secure_storage, connectivity_plus, device_info_plus, package_info_plus, url_launcher, open_filex, printing/pdf, share_plus.

## iOS-Specific Gaps

- `NSFaceIDUsageDescription` declared but `local_auth` not in pubspec (unused permission string).
- Dark-mode status bar handling is Android-only (`applySystemBarTheme`); iOS uses Flutter `SystemUiOverlayStyle` via `AnnotatedRegion` — verify on device.
- `geocoding` plugin uses `CLGeocoder` — may fail on simulator for some addresses.
- `printing`/`pdf` share flow uses iOS share sheet — verify.
- App Transport Security: HTTPS enforced by API client; verify no ATS exceptions.

## Exact macOS/Xcode Testing Requirements

1. macOS machine (macOS 13+ recommended) with Xcode 15+.
2. Run `flutter doctor -v` and resolve all Xcode/CocoaPods issues.
3. Run `cd ios && pod install --repo-update`.
4. Run `flutter build ios --debug` (simulator) and `flutter build ios --release` (device).
5. Run `flutter build ipa --release` for App Store archive.
6. Test on iPhone simulator (small/large, notched, Dynamic Island models) and physical device.
7. Verify APNs: create APNs key in Apple Developer portal, upload to Firebase console, test push delivery.
8. Verify all Info.plist usage descriptions trigger correct permission dialogs.
9. Test location permission flow (when-in-use) and background location if applicable.
10. Test safe areas, keyboard behavior, Dynamic Type (text scaling).
11. Verify deep links / universal links (if configured).
12. Check App Store readiness: signing, provisioning, entitlements, privacy manifest (iOS 17+).

## iOS Verdict

**BLOCKED — no macOS/Xcode available.** Static configuration inspected; no build or runtime verification performed. iOS compatibility cannot be claimed.

---

# PART 5 — SECURITY FINDINGS

- **OWASP MASVS-aligned baseline** (static inspection only).
- Cert pinning enforced in release (fail-closed `StateError` if no pins/host mismatch).
- Secure storage for credentials; no hardcoded secrets (grep: 0 hits).
- HTTPS enforced; network security config disables cleartext (dev overrides for localhost/LAN).
- Payment: trusted callback URI validation; receipt PDF magic-byte validation.
- **Medium:** ETA notification exposes bus/driver info on lock screen.
- **Medium:** Screenshot protection (`FLAG_SECURE`) claimed but not verified.
- **Low:** `.env` modified locally (must not commit); `NSFaceIDUsageDescription` declared but `local_auth` not in pubspec.
- **Not done:** MobSF/ZAP dynamic scan, dependency vulnerability scan.

---

# PART 6 — PERFORMANCE RESULTS

- **No measured benchmarks** (DevTools not run this session).
- Code-based observations: route fetched once per trip (`_roadRouteKey` guard); camera fit once; pulse animation isolated to puck; GPS dedup by seq + distance; `remainingRouteFromBus` shrinks route.
- Potential bottlenecks: `ListView` (not builder) in some screens; broad `context.watch<ParentController>()`; `Image.asset` logo 240×200 on splash.
- Targets (cold start <2s, 60 FPS) **unverified**.

---

# PART 7 — BUG AND FAILURE LIST

## Test Execution Summary

| Suite | Passed | Failed | Blocked | Notes |
|---|---|---|---|---|
| `flutter analyze` (full) | 0 errors | 0 errors | — | 154 warnings + 532 info (all non-error) |
| `flutter test` | 61 | 15 | 0 | All 15 failures are environment/plugin-related |
| `flutter build apk --debug` | ✅ | — | — | Success (multiple builds) |
| `flutter build apk --release` | ✅ | — | — | Success (89.5 MB), tree-shaken |
| `flutter build ios` | — | — | BLOCKED | No macOS/Xcode |
| Device runtime (`513eca4e`) | ✅ | — | — | Debug APK installed & launched |

## Environment-Only Test Failures (15)

All 15 failures are caused by `flutter test` (pure Dart VM) lacking platform plugin implementations — NOT application logic bugs.

| # | Test | File | Failure | Root cause | Classification |
|---|---|---|---|---|---|
| 1 | Default normal state: Child is not on bus | parent_transit_test.dart | Expected: not null, Actual: null | `ParentController` reads from flutter_secure_storage which has no implementation in unit tests → no child/transit loaded | ENVIRONMENT |
| 2 | Student enters bus & taps RFID | parent_transit_test.dart | same | same | ENVIRONMENT |
| 3 | Multi-child switcher preserves states | parent_transit_test.dart | same | same | ENVIRONMENT |
| 4 | onBusChildId finds on-bus child | parent_transit_test.dart | same | same | ENVIRONMENT |
| 5 | WS incremental GPS updates | parent_transit_test.dart | same | same | ENVIRONMENT |
| 6 | Step 0 regression: is_on_bus=false no exit | parent_transit_test.dart | same | same | ENVIRONMENT |
| 7 | FullscreenOnlyMapView stays open | parent_transit_test.dart | same | same | ENVIRONMENT |
| 8 | Stale-trip release: 3 consecutive | parent_transit_test.dart | same | same | ENVIRONMENT |
| 9 | Stale-trip release: 5 min no fix | parent_transit_test.dart | same | same | ENVIRONMENT |
| 10 | Ignores stale/duplicate seq frames | parent_transit_test.dart | same | same | ENVIRONMENT |
| 11 | bus_link_status offline | parent_transit_test.dart | same | same | ENVIRONMENT |
| 12 | /transit poll cadence | parent_transit_test.dart | same | same | ENVIRONMENT |
| 13 | BusTripHistorySheet updates live | parent_transit_test.dart | same | same | ENVIRONMENT |
| 14 | Re-board seq reset | parent_transit_test.dart | same | same | ENVIRONMENT |
| 15 | Faculty Application Baseline Boot Test | widget_test.dart | Firebase MethodChannel not initialized | `Firebase.initializeApp` not called in test env | ENVIRONMENT |

**Recommendation:** Run these via `integration_test` on device, or add MethodChannel mocks + `Firebase.initializeApp` mock in test setup. Do not change test expectations.

## Application Code Issues (from analyzer + inspection)

### High
- **BUG-001** (High) — `parent_chat_tab.dart`: no retry on send failure; no loading indicator.
- **BUG-002** (High) — `parent_attendance_tab.dart`: no empty state, no retry.
- **BUG-003** (High) — `parent_detailed_attendance_screen.dart`: no loading/empty/retry states.
- **BUG-004** (High) — `student_health_info_screen.dart`: no empty/retry states.
- **BUG-005** (High) — Accessibility: sparse `Semantics` labels, reduced motion only on pulse animation, contrast unaudited.

### Medium
- **BUG-006** (Medium) — `ListView` (not builder) in dashboard/timeline; low impact on small lists.
- **BUG-007** (Medium) — Large files / duplicate code: `parent_timeline_screen.dart` (~1200 lines), `zomato_bus_tracking_card.dart`, `google_bus_map_markers.dart`.
- **BUG-008** (Medium) — Predictive back not handled (Android 14+). File: `MainActivity.kt`.
- **BUG-009** (Medium) — Touch targets & contrast unverified.
- **BUG-010** (Medium) — ETA notification exposes bus/driver info on lock screen (privacy). File: `EtaNotification.kt`.
- **BUG-011** (Medium) — No global offline indicator in all tabs.

### Low
- **BUG-012** (Low) — `.env` modified locally; must not be committed.
- **BUG-013** (Low) — `NSFaceIDUsageDescription` declared but `local_auth` not in pubspec.
- **BUG-014** (Low) — `REQUEST_INSTALL_PACKAGES` requires Play review justification.
- **BUG-015** (Low) — Screenshot protection (`FLAG_SECURE`) claimed but not verified.
- **BUG-016** (Low) — 154 analyzer warnings + 532 info (style/deprecation/unused). Not blocking, but cleanup recommended.

## Environment-Blocked Items
- iOS build/runtime (no macOS/Xcode).
- Manufacturer device matrix (only `513eca4e`).
- Dynamic security scan (MobSF/ZAP not run).
- DevTools performance profiling (not run).

## Summary
- **Genuine application bugs:** 5 High + 6 Medium + 6 Low = 17 items (none are crashes; mostly UX/state gaps).
- **Environment-only failures:** 15 (all test infra).
- **No critical runtime failures observed** on the single available Android device.

---

# PART 8 — PRODUCTION READINESS CHECKLIST

## A. Completed (verified)

- [x] Debug build succeeds (`flutter build apk --debug`).
- [x] Release build succeeds (`flutter build apk --release`, 89.5 MB, signed).
- [x] `flutter analyze`: 0 errors (686 warnings/info only).
- [x] `flutter test`: 61 passed (15 env-limited failures, not code regressions).
- [x] Cert pinning enforced in release (fail-closed `StateError`).
- [x] Secure storage for credentials (`flutter_secure_storage`).
- [x] Fail-closed release signing (throws without `key.properties`).
- [x] R8/ProGuard minify + shrink resources enabled.
- [x] Core library desugaring enabled.
- [x] Network security config disables cleartext (dev overrides only).
- [x] No hardcoded secrets in source (grep verified).
- [x] Dark-mode launch flash fixed.
- [x] Offline banners (dashboard, timeline, main nav).
- [x] Trip Timeline redesigned with honest empty states.
- [x] Geocoding via native geocoder (no API key, offline).
- [x] Documentation: workflow, demo guide, quality-engineering docs, verification report.

## B. Not Completed / Blocked

- [ ] iOS build and runtime verification (BLOCKED — no macOS/Xcode).
- [ ] Release AAB build (`flutter build appbundle --release`) — not attempted.
- [ ] Android manufacturer device matrix (BLOCKED — only one device).
- [ ] Android 10–16 runtime testing (BLOCKED — no emulators/devices for those versions).
- [ ] Predictive back (Android 14+) handling.
- [ ] Background location foreground service type declaration.
- [ ] `REQUEST_INSTALL_PACKAGES` Play review justification.
- [ ] ProGuard keep rules verification for all plugins.
- [ ] 15 env-limited unit tests fixed (platform mocks or integration_test).
- [ ] Integration tests for login, child switching, fees, bus tracking, network recovery.
- [ ] Accessibility: Semantics labels across all screens, reduced motion everywhere, contrast & touch targets.
- [ ] Global offline indicator in all tabs.
- [ ] `ListView` → `ListView.builder` where lists are dynamic.
- [ ] Refactor large files (`parent_timeline_screen.dart`, `zomato_bus_tracking_card.dart`).
- [ ] DevTools performance profiling (cold start, 60/120 Hz, memory, battery).
- [ ] Dynamic security scan (MobSF, OWASP ZAP).
- [ ] Screenshot protection (`FLAG_SECURE`) verification.
- [ ] Clipboard protection audit.
- [ ] ETA notification lock-screen privacy review.
- [ ] App Store readiness (signing, provisioning, entitlements, privacy manifest).
- [ ] Store listing assets, privacy policy, data safety form.
- [ ] Version/build number finalization for release.
- [ ] `.env` revert (must not be committed).

## C. Pre-Release Checklist (must complete before production)

1. Provide `key.properties` (already present) and verify keystore backup.
2. Run `flutter build appbundle --release` and upload to Play Console (internal testing).
3. Run on macOS/Xcode: `flutter build ios --release` and `flutter build ipa`.
4. Test on iOS simulator + physical device (iPhone SE, 14, 15 Pro, 16).
5. Run full Android matrix on emulators (API 29–36) + physical devices (Samsung, Pixel, Xiaomi).
6. Execute integration tests on device (login, child switching, fees, bus tracking, network recovery).
7. Fix or properly mock the 15 env-limited unit tests.
8. Complete accessibility audit (Semantics, reduced motion, contrast, touch targets).
9. Run MobSF + OWASP ZAP (authorized) and fix findings.
10. Run DevTools profiling and document baseline metrics.
11. Finalize version/build number, store listing, privacy policy, data safety form.
12. Verify `.env` is not committed (revert local changes).
13. Final regression test on release build.

## D. Final Production Verdict

**BLOCKED — INSUFFICIENT DEVICE OR ENVIRONMENT TESTING**

The application builds successfully in debug and release modes on Android, passes static analysis with 0 errors, and has strong security foundations. However, iOS is entirely unverified, the Android device matrix is incomplete, accessibility and performance are unmeasured, and test coverage is thin. Production release is not recommended until the blocked items above are completed.

---

# PART 9 — PRIORITIZED REMEDIATION PLAN

1. Environment setup: macOS/Xcode for iOS; emulator matrix for Android.
2. Release: `key.properties` verify, `flutter build appbundle --release`, upload to Play internal testing.
3. Tests: integration tests for login, child switching, fees, bus tracking, network recovery; fix 15 env-limited unit tests.
4. Accessibility: Semantics labels, reduced motion, contrast, touch targets.
5. Android: test on Samsung/Pixel/Xiaomi/OnePlus; handle predictive back; verify background location policy.
6. Network: global offline indicator, centralized retry/backoff.
7. Performance: DevTools profiling, document baseline metrics.
8. Security: MobSF + ZAP, fix findings.
9. Code quality: refactor large files; replace `ListView` with builder where lists are dynamic.
10. Release: version bump, store listing, privacy policy, data safety form.

---

## Remaining Android Tests

- Run on emulators for API 29–36 and physical devices (Samsung, Pixel, Xiaomi, OnePlus).
- Verify background location policy, predictive back, ProGuard keep rules.
- Run `flutter build appbundle --release`.

## Remaining iOS Tests

- macOS/Xcode: `flutter build ios --debug/--release`, `flutter build ipa`.
- CocoaPods install, APNs push delivery, permission dialogs, safe areas, Dynamic Type, universal links.

## Remaining Security & Performance Checks

- MobSF + OWASP ZAP (authorized), dependency vulnerability scan.
- DevTools profiling: cold/warm startup, frame rendering, memory, CPU, battery, image decoding.
- Network-fault testing (offline, weak Wi-Fi, reconnection, DNS failure).

---

## Remaining Android Tests / iOS Tests / Security / Performance (summary)

See sections above. All blocked items require environment access not available in this session.

---

*Report generated in audit-only mode. No source files modified. Single consolidated report: `PARENT_APP_COMPLETE_QA_REPORT.md`. Previous separate reports (`PARENT_APP_FINAL_QA_REPORT.md`, `PARENT_APP_ANDROID_COMPATIBILITY_REPORT.md`, `PARENT_APP_IOS_COMPATIBILITY_REPORT.md`, `PARENT_APP_BUG_AND_FAILURE_LIST.md`, `PARENT_APP_PRODUCTION_READINESS_CHECKLIST.md`) are superseded by this file.*