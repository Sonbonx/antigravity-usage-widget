# Antigravity Usage Widget - One-Step Windows Installer
# Default: Korean UI | Use `-eng` for English UI
# Example: powershell -ExecutionPolicy Bypass -File .\install.ps1 -eng

param(
    [switch]$eng
)

$ErrorActionPreference = "Stop"

$lang = if ($eng) { "en" } else { "ko" }
$sourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:LOCALAPPDATA "agy-usage-widget"
$stateFile = Join-Path $installDir "state.json"
$startupDir = [Environment]::GetFolderPath("Startup")
$shortcutPath = Join-Path $startupDir "Antigravity Usage Widget.lnk"
$agyExe = Join-Path $env:LOCALAPPDATA "agy\bin\agy.exe"

Write-Host ""
if ($eng) {
    Write-Host "=== Antigravity Usage Widget Installer (English) ===" -ForegroundColor Cyan
} else {
    Write-Host "=== Antigravity Usage Widget 설치 (한국어) ===" -ForegroundColor Cyan
}

# 1. Check official agy CLI
$agyCmd = Get-Command agy -ErrorAction SilentlyContinue
if (-not (Test-Path $agyExe) -and -not $agyCmd) {
    if ($eng) {
        Write-Host "[1/4] Installing official Antigravity CLI (agy)..." -ForegroundColor Yellow
    } else {
        Write-Host "[1/4] 공식 Antigravity CLI (agy)가 없어 자동 설치합니다..." -ForegroundColor Yellow
    }
    irm https://antigravity.google/cli/install.ps1 | iex
} else {
    if ($eng) {
        Write-Host "[1/4] Official Antigravity CLI (agy) found." -ForegroundColor Green
    } else {
        Write-Host "[1/4] 공식 Antigravity CLI (agy) 확인 완료" -ForegroundColor Green
    }
}

# 2. Stop any existing widget instance
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*-File*AgyUsageWidget.ps1*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# 3. Copy widget files to %LOCALAPPDATA%\agy-usage-widget
if ($eng) {
    Write-Host "[2/4] Copying files to: $installDir" -ForegroundColor Cyan
} else {
    Write-Host "[2/4] 위젯 파일 복사 중: $installDir" -ForegroundColor Cyan
}
New-Item -ItemType Directory -Path $installDir -Force | Out-Null
Copy-Item -Path (Join-Path $sourceDir "AgyUsageWidget.ps1") -Destination $installDir -Force
Copy-Item -Path (Join-Path $sourceDir "run-widget.vbs") -Destination $installDir -Force

# Save language preference (preserve existing position if upgrading)
$state = [ordered]@{
    OffsetX       = 13.0
    OffsetBottom  = 42.0
    SelectedGroup = 0
    Lang          = $lang
}
if (Test-Path $stateFile) {
    try {
        $prev = Get-Content -Path $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($null -ne $prev.OffsetX) { $state.OffsetX = [double]$prev.OffsetX }
        if ($null -ne $prev.OffsetBottom) { $state.OffsetBottom = [double]$prev.OffsetBottom }
        if ($null -ne $prev.SelectedGroup) { $state.SelectedGroup = [int]$prev.SelectedGroup }
    } catch {}
}
$state | ConvertTo-Json | Set-Content -Path $stateFile -Encoding UTF8

# 4. Register Windows Startup shortcut
if ($eng) {
    Write-Host "[3/4] Registering Windows Startup shortcut..." -ForegroundColor Cyan
} else {
    Write-Host "[3/4] Windows 시작프로그램 등록 중..." -ForegroundColor Cyan
}
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($shortcutPath)
$sc.TargetPath = "$env:WINDIR\System32\wscript.exe"
$sc.Arguments = "`"$(Join-Path $installDir 'run-widget.vbs')`""
$sc.WorkingDirectory = $installDir
$sc.Description = "Antigravity Usage Floating Widget"
$sc.Save()

# 5. Launch widget now (detached via Win32_Process so closing terminal/IDE never kills it)
if ($eng) {
    Write-Host "[4/4] Launching widget..." -ForegroundColor Cyan
} else {
    Write-Host "[4/4] 위젯 실행 중..." -ForegroundColor Cyan
}
$vbsPath = Join-Path $installDir "run-widget.vbs"
$launchCmd = "`"$env:WINDIR\System32\wscript.exe`" `"$vbsPath`""
$res = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $launchCmd }
if ($res.ReturnValue -ne 0) {
    Start-Process -FilePath "$env:WINDIR\System32\wscript.exe" -ArgumentList "`"$vbsPath`""
}

Write-Host ""
if ($eng) {
    Write-Host "Done! Open Antigravity and the widget will appear above the Settings button." -ForegroundColor Green
    Write-Host "To uninstall, run uninstall.ps1." -ForegroundColor DarkGray
} else {
    Write-Host "설치 완료! Antigravity 창이 열려 있으면 왼쪽 하단 Settings 버튼 위에 위젯이 표시됩니다." -ForegroundColor Green
    Write-Host "제거하려면 uninstall.ps1 을 실행하세요." -ForegroundColor DarkGray
}
