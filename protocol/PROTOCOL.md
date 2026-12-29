# CrossDesk/2 Wire Protocol and Profile Specification (v2.0)

This document defines the network discovery protocol, single-port mutual-TLS session contract, binary audio, native KVM, clipboard, and control framing, per-display edge topology rules, and `profile.json` configuration schema shared by the standalone CrossDesk v2.0 macOS and Windows applications.

## 1. Transport Overview

CrossDesk v2.0 operates as two standalone native binaries (`CrossDesk.app` on macOS and `CrossDesk.exe` on Windows) exclusively on a local private IPv4 network (RFC 1918) with no cloud relay, no external broker, and no third-party KVM software required.

| Channel | Transport | Default Port | Security | Purpose |
| --- | --- | --- | --- | --- |
| LAN Discovery | UDP (broadcast / unicast) | `24802` (`discoveryPort`) | Untrusted hint, same RFC 1918 subnet only | Locate peer IPv4 address on the local LAN |
| Unified Control, Audio, KVM, and Clipboard | TCP | `24801` (`controlPort`) | Pinned Mutual-TLS 1.2+ (`CrossDeskServer.cer` / `CrossDeskClient.cer`) | Display switching, volume sync, 48 kHz stereo PCM audio, binary native KVM input (`-101`), bidirectional UTF-8 clipboard sync, cursor radar, hardware capabilities (`-100`), live profile sync (`'J'`) |

**Single-Port Standalone Design**: CrossDesk v2.0 eliminates the legacy `:24800` port and external Deskflow dependency. Every display switch, audio buffer, mouse delta, hardware scan code, and clipboard payload is multiplexed over the single mutually authenticated `TCP :24801` session.

## 2. Network and Privacy Boundaries

1. **Private LAN Only**: Peers MUST reject discovery packets and refuse control connections from non-RFC 1918 IPv4 addresses. Valid address ranges are:
   - `10.0.0.0/8`
   - `172.16.0.0/12`
   - `192.168.0.0/16`
2. **Same-Subnet Validation**: Discovery replies MUST only be accepted if the sender IPv4 address belongs to the same local interface subnet as the outbound probe.
3. **Zero Trust in Discovery**: UDP discovery only supplies a candidate host IP. No state change, input injection, clipboard write, command execution, or audio streaming may occur until the mutual-TLS 1.2 handshake succeeds with pinned leaf certificates on both ends.
4. **Render Loopback Only**: Windows audio capture uses WASAPI render loopback (`AUDCLNT_STREAMFLAGS_LOOPBACK`) on output endpoints only. CrossDesk never opens microphone or recording inputs.
5. **Local-Only Input and Clipboard Confidentiality**: Keystrokes, pointer deltas, and UTF-8 clipboard text travel strictly inside the pinned mutual-TLS 1.2 LAN connection and are never persisted to disk, logged, or transmitted to external services.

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
- Windows preserves the requester's UUID casing verbatim; macOS validates the reply nonce case-insensitively against its active probe nonce and checks that the source address is a private RFC 1918 address on a local subnet.
- When `network.preferWiredLan` is `true`, both peers prioritize wired Ethernet interfaces over wireless interfaces when selecting local bind addresses and probe targets.

## 4. Pinned Mutual-TLS 1.2 Session

Control, audio, native KVM, and clipboard sync share a single persistent TCP connection to `network.controlPort` (default `24801`).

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

Variable-length escape frame codes:
- `n == -100`: UTF-8 JSON control payload (`1 <= payloadLen <= 65536`, 64 KiB max).
- `n == -101`: Binary native KVM and clipboard event payload (`1 <= payloadLen <= 262144`, 256 KiB max).

