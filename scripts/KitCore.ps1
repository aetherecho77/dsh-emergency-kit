# =====================================================================
# DSH 急救箱 · 用户态空壳版 —— 核心逻辑（无界面）
# ---------------------------------------------------------------------
# 约定：
#   - 所有路径来自 binding.json 或 %USERPROFILE% / %LOCALAPPDATA% 等通用变量
#   - 不联网、不上传、无遥测；不收集密钥；不写死任何开发者本机路径
#   - 护栏：清除 = 改名隔离不删；还魂旧程序目录 / 旧数据目录都改名留底
#   - 清除四条件缺一不可：包有效 / 包 ≤30 分钟 / 抢救后数据没再动 / DSH 已退出
# =====================================================================

Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue

$script:KitAppFolder = 'DSH-Emergency-Kit'

# ---------------------------------------------------------------- 路径工具
function Get-KitUserProfile {
  if ($env:USERPROFILE) { return $env:USERPROFILE }
  return [Environment]::GetFolderPath('UserProfile')
}

function Get-KitLocalAppData {
  if ($env:LOCALAPPDATA) { return $env:LOCALAPPDATA }
  return [Environment]::GetFolderPath('LocalApplicationData')
}

function Get-KitAppDataDir { return (Join-Path (Get-KitLocalAppData) $script:KitAppFolder) }
function Get-KitBindingPath { return (Join-Path (Get-KitAppDataDir) 'binding.json') }
function Get-KitStatePath { return (Join-Path (Get-KitAppDataDir) 'state.json') }

