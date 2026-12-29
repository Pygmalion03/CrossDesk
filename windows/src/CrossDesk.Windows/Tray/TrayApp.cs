using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using CrossDesk.Core;
using CrossDesk.Windows.Beacon;
using CrossDesk.Windows.Kvm;
using CrossDesk.Windows.Network;
using Microsoft.Win32;

namespace CrossDesk.Windows.Tray;

internal sealed class TrayApp : ApplicationContext
{
    private const string StartupRunSubKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string StartupValueName = "CrossDesk";

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyIcon(IntPtr hIcon);

    private readonly LanHost _host;
    private readonly Control _uiInvoker;
    private readonly NotifyIcon _notifyIcon;
    private readonly ContextMenuStrip _menu;
    private readonly Font _headerFont;
    private readonly ToolStripMenuItem _statusHeaderItem;
    private readonly ToolStripMenuItem _kvmStatusItem;
    private readonly ToolStripMenuItem _detailLineItem;
    private readonly ToolStripMenuItem _returnCursorItem;
    private readonly ToolStripMenuItem _clipboardSyncItem;
    private readonly ToolStripMenuItem _switchModeItem;
    private readonly ToolStripMenuItem _dailyModeItem;
    private readonly ToolStripMenuItem _dualModeItem;
    private readonly ToolStripMenuItem _rescanItem;
    private readonly ToolStripMenuItem _openFolderItem;
    private readonly ToolStripMenuItem _viewLogItem;
    private readonly ToolStripMenuItem _startupToggleItem;
    private readonly ToolStripMenuItem _quitItem;

    private Icon? _currentIcon;
    private HostConnectionState? _lastIconState;
    private bool _disposed;

    public TrayApp(LanHost host)
    {
        _host = host;

        _uiInvoker = new Control();
        _ = _uiInvoker.Handle;

        _menu = new ContextMenuStrip();
        _headerFont = new Font(SystemFonts.MenuFont ?? SystemFonts.DefaultFont, FontStyle.Bold);

        _statusHeaderItem = new ToolStripMenuItem("CrossDesk")
        {
            Enabled = false,
            Font = _headerFont
        };
        _kvmStatusItem = new ToolStripMenuItem("Native KVM: Standby")
        {
            Enabled = false
        };
        _detailLineItem = new ToolStripMenuItem("...")
        {
            Enabled = false
        };

        _returnCursorItem = new ToolStripMenuItem(
            "Return Cursor to Windows (Ctrl+Alt+Home)",
            null,
            (_, _) => _host.ForceReturnCursorToWindows(pulseBeacon: true));

        _clipboardSyncItem = new ToolStripMenuItem(
            "Clipboard Sync",
            null,
            (_, _) => _host.ToggleClipboardSyncFromTray())
        {
            CheckOnClick = false
        };

        _dailyModeItem = new ToolStripMenuItem("Daily 3-Screen", null, (_, _) => _host.SwitchModeFromTray(dual: false));
        _dualModeItem = new ToolStripMenuItem("Windows Dual-Screen", null, (_, _) => _host.SwitchModeFromTray(dual: true));
        _switchModeItem = new ToolStripMenuItem("Switch Desktop Mode");
        _switchModeItem.DropDownItems.Add(_dailyModeItem);
        _switchModeItem.DropDownItems.Add(_dualModeItem);

        _rescanItem = new ToolStripMenuItem("Re-scan Displays & Audio", null, (_, _) => _host.ReloadCertificatesAndRescan());
        _openFolderItem = new ToolStripMenuItem("Open Config & Pairing Folder", null, (_, _) => OpenConfigFolder());
        _viewLogItem = new ToolStripMenuItem("View Diagnostics Log", null, (_, _) => OpenDiagnosticsLog());
        _startupToggleItem = new ToolStripMenuItem("Start with Windows", null, (_, _) => ToggleStartWithWindows())
        {
            CheckOnClick = false,
            Checked = IsStartWithWindowsEnabled()
        };
        _quitItem = new ToolStripMenuItem("Quit CrossDesk", null, (_, _) => QuitApplication());

        _menu.Items.Add(_statusHeaderItem);
        _menu.Items.Add(_kvmStatusItem);
        _menu.Items.Add(_detailLineItem);
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add(_returnCursorItem);
        _menu.Items.Add(_clipboardSyncItem);
        _menu.Items.Add(_switchModeItem);
        _menu.Items.Add(_rescanItem);
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add(_openFolderItem);
        _menu.Items.Add(_viewLogItem);
        _menu.Items.Add(_startupToggleItem);
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add(_quitItem);

        _notifyIcon = new NotifyIcon
        {
            ContextMenuStrip = _menu,
            Visible = false
        };
        _notifyIcon.DoubleClick += (_, _) => _host.ReloadCertificatesAndRescan();

        _host.StatusChanged += OnHostStatusChanged;
        ApplySnapshot(_host.GetStatusSnapshot());
        _notifyIcon.Visible = true;
    }

