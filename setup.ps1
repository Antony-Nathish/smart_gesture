
# ============================================
# SMART GESTURE - AUTOMATIC SETUP AND LAUNCHER
# Python 3.12 | PowerShell
# ============================================

param(
    [switch]$Worker,
    [string]$StatusFile
)

$ErrorActionPreference = "Continue"

if (!$Worker) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing

    $Project = (Resolve-Path $PSScriptRoot).Path
    $StatusFile = Join-Path $env:TEMP "SmartGesture-startup.status"
    $WorkerLog = Join-Path $Project "setup-launcher.log"
    $WorkerErrorLog = "$WorkerLog.error"
    $mutex = New-Object System.Threading.Mutex($false, "Local\SmartGestureDependencyInstall")
    try {
        $mutexAcquired = $mutex.WaitOne(0)
    } catch [System.Threading.AbandonedMutexException] {
        $mutexAcquired = $true
    }
    if (!$mutexAcquired) {
        $mutex.Dispose()
        return
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "SmartGesture"
    $form.ClientSize = New-Object System.Drawing.Size(560, 650)
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.BackColor = [System.Drawing.Color]::FromArgb(7, 11, 23)
    $form.ForeColor = [System.Drawing.Color]::FromArgb(244, 247, 255)
    $form.TopMost = $true
    $form.ShowInTaskbar = $true
    $background = New-Object System.Drawing.Bitmap(560, 650)
    $graphics = [System.Drawing.Graphics]::FromImage($background)
    $gradient = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Rectangle(0, 0, 560, 650)),
        [System.Drawing.Color]::FromArgb(7, 11, 23),
        [System.Drawing.Color]::FromArgb(11, 17, 39),
        35
    )
    $graphics.FillRectangle($gradient, 0, 0, 560, 650)
    $cyanGlow = New-Object System.Drawing.SolidBrush(
        [System.Drawing.Color]::FromArgb(24, 35, 174, 202)
    )
    $purpleGlow = New-Object System.Drawing.SolidBrush(
        [System.Drawing.Color]::FromArgb(20, 111, 69, 180)
    )
    $graphics.FillEllipse($cyanGlow, 115, 10, 330, 300)
    $graphics.FillEllipse($purpleGlow, 190, 185, 280, 260)
    $graphics.Dispose()
    $gradient.Dispose()
    $cyanGlow.Dispose()
    $purpleGlow.Dispose()
    $form.BackgroundImage = $background
    $form.BackgroundImageLayout = [System.Windows.Forms.ImageLayout]::None
    $form.Opacity = 0.0

    $logoPath = Join-Path $Project "Controls\SmartGesture Logo.png"
    if (Test-Path $logoPath) {
        $logo = New-Object System.Windows.Forms.PictureBox
        $logo.Image = [System.Drawing.Image]::FromFile($logoPath)
        $logo.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        $logo.Location = New-Object System.Drawing.Point(200, 66)
        $logo.Size = New-Object System.Drawing.Size(160, 160)
        $logo.BackColor = [System.Drawing.Color]::Transparent
        $form.Controls.Add($logo)
    }

    $appName = New-Object System.Windows.Forms.Label
    $appName.Text = "SmartGesture"
    $appName.Font = New-Object System.Drawing.Font("Segoe UI", 27, [System.Drawing.FontStyle]::Bold)
    $appName.ForeColor = [System.Drawing.Color]::FromArgb(244, 247, 255)
    $appName.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $appName.Location = New-Object System.Drawing.Point(40, 270)
    $appName.Size = New-Object System.Drawing.Size(480, 52)
    $form.Controls.Add($appName)

    $subtitle = New-Object System.Windows.Forms.Label
    $subtitle.Text = "HAND GESTURE CONTROL"
    $subtitle.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $subtitle.ForeColor = [System.Drawing.Color]::FromArgb(66, 232, 245)
    $subtitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $subtitle.Location = New-Object System.Drawing.Point(40, 324)
    $subtitle.Size = New-Object System.Drawing.Size(480, 28)
    $form.Controls.Add($subtitle)

    $statusLabel = New-Object System.Windows.Forms.Label
    $statusLabel.Text = "Initializing SmartGesture..."
    $statusLabel.Font = New-Object System.Drawing.Font("Segoe UI", 11)
    $statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(220, 230, 248)
    $statusLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $statusLabel.Location = New-Object System.Drawing.Point(40, 398)
    $statusLabel.Size = New-Object System.Drawing.Size(480, 32)
    $form.Controls.Add($statusLabel)

    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $progress.MarqueeAnimationSpeed = 24
    $progress.Location = New-Object System.Drawing.Point(90, 445)
    $progress.Size = New-Object System.Drawing.Size(380, 7)
    $form.Controls.Add($progress)

    $errorLabel = New-Object System.Windows.Forms.Label
    $errorLabel.Font = New-Object System.Drawing.Font("Segoe UI", 10)
    $errorLabel.ForeColor = [System.Drawing.Color]::FromArgb(255, 136, 149)
    $errorLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $errorLabel.Location = New-Object System.Drawing.Point(55, 460)
    $errorLabel.Size = New-Object System.Drawing.Size(450, 64)
    $errorLabel.Visible = $false
    $form.Controls.Add($errorLabel)

    $retryButton = New-Object System.Windows.Forms.Button
    $retryButton.Text = "Retry"
    $retryButton.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $retryButton.ForeColor = [System.Drawing.Color]::FromArgb(7, 11, 23)
    $retryButton.BackColor = [System.Drawing.Color]::FromArgb(66, 232, 245)
    $retryButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $retryButton.Location = New-Object System.Drawing.Point(195, 535)
    $retryButton.Size = New-Object System.Drawing.Size(80, 36)
    $retryButton.Visible = $false
    $form.Controls.Add($retryButton)

    $exitButton = New-Object System.Windows.Forms.Button
    $exitButton.Text = "Exit"
    $exitButton.Font = New-Object System.Drawing.Font("Segoe UI", 10)
    $exitButton.ForeColor = [System.Drawing.Color]::FromArgb(220, 230, 248)
    $exitButton.BackColor = [System.Drawing.Color]::FromArgb(23, 35, 59)
    $exitButton.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $exitButton.Location = New-Object System.Drawing.Point(285, 535)
    $exitButton.Size = New-Object System.Drawing.Size(80, 36)
    $exitButton.Visible = $false
    $form.Controls.Add($exitButton)

    $footer = New-Object System.Windows.Forms.Label
    $footer.Text = "SECURE  |  PRIVATE  |  HANDS-FREE"
    $footer.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold)
    $footer.ForeColor = [System.Drawing.Color]::FromArgb(145, 164, 196)
    $footer.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $footer.Location = New-Object System.Drawing.Point(40, 600)
    $footer.Size = New-Object System.Drawing.Size(480, 22)
    $form.Controls.Add($footer)

    $script:workerProcess = $null
    $script:failureVisible = $false
    $script:applicationReady = $false
    $script:dashboardLoading = $false
    $script:pendingFailure = $null
    $script:dotCount = 0
    $script:fadeLevel = 0.0
    $script:pulseCount = 0
    $script:statusText = ""
    $script:statusFade = 1.0
    $script:fadeOut = $false
    $script:mutexHandle = $mutex
    $script:logoControl = $logo

    function Stop-StartupProcessTree([int]$ProcessId) {
        $children = Get-CimInstance Win32_Process -Filter "ParentProcessId = $ProcessId" -ErrorAction SilentlyContinue
        foreach ($child in $children) {
            Stop-StartupProcessTree ([int]$child.ProcessId)
        }
        Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
    }

    $showFailure = {
        param([string]$Message)
        $script:failureVisible = $true
        $form.Show()
        $form.Opacity = 1.0
        $script:fadeOut = $false
        $progress.Visible = $false
        $statusLabel.Text = "Startup could not continue"
        $errorLabel.Text = $Message
        $errorLabel.Visible = $true
        $retryButton.Visible = $true
        $exitButton.Visible = $true
    }

    $startWorker = {
        $script:failureVisible = $false
        $script:applicationReady = $false
        $script:dashboardLoading = $false
        $script:fadeOut = $false
        $script:pendingFailure = $null
        $statusLabel.Text = "Initializing SmartGesture..."
        $errorLabel.Visible = $false
        $retryButton.Visible = $false
        $exitButton.Visible = $false
        $progress.Visible = $true
        Remove-Item -LiteralPath $StatusFile -Force -ErrorAction SilentlyContinue
        $arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`" -Worker -StatusFile `"$StatusFile`""
        try {
            $script:workerProcess = Start-Process `
                -FilePath "powershell.exe" `
                -ArgumentList $arguments `
                -WorkingDirectory $Project `
                -WindowStyle Hidden `
                -RedirectStandardOutput $WorkerLog `
                -RedirectStandardError $WorkerErrorLog `
                -PassThru `
                -ErrorAction Stop
        } catch {
            & $showFailure "Could not start the background setup process. See setup-launcher.log."
        }
    }

    $retryButton.Add_Click({ & $startWorker })
    $exitButton.Add_Click({ $form.Close() })

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 60
    $timer.Add_Tick({
        if ($script:fadeOut) {
            $form.Opacity = [Math]::Max(0.0, $form.Opacity - 0.14)
            if ($form.Opacity -le 0.0) {
                if ($script:dashboardLoading -and !$script:applicationReady) {
                    $form.Hide()
                    $script:fadeOut = $false
                } else {
                    $timer.Stop()
                    $form.Close()
                }
            }
            return
        }
        $script:fadeLevel = [Math]::Min(1.0, $script:fadeLevel + 0.08)
        $form.Opacity = $script:fadeLevel
        $script:pulseCount = ($script:pulseCount + 1) % 20
        if ($script:logoControl) {
            $logoSize = if ($script:pulseCount -lt 10) { 160 } else { 164 }
            $script:logoControl.Size = New-Object System.Drawing.Size($logoSize, $logoSize)
            $script:logoControl.Location = New-Object System.Drawing.Point(
                [int]((560 - $logoSize) / 2), [int](66 - ($logoSize - 160) / 2)
            )
        }
        if (($script:pulseCount % 3) -eq 0) {
            $script:dotCount = ($script:dotCount + 1) % 4
        }
        $current = $statusLabel.Text -replace '\.+$', ''
        if ($current -ne $script:statusText) {
            $script:statusText = $current
            $script:statusFade = 0.0
        }
        $script:statusFade = [Math]::Min(1.0, $script:statusFade + 0.18)
        $fade = $script:statusFade
        $statusLabel.ForeColor = [System.Drawing.Color]::FromArgb(
            [int](127 + 93 * $fade),
            [int](145 + 85 * $fade),
            [int](174 + 74 * $fade)
        )
        if (!$script:failureVisible) {
            $statusLabel.Text = $current + ("." * $script:dotCount)
        }

        if (Test-Path $StatusFile) {
            try {
                $currentStatus = (Get-Content -LiteralPath $StatusFile -Raw -ErrorAction Stop).Trim()
                if ($currentStatus.StartsWith("STATUS|")) {
                    $statusMessage = $currentStatus.Substring(7)
                    $statusLabel.Text = $statusMessage
                    if ($statusMessage -eq "Dashboard loading") {
                        $script:dashboardLoading = $true
                        $script:fadeOut = $true
                    }
                } elseif ($currentStatus -eq "READY") {
                    $script:applicationReady = $true
                    $script:fadeOut = $true
                } elseif ($currentStatus.StartsWith("ERROR|")) {
                    $parts = $currentStatus.Split("|", 3)
                    if ($parts.Length -ge 3) {
                        $script:pendingFailure = "$($parts[1]): $($parts[2])"
                    } else {
                        $script:pendingFailure = "Application initialization failed. See startup-error.log."
                    }
                }
            } catch {
            }
        }

        if ($script:pendingFailure -and
            (!$script:workerProcess -or $script:workerProcess.HasExited) -and
            !$script:failureVisible) {
            & $showFailure $script:pendingFailure
        }

        if ($script:workerProcess -and $script:workerProcess.HasExited -and
            $script:workerProcess.ExitCode -ne 0 -and !$script:failureVisible) {
            $detail = "Python environment or dependencies could not be prepared. See setup-launcher.log and setup-install.log."
            if (Test-Path "$Project\setup-install.log.error") {
                $installError = Get-Content "$Project\setup-install.log.error" |
                    Where-Object { $_ -match "ERROR:" } |
                    Select-Object -Last 1
                if ($installError) {
                    $detail = "$installError`nTechnical details are saved in setup-install.log.error."
                }
            }
            if ($detail.StartsWith("Python environment")) {
                $setupError = Get-Content -LiteralPath $WorkerLog -ErrorAction SilentlyContinue |
                    Where-Object { $_ -match "(?i)(not found|failed|must use|could not|error:)" } |
                    Select-Object -Last 1
                if ($setupError) {
                    $detail = "$setupError`nTechnical details are saved in setup-launcher.log."
                }
            }
            & $showFailure $detail
        }

        if ($script:dashboardLoading -and $script:workerProcess -and
            $script:workerProcess.HasExited -and $script:workerProcess.ExitCode -eq 0 -and
            !$script:applicationReady -and !$script:pendingFailure -and
            !$script:failureVisible) {
            $timer.Stop()
            $form.Close()
        }
    })

    $form.Add_FormClosed({
        $timer.Stop()
        $timer.Dispose()
        if ($script:workerProcess -and !$script:workerProcess.HasExited -and
            !$script:applicationReady) {
            Stop-StartupProcessTree $script:workerProcess.Id
        }
        if ($script:mutexHandle) {
            $script:mutexHandle.ReleaseMutex()
            $script:mutexHandle.Dispose()
        }
        $background.Dispose()
        if ($script:logoControl -and $script:logoControl.Image) {
            $script:logoControl.Image.Dispose()
        }
    })

    & $startWorker
    $timer.Start()
    [void]$form.ShowDialog()
    return
}

