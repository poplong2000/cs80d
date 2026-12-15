#requires -Version 5.1
<#
CS80 一键安装（由 一键安装.bat 以管理员身份调用）
全部路径来自 $Root 参数 / 脚本自身所在目录；复制到任意电脑任意路径均可运行。
#>
param([string]$Root = '')
$ErrorActionPreference = 'Continue'
if (-not $Root) { $Root = Split-Path -Parent $MyInvocation.MyCommand.Path }
$Root = $Root.TrimEnd('\')
$log = Join-Path $Root 'install.log'
Start-Transcript -Path $log -Force | Out-Null

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
$isAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-Host ("包目录: " + $Root)
Write-Host ("管理员权限: " + $isAdmin)
if (-not $isAdmin) { Write-Host '请以管理员身份运行 一键安装.bat'; Stop-Transcript | Out-Null; exit 1 }

$drv      = Join-Path $Root 'drivers\usbmmidd_v2'
$pyw      = Join-Path $Root 'py\pythonw.exe'
$py       = Join-Path $Root 'py\python.exe'
$ext      = Join-Path $Root 'auto_extend.py'
$helper   = Join-Path $Root 'cs80_display_mode.py'
$watcher  = Join-Path $Root 'CS80-AutoStart.ps1'
$stateDir = Join-Path $env:USERPROFILE '.cs80_panel'
$cfgSrc   = Join-Path $Root 'config\auto_extend.json'
$cfgDst   = Join-Path $stateDir 'auto_extend.json'

function Step([string]$msg) { Write-Host ''; Write-Host ('=== ' + $msg + ' ===') }

# ---------- 0. 基本文件校验 ----------
Step '步骤 0/7：校验便携包完整性'
$missing = @()
foreach ($f in @($pyw,$py,$ext,$helper,$watcher,$cfgSrc,
                 (Join-Path $drv 'deviceinstaller64.exe'),
                 (Join-Path $drv 'usbmmidd.inf'))) {
    if (-not (Test-Path $f)) { $missing += $f }
}
if ($missing.Count -gt 0) {
    Write-Host ('缺失文件（请确认整个 CS80D 文件夹完整复制）：')
    $missing | ForEach-Object { Write-Host ('  ' + $_) }
    Stop-Transcript | Out-Null; exit 1
}
Write-Host '便携包文件完整'

# ---------- 1. 停用官方 QDisplay（会独占数据口）----------
Step '步骤 1/7：停用可能抢占串口的官方 QDisplay 服务'
$svc = Get-Service -Name QDisplayDevice -ErrorAction SilentlyContinue
if ($svc) {
    if ($svc.Status -eq 'Running') { net stop QDisplayDevice | Out-Null }
    sc.exe config QDisplayDevice start= demand | Out-Null
    Write-Host '已停用 QDisplayDevice 并改为手动启动'
} else {
    Write-Host '本机无 QDisplay 服务（新电脑正常现象），跳过'
}

# ---------- 2. 安装 Quectel USB 串口驱动 ----------
Step '步骤 2/7：安装 CS80 USB 串口驱动（Quectel）'
$usbZip = Join-Path $Root 'drivers\quectel-usb-driver.zip'
$usbDir = Join-Path $Root 'drivers\quectel-usb-driver'
if (Test-Path $usbZip) {
    if (-not (Test-Path (Join-Path $usbDir 'setup.exe'))) {
        Expand-Archive -Path $usbZip -DestinationPath $usbDir -Force
    }
    $setup = Join-Path $usbDir 'setup.exe'
    if (Test-Path $setup) {
        Write-Host '运行 Quectel 驱动安装程序（若弹出窗口请一路下一步/完成）...'
        try {
            $p = Start-Process -FilePath $setup -ArgumentList '/s' -PassThru -ErrorAction Stop
            # 最多等 150 秒，防止安装向导卡住导致一键安装无法结束
            try { $p | Wait-Process -Timeout 150 -ErrorAction Stop } catch {
                Write-Host '驱动安装超过 150 秒仍在运行，跳过等待（可在窗口里继续完成）'
            }
            if ($p.HasExited) { Write-Host ('驱动安装程序返回码: ' + $p.ExitCode) }
        } catch {
            Write-Host ('驱动安装程序启动失败: ' + $_.Exception.Message)
            Write-Host '请手动运行 drivers\quectel-usb-driver\setup.exe'
        }
    } else {
        Write-Host '压缩包内未找到 setup.exe，请手动解压安装'
    }
} else {
    Write-Host '未找到 quectel-usb-driver.zip；若设备管理器里 CS80 无 COM 口，请自行安装 Quectel USB 驱动'
}

# ---------- 3. 安装虚拟显示器驱动 ----------
Step '步骤 3/7：安装 800x1280 虚拟显示器驱动 (usbmmidd)'
if (-not (Test-Path (Join-Path $drv 'deviceinstaller64.exe'))) {
    Write-Host ('找不到虚拟显示器驱动: ' + $drv)
} else {
    Push-Location $drv
    try {
        & "$drv\deviceinstaller64.exe" install usbmmidd.inf usbmmidd 2>&1 | Out-String | Write-Host
        Write-Host '虚拟显示器驱动已登记'
    } catch {
        Write-Host ('驱动安装异常: ' + $_.Exception.Message)
    }
    Pop-Location
}

# ---------- 4. 登记 800x1280 分辨率 ----------
Step '步骤 4/7：登记 CS80 原生分辨率 800x1280'
$key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\WUDF\Services\usbmmIdd\Parameters\Monitors'
try {
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    Set-Item -Path $key -Value '800,1280'
    Set-ItemProperty -Path $key -Name '0' -Value '800,1280'
    Set-ItemProperty -Path $key -Name '1' -Value '1280,800'
    Set-ItemProperty -Path $key -Name '2' -Value '1024,768'
    Set-ItemProperty -Path $key -Name '3' -Value '1920,1080'
    Write-Host '已写入 800x1280 等模式'
} catch {
    Write-Host ('写入分辨率失败: ' + $_.Exception.Message)
}

# ---------- 5. 启用虚拟显示器 ----------
Step '步骤 5/7：启用虚拟显示器'
try {
    & "$drv\deviceinstaller64.exe" enableidd 1 2>&1 | Out-String | Write-Host
    Start-Sleep -Seconds 3
    Write-Host 'enableidd 1 已执行'
} catch {
    Write-Host ('enableidd 异常: ' + $_.Exception.Message)
}

# ---------- 6. 写入配置 + 安装开机自启 ----------
Step '步骤 6/7：写入配置并安装开机自启'
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
# 只在用户没有配置时写入默认配置（避免覆盖老用户调好的参数）
if (-not (Test-Path $cfgDst)) {
    Copy-Item -Path $cfgSrc -Destination $cfgDst -Force
    Write-Host ('已写入默认配置: ' + $cfgDst)
} else {
    Write-Host ('已存在用户配置，保留不覆盖: ' + $cfgDst)
}
& powershell -NoProfile -ExecutionPolicy Bypass -File "$watcher" -Install 2>&1 | Out-String | Write-Host

# ---------- 7. 立即启动 ----------
Step '步骤 7/7：立即启动守护并检测 CS80'
& powershell -NoProfile -ExecutionPolicy Bypass -File "$watcher" -Once 2>&1 | Out-String | Write-Host
# 后台常驻 watcher（检测插拔）
Start-Process -FilePath 'powershell.exe' `
    -ArgumentList @('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',("`"$watcher`""),'-Watch') `
    -WindowStyle Hidden | Out-Null
Write-Host '后台监听已启动'

# ---------- 结果 ----------
Write-Host ''
Write-Host '=== 显示器状态 ==='
Add-Type -AssemblyName System.Windows.Forms
$found = $false
foreach ($s in [System.Windows.Forms.Screen]::AllScreens) {
    Write-Host ('  ' + $s.DeviceName + '  ' + $s.Bounds.Width + 'x' + $s.Bounds.Height + '  主屏=' + $s.Primary)
    if ($s.Bounds.Width -eq 800 -and $s.Bounds.Height -eq 1280) { $found = $true }
}
Write-Host ''
if ($found) { Write-Host '✔ 800x1280 虚拟显示器已就绪' }
else { Write-Host '! 暂未看到 800x1280 显示器，请重启电脑后再运行一次 一键安装.bat' }

Write-Host ''
& powershell -NoProfile -ExecutionPolicy Bypass -File "$watcher" -Status 2>&1 | Out-String | Write-Host
Write-Host ('详细日志: ' + $log)
Stop-Transcript | Out-Null
