# Antigravity Usage Widget - Uninstaller

$ErrorActionPreference = "Stop"

$installDir = Join-Path $env:LOCALAPPDATA "agy-usage-widget"
$startupDir = [Environment]::GetFolderPath("Startup")
$shortcutPath = Join-Path $startupDir "Antigravity Usage Widget.lnk"

Write-Host "=== Antigravity Usage Widget 제거 ===" -ForegroundColor Cyan

# 1. Stop running widget
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*-File*AgyUsageWidget.ps1*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# 2. Remove startup shortcut
if (Test-Path $shortcutPath) {
    Remove-Item -Path $shortcutPath -Force
    Write-Host "- 시작프로그램 바로가기 삭제 완료" -ForegroundColor Green
}

# 3. Remove installed files
if (Test-Path $installDir) {
    Remove-Item -Path $installDir -Recurse -Force
    Write-Host "- 설치 폴더 삭제 완료 ($installDir)" -ForegroundColor Green
}

Write-Host "제거가 완료되었습니다." -ForegroundColor Green
