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
}

public enum ServerFrameKind
{
    Status,
    PcmAudio,
    JsonControl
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
    public string Version { get; set; } = "1.0.0";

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

        frame = new ServerFrame(ServerFrameKind.Status, header);
        bytesConsumed = 4;
        return true;
    }
}
