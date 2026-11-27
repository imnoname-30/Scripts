# =============================================================================
# SCRIPT CÀI ĐẶT WAZUH AGENT + SYSMON TRÊN WINDOWS VM
# =============================================================================
# Chạy trên máy ảo Windows 10/11 (VMware) với quyền Administrator
# 
# Yêu cầu:
#   - PowerShell 5.1+ (có sẵn trên Win 10/11)
#   - Kết nối mạng tới Wazuh Manager (host-only/NAT)
#   - Quyền Administrator
#
# Chạy: powershell -ExecutionPolicy Bypass -File setup-windows-agent.ps1 -ManagerIP <IP>
# =============================================================================

param(
    [Parameter(Mandatory=$true)]
    [string]$ManagerIP,
    
    [string]$AgentName = "Win-Victim-01",
    [string]$AgentGroup = "default",
    [string]$SysmonConfigPath = ".\sysmonconfig-datn.xml",
    [string]$WazuhAgentVersion = "4.13.0",
    [string]$SysmonZipUrl = "https://download.sysinternals.com/files/Sysmon.zip"
)

$ErrorActionPreference = "Stop"

Write-Host "=" * 70 -ForegroundColor Cyan
Write-Host "  CÀI ĐẶT WAZUH AGENT + SYSMON - Lab Đồ Án Tốt Nghiệp" -ForegroundColor Cyan
Write-Host "=" * 70 -ForegroundColor Cyan
Write-Host ""
Write-Host "  Manager IP:      $ManagerIP" -ForegroundColor White
Write-Host "  Agent Name:      $AgentName" -ForegroundColor White
Write-Host "  Wazuh Version:   $WazuhAgentVersion" -ForegroundColor White
Write-Host ""

# --- Kiểm tra quyền Administrator ---
$IsAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
    Write-Host "❌ Script này cần quyền Administrator! Chạy lại PowerShell as Admin." -ForegroundColor Red
    exit 1
}

# --- Tạo thư mục tạm ---
$TempDir = "$env:TEMP\datn-setup"
New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

# =============================================================================
# PHẦN 1: CÀI ĐẶT SYSMON
# =============================================================================
Write-Host "[PHẦN 1/2] CÀI ĐẶT SYSMON" -ForegroundColor Yellow
Write-Host "-" * 40 -ForegroundColor DarkGray

# Bước 1.1: Tải Sysmon
Write-Host "  [1.1] Đang tải Sysmon từ Microsoft ..." -ForegroundColor White
$SysmonZipPath = "$TempDir\Sysmon.zip"
$SysmonExtractPath = "$TempDir\Sysmon"

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $SysmonZipUrl -OutFile $SysmonZipPath -UseBasicParsing
    Write-Host "  ✅ Tải Sysmon thành công" -ForegroundColor Green
} catch {
    Write-Host "  ❌ Không tải được Sysmon: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  → Tải thủ công từ: https://learn.microsoft.com/en-us/sysinternals/downloads/sysmon" -ForegroundColor Yellow
    exit 1
}

# Bước 1.2: Giải nén
Write-Host "  [1.2] Đang giải nén Sysmon ..." -ForegroundColor White
Expand-Archive -Path $SysmonZipPath -DestinationPath $SysmonExtractPath -Force
Write-Host "  ✅ Giải nén thành công" -ForegroundColor Green

# Bước 1.3: Cài đặt Sysmon với cấu hình đồ án
Write-Host "  [1.3] Đang cài đặt Sysmon với cấu hình LOLBins ..." -ForegroundColor White

# Kiểm tra file cấu hình
if (-not (Test-Path $SysmonConfigPath)) {
    Write-Host "  ⚠️ Không tìm thấy $SysmonConfigPath" -ForegroundColor Yellow
    Write-Host "  → Copy file sysmonconfig-datn.xml vào cùng thư mục script hoặc chỉ định -SysmonConfigPath" -ForegroundColor Yellow
    exit 1
}

