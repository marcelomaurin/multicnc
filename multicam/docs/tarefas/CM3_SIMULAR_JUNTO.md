# CM3: simular e ver colisão dentro do fluxo

**1. Contexto.** O simulador é outro executável, com demonstração própria. A montagem de grampos e porta-ferramenta "permanece em memória": some ao fechar.

**2. Finalidade.** Fazer a conferência virar hábito, e não uma visita a outro programa.

**3. Requisitos atendidos.** `COLLISION_DETECTION.md`.

**4. Entradas.** CM2; `multicam_simulation_*`, `multicam_collision.pas`.

**5. Especificação.**

- Botão **Simular** entre o percurso e a saída, no mesmo programa, com o trabalho atual.
- Fixações desenhadas na vista: arrastar o grampo, digitar a altura. Guardadas no `.mcam`.
- Resultado: "Nenhuma colisão nos 412 movimentos" ou "O porta-ferramenta bate no Grampo 2, no movimento 87". Clicar leva até lá.
- Comparação final: sobra e corte a mais, em cores, com o maior valor.
- Saída sem simulação é permitida, com aviso.

**Estados:** faltam medidas da ferramenta (diz quais); simulando, com **Cancelar**; bateu; passou; velho; diferença acima do limite.

**6. Interfaces.** O simulador separado continua funcionando.

**7. Procedimento.** Ligar; fixações; resultado; comparação.

**8. Decisões.** Medida que falta bloqueia a conclusão, como já é hoje.

**9. Proibido.** Dizer que a máquina real está segura.

**10. Riscos.** Passo do mapa de alturas esconde detalhe fino: escrever a resolução.

**11. Resultado esperado.** Simulação no fluxo, testes e capturas.

**12. Pronto quando.**

- grampo no caminho é acusado no movimento certo;
- tirar o grampo faz passar;
- fechar e abrir mantém as fixações;
- bolsão de 20 x 20 x 5 remove 2.000 mm³ menos os cantos, `(4-π)·r²·5`, a 1%.

**13. Parar e perguntar.** Não há.

**14. Referências.** `multicam_real_removal.pas`.
