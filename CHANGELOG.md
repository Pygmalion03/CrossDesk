# Changelog

All notable changes to CrossDesk will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.0.1] - 2026-12-29

### Fixed
- **macOS Right-Speaker Volume Calibration**: Fixed `MacVolumeBridge.calibrateReferenceDB` querying `kAudioDevicePropertyVolumeScalarToDecibels(0.5)` (which returned `-31.75 dB` instead of `-15.875 dB` on Apple Silicon speakers due to the asymmetric linear vs. quadratic CoreAudio curve), restoring full balanced right-channel loudness using `kAudioDevicePropertyVolumeRangeDecibels * 0.25`.
- **Long-Session Audio Stutter & Periodic Dropouts**:
  - Added adaptive micro-rate clock-drift compensation (`±0.2%` linear interpolation) in `PCMBuffer` to eliminate gradual Windows-to-Mac 48 kHz crystal drift underruns and buffer overflows during long sessions.
  - Split `PCMBuffer` locking into dedicated `os_unfair_lock` ring/parameter locks with bulk `memcpy` ring writes so UI volume/meter updates and network packet arrivals no longer cause CoreAudio IOProc lock contention drops.
  - Added smooth fade-out/fade-in underrun recovery and fixed stale `startedAt` timestamp rebuffering oscillation.
  - Disabled macOS App Nap throttling during active sessions (`NSAppSleepDisabled` + `ProcessInfo.beginActivity([.userInitiatedAllowingIdleSystemSleep, .latencyCritical])`).
  - Reduced Windows WASAPI loopback `WaitHandle.WaitAny` fallback timeout from `200 ms` to `8 ms` (`WasapiBridge.cs`), raised the capture thread priority to `AboveNormal`, and increased TCP socket buffers to 64 KiB (`LanHost.cs`) to eliminate periodic HDMI/DP loopback stalls.

## [2.0.0] - 2026-12-29

