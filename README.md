# DSH 急救箱 · dsh-emergency-kit

> **清数据前先抢救，装坏了还能活回来。**
>
> 非官方社区工具，与 DeepSeek 官方无关。纯本地运行：不联网、不上传、无遥测。

DSH（DeepSeek Harness 桌面版）把会话、记忆、配置都放在 `~\.dsh`（Windows：`C:\Users\<你>\.dsh`）。重装、升级失败、误清数据之后，重装装回来的只是一个**空白**的 DSH——里面的会话和记忆不会自己回来。

这个工具只做一件事：在「最坏的那一刻」之前先抢救；真出事了，再把数据还回去，让新装的 DSH 直接载入恢复到出事前的样子。

- 用户态**空壳**软件：发布包里没有任何人的路径、数据、凭据。
- 第一次打开先走**绑定向导**：只读探测本机的 DSH，确认后三个按钮才会亮。
- **清除 = 改名隔离，不删文件**：旧 `.dsh`、旧程序目录、旧工作区记忆统统改名留底。
- 零第三方依赖：Windows 10 / 11 x64 + 系统自带 PowerShell 5.1，不需要管理员权限。

![安装程序](shots/10-installer.png)

![主界面：绑定完成、抢救完成，三个按钮全亮](shots/04-main-bound-ready.png)

## 三个按钮（按顺序点）

| 按钮 | 做什么 | 什么时候亮 |
|---|---|---|
| **① 抢救当前数据** | 把 `~\.dsh` 的 `sessions / memory / storages / skills / integrations / profiles 配置 / node_modules / created-plugins`、`dsh-runtimes` 里必需的 `node.exe`、`AGENTS.md`、`.credentials.yaml`、工作区记忆等打成 `rescue\dsh-state-YYYYMMDD-HHmm.zip`，打包完用 .NET ZipFile 逐项打开校验并写 `rescue-ok.json`（含 sha256）。进度条到 100% 前 ② 不会亮。 | 绑定有效时 |
| **② 清除当前数据** | 把 `~\.dsh` 整个改名成 `.dsh.quarantine-<时间戳>`——**不删除任何文件**，随时可手动改回。 | 四条件同时满足：① 的救援包有效 · 包 ≤ 30 分钟 · 抢救后 sessions 没再被写过 · DSH 没在运行 |
| **③ 借尸还魂** | 解包 → 预检官方安装包版本 → 旧程序目录改名 `.pre-restore-*` 留底（不调官方卸载器）→ `setup-<版本>.exe /S` 静默重装（失败自动把旧目录改回来，数据未动）→ 救援包解回 `~\.dsh`（现有 `.dsh` 先改名 `.blank-*` 留底）→ 核验 sessions > 0 → 按选项启动 DSH。 | 有有效救援包，或处在「已清除、待还魂」状态 |

还魂确认框里的几个选项：

- **这是异机 / 演练还魂（禁用微信等 IM 通道）**：把 `~\.dsh\integrations\*` 改名 `.disabled-drill`，防止副本拿旧凭据和原机抢同一个微信号（只改名不删）。**只在异机 / VM / 克隆机演练时勾，正式本机还魂不要勾。**
- **跳过重装，只还原数据（测试模式）**：不跑安装器，只把救援包解回去。
- **还魂后启动 DSH**：还原校验成功后拉起 `DeepSeek Harness.exe`。

![还魂确认框](shots/06-restore-confirm.png)

## 安装

### 方式 A：exe 安装包（推荐）

