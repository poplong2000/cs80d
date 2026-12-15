@echo off
title CS80 启动
cd /d "%~dp0"
start "" /min powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0CS80-AutoStart.ps1" -Watch
echo 已启动 CS80 监听（后台）。插上 CS80 后几秒会自动扩展到副屏。
timeout /t 2 >nul
