# SU1: o painel da suíte

**1. Contexto.** O painel parece de outro programa: `TButton` cinza, "Visao geral", "Configuracoes", lateral com dois blocos disputando espaço e um terceiro cortado. E gerencia etapas de projeto, que hoje é função do MultiProject.

**2. Finalidade.** Uma porta de entrada: achar e abrir o programa certo.

**3. Requisitos atendidos.** Guia de interface; `docs/PENDENCIAS.md`, MultiSuite.

**4. Entradas.** `multisuite_main.pas`; bandeja; `TSuiteLauncher`.

**5. Especificação.**

- Cartões com ícone, nome e **o que se faz com ele**, em frases de uso: "Desenhar uma peça", "Cortar madeira", "Fazer uma placa". Grupos: Planejar, Projetar, Preparar, Fabricar, Conferir.
- Busca por palavra: "gravar foto" acha o LaserArt.
- **Continuar:** os últimos arquivos de todos os programas, com data.
- Cartão do MultiProject em destaque: "Começar um projeto".
- Projeto `.msuite` antigo continua abrindo, num item de menu, com a opção de levar os arquivos para o MultiProject.
- Programa não instalado aparece apagado, com o motivo.

**Estados:** primeira vez; com recentes; busca sem resultado; programa ausente; já aberto (traz para a frente); falhou ao abrir.

**6. Interfaces.** `.msuite` e a linha de comando não mudam.

**7. Procedimento.** Capturas; cartões; busca; recentes; projeto antigo.

**8. Decisões.** Não apagar o que lê `.msuite`: pode haver arquivo guardado.

**9. Proibido.** Duplicar funções do MultiProject. Apagar `multisuite_project.pas` sem perguntar.

**10. Riscos.** Recente apontando para arquivo sumido.

**11. Resultado esperado.** Painel, testes e capturas.

**12. Pronto quando.**

- os 15 programas abrem pelo painel;
- "madeira" acha MakeRouter e RouterArt;
- nenhum `TButton` cru na janela;
- um `.msuite` antigo abre igual.

**13. Parar e perguntar.** Se o usuário ainda usa os projetos `.msuite`.

**14. Referências.** `multisuite_tray`.
