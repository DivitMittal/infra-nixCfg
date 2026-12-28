# Run in the interactive desktop session. Windows hides a pointer that Lan Mouse
# injects when no physical mouse is attached. Mouse Keys keeps that pointer
# visible. Setting the registry over SSH does not update the session's cursor.
param(
    [Parameter(Mandatory)]
    [bool]$MouseKeys
)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class LanMouseCursor {
    [StructLayout(LayoutKind.Sequential)]
    public struct MouseKeys {
        public uint cbSize, flags, maxSpeed, timeToMaxSpeed, ctrlSpeed;
        public uint reserved1, reserved2;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct CursorInfo {
        public uint cbSize, flags;
        public IntPtr cursor;
        public int x, y;
    }
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(uint action, uint size, ref MouseKeys value, uint update);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool GetCursorInfo(ref CursorInfo value);
}
'@

$settings = New-Object LanMouseCursor+MouseKeys
$settings.cbSize = [Runtime.InteropServices.Marshal]::SizeOf($settings)
if (-not [LanMouseCursor]::SystemParametersInfo(0x0036, $settings.cbSize, [ref]$settings, 0)) {
    throw [ComponentModel.Win32Exception]::new([Runtime.InteropServices.Marshal]::GetLastWin32Error())
}
$previousFlags = $settings.flags
if ($MouseKeys) {
    $settings.flags = $settings.flags -bor 1
} else {
    $settings.flags = $settings.flags -band 0xFFFFFFFE
}
if ($settings.flags -ne $previousFlags) {
    if (-not [LanMouseCursor]::SystemParametersInfo(0x0037, $settings.cbSize, [ref]$settings, 3)) {
        throw [ComponentModel.Win32Exception]::new([Runtime.InteropServices.Marshal]::GetLastWin32Error())
    }
}
$cursor = New-Object LanMouseCursor+CursorInfo
$cursor.cbSize = [Runtime.InteropServices.Marshal]::SizeOf($cursor)
if (-not [LanMouseCursor]::GetCursorInfo([ref]$cursor)) {
    throw [ComponentModel.Win32Exception]::new([Runtime.InteropServices.Marshal]::GetLastWin32Error())
}
$directory = Join-Path $env:LOCALAPPDATA 'lan-mouse'
New-Item -ItemType Directory -Force -Path $directory | Out-Null
$result = [pscustomobject]@{
    mouseKeysEnabled = (($settings.flags -band 1) -ne 0)
    previousFlags = $previousFlags
    flags = $settings.flags
    cursorVisible = (($cursor.flags -band 1) -ne 0)
} | ConvertTo-Json
[IO.File]::WriteAllText((Join-Path $directory 'cursor-state.json'), $result)
$result
