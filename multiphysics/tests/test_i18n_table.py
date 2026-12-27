#!/usr/bin/env python3
"""Auditoria da tabela de tradução MultiPhysics (sem Lazarus ou equipamento).

Rode: python multiphysics/tests/test_i18n_table.py
Valida 11 colunas, chaves únicas, argumentos de SysUtils.Format (inclusive
índice explícito e precisão), porcentagens literais e unidade gerada.
Não avalia qualidade linguística nem prova a tradução dos controles LCL.
"""
from collections import Counter
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
TABLE = ROOT / "multiphysics/src/app/multiphysics_i18n.txt"
GENERATED = TABLE.with_suffix(".pas")
LANGS = ("pt-BR", "en", "es", "it", "fr", "de", "ru", "zh", "hi", "ja", "ar")
# Format aceita índice explícito (base zero), largura, precisão e tipo.
# Os modelos de MultiPhysics usam argumentos com largura/precisão constantes.
# Estrelas não são usadas: são rejeitadas em vez de serem ignoradas.
FORMAT = re.compile(r"%(?:(\d+):)?(-)?(\d+|\*)?(?:\.(\d+|\*))?([dDuUeEfFgGnNmMpPsSxX])")


def signature(value):
    args = Counter()
    literals = Counter()
    pos = 0
    next_arg = 0
    while pos < len(value):
        if value[pos] != "%":
            pos += 1
            continue
        if value.startswith("%%", pos):
            literals["%%"] += 1
            pos += 2
            continue
        match = FORMAT.match(value, pos)
        if match is None:
            # Percentagem de uma legenda estática, por exemplo "(%)" ou "100%".
            literals["%"] += 1
            pos += 1
            continue
        index, left, width, precision, kind = match.groups()
        if width == "*" or precision == "*":
            raise ValueError("largura/precisão variável ainda não auditada")
        if index is not None:
            next_arg = int(index)
        args[(next_arg, kind.lower(), left or "", width or "", precision or "")] += 1
        next_arg += 1
        pos = match.end()
    return args, literals


def pas_str(value):
    escaped = value.replace("'", "''")
    parts = [escaped[i:i + 120] for i in range(0, len(escaped), 120)] or [""]
    return " + ".join("'" + part + "'" for part in parts)


def audit():
    rows = []
    seen = set()
    errors = []
    for number, line in enumerate(TABLE.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cols = [col.strip() for col in line.split(" || ")]
        if len(cols) != len(LANGS) or not all(cols):
            errors.append(f"linha {number}: precisam existir 11 colunas não vazias")
            continue
        key = cols[0]
        if key in seen:
            errors.append(f"linha {number}: chave duplicada: {key!r}")
        seen.add(key)
        try:
            expected = signature(key)
            for lang, value in zip(LANGS[1:], cols[1:]):
                if signature(value) != expected:
                    errors.append(f"linha {number} ({lang}): placeholders diferentes: {key!r}")
        except ValueError as error:
            errors.append(f"linha {number}: {error}")
        rows.append(cols)
    if not rows:
        errors.append("tabela sem traduções")
    # Compara a representação inteira da constante, não só a contagem de linhas.
    expected = [f"  MULTIPHYSICS_I18N_TR: array[0..{len(rows)-1}] of TTrEntry = ("]
    for i, cols in enumerate(rows):
        expected.append("    (S: (")
        expected.extend("      " + pas_str(col) + ("," if j < len(LANGS)-1 else "")
                        for j, col in enumerate(cols))
        expected.append("    ))" + ("," if i < len(rows)-1 else ""))
    expected.append("  );")
    actual = GENERATED.read_text(encoding="utf-8")
    if "\n".join(expected) not in actual:
        errors.append("unidade gerada desatualizada ou diferente da tabela")
    return len(rows), errors


def verify_parser():
    cases = [
        (signature("%s: %d"), signature("%1:d - %0:s"), True),
        (signature("%s: %d"), signature("%d - %s"), False),
        (signature("%.3f mm"), signature("%.2f mm"), False),
        (signature("%s %s"), signature("%0:s %0:s"), False),
        (signature("100%%: %d"), signature("%d (100%%)"), True),
        (signature("Posição (%)"), signature("Position"), False),
        (signature("Valor %d"), signature("Value"), False),
    ]
    for i, (a, b, same) in enumerate(cases, 1):
        if (a == b) != same:
            raise RuntimeError(f"caso interno do analisador {i} falhou")
    return len(cases)


if __name__ == "__main__":
    cases = verify_parser()
    count, errors = audit()
    if errors:
        for error in errors:
            print("FAIL", error, file=sys.stderr)
        sys.exit(1)
    print(f"PASS test_i18n_table: {count} chaves, {len(LANGS)} idiomas, "
          f"{cases} casos do analisador e unidade gerada correspondente")
