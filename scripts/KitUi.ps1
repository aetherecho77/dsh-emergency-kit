# =====================================================================
# DSH 急救箱 · 用户态空壳版 —— WinForms 界面
# ---------------------------------------------------------------------
# 所有表单都做成「构建函数返回 Form 对象」，由 Show-KitApp 负责显示；
# 测试 / 截图脚本也可以直接拿 Form 对象渲染（DrawToBitmap）。
# 注意：PowerShell 事件脚本块不捕获局部变量 —— 凡事件里用到的控件一律放 $script:。
# =====================================================================

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$script:UiBg      = [System.Drawing.ColorTranslator]::FromHtml('#1B1C1E')
$script:UiFg      = [System.Drawing.ColorTranslator]::FromHtml('#E8E8E8')
$script:UiDim     = [System.Drawing.ColorTranslator]::FromHtml('#9A9A9A')
$script:UiBox     = [System.Drawing.ColorTranslator]::FromHtml('#111214')
$script:UiRed     = [System.Drawing.ColorTranslator]::FromHtml('#C0392B')
$script:UiOrange  = [System.Drawing.ColorTranslator]::FromHtml('#D35400')
$script:UiGreen   = [System.Drawing.ColorTranslator]::FromHtml('#1E8449')
$script:UiGray    = [System.Drawing.ColorTranslator]::FromHtml('#34363B')
$script:UiGrayFg  = [System.Drawing.ColorTranslator]::FromHtml('#7A7C82')
$script:UiGreen2  = [System.Drawing.ColorTranslator]::FromHtml('#2ECC71')
$script:UiOrange2 = [System.Drawing.ColorTranslator]::FromHtml('#E67E22')
$script:UiRed2    = [System.Drawing.ColorTranslator]::FromHtml('#E74C3C')
$script:UiDarkBtn = [System.Drawing.ColorTranslator]::FromHtml('#3A3C41')

function New-UiFont {
  param([single]$Size = 9.5, [bool]$Bold = $false)
  $style = [System.Drawing.FontStyle]::Regular
  if ($Bold) { $style = [System.Drawing.FontStyle]::Bold }
  return New-Object System.Drawing.Font('Microsoft YaHei UI', $Size, $style)
}

function New-UiLabel {
  param([string]$Text = '', [int]$X = 0, [int]$Y = 0, [int]$W = 100, [int]$H = 20, [single]$Size = 9.5, [bool]$Bold = $false, $Color = $null, [bool]$Ellipsis = $false)
  $l = New-Object System.Windows.Forms.Label
  $l.Text = $Text
  $l.Location = New-Object System.Drawing.Point($X, $Y)
  $l.Size = New-Object System.Drawing.Size($W, $H)
  $l.Font = New-UiFont -Size $Size -Bold $Bold
  if ($Color) { $l.ForeColor = $Color } else { $l.ForeColor = $script:UiFg }
  $l.BackColor = [System.Drawing.Color]::Transparent
  $l.AutoSize = $false
  if ($Ellipsis) { $l.AutoEllipsis = $true }
  return $l
}

function Set-UiButton {
  param($Btn, [string]$Text, $Color, [single]$Size = 10.5)
  $Btn.Text = $Text
  $Btn.FlatStyle = 'Flat'
  $Btn.FlatAppearance.BorderSize = 0
  $Btn.BackColor = $Color
  $Btn.ForeColor = [System.Drawing.Color]::White
  $Btn.Font = New-UiFont -Size $Size -Bold $true
  $Btn.Cursor = 'Hand'
  $Btn.UseVisualStyleBackColor = $false
}

function Set-UiBtnEnabled {
  param($Btn, [bool]$Enabled, $Color)
  $Btn.Enabled = $Enabled
  if ($Enabled) {
    $Btn.BackColor = $Color
    $Btn.ForeColor = [System.Drawing.Color]::White
  } else {
    $Btn.BackColor = $script:UiGray
    $Btn.ForeColor = $script:UiGrayFg
  }
}

# =====================================================================
# 绑定向导
# =====================================================================
$script:WizForm = $null
$script:WizTbExe = $null
$script:WizTbHome = $null
$script:WizTbWs = $null
$script:WizTbRescue = $null
$script:WizLblVal = $null
$script:WizBtnBind = $null

