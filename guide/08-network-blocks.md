# 08 — Hosts + firewall blocks

## Objective

Three independent egress layers: a marked hosts fence for known domains, program-scoped firewall rules that survive domain rotation, and one IP-range rule for the CDN/telemetry ranges the domains resolve to.

## Layer A — hosts fence (41 entries)

```powershell
$hosts = 'C:\Windows\System32\drivers\etc\hosts'
if (-not ((Get-Content $hosts -Raw) -match 'LDPlayer-Debloat-Block-Begin')) {
  $block = @'

# LDPlayer-Debloat-Block-Begin (LDPlayer ad/telemetry endpoints)
0.0.0.0 ldrescdn.com
0.0.0.0 res.ldrescdn.com
0.0.0.0 img.ldrescdn.com
0.0.0.0 tj.ldmnq.com
0.0.0.0 ad.ldmnq.com
0.0.0.0 ads.ldplayer.net
0.0.0.0 report.ldmnq.com
0.0.0.0 alog.ldmnq.com
0.0.0.0 data.ldplayer.net
0.0.0.0 res.ldplayer.net
0.0.0.0 apiid.ldmnq.com
0.0.0.0 apien.ldmnq.com
0.0.0.0 adabdapi.ldmnq.com
0.0.0.0 appstore.ldmnq.com
0.0.0.0 ldcdn.ldmnq.com
0.0.0.0 storeen.ldmnq.com
0.0.0.0 usersdk.ldmnq.com
0.0.0.0 middledata.ldmnq.com
0.0.0.0 middledata.ldplayer.net
0.0.0.0 en.ldplayer.net
0.0.0.0 ad.ldplayer.net
0.0.0.0 advertise.ldplayer.net
0.0.0.0 advertise.ldplayer.net.a.lahuashanbx.com
0.0.0.0 encdn.ldplayer.com
0.0.0.0 encdn.ldmnq.com
0.0.0.0 encdn.ldmnq.com.w.alikunlun.com
0.0.0.0 api.ld-space.com
0.0.0.0 hmma.baidu.com
0.0.0.0 openrcv.baidu.com
0.0.0.0 android.bugly.qq.com
0.0.0.0 ins-o9iydzqn.ias.tencent-cloud.net
0.0.0.0 netease-publish-gdlgphs.w.alikunlun.com
0.0.0.0 lden.oss-ap-southeast-1.aliyuncs.com
0.0.0.0 p-sgsg00.kxcdn.com
0.0.0.0 d19przo9d3f9zk.cloudfront.net
0.0.0.0 d330if318qxsm2.cloudfront.net
0.0.0.0 d3p6x1jquzbe0c.cloudfront.net
0.0.0.0 dldgmpfyeblzc.cloudfront.net
0.0.0.0 dn2sifz9m7tkk.cloudfront.net
0.0.0.0 de2pmm85odupd.cloudfront.net
0.0.0.0 dkf29paj6y8sk.cloudfront.net
# LDPlayer-Debloat-Block-End
'@
  [IO.File]::AppendAllText($hosts, $block, (New-Object Text.ASCIIEncoding))
  ipconfig /flushdns | Out-Null
}
```

Nothing outside the fences is modified. The master script owns the same list and rewrites the marked block in place when the list changes, so an older 10-entry fence upgrades on the next `reapply-debloat.ps1` run.

## Layer B — program firewall rules

```powershell
$LD = 'C:\LDPlayer\LDPlayer9'
$rules = @{
  'LDPlayerBlock-ldplayerpartner'   = "$LD\ldplayerpartner.exe"
  'LDPlayerBlock-ldplayerpartner2'  = "$LD\ldplayerpartner2.exe"
  'LDPlayerBlock-dnrepairer'        = "$LD\dnrepairer.exe"
  'LDPlayerBlock-bugreport'         = "$LD\bugreport.exe"
  'LDPlayerBlock-ldplayerserviceEN' = "$LD\ldplayerserviceEN.exe"
  'LDPlayerBlock-ldupload'          = "$LD\upload\ldupload.exe"
  'LDPlayerBlock-bugreport-manager' = "C:\LDPlayer\ldmutiplayer\bugreport.exe"
}
foreach ($name in $rules.Keys) {
  if (-not (Get-NetFirewallRule -DisplayName $name -EA SilentlyContinue)) {
    New-NetFirewallRule -DisplayName $name -Direction Outbound -Action Block -Program $rules[$name] -Profile Any -Enabled True | Out-Null
  }
}
```

Rules are pre-seeded before the vault step, even when the target file is absent. Windows accepts a rule for a missing `-Program` path; the rule is inert until an update restores the file, at which point egress is already fenced.

## Layer C — IP-range rule

```powershell
New-NetFirewallRule -DisplayName 'LDPlayerBlock-ip-ranges' -Direction Outbound -Action Block `
  -RemoteAddress @(
    '79.133.177.0-79.133.177.255',
    '163.181.56.0-163.181.56.255',
    '163.181.92.0-163.181.92.255',
    '47.74.196.235','47.74.196.239',
    '139.224.223.140','106.14.57.193',
    '139.196.27.122','106.15.125.201'
  ) -Profile Any -Enabled True | Out-Null
```

`reapply-debloat.ps1` creates this rule once; it is idempotent by display name.

## Verify

```powershell
Get-Content 'C:\Windows\System32\drivers\etc\hosts' -Raw |
  Select-String 'LDPlayer-Debloat-Block-Begin|LDPlayer-Debloat-Block-End'
(Get-Content 'C:\Windows\System32\drivers\etc\hosts' | Select-String '^0\.0\.0\.0').Count   # 41
Get-NetFirewallRule -DisplayName 'LDPlayerBlock-*' |
  Select-Object DisplayName, Enabled, Direction, Action
```

## Interaction with the offline repair

The hosts fence blocks LDPlayer's CDN. An online repair cannot fetch payloads until the fence is lifted: edit the marked block out, repair, then re-run `reapply-debloat.ps1` to restore it.

## Failure modes

| Symptom | Fix |
|---|---|
| Access denied writing hosts | Run elevated |
| Duplicate fences | Only one block is allowed — remove extras manually |
| Rule points at a vaulted file | Expected; rule becomes inert until the file is restored |
| An app breaks after the IP rule | Remove `LDPlayerBlock-ip-ranges`; the domain fence and program rules stay |

**Next:** [09 — Deep sweep](09-deep-sweep.md)
