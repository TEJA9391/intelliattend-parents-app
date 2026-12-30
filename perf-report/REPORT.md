# IntelliAttend Parent App — Efficiency Measurement Report

**Status: Scenario B baseline VALID (2026-12-16, 30 min). Scenario D PARTIAL/INVALID (2026-12-16, ~24 min) - device went offline mid-run: memory samples captured, battery-after + gfxinfo NOT captured. Scenarios A/C still PENDING.**

Debug-mode numbers are invalid for this report, so nothing below is estimated or invented.
The earlier BLOCKED/smoke notes are kept below as history.

## Device check (raw output, 2026-12-15 session)

Command: `adb devices` (after `adb kill-server` + fresh daemon start on
`tcp:localhost:15437`)

```
List of devices attached

```

The parent phone (`513eca4e`) was connected earlier in this session but is no
longer visible to adb. Reconnect it (USB with USB debugging, or wireless adb)
and re-run.

## Smoke run (real, 2026-12-16, Scenario B only, 3 minutes)

Device reconnected (`513eca4e`, 23049PCD8I). Profile APK installed
(SHA-256 `F46298E154A0D05D02BFECC4014534CE97E325F41A16D355ED290516AB23C5A7`,
`adb install -r` Success) and the suite ran for **3 minutes** instead of the
full 30 (smoke run — full-duration runs still required for a valid baseline).
Raw outputs: `perf-report/20261216-105106-B/` (`summary.json`, `meminfo.csv`,
`batterystats.txt`, `gfxinfo.txt`, `battery-after.txt`).

| Metric | Value (raw) | Caveat |
|---|---|---|
| Battery level before → after | 55% → 55% (drop 0%) | Phone was USB-connected (charging skews %); discharge in batterystats = **0 mAh** |
| Learned battery capacity | 3610 mAh (device estimate) | From batterystats header |
| PSS samples (60s apart) | 253.9 → 181.5 → 250.8 MB | avg 228.7 MB, min 181.5, max 253.9 (launch spike + GC variance; 3 samples cannot prove/disprove a leak) |
| PSS growth (script calc) | −61.2 MB/h (first→last) | Meaningless at n=3 — ignore; needs 30-min series |
| Frames rendered (gfxinfo) | 2 total, 1 janky (50.00%) | Idle static screen draws ~no frames; n=2 is not a smoothness signal |
| Frame percentiles | p50/p90/p95/p99 = 150 ms | From 2 frames (1 slow launch frame) — invalid as a smoothness metric |
| GPU p50 | 2 ms | From gfxinfo footer |

**Not a valid baseline:** 3-minute duration, USB charging, screen-state uncontrolled,
and only Scenario B attempted. Use the full manual steps for A/B/C/D at 30–60 min
over wireless adb, then diff against `baseline.json`.

## Baseline run — Scenario B (2026-12-16, VALID 30-min)

Raw outputs: `perf-report/20261216-123100-B/` (`summary.json`, `meminfo.csv` 30 samples,
`batterystats.txt`, `gfxinfo.txt`, `battery-after.txt`); `baseline.json` written.
Setup: profile APK rebuilt from current source + `install -r` (v2.4.0), Wi-Fi adb
(`192.168.0.101:38187`), USB unplugged/discharging, dashboard open (screenshot-verified),
screen timeout temporarily 60 min (restored to 60 s after the run).

| Metric | Scenario B result | Reading |
|---|---|---|
| Battery level | 63% → 58% (**−5% / 30 min**, device-wide) | Coarse % steps; batterystats computed drain 199 mAh, actual 181–217 mAh (3610 mAh learned capacity) |
| Estimated power use | screen 105 mAh, cpu 44.8, mobile_radio 7.59 (2m15s), wifi 0.709, idle 3.68 | Screen-on dominates (~half of all drain) — expected for any foreground app |
| App UID u0a1246 (=appId 11246 ✓) | **107 mAh total = screen 105 + cpu 1.46 (23.7 s; fg 11.7 s) + wifi 0.019** | App-attributable ex-screen ≈ **1.48 mAh / 30 min** (~3 mAh/h ≈ 0.08%/h) — idle cost is tiny |
| App proc CPU | 15.3 s usr + 4.9 s krn over 30 min | Confirms near-idle CPU |
| PSS memory | min 254.13 / avg 261.19 / max 266.34 MB, first 263.98 → last 258.55 | **Flat** (12.2 MB range, no growth trend) — PASS for idle dashboard |
| Frames (gfxinfo) | 0 total, 0 janky; percentiles in summary.json (4950 ms) are parser artefacts with 0 frames | **Smoothness NOT measured** — static idle screen draws ~no frames; use D/A + trace test |
| Wakelock / network bytes (app) | not isolated (`--charged` dump is device-level; global mobile_radio 2m15s, wifi 5m45s) | Needs `--uid` batterystats parse or VM-service/netstat capture in a later run |