function New-KitWizardForm {
  param([object]$Probe = $null, [object]$Binding = $null)
  if (-not $Probe) { $Probe = Invoke-KitProbe }

  $form = New-Object System.Windows.Forms.Form
  $form.Text = '绑定向导 —— DSH 急救箱'
  $form.ClientSize = New-Object System.Drawing.Size(820, 600)
  $form.StartPosition = 'CenterParent'
  $form.FormBorderStyle = 'FixedSingle'
  $form.MaximizeBox = $false
  $form.MinimizeBox = $false
  $form.BackColor = $script:UiBg
  $form.ForeColor = $script:UiFg
  $form.Font = New-UiFont -Size 9.5
  $form.Tag = $null
  $script:WizForm = $form

  $form.Controls.Add((New-UiLabel -Text '绑定向导：找到你电脑上的 DSH' -X 20 -Y 14 -W 780 -H 34 -Size 16 -Bold $true))
  $form.Controls.Add((New-UiLabel -Text '第一次使用需要把本机的 DSH 绑进来。只读取路径、版本和会话数量 —— 不读取、不上传任何数据或密钥。' -X 20 -Y 52 -W 780 -H 20 -Size 9 -Color $script:UiDim))

  # ---------------- 探测结果卡片 ----------------
  $card = New-Object System.Windows.Forms.Panel
  $card.Location = New-Object System.Drawing.Point(20, 80)
  $card.Size = New-Object System.Drawing.Size(780, 180)
  $card.BackColor = $script:UiBox
  $form.Controls.Add($card)

  if ($Probe.found) {
    $card.Controls.Add((New-UiLabel -Text '● 已找到本机 DSH' -X 16 -Y 10 -W 400 -H 24 -Size 11.5 -Bold $true -Color $script:UiGreen2))
    $card.Controls.Add((New-UiLabel -Text '版本' -X 16 -Y 42 -W 84 -H 20 -Size 9 -Color $script:UiDim))
    $card.Controls.Add((New-UiLabel -Text ([string]$Probe.version) -X 104 -Y 42 -W 660 -H 20 -Size 9 -Ellipsis $true))
    $card.Controls.Add((New-UiLabel -Text '程序' -X 16 -Y 66 -W 84 -H 20 -Size 9 -Color $script:UiDim))
    $card.Controls.Add((New-UiLabel -Text ([string]$Probe.exePath) -X 104 -Y 66 -W 660 -H 20 -Size 9 -Ellipsis $true))
    $card.Controls.Add((New-UiLabel -Text '数据' -X 16 -Y 90 -W 84 -H 20 -Size 9 -Color $script:UiDim))
    $card.Controls.Add((New-UiLabel -Text ([string]$Probe.dshHome) -X 104 -Y 90 -W 660 -H 20 -Size 9 -Ellipsis $true))
    $latestTxt = '（无会话文件）'
    if ($Probe.latestSession) {
      try { $latestTxt = ([datetime]$Probe.latestSession).ToString('yyyy-MM-dd HH:mm') } catch { }
    }
    $card.Controls.Add((New-UiLabel -Text '会话' -X 16 -Y 114 -W 84 -H 20 -Size 9 -Color $script:UiDim))
    $card.Controls.Add((New-UiLabel -Text ("sessions {0} 个，最近会话 {1}" -f [int]$Probe.sessionCount, $latestTxt) -X 104 -Y 114 -W 660 -H 20 -Size 9))
    $card.Controls.Add((New-UiLabel -Text '安装包缓存' -X 16 -Y 138 -W 84 -H 20 -Size 9 -Color $script:UiDim))
    if ($Probe.setupCache) {
      $card.Controls.Add((New-UiLabel -Text ('有  ' + [string]$Probe.setupCache) -X 104 -Y 138 -W 660 -H 20 -Size 9 -Ellipsis $true))
    } else {
      $card.Controls.Add((New-UiLabel -Text '无（还魂时需从官方下载 setup-<版本>.exe 并手动指定；也可只还原数据）' -X 104 -Y 138 -W 660 -H 20 -Size 9 -Color $script:UiDim))
    }
  } else {
    $card.Controls.Add((New-UiLabel -Text '● 没有自动探测到本机 DSH' -X 16 -Y 12 -W 500 -H 24 -Size 11.5 -Bold $true -Color $script:UiOrange2))
    $card.Controls.Add((New-UiLabel -Text ([string]$Probe.note) -X 16 -Y 46 -W 740 -H 20 -Size 9.5 -Color $script:UiFg))
    $card.Controls.Add((New-UiLabel -Text '请手动选择 DeepSeek Harness.exe 和 .dsh 数据目录（下面两行）；选好后点「用这个绑定」。' -X 16 -Y 72 -W 740 -H 20 -Size 9 -Color $script:UiDim))
    $card.Controls.Add((New-UiLabel -Text '提示：默认安装位置在 LocalAppData\Programs\DeepSeek Harness\，数据目录在用户目录的 .dsh。' -X 16 -Y 98 -W 740 -H 20 -Size 9 -Color $script:UiDim))
  }

  # ---------------- 选择行 ----------------
  $form.Controls.Add((New-UiLabel -Text '当前选择（自动探测不对时可以手动改）' -X 20 -Y 270 -W 500 -H 20 -Size 9 -Color $script:UiDim))

  $script:WizTbExe = New-Object System.Windows.Forms.TextBox
  $script:WizTbExe.Location = New-Object System.Drawing.Point(120, 298); $script:WizTbExe.Size = New-Object System.Drawing.Size(556, 24)
  $script:WizTbExe.ReadOnly = $true; $script:WizTbExe.BackColor = $script:UiBox; $script:WizTbExe.ForeColor = $script:UiFg; $script:WizTbExe.BorderStyle = 'FixedSingle'
  $script:WizTbHome = New-Object System.Windows.Forms.TextBox
  $script:WizTbHome.Location = New-Object System.Drawing.Point(120, 334); $script:WizTbHome.Size = New-Object System.Drawing.Size(556, 24)
  $script:WizTbHome.ReadOnly = $true; $script:WizTbHome.BackColor = $script:UiBox; $script:WizTbHome.ForeColor = $script:UiFg; $script:WizTbHome.BorderStyle = 'FixedSingle'
  $script:WizTbWs = New-Object System.Windows.Forms.TextBox
  $script:WizTbWs.Location = New-Object System.Drawing.Point(120, 370); $script:WizTbWs.Size = New-Object System.Drawing.Size(556, 24)
  $script:WizTbWs.ReadOnly = $true; $script:WizTbWs.BackColor = $script:UiBox; $script:WizTbWs.ForeColor = $script:UiFg; $script:WizTbWs.BorderStyle = 'FixedSingle'
  $script:WizTbRescue = New-Object System.Windows.Forms.TextBox
  $script:WizTbRescue.Location = New-Object System.Drawing.Point(120, 406); $script:WizTbRescue.Size = New-Object System.Drawing.Size(556, 24)
  $script:WizTbRescue.ReadOnly = $true; $script:WizTbRescue.BackColor = $script:UiBox; $script:WizTbRescue.ForeColor = $script:UiFg; $script:WizTbRescue.BorderStyle = 'FixedSingle'

  $form.Controls.Add((New-UiLabel -Text '程序（exe）' -X 20 -Y 301 -W 98 -H 20 -Size 8.5 -Color $script:UiDim))
  $form.Controls.Add((New-UiLabel -Text '数据目录（.dsh）' -X 20 -Y 337 -W 98 -H 20 -Size 8.5 -Color $script:UiDim))
  $form.Controls.Add((New-UiLabel -Text '工作区记忆' -X 20 -Y 373 -W 98 -H 20 -Size 8.5 -Color $script:UiDim))
  $form.Controls.Add((New-UiLabel -Text '救援包目录' -X 20 -Y 409 -W 98 -H 20 -Size 8.5 -Color $script:UiDim))
  $form.Controls.Add($script:WizTbExe); $form.Controls.Add($script:WizTbHome); $form.Controls.Add($script:WizTbWs); $form.Controls.Add($script:WizTbRescue)
  foreach ($tb in @($script:WizTbExe, $script:WizTbHome, $script:WizTbWs, $script:WizTbRescue)) { $tb.TabStop = $false }

  $btnPickExe = New-Object System.Windows.Forms.Button
  $btnPickExe.Location = New-Object System.Drawing.Point(686, 296); $btnPickExe.Size = New-Object System.Drawing.Size(114, 28)
  Set-UiButton $btnPickExe '选择…' $script:UiDarkBtn 9
  $btnPickExe.ForeColor = $script:UiFg
  $btnPickHome = New-Object System.Windows.Forms.Button
  $btnPickHome.Location = New-Object System.Drawing.Point(686, 332); $btnPickHome.Size = New-Object System.Drawing.Size(114, 28)
  Set-UiButton $btnPickHome '选择…' $script:UiDarkBtn 9
  $btnPickHome.ForeColor = $script:UiFg
  $btnPickWs = New-Object System.Windows.Forms.Button
  $btnPickWs.Location = New-Object System.Drawing.Point(686, 368); $btnPickWs.Size = New-Object System.Drawing.Size(114, 28)
  Set-UiButton $btnPickWs '更改…' $script:UiDarkBtn 9
  $btnPickWs.ForeColor = $script:UiFg
  $btnPickRescue = New-Object System.Windows.Forms.Button
  $btnPickRescue.Location = New-Object System.Drawing.Point(686, 404); $btnPickRescue.Size = New-Object System.Drawing.Size(114, 28)
  Set-UiButton $btnPickRescue '更改…' $script:UiDarkBtn 9
  $btnPickRescue.ForeColor = $script:UiFg
  $form.Controls.Add($btnPickExe); $form.Controls.Add($btnPickHome); $form.Controls.Add($btnPickWs); $form.Controls.Add($btnPickRescue)

  # ---------------- 预填 ----------------
  if ($Binding) {
    $script:WizTbExe.Text = [string]$Binding.dshExe
    $script:WizTbHome.Text = [string]$Binding.dshHome
    $script:WizTbWs.Text = [string]$Binding.wsDsh
    $script:WizTbRescue.Text = [string]$Binding.rescueDir
  } else {
    if ($Probe.found) {
      $script:WizTbExe.Text = [string]$Probe.exePath
      $script:WizTbHome.Text = [string]$Probe.dshHome
    }
    if ($Probe.wsDsh) { $script:WizTbWs.Text = [string]$Probe.wsDsh } else { $script:WizTbWs.Text = Get-KitWsDshDefault }
    $script:WizTbRescue.Text = Get-KitRescueDirDefault
  }

  $script:WizLblVal = New-UiLabel -Text '' -X 20 -Y 438 -W 780 -H 40 -Size 9.5 -Color $script:UiRed2
  $form.Controls.Add($script:WizLblVal)

  $script:WizBtnBind = New-Object System.Windows.Forms.Button
  $script:WizBtnBind.Location = New-Object System.Drawing.Point(600, 520); $script:WizBtnBind.Size = New-Object System.Drawing.Size(200, 46)
  Set-UiButton $script:WizBtnBind '用这个绑定' $script:UiGreen 11
  $form.Controls.Add($script:WizBtnBind)

  $btnCancel = New-Object System.Windows.Forms.Button
  $btnCancel.Location = New-Object System.Drawing.Point(480, 520); $btnCancel.Size = New-Object System.Drawing.Size(104, 46)
  Set-UiButton $btnCancel '取消' $script:UiDarkBtn 10
  $btnCancel.ForeColor = $script:UiFg
  $form.Controls.Add($btnCancel)

  # ---------------- 事件（只引用 $script: 变量，避免局部作用域丢失） ----------------
  $btnPickExe.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Title = '选择 DeepSeek Harness.exe'
    $ofd.Filter = 'DeepSeek Harness.exe|DeepSeek Harness.exe|程序 (*.exe)|*.exe'
    if ($script:WizTbExe.Text) { try { $ofd.InitialDirectory = Split-Path -Parent $script:WizTbExe.Text } catch { } }
    if ($ofd.ShowDialog($script:WizForm) -eq [System.Windows.Forms.DialogResult]::OK) {
      $script:WizTbExe.Text = $ofd.FileName
      $script:WizTbExe.SelectionStart = 0
      $script:WizLblVal.Text = ''
    }
  })
  $btnPickHome.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = '选择 DSH 数据目录（通常是用户目录下的 .dsh 文件夹）'
    if ($script:WizTbHome.Text) { $fbd.SelectedPath = $script:WizTbHome.Text }
    if ($fbd.ShowDialog($script:WizForm) -eq [System.Windows.Forms.DialogResult]::OK) {
      $script:WizTbHome.Text = $fbd.SelectedPath
      $script:WizTbHome.SelectionStart = 0
      $script:WizLblVal.Text = ''
    }
  })
  $btnPickWs.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = '选择工作区记忆目录（default-workspace\.dsh\memory）'
    if ($script:WizTbWs.Text) { $fbd.SelectedPath = $script:WizTbWs.Text }
    if ($fbd.ShowDialog($script:WizForm) -eq [System.Windows.Forms.DialogResult]::OK) { $script:WizTbWs.Text = $fbd.SelectedPath; $script:WizTbWs.SelectionStart = 0 }
  })
  $btnPickRescue.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.Description = '选择救援包保存目录（建议放在数据盘或用户目录下）'
    if ($script:WizTbRescue.Text) { $fbd.SelectedPath = $script:WizTbRescue.Text }
    if ($fbd.ShowDialog($script:WizForm) -eq [System.Windows.Forms.DialogResult]::OK) { $script:WizTbRescue.Text = $fbd.SelectedPath; $script:WizTbRescue.SelectionStart = 0 }
  })
  $script:WizBtnBind.Add_Click({
    $err = Test-KitBindInput -ExePath $script:WizTbExe.Text -DshHome $script:WizTbHome.Text
    if ($err) { $script:WizLblVal.Text = '✗ ' + $err; return }
    try {
      $b = New-KitBinding -ExePath $script:WizTbExe.Text -DshHome $script:WizTbHome.Text -WsDsh $script:WizTbWs.Text -SetupCache '' -RescueDir $script:WizTbRescue.Text
      Write-KitBinding -Binding $b
      $script:WizForm.Tag = $b
      $script:WizForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
      $script:WizForm.Close()
    } catch {
      $script:WizLblVal.Text = '✗ 绑定失败：' + $_.Exception.Message
    }
  })
  $btnCancel.Add_Click({
    $script:WizForm.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $script:WizForm.Close()
  })

  $form.Add_Shown({
    foreach ($tb in @($script:WizTbExe, $script:WizTbHome, $script:WizTbWs, $script:WizTbRescue)) {
      try { $tb.SelectionStart = 0; $tb.SelectionLength = 0 } catch { }
    }
    try { $script:WizForm.ActiveControl = $script:WizBtnBind } catch { }
  })

  return $form
}

