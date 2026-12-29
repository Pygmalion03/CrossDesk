using System.Buffers.Binary;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace CrossDesk.Core;

public static class StatusCodes
{
    public const int AudioStarted = 0;
    public const int AudioOnHeadphones = -1;
    public const int AudioInterrupted = -2;
    public const int SessionReady = -3;
    public const int Disconnected = -4;
    public const int Heartbeat = -5;
    public const int AudioDirectOnSharedMonitor = -6;
    public const int AudioFormatMismatch = -7;

    public const int LayoutDaily3Screen = -10;
    public const int LayoutWindowsDualScreen = -11;
    public const int LayoutMismatch = -12;

    public const int ErrorDisplayApplyFailed = -13;
    public const int ErrorDdcSwitchFailed = -14;
    public const int ErrorAudioRouteFailed = -15;
    public const int ErrorDeskflowConfigFailed = -16;

    public const int ModeSwitchDailyCompleted = -20;
    public const int ModeSwitchDualCompleted = -21;
    public const int AudioRouteUpdated = -22;
    public const int HotkeyToggleMode = -23;
    public const int CursorBeaconMacPulse = -24;
    public const int CursorBeaconMacCenter = -25;
    public const int CursorLocked = -26;
    public const int CursorUnlocked = -27;

    public const int JsonControlFrame = -100;
    public const int KvmEventFrame = -101;
    public const int VolumePausedHeadphones = -1999;
}

public static class ClientCommands
{
    public const byte Ping = (byte)'P';
    public const byte RequestCapabilities = (byte)'I';
    public const byte SwitchDualDirectAudio = (byte)'D';
    public const byte SwitchDualForwardAudio = (byte)'W';
    public const byte SwitchDaily3Screen = (byte)'M';
    public const byte RouteAudioDirect = (byte)'L';
    public const byte RouteAudioCapture = (byte)'G';
    public const byte StartAudio = (byte)'A';
    public const byte StopAudio = (byte)'a';
    public const byte PlayStereoTest = (byte)'T';
    public const byte ApplyVolume = (byte)'V';
    public const byte FindCursor = (byte)'F';
    public const byte ToggleMacSwapCmd = (byte)'K';
    public const byte PushProfileJson = (byte)'J';

    // CrossDesk v2.0 built-in native KVM & clipboard commands (Mac -> Windows)
    public const byte ReturnToWindows = (byte)'R';
    public const byte MacClipboardText = (byte)'C';
    public const byte SetNativeKvmEnabled = (byte)'N';
}

public static class KvmEventTypes
{
    public const byte EnterMac = 0x01;
    public const byte LeaveMac = 0x02;
    public const byte MouseMoveRelative = 0x03;
    public const byte MouseButton = 0x04;
    public const byte MouseWheel = 0x05;
    public const byte KeyEvent = 0x06;
    public const byte ReleaseAll = 0x07;
    public const byte ClipboardText = 0x08;
}

public static class KvmEntryEdges
{
    public const byte FromWindowsRight = 0;
    public const byte FromWindowsLeft = 1;
    public const byte WarpCenter = 2;
}

public static class KvmExitEdges
{
    public const byte FromMacBuiltInLeft = 0;
    public const byte FromMacSharedRight = 1;
}

public static class KvmMouseButtons
{
    public const byte Left = 0;
    public const byte Right = 1;
    public const byte Middle = 2;
    public const byte Back = 3;
    public const byte Forward = 4;
}

[Flags]
public enum KvmModifiers : ushort
{
    None = 0,
    Shift = 1 << 0,
    Control = 1 << 1,
    Alt = 1 << 2,
    Super = 1 << 3,
    CapsLock = 1 << 4
}

public readonly struct KvmEvent
{
    public byte EventType { get; init; }
    public byte EntryEdge { get; init; }
    public ushort NormY { get; init; }
    public ushort Modifiers { get; init; }
    public short DeltaX { get; init; }
    public short DeltaY { get; init; }
    public byte Button { get; init; }
    public bool Pressed { get; init; }
    public ushort ScanCode { get; init; }
    public bool Extended { get; init; }
    public bool IsRepeat { get; init; }
    public uint ClipboardSeq { get; init; }
    public string ClipboardText { get; init; }
}

