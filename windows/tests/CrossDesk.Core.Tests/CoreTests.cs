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
    public void CreateDefault_MatchesV2NativeKvmDefaultsAndValidatesCleanly()
    {
        var profile = DeskProfile.CreateDefault();

        Assert.Equal(2, profile.SchemaVersion);
        Assert.Equal("auto", profile.Language);
        Assert.Equal(24801, profile.Network.ControlPort);
        Assert.Equal(24802, profile.Network.DiscoveryPort);
        Assert.Null(profile.Network.DeskflowPort);
        Assert.True(profile.Network.PreferWiredLan);

        Assert.Equal("Shared Monitor", profile.Displays.SharedMonitor.Label);
        Assert.Equal(18, profile.Displays.SharedMonitor.DdcMacInputCode);
        Assert.Equal(15, profile.Displays.SharedMonitor.DdcWindowsInputCode);
        Assert.Equal("left", profile.Displays.SharedMonitor.PositionInDualMode);
        Assert.Equal(900, profile.Displays.SharedMonitor.MacBuiltInLogicalHeight);
        Assert.Equal(1440, profile.Displays.SharedMonitor.SharedLogicalHeight);

        Assert.True(profile.Kvm.Enabled);
        Assert.True(profile.Kvm.ClipboardSync);
        Assert.False(profile.Kvm.NaturalScroll);
        Assert.Equal(1.0, profile.Kvm.MouseSensitivity);
        Assert.False(profile.Kvm.SwapMacCtrlCmd);
        Assert.Equal(90, profile.Kvm.SwitchDelayMs);
        Assert.Equal(48, profile.Kvm.SwitchCornerSize);
        Assert.Null(profile.Kvm.WindowsScreenName);
        Assert.Null(profile.Kvm.MacScreenName);
        Assert.Null(profile.Kvm.DeskflowConfigPathMac);
        Assert.Null(profile.Kvm.DeskflowCorePathMac);
        Assert.Null(profile.Kvm.DeskflowExecutableWindows);

        Assert.Empty(profile.Validate());

        // Clean v2 JSON omits legacy Deskflow fields when null.
        using JsonDocument doc = JsonDocument.Parse(profile.ToJson());
        JsonElement kvm = doc.RootElement.GetProperty("kvm");
        Assert.True(kvm.GetProperty("enabled").GetBoolean());
        Assert.True(kvm.GetProperty("clipboardSync").GetBoolean());
        Assert.False(kvm.GetProperty("naturalScroll").GetBoolean());
        Assert.Equal(1.0, kvm.GetProperty("mouseSensitivity").GetDouble());
        Assert.False(kvm.GetProperty("swapMacCtrlCmd").GetBoolean());
        Assert.Equal(90, kvm.GetProperty("switchDelayMs").GetInt32());
        Assert.Equal(48, kvm.GetProperty("switchCornerSize").GetInt32());
        Assert.False(kvm.TryGetProperty("deskflowExecutableWindows", out _));
        Assert.False(kvm.TryGetProperty("deskflowCorePathMac", out _));
    }

    [Fact]
    public void JsonRoundTrip_PreservesExactV2SpecFieldNamesAndValues()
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
        profile.Kvm.Enabled = false;
        profile.Kvm.ClipboardSync = false;
        profile.Kvm.NaturalScroll = true;
        profile.Kvm.MouseSensitivity = 1.45;
        profile.Kvm.SwapMacCtrlCmd = true;
        profile.Kvm.SwitchDelayMs = 120;
        profile.Kvm.SwitchCornerSize = 64;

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

            var kvm = root.GetProperty("kvm");
            Assert.False(kvm.GetProperty("enabled").GetBoolean());
            Assert.False(kvm.GetProperty("clipboardSync").GetBoolean());
            Assert.True(kvm.GetProperty("naturalScroll").GetBoolean());
            Assert.Equal(1.45, kvm.GetProperty("mouseSensitivity").GetDouble());
            Assert.True(kvm.GetProperty("swapMacCtrlCmd").GetBoolean());
            Assert.Equal(120, kvm.GetProperty("switchDelayMs").GetInt32());
            Assert.Equal(64, kvm.GetProperty("switchCornerSize").GetInt32());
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
        Assert.False(restored.Kvm.Enabled);
        Assert.False(restored.Kvm.ClipboardSync);
        Assert.True(restored.Kvm.NaturalScroll);
        Assert.Equal(1.45, restored.Kvm.MouseSensitivity);
        Assert.True(restored.Kvm.SwapMacCtrlCmd);
        Assert.Equal(120, restored.Kvm.SwitchDelayMs);
        Assert.Equal(64, restored.Kvm.SwitchCornerSize);
        Assert.Empty(restored.Validate());
    }

    [Fact]
    public void FromJson_BackwardCompatibleWithLegacyV1DeskflowProfile()
    {
        string legacyJson = """
        {
          "schemaVersion": 2,
          "language": "en",
          "network": {
            "controlPort": 24801,
            "discoveryPort": 24802,
            "deskflowPort": 24800,
            "preferWiredLan": true
          },
          "kvm": {
            "windowsScreenName": "Workstation",
            "macScreenName": "MacLaptop",
            "swapMacCtrlCmd": true,
            "switchDelayMs": 110,
            "switchCornerSize": 32,
            "deskflowConfigPathMac": "/custom/deskflow.conf",
            "deskflowCorePathMac": "/Applications/Deskflow.app/Contents/MacOS/deskflow-core",
            "deskflowExecutableWindows": "C:\\Program Files\\Deskflow\\deskflow-core.exe"
          }
        }
        """;

        var profile = DeskProfile.FromJson(legacyJson);

        Assert.Equal(24800, profile.Network.DeskflowPort);
        Assert.True(profile.Kvm.Enabled);
        Assert.True(profile.Kvm.ClipboardSync);
        Assert.False(profile.Kvm.NaturalScroll);
        Assert.Equal(1.0, profile.Kvm.MouseSensitivity);
        Assert.True(profile.Kvm.SwapMacCtrlCmd);
        Assert.Equal(110, profile.Kvm.SwitchDelayMs);
        Assert.Equal(32, profile.Kvm.SwitchCornerSize);
        Assert.Equal("Workstation", profile.Kvm.WindowsScreenName);
        Assert.Equal("MacLaptop", profile.Kvm.MacScreenName);
        Assert.Empty(profile.Validate());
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
          "kvm": {
            "windowsScreenName": "   ",
            "macScreenName": "",
            "mouseSensitivity": 9.5,
            "switchDelayMs": 9999,
            "switchCornerSize": -10
          }
        }
        """;

        var profile = DeskProfile.FromJson(raw);

        Assert.Equal(2, profile.SchemaVersion);
        Assert.Equal("auto", profile.Language);
        Assert.Equal(24801, profile.Network.ControlPort);
        Assert.Equal(24802, profile.Network.DiscoveryPort);
        Assert.Null(profile.Network.DeskflowPort);
        Assert.Equal(255, profile.Displays.SharedMonitor.DdcMacInputCode);
        Assert.Equal(0, profile.Displays.SharedMonitor.DdcWindowsInputCode);
        Assert.Equal("left", profile.Displays.SharedMonitor.PositionInDualMode);
        Assert.Equal(900, profile.Displays.SharedMonitor.MacBuiltInLogicalHeight);
        Assert.Equal(1440, profile.Displays.SharedMonitor.SharedLogicalHeight);
        Assert.Equal(200.0, profile.Audio.OutputGainPercent);
        Assert.Equal(-1.0, profile.Audio.StereoPan);
        Assert.Equal(12, profile.Audio.BufferMs);
        Assert.Equal(3.0, profile.Kvm.MouseSensitivity);
        Assert.Equal(2000, profile.Kvm.SwitchDelayMs);
        Assert.Equal(0, profile.Kvm.SwitchCornerSize);
        Assert.Null(profile.Kvm.WindowsScreenName);
        Assert.Null(profile.Kvm.MacScreenName);
        Assert.Empty(profile.Validate());

        // Non-positive sensitivity resets to 1.0; low positive sensitivity clamps to 0.3.
        var zeroSens = DeskProfile.FromJson("""{"kvm": {"mouseSensitivity": -2.0}}""");
        Assert.Equal(1.0, zeroSens.Kvm.MouseSensitivity);
        var lowSens = DeskProfile.FromJson("""{"kvm": {"mouseSensitivity": 0.1}}""");
        Assert.Equal(0.3, lowSens.Kvm.MouseSensitivity);
    }

    [Fact]
    public void SaveAndLoad_PersistsAtomicallyToCustomPath()
    {
        string tempDir = Path.Combine(Path.GetTempPath(), "CrossDeskTests_" + Guid.NewGuid().ToString("N"));
        string filePath = Path.Combine(tempDir, "profile.json");
        try
        {
            var profile = DeskProfile.CreateDefault();
            profile.Kvm.MouseSensitivity = 1.75;
            profile.Kvm.NaturalScroll = true;
            profile.Save(filePath);

            Assert.True(File.Exists(filePath));
            var loaded = DeskProfile.Load(filePath);
            Assert.Equal(1.75, loaded.Kvm.MouseSensitivity);
            Assert.True(loaded.Kvm.NaturalScroll);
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
        Assert.False(WireProtocol.TryDecodeVolumeCode(StatusCodes.KvmEventFrame, out _, out _, out _));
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

        Assert.Throws<ArgumentOutOfRangeException>(() => WireProtocol.EncodeStatusFrame(StatusCodes.JsonControlFrame));
        Assert.Throws<ArgumentOutOfRangeException>(() => WireProtocol.EncodeStatusFrame(StatusCodes.KvmEventFrame));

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
            Version = "2.0.0",
            KvmMode = "native",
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
            DeskflowDetected = false
        };

        byte[] statusPart = WireProtocol.EncodeStatusFrame(StatusCodes.LayoutDaily3Screen);
        byte[] jsonPart = WireProtocol.EncodeJsonControlFrame(caps);

        Assert.Equal(-100, BinaryPrimitives.ReadInt32LittleEndian(jsonPart.AsSpan(0, 4)));
        uint jsonLen = BinaryPrimitives.ReadUInt32LittleEndian(jsonPart.AsSpan(4, 4));
        Assert.Equal((uint)(jsonPart.Length - 8), jsonLen);

        Assert.False(WireProtocol.TryDecodeServerFrame(jsonPart.AsSpan(0, 6), out _, out _));
        Assert.False(WireProtocol.TryDecodeServerFrame(jsonPart.AsSpan(0, jsonPart.Length - 1), out _, out _));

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
        Assert.Equal("2.0.0", decodedCaps.Version);
        Assert.Equal("native", decodedCaps.KvmMode);
        Assert.Single(decodedCaps.Displays);
        Assert.Equal("ProDisplay 27\" 4K", decodedCaps.Displays[0].FriendlyName);
        Assert.True(decodedCaps.Displays[0].DdcSupported);
        Assert.Single(decodedCaps.AudioEndpoints);
        Assert.False(decodedCaps.DeskflowDetected);
        Assert.Empty(decodedCaps.DeskflowScreens);
    }

    [Fact]
    public void KvmEventFrames_Minus101_AllEightBinaryPayloadsMatchSpecByteForByte()
    {
        // 1. EnterMac (0x01, 7 bytes payload, 15 bytes framed)
        ushort mods = (ushort)(KvmModifiers.Shift | KvmModifiers.Control | KvmModifiers.CapsLock); // 0x0013
        byte[] enterFrame = WireProtocol.EncodeKvmEnterMacFrame(KvmEntryEdges.FromWindowsLeft, 0x8000, mods);
        Assert.Equal(15, enterFrame.Length);
        Assert.Equal(new byte[] { 0x9B, 0xFF, 0xFF, 0xFF, 0x07, 0x00, 0x00, 0x00, 0x01, 0x01, 0x00, 0x80, 0x13, 0x00, 0x00 }, enterFrame);
        Assert.True(WireProtocol.TryDecodeServerFrame(enterFrame, out ServerFrame f1, out int c1));
        Assert.Equal(ServerFrameKind.KvmEvent, f1.Kind);
        Assert.Equal(StatusCodes.KvmEventFrame, f1.Code);
        Assert.Equal(15, c1);
        Assert.True(WireProtocol.TryDecodeKvmEvent(f1.Payload, out KvmEvent e1));
        Assert.Equal(KvmEventTypes.EnterMac, e1.EventType);
        Assert.Equal(KvmEntryEdges.FromWindowsLeft, e1.EntryEdge);
        Assert.Equal((ushort)0x8000, e1.NormY);
        Assert.Equal(mods, e1.Modifiers);

        // 2. LeaveMac (0x02, 1 byte payload, 9 bytes framed)
        byte[] leaveFrame = WireProtocol.EncodeKvmLeaveMacFrame();
        Assert.Equal(new byte[] { 0x9B, 0xFF, 0xFF, 0xFF, 0x01, 0x00, 0x00, 0x00, 0x02 }, leaveFrame);
        Assert.True(WireProtocol.TryDecodeServerFrame(leaveFrame, out ServerFrame f2, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f2.Payload, out KvmEvent e2));
        Assert.Equal(KvmEventTypes.LeaveMac, e2.EventType);

        // 3. MouseMoveRelative (0x03, 5 bytes payload, 13 bytes framed)
        byte[] moveFrame = WireProtocol.EncodeKvmMouseMoveRelativeFrame(-25, 412);
        Assert.Equal(13, moveFrame.Length);
        Assert.Equal(0x03, moveFrame[8]);
        Assert.Equal(-25, BinaryPrimitives.ReadInt16LittleEndian(moveFrame.AsSpan(9, 2)));
        Assert.Equal(412, BinaryPrimitives.ReadInt16LittleEndian(moveFrame.AsSpan(11, 2)));
        Assert.True(WireProtocol.TryDecodeServerFrame(moveFrame, out ServerFrame f3, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f3.Payload, out KvmEvent e3));
        Assert.Equal(KvmEventTypes.MouseMoveRelative, e3.EventType);
        Assert.Equal((short)-25, e3.DeltaX);
        Assert.Equal((short)412, e3.DeltaY);

        // 4. MouseButton (0x04, 3 bytes payload, 11 bytes framed)
        byte[] btnFrame = WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Forward, pressed: true);
        Assert.Equal(new byte[] { 0x9B, 0xFF, 0xFF, 0xFF, 0x03, 0x00, 0x00, 0x00, 0x04, 0x04, 0x01 }, btnFrame);
        Assert.True(WireProtocol.TryDecodeServerFrame(btnFrame, out ServerFrame f4, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f4.Payload, out KvmEvent e4));
        Assert.Equal(KvmEventTypes.MouseButton, e4.EventType);
        Assert.Equal(KvmMouseButtons.Forward, e4.Button);
        Assert.True(e4.Pressed);

        // 5. MouseWheel (0x05, 5 bytes payload, 13 bytes framed)
        byte[] wheelFrame = WireProtocol.EncodeKvmMouseWheelFrame(120, -240);
        Assert.Equal(13, wheelFrame.Length);
        Assert.Equal(0x05, wheelFrame[8]);
        Assert.Equal(120, BinaryPrimitives.ReadInt16LittleEndian(wheelFrame.AsSpan(9, 2)));
        Assert.Equal(-240, BinaryPrimitives.ReadInt16LittleEndian(wheelFrame.AsSpan(11, 2)));
        Assert.True(WireProtocol.TryDecodeServerFrame(wheelFrame, out ServerFrame f5, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f5.Payload, out KvmEvent e5));
        Assert.Equal(KvmEventTypes.MouseWheel, e5.EventType);
        Assert.Equal((short)120, e5.DeltaX);
        Assert.Equal((short)-240, e5.DeltaY);

        // 6. KeyEvent (0x06, 6 bytes payload, 14 bytes framed)
        byte[] keyFrame = WireProtocol.EncodeKvmKeyEventFrame(0x4B, extended: true, pressed: true, isRepeat: true);
        Assert.Equal(new byte[] { 0x9B, 0xFF, 0xFF, 0xFF, 0x06, 0x00, 0x00, 0x00, 0x06, 0x4B, 0x00, 0x01, 0x01, 0x01 }, keyFrame);
        Assert.True(WireProtocol.TryDecodeServerFrame(keyFrame, out ServerFrame f6, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f6.Payload, out KvmEvent e6));
        Assert.Equal(KvmEventTypes.KeyEvent, e6.EventType);
        Assert.Equal((ushort)0x4B, e6.ScanCode);
        Assert.True(e6.Extended);
        Assert.True(e6.Pressed);
        Assert.True(e6.IsRepeat);

        // 7. ReleaseAll (0x07, 1 byte payload, 9 bytes framed)
        byte[] relFrame = WireProtocol.EncodeKvmReleaseAllFrame();
        Assert.Equal(new byte[] { 0x9B, 0xFF, 0xFF, 0xFF, 0x01, 0x00, 0x00, 0x00, 0x07 }, relFrame);
        Assert.True(WireProtocol.TryDecodeServerFrame(relFrame, out ServerFrame f7, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f7.Payload, out KvmEvent e7));
        Assert.Equal(KvmEventTypes.ReleaseAll, e7.EventType);

        // 8. ClipboardText (0x08, 5 + N bytes payload)
        string sampleClip = "CrossDesk v2.0 剪贴板同步 🚀";
        byte[] clipUtf8 = Encoding.UTF8.GetBytes(sampleClip);
        byte[] clipFrame = WireProtocol.EncodeKvmClipboardTextFrame(42u, sampleClip);
        Assert.Equal(8 + 5 + clipUtf8.Length, clipFrame.Length);
        Assert.Equal(-101, BinaryPrimitives.ReadInt32LittleEndian(clipFrame.AsSpan(0, 4)));
        Assert.Equal((uint)(5 + clipUtf8.Length), BinaryPrimitives.ReadUInt32LittleEndian(clipFrame.AsSpan(4, 4)));
        Assert.Equal(0x08, clipFrame[8]);
        Assert.Equal(42u, BinaryPrimitives.ReadUInt32LittleEndian(clipFrame.AsSpan(9, 4)));
        Assert.True(WireProtocol.TryDecodeServerFrame(clipFrame, out ServerFrame f8, out _));
        Assert.True(WireProtocol.TryDecodeKvmEvent(f8.Payload, out KvmEvent e8));
        Assert.Equal(KvmEventTypes.ClipboardText, e8.EventType);
        Assert.Equal(42u, e8.ClipboardSeq);
        Assert.Equal(sampleClip, e8.ClipboardText);
    }

    [Fact]
    public void KvmEventFrames_HandleFragmentationCoalescingAndBoundsChecks()
    {
        byte[] m1 = WireProtocol.EncodeKvmMouseMoveRelativeFrame(10, -5);
        byte[] m2 = WireProtocol.EncodeKvmMouseButtonFrame(KvmMouseButtons.Left, true);
        byte[] combined = new byte[m1.Length + m2.Length];
        Buffer.BlockCopy(m1, 0, combined, 0, m1.Length);
        Buffer.BlockCopy(m2, 0, combined, m1.Length, m2.Length);

        // Partial headers and partial payloads must return false cleanly.
        Assert.False(WireProtocol.TryDecodeServerFrame(combined.AsSpan(0, 3), out _, out _));
        Assert.False(WireProtocol.TryDecodeServerFrame(combined.AsSpan(0, 7), out _, out _));
        Assert.False(WireProtocol.TryDecodeServerFrame(combined.AsSpan(0, m1.Length - 1), out _, out _));

        // Coalesced frames decode sequentially.
        Assert.True(WireProtocol.TryDecodeServerFrame(combined, out ServerFrame first, out int c1));
        Assert.Equal(m1.Length, c1);
        Assert.True(WireProtocol.TryDecodeKvmEvent(first.Payload, out KvmEvent e1));
        Assert.Equal((short)10, e1.DeltaX);
        Assert.Equal((short)-5, e1.DeltaY);

        Assert.True(WireProtocol.TryDecodeServerFrame(combined.AsSpan(c1), out ServerFrame second, out int c2));
        Assert.Equal(m2.Length, c2);
        Assert.True(WireProtocol.TryDecodeKvmEvent(second.Payload, out KvmEvent e2));
        Assert.Equal(KvmMouseButtons.Left, e2.Button);
        Assert.True(e2.Pressed);

        // Reject zero-length and oversized (> 256 KiB) -101 frames.
        byte[] zeroLen = new byte[8];
        BinaryPrimitives.WriteInt32LittleEndian(zeroLen.AsSpan(0, 4), StatusCodes.KvmEventFrame);
        BinaryPrimitives.WriteUInt32LittleEndian(zeroLen.AsSpan(4, 4), 0u);
        Assert.Throws<InvalidDataException>(() => WireProtocol.TryDecodeServerFrame(zeroLen, out _, out _));

        byte[] tooLarge = new byte[8];
        BinaryPrimitives.WriteInt32LittleEndian(tooLarge.AsSpan(0, 4), StatusCodes.KvmEventFrame);
        BinaryPrimitives.WriteUInt32LittleEndian(tooLarge.AsSpan(4, 4), WireProtocol.MaxKvmPayloadBytes + 1u);
        Assert.Throws<InvalidDataException>(() => WireProtocol.TryDecodeServerFrame(tooLarge, out _, out _));

        string oversizedText = new string('A', WireProtocol.MaxKvmPayloadBytes);
        Assert.Throws<ArgumentOutOfRangeException>(() => WireProtocol.EncodeKvmClipboardTextFrame(1u, oversizedText));
    }

    [Fact]
    public void ClientKvmCommands_R_C_N_EncodeAndReadExactSpecBytes()
    {
        // 'R' ReturnToWindows (5 bytes total)
        byte[] retCmd = WireProtocol.EncodeReturnToWindowsCommand(KvmExitEdges.FromMacSharedRight, 0x4321);
        Assert.Equal(new byte[] { (byte)'R', 0x01, 0x21, 0x43, 0x00 }, retCmd);
        using (var msR = new MemoryStream(retCmd, 1, retCmd.Length - 1))
        {
            Assert.True(WireProtocol.TryReadReturnToWindowsPayload(msR, out byte exitEdge, out ushort normY));
            Assert.Equal(KvmExitEdges.FromMacSharedRight, exitEdge);
            Assert.Equal((ushort)0x4321, normY);
        }

        // 'C' MacClipboardText (9 + N bytes total)
        string macText = "Hello from macOS 原生剪贴板";
        byte[] macUtf8 = Encoding.UTF8.GetBytes(macText);
        byte[] clipCmd = WireProtocol.EncodeMacClipboardCommand(77u, macText);
        Assert.Equal(9 + macUtf8.Length, clipCmd.Length);
        Assert.Equal((byte)'C', clipCmd[0]);
        Assert.Equal((uint)(4 + macUtf8.Length), BinaryPrimitives.ReadUInt32LittleEndian(clipCmd.AsSpan(1, 4)));
        Assert.Equal(77u, BinaryPrimitives.ReadUInt32LittleEndian(clipCmd.AsSpan(5, 4)));
        using (var msC = new MemoryStream(clipCmd, 1, clipCmd.Length - 1))
        {
            Assert.True(WireProtocol.TryReadMacClipboardPayload(msC, out uint seq, out string parsedText));
            Assert.Equal(77u, seq);
            Assert.Equal(macText, parsedText);
        }

        // Empty clipboard text (payloadLen = 4) is valid per spec (4..262144).
        byte[] emptyClipCmd = WireProtocol.EncodeMacClipboardCommand(5u, string.Empty);
        Assert.Equal(9, emptyClipCmd.Length);
        using (var msEmpty = new MemoryStream(emptyClipCmd, 1, emptyClipCmd.Length - 1))
        {
            Assert.True(WireProtocol.TryReadMacClipboardPayload(msEmpty, out uint seq, out string parsedText));
            Assert.Equal(5u, seq);
            Assert.Equal(string.Empty, parsedText);
        }

        // Invalid 'C' payloadLen (< 4 or > 262144) must be rejected cleanly.
        byte[] badLen = new byte[4];
        BinaryPrimitives.WriteUInt32LittleEndian(badLen, 3u);
        using (var msBad = new MemoryStream(badLen))
        {
            Assert.False(WireProtocol.TryReadMacClipboardPayload(msBad, out _, out _));
        }

        // 'N' SetNativeKvmEnabled (2 bytes total)
        byte[] enableCmd = WireProtocol.EncodeSetNativeKvmEnabledCommand(true);
        byte[] disableCmd = WireProtocol.EncodeSetNativeKvmEnabledCommand(false);
        Assert.Equal(new byte[] { (byte)'N', 0x01 }, enableCmd);
        Assert.Equal(new byte[] { (byte)'N', 0x00 }, disableCmd);
        using (var msN1 = new MemoryStream(enableCmd, 1, 1))
        {
            Assert.True(WireProtocol.TryReadSetNativeKvmEnabledPayload(msN1, out bool en1));
            Assert.True(en1);
        }
        using (var msN0 = new MemoryStream(disableCmd, 1, 1))
        {
            Assert.True(WireProtocol.TryReadSetNativeKvmEnabledPayload(msN0, out bool en0));
            Assert.False(en0);
        }
    }

    [Fact]
    public void ProfilePushCommand_RoundTripsThroughStreamReader()
    {
        var profile = DeskProfile.CreateDefault();
        profile.Kvm.MouseSensitivity = 1.35;
        profile.Displays.SharedMonitor.DdcMacInputCode = DdcInputCodes.Hdmi1;

        byte[] packet = WireProtocol.EncodeProfilePushCommand(profile);
        Assert.Equal(ClientCommands.PushProfileJson, packet[0]);

        using var ms = new MemoryStream(packet, 1, packet.Length - 1);
        Assert.True(WireProtocol.TryReadProfilePushPayload(ms, out string json));
        var parsed = DeskProfile.FromJson(json);
        Assert.Equal(1.35, parsed.Kvm.MouseSensitivity);
        Assert.Equal(DdcInputCodes.Hdmi1, parsed.Displays.SharedMonitor.DdcMacInputCode);
    }
}

public sealed class KvmGeometryTests
{
    private static readonly ScreenRect Primary4K = new(0, 0, 3840, 2160);

    [Fact]
    public void ComputeNormY_MapsEndpointsMidpointAndClamps()
    {
        Assert.Equal((ushort)0, KvmGeometry.ComputeNormY(0, 0, 1440));
        Assert.Equal((ushort)65535, KvmGeometry.ComputeNormY(1439, 0, 1440));
        Assert.Equal((ushort)32768, KvmGeometry.ComputeNormY(600, 100, 1001));
        Assert.Equal((ushort)0, KvmGeometry.ComputeNormY(-50, 0, 1440));
        Assert.Equal((ushort)65535, KvmGeometry.ComputeNormY(5000, 0, 1440));
        Assert.Equal((ushort)0, KvmGeometry.ComputeNormY(10, 0, 1));
    }

    [Fact]
    public void EvaluateEdgeCrossing_Daily3Screen_CrossesBothRightAndLeftEdges()
    {
        // Default layout (sharedOnRight = false): right -> Mac Built-In (0), left -> Mac Shared (1).
        var rightHit = KvmGeometry.EvaluateEdgeCrossing(3839, 1080, Primary4K, dualMode: false, sharedOnRight: false, cornerSize: 48);
        Assert.True(rightHit.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsRight, rightHit.EntryEdge);
        Assert.InRange(rightHit.NormY, (ushort)32700, (ushort)32850);

        var leftHit = KvmGeometry.EvaluateEdgeCrossing(0, 540, Primary4K, dualMode: false, sharedOnRight: false, cornerSize: 48);
        Assert.True(leftHit.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsLeft, leftHit.EntryEdge);
        Assert.InRange(leftHit.NormY, (ushort)16300, (ushort)16450);

        // Mirrored layout (sharedOnRight = true): left -> Mac Built-In (0), right -> Mac Shared (1).
        var mirroredLeft = KvmGeometry.EvaluateEdgeCrossing(0, 1080, Primary4K, dualMode: false, sharedOnRight: true, cornerSize: 48);
        Assert.True(mirroredLeft.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsRight, mirroredLeft.EntryEdge);

        var mirroredRight = KvmGeometry.EvaluateEdgeCrossing(3839, 1080, Primary4K, dualMode: false, sharedOnRight: true, cornerSize: 48);
        Assert.True(mirroredRight.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsLeft, mirroredRight.EntryEdge);
    }

    [Fact]
    public void EvaluateEdgeCrossing_DualScreen_AllowsMacEdgeAndPreservesSharedMonitorEdge()
    {
        // Default Dual-Screen: Shared on Left (Windows), MacBook on Right.
        var rightHit = KvmGeometry.EvaluateEdgeCrossing(3839, 1080, Primary4K, dualMode: true, sharedOnRight: false, cornerSize: 48);
        Assert.True(rightHit.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsRight, rightHit.EntryEdge);

        // Left edge must NOT trigger KVM in Dual-Screen mode (native Windows multi-monitor).
        var leftIgnored = KvmGeometry.EvaluateEdgeCrossing(0, 1080, Primary4K, dualMode: true, sharedOnRight: false, cornerSize: 48);
        Assert.False(leftIgnored.Crossed);

        // Mirrored Dual-Screen: MacBook on Left, Shared on Right (Windows).
        var mirroredLeft = KvmGeometry.EvaluateEdgeCrossing(0, 1080, Primary4K, dualMode: true, sharedOnRight: true, cornerSize: 48);
        Assert.True(mirroredLeft.Crossed);
        Assert.Equal(KvmEntryEdges.FromWindowsRight, mirroredLeft.EntryEdge);

        var mirroredRightIgnored = KvmGeometry.EvaluateEdgeCrossing(3839, 1080, Primary4K, dualMode: true, sharedOnRight: true, cornerSize: 48);
        Assert.False(mirroredRightIgnored.Crossed);
    }

    [Fact]
    public void EvaluateEdgeCrossing_CornerGuard_ProtectsTopAndBottomZones()
    {
        var rect = new ScreenRect(0, 0, 2560, 1440);

        // Top corner dead-zone [0..47] rejected; y=48 allowed.
        Assert.False(KvmGeometry.EvaluateEdgeCrossing(2559, 0, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);
        Assert.False(KvmGeometry.EvaluateEdgeCrossing(2559, 47, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);
        Assert.True(KvmGeometry.EvaluateEdgeCrossing(2559, 48, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);

        // Bottom corner dead-zone [1392..1439] rejected; y=1391 allowed.
        Assert.False(KvmGeometry.EvaluateEdgeCrossing(2559, 1439, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);
        Assert.False(KvmGeometry.EvaluateEdgeCrossing(2559, 1392, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);
        Assert.True(KvmGeometry.EvaluateEdgeCrossing(2559, 1391, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);

        // Zero corner guard allows extreme corners.
        Assert.True(KvmGeometry.EvaluateEdgeCrossing(2559, 0, rect, dualMode: false, sharedOnRight: false, cornerSize: 0).Crossed);
        Assert.True(KvmGeometry.EvaluateEdgeCrossing(2559, 1439, rect, dualMode: false, sharedOnRight: false, cornerSize: 0).Crossed);

        // Interior positions never cross.
        Assert.False(KvmGeometry.EvaluateEdgeCrossing(1280, 720, rect, dualMode: false, sharedOnRight: false, cornerSize: 48).Crossed);
    }

    [Fact]
    public void ComputeReturnPosition_PlacesCursorInsideTargetEdgeWithProportionalY()
    {
        var rect = new ScreenRect(0, 0, 2560, 1440);

        // Default layout: exitEdge=0 (from Mac Built-In left) -> Windows right edge (Right - 3 = 2557)
        var (x0, y0) = KvmGeometry.ComputeReturnPosition(KvmExitEdges.FromMacBuiltInLeft, 32768, rect, sharedOnRight: false);
        Assert.Equal(2557, x0);
        Assert.InRange(y0, 719, 721);

        // Default layout: exitEdge=1 (from Mac Shared right) -> Windows left edge (Left + 3 = 3)
        var (x1, y1) = KvmGeometry.ComputeReturnPosition(KvmExitEdges.FromMacSharedRight, 0, rect, sharedOnRight: false);
        Assert.Equal(3, x1);
        Assert.Equal(0, y1);

        // Bottom edge maps to Bottom - 1 = 1439.
        var (xBot, yBot) = KvmGeometry.ComputeReturnPosition(KvmExitEdges.FromMacBuiltInLeft, 65535, rect, sharedOnRight: false);
        Assert.Equal(2557, xBot);
        Assert.Equal(1439, yBot);

        // Mirrored layout (sharedOnRight = true): edges swap symmetrically.
        var (mx0, _) = KvmGeometry.ComputeReturnPosition(KvmExitEdges.FromMacBuiltInLeft, 32768, rect, sharedOnRight: true);
        Assert.Equal(3, mx0);

        var (mx1, _) = KvmGeometry.ComputeReturnPosition(KvmExitEdges.FromMacSharedRight, 32768, rect, sharedOnRight: true);
        Assert.Equal(2557, mx1);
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
