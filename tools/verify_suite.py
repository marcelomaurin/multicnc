#!/usr/bin/env python3
"""Build/run suite tests with the same paths on Windows, Linux and CI.

Console binaries can be staged beside the apps for the installed Test Center.
A cross build records 'not-run' explicitly; it never reports tests as passed.
"""
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MODULES = [".", "multisuite", "multiphysics", "multicam",
           "laserpcb", "multislicer", "multiassembly", "multicad", "laserart", "routerart", "makepcb", "makerouter", "routerpcb", "multiproject", "multiarm", "multiscan3d"]


# testes de console mais demorados (segundos)
SLOW_TESTS = {"test_multicad": 600, "test_model_script": 600, "test_board_faults": 90, "test_resin_export": 180, "test_makerouter": 120, "test_cfd": 240, "test_bending": 120, "test_samples": 120, "test_studydoc": 120,
              "test_fem_benchmarks": 180, "test_solidshape": 240, "test_support": 180, "test_large_program": 180, "test_multiarm_pascal": 90, "test_multiarm_vision": 90, "test_multiscan_surface": 240, "test_multiscan_tape": 90, "test_multiscan_autocal": 90}


# testes que se recusam a rodar sem uma pasta de configuracao propria
ISOLATED_CONFIG = {"test_multiproject_log"}


def execute(command, cwd=ROOT, timeout=120, env=None):
    return subprocess.run(command, cwd=cwd, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True,
                          encoding="utf-8", errors="replace", timeout=timeout, env=env)


def dependency_flags():
    extra = []
    chatgpt = Path(os.environ.get("MULTICNC_CHATGPT_DIR", ROOT.parent / "CHATGPT"))
    # Snapshot from CHATGPT keeps older pinned library revisions buildable.
    joystick = chatgpt / "pacote/AI Input/AIJoystick"
    if not joystick.is_dir():
        extra.append("-Fu" + str(ROOT / "third_party/chatgpt/AIJoystick"))
    # AI Project Core (MultiProject): external copy when it has the units, else snapshot.
    project_core = chatgpt / "pacote/AI Project Core"
    snapshot = ROOT / "third_party/chatgpt/AIProjectCore"
    if all((project_core / u.name).is_file() for u in snapshot.glob("*.pas")):
        extra.append("-Fu" + str(project_core))
    else:
        extra.append("-Fu" + str(snapshot))
    # AI Robot (MultiArm): external copy when it has the units, else snapshot.
    robot = chatgpt / "pacote/AI Industrial"
    robot_snapshot = ROOT / "third_party/chatgpt/AIRobot"
    if all((robot / u.name).is_file() for u in robot_snapshot.glob("*.pas")):
        extra.append("-Fu" + str(robot))
    extra.append("-Fu" + str(robot_snapshot))
    # AI Vision (programas .mpas com camera): so a copia, a CHATGPT principal ainda nao tem estas units.
    vision = ROOT / "third_party/chatgpt/AIVision"
    extra += ["-Fu" + str(vision), "-Fi" + str(vision)]
    if not (chatgpt / "pacote/AI/aibase.pas").is_file():
        extra.append("-Fu" + str(ROOT / "third_party/chatgpt/AIUnified"))
    for folder in ("pacote/AI Input/AIJoystick", "pacote/AI", "pacote/AI Input/AISerial", "pacote/AI Simulation/Marlin", "pacote/AI Input/AISockets", "pacote/AI Input/AIVirtualSerial"):
        path = chatgpt / folder
        if path.is_dir(): extra.append("-Fu" + str(path))
    lazarus = Path(os.environ.get("LAZARUS_DIR", "C:/lazarus"))
    roots = [lazarus] if lazarus.is_dir() else sorted(Path("/usr/lib/lazarus").glob("*"))
    for root in roots:
        pascal = root / "components/PascalScript/Source"  # programas .mpas do MultiArm
        if pascal.is_dir(): extra += ["-Fu" + str(pascal), "-Fi" + str(pascal)]
        for pattern in ("lcl/units/*", "lcl/units/*/nogui", "lcl/units/*/win32", "components/lazutils/lib/*"):
            for path in root.glob(pattern):
                if path.is_dir(): extra.append("-Fu" + str(path))
    return extra


