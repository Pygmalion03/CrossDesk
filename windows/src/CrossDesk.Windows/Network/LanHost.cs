using System.Buffers.Binary;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Security;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Authentication;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using CrossDesk.Core;
using CrossDesk.Windows.Audio;
using CrossDesk.Windows.Beacon;
using CrossDesk.Windows.Display;

namespace CrossDesk.Windows.Network;

internal enum HostConnectionState
{
    WaitingForNetwork,
    PairingRequired,
    Listening,
    Connected
}

internal sealed record HostStatusSnapshot(
    HostConnectionState State,
    string? LocalIp,
    string? PeerIp,
    int LayoutStatus,
    string AudioSummary,
    string? DetailMessage,
    string EffectiveLanguage);

internal sealed class DeskflowSupervisor
{
    private readonly object _lock = new();
    private Process? _process;

    public static string? ResolveExecutable(DeskProfile profile)
    {
        if (!string.IsNullOrWhiteSpace(profile.Kvm.DeskflowExecutableWindows)
            && File.Exists(profile.Kvm.DeskflowExecutableWindows))
        {
            return profile.Kvm.DeskflowExecutableWindows;
        }

        string localPrograms = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Programs",
            "Deskflow",
            "deskflow-core.exe");
        if (File.Exists(localPrograms))
        {
            return localPrograms;
        }

