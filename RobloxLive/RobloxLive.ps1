# Roblox Live - widget ze statystykami gry Roblox.
# Uruchamia maly serwer tylko na tym komputerze (localhost), ktory pobiera dane z Roblox,
# i pokazuje widget w oknie bez ramki (WebView2, wbudowany w Windows 11).
# Ustawienia: %APPDATA%\RobloxLive\config.json   Log: %APPDATA%\RobloxLive\log.txt

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$data = Join-Path $env:APPDATA 'RobloxLive'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$cfgPath  = Join-Path $data 'config.json'
$wndPath  = Join-Path $data 'window.json'
$lockPath = Join-Path $data 'running.json'
$logPath  = Join-Path $data 'log.txt'
function Log($m) { try { Add-Content -Path $logPath -Value ((Get-Date).ToString('s') + '  ' + $m) -Encoding UTF8 } catch {} }

# Pliki z pobranego zipa maja znacznik "z internetu"; bez zdjecia go .NET nie wczyta bibliotek WebView2.
try { Get-ChildItem -Path $root -Recurse -File | Unblock-File } catch {}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Net.Http
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class RLWin {
  public delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr p);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  public static IntPtr Find(string prefix) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate (IntPtr h, IntPtr p) {
      if (!IsWindowVisible(h)) return true;
      StringBuilder t = new StringBuilder(512); GetWindowText(h, t, 512);
      if (!t.ToString().StartsWith(prefix)) return true;
      found = h; return false;
    }, IntPtr.Zero);
    return found;
  }
}
"@
try { if (-not [RLWin]::SetProcessDpiAwarenessContext([IntPtr](-4))) { [void][RLWin]::SetProcessDPIAware() } } catch { try { [void][RLWin]::SetProcessDPIAware() } catch {} }
$TitlePrefix = 'Roblox Live'

# ---------- juz dziala? pokaz istniejace okno ----------
if (Test-Path $lockPath) {
  try {
    $lock = Get-Content $lockPath -Raw | ConvertFrom-Json
    $c = New-Object System.Net.Http.HttpClient
    $c.Timeout = [TimeSpan]::FromSeconds(2)
    $c.DefaultRequestHeaders.Add('X-Token', $lock.token)
    $r = $c.GetAsync("http://localhost:$($lock.port)/ping").GetAwaiter().GetResult()
    if ($r.IsSuccessStatusCode) {
      $h = [RLWin]::Find($TitlePrefix)
      if ($h -ne [IntPtr]::Zero) { [void][RLWin]::ShowWindow($h, 9); [void][RLWin]::SetForegroundWindow($h); exit }
    }
  } catch {}
}

# ---------- serwer (nieblokujacy, obslugiwany z petli okna) ----------
$token = [guid]::NewGuid().ToString('N')
$listener = $null; $port = 0
foreach ($p in 47613..47640) {
  try {
    $l = New-Object System.Net.HttpListener
    $l.Prefixes.Add("http://localhost:$p/")
    $l.Start(); $listener = $l; $port = $p; break
  } catch { }
}
if (-not $listener) {
  [System.Windows.Forms.MessageBox]::Show('Nie udało się uruchomić Roblox Live: porty 47613-47640 są zajęte.', 'Roblox Live') | Out-Null
  exit 1
}
@{ port = $port; token = $token } | ConvertTo-Json | Set-Content -Path $lockPath -Encoding UTF8
Log "start port=$port"

$http = New-Object System.Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(25)
$http.DefaultRequestHeaders.UserAgent.ParseAdd('RobloxLive/1.2')
$allowedHosts = @('apis.roblox.com', 'games.roblox.com', 'thumbnails.roblox.com')
$script:pending = New-Object System.Collections.ArrayList
$script:ctxTask = $listener.GetContextAsync()
$script:lastReq = Get-Date
$script:form = $null

function Read-Json($path) {
  if (Test-Path $path) { try { return (Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json) } catch {} }
  return $null
}
function Send($ctx, [int]$status, [string]$type, [byte[]]$bytes) {
  try {
    $res = $ctx.Response
    $res.StatusCode = $status
    $res.ContentType = $type
    $res.Headers.Add('Cache-Control', 'no-store')
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.OutputStream.Close()
  } catch { Log ("send failed: " + $_.Exception.Message) }
}
function SendJson($ctx, $obj, [int]$status = 200) {
  $json = if ($obj -is [string]) { $obj } else { $obj | ConvertTo-Json -Compress -Depth 6 }
  Send $ctx $status 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
}

