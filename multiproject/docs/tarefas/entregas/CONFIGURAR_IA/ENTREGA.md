# Configurar IA: conta, chave ou modelo local (Claude, 27/12/2026)

Pedido do usuário: "distinguir no provedor usando API e provedor usando a conta".

- A tela (`src/app/multiproject_aiconfig.pas`) começa por "Como você quer usar a IA?": com a conta que já tenho, com chave paga por uso, ou modelo na minha máquina. Só aparecem os provedores e os campos daquela escolha.
- **ChatGPT pela conta:** mostra se o Codex está instalado, sem conta, conectado ou com chave paga. A consulta roda em segundo plano. O login oficial só abre com o clique em **Entrar com o ChatGPT**.
- **Google Antigravity** voltou, com o aviso dos termos. Roda em modo de plano, numa pasta vazia e temporária, longe dos arquivos da pessoa.
- **DeepSeek, Qwen, Kimi e GLM:** aviso de não enviar dado pessoal ou de prefeitura sem autorização.
- A chave de um provedor nunca vai para outro. Configuração antiga abre e grava igual. Quem nunca configurou começa pela conta.
- Falha da conta tem texto próprio ("A conta da IA não está pronta para uso.").

Testes (Linux): `test_multiproject_aiconfig` (novo, com `codex` e `agy` de mentira) `PASS: 136 checks`, também a 150% e com a letra do CI; `test_multiproject_i18n` `PASS: 426 checks`, 1.014 textos em 11 idiomas; CHATGPT `test_aicodexbridge` com 61 verificações.

Não testado: conta, chave e login de verdade; Windows. Os termos das empresas foram lidos em 27/12/2026 e podem mudar.
