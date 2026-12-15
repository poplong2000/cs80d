#requires -Version 5.1
<#
CS80 一键卸载：移除开机自启 + 停止守护/监听/推帧，保留文件、驱动与用户配置。
#>
param([string]$Root = '')
$ErrorActionPreference = 'Continue'
if (-not $Root) { $Root = Split-Path -Parent $MyInvocation.MyCommand.Path }
$Root = $Root.TrimEnd('\')
$watcher  = Join-Path $Root 'CS80-AutoStart.ps1'

Write-Host '移除开机自启...'
& powershell -NoProfile -ExecutionPolicy Bypass -File "$watcher" -Uninstall 2>&1 | Out-String | Write-Host

Write-Host '停止后台监听(watcher)...'
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -eq 'powershell.exe' -and
    $_.CommandLine -like '*CS80-AutoStart.ps1*' -and
    $_.CommandLine -like '*-Watch*'
} | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Write-Host '停止守护与推帧器...'
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
    ($_.Name -eq 'pythonw.exe' -or $_.Name -eq 'python.exe') -and
    ($_.CommandLine -like '*auto_extend.py*--daemon*' -or $_.CommandLine -like '*cs80_sound.py*')
} | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Write-Host ''
Write-Host '卸载完成。虚拟显示器驱动、配置和本文件夹都保留；需要彻底清理可手动运行 drivers\usbmmidd_v2 下的卸载程序。'
