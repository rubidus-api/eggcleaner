@echo off
rem egg_cleaner: remove ALTools programs on this PC.
rem The script asks for administrator rights (UAC) by itself.
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
rem Double-clicked (no options): keep the window open at the end so the result can be read.
set "PA="
if "%~1"=="" set "PA=-PauseAtEnd"
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\EggCleaner.ps1" -Mode Remove %PA% %*
exit /b %ERRORLEVEL%
