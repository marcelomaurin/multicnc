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
         "makepcb", "makerouter", "routeart", "routerpcb", "multiproject", "multiarm", "multiarmc", "multiscan3d")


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

    def test_routeart_and_multiarmc_are_required(self):
        for tool in ("routeart", "multiarmc"):
            self.fill("", elf())
            (self.app / tool).unlink()
            with self.assertRaises(SystemExit):
                release.verify_architecture(self.app, "linux", "amd64")
            self.fill(".exe", pe())
            (self.app / (tool + ".exe")).unlink()
            with self.assertRaises(SystemExit):
                release.verify_architecture(self.app, "windows", "amd64")

    def test_failed_qa_test_blocks_manifest_generation(self):
        self.fill('.exe', pe())
        qa_payload = {
            'tests_executed': True,
            'tests': [
                {'source': 'a.lpr', 'status': 'passed'},
                {'source': 'b.lpr', 'status': 'failed'},
            ],
        }
        (self.app / 'qa-tests.json').write_text(json.dumps(qa_payload), encoding='utf-8')
        argv = ['release_manifest', '--app-dir', str(self.app), '--version', '0.29',
                '--os', 'windows', '--arch', 'amd64']
        def command(*args):
            return '' if args[:2] == ('git', 'status') else 'test-metadata'
        with patch('sys.argv', argv), patch.object(release, 'command', side_effect=command), patch.object(release.os, 'chdir'):
            with self.assertRaises(SystemExit):
                release.main()
        self.assertFalse((self.app / 'build-manifest.json').exists())

    def test_unexecuted_tests_rejected_without_opt_in_and_accepted_with_flag(self):
        self.fill('', elf())
        qa_payload = {
            'tests_executed': False,
            'tests': [
                {'source': 'a.lpr', 'status': 'not-run'},
                {'source': 'b.lpr', 'status': 'skipped'},
            ],
        }
        (self.app / 'qa-tests.json').write_text(json.dumps(qa_payload), encoding='utf-8')
        base_argv = ['release_manifest', '--app-dir', str(self.app), '--version', '0.29',
                     '--os', 'linux', '--arch', 'amd64']
        def command(*args):
            return '' if args[:2] == ('git', 'status') else 'test-metadata'
        with patch('sys.argv', base_argv), patch.object(release, 'command', side_effect=command), patch.object(release.os, 'chdir'):
            with self.assertRaises(SystemExit):
                release.main()
        with patch('sys.argv', base_argv + ['--allow-unexecuted-tests']), patch.object(release, 'command', side_effect=command), patch.object(release.os, 'chdir'):
            release.main()
        manifest = json.loads((self.app / 'build-manifest.json').read_text(encoding='utf-8'))
        self.assertEqual(manifest['console_tests_passed'], 0)
        self.assertEqual(manifest['console_tests_failed'], 0)
        self.assertEqual(manifest['console_tests_skipped'], 1)
        self.assertEqual(manifest['console_tests_not_run'], 1)



SPEC = importlib.util.spec_from_file_location("fetch_mnote2", Path(__file__).resolve().parents[1] / "installer/windows/fetch_mnote2.py")
mnote2 = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(mnote2)


class MNote2Checks(unittest.TestCase):
    """O que vai do MNote2 para o instalador, com um repositorio de mentira."""
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.source, self.dest = Path(self.temp.name) / "s", Path(self.temp.name) / "d"
        for pattern, _ in mnote2.FILES:
            self.put(pattern.replace("*", "x"), b"x")
        for tree in mnote2.TREES:
            self.put(tree + "/sub/arquivo.dll", b"x")
        self.put("src/MNote2.exe", pe(0x14C))
        self.put("src/mnote_version.pas", b"MNOTE_APP_VERSION = '9.87';")
        self.put("libs/oracle/win32/oci.dll", b"x")

    def tearDown(self):
        self.temp.cleanup()

    def put(self, name, data):
        (self.source / name).parent.mkdir(parents=True, exist_ok=True)
        (self.source / name).write_bytes(data)

    def test_version_commit_and_hashes_are_recorded(self):
        info = mnote2.stage(self.source, self.dest, "abc", "2026-12-28")
        saved = json.loads((self.dest / "mnote2-versao.json").read_text(encoding="utf-8"))
        self.assertEqual((saved["version"], saved["commit"]), ("9.87", "abc"))
        self.assertEqual({f["path"]: f["sha256"] for f in info["files"]}["MNote2.exe"], hashlib.sha256(pe(0x14C)).hexdigest())
        self.assertTrue((self.dest / "libmysql.dll").is_file())
        self.assertFalse((self.dest / "libs/oracle").exists())

    def test_missing_file_or_wrong_executable_stops_the_build(self):
        self.put("src/MNote2.exe", b"version https://git-lfs.github.com/spec/v1")
        with self.assertRaises(SystemExit):
            mnote2.stage(self.source, self.dest, "abc", "")
        self.put("src/MNote2.exe", pe(0x14C))
        (self.source / "libs/sqlite/win32/sqlite3.dll").unlink()
        with self.assertRaises(SystemExit):
            mnote2.stage(self.source, self.dest, "abc", "")

    def test_foreign_folder_is_never_erased(self):
        self.dest.mkdir()
        (self.dest / "meu.txt").write_text("x")
        with patch("sys.argv", ["fetch", "--dest", str(self.dest)]), self.assertRaises(SystemExit):
            mnote2.main()
        self.assertTrue((self.dest / "meu.txt").is_file())

    def test_lfs_mismatch_fails_instead_of_warning(self):
        self.put("bin/MNote2.exe", b"version https://git-lfs.github.com/spec/v1\noid sha256:" + b"0" * 64 + b"\nsize 10\n")
        with self.assertRaises(SystemExit):
            mnote2.stage(self.source, self.dest, "abc", "2026-12-28")

    def test_sha256_pin_mismatch_fails(self):
        with self.assertRaises(SystemExit):
            mnote2.stage(self.source, self.dest, "abc", "2026-12-28", expected_sha256="f" * 64)


if __name__ == "__main__":
    unittest.main()
