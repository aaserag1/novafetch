@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install_host.ps1" %*
echo.
pause
