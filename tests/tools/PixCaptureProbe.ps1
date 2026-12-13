# PixCaptureProbe.ps1 - can Windows read the UO client's own pixels, and how?
#
# Reads the client window three ways and compares them:
#   - GetDC + GetPixel, as savepix does (EasyUO 1.5 and Reforged),
#   - BitBlt of the same window DC (the same source, all at once),
#   - PrintWindow with flags 0, 2 (PW_RENDERFULLCONTENT) and 3 (2 + PW_CLIENTONLY).
# It only reads windows. It writes report.txt and a PNG of each picture in the output folder.
# PrintWindow with flag 0 sends the client a WM_PRINT message (a request to draw itself); nothing else is sent.
# On client.exe (DirectDraw) PrintWindow blanks the window for a frame with every flag: a visible grey flash
# (docs/pixel-capture-analysis.md, section 7). It did not flash client_beta.exe (OpenGL).
# At the end it opens a small green test window of its own for a few seconds, to see whether
# PrintWindow waits for a busy window (-NoBusyTest leaves that out).
#
# Usage: powershell -ExecutionPolicy Bypass -File PixCaptureProbe.ps1 [-ProcessName client_beta] [-Out folder]
param([string]$ProcessName = '', [string]$Out = '', [switch]$NoBusyTest)

