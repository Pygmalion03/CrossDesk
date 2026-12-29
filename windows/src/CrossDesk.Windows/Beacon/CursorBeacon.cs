using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using CrossDesk.Core;

namespace CrossDesk.Windows.Beacon;

internal static class DiagnosticsLog
{
    private const long MaxLogBytes = 1024 * 1024;
    private static readonly object Sync = new();

    public static string LogFilePath => Path.Combine(DeskProfile.DefaultLogsDirectory, "crossdesk.log");

    public static void EnsureFileExists()
    {
        lock (Sync)
        {
            try
            {
                string? dir = Path.GetDirectoryName(LogFilePath);
                if (!string.IsNullOrEmpty(dir))
                {
                    Directory.CreateDirectory(dir);
                }
                if (!File.Exists(LogFilePath))
                {
                    File.WriteAllText(LogFilePath, string.Empty, new UTF8Encoding(false));
                }
            }
            catch
            {
                // Best-effort diagnostics log creation.
            }
        }
    }

    public static void Write(string component, string message)
    {
        lock (Sync)
        {
            try
            {
                string? dir = Path.GetDirectoryName(LogFilePath);
                if (!string.IsNullOrEmpty(dir))
                {
                    Directory.CreateDirectory(dir);
                }

                if (File.Exists(LogFilePath))
                {
                    var info = new FileInfo(LogFilePath);
                    if (info.Length > MaxLogBytes)
                    {
                        File.WriteAllText(LogFilePath, string.Empty, new UTF8Encoding(false));
                    }
                }

                string line = $"{DateTime.Now:yyyy-MM-dd HH:mm:ss.fff} [{component}] {message}{Environment.NewLine}";
                File.AppendAllText(LogFilePath, line, new UTF8Encoding(false));
            }
            catch
            {
                // Logging must never crash runtime operations.
            }
        }
    }
}

/// <summary>
/// High-DPI 60 FPS layered radar overlay for Windows cursor location feedback.
/// Keyboard hooks are owned centrally by <see cref="Kvm.NativeKvmServer"/> to guarantee
/// a single unified WH_KEYBOARD_LL hook with zero duplication or race conditions.
/// </summary>
internal static class CursorBeacon
{
    private const int BaseSize = 280;

    private const int WM_APP_PULSE_LOCAL = 0x8001;
    private const int WM_APP_PULSE_CENTER = 0x8002;
    private const int WM_APP_PULSE_AT = 0x8003;
    private const int WM_APP_QUIT = 0x8008;

    private const int WS_POPUP = unchecked((int)0x80000000);
    private const int WS_EX_TOPMOST = 0x00000008;
    private const int WS_EX_TRANSPARENT = 0x00000020;
    private const int WS_EX_TOOLWINDOW = 0x00000080;
    private const int WS_EX_LAYERED = 0x00080000;
    private const int WS_EX_NOACTIVATE = 0x08000000;
    private const int SW_HIDE = 0;
    private const uint ULW_ALPHA = 2;
    private const byte AC_SRC_OVER = 0;
    private const byte AC_SRC_ALPHA = 1;
    private static readonly IntPtr HWND_TOPMOST = new(-1);
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_SHOWWINDOW = 0x0040;

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SIZE
    {
        public int cx;
        public int cy;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct CURSORINFO
    {
        public int cbSize;
        public int flags;
        public IntPtr hCursor;
        public POINT pt;
    }

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct BLENDFUNCTION
    {
        public byte BlendOp;
        public byte BlendFlags;
        public byte SourceConstantAlpha;
        public byte AlphaFormat;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct BITMAPINFOHEADER
    {
        public uint biSize;
        public int biWidth;
        public int biHeight;
        public ushort biPlanes;
        public ushort biBitCount;
        public uint biCompression;
        public uint biSizeImage;
        public int biXPelsPerMeter;
        public int biYPelsPerMeter;
        public uint biClrUsed;
        public uint biClrImportant;
    }

    [DllImport("user32.dll")]
    private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);

    [DllImport("user32.dll")]
    private static extern bool GetCursorInfo(ref CURSORINFO pci);

    [DllImport("user32.dll")]
    private static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll")]
    private static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int index);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    [DllImport("user32.dll")]
    private static extern bool PostMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern IntPtr GetDC(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);

