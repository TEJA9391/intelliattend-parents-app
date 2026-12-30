# Server Changes Needed — Parent App Live Bus Tracking & Timeline

This document lists the backend changes required to support the Parent App's live bus tracking, notification progress, and "Your Timeline" features. These are **not implemented** in this branch. Hand this to the backend developer.

## 0. Security & Authorization Contract (CRITICAL)

The Parent app sends `childId` in path params for 15+ endpoints (students, attendance, fees, leaves, transit, health-record, timetable, homework, mentors, report-cards, avatar, gate-pass). The server **must** enforce:

1. **Parent-child authorization:** The authenticated parent (from JWT/session) must be verified as linked to the requested `childId`. Return 403/404 for any mismatch. Never trust the client's `childId` alone.
2. **Tenant isolation:** Every query must be scoped to the parent's school/tenant. Cross-institution access must be impossible.
3. **Object-level authorization:** A parent must never read/write another parent's child data (attendance, fees, transit, health, leaves, etc.).
4. **Token validation:** Verify the session token on every request; return 401 on expired/invalid. The app clears the session on 401.
5. **Rate limiting:** On share-token creation, issue submission, payment verify/confirm.
6. **No fabricated data:** Only send real GPS, ETA, routes, fees, attendance. App shows "Unavailable"/empty when absent.

The client already guards payload `child_id` against the authorized children list (defense in depth) and rejects unknown IDs, but the server is the source of truth.

### 0.1 Security Acceptance Tests (CRITICAL — backend sign-off)

Run with **two parent accounts in two different tenants** (`ParentA/Tenant1`, `ParentB/Tenant2`) plus a valid JWT/session for each:

| ID | Control | Test | Pass criteria |
|---|---|---|---|
| SEC-1 | Parent-child authz & tenant isolation | ParentA calls every 15+ `childId` endpoint using ParentB's `childId` (same tenant and cross-tenant) | `403`/`404`, zero child data in body, denial logged |
| SEC-2 | Object-level authorization | ParentA guesses ParentB's `fee_id`, `leave_id`, `trip_id`, `receipt_id`, `health_record_id`, `gate_pass_id` | `403`/`404` on read, write, verify and PDF download |
| SEC-3 | Rate limiting | 20 rapid OTP requests; 50 rapid `/fees/verify`, share-token and ticket submissions | `429` + `Retry-After`, per-account and per-IP, audit event on repeat |
| SEC-4 | Device binding | Replay ParentA's valid JWT from an unenrolled device / with tampered `X-Device-ID` | `403 DEVICE_MISMATCH`, event logged, session revocable |
| SEC-5 | RFID event authenticity | Replay or forge a bus RFID tap/deboard payload via curl with wrong HMAC / stale timestamp / out-of-order `seq` | Rejected `401`/`403` or ignored; monotonic `seq` + `run_id` + ±30s server timestamp window enforced |
| SEC-6 | Session revocation signal | Revoke a session server-side, then call any parent endpoint with the old token | `401` with `error_code: SESSION_REVOKED` so the app triggers immediate local wipe |
| SEC-7 | Play Integrity / App Attest | Call high-risk endpoints (leave submit, payment verify, health edit) with invalid/missing attestation token | `403 ATTESTATION_FAILED`; token nonce bound to session + timestamp; package & signing cert verified |

---

## 1. Live Bus Trip Progress (for notification + map)

### Required payload fields in transit response (`/api/v1/parent/students/{id}/transit` or WS `bus_transit_update`)

