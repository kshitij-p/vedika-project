@echo off
setlocal
echo Scam Message Detector - Windows setup
echo.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup-windows.ps1"
set "SETUP_EXIT=%ERRORLEVEL%"
echo.
if "%SETUP_EXIT%"=="0" (
    echo The detector has closed.
) else (
    echo Setup or launch could not finish. Read the message above.
    echo You can double-click setup-windows.cmd to try again.
)
echo Press any key to close this window.
pause >nul
exit /b %SETUP_EXIT%
