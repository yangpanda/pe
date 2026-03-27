# Enable local manifest installation
winget settings --enable LocalManifestFiles

$manifestDir = "."
$manifestDirs = Get-ChildItem -Path $manifestDir -Recurse -Directory |
    Where-Object { $_.Name -match "^\d+(\.\d+)+$" } |
    Select-Object -ExpandProperty FullName

foreach ($dir in $manifestDirs) {
    Write-Host "Installing: $dir" -ForegroundColor Green
    winget install --manifest $dir --silent
}