        string programFiles = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            "Deskflow",
            "deskflow-core.exe");
        if (File.Exists(programFiles))
        {
            return programFiles;
        }

        return null;
    }

    public static string? ResolveSettingsDir(DeskProfile profile)
    {
        string? exe = ResolveExecutable(profile);
        if (string.IsNullOrEmpty(exe))
        {
            return null;
        }
        string? dir = Path.GetDirectoryName(exe);
        return string.IsNullOrEmpty(dir) ? null : Path.Combine(dir, "settings");
    }

    public static string? ResolveLogPath(DeskProfile profile)
    {
        string? settingsDir = ResolveSettingsDir(profile);
        if (!string.IsNullOrEmpty(settingsDir))
        {
            string candidate = Path.Combine(settingsDir, "deskflow.log");
            if (File.Exists(candidate))
            {
                return candidate;
            }
        }

        string fallback = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Deskflow",
            "deskflow.log");
        return File.Exists(fallback) ? fallback : (settingsDir is not null ? Path.Combine(settingsDir, "deskflow.log") : null);
    }

    public static bool IsInstalled(DeskProfile profile) => ResolveExecutable(profile) is not null;

    public static List<string> ReadConfiguredScreens(DeskProfile profile)
    {
        string? settingsDir = ResolveSettingsDir(profile);
        if (string.IsNullOrEmpty(settingsDir))
        {
            return new List<string> { profile.Kvm.WindowsScreenName, profile.Kvm.MacScreenName };
        }

        string? iniContent = null;
        string? homeContent = null;
        try
        {
            string iniPath = Path.Combine(settingsDir, "Deskflow.conf");
            if (File.Exists(iniPath))
            {
                iniContent = File.ReadAllText(iniPath, Encoding.UTF8);
            }
            string homePath = Path.Combine(settingsDir, "deskflow-home.conf");
            if (File.Exists(homePath))
            {
                homeContent = File.ReadAllText(homePath, Encoding.UTF8);
            }
        }
        catch
        {
            // Fall back cleanly if files cannot be read.
        }

        var screens = DeskflowConfigPatcher.ParseConfiguredScreens(iniContent, homeContent);
        if (screens.Count == 0)
        {
            screens.Add(profile.Kvm.WindowsScreenName);
            screens.Add(profile.Kvm.MacScreenName);
        }
        return screens;
    }

    private static void AtomicWriteUtf8(string filePath, string content)
    {
        string tempPath = filePath + ".next";
        File.WriteAllText(tempPath, content, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
        File.Move(tempPath, filePath, overwrite: true);
    }

    private static void ScheduleHookRefresh()
    {
        ThreadPool.QueueUserWorkItem(_ =>
        {
            Thread.Sleep(600);
            CursorBeacon.RefreshHook();
        });
    }

    public void EnsureOptionsAndStart(LanSubnet net, DeskProfile profile, bool dualMode, Action? onResetLock)
    {
        lock (_lock)
        {
            string? exe = ResolveExecutable(profile);
            if (string.IsNullOrEmpty(exe))
            {
                return;
            }
            string settingsDir = Path.Combine(Path.GetDirectoryName(exe)!, "settings");

            try
            {
                bool changed = PatchIniCornersInternal(settingsDir, profile);
                changed |= PatchHomeConfigInternal(settingsDir, profile, dualMode, throwOnMissing: false);
                if (changed)
                {
                    StopInternal(exe);
                }
                StartCoreInternal(exe, settingsDir, net, onResetLock);
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Deskflow", $"EnsureOptionsAndStart warning: {ex.Message}");
            }
        }
    }

    public void SetLayout(LanSubnet? net, DeskProfile profile, bool dualMode, Action? onResetLock)
    {
        lock (_lock)
        {
            string? exe = ResolveExecutable(profile);
            if (string.IsNullOrEmpty(exe))
            {
                return;
            }
            string settingsDir = Path.Combine(Path.GetDirectoryName(exe)!, "settings");
            string homePath = Path.Combine(settingsDir, "deskflow-home.conf");
            if (!File.Exists(homePath))
            {
                return;
            }

            bool changed = PatchHomeConfigInternal(settingsDir, profile, dualMode, throwOnMissing: true);
            if (changed)
            {
                StopInternal(exe);
                if (net is not null)
                {
                    StartCoreInternal(exe, settingsDir, net, onResetLock);
                }
            }
        }
    }

    public void SetMacSwapCmd(LanSubnet? net, DeskProfile profile, bool swapCtrlCmd, Action? onResetLock)
    {
        lock (_lock)
        {
            string? exe = ResolveExecutable(profile);
            if (string.IsNullOrEmpty(exe))
            {
                return;
            }
            string settingsDir = Path.Combine(Path.GetDirectoryName(exe)!, "settings");
            string iniPath = Path.Combine(settingsDir, "Deskflow.conf");
            if (!File.Exists(iniPath))
            {
                return;
            }

            string orig = File.ReadAllText(iniPath, Encoding.UTF8);
            string next = DeskflowConfigPatcher.PatchMacModifierSwap(orig, profile, swapCtrlCmd);
            if (next.Replace("\r", string.Empty) == orig.Replace("\r", string.Empty))
            {
                return;
            }

            AtomicWriteUtf8(iniPath, next);
            StopInternal(exe);
            if (net is not null)
            {
                StartCoreInternal(exe, settingsDir, net, onResetLock);
            }
        }
    }

    public void ApplyProfileUpdate(LanSubnet? net, DeskProfile profile, bool dualMode, Action? onResetLock)
    {
        lock (_lock)
        {
            string? exe = ResolveExecutable(profile);
            if (string.IsNullOrEmpty(exe))
            {
                return;
            }
            string settingsDir = Path.Combine(Path.GetDirectoryName(exe)!, "settings");
            try
            {
                bool changed = PatchIniCornersInternal(settingsDir, profile);
                string iniPath = Path.Combine(settingsDir, "Deskflow.conf");
                if (File.Exists(iniPath))
                {
                    string orig = File.ReadAllText(iniPath, Encoding.UTF8);
                    string next = DeskflowConfigPatcher.PatchMacModifierSwap(orig, profile, profile.Kvm.SwapMacCtrlCmd);
                    if (next.Replace("\r", string.Empty) != orig.Replace("\r", string.Empty))
                    {
                        AtomicWriteUtf8(iniPath, next);
                        changed = true;
                    }
                }
                changed |= PatchHomeConfigInternal(settingsDir, profile, dualMode, throwOnMissing: false);
                if (changed)
                {
                    StopInternal(exe);
                    if (net is not null)
                    {
                        StartCoreInternal(exe, settingsDir, net, onResetLock);
                    }
                }
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Deskflow", $"ApplyProfileUpdate warning: {ex.Message}");
            }
        }
    }

    public void EnsureRunning(LanSubnet net, DeskProfile profile, Action? onResetLock)
    {
        lock (_lock)
        {
            string? exe = ResolveExecutable(profile);
            if (string.IsNullOrEmpty(exe))
            {
                return;
            }
            string settingsDir = Path.Combine(Path.GetDirectoryName(exe)!, "settings");
            try
            {
                StartCoreInternal(exe, settingsDir, net, onResetLock);
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Deskflow", $"EnsureRunning warning: {ex.Message}");
            }
        }
    }

    public void Stop(DeskProfile profile)
    {
        lock (_lock)
        {
            StopInternal(ResolveExecutable(profile));
        }
    }

    private static bool PatchIniCornersInternal(string settingsDir, DeskProfile profile)
    {
        string iniPath = Path.Combine(settingsDir, "Deskflow.conf");
        if (!File.Exists(iniPath))
        {
            return false;
        }
        string orig = File.ReadAllText(iniPath, Encoding.UTF8);
        if (!orig.Contains("tlsEnabled=true", StringComparison.Ordinal)
            || !orig.Contains("checkPeerFingerprints=true", StringComparison.Ordinal))
        {
            return false;
        }
        string next = DeskflowConfigPatcher.PatchCorners(orig, profile);
        if (next.Replace("\r", string.Empty) == orig.Replace("\r", string.Empty))
        {
            return false;
        }
        AtomicWriteUtf8(iniPath, next);
        return true;
    }

    private static bool PatchHomeConfigInternal(string settingsDir, DeskProfile profile, bool dualMode, bool throwOnMissing)
    {
        string homePath = Path.Combine(settingsDir, "deskflow-home.conf");
        if (!File.Exists(homePath))
        {
            if (throwOnMissing)
            {
                throw new FileNotFoundException("deskflow-home.conf not found.", homePath);
            }
            return false;
        }

        string orig = File.ReadAllText(homePath, Encoding.UTF8);
        if (!orig.Contains("section: options", StringComparison.Ordinal))
        {
            if (throwOnMissing)
            {
                throw new InvalidDataException("deskflow-home.conf is missing 'section: options'.");
            }
            return false;
        }

        string next = DeskflowConfigPatcher.PatchHomeConfig(orig, profile, dualMode);
        if (next.Replace("\r", string.Empty) == orig.Replace("\r", string.Empty))
        {
            return false;
        }
        AtomicWriteUtf8(homePath, next);
        return true;
    }

    private void StartCoreInternal(string exePath, string settingsDir, LanSubnet net, Action? onResetLock)
    {
        if (_process is not null && !_process.HasExited)
        {
            return;
        }
        if (_process is not null)
        {
            _process.Dispose();
            _process = null;
        }

        int currentSession = Process.GetCurrentProcess().SessionId;
        bool alreadyRunning = Process.GetProcessesByName("deskflow-core")
            .Any(p =>
            {
                try { return p.SessionId == currentSession; }
                catch { return false; }
                finally { p.Dispose(); }
            });

        if (alreadyRunning)
        {
            ScheduleHookRefresh();
            return;
        }

        string iniPath = Path.Combine(settingsDir, "Deskflow.conf");
        if (!File.Exists(iniPath))
        {
            return;
        }

        string orig = File.ReadAllText(iniPath, Encoding.UTF8);
        string updated = DeskflowConfigPatcher.PatchInterface(orig, net.Address.ToString());
        if (updated != orig)
        {
            AtomicWriteUtf8(iniPath, updated);
        }

        string workingDir = Path.GetDirectoryName(exePath) ?? AppContext.BaseDirectory;
        _process = Process.Start(new ProcessStartInfo(exePath, "server")
        {
            WorkingDirectory = workingDir,
            UseShellExecute = false,
            CreateNoWindow = true
        });
        DiagnosticsLog.Write("Deskflow", $"Started deskflow-core server on {net.Address}");
        ScheduleHookRefresh();
        onResetLock?.Invoke();
    }

    private void StopInternal(string? exePath)
    {
        if (_process is not null)
        {
            try
            {
                if (!_process.HasExited)
                {
                    _process.Kill();
                    _process.WaitForExit(2000);
                }
            }
            catch
            {
                // Ignore race if process already exited.
            }
            _process.Dispose();
            _process = null;
        }

        if (string.IsNullOrEmpty(exePath))
        {
            return;
        }

        int currentSession = Process.GetCurrentProcess().SessionId;
        foreach (Process p in Process.GetProcessesByName("deskflow-core"))
        {
            try
            {
                if (p.SessionId == currentSession
                    && string.Equals(p.MainModule?.FileName, exePath, StringComparison.OrdinalIgnoreCase)
                    && !p.HasExited)
                {
                    p.Kill();
                    p.WaitForExit(2000);
                }
            }
            catch
            {
                // Ignore permission/race errors on unrelated processes.
            }
            finally
            {
                p.Dispose();
            }
        }
    }
}

