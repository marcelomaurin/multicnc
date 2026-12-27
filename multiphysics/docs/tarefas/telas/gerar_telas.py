#!/usr/bin/env python3
"""Desenhos das telas propostas do MultiPhysics (tarefas PF). Usa o estilo das telas do MultiProject.
Sao desenhos, nao capturas; os dados sao ilustrativos. Uso: python3 gerar_telas.py"""
import os,sys
from playwright.sync_api import sync_playwright
here=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,os.path.join(here,'../../../../multiproject/docs/tarefas/telas'))
from gerar_telas import CSS,li
def side(it,on): return '<div class="sb">'+''.join(f'<div class="nb {"on" if i==on else ""}">{x}</div>' for i,x in enumerate(it))+'</div>'
def page(sub,s,c,r,f,b=''): return f'<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body><div class="hd"><div class="ic"></div><div><b>MultiPhysics</b><span>{sub}</span></div></div><div class="main">{s}<div class="ct">{c}</div><div class="rp">{r}</div></div><div class="ft"><div>{f}</div><div class="row">{b}</div></div></body></html>'
def plot(title,unit,lines,mark=None,h=150,limit=None):
    g=''.join(f'<line x1="40" x2="700" y1="{y}" y2="{y}" stroke="#e2e8f0"/>' for y in (20,55,90,125))
    l=''.join(f'<polyline points="{p}" fill="none" stroke="{c}" stroke-width="2.5" {"stroke-dasharray=\'6 5\'" if d else ""}/>' for p,c,d in lines)
    m=f'<line x1="{mark}" x2="{mark}" y1="8" y2="135" stroke="#dc2626" stroke-width="2"/>' if mark else ''
    return f'<div><div class="row" style="justify-content:space-between"><b>{title}</b><span class="mu">{unit}</span></div><svg viewBox="0 0 710 140" style="width:100%;height:{h}px" preserveAspectRatio="none">{g}{l}{m}</svg></div>'
A=page('Ensaio do eixo X  •  Eixo virtual',side(['1 Dados do teste','2 Eixo e carga','3 Motor','4 Movimento','5 Resultado'],4),
 '<div class="card" style="border-left:4px solid #dc2626"><b>O eixo perde passo aos 0,059 s</b><br>A 59 mm/s o motor entrega 0,0141 N·m, o mesmo que o movimento pede. Daí em diante falta torque.</div><div class="card" style="flex:1;display:flex;flex-direction:column;gap:14px">'
 +plot('Posição','mm',[('40,125 120,118 620,28 700,20','#2563eb',0),('40,125 88,122 700,122','#d97706',1)],88)
 +plot('Torque','N·m',[('40,75 700,75','#0f172a',0),('40,30 88,75 700,130','#16a34a',1)],88)
 +plot('Velocidade','mm/s',[('40,125 120,40 620,40 700,125','#2563eb',0),('40,125 88,75 88,125 700,125','#d97706',1)],88)
 +'<div class="row mu"><span><b style="color:#2563eb">—</b> comandado</span><span><b style="color:#d97706">- -</b> real</span><span><b style="color:#0f172a">—</b> torque pedido</span><span><b style="color:#16a34a">- -</b> torque disponível</span></div></div>',
 '<div class="sec">RESULTADO</div><div class="row"><span class="pill pr">Não atende</span><span class="pill pw">ESTIMATIVA</span></div>'+li('r','Torque','Falta a partir de 59 mm/s')+li('g','Curso','100 de 300 mm')+li('g','Aceleração','1.000 mm/s²')+'<div class="sec">O QUE RESOLVERIA</div>'+li('n','Velocidade de até 50 mm/s','O percurso leva 2,05 s')+li('n','Motor de 0,030 N·m','Mesma velocidade')+'<div class="btn">Testar com 50 mm/s</div><div style="flex:1"></div><div class="mu">Estimativa porque o torque do motor veio do catálogo. Com um ensaio do motor, passa a ENGENHARIA.</div>',
 '<span style="color:#dc2626">●</span> Ensaio terminado em 0,2 s. Um problema encontrado.','<div class="btn">Salvar relatório</div><div class="btn s">Ensaiar de novo</div>')
