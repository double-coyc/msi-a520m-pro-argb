@echo off
setlocal
set "COLOR=D735E0"
set "BRIGHT=5"
set /p "COLOR=Color RRGGBB [%COLOR%]: "
set /p "BRIGHT=Brightness 0-10 [%BRIGHT%]: "
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-fans.ps1" -Color "%COLOR%" -Brightness %BRIGHT%
echo.
pause
