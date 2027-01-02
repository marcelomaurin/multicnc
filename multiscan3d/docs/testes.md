# Fita, malha nova e tela: 30/12/2026

Windows, FPC 3.2.2 Win64, com Kinect **simulado**.

| Teste | Verificações | O que prova |
| --- | --- | --- |
| `test_multiscan3d` | PASS 14 | máscara, medidas, período e formatos |
| `test_multiscan_autocal` | PASS 6 | eixo e sentido sem a fita |
| `test_multiscan_job` | PASS 6 | projeto, registro e recusas |
| `test_multiscan_tape` | PASS 14 | marcadores, ângulo (pior erro 0,44 grau) e PDF |
| `test_multiscan_surface` | PASS 10 | malha fechada, ajuste das vistas, versão leve e junção |
| `integration/test_multiscan_scan cinza` / `cor` | PASS 16 / 16 | scan inteiro sem a fita |
| `integration/test_kinect_reopen <fake_kinect10.dll>` | PASS 17 | capturas seguidas com um Kinect 360 que não fecha direito (só Windows) |
| `... bloco` | PASS 10 | bloco cinza simétrico com giro irregular, com a fita |
| `... mao` | PASS 10 | mesa girada à mão, com paradas |
| `... juntar` | PASS 9 | dois scans, em pé e deitado, viram um |

Erro médio da forma entre 0,3 e 0,7 mm; volume entre 96% e 104% do real. O sensor simulado tem ruído inventado: esses números **não** valem para o Kinect real.

Como rodar, na raiz do repositório: `python tools/verify_suite.py console multiscan3d` faz os cinco primeiros. Para o scan inteiro, compile `tests/integration/fake_freenect.lpr` e `tests/integration/test_multiscan_scan.lpr` com `-Fumultiscan3d/src/core -Fumultiscan3d/src/vendor/chatgpt -Fumultiscan3d/tests` e chame `test_multiscan_scan <fake_freenect.dll> <modo>`. O modo `cinza` mede tempo real: não rode muitos ao mesmo tempo. O fluxo `multiscan3d-ci.yml` roda tudo no Linux; passou em 30/12/2026 (`c8816ba`).

Não testado: Kinect 360 e Kinect One reais, fita impressa, botões com o mouse, medida de peça real e a revisão das traduções por quem fala os idiomas.

# Correcoes da digitalizacao — 30/12/2026
Windows, FPC 3.2.2 Win64, sem Kinect real:
- `test_multiscan3d` 12, `test_multiscan_autocal` 6, `test_multiscan_job` 6: PASS. O periodo da esfera agora e conferido com 0,1 s de folga (era 0,6 s).
- `test_multiscan_scan`, novo, PASS 11 com peca cinza e 11 com peca colorida: digitalizacao inteira, em tempo real, com um Kinect simulado que mostra a peca girando e provoca um quadro vazio, um quadro com buraco e uma falha de leitura. Volta real 9,1 s, medida 9,116 e 9,102 s; volume 107,9% e 108,6% do real (cubos de 6 mm); modelo nao espelhado. Sem a inversao do libfreenect, o mesmo teste falha.
- Como rodar: compile `fake_freenect.lpr` e `test_multiscan_scan.lpr` e chame `test_multiscan_scan <fake_freenect.dll> cinza` (ou `cor`). Cada um leva uns 20 s.
- Nao testado: Kinect real, Kinect One, Linux, medida de peca real, peca simetrica de uma cor so (recusada com aviso).

# Registro de validação — 29/12/2026
- FPC 3.2.2 Win64: compilação completa do MultiScan3D concluída; executável em bin/multiscan3d.exe na entrega local.
- test_multiscan3d: PASS 12 verificações. Esfera RGB-D sintética, período de 8,000 s / 7,500 RPM, 41 frames, voxel de 8 mm, volume estimado 1.753.088 mm³ e 1.650 faces quadrangulares (3.300 triângulos), 2 faces sem cor observada. STL, OBJ/MTL/BMP, PLY colorido e PLY de pontos gerados.
- test_multiscan_job: PASS 5 verificações (configuração persistente, recusa de substituição, faixa inválida, referência única e log).
- Leitor STL do MultiPhysics: PASS, 3.300 triângulos, superfície fechada e volume geométrico 0,001753088 m³.
- Interface: captura imgs/novo-scan.png renderizada e inspecionada, em PT-BR. A tabela de tradução cobre os principais comandos; não foi executada uma auditoria completa de todos os idiomas.
- Backend: a checagem real da dependência (--probe) informou ausência de libfreenect. O diagnóstico de biblioteca ausente funcionou. Não houve teste de sensor físico, precisão de medidas reais, alinhamento de cor, driver, captura 360° real ou repetibilidade. Sem conexão/motor/serial iniciado pelo teste.
- Código de registro do pacote CHATGPT compilado isoladamente; arquivos runtime do snapshot estão byte a byte idênticos aos propostos na biblioteca. Instalação do pacote no IDE e publicação nos repositórios não executadas.