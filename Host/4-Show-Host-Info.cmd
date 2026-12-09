@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Show-Host-Info.ps1" -WriteFile -Pause %*
