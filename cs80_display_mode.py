#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""List / set / ensure the resolution of the CS80 virtual display (Windows).

Portable version: supports --auto which finds the non-primary display that
supports 800x1280, so it works on any PC regardless of DISPLAY index.

Usage:
  python.exe cs80_display_mode.py --list [device]
  python.exe cs80_display_mode.py --set 800 1280 [device]
  python.exe cs80_display_mode.py --ensure 800 1280 [device]
  python.exe cs80_display_mode.py --auto 800 1280
"""
import ctypes
import sys
from ctypes import wintypes

WCHAR = ctypes.c_wchar


class DEVMODEW(ctypes.Structure):
    _fields_ = [
        ("dmDeviceName", WCHAR * 32),
        ("dmSpecVersion", wintypes.WORD),
        ("dmDriverVersion", wintypes.WORD),
        ("dmSize", wintypes.WORD),
        ("dmDriverExtra", wintypes.WORD),
        ("dmFields", wintypes.DWORD),
        ("dmPositionX", wintypes.LONG),
        ("dmPositionY", wintypes.LONG),
        ("dmDisplayOrientation", wintypes.DWORD),
        ("dmDisplayFixedOutput", wintypes.DWORD),
        ("dmColor", ctypes.c_short),
        ("dmDuplex", ctypes.c_short),
        ("dmYResolution", ctypes.c_short),
        ("dmTTOption", ctypes.c_short),
        ("dmCollate", ctypes.c_short),
        ("dmFormName", WCHAR * 32),
        ("dmLogPixels", wintypes.WORD),
        ("dmBitsPerPel", wintypes.DWORD),
        ("dmPelsWidth", wintypes.DWORD),
        ("dmPelsHeight", wintypes.DWORD),
        ("dmDisplayFlags", wintypes.DWORD),
        ("dmDisplayFrequency", wintypes.DWORD),
        ("dmICMMethod", wintypes.DWORD),
        ("dmICMIntent", wintypes.DWORD),
        ("dmMediaType", wintypes.DWORD),
        ("dmDitherType", wintypes.DWORD),
        ("dmReserved1", wintypes.DWORD),
        ("dmReserved2", wintypes.DWORD),
        ("dmPanningWidth", wintypes.DWORD),
        ("dmPanningHeight", wintypes.DWORD),
    ]


class DISPLAY_DEVICEW(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD),
        ("DeviceName", WCHAR * 32),
        ("DeviceString", WCHAR * 128),
        ("StateFlags", wintypes.DWORD),
        ("DeviceID", WCHAR * 128),
        ("DeviceKey", WCHAR * 128),
    ]


user32 = ctypes.windll.user32
user32.EnumDisplaySettingsExW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD,
                                          ctypes.POINTER(DEVMODEW), wintypes.DWORD]
user32.EnumDisplaySettingsExW.restype = wintypes.BOOL
user32.ChangeDisplaySettingsExW.argtypes = [wintypes.LPCWSTR, ctypes.POINTER(DEVMODEW),
                                            wintypes.HWND, wintypes.DWORD, wintypes.LPVOID]
user32.ChangeDisplaySettingsExW.restype = wintypes.LONG
user32.EnumDisplayDevicesW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD,
                                       ctypes.POINTER(DISPLAY_DEVICEW), wintypes.DWORD]
user32.EnumDisplayDevicesW.restype = wintypes.BOOL

DM_PELSWIDTH = 0x00080000
DM_PELSHEIGHT = 0x00100000
CDS_UPDATEREGISTRY = 0x00000001
DISP_CHANGE_SUCCESSFUL = 0
DISPLAY_DEVICE_PRIMARY_DEVICE = 0x4
DISPLAY_DEVICE_ATTACHED_TO_DESKTOP = 0x1


def new_mode():
    dm = DEVMODEW()
    dm.dmSize = ctypes.sizeof(DEVMODEW)
    return dm


def all_displays():
    """Return [(device_name, is_primary)] for all active displays."""
    out = []
    for i in range(16):
        dd = DISPLAY_DEVICEW()
        dd.cb = ctypes.sizeof(DISPLAY_DEVICEW)
        if not user32.EnumDisplayDevicesW(None, i, ctypes.byref(dd), 0):
            break
        if not (dd.StateFlags & DISPLAY_DEVICE_ATTACHED_TO_DESKTOP):
            continue
        out.append((dd.DeviceName, bool(dd.StateFlags & DISPLAY_DEVICE_PRIMARY_DEVICE)))
    return out


def list_modes(device):
    found = []
    for i in range(500):
        dm = new_mode()
        if not user32.EnumDisplaySettingsExW(device, i, ctypes.byref(dm), 0):
            break
        found.append((dm.dmPelsWidth, dm.dmPelsHeight, dm.dmDisplayFrequency))
    return found


def current_mode(device):
    dm = new_mode()
    if user32.EnumDisplaySettingsExW(device, -1, ctypes.byref(dm), 0):
        return dm.dmPelsWidth, dm.dmPelsHeight, dm.dmDisplayFrequency
    return None


def set_mode(device, width, height):
    modes = list_modes(device)
    if (width, height) not in [(w, h) for w, h, _ in modes]:
        print("MODE_NOT_SUPPORTED %dx%d" % (width, height))
        return 3
    dm = new_mode()
    user32.EnumDisplaySettingsExW(device, -1, ctypes.byref(dm), 0)
    dm.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT
    dm.dmPelsWidth = width
    dm.dmPelsHeight = height
    rc = user32.ChangeDisplaySettingsExW(device, ctypes.byref(dm), None,
                                         CDS_UPDATEREGISTRY, None)
    print("CHANGE_RESULT %d" % rc)
    if rc == DISP_CHANGE_SUCCESSFUL:
        print("NOW %s" % (current_mode(device),))
        return 0
    return 2


def auto_ensure(width, height):
    """Find the non-primary display supporting WxH and make sure it is set."""
    for device, _primary in all_displays():
        cur = current_mode(device)
        if cur and cur[0] == width and cur[1] == height:
            print("ALREADY %dx%d on %s" % (width, height, device))
            return 0
    for device, primary in all_displays():
        if primary:
            continue
        modes = list_modes(device)
        if (width, height) in [(w, h) for w, h, _ in modes]:
            print("TARGET %s" % device)
            return set_mode(device, width, height)
    print("NO_TARGET %dx%d" % (width, height))
    return 4


def main():
    args = sys.argv[1:]
    device = r"\\.\DISPLAY4"
    action = "--list"
    if args and args[0] in ("--list", "--set", "--ensure", "--auto"):
        action = args.pop(0)
    if action == "--auto":
        if len(args) < 2:
            print("USAGE --auto WIDTH HEIGHT")
            return 1
        return auto_ensure(int(args[0]), int(args[1]))
    if args and args[-1].upper().startswith("DISPLAY"):
        device = "\\\\.\\" + args.pop()
    if action == "--list":
        print("DEVICE %s" % device)
        print("CURRENT %s" % (current_mode(device),))
        for w, h, hz in sorted(set(list_modes(device))):
            print("MODE %dx%d @%dHz" % (w, h, hz))
        return 0
    if action in ("--set", "--ensure"):
        if len(args) < 2:
            print("USAGE %s WIDTH HEIGHT [DISPLAYn]" % action)
            return 1
        width, height = int(args[0]), int(args[1])
        if action == "--ensure":
            cur = current_mode(device)
            if cur and cur[0] == width and cur[1] == height:
                print("ALREADY %dx%d" % (width, height))
                return 0
        return set_mode(device, width, height)
    print("USAGE --list|--set|--ensure|--auto")
    return 1


if __name__ == "__main__":
    sys.exit(main())
