# PF0: levantamento do que existe

**1. Contexto.** O MultiPhysics cresceu rápido, por várias mãos. Há contas do mesmo assunto em lugares diferentes. As seis tarefas seguintes constroem sobre isto.

**2. Finalidade.** Que ninguém refaça o que já existe nem construa sobre algo quebrado. Errar aqui faz a PF1 criar o quarto modelo de motor de passo.

**3. Requisitos atendidos.** Fase F0 do `ROADMAP_ROBOTICA_CNC_2026.md`.

**4. Entradas.** Ramo `fila`, biblioteca CHATGPT.

**5. Especificação.** Um documento, `multiphysics/docs/LEVANTAMENTO.md`, **sem mudar código**, com:

1. **Compilação e testes:** cada comando, sistema, versão e a linha `PASS` ou a falha, copiada.
2. **Mapa das unidades** de `src/`: o que faz em uma linha, quem usa, qual teste cobre, tamanho. Marcar as que ninguém usa.
3. **Contas repetidas:** assunto, onde está cada versão, a diferença de resultado para a mesma entrada, qual fica.
4. **O que trocar pela CHATGPT,** com o risco.
5. **O que do eixo virtual já existe,** item por item da PF1.
6. **Telas:** captura dos 13 tipos, com os defeitos vistos: texto cortado, sem acento, tela que trava, resultado sem conclusão.
7. **Pontos que travam a tela** e quanto tempo levam.

Pontos já conhecidos, a conferir:

| Assunto | Onde |
| --- | --- |
| Motor de passo, três versões | `TStepperPhysical` (`runtime/multiphysics_stepper_physics.pas`), `TStepperModel` (`runtime/multiphysics_motion_models.pas`), conta de torque de `runtime/multiphysics_cnc_program.pas` |
| Eixo com rampa, passo perdido e falhas | `TAxisRuntime` (`runtime/multiphysics_machine_runtime.pas`) |
| Desfazer | `core/multiphysics_history.pas` e `aiundohistory` da CHATGPT |
| Esperas com a tela parada | `multiphysics_main.pas`, linhas com `crHourGlass` |

**6. Interfaces.** A PF1 usa as partes 3 e 5; a interface das outras usa as partes 6 e 7.

**7. Procedimento.** Compilar e testar primeiro; depois ler; por último, comparar as contas repetidas rodando as duas com a mesma entrada.

**8. Decisões.** Só ler e medir. Correção de defeito achado vira linha na lista, com gravidade.

**9. Proibido.** Mudar código, mesmo "coisa pequena". Escrever que algo funciona sem ter rodado.

**10. Riscos.** Confundir "tem teste" com "está certo": diga o que o teste confere.

**11. Resultado esperado.** `LEVANTAMENTO.md` e as capturas.

**12. Pronto quando**

- outra pessoa repete os comandos e chega aos mesmos números;
- toda unidade de `src/` está no mapa;
- cada conta repetida tem os dois resultados lado a lado;
- a parte 5 diz, para cada item da PF1: existe, existe parcial ou falta.

**13. Parar e perguntar.** Se algum teste falhar.

**14. Referências.** [CONFERENCIA_E_DECISOES.md](../CONFERENCIA_E_DECISOES.md), `docs/ENTREGA_0.2.1.md`.
