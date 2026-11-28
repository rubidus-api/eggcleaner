@echo off
rem egg_cleaner: list ALTools programs on this PC (changes nothing).
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\EggCleaner.ps1" -Mode Scan %*
set "RC=%ERRORLEVEL%"
pause
exit /b %RC%
