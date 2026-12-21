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
[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int attrValue, int attrSize);
'@
    $h = [MineHub.Win]::GetConsoleWindow()
    if ($h -ne [IntPtr]::Zero) { [void][MineHub.Win]::ShowWindow($h, 0) }
    # Own taskbar identity: otherwise Windows groups the window under powershell.exe and shows its icon.
    [void][MineHub.Win]::SetCurrentProcessExplicitAppUserModelID('Whysoez98.MineHubSMP.Launcher')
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
$script:UiVersion = '1.2.4'

# ---------- theme ----------
$C = @{
    Bg      = [Drawing.Color]::FromArgb(15, 17, 21)
    Card    = [Drawing.Color]::FromArgb(23, 26, 33)
    Card2   = [Drawing.Color]::FromArgb(30, 34, 43)
    Border  = [Drawing.Color]::FromArgb(40, 45, 56)
    Socket  = [Drawing.Color]::FromArgb(10, 11, 14)
    Text    = [Drawing.Color]::FromArgb(230, 232, 238)
    Dim     = [Drawing.Color]::FromArgb(138, 147, 166)
    LedOn   = [Drawing.Color]::FromArgb(61, 220, 132)
    LedWarn = [Drawing.Color]::FromArgb(255, 184, 64)
    LedErr  = [Drawing.Color]::FromArgb(255, 92, 92)
    LedOff  = [Drawing.Color]::FromArgb(70, 76, 90)
}
$Accents = [ordered]@{
    green  = @{ Name = 'Зелений';      Color = [Drawing.Color]::FromArgb(61, 220, 132) }
    grass  = @{ Name = 'Трав''яний';    Color = [Drawing.Color]::FromArgb(110, 190, 70) }
    blue   = @{ Name = 'Синій';        Color = [Drawing.Color]::FromArgb(84, 140, 255) }
    cyan   = @{ Name = 'Бірюзовий';    Color = [Drawing.Color]::FromArgb(45, 205, 220) }
    purple = @{ Name = 'Фіолетовий';   Color = [Drawing.Color]::FromArgb(162, 112, 255) }
    pink   = @{ Name = 'Рожевий';      Color = [Drawing.Color]::FromArgb(255, 110, 180) }
    red    = @{ Name = 'Червоний';     Color = [Drawing.Color]::FromArgb(255, 90, 95) }
    orange = @{ Name = 'Помаранчевий'; Color = [Drawing.Color]::FromArgb(255, 146, 64) }
    gold   = @{ Name = 'Золотий';      Color = [Drawing.Color]::FromArgb(240, 196, 60) }
    white  = @{ Name = 'Білий';        Color = [Drawing.Color]::FromArgb(225, 228, 236) }
}
function RGB3([int]$r, [int]$g, [int]$b) { [Drawing.Color]::FromArgb($r, $g, $b) }
# Each theme paints the window, the cards and (on Windows 11) the title bar.
$Themes = [ordered]@{
    graphite = @{ Name = 'Графіт';            Bg = (RGB3 15 17 21); Card = (RGB3 23 26 33); Card2 = (RGB3 30 34 43); Border = (RGB3 40 45 56); Socket = (RGB3 10 11 14) }
    earth    = @{ Name = 'Земля (коричнева)'; Bg = (RGB3 26 20 16); Card = (RGB3 37 29 23); Card2 = (RGB3 49 38 30); Border = (RGB3 68 53 42); Socket = (RGB3 16 12 9) }
    forest   = @{ Name = 'Ліс (зелена)';      Bg = (RGB3 14 21 16); Card = (RGB3 21 31 24); Card2 = (RGB3 29 42 32); Border = (RGB3 42 60 46); Socket = (RGB3 8 13 10) }
    midnight = @{ Name = 'Опівніч (синя)';    Bg = (RGB3 12 16 28); Card = (RGB3 19 25 42); Card2 = (RGB3 27 35 56); Border = (RGB3 40 50 76); Socket = (RGB3 7 9 16) }
    stone    = @{ Name = 'Камінь (сіра)';     Bg = (RGB3 32 33 35); Card = (RGB3 42 43 46); Card2 = (RGB3 53 54 58); Border = (RGB3 68 70 74); Socket = (RGB3 20 20 22) }
    black    = @{ Name = 'Чорна';             Bg = (RGB3 6 6 7);    Card = (RGB3 16 16 18); Card2 = (RGB3 25 25 28); Border = (RGB3 38 38 42); Socket = (RGB3 0 0 0) }
}

$Settings = Get-MhSettings
$th = $Themes[[string]$Settings.theme]; if (-not $th) { $th = $Themes['graphite'] }
foreach ($k in @('Bg', 'Card', 'Card2', 'Border', 'Socket')) { $C[$k] = $th[$k] }

function Get-ColorRef($col) { return ([int]$col.R) -bor (([int]$col.G) -shl 8) -bor (([int]$col.B) -shl 16) }
# Dark title bar (Windows 10/11); on Windows 11 also paints it in the theme colour.
function Set-TitleBar($wnd) {
    try {
        $h = $wnd.Handle
        $one = 1
        [void][MineHub.Win]::DwmSetWindowAttribute($h, 20, [ref]$one, 4)   # immersive dark mode
        [void][MineHub.Win]::DwmSetWindowAttribute($h, 19, [ref]$one, 4)   # same, older Windows 10 builds
        $cap = Get-ColorRef $C.Bg;     [void][MineHub.Win]::DwmSetWindowAttribute($h, 35, [ref]$cap, 4)
        $txt = Get-ColorRef $C.Text;   [void][MineHub.Win]::DwmSetWindowAttribute($h, 36, [ref]$txt, 4)
        $brd = Get-ColorRef $C.Border; [void][MineHub.Win]::DwmSetWindowAttribute($h, 34, [ref]$brd, 4)
    } catch {}
}
function Get-Accent { $a = $Accents[[string]$Settings.accent]; if (-not $a) { $a = $Accents['green'] }; return $a.Color }
$script:Accent = Get-Accent

