# Changelog

All notable changes to the LDPlayer 9 debloat playbook. The format follows Keep a Changelog; versions use `MAJOR.MINOR.PATCH`.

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
