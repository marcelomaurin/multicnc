# MA00: entrega (Claude, 27/12/2026)

## O que mudou

- **Acentos:** cerca de 500 linhas em 26 unidades. Vale para telas, dicas, mensagens de erro, exemplo do motor e pedidos à IA. O calendário gravado como `padrao` aparece como "Padrão".
- **Botões:** nenhum texto cortado. "Aceitar" e "Recusar" sem ícone, lado a lado, ou um sobre o outro se não couberem; "Gerar com IA" e "O que faço agora?" com largura inteira; "Criar tarefas com IA" abaixo de Aplicar.
- **Largura mínima:** passou de 1000 para 1024, para caber o botão de reduzir.
- **Altura curta:** sai primeiro a lista de cadeias, depois os botões se aproximam e só então a lateral rola.
- **Escala do Windows (defeito achado aqui):** o programa se declarava ciente da escala, mas as medidas ficavam em 100%. A 150%, a letra crescia e o botão não. A unidade nova `src/view/multiproject_dpi.pas` ajusta a janela, as vistas e as seis janelas por cima.
- **`test_multiproject_toolctx`:** não estava travado. Ele falhava e abria uma janela de erro que ninguém via. A causa era do teste: desde 24/12 o Ctrl+S do MakePCB vem do menu, e o teste acionava a tecla antiga. Agora aciona o item do menu que tem o atalho, e uma falha sai como `FAIL`. O projeto do teste ganhou a pasta do PascalScript, que faltava no fluxo MultiProject CI.
- **Testes de console:** usam `cwstring` no Linux. Sem ela, um programa sem janela relê os acentos do JSON em dobro. No aplicativo isso não acontece.

## Testes (Linux, FPC 3.2.2, Lazarus 3.0)

| Teste | Antes | Agora |
| --- | --- | --- |
| Tela | 160 | **187**: textos dos botões nas 8 páginas, em 3 tamanhos de janela, e altura da lateral |
| Regras na tela | 34 | 34 |
| Ferramentas (`toolctx`) | parava | **7** |
| Estados, núcleo, custos, grafo | 132, 112, 154, 88 | iguais |
| Vínculos, recursos, regras, cronograma, IA | 86, 116, 145, 82, 24 | iguais |
| IA com servidor simulado | ok | ok |

`PASS` em todos. O teste de tela também passou com a tela a 125%, 150% e 200% (`xvfb-run -s "-screen 0 2100x1400x24 -dpi 144"`). As expectativas dos testes mudaram só para o texto novo, sem encurtar.

**Projetos antigos:** os 5 `.mproj` do repositório, lidos e regravados pelas versões de antes e de agora, dão o mesmo texto.

## Não testado

- Windows, nem `bin/multiproject.exe` recompilado: a versão instalada continua a antiga.
- Mudar a escala com o programa aberto, ou arrastar para outro monitor com escala diferente: a medida é a da abertura.
- IA real e banco PostgreSQL.

## Diferente da ficha, e o que ficou

- Pastas (`fabricacao/`), chaves (`rotacao`) e as linhas da folha de torno que o verificador procura continuam sem acento, porque são lidas de arquivo.
- Uma chave técnica escrita "rotação" ainda não é reconhecida pela regra que procura "rotacao". Já era assim.
- Fora desta área: a 150% o título e o subtítulo do cabeçalho comum (`TSuiteHeader`) se encostam; e a mensagem "deveria ser numero" vem da biblioteca CHATGPT.
- No Quadro, o nome da tarefa some atrás de "conflito" ou "crítica" em coluna estreita. Não é botão; fica anotado para a MA02.

Capturas em [antes/](antes/) e [depois/](depois/).