function Start-Proxy($ctx, $req) {
  $u = $null
  if (-not [Uri]::TryCreate([string]$req.url, [UriKind]::Absolute, [ref]$u)) { SendJson $ctx @{ status = 0; error = 'Zły adres' }; return }
  $hostOk = ($allowedHosts -contains $u.Host) -or $u.Host.EndsWith('.rbxcdn.com')
  if ($u.Scheme -ne 'https' -or -not $hostOk) { SendJson $ctx @{ status = 0; error = 'Ten adres nie jest dozwolony' }; return }
  $method = if ($req.method -eq 'POST') { [System.Net.Http.HttpMethod]::Post } else { [System.Net.Http.HttpMethod]::Get }
  $msg = New-Object System.Net.Http.HttpRequestMessage($method, $u)
  if ($req.body) { $msg.Content = New-Object System.Net.Http.StringContent([string]$req.body, [Text.Encoding]::UTF8, 'application/json') }
  if ($req.auth -and $u.Host -eq 'apis.roblox.com') {
    $cfg = Read-Json $cfgPath
    if ($cfg -and $cfg.apiKey) { [void]$msg.Headers.TryAddWithoutValidation('x-api-key', [string]$cfg.apiKey) }
  }
  [void]$script:pending.Add(@{ ctx = $ctx; task = $http.SendAsync($msg); binary = [bool]$req.binary })
}
function Finish-Proxy($p) {
  if ($p.task.IsFaulted -or $p.task.IsCanceled) {
    $err = 'Brak połączenia z Roblox'
    if ($p.task.Exception) { $err = $p.task.Exception.GetBaseException().Message }
    SendJson $p.ctx @{ status = 0; error = $err }; return
  }
  $resp = $p.task.Result
  $bytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
  $type = ''
  if ($resp.Content.Headers.ContentType) { $type = [string]$resp.Content.Headers.ContentType.MediaType }
  if ($p.binary) { SendJson $p.ctx @{ status = [int]$resp.StatusCode; type = $type; b64 = [Convert]::ToBase64String($bytes) }; return }
  SendJson $p.ctx @{ status = [int]$resp.StatusCode; text = [Text.Encoding]::UTF8.GetString($bytes) }
}

$histDir = Join-Path $data 'history'
New-Item -ItemType Directory -Force -Path $histDir | Out-Null
$script:pruned = @{}
function Prune-History([string]$file) {
  # trzymamy 35 dni historii, starsze wiersze usuwamy
  try {
    if (-not (Test-Path $file)) { return }
    $cut = [int64]([DateTimeOffset]::UtcNow.AddDays(-35).ToUnixTimeMilliseconds())
    $all = [IO.File]::ReadAllLines($file)
    $keep = @($all | Where-Object { $t = 0L; [int64]::TryParse(($_.Split(',')[0]), [ref]$t) -and $t -ge $cut })
    if ($keep.Count -lt $all.Count) { [IO.File]::WriteAllText($file, (($keep -join "`n") + "`n")) }
  } catch { Log ("prune: " + $_.Exception.Message) }
}

$startupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Roblox Live.lnk'
function New-Shortcut([string]$path) {
  $ws = New-Object -ComObject WScript.Shell
  $s = $ws.CreateShortcut($path)
  $s.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $s.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $root 'RobloxLive.ps1') + '"'
  $s.WorkingDirectory = $root
  $s.WindowStyle = 7
  $ico = Join-Path $root 'RobloxLive.ico'
  if (Test-Path $ico) { $s.IconLocation = $ico }
  $s.Description = 'Roblox Live'
  $s.Save()
}
function Set-Pin([bool]$on) {
  if ($script:form) { $script:form.TopMost = $on; Save-Window; return }
  $h = [RLWin]::Find($TitlePrefix)                      # tryb zapasowy (okno Edge)
  if ($h -ne [IntPtr]::Zero) { $after = if ($on) { [IntPtr](-1) } else { [IntPtr](-2) }; [void][RLWin]::SetWindowPos($h, $after, 0, 0, 0, 0, 0x0013) }
}

