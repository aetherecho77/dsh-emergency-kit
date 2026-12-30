# DSH 急救箱（用户态空壳版）v0.1

> 清数据前先抢救，装坏了还能活回来。
> **非官方社区工具**，与 DeepSeek 官方无关；不联网、不上传、无遥测。

## 这是什么

DSH 把会话、记忆、配置都放在 `~\.dsh`（Windows：`C:\Users\<你>\.dsh`）。重装、升级失败、误清数据，这些就没了。
急救箱只做一件事：在「最坏的那一刻」之前先抢救；真出事了，还能把数据还回去。

这个发布包是**空壳**：里面没有任何人的路径、数据、凭据。第一次打开先走**绑定向导**，把你自己电脑上的 DSH 绑进来，三个按钮才会亮。

## 三步上手

### 1. 下载
推荐用 [Releases](https://github.com/aetherecho77/dsh-emergency-kit/releases) 里的 `DSH-Emergency-Kit-v0.1.0-setup.exe`（DSH 急救箱 · 安装程序）双击安装（选安装位置 → 创建快捷方式 → 安装后启动）。
也可以下载 `DSH-Emergency-Kit-v0.1.0-portable.zip`（绿色包）解压到任意文件夹（不要直接在压缩包里双击）。
要求：Windows 10 / 11 x64，系统自带 PowerShell 5.1（不用装 Python / Node / .NET 运行时，也不需要管理员权限）。
首次运行如果 SmartScreen 提示「已保护你的电脑」：点「更多信息」→「仍要运行」（脚本未签名，属正常提示）。

### 2. 绑定本机 DSH
双击 `DSH急救箱.cmd` → 首次打开自动弹出**绑定向导**：
- 自动探测（按优先级）：运行中的 `DeepSeek Harness.exe` 进程 → 默认安装目录 → 注册表卸载项 → 开始菜单快捷方式；同时找 `~\.dsh` 数据目录和 `setup-<版本>.exe` 安装包缓存。
- 卡片显示：版本 / 程序路径 / 数据路径（sessions 个数、最近会话时间）/ 安装包缓存 有·无 → 点「**用这个绑定**」。
- 探测不到就手动选：`选择…`（exe）、`选择…`（.dsh 文件夹）。校验：exe 必须叫 `DeepSeek Harness.exe`；`.dsh` 下要有 `sessions` 或 `memory`。
- 绑定信息写到 `%LOCALAPPDATA%\DSH-Emergency-Kit\binding.json`，**只存路径 / 版本 / 时间，不存任何密钥**。
- 每次启动自动检查：exe 不在 / 数据目录不在 / 版本变了 → 三键变灰并提示重新绑定。

### 3. 三个按钮（按顺序）
**① 抢救当前数据**（实时备份）
- 把 `~\.dsh` 的 `sessions / memory / storages / skills / integrations / profiles 配置 / created-plugins`、`AGENTS.md`、`.credentials.yaml`、`workspace-dsh\memory`，**以及还原后必需的依赖** `profiles\desktop\node_modules`、`dsh-runtimes\**\node\bin\node.exe`，打成 `rescue\dsh-state-YYYYMMDD-HHmm.zip`。
- 打包完用 .NET ZipFile **逐项打开校验 + 记 sha256**，写 `rescue-ok.json`；进度条到 100% 之前 ② 不会亮。

**② 清除当前数据**（改名隔离）
- 只有四条件**同时**满足才亮：`rescue-ok.json` 有效且和 zip 对得上 · 包 ≤ 30 分钟 · 抢救后 sessions 没再被写过 · DSH 没在运行（按绑定的 exe 路径匹配进程）。
- 动作：把 `~\.dsh` 整个改名成 `.dsh.quarantine-<时间戳>` —— **不删除任何文件**，随时可手动改回来。

**③ 借尸还魂**（重装 + 载入 + 启动）
- 解包到临时目录 → 预检安装包版本（不一致会让你选继续或取消）→ 旧程序目录改名 `.pre-restore-<时间戳>` 留底（**不调官方卸载器**）→ 官方安装包 `setup-<版本>.exe /S` 静默重装（失败自动把旧目录改回来，数据未动）→ 救援包解回 `~\.dsh`（现有 `.dsh` 先改名 `.blank-<时间戳>` 留底）→ 核验 sessions > 0 → 按选项启动 DSH。
- 找不到安装包：会弹窗让你选 `setup-<版本>.exe`；也可以勾「跳过重装，只还原数据（测试模式）」。
- 勾选「这是异机 / 演练还魂（禁用微信等 IM 通道）」= 演练模式：把 `~\.dsh\integrations\*`（如 `dsh-weixin`）改名 `.disabled-drill`，防止副本拿旧凭据抢同一个微信号。**正式本机还魂不要勾**。

## 安全说明（请读）
- **非官方工具**：与 DeepSeek 官方无关，是社区兜底工具；不替代云同步 / 版本备份。
- **清除 = 改名不删**：整个程序里没有任何「删除旧备份 / 清空」按钮；旧程序目录、旧 `.dsh`、旧工作区记忆全部改名留底。
- **尽力保全，旧目录都留底**，但不承诺「绝对不会丢数据」：请先退出 DSH 再操作；不要把救援包放在会被清理的临时目录。
- **救援包含有会话原文与 `.credentials.yaml`**：只保存在你选的本地目录，**不要外传 / 不要传网盘或 Git**。
- **隐私**：不联网、不上传、无遥测；不读取密钥内容，binding.json 只有路径、版本、时间。
- **演练模式**：只有异机 / 克隆机 / VM 还魂才勾；勾了会把微信等 IM 通道改名禁用（只改名不删）。
- 需求：Windows 10/11 x64 + 系统自带 PowerShell 5.1；不需要管理员权限（装到用户目录即可）。

## 文件说明
- `DSH急救箱.cmd`：启动器（双击）
- `scripts\Kit.ps1`：入口（图形界面 + 命令行）
- `scripts\KitCore.ps1`：核心逻辑（绑定 / 探测 / 抢救 / 清除 / 还魂）
- `scripts\KitUi.ps1`：WinForms 界面
- 命令行（自检 / 排障）：
  `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Kit.ps1 -Action Status|Probe|Rescue|Clear|Restore|Bind|Unbind|Help`

## 已知限制
- 仅 Windows 桌面版 DSH；不处理 macOS / Linux。
- 官方安装包需自备（`setup-<版本>.exe`）：优先找程序目录 `updates\canary\` 等缓存，找不到会提示手动指定。
- 本版未做自动更新 / 多语言 / 托盘；「选择安装包」只在还魂时弹窗。
- 空壳包不含任何本机路径、数据、凭据；绑定前三个按钮是灰的。

## 许可 / 致谢
MIT License © 2026 aetherecho77。仓库：https://github.com/aetherecho77/dsh-emergency-kit
