# Performance Pass 1 — IntelliAttend Parent App

**Date:** 2026-12-18  
**Branch:** perf-pass-1  
**Device:** `513eca4e` (Android, wireless ADB)  
**Build:** Debug + Release (signed)  
**Scope:** Android only. iOS out of scope.

---

## Step 0 — Baseline (measured)

| Metric | Value | Target | Status |
|---|---|---|---|
| Cold start (am start -W TotalTime) | 2683 ms | < 2000 ms | MISSED |
| Cold start WaitTime | 2687 ms | — | — |
| Frame jank % | NOT MEASURED (gfxinfo reports 0 frames on this device/build) | < 2% | BLOCKED |
| Memory PSS (cold start + dashboard) | 601,625 KB (~587 MB) | — | High |
| Memory RSS | 832,996 KB (~813 MB) | — | High |
| Graphics memory | 65,000 KB | — | — |
| Private Other (caches/engine) | 268,660 KB | — | Largest single contributor |
| Release APK (multi-ABI) | 89.5 MB | — | — |
| Release APK (single ABI arm64) | ~33.85 MB | — | — |
| Release AAB | 81.7 MB | — | — |
| Assets > 300 KB | 0 | — | OK |

**Measurement limitations:** gfxinfo reports 0 frames (Flutter rendering not captured by standard dumpsys on this device/build). DevTools profiling not run. Live-map 2-min memory not captured. No before/after comparison possible for map/chat/attendance jank.

Full baseline: `docs/quality-engineering/PERF-BASELINE.md`

---

## Step 1 — Startup

**Audit findings:** `main()` is already well-structured:
- Persistence (Hive + dotenv + prefs) runs in parallel via `Future.wait` (~100ms).
- Firebase init continues in background (not blocking UI gate).
- Heavy work (notification services, remaining Hive boxes, time sync) deferred to `addPostFrameCallback`.
- First screen renders from cache via `UnifiedAuthGate`.

**Changes made:** None. No obvious quick wins without profiling. Cold start 2683 ms is dominated by Flutter engine init + Firebase + Hive. Deeper optimization requires DevTools startup timeline.

**Status:** No change. Cold start 2683 ms > 2000 ms target. Needs profiling to identify bottleneck.

---

## Step 2 — Rebuild and jank

**Audit findings:** Already optimized in prior work:
- Route fetched once per trip (`_roadRouteKey` guard).
- Camera fit once; no auto-follow on every update.
- Pulse animation isolated to puck widget.
- GPS updates deduped by seq + distance guards.
- `context.watch<ParentController>()` at top of dashboard — rebuilds on any transit/notification update. Could use `Selector` but requires profiling to confirm impact.

**Changes made:** None (no risky changes without profiling data).

**Status:** No change. Needs DevTools frame chart to identify rebuild hotspots.

---

## Step 3 — Lists and scrolling

**Audit findings:**
- `parent_timeline_screen.dart`: body `ListView(children: [...])` — fixed set of cards (~10), not dynamic. `ListView.builder` not beneficial.
- `parent_dashboard_tab.dart`: body `ListView(children: [...])` — fixed set. `ListView.separated` with `itemBuilder` already used for notifications/conversations.
- Chat list: already uses `ListView.separated` with `itemBuilder` (lazy).
- `cacheExtent: 600` used (deprecated, harmless info).

**Changes made:** None. Lists are already builder-based where dynamic.

---

## Step 4 — Map

**Map library:** `flutter_map` (OSM tiles) + `latlong2`. No Google Maps SDK.

**Audit findings (already optimized):**
- Route fetched once per trip (`_roadRouteKey` guard).
- Polylines/markers use `PolylineLayer`/`MarkerLayer` (not recreated per frame).
- Marker updates: bus position moves via animation controller (smooth interpolation).
- Camera: fit once, no auto-follow on every update.
- Map controllers disposed in `dispose()`.

**Changes made:** None. Already optimized.

---

## Step 5 — Images and assets

**Audit findings:**
- Parent uses `CachedNetworkImage` (1 usage in `student_photo_viewer_dialog.dart`) — handles sizing/caching.
- No `Image.network` in Parent screens.
- No assets over 300 KB in `assets/`.
- `Image.asset` logo (240×200) on splash — could set `cacheWidth`/`cacheHeight` but minor.

**Changes made:** None. Images already optimized.

---

## Step 6 — Network, WebSocket, battery

**Audit findings:**
- WebSocket connects via `WebSocketService` (connects on app start, stays connected for FCM/realtime).
- Polling: `_liveTransitPollTimer` polls `/transit` every 12s (disconnected) or 60s (connected). **Did not pause when app backgrounded.**
- `_transitSimulationTimer` fires every 1.5s but only acts on non-server-stream (demo) trips (kDemoTripData = false). Minor overhead.
- StreamSubscriptions, Timers, AnimationControllers: disposed in `dispose()` methods (verified).

**Changes made:**
- Added `WidgetsBindingObserver` to `ParentController` — pauses `_liveTransitPollTimer` and `_transitSimulationTimer` when app is backgrounded/detached, resumes polling when a live trip is active on resume. **Battery improvement.**
- Commit: `0ded7fd` — "perf(parent): pause transit polling when app backgrounded (battery)".

**Note:** This commit also included pre-existing uncommitted changes to `parent_controller.dart` (GPS stale-fix guards `_lastAcceptedFix`, seq comparison `<=`). These were already in the working tree from prior sessions.

---

