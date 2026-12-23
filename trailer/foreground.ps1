# Writes "<unix seconds> 1" while the Crab Champions window is in front and "<unix seconds> 0" while another
# window is, every 0.2 s, until the game closes. record.sh blacks out the recording wherever it was 0.
param([string]$Out)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class TRFg { [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); }
"@
$p = Get-Process CrabChampions-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $p) { exit 1 }
$w = [System.IO.StreamWriter]::new($Out)
while (-not $p.HasExited) {
  $front = if ([TRFg]::GetForegroundWindow() -eq $p.MainWindowHandle) { 1 } else { 0 }
  $t = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0
  $w.WriteLine(("{0:F2} {1}" -f $t, $front)); $w.Flush()
  Start-Sleep -Milliseconds 200
  $p.Refresh()
}
$w.Close()
