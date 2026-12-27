# MA02: entrega (Claude, 27/12/2026)

## O que mudou

- **A janela da conversa acabou.** A conversa mora dentro do programa: no centro, ao abrir um projeto assistido, ou no painel direito, quando a pessoa entra numa etapa ou numa vista. É o mesmo painel: rascunho, rolagem e espera vão junto.
- **CHATGPT, `aichatview.pas` / `TAIChatView`** e **`aistepbar.pas` / `TAIStepBar`** (LCL): a conversa desenhada e a barra de fases.
- **`src/app/multiproject_chat.pas`** (nova): a ponte entre o projeto e a conversa. A lista de falas é sempre montada do estado atual, então desfazer, abrir arquivo e trocar de idioma mostram o certo.
- **`src/core/multiproject_phase.pas`** (nova): `PJPhase`, uma função só para Entender, Documentar, Aprovar, Produzir e Pronto. Documentar e Aprovar ainda não existem e nunca aparecem como feitas.
- **Sem janelas no caminho:** falta de IA, permissão de envio, propostas, espera e falha são cartões na conversa. A permissão vale por projeto e por modelo.
- **Teclado:** Ctrl+J leva à conversa, F6 troca de área, Enter envia, Shift+Enter pula linha, Esc cancela a espera.
- **Quem não sabe responder** tem o atalho **Não sei**. Projeto novo tem três começos de frase, que só preenchem o campo.
- **Voltar no outro dia:** separador de dia, a pergunta sem resposta destacada e "Paramos aqui." com o que falta.
- `multiproject_analystdlg.pas` foi apagado; os testes dele foram refeitos sobre a conversa.

## Achado: o programa podia travar no Linux

A quebra de linha da LCL (GTK, Lazarus 3.0) entra em laço sem fim quando a linha passa da largura por arredondamento. Aconteceu no CI, em chinês, com a letra Noto; podia acontecer em qualquer idioma. Os rótulos do MultiProject agora usam `PJWrap`, em `multiproject_dpi.pas`, que também quebra chinês e japonês entre os sinais. No Windows a LCL usa outra rotina. **Os outros programas da suíte continuam expostos no Linux.**

## Pronto quando

| Pedido | Medido |
| --- | --- |
| Primeiro uso sem mouse | Ctrl+J, digitar, Enter, F6: passa |
| Rolar o Gantt e ler a conversa | os dois visíveis a 1024 (Gantt com mais de 380 px) e a 1360 |
| Cinco trocas de etapa mantêm rascunho e rolagem | passa, em 1 px |
| 2.000 falas em menos de 1 s | componente: 61 ms com todas; no programa, as 60 últimas e o link |
| Manual igual à MA00 | mesmos testes, mesma largura de painel, nenhum elemento novo visível |

## Testes (Linux, FPC 3.2.2, Lazarus 3.0)

- CHATGPT `test_aichatview`: `PASS: 62 checks`.
- `test_multiproject_ui`: `PASS: 242 checks` (eram 187), também a 150% e com a letra do CI.
- `test_multiproject_ask`: `PASS: 119 checks` (eram 110).
- `test_multiproject_i18n`: `PASS: 382 checks`, 995 textos em 11 idiomas, também a 150% e com a letra do CI.
- Os demais com os mesmos números. `PASS` em todos.

## Decisões de desenho

- A 1024 x 768 a conversa ao lado cabe sem sobrepor o Gantt; o painel que se abre por cima não foi necessário.
- Clicar numa fase abre a etapa correspondente; o ponto laranja em **Conversa** avisa que ela espera a pessoa.
- **Só leitura** hoje vale para arquivo somente leitura. O papel de aprovador chega na MA08 e na MA12.
- O rascunho não é gravado no arquivo.

## Não testado, e limites

- Windows, IA real e leitor de tela.
- O pacote `openai_project.lpk` não foi compilado aqui: falta o Zeos nesta máquina. As unidades foram compiladas pelo teste e pelo programa.
- Árabe sem espelhar a janela. Traduções feitas por IA, sem revisão de falante.
- Projeto que nunca foi salvo guarda a permissão de envio só até fechar.
