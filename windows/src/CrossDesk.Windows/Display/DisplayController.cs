using System.Runtime.InteropServices;
using System.Text;
using CrossDesk.Core;
using CrossDesk.Windows.Audio;
using CrossDesk.Windows.Beacon;

namespace CrossDesk.Windows.Display;

internal sealed class DisplayController
{
    private const uint SDC_TOPOLOGY_EXTEND = 0x00000004;
    private const uint SDC_APPLY = 0x00000080;
    private const uint CDS_UPDATEREGISTRY = 0x00000001;
    private const uint CDS_TEST = 0x00000002;
    private const int ENUM_CURRENT_SETTINGS = -1;
    private const int DISPLAY_DEVICE_ATTACHED_TO_DESKTOP = 0x00000001;
    private const int DISPLAY_DEVICE_PRIMARY_DEVICE = 0x00000004;
    private const byte VCP_INPUT_SOURCE = 0x60;
    private const byte VCP_BRIGHTNESS = 0x10;

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct PHYSICAL_MONITOR
    {
        public IntPtr hPhysicalMonitor;

        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string szPhysicalMonitorDescription;
    }

    [DllImport("user32.dll")]
    private static extern int SetDisplayConfig(
        uint numPathArrayElements,
        IntPtr pathArray,
        uint numModeInfoArrayElements,
        IntPtr modeInfoArray,
        uint flags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplayDevices(
        string? lpDevice,
        uint iDevNum,
        byte[] lpDisplayDevice,
        uint dwFlags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettings(
        string lpszDeviceName,
        int iModeNum,
        byte[] lpDevMode);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int ChangeDisplaySettingsEx(
        string lpszDeviceName,
        byte[]? lpDevMode,
        IntPtr hwnd,
        uint dwFlags,
        IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern IntPtr MonitorFromPoint(POINT pt, uint dwFlags);

    [DllImport("user32.dll")]
    private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);

    [DllImport("dxva2.dll")]
    private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(
        IntPtr hMonitor,
        out uint pdwNumberOfPhysicalMonitors);

    [DllImport("dxva2.dll")]
    private static extern bool GetPhysicalMonitorsFromHMONITOR(
        IntPtr hMonitor,
        uint dwPhysicalMonitorArraySize,
        [Out] PHYSICAL_MONITOR[] pPhysicalMonitorArray);

    [DllImport("dxva2.dll")]
    private static extern bool DestroyPhysicalMonitors(
        uint dwPhysicalMonitorArraySize,
        [In] PHYSICAL_MONITOR[] pPhysicalMonitorArray);

    [DllImport("dxva2.dll")]
    private static extern bool SetVCPFeature(IntPtr hMonitor, byte bVCPCode, uint dwNewValue);

    [DllImport("dxva2.dll")]
    private static extern bool GetVCPFeatureAndVCPFeatureReply(
        IntPtr hMonitor,
        byte bVCPCode,
        out uint pvct,
        out uint pdwCurrentValue,
        out uint pdwMaximumValue);

    private static void PutInt32(byte[] buffer, int offset, int value)
    {
        Buffer.BlockCopy(BitConverter.GetBytes(value), 0, buffer, offset, 4);
    }

    private static string ReadUnicodeString(byte[] buffer, int offset, int maxChars)
    {
        int byteCount = Math.Min(maxChars * 2, buffer.Length - offset);
        if (byteCount <= 0)
        {
            return string.Empty;
        }
        string raw = Encoding.Unicode.GetString(buffer, offset, byteCount);
        int nul = raw.IndexOf('\0');
        return nul >= 0 ? raw.Substring(0, nul) : raw;
    }

    private static (string PhysicalDescription, bool DdcSupported) ProbePhysicalMonitor(int x, int y, int width, int height)
    {
        int probeX = x + Math.Max(10, width / 2);
        int probeY = y + Math.Max(10, height / 2);
        IntPtr hMonitor = MonitorFromPoint(new POINT { X = probeX, Y = probeY }, 0);
        if (hMonitor == IntPtr.Zero)
        {
            return (string.Empty, false);
        }

        if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out uint count) || count == 0)
        {
            return (string.Empty, false);
        }

        var list = new PHYSICAL_MONITOR[count];
        if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, list))
        {
            return (string.Empty, false);
        }

        try
        {
            string desc = string.Empty;
            bool ddcSupported = false;
            int countInt = (int)count;
            for (int i = 0; i < countInt; i++)
            {
                string candidate = (list[i].szPhysicalMonitorDescription ?? string.Empty).Trim();
                if (string.IsNullOrEmpty(desc) && !string.IsNullOrEmpty(candidate))
                {
                    desc = candidate;
                }
                if (!ddcSupported && list[i].hPhysicalMonitor != IntPtr.Zero)
                {
                    ddcSupported = GetVCPFeatureAndVCPFeatureReply(
                            list[i].hPhysicalMonitor, VCP_INPUT_SOURCE, out _, out _, out _)
                        || GetVCPFeatureAndVCPFeatureReply(
                            list[i].hPhysicalMonitor, VCP_BRIGHTNESS, out _, out _, out _);
                }
            }
            return (desc, ddcSupported);
        }
        finally
        {
            DestroyPhysicalMonitors(count, list);
        }
    }

    public List<WindowsDisplayInfo> EnumerateDisplays()
    {
        var result = new List<WindowsDisplayInfo>();
        IntPtr previousDpi = IntPtr.Zero;
        try
        {
            previousDpi = SetThreadDpiAwarenessContext(new IntPtr(-4));
        }
        catch
        {
            // Continue with default process DPI context.
        }

        try
        {
            byte[] adapter = new byte[1024];
            byte[] monitor = new byte[1024];
            byte[] devMode = new byte[220];

            for (uint i = 0; ; i++)
            {
                Array.Clear(adapter, 0, adapter.Length);
                PutInt32(adapter, 0, 840);
                if (!EnumDisplayDevices(null, i, adapter, 0))
                {
                    break;
                }

                int flags = BitConverter.ToInt32(adapter, 324);
                if ((flags & DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) == 0)
                {
                    continue;
                }

                string deviceName = ReadUnicodeString(adapter, 4, 32);
                bool isPrimary = (flags & DISPLAY_DEVICE_PRIMARY_DEVICE) != 0;

                Array.Clear(devMode, 0, devMode.Length);
                PutInt32(devMode, 68, 220);
                if (!EnumDisplaySettings(deviceName, ENUM_CURRENT_SETTINGS, devMode))
                {
                    continue;
                }

                int x = BitConverter.ToInt32(devMode, 76);
                int y = BitConverter.ToInt32(devMode, 80);
                int width = BitConverter.ToInt32(devMode, 172);
                int height = BitConverter.ToInt32(devMode, 176);

                string hardwareId = string.Empty;
                string monitorString = string.Empty;

                for (uint j = 0; ; j++)
                {
                    Array.Clear(monitor, 0, monitor.Length);
                    PutInt32(monitor, 0, 840);
                    if (!EnumDisplayDevices(deviceName, j, monitor, 0))
                    {
                        break;
                    }

                    string monId = ReadUnicodeString(monitor, 328, 128);
                    string monDesc = ReadUnicodeString(monitor, 68, 128);
                    if (string.IsNullOrEmpty(hardwareId) && !string.IsNullOrEmpty(monId))
                    {
                        hardwareId = monId;
                    }
                    if (string.IsNullOrEmpty(monitorString) && !string.IsNullOrEmpty(monDesc))
                    {
                        monitorString = monDesc;
                    }
                }

                var (physicalDesc, ddcSupported) = ProbePhysicalMonitor(x, y, width, height);
                string friendlyName = ChooseFriendlyName(physicalDesc, monitorString, deviceName);

                result.Add(new WindowsDisplayInfo
                {
                    DeviceName = deviceName,
                    HardwareId = hardwareId,
                    FriendlyName = friendlyName,
                    IsPrimary = isPrimary,
                    X = x,
                    Y = y,
                    Width = width,
                    Height = height,
                    DdcSupported = ddcSupported
                });
            }
        }
        finally
        {
            if (previousDpi != IntPtr.Zero)
            {
                try { SetThreadDpiAwarenessContext(previousDpi); } catch { }
            }
        }

        return result;
    }

    private static string ChooseFriendlyName(string physicalDesc, string monitorString, string deviceName)
    {
        if (!string.IsNullOrWhiteSpace(physicalDesc)
            && !physicalDesc.Equals("Generic PnP Monitor", StringComparison.OrdinalIgnoreCase))
        {
            return physicalDesc;
        }
        if (!string.IsNullOrWhiteSpace(monitorString)
            && !monitorString.Equals("Generic PnP Monitor", StringComparison.OrdinalIgnoreCase))
        {
            return monitorString;
        }
        if (!string.IsNullOrWhiteSpace(physicalDesc))
        {
            return physicalDesc;
        }
        return !string.IsNullOrWhiteSpace(monitorString) ? monitorString : deviceName;
    }

    private static bool MatchesMonitor(WindowsDisplayInfo info, string hardwareIdMatch, string monitorNameMatch)
    {
        bool hasHw = !string.IsNullOrWhiteSpace(hardwareIdMatch);
        bool hasName = !string.IsNullOrWhiteSpace(monitorNameMatch);
        if (!hasHw && !hasName)
        {
            return false;
        }
        if (hasHw && info.HardwareId.Contains(hardwareIdMatch.Trim(), StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }
        if (hasName && info.FriendlyName.Contains(monitorNameMatch.Trim(), StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }
        return false;
    }

    private (WindowsDisplayInfo? Primary, WindowsDisplayInfo? Shared) ResolveDisplays(DeskProfile profile)
    {
        var all = EnumerateDisplays();
        if (all.Count == 0)
        {
            return (null, null);
        }

        var primaryCfg = profile.Displays.WindowsPrimary;
        bool primaryConfigured = !string.IsNullOrWhiteSpace(primaryCfg.WindowsHardwareIdMatch)
            || !string.IsNullOrWhiteSpace(primaryCfg.WindowsMonitorNameMatch);

        WindowsDisplayInfo? primary = null;
        if (primaryConfigured)
        {
            primary = all.FirstOrDefault(d =>
                d.IsPrimary && MatchesMonitor(d, primaryCfg.WindowsHardwareIdMatch, primaryCfg.WindowsMonitorNameMatch));
            primary ??= all.FirstOrDefault(d =>
                MatchesMonitor(d, primaryCfg.WindowsHardwareIdMatch, primaryCfg.WindowsMonitorNameMatch));
        }
        else
        {
            primary = all.FirstOrDefault(d => d.IsPrimary);
        }

        if (primary is null)
        {
            return (null, null);
        }

        var sharedCfg = profile.Displays.SharedMonitor;
        bool sharedConfigured = !string.IsNullOrWhiteSpace(sharedCfg.WindowsHardwareIdMatch)
            || !string.IsNullOrWhiteSpace(sharedCfg.WindowsMonitorNameMatch);

        var candidates = all.Where(d => !string.Equals(d.DeviceName, primary.DeviceName, StringComparison.OrdinalIgnoreCase)).ToList();
        WindowsDisplayInfo? shared = sharedConfigured
            ? candidates.FirstOrDefault(d => MatchesMonitor(d, sharedCfg.WindowsHardwareIdMatch, sharedCfg.WindowsMonitorNameMatch))
            : candidates.FirstOrDefault();

        return (primary, shared);
    }

    private static int GetExpectedDualX(DeskProfile profile, WindowsDisplayInfo primary, WindowsDisplayInfo shared)
    {
        bool sharedOnRight = string.Equals(
            profile.Displays.SharedMonitor.PositionInDualMode?.Trim(),
            "right",
            StringComparison.OrdinalIgnoreCase);
        return sharedOnRight ? primary.Width : -shared.Width;
    }

    private static bool IsAtExpectedDualPosition(DeskProfile profile, WindowsDisplayInfo primary, WindowsDisplayInfo shared)
    {
        int expectedX = GetExpectedDualX(profile, primary, shared);
        return shared.X == expectedX && shared.Y == 0;
    }

    private static void ApplyMonitorPosition(WindowsDisplayInfo monitor, bool attach, int targetX)
    {
        byte[] devMode = new byte[220];
        PutInt32(devMode, 68, 220);
        // DM_POSITION (0x20) when attaching; DM_POSITION | DM_PELSWIDTH | DM_PELSHEIGHT (0x180020) with 0x0 detaches.
        PutInt32(devMode, 72, attach ? 0x20 : 0x180020);
        PutInt32(devMode, 76, attach ? targetX : 0);
        PutInt32(devMode, 80, 0);

        // Persist detach into the registry so Windows stays cleanly in single-display mode after sleep/reboot.
        uint applyFlags = attach ? 0u : CDS_UPDATEREGISTRY;
        int testResult = ChangeDisplaySettingsEx(monitor.DeviceName, devMode, IntPtr.Zero, CDS_TEST, IntPtr.Zero);
        if (testResult != 0)
        {
            throw new InvalidOperationException($"ChangeDisplaySettingsEx(CDS_TEST) failed with code {testResult}.");
        }

        int applyResult = ChangeDisplaySettingsEx(monitor.DeviceName, devMode, IntPtr.Zero, applyFlags, IntPtr.Zero);
        if (applyResult != 0)
        {
            throw new InvalidOperationException($"ChangeDisplaySettingsEx(apply) failed with code {applyResult}.");
        }
    }

    private static bool SendDdcInputSwitch(DeskProfile profile, WindowsDisplayInfo shared, bool dualMode)
    {
        int probeX = shared.X + Math.Max(10, shared.Width / 2);
        int probeY = shared.Y + Math.Max(10, shared.Height / 2);
        IntPtr hMonitor = MonitorFromPoint(new POINT { X = probeX, Y = probeY }, 0);
        if (hMonitor == IntPtr.Zero)
        {
            return false;
        }

        if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out uint count) || count == 0)
        {
            return false;
        }

        var list = new PHYSICAL_MONITOR[count];
        if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, list))
        {
            return false;
        }

        try
        {
            uint targetCode = (uint)(dualMode
                ? profile.Displays.SharedMonitor.DdcWindowsInputCode
                : profile.Displays.SharedMonitor.DdcMacInputCode);
            string nameMatch = profile.Displays.SharedMonitor.WindowsMonitorNameMatch.Trim();

            // Prefer physical handle matching configured name when available; fallback to all handles on the matched HMONITOR.
            int countInt = (int)count;
            if (!string.IsNullOrEmpty(nameMatch))
            {
                for (int i = 0; i < countInt; i++)
                {
                    string desc = list[i].szPhysicalMonitorDescription ?? string.Empty;
                    if (desc.Contains(nameMatch, StringComparison.OrdinalIgnoreCase))
                    {
                        bool ok = SetVCPFeature(list[i].hPhysicalMonitor, VCP_INPUT_SOURCE, targetCode);
                        DiagnosticsLog.Write("Display", $"SetVCPFeature(0x60 -> 0x{targetCode:X2}) matched='{desc}' ok={ok}");
                        return ok;
                    }
                }
            }

            for (int i = 0; i < countInt; i++)
            {
                if (list[i].hPhysicalMonitor == IntPtr.Zero)
                {
                    continue;
                }
                if (SetVCPFeature(list[i].hPhysicalMonitor, VCP_INPUT_SOURCE, targetCode))
                {
                    DiagnosticsLog.Write("Display", $"SetVCPFeature(0x60 -> 0x{targetCode:X2}) handle[{i}] ok=True");
                    return true;
                }
            }

            DiagnosticsLog.Write("Display", $"SetVCPFeature(0x60 -> 0x{targetCode:X2}) failed on all {count} physical handles.");
            return false;
        }
        finally
        {
            DestroyPhysicalMonitors(count, list);
        }
    }

    public int GetLayoutStatus(DeskProfile profile)
    {
        try
        {
            var (primary, shared) = ResolveDisplays(profile);
            if (primary is null)
            {
                return StatusCodes.LayoutMismatch;
            }
            if (shared is null)
            {
                return StatusCodes.LayoutDaily3Screen;
            }
            return IsAtExpectedDualPosition(profile, primary, shared)
                ? StatusCodes.LayoutWindowsDualScreen
                : StatusCodes.LayoutMismatch;
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Display", $"GetLayoutStatus error: {ex.Message}");
            return StatusCodes.LayoutMismatch;
        }
    }

    public int ApplyLayout(DeskProfile profile, bool dual, bool directAudio, WasapiBridge? audioBridge)
    {
        IntPtr previousDpi = IntPtr.Zero;
        try
        {
            previousDpi = SetThreadDpiAwarenessContext(new IntPtr(-4));
        }
        catch
        {
            // Continue with default process DPI context.
        }

        int currentStageError = StatusCodes.ErrorDisplayApplyFailed;
        try
        {
            bool managedAudioActive = audioBridge is not null && audioBridge.IsCurrentDefaultManagedDisplayAudio(profile);
            var (primary, shared) = ResolveDisplays(profile);
            if (primary is null)
            {
                DiagnosticsLog.Write("Display", "ApplyLayout failed: Windows primary display not found.");
                return StatusCodes.ErrorDisplayApplyFailed;
            }

            if (shared is null && dual)
            {
                int cfgResult = SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SDC_TOPOLOGY_EXTEND | SDC_APPLY);
                if (cfgResult != 0)
                {
                    DiagnosticsLog.Write("Display", $"SetDisplayConfig(EXTEND) failed code={cfgResult}");
                    return StatusCodes.ErrorDisplayApplyFailed;
                }

                for (int i = 0; i < 15 && shared is null; i++)
                {
                    Thread.Sleep(120);
                    (primary, shared) = ResolveDisplays(profile);
                }

                if (primary is null || shared is null)
                {
                    DiagnosticsLog.Write("Display", "ApplyLayout failed: shared monitor did not appear after extend.");
                    return StatusCodes.ErrorDisplayApplyFailed;
                }
            }

            if (shared is not null && primary is not null)
            {
                if (dual && !IsAtExpectedDualPosition(profile, primary, shared))
                {
                    int targetX = GetExpectedDualX(profile, primary, shared);
                    ApplyMonitorPosition(shared, attach: true, targetX);
                    (primary, shared) = ResolveDisplays(profile);
                    if (shared is null)
                    {
                        return StatusCodes.ErrorDisplayApplyFailed;
                    }
                }

                currentStageError = StatusCodes.ErrorDdcSwitchFailed;
                bool ddcSent = SendDdcInputSwitch(profile, shared, dual);
                if (!ddcSent)
                {
                    Thread.Sleep(650);
                    ddcSent = SendDdcInputSwitch(profile, shared, dual);
                }

                if (!ddcSent)
                {
                    if (dual)
                    {
                        try { ApplyMonitorPosition(shared, attach: false, 0); } catch { }
                    }
                    return StatusCodes.ErrorDdcSwitchFailed;
                }

                Thread.Sleep(900);
                currentStageError = StatusCodes.ErrorDisplayApplyFailed;
                if (!dual)
                {
                    ApplyMonitorPosition(shared, attach: false, 0);
                }
            }

            int expectedStatus = dual ? StatusCodes.LayoutWindowsDualScreen : StatusCodes.LayoutDaily3Screen;
            if (GetLayoutStatus(profile) != expectedStatus)
            {
                return StatusCodes.ErrorDisplayApplyFailed;
            }

            currentStageError = StatusCodes.ErrorAudioRouteFailed;
            if (managedAudioActive && audioBridge is not null)
            {
                audioBridge.RouteDefaultAudio(profile, directToSharedMonitor: dual && directAudio);
            }

            return expectedStatus;
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Display", $"ApplyLayout(dual={dual}, direct={directAudio}) failed ({currentStageError}): {ex.Message}");
            return currentStageError;
        }
        finally
        {
            if (previousDpi != IntPtr.Zero)
            {
                try { SetThreadDpiAwarenessContext(previousDpi); } catch { }
            }
        }
    }
}
