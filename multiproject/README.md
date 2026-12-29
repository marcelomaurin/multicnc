# MultiProject — gerenciador de projetos mecânicos e eletrônicos

> **Estado:** primeira versão no setup 015 (21/10/2026): fases 0 a 4 prontas (documento
> `.mproj`, grafo de tarefas com vínculos TI/II/TT/IT, calendários, cronograma pelo caminho
> crítico, tela no padrão da suíte e registro na MultiSuite) e os recursos da fase 7
> (pessoas, máquinas e materiais, atribuições, superalocação, nivelamento e vista Equipe).
> O **setup 016 (22/10)** acrescenta a integração com arquivos e as regras/modelos
> das fases 5 e 6. [Notas da edição](../docs/SETUP_016.md).
> As próximas etapas estão em [docs/TAREFA.md](docs/TAREFA.md).

## Vínculo com ferramentas (fontes de 22/10/2026)

Na página da tarefa, **Vincular arquivo** associa o documento; **Verificar arquivo**
mostra o diagnóstico. **Abrir na ferramenta** propõe um caminho dentro do projeto
salvo e envia as especificações e entradas em `<artefato>.task.json`. MultiCAD e
MakePCB mostram essas especificações e Ctrl+S usa o caminho proposto por `--new`.

O MultiProject acompanha tamanho, data e SHA-1 ao voltar à janela e a cada 2 segundos
com ela ativa. Alterações em arquivos prontos pedem revisão e desatualizam as
sucessoras diretas que os consomem; o aviso mostra toda a cadeia. Concluir exige
artefato verificado para os tipos que o usam. G-code de fabricação abre no MultiCNC
com `--file`; posicionamento e execução ficam no MultiCNC.

Integração incluída no setup 016. Testes Win64 concluídos; resultados Linux registrados
em [TAREFA.md](docs/TAREFA.md).

## IA no projeto (19/12/2026)

Os comandos de IA dos menus **Tarefas** e **Projetos** reúnem o trabalho com o modelo de linguagem da biblioteca CHATGPT:

- **Configurar IA...** escolhe provedor (OpenAI, Claude, Gemini, Ollama, LM Studio e outros),
  modelo, endereço e chave. A configuração fica no `chatgpt.ini` do usuário, fora do `.mproj`,
  e o botão **Testar** confere a conexão antes de salvar.
- **Gerar tarefas com IA** (botão *Gerar IA*) divide o objetivo em tarefas com especificação
  técnica, critérios de aceite e duração. Se a resposta não cumprir o contrato, o pedido é
  repetido com o erro encontrado (até 3 tentativas) e a proposta entra na lista SUGESTÕES.
- **O que faço agora?** (botão *Agora?*, Ctrl+F1) envia o estado do projeto (tarefas prontas
  para começar, bloqueadas, atrasadas, artefatos com erro e o último resultado de máquina) e
  devolve o próximo passo, os riscos e ajustes de duração, que só são aplicados com
  confirmação. Sem IA configurada, mostra o mesmo resumo calculado no próprio MultiProject.
- No MultiCAD, **Modelar peça por IA** já abre com o nome, a descrição, a especificação
  técnica e os requisitos da tarefa que abriu o arquivo.

## Usinagem de peça no MultiCAM

Uma tarefa de usinagem com o item `ferramenta_sugerida = MultiCAM` abre no MultiCAM em vez do
MakeRouter. A malha exportada do MultiCAD ao lado do `.mcad` (`.stl`, `.obj`, `.step` ou
`.3mf` com o mesmo nome) chega como entrada; o MultiCAM preenche largura, comprimento e
profundidade pela caixa envolvente da peça, e os itens `largura`, `comprimento`, `espessura`,
`diametro_ferramenta`, `avanco`, `mergulho` e `rpm` da especificação têm a palavra final.
**Validar e exportar G-code** grava direto no arquivo da tarefa, com o cabeçalho da suíte
(máquina router, material, limites, ferramenta e zero), pronto para ser verificado e aberto
no MultiCNC. O MultiCAM reconhece o contorno externo real, os furos, os recortes passantes e os
bolsões de fundo plano da peça (usinagem de 2,5 eixos; ver `multicam/README.md`).

## Regras e modelos (fase 6)

**Gerar tarefas** propõe fabricação, compra, montagem, validação, liberação e
fechamento pelas regras A01 a A08. Aceite ou recuse uma ou várias propostas na
lista **SUGESTÕES**; Ctrl+Z desfaz o lote. A origem é preservada no `.mproj`, e
repetir a geração não duplica as sugestões, inclusive as recusadas.

