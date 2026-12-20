# IntelliAttend Parent App — Workflow & Required Data

Plain-language documentation of how the Parent app works and what it needs from the
backend. Written to be traceable to the code — endpoint names, screen files and
services below are taken from the actual repository, not invented.

Base URL is the existing configured API (tunnel during development, production
`https://api.intelliattend.app`). All protected calls use the existing auth token
and device headers via `Core/Network/api_client.dart`.

---

## 1. App structure (navigation)

Entry: `lib/main.dart` → `UnifiedAuthGate` → `ParentMainNavigationScreen`.
Five tabs (`lib/Presentation/Features/Parent/Screens/parent_main_navigation_screen.dart`):

| Tab | Screen | Main purpose |
|---|---|---|
| Home | `parent_dashboard_tab.dart` | Child summary, live bus card, quick actions, timetable/attendance/report card/homework |
| Academics | (academics tab) | Attendance, subjects, timetable, report cards, homework |
| Chat | (messaging) | Parent–school messaging |
| Notices | (notices) | School notices/announcements |
| Profile | `parent_profile_tab.dart` | Guardian info, health records, security, **Trip Timeline**, support |

Trip Timeline entry: Profile → "Trip Timeline" → `parent_timeline_screen.dart`
(the file was renamed from "Your Timeline" to "Trip Timeline").

---

## 2. Workflows

### 2.1 Login / session
- Dev/session login: `/api/v1/parent/auth/dev-login`, `/api/v1/parent/auth/verify-session`.
- Current user: `/api/v1/parent/auth/me`.
- Logout: `/api/v1/parent/auth/logout`.
- Guardian profile: `/api/v1/parent/guardian`; preferences `/api/v1/parent/preferences`.
- Device enrollment/FCM/session checks: `/api/v1/parent/device/enrollment`,
  `/api/v1/parent/device/fcm-token`, `/api/v1/parent/auth/status`, `/api/v1/time`.
- Identity is bound to the Firebase account UID (`ParentSecureStorage`) — a
  different account on the same device does not inherit cached children.

### 2.2 Child linking
- List/students: `/api/v1/parent/students`, detail `/api/v1/parent/students/{id}`.
- Avatar: `/api/v1/parent/students/{id}/avatar`.
- Only children returned for the logged-in guardian are shown; the dashboard shows
  an honest "No children linked" state until the server/cache provides children
  (no fake placeholder children — this fixes the old 3→1 card flicker).

### 2.3 Home / live bus tracking
- Transit source of truth: `ParentController` (`_childTransits`).
  - REST: `/api/v1/parent/students/{id}/transit`.
  - Real-time: WebSocket via `/api/v1/parent/websocket/ticket` and FCM data
    messages of type `bus_transit_update` (`Services/sync_fcm_handler.dart`).
- Out-of-order / stale fixes are ignored per trip/run/sequence number.
- Map: `flutter_map` (OSM tiles) widgets `dark_bus_map.dart`,
  `google_bus_map_widget.dart`, `uber_style_bus_map.dart`. Route geometry from
  `serverRoutePoints` or `RoadRouteService` (OSRM road route); no fabricated
  straight-line fallback is drawn.
- ETA: `trip_eta_status.dart` + `EtaNotificationBridge` (Android channel
  `intelliattend/eta_notification`). Same coordinate-derived progress drives the
  in-app state and the Android ETA notification. No iOS Live Activities.
- Live/arrival statuses are derived from real fields (`is_on_bus`, `stage`,
  `boarded_at`, `reached_at`, `deboarded_at`, `estimated_minutes`).

### 2.4 Academics
- Attendance: `/attendance`, `/attendance/today`, `/attendance/logs`, `/attendance/subjects`.
- Timetable: `/api/v1/parent/students/{id}/timetable`.
- Report cards: `/api/v1/parent/students/{id}/report-cards`.
- Homework: `/api/v1/parent/students/{id}/homework`.
- Mentors: `/api/v1/parent/students/{id}/mentors`.
- Leaves: `/api/v1/parent/students/{id}/leaves`, cancel `/leaves/{leaveId}/cancel`.

### 2.5 Fees & receipts
- Fees list: `/api/v1/parent/fees`, `/api/v1/parent/students/{id}/fees`.
- Verify/confirm: `/api/v1/parent/fees/verify`, `/fees/confirm` (and per-student).
- Paid rows show a download icon. Tapping requests
  `/api/v1/parent/students/{childId}/fees/{feeId}/receipt[.pdf]` and validates
  PDF content-type/magic bytes (`Services/fee_payment_service.dart`). No HTML is
  saved as `.pdf` and no fake receipt is generated. **Requires backend to return a
  verified parent-scoped PDF receipt** — until then the app shows "unavailable".

### 2.6 Trip Timeline (Profile)
- Date periods: Today / Yesterday / Last Week + calendar icon.
- Shows, for real trip data only: compact summary, map (pickup → destination road
  route with thinner blue line), pickup place + distance strip, trip details,
  live tracking (active only), Bus & Driver details (Call Driver / School Transport),
  Trip activity, and three actions (Share Trip, Download Report, Report Issue).
