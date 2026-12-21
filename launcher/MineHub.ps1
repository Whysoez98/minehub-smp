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

# ---------- colours (USB hub + grass block) ----------
$C = @{
    Bg       = [Drawing.Color]::FromArgb(27, 28, 30)
    Panel    = [Drawing.Color]::FromArgb(38, 40, 44)
    Port     = [Drawing.Color]::FromArgb(18, 18, 20)
    PortRim  = [Drawing.Color]::FromArgb(70, 72, 78)
    Contact  = [Drawing.Color]::FromArgb(150, 152, 158)
    Text     = [Drawing.Color]::FromArgb(232, 232, 224)
    Dim      = [Drawing.Color]::FromArgb(140, 144, 150)
    Grass    = [Drawing.Color]::FromArgb(86, 146, 46)
    GrassDk  = [Drawing.Color]::FromArgb(52, 96, 28)
    Dirt     = [Drawing.Color]::FromArgb(126, 88, 60)
    DirtDk   = [Drawing.Color]::FromArgb(84, 58, 40)
    LedOn    = [Drawing.Color]::FromArgb(90, 255, 90)
    LedWarn  = [Drawing.Color]::FromArgb(255, 190, 60)
    LedErr   = [Drawing.Color]::FromArgb(255, 80, 70)
    LedOff   = [Drawing.Color]::FromArgb(70, 72, 76)
}
function New-Font([float]$size, [string]$style = 'Regular', [string]$family = 'Segoe UI') { New-Object Drawing.Font($family, $size, [Drawing.FontStyle]$style) }
$MonoBold = New-Font 9 'Bold' 'Consolas'

function New-Label($text, $x, $y, $w, $h, $font, $color) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y); $l.Size = New-Object Drawing.Size($w, $h)
    $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [Drawing.Color]::Transparent
    return $l
}
function New-Section($text, $x, $y) { New-Label $text $x $y 400 16 $MonoBold $C.Dim }

# Round LED made from a panel clipped to a circle
function New-Led($x, $y, $size = 12) {
    $p = New-Object Windows.Forms.Panel
    $p.Location = New-Object Drawing.Point($x, $y); $p.Size = New-Object Drawing.Size($size, $size)
    $gp = New-Object Drawing.Drawing2D.GraphicsPath
    $gp.AddEllipse(0, 0, $size, $size)
    $p.Region = New-Object Drawing.Region($gp)
    $p.BackColor = $C.LedOff
    return $p
}

# Pixel-style button: solid face, darker 3px bottom edge, light top edge
function New-PixelButton($text, $x, $y, $w, $h, $face, $edge, $fore) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.BackColor = $face; $b.ForeColor = $fore; $b.Cursor = 'Hand'
    $b.FlatAppearance.BorderSize = 3; $b.FlatAppearance.BorderColor = $edge
    $b.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb([Math]::Min(255, $face.R + 18), [Math]::Min(255, $face.G + 18), [Math]::Min(255, $face.B + 18))
    $b.FlatAppearance.MouseDownBackColor = $edge
    $b.Font = New-Font 12 'Bold' 'Consolas'
    return $b
}

# A "USB port" card: dark socket with contacts, LED, title and value
function New-PortCard($x, $y, $w, $title) {
    $card = New-Object Windows.Forms.Panel
    $card.Location = New-Object Drawing.Point($x, $y); $card.Size = New-Object Drawing.Size($w, 74); $card.BackColor = $C.Panel
    $sock = New-Object Windows.Forms.Panel
    $sock.Location = New-Object Drawing.Point(12, 14); $sock.Size = New-Object Drawing.Size(46, 26); $sock.BackColor = $C.PortRim
    $hole = New-Object Windows.Forms.Panel
    $hole.Location = New-Object Drawing.Point(4, 4); $hole.Size = New-Object Drawing.Size(38, 18); $hole.BackColor = $C.Port
    $tongue = New-Object Windows.Forms.Panel
    $tongue.Location = New-Object Drawing.Point(6, 4); $tongue.Size = New-Object Drawing.Size(26, 5); $tongue.BackColor = $C.Contact
    $hole.Controls.Add($tongue); $sock.Controls.Add($hole); $card.Controls.Add($sock)
    $led = New-Led 29 48 10
    $card.Controls.Add($led)
    $t = New-Label $title 70 10 ($w - 80) 16 $MonoBold $C.Dim
    $v = New-Label '…' 70 28 ($w - 80) 40 (New-Font 10 'Bold') $C.Text
    $card.Controls.AddRange(@($t, $v))
    return [pscustomobject]@{ Card = $card; Led = $led; Value = $v }
}

