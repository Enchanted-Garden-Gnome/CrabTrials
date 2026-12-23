# Prints how many seconds ago the mouse or keyboard was last used.
Add-Type @"
using System; using System.Runtime.InteropServices;
public class Idle {
  [StructLayout(LayoutKind.Sequential)] public struct I { public uint Size, Time; }
  [DllImport("user32.dll")] public static extern bool GetLastInputInfo(ref I i);
}
"@
$i = New-Object Idle+I; $i.Size = 8; [void][Idle]::GetLastInputInfo([ref]$i)
[int](([uint32][Environment]::TickCount - $i.Time) / 1000)
