"""Gera multiproject/src/io/multiproject_migrations.inc: as migracoes aceitas e o SHA-256 de cada uma.

Uso: python tools/gen_migrations_list.py            grava
     python tools/gen_migrations_list.py --check    so confere (erro se estiver velha)
"""
import hashlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "multiproject/src/io/multiproject_migrations.inc"


def build():
    rows = []
    for p in sorted((ROOT / "multiproject/sql/migrations").glob("*.sql")):
        data = p.read_bytes().replace(b"\r\n", b"\n")
        rows.append("    (Name: '%s'; Hash: '%s')" % (p.name, hashlib.sha256(data).hexdigest()))
    return ("{ Migracoes que o MultiProject aceita executar: nome e SHA-256 com fim de linha LF.\n"
            "  Gerado por tools/gen_migrations_list.py; rode de novo ao criar uma migracao. }\n"
            "const\n  PJ_MIGRATIONS: array[0..%d] of record Name, Hash: string; end = (\n" % (len(rows) - 1)
            + ",\n".join(rows) + ");\n")


if __name__ == "__main__":
    if "--check" in sys.argv:
        ok = OUT.read_text(encoding="utf-8") == build()
        print("PASS lista de migracoes" if ok else "FAIL: rode tools/gen_migrations_list.py")
        sys.exit(0 if ok else 1)
    OUT.write_text(build(), encoding="utf-8", newline="\n")
