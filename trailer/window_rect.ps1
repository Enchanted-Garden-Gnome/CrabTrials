# Prints the Crab Champions window's client area on screen, in physical pixels: "x y width height".
Add-Type @"
using System; using System.Runtime.InteropServices;
public class TRWin {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
}
"@
[void][TRWin]::SetProcessDPIAware()
$p = Get-Process CrabChampions-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p -or $p.MainWindowHandle -eq 0) { exit 1 }
$r = New-Object TRWin+RECT
[void][TRWin]::GetClientRect($p.MainWindowHandle, [ref]$r)
$pt = New-Object TRWin+POINT
[void][TRWin]::ClientToScreen($p.MainWindowHandle, [ref]$pt)
Write-Output "$($pt.X) $($pt.Y) $($r.R - $r.L) $($r.B - $r.T)"
