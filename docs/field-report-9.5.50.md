# Field report - LDPlayer 9.5.50.0

Date: 2026-12-18
Host: Windows 10 Pro 19045 (elevated PowerShell 5.1)
Install: `C:\LDPlayer\LDPlayer9`
Guest: one instance, index 0, Android 9, x86_64, 1600x900 @ 240 dpi
Baseline: 4 vCPU / 3072 MB, root ON, ADB debugging ON, `LDPlayerENSvr` running, no hosts fence, no firewall rules

This is the run that produced 1.2.0. It covers the Windows sweep, the extended network fence, the Google-free Android core, and the field issues that changed the scripts.

## Baseline inventory

| Item | State before |
|---|---|
| `ldplayerpartner.exe` | present, 5,316,576 bytes |
| `ldplayerpartner2.exe` | absent on this build |
| `bugreport.exe`, `ldmutiplayer\bugreport.exe` | present |
| `dnrepairer.exe` | present, 43,954,656 bytes |
| `LDPlayer_0900055000.exe` | present, 810,619,872 bytes |
| `upload\` telemetry SDK | present, 13 files (Huawei OBS SDK) |
| `vms\recommendConfigs\` | six ad/recommendation files plus `dynamic-key.xml` |
| `Documents\XuanZhi9\Applications\` | `ld_launcher`, `cpi.data`, `appInfo.txt`, one hex-named fetch stamp |
| `%APPDATA%\XuanZhi9\cache` | three ad payloads, including a 1.1 MB banner |
| `leidians.config` | `reportPCInfoTime=20261218`, `adLoadtime=1797632294`, `nextCheckupdateTime=1797639333`, `noiceUserRed=true` |
| `launcherskin\` | 24 promo files (`h1-h6`, `w1-w6`, `blue*`, `young*`, `ldspace*`) plus `default_*` |
| Guest packages | 82 total; 15 Google-stack packages plus Chrome; Chrome 124.0.6367.82 was the WebView provider |
| ADB devices | two: the emulator and a physical itel A665L phone |

## Execution

1. Copied the six toolkit scripts to `C:\LDPlayer\` and parse-checked them.
2. Ran `reapply-debloat.ps1`: pre-seeded seven program firewall rules and the IP-range rule, vaulted 836.4 MB, sealed the ad cache, pinned `leidians.config`, set CPU 4 -> 3, disabled `LDPlayerENSvr`, wrote the extended hosts fence.
3. Launch reset the app-store feed, the recommendation DB and the config pins. A second `reapply-debloat.ps1` after launch re-vaulted 1.2 MB and re-pinned the config. `verify-debloat.ps1`: 21/21 PASS, exit 0.
4. Registered `LDPlayerDebloatEnforce` with an AtLogOn trigger and a 30-minute repetition trigger. Manual start returned `LastTaskResult=0`.
5. Installed Lawnchair 12.1 alpha 4 (`app.lawnchair`) and ran `android-refresh.ps1`: Private DNS `dns.adguard.com`, HOME set, LD packages disabled.
6. Installed Cromite 137.0.7151.104 x86_64 and ran `android-core.ps1`: Chrome reduced to its WebView engine, 15 Google-stack packages uninstalled for user 0, 23 AOSP packages disabled, LD data apps uninstalled. The package count went 82 -> 66 (17 removed, Cromite added).
7. `verify-android.ps1`: all checks PASS (4 on the post-core package set), exit 0. Google packages visible via `pm list packages`: 0.
8. Opened the Bluetooth settings page after disabling `com.android.bluetooth` (`ConnectedDeviceDashboardActivity` stayed up). A `VIEW https://example.com` intent resolved to Cromite only.

## What did not go as intended

### 1. A physical phone attached over ADB breaks every guest command

`adb devices` listed `1175915448013188 device` (itel A665L) and `emulator-5554 device`. Plain `adb shell pm ...` returns `error: more than one device/emulator`, so `android-refresh.ps1` and `verify-android.ps1` failed against the right device.

**1.2.0 fix:** both scripts pin `ANDROID_SERIAL=emulator-*` from `adb devices` when no serial is set. The emulator is targeted explicitly; the phone is never touched.

### 2. Shell cannot disable Chrome components

`pm disable-user --user 0 com.android.chrome/com.google.android.apps.chrome.Main` throws `SecurityException: Shell cannot change component state ... to 3`. When run as shell against a component, `disable-user` silently returns `new state: default`.