internal sealed class LanHost : IDisposable
{
    private readonly object _profileLock = new();
    private readonly object _bindingLock = new();
    private readonly DisplayController _displayController = new();
    private readonly WasapiBridge _audioBridge = new();
    private readonly DeskflowSupervisor _deskflow = new();
    private readonly AutoResetEvent _wakeSignal = new(false);
    private readonly NetworkAddressChangedEventHandler _networkChangedHandler;

    private DeskProfile _profile;
    private X509Certificate2? _serverCert;
    private byte[]? _clientCertDer;
    private string? _pairingError;
    private ActiveBinding? _activeBinding;
    private ClientSession? _currentSession;
    private Thread? _supervisorThread;
    private volatile bool _disposed;
    private volatile bool _cursorLocked;
    private int _lastLayoutStatus = StatusCodes.LayoutDaily3Screen;

    public event Action<HostStatusSnapshot>? StatusChanged;

    public LanHost(DeskProfile initialProfile)
    {
        _profile = initialProfile.Normalize();
        _lastLayoutStatus = _displayController.GetLayoutStatus(_profile);
        _networkChangedHandler = (_, _) => _wakeSignal.Set();
    }

    public DeskProfile CurrentProfile
    {
        get
        {
            lock (_profileLock)
            {
                return _profile;
            }
        }
    }

    public string? ResolveDeskflowLogPath() => DeskflowSupervisor.ResolveLogPath(CurrentProfile);

    public void Start()
    {
        NetworkChange.NetworkAddressChanged += _networkChangedHandler;
        LoadCertificatesInternal();
        NotifyStatusChanged();

        _supervisorThread = new Thread(SupervisorLoop)
        {
            IsBackground = true,
            Name = "CrossDesk.LanSupervisor"
        };
        _supervisorThread.Start();
    }

    public void ReloadCertificatesAndRescan()
    {
        ThreadPool.QueueUserWorkItem(_ =>
        {
            try
            {
                DeskProfile refreshed = DeskProfile.LoadOrCreate();
                lock (_profileLock)
                {
                    _profile = refreshed;
                }
                LoadCertificatesInternal();
                _lastLayoutStatus = _displayController.GetLayoutStatus(refreshed);
                _currentSession?.SendCapabilities();
                _wakeSignal.Set();
                NotifyStatusChanged();
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Host", $"Rescan error: {ex.Message}");
            }
        });
    }

    public void SwitchModeFromTray(bool dual)
    {
        ThreadPool.QueueUserWorkItem(_ =>
        {
            try
            {
                DeskProfile profile = CurrentProfile;
                ClientSession? session = _currentSession;
                session?.StopAudio();

                int state = _displayController.ApplyLayout(profile, dual, directAudio: dual, _audioBridge);
                int actual = _displayController.GetLayoutStatus(profile);
                _lastLayoutStatus = actual;

                if (actual is StatusCodes.LayoutWindowsDualScreen or StatusCodes.LayoutDaily3Screen)
                {
                    try
                    {
                        _deskflow.SetLayout(_activeBinding?.Subnet, profile, actual == StatusCodes.LayoutWindowsDualScreen, ResetLockFromDeskflow);
                    }
                    catch (Exception ex)
                    {
                        DiagnosticsLog.Write("Deskflow", $"Tray layout sync error: {ex.Message}");
                        state = StatusCodes.ErrorDeskflowConfigFailed;
                    }
                }

                _cursorLocked = false;
                if (session is not null)
                {
                    session.SendStatus(StatusCodes.CursorUnlocked);
                    int notifyCode = state == StatusCodes.LayoutDaily3Screen
                        ? StatusCodes.ModeSwitchDailyCompleted
                        : (state == StatusCodes.LayoutWindowsDualScreen ? StatusCodes.ModeSwitchDualCompleted : state);
                    session.SendStatus(notifyCode);
                    session.RebindVolume(emit: true);
                }

                NotifyStatusChanged();
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Host", $"SwitchModeFromTray(dual={dual}) error: {ex.Message}");
            }
        });
    }

