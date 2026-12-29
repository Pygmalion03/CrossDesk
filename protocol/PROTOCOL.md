# CrossDesk/2 Wire Protocol and Profile Specification

This document defines the network discovery protocol, mutual-TLS session contract, binary audio and control framing, hardware capability discovery, and `profile.json` configuration schema shared by the CrossDesk macOS and Windows applications.

## 1. Transport Overview

CrossDesk operates exclusively on a local private IPv4 network (RFC 1918) with no cloud relay or external broker.

| Channel | Transport | Default Port | Security | Purpose |
| --- | --- | --- | --- | --- |
| LAN Discovery | UDP (broadcast / unicast) | `24802` (`discoveryPort`) | Untrusted hint, same RFC 1918 subnet only | Locate peer IPv4 address on the local LAN |
| Control and Audio | TCP | `24801` (`controlPort`) | Pinned Mutual-TLS 1.2+ (`CrossDeskServer.cer` / `CrossDeskClient.cer`) | Display switching, volume sync, 48 kHz stereo PCM audio, cursor radar, hardware capabilities, profile sync |
| KVM Input Bridge | TCP | `24800` (`deskflowPort`) | Deskflow TLS with peer fingerprint verification | Mouse and keyboard sharing managed by Deskflow |

## 2. Network and Privacy Boundaries

1. **Private LAN Only**: Peers MUST reject discovery packets and refuse control connections from non-RFC 1918 IPv4 addresses. Valid address ranges are:
   - `10.0.0.0/8`
   - `172.16.0.0/12`
   - `192.168.0.0/16`
2. **Same-Subnet Validation**: Discovery replies MUST only be accepted if the sender IPv4 address belongs to the same local interface subnet as the outbound probe.
3. **Zero Trust in Discovery**: UDP discovery only supplies a candidate host IP. No state change, command execution, or audio streaming may occur until the mutual-TLS 1.2 handshake succeeds with pinned leaf certificates on both ends.
4. **Render Loopback Only**: Windows audio capture uses WASAPI render loopback (`AUDCLNT_STREAMFLAGS_LOOPBACK`) on output endpoints only. CrossDesk never opens microphone or recording inputs.

## 3. UDP LAN Discovery (`CrossDesk/2`)

Discovery runs on `network.discoveryPort` (default `24802`).

### 3.1 Request Datagram (macOS -> LAN)

Exactly **48 ASCII bytes**:

```text
Offset  Length  Content
0       12      "CrossDesk/2?"  (ASCII bytes: 43 72 6f 73 73 44 65 73 6b 2f 32 3f)
12      36      Lowercase or uppercase RFC 4122 UUID v4 string (e.g. "550e8400-e29b-41d4-a716-446655440000")
```

### 3.2 Reply Datagram (Windows -> macOS)

Exactly **48 ASCII bytes**, echoing the request nonce verbatim:

```text
Offset  Length  Content
0       12      "CrossDesk/2!"  (ASCII bytes: 43 72 6f 73 73 44 65 73 6b 2f 32 21)
12      36      Exact 36-byte UUID nonce copied from the matching request
```

### 3.3 Validation Rules

- Packets whose length is not 48 bytes or whose prefix does not match are silently discarded.
- The client MUST verify that the reply nonce equals its active probe nonce and that the source address is a private RFC 1918 address on a local subnet.
- When `network.preferWiredLan` is `true`, both peers prioritize wired Ethernet interfaces over wireless interfaces when selecting local bind addresses and probe targets.

## 4. Pinned Mutual-TLS 1.2 Session

Control and audio run over a single persistent TCP connection to `network.controlPort` (default `24801`).

### 4.1 TLS and Socket Parameters

- **Minimum TLS version**: TLS 1.2 (`TLSv1.2`).
- **TCP options**: `TCP_NODELAY = true`, connection timeout `5s`, TCP keepalive enabled (`idle = 10s`, `interval = 4s`, `count = 3`).
- **Server identity (Windows)**: RSA-2048 X.509 certificate with private key stored in the Windows user store (`Cert:\CurrentUser\My`) and public DER leaf exported to `%LOCALAPPDATA%\CrossDesk\Pairing\CrossDeskServer.cer`.
- **Client identity (macOS)**: RSA-2048 X.509 certificate and private key stored at `~/Library/Application Support/CrossDesk/Pairing/CrossDeskClient.identity` (POSIX mode `0600`) with public DER leaf at `CrossDeskClient.cer`.

