"""Gera multislicer/src/app/multislicer_i18n.pas a partir de multislicer_i18n.txt.

Cada linha do .txt: pt-BR || en || es || it || fr || de || ru || zh || hi || ja || ar
(o texto pt-BR e exatamente o do codigo). Linhas com # sao comentarios.

Uso: python multislicer/tools/gen_i18n.py
Confere tambem se cada texto pt-BR ainda existe no codigo do MultiSlicer.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.normpath(os.path.join(HERE, '..', 'src', 'app'))
SRC = os.path.normpath(os.path.join(HERE, '..', 'src'))
LANGS = 11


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


def main():
    rows = []
    with open(os.path.join(APP, 'multislicer_i18n.txt'), encoding='utf-8') as h:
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
    src = source_text()
    missing = [k for k in keys if k not in src]
    for k in missing:
        print('aviso: texto nao encontrado no codigo: %r' % k)

    lines = []
    lines.append('unit multislicer_i18n;')
    lines.append('')
    lines.append('{ GERADO por multislicer/tools/gen_i18n.py a partir de multislicer_i18n.txt.')
    lines.append('  Nao edite aqui: edite o .txt e gere de novo.')
    lines.append('  Registra as traducoes da interface do MultiSlicer na tabela da suite')
    lines.append('  (multisuite_i18n); o cabecalho traduz a janela ao trocar o idioma. }')
    lines.append('')
    lines.append('{$mode objfpc}{$H+}{$codepage utf8}')
    lines.append('')
    lines.append('interface')
    lines.append('')
    lines.append('implementation')
    lines.append('')
    lines.append('uses multisuite_i18n;')
    lines.append('')
    lines.append('const')
    lines.append('  MS_TR: array[0..%d] of TTrEntry = (' % (len(rows) - 1))
    for i, r in enumerate(rows):
        lines.append('    (S: (')
        for j, c in enumerate(r):
            lines.append('      ' + pas_str(c) + (',' if j < LANGS - 1 else ''))
        lines.append('    ))' + (',' if i < len(rows) - 1 else ''))
    lines.append('  );')
    lines.append('')
    lines.append('initialization')
    lines.append('  SuiteRegisterTr(MS_TR);')
    lines.append('')
    lines.append('end.')
    with open(os.path.join(APP, 'multislicer_i18n.pas'), 'w', encoding='utf-8', newline='\r\n') as h:
        h.write('\n'.join(lines) + '\n')
    print('%d textos, %d idiomas -> multislicer_i18n.pas' % (len(rows), LANGS))


if __name__ == '__main__':
    main()
