<# :
@echo off
set "CH_FILE=%~f0"
start "" powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -Command "iex ([IO.File]::ReadAllText($env:CH_FILE, [Text.Encoding]::UTF8))"
exit /b
#>
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @"
using System.Windows.Forms;
using System.Runtime.InteropServices;
public class Overlay : Form {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams { get {
        CreateParams p = base.CreateParams;
        p.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x8 | 0x08000000;
        return p; } }
}
public class Board : Panel { public Board() { DoubleBuffered = true; } }
"@
[void][Overlay]::SetProcessDPIAware()

$file = Join-Path $env:APPDATA 'crosshair.json'
$S = @{ Shape=0; Thickness=2; Length=10; Gap=0; Size=10; CircleGap=0; Dot=2; Ring=0; Opacity=100; Color=-1; Drawing=('0' * 961) }
if (Test-Path $file) {
    try { (Get-Content $file -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $S[$_.Name] = $_.Value } } catch {}
}

$key = [Drawing.Color]::FromArgb(255, 1, 0, 1)
$screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$overlay = New-Object Overlay
$overlay.FormBorderStyle = 'None'
$overlay.StartPosition = 'Manual'
$overlay.ShowInTaskbar = $false
$overlay.TopMost = $true
$overlay.BackColor = $key
$overlay.TransparencyKey = $key
$overlay.SetBounds([Math]::Floor($screen.Width / 2) - 100, [Math]::Floor($screen.Height / 2) - 100, 200, 200)

$overlay.Add_Paint({
    $g = $_.Graphics
    $color = [Drawing.Color]::FromArgb([int]$S.Color)
    $brush = New-Object Drawing.SolidBrush $color
    $t = [int]$S.Thickness
    $pen = New-Object Drawing.Pen $color, $t
    $c = 100
    $h = [Math]::Floor($t / 2)
    function Cross($gap, $len) {
        $g.FillRectangle($brush, $c - $gap - $len, $c - $h, $len, $t)
        $g.FillRectangle($brush, $c - $h + $t + $gap, $c - $h, $len, $t)
        $g.FillRectangle($brush, $c - $h, $c - $gap - $len, $t, $len)
        $g.FillRectangle($brush, $c - $h, $c - $h + $t + $gap, $t, $len)
        if ($gap -eq 0) { $g.FillRectangle($brush, $c - $h, $c - $h, $t, $t) }
    }
    function Dot($r) { $g.FillEllipse($brush, $c - $r, $c - $r, 2 * $r, 2 * $r) }
    switch ([int]$S.Shape) {
        0 { Cross ([int]$S.Gap) ([int]$S.Length) }
        1 { Dot ($t + 1) }
        2 { $r = [int]$S.Size; $g.DrawRectangle($pen, $c - $r, $c - $r, 2 * $r, 2 * $r) }
        3 {
            $r = [int]$S.Size; $gap = [int]$S.CircleGap
            if ($gap -eq 0) { $g.DrawEllipse($pen, $c - $r, $c - $r, 2 * $r, 2 * $r) }
            else { foreach ($i in 0..3) { $g.DrawArc($pen, $c - $r, $c - $r, 2 * $r, 2 * $r, $i * 90 + $gap / 2, 90 - $gap) } }
        }
        4 {
            if ([int]$S.Length -gt 0) { Cross ([int]$S.Gap) ([int]$S.Length) }
            if ([int]$S.Dot -gt 0) { Dot ([int]$S.Dot) }
            $r = [int]$S.Ring
            if ($r -gt 0) { $g.DrawEllipse($pen, $c - $r, $c - $r, 2 * $r, 2 * $r) }
        }
        5 {
            for ($i = 0; $i -lt 961; $i++) {
                if ($S.Drawing[$i] -eq '1') { $g.FillRectangle($brush, 69 + 2 * ($i % 31), 69 + 2 * [Math]::Floor($i / 31), 2, 2) }
            }
        }
    }
    $brush.Dispose(); $pen.Dispose()
})

function Apply { $overlay.Opacity = [int]$S.Opacity / 100; $overlay.Invalidate() }
function Dark($control) { $control.BackColor = [Drawing.Color]::FromArgb(30, 30, 30); $control.ForeColor = 'White' }

$form = New-Object Windows.Forms.Form
$form.Text = 'Crosshair'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.AutoSize = $true
$form.AutoScaleMode = 'Dpi'
Dark $form
$panel = New-Object Windows.Forms.FlowLayoutPanel
$panel.FlowDirection = 'TopDown'
$panel.AutoSize = $true
$panel.WrapContents = $false
$panel.Padding = 12
$form.Controls.Add($panel)

