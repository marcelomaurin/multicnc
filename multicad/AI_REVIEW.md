# Revisão paramétrica assistida por IA local

Em MultiCAD: **Ferramentas > Revisar peça com IA local...**. Termine antes a edição de esboço ou operação. Descreva o problema e o resultado esperado; informe a porta e o nome exato do modelo.

- O servidor deve oferecer `POST /v1/chat/completions` em `127.0.0.1` (Ollama ou llama.cpp em modo compatível com OpenAI). Porta padrão 11434; use a porta efetivamente configurada. Variáveis opcionais: MULTICAD_AI_PORT e MULTICAD_AI_MODEL.
- O envio exige confirmação; não há envio automático do arquivo .mcad completo nem chamada para servidor externo. A análise contém os estados e dependências das operações e os parâmetros editáveis.
- A IA responde em JSON com análise e, opcionalmente, uma única proposta numérica. Nesta fase: profundidade de extrusão/corte cego ou plano médio; ângulo de revolução; diâmetros de varredura circular; raio de filete; distâncias e ângulo de chanfro conforme o modo; espessura de casca; dimensões de furos e roscas conforme o tipo; módulo, largura e número de dentes de engrenagem; espaçamento, ângulo e quantidade de padrões ativos. Contagens precisam ser inteiras e os padrões lineares de duas direções ficam limitados a 500 instâncias por proposta. Não são aceitos comandos arbitrários, remoção de operações nem substituição de expressões.
- A proposta é reconstruída numa cópia isolada com o mesmo núcleo e tolerância de malha. Erros de reconstrução, aviso na operação alterada, alteração não preservada pelo motor, volume inválido, ausência de sólidos, B-Rep inválido ou malhas abertas impedem aplicação. O operador confere a alteração, corpos, volume e avisos, e confirma novamente. A alteração pode ser desfeita.
- Isso não prova que a peça atende ao requisito mecânico ou que toda geometria é correta. A IA pode sugerir uma ação inadequada, por isso a decisão permanece com o operador.

## Validação

O teste TestAIReview de test_multicad.lpr cobre parser, parâmetros não permitidos, preview em cópia, rejeição de profundidade zero, preservação da peça e expressões. Os testes existentes de geometria permanecem ativos. Validar também manualmente com Ollama/llama.cpp local: servidor indisponível, resposta inválida, análise sem ação, rejeição pelo usuário, confirmação e desfazer. A chamada HTTP usa thread de trabalho; o diálogo de espera não pode ser encerrado até o retorno. A integração não foi homologada para serviços remotos ou autenticação.

## Próximas etapas

Expandir a lista de ações por operação com testes de regressão específicos (cotas de esboço, espelhamento e criação de operações), fornecer imagens de prévia antes/depois e executar testes com modelos locais reais. Não ampliar ações sem validação geométrica independente.
