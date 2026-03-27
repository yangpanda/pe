$NAS_URL = "http://192.168.100.213:18088/"

# Stop on error
$ErrorActionPreference = "Stop"

Remove-Item alias:wget -Force -ErrorAction SilentlyContinue

# Download driver injection script to X: drive (RAM disk)
wget -O x:\Inject-Drivers.ps1 "$NAS_URL/winpe/Inject-Drivers.ps1"
if ($LASTEXITCODE -ne 0) { throw "Download Inject-Drivers.ps1 failed" }

# Format target disk (assuming disk 0)
wget -O x:\diskpart.txt "$NAS_URL/winpe/diskpart.txt"
if ($LASTEXITCODE -ne 0) { throw "Download diskpart.txt failed" }

diskpart /s x:\diskpart.txt
if ($LASTEXITCODE -ne 0) { throw "diskpart failed" }

# Download Windows image
wget -c --show-progress -t 0 -T 30 -O w:\install.wim "$NAS_URL/images/win11/25H2/Pro/install.wim"
if ($LASTEXITCODE -ne 0) { throw "Download install.wim failed" }

# Apply image
dism /Apply-Image /ImageFile:W:\install.wim /Index:1 /ApplyDir:W:\
if ($LASTEXITCODE -ne 0) { throw "Apply-Image failed" }

Remove-Item w:\install.wim -Force

# Download and extract manifests for software installation
wget -t 0 -T 30 -O "W:\manifests.zip" "$NAS_URL/manifests.zip"
if ($LASTEXITCODE -ne 0) { throw "Download manifests.zip failed" }

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory("W:\manifests.zip", "W:\manifests")
Remove-Item "W:\manifests.zip" -Force -ErrorAction SilentlyContinue

wget -t 0 -T 30 -O "W:\manifests\Batch-Install.ps1" "$NAS_URL/winpe/Batch-Install.ps1"
if ($LASTEXITCODE -ne 0) { throw "Download Batch-Install.ps1 failed" }

# Create Panther directory and copy unattend.xml
New-Item -Path "W:\Windows\Panther" -ItemType Directory -Force -ErrorAction SilentlyContinue
wget -t 0 -T 30 -O "W:\Windows\Panther\unattend.xml" "$NAS_URL/winpe/unattend.xml"
if ($LASTEXITCODE -ne 0) { throw "Download unattend.xml failed" }

# Create Setup Scripts directory and download software installation script
# New-Item -Path "W:\Windows\Setup\Scripts" -ItemType Directory -Force -ErrorAction SilentlyContinue
# wget -t 0 -T 30 -O "W:\Windows\Setup\Scripts\Install-Software.ps1" "$NAS_URL/winpe/Install-Software.ps1"
# if ($LASTEXITCODE -ne 0) {
#     Write-Warning "Download Install-Software.ps1 failed, software auto-installation will not be available"
# }

# Call driver injection script (interactive selection)
powershell -ExecutionPolicy Bypass -File 'x:\Inject-Drivers.ps1' -NasUrl $NAS_URL -TargetDrive 'W:'
if ($LASTEXITCODE -ne 0) { throw "Driver injection failed" }

# Configure bootloader
W:\Windows\System32\bcdboot.exe W:\Windows /s S: /f UEFI
if ($LASTEXITCODE -ne 0) { throw "bcdboot failed" }

# Cleanup downloaded script
Remove-Item x:\Inject-Drivers.ps1 -Force -ErrorAction SilentlyContinue

wpeutil reboot
