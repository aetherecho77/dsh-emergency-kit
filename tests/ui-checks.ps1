# =====================================================================
# DSH 急救箱 · 用户态空壳版 —— 界面层自动检查（假环境；真实表单 + 真实事件）
# 输出：tests\ui-report.json
# =====================================================================
$ErrorActionPreference = 'Stop'
$testsDir = $PSScriptRoot
$root = Split-Path -Parent $testsDir
$fake = Join-Path $testsDir 'fake-env'

& (Join-Path $testsDir 'build-fake-env.ps1') -Root $fake | Out-Null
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
$bindingPath = Join-Path $fake 'LocalAppData\DSH-Emergency-Kit\binding.json'

$script:results = New-Object System.Collections.Generic.List[object]
function Check {
  param([string]$Id, [string]$Name, [bool]$Ok, [string]$Detail = '')
  $script:results.Add([ordered]@{ id = $Id; name = $Name; ok = [bool]$Ok; detail = $Detail })
  $tag = 'FAIL'; if ($Ok) { $tag = 'PASS' }
  Write-Output ("[$tag] $Id  $Name" + $(if ($Detail) { "  :: " + $Detail } else { '' }))
}

function Find-Ctl {
  param($Root, [scriptblock]$Pred)
  $out = New-Object System.Collections.Generic.List[object]
  $q = New-Object System.Collections.Generic.Queue[object]
  $q.Enqueue($Root)
  while ($q.Count -gt 0) {
    $c = $q.Dequeue()
    foreach ($ch in $c.Controls) {
      $q.Enqueue($ch)
      try { if (& $Pred $ch) { $out.Add($ch) } } catch { }
    }
  }
  return $out
}
function Pump { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 120; [System.Windows.Forms.Application]::DoEvents() }
function Get-Btn($Form, [string]$Like) { return (Find-Ctl $Form { param($c) ($c -is [System.Windows.Forms.Button]) -and ($c.Text -like $Like) } | Select-Object -First 1) }
function Get-MainState($Form) {
  $bR = Get-Btn $Form '*抢救当前数据*'
  $bC = Get-Btn $Form '*清除当前数据*'
  $bRe = Get-Btn $Form '*借尸还魂*'
  $reasons = @(Find-Ctl $Form { param($c) ($c -is [System.Windows.Forms.Label]) -and ($c.Width -eq 276) })
  return [pscustomobject]@{ rescue = $bR.Enabled; clear = $bC.Enabled; restore = $bRe.Enabled; reasons = @($reasons | ForEach-Object { $_.Text }) }
}

Write-Output '===== DSH 急救箱 · 界面检查 ====='

# ---------- U1 未绑定：三键全灰 ----------
$f = New-KitMainForm -NoAutoWizard
$f.Show(); Pump
$st = Get-MainState $f
Check 'U1' '主界面未绑定：三键全灰 + 原因「先绑定本机 DSH」' ((-not $st.rescue) -and (-not $st.clear) -and (-not $st.restore) -and (($st.reasons -join '|') -like '*先绑定本机 DSH*')) ("rescue=$($st.rescue) clear=$($st.clear) restore=$($st.restore)")
$f.Close(); $f.Dispose(); Pump

# ---------- U2 向导：自动探测成功 → 点「用这个绑定」 ----------
$probe = [pscustomobject]@{
  exePath = $fakeExe; version = (Get-DshVersion $fakeExe); dshHome = $fakeHome; wsDsh = $fakeWs
  setupCache = ''; sessionCount = 3; latestSession = (Get-SessionStats $fakeHome).latest; found = $true; note = ''
}
$w = New-KitWizardForm -Probe $probe -Binding $null
$w.Show(); Pump
$btnBind = Get-Btn $w '用这个绑定'
$btnBind.PerformClick(); Pump
$bound = Test-Path -LiteralPath $bindingPath
Check 'U2' '绑定向导：点「用这个绑定」→ 写 binding.json，DialogResult=OK' ($bound -and ($w.DialogResult -eq [System.Windows.Forms.DialogResult]::OK)) ("bindingWritten=$bound")
$w.Dispose(); Pump