function Get-KitFullPath {
  param([string]$Path)
  if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
  $p = $Path.Trim().Trim('"')
  try { $p = [System.IO.Path]::GetFullPath($p) } catch { }
  if ($p.Length -gt 3) { $p = $p.TrimEnd('\', '/') }
  return $p
}

function Test-KitSamePath {
  param([string]$A, [string]$B)
  if ([string]::IsNullOrWhiteSpace($A) -or [string]::IsNullOrWhiteSpace($B)) { return $false }
  $a1 = (Get-KitFullPath $A).ToLowerInvariant()
  $b1 = (Get-KitFullPath $B).ToLowerInvariant()
  return ($a1 -eq $b1)
}

# ---------------------------------------------------------------- 绑定存取
function Read-KitBinding {
  $p = Get-KitBindingPath
  if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return $null }
  try {
    $raw = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    $b = $raw | ConvertFrom-Json
    if ($b.schema -and ([int]$b.schema -ne 1)) { return $null }
    return $b
  } catch { return $null }
}

function Write-KitBinding {
  param([object]$Binding)
  $dir = Get-KitAppDataDir
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  # 只写：schema / 时间 / 版本 / 路径 —— 绝不写任何密钥或令牌
  $o = [ordered]@{
    schema     = 1
    boundAt    = [string]$Binding.boundAt
    dshVersion = [string]$Binding.dshVersion
    dshExe     = [string]$Binding.dshExe
    dshHome    = [string]$Binding.dshHome
    wsDsh      = [string]$Binding.wsDsh
    setupCache = [string]$Binding.setupCache
    rescueDir  = [string]$Binding.rescueDir
    workDir    = [string]$Binding.workDir
  }
  $json = $o | ConvertTo-Json -Depth 3
  [System.IO.File]::WriteAllText((Get-KitBindingPath), $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Remove-KitBinding {
  $p = Get-KitBindingPath
  if (Test-Path -LiteralPath $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force }
}

# ---------------------------------------------------------------- 小状态（清除隔离标记）
function Read-KitState {
  $p = Get-KitStatePath
  if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { return $null }
  try { return ([System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8) | ConvertFrom-Json) } catch { return $null }
}

function Write-KitState {
  param([hashtable]$State)
  $p = Get-KitStatePath
  if (-not $State -or -not $State.quarantinePath) {
    if (Test-Path -LiteralPath $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
    return
  }
  $dir = Get-KitAppDataDir
  if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  $o = [ordered]@{ quarantinePath = [string]$State.quarantinePath; clearedAt = [string]$State.clearedAt }
  [System.IO.File]::WriteAllText($p, ($o | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
}

# ---------------------------------------------------------------- 默认值 / 版本 / 统计
function Get-DshVersion {
  param([string]$ExePath)
  if (-not $ExePath -or -not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { return '' }
  try {
    $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExePath)
    if ($vi.FileVersion) { return ([string]$vi.FileVersion).Trim() }
    if ($vi.ProductVersion) { return ([string]$vi.ProductVersion).Trim() }
  } catch { }
  return ''
}

function Get-KitDshHomeDefault {
  if ($env:DSH_HOME) { return (Get-KitFullPath $env:DSH_HOME) }
  return (Join-Path (Get-KitUserProfile) '.dsh')
}

function Get-KitWsDshDefault {
  return (Join-Path (Get-KitUserProfile) 'Documents\deepseek-harness\default-workspace\.dsh\memory')
}

function Get-KitRescueDirDefault {
  return (Join-Path (Get-KitUserProfile) 'DSH急救包\rescue')
}

function Get-SessionStats {
  param([string]$DshHome)
  $r = [ordered]@{ count = 0; latest = $null }
  if (-not $DshHome) { return [pscustomobject]$r }
  $s = Join-Path $DshHome 'sessions'
  if (-not (Test-Path -LiteralPath $s -PathType Container)) { return [pscustomobject]$r }
  try {
    $files = @(Get-ChildItem -LiteralPath $s -Recurse -File -Force -ErrorAction SilentlyContinue)
    $r.count = $files.Count
    if ($files.Count -gt 0) {
      $r.latest = ($files | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
    }
  } catch { }
  return [pscustomobject]$r
}

function Get-KitFileCount {
  param([string]$Dir)
  if (-not $Dir -or -not (Test-Path -LiteralPath $Dir -PathType Container)) { return 0 }
  try { return @(Get-ChildItem -LiteralPath $Dir -Recurse -File -Force -ErrorAction SilentlyContinue).Count } catch { return 0 }
}

# ---------------------------------------------------------------- 自动探测
function Find-DshExeFromRegistry {
  foreach ($hive in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
    $keys = @(Get-ChildItem -LiteralPath $hive -ErrorAction SilentlyContinue)
    foreach ($k in $keys) {
      $p = $null
      try { $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue } catch { }
      if (-not $p -or -not $p.DisplayName) { continue }
      if ([string]$p.DisplayName -ne 'DeepSeek Harness') { continue }
      $loc = [string]$p.InstallLocation
      if ($loc) {
        $exe = Join-Path $loc 'DeepSeek Harness.exe'
        if (Test-Path -LiteralPath $exe -PathType Leaf) { return (Get-KitFullPath $exe) }
      }
      $icon = [string]$p.DisplayIcon
      if ($icon) {
        $cand = $icon.Split(',')[0].Trim().Trim('"')
        if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { return (Get-KitFullPath $cand) }
      }
    }
  }
  return ''
}

function Find-DshExeFromStartMenu {
  try {
    $wsh = New-Object -ComObject WScript.Shell
    $dirs = @(
      (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'),
      (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs')
    )
    foreach ($d in $dirs) {
      if (-not $d -or -not (Test-Path -LiteralPath $d -PathType Container)) { continue }
      $lnks = @(Get-ChildItem -LiteralPath $d -Recurse -Filter '*DeepSeek*.lnk' -ErrorAction SilentlyContinue)
      foreach ($l in $lnks) {
        try {
          $sc = $wsh.CreateShortcut($l.FullName)
          $t = [string]$sc.TargetPath
          if ($t -and (Test-Path -LiteralPath $t -PathType Leaf) -and ((Split-Path -Leaf $t) -ieq 'DeepSeek Harness.exe')) { return (Get-KitFullPath $t) }
        } catch { }
      }
    }
  } catch { }
  return ''
}

# 探测顺序：① 运行中的进程 ② %LOCALAPPDATA%\Programs\DeepSeek Harness ③ 注册表 Uninstall 键 ④ 开始菜单快捷方式
function Find-DshExe {
  # ① 当前运行中的 DeepSeek Harness.exe
  try {
    $procs = @(Get-Process -Name 'DeepSeek Harness' -ErrorAction SilentlyContinue)
    foreach ($p in $procs) {
      try {
        $path = [string]$p.Path
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) { return (Get-KitFullPath $path) }
      } catch { }
    }
  } catch { }
  # ② 默认安装目录
  $c = Join-Path (Get-KitLocalAppData) 'Programs\DeepSeek Harness\DeepSeek Harness.exe'
  if (Test-Path -LiteralPath $c -PathType Leaf) { return (Get-KitFullPath $c) }
  # ③ 注册表
  $reg = Find-DshExeFromRegistry
  if ($reg) { return $reg }
  # ④ 开始菜单
  return (Find-DshExeFromStartMenu)
}

# 官方安装包缓存：先找程序目录 updates\canary\ 及同类目录
function Find-SetupCache {
  param([string]$ExePath, [string]$Version)
  if (-not $ExePath -or -not $Version) { return '' }
  $instDir = Split-Path -Parent $ExePath
  if (-not $instDir) { return '' }
  $cands = New-Object System.Collections.Generic.List[string]
  foreach ($sub in @('updates\canary', 'updates\rollback', 'updates', 'canary', 'rollback')) {
    $cands.Add((Join-Path $instDir ("$sub\setup-$Version.exe")))
    $cands.Add((Join-Path $instDir ("$sub\DeepSeek-Harness-Setup-$Version.exe")))
  }
  $cands.Add((Join-Path $instDir "setup-$Version.exe"))
  $la = Get-KitLocalAppData
  $cands.Add((Join-Path $la "deepseek-harness-updater\setup-$Version.exe"))
  $cands.Add((Join-Path $la "DeepSeek Harness\setup-$Version.exe"))
  foreach ($c in $cands) {
    if (Test-Path -LiteralPath $c -PathType Leaf) {
      try { if ((Get-Item -LiteralPath $c).Length -gt 5MB) { return (Get-KitFullPath $c) } } catch { }
    }
  }
  return ''
}

function Invoke-KitProbe {
  $r = [ordered]@{
    exePath = ''; version = ''; dshHome = ''; wsDsh = ''; setupCache = ''
    sessionCount = 0; latestSession = $null; found = $false; note = ''
  }
  $r.exePath = Find-DshExe
  if ($r.exePath) {
    $r.version = Get-DshVersion $r.exePath
    $r.setupCache = Find-SetupCache $r.exePath $r.version
  }
  $dshDir = Get-KitDshHomeDefault
  if ($dshDir -and (Test-Path -LiteralPath $dshDir -PathType Container)) { $r.dshHome = $dshDir }
  $ws = Get-KitWsDshDefault
  if ($ws -and (Test-Path -LiteralPath $ws -PathType Container)) { $r.wsDsh = $ws }
  if (-not $r.exePath -or -not $r.dshHome) {
    $r.found = $false
    if (-not $r.exePath) { $r.note = '没有找到 DeepSeek Harness.exe（进程 / 默认安装目录 / 注册表 / 开始菜单都没找到）' }
    else { $r.note = '找到了程序，但没有找到数据目录（默认 ~\.dsh）' }
    return [pscustomobject]$r
  }
  $r.found = $true
  $ss = Get-SessionStats $r.dshHome
  $r.sessionCount = $ss.count
  $r.latestSession = $ss.latest
  return [pscustomobject]$r
}

# 绑定输入校验：exe 名必须是 DeepSeek Harness.exe 且存在；.dsh 下要能找到 sessions 或 memory
function Test-KitBindInput {
  param([string]$ExePath, [string]$DshHome)
  if ([string]::IsNullOrWhiteSpace($ExePath)) { return '请选择 DeepSeek Harness.exe' }
  $exe = Get-KitFullPath $ExePath
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { return "DeepSeek Harness.exe 不存在：$exe" }
  if ((Split-Path -Leaf $exe) -ine 'DeepSeek Harness.exe') { return "程序文件名必须是 DeepSeek Harness.exe（现在是 $(Split-Path -Leaf $exe)）" }
  if ([string]::IsNullOrWhiteSpace($DshHome)) { return '请选择 .dsh 数据目录' }
  $dshDir = Get-KitFullPath $DshHome
  if (-not (Test-Path -LiteralPath $dshDir -PathType Container)) { return ".dsh 目录不存在：$dshDir" }
  if (-not (Test-Path -LiteralPath (Join-Path $dshDir 'sessions') -PathType Container) -and -not (Test-Path -LiteralPath (Join-Path $dshDir 'memory') -PathType Container)) {
    return '这个目录下找不到 sessions 或 memory 子目录，不像 DSH 的数据目录，请重选'
  }
  return ''
}

function New-KitBinding {
  param([string]$ExePath, [string]$DshHome, [string]$WsDsh, [string]$SetupCache, [string]$RescueDir)
  $exe = Get-KitFullPath $ExePath
  $dshDir = Get-KitFullPath $DshHome
  $ver = Get-DshVersion $exe
  if (-not $SetupCache) { $SetupCache = Find-SetupCache $exe $ver }
  $ws = ''
  if ($WsDsh) { $ws = Get-KitFullPath $WsDsh } else { $ws = Get-KitWsDshDefault }
  $rd = ''
  if ($RescueDir) { $rd = Get-KitFullPath $RescueDir } else { $rd = Get-KitRescueDirDefault }
  $wd = Split-Path -Parent $rd
  if (-not $wd) { $wd = $rd }
  return [pscustomobject]([ordered]@{
    schema     = 1
    boundAt    = (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')
    dshVersion = $ver
    dshExe     = $exe
    dshHome    = $dshDir
    wsDsh      = $ws
    setupCache = (Get-KitFullPath $SetupCache)
    rescueDir  = $rd
    workDir    = $wd
  })
}

# 每次启动检查绑定有效性：exe 在不在 / dshHome 在不在 / 版本变没变
function Test-KitBinding {
  param([object]$Binding)
  $r = [ordered]@{ valid = $false; cleared = $false; reason = ''; versionNow = '' }
  if (-not $Binding) { $r.reason = '还没有绑定本机 DSH —— 请先点「绑定本机 DSH」'; return [pscustomobject]$r }
  if (-not $Binding.dshExe -or -not (Test-Path -LiteralPath $Binding.dshExe -PathType Leaf)) {
    $r.reason = "绑定已失效：找不到 DSH 程序（$($Binding.dshExe)）。DSH 可能升级或移动了，请点「重新绑定」"
    return [pscustomobject]$r
  }
  if (-not $Binding.dshHome -or -not (Test-Path -LiteralPath $Binding.dshHome -PathType Container)) {
    # 刚做过 ② 清除（数据已改名隔离）→ 仍允许 ③ 借尸还魂
    $st = Read-KitState
    if ($st -and $st.quarantinePath -and (Test-Path -LiteralPath $st.quarantinePath -PathType Container)) {
      $qParent = Split-Path -Parent ([string]$st.quarantinePath)
      $hParent = Split-Path -Parent ([string]$Binding.dshHome)
      if (Test-KitSamePath $qParent $hParent) {
        $r.valid = $true
        $r.cleared = $true
        $r.reason = '数据已清除隔离（' + (Split-Path -Leaf ([string]$st.quarantinePath)) + '）—— 请点 ③ 借尸还魂'
        return [pscustomobject]$r
      }
    }
    $r.reason = "绑定已失效：找不到数据目录（$($Binding.dshHome)）。请点「重新绑定」"
    return [pscustomobject]$r
  }
  $verNow = Get-DshVersion $Binding.dshExe
  $r.versionNow = $verNow
  if ($Binding.dshVersion -and $verNow -and ([string]$Binding.dshVersion -ne $verNow)) {
    $r.reason = "绑定已失效：DSH 版本变了（绑定 $($Binding.dshVersion) → 现在 $verNow），请点「重新绑定」"
    return [pscustomobject]$r
  }
  $r.valid = $true
  return [pscustomobject]$r
}

# ---------------------------------------------------------------- DSH 是否在运行（按绑定 exe 路径匹配进程）
function Test-KitDshRunning {
  param([object]$Binding)
  $procs = @(Get-Process -Name 'DeepSeek Harness' -ErrorAction SilentlyContinue)
  if ($procs.Count -eq 0) { return $false }
  if (-not $Binding -or -not $Binding.dshExe) { return $true }
  $want = (Get-KitFullPath ([string]$Binding.dshExe)).ToLowerInvariant()
  $readable = 0
  $unreadableIds = New-Object System.Collections.Generic.List[int]
  foreach ($p in $procs) {
    $pp = ''
    try { $pp = [string]$p.Path } catch { }
    if ($pp) {
      $readable++
      if ((Get-KitFullPath $pp).ToLowerInvariant() -eq $want) { return $true }
    } else { $unreadableIds.Add([int]$p.Id) }
  }
  # 全都读不到路径（例如对方以管理员身份运行）→ 保守当作在运行
  if ($readable -eq 0) { return $true }
  if ($unreadableIds.Count -eq 0) { return $false }
  # Electron 子进程（渲染 / GPU / 工具进程）常读不到 Path：沿父进程链找可读路径再比对
  try {
    $all = @{}
    foreach ($w in @(Get-CimInstance Win32_Process -Filter "Name='DeepSeek Harness.exe'" -ErrorAction SilentlyContinue)) {
      $all[[int]$w.ProcessId] = $w
    }
    foreach ($pid0 in $unreadableIds) {
      $cur = $pid0; $depth = 0
      while ($all.ContainsKey($cur) -and $depth -lt 4) {
        $w = $all[$cur]
        if ($w.ExecutablePath -and ((Get-KitFullPath ([string]$w.ExecutablePath)).ToLowerInvariant() -eq $want)) { return $true }
        $cur = [int]$w.ParentProcessId; $depth++
      }
    }
  } catch { }
  return $false
}

# ================================================================ ① 抢救
function Add-KitDirTree {
  param([string]$SrcDir, [string]$RelBase, $Dirs, $Files, $Exclude)
  $Dirs.Add("$RelBase/")
  $baseLen = $SrcDir.TrimEnd('\').Length + 1
  try {
    foreach ($d in [System.IO.Directory]::EnumerateDirectories($SrcDir, '*', [System.IO.SearchOption]::AllDirectories)) {
      $sub = $d.Substring($baseLen).Replace('\', '/')
      if ($Exclude -and $Exclude.Count -gt 0) {
        $parts = $sub.Split('/')
        $skip = $false
        for ($i = 0; $i -lt $parts.Length; $i++) { if ($Exclude -contains $parts[$i]) { $skip = $true; break } }
        if ($skip) { continue }
      }
      $Dirs.Add("$RelBase/$sub/")
    }
    foreach ($f in [System.IO.Directory]::EnumerateFiles($SrcDir, '*', [System.IO.SearchOption]::AllDirectories)) {
      $sub = $f.Substring($baseLen).Replace('\', '/')
      if ($Exclude -and $Exclude.Count -gt 0) {
        $parts = $sub.Split('/')
        $skip = $false
        for ($i = 0; $i -lt $parts.Length - 1; $i++) { if ($Exclude -contains $parts[$i]) { $skip = $true; break } }
        if ($skip) { continue }
      }
      $Files.Add(@{ src = $f; rel = "$RelBase/$sub" })
    }
  } catch {
    # 枚举中途出错（权限等）→ 退回逐层递归，尽量多收
    foreach ($f in [System.IO.Directory]::GetFiles($SrcDir)) { $Files.Add(@{ src = $f; rel = "$RelBase/$(Split-Path -Leaf $f)" }) }
    foreach ($d in [System.IO.Directory]::GetDirectories($SrcDir)) {
      $name = Split-Path -Leaf $d
      if ($Exclude -and $Exclude.Count -gt 0 -and ($Exclude -contains $name)) { continue }
      Add-KitDirTree -SrcDir $d -RelBase "$RelBase/$name" -Dirs $Dirs -Files $Files -Exclude $Exclude
    }
  }
}

function Get-KitRescuePlan {
  param([object]$Binding)
  $dirs = New-Object System.Collections.Generic.List[string]
  $files = New-Object System.Collections.Generic.List[object]
  $h = Get-KitFullPath ([string]$Binding.dshHome)
  # 1) ~\.dsh 核心状态目录
  foreach ($d in @('sessions', 'memory', 'storages', 'skills', 'integrations', 'bot', 'group-chat', 'image-gen', 'marketplace')) {
    $p = Join-Path $h $d
    if (Test-Path -LiteralPath $p -PathType Container) { Add-KitDirTree -SrcDir $p -RelBase "user-dsh/$d" -Dirs $dirs -Files $files -Exclude $null }
  }
  # 2) 根目录配置与凭据（只随包本地保存，不上传）
  foreach ($f in @('AGENTS.md', '.credentials.yaml', '.anonymous-user-id', 'dsh-expression.json')) {
    $p = Join-Path $h $f
    if (Test-Path -LiteralPath $p -PathType Leaf) { $files.Add(@{ src = $p; rel = "user-dsh/$f" }) }
  }
  # 3) profiles：配置文件 + created-plugins + .plugin-manager + node_modules（还原后必需的依赖）
  $profRoot = Join-Path $h 'profiles'
  if (Test-Path -LiteralPath $profRoot -PathType Container) {
    foreach ($prof in @(Get-ChildItem -LiteralPath $profRoot -Directory -Force -ErrorAction SilentlyContinue)) {
      $pn = $prof.Name
      $prel = "user-dsh/profiles/$pn"
      foreach ($f in @(Get-ChildItem -LiteralPath $prof.FullName -File -Force -ErrorAction SilentlyContinue)) {
        if ($f.Name -match '\.bak|\.before-|\.pre-|\.orig$') { continue }
        $files.Add(@{ src = $f.FullName; rel = "$prel/$($f.Name)" })
      }
      $subs = @(
        @{ name = 'node_modules'; excl = @('.cache', '.pnpm-store') },
        @{ name = 'created-plugins'; excl = @('node_modules', '.git') },
        @{ name = '.plugin-manager'; excl = $null }
      )
      foreach ($s in $subs) {
        $sp = Join-Path $prof.FullName $s.name
        if (Test-Path -LiteralPath $sp -PathType Container) { Add-KitDirTree -SrcDir $sp -RelBase "$prel/$($s.name)" -Dirs $dirs -Files $files -Exclude $s.excl }
      }
    }
  }
  # 4) dsh-runtimes：只收 node.exe（还原后插件/补丁必需的运行时；其余大文件不收）
  $rt = Join-Path $h 'dsh-runtimes'
  if (Test-Path -LiteralPath $rt -PathType Container) {
    try {
      foreach ($node in [System.IO.Directory]::EnumerateFiles($rt, 'node.exe', [System.IO.SearchOption]::AllDirectories)) {
        $rel = 'user-dsh/' + $node.Substring($h.Length + 1).Replace('\', '/')
        $files.Add(@{ src = $node; rel = $rel })
      }
    } catch { }
  }
  # 5) 工作区记忆 → workspace-dsh/memory
  if ($Binding.wsDsh -and (Test-Path -LiteralPath $Binding.wsDsh -PathType Container)) {
    Add-KitDirTree -SrcDir (Get-KitFullPath ([string]$Binding.wsDsh)) -RelBase 'workspace-dsh/memory' -Dirs $dirs -Files $files -Exclude $null
  }
  return @{ dirs = $dirs; files = $files }
}

function Invoke-KitRescue {
  param([object]$Binding, [scriptblock]$Progress = $null)
  $res = [ordered]@{
    ok = $false; zipPath = ''; bytes = 0; entries = 0; sha256 = ''; error = ''; ts = (Get-Date)
    sessionsFiles = 0; memoryFiles = 0
  }
  $tmpZip = ''
  $report = { param($pct, $msg) if ($Progress) { try { & $Progress ([int]$pct) ([string]$msg) } catch { } } }
  try {
    if (-not $Binding) { throw '还没有绑定本机 DSH' }
    $dshDir = Get-KitFullPath ([string]$Binding.dshHome)
    if (-not $dshDir -or -not (Test-Path -LiteralPath $dshDir -PathType Container)) { throw "找不到数据目录：$($Binding.dshHome)" }
    $rescueDir = [string]$Binding.rescueDir
    if (-not $rescueDir) { throw '救援包目录没有设置' }
    if (-not (Test-Path -LiteralPath $rescueDir)) { New-Item -ItemType Directory -Path $rescueDir -Force | Out-Null }

    & $report 1 '规划要打包的内容'
    $plan = Get-KitRescuePlan -Binding $Binding
    $files = $plan.files
    $dirs = $plan.dirs
    if ($files.Count -eq 0) { throw '数据目录里没有可打包的内容' }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmm'
    $zipPath = Join-Path $rescueDir "dsh-state-$stamp.zip"
    if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
      $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
      $zipPath = Join-Path $rescueDir "dsh-state-$stamp.zip"
    }
    $tmpZip = "$zipPath.part"
    if (Test-Path -LiteralPath $tmpZip -PathType Leaf) { Remove-Item -LiteralPath $tmpZip -Force }

    $total = $files.Count
    $zip = [System.IO.Compression.ZipFile]::Open($tmpZip, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
      foreach ($d in $dirs) { [void]$zip.CreateEntry($d) }
      $i = 0
      $lastPct = -1
      foreach ($e in $files) {
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $e.src, $e.rel, [System.IO.Compression.CompressionLevel]::Fastest)
        $i++
        if (($i % 25 -eq 0) -or ($i -eq $total)) {
          $pct = [int](2 + (88.0 * $i / $total))
          if ($pct -ne $lastPct) { $lastPct = $pct; & $report $pct ("压缩 $i / $total  " + $e.rel) }
        }
      }
    } finally { $zip.Dispose() }

    if (Test-Path -LiteralPath $zipPath -PathType Leaf) { Remove-Item -LiteralPath $zipPath -Force }
    Move-Item -LiteralPath $tmpZip -Destination $zipPath -Force
    $tmpZip = ''
    $res.zipPath = $zipPath

    # ---- 校验：.NET ZipFile 逐项打开 + 条目数一致 + sha256 ----
    & $report 92 '逐项校验救援包'
    $must = @('user-dsh/sessions/', 'user-dsh/memory/', 'user-dsh/storages/', 'user-dsh/skills/', 'user-dsh/AGENTS.md', 'user-dsh/.credentials.yaml')
    if ($Binding.wsDsh -and (Test-Path -LiteralPath $Binding.wsDsh -PathType Container)) { $must += 'workspace-dsh/memory/' }
    $missing = New-Object System.Collections.Generic.List[string]
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
      $names = @($zip.Entries | ForEach-Object { $_.FullName })
      foreach ($m in $must) {
        $hit = $false
        foreach ($n in $names) { if ($n.StartsWith($m, [System.StringComparison]::Ordinal)) { $hit = $true; break } }
        if (-not $hit) { $missing.Add($m) }
      }
      $zipFiles = 0
      $buf = New-Object byte[] 65536
      foreach ($en in $zip.Entries) {
        if ($en.FullName.EndsWith('/')) { continue }
        $s = $en.Open()
        try { while ($s.Read($buf, 0, $buf.Length) -gt 0) { } } finally { $s.Dispose() }
        $zipFiles++
      }
      if ($zipFiles -ne $total) { throw "校验失败：zip 内文件数（$zipFiles）与计划文件数（$total）不一致" }
      $res.entries = $zip.Entries.Count
    } finally { $zip.Dispose() }
    $res.bytes = (Get-Item -LiteralPath $zipPath).Length
    & $report 98 '计算 sha256'
    try {
      $res.sha256 = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    } catch {
      $sha = [System.Security.Cryptography.SHA256]::Create()
      try {
        $fs = [System.IO.File]::OpenRead($zipPath)
        try { $res.sha256 = ([System.BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', '').ToLowerInvariant() } finally { $fs.Dispose() }
      } finally { $sha.Dispose() }
    }
    $res.ts = Get-Date
    if ($missing.Count -gt 0) { throw ('校验失败，救援包缺少：' + ($missing -join ', ')) }

    $ss = Get-SessionStats $dshDir
    $res.sessionsFiles = $ss.count
    $res.memoryFiles = Get-KitFileCount (Join-Path $dshDir 'memory')

    # rescue-ok.json（只记时间 / 路径 / 条目数 / 字节数 / sha256）
    $okObj = [ordered]@{
      ts      = $res.ts.ToString('yyyy-MM-dd HH:mm:ss.fff')
      ok      = $true
      zip     = $zipPath
      bytes   = $res.bytes
      sizeMB  = [math]::Round($res.bytes / 1MB, 1)
      entries = $res.entries
      sha256  = $res.sha256
    }
    [System.IO.File]::WriteAllText((Join-Path $rescueDir 'rescue-ok.json'), ($okObj | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    $res.ok = $true
    & $report 100 '抢救完成并校验通过'
  } catch {
    $res.ok = $false
    $res.error = $_.Exception.Message
    if ($tmpZip -and (Test-Path -LiteralPath $tmpZip -PathType Leaf)) { try { Remove-Item -LiteralPath $tmpZip -Force } catch { } }
    & $report 0 ('失败：' + $res.error)
  }
  return [pscustomobject]$res
}

# rescue-ok.json 有效性（清除四条件之 ①）
function Get-KitRescueState {
  param([string]$RescueDir)
  $r = [ordered]@{ ok = $false; why = ''; ts = $null; zip = ''; bytes = 0; entries = 0; sha256 = ''; ageMin = 0 }
  if (-not $RescueDir) { $r.why = '还没有设置救援包目录'; return [pscustomobject]$r }
  $okFile = Join-Path $RescueDir 'rescue-ok.json'
  if (-not (Test-Path -LiteralPath $okFile -PathType Leaf)) { $r.why = '还没有抢救包（rescue-ok.json 不存在），请先点 ① 抢救'; return [pscustomobject]$r }
  try { $j = [System.IO.File]::ReadAllText($okFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json }
  catch { $r.why = 'rescue-ok.json 读不出来，请重新点 ① 抢救'; return [pscustomobject]$r }
  if (-not $j.ok) { $r.why = '上次抢救校验没过，请重新点 ① 抢救'; return [pscustomobject]$r }
  if (-not $j.zip -or -not (Test-Path -LiteralPath ([string]$j.zip) -PathType Leaf)) { $r.why = '救援包文件不见了，请重新点 ① 抢救'; return [pscustomobject]$r }
  $ts = [datetime]::MinValue
  try { $ts = [datetime]::ParseExact([string]$j.ts, 'yyyy-MM-dd HH:mm:ss.fff', [System.Globalization.CultureInfo]::InvariantCulture) }
  catch {
    try { $ts = [datetime]::Parse([string]$j.ts, [System.Globalization.CultureInfo]::InvariantCulture) }
    catch { $r.why = 'rescue-ok.json 里的时间读不出来，请重新点 ① 抢救'; return [pscustomobject]$r }
  }
  $zip = Get-KitFullPath ([string]$j.zip)
  if ($j.bytes -and ((Get-Item -LiteralPath $zip).Length -ne [long]$j.bytes)) { $r.why = '救援包大小与记录不一致（可能损坏），请重新点 ① 抢救'; return [pscustomobject]$r }
  try {
    $z = [System.IO.Compression.ZipFile]::OpenRead($zip)
    try { $cnt = $z.Entries.Count } finally { $z.Dispose() }
    if ($j.entries -and ($cnt -ne [int]$j.entries)) { $r.why = '救援包条目数与记录不一致（可能损坏），请重新点 ① 抢救'; return [pscustomobject]$r }
  } catch { $r.why = '救援包打不开（可能损坏），请重新点 ① 抢救'; return [pscustomobject]$r }
  $r.ok = $true
  $r.ts = $ts
  $r.zip = $zip
  $r.bytes = [long]$j.bytes
  $r.entries = [int]$j.entries
  $r.sha256 = [string]$j.sha256
  $r.ageMin = [math]::Round(((Get-Date) - $ts).TotalMinutes, 1)
  return [pscustomobject]$r
}

function Find-KitLatestZip {
  param([string]$RescueDir)
  if (-not $RescueDir -or -not (Test-Path -LiteralPath $RescueDir -PathType Container)) { return '' }
  $c = @(Get-ChildItem -LiteralPath $RescueDir -Filter 'dsh-state-*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
  if ($c.Count -gt 0) { return (Get-KitFullPath $c[0].FullName) }
  return ''
}

# ================================================================ ② 清除（四条件缺一不可）
function Test-KitCanClear {
  param([object]$Binding)
  $res = [ordered]@{ ok = $false; reason = ''; zip = ''; ts = $null; ageMin = 0; checks = $null }
  if (-not $Binding) { $res.reason = '还没有绑定本机 DSH'; return [pscustomobject]$res }

  $c1 = $false; $r1 = ''
  $st = Get-KitRescueState ([string]$Binding.rescueDir)
  if ($st.ok) { $c1 = $true } else { $r1 = $st.why }

  $c2 = $false; $r2 = ''
  if ($c1) {
    if ($st.ageMin -le 30) { $c2 = $true } else { $r2 = '抢救包已超过 30 分钟，请重新点 ① 抢救' }
  } else { $r2 = '还没有有效的抢救包' }

  $c3 = $false; $r3 = ''
  if (-not (Test-Path -LiteralPath ([string]$Binding.dshHome) -PathType Container)) { $r3 = '数据目录不存在（可能已经清除隔离）' }
  elseif (-not $c1) { $r3 = '还没有有效的抢救包' }
  else {
    $ss = Get-SessionStats ([string]$Binding.dshHome)
    if ($ss.latest -and ($ss.latest -gt $st.ts)) { $r3 = '抢救之后数据又变了（DSH 还在写），请重新点 ① 抢救' }
    else { $c3 = $true }
  }

  $c4 = -not (Test-KitDshRunning -Binding $Binding)
  $r4 = ''
  if (-not $c4) { $r4 = 'DSH 还在运行 —— 请先退出 DSH' }

  $checks = @(
    @{ name = '救援包有效'; ok = $c1; reason = $r1 },
    @{ name = '包 ≤ 30 分钟'; ok = $c2; reason = $r2 },
    @{ name = '抢救后数据没再动'; ok = $c3; reason = $r3 },
    @{ name = 'DSH 已退出'; ok = $c4; reason = $r4 }
  )
  $res.checks = $checks
  $res.zip = $st.zip
  $res.ts = $st.ts
  $res.ageMin = $st.ageMin
  $first = ''
  foreach ($k in $checks) { if (-not $k.ok -and -not $first) { $first = $k.reason } }
  if (-not $first) {
    $res.ok = $true
  } else {
    $res.ok = $false
    $res.reason = $first
  }
  return [pscustomobject]$res
}

function Invoke-KitClear {
  param([object]$Binding)
  $c = Test-KitCanClear -Binding $Binding
  if (-not $c.ok) { throw $c.reason }
  $dshDir = Get-KitFullPath ([string]$Binding.dshHome)
  $parent = Split-Path -Parent $dshDir
  $leaf = Split-Path -Leaf $dshDir
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $newName = "$leaf.quarantine-$stamp"
  $target = Join-Path $parent $newName
  # 只改名，不删除任何文件
  Rename-Item -LiteralPath $dshDir -NewName $newName -ErrorAction Stop
  Write-KitState @{ quarantinePath = $target; clearedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') }
  return $target
}

# ================================================================ ③ 借尸还魂
function Get-KitSetupVersion {
  param([string]$SetupPath)
  if (-not $SetupPath -or -not (Test-Path -LiteralPath $SetupPath -PathType Leaf)) { return '' }
  try {
    $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($SetupPath)
    if ($vi.FileVersion) { return ([string]$vi.FileVersion).Trim() }
    if ($vi.ProductVersion) { return ([string]$vi.ProductVersion).Trim() }
  } catch { }
  return ''
}

function Invoke-KitRestore {
  param(
    [object]$Binding,
    [string]$ZipPath = '',
    [string]$SetupPath = '',
    [switch]$SkipReinstall,
    [switch]$DisableIm,
    [switch]$NoStart,
    [switch]$Force,
    [scriptblock]$Progress = $null,
    [scriptblock]$ConfirmVersionMismatch = $null
  )
  $res = [ordered]@{
    ok = $false; error = ''; failedStep = ''; detail = ''
    zip = ''; setup = ''; setupVer = ''; oldProgram = ''; blankDsh = ''; blankWs = ''
    sessionsFiles = 0; memoryFiles = 0; started = $false; reinstalled = $false; imDisabled = @()
  }
  $report = { param($pct, $msg) if ($Progress) { try { & $Progress ([int]$pct) ([string]$msg) } catch { } } }
  $step = '准备'
  $tmp = ''
  $oldDir = ''
  $renamedOld = $false
  $instDir = ''
  $leaf = ''
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  try {
    # ---------- 1. 参数与前置检查 ----------
    & $report 2 '检查参数与运行状态'
    if (-not $Binding) { throw '还没有绑定本机 DSH' }
    if (-not $Binding.dshExe -or -not (Test-Path -LiteralPath $Binding.dshExe -PathType Leaf)) { throw "找不到 DSH 程序：$($Binding.dshExe)" }
    if (-not $ZipPath) {
      $st = Get-KitRescueState ([string]$Binding.rescueDir)
      if ($st.ok) { $ZipPath = $st.zip } else { $ZipPath = Find-KitLatestZip ([string]$Binding.rescueDir) }
    }
    if (-not $ZipPath -or -not (Test-Path -LiteralPath $ZipPath -PathType Leaf)) { throw '没有可用的救援包 —— 请先点 ① 抢救' }
    $ZipPath = Get-KitFullPath $ZipPath
    $res.zip = $ZipPath
    if (Test-KitDshRunning -Binding $Binding) { throw 'DSH 还在运行 —— 请先退出 DSH，再点「借尸还魂」' }

    # ---------- 2. 解包到临时目录 ----------
    $step = '解包救援包'
    & $report 6 '解包救援包到临时目录'
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) "dsh-kit-restore-$stamp-$PID"
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $tmp)
    $src = Join-Path $tmp 'user-dsh'
    if (-not (Test-Path -LiteralPath $src -PathType Container)) { throw '救援包里没有 user-dsh 目录（不是急救箱生成的包？）' }
    $srcSessions = Get-SessionStats $src
    if ($srcSessions.count -le 0) { throw '救援包里 sessions 为空（包不完整？）' }

    # ---------- 3. 重装程序（-SkipReinstall 可跳过，仅测试用） ----------
    if (-not $SkipReinstall) {
      $step = '重装程序'
      & $report 16 '预检官方安装包'
      $ver = [string]$Binding.dshVersion
      $setup = ''
      if ($SetupPath) {
        if (-not (Test-Path -LiteralPath $SetupPath -PathType Leaf)) { throw "指定的安装包不存在：$SetupPath" }
        $setup = Get-KitFullPath $SetupPath
      } elseif ($Binding.setupCache -and (Test-Path -LiteralPath ([string]$Binding.setupCache) -PathType Leaf)) {
        $setup = Get-KitFullPath ([string]$Binding.setupCache)
      } else {
        $setup = Find-SetupCache $Binding.dshExe $ver
      }
      if (-not $setup) {
        throw "找不到与当前版本（$ver）匹配的官方安装包 setup-$ver.exe（找过：绑定缓存 / 程序目录 updates\canary 等）。请从官方渠道下载 setup-$ver.exe 后在弹窗里选择它，或勾选「跳过重装，只还原数据（测试模式）」。此时什么都没动。"
      }
      $res.setup = $setup
      $setupVer = Get-KitSetupVersion $setup
      $res.setupVer = $setupVer
      if ($setupVer -and $ver -and ($setupVer -ne $ver)) {
        $go = $false
        if ($Force) { $go = $true }
        elseif ($ConfirmVersionMismatch) { $go = [bool](& $ConfirmVersionMismatch $setupVer $ver) }
        if (-not $go) { throw "版本不一致：安装包版本（$setupVer）与绑定版本（$ver）不一致 —— 已取消，什么都没动。你可以选择「继续还魂」或取消后换一个安装包。" }
      }
      # 旧程序目录改名留底（不调官方卸载器）
      $instDir = Split-Path -Parent (Get-KitFullPath ([string]$Binding.dshExe))
      $leaf = Split-Path -Leaf $instDir
      $oldDir = "$instDir.pre-restore-$stamp"
      if (Test-Path -LiteralPath $instDir -PathType Container) {
        Rename-Item -LiteralPath $instDir -NewName "$leaf.pre-restore-$stamp" -ErrorAction Stop
        $renamedOld = $true
      }
      $res.oldProgram = $oldDir
      & $report 24 '旧程序目录已改名留底，静默安装官方安装包（/S）'
      $exit = $null
      for ($a = 1; $a -le 3; $a++) {
        try {
          $p = Start-Process -FilePath $setup -ArgumentList '/S' -PassThru -WindowStyle Hidden
          if ($Progress) { while (-not $p.WaitForExit(150)) { try { [System.Windows.Forms.Application]::DoEvents() } catch { } } }
          else { $p.WaitForExit() }
          $exit = $p.ExitCode
        } catch { $exit = -1 }
        if (($exit -eq 0) -and (Test-Path -LiteralPath $Binding.dshExe -PathType Leaf)) { break }
        Start-Sleep -Seconds 10
      }
      $okInst = ($exit -eq 0) -and (Test-Path -LiteralPath $Binding.dshExe -PathType Leaf)
      if ($okInst -and $ver) {
        $nv = Get-DshVersion $Binding.dshExe
        if ($nv -and ($nv -ne $ver)) { $okInst = $false }
      }
      if (-not $okInst) {
        # 回滚：新目录（若有）改名 .failed；旧目录改回原名
        if (Test-Path -LiteralPath $instDir -PathType Container) { try { Rename-Item -LiteralPath $instDir -NewName "$leaf.failed-$stamp" -ErrorAction Stop } catch { } }
        if ($renamedOld -and (Test-Path -LiteralPath $oldDir -PathType Container)) {
          try { Rename-Item -LiteralPath $oldDir -NewName $leaf -ErrorAction Stop; $res.oldProgram = '' } catch { }
        }
        throw "重装失败（installer exit=$exit）—— 旧程序已改回原名，数据未动。旧程序留底目录：$oldDir"
      }
      $res.reinstalled = $true
      & $report 46 '官方安装包静默重装完成'
    }

    # ---------- 4. 解回数据 ----------
    $step = '解回数据'
    & $report 52 '把救援包解回数据目录'
    $stamp2 = Get-Date -Format 'yyyyMMdd-HHmmss'
    $dshDir = Get-KitFullPath ([string]$Binding.dshHome)
    if (Test-Path -LiteralPath $dshDir -PathType Container) {
      $blankName = (Split-Path -Leaf $dshDir) + ".blank-$stamp2"
      Rename-Item -LiteralPath $dshDir -NewName $blankName -ErrorAction Stop
      $res.blankDsh = Join-Path (Split-Path -Parent $dshDir) $blankName
    }
    New-Item -ItemType Directory -Path $dshDir -Force | Out-Null
    $null = & robocopy.exe $src $dshDir /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1
    if ($LASTEXITCODE -ge 8) { throw "robocopy 拷回 user-dsh 失败（exit=$LASTEXITCODE）" }
    & $report 72 '数据已拷回 ~\.dsh'

    $wsSrc = Join-Path $tmp 'workspace-dsh\memory'
    if ((Test-Path -LiteralPath $wsSrc -PathType Container) -and $Binding.wsDsh) {
      $wsDst = Get-KitFullPath ([string]$Binding.wsDsh)
      $wsParent = Split-Path -Parent $wsDst
      if ($wsParent -and -not (Test-Path -LiteralPath $wsParent)) { New-Item -ItemType Directory -Path $wsParent -Force | Out-Null }
      if (Test-Path -LiteralPath $wsDst -PathType Container) {
        $wsBlank = (Split-Path -Leaf $wsDst) + ".blank-$stamp2"
        Rename-Item -LiteralPath $wsDst -NewName $wsBlank -ErrorAction Stop
        $res.blankWs = Join-Path $wsParent $wsBlank
      }
      New-Item -ItemType Directory -Path $wsDst -Force | Out-Null
      $null = & robocopy.exe $wsSrc $wsDst /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1
      if ($LASTEXITCODE -ge 8) { throw "robocopy 拷回 workspace-dsh 失败（exit=$LASTEXITCODE）" }
      & $report 80 '工作区记忆已拷回'
    }

    # ---------- 5. 演练/异机模式：禁用 IM 通道 ----------
    if ($DisableIm) {
      $step = '禁用 IM 通道（演练模式）'
      & $report 84 '演练模式：禁用 integrations 下的 IM 通道（改名，不删）'
      $imRoot = Join-Path $dshDir 'integrations'
      if (Test-Path -LiteralPath $imRoot -PathType Container) {
        foreach ($d in @(Get-ChildItem -LiteralPath $imRoot -Directory -Force -ErrorAction SilentlyContinue)) {
          if ($d.Name -like '*.disabled-drill*') { continue }
          $to = "$($d.Name).disabled-drill"
          if (Test-Path -LiteralPath (Join-Path $imRoot $to)) { $to = "$($d.Name).disabled-drill-$stamp2" }
          Rename-Item -LiteralPath $d.FullName -NewName $to -ErrorAction Stop
          $res.imDisabled += (Join-Path $imRoot $to)
        }
      }
    }

    # ---------- 6. 核验 ----------
    $step = '核验'
    & $report 90 '核验恢复结果'
    $ss = Get-SessionStats $dshDir
    $res.sessionsFiles = $ss.count
    $res.memoryFiles = Get-KitFileCount (Join-Path $dshDir 'memory')
    if ($ss.count -le 0) { throw '还魂后 sessions 为空，请检查救援包是否完整' }

    # ---------- 7. 启动 DSH（可选） ----------
    $step = '启动 DSH'
    if (-not $NoStart) {
      if (Test-Path -LiteralPath $Binding.dshExe -PathType Leaf) {
        Start-Process -FilePath $Binding.dshExe | Out-Null
        $res.started = $true
      }
    }
    # 清除隔离标记（数据已回来）
    Write-KitState @{}
    $res.ok = $true
    & $report 100 '还魂完成'
  } catch {
    $res.ok = $false
    $res.error = $_.Exception.Message
    $res.failedStep = $step
    if ($step -eq '重装程序' -or $step -eq '准备' -or $step -eq '解包救援包') {
      $res.detail = '数据未动（~\.dsh 原样保留）；程序目录若有改动已自动改回。'
    } else {
      $parts = @()
      if ($res.oldProgram) { $parts += "旧程序留底：$($res.oldProgram)" }
      if ($res.blankDsh) { $parts += "旧数据留底：$($res.blankDsh)" }
      if ($res.blankWs) { $parts += "旧工作区记忆留底：$($res.blankWs)" }
      $res.detail = ($parts -join '；')
    }
    & $report 0 ('失败：' + $res.error)
  } finally {
    if ($tmp -and (Test-Path -LiteralPath $tmp -PathType Container)) {
      try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    }
  }
  return [pscustomobject]$res
}