    private void OnHostStatusChanged(HostStatusSnapshot snapshot)
    {
        if (_disposed)
        {
            return;
        }
        try
        {
            if (_uiInvoker.IsHandleCreated)
            {
                _uiInvoker.BeginInvoke(new Action(() =>
                {
                    if (!_disposed)
                    {
                        ApplySnapshot(snapshot);
                    }
                }));
            }
        }
        catch
        {
            // Ignore shutdown races.
        }
    }

    private void ApplySnapshot(HostStatusSnapshot snapshot)
    {
        bool zh = string.Equals(snapshot.EffectiveLanguage, "zh", StringComparison.OrdinalIgnoreCase);

        string headerText = snapshot.State switch
        {
            HostConnectionState.Connected => zh
                ? $"CrossDesk · 已连接 ({snapshot.PeerIp})"
                : $"CrossDesk · Connected ({snapshot.PeerIp})",
            HostConnectionState.Listening => zh
                ? $"CrossDesk · 等待 Mac 连接 ({snapshot.LocalIp})"
                : $"CrossDesk · Waiting for Mac ({snapshot.LocalIp})",
            HostConnectionState.PairingRequired => zh
                ? "CrossDesk · 需要配对 (请运行 pair-windows.ps1)"
                : "CrossDesk · Pairing required (run pair-windows.ps1)",
            _ => zh
                ? "CrossDesk · 等待局域网连接..."
                : "CrossDesk · Waiting for LAN..."
        };

        string kvmStateText = snapshot.KvmStatus switch
        {
            NativeKvmStatus.OnMac => zh ? "控制 Mac 中" : "On Mac",
            NativeKvmStatus.Active => zh ? "就绪" : "Active",
            NativeKvmStatus.Paused => zh ? "已暂停" : "Paused",
            _ => zh ? "待机" : "Standby"
        };

        string lockSuffix = snapshot.CursorLocked
            ? (zh ? " (已锁定)" : " (Locked)")
            : string.Empty;

        string clipStateText = snapshot.ClipboardSyncEnabled
            ? (zh ? "开" : "On")
            : (zh ? "关" : "Off");

        string kvmLineText = zh
            ? $"内置 KVM：{kvmStateText}{lockSuffix} · 剪贴板同步：{clipStateText}"
            : $"Native KVM: {kvmStateText}{lockSuffix} · Clipboard Sync: {clipStateText}";

        string layoutLabel = snapshot.LayoutStatus switch
        {
            StatusCodes.LayoutDaily3Screen => zh ? "日常三屏" : "Daily 3-Screen",
            StatusCodes.LayoutWindowsDualScreen => zh ? "Windows 双屏" : "Windows Dual-Screen",
            _ => zh ? "待同步" : "Needs Sync"
        };

        string audioShort = snapshot.AudioSummary.Length > 28
            ? snapshot.AudioSummary.Substring(0, 25) + "..."
            : snapshot.AudioSummary;

        string detailText = zh
            ? $"布局：{layoutLabel} · 音频：{audioShort}"
            : $"Layout: {layoutLabel} · Audio: {audioShort}";

        _statusHeaderItem.Text = headerText;
        _kvmStatusItem.Text = kvmLineText;
        _detailLineItem.Text = detailText;
        _returnCursorItem.Text = zh
            ? "收回光标到 Windows (Ctrl+Alt+Home)"
            : "Return Cursor to Windows (Ctrl+Alt+Home)";
        _clipboardSyncItem.Text = zh ? "双向剪贴板同步" : "Clipboard Sync";
        _clipboardSyncItem.Checked = snapshot.ClipboardSyncEnabled;
        _switchModeItem.Text = zh ? "切换桌面模式" : "Switch Desktop Mode";
        _dailyModeItem.Text = zh ? "日常三屏" : "Daily 3-Screen";
        _dualModeItem.Text = zh ? "Windows 双屏" : "Windows Dual-Screen";
        _dailyModeItem.Checked = snapshot.LayoutStatus == StatusCodes.LayoutDaily3Screen;
        _dualModeItem.Checked = snapshot.LayoutStatus == StatusCodes.LayoutWindowsDualScreen;
        _rescanItem.Text = zh ? "重新扫描显示器与音频" : "Re-scan Displays & Audio";
        _openFolderItem.Text = zh ? "打开配置与配对目录" : "Open Config & Pairing Folder";
        _viewLogItem.Text = zh ? "查看诊断日志" : "View Diagnostics Log";
        _startupToggleItem.Text = zh ? "开机自启动" : "Start with Windows";
        _startupToggleItem.Checked = IsStartWithWindowsEnabled();
        _quitItem.Text = zh ? "退出 CrossDesk" : "Quit CrossDesk";

        string tooltip = headerText.Length > 63 ? headerText.Substring(0, 60) + "..." : headerText;
        _notifyIcon.Text = tooltip;

        if (_lastIconState != snapshot.State)
        {
            _lastIconState = snapshot.State;
            Icon nextIcon = CreateTrayIcon(snapshot.State);
            Icon? oldIcon = _currentIcon;
            _currentIcon = nextIcon;
            _notifyIcon.Icon = nextIcon;
            oldIcon?.Dispose();
        }
    }