### 4.2 Client Identity File Format (`CrossDeskClient.identity`)

To satisfy Apple Security.framework's non-empty PKCS#12 passphrase requirement while keeping a single owner-only credential file:

```text
<UTF-8 passphrase (no newline)> 0x0A <raw PKCS#12 binary bytes>
```

- Readers split on the first newline byte (`0x0A`, `maxSplits = 1`).
- The left slice is decoded as UTF-8 and passed as `kSecImportExportPassphrase` with `kSecImportToMemoryOnly = true`.
- The right slice is the raw PKCS#12 archive containing the client private key and X.509 leaf certificate.
- File permissions MUST be `0600` (owner read/write only) inside a `0700` directory.

### 4.3 Mutual Certificate Pinning

- **macOS verifying Windows**: Extracts the presented leaf certificate DER bytes and requires byte-for-byte equality with `CrossDeskServer.cer`. Disables network trust fetches (`SecTrustSetNetworkFetchAllowed(trust, false)`), pins the leaf as the sole anchor (`SecTrustSetAnchorCertificatesOnly(trust, true)`), and evaluates with `SecPolicyCreateBasicX509()`.
- **Windows verifying macOS**: Requires a client certificate during TLS handshake and verifies byte-for-byte DER equality against `%LOCALAPPDATA%\CrossDesk\Pairing\CrossDeskClient.cer` as well as certificate validity dates (`NotBefore <= now <= NotAfter`).
- Upon completing authentication, Windows immediately transmits the `Int32(-3)` (Session authenticated and ready) frame followed by current layout and volume state.

## 5. Binary Framing: Windows -> macOS

Every message from Windows to macOS begins with a **4-byte signed 32-bit little-endian integer** `n` (`Int32LE`). TCP is a byte stream; receivers MUST incrementally buffer partial frames and handle multiple coalesced frames in a single read.

### 5.1 Frame Header Validation

Valid headers satisfy:

```text
-2100 <= n <= 16384
If n > 0: (n % 4) == 0
```

Any header violating these bounds MUST be treated as a protocol error and the TLS connection MUST be closed.

### 5.2 Audio PCM Frames (`n > 0` and `n == 0`)

- **`n == 0` (4 bytes total)**: Audio stream started or restarted. macOS resets its PCM jitter buffer to avoid stale sample playback.
- **`n > 0` (`4 + n` bytes total)**: Followed immediately by `n` bytes of uncompressed PCM audio:
  - Sample rate: **48,000 Hz**
  - Channels: **2** (interleaved Left, Right)
  - Format: **Signed 16-bit little-endian integer** (`Int16LE`, 4 bytes per stereo frame)
  - Maximum payload per frame: **16,384 bytes** (4,096 stereo frames, ~85.33 ms)

### 5.3 JSON Control Frames (`n == -100`)

Structured UTF-8 JSON payloads use the `-100` escape header:

```text
Offset  Size     Type      Description
0       4        Int32LE   -100 (0x9C 0xFF 0xFF 0xFF)
4       4        UInt32LE  len (byte length of JSON payload; 1 <= len <= 65536)
8       len      Bytes     UTF-8 encoded JSON object
```

If `len == 0` or `len > 65536`, the receiver MUST treat the frame as malformed and disconnect.

#### Capabilities Payload (`"type": "capabilities"`)

Sent by Windows in response to the `'I'` command from macOS so the native Setup Sheet can populate live monitor, DDC/CI, audio endpoint, and Deskflow selectors without manual ID entry:

```json
{
  "type": "capabilities",
  "version": "1.0.0",
  "displays": [
    {
      "deviceName": "\\\\.\\DISPLAY1",
      "hardwareId": "MONITOR\\WINMAIN4K\\...",
      "friendlyName": "ProDisplay 27\" 4K",
      "isPrimary": true,
      "x": 0,
      "y": 0,
      "width": 3840,
      "height": 2160,
      "ddcSupported": true
    }
  ],
  "audioEndpoints": [
    {
      "id": "{0.0.0.00000000}.{11111111-2222-3333-4444-555555555555}",
      "name": "ProDisplay 27\" 4K (HD Audio)",
      "isDefault": true
    }
  ],
  "deskflowDetected": true,
  "deskflowScreens": ["WinDesktop", "MacBook"]
}
```

