# MA06: contradições

> Entregue em 27/12/2026: [entrega](entregas/MA06/ENTREGA.md).

**1. Contexto.** Antes de fechar o entendimento, o analista confere se requisitos, referências e limites combinam entre si. É diferente da viabilidade: um projeto pode ser possível e ainda assim ter dois pedidos que não cabem juntos.

**2. Finalidade.** Achar na conversa o que custaria uma peça refeita. Exemplo: gabinete de no máximo 300 mm e um conjunto interno de 380 mm.

**3. Requisitos atendidos.** `../REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`, seção 5.

**4. Entradas.** `survey` e `requirements` (MA03), `references` (MA05).

**5. Especificação**

**Duas fontes, tratadas de forma diferente**

- **Conta certa, feita pelo programa:** mesma grandeza com valores incompatíveis, soma que passa do limite, unidade diferente, quantidade ou prazo impossível pelo calendário. É apresentada como **contradição**.
- **Suspeita da IA:** o que ela percebe pela leitura. É apresentada como **pergunta** e só vira contradição com a confirmação da pessoa ou com uma conta.

**Registro `conflicts`:** `CF-01`, itens envolvidos com a versão, tipo, gravidade (`blocking`, `relevant`, `info`), a conta ou o motivo, alternativas, resolução e quem resolveu.

Unidades normalizadas para a mesma base antes de comparar. A conta aparece inteira: "300 mm de espaço, menos 380 mm do conjunto: faltam 80 mm".

**Interface**

```
┃ Duas coisas não cabem juntas
┃ RQ-04  Gabinete com no máximo 300 mm       (você disse em 27/12)
┃ RQ-09  Conjunto interno de 380 mm          (do catálogo, RF-03)
┃ Faltam 80 mm.
┃ [Aumentar o gabinete]  [Trocar o conjunto]  [Quero pensar em outra saída]
```

- Mostra os dois lados com a origem, sem dizer que a pessoa errou.
- Cada alternativa diz o que ela muda em outros itens antes do aceite.
- Confere sozinho quando um item muda e no fechamento. **Não** interrompe a cada resposta: junta e mostra na pausa seguinte, exceto a que torna a pergunta atual sem sentido.
- Suspeita da IA que a pessoa descarta ("não é problema, porque…") guarda o motivo e não volta, a menos que os itens mudem.

**Estados:** nada encontrado (uma linha: "Conferi os 14 requisitos entre si: nada em conflito"); uma; várias, a mais grave primeiro; resolvida; reaberta porque o item mudou.

**6. Interfaces.** Contradição `blocking` entra em `DecisionLock` e impede **Está certo** na MA03.

**7. Procedimento.** Contas primeiro, com teste para cada uma; depois a leitura da IA, com contrato próprio que exige citar os IDs.

**8. Decisões.** A IA sozinha nunca bloqueia: falso alarme ensina a pessoa a ignorar avisos.

**9. Proibido.** Mudar um requisito para resolver o conflito sem o aceite. Deduzir medida de imagem.

**10. Riscos.** Comparar grandezas parecidas que não são a mesma (largura externa e interna): sem certeza, vira pergunta.

**11. Resultado esperado.** `multiproject_conflicts.pas`, cartões, testes e capturas.

**12. Pronto quando**

- o exemplo do gabinete é achado pela conta, sem IA;
- 300 mm e 30 cm não são conflito;
- resolver muda o requisito escolhido, com um desfazer;
- suspeita descartada não reaparece;
- a IA citando um ID que não existe é recusada.

**13. Parar e perguntar.** Se uma regra de conta depender de norma técnica.

**14. Referências.** `../REQUISITOS_VISUAIS_ARTEFATOS_CONGRUENCIA.md`.