$SysmonExe = if ([Environment]::Is64BitOperatingSystem) {
    "$SysmonExtractPath\Sysmon64.exe"
} else {
    "$SysmonExtractPath\Sysmon.exe"
}

# Gỡ Sysmon cũ nếu có (chỉ chạy khi service tồn tại để tránh NativeCommandError khi $ErrorActionPreference = "Stop")
if (Get-Service -Name "Sysmon64", "Sysmon" -ErrorAction SilentlyContinue) {
    Write-Host "  → Gỡ Sysmon cũ ..." -ForegroundColor DarkGray
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $SysmonExe -u force 2>&1 | Out-Null
    $ErrorActionPreference = $prevPref
}

# Cài Sysmon mới
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $SysmonExe -accepteula -i $SysmonConfigPath
$sysmonExit = $LASTEXITCODE
$ErrorActionPreference = $prevPref
if ($sysmonExit -eq 0) {
    Write-Host "  ✅ Sysmon đã cài đặt thành công!" -ForegroundColor Green
} else {
    Write-Host "  ❌ Lỗi cài đặt Sysmon (exit code: $LASTEXITCODE)" -ForegroundColor Red
    exit 1
}

# Bước 1.4: Xác minh Sysmon đang chạy
Write-Host "  [1.4] Xác minh Sysmon service ..." -ForegroundColor White
$SysmonService = Get-Service -Name "Sysmon64" -ErrorAction SilentlyContinue
if (-not $SysmonService) {
    $SysmonService = Get-Service -Name "Sysmon" -ErrorAction SilentlyContinue
}
if ($SysmonService -and $SysmonService.Status -eq "Running") {
    Write-Host "  ✅ Sysmon service đang chạy: $($SysmonService.Name)" -ForegroundColor Green
} else {
    Write-Host "  ⚠️ Sysmon service chưa chạy, thử khởi động lại ..." -ForegroundColor Yellow
}

Write-Host ""

# =============================================================================
# PHẦN 2: CÀI ĐẶT WAZUH AGENT
# =============================================================================
Write-Host "[PHẦN 2/2] CÀI ĐẶT WAZUH AGENT" -ForegroundColor Yellow
Write-Host "-" * 40 -ForegroundColor DarkGray

# Bước 2.1: Tải Wazuh Agent
Write-Host "  [2.1] Đang tải Wazuh Agent $WazuhAgentVersion ..." -ForegroundColor White
$WazuhMsiUrl = "https://packages.wazuh.com/4.x/windows/wazuh-agent-${WazuhAgentVersion}-1.msi"
$WazuhMsiPath = "$TempDir\wazuh-agent.msi"

try {
    Invoke-WebRequest -Uri $WazuhMsiUrl -OutFile $WazuhMsiPath -UseBasicParsing
    Write-Host "  ✅ Tải Wazuh Agent thành công" -ForegroundColor Green
} catch {
    Write-Host "  ❌ Không tải được Wazuh Agent: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "  → Tải thủ công từ: https://documentation.wazuh.com/current/installation-guide/wazuh-agent/wazuh-agent-package-windows.html" -ForegroundColor Yellow
    exit 1
}

# Bước 2.2: Cài đặt Wazuh Agent (silent install)
Write-Host "  [2.2] Đang cài đặt Wazuh Agent ..." -ForegroundColor White
$MsiArgs = @(
    "/i", $WazuhMsiPath,
    "/q",
    "WAZUH_MANAGER=$ManagerIP",
    "WAZUH_AGENT_NAME=$AgentName",
    "WAZUH_AGENT_GROUP=$AgentGroup",
    "WAZUH_REGISTRATION_SERVER=$ManagerIP"
)
Start-Process "msiexec.exe" -ArgumentList $MsiArgs -Wait -NoNewWindow
Write-Host "  ✅ Wazuh Agent đã cài đặt" -ForegroundColor Green