### 5.4 Compact Status and Control Codes (4 bytes total)

All negative values other than `-100` occupy exactly 4 bytes (zero heap allocation on the hot audio thread):

| Code | Category | Meaning |
| --- | --- | --- |
| `-1` | Audio | Windows audio is on headphones or an unmanaged device; forwarding paused |
| `-2` | Audio | Audio capture interrupted; attempting automatic reconnect |
| `-3` | Session | Mutual-TLS session authenticated and ready |
| `-4` | Session | Disconnected (synthesized locally by macOS client on close/error) |
| `-5` | Session | Heartbeat keepalive (no UI state mutation) |
| `-6` | Audio | Windows playing directly to shared monitor speakers (unified volume active) |
| `-7` | Audio | Capture endpoint format mismatch (requires 48 kHz 2-channel stereo) |
| `-10` | Layout | Active layout is **Daily 3-Screen** (macOS owns shared monitor) |
| `-11` | Layout | Active layout is **Windows Dual-Screen** (Windows owns shared monitor) |
| `-12` | Layout | Layout mismatch detected; resync recommended |
| `-13` | Error | Windows display topology apply failed |
| `-14` | Error | Shared monitor rejected DDC/CI input switch |
| `-15` | Error | Windows default audio endpoint switch failed |
| `-16` | Error | Deskflow configuration update failed |
| `-20` | Event | Mode switch completed: Daily 3-Screen |
| `-21` | Event | Mode switch completed: Windows Dual-Screen |
| `-22` | Event | Windows audio route updated |
| `-23` | Hotkey | Global hotkey `Ctrl+Alt+M` pressed on Windows; request desktop mode toggle |
| `-24` | Cursor | Trigger cursor radar highlight on macOS |
| `-25` | Cursor | Trigger cursor radar highlight and center cursor on macOS |
| `-26` | Cursor | Cursor locked to current computer (`Ctrl+Alt+F10`) |
| `-27` | Cursor | Cursor unlocked |

### 5.5 Compact Volume Codes (4 bytes total)

Windows pushes master volume changes using compact integer ranges:

| Code Range | Formula | Meaning |
| --- | --- | --- |
| `-1100 .. -1000` | `-1000 - pct` (`pct` in `0..100`) | Windows volume is `pct%`, **unmuted** |
| `-2100 .. -2000` | `-2000 - pct` (`pct` in `0..100`) | Windows volume is `pct%`, **muted** |
| `-1999` | Constant `-1999` | Windows is outputting to headphones; volume sync paused |

Decoding example:
- If `-1100 <= n <= -1000`: `percent = -1000 - n`, `muted = false`.
- If `-2100 <= n <= -2000`: `percent = -2000 - n`, `muted = true`.

## 6. Command Framing: macOS -> Windows

Commands from macOS to Windows begin with a single ASCII command byte. Commands MUST NOT be sent before receiving `-3` (authenticated and ready).

| Byte | Extra Payload | Total Size | Behavior on Windows |
| --- | --- | --- | --- |
| `'P'` (`0x50`) | None | 1 byte | Ping; reply with current layout code (`-10`/`-11`/`-12`), audio state, and volume code |
| `'I'` (`0x49`) | None | 1 byte | Enumerate live displays, DDC/CI support, WASAPI endpoints, and Deskflow screens; reply with `-100` `"capabilities"` JSON frame |
| `'D'` (`0x44`) | None | 1 byte | Switch to **Windows Dual-Screen** (DDC/CI to `ddcWindowsInputCode`, extend Windows desktop, route audio directly to shared monitor, update Deskflow links) |
| `'W'` (`0x57`) | None | 1 byte | Switch to **Windows Dual-Screen** while keeping audio capture forwarding to macOS |
| `'M'` (`0x4D`) | None | 1 byte | Switch to **Daily 3-Screen** (detach shared monitor from Windows, DDC/CI to `ddcMacInputCode`, route Windows audio to capture endpoint, update Deskflow links with proportional vertical overlap) |
| `'L'` (`0x4C`) | None | 1 byte | Route Windows default audio directly to `windowsDirectEndpointMatch` (shared monitor) |
| `'G'` (`0x47`) | None | 1 byte | Route Windows default audio to `windowsCaptureEndpointMatch` for Mac split-speaker forwarding |
| `'A'` (`0x41`) | None | 1 byte | Start WASAPI loopback PCM streaming |
| `'a'` (`0x61`) | None | 1 byte | Stop WASAPI loopback PCM streaming |
| `'T'` (`0x54`) | None | 1 byte | Play built-in Left-then-Right stereo verification chime (`StereoCheck.wav`) |
| `'V'` (`0x56`) | `pct` (`UInt8`, `0..100`) + `muted` (`UInt8`, `0` or `1`) | 3 bytes | Apply unified master volume and mute state on the active Windows speaker endpoint |
| `'F'` (`0x46`) | `mode` (`UInt8`) | 2 bytes | Find cursor: `0` = highlight on active OS, `1` = highlight and center on active OS, `2` = warp to Windows primary display center |
| `'K'` (`0x4B`) | `swap` (`UInt8`, `0` or `1`) | 2 bytes | Toggle macOS `Ctrl` <-> `Cmd` modifier swap in Deskflow config |
| `'J'` (`0x4A`) | `len` (`UInt32LE`, `1..65536`) + `len` UTF-8 JSON bytes | `5 + len` bytes | Persist updated `DeskProfile` JSON to `%LOCALAPPDATA%\CrossDesk\profile.json`, reload hardware matchers, and acknowledge with refreshed status |

