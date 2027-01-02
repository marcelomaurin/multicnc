#!/usr/bin/env python3
"""Baixa do git a ultima versao do MNote2 e separa o que vai no instalador.

O MNote2 e publicado no ramo master de github.com/marcelomaurin/MNote2, ja
compilado. E a mesma lista de arquivos do instalador dele (instalador/MNote2.iss),
menos o cliente da Oracle, que tem licenca propria e uns 180 MB.

    python installer/windows/fetch_mnote2.py --dest dist/mnote2

O MNote2 e de 32 bits: por isso fica fora de dist/app, onde so entram
programas de 64 bits. mnote2-versao.json registra a versao, o commit e o
SHA-256 de cada arquivo.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

REPO = "https://github.com/marcelomaurin/MNote2.git"
FOLDERS = ("src", "bin", "db", "themes", "sample/gcc", "sample/python", "libs/mysql/win32/lib", "libs/postgres/win32",
           "libs/mssql/win32", "libs/sqlite/win32", "runtime/python/libs/windows/x86")
PYTHON = "runtime/python/libs/windows/x86"
# (origem no repositorio, destino; destino terminado em / e uma pasta)
FILES = (
    ("src/MNote2.exe", ""), ("src/*.dci", ""), ("src/*list.txt", ""), ("src/run*.bat", ""), ("src/*_conexao.con", ""),
    ("libs/mysql/win32/lib/libssl-1_1.dll", ""), ("libs/mysql/win32/lib/libcrypto-1_1.dll", ""),
    ("src/libmysql32.dll", "libmysql.dll"), ("src/libmysql32.dll", ""),
    ("libs/mysql/win32/lib/*.dll", "libs/mysql/win32/lib/"), ("libs/postgres/win32/*.dll", "libs/postgres/win32/"),
    (PYTHON + "/libcrypto-3.dll", "libs/postgres/win32/"), (PYTHON + "/libssl-3.dll", "libs/postgres/win32/"),
    (PYTHON + "/vcruntime140.dll", "libs/postgres/win32/"), ("libs/sqlite/win32/sqlite3.dll", "libs/sqlite/win32/"),
    ("db/projeto_padrao.db", "db/"), ("themes/*.json", "themes/"),
    ("sample/gcc/hello.c", "sample/gcc/"), ("sample/python/hello/hello.py", "sample/python/hello/"),
    ("LICENSE", "licenses/MNote2/"),
)
TREES = ("libs/mssql/win32", PYTHON)
SKIP = shutil.ignore_patterns(".gitkeep", "__pycache__", "*.pyc")


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def is_pe32(path):
    with path.open("rb") as stream:
        head = stream.read(64)
        if len(head) < 64 or head[:2] != b"MZ":
            return False
        stream.seek(struct.unpack_from("<I", head, 60)[0])
        pe = stream.read(6)
    return pe[:4] == b"PE\0\0" and struct.unpack_from("<H", pe, 4)[0] == 0x14C


def published_hash(source):
    """SHA-256 do bin/MNote2.exe, que no git e so um ponteiro do LFS."""
    pointer = source / "bin/MNote2.exe"
    if not pointer.is_file() or pointer.stat().st_size > 1024:
        return ""
    found = re.search(r"^oid sha256:([0-9a-f]{64})$", pointer.read_text(encoding="ascii", errors="replace"), re.M)
    return found.group(1) if found else ""


def version_of(source):
    found = re.search(r"MNOTE_APP_VERSION\s*=\s*'([^']+)'", (source / "src/mnote_version.pas").read_text(encoding="utf-8", errors="replace"))
    if not found:
        raise SystemExit("Versao do MNote2 nao encontrada em src/mnote_version.pas.")
    return found.group(1)


def stage(source, dest, commit, date, expected_sha256=""):
    """Copia de uma arvore do MNote2 para dest. Falta de arquivo ou divergencia interrompe."""
    exe = source / "src/MNote2.exe"
    if not exe.is_file() or not is_pe32(exe):
        raise SystemExit("src/MNote2.exe ausente ou nao e um programa de 32 bits.")
    exe_hash = sha256(exe)
    if expected_sha256 and exe_hash.lower() != expected_sha256.lower():
        raise SystemExit(f"SHA-256 de src/MNote2.exe ({exe_hash}) diverge do esperado ({expected_sha256}).")
    published = published_hash(source)
    if published and published != exe_hash:
        raise SystemExit(
            f"ERRO: src/MNote2.exe ({exe_hash}) diverge do ponteiro LFS bin/MNote2.exe ({published}). "
            "Alinhe o binario publicado antes de gerar o instalador."
        )
    for pattern, target in FILES:
        found = sorted(source.glob(pattern))
        if not found:
            raise SystemExit("Arquivo do MNote2 ausente: " + pattern)
        for path in found:
            out = dest / target / path.name if target == "" or target.endswith("/") else dest / target
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, out)
    for tree in TREES:
        if not (source / tree).is_dir():
            raise SystemExit("Pasta do MNote2 ausente: " + tree)
        shutil.copytree(source / tree, dest / tree, ignore=SKIP, dirs_exist_ok=True)
    info = {"name": "MNote2", "version": version_of(source), "repository": REPO, "commit": commit, "date": date,
            "files": [{"path": p.relative_to(dest).as_posix(), "sha256": sha256(p)} for p in sorted(dest.rglob("*")) if p.is_file()]}
    (dest / "mnote2-versao.json").write_text(json.dumps(info, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return info


def download(repo, ref, folder):
    env = dict(os.environ, GIT_LFS_SKIP_SMUDGE="1", GIT_TERMINAL_PROMPT="0")

    def git(*args):
        return subprocess.run(["git", "-c", "core.longpaths=true", "-c", "core.autocrlf=false", *args], check=True, env=env,
                              stdout=subprocess.PIPE, text=True, encoding="utf-8").stdout.strip()

    # so as pastas usadas: o repositorio inteiro passa de 4 GB
    git("init", "-q", str(folder))
    git("-C", str(folder), "remote", "add", "origin", repo)
    git("-C", str(folder), "sparse-checkout", "set", *FOLDERS)
    git("-C", str(folder), "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", ref)
    git("-C", str(folder), "checkout", "-q", "FETCH_HEAD")
    return git("-C", str(folder), "log", "-1", "--format=%H"), git("-C", str(folder), "log", "-1", "--format=%cI")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dest", type=Path, required=True, help="pasta nova ou de uma execucao anterior")
    parser.add_argument("--ref", default="", help="ramo, tag ou commit (padrao: MNOTE2_COMMIT ou master)")
    parser.add_argument("--commit", default=os.environ.get("MNOTE2_COMMIT", "").strip(),
                        help="commit SHA esperado (ou variavel MNOTE2_COMMIT)")
    parser.add_argument("--sha256", default=os.environ.get("MNOTE2_SHA256", "").strip(),
                        help="SHA-256 esperado para src/MNote2.exe (ou variavel MNOTE2_SHA256)")
    parser.add_argument("--require-pin", action="store_true",
                        help="exige fixacao por MNOTE2_COMMIT (SHA-1 completo) ou MNOTE2_SHA256")
    parser.add_argument("--repo", default=REPO)
    args = parser.parse_args()
    pinned_commit = args.commit.strip().lower()
    pinned_sha256 = args.sha256.strip().lower()
    if pinned_commit and not re.fullmatch(r"[0-9a-f]{7,40}", pinned_commit):
        raise SystemExit("MNOTE2_COMMIT/--commit invalido (esperado hash hexadecimal de 7 a 40 caracteres).")
    if pinned_sha256 and not re.fullmatch(r"[0-9a-f]{64}", pinned_sha256):
        raise SystemExit("MNOTE2_SHA256/--sha256 invalido (esperado SHA-256 de 64 caracteres hexadecimais).")
    ref = args.ref.strip() or pinned_commit or "master"
    is_full_commit = bool(re.fullmatch(r"[0-9a-f]{40}", pinned_commit))
    if args.require_pin and not (is_full_commit or pinned_sha256):
        raise SystemExit("Pinagem obrigatoria (--require-pin): defina MNOTE2_COMMIT (40 hex) ou MNOTE2_SHA256.")
    if not is_full_commit and not pinned_sha256:
        print(f"AVISO: baixando MNote2 sem pinagem de commit/SHA-256 (ref={ref}). Defina MNOTE2_COMMIT/MNOTE2_SHA256 para builds reproduziveis.")
    dest = args.dest.resolve()
    if dest.exists():
        # so apaga o que este script criou
        if any(dest.iterdir()) and not (dest / "mnote2-versao.json").is_file():
            raise SystemExit("A pasta ja existe e nao e do MNote2 baixado: " + str(dest))
        shutil.rmtree(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="mnote2-", ignore_cleanup_errors=True) as temp:
        source = Path(temp) / "s"
        try:
            commit, date = download(args.repo, ref, source)
        except subprocess.CalledProcessError as error:
            raise SystemExit("Falha ao baixar o MNote2 do git: " + str(error))
        if pinned_commit and not commit.lower().startswith(pinned_commit):
            raise SystemExit(f"Commit obtido ({commit}) nao corresponde ao MNOTE2_COMMIT ({pinned_commit}).")
        # monta ao lado e troca no fim: uma falha nao deixa pasta pela metade
        partial = dest.with_name(dest.name + ".parcial")
        if partial.exists():
            shutil.rmtree(partial)
        partial.mkdir()
        info = stage(source, partial, commit, date, expected_sha256=pinned_sha256)
        partial.rename(dest)
    print(f"MNote2 {info['version']} ({commit[:7]}, {date}): {len(info['files'])} arquivos em {dest}")


if __name__ == "__main__":
    main()
