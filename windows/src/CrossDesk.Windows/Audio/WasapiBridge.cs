using System.Runtime.InteropServices;
using CrossDesk.Core;
using CrossDesk.Windows.Beacon;
using Microsoft.Win32;

namespace CrossDesk.Windows.Audio;

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
internal class MMDeviceEnumeratorComObject
{
}

[ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
internal class PolicyConfigClientComObject
{
}

[ComImport, Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IPolicyConfig
{
    void Mix();
    void Format();
    void Reset();
    void SetFormat();
    void Period();
    void SetPeriod();
    void Share();
    void SetShare();
    void Property();
    void SetProperty();
    void SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string id, int role);
}

[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IMMDeviceCollection
{
    [PreserveSig]
    int GetCount(out uint count);

    [PreserveSig]
    int Item(uint index, out IMMDevice? device);
}

[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IMMDevice
{
    [PreserveSig]
    int Activate(
        ref Guid iid,
        int clsCtx,
        IntPtr activationParams,
        [MarshalAs(UnmanagedType.IUnknown)] out object? result);

    [PreserveSig]
    int OpenPropertyStore(int stgmAccess, out IntPtr store);

    [PreserveSig]
    int GetId([MarshalAs(UnmanagedType.LPWStr)] out string? id);

    [PreserveSig]
    int GetState(out uint state);
}

[ComImport, Guid("657804FA-D6AD-4496-8A60-352752AF4F89"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IAudioEndpointVolumeCallback
{
    [PreserveSig]
    int OnNotify(IntPtr pNotify);
}

[ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IAudioEndpointVolume
{
    [PreserveSig]
    int RegisterControlChangeNotify(IAudioEndpointVolumeCallback notify);

    [PreserveSig]
    int UnregisterControlChangeNotify(IAudioEndpointVolumeCallback notify);

    [PreserveSig]
    int GetChannelCount(out uint count);

    [PreserveSig]
    int SetMasterVolumeLevel(float db, IntPtr eventContext);

    [PreserveSig]
    int SetMasterVolumeLevelScalar(float level, IntPtr eventContext);

    [PreserveSig]
    int GetMasterVolumeLevel(out float db);

    [PreserveSig]
    int GetMasterVolumeLevelScalar(out float level);

    [PreserveSig]
    int SetChannelVolumeLevel(uint channel, float db, IntPtr eventContext);

    [PreserveSig]
    int SetChannelVolumeLevelScalar(uint channel, float level, IntPtr eventContext);

    [PreserveSig]
    int GetChannelVolumeLevel(uint channel, out float db);

    [PreserveSig]
    int GetChannelVolumeLevelScalar(uint channel, out float level);

    [PreserveSig]
    int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, IntPtr eventContext);

    [PreserveSig]
    int GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
}

[StructLayout(LayoutKind.Sequential)]
internal struct PropertyKey
{
    public Guid FormatId;
    public uint PropertyId;
}

[ComImport, Guid("7991EEC9-7E89-4D85-8390-6C703CEC60C0"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IMMNotificationClient
{
    [PreserveSig]
    int OnDeviceStateChanged([MarshalAs(UnmanagedType.LPWStr)] string id, uint state);

    [PreserveSig]
    int OnDeviceAdded([MarshalAs(UnmanagedType.LPWStr)] string id);

    [PreserveSig]
    int OnDeviceRemoved([MarshalAs(UnmanagedType.LPWStr)] string id);

    [PreserveSig]
    int OnDefaultDeviceChanged(int flow, int role, [MarshalAs(UnmanagedType.LPWStr)] string? id);

    [PreserveSig]
    int OnPropertyValueChanged([MarshalAs(UnmanagedType.LPWStr)] string id, PropertyKey key);
}

[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IMMDeviceEnumerator
{
    [PreserveSig]
    int EnumAudioEndpoints(int flow, int stateMask, out IMMDeviceCollection? collection);

    [PreserveSig]
    int GetDefaultAudioEndpoint(int flow, int role, out IMMDevice? device);

    [PreserveSig]
    int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice? device);

    [PreserveSig]
    int RegisterEndpointNotificationCallback(IMMNotificationClient client);

    [PreserveSig]
    int UnregisterEndpointNotificationCallback(IMMNotificationClient client);
}

[ComImport, Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IAudioClient
{
    void Initialize(int shareMode, int streamFlags, long bufferDuration, long periodicity, IntPtr format, IntPtr sessionGuid);
    void GetBufferSize(out uint numBufferFrames);
    void GetStreamLatency(out long latency);
    void GetCurrentPadding(out uint numPaddingFrames);
    void IsFormatSupported(int shareMode, IntPtr format, out IntPtr closestMatch);
    void GetMixFormat(out IntPtr deviceFormat);
    void GetDevicePeriod(out long defaultPeriod, out long minPeriod);
    void Start();
    void Stop();
    void Reset();
    void SetEventHandle(IntPtr eventHandle);
    void GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object result);
}

[ComImport, Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
internal interface IAudioCaptureClient
{
    void GetBuffer(out IntPtr data, out uint frames, out uint flags, IntPtr devicePosition, IntPtr qpcPosition);
    void ReleaseBuffer(uint frames);
    void GetNextPacketSize(out uint frames);
}

[StructLayout(LayoutKind.Sequential)]
internal struct VolumeNotificationData
{
    public Guid EventContext;

    [MarshalAs(UnmanagedType.Bool)]
    public bool Muted;

    public float MasterVolume;
    public uint Channels;
    public float FirstChannelVolume;
}

internal static class AudioPlayer
{
    private const uint SND_SYNC = 0x0000;
    private const uint SND_NODEFAULT = 0x0002;
    private const uint SND_FILENAME = 0x00020000;

    [DllImport("winmm.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool PlaySoundW(string? soundPath, IntPtr hMod, uint flags);

    public static string? ResolveStereoCheckPath()
    {
        string besideExe = Path.Combine(AppContext.BaseDirectory, "StereoCheck.wav");
        if (File.Exists(besideExe))
        {
            return besideExe;
        }

        string inAppData = Path.Combine(DeskProfile.DefaultDataDirectory, "StereoCheck.wav");
        if (File.Exists(inAppData))
        {
            return inAppData;
        }

        return null;
    }

    public static bool PlayWavSync(string path)
    {
        if (string.IsNullOrWhiteSpace(path) || !File.Exists(path))
        {
            return false;
        }
        return PlaySoundW(path, IntPtr.Zero, SND_FILENAME | SND_SYNC | SND_NODEFAULT);
    }
}

internal sealed class WasapiBridge
{
    private const int DataFlowRender = 0;
    private const int DeviceStateActive = 1;
    private const int RoleConsole = 0;
    private const int RoleMultimedia = 1;
    private const string RenderRegistrySubPath = @"SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render";
    private const string RenderRegistryRoot = @"HKEY_LOCAL_MACHINE\" + RenderRegistrySubPath;

    public string GetEndpointFriendlyName(string? endpointId)
    {
        if (string.IsNullOrWhiteSpace(endpointId))
        {
            return string.Empty;
        }
        int braceIndex = endpointId.LastIndexOf('{');
        if (braceIndex < 0)
        {
            return string.Empty;
        }
        return ReadEndpointNameByKey(endpointId.Substring(braceIndex));
    }

    private static string ReadEndpointNameByKey(string keyName)
    {
        string propsPath = RenderRegistryRoot + "\\" + keyName + @"\Properties";
        string deviceDesc = Registry.GetValue(propsPath, "{a45c254e-df1c-4efd-8020-67d146a850e0},2", string.Empty) as string ?? string.Empty;
        string interfaceName = Registry.GetValue(propsPath, "{b3f8fa53-0004-438e-9003-51a46e139bfc},6", string.Empty) as string ?? string.Empty;

        deviceDesc = deviceDesc.Trim();
        interfaceName = interfaceName.Trim();

        if (!string.IsNullOrEmpty(deviceDesc) && !string.IsNullOrEmpty(interfaceName)
            && !deviceDesc.Contains(interfaceName, StringComparison.OrdinalIgnoreCase))
        {
            return $"{deviceDesc} ({interfaceName})";
        }
        if (!string.IsNullOrEmpty(deviceDesc))
        {
            return deviceDesc;
        }
        return interfaceName;
    }

    public string? GetDefaultRenderEndpointId(int role = RoleMultimedia)
    {
        IMMDeviceEnumerator? enumerator = null;
        IMMDevice? device = null;
        try
        {
            enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            if (enumerator.GetDefaultAudioEndpoint(DataFlowRender, role, out device) != 0 || device is null)
            {
                return null;
            }
            return device.GetId(out string? id) == 0 ? id : null;
        }
        catch
        {
            return null;
        }
        finally
        {
            if (device is not null) Marshal.ReleaseComObject(device);
            if (enumerator is not null) Marshal.ReleaseComObject(enumerator);
        }
    }

    public string GetDefaultRenderEndpointName(int role = RoleMultimedia)
    {
        return GetEndpointFriendlyName(GetDefaultRenderEndpointId(role));
    }

    public List<WindowsAudioEndpoint> ListAudioEndpoints()
    {
        var results = new List<WindowsAudioEndpoint>();
        IMMDeviceEnumerator? enumerator = null;
        IMMDeviceCollection? collection = null;
        IMMDevice? defaultDev = null;

        try
        {
            enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            string? defaultId = null;
            if (enumerator.GetDefaultAudioEndpoint(DataFlowRender, RoleMultimedia, out defaultDev) == 0 && defaultDev is not null)
            {
                defaultDev.GetId(out defaultId);
            }

            if (enumerator.EnumAudioEndpoints(DataFlowRender, DeviceStateActive, out collection) == 0 && collection is not null)
            {
                if (collection.GetCount(out uint count) == 0)
                {
                    for (uint i = 0; i < count; i++)
                    {
                        IMMDevice? item = null;
                        try
                        {
                            if (collection.Item(i, out item) != 0 || item is null)
                            {
                                continue;
                            }
                            if (item.GetId(out string? id) != 0 || string.IsNullOrWhiteSpace(id))
                            {
                                continue;
                            }
                            string name = GetEndpointFriendlyName(id);
                            if (string.IsNullOrWhiteSpace(name))
                            {
                                name = id;
                            }
                            results.Add(new WindowsAudioEndpoint
                            {
                                Id = id,
                                Name = name,
                                IsDefault = string.Equals(id, defaultId, StringComparison.OrdinalIgnoreCase)
                            });
                        }
                        finally
                        {
                            if (item is not null) Marshal.ReleaseComObject(item);
                        }
                    }
                }
            }
        }
        catch (Exception ex)
        {
            DiagnosticsLog.Write("Audio", $"ListAudioEndpoints error: {ex.Message}");
        }
        finally
        {
            if (defaultDev is not null) Marshal.ReleaseComObject(defaultDev);
            if (collection is not null) Marshal.ReleaseComObject(collection);
            if (enumerator is not null) Marshal.ReleaseComObject(enumerator);
        }

        return results;
    }

    private static string EffectiveCapturePattern(DeskProfile profile)
    {
        if (!string.IsNullOrWhiteSpace(profile.Audio.WindowsCaptureEndpointMatch))
        {
            return profile.Audio.WindowsCaptureEndpointMatch.Trim();
        }
        return profile.Displays.WindowsPrimary.WindowsMonitorNameMatch.Trim();
    }

    private static string EffectiveDirectPattern(DeskProfile profile)
    {
        if (!string.IsNullOrWhiteSpace(profile.Audio.WindowsDirectEndpointMatch))
        {
            return profile.Audio.WindowsDirectEndpointMatch.Trim();
        }
        return profile.Displays.SharedMonitor.WindowsMonitorNameMatch.Trim();
    }

    public bool IsCaptureEndpoint(string endpointName, DeskProfile profile)
    {
        if (string.IsNullOrWhiteSpace(endpointName))
        {
            return false;
        }

        string capturePattern = EffectiveCapturePattern(profile);
        string directPattern = EffectiveDirectPattern(profile);

        if (!string.IsNullOrEmpty(capturePattern))
        {
            return endpointName.Contains(capturePattern, StringComparison.OrdinalIgnoreCase);
        }

        // Unconfigured out-of-the-box fallback: treat any non-direct render endpoint as capture-capable.
        if (!string.IsNullOrEmpty(directPattern)
            && endpointName.Contains(directPattern, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        return true;
    }

    public bool IsDirectEndpoint(string endpointName, DeskProfile profile)
    {
        if (string.IsNullOrWhiteSpace(endpointName))
        {
            return false;
        }

        string directPattern = EffectiveDirectPattern(profile);
        if (string.IsNullOrEmpty(directPattern))
        {
            return false;
        }

        return endpointName.Contains(directPattern, StringComparison.OrdinalIgnoreCase);
    }

    public bool IsManagedDisplayEndpoint(string endpointName, DeskProfile profile)
    {
        return IsCaptureEndpoint(endpointName, profile) || IsDirectEndpoint(endpointName, profile);
    }

    public bool IsCurrentDefaultManagedDisplayAudio(DeskProfile profile)
    {
        string current = GetDefaultRenderEndpointName(RoleMultimedia);
        return IsManagedDisplayEndpoint(current, profile);
    }

    public void RouteDefaultAudio(DeskProfile profile, bool directToSharedMonitor)
    {
        string pattern = directToSharedMonitor
            ? EffectiveDirectPattern(profile)
            : EffectiveCapturePattern(profile);

        if (string.IsNullOrWhiteSpace(pattern))
        {
            DiagnosticsLog.Write("Audio", "RouteDefaultAudio skipped: no endpoint match pattern configured.");
            return;
        }

        for (int attempt = 0; attempt < 24; attempt++)
        {
            var endpoints = ListAudioEndpoints();
            var match = endpoints.FirstOrDefault(e =>
                e.Name.Contains(pattern, StringComparison.OrdinalIgnoreCase));

            if (match is not null)
            {
                IPolicyConfig? policy = null;
                try
                {
                    policy = (IPolicyConfig)new PolicyConfigClientComObject();
                    foreach (int role in new[] { RoleConsole, RoleMultimedia })
                    {
                        string current = GetDefaultRenderEndpointName(role);
                        if (!current.Contains(pattern, StringComparison.OrdinalIgnoreCase))
                        {
                            policy.SetDefaultEndpoint(match.Id, role);
                        }
                    }
                }
                finally
                {
                    if (policy is not null) Marshal.ReleaseComObject(policy);
                }

                if (GetDefaultRenderEndpointName(RoleMultimedia).Contains(pattern, StringComparison.OrdinalIgnoreCase)
                    && GetDefaultRenderEndpointName(RoleConsole).Contains(pattern, StringComparison.OrdinalIgnoreCase))
                {
                    DiagnosticsLog.Write("Audio", $"Routed default audio to '{match.Name}' (direct={directToSharedMonitor}).");
                    return;
                }
            }

            Thread.Sleep(125);
        }

        throw new InvalidOperationException($"Unable to route default audio endpoint matching '{pattern}'.");
    }
}

internal sealed class VolumeWatcher : IAudioEndpointVolumeCallback, IMMNotificationClient, IDisposable
{
    public static readonly Guid SyncEventContext = new("E4C5B3A1-9D72-4F81-A612-7F3E2A91B408");

    private readonly object _sync = new();
    private readonly WasapiBridge _bridge;
    private readonly Func<DeskProfile> _profileProvider;
    private readonly Action<int, bool, bool> _onVolumeChanged;
    private IMMDeviceEnumerator? _enumerator;
    private IAudioEndpointVolume? _boundVolume;
    private bool _disposed;

    public event Action<string?>? DefaultEndpointChanged;

    public VolumeWatcher(
        WasapiBridge bridge,
        Func<DeskProfile> profileProvider,
        Action<int, bool, bool> onVolumeChanged)
    {
        _bridge = bridge;
        _profileProvider = profileProvider;
        _onVolumeChanged = onVolumeChanged;
        _enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
        _enumerator.RegisterEndpointNotificationCallback(this);
        Rebind(emit: true);
    }

    private void ReleaseBound()
    {
        if (_boundVolume is not null)
        {
            try { _boundVolume.UnregisterControlChangeNotify(this); } catch { }
            try { Marshal.ReleaseComObject(_boundVolume); } catch { }
            _boundVolume = null;
        }
    }

    public void Rebind(bool emit)
    {
        int percent = 0;
        bool muted = false;
        bool active = false;

        lock (_sync)
        {
            if (_disposed || _enumerator is null)
            {
                return;
            }

            ReleaseBound();
            IMMDevice? dev = null;
            try
            {
                if (_enumerator.GetDefaultAudioEndpoint(0, 1, out dev) == 0 && dev is not null)
                {
                    if (dev.GetId(out string? id) == 0 && !string.IsNullOrEmpty(id))
                    {
                        string name = _bridge.GetEndpointFriendlyName(id);
                        DeskProfile profile = _profileProvider();
                        if (_bridge.IsManagedDisplayEndpoint(name, profile))
                        {
                            Guid iid = typeof(IAudioEndpointVolume).GUID;
                            if (dev.Activate(ref iid, 23, IntPtr.Zero, out object? obj) == 0
                                && obj is IAudioEndpointVolume volume)
                            {
                                _boundVolume = volume;
                                _boundVolume.RegisterControlChangeNotify(this);
                                if (_boundVolume.GetMasterVolumeLevelScalar(out float scalar) == 0
                                    && _boundVolume.GetMute(out bool m) == 0)
                                {
                                    percent = Math.Clamp((int)Math.Round(scalar * 100.0), 0, 100);
                                    muted = m;
                                    active = true;
                                }
                            }
                        }
                    }
                }
            }
            catch
            {
                ReleaseBound();
            }
            finally
            {
                if (dev is not null) Marshal.ReleaseComObject(dev);
            }
        }

        if (emit)
        {
            _onVolumeChanged(percent, muted, active);
        }
    }

    public void ApplyFromMac(int percent, bool muted)
    {
        int clamped = Math.Clamp(percent, 0, 100);
        lock (_sync)
        {
            if (_disposed)
            {
                return;
            }
            if (_boundVolume is null)
            {
                Rebind(emit: false);
            }
            if (_boundVolume is null)
            {
                return;
            }

            IntPtr ctx = Marshal.AllocHGlobal(16);
            try
            {
                Marshal.StructureToPtr(SyncEventContext, ctx, false);
                _boundVolume.SetMasterVolumeLevelScalar(clamped / 100f, ctx);
                _boundVolume.SetMute(muted, ctx);
            }
            catch
            {
                // Ignore transient COM volume errors during device switches.
            }
            finally
            {
                Marshal.FreeHGlobal(ctx);
            }
        }
    }

    public int OnNotify(IntPtr pNotify)
    {
        try
        {
            if (pNotify == IntPtr.Zero)
            {
                return 0;
            }
            VolumeNotificationData data = Marshal.PtrToStructure<VolumeNotificationData>(pNotify);
            if (data.EventContext == SyncEventContext)
            {
                return 0;
            }
            int pct = Math.Clamp((int)Math.Round(data.MasterVolume * 100.0), 0, 100);
            bool muted = data.Muted;
            ThreadPool.QueueUserWorkItem(_ => _onVolumeChanged(pct, muted, true));
        }
        catch
        {
            // Keep COM callback safe.
        }
        return 0;
    }

    public int OnDefaultDeviceChanged(int flow, int role, string? id)
    {
        if (flow == 0 && (role == 0 || role == 1))
        {
            ThreadPool.QueueUserWorkItem(_ =>
            {
                try { DefaultEndpointChanged?.Invoke(id); } catch { }
                if (role == 1)
                {
                    Rebind(emit: true);
                }
            });
        }
        return 0;
    }

    public int OnDeviceStateChanged(string id, uint state) => 0;
    public int OnDeviceAdded(string id) => 0;
    public int OnDeviceRemoved(string id) => 0;
    public int OnPropertyValueChanged(string id, PropertyKey key) => 0;

    public void Dispose()
    {
        lock (_sync)
        {
            if (_disposed)
            {
                return;
            }
            _disposed = true;
            ReleaseBound();
            if (_enumerator is not null)
            {
                try { _enumerator.UnregisterEndpointNotificationCallback(this); } catch { }
                try { Marshal.ReleaseComObject(_enumerator); } catch { }
                _enumerator = null;
            }
        }
    }
}

internal static class SpeakerFeed
{
    public const int ResultStopped = 0;
    public const int ResultFormatMismatch = 4;
    public const int ResultOnHeadphones = 5;
    public const int ResultDirectOnSharedMonitor = 6;

    private sealed class FallbackEndpointSignal : IMMNotificationClient
    {
        private readonly AutoResetEvent _signal;

        public FallbackEndpointSignal(AutoResetEvent signal) => _signal = signal;

        public int OnDefaultDeviceChanged(int flow, int role, string? id)
        {
            if (flow == 0 && (role == 0 || role == 1))
            {
                try { _signal.Set(); } catch { }
            }
            return 0;
        }

        public int OnDeviceStateChanged(string id, uint state) => 0;
        public int OnDeviceAdded(string id) => 0;
        public int OnDeviceRemoved(string id) => 0;
        public int OnPropertyValueChanged(string id, PropertyKey key) => 0;
    }

    private static int ClassifyEndpoint(string? name, DeskProfile profile, WasapiBridge bridge)
    {
        if (string.IsNullOrWhiteSpace(name))
        {
            return ResultOnHeadphones;
        }
        if (bridge.IsCaptureEndpoint(name, profile))
        {
            return ResultStopped;
        }
        return bridge.IsDirectEndpoint(name, profile)
            ? ResultDirectOnSharedMonitor
            : ResultOnHeadphones;
    }

    public static int Run(
        Func<bool> shouldStop,
        Func<DeskProfile> profileProvider,
        WasapiBridge bridge,
        VolumeWatcher? watcher,
        Action<int, byte[]?> sendFrame)
    {
        IMMDeviceEnumerator? enumerator = null;
        IMMDevice? device = null;
        IAudioClient? audioClient = null;
        IAudioCaptureClient? captureClient = null;
        AutoResetEvent? packetEvent = null;
        AutoResetEvent? endpointChangedEvent = null;
        FallbackEndpointSignal? fallbackSignal = null;
        Action<string?>? watcherHandler = null;
        IntPtr formatPtr = IntPtr.Zero;

        try
        {
            enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            if (enumerator.GetDefaultAudioEndpoint(0, 1, out device) != 0 || device is null)
            {
                return ResultOnHeadphones;
            }

            if (device.GetId(out string? selectedId) != 0 || string.IsNullOrEmpty(selectedId))
            {
                return ResultOnHeadphones;
            }

            DeskProfile profile = profileProvider();
            string selectedName = bridge.GetEndpointFriendlyName(selectedId);
            int initialClass = ClassifyEndpoint(selectedName, profile, bridge);
            if (initialClass != ResultStopped)
            {
                return initialClass;
            }

            Guid audioClientIid = typeof(IAudioClient).GUID;
            if (device.Activate(ref audioClientIid, 23, IntPtr.Zero, out object? clientObj) != 0
                || clientObj is not IAudioClient activatedClient)
            {
                return ResultStopped;
            }
            audioClient = activatedClient;

            audioClient.GetMixFormat(out formatPtr);
            if (formatPtr == IntPtr.Zero)
            {
                return ResultFormatMismatch;
            }

            int bitsPerSample = Marshal.ReadInt16(formatPtr, 14);
            int sampleRate = Marshal.ReadInt32(formatPtr, 4);
            int channels = Marshal.ReadInt16(formatPtr, 2);
            int formatTag = Marshal.ReadInt16(formatPtr, 0) & 0xFFFF;
            if (formatTag == 0xFFFE) // WAVE_FORMAT_EXTENSIBLE
            {
                formatTag = Marshal.ReadInt32(formatPtr, 24);
            }

            if (sampleRate != 48000 || channels != 2
                || !((bitsPerSample == 32 && formatTag == 3) || (bitsPerSample == 16 && formatTag == 1)))
            {
                return ResultFormatMismatch;
            }

            // Shared render loopback only (AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_EVENTCALLBACK = 0x60000).
            audioClient.Initialize(0, 0x60000, 1_000_000, 0, formatPtr, IntPtr.Zero);
            Marshal.FreeCoTaskMem(formatPtr);
            formatPtr = IntPtr.Zero;

            packetEvent = new AutoResetEvent(false);
            endpointChangedEvent = new AutoResetEvent(false);
            audioClient.SetEventHandle(packetEvent.SafeWaitHandle.DangerousGetHandle());

            if (watcher is not null)
            {
                watcherHandler = _ =>
                {
                    try { endpointChangedEvent.Set(); } catch { }
                };
                watcher.DefaultEndpointChanged += watcherHandler;
            }
            else
            {
                fallbackSignal = new FallbackEndpointSignal(endpointChangedEvent);
                enumerator.RegisterEndpointNotificationCallback(fallbackSignal);
            }

            Guid captureIid = typeof(IAudioCaptureClient).GUID;
            audioClient.GetService(ref captureIid, out object captureObj);
            captureClient = (IAudioCaptureClient)captureObj;

            sendFrame(StatusCodes.AudioStarted, null);

            byte[] pcmBuffer = new byte[192000];
            float[] floatBuffer = new float[96000];
            byte[] chunkBuffer = new byte[WireProtocol.MaxPcmPayloadBytes];
            WaitHandle[] waitHandles = { packetEvent, endpointChangedEvent };

            audioClient.Start();
            try
            {
                while (!shouldStop())
                {
                    if (endpointChangedEvent.WaitOne(0))
                    {
                        string? activeId = bridge.GetDefaultRenderEndpointId(1);
                        if (!string.Equals(activeId, selectedId, StringComparison.OrdinalIgnoreCase))
                        {
                            string activeName = bridge.GetEndpointFriendlyName(activeId);
                            return ClassifyEndpoint(activeName, profileProvider(), bridge);
                        }
                    }

                    captureClient.GetNextPacketSize(out uint nextFrames);
                    if (nextFrames == 0)
                    {
                        // WASAPI loopback EVENTCALLBACK can occasionally drop wake signals on HDMI/DP
                        // audio drivers; keep the fallback wait short (8 ms) so audio never starves Mac's buffer.
                        int signaled = WaitHandle.WaitAny(waitHandles, 8);
                        if (signaled == 1)
                        {
                            string? activeId = bridge.GetDefaultRenderEndpointId(1);
                            if (!string.Equals(activeId, selectedId, StringComparison.OrdinalIgnoreCase))
                            {
                                string activeName = bridge.GetEndpointFriendlyName(activeId);
                                return ClassifyEndpoint(activeName, profileProvider(), bridge);
                            }
                        }
                        continue;
                    }

                    captureClient.GetBuffer(out IntPtr srcPtr, out uint frames, out uint flags, IntPtr.Zero, IntPtr.Zero);
                    int sampleCount = checked((int)frames * 2);
                    int byteCount = checked(sampleCount * 2);

                    if (byteCount > pcmBuffer.Length)
                    {
                        pcmBuffer = new byte[byteCount];
                    }
                    if (sampleCount > floatBuffer.Length)
                    {
                        floatBuffer = new float[sampleCount];
                    }

                    try
                    {
                        if ((flags & 2u) != 0) // AUDCLNT_BUFFERFLAGS_SILENT
                        {
                            Array.Clear(pcmBuffer, 0, byteCount);
                        }
                        else if (bitsPerSample == 16)
                        {
                            Marshal.Copy(srcPtr, pcmBuffer, 0, byteCount);
                        }
                        else
                        {
                            Marshal.Copy(srcPtr, floatBuffer, 0, sampleCount);
                            for (int i = 0; i < sampleCount; i++)
                            {
                                int sample = (int)(Math.Clamp(floatBuffer[i], -1f, 1f) * 32767f);
                                pcmBuffer[i * 2] = (byte)sample;
                                pcmBuffer[i * 2 + 1] = (byte)(sample >> 8);
                            }
                        }
                    }
                    finally
                    {
                        captureClient.ReleaseBuffer(frames);
                    }

                    if (byteCount <= 0)
                    {
                        continue;
                    }

                    // Always respect MaxPcmPayloadBytes (16384) and 4-byte stereo frame alignment.
                    if (byteCount <= WireProtocol.MaxPcmPayloadBytes)
                    {
                        sendFrame(byteCount, pcmBuffer);
                    }
                    else
                    {
                        int offset = 0;
                        while (offset < byteCount && !shouldStop())
                        {
                            int chunkLen = Math.Min(WireProtocol.MaxPcmPayloadBytes, byteCount - offset);
                            chunkLen &= ~3; // Ensure 4-byte stereo alignment.
                            if (chunkLen <= 0)
                            {
                                break;
                            }
                            Buffer.BlockCopy(pcmBuffer, offset, chunkBuffer, 0, chunkLen);
                            sendFrame(chunkLen, chunkBuffer);
                            offset += chunkLen;
                        }
                    }
                }
            }
            finally
            {
                try { audioClient.Stop(); } catch { }
            }

            return ResultStopped;
        }
        finally
        {
            if (watcher is not null && watcherHandler is not null)
            {
                watcher.DefaultEndpointChanged -= watcherHandler;
            }
            if (fallbackSignal is not null && enumerator is not null)
            {
                try { enumerator.UnregisterEndpointNotificationCallback(fallbackSignal); } catch { }
            }
            if (formatPtr != IntPtr.Zero)
            {
                Marshal.FreeCoTaskMem(formatPtr);
            }
            packetEvent?.Dispose();
            endpointChangedEvent?.Dispose();
            if (captureClient is not null) Marshal.ReleaseComObject(captureClient);
            if (audioClient is not null) Marshal.ReleaseComObject(audioClient);
            if (device is not null) Marshal.ReleaseComObject(device);
            if (enumerator is not null) Marshal.ReleaseComObject(enumerator);
        }
    }
}
