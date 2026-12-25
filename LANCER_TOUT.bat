@echo off
cd /d "%~dp0"
echo Verification de la base existante : lecture seule, aucune reconstruction, aucune suppression.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_project.ps1" -Mode Verify
echo.
pause
