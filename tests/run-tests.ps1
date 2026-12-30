# =====================================================================
# DSH 急救箱 · 用户态空壳版 —— 自动化验收测试
# 沙箱：USERPROFILE / LOCALAPPDATA / DSH_HOME / APPDATA 全部指向 tests\fake-env
#       （绝不碰真实 ~\.dsh；唯一真实环境操作是 C1 的只读 Probe）
# 运行：powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
# 输出：tests\test-report.json + 控制台 [PASS]/[FAIL] 清单
# =====================================================================
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$testsDir = $PSScriptRoot
$root = Split-Path -Parent $testsDir
$kit = Join-Path $root 'scripts\Kit.ps1'
$fake = Join-Path $testsDir 'fake-env'
$outDir = Join-Path $testsDir '_out'
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

$fakeExe = Join-Path $fake 'LocalAppData\Programs\DeepSeek Harness\DeepSeek Harness.exe'
$fakeHome = Join-Path $fake 'home\.dsh'
$fakeWs = Join-Path $fake 'home\Documents\deepseek-harness\default-workspace\.dsh\memory'
$fakeRescue = Join-Path $fake 'home\DSH急救包\rescue'
$bindingPath = Join-Path $fake 'LocalAppData\DSH-Emergency-Kit\binding.json'
$statePath = Join-Path $fake 'LocalAppData\DSH-Emergency-Kit\state.json'
$okFile = Join-Path $fakeRescue 'rescue-ok.json'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# 真实环境变量备份（C1 只读探测用）
$realEnv = @{
  USERPROFILE  = [Environment]::GetEnvironmentVariable('USERPROFILE', 'Process')
  LOCALAPPDATA = [Environment]::GetEnvironmentVariable('LOCALAPPDATA', 'Process')
  APPDATA      = [Environment]::GetEnvironmentVariable('APPDATA', 'Process')
  DSH_HOME     = [Environment]::GetEnvironmentVariable('DSH_HOME', 'Process')
}

$script:results = New-Object System.Collections.Generic.List[object]

function Check {
  param([string]$Id, [string]$Name, [bool]$Ok, [string]$Detail = '')
  $r = [ordered]@{ id = $Id; name = $Name; ok = [bool]$Ok; detail = $Detail }
  $script:results.Add($r)
  $tag = 'FAIL'; if ($Ok) { $tag = 'PASS' }
  Write-Output ("[$tag] $Id  $Name" + $(if ($Detail) { "  :: " + $Detail } else { '' }))
}

function Set-SandboxEnv {
  $env:USERPROFILE = Join-Path $fake 'home'
  $env:LOCALAPPDATA = Join-Path $fake 'LocalAppData'
  $env:DSH_HOME = Join-Path $fake 'home\.dsh'
  $env:APPDATA = Join-Path $fake 'home\AppData\Roaming'
}

function Set-RealEnv {
  foreach ($k in @('USERPROFILE', 'LOCALAPPDATA', 'APPDATA', 'DSH_HOME')) {
    [Environment]::SetEnvironmentVariable($k, $realEnv[$k], 'Process')
  }
}

function Invoke-Kit {
  param([string[]]$ArgList, [switch]$RealEnv)
  if ($RealEnv) { Set-RealEnv } else { Set-SandboxEnv }
  $outFile = Join-Path $outDir ('r-' + [guid]::NewGuid().ToString('N') + '.json')
  $all = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $kit) + $ArgList + @('-OutFile', $outFile)
  & powershell.exe @all 2>$null | Out-Null
  $code = $LASTEXITCODE
  Set-SandboxEnv
  $j = $null
  if (Test-Path -LiteralPath $outFile) {
    try { $j = [System.IO.File]::ReadAllText($outFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } catch { }
  }
  return [pscustomobject]@{ code = $code; j = $j }
}

