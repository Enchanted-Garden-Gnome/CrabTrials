# Holds keys in the game window by window messages (no real input), as the film script asks for in hold.txt:
# "fire" the left mouse button, "melee" F, "ability" G. Ends with the game.
param([string]$File)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class TK { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t); }
"@
$at = [IntPtr]((300 -shl 16) -bor 640)
function Down($h, $vk) { [void][TK]::PostMessage($h, 0x100, [IntPtr]$vk, [IntPtr](1 + ([TK]::MapVirtualKey($vk, 0) -shl 16))) }
function Up($h, $vk) { [void][TK]::PostMessage($h, 0x101, [IntPtr]$vk, [IntPtr]([int64]0xC0000001 + ([TK]::MapVirtualKey($vk, 0) -shl 16))) }
$n = 0
while ($true) {
  $p = Get-Process CrabChampions-Win64-Shipping -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $p) { break }
  $h = $p.MainWindowHandle
  $keys = if (Test-Path $File) { [string](Get-Content $File -Raw -ErrorAction SilentlyContinue) } else { "" }
  if ($keys -match "fire") { [void][TK]::PostMessage($h, 0x201, [IntPtr]1, $at) }
  if ($keys -match "melee") { Down $h 0x46 }
  if ($keys -match "ability" -and $n % 10 -eq 0) { Down $h 0x47 }
  Start-Sleep -Milliseconds 260
  if ($keys -match "melee") { Up $h 0x46 }
  if ($keys -match "ability" -and $n % 10 -eq 0) { Up $h 0x47 }
  if ($keys -match "fire" -and $n % 6 -eq 5 -or $keys -notmatch "fire") { [void][TK]::PostMessage($h, 0x202, [IntPtr]0, $at) }
  Start-Sleep -Milliseconds 90
  $n++
}