function New-Font([float]$size, [string]$style = 'Regular', [string]$family = 'Segoe UI') { New-Object Drawing.Font($family, $size, [Drawing.FontStyle]$style) }
$F = @{
    Title  = New-Font 20 'Bold' 'Segoe UI Semibold'
    Sub    = New-Font 9 'Regular' 'Consolas'
    Cap    = New-Font 8 'Bold'
    Value  = New-Font 10.5 'Bold' 'Segoe UI Semibold'
    Body   = New-Font 9.5
    Small  = New-Font 9
    Button = New-Font 10.5 'Bold' 'Segoe UI Semibold'
    Play   = New-Font 12 'Bold' 'Segoe UI Semibold'
}

function Set-DoubleBuffer($ctl) {
    try { $ctl.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($ctl, $true, $null) } catch {}
}

function New-RoundPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = [Math]::Min($r * 2, [Math]::Min($w, $h))
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Lighten($col, [int]$v) { [Drawing.Color]::FromArgb([Math]::Max(0, [Math]::Min(255, $col.R + $v)), [Math]::Max(0, [Math]::Min(255, $col.G + $v)), [Math]::Max(0, [Math]::Min(255, $col.B + $v))) }

function New-Label($text, $x, $y, $w, $h, $font, $color) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object Drawing.Point($x, $y); $l.Size = New-Object Drawing.Size($w, $h)
    $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [Drawing.Color]::Transparent
    return $l
}

function New-Gradient([float]$x, [float]$y, [float]$w, [float]$h, $top, $bottom) {
    if ($h -lt 1) { $h = 1 }
    if ($w -lt 1) { $w = 1 }
    return New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.RectangleF($x, $y, $w, $h)), $top, $bottom, [float]90)
}
# soft drop shadow drawn inside the control's own bottom margin
function Draw-Shadow($g, [float]$x, [float]$y, [float]$w, [float]$h, [float]$r, [int]$depth = 4) {
    for ($i = $depth; $i -ge 1; $i--) {
        $a = [int](70 / ($i + 1))
        $sp = New-RoundPath ($x + 1) ($y + $i) ($w - 2) $h $r
        $g.FillPath((New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb($a, 0, 0, 0))), $sp)
    }
}
# fine grain texture for window backgrounds
function New-NoiseTile($base, [int]$size = 72, [int]$amp = 4) {
    $bmp = New-Object Drawing.Bitmap($size, $size)
    $rnd = New-Object Random(42)
    for ($yy = 0; $yy -lt $size; $yy++) {
        for ($xx = 0; $xx -lt $size; $xx++) {
            $d = $rnd.Next(-$amp, $amp + 1)
            if ($rnd.Next(0, 60) -eq 0) { $d += 6 }
            $bmp.SetPixel($xx, $yy, [Drawing.Color]::FromArgb(
                [Math]::Max(0, [Math]::Min(255, $base.R + $d)),
                [Math]::Max(0, [Math]::Min(255, $base.G + $d)),
                [Math]::Max(0, [Math]::Min(255, $base.B + $d))))
        }
    }
    return $bmp
}
$script:BgTile = New-NoiseTile $C.Bg

# Rounded card. Paint hook draws the rounded body; optional extra painter scriptblock gets (graphics, card).
function New-Card($x, $y, $w, $h, [scriptblock]$extra = $null) {
    $p = New-Object Windows.Forms.Panel
    $p.Location = New-Object Drawing.Point($x, $y); $p.Size = New-Object Drawing.Size($w, $h)
    $p.BackColor = [Drawing.Color]::Transparent
    Set-DoubleBuffer $p
    $p.Tag = @{ Extra = $extra; Led = $C.LedOff }
    $p.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        $fw = $s.Width - 1.5; $fh = $s.Height - 6
        Draw-Shadow $g 0.5 0.5 $fw $fh 14 5
        $path = New-RoundPath 0.5 0.5 $fw $fh 14
        $g.FillPath((New-Object Drawing.SolidBrush($C.Card)), $path)
        # light from above: gradient band at the top of the card
        $g.SetClip($path)
        $g.FillRectangle((New-Gradient 0 0 $s.Width 44 (Lighten $C.Card 9) $C.Card), 0, 0, $s.Width, 44)
        $g.ResetClip()
        $g.DrawPath((New-Object Drawing.Pen($C.Border, 1)), $path)
        # thin highlight on the top edge
        $hl = New-Object Drawing.Pen([Drawing.Color]::FromArgb(28, 255, 255, 255), 1)
        $g.DrawLine($hl, 14, 1.5, ($s.Width - 15), 1.5)
        if ($s.Tag.Extra) { & $s.Tag.Extra $g $s }
    })
    return $p
}

