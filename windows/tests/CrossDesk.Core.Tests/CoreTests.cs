using System.Buffers.Binary;
using System.Net;
using System.Text;
using System.Text.Json;
using CrossDesk.Core;
using Xunit;

namespace CrossDesk.Core.Tests;

public sealed class DeskProfileTests
{
    [Fact]
    public void CreateDefault_MatchesSpecDefaultsAndValidatesCleanly()
    {
        var profile = DeskProfile.CreateDefault();

        Assert.Equal(2, profile.SchemaVersion);
        Assert.Equal("auto", profile.Language);
        Assert.Equal(24801, profile.Network.ControlPort);
        Assert.Equal(24802, profile.Network.DiscoveryPort);
        Assert.Equal(24800, profile.Network.DeskflowPort);
        Assert.True(profile.Network.PreferWiredLan);

        Assert.Equal("Shared Monitor", profile.Displays.SharedMonitor.Label);
        Assert.Equal(18, profile.Displays.SharedMonitor.DdcMacInputCode);
        Assert.Equal(15, profile.Displays.SharedMonitor.DdcWindowsInputCode);
        Assert.Equal("left", profile.Displays.SharedMonitor.PositionInDualMode);
        Assert.Equal(900, profile.Displays.SharedMonitor.MacBuiltInLogicalHeight);
        Assert.Equal(1440, profile.Displays.SharedMonitor.SharedLogicalHeight);

        Assert.Equal("WinDesktop", profile.Kvm.WindowsScreenName);
        Assert.Equal("MacBook", profile.Kvm.MacScreenName);
        Assert.False(profile.Kvm.SwapMacCtrlCmd);
        Assert.Equal(90, profile.Kvm.SwitchDelayMs);
        Assert.Equal(48, profile.Kvm.SwitchCornerSize);

        Assert.Empty(profile.Validate());
    }

    [Fact]
    public void JsonRoundTrip_PreservesExactSpecFieldNamesAndValues()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Language = "zh";
        profile.Displays.SharedMonitor.Label = "Studio 27\" QHD";
        profile.Displays.SharedMonitor.MacVendorId = 0x4C44u;
        profile.Displays.SharedMonitor.MacModelId = 0x2701u;
        profile.Displays.SharedMonitor.WindowsHardwareIdMatch = "SHARED27";
        profile.Displays.SharedMonitor.DdcMacInputCode = DdcInputCodes.UsbC;
        profile.Displays.SharedMonitor.DdcWindowsInputCode = DdcInputCodes.DisplayPort2;
        profile.Displays.SharedMonitor.PositionInDualMode = "right";
        profile.Displays.WindowsPrimary.Label = "ProDisplay 27\" 4K";
        profile.Displays.WindowsPrimary.WindowsHardwareIdMatch = "WINMAIN4K";
        profile.Audio.WindowsCaptureEndpointMatch = "ProDisplay";
        profile.Audio.WindowsDirectEndpointMatch = "Studio 27";
        profile.Audio.OutputGainPercent = 22.5;
        profile.Audio.MacRightBoostDb = 7.5;
        profile.Audio.BufferMs = 24;
        profile.Kvm.WindowsScreenName = "Workstation";
        profile.Kvm.MacScreenName = "MacLaptop";
        profile.Kvm.SwapMacCtrlCmd = true;

        string json = profile.ToJson();
        using (JsonDocument doc = JsonDocument.Parse(json))
        {
            var root = doc.RootElement;
            Assert.Equal(2, root.GetProperty("schemaVersion").GetInt32());
            Assert.Equal("zh", root.GetProperty("language").GetString());
            Assert.Equal(0x4C44u, root.GetProperty("displays").GetProperty("sharedMonitor").GetProperty("macVendorId").GetUInt32());
            Assert.Equal(27, root.GetProperty("displays").GetProperty("sharedMonitor").GetProperty("ddcMacInputCode").GetInt32());
            Assert.Equal("right", root.GetProperty("displays").GetProperty("sharedMonitor").GetProperty("positionInDualMode").GetString());
            Assert.Equal(22.5, root.GetProperty("audio").GetProperty("outputGainPercent").GetDouble());
            Assert.Equal("Workstation", root.GetProperty("kvm").GetProperty("windowsScreenName").GetString());
            Assert.True(root.GetProperty("kvm").GetProperty("swapMacCtrlCmd").GetBoolean());
        }

