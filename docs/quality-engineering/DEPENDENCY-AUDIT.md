# Dependency Audit — IntelliAttend Parent App

**Generated:** 2026-12-19 (static audit, no dynamic scan)

## Method
- `flutter pub outdated` run against pubspec.lock.
- Manual review of all 46 direct dependencies.
- `flutter pub deps` not executed (lockfile already resolved).
- No CVE database available offline; versions compared against latest published.

## Discontinued packages (action required)
| Package | Status | Risk |
|---|---|---|
| `flutter_secure_storage_macos` | Discontinued (transitive) | Low — macOS only; replaced by newer plugin |
| `js` | Discontinued (transitive) | Low — Dart 3 interop replacement available |

## Direct dependencies with major-version lag (security-relevant)
| Package | Current | Latest | Risk | Notes |
|---|---|---|---|---|
| `firebase_core` / `firebase_auth` / `firebase_messaging` | 3.x / 5.x / 15.x | 5.x / 7.x / 17.x | Medium | Major version jumps; security patches in newer; test thoroughly before upgrading |
| `connectivity_plus` | 6.1.5 | 7.3.2 | Low | API change (`checkConnectivity` returns list now already) |
| `device_info_plus` | 10.1.2 | 13.3.0 | Low | Used for device binding |
| `file_picker` | 10.3.10 | 13.6.3 | Low | File selection |
| `permission_handler` | 11.x | 12.x | Low | Permission prompts |
| `flutter_secure_storage` | 9.2.4 | 11.2.0 | Medium | Stores tokens/creds — security-relevant; upgrade recommended |
| `cached_network_image` | 3.4.1 | 4.1.2 | Low | Image caching |
| `shared_preferences` | 2.2.1 | 2.5.x | Low | |
| `dio` | 5.9.2 | 5.11.1 | Low | HTTP client (security-relevant but minor) |

## Transitive dev dependencies (no production impact)
- `cli_util`, `json_annotation`, `lints` — dev-only.

## Assessment
- **No known critical CVEs identified** in the pinned versions by static review.
- **70 upgradable** dependencies (locked to older versions) — recommend running `flutter pub upgrade` in a dedicated PR with full regression testing, **not** during a security hotfix.
- **2 discontinued** transitive packages — low risk, replace during next dependency refresh.
- **Risk level: Medium** — many versions are 1–2 major versions behind; not a blocker but should be addressed in a planned upgrade pass.

## Actions recommended (not executed)
1. Run `flutter pub upgrade` on a feature branch + full regression test.
2. Upgrade `firebase_*` and `flutter_secure_storage` first (security-relevant).
3. Replace discontinued transitive packages.
4. Re-run `flutter analyze` + `flutter test` + release build after upgrade.

## What could NOT be verified
- **MobSF / OWASP ZAP / dependency CVE scan** — tools not installed and no authorized target. Marked BLOCKED, not claimed.