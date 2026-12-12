#requires -Version 5.1
<#
CS80-AutoStart.ps1  (portable copy — lives inside the CS80D folder)
Detect CS80 (VID_2C7C&PID_0901) plug-in and keep exactly one extended-desktop
daemon running. All paths are derived from this script's own location, so the
whole CS80D folder can be copied anywhere (drive letter / path independent).

Usage:
  .\CS80-AutoStart.ps1 -Once        # check once, start daemon if CS80 present
  .\CS80-AutoStart.ps1 -Watch       # keep polling (used by logon autostart)
  .\CS80-AutoStart.ps1 -Status      # print current state and recent log lines
  .\CS80-AutoStart.ps1 -Install     # install logon autostart (no admin)
  .\CS80-AutoStart.ps1 -Uninstall   # remove logon autostart
#>
[CmdletBinding(DefaultParameterSetName = 'Once')]
param(
    [Parameter(ParameterSetName = 'Once')][switch]$Once,
    [Parameter(ParameterSetName = 'Watch')][switch]$Watch,
    [Parameter(ParameterSetName = 'Status')][switch]$Status,
    [Parameter(ParameterSetName = 'Install')][switch]$Install,
    [Parameter(ParameterSetName = 'Uninstall')][switch]$Uninstall,
    [ValidateRange(1, 60)][int]$IntervalSeconds = 3
)

$ErrorActionPreference = 'Stop'

# --- PORTABLE ROOT: everything is relative to where this script actually lives ---
$ScriptPath  = $MyInvocation.MyCommand.Path
$ScriptDir   = Split-Path -Parent $ScriptPath
$Root        = $ScriptDir
$PyW         = Join-Path $Root 'py\pythonw.exe'
$Py          = Join-Path $Root 'py\python.exe'
$Ext         = Join-Path $Root 'auto_extend.py'
$StateDir    = Join-Path $env:USERPROFILE '.cs80_panel'
$Log         = Join-Path $StateDir 'cs80_autostart.log'
$StartupFile = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\CS80-Auto-Extend.cmd'
$BackupFile  = Join-Path $StateDir 'CS80-Auto-Extend.cmd.bak_autostart'
$Helper      = Join-Path $Root 'cs80_display_mode.py'
$DeviceId    = 'VID_2C7C&PID_0901'
$VirtWidth   = 800
$VirtHeight  = 1280

function Write-AutostartLog {
    param([string]$Message)
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-Host $line
    try {
        if (-not (Test-Path $StateDir)) { New-Item -ItemType Directory -Path $StateDir -Force | Out-Null }
        Add-Content -Path $Log -Value $line -Encoding UTF8
    } catch { }
}

function Test-CS80Present {
    $devices = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
                 Where-Object { $_.InstanceId -like "*$DeviceId*" })
    return ($devices.Count -gt 0)
}

function Get-DaemonPids {
    return @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object {
            ($_.Name -eq 'pythonw.exe' -or $_.Name -eq 'python.exe') -and
            $_.CommandLine -like '*auto_extend.py*--daemon*'
        } | Select-Object -ExpandProperty ProcessId)
}

function Get-WatcherPids {
    return @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -eq 'powershell.exe' -and
            $_.CommandLine -like '*CS80-AutoStart.ps1*' -and
            $_.CommandLine -like '*-Watch*'
        } | Select-Object -ExpandProperty ProcessId)
}

function Remove-ExtraDaemons {
    $pids = Get-DaemonPids
    if ($pids.Count -le 1) { return }
    Write-AutostartLog ("Multiple daemons: {0}; keeping PID={1}" -f ($pids -join ','), $pids[0])
    for ($i = 1; $i -lt $pids.Count; $i++) {
        Stop-Process -Id $pids[$i] -Force -ErrorAction SilentlyContinue
        Write-AutostartLog ("Stopped duplicate daemon PID={0}" -f $pids[$i])
    }
}

function Ensure-VirtualResolution {
    if (-not (Test-Path $Helper) -or -not (Test-Path $Py)) { return }
    $output = & $Py $Helper --auto $VirtWidth $VirtHeight 2>&1 | Out-String
    if ($output -match 'CHANGE_RESULT 0|ALREADY|NO_TARGET') {
        Write-AutostartLog ("Virtual display {0}x{1} OK" -f $VirtWidth, $VirtHeight)
    } else {
        Write-AutostartLog ("Virtual display check: {0}" -f $output.Trim())
    }
}