        var restored = DeskProfile.FromJson(json);
        Assert.Equal("zh", restored.Language);
        Assert.Equal(0x4C44u, restored.Displays.SharedMonitor.MacVendorId);
        Assert.Equal(0x2701u, restored.Displays.SharedMonitor.MacModelId);
        Assert.Equal("SHARED27", restored.Displays.SharedMonitor.WindowsHardwareIdMatch);
        Assert.Equal(27, restored.Displays.SharedMonitor.DdcMacInputCode);
        Assert.Equal(16, restored.Displays.SharedMonitor.DdcWindowsInputCode);
        Assert.Equal("right", restored.Displays.SharedMonitor.PositionInDualMode);
        Assert.Equal(22.5, restored.Audio.OutputGainPercent);
        Assert.Equal(7.5, restored.Audio.MacRightBoostDb);
        Assert.Equal(24, restored.Audio.BufferMs);
        Assert.Equal("Workstation", restored.Kvm.WindowsScreenName);
        Assert.Equal("MacLaptop", restored.Kvm.MacScreenName);
        Assert.True(restored.Kvm.SwapMacCtrlCmd);
    }

    [Fact]
    public void Normalize_ClampsInvalidValuesAndSanitizesBadStrings()
    {
        string raw = """
        {
          "schemaVersion": 1,
          "language": "fr",
          "network": { "controlPort": 80, "discoveryPort": 99999, "deskflowPort": 0 },
          "displays": {
            "sharedMonitor": {
              "ddcMacInputCode": 999,
              "ddcWindowsInputCode": -5,
              "positionInDualMode": "TOP",
              "macBuiltInLogicalHeight": -100,
              "sharedLogicalHeight": 0
            }
          },
          "audio": { "outputGainPercent": 500, "stereoPan": -4.0, "bufferMs": 5 },
          "kvm": { "windowsScreenName": "   ", "macScreenName": "", "switchDelayMs": 9999, "switchCornerSize": -10 }
        }
        """;

        var profile = DeskProfile.FromJson(raw);

        Assert.Equal(2, profile.SchemaVersion);
        Assert.Equal("auto", profile.Language);
        Assert.Equal(24801, profile.Network.ControlPort);
        Assert.Equal(24802, profile.Network.DiscoveryPort);
        Assert.Equal(24800, profile.Network.DeskflowPort);
        Assert.Equal(255, profile.Displays.SharedMonitor.DdcMacInputCode);
        Assert.Equal(0, profile.Displays.SharedMonitor.DdcWindowsInputCode);
        Assert.Equal("left", profile.Displays.SharedMonitor.PositionInDualMode);
        Assert.Equal(900, profile.Displays.SharedMonitor.MacBuiltInLogicalHeight);
        Assert.Equal(1440, profile.Displays.SharedMonitor.SharedLogicalHeight);
        Assert.Equal(200.0, profile.Audio.OutputGainPercent);
        Assert.Equal(-1.0, profile.Audio.StereoPan);
        Assert.Equal(12, profile.Audio.BufferMs);
        Assert.Equal("WinDesktop", profile.Kvm.WindowsScreenName);
        Assert.Equal("MacBook", profile.Kvm.MacScreenName);
        Assert.Equal(2000, profile.Kvm.SwitchDelayMs);
        Assert.Equal(0, profile.Kvm.SwitchCornerSize);
    }

    [Fact]
    public void SaveAndLoad_PersistsAtomicallyToCustomPath()
    {
        string tempDir = Path.Combine(Path.GetTempPath(), "CrossDeskTests_" + Guid.NewGuid().ToString("N"));
        string filePath = Path.Combine(tempDir, "profile.json");
        try
        {
            var profile = DeskProfile.CreateDefault();
            profile.Kvm.WindowsScreenName = "DeskPC";
            profile.Save(filePath);

            Assert.True(File.Exists(filePath));
            var loaded = DeskProfile.Load(filePath);
            Assert.Equal("DeskPC", loaded.Kvm.WindowsScreenName);
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }

    [Theory]
    [InlineData("en", "zh-CN", "en")]
    [InlineData("zh", "en-US", "zh")]
    [InlineData("auto", "zh-CN", "zh")]
    [InlineData("auto", "en-US", "en")]
    public void ResolveEffectiveLanguage_RespectsExplicitAndAutoLocale(string setting, string culture, string expected)
    {
        var profile = DeskProfile.CreateDefault();
        profile.Language = setting;
        Assert.Equal(expected, profile.ResolveEffectiveLanguage(culture));
    }

    [Fact]
    public void FromJson_AcceptsBothIntegerAndDecimalOutputGainPercent()
    {
        string intJson = """{"audio": {"outputGainPercent": 18, "stereoPan": 0, "macRightBoostDb": 6}}""";
        string floatJson = """{"audio": {"outputGainPercent": 22.5, "stereoPan": -0.25, "macRightBoostDb": 6.5}}""";

        var fromInt = DeskProfile.FromJson(intJson);
        var fromFloat = DeskProfile.FromJson(floatJson);

        Assert.Equal(18.0, fromInt.Audio.OutputGainPercent);
        Assert.Equal(22.5, fromFloat.Audio.OutputGainPercent);
        Assert.Equal(-0.25, fromFloat.Audio.StereoPan);
        Assert.Equal(6.5, fromFloat.Audio.MacRightBoostDb);
    }
}

