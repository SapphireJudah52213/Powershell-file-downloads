
# MinecraftAdvancements.ps1
# Windows PowerShell 5.1

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @'
using System;
using System.Runtime.InteropServices;

public class WindowDetector
{
    [DllImport("user32.dll")]
    public static extern bool EnumWindows(
        EnumWindowsProc callback, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(
        IntPtr hWnd, out uint processId);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindow(IntPtr hWnd);

    public delegate bool EnumWindowsProc(
        IntPtr hWnd, IntPtr lParam);

    public static bool HasVisibleWindow(int targetPid)
    {
        bool found = false;

        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
        {
            uint pid;
            GetWindowThreadProcessId(hWnd, out pid);

            if (pid == (uint)targetPid &&
                IsWindow(hWnd) &&
                IsWindowVisible(hWnd))
            {
                found = true;
                return false;
            }

            return true;

        }, IntPtr.Zero);

        return found;
    }
}
'@


[System.Windows.Forms.Application]::EnableVisualStyles()

# Configuration
$DisplayDuration = 3500
$PopupWidth = 360
$PopupHeight = 88

# Colors
$BackgroundColor = [System.Drawing.Color]::FromArgb(35, 35, 35)
$GoldColor = [System.Drawing.Color]::FromArgb(255, 210, 80)
$TextColor = [System.Drawing.Color]::White


# Minecraft advancement appearance

$PopupWidth = 360
$PopupHeight = 82
$DisplayDuration = 3500

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.Size = New-Object System.Drawing.Size(
    $PopupWidth, $PopupHeight
)
$form.StartPosition = 'Manual'
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(
    35, 24, 17
)
$form.Opacity = 0

$screen = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea

$targetX = $screen.Right - $PopupWidth - 20
$targetY = $screen.Top + 20

$form.Location = New-Object System.Drawing.Point(
    ($targetX + 40), $targetY
)

# Pixel-style outer border
$border = New-Object System.Windows.Forms.Panel
$border.Dock = 'Fill'
$border.BackColor = [System.Drawing.Color]::FromArgb(
    65, 48, 34
)
$form.Controls.Add($border)

# Inner background
$inner = New-Object System.Windows.Forms.Panel
$inner.Location = New-Object System.Drawing.Point(3, 3)
$inner.Size = New-Object System.Drawing.Size(
    ($PopupWidth - 6), ($PopupHeight - 6)
)
$inner.BackColor = [System.Drawing.Color]::FromArgb(
    43, 31, 23
)
$border.Controls.Add($inner)

# Application icon
$picture = New-Object System.Windows.Forms.PictureBox
$picture.Location = New-Object System.Drawing.Point(13, 15)
$picture.Size = New-Object System.Drawing.Size(48, 48)
$picture.SizeMode = 'Zoom'
$picture.BackColor = $inner.BackColor
$inner.Controls.Add($picture)

# Heading
$heading = New-Object System.Windows.Forms.Label
$heading.Location = New-Object System.Drawing.Point(72, 12)
$heading.Size = New-Object System.Drawing.Size(270, 22)
$heading.Text = 'ADVANCEMENT MADE!'
$heading.ForeColor = [System.Drawing.Color]::FromArgb(
    255, 215, 85
)
$heading.Font = New-Object System.Drawing.Font(
    'Minecraft Default', 13,
    [System.Drawing.FontStyle]::Bold
)
$heading.BackColor = $inner.BackColor
$inner.Controls.Add($heading)

# Achievement name
$message = New-Object System.Windows.Forms.Label
$message.Location = New-Object System.Drawing.Point(72, 37)
$message.Size = New-Object System.Drawing.Size(270, 30)
$message.ForeColor = [System.Drawing.Color]::White
$message.Font = New-Object System.Drawing.Font(
    'Minecraft Default', 12,
    [System.Drawing.FontStyle]::Regular
)
$message.BackColor = $inner.BackColor
$message.AutoEllipsis = $true
$inner.Controls.Add($message)

# Animation timer
$animationTimer = New-Object System.Windows.Forms.Timer
$animationTimer.Interval = 15

$script:animationMode = 'Show'
$script:animationStep = 0

