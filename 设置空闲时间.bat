@echo off
title CS80 设置空闲显示时间
cd /d "%~dp0"
set PY=%~dp0py\python.exe
set CFG=%USERPROFILE%\.cs80_panel\auto_extend.json

echo 当前设置：
"%PY%" -c "import json,os;p=os.path.expanduser('~/.cs80_panel/auto_extend.json');print('idle_clock_s =',json.load(open(p,encoding='utf-8')).get('idle_clock_s'))"
echo.
echo 说明：静置多少秒后副屏自动显示系统时间，动一下鼠标立刻恢复电脑画面。
echo   300 = 5 分钟（默认）；0 = 关闭此功能；例如 120 = 2 分钟。
set /p sec=请输入新的秒数（直接回车取消）: 
if "%sec%"=="" goto :eof
"%PY%" -c "import json,os,sys;p=os.path.expanduser('~/.cs80_panel/auto_extend.json');d=json.load(open(p,encoding='utf-8'));d['idle_clock_s']=int(sys.argv[1]);json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=2);print('已设置 idle_clock_s =',d['idle_clock_s'])" %sec%
echo 新设置会在守护下一轮检测（约 2 秒）自动生效，无需重启。
echo.
pause
