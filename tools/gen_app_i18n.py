"""Gera a unidade de traducoes de um aplicativo a partir de um .txt.

Cada linha do .txt: pt-BR || en || es || it || fr || de || ru || zh || hi || ja || ar
(o texto pt-BR e exatamente o do codigo). Linhas com # sao comentarios.

Uso:
  python tools/gen_app_i18n.py multicam/src/app/multicam_i18n.txt
  python tools/gen_app_i18n.py src/simucnc/simucnc_i18n.txt
  python tools/gen_app_i18n.py laserpcb/src/app/laserpcb_i18n.txt laserpcb/src/ui laserpcb/src/core

A unidade sai ao lado do .txt, com o mesmo nome (.pas), e registra a tabela
na suite (multisuite_i18n). Confere se cada texto pt-BR existe no codigo
da pasta do .txt (e pastas extras opcionais), lendo arquivos .pas e .inc.
"""
import os
import re
import sys

LANGS = 11


def pas_str(s):
    s = s.replace("'", "''")
    parts = [s[i:i + 120] for i in range(0, len(s), 120)] or ['']
    return ' + '.join("'" + p + "'" for p in parts)


def source_text(folders):
    out = []
    for folder in folders:
        if not os.path.isdir(folder):
            continue
        for f in sorted(os.listdir(folder)):
            if (f.endswith('.pas') or f.endswith('.inc')) and not f.endswith('_i18n.pas'):
                with open(os.path.join(folder, f), encoding='utf-8', errors='replace') as h:
                    out.append(h.read())
    txt = '\n'.join(out)
    return re.sub(r"'\s*\+\s*'", '', txt).replace("''", "'")


def main(txt_path, extra_folders=()):
    txt_path = os.path.abspath(txt_path)
    folder = os.path.dirname(txt_path)
    folders = [folder] + [os.path.abspath(p) for p in extra_folders]
    unit = os.path.splitext(os.path.basename(txt_path))[0]
    rel = os.path.relpath(txt_path, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    rows = []
    with open(txt_path, encoding='utf-8') as h:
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
    src = source_text(folders)
    for k in keys:
        if k not in src:
            print('aviso: texto nao encontrado no codigo: %r' % k)

    const = unit.upper() + '_TR'
    lines = [
        'unit %s;' % unit,
        '',
        '{ GERADO por tools/gen_app_i18n.py a partir de %s.' % rel.replace('\\', '/'),
        '  Nao edite aqui: edite o .txt e gere de novo.',
        '  Registra as traducoes da interface na tabela da suite (multisuite_i18n). }',
        '',
        '{$mode objfpc}{$H+}{$codepage utf8}',
        '',
        'interface',
        '',
        'implementation',
        '',
        'uses multisuite_i18n;',
        '',
        'const',
        '  %s: array[0..%d] of TTrEntry = (' % (const, len(rows) - 1),
    ]
    for i, r in enumerate(rows):
        lines.append('    (S: (')
        for j, c in enumerate(r):
            lines.append('      ' + pas_str(c) + (',' if j < LANGS - 1 else ''))
        lines.append('    ))' + (',' if i < len(rows) - 1 else ''))
    lines += ['  );', '', 'initialization', '  SuiteRegisterTr(%s);' % const, '', 'end.']
    out = os.path.join(folder, unit + '.pas')
    with open(out, 'w', encoding='utf-8', newline='\r\n') as h:
        h.write('\n'.join(lines) + '\n')
    print('%d textos, %d idiomas -> %s' % (len(rows), LANGS, out))


if __name__ == '__main__':
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