    public void NotifyHotkeyToggleMode()
    {
        ClientSession? session = _currentSession;
        if (session is not null)
        {
            session.SendStatus(StatusCodes.HotkeyToggleMode);
        }
        else
        {
            bool currentlyDual = _displayController.GetLayoutStatus(CurrentProfile) == StatusCodes.LayoutWindowsDualScreen;
            SwitchModeFromTray(!currentlyDual);
        }
    }

    public void NotifyCursorBeaconToMac(bool center)
    {
        _currentSession?.SendStatus(center ? StatusCodes.CursorBeaconMacCenter : StatusCodes.CursorBeaconMacPulse);
    }

    public void NotifyCursorLockChanged(bool locked)
    {
        _cursorLocked = locked;
        _currentSession?.SendStatus(locked ? StatusCodes.CursorLocked : StatusCodes.CursorUnlocked);
    }

    public HostStatusSnapshot GetStatusSnapshot()
    {
        DeskProfile profile = CurrentProfile;
        string lang = profile.ResolveEffectiveLanguage();
        string audioName = _audioBridge.GetDefaultRenderEndpointName(1);
        string audioSummary = string.IsNullOrWhiteSpace(audioName)
            ? (lang == "zh" ? "无默认输出" : "No output")
            : audioName;

        ClientSession? session = _currentSession;
        ActiveBinding? binding = _activeBinding;

        if (_serverCert is null || _clientCertDer is null)
        {
            return new HostStatusSnapshot(
                HostConnectionState.PairingRequired,
                binding?.Subnet.Address.ToString(),
                null,
                _lastLayoutStatus,
                audioSummary,
                _pairingError ?? "Pairing required (run pair-windows.ps1)",
                lang);
        }

        if (session is not null)
        {
            return new HostStatusSnapshot(
                HostConnectionState.Connected,
                binding?.Subnet.Address.ToString(),
                session.PeerIp,
                _lastLayoutStatus,
                audioSummary,
                null,
                lang);
        }

        if (binding is not null)
        {
            return new HostStatusSnapshot(
                HostConnectionState.Listening,
                binding.Subnet.Address.ToString(),
                null,
                _lastLayoutStatus,
                audioSummary,
                null,
                lang);
        }

        return new HostStatusSnapshot(
            HostConnectionState.WaitingForNetwork,
            null,
            null,
            _lastLayoutStatus,
            audioSummary,
            null,
            lang);
    }

    private void NotifyStatusChanged()
    {
        try
        {
            StatusChanged?.Invoke(GetStatusSnapshot());
        }
        catch
        {
            // UI event handlers must never destabilize network threads.
        }
    }

    private void ResetLockFromDeskflow()
    {
        _cursorLocked = false;
        _currentSession?.SendStatus(StatusCodes.CursorUnlocked);
    }

    private static string? FindPairingFile(string fileName)
    {
        string inPairingDir = Path.Combine(DeskProfile.DefaultPairingDirectory, fileName);
        if (File.Exists(inPairingDir))
        {
            return inPairingDir;
        }

        string besideExe = Path.Combine(AppContext.BaseDirectory, fileName);
        if (File.Exists(besideExe))
        {
            return besideExe;
        }

        return null;
    }

    private bool LoadCertificatesInternal()
    {
        string? serverCertPath = FindPairingFile("CrossDeskServer.cer");
        string? clientCertPath = FindPairingFile("CrossDeskClient.cer");

        if (serverCertPath is null || clientCertPath is null)
        {
            _serverCert = null;
            _clientCertDer = null;
            _pairingError = "Pairing required (run pair-windows.ps1)";
            DiagnosticsLog.Write("Pairing", $"Missing pairing certificate(s): server={serverCertPath is not null}, client={clientCertPath is not null}");
            return false;
        }

        try
        {
            byte[] serverDer = File.ReadAllBytes(serverCertPath);
            byte[] clientDer = File.ReadAllBytes(clientCertPath);

            using (var parsedClient = new X509Certificate2(clientDer))
            {
                DateTime utcNow = DateTime.UtcNow;
                if (utcNow < parsedClient.NotBefore.ToUniversalTime() || utcNow >= parsedClient.NotAfter.ToUniversalTime())
                {
                    _serverCert = null;
                    _clientCertDer = null;
                    _pairingError = "Client certificate expired (re-run pairing)";
                    return false;
                }
            }

            using var store = new X509Store(StoreName.My, StoreLocation.CurrentUser);
            store.Open(OpenFlags.ReadOnly);
            X509Certificate2? found = store.Certificates
                .Cast<X509Certificate2>()
                .FirstOrDefault(c => c.HasPrivateKey && c.RawData.SequenceEqual(serverDer));

            if (found is null)
            {
                _serverCert = null;
                _clientCertDer = null;
                _pairingError = "Server private key missing from CurrentUser\\My (run pair-windows.ps1)";
                DiagnosticsLog.Write("Pairing", "CrossDeskServer.cer found, but matching private key is missing in CurrentUser\\My.");
                return false;
            }

            DateTime now = DateTime.UtcNow;
            if (now < found.NotBefore.ToUniversalTime() || now >= found.NotAfter.ToUniversalTime())
            {
                _serverCert = null;
                _clientCertDer = null;
                _pairingError = "Server certificate expired (run pair-windows.ps1 -ForceRegenerate)";
                return false;
            }

            _serverCert = found;
            _clientCertDer = clientDer;
            _pairingError = null;
            DiagnosticsLog.Write("Pairing", $"Certificates loaded cleanly (subject={found.Subject}).");
            return true;
        }
        catch (Exception ex)
        {
            _serverCert = null;
            _clientCertDer = null;
            _pairingError = $"Pairing load error: {ex.Message}";
            DiagnosticsLog.Write("Pairing", $"Failed to load pairing certificates: {ex.Message}");
            return false;
        }
    }