arm='<svg viewBox="0 0 600 300" style="width:100%;height:100%"><rect x="40" y="250" width="520" height="12" fill="#cbd5e1"/><rect x="230" y="230" width="90" height="20" fill="#334155"/><path d="M275 230 L275 170" stroke="#64748b" stroke-width="22" stroke-linecap="round"/><path d="M275 170 L360 125" stroke="#dc2626" stroke-width="18" stroke-linecap="round"/><path d="M360 125 L475 130" stroke="#94a3b8" stroke-width="15" stroke-linecap="round"/><circle cx="275" cy="170" r="13" fill="#dc2626"/><circle cx="360" cy="125" r="9" fill="#334155"/><rect x="470" y="135" width="24" height="16" fill="#2563eb"/><text x="120" y="160" font-size="13" fill="#991b1b">Ombro: 112% do torque</text></svg>'
B=page('Braço do Doctor  •  Operação completa',side(['1 Dados do teste','2 Braço e carga','3 Motores','4 Operação','5 Resultado'],4),
 f'<div class="card" style="flex:1;min-height:0">{arm}</div><div class="card"><div class="row" style="margin-bottom:10px"><div class="btn" style="width:44px;padding:0">▶</div><b>3,4 s</b><span class="mu">de 8,0 s</span><div style="flex:1"></div><span class="mu">Velocidade 1×</span></div><div style="position:relative;height:34px;display:flex;gap:2px;font-size:12px">'
 +''.join(f'<div style="flex:{w};background:{c};border-radius:6px;display:flex;align-items:center;justify-content:center">{t}</div>' for t,w,c in [('Descer',1.5,'#dbeafe'),('Pegar',1,'#dbeafe'),('Levantar',1.5,'#fee2e2'),('Andar na esteira',2.5,'#dbeafe'),('Soltar',1.5,'#dbeafe')])
 +'<div style="position:absolute;left:42.5%;top:-6px;bottom:-6px;width:3px;background:#0f172a"></div></div>'+plot('Torque no ombro','% do disponível',[('40,110 160,95 250,85 300,25 360,45 420,70 700,95','#2563eb',0),('40,38 700,38','#dc2626',1)],None,110)+'</div>',
 '<div class="row" style="justify-content:space-between"><div class="sec">O QUE ACONTECEU</div><span class="pill pr">1 problema</span></div><div class="card" style="border-left:4px solid #dc2626;background:#fef2f2"><b>3,4 s  •  Ombro sem torque</b><br>Pede 112% do que o motor entrega, com o braço esticado ao levantar.<br><span class="mu">Causa provável: braço esticado com a peça. Base: conta de torque, passo 340.</span></div><div class="card"><b>5,1 s  •  Perto do limite</b><br>Ombro em 91%.</div><div class="mu">Fora isso, 6 grandezas ficaram dentro do limite. Ver todas</div><div class="sec">O QUE NÃO FOI SIMULADO</div>'+li('n','Folga das juntas','Sem medida')+li('n','Aquecimento dos servos','Falta a corrente'),
 '<span style="color:#dc2626">●</span> Operação de 8,0 s simulada. <b>ESTIMATIVA</b>: dados de catálogo.','<div class="btn">Comparar com outro ensaio</div><div class="btn s">Simular de novo</div>')
if __name__=='__main__':
    with sync_playwright() as p:
        b=p.chromium.launch(); g=b.new_page(viewport={'width':1360,'height':880})
        for n,h in [('tela_1_eixo',A),('tela_2_operacao',B)]:
            g.set_content(h); g.wait_for_timeout(150); g.screenshot(path=os.path.join(here,n+'.png'))
        b.close()