A página **Objetivo** oferece **Novo a partir de modelo...** e a opção de exigir
liberação antes de fabricar. Na página de uma tarefa de torno, **Gerar folha de
torno...** prepara e vincula a folha Markdown a partir da especificação técnica.

- [Guia rápido](../docs/Manuals/MultiProject_Guia_Rapido.md)
- [Motor DC inicial](examples/motor_dc_inicial.mproj) e [plano completo](examples/motor_dc.mproj)
- [Modelos de projeto](../models/multiproject/README.md)

## Recursos e conflitos

- **Pessoas** (os usuários da equipe, com função e e-mail), **máquinas** (router, laser,
  impressora 3D, torno; importadas do cadastro do MultiCNC), **materiais** e **IA**, cada um
  com unidades máximas (100% = uma pessoa ou máquina) e calendário.
- Atribuição na página da tarefa, na coluna **Recursos** do Gantt (`Ana; Ender-3; Bruno[50%]`,
  como no Project) ou arrastando a barra na vista **Equipe**.
- O **Validar** confere máquina × tipo de tarefa: impressão pede impressora, corte e arte
  laser pedem laser, placa aceita laser ou router.
- **Superalocação**: quando um recurso tem mais trabalho que as unidades no mesmo período, o
  aviso diz o recurso, o período e as tarefas ("Ana superalocado de 26/10/2026 08:00 a 12:00:
  T-0002, T-0003 e T-0004 ao mesmo tempo"). A vista Equipe hachura o período em vermelho.
- **Nivelar recursos** (etapa 5) atrasa as tarefas pela prioridade e pela margem até cada
  recurso fazer uma coisa por vez; **Limpar nivelamento** volta às datas originais.

O **MultiProject** é a porta de entrada da MultiSuite para quem quer **construir algo**, e
não apenas desenhar uma peça. O usuário define um **objetivo** (por exemplo, *construir um
motor*). Uma pessoa ou a IA divide esse objetivo em **tarefas**: peças mecânicas, placas
eletrônicas, montagem, validação, fabricação e teste. Cada tarefa se liga às outras por um
**grafo de dependências** e, quando for o caso, a um **arquivo de outra ferramenta da suíte**.

A referência funcional é o **Microsoft Project** (EAP, vínculos, caminho crítico, recursos,
linha de base e acompanhamento). Não é uma cópia: o MultiProject segue o padrão visual e a
divisão de papéis da MultiSuite e acrescenta o que o Project não tem, que é saber **qual
ferramenta faz cada tarefa e quando o arquivo dela está pronto**.

## Papel na suíte

| O MultiProject faz | O MultiProject não faz |
|---|---|
| Objetivo, EAP, tarefas, grafo, cronograma, recursos, custos e acompanhamento | Modelar peça (MultiCAD), desenhar placa (MakePCB), montar (MultiAssembly) |
| Abre a ferramenta certa para cada tarefa e vincula o arquivo gerado | Gerar percurso, fatiar ou simular |
| Sugere as tarefas seguintes (montagem, validação, fabricação) | Enviar comando para máquina: isso é só do MultiCNC |
| Usa as máquinas cadastradas no MultiCNC como recursos | Alterar o cadastro de máquinas |

## Tipos de tarefa e ferramenta vinculada

| Tipo de tarefa | Ferramenta | Arquivo vinculado |
|---|---|---|
| Peça mecânica | MultiCAD | `.mcad` |
| Eletrônica (placa) | MakePCB | `.mpcb` + pasta Gerber/Excellon |
| Montagem (ligação entre as peças) | MultiAssembly | `.massembly` |
| Teste e validação | MultiPhysics | `.mphys` |
| Impressão 3D | MultiSlicer → MultiCNC | `.mslice` + G-code |
| Usinagem CNC Router | MakeRouter (madeira e similares) ou MultiCAM (peça mecânica) → MultiCNC | `.mrouter` ou G-code |
| Corte laser | LaserArt (camada de corte) → MultiCNC | `.lart` + G-code |
| Arte laser (gravação) | LaserArt → MultiCNC | `.lart` + G-code |
| Usinagem de torno | sem ferramenta na suíte: folha de processo manual ([D7](docs/TAREFA.md#decisões-para-o-marcelo)) | desenho + folha de processo |
| Impressão de placa | LaserPCB ou RouterPCB → MultiCNC | G-code |
| Montagem física, teste funcional, compra, tarefa geral, marco | nenhuma | checklist e anotações |

## Exemplo: construir um motor DC didático

```mermaid
flowchart LR
  OBJ([Objetivo: motor DC 12 V])
  C1[T-0002 Carcaça - MultiCAD]
  C2[T-0003 Eixo - MultiCAD]
  C3[T-0004 Base MDF - MultiCAD]
  E1[T-0005 Driver ponte H - MakePCB]
  A1[T-0010 Montagem virtual - MultiAssembly]
  V1[T-0011 Validação - MultiPhysics]
  M1{{M-0012 Liberado p/ fabricação}}
  F1[T-0020 Imprimir carcaça - Ender-3]
  F2[T-0021 Tornear eixo]
  F3[T-0022 Cortar base - laser]
  F4[T-0023 Gravar logo - laser]
  F5[T-0024 Fabricar placa - LaserPCB]
  MF[T-0030 Montagem física]
  TF[T-0031 Teste funcional]
  FIM{{M-0032 Objetivo concluído}}
  OBJ --> C1 & C2 & C3 & E1
  C1 & C2 & C3 & E1 --> A1 --> V1 --> M1
  M1 --> F1 & F2 & F3 & F5
  C1 --> F1
  C2 --> F2
  C3 --> F3
  E1 --> F5
  F3 --> F4
  F1 & F2 & F4 & F5 --> MF --> TF --> FIM
```

O exemplo gerado contém **15 tarefas e 21 vínculos**, incluindo a entrega de arquivos do projeto à fabricação.
As quatro tarefas de projeto correm **em paralelo**. A montagem virtual só começa quando
todas ficam prontas (vínculo término-início). As fabricações correm em paralelo **em
máquinas diferentes**. A gravação do logo vem **encadeada** depois do corte da base, porque as
duas usam o mesmo laser e a mesma chapa. O MultiProject gera sozinho as tarefas de montagem,
de validação e de fabricação; o usuário confirma cada uma antes de entrar no plano.

## Documentação

| Documento | Conteúdo |
|---|---|
| [../docs/MULTIPROJECT.md](../docs/MULTIPROJECT.md) | Especificação consolidada na pasta `docs` da suíte |
| [docs/TAREFA.md](docs/TAREFA.md) | Decisões, etapas de implementação, critério de pronto e riscos |
| [docs/REQUISITOS.md](docs/REQUISITOS.md) | Requisitos funcionais: Microsoft Project item a item e requisitos próprios da suíte |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Modelo de dados, grafo, cronograma, formato `.mproj`, integração e IA |
| [docs/LAYOUT.md](docs/LAYOUT.md) | Tela no padrão da MultiSuite: etapas, vistas, painel e rodapé |
| [docs/AI_GUIDE.md](docs/AI_GUIDE.md) | Regras para IA que alterar este módulo |


## Evolução paralela com Planejador e acesso pela nuvem (30/10/2026)

**Requisito futuro, ainda não implementado.** MultiProject (MultiCNC) e Planejador (EngenhariaArquitetura) evoluem em paralelo com capacidades de gerenciamento equivalentes e propósitos distintos. MultiProject continua ligado a projetos mecânicos, eletrônicos e de fabricação; Planejador continua voltado a arquitetura e engenharia civil. Não unir repositórios nem formatos `.mproj` e `.plan.json`.

**Paridade:** o MultiProject já dispõe de Gantt, rede, Quadro/Kanban e visão Equipe, além de recursos, atribuições, nivelamento e custos no código. O Planejador dispõe atualmente de Gantt e rede e deve receber as demais visões e recursos. Calendário visual e Linha do tempo (Timeline) continuam pendentes no MultiProject (fase 8), assim como linhas de base e relatórios avançados; desenvolver essas capacidades também no Planejador.

> **Decisão do usuário (27/12/2026):** o MultiProject é um programa instalado no computador, não uma aplicação web. O que esta seção disser sobre portal ou interface web não será feito; o banco PostgreSQL continua.

**Multi-projeto e nuvem:** novo requisito comum para os dois aplicativos. Projetar banco PostgreSQL capaz de guardar pelo menos 20 projetos independentes, com dados segregados por organização e projeto e painéis de portfólio. Desktop Lazarus e futuro site web deverão acessar os mesmos projetos por API HTTPS autenticada, sem conexão direta pública ao PostgreSQL. Manter importação/exportação local, controle de acesso, histórico, revisões e conflito de edição; prever sincronização e cache offline. Compartilhar contratos e componentes gerais quando fizer sentido, preservando os domínios de cada suíte.

**Pendências:** definir modelo relacional multi-projeto, API, conectores de persistência, portal web, Gantt/Timeline consolidados e testes de isolamento, autorização, concorrência e recuperação. **Esta seção apenas documenta a direção e não afirma implantação ou teste realizado.**


> **Desde 28/12/2026** o banco é um só para todo o MultiCNC, em `banco.ini`, com tela em **Projetos, Banco de dados do MultiCNC**. Veja `docs/BANCO_DE_DADOS.md`. `config/postgres.ini`, citado abaixo, só vale enquanto `banco.ini` não existir.

## PostgreSQL: inicialização opcional e múltiplos projetos (base inicial — 30/10/2026)

A estrutura `sql/migrations/` contém **seis scripts numerados**: organizações, projetos, tarefas, dependências, recursos e atribuições. Em cada abertura do desktop, a unidade `src/io/multiproject_pg_bootstrap.pas` procura a configuração `config/postgres.ini` **junto ao executável** (ou no caminho indicado em `MULTIPROJECT_DB_CONFIG`). Se `enabled=true`, abre PostgreSQL e executa apenas migrações ainda não registradas em `multiproject.schema_migrations`. Cada migração tem uma transação e bloqueio de concorrência; uma falha reverte a migração e mostra aviso, sem excluir o projeto JSON local.

**Preparação de uma instalação:** crie antes um banco PostgreSQL vazio (ex.: `projetos`) e um usuário de aplicação com permissão de criar o schema/tabelas na primeira inicialização; após o provisionamento, use uma conta de operação com privilégios restritos. Copie `config/postgres.example.ini` para `config/postgres.ini` **na pasta do executável** (ex.: `bin/config/postgres.ini` em um instalador) e ajuste `host`, `port`, `database`, `user`, `schema` e `enabled=true`. A senha vem da variável de ambiente `MULTIPROJECT_DB_PASSWORD`; `postgres.ini` é ignorado pelo Git. Opcionalmente use `MULTIPROJECT_DB_CONFIG` apontando para um INI privado. Distribua também `sql/migrations/` ao lado do executável ou defina `migrations_dir` absoluto.

A conexão usa `SQLDB` e `PQConnection` padrão do Free Pascal, que requer a biblioteca cliente `libpq` do PostgreSQL disponível no sistema. O MNote2 foi referência para configuração, interface PostgreSQL e bibliotecas Windows/Linux; seus binários legados não foram copiados sem checagem de versões, dependências e licenças. No servidor da nuvem, os clientes devem futuramente acessar uma **API HTTPS**, não a porta 5432 exposta publicamente.

**Estado funcional exato:** scripts, inicialização opt-in e CRUD de **documentos de projetos** no PostgreSQL publicados (armazenamento JSONB), sem migração automática dos arquivos `.mproj`. O modo arquivo segue independente e utilizável sem conexão. A interface do banco permite selecionar e abrir projetos separados, mas ainda não traz portfólio consolidado, CRUD relacional de tarefas/recursos, API nem site web. Compilação e teste com PostgreSQL real ainda pendentes.


## PostgreSQL opcional: operações de projeto no desktop (30/10/2026)

**O modo de arquivos permanece independente e é o padrão.** Nenhum banco é necessário para criar, abrir e salvar projetos locais. Só há conexão PostgreSQL se existir `config/postgres.ini` com `enabled=true`, ou se a variável de ambiente do arquivo de configuração apontar para um INI habilitado.

O desktop passou a oferecer, em **Projetos > Nuvem (opcional)**, operações explícitas para **listar/abrir projetos do banco, gravar um novo projeto ou atualizar o projeto já aberto, e excluir com confirmação**. A unidade `src/io/multiproject_pg_store.pas` conserva cada documento completo em `projects.document` (JSONB); `organizations` isola o contexto inicial e o banco comporta vários projetos, cada um com UUID próprio. A atualização verifica `revision`; conflito com outra sessão recusa sobrescrita silenciosa. A exclusão no banco não remove arquivos de disco.

No MultiProject, os comandos da barra lateral Novo/Abrir trabalham com .mproj locais; quando um registro do banco estiver aberto, Salvar atualiza o banco, e Projetos > Salvar cópia em arquivo permite exportar o projeto para disco.

**Limites e segurança:** a integração publicada salva o **JSON completo** do projeto no campo JSONB; as tabelas relacionais de tarefas, dependências e recursos ainda não são alimentadas nem consultadas pelo desktop. Falta integrar buscas e indicadores nessas tabelas, implementar autenticação/autorizações por usuário, API HTTPS para uso em nuvem e interface web. A conexão direta PostgreSQL deve ficar restrita a ambiente local ou rede privada confiável; não exponha a porta PostgreSQL à internet. O instalador precisa disponibilizar o cliente `libpq` compatível com cada plataforma. Sem compilação ou teste com PostgreSQL real nesta revisão.

## Conversa do modo assistido (28/12/2026)

Regras depois do primeiro teste real. O usuário gosta das perguntas; o que incomodou foi a pergunta irrelevante, a repetida e o pedido que não chegava às tarefas.

- O assunto `result` ("O que vai ser feito") guarda o pedido inteiro numa frase e é refeito a cada fala. É ele que vira o objetivo, e não a finalidade. Projeto já confirmado antes disso não ganha o assunto e continua confirmado.
- Só `result`, `purpose` e `done_when` exigem a fala da pessoa para não se aplicar. O resto o analista resolve sozinho, com o motivo.
- Assunto perguntado e respondido não é perguntado de novo em seguida: a conferência recusa. "Decida o resto por mim" encerra as perguntas, e a resposta tem de resolver tudo.
- O que o analista escolhe entra na hora como estimativa, sem um clique para cada valor, e aparece separado no resumo. O que a pessoa respondeu só muda com o sim dela, ou quando ela mesma diz o valor novo.
- O que ela especificou (número, material, assunto próprio) e não virou requisito vira ao confirmar. Se ela pediu impressão 3D, a lista de tarefas sem peça `print3d` é recusada.
- Do resumo às fichas: "Está certo", "Aceitar e escrever a documentação", ler e confirmar, "Não precisa" (aprovação), "Aceitar e escrever as fichas". Cada cartão diz a etapa.
- Resposta vazia porque o modelo gastou o limite pensando: o pedido se repete com o dobro do limite e do tempo, até 32000. Se ainda assim faltar uma ficha, as outras seguem e a conversa diz qual ficou.
- **O programa nunca refaz nada sozinho.** Quando a leitura das fichas ou uma revisão acha algo a melhorar, um cartão só diz tudo o que faltou e pergunta: "Continuar como está" ou "Refazer numa segunda revisão". Continuar libera as fichas para a execução e não volta aos mesmos pontos.
- A ficha sempre vem inteira. A dúvida que sobrar entra nela com uma sugestão; não vira decisão pendente e não trava o projeto.
- A ficha só envelhece quando muda algo que ela cita, e não por qualquer mudança no projeto.
- Impressora não se pergunta. As máquinas vêm do cadastro do MultiCNC (nome, tipo e área de trabalho), só para leitura; sem cadastro, valem 220 x 220 x 250 mm e bico de 0,4 mm.
- Antes de cada pedido o programa confere se o endereço da IA atende (`PJCanReach`, até 10 s). Sem conexão, avisa logo e oferece "Tentar de novo". No Windows a recusa só aparecia depois do tempo limite inteiro.
- Mensagem do analista: até 160 letras, uma pergunta direta, sem recapitular.
- Sem agente no MultiCAD instalado, cada peça liberada ganha um cartão com "Abrir no MultiCAD", que abre o programa com a tarefa.
- Prompt: junte os dados com `PJPromptData(O)`, nunca `'texto' + O.AsJSON`. No Windows a segunda forma manda os acentos quebrados para a IA.

### Passo a passo (assistente)

Pedido do usuário no terceiro teste: um assistente que vai avançando até a execução e a finalização do projeto.

- Seis etapas fixas na barra de cima: Entender, Documentar, Aprovar, Tarefas, Executar, Finalizar. Quem calcula a etapa é `PJPhase`; nada disso é gravado, menos `finished` (`at`, `by`) no `.mproj`, que é opcional.
- O rodapé do assistido tem "Voltar", "Avançar" e uma linha só: a etapa e o próximo passo, ou o que falta. O modo Tradicional não muda.
- "Avançar" aperta o botão principal do cartão da etapa. Ele **nunca** escolhe pela pessoa: permissão, aprovação, conflito, dúvida e "refazer ou continuar" pedem o clique no cartão, e o rodapé diz isso. "Voltar" só mostra a etapa anterior, sem desfazer.
- "Pode implementar", "pode seguir" e parecidas valem como "Avançar" (`PJWantsGo`: a frase inteira tem de ser desse tipo).
- O analista disse "Pronto" ou não perguntou mais nada: o programa fecha o levantamento (`PJCloseSurvey`). O que não foi perguntado sai como `not_applicable` com a base `PJ_NOT_ASKED`, aparece como "não perguntei" no painel e não ocupa linha no resumo nem na documentação. **Resumo na tela nunca depende de a IA preencher tudo.**
- Tarefas acaba quando a primeira ficha é liberada. Executar mostra uma tarefa por vez, peça e fabricação antes de conferir e montar, com "Pedir ao MultiCAD" ou "Abrir no ...". Tarefa que termina em arquivo só se conclui com o arquivo.
- "Conferi, concluir a tarefa" registra os critérios com o nome e a data de quem conferiu.
- No assistido, projeto sem tarefa de estudo não tem o marco "Liberado para fabricação": quem libera é a pessoa, na ficha. Havendo o marco, vale o marco.
- "Finalizar o projeto" mostra os pontos a conferir, grava quem e quando, e dá para reabrir.

### Peça feita pelo MultiCAD

- O cartão mostra um registro ao vivo, com a hora de cada passo, e o rodapé conta há quanto tempo está nele. Vem dos `status` do MultiCAD (`docs/MENSAGENS_ENTRE_PROGRAMAS.md`).
- "Espera você na janela dele", "parou de dar sinal" e "fechou" são três avisos diferentes. Sem sinal não quer dizer fechado: quando ele volta a responder, o cartão volta sozinho. Enquanto o programa abre, o sinal de saída de uma janela antiga não conta.
- O script fica guardado na tarefa (`artifact.script`), com "Ver o script" no cartão, no menu e na página da tarefa.
- **Botão direito** numa tarefa do MultiCAD, no Gantt, na rede, no quadro ou na equipe: "Gerar com IA" ou "Gerar de novo com IA", nos dois modos. Quando não dá, o menu diz por quê. No Tradicional o andamento abre numa janela (`multiproject_agentwindow.pas`). Quem guarda o script anterior é o MultiCAD.

### Tarefa feita pela IA fecha sozinha

Regra do usuário (29/12/2026): se a IA fez a tarefa e o executor terminou, o fechamento é automático; caso contrário, não. Vale nos dois modos.

- Fecha quando o arquivo confere, nenhuma medida pedida está errada ou faltando e o executor não declarou diferença. Quem decide é `TPJAgentDesk.CloseAlone`.
- Não fecha, e chama a pessoa: medida errada ou faltando, diferença declarada, arquivo com problema, falha ou queda, dúvida aberta e ficha que mudou enquanto ele desenhava.
- Tarefa feita por pessoa continua com "Conferi, concluir a tarefa".
- O registro fica em `agent_result` (`auto`, `accepted_by`, `criteria`). O critério que só se vê na peça pronta **não** vira conferido: fica dispensado, com o motivo escrito, e a lista aparece no cartão de finalizar o projeto.
- A última que fechou continua inteira na conversa, com a imagem, "Pedir ajuste…" e "Abrir no MultiCAD". Pedir de novo devolve os critérios a pendentes.
- Desfazer reabre a tarefa, e aquele resultado não fecha mais sozinho (`agent_undone`).
- No Assistido, a próxima peça com ficha liberada começa em seguida, nunca por cima de um arquivo que já existe. No Tradicional, cada peça só começa quando a pessoa pede. "Parar" interrompe a fila.

## Registro de erros

O MultiProject grava o que acontece em `Documentos\logproj.log`, e **Projetos, Abrir o registro de erros** abre o arquivo.

- `[ERRO]`: o que deu errado, com a mensagem original, a classe do erro e, quando houve exceção, a função e a linha do código. Vale também para o erro que ninguém tratou e para o motivo do banco, que a tela não mostra.
- `[AVISO]` e `[TELA]`: o que a barra de baixo mostrou. `[EVENT]` e `[AI]`: os passos, os pedidos e as respostas da IA. É o que mostra como se chegou ao erro.
- `[SESSION]`: abertura e fechamento, com o caminho e a data do programa e a versão do Windows.
- Chaves e senhas viram `***`. **O texto das conversas com a IA fica inteiro:** leia antes de mandar o arquivo a alguém.
- Com 10 MB ele vira `logproj.anterior.log` e começa outro. Só existem esses dois.

No código: `PJLogError`, em `src/core/multiproject_log.pas`. Chamada dentro de um `except`, ela junta sozinha a exceção e o caminho. Com `MULTISUITE_CONFIG_DIR`, como nos testes, o arquivo fica naquela pasta.
