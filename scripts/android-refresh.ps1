# android-refresh.ps1 - Re-applies the INSIDE-ANDROID debloat over ADB. Idempotent.
# Requires: the emulator running, and its "ADB debugging" switch ON (Other tab).
# v1.2.0 - auto-targets emulator-* when a physical device is also attached (ANDROID_SERIAL).
# v1.1.0 - supports Lawnchair 12+ (app.lawnchair), inventories third-party apps without touching them,
#          and deduplicates package matches.
# -ListThirdParty : print third-party packages with their installer, then exit (read-only).
param([switch]$ListThirdParty)

$LD_ROOT = $null
foreach ($candidate in @('C:\LDPlayer\LDPlayer9','C:\LDPlayer\LDPlayer12','C:\LDPlayer\LDPlayer5','C:\LDPlayer\LDPlayer4','C:\LDPlayer\LDPlayer9x')) {
  if (Test-Path "$candidate\adb.exe") { $LD_ROOT = $candidate; break }
}
if (-not $LD_ROOT) {
  $hit = Get-ChildItem 'C:\LDPlayer' -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'adb.exe') } | Select-Object -First 1
  if ($hit) { $LD_ROOT = $hit.FullName }
}
$adb = "$LD_ROOT\adb.exe"
# With a phone and the emulator both attached, adb refuses every command without -s.
# Pin the emulator serial once so every call in this script targets the guest.
if (-not $env:ANDROID_SERIAL) {
  $devList = (& $adb devices | Out-String)
  if ($devList -match '(emulator-\d+)\s+device') { $env:ANDROID_SERIAL = $Matches[1] }
}
$log = 'C:\LDPlayer\android-refresh-log.txt'
function Log($m){ $l = "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss')  $m"; Add-Content $log $l; Write-Host $l }

$out = (& $adb devices | Out-String)
if ($out -notmatch 'emulator-\d+\s+device') { Log 'FAIL: no emulator visible via adb (is ADB debugging ON?)'; exit 3 }
Log "adb: device attached ($LD_ROOT)"
$release = (& $adb shell getprop ro.build.version.release | Out-String).Trim()
Log "android release: $release"

$thirdParty = (& $adb shell pm list packages -3 | Out-String) -replace 'package:','' -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }

if ($ListThirdParty) {
  foreach ($p in $thirdParty) {
    $installer = ((& $adb shell dumpsys package $p 2>$null | Select-String 'installerPackageName=' | Select-Object -First 1) -replace '.*installerPackageName=','').Trim()
    Log "third-party: $p  installer=$installer"
  }
  exit 0
}

# 1) Private DNS (ad-blocking resolver)
& $adb shell settings put global private_dns_mode hostname  | Out-Null
& $adb shell settings put global private_dns_specifier dns.adguard.com | Out-Null
$dns = (& $adb shell settings get global private_dns_specifier | Out-String).Trim()
Log "private DNS: $dns"

# 2) Third-party apps are NEVER disabled automatically.
#    They belong to the user. `-ListThirdParty` prints package + installer
#    for a manual audit; the LD-owned packages below are the only auto-disable targets.

# 3) Lawnchair back as HOME (12+ uses app.lawnchair; 2.x used ch.deletescape)
$homeActivity = (& $adb shell cmd package query-activities -a android.intent.action.MAIN -c android.intent.category.HOME | Out-String)
if ($homeActivity -match 'app\.lawnchair') {
  & $adb shell cmd package set-home-activity app.lawnchair/app.lawnchair.LawnchairLauncher | Out-Null
  Log 'HOME set: Lawnchair (app.lawnchair)'
} elseif ($homeActivity -match 'ch\.deletescape\.lawnchair') {
  & $adb shell cmd package set-home-activity ch.deletescape.lawnchair/ch.deletescape.lawnchair.Launcher | Out-Null
  Log 'HOME set: Lawnchair (ch.deletescape)'
} else {
  Log 'Lawnchair not installed - install it first (see guide Step 12)'
}

# 4) disable LD's Android packages (pattern-matched, deduplicated)
$patterns = @('launcher3','ld.appstore','printspooler','dreams.phototable','ld.market','ldmnq')
$allPackages = (& $adb shell pm list packages | Out-String) -replace 'package:','' -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }
$seen = @{}
foreach ($p in $allPackages) {
  foreach ($pat in $patterns) {
    if ($p -match [regex]::Escape($pat) -and -not $seen.ContainsKey($p)) {
      $res = (& $adb shell pm disable-user --user 0 $p 2>&1 | Out-String).Trim()
      Log "disable-user $p -> $res"
      $seen[$p] = $true
      break
    }
  }
}

# 5) report
$disabled = (& $adb shell pm list packages -d | Out-String) -replace "`r",''
Log 'disabled packages:'
$disabled -split "`n" | Where-Object { $_ } | ForEach-Object { Log "  $_" }
Log '=== android-refresh done ==='
