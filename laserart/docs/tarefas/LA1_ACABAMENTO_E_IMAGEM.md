# LA1: a tela que cabe e a imagem girada

**1. Contexto.** Em 1360 x 880, o painel direito sai para fora da janela: "Selecione uma cam…", "Velocidade (mm/min", o ponto de origem e o idioma ficam cortados. E a imagem ignora a rotação: o programa só avisa.

**2. Finalidade.** Usar tudo num notebook, e gravar a foto do jeito que se vê.

**3. Requisitos atendidos.** Plano do LaserArt; guia de interface, seção 8.

**4. Entradas.** `laserart_main.pas`, `laserart_imaging.pas`, `laserart_output.pas`.

**5. Especificação.**

- Janela abre com o tamanho que cabe no monitor e respeita a escala. O painel direito tem largura fixa, e a área de desenho cede.
- Nomes inteiros nas dicas e campos; "Caixa com encai…" vira duas linhas ou ícone com nome.
- Paleta de cores com nome e número na dica, e não só a cor.
- **Imagem girada:** reamostrar no ângulo, com interpolação, já na resolução de gravação, **antes** de transformar em pontos. Fundo dos cantos é vazio, sem disparo.
- 90, 180 e 270 graus: troca exata, sem perda.
- A prévia mostra a imagem girada como será gravada, com o tempo.

**Interface.** O aviso atual some. Girar pela alça mostra o ângulo e prende de 15 em 15 com Shift.

**Estados:** janela estreita; 150%; imagem reta; girada; grande demais (reduz e avisa); calculando.

**6. Interfaces.** `.lart` já guarda o ângulo. Arquivo antigo com imagem girada passa a sair girado: avisar ao abrir.

**7. Procedimento.** Medidas; textos; giro exato; giro livre; prévia.

**8. Decisões.** Girar o cinza e só depois pontilhar: girar pontos cria desenhos falsos.

**9. Proibido.** Disparo em canto vazio. Mudar potência ou velocidade.

**10. Riscos.** Imagem de 300 mm a 0,05 mm: trabalhar por faixas.

**11. Resultado esperado.** Tela, giro, testes e capturas.

**12. Pronto quando.**

- nada cortado em 1024 x 768 e a 150%;
- retângulo cinza girado 30 graus: a área gravada difere menos de 1%;
- 4 giros de 90 graus devolvem a imagem idêntica;
- nenhum `S` acima de zero nos cantos vazios;
- os 29 testes de saída continuam iguais para imagem sem giro.

**13. Parar e perguntar.** Se o arquivo antigo girado precisar manter o comportamento velho.

**14. Referências.** `laserart/tests/test_laserart_output.lpr`.
