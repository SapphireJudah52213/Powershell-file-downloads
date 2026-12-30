
# Info Panel - PowerShell + Windows Acrylic
# The status and date/time use pixel-based inverted text overlays.
# Ctrl + Shift + B closes the monitor.
# Windows Forms + GDI+ layered overlay. No XML or XAML.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------------- ACRYLIC API ----------------

if (-not ("BatteryAcrylic" -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class BatteryAcrylic {
    [StructLayout(LayoutKind.Sequential)]
    public struct AccentPolicy {
        public int AccentState;
        public int AccentFlags;
        public int GradientColor;
        public int AnimationId;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct WindowCompositionAttributeData {
        public int Attribute;
        public IntPtr Data;
        public int SizeOfData;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern int SetWindowCompositionAttribute(
        IntPtr hwnd, ref WindowCompositionAttributeData data);

    public static bool Apply(
        IntPtr hwnd, byte alpha, byte red, byte green, byte blue) {
        AccentPolicy policy = new AccentPolicy();
        policy.AccentState = 4;
        policy.GradientColor =
            (alpha << 24) | (blue << 16) | (green << 8) | red;

        int size = Marshal.SizeOf(typeof(AccentPolicy));
        IntPtr memory = Marshal.AllocHGlobal(size);

        try {
            Marshal.StructureToPtr(policy, memory, false);

            WindowCompositionAttributeData data =
                new WindowCompositionAttributeData();
            data.Attribute = 19;
            data.Data = memory;
            data.SizeOfData = size;

            return SetWindowCompositionAttribute(hwnd, ref data) != 0;
        }
        finally {
            Marshal.FreeHGlobal(memory);
        }
    }
}
'@
}

# ---------------- GLOBAL HOTKEY API ----------------

if (-not ("GlobalHotKey" -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class GlobalHotKey {
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(
        IntPtr hWnd, int id, uint modifiers, uint virtualKey);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}
'@
}

# ---------------- INVERTED TEXT OVERLAY ----------------

if (-not ("InvertedStatusOverlay" -as [type])) {
    $references = @(
        [System.Windows.Forms.Form].Assembly.Location
        [System.Drawing.Color].Assembly.Location
        [System.ComponentModel.Component].Assembly.Location
    )

    Add-Type -ReferencedAssemblies ($references | Select-Object -Unique) -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class InvertedStatusOverlay : Form
{
    private const int WS_EX_LAYERED = 0x00080000;
    private const int WS_EX_TRANSPARENT = 0x00000020;
    private const int WS_EX_TOOLWINDOW = 0x00000080;
    private const int WS_EX_NOACTIVATE = 0x08000000;

    private const int ULW_ALPHA = 2;
    private const int AC_SRC_OVER = 0;
    private const int AC_SRC_ALPHA = 1;
    private const int WDA_EXCLUDEFROMCAPTURE = 0x11;
    private static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT {
        public int X, Y;
        public POINT(int x, int y) { X = x; Y = y; }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SIZE {
        public int CX, CY;
        public SIZE(int x, int y) { CX = x; CY = y; }
    }

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct BLENDFUNCTION {
        public byte BlendOp;
        public byte BlendFlags;
        public byte SourceConstantAlpha;
        public byte AlphaFormat;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct BITMAPINFOHEADER {
        public uint biSize;
        public int biWidth;
        public int biHeight;
        public ushort biPlanes;
        public ushort biBitCount;
        public uint biCompression;
        public uint biSizeImage;
        public int biXPelsPerMeter;
        public int biYPelsPerMeter;
        public uint biClrUsed;
        public uint biClrImportant;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct BITMAPINFO {
        public BITMAPINFOHEADER bmiHeader;
        public uint bmiColors;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UpdateLayeredWindow(
        IntPtr hwnd, IntPtr hdcDst, ref POINT dst, ref SIZE size,
        IntPtr hdcSrc, ref POINT src, int colorKey,
        ref BLENDFUNCTION blend, int flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowDisplayAffinity(
        IntPtr hwnd, uint affinity);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(
        IntPtr hwnd, IntPtr insertAfter,
        int x, int y, int cx, int cy, uint flags);

    [DllImport("user32.dll")]
    private static extern IntPtr GetDC(IntPtr hwnd);

    [DllImport("user32.dll")]
    private static extern int ReleaseDC(IntPtr hwnd, IntPtr dc);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern IntPtr CreateCompatibleDC(IntPtr hdc);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteDC(IntPtr hdc);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern IntPtr CreateDIBSection(
        IntPtr hdc, ref BITMAPINFO info, uint usage,
        out IntPtr bits, IntPtr section, uint offset);

    [DllImport("gdi32.dll")]
    private static extern IntPtr SelectObject(IntPtr hdc, IntPtr obj);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteObject(IntPtr obj);

    public InvertedStatusOverlay()
    {
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        Size = new Size(110, 22);
        BackColor = Color.Black;
    }

    protected override bool ShowWithoutActivation {
        get { return true; }
    }

    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= WS_EX_LAYERED | WS_EX_TRANSPARENT |
                          WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;
            return cp;
        }
    }

    protected override void OnPaintBackground(PaintEventArgs e) { }
    protected override void OnPaint(PaintEventArgs e) { }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        SetWindowDisplayAffinity(Handle, WDA_EXCLUDEFROMCAPTURE);
    }

    public void RenderInvertedText(
        string text, Font font, Point screenPosition, Size size)
    {
        if (IsDisposed || !IsHandleCreated ||
            size.Width <= 0 || size.Height <= 0 ||
            font == null)
            return;

        Bitmap background = null;
        Bitmap mask = null;
        Graphics mg = null;
        IntPtr screenDC = IntPtr.Zero;
        IntPtr memDC = IntPtr.Zero;
        IntPtr dib = IntPtr.Zero;
        IntPtr oldBitmap = IntPtr.Zero;

        try {
            SetWindowPos(Handle, HWND_TOPMOST,
                screenPosition.X, screenPosition.Y,
                size.Width, size.Height, 0x0010 | 0x0040);

            background = new Bitmap(
                size.Width, size.Height, PixelFormat.Format24bppRgb);

            using (Graphics g = Graphics.FromImage(background)) {
                g.CopyFromScreen(screenPosition, Point.Empty, size);
            }

            mask = new Bitmap(
                size.Width, size.Height, PixelFormat.Format32bppArgb);

            mg = Graphics.FromImage(mask);
            mg.Clear(Color.Transparent);
            mg.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;

            using (StringFormat sf = new StringFormat()) {
                sf.Alignment = StringAlignment.Center;
                sf.LineAlignment = StringAlignment.Center;

                using (SolidBrush brush = new SolidBrush(Color.White)) {
                    mg.DrawString(text ?? "", font, brush,
                        new RectangleF(0, 0, size.Width, size.Height), sf);
                }
            }

            mg.Dispose();
            mg = null;

            int w = size.Width;
            int h = size.Height;
            byte[] pixels = new byte[w * h * 4];

            for (int y = 0; y < h; y++) {
                for (int x = 0; x < w; x++) {
                    int i = (y * w + x) * 4;
                    Color m = mask.GetPixel(x, y);

                    if (m.A == 0) continue;

                    Color b = background.GetPixel(x, y);
                    int a = m.A;

                    pixels[i]     = (byte)((255 - b.B) * a / 255);
                    pixels[i + 1] = (byte)((255 - b.G) * a / 255);
                    pixels[i + 2] = (byte)((255 - b.R) * a / 255);
                    pixels[i + 3] = (byte)a;
                }
            }

            screenDC = GetDC(IntPtr.Zero);
            memDC = CreateCompatibleDC(screenDC);

            BITMAPINFO bi = new BITMAPINFO();
            bi.bmiHeader.biSize =
                (uint)Marshal.SizeOf(typeof(BITMAPINFOHEADER));
            bi.bmiHeader.biWidth = w;
            bi.bmiHeader.biHeight = -h;
            bi.bmiHeader.biPlanes = 1;
            bi.bmiHeader.biBitCount = 32;
            bi.bmiHeader.biCompression = 0;
            bi.bmiHeader.biSizeImage = (uint)pixels.Length;

            IntPtr bits;
            dib = CreateDIBSection(screenDC, ref bi, 0, out bits,
                IntPtr.Zero, 0);

            if (dib == IntPtr.Zero || bits == IntPtr.Zero)
                throw new System.ComponentModel.Win32Exception(
                    Marshal.GetLastWin32Error());

            Marshal.Copy(pixels, 0, bits, pixels.Length);
            oldBitmap = SelectObject(memDC, dib);

            POINT dst = new POINT(screenPosition.X, screenPosition.Y);
            POINT src = new POINT(0, 0);
            SIZE sz = new SIZE(w, h);

            BLENDFUNCTION blend = new BLENDFUNCTION();
            blend.BlendOp = AC_SRC_OVER;
            blend.BlendFlags = 0;
            blend.SourceConstantAlpha = 255;
            blend.AlphaFormat = AC_SRC_ALPHA;

            if (!UpdateLayeredWindow(Handle, screenDC, ref dst, ref sz,
                memDC, ref src, 0, ref blend, ULW_ALPHA)) {
                throw new System.ComponentModel.Win32Exception(
                    Marshal.GetLastWin32Error());
            }
        }
        finally {
            if (mg != null) mg.Dispose();
            if (background != null) background.Dispose();
            if (mask != null) mask.Dispose();

            if (memDC != IntPtr.Zero && oldBitmap != IntPtr.Zero)
                SelectObject(memDC, oldBitmap);

            if (dib != IntPtr.Zero) DeleteObject(dib);
            if (memDC != IntPtr.Zero) DeleteDC(memDC);
            if (screenDC != IntPtr.Zero) ReleaseDC(IntPtr.Zero, screenDC);
        }
    }
}
'@
}

#------------------Hover--------------------

function Hover {
	if (-not $form.Location.X -eq ($width - [int]$WindowWidth)) {
		$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
		$width = [int]$screen.Width
		$finalWidth = $width - [int]$WindowWidth
		$form.Location = New-Object System.Drawing.Point($finalWidth, 0)
	} else {
		$form.Location = New-Object System.Drawing.Point(0, 0)
	}
}

# ---------------- SETTINGS ----------------

$WindowWidth = 120
$WindowHeight = 130
$UpdateSeconds = 5

$AcrylicAlpha = 0
$AcrylicRed = 10
$AcrylicGreen = 10
$AcrylicBlue = 10

$AccentColor = [System.Drawing.Color]::FromArgb(255, 64, 224, 208)
$WarningColor = [System.Drawing.Color]::FromArgb(255, 255, 107, 107)
$TextColor = [System.Drawing.Color]::White
$MutedColor = [System.Drawing.Color]::FromArgb(255, 100, 100, 100)

# Ctrl + Shift + B
$HOTKEY_ID = 9001
$MOD_CONTROL = 0x0002
$MOD_SHIFT = 0x0004
$VK_B = 0x42

# ---------------- WINDOW ----------------

$form = New-Object System.Windows.Forms.Form
$form.Text = "Info Panel"
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$form.Location = New-Object System.Drawing.Point(0, 0)
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
$form.MinimumSize = New-Object System.Drawing.Size(1, 1)
$form.MaximumSize = New-Object System.Drawing.Size(0, 0)
$form.ClientSize = New-Object System.Drawing.Size(
    [int]$WindowWidth, [int]$WindowHeight
)
$form.Icon = [System.Drawing.Icon]::new("C:\Users\judah\infoIcon.ico")
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.BackColor = [System.Drawing.Color]::Black
$form.KeyPreview = $true

$form.Add_MouseEnter({Hover})


# ---------------- SYSTEM TRAY ICON + OPTIONS POPUP ----------------

$trayIcon = New-Object System.Windows.Forms.NotifyIcon
$trayIcon.Icon = [System.Drawing.Icon]::new("C:\Users\judah\infoIcon.ico")
$trayIcon.Text = "Info Panel"
$trayIcon.Visible = $true

# Keep the popup separate from the monitor: hiding the popup never exits the app.
$script:trayPopup = New-Object System.Windows.Forms.Form
$script:trayPopup.Text = "Info Panel options"
$script:trayPopup.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$script:trayPopup.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$script:trayPopup.ClientSize = New-Object System.Drawing.Size(250, 160)
$script:trayPopup.BackColor = [System.Drawing.Color]::FromArgb(255, 30, 30, 30)
$script:trayPopup.ForeColor = [System.Drawing.Color]::White
$script:trayPopup.TopMost = $true
$script:trayPopup.ShowInTaskbar = $false
$script:trayPopup.KeyPreview = $true

# Add rounded corners to the popup.
$popupPath = New-Object System.Drawing.Drawing2D.GraphicsPath
$popupRadius = 22
$popupRect = New-Object System.Drawing.Rectangle(0, 0, $script:trayPopup.Width, $script:trayPopup.Height)
$popupDiameter = $popupRadius * 2
$popupPath.AddArc($popupRect.X, $popupRect.Y, $popupDiameter, $popupDiameter, 180, 90)
$popupPath.AddArc($popupRect.Right - $popupDiameter, $popupRect.Y, $popupDiameter, $popupDiameter, 270, 90)
$popupPath.AddArc($popupRect.Right - $popupDiameter, $popupRect.Bottom - $popupDiameter, $popupDiameter, $popupDiameter, 0, 90)
$popupPath.AddArc($popupRect.X, $popupRect.Bottom - $popupDiameter, $popupDiameter, $popupDiameter, 90, 90)
$popupPath.CloseFigure()
$script:trayPopup.Region = New-Object System.Drawing.Region($popupPath)
$popupPath.Dispose()

$popupHeader = New-Object System.Windows.Forms.Label
$popupHeader.Text = "INFO PANEL"
$popupHeader.Location = New-Object System.Drawing.Point(16, 13)
$popupHeader.Size = New-Object System.Drawing.Size(218, 22)
$popupHeader.Font = New-Object System.Drawing.Font("Segoe UI Semibold", 9)
$popupHeader.ForeColor = [System.Drawing.Color]::FromArgb(255, 200, 200, 200)
$popupHeader.BackColor = [System.Drawing.Color]::Transparent
$script:trayPopup.Controls.Add($popupHeader)

$popupSubtitle = New-Object System.Windows.Forms.Label
$popupSubtitle.Text = "Timely information always visible"
$popupSubtitle.Location = New-Object System.Drawing.Point(16, 35)
$popupSubtitle.Size = New-Object System.Drawing.Size(218, 20)
$popupSubtitle.Font = New-Object System.Drawing.Font("Segoe UI", 8)
$popupSubtitle.ForeColor = [System.Drawing.Color]::FromArgb(255, 200, 200, 200)
$popupSubtitle.BackColor = [System.Drawing.Color]::Transparent
$script:trayPopup.Controls.Add($popupSubtitle)


function New-PopupButton {
    param(
        [string]$Text,
        [int]$Y,
        [System.Drawing.Color]$Accent = [System.Drawing.Color]::FromArgb(255, 30, 30, 30)
    )

    # Button settings
    $buttonWidth = 226
    $buttonHeight = 36
    $buttonRadius = 12

    # Create the button
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.Location = New-Object System.Drawing.Point(12, $Y)
    $button.Size = New-Object System.Drawing.Size(
        $buttonWidth, $buttonHeight
    )

    # Appearance
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $button.FlatAppearance.BorderSize = 0
    $button.FlatAppearance.MouseOverBackColor =
        [System.Drawing.Color]::FromArgb(255, 50, 50, 50)

    $button.BackColor = $Accent
    $button.ForeColor = [System.Drawing.Color]::White
    $button.Font = New-Object System.Drawing.Font(
        "Segoe UI", 9
    )

    $button.TextAlign =
        [System.Drawing.ContentAlignment]::MiddleLeft

    $button.Padding = New-Object System.Windows.Forms.Padding(
        8, 0, 0, 0
    )

    # Create a rounded rectangle for the button
    $buttonPath = New-Object System.Drawing.Drawing2D.GraphicsPath

    $buttonRect = New-Object System.Drawing.Rectangle(
        0, 0, $buttonWidth, $buttonHeight
    )

    $diameter = $buttonRadius * 2

    $buttonPath.AddArc(
        $buttonRect.X, $buttonRect.Y,
        $diameter, $diameter, 180, 90
    )

    $buttonPath.AddArc(
        $buttonRect.Right - $diameter, $buttonRect.Y,
        $diameter, $diameter, 270, 90
    )

    $buttonPath.AddArc(
        $buttonRect.Right - $diameter,
        $buttonRect.Bottom - $diameter,
        $diameter, $diameter, 0, 90
    )

    $buttonPath.AddArc(
        $buttonRect.X,
        $buttonRect.Bottom - $diameter,
        $diameter, $diameter, 90, 90
    )

    $buttonPath.CloseFigure()

    # Apply the rounded shape
    $button.Region = New-Object System.Drawing.Region($buttonPath)

    # Dispose of the temporary path after creating the region
    $buttonPath.Dispose()

    # Return the actual button
    return $button
}

$refreshButton = New-PopupButton "Refresh battery information" 65
$script:trayPopup.Controls.Add($refreshButton)

$exitButton = New-PopupButton "Exit Info Panel" 110 ([System.Drawing.Color]::FromArgb(255, 60, 10, 10))
$script:trayPopup.Controls.Add($exitButton)

function Get-ActivePowerScheme {
    try {
        $result = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
        if ($result -match '(?i)([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})') {
            return $Matches[1].ToLowerInvariant()
        }
    }
    catch { }
    return $null
}

function Show-TrayPopup {
    if ($script:trayPopup.IsDisposed) { return }

    $cursor = [System.Windows.Forms.Cursor]::Position
    $screen = [System.Windows.Forms.Screen]::FromPoint($cursor)
    $area = $screen.WorkingArea
    $x = $cursor.X - 8
    $y = $cursor.Y - 140

    if ($x + $script:trayPopup.Width -gt $area.Right) {
        $x = $cursor.X - $script:trayPopup.Width - 8
    }
    if ($y + $script:trayPopup.Height -gt $area.Bottom) {
        $y = $cursor.Y - $script:trayPopup.Height - 8
    }
    $x = [Math]::Max($area.Left, [Math]::Min($x, $area.Right - $script:trayPopup.Width))
    $y = [Math]::Max($area.Top, [Math]::Min($y, $area.Bottom - $script:trayPopup.Height))

    $script:trayPopup.Location = New-Object System.Drawing.Point($x, $y)
    if (-not $script:trayPopup.Visible) {
        $script:trayPopup.Show()
    }
    $script:trayPopup.Activate()
}

$refreshButton.Add_Click({
    & $updateBattery
    if ($form.Visible) { Refresh-InvertedStatus }
    $script:trayPopup.Hide()
})

$exitButton.Add_Click({ $form.Close() })

# A click elsewhere deactivates and hides the popup; it does not exit the app.
$script:trayPopup.Add_Deactivate({
    if (-not $script:trayPopup.IsDisposed) { $script:trayPopup.Hide() }
})
$script:trayPopup.Add_KeyDown({
    if ($_.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
        $script:trayPopup.Hide()
    }
})

# Conventional right-click menu.
$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$openMenuItem = New-Object System.Windows.Forms.ToolStripMenuItem("Open options")
$exitItem = New-Object System.Windows.Forms.ToolStripMenuItem("Exit")
[void]$trayMenu.Items.Add($openMenuItem)
[void]$trayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$trayMenu.Items.Add($exitItem)
$trayIcon.ContextMenuStrip = $trayMenu

$openMenuItem.Add_Click({ Show-TrayPopup })
$exitItem.Add_Click({ $form.Close() })

# Left-click opens the custom popup. Right-click is handled by ContextMenuStrip.
$trayIcon.Add_MouseUp({
    if ($_.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        Show-TrayPopup
    }
})

# ---------------- LABEL CREATION ----------------

function New-BatteryLabel {
    param(
        [string]$Text,
        [int]$X,
        [int]$Y,
        [int]$Width,
        [int]$Height,
        [float]$FontSize,
        [System.Drawing.FontStyle]$FontStyle,
        [System.Drawing.Color]$Color
    )

    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Location = New-Object System.Drawing.Point($X, $Y)
    $label.Size = New-Object System.Drawing.Size($Width, $Height)
    $label.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $label.Font = New-Object System.Drawing.Font(
        "Arial", $FontSize, $FontStyle
    )
    $label.ForeColor = $Color
    $label.BackColor = [System.Drawing.Color]::Transparent
    $label.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $label.AutoEllipsis = $true

    return $label
}

$labelWidth = [Math]::Max(1, $WindowWidth - 10)

$batteryText = New-BatteryLabel `
    "ALL FINE" 5 5 $labelWidth 17 9 `
    ([System.Drawing.FontStyle]::Bold) $AccentColor

$percentageLabel = New-BatteryLabel `
    "--%" 5 22 $labelWidth 34 23 `
    ([System.Drawing.FontStyle]::Bold) $TextColor

$statusLabel = New-BatteryLabel `
    "Checking..." 5 56 $labelWidth 22 12 `
    ([System.Drawing.FontStyle]::Bold) $MutedColor

$dateLabel = New-BatteryLabel `
    "" 5 80 $labelWidth 22 12 `
    ([System.Drawing.FontStyle]::Bold) $MutedColor

$timeLabel = New-BatteryLabel `
    "" 5 105 $labelWidth 22 12 `
    ([System.Drawing.FontStyle]::Bold) $MutedColor

# The overlays draw the text instead of the ordinary labels.
$statusLabel.Visible = $false
$dateLabel.Visible = $false
$timeLabel.Visible = $false

$form.Controls.AddRange(@(
    $batteryText,
    $percentageLabel,
    $statusLabel,
    $dateLabel,
    $timeLabel
))

# ---------------- OVERLAYS ----------------

$statusOverlay = New-Object InvertedStatusOverlay
$statusOverlay.Size = $statusLabel.Size

$dateOverlay = New-Object InvertedStatusOverlay
$dateOverlay.Size = $dateLabel.Size

$timeOverlay = New-Object InvertedStatusOverlay
$timeOverlay.Size = $timeLabel.Size

# Keep a real Font object for the date overlay.
$dateFont = New-Object System.Drawing.Font(
    "Arial", 12, [System.Drawing.FontStyle]::Bold
)

$timeFont = New-Object System.Drawing.Font(
    "Arial", 15, [System.Drawing.FontStyle]::Bold
)

function Refresh-InvertedStatus {
    if (
        $null -eq $statusOverlay -or
        $statusOverlay.IsDisposed -or
        $null -eq $dateOverlay -or
        $dateOverlay.IsDisposed -or
        -not $form.IsHandleCreated
    ) {
        return
    }

    # Update the date/time text before rendering it.
    $dateLabel.Text = (Get-Date).ToString("M/d/yy")
    $timeLabel.Text = (Get-Date).ToString("h:mm")

    $statusPosition = $form.PointToScreen($statusLabel.Location)
    $datePosition = $form.PointToScreen($dateLabel.Location)
    $timePosition = $form.PointToScreen($timeLabel.Location)

    $statusOverlay.RenderInvertedText(
        $statusLabel.Text,
        $statusLabel.Font,
        $statusPosition,
        $statusLabel.Size
    )

    # Pass a System.Drawing.Font, not the string "Arial".
    $dateOverlay.RenderInvertedText(
        $dateLabel.Text,
        $dateFont,
        $datePosition,
        $dateLabel.Size
    )

     $timeOverlay.RenderInvertedText(
        $timeLabel.Text,
        $timeFont,
        $timePosition,
        $timeLabel.Size
    )
}

$pinged = "no"

# ---------------- BATTERY UPDATE LOGIC ----------------

$updateBattery = {
    try {
        $battery = Get-CimInstance -ClassName Win32_Battery `
            -ErrorAction Stop |
            Select-Object -First 1

        if ($null -eq $battery) {
            $percentageLabel.Text = "N/A"
            $batteryText.Text = "NO BATTERY"
            $batteryText.ForeColor = $WarningColor
            $statusLabel.Text = "No battery detected"
            return
        }

        $level = [Math]::Max(
            0,
            [Math]::Min(100, [int]$battery.EstimatedChargeRemaining)
        )

        $percentageLabel.Text = "$level%"

        if ($level -le 20 -and [int]$battery.BatteryStatus -eq 1) {
            $percentageLabel.ForeColor =
                [System.Drawing.Color]::FromArgb(255, 255, 50, 50)
	    if ($pinged -eq "no") {
		#New-BurntToastNotification -Text "INFO", "Plug you computer in to optimize battery health" -app "infoIcon.ico"
		$pinged = "yes"
	    }
	    $pinged = "yes"
        }
        elseif ($level -lt 50 -and [int]$battery.BatteryStatus -eq 1) {
            $percentageLabel.ForeColor =
                [System.Drawing.Color]::FromArgb(255, 240, 170, 50)
	    if ($pinged -eq "yes") {
		$pinged = "no"
	    }
        }
        else {
            $percentageLabel.ForeColor =
                [System.Drawing.Color]::FromArgb(255, 50, 255, 50)
	    if ($pinged -eq "no") {
		#New-BurntToastNotification -Text "INFO", "Unplug your computer to optimize battery health" -app "infoIcon.ico"
		$pinged = "yes"
	    }
        }

        $charging = $false

        switch ([int]$battery.BatteryStatus) {
            1  { $statusLabel.Text = "On battery";      $charging = $false }
            2  { $statusLabel.Text = "Charging";        $charging = $true  }
            3  { $statusLabel.Text = "Fully charged";   $charging = $false }
            4  { $statusLabel.Text = "Low battery";     $charging = $false }
            5  { $statusLabel.Text = "Critical battery";$charging = $false }
            6  { $statusLabel.Text = "Charging";        $charging = $true  }
            7  { $statusLabel.Text = "Charging";        $charging = $true  }
            8  { $statusLabel.Text = "Charging";        $charging = $true  }
            9  { $statusLabel.Text = "Charging";        $charging = $true  }
            10 { $statusLabel.Text = "Part charged";    $charging = $true  }
            default { $statusLabel.Text = "Battery status" }
        }

        if (
            [int]$battery.BatteryStatus -eq 4 -or
            [int]$battery.BatteryStatus -eq 5
        ) {
            $form.BackColor = [System.Drawing.Color]::Transparent
        }
        else {
            $form.BackColor = [System.Drawing.Color]::Black
        }

        if ($level -le 20 -and -not $charging) {
            $batteryText.Text = "PLUG IN"
            $batteryText.ForeColor = $WarningColor
        }
        elseif (
            $level -ge 80 -and
            [int]$battery.BatteryStatus -in 2, 3, 6, 7, 8, 9, 10
        ) {
            $batteryText.Text = "UNPLUG"
            $batteryText.ForeColor = $AccentColor
        }
        else {
            $batteryText.Text = "ALL FINE"
            $batteryText.ForeColor = $AccentColor
        }

	$dateLabel.Text = (Get-Date).ToString("M/d/yy")
    	$timeLabel.Text = (Get-Date).ToString("h:mm")
    }
    catch {
        $batteryText.Text = "ERROR"
        $batteryText.ForeColor = $WarningColor
        $statusLabel.Text = "Battery unavailable"
        Write-Warning $_.Exception.Message
    }
}

# ---------------- TIMERS ----------------

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = $UpdateSeconds * 1000
$timer.Add_Tick({
    & $updateBattery
})

# Refresh inverted text frequently so it tracks the background.
$inversionTimer = New-Object System.Windows.Forms.Timer
$inversionTimer.Interval = 100
$inversionTimer.Add_Tick({
    if ($form.Visible) {
        Refresh-InvertedStatus
    }
})

# ---------------- GLOBAL HOTKEY HANDLER ----------------

if (-not ("BatteryHotKeyWindow" -as [type])) {
    Add-Type -ReferencedAssemblies @(
        [System.Windows.Forms.Form].Assembly.Location,
        [System.Drawing.Color].Assembly.Location
    ) -TypeDefinition @'
using System;
using System.Windows.Forms;

public class BatteryHotKeyWindow : NativeWindow {
    private const int WM_HOTKEY = 0x0312;
    private readonly Action callback;
    private readonly int hotkeyId;

    public BatteryHotKeyWindow(IntPtr handle, int id, Action action) {
        AssignHandle(handle);
        hotkeyId = id;
        callback = action;
    }

    protected override void WndProc(ref Message m) {
        if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == hotkeyId) {
            callback();
        }

        base.WndProc(ref m);
    }

    public void Release() {
        ReleaseHandle();
    }
}
'@
}

$script:hotkeyWindow = $null
$script:hotkeyRegistered = $false

# ---------------- WINDOW EVENTS ----------------

$form.Add_Shown({
    $applied = [BatteryAcrylic]::Apply(
        $form.Handle,
        [byte]$AcrylicAlpha,
        [byte]$AcrylicRed,
        [byte]$AcrylicGreen,
        [byte]$AcrylicBlue
    )

    if (-not $applied) {
        Write-Warning "Windows did not apply the acrylic effect."
    }

    $script:hotkeyRegistered = [GlobalHotKey]::RegisterHotKey(
        $form.Handle,
        $HOTKEY_ID,
        ($MOD_CONTROL -bor $MOD_SHIFT),
        $VK_B
    )

    if ($script:hotkeyRegistered) {
        $script:hotkeyWindow = [BatteryHotKeyWindow]::new(
            $form.Handle,
            $HOTKEY_ID,
            [Action]{
                $form.Close()
            }
        )
    }
    else {
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        Write-Warning "Could not register Ctrl+Shift+B. Windows error: $errorCode"

        $form.Close()
        return
    }

    # Both overlay windows must be shown to create their handles.
    $statusOverlay.Show()
    $dateOverlay.Show()
    $timeOverlay.Show()

    & $updateBattery
    Refresh-InvertedStatus

    $timer.Start()
    $inversionTimer.Start()
})

$form.Add_FormClosed({
    $timer.Stop()
    $timer.Dispose()

    $trayIcon.Visible = $false
    $trayIcon.Dispose()
    if ($null -ne $script:trayPopup -and -not $script:trayPopup.IsDisposed) {
        $script:trayPopup.Hide()
        $script:trayPopup.Dispose()
    }
    if ($null -ne $trayMenu) { $trayMenu.Dispose() }

    $inversionTimer.Stop()
    $inversionTimer.Dispose()

    if ($script:hotkeyRegistered) {
        [void][GlobalHotKey]::UnregisterHotKey(
            $form.Handle, $HOTKEY_ID
        )
        $script:hotkeyRegistered = $false
    }

    if ($null -ne $script:hotkeyWindow) {
        $script:hotkeyWindow.Release()
        $script:hotkeyWindow = $null
    }

    if ($null -ne $statusOverlay) {
        $statusOverlay.Close()
        $statusOverlay.Dispose()
    }

    if ($null -ne $dateOverlay) {
        $dateOverlay.Close()
        $dateOverlay.Dispose()
    }

    if ($null -ne $timeOverlay) {
        $timeOverlay.Close()
        $timeOverlay.Dispose()
    }

    if ($null -ne $dateFont) {
        $dateFont.Dispose()
    }
})

$form.Add_KeyDown({
    if (
        $_.Control -and
        $_.Shift -and
        $_.KeyCode -eq [System.Windows.Forms.Keys]::B
    ) {
        $form.Close()
    }
})

# ---------------- SHOW WINDOW ----------------

[void]$form.ShowDialog()