function Handle($ctx) {
  $req = $ctx.Request
  $path = $req.Url.AbsolutePath
  if ($req.HttpMethod -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
    Send $ctx 200 'text/html; charset=utf-8' ([IO.File]::ReadAllBytes((Join-Path $root 'index.html'))); return
  }
  if ($req.Headers['X-Token'] -ne $token) { SendJson $ctx @{ error = 'forbidden' } 403; return }
  $body = $null
  if ($req.HasEntityBody) {
    $sr = New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)
    $raw = $sr.ReadToEnd(); $sr.Close()
    if ($raw) { $body = $raw | ConvertFrom-Json }
  }
  switch ($path) {
    '/ping'   { SendJson $ctx @{ ok = $true } }
    '/proxy'  { Start-Proxy $ctx $body }
    '/config' {
      if ($req.HttpMethod -eq 'POST') {
        ($body | ConvertTo-Json -Depth 6) | Set-Content -Path $cfgPath -Encoding UTF8
        SendJson $ctx @{ ok = $true }
      } else {
        $c = if (Test-Path $cfgPath) { Get-Content $cfgPath -Raw -Encoding UTF8 } else { '{}' }
        SendJson $ctx ([string]$c)
      }
    }
    '/history' {
      $u = if ($req.HttpMethod -eq 'POST') { [string]$body.u } else { [string]$req.QueryString['u'] }
      if ($u -notmatch '^\d{1,20}$') { SendJson $ctx @{ error = 'bad universe' } 400; return }
      $file = Join-Path $histDir "$u.csv"
      if ($req.HttpMethod -eq 'POST') {
        $lines = foreach ($r in @($body.rows)) {
          (@($r) | Select-Object -First 6 | ForEach-Object { if ($null -eq $_) { '' } else { [string][int64]$_ } }) -join ','
        }
        if ($lines) { [IO.File]::AppendAllText($file, (($lines -join "`n") + "`n")) }
        if (-not $script:pruned.ContainsKey($u)) { $script:pruned[$u] = $true; Prune-History $file }
        SendJson $ctx @{ ok = $true }
      } else {
        $since = 0L; [void][int64]::TryParse([string]$req.QueryString['since'], [ref]$since)
        $sb = New-Object Text.StringBuilder
        [void]$sb.Append('{"rows":[')
        $first = $true
        if (Test-Path $file) {
          foreach ($line in [IO.File]::ReadAllLines($file)) {
            $c = $line.Split(',')
            if ($c.Length -lt 2) { continue }
            $t = 0L; if (-not [int64]::TryParse($c[0], [ref]$t) -or $t -lt $since) { continue }
            $vals = foreach ($x in $c) { if ($x -match '^-?\d+$') { $x } else { 'null' } }
            if (-not $first) { [void]$sb.Append(',') }
            [void]$sb.Append('[' + ($vals -join ',') + ']'); $first = $false
          }
        }
        [void]$sb.Append(']}')
        SendJson $ctx $sb.ToString()
      }
    }
    '/state'  { SendJson $ctx @{ autostart = (Test-Path $startupLnk); host = $(if ($script:form) { 'wv2' } else { 'edge' }) } }
    '/window' { Set-Pin ([bool]$body.top); SendJson $ctx @{ ok = $true } }
    '/autostart' {
      if ($body.on) { New-Shortcut $startupLnk } elseif (Test-Path $startupLnk) { Remove-Item $startupLnk -Force }
      SendJson $ctx @{ autostart = (Test-Path $startupLnk) }
    }
    '/shortcut' {
      New-Shortcut (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Roblox Live.lnk')
      New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs')) 'Roblox Live.lnk')
      SendJson $ctx @{ ok = $true }
    }
    default { SendJson $ctx @{ error = 'not found' } 404 }
  }
}

function Pump-Server {
  for ($i = 0; $i -lt 8 -and $script:ctxTask.IsCompleted; $i++) {
    if ($script:ctxTask.IsFaulted) { $script:ctxTask = $listener.GetContextAsync(); continue }
    $ctx = $script:ctxTask.Result
    $script:ctxTask = $listener.GetContextAsync()
    $script:lastReq = Get-Date
    try { Handle $ctx } catch {
      Log ("error " + $ctx.Request.Url.AbsolutePath + ": " + $_.Exception.Message)
      SendJson $ctx @{ status = 0; error = $_.Exception.Message } 500
    }
  }
  if ($script:pending.Count) {
    foreach ($p in @($script:pending)) {
      if ($p.task.IsCompleted) {
        $script:pending.Remove($p)
        try { Finish-Proxy $p } catch { Log ("proxy: " + $_.Exception.Message); SendJson $p.ctx @{ status = 0; error = $_.Exception.Message } }
      }
    }
  }
}

function Stop-All {
  Log 'stop'
  try { $listener.Stop() } catch {}
  try { Remove-Item $lockPath -Force } catch {}
}

$url = "http://localhost:$port/?t=$token"

# ---------- okno bez ramki z WebView2 ----------
function Save-Window {
  if (-not $script:form -or $script:form.WindowState -ne 'Normal') { return }
  $b = $script:form.Bounds
  try { @{ x = $b.X; y = $b.Y; w = $b.Width; h = $b.Height; top = $script:form.TopMost } | ConvertTo-Json | Set-Content -Path $wndPath -Encoding UTF8 } catch {}
}

