# MultiArm — documentação de desenvolvimento
Data: 20/12/2026. Estado inicial: especificação aprovada; implementação pendente.
Atualizado em 21/12/2026: primeira versão do aplicativo, somente simulação (subtarefas A01.1, E09.1 e A05.1 em tasks.md; guia de uso em [../README.md](../README.md)).

MultiArm será o novo aplicativo da MultiSuite, na subpasta `multiarm/` do repositório MultiCNC. Seu objetivo é programar processos repetitivos de manipulação e montagem com braços robóticos de vários fabricantes, usando visão e IA para verificar e corrigir a execução. Não é um construtor exclusivo do braço Doctor.

## Ordem obrigatória de leitura
1. [REQUISITOS.md](REQUISITOS.md): escopo aprovado pelo proprietário.
2. [ARQUITETURA.md](ARQUITETURA.md): divisão entre aplicação e biblioteca CHATGPT.
3. [PROTOCOLOS_E_REFERENCIAS.md](PROTOCOLOS_E_REFERENCIAS.md): fontes e componentes existentes.
4. [tasks.md](tasks.md): fila de execução, dependências, critérios de aceite e autorização para subtarefas.

## Regra de trabalho
Antes de criar um novo componente, localizar o equivalente na biblioteca CHATGPT e nos projetos próprios. Reutilizar o existente; estender se incompleto; criar somente quando não existir. Registrar cada escolha, referência, versão, testes e limitações no tasks.md. Não confundir documentação com implementação ou validação física.

Estrutura prevista: multiarm/src (Lazarus), multiarm/firmware, multiarm/projects (incluindo projeto mecânico do Doctor), multiarm/simulator, multiarm/tests, multiarm/docs. Os componentes genéricos de robótica, automação e visão ficam no repositório CHATGPT, e não duplicados no MultiCNC. 
