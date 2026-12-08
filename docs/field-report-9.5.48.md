# Field report - LDPlayer 9.5.48.0

Date: 2026-12-08
Host: Windows 10/11 (elevated PowerShell 5.1)
Install: `C:\LDPlayer\LDPlayer9`
Guest: one instance, index 0, Android 9, x86_64, 1600x900 @ 240 dpi
Baseline: 4 vCPU / 3072 MB, `LDPlayerENSvr` stopped but Automatic, no hosts fence, no firewall rules

This is the run that produced 1.1.0. It records what was actually present, what broke, and what changed in the playbook as a result.

## Baseline inventory

| Item | State before |
|---|---|
| `ldplayerpartner.exe`, `ldplayerpartner2.exe`, `bugreport.exe`, `dnrepairer.exe` | present |
| `LDPlayer_0900054800.exe` | present, 808,551,912 bytes |
| `upload\` telemetry SDK | present |
| `vms\recommendConfigs\` | six ad/recommendation files plus `dynamic-key.xml` |
| `Documents\XuanZhi9\Applications\` | `ld_launcher`, `cpi.data`, `appInfo.txt` |
| `%APPDATA%\XuanZhi9\cache` | 9 cached ad images |
| `leidians.config` | `reportPCInfoTime=20261207`, `adLoadtime=1796679031`, `nextCheckupdateTime=1796686240`, `noiceUserRed=true` |
| `launcherskin\` | 22 files, 7.2 MB; `default_*` plus `h1-h6`, `w1-w6`, `blue*`, `young*`, `ldspace*` |
| Third-party Android apps | `app.lawnchair` (installed during the run), `nvc.hs9q4uvegfymb.sa0`, `com.spaceship.screen.textcopy` |

`com.android.vending` (Play Store) was already disabled before the run. It was left untouched.

## Execution

1. Installed the five toolkit scripts to `C:\LDPlayer\` and parse-checked all five.
2. Ran `reapply-debloat.ps1`; it vaulted 832.9 MB, sealed the cache, pinned `leidians.config`, set CPU 4 -> 3, disabled `LDPlayerENSvr`, wrote the hosts fence, and registered one firewall rule.
3. `verify-debloat.ps1`: 18/18 PASS, exit 0.
4. Registered `LDPlayerDebloatEnforce`; manual start returned `LastTaskResult=0`.
5. Installed Lawnchair 12.1 alpha 4 (package `app.lawnchair`), set Private DNS to `dns.adguard.com`, set HOME, disabled `com.ldmnq.launcher3`, `com.android.ld.appstore`, `com.android.printspooler`, `com.android.dreams.phototable`. Two third-party packages were also disabled during this pass; that was a misclassification and is corrected below.
6. `verify-android.ps1`: 6/6 PASS, exit 0.
7. Quit the emulator, relaunched through `clean-launch.ps1`, waited for the 75-second watcher, and re-ran both verifiers: all PASS again.

## What did not go as intended

### 1. Firewall rules were created too late

`reapply-debloat.ps1` moved the target executables into the vault before the firewall section. The section only creates a rule when `Test-Path $prog` is true, so on the reference run only `LDPlayerBlock-ldplayerserviceEN` was created. The partner, reporter, repair and upload rules could never exist, not even after an update restored the files, because the next sweep would vault them again first.

**1.1.0 fix:** create all known rules before the vault pass. Windows accepts a rule whose `-Program` path does not exist; the rule is inert until the file returns. A restored binary is fenced immediately.

### 2. The cache emptiness check could false-pass

The deny-write ACE is `Everyone:(OI)(CI)(W)`. On this build `Get-ChildItem` on the cache throws `UnauthorizedAccessException` (while `cmd /c dir` works). The old verifier used `Get-ChildItem ... -ErrorAction SilentlyContinue` and interpreted the error as an empty folder. The seal was real, but the audit was not proof.

**1.1.0 fix:** list with `cmd /c dir /b /a`, and add a write probe. The probe must throw; a successful write deletes the probe and fails the check.

### 3. Lawnchair moved packages

The guide was written for `ch.deletescape.lawnchair/ch.deletescape.lawnchair.Launcher`. Lawnchair 12.1 and newer install as `app.lawnchair` with activity `app.lawnchair.LawnchairLauncher`. The old `android-refresh.ps1` did not set HOME and the old verifier failed "Lawnchair is HOME".

**1.1.0 fix:** both packages and both activities are recognized; the running build's activity is set.

### 4. Two user apps were misclassified and disabled

`nvc.hs9q4uvegfymb.sa0` (v3.1.8) and `com.spaceship.screen.textcopy` (v7.5.00311) were installed on 2026-12-07 by `installerPackageName=com.android.coreservice`. They were treated as LDPlayer-injected promos and disabled. They were actually the user's active tools. Both were re-enabled with `pm enable` and the auto-disable was removed from the playbook.

`com.android.coreservice` is a privileged, persistent system app that handles host-integration events (boot, top-activity, low memory, host URI, app updates). It was left enabled throughout.

**1.1.0 correction:** the scripts never disable third-party packages. `android-refresh.ps1 -ListThirdParty` is read-only and prints package + installer. Only LD-owned packages are auto-disabled. The invariant is now in the README and scripts contract.

### 5. Duplicate and double-launch paths

- `com.ldmnq.launcher3` matched both the `launcher3` and `ldmnq` patterns and was disabled twice in one pass. Harmless, but noisy. Deduplicated in 1.1.0.
- Clicking the clean-launch shortcut while an instance was up would call `launch` a second time. 1.1.0 checks for a running `dnplayer` process and only sweeps.

## What was deliberately not touched

- **`com.android.coreservice`** - privileged system app with host-integration receivers. Disabling it is untested and outside the playbook's verified surface.
- **`nvc.hs9q4uvegfymb.sa0`, `com.spaceship.screen.textcopy`** - user apps. Re-enabled; third-party packages are inventory-only.
- **`GEternal\`** - on this LD9 build it contains `G ETERNAL_16-9.record` (a keymap recording), not a launcher skin. The LD14 guide treats `GEternal\` as a promo skin; that assumption is not safe on LD9. Preserve it.
- **`qrcode\`, `imagecache\`, `server\`** - no bloat evidence in this pass.
- **Play Store** - already disabled before the run; not part of the sweep.

## Final state

```text
verify-debloat.ps1   -> 20/20 PASS, exit 0
verify-android.ps1   -> 6/6 PASS, exit 0
task                 -> LastTaskResult 0
guest                -> Lawnchair HOME, Private DNS dns.adguard.com
vault                -> after-20261208-121857 = 832.9 MB
```

The first vault contains the installer, `dnrepairer.exe`, both partner executables, `bugreport.exe`, the upload SDK, the intercept feed and the recommendation DB. Later launch-time repopulation creates additional timestamped vault folders of a few MB; the watcher keeps them out of the live install.

## Rollback

Copy a file back from its mirrored vault path:

```powershell
$v = 'C:\LDPlayer\vault\after-20261208-121857'
Copy-Item "$v\LDPlayer9\dnrepairer.exe" 'C:\LDPlayer\LDPlayer9\'
Copy-Item "$v\LDPlayer9\LDPlayer_0900054800.exe" 'C:\LDPlayer\LDPlayer9\'
```

Cache seal rollback:

```powershell
icacls "$env:APPDATA\XuanZhi9\cache" /remove:d Everyone
```

Android app re-enable (if a third-party app was disabled by an older script):

```powershell
& 'C:\LDPlayer\LDPlayer9\adb.exe' shell pm enable nvc.hs9q4uvegfymb.sa0
& 'C:\LDPlayer\LDPlayer9\adb.exe' shell pm enable com.spaceship.screen.textcopy
```
