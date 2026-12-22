<#
.SYNOPSIS
  IntelliAttend Parent App efficiency measurement (physical Android device only).

.DESCRIPTION
  Scenarios (same duration each, default 30 min):
    A  Foreground: trip screen open, live trip active, screen on
    B  Foreground idle: dashboard open, no live trip
    C  Background: app paused, screen off, live trip active for the child
    D  Cold start + tab switching (dashboard, trip, chat, notices)

  Per scenario it captures:
    - battery % before/after, dumpsys batterystats (charged), wakelocks,
      mobile radio active time, network bytes (from batterystats output)
    - PSS memory sampled every 60s (min/avg/max + growth MB/hour)
    - gfxinfo frame stats (total/janky frames, p50/p90/p95/p99)

  Requirements:
    - PHYSICAL Android device via adb (not an emulator)
    - Profile or release build installed (NOT debug):
        flutter build apk --profile   (preferred for DevTools VM service)
        # or: flutter build apk --release
      then: adb install -r build\app\outputs\flutter-apk\app-profile.apk
    - USB charging skews battery data: prefer wireless adb
      (adb pair + adb connect <ip>:<port>) or unplug USB after launch and
      let the script run over Wi-Fi adb.

.EXAMPLE
  powershell -File scripts\perf_measure.ps1 -Scenario A -Minutes 30
  powershell -File scripts\perf_measure.ps1 -Scenario B -Minutes 30 -Baseline
.NOTES
  Raw outputs: perf-report\<timestamp>-<Scenario>\*.txt|csv|json
  With -Baseline, also writes perf-report\baseline.json for before/after diff.
#>
param(
    [ValidateSet("A", "B", "C", "D")]
    [string]$Scenario = "A",
    [int]$Minutes = 30,
    [string]$Package = "com.intelliattend.parent",
    [string]$Serial = "",
    [switch]$Baseline
)

$ErrorActionPreference = "Continue"
if (-not $env:ADB_SERVER_SOCKET) { $env:ADB_SERVER_SOCKET = "tcp:localhost:15437" }
$Adb = "C:\Users\tejrt\AppData\Local\Android\Sdk\platform-tools\adb.exe"
if (-not (Test-Path $Adb)) { $Adb = "adb" }
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$OutDir = Join-Path $RepoRoot "perf-report\$Stamp-$Scenario"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Invoke-Adb([string[]]$CmdArgs) {
    $serialArgs = @()
    if ($Serial) { $serialArgs = @("-s", $Serial) }
    & $Adb @serialArgs @CmdArgs 2>&1
}

Write-Host "=== IntelliAttend Parent efficiency measurement ==="
Write-Host "Scenario : $Scenario"
Write-Host "Duration : $Minutes min"
Write-Host "Package  : $Package"
Write-Host ""

$devicesRaw = Invoke-Adb @("devices")
$devicesRaw | Tee-Object -FilePath (Join-Path $OutDir "adb-devices.txt")
$connected = $devicesRaw | Where-Object { $_ -match "`tdevice" }
if (-not $connected) {
    Write-Host ""
    Write-Host "ERROR: No physical Android device visible to adb (adb devices is empty)."
    Write-Host "Connect the parent phone (USB with USB debugging, or wireless adb pair/connect),"
    Write-Host "then re-run. Debug-build numbers are invalid - install a profile/release APK first."
    exit 2
}
$deviceModel = (Invoke-Adb @("shell", "getprop", "ro.product.model")).Trim()
Write-Host "Device   : $deviceModel"

$scenarioHelp = @{
    A = "Open the app, start/open a LIVE trip, stay on the trip screen with screen ON for the whole run."
    B = "Open the app to the dashboard. No live trip. Leave dashboard open, screen ON, idle."
    C = "Open the app with a LIVE trip active, then press Home and turn the SCREEN OFF for the whole run."
    D = "Repeatedly cold-start the app and switch tabs: dashboard -> trip -> chat -> notices -> dashboard."
}
Write-Host ""
Write-Host "ACTION NEEDED: $($scenarioHelp[$Scenario])"
Write-Host "Timer starts in 10 seconds - put the phone in the scenario state now..."
Start-Sleep -Seconds 10

function Get-BatteryLevel {
    $b = Invoke-Adb @("shell", "dumpsys", "battery")
    $line = $b | Where-Object { $_ -match "level:\s*(\d+)" } | Select-Object -First 1
    if ($line -match "level:\s*(\d+)") { return [int]$Matches[1] }
    return $null
}

$battBefore = Get-BatteryLevel
Invoke-Adb @("shell", "dumpsys", "batterystats", "--reset") | Out-Null
Invoke-Adb @("shell", "dumpsys", "gfxinfo", $Package, "reset") | Out-Null
Write-Host "Battery before: $battBefore%"
Write-Host "Sampling PSS every 60s for $Minutes min (keep the scenario running)..."

