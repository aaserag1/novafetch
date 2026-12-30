$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Py = Join-Path $Root ".venv\Scripts\python.exe"
$Icon = Resolve-Path (Join-Path $Root "..\windows\runner\resources\app_icon.ico")

Set-Location $Root
& $Py -m PyInstaller `
  --noconfirm `
  --clean `
  --onefile `
  --windowed `
  --name "NovaFetch-Windows" `
  --icon "$Icon" `
  --add-data "ui;ui" `
  --collect-all yt_dlp `
  --collect-all yt_dlp_ejs `
  --hidden-import webview.platforms.edgechromium `
  app.py

Copy-Item (Join-Path $Root "dist\NovaFetch-Windows.exe") (Join-Path $Root "..\NovaFetch-Windows.exe") -Force
Write-Host "Built: $(Resolve-Path (Join-Path $Root '..\NovaFetch-Windows.exe'))" -ForegroundColor Green
