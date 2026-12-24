@echo off
setlocal
chcp 65001 >nul
rem ============================================================
rem go-admin dev one-click launcher (Windows CMD / double-click).
rem Purpose: invoke start-dev.ps1 in this script's own directory with
rem          ExecutionPolicy Bypass. See the Chinese header in start-dev.ps1
rem          for full usage, prerequisites and configuration lookup rules.
rem Usage:
rem   start-dev.bat              start backend + frontend (config lookup in
rem                              the script's parent directory, i.e. the
rem                              workspace root: config-dev.yaml first, then
rem                              config-dev.json; if neither exists, copy
rem                              config-example.json -> ..\config-dev.json, or
rem                              config-example.yaml -> ..\config-dev.yaml,
rem                              both examples from the script's own dir)
rem   start-dev.bat -CheckOnly   run preflight checks only (same config
rem                              lookup and example-copy fallback; no deps
rem                              install, no process start)
rem Paths: %~dp0 is this script's directory; no absolute path is hardcoded.
rem Prerequisites: Go >= 1.23, Node.js >= 18 (npm), MySQL 8.x reachable.
rem ============================================================
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-dev.ps1" %*
set "EXIT_CODE=%ERRORLEVEL%"
if "%EXIT_CODE%"=="0" goto done
if "%EXIT_CODE%"=="130" goto done
echo.
echo [start-dev] exited with code %EXIT_CODE%.
echo.
pause
:done
endlocal & exit /b %EXIT_CODE%