public enum ServerFrameKind
{
    Status,
    PcmAudio,
    JsonControl,
    KvmEvent
}

public readonly struct ServerFrame
{
    public ServerFrameKind Kind { get; }
    public int Code { get; }
    public byte[] Payload { get; }

    public ServerFrame(ServerFrameKind kind, int code, byte[]? payload = null)
    {
        Kind = kind;
        Code = code;
        Payload = payload ?? Array.Empty<byte>();
    }

    public string PayloadAsUtf8() => Encoding.UTF8.GetString(Payload);
}

public sealed class WindowsCapabilities
{
    [JsonPropertyName("type")]
    public string Type { get; set; } = "capabilities";

    [JsonPropertyName("version")]
    public string Version { get; set; } = "2.0.0";

    [JsonPropertyName("kvmMode")]
    public string KvmMode { get; set; } = "native";

    [JsonPropertyName("displays")]
    public List<WindowsDisplayInfo> Displays { get; set; } = new();

    [JsonPropertyName("audioEndpoints")]
    public List<WindowsAudioEndpoint> AudioEndpoints { get; set; } = new();

    [JsonPropertyName("deskflowDetected")]
    public bool DeskflowDetected { get; set; }

    [JsonPropertyName("deskflowScreens")]
    public List<string> DeskflowScreens { get; set; } = new();
}

public sealed class WindowsDisplayInfo
{
    [JsonPropertyName("deviceName")]
    public string DeviceName { get; set; } = string.Empty;

    [JsonPropertyName("hardwareId")]
    public string HardwareId { get; set; } = string.Empty;

    [JsonPropertyName("friendlyName")]
    public string FriendlyName { get; set; } = string.Empty;

    [JsonPropertyName("isPrimary")]
    public bool IsPrimary { get; set; }

    [JsonPropertyName("x")]
    public int X { get; set; }

    [JsonPropertyName("y")]
    public int Y { get; set; }

    [JsonPropertyName("width")]
    public int Width { get; set; }

    [JsonPropertyName("height")]
    public int Height { get; set; }

    [JsonPropertyName("ddcSupported")]
    public bool DdcSupported { get; set; }
}

public sealed class WindowsAudioEndpoint
{
    [JsonPropertyName("id")]
    public string Id { get; set; } = string.Empty;

    [JsonPropertyName("name")]
    public string Name { get; set; } = string.Empty;

    [JsonPropertyName("isDefault")]
    public bool IsDefault { get; set; }
}

public static class WireProtocol
{
    public const string DiscoveryRequestPrefix = "CrossDesk/2?";
    public const string DiscoveryReplyPrefix = "CrossDesk/2!";
    public const int DiscoveryPrefixLength = 12;
    public const int DiscoveryUuidLength = 36;
    public const int DiscoveryPacketLength = DiscoveryPrefixLength + DiscoveryUuidLength; // 48 bytes

    public const int MaxPcmPayloadBytes = 16384;
    public const int MaxJsonPayloadBytes = 65536;
    public const int MaxKvmPayloadBytes = 262144; // 256 KiB

    public static readonly JsonSerializerOptions WireJsonOptions = new()
    {
        WriteIndented = false,
        PropertyNameCaseInsensitive = true
    };

    public static byte[] BuildDiscoveryRequest(Guid nonce)
    {
        return Encoding.ASCII.GetBytes(DiscoveryRequestPrefix + nonce.ToString("D"));
    }

    public static byte[] BuildDiscoveryReply(Guid nonce)
    {
        return Encoding.ASCII.GetBytes(DiscoveryReplyPrefix + nonce.ToString("D"));
    }

    public static bool TryParseDiscoveryRequest(ReadOnlySpan<byte> packet, out Guid nonce)
    {
        return TryParseDiscoveryPacket(packet, DiscoveryRequestPrefix, out nonce);
    }

    public static bool TryParseDiscoveryReply(ReadOnlySpan<byte> packet, out Guid nonce)
    {
        return TryParseDiscoveryPacket(packet, DiscoveryReplyPrefix, out nonce);
    }

