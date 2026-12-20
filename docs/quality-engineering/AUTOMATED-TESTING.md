# Automated Testing — IntelliAttend Parent

## Baseline (verified)

Test files (5) in `test/`:
- `chaos_engine_test.dart`
- `engine_test.dart`
- `parent_transit_test.dart`
- `security_hardening_test.dart`
- `widget_test.dart`

No `integration_test/` usage verified beyond `perf_trace_test.dart` (integration_test dir).

## Coverage gaps
The task requires tests for: login/logout, guardian lookup, multi-child switching, dashboard, attendance, academic info, fee calculations, payment verification, receipt downloads, notifications, bus tracking, network recovery, session expiration, unauthorized access, app lifecycle restoration. **None of these have dedicated widget/integration tests today.**

## Recommended test plan
1. Unit tests: `derivedDistanceKm`, `derivedElapsedSec`, `_statusLabel`, date-range filtering, `_pickupLabel`, GPS dedup logic.
2. Widget tests: Trip Timeline (period selector, empty state, status pill one line), dashboard loading state, login gate.
3. Integration tests: login flow, child switching, fee receipt download (mock backend), bus tracking map render.
4. API contract tests: mock Dio responses for transit/fees/notifications.
5. Device tests: Firebase Test Lab for Android matrix; Xcode simulator for iOS (requires macOS).

## Status (2026-12-17)
- Executed `flutter test`: 61 passed, 15 failed.
- Failures are environmental (Firebase MethodChannel not initialized; flutter_secure_storage MissingPluginException in pure unit-test env), not code regressions.
- New tests not yet written. Recommended to add unit/widget/integration tests per plan above, runnable on device.