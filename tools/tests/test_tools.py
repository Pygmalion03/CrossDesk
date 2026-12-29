"""Unit tests for CrossDesk pairing, stereo test WAV generator, and profile schema."""

from __future__ import annotations

import json
import os
import stat
import struct
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
PAIR_TOOL = REPO_ROOT / "tools" / "crossdesk-pair.py"
STEREO_TOOL = REPO_ROOT / "tools" / "generate-stereo-check.py"
EXAMPLE_PROFILE = REPO_ROOT / "protocol" / "profile.example.json"


def run_tool(script: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(script), *args],
        capture_output=True,
        text=True,
        check=False,
    )


class TestCrossDeskPairTool(unittest.TestCase):
    def test_init_import_status_lifecycle(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            mac_dir = Path(tmp) / "mac-pairing"
            bundle_dir = Path(tmp) / "server-source"

            # 1. Generate macOS client identity
            res_init = run_tool(PAIR_TOOL, "init-mac", "--out-dir", str(mac_dir), "--json")
            self.assertEqual(res_init.returncode, 0, res_init.stderr)
            init_data = json.loads(res_init.stdout)

            identity_path = mac_dir / "CrossDeskClient.identity"
            client_cer_path = mac_dir / "CrossDeskClient.cer"
            self.assertTrue(identity_path.is_file())
            self.assertTrue(client_cer_path.is_file())

            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(identity_path.stat().st_mode), 0o600)
                self.assertEqual(stat.S_IMODE(client_cer_path.stat().st_mode), 0o600)

            # Verify NativeLink.swift identity format: <passphrase>\n<pkcs12-bytes>
            raw_identity = identity_path.read_bytes()
            parts = raw_identity.split(b"\n", 1)
            self.assertEqual(len(parts), 2)
            passphrase = parts[0].decode("utf-8")
            self.assertTrue(len(passphrase) >= 16)
            self.assertGreater(len(parts[1]), 100)

            # 2. Refuses accidental overwrite without --force
            res_dup = run_tool(PAIR_TOOL, "init-mac", "--out-dir", str(mac_dir))
            self.assertNotEqual(res_dup.returncode, 0)

            # 3. Overwrite works with --force and changes fingerprint
            res_force = run_tool(PAIR_TOOL, "init-mac", "--out-dir", str(mac_dir), "--force", "--json")
            self.assertEqual(res_force.returncode, 0, res_force.stderr)
            force_data = json.loads(res_force.stdout)
            self.assertNotEqual(
                init_data["clientCert"]["sha256"],
                force_data["clientCert"]["sha256"],
            )

            # 4. Status before server cert import is incomplete
            res_status_before = run_tool(PAIR_TOOL, "status", "--out-dir", str(mac_dir), "--json")
            self.assertEqual(res_status_before.returncode, 0, res_status_before.stderr)
            before_data = json.loads(res_status_before.stdout)
            self.assertFalse(before_data["ready"])
            self.assertTrue(before_data["clientIdentity"]["valid"])
            self.assertFalse(before_data["serverCert"]["present"])

            res_strict_before = run_tool(PAIR_TOOL, "status", "--out-dir", str(mac_dir), "--strict")
            self.assertNotEqual(res_strict_before.returncode, 0)

            # 5. Generate a valid server DER cert via bundle-gen
            res_bundle = run_tool(PAIR_TOOL, "bundle-gen", "--out-dir", str(bundle_dir), "--json")
            self.assertEqual(res_bundle.returncode, 0, res_bundle.stderr)
            bundle_data = json.loads(res_bundle.stdout)
            server_cer_src = bundle_dir / "CrossDeskServer.cer"
            self.assertTrue(server_cer_src.is_file())

            # 6. Import Windows server cert
            res_import = run_tool(
                PAIR_TOOL,
                "import-server",
                str(server_cer_src),
                "--out-dir",
                str(mac_dir),
                "--json",
            )
            self.assertEqual(res_import.returncode, 0, res_import.stderr)
            import_data = json.loads(res_import.stdout)
            self.assertEqual(
                import_data["serverCert"]["sha256"],
                bundle_data["serverCert"]["sha256"],
            )
            self.assertTrue(import_data["serverCert"]["notAfter"])

            installed_server = mac_dir / "CrossDeskServer.cer"
            self.assertTrue(installed_server.is_file())
            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(installed_server.stat().st_mode), 0o600)

            # 7. Status is now READY with matching fingerprints
            res_status_after = run_tool(
                PAIR_TOOL, "status", "--out-dir", str(mac_dir), "--strict", "--json"
            )
            self.assertEqual(res_status_after.returncode, 0, res_status_after.stderr)
            after_data = json.loads(res_status_after.stdout)
            self.assertTrue(after_data["ready"])
            self.assertEqual(after_data["warnings"], [])
            self.assertEqual(
                after_data["clientIdentity"]["cert"]["sha256"],
                force_data["clientCert"]["sha256"],
            )
            self.assertEqual(
                after_data["serverCert"]["cert"]["sha256"],
                bundle_data["serverCert"]["sha256"],
            )

            # 8. Lax file permissions trigger warning and fail --strict
            if os.name != "nt":
                os.chmod(identity_path, 0o644)
                res_lax = run_tool(
                    PAIR_TOOL, "status", "--out-dir", str(mac_dir), "--strict", "--json"
                )
                self.assertNotEqual(res_lax.returncode, 0)
                lax_data = json.loads(res_lax.stdout)
                self.assertTrue(any("0644" in w for w in lax_data["warnings"]))

    def test_import_server_rejects_corrupt_and_pem(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "out"
            bad_file = Path(tmp) / "corrupt.cer"
            bad_file.write_bytes(b"not-a-der-certificate")
            res_bad = run_tool(PAIR_TOOL, "import-server", str(bad_file), "--out-dir", str(out_dir))
            self.assertNotEqual(res_bad.returncode, 0)

            pem_file = Path(tmp) / "pem.cer"
            pem_file.write_text("-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n", encoding="utf-8")
            res_pem = run_tool(PAIR_TOOL, "import-server", str(pem_file), "--out-dir", str(out_dir))
            self.assertNotEqual(res_pem.returncode, 0)
            self.assertIn("DER", res_pem.stderr)

    def test_bundle_gen_outputs_complete_verified_pair(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bundle_dir = Path(tmp) / "bundle"
            res = run_tool(PAIR_TOOL, "bundle-gen", "--out-dir", str(bundle_dir), "--json")
            self.assertEqual(res.returncode, 0, res.stderr)
            data = json.loads(res.stdout)

            expected_files = [
                "CrossDeskClient.identity",
                "CrossDeskClient.cer",
                "CrossDeskServer.cer",
                "CrossDeskServer.pfx",
                "CrossDeskServer.pass",
            ]
            for name in expected_files:
                path = bundle_dir / name
                self.assertTrue(path.is_file(), f"Missing {name}")
                if os.name != "nt":
                    self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600, f"Mode mismatch on {name}")

            # Client and server certs must be distinct identities
            self.assertNotEqual(data["clientCert"]["sha256"], data["serverCert"]["sha256"])

            # Verify CrossDeskServer.pfx decrypts with CrossDeskServer.pass and matches CrossDeskServer.cer
            server_pass = (bundle_dir / "CrossDeskServer.pass").read_text(encoding="utf-8").strip()
            self.assertTrue(len(server_pass) >= 16)
            env = dict(os.environ, CROSSDESK_P12_PASS=server_pass)
            openssl_bin = os.environ.get("CROSSDESK_OPENSSL") or "openssl"
            pem = subprocess.run(
                [openssl_bin, "pkcs12", "-nokeys", "-passin", "env:CROSSDESK_P12_PASS"],
                input=(bundle_dir / "CrossDeskServer.pfx").read_bytes(),
                env=env,
                capture_output=True,
                check=True,
            ).stdout
            der = subprocess.run(
                [openssl_bin, "x509", "-outform", "der"],
                input=pem,
                capture_output=True,
                check=True,
            ).stdout
            self.assertEqual(der, (bundle_dir / "CrossDeskServer.cer").read_bytes())

            # Running status directly on the bundle directory must pass strictly
            res_status = run_tool(PAIR_TOOL, "status", "--out-dir", str(bundle_dir), "--strict", "--json")
            self.assertEqual(res_status.returncode, 0, res_status.stderr)
            status_data = json.loads(res_status.stdout)
            self.assertTrue(status_data["ready"])

            # Refuses overwrite without --force
            res_dup = run_tool(PAIR_TOOL, "bundle-gen", "--out-dir", str(bundle_dir))
            self.assertNotEqual(res_dup.returncode, 0)


class TestGenerateStereoCheck(unittest.TestCase):
    def test_wav_format_and_channel_isolation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            wav_path = Path(tmp) / "nested" / "StereoCheck.wav"
            res = run_tool(STEREO_TOOL, "--out", str(wav_path))
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertTrue(wav_path.is_file())

            with wave.open(str(wav_path), "rb") as wf:
                self.assertEqual(wf.getframerate(), 48_000)
                self.assertEqual(wf.getnchannels(), 2)
                self.assertEqual(wf.getsampwidth(), 2)
                n_frames = wf.getnframes()
                duration = n_frames / wf.getframerate()
                self.assertGreaterEqual(duration, 1.30)
                self.assertLessEqual(duration, 1.50)
                raw = wf.readframes(n_frames)

            samples = list(struct.iter_unpack("<hh", raw))
            self.assertEqual(len(samples), n_frames)

            # First half (0.00s .. 0.65s): Left active, Right strictly silent
            first_end = int(0.65 * 48_000)
            left_peak_1 = max(abs(l) for l, _ in samples[:first_end])
            right_peak_1 = max(abs(r) for _, r in samples[:first_end])
            self.assertGreater(left_peak_1, 8000)
            self.assertEqual(right_peak_1, 0)

            # Middle gap (0.65s .. 0.74s): both channels strictly silent
            gap_start = int(0.65 * 48_000)
            gap_end = int(0.74 * 48_000)
            gap_peak = max(max(abs(l), abs(r)) for l, r in samples[gap_start:gap_end])
            self.assertEqual(gap_peak, 0)

            # Second half (0.75s .. end): Left strictly silent, Right active
            second_start = int(0.75 * 48_000)
            left_peak_2 = max(abs(l) for l, _ in samples[second_start:])
            right_peak_2 = max(abs(r) for _, r in samples[second_start:])
            self.assertEqual(left_peak_2, 0)
            self.assertGreater(right_peak_2, 8000)

            # Headroom check (no full-scale clipping)
            overall_peak = max(left_peak_1, right_peak_2)
            self.assertLess(overall_peak, 32767)


class TestExampleProfile(unittest.TestCase):
    def test_profile_example_schema(self) -> None:
        data = json.loads(EXAMPLE_PROFILE.read_text(encoding="utf-8"))
        self.assertEqual(data["schemaVersion"], 2)
        for section in ("network", "displays", "audio", "kvm"):
            self.assertIn(section, data)
        self.assertEqual(data["network"]["controlPort"], 24801)
        self.assertEqual(data["network"]["discoveryPort"], 24802)
        self.assertNotIn("deskflowPort", data["network"])
        kvm = data["kvm"]
        self.assertTrue(kvm["enabled"])
        self.assertTrue(kvm["clipboardSync"])
        self.assertIn("naturalScroll", kvm)
        self.assertGreater(kvm["mouseSensitivity"], 0)
        self.assertGreaterEqual(kvm["switchDelayMs"], 0)
        self.assertGreaterEqual(kvm["switchCornerSize"], 0)
        shared = data["displays"]["sharedMonitor"]
        self.assertIn(shared["positionInDualMode"], ("left", "right"))
        self.assertGreaterEqual(shared["ddcMacInputCode"], 0)
        self.assertLessEqual(shared["ddcMacInputCode"], 255)
        self.assertGreaterEqual(shared["ddcWindowsInputCode"], 0)
        self.assertLessEqual(shared["ddcWindowsInputCode"], 255)


if __name__ == "__main__":
    unittest.main()
