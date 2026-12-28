# MNote2 — programação na MultiSuite

Pedido do usuário: o MNote2 deve aparecer como ambiente de programação da MultiSuite, não apenas ser chamado pelo MultiCAD.

- Novo ID estável `stiMNote2` ao final do enum, mantendo os ordinais existentes.
- Registro, grupo PROGRAMAR na bandeja, seção Programar na central, busca e associação inicial de arquivos-fonte.
- Launcher usa MNote2 instalado lado a lado ou o executável do projeto de desenvolvimento, com diretório de trabalho do editor.
- O instalador completo já inclui MNote2 do ramo master independente; não alteramos instalador, o fork nem binários nesta entrega.
- Testes de console executados no Windows: registry (16 ferramentas), launcher delivery (inclui arquivo Pascal com espaços e prioridade do instalado), launcher paths, workspace e workspace validation, todos aprovados. Os testes do launcher usam um processo de teste no lugar do MNote2, não o editor real.
- Testes de interface atualizados para verificar o grupo, busca e destino. A compilação/execução GUI e a instalação final devem ser conferidas separadamente.