# Rounded button: 'fill' (accent) or 'outline'
function New-RoundButton($text, $x, $y, $w, $h, [string]$style, $font) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text; $b.Location = New-Object Drawing.Point($x, $y); $b.Size = New-Object Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.Cursor = 'Hand'
    $b.BackColor = [Drawing.Color]::Transparent
    $b.FlatAppearance.MouseOverBackColor = [Drawing.Color]::Transparent
    $b.FlatAppearance.MouseDownBackColor = [Drawing.Color]::Transparent
    $b.Font = $font; $b.TabStop = $false
    $b.Tag = @{ Style = $style; Hover = $false; Down = $false }
    Set-DoubleBuffer $b
    $b.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
    $b.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Tag.Down = $false; $this.Invalidate() })
    $b.Add_MouseDown({ $this.Tag.Down = $true; $this.Invalidate() })
    $b.Add_MouseUp({ $this.Tag.Down = $false; $this.Invalidate() })
    $b.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        $fw = $s.Width - 1.5; $fh = $s.Height - 4
        $dy = 0; if ($s.Tag.Down) { $dy = 2 }
        if (-not $s.Tag.Down) { Draw-Shadow $g 0.5 0.5 $fw $fh 10 3 }
        $path = New-RoundPath 0.5 (0.5 + $dy) $fw $fh 10
        $acc = $script:Accent
        if ($s.Tag.Style -eq 'fill') {
            $face = $acc
            if (-not $s.Enabled) { $face = $C.Border } elseif ($s.Tag.Down) { $face = Lighten $acc -25 } elseif ($s.Tag.Hover) { $face = Lighten $acc 18 }
            # bottom "edge" gives the button thickness
            $edge = New-RoundPath 0.5 (2.5 + $dy) $fw $fh 10
            $g.FillPath((New-Object Drawing.SolidBrush((Lighten $face -55))), $edge)
            $g.FillPath((New-Gradient 0 (0.5 + $dy) $s.Width $fh (Lighten $face 26) $face), $path)
            $fore = [Drawing.Color]::FromArgb(12, 14, 18)
        } else {
            $fill = $C.Card; if ($s.Tag.Hover) { $fill = $C.Card2 }
            $g.FillPath((New-Gradient 0 (0.5 + $dy) $s.Width $fh (Lighten $fill 10) $fill), $path)
            $bc = $C.Border; if ($s.Tag.Hover -or $s.Tag.Style -eq 'accent-outline') { $bc = $acc }
            $g.DrawPath((New-Object Drawing.Pen($bc, 1.5)), $path)
            $fore = $C.Text; if ($s.Tag.Style -eq 'accent-outline') { $fore = $acc }
            if (-not $s.Enabled) { $fore = $C.Dim }
        }
        $tr = New-Object Drawing.Rectangle(0, $dy, $s.Width, ($s.Height - 3))
        [Windows.Forms.TextRenderer]::DrawText($g, $s.Text, $s.Font, $tr, $fore, [Windows.Forms.TextFormatFlags]'HorizontalCenter,VerticalCenter,SingleLine')
    })
    return $b
}

# USB-C socket drawn at (x,y), w x h
function Draw-UsbC($g, [float]$x, [float]$y, [float]$w, [float]$h, $rim) {
    $outer = New-RoundPath $x $y $w $h ($h / 2)
    # recessed socket: dark at the top, slightly lighter at the bottom
    $g.FillPath((New-Gradient $x $y $w $h (Lighten $C.Socket -8) (Lighten $C.Socket 14)), $outer)
    $g.DrawPath((New-Object Drawing.Pen($rim, 1.5)), $outer)
    $lip = New-RoundPath ($x + 1) ($y + 1.5) ($w - 2) ($h - 2) (($h - 2) / 2)
    $g.DrawPath((New-Object Drawing.Pen([Drawing.Color]::FromArgb(90, 0, 0, 0), 1.5)), $lip)
    $tw = $w * 0.56; $th = [Math]::Max(3, $h * 0.2)
    $tongue = New-RoundPath ($x + ($w - $tw) / 2) ($y + ($h - $th) / 2) $tw $th ($th / 2)
    $g.FillPath((New-Gradient 0 ($y + ($h - $th) / 2) 10 $th (Lighten $C.Dim 30) $C.Dim), $tongue)
}

function Draw-Led($g, [float]$x, [float]$y, [float]$d, $color) {
    if ($color -ne $C.LedOff) {
        $glow = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(50, $color.R, $color.G, $color.B))
        $g.FillEllipse($glow, $x - 3, $y - 3, $d + 6, $d + 6)
    }
    $g.FillEllipse((New-Object Drawing.SolidBrush($color)), $x, $y, $d, $d)
}

# ---------- form ----------
$form = New-Object Windows.Forms.Form
$form.Text = 'MineHub SMP'
$form.ClientSize = New-Object Drawing.Size(900, 630)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'; $form.MaximizeBox = $false
$form.BackColor = $C.Bg; $form.ForeColor = $C.Text
$form.BackgroundImage = $script:BgTile; $form.BackgroundImageLayout = 'Tile'
Set-DoubleBuffer $form
$form.Add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $acc = $script:Accent
    $top = [Drawing.Color]::FromArgb(34, $acc.R, $acc.G, $acc.B)
    $bot = [Drawing.Color]::FromArgb(0, $acc.R, $acc.G, $acc.B)
    $g.FillRectangle((New-Gradient 0 0 $s.ClientSize.Width 110 $top $bot), 0, 0, $s.ClientSize.Width, 110)
})
$form.Add_HandleCreated({ Set-TitleBar $this })
$iconPath = Join-Path $ScriptDir 'minehub.ico'
if (Test-Path $iconPath) { try { $form.Icon = New-Object Drawing.Icon((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($iconPath)))) } catch {} }

