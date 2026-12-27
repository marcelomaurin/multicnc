# LP1: acabamento

**1. Contexto.** "2 Posicionar compo…" cortado; textos sem acento ("Preparacao de placas", "mascara", "comecar"); campos de número sem setas; a etapa 1 mistura importar, mesa e cópias.

**2. Finalidade.** Padrão igual ao dos outros programas.

**3. Requisitos atendidos.** `docs/PENDENCIAS.md`; guia de interface.

**4. Entradas.** `laserpcb_main.pas`; `laserpcb_i18n.txt`.

**5. Especificação.**

- Largura pelo texto; "2 Componentes".
- Acentuar o código e a primeira coluna da tabela juntos.
- Campo numérico com setas, unidade e limite; vírgula ou ponto.
- Etapa 1 em três blocos com título: Arquivo, Placa, Mesa. A mesa vem do equipamento cadastrado, e só abre se não houver.
- A paleta de cores diz o nome e a camada na dica.

**Estados:** vazio; placa importada; função da camada indefinida (laranja, com a sugestão); 1024 x 768; 150%.

**6. Interfaces.** `.lpcb` não muda.

**7. Procedimento.** Textos; medidas; campos; etapa 1.

**8. Decisões.** Não mudar a ordem das etapas.

**9. Proibido.** Mudar potência ou velocidade gravada.

**10. Riscos.** A chave da tradução é o texto antigo.

**11. Resultado esperado.** Tela, testes e capturas.

**12. Pronto quando.**

- nenhuma tradução se perde: a contagem de textos traduzidos é a mesma ou maior;
- abrir e salvar um `.lpcb` antigo dá o mesmo conteúdo;
- nada cortado em alemão.

**13. Parar e perguntar.** Não há.

**14. Referências.** PF1.T.