$Project = (Resolve-Path $PSScriptRoot).Path
$Venv = Join-Path $Project ".venv"
$Python = Join-Path $Venv "Scripts\python.exe"
$Pythonw = Join-Path $Venv "Scripts\pythonw.exe"
$Requirements = Join-Path $Project "requirements.txt"
$Main = Join-Path $Project "main.py"
$Log = Join-Path $Project "setup-install.log"

function Set-StartupStatus([string]$Message) {
    if ($StatusFile) {
        Set-Content -LiteralPath $StatusFile -Value $Message -Encoding UTF8
    }
}

Set-StartupStatus "STATUS|Checking Python installation"

# 1. Check project directory
if (!(Test-Path $Project)) {
    Write-Host "ERROR: Project directory not found: $Project" -ForegroundColor Red
    exit 1
}

Set-Location $Project

# 2. Detect Python 3.12
Set-StartupStatus "STATUS|Checking Python 3.12"

$Python312 = $null

if (Test-Path $Python) {
    $ExistingVenvVersion = & $Python -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null
    if ($LASTEXITCODE -eq 0 -and "$ExistingVenvVersion".Trim() -eq "3.12") {
        $Python312 = $Python
    }
}

$Candidates = @(
    "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
    "$env:ProgramFiles\Python312\python.exe",
    "C:\Python312\python.exe"
)

