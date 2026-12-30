# =====================================================================
# 去敏自检：解包 dist zip，对全部条目逐字节 grep 黑名单字样
# 输出：tests\grep-report.json + 控制台 [PASS]/[FAIL]
#
# 黑名单 = 这里的内置通用模式 +（可选）本机私有模式文件
#   tests\grep-patterns.local.txt —— 每行一个模式，# 开头为注释；已被 .gitignore 忽略。
#   公开仓库不提交私有模式（避免把本机路径 / 账号名带进 GitHub）。
# =====================================================================
param([string]$ZipPath = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$testsDir = $PSScriptRoot
$root = Split-Path -Parent $testsDir
$zip = if ($ZipPath) { $ZipPath } else { Join-Path $root 'dist\DSH急救箱-用户态-v0.1.zip' }
if (-not (Test-Path -LiteralPath $zip)) { throw "找不到发布包：$zip（先跑 scripts\build-dist.ps1）" }

# ---------- 通用模式（可公开） ----------
$patterns = New-Object System.Collections.Generic.List[string]
foreach ($p in @(
  'C:\ProgramData\dsh-maintenance',
  'dsh-maintenance',
  '192.168.',
  '127.0.0.1',
  'session-',
  'sk-',
  $env:COMPUTERNAME,
  $env:USERNAME
)) {
  if ($p -and ([string]$p).Trim().Length -gt 0) { $patterns.Add([string]$p) }
}

# ---------- 本机私有模式（不入库） ----------
$localFile = Join-Path $testsDir 'grep-patterns.local.txt'
$localCount = 0
if (Test-Path -LiteralPath $localFile) {
  foreach ($line in (Get-Content -LiteralPath $localFile -Encoding UTF8)) {
    $t = $line.Trim()
    if ($t.Length -eq 0 -or $t.StartsWith('#')) { continue }
    if (-not $patterns.Contains($t)) { $patterns.Add($t); $localCount++ }
  }
}

$cleanPatterns = @($patterns | Where-Object { $_ -and ([string]$_).Trim().Length -gt 0 } | Select-Object -Unique)

$hits = New-Object System.Collections.Generic.List[object]
$entries = New-Object System.Collections.Generic.List[string]
$za = [System.IO.Compression.ZipFile]::OpenRead($zip)
try {
  foreach ($en in $za.Entries) {
    $entries.Add($en.FullName)
    $ms = New-Object System.IO.MemoryStream
    $s = $en.Open()
    try { $s.CopyTo($ms) } finally { $s.Dispose() }
    $bytes = $ms.ToArray()
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    foreach ($p in $cleanPatterns) {
      if ($en.FullName.IndexOf($p, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        $hits.Add([ordered]@{ entry = $en.FullName; pattern = $p; where = 'entry-name' })
      }
      if ($text.IndexOf($p, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        $hits.Add([ordered]@{ entry = $en.FullName; pattern = $p; where = 'content' })
      }
    }
  }
} finally { $za.Dispose() }

# 结构检查：空壳应只有启动器 + 脚本 + README，不应含绑定 / 状态 / 数据 / 救援包
$mustHave = @(
  'DSH急救箱/DSH急救箱.cmd',
  'DSH急救箱/README.md',
  'DSH急救箱/scripts/Kit.ps1',
  'DSH急救箱/scripts/KitCore.ps1',
  'DSH急救箱/scripts/KitUi.ps1'
)
$missing = @($mustHave | Where-Object { $entries -notcontains $_ })
$forbiddenEntries = @($entries | Where-Object { $_ -match '(?i)(binding\.json|state\.json|rescue-ok\.json|\.dsh/|sessions/|\.zip$|\.credentials|node_modules)' })

$ok = ($hits.Count -eq 0) -and ($missing.Count -eq 0) -and ($forbiddenEntries.Count -eq 0)
$report = [ordered]@{
  ts                  = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  zip                 = (Split-Path -Leaf $zip)
  zipBytes            = (Get-Item -LiteralPath $zip).Length
  entries             = $entries.Count
  entryList           = @($entries.ToArray())
  patternCount        = $cleanPatterns.Count
  localPatternsLoaded = $localCount
  hits                = @($hits.ToArray())
  missing             = @($missing)
  forbiddenEntries    = @($forbiddenEntries)
  ok                  = $ok
}
[System.IO.File]::WriteAllText((Join-Path $testsDir 'grep-report.json'), ($report | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))

Write-Output '===== 去敏 grep 自检 ====='
Write-Output ('zip: ' + $zip + '  entries=' + $entries.Count)
Write-Output ('patterns: ' + $cleanPatterns.Count + ' 条（通用 ' + ($cleanPatterns.Count - $localCount) + ' + 本机私有 ' + $localCount + '）')
if ($hits.Count -gt 0) { foreach ($h in $hits) { Write-Output ("  HIT " + $h.entry + " :: " + $h.pattern + " (" + $h.where + ")") } } else { Write-Output '  hits: 0（黑名单字样一个都没出现）' }
if ($missing.Count -gt 0) { Write-Output ('  MISSING: ' + ($missing -join ', ')) } else { Write-Output '  must-have entries: all present' }
if ($forbiddenEntries.Count -gt 0) { Write-Output ('  FORBIDDEN ENTRIES: ' + ($forbiddenEntries -join ', ')) } else { Write-Output '  forbidden entries (binding/state/data/zip): 0' }
Write-Output ('GREP-RESULT ' + $(if ($ok) { 'PASS' } else { 'FAIL' }))
if (-not $ok) { exit 1 }
exit 0
