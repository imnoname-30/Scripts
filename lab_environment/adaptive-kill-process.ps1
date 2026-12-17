$log = 'C:\Program Files (x86)\ossec-agent\active-response\active-responses.log'
try {
    $raw = [Console]::In.ReadLine()
    if (-not $raw) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + ' [adaptive-kill-process] ERROR empty stdin')
        exit 1
    }
    $data = $raw | ConvertFrom-Json
    if ($data.command -ne 'add') {
        exit 0
    }
    $argsList = $data.parameters.extra_args
    if (-not $argsList -or $argsList.Count -lt 1) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + ' [adaptive-kill-process] ERROR missing extra_args')
        exit 1
    }
    $targetPid = [int]$argsList[0]
    $whitelist = @('csrss', 'lsass', 'explorer', 'wininit', 'services', 'winlogon', 'smss', 'system', 'idle')
    $proc = Get-Process -Id $targetPid -ErrorAction SilentlyContinue
    if (-not $proc) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-kill-process] PID $targetPid already exited")
        exit 0
    }
    if ($whitelist -contains $proc.ProcessName.ToLower()) {
        Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-kill-process] BLOCKED whitelist: $($proc.ProcessName) ($targetPid)")
        exit 2
    }
    Stop-Process -Id $targetPid -Force
    Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-kill-process] KILLED $($proc.ProcessName) (PID=$targetPid)")
} catch {
    Add-Content -Path $log -Value ((Get-Date -Format o) + " [adaptive-kill-process] EXCEPTION: $($_.Exception.Message)")
    exit 1
}
