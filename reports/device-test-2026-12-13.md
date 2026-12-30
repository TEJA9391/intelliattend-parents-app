# IntelliAttend Bus-Boarding — Device-Only Test (restarted run)

Date: 2026-12-13
Method: Physical devices only. No simulated telemetry, no DB writes, no fake POSTs.
All boarding / GPS / speed events must originate from the real NFC Bus app on the physical phone.
Physical steps are performed by the user; results are never inferred.

## Devices (as specified)
- Parent app: 513eca4e, package com.intelliattend.parent
- NFC Bus app: 10BGAM0B56003QE
- RFID tag: ABF563F8 -> student-local-1
- Backend: FastAPI at http://192.168.0.106:8000/

## Restart note
Run restarted from the beginning at user request ("do from starting again"). No prior-run
pass/fail is carried forward; every check below starts as "not verified" until fresh
evidence is captured in this run.

## Preflight (fresh, this run)

| # | Check | Result | Evidence |
|---|-------|--------|----------|
| 1 | `adb devices` shows both serials as "device" | NOT VERIFIED — adb client hangs (see Diagnosis) | adb client PID 28428 (`devices -l` against server on tcp:15437) still running >25 s at 2026-12-13 ~18:39 |
| 2a | Backend reachable from host / browser | PASS | OpenCode browser tab http://192.168.0.106:8000/ returned `{"message":"Welcome to IntelliAttend API v2.1 (Optimized)","version":"2.1.0","docs":"/docs"}`; host HTTP 200 before that |
| 2b | Backend reachable from each phone | NOT VERIFIED | Pending working adb (see Diagnosis) |
| 3 | Backup local_dev.db, no rows changed | PASS (file copy only) | `local_dev.db.bak-20261213-183838`, 4059136 bytes (same size as source at copy time), SHA256 BCCC5B54D56A3A98D67FF21A8E6A59F9123FBDEE3564024689749533F86BC529. Source hash could not be read while backend holds it. No DB writes made by this test. |
| 4 | Logcat recording per phone | NOT STARTED | Pending working adb |
| 5 | App versions via dumpsys | NOT VERIFIED | Pending working adb (prior run claimed parent 2.4.0 / bus_companion 1.0.0 — explicitly NOT carried forward) |

Backend process this run: uvicorn started detached from
C:\Dev\IntelliAttend\Intelliattend-server\backend with .venv-win python,
`python -m uvicorn main:app --host 0.0.0.0 --port 8000`, parent PID 25080,
listener PID 9088 on 8000. Logs: reports/server-restart-20261213.log (+ .err.log).

### adb diagnosis (host side, evidence-based)
- `adb` is not on PATH; binary used: %LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe (1.0.41 / 37.0.0-14910828). `adb version` exits instantly.
- Default adb port 5037 (and 5038/UDP, 5041) is held by an unrelated `java.exe` PID 5324, which listens on the whole range 5001-5268 (+8082). Clients against those ports hang. That Java process was NOT killed (unknown user process).
- Workaround in use: foreground server `adb -L tcp:15437 server nodaemon` (PID 27764, listening confirmed). Logs: reports/adb-server-15437.err.log — recorded `513eca4e: connection terminated: read failed` at 18:37:30.
- Even against that server, `adb devices -l` client (PID 28428) hangs >25 s.
- Windows PnP at ~18:39:
  - 513ECA4E present as "Android Composite ADB Interface" (VID_18D1&PID_4EE7) — OK.
  - 10BGAM0B56003QE present only as "USB Composite Device" (VID_2D95&PID_6003) — NO ADB interface entry. Consistent with bus phone USB mode not set to ADB/File-Transfer, USB debugging not authorised, or a charge-only connection.
- Action requested from user (physical): unlock both phones, accept any "Allow USB debugging?" prompt, set USB mode to File Transfer/Android Auto (not Charge only), reseat bus-phone cable. Then reply. Awaiting that reply at time of writing.

## Phase results

| Phase | Check | Result | Evidence |
|-------|-------|--------|----------|
| 1 | Idle state, no demo/fake route | Not verified (awaiting fresh screenshot) | — |
| 2 Killed | IN tap, notification + tap opens active transit | Not verified | — |
| 2 Background | IN tap, notification + card updates | Not verified | — |
| 2 Foreground | IN tap, live tracking without manual refresh | Not verified | — |
| 3 | Stationary pickup: 2 markers, no zigzag <15 m, speed 0-1 km/h halted | Not verified | — |
| 4 | Real road movement >15 m / >25 m / turns; blue road line; puck; both maps speed match | Not verified (live movement observed via backend, no screenshot yet) | Backend log reports/server-restart-20261213.err.log: bus login 18:35:56, tap 18:35:56, then repeated POST /api/v1/transport/device/position (~5 s apart, still posting 19:19:58). User reported at ~18:44 "it marking line while moving". NOT screenshot-verified: Parent phone no longer on USB (PnP 19:19 shows only bus phone composite device), adb screencap hung before that. |
| 5 | Mid-route halt >100 m: halted speedometer, blue line stays | Not verified | — |
| 6 | OUT tap + arrival in all states; re-board IN after >3 s, clean state | Not verified | — |
| 7.1 | Parent Wi-Fi drop ~10 s mid-track, resumes | Not verified | — |
| 7.2 | Bus-phone network drop, resumes, trip state correct | Not verified | — |
| 7.3 | Parent offline during tracking: clean two-point fallback line, no crash | Not verified | — |

## Tap-to-UI latency (FCM modes)
Not measured yet — no physical tap has occurred in this restarted run.

## Crashes / exceptions
- Host adb client hangs described above (not app crashes; logcat not yet recording this run).
- App crashes/exceptions: none recorded yet in this run. Backend startup log (server-restart err log) shows only normal init lines at 18:35:05 so far.

## Code change requested by user (~18:47, "make road line between starting point and moving bus when device is moving")

Existing behaviour already had an OSRM road line (RoadRouteService, commit 61d6343), gated on
distance >=15 m from pickup, in both UberStyleBusMap and GoogleBusMapWidget. Weaknesses fixed:

- `lib/Services/road_route_service.dart`
  - `getRouteOrFallback` gains `tripId` + `isMoving`. When moving, the cached OSRM road
    geometry is trimmed/extended (`_endAtBus`) so the blue line (#1558D6/#4285F4) always runs
    pickup -> moving bus puck: no overshoot past the bus, no stale endpoint at the previous
    fetched target, short final segment when the bus passes the cached target.
  - A new tripId resets the singleton cache (no leftover polyline from the previous trip).
  - OSRM retries are throttled by the 4 s cooldown even when the cache is empty, so offline
    fallback stays a clean 2-point start->bus line instead of refetching on every rebuild.
  - Halted behaviour unchanged: cached road line stays on screen (>15 m), no line <15 m.
- Both map widgets pass `tripId: transit.tripId, isMoving: transit.isVehicleMoving`.
- Tests (`test/parent_transit_test.dart`): +4 — moving beyond cached target ends at bus,
  moving back trims line, new tripId discards cache, OSRM failure throttles retries.
  Evidence: road-line group 7/7 passed; full file 12/12 passed; `flutter analyze` on the
  4 touched files: No issues found.

NOT yet device-verified: the updated Parent build is not installed on 513eca4e (adb/USB
currently wedged/absent, see Preflight diagnosis). Phase 4 remains "Not verified" above.

## Not tested, and why
- Everything from Phase 1 onward: awaiting (a) working adb to both phones and (b) user physical actions per phase. Marked "Not verified", not failed, per instructions.