# ---------- U3 向导：手动选错 exe → 校验不通过 ----------
Remove-Item -LiteralPath $bindingPath -Force -ErrorAction SilentlyContinue
$badDir = Join-Path $fake 'bad'
New-Item -ItemType Directory -Path $badDir -Force | Out-Null
$badExe = Join-Path $badDir 'NotDeepSeek.exe'
Copy-Item -LiteralPath "$env:SystemRoot\System32\hostname.exe" -Destination $badExe -Force
$probeBad = [pscustomobject]@{
  exePath = ''; version = ''; dshHome = ''; wsDsh = ''; setupCache = ''
  sessionCount = 0; latestSession = $null; found = $false
  note = '没有找到 DeepSeek Harness.exe（进程 / 默认安装目录 / 注册表 / 开始菜单都没找到）'
}
$w2 = New-KitWizardForm -Probe $probeBad -Binding $null
$w2.Show(); Pump
$tbs = Find-Ctl $w2 { param($c) $c -is [System.Windows.Forms.TextBox] }
$tbs[0].Text = $badExe
$tbs[1].Text = $fakeHome
(Get-Btn $w2 '用这个绑定').PerformClick(); Pump
$lblErr = Find-Ctl $w2 { param($c) ($c -is [System.Windows.Forms.Label]) -and ($c.Text -like '✗*') } | Select-Object -First 1
$errText = ''
if ($lblErr) { $errText = [string]$lblErr.Text }
Check 'U3' '绑定向导：手动选错 exe → 校验不通过、红字提示、不写 binding' ((-not (Test-Path -LiteralPath $bindingPath)) -and ($errText -like '*必须是 DeepSeek Harness.exe*')) $errText
$w2.Dispose(); Pump

# ---------- U4 绑定后主界面：① 亮，② ③ 灰 ----------
$b = New-KitBinding -ExePath $fakeExe -DshHome $fakeHome -WsDsh $fakeWs -SetupCache '' -RescueDir $fakeRescue
Write-KitBinding -Binding $b
$f2 = New-KitMainForm -NoAutoWizard
$f2.Show(); Pump
$st = Get-MainState $f2
Check 'U4' '绑定后主界面：① 亮；② 灰（还没有抢救包）；③ 灰（还没有救援包）' ($st.rescue -and (-not $st.clear) -and (-not $st.restore)) ("rescue=$($st.rescue) clear=$($st.clear) restore=$($st.restore)")
$f2.Close(); $f2.Dispose(); Pump

# ---------- U5 抢救后：三键全亮 ----------
$res = Invoke-KitRescue -Binding $b
$f3 = New-KitMainForm -NoAutoWizard
$f3.Show(); Pump
$st = Get-MainState $f3
Check 'U5' '抢救完成后主界面：三键全亮（② 四条件齐）' ($res.ok -and $st.rescue -and $st.clear -and $st.restore) ("rescue=$($st.rescue) clear=$($st.clear) restore=$($st.restore)")
$f3.Close(); $f3.Dispose(); Pump

# ---------- U6 抢救后数据又变：② 灰 + 原因 ----------
$sessFile = Join-Path $fakeHome 'sessions\session-a\messages.jsonl'
$orig = (Get-Item -LiteralPath $sessFile).LastWriteTime
(Get-Item -LiteralPath $sessFile).LastWriteTime = (Get-Date).AddSeconds(5)
$f4 = New-KitMainForm -NoAutoWizard
$f4.Show(); Pump
$st = Get-MainState $f4
$clearReason = ''
if ($st.reasons.Count -ge 2) { $clearReason = [string]$st.reasons[1] }
Check 'U6' '抢救后数据又变：② 灰掉，旁边原因写「数据又变了，请重新点 ① 抢救」' ((-not $st.clear) -and $st.rescue -and ($clearReason -like '*数据又变了*')) $clearReason
$f4.Close(); $f4.Dispose(); Pump
(Get-Item -LiteralPath $sessFile).LastWriteTime = $orig

