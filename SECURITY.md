# Security Policy

## Security Model

CrossDesk is designed as a strictly local-area desktop bridge with a minimal attack surface:

- **No Cloud Relay or Telemetry**: All discovery, control, audio, and KVM traffic stays inside your local RFC 1918 private IPv4 subnet (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).
- **Pinned Mutual-TLS 1.2+**: Every control command and 48 kHz audio stream runs over mutual TLS 1.2+ where both macOS and Windows verify exact byte-for-byte DER leaf certificate matches (`CrossDeskServer.cer` and `CrossDeskClient.cer`) with network trust fetches disabled.
- **Owner-Only Local Credentials**: On macOS, `CrossDeskClient.identity`, `CrossDeskClient.cer`, `CrossDeskServer.cer`, and `profile.json` are stored with `0600` permissions inside a `0700` directory. On Windows, the server private key lives in `Cert:\CurrentUser\My`.
- **Render Loopback Only**: Windows audio forwarding uses WASAPI render loopback (`AUDCLNT_STREAMFLAGS_LOOPBACK`) on output devices only. CrossDesk never requests or opens microphone inputs.
- **No Trust in UDP Discovery**: UDP port `24802` probes only propose a candidate peer IPv4 address on the same subnet. No command or stream is accepted until mutual TLS authentication completes.

## Supported Versions

| Version | Supported |
| --- | --- |
| `1.x` | Yes |

## Reporting a Vulnerability

Please do not open a public GitHub issue for security vulnerabilities.

Instead, report security findings privately through GitHub Security Advisories for this repository:
`https://github.com/Pygmalion03/CrossDesk/security/advisories/new`

Include:
- Affected component (`macos`, `windows`, `protocol`, or `tools/crossdesk-pair.py`)
- Steps to reproduce or proof-of-concept details
- Potential impact and any suggested remediation

We aim to acknowledge reports within 72 hours and publish a coordinated fix once verified.
