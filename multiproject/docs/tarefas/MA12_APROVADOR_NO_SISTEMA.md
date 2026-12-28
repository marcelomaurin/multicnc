# MA12: o aprovador entra no sistema

> Entregue em 27/12/2026: [entrega](entregas/MA12/ENTREGA.md). Quem cadastra as pessoas é um administrador (usuário, 28/12/2026). Falta preparar um servidor real.

**1. Contexto.** Segunda forma de aprovar. O MultiProject é programa instalado, **não web**: o aprovador usa o próprio MultiProject no computador dele, ligado ao mesmo banco PostgreSQL. O banco já guarda projetos (`multiproject_pg_store.pas`), mas não há cadastro nem entrada de pessoas.

**2. Finalidade.** A aprovação é feita por quem aprova, sem intermediário, e o registro prova isso.

**3. Requisitos atendidos.** `../APROVACAO_DO_PROJETO.md`, forma 2.

**4. Entradas.** MA08; tabelas `organizations` e `projects`.

**5. Especificação**

- Tabelas novas por migração: pessoas, papéis por projeto, pedidos e respostas de aprovação.
- **Senha nunca guardada:** só o resultado de PBKDF2 ou Argon2, com sal por pessoa. Bloqueio crescente depois de cinco erros.
- **A regra vale no banco,** e não só na tela: a resposta é gravada por uma função que confere a pessoa, o papel, a versão e se o pedido está aberto. Um programa alterado não consegue aprovar por outro.
- O usuário de banco do aprovador só lê projetos em que ele tem papel e só grava resposta.
- O `.mproj` recebe uma cópia da resposta; o original é o do banco.

**Interface: a jornada de quem nunca abriu o programa**

1. Abre o MultiProject e escolhe **Entrar para aprovar**.
2. Tela de entrada: endereço já preenchido pelo arquivo de convite, e-mail e senha. Primeira vez: cria a senha com o código do convite.
3. Cai direto em **Para você aprovar**, e não num projeto vazio: "Braço para tampinhas, versão 3. Pedido por Marcelo há 2 horas."
4. Abre a documentação em modo de leitura: sem lateral, sem cronograma, sem termo de projeto. Índice, texto, imagens e, em versão nova, **O que mudou** aberto primeiro.
5. Pode marcar um trecho e escrever um comentário.
6. Rodapé fixo com três ações: **Aprovar esta versão**, **Pedir mudança…**, **Recusar…**. As duas últimas pedem o motivo.
7. Aprovar mostra a frase exata: "Você aprova a versão 3 de Braço para tampinhas. A produção poderá começar." e **Aprovar**.
8. Termina em "Aprovado. Marcelo já pode começar." Nada mais a fazer.

Do lado do desenvolvedor, a resposta aparece na conversa sem recarregar.

**Estados:** nada para aprovar; pedido cancelado enquanto lia; versão nova chegou enquanto lia ("Saiu a versão 4. Esta não pode mais ser aprovada. **Ver o que mudou**"); sem ligação com o banco; senha errada; convite vencido; já respondido.

**6. Interfaces.** Mesmo programa e mesmo instalador. Quem tem os dois papéis vê **Para você aprovar** na lateral.

**7. Procedimento.** Migrações e regra no banco com teste real de PostgreSQL; entrada; lista; leitura; resposta; aviso.

**8. Decisões.** Sem página na internet, por decisão do usuário. Convite por arquivo, porque o programa não envia e-mail.

**9. Proibido.** Guardar senha. Aprovar pela chave do desenvolvedor. Expor o PostgreSQL na internet: a orientação é rede local ou VPN.

**10. Riscos.** Relógio do computador: a hora é a do banco. Dois aprovadores ao mesmo tempo: a função do banco resolve.

**11. Resultado esperado.** Migrações, entrada, tela do aprovador, testes com banco real, instruções de instalação e capturas.

**12. Pronto quando**

- uma pessoa que nunca viu o programa aprova em menos de 5 minutos, só com o convite;
- quem não tem o papel não aprova nem gravando direto no banco com o usuário dele;
- versão vencida não é aprovada;
- a forma aparece como `direct`, com nome e hora do banco.

**13. Parar e perguntar.** Quem cadastra as pessoas; se existe um servidor da casa ou da prefeitura; antes de criar qualquer usuário real.

**14. Referências.** `sql/migrations/`, `src/io/multiproject_pg_*.pas`.
