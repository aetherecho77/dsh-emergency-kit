# =====================================================================
# 打包 dist\DSH急救箱-用户态-v0.1.zip（空壳：启动器 + 脚本 + README）
# 用法：powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-dist.ps1
# =====================================================================
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression

$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist '_stage'
$pkgName = 'DSH急救箱'
$pkg = Join-Path $stage $pkgName
$zip = Join-Path $dist 'DSH急救箱-用户态-v0.1.zip'

if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $pkg 'scripts') -Force | Out-Null

foreach ($f in @('Kit.ps1', 'KitCore.ps1', 'KitUi.ps1')) {
  Copy-Item -LiteralPath (Join-Path $root "scripts\$f") -Destination (Join-Path $pkg "scripts\$f") -Force
}
Copy-Item -LiteralPath (Join-Path $dist 'README.md') -Destination (Join-Path $pkg 'README.md') -Force

# 启动器（内容纯 ASCII，文件名中文；双击后隐藏控制台只出界面）
$cmd = @'
@echo off
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0scripts\Kit.ps1"
'@
[System.IO.File]::WriteAllText((Join-Path $pkg 'DSH急救箱.cmd'), ($cmd -replace "`r?`n", "`r`n") + "`r`n", [System.Text.Encoding]::ASCII)

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
$za = [System.IO.Compression.ZipFile]::Open($zip, [System.IO.Compression.ZipArchiveMode]::Create)
try {
  $baseLen = $stage.Length + 1
  foreach ($f in [System.IO.Directory]::EnumerateFiles($stage, '*', [System.IO.SearchOption]::AllDirectories)) {
    $rel = $f.Substring($baseLen).Replace('\', '/')
    [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
  }
} finally { $za.Dispose() }
Remove-Item -LiteralPath $stage -Recurse -Force

$zi = Get-Item -LiteralPath $zip
$za = [System.IO.Compression.ZipFile]::OpenRead($zip)
try { $entries = @($za.Entries | ForEach-Object { $_.FullName }) } finally { $za.Dispose() }
Write-Output ("BUILT " + $zi.FullName + " (" + $zi.Length + " bytes, " + $entries.Count + " entries)")
$entries | ForEach-Object { Write-Output ("  " + $_) }