# =====================================================================
# 还魂确认框
# =====================================================================
$script:DlgForm = $null
$script:DlgChkDrill = $null
$script:DlgChkSkip = $null
$script:DlgChkStart = $null
$script:DlgBtnOk = $null

function New-KitRestoreDialog {
  param([object]$Binding, [string]$ZipPath, [bool]$DisableIm = $false, [bool]$SkipReinstall = $false, [bool]$StartDsh = $true)

  $form = New-Object System.Windows.Forms.Form
  $form.Text = '借尸还魂 —— 确认'
  $form.ClientSize = New-Object System.Drawing.Size(700, 520)
  $form.StartPosition = 'CenterParent'
  $form.FormBorderStyle = 'FixedSingle'
  $form.MaximizeBox = $false
  $form.MinimizeBox = $false
  $form.BackColor = $script:UiBg
  $form.ForeColor = $script:UiFg
  $form.Font = New-UiFont -Size 9.5
  $form.Tag = $null
  $script:DlgForm = $form

  $form.Controls.Add((New-UiLabel -Text '③ 借尸还魂 —— 确认' -X 20 -Y 14 -W 660 -H 32 -Size 15 -Bold $true -Color $script:UiGreen2))

  $ver = [string]$Binding.dshVersion
  $lines = @(
    ('救援包：' + $ZipPath),
    '',
    '将按顺序做完下面几步（旧东西全部改名留底，不删除任何文件）：',
    '  1) 旧 DSH 程序目录改名留底（.pre-restore-时间戳，不调官方卸载器）',
    ('  2) 用官方安装包 setup-' + $ver + '.exe 静默重装（/S；失败自动把旧目录改回来，数据未动）'),
    '  3) 把救援包解回数据目录（现有 .dsh 会先改名 .blank-时间戳 留底）',
    '  4) 核验 sessions 数 > 0，并按下面选项决定是否启动 DSH',
    '  5) 若勾选「演练模式」：把 integrations 下的 IM 通道改名 .disabled-drill'
  )
  $body = New-UiLabel -Text ($lines -join "`r`n") -X 20 -Y 54 -W 660 -H 170 -Size 9.5
  $form.Controls.Add($body)

  $script:DlgChkDrill = New-Object System.Windows.Forms.CheckBox
  $script:DlgChkDrill.Text = '这是异机 / 演练还魂（禁用微信等 IM 通道，防串台）'
  $script:DlgChkDrill.Location = New-Object System.Drawing.Point(24, 236); $script:DlgChkDrill.Size = New-Object System.Drawing.Size(640, 24)
  $script:DlgChkDrill.ForeColor = $script:UiFg; $script:DlgChkDrill.BackColor = [System.Drawing.Color]::Transparent
  $script:DlgChkDrill.Checked = $DisableIm
  $form.Controls.Add($script:DlgChkDrill)

  $script:DlgChkSkip = New-Object System.Windows.Forms.CheckBox
  $script:DlgChkSkip.Text = '跳过重装，只还原数据（测试模式，不重装程序）'
  $script:DlgChkSkip.Location = New-Object System.Drawing.Point(24, 266); $script:DlgChkSkip.Size = New-Object System.Drawing.Size(640, 24)
  $script:DlgChkSkip.ForeColor = $script:UiFg; $script:DlgChkSkip.BackColor = [System.Drawing.Color]::Transparent
  $script:DlgChkSkip.Checked = $SkipReinstall
  $form.Controls.Add($script:DlgChkSkip)

  $script:DlgChkStart = New-Object System.Windows.Forms.CheckBox
  $script:DlgChkStart.Text = '还魂完成后启动 DSH'
  $script:DlgChkStart.Location = New-Object System.Drawing.Point(24, 296); $script:DlgChkStart.Size = New-Object System.Drawing.Size(640, 24)
  $script:DlgChkStart.ForeColor = $script:UiFg; $script:DlgChkStart.BackColor = [System.Drawing.Color]::Transparent
  $script:DlgChkStart.Checked = $StartDsh
  $form.Controls.Add($script:DlgChkStart)

  $note = New-UiLabel -Text '提示：正式本机还魂不要勾「演练模式」；只有异机 / 克隆机 / VM 演练才勾（否则副本会拿旧凭据抢同一个微信号）。' -X 24 -Y 330 -W 650 -H 36 -Size 8.5 -Color $script:UiDim
  $form.Controls.Add($note)

  $script:DlgBtnOk = New-Object System.Windows.Forms.Button
  $script:DlgBtnOk.Location = New-Object System.Drawing.Point(480, 450); $script:DlgBtnOk.Size = New-Object System.Drawing.Size(200, 46)
  Set-UiButton $script:DlgBtnOk '开始还魂' $script:UiGreen 11
  $form.Controls.Add($script:DlgBtnOk)

  $btnCancel = New-Object System.Windows.Forms.Button
  $btnCancel.Location = New-Object System.Drawing.Point(360, 450); $btnCancel.Size = New-Object System.Drawing.Size(104, 46)
  Set-UiButton $btnCancel '取消' $script:UiDarkBtn 10
  $btnCancel.ForeColor = $script:UiFg
  $form.Controls.Add($btnCancel)

  $syncStart = {
    if ($script:DlgChkSkip.Checked) {
      $script:DlgChkStart.Checked = $false
      $script:DlgChkStart.Enabled = $false
      $script:DlgChkStart.ForeColor = $script:UiGrayFg
    } else {
      $script:DlgChkStart.Enabled = $true
      $script:DlgChkStart.ForeColor = $script:UiFg
    }
  }
  $script:DlgChkSkip.Add_CheckedChanged($syncStart)
  if ($script:DlgChkSkip.Checked) { & $syncStart }

  $script:DlgBtnOk.Add_Click({
    $script:DlgForm.Tag = @{
      disableIm     = [bool]$script:DlgChkDrill.Checked
      skipReinstall = [bool]$script:DlgChkSkip.Checked
      startDsh      = [bool]$script:DlgChkStart.Checked
    }
    $script:DlgForm.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $script:DlgForm.Close()
  })
  $btnCancel.Add_Click({
    $script:DlgForm.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $script:DlgForm.Close()
  })

  return $form
}