$Launcher = Get-Command py -ErrorAction SilentlyContinue

if (!$Python312 -and $Launcher) {
    $Detected = & py -3.12 -c "import sys; print(sys.executable)" 2>$null
    $DetectedPath = "$Detected".Trim()
    if ($LASTEXITCODE -eq 0 -and $DetectedPath -and (Test-Path $DetectedPath)) {
        $Python312 = $DetectedPath
    }
}

if (!$Python312) {
    $PythonCommand = Get-Command python -ErrorAction SilentlyContinue
    if ($PythonCommand) {
        $Candidates += $PythonCommand.Source
    }

    foreach ($Candidate in $Candidates) {
        if (Test-Path $Candidate) {
            $DetectedVersion = & $Candidate -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null
            if ($LASTEXITCODE -eq 0 -and "$DetectedVersion".Trim() -eq "3.12") {
                $Python312 = $Candidate
                break
            }
        }
    }
}

if (!$Python312) {
    Write-Host "`nPython 3.12 was not found." -ForegroundColor Red
    Write-Host "Install Python 3.12 from:" -ForegroundColor Yellow
    Write-Host "https://www.python.org/downloads/release/python-31210/"
    Write-Host "`nEnable 'Add Python to PATH' during installation."
    exit 1
}

Write-Host "Found: $Python312" -ForegroundColor Green