    public static bool TryCreateDiscoveryReply(ReadOnlySpan<byte> requestPacket, out byte[] replyPacket)
    {
        if (!TryParseDiscoveryRequest(requestPacket, out _))
        {
            replyPacket = Array.Empty<byte>();
            return false;
        }
        // Preserve the requester's exact UUID casing so uppercase (Apple UUID.uuidString)
        // and lowercase clients both match verbatim.
        replyPacket = requestPacket.ToArray();
        replyPacket[DiscoveryPrefixLength - 1] = (byte)'!';
        return true;
    }

    private static bool TryParseDiscoveryPacket(ReadOnlySpan<byte> packet, string expectedPrefix, out Guid nonce)
    {
        nonce = Guid.Empty;
        if (packet.Length != DiscoveryPacketLength)
        {
            return false;
        }

        for (int i = 0; i < DiscoveryPrefixLength; i++)
        {
            if (packet[i] != (byte)expectedPrefix[i])
            {
                return false;
            }
        }

        for (int i = DiscoveryPrefixLength; i < DiscoveryPacketLength; i++)
        {
            if (packet[i] > 0x7F)
            {
                return false;
            }
        }

        string uuidText = Encoding.ASCII.GetString(packet.Slice(DiscoveryPrefixLength, DiscoveryUuidLength));
        return Guid.TryParseExact(uuidText, "D", out nonce);
    }

    public static int EncodeVolumeCode(int percent, bool muted, bool active)
    {
        if (!active)
        {
            return StatusCodes.VolumePausedHeadphones;
        }
        int clamped = Math.Clamp(percent, 0, 100);
        return muted ? (-2000 - clamped) : (-1000 - clamped);
    }

    public static bool TryDecodeVolumeCode(int code, out int percent, out bool muted, out bool active)
    {
        if (code == StatusCodes.VolumePausedHeadphones)
        {
            percent = 0;
            muted = false;
            active = false;
            return true;
        }
        if (code is <= -1000 and >= -1100)
        {
            percent = -1000 - code;
            muted = false;
            active = true;
            return true;
        }
        if (code is <= -2000 and >= -2100)
        {
            percent = -2000 - code;
            muted = true;
            active = true;
            return true;
        }

        percent = 0;
        muted = false;
        active = false;
        return false;
    }

    public static byte[] EncodeStatusFrame(int statusCode)
    {
        if (statusCode > 0)
        {
            throw new ArgumentOutOfRangeException(nameof(statusCode), "Status code must be <= 0.");
        }
        if (statusCode == StatusCodes.JsonControlFrame)
        {
            throw new ArgumentOutOfRangeException(nameof(statusCode), "Use EncodeJsonControlFrame for code -100.");
        }
        if (statusCode == StatusCodes.KvmEventFrame)
        {
            throw new ArgumentOutOfRangeException(nameof(statusCode), "Use EncodeKvmEventFrame for code -101.");
        }

        byte[] frame = new byte[4];
        BinaryPrimitives.WriteInt32LittleEndian(frame, statusCode);
        return frame;
    }

    public static byte[] EncodePcmFrame(ReadOnlySpan<byte> pcmBytes)
    {
        if (pcmBytes.Length <= 0 || pcmBytes.Length > MaxPcmPayloadBytes || (pcmBytes.Length % 4) != 0)
        {
            throw new ArgumentOutOfRangeException(
                nameof(pcmBytes),
                $"PCM payload length must be in (0, {MaxPcmPayloadBytes}] and divisible by 4.");
        }

        byte[] frame = new byte[4 + pcmBytes.Length];
        BinaryPrimitives.WriteInt32LittleEndian(frame, pcmBytes.Length);
        pcmBytes.CopyTo(frame.AsSpan(4));
        return frame;
    }

