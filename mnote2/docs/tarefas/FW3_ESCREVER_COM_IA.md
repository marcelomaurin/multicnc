# FW3: a IA escreve e corrige o programa

**1. Contexto.** O MNote2 já tem IA no editor (`src/ai/`, `mnote_ai_actions.pas`), mas ela não conhece a placa nem vê o resultado da compilação.

**2. Finalidade.** Sair de "quero que pisque quando apertar" para um programa que compila, usa os pinos certos e a pessoa entende.

**3. Requisitos atendidos.** Pedido de 27/12/2026.

**4. Entradas.** FW1; serviço de compilação; a biblioteca CHATGPT para falar com a IA.

**5. Especificação**

- A IA recebe: pedido, `pinos.h`, família, relógio, memória, código atual e regras. **Não** recebe segredos: o conteúdo de `segredos.h` nunca é enviado.
- Resposta em mudanças por arquivo, conferidas pelo programa antes de mostrar.
- **Conferência sem IA, antes de compilar:** usa só pinos que existem; não usa número solto no lugar do nome; não usa pino de entrada como saída; não chama biblioteca ausente.
- Compilar; se falhar, mandar o erro e tentar de novo, no máximo **3 vezes**. Depois, parar e mostrar.
- Regras de estilo: sem `delay()` longo quando há botão ou serial; sem `String` em laço no AVR; uma função por assunto; comentário só no que não é óbvio.

**Interface**

- Campo **O que o programa deve fazer?** em cima do painel, com exemplos da própria placa: "Piscar o D1 quando apertar o SW1".
- A mudança aparece como **antes e depois**, com **Aceitar**, **Pedir ajuste…** e **Descartar**. Nada entra no arquivo sem aceite.
- Explicação de três linhas, sem termo técnico: o que faz, quais pinos usa, o que observar.
- Corrigindo erro: mostra a tentativa e o motivo, como na tela do README.
- Aceitar é um passo só de desfazer.

**Estados:** sem IA configurada (o resto funciona); escrevendo, com **Cancelar**; proposta; pino errado ("A resposta usa o D13, que não está ligado na placa", e tenta de novo); não compilou em 3 vezes; cancelado; sem internet.

**6. Interfaces.** Usa a chave e o provedor que o MNote2 já tem.

**7. Procedimento.** Conferência de pinos com teste; laço de compilação com IA de mentira; tela; IA real, com o usuário.

**8. Decisões.** Compilar é a prova. O texto da IA dizendo "funciona" não conta.

**9. Proibido.** Gravar na placa. Enviar segredo. Mudar `pinos.h`. Aceitar sozinho.

**10. Riscos.** Código que compila e não cabe: conferir a memória informada pelo compilador e avisar acima de 80%.

**11. Resultado esperado.** Conferência, laço, tela e IA de mentira para os testes.

**12. Pronto quando**

- com a IA de mentira, uma resposta com pino errado é recusada, e a segunda, certa, compila;
- três falhas param e mostram o erro na linha;
- o texto enviado não contém o que está em `segredos.h`, provado por teste;
- descartar deixa o arquivo idêntico, byte a byte.

**13. Parar e perguntar.** Se a biblioteca CHATGPT não tiver a chamada necessária.

**14. Referências.** `mnote2/docs/arquitetura_ide_ia.md`, `mnote2/docs/agent_safety_audit.md`.