public sealed class WireProtocolTests
{
    [Fact]
    public void DiscoveryRequestAndReply_RoundTripExact48ByteCrossDesk2Format()
    {
        Guid nonce = Guid.NewGuid();
        byte[] request = WireProtocol.BuildDiscoveryRequest(nonce);

        Assert.Equal(48, request.Length);
        Assert.Equal("CrossDesk/2?" + nonce.ToString("D"), Encoding.ASCII.GetString(request));
        Assert.True(WireProtocol.TryParseDiscoveryRequest(request, out Guid parsedReq));
        Assert.Equal(nonce, parsedReq);

        Assert.True(WireProtocol.TryCreateDiscoveryReply(request, out byte[] reply));
        Assert.Equal(48, reply.Length);
        Assert.Equal("CrossDesk/2!" + nonce.ToString("D"), Encoding.ASCII.GetString(reply));
        Assert.True(WireProtocol.TryParseDiscoveryReply(reply, out Guid parsedReply));
        Assert.Equal(nonce, parsedReply);

        // Uppercase UUIDs (such as Apple Foundation UUID.uuidString) must be echoed verbatim.
        string upperId = nonce.ToString("D").ToUpperInvariant();
        byte[] upperReq = Encoding.ASCII.GetBytes("CrossDesk/2?" + upperId);
        Assert.True(WireProtocol.TryCreateDiscoveryReply(upperReq, out byte[] upperReply));
        Assert.Equal("CrossDesk/2!" + upperId, Encoding.ASCII.GetString(upperReply));
    }

    [Fact]
    public void DiscoveryParser_RejectsInvalidPrefixLengthAndUuid()
    {
        byte[] badPrefix = Encoding.ASCII.GetBytes("WrongProto2?" + Guid.NewGuid().ToString("D"));
        byte[] tooShort = Encoding.ASCII.GetBytes("CrossDesk/2?short");
        byte[] badUuid = Encoding.ASCII.GetBytes("CrossDesk/2?zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz");

        Assert.False(WireProtocol.TryParseDiscoveryRequest(badPrefix, out _));
        Assert.False(WireProtocol.TryParseDiscoveryRequest(tooShort, out _));
        Assert.False(WireProtocol.TryParseDiscoveryRequest(badUuid, out _));
    }

