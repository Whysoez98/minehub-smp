# MineHub SMP Launcher — window. Run through "MineHub SMP.bat".
param([switch]$Child)
$ErrorActionPreference = 'Stop'
$ScriptDir = $PSScriptRoot

# Restart in a hidden process so no console window stays open (Windows Terminal ignores -WindowStyle Hidden).
if (-not $Child) {
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', "`"$PSCommandPath`"", '-Child')
    exit
}
# Extra safety: hide our own console if one is still attached.
try {
    Add-Type -Namespace MineHub -Name Win -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr hWnd, int nCmdShow);
'@
    $h = [MineHub.Win]::GetConsoleWindow()
    if ($h -ne [IntPtr]::Zero) { [void][MineHub.Win]::ShowWindow($h, 0) }
} catch {}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
trap {
    $msg = "$($_.Exception.Message)`r`n$($_.InvocationInfo.PositionMessage)"
    try { $d = Join-Path $env:APPDATA 'MineHub'; New-Item -ItemType Directory $d -Force | Out-Null; Add-Content (Join-Path $d 'error.log') "[$(Get-Date)] $msg" } catch {}
    [void][System.Windows.Forms.MessageBox]::Show("Лаунчер впав з помилкою:`r`n`r`n$msg", 'MineHub SMP', 'OK', 'Error')
    exit 1
}
. (Join-Path $ScriptDir 'MineHub.Core.ps1')

# ---------- colours ----------
$C = @{
    Bg      = [Drawing.Color]::FromArgb(23, 25, 29)
    Header  = [Drawing.Color]::FromArgb(17, 19, 22)
    Box     = [Drawing.Color]::FromArgb(30, 33, 38)
    Border  = [Drawing.Color]::FromArgb(58, 62, 70)
    Text    = [Drawing.Color]::FromArgb(225, 225, 220)
    Dim     = [Drawing.Color]::FromArgb(130, 135, 140)
    Green   = [Drawing.Color]::FromArgb(126, 200, 80)
    Orange  = [Drawing.Color]::FromArgb(232, 163, 58)
    Red     = [Drawing.Color]::FromArgb(230, 90, 80)
}
function New-Font([float]$size, [string]$style = 'Regular') { New-Object Drawing.Font('Segoe UI', $size, [Drawing.FontStyle]$style) }

function New-Label($text, $x, $y, $w, $h, $font, $color) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y); $l.Size = New-Object Drawing.Size($w, $h)
    $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [Drawing.Color]::Transparent
    return $l
}
function New-Box($x, $y, $w, $h) {
    $p = New-Object Windows.Forms.Panel
    $p.Location = New-Object Drawing.Point($x, $y); $p.Size = New-Object Drawing.Size($w, $h)
    $p.BackColor = $C.Box; $p.BorderStyle = 'FixedSingle'
    return $p
}
function New-Button($text, $x, $y, $w, $h, $back, $fore) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.BackColor = $back; $b.ForeColor = $fore; $b.Cursor = 'Hand'
    $b.FlatAppearance.BorderColor = $C.Orange
    return $b
}

# ---------- state ----------
$Settings = Get-MhSettings
$Manifest = $null
$HintShown = $false

# ---------- form ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'MineHub SMP Launcher'
$form.ClientSize = New-Object Drawing.Size(900, 610)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
$form.BackColor = $C.Bg; $form.ForeColor = $C.Text

# header
$header = New-Object Windows.Forms.Panel
$header.Location = New-Object Drawing.Point(0, 0); $header.Size = New-Object Drawing.Size(900, 108); $header.BackColor = $C.Header
$form.Controls.Add($header)
$icon = New-Label '⛏' 26 18 70 70 (New-Font 36) $C.Orange
$header.Controls.Add($icon)
$title = New-Label 'M i n e H u b   S M P' 104 20 600 48 (New-Font 24 'Bold') $C.Text
$header.Controls.Add($title)
$sub = New-Label "Private build · pack — · launcher $script:LauncherVersion" 107 68 600 22 (New-Font 10) $C.Green
$header.Controls.Add($sub)
$line = New-Object Windows.Forms.Panel
$line.Location = New-Object Drawing.Point(0, 108); $line.Size = New-Object Drawing.Size(900, 2); $line.BackColor = $C.Orange
$form.Controls.Add($line)

