# Tarefas do modo assistido do MultiProject

Fichas do que falta no modo assistido. Quem executa é o Claude (decisão do usuário em 27/12/2026); a outra IA cuida do MultiPhysics. Cada ficha se explica sozinha: não é preciso conhecer a conversa que as originou. Decisões do usuário (Marcelo) em 26 e 27/12/2026.

## Leia nesta ordem

1. Este arquivo.
2. [GUIA_DE_INTERFACE.md](GUIA_DE_INTERFACE.md): vale para **todas** as tarefas. A interface e a experiência de uso são a prioridade do usuário.
3. [../CONVERSA_COMO_CENTRO.md](../CONVERSA_COMO_CENTRO.md): a regra principal.
4. [../DOCUMENTACAO_DAS_TAREFAS.md](../DOCUMENTACAO_DAS_TAREFAS.md) e [../APROVACAO_DO_PROJETO.md](../APROVACAO_DO_PROJETO.md).
5. `AGENTS.md`, na raiz do repositório.
6. A ficha da tarefa da vez.

## O produto em um parágrafo

O MultiProject é um programa **instalado no computador** (Lazarus/Free Pascal, Windows e Linux; não é web) que gerencia projetos mecânicos e eletrônicos. No modo assistido, um analista de IA **conversa** com o desenvolvedor até entender tudo: o que é, como funciona, as especificações. Ele valida com imagens e exemplos, gera a documentação completa e, se preciso, espera um aprovador. **Só depois** cria as tarefas, com fichas muito detalhadas, chama os programas da suíte (MultiCAD, MakePCB, MultiPhysics e outros) e acompanha até o produto pronto. Se aparece uma dúvida na produção, volta ao projeto, confere o impacto atividade por atividade, repactua, sobe a revisão e continua.

## Pessoas

- **Desenvolvedor:** quem conversa com o analista. Conhece o problema, nem sempre os termos técnicos. Usa o programa no Windows, às vezes por voz ou com a atenção dividida com a oficina.
- **Aprovador:** decide se o projeto começa. Não participou da conversa e pode nunca ter aberto o programa.

## Tarefas, na ordem

| Tarefa | O que entrega | Depende de |
| --- | --- | --- |
| [MA00](MA00_PREPARACAO.md) Preparação | Ambiente repetido, textos com acento, nenhum botão cortado | |
| [MA01](MA01_IA_SEM_TRAVAR.md) IA sem travar a tela | Resposta em segundo plano, com cancelar | MA00 |
| [MA02](MA02_CONVERSA_NA_JANELA.md) Conversa dentro da janela | Conversa no centro ou ao lado, fases no topo | MA01 |
| [MA03](MA03_LEVANTAMENTO.md) Levantamento completo | O analista sabe o que falta; nada é gerado antes | MA02 |
| [MA04](MA04_DUVIDAS_NA_CONVERSA.md) Dúvidas e viabilidade na conversa | Acabam as janelas separadas | MA03 |
| [MA05](MA05_REFERENCIAS.md) Imagens e referências | Confirmar, recusar ou pedir mudança | MA03 |
| [MA06](MA06_CONTRADICOES.md) Contradições | O que não combina é mostrado antes de fechar | MA03 |
| [MA07](MA07_DOCUMENTACAO.md) Documentação do projeto | Documento completo, com versão, e confirmação | MA04, MA05, MA06 |
| [MA08](MA08_APROVACAO.md) Aprovação opcional | Parâmetros, pedido, espera e resposta | MA07 |
| [MA09](MA09_FICHAS.md) Tarefas com fichas detalhadas | Uma por vez, com conferência | MA08 |
| [MA10](MA10_REPACTUACAO.md) Repactuação na revisão | Antes e depois por atividade | MA09 |
| [MA11](MA11_PRIMEIRO_AGENTE.md) Primeiro agente | MultiCAD executa e devolve dúvida | MA09, MA10 |
| [MA12](MA12_APROVADOR_NO_SISTEMA.md) Aprovador no sistema | Entrada própria e aprovação direta | MA08 |

Faça na ordem. As fichas têm o prefixo MA, de modo assistido. No máximo **duas por vez**, e só se uma não depender da outra. MA04, MA05 e MA06 podem ser feitas em pares.

## O que já existe (27/12/2026)

| Parte | Onde |
| --- | --- |
| Documento do projeto, desfazer, `.mproj` | `src/core/multiproject_document.pas`, `src/io/multiproject_json.pas` |
| Janela principal (3.300 linhas, montada em código, sem `.lfm`) | `src/app/multiproject_main.pas` |
| Pergunta Manual ou Assistido | `src/app/multiproject_newdlg.pas`; gravado em `options.mode` |
| Conversa dentro da janela e fases (MA02) | `src/app/multiproject_chat.pas`, `src/core/multiproject_phase.pas`, `src/integration/multiproject_analyst.pas` |
| Dúvidas, revisão em cascata, viabilidade | `multiproject_decisiondlg.pas`, `multiproject_review.pas`, `multiproject_feasibility*.pas` |
| Bloqueio único do assistido | `TPJProject.DecisionLock`: devolve o motivo, ou vazio |
| Pedir à IA e conferir a resposta, com até 3 tentativas | `PJAskChecked` em `multiproject_aidlg.pas` |
| Gerar tarefas com IA (raso, todas de uma vez) | `src/integration/multiproject_ai_contract.pas` |
| Arquivo entregue às ferramentas (`.task.json`) | `src/integration/multiproject_taskctx.pas` |
| Vistas Gantt, Rede, Quadro e Equipe | biblioteca CHATGPT, `AI Project` |

