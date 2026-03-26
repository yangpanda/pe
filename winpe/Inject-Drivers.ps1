<#
.SYNOPSIS
    Interactive driver download and injection script
.DESCRIPTION
    Get driver manifest from NAS, list available models for user selection, download and inject drivers automatically
.PARAMETER NasUrl
    NAS server base URL
.PARAMETER TargetDrive
    Target system drive letter (where install.wim is applied)
.PARAMETER ShowAll
    Show all drivers without filtering by manufacturer
.PARAMETER SkipDrivers
    Skip driver injection and exit immediately
.EXAMPLE
    .\Inject-Drivers.ps1 -NasUrl "http://192.168.1.100:8080" -TargetDrive "W:"
.EXAMPLE
    .\Inject-Drivers.ps1 -SkipDrivers
#>

param(
    [string]$NasUrl = "http://192.168.100.213:18088/",

    [string]$TargetDrive = "W:",

    [switch]$ShowAll = $false,

    [switch]$SkipDrivers = $false
)

# Check if skip drivers is requested
if ($SkipDrivers) {
    Write-Host "[SkipDrivers] Driver injection skipped" -ForegroundColor Yellow
    exit 0
}

Remove-Item alias:wget -Force -ErrorAction SilentlyContinue

# Ensure target drive format consistency
$TargetDrive = $TargetDrive.TrimEnd('\') + '\'

# Working directory: TargetDrive root (without trailing backslash)
$WorkPath = $TargetDrive.TrimEnd('\')

# Initialize
$ErrorActionPreference = "Stop"
$ProgressPreference = "Continue"

function Write-Header {
    param([string]$Text)
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "  $Text" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
}

function Write-Step {
    param([string]$Text)
    Write-Host "[+] $Text" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Text)
    Write-Host "[!] $Text" -ForegroundColor Yellow
}

function Write-Err {
    param([string]$Text)
    Write-Host "[X] $Text" -ForegroundColor Red
}

# ========== Stage 1: Get hardware info for filtering ==========
Write-Header "Hardware Detection"

try {
    $computerSystem = Get-WmiObject Win32_ComputerSystem
    
    $currentInfo = @{
        Manufacturer = $computerSystem.Manufacturer
    }
    
    Write-Host "Current device info:" -ForegroundColor White
    Write-Host "  Manufacturer: $($currentInfo.Manufacturer)"
} catch {
    Write-Warn "Cannot get hardware info, will show all drivers"
}

# ========== Stage 2: Download driver manifest ==========
Write-Header "Get Driver Manifest"

$manifestUrl = ($NasUrl.TrimEnd('/') + '/drivers/manifest.json')
$manifestPath = "$WorkPath\manifest.json"

Write-Host "Connecting: $manifestUrl" -ForegroundColor Gray

wget -t 0 -T 30 -O "$manifestPath" "$manifestUrl"
if ($LASTEXITCODE -ne 0) {
    Write-Err "Failed to download manifest"
    Write-Host "`nPlease check:" -ForegroundColor Yellow
    Write-Host "  1. NAS server: $NasUrl"
    Write-Host "  2. manifest.json exists"
    Write-Host "  3. Network connection"
    exit 1
}

Write-Step "Manifest downloaded"

# ========== Stage 3: Parse manifest ==========
try {
    $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
    
    if (!$manifest.models -or $manifest.models.Count -eq 0) {
        throw "Manifest is empty"
    }
    
    Write-Step "Found $($manifest.models.Count) driver packages"
} catch {
    Write-Err "Failed to parse manifest: $_"
    exit 1
}

# ========== Stage 4: Build choice list ==========
Write-Header "Available Drivers"

$choices = @()
$index = 1
$filterManufacturer = $null

# Filter by manufacturer (-ShowAll disables filtering)
if (-not $ShowAll -and $currentInfo -and $currentInfo.Manufacturer) {
    $sysMfr = $currentInfo.Manufacturer.ToString().Trim().ToUpper()
    [array]$matchedModels = $manifest.models | Where-Object {
        $drvMfr = $_.manufacturer.ToString().Trim().ToUpper()
        $sysMfr -eq $drvMfr -or $sysMfr -like "*$drvMfr*" -or $drvMfr -like "*$sysMfr*"
    }
    
    if ($matchedModels.Count -gt 0) {
        $filterManufacturer = $sysMfr
        Write-Host "Detected manufacturer: $sysMfr" -ForegroundColor Green
        Write-Host "Showing matched drivers ($($matchedModels.Count))" -ForegroundColor Gray
    } else {
        Write-Warn "No drivers match '$sysMfr', showing all"
    }
} else {
    Write-Warn "Cannot detect manufacturer, showing all drivers"
}

# Build choice list with filter
foreach ($model in $manifest.models) {
    if ($filterManufacturer) {
        $isMatch = $filterManufacturer -like "*$($model.manufacturer)*" -or 
                   $model.manufacturer -like "*$filterManufacturer*"
        if (-not $isMatch) { continue }
    }
    
    $choice = [PSCustomObject]@{
        Index = $index
        ID = $model.id
        Manufacturer = $model.manufacturer
        URL = $model.driver_url
    }
    
    $choices += $choice
    $index++
}

# Fallback to show all if filter returns empty
if ($choices.Count -eq 0) {
    Write-Warn "No drivers after filter, showing all"
    $index = 1
    foreach ($model in $manifest.models) {
        $choice = [PSCustomObject]@{
            Index = $index
            ID = $model.id
            Manufacturer = $model.manufacturer
            URL = $model.driver_url
        }
        $choices += $choice
        $index++
    }
}

# ========== Stage 5: Display menu ==========
Write-Host "`nIndex  Manufacturer         Device ID" -ForegroundColor White
Write-Host "-----  ------------         ---------" -ForegroundColor Gray

foreach ($c in $choices) {
    $line = "{0,5}  {1,-20} {2}" -f 
        $c.Index, 
        $c.Manufacturer, 
        $c.ID
    
    Write-Host $line
}

Write-Host "`n  0   Exit" -ForegroundColor Red
Write-Host "  88  Skip driver injection" -ForegroundColor Yellow
Write-Host "  99  Manual URL input" -ForegroundColor Yellow

# ========== Stage 6: User interaction ==========
Write-Host "`n----------------------------------------" -ForegroundColor Cyan

$selected = $null
do {
    $input = Read-Host "Select model index"
    
    if ($input -eq "0") {
        Write-Host "User cancelled" -ForegroundColor Yellow
        exit 0
    }
    elseif ($input -eq "88") {
        Write-Host "Driver injection skipped by user" -ForegroundColor Yellow
        # Cleanup manifest before exit
        if (Test-Path $manifestPath) {
            Remove-Item $manifestPath -Force -ErrorAction SilentlyContinue
        }
        exit 0
    }
    elseif ($input -eq "99") {
        $manualUrl = Read-Host "Enter driver package URL"
        $selected = [PSCustomObject]@{
            URL = $manualUrl
            ID = "manual"
            Manufacturer = "Manual"
        }
        break
    }
    elseif ($input -match '^\d+$') {
        $num = [int]$input
        $selected = $choices | Where-Object { $_.Index -eq $num }
        
        if ($selected) {
            break
        } else {
            Write-Warn "Invalid index, please retry"
        }
    }
    else {
        Write-Warn "Please enter a number"
    }
} while ($true)

Write-Header "Selected: $($selected.Manufacturer) - $($selected.ID)"
Write-Host "Driver URL: $($selected.URL)" -ForegroundColor Gray

# ========== Stage 7: Download driver ==========
Write-Header "Download Driver Package"

$driverZipPath = "$WorkPath\drivers.zip"
$extractPath = "$WorkPath\drivers"

if (Test-Path $driverZipPath) {
    Remove-Item $driverZipPath -Force
}

Write-Host "Downloading: $($selected.URL)" -ForegroundColor Gray
Write-Host "Save to: $driverZipPath" -ForegroundColor Gray

wget --show-progress -t 0 -T 30 -O "$driverZipPath" "$($selected.URL)"
if ($LASTEXITCODE -ne 0) {
    Write-Err "Download failed"
    exit 1
}

Write-Step "Downloaded: $([math]::Round((Get-Item $driverZipPath).Length / 1MB, 2)) MB"

# ========== Stage 8: Extract driver ==========
Write-Header "Extract Driver"

if (Test-Path $extractPath) {
    Remove-Item $extractPath -Recurse -Force
}

try {
    Write-Host "Extract to: $extractPath" -ForegroundColor Gray
    
    # Use .NET ZipFile for WinPE compatibility
    Add-Type -AssemblyName System.IO.Compression.FileSystem | Out-Null
    [System.IO.Compression.ZipFile]::ExtractToDirectory($driverZipPath, $extractPath)
    
    Write-Step "Extraction complete"
} catch {
    Write-Err "Extraction failed: $_"
    exit 1
}

# ========== Stage 9: Inject driver ==========
Write-Header "Inject Drivers to Offline System"

Write-Host "Target: $TargetDrive" -ForegroundColor Gray
Write-Host "Driver dir: $extractPath" -ForegroundColor Gray

if (!(Test-Path "$TargetDrive\Windows")) {
    Write-Err "Windows folder not found in $TargetDrive, ensure install.wim is applied"
    exit 1
}

Write-Host "Injecting drivers..." -ForegroundColor Cyan

try {
    $dismOutput = dism /image:$TargetDrive /add-driver /driver:$extractPath /recurse 2>&1
    
    $successCount = 0
    $failedCount = 0
    
    foreach ($line in $dismOutput) {
        Write-Host $line
        
        if ($line -match "The operation completed successfully") {
            Write-Step "DISM completed"
        }
        if ($line -match "Added driver package") {
            $successCount++
        }
        if ($line -match "Failed") {
            $failedCount++
        }
    }
    
    Write-Host "`n----------------------------------------" -ForegroundColor Cyan
    Write-Step "Driver injection complete"
    Write-Host "Success: $successCount packages" -ForegroundColor Green
    if ($failedCount -gt 0) {
        Write-Warn "Failed: $failedCount packages"
    }
    
} catch {
    Write-Err "DISM injection failed: $_"
    exit 1
}

# ========== Stage 10: Cleanup ==========
Write-Header "Deployment Complete"

Remove-Item "$WorkPath\drivers.zip" -Force -ErrorAction SilentlyContinue
Remove-Item "$WorkPath\drivers" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item $manifestPath -Force -ErrorAction SilentlyContinue
Write-Step "Temp files cleaned"