    private static LanSubnet? SelectLocalNetwork(bool preferWired)
    {
        var interfaces = NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up
                && (n.NetworkInterfaceType == NetworkInterfaceType.Ethernet
                    || n.NetworkInterfaceType == NetworkInterfaceType.GigabitEthernet
                    || n.NetworkInterfaceType == NetworkInterfaceType.Wireless80211))
            .OrderBy(n => preferWired && n.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 ? 1 : 0)
            .ToList();

        LanSubnet? fallbackWithoutGateway = null;

        foreach (var nic in interfaces)
        {
            IPInterfaceProperties info;
            try
            {
                info = nic.GetIPProperties();
            }
            catch
            {
                continue;
            }

            foreach (UnicastIPAddressInformation local in info.UnicastAddresses)
            {
                if (!LanPolicy.IsPrivate(local.Address)
                    || local.DuplicateAddressDetectionState != DuplicateAddressDetectionState.Preferred
                    || local.IPv4Mask is null
                    || !LanPolicy.IsValidMask(local.IPv4Mask))
                {
                    continue;
                }

                var subnet = new LanSubnet(local.Address, local.IPv4Mask);
                if (info.GatewayAddresses.Any(g => subnet.Allows(g.Address)))
                {
                    return subnet;
                }
                fallbackWithoutGateway ??= subnet;
            }
        }

