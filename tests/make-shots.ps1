# 生成界面截图（全部用 tests\fake-env 里的干净测试数据；不碰真实 ~\.dsh）
# 可选 -FakeEnv <目录>：把假环境放到中性路径（用于生成可公开的截图，不暴露仓库所在目录）
param([string]$FakeEnv = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fake = if ($FakeEnv) { $FakeEnv } else { Join-Path $PSScriptRoot 'fake-env' }
$shots = Join-Path $root 'shots'
if (-not (Test-Path -LiteralPath $shots)) { New-Item -ItemType Directory -Path $shots -Force | Out-Null }

# 1) 重建假环境
& (Join-Path $PSScriptRoot 'build-fake-env.ps1') -Root $fake | Out-Null

# 2) 沙箱环境变量（让程序以为自己在另一台干净机器上）
$env:USERPROFILE = Join-Path $fake 'home'
$env:LOCALAPPDATA = Join-Path $fake 'LocalAppData'
$env:DSH_HOME = Join-Path $fake 'home\.dsh'
$env:APPDATA = Join-Path $fake 'home\AppData\Roaming'

. (Join-Path $root 'scripts\KitCore.ps1')
. (Join-Path $root 'scripts\KitUi.ps1')

$fakeExe = Join-Path $fake 'LocalAppData\Programs\DeepSeek Harness\DeepSeek Harness.exe'
$fakeHome = Join-Path $fake 'home\.dsh'
$fakeWs = Join-Path $fake 'home\Documents\deepseek-harness\default-workspace\.dsh\memory'
$fakeRescue = Join-Path $fake 'home\DSH急救包\rescue'

function Save-FormShot {
  param($Form, [string]$Name, [int]$W = 0, [int]$H = 0)
  $Form.Show()
  [System.Windows.Forms.Application]::DoEvents()
  Start-Sleep -Milliseconds 350
  [System.Windows.Forms.Application]::DoEvents()
  $w = $Form.Width; $h = $Form.Height
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $Form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $w, $h)))
  $out = Join-Path $shots $Name
  $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  $Form.Close()
  $Form.Dispose()
  [System.Windows.Forms.Application]::DoEvents()
  Write-Output ("SHOT " + $Name + " " + (Get-Item $out).Length + " bytes " + $w + "x" + $h)
}

# ---------- 03 主界面：未绑定（三键灰） ----------
Remove-KitBinding
Write-KitState @{}
$f = New-KitMainForm -NoAutoWizard
Save-FormShot $f '03-main-unbound.png' 900 692

# ---------- 01 绑定向导：自动探测成功 ----------
$ss = Get-SessionStats $fakeHome
$probeOk = [pscustomobject]@{
  exePath = $fakeExe; version = (Get-DshVersion $fakeExe); dshHome = $fakeHome; wsDsh = $fakeWs
  setupCache = ''; sessionCount = $ss.count; latestSession = $ss.latest; found = $true; note = ''
}
$w = New-KitWizardForm -Probe $probeOk -Binding $null
Save-FormShot $w '01-wizard-found.png' 820 600

# ---------- 02 绑定向导：探测不到 → 手动选择 ----------
$probeBad = [pscustomobject]@{
  exePath = ''; version = ''; dshHome = ''; wsDsh = ''; setupCache = ''
  sessionCount = 0; latestSession = $null; found = $false
  note = '没有找到 DeepSeek Harness.exe（进程 / 默认安装目录 / 注册表 / 开始菜单都没找到）'
}
$w2 = New-KitWizardForm -Probe $probeBad -Binding $null
Save-FormShot $w2 '02-wizard-notfound.png' 820 600

# ---------- 绑定（用假环境）并抢救 ----------
$b = New-KitBinding -ExePath $fakeExe -DshHome $fakeHome -WsDsh $fakeWs -SetupCache '' -RescueDir $fakeRescue
Write-KitBinding -Binding $b
$r = Invoke-KitRescue -Binding $b
if (-not $r.ok) { throw ('rescue failed: ' + $r.error) }

# ---------- 04 主界面：已绑定 + 抢救完成（三键全亮） ----------
$f4 = New-KitMainForm -NoAutoWizard
Save-FormShot $f4 '04-main-bound-ready.png' 900 692

# ---------- 05 主界面：抢救后数据又变了 → ② 灰掉并给原因 ----------
$sessFile = Join-Path $fakeHome 'sessions\session-a\messages.jsonl'
$orig = (Get-Item -LiteralPath $sessFile).LastWriteTime
(Get-Item -LiteralPath $sessFile).LastWriteTime = (Get-Date).AddSeconds(5)
$f5 = New-KitMainForm -NoAutoWizard
Save-FormShot $f5 '05-main-cleargray.png' 900 692
(Get-Item -LiteralPath $sessFile).LastWriteTime = $orig

# ---------- 06 还魂确认框 ----------
$d6 = New-KitRestoreDialog -Binding $b -ZipPath $r.zipPath -DisableIm $false -SkipReinstall $false -StartDsh $true
Save-FormShot $d6 '06-restore-confirm.png' 700 520

# ---------- 07 帮助 / 关于 ----------
$h7 = New-KitHelpDialog
Save-FormShot $h7 '07-help.png' 660 520

# ---------- 08 主界面：已清除隔离（① ② 灰，③ 亮） ----------
$q = Invoke-KitClear -Binding $b
$f8 = New-KitMainForm -NoAutoWizard
Save-FormShot $f8 '08-main-after-clear.png' 900 692

# ---------- 09 绑定向导：绑定失效（预填旧值） ----------
$b9 = Read-KitBinding
$w9 = New-KitWizardForm -Probe $probeOk -Binding $b9
Save-FormShot $w9 '09-wizard-rebind.png' 820 600

Write-Output 'SHOTS-DONE'