$memCsv = Join-Path $OutDir "meminfo.csv"
$memLines = @("timestamp_iso,elapsed_s,total_pss_kb,total_pss_mb")
$samples = @()
$endAt = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $endAt) {
    $mem = Invoke-Adb @("shell", "dumpsys", "meminfo", $Package)
    $pssKb = $null
    foreach ($line in $mem) {
        if ($line -match "TOTAL PSS:\s*(\d+)") { $pssKb = [int]$Matches[1]; break }
        if ($line -match "^\s*TOTAL:\s*(\d+)") { $pssKb = [int]$Matches[1] }
    }
    $elapsed = [int]((Get-Date) - (($endAt).AddMinutes(-$Minutes))).TotalSeconds
    if ($null -ne $pssKb) {
        $mb = [math]::Round($pssKb / 1024, 2)
        $samples += $mb
        $memLines += "$((Get-Date).ToString('o')),$elapsed,$pssKb,$mb"
    }
    Start-Sleep -Seconds 60
}
$memLines | Set-Content -Path $memCsv -Encoding UTF8

$battAfter = Get-BatteryLevel
Invoke-Adb @("shell", "dumpsys", "batterystats", "--charged", $Package) |
    Tee-Object -FilePath (Join-Path $OutDir "batterystats.txt") | Out-Null
Invoke-Adb @("shell", "dumpsys", "battery") |
    Tee-Object -FilePath (Join-Path $OutDir "battery-after.txt") | Out-Null
Invoke-Adb @("shell", "dumpsys", "gfxinfo", $Package) |
    Tee-Object -FilePath (Join-Path $OutDir "gfxinfo.txt") | Out-Null

# --- Parse gfxinfo ---
$gfx = Get-Content (Join-Path $OutDir "gfxinfo.txt") -Raw
function Parse-Labeled([string]$text, [string]$label) {
    if ($text -match "$label`:\s*([\d\.]+)") { return [double]$Matches[1] }
    return $null
}
$totalFrames = Parse-Labeled $gfx "Total frames rendered"
$jankyFrames = Parse-Labeled $gfx "Janky frames"
$p50 = Parse-Labeled $gfx "50th percentile"
$p90 = Parse-Labeled $gfx "90th percentile"
$p95 = Parse-Labeled $gfx "95th percentile"
$p99 = Parse-Labeled $gfx "99th percentile"
$jankyPct = if ($totalFrames -gt 0) { [math]::Round(100.0 * $jankyFrames / $totalFrames, 2) } else { $null }

$pssMin = if ($samples.Count) { ($samples | Measure-Object -Minimum).Minimum } else { $null }
$pssMax = if ($samples.Count) { ($samples | Measure-Object -Maximum).Maximum } else { $null }
$pssAvg = if ($samples.Count) { [math]::Round(($samples | Measure-Object -Average).Average, 2) } else { $null }
$growthPerHour = $null
if ($samples.Count -ge 2 -and $Minutes -gt 0) {
    $growthPerHour = [math]::Round(($samples[-1] - $samples[0]) / ($Minutes / 60.0), 2)
}

$summary = [ordered]@{
    scenario            = $Scenario
    minutes             = $Minutes
    package             = $Package
    device_model        = $deviceModel
    captured_at         = (Get-Date).ToString("o")
    battery_before_pct  = $battBefore
    battery_after_pct   = $battAfter
    battery_drop_pct    = if ($null -ne $battBefore -and $null -ne $battAfter) { $battBefore - $battAfter } else { $null }
    pss_mb_min          = $pssMin
    pss_mb_avg          = $pssAvg
    pss_mb_max          = $pssMax
    pss_growth_mb_per_h = $growthPerHour
    gfx_total_frames    = $totalFrames
    gfx_janky_frames    = $jankyFrames
    gfx_janky_pct       = $jankyPct
    frame_p50_ms        = $p50
    frame_p90_ms        = $p90
    frame_p95_ms        = $p95
    frame_p99_ms        = $p99
    notes               = "Battery mAh share / wakelock / radio / network bytes: see batterystats.txt (parse 'Statistics since', wakelock, mobile radio, Network sections)."
}
$summaryPath = Join-Path $OutDir "summary.json"
$summary | ConvertTo-Json | Set-Content -Path $summaryPath -Encoding UTF8
Write-Host ""
Write-Host "Summary: $summaryPath"
$summary | Format-List

if ($Baseline) {
    # NOTE: variable must not be named $baseline (case-insensitive collision
    # with the -Baseline switch parameter).
    $baselineData = [ordered]@{ created_at = (Get-Date).ToString("o"); device_model = $deviceModel; package = $Package; scenarios = [ordered]@{} }
    $baselineData.scenarios[$Scenario] = $summary
    $baselineData | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $RepoRoot "perf-report\baseline.json") -Encoding UTF8
    Write-Host "Baseline written: perf-report\baseline.json"
}
Write-Host "Raw logs in: $OutDir"