## 7. `profile.json` Schema (`schemaVersion: 2`)

Both applications share the same JSON schema. See [`profile.example.json`](./profile.example.json) for a complete annotated example.

### 7.1 Local Storage Paths

- **macOS**: `~/Library/Application Support/CrossDesk/profile.json` (mode `0600`)
- **Windows**: `%LOCALAPPDATA%\CrossDesk\profile.json`

### 7.2 Schema Fields

| Path | Type | Default | Description |
| --- | --- | --- | --- |
| `schemaVersion` | `int` | `2` | Profile format version |
| `language` | `string` | `"auto"` | UI language: `"auto"`, `"en"`, or `"zh"` |
| `network.controlPort` | `int` | `24801` | TCP mTLS control and audio port |
| `network.discoveryPort` | `int` | `24802` | UDP LAN discovery port |
| `network.deskflowPort` | `int` | `24800` | Deskflow KVM server port |
| `network.preferWiredLan` | `bool` | `true` | Prefer wired Ethernet interface when multiple NICs are active |
| `displays.sharedMonitor.label` | `string` | `"Shared Monitor"` | Display name shown in UI |
| `displays.sharedMonitor.macVendorId` | `int` | `0` | CoreGraphics vendor ID (`0` to match by name) |
| `displays.sharedMonitor.macModelId` | `int` | `0` | CoreGraphics model ID (`0` to match by name) |
| `displays.sharedMonitor.macDisplayNameMatch` | `string` | `""` | Case-insensitive substring for macOS display name matching |
| `displays.sharedMonitor.windowsHardwareIdMatch` | `string` | `""` | Case-insensitive substring for Windows EDID / hardware ID matching |
| `displays.sharedMonitor.windowsMonitorNameMatch` | `string` | `""` | Case-insensitive substring for Windows monitor friendly name matching |
| `displays.sharedMonitor.ddcMacInputCode` | `int` | `18` | DDC/CI VCP `0x60` code for macOS input (default `0x12` HDMI 2) |
| `displays.sharedMonitor.ddcWindowsInputCode` | `int` | `15` | DDC/CI VCP `0x60` code for Windows input (default `0x0F` DisplayPort 1) |
| `displays.sharedMonitor.positionInDualMode` | `string` | `"left"` | Physical position of shared monitor relative to Windows primary (`"left"` or `"right"`) |
| `displays.sharedMonitor.macBuiltInLogicalHeight` | `int` | `900` | Logical point height of Mac built-in screen (used for Deskflow edge ratio) |
| `displays.sharedMonitor.sharedLogicalHeight` | `int` | `1440` | Logical point height of shared monitor (used for Deskflow edge ratio) |
| `displays.windowsPrimary.label` | `string` | `"Windows Primary"` | Display name shown in UI |
| `displays.windowsPrimary.windowsHardwareIdMatch` | `string` | `""` | Case-insensitive substring for Windows primary EDID / hardware ID |
| `displays.windowsPrimary.windowsMonitorNameMatch` | `string` | `""` | Case-insensitive substring for Windows primary friendly name |
| `displays.macBuiltIn.label` | `string` | `"MacBook"` | Display name for Mac built-in panel |
| `audio.windowsCaptureEndpointMatch` | `string` | `""` | Substring identifying the Windows render endpoint captured via WASAPI loopback |
| `audio.windowsDirectEndpointMatch` | `string` | `""` | Substring identifying the shared monitor audio endpoint on Windows |
| `audio.macSharedSpeakerMatch` | `string` | `""` | Substring identifying the shared monitor audio output on macOS |
| `audio.macRightSpeakerName` | `string` | `"MacBook"` | Label for the right-side Mac speaker in split-stereo mode |
| `audio.defaultDailyRoute` | `int` | `2` | Default audio route in Daily 3-Screen mode (`1` = Mac speaker only, `2` = Split Stereo Left Monitor + Right Mac) |
| `audio.syncMasterVolume` | `bool` | `true` | Enable bidirectional unified master volume synchronization |
| `audio.outputGainPercent` | `int` | `18` | Relative gain percentage for forwarded Windows audio (`0..100`) |
| `audio.stereoPan` | `float` | `0.0` | Stereo balance bias (`-1.0` full left to `+1.0` full right) |
| `audio.macRightBoostDb` | `float` | `6.0` | Extra right-channel gain in dB to compensate for smaller laptop speakers (`0.0..12.0`) |
| `audio.bufferMs` | `int` | `48` | Audio jitter buffer latency in milliseconds (`24`, `48`, or `96`) |
| `kvm.windowsScreenName` | `string` | `"WinDesktop"` | Deskflow screen identifier for the Windows host |
| `kvm.macScreenName` | `string` | `"MacBook"` | Deskflow screen identifier for the macOS client |
| `kvm.swapMacCtrlCmd` | `bool` | `false` | Swap `Ctrl` and `Cmd` modifiers when controlling macOS |
| `kvm.switchDelayMs` | `int` | `90` | Edge dwell delay before switching cursor across hosts (ms) |
| `kvm.switchCornerSize` | `int` | `48` | Corner dead-zone size in pixels to prevent accidental hot-corner crossings |
| `kvm.deskflowConfigPathMac` | `string` | `""` | Optional custom path to Deskflow config on macOS (empty = auto-detect) |
| `kvm.deskflowCorePathMac` | `string` | `"/Applications/Deskflow.app/Contents/MacOS/deskflow-core"` | Path to `deskflow-core` binary for headless hosting |
| `kvm.deskflowExecutableWindows` | `string` | `""` | Optional custom path to Deskflow executable on Windows (empty = auto-detect) |