# =====================================================================
# 帮助 / 关于
# =====================================================================
$script:HlpForm = $null
function New-KitHelpDialog {
  $form = New-Object System.Windows.Forms.Form
  $form.Text = '帮助 / 关于 —— DSH 急救箱'
  $form.ClientSize = New-Object System.Drawing.Size(660, 520)
  $form.StartPosition = 'CenterParent'
  $form.FormBorderStyle = 'FixedSingle'
  $form.MaximizeBox = $false
  $form.MinimizeBox = $false
  $form.BackColor = $script:UiBg
  $form.ForeColor = $script:UiFg
  $form.Font = New-UiFont -Size 9.5
  $script:HlpForm = $form

  $form.Controls.Add((New-UiLabel -Text 'DSH 急救箱 · 用户态空壳版 v0.1' -X 20 -Y 14 -W 620 -H 30 -Size 14 -Bold $true))
  $txt = @(
    '非官方工具：与 DeepSeek 官方无关，是社区兜底工具。',
    '',
    '【三个按钮】',
    '  ① 抢救：把 ~\.dsh 的会话 / 记忆 / storages / 技能 / 配置 / 依赖 打成救援包，',
    '     逐项校验 + sha256；进度条 100% 且校验通过，才允许下一步。',
    '  ② 清除：把 ~\.dsh 整个改名隔离成 .dsh.quarantine-时间戳 —— 不删除任何文件。',
    '     只有四条件同时满足才亮：救援包有效 · 包 ≤30 分钟 · 抢救后数据没再动 · DSH 已退出。',
    '  ③ 借尸还魂：旧程序目录改名 .pre-restore-时间戳 留底（不调官方卸载器）→ 官方安装包',
    '     静默重装（/S，失败自动改回旧目录）→ 救援包解回数据目录（现有 .dsh 改名 .blank-时间戳）',
    '     → 核验 sessions > 0 → 按选项启动 DSH。',
    '',
    '【演练模式】异机 / 克隆机 / VM 还魂请勾「这是异机/演练还魂」：会把 integrations 下的',
    '  微信等 IM 通道改名 .disabled-drill，防止副本拿旧凭据抢同一个微信号。正式本机还魂不要勾。',
    '',
    '【隐私】不联网、不上传、无遥测。binding.json 只存路径 / 版本 / 时间，不存任何密钥。',
    '  救援包内含会话原文与凭据文件，只保存在你选的本地目录，请勿外传。',
    '',
    '【边界】尽力保全，旧目录都留底；不承诺绝对不会丢数据。清除 / 还魂前请先退出 DSH。'
  ) -join "`r`n"
  $form.Controls.Add((New-UiLabel -Text $txt -X 20 -Y 50 -W 620 -H 400 -Size 9))
  $btnClose = New-Object System.Windows.Forms.Button
  $btnClose.Location = New-Object System.Drawing.Point(520, 458); $btnClose.Size = New-Object System.Drawing.Size(120, 40)
  Set-UiButton $btnClose '关闭' $script:UiDarkBtn 10
  $btnClose.ForeColor = $script:UiFg
  $form.Controls.Add($btnClose)
  $btnClose.Add_Click({ $script:HlpForm.Close() })
  return $form
}

