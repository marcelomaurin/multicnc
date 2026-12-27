#!/usr/bin/env python3
"""Desenho da tela proposta: MNote2 fazendo o firmware de uma placa. Nao e captura; dados ilustrativos."""
import os,sys,html
from playwright.sync_api import sync_playwright
here=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,os.path.join(here,'../../../../multiproject/docs/tarefas/telas'))
from gerar_telas import CSS,li
code='''#include "pinos.h"   // gerado da placa, não edite

enum Fase { VERDE, AMARELO, PEDESTRE };
Fase fase = VERDE;

void setup() {
  pinMode(PINO_BOTAO, INPUT_PULLUP);
  pinMode(PINO_VERDE, OUTPUT);
  pinMode(PINO_AMARELO, OUTPUT);
  pinMode(PINO_VERMELHO, OUTPUT);
}

void loop() {
  if (digitalRead(PINO_BOTAO) == LOW) pedido = true;
}'''
rows=''.join(f'<div style="display:flex;{"background:#fee2e2" if i==13 else ""}"><span style="width:42px;color:#94a3b8;text-align:right;padding-right:12px">{i+1}</span><span>{html.escape(l) or " "}</span></div>' for i,l in enumerate(code.split('\n')))
pins=''.join(f'<tr><td>{a}</td><td><b>{b}</b></td><td>{c}</td></tr>' for a,b,c in [('D2','PINO_BOTAO','SW1, para o GND'),('D8','PINO_VERDE','D1, por R2'),('D9','PINO_AMARELO','D2, por R3'),('D10','PINO_VERMELHO','D3, por R4'),('D11','PINO_PED_VERDE','D5, por R5')])
A=f'''<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body><div class="hd"><div class="ic"></div><div><b>MNote2</b><span>Semáforo  •  T-0007 Firmware  •  ATmega328P, 16 MHz</span></div></div>
<div class="row" style="background:#eff6ff;border-bottom:1px solid #bfdbfe;padding:9px 24px;justify-content:space-between;flex:none"><div><span class="pill pb">MultiProject</span>&nbsp; Fazendo a T-0007, passo 4 de 6: <b>corrigindo um erro de compilação</b></div><div class="row"><div class="btn">Ver a ficha</div><div class="btn">Parar</div></div></div>
<div class="main"><div class="sb"><div class="sec">ARQUIVOS</div>{li('n','semaforo.ino','Alterado')}{li('g','pinos.h','Da placa, rev. A')}<div class="sec" style="margin-top:12px">PASSOS</div>{li('g','Ler a placa','')}{li('g','Escrever o programa','')}{li('g','Conferir os pinos','')}{li('w','Compilar','1 erro, corrigindo')}{li('n','Simular','No MultiPhysics')}{li('n','Entregar','')}</div>
<div class="ct"><div class="card" style="flex:1;font-family:'DejaVu Sans Mono',monospace;padding:12px 0;white-space:pre;line-height:1.7">{rows}</div><div class="card" style="border-left:4px solid #dc2626"><b>Linha 14: a variável “pedido” não foi criada</b><br><span class="mu">Mensagem do compilador: 'pedido' was not declared in this scope</span><div class="row" style="margin-top:8px"><div class="btn">Ir até a linha</div><span class="mu">O agente vai criar a variável e compilar de novo. Tentativa 1 de 3.</span></div></div></div>
<div class="rp"><div class="row" style="justify-content:space-between"><div class="sec">PINOS DA PLACA</div><span class="pill pg">Conferem</span></div><table><tr><th>PINO</th><th>NOME</th><th>LIGADO A</th></tr>{pins}</table><div class="mu">Mudou a placa? O arquivo de pinos é refeito, e o que não bate aparece aqui.</div><div class="sec">MEMÓRIA</div>{li('g','Programa: 3,1 de 32 KB','10%')}{li('g','Variáveis: 0,2 de 2 KB','11%')}<div style="flex:1"></div><div class="btn off">Gravar na placa…</div><div class="mu">Gravar é sempre seu: escolha a porta e confirme. Antes, o programa precisa compilar.</div></div></div>
<div class="ft"><div><span style="color:#d97706">●</span> 1 erro de compilação. O agente está corrigindo.</div><div class="row"><div class="btn">Compilar</div><div class="btn s">Simular na placa</div></div></div></body></html>'''
if __name__=='__main__':
    with sync_playwright() as p:
        b=p.chromium.launch(); g=b.new_page(viewport={'width':1360,'height':880}); g.set_content(A); g.wait_for_timeout(150); g.screenshot(path=os.path.join(here,'tela_1_firmware.png')); b.close()
