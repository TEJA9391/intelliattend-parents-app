# Device-Only End-to-End Test Report (`2026-12-13`)

> [!IMPORTANT]
> **Security Note:** The Cloudflare tunnel (`https://directories-buffalo-cocktail-wood.trycloudflare.com`) is public. Close the tunnel and stop the local FastAPI server after reviewing this report.

---

## 1. Build Identity & Test Environment
- **Git Commit (`HEAD`):** `61d6343` (dirty working tree; uncommitted UI updates in `lib/`, `test/`, `reports/`, and `.env` updated with operator authorization before re-running gates)
- **Built & Installed Parent APK (`513eca4e`, `com.intelliattend.parent` `v2.4.0`):**
  - SHA-256: `415483E342DA38B1DA396B5BEFA554EEDE07E1B400F8DCD11CD466DD7AE4CD27` (built == installed match verified)
- **Installed Bus Companion APK (`10BGAM0B56003QE`, `com.intelliattend.bus_companion` `v1.0.0`):**
  - SHA-256: `363696E325AD27A3E929881567E8AEED9A61452AA87CD76B8CC7D994BAE8D10F`
- **Public Tunnel URL:** `https://directories-buffalo-cocktail-wood.trycloudflare.com` (WS: `wss://directories-buffalo-cocktail-wood.trycloudflare.com`)
- **Devices:**
  - Parent phone: `513eca4e` — `23049PCD8I`, Android `15`
  - Bus phone: `10BGAM0B56003QE` — `I2508`, Android `16`
- **RFID Binding:** `ABF563F8` -> `student-local-1`

---

## 2. Gate Results (`G0`–`G7`)
| Gate | Final Status | Evidence |
| :--- | :--- | :--- |
| **G0 Devices** | **PASS** | `adb devices -l` (`ADB_SERVER_SOCKET=tcp:localhost:15437`): both `513eca4e` (`23049PCD8I`, Android 15) and `10BGAM0B56003QE` (`I2508`, Android 16) listed as `device`. |
| **G1 Build Identity** | **PASS** | `HEAD` `61d6343`; Parent built APK SHA-256 == installed APK SHA-256 (`415483E3...CD27`). |
| **G2 Tunnel & Backend** | **PASS** | `curl` returned HTTP `200` from host (`127.0.0.1:8000` & tunnel) and from both `513eca4e` (`200`) and `10BGAM0B56003QE` (`200`). |
| **G3 Config Consistency** | **PASS** *(after operator-authorized `.env` fix & rebuild)* | Parent `.env` `API_BASE_URL`, Bus `bus_config.json` `serverBaseUrl`, and Backend `.env` `WS_BASE_URL` all set to `directories-buffalo-cocktail-wood.trycloudflare.com`. |
| **G4 Permissions & Power** | **PARTIAL PASS** | Parent `POST_NOTIFICATIONS`: `granted=true`. Bus `location_mode`: `3`. Bus `deviceidle whitelist`: `user,com.intelliattend.bus_companion,10404`. Bus `ACCESS_FINE_LOCATION` & `ACCESS_COARSE_LOCATION`: `granted=true` (`ACCESS_BACKGROUND_LOCATION` not declared in Bus manifest). |
| **G5 Clean Slate & Logcat** | **PASS** | Pre-run `bus_boardings` count = `1` (latest `OUT`, `15:45:51 UTC`). Logcats cleared and streamed to `reports/logcat-513eca4e.txt` and `reports/logcat-10BGAM0B56003QE.txt`. |
| **G6 Clock Skew** | **PASS** | Parent skew: `+704.5 ms` (`< 1000 ms`); Bus skew: `+449 ms` (`< 1000 ms`). |
| **G7 Server Log Tail** | **PASS** | Tailed `reports/backend.log` to `reports/server-20261213.log`. |

---

