# 23 — Core Android sweep

## Objective

Strip the guest to the apps that are actually used: no Google stack, no Chrome browser surface, no LD store, no AOSP extras. Cromite becomes the only browser; Chrome keeps only its WebView engine role (see below). This lives inside `data.vmdk` and is independent of the Windows sweep.

**Field-verified on:** LDPlayer 9.5.50.0, Android 9 (API 28), x86_64.

## What the sweep changes

| Layer | Packages | Action |
|---|---|---|
| Google stack (15) | `gms`, `gsf`, `gsf.login`, `vending`, `ext.services`, `ext.shared`, `onetimeinitializer`, `configupdater`, `syncadapters.contacts`, `syncadapters.calendar`, `tts`, `partnersetup`, `feedback`, `backuptransport`, `play.games` | `pm uninstall --user 0` |
| Chrome | `com.android.chrome` package | kept as WebView engine |
| Chrome browser surface | `com.android.chrome/com.google.android.apps.chrome.Main`, `.../IntentDispatcher` | `pm disable --user 0` (component level, needs root) |
| AOSP extras (23) | telephony add-ons, printing, dreams, cutout emulation, provisioning, tracing, wallpaper helpers | `pm disable-user --user 0` |
| LD data apps | `com.android.ld.appstore`, `com.ldmnq.launcher3` | `pm uninstall --user 0` |
| Browser | `org.cromite.cromite` | installed, becomes the only VIEW/link handler |

### Why Chrome stays as a package

On this build Chrome 124 is the only installed WebView provider:

```text
Current WebView package (name, version): (com.android.chrome, 124.0.6367.82)
com.google.android.webview is NOT installed.
com.android.webview is NOT installed.
```

Uninstalling `com.android.chrome` removes WebView for every app that embeds one. Disabling `Main` and `IntentDispatcher` removes the launcher icon and all link handling; the engine remains valid for WebView. `dumpsys webviewupdate` still reports Chrome as the provider, and `cmd package query-activities` lists Cromite only.

### Browser choice

Cromite 137.0.7151.104 is the newest x64 build that declares `sdkVersion 26` (Android 8+). Cromite 141 and 153 declare `sdkVersion 29` and will not install on the Android 9 guest. Keep the APK at `%USERPROFILE%\Downloads\ld-apps\Cromite-x64.apk`.

## 1. Download the APK

```powershell
$dir = "$env:USERPROFILE\Downloads\ld-apps"
New-Item -ItemType Directory -Force $dir | Out-Null
curl.exe -L --fail -o "$dir\Cromite-x64.apk" `
  'https://github.com/uazo/cromite/releases/download/v137.0.7151.104-a427cbd404d3786353ab1cfc74aadcffaf22feeb/x64_ChromePublic.apk'
```

## 2. Apply

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\LDPlayer\android-core.ps1
```

The script:

1. Pins the emulator serial (`ANDROID_SERIAL=emulator-*`) so an attached phone is never touched.
2. Runs `adb root` (LDPlayer ships `su`) because component state cannot be changed as shell.
3. Installs Cromite when `org.cromite.cromite` is absent.
4. Disables the Chrome `Main` and `IntentDispatcher` components.
5. Uninstalls the Google stack for user 0. GMS is a registered device admin; the script disables it first, then retries the uninstall.
6. Disables the AOSP extras list.
7. Uninstalls the LD data apps.
8. Logs the remaining Google packages, the WebView provider and the browser handler.

`reapply-debloat.ps1` calls this script whenever the emulator is attached, so the logon task and the launch watcher both enforce it. Pass `-SkipInstall` to skip the Cromite install step or `-SkipChromeSurface` to leave the Chrome entry points alone.

## 3. Manual equivalents

```powershell
$adb = 'C:\LDPlayer\LDPlayer9\adb.exe'
$env:ANDROID_SERIAL = 'emulator-5554'

& $adb root; & $adb wait-for-device

# Chrome surface only
& $adb shell pm disable --user 0 com.android.chrome/com.google.android.apps.chrome.Main
& $adb shell pm disable --user 0 com.android.chrome/com.google.android.apps.chrome.IntentDispatcher

# Google stack (GMS needs disable first)
& $adb shell pm disable-user --user 0 com.google.android.gms
& $adb shell pm uninstall --user 0 com.google.android.gms
& $adb shell pm uninstall --user 0 com.google.android.gsf
& $adb shell pm uninstall --user 0 com.android.vending

# AOSP extras
& $adb shell pm disable-user --user 0 com.android.bluetooth
```

## 4. Verify

```powershell
$adb = 'C:\LDPlayer\LDPlayer9\adb.exe'
$env:ANDROID_SERIAL = 'emulator-5554'
& $adb shell pm list packages | Select-String 'google'          # no output
& $adb shell pm list packages -d                                # 25 disabled packages
& $adb shell dumpsys webviewupdate | Select-String 'Current WebView package'
& $adb shell cmd package query-activities --brief -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d https://example.com
powershell -NoProfile -ExecutionPolicy Bypass -File C:\LDPlayer\verify-android.ps1
```

Expected: no Google packages, WebView provider still `com.android.chrome`, browser handler only `org.cromite.cromite/...IntentDispatcher`, `verify-android.ps1` exits 0.

## Failure modes

| Symptom | Fix |
|---|---|
| `SecurityException: Shell cannot change component state` | Run `adb root` first; use `pm disable`, not `pm disable-user` |
| `DELETE_FAILED_DEVICE_POLICY_MANAGER` on GMS | `pm disable-user --user 0 com.google.android.gms`, then uninstall again |
| `INSTALL_FAILED_OLDER_SDK` | APK is a Cromite build for API 29+; use the 137 build above |
| `more than one device/emulator` | Set `ANDROID_SERIAL=emulator-5554` (the script does this automatically) |
| WebView-dependent app crashes after a manual Chrome uninstall | Reinstall Chrome for user 0: `cmd package install-existing com.android.chrome`, then disable the two components only |
| App needs Play Services | Reinstall the stack: `cmd package install-existing <package>` per package |

## Rollback

```powershell
& $adb shell cmd package install-existing com.google.android.gms
& $adb shell pm enable --user 0 com.android.chrome/com.google.android.apps.chrome.Main
& $adb shell pm enable --user 0 com.android.chrome/com.google.android.apps.chrome.IntentDispatcher
& $adb shell pm enable --user 0 com.android.bluetooth
```

`pm uninstall --user 0` never touches the system image, so `cmd package install-existing <package>` restores any of the 15 Google packages.

**Next:** [Reference: command index](../reference/commands.md)
