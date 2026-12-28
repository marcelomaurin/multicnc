# MA12: entrega (Claude, 27/12/2026; cadastro só pelo administrador em 28/12/2026)

**Quem aprova já pode responder pelo próprio MultiProject.** Para usar, falta alguém preparar o PostgreSQL num servidor da rede: [passo a passo para o seu computador](../../../../sql/admin/NO_MEU_COMPUTADOR.md) ou [instruções gerais](../../../../sql/admin/README.md). Nenhum servidor nem usuário real foi criado.

Sem o banco ligado, nada muda: o pedido continua por Word e texto, com a resposta informada por quem conduz.

## Feito

- **Só o administrador cadastra** (decisão do usuário em 28/12/2026). Quem cuida do projeto pede pelo cartão da conversa, e o pedido aparece em **Projetos, Pessoas que aprovam**, tela que só existe no computador do administrador.
- **Convite.** O administrador grava um arquivo e recebe um código. O arquivo vai por um caminho e o código por outro. O código vale uma vez, por 7 dias.
- **Um cadastro serve para todos os projetos.** Quem cuida de cada projeto escolhe quem aprova entre os cadastrados. Retirar alguém tira de todos; as respostas já dadas ficam.
- **Enviar pelo sistema.** Vai a documentação da versão, com as imagens. A conversa e as tarefas não vão.
- **Projetos, Entrar para aprovar.** Janela só de quem aprova: entrar, lista **Para você aprovar**, leitura, comentário por trecho e três respostas. Abrir o arquivo de convite com o programa leva direto a ela.
- **Versão nova** abre no que mudou.
- **A resposta chega sozinha** à conversa, em até 10 segundos, com "no sistema" no lugar de "informado por".
- **Situações tratadas:** versão trocada ou pedido cancelado durante a leitura, entrada vencida, sem ligação, senha errada, convite vencido, já respondido. O texto escrito não se perde quando a entrada vence ou a rede cai.
- **A regra está no banco.** Os acessos novos não leem nem gravam a tabela de respostas; só chamam funções que conferem pessoa, papel, versão e pedido aberto. A hora é a do banco.
- **Senha:** PBKDF2 com 600.000 voltas e sal por pessoa. Nem a senha nem o código ficam no banco, no convite, no projeto ou no computador. Depois de cinco erros, a espera começa em 1 minuto e dobra.

Testes no Linux: `approvalserver` 106 com um PostgreSQL 16 de teste e 15 sem banco (novo), `approverui` 348 com servidor na memória, nos 11 idiomas (novo), `ui` 537, `i18n` 1834 com 1.937 textos, `ask` 192, `aiconfig` 136, `rules_ui` 34, `toolctx` 7, `refs` 41, console 20 de 20; CHATGPT: `test_aipasswordkey` 12 (novo). Para Win64, no Wine: `approverui` 348, `ui` 537 e `approvalserver` 15, sem banco.

![Pedido de cadastro](02_pedido_de_cadastro.png)
![Tela do administrador](02a_administrador.png)
![Convite e código](02b_codigo.png)
![Enviado](03_enviado.png)
![Primeira vez](05_primeira_vez.png)
![Para você aprovar](06_lista.png)
![Leitura](07_ler.png)
![O que mudou](13_o_que_mudou.png)
![Trocada durante a leitura](14_trocada.png)
![Confirmar](15_confirmar.png)
![Aprovado](16_aprovado.png)
![Sem ligação, com o texto guardado](10_sem_rede.png)
![Na conversa de quem pediu](12_na_conversa.png)

## Diferente da ficha

- **Para você aprovar** fica no menu Projetos, e não na lateral.
- O pedido e a resposta nascem no banco, mas quem conduz vê a versão guardada no projeto. Uma resposta para outra versão não entra.

## Limites

- **O dono do banco pode tudo.** A regra só segura quem usa os acessos separados.
- O administrador conhece o código e poderia usá-lo antes da pessoa. Refazer o convite de quem já tinha senha fica registrado, e aparece junto da resposta.
- O arquivo de convite leva a senha do acesso `multiproject_aprovador`. Sozinha ela não abre projeto nenhum.
- Dispensar a aprovação com o programa fechado em seguida pode deixar o pedido aberto no banco. A resposta que vier não entra no projeto.
- No Windows, a `libpq.dll` e as outras `lib*.dll` do PostgreSQL precisam estar ao lado do programa; o instalador ainda não as leva.
- **Não testado:** servidor real em rede, Windows ligado ao PostgreSQL, conexão com certificado, e uma pessoa de verdade fazendo o caminho em 5 minutos.
- Os textos nos outros idiomas foram feitos por IA e não foram revistos por falantes.