## 3. Pass / Fail Summary (Phases A–I & Background Checks)
| Check | Status | Evidence |
| :--- | :--- | :--- |
| **Phase A: Idle State** | **PASS** | `reports/A-idle.png` shows `Enrolled Student` and `Offline •` with no demo route; no active transit in `reports/server-20261213.log`. |
| **Phase B1: Killed App `IN` Tap** | **FAIL (Routing)** / **PASS (FCM + DB)** | Notification arrived and launched `FLUTTER_NOTIFICATION_CLICK` (`23:08:39.597` in `logcat-513eca4e.txt`), single `IN` row (`17:38:24 UTC`). However, `reports/B1-killed-map.png` shows Home `ZomatoBusTrackingCard` mini-map instead of `FullscreenOnlyMapView` (also hit pre-relogin `401 Unauthorized` at `23:09:09`). |
| **Phase B2: Background `IN` Tap** | **PASS** | Single `IN` row (`23:13:26.380 IST`), `MESSAGING_EVENT` at `23:13:27.242`, `NotificationShade` at `23:13:27.352`, active card in `reports/B2-background-tap.png`. |
| **Phase B3: Foreground `IN` Tap** | **PASS** | Single `IN` row (`23:15:56.312 IST`), `MESSAGING_EVENT` at `23:15:57.211`, UI switched to live tracking (`reports/B3-foreground-live.png`). |
| **Phase C: Location Cadence (3 min)** | **PASS (Server)** / **NOT VERIFIED (WS Lag)** | `43` server position POSTs (`23:16:12`–`23:19:30`), median `5.001 s`, p95 `5.219 s`, max gap `5.316 s`. `0` Parent WS frame receive lines in logcat (`32` HTTP `/transit` polls instead). |
| **Phase D: Stationary Jitter** | **PARTIAL FAIL** | `reports/D-stationary.png`: 2 markers, no polyline, `Halted • 0 km/h`, `0` OSRM calls (**PASS**). `bus_positions` max spread = `90.66 m` (`> 15 m` **FAIL**). |
| **Phase E: Real Movement & OSRM** | **FAIL (Stopped)** | `10BGAM0B56003QE` stopped sending `/api/v1/transport/device/position` at `23:20:13.756 IST` (`id=2303`), leaving Parent UI frozen (`reports/E-movement-defect.png`, `0.6 km/h HALTED`, straight diagonal line across buildings). |
| **Phase F: Mid-Route Halt** | **NOT VERIFIED** | Run ended after Phase E movement stall. |
| **Phase G1–G2: Tap Rules & Text** | **NOT VERIFIED** | Single/double-tap transition and UI dump not executed before stop. |
| **Phase G3: Fullscreen Card Removed** | **PASS** | `reports/E-movement-defect.png` confirms bottom `School Campus / Tap Pass on Bus to Deboard` card is removed and right-side controls sit cleanly at bottom-right. |
| **Phase G4: Trip History Pill** | **PARTIAL (UI Only)** | `Trip History` pill visible at bottom-left in `reports/E-movement-defect.png`; opening and comparing sheet values against server rows **NOT VERIFIED**. |
| **Phase H1–H5: Arrival, Auto-Exit, Reached Badge** | **FAIL (Badge)** / **NOT VERIFIED (5s)** | In `reports/B3-foreground.png` (taken within 1 min of `OUT` at `23:14:34`), card returned to Enrolled Student (`PASS` on return) but showed `Offline •` instead of `Reached • <time>` (**FAIL**). Exact `5 s ± 1 s` auto-exit stopwatch, `120 s` expiry, and re-board polyline check **NOT VERIFIED**. |
| **Phase I1–I3: Network Resilience** | **NOT VERIFIED** | Run ended before resilience phase. |
| **Phase I4: Bus App Stopped** | **FAIL (Defect Observed)** | `BusCompanion` stopped posting GPS positions at `23:20:13.756 IST` (`id=2303`, `15.4651602, 78.4534577`, `0.0 km/h`) and did not auto-resume. |
| **Background-State Checks** | **NOT VERIFIED** | `10BGAM0B56003QE` was unplugged at `23:22:31 IST`; `dumpsys activity services` / `dumpsys location` during movement and 60 s screen-off test not completed. |

