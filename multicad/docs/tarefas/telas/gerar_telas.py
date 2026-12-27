#!/usr/bin/env python3
"""Desenho da tela proposta para o desenho 2D do MultiCAD. Nao e captura; dados ilustrativos."""
import os,sys
from playwright.sync_api import sync_playwright
here=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,os.path.join(here,'../../../../multiproject/docs/tarefas/telas'))
from gerar_telas import CSS,li
def dim(x1,x2,y,t,sel=False):
    c='#2563eb' if sel else '#334155'
    return f'<path d="M{x1} {y} H{x2} M{x1} {y} l7 -3 v6 z M{x2} {y} l-7 -3 v6 z" stroke="{c}" fill="{c}"/><text x="{(x1+x2)/2}" y="{y-5}" font-size="12" text-anchor="middle" fill="{c}" font-weight="{700 if sel else 400}">{t}</text>'
sheet='''<svg viewBox="0 0 780 552" style="width:100%;max-height:100%;background:#fff;box-shadow:0 2px 10px #0003"><rect x="22" y="22" width="736" height="508" fill="none" stroke="#0f172a" stroke-width="1.6"/>
<g fill="none" stroke="#0f172a" stroke-width="1.8"><rect x="90" y="150" width="240" height="30"/><rect x="180" y="96" width="60" height="54"/><rect x="430" y="150" width="150" height="30"/><rect x="475" y="96" width="60" height="54"/><rect x="90" y="270" width="240" height="150"/><circle cx="210" cy="345" r="30"/><circle cx="210" cy="345" r="15"/><circle cx="130" cy="345" r="9"/><circle cx="290" cy="345" r="9"/></g>
<g stroke="#475569" stroke-width="1" stroke-dasharray="6 4"><path d="M195 96V180M225 96V180M121 150V180M139 150V180M281 150V180M299 150V180M490 96V180M520 96V180"/></g>
<g stroke="#dc2626" stroke-width=".8" stroke-dasharray="14 4 3 4"><path d="M210 84V192M505 84V192M210 260V430M80 345H340"/></g>
<path d="M90 184V214M330 184V214M330 270H362M330 420H362" stroke="#334155" stroke-width=".8"/>'''+dim(90,330,208,'80')+dim(180,240,78,'Ø20 g6',True)+'''<g stroke="#334155" fill="#334155"><path d="M356 270V420M356 270l-3 7h6zM356 420l-3 -7h6z"/><text x="372" y="349" font-size="12" stroke="none">50</text></g>
<text x="130" y="318" font-size="12" text-anchor="middle" fill="#334155">2× Ø6 H7</text>
<rect x="440" y="440" width="318" height="90" fill="#fff" stroke="#0f172a" stroke-width="1.4"/><path d="M440 485H758M640 440V530" stroke="#0f172a"/><text x="450" y="468" font-size="16" font-weight="700">Suporte</text><text x="450" y="512" font-size="12">Aço 1020 • ISO 2768-m</text><text x="650" y="468" font-size="12">Escala 1:1 • mm</text><text x="650" y="512" font-size="12">Folha 1/1 • 1º diedro</text></svg>'''
def grp(t,b): return f'<div style="border-right:1px solid #cbd5e1;padding-right:16px"><div class="row">{"".join(f"<div class=btn style=height:44px>{x}</div>" for x in b)}</div><div class="mu" style="text-align:center;margin-top:5px;font-size:11px">{t}</div></div>'
A=f'''<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body><div class="hd"><div class="ic"></div><div><b>MultiCAD</b><span>Suporte  •  Desenho 2D  •  folha 1 de 1</span></div><div style="flex:1"></div><div class="btn" style="color:#0f172a">Voltar à peça</div></div>
<div class="row" style="background:#fff;border-bottom:1px solid #e2e8f0;padding:12px 20px;gap:16px;flex:none;align-items:flex-start">{grp('Vistas',['Adicionar vista','Corte','Detalhe'])}{grp('Medidas',['Cota','Tolerância','Acabamento'])}{grp('Folha',['Tamanho e escala','Carimbo'])}<div class="btn s" style="height:44px">Exportar PDF</div><div class="btn" style="height:44px">DXF / SVG</div></div>
<div class="main"><div class="sb"><div class="sec">VISTAS</div>{li('g','Frontal','1:1, com ocultas')}{li('g','Lateral esquerda','Alinhada à frontal')}{li('g','Superior','Alinhada à frontal')}<div class="sec" style="margin-top:12px">CONFERÊNCIA</div>{li('w','1 medida sem cota','Altura do ressalto')}{li('g','Nada sobreposto','')}</div>
<div class="ct" style="background:#cbd5e1;align-items:center;justify-content:center;min-height:0;padding:18px">{sheet}</div>
<div class="rp"><div class="sec">COTA SELECIONADA</div><div class="row"><b style="font-size:20px">Ø20</b><span class="pill pb">Veio da peça</span></div><div class="mu">Mudar o valor muda a peça. Para mudar só o texto, use Prefixo ou Nota.</div><div class="sec">TOLERÂNCIA</div><div class="row"><div class="btn">Nenhuma</div><div class="btn">±</div><div class="btn s">Ajuste</div></div><div class="row"><div class="inp" style="flex:1;color:#0f172a">g6</div><span class="mu">eixo</span></div><div class="card" style="background:#f8fafc"><b>Ø20 g6</b><br>De 19,980 a 19,993 mm<br><span class="mu">Num furo H7, sobra de 0,007 a 0,041 mm: desliza.</span></div><div class="sec">MOSTRAR NO DESENHO</div>{li('g','Só o código','Ø20 g6')}{li('n','Código e limites','Ø20 g6 (−0,007 / −0,020)')}</div></div>
<div class="ft"><div><span style="color:#d97706">●</span> Falta cotar a altura do ressalto. <b>Cotar agora</b></div><div class="mu">85%  •  A4 deitada  •  1º diedro</div></div></body></html>'''
if __name__=='__main__':
    with sync_playwright() as p:
        b=p.chromium.launch(); g=b.new_page(viewport={'width':1360,'height':880}); g.set_content(A); g.wait_for_timeout(150); g.screenshot(path=os.path.join(here,'tela_1_desenho.png')); b.close()