# header
$logo = New-Object Windows.Forms.PictureBox
$logo.Location = New-Object Drawing.Point(24, 18); $logo.Size = New-Object Drawing.Size(60, 60); $logo.SizeMode = 'Zoom'; $logo.BackColor = [Drawing.Color]::Transparent
$logoPath = Join-Path $ScriptDir 'logo.png'
if (Test-Path $logoPath) { try { $logo.Image = [Drawing.Image]::FromStream((New-Object IO.MemoryStream(,[IO.File]::ReadAllBytes($logoPath)))) } catch {} }
$form.Controls.Add($logo)
$form.Controls.Add((New-Label 'MineHub SMP' 94 16 420 38 $F.Title $C.Text))
$sub = New-Label "launcher $script:LauncherVersion" 97 54 520 18 $F.Sub $C.Dim
$form.Controls.Add($sub)

# status pill on the right of the header
$pill = New-Object Windows.Forms.Panel
$pill.Location = New-Object Drawing.Point(676, 30); $pill.Size = New-Object Drawing.Size(200, 38); $pill.BackColor = [Drawing.Color]::Transparent
Set-DoubleBuffer $pill
$pill.Tag = @{ Text = 'перевірка…'; Led = $C.LedOff }
$pill.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $ph = $s.Height - 4.5
    Draw-Shadow $g 0.5 0.5 ($s.Width - 1.5) $ph 16 3
    $path = New-RoundPath 0.5 0.5 ($s.Width - 1.5) $ph 16
    $g.FillPath((New-Gradient 0 0 $s.Width $ph (Lighten $C.Card 10) $C.Card), $path)
    $g.DrawPath((New-Object Drawing.Pen($C.Border, 1)), $path)
    Draw-Led $g 14 12 10 $s.Tag.Led
    $r = New-Object Drawing.Rectangle(32, 0, ($s.Width - 40), [int]$ph)
    [Windows.Forms.TextRenderer]::DrawText($g, $s.Tag.Text, $F.Small, $r, $C.Text, [Windows.Forms.TextFormatFlags]'Left,VerticalCenter,SingleLine,EndEllipsis')
})
$form.Controls.Add($pill)

$sep = New-Object Windows.Forms.Panel
$sep.Location = New-Object Drawing.Point(24, 94); $sep.Size = New-Object Drawing.Size(852, 1); $sep.BackColor = $C.Border
$form.Controls.Add($sep)

# ---------- port cards ----------
$PortPainter = {
    param($g, $card)
    Draw-UsbC $g 16 18 54 22 $C.Border
    Draw-Led $g 38 52 8 $card.Tag.Led
}
function New-Port($x, $title) {
    $card = New-Card $x 110 276 84 $PortPainter
    $card.Controls.Add((New-Label $title 86 16 180 16 $F.Cap $C.Dim))
    $v = New-Label '—' 86 34 184 22 $F.Value $C.Text
    $card.Controls.Add($v)
    return [pscustomobject]@{ Card = $card; Value = $v }
}
$pFabric = New-Port 24 'USB-C 1 · FABRIC'
$pPack   = New-Port 312 'USB-C 2 · ПАК'
$pServer = New-Port 600 'USB-C 3 · СЕРВЕР'
$form.Controls.AddRange(@($pFabric.Card, $pPack.Card, $pServer.Card))
$pServer.Value.Font = New-Font 9.5 'Bold' 'Segoe UI Semibold'
$lnkCopy = New-Object Windows.Forms.LinkLabel
$lnkCopy.Text = 'Копіювати адресу'; $lnkCopy.Location = New-Object Drawing.Point(86, 58); $lnkCopy.AutoSize = $true
$lnkCopy.Font = $F.Small; $lnkCopy.LinkBehavior = 'HoverUnderline'; $lnkCopy.BackColor = [Drawing.Color]::Transparent
$pServer.Card.Controls.Add($lnkCopy)
$pPackHint = New-Label '' 86 58 184 18 $F.Small $C.Dim
$pPack.Card.Controls.Add($pPackHint)