---

## 4. Location Cadence (`23:16:12`–`23:19:30 IST`, `reports/analyze_cadence.py`)
- **Message count:** `43` (`42` intervals)
- **Min interval:** `0.014 s`
- **Median interval:** `5.001 s` *(within `4.0`–`6.0 s`)*
- **95th percentile (p95):** `5.219 s` *(within `<= 8 s`)*
- **Max interval / Max gap:** `5.316 s` *(within `<= 15 s`)*
- **Parent WS receive lag:** **NOT VERIFIED** (`0` WebSocket receive frame log lines in `reports/logcat-513eca4e.txt`; Parent used `32` HTTP `/transit` polls during the window).

---

## 5. OSRM & Stationary Spread
- **Stationary OSRM requests (`23:16:12`–`23:19:30`):** `0`
- **Stationary `bus_positions` spread:** `43` rows starting `(15.4651855, 78.4535108)` at `17:46:15 UTC`; max haversine distance from first point = **`90.66 m`** (`FAIL` vs `<= 15 m`).
- **Movement OSRM refetch rule (`>= 25 m` and `>= 4 s`):** **NOT VERIFIED** (movement telemetry halted at `23:20:13`).

---

## 6. Velocity Cross-Check
- **Segments checked:** `0` (**NOT VERIFIED** — no moving GPS updates received after `23:20:13`).

---

## 7. Tap-to-UI Latency (Measured Bounds)
- **B1 (Killed):** `bus_boardings` `IN` at `23:08:24.232 IST` -> `FLUTTER_NOTIFICATION_CLICK` at `23:08:39.597` (`15.37 s` including manual notification tap).
- **B2 (Background):** `bus_boardings` `IN` at `23:13:26.380 IST` -> `MESSAGING_EVENT` at `23:13:27.242` (`~0.86 s` raw / `~0.16 s` skew-adjusted) -> `NotificationShade` at `23:13:27.352` (`~0.97 s` raw / `~0.27 s` skew-adjusted).
- **B3 (Foreground):** `bus_boardings` `IN` at `23:15:56.312 IST` -> `MESSAGING_EVENT` at `23:15:57.211` (`~0.90 s` raw / `~0.20 s` skew-adjusted) -> `NotificationShade` at `23:15:57.503` (`~1.19 s` raw / `~0.49 s` skew-adjusted).

---

## 8. Reached Badge & Auto-Exit Timings
- Observed in `reports/B3-foreground.png` (`11:15`, within 1 min after `OUT` tap at `23:14:34`): Enrolled Student card was visible, but top-right badge displayed **`Offline •`** instead of **`Reached • 11:14 PM`**.
- Exact `5 s ± 1 s` auto-exit stopwatch and `120 s ± 5 s` badge expiry: **NOT VERIFIED**.

---

## 9. Crashes & Exceptions
- **Parent logcat (`reports/logcat-513eca4e.txt`):** `0` `FATAL EXCEPTION` / app crashes. Pre-relogin `401` (`DioException [bad response] ... 401`) occurred until re-login at `23:11:42`.
- **Bus logcat (`reports/logcat-10BGAM0B56003QE.txt`):** `0` `FATAL EXCEPTION` / app crashes prior to USB disconnect at `23:22:31`.
- **Server log (`reports/server-20261213.log`):**
  - Pre-relogin `Token verification failed: Firebase ID token has no "kid" claim` (`23:05:59`–`23:09:09`).
  - Periodic background errors: `app.core.observability.metrics` (`'Process' object has no attribute 'num_fds'`, e.g. `23:04:02`) and `app.services.notification.period_alert_service` (`[FacultyPeriodAlert]`, e.g. `23:04:12`).