# =====================================================================
# 主界面
# =====================================================================
$script:UiForm = $null
$script:UiBinding = $null
$script:UiBusy = $false
$script:UiNoAutoWizard = $false
$script:UiLog = $null
$script:UiProgress = $null
$script:UiStatus = $null
$script:UiBindLabel = $null
$script:UiBindSub = $null
$script:UiBtnRebind = $null
$script:UiBtnRescue = $null
$script:UiBtnClear = $null
$script:UiBtnRestore = $null
$script:UiReasonRescue = $null
$script:UiReasonClear = $null
$script:UiReasonRestore = $null
$script:UiChkDisableIm = $null
$script:UiChkSkipReinstall = $null
$script:UiChkStart = $null
$script:UiTimer = $null

function Add-UiLog {
  param([string]$Msg)
  if (-not $script:UiLog) { return }
  $line = (Get-Date -Format 'HH:mm:ss') + '  ' + $Msg + "`r`n"
  $script:UiLog.AppendText($line)
  $script:UiLog.SelectionStart = $script:UiLog.TextLength
  $script:UiLog.ScrollToCaret()
  try { [System.Windows.Forms.Application]::DoEvents() } catch { }
}

function Update-UiState {
  $b = $script:UiBinding
  $chk = Test-KitBinding -Binding $b
  $busy = $script:UiBusy

  if (-not $b -or -not $chk.valid) {
    if (-not $b) {
      $script:UiBindLabel.Text = '● 未绑定 —— 请先绑定本机 DSH'
      $script:UiBindLabel.ForeColor = $script:UiOrange2
      $script:UiBindSub.Text = '第一次使用：把你自己电脑上的 DSH 绑进来，三键才会亮。'
      $script:UiBtnRebind.Text = '绑定本机 DSH'
    } else {
      $script:UiBindLabel.Text = '● 绑定已失效'
      $script:UiBindLabel.ForeColor = $script:UiOrange2
      $script:UiBindSub.Text = $chk.reason
      $script:UiBtnRebind.Text = '重新绑定'
    }
    Set-UiBtnEnabled $script:UiBtnRescue $false $script:UiRed
    Set-UiBtnEnabled $script:UiBtnClear $false $script:UiOrange
    Set-UiBtnEnabled $script:UiBtnRestore $false $script:UiGreen
    $script:UiReasonRescue.ForeColor = $script:UiDim
    $script:UiReasonClear.ForeColor = $script:UiDim
    $script:UiReasonRestore.ForeColor = $script:UiDim
    $script:UiReasonRescue.Text = '先绑定本机 DSH'
    $script:UiReasonClear.Text = '先绑定本机 DSH'
    $script:UiReasonRestore.Text = '先绑定本机 DSH'
    return
  }

  $script:UiBindLabel.ForeColor = $script:UiGreen2
  $cleared = [bool]$chk.cleared
  if ($cleared) {
    $script:UiBindLabel.Text = '● 已绑定：DSH ' + [string]$b.dshVersion + ' ｜ 数据已清除隔离，等待 ③ 借尸还魂'
    $script:UiBindSub.Text = '程序：' + [string]$b.dshExe + ' ｜ 救援包目录：' + [string]$b.rescueDir
  } else {
    $ss = Get-SessionStats ([string]$b.dshHome)
    $script:UiBindLabel.Text = '● 已绑定：DSH ' + [string]$b.dshVersion + ' ｜ sessions ' + $ss.count + ' 个'
    $script:UiBindSub.Text = '数据：' + [string]$b.dshHome + ' ｜ 程序：' + [string]$b.dshExe
  }
  $script:UiBtnRebind.Text = '重新绑定'

  # ① 抢救
  $canRescue = (-not $busy) -and (-not $cleared)
  Set-UiBtnEnabled $script:UiBtnRescue $canRescue $script:UiRed
  $script:UiReasonRescue.ForeColor = $script:UiDim
  if ($cleared) { $script:UiReasonRescue.Text = '数据已隔离，无需再抢救 —— 请点 ③' }
  elseif ($busy) { $script:UiReasonRescue.Text = '处理中…' }
  else { $script:UiReasonRescue.Text = '可用：打包 会话 / 记忆 / 配置 / 依赖 并校验' }

  # ② 清除（四条件）
  $cc = Test-KitCanClear -Binding $b
  Set-UiBtnEnabled $script:UiBtnClear ((-not $busy) -and $cc.ok) $script:UiOrange
  if ($cleared) {
    $script:UiReasonClear.ForeColor = $script:UiDim
    $script:UiReasonClear.Text = '数据已清除隔离 —— 无需再清除'
  } elseif ($busy) { $script:UiReasonClear.Text = '处理中…' }
  elseif ($cc.ok) {
    $script:UiReasonClear.ForeColor = $script:UiGreen2
    $script:UiReasonClear.Text = '已就绪：包有效 · ≤30 分钟 · 数据未再动 · DSH 已退出'
  } else {
    $script:UiReasonClear.ForeColor = $script:UiOrange2
    $script:UiReasonClear.Text = $cc.reason
  }

  # ③ 还魂
  $rs = Get-KitRescueState ([string]$b.rescueDir)
  $zipOk = $false; $zipSrc = ''
  if ($rs.ok) { $zipOk = $true; $zipSrc = 'rescue-ok.json' } else { $zip = Find-KitLatestZip ([string]$b.rescueDir); if ($zip) { $zipOk = $true; $zipSrc = '最新 zip' } }
  Set-UiBtnEnabled $script:UiBtnRestore ((-not $busy) -and $zipOk) $script:UiGreen
  if ($busy) { $script:UiReasonRestore.Text = '处理中…' }
  elseif ($zipOk) {
    $script:UiReasonRestore.ForeColor = $script:UiDim
    $script:UiReasonRestore.Text = '可用：将用最近一份救援包还魂（' + $zipSrc + '）'
  } else {
    $script:UiReasonRestore.ForeColor = $script:UiOrange2
    $script:UiReasonRestore.Text = '还没有救援包 —— 请先点 ① 抢救'
  }
}

function Invoke-UiWizard {
  $b = $script:UiBinding
  $dlg = New-KitWizardForm -Probe $null -Binding $b
  if ($dlg.ShowDialog($script:UiForm) -eq [System.Windows.Forms.DialogResult]::OK) {
    $nb = $dlg.Tag
    if ($nb) {
      $script:UiBinding = $nb
      Add-UiLog ('绑定成功：DSH ' + [string]$nb.dshVersion + ' ｜ 程序：' + [string]$nb.dshExe + ' ｜ 数据：' + [string]$nb.dshHome)
      Add-UiLog ('已写入绑定文件：' + (Get-KitBindingPath) + '（只含路径 / 版本 / 时间，不含任何密钥）')
      $script:UiProgress.Value = 0
      $script:UiStatus.Text = '绑定完成 —— 现在可以点 ① 抢救当前数据'
    }
  } else {
    Add-UiLog '已取消绑定'
  }
  $dlg.Dispose()
  Update-UiState
}

