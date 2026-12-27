# MR3: texto com a fonte do computador

**1. Contexto.** O texto do MakeRouter usa letra de traço, boa para gravar na linha. Para V-Carve, a ajuda manda converter noutro programa. O LaserArt já tira o contorno da fonte com erro de 0,032 mm em letra de 60 mm.

**2. Finalidade.** Placa com nome, que é o uso mais comum da máquina.

**3. Requisitos atendidos.** Fase 2 e fase 6 do `TAREFA.md`; fila do `AGENTS.md`.

**4. Entradas.** `laserart/src/core/laserart_fontoutline.pas` (`FontOutline`); MR2.

**5. Especificação.**

- Usar a unidade do LaserArt pelo caminho, sem copiar.
- Campos: texto em várias linhas, fonte, tamanho pela **altura da maiúscula em mm**, negrito, itálico, espaço entre letras e linhas, alinhamento.
- O texto continua editável. Os contornos são guardados junto, para o desenho sair igual num computador sem a fonte.
- Letras que se tocam: **Soldar letras**, ligado por padrão em letra cursiva.
- Traço continua existindo: "Traço único, para gravar na linha" e "Contorno, para V-Carve e bolsão".

**Interface.** Lista de fontes com o próprio texto da pessoa em cada uma, as usadas por último em cima. **Aviso de tamanho:** "Com a fresa V de 60 graus, os cantos internos perdem 0,3 mm", com a prévia do V-Carve.

**Estados:** fonte ausente (desenha o contorno guardado e diz qual falta); caractere que a fonte não tem; texto maior que a chapa; vazio.

**6. Interfaces.** Arquivo antigo mantém o texto de traço.

**7. Procedimento.** Contorno; edição; solda; aviso; prévia.

**8. Decisões.** Altura da maiúscula, e não pontos: é o que se mede com régua.

**9. Proibido.** Embutir a fonte no arquivo.

**10. Riscos.** Contorno diferente entre Windows e Linux: por isso ele fica guardado.

**11. Resultado esperado.** Texto novo, testes e capturas.

**12. Pronto quando.**

- "ABC" com 30 mm de altura mede 30 mm, com erro menor que 0,1;
- "Ação" sai com cedilha e til, e os furos das letras são furos;
- abrir num computador sem a fonte dá o mesmo G-code;
- o V-Carve de uma letra passa pela simulação sem invadir a parede.

**13. Parar e perguntar.** Se `FontOutline` precisar mudar: o LaserArt e o RouterArt dependem dela.

**14. Referências.** Correção R5, no `AGENTS.md`.
