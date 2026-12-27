# CAD4: PDF em escala e conferência final

**1. Contexto.** O SVG e o DXF existem. A oficina e o cliente pedem PDF. O MultiProject vai anexar o desenho à documentação para aprovação.

**2. Finalidade.** Uma folha que, impressa em 1:1, mede certo com a régua.

**3. Requisitos atendidos.** Fase 7: saída em PDF.

**4. Entradas.** CAD2 e CAD3. A biblioteca do Free Pascal tem `fppdf`; veja antes se a CHATGPT já exporta PDF.

**5. Especificação**

- PDF com linhas vetoriais, texto pesquisável e fonte embutida com acentos e Ø, no tamanho exato da folha.
- Uma página por folha; título, autor e revisão nos dados do arquivo.
- DXF: conferir os acentos. O formato R12 não usa UTF-8, e hoje "ISOMÉTRICA" é gravado assim.
- Carimbo: título, material, massa, escala, tolerância geral, autor, data, revisão, folha, diedro.

**Interface**

- **Exportar PDF** mostra a conferência só se houver algo: "Falta cotar a altura do ressalto. **Cotar agora** / **Exportar assim**". Está tudo certo, exporta direto.
- Depois: "suporte.pdf gravado. **Abrir** / **Mostrar na pasta**".
- O aviso de impressão aparece uma vez: "Na impressora, use 'Tamanho real'".
- Carimbo se edita clicando nele. O que se repete (autor, empresa) fica guardado.

**Estados:** pronto; com pendência; arquivo aberto noutro programa ("Feche o suporte.pdf e tente de novo", sem perder nada); sem permissão na pasta; exportado.

**6. Interfaces.** Saída também pela linha de comando, sem janela, para o MultiProject: `multicad --drawing <peça.mcad> <saida.pdf>`.

**7. Procedimento.** PDF; fonte; DXF; carimbo; conferência; linha de comando.

**8. Decisões.** A conferência avisa e não impede.

**9. Proibido.** PDF como imagem. Embutir fonte sem licença para isso.

**10. Riscos.** Espessura de linha em pontos, e não em milímetros.

**11. Resultado esperado.** Exportador, carimbo e um PDF de exemplo.

**12. Pronto quando**

- no PDF em 1:1, a linha de 80 mm tem 226,77 pontos, com erro menor que 0,1;
- "Aço", "Revisão" e "Ø20" são achados pela busca do leitor;
- o DXF abre com acentos certos em dois programas;
- arquivo aberto noutro programa não derruba o MultiCAD.

**13. Parar e perguntar.** Se for preciso uma biblioteca nova para o PDF.

**14. Referências.** `fppdf`, `third_party/chatgpt/AIFiles`.