# ---------- U7 清除后：① ② 灰，③ 亮 ----------
$q = Invoke-KitClear -Binding $b
$f5 = New-KitMainForm -NoAutoWizard
$f5.Show(); Pump
$st = Get-MainState $f5
Check 'U7' '清除后主界面：① ② 灰，③ 亮（等待还魂）' ((-not $st.rescue) -and (-not $st.clear) -and $st.restore) ("rescue=$($st.rescue) clear=$($st.clear) restore=$($st.restore)")
$f5.Close(); $f5.Dispose(); Pump

# ---------- U8 还魂确认框：选项联动 + 返回选项 ----------
$zip = Find-KitLatestZip $fakeRescue
$d = New-KitRestoreDialog -Binding $b -ZipPath $zip -DisableIm $false -SkipReinstall $false -StartDsh $true
$d.Show(); Pump
$chks = @(Find-Ctl $d { param($c) $c -is [System.Windows.Forms.CheckBox] })
$chkDrill = $chks | Where-Object { $_.Text -like '*演练还魂*' } | Select-Object -First 1
$chkSkip = $chks | Where-Object { $_.Text -like '*跳过重装*' } | Select-Object -First 1
$chkStart = $chks | Where-Object { $_.Text -like '*启动 DSH*' } | Select-Object -First 1
$chkSkip.Checked = $true; Pump
$linked = (-not $chkStart.Enabled) -and (-not $chkStart.Checked)
$chkSkip.Checked = $false; Pump
$restored = $chkStart.Enabled
$chkStart.Checked = $true; Pump
$chkDrill.Checked = $true; Pump
(Get-Btn $d '开始还魂').PerformClick(); Pump
$tag = $d.Tag
Check 'U8' '还魂确认框：勾「跳过重装」→「启动 DSH」自动禁用；取消后可恢复；点「开始还魂」返回选项' ($linked -and $restored -and $tag -and (-not $tag.skipReinstall) -and $tag.disableIm -and $tag.startDsh -and ($d.DialogResult -eq [System.Windows.Forms.DialogResult]::OK)) ("linked=$linked restored=$restored skip=$($tag.skipReinstall) drill=$($tag.disableIm) start=$($tag.startDsh)")
$d.Dispose(); Pump

# ---------- U9 帮助 / 关于 ----------
$h = New-KitHelpDialog
$h.Show(); Pump
$hasUnofficial = @(Find-Ctl $h { param($c) ($c -is [System.Windows.Forms.Label]) -and ($c.Text -like '*非官方工具*') -and ($c.Text -like '*改名隔离*') -and ($c.Text -like '*演练模式*') }).Count -gt 0
Check 'U9' '帮助 / 关于：写明「非官方工具」「改名不删」「演练模式」' $hasUnofficial
$h.Dispose(); Pump

# ---------- U10 绑定失效：主界面三键灰 + 提示重新绑定 ----------
$bBad = [System.IO.File]::ReadAllText($bindingPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$bBad.dshHome = 'C:\NoSuchDir\.dsh'
[System.IO.File]::WriteAllText($bindingPath, ($bBad | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
$f6 = New-KitMainForm -NoAutoWizard
$f6.Show(); Pump
$st = Get-MainState $f6
$bindLbl = Find-Ctl $f6 { param($c) ($c -is [System.Windows.Forms.Label]) -and ($c.Text -like '●*') } | Select-Object -First 1
$txt = ''
if ($bindLbl) { $txt = [string]$bindLbl.Text }
Check 'U10' '绑定失效：启动时三键灰 + 提示「绑定已失效…请点重新绑定」' ((-not $st.rescue) -and (-not $st.clear) -and (-not $st.restore) -and ($txt -like '*绑定已失效*')) $txt
$f6.Close(); $f6.Dispose(); Pump

# ---------- 汇总 ----------
$passed = @($script:results | Where-Object { $_.ok }).Count
$total = $script:results.Count
$report = [ordered]@{ ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'); total = $total; passed = $passed; failed = $total - $passed; results = $script:results }
[System.IO.File]::WriteAllText((Join-Path $testsDir 'ui-report.json'), ($report | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
Write-Output ('UI-SUMMARY ' + $passed + '/' + $total + ' passed')
if ($passed -lt $total) { exit 1 }
exit 0
