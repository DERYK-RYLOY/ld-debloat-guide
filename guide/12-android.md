# 12 — Android side (Lawnchair)

## Objective

Set Lawnchair as the guest HOME app and disable LD's own launcher/app-store over ADB. Third-party apps are inventoried only and never touched. This lives inside `data.vmdk`; it is independent of the Windows-side sweep. Aurora Store, Magisk and root are out of scope. For the Google-free core (uninstall the Google stack, Chrome engine-only, Cromite as the browser, AOSP extras off), continue with [23 — Core Android sweep](23-core-android.md).

## 1. Expose ADB

```powershell
& 'C:\LDPlayer\LDPlayer9\ldconsole.exe' launch --index 0
& 'C:\LDPlayer\LDPlayer9\adb.exe' devices
```

`emulator-5554  device` must appear. If not: **LDPlayer → gear → Other → ADB debugging: ON**. Updates and fresh instances reset this switch.

## 2. Install Lawnchair

The 1.1.0 field pass used Lawnchair **12.1 alpha 4** (package `app.lawnchair`, activity `app.lawnchair.LawnchairLauncher`). The older `ch.deletescape.lawnchair` naming still works if already installed; the scripts accept both.

```powershell
$adb = 'C:\LDPlayer\LDPlayer9\adb.exe'
$dir = "$env:USERPROFILE\Downloads\ld-apps"
New-Item -ItemType Directory -Force $dir | Out-Null
curl.exe -L -o "$dir\Lawnchair.apk" `
  'https://github.com/LawnchairLauncher/lawnchair/releases/download/v12.1.0-alpha.4/Lawnchair.12.1.0.Alpha.4.apk'
& $adb install -r "$dir\Lawnchair.apk"
& $adb shell pm list packages -3 | Select-String 'lawnchair'
```

Current Lawnchair releases are on `github.com/LawnchairLauncher/lawnchair`. If you install a newer build, confirm the package name with `pm list packages` — 12+ uses `app.lawnchair`. Do not install a build whose `minSdk` is newer than the guest Android release (9 on this playbook).

## 3. Auto re-apply (recommended)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\LDPlayer\android-refresh.ps1
```

The script:

1. Sets Private DNS to `dns.adguard.com`.
2. Sets Lawnchair as HOME (`app.lawnchair` or `ch.deletescape.lawnchair`).
3. Disables LD packages matched by `launcher3`, `ld.appstore`, `printspooler`, `dreams.phototable`, `ld.market`, `ldmnq` — deduplicated.
4. Prints the disabled package list.

It is re-applied by `reapply-debloat.ps1` whenever the emulator is attached.

Read-only third-party inventory:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\LDPlayer\android-refresh.ps1 -ListThirdParty
```

That prints each third-party package with its `installerPackageName` and changes nothing. Use it to decide manually whether an app belongs; the script never disables third-party packages.

## 4. Manual equivalents

```powershell
$adb = 'C:\LDPlayer\LDPlayer9\adb.exe'
& $adb shell settings put global private_dns_mode hostname
& $adb shell settings put global private_dns_specifier dns.adguard.com

$pkts = (& $adb shell pm list packages | Out-String) -replace 'package:','' -split "`r?`n"
$pkts | Where-Object { $_ -match 'launcher3|ld\.appstore|printspooler|dreams\.phototable|ld\.market|ldmnq' } |
  Sort-Object -Unique | ForEach-Object { & $adb shell pm disable-user --user 0 $_ }

$home = (& $adb shell cmd package query-activities -a android.intent.action.MAIN -c android.intent.category.HOME | Out-String)
if ($home -match 'app\.lawnchair') {
  & $adb shell cmd package set-home-activity app.lawnchair/app.lawnchair.LawnchairLauncher
} elseif ($home -match 'ch\.deletescape\.lawnchair') {
  & $adb shell cmd package set-home-activity ch.deletescape.lawnchair/ch.deletescape.lawnchair.Launcher
}
```

## 5. Verify

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\LDPlayer\verify-android.ps1
"exit=$LASTEXITCODE"
```

Checks: Lawnchair installed, Private DNS = adguard, Lawnchair is HOME, LD packages disabled, no enabled LD-promoted packages.

## 6. Third-party apps are user-owned

`com.android.coreservice` is a privileged, persistent system app in the guest. It handles host-integration events (boot, top-activity, low memory, host URI, app updates) and is the installer for APKs pushed through LDPlayer. That makes "installed by CoreService" a bad promo signal: it is also how your own tools and games arrive.

The 1.1.0 field pass initially disabled two packages on that signal:

- `nvc.hs9q4uvegfymb.sa0`
- `com.spaceship.screen.textcopy`

Both were active user apps. They were re-enabled, and the auto-disable was removed. The playbook now disables only LD-owned packages. If another script ever disables one of yours:

```powershell
& 'C:\LDPlayer\LDPlayer9\adb.exe' shell pm enable <package>
```

## Failure modes

| Symptom | Fix |
|---|---|
| `adb devices` empty | Enable ADB debugging in the guest; gear → Other → ADB debugging: ON |
| Lawnchair "not installed" | Install the APK first (step 2) |
| `Lawnchair is HOME` FAIL after installing 12+ | Re-run `android-refresh.ps1`; it recognizes `app.lawnchair` |
| A third-party app is disabled | `adb shell pm enable <package>`; scripts no longer disable user apps |
| HOME resets after update | Update re-imaged `data.vmdk` — re-run `android-refresh.ps1` |
| ADB off again | Re-enable after every update |

**Next:** [13 — Maintenance](13-maintenance.md)
