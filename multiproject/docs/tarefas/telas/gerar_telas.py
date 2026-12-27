#!/usr/bin/env python3
"""Desenhos das telas propostas para o modo assistido (referencia visual das tarefas MA).
Uso: python3 gerar_telas.py   (precisa do playwright com Chromium; grava os .png ao lado)
Sao desenhos, nao capturas do programa. Os dados sao ilustrativos."""
import os
from playwright.sync_api import sync_playwright

CSS = """
*{box-sizing:border-box;margin:0;font-family:Inter,'Segoe UI',Arial,sans-serif}
body{width:1360px;height:880px;background:#f4f6fa;color:#0f172a;font-size:13px;display:flex;flex-direction:column;overflow:hidden}
.hd{height:72px;background:linear-gradient(90deg,#0f172a,#1e4091);color:#fff;display:flex;align-items:center;padding:0 24px;gap:14px;flex:none}
.hd .ic{width:36px;height:36px;border:2px solid #fff;border-radius:9px}.hd b{font-size:20px;display:block}.hd span{opacity:.8;font-size:12px}
.ph{height:46px;background:#fff;border-bottom:1px solid #e2e8f0;display:flex;align-items:center;padding:0 24px;gap:10px;flex:none}
.st{display:flex;align-items:center;gap:7px;color:#64748b}.st i{width:22px;height:22px;border-radius:50%;border:2px solid #cbd5e1;font-style:normal;font-size:11px;font-weight:700;display:flex;align-items:center;justify-content:center}
.st.ok i{background:#16a34a;border-color:#16a34a;color:#fff}.st.on{color:#0f172a;font-weight:700}.st.on i{background:#2563eb;border-color:#2563eb;color:#fff}
.ln{width:34px;height:2px;background:#cbd5e1}
.main{flex:1;display:flex;min-height:0}
.sb{width:214px;background:#fff;border-right:1px solid #e2e8f0;padding:16px 12px;flex:none;display:flex;flex-direction:column;gap:10px}
.nb{height:34px;border-radius:8px;background:#e8eefc;color:#1d4ed8;font-weight:600;display:flex;align-items:center;justify-content:center;border:1px solid #cfdcf9}
.nb.on{background:#2563eb;color:#fff}
.ct{flex:1;display:flex;flex-direction:column;min-width:0;padding:16px 20px;gap:12px}
.rp{width:336px;background:#fff;border-left:1px solid #e2e8f0;padding:16px;flex:none;overflow:hidden;display:flex;flex-direction:column;gap:10px}
.ft{height:66px;background:#fff;border-top:1px solid #e2e8f0;display:flex;align-items:center;justify-content:space-between;padding:0 24px;flex:none}
.msg{max-width:620px;padding:10px 14px;border-radius:12px;line-height:1.45}
.a{background:#fff;border:1px solid #e2e8f0;align-self:flex-start}.p{background:#2563eb;color:#fff;align-self:flex-end}
.card{background:#fff;border:1px solid #e2e8f0;border-radius:12px;padding:14px;line-height:1.45}
.btn{display:inline-flex;align-items:center;justify-content:center;height:34px;padding:0 16px;border-radius:8px;font-weight:600;border:1px solid #cbd5e1;background:#fff;white-space:nowrap}
.btn.s{background:#2563eb;color:#fff;border-color:#2563eb}.btn.l{background:#e8eefc;color:#1d4ed8;border-color:#cfdcf9}.btn.off{background:#e2e8f0;color:#94a3b8;border-color:#e2e8f0}
.row{display:flex;gap:10px;align-items:center}.sec{font-weight:700;font-size:12px;letter-spacing:.3px;color:#0f172a}.mu{color:#64748b}
.inp{border:1px solid #cbd5e1;border-radius:10px;background:#fff;padding:10px 12px;color:#94a3b8}
.dot{width:10px;height:10px;border-radius:50%;flex:none;margin-top:4px}.g{background:#16a34a}.w{background:#d97706}.n{background:#cbd5e1}.r{background:#dc2626}
.li{display:flex;gap:9px;line-height:1.35}.li small{color:#64748b;display:block}
.pill{white-space:nowrap;padding:2px 9px;border-radius:99px;font-size:11px;font-weight:700}.pg{background:#dcfce7;color:#166534}.pw{background:#fef3c7;color:#92400e}.pr{background:#fee2e2;color:#991b1b}.pb{background:#dbeafe;color:#1e40af}
table{border-collapse:collapse;width:100%}td,th{font-size:13px;padding:7px 9px;border-bottom:1px solid #e2e8f0;text-align:left;vertical-align:top}th{color:#64748b;font-size:11px}
.old{color:#94a3b8;text-decoration:line-through}.new{font-weight:700}
"""
def phases(on):
    n=['Entender','Documentar','Aprovar','Produzir','Pronto']; o=[]
    for i,x in enumerate(n):
        c='ok' if i<on else 'on' if i==on else ''
        o.append(f'<div class="st {c}"><i>{"✓" if i<on else i+1}</i>{x}</div>')
    return '<div class="ph">'+'<div class="ln"></div>'.join(o)+'</div>'
