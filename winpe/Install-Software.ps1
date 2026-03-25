<#
.SYNOPSIS
    系统首次启动时自动安装常用软件
.DESCRIPTION
    使用 winget 安装以下软件：
    - 微信
    - 企业微信
    - Bandizip
    - QQ
    - 搜狗输入法
    - 腾讯会议
.NOTES
    此脚本应在系统 OOBE 完成后首次启动到桌面时运行
    需要在 unattend.xml 中配置为首次登录脚本
#>

[CmdletBinding()]
param()

# 日志配置
$LogFile = "$env:TEMP\SoftwareInstall.log"
$SoftwareList = @(
    @{ Name = "谷歌浏览器"; Id = "Google.Chrome" },
    @{ Name = "微信"; Id = "Tencent.WeChat.Universal" },
    @{ Name = "企业微信"; Id = "Tencent.WeCom" },
    @{ Name = "Bandizip"; Id = "Bandisoft.Bandizip" },
    @{ Name = "QQ"; Id = "Tencent.QQ.NT" },
    @{ Name = "搜狗输入法"; Id = "Sogou.SogouInput" },
    @{ Name = "腾讯会议"; Id = "Tencent.TencentMeeting" },
    @{ Name = "Foxmail"; Id = "Tencent.Foxmail" },
    @{ Name = "PowerShell"; Id = "Microsoft.PowerShell" },
    @{ Name = "Git"; Id = "Git.Git" },
    @{ Name = "Nodejs"; Id = "OpenJS.NodeJS.LTS" },
    @{ Name = "fzf"; Id = "junegunn.fzf" },
    @{ Name = "zoxide"; Id = "ajeetdsouza.zoxide" },
    @{ Name = "ripgrep"; Id = "BurntSushi.ripgrep.MSVC" }
)

# 函数定义
function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,
        
        [ValidateSet("Info", "Success", "Warning", "Error")]
        [string]$Level = "Info"
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"
    
    # 写入日志文件
    Add-Content -Path $LogFile -Value $logEntry
    
    # 控制台输出带颜色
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
    
    Write-Log "正在安装 $Name ($Id)..." "Info"
    
    try {
        # 检查是否已安装
        $installed = winget list --id $Id --accept-source-agreements 2>$null | Select-String $Id
        if ($installed) {
            Write-Log "$Name 已安装，跳过" "Warning"
            return $true
        }
        
        # 安装软件
        $process = Start-Process -FilePath "winget" -ArgumentList "install", "--id=$Id", "-e", "--accept-package-agreements", "--accept-source-agreements" -Wait -PassThru
        
        if ($process.ExitCode -eq 0) {
            Write-Log "$Name 安装成功" "Success"
            return $true
        }
        else {
            Write-Log "$Name 安装失败，退出代码: $($process.ExitCode)" "Error"
            return $false
        }
    }
    catch {
        Write-Log "$Name 安装出错: $_" "Error"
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
        Write-Log "显示通知失败: $_" "Warning"
    }
}

# ========== 主程序 ==========

Write-Log "============================================" "Info"
Write-Log "    开始安装常用软件" "Info"
Write-Log "============================================" "Info"

# 更新 winget 源
Write-Log "更新 winget 源..." "Info"
winget source update --accept-source-agreements 2>$null | Out-Null

# 安装软件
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
    
    # 每个软件安装间隔，避免请求过快
    Start-Sleep -Seconds 2
}

# 显示结果
Write-Log "============================================" "Info"
Write-Log "    安装完成" "Info"
Write-Log "    成功: $successCount, 失败: $failCount" "Info"
Write-Log "    日志文件: $LogFile" "Info"
Write-Log "============================================" "Info"

Show-Notification -Title "软件安装完成" -Message "成功: $successCount, 失败: $failCount"

# 完成后删除 RunOnce 注册表项（如果存在）
Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce" -Name "InstallSoftware" -ErrorAction SilentlyContinue
Remove-ItemProperty -Path "HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce" -Name "InstallSoftware" -ErrorAction SilentlyContinue

# 保持窗口打开几秒钟，让用户看到结果
Start-Sleep -Seconds 5