    public static byte[] EncodeJsonControlFrame(ReadOnlySpan<byte> utf8Json)
    {
        if (utf8Json.Length > MaxJsonPayloadBytes)
        {
            throw new ArgumentOutOfRangeException(
                nameof(utf8Json),
                $"JSON control payload exceeds maximum of {MaxJsonPayloadBytes} bytes.");
        }

        byte[] frame = new byte[8 + utf8Json.Length];
        BinaryPrimitives.WriteInt32LittleEndian(frame.AsSpan(0, 4), StatusCodes.JsonControlFrame);
        BinaryPrimitives.WriteUInt32LittleEndian(frame.AsSpan(4, 4), (uint)utf8Json.Length);
        utf8Json.CopyTo(frame.AsSpan(8));
        return frame;
    }

    public static byte[] EncodeJsonControlFrame(byte[] utf8Json)
    {
        ArgumentNullException.ThrowIfNull(utf8Json);
        return EncodeJsonControlFrame(utf8Json.AsSpan());
    }

    public static byte[] EncodeJsonControlFrame<T>(T payload)
    {
        byte[] jsonBytes = JsonSerializer.SerializeToUtf8Bytes(payload, WireJsonOptions);
        return EncodeJsonControlFrame(jsonBytes.AsSpan());
    }

    // ---- CrossDesk v2.0 Native KVM Frame (-101) Encoders & Decoders ----

    public static byte[] EncodeKvmEventFrame(ReadOnlySpan<byte> kvmPayload)
    {
        if (kvmPayload.Length <= 0 || kvmPayload.Length > MaxKvmPayloadBytes)
        {
            throw new ArgumentOutOfRangeException(
                nameof(kvmPayload),
                $"KVM event payload length must be in [1, {MaxKvmPayloadBytes}].");
        }

        byte[] frame = new byte[8 + kvmPayload.Length];
        BinaryPrimitives.WriteInt32LittleEndian(frame.AsSpan(0, 4), StatusCodes.KvmEventFrame);
        BinaryPrimitives.WriteUInt32LittleEndian(frame.AsSpan(4, 4), (uint)kvmPayload.Length);
        kvmPayload.CopyTo(frame.AsSpan(8));
        return frame;
    }

    public static byte[] EncodeKvmEnterMacPayload(byte entryEdge, ushort normY, ushort modifiers)
    {
        byte[] payload = new byte[7];
        payload[0] = KvmEventTypes.EnterMac;
        payload[1] = entryEdge;
        BinaryPrimitives.WriteUInt16LittleEndian(payload.AsSpan(2, 2), normY);
        BinaryPrimitives.WriteUInt16LittleEndian(payload.AsSpan(4, 2), modifiers);
        payload[6] = 0;
        return payload;
    }

    public static byte[] EncodeKvmEnterMacFrame(byte entryEdge, ushort normY, ushort modifiers) =>
        EncodeKvmEventFrame(EncodeKvmEnterMacPayload(entryEdge, normY, modifiers));

    public static byte[] EncodeKvmLeaveMacPayload() => new[] { KvmEventTypes.LeaveMac };

    public static byte[] EncodeKvmLeaveMacFrame() => EncodeKvmEventFrame(EncodeKvmLeaveMacPayload());

    public static byte[] EncodeKvmMouseMoveRelativePayload(short dx, short dy)
    {
        byte[] payload = new byte[5];
        payload[0] = KvmEventTypes.MouseMoveRelative;
        BinaryPrimitives.WriteInt16LittleEndian(payload.AsSpan(1, 2), dx);
        BinaryPrimitives.WriteInt16LittleEndian(payload.AsSpan(3, 2), dy);
        return payload;
    }

    public static byte[] EncodeKvmMouseMoveRelativeFrame(short dx, short dy) =>
        EncodeKvmEventFrame(EncodeKvmMouseMoveRelativePayload(dx, dy));

    public static byte[] EncodeKvmMouseButtonPayload(byte button, bool pressed) =>
        new[] { KvmEventTypes.MouseButton, button, (byte)(pressed ? 1 : 0) };

    public static byte[] EncodeKvmMouseButtonFrame(byte button, bool pressed) =>
        EncodeKvmEventFrame(EncodeKvmMouseButtonPayload(button, pressed));

