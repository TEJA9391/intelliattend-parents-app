# Regression Report — IntelliAttend Parent

## Baseline
- `flutter analyze` on changed files: 0 errors; info/warnings only (style/const/curly braces).
- `flutter build apk --debug`: ✅ succeeds.
- Device install on `513eca4e`: ✅ Success (multiple iterations).

## Regressions observed / fixed during session
1. **Dark-mode reopen blue/white flash** — caused by night `launch_background_color` = white + MainActivity forcing white nav bar. Fixed.
2. **Dashboard loading screen navy** — hardcoded `#0F172A` in dark mode. Fixed to `AppTheme.bg`.
3. **Trip Timeline invisible text** — selected chip label black-on-dark / white-on-light. Fixed to teal.
4. **"In progress" status wrapping to two lines** — fixed with `maxLines: 1`, `softWrap: false`.
5. **Missing pickup+distance strip** — restored via `_buildTripQuickInfo`.
6. **Report-issue category dropdown misalignment** — fixed with `isExpanded`, `menuMaxHeight`, ellipsis.
7. **Duplicate "Bus Bus #14" label** — fixed.

## Test execution (2026-12-17)
- `flutter test`: 61 passed, 15 failed.
- Failures are environmental, not code regressions:
  - `widget_test.dart` "Faculty Application Baseline Boot Test" — Firebase core MethodChannel not initialized in pure unit-test environment.
  - `parent_transit_test.dart` — `MissingPluginException` for `flutter_secure_storage` (no platform implementation in `flutter test`).
- These tests require platform channels / device or integration-test harness. Recommend running via `integration_test` on device `513eca4e` and Firebase Test Lab.
- No failures attributable to this session's changes were identified by inspection.

## Not yet verified
- iOS build/runtime.
- Full device matrix.
- Network-fault behavior.