# Cross-Platform Architecture — IntelliAttend Parent

## Baseline (verified)

- **Flutter**: 3.44.6 stable (Dart 3.12.2), SDK constraint `>=3.0.0 <4.0.0`.
- **App version**: 2.4.0+140 (`pubspec.yaml`).
- **Android**: namespace `com.intelliattend.faculty`, applicationId `com.intelliattend.parent`, minSdk 26, targetSdk = `flutter.targetSdkVersion`, compileSdk = `flutter.compileSdkVersion`, Java/Kotlin 17, core library desugaring enabled.
- **iOS**: deployment target 13.0 (Xcode project + Podfile commented platform).
- **State management**: Provider only (57 imports; no Riverpod/Bloc/GetX/MobX).
- **Navigation**: `ParentMainNavigationScreen` (5 tabs: Home, Academics, Chat, Notices, Profile) with floating pill nav + `IndexedStack`-style children. Routes pushed via `Navigator.push`.
- **API**: centralized `Core/Network/api_client.dart` (Dio), base URL from `.env`, token + device headers. Endpoints all under `/api/v1/...`.
- **Auth**: `UnifiedAuthGate` → `ParentMainNavigationScreen`; session bound to Firebase UID via `ParentSecureStorage`; FCM device enrollment; Play Integrity + root detection deps.
- **Local storage**: `shared_preferences`, `hive`, `flutter_secure_storage`, `path_provider`.
- **Realtime**: WebSocket ticket (`/api/v1/parent/websocket/ticket`) + FCM data messages (`bus_transit_update`); `SyncFcmHandler`.
- **Maps**: `flutter_map` + `latlong2` (OSM tiles), `RoadRouteService` (OSRM). No Google Maps SDK.
- **Push**: `firebase_messaging`, `flutter_local_notifications`.
- **Payments**: `fee_payment_service.dart` (Razorpay-style verify/confirm + PDF receipt validation).
- **Security deps**: Play Integrity 1.3.0, rootbeer-lib 0.1.0, Firebase BoM 32.7.0.

## App entry flow
`main.dart` → `UnifiedAuthGate(persistenceFuture, firebaseReady)` → (phase) → `ParentMainNavigationScreen`.

## Parent feature map (lib/Presentation/Features/Parent)
- Screens: dashboard, academics (attendance/timetable/report cards/homework), attendance tab, profile, chat, notices, trip timeline (live/fullscreen/full-map), leaves, fees, support, health/guardian info, ID card.
- Controllers: `ParentController` (children, transit, notifications, support contacts, loading flags).
- Models: `parent_models.dart` (`ChildProfile`, `StudentBusTransit`, `ParentNotificationMessage`).
- Widgets: maps (dark/google/uber/fullscreen), cards (trip details/splits/timeline), markers, ETA card.

## Known architectural constraints
- `minSdk 26` excludes Android 8/9 (API 24–25) — documented; do not claim Android 10+ only without noting this floor.
- iOS 13.0 floor — covers iPhone 6s+; no Dynamic Island-specific handling verified.
- No automated test coverage beyond 5 test files (chaos/engine/parent_transit/security/widget).
- `.env` is modified locally and must never be committed.

## Performance-relevant facts
- Map route fetched once per trip via `_roadRouteKey` guard; camera fit once; pulse animation isolated to puck.
- GPS updates deduped by sequence + distance guards in `ParentController`.
- Lists use `ListView` (not builder) in several screens — candidate for lazy rendering.
- `Image.asset` logo (240×200) loaded on splash.

## Status
Baseline captured from repository inspection. No code changes in this phase.