using System.Buffers.Binary;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using CrossDesk.Core;
using CrossDesk.Windows.Beacon;
using Microsoft.Win32;

namespace CrossDesk.Windows.Kvm;

internal enum NativeKvmStatus
{
    Standby,
    Paused,
    Active,
    OnMac
}

/// <summary>
/// Built-in native Windows KVM and event-driven clipboard engine for CrossDesk v2.0.
/// Owns a single dedicated high-priority STA NativeWindow pump with:
/// - Unified WH_KEYBOARD_LL hook (local reserved safety hotkeys + remote PS/2 Set 1 forwarding)
/// - Unified WH_MOUSE_LL hook (edge crossing with corner guard &amp; dwell + remote click/wheel capture)
/// - Raw Input WM_INPUT (RIDEV_INPUTSINK) unclamped relative mouse motion with 4 ms coalescing
/// - Event-driven AddClipboardFormatListener (WM_CLIPBOARDUPDATE) with loop-free anti-echo sync
/// - SystemEvents session/power safety auto-release
/// </summary>
internal sealed class NativeKvmServer : IDisposable
{
    private const int WH_KEYBOARD_LL = 13;
    private const int WH_MOUSE_LL = 14;

    private const int WM_INPUT = 0x00FF;
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_KEYUP = 0x0101;
    private const int WM_SYSKEYDOWN = 0x0104;
    private const int WM_SYSKEYUP = 0x0105;
    private const int WM_TIMER = 0x0113;

    private const int WM_MOUSEMOVE = 0x0200;
    private const int WM_LBUTTONDOWN = 0x0201;
    private const int WM_LBUTTONUP = 0x0202;
    private const int WM_RBUTTONDOWN = 0x0204;
    private const int WM_RBUTTONUP = 0x0205;
    private const int WM_MBUTTONDOWN = 0x0207;
    private const int WM_MBUTTONUP = 0x0208;
    private const int WM_MOUSEWHEEL = 0x020A;
    private const int WM_XBUTTONDOWN = 0x020B;
    private const int WM_XBUTTONUP = 0x020C;
    private const int WM_MOUSEHWHEEL = 0x020E;
    private const int WM_CLIPBOARDUPDATE = 0x031D;

    private const int WM_APP_RETURN_FROM_MAC = 0x8010;
    private const int WM_APP_FORCE_RETURN = 0x8011;
    private const int WM_APP_APPLY_CLIPBOARD = 0x8012;
    private const int WM_APP_HOTKEY_M = 0x8013;
    private const int WM_APP_HOTKEY_F = 0x8014;
    private const int WM_APP_HOTKEY_F10 = 0x8015;
    private const int WM_APP_QUIT = 0x8016;
    private const int WM_APP_RESET_CLIPBOARD = 0x8017;

    private const int FORCE_FLAG_SEND_RELEASE = 1 << 0;
    private const int FORCE_FLAG_WARP_CENTER = 1 << 1;
    private const int FORCE_FLAG_PULSE_BEACON = 1 << 2;
    private const int FORCE_FLAG_WAS_REMOTE = 1 << 3;

    private const uint TIMER_ID_MOVE_FLUSH = 1;
    private const uint TIMER_ID_DWELL = 2;
    private const uint TIMER_ID_CLIP_READ_RETRY = 3;
    private const uint TIMER_ID_CLIP_APPLY_RETRY = 4;

    private const uint RID_INPUT = 0x10000003;
    private const uint RIM_TYPEMOUSE = 0;
    private const ushort HID_USAGE_PAGE_GENERIC = 0x01;
    private const ushort HID_USAGE_GENERIC_MOUSE = 0x02;
    private const uint RIDEV_REMOVE = 0x00000001;
    private const uint RIDEV_INPUTSINK = 0x00000100;
    private const ushort MOUSE_MOVE_ABSOLUTE = 0x01;
    private const int ERROR_INSUFFICIENT_BUFFER = 122;

    private const uint LLMHF_INJECTED = 0x00000001;
    private const uint LLMHF_LOWER_IL_INJECTED = 0x00000002;
    private const uint LLKHF_EXTENDED = 0x01;
    private const uint LLKHF_LOWER_IL_INJECTED = 0x02;
    private const uint LLKHF_INJECTED = 0x10;

    private const int SM_CXSCREEN = 0;
    private const int SM_CYSCREEN = 1;
    private const int SM_XVIRTUALSCREEN = 76;
    private const int SM_YVIRTUALSCREEN = 77;
    private const int SM_CXVIRTUALSCREEN = 78;
    private const int SM_CYVIRTUALSCREEN = 79;

    private const int WS_POPUP = unchecked((int)0x80000000);
    private const int WS_EX_TOOLWINDOW = 0x00000080;
    private const int WS_EX_NOACTIVATE = 0x08000000;

    private const int VK_SHIFT = 0x10;
    private const int VK_CONTROL = 0x11;
    private const int VK_MENU = 0x12;
    private const int VK_PAUSE = 0x13;
    private const int VK_CAPITAL = 0x14;
    private const int VK_HOME = 0x24;
    private const int VK_DELETE = 0x2E;
    private const int VK_F = 0x46;
    private const int VK_L = 0x4C;
    private const int VK_M = 0x4D;
    private const int VK_LWIN = 0x5B;
    private const int VK_RWIN = 0x5C;
    private const int VK_F10 = 0x79;
    private const int VK_LSHIFT = 0xA0;
    private const int VK_RSHIFT = 0xA1;
    private const int VK_LCONTROL = 0xA2;
    private const int VK_RCONTROL = 0xA3;
    private const int VK_LMENU = 0xA4;
    private const int VK_RMENU = 0xA5;

    private const int MoveCoalesceWindowMs = 4;
    private const int ReentryCooldownMs = 180;
    private const int MaxOutboundQueueItems = 512;
    private const int MaxClipboardRetries = 4;

    private delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RAWINPUTDEVICE
    {
        public ushort usUsagePage;
        public ushort usUsage;
        public uint dwFlags;
        public IntPtr hwndTarget;
    }

    // x64 size = 24 bytes: dwType(4) + dwSize(4) + hDevice(8) + wParam(8)
    // x86 size = 16 bytes: dwType(4) + dwSize(4) + hDevice(4) + wParam(4)
    [StructLayout(LayoutKind.Sequential)]
    private struct RAWINPUTHEADER
    {
        public uint dwType;
        public uint dwSize;
        public IntPtr hDevice;
        public IntPtr wParam;
    }

    // Exact Win32 RAWMOUSE layout (24 bytes on both x86 and x64):
    // usFlags(2) + pad(2) + ulButtons(4) + ulRawButtons(4) + lLastX(4) + lLastY(4) + ulExtraInformation(4)
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    private struct RAWMOUSE
    {
        [FieldOffset(0)] public ushort usFlags;
        [FieldOffset(4)] public uint ulButtons;
        [FieldOffset(4)] public ushort usButtonFlags;
        [FieldOffset(6)] public ushort usButtonData;
        [FieldOffset(8)] public uint ulRawButtons;
        [FieldOffset(12)] public int lLastX;
        [FieldOffset(16)] public int lLastY;
        [FieldOffset(20)] public uint ulExtraInformation;
    }

