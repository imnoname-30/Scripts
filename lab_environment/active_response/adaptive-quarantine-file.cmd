@echo off
REM ============================================================================
REM Wazuh Active Response Script (Windows): adaptive-quarantine-file.cmd
REM Đọc JSON stdin từ wazuh-execd, di chuyển file vào thư mục quarantine & gỡ quyền thực thi
REM Đặt tại: C:\Program Files (x86)\ossec-agent\active-response\bin\adaptive-quarantine-file.cmd
REM ============================================================================
setlocal EnableDelayedExpansion
set /p INPUT_JSON=
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$raw = $env:INPUT_JSON; if (-not $raw) { exit 1 };" ^
  "$data = $raw | ConvertFrom-Json;" ^
  "if ($data.command -ne 'add') { exit 0 };" ^
  "$argsList = $data.parameters.extra_args;" ^
  "if (-not $argsList -or $argsList.Count -lt 1) { exit 1 };" ^
  "$targetFile = [string]$argsList[0];" ^
  "$qDir = if ($argsList.Count -ge 2 -and $argsList[1]) { [string]$argsList[1] } else { 'C:\ProgramData\WazuhAgent\quarantine' };" ^
  "if (-not (Test-Path $targetFile)) { Add-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' \"$(Get-Date -Format o) [adaptive-quarantine-file] File not found: $targetFile\"; exit 0 };" ^
  "New-Item -ItemType Directory -Force -Path $qDir | Out-Null;" ^
  "$stamp = Get-Date -Format 'yyyyMMdd_HHmmss';" ^
  "$base = Split-Path $targetFile -Leaf;" ^
  "$dest = Join-Path $qDir \"${stamp}_${base}.quarantined\";" ^
  "Move-Item -Path $targetFile -Destination $dest -Force;" ^
  "icacls $dest /inheritance:r /deny 'Everyone:(RX)' | Out-Null;" ^
  "Add-Content 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log' \"$(Get-Date -Format o) [adaptive-quarantine-file] QUARANTINED $targetFile -> $dest\""
endlocal