function Read-BindingJson {
  return ([System.IO.File]::ReadAllText($bindingPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json)
}

function Write-BindingJson {
  param($B)
  [System.IO.File]::WriteAllText($bindingPath, ($B | ConvertTo-Json -Depth 4), $utf8NoBom)
}

function Start-FakeDsh {
  $p = Start-Process -FilePath $fakeExe -ArgumentList @('-n', '25', '127.0.0.1') -WindowStyle Hidden -PassThru
  Start-Sleep -Milliseconds 900
  return $p
}

function Stop-FakeDsh {
  param($Proc)
  try { Stop-Process -Id $Proc.Id -Force -ErrorAction SilentlyContinue } catch { }
  Start-Sleep -Milliseconds 500
}

function New-FakeSetup {
  param([string]$Path, [string]$SourceExe)
  $dir = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  Copy-Item -LiteralPath $SourceExe -Destination $Path -Force
  $len = (Get-Item -LiteralPath $Path).Length
  $target = 6291456
  if ($len -lt $target) {
    $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Append)
    try { $pad = New-Object byte[] ($target - $len); $fs.Write($pad, 0, $pad.Length) } finally { $fs.Close() }
  }
}

Write-Output '===== DSH 急救箱 · 验收测试 ====='

# ---------- 准备：全新假环境 ----------
& (Join-Path $testsDir 'build-fake-env.ps1') -Root $fake | Out-Null
Set-SandboxEnv

# ---------- B1 未绑定 ----------
$r = Invoke-Kit @('-Action', 'Status')
Check 'B1' '未绑定状态：binding 为空、bindCheck.valid=false、原因提示先绑定' ($null -eq $r.j.binding -and -not $r.j.bindCheck.valid -and ($r.j.bindCheck.reason -like '*还没有绑定*')) ("reason=" + $r.j.bindCheck.reason)

# ---------- C1 自动探测（真实本机，只读） ----------
$r = Invoke-Kit @('-Action', 'Probe') -RealEnv
$probeReal = $r.j
$probeOk = ($probeReal.found -eq $true) -and ($probeReal.version -ne '') -and ([int]$probeReal.sessionCount -gt 0) -and ($probeReal.dshHome -ne '') -and ($probeReal.exePath -ne '')
Check 'C1' '自动探测（真实本机只读）：找到 DSH / 版本 / 数据目录 / sessions 数' $probeOk ("exe=" + $probeReal.exePath + " | ver=" + $probeReal.version + " | sessions=" + $probeReal.sessionCount + " | setupCache=" + $(if ($probeReal.setupCache) { '有' } else { '无' }))

# ---------- D 绑定校验 ----------
$badDir = Join-Path $fake 'bad'
New-Item -ItemType Directory -Path $badDir -Force | Out-Null
$badExe = Join-Path $badDir 'NotDeepSeek.exe'
Copy-Item -LiteralPath "$env:SystemRoot\System32\hostname.exe" -Destination $badExe -Force
$r = Invoke-Kit @('-Action', 'Bind', '-Exe', $badExe, '-DshHome', $fakeHome)
Check 'D1a' '绑定校验：exe 文件名不是 DeepSeek Harness.exe → 拒绝' (-not $r.j.ok -and ($r.j.error -like '*必须是 DeepSeek Harness.exe*')) $r.j.error
$r = Invoke-Kit @('-Action', 'Bind', '-Exe', (Join-Path $fake 'nope\DeepSeek Harness.exe'), '-DshHome', $fakeHome)
Check 'D1b' '绑定校验：exe 不存在 → 拒绝' (-not $r.j.ok -and ($r.j.error -like '*不存在*')) $r.j.error
$r = Invoke-Kit @('-Action', 'Bind', '-Exe', $fakeExe, '-DshHome', (Join-Path $fake 'home\AppData'))
Check 'D1c' '绑定校验：.dsh 目录里没有 sessions/memory → 拒绝' (-not $r.j.ok -and ($r.j.error -like '*sessions 或 memory*')) $r.j.error

