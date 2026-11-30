@echo off
rem Build dist\EggCleaner.exe (GUI) with the C# compiler of .NET Framework 4 (built into Windows).
setlocal
cd /d "%~dp0"
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" ( echo csc.exe not found & exit /b 2 )
if not exist dist mkdir dist
"%CSC%" /nologo /target:winexe /platform:anycpu /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /optimize+ /utf8output /codepage:65001 /win32manifest:launcher\app.manifest /win32icon:launcher\eggcleaner.ico /resource:launcher\eggcleaner.ico,eggcleaner.ico /resource:src\EggCleaner.ps1,EggCleaner.ps1 /resource:src\EggCleaner.Core.ps1,EggCleaner.Core.ps1 /out:dist\EggCleaner.exe launcher\EggCleanerGui.cs
exit /b %ERRORLEVEL%