    private static Icon CreateTrayIcon(HostConnectionState state)
    {
        const int size = 32;
        using var bmp = new Bitmap(size, size);
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(Color.Transparent);

            // Anodized dark architectural tile background
            using (var bgPath = CreateRoundedRect(new RectangleF(1f, 1f, size - 2f, size - 2f), 7f))
            using (var bgBrush = new SolidBrush(Color.FromArgb(255, 17, 21, 28)))
            using (var rimPen = new Pen(Color.FromArgb(210, 56, 66, 82), 1.25f))
            {
                g.FillPath(bgBrush, bgPath);
                g.DrawPath(rimPen, bgPath);
            }

            // Left display frame (macOS Signal Cobalt)
            using (var leftPen = new Pen(Color.FromArgb(255, 77, 163, 255), 2.1f))
            using (var leftBrush = new SolidBrush(Color.FromArgb(72, 10, 102, 194)))
            using (var leftPath = CreateRoundedRect(new RectangleF(5f, 8f, 9.5f, 12f), 2.2f))
            {
                g.FillPath(leftBrush, leftPath);
                g.DrawPath(leftPen, leftPath);
            }

            // Right display frame (Windows Precision Emerald)
            using (var rightPen = new Pen(Color.FromArgb(255, 45, 212, 168), 2.1f))
            using (var rightBrush = new SolidBrush(Color.FromArgb(72, 13, 138, 106)))
            using (var rightPath = CreateRoundedRect(new RectangleF(17.5f, 8f, 9.5f, 12f), 2.2f))
            {
                g.FillPath(rightBrush, rightPath);
                g.DrawPath(rightPen, rightPath);
            }

            // Signal bridge line connecting the two displays
            using (var bridgeBrush = new LinearGradientBrush(
                new PointF(13f, 14f),
                new PointF(19f, 14f),
                Color.FromArgb(255, 77, 163, 255),
                Color.FromArgb(255, 45, 212, 168)))
            using (var bridgePen = new Pen(bridgeBrush, 2.2f))
            {
                g.DrawLine(bridgePen, 13.5f, 14f, 18.5f, 14f);
            }

            // Status badge dot in bottom-right corner
            Color dotColor = state switch
            {
                HostConnectionState.Connected => Color.FromArgb(255, 45, 212, 168),
                HostConnectionState.Listening => Color.FromArgb(255, 77, 163, 255),
                _ => Color.FromArgb(255, 251, 191, 36)
            };

            using (var dotBg = new SolidBrush(Color.FromArgb(255, 17, 21, 28)))
            using (var dotBrush = new SolidBrush(dotColor))
            {
                g.FillEllipse(dotBg, 21.5f, 21.5f, 8.5f, 8.5f);
                g.FillEllipse(dotBrush, 22.8f, 22.8f, 5.9f, 5.9f);
            }
        }