def side(on):
    it=['Conversa','1 Objetivo','2 Tarefas','3 Relações','4 Recursos','5 Cronograma','6 Acompanhar','7 Relatórios']
    return '<div class="sb">'+''.join(f'<div class="nb {"on" if i==on else ""}">{x}</div>' for i,x in enumerate(it))+'<div class="row" style="margin-top:8px"><div class="nb" style="flex:1">Novo</div><div class="nb" style="flex:1">Abrir</div></div><div class="nb">Salvar</div></div>'
def page(phase,nav,sub,center,right,foot,btns=''):
    return f'<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body><div class="hd"><div class="ic"></div><div><b>MultiProject</b><span>{sub}</span></div></div>{phases(phase)}<div class="main">{side(nav)}<div class="ct">{center}</div><div class="rp">{right}</div></div><div class="ft"><div>{foot}</div><div class="row">{btns}</div></div></body></html>'
def arm(c,k):
    j={0:'M20 92 L20 62 L62 34 L96 52',1:'M58 92 L58 60 L30 30 L88 26',2:'M20 20 L96 20 M58 20 L58 60 M46 60 L70 60'}[k]
    return f'<svg viewBox="0 0 116 100" style="width:100%;height:96px;background:#f1f5f9;border-radius:8px"><path d="{j}" stroke="{c}" stroke-width="9" fill="none" stroke-linecap="round" stroke-linejoin="round"/><rect x="8" y="90" width="100" height="5" fill="#94a3b8"/></svg>'
def li(c,t,s=''): return f'<div class="li"><div class="dot {c}"></div><div>{t}<small>{s}</small></div></div>'
refs=''.join(f'<div style="flex:1;border:{"2px solid #2563eb" if k==1 else "1px solid #e2e8f0"};border-radius:10px;padding:8px">{arm(c,k)}<b>{t}</b><br><span class="mu">{s}</span></div>' for k,c,t,s in [(0,'#0ea5e9','Articulado','2 juntas e garra'),(1,'#2563eb','Articulado curto','cotovelo alto'),(2,'#64748b','Pórtico','anda em trilhos')])
A=page(0,0,'Braço para tampinhas  •  rev. A  •  Assistido  •  salvo',
 f'''<div class="msg p">Quero um braço que pegue uma tampinha e coloque numa caixa.</div>
 <div class="msg a">Entendi: pegar uma tampinha num lugar fixo e soltar dentro de uma caixa. Separei três tipos que fazem isso. <b>Qual chega mais perto do que você imagina?</b></div>
 <div class="card" style="max-width:700px"><div class="row">{refs}</div><div class="mu" style="margin:10px 0">Desenhos ilustrativos: valem pela ideia, não pelas medidas.</div><div class="row"><div class="btn s">É este</div><div class="btn">Parecido, mas…</div><div class="btn">Nenhum destes</div></div></div>
 <div class="msg p">O segundo, mas sem os motores aparecendo.</div>
 <div class="msg a">Anotado: articulado, com os motores escondidos. Duas coisas que mudam o projeto: <b>quanto pesa a tampinha</b>, e o que ele faz <b>se não conseguir pegar</b>: tenta de novo, para ou avisa?</div>
 <div style="flex:1"></div><div class="row"><div class="btn l">Não sei</div><div class="btn l">Tanto faz, sugira</div><div class="btn l">Anexar imagem</div></div>
 <div class="row"><div class="inp" style="flex:1;height:58px">Escreva aqui. Enter envia, Shift+Enter pula linha.</div><div class="btn s" style="height:58px">Enviar</div></div>''',
 '<div class="row" style="justify-content:space-between"><div class="sec">O QUE JÁ SABEMOS</div><span class="pill pb">9 de 16</span></div><div class="sec mu">O QUE É</div>'+li('g','Para que serve','Pôr tampinhas numa caixa')+li('g','Onde vai ficar','Bancada, sobre a esteira')+li('n','Quem usa','')+'<div class="sec mu">FUNCIONAMENTO</div>'+li('g','O que acontece, em ordem','4 passos')+li('w','Quando dá errado','Perguntando agora')+'<div class="sec mu">ESPECIFICAÇÕES</div>'+li('w','Peso da peça','Perguntando agora')+li('g','Alcance','200 mm, dito por você')+li('g','Aparência','Referência confirmada')+li('n','Prazo e custo','')+'<div class="sec mu">COMO CONFERIR</div>'+li('n','Pronto quando…','')+'<div style="flex:1"></div><div class="btn off">Ver o entendimento</div><div class="mu">Faltam 7 itens. Clique num item para falar dele.</div>',
 '<span style="color:#d97706">●</span> Entendendo o projeto. Nada será produzido antes da sua confirmação.','')
