# android-core.ps1 - Deep Android sweep: Google-free guest, Chrome reduced to its WebView engine,
# Cromite installed as the only browser, AOSP promo/telemetry packages disabled.
# v1.2.0 - field pass on LDPlayer 9.5.50.0 (Android 9, x86_64).
# Requires: emulator running, ADB debugging ON. Uses adb root for component/package state.
# Reversible: pm uninstall --user 0 is restored with: cmd package install-existing <package>
param(
  [string]$ApkPath = "$env:USERPROFILE\Downloads\ld-apps\Cromite-x64.apk",
  [switch]$SkipInstall,
  [switch]$SkipChromeSurface
)

$LD_ROOT = $null
foreach ($candidate in @('C:\LDPlayer\LDPlayer9','C:\LDPlayer\LDPlayer12','C:\LDPlayer\LDPlayer5','C:\LDPlayer\LDPlayer4','C:\LDPlayer\LDPlayer9x')) {
  if (Test-Path "$candidate\adb.exe") { $LD_ROOT = $candidate; break }
}
if (-not $LD_ROOT) {
  $hit = Get-ChildItem 'C:\LDPlayer' -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'adb.exe') } | Select-Object -First 1
  if ($hit) { $LD_ROOT = $hit.FullName }
}
$adb = "$LD_ROOT\adb.exe"
$log = 'C:\LDPlayer\android-core-log.txt'
function Log($m){ $l = "$(Get-Date -f 'yyyy-MM-dd HH:mm:ss')  $m"; Add-Content $log $l; Write-Host $l }

# Target the emulator even when a phone is also attached.
if (-not $env:ANDROID_SERIAL) {
  $devList = (& $adb devices | Out-String)
  if ($devList -match '(emulator-\d+)\s+device') { $env:ANDROID_SERIAL = $Matches[1] }
}
$out = (& $adb devices | Out-String)
if ($out -notmatch 'emulator-\d+\s+device') { Log 'FAIL: no emulator visible via adb (is ADB debugging ON?)'; exit 3 }
Log "adb: device attached ($LD_ROOT)"

# Component state changes need root; LDPlayer ships su and supports adb root.
$id = (& $adb shell id | Out-String)
if ($id -notmatch 'uid=0') {
  & $adb root | Out-Null
  & $adb wait-for-device
  Start-Sleep -Seconds 2
}
$id = (& $adb shell id | Out-String).Trim()
Log "adb shell: $id"

$release = (& $adb shell getprop ro.build.version.release | Out-String).Trim()
Log "android release: $release"

# 1) Cromite as the browser (x86_64 build, minSdk 26)
if (-not $SkipInstall) {
  $installed = (& $adb shell pm list packages | Out-String) -match 'org\.cromite\.cromite'
  if ($installed) {
    Log 'Cromite already installed'
  } elseif (Test-Path $ApkPath) {
    Log "installing Cromite: $ApkPath"
    & $adb install -r $ApkPath 2>&1 | ForEach-Object { Log "  $_" }
  } else {
    Log "Cromite APK not found at $ApkPath - skipping install"
  }
}

# 2) Chrome: keep the package as the system WebView provider, remove the browser surface.
#    Both entry points are disabled at component level, not package level.
if (-not $SkipChromeSurface) {
  foreach ($c in @(
    'com.android.chrome/com.google.android.apps.chrome.Main',
    'com.android.chrome/com.google.android.apps.chrome.IntentDispatcher'
  )) {
    $r = (& $adb shell pm disable --user 0 $c 2>&1 | Out-String).Trim()
    Log "chrome surface: $c -> $r"
  }
}

# 3) Google stack: uninstall for user 0 (system image untouched).
$google = @(
  'com.google.android.gms',
  'com.google.android.gsf',
  'com.google.android.gsf.login',
  'com.android.vending',
  'com.google.android.ext.services',
  'com.google.android.ext.shared',
  'com.google.android.onetimeinitializer',
  'com.google.android.configupdater',
  'com.google.android.syncadapters.contacts',
  'com.google.android.syncadapters.calendar',
  'com.google.android.tts',
  'com.google.android.partnersetup',
  'com.google.android.feedback',
  'com.google.android.backuptransport',
  'com.google.android.play.games'
)
$present = ((& $adb shell pm list packages | Out-String) -replace "`r",'') -split "`n"
foreach ($p in $google) {
  if ($present -notcontains "package:$p") { Log "absent: $p"; continue }
  $r = (& $adb shell pm uninstall --user 0 $p 2>&1 | Out-String).Trim()
  if ($r -notmatch 'Success') {
    # GMS is a registered device admin on this build; disable first, then remove.
    Log "uninstall $p -> $r (retrying after disable)"
    & $adb shell pm disable-user --user 0 $p | Out-Null
    $r = (& $adb shell pm uninstall --user 0 $p 2>&1 | Out-String).Trim()
  }
  Log "uninstall $p -> $r"
}

# 4) AOSP extras: no telephony, no printing, no screensavers, no cutout emulation.
$extras = @(
  'com.android.basicsmsreceiver',
  'com.android.bluetooth',
  'com.android.bookmarkprovider',
  'com.android.carrierconfig',
  'com.android.carrierdefaultapp',
  'com.android.companiondevicemanager',
  'com.android.cts.ctsshim',
  'com.android.cts.priv.ctsshim',
  'com.android.htmlviewer',
  'com.android.internal.display.cutout.emulation.corner',
  'com.android.internal.display.cutout.emulation.double',
  'com.android.internal.display.cutout.emulation.emu01',
  'com.android.internal.display.cutout.emulation.tall',
  'com.android.managedprovisioning',
  'com.android.messaging',
  'com.android.mms.service',
  'com.android.provision',
  'com.android.se',
  'com.android.simappdialog',
  'com.android.smspush',
  'com.android.traceur',
  'com.android.wallpaper.livepicker',
  'com.android.wallpaperbackup'
)
foreach ($p in $extras) {
  $r = (& $adb shell pm disable-user --user 0 $p 2>&1 | Out-String).Trim()
  Log "disable $p -> $r"
}

# 5) LDPlayer data apps: uninstall, not just disable.
foreach ($p in @('com.android.ld.appstore','com.ldmnq.launcher3')) {
  $r = (& $adb shell pm uninstall --user 0 $p 2>&1 | Out-String).Trim()
  Log "uninstall $p -> $r"
}

# 6) State report
Log 'google packages still visible:'
(& $adb shell pm list packages | Select-String 'google') | ForEach-Object { Log "  $_" }
Log 'webview provider:'
(& $adb shell dumpsys webviewupdate | Select-String 'Current WebView package') | ForEach-Object { Log "  $_" }
Log 'browser handlers:'
(& $adb shell cmd package query-activities --brief -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d https://example.com | Select-String 'chrome|cromite') | ForEach-Object { Log "  $_" }
Log '=== android-core done ==='