        IntPtr hIcon = bmp.GetHicon();
        try
        {
            using Icon temp = Icon.FromHandle(hIcon);
            return (Icon)temp.Clone();
        }
        finally
        {
            DestroyIcon(hIcon);
        }
    }

    private static GraphicsPath CreateRoundedRect(RectangleF bounds, float radius)
    {
        float diameter = radius * 2f;
        var path = new GraphicsPath();
        path.AddArc(bounds.X, bounds.Y, diameter, diameter, 180, 90);
        path.AddArc(bounds.Right - diameter, bounds.Y, diameter, diameter, 270, 90);
        path.AddArc(bounds.Right - diameter, bounds.Bottom - diameter, diameter, diameter, 0, 90);
        path.AddArc(bounds.X, bounds.Bottom - diameter, diameter, diameter, 90, 90);
        path.CloseFigure();
        return path;
    }

    private static void OpenConfigFolder()
    {
        try
        {
            Directory.CreateDirectory(DeskProfile.DefaultPairingDirectory);
            Process.Start(new ProcessStartInfo("explorer.exe", $"\"{DeskProfile.DefaultDataDirectory}\"")
            {
                UseShellExecute = true
            });
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Tray", $"OpenConfigFolder error: {ex.Message}");
        }
    }

    private static void OpenDiagnosticsLog()
    {
        try
        {
            DiagnosticsLog.EnsureFileExists();
            Process.Start(new ProcessStartInfo(DiagnosticsLog.LogFilePath)
            {
                UseShellExecute = true
            });
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Tray", $"OpenDiagnosticsLog error: {ex.Message}");
        }
    }

    private static bool IsStartWithWindowsEnabled()
    {
        try
        {
            using RegistryKey? key = Registry.CurrentUser.OpenSubKey(StartupRunSubKey, writable: false);
            object? value = key?.GetValue(StartupValueName);
            return value is string s && !string.IsNullOrWhiteSpace(s);
        }
        catch
        {
            return false;
        }
    }

    private void ToggleStartWithWindows()
    {
        try
        {
            using RegistryKey? key = Registry.CurrentUser.OpenSubKey(StartupRunSubKey, writable: true);
            if (key is null)
            {
                return;
            }

            if (IsStartWithWindowsEnabled())
            {
                key.DeleteValue(StartupValueName, throwOnMissingValue: false);
                _startupToggleItem.Checked = false;
                DiagnosticsLog.Write("Tray", "Disabled Start with Windows.");
            }
            else
            {
                string? exePath = Environment.ProcessPath ?? Process.GetCurrentProcess().MainModule?.FileName;
                if (!string.IsNullOrWhiteSpace(exePath))
                {
                    key.SetValue(StartupValueName, $"\"{exePath}\"", RegistryValueKind.String);
                    _startupToggleItem.Checked = true;
                    DiagnosticsLog.Write("Tray", $"Enabled Start with Windows: {exePath}");
                }
            }
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Tray", $"ToggleStartWithWindows error: {ex.Message}");
        }
    }

    private void QuitApplication()
    {
        ExitThread();
    }

    protected override void Dispose(bool disposing)
    {
        if (!_disposed)
        {
            _disposed = true;
            if (disposing)
            {
                _host.StatusChanged -= OnHostStatusChanged;
                _notifyIcon.Visible = false;
                _notifyIcon.Dispose();
                _currentIcon?.Dispose();
                _menu.Dispose();
                _headerFont.Dispose();
                _uiInvoker.Dispose();
            }
        }
        base.Dispose(disposing);
    }
}