function Add-Control($control) { $control.Width = 280; $panel.Controls.Add($control) }

$check = New-Object Windows.Forms.CheckBox
$check.Text = 'Прицел включён'
$check.Checked = $true
$check.Add_CheckedChanged({ $overlay.Visible = $this.Checked })
Add-Control $check

$combo = New-Object Windows.Forms.ComboBox
$combo.DropDownStyle = 'DropDownList'
[void]$combo.Items.AddRange(@('Крестик +', 'Точка', 'Квадрат', 'Круг', 'Custom: конструктор', 'Custom: рисунок'))
$combo.SelectedIndex = [int]$S.Shape
$combo.Add_SelectedIndexChanged({ $S.Shape = $this.SelectedIndex; Apply })
Dark $combo
Add-Control $combo

$sliders = @(
    @('Thickness', 'Толщина', 1, 12), @('Length', 'Длина линий', 0, 40), @('Gap', 'Зазор крестика', 0, 40),
    @('Size', 'Размер квадрата и круга', 2, 60), @('CircleGap', 'Зазор круга', 0, 70),
    @('Dot', 'Точка (custom)', 0, 15), @('Ring', 'Кольцо (custom)', 0, 60), @('Opacity', 'Непрозрачность', 10, 100))
foreach ($item in $sliders) {
    $label = New-Object Windows.Forms.Label
    $label.Text = '{0}: {1}' -f $item[1], $S[$item[0]]
    Add-Control $label
    $bar = New-Object Windows.Forms.TrackBar
    $bar.Minimum = $item[2]; $bar.Maximum = $item[3]
    $bar.Value = [Math]::Min([Math]::Max([int]$S[$item[0]], $item[2]), $item[3])
    $bar.TickStyle = 'None'
    $bar.Tag = @($item[0], $item[1], $label)
    $bar.Add_ValueChanged({
        $S[$this.Tag[0]] = $this.Value
        $this.Tag[2].Text = '{0}: {1}' -f $this.Tag[1], $this.Value
        Apply
    })
    Add-Control $bar
}

function Add-Button($text, $action) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $text
    $button.FlatStyle = 'Flat'
    $button.Height = 32
    $button.Add_Click($action)
    Add-Control $button
}

Add-Button 'Цвет прицела' {
    $dialog = New-Object Windows.Forms.ColorDialog
    $dialog.FullOpen = $true
    if ($dialog.ShowDialog() -eq 'OK') { $S.Color = $dialog.Color.ToArgb(); Apply }
}

Add-Button 'Нарисовать свой прицел' {
    $window = New-Object Windows.Forms.Form
    $window.Text = 'Левая кнопка рисует, правая стирает'
    $window.ClientSize = New-Object Drawing.Size 372, 372
    $window.TopMost = $true
    $board = New-Object Board
    $board.Dock = 'Fill'
    $board.BackColor = 'Black'
    $paintCell = {
        $s = $this.ClientSize.Width / 31
        $x = [Math]::Floor($_.X / $s); $y = [Math]::Floor($_.Y / $s)
        if ($_.Button -eq 'None' -or $x -lt 0 -or $x -gt 30 -or $y -lt 0 -or $y -gt 30) { return }
        $chars = $S.Drawing.ToCharArray()
        $chars[$y * 31 + $x] = $(if ($_.Button -eq 'Left') { [char]'1' } else { [char]'0' })
        $S.Drawing = -join $chars
        $this.Invalidate(); Apply
    }
    $board.Add_MouseDown($paintCell)
    $board.Add_MouseMove($paintCell)
    $board.Add_Paint({
        $s = $this.ClientSize.Width / 31
        $_.Graphics.FillRectangle([Drawing.Brushes]::DimGray, [single](15 * $s), [single](15 * $s), [single]$s, [single]$s)
        for ($i = 0; $i -lt 961; $i++) {
            if ($S.Drawing[$i] -eq '1') {
                $_.Graphics.FillRectangle([Drawing.Brushes]::White, [single](($i % 31) * $s), [single]([Math]::Floor($i / 31) * $s), [single]$s, [single]$s)
            }
        }
    })
    $window.Controls.Add($board)
    $combo.SelectedIndex = 5
    [void]$window.ShowDialog()
}

$owner = New-Object Windows.Forms.LinkLabel
$owner.Text = 'owner: @seraphimextra'
$owner.LinkColor = 'White'
$owner.Add_Click({ Start-Process 'https://t.me/seraphimextra' })
Add-Control $owner

$overlay.Show()
Apply
[void]$form.ShowDialog()
$S | ConvertTo-Json | Set-Content $file
$overlay.Close()