function New-KitMainForm {
  param([switch]$NoAutoWizard)
  $script:UiNoAutoWizard = [bool]$NoAutoWizard

  $form = New-Object System.Windows.Forms.Form
  $form.Text = 'DSH 急救箱 —— 清数据前先抢救'
  $form.ClientSize = New-Object System.Drawing.Size(900, 692)
  $form.StartPosition = 'CenterScreen'
  $form.FormBorderStyle = 'FixedSingle'
  $form.MaximizeBox = $false
  $form.BackColor = $script:UiBg
  $form.ForeColor = $script:UiFg
  $form.Font = New-UiFont -Size 9.5
  $script:UiForm = $form

  $form.Controls.Add((New-UiLabel -Text 'DSH 急救箱' -X 20 -Y 12 -W 400 -H 36 -Size 19 -Bold $true))
  $form.Controls.Add((New-UiLabel -Text '清数据前先抢救 · 借尸还魂救回来 —— 非官方社区工具，不联网、不上传、不收集密钥' -X 20 -Y 50 -W 860 -H 20 -Size 9 -Color $script:UiDim))

  # 绑定状态条
  $bar = New-Object System.Windows.Forms.Panel
  $bar.Location = New-Object System.Drawing.Point(20, 78); $bar.Size = New-Object System.Drawing.Size(860, 60)
  $bar.BackColor = $script:UiBox
  $form.Controls.Add($bar)
  $script:UiBindLabel = New-UiLabel -Text '● 未绑定 —— 请先绑定本机 DSH' -X 14 -Y 8 -W 712 -H 22 -Size 9.5 -Bold $true -Ellipsis $true
  $script:UiBindSub = New-UiLabel -Text '' -X 14 -Y 32 -W 712 -H 20 -Size 8.5 -Color $script:UiDim -Ellipsis $true
  $script:UiBtnRebind = New-Object System.Windows.Forms.Button
  $script:UiBtnRebind.Location = New-Object System.Drawing.Point(736, 14); $script:UiBtnRebind.Size = New-Object System.Drawing.Size(110, 32)
  Set-UiButton $script:UiBtnRebind '绑定本机 DSH' $script:UiDarkBtn 9
  $script:UiBtnRebind.ForeColor = $script:UiFg
  $bar.Controls.Add($script:UiBindLabel); $bar.Controls.Add($script:UiBindSub); $bar.Controls.Add($script:UiBtnRebind)

  # 三键
  $script:UiBtnRescue = New-Object System.Windows.Forms.Button
  $script:UiBtnRescue.Location = New-Object System.Drawing.Point(20, 152); $script:UiBtnRescue.Size = New-Object System.Drawing.Size(276, 62)
  Set-UiButton $script:UiBtnRescue "① 抢救当前数据`r`n实时备份 · 打包并校验" $script:UiRed 10.5
  $form.Controls.Add($script:UiBtnRescue)

  $script:UiBtnClear = New-Object System.Windows.Forms.Button
  $script:UiBtnClear.Location = New-Object System.Drawing.Point(312, 152); $script:UiBtnClear.Size = New-Object System.Drawing.Size(276, 62)
  Set-UiButton $script:UiBtnClear "② 清除当前数据`r`n改名隔离 · 不删除" $script:UiOrange 10.5
  $form.Controls.Add($script:UiBtnClear)

  $script:UiBtnRestore = New-Object System.Windows.Forms.Button
  $script:UiBtnRestore.Location = New-Object System.Drawing.Point(604, 152); $script:UiBtnRestore.Size = New-Object System.Drawing.Size(276, 62)
  Set-UiButton $script:UiBtnRestore "③ 借尸还魂`r`n重装 + 载入 + 启动" $script:UiGreen 10.5
  $form.Controls.Add($script:UiBtnRestore)

  $script:UiReasonRescue = New-UiLabel -Text '' -X 20 -Y 218 -W 276 -H 38 -Size 8.5 -Color $script:UiDim
  $script:UiReasonClear = New-UiLabel -Text '' -X 312 -Y 218 -W 276 -H 38 -Size 8.5 -Color $script:UiDim
  $script:UiReasonRestore = New-UiLabel -Text '' -X 604 -Y 218 -W 276 -H 38 -Size 8.5 -Color $script:UiDim
  $form.Controls.Add($script:UiReasonRescue); $form.Controls.Add($script:UiReasonClear); $form.Controls.Add($script:UiReasonRestore)

  $script:UiProgress = New-Object System.Windows.Forms.ProgressBar
  $script:UiProgress.Location = New-Object System.Drawing.Point(20, 262); $script:UiProgress.Size = New-Object System.Drawing.Size(860, 14)
  $script:UiProgress.Minimum = 0; $script:UiProgress.Maximum = 100
  $form.Controls.Add($script:UiProgress)

  $script:UiStatus = New-UiLabel -Text '还没有可用的抢救包 —— 请先绑定本机 DSH，再点 ① 抢救' -X 20 -Y 280 -W 860 -H 22 -Size 9.5 -Bold $true -Ellipsis $true
  $form.Controls.Add($script:UiStatus)

  # 选项
  $script:UiChkDisableIm = New-Object System.Windows.Forms.CheckBox
  $script:UiChkDisableIm.Text = '这是异机 / 演练还魂（禁用微信等 IM 通道）'
  $script:UiChkDisableIm.Location = New-Object System.Drawing.Point(20, 310); $script:UiChkDisableIm.Size = New-Object System.Drawing.Size(330, 22)
  $script:UiChkDisableIm.ForeColor = $script:UiFg; $script:UiChkDisableIm.BackColor = [System.Drawing.Color]::Transparent
  $form.Controls.Add($script:UiChkDisableIm)

  $script:UiChkSkipReinstall = New-Object System.Windows.Forms.CheckBox
  $script:UiChkSkipReinstall.Text = '跳过重装，只还原数据（测试模式）'
  $script:UiChkSkipReinstall.Location = New-Object System.Drawing.Point(360, 310); $script:UiChkSkipReinstall.Size = New-Object System.Drawing.Size(280, 22)
  $script:UiChkSkipReinstall.ForeColor = $script:UiFg; $script:UiChkSkipReinstall.BackColor = [System.Drawing.Color]::Transparent
  $form.Controls.Add($script:UiChkSkipReinstall)

  $script:UiChkStart = New-Object System.Windows.Forms.CheckBox
  $script:UiChkStart.Text = '还魂后启动 DSH'
  $script:UiChkStart.Location = New-Object System.Drawing.Point(650, 310); $script:UiChkStart.Size = New-Object System.Drawing.Size(180, 22)
  $script:UiChkStart.ForeColor = $script:UiFg; $script:UiChkStart.BackColor = [System.Drawing.Color]::Transparent
  $script:UiChkStart.Checked = $true
  $form.Controls.Add($script:UiChkStart)

  # 日志框
  $script:UiLog = New-Object System.Windows.Forms.TextBox
  $script:UiLog.Multiline = $true; $script:UiLog.ReadOnly = $true; $script:UiLog.ScrollBars = 'Vertical'
  $script:UiLog.BackColor = $script:UiBox; $script:UiLog.ForeColor = $script:UiFg
  $script:UiLog.Font = New-Object System.Drawing.Font('Consolas', 9)
  $script:UiLog.Location = New-Object System.Drawing.Point(20, 340); $script:UiLog.Size = New-Object System.Drawing.Size(860, 286)
  $form.Controls.Add($script:UiLog)

  # 底部按钮
  $btnOpenData = New-Object System.Windows.Forms.Button
  $btnOpenData.Location = New-Object System.Drawing.Point(20, 640); $btnOpenData.Size = New-Object System.Drawing.Size(116, 34)
  Set-UiButton $btnOpenData '打开数据目录' $script:UiDarkBtn 9
  $btnOpenData.ForeColor = $script:UiFg
  $form.Controls.Add($btnOpenData)

  $btnOpenRescue = New-Object System.Windows.Forms.Button
  $btnOpenRescue.Location = New-Object System.Drawing.Point(144, 640); $btnOpenRescue.Size = New-Object System.Drawing.Size(128, 34)
  Set-UiButton $btnOpenRescue '打开救援包目录' $script:UiDarkBtn 9
  $btnOpenRescue.ForeColor = $script:UiFg
  $form.Controls.Add($btnOpenRescue)

  $btnHelp = New-Object System.Windows.Forms.Button
  $btnHelp.Location = New-Object System.Drawing.Point(280, 640); $btnHelp.Size = New-Object System.Drawing.Size(104, 34)
  Set-UiButton $btnHelp '帮助 / 关于' $script:UiDarkBtn 9
  $btnHelp.ForeColor = $script:UiFg
  $form.Controls.Add($btnHelp)

  $form.Controls.Add((New-UiLabel -Text 'v0.1 · 用户态空壳版 · 绑定后才亮三键' -X 620 -Y 648 -W 260 -H 20 -Size 8.5 -Color $script:UiDim))

  # ---------------- 事件 ----------------
  $script:UiBtnRebind.Add_Click({ if (-not $script:UiBusy) { Invoke-UiWizard } })

  $script:UiBtnRescue.Add_Click({
    if ($script:UiBusy) { return }
    $b = $script:UiBinding
    if (-not (Test-KitBinding -Binding $b).valid) { return }
    $script:UiBusy = $true
    Update-UiState
    $script:UiProgress.Style = 'Continuous'; $script:UiProgress.Value = 0
    $script:UiStatus.Text = '正在抢救：打包 会话 / 记忆 / storages / 技能 / 配置 / 依赖 …… 请勿关闭'
    Add-UiLog '开始抢救（① 抢救当前数据）'
    $cb = {
      param($pct, $msg)
      try {
        $script:UiProgress.Value = [Math]::Max(0, [Math]::Min(100, [int]$pct))
        $script:UiStatus.Text = '抢救中：' + [string]$msg
        [System.Windows.Forms.Application]::DoEvents()
      } catch { }
    }
    $r = Invoke-KitRescue -Binding $b -Progress $cb
    if ($r.ok) {
      $script:UiProgress.Value = 100
      Add-UiLog ("抢救完成并校验通过：{0}（{1} MB，{2} 个条目，sha256 {3}…）" -f $r.zipPath, [math]::Round($r.bytes / 1MB, 1), $r.entries, ([string]$r.sha256).Substring(0, 12))
      Add-UiLog ("包内：sessions {0} 个文件、memory {1} 个文件；含 node.exe 与 profiles\desktop\node_modules" -f $r.sessionsFiles, $r.memoryFiles)
      $script:UiStatus.Text = '✅ 进度 100%，校验通过 —— 现在可以点 ② 清除当前数据'
    } else {
      $script:UiProgress.Value = 0
      Add-UiLog ('抢救失败：' + $r.error)
      $script:UiStatus.Text = '❌ 抢救失败 —— 不能清除数据'
      [System.Windows.Forms.MessageBox]::Show($r.error, '抢救失败', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    }
    $script:UiBusy = $false
    Update-UiState
  })

  $script:UiBtnClear.Add_Click({
    if ($script:UiBusy) { return }
    $b = $script:UiBinding
    $cc = Test-KitCanClear -Binding $b
    if (-not $cc.ok) {
      [System.Windows.Forms.MessageBox]::Show($cc.reason, '不能清除', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
      return
    }
    $msg = "确认清除当前 DSH 数据吗？`r`n`r`n做法：把`r`n  " + [string]$b.dshHome + "`r`n整个改名成 .dsh.quarantine-时间戳（不删除任何文件，可手动挪回来）。`r`n`r`n清除后点 ③ 借尸还魂：会重装 DSH、把数据放回去并启动。"
    $ans = [System.Windows.Forms.MessageBox]::Show($msg, '确认清除（改名隔离，不删除）', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    try {
      $moved = Invoke-KitClear -Binding $b
      $script:UiProgress.Value = 100
      Add-UiLog ('已清除（改名隔离，未删除任何文件）：' + $moved)
      $script:UiStatus.Text = '已清除 —— 现在点 ③ 借尸还魂（会重装 DSH 并载入数据）'
    } catch {
      Add-UiLog ('清除失败：' + $_.Exception.Message)
      [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, '清除失败', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    }
    Update-UiState
  })

  $script:UiBtnRestore.Add_Click({
    if ($script:UiBusy) { return }
    $b = $script:UiBinding
    if (Test-KitDshRunning -Binding $b) {
      [System.Windows.Forms.MessageBox]::Show('DSH 还在运行 —— 请先退出 DSH，再点「借尸还魂」', '不能还魂', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
      return
    }
    $rs = Get-KitRescueState ([string]$b.rescueDir)
    $zip = ''
    if ($rs.ok) { $zip = $rs.zip } else { $zip = Find-KitLatestZip ([string]$b.rescueDir) }
    if (-not $zip -or -not (Test-Path -LiteralPath $zip -PathType Leaf)) {
      [System.Windows.Forms.MessageBox]::Show('没有可用的救援包 —— 请先点 ① 抢救', '不能还魂', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
      return
    }
    $dlg = New-KitRestoreDialog -Binding $b -ZipPath $zip -DisableIm $script:UiChkDisableIm.Checked -SkipReinstall $script:UiChkSkipReinstall.Checked -StartDsh $script:UiChkStart.Checked
    if ($dlg.ShowDialog($script:UiForm) -ne [System.Windows.Forms.DialogResult]::OK) { $dlg.Dispose(); return }
    $opt = $dlg.Tag
    $dlg.Dispose()

    # 找官方安装包（不跳过重装时）
    $setupPath = ''
    if (-not $opt.skipReinstall) {
      $ver = [string]$b.dshVersion
      if ($b.setupCache -and (Test-Path -LiteralPath ([string]$b.setupCache) -PathType Leaf)) { $setupPath = [string]$b.setupCache }
      if (-not $setupPath) { $setupPath = Find-SetupCache ([string]$b.dshExe) $ver }
      if (-not $setupPath) {
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Title = "选择官方安装包 setup-$ver.exe（找不到就点取消，改勾「跳过重装」）"
        $ofd.Filter = "安装包 setup-$ver.exe|setup-$ver.exe|程序 (*.exe)|*.exe"
        if ($ofd.ShowDialog($script:UiForm) -eq [System.Windows.Forms.DialogResult]::OK) { $setupPath = $ofd.FileName }
        if (-not $setupPath) { Add-UiLog '已取消：没有选择官方安装包（可改勾「跳过重装，只还原数据（测试模式）」）'; return }
      }
    }

    $script:UiBusy = $true
    Update-UiState
    $script:UiProgress.Style = 'Marquee'; $script:UiProgress.MarqueeAnimationSpeed = 30
    $script:UiStatus.Text = '正在借尸还魂：解包 → 预检 → 重装程序 → 拷回数据 → 核验 → 启动（约 1–3 分钟）'
    Add-UiLog ('开始还魂（③ 借尸还魂）：' + $zip)
    if ($opt.disableIm) { Add-UiLog '演练模式：还魂后会禁用 integrations 下的 IM 通道（改名 .disabled-drill，不删）' }
    if ($opt.skipReinstall) { Add-UiLog '测试模式：跳过重装，只还原数据' }
    $cb = {
      param($pct, $msg)
      try { $script:UiStatus.Text = '还魂中：' + [string]$msg; [System.Windows.Forms.Application]::DoEvents() } catch { }
    }
    $confirmCb = {
      param($sv, $bv)
      $ans = [System.Windows.Forms.MessageBox]::Show("安装包版本（$sv）与绑定版本（$bv）不一致。`r`n`r`n继续还魂吗？选「否」= 取消，什么都没动。", '版本不一致', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
      return ($ans -eq [System.Windows.Forms.DialogResult]::Yes)
    }
    $r = Invoke-KitRestore -Binding $b -ZipPath $zip -SetupPath $setupPath -SkipReinstall:([bool]$opt.skipReinstall) -DisableIm:([bool]$opt.disableIm) -NoStart:(-not [bool]$opt.startDsh) -Progress $cb -ConfirmVersionMismatch $confirmCb
    $script:UiProgress.Style = 'Continuous'
    if ($r.ok) {
      $script:UiProgress.Value = 100
      Add-UiLog ("还魂完成：sessions {0} 个文件、memory {1} 个文件；重装={2}；旧程序留底={3}；旧数据留底={4}；started={5}" -f $r.sessionsFiles, $r.memoryFiles, $(if ($r.reinstalled) { [string]$r.setupVer } else { '跳过（测试模式）' }), $(if ($r.oldProgram) { $r.oldProgram } else { '无' }), $(if ($r.blankDsh) { $r.blankDsh } else { '无' }), $r.started)
      if ($r.blankWs) { Add-UiLog ('旧工作区记忆留底：' + $r.blankWs) }
      if ($r.imDisabled -and $r.imDisabled.Count -gt 0) { Add-UiLog ('演练模式：已禁用 IM 通道 → ' + ($r.imDisabled -join ' ; ')) }
      $script:UiStatus.Text = '✅ 还魂完成 —— ' + $(if ($r.started) { 'DSH 正在启动' } else { '未启动 DSH（按选项）' })
    } else {
      $script:UiProgress.Value = 0
      Add-UiLog ("还魂失败（步骤：$($r.failedStep)）：$($r.error)")
      if ($r.detail) { Add-UiLog ('  ' + $r.detail) }
      $msg = "还魂失败`r`n`r`n失败步骤：$($r.failedStep)`r`n原因：$($r.error)`r`n`r`n$($r.detail)"
      [System.Windows.Forms.MessageBox]::Show($msg, '还魂失败', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
      $script:UiStatus.Text = '❌ 还魂失败（步骤：' + $r.failedStep + '）—— 看日志'
    }
    $script:UiBusy = $false
    Update-UiState
  })

  $btnOpenData.Add_Click({
    $p = ''
    if ($script:UiBinding -and $script:UiBinding.dshHome) { $p = [string]$script:UiBinding.dshHome }
    if ($p -and (Test-Path -LiteralPath $p)) { Start-Process explorer.exe $p } else { [System.Windows.Forms.MessageBox]::Show('数据目录不存在（可能已清除隔离或还没绑定）', '打开数据目录', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null }
  })
  $btnOpenRescue.Add_Click({
    $p = ''
    if ($script:UiBinding -and $script:UiBinding.rescueDir) { $p = [string]$script:UiBinding.rescueDir }
    if (-not $p) { $p = Get-KitRescueDirDefault }
    if (-not (Test-Path -LiteralPath $p)) { try { New-Item -ItemType Directory -Path $p -Force | Out-Null } catch { } }
    if (Test-Path -LiteralPath $p) { Start-Process explorer.exe $p }
  })
  $btnHelp.Add_Click({
    $h = New-KitHelpDialog
    $h.ShowDialog($script:UiForm) | Out-Null
    $h.Dispose()
  })

  # 定时刷新（DSH 退出 / 包过期 / 数据变动时按钮状态跟着变）
  $script:UiTimer = New-Object System.Windows.Forms.Timer
  $script:UiTimer.Interval = 1200
  $script:UiTimer.Add_Tick({ if (-not $script:UiBusy) { Update-UiState } })
  $script:UiTimer.Start()

  $form.Add_FormClosed({ try { $script:UiTimer.Stop() } catch { } })

  # 启动时：读绑定 → 记日志 → 首次未绑定自动弹绑定向导
  $script:UiBinding = Read-KitBinding
  Add-UiLog 'DSH 急救箱 v0.1（用户态空壳版 · 非官方工具）启动'
  Add-UiLog ('绑定文件：' + (Get-KitBindingPath))
  $b0 = $script:UiBinding
  if ($b0) {
    $ck = Test-KitBinding -Binding $b0
    if ($ck.valid) {
      if ($ck.cleared) { Add-UiLog ('已绑定：DSH ' + [string]$b0.dshVersion + '；数据已清除隔离，等待 ③ 借尸还魂') }
      else {
        $ss0 = Get-SessionStats ([string]$b0.dshHome)
        Add-UiLog ('已绑定：DSH ' + [string]$b0.dshVersion + ' ｜ 数据：' + [string]$b0.dshHome + '（sessions ' + $ss0.count + ' 个）')
      }
      $rs0 = Get-KitRescueState ([string]$b0.rescueDir)
      if ($rs0.ok) { Add-UiLog ('发现校验通过的救援包：' + $rs0.zip + '（' + $rs0.ts.ToString('yyyy-MM-dd HH:mm:ss') + '，' + $rs0.entries + ' 个条目）') }
    } else {
      Add-UiLog ('绑定状态：' + $ck.reason)
    }
  } else {
    Add-UiLog '还没有绑定本机 DSH —— 正在打开绑定向导'
  }
  Update-UiState
  if ($script:UiBinding -and (Test-KitBinding -Binding $script:UiBinding).valid) {
    if ((Test-KitBinding -Binding $script:UiBinding).cleared) { $script:UiStatus.Text = '数据已清除隔离 —— 现在点 ③ 借尸还魂' }
    else { $script:UiStatus.Text = '就绪 —— 按 ① → ② → ③ 的顺序来；② 只在四条件同时满足时才亮' }
  } elseif ($script:UiBinding) {
    $script:UiStatus.Text = '绑定已失效 —— 请点「重新绑定」'
  } else {
    $script:UiStatus.Text = '先绑定本机 DSH，三键才可用'
  }

  $form.Add_Shown({
    if (-not $script:UiNoAutoWizard) {
      $b = $script:UiBinding
      if (-not $b -or -not (Test-KitBinding -Binding $b).valid) {
        $t = New-Object System.Windows.Forms.Timer
        $t.Interval = 250
        $t.Add_Tick({
          $sender = $args[0]
          try { $sender.Stop(); $sender.Dispose() } catch { }
          Invoke-UiWizard
        })
        $t.Start()
      }
    }
  })

  return $form
}

function Show-KitApp {
  $form = New-KitMainForm
  [void]$form.ShowDialog()
  $form.Dispose()
}
