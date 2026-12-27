# FW4: gravar na placa com segurança

**1. Contexto.** Compilar já existe. Gravar abre porta serial e muda o equipamento: é o único passo do ciclo que toca o mundo real.

**2. Finalidade.** Gravar o programa certo, na placa certa, sabendo o que vai acontecer.

**3. Requisitos atendidos.** Regra das portas, no `AGENTS.md`.

**4. Entradas.** M3; `arduino-cli` já usado na compilação.

**5. Especificação**

- AVR e ESP32 pelo `arduino-cli upload`. ARM e PIC: mostrar que falta o gravador, com o nome.
- Só depois de compilar sem erro, e com a imagem igual à compilada (SHA-256).
- Lista de portas **sem abrir nenhuma**; mostrar o nome que o sistema dá. Placa reconhecida vem primeiro, mas a pessoa escolhe.
- Conferir a placa informada pelo `arduino-cli` com a do projeto. Diferente, para.
- Porta usada por outro programa da suíte (MultiCNC, MultiArm): dizer qual, e não tentar derrubar.
- A porta lembrada é sugestão; o clique é sempre pedido.

**Interface**

- **Gravar na placa…** abre uma conferência, e não grava direto: programa e hora da compilação, placa, porta, e o que está ligado: "Esta placa aciona: LED D1 a D5". Botão **Gravar na COM5**.
- **A placa aciona motor, relé ou aquecedor:** aviso destacado, "Ao gravar, a placa reinicia e as saídas podem ligar por um instante. Desligue a força do motor antes", e a caixa **Já desliguei** libera o botão.
- Durante: andamento e "Não tire o cabo". Cancelar só antes de apagar a memória da placa.
- Depois: "Gravado e conferido. **Abrir a serial**".

**Estados:** nada compilado; imagem velha; sem porta; várias portas; porta ocupada; placa diferente; gravando; falhou no começo (a placa não mudou); falhou no meio ("A placa pode estar sem programa. Grave de novo"); pronto.

**6. Interfaces.** Para a serial, usar o SSC quando existir; senão, a do MNote2.

**7. Procedimento.** Montagem do comando com teste; lista e conferência; tela; estados com um gravador de mentira.

**8. Decisões.** Sempre com a conferência, mesmo na décima vez seguida: custa um clique.

**9. Proibido.** Gravar sem o clique da pessoa, seja por agente, tarefa, atalho escondido ou linha de comando. O agente (FW5) só prepara e, com o clique, executa por esta mesma função. Testar em porta real.

**10. Riscos.** Abrir a porta já reinicia o Arduino. No projeto Doctor, reiniciar leva o carro da esteira ao início: por isso o aviso.

**11. Resultado esperado.** Gravação, conferência e gravador de mentira.

**12. Pronto quando**

- os dez estados aparecem com o gravador de mentira;
- mudar um byte da imagem impede gravar;
- nenhum teste abre porta, provado pelo gravador de mentira;
- a gravação real fica escrita como **não testada** até o usuário fazer.

**13. Parar e perguntar.** Antes de qualquer teste com placa de verdade: é com o usuário na bancada.

**14. Referências.** `mnote2/src/services/mnote_firmware_build.pas`, `multiarm/firmware/README.md`.