# ---------- devices (mods) ----------
$devCard = New-Card 24 210 520 316
$form.Controls.Add($devCard)
$devTitle = New-Label 'Підключені пристрої' 18 14 300 22 $F.Value $C.Text
$devCount = New-Label '' 320 16 182 20 $F.Small $C.Dim
$devCount.TextAlign = 'TopRight'
$devCard.Controls.AddRange(@($devTitle, $devCount))
$modList = New-Object Windows.Forms.ListBox
$modList.Location = New-Object Drawing.Point(10, 44); $modList.Size = New-Object Drawing.Size(500, 262)
$modList.BackColor = $C.Card; $modList.ForeColor = $C.Text; $modList.BorderStyle = 'None'
$modList.DrawMode = 'OwnerDrawFixed'; $modList.ItemHeight = 30; $modList.IntegralHeight = $false
$script:ModLed = $C.LedOff
$modList.Add_DrawItem({
    param($s, $e)
    if ($e.Index -lt 0) { return }
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $b = $e.Bounds
    $g.FillRectangle((New-Object Drawing.SolidBrush($C.Card)), $b)
    if (($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0) {
        $hp = New-RoundPath ($b.X + 2) ($b.Y + 2) ($b.Width - 4) ($b.Height - 4) 8
        $g.FillPath((New-Object Drawing.SolidBrush($C.Card2)), $hp)
    }
    Draw-UsbC $g ($b.X + 10) ($b.Y + 9) 26 12 $C.Border
    Draw-Led $g ($b.X + 46) ($b.Y + 11) 8 $script:ModLed
    $parts = ([string]$s.Items[$e.Index]) -split '\|', 2
    $r1 = New-Object Drawing.Rectangle(($b.X + 64), $b.Y, 210, $b.Height)
    [Windows.Forms.TextRenderer]::DrawText($g, $parts[0], $F.Value, $r1, $C.Text, [Windows.Forms.TextFormatFlags]'Left,VerticalCenter,SingleLine,EndEllipsis')
    if ($parts.Count -gt 1) {
        $r2 = New-Object Drawing.Rectangle(($b.X + 278), $b.Y, ($b.Width - 286), $b.Height)
        [Windows.Forms.TextRenderer]::DrawText($g, $parts[1], $F.Small, $r2, $C.Dim, [Windows.Forms.TextFormatFlags]'Left,VerticalCenter,SingleLine,EndEllipsis')
    }
})
$devCard.Controls.Add($modList)

# ---------- news ----------
$newsCard = New-Card 560 210 316 166 {
    param($g, $card)
    $g.FillRectangle((New-Object Drawing.SolidBrush($script:Accent)), 18, 46, 3, ($card.Height - 62))
}
$form.Controls.Add($newsCard)
$newsCard.Controls.Add((New-Label 'Новини' 18 14 200 22 $F.Value $C.Text))
$news = New-Label '' 30 44 272 112 $F.Body $C.Text
$newsCard.Controls.Add($news)

# ---------- log ----------
$logCard = New-Card 560 386 316 140
$form.Controls.Add($logCard)
$logCard.Controls.Add((New-Label 'Журнал' 18 12 200 20 $F.Value $C.Text))
$log = New-Object Windows.Forms.TextBox
$log.Location = New-Object Drawing.Point(18, 38); $log.Size = New-Object Drawing.Size(284, 92)
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'
$log.BackColor = $C.Card; $log.ForeColor = $C.Dim; $log.BorderStyle = 'None'; $log.Font = New-Object Drawing.Font('Consolas', 8.5)
$logCard.Controls.Add($log)

# ---------- progress ----------
$prog = New-Object Windows.Forms.Panel
$prog.Location = New-Object Drawing.Point(24, 540); $prog.Size = New-Object Drawing.Size(852, 6); $prog.BackColor = [Drawing.Color]::Transparent
Set-DoubleBuffer $prog
$prog.Tag = @{ Pct = 0 }
$prog.Add_Paint({
    param($s, $e)
    $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
    $g.FillPath((New-Object Drawing.SolidBrush($C.Card2)), (New-RoundPath 0 0 ($s.Width - 1) ($s.Height - 1) 3))
    $w = [float](($s.Width - 1) * $s.Tag.Pct / 100)
    if ($w -ge 6) { $g.FillPath((New-Object Drawing.SolidBrush($script:Accent)), (New-RoundPath 0 0 $w ($s.Height - 1) 3)) }
})
$form.Controls.Add($prog)
function Set-Progress([int]$pct) { $prog.Tag.Pct = [Math]::Max(0, [Math]::Min(100, $pct)); $prog.Invalidate(); [Windows.Forms.Application]::DoEvents() }

# ---------- footer ----------
$btnFolder   = New-RoundButton 'Папка гри' 24 566 130 44 'outline' $F.Button
$btnSettings = New-RoundButton 'Налаштування' 164 566 150 44 'outline' $F.Button
$btnUpdate   = New-RoundButton 'Оновити' 556 566 150 44 'accent-outline' $F.Button
$btnPlay     = New-RoundButton '▶   ГРАТИ' 716 566 160 44 'fill' $F.Play
$form.Controls.AddRange(@($btnFolder, $btnSettings, $btnUpdate, $btnPlay))
$btnUpdate.Visible = $false

function Apply-Accent {
    $script:Accent = Get-Accent
    $lnkCopy.LinkColor = $script:Accent; $lnkCopy.ActiveLinkColor = Lighten $script:Accent 30
    $form.Refresh()
}
Apply-Accent

# ---------- helpers ----------
$script:LogAction = {
    param($msg)
    $log.AppendText("$msg`r`n")
    [Windows.Forms.Application]::DoEvents()
}

function Set-Port($port, $ledColor, [string]$text) {
    $port.Card.Tag.Led = $ledColor; $port.Card.Invalidate()
    if ($null -ne $text) { $port.Value.Text = $text }
    [Windows.Forms.Application]::DoEvents()
}
function Set-Pill($ledColor, [string]$text) { $pill.Tag.Led = $ledColor; $pill.Tag.Text = $text; $pill.Invalidate() }
function Set-ModLeds($color) { $script:ModLed = $color; $modList.Invalidate() }
function Set-UpdateButton([bool]$visible) { $btnUpdate.Visible = $visible; [Windows.Forms.Application]::DoEvents() }

function Set-Busy([bool]$busy) {
    foreach ($b in @($btnUpdate, $btnPlay, $btnSettings)) { $b.Enabled = -not $busy; $b.Invalidate() }
    if ($busy) { $form.Cursor = 'WaitCursor' } else { $form.Cursor = 'Default'; Set-Progress 0 }
}

function Show-Manifest($m) {
    $sub.Text = "pack $($m.pack_version)  ·  Minecraft $($m.minecraft)  ·  launcher $script:LauncherVersion"
    if ($m.PSObject.Properties['server']) { $pServer.Value.Text = [string]$m.server.address }
    $news.Text = ''
    if ($m.PSObject.Properties['news']) { $news.Text = (@($m.news) -join "`r`n`r`n") }
    $modList.Items.Clear()
    foreach ($x in @($m.mods)) {
        $label = [string]$x.slug
        if ($x.PSObject.Properties['title'] -and $x.title) { $label = [string]$x.title }
        if ($x.PSObject.Properties['note'] -and $x.note) { $label += "|$($x.note)" }
        [void]$modList.Items.Add($label)
    }
    $devCount.Text = "$(@($m.mods).Count) підключено"
}

function Test-NeedsUpdate {
    $state = Get-MhState
    if (-not $Manifest) { return $true }
    if ([string]$state.packVersion -ne [string]$Manifest.pack_version) { return $true }
    return -not (Test-LocalInstall $Settings $state)
}

function Get-FabricText { $st = Get-MhState; if ($st.versionId) { return (([string]$st.versionId) -replace '^fabric-loader-', 'loader ') }; return 'не встановлено' }

function Show-Installed {
    Set-Port $pFabric $C.LedOn (Get-FabricText)
    Set-Port $pPack $C.LedOn "v$($Manifest.pack_version)"
    $pPackHint.Text = 'актуальна версія'
    Set-Port $pServer $C.LedOn $null
    Set-ModLeds $C.LedOn
    Set-Pill $C.LedOn 'Готово до гри'
}

function Refresh-Info([bool]$allowSelfUpdate) {
    try {
        Set-Pill $C.LedWarn 'Перевіряю оновлення…'
        $script:Manifest = Get-MhManifest $Settings $ScriptDir
        if ($allowSelfUpdate) {
            $l = $null; if ($Manifest.PSObject.Properties['launcher']) { $l = $Manifest.launcher }
            if ($l -and $l.version -and (Compare-SemVer ([string]$l.version) (Get-LocalLauncherVersion)) -gt 0) {
                Write-MhLog "Нова версія лаунчера: $($l.version) — оновлюю"
                Set-Pill $C.LedWarn 'Оновлюю лаунчер…'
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
            if ($st.versionId) { Set-Port $pFabric $C.LedOn (Get-FabricText) } else { Set-Port $pFabric $C.LedWarn 'буде встановлено' }
            Set-Port $pPack $C.LedWarn "v$($Manifest.pack_version)"
            $pPackHint.Text = 'є оновлення'
            Set-Port $pServer $C.LedWarn $null
            Set-ModLeds $C.LedWarn
            Set-Pill $C.LedWarn 'Є оновлення'
        } else {
            Set-UpdateButton $false
            Show-Installed
        }
    } catch {
        Set-UpdateButton $true
        Set-Port $pPack $C.LedErr 'немає зв''язку'
        $pPackHint.Text = 'спробуй ще раз'
        Set-ModLeds $C.LedErr
        Set-Pill $C.LedErr 'Немає зв''язку'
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
$Progress = { param($i, $n, $file) if ($n -gt 0) { Set-Progress ([int](100 * $i / $n)) } }

function Do-Update {
    Set-Busy $true
    try {
        Set-Pill $C.LedWarn 'Передача даних…'
        Set-Port $pPack $C.LedWarn $null; $pPackHint.Text = 'завантаження…'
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
        Set-Port $pPack $C.LedErr $null; $pPackHint.Text = 'помилка оновлення'
        Set-ModLeds $C.LedErr
        Set-Pill $C.LedErr 'Помилка оновлення'
        Write-MhLog "Помилка: $($_.Exception.Message)"
        [void][Windows.Forms.MessageBox]::Show("Не вдалося оновити:`r`n`r`n$($_.Exception.Message)", 'MineHub SMP', 'OK', 'Warning')
        return $false
    } finally { Set-Busy $false }
}

function Pick-Launcher {
    $dlg = New-Object Windows.Forms.OpenFileDialog
    $dlg.Title = 'Вкажи свій лаунчер Minecraft (MinecraftLauncher.exe або TLauncher.exe)'
    $dlg.Filter = 'Програма (*.exe)|*.exe'
    if ($dlg.ShowDialog() -eq 'OK') { $Settings.launcherPath = $dlg.FileName; Save-MhSettings $Settings; return $dlg.FileName }
    return $null
}

# ---------- settings dialog ----------
function New-Check($text, $x, $y, [bool]$value) {
    # modern toggle switch (a plain flat CheckBox draws a white check on a white box)
    $sw = New-Object Windows.Forms.Panel
    $sw.Location = New-Object Drawing.Point($x, $y); $sw.Size = New-Object Drawing.Size(500, 26)
    $sw.BackColor = $C.Card; $sw.Cursor = 'Hand'
    Set-DoubleBuffer $sw
    $sw.Tag = @{ On = $value; Text = $text; Hover = $false }
    $sw.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
    $sw.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Invalidate() })
    $sw.Add_Click({ $this.Tag.On = -not $this.Tag.On; $this.Invalidate() })
    $sw.Add_Paint({
        param($s, $e)
        $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
        $g.Clear($C.Card)
        $track = New-RoundPath 0.5 3.5 40 19 9.5
        if ($s.Tag.On) { $fill = $script:Accent } else { $fill = $C.Card2 }
        $g.FillPath((New-Object Drawing.SolidBrush($fill)), $track)
        $bc = $C.Border; if ($s.Tag.On) { $bc = $script:Accent } elseif ($s.Tag.Hover) { $bc = $C.Dim }
        $g.DrawPath((New-Object Drawing.Pen($bc, 1)), $track)
        if ($s.Tag.On) { $kx = 23; $kc = [Drawing.Color]::FromArgb(12, 14, 18) } else { $kx = 4; $kc = $C.Dim }
        $g.FillEllipse((New-Object Drawing.SolidBrush($kc)), $kx, 6.5, 14, 14)
        $r = New-Object Drawing.Rectangle(52, 0, ($s.Width - 52), $s.Height)
        [Windows.Forms.TextRenderer]::DrawText($g, $s.Tag.Text, $F.Body, $r, $C.Text, [Windows.Forms.TextFormatFlags]'Left,VerticalCenter,SingleLine')
    })
    return $sw
}
function New-Combo($x, $y, $w, $items, [int]$index) {
    $ctl = New-Object Windows.Forms.ComboBox
    $ctl.Location = New-Object Drawing.Point($x, $y); $ctl.Size = New-Object Drawing.Size($w, 26)
    $ctl.DropDownStyle = 'DropDownList'; $ctl.FlatStyle = 'Flat'; $ctl.BackColor = $C.Card2; $ctl.ForeColor = $C.Text; $ctl.Font = $F.Body
    foreach ($i in $items) { [void]$ctl.Items.Add($i) }
    $ctl.SelectedIndex = [Math]::Max(0, [Math]::Min($index, $items.Count - 1))
    return $ctl
}
function New-TextField($x, $y, $w, $value) {
    $t = New-Object Windows.Forms.TextBox
    $t.Location = New-Object Drawing.Point($x, $y); $t.Size = New-Object Drawing.Size($w, 26); $t.Text = $value
    $t.BackColor = $C.Card2; $t.ForeColor = $C.Text; $t.BorderStyle = 'FixedSingle'; $t.Font = $F.Small
    return $t
}

function Show-SettingsDialog {
    $dlgForm = New-Object Windows.Forms.Form
    $dlgForm.Text = 'Налаштування · MineHub SMP'; $dlgForm.ClientSize = New-Object Drawing.Size(600, 596); $dlgForm.StartPosition = 'CenterParent'
    $dlgForm.FormBorderStyle = 'FixedDialog'; $dlgForm.MaximizeBox = $false; $dlgForm.MinimizeBox = $false; $dlgForm.BackColor = $C.Bg; $dlgForm.ForeColor = $C.Text
    if ($form.Icon) { $dlgForm.Icon = $form.Icon }
    $dlgForm.BackgroundImage = $script:BgTile; $dlgForm.BackgroundImageLayout = 'Tile'
    Set-DoubleBuffer $dlgForm
    $dlgForm.Add_HandleCreated({ Set-TitleBar $this })

    # --- Гра ---
    $cGame = New-Card 20 16 560 136
    $cGame.Controls.Add((New-Label 'Гра' 18 12 200 22 $F.Value $C.Text))
    $cGame.Controls.Add((New-Label 'Пам''ять для гри' 18 46 200 20 $F.Body $C.Text))
    $ramOpts = @(0, 2, 3, 4, 6, 8)
    $ramNames = @('Не змінювати', '2 ГБ', '3 ГБ', '4 ГБ (рекомендовано)', '6 ГБ', '8 ГБ')
    $cbRam = New-Combo 300 42 240 $ramNames ([Array]::IndexOf($ramOpts, [int]$Settings.ramGb))
    $cGame.Controls.Add($cbRam)
    $cGame.Controls.Add((New-Label 'працює для офіційного лаунчера (профіль MineHub SMP)' 18 70 520 18 $F.Small $C.Dim))
    $chShader = New-Check 'Вмикати легкий шейдер за замовчуванням' 18 98 ([bool]$Settings.defaultShader)
    $cGame.Controls.Add($chShader)

    # --- Лаунчер ---
    $cApp = New-Card 20 164 560 192
    $cApp.Controls.Add((New-Label 'Лаунчер' 18 12 200 22 $F.Value $C.Text))
    $chAuto = New-Check 'Перевіряти оновлення при запуску' 18 44 ([bool]$Settings.autoCheck)
    $chClose = New-Check 'Закривати лаунчер після запуску гри' 18 74 ([bool]$Settings.closeOnPlay)
    $cApp.Controls.AddRange(@($chAuto, $chClose))
    $cApp.Controls.Add((New-Label 'Тема' 18 112 200 20 $F.Body $C.Text))
    $themeKeys = @($Themes.Keys)
    $cbTheme = New-Combo 300 108 240 @($themeKeys | ForEach-Object { $Themes[$_].Name }) ([Array]::IndexOf($themeKeys, [string]$Settings.theme))
    $cApp.Controls.Add($cbTheme)
    $cApp.Controls.Add((New-Label 'Колір акценту' 18 148 200 20 $F.Body $C.Text))
    $accKeys = @($Accents.Keys)
    $cbAcc = New-Combo 300 144 240 @($accKeys | ForEach-Object { $Accents[$_].Name }) ([Array]::IndexOf($accKeys, [string]$Settings.accent))
    $cApp.Controls.Add($cbAcc)

    # --- Шляхи ---
    $cPath = New-Card 20 368 560 166
    $cPath.Controls.Add((New-Label 'Шляхи' 18 12 200 22 $F.Value $C.Text))
    $cPath.Controls.Add((New-Label 'Лаунчер Minecraft (порожньо = знайти автоматично)' 18 40 520 18 $F.Small $C.Dim))
    $tbLauncher = New-TextField 18 60 418 $Settings.launcherPath
    $bL = New-RoundButton 'Огляд' 446 57 96 30 'outline' $F.Small
    $cPath.Controls.Add((New-Label 'Папка .minecraft' 18 98 520 18 $F.Small $C.Dim))
    $tbMc = New-TextField 18 118 418 $Settings.mcDir
    $bM = New-RoundButton 'Огляд' 446 115 96 30 'outline' $F.Small
    $cPath.Controls.AddRange(@($tbLauncher, $bL, $tbMc, $bM))
    $bL.Add_Click({ $d = New-Object Windows.Forms.OpenFileDialog; $d.Filter = 'Програма (*.exe)|*.exe'; if ($d.ShowDialog() -eq 'OK') { $tbLauncher.Text = $d.FileName } })
    $bM.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog; if ($d.ShowDialog() -eq 'OK') { $tbMc.Text = $d.SelectedPath } })

    # --- buttons ---
    $bVerify = New-RoundButton 'Перевірити файли' 20 546 160 38 'outline' $F.Small
    $bAppDir = New-RoundButton 'Папка лаунчера' 188 546 140 38 'outline' $F.Small
    $bCancel = New-RoundButton 'Скасувати' 368 546 100 38 'outline' $F.Small
    $bSave   = New-RoundButton 'Зберегти' 476 546 104 38 'fill' $F.Button
    $dlgForm.Controls.AddRange(@($cGame, $cApp, $cPath, $bVerify, $bAppDir, $bCancel, $bSave))
    $dlgForm.Tag = 'cancel'
    $bVerify.Add_Click({ $dlgForm.Tag = 'verify'; $dlgForm.Close() })
    $bAppDir.Add_Click({ Start-Process explorer.exe $ScriptDir })
    $bCancel.Add_Click({ $dlgForm.Tag = 'cancel'; $dlgForm.Close() })
    $bSave.Add_Click({ $dlgForm.Tag = 'save'; $dlgForm.Close() })
    [void]$dlgForm.ShowDialog($form)

    if ($dlgForm.Tag -eq 'save') {
        $Settings.ramGb = $ramOpts[[Math]::Max(0, $cbRam.SelectedIndex)]
        $Settings.defaultShader = [bool]$chShader.Tag.On
        $Settings.autoCheck = [bool]$chAuto.Tag.On
        $Settings.closeOnPlay = [bool]$chClose.Tag.On
        $Settings.accent = $accKeys[[Math]::Max(0, $cbAcc.SelectedIndex)]
        $newTheme = $themeKeys[[Math]::Max(0, $cbTheme.SelectedIndex)]
        $themeChanged = ([string]$Settings.theme -ne $newTheme)
        $Settings.theme = $newTheme
        $Settings.launcherPath = $tbLauncher.Text.Trim()
        if ($tbMc.Text.Trim()) { $Settings.mcDir = $tbMc.Text.Trim() }
        Save-MhSettings $Settings
        if ($themeChanged) {
            # the whole window is rebuilt in the new colours
            Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$(Join-Path $ScriptDir 'MineHub.ps1')`"", '-Child') -WindowStyle Hidden
            $form.Close(); return
        }
        Apply-Accent
        Write-MhLog 'Налаштування збережено'
        # memory / profile changes are written on the next update; do it now if the pack is installed
        if ((Get-MhState).versionId) { [void](Set-LauncherProfile $Settings.mcDir (Get-MhState).versionId 'MineHub SMP' ([int]$Settings.ramGb)) }
        Refresh-Info $false
    } elseif ($dlgForm.Tag -eq 'verify') {
        $st = Get-MhState; $st.packVersion = ''; Save-MhState $st
        [void](Do-Update)
    }
}

# ---------- events ----------
$lnkCopy.Add_LinkClicked({ $a = $pServer.Value.Text; if ($a -and $a -ne '—') { [Windows.Forms.Clipboard]::SetText($a); Write-MhLog "Адресу скопійовано: $a" } })
$btnUpdate.Add_Click({ [void](Do-Update) })
$btnFolder.Add_Click({ if (Test-Path $Settings.mcDir) { Start-Process explorer.exe $Settings.mcDir } })
$btnSettings.Add_Click({ Show-SettingsDialog })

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
    if ($Settings.closeOnPlay) { $form.Close() }
})

$Manifest = $null
$HintShown = $false
$form.Add_Shown({
    $form.Activate()
    Update-ShortcutIcons $ScriptDir
    if ($Settings.autoCheck) { Refresh-Info $true }
    else {
        Set-Pill $C.LedOff 'Автоперевірку вимкнено'
        Set-Port $pFabric $C.LedOff (Get-FabricText)
        Set-Port $pPack $C.LedOff '—'; $pPackHint.Text = 'натисни «Оновити»'
        Set-UpdateButton $true
    }
})
[void]$form.ShowDialog()