- Real data sources: `ParentController.childTransit()`, `controller.notifications`
  (`/api/v1/user/notifications`), support contacts (`/api/v1/parent/support/contacts`),
  `RoadRouteService`.
- Calls use the native dialer (`tel:`) with confirmation; missing numbers are
  handled without fabricating contact data.
- Share Trip uses the native share sheet with a real trip summary (no fake link).
- Download Report generates a local PDF from real trip data (`pdf` + `printing`).
- Report Issue validates input and is trip-associated, but does **not** submit —
  no backend issue-report endpoint exists yet; it says so honestly.

### 2.7 Notices / Chat / Support
- Notices: `/api/v1/parent/notices`.
- Messaging: `/api/v1/parent/messaging`; support chat `/api/v1/parent/support/chat`,
  history, FAQs, tickets (`/support/tickets/...`).
- Notifications (read/star/archive): `/api/v1/user/notifications` and subroutes.
- Support contacts: `/api/v1/parent/support/contacts` (used by Trip Timeline's
  School Transport button).

---

## 3. What the Parent app requires from the backend

### 3.1 Already available (used today)
- Auth/session, guardian profile, preferences, time sync.
- Student list/detail/avatar, attendance, timetable, report cards, homework, mentors, leaves.
- Fees list/verify/confirm, notices, messaging/support chat/tickets/contacts,
  `/api/v1/user/notifications`, device enrollment/FCM token.
- Live transit REST + WS + FCM `bus_transit_update`, with `trip_id`, `run_id`, `seq`,
  timestamps, `is_on_bus`/`stage`, coords, speed/heading, bus/driver labels,
  boarded/reached/deboarded times, `estimated_minutes`.
- Support contacts with a phone number for transport/admin roles.

### 3.2 Required but missing (honest unavailable states today)
| Capability | Needed endpoint/data | Current state |
|---|---|---|
| Date-wise trip history (Today/Yesterday/Last Week, multiple trips) | `GET /api/v1/parent/students/{childId}/trips?from=&to=` | Only current/last trip shown; past dates show empty state |
| Per-trip recorded events | `GET /api/v1/parent/trips/{tripId}/timeline` | Activity derived from current transit + notifications |
| Server road-route geometry | `route_polyline` in transit or `/trips/{id}/route` | Uses OSRM fallback; straight line never drawn |
| Per-school campus & per-student home coords | `dest_lat`, `dest_lng` in transit | Client uses fallback coords |
| Server ETA (`eta_seconds`/`estimated_minutes`) | in transit/WS payload | Shown as "Unavailable" when absent |
| Secure trip sharing | `POST/DELETE /trips/{id}/share` (token, expiry, revoke, audit) | Native share of a read-only summary only; no link generated |
| Authorized trip report download | `GET /trips/{id}/report` (PDF) | Local PDF from available data |
| Transport issue reporting | `POST /api/v1/parent/support/...` with reference number | Form validates but does not submit |
| Verified fee receipt PDF | parent-scoped PDF endpoint returning real PDF | "Receipt unavailable" until provided |
| Journey statistics by period | history endpoint aggregates | Section removed from Timeline |

See `SERVER_CHANGES_NEEDED.md` for the full transit/FCM payload contract.

### 3.3 Data-quality issues observed on device
- Destination coordinates sometimes flip to a pickup-adjacent point; the app now
  ignores degenerate destination==pickup values, but the backend should send
  stable destination coords per direction.
- Stale/out-of-order GPS positions are rejected client-side by sequence and
  distance guards; the backend should stamp monotonic `seq` and server `timestamp`.

---

## 4. Security / privacy rules applied
- All protected calls authenticated; parent→child ownership enforced server-side.
  The client never trusts a child id supplied by another user.
- No secrets/API keys in Flutter source or logs. Navigation bar/status bar colors
  are set at runtime from system night mode (no hardcoded white).
- No fabricated buses, receipts, share links, reports, statistics or submissions.
- Phone numbers shown only when authorized/available; call requires confirmation.
- No internal DB IDs in share text or reports.

---

## 5. Useful code map
- State/controller: `lib/Presentation/Features/Parent/Controllers/parent_controller.dart`.
- Models: `lib/Presentation/Features/Parent/Models/parent_models.dart` (`StudentBusTransit`, `ChildProfile`, `ParentNotificationMessage`).
- Timeline: `lib/Presentation/Features/Parent/Screens/parent_timeline_screen.dart`.
- Maps: `lib/Presentation/Features/Parent/Widgets/{dark_bus_map,google_bus_map_widget,uber_style_bus_map,google_bus_map_markers}.dart`.
- Routing: `lib/Services/road_route_service.dart`.
- ETA: `lib/Presentation/Features/Parent/Models/trip_eta_status.dart`, `lib/Services/eta_notification_bridge.dart`,
  `android/app/src/main/kotlin/com/intelliattend/faculty/EtaNotification.kt`.
- Notifications/FCM: `lib/Services/sync_fcm_handler.dart`, `lib/Services/notification_service.dart`.
- Auth gate: `lib/Presentation/Features/Auth/unified_auth_gate.dart`.
- API client: `lib/Core/Network/api_client.dart`.
