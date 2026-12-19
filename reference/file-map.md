# File map

Sources and destinations for every item the toolkit moves. All moves are into `C:\LDPlayer\vault\<timestamp>\` with mirrored subfolders.

## Install root (`LDPlayer9\`)

| Item | Classification | Vault subfolder |
|---|---|---|
| `ldplayerpartner.exe`, `ldplayerpartner2.exe` | Launcher ads | `LDPlayer9\` |
| `bugreport.exe` | Telemetry reporter | `LDPlayer9\` |
| `log\ldpartner.log` | Partner report log | `log\` |
| `dnrepairer.exe` | Built-in repair tool — recovery path | `LDPlayer9\` |
| `LDPlayer_<build>.exe` | Offline installer payload (~800 MB) — recovery path | `LDPlayer9\` |
| `upload\` | Huawei OBS crash SDK | `upload\` |
| `launcherskin\*` except `default_*` | Promo launcher skins | `launcher-skins\` |
| `ldmutiplayer\bugreport.exe` | Second reporter | `ldmutiplayer\` |

## User data

| Item | Location | Vault subfolder |
|---|---|---|
| `ld_launcher` | `Documents\XuanZhi9\Applications\` | `intercept\` |
| `cpi.data` | same | `intercept\` |
| `appInfo.txt` | same | `intercept\` |
| hex-named fetch stamps | same | `intercept\` |
| ad payloads | `%APPDATA%\XuanZhi9\cache\` | `adcache\` |
| `dir_*.dir`, `package_configs_1005*` | `LDPlayer9\vms\recommendConfigs\` | `recommendConfigs\` |

## Android guest

| Item | Location | Action |
|---|---|---|
| Third-party apps (`app.lawnchair`, `org.cromite.cromite`, and any user app) | guest `data.vmdk` | never disabled by the sweep; inventory only (`-ListThirdParty`); Lawnchair and Cromite are installed by choice |
| `com.android.ld.appstore`, `com.ldmnq.launcher3` | guest data apps | `pm uninstall --user 0` (`android-core.ps1`) |
| Google stack: `gms`, `gsf`, `gsf.login`, `vending`, `ext.services`, `ext.shared`, `onetimeinitializer`, `configupdater`, `syncadapters.contacts`, `syncadapters.calendar`, `tts`, `partnersetup`, `feedback`, `backuptransport`, `play.games` | guest system image | `pm uninstall --user 0`; GMS is disabled first to clear the device-admin hold |
| `com.android.chrome` package | guest system app | kept as the sole WebView engine on LD9 |
| `com.android.chrome/com.google.android.apps.chrome.Main`, `.../IntentDispatcher` | Chrome components in `data.vmdk` | `pm disable --user 0` (component state needs `adb root`) |
| AOSP extras (23): bluetooth, printing, dreams, cutout emulation, provisioning, tracing, wallpaper helpers, telephony add-ons | guest system image | `pm disable-user --user 0` |
| `com.android.coreservice` | guest system priv-app | left enabled (host integration + installer) |

## Deliberately preserved

| Item | Reason |
|---|---|
| `vms\recommendConfigs\dynamic-key.xml` | Smart-keymap data |
| `GEternal\` | On LD9 9.5.48.0 it contains a `.record` keymap, not a promo skin |
| `vms\config\leidian0.config` | Instance identity (IMEI, model, shared folders) |
| `vms\leidian0\leidian.vbox` | VM definition; edited only via CPU/RAM steps |
| `system.vmdk`, `data.vmdk` | Guest disks |
| User-installed apps and files inside the guest | Out of scope; third-party packages are inventory-only |

## Vendor folder variants

Scripts try, in order: `XuanZhi9`, `XuanZhi`, `Letu` under both `Documents\...\Applications` and `%APPDATA%\...\cache`. Missing paths are skipped. If a build uses another name, extend the candidate arrays in `reapply-debloat.ps1`.
