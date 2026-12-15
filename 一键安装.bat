@echo off
title CS80 一键安装
cd /d "%~dp0"

echo ============================================
echo   CS80 便携屏 - 一键安装
echo   本文件夹：%~dp0
echo ============================================
echo.

rem --- 自动提权到管理员（安装虚拟屏/串口驱动需要）---
net session >nul 2>&1
if %errorlevel% neq 0 (
  echo 需要管理员权限，正在申请提权...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

echo 已获得管理员权限，开始安装...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Root "%~dp0"
echo.
echo ============================================
echo   安装脚本执行完毕。详细日志见下方 install.log
echo ============================================
echo.
pause