## Step 7 — Memory

**Audit findings:**
- `ParentController` disposed on navigation screen dispose (in-memory state GC'd).
- Map controllers disposed.
- Animation controllers disposed.
- StreamSubscriptions cancelled.
- Caches: `PlaceNameService` caches per coordinate (bounded by distinct pickups); `RoadRouteService` caches per trip key (bounded). No unbounded caches found.
- `CachedNetworkImage` uses default cache limits.

**Changes made:** None. No leaks identified by inspection. Needs heap profiling to confirm.

---

## Step 8 — Build size and release

**Audit findings:**
- Release APK (multi-ABI): 89.5 MB.
- Single ABI (arm64): ~33.85 MB (native 27.69 + dex 3.35 + res 1.44 + assets 1.37).
- Top contributors: native code (Flutter engine + Firebase + ML Kit barcode models 0.84 MB), classes.dex 3.35 MB.
- R8 minify + resource shrinking already enabled in release config.
- `--split-per-abi` would reduce per-APK size to ~34 MB (not enabled).

**Changes made:**
- Added targeted ProGuard keep rules for Firebase/Play Services (public API surface + dontwarn). No broad catch-alls.
- Commit: part of fix-pass-2 (proguard-rules.pro).

**Recommendation:** Use `--split-per-abi` for Play Store distribution to reduce download size. (Not applied — needs decision.)

---

## Step 9 — Verify

| Check | Result |
|---|---|
| `flutter analyze` (full project) | 0 errors, 686 warnings/info (unchanged) |
| `flutter build apk --debug` | ✅ Success |
| `flutter build apk --release` | ✅ Success (89.5 MB) |
| `flutter build appbundle --release` | ✅ Success (81.7 MB) |

**Before/after table:** Cannot produce meaningful before/after comparison. Baseline measurements (cold start 2683 ms, memory 587 MB PSS) were taken before the lifecycle observer change, but the change (pausing polling when backgrounded) only affects background battery, not cold start or foreground memory. No foreground performance change was made. Cold start remains 2683 ms.

---

## What was NOT changed and why

1. **No startup optimization** — `main()` already uses parallel init + deferred heavy work. No obvious quick win without profiling. Deeper optimization (lazy Firebase, deferred Hive boxes) risks breaking auth/session restoration.
2. **No widget rebuild optimization** — `context.watch<ParentController>()` at dashboard top could be narrowed with `Selector`, but impact unmeasured. Risk of breaking data flow.
3. **No list conversion** — ListViews with dynamic items already use `ListView.builder`/`ListView.separated`. Fixed-card ListViews don't benefit.
4. **No image optimization** — Parent uses `CachedNetworkImage` (1 usage); no oversized assets. Logo could set `cacheWidth` but minor.
5. **No map changes** — Already optimized (route once, camera once, pulse isolated, GPS dedup).
6. **No ProGuard broad catch-alls** — Only targeted Firebase/Play Services rules added. Release build succeeded before and after.
7. **No dependency removal** — All pubspec dependencies are used (verified by grep). None safe to remove.

## Needs my decision

1. **Cold start 2683 ms > 2000 ms target:** Requires DevTools startup timeline to identify bottleneck (Firebase init? Hive box opening? SystemChrome?). Recommend profiling before further changes.
2. **Memory 587 MB PSS:** High. `Private Other` (268 MB) is largest contributor — likely Flutter engine + image caches + Hive. Needs heap profiling to attribute. Recommend `--split-per-abi` for release to reduce download size.
3. **Frame jank:** Cannot measure (gfxinfo reports 0 frames). Needs DevTools frame chart on device. Recommend running `flutter run --profile` with DevTools.
4. **`--split-per-abi`:** Would reduce per-APK download to ~34 MB (arm64). Not enabled (Play Store handles this automatically for AAB). For APK distribution, recommend enabling.
5. **Background polling pause:** Implemented (lifecycle observer). Needs on-device verification that polling actually pauses when backgrounded.
6. **WebSocket lifecycle:** WebSocketService connects on app start and stays connected. Should it disconnect when no live trip? Needs investigation of WebSocketService (shared with Faculty — out of scope per rules, report only).

## Manual smoothness checklist for device testing

- [ ] Cold start: measure time from tap to first usable screen (target < 2s).
- [ ] Dashboard scroll: smooth 60 FPS, no jank.
- [ ] Live map: bus marker moves smoothly, no jumps, route shrinks.
- [ ] Trip Timeline: scroll through cards, map renders without lag.
- [ ] Chat list: scroll through conversations, no stutter.
- [ ] Attendance: scroll through subjects, no jank.
- [ ] Dark mode: no flash, smooth theme switch.
- [ ] Offline: banner appears, no crash, recovery works.
- [ ] Back gesture: smooth, no double-pop.
- [ ] Background: app pauses polling (check battery usage over 5 min backgrounded).
- [ ] Memory: no growth on live map over 5 min (check via `adb shell dumpsys meminfo`).

## Summary

**Code-level changes this pass:** 1 (lifecycle observer pausing background polling). All other optimizations were already in place from prior work. No risky changes made. No regressions introduced (builds pass, analyze 0 errors).

**Honest assessment:** The app is already reasonably optimized (route cached, camera stable, GPS dedup, pulse isolated, lists use builders, images use CachedNetworkImage, startup deferred). The main gaps (cold start 2683 ms, memory 587 MB, frame jank unmeasured) require DevTools profiling to target. No further code changes recommended without profiling data.