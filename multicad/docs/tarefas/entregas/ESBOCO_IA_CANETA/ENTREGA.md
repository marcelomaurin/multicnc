# Esboço: IA de figuras 2D e caneta (29/12/2026)

Pedidos do usuário de 29/12: "editar esboço com IA" no botão direito de qualquer plano, um "assistente de IA" na aba Esboço, os dois só com figuras 2D por script; e um "pen" para desenhar à mão livre na mesa digitalizadora e "depois posso ajustar as medidas". É separado da IA que faz a peça em 3D (`../CAD6/ENTREGA.md`).

## IA do esboço

- **Onde:** botão direito num plano (padrão ou criado) ou num esboço, "Editar esboço com IA"; e "Assistente de IA" na aba Esboço, com um esboço aberto.
- A janela (`src/ui/multicad_sketchaidlg.pas`) tem o pedido, o script, a prévia e o registro. O script é conferido numa cópia; o esboço só muda em "Inserir no esboço". Cancelar não cria esboço.
- O script (`src/features/multicad_sketchscript.pas`) só conhece Linha, Circulo, Arco, Arco3Pontos, Retangulo, Poligono, Sextavado, Rasgo, Elipse, Ponto, Mostrar e Numero. Comando de plano ou de sólido é recusado e o erro volta para a IA, até 3 vezes.
- As pontas que se encontram ficam ligadas. Usa a "IA do Script" da configuração e a mesma permissão de envio, uma vez por serviço.

## Caneta

- Botão "Caneta" na aba Esboço. Apertar, arrastar e soltar: serve qualquer mesa que o Windows veja como mouse. Não usa pressão.
- `src/sketch/multicad_sketchpen.pas` troca o traço por poucas figuras: separa nos cantos; cada pedaço vira reta, arco ou a menor sequência dos dois; redondo vira círculo. Terminar perto do começo fecha o contorno. Linha a até 8 graus da horizontal ou vertical fica nela, e quatro lados viram retângulo.
- As pontas prendem nas que já existem. Cota inteligente e extrusão funcionam como nos outros desenhos. Cada traço é um Ctrl+Z.

## Testes

Linux e Windows simulado (Wine), sem falhas: `test_sketch_script` (26), `test_sketch_ai_ui` (31), `test_sketch_pen` (39), `test_sketch_pen_ui` (13).

## Não testado

IA de verdade (os testes usam uma de mentira), Windows de verdade e uma mesa digitalizadora. No Windows a caneta desliga o "segurar para botão direito" da área de desenho; isso também só dá para conferir com a mesa.
