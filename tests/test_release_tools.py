"""Release validation rejects missing apps and mixed architectures."""
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("release_manifest", Path(__file__).resolve().parents[1] / "tools/release_manifest.py")
release = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(release)
NAMES = ("multisuite", "multicad", "multiassembly", "multiphysics",
         "multicam", "multislicer", "laserpcb", "laserart", "multicnc", "multisuite_test_center",
         "makepcb", "makerouter", "routerpcb", "multiproject", "multiarm")


def elf(machine=62, bits=2, flags=0):
    data = bytearray(64)
    data[:6] = b"\x7fELF" + bytes((bits, 1))
    struct.pack_into("<H", data, 18, machine)
    struct.pack_into("<H", data, 16, 2)
    struct.pack_into("<I", data, 36 if bits == 1 else 48, flags)
    return data


def pe(machine=0x8664):
    data = bytearray(256)
    data[:2] = b"MZ"
    struct.pack_into("<I", data, 60, 128)
    data[128:132] = b"PE\0\0"
    struct.pack_into("<H", data, 132, machine)
    return data


class ReleaseChecks(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.app = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def fill(self, suffix, data):
        for name in (NAMES + (("multisuite_tray", "SimuCNC") if suffix == ".exe" else ())):
            (self.app / (name + suffix)).write_bytes(data)
        if suffix == ".exe":
            for dll in ("mcad_occt.dll", "libssl-1_1-x64.dll", "libcrypto-1_1-x64.dll"):
                (self.app / dll).write_bytes(data)

    def test_linux_mixed_architecture_rejected(self):
        self.fill("", elf())
        release.verify_architecture(self.app, "linux", "amd64")
        (self.app / "multicnc").write_bytes(elf(183))
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "linux", "amd64")

    def test_missing_or_nonbinary_app_rejected(self):
        self.fill("", elf())
        (self.app / "multiphysics").write_text("not an executable")
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "linux", "amd64")

    def test_windows_rejects_32bit(self):
        self.fill(".exe", pe())
        release.verify_architecture(self.app, "windows", "amd64")
        (self.app / "multicnc.exe").write_bytes(pe(0x14c))
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "windows", "amd64")

    def test_windows_requires_simucnc(self):
        self.fill(".exe", pe())
        (self.app / "SimuCNC.exe").unlink()
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "windows", "amd64")

    def test_installer_always_selects_simulator(self):
        script = (Path(__file__).resolve().parents[1] /
                  "installer/windows/multisuite.iss").read_text(encoding="utf-8")
        component = next(line for line in script.splitlines()
                         if line.startswith('Name: "tools\\simucnc";'))
        self.assertIn("Types: full compact custom", component)
        self.assertIn("Flags: fixed", component)
        self.assertIn('SimuCNC.exe"; DestDir: "{app}"; Components: tools\\simucnc;', script)

    def test_windows_requires_cad_dll(self):
        self.fill(".exe", pe())
        (self.app / "mcad_occt.dll").unlink()
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "windows", "amd64")

    def test_windows_requires_openssl(self):
        script = (Path(__file__).resolve().parents[1] /
                  "installer/windows/multisuite.iss").read_text(encoding="utf-8")
        for name in ("libssl-1_1-x64.dll", "libcrypto-1_1-x64.dll"):
            self.assertIn(name + '"; DestDir: "{app}"; Components: tools\\multiproject;', script)
            self.fill(".exe", pe())
            release.verify_architecture(self.app, "windows", "amd64")
            (self.app / name).write_bytes(pe(0x14c))
            with self.assertRaises(SystemExit):
                release.verify_architecture(self.app, "windows", "amd64")
            (self.app / name).unlink()
            with self.assertRaises(SystemExit):
                release.verify_architecture(self.app, "windows", "amd64")

    def test_windows_rejects_32bit_cad_dll(self):
        self.fill(".exe", pe())
        (self.app / "mcad_occt.dll").write_bytes(pe(0x14c))
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "windows", "amd64")

    def test_armhf_requires_hard_float(self):
        for flags in (0, 0x05000200, 0x05000600, 0x04000400):
            self.fill("", elf(40, 1, flags))
            with self.assertRaises(SystemExit):
                release.verify_architecture(self.app, "linux", "armhf")

    def test_armhf_executable_without_optional_attributes(self):
        self.fill("", elf(40, 1, 0x05000400))
        with patch.object(release, "command", side_effect=AssertionError("ELF e_flags declares executable ABI")):
            release.verify_architecture(self.app, "linux", "armhf")

    def test_truncated_header_rejected(self):
        self.fill("", elf())
        (self.app / "multicnc").write_bytes(b"\x7fELF")
        with self.assertRaises(SystemExit):
            release.verify_architecture(self.app, "linux", "amd64")

    def test_hash_covers_all_bytes_and_changes_after_tamper(self):
        p = self.app / "payload"
        data = b"payload" * 200000
        p.write_bytes(data)
        digest = release.sha256(p)
        self.assertEqual(digest, hashlib.sha256(data).hexdigest())
        p.write_bytes(data + b"tampered")
        self.assertNotEqual(digest, release.sha256(p))

    def test_four_part_release_version_survives_packaging(self):
        self.fill('.exe', pe())
        (self.app / 'qa-tests.json').write_text(json.dumps({'tests_executed': True, 'tests': []}))
        include = self.app / 'version.iss'
        argv = ['release_manifest', '--app-dir', str(self.app), '--version', '0.19.1.2',
                '--os', 'windows', '--arch', 'amd64', '--version-include', str(include)]
        def command(*args):
            return '' if args[:2] == ('git', 'status') else 'test-metadata'
        with patch('sys.argv', argv), patch.object(release, 'command', side_effect=command), patch.object(release.os, 'chdir'):
            release.main()
        self.assertIn('#define MyBinaryVersion "0.19.1.2"', include.read_text())
        self.assertEqual(json.loads((self.app / 'build-manifest.json').read_text())['version'], '0.19.1.2')

    def test_five_part_release_version_is_rejected(self):
        argv = ['release_manifest', '--app-dir', str(self.app), '--version', '0.19.1.2.3',
                '--os', 'windows', '--arch', 'amd64']
        with patch('sys.argv', argv), self.assertRaises(SystemExit):
            release.main()


if __name__ == "__main__":
    unittest.main()