---

## 10. Logging Gaps
- **Bus phone (`10BGAM0B56003QE`) logcat:** Stopped at **`23:22:31 IST`** (`17:52:31 UTC`) when unplugged from USB for movement; server log (`reports/server-20261213.log`) and `local_dev.db` were used from `23:22:31` through end of run (`23:28:17`).

---

## 11. Findings (Defects)
1. **High — Bus Companion stops posting GPS when backgrounded / screen off**
   - **Evidence:** Last `bus_positions` row `id=2303` at `23:20:13.756 IST`; `0` position POSTs between `23:20:14` and `23:26:33`; Gate G4 showed `ACCESS_BACKGROUND_LOCATION` not declared in `com.intelliattend.bus_companion`.
   - **Repro:** Board `IN`, background `BusCompanion` or turn off screen, walk/drive outdoors — server receives no GPS updates.
2. **Medium — Killed-state notification tap opened Home mini-map instead of `FullscreenOnlyMapView`**
   - **Evidence:** `reports/B1-killed-map.png` after `FLUTTER_NOTIFICATION_CLICK` (`23:08:39.597`), compounded by expired session token `401` on `/transit` prior to re-login (`23:11:42`).
   - **Repro:** Swipe Parent app from Recents, tap `IN` card, tap notification.
3. **Medium — `Reached • <time>` badge missing after `OUT` tap**
   - **Evidence:** `reports/B3-foreground.png` taken < 1 min after `OUT` at `23:14:34` shows `Offline •` instead of `Reached • 11:14 PM`.
   - **Repro:** Tap `OUT` on `10BGAM0B56003QE` and inspect the Enrolled Student card on `513eca4e`.
4. **Medium — Stationary GPS spread exceeded 15 m (`90.66 m`)**
   - **Evidence:** `reports/analyze_cadence.py` over `43` `bus_positions` rows (`17:46:15`–`17:49:30 UTC`).
   - **Repro:** Keep `10BGAM0B56003QE` stationary indoors at pickup for 3 minutes.
5. **Low — Diagonal fallback/straight line across buildings in `reports/E-movement-defect.png`**
   - **Evidence:** `reports/E-movement-defect.png` shows straight blue segment from pickup dot to drifted puck (`0.6 km/h HALTED`).

---

## 12. Not Verified Items
- Phase E movement, road-following OSRM refetch rule (`>= 25 m` / `>= 4 s`), turn rendering, velocity cross-check, synchronized mini-map vs fullscreen map speed (`BusCompanion` stopped posting at `23:20:13`).
- Phase F mid-route halt (`> 100 m`, `>= 30 s`).
- Phase G1–G2 single/double-tap transitions & UI text dump; G4 Trip History data comparison.
- Phase H1–H5 exact `5 s` auto-exit stopwatch, `120 s` Reached badge expiry, and re-board polyline clearing.
- Phase I1–I3 airplane mode & OSRM offline fallback.
- Background-state checks (`dumpsys activity services`, `dumpsys location`, 60 s screen-off test) after unplugging at `23:22:31`.
- Parent WebSocket receive lag (no WS frame receive timestamps logged in `logcat-513eca4e.txt`).

---

## 13. Cleanup Checklist
- [x] Stopped Parent logcat (`logcat-513eca4e.txt`)
- [x] Bus logcat (`logcat-10BGAM0B56003QE.txt`) already exited on unplug (`23:22:31 IST`)
- [x] Stopped backend log tail (`server-20261213.log`)
- [x] Left `local_dev.db` untouched (no rows deleted/modified)
- [ ] **Operator action:** Close the public Cloudflare tunnel (`https://directories-buffalo-cocktail-wood.trycloudflare.com`)
- [ ] **Operator action:** Stop the local FastAPI `uvicorn` server on `127.0.0.1:8000`