    public static byte[] EncodeKvmMouseWheelPayload(short deltaX, short deltaY)
    {
        byte[] payload = new byte[5];
        payload[0] = KvmEventTypes.MouseWheel;
        BinaryPrimitives.WriteInt16LittleEndian(payload.AsSpan(1, 2), deltaX);
        BinaryPrimitives.WriteInt16LittleEndian(payload.AsSpan(3, 2), deltaY);
        return payload;
    }

    public static byte[] EncodeKvmMouseWheelFrame(short deltaX, short deltaY) =>
        EncodeKvmEventFrame(EncodeKvmMouseWheelPayload(deltaX, deltaY));

    public static byte[] EncodeKvmKeyEventPayload(ushort scanCode, bool extended, bool pressed, bool isRepeat)
    {
        byte[] payload = new byte[6];
        payload[0] = KvmEventTypes.KeyEvent;
        BinaryPrimitives.WriteUInt16LittleEndian(payload.AsSpan(1, 2), scanCode);
        payload[3] = (byte)(extended ? 1 : 0);
        payload[4] = (byte)(pressed ? 1 : 0);
        payload[5] = (byte)(isRepeat ? 1 : 0);
        return payload;
    }

    public static byte[] EncodeKvmKeyEventFrame(ushort scanCode, bool extended, bool pressed, bool isRepeat) =>
        EncodeKvmEventFrame(EncodeKvmKeyEventPayload(scanCode, extended, pressed, isRepeat));

    public static byte[] EncodeKvmReleaseAllPayload() => new[] { KvmEventTypes.ReleaseAll };

    public static byte[] EncodeKvmReleaseAllFrame() => EncodeKvmEventFrame(EncodeKvmReleaseAllPayload());

    public static byte[] EncodeKvmClipboardTextPayload(uint seq, string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        byte[] utf8 = Encoding.UTF8.GetBytes(text);
        if (5 + utf8.Length > MaxKvmPayloadBytes)
        {
            throw new ArgumentOutOfRangeException(
                nameof(text),
                $"Clipboard UTF-8 payload exceeds maximum of {MaxKvmPayloadBytes - 5} bytes.");
        }

        byte[] payload = new byte[5 + utf8.Length];
        payload[0] = KvmEventTypes.ClipboardText;
        BinaryPrimitives.WriteUInt32LittleEndian(payload.AsSpan(1, 4), seq);
        Buffer.BlockCopy(utf8, 0, payload, 5, utf8.Length);
        return payload;
    }

    public static byte[] EncodeKvmClipboardTextFrame(uint seq, string text) =>
        EncodeKvmEventFrame(EncodeKvmClipboardTextPayload(seq, text));

