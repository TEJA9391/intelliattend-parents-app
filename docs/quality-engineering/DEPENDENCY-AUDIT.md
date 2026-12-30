# Dependency Audit — IntelliAttend Parent App

**Generated:** 2026-12-19 · **Updated after upgrade pass:** 2026-12-30 (static audit, no dynamic CVE scan)

## Method
- `flutter pub outdated` against `pubspec.lock`.
- `flutter pub upgrade` (minor/patch) + targeted security-major upgrades.
- `flutter analyze`, `flutter test` (88/88), `flutter build apk --debug`, `flutter build apk --release`.
- No CVE database available offline; versions compared against latest published.

## Upgraded (completed)
| Package | Before | After | Notes |
|---|---|---|---|
| `flutter_secure_storage` | 9.2.4 | **11.2.0** | AES-GCM + RSA-OAEP default on Android; discontinued `flutter_secure_storage_macos` removed; migrated 3 call sites |
| `firebase_core` / `firebase_auth` / `firebase_messaging` | 3.15 / 5.7 / 15.2 | **5.3.0 / 7.2.0 / 17.2.0** | Android BoM raised to 35.3.0 (`FirebaseSDKVersion`), Kotlin Gradle plugin 2.2.20 → 2.4.0, `compilerOptions` DSL |
| `file_picker` | 10.3.10 | **13.6.3** | New `FilePicker.pickFiles()` list API; 5 call sites migrated |
| `share_plus`, `device_info_plus`, `vibration`, `package_info_plus` | 12.x / 10.x / 2.x / 8.x | **13.3.1 / 13.3.0 / 3.3.0 / 10.2.2** | Required for `win32 6.x` compatibility |
| `dio`, `crypto`, `shared_preferences`, `sqflite`, `url_launcher`, `provider`, `path_provider`, etc. | older | **83 packages** upgraded via `flutter pub upgrade` | Minor/patch only |

## Remaining discontinued / lag (not upgraded)
| Package | Status | Reason |
|---|---|---|
| `js` (transitive, web only) | Discontinued | Pulled by Firebase web plugins; Android/iOS unaffected |
| `cached_network_image` 3.4.1 → 4.1.2 | Major lag | Non-security UI caching; deferred |
| `permission_handler` 11.4 → 13.1.1 | Major lag | Android 14+/iOS permission API changes; separate pass |
| `connectivity_plus` 6.1.5 → 7.3.2 | Major lag | API change; tested mock handler currently matches 6.x |
| `mobile_scanner`, `syncfusion_flutter_charts`, `google_fonts`, `weather_timezone` etc. | Major lag | Large API surface; not security-critical |

## Assessment
- **Security-relevant lag resolved**: `flutter_secure_storage` and `firebase_*` now current; discontinued `flutter_secure_storage_macos` removed.
- **No known critical CVEs identified** by static review; dynamic CVE scan still unavailable offline.
- **Risk level: Low–Medium** (remaining lag is mostly non-security UI/media plugins).

## What could NOT be verified
- **MobSF / OWASP ZAP / dynamic CVE scan** — tools not installed and no authorized target. Marked BLOCKED, not claimed.
- **On-device runtime smoke test after upgrade** — ✅ completed on `513eca4e`: booted to login/verification screen with no FATAL EXCEPTION or Firebase initialization errors.
