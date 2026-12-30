param(
    [string]$ExtensionId = "dpenbdfhcghhncafehiklfonmgncmlpm"
)

$ErrorActionPreference = "Stop"
$HostDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$HostBat = Join-Path $HostDir "host.bat"
$ManifestPath = Join-Path $HostDir "com.dola.yt_downloader.json"
$VenvPython = Join-Path $HostDir ".venv\Scripts\python.exe"

Write-Host "=== YouTube Downloader Native Host Setup ===" -ForegroundColor Cyan

# 1. Ensure Python venv and yt-dlp exist
if (-not (Test-Path $VenvPython)) {
    Write-Host "[1/3] Creating Python virtual environment..." -ForegroundColor Yellow
    python -m venv (Join-Path $HostDir ".venv")
}

Write-Host "[2/3] Ensuring yt-dlp[default] is installed..." -ForegroundColor Yellow
& $VenvPython -m pip install --quiet --upgrade "yt-dlp[default]"

# 2. Write Native Messaging manifest with absolute paths
$ManifestObj = [ordered]@{
    name            = "com.dola.yt_downloader"
    description     = "YouTube Video Downloader Native Host (yt-dlp + ffmpeg)"
    path            = $HostBat
    type            = "stdio"
    allowed_origins = @("chrome-extension://$ExtensionId/")
}
$ManifestJson = $ManifestObj | ConvertTo-Json -Depth 4
[System.IO.File]::WriteAllText($ManifestPath, $ManifestJson, [System.Text.UTF8Encoding]::new($false))

# 3. Register for Chrome, Edge, and Brave (Current User - no admin needed)
Write-Host "[3/3] Registering Native Messaging Host in Windows Registry..." -ForegroundColor Yellow
$RegTargets = @(
    "HKCU:\Software\Google\Chrome\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\Microsoft\Edge\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\BraveSoftware\Brave-Browser\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\Chromium\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\Vivaldi\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\Opera Software\Opera Stable\NativeMessagingHosts\com.dola.yt_downloader",
    "HKCU:\Software\ArcBrowser\Arc\NativeMessagingHosts\com.dola.yt_downloader"
)

foreach ($RegPath in $RegTargets) {
    $Parent = Split-Path -Parent $RegPath
    if (-not (Test-Path $Parent)) {
        New-Item -Path $Parent -Force | Out-Null
    }
    New-Item -Path $RegPath -Force | Out-Null
    Set-ItemProperty -Path $RegPath -Name "(Default)" -Value $ManifestPath
    Write-Host "  Registered: $RegPath" -ForegroundColor Green
}

Write-Host ""
Write-Host "Done! Extension ID: $ExtensionId" -ForegroundColor Green
Write-Host "Manifest path: $ManifestPath" -ForegroundColor Gray