C=page(2,0,'Braço para tampinhas  •  rev. A  •  Assistido  •  aguardando aprovação',
 '''<div class="card" style="flex:1;overflow:hidden;padding:22px 30px"><div class="row" style="justify-content:space-between"><div><div class="mu">Documentação do projeto  •  versão 3  •  27/12/2026</div><h2 style="font-size:20px;margin:6px 0 12px">Braço para tampinhas</h2></div><div class="row"><div class="btn">Comparar com a versão 2</div><div class="btn">Salvar em Word</div></div></div>
 <b>1. O que é</b><p style="margin:4px 0 12px">Braço de mesa que pega uma tampinha de 5 g num ponto fixo e solta numa caixa a 200 mm, sem ajuda da pessoa.</p>
 <b>2. Como funciona</b><p style="margin:4px 0 12px">1. Espera a tampinha no ponto de entrada.  2. Desce, fecha a garra e confere se pegou.  3. Sobe, gira e solta na caixa.  4. Se não pegou, tenta mais uma vez; se falhar, para e acende o aviso.</p>
 <b>3. Requisitos</b><table style="margin-top:6px"><tr><th>ID</th><th>REQUISITO</th><th>COMO CONFERIR</th><th>ORIGEM</th></tr><tr><td>RQ-01</td><td>Levantar peça de até 5 g com o braço esticado</td><td>10 ciclos seguidos sem deixar cair</td><td>Conversa, 27/12</td></tr><tr><td>RQ-02</td><td>Alcance de 200 mm a partir da base</td><td>Régua, da base ao centro da garra</td><td>Conversa, 27/12</td></tr><tr><td>RQ-03</td><td>Motores escondidos pela carcaça</td><td>Comparar com a referência RF-02</td><td>Referência RF-02</td></tr><tr><td>RQ-04</td><td>Tentar de novo uma vez e avisar se falhar</td><td>Tirar a tampinha e observar</td><td>Dúvida D-0002</td></tr></table></div>''',
 '<div class="sec">APROVAÇÃO</div><div class="row"><span class="pill pw">Aguardando 1 de 2</span></div>'+li('g','Bruno Lima','Aprovou a versão 3 no sistema, 27/12 às 10:12')+li('w','Carla Souza','Pedido há 2 horas')+'<div class="btn s">Informar que aprovou…</div><div class="btn">Ver o pedido enviado</div><div class="btn">Cancelar o pedido</div><div style="height:6px"></div><div class="sec">CONFERÊNCIA</div>'+li('g','Você confirmou','Versão 3, 27/12 às 9:40')+li('g','Viável','Parecer V-0002')+li('g','Sem dúvidas abertas','')+li('g','Sem contradições','')+'<div style="flex:1"></div><div class="mu">Enquanto espera, você pode ler e conversar. Se algo mudar, a versão nova volta para aprovação.</div>',
 '<span style="color:#d97706">●</span> Aguardando a aprovação de Carla Souza. A produção começa depois dela.','')
