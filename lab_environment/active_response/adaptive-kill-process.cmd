@echo off
REM ============================================================================
REM Wazuh Active Response Script (Windows): adaptive-kill-process.cmd
REM Đọc JSON stdin từ wazuh-execd, kiểm tra whitelist (D06) và kill PID
REM Đặt tại: C:\Program Files (x86)\ossec-agent\active-response\bin\adaptive-kill-process.cmd
REM ============================================================================
setlocal EnableDelayedExpansion
set /p INPUT_JSON=
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$raw = $env:INPUT_JSON; if (-not $raw) { exit 1 };" ^
  "$data = $raw | ConvertFrom-Json;" ^
  "if ($data.command -ne 'add') { exit 0 };" ^
  "$argsList = $data.parameters.extra_args;" ^
  "if (-not $argsList -or $argsList.Count -lt 1) { exit 1 };" ^
  "$targetPid = [int]$argsList[0];" ^
  "$whitelist = @('csrss','lsass','explorer','wininit','services','winlogon','smss','system','idle');" ^
  "$proc = Get-Process -Id $targetPid -ErrorAction SilentlyContinue;" ^
  "if (-not $proc) { Add-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' \"$(Get-Date -Format o) [adaptive-kill-process] PID $targetPid already exited\"; exit 0 };" ^
  "if ($whitelist -contains $proc.ProcessName.ToLower()) { Add-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' \"$(Get-Date -Format o) [adaptive-kill-process] BLOCKED whitelist: $($proc.ProcessName) ($targetPid)\"; exit 2 };" ^
  "Stop-Process -Id $targetPid -Force;" ^
  "Add-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' \"$(Get-Date -Format o) [adaptive-kill-process] KILLED $($proc.ProcessName) (PID=$targetPid)\""
endlocal