### 7.3 Dynamic Deskflow Edge Geometry Formula

In **Daily 3-Screen** mode, macOS owns both the shared external monitor (on the left) and the smaller built-in display (on the right), while the Windows primary monitor sits physically between them. To map cursor crossings accurately along the right edge of the Windows screen into the Mac built-in display without trapping the cursor on the shared display:

```text
builtInRatio = clamp(
    round(macBuiltInLogicalHeight / max(macBuiltInLogicalHeight, sharedLogicalHeight) * 100),
    10,
    100
)
```

For example, a `900 pt` MacBook built-in height paired with a `1440 pt` QHD shared monitor yields `round(900 / 1440 * 100) = 63%` (or `62.5%` rounded to `63%`), while matching heights yield `100%`.

### 7.4 DDC/CI VCP `0x60` Input Source Codes

CrossDesk switches the shared monitor's active video input using VESA MCCS VCP code `0x60` (Input Source Select). Standard values supported by most monitors:

| Decimal | Hex | Standard Input Source |
| --- | --- | --- |
| `1` | `0x01` | VGA 1 / Analog 1 |
| `3` | `0x03` | DVI 1 |
| `4` | `0x04` | DVI 2 |
| `15` | `0x0F` | DisplayPort 1 |
| `16` | `0x10` | DisplayPort 2 |
| `17` | `0x11` | HDMI 1 |
| `18` | `0x12` | HDMI 2 |
| `19` | `0x13` | HDMI 3 (vendor-dependent) |
| `20` | `0x14` | DisplayPort 3 (vendor-dependent) |
| `27` | `0x1B` | USB-C / DisplayPort Alt Mode |

Some monitors use vendor-specific codes for USB-C or secondary inputs (for example `0x19` or `0x1A`). Any integer `0..255` can be configured in `ddcMacInputCode` and `ddcWindowsInputCode`.
