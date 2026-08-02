@echo off
setlocal

if "%~1"=="" (
  echo Usage: setup.cmd ^<TargetProjectPath^> [--online-first] [--single-folder] [--skip-online]
  echo Example: setup.cmd C:\Projects\my-new-app --online-first
  exit /b 1
)

set "SCRIPT_DIR=%~dp0"
set "TARGET=%~1"
set "EXTRA="

for %%A in (%*) do (
  if /I "%%~A"=="--online-first" set "EXTRA=%EXTRA% -SingleFolderMode -SkipArchitectureScaffold"
  if /I "%%~A"=="--single-folder" set "EXTRA=%EXTRA% -SingleFolderMode"
  if /I "%%~A"=="--skip-online" set "EXTRA=%EXTRA% -SkipOnlineGithubTemplates"
)

echo %* | findstr /I "--online-first" >nul
if %ERRORLEVEL%==0 (
  pwsh -ExecutionPolicy Bypass -File "%SCRIPT_DIR%setup-ai-team.ps1" -TargetProjectPath "%TARGET%" -Force %EXTRA%
) else (
  pwsh -ExecutionPolicy Bypass -File "%SCRIPT_DIR%setup-ai-team.ps1" -TargetProjectPath "%TARGET%" -CreateMcpTemplate -Force %EXTRA%
)
exit /b %ERRORLEVEL%
