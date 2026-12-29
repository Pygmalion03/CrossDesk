# Changelog

All notable changes to CrossDesk will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