def par(n,t,c='g',s=''): return li(c,f'{n}. {t}',s)
D=page(3,2,'Braço para tampinhas  •  rev. A  •  Assistido  •  aprovado',
 '''<div class="row" style="justify-content:space-between"><div><h2 style="font-size:18px">T-0003  Antebraço</h2><span class="mu">Peça  •  MultiCAD  •  depende de T-0002  •  atende RQ-01, RQ-02 e RQ-03</span></div><div class="row"><span class="pill pw">Falta 1 ponto</span><div class="btn">Pedir ajuste…</div><div class="btn off">Liberar para o agente</div></div></div>
 <div class="card" style="flex:1;overflow:hidden;line-height:1.5"><b>5. Especificação</b><table style="margin:6px 0 14px"><tr><th>MEDIDA</th><th>VALOR</th><th>TOLERÂNCIA</th><th>ORIGEM</th></tr><tr><td>Comprimento entre eixos</td><td>92 mm</td><td>± 0,2 mm</td><td>RQ-02, cálculo C-01</td></tr><tr><td>Parede</td><td>2,4 mm</td><td>± 0,2 mm</td><td>Decisão D-0004</td></tr><tr><td>Alojamento do servo</td><td>23,0 × 12,4 mm</td><td>+ 0,2 mm</td><td>Catálogo, RF-05</td></tr></table>
 <b>7. Procedimento</b><p style="margin:4px 0 12px">Começar pelo eixo do cotovelo, que é a referência das outras medidas. Fazer o corpo por extrusão, com a parede numa medida nomeada, para poder mudar num lugar só…</p>
 <div style="border-left:4px solid #d97706;background:#fffbeb;padding:10px 14px;border-radius:0 8px 8px 0"><b>12. Critérios de aceite: falta um número</b><br>“A carcaça deve encaixar <u>bem firme</u>.” Quanto é firme? Sugestão: não abre com 5 N puxando pela borda.<div class="row" style="margin-top:8px"><div class="btn s">Usar a sugestão</div><div class="btn">Responder na conversa</div></div></div></div>''',
 '<div class="row" style="justify-content:space-between"><div class="sec">FICHA</div><span class="pill pw">13 de 14</span></div>'+par(1,'Contexto')+par(2,'Finalidade')+par(3,'Requisitos atendidos')+par(4,'Entradas')+par(5,'Especificação')+par(6,'Interfaces')+par(7,'Procedimento')+par(8,'Decisões e alternativas')+par(9,'Restrições e proibições')+par(10,'Riscos e erros comuns')+par(11,'Resultado esperado')+par(12,'Critérios de aceite','w','“bem firme” sem número')+par(13,'Quando parar e perguntar')+par(14,'Referências'),
 '<span style="color:#2563eb">●</span> 6 de 9 fichas prontas. O analista está escrevendo a T-0007.','<div class="btn">Pausar</div>')
Ep=page(3,0,'Braço para tampinhas  •  rev. A para B  •  Assistido  •  em revisão (parado)',
 '''<div class="card"><b>D-0005: O servo comprado é 2 mm mais largo que o do catálogo. O que muda?</b><br><span class="mu">Veio do MultiCAD, na T-0003.</span>  Resposta aprovada: <b>usar o servo comprado e alargar as peças.</b></div>
 <div class="card" style="flex:1;overflow:hidden"><div class="row" style="justify-content:space-between;margin-bottom:8px"><b>Impacto, atividade por atividade</b><span class="mu">3 de 9 conferidas</span></div><table><tr><th>ATIVIDADE</th><th>IMPACTO</th><th>O QUE MUDA</th><th>PRAZO</th><th>CUSTO</th><th></th></tr>
 <tr><td>T-0001 Base</td><td><span class="pill pg">Não muda</span></td><td class="mu">Não usa o servo</td><td>6 h</td><td>R$ 18</td><td>✓</td></tr>
 <tr><td>T-0002 Braço</td><td><span class="pill pw">Ajuste</span></td><td>Alojamento <span class="old">12,4</span> <span class="new">14,4 mm</span></td><td><span class="old">4 h</span> <span class="new">5 h</span></td><td>R$ 11</td><td>✓ aceito</td></tr>
 <tr><td>T-0003 Antebraço</td><td><span class="pill pr">Refazer</span></td><td>Largura <span class="old">18</span> <span class="new">20 mm</span>; a peça impressa não serve</td><td><span class="old">4 h</span> <span class="new">7 h</span></td><td><span class="old">R$ 9</span> <span class="new">R$ 18</span></td><td>✓ aceito</td></tr>
 <tr style="background:#eff6ff"><td><b>T-0004 Garra</b></td><td><span class="pill pw">Ajuste</span></td><td>Encaixe <span class="old">18,2</span> <span class="new">20,2 mm</span><br><span class="mu">Porque prende no antebraço.</span><div class="row" style="margin-top:8px"><div class="btn s">Aceitar</div><div class="btn">Mudar…</div><div class="btn">Não concordo</div></div></td><td><span class="old">3 h</span> <span class="new">4 h</span></td><td>R$ 7</td><td>agora</td></tr>
 <tr><td class="mu">T-0005 Montagem</td><td colspan="5" class="mu">Ainda não conferida</td></tr></table></div>''',
 '<div class="sec">ANTES E DEPOIS</div><table><tr><th></th><th>REV. A</th><th>REV. B</th></tr><tr><td>Término</td><td>15/01</td><td><b>16/01</b></td></tr><tr><td>Custo</td><td>R$ 312</td><td><b>R$ 321</b></td></tr><tr><td>Refazer</td><td></td><td><b>1 peça</b></td></tr><tr><td>Ajustar</td><td></td><td><b>2 fichas</b></td></tr></table><div class="mu">Parcial: faltam 6 atividades.</div><div style="flex:1"></div><div class="btn off">Aprovar a revisão B</div><div class="btn">Conversar sobre isto</div><div class="mu">A versão A fica guardada. Depois de aprovada, a produção continua de onde parou.</div>',
 '<span style="color:#d97706">●</span> Projeto parado pela dúvida D-0005. Faltam 6 atividades para conferir.','')
