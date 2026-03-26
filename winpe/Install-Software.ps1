<#
.SYNOPSIS
    Install common software on first boot
.DESCRIPTION
    Install software using winget
.NOTES
    Run after OOBE completes and user first logs in
#>

[CmdletBinding()]
param()

$LogFile = "$env:TEMP\SoftwareInstall.log"
$SoftwareList = @(
    @{ Name = "Google Chrome"; Id = "Google.Chrome" },
    @{ Name = "WeChat"; Id = "Tencent.WeChat.Universal" },
    @{ Name = "WeCom"; Id = "Tencent.WeCom" },
    @{ Name = "Bandizip"; Id = "Bandisoft.Bandizip" },
    @{ Name = "QQ"; Id = "Tencent.QQ.NT" },
    @{ Name = "SogouInput"; Id = "Sogou.SogouInput" },
    @{ Name = "TencentMeeting"; Id = "Tencent.TencentMeeting" },
    @{ Name = "Foxmail"; Id = "Tencent.Foxmail" },
    @{ Name = "PowerShell"; Id = "Microsoft.PowerShell" },
    @{ Name = "Git"; Id = "Git.Git" },
    @{ Name = "Nodejs"; Id = "OpenJS.NodeJS.LTS" },
    @{ Name = "fzf"; Id = "junegunn.fzf" },
    @{ Name = "zoxide"; Id = "ajeetdsouza.zoxide" },
    @{ Name = "ripgrep"; Id = "BurntSushi.ripgrep.MSVC" }
)

function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,
        
        [ValidateSet("Info", "Success", "Warning", "Error")]
        [string]$Level = "Info"
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"
    
    Add-Content -Path $LogFile -Value $logEntry
    
    switch ($Level) {
        "Success" { Write-Host $logEntry -ForegroundColor Green }
        "Warning" { Write-Host $logEntry -ForegroundColor Yellow }
        "Error" { Write-Host $logEntry -ForegroundColor Red }
        default { Write-Host $logEntry }
    }
}

function Install-Software {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,
        
        [Parameter(Mandatory = $true)]
        [string]$Id
    )
    
    Write-Log "Installing $Name ($Id)..." "Info"
    
    try {
        $installed = winget list --id $Id --accept-source-agreements 2>$null | Select-String $Id
        if ($installed) {
            Write-Log "$Name already installed, skip" "Warning"
            return $true
        }
        
        winget install --id=$Id -e --accept-package-agreements --accept-source-agreements | Out-Host
        $exitCode = $LASTEXITCODE
        
        if ($exitCode -eq 0) {
            Write-Log "$Name installed successfully" "Success"
            return $true
        }
        else {
            Write-Log "$Name install failed, exit code: $exitCode" "Error"
            return $false
        }
    }
    catch {
        Write-Log "$Name install error: $_" "Error"
        return $false
    }
}

function Show-Notification {
    param([string]$Title, [string]$Message)
    
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $global:balloon = New-Object System.Windows.Forms.NotifyIcon
        $path = (Get-Process -Id $pid).Path
        $balloon.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($path)
        $balloon.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
        $balloon.BalloonTipText = $Message
        $balloon.BalloonTipTitle = $Title
        $balloon.Visible = $true
        $balloon.ShowBalloonTip(5000)
    }
    catch {
        Write-Log "Show notification failed: $_" "Warning"
    }
}

# ========== Main ==========

Write-Log "============================================" "Info"
Write-Log "    Start installing software" "Info"
Write-Log "============================================" "Info"

Write-Log "Updating winget source..." "Info"
winget source update --accept-source-agreements 2>$null | Out-Null

$successCount = 0
$failCount = 0

foreach ($software in $SoftwareList) {
    $result = Install-Software -Name $software.Name -Id $software.Id
    if ($result) {
        $successCount++
    }
    else {
        $failCount++
    }
    
    Start-Sleep -Seconds 2
}

Write-Log "============================================" "Info"
Write-Log "    Install complete" "Info"
Write-Log "    Success: $successCount, Failed: $failCount" "Info"
Write-Log "    Log file: $LogFile" "Info"
Write-Log "============================================" "Info"

Show-Notification -Title "Software Install Complete" -Message "Success: $successCount, Failed: $failCount"

Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce" -Name "InstallSoftware" -ErrorAction SilentlyContinue
Remove-ItemProperty -Path "HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce" -Name "InstallSoftware" -ErrorAction SilentlyContinue

Start-Sleep -Seconds 5
