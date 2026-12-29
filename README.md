<p align="center">
  <img src="assets/banner.svg" alt="CrossDesk banner" width="100%">
</p>

<p align="center">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
  &nbsp;&middot;&nbsp;
  <a href="https://pygmalion03.github.io/CrossDesk/">Live Interactive Showcase</a>
  &nbsp;&middot;&nbsp;
  <a href="protocol/PROTOCOL.md">CrossDesk/2 Protocol</a>
</p>

<p align="center">
  <a href="https://github.com/Pygmalion03/CrossDesk/actions/workflows/ci.yml">
    <img src="https://github.com/Pygmalion03/CrossDesk/actions/workflows/ci.yml/badge.svg" alt="CI status">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20SwiftUI-0A66C2" alt="macOS 14+ SwiftUI">
  <img src="https://img.shields.io/badge/Windows-10%2F11%20.NET%208-0D8A6A" alt="Windows 10/11 .NET 8">
  <img src="https://img.shields.io/badge/Protocol-CrossDesk%2F2%20mTLS-111318" alt="CrossDesk/2 mTLS">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-525B6B" alt="MIT License">
  </a>
</p>

**CrossDesk** bridges a macOS laptop and a Windows desktop into a single coherent multi-monitor workstation over your local LAN. Instead of juggling flaky physical KVM boxes, mismatched speaker volumes, and lost cursors across three screens, one click or hotkey switches your shared monitor's DDC/CI input, synchronizes master volume, bridges 48 kHz split-speaker stereo audio, and rewrites Deskflow KVM edge geometry automatically.

---

## Native macOS Experience

CrossDesk runs natively as a lightweight SwiftUI + AppKit menu bar utility on macOS and a zero-dependency .NET 8 System Tray companion on Windows.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="assets/screenshots/main-panel-light.png" alt="CrossDesk macOS Main Panel (Light)" width="100%">
      <br>
      <sub><strong>Main Control Panel (Light)</strong>: Desk topology switcher, unified master volume, split-stereo routing, and cursor radar.</sub>
    </td>
    <td width="50%" align="center">
      <img src="assets/screenshots/main-panel-dark.png" alt="CrossDesk macOS Main Panel (Dark)" width="100%">
      <br>
      <sub><strong>Main Control Panel (Dark)</strong>: Native macOS dark appearance with cobalt (macOS) and emerald (Windows) ownership cues.</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="assets/screenshots/setup-sheet-light.png" alt="CrossDesk Hardware Profile Setup Sheet" width="76%">
  <br>
  <sub><strong>Hardware Profile and Pairing Setup Sheet</strong>: Auto-detect Mac and Windows displays, DDC/CI input codes, WASAPI/CoreAudio endpoints, and sync <code>profile.json</code> live over mTLS.</sub>
</p>

---

## Core Capabilities

| Capability | How It Works |
| --- | --- |
| **One-Click Multi-Host Display Switching** | Coordinates Windows DDC/CI VCP `0x60` monitor input switching, Win32 display topology, and macOS CoreGraphics display enable/disable to toggle seamlessly between **Daily 3-Screen** and **Windows Dual-Screen**. |
| **Unified Bidirectional Volume Sync** | Synchronizes system volume and mute state between macOS CoreAudio and Windows WASAPI in real time, pausing cleanly whenever Windows switches to headphones. |
| **Virtual Split-Speaker 48 kHz Stereo over mTLS** | Captures Windows WASAPI render loopback at 48 kHz 16-bit stereo, streams over pinned mutual-TLS 1.2, and maps Left to your external monitor speaker + Right to your MacBook with dB volume-tracking compensation, pan, right-boost, and selectable `24 / 48 / 96 ms` jitter buffer. |
| **Headless Deskflow KVM & Dynamic Edge Geometry** | Hosts `deskflow-core` cleanly without noisy UI windows and dynamically calculates proportional screen-edge overlap (`macBuiltInLogicalHeight / sharedLogicalHeight`) for natural cursor travel across mixed display heights. |
| **60 FPS Cross-OS Cursor Radar (`Ctrl+Alt+F`)** | Renders a smooth high-DPI contracting radar ring around the active cursor on whichever OS currently holds input, with double-press centering and `Ctrl+Alt+F10` single-machine cursor lock. |
| **Hardware-Agnostic Setup & Windows System Tray** | Zero hardcoded monitor models or audio IDs. Live hardware discovery (`'I'`) populates macOS Setup Sheet pickers and pushes `profile.json` (`'J'`) straight to the Windows System Tray companion. |