$code = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public static class PixProbe {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] struct BMIH {
    public uint biSize; public int biWidth, biHeight; public ushort biPlanes, biBitCount;
    public uint biCompression, biSizeImage; public int biXPelsPerMeter, biYPelsPerMeter; public uint biClrUsed, biClrImportant; }

  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern uint GetPixel(IntPtr dc, int x, int y);
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc, ref BMIH bmi, uint usage, out IntPtr bits, IntPtr sec, uint off);
  [DllImport("gdi32.dll")] static extern bool BitBlt(IntPtr d, int x, int y, int w, int h, IntPtr s, int sx, int sy, uint rop);
  [DllImport("gdi32.dll")] static extern bool GdiFlush();
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
  [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);
  [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  [DllImport("psapi.dll")] static extern bool EnumProcessModulesEx(IntPtr p, [Out] IntPtr[] mods, int cb, out int needed, uint filter);
  [DllImport("psapi.dll", CharSet = CharSet.Unicode)] static extern uint GetModuleBaseName(IntPtr p, IntPtr m, StringBuilder s, int n);

  // Every module of the process, 32-bit ones included (Process.Modules in Windows PowerShell lists only
  // the 64-bit view of a 32-bit process).
  public static List<string> Modules(uint pid) {
    List<string> res = new List<string>();
    IntPtr p = OpenProcess(0x0410, false, pid);   // PROCESS_QUERY_INFORMATION | PROCESS_VM_READ
    if (p == IntPtr.Zero) return res;
    IntPtr[] mods = new IntPtr[2048]; int needed;
    if (EnumProcessModulesEx(p, mods, IntPtr.Size * mods.Length, out needed, 3)) {   // LIST_MODULES_ALL
      int n = Math.Min(needed / IntPtr.Size, mods.Length);
      for (int i = 0; i < n; i++) { StringBuilder sb = new StringBuilder(260); GetModuleBaseName(p, mods[i], sb, 260); res.Add(sb.ToString()); }
    }
    CloseHandle(p);
    return res;
  }

  const uint SRCCOPY = 0x00CC0020;
  const int FILL = 0x00FE01FD;   // a colour a capture is unlikely to contain: pixels left untouched

  public class Img { public int W, H; public int[] Px; public IntPtr Dc, Bmp, Old, Bits; }

  static Img NewDib(int w, int h) {
    Img im = new Img(); im.W = w; im.H = h; im.Px = new int[w * h];
    BMIH bi = new BMIH(); bi.biSize = (uint)Marshal.SizeOf(typeof(BMIH)); bi.biWidth = w; bi.biHeight = -h;
    bi.biPlanes = 1; bi.biBitCount = 32; bi.biCompression = 0;
    im.Dc = CreateCompatibleDC(IntPtr.Zero);
    im.Bmp = CreateDIBSection(im.Dc, ref bi, 0, out im.Bits, IntPtr.Zero, 0);
    im.Old = SelectObject(im.Dc, im.Bmp);
    return im;
  }
  static void Fill(Img im) { for (int i = 0; i < im.Px.Length; i++) im.Px[i] = FILL; Marshal.Copy(im.Px, 0, im.Bits, im.Px.Length); }
  static void Grab(Img im) { GdiFlush(); Marshal.Copy(im.Bits, im.Px, 0, im.Px.Length); }
  static void Free(Img im) { SelectObject(im.Dc, im.Old); DeleteObject(im.Bmp); DeleteDC(im.Dc); }
  // A DIB pixel (B,G,R,X in memory) as the COLORREF GetPixel returns ($00BBGGRR).
  static uint Ref(int p) { return (uint)(((p & 0xFF) << 16) | (p & 0xFF00) | ((p >> 16) & 0xFF)); }
  static uint At(Img im, int x, int y) { return Ref(im.Px[y * im.W + x]); }

  static void SavePng(Img im, string path) {
    using (Bitmap b = new Bitmap(im.W, im.H, PixelFormat.Format32bppRgb)) {
      BitmapData d = b.LockBits(new Rectangle(0, 0, im.W, im.H), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb);
      for (int y = 0; y < im.H; y++) Marshal.Copy(im.Px, y * im.W, new IntPtr(d.Scan0.ToInt64() + (long)y * d.Stride), im.W);
      b.UnlockBits(d);
      b.Save(path, ImageFormat.Png);
    }
  }

  public static List<string> FindClients() {
    List<string> res = new List<string>();
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      StringBuilder sb = new StringBuilder(256); GetClassName(h, sb, 256);
      if (sb.ToString() == "Ultima Online" && IsWindowVisible(h)) {
        uint pid; GetWindowThreadProcessId(h, out pid);
        string name = "?"; try { name = Process.GetProcessById((int)pid).ProcessName; } catch { }
        res.Add(h.ToInt64().ToString() + " " + pid.ToString() + " " + name);
      }
      return true; }, IntPtr.Zero);
    return res;
  }

  static string Ms(Stopwatch sw) { return sw.Elapsed.TotalMilliseconds.ToString("0.00"); }
  static double Median(List<double> v) { v.Sort(); return v[v.Count / 2]; }

  // Share of grid points where capture (shifted by dx,dy) equals the reference picture.
  static double Match(Img reference, Img cap, int dx, int dy, int nx, int ny) {
    int same = 0, n = 0;
    for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
      int x = (2 * i + 1) * reference.W / (2 * nx), y = (2 * j + 1) * reference.H / (2 * ny);
      int cx = x + dx, cy = y + dy;
      if (cx < 0 || cy < 0 || cx >= cap.W || cy >= cap.H) continue;
      n++; if (reference.Px[y * reference.W + x] == cap.Px[cy * cap.W + cx]) same++;
    }
    return n == 0 ? 0 : 100.0 * same / n;
  }

  static int Distinct(Img im, int nx, int ny) {
    HashSet<int> s = new HashSet<int>();
    for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++)
      s.Add(im.Px[((2 * j + 1) * im.H / (2 * ny)) * im.W + (2 * i + 1) * im.W / (2 * nx)] & 0xFFFFFF);
    return s.Count;
  }

  public static string Run(IntPtr h, string outDir) {
    StringBuilder r = new StringBuilder();
    SetThreadDpiAwarenessContext(new IntPtr(-1));   // DPI-unaware, like EasyUO Reforged
    RECT cr, wr, fr; GetClientRect(h, out cr); GetWindowRect(h, out wr);
    int dwm = DwmGetWindowAttribute(h, 9, out fr, Marshal.SizeOf(typeof(RECT)));
    POINT o = new POINT(); ClientToScreen(h, ref o);
    int cw = cr.R, ch = cr.B;
    r.AppendLine("window " + h.ToInt64().ToString("X") + "  dpi " + GetDpiForWindow(h) + "  exstyle " + GetWindowLong(h, -20).ToString("X8")
      + "  minimized " + IsIconic(h) + "  maximized " + IsZoomed(h) + "  foreground " + (GetForegroundWindow() == h));
    r.AppendLine("client " + cw + "x" + ch + " at screen " + o.X + "," + o.Y);
    r.AppendLine("window rect " + wr.L + "," + wr.T + " - " + wr.R + "," + wr.B + " (" + (wr.R - wr.L) + "x" + (wr.B - wr.T) + ")");
    r.AppendLine("dwm frame " + (dwm == 0 ? fr.L + "," + fr.T + " - " + fr.R + "," + fr.B : "n/a"));
    if (cw <= 0 || ch <= 0 || IsIconic(h)) { r.AppendLine("the client is minimized or has no client area: nothing to read"); return r.ToString(); }

    // 1. GetPixel, as savepix does it: GetDC, GetPixel, ReleaseDC per pixel.
    int gx = 20, gy = 10; uint[] gp = new uint[gx * gy];
    Stopwatch sw = Stopwatch.StartNew();
    for (int j = 0; j < gy; j++) for (int i = 0; i < gx; i++) {
      IntPtr dc = GetDC(h);
      gp[j * gx + i] = GetPixel(dc, (2 * i + 1) * cw / (2 * gx), (2 * j + 1) * ch / (2 * gy));
      ReleaseDC(h, dc);
    }
    sw.Stop();
    r.AppendLine("GetPixel: " + (sw.Elapsed.TotalMilliseconds / (gx * gy)).ToString("0.000") + " ms per pixel (" + gx * gy + " pixels)");

    // 2. BitBlt of the window DC: the same source, the whole client area at once.
    Img bb = NewDib(cw, ch); Fill(bb);
    IntPtr wdc = GetDC(h);
    sw = Stopwatch.StartNew(); bool bok = BitBlt(bb.Dc, 0, 0, cw, ch, wdc, 0, 0, SRCCOPY); sw.Stop();
    ReleaseDC(h, wdc); Grab(bb);
    int gsame = 0;
    for (int j = 0; j < gy; j++) for (int i = 0; i < gx; i++)
      if (At(bb, (2 * i + 1) * cw / (2 * gx), (2 * j + 1) * ch / (2 * gy)) == gp[j * gx + i]) gsame++;
    r.AppendLine("BitBlt: " + (bok ? "ok" : "FAILED") + " in " + Ms(sw) + " ms; equals GetPixel at " + gsame + " of " + gx * gy
      + " points; " + Distinct(bb, 48, 27) + " distinct colours on a 48x27 grid");
    SavePng(bb, Path.Combine(outDir, "bitblt.png"));

    // 3. PrintWindow with flags 0, 2 and 3.
    uint[] flags = new uint[] { 0, 2, 3 };
    foreach (uint f in flags) {
      bool clientOnly = (f & 1) != 0;
      int w = clientOnly ? cw : wr.R - wr.L, hh = clientOnly ? ch : wr.B - wr.T;
      Img pw = NewDib(w, hh);
      List<double> times = new List<double>(); bool ok = true;
      for (int k = 0; k < 5; k++) {
        Fill(pw);
        sw = Stopwatch.StartNew(); bool b = PrintWindow(h, pw.Dc, f); sw.Stop();
        ok = ok && b; times.Add(sw.Elapsed.TotalMilliseconds);
      }
      Grab(pw);
      int untouched = 0; foreach (int p in pw.Px) if (p == FILL) untouched++;
      int ex = clientOnly ? 0 : o.X - wr.L, ey = clientOnly ? 0 : o.Y - wr.T;
      double atExp = Match(bb, pw, ex, ey, 48, 27);
      int bx = ex, by = ey; double best = atExp;
      for (int dy = ey - 40; dy <= ey + 40; dy++) for (int dx = ex - 20; dx <= ex + 20; dx++) {
        double m = Match(bb, pw, dx, dy, 48, 27); if (m > best) { best = m; bx = dx; by = dy; }
      }
      int psame = 0;
      for (int j = 0; j < gy; j++) for (int i = 0; i < gx; i++) {
        int x = (2 * i + 1) * cw / (2 * gx) + ex, y = (2 * j + 1) * ch / (2 * gy) + ey;
        if (x < w && y < hh && At(pw, x, y) == gp[j * gx + i]) psame++;
      }
      r.AppendLine("PrintWindow flags " + f + ": " + (ok ? "ok" : "FAILED") + ", " + w + "x" + hh + ", median " + Median(times).ToString("0.00")
        + " ms (min " + times[0].ToString("0.00") + ", max " + times[times.Count - 1].ToString("0.00") + ")");
      r.AppendLine("  untouched pixels " + (100.0 * untouched / pw.Px.Length).ToString("0.0") + "%; " + Distinct(pw, 48, 27) + " distinct colours on a 48x27 grid");
      r.AppendLine("  client area at " + ex + "," + ey + " in the picture: " + atExp.ToString("0.0") + "% equal to BitBlt, " + psame + " of " + gx * gy
        + " equal to GetPixel; best match " + best.ToString("0.0") + "% at " + bx + "," + by);
      SavePng(pw, Path.Combine(outDir, "printwindow" + f + ".png"));
      Free(pw);
    }
    Free(bb);
    return r.ToString();
  }

  // Does PrintWindow wait for a window whose thread is busy? Uses a test window of our own.
  public static string BusyTest() {
    StringBuilder r = new StringBuilder();
    IntPtr h = IntPtr.Zero; Form form = null;
    ManualResetEvent ready = new ManualResetEvent(false);
    Thread t = new Thread(delegate() {
      form = new Form(); form.Text = "PixCaptureProbe test"; form.StartPosition = FormStartPosition.Manual;
      form.Location = new Point(60, 60); form.Size = new Size(320, 200); form.BackColor = Color.FromArgb(20, 200, 40);
      form.ShowInTaskbar = false; form.TopMost = true;
      form.Shown += delegate { h = form.Handle; ready.Set(); };
      Application.Run(form);
    });
    t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start();
    if (!ready.WaitOne(5000)) return "busy test: the test window did not open";
    Thread.Sleep(500);
    Img im = NewDib(400, 300);
    foreach (uint f in new uint[] { 2, 0 }) {
      Stopwatch sw = Stopwatch.StartNew(); PrintWindow(h, im.Dc, f); sw.Stop();
      double idle = sw.Elapsed.TotalMilliseconds;
      form.BeginInvoke((MethodInvoker)delegate { Thread.Sleep(2000); });
      Thread.Sleep(300);
      sw = Stopwatch.StartNew(); PrintWindow(h, im.Dc, f); sw.Stop();
      r.AppendLine("busy test, PrintWindow flags " + f + ": " + idle.ToString("0.0") + " ms idle, " + sw.Elapsed.TotalMilliseconds.ToString("0.0")
        + " ms while the window's thread sleeps 2 s (about 1700 ms = it waits for the window)");
      Thread.Sleep(2000);
    }
    Free(im);
    form.BeginInvoke((MethodInvoker)delegate { form.Close(); });
    t.Join(3000);
    return r.ToString();
  }
}
'@

Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition $code

