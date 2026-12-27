# PF3: a operação inteira no tempo

**1. Contexto.** É o centro do que o usuário pediu: simular o equipamento do começo ao fim da operação e ouvir **o que deu errado, quando, onde e por quê**. Junta o eixo (PF1), o braço (PF5) e, depois, a temperatura.

**2. Finalidade.** Um diagnóstico que a pessoa entende e usa. Um resultado que não explica vale pouco; um que inventa a causa é pior que nenhum.

**3. Requisitos atendidos.** `CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md`, inteiro.

**4. Entradas.** PF1, PF5; `runtime/multiphysics_scheduler.pas`, que já roda fases elétrica, controle, atuadores, mecânica, térmica, sensores e proteção.

![Operação](telas/tela_2_operacao.png)

**5. Especificação**

- **Cenário:** fases com nome e duração (descer, pegar, levantar, andar, soltar), comandos e cargas no tempo, condições iniciais.
- **Domínios:** cada um declara entradas, saídas, unidades, passo e validade. Entrega 1: motor, carga e movimento. Entrega 2: temperatura.
- **Ritmos diferentes:** o rápido dá vários passos dentro de um do lento; troca nos pontos combinados. A diferença entre os dois lados é medida; se não fecha, o resultado é **inconclusivo**.
- **Eventos:** instante, peça, grandeza, valor, limite, unidade, gravidade, evidência (série e passo), causa provável, consequência, confiança. Trechos seguidos acima do limite viram **um** evento, com início, fim e pico.
- **Causa provável** só por regra escrita, ligada a um dado calculado. Sem regra, "causa não identificada".
- **Séries** gravadas em arquivo próprio, com nome, unidade e taxa; a tela lê uma versão reduzida que preserva os picos.

**Interface**

- **Em cima:** o equipamento em 3D no instante, com a peça do problema destacada e o número junto.
- **No meio:** tocar, arrastar, velocidade de 0,1 a 4 vezes, e a faixa das **fases da operação** com nome. Fase com problema fica avermelhada e tem ícone.
- **Embaixo:** o gráfico da grandeza do problema escolhido, com o limite tracejado. Outras por **Adicionar grandeza**.
- **À direita: "O que aconteceu"**, do mais grave ao menos. Cada item: instante, título curto, explicação em uma frase, e a causa provável com a base. Clicar leva tudo ao instante.
- **O que não foi simulado,** sempre visível, com o motivo.
- **Comparar com outro ensaio:** os dois na mesma linha do tempo, e uma frase: "Com o cotovelo dobrado, o ombro cai de 112% para 74%."
- Teclas: espaço toca e para; setas andam um quadro; Shift e setas pulam para o próximo problema.

**Como o diagnóstico fala**

| Em vez de | Escrever |
| --- | --- |
| "Torque limit exceeded J2 t=3.40" | "3,4 s: falta torque no ombro" |
| "Falha por sobrecarga" | "Pede 112% do que o motor entrega, com o braço esticado" |
| "Simulação OK" | "Nada passou do limite. O mais perto foi o ombro, com 91%" |
| "O motor vai perder passo" | "O motor não tem torque suficiente. Pode perder passo; isso não foi medido" |

**Estados:** sem cenário (oferece um pronto); simulando, com andamento e tempo restante; cancelado, com o que já calculou; tudo dentro; perto do limite; problema; inconclusivo (diz o que não fechou e o que tentar); dados demais (reduz e avisa).

**6. Interfaces.** Entra por cima dos 13 tipos. A linha do tempo e o gráfico são componentes genéricos na CHATGPT, usados também na PF2.

**7. Procedimento.** Cenário e séries; motor e carga; eventos; tela; temperatura; comparação.

**8. Decisões.** Eventos em vez de mil avisos. A IA pode reescrever a explicação, mas os números e a causa vêm da regra.

**9. Proibido.** Aprovar com domínio inconclusivo. Dizer "seguro". Preencher dado que falta.

**10. Riscos.** Passo grande que esconde um pico curto: refazer o trecho com metade do passo e comparar. Memória das séries.

**11. Resultado esperado.** Orquestrador, componentes, tela, três exemplos prontos (tudo certo, falta de torque, aquecimento).

**12. Pronto quando**

- motor DC em vazio e com carga bate com a conta conhecida em 1%;
- corpo que esquenta e perde calor segue a exponencial em 1%;
- energia que sai de um domínio e entra no outro difere menos de 0,5%;
- um defeito provocado é achado no instante certo, com erro menor que um passo;
- metade do passo muda o resultado menos que a tolerância, ou diz inconclusivo;
- 8 s de operação tocam a 30 quadros por segundo;
- quem nunca usou o programa diz, em 30 s, o que falhou e quando.

**13. Parar e perguntar.** Se a causa provável de um caso comum não tiver regra clara.

**14. Referências.** `CONCEITO_SIMULACAO_TEMPORAL_DIAGNOSTICO.md`, seções 3 a 6.