    [Theory]
    [InlineData(0, false, true, -1000)]
    [InlineData(42, false, true, -1042)]
    [InlineData(100, false, true, -1100)]
    [InlineData(0, true, true, -2000)]
    [InlineData(75, true, true, -2075)]
    [InlineData(100, true, true, -2100)]
    [InlineData(50, false, false, -1999)]
    public void VolumeCode_EncodesAndDecodesSpecRange(int pct, bool muted, bool active, int expectedCode)
    {
        int encoded = WireProtocol.EncodeVolumeCode(pct, muted, active);
        Assert.Equal(expectedCode, encoded);

        Assert.True(WireProtocol.TryDecodeVolumeCode(encoded, out int decPct, out bool decMuted, out bool decActive));
        Assert.Equal(active, decActive);
        if (active)
        {
            Assert.Equal(pct, decPct);
            Assert.Equal(muted, decMuted);
        }
    }

    [Fact]
    public void VolumeCode_ClampsOutOfRangeAndRejectsNonVolumeCodes()
    {
        Assert.Equal(-1000, WireProtocol.EncodeVolumeCode(-25, muted: false, active: true));
        Assert.Equal(-2100, WireProtocol.EncodeVolumeCode(180, muted: true, active: true));
        Assert.False(WireProtocol.TryDecodeVolumeCode(StatusCodes.LayoutDaily3Screen, out _, out _, out _));
        Assert.False(WireProtocol.TryDecodeVolumeCode(StatusCodes.JsonControlFrame, out _, out _, out _));
    }

    [Fact]
    public void PcmAndStatusFrames_EncodeDecodeAndValidateAlignment()
    {
        byte[] statusBytes = WireProtocol.EncodeStatusFrame(StatusCodes.SessionReady);
        Assert.Equal(4, statusBytes.Length);
        Assert.Equal(-3, BinaryPrimitives.ReadInt32LittleEndian(statusBytes));
        Assert.True(WireProtocol.TryDecodeServerFrame(statusBytes, out ServerFrame statusFrame, out int statusConsumed));
        Assert.Equal(ServerFrameKind.Status, statusFrame.Kind);
        Assert.Equal(StatusCodes.SessionReady, statusFrame.Code);
        Assert.Equal(4, statusConsumed);

        byte[] pcmPayload = new byte[192];
        for (int i = 0; i < pcmPayload.Length; i++) pcmPayload[i] = (byte)(i & 0xFF);
        byte[] pcmFrame = WireProtocol.EncodePcmFrame(pcmPayload);
        Assert.Equal(196, pcmFrame.Length);
        Assert.True(WireProtocol.TryDecodeServerFrame(pcmFrame, out ServerFrame decodedPcm, out int pcmConsumed));
        Assert.Equal(ServerFrameKind.PcmAudio, decodedPcm.Kind);
        Assert.Equal(192, decodedPcm.Code);
        Assert.Equal(pcmPayload, decodedPcm.Payload);
        Assert.Equal(196, pcmConsumed);

        Assert.Throws<ArgumentOutOfRangeException>(() => WireProtocol.EncodePcmFrame(new byte[3]));
        Assert.Throws<ArgumentOutOfRangeException>(() => WireProtocol.EncodePcmFrame(new byte[16388]));
    }

