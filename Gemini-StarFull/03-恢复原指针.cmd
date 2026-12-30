@echo off
rem SPDX-License-Identifier: GPL-3.0-only
setlocal
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Theme.ps1" -Action Restore
if errorlevel 1 (
  echo Unable to update the pointers. See README.txt.
  pause
  exit /b 1
)
endlocal