# 3. Verify Python
Set-StartupStatus "STATUS|Verifying Python version"

& $Python312 --version

if ($LASTEXITCODE -ne 0) {
    Write-Host "Python execution failed." -ForegroundColor Red
    exit 1
}

# 4. Create or validate virtual environment
Set-StartupStatus "STATUS|Preparing virtual environment"

$RebuildVenv = $false
if (Test-Path $Venv) {
    if (!(Test-Path $Python)) {
        $RebuildVenv = $true
    } else {
        & $Python -c "import sys; raise SystemExit(0 if sys.version_info[:2] == (3,12) else 1)" 2>$null
        if ($LASTEXITCODE -ne 0) {
            $RebuildVenv = $true
        }
    }
}

if ($RebuildVenv) {
    $VenvItem = Get-Item -LiteralPath $Venv -Force
    if ($VenvItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        Write-Host "The .venv path is a link; refusing to replace it automatically." -ForegroundColor Red
        Write-Host "Remove or rename that link, then run run.bat again."
        exit 1
    }
    Write-Host "Replacing an incomplete or incompatible .venv with Python 3.12..." -ForegroundColor Yellow
    try {
        Remove-Item -LiteralPath $Venv -Recurse -Force -ErrorAction Stop
    } catch {
        Write-Host "Could not replace the project .venv: $_" -ForegroundColor Red
        exit 1
    }
}

if (!(Test-Path $Python)) {
    Write-Host "Creating Python 3.12 virtual environment..." -ForegroundColor Cyan

    & $Python312 -m venv $Venv

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Virtual environment creation failed." -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "Existing virtual environment detected." -ForegroundColor Green
}

