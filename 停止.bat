@echo off
title CS80 停止
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" -Root "%~dp0"
echo.
echo 已停止（开机自启也已移除）。需要恢复自启请重新运行 一键安装.bat。
pause