---

## Architecture

<p align="center">
  <img src="assets/architecture.svg" alt="CrossDesk Architecture Diagram" width="100%">
</p>

- **LAN Discovery (`UDP :24802`)**: RFC 1918 same-subnet `CrossDesk/2?` / `CrossDesk/2!` probes locate the peer IP without hardcoding static addresses.
- **Control & Audio Channel (`TCP :24801`)**: Persistent mutual-TLS 1.2+ stream carrying 48 kHz stereo PCM frames (`n > 0`), compact zero-allocation status/volume codes, `-100` JSON hardware capability frames, and `'J'` live `DeskProfile` pushes.
- **KVM Bridge (`TCP :24800`)**: TLS-verified Deskflow server/client managed automatically as display ownership changes.

Read the complete binary framing and schema reference in [`protocol/PROTOCOL.md`](protocol/PROTOCOL.md).

---

## Quick Start

### Prerequisites

- **macOS**: macOS 14+ (Sonoma or Sequoia), Xcode Command Line Tools (Swift 5.9+), Python 3.10+, and [Deskflow](https://github.com/deskflow/deskflow) (optional for KVM).
- **Windows**: Windows 10/11 (x64), [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0), a shared monitor with DDC/CI enabled in OSD, and [Deskflow](https://github.com/deskflow/deskflow) (optional for KVM).

### 1. Build and Install on macOS

```bash
git clone https://github.com/Pygmalion03/CrossDesk.git
cd CrossDesk/macos

# Run unit tests
swift test

# Build signed CrossDesk.app (output: macos/build/CrossDesk.app)
./scripts/build-app.sh

# Optional: build a drag-to-Applications DMG
./scripts/build-dmg.sh
```

To explore the native UI before pairing hardware, launch Demo Mode:

```bash
./build/CrossDesk.app/Contents/MacOS/CrossDesk --demo --panel
```

### 2. Build and Install on Windows

On your Windows PC (PowerShell):

```powershell
git clone https://github.com/Pygmalion03/CrossDesk.git
cd CrossDesk

# Run core unit tests
dotnet test windows/CrossDesk.sln -c Release

# Generate the 48 kHz Left-then-Right stereo verification chime
python tools/generate-stereo-check.py --out windows/StereoCheck.wav

# Publish the Windows companion app
dotnet publish windows/src/CrossDesk.Windows/CrossDesk.Windows.csproj -c Release -r win-x64 --self-contained false
```

Or run `windows\scripts\build-windows.ps1` to publish a self-contained portable folder with `StereoCheck.wav` included.

### 3. Zero-Friction Mutual-TLS Pairing

CrossDesk authenticates both machines with pinned X.509 certificates stored locally (`0600` on macOS, `Cert:\CurrentUser\My` on Windows). Never share private keys across the network.

1. **Generate the macOS client identity** on macOS:
   ```bash
   ./tools/crossdesk-pair.py init-mac
   ```
   This creates `~/Library/Application Support/CrossDesk/Pairing/CrossDeskClient.identity` (`0600`) and public `CrossDeskClient.cer`, printing the SHA-256 fingerprint.

2. **Pair the Windows host** on Windows (copy `CrossDeskClient.cer` to Windows first):
   ```powershell
   .\windows\scripts\pair-windows.ps1 -ClientCertPath .\CrossDeskClient.cer
   ```
   This installs `CrossDeskClient.cer` into `%LOCALAPPDATA%\CrossDesk\Pairing\`, creates a non-exportable RSA-2048 server certificate in `Cert:\CurrentUser\My`, and exports public `CrossDeskServer.cer`.

3. **Import the Windows server certificate** on macOS:
   ```bash
   ./tools/crossdesk-pair.py import-server /path/to/CrossDeskServer.cer
   ./tools/crossdesk-pair.py status
   ```
   Confirm that the SHA-256 fingerprints match on both machines and `status` reports `READY`.

> **Offline / Testing Setup**: You can also generate a complete self-signed client + server bundle into an explicit directory with `./tools/crossdesk-pair.py bundle-gen --out-dir ./pairing-bundle`.

### 4. First-Run Hardware Profile Setup

1. Launch **CrossDesk** on Windows (it appears in the System Tray) and **CrossDesk.app** on macOS (menu bar icon).
2. Open the **Setup Sheet** (gear icon in the macOS panel). CrossDesk automatically queries Windows displays, DDC/CI support, WASAPI endpoints, and Deskflow screen names.
3. Select your **Shared Monitor**, **Windows Primary**, **DDC/CI Mac & Windows input codes**, and **Audio endpoints**.
4. Click **Save & Sync to Windows** to persist `profile.json` locally and push it over mTLS.

For manual configuration or reference, inspect [`protocol/profile.example.json`](protocol/profile.example.json).

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Ctrl+Alt+M` | Toggle between **Daily 3-Screen** and **Windows Dual-Screen** |
| `Ctrl+Alt+F` | Trigger **60 FPS Cursor Radar** highlight on the active computer |
| `Ctrl+Alt+F ×2` | Double-press within 400 ms to highlight and **center the cursor** on the active display |
| `Ctrl+Alt+F10` | **Lock / Unlock** cursor to the current computer (temporarily suspends KVM edge switching) |

---

## DDC/CI VCP `0x60` Input Code Reference

Make sure **DDC/CI** is enabled in your shared monitor's on-screen menu. CrossDesk ships with standard VESA MCCS VCP `0x60` presets and supports custom hex codes (`0x00` to `0xFF`):

| Input Port | Decimal | Hex |
| --- | --- | --- |
| DisplayPort 1 | `15` | `0x0F` |
| DisplayPort 2 | `16` | `0x10` |
| HDMI 1 | `17` | `0x11` |
| HDMI 2 | `18` | `0x12` |
| USB-C / DP Alt Mode | `27` | `0x1B` |

Additional legacy and vendor-specific codes are listed in [`protocol/PROTOCOL.md`](protocol/PROTOCOL.md#74-ddcci-vcp-0x60-input-source-codes).

---

## Security & Privacy Model

- **Pinned Mutual-TLS 1.2+**: Both ends verify exact byte-for-byte DER leaf certificates (`CrossDeskServer.cer` and `CrossDeskClient.cer`) with network trust fetches disabled.
- **RFC 1918 LAN Only**: Discovery probes and control sessions are strictly restricted to private IPv4 subnets (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) on the local network.
- **Zero Cloud Relay & Zero Telemetry**: No accounts, no external servers, no analytics.
- **Zero Microphone Access**: Windows audio streaming uses WASAPI render loopback (`AUDCLNT_STREAMFLAGS_LOOPBACK`) on output speakers only.
- **Owner-Only Storage**: Client identity, pinned certs, and `profile.json` are written with POSIX `0600` permissions on macOS; the Windows server private key stays in `Cert:\CurrentUser\My`.

See [`SECURITY.md`](SECURITY.md) for vulnerability disclosure instructions.

---

## Contributing & License

Contributions are welcome! Please read [`CONTRIBUTING.md`](CONTRIBUTING.md) and [`CHANGELOG.md`](CHANGELOG.md) before opening a pull request.

Released under the [MIT License](LICENSE) &copy; 2026 Pygmalion03.