    [Fact]
    public void JsonControlFrame_Minus100CapabilitiesRoundTripAndCoalescedStream()
    {
        var caps = new WindowsCapabilities
        {
            Type = "capabilities",
            Version = "1.0.0",
            Displays =
            {
                new WindowsDisplayInfo
                {
                    DeviceName = @"\\.\DISPLAY1",
                    HardwareId = @"MONITOR\WINMAIN4K\0001",
                    FriendlyName = "ProDisplay 27\" 4K",
                    IsPrimary = true,
                    X = 0,
                    Y = 0,
                    Width = 3840,
                    Height = 2160,
                    DdcSupported = true
                }
            },
            AudioEndpoints =
            {
                new WindowsAudioEndpoint
                {
                    Id = "{0.0.0.00000000}.{11111111-2222-3333-4444-555555555555}",
                    Name = "ProDisplay 27\" 4K (HD Audio)",
                    IsDefault = true
                }
            },
            DeskflowDetected = true,
            DeskflowScreens = { "WinDesktop", "MacBook" }
        };

        byte[] statusPart = WireProtocol.EncodeStatusFrame(StatusCodes.LayoutDaily3Screen);
        byte[] jsonPart = WireProtocol.EncodeJsonControlFrame(caps);

        Assert.Equal(-100, BinaryPrimitives.ReadInt32LittleEndian(jsonPart.AsSpan(0, 4)));
        uint jsonLen = BinaryPrimitives.ReadUInt32LittleEndian(jsonPart.AsSpan(4, 4));
        Assert.Equal((uint)(jsonPart.Length - 8), jsonLen);

        // Verify partial buffer returns false cleanly
        Assert.False(WireProtocol.TryDecodeServerFrame(jsonPart.AsSpan(0, 6), out _, out _));
        Assert.False(WireProtocol.TryDecodeServerFrame(jsonPart.AsSpan(0, jsonPart.Length - 1), out _, out _));

        // Verify coalesced buffer decodes both frames back-to-back
        byte[] combined = new byte[statusPart.Length + jsonPart.Length];
        Buffer.BlockCopy(statusPart, 0, combined, 0, statusPart.Length);
        Buffer.BlockCopy(jsonPart, 0, combined, statusPart.Length, jsonPart.Length);

        Assert.True(WireProtocol.TryDecodeServerFrame(combined, out ServerFrame first, out int c1));
        Assert.Equal(ServerFrameKind.Status, first.Kind);
        Assert.Equal(StatusCodes.LayoutDaily3Screen, first.Code);

        Assert.True(WireProtocol.TryDecodeServerFrame(combined.AsSpan(c1), out ServerFrame second, out int c2));
        Assert.Equal(ServerFrameKind.JsonControl, second.Kind);
        Assert.Equal(StatusCodes.JsonControlFrame, second.Code);
        Assert.Equal(combined.Length, c1 + c2);

        var decodedCaps = JsonSerializer.Deserialize<WindowsCapabilities>(second.PayloadAsUtf8(), WireProtocol.WireJsonOptions);
        Assert.NotNull(decodedCaps);
        Assert.Equal("capabilities", decodedCaps!.Type);
        Assert.Single(decodedCaps.Displays);
        Assert.Equal("ProDisplay 27\" 4K", decodedCaps.Displays[0].FriendlyName);
        Assert.True(decodedCaps.Displays[0].DdcSupported);
        Assert.Single(decodedCaps.AudioEndpoints);
        Assert.True(decodedCaps.DeskflowDetected);
        Assert.Equal(new[] { "WinDesktop", "MacBook" }, decodedCaps.DeskflowScreens);
    }

    [Fact]
    public void ProfilePushCommand_RoundTripsThroughStreamReader()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Kvm.WindowsScreenName = "StudioPC";
        profile.Displays.SharedMonitor.DdcMacInputCode = DdcInputCodes.Hdmi1;

        byte[] packet = WireProtocol.EncodeProfilePushCommand(profile);
        Assert.Equal(ClientCommands.PushProfileJson, packet[0]);

        using var ms = new MemoryStream(packet, 1, packet.Length - 1);
        Assert.True(WireProtocol.TryReadProfilePushPayload(ms, out string json));
        var parsed = DeskProfile.FromJson(json);
        Assert.Equal("StudioPC", parsed.Kvm.WindowsScreenName);
        Assert.Equal(DdcInputCodes.Hdmi1, parsed.Displays.SharedMonitor.DdcMacInputCode);
    }
}

public sealed class DeskflowConfigPatcherTests
{
    [Theory]
    [InlineData(900, 1440, 63)]
    [InlineData(881, 1440, 61)]
    [InlineData(900, 1080, 83)]
    [InlineData(900, 2160, 42)]
    [InlineData(1080, 1080, 100)]
    [InlineData(1440, 900, 100)]
    [InlineData(50, 2160, 10)]
    [InlineData(0, 1440, 100)]
    public void ComputeBuiltInEdgePercent_MatchesDynamicGeometryFormula(int macHeight, int sharedHeight, int expected)
    {
        Assert.Equal(expected, DeskflowConfigPatcher.ComputeBuiltInEdgePercent(macHeight, sharedHeight));
    }

