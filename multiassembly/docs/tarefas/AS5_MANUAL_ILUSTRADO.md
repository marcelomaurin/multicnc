# AS5: manual com imagens e PDF

**1. Contexto.** O manual sai em HTML e Markdown, com texto, lista e fiação, mas **sem nenhuma imagem**. Manual de montagem se lê pela figura.

**2. Finalidade.** Outra pessoa monta sem perguntar.

**3. Requisitos atendidos.** `MA-M01` a `MA-M11`.

**4. Entradas.** AS2, AS4; etapas (`TManualStep`); vista 3D.

**5. Especificação.**

- Uma imagem por etapa, tirada da montagem: o que já está montado em cinza, o que entra agora colorido, com seta do sentido e número igual ao da lista.
- Câmera por etapa: automática, ou a que a pessoa fixar.
- **Proposta de sequência:** da base para fora, com o fixador depois da peça que ele prende. É sugestão, e a pessoa arrasta.
- Conferência: peça sem etapa, peça usada duas vezes, fixador antes da peça, peça que não chega ao lugar porque outra já está na frente.
- Cada etapa: título, peças com quantidade, ferramentas, instrução, o que conferir e aviso de segurança.
- PDF em A4, com fonte embutida; HTML em um arquivo só, com as imagens dentro.
- Mudou a montagem: as etapas atingidas ficam marcadas, e o manual antigo é dito vencido.

**Interface.** Na etapa 6, o centro mostra a página como sai. Clicar na imagem abre a câmera; arrastar gira; **Fixar esta vista**. Tira de miniaturas embaixo, com ícone nas que têm problema. **Montar passo a passo** em tela cheia, com Próximo e Anterior.

**Estados:** sem etapas (oferece a proposta); gerando imagens; pronto; com pendência; vencido; peça oculta na imagem.

**6. Interfaces.** Os textos de etapas atuais são mantidos.

**7. Procedimento.** Imagem da etapa com teste; proposta; conferência; página; PDF.

**8. Decisões.** Desenhar pela própria vista, sem programa externo.

**9. Proibido.** Dizer que a sequência proposta é a certa.

**10. Riscos.** Peça pequena some na imagem: aproximar ou fazer um detalhe.

**11. Resultado esperado.** Manual ilustrado da montagem de demonstração.

**12. Pronto quando.**

- a demonstração gera um PDF com uma imagem por etapa, sem peça de fora;
- tirar uma peça da etapa faz aparecer "1 peça sem etapa";
- os números da figura batem com a lista;
- o HTML abre noutra pasta com as imagens;
- uma pessoa monta o suporte com dois parafusos só pelo manual.

**13. Parar e perguntar.** Se o PDF exigir biblioteca nova: combinar com a CAD4, que precisa do mesmo.

**14. Referências.** `multicad/docs/tarefas/CAD4_PDF_E_CONFERENCIA.md`.
