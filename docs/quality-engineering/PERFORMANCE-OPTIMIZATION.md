# Performance Optimization — IntelliAttend Parent

## Baseline measurements (not yet captured)
DevTools profiling not run in this session. Targets from task spec:
- Cold startup < 2 s on reference device.
- Consistent 60 FPS on 60 Hz devices.
- No sustained jank during navigation.
- No memory growth during repeated navigation.

## Identified candidates (from code inspection)

### Widget rebuilds
- `ParentController` is a `ChangeNotifier` watched broadly; dashboard rebuilds on any transit/notification update. Consider splitting notifiers or using `Selector`.
- `ListView` (not builder) used in several lists → candidate for `ListView.builder` with lazy rendering.
- `FlutterMap` rebuilt on parent state changes — ensure `MapController` stability and `const` children.

### Map/tracking (already optimized)
- Route fetched once per trip via `_roadRouteKey` guard (no per-frame refetch).
- Camera fit once; no auto-follow on every update.
- Pulse animation isolated to puck widget.
- GPS dedup by sequence + distance guards.
- `remainingRouteFromBus` shrinks route as bus approaches.

### Memory
- Image caching via `cached_network_image` — verify cache size limits.
- Hive boxes opened for students/attendance — verify close on logout.
- StreamSubscriptions in WebSocket/FCM — verify cancellation in dispose.
- `AnimationController`s in cards — verify dispose.

### Network
- API client uses Dio; timeouts to verify (default 30s?).
- Retry strategy not centralized — to verify.
- Duplicate request prevention: `ParentController` has `childrenLoaded`/`isLoading` flags; verify no duplicate fetches on tab switches.

### Startup
- `persistenceFuture` awaited in `UnifiedAuthGate`; Firebase init + secure storage migration on cold start. Measure.

## Measurement plan
1. Run `flutter run --profile` on device `513eca4e`.
2. Capture DevTools: startup timeline, frame chart, memory, network.
3. Record baseline numbers in this doc.
4. Apply one change at a time; re-measure.

## Status
No measurements captured yet. This doc is a candidate list + plan, not results.