# PF5: braço robótico

**1. Contexto.** O usuário escolheu o braço como primeira referência da simulação no tempo. O MultiArm já controla um braço de verdade; a biblioteca CHATGPT tem o modelo (`airobot_model`), a cinemática inversa (`airobot_kinematics`) e os limites (`airobot_safety`). Falta a força.

**2. Finalidade.** Dizer se o braço alcança, se levanta e em qual posição falha.

**3. Requisitos atendidos.** Fase F3 do roteiro.

**4. Entradas.** PF1; perfil `multiarm/samples/perfis/doctor_bancada.json`; `projects/samples/robo/01_braco_doctor/README.md`, com o que ainda falta medir.

**5. Especificação**

- Ler o perfil `CHATGPT.RobotProfile`. Acrescentar, sem quebrar os arquivos atuais: massa, centro de massa e inércia de cada elo; torque, velocidade e atrito de cada junta. Faltou, a tela pergunta.
- **Torque parado** em cada junta: `T = g·Σ(m·d)`, com `d` a distância horizontal da junta até o centro de cada massa depois dela.
- **Em movimento:** Newton-Euler recursivo, que soma inércia, giro e gravidade.
- **Alcance e singularidade:** aviso quando o braço chega ao limite ou estica totalmente.
- **Colisão simples:** elos como cápsulas, contra a mesa, o próprio braço e caixas da bancada.
- Junta linear (a esteira) usa o eixo da PF1.

**Conferência à mão:** elos de 70 e 92 mm na horizontal, 20 g a 35 mm, 25 g a 116 mm e peça de 5 g a 162 mm: torque no ombro `9,80665 · (0,0007 + 0,0029 + 0,00081) = 0,04325 N·m`. Na vertical, zero. São números de teste, não medidas do braço real.

**Interface**

Tipo novo, **Braço robótico**: 1 Dados do teste, 2 Braço e carga, 3 Motores, 4 Movimento, 5 Resultado.

- O braço em 3D está em todas as etapas. Arrastar a ponta move o braço, com o torque de cada junta ao lado, em tempo real.
- **Cor por junta** com o número: "Ombro 112%". Verde até 70%, laranja até 100%, vermelho acima, sempre com o percentual escrito.
- **Mapa do que ele levanta:** vista de lado com as posições em que aguenta a carga, em faixas. Mexer no peso redesenha. Responde "até onde ele vai com esta peça?" sem simular.
- Etapa 4: escolher pontos clicando ou por uma lista (Ir, Esperar, Pegar, Soltar).
- Dado que falta vira pergunta no lugar, com como medir: "Pese o antebraço com o servo. Uma balança de cozinha serve."

**Estados:** sem perfil; com dado faltando; parado; em movimento; fora de alcance (mostra o ponto mais próximo possível); perto da singularidade; colisão; tudo dentro do limite.

**6. Interfaces.** Não abrir porta nem mandar comando ao braço. A troca com o MultiArm é só o arquivo de perfil.

**7. Procedimento.** Força parada, força em movimento, mapa, tela, pontos.

**8. Decisões.** Corpos rígidos, sem folga nem flexão, e isso escrito em "O que não foi simulado".

**9. Proibido.** Usar o torque de catálogo do SG90 sem marcar ESTIMATIVA. Começar o projeto do braço do Doctor: esta tarefa só constrói a capacidade.

**10. Riscos.** Sentido e zero dos ângulos do perfil diferentes do costume: conferir com uma posição fotografada em `multiarm/projects/esteira_robotica/imgs`.

**11. Resultado esperado.** Dinâmica genérica na CHATGPT com teste, tipo novo e capturas.

**12. Pronto quando**

- o caso à mão bate em 0,1%, e na vertical dá zero;
- a energia de um pêndulo duplo sem atrito varia menos de 0,5% em 10 s;
- ida e volta entre posição e ângulos com erro menor que 0,1 mm;
- ponto fora de alcance é dito, e não aproximado em silêncio;
- mudar 5 g para 20 g muda o mapa na hora.

**13. Parar e perguntar.** Pelas medidas da lista do exemplo, quando ele quiser começar o braço real.

**14. Referências.** `third_party/chatgpt/AIRobot/`, `multiarm/docs/INVENTARIO_DOCTOR.md`.
