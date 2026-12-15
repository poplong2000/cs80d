@echo off
title CS80 状态
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0CS80-AutoStart.ps1" -Status
echo.
echo --- 守护/推帧器进程 ---
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ($_.Name -eq 'pythonw.exe' -or $_.Name -eq 'python.exe') -and ($_.CommandLine -like '*auto_extend.py*' -or $_.CommandLine -like '*cs80_sound.py*') } | Select-Object ProcessId,CommandLine | Format-List"
echo.
echo --- 最近推帧日志 ---
powershell -NoProfile -Command "$p=Join-Path $env:USERPROFILE '.cs80_panel\cs80_sound.log'; if(Test-Path $p){ Get-Content $p -Tail 6 -Encoding UTF8 }"
echo.
pause