    [Fact]
    public void BuildLinksSection_SupportsLeftAndRightPositionsWithCustomScreenNames()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Kvm.WindowsScreenName = "WorkPC";
        profile.Kvm.MacScreenName = "StudioMac";
        profile.Displays.SharedMonitor.MacBuiltInLogicalHeight = 900;
        profile.Displays.SharedMonitor.SharedLogicalHeight = 2160;
        profile.Displays.SharedMonitor.PositionInDualMode = "left";

        string dailyLeft = DeskflowConfigPatcher.BuildLinksSection(profile, dualMode: false);
        Assert.Contains("WorkPC:", dailyLeft);
        Assert.Contains("StudioMac:", dailyLeft);
        Assert.Contains("left = StudioMac(0,100)", dailyLeft);
        Assert.Contains("right(0,100) = StudioMac(0,42)", dailyLeft);
        Assert.Contains("left(0,42) = WorkPC(0,100)", dailyLeft);
        Assert.Contains("right(0,100) = WorkPC(0,100)", dailyLeft);

        string dualLeft = DeskflowConfigPatcher.BuildLinksSection(profile, dualMode: true);
        Assert.Contains("right = StudioMac", dualLeft);
        Assert.Contains("left = WorkPC", dualLeft);

        profile.Displays.SharedMonitor.PositionInDualMode = "right";
        string dailyRight = DeskflowConfigPatcher.BuildLinksSection(profile, dualMode: false);
        Assert.Contains("right = StudioMac(0,100)", dailyRight);
        Assert.Contains("left(0,100) = StudioMac(0,42)", dailyRight);
        Assert.Contains("right(0,42) = WorkPC(0,100)", dailyRight);
        Assert.Contains("left(0,100) = WorkPC(0,100)", dailyRight);