function Start-WebView2Window {
  $arch = [string][System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture
  $sub = switch ($arch) { 'Arm64' { 'win-arm64' } 'X86' { 'win-x86' } default { 'win-x64' } }
  $loaderDir = Join-Path $root ('wv2\' + $sub)
  Add-Type -Path (Join-Path $root 'wv2\Microsoft.Web.WebView2.Core.dll')
  Add-Type -Path (Join-Path $root 'wv2\Microsoft.Web.WebView2.WinForms.dll')
  [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::SetLoaderDllFolderPath($loaderDir)
  $ver = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString($null)
  if (-not $ver) { throw 'Brak WebView2 Runtime' }
  Log "webview2 runtime $ver"

  $scale = 1.0
  try { $scale = [RLWin]::GetDpiForSystem() / 96.0 } catch {}
  $form = New-Object System.Windows.Forms.Form
  $form.Text = 'Roblox Live'
  $form.FormBorderStyle = 'None'
  $form.StartPosition = 'Manual'
  $form.BackColor = [System.Drawing.Color]::FromArgb(11, 12, 18)
  $form.MinimumSize = New-Object System.Drawing.Size([int](260 * $scale), [int](200 * $scale))
  $ico = Join-Path $root 'RobloxLive.ico'
  if (Test-Path $ico) { $form.Icon = New-Object System.Drawing.Icon($ico) }
  $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  $w = [int](380 * $scale); $h = [int](720 * $scale)
  $bounds = New-Object System.Drawing.Rectangle(($wa.Right - $w - [int](20 * $scale)), ($wa.Top + [int](20 * $scale)), $w, [Math]::Min($h, $wa.Height - [int](40 * $scale)))
  $saved = Read-Json $wndPath
  if ($saved -and $saved.w -gt 100 -and $saved.h -gt 100) {
    $r = New-Object System.Drawing.Rectangle([int]$saved.x, [int]$saved.y, [int]$saved.w, [int]$saved.h)
    foreach ($s in [System.Windows.Forms.Screen]::AllScreens) { if ($s.WorkingArea.IntersectsWith($r)) { $bounds = $r; break } }
    $form.TopMost = [bool]$saved.top
  }
  $form.Bounds = $bounds
  $script:form = $form

  $wv = New-Object Microsoft.Web.WebView2.WinForms.WebView2
  $props = New-Object Microsoft.Web.WebView2.WinForms.CoreWebView2CreationProperties
  $props.UserDataFolder = Join-Path $data 'wv2'
  $wv.CreationProperties = $props
  $wv.DefaultBackgroundColor = [System.Drawing.Color]::FromArgb(255, 11, 12, 18)
  $wv.Dock = 'Fill'
  $form.Controls.Add($wv)
  $script:wv = $wv

  $wv.add_CoreWebView2InitializationCompleted({
    param($s, $e)
    if (-not $e.IsSuccess) { Log ("webview2 init failed: " + $e.InitializationException.Message); $script:wvFailed = $true; $script:form.Close(); return }
    $st = $script:wv.CoreWebView2.Settings
    $st.AreDefaultContextMenusEnabled = $false
    $st.IsStatusBarEnabled = $false
    $st.IsZoomControlEnabled = $false
    $st.AreBrowserAcceleratorKeysEnabled = $false
    $script:nativeDrag = $false
    try { $st.IsNonClientRegionSupportEnabled = $true; $script:nativeDrag = $true } catch { Log 'no native drag region; using JS drag' }
    $script:wv.CoreWebView2.add_DocumentTitleChanged({ try { $script:form.Text = $script:wv.CoreWebView2.DocumentTitle } catch {} })
    $script:wv.CoreWebView2.add_NewWindowRequested({ param($s2, $e2) $e2.Handled = $true; if ($e2.Uri -like 'https://*') { Start-Process $e2.Uri } })
    $script:wv.CoreWebView2.Navigate($url)
  })
  $wv.add_WebMessageReceived({
    param($s, $e)
    try {
      $m = $e.TryGetWebMessageAsString() | ConvertFrom-Json
      $f = $script:form
      switch ([string]$m.cmd) {
        'hello' { $script:wv.CoreWebView2.PostWebMessageAsJson((@{ host = 'wv2'; pinned = $f.TopMost; nativeDrag = [bool]$script:nativeDrag } | ConvertTo-Json -Compress)) }
        'begin' { $script:startB = $f.Bounds }
        'move'  { if (-not $script:startB) { return }; $f.Location = New-Object System.Drawing.Point(($script:startB.X + [int]$m.dx), ($script:startB.Y + [int]$m.dy)) }
        'resize' {
          if (-not $script:startB) { return }
          $b = $script:startB; $x = $b.X; $y = $b.Y; $ww = $b.Width; $hh = $b.Height
          $dx = [int]$m.dx; $dy = [int]$m.dy; $edge = [string]$m.edge
          $minW = $f.MinimumSize.Width; $minH = $f.MinimumSize.Height
          if ($edge.Contains('r')) { $ww = [Math]::Max($minW, $b.Width + $dx) }
          if ($edge.Contains('b')) { $hh = [Math]::Max($minH, $b.Height + $dy) }
          if ($edge.Contains('l')) { $ww = [Math]::Max($minW, $b.Width - $dx); $x = $b.Right - $ww }
          if ($edge.Contains('t')) { $hh = [Math]::Max($minH, $b.Height - $dy); $y = $b.Bottom - $hh }
          $f.Bounds = New-Object System.Drawing.Rectangle($x, $y, $ww, $hh)
        }
        'end'   { Save-Window }
        'pin'   { Set-Pin ([bool]$m.on); $script:wv.CoreWebView2.PostWebMessageAsJson((@{ pinned = $f.TopMost } | ConvertTo-Json -Compress)) }
        'min'   { $f.WindowState = 'Minimized' }
        'close' { $f.Close() }
      }
    } catch { Log ("message: " + $_.Exception.Message) }
  })
  $form.add_HandleCreated({
    $hw = $script:form.Handle
    $v = 2; [void][RLWin]::DwmSetWindowAttribute($hw, 33, [ref]$v, 4)          # zaokraglone rogi
    $c = 0x00403A36; [void][RLWin]::DwmSetWindowAttribute($hw, 34, [ref]$c, 4)  # delikatna ramka DWM
    $style = [RLWin]::GetWindowLong($hw, -16)
    [void][RLWin]::SetWindowLong($hw, -16, ($style -bor 0x00020000 -bor 0x00080000)) # minimalizacja z paska zadan
  })
  $form.add_Shown({ [void]$script:wv.EnsureCoreWebView2Async($null) })
  $form.add_FormClosing({ Save-Window })
  $form.add_LocationChanged({ $script:dirty = Get-Date })
  $form.add_SizeChanged({ $script:dirty = Get-Date })
  $script:dirty = $null

  $timer = New-Object System.Windows.Forms.Timer
  $timer.Interval = 15
  $timer.add_Tick({
    try { Pump-Server } catch { Log ("pump: " + $_.Exception.Message) }
    if ($script:dirty -and ((Get-Date) - $script:dirty).TotalSeconds -gt 1) { $script:dirty = $null; Save-Window }
  })
  $timer.Start()
  $script:wvFailed = $false
  [System.Windows.Forms.Application]::Run($form)
  $timer.Stop()
  if ($script:wvFailed) { throw 'WebView2 nie wystartowal' }
}

# ---------- zapas: okno Edge, gdyby WebView2 nie ruszyl ----------
function Start-EdgeWindow {
  $edge = $null
  foreach ($cand in @(
      (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
      (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
      (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe'))) {
    if ($cand -and (Test-Path $cand)) { $edge = $cand; break }
  }
  if ($edge) {
    Start-Process -FilePath $edge -ArgumentList @("--app=$url", "--user-data-dir=`"$(Join-Path $data 'edge')`"", '--window-size=390,740', '--no-first-run', '--no-default-browser-check')
  } else { Start-Process $url }
  $started = Get-Date; $lastSeen = $null; $lastCheck = [datetime]::MinValue
  while ($true) {
    Pump-Server
    Start-Sleep -Milliseconds 40
    $now = Get-Date
    if (($now - $lastCheck).TotalSeconds -ge 1) {
      $lastCheck = $now
      if ([RLWin]::Find($TitlePrefix) -ne [IntPtr]::Zero) { $lastSeen = $now }
    }
    if ($lastSeen) {
      if (($now - $lastSeen).TotalSeconds -gt 8 -and ($now - $script:lastReq).TotalSeconds -gt 8) { break }
    } elseif (($now - $started).TotalSeconds -gt 120 -and ($now - $script:lastReq).TotalSeconds -gt 120) { break }
  }
}

try {
  try { Start-WebView2Window }
  catch {
    Log ("webview2 unavailable, using Edge: " + $_.Exception.Message)
    $script:form = $null
    Start-EdgeWindow
  }
} finally { Stop-All }
