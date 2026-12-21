# Roblox Live - widget ze statystykami gry Roblox.
# Uruchamia maly serwer tylko na tym komputerze (localhost), ktory pobiera dane z Roblox,
# i pokazuje widget w oknie bez ramki (WebView2, wbudowany w Windows 11).
# Ustawienia: %APPDATA%\RobloxLive\config.json   Log: %APPDATA%\RobloxLive\log.txt
param([switch]$Bg)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

# Bez okna konsoli: jesli Windows otworzyl nam okno (np. Terminal), uruchamiamy sie jeszcze raz
# jako proces bez konsoli i zamykamy ten. Gdyby sie nie udalo, dzialamy dalej jak dawniej.
function Start-NoWindow([string]$exe, [string]$argLine, [string]$dir) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe; $psi.Arguments = $argLine; $psi.WorkingDirectory = $dir
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  [void][System.Diagnostics.Process]::Start($psi)
}
if (-not $Bg) {
  try {
    Start-NoWindow (Join-Path $PSHOME 'powershell.exe') ('-NoProfile -ExecutionPolicy Bypass -File "' + $MyInvocation.MyCommand.Path + '" -Bg') $root
    exit
  } catch {}
}
$data = Join-Path $env:APPDATA 'RobloxLive'
New-Item -ItemType Directory -Force -Path $data | Out-Null
$cfgPath  = Join-Path $data 'config.json'
$wndPath  = Join-Path $data 'window.json'
$lockPath = Join-Path $data 'running.json'
$logPath  = Join-Path $data 'log.txt'
# Jezyk: z ustawien widgetu, a przy "auto" z jezyka Windows (polski albo angielski).
$script:lang = 'pl'
function Set-Lang([string]$v) {
  if ($v -ne 'pl' -and $v -ne 'en') { $v = $(if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'pl') { 'pl' } else { 'en' }) }
  $script:lang = $v
  try { if ($script:extraOk) { [RLSec]::En = ($v -eq 'en') } } catch {}
}
try { $lc = $null; if (Test-Path $cfgPath) { $lc = (Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json).lang }; Set-Lang ([string]$lc) } catch { Set-Lang '' }
function Tx([string]$pl, [string]$en) { if ($script:lang -eq 'en') { return $en } else { return $pl } }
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
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("gdi32.dll")] public static extern IntPtr CreateRoundRectRgn(int x1, int y1, int x2, int y2, int w, int h);
  [DllImport("user32.dll")] public static extern int SetWindowRgn(IntPtr h, IntPtr rgn, bool redraw);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static void MediaKey(byte vk) { keybd_event(vk, 0, 1, UIntPtr.Zero); keybd_event(vk, 0, 3, UIntPtr.Zero); }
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
    $r = $c.GetAsync("http://localhost:$($lock.port)/show").GetAwaiter().GetResult()
    if ($r.IsSuccessStatusCode) { exit }
    $r = $c.GetAsync("http://localhost:$($lock.port)/ping").GetAwaiter().GetResult()   # starsza wersja bez /show
    if ($r.IsSuccessStatusCode) {
      $h = [RLWin]::Find($TitlePrefix)
      if ($h -ne [IntPtr]::Zero) { [void][RLWin]::ShowWindow($h, 9); [void][RLWin]::SetForegroundWindow($h) }
      exit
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
  [System.Windows.Forms.MessageBox]::Show((Tx 'Nie udało się uruchomić Roblox Live: porty 47613-47640 są zajęte.' 'Roblox Live could not start: ports 47613-47640 are in use.'), 'Roblox Live') | Out-Null
  exit 1
}
@{ port = $port; token = $token } | ConvertTo-Json | Set-Content -Path $lockPath -Encoding UTF8
Log "start port=$port"

$http = New-Object System.Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(25)
$AppVersion = '1.11.0'
$http.DefaultRequestHeaders.UserAgent.ParseAdd('RobloxLive/' + $AppVersion)
$allowedHosts = @('apis.roblox.com', 'games.roblox.com', 'thumbnails.roblox.com')
$script:pending = New-Object System.Collections.ArrayList
$script:ctxTask = $listener.GetContextAsync()
$script:lastReq = Get-Date
$script:form = $null

# Klucz API i sekret Discorda trzymamy na dysku zaszyfrowane przez Windows (DPAPI, tylko ten uzytkownik).
Add-Type -AssemblyName System.Security
$secSalt = [Text.Encoding]::UTF8.GetBytes('RobloxLive.v1')
function Protect-Str([string]$t) {
  if (-not $t) { return '' }
  return [Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($t), $secSalt, 'CurrentUser'))
}
function Unprotect-Str([string]$e) {
  if (-not $e) { return '' }
  try { return [Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($e), $secSalt, 'CurrentUser')) } catch { return '' }
}
function Get-ApiKey {
  $c = Read-Json $cfgPath
  if (-not $c) { return '' }
  if ($c.apiKeyEnc) { return (Unprotect-Str ([string]$c.apiKeyEnc)) }
  return [string]$c.apiKey
}
function Save-Config($obj) {
  $key = [string]$obj.apiKey
  $obj | Add-Member -NotePropertyName apiKeyEnc -NotePropertyValue (Protect-Str $key) -Force
  $obj | Add-Member -NotePropertyName apiKey -NotePropertyValue '' -Force
  ($obj | ConvertTo-Json -Depth 6) | Set-Content -Path $cfgPath -Encoding UTF8
}
function Get-ConfigForPage {
  if (-not (Test-Path $cfgPath)) { return '{}' }
  $c = Read-Json $cfgPath
  if (-not $c) { return '{}' }
  if ($c.apiKey -and -not $c.apiKeyEnc) { try { Save-Config $c; $c = Read-Json $cfgPath; Log 'klucz API zaszyfrowany' } catch { Log ('szyfrowanie klucza: ' + $_.Exception.Message) } }
  $key = if ($c.apiKeyEnc) { Unprotect-Str ([string]$c.apiKeyEnc) } else { [string]$c.apiKey }
  $c | Add-Member -NotePropertyName apiKey -NotePropertyValue $key -Force
  $c.PSObject.Properties.Remove('apiKeyEnc')
  return ($c | ConvertTo-Json -Compress -Depth 6)
}

# Powiadomienia (historia powiadomien Windows, tylko odczyt) i rozmowy z Discorda (oficjalne lokalne RPC).
$rlExtraCs = @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.IO.Pipes;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Xml;

public static class RLSec {
  public static bool En;
  public static string L(string pl, string en) { return En ? en : pl; }
  static readonly byte[] Salt = Encoding.UTF8.GetBytes("RobloxLive.v1");
  public static string Protect(string plain) {
    if (string.IsNullOrEmpty(plain)) return "";
    byte[] b = ProtectedData.Protect(Encoding.UTF8.GetBytes(plain), Salt, DataProtectionScope.CurrentUser);
    return Convert.ToBase64String(b);
  }
  public static string Unprotect(string enc) {
    if (string.IsNullOrEmpty(enc)) return "";
    try {
      byte[] b = ProtectedData.Unprotect(Convert.FromBase64String(enc), Salt, DataProtectionScope.CurrentUser);
      return Encoding.UTF8.GetString(b);
    } catch { return ""; }
  }
}

// Reads new toasts from the user's own Windows notification history (read-only).
public static class RLNotif {
  const int SQLITE_OK = 0, SQLITE_ROW = 100, OPEN_READONLY = 1;
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_open_v2", CallingConvention = CallingConvention.StdCall)]
  static extern int Open(byte[] file, out IntPtr db, int flags, IntPtr vfs);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_close_v2", CallingConvention = CallingConvention.StdCall)]
  static extern int Close(IntPtr db);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_busy_timeout", CallingConvention = CallingConvention.StdCall)]
  static extern int BusyTimeout(IntPtr db, int ms);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_prepare_v2", CallingConvention = CallingConvention.StdCall)]
  static extern int Prepare(IntPtr db, byte[] sql, int n, out IntPtr st, IntPtr tail);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_bind_int64", CallingConvention = CallingConvention.StdCall)]
  static extern int BindInt64(IntPtr st, int i, long v);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_step", CallingConvention = CallingConvention.StdCall)]
  static extern int Step(IntPtr st);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_column_int64", CallingConvention = CallingConvention.StdCall)]
  static extern long ColInt64(IntPtr st, int i);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_column_blob", CallingConvention = CallingConvention.StdCall)]
  static extern IntPtr ColBlob(IntPtr st, int i);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_column_bytes", CallingConvention = CallingConvention.StdCall)]
  static extern int ColBytes(IntPtr st, int i);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_finalize", CallingConvention = CallingConvention.StdCall)]
  static extern int Finalize(IntPtr st);
  [DllImport("winsqlite3.dll", EntryPoint = "sqlite3_errmsg", CallingConvention = CallingConvention.StdCall)]
  static extern IntPtr ErrMsg(IntPtr db);

  static long lastId = -1;
  static DateTime lastDb = DateTime.MinValue, lastWal = DateTime.MinValue;
  static string lastErr = "";
  public static string LastError { get { return lastErr; } }

  static string DbPath {
    get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Microsoft\Windows\Notifications\wpndatabase.db"); }
  }
  static byte[] Z(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
  static byte[] Blob(IntPtr st, int i) {
    int n = ColBytes(st, i); IntPtr p = ColBlob(st, i);
    byte[] b = new byte[n > 0 ? n : 0];
    if (n > 0 && p != IntPtr.Zero) Marshal.Copy(p, b, 0, n);
    return b;
  }
  static string Txt(IntPtr st, int i) {
    byte[] b = Blob(st, i);
    if (b.Length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[1] == 0 && b[0] != 0))) return Encoding.Unicode.GetString(b);
    return Encoding.UTF8.GetString(b);
  }

  // Returns a list of new toasts since the last call. The first call only remembers where it is.
  public static List<Dictionary<string, object>> Poll() {
    List<Dictionary<string, object>> res = new List<Dictionary<string, object>>();
    string path = DbPath;
    if (!File.Exists(path)) { lastErr = RLSec.L("brak pliku historii powiadomień", "the notification history file is missing"); return res; }
    DateTime d = File.GetLastWriteTimeUtc(path);
    DateTime w = File.Exists(path + "-wal") ? File.GetLastWriteTimeUtc(path + "-wal") : DateTime.MinValue;
    if (lastId >= 0 && d == lastDb && w == lastWal) return res;
    IntPtr db = IntPtr.Zero, st = IntPtr.Zero;
    try {
      if (Open(Z(path), out db, OPEN_READONLY, IntPtr.Zero) != SQLITE_OK) {
        lastErr = db != IntPtr.Zero ? Marshal.PtrToStringAnsi(ErrMsg(db)) : RLSec.L("nie mogę otworzyć historii powiadomień", "can't open the notification history");
        return res;
      }
      BusyTimeout(db, 400);
      string sql = lastId < 0
        ? "SELECT IFNULL(MAX(Id),0) FROM Notification"
        : "SELECT n.Id, n.ArrivalTime, h.PrimaryId, n.Payload FROM Notification n JOIN NotificationHandler h ON h.RecordId = n.HandlerId WHERE n.Type = 'toast' AND n.Id > ? ORDER BY n.Id LIMIT 20";
      if (Prepare(db, Z(sql), -1, out st, IntPtr.Zero) != SQLITE_OK) { lastErr = Marshal.PtrToStringAnsi(ErrMsg(db)); return res; }
      if (lastId < 0) {
        if (Step(st) == SQLITE_ROW) lastId = ColInt64(st, 0);
      } else {
        BindInt64(st, 1, lastId);
        while (Step(st) == SQLITE_ROW) {
          long id = ColInt64(st, 0);
          if (id > lastId) lastId = id;
          Dictionary<string, object> it = new Dictionary<string, object>();
          it["id"] = id;
          long ft = ColInt64(st, 1);
          long ms = 0;
          try { ms = (long)(DateTime.FromFileTimeUtc(ft) - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds; } catch { }
          it["t"] = ms;
          it["app"] = Txt(st, 2);
          string[] tb = ParseToast(Txt(st, 3));
          it["title"] = tb[0]; it["body"] = tb[1];
          if (tb[0].Length > 0 || tb[1].Length > 0) res.Add(it);
        }
      }
      lastDb = d; lastWal = w; lastErr = "";
    } catch (Exception e) {
      lastErr = e.Message;
    } finally {
      if (st != IntPtr.Zero) Finalize(st);
      if (db != IntPtr.Zero) Close(db);
    }
    return res;
  }

  public static string[] ParseToast(string xml) {
    string title = "", body = "";
    try {
      int i = xml.IndexOf('<');
      if (i > 0) xml = xml.Substring(i);
      XmlDocument doc = new XmlDocument();
      doc.XmlResolver = null;
      doc.LoadXml(xml.TrimEnd('\0'));
      List<string> parts = new List<string>();
      foreach (XmlNode n in doc.GetElementsByTagName("text")) {
        string s = (n.InnerText ?? "").Trim();
        if (s.Length > 0) parts.Add(s);
      }
      if (parts.Count > 0) title = parts[0];
      if (parts.Count > 1) body = string.Join(" · ", parts.GetRange(1, parts.Count - 1).ToArray());
    } catch { }
    if (title.Length > 140) title = title.Substring(0, 140);
    if (body.Length > 300) body = body.Substring(0, 300);
    return new string[] { title, body };
  }
}