$clients = @([PixProbe]::FindClients())
if ($ProcessName) { $clients = @($clients | Where-Object { ($_ -split ' ')[2] -like $ProcessName }) }
if ($clients.Count -eq 0) { Write-Host 'No visible UO client window found (class "Ultima Online").'; exit 1 }
if ($clients.Count -gt 1) { Write-Host 'More than one client window; pick one with -ProcessName:'; $clients | ForEach-Object { Write-Host "  $_" }; exit 1 }
$hwnd, $cpid, $cname = $clients[0] -split ' '

if (-not $Out) { $Out = Join-Path (Get-Location) ('PixCaptureProbe_' + (Get-Date -Format 'yyyyMMdd_HHmmss')) }
New-Item -ItemType Directory -Force -Path $Out | Out-Null

$rep = New-Object System.Text.StringBuilder
[void]$rep.AppendLine("PixCaptureProbe $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
[void]$rep.AppendLine("Windows $([Environment]::OSVersion.Version)")
foreach ($g in @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)) { [void]$rep.AppendLine("GPU $($g.Name), driver $($g.DriverVersion)") }
[void]$rep.AppendLine("client process $cname ($cpid)")
$mods = @([PixProbe]::Modules([uint32]$cpid) | Where-Object { $_ -match '^(opengl32|nvogl|ig.*icd|atiogl|amdxx|atig|ddraw|d3d9|dxgi|d3d11|d3d12)' } | Sort-Object -Unique)
if ($mods.Count -gt 0) { [void]$rep.AppendLine("graphics modules: $($mods -join ', ')") }
else { [void]$rep.AppendLine("graphics modules: none found (or the process can't be read)") }
[void]$rep.Append([PixProbe]::Run([IntPtr][long]$hwnd, $Out))
if (-not $NoBusyTest) { [void]$rep.Append([PixProbe]::BusyTest()) }

$text = $rep.ToString()
Set-Content -LiteralPath (Join-Path $Out 'report.txt') -Value $text -Encoding UTF8
Write-Host $text
Write-Host "Written to $Out"
