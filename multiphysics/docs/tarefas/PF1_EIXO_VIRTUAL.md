# PF1: eixo virtual com motor de passo

**1. Contexto.** É o tijolo das próximas: a CNC (PF2) são três eixos destes, e a esteira do braço (PF5) é um. Hoje `TAxisRuntime` já tem rampa, curso, homing e falhas, mas a carga é um número digitado: **massa, passo do fuso e inércia não entram na conta**.

**2. Finalidade.** Responder: "este motor move esta carga nesta velocidade, ou perde passo, e quando?" Errar para o lado otimista faz a pessoa comprar motor fraco.

**3. Requisitos atendidos.** Fase F1 do roteiro.

**4. Entradas.** PF0, partes 3 e 5.

![Resultado do eixo](telas/tela_1_eixo.png)

**5. Especificação**

**Equações (SI)**

| Grandeza | Conta |
| --- | --- |
| Força na carga | `F = m·a + F_atrito + F_corte + m·g·sen(θ)`; o atrito tem o sinal contrário ao movimento |
| Torque pelo fuso, passo `p` | `T = F·p/(2π·η)` |
| Torque pela correia, raio `r = N·passo/(2π)` | `T = F·r/η` |
| Torque para girar motor e fuso | `T_J = (J_motor + J_fuso)·α`, com `α = a·2π/p` ou `a/r` |
| Torque pedido | `T + T_J` |
| Torque disponível | da curva torque x velocidade; sem curva, reta de `T_parado` até zero em `v0`, marcada ESTIMATIVA |
| Passos por mm | `passos_por_volta · micropasso / avanço_por_volta` |
| Tempo do trapézio | se `d ≥ v²/a`: `d/v + v/a`; senão `2·√(d/a)` |

A massa já está em `F`: não some a inércia refletida dela de novo.

**Perda de passo:** quando o pedido passa do disponível, o motor estola. Ele **para**, e os passos seguintes se perdem até um novo comando. O modelo atual zera a velocidade e tenta acelerar de novo a cada passo; decida na PF0 qual comportamento os testes atuais fixam e trate a mudança como opção do modelo novo.

**Micropasso** muda a resolução, não a força. A tela explica isso ao lado do campo, porque é engano comum.

**Modelo único** de motor de passo e de perfil de velocidade, genérico, na CHATGPT. Os três atuais passam a usá-lo sem mudar o resultado dos testes existentes.

**Caso de conferência, feito à mão**

Carga 2 kg, fuso de 8 mm, rendimento 0,9, atrito 5 N, 100 mm a 100 mm/s com 1.000 mm/s², inércia 5,4·10⁻⁶ kg·m², horizontal, sem corte:

- força `2·1 + 5 = 7 N`; torque do fuso `7·0,008/(2π·0,9) = 0,00990 N·m`;
- `α = 785,4 rad/s²`; torque da inércia `0,00424 N·m`; **pedido 0,01414 N·m**;
- tempo do percurso `1,0 + 0,1 = 1,100 s`; 400 passos por mm com 200 passos e 1/16;
- motor de 0,020 N·m parado e zero a 200 mm/s: **perde passo a 58,6 mm/s, aos 0,0586 s**;
- a 50 mm/s não perde, e o percurso leva 2,05 s.

**Interface**

Tipo novo, **Eixo virtual**, no Novo teste, com cinco etapas:

| Etapa | Campos | Ajuda |
| --- | --- | --- |
| 1 Dados do teste | os de sempre | |
| 2 Eixo e carga | massa, inclinação, atrito, força de corte, fuso ou correia, rendimento, curso | desenho do eixo que muda com o que se escolhe; "Não sei o atrito" oferece um valor de costume, marcado estimativa |
| 3 Motor | lista de motores comuns ou próprio; torque, inércia, passos, curva | colar a curva como tabela; o gráfico aparece ao lado |
| 4 Movimento | distância, velocidade, aceleração, micropasso | mostra o tempo do percurso enquanto digita |
| 5 Resultado | | tela 1 |

**Resultado**, de cima para baixo: a conclusão em uma frase; posição, torque e velocidade **com o mesmo eixo de tempo**; à direita, a situação, as conferências e **O que resolveria**, calculado de verdade, com **Testar com 50 mm/s**.

- Passar o mouse mostra os valores do instante nos três gráficos.
- O ponto da falha tem uma linha vermelha nos três.
- **Guardar para comparar** sobrepõe o ensaio anterior em cinza.

**Estados:** faltando dado (apontado no campo); atende com folga (diz a folga em %); atende no limite (menos de 30% de folga, laranja); não atende; eixo travado; fim de curso atingido; movimento curto demais para chegar à velocidade ("Chega a 63 de 100 mm/s; não há espaço para acelerar mais").

**6. Interfaces.** `TAxisRuntime` continua com os campos atuais. `.mphys` antigo abre igual.

**7. Procedimento.** Modelo e testes na CHATGPT; trocar os três usos; etapas; resultado; sugestões.

**8. Decisões.** Passo de tempo fixo e pequeno, com o instante da falha achado por interpolação, e não arredondado ao passo.

**9. Proibido.** Mostrar "aprovado" sem a curva do motor ou o aviso de estimativa. Sugerir motor de marca.

**10. Riscos.** Torque em N·cm e kgf·cm nos catálogos: aceitar com a unidade e converter. Atrito com sinal errado ajudando o movimento. Eixo vertical: parado também precisa de torque.

**11. Resultado esperado.** Unidade genérica com teste, tipo novo, exemplo pronto e capturas.

**12. Pronto quando**

- o caso à mão bate em 0,5%;
- com torque folgado, a posição real é a comandada, sem passo perdido;
- eixo vertical de 2 kg parado pede `m·g·p/(2π·η)`;
- travado, torque zero e fim de curso têm teste próprio;
- os testes atuais de máquina dão o mesmo resultado;
- uma pessoa sem formação em mecânica diz, só pela tela, se o motor serve.

**13. Parar e perguntar.** Se unificar os modelos mudar um resultado que o usuário já viu.

**14. Referências.** `tests/test_machine_xyz.lpr`, `tests/test_cnc_cycle.lpr`.