// Talks to the Discord desktop app over its official local RPC pipe, using the user's own Discord application.
// Własny pasek zadań: stan systemowego paska, rejestracja naszego paska (AppBar), lista okien i ikony.
public static class RLTaskbar {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public RECT rc; public IntPtr lParam; }
  delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA d);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint RegisterWindowMessage(string s);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint ms, out IntPtr res);
  [DllImport("user32.dll", EntryPoint = "GetClassLongPtrW")] static extern IntPtr GetClassLongPtr64(IntPtr h, int i);
  [DllImport("user32.dll", EntryPoint = "GetClassLongW")] static extern uint GetClassLong32(IntPtr h, int i);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int size);
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr p, int flags, StringBuilder s, ref int size);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

  static APPBARDATA Data(IntPtr h) { APPBARDATA d = new APPBARDATA(); d.cbSize = Marshal.SizeOf(typeof(APPBARDATA)); d.hWnd = h; return d; }
  static IntPtr Tray() { return FindWindow("Shell_TrayWnd", null); }
  // 1 = autoukrywanie, 2 = zawsze na wierzchu (zwykły pasek)
  public static int GetState() { APPBARDATA d = Data(Tray()); return (int)SHAppBarMessage(4, ref d).ToUInt32(); }
  public static void SetState(int s) { APPBARDATA d = Data(Tray()); d.lParam = (IntPtr)s; SHAppBarMessage(10, ref d); }
  public static void ShowSystem(bool show) { IntPtr h = Tray(); if (h != IntPtr.Zero) ShowWindow(h, show ? 5 : 0); }
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  // Explorer potrafi sam pokazać pasek; wtedy chowamy go z powrotem
  public static bool KeepHidden() { IntPtr h = Tray(); if (h != IntPtr.Zero && IsWindowVisible(h)) { ShowWindow(h, 0); return true; } return false; }
  // wysokość miejsca, które Windows trzyma na pasek (zostaje zarezerwowane także po schowaniu paska)
  public static int TrayHeight() { RECT r; IntPtr h = Tray(); if (h == IntPtr.Zero || !GetWindowRect(h, out r)) return 0; return r.Bottom - r.Top; }
  // czy aktywne okno zajmuje cały ekran (gra, film): wtedy nasz pasek się chowa, jak pasek Windows
  public static bool FullscreenFg(long self1, long self2, int sl, int st, int sr, int sb) {
    IntPtr f = GetForegroundWindow();
    if (f == IntPtr.Zero || (long)f == self1 || (long)f == self2) return false;
    StringBuilder c = new StringBuilder(64); GetClassName(f, c, 64); string cls = c.ToString();
    if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd") return false;
    RECT r; if (!GetWindowRect(f, out r)) return false;
    return r.Left <= sl && r.Top <= st && r.Right >= sr && r.Bottom >= sb;
  }

  // nasz pasek rezerwuje miejsce na dole ekranu, więc zmaksymalizowane okna go nie zasłaniają
  public static RECT Register(IntPtr h, int left, int right, int bottom, int height) {
    APPBARDATA d = Data(h);
    d.uCallbackMessage = RegisterWindowMessage("RobloxLiveAppBar");
    SHAppBarMessage(0, ref d);
    d.uEdge = 3; d.rc.Left = left; d.rc.Right = right; d.rc.Bottom = bottom; d.rc.Top = bottom - height;
    SHAppBarMessage(2, ref d);
    d.rc.Top = d.rc.Bottom - height;
    SHAppBarMessage(3, ref d);
    return d.rc;
  }
  public static void Unregister(IntPtr h) { APPBARDATA d = Data(h); SHAppBarMessage(1, ref d); }

  static IntPtr lastFg = IntPtr.Zero;
  static Dictionary<string, byte[]> icons = new Dictionary<string, byte[]>();
  public static void Track(long self1, long self2) {
    IntPtr f = GetForegroundWindow();
    if (f == IntPtr.Zero || (long)f == self1 || (long)f == self2 || f == Tray()) return;
    lastFg = f;
  }
  static string Exe(IntPtr h) {
    uint pid; GetWindowThreadProcessId(h, out pid);
    IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return "";
    try { StringBuilder s = new StringBuilder(1024); int n = s.Capacity; return QueryFullProcessImageName(p, 0, s, ref n) ? s.ToString() : ""; } finally { CloseHandle(p); }
  }
  static bool TaskWindow(IntPtr h) {
    if (!IsWindowVisible(h)) return false;
    int ex = GetWindowLong(h, -20);
    if ((ex & 0x80) != 0 && (ex & 0x40000) == 0) return false;        // okno narzędziowe
    if (GetWindow(h, 4) != IntPtr.Zero && (ex & 0x40000) == 0) return false;   // ma właściciela
    if ((ex & 0x08000000) != 0 && (ex & 0x40000) == 0) return false;  // nie aktywuje się
    int cloaked; if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) return false;
    StringBuilder c = new StringBuilder(256); GetClassName(h, c, 256);
    string cls = c.ToString();
    if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd") return false;
    return GetWindowTextLengthOk(h);
  }
  static bool GetWindowTextLengthOk(IntPtr h) { StringBuilder s = new StringBuilder(2); return GetWindowText(h, s, 2) > 0; }

  // lista okien jak na pasku zadań: [{h, t, exe, k, min, fg}]
  public static string Windows(long self1, long self2) {
    Track(self1, self2);
    List<object> list = new List<object>();
    EnumWindows(delegate (IntPtr h, IntPtr p) {
      if ((long)h == self1 || (long)h == self2 || !TaskWindow(h)) return true;
      StringBuilder t = new StringBuilder(512); GetWindowText(h, t, 512);
      string exe = Exe(h);
      string key = (exe.Length == 0 || exe.EndsWith("ApplicationFrameHost.exe", StringComparison.OrdinalIgnoreCase)) ? "w" + ((long)h).ToString() : "e" + ((uint)exe.ToLowerInvariant().GetHashCode()).ToString();
      if (!icons.ContainsKey(key)) { byte[] png = WindowIcon(h, exe); icons[key] = png; }
      Dictionary<string, object> w = new Dictionary<string, object>();
      w["h"] = (long)h; w["t"] = t.ToString(); w["exe"] = exe; w["k"] = icons[key] != null ? key : ""; w["min"] = IsIconic(h); w["fg"] = h == lastFg;
      list.Add(w);
      return true;
    }, IntPtr.Zero);
    return new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(list);
  }
  static byte[] Png(System.Drawing.Icon ic) {
    if (ic == null) return null;
    using (System.Drawing.Bitmap b = ic.ToBitmap()) using (MemoryStream m = new MemoryStream()) { b.Save(m, System.Drawing.Imaging.ImageFormat.Png); return m.ToArray(); }
  }
  static byte[] WindowIcon(IntPtr h, string exe) {
    try {
      IntPtr r;
      SendMessageTimeout(h, 0x7F, (IntPtr)1, IntPtr.Zero, 2, 120, out r);           // WM_GETICON, ICON_BIG
      if (r == IntPtr.Zero) SendMessageTimeout(h, 0x7F, (IntPtr)2, IntPtr.Zero, 2, 120, out r);
      if (r == IntPtr.Zero) r = IntPtr.Size == 8 ? GetClassLongPtr64(h, -14) : (IntPtr)GetClassLong32(h, -14);
      if (r != IntPtr.Zero && !exe.EndsWith("ApplicationFrameHost.exe", StringComparison.OrdinalIgnoreCase)) {
        byte[] fromExe = null;
        try { if (exe.Length > 0) fromExe = Png(System.Drawing.Icon.ExtractAssociatedIcon(exe)); } catch { }
        if (fromExe != null) return fromExe;
      }
      if (r != IntPtr.Zero) return Png(System.Drawing.Icon.FromHandle(r));
      if (exe.Length > 0) return Png(System.Drawing.Icon.ExtractAssociatedIcon(exe));
    } catch { }
    return null;
  }
  public static byte[] Icon(string key) { byte[] b; return icons.TryGetValue(key ?? "", out b) ? b : null; }

  // przypięte aplikacje z paska Windows: [{i, n, target, k}]
  static List<Dictionary<string, object>> pins = null; static DateTime pinsAt = DateTime.MinValue;
  public static string Pins() {
    if (pins == null || (DateTime.UtcNow - pinsAt).TotalSeconds > 30) {
      pins = new List<Dictionary<string, object>>(); pinsAt = DateTime.UtcNow;
      try {
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), @"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar");
        if (Directory.Exists(dir)) {
          Type ws = Type.GetTypeFromProgID("WScript.Shell"); object sh = ws != null ? Activator.CreateInstance(ws) : null;
          string[] files = Directory.GetFiles(dir, "*.lnk"); Array.Sort(files);
          for (int i = 0; i < files.Length && i < 16; i++) {
            string f = files[i], target = "";
            try { if (sh != null) { object l = ws.InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, sh, new object[] { f }); target = Convert.ToString(l.GetType().InvokeMember("TargetPath", System.Reflection.BindingFlags.GetProperty, null, l, null)); } } catch { }
            string key = "p" + ((uint)f.ToLowerInvariant().GetHashCode()).ToString();
            if (!icons.ContainsKey(key)) { try { icons[key] = Png(System.Drawing.Icon.ExtractAssociatedIcon(f)); } catch { icons[key] = null; } }
            Dictionary<string, object> d = new Dictionary<string, object>();
            d["i"] = i; d["n"] = Path.GetFileNameWithoutExtension(f); d["target"] = target; d["k"] = icons[key] != null ? key : ""; d["path"] = f;
            pins.Add(d);
          }
        }
      } catch { }
    }
    List<object> o = new List<object>();
    foreach (Dictionary<string, object> d in pins) { Dictionary<string, object> c = new Dictionary<string, object>(d); c.Remove("path"); o.Add(c); }
    return new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(o);
  }
  public static string PinPath(int i) { if (pins == null || i < 0 || i >= pins.Count) return ""; return Convert.ToString(pins[i]["path"]); }

  // kliknięcie ikony: przywróć, przełącz albo zminimalizuj aktywne okno
  public static void Activate(long hw) {
    IntPtr h = (IntPtr)hw;
    if (IsIconic(h)) { ShowWindow(h, 9); Fore(h); lastFg = h; return; }
    if (h == lastFg && GetForegroundWindow() == h) { ShowWindow(h, 6); lastFg = IntPtr.Zero; return; }
    Fore(h); lastFg = h;
  }
  static void Fore(IntPtr h) {
    keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);   // Alt odblokowuje przełączanie okien
    SetForegroundWindow(h);
  }
  // skróty Windows: Start, wyszukiwanie, szybkie ustawienia, powiadomienia, pulpit
  public static void Key(string k) {
    byte letter = 0;
    if (k == "search") letter = 0x53; else if (k == "quick") letter = 0x41; else if (k == "notif") letter = 0x4E; else if (k == "desk") letter = 0x44; else if (k != "start") return;
    keybd_event(0x5B, 0, 0, UIntPtr.Zero);
    if (letter != 0) { keybd_event(letter, 0, 0, UIntPtr.Zero); keybd_event(letter, 0, 2, UIntPtr.Zero); }
    keybd_event(0x5B, 0, 2, UIntPtr.Zero);
  }
}

// Historia dzienna z pliku CSV (czas,gracze,wizyty,...): szczyt, średnia i wizyty dla każdego dnia
public static class RLStats {
  public static string Daily(string path, int offsetMin, int days) {
    SortedDictionary<long, long[]> d = new SortedDictionary<long, long[]>();   // dzień -> [szczyt, czasSzczytu, suma, n, wizytyMin, wizytyMax]
    try {
      if (File.Exists(path)) {
        long cut = (long)(DateTime.UtcNow.AddDays(-days - 1) - new DateTime(1970, 1, 1)).TotalMilliseconds;
        foreach (string line in File.ReadLines(path)) {
          string[] c = line.Split(',');
          long tm, p; if (c.Length < 2 || !long.TryParse(c[0], out tm) || !long.TryParse(c[1], out p) || tm < cut) continue;
          long local = tm - (long)offsetMin * 60000L, day = (long)Math.Floor(local / 86400000.0);
          long[] a; if (!d.TryGetValue(day, out a)) { a = new long[] { -1, 0, 0, 0, -1, -1 }; d[day] = a; }
          if (p > a[0]) { a[0] = p; a[1] = tm; }
          a[2] += p; a[3]++;
          long v; if (c.Length > 2 && long.TryParse(c[2], out v)) { if (a[4] < 0 || v < a[4]) a[4] = v; if (v > a[5]) a[5] = v; }
        }
      }
    } catch { }
    List<object> o = new List<object>();
    foreach (KeyValuePair<long, long[]> kv in d) {
      Dictionary<string, object> r = new Dictionary<string, object>();
      r["day"] = kv.Key; r["peak"] = kv.Value[0]; r["peakT"] = kv.Value[1];
      r["avg"] = kv.Value[3] > 0 ? (long)Math.Round((double)kv.Value[2] / kv.Value[3]) : 0; r["n"] = kv.Value[3];
      r["visits"] = kv.Value[4] >= 0 && kv.Value[5] >= kv.Value[4] ? kv.Value[5] - kv.Value[4] : -1;
      o.Add(r);
    }
    return new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(o);
  }
}

