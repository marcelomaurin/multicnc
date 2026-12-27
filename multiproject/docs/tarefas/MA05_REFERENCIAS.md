# MA05: imagens, exemplos e referências

> Partes 1 a 3 entregues em 27/12/2026, falta a geração de desenho: [entrega](entregas/MA05/ENTREGA.md).

**1. Contexto.** O usuário pediu que o analista **apresente imagens, exemplos e referências para validar** o que vai ser gerado. Nada disso existe ainda. O resultado entra na documentação (MA07) e nas fichas (MA09).

**2. Finalidade.** Descobrir cedo que a pessoa imaginava outra coisa. Uma imagem resolve em dois segundos o que dez perguntas não resolvem.

**3. Requisitos atendidos.** `../REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`.

**4. Entradas.** MA02, MA03; `TAI_DOCFILESMANAGER` (guarda cópias por projeto); `TAIUnifiedImage` da CHATGPT (gera imagem).

**5. Especificação**

**De onde vem a imagem, nesta ordem de preferência**

1. **Da pessoa:** arrastar, colar (Ctrl+V) ou escolher arquivo.
2. **De projetos e exemplos da suíte.**
3. **Gerada pela IA,** se houver provedor de imagem configurado. Sempre com a etiqueta "Desenho feito por IA".
4. **Endereço de referência:** a pessoa cola um endereço; o programa guarda o endereço, o título e a data. Abre no navegador dela.

Busca automática de imagens na internet **fica fora desta tarefa**: precisa de serviço, chave e regra de direitos que o usuário ainda não definiu.

**Registro `references` no `.mproj`:** `RF-01`, tipo, título, arquivo (cópia no projeto) ou endereço, SHA-256, origem, autoria ou licença quando conhecida, `illustrative` (sim por padrão), estado (`shown`, `confirmed`, `rejected`, `changed`), o que a pessoa disse e os itens e requisitos ligados.

**Interface**

**Cartão de escolha:** até três opções lado a lado, com imagem, nome curto e a diferença que importa. Abaixo: "Desenhos ilustrativos: valem pela ideia, não pelas medidas." Botões **É este**, **Parecido, mas…** e **Nenhum destes**.

- Clicar na imagem amplia, com setas para comparar. Esc volta.
- **É este:** o analista responde dizendo **o que** entendeu da escolha: "Então: articulado, com os motores escondidos. Só a forma; as medidas continuam as que você deu." A pessoa corrige se for o caso.
- **Parecido, mas…:** foca o campo com "Parecido com o 2, mas ". A diferença vira requisito.
- **Nenhum destes:** o analista pergunta o que incomodou, em vez de mandar mais três. Depois de duas rodadas, pede um rabisco, uma foto ou uma descrição.

**Imagem enviada pela pessoa:** aparece pequena no campo antes de enviar, com ✕. Depois, o analista diz o que vê e pergunta o que vale dela: a forma, a cor, o encaixe. Se a IA configurada não lê imagem, ele avisa: "Guardei a foto, mas a IA escolhida não enxerga imagens. Me conte o que importa nela."

**Medida em foto nunca é aceita como certa.** O analista pergunta.

**Galeria:** na fase feita e na documentação, as confirmadas em destaque e as recusadas recolhidas em "Descartadas (3)", com o motivo.

**Estados:** sem imagem; carregando miniatura; arquivo que sumiu ("A imagem foi movida. Localizar"); imagem grande demais (reduz a cópia mostrada, guarda a original); formato não aceito; geração falhou (a conversa segue com descrição); sem provedor de imagem (não oferece o que não pode fazer).

**6. Interfaces.** Componente de imagem do cartão já previsto em `TAIChatView`. Formatos: PNG, JPEG, BMP e WebP só se a biblioteca ler. Limite de 20 MB por arquivo.

**7. Procedimento.** Registro e cópia de arquivo primeiro; depois a entrada pela pessoa; depois o cartão de escolha com exemplos locais; por último a geração.

**8. Decisões.** Confirmar imagem não confirma requisito: são dois registros ligados. A cópia fica na pasta do projeto, para o aprovador também ver.

**9. Proibido.** Tirar medida de imagem. Mostrar desenho de IA como se fosse foto ou produto. Copiar marca, produto comercial ou desenho protegido de terceiro para a documentação; nesses casos, guarde o endereço. Enviar imagem da pessoa à IA sem a permissão de envio.

**10. Riscos.** Foto com pessoa ou lugar particular: a permissão de envio avisa que imagens também vão. Arquivo `.mproj` gigante: a imagem fica fora dele.

**11. Resultado esperado.** Registro, cartões, galeria, testes e capturas.

**12. Pronto quando**

- colar uma foto, comentar e confirmar leva menos de 30 s, sem janela por cima, fora a de escolher arquivo;
- referência recusada não aparece no entendimento nem na documentação;
- trocar a imagem no disco é percebido pelo SHA-256;
- projeto movido de pasta continua mostrando as imagens;
- sem provedor de imagem, nenhuma parte da conversa quebra.

**13. Parar e perguntar.** Qual serviço usar para busca de imagens, quando ele quiser.

**14. Referências.** [tela 1](telas/tela_1_entender.png), `pacote/AI Image/aiunifiedimage.pas`, `third_party/chatgpt/AIFiles`.
