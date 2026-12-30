@echo off
setlocal
set "VENV_PY=%~dp0.venv\Scripts\python.exe"
if exist "%VENV_PY%" (
    "%VENV_PY%" -u "%~dp0host.py"
) else (
    python -u "%~dp0host.py"
)
