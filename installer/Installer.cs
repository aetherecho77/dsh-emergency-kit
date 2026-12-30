// DSH 急救箱 安装程序（单文件 exe，内嵌 payload zip）
// 编译：scripts\build-installer.ps1（csc .NET Framework 4.x，C# 5 语法）
// 用法：
//   DSH急救箱-安装包-v0.1.exe                 图形向导安装
//   ... /S [/D=目录] [/NODESKTOP] [/NOSTARTMENU] [/RUN]   静默安装
//   .../uninstall.exe /uninstall [/S]         卸载
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace DshKitInstaller
{
    internal static class Program
    {
        internal const string AppName = "DSH 急救箱";
        internal const string Version = "0.1.0";
        internal const string Publisher = "aetherecho77";
        internal const string RepoUrl = "https://github.com/aetherecho77/dsh-emergency-kit";
        internal const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\DSHEmergencyKit";
        private const string DataDirName = "DSH-Emergency-Kit";

        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false, uninstall = false, uninstallRun = false;
            bool noDesktop = false, noStartMenu = false, runAfter = false;
            string dir = null;
            string positional = null;
            foreach (string a in args)
            {
                string s = a.Trim();
                if (s.Length == 0) continue;
                if (s.Equals("/S", StringComparison.OrdinalIgnoreCase)) silent = true;
                else if (s.StartsWith("/D=", StringComparison.OrdinalIgnoreCase)) dir = s.Substring(3).Trim('"');
                else if (s.Equals("/uninstall", StringComparison.OrdinalIgnoreCase)) uninstall = true;
                else if (s.Equals("/uninstall-run", StringComparison.OrdinalIgnoreCase)) uninstallRun = true;
                else if (s.Equals("/NODESKTOP", StringComparison.OrdinalIgnoreCase)) noDesktop = true;
                else if (s.Equals("/NOSTARTMENU", StringComparison.OrdinalIgnoreCase)) noStartMenu = true;
                else if (s.Equals("/RUN", StringComparison.OrdinalIgnoreCase)) runAfter = true;
                else if (!s.StartsWith("/")) positional = s;
            }
            try
            {
                if (uninstall) return Uninstaller.DoUninstall(silent, dir);
                if (uninstallRun) return Uninstaller.DoUninstallRun(silent, positional ?? dir);
                if (silent)
                {
                    string target = string.IsNullOrEmpty(dir) ? DefaultInstallDir() : dir;
                    Installer.Install(target, !noDesktop, !noStartMenu, runAfter, null);
                    return 0;
                }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new InstallerForm());
                return 0;
            }
            catch (Exception ex)
            {
                Log("fatal: " + ex);
                if (!silent)
                {
                    MessageBox.Show("操作失败：" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
                return 1;
            }
        }

        internal static string DefaultInstallDir()
        {
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\DSH-Emergency-Kit");
        }

        internal static string PowerShellPath
        {
            get
            {
                string root = Environment.GetEnvironmentVariable("SystemRoot");
                if (string.IsNullOrEmpty(root)) root = @"C:\Windows";
                return Path.Combine(root, @"System32\WindowsPowerShell\v1.0\powershell.exe");
            }
        }

        internal static void Log(string line)
        {
            try
            {
                string p = Path.Combine(Path.GetTempPath(), "dsh-kit-setup.log");
                string msg = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + line + Environment.NewLine;
                File.AppendAllText(p, msg, new UTF8Encoding(false));
            }
            catch { }
        }
    }

    internal static class Installer
    {
        internal static void StartApp(string targetDir)
        {
            string ps1 = Path.Combine(targetDir, @"scripts\Kit.ps1");
            string shortcutArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ps1 + "\"";
            Process.Start(new ProcessStartInfo(Program.PowerShellPath, shortcutArgs) { WorkingDirectory = targetDir, UseShellExecute = false });
        }

        internal static void Install(string targetDir, bool createDesktop, bool createStartMenu, bool runAfter, Action<int, string> progress)
        {
            if (string.IsNullOrEmpty(targetDir) || targetDir.Trim().Length == 0) throw new Exception("安装位置不能为空");
            targetDir = Path.GetFullPath(targetDir.Trim().Trim('"'));
            Report(progress, 3, "准备安装 …");

            Assembly asm = Assembly.GetExecutingAssembly();
            string resName = null;
            foreach (string n in asm.GetManifestResourceNames())
            {
                if (n.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)) { resName = n; break; }
            }
            if (resName == null) throw new Exception("安装包内缺少载荷（payload）");

            if (!Directory.Exists(targetDir)) Directory.CreateDirectory(targetDir);
            Report(progress, 10, "正在释放程序文件 …");

            using (Stream res = asm.GetManifestResourceStream(resName))
            using (ZipArchive za = new ZipArchive(res, ZipArchiveMode.Read))
            {
                int total = 0;
                foreach (ZipArchiveEntry e in za.Entries)
                {
                    if (!e.FullName.Replace('\\', '/').EndsWith("/")) total++;
                }
                string prefix = null;
                bool first = true;
                foreach (ZipArchiveEntry e in za.Entries)
                {
                    string n = e.FullName.Replace('\\', '/');
                    if (n.EndsWith("/")) continue;
                    int idx = n.IndexOf('/');
                    if (idx <= 0) { prefix = ""; break; }
                    string seg = n.Substring(0, idx + 1);
                    if (first) { prefix = seg; first = false; }
                    else if (!n.StartsWith(prefix, StringComparison.Ordinal)) { prefix = ""; break; }
                }
                if (prefix == null) prefix = "";

                string rootFull = Path.GetFullPath(targetDir).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
                int done = 0;
                foreach (ZipArchiveEntry e in za.Entries)
                {
                    string n = e.FullName.Replace('\\', '/');
                    if (n.EndsWith("/")) continue;
                    if (prefix.Length > 0) n = n.Substring(prefix.Length);
                    if (n.Length == 0) continue;
                    string rel = n.Replace('/', Path.DirectorySeparatorChar);
                    string dest = Path.GetFullPath(Path.Combine(targetDir, rel));
                    if (!dest.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase)) throw new Exception("载荷条目路径非法：" + e.FullName);
                    string d = Path.GetDirectoryName(dest);
                    if (!Directory.Exists(d)) Directory.CreateDirectory(d);
                    using (Stream es = e.Open())
                    using (FileStream fs = File.Create(dest))
                    {
                        es.CopyTo(fs);
                    }
                    done++;
                    Report(progress, 10 + (int)(70.0 * done / Math.Max(1, total)), "正在释放 " + n);
                }
            }

            Report(progress, 84, "正在写入卸载程序 …");
            string self = Application.ExecutablePath;
            string uninst = Path.Combine(targetDir, "uninstall.exe");
            if (!string.Equals(Path.GetFullPath(self), Path.GetFullPath(uninst), StringComparison.OrdinalIgnoreCase))
            {
                File.Copy(self, uninst, true);
            }

            string psExe = Program.PowerShellPath;
            string shortcutArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + Path.Combine(targetDir, @"scripts\Kit.ps1") + "\"";

            Report(progress, 88, "正在创建快捷方式 …");
            if (createDesktop)
            {
                try { MakeShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Program.AppName + ".lnk"), psExe, shortcutArgs, targetDir, Program.AppName); }
                catch (Exception ex) { Program.Log("desktop shortcut failed: " + ex.Message); }
            }
            if (createStartMenu)
            {
                try { MakeShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), Program.AppName + ".lnk"), psExe, shortcutArgs, targetDir, Program.AppName); }
                catch (Exception ex) { Program.Log("start menu shortcut failed: " + ex.Message); }
            }

            Report(progress, 92, "正在写入卸载信息 …");
            long bytes = DirSize(targetDir);
            int sizeKb = (int)Math.Min(int.MaxValue, Math.Max(1, bytes / 1024));
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(Program.UninstallKey))
            {
                k.SetValue("DisplayName", Program.AppName);
                k.SetValue("DisplayVersion", Program.Version);
                k.SetValue("Publisher", Program.Publisher);
                k.SetValue("InstallLocation", targetDir);
                k.SetValue("UninstallString", "\"" + uninst + "\" /uninstall");
                k.SetValue("QuietUninstallString", "\"" + uninst + "\" /uninstall /S");
                k.SetValue("DisplayIcon", psExe + ",0");
                k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                k.SetValue("InstallDate", DateTime.Now.ToString("yyyyMMdd"));
                k.SetValue("EstimatedSize", sizeKb, RegistryValueKind.DWord);
                k.SetValue("URLInfoAbout", Program.RepoUrl);
            }

            Report(progress, 97, "正在完成 …");
            Program.Log("installed to " + targetDir + " desktop=" + createDesktop + " startmenu=" + createStartMenu + " run=" + runAfter);
            if (runAfter) StartApp(targetDir);
            Report(progress, 100, "安装完成");
        }

        private static long DirSize(string dir)
        {
            long sum = 0;
            foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
            {
                try { sum += new FileInfo(f).Length; } catch { }
            }
            return sum;
        }

        private static void MakeShortcut(string lnkPath, string targetPath, string arguments, string workDir, string desc)
        {
            string dir = Path.GetDirectoryName(lnkPath);
            if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) throw new Exception("WScript.Shell 不可用");
            object shell = Activator.CreateInstance(shellType);
            try
            {
                object sc = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
                Type scType = sc.GetType();
                scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { targetPath });
                scType.InvokeMember("Arguments", BindingFlags.SetProperty, null, sc, new object[] { arguments });
                scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { workDir });
                scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { targetPath + ",0" });
                scType.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { desc });
                scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, null);
            }
            finally
            {
                try { System.Runtime.InteropServices.Marshal.FinalReleaseComObject(shell); } catch { }
            }
        }

        private static void Report(Action<int, string> progress, int percent, string message)
        {
            Program.Log("[" + percent + "%] " + message);
            if (progress != null) progress(percent, message);
        }
    }

    internal static class Uninstaller
    {
        private static string RegistryInstallLocation()
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(Program.UninstallKey))
                {
                    if (k != null)
                    {
                        object v = k.GetValue("InstallLocation");
                        if (v != null) return Convert.ToString(v);
                    }
                }
            }
            catch { }
            return null;
        }

        private static void SafeDelete(string path)
        {
            try { if (File.Exists(path)) File.Delete(path); }
            catch (Exception ex) { Program.Log("delete failed: " + path + " :: " + ex.Message); }
        }

        private static void ScheduleSelfDelete(string tmpDir)
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", "/c ping -n 3 127.0.0.1 >nul & rmdir /s /q \"" + tmpDir + "\"");
                psi.CreateNoWindow = true;
                psi.UseShellExecute = false;
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                Process.Start(psi);
            }
            catch (Exception ex) { Program.Log("self delete schedule failed: " + ex.Message); }
        }

        internal static int DoUninstall(bool silent, string dir)
        {
            string target = dir;
            if (string.IsNullOrEmpty(target)) target = RegistryInstallLocation();
            if (string.IsNullOrEmpty(target)) target = Path.GetDirectoryName(Application.ExecutablePath);
            target = Path.GetFullPath(target.Trim().Trim('"'));
            if (!silent)
            {
                DialogResult r = MessageBox.Show(
                    "确定要卸载 " + Program.AppName + " 吗？\n\n" +
                    "· 只会删除程序目录、快捷方式和卸载项；\n" +
                    "· 你的绑定信息（%LOCALAPPDATA%\\DSH-Emergency-Kit）以及救援包目录（DSH急救包）不会被删除。",
                    "卸载 " + Program.AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question);
                if (r != DialogResult.OK) return 0;
            }
            string tmpDir = Path.Combine(Path.GetTempPath(), "dsh-kit-uninstall-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(tmpDir);
            string tmpExe = Path.Combine(tmpDir, "uninstall-run.exe");
            File.Copy(Application.ExecutablePath, tmpExe, true);
            string args = "/uninstall-run \"" + target + "\"" + (silent ? " /S" : "");
            Process.Start(new ProcessStartInfo(tmpExe, args) { UseShellExecute = false });
            Program.Log("uninstall spawned: " + target);
            return 0;
        }

        internal static int DoUninstallRun(bool silent, string target)
        {
            Program.Log("uninstall-run start: " + target);
            try
            {
                if (string.IsNullOrEmpty(target)) throw new Exception("没有指定安装目录");
                target = Path.GetFullPath(target.Trim().Trim('"'));
                Thread.Sleep(1500);
                SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Program.AppName + ".lnk"));
                SafeDelete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), Program.AppName + ".lnk"));
                try { Registry.CurrentUser.DeleteSubKeyTree(Program.UninstallKey, false); }
                catch (Exception ex) { Program.Log("delete uninstall key failed: " + ex.Message); }
                for (int i = 0; i < 20; i++)
                {
                    try
                    {
                        if (Directory.Exists(target)) Directory.Delete(target, true);
                        if (!Directory.Exists(target)) break;
                    }
                    catch (Exception ex)
                    {
                        if (i == 19) Program.Log("delete target failed: " + ex.Message);
                        Thread.Sleep(400);
                    }
                }
                Program.Log("uninstall-run done: dirExists=" + Directory.Exists(target));
                if (!silent)
                {
                    MessageBox.Show("已卸载 " + Program.AppName + "。\n\n绑定信息与救援包仍保留在 %LOCALAPPDATA%\\DSH-Emergency-Kit 与你的救援包目录，不会被删除。",
                        Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
                ScheduleSelfDelete(Path.GetDirectoryName(Application.ExecutablePath));
                return 0;
            }
            catch (Exception ex)
            {
                Program.Log("uninstall-run failed: " + ex);
                if (!silent) MessageBox.Show("卸载时出错：" + ex.Message, Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }

    internal sealed class InstallerForm : Form
    {
        private TextBox _txtDir;
        private CheckBox _chkDesktop, _chkStartMenu, _chkRun;
        private ProgressBar _bar;
        private Label _lblStatus;
        private Button _btnInstall, _btnCancel, _btnBrowse;
        private bool _installing;

        public InstallerForm()
        {
            Text = Program.AppName + " 安装程序  v" + Program.Version;
            Font = new Font("Microsoft YaHei UI", 9F);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(600, 430);
            BackColor = Color.FromArgb(250, 250, 250);

            Label title = new Label();
            title.Text = Program.AppName + " · 安装程序";
            title.Font = new Font("Microsoft YaHei UI", 18F, FontStyle.Bold);
            title.Location = new Point(24, 18);
            title.AutoSize = true;
            Controls.Add(title);

            Label sub = new Label();
            sub.Text = "清数据前先抢救，装坏了还能活回来 —— 非官方社区工具，开源 MIT 协议";
            sub.ForeColor = Color.FromArgb(100, 100, 100);
            sub.Location = new Point(26, 60);
            sub.AutoSize = true;
            Controls.Add(sub);

            Label lblWhere = new Label();
            lblWhere.Text = "安装位置";
            lblWhere.Location = new Point(26, 96);
            lblWhere.AutoSize = true;
            Controls.Add(lblWhere);

            _txtDir = new TextBox();
            _txtDir.Left = 26; _txtDir.Top = 118; _txtDir.Width = 452;
            _txtDir.Text = Program.DefaultInstallDir();
            Controls.Add(_txtDir);

            _btnBrowse = new Button();
            _btnBrowse.Text = "浏览…";
            _btnBrowse.Left = 488; _btnBrowse.Top = 117; _btnBrowse.Width = 86; _btnBrowse.Height = 26;
            _btnBrowse.Click += OnBrowse;
            Controls.Add(_btnBrowse);

            _chkDesktop = new CheckBox();
            _chkDesktop.Text = "创建桌面快捷方式";
            _chkDesktop.Checked = true;
            _chkDesktop.Location = new Point(26, 158);
            _chkDesktop.AutoSize = true;
            Controls.Add(_chkDesktop);

            _chkStartMenu = new CheckBox();
            _chkStartMenu.Text = "在开始菜单中创建快捷方式";
            _chkStartMenu.Checked = true;
            _chkStartMenu.Location = new Point(26, 184);
            _chkStartMenu.AutoSize = true;
            Controls.Add(_chkStartMenu);

            _chkRun = new CheckBox();
            _chkRun.Text = "安装完成后立即启动 " + Program.AppName;
            _chkRun.Checked = true;
            _chkRun.Location = new Point(26, 210);
            _chkRun.AutoSize = true;
            Controls.Add(_chkRun);

            Label info = new Label();
            info.Text = "安装内容：DSH急救箱.cmd、scripts\\Kit.ps1 / KitCore.ps1 / KitUi.ps1、README.md\n" +
                        "卸载：Windows 设置 → 应用 → DSH 急救箱；卸载不会删除绑定信息与救援包。";
            info.ForeColor = Color.FromArgb(110, 110, 110);
            info.Location = new Point(26, 244);
            info.AutoSize = true;
            Controls.Add(info);

            _bar = new ProgressBar();
            _bar.Left = 26; _bar.Top = 304; _bar.Width = 548; _bar.Height = 18;
            _bar.Minimum = 0; _bar.Maximum = 100;
            Controls.Add(_bar);

            _lblStatus = new Label();
            _lblStatus.Text = "点击「安装」开始。";
            _lblStatus.Left = 26; _lblStatus.Top = 330; _lblStatus.Width = 548; _lblStatus.Height = 20;
            Controls.Add(_lblStatus);

            _btnInstall = new Button();
            _btnInstall.Text = "安装";
            _btnInstall.Left = 390; _btnInstall.Top = 374; _btnInstall.Width = 120; _btnInstall.Height = 34;
            _btnInstall.BackColor = Color.FromArgb(214, 64, 52);
            _btnInstall.ForeColor = Color.White;
            _btnInstall.FlatStyle = FlatStyle.Flat;
            _btnInstall.FlatAppearance.BorderSize = 0;
            _btnInstall.Click += OnInstall;
            Controls.Add(_btnInstall);

            _btnCancel = new Button();
            _btnCancel.Text = "取消";
            _btnCancel.Left = 520; _btnCancel.Top = 374; _btnCancel.Width = 66; _btnCancel.Height = 34;
            _btnCancel.Click += delegate { Close(); };
            Controls.Add(_btnCancel);

            LinkLabel repo = new LinkLabel();
            repo.Text = "github.com/aetherecho77/dsh-emergency-kit";
            repo.Left = 26; repo.Top = 384; repo.AutoSize = true;
            repo.LinkClicked += delegate { try { Process.Start(Program.RepoUrl); } catch { } };
            Controls.Add(repo);

            AcceptButton = _btnInstall;
            CancelButton = _btnCancel;
        }

        private void OnBrowse(object sender, EventArgs e)
        {
            using (FolderBrowserDialog dlg = new FolderBrowserDialog())
            {
                dlg.Description = "选择安装位置";
                if (Directory.Exists(_txtDir.Text)) dlg.SelectedPath = _txtDir.Text;
                if (dlg.ShowDialog(this) == DialogResult.OK) _txtDir.Text = dlg.SelectedPath;
            }
        }

        private void OnInstall(object sender, EventArgs e)
        {
            if (_installing) return;
            string dir = _txtDir.Text.Trim();
            if (dir.Length == 0)
            {
                MessageBox.Show("请先选择安装位置。", Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            _installing = true;
            _btnInstall.Enabled = false; _btnBrowse.Enabled = false; _txtDir.Enabled = false;
            _chkDesktop.Enabled = false; _chkStartMenu.Enabled = false; _chkRun.Enabled = false;
            bool runAfter = _chkRun.Checked;
            try
            {
                Installer.Install(dir, _chkDesktop.Checked, _chkStartMenu.Checked, false, delegate(int p, string msg)
                {
                    _bar.Value = Math.Min(100, Math.Max(0, p));
                    _lblStatus.Text = msg;
                    Application.DoEvents();
                });
                _installing = false;
                MessageBox.Show("安装完成。\n\n程序目录：" + dir + "\n可在开始菜单或桌面找到「" + Program.AppName + "」。\n卸载：Windows 设置 → 应用 → " + Program.AppName + "。",
                    Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                if (runAfter) Installer.StartApp(dir);
                Close();
            }
            catch (Exception ex)
            {
                _installing = false;
                _btnInstall.Enabled = true; _btnBrowse.Enabled = true; _txtDir.Enabled = true;
                _chkDesktop.Enabled = true; _chkStartMenu.Enabled = true; _chkRun.Enabled = true;
                Program.Log("install failed: " + ex);
                MessageBox.Show("安装失败：" + ex.Message, Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}
