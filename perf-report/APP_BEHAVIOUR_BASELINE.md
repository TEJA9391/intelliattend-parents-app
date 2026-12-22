# Application Behaviour + Performance Baseline — MEMORY RECORD

**Purpose:** remember exactly how the IntelliAttend Parent App behaved and performed
*before* optimisation changes, so later changes can be compared against this baseline.
Update this file after every change round (add a Change-log row + new measured results).
Never overwrite raw capture folders (`perf-report/<timestamp>-<Scenario>/`).

Created: 2026-12-16 (during Scenario B/D baseline runs). Numbers live in `REPORT.md`;
this file is the durable summary + behaviour observations.

## 1. Build / repo identity at baseline time

| Item | Value |
|---|---|
| App | IntelliAttend Parent App, package `com.intelliattend.parent`, versionName 2.4.0 |
| Build measured | **Profile** APK built 2026-12-16 from current working tree, SHA-256 `7DA243A89EA06583C98EA6D4256AF71DB524D66EDD067118EB8FACFC7D24B28C`, installed `install -r` on test phone only |
| Repo HEAD | `46752b12eb19f965cf689539b296993af76962c7` feat(parent): Apple-style pinned parallax header with condensed title |
| Working tree | 35 porcelain status entries at baseline (many pre-existing uncommitted UI/server-compat changes — baseline = working tree as-is, not clean HEAD) |
| Test device | `23049PCD8I` (serial `513eca4e`, product `marblein`, 1080×2400 @440dpi), wireless adb `192.168.0.101:38187` (port may change per session; re-pair if needed) |
| Account on test phone | Dev test guardian/child session cached on device (no real student data used for perf) |

## 2. Behaviour observed on 2026-12-16 (screenshot-verified)

- App opens to **Home dashboard** from cached session (UnifiedAuthGate passes with cached profile; no login prompt).
- Bottom navigation = 5 tabs with animated expanding pill: **Home, Academics, Chat, Notices, Profile**.
  Verified tap coordinates (1080×2400, y=2220, ordered cycle): Home 146 · Academics 425 · Chat 641 · Notices 800 · Profile 1015.
  Note: pill animation shifts icon positions depending on selected tab — always tap in order.
- Home: child card (taps flip/show Emergency & Safety ID back), quick actions (Apply Leave, Timetable, Report Card, Homeworks), Cumulative Attendance gauge + guidance card, bus chip showing **Offline** (dev server/tunnel unreachable during perf session).
- **Server-offline/mock behaviour confirmed live (known gap G3):** Academics shows fallback report-card values (Grade A1, 92.5%, rank, Next Exam) and default fee rows (₹35,000/₹8,500, REC-… numbers, DUE 15 DEC); Chat shows mock faculty conversation list; Notices shows 4 mock circulars; ID-card back shows hardcoded fallback values (blood group, bus #, emergency number, “No Allergies”). Empty server data ⇒ mock/cached data visible instead of empty states.
- Profile: guardian/health/preferences/security sections render from cached session.

## 3. Performance baseline summary (details in REPORT.md)

- **Scenario B (idle dashboard, 30 min, VALID):** battery 63%→58% device-wide (computed drain 199 mAh);
  app UID ex-screen ≈1.48 mAh/30 min (~0.08%/h) — screen 105 mAh dominates; CPU fg 11.7 s/30 min.
  **Memory PASS flat:** PSS 254.13 / avg 261.19 / max 266.34 MB (30 samples, no growth).
  Smoothness n/a (0 frames idle). Raw: `20261216-123100-B/`, frozen in `baseline.json`.
- **Scenario D (cold start + tabs, automated, 2026-12-16, PARTIAL/INVALID):** device went offline at ~13:32:53 (~24 min in, 28 cycles/9 cold starts done). PSS captured (25 samples, ~24 min): min 236.93 / avg 253.68 / max 263.36 MB, last 246.18 MB ? **flat, no leak signal** under active nav+cold starts (consistent with B). Battery-after and gfxinfo NOT captured (adb device not found at end) ? **smoothness/janky%/p90 and battery drop NOT measured**. Re-run required. Raw: `20261216-130837-D/`.
- **Scenarios A/C (live trip):** not measured — need bus-phone tap + reachable dev server (tunnel).
- Targets (Apple-grade): janky <5% (stretch <1%), p90 <8 ms, p99 <16 ms, live-trip app battery <3%/h, background drain ≈0, memory flat.

## 4. Snapshot of known gaps (full list: ../school-onboarding/GAPS_AND_QUESTIONS.md)

G2 no bulk importer / no parent-link provisioning path · G3 mock fallbacks in app ·
G4 no routes/stops/driver server fields · G1 hardcoded branding · G7 homework no create path ·
G8 exam publish not enforced · G10 fees payment unverified · G12 dual health stores ·
G14 English-only UI · G18 Admin Panel cannot onboard a school alone.

## 5. Change log (append rows; one row per optimisation round)

| Date | Change | Files | Expected effect | Measured result | Behaviour difference vs baseline |
|---|---|---|---|---|---|
| 2026-12-16 | Baseline only: profile rebuild + install, Wi-Fi adb pairing, Scenario B measured. **No app code changed.** | perf tooling only | — | B: memory flat PASS; ex-screen idle drain ~0.08%/h; smoothness n/a | None (measurement only) |
| 2026-12-16 | Added `scripts/perf_scenarioD_taps.ps1` (test tooling, taps only) | scripts/ | Automated D interaction | D running at time of writing | None (no app code) |
| 2026-12-16 | Scenario D run (automated taps + cold starts) | perf-report/20261216-130837-D/ | Smoothness+battery+memory under nav stress | **PARTIAL/INVALID**: device offline ~13:32:53. Memory 25 samples (24 min) min 236.93/avg 253.68/max 263.36 MB, last 246.18 MB = flat/no leak. Battery-after + gfxinfo NOT captured (device not found). 28 cycles/9 cold starts completed before disconnect. | No app code changed; screen-timeout restore pending (device offline) |

## 6. Rules for later changes (agreed with owner)

1. Measure **before** changing (baseline above), change perf-only areas, re-measure same scenarios, diff vs `baseline.json`.
2. Show proposed file list first; expected behaviour must stay identical unless explicitly approved.
3. No commit / push / deploy / server-DB changes without explicit owner approval.
4. After each round: append §5 row, update REPORT.md results, restore phone settings (screen timeout 60 s).
5. If behaviour changes unexpectedly (mock data, navigation, timings), record it here before continuing.