bars=''.join(f'<tr><td>{a}</td><td>{b}</td><td style="width:320px"><div style="margin-left:{x}px;width:{w}px;height:14px;border-radius:4px;background:{c}"></div></td></tr>' for a,b,x,w,c in [('T-0001','Base',0,70,'#16a34a'),('T-0002','Braço',70,60,'#16a34a'),('T-0003','Antebraço',130,70,'#d97706'),('T-0004','Garra',130,50,'#2563eb'),('T-0005','Montagem',200,50,'#94a3b8'),('T-0006','Simulação',250,50,'#94a3b8')])
F=page(3,2,'Braço para tampinhas  •  rev. A  •  Assistido  •  produzindo',
 f'<div class="row"><div class="btn s">Gantt</div><div class="btn l">Rede</div><div class="btn l">Quadro</div><div class="btn l">Equipe</div></div><div class="card" style="flex:1"><table><tr><th>ID</th><th>NOME</th><th>JANEIRO</th></tr>{bars}</table></div>',
 '''<div class="row" style="justify-content:space-between"><div class="row"><div class="btn s" style="height:28px;padding:0 12px">Conversa</div><div class="btn" style="height:28px;padding:0 12px">Propriedades</div></div><span class="mu">⤢</span></div>
 <div class="msg a"><span class="pill pb">MultiCAD, T-0003</span><br>Pediu o raio dos cantos externos. Já estava na documentação (RQ-03): <b>3 mm</b>. Respondi e completei a ficha. O trabalho continuou.</div>
 <div class="card" style="border-left:4px solid #d97706"><span class="pill pw">MultiCAD, T-0003, parado</span><p style="margin:8px 0">O servo comprado é 2 mm mais largo que o do catálogo. Isso não está no projeto, então preciso de você:</p><b>Usamos o servo comprado e alargamos as peças, ou trocamos o servo?</b><p class="mu" style="margin:8px 0">Alargar refaz 1 peça. Trocar atrasa até chegar o novo.</p><div style="display:flex;flex-direction:column;gap:6px"><div class="btn s">Alargar as peças</div><div class="btn">Trocar o servo</div><div class="btn">Quero falar sobre isso</div></div></div>
 <div style="flex:1"></div><div class="inp" style="height:58px">Escreva aqui…</div><div class="btn s">Enviar</div>''',
 '<span style="color:#d97706">●</span> Parado na T-0003: o MultiCAD tem uma pergunta para você.','')
if __name__=='__main__':
    here=os.path.dirname(os.path.abspath(__file__))
    with sync_playwright() as p:
        b=p.chromium.launch(); pg=b.new_page(viewport={'width':1360,'height':880})
        for n,h in [('tela_1_entender',A),('tela_2_documentacao_aprovacao',C),('tela_3_ficha',D),('tela_4_revisao',Ep),('tela_5_producao',F)]:
            pg.set_content(h); pg.wait_for_timeout(150); pg.screenshot(path=os.path.join(here,n+'.png'))
        b.close()
