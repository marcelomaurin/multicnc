# PF2: CNC de três eixos seguindo o G-code no tempo

**1. Contexto.** O tipo **Máquina CNC** já lê o G-code e confere curso, velocidade e torque trecho a trecho (`RunCNCProgram`). Falta seguir no tempo, com os eixos da PF1.

**2. Finalidade.** Achar o problema antes de ligar a máquina, apontando **a linha do programa**. As máquinas do usuário são duas fresadoras (uma 3018) e uma Ender-3.

**3. Requisitos atendidos.** Fase F2 do roteiro.

**4. Entradas.** PF1; `runtime/multiphysics_cnc_program.pas`; o contrato em `docs/CONTRATO_GCODE.md`.

**5. Especificação**

- X, Y e Z sincronizados: o trecho termina junto nos três, limitado pelo eixo mais lento.
- Aceleração por eixo; na emenda entre trechos, velocidade conforme o desvio de junção do GRBL (`$11`). Escreva a conta usada.
- G0, G1, G2, G3, G4, G20, G21, G28, G90, G91, G92, M3, M5. Comando não tratado aparece com a linha; nunca é ignorado em silêncio.
- Erro de posição por eixo, no tempo, e o desvio máximo do percurso.
- Colisão simples: ferramenta com a mesa, com a peça em G0 e saída do curso. Diz que não vê grampos nem o suporte da ferramenta.
- Perfis de Router, Laser e Impressora: o laser não tem força de corte.

**Interface**

- Centro: percurso em 3D, já feito em cor cheia e a fazer apagado, com a ferramenta no instante.
- Embaixo: a linha do tempo da PF3, na versão simples, e o gráfico do eixo escolhido.
- Direita: **O que aconteceu**, com o instante, a linha e o texto dela: "Linha 214, 1 min 32 s. O Y perde passo. `G1 X80 Y120 F3000`". Clicar leva o desenho, o gráfico e o programa até lá.
- O programa em texto, com a linha atual marcada e as com problema na margem.
- **O que resolveria:** "Com F1800 não perde. O trabalho leva 2 min a mais." **Salvar uma cópia com F1800** grava arquivo novo, nunca por cima.
- Topo: "O programa roda inteiro, em 14 min 20 s" ou "Para na linha 214".

**Estados:** sem arquivo; lendo arquivo grande, com andamento; sem perfil de máquina; tudo certo; avisos; falha; comando não tratado; arquivo de outra máquina (cabeçalho `MS-` diferente do perfil).

**6. Interfaces.** Reusar a leitura de cabeçalho da suíte. O resultado atual, trecho a trecho, continua disponível.

**7. Procedimento.** Movimento no tempo com testes; junção; erros por linha; tela; sugestões.

**8. Decisões.** O tempo total é o do movimento simulado, e não a soma de distância sobre velocidade.

**9. Proibido.** Gravar por cima do G-code. Enviar para a máquina. Dizer que é seguro usinar.

**10. Riscos.** Arquivo com milhões de linhas: não guardar todos os instantes; guardar por trecho e recalcular o pedaço visto. Arco em segmentos pequenos demais.

**11. Resultado esperado.** Simulação, tela, exemplos com um defeito provocado cada.

**12. Pronto quando**

- quadrado de 100 mm, com conta à mão, bate no tempo em 1% e volta ao ponto inicial;
- arco de 90 graus com erro menor que 0,01 mm no raio;
- cada defeito provocado é apontado na linha certa;
- 500 mil linhas não passam de 1 GB de memória nem travam a tela;
- `test_cnc_cycle` e `test_machine_xyz` iguais.

**13. Parar e perguntar.** Os valores de aceleração e corrente das máquinas dele, se não estiverem no cadastro.

**14. Referências.** `src/simucnc/` (não duplicar), `docs/CONTRATO_GCODE.md`.
