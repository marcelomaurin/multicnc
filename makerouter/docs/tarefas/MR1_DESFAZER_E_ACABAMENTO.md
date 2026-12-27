# MR1: desfazer e acabamento

**1. Contexto.** O MakeRouter não tem desfazer. A tela tem textos sem acento ("Saida", "Simulacao", "Desenhe a peca"), a ajuda da etapa 1 é cortada no meio da frase e **Aplicar** fica escondido pela metade.

**2. Finalidade.** Errar uma forma não pode custar o desenho.

**3. Requisitos atendidos.** Fase 2 do `TAREFA.md`.

**4. Entradas.** `TMRProject` e o JSON `.mrouter`; `aiundohistory`.

**5. Especificação.**

- Histórico por fotos, com um passo por gesto: mover, mudar medida, excluir, importar, criar percurso.
- Percurso calculado não entra na foto: ao desfazer, fica marcado "recalcular".
- Acentuar os textos junto com a chave da tradução.
- Ajuda com altura pelo texto. O botão principal da etapa fica sempre visível, fora da área que rola.
- Os nove pontos de zero: um desenho da chapa com nove bolinhas, em vez de TL, TC, TR. O nome por extenso aparece embaixo: "Canto inferior esquerdo".

**Interface.** Desfazer e refazer na barra de cima, com a dica dizendo a ação.

**Estados:** nada a desfazer; percurso desatualizado; arquivo salvo e intocado; arrastando.

**6. Interfaces.** `.mrouter` não muda.

**7. Procedimento.** Histórico com teste; textos; ajuda e botão; pontos de zero.

**8. Decisões.** Foto do projeto: é pequeno e sem risco de comando esquecido.

**9. Proibido.** Mudar o G-code gerado.

**10. Riscos.** Chave de tradução sem acento em `multisuite_i18n.pas`, que é comum: avisar antes.

**11. Resultado esperado.** Código, testes e capturas.

**12. Pronto quando.**

- 15 ações e 15 desfazer devolvem o arquivo idêntico;
- o G-code do exemplo sai igual antes e depois, byte a byte;
- nenhum texto sem acento ou cortado, a 100% e a 150%;
- `test_makerouter_ui` mantém as 29 verificações e ganha as novas.

**13. Parar e perguntar.** Se um texto da tabela comum for usado por outro programa.

**14. Referências.** `multicad/src/core/multicad_undo.pas`, como referência de uso.
