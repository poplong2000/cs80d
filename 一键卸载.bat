@echo off
title CS80 一键卸载
cd /d "%~dp0"

echo ============================================
echo   CS80 便携屏 - 一键卸载
echo   仅移除开机自启和后台进程，不删除驱动和文件
echo ============================================
echo.

net session >nul 2>&1
if %errorlevel% neq 0 (
  echo 需要管理员权限，正在申请提权...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" -Root "%~dp0"
echo.
pause