### Added
- **Built-In Native KVM Engine (`CrossDesk/2` Frame `-101`)**: Full standalone mouse and keyboard sharing multiplexed over the existing pinned mutual-TLS 1.2 session (`TCP :24801`), carrying `EnterMac` (`0x01`), `LeaveMac` (`0x02`), `MouseMoveRelative` (`0x03`), `MouseButton` (`0x04`), `MouseWheel` (`0x05`), `KeyEvent` (`0x06`), `ReleaseAll` (`0x07`), and `ClipboardText` (`0x08`) frames up to 256 KiB alongside macOS outbound commands `'R'` (`ReturnToWindows`), `'C'` (`MacClipboardText`), and `'N'` (`SetNativeKvmEnabled`).
- **Windows Raw Input & Unified Low-Level Hook Capture**: Dedicated STA `NativeKvmServer` capturing unclamped relative `WM_INPUT` mouse deltas (4 ms coalescing with immediate flush before click, scroll, and key events), `WH_MOUSE_LL` button and wheel forwarding with silent bottom-right corner parking, and unified `WH_KEYBOARD_LL` PS/2 Set 1 scan code forwarding.
- **macOS Native `CGEvent` Input Injection & PS/2 Set 1 Keycode Map**: Complete 104+ key PS/2 Set 1 (`scanCode`, `extended`) to macOS `CGKeyCode` translation table (`KeyCodeMap`), accurate `flagsChanged` and `CGEventFlags` synchronization for macOS IMEs and shortcuts, multi-click tracking, optional natural scrolling, mouse sensitivity multiplier, and `swapMacCtrlCmd`.
- **True Physical Per-Display Edge Clamping**: macOS tracks cursor coordinates per physical `CGDirectDisplayID` with normalized vertical crossing (`normY`), configurable edge dwell (`switchDelayMs`), and top/bottom corner dead-zones (`switchCornerSize`), so outer display edges (including MacBook's right edge) clamp cleanly instead of warping across Windows.
- **Bidirectional Anti-Echo Clipboard Sync**: Event-driven Windows `AddClipboardFormatListener` (`WM_CLIPBOARDUPDATE`, zero polling) paired with macOS `NSPasteboard` change tracking (350 ms only while connected and enabled) with anti-echo loop suppression for UTF-8 text up to 256 KiB.
- **Anti-Stuck-Key Failsafes & Emergency Escape (`Ctrl+Alt+Home`)**: Reserved local Windows hotkeys (`Ctrl+Alt+Home` force-return to Windows Primary center, `Ctrl+Alt+Delete` / `Win+L` pass-through auto-release), session/suspend/disconnect recovery, and macOS `ReleaseAll` releasing every tracked key and mouse button cleanly.
- **Clean v2 `profile.json` KVM Configuration**: Added `kvm.enabled`, `kvm.clipboardSync`, `kvm.naturalScroll`, `kvm.mouseSensitivity`, `kvm.swapMacCtrlCmd`, `kvm.switchDelayMs`, and `kvm.switchCornerSize` with backward-compatible JSON decoding for v1 profiles.

### Removed
- **Deskflow Runtime & TCP `:24800` Dependency**: Completely removed `deskflow-core` subprocess hosting, Deskflow GUI/config patching, and TCP port `24800`. CrossDesk v2.0 runs as two standalone native applications (`CrossDesk.app` and `CrossDesk.exe`) over `TCP :24801` (mTLS) and `UDP :24802` (LAN discovery).

### Changed
- **Protocol, Brand Diagrams, GitHub Pages Showcase, and Bilingual Documentation**: Updated `protocol/PROTOCOL.md`, `protocol/profile.example.json`, `assets/architecture.svg`, `docs/assets/architecture.svg`, `assets/banner.svg`, `docs/` interactive showcase, `README.md`, and `README.zh-CN.md` for CrossDesk v2.0 standalone native KVM.

## [1.0.2] - 2026-12-29

### Fixed
- **CrossDesk/2 UDP Discovery Interop**: Preserved requester UUID casing in Windows discovery replies (`WireProtocol.TryCreateDiscoveryReply`) and normalized/compared UUID replies case-insensitively on macOS (`LocalLAN.swift`), fixing handshake mismatch between Apple's uppercase `UUID.uuidString` and .NET's lowercase `Guid.ToString("D")`.

## [1.0.1] - 2026-12-29

### Changed
- **Self-Contained Windows Release Binary**: GitHub Release Windows packages (`CrossDesk-v1.0.1-windows-x64.zip`) now ship a single-file self-contained `CrossDesk.exe` so Windows 10/11 users can launch immediately without pre-installing the .NET 8 Desktop Runtime.

## [1.0.0] - 2026-12-29

### Added
- **CrossDesk/2 Protocol**: UDP RFC 1918 LAN discovery (`:24802`), pinned mutual-TLS 1.2 session (`:24801`), 48 kHz 16-bit interleaved stereo PCM framing, compact negative status and volume codes, `-100` JSON hardware capability frames, and `'J'` live `DeskProfile` synchronization.
- **Native macOS App (SwiftUI + AppKit)**: Menu bar utility panel with Light and Dark modes, bilingual English and Simplified Chinese UI, interactive Desk Topology view, CoreGraphics display switching, CoreAudio aggregate split-speaker stereo engine with dB volume-tracking compensation, headless `deskflow-core` hosting, 60 FPS Cursor Radar, and native Hardware Profile Setup Sheet.
- **Native Windows Companion (.NET 8 + Win32/COM)**: Lightweight System Tray application with zero external runtime NuGet dependencies, DDC/CI VCP `0x60` monitor input switching, Win32 display topology management, event-driven WASAPI render loopback audio capture and bidirectional volume sync, global hotkeys (`Ctrl+Alt+M`, `Ctrl+Alt+F`, `Ctrl+Alt+F10`), and high-DPI layered Cursor Radar overlay.
- **Hardware-Agnostic Profile System**: Unified `profile.json` (`schemaVersion: 2`) with live hardware enumeration on both operating systems and dynamic Deskflow vertical overlap geometry calculation.
- **Pairing and Audio Utilities**: Zero-dependency `tools/crossdesk-pair.py` CLI (`init-mac`, `import-server`, `status`, `bundle-gen`), `windows/scripts/pair-windows.ps1`, and pure-stdlib `tools/generate-stereo-check.py` 48 kHz L-to-R stereo test chime generator.
- **CI, Release, and Showcase Site**: Dual-platform GitHub Actions CI (`macos-15`, `windows-latest`, `ubuntu-latest`), automated macOS `.dmg` and Windows portable `.zip` releases, and bilingual interactive GitHub Pages showcase.
