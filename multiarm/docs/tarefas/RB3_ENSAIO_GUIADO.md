# RB3: ensaio guiado no braço real

**1. Contexto.** Calibração, câmera, esteira e driver foram provados com equipamento falso. Falta a bancada, com o usuário presente.

**2. Finalidade.** Passar do simulado ao real sem susto, e com registro.

**3. Requisitos atendidos.** Q03 de `tasks.md`; pendências do MultiArm no `AGENTS.md`.

**4. Entradas.** RB1, RB2; `multiarm_audit.pas`.

**5. Especificação.**

- Lista de passos dentro do programa, do menos ao mais arriscado: conectar; ler posição; soltar e prender a garra; uma junta, 5 graus, devagar; esteira 10 mm; calibrar pela foto; pegar sem peça; pegar a tampa; programa inteiro.
- Cada passo diz **o que vai se mexer, quanto e o que olhar**, e só anda com o clique. Depois pergunta: "Aconteceu isso?" Sim, Não, Parar.
- "Não" impede os seguintes e pede uma frase.
- Dizer com clareza que o Doctor **não para no meio do movimento**: a parada de verdade é tirar a energia. O primeiro passo é achar o interruptor.
- Registro com hora, comando, resposta, foto da câmera e a resposta da pessoa.

**Interface.** Tela cheia, letra grande, um passo por vez, legível a dois metros. Botão **Parar** enorme, com o aviso do que ele faz e do que não faz.

**Estados:** sem conexão; passo pronto; movendo; perguntando; reprovado; parado; retomado noutro dia; terminado.

**6. Interfaces.** Usa o driver atual, sem mudança.

**7. Procedimento.** Passos com driver falso; tela; registro. O ensaio real é do usuário.

**8. Decisões.** A pessoa manda no ritmo.

**9. Proibido.** Juntar passos. Repetir sozinho. Marcar como aprovado sem resposta.

**10. Riscos.** Braço fora da posição esperada ao ligar: conferir a leitura antes do primeiro passo.

**11. Resultado esperado.** Ensaio pronto para o usuário fazer.

**12. Pronto quando.**

- com o driver falso, os nove passos terminam e o registro abre;
- "Não" no terceiro impede o quarto;
- cada passo manda só o comando descrito, conferido na porta falsa;
- a entrega diz **não ensaiado no braço real**.

**13. Parar e perguntar.** Sempre antes de qualquer coisa com o braço ligado.

**14. Referências.** `projects/samples/robo/01_braco_doctor/README.md`.