        return fallbackWithoutGateway;
    }

    private void SupervisorLoop()
    {
        while (!_disposed)
        {
            try
            {
                DeskProfile profile = CurrentProfile;
                if (_serverCert is null || _clientCertDer is null)
                {
                    if (!LoadCertificatesInternal())
                    {
                        NotifyStatusChanged();
                        _wakeSignal.WaitOne(5000);
                        continue;
                    }
                    NotifyStatusChanged();
                }

                LanSubnet? detected = SelectLocalNetwork(profile.Network.PreferWiredLan);
                lock (_bindingLock)
                {
                    bool portChanged = _activeBinding is not null
                        && (_activeBinding.ControlPort != profile.Network.ControlPort
                            || _activeBinding.DiscoveryPort != profile.Network.DiscoveryPort);

                    if (_activeBinding is not null && (!_activeBinding.Subnet.SameAs(detected) || portChanged))
                    {
                        DiagnosticsLog.Write("Network", $"Releasing binding {_activeBinding.Subnet}");
                        _activeBinding.Dispose();
                        _activeBinding = null;
                        NotifyStatusChanged();
                    }

                    if (_activeBinding is null && detected is not null)
                    {
                        _activeBinding = new ActiveBinding(
                            this,
                            detected,
                            profile.Network.ControlPort,
                            profile.Network.DiscoveryPort);
                        DiagnosticsLog.Write("Network", $"Listening on {detected.Address} (TCP:{profile.Network.ControlPort}, UDP:{profile.Network.DiscoveryPort})");
                        bool dual = _displayController.GetLayoutStatus(profile) == StatusCodes.LayoutWindowsDualScreen;
                        _deskflow.EnsureOptionsAndStart(detected, profile, dual, ResetLockFromDeskflow);
                        NotifyStatusChanged();
                    }
                    else if (_activeBinding is not null && detected is not null)
                    {
                        _deskflow.EnsureRunning(detected, profile, ResetLockFromDeskflow);
                    }
                }
            }
            catch (SocketException ex)
            {
                DiagnosticsLog.Write("Network", $"Socket exception: {ex.Message}");
            }
            catch (NetworkInformationException ex)
            {
                DiagnosticsLog.Write("Network", $"Network info exception: {ex.Message}");
            }
            catch (IOException ex)
            {
                DiagnosticsLog.Write("Network", $"IO exception: {ex.Message}");
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Network", $"Supervisor error: {ex.Message}");
            }

            _wakeSignal.WaitOne(_activeBinding is null ? 3000 : 15000);
        }
    }

    private WindowsCapabilities CollectCapabilities()
    {
        DeskProfile profile = CurrentProfile;
        return new WindowsCapabilities
        {
            Type = "capabilities",
            Version = "1.0.0",
            Displays = _displayController.EnumerateDisplays(),
            AudioEndpoints = _audioBridge.ListAudioEndpoints(),
            DeskflowDetected = DeskflowSupervisor.IsInstalled(profile),
            DeskflowScreens = DeskflowSupervisor.ReadConfiguredScreens(profile)
        };
    }

    private void ApplyPushedProfile(DeskProfile updatedProfile)
    {
        updatedProfile.Normalize();
        updatedProfile.Save();

        lock (_profileLock)
        {
            _profile = updatedProfile;
        }

        int layoutStatus = _displayController.GetLayoutStatus(updatedProfile);
        _lastLayoutStatus = layoutStatus;
        bool dual = layoutStatus == StatusCodes.LayoutWindowsDualScreen;
        _deskflow.ApplyProfileUpdate(_activeBinding?.Subnet, updatedProfile, dual, ResetLockFromDeskflow);
        _wakeSignal.Set();
        NotifyStatusChanged();
    }

    private void HandleAcceptedClient(TcpClient peer)
    {
        X509Certificate2? serverCert = _serverCert;
        byte[]? clientDer = _clientCertDer;
        if (serverCert is null || clientDer is null)
        {
            return;
        }

        var session = new ClientSession(this, peer, serverCert, clientDer);
        session.Run();
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }
        _disposed = true;
        NetworkChange.NetworkAddressChanged -= _networkChangedHandler;
        _wakeSignal.Set();

        lock (_bindingLock)
        {
            _activeBinding?.Dispose();
            _activeBinding = null;
        }

        _deskflow.Stop(CurrentProfile);
        _wakeSignal.Dispose();
    }

    private sealed class ActiveBinding : IDisposable
    {
        private readonly LanHost _host;
        private readonly TcpListener _listener;
        private readonly UdpClient? _discovery;
        private volatile TcpClient? _currentClient;
        private volatile bool _closed;

        public LanSubnet Subnet { get; }
        public int ControlPort { get; }
        public int DiscoveryPort { get; }

        public ActiveBinding(LanHost host, LanSubnet subnet, int controlPort, int discoveryPort)
        {
            _host = host;
            Subnet = subnet;
            ControlPort = controlPort;
            DiscoveryPort = discoveryPort;

            _listener = new TcpListener(subnet.Address, controlPort);
            try
            {
                _listener.ExclusiveAddressUse = true;
                _listener.Start(4);

                _discovery = new UdpClient(new IPEndPoint(subnet.Address, discoveryPort));
                // Prevent ICMP port-unreachable on UDP replies from killing subsequent Receive calls.
                _discovery.Client.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null);

                new Thread(DiscoveryLoop) { IsBackground = true, Name = "CrossDesk.UdpDiscovery" }.Start();
                new Thread(AcceptLoop) { IsBackground = true, Name = "CrossDesk.TcpAccept" }.Start();
            }
            catch
            {
                Dispose();
                throw;
            }
        }

        private void DiscoveryLoop()
        {
            UdpClient? udp = _discovery;
            if (udp is null)
            {
                return;
            }
            var remote = new IPEndPoint(IPAddress.Any, 0);
            while (!_closed)
            {
                try
                {
                    byte[] data = udp.Receive(ref remote);
                    if (!Subnet.Allows(remote.Address))
                    {
                        continue;
                    }
                    if (!WireProtocol.TryCreateDiscoveryReply(data, out byte[] reply))
                    {
                        continue;
                    }
                    udp.Send(reply, reply.Length, remote);
                }
                catch (ObjectDisposedException)
                {
                    return;
                }
                catch (SocketException)
                {
                    if (_closed) return;
                }
            }
        }

        private void AcceptLoop()
        {
            while (!_closed)
            {
                try
                {
                    using TcpClient peer = _listener.AcceptTcpClient();
                    _currentClient = peer;
                    if (!_closed && peer.Client.RemoteEndPoint is IPEndPoint ep && Subnet.Allows(ep.Address))
                    {
                        _host.HandleAcceptedClient(peer);
                    }
                }
                catch (ObjectDisposedException)
                {
                    if (_closed) return;
                }
                catch (SocketException)
                {
                    if (_closed) return;
                }
                catch (IOException)
                {
                    // Client disconnected cleanly or timed out.
                }
                catch (AuthenticationException ex)
                {
                    DiagnosticsLog.Write("TLS", $"Client authentication rejected: {ex.Message}");
                }
                finally
                {
                    _currentClient = null;
                }
            }
        }

        public void Dispose()
        {
            _closed = true;
            try { _discovery?.Close(); } catch { }
            try { _listener.Stop(); } catch { }
            try { _currentClient?.Close(); } catch { }
        }
    }

    private sealed class ClientSession
    {
        private readonly LanHost _host;
        private readonly TcpClient _peer;
        private readonly X509Certificate2 _serverCert;
        private readonly byte[] _expectedClientDer;
        private readonly object _sendLock = new();
        private readonly byte[] _frameBuf = new byte[4 + WireProtocol.MaxPcmPayloadBytes];

        private SslStream? _tls;
        private Thread? _audioThread;
        private VolumeWatcher? _volumeWatcher;
        private volatile bool _stopAudio;
        private volatile bool _playingStereoTest;

        public string PeerIp { get; }

        public ClientSession(LanHost host, TcpClient peer, X509Certificate2 serverCert, byte[] expectedClientDer)
        {
            _host = host;
            _peer = peer;
            _serverCert = serverCert;
            _expectedClientDer = expectedClientDer;
            PeerIp = (peer.Client.RemoteEndPoint as IPEndPoint)?.Address.ToString() ?? "unknown";
        }

        private bool ValidateClient(object sender, X509Certificate? certificate, X509Chain? chain, SslPolicyErrors errors)
        {
            if (certificate is null)
            {
                return false;
            }
            byte[] raw = certificate.GetRawCertData();
            if (!raw.SequenceEqual(_expectedClientDer))
            {
                return false;
            }
            using var parsed = new X509Certificate2(raw);
            DateTime utcNow = DateTime.UtcNow;
            return utcNow >= parsed.NotBefore.ToUniversalTime() && utcNow < parsed.NotAfter.ToUniversalTime();
        }

        public void SendStatus(int statusCode)
        {
            SendFrame(statusCode, null);
        }

        public void SendFrame(int header, byte[]? pcmData)
        {
            lock (_sendLock)
            {
                if (_tls is null)
                {
                    return;
                }
                try
                {
                    BinaryPrimitives.WriteInt32LittleEndian(_frameBuf.AsSpan(0, 4), header);
                    int payloadLen = 0;
                    if (header > 0 && pcmData is not null)
                    {
                        payloadLen = Math.Min(header, WireProtocol.MaxPcmPayloadBytes);
                        Buffer.BlockCopy(pcmData, 0, _frameBuf, 4, payloadLen);
                    }
                    _tls.Write(_frameBuf, 0, 4 + payloadLen);
                }
                catch
                {
                    // Ignore write races during session teardown.
                }
            }
        }

        public void SendCapabilities()
        {
            try
            {
                WindowsCapabilities caps = _host.CollectCapabilities();
                byte[] framed = WireProtocol.EncodeJsonControlFrame(caps);
                lock (_sendLock)
                {
                    if (_tls is null)
                    {
                        return;
                    }
                    _tls.Write(framed, 0, framed.Length);
                }
                DiagnosticsLog.Write("Protocol", $"Sent capabilities ({caps.Displays.Count} displays, {caps.AudioEndpoints.Count} audio endpoints).");
            }
            catch (Exception ex)
            {
                DiagnosticsLog.Write("Protocol", $"SendCapabilities error: {ex.Message}");
            }
        }

        private void SendVolume(int percent, bool muted, bool active)
        {
            int code = WireProtocol.EncodeVolumeCode(percent, muted, active);
            SendStatus(code);
        }

        public void RebindVolume(bool emit)
        {
            _volumeWatcher?.Rebind(emit);
        }

        public void StopAudio()
        {
            SetAudioStreaming(false);
        }

        private void SetAudioStreaming(bool enabled)
        {
            if (enabled && _audioThread is not null && _audioThread.IsAlive)
            {
                return;
            }
            if (_audioThread is not null)
            {
                _stopAudio = true;
                try { _audioThread.Join(1500); } catch { }
                _audioThread = null;
            }
            if (enabled)
            {
                _stopAudio = false;
                _audioThread = new Thread(AudioCaptureLoop)
                {
                    IsBackground = true,
                    Name = "CrossDesk.WasapiCapture"
                };
                _audioThread.Start();
            }
        }

        private void AudioCaptureLoop()
        {
            try
            {
                int result = -2;
                try
                {
                    result = SpeakerFeed.Run(
                        () => _stopAudio,
                        () => _host.CurrentProfile,
                        _host._audioBridge,
                        _volumeWatcher,
                        SendFrame);
                }
                catch (COMException ex)
                {
                    DiagnosticsLog.Write("Audio", $"WASAPI COM exception: 0x{ex.HResult:X8} {ex.Message}");
                }

                if (!_stopAudio)
                {
                    int statusCode = result switch
                    {
                        SpeakerFeed.ResultOnHeadphones => StatusCodes.AudioOnHeadphones,
                        SpeakerFeed.ResultDirectOnSharedMonitor => StatusCodes.AudioDirectOnSharedMonitor,
                        SpeakerFeed.ResultFormatMismatch => StatusCodes.AudioFormatMismatch,
                        _ => StatusCodes.AudioInterrupted
                    };
                    SendStatus(statusCode);
                }
            }
            catch (IOException)
            {
                try { _tls?.Close(); } catch { }
            }
            catch (ObjectDisposedException)
            {
                // Session closed while capturing.
            }
        }

        public void Run()
        {
            _peer.NoDelay = true;
            _peer.ReceiveTimeout = 5000;
            _peer.SendTimeout = 4000;

            using var ssl = new SslStream(_peer.GetStream(), leaveInnerStreamOpen: false, ValidateClient);
            _tls = ssl;

            ssl.AuthenticateAsServer(_serverCert, clientCertificateRequired: true, SslProtocols.Tls12, checkCertificateRevocation: false);
            if (!ssl.IsMutuallyAuthenticated || !ssl.IsEncrypted || !ValidateClient(this, ssl.RemoteCertificate, null, SslPolicyErrors.None))
            {
                return;
            }

            _peer.ReceiveTimeout = 45000;
            _host._currentSession = this;
            DiagnosticsLog.Write("Session", $"Authenticated mTLS 1.2 session from {PeerIp}");

            try
            {
                DeskProfile initialProfile = _host.CurrentProfile;
                int layoutStatus = _host._displayController.GetLayoutStatus(initialProfile);
                _host._lastLayoutStatus = layoutStatus;

                SendStatus(StatusCodes.SessionReady);
                SendStatus(layoutStatus);
                SendStatus(_host._cursorLocked ? StatusCodes.CursorLocked : StatusCodes.CursorUnlocked);

                try
                {
                    _volumeWatcher = new VolumeWatcher(_host._audioBridge, () => _host.CurrentProfile, SendVolume);
                }
                catch (Exception ex)
                {
                    DiagnosticsLog.Write("Audio", $"VolumeWatcher init warning: {ex.Message}");
                }

                _host.NotifyStatusChanged();

                byte[] cmd = new byte[1];
                byte[] arg1 = new byte[1];
                byte[] arg2 = new byte[2];

                while (ssl.Read(cmd, 0, 1) == 1)
                {
                    switch (cmd[0])
                    {
                        case ClientCommands.Ping:
                        {
                            int status = _host._displayController.GetLayoutStatus(_host.CurrentProfile);
                            _host._lastLayoutStatus = status;
                            SendStatus(status);
                            break;
                        }

                        case ClientCommands.RequestCapabilities:
                            SendCapabilities();
                            break;

                        case ClientCommands.ApplyVolume:
                            if (!WireProtocol.TryReadExact(ssl, arg2, 0, 2)) return;
                            _volumeWatcher?.ApplyFromMac(arg2[0], arg2[1] != 0);
                            break;

                        case ClientCommands.FindCursor:
                            if (!WireProtocol.TryReadExact(ssl, arg1, 0, 1)) return;
                            CursorBeacon.Request(arg1[0]);
                            break;

                        case ClientCommands.ToggleMacSwapCmd:
                        {
                            if (!WireProtocol.TryReadExact(ssl, arg1, 0, 1)) return;
                            bool swap = arg1[0] != 0;
                            try
                            {
                                DeskProfile profile = _host.CurrentProfile;
                                profile.Kvm.SwapMacCtrlCmd = swap;
                                profile.Save();
                                _host._deskflow.SetMacSwapCmd(_host._activeBinding?.Subnet, profile, swap, _host.ResetLockFromDeskflow);
                                _host._cursorLocked = false;
                                SendStatus(StatusCodes.CursorUnlocked);
                            }
                            catch (Exception ex)
                            {
                                DiagnosticsLog.Write("Deskflow", $"ToggleMacSwapCmd error: {ex.Message}");
                            }
                            break;
                        }

                        case ClientCommands.SwitchDualDirectAudio:
                        case ClientCommands.SwitchDualForwardAudio:
                        case ClientCommands.SwitchDaily3Screen:
                        {
                            SetAudioStreaming(false);
                            DeskProfile profile = _host.CurrentProfile;
                            bool dual = cmd[0] != ClientCommands.SwitchDaily3Screen;
                            bool directAudio = cmd[0] == ClientCommands.SwitchDualDirectAudio;

                            int state = _host._displayController.ApplyLayout(profile, dual, directAudio, _host._audioBridge);
                            int actual = _host._displayController.GetLayoutStatus(profile);
                            _host._lastLayoutStatus = actual;

                            try
                            {
                                if (actual is StatusCodes.LayoutWindowsDualScreen or StatusCodes.LayoutDaily3Screen)
                                {
                                    _host._deskflow.SetLayout(
                                        _host._activeBinding?.Subnet,
                                        profile,
                                        actual == StatusCodes.LayoutWindowsDualScreen,
                                        _host.ResetLockFromDeskflow);
                                }
                            }
                            catch (Exception ex)
                            {
                                DiagnosticsLog.Write("Deskflow", $"SetLayout error: {ex.Message}");
                                state = StatusCodes.ErrorDeskflowConfigFailed;
                            }

                            _host._cursorLocked = false;
                            SendStatus(StatusCodes.CursorUnlocked);
                            int completionCode = state == StatusCodes.LayoutDaily3Screen
                                ? StatusCodes.ModeSwitchDailyCompleted
                                : (state == StatusCodes.LayoutWindowsDualScreen ? StatusCodes.ModeSwitchDualCompleted : state);
                            SendStatus(completionCode);
                            _volumeWatcher?.Rebind(emit: true);
                            _host.NotifyStatusChanged();
                            break;
                        }

                        case ClientCommands.RouteAudioDirect:
                        case ClientCommands.RouteAudioCapture:
                        {
                            try
                            {
                                DeskProfile profile = _host.CurrentProfile;
                                if (_host._audioBridge.IsCurrentDefaultManagedDisplayAudio(profile))
                                {
                                    bool direct = cmd[0] == ClientCommands.RouteAudioDirect
                                        && _host._displayController.GetLayoutStatus(profile) == StatusCodes.LayoutWindowsDualScreen;
                                    _host._audioBridge.RouteDefaultAudio(profile, direct);
                                }
                                SendStatus(StatusCodes.AudioRouteUpdated);
                                _volumeWatcher?.Rebind(emit: true);
                                _host.NotifyStatusChanged();
                            }
                            catch (Exception ex)
                            {
                                DiagnosticsLog.Write("Audio", $"RouteAudio error: {ex.Message}");
                                SendStatus(StatusCodes.ErrorAudioRouteFailed);
                            }
                            break;
                        }

                        case ClientCommands.StartAudio:
                            SetAudioStreaming(true);
                            break;

                        case ClientCommands.StopAudio:
                            SetAudioStreaming(false);
                            break;

                        case ClientCommands.PlayStereoTest:
                            if (!_playingStereoTest && _audioThread is not null && _audioThread.IsAlive)
                            {
                                string? wavPath = AudioPlayer.ResolveStereoCheckPath();
                                if (wavPath is not null)
                                {
                                    _playingStereoTest = true;
                                    ThreadPool.QueueUserWorkItem(_ =>
                                    {
                                        try { AudioPlayer.PlayWavSync(wavPath); }
                                        catch { }
                                        finally { _playingStereoTest = false; }
                                    });
                                }
                            }
                            break;

                        case ClientCommands.PushProfileJson:
                        {
                            if (!WireProtocol.TryReadProfilePushPayload(ssl, out string json))
                            {
                                return;
                            }
                            try
                            {
                                DeskProfile pushed = DeskProfile.FromJson(json);
                                _host.ApplyPushedProfile(pushed);
                                _volumeWatcher?.Rebind(emit: true);
                                SendStatus(_host._lastLayoutStatus);
                                SendCapabilities();
                                DiagnosticsLog.Write("Protocol", "Applied pushed DeskProfile JSON from Mac.");
                            }
                            catch (Exception ex)
                            {
                                DiagnosticsLog.Write("Protocol", $"Invalid pushed profile JSON: {ex.Message}");
                            }
                            break;
                        }

                        default:
                            DiagnosticsLog.Write("Protocol", $"Unknown client command byte 0x{cmd[0]:X2}; closing session.");
                            return;
                    }
                }
            }
            finally
            {
                if (_host._currentSession == this)
                {
                    _host._currentSession = null;
                }
                _volumeWatcher?.Dispose();
                _volumeWatcher = null;
                SetAudioStreaming(false);
                _tls = null;
                DiagnosticsLog.Write("Session", $"Session closed ({PeerIp})");
                _host.NotifyStatusChanged();
            }
        }
    }
}