# ---------- state ----------
$Settings = Get-MhSettings
$Manifest = $null
$HintShown = $false
$ModLed = $C.LedOff

# ---------- form ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'MineHub SMP'
$form.ClientSize = New-Object Drawing.Size(900, 640)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
$form.BackColor = $C.Bg; $form.ForeColor = $C.Text
$iconPath = Join-Path $ScriptDir 'minehub.ico'
# load images from memory so self-update can replace the files while the window is open
if (Test-Path $iconPath) { try { $form.Icon = New-Object Drawing.Icon((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($iconPath)))) } catch {} }

# banner
$banner = New-Object Windows.Forms.PictureBox
$banner.Location = New-Object Drawing.Point(0, 0); $banner.Size = New-Object Drawing.Size(900, 130)
$bannerPath = Join-Path $ScriptDir 'banner.png'
$banner.BackColor = $C.GrassDk
if (Test-Path $bannerPath) { try { $banner.Image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($bannerPath)))) } catch {} }
$form.Controls.Add($banner)
$sub = New-Label "pack — · launcher $script:LauncherVersion" 142 66 560 18 (New-Font 9.5 'Bold' 'Consolas') $C.LedOn
$sub.Parent = $banner
$banner.Controls.Add($sub)

# ports row
$portW = 276
$pFabric = New-PortCard 24 146 $portW 'USB-1 · FABRIC'
$pPack   = New-PortCard 312 146 $portW 'USB-2 · ПАК МОДІВ'
$pServer = New-PortCard 600 146 $portW 'USB-3 · СЕРВЕР'
$form.Controls.AddRange(@($pFabric.Card, $pPack.Card, $pServer.Card))
$pServer.Value.Size = New-Object Drawing.Size(196, 20)
$pServer.Value.Font = New-Font 9.5 'Bold'
$btnCopy = New-Object Windows.Forms.LinkLabel
$btnCopy.Text = 'копіювати адресу'; $btnCopy.Location = New-Object Drawing.Point(70, 50); $btnCopy.AutoSize = $true
$btnCopy.LinkColor = $C.Grass; $btnCopy.ActiveLinkColor = $C.LedOn; $btnCopy.Font = New-Font 9
$pServer.Card.Controls.Add($btnCopy)

# connected devices (mods)
$form.Controls.Add((New-Section 'ПІДКЛЮЧЕНІ ПРИСТРОЇ (МОДИ)' 24 236))
$modList = New-Object Windows.Forms.ListBox
$modList.Location = New-Object Drawing.Point(24, 256); $modList.Size = New-Object Drawing.Size(500, 268)
$modList.BackColor = $C.Panel; $modList.ForeColor = $C.Text; $modList.BorderStyle = 'None'
$modList.DrawMode = 'OwnerDrawFixed'; $modList.ItemHeight = 24; $modList.Font = New-Font 10
$modList.Add_DrawItem({
    param($s, $e)
    if ($e.Index -lt 0) { return }
    $g = $e.Graphics
    $g.SmoothingMode = 'AntiAlias'
    $bg = New-Object Drawing.SolidBrush($C.Panel)
    $g.FillRectangle($bg, $e.Bounds)
    $y = $e.Bounds.Y; $x = $e.Bounds.X
    $port = New-Object Drawing.SolidBrush($C.Port)
    $g.FillRectangle($port, $x + 8, $y + 7, 22, 10)
    $cont = New-Object Drawing.SolidBrush($C.Contact)
    $g.FillRectangle($cont, $x + 11, $y + 8, 14, 3)
    $led = New-Object Drawing.SolidBrush($script:ModLed)
    $g.FillEllipse($led, $x + 38, $y + 8, 8, 8)
    $txt = [string]$s.Items[$e.Index]
    $parts = $txt -split '\|', 2
    $fb = New-Object Drawing.SolidBrush($C.Text)
    $g.DrawString($parts[0], (New-Font 10 'Bold'), $fb, ($x + 54), ($y + 3))
    if ($parts.Count -gt 1) {
        $w = $g.MeasureString($parts[0], (New-Font 10 'Bold')).Width
        $db = New-Object Drawing.SolidBrush($C.Dim)
        $g.DrawString(('— ' + $parts[1]), (New-Font 9.5), $db, ($x + 58 + $w), ($y + 4))
    }
})
$form.Controls.Add($modList)

