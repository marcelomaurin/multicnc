# MK1: idiomas e rodapé

**1. Contexto.** O programa tem seletor de idioma e nenhum texto na tabela: `makepcb_main.pas` não chama `SuiteTr` uma vez. Na captura, os botões do rodapé saem cortados pela metade em 880 px de altura, por causa do menu.

**2. Finalidade.** O programa inteiro no idioma escolhido, e os botões clicáveis.

**3. Requisitos atendidos.** Fila de espera do `AGENTS.md`; pedido de tradução do usuário, em 27/12/2026.

**4. Entradas.** `tools/gen_app_i18n.py`; ficha [PF1.T](../../../multiphysics/docs/tarefas/PF1_T_TRADUCAO.md), que vale inteira aqui.

**5. Especificação.**

- `makepcb_i18n.txt` com todos os textos, incluindo menus, dicas, mensagens da verificação, nomes de categoria e textos desenhados na placa que são da tela.
- **Não traduzir:** referência (R1), valor, nome de rede, camada do Gerber e nome de arquivo.
- Mensagem da verificação: traduzir na tela e manter o código interno, porque testes e o MultiPhysics comparam o texto em português.
- A altura do menu entra na conta da janela; o rodapé nunca sai do monitor.
- "555" vira "Exemplo 555".

**Estados:** cada etapa e cada menu, nos 11 idiomas; 1024 x 768; 150%.

**6. Interfaces.** `componentes_pcb.json` continua em português; a tradução é por cima.

**7. Procedimento.** Rodapé; tabela; mensagens; teste que varre.

**8. Decisões.** Mesma ferramenta dos outros programas.

**9. Proibido.** Traduzir dentro de arquivo gravado.

**10. Riscos.** Teste que procura texto em português: rodar com o idioma fixo.

**11. Resultado esperado.** Tabela, testes e capturas.

**12. Pronto quando.**

- as provas da PF1.T, aplicadas ao MakePCB;
- a placa do semáforo exporta Gerber idêntico em português e em alemão;
- os botões do rodapé inteiros em 1024 x 768.

**13. Parar e perguntar.** Termo técnico com dúvida.

**14. Referências.** `laserpcb/src/app/laserpcb_i18n.txt`, com 747 textos do mesmo assunto.
