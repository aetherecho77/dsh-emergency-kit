# 生成「干净测试数据」假环境（仅用于测试与截图；全部是假名字 / 假会话，不碰真实 ~\.dsh）
# 目录：tests\fake-env\home（= USERPROFILE）、tests\fake-env\LocalAppData（= LOCALAPPDATA）
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Join-Path $PSScriptRoot 'fake-env' }

if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
$homeDir = Join-Path $Root 'home'
$la = Join-Path $Root 'LocalAppData'
$dsh = Join-Path $homeDir '.dsh'
$ws = Join-Path $homeDir 'Documents\deepseek-harness\default-workspace\.dsh\memory'
$prog = Join-Path $la 'Programs\DeepSeek Harness'
$rescue = Join-Path $homeDir 'DSH急救包\rescue'

foreach ($d in @($homeDir, $la, $dsh, $ws, $prog, $rescue)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }

function Write-Utf8([string]$Path, [string]$Text) {
  $dir = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

# ---- 假 DSH 程序（拿系统自带小 exe 改名：ping 可常驻，用于模拟「DSH 在运行」） ----
$fakeExe = Join-Path $prog 'DeepSeek Harness.exe'
Copy-Item -LiteralPath "$env:SystemRoot\System32\ping.exe" -Destination $fakeExe -Force

# ---- 假 ~\.dsh 数据 ----
Write-Utf8 (Join-Path $dsh 'sessions\session-a\messages.jsonl') "{`"role`":`"user`",`"text`":`"测试会话 A：帮我把周报整理成三条`"}`n{`"role`":`"assistant`",`"text`":`"好的，这是整理结果（示例数据）`"}`n"
Write-Utf8 (Join-Path $dsh 'sessions\session-b\messages.jsonl') "{`"role`":`"user`",`"text`":`"测试会话 B：记账表模板`"}`n"
Write-Utf8 (Join-Path $dsh 'sessions\session-c\messages.jsonl') "{`"role`":`"user`",`"text`":`"测试会话 C：读书笔记`"}`n"
Write-Utf8 (Join-Path $dsh 'memory\memory-001.md') "# 记忆条目 001（示例）`n- 用户喜欢简洁的回答`n"
Write-Utf8 (Join-Path $dsh 'memory\memory-002.md') "# 记忆条目 002（示例）`n- 每周五整理周报`n"
Write-Utf8 (Join-Path $dsh 'storages\store.json') "{`"theme`":`"dark`",`"demo`":true}`n"
Write-Utf8 (Join-Path $dsh 'skills\demo-skill\SKILL.md') "# 示例技能`n仅用于测试。`n"
Write-Utf8 (Join-Path $dsh 'AGENTS.md') "# AGENTS（示例）`n这是测试用的假 AGENTS.md。`n"
Write-Utf8 (Join-Path $dsh '.credentials.yaml') "# 示例占位文件（不是真实凭据）`ndemo: placeholder`n"
Write-Utf8 (Join-Path $dsh '.anonymous-user-id') "test-anon-id-0000`n"
Write-Utf8 (Join-Path $dsh 'dsh-expression.json') "{`"mood`":`"calm`"}`n"
Write-Utf8 (Join-Path $dsh 'bot\config.json') "{`"enabled`":false}`n"
Write-Utf8 (Join-Path $dsh 'group-chat\rooms.json') "{`"rooms`":[]}`n"
Write-Utf8 (Join-Path $dsh 'image-gen\settings.json') "{`"demo`":true}`n"
Write-Utf8 (Join-Path $dsh 'marketplace\index.json') "{`"items`":[]}`n"

# profiles\desktop：配置 + node_modules（还原后必需依赖）+ created-plugins
Write-Utf8 (Join-Path $dsh 'profiles\desktop\package.json') "{`"name`":`"desktop-profile`",`"private`":true,`"dependencies`":{`"demo-plugin`":`"1.0.0`"}}`n"
Write-Utf8 (Join-Path $dsh 'profiles\desktop\cordis.patch.yml') "# 示例补丁配置`npatch: []`n"
Write-Utf8 (Join-Path $dsh 'profiles\desktop\node_modules\demo-plugin\index.js') "module.exports = { name: 'demo-plugin' };`n"
Write-Utf8 (Join-Path $dsh 'profiles\desktop\node_modules\demo-plugin\package.json') "{`"name`":`"demo-plugin`",`"version`":`"1.0.0`"}`n"
Write-Utf8 (Join-Path $dsh 'profiles\desktop\node_modules\.bin\demo.cmd') "@echo demo`n"
Write-Utf8 (Join-Path $dsh 'profiles\desktop\created-plugins\my-plugin\index.js') "// created plugin (demo)`n"

# dsh-runtimes：还原后必需的 node.exe（假文件占位）
Write-Utf8 (Join-Path $dsh 'dsh-runtimes\dsh-primary-runtime\dependencies\node\bin\node.exe') "FAKE-NODE-EXE-FOR-TEST`n"

# integrations：IM 通道（假数据，用于测演练模式禁用）
Write-Utf8 (Join-Path $dsh 'integrations\dsh-weixin\config.json') "{`"account`":`"demo-account`",`"enabled`":true}`n"
Write-Utf8 (Join-Path $dsh 'integrations\dsh-weixin\state.json') "{`"cursor`":0}`n"
Write-Utf8 (Join-Path $dsh 'integrations\dsh-im\config.json') "{`"enabled`":true}`n"

# 工作区记忆
Write-Utf8 (Join-Path $ws 'project-notes.md') "# 项目记忆（示例）`n- 项目名：示例项目`n"
Write-Utf8 (Join-Path $ws 'todo.md') "- [ ] 示例待办`n"

# 让假会话文件有一个明确的、早于抢救时间的 mtime
$old = (Get-Date).AddHours(-2)
Get-ChildItem -LiteralPath (Join-Path $dsh 'sessions') -Recurse -File | ForEach-Object { $_.LastWriteTime = $old }
Get-ChildItem -LiteralPath $ws -Recurse -File | ForEach-Object { $_.LastWriteTime = $old }

Write-Output ("FAKE-ENV-OK " + $Root)
Write-Output ("exe version = " + [System.Diagnostics.FileVersionInfo]::GetVersionInfo($fakeExe).FileVersion)