# news
$form.Controls.Add((New-Section 'НОВИНИ' 548 236))
$newsBox = New-Object Windows.Forms.Panel
$newsBox.Location = New-Object Drawing.Point(548, 256); $newsBox.Size = New-Object Drawing.Size(328, 150); $newsBox.BackColor = $C.Panel
$newsBar = New-Object Windows.Forms.Panel
$newsBar.Location = New-Object Drawing.Point(0, 0); $newsBar.Size = New-Object Drawing.Size(4, 150); $newsBar.BackColor = $C.Grass
$news = New-Label '' 14 8 306 136 (New-Font 9.5) $C.Text
$newsBox.Controls.AddRange(@($newsBar, $news))
$form.Controls.Add($newsBox)

# log
$form.Controls.Add((New-Section 'ЖУРНАЛ ПЕРЕДАЧІ' 548 416))
$log = New-Object Windows.Forms.TextBox
$log.Location = New-Object Drawing.Point(548, 436); $log.Size = New-Object Drawing.Size(328, 88)
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'
$log.BackColor = $C.Port; $log.ForeColor = $C.Grass; $log.BorderStyle = 'None'; $log.Font = New-Object Drawing.Font('Consolas', 8.5)
$form.Controls.Add($log)

# transfer bar (pixel progress)
$progBack = New-Object Windows.Forms.Panel
$progBack.Location = New-Object Drawing.Point(24, 536); $progBack.Size = New-Object Drawing.Size(852, 10); $progBack.BackColor = $C.Port
$progFill = New-Object Windows.Forms.Panel
$progFill.Location = New-Object Drawing.Point(0, 0); $progFill.Size = New-Object Drawing.Size(0, 10); $progFill.BackColor = $C.Grass
$progBack.Controls.Add($progFill)
$form.Controls.Add($progBack)
function Set-Progress([int]$pct) {
    $pct = [Math]::Max(0, [Math]::Min(100, $pct))
    $progFill.Width = [int](852 * $pct / 100)
    [Windows.Forms.Application]::DoEvents()
}

# footer: dirt strip
$footer = New-Object Windows.Forms.Panel
$footer.Location = New-Object Drawing.Point(0, 560); $footer.Size = New-Object Drawing.Size(900, 80); $footer.BackColor = $C.DirtDk
$grassTop = New-Object Windows.Forms.Panel
$grassTop.Location = New-Object Drawing.Point(0, 0); $grassTop.Size = New-Object Drawing.Size(900, 6); $grassTop.BackColor = $C.Grass
$footer.Controls.Add($grassTop)
$form.Controls.Add($footer)
$lnkFolder = New-Object Windows.Forms.LinkLabel
$lnkFolder.Text = 'Папка гри'; $lnkFolder.Location = New-Object Drawing.Point(24, 32); $lnkFolder.AutoSize = $true
$lnkSettings = New-Object Windows.Forms.LinkLabel
$lnkSettings.Text = 'Налаштування'; $lnkSettings.Location = New-Object Drawing.Point(120, 32); $lnkSettings.AutoSize = $true
foreach ($l in @($lnkFolder, $lnkSettings)) { $l.LinkColor = [Drawing.Color]::FromArgb(225, 205, 180); $l.ActiveLinkColor = $C.LedOn; $l.Font = New-Font 9.5; $l.LinkBehavior = 'HoverUnderline'; $l.BackColor = [Drawing.Color]::Transparent }
$btnUpdate = New-PixelButton '⟳ ОНОВИТИ' 540 18 160 46 $C.Dirt ([Drawing.Color]::FromArgb(60, 40, 26)) $C.Text
$btnPlay = New-PixelButton '▶ ГРАТИ' 716 18 160 46 $C.Grass $C.GrassDk ([Drawing.Color]::White)
$footer.Controls.AddRange(@($lnkFolder, $lnkSettings, $btnUpdate, $btnPlay))
$btnUpdate.Visible = $false