$r = Invoke-Kit @('-Action', 'Bind', '-Exe', $fakeExe, '-DshHome', $fakeHome)
$bindingRaw = [System.IO.File]::ReadAllText($bindingPath, [System.Text.Encoding]::UTF8)
$hasSecretWord = ($bindingRaw -match '(?i)(token|secret|password|api[_-]?key|credential)')
Check 'D2a' '绑定成功：写 binding.json（schema / 版本 / 路径 / 时间），不含任何密钥字样' ($r.j.ok -and (Test-Path -LiteralPath $bindingPath) -and ([int]$r.j.binding.schema -eq 1) -and $r.j.binding.dshVersion -and $r.j.binding.boundAt -and $r.j.binding.dshExe -and $r.j.binding.dshHome -and $r.j.binding.rescueDir -and (-not $hasSecretWord)) ("ver=" + $r.j.binding.dshVersion + " | secretWord=" + $hasSecretWord)
$r = Invoke-Kit @('-Action', 'Status')
Check 'D2b' '绑定后状态：valid=true、sessions=3、无救援包时 canClear=false' ($r.j.bindCheck.valid -and -not $r.j.canClear.ok) ("canClear=" + $r.j.canClear.ok + " | " + $r.j.canClear.reason)

# ---------- E 绑定失效 ----------
$origBindingRaw = $bindingRaw
$b = Read-BindingJson; $b.dshHome = 'C:\NoSuchDir\.dsh'; Write-BindingJson $b
$r = Invoke-Kit @('-Action', 'Status')
Check 'E1' '绑定失效：数据目录被移走/改名 → valid=false + 提示重新绑定' (-not $r.j.bindCheck.valid -and ($r.j.bindCheck.reason -like '*绑定已失效*')) $r.j.bindCheck.reason
[System.IO.File]::WriteAllText($bindingPath, $origBindingRaw, $utf8NoBom)

Rename-Item -LiteralPath $fakeExe -NewName 'DeepSeek Harness.exe.moved'
$r = Invoke-Kit @('-Action', 'Status')
Check 'E2' '绑定失效：DSH 程序不见了 → valid=false' (-not $r.j.bindCheck.valid -and ($r.j.bindCheck.reason -like '*找不到 DSH 程序*')) $r.j.bindCheck.reason
Rename-Item -LiteralPath ($fakeExe + '.moved') -NewName 'DeepSeek Harness.exe'

$b = Read-BindingJson; $b.dshVersion = '0.0.0-fake'; Write-BindingJson $b
$r = Invoke-Kit @('-Action', 'Status')
Check 'E3' '绑定失效：DSH 版本变了 → valid=false + 提示版本变了' (-not $r.j.bindCheck.valid -and ($r.j.bindCheck.reason -like '*版本变了*')) $r.j.bindCheck.reason
$r = Invoke-Kit @('-Action', 'Bind', '-Exe', $fakeExe, '-DshHome', $fakeHome)