# left: server
$form.Controls.Add((New-Label 'С Е Р В Е Р' 24 126 300 18 (New-Font 8.5 'Bold') $C.Dim))
$srvBox = New-Box 24 146 520 58
$form.Controls.Add($srvBox)
$srvName = New-Label 'MineHub SMP' 12 6 360 22 (New-Font 11 'Bold') $C.Text
$srvAddr = New-Label '—' 12 29 380 20 (New-Font 10) $C.Dim
$btnCopy = New-Button 'Копіювати адресу' 380 13 126 30 $C.Box $C.Text
$btnCopy.Font = New-Font 9
$srvBox.Controls.AddRange(@($srvName, $srvAddr, $btnCopy))

# left: mods
$form.Controls.Add((New-Label 'М О Д И   У   П А К У' 24 218 300 18 (New-Font 8.5 'Bold') $C.Dim))
$modList = New-Object Windows.Forms.ListBox
$modList.Location = New-Object Drawing.Point(24, 238); $modList.Size = New-Object Drawing.Size(520, 150)
$modList.BackColor = $C.Box; $modList.ForeColor = $C.Text; $modList.BorderStyle = 'FixedSingle'; $modList.Font = New-Font 10
$form.Controls.Add($modList)

# left: log
$form.Controls.Add((New-Label 'Ж У Р Н А Л' 24 398 300 18 (New-Font 8.5 'Bold') $C.Dim))
$log = New-Object Windows.Forms.TextBox
$log.Location = New-Object Drawing.Point(24, 418); $log.Size = New-Object Drawing.Size(520, 96)
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'
$log.BackColor = $C.Header; $log.ForeColor = $C.Dim; $log.BorderStyle = 'FixedSingle'; $log.Font = New-Object Drawing.Font('Consolas', 8.5)
$form.Controls.Add($log)

# right: status
$form.Controls.Add((New-Label 'С Т А Т У С' 570 126 300 18 (New-Font 8.5 'Bold') $C.Dim))
$statBox = New-Box 570 146 306 120
$form.Controls.Add($statBox)
$statLabel = New-Label '' 10 8 290 104 (New-Font 10) $C.Text
$statBox.Controls.Add($statLabel)

# right: news
$form.Controls.Add((New-Label 'Н О В И Н И' 570 280 300 18 (New-Font 8.5 'Bold') $C.Dim))
$newsBar = New-Object Windows.Forms.Panel
$newsBar.Location = New-Object Drawing.Point(570, 302); $newsBar.Size = New-Object Drawing.Size(2, 120); $newsBar.BackColor = $C.Green
$form.Controls.Add($newsBar)
$news = New-Label '' 582 300 294 214 (New-Font 9.5) $C.Text
$form.Controls.Add($news)

# progress
$prog = New-Object Windows.Forms.ProgressBar
$prog.Location = New-Object Drawing.Point(24, 524); $prog.Size = New-Object Drawing.Size(852, 6); $prog.Style = 'Continuous'
$form.Controls.Add($prog)