Os caminhos começam em `multiproject/`, salvo indicação.

## Regras do código

- **Biblioteca CHATGPT do usuário primeiro.** Procure lá (`github.com/marcelomaurin/CHATGPT`) antes de criar. O que servir a outros programas nasce nela, no ramo `main`, com teste em `tests/`, entrada no pacote `.lpk`, no `README.md` da pasta e no `CHANGELOG.md`; depois é copiado, idêntico, para `third_party/chatgpt/`. Use um clone próprio, atualizado do `main`; no computador do usuário, não mexa em `C:\projetos\maurinsoft\CHATGPT`, que está noutro ramo com trabalho em andamento. Sem tela: `pacote/AI Project Core`. Com tela: `pacote/AI Project`.
- Trabalhe no ramo `fila` do multicnc. Cada tarefa pronta vai para o GitHub na hora. Antes de começar, atualize o ramo e preserve o que não é seu.
- **Toda mudança no projeto passa por `BeginChange` e `EndChange`**, um passo de desfazer por ação da pessoa.
- **Ler resposta da IA nunca muda o projeto.** A resposta é conferida contra um contrato JSON com `format` e `schema_version`; o que muda o projeto é o clique ou o sim da pessoa.
- Campo novo no `.mproj`: arquivo antigo continua abrindo; valor desconhecido recusa o arquivo inteiro sem mexer no documento aberto; ida e volta grava o mesmo texto.
- Todo bloqueio passa por um lugar só (`DecisionLock`). Não espalhe condição pela tela.
- **O modo manual não muda.** Todo teste dele continua passando.
- Nada do MultiProject move máquina, liga laser ou abre porta serial.
- Chave e senha nunca vão para o `.mproj`, para o registro nem para mensagem de erro.
- Não invente dado. O que não souber, pergunte ao usuário.

## Compilar e testar

Windows, na raiz: `C:\lazarus\lazbuild.exe multiproject\src\app\multiproject.lpi`.

Linux (precisa de `lazarus xvfb libgtk2.0-dev libcurl4-openssl-dev`):

```
lazbuild --ws=gtk2 multiproject/src/app/multiproject.lpi
lazbuild --ws=gtk2 multiproject/tests/test_multiproject_ui.lpi
xvfb-run -a -s '-screen 0 1400x900x24' multiproject/tests/test_multiproject_ui --shot /tmp/tela_
bash tests/run_all.sh multiproject
lazbuild --ws=nogui multiproject/tests/test_multiproject_ai_http.lpi
python3 multiproject/tests/fake_llm_server.py multiproject/tests/test_multiproject_ai_http
```

Referência depois da MA00 (27/12/2026), no Linux: tela 187 verificações, regras na tela 34, ferramentas (`test_multiproject_toolctx`) 7, estados 132, núcleo 112, custos 154, grafo 88, vínculos 86, recursos 116, regras 145, cronograma 82, IA 24. Com a tradução, entrou `test_multiproject_i18n`, hoje 357; com a MA01, `test_multiproject_ask`, 110 (rode com `python3 tests/fake_llm_server.py tests/test_multiproject_ask`). Nenhum desses números pode cair. **Texto novo:** passa por `PJT`, entra em `src/app/multiproject_i18n.txt` nos 11 idiomas e a unidade é gerada de novo. Para testar a escala de 150%, use `-s '-screen 0 2100x1400x24 -dpi 144'`.

## Como testar a experiência

Teste que passa não basta. Em cada tarefa:

1. Rode com `--shot` e **olhe cada imagem**. Procure texto cortado, desalinhado, sem acento ou sem contraste.
2. Olhe em 1024 x 768, em 1360 x 880 e com a escala do Windows em 125% e 150%.
3. Faça a jornada da ficha inteira só com o teclado.
4. Provoque o erro: IA fora do ar, resposta fora do contrato, arquivo sem permissão, texto muito longo.
5. Confira o vazio, o primeiro uso e o projeto grande.

Dentro do teste, a condição vai no `Check`. Um `if` que pula o bloco esconde a falha.

## O que entregar em cada tarefa

- código e testes no `fila` (e na CHATGPT, se for o caso);
- capturas dos estados pedidos na ficha, em `multiproject/docs/tarefas/entregas/<tarefa>/`;
- um registro em `entregas/<tarefa>/ENTREGA.md`: o que mudou, os comandos com a linha `PASS`, o que não foi testado e o que ficou diferente da ficha, com o motivo;
- `../TAREFA.md` e `../ARCHITECTURE.md` atualizados;
- no Windows, `bin/multiproject.exe` recompilado. Se não puder, diga.

Uma tarefa só está pronta quando todos os itens de "Pronto quando" foram demonstrados.

## Quando parar e perguntar ao usuário

- a ficha contradiz outro documento, ou duas partes dela não combinam;
- a solução pede mudar o modo manual, o formato das ferramentas ou uma decisão registrada;
- a tela desenhada não funciona na prática e você precisa mudar a jornada, e não só um detalhe;
- falta dado que só ele tem.

Pergunte uma coisa por vez, com as opções e o que cada uma causa. Detalhe de cor, espaço ou nome interno, decida e registre.

## Como as fichas foram escritas

Seguem as 14 partes de `DOCUMENTACAO_DAS_TAREFAS.md`, com a parte de interface aberta em jornada, tela, estados e textos. As telas em [telas/](telas/) são **desenhos propostos**, com dados ilustrativos, e não capturas. O que veio do usuário está nos três documentos citados no começo; medidas, textos e desenhos são proposta e podem melhorar, desde que a jornada continue de pé.