# ---------- F 抢救 ----------
$r = Invoke-Kit @('-Action', 'Rescue')
$rescue = $r.j
Check 'F1' '① 抢救：打包成功 ok=true' ($r.code -eq 0 -and $rescue.ok) ("zip=" + $rescue.zipPath)
$zipOk = ($rescue.zipPath -ne '') -and (Test-Path -LiteralPath $rescue.zipPath)
$okj = $null
if (Test-Path -LiteralPath $okFile) { $okj = [System.IO.File]::ReadAllText($okFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json }
$sha = ''
$cnt = 0
$names = @()
if ($zipOk) {
  $sha = (Get-FileHash -LiteralPath $rescue.zipPath -Algorithm SHA256).Hash.ToLower()
  $za = [System.IO.Compression.ZipFile]::OpenRead($rescue.zipPath)
  try { $names = @($za.Entries | ForEach-Object { $_.FullName }); $cnt = $za.Entries.Count } finally { $za.Dispose() }
}
$okJsonGood = ($okj -and $okj.ok -and $okj.ts -and ($okj.zip -eq $rescue.zipPath) -and ([long]$okj.bytes -eq (Get-Item -LiteralPath $rescue.zipPath).Length) -and ([int]$okj.entries -eq $cnt) -and ($okj.sha256 -eq $sha))
Check 'F2' '① 抢救：rescue-ok.json 字段齐（ts/zip/bytes/entries/sha256）且与 zip 实测一致' $okJsonGood ("entries=$cnt | bytes=" + $okj.bytes + " | sha=" + $sha.Substring(0, 12))
$hasNode = ($names -contains 'user-dsh/dsh-runtimes/dsh-primary-runtime/dependencies/node/bin/node.exe')
$hasNm = (@($names | Where-Object { $_ -like 'user-dsh/profiles/desktop/node_modules/*' }).Count -gt 0)
$hasWs = (@($names | Where-Object { $_ -like 'workspace-dsh/memory/*' }).Count -gt 0)
$hasCore = (@($names | Where-Object { $_ -like 'user-dsh/sessions/*' }).Count -gt 0) -and (@($names | Where-Object { $_ -like 'user-dsh/memory/*' }).Count -gt 0) -and ($names -contains 'user-dsh/AGENTS.md') -and ($names -contains 'user-dsh/.credentials.yaml')
Check 'F3' '① 抢救：包内含核心数据 + 还原必需依赖（node.exe / node_modules / workspace-dsh\memory）' ($hasNode -and $hasNm -and $hasWs -and $hasCore) ("node=$hasNode nm=$hasNm ws=$hasWs core=$hasCore")
$r = Invoke-Kit @('-Action', 'Status')
Check 'F4' '抢救后状态：rescue.ok=true，canClear 四条件全过' ($r.j.rescue.ok -and $r.j.canClear.ok -and (@($r.j.canClear.checks | Where-Object { $_.ok }).Count -eq 4)) ("ageMin=" + $r.j.rescue.ageMin)

# ---------- G 清除四条件逐条 ----------
$okRaw = [System.IO.File]::ReadAllText($okFile, [System.Text.Encoding]::UTF8)

# G1 条件1：缺 rescue-ok.json
Remove-Item -LiteralPath $okFile -Force
$r = Invoke-Kit @('-Action', 'Status')
Check 'G1' '② 条件1（缺 rescue-ok.json）→ canClear=false，原因明确' (-not $r.j.canClear.ok -and ($r.j.canClear.reason -like '*还没有抢救包*')) $r.j.canClear.reason
[System.IO.File]::WriteAllText($okFile, $okRaw, $utf8NoBom)

# G2 条件1：条目数对不上（包损坏）
$tmp = $okRaw | ConvertFrom-Json; $tmp.entries = [int]$tmp.entries + 1
[System.IO.File]::WriteAllText($okFile, ($tmp | ConvertTo-Json), $utf8NoBom)
$r = Invoke-Kit @('-Action', 'Status')
Check 'G2' '② 条件1（rescue-ok 条目数与 zip 对不上）→ canClear=false' (-not $r.j.canClear.ok -and ($r.j.canClear.reason -like '*条目数*')) $r.j.canClear.reason
[System.IO.File]::WriteAllText($okFile, $okRaw, $utf8NoBom)

# G3 条件2：包超过 30 分钟
$tmp = $okRaw | ConvertFrom-Json; $tmp.ts = (Get-Date).AddMinutes(-40).ToString('yyyy-MM-dd HH:mm:ss.fff')
[System.IO.File]::WriteAllText($okFile, ($tmp | ConvertTo-Json), $utf8NoBom)
$r = Invoke-Kit @('-Action', 'Status')
Check 'G3' '② 条件2（包超过 30 分钟）→ canClear=false' (-not $r.j.canClear.ok -and ($r.j.canClear.reason -like '*超过 30 分钟*')) $r.j.canClear.reason
[System.IO.File]::WriteAllText($okFile, $okRaw, $utf8NoBom)

# G4 条件3：抢救后数据又变了
$sessFile = Join-Path $fakeHome 'sessions\session-a\messages.jsonl'
$origMtime = (Get-Item -LiteralPath $sessFile).LastWriteTime
(Get-Item -LiteralPath $sessFile).LastWriteTime = (Get-Date).AddSeconds(3)
$r = Invoke-Kit @('-Action', 'Status')
Check 'G4' '② 条件3（抢救后 sessions 又被写过）→ canClear=false，提示重新抢救' (-not $r.j.canClear.ok -and ($r.j.canClear.reason -like '*数据又变了*')) $r.j.canClear.reason
(Get-Item -LiteralPath $sessFile).LastWriteTime = $origMtime
$r = Invoke-Kit @('-Action', 'Status')
Check 'G4b' '② 数据恢复原样后（未再改动）→ canClear 重新变 true' ($r.j.canClear.ok) ("reason=" + $r.j.canClear.reason)

# G5 条件4：DSH 在运行
$p = Start-FakeDsh
$r = Invoke-Kit @('-Action', 'Status')
Check 'G5' '② 条件4（按绑定 exe 路径匹配到 DSH 进程在运行）→ canClear=false' ($r.j.running -and (-not $r.j.canClear.ok) -and ($r.j.canClear.reason -like '*还在运行*')) ("running=" + $r.j.running + " | " + $r.j.canClear.reason)
Stop-FakeDsh $p
$r = Invoke-Kit @('-Action', 'Status')
Check 'G5b' '② 退出 DSH 后 → running=false，canClear 变 true' ((-not $r.j.running) -and $r.j.canClear.ok)

# G6 清除
$r = Invoke-Kit @('-Action', 'Clear')
$q = [string]$r.j.quarantine
Check 'G6' '② 清除：.dsh 改名隔离成 .dsh.quarantine-*（原目录不再存在，未删除）' ($r.j.ok -and $q -and (Test-Path -LiteralPath $q) -and (-not (Test-Path -LiteralPath $fakeHome))) ("quarantine=" + $q)
$qSessions = 0
if ($q -and (Test-Path -LiteralPath $q)) { $qSessions = @(Get-ChildItem -LiteralPath (Join-Path $q 'sessions') -Recurse -File -ErrorAction SilentlyContinue).Count }
Check 'G7' '② 清除后：隔离目录里 sessions 仍是 3 个文件（只改名不删）' ($qSessions -eq 3) ("quarantine sessions=" + $qSessions)
$r = Invoke-Kit @('-Action', 'Status')
Check 'G8' '清除后状态：bindCheck valid=true 且 cleared=true（可继续 ③ 还魂）' ($r.j.bindCheck.valid -and $r.j.bindCheck.cleared) $r.j.bindCheck.reason
$r = Invoke-Kit @('-Action', 'Clear')
Check 'G9' '清除后再点清除 → 拒绝（数据目录已隔离）' (-not $r.j.ok) $r.j.error

# ---------- H 借尸还魂 ----------
$r = Invoke-Kit @('-Action', 'Restore', '-SkipReinstall', '-NoStart')
$res = $r.j
Check 'H1' '③ 还魂（跳过重装测试模式）：ok=true，sessions=3、memory=2 恢复' ($r.j.ok -and ([int]$r.j.sessionsFiles -eq 3) -and ([int]$r.j.memoryFiles -eq 2) -and (-not $r.j.reinstalled)) ("sessions=" + $r.j.sessionsFiles + " memory=" + $r.j.memoryFiles + " started=" + $r.j.started)
$h2 = (Test-Path -LiteralPath (Join-Path $fakeHome 'sessions\session-a\messages.jsonl')) -and (Test-Path -LiteralPath (Join-Path $fakeHome 'memory\memory-001.md')) -and (Test-Path -LiteralPath (Join-Path $fakeHome 'dsh-runtimes\dsh-primary-runtime\dependencies\node\bin\node.exe')) -and (Test-Path -LiteralPath (Join-Path $fakeHome 'profiles\desktop\node_modules\demo-plugin\index.js')) -and (Test-Path -LiteralPath (Join-Path $fakeHome 'integrations\dsh-weixin\config.json'))
Check 'H2' '还魂后：核心数据 + node.exe + node_modules + integrations 都在' $h2
$h3 = ($res.blankWs -ne '') -and (Test-Path -LiteralPath $res.blankWs) -and (Test-Path -LiteralPath (Join-Path $fakeWs 'project-notes.md'))
Check 'H3' '还魂后：旧工作区记忆改名 .blank-* 留底，新记忆已解回' $h3 ("blankWs=" + $res.blankWs)
$r = Invoke-Kit @('-Action', 'Status')
Check 'H4' '还魂后状态：bindCheck valid=true cleared=false，quarantine 标记已清' ($r.j.bindCheck.valid -and (-not $r.j.bindCheck.cleared) -and (-not (Test-Path -LiteralPath $statePath)))

# H5 演练模式（-DisableIm）
$r = Invoke-Kit @('-Action', 'Clear')
Check 'H5a' '再次清除（为演练模式测试）成功' ($r.j.ok) $r.j.error
$r = Invoke-Kit @('-Action', 'Restore', '-SkipReinstall', '-NoStart', '-DisableIm')
$imWeixin = Join-Path $fakeHome 'integrations\dsh-weixin.disabled-drill'
$imIm = Join-Path $fakeHome 'integrations\dsh-im.disabled-drill'
Check 'H5' '③ 还魂 + 演练模式：integrations\dsh-weixin → .disabled-drill（dsh-im 同理）' ($r.j.ok -and (Test-Path -LiteralPath $imWeixin) -and (Test-Path -LiteralPath $imIm) -and (-not (Test-Path -LiteralPath (Join-Path $fakeHome 'integrations\dsh-weixin'))) -and (@($r.j.imDisabled).Count -ge 2)) ("imDisabled=" + (@($r.j.imDisabled) -join ' ; '))

# H6 还魂时 DSH 在运行 → 拒绝
$p = Start-FakeDsh
$r = Invoke-Kit @('-Action', 'Restore', '-SkipReinstall', '-NoStart')
Check 'H6' '还魂时 DSH 在运行 → 拒绝并提示先退出' (-not $r.j.ok -and ($r.j.error -like '*还在运行*')) $r.j.error
Stop-FakeDsh $p

# H7 找不到安装包 → 明确报错、什么都没动
$r = Invoke-Kit @('-Action', 'Clear')
Check 'H7a' '再次清除成功（准备测 setup 缺失）' ($r.j.ok) $r.j.error
$r = Invoke-Kit @('-Action', 'Restore', '-NoStart')
$preDirs = @(Get-ChildItem -LiteralPath (Split-Path -Parent $fakeExe) -Filter '*.pre-restore-*' -Directory -ErrorAction SilentlyContinue).Count
Check 'H7' '③ 还魂：找不到官方安装包 → failedStep=重装程序、明确报错、旧程序与数据都没动' ((-not $r.j.ok) -and ($r.j.failedStep -eq '重装程序') -and ($r.j.error -like '*找不到与当前版本*') -and (-not (Test-Path -LiteralPath $fakeHome)) -and ($preDirs -eq 0)) ("error=" + $r.j.error.Substring(0, [Math]::Min(70, $r.j.error.Length)))

# H8 安装包版本不一致（不强制）→ 取消、什么都没动
$ver = (Read-BindingJson).dshVersion
$fakeSetupDir = Join-Path $fake 'setup-fake'
$fakeSetup = Join-Path $fakeSetupDir ("setup-$ver.exe")
$py = (Get-Command python -ErrorAction SilentlyContinue).Source
New-FakeSetup -Path $fakeSetup -SourceExe $py
$r = Invoke-Kit @('-Action', 'Restore', '-NoStart', '-Setup', $fakeSetup)
$preDirs = @(Get-ChildItem -LiteralPath (Split-Path -Parent $fakeExe) -Filter '*.pre-restore-*' -Directory -ErrorAction SilentlyContinue).Count
Check 'H8' '③ 还魂：安装包版本不一致（未强制）→ 取消，什么都没动' ((-not $r.j.ok) -and ($r.j.error -like '*版本不一致*') -and (Test-Path -LiteralPath $fakeExe) -and (-not (Test-Path -LiteralPath $fakeHome)) -and ($preDirs -eq 0)) ("error=" + $r.j.error.Substring(0, [Math]::Min(70, $r.j.error.Length)))

# H9 安装包执行失败 → 自动回滚旧程序目录
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$r = Invoke-Kit @('-Action', 'Restore', '-NoStart', '-Setup', $fakeSetup, '-Force')
$sw.Stop()
$preDirs = @(Get-ChildItem -LiteralPath (Split-Path -Parent $fakeExe) -Filter '*.pre-restore-*' -Directory -ErrorAction SilentlyContinue).Count
$failDirs = @(Get-ChildItem -LiteralPath (Split-Path -Parent $fakeExe) -Filter '*.failed-*' -Directory -ErrorAction SilentlyContinue).Count
Check 'H9' '③ 还魂：安装包执行失败 → 自动把旧程序目录改回原名并报错（数据未动）' ((-not $r.j.ok) -and ($r.j.failedStep -eq '重装程序') -and ($r.j.error -like '*重装失败*') -and ($r.j.error -like '*旧程序已改回原名*') -and (Test-Path -LiteralPath $fakeExe) -and ($preDirs -eq 0) -and (-not (Test-Path -LiteralPath $fakeHome))) ("耗时=" + [int]$sw.Elapsed.TotalSeconds + "s | failedDirs=" + $failDirs + " | error=" + $r.j.error.Substring(0, [Math]::Min(50, $r.j.error.Length)))
$r = Invoke-Kit @('-Action', 'Status')
Check 'H9b' '回滚后：绑定仍是 cleared 状态（数据还在隔离区，可再次还魂）' ($r.j.bindCheck.valid -and $r.j.bindCheck.cleared)

# H10 回滚后再用跳过重装还魂成功
$r = Invoke-Kit @('-Action', 'Restore', '-SkipReinstall', '-NoStart')
Check 'H10' '回滚后再还魂（跳过重装）成功：sessions=3 恢复' ($r.j.ok -and ([int]$r.j.sessionsFiles -eq 3)) ("sessions=" + $r.j.sessionsFiles)

# ---------- I 解除绑定 ----------
$r = Invoke-Kit @('-Action', 'Unbind')
$r2 = Invoke-Kit @('-Action', 'Status')
Check 'I1' '解除绑定：binding.json 删除，Status 回到未绑定' ($r.j.ok -and (-not (Test-Path -LiteralPath $bindingPath)) -and ($null -eq $r2.j.binding))

# ---------- 汇总 ----------
$passed = @($script:results | Where-Object { $_.ok }).Count
$total = $script:results.Count
$report = [ordered]@{
  ts      = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  total   = $total
  passed  = $passed
  failed  = $total - $passed
  results = $script:results
}
[System.IO.File]::WriteAllText((Join-Path $testsDir 'test-report.json'), ($report | ConvertTo-Json -Depth 6), $utf8NoBom)
Write-Output ('SUMMARY ' + $passed + '/' + $total + ' passed')
if ($passed -lt $total) { exit 1 }
exit 0