# footer
$footer = New-Object Windows.Forms.Panel
$footer.Location = New-Object Drawing.Point(0, 540); $footer.Size = New-Object Drawing.Size(900, 70); $footer.BackColor = $C.Header
$form.Controls.Add($footer)
$lnkFolder = New-Object Windows.Forms.LinkLabel
$lnkFolder.Text = 'Папка гри'; $lnkFolder.Location = New-Object Drawing.Point(24, 26); $lnkFolder.AutoSize = $true
$lnkSettings = New-Object Windows.Forms.LinkLabel
$lnkSettings.Text = 'Налаштування'; $lnkSettings.Location = New-Object Drawing.Point(130, 26); $lnkSettings.AutoSize = $true
foreach ($l in @($lnkFolder, $lnkSettings)) { $l.LinkColor = $C.Dim; $l.ActiveLinkColor = $C.Orange; $l.Font = New-Font 9.5; $l.LinkBehavior = 'HoverUnderline' }
$btnUpdate = New-Button '⟳  Оновити' 560 14 150 42 $C.Header $C.Orange
$btnUpdate.Font = New-Font 12 'Bold'
$btnPlay = New-Button '▶  Г Р А Т И' 724 14 152 42 $C.Orange ([Drawing.Color]::FromArgb(30, 25, 15))
$btnPlay.Font = New-Font 12 'Bold'
$footer.Controls.AddRange(@($lnkFolder, $lnkSettings, $btnUpdate, $btnPlay))
$btnUpdate.Visible = $false

# ---------- helpers ----------
$script:LogAction = {
    param($msg)
    $log.AppendText("$msg`r`n")
    [Windows.Forms.Application]::DoEvents()
}

function Set-Status([string[]]$lines, $color) {
    $statLabel.Text = ($lines -join "`r`n")
    if ($color) { $statLabel.ForeColor = $color } else { $statLabel.ForeColor = $C.Text }
    [Windows.Forms.Application]::DoEvents()
}

function Set-Busy([bool]$busy) {
    $btnUpdate.Enabled = -not $busy; $btnPlay.Enabled = -not $busy; $lnkSettings.Enabled = -not $busy
    if ($busy) { $form.Cursor = 'WaitCursor' } else { $form.Cursor = 'Default'; $prog.Value = 0 }
}

function Show-Manifest($m) {
    $sub.Text = "Private build · pack $($m.pack_version) · Minecraft $($m.minecraft) · launcher $script:LauncherVersion"
    if ($m.PSObject.Properties['server']) {
        $srvName.Text = [string]$m.server.name
        $srvAddr.Text = [string]$m.server.address
    }
    $news.Text = ''
    if ($m.PSObject.Properties['news']) { $news.Text = (@($m.news) -join "`r`n`r`n") }
    $modList.Items.Clear()
    foreach ($x in @($m.mods)) {
        $label = [string]$x.slug
        if ($x.PSObject.Properties['title'] -and $x.title) { $label = [string]$x.title }
        if ($x.PSObject.Properties['note'] -and $x.note) { $label += "   —   $($x.note)" }
        [void]$modList.Items.Add($label)
    }
}

function Set-UpdateButton([bool]$visible) {
    $btnUpdate.Visible = $visible
    [Windows.Forms.Application]::DoEvents()
}

function Test-NeedsUpdate {
    $state = Get-MhState
    if (-not $Manifest) { return $true }
    if ([string]$state.packVersion -ne [string]$Manifest.pack_version) { return $true }
    return -not (Test-LocalInstall $Settings $state)
}