    public static bool TryDecodeKvmEvent(ReadOnlySpan<byte> payload, out KvmEvent evt)
    {
        evt = default;
        if (payload.Length == 0 || payload.Length > MaxKvmPayloadBytes)
        {
            return false;
        }

        switch (payload[0])
        {
            case KvmEventTypes.EnterMac:
                if (payload.Length != 7) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.EnterMac,
                    EntryEdge = payload[1],
                    NormY = BinaryPrimitives.ReadUInt16LittleEndian(payload.Slice(2, 2)),
                    Modifiers = BinaryPrimitives.ReadUInt16LittleEndian(payload.Slice(4, 2)),
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.LeaveMac:
                if (payload.Length != 1) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.LeaveMac,
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.MouseMoveRelative:
                if (payload.Length != 5) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.MouseMoveRelative,
                    DeltaX = BinaryPrimitives.ReadInt16LittleEndian(payload.Slice(1, 2)),
                    DeltaY = BinaryPrimitives.ReadInt16LittleEndian(payload.Slice(3, 2)),
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.MouseButton:
                if (payload.Length != 3) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.MouseButton,
                    Button = payload[1],
                    Pressed = payload[2] != 0,
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.MouseWheel:
                if (payload.Length != 5) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.MouseWheel,
                    DeltaX = BinaryPrimitives.ReadInt16LittleEndian(payload.Slice(1, 2)),
                    DeltaY = BinaryPrimitives.ReadInt16LittleEndian(payload.Slice(3, 2)),
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.KeyEvent:
                if (payload.Length != 6) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.KeyEvent,
                    ScanCode = BinaryPrimitives.ReadUInt16LittleEndian(payload.Slice(1, 2)),
                    Extended = payload[3] != 0,
                    Pressed = payload[4] != 0,
                    IsRepeat = payload[5] != 0,
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.ReleaseAll:
                if (payload.Length != 1) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.ReleaseAll,
                    ClipboardText = string.Empty
                };
                return true;

            case KvmEventTypes.ClipboardText:
                if (payload.Length < 5) return false;
                evt = new KvmEvent
                {
                    EventType = KvmEventTypes.ClipboardText,
                    ClipboardSeq = BinaryPrimitives.ReadUInt32LittleEndian(payload.Slice(1, 4)),
                    ClipboardText = Encoding.UTF8.GetString(payload.Slice(5))
                };
                return true;

            default:
                return false;
        }
    }

    // ---- Client Command Encoders & Stream Readers (Mac -> Windows) ----

    public static byte[] EncodeProfilePushCommand(DeskProfile profile)
    {
        byte[] jsonBytes = JsonSerializer.SerializeToUtf8Bytes(profile, WireJsonOptions);
        if (jsonBytes.Length > MaxJsonPayloadBytes)
        {
            throw new InvalidOperationException($"Serialized profile exceeds {MaxJsonPayloadBytes} bytes.");
        }

        byte[] packet = new byte[5 + jsonBytes.Length];
        packet[0] = ClientCommands.PushProfileJson;
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(1, 4), (uint)jsonBytes.Length);
        Buffer.BlockCopy(jsonBytes, 0, packet, 5, jsonBytes.Length);
        return packet;
    }

    public static byte[] EncodeReturnToWindowsCommand(byte exitEdge, ushort normY)
    {
        byte[] packet = new byte[5];
        packet[0] = ClientCommands.ReturnToWindows;
        packet[1] = exitEdge;
        BinaryPrimitives.WriteUInt16LittleEndian(packet.AsSpan(2, 2), normY);
        packet[4] = 0;
        return packet;
    }

    public static byte[] EncodeMacClipboardCommand(uint seq, string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        byte[] utf8 = Encoding.UTF8.GetBytes(text);
        int payloadLen = 4 + utf8.Length;
        if (payloadLen > MaxKvmPayloadBytes)
        {
            throw new ArgumentOutOfRangeException(
                nameof(text),
                $"Clipboard payload exceeds maximum of {MaxKvmPayloadBytes} bytes.");
        }

        byte[] packet = new byte[5 + payloadLen];
        packet[0] = ClientCommands.MacClipboardText;
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(1, 4), (uint)payloadLen);
        BinaryPrimitives.WriteUInt32LittleEndian(packet.AsSpan(5, 4), seq);
        Buffer.BlockCopy(utf8, 0, packet, 9, utf8.Length);
        return packet;
    }

    public static byte[] EncodeSetNativeKvmEnabledCommand(bool enabled) =>
        new[] { ClientCommands.SetNativeKvmEnabled, (byte)(enabled ? 1 : 0) };

    public static bool TryReadExact(Stream stream, byte[] buffer, int offset, int count)
    {
        int readTotal = 0;
        while (readTotal < count)
        {
            int n = stream.Read(buffer, offset + readTotal, count - readTotal);
            if (n <= 0)
            {
                return false;
            }
            readTotal += n;
        }
        return true;
    }

    public static bool TryReadProfilePushPayload(Stream stream, out string json)
    {
        json = string.Empty;
        byte[] lenBuf = new byte[4];
        if (!TryReadExact(stream, lenBuf, 0, 4))
        {
            return false;
        }

        uint len = BinaryPrimitives.ReadUInt32LittleEndian(lenBuf);
        if (len == 0 || len > MaxJsonPayloadBytes)
        {
            return false;
        }

        byte[] payload = new byte[len];
        if (!TryReadExact(stream, payload, 0, (int)len))
        {
            return false;
        }

        json = Encoding.UTF8.GetString(payload);
        return true;
    }

    public static bool TryReadReturnToWindowsPayload(Stream stream, out byte exitEdge, out ushort normY)
    {
        exitEdge = 0;
        normY = 0;
        byte[] buf = new byte[4];
        if (!TryReadExact(stream, buf, 0, 4))
        {
            return false;
        }

        exitEdge = buf[0];
        normY = BinaryPrimitives.ReadUInt16LittleEndian(buf.AsSpan(1, 2));
        return true;
    }

    public static bool TryReadMacClipboardPayload(Stream stream, out uint seq, out string text)
    {
        seq = 0;
        text = string.Empty;
        byte[] lenBuf = new byte[4];
        if (!TryReadExact(stream, lenBuf, 0, 4))
        {
            return false;
        }

        uint payloadLen = BinaryPrimitives.ReadUInt32LittleEndian(lenBuf);
        if (payloadLen < 4 || payloadLen > MaxKvmPayloadBytes)
        {
            return false;
        }

        byte[] payload = new byte[payloadLen];
        if (!TryReadExact(stream, payload, 0, (int)payloadLen))
        {
            return false;
        }

        seq = BinaryPrimitives.ReadUInt32LittleEndian(payload.AsSpan(0, 4));
        text = payloadLen > 4
            ? Encoding.UTF8.GetString(payload, 4, (int)payloadLen - 4)
            : string.Empty;
        return true;
    }

    public static bool TryReadSetNativeKvmEnabledPayload(Stream stream, out bool enabled)
    {
        enabled = false;
        byte[] buf = new byte[1];
        if (!TryReadExact(stream, buf, 0, 1))
        {
            return false;
        }

        enabled = buf[0] != 0;
        return true;
    }

    public static bool TryDecodeServerFrame(ReadOnlySpan<byte> buffer, out ServerFrame frame, out int bytesConsumed)
    {
        frame = default;
        bytesConsumed = 0;

        if (buffer.Length < 4)
        {
            return false;
        }

        int header = BinaryPrimitives.ReadInt32LittleEndian(buffer.Slice(0, 4));
        if (header > 0)
        {
            if (header > MaxPcmPayloadBytes || (header % 4) != 0)
            {
                throw new InvalidDataException($"Invalid PCM frame length: {header}.");
            }
            int total = 4 + header;
            if (buffer.Length < total)
            {
                return false;
            }
            frame = new ServerFrame(ServerFrameKind.PcmAudio, header, buffer.Slice(4, header).ToArray());
            bytesConsumed = total;
            return true;
        }

        if (header == StatusCodes.JsonControlFrame)
        {
            if (buffer.Length < 8)
            {
                return false;
            }
            uint jsonLen = BinaryPrimitives.ReadUInt32LittleEndian(buffer.Slice(4, 4));
            if (jsonLen > MaxJsonPayloadBytes)
            {
                throw new InvalidDataException($"JSON control frame length {jsonLen} exceeds {MaxJsonPayloadBytes}.");
            }
            int total = 8 + (int)jsonLen;
            if (buffer.Length < total)
            {
                return false;
            }
            frame = new ServerFrame(ServerFrameKind.JsonControl, StatusCodes.JsonControlFrame, buffer.Slice(8, (int)jsonLen).ToArray());
            bytesConsumed = total;
            return true;
        }

        if (header == StatusCodes.KvmEventFrame)
        {
            if (buffer.Length < 8)
            {
                return false;
            }
            uint kvmLen = BinaryPrimitives.ReadUInt32LittleEndian(buffer.Slice(4, 4));
            if (kvmLen == 0 || kvmLen > MaxKvmPayloadBytes)
            {
                throw new InvalidDataException($"KVM event frame length {kvmLen} must be in [1, {MaxKvmPayloadBytes}].");
            }
            int total = 8 + (int)kvmLen;
            if (buffer.Length < total)
            {
                return false;
            }
            frame = new ServerFrame(ServerFrameKind.KvmEvent, StatusCodes.KvmEventFrame, buffer.Slice(8, (int)kvmLen).ToArray());
            bytesConsumed = total;
            return true;
        }

        frame = new ServerFrame(ServerFrameKind.Status, header);
        bytesConsumed = 4;
        return true;
    }
}