# ---------- helpers ----------
$script:LogAction = {
    param($msg)
    $log.AppendText("> $msg`r`n")
    [Windows.Forms.Application]::DoEvents()
}

function Set-Port($port, $ledColor, [string]$text) {
    $port.Led.BackColor = $ledColor
    $port.Value.Text = $text
    [Windows.Forms.Application]::DoEvents()
}

function Set-ModLeds($color) { $script:ModLed = $color; $modList.Invalidate() }

function Set-UpdateButton([bool]$visible) {
    $btnUpdate.Visible = $visible
    [Windows.Forms.Application]::DoEvents()
}

function Set-Busy([bool]$busy) {
    $btnUpdate.Enabled = -not $busy; $btnPlay.Enabled = -not $busy; $lnkSettings.Enabled = -not $busy
    if ($busy) { $form.Cursor = 'WaitCursor' } else { $form.Cursor = 'Default'; Set-Progress 0 }
}

function Show-Manifest($m) {
    $sub.Text = "pack $($m.pack_version) · Minecraft $($m.minecraft) · launcher $script:LauncherVersion"
    if ($m.PSObject.Properties['server']) {
        $pServer.Value.Text = [string]$m.server.address
    }
    $news.Text = ''
    if ($m.PSObject.Properties['news']) { $news.Text = (@($m.news) -join "`r`n`r`n") }
    $modList.Items.Clear()
    foreach ($x in @($m.mods)) {
        $label = [string]$x.slug
        if ($x.PSObject.Properties['title'] -and $x.title) { $label = [string]$x.title }
        if ($x.PSObject.Properties['note'] -and $x.note) { $label += "|$($x.note)" }
        [void]$modList.Items.Add($label)
    }
}

function Test-NeedsUpdate {
    $state = Get-MhState
    if (-not $Manifest) { return $true }
    if ([string]$state.packVersion -ne [string]$Manifest.pack_version) { return $true }
    return -not (Test-LocalInstall $Settings $state)
}

function Show-Installed {
    $st = Get-MhState
    $fab = 'не встановлено'
    if ($st.versionId) { $fab = ([string]$st.versionId) -replace '^fabric-loader-', 'loader ' }
    Set-Port $pFabric $C.LedOn $fab
    Set-Port $pPack $C.LedOn "v$($Manifest.pack_version) · актуальний"
    $pServer.Led.BackColor = $C.LedOn
    Set-ModLeds $C.LedOn
}

