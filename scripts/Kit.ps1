# =====================================================================
# DSH 急救箱 · 用户态空壳版 —— 入口
# ---------------------------------------------------------------------
# 用法：
#   双击 DSH急救箱.cmd（或直接运行本脚本）→ 图形界面
#   命令行（自检 / 排障）：
#     powershell -NoProfile -ExecutionPolicy Bypass -File Kit.ps1 -Action Probe
#     ... -Action Bind -Exe <DeepSeek Harness.exe> -DshHome <.dsh>
#     ... -Action Status
#     ... -Action Rescue | Clear | Restore [-DisableIm] [-SkipReinstall] [-NoStart] [-Force] [-Zip <zip>] [-Setup <setup.exe>]
#     ... -Action Unbind
# =====================================================================
param(
  [ValidateSet('Gui', 'Probe', 'Bind', 'Unbind', 'Status', 'Rescue', 'Clear', 'Restore', 'Help')]
  [string]$Action = 'Gui',
  [string]$Exe = '',
  [string]$DshHome = '',
  [string]$WsDsh = '',
  [string]$RescueDir = '',
  [string]$Setup = '',
  [string]$Zip = '',
  [switch]$SkipReinstall,
  [switch]$DisableIm,
  [switch]$NoStart,
  [switch]$Force,
  [string]$OutFile = ''
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

. (Join-Path $PSScriptRoot 'KitCore.ps1')

function Out-Json {
  param([object]$Obj)
  $json = $Obj | ConvertTo-Json -Depth 8
  if ($OutFile) {
    $dir = Split-Path -Parent $OutFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($OutFile, $json, (New-Object System.Text.UTF8Encoding($false)))
  } else { Write-Output $json }
}

if ($Action -eq 'Help') {
  Write-Output 'DSH 急救箱（用户态空壳版）'
  Write-Output '  -Action Probe    自动探测本机 DSH（只读）'
  Write-Output '  -Action Bind     绑定本机 DSH：-Exe <DeepSeek Harness.exe> -DshHome <.dsh> [-WsDsh <memory 目录>] [-RescueDir <目录>]'
  Write-Output '  -Action Status   查看绑定 / 救援包 / 清除四条件 / 进程状态'
  Write-Output '  -Action Rescue   ① 抢救：打包并校验救援包'
  Write-Output '  -Action Clear    ② 清除：改名隔离（四条件缺一不可）'
  Write-Output '  -Action Restore  ③ 借尸还魂：[-Zip <zip>] [-Setup <setup.exe>] [-SkipReinstall] [-DisableIm] [-NoStart] [-Force]'
  Write-Output '  -Action Unbind   解除绑定（不动任何数据）'
  Write-Output '  -Action Gui      打开图形界面（默认）'
  exit 0
}

if ($Action -eq 'Probe') {
  Out-Json (Invoke-KitProbe)
  exit 0
}

if ($Action -eq 'Bind') {
  $err = Test-KitBindInput -ExePath $Exe -DshHome $DshHome
  if ($err) { Out-Json ([ordered]@{ ok = $false; error = $err }); exit 2 }
  $b = New-KitBinding -ExePath $Exe -DshHome $DshHome -WsDsh $WsDsh -SetupCache '' -RescueDir $RescueDir
  Write-KitBinding -Binding $b
  Out-Json ([ordered]@{ ok = $true; binding = $b })
  exit 0
}

if ($Action -eq 'Unbind') {
  Remove-KitBinding
  Write-KitState @{}
  Out-Json ([ordered]@{ ok = $true })
  exit 0
}

if ($Action -eq 'Status') {
  $b = Read-KitBinding
  $check = Test-KitBinding -Binding $b
  $o = [ordered]@{
    binding   = $b
    bindCheck = $check
    rescue    = $null
    canClear  = $null
    running   = $false
    latestZip = ''
  }
  if ($b) {
    $o.rescue = Get-KitRescueState ([string]$b.rescueDir)
    $o.canClear = Test-KitCanClear -Binding $b
    $o.running = Test-KitDshRunning -Binding $b
    $o.latestZip = Find-KitLatestZip ([string]$b.rescueDir)
  }
  Out-Json $o
  exit 0
}

if ($Action -eq 'Rescue') {
  $b = Read-KitBinding
  if (-not $b) { Out-Json ([ordered]@{ ok = $false; error = '还没有绑定本机 DSH' }); exit 2 }
  $r = Invoke-KitRescue -Binding $b
  Out-Json $r
  if ($r.ok) { exit 0 } else { exit 1 }
}

if ($Action -eq 'Clear') {
  $b = Read-KitBinding
  if (-not $b) { Out-Json ([ordered]@{ ok = $false; error = '还没有绑定本机 DSH' }); exit 2 }
  try {
    $target = Invoke-KitClear -Binding $b
    Out-Json ([ordered]@{ ok = $true; quarantine = $target })
    exit 0
  } catch {
    Out-Json ([ordered]@{ ok = $false; error = $_.Exception.Message })
    exit 1
  }
}

if ($Action -eq 'Restore') {
  $b = Read-KitBinding
  if (-not $b) { Out-Json ([ordered]@{ ok = $false; error = '还没有绑定本机 DSH' }); exit 2 }
  $r = Invoke-KitRestore -Binding $b -ZipPath $Zip -SetupPath $Setup -SkipReinstall:$SkipReinstall -DisableIm:$DisableIm -NoStart:$NoStart -Force:$Force
  Out-Json $r
  if ($r.ok) { exit 0 } else { exit 1 }
}

# ---------------- GUI ----------------
. (Join-Path $PSScriptRoot 'KitUi.ps1')
Show-KitApp
exit 0