// Głośność systemu (Core Audio, domyślne wyjście dźwięku)
public static class RLAudio {
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumeratorCo { }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    [PreserveSig] int EnumAudioEndpoints(int dataFlow, int mask, out IntPtr devices);
    [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
  }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
  }
  [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioEndpointVolume {
    [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
    [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
    [PreserveSig] int GetChannelCount(out uint count);
    [PreserveSig] int SetMasterVolumeLevel(float db, ref Guid ctx);
    [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid ctx);
    [PreserveSig] int GetMasterVolumeLevel(out float db);
    [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
    [PreserveSig] int SetChannelVolumeLevel(uint ch, float db, ref Guid ctx);
    [PreserveSig] int SetChannelVolumeLevelScalar(uint ch, float level, ref Guid ctx);
    [PreserveSig] int GetChannelVolumeLevel(uint ch, out float db);
    [PreserveSig] int GetChannelVolumeLevelScalar(uint ch, out float level);
    [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid ctx);
    [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
  }
  static Guid ctxId = Guid.NewGuid();
  static IAudioEndpointVolume Ep() {
    IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCo();
    IMMDevice dev;
    Marshal.ThrowExceptionForHR(en.GetDefaultAudioEndpoint(0, 1, out dev));   // eRender, eMultimedia
    Guid iid = typeof(IAudioEndpointVolume).GUID; object o;
    Marshal.ThrowExceptionForHR(dev.Activate(ref iid, 23, IntPtr.Zero, out o));   // CLSCTX_ALL
    return (IAudioEndpointVolume)o;
  }
  // zwraca JSON {ok, vol 0-100, mute} albo {ok:false, error}
  public static string Get() {
    try {
      IAudioEndpointVolume v = Ep(); float l; bool m;
      Marshal.ThrowExceptionForHR(v.GetMasterVolumeLevelScalar(out l));
      Marshal.ThrowExceptionForHR(v.GetMute(out m));
      return "{\"ok\":true,\"vol\":" + ((int)Math.Round(l * 100)).ToString(System.Globalization.CultureInfo.InvariantCulture) + ",\"mute\":" + (m ? "true" : "false") + "}";
    } catch (Exception e) { return RLDiscord.Json(new Dictionary<string, object> { { "ok", false }, { "error", e.Message } }); }
  }
  public static string Set(int vol, int mute) {
    try {
      IAudioEndpointVolume v = Ep();
      if (vol >= 0) Marshal.ThrowExceptionForHR(v.SetMasterVolumeLevelScalar(Math.Min(100, vol) / 100f, ref ctxId));
      if (mute >= 0) Marshal.ThrowExceptionForHR(v.SetMute(mute == 1, ref ctxId));
    } catch (Exception e) { return RLDiscord.Json(new Dictionary<string, object> { { "ok", false }, { "error", e.Message } }); }
    return Get();
  }
}

public static class RLDiscord {
  static readonly object L = new object();
  static string cfgPath = "";
  static string clientId = "", secret = "", access = "", refresh = "";
  static long expires = 0;
  static Thread worker;
  static volatile bool running;
  static NamedPipeClientStream pipe;
  static JavaScriptSerializer js = new JavaScriptSerializer();

  public static string Status = "off";   // off, setup, waiting, auth, ready, error
  public static string Error = "";
  public static string UserName = "";
  static string chanId = "", chanName = "", guildId = "", guildName = "";
  static int chanType = 0;
  static DateTime chanSince = DateTime.MinValue;
  static Dictionary<string, Dictionary<string, object>> people = new Dictionary<string, Dictionary<string, object>>();
  static List<Dictionary<string, object>> notes = new List<Dictionary<string, object>>();
  static long noteSeq = 0;
  static Dictionary<string, string> pending = new Dictionary<string, string>();
  const string Scopes = "rpc rpc.voice.read rpc.notifications.read identify";
  const string Redirect = "http://localhost";

  public static void Init(string path) {
    cfgPath = path;
    try {
      if (!File.Exists(path)) return;
      Dictionary<string, object> c = js.Deserialize<Dictionary<string, object>>(File.ReadAllText(path, Encoding.UTF8));
      clientId = S(c, "clientId");
      secret = RLSec.Unprotect(S(c, "secret"));
      access = RLSec.Unprotect(S(c, "access"));
      refresh = RLSec.Unprotect(S(c, "refresh"));
      long.TryParse(S(c, "expires"), out expires);
      if (S(c, "enabled") == "True" && clientId.Length > 0 && secret.Length > 0) Start();
    } catch (Exception e) { Error = e.Message; }
  }

  static void Save(bool enabled) {
    try {
      Dictionary<string, object> c = new Dictionary<string, object>();
      c["clientId"] = clientId;
      c["secret"] = RLSec.Protect(secret);
      c["access"] = RLSec.Protect(access);
      c["refresh"] = RLSec.Protect(refresh);
      c["expires"] = expires.ToString();
      c["enabled"] = enabled ? "True" : "False";
      File.WriteAllText(cfgPath, js.Serialize(c), new UTF8Encoding(false));
    } catch (Exception e) { Error = e.Message; }
  }

  public static bool HasSecret { get { return secret.Length > 0; } }
  public static string ClientId { get { return clientId; } }

  public static void Setup(string id, string sec) {
    id = (id ?? "").Trim(); sec = (sec ?? "").Trim();
    bool changed = id != clientId || (sec.Length > 0 && sec != secret);
    clientId = id;
    if (sec.Length > 0) secret = sec;
    if (changed) { access = ""; refresh = ""; expires = 0; }
    Save(running);
  }

  public static void Start() {
    if (clientId.Length == 0 || secret.Length == 0) { Status = "setup"; return; }
    if (running) return;
    running = true; Error = "";
    Save(true);
    worker = new Thread(Loop);
    worker.IsBackground = true;
    worker.Name = "RLDiscord";
    worker.Start();
  }

  public static void Stop(bool forget) {
    running = false;
    ClosePipe();
    lock (L) { ClearChannel(); }
    Status = "off";
    if (forget) { access = ""; refresh = ""; expires = 0; }
    Save(false);
  }

  static void ClosePipe() {
    NamedPipeClientStream p = pipe; pipe = null;
    if (p != null) { try { p.Dispose(); } catch { } }
  }

  static string S(Dictionary<string, object> d, string k) {
    object v; if (d == null || !d.TryGetValue(k, out v) || v == null) return "";
    return Convert.ToString(v, System.Globalization.CultureInfo.InvariantCulture);
  }
  static Dictionary<string, object> D(Dictionary<string, object> d, string k) {
    object v; if (d == null || !d.TryGetValue(k, out v)) return null;
    return v as Dictionary<string, object>;
  }
  static bool B(Dictionary<string, object> d, string k) {
    object v; if (d == null || !d.TryGetValue(k, out v) || v == null) return false;
    return v is bool && (bool)v;
  }

  static void Loop() {
    int wait = 2000;
    while (running) {
      try {
        Status = "waiting";
        if (!Connect()) { Sleep(wait); wait = Math.Min(wait * 2, 15000); continue; }
        wait = 2000;
        Read();
      } catch (Exception e) {
        if (running) Error = e.Message;
      }
      ClosePipe();
      lock (L) { ClearChannel(); }
      if (running) { if (Status != "error") Status = "waiting"; Sleep(3000); }
    }
  }

  static void Sleep(int ms) { for (int i = 0; i < ms / 200 && running; i++) Thread.Sleep(200); }

  static bool Connect() {
    for (int i = 0; i < 10; i++) {
      NamedPipeClientStream p = new NamedPipeClientStream(".", "discord-ipc-" + i, PipeDirection.InOut, PipeOptions.None);
      try { p.Connect(250); } catch { p.Dispose(); continue; }
      pipe = p;
      Dictionary<string, object> hs = new Dictionary<string, object>();
      hs["v"] = 1; hs["client_id"] = clientId;
      Write(0, hs);
      return true;
    }
    return false;
  }

  static void Write(int op, Dictionary<string, object> msg) {
    NamedPipeClientStream p = pipe;
    if (p == null) return;
    byte[] body = Encoding.UTF8.GetBytes(js.Serialize(msg));
    byte[] buf = new byte[8 + body.Length];
    BitConverter.GetBytes(op).CopyTo(buf, 0);
    BitConverter.GetBytes(body.Length).CopyTo(buf, 4);
    body.CopyTo(buf, 8);
    lock (L) { p.Write(buf, 0, buf.Length); p.Flush(); }
  }

  static void Cmd(string cmd, Dictionary<string, object> args, string evt, string tag) {
    Dictionary<string, object> m = new Dictionary<string, object>();
    string nonce = Guid.NewGuid().ToString();
    m["cmd"] = cmd; m["nonce"] = nonce;
    m["args"] = args ?? new Dictionary<string, object>();
    if (evt != null) m["evt"] = evt;
    if (tag != null) lock (L) { pending[nonce] = tag; }
    Write(1, m);
  }
  static Dictionary<string, object> A(string k, object v) { Dictionary<string, object> d = new Dictionary<string, object>(); d[k] = v; return d; }

  static bool ReadAll(byte[] b) {
    int got = 0;
    while (got < b.Length) {
      NamedPipeClientStream p = pipe;
      if (p == null) return false;
      int n = p.Read(b, got, b.Length - got);
      if (n <= 0) return false;
      got += n;
    }
    return true;
  }

  static void Read() {
    byte[] head = new byte[8];
    while (running && ReadAll(head)) {
      int op = BitConverter.ToInt32(head, 0), len = BitConverter.ToInt32(head, 4);
      if (len < 0 || len > 4 * 1024 * 1024) throw new IOException("zła ramka");
      byte[] body = new byte[len];
      if (!ReadAll(body)) break;
      string text = Encoding.UTF8.GetString(body);
      if (op == 3) { NamedPipeClientStream p = pipe; if (p != null) { byte[] pong = new byte[8 + len]; BitConverter.GetBytes(4).CopyTo(pong, 0); BitConverter.GetBytes(len).CopyTo(pong, 4); body.CopyTo(pong, 8); lock (L) { p.Write(pong, 0, pong.Length); p.Flush(); } } continue; }
      if (op == 2) {
        Dictionary<string, object> c = null; try { c = js.Deserialize<Dictionary<string, object>>(text); } catch { }
        Status = "error"; Error = Explain(S(c, "code"), S(c, "message"));
        if (S(c, "code") == "4000" || S(c, "message").ToLower().Contains("client id")) running = false;
        break;
      }
      if (op != 1) continue;
      Dictionary<string, object> m = js.Deserialize<Dictionary<string, object>>(text);
      try { Handle(m); } catch (Exception e) { Error = e.Message; }
    }
  }

  static string Explain(string code, string msg) {
    if (code == "4000" || msg.ToLower().Contains("invalid client")) return RLSec.L("Discord nie zna tego Client ID. Sprawdź, czy jest skopiowany w całości.", "Discord doesn't recognise this Client ID. Check that you copied all of it.");
    if (code == "5000" || msg.ToLower().Contains("denied") || msg.ToLower().Contains("cancel")) return RLSec.L("Połączenie odrzucone w Discordzie.", "The connection was declined in Discord.");
    if (code == "4006" || msg.ToLower().Contains("scope")) return RLSec.L("Discord nie dał dostępu do rozmów. Dodaj siebie jako testera aplikacji (App Testers) i spróbuj ponownie.", "Discord didn't give access to calls. Add yourself under App Testers and try again.");
    return msg.Length > 0 ? "Discord: " + msg : RLSec.L("Discord zamknął połączenie.", "Discord closed the connection.");
  }

  static void Handle(Dictionary<string, object> m) {
    string cmd = S(m, "cmd"), evt = S(m, "evt"), nonce = S(m, "nonce");
    Dictionary<string, object> data = D(m, "data");
    string tag = null;
    if (nonce.Length > 0) lock (L) { if (pending.TryGetValue(nonce, out tag)) pending.Remove(nonce); }

    if (cmd == "DISPATCH" && evt == "READY") {
      Dictionary<string, object> u = D(data, "user");
      if (u != null) UserName = Name(u);
      if (access.Length > 0 && expires > Now() + 60) Authenticate();
      else if (refresh.Length > 0 && Token("refresh_token", refresh)) Authenticate();
      else Authorize();
      return;
    }
    if (evt == "ERROR") {
      string code = S(data, "code"), msg = S(data, "message");
      if (cmd == "AUTHENTICATE") {
        access = ""; expires = 0;
        if (refresh.Length > 0 && Token("refresh_token", refresh)) Authenticate();
        else { refresh = ""; Save(true); Authorize(); }
        return;
      }
      if (cmd == "AUTHORIZE") { Status = "error"; Error = Explain(code, msg); running = false; ClosePipe(); return; }
      if (cmd == "SUBSCRIBE" && evt == "ERROR" && tag == "notif") return; // notifications not allowed: ignore quietly
      if (cmd == "GET_SELECTED_VOICE_CHANNEL" || cmd == "SUBSCRIBE") { Error = Explain(code, msg); }
      return;
    }
    if (cmd == "AUTHORIZE") {
      string code = S(data, "code");
      Status = "auth";
      if (Token("authorization_code", code)) Authenticate();
      else { Status = "error"; running = false; ClosePipe(); }
      return;
    }
    if (cmd == "AUTHENTICATE") {
      Dictionary<string, object> u = D(data, "user");
      if (u != null) UserName = Name(u);
      Status = "ready"; Error = "";
      Cmd("SUBSCRIBE", null, "VOICE_CHANNEL_SELECT", null);
      Cmd("SUBSCRIBE", null, "NOTIFICATION_CREATE", "notif");
      Cmd("GET_SELECTED_VOICE_CHANNEL", null, null, "chan");
      return;
    }
    if (cmd == "GET_SELECTED_VOICE_CHANNEL" || cmd == "GET_CHANNEL") { SetChannel(data); return; }
    if (cmd == "GET_GUILD") { lock (L) { if (S(data, "id") == guildId) guildName = S(data, "name"); } return; }
    if (cmd != "DISPATCH") return;

    if (evt == "VOICE_CHANNEL_SELECT") {
      string id = S(data, "channel_id");
      if (id.Length == 0) { lock (L) { Unsub(); ClearChannel(); } }
      else if (id != chanId) Cmd("GET_CHANNEL", A("channel_id", id), null, "chan");
    } else if (evt == "VOICE_STATE_CREATE" || evt == "VOICE_STATE_UPDATE") {
      lock (L) { Person(data); }
    } else if (evt == "VOICE_STATE_DELETE") {
      Dictionary<string, object> u = D(data, "user");
      lock (L) { if (u != null) people.Remove(S(u, "id")); }
    } else if (evt == "SPEAKING_START" || evt == "SPEAKING_STOP") {
      lock (L) {
        Dictionary<string, object> p;
        if (people.TryGetValue(S(data, "user_id"), out p)) p["speaking"] = evt == "SPEAKING_START";
      }
    } else if (evt == "NOTIFICATION_CREATE") {
      Dictionary<string, object> msg = D(data, "message");
      Dictionary<string, object> au = D(msg, "author");
      Dictionary<string, object> n = new Dictionary<string, object>();
      lock (L) {
        n["seq"] = ++noteSeq;
        n["t"] = Now() * 1000;
        n["title"] = S(data, "title");
        n["body"] = S(data, "body");
        n["icon"] = S(data, "icon_url");
        n["from"] = au != null ? Name(au) : "";
        notes.Add(n);
        if (notes.Count > 10) notes.RemoveAt(0);
      }
    }
  }

  static long Now() { return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; }

  static string Name(Dictionary<string, object> u) {
    string g = S(u, "global_name");
    return g.Length > 0 ? g : S(u, "username");
  }

  static void Authorize() {
    Status = "auth";
    Dictionary<string, object> a = new Dictionary<string, object>();
    a["client_id"] = clientId;
    a["scopes"] = Scopes.Split(' ');
    Cmd("AUTHORIZE", a, null, null);
  }

  static void Authenticate() { Cmd("AUTHENTICATE", A("access_token", access), null, null); }

  static bool Token(string grant, string val) {
    string[] tries = grant == "authorization_code" ? new string[] { Redirect, null } : new string[] { null };
    foreach (string redirect in tries) {
      try {
        ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;
        StringBuilder sb = new StringBuilder();
        sb.Append("client_id=").Append(Uri.EscapeDataString(clientId));
        sb.Append("&client_secret=").Append(Uri.EscapeDataString(secret));
        sb.Append("&grant_type=").Append(grant);
        sb.Append(grant == "authorization_code" ? "&code=" : "&refresh_token=").Append(Uri.EscapeDataString(val));
        if (redirect != null) sb.Append("&redirect_uri=").Append(Uri.EscapeDataString(redirect));
        byte[] body = Encoding.UTF8.GetBytes(sb.ToString());
        HttpWebRequest r = (HttpWebRequest)WebRequest.Create("https://discord.com/api/oauth2/token");
        r.Method = "POST"; r.ContentType = "application/x-www-form-urlencoded"; r.UserAgent = "RobloxLive (desktop widget)";
        r.Timeout = 15000; r.ContentLength = body.Length;
        using (Stream s = r.GetRequestStream()) s.Write(body, 0, body.Length);
        string txt;
        using (HttpWebResponse resp = (HttpWebResponse)r.GetResponse())
        using (StreamReader rd = new StreamReader(resp.GetResponseStream(), Encoding.UTF8)) txt = rd.ReadToEnd();
        Dictionary<string, object> t = js.Deserialize<Dictionary<string, object>>(txt);
        access = S(t, "access_token");
        string rf = S(t, "refresh_token"); if (rf.Length > 0) refresh = rf;
        long ex = 0; long.TryParse(S(t, "expires_in"), out ex);
        expires = Now() + (ex > 0 ? ex : 3600);
        Save(true);
        return access.Length > 0;
      } catch (WebException e) {
        string txt = "";
        try { if (e.Response != null) using (StreamReader rd = new StreamReader(e.Response.GetResponseStream())) txt = rd.ReadToEnd(); } catch { }
        if (redirect != null && txt.Contains("redirect_uri")) continue;
        if (txt.Contains("invalid_client")) Error = RLSec.L("Discord nie przyjął Client Secret. Skopiuj go jeszcze raz (Reset Secret).", "Discord didn't accept the Client Secret. Copy it again (Reset Secret).");
        else if (txt.Contains("redirect_uri")) Error = RLSec.L("Dodaj w Discord Developer Portal przekierowanie http://localhost (OAuth2 → Redirects).", "Add the redirect http://localhost in the Discord Developer Portal (OAuth2 → Redirects).");
        else Error = RLSec.L("Logowanie do Discorda nie wyszło: ", "Signing in to Discord failed: ") + (txt.Length > 0 ? txt : e.Message);
        if (grant == "refresh_token") { refresh = ""; access = ""; }
        return false;
      } catch (Exception e) { Error = e.Message; return false; }
    }
    return false;
  }

  static void SetChannel(Dictionary<string, object> c) {
    lock (L) {
      string id = S(c, "id");
      if (id.Length == 0) { Unsub(); ClearChannel(); return; }
      if (id != chanId) { Unsub(); chanSince = DateTime.UtcNow; people.Clear(); }
      chanId = id; chanName = S(c, "name"); chanType = 0; int.TryParse(S(c, "type"), out chanType);
      string g = S(c, "guild_id");
      if (g != guildId) guildName = "";
      guildId = g;
      object vs; c.TryGetValue("voice_states", out vs);
      ArrayList list = vs as ArrayList;
      if (list != null) foreach (object o in list) Person(o as Dictionary<string, object>);
    }
    foreach (string e in new string[] { "VOICE_STATE_CREATE", "VOICE_STATE_UPDATE", "VOICE_STATE_DELETE", "SPEAKING_START", "SPEAKING_STOP" })
      Cmd("SUBSCRIBE", A("channel_id", chanId), e, null);
    if (guildId.Length > 0 && guildName.Length == 0) Cmd("GET_GUILD", A("guild_id", guildId), null, null);
  }

  static void Unsub() {
    if (chanId.Length == 0 || pipe == null) return;
    string id = chanId;
    ThreadPool.QueueUserWorkItem(delegate {
      try {
        foreach (string e in new string[] { "VOICE_STATE_CREATE", "VOICE_STATE_UPDATE", "VOICE_STATE_DELETE", "SPEAKING_START", "SPEAKING_STOP" })
          Cmd("UNSUBSCRIBE", A("channel_id", id), e, null);
      } catch { }
    });
  }

  static void ClearChannel() { chanId = ""; chanName = ""; guildId = ""; guildName = ""; chanType = 0; people.Clear(); chanSince = DateTime.MinValue; }

  static void Person(Dictionary<string, object> v) {
    if (v == null) return;
    Dictionary<string, object> u = D(v, "user");
    if (u == null) return;
    string id = S(u, "id");
    Dictionary<string, object> vs = D(v, "voice_state");
    Dictionary<string, object> p;
    if (!people.TryGetValue(id, out p)) { p = new Dictionary<string, object>(); p["speaking"] = false; people[id] = p; }
    p["id"] = id;
    string nick = S(v, "nick");
    p["name"] = nick.Length > 0 ? nick : Name(u);
    p["avatar"] = S(u, "avatar");
    p["muted"] = B(vs, "self_mute") || B(vs, "mute") || B(v, "mute");
    p["deaf"] = B(vs, "self_deaf") || B(vs, "deaf");
  }

  // Snapshot for the page. Notifications newer than 'since' are included.
  public static string State(long since) {
    Dictionary<string, object> s = new Dictionary<string, object>();
    lock (L) {
      s["status"] = Status; s["error"] = Error; s["user"] = UserName;
      s["clientId"] = clientId; s["hasSecret"] = secret.Length > 0;
      if (chanId.Length > 0) {
        Dictionary<string, object> c = new Dictionary<string, object>();
        c["id"] = chanId; c["name"] = chanName; c["type"] = chanType; c["guild"] = guildName; c["guildId"] = guildId;
        c["since"] = chanSince == DateTime.MinValue ? 0 : (long)(chanSince - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds;
        List<object> ps = new List<object>();
        foreach (Dictionary<string, object> p in people.Values) ps.Add(new Dictionary<string, object>(p));
        c["people"] = ps;
        s["call"] = c;
      } else s["call"] = null;
      List<object> ns = new List<object>();
      foreach (Dictionary<string, object> n in notes) if ((long)n["seq"] > since) ns.Add(n);
      s["notes"] = ns; s["seq"] = noteSeq;
    }
    return js.Serialize(s);
  }

  public static string Json(object o) { return js.Serialize(o); }
}

'@
$script:extraOk = $null
function Ensure-Extra {
  if ($null -ne $script:extraOk) { return $script:extraOk }
  try {
    Add-Type -AssemblyName System.Web.Extensions
    Add-Type -AssemblyName System.Xml
    $refs = @([System.Web.Script.Serialization.JavaScriptSerializer].Assembly.Location, [Security.Cryptography.ProtectedData].Assembly.Location, [System.Xml.XmlDocument].Assembly.Location, [System.Uri].Assembly.Location, [System.IO.Pipes.NamedPipeClientStream].Assembly.Location, [System.Drawing.Icon].Assembly.Location)
    Add-Type -TypeDefinition $rlExtraCs -Language CSharp -ReferencedAssemblies $refs -IgnoreWarnings -ErrorAction Stop
    $script:extraOk = $true
    [RLSec]::En = ($script:lang -eq 'en')
    [RLDiscord]::Init((Join-Path $data 'discord.json'))
  } catch {
    Log ('powiadomienia/discord: ' + $_.Exception.Message)
    $script:extraOk = $false
  }
  return $script:extraOk
}
# ---------- własny pasek zadań ----------
# Systemowy pasek chowamy tylko po tym, jak nasz pasek się wczytał. Stan sprzed zmiany zapisujemy w taskbar.json,
# żeby przywrócić go przy zamknięciu, przy następnym starcie po awarii, z menu przy zegarze i plikiem
# "Przywróć pasek zadań.cmd" w folderze widgetu.
$barPath = Join-Path $data 'taskbar.json'
$script:bar = $null; $script:barWv = $null; $script:barHidden = $false
function Restore-SystemBar {
  try {
    if (-not (Ensure-Extra)) { return }
    $st = Read-Json $barPath
    [RLTaskbar]::ShowSystem($true)
    if ($st -and $null -ne $st.prevState) { [RLTaskbar]::SetState([int]$st.prevState) }
    if (Test-Path $barPath) { Remove-Item $barPath -Force }
    $script:barHidden = $false
    Log 'pasek zadan Windows przywrocony'
  } catch { Log ('przywracanie paska: ' + $_.Exception.Message) }
}
function Hide-SystemBar {
  if ($script:barHidden) { return }
  if (-not (Test-Path $barPath)) {
    $prev = [RLTaskbar]::GetState()
    @{ prevState = $prev; at = (Get-Date).ToString('s') } | ConvertTo-Json | Set-Content -Path $barPath -Encoding UTF8
  }
  # Bez autoukrywania pasek Windows nie wysuwa się po najechaniu myszą, a jego miejsce na dole ekranu
  # zostaje zarezerwowane. Chowamy samo okno paska i w tym miejscu stawiamy nasz.
  [RLTaskbar]::SetState(2)
  [RLTaskbar]::ShowSystem($false)
  $script:barHidden = $true
}
function Stop-Bar {
  $b = $script:bar
  $script:bar = $null
  if ($b) {
    try { $b.Close(); $b.Dispose() } catch {}
  }
  $script:barWv = $null
  Restore-SystemBar
}
function Set-BarConfig([bool]$on) {
  # zapis wprost, bez Save-Config: klucz API zostaje zaszyfrowany tak, jak był
  try { $c = Read-Json $cfgPath; if ($c) { $c | Add-Member -NotePropertyName bar -NotePropertyValue $on -Force; ($c | ConvertTo-Json -Depth 6) | Set-Content -Path $cfgPath -Encoding UTF8 } } catch {}
}
function Start-Bar {
  if ($script:bar) { return $true }
  if (-not $script:form) { throw (Tx 'Pasek zadań działa tylko w oknie bez ramki (WebView2).' 'The taskbar needs the borderless window (WebView2).') }
  if (-not (Ensure-Extra)) { throw (Tx 'Ta funkcja nie uruchomiła się na tym komputerze.' 'This feature did not start on this PC.') }
  $scr = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $sc = Get-WinScale
  $h = [int](48 * $sc)
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Roblox Live Bar'
  $f.FormBorderStyle = 'None'; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'; $f.TopMost = $true
  $f.BackColor = [System.Drawing.Color]::FromArgb(16, 18, 26)
  $f.Bounds = New-Object System.Drawing.Rectangle($scr.Left, ($scr.Bottom - $h), $scr.Width, $h)
  $wv = New-Object Microsoft.Web.WebView2.WinForms.WebView2
  $props = New-Object Microsoft.Web.WebView2.WinForms.CoreWebView2CreationProperties
  $props.UserDataFolder = Join-Path $data 'wv2'
  $wv.CreationProperties = $props
  $wv.DefaultBackgroundColor = [System.Drawing.Color]::FromArgb(255, 16, 18, 26)
  $wv.Dock = 'Fill'
  $f.Controls.Add($wv)
  $script:bar = $f; $script:barWv = $wv; $script:barH = $h
  $wv.add_CoreWebView2InitializationCompleted({
    param($s, $e)
    try {
      if (-not $e.IsSuccess) { Log ('pasek: webview2 ' + $e.InitializationException.Message); Stop-Bar; return }
      $st = $script:barWv.CoreWebView2.Settings
      $st.AreDefaultContextMenusEnabled = $false; $st.IsStatusBarEnabled = $false; $st.IsZoomControlEnabled = $false; $st.AreBrowserAcceleratorKeysEnabled = $false
      $script:barWv.CoreWebView2.add_NewWindowRequested({ param($s2, $e2) $e2.Handled = $true })
      $script:barWv.CoreWebView2.add_ProcessFailed({ param($s2, $e2) Log 'pasek: strona padla, przywracam pasek Windows'; Stop-Bar })
      # systemowy pasek chowamy dopiero, gdy nasz naprawdę się wczytał
      $script:barWv.CoreWebView2.add_NavigationCompleted({ param($s2, $e2)
        try {
          if (-not $e2.IsSuccess) { Log 'pasek: strona sie nie wczytala'; Stop-Bar; return }
          if (-not $script:bar) { return }
          $th = [RLTaskbar]::TrayHeight()
          Hide-SystemBar
          Place-Bar $th
        } catch { Log ('pasek: ' + $_.Exception.Message); Stop-Bar }
      })
      $script:barWv.CoreWebView2.Navigate($url + '&view=bar')
    } catch { Log ('pasek: ' + $_.Exception.Message); Stop-Bar }
  })
  $f.add_HandleCreated({
    try {
      $hw = $script:bar.Handle
      $ex = [RLWin]::GetWindowLong($hw, -20)
      [void][RLWin]::SetWindowLong($hw, -20, ($ex -bor 0x80 -bor 0x08000000))   # bez Alt+Tab, nie kradnie aktywnego okna
    } catch {}
  })
  $f.add_Shown({ try { [void]$script:barWv.EnsureCoreWebView2Async($null) } catch { Log ('pasek: ' + $_.Exception.Message); Stop-Bar } })
  $f.Show()
  return $true
}
# nasz pasek dokładnie na dole ekranu, w miejscu zarezerwowanym na pasek Windows
function Place-Bar([int]$th) {
  $b = $script:bar; if (-not $b) { return }
  $scr = [System.Windows.Forms.Screen]::PrimaryScreen
  $h = $script:barH
  if ($th -ge 24 -and $th -le 200) { $h = $th }
  $script:barH = $h
  $b.Bounds = New-Object System.Drawing.Rectangle($scr.Bounds.Left, ($scr.Bounds.Bottom - $h), $scr.Bounds.Width, $h)
  $b.TopMost = $true
}
# co pół sekundy: pasek Windows schowany, nasz na miejscu, a przy grze albo filmie na cały ekran nasz się chowa
function Tend-Bar {
  $b = $script:bar; if (-not $b) { return }
  $now = Get-Date
  if ($script:barTend -and ($now - $script:barTend).TotalMilliseconds -lt 500) { return }
  $script:barTend = $now
  if ($script:barHidden) { [void][RLTaskbar]::KeepHidden() }
  $s1 = 0L; $s2 = 0L; try { $s1 = [long]$script:form.Handle; $s2 = [long]$b.Handle } catch {}
  $sb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $full = [RLTaskbar]::FullscreenFg($s1, $s2, $sb.Left, $sb.Top, $sb.Right, $sb.Bottom)
  if ($full -and $b.Visible) { $b.Hide() }
  elseif (-not $full -and -not $b.Visible -and $script:barHidden) { $b.Show(); Place-Bar 0 }
  # zmiana rozdzielczości albo skalowania: pasek wraca na sam dół
  elseif ($b.Visible -and ($b.Bounds.Bottom -ne $sb.Bottom -or $b.Bounds.Width -ne $sb.Width -or $b.Bounds.Left -ne $sb.Left)) { Place-Bar 0 }
}
function Get-BarState {
  $self1 = 0L; $self2 = 0L
  try { $self1 = [long]$script:form.Handle } catch {}
  try { if ($script:bar) { $self2 = [long]$script:bar.Handle } } catch {}
  return '{"wins":' + [RLTaskbar]::Windows($self1, $self2) + ',"pins":' + [RLTaskbar]::Pins() + ',"widget":' + $(if ($script:form -and $script:form.Visible) { 'true' } else { 'false' }) + '}'
}
function Get-Live($q) {
  if (-not (Ensure-Extra)) { return ('{"ok":false,"error":' + (ConvertTo-Json (Tx 'Ta funkcja nie uruchomiła się na tym komputerze (szczegóły w log.txt).' 'This feature did not start on this PC (details in log.txt).')) + '}') }
  $since = 0L; [void][int64]::TryParse([string]$q['since'], [ref]$since)
  $n = '[]'; $nerr = ''
  if ([string]$q['notif'] -eq '1') {
    try { $n = [RLDiscord]::Json([RLNotif]::Poll()); $nerr = [RLNotif]::LastError } catch { $nerr = $_.Exception.Message }
  }
  return '{"ok":true,"notif":' + $n + ',"nerr":' + [RLDiscord]::Json($nerr) + ',"discord":' + [RLDiscord]::State($since) + '}'
}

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
  if (-not [Uri]::TryCreate([string]$req.url, [UriKind]::Absolute, [ref]$u)) { SendJson $ctx @{ status = 0; error = (Tx 'Zły adres' 'Bad address') }; return }
  $hostOk = ($allowedHosts -contains $u.Host) -or $u.Host.EndsWith('.rbxcdn.com')
  if ($u.Scheme -ne 'https' -or -not $hostOk) { SendJson $ctx @{ status = 0; error = (Tx 'Ten adres nie jest dozwolony' 'This address is not allowed') }; return }
  $method = if ($req.method -eq 'POST') { [System.Net.Http.HttpMethod]::Post } else { [System.Net.Http.HttpMethod]::Get }
  $msg = New-Object System.Net.Http.HttpRequestMessage($method, $u)
  if ($req.body) { $msg.Content = New-Object System.Net.Http.StringContent([string]$req.body, [Text.Encoding]::UTF8, 'application/json') }
  if ($req.auth -and $u.Host -eq 'apis.roblox.com') {
    $k = Get-ApiKey
    if ($k) { [void]$msg.Headers.TryAddWithoutValidation('x-api-key', $k) }
  }
  [void]$script:pending.Add(@{ ctx = $ctx; task = $http.SendAsync($msg); binary = [bool]$req.binary })
}
function Finish-Proxy($p) {
  if ($p.task.IsFaulted -or $p.task.IsCanceled) {
    $err = (Tx 'Brak połączenia z Roblox' 'No connection to Roblox')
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

# ---------- aktualizacje: plik version.json i zip z repo JayCeSt/roblox-stats-widget na GitHubie ----------
$updBase = 'https://raw.githubusercontent.com/JayCeSt/roblox-stats-widget/main/'
$updHttp = New-Object System.Net.Http.HttpClient
$updHttp.Timeout = [TimeSpan]::FromMinutes(5)
$updHttp.DefaultRequestHeaders.UserAgent.ParseAdd('RobloxLive/' + $AppVersion)
# raw.githubusercontent trzyma stara kopie do 5 minut i ignoruje ?t=, wiec najpierw pytamy API GitHuba (swieze po ok. minucie)
$updApiBase = 'https://api.github.com/repos/JayCeSt/roblox-stats-widget/contents/'
$updApi = New-Object System.Net.Http.HttpClient
$updApi.Timeout = [TimeSpan]::FromMinutes(5)
$updApi.DefaultRequestHeaders.UserAgent.ParseAdd('RobloxLive/' + $AppVersion)
$updApi.DefaultRequestHeaders.Accept.ParseAdd('application/vnd.github.raw')
$updApi.DefaultRequestHeaders.CacheControl = New-Object System.Net.Http.Headers.CacheControlHeaderValue
$updApi.DefaultRequestHeaders.CacheControl.NoCache = $true
$script:updInfo = $null; $script:updAt = [DateTime]::MinValue; $script:updErr = ''
$script:upd = @{ state = 'idle'; error = '' }   # idle, downloading, restarting, error
$script:updTask = $null; $script:quitAt = $null
function Test-Newer([string]$v) { try { return ([version]$v) -gt ([version]$AppVersion) } catch { return $false } }
function Get-UpdateState {
  $i = $script:updInfo
  return @{ current = $AppVersion; latest = $(if ($i) { $i.version } else { '' }); notes = $(if ($i) { $i.notes } else { '' })
            available = [bool]($i -and (Test-Newer $i.version)); state = $script:upd.state; error = $script:upd.error; checkError = $script:updErr }
}
function Start-UpdateCheck($ctx, [bool]$force) {
  if (-not $force -and $script:updInfo -and ([DateTime]::Now - $script:updAt).TotalMinutes -lt 20) { SendJson $ctx (Get-UpdateState); return }
  [void]$script:pending.Add(@{ ctx = $ctx; task = $updApi.GetStringAsync($updApiBase + 'version.json?ref=main'); kind = 'updcheck'; api = $true })
}
function Finish-UpdateCheck($p) {
  if (($p.task.IsFaulted -or $p.task.IsCanceled) -and $p.api) {
    if ($p.task.Exception) { Log ("update check api: " + $p.task.Exception.GetBaseException().Message) }
    $u = $updBase + 'version.json?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    [void]$script:pending.Add(@{ ctx = $p.ctx; task = $updHttp.GetStringAsync($u); kind = 'updcheck' }); return
  }
  if ($p.task.IsFaulted -or $p.task.IsCanceled) {
    $script:updErr = (Tx 'Nie sprawdziłem aktualizacji: brak połączenia z GitHubem' 'Could not check for updates: no connection to GitHub')
    if ($p.task.Exception) { Log ("update check: " + $p.task.Exception.GetBaseException().Message) }
    SendJson $p.ctx (Get-UpdateState); return
  }
  try {
    $j = [string]$p.task.Result | ConvertFrom-Json
    $v = [string]$j.version; $z = [string]$j.zip; $h = ([string]$j.sha256).ToLower()
    if ($v -notmatch '^\d+(\.\d+){1,3}$') { throw 'zły numer wersji' }
    if ($z -notmatch '^[A-Za-z0-9_-]+(/[A-Za-z0-9_.-]+)*\.zip$' -or $z.Contains('..')) { throw 'zła ścieżka zipa' }
    if ($h -notmatch '^[0-9a-f]{64}$') { throw 'zła suma kontrolna' }
    $script:updInfo = @{ version = $v; zip = $z; sha256 = $h; notes = ([string]$j.notes).Substring(0, [Math]::Min(400, ([string]$j.notes).Length)) }
    $script:updAt = [DateTime]::Now; $script:updErr = ''
  } catch { $script:updErr = 'Plik wersji w repo jest nieczytelny'; Log ("update check: " + $_.Exception.Message) }
  SendJson $p.ctx (Get-UpdateState)
}
function Start-UpdateApply($ctx) {
  $i = $script:updInfo
  if (-not $i -or -not (Test-Newer $i.version)) { SendJson $ctx (Get-UpdateState); return }
  if ($script:upd.state -eq 'downloading' -or $script:upd.state -eq 'restarting') { SendJson $ctx (Get-UpdateState); return }
  $script:upd = @{ state = 'downloading'; error = '' }
  $script:updTask = $updApi.GetByteArrayAsync($updApiBase + $i.zip + '?ref=main'); $script:updViaApi = $true
  Log ("update: pobieram " + $i.version)
  SendJson $ctx (Get-UpdateState)
}
$updaterScript = @'
param([int]$WaitPid, [string]$Src, [string]$Dst, [string]$Log)
# Podmienia pliki Roblox Live po zamknieciu starej wersji. Ustawienia w %APPDATA%\RobloxLive zostaja.
function L($m) { try { Add-Content -Path $Log -Value ((Get-Date).ToString('s') + '  update: ' + $m) -Encoding UTF8 } catch {} }
try { Wait-Process -Id $WaitPid -Timeout 40 -ErrorAction SilentlyContinue } catch {}
Start-Sleep -Milliseconds 900
$bak = Join-Path (Split-Path $Src -Parent) 'old'
$ok = $false
try {
  New-Item -ItemType Directory -Force -Path $bak | Out-Null
  Copy-Item -Path (Join-Path $Dst '*') -Destination $bak -Recurse -Force -ErrorAction Stop
  for ($i = 1; $i -le 6 -and -not $ok; $i++) {
    try { Copy-Item -Path (Join-Path $Src '*') -Destination $Dst -Recurse -Force -ErrorAction Stop; $ok = $true }
    catch { L ("proba $i" + ': ' + $_.Exception.Message); Start-Sleep -Seconds 2 }
  }
  if ($ok) { L 'nowa wersja skopiowana' }
  else { Copy-Item -Path (Join-Path $bak '*') -Destination $Dst -Recurse -Force; L 'nie udalo sie, przywrocono poprzednia wersje' }
} catch { L $_.Exception.Message }
try { Get-ChildItem -Path $Dst -Recurse -File | Unblock-File } catch {}
try {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = Join-Path $PSHOME 'powershell.exe'
  $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $Dst 'RobloxLive.ps1') + '" -Bg'
  $psi.WorkingDirectory = $Dst; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  [void][System.Diagnostics.Process]::Start($psi)
} catch { Start-Process -FilePath (Join-Path $Dst 'Roblox Live.cmd') -WorkingDirectory $Dst }
'@
function Finish-UpdateDownload {
  $t = $script:updTask; $script:updTask = $null
  if (($t.IsFaulted -or $t.IsCanceled) -and $script:updViaApi) {
    $script:updViaApi = $false
    if ($t.Exception) { Log ("update api: " + $t.Exception.GetBaseException().Message) }
    $script:updTask = $updHttp.GetByteArrayAsync($updBase + $script:updInfo.zip + '?v=' + $script:updInfo.version); return
  }
  $script:updViaApi = $false
  try {
    if ($t.IsFaulted -or $t.IsCanceled) { $m = 'brak połączenia'; if ($t.Exception) { $m = $t.Exception.GetBaseException().Message }; throw ((Tx 'Nie pobrałem aktualizacji: ' 'Could not download the update: ') + $m) }
    $bytes = [byte[]]$t.Result
    if ($bytes.Length -lt 20000) { throw (Tx 'Pobrany plik jest za mały' 'The downloaded file is too small') }
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLower()
    if ($hash -ne $script:updInfo.sha256) { throw (Tx 'Pobrany plik się nie zgadza (GitHub mógł jeszcze nie odświeżyć). Spróbuj za kilka minut.' 'The downloaded file does not match (GitHub may not have refreshed yet). Try again in a few minutes.') }
    $dir = Join-Path $env:TEMP ('RobloxLive-update-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $zip = Join-Path $dir 'RobloxLive.zip'
    [IO.File]::WriteAllBytes($zip, $bytes)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $dir 'x'))
    $src = Join-Path $dir 'x\RobloxLive'
    foreach ($need in @('RobloxLive.ps1', 'index.html', 'Roblox Live.cmd')) { if (-not (Test-Path -LiteralPath (Join-Path $src $need))) { throw "W paczce brakuje pliku $need" } }
    $up = Join-Path $dir 'update.ps1'
    [IO.File]::WriteAllText($up, $updaterScript, (New-Object Text.UTF8Encoding($true)))
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $up + '" -WaitPid ' + $PID + ' -Src "' + $src + '" -Dst "' + $root.TrimEnd('\') + '" -Log "' + $logPath + '"'
    try { Start-NoWindow $ps $argLine $dir } catch { Start-Process -FilePath $ps -ArgumentList $argLine -WindowStyle Hidden }
    Log ("update: " + $script:updInfo.version + " gotowa, restart")
    $script:upd = @{ state = 'restarting'; error = '' }
    $script:quitAt = (Get-Date).AddMilliseconds(1800)
  } catch {
    $script:upd = @{ state = 'error'; error = $_.Exception.Message }
    Log ("update: " + $_.Exception.Message)
  }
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

# ---------- muzyka: sterowanie multimediami Windows (to samo co przy klawiszach glosnosci) ----------
# Najpierw probujemy malego modulu w C#, ktory Windows kompiluje w pamieci przy starcie (nic sie nie instaluje).
# Caly dostep do Windows Runtime dzieje sie wtedy w skompilowanym kodzie, a nie przez PowerShell,
# ktory na czesci komputerow nie radzi sobie z tymi obiektami. Jak sie nie uda, zostaje stara droga w PowerShell.
$rlMediaCs = @'
using System;
using System.Collections;
using System.IO;
using System.Threading.Tasks;
using Windows.Foundation;
using Windows.Media.Control;
using Windows.Storage.Streams;

public static class RLMedia
{
    public const string Via = "cs";
    public static string Sniff(byte[] b)
    {
        if (b == null || b.Length < 12) return null;
        if (b[0] == 0xFF && b[1] == 0xD8) return "image/jpeg";
        if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return "image/png";
        if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return "image/gif";
        if (b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return "image/webp";
        if (b[0] == 0x42 && b[1] == 0x4D) return "image/bmp";
        return null;
    }

    static GlobalSystemMediaTransportControlsSessionManager mgr;
    static string artKey = null, artB64 = "", artType = "";
    static int artTries = 0;

    static T W<T>(IAsyncOperation<T> op, int ms)
    {
        Task<T> t = WindowsRuntimeSystemExtensions.AsTask(op);
        try { if (!t.Wait(ms)) throw new TimeoutException("Windows nie odpowiedzia\u0142 na czas"); }
        catch (AggregateException e) { throw e.InnerException ?? e; }
        return t.Result;
    }

    public static void Init()
    {
        if (mgr == null) mgr = W(GlobalSystemMediaTransportControlsSessionManager.RequestAsync(), 10000);
        if (mgr == null) throw new Exception("Windows nie zwr\u00f3ci\u0142 mened\u017cera multimedi\u00f3w");
    }

    public static void Reset() { mgr = null; }

    static GlobalSystemMediaTransportControlsSession Pick()
    {
        Init();
        GlobalSystemMediaTransportControlsSession cur = null, first = null;
        try { cur = mgr.GetCurrentSession(); } catch { }
        try
        {
            foreach (GlobalSystemMediaTransportControlsSession s in mgr.GetSessions())
            {
                if (first == null) first = s;
                try
                {
                    GlobalSystemMediaTransportControlsSessionPlaybackInfo pi = s.GetPlaybackInfo();
                    if (pi != null && pi.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing) return s;
                }
                catch { }
            }
        }
        catch { }
        return cur ?? first;
    }

    public static Hashtable Get(string have)
    {
        Hashtable r = new Hashtable();
        GlobalSystemMediaTransportControlsSession s;
        try { s = Pick(); }
        catch { mgr = null; throw; }
        if (s == null) { r["ok"] = true; r["has"] = false; return r; }

        GlobalSystemMediaTransportControlsSessionMediaProperties p = W(s.TryGetMediaPropertiesAsync(), 3000);
        if (p == null) { r["ok"] = true; r["has"] = false; return r; }
        string title = p.Title ?? "", artist = p.Artist ?? "", album = p.AlbumTitle ?? "";
        string app = "", status = "Unknown";
        try { app = s.SourceAppUserModelId ?? ""; } catch { }

        GlobalSystemMediaTransportControlsSessionPlaybackInfo pb = null;
        string warn = null;
        try { pb = s.GetPlaybackInfo(); if (pb != null) status = pb.PlaybackStatus.ToString(); } catch (Exception e) { warn = "stan: " + e.Message; }
        bool canPrev = true, canNext = true, canToggle = true;
        try
        {
            var c = pb.Controls;
            canPrev = c.IsPreviousEnabled; canNext = c.IsNextEnabled;
            canToggle = c.IsPlayPauseToggleEnabled || c.IsPlayEnabled || c.IsPauseEnabled;
        }
        catch { }

        double pos = 0, dur = 0;
        try
        {
            GlobalSystemMediaTransportControlsSessionTimelineProperties tl = s.GetTimelineProperties();
            pos = tl.Position.TotalSeconds;
            dur = (tl.EndTime - tl.StartTime).TotalSeconds;
            if (status == "Playing")
            {
                double age = (DateTimeOffset.Now - tl.LastUpdatedTime).TotalSeconds, rate = 1.0;
                try { if (pb.PlaybackRate.HasValue && pb.PlaybackRate.Value > 0) rate = pb.PlaybackRate.Value; } catch { }
                if (age > 0 && age < 3600) pos += age * rate;
            }
        }
        catch (Exception e) { if (warn == null) warn = "czas: " + e.Message; }
        if (warn != null) r["warn"] = warn;
        if (pos < 0) pos = 0;
        if (dur < 0) dur = 0;
        if (dur > 0 && pos > dur) pos = dur;

        string key = title + "|" + artist + "|" + album;
        r["ok"] = true; r["has"] = true; r["key"] = key; r["via"] = "cs";
        r["title"] = title; r["artist"] = artist; r["album"] = album;
        r["status"] = status; r["app"] = app;
        r["pos"] = Math.Round(pos, 1); r["dur"] = Math.Round(dur, 1);
        r["canPrev"] = canPrev; r["canNext"] = canNext; r["canToggle"] = canToggle;

        if (have != key)
        {
            if (artKey != key) { artKey = key; artB64 = ""; artType = ""; artTries = 0; }
            IRandomAccessStreamReference th = null;
            try { th = p.Thumbnail; } catch { }
            if (artB64.Length == 0 && th != null && artTries < 8)
            {
                artTries++;
                try
                {
                    IRandomAccessStreamWithContentType st = W(th.OpenReadAsync(), 3000);
                    string type = "";
                    try { type = st.ContentType ?? ""; } catch { }
                    byte[] bytes = null;
                    string err = null;
                    try
                    {
                        using (Stream ns = WindowsRuntimeStreamExtensions.AsStreamForRead(st.GetInputStreamAt(0)))
                        using (MemoryStream ms = new MemoryStream()) { ns.CopyTo(ms); bytes = ms.ToArray(); }
                    }
                    catch (Exception e) { err = e.Message; }
                    if (Sniff(bytes) == null)
                    {
                        try
                        {
                            DataReader dr = new DataReader(st.GetInputStreamAt(0));
                            dr.InputStreamOptions = InputStreamOptions.Partial;
                            MemoryStream ms = new MemoryStream();
                            for (int i = 0; i < 200 && ms.Length < 8000000; i++)
                            {
                                uint n = W((IAsyncOperation<uint>)dr.LoadAsync(65536), 4000);
                                if (n == 0) break;
                                byte[] b = new byte[n]; dr.ReadBytes(b); ms.Write(b, 0, (int)n);
                            }
                            bytes = ms.ToArray();
                        }
                        catch (Exception e) { err = (err == null ? "" : err + "; ") + e.Message; }
                    }
                    string kind = Sniff(bytes);
                    if (kind != null) { artB64 = Convert.ToBase64String(bytes); artType = kind; }
                    else r["warn"] = "ok\u0142adka: " + (err ?? ("nieznany format, " + (bytes == null ? 0 : bytes.Length) + " B, " + type));
                }
                catch (Exception e) { r["warn"] = "ok\u0142adka: " + e.Message; }
            }
            r["art"] = artB64; r["artType"] = artType;
        }
        return r;
    }

    public static bool Cmd(string cmd)
    {
        GlobalSystemMediaTransportControlsSession s;
        try { s = Pick(); }
        catch { mgr = null; throw; }
        if (s == null) return false;
        IAsyncOperation<bool> op = null;
        if (cmd == "toggle") op = s.TryTogglePlayPauseAsync();
        else if (cmd == "next") op = s.TrySkipNextAsync();
        else if (cmd == "prev") op = s.TrySkipPreviousAsync();
        if (op == null) return false;
        return W(op, 3000);
    }
}
'@
$rlMediaRCs = @'
using System;
using System.Collections;
using System.IO;
using System.Reflection;
using System.Threading.Tasks;

// Ta sama praca co RLMedia, ale bez metadanych Windows przy kompilacji: typy Windows Runtime
// sa szukane dopiero w czasie dzialania, a metody wolane przez refleksje.
public static class RLMediaR
{
    const string WR = ", ContentType=WindowsRuntime";
    static Type tMgr, tSess, tProps, tInfo, tCtl, tTl, tRef, tRas, tCtp, tIn, tReader;
    static MethodInfo asTask, asStream;
    static object mgr;
    static string artKey = null, artB64 = "", artType = "";
    static int artTries = 0;

    static Type T(string name, string ns)
    {
        Type t = Type.GetType(name + ", " + ns + WR);
        if (t == null) throw new Exception("brak typu " + name);
        return t;
    }
    static void Types()
    {
        if (asTask != null) return;
        Type ext = Type.GetType("System.WindowsRuntimeSystemExtensions, System.Runtime.WindowsRuntime, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089", true);
        foreach (MethodInfo m in ext.GetMethods(BindingFlags.Public | BindingFlags.Static))
        {
            if (m.Name != "AsTask" || !m.IsGenericMethodDefinition || m.GetGenericArguments().Length != 1) continue;
            ParameterInfo[] ps = m.GetParameters();
            if (ps.Length == 1 && ps[0].ParameterType.Name == "IAsyncOperation`1") { asTask = m; break; }
        }
        if (asTask == null) throw new Exception("brak AsTask");
        Type sx = Type.GetType("System.IO.WindowsRuntimeStreamExtensions, System.Runtime.WindowsRuntime, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089", false);
        if (sx != null) foreach (MethodInfo m in sx.GetMethods(BindingFlags.Public | BindingFlags.Static))
            if (m.Name == "AsStreamForRead" && m.GetParameters().Length == 1) { asStream = m; break; }
        const string MC = "Windows.Media.Control";
        tMgr = T(MC + ".GlobalSystemMediaTransportControlsSessionManager", MC);
        tSess = T(MC + ".GlobalSystemMediaTransportControlsSession", MC);
        tProps = T(MC + ".GlobalSystemMediaTransportControlsSessionMediaProperties", MC);
        tInfo = T(MC + ".GlobalSystemMediaTransportControlsSessionPlaybackInfo", MC);
        tCtl = T(MC + ".GlobalSystemMediaTransportControlsSessionPlaybackControls", MC);
        tTl = T(MC + ".GlobalSystemMediaTransportControlsSessionTimelineProperties", MC);
        const string SS = "Windows.Storage.Streams";
        tRef = T(SS + ".IRandomAccessStreamReference", SS);
        tRas = T(SS + ".IRandomAccessStream", SS);
        tCtp = T(SS + ".IContentTypeProvider", SS);
        tIn = T(SS + ".IInputStream", SS);
        tReader = T(SS + ".DataReader", SS);
    }
    static Exception Inner(Exception e)
    {
        while ((e is TargetInvocationException || e is AggregateException) && e.InnerException != null) e = e.InnerException;
        return e;
    }
    static object Call(Type t, object o, string name, params object[] a)
    {
        MethodInfo m = t.GetMethod(name);
        if (m == null) throw new Exception("brak " + name);
        try { return m.Invoke(o, a); } catch (Exception e) { throw Inner(e); }
    }
    static object Prop(Type t, object o, string name)
    {
        PropertyInfo p = t.GetProperty(name);
        if (p == null) throw new Exception("brak " + name);
        try { return p.GetValue(o, null); } catch (Exception e) { throw Inner(e); }
    }
    static object Await(object op, Type res, int ms)
    {
        if (op == null) throw new Exception("Windows nic nie zwr\u00f3ci\u0142");
        Task t;
        try { t = (Task)asTask.MakeGenericMethod(res).Invoke(null, new object[] { op }); } catch (Exception e) { throw Inner(e); }
        try { if (!t.Wait(ms)) throw new TimeoutException("Windows nie odpowiedzia\u0142 na czas"); }
        catch (AggregateException e) { throw Inner(e); }
        return t.GetType().GetProperty("Result").GetValue(t, null);
    }
    public static void Reset() { mgr = null; }
    static object Pick()
    {
        Types();
        if (mgr == null) mgr = Await(Call(tMgr, null, "RequestAsync"), tMgr, 10000);
        if (mgr == null) throw new Exception("Windows nie zwr\u00f3ci\u0142 mened\u017cera multimedi\u00f3w");
        object cur = null, first = null;
        try { cur = Call(tMgr, mgr, "GetCurrentSession"); } catch { }
        try
        {
            IEnumerable all = Call(tMgr, mgr, "GetSessions") as IEnumerable;
            if (all != null) foreach (object s in all)
            {
                if (first == null) first = s;
                try { if (Convert.ToString(Prop(tInfo, Call(tSess, s, "GetPlaybackInfo"), "PlaybackStatus")) == "Playing") return s; } catch { }
            }
        }
        catch { }
        return cur ?? first;
    }
    public static string Sniff(byte[] b)
    {
        if (b == null || b.Length < 12) return null;
        if (b[0] == 0xFF && b[1] == 0xD8) return "image/jpeg";
        if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return "image/png";
        if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return "image/gif";
        if (b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return "image/webp";
        if (b[0] == 0x42 && b[1] == 0x4D) return "image/bmp";
        return null;
    }

    static string Str(object o) { return o == null ? "" : Convert.ToString(o); }

    public static Hashtable Get(string have)
    {
        Hashtable r = new Hashtable();
        object s;
        try { s = Pick(); } catch { mgr = null; throw; }
        if (s == null) { r["ok"] = true; r["has"] = false; return r; }
        object p = Await(Call(tSess, s, "TryGetMediaPropertiesAsync"), tProps, 3000);
        if (p == null) { r["ok"] = true; r["has"] = false; return r; }
        string title = Str(Prop(tProps, p, "Title")), artist = "", album = "", app = "", status = "Unknown", warn = null;
        try { artist = Str(Prop(tProps, p, "Artist")); } catch { }
        try { album = Str(Prop(tProps, p, "AlbumTitle")); } catch { }
        try { app = Str(Prop(tSess, s, "SourceAppUserModelId")); } catch { }
        object pb = null;
        try { pb = Call(tSess, s, "GetPlaybackInfo"); status = Str(Prop(tInfo, pb, "PlaybackStatus")); } catch (Exception e) { warn = "stan: " + e.Message; }
        bool canPrev = true, canNext = true, canToggle = true;
        try
        {
            object c = Prop(tInfo, pb, "Controls");
            canPrev = (bool)Prop(tCtl, c, "IsPreviousEnabled"); canNext = (bool)Prop(tCtl, c, "IsNextEnabled");
            canToggle = (bool)Prop(tCtl, c, "IsPlayPauseToggleEnabled") || (bool)Prop(tCtl, c, "IsPlayEnabled") || (bool)Prop(tCtl, c, "IsPauseEnabled");
        }
        catch { }
        double pos = 0, dur = 0;
        try
        {
            object tl = Call(tSess, s, "GetTimelineProperties");
            pos = ((TimeSpan)Prop(tTl, tl, "Position")).TotalSeconds;
            dur = ((TimeSpan)Prop(tTl, tl, "EndTime") - (TimeSpan)Prop(tTl, tl, "StartTime")).TotalSeconds;
            if (status == "Playing")
            {
                double age = (DateTimeOffset.Now - (DateTimeOffset)Prop(tTl, tl, "LastUpdatedTime")).TotalSeconds, rate = 1.0;
                try { object pr = Prop(tInfo, pb, "PlaybackRate"); if (pr != null && Convert.ToDouble(pr) > 0) rate = Convert.ToDouble(pr); } catch { }
                if (age > 0 && age < 3600) pos += age * rate;
            }
        }
        catch (Exception e) { if (warn == null) warn = "czas: " + e.Message; }
        if (pos < 0) pos = 0;
        if (dur < 0) dur = 0;
        if (dur > 0 && pos > dur) pos = dur;

        string key = title + "|" + artist + "|" + album;
        r["ok"] = true; r["has"] = true; r["key"] = key; r["via"] = "csr";
        r["title"] = title; r["artist"] = artist; r["album"] = album;
        r["status"] = status; r["app"] = app;
        r["pos"] = Math.Round(pos, 1); r["dur"] = Math.Round(dur, 1);
        r["canPrev"] = canPrev; r["canNext"] = canNext; r["canToggle"] = canToggle;
        if (have != key)
        {
            if (artKey != key) { artKey = key; artB64 = ""; artType = ""; artTries = 0; }
            object th = null;
            try { th = Prop(tProps, p, "Thumbnail"); } catch { }
            if (artB64.Length == 0 && th != null && artTries < 8)
            {
                artTries++;
                string err = null;
                byte[] bytes = null;
                try
                {
                    object st = Await(Call(tRef, th, "OpenReadAsync"), T("Windows.Storage.Streams.IRandomAccessStreamWithContentType", "Windows.Storage.Streams"), 3000);
                    if (asStream != null)
                    {
                        try
                        {
                            object input = Call(tRas, st, "GetInputStreamAt", (ulong)0);
                            using (Stream ns = (Stream)asStream.Invoke(null, new object[] { input }))
                            using (MemoryStream ms = new MemoryStream()) { ns.CopyTo(ms); bytes = ms.ToArray(); }
                        }
                        catch (Exception e) { err = Inner(e).Message; }
                    }
                    if (Sniff(bytes) == null)
                    {
                        try
                        {
                            object input = Call(tRas, st, "GetInputStreamAt", (ulong)0);
                            object dr = tReader.GetConstructor(new Type[] { tIn }).Invoke(new object[] { input });
                            try { PropertyInfo io = tReader.GetProperty("InputStreamOptions"); io.SetValue(dr, Enum.ToObject(io.PropertyType, 1), null); } catch { }
                            MemoryStream ms = new MemoryStream();
                            for (int i = 0; i < 200 && ms.Length < 8000000; i++)
                            {
                                uint n = (uint)Await(Call(tReader, dr, "LoadAsync", (uint)65536), typeof(uint), 4000);
                                if (n == 0) break;
                                byte[] b = new byte[n];
                                Call(tReader, dr, "ReadBytes", b);
                                ms.Write(b, 0, (int)n);
                            }
                            bytes = ms.ToArray();
                        }
                        catch (Exception e) { err = (err == null ? "" : err + "; ") + Inner(e).Message; }
                    }
                }
                catch (Exception e) { err = Inner(e).Message; }
                string kind = Sniff(bytes);
                if (kind != null) { artB64 = Convert.ToBase64String(bytes); artType = kind; }
                else if (warn == null) warn = "ok\u0142adka: " + (err ?? ("nieznany format, " + (bytes == null ? 0 : bytes.Length) + " B"));
            }
            r["art"] = artB64; r["artType"] = artType;
        }
        if (warn != null) r["warn"] = warn;
        return r;
    }

    public static bool Cmd(string cmd)
    {
        object s;
        try { s = Pick(); } catch { mgr = null; throw; }
        if (s == null) return false;
        string m = cmd == "toggle" ? "TryTogglePlayPauseAsync" : cmd == "next" ? "TrySkipNextAsync" : cmd == "prev" ? "TrySkipPreviousAsync" : null;
        if (m == null) return false;
        return (bool)Await(Call(tSess, s, m), typeof(bool), 3000);
    }
}
'@
$script:mediaCs = $null   # $null: jeszcze nie probowano, $true: modul dziala, $false: nie dalo sie skompilowac
$script:media = $null; $script:mediaErr = $null; $script:mediaErrAt = [DateTime]::MinValue; $script:asTaskOp = $null
$script:art = @{ key = $null; b64 = ''; type = ''; tries = 0 }
function Get-ErrText($er) {
  # najglebszy wyjatek mowi najwiecej; dokladamy kod bledu Windows
  $e = $er; if ($er -is [System.Management.Automation.ErrorRecord]) { $e = $er.Exception }
  while ($e.InnerException) { $e = $e.InnerException }
  $t = [string]$e.Message
  try { if ($e.HResult -and $e.HResult -ne -2146233088) { $t += (' [0x{0:X8}]' -f $e.HResult) } } catch {}
  return $t
}
function Get-FacadePath([string]$name) {
  $p = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) ($name + '.dll')
  if (Test-Path $p) { return $p }
  try { $a = [Reflection.Assembly]::Load($name + ', Version=4.0.0.0, Culture=neutral, PublicKeyToken=b03f5f7f11d50a3a'); if ($a -and $a.Location) { return $a.Location } } catch {}
  return $null
}
function Init-MediaCs {
  if ($null -ne $script:mediaCs) { return [bool]$script:mediaCs }
  $script:mediaCs = $false
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $base = New-Object 'System.Collections.Generic.List[string]'
    $base.Add([System.WindowsRuntimeSystemExtensions].Assembly.Location)
    foreach ($n in 'System.Runtime', 'System.Threading.Tasks', 'System.IO', 'System.Runtime.InteropServices.WindowsRuntime', 'System.ObjectModel') {
      $p = Get-FacadePath $n; if ($p -and -not $base.Contains($p)) { $base.Add($p) }
    }
    $wm = Join-Path $env:windir 'System32\WinMetadata'
    $few = @('Windows.Foundation', 'Windows.Media', 'Windows.Storage') | ForEach-Object { Join-Path $wm ($_ + '.winmd') } | Where-Object { Test-Path $_ }
    $all = @(Get-ChildItem -Path $wm -Filter '*.winmd' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    $tries = @(@($few), $all)
    $last = ''
    foreach ($set in $tries) {
      if (-not $set -or @($set).Count -eq 0) { continue }
      $refs = @($base) + @($set)
      try {
        Add-Type -TypeDefinition $rlMediaCs -Language CSharp -ReferencedAssemblies $refs -IgnoreWarnings -ErrorAction Stop
        $script:mediaCs = $true
        Log ('media: modul C# gotowy (' + @($set).Count + ' plikow metadanych)')
        break
      } catch { $last = Get-ErrText $_ }
      if ('RLMedia' -as [type]) { $script:mediaCs = $true; break }
    }
    if (-not $script:mediaCs) { Log ('media C#: nie skompilowal sie, zostaje PowerShell: ' + $last) }
  } catch { Log ('media C#: ' + (Get-ErrText $_)) }
  return [bool]$script:mediaCs
}
$script:mediaCsR = $null; $script:failA = 0; $script:failR = 0; $script:preferR = $false; $script:mediaN = 0; $script:bothUnk = 0
function Init-MediaCsR {
  # wersja bez metadanych Windows przy kompilacji, wiec kompiluje sie zawsze tak samo
  if ($null -ne $script:mediaCsR) { return [bool]$script:mediaCsR }
  $script:mediaCsR = $false
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    Add-Type -TypeDefinition $rlMediaRCs -Language CSharp -IgnoreWarnings -ErrorAction Stop
    $script:mediaCsR = $true
    Log 'media: modul C# (refleksja) gotowy'
  } catch { Log ('media C# R: nie skompilowal sie: ' + (Get-ErrText $_)) }
  return [bool]$script:mediaCsR
}
$script:logOnce = @{}
function Log-Once([string]$m) {
  if ($script:logOnce.ContainsKey($m) -or $script:logOnce.Count -gt 60) { return }
  $script:logOnce[$m] = $true; Log $m
}
function Note-Media($r) {
  try {
    Log-Once ('media: dziala przez ' + [string]$r.via + ', stan ' + [string]$r.status + ', program ' + [string]$r.app)
    if ($r.warn) { Log-Once ('media uwaga (' + [string]$r.via + '): ' + [string]$r.warn) }
  } catch {}
}
function Get-WinRtType([string]$name, [string]$winmd) {
  # najpierw zapis z nawiasami, tak jak w PowerShell 5.1 laduje sie typy Windows Runtime
  $t = $null
  try { $t = Invoke-Expression ("[$name, $winmd, ContentType = WindowsRuntime]") } catch { Log ("media typ $name (1): " + $_.Exception.Message) }
  if (-not $t) { try { $t = [Type]::GetType("$name, $winmd, ContentType=WindowsRuntime") } catch {} }
  if (-not $t) { try { $t = Invoke-Expression ("[$name]") } catch {} }
  if (-not $t) { throw "brak typu $name" }
  return $t
}
function Await-WinRT($op, [type]$t, [int]$ms = 3000) {
  $task = $script:asTaskOp.MakeGenericMethod($t).Invoke($null, @($op))
  if (-not $task.Wait($ms)) { throw 'Windows nie odpowiedział na czas' }
  return $task.Result
}
function Init-Media {
  if ($script:media) { return }
  # po bledzie probuje ponownie co 30 s, a nie dopiero po restarcie
  if ($script:mediaErr -and ([DateTime]::Now - $script:mediaErrAt).TotalSeconds -lt 30) { return }
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $script:asTaskOp = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    if (-not $script:asTaskOp) { throw 'brak AsTask w System.Runtime.WindowsRuntime' }
    $script:tMgr    = Get-WinRtType 'Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager' 'Windows.Media.Control'
    $script:tProps  = Get-WinRtType 'Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties' 'Windows.Media.Control'
    try { $script:tStream = Get-WinRtType 'Windows.Storage.Streams.IRandomAccessStreamWithContentType' 'Windows.Storage.Streams' } catch { $script:tStream = $null; Log ("media okladki: " + $_.Exception.Message) }
    try { $script:tReader = Get-WinRtType 'Windows.Storage.Streams.DataReader' 'Windows.Storage.Streams' } catch { $script:tReader = $null }
    $script:media = Await-WinRT ($script:tMgr::RequestAsync()) $script:tMgr 10000
    if (-not $script:media) { throw 'RequestAsync nie zwrócił menedżera multimediów' }
    $script:mediaErr = $null
    Log ('media: ok (PowerShell), PowerShell ' + $PSVersionTable.PSVersion + ', watek ' + [Threading.Thread]::CurrentThread.GetApartmentState())
  } catch {
    $script:media = $null
    $script:mediaErr = Get-ErrText $_; $script:mediaErrAt = [DateTime]::Now
    Log ("media: " + $script:mediaErr)
  }
}
function Get-MediaSession {
  # sesja, ktora wlasnie gra, a jak zadna nie gra, to ta, ktora Windows uznaje za biezaca
  $cur = $null
  try { $cur = $script:media.GetCurrentSession() } catch {}
  try {
    $all = $script:media.GetSessions()
    if ($all) {
      $n = [int]$all.Count
      for ($i = 0; $i -lt $n; $i++) {
        $x = $all[$i]
        try { if ([string]$x.GetPlaybackInfo().PlaybackStatus -eq 'Playing') { return $x } } catch {}
      }
      if (-not $cur -and $n -gt 0) { $cur = $all[0] }
    }
  } catch {}
  return $cur
}
function Read-Art($thumb) {
  $st = Await-WinRT ($thumb.OpenReadAsync()) $script:tStream
  $type = [string]$st.ContentType
  try {
    $ns = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($st)
    $ms = New-Object IO.MemoryStream; $ns.CopyTo($ms); $ns.Dispose()
    $bytes = $ms.ToArray()
  } catch {
    $size = [uint32]$st.Size
    $dr = [Activator]::CreateInstance($script:tReader, [object[]]@($st.GetInputStreamAt(0)))
    [void](Await-WinRT ($dr.LoadAsync($size)) ([uint32]))
    $bytes = New-Object byte[] $size; $dr.ReadBytes($bytes)
  }
  return @{ b64 = [Convert]::ToBase64String($bytes); type = $type }
}
function Get-Media([string]$have) {
  # kolejno: modul C# z metadanymi, modul C# z refleksja, PowerShell.
  # Modul, ktory 3 razy z rzedu rzuci bledem, wypada; ten, ktory podaje stan odtwarzania, ma pierwszenstwo.
  $r = $null; $errs = @(); $ran = 0; $script:mediaN++
  $order = @('A', 'R'); if ($script:preferR) { $order = @('R', 'A') }
  foreach ($k in $order) {
    if ($r -and [string]$r.status -ne 'Unknown') { break }
    # oba moduly i tak nie znaja stanu: drugi pytamy tylko co 12. raz, zeby nie robic podwojnej pracy
    if ($r -and $script:bothUnk -ge 3 -and ($script:mediaN % 12) -ne 0) { break }
    $use = if ($k -eq 'A') { (Init-MediaCs) -and $script:failA -lt 3 } else { (Init-MediaCsR) -and $script:failR -lt 3 }
    if (-not $use) { continue }
    try {
      $x = if ($k -eq 'A') { [RLMedia]::Get($have) } else { [RLMediaR]::Get($have) }
      $ran++
      if ($k -eq 'A') { $script:failA = 0 } else { $script:failR = 0 }
      if (-not $r -or ($x.has -and [string]$x.status -ne 'Unknown')) {
        $r = $x
        if ($k -eq 'R' -and $x.has -and [string]$x.status -ne 'Unknown') { $script:preferR = $true }
      }
    } catch {
      $errs += ($k + ': ' + (Get-ErrText $_))
      if ($k -eq 'A') { $script:failA++ } else { $script:failR++ }
    }
  }
  foreach ($e in $errs) { Log-Once ('media ' + $e) }
  if ($r -and $r.has -and [string]$r.status -ne 'Unknown') { $script:bothUnk = 0 } elseif ($ran -ge 2 -and $r -and $r.has) { $script:bothUnk++ }
  if ($r) { Note-Media $r; return $r }
  Init-Media
  if (-not $script:media) {
    $why = $script:mediaErr; if ($errs.Count) { $why = ($errs -join '; ') }
    return @{ ok = $false; error = ((Tx 'Windows nie udostępnił sterowania multimediami: ' 'Windows did not give access to media controls: ') + $why) }
  }
  try {
    $s = Get-MediaSession
    if (-not $s) { return @{ ok = $true; has = $false } }
    $p = Await-WinRT ($s.TryGetMediaPropertiesAsync()) $script:tProps
  } catch { $m = Get-ErrText $_; Log-Once ("media sesja: " + $m); return @{ ok = $false; error = ('Nie odczytałem utworu: ' + $m) } }
  # kazdy kawalek osobno: jak Windows nie poda czasu albo przyciskow, i tak pokazujemy utwor
  $title = ''; $artist = ''; $album = ''
  try { $title = [string]$p.Title; $artist = [string]$p.Artist; $album = [string]$p.AlbumTitle } catch { Log-Once ('media tytul: ' + (Get-ErrText $_)) }
  $app = ''; try { $app = [string]$s.SourceAppUserModelId } catch {}
  $pb = $null; $status = 'Unknown'
  try { $pb = $s.GetPlaybackInfo(); $status = [string]$pb.PlaybackStatus } catch { Log-Once ('media stan: ' + (Get-ErrText $_)) }
  $canPrev = $true; $canNext = $true; $canToggle = $true
  try { $c = $pb.Controls; $canPrev = [bool]$c.IsPreviousEnabled; $canNext = [bool]$c.IsNextEnabled; $canToggle = [bool]($c.IsPlayPauseToggleEnabled -or $c.IsPlayEnabled -or $c.IsPauseEnabled) } catch {}
  $pos = 0.0; $dur = 0.0
  try {
    $tl = $s.GetTimelineProperties()
    $pos = $tl.Position.TotalSeconds; $dur = ($tl.EndTime - $tl.StartTime).TotalSeconds
    if ($status -eq 'Playing') {
      $age = ([DateTimeOffset]::Now - $tl.LastUpdatedTime).TotalSeconds
      $rate = 1.0; try { if ($pb.PlaybackRate) { $rate = [double]$pb.PlaybackRate } } catch {}
      if ($age -gt 0 -and $age -lt 3600) { $pos += $age * $rate }
    }
  } catch { Log-Once ('media czas: ' + (Get-ErrText $_)) }
  if ($dur -gt 0 -and $pos -gt $dur) { $pos = $dur }
  $key = $title + '|' + $artist + '|' + $album
  $r = @{ ok = $true; has = $true; via = 'ps'; key = $key; title = $title; artist = $artist; album = $album
          status = $status; app = $app; pos = [Math]::Round([Math]::Max(0, $pos), 1); dur = [Math]::Round([Math]::Max(0, $dur), 1)
          canPrev = $canPrev; canNext = $canNext; canToggle = $canToggle }
  if ($have -ne $key) {
    if ($script:art.key -ne $key) { $script:art = @{ key = $key; b64 = ''; type = ''; tries = 0 } }
    $th = $null; try { $th = $p.Thumbnail } catch {}
    if (-not $script:art.b64 -and $th -and $script:tStream -and $script:art.tries -lt 8) {
      $script:art.tries++
      try { $a = Read-Art $th; $script:art.b64 = $a.b64; $script:art.type = $a.type } catch { Log-Once ("art: " + (Get-ErrText $_)) }
    }
    $r.art = $script:art.b64; $r.artType = $script:art.type
  }
  return $r
}
function Invoke-MediaCmd([string]$cmd) {
  if ($cmd -notin @('toggle', 'next', 'prev')) { return $false }
  $ok = $false
  if (Init-MediaCs) { try { $ok = [bool][RLMedia]::Cmd($cmd) } catch { Log-Once ('media C# polecenie: ' + (Get-ErrText $_)) } }
  if (-not $ok -and (Init-MediaCsR)) { try { $ok = [bool][RLMediaR]::Cmd($cmd) } catch { Log-Once ('media C# R polecenie: ' + (Get-ErrText $_)) } }
  if (-not $ok) {
    Init-Media
    if ($script:media) {
      try {
        $s = Get-MediaSession
        if ($s) {
          $op = $null
          if ($cmd -eq 'toggle') { $op = $s.TryTogglePlayPauseAsync() }
          elseif ($cmd -eq 'next') { $op = $s.TrySkipNextAsync() }
          elseif ($cmd -eq 'prev') { $op = $s.TrySkipPreviousAsync() }
          if ($op) { $ok = [bool](Await-WinRT $op ([bool])) }
        }
      } catch { Log-Once ('media polecenie: ' + (Get-ErrText $_)) }
    }
  }
  if (-not $ok) {
    # ostatnia deska ratunku: te same klawisze multimedialne co na klawiaturze
    try {
      $vk = @{ toggle = 0xB3; next = 0xB0; prev = 0xB1 }[$cmd]
      [RLWin]::MediaKey([byte]$vk); $ok = $true
      Log-Once 'media: polecenia ida klawiszami multimedialnymi'
    } catch { Log-Once ('media klawisz: ' + (Get-ErrText $_)) }
  }
  return $ok
}

$startupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Roblox Live.lnk'
function New-Shortcut([string]$path) {
  $ws = New-Object -ComObject WScript.Shell
  $s = $ws.CreateShortcut($path)
  $psx = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $conh = Join-Path $env:SystemRoot 'System32\conhost.exe'
  $a = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $root 'RobloxLive.ps1') + '"'
  if (Test-Path $conh) { $s.TargetPath = $conh; $s.Arguments = '--headless "' + $psx + '" ' + $a }
  else { $s.TargetPath = $psx; $s.Arguments = $a }
  $s.WorkingDirectory = $root
  $s.WindowStyle = 7
  $ico = Join-Path $root 'RobloxLive.ico'
  if (Test-Path $ico) { $s.IconLocation = $ico }
  $s.Description = 'Roblox Live'
  $s.Save()
}
function Set-Pin([bool]$on) {
  if ($script:form -and $script:isl) { $script:isl.pinned = $on; Save-Window; return }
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
  if ($path -eq '/bar/icon' -and [string]$req.QueryString['t'] -eq $token) {
    $png = $null; try { $png = [RLTaskbar]::Icon([string]$req.QueryString['k']) } catch {}
    if ($png) { Send $ctx 200 'image/png' $png } else { Send $ctx 404 'text/plain' ([Text.Encoding]::UTF8.GetBytes('')) }
    return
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
    '/show'   {
      if ($script:form) { Show-Widget }
      else { $h = [RLWin]::Find($TitlePrefix); if ($h -ne [IntPtr]::Zero) { [void][RLWin]::ShowWindow($h, 9); [void][RLWin]::SetForegroundWindow($h) } }
      SendJson $ctx @{ ok = $true }
    }
    '/update/check' { Start-UpdateCheck $ctx ([string]$req.QueryString['force'] -eq '1') }
    '/update/state' { SendJson $ctx (Get-UpdateState) }
    '/update/apply' { Start-UpdateApply $ctx }
    '/proxy'  { Start-Proxy $ctx $body }
    '/config' {
      if ($req.HttpMethod -eq 'POST') {
        Save-Config $body
        Set-Lang ([string]$body.lang)
        SendJson $ctx @{ ok = $true }
      } else {
        SendJson $ctx ([string](Get-ConfigForPage))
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
    '/media' { $mr = $null; try { $mr = Get-Media ([string]$req.QueryString['have']) } catch { $m = Get-ErrText $_; Log-Once ("media: " + $m + ' (linia ' + $_.InvocationInfo.ScriptLineNumber + ')'); $mr = @{ ok = $false; error = $m } }; SendJson $ctx $mr }
    '/media/cmd' { $ok = $false; try { $ok = Invoke-MediaCmd ([string]$body.cmd) } catch { Log ('media polecenie: ' + (Get-ErrText $_)) }; SendJson $ctx @{ ok = [bool]$ok } }
    '/live' { SendJson $ctx ([string](Get-Live $req.QueryString)) }
    '/discord/setup' {
      if (-not (Ensure-Extra)) { SendJson $ctx @{ ok = $false; error = (Tx 'Ta funkcja nie uruchomiła się na tym komputerze.' 'This feature did not start on this PC.') }; return }
      [RLDiscord]::Setup([string]$body.clientId, [string]$body.clientSecret)
      if ([RLDiscord]::ClientId -and [RLDiscord]::HasSecret) { [RLDiscord]::Start() }
      SendJson $ctx ([string][RLDiscord]::State(0))
    }
    '/volume' {
      if (-not (Ensure-Extra)) { SendJson $ctx @{ ok = $false; error = (Tx 'Ta funkcja nie uruchomiła się na tym komputerze.' 'This feature did not start on this PC.') }; return }
      if ($req.HttpMethod -eq 'POST') {
        $v = -1; if ($null -ne $body.vol) { $v = [Math]::Max(0, [Math]::Min(100, [int]$body.vol)) }
        $mu = -1; if ($null -ne $body.mute) { $mu = $(if ([bool]$body.mute) { 1 } else { 0 }) }
        SendJson $ctx ([string][RLAudio]::Set($v, $mu))
      } else { SendJson $ctx ([string][RLAudio]::Get()) }
    }
    '/bar' {
      if ($req.HttpMethod -eq 'POST') {
        $on = [bool]$body.on
        try {
          if ($on) { [void](Start-Bar) } else { Stop-Bar }
          Set-BarConfig $on
          SendJson $ctx @{ ok = $true; on = [bool]$script:bar }
        } catch { Log ('pasek: ' + $_.Exception.Message); try { Stop-Bar } catch {}; Set-BarConfig $false; SendJson $ctx @{ ok = $false; error = $_.Exception.Message } }
      } else { SendJson $ctx @{ on = [bool]$script:bar } }
    }
    '/bar/state' { if (-not $script:bar) { SendJson $ctx @{ wins = @(); pins = @() }; return }; SendJson $ctx ([string](Get-BarState)) }
    '/bar/act' { try { [RLTaskbar]::Activate([long]$body.h) } catch {}; SendJson $ctx @{ ok = $true } }
    '/bar/key' { try { [RLTaskbar]::Key([string]$body.k) } catch {}; SendJson $ctx @{ ok = $true } }
    '/bar/launch' {
      $lp = ''; try { $lp = [RLTaskbar]::PinPath([int]$body.i) } catch {}
      if ($lp -and (Test-Path -LiteralPath $lp)) { try { Start-Process -FilePath $lp } catch { Log ('pasek: ' + $_.Exception.Message) } }
      SendJson $ctx @{ ok = [bool]$lp }
    }
    '/bar/widget' { if ($script:form.Visible -and $script:form.WindowState -ne 'Minimized') { Hide-Widget } else { Show-Widget }; SendJson $ctx @{ ok = $true } }
    '/history/daily' {
      $u = [string]$req.QueryString['u']
      if ($u -notmatch '^\d{1,20}$' -or -not (Ensure-Extra)) { SendJson $ctx @{ days = @() }; return }
      $off = 0; [void][int]::TryParse([string]$req.QueryString['tz'], [ref]$off)
      SendJson $ctx ('{"days":' + [RLStats]::Daily((Join-Path $histDir "$u.csv"), $off, 35) + '}')
    }
    '/export' {
      # historia gry do pliku CSV na pulpicie (czas lokalny, gracze, wizyty, ulubione, łapki)
      $u = [string]$body.u
      if ($u -notmatch '^\d{1,20}$') { SendJson $ctx @{ ok = $false; error = 'bad universe' } 400; return }
      $src = Join-Path $histDir "$u.csv"
      if (-not (Test-Path $src)) { SendJson $ctx @{ ok = $false; error = (Tx 'Nie ma jeszcze zapisanej historii tej gry.' 'There is no saved history for this game yet.') }; return }
      $name = ([string]$body.name) -replace '[^\w\- ]', '' ; if (-not $name) { $name = $u }
      if ($name.Length -gt 40) { $name = $name.Substring(0, 40) }
      $dest = Join-Path ([Environment]::GetFolderPath('Desktop')) ('RobloxLive ' + $name.Trim() + ' ' + (Get-Date).ToString('yyyy-MM-dd') + '.csv')
      $sb = New-Object Text.StringBuilder
      [void]$sb.AppendLine((Tx 'czas;gracze;wizyty;ulubione;lapki_w_gore;lapki_w_dol' 'time;players;visits;favorites;likes;dislikes'))
      foreach ($line in [IO.File]::ReadAllLines($src)) {
        $c = $line.Split(','); $tm = 0L
        if ($c.Length -lt 2 -or -not [int64]::TryParse($c[0], [ref]$tm)) { continue }
        $loc = [DateTimeOffset]::FromUnixTimeMilliseconds($tm).ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss')
        $rest = @($c | Select-Object -Skip 1 -First 5)
        [void]$sb.AppendLine($loc + ';' + ($rest -join ';'))
      }
      [IO.File]::WriteAllText($dest, $sb.ToString(), (New-Object Text.UTF8Encoding($true)))
      try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('/select,"' + $dest + '"') } catch {}
      SendJson $ctx @{ ok = $true; file = (Split-Path $dest -Leaf) }
    }
    '/open' {
      # tylko strony Roblox, otwierane w zwykłej przeglądarce
      $ou = [string]$body.url
      if ($ou -match '^https://(www\.)?(roblox\.com|create\.roblox\.com)/[\w/\-\.\?=&%]*$') { try { Start-Process $ou } catch {} ; SendJson $ctx @{ ok = $true } } else { SendJson $ctx @{ ok = $false } 400 }
    }
    '/discord/stop' {
      if (Ensure-Extra) { [RLDiscord]::Stop([bool]$body.forget) }
      SendJson $ctx @{ ok = $true }
    }
    '/log' { $t = [string]$body.msg; if ($t.Length -gt 800) { $t = $t.Substring(0, 800) }; Log ('strona: ' + $t); SendJson $ctx @{ ok = $true } }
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
  if ($script:updTask -and $script:updTask.IsCompleted) { Finish-UpdateDownload }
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
        try { if ($p.kind -eq 'updcheck') { Finish-UpdateCheck $p } else { Finish-Proxy $p } } catch { Log ("proxy: " + $_.Exception.Message); SendJson $p.ctx @{ status = 0; error = $_.Exception.Message } }
      }
    }
  }
}

function Stop-All {
  Log 'stop'
  try { if ($script:barHidden -or (Test-Path $barPath)) { Restore-SystemBar } } catch {}
  try { $listener.Stop() } catch {}
  try { Remove-Item $lockPath -Force } catch {}
}

$url = "http://localhost:$port/?t=$token"

# ---------- okno bez ramki z WebView2 ----------
function Save-Window {
  if (-not $script:form -or $script:form.WindowState -ne 'Normal') { return }
  $b = $script:form.Bounds; $top = $script:form.TopMost
  if ($script:isl) { $b = $script:isl.normal; $top = $script:isl.pinned }   # w trybie wyspy zapisujemy zwykle okno
  try { @{ x = $b.X; y = $b.Y; w = $b.Width; h = $b.Height; top = $top } | ConvertTo-Json | Set-Content -Path $wndPath -Encoding UTF8 } catch {}
}

# ---------- wyspa: okno zmienia sie w pigulke w prawym gornym rogu ekranu ----------
$script:isl = $null; $script:anim = $null; $script:minSize = $null
function Get-WinScale { try { return [RLWin]::GetDpiForWindow($script:form.Handle) / 96.0 } catch { return 1.0 } }
function Set-WinRegion([int]$w, [int]$h, [int]$r) {
  $hw = $script:form.Handle
  if ($r -le 0) { [void][RLWin]::SetWindowRgn($hw, [IntPtr]::Zero, $true); return }
  $d = [Math]::Min(2 * $r, [Math]::Min($w, $h))
  $rg = [RLWin]::CreateRoundRectRgn(0, 0, $w + 1, $h + 1, $d, $d)   # region przejmuje Windows, nie zwalniamy go
  [void][RLWin]::SetWindowRgn($hw, $rg, $true)
}
function Set-DwmBorder([bool]$on) {
  try { $c = $(if ($on) { 0x00403A36 } else { -2 }); [void][RLWin]::DwmSetWindowAttribute($script:form.Handle, 34, [ref]$c, 4) } catch {}
}
function Start-WinAnim([System.Drawing.Rectangle]$to, [int]$r0, [int]$r1, [int]$ms, [string]$done) {
  if ($ms -le 0) {
    $script:anim = $null; $script:form.Bounds = $to; Set-WinRegion $to.Width $to.Height $r1
    if ($done -eq 'exit') { Finish-IslandExit }
    return
  }
  $script:anim = @{ from = $script:form.Bounds; to = $to; r0 = $r0; r1 = $r1; t0 = [DateTime]::Now; ms = $ms; done = $done }
  if ($script:timer) { $script:timer.Interval = 15 }
}
function Step-WinAnim {
  $a = $script:anim; if (-not $a) { return }
  $t = [Math]::Min(1.0, ([DateTime]::Now - $a.t0).TotalMilliseconds / $a.ms)
  $c1 = 0.9; $c3 = $c1 + 1; $u = $t - 1
  $e = 1 + $c3 * $u * $u * $u + $c1 * $u * $u       # lekko sprezysta krzywa, jak w iOS
  $f = $a.from; $g = $a.to
  $l = $f.Left + ($g.Left - $f.Left) * $e; $tp = $f.Top + ($g.Top - $f.Top) * $e
  $rt = $f.Right + ($g.Right - $f.Right) * $e; $bt = $f.Bottom + ($g.Bottom - $f.Bottom) * $e
  $w = [Math]::Max(40, [int][Math]::Round($rt - $l)); $h = [Math]::Max(20, [int][Math]::Round($bt - $tp))
  $r = [int][Math]::Round($a.r0 + ($a.r1 - $a.r0) * [Math]::Min(1.0, $e))
  if ($t -ge 1) { $script:anim = $null; $script:form.Bounds = $g; Set-WinRegion $g.Width $g.Height $a.r1; if ($a.done -eq 'exit') { Finish-IslandExit }; return }
  $script:form.Bounds = New-Object System.Drawing.Rectangle([int][Math]::Round($l), [int][Math]::Round($tp), $w, $h)
  Set-WinRegion $w $h $r
}
function Set-Island($m) {
  $f = $script:form; $sc = Get-WinScale
  $ms = [Math]::Max(0, [Math]::Min(1500, [int]$m.ms))
  $w = [Math]::Max(80, [int]$m.w); $h = [Math]::Max(24, [int]$m.h); $r = [Math]::Max(0, [int]$m.r)
  if ([bool]$m.on) {
    if (-not $script:isl) {
      if ($f.WindowState -ne 'Normal') { $f.WindowState = 'Normal' }
      $script:isl = @{ normal = $f.Bounds; pinned = $f.TopMost; r = [int](8 * $sc) }
      $script:minSize = $f.MinimumSize
      $f.MinimumSize = New-Object System.Drawing.Size(1, 1)
      $f.TopMost = $true
      Set-DwmBorder $false
    }
    $wa = [System.Windows.Forms.Screen]::FromRectangle($script:isl.normal).WorkingArea
    $mg = [int](10 * $sc)
    # na srodku u gory ekranu, jak wyspa w iPhonie; lx = szerokosc czesci z muzyka, ktora zostaje na srodku,
    # a reszta (rozmowa z Discorda) wystaje w prawo
    $lx = [int]$m.lx; if ($lx -le 0 -or $lx -gt $w) { $lx = $w }
    $lo = [Math]::Max(0, [int]$m.lo)   # czesc doklejona z lewej (liczba graczy)
    $x = [int]($wa.Left + ($wa.Width - $lx) / 2) - $lo
    if ($x + $w -gt $wa.Right - $mg) { $x = $wa.Right - $mg - $w }
    if ($x -lt $wa.Left + $mg) { $x = $wa.Left + $mg }
    $to = New-Object System.Drawing.Rectangle($x, ($wa.Top + $mg), $w, $h)
    $r0 = $script:isl.r; $script:isl.r = $r
    Start-WinAnim $to $r0 $r $ms ''
  } else {
    if (-not $script:isl) { return }
    Start-WinAnim $script:isl.normal $script:isl.r ([int](8 * $sc)) $ms 'exit'
  }
}
function Finish-IslandExit {
  if (-not $script:isl) { return }
  $f = $script:form
  Set-WinRegion 0 0 0
  if ($script:minSize) { $f.MinimumSize = $script:minSize }
  $f.TopMost = [bool]$script:isl.pinned
  $script:isl = $null
  Set-DwmBorder $true
  Save-Window
}

# ---------- ikona przy zegarze (zamiast przycisku na pasku zadan) ----------
function Set-PageAwake([bool]$on) {
  try { if ($script:wv.Visible -ne $on) { $script:wv.Visible = $on } } catch {}
  try { $script:wv.CoreWebView2.MemoryUsageTargetLevel = $(if ($on) { 'Normal' } else { 'Low' }) } catch {}
}
function Show-Widget {
  $f = $script:form; if (-not $f) { return }
  if (-not $f.Visible) { $f.Show() }
  if ($f.WindowState -eq 'Minimized') { $f.WindowState = 'Normal' }
  Set-PageAwake $true
  try { $f.Activate() } catch {}
}
function Hide-Widget {
  $f = $script:form; if (-not $f) { return }
  Set-PageAwake $false
  $f.Hide()
  $flag = Join-Path $data 'tray-hint.txt'
  if ($script:tray -and -not (Test-Path $flag)) {
    try {
      $script:tray.ShowBalloonTip(6000, 'Roblox Live', (Tx 'Widget działa dalej. Kliknij tę ikonę przy zegarze, żeby go pokazać.' 'The widget is still running. Click this icon by the clock to show it.'), [System.Windows.Forms.ToolTipIcon]::None)
      Set-Content -Path $flag -Value 'ok'
    } catch {}
  }
}
function Send-Page([string]$what) {
  try { $script:wv.CoreWebView2.PostWebMessageAsJson((@{ tray = $what } | ConvertTo-Json -Compress)) } catch {}
}
function New-Tray {
  $ni = New-Object System.Windows.Forms.NotifyIcon
  $ico = Join-Path $root 'RobloxLive.ico'
  try { $ni.Icon = New-Object System.Drawing.Icon($ico, [System.Windows.Forms.SystemInformation]::SmallIconSize) } catch { $ni.Icon = $script:form.Icon }
  $ni.Text = 'Roblox Live'
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  $miShow = $menu.Items.Add((Tx 'Schowaj widget' 'Hide widget'))
  $miIsl  = $menu.Items.Add((Tx 'Tryb wyspy' 'Island mode'))
  $miSet  = $menu.Items.Add((Tx 'Ustawienia' 'Settings'))
  $miUpd  = $menu.Items.Add((Tx 'Sprawdź aktualizacje' 'Check for updates'))
  $miBar  = $menu.Items.Add((Tx 'Przywróć pasek zadań Windows' 'Restore the Windows taskbar'))
  [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  $miQuit = $menu.Items.Add((Tx 'Zamknij Roblox Live' 'Quit Roblox Live'))
  $script:trayItems = @{ show = $miShow; isl = $miIsl; set = $miSet; upd = $miUpd; bar = $miBar; quit = $miQuit }
  $menu.add_Opening({
    $script:trayItems.show.Text = $(if ($script:form.Visible) { Tx 'Schowaj widget' 'Hide widget' } else { Tx 'Pokaż widget' 'Show widget' })
    $script:trayItems.isl.Text = $(if ($script:isl) { Tx 'Zwykły widget' 'Full widget' } else { Tx 'Tryb wyspy' 'Island mode' })
    $script:trayItems.set.Text = (Tx 'Ustawienia' 'Settings')
    $script:trayItems.upd.Text = (Tx 'Sprawdź aktualizacje' 'Check for updates')
    $script:trayItems.bar.Text = (Tx 'Przywróć pasek zadań Windows' 'Restore the Windows taskbar')
    $script:trayItems.bar.Visible = [bool]($script:bar -or $script:barHidden -or (Test-Path $barPath))
    $script:trayItems.quit.Text = (Tx 'Zamknij Roblox Live' 'Quit Roblox Live')
  })
  $miShow.add_Click({ if ($script:form.Visible) { Hide-Widget } else { Show-Widget } })
  $miIsl.add_Click({ Show-Widget; Send-Page 'island' })
  $miSet.add_Click({ Show-Widget; Send-Page 'settings' })
  $miUpd.add_Click({ Show-Widget; Send-Page 'update' })
  $miBar.add_Click({ try { Stop-Bar } catch {}; Set-BarConfig $false; Send-Page 'bar-off' })
  $miQuit.add_Click({ $script:form.Close() })
  $ni.ContextMenuStrip = $menu
  $ni.add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { if ($script:form.Visible -and $script:form.WindowState -ne 'Minimized') { Hide-Widget } else { Show-Widget } } })
  $ni.Visible = $true
  $script:tray = $ni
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
  $form.ShowInTaskbar = $false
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
    # menu pod prawym przyciskiem tylko w polach tekstowych (Wklej, Kopiuj), nigdzie indziej
    $st.AreDefaultContextMenusEnabled = $false
    try {
      $script:wv.CoreWebView2.add_ContextMenuRequested({ param($s2, $e2) try { if (-not $e2.ContextMenuTarget.IsEditable) { $e2.Handled = $true } } catch { $e2.Handled = $true } })
      $st.AreDefaultContextMenusEnabled = $true
    } catch { Log ('menu w polach tekstowych: ' + $_.Exception.Message) }
    # przycisk Wklej w ustawieniach czyta schowek; pozwalamy na to tylko naszej stronie
    try {
      $script:wv.CoreWebView2.add_PermissionRequested({ param($s2, $e2) try { if ([string]$e2.PermissionKind -eq 'ClipboardRead' -and ([string]$e2.Uri).StartsWith("http://localhost:$port/")) { $e2.State = [Microsoft.Web.WebView2.Core.CoreWebView2PermissionState]::Allow } } catch {} })
    } catch { Log ('schowek: ' + $_.Exception.Message) }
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
        'hello' { $pn = $f.TopMost; if ($script:isl) { $pn = [bool]$script:isl.pinned }; $script:wv.CoreWebView2.PostWebMessageAsJson((@{ host = 'wv2'; pinned = $pn; nativeDrag = [bool]$script:nativeDrag } | ConvertTo-Json -Compress)) }
        'begin' { $script:startB = $f.Bounds }
        'move'  { if (-not $script:startB -or $script:isl) { return }; $f.Location = New-Object System.Drawing.Point(($script:startB.X + [int]$m.dx), ($script:startB.Y + [int]$m.dy)) }
        'resize' {
          if (-not $script:startB -or $script:isl) { return }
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
        'min'   { Hide-Widget }
        'island' { Set-Island $m }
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
  $form.add_Shown({
    [void]$script:wv.EnsureCoreWebView2Async($null); try { New-Tray } catch { Log ("tray: " + $_.Exception.Message); $script:form.ShowInTaskbar = $true }
    # własny pasek: włącz, jeśli był włączony; po awarii albo wyłączeniu oddaj pasek Windows
    try {
      $c0 = Read-Json $cfgPath
      if ($c0 -and [bool]$c0.bar) { [void](Start-Bar) } elseif (Test-Path $barPath) { Restore-SystemBar }
    } catch { Log ('pasek przy starcie: ' + $_.Exception.Message); try { Stop-Bar } catch {} }
  })
  $form.add_FormClosing({ Save-Window; try { Stop-Bar } catch {}; try { if ($script:tray) { $script:tray.Visible = $false; $script:tray.Dispose(); $script:tray = $null } } catch {} })
  $form.add_LocationChanged({ $script:dirty = Get-Date })
  $form.add_SizeChanged({ $script:dirty = Get-Date })
  # zminimalizowane okno: strona przestaje sie rysowac i oddaje pamiec
  $form.add_Resize({
    try {
      if ($script:form.Visible) { Set-PageAwake ($script:form.WindowState -ne 'Minimized') }
    } catch {}
  })
  $script:dirty = $null

  $timer = New-Object System.Windows.Forms.Timer
  $timer.Interval = 15
  $script:timer = $timer
  $timer.add_Tick({
    try { Step-WinAnim } catch { Log ("anim: " + $_.Exception.Message); $script:anim = $null }
    try { Pump-Server } catch { Log ("pump: " + $_.Exception.Message) }
    if ($script:bar) { try { $s1 = 0L; $s2 = 0L; try { $s1 = [long]$script:form.Handle; $s2 = [long]$script:bar.Handle } catch {}; [RLTaskbar]::Track($s1, $s2); Tend-Bar } catch {} }
    $now = Get-Date
    if ($script:dirty -and ($now - $script:dirty).TotalSeconds -gt 1) { $script:dirty = $null; Save-Window }
    if ($script:quitAt -and $now -gt $script:quitAt) { $script:quitAt = $null; $script:form.Close() }
    # szybko tylko wtedy, gdy cos sie dzieje (animacja, zapytania strony); w spoczynku rzadziej
    $want = 60
    if ($script:anim -or ($now - $script:lastReq).TotalMilliseconds -lt 1500) { $want = 15 }
    elseif (-not $script:form.Visible -or $script:form.WindowState -eq 'Minimized') { $want = 150 }
    if ($script:timer.Interval -ne $want) { $script:timer.Interval = $want }
  })
  $timer.Start()
  $script:wvFailed = $false
  try { [System.Windows.Forms.Application]::Run($form) }
  finally { try { if ($script:tray) { $script:tray.Visible = $false; $script:tray.Dispose() } } catch {} }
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
    if ($script:quitAt -and (Get-Date) -gt $script:quitAt) { break }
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
