# reapply-debloat.ps1 - Re-applies the LDPlayer debloat. Safe to run any number of times.
# v1.2.0 - field pass on LDPlayer 9.5.50.0.
#   Extended hosts fence (LD ad/telemetry endpoints), IP-range egress rule,
#   pre-seeded program rules before vaulting, promo launcher skins swept.
# Works for any LDPlayer version installed at the usual locations. Self-elevates to admin.
# Everything it moves goes into C:\LDPlayer\vault. Nothing is deleted.
# If auto-detection fails, set $LD_ROOT by hand (the folder that contains ldconsole.exe).
# -Silent          : log to file only (used by the logon scheduled task).
# -Instance N      : instance index for the CPU pin (default 0).
# -KeepPromoSkins  : skip the launcher-skin sweep.
param(
  [switch]$Silent,
  [int]$Instance = 0,
  [switch]$KeepPromoSkins
)

$LD_ROOT = $null
foreach ($candidate in @('C:\LDPlayer\LDPlayer9','C:\LDPlayer\LDPlayer12','C:\LDPlayer\LDPlayer5','C:\LDPlayer\LDPlayer4','C:\LDPlayer\LDPlayer9x')) {
  if (Test-Path "$candidate\ldconsole.exe") { $LD_ROOT = $candidate; break }
}
if (-not $LD_ROOT) {
  $hit = Get-ChildItem 'C:\LDPlayer' -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'ldconsole.exe') } | Select-Object -First 1
  if ($hit) { $LD_ROOT = $hit.FullName }
}
if (-not $LD_ROOT) { Write-Host 'ERROR: no LDPlayer install with ldconsole.exe found under C:\LDPlayer. Set $LD_ROOT manually.'; exit 2 }

$Log = 'C:\LDPlayer\reapply-log.txt'
function Log($m){
  $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m"
  Add-Content -Path $Log -Value $line -Encoding ASCII
  if (-not $Silent) { Write-Host $line }
}
Log "using install root: $LD_ROOT"
$LD_PACKAGE = "$LD_ROOT\..\ldmutiplayer"
if (-not (Test-Path $LD_PACKAGE)) { $LD_PACKAGE = $null }

# --- self-elevate if needed ---
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p  = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Log 'not elevated; relaunching as administrator...'
  $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  if ($Silent) { $argList += ' -Silent' }
  if ($Instance -ne 0) { $argList += " -Instance $Instance" }
  if ($KeepPromoSkins) { $argList += ' -KeepPromoSkins' }
  Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
  exit
}

Log '=== reapply-debloat start (v1.2.0) ==='

# --- 0) egress rules: PRE-SEEDED before vaulting ---
# Rules are created even when the target file is absent. A later update that
# restores a bloat binary is therefore fenced before the next sweep runs.
$rules = [ordered]@{
  'LDPlayerBlock-ldplayerpartner'   = "$LD_ROOT\ldplayerpartner.exe"
  'LDPlayerBlock-ldplayerpartner2'  = "$LD_ROOT\ldplayerpartner2.exe"
  'LDPlayerBlock-dnrepairer'        = "$LD_ROOT\dnrepairer.exe"
  'LDPlayerBlock-bugreport'         = "$LD_ROOT\bugreport.exe"
  'LDPlayerBlock-ldplayerserviceEN' = "$LD_ROOT\ldplayerserviceEN.exe"
  'LDPlayerBlock-ldupload'          = "$LD_ROOT\upload\ldupload.exe"
}
if ($LD_PACKAGE) { $rules['LDPlayerBlock-bugreport-manager'] = "$LD_PACKAGE\bugreport.exe" }
foreach ($name in $rules.Keys) {
  if (-not (Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue)) {
    try {
      New-NetFirewallRule -DisplayName $name -Direction Outbound -Action Block -Program $rules[$name] -Profile Any -Enabled True | Out-Null
      Log "firewall rule pre-seeded: $name"
    } catch {
      Log "firewall rule $name failed: $($_.Exception.Message)"
    }
  }
}