## Scenario D (cold start + tab switching, 2026-12-16, PARTIAL / INVALID)

Raw outputs: `perf-report/20261216-130837-D/` (`summary.json`, `meminfo.csv` 25 samples,
`batterystats.txt`/`battery-after.txt`/`gfxinfo.txt` = adb "device not found" error - capture failed at end).
Setup: same profile APK + Wi-Fi adb as Scenario B, screen on (timeout set to 3600000 ms for run), discharging.
Driver: `scripts/perf_scenarioD_taps.ps1` (automated, screenshot-verified coords on 1080x2400):
Home->Academics->Chat->Notices->Profile->Home with scrolls, cold restart every 3rd cycle.

**What actually happened:** 28 full interaction cycles completed (9 cold starts) over ~24 min.
At ~13:32:53 (cycle 28, after the 13:32:55 PSS sample) the wireless adb device (`192.168.0.101:38187`)
dropped offline (`device offline` / `device not found`). The tap loop kept logging errors until cycle 35;
the measurement script finished its 30-min timer at 13:38:57 but could not capture end battery or gfxinfo.
Screen-timeout restore to 60 s was NOT executed (device offline) - restore on reconnect.

| Metric | Scenario D result | Reading |
|---|---|---|
| Battery level | **NOT CAPTURED** (device offline before end) | Invalid for battery. Re-run required. |
| App battery share / mAh | **NOT CAPTURED** | Invalid. Re-run required. |
| PSS memory (25 samples, ~24 min, active nav + cold starts) | min 236.93 / avg 253.68 / max 263.36 MB; first 256.63 -> last 246.18 MB; script growth calc -20.9 MB/h | **Flat / no leak signal** (range 26.4 MB, ends lower). Consistent with Scenario B. Meaningful as a memory signal, but run was truncated (24 min, not 30) and device disconnected. |
| Frames / janky% / p50/p90/p95/p99 | **NOT CAPTURED** (gfxinfo dump failed - device offline) | **Smoothness NOT measured.** This was the main purpose of D - re-run required. |
| Interaction coverage | 28 cycles, 9 cold starts, all 5 tabs + scrolls; server offline so screens showed cached/mock data | Measures UI render/scroll/cold-start cost under offline/mock data (not live-network). |

**Verdict:** PARTIAL/INVALID. Memory looks flat under active use (good signal), but D does NOT satisfy the smoothness or battery acceptance gates. Must be re-run with a stable wireless adb connection.
## Results table (Scenario × Metric) — B measured; A/C/D NOT MEASURED (full suite)

| Metric | A Foreground live trip | B Foreground idle | C Background screen-off | D Cold start + tabs |
|---|---|---|---|---|
| Battery % dropped (30 min) | not measured | **5% (63→58, device-wide)** | not measured | not measured |
| App battery share (mAh / % capacity) | not measured | **107 mAh incl. screen (105); ex-screen ≈1.48 mAh** | not measured | not measured |
| Wakelock time | not measured | not isolated (device-level dump) | not measured | not measured |
| Mobile radio active time | not measured | global 2m15s; app wifi 351 ms | not measured | not measured |
| Network bytes TX/RX | not measured | not parsed | not measured | not measured |
| PSS MB min / avg / max | not measured | **254.13 / 261.19 / 266.34** | not measured | not measured |
| PSS growth MB/10min | not measured | **−5.43 MB/30min (flat)** | not measured | not measured |
| Total frames | not measured | 0 (idle static) | not measured | not measured |
| Janky frames % | not measured | n/a (0 frames) | not measured | not measured |
| p50 / p90 / p95 / p99 frame ms | not measured | n/a (0 frames) | not measured | not measured |
| WS msgs/min, avg size | not measured | not measured | not measured | not measured |
| HTTP req/min | not measured | not measured | not measured | not measured |
| Reconnects | not measured | not measured | not measured | not measured |

