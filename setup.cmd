@echo off
setlocal

if "%~1"=="" (
  echo Usage: setup.cmd ^<TargetProjectPath^>
  echo Example: setup.cmd C:\Projects\my-new-app
  exit /b 1
)

set "SCRIPT_DIR=%~dp0"
set "TARGET=%~1"

pwsh -ExecutionPolicy Bypass -File "%SCRIPT_DIR%setup-ai-team.ps1" -TargetProjectPath "%TARGET%" -CreateMcpTemplate -Force
exit /b %ERRORLEVEL%
