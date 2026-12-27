# SU2: central de testes que explica

**1. Contexto.** A central roda os testes e mostra o resultado, mas falha de ambiente e defeito do programa parecem a mesma coisa. Nesta semana, seis falhas eram do ambiente.

**2. Finalidade.** Saber em um minuto se há defeito de verdade.

**3. Requisitos atendidos.** `multisuite/docs/TESTING.md`.

**4. Entradas.** Central atual; `tools/verify_suite.py` e o relatório dele.

**5. Especificação.**

- Quatro resultados: passou, falhou, **pulado** (com o motivo) e não compilou. Pulado nunca conta como aprovado.
- Por falha: a última verificação, em português, o arquivo e a linha.
- Comparar com a última vez: "Novo desde ontem".
- Rodar só os que falharam, ou só um programa.
- Relatório em um arquivo, para enviar.

**Interface.** Uma linha por programa, com barra e número; abrir mostra os testes. Topo: "212 passaram, 1 falhou, 3 pulados".

**Estados:** nunca rodou; rodando, com **Parar**; tudo certo; falhou; tempo esgotado; sem compilador.

**6. Interfaces.** O verificador passa a emitir "pulado": é mudança em `tools/`, avisar antes.

**7. Procedimento.** Verificador; leitura; tela.

**8. Decisões.** Uma fonte só: o relatório do verificador.

**9. Proibido.** Esconder falha conhecida.

**10. Riscos.** Teste que abre janela em computador sem tela.

**11. Resultado esperado.** Central, verificador e testes.

**12. Pronto quando.**

- `test_draft` do MultiCAD sem OpenCascade aparece como pulado;
- um teste quebrado de propósito mostra arquivo e linha;
- parar no meio guarda o que já rodou.

**13. Parar e perguntar.** Não há.

**14. Referências.** `docs/REVISAO_DAS_TAREFAS.md`.