    [DllImport("user32.dll")]
    private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint dwThreadId);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnhookWindowsHookEx(IntPtr hhk);

    [DllImport("user32.dll")]
    private static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", CharSet = CharSet.Auto)]
    private static extern IntPtr GetModuleHandle(string? lpModuleName);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterRawInputDevices(
        [In] RAWINPUTDEVICE[] pRawInputDevices,
        uint uiNumDevices,
        uint cbSize);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint GetRawInputData(
        IntPtr hRawInput,
        uint uiCommand,
        [Out] byte[]? pData,
        ref uint pcbSize,
        uint cbSizeHeader);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool AddClipboardFormatListener(IntPtr hwnd);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RemoveClipboardFormatListener(IntPtr hwnd);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int nIndex);

    [DllImport("user32.dll")]
    private static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    private static extern short GetKeyState(int vKey);

    [DllImport("user32.dll")]
    private static extern uint MapVirtualKey(uint uCode, uint uMapType);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool PostMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern UIntPtr SetTimer(IntPtr hWnd, UIntPtr nIDEvent, uint uElapse, IntPtr lpTimerFunc);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool KillTimer(IntPtr hWnd, UIntPtr uIDEvent);

    [DllImport("winmm.dll")]
    private static extern uint timeBeginPeriod(uint uPeriod);

    [DllImport("winmm.dll")]
    private static extern uint timeEndPeriod(uint uPeriod);

    private readonly Func<DeskProfile> _profileProvider;
    private readonly Func<bool> _isDualModeProvider;
    private readonly Func<byte[], bool> _sendRawFrame;
    private readonly Action _onToggleMode;
    private readonly Action<bool> _onForwardBeaconToMac;
    private readonly Action<bool> _onLockChanged;
    private readonly Action _onStateChanged;

    private readonly object _outLock = new();
    private readonly Queue<(byte[] Frame, bool IsMouseMove)> _outboundQueue = new();
    private readonly AutoResetEvent _outSignal = new(false);

    private readonly object _clipboardLock = new();
    private string? _pendingRemoteClipboardText;

    private readonly ManualResetEventSlim _windowReady = new(false);
    private readonly SessionSwitchEventHandler _sessionSwitchHandler;
    private readonly PowerModeChangedEventHandler _powerModeChangedHandler;

    // Static GC roots prevent Release JIT optimization from collecting NativeWindow or hook delegates.
    private static KvmMessageWindow? _activeWindowRoot;
    private static HookProc? _staticKbHookProc;
    private static HookProc? _staticMouseHookProc;

    private Thread? _staThread;
    private Thread? _senderThread;
    private IntPtr _windowHandle = IntPtr.Zero;
    private volatile bool _disposed;
    private volatile bool _sessionConnected;
    private volatile bool _profileKvmEnabled = true;
    private volatile bool _macKvmAllowed = true;
    private volatile bool _cursorLocked;
    private volatile bool _remoteActive;

    public NativeKvmServer(
        Func<DeskProfile> profileProvider,
        Func<bool> isDualModeProvider,
        Func<byte[], bool> sendRawFrame,
        Action onToggleMode,
        Action<bool> onForwardBeaconToMac,
        Action<bool> onLockChanged,
        Action onStateChanged)
    {
        _profileProvider = profileProvider;
        _isDualModeProvider = isDualModeProvider;
        _sendRawFrame = sendRawFrame;
        _onToggleMode = onToggleMode;
        _onForwardBeaconToMac = onForwardBeaconToMac;
        _onLockChanged = onLockChanged;
        _onStateChanged = onStateChanged;

        _profileKvmEnabled = _profileProvider().Kvm.Enabled;
        _sessionSwitchHandler = OnSessionSwitch;
        _powerModeChangedHandler = OnPowerModeChanged;
    }

    public bool IsRemoteActive => _remoteActive;
    public bool IsCursorLocked => _cursorLocked;

    public NativeKvmStatus GetStatus()
    {
        if (!_sessionConnected)
        {
            return NativeKvmStatus.Standby;
        }
        if (_remoteActive)
        {
            return NativeKvmStatus.OnMac;
        }
        if (!_profileKvmEnabled || !_macKvmAllowed)
        {
            return NativeKvmStatus.Paused;
        }
        return NativeKvmStatus.Active;
    }

    public void Start()
    {
        if (_disposed || _staThread is not null)
        {
            return;
        }

        SystemEvents.SessionSwitch += _sessionSwitchHandler;
        SystemEvents.PowerModeChanged += _powerModeChangedHandler;

        _senderThread = new Thread(OutboundSenderLoop)
        {
            IsBackground = true,
            Priority = ThreadPriority.AboveNormal,
            Name = "CrossDesk.KvmSender"
        };
        _senderThread.Start();

        _staThread = new Thread(StaPumpMain)
        {
            IsBackground = true,
            Priority = ThreadPriority.AboveNormal,
            Name = "CrossDesk.NativeKvmSta"
        };
        _staThread.SetApartmentState(ApartmentState.STA);
        _staThread.Start();

        _windowReady.Wait(3000);
    }

    public void OnSessionConnected(bool profileKvmEnabled)
    {
        ClearOutboundQueue();
        _profileKvmEnabled = profileKvmEnabled;
        _macKvmAllowed = true;
        _sessionConnected = true;
        IntPtr h = _windowHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_RESET_CLIPBOARD, IntPtr.Zero, IntPtr.Zero);
        }
        _onStateChanged();
    }

    public void OnSessionDisconnected()
    {
        _sessionConnected = false;
        ClearOutboundQueue();
        ForceReturnToWindows(sendRelease: false, warpToCenter: false, pulseBeacon: false);
    }

    public void OnProfileUpdated(DeskProfile profile)
    {
        bool enabled = profile.Kvm.Enabled;
        _profileKvmEnabled = enabled;
        if (!enabled && _remoteActive)
        {
            ForceReturnToWindows(sendRelease: true, warpToCenter: true, pulseBeacon: false);
        }
        _onStateChanged();
    }

    public void SetRemoteKvmEnabled(bool enabled)
    {
        _macKvmAllowed = enabled;
        DiagnosticsLog.Write("KVM", $"Remote KVM enabled={enabled}");
        if (!enabled && _remoteActive)
        {
            ForceReturnToWindows(sendRelease: true, warpToCenter: true, pulseBeacon: false);
        }
        _onStateChanged();
    }

    public void SetCursorLocked(bool locked)
    {
        _cursorLocked = locked;
        _onStateChanged();
    }

    public void HandleReturnFromMac(byte exitEdge, ushort normY)
    {
        IntPtr h = _windowHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_RETURN_FROM_MAC, new IntPtr(exitEdge), new IntPtr(normY));
        }
        else
        {
            _remoteActive = false;
        }
    }

    public void HandleClipboardFromMac(uint seq, string text)
    {
        if (!_profileProvider().Kvm.ClipboardSync)
        {
            return;
        }
        if (string.IsNullOrEmpty(text))
        {
            return;
        }

        lock (_clipboardLock)
        {
            _pendingRemoteClipboardText = text;
        }

        IntPtr h = _windowHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_APPLY_CLIPBOARD, new IntPtr(unchecked((int)seq)), IntPtr.Zero);
        }
    }

    public void ForceReturnToWindows(bool sendRelease, bool warpToCenter = true, bool pulseBeacon = false)
    {
        bool wasRemote = _remoteActive;
        _remoteActive = false;

        int flags = 0;
        if (sendRelease) flags |= FORCE_FLAG_SEND_RELEASE;
        if (warpToCenter) flags |= FORCE_FLAG_WARP_CENTER;
        if (pulseBeacon) flags |= FORCE_FLAG_PULSE_BEACON;
        if (wasRemote) flags |= FORCE_FLAG_WAS_REMOTE;

        IntPtr h = _windowHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_FORCE_RETURN, new IntPtr(flags), IntPtr.Zero);
        }
        else if (wasRemote || warpToCenter)
        {
            var rect = GetPrimaryMonitorRect();
            SetCursorPos(rect.CenterX, rect.CenterY);
            if (pulseBeacon)
            {
                CursorBeacon.PulseAt(rect.CenterX, rect.CenterY);
            }
        }
    }

    private void OnSessionSwitch(object sender, SessionSwitchEventArgs e)
    {
        if (e.Reason is SessionSwitchReason.SessionLock
            or SessionSwitchReason.ConsoleDisconnect
            or SessionSwitchReason.RemoteDisconnect
            or SessionSwitchReason.SessionLogoff)
        {
            DiagnosticsLog.Write("KVM", $"SessionSwitch ({e.Reason}); releasing remote KVM.");
            ForceReturnToWindows(sendRelease: true, warpToCenter: false, pulseBeacon: false);
        }
    }

    private void OnPowerModeChanged(object sender, PowerModeChangedEventArgs e)
    {
        if (e.Mode == PowerModes.Suspend)
        {
            DiagnosticsLog.Write("KVM", "Power suspend; releasing remote KVM.");
            ForceReturnToWindows(sendRelease: true, warpToCenter: false, pulseBeacon: false);
        }
    }

    private bool IsKvmArmed() => _sessionConnected && _profileKvmEnabled && _macKvmAllowed && !_cursorLocked;

    private void EnqueueKvmFrame(byte[] frame, bool isMouseMove)
    {
        if (!_sessionConnected || _disposed)
        {
            return;
        }

        lock (_outLock)
        {
            if (_outboundQueue.Count >= MaxOutboundQueueItems)
            {
                // Drop excess mouse-move frames during transient stalls; never drop keys/buttons/release.
                if (isMouseMove)
                {
                    return;
                }
                while (_outboundQueue.Count >= MaxOutboundQueueItems && _outboundQueue.Peek().IsMouseMove)
                {
                    _outboundQueue.Dequeue();
                }
            }
            _outboundQueue.Enqueue((frame, isMouseMove));
        }

        try { _outSignal.Set(); } catch { }
    }

    private void ClearOutboundQueue()
    {
        lock (_outLock)
        {
            _outboundQueue.Clear();
        }
    }

    private void OutboundSenderLoop()
    {
        while (!_disposed)
        {
            (byte[] Frame, bool IsMouseMove) item;
            bool hasItem;
            lock (_outLock)
            {
                hasItem = _outboundQueue.TryDequeue(out item);
            }

            if (!hasItem)
            {
                _outSignal.WaitOne(100);
                continue;
            }

            if (!_sessionConnected)
            {
                continue;
            }

            bool ok = false;
            try
            {
                ok = _sendRawFrame(item.Frame);
            }
            catch
            {
                ok = false;
            }

            if (!ok && _remoteActive)
            {
                DiagnosticsLog.Write("KVM", "Outbound KVM frame write failed; auto-releasing cursor to Windows.");
                ForceReturnToWindows(sendRelease: false, warpToCenter: true, pulseBeacon: false);
            }
        }
    }

    private void StaPumpMain()
    {
        try
        {
            SetThreadDpiAwarenessContext(new IntPtr(-4));
        }
        catch
        {
            // Ignore on older Windows versions.
        }

        var win = new KvmMessageWindow(this);
        _activeWindowRoot = win;
        _windowHandle = win.Handle;
        _windowReady.Set();

        DiagnosticsLog.Write(
            "KVM",
            $"NativeKvmServer STA pump active handle={_windowHandle} rawHeaderSize={Marshal.SizeOf<RAWINPUTHEADER>()} rawMouseSize={Marshal.SizeOf<RAWMOUSE>()}");

        try
        {
            Application.Run();
        }
        finally
        {
            win.Cleanup();
            _windowHandle = IntPtr.Zero;
            _activeWindowRoot = null;
            _staticKbHookProc = null;
            _staticMouseHookProc = null;
            GC.KeepAlive(win);
        }
    }

    private static ScreenRect GetPrimaryMonitorRect()
    {
        int width = Math.Max(1, GetSystemMetrics(SM_CXSCREEN));
        int height = Math.Max(1, GetSystemMetrics(SM_CYSCREEN));
        return new ScreenRect(0, 0, width, height);
    }

    private static ScreenRect GetVirtualScreenRect()
    {
        int left = GetSystemMetrics(SM_XVIRTUALSCREEN);
        int top = GetSystemMetrics(SM_YVIRTUALSCREEN);
        int width = Math.Max(1, GetSystemMetrics(SM_CXVIRTUALSCREEN));
        int height = Math.Max(1, GetSystemMetrics(SM_CYVIRTUALSCREEN));
        return new ScreenRect(left, top, width, height);
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }
        _disposed = true;

        SystemEvents.SessionSwitch -= _sessionSwitchHandler;
        SystemEvents.PowerModeChanged -= _powerModeChangedHandler;

        if (_remoteActive)
        {
            _remoteActive = false;
            try
            {
                _sendRawFrame(WireProtocol.EncodeKvmReleaseAllFrame());
                _sendRawFrame(WireProtocol.EncodeKvmLeaveMacFrame());
            }
            catch
            {
                // Best-effort release on shutdown.
            }
            var rect = GetPrimaryMonitorRect();
            SetCursorPos(rect.CenterX, rect.CenterY);
        }

        _sessionConnected = false;
        ClearOutboundQueue();
        try { _outSignal.Set(); } catch { }

        IntPtr h = _windowHandle;
        if (h != IntPtr.Zero)
        {
            PostMessage(h, WM_APP_QUIT, IntPtr.Zero, IntPtr.Zero);
        }

        try { _staThread?.Join(2000); } catch { }
        try { _senderThread?.Join(1000); } catch { }

        _windowReady.Dispose();
        _outSignal.Dispose();
    }

    private sealed class KvmMessageWindow : NativeWindow
    {
        private readonly NativeKvmServer _owner;
        private readonly Stopwatch _clock = Stopwatch.StartNew();
        private readonly HashSet<uint> _heldRemoteKeys = new();
        private readonly int _rawHeaderSize;

        private byte[] _rawInputBuf = new byte[128];
        private IntPtr _kbHook = IntPtr.Zero;
        private IntPtr _mouseHook = IntPtr.Zero;
        private bool _rawInputRegistered;
        private bool _clipboardListenerAdded;
        private bool _highResTimerActive;

        // Pending Raw Input mouse delta coalescing
        private int _pendingDx;
        private int _pendingDy;
        private long _lastMoveFlushMs;
        private bool _moveFlushTimerActive;

        // Edge dwell and re-entry cooldown
        private bool _dwellActive;
        private byte _dwellEdge;
        private long _dwellStartMs;
        private ushort _dwellNormY;
        private long _reentryCooldownUntilMs;

        // Physical modifier tracking (essential when WH_KEYBOARD_LL swallows keys during remote mode)
        private bool _lCtrlDown;
        private bool _rCtrlDown;
        private bool _lAltDown;
        private bool _rAltDown;
        private bool _lShiftDown;
        private bool _rShiftDown;
        private bool _lWinDown;
        private bool _rWinDown;

        // Local hotkey latch & swallow tracking
        private bool _homeHeld;
        private bool _homeSwallowed;
        private bool _f10Held;
        private bool _f10Swallowed;
        private bool _mHeld;
        private bool _mSwallowed;
        private bool _fHeld;
        private bool _fSwallowed;
        private long _lastHotkeyFindMs = -5000;

        // Clipboard sync state (STA-thread owned)
        private uint _clipboardSeq;
        private string? _lastRemoteClipboardText;
        private string? _lastSentClipboardText;
        private int _clipReadRetries;
        private int _clipApplyRetries;
        private string? _clipApplyPendingText;

        public KvmMessageWindow(NativeKvmServer owner)
        {
            _owner = owner;
            _rawHeaderSize = Marshal.SizeOf<RAWINPUTHEADER>();

            var cp = new CreateParams
            {
                Caption = "CrossDeskNativeKvm",
                Style = WS_POPUP,
                ExStyle = WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
                X = 0,
                Y = 0,
                Width = 0,
                Height = 0
            };
            CreateHandle(cp);

            RegisterRawMouseInput();
            RegisterClipboardListener();
            InstallHooks();
        }

        private void RegisterRawMouseInput()
        {
            var devices = new[]
            {
                new RAWINPUTDEVICE
                {
                    usUsagePage = HID_USAGE_PAGE_GENERIC,
                    usUsage = HID_USAGE_GENERIC_MOUSE,
                    dwFlags = RIDEV_INPUTSINK,
                    hwndTarget = Handle
                }
            };
            _rawInputRegistered = RegisterRawInputDevices(devices, 1, (uint)Marshal.SizeOf<RAWINPUTDEVICE>());
            int err = _rawInputRegistered ? 0 : Marshal.GetLastWin32Error();
            DiagnosticsLog.Write("KVM", $"RegisterRawInputDevices ok={_rawInputRegistered} err={err}");
        }

        private void RegisterClipboardListener()
        {
            _clipboardListenerAdded = AddClipboardFormatListener(Handle);
            int err = _clipboardListenerAdded ? 0 : Marshal.GetLastWin32Error();
            DiagnosticsLog.Write("KVM", $"AddClipboardFormatListener ok={_clipboardListenerAdded} err={err}");
        }

        private void InstallHooks()
        {
            IntPtr hMod = GetModuleHandle(null);

            _staticKbHookProc = OnKeyboardHook;
            _kbHook = SetWindowsHookEx(WH_KEYBOARD_LL, _staticKbHookProc, hMod, 0);
            int kbErr = _kbHook != IntPtr.Zero ? 0 : Marshal.GetLastWin32Error();

            _staticMouseHookProc = OnMouseHook;
            _mouseHook = SetWindowsHookEx(WH_MOUSE_LL, _staticMouseHookProc, hMod, 0);
            int mouseErr = _mouseHook != IntPtr.Zero ? 0 : Marshal.GetLastWin32Error();

            DiagnosticsLog.Write(
                "KVM",
                $"Hooks installed kb={_kbHook != IntPtr.Zero}(err={kbErr}) mouse={_mouseHook != IntPtr.Zero}(err={mouseErr})");
        }

        public void Cleanup()
        {
            StopMoveFlushTimer();
            StopDwellTimer();
            if (Handle != IntPtr.Zero)
            {
                KillTimer(Handle, new UIntPtr(TIMER_ID_CLIP_READ_RETRY));
                KillTimer(Handle, new UIntPtr(TIMER_ID_CLIP_APPLY_RETRY));
            }
            EndHighResTimer();

            if (_mouseHook != IntPtr.Zero)
            {
                UnhookWindowsHookEx(_mouseHook);
                _mouseHook = IntPtr.Zero;
            }
            if (_kbHook != IntPtr.Zero)
            {
                UnhookWindowsHookEx(_kbHook);
                _kbHook = IntPtr.Zero;
            }
            if (_clipboardListenerAdded && Handle != IntPtr.Zero)
            {
                RemoveClipboardFormatListener(Handle);
                _clipboardListenerAdded = false;
            }
            if (_rawInputRegistered)
            {
                var remove = new[]
                {
                    new RAWINPUTDEVICE
                    {
                        usUsagePage = HID_USAGE_PAGE_GENERIC,
                        usUsage = HID_USAGE_GENERIC_MOUSE,
                        dwFlags = RIDEV_REMOVE,
                        hwndTarget = IntPtr.Zero
                    }
                };
                RegisterRawInputDevices(remove, 1, (uint)Marshal.SizeOf<RAWINPUTDEVICE>());
                _rawInputRegistered = false;
            }
            if (Handle != IntPtr.Zero)
            {
                DestroyHandle();
            }
        }

        private void BeginHighResTimer()
        {
            if (!_highResTimerActive)
            {
                timeBeginPeriod(1);
                _highResTimerActive = true;
            }
        }

        private void EndHighResTimer()
        {
            if (_highResTimerActive)
            {
                timeEndPeriod(1);
                _highResTimerActive = false;
            }
        }

        private void StartMoveFlushTimer()
        {
            if (!_moveFlushTimerActive && Handle != IntPtr.Zero)
            {
                SetTimer(Handle, new UIntPtr(TIMER_ID_MOVE_FLUSH), MoveCoalesceWindowMs, IntPtr.Zero);
                _moveFlushTimerActive = true;
            }
        }

        private void StopMoveFlushTimer()
        {
            if (_moveFlushTimerActive && Handle != IntPtr.Zero)
            {
                KillTimer(Handle, new UIntPtr(TIMER_ID_MOVE_FLUSH));
                _moveFlushTimerActive = false;
            }
        }

        private void StartDwellTimer()
        {
            if (Handle != IntPtr.Zero)
            {
                SetTimer(Handle, new UIntPtr(TIMER_ID_DWELL), 15, IntPtr.Zero);
            }
        }

        private void StopDwellTimer()
        {
            _dwellActive = false;
            if (Handle != IntPtr.Zero)
            {
                KillTimer(Handle, new UIntPtr(TIMER_ID_DWELL));
            }
        }

        private void ResetModifierTracking()
        {
            _lCtrlDown = false;
            _rCtrlDown = false;
            _lAltDown = false;
            _rAltDown = false;
            _lShiftDown = false;
            _rShiftDown = false;
            _lWinDown = false;
            _rWinDown = false;
        }

        private ushort CaptureCurrentModifiers()
        {
            ushort mask = 0;
            bool shift = _lShiftDown || _rShiftDown || (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
            bool ctrl = _lCtrlDown || _rCtrlDown || (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
            bool alt = _lAltDown || _rAltDown || (GetAsyncKeyState(VK_MENU) & 0x8000) != 0;
            bool super = _lWinDown || _rWinDown
                || (GetAsyncKeyState(VK_LWIN) & 0x8000) != 0
                || (GetAsyncKeyState(VK_RWIN) & 0x8000) != 0;
            bool caps = (GetKeyState(VK_CAPITAL) & 0x0001) != 0;

            if (shift) mask |= (ushort)KvmModifiers.Shift;
            if (ctrl) mask |= (ushort)KvmModifiers.Control;
            if (alt) mask |= (ushort)KvmModifiers.Alt;
            if (super) mask |= (ushort)KvmModifiers.Super;
            if (caps) mask |= (ushort)KvmModifiers.CapsLock;
            return mask;
        }

        private void FlushPendingMouseMove()
        {
            if (_pendingDx == 0 && _pendingDy == 0)
            {
                StopMoveFlushTimer();
                return;
            }

            while (_pendingDx != 0 || _pendingDy != 0)
            {
                int stepX = Math.Clamp(_pendingDx, short.MinValue, short.MaxValue);
                int stepY = Math.Clamp(_pendingDy, short.MinValue, short.MaxValue);
                _pendingDx -= stepX;
                _pendingDy -= stepY;

                byte[] frame = WireProtocol.EncodeKvmMouseMoveRelativeFrame((short)stepX, (short)stepY);
                _owner.EnqueueKvmFrame(frame, isMouseMove: true);
            }

            _lastMoveFlushMs = _clock.ElapsedMilliseconds;
            StopMoveFlushTimer();
        }

        private void EnterMac(byte entryEdge, ushort normY)
        {
            StopDwellTimer();
            _pendingDx = 0;
            _pendingDy = 0;
            _heldRemoteKeys.Clear();
            _owner._remoteActive = true;
            BeginHighResTimer();

            // Park Windows cursor at bottom-right corner of virtual desktop so it stays invisible.
            ScreenRect virtualRect = GetVirtualScreenRect();
            int parkX = virtualRect.Right - 1;
            int parkY = virtualRect.Bottom - 1;
            SetCursorPos(parkX, parkY);

            ushort mods = CaptureCurrentModifiers();
            _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmEnterMacFrame(entryEdge, normY, mods), isMouseMove: false);
            _lastMoveFlushMs = _clock.ElapsedMilliseconds;

            DiagnosticsLog.Write("KVM", $"EnterMac edge={entryEdge} normY={normY} mods=0x{mods:X2}");
            _owner._onStateChanged();
        }

        private void HandleReturnFromMacOnSta(byte exitEdge, ushort normY)
        {
            bool wasRemote = _owner._remoteActive;
            _owner._remoteActive = false;
            _pendingDx = 0;
            _pendingDy = 0;
            _heldRemoteKeys.Clear();
            ResetModifierTracking();
            StopMoveFlushTimer();
            StopDwellTimer();
            EndHighResTimer();

            _reentryCooldownUntilMs = _clock.ElapsedMilliseconds + ReentryCooldownMs;

            if (!wasRemote)
            {
                return;
            }

            DeskProfile profile = _owner._profileProvider();
            bool sharedOnRight = string.Equals(
                profile.Displays.SharedMonitor.PositionInDualMode?.Trim(),
                "right",
                StringComparison.OrdinalIgnoreCase);

            ScreenRect primaryRect = GetPrimaryMonitorRect();
            (int rx, int ry) = KvmGeometry.ComputeReturnPosition(exitEdge, normY, primaryRect, sharedOnRight);
            SetCursorPos(rx, ry);

            DiagnosticsLog.Write("KVM", $"ReturnFromMac exitEdge={exitEdge} normY={normY} -> ({rx},{ry})");
            _owner._onStateChanged();
        }

        private void HandleForceReturnOnSta(int flags)
        {
            bool sendRelease = (flags & FORCE_FLAG_SEND_RELEASE) != 0;
            bool warpToCenter = (flags & FORCE_FLAG_WARP_CENTER) != 0;
            bool pulseBeacon = (flags & FORCE_FLAG_PULSE_BEACON) != 0;
            bool wasRemote = (flags & FORCE_FLAG_WAS_REMOTE) != 0 || _owner._remoteActive;

            _owner._remoteActive = false;
            _pendingDx = 0;
            _pendingDy = 0;
            _heldRemoteKeys.Clear();
            ResetModifierTracking();
            StopMoveFlushTimer();
            StopDwellTimer();
            EndHighResTimer();

            _reentryCooldownUntilMs = _clock.ElapsedMilliseconds + ReentryCooldownMs;

            if (sendRelease && _owner._sessionConnected)
            {
                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmReleaseAllFrame(), isMouseMove: false);
                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmLeaveMacFrame(), isMouseMove: false);
            }

            if (wasRemote || warpToCenter)
            {
                ScreenRect primaryRect = GetPrimaryMonitorRect();
                SetCursorPos(primaryRect.CenterX, primaryRect.CenterY);
                if (pulseBeacon)
                {
                    CursorBeacon.PulseAt(primaryRect.CenterX, primaryRect.CenterY);
                }
            }
            else if (pulseBeacon)
            {
                CursorBeacon.PulseLocal(center: true);
            }

            if (wasRemote)
            {
                DiagnosticsLog.Write("KVM", $"ForceReturnToWindows sendRelease={sendRelease} warpToCenter={warpToCenter}");
            }
            _owner._onStateChanged();
        }

        private bool TryEvaluateCurrentEdge(int x, int y, out byte entryEdge, out ushort normY, out int switchDelayMs)
        {
            DeskProfile profile = _owner._profileProvider();
            switchDelayMs = Math.Clamp(profile.Kvm.SwitchDelayMs, 0, 2000);
            int cornerSize = Math.Clamp(profile.Kvm.SwitchCornerSize, 0, 256);
            bool sharedOnRight = string.Equals(
                profile.Displays.SharedMonitor.PositionInDualMode?.Trim(),
                "right",
                StringComparison.OrdinalIgnoreCase);

            ScreenRect primaryRect = GetPrimaryMonitorRect();
            ScreenRect virtualRect = GetVirtualScreenRect();

            bool hasWinMonitorOnLeft = virtualRect.Left < primaryRect.Left - 2;
            bool hasWinMonitorOnRight = virtualRect.Right > primaryRect.Right + 2;
            bool effectiveDual = _owner._isDualModeProvider()
                || (sharedOnRight ? hasWinMonitorOnRight : hasWinMonitorOnLeft);

            var (crossed, edge, ny) = KvmGeometry.EvaluateEdgeCrossing(
                x,
                y,
                primaryRect,
                effectiveDual,
                sharedOnRight,
                cornerSize);

            if (crossed)
            {
                bool crossingLeft = x <= primaryRect.Left;
                bool crossingRight = x >= primaryRect.Right - 1;
                if ((crossingLeft && hasWinMonitorOnLeft) || (crossingRight && hasWinMonitorOnRight))
                {
                    entryEdge = 0;
                    normY = 0;
                    return false;
                }
            }

            entryEdge = edge;
            normY = ny;
            return crossed;
        }

        private void CheckDwellTimer()
        {
            if (!_dwellActive || _owner._remoteActive || !_owner.IsKvmArmed())
            {
                StopDwellTimer();
                return;
            }

            if (!GetCursorPos(out POINT pt))
            {
                StopDwellTimer();
                return;
            }

            if (!TryEvaluateCurrentEdge(pt.X, pt.Y, out byte edge, out ushort normY, out int switchDelayMs)
                || edge != _dwellEdge)
            {
                StopDwellTimer();
                return;
            }

            _dwellNormY = normY;
            if ((_clock.ElapsedMilliseconds - _dwellStartMs) >= switchDelayMs)
            {
                EnterMac(edge, normY);
            }
        }

        private void ProcessRawInput(IntPtr hRawInput)
        {
            if (!_owner._remoteActive)
            {
                return;
            }

            uint size = (uint)_rawInputBuf.Length;
            uint copied = GetRawInputData(hRawInput, RID_INPUT, _rawInputBuf, ref size, (uint)_rawHeaderSize);
            if (copied == uint.MaxValue)
            {
                if (Marshal.GetLastWin32Error() != ERROR_INSUFFICIENT_BUFFER)
                {
                    return;
                }
                uint required = 0;
                if (GetRawInputData(hRawInput, RID_INPUT, null, ref required, (uint)_rawHeaderSize) != 0 || required == 0)
                {
                    return;
                }
                if (required > (uint)_rawInputBuf.Length)
                {
                    _rawInputBuf = new byte[required];
                }
                size = (uint)_rawInputBuf.Length;
                copied = GetRawInputData(hRawInput, RID_INPUT, _rawInputBuf, ref size, (uint)_rawHeaderSize);
                if (copied == uint.MaxValue)
                {
                    return;
                }
            }

            // RAWINPUTHEADER (24 bytes on x64, 16 on x86) + RAWMOUSE (24 bytes on both x86 and x64)
            if (copied < (uint)(_rawHeaderSize + 24))
            {
                return;
            }

            uint dwType = BinaryPrimitives.ReadUInt32LittleEndian(_rawInputBuf.AsSpan(0, 4));
            if (dwType != RIM_TYPEMOUSE)
            {
                return;
            }

            int m = _rawHeaderSize;
            ushort usFlags = BinaryPrimitives.ReadUInt16LittleEndian(_rawInputBuf.AsSpan(m + 0, 2));
            if ((usFlags & MOUSE_MOVE_ABSOLUTE) != 0)
            {
                return;
            }

            int dx = BinaryPrimitives.ReadInt32LittleEndian(_rawInputBuf.AsSpan(m + 12, 4));
            int dy = BinaryPrimitives.ReadInt32LittleEndian(_rawInputBuf.AsSpan(m + 16, 4));
            if (dx == 0 && dy == 0)
            {
                return;
            }

            _pendingDx += dx;
            _pendingDy += dy;

            if ((_clock.ElapsedMilliseconds - _lastMoveFlushMs) >= MoveCoalesceWindowMs)
            {
                FlushPendingMouseMove();
            }
            else
            {
                StartMoveFlushTimer();
            }
        }

        private IntPtr OnMouseHook(int nCode, IntPtr wParam, IntPtr lParam)
        {
            try
            {
                if (nCode >= 0)
                {
                    uint flags = unchecked((uint)Marshal.ReadInt32(lParam, 12));
                    // Never swallow injected mouse events (such as our own SetCursorPos calls).
                    if ((flags & (LLMHF_INJECTED | LLMHF_LOWER_IL_INJECTED)) != 0)
                    {
                        return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
                    }

                    int msg = unchecked((int)wParam.ToInt64());

                    if (_owner._remoteActive)
                    {
                        switch (msg)
                        {
                            case WM_MOUSEMOVE:
                                return new IntPtr(1);

                            case WM_LBUTTONDOWN:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Left, true), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_LBUTTONUP:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Left, false), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_RBUTTONDOWN:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Right, true), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_RBUTTONUP:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Right, false), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_MBUTTONDOWN:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Middle, true), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_MBUTTONUP:
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Middle, false), isMouseMove: false);
                                return new IntPtr(1);

                            case WM_XBUTTONDOWN:
                            case WM_XBUTTONUP:
                            {
                                uint mouseData = unchecked((uint)Marshal.ReadInt32(lParam, 8));
                                ushort xBtn = (ushort)((mouseData >> 16) & 0xFFFF);
                                byte? mapped = xBtn switch
                                {
                                    1 => KvmMouseButtons.Back,
                                    2 => KvmMouseButtons.Forward,
                                    _ => null
                                };
                                if (mapped.HasValue)
                                {
                                    FlushPendingMouseMove();
                                    _owner.EnqueueKvmFrame(
                                        WireProtocol.EncodeKvmMouseButtonFrame(mapped.Value, msg == WM_XBUTTONDOWN),
                                        isMouseMove: false);
                                }
                                return new IntPtr(1);
                            }

                            case WM_MOUSEWHEEL:
                            {
                                uint mouseData = unchecked((uint)Marshal.ReadInt32(lParam, 8));
                                short deltaY = unchecked((short)((mouseData >> 16) & 0xFFFF));
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseWheelFrame(0, deltaY), isMouseMove: false);
                                return new IntPtr(1);
                            }

                            case WM_MOUSEHWHEEL:
                            {
                                uint mouseData = unchecked((uint)Marshal.ReadInt32(lParam, 8));
                                short deltaX = unchecked((short)((mouseData >> 16) & 0xFFFF));
                                FlushPendingMouseMove();
                                _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmMouseWheelFrame(deltaX, 0), isMouseMove: false);
                                return new IntPtr(1);
                            }
                        }
                    }
                    else if (msg == WM_MOUSEMOVE && _owner.IsKvmArmed())
                    {
                        long now = _clock.ElapsedMilliseconds;
                        if (now < _reentryCooldownUntilMs)
                        {
                            if (_dwellActive) StopDwellTimer();
                            return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
                        }

                        int ptX = Marshal.ReadInt32(lParam, 0);
                        int ptY = Marshal.ReadInt32(lParam, 4);

                        if (TryEvaluateCurrentEdge(ptX, ptY, out byte edge, out ushort normY, out int switchDelayMs))
                        {
                            if (!_dwellActive || _dwellEdge != edge)
                            {
                                _dwellActive = true;
                                _dwellEdge = edge;
                                _dwellStartMs = now;
                                _dwellNormY = normY;
                                if (switchDelayMs <= 0)
                                {
                                    EnterMac(edge, normY);
                                    return new IntPtr(1);
                                }
                                StartDwellTimer();
                            }
                            else
                            {
                                _dwellNormY = normY;
                                if ((now - _dwellStartMs) >= switchDelayMs)
                                {
                                    EnterMac(edge, normY);
                                    return new IntPtr(1);
                                }
                            }
                        }
                        else if (_dwellActive)
                        {
                            StopDwellTimer();
                        }
                    }
                }
            }
            catch
            {
                // Never break low-level mouse hook chain.
            }

            return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
        }

        private void UpdateTrackedModifier(int vk, uint scanCode, bool isDown, bool isUp)
        {
            if (!isDown && !isUp)
            {
                return;
            }
            // Ignore synthetic AltGr LControl pre-event (0x21D) when tracking physical Left Control.
            if (vk == VK_LCONTROL && (scanCode & 0x200) != 0)
            {
                return;
            }

            bool pressed = isDown;
            switch (vk)
            {
                case VK_LCONTROL: _lCtrlDown = pressed; break;
                case VK_RCONTROL: _rCtrlDown = pressed; break;
                case VK_LMENU: _lAltDown = pressed; break;
                case VK_RMENU: _rAltDown = pressed; break;
                case VK_LSHIFT: _lShiftDown = pressed; break;
                case VK_RSHIFT: _rShiftDown = pressed; break;
                case VK_LWIN: _lWinDown = pressed; break;
                case VK_RWIN: _rWinDown = pressed; break;
            }
        }

        private IntPtr OnKeyboardHook(int nCode, IntPtr wParam, IntPtr lParam)
        {
            try
            {
                if (nCode >= 0)
                {
                    uint flags = unchecked((uint)Marshal.ReadInt32(lParam, 8));
                    if ((flags & (LLKHF_INJECTED | LLKHF_LOWER_IL_INJECTED)) != 0)
                    {
                        return CallNextHookEx(_kbHook, nCode, wParam, lParam);
                    }

                    int vk = Marshal.ReadInt32(lParam, 0);
                    uint rawScanCode = unchecked((uint)Marshal.ReadInt32(lParam, 4));
                    int msg = unchecked((int)wParam.ToInt64());
                    bool isDown = msg is WM_KEYDOWN or WM_SYSKEYDOWN;
                    bool isUp = msg is WM_KEYUP or WM_SYSKEYUP;

                    UpdateTrackedModifier(vk, rawScanCode, isDown, isUp);

                    bool isRemote = _owner._remoteActive;
                    bool ctrl = _lCtrlDown || _rCtrlDown || (!isRemote && (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0);
                    bool alt = _lAltDown || _rAltDown || (!isRemote && (GetAsyncKeyState(VK_MENU) & 0x8000) != 0);
                    bool shift = _lShiftDown || _rShiftDown || (!isRemote && (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0);
                    bool win = _lWinDown || _rWinDown
                        || (!isRemote && ((GetAsyncKeyState(VK_LWIN) & 0x8000) != 0 || (GetAsyncKeyState(VK_RWIN) & 0x8000) != 0));

                    // Security desktop & lock shortcuts: NEVER swallow; immediately release remote KVM.
                    if (isDown && ((ctrl && alt && vk == VK_DELETE) || (win && !ctrl && !alt && vk == VK_L)))
                    {
                        ResetModifierTracking();
                        if (isRemote)
                        {
                            _owner._remoteActive = false;
                            _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmReleaseAllFrame(), isMouseMove: false);
                            _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmLeaveMacFrame(), isMouseMove: false);
                            PostMessage(
                                Handle,
                                WM_APP_FORCE_RETURN,
                                new IntPtr(FORCE_FLAG_WAS_REMOTE),
                                IntPtr.Zero);
                        }
                        return CallNextHookEx(_kbHook, nCode, wParam, lParam);
                    }

                    // Release latch flags on matching key-up even if modifiers were released first.
                    if (isUp)
                    {
                        if (vk == VK_HOME)
                        {
                            _homeHeld = false;
                            if (_homeSwallowed)
                            {
                                _homeSwallowed = false;
                                return new IntPtr(1);
                            }
                        }
                        else if (vk == VK_F10)
                        {
                            _f10Held = false;
                            if (_f10Swallowed)
                            {
                                _f10Swallowed = false;
                                return new IntPtr(1);
                            }
                        }
                        else if (vk == VK_M)
                        {
                            _mHeld = false;
                            if (_mSwallowed)
                            {
                                _mSwallowed = false;
                                return new IntPtr(1);
                            }
                        }
                        else if (vk == VK_F)
                        {
                            _fHeld = false;
                            if (_fSwallowed)
                            {
                                _fSwallowed = false;
                                return new IntPtr(1);
                            }
                        }
                    }

                    // Reserved local hotkeys (always handled locally before forwarding to Mac).
                    if (isDown && ctrl && alt && !shift && !win)
                    {
                        if (vk == VK_HOME)
                        {
                            if (!_homeHeld)
                            {
                                _homeHeld = true;
                                _homeSwallowed = true;
                                bool wasRem = _owner._remoteActive;
                                _owner._remoteActive = false;
                                int f = FORCE_FLAG_SEND_RELEASE | FORCE_FLAG_WARP_CENTER | FORCE_FLAG_PULSE_BEACON
                                    | (wasRem ? FORCE_FLAG_WAS_REMOTE : 0);
                                PostMessage(Handle, WM_APP_FORCE_RETURN, new IntPtr(f), IntPtr.Zero);
                            }
                            return new IntPtr(1);
                        }

                        if (vk == VK_F10)
                        {
                            if (!_f10Held)
                            {
                                _f10Held = true;
                                _f10Swallowed = true;
                                PostMessage(Handle, WM_APP_HOTKEY_F10, IntPtr.Zero, IntPtr.Zero);
                            }
                            return new IntPtr(1);
                        }

                        if (vk == VK_M)
                        {
                            if (!_mHeld)
                            {
                                _mHeld = true;
                                _mSwallowed = true;
                                if (_owner._remoteActive)
                                {
                                    _owner._remoteActive = false;
                                    PostMessage(
                                        Handle,
                                        WM_APP_FORCE_RETURN,
                                        new IntPtr(FORCE_FLAG_SEND_RELEASE | FORCE_FLAG_WAS_REMOTE),
                                        IntPtr.Zero);
                                }
                                PostMessage(Handle, WM_APP_HOTKEY_M, IntPtr.Zero, IntPtr.Zero);
                            }
                            return new IntPtr(1);
                        }

                        if (vk == VK_F)
                        {
                            if (!_fHeld)
                            {
                                _fHeld = true;
                                _fSwallowed = true;
                                PostMessage(Handle, WM_APP_HOTKEY_F, IntPtr.Zero, IntPtr.Zero);
                            }
                            return new IntPtr(1);
                        }
                    }

                    // Forward all non-reserved physical keys to Mac while controlling remotely.
                    if (_owner._remoteActive && (isDown || isUp))
                    {
                        // Suppress synthetic AltGr LControl pre-event; forward real Right Alt (0x38, extended=1).
                        if (vk == VK_LCONTROL && (rawScanCode & 0x200) != 0)
                        {
                            return new IntPtr(1);
                        }

                        ushort scanCode = (ushort)(rawScanCode & 0xFF);
                        if (scanCode == 0 && vk != 0)
                        {
                            scanCode = (ushort)(MapVirtualKey((uint)vk, 0) & 0xFF);
                        }
                        if (vk == VK_PAUSE && scanCode == 0)
                        {
                            scanCode = 0x45;
                        }

                        bool extended = (flags & LLKHF_EXTENDED) != 0;
                        uint keyId = (uint)((extended ? 0x100 : 0) | scanCode);
                        bool isRepeat = false;
                        if (isDown)
                        {
                            isRepeat = !_heldRemoteKeys.Add(keyId);
                        }
                        else
                        {
                            _heldRemoteKeys.Remove(keyId);
                        }

                        FlushPendingMouseMove();
                        _owner.EnqueueKvmFrame(
                            WireProtocol.EncodeKvmKeyEventFrame(scanCode, extended, isDown, isRepeat),
                            isMouseMove: false);
                        return new IntPtr(1);
                    }
                }
            }
            catch
            {
                // Never break low-level keyboard hook chain.
            }

            return CallNextHookEx(_kbHook, nCode, wParam, lParam);
        }

        private void OnClipboardUpdated()
        {
            if (!_owner._sessionConnected || !_owner._profileProvider().Kvm.ClipboardSync)
            {
                return;
            }

            _clipReadRetries = 0;
            TryReadAndSendClipboard();
        }

        private void TryReadAndSendClipboard()
        {
            KillTimer(Handle, new UIntPtr(TIMER_ID_CLIP_READ_RETRY));

            if (!_owner._sessionConnected || !_owner._profileProvider().Kvm.ClipboardSync)
            {
                return;
            }

            string text;
            try
            {
                if (!Clipboard.ContainsText(TextDataFormat.UnicodeText))
                {
                    return;
                }
                text = Clipboard.GetText(TextDataFormat.UnicodeText);
            }
            catch (ExternalException)
            {
                if (_clipReadRetries < MaxClipboardRetries && Handle != IntPtr.Zero)
                {
                    _clipReadRetries++;
                    SetTimer(Handle, new UIntPtr(TIMER_ID_CLIP_READ_RETRY), 25, IntPtr.Zero);
                }
                return;
            }
            catch
            {
                return;
            }

            if (string.IsNullOrEmpty(text))
            {
                return;
            }

            if (string.Equals(text, _lastRemoteClipboardText, StringComparison.Ordinal))
            {
                return;
            }

            if (string.Equals(text, _lastSentClipboardText, StringComparison.Ordinal))
            {
                return;
            }

            int utf8Bytes = Encoding.UTF8.GetByteCount(text);
            if (utf8Bytes > WireProtocol.MaxKvmPayloadBytes - 5)
            {
                DiagnosticsLog.Write("Clipboard", $"Skipped oversized Windows clipboard text ({utf8Bytes} bytes).");
                return;
            }

            _clipboardSeq++;
            _lastSentClipboardText = text;
            _lastRemoteClipboardText = null;
            _owner.EnqueueKvmFrame(WireProtocol.EncodeKvmClipboardTextFrame(_clipboardSeq, text), isMouseMove: false);
            DiagnosticsLog.Write("Clipboard", $"Sent Windows clipboard text to Mac (seq={_clipboardSeq}, bytes={utf8Bytes}).");
        }

        private void HandleApplyRemoteClipboard()
        {
            string? text;
            lock (_owner._clipboardLock)
            {
                text = _owner._pendingRemoteClipboardText;
                _owner._pendingRemoteClipboardText = null;
            }

            if (string.IsNullOrEmpty(text) || !_owner._profileProvider().Kvm.ClipboardSync)
            {
                return;
            }

            _clipApplyPendingText = text;
            _clipApplyRetries = 0;
            TryApplyPendingClipboard();
        }

        private void TryApplyPendingClipboard()
        {
            KillTimer(Handle, new UIntPtr(TIMER_ID_CLIP_APPLY_RETRY));
            string? text = _clipApplyPendingText;
            if (string.IsNullOrEmpty(text))
            {
                return;
            }

            try
            {
                _lastRemoteClipboardText = text;
                _lastSentClipboardText = text;
                Clipboard.SetText(text, TextDataFormat.UnicodeText);
                _clipApplyPendingText = null;
                DiagnosticsLog.Write("Clipboard", $"Applied Mac clipboard text to Windows (chars={text.Length}).");
            }
            catch (ExternalException)
            {
                if (_clipApplyRetries < MaxClipboardRetries && Handle != IntPtr.Zero)
                {
                    _clipApplyRetries++;
                    SetTimer(Handle, new UIntPtr(TIMER_ID_CLIP_APPLY_RETRY), 25, IntPtr.Zero);
                }
                else
                {
                    _clipApplyPendingText = null;
                }
            }
            catch (Exception ex)
            {
                _clipApplyPendingText = null;
                DiagnosticsLog.Write("Clipboard", $"Apply Mac clipboard warning: {ex.Message}");
            }
        }

        protected override void WndProc(ref Message m)
        {
            switch (m.Msg)
            {
                case WM_INPUT:
                    ProcessRawInput(m.LParam);
                    return;

                case WM_CLIPBOARDUPDATE:
                    OnClipboardUpdated();
                    return;

                case WM_TIMER:
                {
                    uint id = unchecked((uint)m.WParam.ToInt64());
                    if (id == TIMER_ID_MOVE_FLUSH)
                    {
                        FlushPendingMouseMove();
                    }
                    else if (id == TIMER_ID_DWELL)
                    {
                        CheckDwellTimer();
                    }
                    else if (id == TIMER_ID_CLIP_READ_RETRY)
                    {
                        TryReadAndSendClipboard();
                    }
                    else if (id == TIMER_ID_CLIP_APPLY_RETRY)
                    {
                        TryApplyPendingClipboard();
                    }
                    return;
                }

                case WM_APP_RETURN_FROM_MAC:
                {
                    byte exitEdge = (byte)(m.WParam.ToInt64() & 0xFF);
                    ushort normY = (ushort)(m.LParam.ToInt64() & 0xFFFF);
                    HandleReturnFromMacOnSta(exitEdge, normY);
                    return;
                }

                case WM_APP_FORCE_RETURN:
                    HandleForceReturnOnSta(unchecked((int)m.WParam.ToInt64()));
                    return;

                case WM_APP_APPLY_CLIPBOARD:
                    HandleApplyRemoteClipboard();
                    return;

                case WM_APP_HOTKEY_F10:
                {
                    bool nextLock = !_owner._cursorLocked;
                    _owner._cursorLocked = nextLock;
                    if (nextLock && _dwellActive)
                    {
                        StopDwellTimer();
                    }
                    DiagnosticsLog.Write("KVM", $"Hotkey Ctrl+Alt+F10 cursorLocked={nextLock}");
                    ThreadPool.QueueUserWorkItem(_ => _owner._onLockChanged(nextLock));
                    _owner._onStateChanged();
                    return;
                }

                case WM_APP_HOTKEY_M:
                    DiagnosticsLog.Write("KVM", "Hotkey Ctrl+Alt+M");
                    ThreadPool.QueueUserWorkItem(_ => _owner._onToggleMode());
                    return;

                case WM_APP_HOTKEY_F:
                {
                    long now = _clock.ElapsedMilliseconds;
                    bool doubleTap = (now - _lastHotkeyFindMs) < 1200;
                    _lastHotkeyFindMs = now;
                    DiagnosticsLog.Write("KVM", $"Hotkey Ctrl+Alt+F remote={_owner._remoteActive} doubleTap={doubleTap}");
                    if (_owner._remoteActive)
                    {
                        bool center = doubleTap;
                        ThreadPool.QueueUserWorkItem(_ => _owner._onForwardBeaconToMac(center));
                    }
                    else
                    {
                        CursorBeacon.PulseLocal(center: doubleTap);
                    }
                    return;
                }

                case WM_APP_RESET_CLIPBOARD:
                    _lastRemoteClipboardText = null;
                    _lastSentClipboardText = null;
                    return;

                case WM_APP_QUIT:
                    Application.ExitThread();
                    return;
            }

            base.WndProc(ref m);
        }
    }
}
