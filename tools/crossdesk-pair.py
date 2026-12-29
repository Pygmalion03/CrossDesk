#!/usr/bin/env python3
"""CrossDesk mutual-TLS 1.2 certificate pairing utility.

Zero external Python dependencies: uses only the Python standard library and
the system `openssl` executable (compatible with macOS LibreSSL and OpenSSL 3/4).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

CLIENT_IDENTITY_NAME = "CrossDeskClient.identity"
CLIENT_CERT_NAME = "CrossDeskClient.cer"
SERVER_CERT_NAME = "CrossDeskServer.cer"
SERVER_PFX_NAME = "CrossDeskServer.pfx"
SERVER_PASS_NAME = "CrossDeskServer.pass"

DEFAULT_DAYS = 3650
PASS_ENV_KEY = "CROSSDESK_P12_PASS"


class PairError(RuntimeError):
    """Raised when pairing inputs, certificates, or openssl invocations fail."""


def default_pairing_dir() -> Path:
    env_dir = os.environ.get("CROSSDESK_PAIRING_DIR", "").strip()
    if env_dir:
        return Path(env_dir).expanduser()
    return Path.home() / "Library" / "Application Support" / "CrossDesk" / "Pairing"


def find_openssl() -> str:
    env_bin = os.environ.get("CROSSDESK_OPENSSL", "").strip()
    if env_bin:
        if os.path.isfile(env_bin) and os.access(env_bin, os.X_OK):
            return env_bin
        raise PairError(f"CROSSDESK_OPENSSL is not executable: {env_bin}")

    found = shutil.which("openssl")
    if found:
        return found
    if os.path.isfile("/usr/bin/openssl") and os.access("/usr/bin/openssl", os.X_OK):
        return "/usr/bin/openssl"
    raise PairError("Could not find 'openssl' in PATH or /usr/bin/openssl.")


def run_openssl(
    openssl_bin: str,
    args: list[str],
    *,
    input_bytes: bytes | None = None,
    extra_env: dict[str, str] | None = None,
) -> bytes:
    env = os.environ.copy()
    if extra_env:
        env.update(extra_env)
    proc = subprocess.run(
        [openssl_bin, *args],
        input=input_bytes,
        env=env,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise PairError(f"openssl {' '.join(args[:2])} failed: {err or f'exit {proc.returncode}'}")
    return proc.stdout


def ensure_private_dir(path: Path) -> Path:
    path = path.expanduser()
    path.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(path, 0o700)
    except OSError:
        pass
    return path


def write_private_file(path: Path, data: bytes, mode: int = 0o600) -> None:
    parent = ensure_private_dir(path.parent)
    tmp_name = f".{path.name}.{os.getpid()}.{secrets.token_hex(6)}.tmp"
    tmp_path = parent / tmp_name
    fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
        os.chmod(path, mode)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def sha256_colon(data: bytes) -> str:
    digest = hashlib.sha256(data).digest()
    return ":".join(f"{b:02X}" for b in digest)


def inspect_der_cert(openssl_bin: str, der_bytes: bytes) -> dict[str, str]:
    if not der_bytes:
        raise PairError("Certificate data is empty.")
    if der_bytes.lstrip().startswith(b"-----BEGIN"):
        raise PairError("Expected binary DER X.509 certificate (.cer), received PEM text.")

    out = run_openssl(
        openssl_bin,
        ["x509", "-inform", "der", "-noout", "-subject", "-dates", "-serial"],
        input_bytes=der_bytes,
    ).decode("utf-8", errors="replace")

    info: dict[str, str] = {
        "sha256": sha256_colon(der_bytes),
        "subject": "",
        "notBefore": "",
        "notAfter": "",
        "serial": "",
    }
    for raw_line in out.splitlines():
        line = raw_line.strip()
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        key_l = key.strip().lower()
        val = value.strip()
        if key_l == "subject":
            info["subject"] = val
        elif key_l == "notbefore":
            info["notBefore"] = val
        elif key_l == "notafter":
            info["notAfter"] = val
        elif key_l == "serial":
            info["serial"] = val
    return info


def generate_self_signed_p12(
    openssl_bin: str,
    common_name: str,
    days: int,
    passphrase: str,
) -> tuple[bytes, bytes]:
    if days < 1 or days > 36500:
        raise PairError(f"Certificate validity days must be between 1 and 36500 (got {days}).")
    if not passphrase or "\n" in passphrase or "\r" in passphrase:
        raise PairError("PKCS#12 passphrase must be a non-empty single-line string.")

    with tempfile.TemporaryDirectory(prefix="crossdesk-pair-") as tmp_dir:
        try:
            os.chmod(tmp_dir, 0o700)
        except OSError:
            pass
        key_path = Path(tmp_dir) / "private.key"
        pem_cert = run_openssl(
            openssl_bin,
            [
                "req",
                "-new",
                "-x509",
                "-newkey",
                "rsa:2048",
                "-nodes",
                "-sha256",
                "-days",
                str(days),
                "-subj",
                f"/CN={common_name}",
                "-keyout",
                str(key_path),
            ],
        )
        der_cert = run_openssl(
            openssl_bin,
            ["x509", "-outform", "der"],
            input_bytes=pem_cert,
        )
        p12_bytes = run_openssl(
            openssl_bin,
            [
                "pkcs12",
                "-export",
                "-inkey",
                str(key_path),
                "-passout",
                f"env:{PASS_ENV_KEY}",
            ],
            input_bytes=pem_cert,
            extra_env={PASS_ENV_KEY: passphrase},
        )
        return der_cert, p12_bytes


def extract_der_from_p12(openssl_bin: str, p12_bytes: bytes, passphrase: str) -> bytes:
    pem_out = run_openssl(
        openssl_bin,
        ["pkcs12", "-nokeys", "-passin", f"env:{PASS_ENV_KEY}"],
        input_bytes=p12_bytes,
        extra_env={PASS_ENV_KEY: passphrase},
    )
    return run_openssl(
        openssl_bin,
        ["x509", "-outform", "der"],
        input_bytes=pem_out,
    )


def parse_identity_bytes(raw: bytes) -> tuple[str, bytes]:
    parts = raw.split(b"\n", 1)
    if len(parts) != 2:
        raise PairError("Identity file is malformed: expected '<passphrase>\\n<pkcs12-bytes>'.")
    try:
        passphrase = parts[0].decode("utf-8")
    except UnicodeDecodeError as exc:
        raise PairError("Identity passphrase header is not valid UTF-8.") from exc
    if not passphrase or "\r" in passphrase:
        raise PairError("Identity passphrase header must be non-empty.")
    if not parts[1]:
        raise PairError("Identity PKCS#12 payload is empty.")
    return passphrase, parts[1]


def file_mode_octal(path: Path) -> str:
    return f"{stat.S_IMODE(path.stat().st_mode):04o}"


def is_private_mode(path: Path) -> bool:
    if os.name == "nt":
        return True
    return (stat.S_IMODE(path.stat().st_mode) & 0o077) == 0


def emit_output(payload: dict[str, Any], as_json: bool, text_lines: list[str]) -> None:
    if as_json:
        print(json.dumps(payload, indent=2))
    else:
        print("\n".join(text_lines))


def cmd_init_mac(args: argparse.Namespace, openssl_bin: str) -> int:
    out_dir = ensure_private_dir(Path(args.out_dir) if args.out_dir else default_pairing_dir())
    identity_path = out_dir / CLIENT_IDENTITY_NAME
    cert_path = out_dir / CLIENT_CERT_NAME

    if (identity_path.exists() or cert_path.exists()) and not args.force:
        raise PairError(
            f"Client identity already exists in {out_dir}. Pass --force to regenerate."
        )

    passphrase = secrets.token_urlsafe(32)
    der_cert, p12_bytes = generate_self_signed_p12(
        openssl_bin,
        common_name="CrossDesk Client",
        days=args.days,
        passphrase=passphrase,
    )
    identity_blob = passphrase.encode("utf-8") + b"\n" + p12_bytes

    write_private_file(identity_path, identity_blob, 0o600)
    write_private_file(cert_path, der_cert, 0o600)

    info = inspect_der_cert(openssl_bin, der_cert)
    payload = {
        "command": "init-mac",
        "pairingDir": str(out_dir),
        "identityPath": str(identity_path),
        "clientCertPath": str(cert_path),
        "clientCert": info,
    }
    lines = [
        "CrossDesk macOS client identity created.",
        f"  Pairing folder : {out_dir}",
        f"  Client identity: {identity_path} (mode {file_mode_octal(identity_path)})",
        f"  Client cert    : {cert_path} (mode {file_mode_octal(cert_path)})",
        f"  Subject        : {info['subject']}",
        f"  Valid until    : {info['notAfter']}",
        f"  SHA-256        : {info['sha256']}",
        "",
        "Next steps:",
        f"  1. Copy {CLIENT_CERT_NAME} to Windows: %LOCALAPPDATA%\\CrossDesk\\Pairing\\{CLIENT_CERT_NAME}",
        "  2. Run windows\\scripts\\pair-windows.ps1 on Windows to export CrossDeskServer.cer.",
        f"  3. Import CrossDeskServer.cer on macOS: crossdesk-pair.py import-server <path/to/{SERVER_CERT_NAME}>",
    ]
    emit_output(payload, args.json, lines)
    return 0


def cmd_import_server(args: argparse.Namespace, openssl_bin: str) -> int:
    src_path = Path(args.cert).expanduser()
    if not src_path.is_file():
        raise PairError(f"Server certificate file not found: {src_path}")

    der_bytes = src_path.read_bytes()
    info = inspect_der_cert(openssl_bin, der_bytes)

    out_dir = ensure_private_dir(Path(args.out_dir) if args.out_dir else default_pairing_dir())
    dest_path = out_dir / SERVER_CERT_NAME
    write_private_file(dest_path, der_bytes, 0o600)

    payload = {
        "command": "import-server",
        "pairingDir": str(out_dir),
        "serverCertPath": str(dest_path),
        "serverCert": info,
    }
    lines = [
        "CrossDesk Windows server certificate installed.",
        f"  Installed path : {dest_path} (mode {file_mode_octal(dest_path)})",
        f"  Subject        : {info['subject']}",
        f"  Valid from     : {info['notBefore']}",
        f"  Valid until    : {info['notAfter']}",
        f"  SHA-256        : {info['sha256']}",
        "",
        "Verify that this SHA-256 fingerprint matches the output of pair-windows.ps1 on Windows.",
    ]
    emit_output(payload, args.json, lines)
    return 0


def cmd_status(args: argparse.Namespace, openssl_bin: str) -> int:
    out_dir = Path(args.out_dir).expanduser() if args.out_dir else default_pairing_dir()
    identity_path = out_dir / CLIENT_IDENTITY_NAME
    client_cert_path = out_dir / CLIENT_CERT_NAME
    server_cert_path = out_dir / SERVER_CERT_NAME

    warnings: list[str] = []
    client_identity_info: dict[str, Any] = {"present": identity_path.is_file(), "valid": False}
    client_cert_info: dict[str, Any] = {"present": client_cert_path.is_file(), "valid": False}
    server_cert_info: dict[str, Any] = {"present": server_cert_path.is_file(), "valid": False}

    if identity_path.is_file():
        client_identity_info["mode"] = file_mode_octal(identity_path)
        if not is_private_mode(identity_path):
            warnings.append(f"{CLIENT_IDENTITY_NAME} permissions are {client_identity_info['mode']}; expected 0600.")
        try:
            passphrase, p12_bytes = parse_identity_bytes(identity_path.read_bytes())
            id_der = extract_der_from_p12(openssl_bin, p12_bytes, passphrase)
            client_identity_info["valid"] = True
            client_identity_info["cert"] = inspect_der_cert(openssl_bin, id_der)
        except PairError as exc:
            client_identity_info["error"] = str(exc)

    if client_cert_path.is_file():
        client_cert_info["mode"] = file_mode_octal(client_cert_path)
        if not is_private_mode(client_cert_path):
            warnings.append(f"{CLIENT_CERT_NAME} permissions are {client_cert_info['mode']}; expected 0600.")
        try:
            client_cert_info["cert"] = inspect_der_cert(openssl_bin, client_cert_path.read_bytes())
            client_cert_info["valid"] = True
        except PairError as exc:
            client_cert_info["error"] = str(exc)

    if client_identity_info.get("valid") and client_cert_info.get("valid"):
        id_fp = client_identity_info["cert"]["sha256"]
        cer_fp = client_cert_info["cert"]["sha256"]
        if id_fp != cer_fp:
            warnings.append(
                f"{CLIENT_CERT_NAME} fingerprint does not match {CLIENT_IDENTITY_NAME}."
            )

    if server_cert_path.is_file():
        server_cert_info["mode"] = file_mode_octal(server_cert_path)
        if not is_private_mode(server_cert_path):
            warnings.append(f"{SERVER_CERT_NAME} permissions are {server_cert_info['mode']}; expected 0600.")
        try:
            server_cert_info["cert"] = inspect_der_cert(openssl_bin, server_cert_path.read_bytes())
            server_cert_info["valid"] = True
        except PairError as exc:
            server_cert_info["error"] = str(exc)

    cert_match_ok = (
        not client_cert_info["present"]
        or (
            client_identity_info["valid"]
            and client_cert_info["valid"]
            and client_identity_info["cert"]["sha256"] == client_cert_info["cert"]["sha256"]
        )
    )
    ready = bool(client_identity_info["valid"] and server_cert_info["valid"] and cert_match_ok)

    payload = {
        "command": "status",
        "pairingDir": str(out_dir),
        "ready": ready,
        "clientIdentity": client_identity_info,
        "clientCert": client_cert_info,
        "serverCert": server_cert_info,
        "warnings": warnings,
    }

    lines = [
        f"CrossDesk pairing status: {'READY' if ready else 'INCOMPLETE'}",
        f"  Pairing folder : {out_dir}",
    ]
    if client_identity_info["valid"]:
        cert = client_identity_info["cert"]
        lines.append(
            f"  Client identity: OK (mode {client_identity_info['mode']}, expires {cert['notAfter']})"
        )
        lines.append(f"    SHA-256      : {cert['sha256']}")
    elif client_identity_info["present"]:
        lines.append(f"  Client identity: INVALID ({client_identity_info.get('error', 'unknown error')})")
    else:
        lines.append(f"  Client identity: MISSING ({CLIENT_IDENTITY_NAME})")

    if server_cert_info["valid"]:
        cert = server_cert_info["cert"]
        lines.append(
            f"  Server cert    : OK (mode {server_cert_info['mode']}, expires {cert['notAfter']})"
        )
        lines.append(f"    SHA-256      : {cert['sha256']}")
    elif server_cert_info["present"]:
        lines.append(f"  Server cert    : INVALID ({server_cert_info.get('error', 'unknown error')})")
    else:
        lines.append(f"  Server cert    : MISSING ({SERVER_CERT_NAME})")

    for warn in warnings:
        lines.append(f"  Warning        : {warn}")

    emit_output(payload, args.json, lines)
    if args.strict and (not ready or warnings):
        return 1
    return 0


def cmd_bundle_gen(args: argparse.Namespace, openssl_bin: str) -> int:
    out_dir = ensure_private_dir(
        Path(args.out_dir) if args.out_dir else Path.cwd() / "crossdesk-pairing-bundle"
    )
    targets = [
        out_dir / CLIENT_IDENTITY_NAME,
        out_dir / CLIENT_CERT_NAME,
        out_dir / SERVER_CERT_NAME,
        out_dir / SERVER_PFX_NAME,
        out_dir / SERVER_PASS_NAME,
    ]
    existing = [p.name for p in targets if p.exists()]
    if existing and not args.force:
        raise PairError(
            f"Bundle output already contains {', '.join(existing)} in {out_dir}. Pass --force to overwrite."
        )

    client_pass = secrets.token_urlsafe(32)
    client_der, client_p12 = generate_self_signed_p12(
        openssl_bin,
        common_name="CrossDesk Client",
        days=args.days,
        passphrase=client_pass,
    )
    client_identity = client_pass.encode("utf-8") + b"\n" + client_p12

    server_pass = secrets.token_urlsafe(24)
    server_der, server_pfx = generate_self_signed_p12(
        openssl_bin,
        common_name="CrossDesk Server",
        days=args.days,
        passphrase=server_pass,
    )

    write_private_file(out_dir / CLIENT_IDENTITY_NAME, client_identity, 0o600)
    write_private_file(out_dir / CLIENT_CERT_NAME, client_der, 0o600)
    write_private_file(out_dir / SERVER_CERT_NAME, server_der, 0o600)
    write_private_file(out_dir / SERVER_PFX_NAME, server_pfx, 0o600)
    write_private_file(out_dir / SERVER_PASS_NAME, (server_pass + "\n").encode("utf-8"), 0o600)

    client_info = inspect_der_cert(openssl_bin, client_der)
    server_info = inspect_der_cert(openssl_bin, server_der)

    payload = {
        "command": "bundle-gen",
        "outDir": str(out_dir),
        "files": {
            "clientIdentity": str(out_dir / CLIENT_IDENTITY_NAME),
            "clientCert": str(out_dir / CLIENT_CERT_NAME),
            "serverCert": str(out_dir / SERVER_CERT_NAME),
            "serverPfx": str(out_dir / SERVER_PFX_NAME),
            "serverPass": str(out_dir / SERVER_PASS_NAME),
        },
        "clientCert": client_info,
        "serverCert": server_info,
    }
    lines = [
        "CrossDesk offline mutual-TLS pairing bundle generated.",
        f"  Output folder  : {out_dir}",
        f"  Client SHA-256 : {client_info['sha256']} (expires {client_info['notAfter']})",
        f"  Server SHA-256 : {server_info['sha256']} (expires {server_info['notAfter']})",
        "",
        "macOS installation (~/Library/Application Support/CrossDesk/Pairing/):",
        f"  Copy {CLIENT_IDENTITY_NAME}, {CLIENT_CERT_NAME}, and {SERVER_CERT_NAME} (keep mode 0600).",
        "",
        "Windows installation (%LOCALAPPDATA%\\CrossDesk\\Pairing\\):",
        f"  1. Copy {CLIENT_CERT_NAME} and {SERVER_CERT_NAME} to %LOCALAPPDATA%\\CrossDesk\\Pairing\\.",
        f"  2. Import {SERVER_PFX_NAME} into Cert:\\CurrentUser\\My using the passphrase in {SERVER_PASS_NAME},",
        f"     then delete {SERVER_PFX_NAME} and {SERVER_PASS_NAME} from transfer media.",
    ]
    emit_output(payload, args.json, lines)
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="crossdesk-pair.py",
        description="Manage CrossDesk mutual-TLS 1.2 pairing identities and pinned certificates.",
    )
    sub = parser.add_subparsers(dest="subcommand", required=True)

    p_init = sub.add_parser(
        "init-mac",
        help="Generate RSA-2048 macOS client identity and DER public certificate.",
    )
    p_init.add_argument("--out-dir", help="Target pairing directory (default: macOS CrossDesk Pairing dir).")
    p_init.add_argument("--days", type=int, default=DEFAULT_DAYS, help="Certificate validity in days.")
    p_init.add_argument("--force", action="store_true", help="Overwrite existing client identity.")
    p_init.add_argument("--json", action="store_true", help="Emit JSON output.")

    p_import = sub.add_parser(
        "import-server",
        help="Validate and install Windows CrossDeskServer.cer (DER X.509).",
    )
    p_import.add_argument("cert", help="Path to CrossDeskServer.cer exported from Windows.")
    p_import.add_argument("--out-dir", help="Target pairing directory (default: macOS CrossDesk Pairing dir).")
    p_import.add_argument("--json", action="store_true", help="Emit JSON output.")

    p_status = sub.add_parser(
        "status",
        help="Inspect pairing readiness, permissions, expiry dates, and SHA-256 fingerprints.",
    )
    p_status.add_argument("--out-dir", help="Target pairing directory (default: macOS CrossDesk Pairing dir).")
    p_status.add_argument("--strict", action="store_true", help="Exit non-zero if incomplete or warnings exist.")
    p_status.add_argument("--json", action="store_true", help="Emit JSON output.")

    p_bundle = sub.add_parser(
        "bundle-gen",
        help="Generate a complete offline self-signed client + server pairing bundle.",
    )
    p_bundle.add_argument("--out-dir", help="Output directory for generated bundle files.")
    p_bundle.add_argument("--days", type=int, default=DEFAULT_DAYS, help="Certificate validity in days.")
    p_bundle.add_argument("--force", action="store_true", help="Overwrite existing bundle files.")
    p_bundle.add_argument("--json", action="store_true", help="Emit JSON output.")

    return parser


def main(argv: list[str] | None = None) -> int:
    os.umask(0o077)
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        openssl_bin = find_openssl()
        if args.subcommand == "init-mac":
            return cmd_init_mac(args, openssl_bin)
        if args.subcommand == "import-server":
            return cmd_import_server(args, openssl_bin)
        if args.subcommand == "status":
            return cmd_status(args, openssl_bin)
        if args.subcommand == "bundle-gen":
            return cmd_bundle_gen(args, openssl_bin)
        raise PairError(f"Unknown subcommand: {args.subcommand}")
    except PairError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
