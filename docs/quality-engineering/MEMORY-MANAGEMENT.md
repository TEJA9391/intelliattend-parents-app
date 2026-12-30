# Memory Management — IntelliAttend Parent

## Baseline (verified from code)

### Controllers & listeners
- `ParentController` (ChangeNotifier) holds children, transits, notifications, loading flags. Watched broadly in dashboard.
- Map: `MapController` disposed in `BusTripLiveScreen.dispose()`.
- Animation controllers: pulse animation in bus card; verify dispose.
- TextEditingControllers: report-issue sheet uses `TextEditingController` disposed via `.whenComplete(desc.dispose)`.
- StreamSubscriptions: WebSocket/FCM — verify cancellation in dispose (not fully audited).

### Caches
- `PlaceNameService` caches place names per rounded coordinate (bounded by distinct pickups).
- `cached_network_image` disk/memory cache — default limits; verify.
- Hive boxes for students/attendance — verify close on logout/session change.
- `RoadRouteService` caches routes per trip key (bounded).

### Image decoding
- Logo 240×200 on splash; child avatars via cached_network_image. Verify decode sizes.

### Risks
1. `ParentController` retained across navigation (provided at app root) — holds transit data for all children; acceptable but watch for stale state on logout.
2. No unbounded caches identified beyond image cache (default).
3. Potential leak: FCM token refresh listener not verified for cancellation.

## Status
Baseline from code inspection. Heap profiling not run.