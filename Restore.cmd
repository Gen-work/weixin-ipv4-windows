@echo off
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -File "%~dp0WeixinIPv4.ps1" -Action Restore
set "rc=%errorlevel%"
if not "%rc%"=="0" echo Operation failed. See the message above.
if /I not "%~1"=="--no-pause" pause
exit /b %rc%