function Refresh-Info([bool]$allowSelfUpdate) {
    try {
        Set-Port $pPack $C.LedWarn 'перевіряю…'
        $script:Manifest = Get-MhManifest $Settings $ScriptDir
        if ($allowSelfUpdate) {
            $l = $null; if ($Manifest.PSObject.Properties['launcher']) { $l = $Manifest.launcher }
            if ($l -and $l.version -and (Compare-SemVer ([string]$l.version) $script:LauncherVersion) -gt 0) {
                Write-MhLog "Нова версія лаунчера: $($l.version) — оновлюю"
                if (Update-LauncherFiles $Manifest $ScriptDir) {
                    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$(Join-Path $ScriptDir 'MineHub.ps1')`"", '-Child') -WindowStyle Hidden
                    $form.Close(); return
                }
            }
        }
        Show-Manifest $Manifest
        if (Test-NeedsUpdate) {
            Set-UpdateButton $true
            $st = Get-MhState
            if ($st.versionId) { Set-Port $pFabric $C.LedOn (([string]$st.versionId) -replace '^fabric-loader-', 'loader ') } else { Set-Port $pFabric $C.LedWarn 'буде встановлено' }
            Set-Port $pPack $C.LedWarn "є оновлення → v$($Manifest.pack_version)"
            $pServer.Led.BackColor = $C.LedWarn
            Set-ModLeds $C.LedWarn
        } else {
            Set-UpdateButton $false
            Show-Installed
        }
    } catch {
        Set-UpdateButton $true
        Set-Port $pPack $C.LedErr 'немає зв''язку'
        Set-ModLeds $C.LedErr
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
    if ($n -gt 0) { Set-Progress ([int](100 * $i / $n)) }
}

function Do-Update {
    Set-Busy $true
    try {
        Set-Port $pPack $C.LedWarn 'передача даних…'
        Set-ModLeds $C.LedWarn
        $r = Invoke-MhUpdate $Settings $ScriptDir $ConfirmForeign $Progress
        $script:Manifest = $r.Manifest
        Show-Manifest $Manifest
        Set-UpdateButton $false
        Show-Installed
        Write-MhLog "Нових файлів: $($r.Downloaded). Можна грати!"
        return $true
    } catch {
        Set-UpdateButton $true
        Set-Port $pPack $C.LedErr 'помилка оновлення'
        Set-ModLeds $C.LedErr
        Write-MhLog "Помилка: $($_.Exception.Message)"
        [void][Windows.Forms.MessageBox]::Show("Не вдалося оновити:`r`n`r`n$($_.Exception.Message)", 'MineHub SMP', 'OK', 'Warning')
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
$btnCopy.Add_LinkClicked({ $a = $pServer.Value.Text; if ($a -and $a -ne '…') { [Windows.Forms.Clipboard]::SetText($a); Write-MhLog "Адресу скопійовано: $a" } })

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
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.BackColor = $C.Panel; $f.ForeColor = $C.Text
    if ($form.Icon) { $f.Icon = $form.Icon }
    $rows = @(
        @{ Label = 'Адреса маніфесту (порожньо = стандартна)'; Value = $Settings.manifestUrl; Browse = $null },
        @{ Label = 'Твій лаунчер Minecraft (порожньо = знайти автоматично)'; Value = $Settings.launcherPath; Browse = 'file' },
        @{ Label = 'Папка .minecraft'; Value = $Settings.mcDir; Browse = 'folder' }
    )
    $boxes = @()
    $y = 14
    foreach ($r in $rows) {
        $f.Controls.Add((New-Label $r.Label 16 $y 520 18 (New-Font 9) $C.Dim))
        $tb = New-Object Windows.Forms.TextBox
        $tb.Location = New-Object Drawing.Point(16, ($y + 20)); $tb.Size = New-Object Drawing.Size(430, 24); $tb.Text = $r.Value
        $tb.BackColor = $C.Port; $tb.ForeColor = $C.Text; $tb.BorderStyle = 'FixedSingle'
        $f.Controls.Add($tb); $boxes += $tb
        if ($r.Browse) {
            $b = New-PixelButton 'Огляд' 454 ($y + 17) 90 28 $C.PortRim $C.Port $C.Text
            $b.Font = New-Font 9 'Bold'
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
    $ok = New-PixelButton 'Зберегти' 344 200 100 36 $C.Grass $C.GrassDk ([Drawing.Color]::White)
    $cancel = New-PixelButton 'Скасувати' 450 200 100 36 $C.PortRim $C.Port $C.Text
    $ok.Font = New-Font 9.5 'Bold'; $cancel.Font = New-Font 9.5 'Bold'
    $ok.DialogResult = 'OK'; $cancel.DialogResult = 'Cancel'
    $f.Controls.AddRange(@($ok, $cancel)); $f.AcceptButton = $ok; $f.CancelButton = $cancel
    if ($f.ShowDialog($form) -eq 'OK') {
        $Settings.manifestUrl = $boxes[0].Text.Trim()
        if (-not $Settings.manifestUrl) { $Settings.manifestUrl = $script:DefaultManifestUrl }
        $Settings.launcherPath = $boxes[1].Text.Trim()
        if ($boxes[2].Text.Trim()) { $Settings.mcDir = $boxes[2].Text.Trim() }
        Save-MhSettings $Settings
        Refresh-Info $false
    }
})

$form.Add_Shown({ $form.Activate(); Refresh-Info $true })
[void]$form.ShowDialog()
