"""Gera multiarm/src/app/multiarm_i18n.pas a partir de multiarm_i18n.txt.

Cada linha do .txt: pt-BR || en || es || it || fr || de || ru || zh || hi || ja || ar
(o texto pt-BR e exatamente o do codigo). Linhas com # sao comentarios.

Uso: python multiarm/tools/gen_i18n.py
Confere tambem se cada texto pt-BR ainda existe no codigo do MultiArm.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.normpath(os.path.join(HERE, '..', 'src', 'app'))
SRC = os.path.normpath(os.path.join(HERE, '..', 'src'))
VIEW = os.path.normpath(os.path.join(HERE, '..', 'src', 'view'))
COMMON_I18N = os.path.normpath(os.path.join(HERE, '..', '..', 'multisuite', 'src', 'core', 'multisuite_i18n.pas'))
LANGS = 11
LANG_NAMES = ['pt-BR', 'en', 'es', 'it', 'fr', 'de', 'ru', 'zh', 'hi', 'ja', 'ar']


def pas_str(s):
    """literal Pascal, partido em pedacos curtos (linhas longas no FPC)"""
    s = s.replace("'", "''")
    parts = [s[i:i + 120] for i in range(0, len(s), 120)] or ['']
    return ' + '.join("'" + p + "'" for p in parts)


def source_text():
    out = []
    for root, _, files in os.walk(SRC):
        for f in files:
            if f.endswith('.pas'):
                with open(os.path.join(root, f), encoding='utf-8', errors='replace') as h:
                    out.append(h.read())
    # junta literais concatenados: 'a' + 'b'
    txt = '\n'.join(out)
    return re.sub(r"'\s*\+\s*'", '', txt).replace("''", "'")


def load_common_keys():
    if not os.path.exists(COMMON_I18N):
        return set()
    with open(COMMON_I18N, encoding='utf-8', errors='replace') as h:
        txt = h.read()
    keys = set()
    for m in re.finditer(r"\(S:\s*\(\s*'((?:[^']|'')*)'", txt):
        keys.add(m.group(1).replace("''", "'").strip())
    return keys


def format_sig(s):
    """retorna dict {arg_idx: tipo} para especificadores Format() do Pascal"""
    sig = {}
    seq = 0
    i = 0
    while i < len(s):
        if s[i] == '%':
            if i + 1 < len(s) and s[i + 1] == '%':
                i += 2
                continue
            m = re.match(r'%(\d+:)?[-+0-9.]*([sdxfuSDXFU])', s[i:])
            if m:
                idx = int(m.group(1)[:-1]) if m.group(1) else seq
                if not m.group(1):
                    seq += 1
                typ = m.group(2).lower()
                if typ == 'u':
                    typ = 'd'
                if typ == 'x':
                    typ = 'd'
                sig[idx] = typ
                i += len(m.group(0))
                continue
        i += 1
    return sig


def extract_ui_keys():
    found = []
    seen = set()

    def add(s):
        s = s.replace("''", "'")
        if s and s.strip() and any(c.isalpha() for c in s) and s not in seen:
            seen.add(s)
            found.append(s)

    for root, _, files in os.walk(SRC):
        for f in sorted(files):
            if not f.endswith('.pas') or f == 'multiarm_i18n.pas':
                continue
            path = os.path.join(root, f)
            in_ui = os.path.normpath(root).startswith(APP) or os.path.normpath(root).startswith(VIEW)
            with open(path, encoding='utf-8', errors='replace') as h:
                txt = re.sub(r"'\s*\+\s*'", '', h.read())
            for m in re.finditer(r"\bSuiteTr\(\s*'((?:[^']|'')*)'\s*\)", txt):
                add(m.group(1))
            if in_ui:
                patterns = [
                    r"\bBtn\([^,]+,\s*'((?:[^']|'')*)'",
                    r"\bLbl\([^,]+,\s*'((?:[^']|'')*)'",
                    r"\bTitle\([^,]+,\s*'((?:[^']|'')*)'",
                    r"\bField\([^,]+,\s*'((?:[^']|'')*)'",
                    r"\bCombo\([^,]+,\s*'((?:[^']|'')*)'",
                    r"\bSetStatus\(\s*'((?:[^']|'')*)'",
                    r"\bLog\(\s*'((?:[^']|'')*)'",
                    r"\.(?:Caption|Hint)\s*:=\s*'((?:[^']|'')*)'",
                    r"\.Items\.Add\(\s*'((?:[^']|'')*)'\s*\)",
                ]
                for pat in patterns:
                    for m in re.finditer(pat, txt):
                        add(m.group(1))
    return found


def main():
    rows = []
    with open(os.path.join(APP, 'multiarm_i18n.txt'), encoding='utf-8') as h:
        for n, line in enumerate(h, 1):
            line = line.rstrip('\n')
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            cols = [c.strip() for c in line.split(' || ')]
            if len(cols) != LANGS:
                sys.exit('linha %d: %d colunas (esperado %d)' % (n, len(cols), LANGS))
            rows.append(cols)
    keys = [r[0] for r in rows]
    dup = {k for k in keys if keys.count(k) > 1}
    if dup:
        sys.exit('textos repetidos: %s' % ', '.join(sorted(dup)))

    fmt_errors = 0
    for n, r in enumerate(rows, 1):
        base = format_sig(r[0])
        for j in range(1, LANGS):
            got = format_sig(r[j])
            if got != base:
                print('erro Format (linha %d, %s): pt=%r vs %s=%r  [%r]' %
                      (n, LANG_NAMES[j], base, LANG_NAMES[j], got, r[0]))
                fmt_errors += 1
    if fmt_errors:
        sys.exit('erro: %d traducao(oes) com especificadores Format incompativeis' % fmt_errors)

    src = source_text()
    missing = [k for k in keys if k not in src]
    for k in missing:
        print('aviso: texto nao encontrado no codigo: %r' % k)
    key_set = set(keys) | load_common_keys()
    untranslated = [s for s in extract_ui_keys() if s.strip() not in key_set]
    for s in untranslated:
        print('faltando na tabela: %r' % s)
    if untranslated:
        sys.exit('erro: %d texto(s) de interface faltando em multiarm_i18n.txt' % len(untranslated))

    lines = []
    lines.append('unit multiarm_i18n;')
    lines.append('')
    lines.append('{ GERADO por multiarm/tools/gen_i18n.py a partir de multiarm_i18n.txt.')
    lines.append('  Nao edite aqui: edite o .txt e gere de novo.')
    lines.append('  Registra as traducoes da interface do MultiArm na tabela da suite')
    lines.append('  (multisuite_i18n); o cabecalho traduz a janela ao trocar o idioma. }')
    lines.append('')
    lines.append('{$mode objfpc}{$H+}{$codepage utf8}')
    lines.append('')
    lines.append('interface')
    lines.append('')
    lines.append('function MultiArmTrCount: Integer;')
    lines.append('function MultiArmTrKey(AIndex: Integer): string;')
    lines.append('')
    lines.append('implementation')
    lines.append('')
    lines.append('uses multisuite_i18n;')
    lines.append('')
    lines.append('const')
    lines.append('  MA_TR: array[0..%d] of TTrEntry = (' % (len(rows) - 1))
    for i, r in enumerate(rows):
        lines.append('    (S: (')
        for j, c in enumerate(r):
            lines.append('      ' + pas_str(c) + (',' if j < LANGS - 1 else ''))
        lines.append('    ))' + (',' if i < len(rows) - 1 else ''))
    lines.append('  );')
    lines.append('')
    lines.append('function MultiArmTrCount: Integer;')
    lines.append('begin')
    lines.append('  Result := Length(MA_TR);')
    lines.append('end;')
    lines.append('')
    lines.append('function MultiArmTrKey(AIndex: Integer): string;')
    lines.append('begin')
    lines.append('  if (AIndex >= 0) and (AIndex < Length(MA_TR)) then')
    lines.append('    Result := MA_TR[AIndex].S[slPtBR]')
    lines.append('  else')
    lines.append('    Result := \'\';')
    lines.append('end;')
    lines.append('')
    lines.append('initialization')
    lines.append('  SuiteRegisterTr(MA_TR);')
    lines.append('')
    lines.append('end.')
    with open(os.path.join(APP, 'multiarm_i18n.pas'), 'w', encoding='utf-8', newline='\r\n') as h:
        h.write('\n'.join(lines) + '\n')
    print('%d textos, %d idiomas -> multiarm_i18n.pas' % (len(rows), LANGS))


if __name__ == '__main__':
    main()