def console(args):
    build = Path(os.environ.get("MULTICNC_BUILD", Path(tempfile.gettempdir()) / "multicnc-build")).resolve()
    flags = shlex.split(os.environ.get("MULTICNC_TEST_FLAGS", ""))
    target_os = next((f[2:] for f in flags if f.startswith("-T")), "win64" if os.name == "nt" else "linux")
    suffix = ".exe" if target_os.startswith("win") else ""
    run_tests = not args.build_only and os.environ.get("MULTICNC_RUN_TESTS", "1") != "0"
    extra = dependency_flags()
    dirs = sorted({p.parent for folder in [ROOT / "src", *ROOT.glob("*/src")]
                   for p in folder.rglob("*.pas") if "lib" not in p.relative_to(ROOT).parts})
    common = [p for p in dirs if "app" not in p.relative_to(ROOT).parts]
    records = []
    for module in args.modules or MODULES:
        tag = "multicnc" if module == "." else module
        src = ROOT / ("src" if module == "." else module + "/src")
        own = [p for p in dirs if p.is_relative_to(src) and
               (module == "." or "app" not in p.relative_to(src).parts)]
        paths = list(dict.fromkeys(own + common))
        for source in sorted((ROOT / module / "tests").glob("*.lpr")):
            if re.search(r"\bInterfaces\s*[,;]", source.read_text(encoding="utf-8"), re.I):
                continue
            if source.name == "test_multicnc_tcp.lpr" and not args.integration:
                print("SKIP", str(source.relative_to(ROOT)), "(requires running SimuCNC; use --integration)")
                records.append({"source": source.relative_to(ROOT).as_posix(), "status": "skipped", "reason": "requires running SimuCNC TCP server"})
                continue
            output = build / tag / source.stem
            output.mkdir(parents=True, exist_ok=True)
            command = [os.environ.get("FPC", "fpc"), "-Mobjfpc", "-Sh", "-O1", "-vw0",
                       *flags, *extra, *("-Fu" + str(p) for p in paths), "-FU" + str(output),
                       "-FE" + str(source.parent), str(source)]
            record = {"source": source.relative_to(ROOT).as_posix(), "status": "build-failed"}
            try:
                result = execute(command, timeout=240)
                (output / "compile.log").write_text(result.stdout, encoding="utf-8")
                if result.returncode:
                    print("BUILD", tag + "/" + source.stem, result.stdout[-3000:])
                    records.append(record)
                    continue
                binary = source.with_suffix(suffix)
                if run_tests:
                    # MULTICNC_TEST_RUNNER roda binarios cruzados (ex.: "wine" para win64 no Linux)
                    runner = shlex.split(os.environ.get("MULTICNC_TEST_RUNNER", ""))
                    limit = int(os.environ.get("MULTICNC_TEST_TIMEOUT", "30"))
                    # nucleo do MultiCAD: corta roscas em helice (OpenCascade e Pascal), leva minutos no Wine
                    limit = max(limit, SLOW_TESTS.get(source.stem, 0))
                    env = None
                    if source.stem in ISOLATED_CONFIG and not os.environ.get("MULTISUITE_CONFIG_DIR"):
                        config = output / "config"
                        config.mkdir(exist_ok=True)
                        env = dict(os.environ, MULTISUITE_CONFIG_DIR=str(config))
                    result = execute([*runner, str(binary)], cwd=source.parent, timeout=limit, env=env)
                    record["status"] = "passed" if result.returncode == 0 else "failed"
                    record["exit_code"] = result.returncode
                    (output / "run.log").write_text(result.stdout, encoding="utf-8")
                    last = result.stdout.strip().splitlines()[-1:] or [""]
                    print("PASS" if result.returncode == 0 else "FAIL", tag + "/" + source.stem, last[0])
                    if result.returncode != 0:
                        print(result.stdout[-12000:])
                else:
                    record["status"] = "not-run"
                    print("BUILD", tag + "/" + source.stem, "(cross build: not run)")
                if args.stage and record["status"] in ("passed", "not-run"):
                    # Flat Linux app names occupy <stage>/<module>; keep test
                    # directories below tests/ so they cannot collide with apps.
                    dest = args.stage / "tests" / tag / binary.name
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(binary, dest)
            except (OSError, subprocess.TimeoutExpired) as error:
                record["status"] = "error"
                record["error"] = str(error)
                print("ERROR", tag + "/" + source.stem, error)
            records.append(record)
    report = {"tests_executed": run_tests, "tests": records}
    report_dir = args.stage if args.stage else build
    report_dir.mkdir(parents=True, exist_ok=True)
    (report_dir / "qa-tests.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    passed = sum(r["status"] == "passed" for r in records)
    failed = sum(r["status"] not in ("passed", "not-run", "skipped") for r in records)
    print(f"aprovados={passed} falhas={failed} compilados={len(records)}")
    return 1 if failed or not records else 0


def gui(args):
    failed = []
    compiled = set()
    build_failed = set()
    build = Path(os.environ.get("MULTICNC_BUILD", Path(tempfile.gettempdir()) / "multicnc-build")).resolve()
    build.mkdir(parents=True, exist_ok=True)
    config = build / "compiler-dependencies.cfg"
    config.write_text("\n".join(flag for flag in dependency_flags()) + "\n", encoding="utf-8")
    options = ["--opt=@" + str(config), "--pcp=" + str(build / "lazarus-config")]
    if os.environ.get("FPC"): options.append("--compiler=" + os.environ["FPC"])
    if os.environ.get("LAZARUS_DIR"): options.append("--lazarusdir=" + os.environ["LAZARUS_DIR"])
    for project in sorted(ROOT.rglob("*.lpi")):
        relative = project.relative_to(ROOT)
        if any(part in relative.parts for part in (".git", "dist", "backup", "legacy", "lib")):
            continue
        name = relative.with_suffix("").as_posix()
        try:
            result = execute([os.environ.get("LAZBUILD", "lazbuild"), "-q", "--ws=" + args.widgetset, *options, str(project)], timeout=180)
            if result.returncode:
                print("FAIL", relative, result.stdout[-3000:])
                failed.append(str(project))
                build_failed.add(name)
            else:
                print("OK", relative)
                compiled.add(name)
        except (OSError, subprocess.TimeoutExpired) as error:
            print("FAIL", relative, error)
            failed.append(str(project))
            build_failed.add(name)
    if args.run:
        names = ["tests/test_app", "multisuite/tests/test_suite_app", "multislicer/tests/test_slicer_app",
                 "multiproject/tests/test_multiproject_ui", "multiproject/tests/test_multiproject_toolctx", "multiproject/tests/test_multiproject_rules_ui",
                 "multicam/tests/test_multicam_task",
                 "multiphysics/tests/test_wizard_ui", "multiphysics/tests/test_board_ui", "multiphysics/tests/test_document_ui"]
        names.extend(p.relative_to(ROOT).with_suffix("").as_posix()
                     for p in sorted((ROOT / "multicad/tests").glob("test_*_ui.lpi")))
        evidence = build / "gui-evidence" / "multiphysics"
        evidence.mkdir(parents=True, exist_ok=True)
        def ready(name):
            if name in build_failed:
                # A compilacao ja registrou a falha. Nunca roda binario velho.
                print("NOT RUN", name, "project failed to compile")
                return False
            if name not in compiled:
                print("FAIL", name, "project was not compiled")
                failed.append(name)
                return False
            if not binary_for(name).is_file():
                print("FAIL", name, "compiled test executable missing")
                failed.append(name)
                return False
            return True

        def binary_for(name):
            return ROOT / (name + (".exe" if os.name == "nt" else ""))

        def invoke(binary, extra=(), env=None, timeout=30, display=None):
            prefix = [] if os.name == "nt" else ["xvfb-run", "-a"]
            if prefix and display:
                prefix += ["-s", "-screen 0 " + display + "x24"]
            return execute([*prefix, str(binary), *extra], cwd=binary.parent,
                           timeout=timeout, env=env)

        def isolated_env(path):
            return dict(os.environ, MULTISUITE_CONFIG_DIR=str(path), XDG_CONFIG_HOME=str(path))

        for name in names:
            if not ready(name):
                continue
            binary = binary_for(name)
            is_physics = name.startswith("multiphysics/")
            if is_physics:
                log_dir = evidence / binary.stem
                log_dir.mkdir(parents=True, exist_ok=True)
            try:
                if is_physics:
                    with tempfile.TemporaryDirectory(prefix="multiphysics-ui-") as config_dir:
                        extra = []
                        if binary.stem in ("test_wizard_ui", "test_board_ui"):
                            shots = Path(tempfile.mkdtemp(prefix="shots-", dir=log_dir))
                            extra = ["--shots", str(shots)]
                        result = invoke(binary, extra, isolated_env(config_dir), timeout=200,
                                        display="1440x1000")
                    (log_dir / "run.log").write_text(result.stdout, encoding="utf-8")
                    # Finish() dos testes MultiPhysics exige resumo PASS alem do exit 0.
                    ok = result.returncode == 0 and bool(re.search(
                        r"^PASS .+ \(\d+ verifica(?:co|ç[oõ])es\)\s*$", result.stdout, re.M))
                    if extra and not any(shots.glob("*.png")):
                        print("FAIL", name, "no screenshot produced")
                        ok = False
                else:
                    result = invoke(binary, timeout=180 if name.startswith("multicad/") else 30)
                    ok = result.returncode == 0
                print("PASS" if ok else "FAIL", name, result.stdout.strip())
                if not ok:
                    failed.append(name)
            except (OSError, subprocess.TimeoutExpired) as error:
                print("FAIL", name, error)
                if is_physics:
                    (log_dir / "error.log").write_text(str(error), encoding="utf-8")
                failed.append(name)

        # Prova do executavel de verdade: a captura cria uma thread no eixo
        # virtual. Os testes podem ter cthreads mesmo quando a aplicacao nao tem.
        capture_app = "multiphysics/src/app/multiphysics"
        if ready(capture_app):
            binary = binary_for(capture_app)
            displays = [("1360x880", (1360, 880)), ("1024x768", (1024, 768))] if os.name != "nt" else [("native", None)]
            for name, size in displays:
                target = evidence / ("virtual_axis_" + name + ".png")
                label = "multiphysics/capture_virtual_axis_" + name
                try:
                    # Nunca aceita uma imagem de outra execucao.
                    target.unlink(missing_ok=True)
                    with tempfile.TemporaryDirectory(prefix="multiphysics-capture-") as config_dir:
                        result = invoke(binary, ["--capture=virtual_axis", str(target)],
                                        isolated_env(config_dir), timeout=200,
                                        display=name if size is not None else None)
                    (evidence / (target.stem + ".log")).write_text(result.stdout, encoding="utf-8")
                    ok = result.returncode == 0 and target.is_file()
                    if ok:
                        with target.open("rb") as image:
                            header = image.read(24)
                        ok = len(header) == 24 and header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR"
                        if ok:
                            width, height = struct.unpack(">II", header[16:24])
                            ok = width > 0 and height > 0
                            if size is not None:
                                ok = ok and width <= size[0] and height <= size[1]
                            print(label, "image", width, "x", height)
                    print("PASS" if ok else "FAIL", label, result.stdout.strip())
                    if not ok:
                        failed.append(label)
                except (OSError, subprocess.TimeoutExpired) as error:
                    print("FAIL", label, error)
                    failed.append(label)
    return int(bool(failed))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    p = actions.add_parser("console")
    p.add_argument("modules", nargs="*")
    p.add_argument("--stage", type=Path)
    p.add_argument("--build-only", action="store_true")
    p.add_argument("--integration", action="store_true", help="Run tests requiring an already-running local SimuCNC server")
    p = actions.add_parser("gui")
    p.add_argument("--run", action="store_true")
    p.add_argument("--widgetset", default="win32" if os.name == "nt" else "gtk2")
    args = parser.parse_args()
    if getattr(args, "stage", None):
        args.stage = args.stage.resolve()
    return console(args) if args.action == "console" else gui(args)


if __name__ == "__main__":
    sys.exit(main())