    [DllImport("gdi32.dll")]
    private static extern int GetDeviceCaps(IntPtr hdc, int nIndex);

    [DllImport("gdi32.dll")]
    private static extern IntPtr CreateCompatibleDC(IntPtr hDC);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteDC(IntPtr hDC);

    [DllImport("gdi32.dll")]
    private static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObj);

    [DllImport("gdi32.dll")]
    private static extern bool DeleteObject(IntPtr hObj);

    [DllImport("gdi32.dll")]
    private static extern IntPtr CreateDIBSection(
        IntPtr hdc,
        ref BITMAPINFOHEADER bmi,
        uint usage,
        out IntPtr bits,
        IntPtr hSection,
        uint offset);

    [DllImport("ntdll.dll")]
    private static extern void RtlMoveMemory(IntPtr dest, IntPtr src, IntPtr count);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UpdateLayeredWindow(
        IntPtr hwnd,
        IntPtr hdcDst,
        ref POINT pptDst,
        ref SIZE psize,
        IntPtr hdcSrc,
        ref POINT pptSrc,
        int crKey,
        ref BLENDFUNCTION pblend,
        uint dwFlags);

    // Static GC root prevents Release JIT optimization from collecting NativeWindow.
    private static BeaconWindow? _hostWindow;
    private static IntPtr _hostHandle = IntPtr.Zero;

    public static void PulseLocal(bool center)
    {
        IntPtr h = _hostHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, center ? WM_APP_PULSE_CENTER : WM_APP_PULSE_LOCAL, IntPtr.Zero, IntPtr.Zero);
        }
    }

    public static void PulseAt(int x, int y)
    {
        IntPtr h = _hostHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_PULSE_AT, new IntPtr(x), new IntPtr(y));
        }
    }

    public static void Stop()
    {
        IntPtr h = _hostHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_QUIT, IntPtr.Zero, IntPtr.Zero);
        }
    }

    public static void Start()
    {
        var thread = new Thread(() =>
        {
            try
            {
                SetThreadDpiAwarenessContext(new IntPtr(-4));
            }
            catch
            {
                // Older Windows builds may ignore thread DPI context.
            }

            var win = new BeaconWindow();
            _hostWindow = win;
            _hostHandle = win.Handle;

            DiagnosticsLog.Write("Beacon", $"Overlay started handle={_hostHandle}");

            Application.Run();
            win.Cleanup();
            _hostHandle = IntPtr.Zero;
            _hostWindow = null;
            GC.KeepAlive(win);
        })
        {
            IsBackground = true,
            Name = "CrossDesk.CursorBeacon"
        };
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
    }

    private sealed class BeaconWindow : NativeWindow
    {
        private readonly Stopwatch _clock = Stopwatch.StartNew();
        private readonly System.Windows.Forms.Timer _anim;
        private readonly float _dpiScale;
        private readonly int _pxSize;
        private long _animStartMs;
        private int _cx;
        private int _cy;
        private bool _animating;

        public BeaconWindow()
        {
            _dpiScale = ComputeScale();
            _pxSize = (int)Math.Round(BaseSize * _dpiScale);

            var cp = new CreateParams
            {
                Caption = string.Empty,
                Style = WS_POPUP,
                ExStyle = WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
                X = -_pxSize,
                Y = -_pxSize,
                Width = _pxSize,
                Height = _pxSize
            };
            CreateHandle(cp);

            DiagnosticsLog.Write("Beacon", $"Init scale={_dpiScale:F2} pxSize={_pxSize}");

            _anim = new System.Windows.Forms.Timer { Interval = 16 };
            _anim.Tick += OnTick;
        }

        public void Cleanup()
        {
            _anim.Stop();
            _anim.Dispose();
            if (Handle != IntPtr.Zero)
            {
                DestroyHandle();
            }
        }

        private static float ComputeScale()
        {
            float scale = 1.0f;
            IntPtr dc = GetDC(IntPtr.Zero);
            if (dc != IntPtr.Zero)
            {
                int dpi = GetDeviceCaps(dc, 88); // LOGPIXELSX
                ReleaseDC(IntPtr.Zero, dc);
                if (dpi >= 96)
                {
                    scale = dpi / 96.0f;
                }
            }
            if (GetSystemMetrics(0) >= 3200 && scale < 1.75f)
            {
                scale = 1.75f;
            }
            return Math.Clamp(scale, 1.0f, 2.5f);
        }

        private static bool TryVisibleCursor(out int x, out int y)
        {
            var ci = new CURSORINFO { cbSize = Marshal.SizeOf<CURSORINFO>() };
            if (GetCursorInfo(ref ci) && (ci.flags & 1) != 0)
            {
                x = ci.pt.X;
                y = ci.pt.Y;
                return true;
            }
            if (GetCursorPos(out POINT pt))
            {
                x = pt.X;
                y = pt.Y;
                return true;
            }
            x = GetSystemMetrics(0) / 2;
            y = GetSystemMetrics(1) / 2;
            return false;
        }

        private void HandlePulseLocal(bool center)
        {
            int x;
            int y;
            if (center)
            {
                x = GetSystemMetrics(0) / 2;
                y = GetSystemMetrics(1) / 2;
                SetCursorPos(x, y);
            }
            else
            {
                TryVisibleCursor(out x, out y);
            }

            DiagnosticsLog.Write("Beacon", $"PulseWindows ({x},{y}) center={center}");
            StartPulseAt(x, y);
        }

        private void StartPulseAt(int x, int y)
        {
            _cx = x;
            _cy = y;
            _animStartMs = _clock.ElapsedMilliseconds;
            _animating = true;
            SetWindowPos(
                Handle,
                HWND_TOPMOST,
                _cx - _pxSize / 2,
                _cy - _pxSize / 2,
                _pxSize,
                _pxSize,
                SWP_NOACTIVATE | SWP_SHOWWINDOW);
            bool ok = Render(0f);
            DiagnosticsLog.Write("Beacon", $"UpdateLayeredWindow ok={ok} err={(ok ? 0 : Marshal.GetLastWin32Error())}");
            _anim.Start();
        }

        private void OnTick(object? sender, EventArgs e)
        {
            if (!_animating)
            {
                _anim.Stop();
                return;
            }

            float t = (_clock.ElapsedMilliseconds - _animStartMs) / 950f;
            if (t >= 1f)
            {
                _animating = false;
                _anim.Stop();
                ShowWindow(Handle, SW_HIDE);
                return;
            }

            if (TryVisibleCursor(out int x, out int y))
            {
                _cx = x;
                _cy = y;
            }
            Render(t);
        }

        private bool Render(float t)
        {
            float ease = 1f - (float)Math.Pow(1f - t, 3);
            float fade = t < 0.72f ? 1f : Math.Max(0f, (1f - t) / 0.28f);
            float s = _dpiScale;

            using var bmp = new Bitmap(_pxSize, _pxSize, PixelFormat.Format32bppPArgb);
            using (var g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);
                float mid = _pxSize / 2f;

                // Soft emerald halo for Windows ownership radar
                float haloR = (18f + (1f - ease) * 96f) * s;
                int haloA = (int)(fade * 60);
                if (haloA > 0)
                {
                    using var haloBrush = new SolidBrush(Color.FromArgb(haloA, 45, 212, 168));
                    g.FillEllipse(haloBrush, mid - haloR, mid - haloR, haloR * 2, haloR * 2);
                }

                // Contracting precision ring (emerald outer + crisp white core)
                float outerR = (18f + (1f - ease) * 102f) * s;
                int outerA = (int)(fade * 250);
                if (outerA > 0)
                {
                    using var outerPen = new Pen(Color.FromArgb(outerA, 13, 138, 106), 8f * s);
                    g.DrawEllipse(outerPen, mid - outerR, mid - outerR, outerR * 2, outerR * 2);

                    using var whitePen = new Pen(Color.FromArgb((int)(fade * 245), 255, 255, 255), 3f * s);
                    g.DrawEllipse(whitePen, mid - outerR, mid - outerR, outerR * 2, outerR * 2);
                }

                // Expanding signal cobalt pulse ring
                float expR = (12f + ease * 88f) * s;
                int expA = (int)((1f - ease) * 230);
                if (expA > 0)
                {
                    using var expPen = new Pen(Color.FromArgb(expA, 77, 163, 255), 4f * s);
                    g.DrawEllipse(expPen, mid - expR, mid - expR, expR * 2, expR * 2);
                }

                // Center target dot
                int dotA = (int)(fade * 255);
                if (dotA > 0)
                {
                    float dr = 6f * s;
                    using var dotBrush = new SolidBrush(Color.FromArgb(dotA, 255, 255, 255));
                    g.FillEllipse(dotBrush, mid - dr, mid - dr, dr * 2, dr * 2);

                    using var dotPen = new Pen(Color.FromArgb(dotA, 13, 138, 106), 2.5f * s);
                    g.DrawEllipse(dotPen, mid - dr, mid - dr, dr * 2, dr * 2);
                }
            }

            IntPtr screenDC = GetDC(IntPtr.Zero);
            IntPtr memDC = CreateCompatibleDC(screenDC);
            var bmi = new BITMAPINFOHEADER
            {
                biSize = (uint)Marshal.SizeOf<BITMAPINFOHEADER>(),
                biWidth = _pxSize,
                biHeight = -_pxSize,
                biPlanes = 1,
                biBitCount = 32,
                biCompression = 0
            };

            IntPtr hDib = CreateDIBSection(memDC, ref bmi, 0, out IntPtr dibBits, IntPtr.Zero, 0);
            if (hDib == IntPtr.Zero || dibBits == IntPtr.Zero)
            {
                DeleteDC(memDC);
                ReleaseDC(IntPtr.Zero, screenDC);
                return false;
            }

            IntPtr oldBmp = SelectObject(memDC, hDib);
            BitmapData bd = bmp.LockBits(
                new Rectangle(0, 0, _pxSize, _pxSize),
                ImageLockMode.ReadOnly,
                PixelFormat.Format32bppPArgb);
            try
            {
                RtlMoveMemory(dibBits, bd.Scan0, new IntPtr(bd.Stride * _pxSize));
            }
            finally
            {
                bmp.UnlockBits(bd);
            }

            try
            {
                var ptDst = new POINT { X = _cx - _pxSize / 2, Y = _cy - _pxSize / 2 };
                var sz = new SIZE { cx = _pxSize, cy = _pxSize };
                var ptSrc = new POINT { X = 0, Y = 0 };
                var blend = new BLENDFUNCTION
                {
                    BlendOp = AC_SRC_OVER,
                    BlendFlags = 0,
                    SourceConstantAlpha = 255,
                    AlphaFormat = AC_SRC_ALPHA
                };
                return UpdateLayeredWindow(Handle, screenDC, ref ptDst, ref sz, memDC, ref ptSrc, 0, ref blend, ULW_ALPHA);
            }
            finally
            {
                SelectObject(memDC, oldBmp);
                DeleteObject(hDib);
                DeleteDC(memDC);
                ReleaseDC(IntPtr.Zero, screenDC);
            }
        }

        protected override void WndProc(ref Message m)
        {
            switch (m.Msg)
            {
                case WM_APP_PULSE_LOCAL:
                    HandlePulseLocal(center: false);
                    return;

                case WM_APP_PULSE_CENTER:
                    HandlePulseLocal(center: true);
                    return;

                case WM_APP_PULSE_AT:
                    StartPulseAt(unchecked((int)m.WParam.ToInt64()), unchecked((int)m.LParam.ToInt64()));
                    return;

                case WM_APP_QUIT:
                    Application.ExitThread();
                    return;
            }

            base.WndProc(ref m);
        }
    }
}
