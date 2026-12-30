# =====================================================================
# 构建 exe 安装包：把 dist\DSH急救箱-用户态-v0.1.zip 内嵌进单文件安装器
# 依赖：Windows 自带 .NET Framework 4.x 的 csc.exe（无需额外安装）
# 产物：dist\DSH急救箱-安装包-v0.1.exe
# =====================================================================
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { $csc = 'C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $csc)) { throw '找不到 csc.exe（需要 .NET Framework 4.x）' }

$payload = Join-Path $root 'dist\DSH急救箱-用户态-v0.1.zip'
if (-not (Test-Path -LiteralPath $payload)) { throw "找不到载荷 zip：$payload（先跑 scripts\build-dist.ps1）" }
$src = Join-Path $root 'installer\Installer.cs'
$out = Join-Path $root 'dist\DSH急救箱-安装包-v0.1.exe'

& $csc /nologo /target:winexe /platform:anycpu /codepage:65001 /optimize+ "/out:$out" `
  /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll `
  "/resource:$payload,kit.payload.zip" "$src"
if ($LASTEXITCODE -ne 0) { throw "csc 编译失败 exit=$LASTEXITCODE" }

$fi = Get-Item -LiteralPath $out
$sha = (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash
Write-Output ("BUILT " + $fi.FullName + " " + $fi.Length + " bytes sha256=" + $sha)