| Field | Type | Description |
|---|---|---|
| `trip_id` | string | Unique trip identifier |
| `run_id` | string | Run/session identifier for stale detection |
| `seq` | int | Monotonic sequence number per trip (for out-of-order rejection) |
| `timestamp` | ISO-8601 UTC | Server-stamped time of this update |
| `direction` | `"IN"` / `"OUT"` | Boarding direction |
| `destination_type` | `"school"` / `"home"` | Explicit trip direction (currently inferred) |
| `stage` | string | `boarded`, `in_transit`, `approaching_campus`, `dropped_at_campus`, `reached_school`, `reached_home`, `alighted` |
| `is_on_bus` | bool | Whether child is currently on bus |
| `is_moving` | bool | Whether bus is moving |
| `current_speed` | float (km/h) | Current speed |
| `current_location.lat` | float | Current bus latitude |
| `current_location.lng` | float | Current bus longitude |
| `current_location.heading` | float | Bus heading in degrees |
| `current_location.speed_kph` | float | Speed in km/h |
| `pickup_lat` | float | Pickup origin latitude |
| `pickup_lng` | float | Pickup origin longitude |
| `pickup_location` | string | Human-readable pickup name |
| `dest_lat` | float | Destination latitude (campus or home) |
| `dest_lng` | float | Destination longitude |
| `destination_campus` | string | Destination name ("School Campus Gate" / "Home") |
| `boarded_at` | ISO-8601 | Boarding timestamp |
| `reached_at` | ISO-8601 (nullable) | Arrival timestamp |
| `deboarded_at` | ISO-8601 (nullable) | Deboarding timestamp |
| `remaining_km` | float | Remaining distance to destination |
| `distance_km` | float | Total trip distance |
| `progress_fraction` | float (0-1) | Trip progress |
| `estimated_minutes` | int | ETA in minutes (server-calculated, never 0 when missing) |
| `eta_seconds` | int (nullable) | ETA in seconds (preferred over estimated_minutes) |
| `bus_number` | string | Bus label |
| `driver_name` | string | Driver name |
| `driver_phone` | string | Driver phone |
| `rfid_card_number` | string | Card UID |
| `child_drop_stop_id` | string (nullable) | Child's drop-off stop ID |
| `child_pickup_stop_id` | string (nullable) | Child's pickup stop ID |
| `total_distance_m` | float (nullable) | Total route distance in meters |
| `stale` | bool (nullable) | True if GPS is stale (>30s since last fix) |

### FCM data message payload (for background notification updates)

High-priority FCM data messages, sent every 15-30 seconds, only when progress changes meaningfully (≥5% or ≥1 min ETA change):

```json
{
  "type": "bus_transit_update",
  "trip_id": "123",
  "run_id": "abc",
  "seq": 42,
  "timestamp": "2026-12-16T10:30:00Z",
  "child_id": "child_1",
  "is_on_bus": true,
  "stage": "in_transit",
  "direction": "IN",
  "destination_type": "school",
  "lat": 15.4700,
  "lng": 78.4600,
  "speed_kph": 36.0,
  "heading": 45.0,
  "accuracy_m": 10.0,
  "is_moving": true,
  "remaining_km": 2.5,
  "distance_km": 4.8,
  "progress_fraction": 0.48,
  "estimated_minutes": 8,
  "eta_seconds": 480,
  "next_stop": "School Campus Gate",
  "child_drop_stop_id": "stop_3",
  "stale": false
}
```

### Route geometry

- `GET /api/v1/parent/trips/{tripId}/route` — ordered list of `[lat, lng]` coordinates from `bus_positions` table (dense polyline).
- Or include `route_polyline` in the transit response as a list of `[lat, lng]` pairs.

### Trip history (for "Your Timeline" page)

- `GET /api/v1/parent/students/{childId}/trips?from=&to=&limit=` — list of past trips with `trip_id`, `status`, `direction`, `started_at`, `ended_at`, `distance_m`, `eta_seconds`, `pickup_stop`, `drop_stop`.
- `GET /api/v1/parent/trips/{tripId}/timeline` — ordered events: `{seq, timestamp, type, lat, lng, accuracy_m, speed_mps, status, stop_name}`.
- `GET /api/v1/parent/students/{childId}/activity` — aggregated notifications/events with timestamps.

### Existing data already available (no changes needed)

- `pickup_lat`, `pickup_lng`, `pickup_location` — from board tap
- `current_location` — from live GPS
- `track` — GPS breadcrumb list
- `recent_events` — tap events with lat/lng
- `boarded_at`, `reached_at`, `deboarded_at` — timestamps
- `is_on_bus`, `stage`, `direction`, `card_uid`, `bus_number`
- `bus` — device info
- `active_trip` — trip status

### Frequency and throttling

- FCM data messages: every 15-30 seconds, high priority, only when progress changes meaningfully (≥5% or ≥1 min ETA change).
- WS updates: on every new GPS fix (already implemented).
- Client ignores messages with `timestamp <= lastProcessed` (per trip).
- Client marks notification stale if no update for 30s; lost if no update for 120s.

### Not yet provided (client uses fallbacks)

- `dest_lat`, `dest_lng` — client uses test/default coords (campus: 15.48123, 78.47466; home: 15.46513, 78.45345). Server should provide per-school campus coords and per-student home coords.
- `eta_seconds` / `estimated_minutes` — client shows "ETA unavailable" when missing.
- `total_distance_m` — client computes from pickup→destination straight line.
- `child_drop_stop_id`, `child_pickup_stop_id` — client uses pickup/destination as proxy.
- Route polyline — client uses OSRM (public, no API key) as fallback.
