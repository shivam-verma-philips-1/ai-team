@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
pwsh -ExecutionPolicy Bypass -File "%SCRIPT_DIR%ai-team-launcher.ps1" %*
exit /b %ERRORLEVEL%
