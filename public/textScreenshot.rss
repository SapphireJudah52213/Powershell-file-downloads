
Add-Type -AssemblyName System.Runtime.WindowsRuntime
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName PresentationCore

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

$AcrylicAlpha = 20
$AcrylicRed = 155
$AcrylicGreen = 155
$AcrylicBlue = 155

$ErrorActionPreference = "Stop"

# Initialize Windows Runtime types
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Foundation.IAsyncOperation`1, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.RandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$null = [WindowsRuntimeSystemExtensions]

function Wait-WinRT {
    param(
        $Operation,
        [Type]$ResultType
    )

    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() |
        Where-Object {
            $_.Name -eq "AsTask" -and
            $_.IsGenericMethod -and
            $_.GetParameters().Count -eq 1
        } |
        Select-Object -First 1

    $task = $method.MakeGenericMethod($ResultType).Invoke(
        $null,
        @($Operation)
    )

    $task.GetAwaiter().GetResult()
}

$tempFile = Join-Path $env:TEMP "ScreenOCR_$([guid]::NewGuid().ToString('N')).png"

try {
    # Capture the primary screen
    $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds

    $bitmap = New-Object System.Drawing.Bitmap(
        $screen.Width,
        $screen.Height
    )

    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)

    $graphics.CopyFromScreen(
        $screen.X,
        $screen.Y,
        0,
        0,
        $bitmap.Size
    )

    $bitmap.Save(
        $tempFile,
        [System.Drawing.Imaging.ImageFormat]::Png
    )

    $graphics.Dispose()
    $bitmap.Dispose()

    # Load screenshot through Windows Runtime
    $file = Wait-WinRT `
        -Operation ([Windows.Storage.StorageFile]::GetFileFromPathAsync($tempFile)) `
        -ResultType ([Windows.Storage.StorageFile])

    $stream = Wait-WinRT `
        -Operation ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) `
        -ResultType ([Windows.Storage.Streams.IRandomAccessStream])

    $decoder = Wait-WinRT `
        -Operation ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) `
        -ResultType ([Windows.Graphics.Imaging.BitmapDecoder])

    $softwareBitmap = Wait-WinRT `
        -Operation ($decoder.GetSoftwareBitmapAsync()) `
        -ResultType ([Windows.Graphics.Imaging.SoftwareBitmap])

    # Initialize OCR
    $ocrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()

    if ($null -eq $ocrEngine) {
        throw "No supported OCR language is installed."
    }

    # Recognize text
    $result = Wait-WinRT `
        -Operation ($ocrEngine.RecognizeAsync($softwareBitmap)) `
        -ResultType ([Windows.Media.Ocr.OcrResult])

    $text = $result.Text

function Show-AcrylicFlash {
    param(
        [int]$Duration,
        [bool]$FadeOut = $false
    )

    $flash = New-Object System.Windows.Forms.Form
    $flash.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $flash.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $flash.Location = New-Object System.Drawing.Point(0, 0)
    $flash.ClientSize = New-Object System.Drawing.Size(2000, 1900)
    $flash.TopMost = $true
    $flash.ShowInTaskbar = $false
    $flash.BackColor = [System.Drawing.Color]::Black

    $state = @{
        elapsed = 0
        alpha = 255
    }

    $timer = New-Object System.Windows.Forms.Timer

    if ($FadeOut) {
        $timer.Interval = 1
    }
    else {
        $timer.Interval = $Duration
    }

    $flash.Add_Shown({
        [void][BatteryAcrylic]::Apply(
            $flash.Handle,
            [byte]$AcrylicAlpha,
            [byte]$AcrylicRed,
            [byte]$AcrylicGreen,
            [byte]$AcrylicBlue
        )

        $timer.Start()
    })

    $timer.Add_Tick({
        if (-not $FadeOut) {
            $timer.Stop()
            $flash.Close()
            return
        }

        $state.elapsed += 10
        $state.alpha = [Math]::Max(
            0,
            255 - [int](255 * ($state.elapsed / 100.0))
        )

        [void][BatteryAcrylic]::Apply(
            $flash.Handle,
            [byte]$state.alpha,
            [byte]$AcrylicRed,
            [byte]$AcrylicGreen,
            [byte]$AcrylicBlue
        )

        if ($state.elapsed -ge 100) {
            $timer.Stop()
            $flash.Close()
        }
    })

    [void]$flash.ShowDialog()

    $timer.Stop()
    $timer.Dispose()
    $flash.Dispose()
}
	
Show-AcrylicFlash -Duration 1100
Start-Sleep -Milliseconds 300
Show-AcrylicFlash -Duration 100 -FadeOut $true

    if ([string]::IsNullOrWhiteSpace($text)) {
        Write-Host "No text detected."
    }
    else {
        # Copy recognized text
        [System.Windows.Clipboard]::SetText($text)

        Write-Host "Text copied to clipboard."
        Write-Host ""
        Write-Host $text
        Write-Host ""
        Write-Host "Characters copied: $($text.Length)"
    }

    $softwareBitmap.Dispose()
    $stream.Dispose()
}
catch {
    Write-Host "OCR failed: $($_.Exception.Message)" -ForegroundColor Red
}
finally {
    if (Test-Path $tempFile) {
        Remove-Item $tempFile -Force
    }
}

