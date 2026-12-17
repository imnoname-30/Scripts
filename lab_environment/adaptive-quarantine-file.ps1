$log = 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log'
try {
    $raw = [Console]::In.ReadLine()
    if (-not $raw) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + ' [adaptive-quarantine-file] ERROR empty stdin')
        exit 1
    }
    $data = $raw | ConvertFrom-Json
    if ($data.command -ne 'add') {
        exit 0
    }
    $argsList = $data.parameters.extra_args
    if (-not $argsList -or $argsList.Count -lt 1) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + ' [adaptive-quarantine-file] ERROR missing extra_args')
        exit 1
    }
    $targetFile = [string]$argsList[0]
    $qDir = if ($argsList.Count -ge 2 -and $argsList[1]) { [string]$argsList[1] } else { 'C:\ProgramData\WazuhAgent\quarantine' }
    if (-not (Test-Path -LiteralPath $targetFile)) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-quarantine-file] File not found: $targetFile")
        exit 0
    }
    New-Item -ItemType Directory -Force -Path $qDir | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $base = Split-Path $targetFile -Leaf
    $dest = Join-Path $qDir ($stamp + '_' + $base + '.quarantined')
    Move-Item -LiteralPath $targetFile -Destination $dest -Force
    icacls $dest /inheritance:r /deny 'Everyone:(RX)' | Out-Null
    Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-quarantine-file] QUARANTINED $targetFile -> $dest")
} catch {
    Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-quarantine-file] EXCEPTION: $($_.Exception.Message)")
    exit 1
}