**1.2.0 fix:** `android-core.ps1` runs `adb root` (LDPlayer ships `su`), then uses `pm disable --user 0 <component>`, which returns `new state: disabled`. The component command is `pm disable`, not `pm disable-user`.

### 3. GMS is a registered device admin

`pm uninstall --user 0 com.google.android.gms` failed with `DELETE_FAILED_DEVICE_POLICY_MANAGER`. `dpm remove-active-admin` refuses non-test admins. Disabling GMS first (`pm disable-user --user 0 com.google.android.gms`) drops the admin hold, after which `pm uninstall --user 0 com.google.android.gms` returns `Success`.

**1.2.0 fix:** the uninstall loop retries any failed package after a disable. The GMS row is gone on the reference machine.

### 4. Chrome is the only WebView provider on this build

`dumpsys webviewupdate` reports:

```text
Current WebView package (name, version): (com.android.chrome, 124.0.6367.82)
com.google.android.webview is NOT installed.
com.android.webview is NOT installed.
```

Removing `com.android.chrome` removes WebView for every app that embeds it. The package stays as the engine; its browser surface is removed at component level: `Main` (launcher entry) and `IntentDispatcher` (link handler) are disabled. Launcher and `VIEW` handlers then list Cromite only. The engine remains available.

### 5. Current Cromite requires Android 10

Cromite 153 and 141 both declare `sdkVersion:'29'` (Android 10). The guest is Android 9 (API 28), so the installed build is **Cromite 137.0.7151.104** (`sdkVersion:'26'`, `native-code: 'x86_64'`, package `org.cromite.cromite`). Later builds install only after a guest upgrade to Android 10+.

### 6. Launch and runtime both rewrite state

- On boot LDPlayer recreated `ld_launcher`, `cpi.data`, the recommendation DB and the config timestamps. The post-launch sweep is mandatory, not optional.
- While running, LDPlayer rewrote `nextCheckupdateTime` back to a near-future value. The logon task alone left the pin stale for minutes; the 30-minute repetition trigger re-pins it. The hosts fence blocks the update endpoint regardless.

## What was deliberately not touched

- **`com.android.coreservice`** - host integration and APK installer. Left enabled.
- **`com.android.chrome` package** - kept as WebView provider; only its browser entry points are disabled.
- **`com.android.phone`, `com.android.providers.telephony`** - kept for apps that read telephony state.
- **`com.android.inputmethod.pinyin`** - the only IME on the image. Disabling it leaves no keyboard.
- **`com.android.gallery3d`, `com.android.soundrecorder`, `com.cyanogenmod.filemanager`, DocumentsUI** - user-facing tools, left enabled.
- **Physical itel A665L** - never targeted; all ADB calls are serial-scoped.

## Final state

```text
verify-debloat.ps1   -> 21/21 PASS, exit 0
verify-android.ps1   -> ALL ANDROID CHECKS PASSED (4/4 on final state), exit 0
task                 -> LastTaskResult 0 (AtLogOn + every 30 min)
guest packages       -> 66 total: 41 enabled, 25 disabled, 2 third-party
google packages      -> 0 visible
webview provider     -> com.android.chrome 124.0.6367.82 (engine only)
browser handler      -> org.cromite.cromite/com.google.android.apps.chrome.IntentDispatcher
hosts fence          -> 41 entries
firewall rules       -> 8 (7 program rules + LDPlayerBlock-ip-ranges)
vault                -> after-20261218-142149 = 836.4 MB; after-20261218-142422 = 1.2 MB
```

## Rollback

Uninstalled for user 0 (system image untouched):

```powershell
$adb = 'C:\LDPlayer\LDPlayer9\adb.exe'
& $adb -s emulator-5554 shell cmd package install-existing com.google.android.gms
& $adb -s emulator-5554 shell cmd package install-existing com.android.chrome
```

Chrome browser surface back on:

```powershell
& $adb -s emulator-5554 shell pm enable --user 0 com.android.chrome/com.google.android.apps.chrome.Main
& $adb -s emulator-5554 shell pm enable --user 0 com.android.chrome/com.google.android.apps.chrome.IntentDispatcher
```

AOSP extras back on (repeat per package):

```powershell
& $adb -s emulator-5554 shell pm enable --user 0 com.android.bluetooth
```

Firewall IP rule off:

```powershell
Remove-NetFirewallRule -DisplayName 'LDPlayerBlock-ip-ranges'
```