# IP-range egress rule for the CDN/telemetry ranges the domains resolve to.
$ipRule = 'LDPlayerBlock-ip-ranges'
if (-not (Get-NetFirewallRule -DisplayName $ipRule -ErrorAction SilentlyContinue)) {
  try {
    New-NetFirewallRule -DisplayName $ipRule -Direction Outbound -Action Block `
      -RemoteAddress @(
        '79.133.177.0-79.133.177.255',
        '163.181.56.0-163.181.56.255',
        '163.181.92.0-163.181.92.255',
        '47.74.196.235','47.74.196.239',
        '139.224.223.140','106.14.57.193',
        '139.196.27.122','106.15.125.201'
      ) -Profile Any -Enabled True | Out-Null
    Log "firewall rule pre-seeded: $ipRule"
  } catch {
    Log "firewall rule $ipRule failed: $($_.Exception.Message)"
  }
}

# --- 1) vault restored bloat ---
$vault = Join-Path 'C:\LDPlayer\vault' ("after-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$candidates = @(
  "$LD_ROOT\ldplayerpartner.exe",
  "$LD_ROOT\ldplayerpartner2.exe",
  "$LD_ROOT\bugreport.exe",
  "$LD_ROOT\dnrepairer.exe",
  "$LD_ROOT\LDPlayer_*.exe",
  "$LD_ROOT\log\ldpartner.log"
)
if ($LD_PACKAGE) { $candidates += "$LD_PACKAGE\bugreport.exe" }
foreach ($item in $candidates) {
  $parent = Split-Path $item -Parent
  $leaf   = Split-Path $item -Leaf
  if (Test-Path $parent) {
    Get-ChildItem $parent -Filter $leaf -Force -ErrorAction SilentlyContinue | ForEach-Object {
      $dest = Join-Path $vault (Split-Path $_.DirectoryName -Leaf)
      New-Item -ItemType Directory -Force -Path $dest | Out-Null
      Move-Item $_.FullName (Join-Path $dest $_.Name) -Force
      Log "vaulted: $($_.FullName)"
    }
  }
}

# --- 1b) crash-telemetry SDK re-vaulted ---
$upload = Join-Path $LD_ROOT 'upload'
if (Test-Path $upload) { Move-Item $upload (Join-Path $vault 'upload') -Force; Log 'vaulted: telemetry SDK (upload\)' }

# --- 1c) app-store intercept/ad staging feed re-vaulted ---
$appStore = $null
foreach ($cand in @("$env:USERPROFILE\Documents\XuanZhi9\Applications","$env:USERPROFILE\Documents\XuanZhi\Applications","$env:USERPROFILE\Documents\Letu\Applications")) {
  if ($cand -and (Test-Path $cand)) { $appStore = $cand; break }
}
if ($appStore) {
  foreach ($item in @('ld_launcher','cpi.data','appInfo.txt')) {
    $src = Join-Path $appStore $item
    if (Test-Path $src) {
      $dest = Join-Path $vault 'intercept'; New-Item -ItemType Directory -Force -Path $dest | Out-Null
      Move-Item $src (Join-Path $dest (Split-Path $src -Leaf)) -Force
      Log "vaulted: $src"
    }
  }
  Get-ChildItem $appStore -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[0-9a-f]{32}$' } | Move-Item -Destination (Join-Path $vault 'intercept') -Force
}

# --- 1d) recommendation/ad DB re-vaulted ---
$rec = "$LD_ROOT\vms\recommendConfigs"
if (Test-Path $rec) {
  foreach ($item in @('dir_kmps.dir','dir_jmps.dir','dir_noices.dir','dir_commons.dir','package_configs_1005','package_configs_1005.rcc')) {
    $src = Join-Path $rec $item
    if (Test-Path $src) {
      $dest = Join-Path $vault 'recommendConfigs'; New-Item -ItemType Directory -Force -Path $dest | Out-Null
      Move-Item $src (Join-Path $dest $item) -Force
      Log "vaulted: $src"
    }
  }
}

# --- 1e) promotional launcher skins re-vaulted (default_* kept) ---
if (-not $KeepPromoSkins) {
  $skins = Join-Path $LD_ROOT 'launcherskin'
  if (Test-Path $skins) {
    Get-ChildItem $skins -File -Force -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -notmatch '^default_' } |
      ForEach-Object {
        $dest = Join-Path $vault 'launcher-skins'
        New-Item -ItemType Directory -Force -Path $dest | Out-Null
        try {
          Move-Item $_.FullName (Join-Path $dest $_.Name) -Force
          Log "vaulted: $($_.FullName)"
        } catch {
          Log "skin in use, skipped: $($_.Name)"
        }
      }
  }
}

# --- 2) purge + re-seal ad cache ---
$cache = $null
foreach ($cand in @("$env:APPDATA\XuanZhi9\cache","$env:APPDATA\XuanZhi\cache","$env:APPDATA\Letu\cache")) {
  if (Test-Path $cand) { $cache = $cand; break }
}
if ($cache) {
  $pending = Get-ChildItem $cache -Force -ErrorAction SilentlyContinue
  if ($pending) {
    $cd = Join-Path $vault 'adcache'; New-Item -ItemType Directory -Force -Path $cd | Out-Null
    $pending | Move-Item -Destination $cd -Force
    Log 'ad cache contents vaulted'
  }
  icacls $cache /remove:d Everyone 2>&1 | Out-Null
  icacls $cache /deny 'Everyone:(OI)(CI)W' 2>&1 | Out-Null
  Log 'ad cache sealed'
} else { Log 'no ad cache folder found - skipping seal' }

# --- 3) re-pin update/telemetry pins (handles missing keys gracefully) ---
$cfgPath = "$LD_ROOT\vms\config\leidians.config"
if (Test-Path $cfgPath) {
  try {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    foreach ($k in @('reportPCInfoTime','adLoadtime','nextCheckupdateTime')) {
      if ($cfg.PSObject.Properties.Name -contains $k) {
        if ($k -eq 'reportPCInfoTime') { $cfg.$k = '20990101' } else { $cfg.$k = 4102444800 }
      }
    }
    if ($cfg.PSObject.Properties.Name -contains 'noiceUserRed') { $cfg.noiceUserRed = $false }
    [System.IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 5), (New-Object System.Text.ASCIIEncoding))
    Log 'leidians.config pins re-applied (present keys only)'
  } catch { Log "leidians.config patch failed: $($_.Exception.Message)" }
} else { Log 'leidians.config not found - skipping config pins' }

# --- 4) CPU back to the reference profile via official CLI ---
$TargetCpu = 3
$ldconsole = "$LD_ROOT\ldconsole.exe"
if (Test-Path $ldconsole) {
  & $ldconsole modify --index $Instance --cpu $TargetCpu 2>&1 | Out-String | ForEach-Object { Log "ldconsole: $_" }
  Log "cpu pinned: instance $Instance -> $TargetCpu vCPU"
}

# --- 5) telemetry/ad service disabled ---
foreach ($svcName in @('LDPlayerENSvr','LDPlayerENSvc','LDPlayerServiceEN')) {
  try {
    $svc = Get-Service $svcName -ErrorAction Stop
    if ($svc.Status -ne 'Stopped') { Stop-Service $svcName -Force }
    Set-Service $svcName -StartupType Disabled
    Log "$svcName stopped + disabled"
  } catch { Log "$svcName not found (ok)" }
}

# --- 6) hosts block: ensure present and current ---
$hostsPath = 'C:\Windows\System32\drivers\etc\hosts'
$hostsRaw  = Get-Content $hostsPath -Raw
$blockLines = @(
  '# LDPlayer-Debloat-Block-Begin (LDPlayer ad/telemetry endpoints)'
  '0.0.0.0 ldrescdn.com'
  '0.0.0.0 res.ldrescdn.com'
  '0.0.0.0 img.ldrescdn.com'
  '0.0.0.0 tj.ldmnq.com'
  '0.0.0.0 ad.ldmnq.com'
  '0.0.0.0 ads.ldplayer.net'
  '0.0.0.0 report.ldmnq.com'
  '0.0.0.0 alog.ldmnq.com'
  '0.0.0.0 data.ldplayer.net'
  '0.0.0.0 res.ldplayer.net'
  '0.0.0.0 apiid.ldmnq.com'
  '0.0.0.0 apien.ldmnq.com'
  '0.0.0.0 adabdapi.ldmnq.com'
  '0.0.0.0 appstore.ldmnq.com'
  '0.0.0.0 ldcdn.ldmnq.com'
  '0.0.0.0 storeen.ldmnq.com'
  '0.0.0.0 usersdk.ldmnq.com'
  '0.0.0.0 middledata.ldmnq.com'
  '0.0.0.0 middledata.ldplayer.net'
  '0.0.0.0 en.ldplayer.net'
  '0.0.0.0 ad.ldplayer.net'
  '0.0.0.0 advertise.ldplayer.net'
  '0.0.0.0 advertise.ldplayer.net.a.lahuashanbx.com'
  '0.0.0.0 encdn.ldplayer.com'
  '0.0.0.0 encdn.ldmnq.com'
  '0.0.0.0 encdn.ldmnq.com.w.alikunlun.com'
  '0.0.0.0 api.ld-space.com'
  '0.0.0.0 hmma.baidu.com'
  '0.0.0.0 openrcv.baidu.com'
  '0.0.0.0 android.bugly.qq.com'
  '0.0.0.0 ins-o9iydzqn.ias.tencent-cloud.net'
  '0.0.0.0 netease-publish-gdlgphs.w.alikunlun.com'
  '0.0.0.0 lden.oss-ap-southeast-1.aliyuncs.com'
  '0.0.0.0 p-sgsg00.kxcdn.com'
  '0.0.0.0 d19przo9d3f9zk.cloudfront.net'
  '0.0.0.0 d330if318qxsm2.cloudfront.net'
  '0.0.0.0 d3p6x1jquzbe0c.cloudfront.net'
  '0.0.0.0 dldgmpfyeblzc.cloudfront.net'
  '0.0.0.0 dn2sifz9m7tkk.cloudfront.net'
  '0.0.0.0 de2pmm85odupd.cloudfront.net'
  '0.0.0.0 dkf29paj6y8sk.cloudfront.net'
  '# LDPlayer-Debloat-Block-End'
)
$blockText = ($blockLines -join "`r`n")
$pattern = '(?s)# LDPlayer-Debloat-Block-Begin.*?# LDPlayer-Debloat-Block-End'
if ($hostsRaw -match $pattern) {
  $updated = [regex]::Replace($hostsRaw, $pattern, { param($m) $blockText })
  if ($updated -ne $hostsRaw) {
    [System.IO.File]::WriteAllText($hostsPath, $updated, (New-Object System.Text.ASCIIEncoding))
    ipconfig /flushdns 2>&1 | Out-Null
    Log 'hosts block updated + dns cache flushed'
  } else { Log 'hosts block already current' }
} else {
  [System.IO.File]::AppendAllText($hostsPath, "`r`n$blockText`r`n", (New-Object System.Text.ASCIIEncoding))
  ipconfig /flushdns 2>&1 | Out-Null
  Log 'hosts block applied + dns cache flushed'
}

# --- 7) in-Android state (only if the emulator is running right now) ---
$adb = "$LD_ROOT\adb.exe"
if (Test-Path $adb) {
  $out = (& $adb devices | Out-String)
  if ($out -match 'emulator-\d+\s+device') {
    Log 'adb: device attached - re-applying in-Android debloat'
    & 'C:\LDPlayer\android-refresh.ps1' | ForEach-Object { Log "  android: $_" }
    $core = 'C:\LDPlayer\android-core.ps1'
    if (Test-Path $core) { & $core | ForEach-Object { Log "  core: $_" } }
  } else { Log 'adb: emulator not attached (Android state persists in its data image)' }
}

Log '=== reapply-debloat done ==='
