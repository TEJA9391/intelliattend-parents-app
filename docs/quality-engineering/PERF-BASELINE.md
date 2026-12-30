# Performance Baseline — IntelliAttend Parent App

**Date:** 2026-12-18  
**Device:** `513eca4e` (Android, wireless ADB)  
**Build:** Debug APK (installed)  
**Branch:** perf-pass-1

## Cold start
- `adb shell am start -W -n com.intelliattend.parent/com.intelliattend.faculty.MainActivity`
- **TotalTime: 2683 ms** (WaitTime: 2687 ms)
- LaunchState: COLD
- Target: under 2000 ms → **MISSED by 683 ms**

## Frame stats (gfxinfo)
- `dumpsys gfxinfo com.intelliattend.parent` → **Total frames rendered: 0** (app idle/static; swipes did not register as view scrolls). gfxinfo not capturing Flutter frames on this device/build. **Cannot measure frame jank % from gfxinfo.** Recommend DevTools frame chart or `flutter run --profile`.

## Memory (dumpsys meminfo, after cold start + dashboard)
- TOTAL PSS: 601,625 KB (~587 MB)
- TOTAL RSS: 832,996 KB (~813 MB)
- Java Heap: 20,704 KB (alloc 30,772 KB)
- Native Heap: 67,660 KB (alloc 81,516 KB)
- Graphics: 65,000 KB
- Private Other: 268,660 KB (large — image caches / Flutter engine)
- Note: measured after cold start only (not 2 min on live map). Live-map 2-min memory not captured.

## Release APK size
- Multi-ABI release APK: 89.5 MB
- Single ABI (arm64-v8a) via --analyze-size: ~33.85 MB (native 27.69 + dex 3.35 + res 1.44 + assets 1.37)
- Top contributors: native code (lib/) 35.72 MB, classes.dex 3.35 MB, res 1.44 MB, assets 1.37 MB (mlkit_barcode_models 0.84 MB, flutter_assets 0.53 MB)
- No assets over 300 KB in `assets/`.

## Measurement limitations
- gfxinfo reports 0 frames (Flutter rendering not captured by standard dumpsys on this device/build). Frame jank % cannot be measured without DevTools.
- Live-map 2-min memory not captured (app on dashboard).
- No before/after comparison possible for map/chat/attendance until DevTools profiling is run.

## Targets (report honestly if missed)
- Cold start < 2s: **MISSED** (2683 ms).
- Frame jank < 2%: **NOT MEASURED** (gfxinfo 0 frames).
- Memory growth on live map 5 min: **NOT MEASURED**.
- No background work except push: **NOT VERIFIED**.