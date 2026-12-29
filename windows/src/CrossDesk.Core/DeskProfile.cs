using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace CrossDesk.Core;

public static class DdcInputCodes
{
    public const int DisplayPort1 = 15; // 0x0F
    public const int DisplayPort2 = 16; // 0x10
    public const int Hdmi1 = 17;        // 0x11
    public const int Hdmi2 = 18;        // 0x12
    public const int UsbC = 27;         // 0x1B

    public static string Describe(int code) => code switch
    {
        DisplayPort1 => "DisplayPort 1 (0x0F)",
        DisplayPort2 => "DisplayPort 2 (0x10)",
        Hdmi1 => "HDMI 1 (0x11)",
        Hdmi2 => "HDMI 2 (0x12)",
        UsbC => "USB-C / DP Alt (0x1B)",
        _ => $"VCP 0x{code:X2} ({code})"
    };
}

public sealed class DeskProfile
{
    public const int CurrentSchemaVersion = 2;

    public static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNameCaseInsensitive = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true
    };

    [JsonPropertyName("schemaVersion")]
    public int SchemaVersion { get; set; } = CurrentSchemaVersion;

    [JsonPropertyName("language")]
    public string Language { get; set; } = "auto";

    [JsonPropertyName("network")]
    public NetworkConfig Network { get; set; } = new();

    [JsonPropertyName("displays")]
    public DisplaysConfig Displays { get; set; } = new();

    [JsonPropertyName("audio")]
    public AudioConfig Audio { get; set; } = new();

    [JsonPropertyName("kvm")]
    public KvmConfig Kvm { get; set; } = new();

    public static string DefaultDataDirectory =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CrossDesk");

    public static string DefaultProfilePath => Path.Combine(DefaultDataDirectory, "profile.json");

    public static string DefaultPairingDirectory => Path.Combine(DefaultDataDirectory, "Pairing");

    public static string DefaultLogsDirectory => Path.Combine(DefaultDataDirectory, "logs");

    public static DeskProfile CreateDefault() => new DeskProfile().Normalize();

    public IReadOnlyList<string> Validate()
    {
        var errors = new List<string>();

        if (SchemaVersion < 1)
        {
            errors.Add("schemaVersion must be >= 1.");
        }

        string lang = (Language ?? string.Empty).Trim().ToLowerInvariant();
        if (lang is not ("auto" or "en" or "zh"))
        {
            errors.Add("language must be 'auto', 'en', or 'zh'.");
        }

        if (Network is null)
        {
            errors.Add("network section is required.");
        }
        else
        {
            if (Network.ControlPort is < 1024 or > 65535)
            {
                errors.Add("network.controlPort must be between 1024 and 65535.");
            }
            if (Network.DiscoveryPort is < 1024 or > 65535)
            {
                errors.Add("network.discoveryPort must be between 1024 and 65535.");
            }
            if (Network.DeskflowPort.HasValue && Network.DeskflowPort.Value is < 1024 or > 65535)
            {
                errors.Add("network.deskflowPort must be between 1024 and 65535 when present.");
            }
        }

        if (Displays?.SharedMonitor is null)
        {
            errors.Add("displays.sharedMonitor section is required.");
        }
        else
        {
            var shared = Displays.SharedMonitor;
            if (shared.DdcMacInputCode is < 0 or > 255)
            {
                errors.Add("displays.sharedMonitor.ddcMacInputCode must be between 0 and 255.");
            }
            if (shared.DdcWindowsInputCode is < 0 or > 255)
            {
                errors.Add("displays.sharedMonitor.ddcWindowsInputCode must be between 0 and 255.");
            }
            string pos = (shared.PositionInDualMode ?? string.Empty).Trim().ToLowerInvariant();
            if (pos is not ("left" or "right"))
            {
                errors.Add("displays.sharedMonitor.positionInDualMode must be 'left' or 'right'.");
            }
            if (shared.MacBuiltInLogicalHeight <= 0)
            {
                errors.Add("displays.sharedMonitor.macBuiltInLogicalHeight must be > 0.");
            }
            if (shared.SharedLogicalHeight <= 0)
            {
                errors.Add("displays.sharedMonitor.sharedLogicalHeight must be > 0.");
            }
        }

        if (Kvm is null)
        {
            errors.Add("kvm section is required.");
        }
        else
        {
            if (double.IsNaN(Kvm.MouseSensitivity)
                || double.IsInfinity(Kvm.MouseSensitivity)
                || Kvm.MouseSensitivity is < 0.3 or > 3.0)
            {
                errors.Add("kvm.mouseSensitivity must be between 0.3 and 3.0.");
            }
            if (Kvm.SwitchDelayMs is < 0 or > 2000)
            {
                errors.Add("kvm.switchDelayMs must be between 0 and 2000.");
            }
            if (Kvm.SwitchCornerSize is < 0 or > 256)
            {
                errors.Add("kvm.switchCornerSize must be between 0 and 256.");
            }
        }

        return errors;
    }

    public DeskProfile Normalize()
    {
        if (SchemaVersion < CurrentSchemaVersion)
        {
            SchemaVersion = CurrentSchemaVersion;
        }

        string lang = (Language ?? "auto").Trim().ToLowerInvariant();
        Language = lang is "en" or "zh" or "auto" ? lang : "auto";

        Network ??= new NetworkConfig();
        if (Network.ControlPort is < 1024 or > 65535) Network.ControlPort = 24801;
        if (Network.DiscoveryPort is < 1024 or > 65535) Network.DiscoveryPort = 24802;
        if (Network.DeskflowPort.HasValue && Network.DeskflowPort.Value is < 1024 or > 65535)
        {
            Network.DeskflowPort = null;
        }

        Displays ??= new DisplaysConfig();
        Displays.SharedMonitor ??= new SharedMonitorConfig();
        Displays.WindowsPrimary ??= new WindowsPrimaryConfig();
        Displays.MacBuiltIn ??= new MacBuiltInConfig();

        var shared = Displays.SharedMonitor;
        shared.Label = string.IsNullOrWhiteSpace(shared.Label) ? "Shared Monitor" : shared.Label.Trim();
        shared.MacDisplayNameMatch = (shared.MacDisplayNameMatch ?? string.Empty).Trim();
        shared.WindowsHardwareIdMatch = (shared.WindowsHardwareIdMatch ?? string.Empty).Trim();
        shared.WindowsMonitorNameMatch = (shared.WindowsMonitorNameMatch ?? string.Empty).Trim();
        shared.DdcMacInputCode = Math.Clamp(shared.DdcMacInputCode, 0, 255);
        shared.DdcWindowsInputCode = Math.Clamp(shared.DdcWindowsInputCode, 0, 255);
        shared.PositionInDualMode = string.Equals(shared.PositionInDualMode?.Trim(), "right", StringComparison.OrdinalIgnoreCase)
            ? "right"
            : "left";
        shared.MacBuiltInLogicalHeight = shared.MacBuiltInLogicalHeight <= 0 ? 900 : Math.Clamp(shared.MacBuiltInLogicalHeight, 200, 8640);
        shared.SharedLogicalHeight = shared.SharedLogicalHeight <= 0 ? 1440 : Math.Clamp(shared.SharedLogicalHeight, 200, 8640);

        var primary = Displays.WindowsPrimary;
        primary.Label = string.IsNullOrWhiteSpace(primary.Label) ? "Windows Primary" : primary.Label.Trim();
        primary.WindowsHardwareIdMatch = (primary.WindowsHardwareIdMatch ?? string.Empty).Trim();
        primary.WindowsMonitorNameMatch = (primary.WindowsMonitorNameMatch ?? string.Empty).Trim();

        Displays.MacBuiltIn.Label = string.IsNullOrWhiteSpace(Displays.MacBuiltIn.Label)
            ? "MacBook"
            : Displays.MacBuiltIn.Label.Trim();

        Audio ??= new AudioConfig();
        Audio.WindowsCaptureEndpointMatch = (Audio.WindowsCaptureEndpointMatch ?? string.Empty).Trim();
        Audio.WindowsDirectEndpointMatch = (Audio.WindowsDirectEndpointMatch ?? string.Empty).Trim();
        Audio.MacSharedSpeakerMatch = (Audio.MacSharedSpeakerMatch ?? string.Empty).Trim();
        Audio.MacRightSpeakerName = string.IsNullOrWhiteSpace(Audio.MacRightSpeakerName)
            ? "MacBook"
            : Audio.MacRightSpeakerName.Trim();
        Audio.DefaultDailyRoute = Math.Clamp(Audio.DefaultDailyRoute, 0, 3);
        Audio.OutputGainPercent = Math.Clamp(Audio.OutputGainPercent, 0.0, 200.0);
        Audio.StereoPan = Math.Clamp(Audio.StereoPan, -1.0, 1.0);
        Audio.MacRightBoostDb = Math.Clamp(Audio.MacRightBoostDb, -12.0, 24.0);
        Audio.BufferMs = Math.Clamp(Audio.BufferMs, 12, 250);

        Kvm ??= new KvmConfig();
        if (double.IsNaN(Kvm.MouseSensitivity) || double.IsInfinity(Kvm.MouseSensitivity) || Kvm.MouseSensitivity <= 0.0)
        {
            Kvm.MouseSensitivity = 1.0;
        }
        Kvm.MouseSensitivity = Math.Clamp(Kvm.MouseSensitivity, 0.3, 3.0);
        Kvm.SwitchDelayMs = Math.Clamp(Kvm.SwitchDelayMs, 0, 2000);
        Kvm.SwitchCornerSize = Math.Clamp(Kvm.SwitchCornerSize, 0, 256);

        // Trim optional legacy fields when present; normalize blank strings to null for clean v2 JSON output.
        Kvm.WindowsScreenName = string.IsNullOrWhiteSpace(Kvm.WindowsScreenName) ? null : Kvm.WindowsScreenName.Trim();
        Kvm.MacScreenName = string.IsNullOrWhiteSpace(Kvm.MacScreenName) ? null : Kvm.MacScreenName.Trim();
        Kvm.DeskflowConfigPathMac = string.IsNullOrWhiteSpace(Kvm.DeskflowConfigPathMac) ? null : Kvm.DeskflowConfigPathMac.Trim();
        Kvm.DeskflowCorePathMac = string.IsNullOrWhiteSpace(Kvm.DeskflowCorePathMac) ? null : Kvm.DeskflowCorePathMac.Trim();
        Kvm.DeskflowExecutableWindows = string.IsNullOrWhiteSpace(Kvm.DeskflowExecutableWindows) ? null : Kvm.DeskflowExecutableWindows.Trim();

        return this;
    }

    public string ResolveEffectiveLanguage(string? systemCultureName = null)
    {
        if (string.Equals(Language, "zh", StringComparison.OrdinalIgnoreCase))
        {
            return "zh";
        }
        if (string.Equals(Language, "en", StringComparison.OrdinalIgnoreCase))
        {
            return "en";
        }
        string culture = systemCultureName ?? CultureInfo.CurrentUICulture.Name;
        return culture.StartsWith("zh", StringComparison.OrdinalIgnoreCase) ? "zh" : "en";
    }

    public string ToJson() => JsonSerializer.Serialize(this, JsonOptions);

    public static DeskProfile FromJson(string json)
    {
        if (string.IsNullOrWhiteSpace(json))
        {
            throw new JsonException("Profile JSON cannot be empty.");
        }
        var parsed = JsonSerializer.Deserialize<DeskProfile>(json, JsonOptions)
            ?? throw new JsonException("Failed to deserialize DeskProfile.");
        return parsed.Normalize();
    }

    public static DeskProfile Load(string? path = null)
    {
        string target = string.IsNullOrWhiteSpace(path) ? DefaultProfilePath : path;
        if (!File.Exists(target))
        {
            return CreateDefault();
        }
        string json = File.ReadAllText(target, Encoding.UTF8);
        return FromJson(json);
    }

    public static DeskProfile LoadOrCreate(string? path = null)
    {
        string target = string.IsNullOrWhiteSpace(path) ? DefaultProfilePath : path;
        if (File.Exists(target))
        {
            try
            {
                return Load(target);
            }
            catch
            {
                return CreateDefault();
            }
        }
        var profile = CreateDefault();
        try
        {
            profile.Save(target);
        }
        catch
        {
            // Continue with in-memory defaults if filesystem is read-only.
        }
        return profile;
    }

    public void Save(string? path = null)
    {
        Normalize();
        string target = string.IsNullOrWhiteSpace(path) ? DefaultProfilePath : path;
        string? directory = Path.GetDirectoryName(target);
        if (!string.IsNullOrEmpty(directory))
        {
            Directory.CreateDirectory(directory);
        }

        string tempPath = target + ".tmp." + Guid.NewGuid().ToString("N");
        File.WriteAllText(tempPath, ToJson(), new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
        File.Move(tempPath, target, overwrite: true);
    }
}