        string dualRight = DeskflowConfigPatcher.BuildLinksSection(profile, dualMode: true);
        Assert.Contains("left = StudioMac", dualRight);
        Assert.Contains("right = WorkPC", dualRight);
    }

    [Fact]
    public void PatchHomeConfig_ReplacesLinksStripsLegacyHotkeysAndUpdatesOptions()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Kvm.WindowsScreenName = "WinDesktop";
        profile.Kvm.MacScreenName = "MacBook";
        profile.Kvm.SwitchDelayMs = 120;
        profile.Kvm.SwitchCornerSize = 64;
        profile.Displays.SharedMonitor.MacBuiltInLogicalHeight = 900;
        profile.Displays.SharedMonitor.SharedLogicalHeight = 1080;

        string existing = """
        section: screens
            WinDesktop:
            MacBook:
        end
        section: links
            WinDesktop:
                right = MacBook
        end
        section: options
            relativeMouseMoves = false
            keystroke(control+alt+f) = switchToScreen(WinDesktop)
            keystroke(control+alt+m) = lockCursorToScreen(toggle)
            switchDelay = 50
        end
        """;

        string patched = DeskflowConfigPatcher.PatchHomeConfig(existing, profile, dualMode: false);

        Assert.Contains("section: screens", patched);
        Assert.Contains("right(0,100) = MacBook(0,83)", patched);
        Assert.DoesNotContain("keystroke(control+alt+f)", patched);
        Assert.DoesNotContain("keystroke(control+alt+m)", patched);
        Assert.Contains("switchDelay = 120", patched);
        Assert.Contains("switchCorners = +top-left +top-right", patched);
        Assert.Contains("switchCornerSize = 64", patched);
    }

    [Fact]
    public void PatchDeskflowIni_EnforcesTlsAndPatchesInterfaceCornersAndSwap()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Kvm.WindowsScreenName = "WinDesktop";
        profile.Kvm.MacScreenName = "MacBook";
        profile.Kvm.SwitchCornerSize = 56;

        string ini = """
        [General]
        interface=192.168.10.20
        tlsEnabled=true
        checkPeerFingerprints=true

        [computer_WinDesktop]
        switchCornerSize=20

        [computer_MacBook]
        modifierCtrl=ctrl
        modifierSuper=super
        """;

        string withIp = DeskflowConfigPatcher.PatchInterface(ini, "10.0.0.15");
        Assert.Contains("interface=10.0.0.15", withIp);

        string withCorners = DeskflowConfigPatcher.PatchCorners(withIp, profile);
        Assert.Contains("switchCornerTopLeft=true", withCorners);
        Assert.Contains("switchCornerTopRight=true", withCorners);
        Assert.Contains("switchCornerSize=56", withCorners);

        string swapped = DeskflowConfigPatcher.PatchMacModifierSwap(withCorners, profile, swapCtrlCmd: true);
        Assert.Contains("modifierCtrl=super", swapped);
        Assert.Contains("modifierSuper=ctrl", swapped);

        string unswapped = DeskflowConfigPatcher.PatchMacModifierSwap(swapped, profile, swapCtrlCmd: false);
        Assert.Contains("modifierCtrl=ctrl", unswapped);
        Assert.Contains("modifierSuper=super", unswapped);

        string insecureIni = "[General]\ninterface=10.0.0.1\ntlsEnabled=false\n";
        Assert.Throws<InvalidDataException>(() => DeskflowConfigPatcher.PatchInterface(insecureIni, "10.0.0.2"));
    }

    [Fact]
    public void ParseConfiguredScreens_ExtractsUniqueScreensFromIniAndHomeConf()
    {
        string ini = "[computer_WinDesktop]\n[computer_MacBook]\n";
        string home = "section: links\n    WinDesktop:\n        right = MacBook\n    ExtraNode:\nend\n";
        var screens = DeskflowConfigPatcher.ParseConfiguredScreens(ini, home);
        Assert.Equal(new[] { "WinDesktop", "MacBook", "ExtraNode" }, screens);
    }
}

public sealed class LanPolicyTests
{
    [Theory]
    [InlineData("10.0.0.1", true)]
    [InlineData("10.255.255.254", true)]
    [InlineData("172.16.0.1", true)]
    [InlineData("172.31.255.254", true)]
    [InlineData("192.168.0.10", true)]
    [InlineData("192.168.100.50", true)]
    [InlineData("172.15.255.254", false)]
    [InlineData("172.32.0.1", false)]
    [InlineData("8.8.8.8", false)]
    [InlineData("127.0.0.1", false)]
    [InlineData("169.254.1.10", false)]
    [InlineData("::1", false)]
    [InlineData("fe80::1", false)]
    public void IsPrivate_ValidatesRfc1918Ipv4Only(string ipText, bool expected)
    {
        Assert.Equal(expected, LanPolicy.IsPrivate(IPAddress.Parse(ipText)));
    }

    [Fact]
    public void LanSubnet_AllowsSameSubnetPrivatePeersOnly()
    {
        var subnet = new LanSubnet(IPAddress.Parse("192.168.50.10"), IPAddress.Parse("255.255.255.0"));

        Assert.True(subnet.Allows(IPAddress.Parse("192.168.50.25")));
        Assert.False(subnet.Allows(IPAddress.Parse("192.168.50.10"))); // self rejected
        Assert.False(subnet.Allows(IPAddress.Parse("192.168.51.25"))); // different subnet rejected
        Assert.False(subnet.Allows(IPAddress.Parse("1.1.1.1")));       // public IP rejected
        Assert.False(subnet.Allows(IPAddress.IPv6Loopback));           // IPv6 rejected

        var same = new LanSubnet(IPAddress.Parse("192.168.50.10"), IPAddress.Parse("255.255.255.0"));
        var diff = new LanSubnet(IPAddress.Parse("192.168.50.11"), IPAddress.Parse("255.255.255.0"));
        Assert.True(subnet.SameAs(same));
        Assert.False(subnet.SameAs(diff));
    }
}