从 [Releases](https://github.com/aetherecho77/dsh-emergency-kit/releases) 下载 `DSH-Emergency-Kit-v0.1.0-setup.exe`（DSH 急救箱 · 安装程序），双击：

1. 选安装位置（默认 `%LOCALAPPDATA%\Programs\DSH-Emergency-Kit`）
2. 勾选桌面快捷方式、开始菜单快捷方式、安装后立即启动 → 点「安装」
3. 卸载：Windows 设置 → 应用 → DSH 急救箱；或 `uninstall.exe /uninstall`（静默：`/uninstall /S`）。**卸载不删绑定信息与救援包。**

命令行静默安装（适合脚本 / 批量）：

```powershell
DSH-Emergency-Kit-v0.1.0-setup.exe /S /D=C:\Tools\DSH-Emergency-Kit /NODESKTOP /NOSTARTMENU
```

exe 未签名：SmartScreen 提示「已保护你的电脑」时点「更多信息」→「仍要运行」。

### 方式 B：zip 绿色包

从 Releases 下载 `DSH-Emergency-Kit-v0.1.0-portable.zip`（绿色包），解压到任意文件夹（不要直接在压缩包里双击），双击 `DSH急救箱.cmd`。

## 三步上手

1. **绑定**：首次打开自动弹出向导。自动探测（运行中的 `DeepSeek Harness.exe` → 默认安装目录 → 注册表卸载项 → 开始菜单快捷方式）+ 找 `~\.dsh` 和 `setup-<版本>.exe` 缓存；显示版本 / 程序路径 / 数据路径（sessions 个数、最近会话时间）→ 点「用这个绑定」。探测不到就手动选 exe 和 `.dsh` 文件夹。绑定写到 `%LOCALAPPDATA%\DSH-Emergency-Kit\binding.json`，**只有路径 / 版本 / 时间，不存任何密钥**。
2. **救援**：退出 DSH → 等到三键都亮 → ① → ② → ③。
3. **校验**：还魂完成后打开 DSH，看会话/记忆/技能/插件是否都在。还魂新增了「模型暖机提示」：DSH 进程起来后模型通道可能还要几秒到几十秒才通，首句发送失败先等几十秒重发，不用急着扫码重登。

更细的说明（每一步的边界、命令行参数、演练模式）见 [dist/README.md](dist/README.md)（它也是发布包里的 README）。

## 安全说明（请读）

- **非官方工具**：与 DeepSeek 官方无关；不替代云同步 / 版本备份。
- **改名不删**：整个程序里没有任何「删除旧备份 / 清空」按钮；旧程序目录、旧 `.dsh`、旧工作区记忆全部改名留底。
- **救援包含有会话原文与 `.credentials.yaml`**：只保存在你本地选的目录，**不要外传、不要传网盘或 Git**。
- **不承诺绝对不会丢数据**：还魂前请退出 DSH；救援包别放在会被清理的临时目录；还魂前确认磁盘空间足够。
- **隐私**：不联网、不上传、无遥测；不读取密钥内容；绑定文件只存路径、版本、时间。
- **演练模式**：只在异机 / 克隆机 / VM 还魂时勾；勾了会禁用微信等 IM 通道（只改名不删）。

## 已知限制

- 仅 Windows 桌面版 DSH；不处理 macOS / Linux。
- 还魂重装需要官方安装包 `setup-<版本>.exe`：优先找程序目录 `updates\canary\` 等缓存，找不到会弹窗让你选；也可以勾「跳过重装，只还原数据（测试模式）」。
- **真实 `setup-<版本>.exe /S` 重装没有在自动化测试里真跑过**（测试只覆盖了：版本不一致取消、假 setup 执行失败 → 自动回滚旧程序目录、跳过重装的完整数据还原）。首次真用，请先在虚拟机里演练一遍。
- 自动更新 / 多语言 / 托盘未做。
- 命令行自检 / 排障：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Kit.ps1 -Action Status|Probe|Rescue|Clear|Restore|Bind|Unbind|Help
```

## 目录结构

```
.
├─ scripts/
│  ├─ Kit.ps1            入口（图形界面 + 命令行）
│  ├─ KitCore.ps1        核心逻辑（绑定 / 探测 / 抢救 / 清除 / 还魂）
│  ├─ KitUi.ps1          WinForms 界面
│  ├─ build-dist.ps1     打绿色包：dist\DSH急救箱-用户态-v0.1.zip
│  └─ build-installer.ps1 打 exe 安装包：dist\DSH急救箱-安装包-v0.1.exe（需 .NET Framework 4.x 的 csc.exe，Win10/11 自带）
├─ installer/
│  └─ Installer.cs       安装程序（安装 / 卸载 / 快捷方式 / 注册表卸载项），csc 单文件编译
├─ tests/
│  ├─ build-fake-env.ps1 建沙箱假环境（假 exe、假 .dsh、假会话）
│  ├─ run-tests.ps1      核心验收（39 项）
│  ├─ ui-checks.ps1      界面层检查（10 项）
│  ├─ grep-check.ps1     去敏自检（扫发布包 zip）
│  └─ make-shots.ps1     重拍 README 截图
├─ shots/                README 截图（均由假环境渲染，不含真实数据）
├─ docs/验收报告.md       验收记录（脱敏版）
├─ dist/README.md        发布包内 README（模板，同时打进 zip）
└─ LICENSE               MIT © 2026 aetherecho77
```

## 开发与测试

要求：Windows 10 / 11 x64，PowerShell 5.1（`powershell.exe`）。所有测试都在 `tests\fake-env` 假环境里跑（把 `USERPROFILE` / `LOCALAPPDATA` / `APPDATA` / `DSH_HOME` 都指到沙箱），**不碰真实 `~\.dsh`**。

```powershell
# 1) 核心验收（约 40 秒；其中一项失败重试 3 次各等 10 秒）
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run-tests.ps1
# 2) 界面层检查（真实表单 + 真实点击事件）
powershell -NoProfile -ExecutionPolicy Bypass -File tests\ui-checks.ps1
# 3) 重拍截图（可把假环境放到中性路径，截图里不出现仓库目录）
powershell -NoProfile -ExecutionPolicy Bypass -File tests\make-shots.ps1 -FakeEnv C:\dsh-kit-demo\fake-env
# 4) 打绿色包 + exe 安装包
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-dist.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-installer.ps1
# 5) 去敏自检（可另建 tests\grep-patterns.local.txt 放本机私有词，不入库）
powershell -NoProfile -ExecutionPolicy Bypass -File tests\grep-check.ps1
```

注意：`Kit*.ps1` 等脚本用 UTF-8 **带 BOM** 保存（PowerShell 5.1 对无 BOM 的 UTF-8 会按 ANSI 解析成乱码）。

验收结果摘要见 [docs/验收报告.md](docs/验收报告.md)。

## 许可

[MIT License](LICENSE) © 2026 aetherecho77

## 免责声明

本项目按「现状」提供，不附带任何明示或暗示的担保。数据救援 / 还原类工具存在固有风险，使用前请自行备份并先在可控环境中演练。因使用本工具造成的任何直接或间接损失，作者不承担责任。
