@echo off
setlocal

if "%~1"=="" (
  echo Usage: setup.cmd ^<TargetProjectPath^> [--single-folder]
  echo Example: setup.cmd C:\Projects\my-new-app --single-folder
  exit /b 1
)

set "SCRIPT_DIR=%~dp0"
set "TARGET=%~1"
set "EXTRA="

if /I "%~2"=="--single-folder" (
  set "EXTRA=-SingleFolderMode"
)

pwsh -ExecutionPolicy Bypass -File "%SCRIPT_DIR%setup-ai-team.ps1" -TargetProjectPath "%TARGET%" -CreateMcpTemplate -Force %EXTRA%
exit /b %ERRORLEVEL%
