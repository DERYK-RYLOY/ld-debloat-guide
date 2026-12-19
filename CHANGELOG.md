# Changelog

All notable changes to the LDPlayer 9 debloat playbook. The format follows Keep a Changelog; versions use `MAJOR.MINOR.PATCH`.

## 1.2.0 - 2026-12-18

Field pass on LDPlayer 9.5.50.0 (Windows 10 19045, one Android 9 x86_64 instance, physical itel A665L attached over ADB alongside the emulator). Adds the Google-free Android core and hardens the network fence.

### Added

- **`android-core.ps1`** - deep guest sweep: uninstalls the 15-package Google stack for user 0, disables the Chrome browser surface (`Main`, `IntentDispatcher`) while keeping the package as the WebView engine, disables 23 AOSP extras, uninstalls the LD data apps, and installs Cromite as the only link handler.
- **`guide/23-core-android.md`** - full walkthrough, manual equivalents, rollback.
- **Extended hosts fence** - 41 LD ad/telemetry entries (was 10), updated in place by `reapply-debloat.ps1` via the marked block.
- **`LDPlayerBlock-ip-ranges`** firewall rule for the CDN/telemetry ranges the domains resolve to.
- **30-minute repetition trigger** on `LDPlayerDebloatEnforce` in addition to AtLogOn; LDPlayer rewrites `nextCheckupdateTime` while running.
- **`reapply-debloat.ps1` invokes `android-core.ps1`** whenever the emulator is attached, so the logon task and launch watcher enforce the deep guest state.
- **Field report** at `docs/field-report-9.5.50.md`.

### Fixed

- **Multi-device ADB.** With a phone and the emulator both attached, plain `adb shell` failed with `more than one device/emulator`. `android-refresh.ps1`, `verify-android.ps1` and `android-core.ps1` now set `ANDROID_SERIAL=emulator-*` when no serial is set.
- **Chrome component state needs root.** `pm disable-user` on a component returns `SecurityException` as shell (and silently sets `default`). `android-core.ps1` runs `adb root` and uses `pm disable --user 0 <component>`.
- **GMS device-admin hold.** `pm uninstall --user 0 com.google.android.gms` fails with `DELETE_FAILED_DEVICE_POLICY_MANAGER`. The script disables GMS first, then the uninstall succeeds.
- **Cromite build compatibility.** Current Cromite (141, 153) declares `sdkVersion 29` and will not install on Android 9. The playbook pins **Cromite 137.0.7151.104** x86_64 (`sdkVersion 26`).

### Changed

- `verify-debloat.ps1` adds the IP-range rule check (21 checks total) and requires at least seven `LDPlayerBlock-*` rules (seven program rules plus the IP-range rule exist on the reference run).
- `verify-android.ps1` and `android-refresh.ps1` auto-select the emulator serial.
- `guide/01-install-toolkit.md` deploys six scripts (adds `android-core.ps1`).
- `guide/08-network-blocks.md` and `reference/commands.md` document the extended fence and IP rule.
- `guide/10-enforce-logon.md` registers the task with an AtLogOn trigger plus a 30-minute repetition trigger.

### Vault notes

The reference run moved 837.6 MB across two folders: `after-20261218-142149` (836.4 MB, dominated by `LDPlayer_0900055000.exe` at 810.6 MB and `dnrepairer.exe` at 44.0 MB) and `after-20261218-142422` (1.2 MB, launch-time repopulation). The guest ended with 66 packages: 41 enabled, 25 disabled, 2 third-party (`app.lawnchair`, `org.cromite.cromite`), zero visible Google packages.

## 1.1.0 - 2026-12-08

Field pass on LDPlayer 9.5.48.0 (Windows 10/11, one Android 9 x86_64 instance). The emulator was debloated, rebooted, relaunched through the watcher, and audited twice.

### Fixed

- **Firewall ordering.** `reapply-debloat.ps1` vaulted `ldplayerpartner.exe`, `ldplayerpartner2.exe`, `bugreport.exe`, `dnrepairer.exe` and the installer before it created egress rules, so only `ldplayerserviceEN.exe` ever received a rule. Rules are now pre-seeded before any move, including paths that are currently absent. A later update that restores a binary is blocked before the next sweep.
- **False-positive cache verification.** The deny-write ACE makes `Get-ChildItem` throw; the old verifier treated the error as an empty folder. The audit now lists with `cmd /c dir` and performs a real write probe that must fail.
- **Lawnchair package drift.** Lawnchair 12+ ships as `app.lawnchair` with activity `app.lawnchair.LawnchairLauncher`. `android-refresh.ps1` and `verify-android.ps1` now accept both `app.lawnchair` and the legacy `ch.deletescape.lawnchair`.
- **Duplicate disable.** `com.ldmnq.launcher3` matched both `launcher3` and `ldmnq` and was disabled twice. Matches are now deduplicated.
- **User apps disabled by mistake.** The first field pass disabled `nvc.hs9q4uvegfymb.sa0` and `com.spaceship.screen.textcopy`, both of which were active user apps. Both were re-enabled on the reference machine. Automatic disabling of third-party packages was removed; the only packages the scripts disable are LD-owned (`launcher3`, `ld.appstore`, `printspooler`, `dreams.phototable`, `ld.market`, `ldmnq`).
- **Double launch.** `clean-launch.ps1` now checks for a running `dnplayer` process and sweeps without starting a second instance.

### Added

- **Read-only third-party inventory.** `android-refresh.ps1 -ListThirdParty` prints every third-party package with its `installerPackageName`. It never changes package state; the inventory exists so the operator can make the call.
- **Promo launcher skins.** `launcherskin\*` except `default_*` is vaulted under `launcher-skins\`. `-KeepPromoSkins` skips it.
- **`-Instance N`** for `reapply-debloat.ps1` and `clean-launch.ps1` (default 0).
- **DNS cache flush** after the hosts fence is written.
- **Verifier checks** for promo skins, firewall pre-seed count and the partner egress rule.
- **Field report** at `docs/field-report-9.5.48.md`.
- **Banner and split logo** in `assets/`.

### Changed

- `reapply-debloat.ps1` logs its version and the CPU pin result; self-elevation now preserves `-Silent`, `-Instance` and `-KeepPromoSkins`.
- `verify-debloat.ps1` reports the LDPlayer version and checks pre-seeded rules.
- `verify-android.ps1` reports the Android release and LD-package state; third-party apps are inventory-only.
- README rewritten around the field-verified 1.1.0 baseline.
- `android-refresh.ps1` sets HOME before disabling the LD launcher.

### Vault notes

The reference run moved 832.9 MB on the first sweep, dominated by `LDPlayer_0900054800.exe` (771.1 MB) and `dnrepairer.exe` (41.9 MB). Launch-time ad feeds repopulate the cache and recommendation DB; the 75-second watcher re-vaults them. No file is deleted.