## Scorecard (percentages) — Scenario B only (A/C/D pending)

- Battery: app UID 107 mAh incl. screen (≈54% of computed drain 199 mAh, mostly screen 105); ex-screen ≈1.48 mAh ≈0.08%/h | device %/hour (screen-on idle) = 10%/h
- Memory: peak PSS 266.34 MB | growth −10.86 MB/h script calc (≈flat; range-bound, not a leak signal)
- Smoothness: not measurable in B (0 frames idle) — needs D + trace test

## Pass/fail vs targets — NOT MEASURED

| Target | Limit | Result |
|---|---|---|
| Janky frames | < 5% | not measured (B idle = 0 frames; needs D/A) |
| p90 frame time | < 8 ms | not measured (B idle = 0 frames; needs D/A) |
| Background drain (C) | near 0 | not measured |
| Memory flat | no steady growth | **PASS (B idle: 254–266 MB flat over 30 min)** |
| App battery share (A) | < 3%/hour | not measured (B ex-screen ≈0.08%/h idle — promising sign only) |

## Top-5 causes of failed metrics

None yet attributable: Scenario B (idle) passed memory-flat and showed tiny ex-screen
app drain; no metric failed in B. Smoothness/background/live-trip causes require the
A/C/D runs below — do not guess file/line from code reading alone.

## What could NOT be measured (and why)

1. **Scenarios A/C/D** — not yet run (A/C need an active live trip; D needs interaction).
2. **Smoothness in B** — idle static dashboard rendered 0 frames in gfxinfo window.
3. **App wakelock / network bytes** — `--charged` dump is device-level; needs `--uid` parse.
4. **Dart heap (VM service)** — requires `flutter run --profile` attached to a device.
5. **Integration-test trace** — test file provided (`integration_test/perf_trace_test.dart`)
   but not executed yet.

## Manual steps (run this on a physical device)

```powershell
# 0) Install a PROFILE build (debug numbers are invalid). Wireless adb preferred
#    so USB charging does not skew battery data:
adb pair <phone-ip>:<pair-port>     # from phone Wireless debugging
adb connect <phone-ip>:<connect-port>
adb devices                          # confirm the phone is listed

cd C:\Dev\IntelliAttend\Intelliattend-parant
flutter build apk --profile
adb install -r build\app\outputs\flutter-apk\app-profile.apk

# 1) Baseline run (same duration each scenario; 30 min default, 60 preferred)
powershell -File scripts\perf_measure.ps1 -Scenario A -Minutes 30 -Baseline
#    -> during the run: keep trip screen open, live trip active, screen ON
powershell -File scripts\perf_measure.ps1 -Scenario B -Minutes 30
#    -> dashboard open, no live trip, screen ON, idle
powershell -File scripts\perf_measure.ps1 -Scenario C -Minutes 30
#    -> live trip active, press Home, turn SCREEN OFF for the whole run
powershell -File scripts\perf_measure.ps1 -Scenario D -Minutes 30
#    -> repeatedly cold-start + switch tabs (dashboard/trip/chat/notices)

# 2) Smoothness trace (Dart side, complements gfxinfo):
flutter test integration_test/perf_trace_test.dart -d <device-id> --profile

# 3) After fixes, re-run the same suite (no -Baseline) and diff:
#    new perf-report\<timestamp>-<Scenario>\summary.json vs baseline.json
```

Per-scenario raw logs land in `perf-report/<timestamp>-<Scenario>/`
(`batterystats.txt`, `battery-after.txt`, `gfxinfo.txt`, `meminfo.csv`, `summary.json`).
`perf-report/baseline.json` is the frozen before-fix reference for the after-run diff.

## Files added for this measurement (no app code changed)

- `scripts/perf_measure.ps1` — batterystats/gfxinfo/meminfo capture + summary JSON
- `integration_test/perf_trace_test.dart` — traceAction launch/tab-switch/scroll trace
- `pubspec.yaml` — `integration_test` dev dependency (SDK) only
- `perf-report/REPORT.md` (this file) + `perf-report/baseline.json` (template)
