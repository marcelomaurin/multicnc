# MA09: entrega (Claude, 27/12/2026)

## Feito

- **A lista primeiro.** A IA propõe as tarefas, cada uma com os requisitos que atende. Lista com requisito sem tarefa, tarefa sem requisito ou ciclo é recusada. A pessoa aceita, ou pede para juntar, dividir ou tirar.
- **Depois uma ficha por vez**, na ordem das dependências, com 14 partes. O programa confere e devolve à IA o que falta, até duas vezes; depois vem a segunda leitura, com um pedido que só recebe a ficha. O que ela perguntar volta para quem escreveu.
- **O programa aponta** parte em branco, "não se aplica" sem motivo, número sem unidade ou sem origem, critério sem como medir, palavra vaga em frase sem número, ID que não existe, assunto que o tipo de tarefa exige, medida diferente da ficha vizinha e texto copiado dela.
- **Tela:** lista e ficha no centro, na mesma folha da documentação. O aviso fica no capítulo dele, com as saídas. Ao lado, as 14 partes. A conversa mostra em que ficha está.
- **Pausar** guarda tudo; continuar, mesmo depois de fechar o projeto, começa da primeira que falta. Duas recusas seguidas param a escrita e sugerem um modelo maior. Dúvida que só a pessoa resolve também para.
- **Sem IA** dá para começar a ficha à mão, completar, trocar a frase apontada, aceitar com motivo, ler e liberar.
- **Liberar** guarda quem, quando e a impressão digital. Mudou a ficha, um requisito citado ou uma resposta: a liberação cai.
- **`.task.json`:** ganhou `sheet` e `product` ao lado dos campos de sempre, com `schema_version: 1`. Os leitores atuais abrem igual.
- **Word** de uma ficha ou de todas.
- **Exemplo:** `examples/motor_dc_assistido.mproj`, 14 tarefas com ficha completa. O `motor_dc.mproj` do modo Tradicional ficou como estava.

Testes (Linux): `test_multiproject_sheet` 67, `test_multiproject_sheet_ai` 79, `test_multiproject_example` 125 (novo), `test_multiproject_links` 93, `test_multiproject_ui` 481, `test_multiproject_ask` 178 com IA simulada, `test_multiproject_i18n` 1141 com 1.622 textos, `test_multiproject_rules_ui` 34, `test_multiproject_toolctx` 7, `test_multiproject_aiconfig` 136, console 15 de 15. CHATGPT: `test_aitasksheet` 37, `test_aidocview` 26. Compilados para Win64 e rodados no Wine: `ui`, `sheet`, `sheet_ai`, `example` e `links`, com os mesmos números.

![A lista](90_lista.png)
![Escrevendo](91_escrevendo.png)
![Uma ficha](92_ficha.png)
![O que falta](93_falta.png)
![IA que não dá conta](94_ia_fraca.png)

## Diferente da ficha

- A palavra vaga aparece entre aspas no aviso do capítulo, e não sublinhada no texto.
- As fichas do motor DC ficaram num arquivo novo, assistido, em vez de mudar o exemplo do modo Tradicional.
- Ficha parecida com a da vizinha só é cópia quando medidas e critérios têm os mesmos números: peças da mesma família repetem os nomes das medidas.

## Limites

- **IA real não testada.** A qualidade das fichas e quantas correções cada uma pede só se sabem com um modelo de verdade.
- As fichas do exemplo foram escritas pelo Claude e não foram conferidas numa oficina. Por isso abrem como "Falta a segunda leitura".
- O programa confere forma e coerência, não engenharia: uma medida errada, com unidade e origem, passa.
- **Liberar para o agente** só marca a ficha. O primeiro agente é a MA11.
- Não testado: o Windows da máquina do usuário.
