wpeinit

wpeutil waitfornetwork

set BASE_URL=http://192.168.100.213:18088

wget -c --show-progress -t 0 -T 30 -O X:\deploy.ps1 "%BASE_URL%/winpe/deploy.ps1"

powershell.exe -ExecutionPolicy Bypass -File X:\deploy.ps1