if (!(Test-Path $Python)) {
    Write-Host "Virtual environment Python missing." -ForegroundColor Red
    exit 1
}

# Verify virtual environment uses Python 3.12
& $Python -c "import sys; print('Virtual environment:', sys.executable); print('Version:', sys.version); raise SystemExit(0 if sys.version_info[:2] == (3,12) else 1)"

if ($LASTEXITCODE -ne 0) {
    Write-Host "Virtual environment must use Python 3.12." -ForegroundColor Red
    exit 1
}

# 5. Check pip
Set-StartupStatus "STATUS|Checking package installer"

& $Python -m pip --version

if ($LASTEXITCODE -ne 0) {
    Write-Host "Repairing pip using ensurepip..." -ForegroundColor Yellow
    & $Python -m ensurepip --upgrade

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Pip repair failed." -ForegroundColor Red
        exit 1
    }
}

Write-Host "Updating pip..." -ForegroundColor Cyan

& $Python -m pip install --upgrade pip

if ($LASTEXITCODE -ne 0) {
    Write-Host "Pip update failed. Checking whether existing pip works..." -ForegroundColor Yellow
    & $Python -m pip --version

    if ($LASTEXITCODE -ne 0) {
        exit 1
    }
}

# 6. Install dependencies
Set-StartupStatus "STATUS|Checking required packages"

if (!(Test-Path $Requirements)) {
    Write-Host "requirements.txt not found!" -ForegroundColor Red
    exit 1
}

Write-Host "Installation log: $Log" -ForegroundColor Cyan

# Run pip as a separate process so its exit code is reliable.
$Arguments = @(
    "-m", "pip", "install",
    "-r", "`"$Requirements`"",
    "--prefer-binary",
    "--timeout", "120",
    "--retries", "3",
    "--progress-bar", "on"
)

$Process = Start-Process `
    -FilePath $Python `
    -ArgumentList $Arguments `
    -WorkingDirectory $Project `
    -RedirectStandardOutput $Log `
    -RedirectStandardError "$Log.error" `
    -Wait `
    -PassThru `
    -NoNewWindow

$InstallExit = $Process.ExitCode

if (Test-Path $Log) {
    Get-Content $Log
}

if (Test-Path "$Log.error") {
    Get-Content "$Log.error"
}

if ($InstallExit -ne 0) {
    Write-Host "`nDEPENDENCY INSTALLATION FAILED!" -ForegroundColor Red
    Write-Host "Exit code: $InstallExit" -ForegroundColor Red
    Write-Host "Check setup-install.log and setup-install.log.error"
    exit 1
}

Write-Host "Dependencies installed successfully!" -ForegroundColor Green

# 7. Verify dependencies
Set-StartupStatus "STATUS|Verifying dependencies"

& $Python -m pip check

if ($LASTEXITCODE -ne 0) {
    Write-Host "Dependency conflicts detected." -ForegroundColor Red
    exit 1
}

& $Python -c "import tkinter, cv2, mediapipe as mp, numpy, pyautogui; assert hasattr(mp, 'solutions'); print('Tk:', tkinter.TkVersion, '| OpenCV:', cv2.__version__, '| MediaPipe:', mp.__version__, '| NumPy:', numpy.__version__)"

if ($LASTEXITCODE -ne 0) {
    Write-Host "Application dependency or Tkinter import check failed." -ForegroundColor Red
    Write-Host "Modify Python 3.12 to include Tcl/Tk, then run run.bat again."
    exit 1
}

# 8. Launch application
Set-StartupStatus "STATUS|Loading application modules"

if (!(Test-Path $Main)) {
    Write-Host "main.py not found!" -ForegroundColor Red
    exit 1
}

Set-StartupStatus "STATUS|Initializing camera and gesture detection"
$env:SMARTGESTURE_LOADING_HOST = "1"
$env:SMARTGESTURE_STARTUP_STATUS_FILE = $StatusFile
$LaunchPython = if (Test-Path $Pythonw) { $Pythonw } else { $Python }
try {
    $Application = Start-Process `
        -FilePath $LaunchPython `
        -ArgumentList "`"$Main`"" `
        -WorkingDirectory $Project `
        -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $Project "startup-application.log") `
        -RedirectStandardError (Join-Path $Project "startup-application.log.error") `
        -PassThru `
        -ErrorAction Stop
} catch {
    Set-StartupStatus "ERROR|Application launch|Could not start the Python application. See setup-launcher.log."
    exit 1
}
$Application.WaitForExit()
exit $Application.ExitCode
