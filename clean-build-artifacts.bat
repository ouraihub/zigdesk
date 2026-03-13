@echo off
setlocal EnableExtensions

set "ROOT=%~dp0"
set "WITH_NODE_MODULES=0"

:parse_args
if "%~1"=="" goto run
if /I "%~1"=="--with-node-modules" (
  set "WITH_NODE_MODULES=1"
  shift
  goto parse_args
)
if /I "%~1"=="-h" goto help
if /I "%~1"=="--help" goto help

echo [WARN] Unknown argument: %~1
echo.
goto help

:help
echo Clean generated build artifacts for zigdesk.
echo.
echo Usage:
echo   clean-build-artifacts.bat
echo   clean-build-artifacts.bat --with-node-modules
echo.
echo Default cleanup targets:
echo   - .zig-cache
echo   - zig-out
echo   - target
echo.
echo Optional:
echo   --with-node-modules   Also delete all node_modules directories
echo.
echo Notes:
echo   - This script intentionally does NOT delete dist directories by default.
echo   - In this repo, some dist folders may be intentionally checked in.
exit /b 0

:run
echo [INFO] Repo root: %ROOT%
echo [INFO] Default cleanup: .zig-cache, zig-out, target
if "%WITH_NODE_MODULES%"=="1" (
  echo [INFO] Extra cleanup enabled: node_modules
) else (
  echo [INFO] node_modules will be preserved. Use --with-node-modules to remove them.
)
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$root = [System.IO.Path]::GetFullPath($env:ROOT);" ^
  "$names = @('.zig-cache','zig-out','target');" ^
  "if ($env:WITH_NODE_MODULES -eq '1') { $names += 'node_modules' }" ^
  "$dirs = Get-ChildItem -LiteralPath $root -Directory -Recurse -Force | Where-Object { $names -contains $_.Name } | Sort-Object FullName -Unique;" ^
  "if (-not $dirs) { Write-Host '[INFO] No matching generated directories found.'; exit 0 }" ^
  "Write-Host '[INFO] Will remove these directories:';" ^
  "foreach ($dir in $dirs) {" ^
  "  $size = 0;" ^
  "  try { $size = (Get-ChildItem -LiteralPath $dir.FullName -File -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum } catch {}" ^
  "  if ($null -eq $size) { $size = 0 }" ^
  "  $mb = [Math]::Round(($size / 1MB), 1);" ^
  "  Write-Host ('  - ' + $dir.FullName + ' (' + $mb + ' MB)');" ^
  "}" ^
  "Write-Host '';" ^
  "foreach ($dir in $dirs) { Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction Stop }" ^
  "Write-Host '[OK] Cleanup complete.'"

if errorlevel 1 (
  echo [ERROR] Cleanup failed.
  exit /b 1
)

echo.
echo [DONE] Generated artifact cleanup finished.
exit /b 0
