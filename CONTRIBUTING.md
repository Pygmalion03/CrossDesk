# Contributing to CrossDesk

Thank you for helping improve CrossDesk. Because CrossDesk coordinates low-level display, audio, KVM, and TLS primitives across both macOS and Windows, please keep contributions clean, hardware-agnostic, and well tested.

## Development Setup

### macOS
- macOS 14+ with Xcode Command Line Tools (Swift 5.9+)
- Run unit tests:
  ```bash
  cd macos && swift test
  ```
- Build the native app bundle:
  ```bash
  cd macos && ./scripts/build-app.sh
  ```

### Windows
- Windows 10/11 with .NET 8 SDK
- Run unit tests:
  ```powershell
  dotnet test windows/CrossDesk.sln -c Release
  ```
- Build the Windows companion:
  ```powershell
  python tools/generate-stereo-check.py --out windows/StereoCheck.wav
  dotnet publish windows/src/CrossDesk.Windows/CrossDesk.Windows.csproj -c Release -r win-x64 --self-contained false
  ```

### Tools and Protocol
- Python 3.10+ (standard library only, no third-party pip packages) and `openssl`
- Run tool tests:
  ```bash
  python3 -m unittest discover -s tools/tests -v
  ```

## Engineering Guidelines

1. **Zero Hardcoded Hardware**: Never hardcode personal monitor models, EDID strings, audio device names, LAN subnets, or home directory paths. All hardware bindings must live in `DeskProfile` (`profile.json`).
2. **Protocol Parity**: Any change to wire frames, status codes, or `profile.json` fields must be updated simultaneously in `protocol/PROTOCOL.md`, `macos/Sources/CrossDeskCore/`, and `windows/src/CrossDesk.Core/`.
3. **Zero Third-Party Runtime Bloat**: Keep `tools/` on the Python standard library, `macos/` on Apple frameworks, and `windows/src/` on the .NET 8 BCL and Win32/COM P/Invoke.
4. **Security First**: Never relax RFC 1918 LAN checks, TLS 1.2 minimum version, mutual leaf certificate pinning, or `0600` credential file permissions. Never commit `.p12`, `.pfx`, `.key`, `.cer`, or `.identity` files.
5. **Bilingual Polish**: Keep user-facing UI strings synchronized between English (`en`) and Simplified Chinese (`zh`).

## Pull Request Checklist

- [ ] `cd macos && swift test` passes (for macOS changes)
- [ ] `dotnet test windows/CrossDesk.sln -c Release` passes (for Windows changes)
- [ ] `python3 -m unittest discover -s tools/tests -v` passes
- [ ] `protocol/PROTOCOL.md` updated if wire framing or `profile.json` schema changed
- [ ] No private paths, credentials, or hardcoded monitor models introduced