function Start-DaemonIfNeeded {
    Remove-ExtraDaemons
    $pids = Get-DaemonPids
    if ($pids.Count -ge 1) { return $false }
    if (-not (Test-Path $PyW) -or -not (Test-Path $Ext)) {
        Write-AutostartLog 'Missing pythonw.exe or auto_extend.py; cannot start daemon'
        return $false
    }
    Start-Process -FilePath $PyW `
                  -ArgumentList ('"{0}" --daemon' -f $Ext) `
                  -WorkingDirectory $Root `
                  -WindowStyle Hidden | Out-Null
    Start-Sleep -Milliseconds 900
    $after = Get-DaemonPids
    if ($after.Count -ge 1) {
        Write-AutostartLog ("Daemon started PID={0}" -f $after[0])
        return $true
    }
    Write-AutostartLog 'Daemon exited immediately after start; check auto_extend.log'
    return $false
}

function Show-Status {
    Write-Host ('CS80 present      : {0}' -f (Test-CS80Present))
    Write-Host ('Daemon PID(s)     : {0}' -f ((Get-DaemonPids) -join ','))
    Write-Host ('Watcher PID(s)    : {0}' -f ((Get-WatcherPids) -join ','))
    Write-Host ('Autostart installed: {0}' -f (Test-Path $StartupFile))
    Write-Host ('Package root      : {0}' -f $Root)
    Write-Host ('Script            : {0}' -f $ScriptPath)
    Write-Host ('Log               : {0}' -f $Log)
    Write-Host '--- recent autostart log ---'
    if (Test-Path $Log) { Get-Content $Log -Encoding UTF8 -Tail 8 }
}

switch ($PSCmdlet.ParameterSetName) {
    'Install' {
        if (-not (Test-Path $ScriptPath)) { throw "Script path not found: $ScriptPath" }
        if (-not (Test-Path $Ext)) { throw "auto_extend.py not found in: $Root" }

        if (Test-Path $StartupFile) {
            if (-not (Test-Path $BackupFile)) {
                Copy-Item -Path $StartupFile -Destination $BackupFile -Force
                Write-AutostartLog "Backed up original autostart to $BackupFile"
            } else {
                Write-AutostartLog 'Backup already exists; keeping original copy'
            }
        }

        $cmd  = '@echo off' + [Environment]::NewLine
        $cmd += 'start "" /min powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Watch' -f $ScriptPath
        $cmd += [Environment]::NewLine
        Set-Content -Path $StartupFile -Value $cmd -Encoding ASCII

        $written = Get-Content $StartupFile -Raw -Encoding ASCII
        if ($written -like '*-Watch*' -and $written -like "*$ScriptPath*") {
            Write-AutostartLog ("Installed logon autostart OK: {0}" -f $StartupFile)
        } else {
            throw "Autostart verification failed for $StartupFile"
        }
        if (Test-CS80Present) { Start-DaemonIfNeeded | Out-Null }
    }
    'Uninstall' {
        if (Test-Path $BackupFile) {
            Copy-Item -Path $BackupFile -Destination $StartupFile -Force
            Write-AutostartLog 'Restored original autostart from backup'
        } elseif (Test-Path $StartupFile) {
            Remove-Item -Path $StartupFile -Force
            Write-AutostartLog 'Removed autostart (no backup found)'
        } else {
            Write-AutostartLog 'Autostart was not installed'
        }
        $watchers = Get-WatcherPids
        if ($watchers.Count -gt 0) {
            foreach ($wpid in $watchers) { Stop-Process -Id $wpid -Force -ErrorAction SilentlyContinue }
            Write-AutostartLog ("Stopped watcher PID(s): {0}" -f ($watchers -join ','))
        }
    }
    'Status' {
        Show-Status
    }
    'Once' {
        if (Test-CS80Present) {
            Write-AutostartLog 'CS80 detected'
            Ensure-VirtualResolution
            Start-DaemonIfNeeded | Out-Null
        } else {
            Write-AutostartLog 'CS80 not present; nothing to start'
        }
    }
    'Watch' {
        $watchers = Get-WatcherPids
        if ($watchers.Count -gt 1) {
            Write-AutostartLog ("Another watcher already running: {0}; exiting" -f ($watchers -join ','))
            return
        }
        Write-AutostartLog ("Watch mode started; interval={0}s" -f $IntervalSeconds)
        $lastState = $null
        while ($true) {
            try {
                $present = Test-CS80Present
                if ($present -ne $lastState) {
                    Write-AutostartLog ("CS80 state changed to: {0}" -f $present)
                    $lastState = $present
                }
                if ($present) {
                    Ensure-VirtualResolution
                    Start-DaemonIfNeeded | Out-Null
                }
                Start-Sleep -Seconds $IntervalSeconds
            } catch {
                Write-AutostartLog ("Watch loop error: {0}" -f $_.Exception.Message)
                Start-Sleep -Seconds $IntervalSeconds
            }
        }
    }
}