public sealed class NetworkConfig
{
    [JsonPropertyName("controlPort")]
    public int ControlPort { get; set; } = 24801;

    [JsonPropertyName("discoveryPort")]
    public int DiscoveryPort { get; set; } = 24802;

    [JsonPropertyName("preferWiredLan")]
    public bool PreferWiredLan { get; set; } = true;

    [JsonPropertyName("deskflowPort")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public int? DeskflowPort { get; set; }
}

public sealed class DisplaysConfig
{
    [JsonPropertyName("sharedMonitor")]
    public SharedMonitorConfig SharedMonitor { get; set; } = new();

    [JsonPropertyName("windowsPrimary")]
    public WindowsPrimaryConfig WindowsPrimary { get; set; } = new();

    [JsonPropertyName("macBuiltIn")]
    public MacBuiltInConfig MacBuiltIn { get; set; } = new();
}

public sealed class SharedMonitorConfig
{
    [JsonPropertyName("label")]
    public string Label { get; set; } = "Shared Monitor";

    [JsonPropertyName("macVendorId")]
    public uint MacVendorId { get; set; }

    [JsonPropertyName("macModelId")]
    public uint MacModelId { get; set; }

    [JsonPropertyName("macDisplayNameMatch")]
    public string MacDisplayNameMatch { get; set; } = string.Empty;