$animationTimer.Add_Tick({

    if ($script:animationMode -eq 'Show') {

        $script:animationStep += 1

        $form.Opacity = [Math]::Min(
            0.97, $script:animationStep * 0.12
        )

        $form.Left = [Math]::Max(
            $targetX,
            $targetX + 40 - ($script:animationStep * 5)
        )

        if ($script:animationStep -ge 8) {
            $form.Opacity = 0.97
            $form.Left = $targetX
            $script:animationMode = 'Wait'
            $script:animationStep = 0
            $hideTimer.Start()
            $animationTimer.Stop()
        }
    }
    elseif ($script:animationMode -eq 'Hide') {

        $script:animationStep += 1
        $form.Opacity = [Math]::Max(
            0, 0.97 - ($script:animationStep * 0.12)
        )

        if ($script:animationStep -ge 9) {
            $form.Hide()
            $animationTimer.Stop()
        }
    }
})

# Display timer
$hideTimer = New-Object System.Windows.Forms.Timer
$hideTimer.Interval = $DisplayDuration

$hideTimer.Add_Tick({
    $hideTimer.Stop()
    $script:animationMode = 'Hide'
    $script:animationStep = 0
    $animationTimer.Start()
})


function Show-Advancement {
    param(
        [string]$Name,
        [string]$ExecutablePath
    )

    $message.Text = "Opened $Name"

    try {
        $icon = [System.Drawing.Icon]::ExtractAssociatedIcon(
            $ExecutablePath
        )

        if ($icon) {
            if ($picture.Image) {
                $picture.Image.Dispose()
            }

            $picture.Image = $icon.ToBitmap()
            $icon.Dispose()
        }
    }
    catch {}

    $hideTimer.Stop()
    $animationTimer.Stop()

    $form.Opacity = 0
    $form.Left = $targetX + 40
    $form.Show()

    $script:animationMode = 'Show'
    $script:animationStep = 0

    $animationTimer.Start()
}



# Register process-start monitoring
$source = 'MinecraftAdvancementMonitor'

try {
    Register-WmiEvent `
        -Class Win32_ProcessStartTrace `
        -SourceIdentifier $source `
        -ErrorAction Stop | Out-Null

    # Verify registration
    $subscription = Get-EventSubscriber `
        -SourceIdentifier $source `
        -ErrorAction Stop

    Write-Host 'Minecraft Advancement Monitor running.'
    Write-Host 'Press Ctrl+C to stop.'
}
catch {
    Write-Host "Failed to register process monitoring: $_" -ForegroundColor Red
    throw
}


try {
    while ($true) {

        $events = @(
            Get-Event -ErrorAction SilentlyContinue |
            Where-Object {
                $_.SourceIdentifier -eq $source
            }
        )

        foreach ($event in $events) {

            $newProcess = $event.SourceEventArgs.NewEvent

            $processName = $newProcess.ProcessName
            $processId = [int]$newProcess.ProcessID

            Remove-Event -EventIdentifier $event.EventIdentifier

            try {
                $processInfo = Get-CimInstance Win32_Process `
                    -Filter "ProcessId = $processId" `
                    -ErrorAction Stop

                $path = $processInfo.ExecutablePath

                if ([string]::IsNullOrWhiteSpace($path)) {
                    continue
                }

                $file = Get-Item -LiteralPath $path -ErrorAction Stop

                $appName = $file.VersionInfo.FileDescription

                if ([string]::IsNullOrWhiteSpace($appName)) {
                    $appName = [System.IO.Path]::GetFileNameWithoutExtension(
                        $processName
                    )
                }

                # Wait for the application to create a visible window.
                $windowFound = $false

                for ($i = 0; $i -lt 100; $i++) {

                    $processStillRunning = Get-Process `
                        -Id $processId `
                        -ErrorAction SilentlyContinue

                    if (-not $processStillRunning) {
                        break
                    }

                    if ([WindowDetector]::HasVisibleWindow($processId)) {
                        $windowFound = $true
                        break
                    }

                    Start-Sleep -Milliseconds 100
                }

                if (-not $windowFound) {
                    continue
                }

                Show-Advancement `
                    -Name $appName `
                    -ExecutablePath $path

            }
            catch {
                Write-Verbose "Process skipped: $_"
            }
        }

        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 100
    }
}
finally {
    Unregister-Event -SourceIdentifier $source `
        -ErrorAction SilentlyContinue

    Get-Event -ErrorAction SilentlyContinue |
        Where-Object {
            $_.SourceIdentifier -eq $source
        } |
        Remove-Event -ErrorAction SilentlyContinue

    $hideTimer.Stop()
    $hideTimer.Dispose()
    $form.Dispose()
}