Any header or payload length violating these bounds MUST be treated as a protocol error and the TLS connection MUST be closed immediately.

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
4       4        UInt32LE  payloadLen (byte length of JSON payload; 1 <= payloadLen <= 65536)
8       len      Bytes     UTF-8 encoded JSON object
```

If `payloadLen == 0` or `payloadLen > 65536`, the receiver MUST treat the frame as malformed and disconnect.

#### Capabilities Payload (`"type": "capabilities"`)

Sent by Windows in response to the `'I'` command from macOS so the native Setup Sheet can populate live monitor, DDC/CI, and audio endpoint selectors without manual ID entry:

```json
{
  "type": "capabilities",
  "version": "2.0.0",
  "kvmMode": "native",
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
  ]
}
```

### 5.4 Binary Native KVM and Clipboard Frames (`n == -101`)

All Windows -> macOS native KVM input events and clipboard updates use the `-101` binary frame envelope:

```text
Offset  Size        Type      Description
0       4           Int32LE   -101 (0x9B 0xFF 0xFF 0xFF)
4       4           UInt32LE  payloadLen (1 <= payloadLen <= 262144; max 256 KiB)
8       payloadLen  Bytes     KVM event payload; payload[0] is KvmEventType (UInt8)
```

If `payloadLen == 0` or `payloadLen > 262144`, the receiver MUST treat the frame as malformed and close the connection.

#### KVM Event Types (`payload[0]`)

| Type | Name | Payload Length | Binary Layout (Little-Endian) | Semantics |
| --- | --- | --- | --- | --- |
| `0x01` | `EnterMac` | 7 bytes | `[0]: 0x01`, `[1]: entryEdge (UInt8)`, `[2..3]: normY (UInt16LE)`, `[4..5]: modifiers (UInt16LE)`, `[6]: reserved (0)` | Hand off input control to macOS and warp cursor to the target display edge |
| `0x02` | `LeaveMac` | 1 byte | `[0]: 0x02` | Windows reclaimed control; macOS releases all held keys/buttons and exits remote focus |
| `0x03` | `MouseMoveRelative` | 5 bytes | `[0]: 0x03`, `[1..2]: dx (Int16LE)`, `[3..4]: dy (Int16LE)` | Relative unclamped pointer delta captured via Windows Raw Input |
| `0x04` | `MouseButton` | 3 bytes | `[0]: 0x04`, `[1]: button (UInt8)`, `[2]: pressed (UInt8)` | Mouse button press (`1`) or release (`0`) |
| `0x05` | `MouseWheel` | 5 bytes | `[0]: 0x05`, `[1..2]: deltaX (Int16LE)`, `[3..4]: deltaY (Int16LE)` | Horizontal and vertical scroll deltas in Win32 wheel units (`120` = 1 notch) |
| `0x06` | `KeyEvent` | 6 bytes | `[0]: 0x06`, `[1..2]: scanCode (UInt16LE)`, `[3]: extended (UInt8)`, `[4]: pressed (UInt8)`, `[5]: isRepeat (UInt8)` | Hardware PS/2 Set 1 scan code press (`1`) or release (`0`) |
| `0x07` | `ReleaseAll` | 1 byte | `[0]: 0x07` | Emergency failsafe release of every held key and mouse button on macOS |
| `0x08` | `ClipboardText` | `5 + N` bytes (`<= 262144`) | `[0]: 0x08`, `[1..4]: seq (UInt32LE)`, `[5..]: UTF-8 text bytes` | Push updated Windows UTF-8 clipboard text to macOS `NSPasteboard` |

#### Field Encodings for `-101` Payloads

- **`EnterMac.entryEdge`**:
  - `0`: Entered macOS from Windows Primary **right edge**. macOS places cursor at Mac Built-In Display **left edge**: `x = builtIn.minX + 2`, `y = builtIn.minY + (normY / 65535.0) * builtIn.height`.
  - `1`: Entered macOS from Windows Primary **left edge** (Daily 3-Screen mode only). macOS places cursor at Mac Shared Monitor **right edge**: `x = shared.maxX - 2`, `y = shared.minY + (normY / 65535.0) * shared.height` (falls back to Built-In if shared monitor is inactive).
  - `2`: Warp cursor to the center of Mac Built-In Display (`normY` ignored).
- **`EnterMac.normY`**: Unsigned 16-bit normalized vertical coordinate along the crossing edge (`0` = top edge, `65535` = bottom edge).
- **`EnterMac.modifiers`**: Bitmask of currently active modifiers on Windows at handoff time:
  - `bit 0` (`0x0001`): Shift
  - `bit 1` (`0x0002`): Ctrl
  - `bit 2` (`0x0004`): Alt
  - `bit 3` (`0x0008`): Super (Win / Command)
  - `bit 4` (`0x0010`): Caps Lock
- **`MouseButton.button`**: `0` = Left, `1` = Right, `2` = Middle, `3` = Back (`XBUTTON1`), `4` = Forward (`XBUTTON2`).
- **`MouseWheel.deltaX` / `deltaY`**: Signed 16-bit Win32 wheel units (`120` = 1 detent). Positive `deltaX` scrolls right; positive `deltaY` scrolls up (inverted on macOS when `kvm.naturalScroll` is enabled).
- **`KeyEvent`**:
  - `scanCode`: PS/2 Set 1 make code (`KBDLLHOOKSTRUCT.scanCode & 0xFF`).
  - `extended`: `1` if `LLKHF_EXTENDED` (`0x01`) is set (arrows, navigation cluster, right Ctrl/Alt, numpad Enter/Divide, Super keys), else `0`.
  - `pressed`: `1` for key down, `0` for key up.
  - `isRepeat`: `1` for OS auto-repeat events, `0` for initial press/release.

### 5.5 Compact Status and Control Codes (4 bytes total)

All negative values other than `-100` and `-101` occupy exactly 4 bytes (zero heap allocation on the hot audio and input threads):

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
| `-16` | Error | Reserved / KVM subsystem error |
| `-20` | Event | Mode switch completed: Daily 3-Screen |
| `-21` | Event | Mode switch completed: Windows Dual-Screen |
| `-22` | Event | Windows audio route updated |
| `-23` | Hotkey | Global hotkey `Ctrl+Alt+M` pressed on Windows; request desktop mode toggle |
| `-24` | Cursor | Trigger cursor radar highlight on macOS |
| `-25` | Cursor | Trigger cursor radar highlight and center cursor on macOS |
| `-26` | Cursor | Cursor locked to current computer (`Ctrl+Alt+F10`) |
| `-27` | Cursor | Cursor unlocked |

### 5.6 Compact Volume Codes (4 bytes total)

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
| `'I'` (`0x49`) | None | 1 byte | Enumerate live displays, DDC/CI support, and WASAPI endpoints; reply with `-100` `"capabilities"` JSON frame |
| `'D'` (`0x44`) | None | 1 byte | Switch to **Windows Dual-Screen** (return remote cursor if active, DDC/CI to `ddcWindowsInputCode`, extend Windows desktop, route audio directly to shared monitor) |
| `'W'` (`0x57`) | None | 1 byte | Switch to **Windows Dual-Screen** while keeping audio capture forwarding to macOS |
| `'M'` (`0x4D`) | None | 1 byte | Switch to **Daily 3-Screen** (return remote cursor if active, detach shared monitor from Windows, DDC/CI to `ddcMacInputCode`, route Windows audio to capture endpoint) |
| `'L'` (`0x4C`) | None | 1 byte | Route Windows default audio directly to `windowsDirectEndpointMatch` (shared monitor) |
| `'G'` (`0x47`) | None | 1 byte | Route Windows default audio to `windowsCaptureEndpointMatch` for Mac split-speaker forwarding |
| `'A'` (`0x41`) | None | 1 byte | Start WASAPI loopback PCM streaming |
| `'a'` (`0x61`) | None | 1 byte | Stop WASAPI loopback PCM streaming |
| `'T'` (`0x54`) | None | 1 byte | Play built-in Left-then-Right stereo verification chime (`StereoCheck.wav`) |
| `'V'` (`0x56`) | `pct` (`UInt8`, `0..100`) + `muted` (`UInt8`, `0` or `1`) | 3 bytes | Apply unified master volume and mute state on the active Windows speaker endpoint |
| `'F'` (`0x46`) | `mode` (`UInt8`) | 2 bytes | Find cursor: `0` = highlight on active OS, `1` = highlight and center on active OS, `2` = warp to Windows primary display center |
| `'K'` (`0x4B`) | `swap` (`UInt8`, `0` or `1`) | 2 bytes | Sync `swapMacCtrlCmd` preference with Windows profile state |
| `'J'` (`0x4A`) | `len` (`UInt32LE`, `1..65536`) + `len` UTF-8 JSON bytes | `5 + len` bytes | Persist updated `DeskProfile` JSON to `%LOCALAPPDATA%\CrossDesk\profile.json`, reload hardware and KVM matchers, and acknowledge with refreshed status |
| `'R'` (`0x52`) | `exitEdge` (`UInt8`) + `normY` (`UInt16LE`) + `reserved` (`UInt8`, `0`) | 5 bytes | **`ReturnToWindows`**: Exit remote mode on Windows and restore OS cursor to the matching Windows Primary edge (`exitEdge=0`: right edge `X + Width - 3`; `exitEdge=1`: left edge `X + 3`) at `Y + (normY / 65535.0) * Height` |
| `'C'` (`0x43`) | `payloadLen` (`UInt32LE`, `4..262144`) + `seq` (`UInt32LE`) + UTF-8 text (`payloadLen - 4` bytes) | `5 + payloadLen` bytes (`9 + N`) | **`MacClipboardText`**: Write UTF-8 text to Windows clipboard on the STA window thread with anti-echo guard |
| `'N'` (`0x4E`) | `enabled` (`UInt8`, `0` or `1`) | 2 bytes | **`SetNativeKvmEnabled`**: Arm (`1`) or pause (`0`) native KVM capture on Windows; when `0`, Windows immediately stops capturing and returns cursor to Windows |

## 7. Built-In Native KVM Engine Architecture

### 7.1 Physical Per-Display Edge Topology

CrossDesk v2.0 tracks cursor boundaries per physical display rather than relying on a flat virtual desktop canvas. Let `sharedOnRight = (profile.displays.sharedMonitor.positionInDualMode == "right")` (default `"left"`, placing Shared Monitor left, Windows Primary center, and MacBook right):

- **Daily 3-Screen Mode (`!dual`)**:
  - Windows has only Windows Primary active; macOS owns both Shared Monitor (left) and Mac Built-In (right).
  - **Windows Primary**:
    - Dwelling at the **right edge** (`x >= primary.right - 1`), outside the top/bottom corner guard (`switchCornerSize`), for `switchDelayMs` while unlocked -> sends `EnterMac(entryEdge=0, normY)` onto **Mac Built-In left edge**.
    - Dwelling at the **left edge** (`x <= primary.left`), outside the corner guard, for `switchDelayMs` while unlocked -> sends `EnterMac(entryEdge=1, normY)` onto **Mac Shared Monitor right edge**.
    - (When `sharedOnRight == true`, left/right edge directions mirror cleanly.)
  - **macOS (while remote-controlled)**:
    - Tracks active physical `CGDirectDisplayID` (`.builtIn` vs `.shared`) using live CoreGraphics `CGDisplayBounds`.
    - On **Mac Built-In Display**: crossing past the **left edge** (`x < builtIn.minX`, outside corner guard) sends `'R' ReturnToWindows(exitEdge=0, normY)`. Moving past the **right, top, or bottom edge** clamps cleanly inside Mac Built-In and NEVER jumps across Windows to the Shared Monitor.
    - On **Mac Shared Monitor**: crossing past the **right edge** (`x >= shared.maxX`, outside corner guard) sends `'R' ReturnToWindows(exitEdge=1, normY)`. Moving past the **left, top, or bottom edge** clamps cleanly inside the Shared Monitor.
- **Windows Dual-Screen Mode (`dual`)**:
  - Windows owns Shared Monitor (left) + Windows Primary (center); macOS owns only Mac Built-In (right).
  - Moving left from Windows Primary into Shared Monitor is native Windows multi-monitor traversal (no KVM switch).
  - Dwelling at Windows Primary **right edge** sends `EnterMac(entryEdge=0, normY)` onto Mac Built-In **left edge**.
  - On macOS, moving past Mac Built-In **left edge** sends `'R' ReturnToWindows(exitEdge=0, normY)`; all other edges clamp cleanly inside Mac Built-In.
- **Re-Entry Cooldown**: Upon receiving `'R'`, Windows restores the cursor 3 px inside the target edge and starts a `180 ms` re-entry cooldown so residual momentum cannot immediately bounce the cursor back to macOS.

### 7.2 Windows Raw Input Capture and Low-Level Hooks

Windows runs a unified high-priority STA `NativeWindow` message pump with zero external NuGet packages:

- **Raw Input (`WM_INPUT`)**: Registers `RAWINPUTDEVICE` (`HID_USAGE_PAGE_GENERIC = 0x01`, `HID_USAGE_GENERIC_MOUSE = 0x02`, `RIDEV_INPUTSINK = 0x00000100`). While remote mode is active, reads unclamped relative `lLastX / lLastY` (`MOUSE_MOVE_RELATIVE`), coalesces deltas over a 4 ms window, and flushes any pending delta immediately before dispatching a button, wheel, or key event so click coordinates remain exact.
- **Low-Level Mouse Hook (`WH_MOUSE_LL`)**: While local, monitors edge dwell against Windows Primary bounds. While remote, parks the Windows OS cursor silently at the bottom-right virtual corner `(virtualRight - 1, virtualBottom - 1)`, ignores injected events (`LLMHF_INJECTED`), swallows `WM_MOUSEMOVE`, and forwards button (`Left`, `Right`, `Middle`, `X1`, `X2`) and wheel (`WM_MOUSEWHEEL`, `WM_MOUSEHWHEEL`) events immediately.
- **Unified Low-Level Keyboard Hook (`WH_KEYBOARD_LL`)**: Coordinates reserved global hotkeys and remote key capture on the same STA thread without duplicate hooks.

### 7.3 Hardware Scan Code Mapping (PS/2 Set 1 -> macOS `CGKeyCode`)

Windows forwards physical PS/2 Set 1 hardware scan codes (`scanCode` + `LLKHF_EXTENDED`) rather than virtual characters so keyboard layout, dead keys, and macOS native IMEs (such as Pinyin/Shuangpin) operate identically to a locally attached keyboard:

- macOS translates `(scanCode, extended, swapMacCtrlCmd)` to Apple `CGKeyCode` (`kVK_*`) values covering all 104+ standard PC keys (alphanumerics, punctuation, Enter/Tab/Space/Backspace/Esc, F1 through F12, extended arrows and navigation cluster, numpad, and left/right Shift, Control, Alt/Option, Super/Command, and CapsLock).
- Modifier keys emit `flagsChanged` events and maintain an exact `CGEventFlags` bitmask applied to subsequent key and mouse events, enabling native `Cmd+Space`, `Cmd+C/V/W/Q/Tab`, and `Shift/Option` click combinations.
- macOS injects events through a dedicated `CGEventSource(stateID: .hidSystemState)` and requires standard macOS **Accessibility** permission (`AXIsProcessTrusted`) granted to `CrossDesk.app`.

### 7.4 Anti-Stuck-Key Failsafes and Reserved Local Hotkeys

1. **Windows Reserved Local Hotkeys** (always handled locally on Windows and never forwarded to macOS):
   - `Ctrl+Alt+Home`: Force-returns cursor immediately to the center of Windows Primary and sends `ReleaseAll` + `LeaveMac`.
   - `Ctrl+Alt+F10`: Toggles single-machine cursor lock (`-26` / `-27` sent to macOS).
   - `Ctrl+Alt+M`: Releases remote mode back to Windows immediately and sends `-23` to request desktop mode toggle.
   - `Ctrl+Alt+F`: Triggers Cursor Radar on macOS (`-24` / `-25` double-press) if remote is active, or pulses local Windows radar if local.
   - `Ctrl+Alt+Delete` and `Win+L`: Never swallowed; immediately force-returns control to Windows and transmits `ReleaseAll`.
2. **macOS Local `ReleaseAll`**: Tracks `pressedKeys: Set<CGKeyCode>` and `pressedButtons: Set<UInt8>`. On `LeaveMac`, `ReleaseAll`, disconnect (`-4`), system sleep, or KVM pause, macOS immediately posts `keyUp` for every held key, `mouseUp` for every held mouse button, and resets `activeModifiers = []`.
3. **Windows Session and Power Recovery**: `SystemEvents.SessionSwitch`, `SystemEvents.PowerModeChanged`, socket disconnect, write errors, display mode switches, and `'N' 0` immediately exit remote mode and restore the cursor onto Windows Primary.

### 7.5 Anti-Echo Bidirectional Clipboard Sync

- **Windows**: Subscribes via `AddClipboardFormatListener` (`WM_CLIPBOARDUPDATE`) on the STA window with zero polling. When `kvm.clipboardSync` is enabled and connected, new Unicode text (`<= 256 KiB` UTF-8) differing from `lastRemoteClipboardText` is transmitted as `-101` `ClipboardText` (`0x08`).
- **macOS**: Checks `NSPasteboard.general.changeCount` every `350 ms` only while connected and `kvm.clipboardSync == true`. When changed and distinct from `lastRemoteClipboardText` (`<= 256 KiB` UTF-8), transmits `'C'` `MacClipboardText`.
- **Loop Prevention**: Both peers store `lastRemoteClipboardText` before applying an inbound clipboard write and ignore the immediate local change notification if the clipboard content matches `lastRemoteClipboardText`.

## 8. `profile.json` Schema (`schemaVersion: 2`)

Both applications share the same JSON schema. See [`profile.example.json`](./profile.example.json) for a complete example.

### 8.1 Local Storage Paths

- **macOS**: `~/Library/Application Support/CrossDesk/profile.json` (mode `0600`)
- **Windows**: `%LOCALAPPDATA%\CrossDesk\profile.json`

### 8.2 Schema Fields

| Path | Type | Default | Description |
| --- | --- | --- | --- |
| `schemaVersion` | `int` | `2` | Profile format version |
| `language` | `string` | `"auto"` | UI language: `"auto"`, `"en"`, or `"zh"` |
| `network.controlPort` | `int` | `24801` | Unified TCP mTLS port for control, audio, native KVM, and clipboard |
| `network.discoveryPort` | `int` | `24802` | UDP LAN discovery port |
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
| `kvm.enabled` | `bool` | `true` | Enable built-in native mouse and keyboard sharing over mTLS `:24801` |
| `kvm.clipboardSync` | `bool` | `true` | Enable bidirectional anti-echo UTF-8 clipboard sync |
| `kvm.naturalScroll` | `bool` | `false` | Invert vertical wheel direction on macOS to match macOS natural scrolling |
| `kvm.mouseSensitivity` | `float` | `1.0` | Pointer speed multiplier applied to incoming relative deltas (`0.3..3.0`) |
| `kvm.swapMacCtrlCmd` | `bool` | `false` | Swap `Ctrl` and `Cmd` modifiers when controlling macOS |
| `kvm.switchDelayMs` | `int` | `90` | Edge dwell delay before switching cursor across hosts (ms) |
| `kvm.switchCornerSize` | `int` | `48` | Top and bottom corner dead-zone height in pixels to prevent accidental hot-corner crossings |

### 8.3 Backward Compatibility with v1 Profiles

All v2.0 `kvm` properties supply resilient defaults when missing from an older `profile.json`. Both the macOS and Windows decoders safely ignore legacy v1 keys (`network.deskflowPort`, `displays.sharedMonitor.macBuiltInLogicalHeight`, `displays.sharedMonitor.sharedLogicalHeight`, `kvm.windowsScreenName`, `kvm.macScreenName`, `kvm.deskflowConfigPathMac`, `kvm.deskflowCorePathMac`, `kvm.deskflowExecutableWindows`) so upgrading from CrossDesk v1.x requires no manual file edits. The v2.0 runtime exclusively uses the built-in native KVM engine and never launches external KVM binaries.

### 8.4 DDC/CI VCP `0x60` Input Source Codes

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
