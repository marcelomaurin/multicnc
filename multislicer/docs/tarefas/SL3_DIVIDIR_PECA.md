# SL3: dividir a peça para caber na mesa

**1. Contexto.** Hoje a pessoa digita um eixo e um número, sem ver, e recebe duas partes. Peça grande exige várias, e colar sem guia sai torto.

**2. Finalidade.** Imprimir em casa uma peça maior que a mesa, e montar certo.

**3. Requisitos atendidos.** `PLANO_FRAGMENTACAO_3D.md`.

**4. Entradas.** SL2; mesa e perfis; desfazer da cena.

**5. Especificação.**

- Não coube: a etapa 2 oferece sozinha: "A peça tem 400 mm e a mesa 220. **Dividir**".
- **Automático:** o menor número de partes que cabe com a margem, evitando pedaço com menos de 20 mm.
- **Manual:** arrastar planos na vista; o tamanho de cada parte aparece e fica vermelho se não couber.
- **Encaixe:** nenhum, pino e furo, ou pino solto. Folga de 0,2 mm por lado, editável. Só onde a área do corte comporta; senão, avisa.
- Cada parte ganha número em baixo-relevo na face de corte, se a pessoa quiser.
- As partes viram peças da cena, deitadas pela face de corte. Desfazer devolve a original num passo.
- Gravar em STL e um `partes.json` com a posição de cada uma, para o MultiAssembly.

**Interface.** O centro mostra a peça com as partes em cores e afastadas; um controle fecha e abre. À direita, a lista: número, tamanho, cabe ou não. **Dividir em 4 partes** é o botão principal.

**Estados:** cabe inteira (a divisão continua possível); não cabe; planejando; parte pequena demais; encaixe sem espaço; dividindo, com **Cancelar**; pronta; falhou (SL2 explica, e nada muda na cena).

**6. Interfaces.** Projeto antigo abre igual. `partes.json` é novo.

**7. Procedimento.** Automático com teste; planos na vista; encaixe; cena e desfazer; saída.

**8. Decisões.** Encaixe desligado por padrão: muda a peça.

**9. Proibido.** Dividir sem confirmação. Sobrescrever o arquivo original.

**10. Riscos.** Pino saindo pela parede: medir a distância até a borda.

**11. Resultado esperado.** Janela de divisão, testes e exemplo.

**12. Pronto quando.**

- 400 x 200 x 100 numa mesa de 220 x 220 x 250, margem de 5: duas partes;
- toda parte cabe e fecha;
- pino de 5,0 em furo de 5,4: folga de 0,2 por lado;
- juntar as partes pela posição guardada dá o volume original menos as folgas;
- Ctrl+Z devolve tudo num passo.

**13. Parar e perguntar.** Se o usuário quiser encaixe de outro tipo.

**14. Referências.** `multiassembly/docs/tarefas/AS3_PECAS_DO_MULTICAD.md`.