# Bước 2.3: Cấu hình thu thập log Sysmon
Write-Host "  [2.3] Cấu hình thu thập log Sysmon trong ossec.conf ..." -ForegroundColor White
$OssecConfPath = "C:\Program Files (x86)\ossec-agent\ossec.conf"

if (Test-Path $OssecConfPath) {
    $OssecContent = Get-Content $OssecConfPath -Raw
    
    # Kiểm tra xem đã có cấu hình Sysmon chưa
    if ($OssecContent -notmatch "Microsoft-Windows-Sysmon/Operational") {
        $SysmonLocalfile = @"

  <!-- === THÊM BỞI SCRIPT SETUP ĐỒ ÁN === -->
  <!-- Sysmon Event Channel (PI 3.1) -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>

  <!-- PowerShell ScriptBlock Logging -->
  <localfile>
    <location>Microsoft-Windows-PowerShell/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
"@
        # Chèn trước </ossec_config>
        $OssecContent = $OssecContent -replace '</ossec_config>', "$SysmonLocalfile`n</ossec_config>"
        Set-Content -Path $OssecConfPath -Value $OssecContent -Encoding UTF8
        Write-Host "  ✅ Đã thêm cấu hình Sysmon vào ossec.conf" -ForegroundColor Green
    } else {
        Write-Host "  ℹ️ Cấu hình Sysmon đã có sẵn trong ossec.conf" -ForegroundColor Cyan
    }
} else {
    Write-Host "  ⚠️ Không tìm thấy $OssecConfPath" -ForegroundColor Yellow
    Write-Host "  → Thêm thủ công theo hướng dẫn trong wazuh-agent-config/ossec-agent-sysmon.conf" -ForegroundColor Yellow
}

# Bước 2.4: Khởi động Wazuh Agent
Write-Host "  [2.4] Khởi động Wazuh Agent service ..." -ForegroundColor White
Start-Service WazuhSvc -ErrorAction SilentlyContinue
Start-Sleep -Seconds 3
$WazuhSvc = Get-Service -Name "WazuhSvc" -ErrorAction SilentlyContinue
if ($WazuhSvc -and $WazuhSvc.Status -eq "Running") {
    Write-Host "  ✅ Wazuh Agent đang chạy!" -ForegroundColor Green
} else {
    Write-Host "  ⚠️ Wazuh Agent chưa chạy. Khởi động thủ công:" -ForegroundColor Yellow
    Write-Host '     Start-Service WazuhSvc' -ForegroundColor DarkGray
}

# =============================================================================
# KẾT QUẢ
# =============================================================================
Write-Host ""
Write-Host "=" * 70 -ForegroundColor Cyan
Write-Host "  CÀI ĐẶT HOÀN TẤT!" -ForegroundColor Green
Write-Host "=" * 70 -ForegroundColor Cyan
Write-Host ""
Write-Host "  Bước xác minh tiếp theo:" -ForegroundColor White
Write-Host "  1. Mở Event Viewer → Applications and Services Logs → Microsoft" -ForegroundColor White
Write-Host "     → Windows → Sysmon → Operational → Xác nhận có event" -ForegroundColor White
Write-Host "  2. Trên máy host, chạy script verify-wazuh-api.ps1 để xem agent đã đăng ký" -ForegroundColor White
Write-Host "  3. Mở Wazuh Dashboard (https://localhost:443) → Agents → Xác nhận agent active" -ForegroundColor White
Write-Host "  4. Chạy: certutil.exe -urlcache -split -f http://<kali_ip>/test.txt C:\Temp\test.txt" -ForegroundColor White
Write-Host "     → Kiểm tra event Sysmon ID 1 xuất hiện trong Wazuh Dashboard" -ForegroundColor White
Write-Host ""

# Dọn dẹp
Write-Host "Dọn dẹp file tạm ..." -ForegroundColor DarkGray
# Giữ lại Sysmon exe để update config sau
# Remove-Item -Path $TempDir -Recurse -Force
Write-Host "  (Giữ lại $TempDir để cập nhật Sysmon config sau)" -ForegroundColor DarkGray
