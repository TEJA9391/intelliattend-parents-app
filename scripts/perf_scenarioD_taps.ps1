<#
.SYNOPSIS
  Automated tab-switch + cold-start driver for perf Scenario D (30 min).
  Companion to scripts\perf_measure.ps1 -Scenario D. Taps the Parent App
  bottom navigation in a fixed order (coordinates verified on the
  23049PCD8I / 1080x2400 test phone, ordered-cycle transitions):
    Home(146,2220) -> Academics(425,2220) -> Chat(641,2220)
    -> Notices(800,2220) -> Profile(1015,2220) -> Home ...
  Cold-restarts the app every 3rd cycle and scrolls each tab.
.EXAMPLE
  powershell -File scripts\perf_scenarioD_taps.ps1 -Serial 192.168.0.101:38187 -Minutes 30
#>
param(
    [string]$Serial = "192.168.0.101:38187",
    [int]$Minutes = 30,
    [string]$Package = "com.intelliattend.parent"
)

$ErrorActionPreference = "Continue"
if (-not $env:ADB_SERVER_SOCKET) { $env:ADB_SERVER_SOCKET = "tcp:localhost:15437" }
$Adb = "C:\Users\tejrt\AppData\Local\Android\Sdk\platform-tools\adb.exe"
if (-not (Test-Path $Adb)) { $Adb = "adb" }

function AdbTap([int]$x, [int]$y, [string]$label) {
    & $Adb -s $Serial shell input tap $x $y | Out-Null
    Write-Host "$(Get-Date -Format o) tap $label ($x,$y)"
}
function AdbSwipeUp {
    & $Adb -s $Serial shell input swipe 540 1800 540 900 300 | Out-Null
    Write-Host "$(Get-Date -Format o) swipe up"
}
function AdbSwipeDown {
    & $Adb -s $Serial shell input swipe 540 900 540 1800 300 | Out-Null
    Write-Host "$(Get-Date -Format o) swipe down"
}

$endAt = (Get-Date).AddMinutes($Minutes)
$cycle = 0
Write-Host "Scenario D tap loop: $Minutes min, serial $Serial, package $Package"
while ((Get-Date) -lt $endAt) {
    $cycle++
    if ($cycle % 3 -eq 1) {
        Write-Host "$(Get-Date -Format o) COLD START (force-stop + launch)"
        & $Adb -s $Serial shell am force-stop $Package | Out-Null
        Start-Sleep -Seconds 2
        & $Adb -s $Serial shell monkey -p $Package -c android.intent.category.LAUNCHER 1 | Out-Null
        Start-Sleep -Seconds 8
    }
    Write-Host "$(Get-Date -Format o) cycle $cycle"
    AdbTap 425 2220 "Academics";   Start-Sleep -Seconds 6
    AdbSwipeUp;                    Start-Sleep -Seconds 2
    AdbSwipeDown;                  Start-Sleep -Seconds 2
    AdbTap 641 2220 "Chat";        Start-Sleep -Seconds 6
    AdbSwipeUp;                    Start-Sleep -Seconds 2
    AdbSwipeDown;                  Start-Sleep -Seconds 2
    AdbTap 800 2220 "Notices";     Start-Sleep -Seconds 6
    AdbTap 1015 2220 "Profile";    Start-Sleep -Seconds 6
    AdbSwipeUp;                    Start-Sleep -Seconds 2
    AdbTap 146 2220 "Home";        Start-Sleep -Seconds 6
    AdbSwipeUp;                    Start-Sleep -Seconds 2
    AdbSwipeDown;                  Start-Sleep -Seconds 2
}
Write-Host "$(Get-Date -Format o) tap loop done after $cycle cycles"
AdbTap 146 2220 "Home-final"
