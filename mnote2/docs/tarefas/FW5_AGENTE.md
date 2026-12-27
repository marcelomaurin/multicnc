# FW5: o MNote2 executa a ficha do MultiProject

**1. Contexto.** Junta tudo. Na produção, o MultiProject libera a ficha de firmware, e o MNote2 a executa como o MultiCAD faz com a peça (MA11).

**2. Finalidade.** Fechar a eletrônica: requisito, placa, programa, simulação, entrega.

**3. Requisitos atendidos.** Pedido de 27/12/2026; `../../../multiproject/docs/CONVERSA_COMO_CENTRO.md`.

**4. Entradas.** FW1 a FW3; `src/shared/multisuite_agentmsg.pas` (MA11); tipo de tarefa "firmware" (Claude). **Não comece antes de os dois existirem.**

**5. Especificação**

- **Só entra na produção,** com a ficha aprovada. Nunca durante a conversa de levantamento.
- A ficha traz: comportamento em frases conferíveis, tempos com tolerância, placa e revisão, família, o que fazer em falha e ao ligar, e limites de memória.
- **Passos:** ler a placa; escrever; conferir pinos; compilar; simular; comparar com cada critério; entregar.
- **Operações, por lista:** abrir projeto, ler placa, propor mudança, aplicar, compilar, simular, ler resultado, salvar. **Gravar não está na lista**, e pedir isso responde "só a pessoa grava".
- **Pergunta ao MultiProject** quando faltar: o que acontece se o botão ficar preso? Em que estado liga? Quanto tempo? Nunca escolher sozinho um tempo, um limite ou um estado seguro.
- **Entrega:** fontes, imagem, `firmware.msfw.json`, resultado da simulação, SHA-256, memória usada e a tabela "critério, como foi conferido, resultado". O que a simulação não cobre sai como **não verificado**.
- Placa mudou de revisão: refaz os pinos, compila, simula e diz o que mudou.

**Interface**

- MNote2: a faixa azul e os passos da [tela](telas/tela_1_firmware.png). A pessoa pode ler o código nascer; editar pausa o agente.
- MultiProject: cartão com os critérios, um por linha, e **Aceitar**, **Pedir ajuste…**, **Abrir no MNote2** e **Gravar na placa…**, que abre a FW4 no MNote2.
- Na conversa, tudo em linguagem de uso: "O semáforo troca certo. Falta conferir na placa o tempo do amarelo".

**Estados:** ocioso; lendo a placa; escrevendo; compilando; simulando; esperando resposta; pausado pela pessoa; não compilou em 3 vezes; critério não atendido; entregue com pendência; entregue; cancelado.

**6. Interfaces.** As mesmas mensagens dos outros agentes, sem mudança.

**7. Procedimento.** Operações com teste; plano gravado, sem IA; IA escolhendo; mensagens; exemplo completo.

**8. Decisões.** A simulação é a prova automática; a placa real é a prova final, e é da pessoa.

**9. Proibido.** Gravar. Mudar a placa ou a ficha. Falar direto com o MakePCB ou o MultiPhysics sem passar pelo MultiProject, fora abrir arquivos. Entregar sem compilar.

**10. Riscos.** Comportamento de segurança (parada, fim de curso, aquecedor) nunca depende só do programa: se a ficha pedir isso, devolva a dúvida.

**11. Resultado esperado.** Agente, testes com IA e simulador de mentira, exemplo do semáforo.

**12. Pronto quando**

- uma ficha do semáforo vira programa entregue, com cada critério marcado, sem abrir porta;
- tirar da ficha o tempo do amarelo gera a pergunta certa e nenhum código com tempo inventado;
- mudar a placa para a revisão B refaz só o necessário;
- pedir para gravar é recusado com a explicação.

**13. Parar e perguntar.** Ficha que envolva segurança de pessoas, rede elétrica ou aquecimento.

**14. Referências.** `../../../multiproject/docs/tarefas/MA11_PRIMEIRO_AGENTE.md`, `makepcb/docs/AGENTE_INTEGRACAO_MULTIPROJECT.md`.