    [JsonPropertyName("windowsHardwareIdMatch")]
    public string WindowsHardwareIdMatch { get; set; } = string.Empty;

    [JsonPropertyName("windowsMonitorNameMatch")]
    public string WindowsMonitorNameMatch { get; set; } = string.Empty;

    [JsonPropertyName("ddcMacInputCode")]
    public int DdcMacInputCode { get; set; } = DdcInputCodes.Hdmi2;

    [JsonPropertyName("ddcWindowsInputCode")]
    public int DdcWindowsInputCode { get; set; } = DdcInputCodes.DisplayPort1;

    [JsonPropertyName("positionInDualMode")]
    public string PositionInDualMode { get; set; } = "left";

    [JsonPropertyName("macBuiltInLogicalHeight")]
    public int MacBuiltInLogicalHeight { get; set; } = 900;

    [JsonPropertyName("sharedLogicalHeight")]
    public int SharedLogicalHeight { get; set; } = 1440;
}

public sealed class WindowsPrimaryConfig
{
    [JsonPropertyName("label")]
    public string Label { get; set; } = "Windows Primary";

    [JsonPropertyName("windowsHardwareIdMatch")]
    public string WindowsHardwareIdMatch { get; set; } = string.Empty;

    [JsonPropertyName("windowsMonitorNameMatch")]
    public string WindowsMonitorNameMatch { get; set; } = string.Empty;
}

public sealed class MacBuiltInConfig
{
    [JsonPropertyName("label")]
    public string Label { get; set; } = "MacBook";
}

public sealed class AudioConfig
{
    [JsonPropertyName("windowsCaptureEndpointMatch")]
    public string WindowsCaptureEndpointMatch { get; set; } = string.Empty;

