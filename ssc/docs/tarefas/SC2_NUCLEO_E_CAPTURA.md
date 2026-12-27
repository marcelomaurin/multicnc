# SC2: a captura que não perde nada

**1. Contexto.** A leitura da porta, o formato e a tela estão juntos em `main.pas`. O registro mostrado é cortado quando cresce (`TrimLog`), e salvar grava **o que está na tela**. Numa conversa longa, o começo se perde.

**2. Finalidade.** Prova só vale se estiver inteira.

**3. Requisitos atendidos.** [FW6](../../../mnote2/docs/tarefas/FW6_ANALISE_SERIAL.md).

**4. Entradas.** SC1; `SerialRX`, `SerialTX`, `FormatData`, `TryParseHex`, `ApplyEOL`.

**5. Especificação.**

- Unidade sem tela com a captura: sentido, instante em milissegundos desde o começo, bytes originais. Vai direto para arquivo, e a tela mostra só uma parte.
- Mesmo formato da emulação: `<projeto>.serial-capture.json`, para a FW6 ler sem saber de onde veio.
- Hora de quando o byte **chegou ao programa**, com o aviso de que o cabo USB atrasa alguns milissegundos.
- Byte zero e byte acima de 127 passam intactos.
- Queda do cabo: registrar o instante e guardar o que havia.
- Tirar da janela as contas de hexadecimal e de fim de linha, com teste.

**Interface.** Selo com o tamanho e o tempo da captura. "Guardando em semaforo.serial-capture.json". Limpar a tela não apaga a captura, e diz isso.

**Estados:** parado; capturando; tela cheia (a captura continua); disco cheio; cabo solto; arquivo aberto para leitura.

**6. Interfaces.** Salvar em texto, como hoje, continua existindo.

**7. Procedimento.** Unidade com teste; arquivo; tela.

**8. Decisões.** Arquivo durante a captura, e não no fim: o programa pode fechar.

**9. Proibido.** Mudar byte para caber na tela.

**10. Riscos.** Muita coisa por segundo: a tela atualiza por tempo, e não por byte.

**11. Resultado esperado.** Unidade, testes com porta falsa e captura de tela.

**12. Pronto quando.**

- 1 milhão de bytes, com todos os 256 valores, voltam idênticos;
- fechar no meio deixa um arquivo que abre;
- `02 31 03` vira três bytes, e `2 31 0G` é recusado, com a posição do erro;
- nenhum teste abre porta real.

**13. Parar e perguntar.** Não há.

**14. Referências.** `pacote/AI Input/AIVirtualSerial`, na CHATGPT.
