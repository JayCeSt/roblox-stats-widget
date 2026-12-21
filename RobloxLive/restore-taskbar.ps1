# Przywraca systemowy pasek zadan Windows po Roblox Live (dziala tez, gdy widget sie wywalil).
# Restores the Windows taskbar after Roblox Live (works even if the widget crashed).
$data = Join-Path $env:APPDATA 'RobloxLive'
# 1. Dzialajacy widget wylacza swoj pasek (jesli dziala).
try {
  $lock = Get-Content (Join-Path $data 'running.json') -Raw | ConvertFrom-Json
  $wc = New-Object System.Net.WebClient
  $wc.Headers.Add('X-Token', [string]$lock.token); $wc.Headers.Add('Content-Type', 'application/json')
  [void]$wc.UploadString("http://localhost:$($lock.port)/bar", '{"on":false}')
} catch {}
# 2. Pokazujemy pasek Windows i przywracamy autoukrywanie sprzed widgetu (domyslnie: zwykly pasek).
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class RLRestoreBar {
  [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint cb; public uint edge; public RECT rc; public IntPtr lParam; }
  [DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint m, ref APPBARDATA d);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int n);
  public static void Run(int state) {
    IntPtr h = FindWindow("Shell_TrayWnd", null);
    if (h != IntPtr.Zero) ShowWindow(h, 5);
    APPBARDATA d = new APPBARDATA(); d.cbSize = Marshal.SizeOf(typeof(APPBARDATA)); d.hWnd = h; d.lParam = (IntPtr)state;
    SHAppBarMessage(10, ref d);
  }
}
'@
$prev = 2
try { $st = Get-Content (Join-Path $data 'taskbar.json') -Raw | ConvertFrom-Json; if ($null -ne $st.prevState) { $prev = [int]$st.prevState } } catch {}
[RLRestoreBar]::Run($prev)
# 3. Widget po ponownym uruchomieniu nie wlaczy juz swojego paska.
try {
  $p = Join-Path $data 'config.json'
  $c = Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json
  $c | Add-Member -NotePropertyName bar -NotePropertyValue $false -Force
  ($c | ConvertTo-Json -Depth 6) | Set-Content -Path $p -Encoding UTF8
} catch {}
try { Remove-Item (Join-Path $data 'taskbar.json') -Force -ErrorAction Stop } catch {}
Write-Host 'Pasek zadan Windows przywrocony. / The Windows taskbar is back.'
Start-Sleep -Seconds 2