    [JsonPropertyName("windowsDirectEndpointMatch")]
    public string WindowsDirectEndpointMatch { get; set; } = string.Empty;

    [JsonPropertyName("macSharedSpeakerMatch")]
    public string MacSharedSpeakerMatch { get; set; } = string.Empty;

    [JsonPropertyName("macRightSpeakerName")]
    public string MacRightSpeakerName { get; set; } = "MacBook";

    [JsonPropertyName("defaultDailyRoute")]
    public int DefaultDailyRoute { get; set; } = 2;

    [JsonPropertyName("syncMasterVolume")]
    public bool SyncMasterVolume { get; set; } = true;

    [JsonPropertyName("outputGainPercent")]
    public double OutputGainPercent { get; set; } = 18.0;

    [JsonPropertyName("stereoPan")]
    public double StereoPan { get; set; } = 0.0;

    [JsonPropertyName("macRightBoostDb")]
    public double MacRightBoostDb { get; set; } = 6.0;

    [JsonPropertyName("bufferMs")]
    public int BufferMs { get; set; } = 48;
}

public sealed class KvmConfig
{
    [JsonPropertyName("enabled")]
    public bool Enabled { get; set; } = true;

    [JsonPropertyName("clipboardSync")]
    public bool ClipboardSync { get; set; } = true;

    [JsonPropertyName("naturalScroll")]
    public bool NaturalScroll { get; set; }

    [JsonPropertyName("mouseSensitivity")]
    public double MouseSensitivity { get; set; } = 1.0;

    [JsonPropertyName("swapMacCtrlCmd")]
    public bool SwapMacCtrlCmd { get; set; }

    [JsonPropertyName("switchDelayMs")]
    public int SwitchDelayMs { get; set; } = 90;

    [JsonPropertyName("switchCornerSize")]
    public int SwitchCornerSize { get; set; } = 48;

    // Optional legacy v1 fields retained strictly for backward-compatible profile.json loading.
    [JsonPropertyName("windowsScreenName")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? WindowsScreenName { get; set; }

    [JsonPropertyName("macScreenName")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? MacScreenName { get; set; }

    [JsonPropertyName("deskflowConfigPathMac")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? DeskflowConfigPathMac { get; set; }

    [JsonPropertyName("deskflowCorePathMac")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? DeskflowCorePathMac { get; set; }

    [JsonPropertyName("deskflowExecutableWindows")]
    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public string? DeskflowExecutableWindows { get; set; }
}