function Refresh-Info([bool]$allowSelfUpdate) {
    try {
        Set-Status @('… перевіряю оновлення') $C.Dim
        $script:Manifest = Get-MhManifest $Settings $ScriptDir
        if ($allowSelfUpdate) {
            $l = $null; if ($Manifest.PSObject.Properties['launcher']) { $l = $Manifest.launcher }
            if ($l -and $l.version -and (Compare-SemVer ([string]$l.version) $script:LauncherVersion) -gt 0) {
                Write-MhLog "Є нова версія лаунчера: $($l.version) — оновлюю"
                if (Update-LauncherFiles $Manifest $ScriptDir) {
                    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$(Join-Path $ScriptDir 'MineHub.ps1')`"", '-Child') -WindowStyle Hidden
                    $form.Close(); return
                }
            }
        }
        Show-Manifest $Manifest
        if (Test-NeedsUpdate) {
            Set-UpdateButton $true
            Set-Status @('✓ Зв''язок із сервером оновлень є', '⚠ Є оновлення пака', '', 'Натисни «Оновити» або одразу «Грати»') $C.Orange
        } else {
            Set-UpdateButton $false
            $st = Get-MhState
            Set-Status @('✓ Fabric встановлено', "✓ Моди актуальні (pack $($Manifest.pack_version))", '✓ Сервер у списку серверів', '', 'Можна грати!') $C.Green
        }
    } catch {
        Set-UpdateButton $true
        Set-Status @('✗ Не вдалося отримати маніфест', '', $_.Exception.Message) $C.Red
        Write-MhLog "Помилка: $($_.Exception.Message)"
    }
}

$ConfirmForeign = {
    param($names)
    $list = @($names)
    $shown = ($list | Select-Object -First 12) -join "`r`n"
    if ($list.Count -gt 12) { $shown += "`r`n… і ще $($list.Count - 12)" }
    $r = [Windows.Forms.MessageBox]::Show(
        "У папці mods є чужі моди, з якими гра може не запуститися:`r`n`r`n$shown`r`n`r`nПеренести їх у папку mods_disabled? (нічого не видаляється)",
        'MineHub SMP', 'YesNo', 'Question')
    return ($r -eq 'Yes')
}
$Progress = {
    param($i, $n, $file)
    if ($n -gt 0) { $prog.Value = [Math]::Min(100, [int](100 * $i / $n)) }
    [Windows.Forms.Application]::DoEvents()
}

function Do-Update {
    Set-Busy $true
    try {
        Set-Status @('… оновлюю', '', 'Не закривай вікно') $C.Orange
        $r = Invoke-MhUpdate $Settings $ScriptDir $ConfirmForeign $Progress
        $script:Manifest = $r.Manifest
        Show-Manifest $Manifest
        Set-UpdateButton $false
        Set-Status @("✓ Fabric: $($r.VersionId)", "✓ Модів у паку: $($r.Mods.Count) (нових файлів: $($r.Downloaded))", '✓ Сервер у списку серверів', '', 'Можна грати!') $C.Green
        return $true
    } catch {
        Set-UpdateButton $true
        Set-Status @('✗ Помилка оновлення', '', $_.Exception.Message) $C.Red
        Write-MhLog "Помилка: $($_.Exception.Message)"
        return $false
    } finally { Set-Busy $false }
}

function Pick-Launcher {
    $dlg = New-Object Windows.Forms.OpenFileDialog
    $dlg.Title = 'Вкажи свій лаунчер Minecraft (MinecraftLauncher.exe або TLauncher.exe)'
    $dlg.Filter = 'Програма (*.exe)|*.exe'
    if ($dlg.ShowDialog() -eq 'OK') {
        $Settings.launcherPath = $dlg.FileName; Save-MhSettings $Settings
        return $dlg.FileName
    }
    return $null
}

# ---------- events ----------
$btnCopy.Add_Click({ if ($srvAddr.Text -and $srvAddr.Text -ne '—') { [Windows.Forms.Clipboard]::SetText($srvAddr.Text); Write-MhLog "Адресу скопійовано: $($srvAddr.Text)" } })

$btnUpdate.Add_Click({ [void](Do-Update) })

$btnPlay.Add_Click({
    if (Test-NeedsUpdate) { if (-not (Do-Update)) { return } }
    $exe = Find-GameLauncher $Settings
    if (-not $exe) { $exe = Pick-Launcher }
    if (-not $exe) { return }
    $st = Get-MhState
    try {
        if ($exe -like 'shell:*') { Start-Process explorer.exe $exe } else { Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe) }
        Write-MhLog "Запущено: $exe"
    } catch {
        Write-MhLog "Не вдалося запустити $($exe): $($_.Exception.Message)"
        $exe = Pick-Launcher
        if ($exe) { Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe) } else { return }
    }
    if (-not $script:HintShown) {
        $script:HintShown = $true
        [void][Windows.Forms.MessageBox]::Show(
            "У своєму лаунчері вибери версію:`r`n`r`n    $($st.versionId)`r`n`r`n(в офіційному лаунчері це профіль «MineHub SMP»).`r`nПотім: Мережева гра → MineHub SMP.`r`n`r`nПри першому вході на сервер напиши в чат:`r`n    /register пароль пароль`r`nа далі щоразу: /login пароль",
            'MineHub SMP — як зайти', 'OK', 'Information')
    }
})

$lnkFolder.Add_LinkClicked({ if (Test-Path $Settings.mcDir) { Start-Process explorer.exe $Settings.mcDir } })

$lnkSettings.Add_LinkClicked({
    $f = New-Object Windows.Forms.Form
    $f.Text = 'Налаштування'; $f.ClientSize = New-Object Drawing.Size(560, 250); $f.StartPosition = 'CenterParent'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.BackColor = $C.Box; $f.ForeColor = $C.Text
    $rows = @(
        @{ Label = 'Адреса маніфесту (порожньо = manifest.json поруч із лаунчером)'; Value = $Settings.manifestUrl; Browse = $null },
        @{ Label = 'Твій лаунчер Minecraft (порожньо = знайти автоматично)'; Value = $Settings.launcherPath; Browse = 'file' },
        @{ Label = 'Папка .minecraft'; Value = $Settings.mcDir; Browse = 'folder' }
    )
    $boxes = @()
    $y = 14
    foreach ($r in $rows) {
        $f.Controls.Add((New-Label $r.Label 16 $y 520 18 (New-Font 9) $C.Dim))
        $tb = New-Object Windows.Forms.TextBox
        $tb.Location = New-Object Drawing.Point(16, ($y + 20)); $tb.Size = New-Object Drawing.Size(430, 24); $tb.Text = $r.Value
        $tb.BackColor = $C.Header; $tb.ForeColor = $C.Text; $tb.BorderStyle = 'FixedSingle'
        $f.Controls.Add($tb); $boxes += $tb
        if ($r.Browse) {
            $b = New-Button 'Огляд…' 454 ($y + 18) 90 26 $C.Box $C.Text
            $b.Tag = @{ Box = $tb; Kind = $r.Browse }
            $b.Add_Click({
                $t = $this.Tag
                if ($t.Kind -eq 'file') { $d = New-Object Windows.Forms.OpenFileDialog; $d.Filter = 'Програма (*.exe)|*.exe'; if ($d.ShowDialog() -eq 'OK') { $t.Box.Text = $d.FileName } }
                else { $d = New-Object Windows.Forms.FolderBrowserDialog; if ($d.ShowDialog() -eq 'OK') { $t.Box.Text = $d.SelectedPath } }
            })
            $f.Controls.Add($b)
        }
        $y += 58
    }
    $ok = New-Button 'Зберегти' 360 202 90 32 $C.Orange ([Drawing.Color]::FromArgb(30, 25, 15))
    $cancel = New-Button 'Скасувати' 456 202 90 32 $C.Box $C.Text
    $ok.DialogResult = 'OK'; $cancel.DialogResult = 'Cancel'
    $f.Controls.AddRange(@($ok, $cancel)); $f.AcceptButton = $ok; $f.CancelButton = $cancel
    if ($f.ShowDialog($form) -eq 'OK') {
        $Settings.manifestUrl = $boxes[0].Text.Trim()
        $Settings.launcherPath = $boxes[1].Text.Trim()
        if ($boxes[2].Text.Trim()) { $Settings.mcDir = $boxes[2].Text.Trim() }
        Save-MhSettings $Settings
        Refresh-Info $false
    }
})

$form.Add_Shown({ $form.Activate(); Refresh-Info $true })
[void]$form.ShowDialog()
