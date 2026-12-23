# Projeto Esteira Robótica (Doctor Adaptado)

Projeto mecânico, eletrônico e de visão da bancada **Esteira Robótica** utilizada no **MultiArm**, adaptado do módulo de transporte do projeto **Doctor** (`marcelomaurin/doctor`, commit `c740f9cd75e84dc91e8007b861466e283d7b6358`).

- **Referência de origem:** [docs/INVENTARIO_DOCTOR.md](../../docs/INVENTARIO_DOCTOR.md) e [firmware/README.md](../../firmware/README.md)
- **Firmware de referência:** [Transporte_firmware.ino](../../firmware/doctor/Transporte_firmware/Transporte_firmware.ino) (o firmware usado na bancada é uma **versão resumida** focada em braço + esteira, sem os periféricos laboratoriais completos do Doctor)

---

## 1. Hardware da bancada (observado nas fotos)

| Subsistema | Descrição |
| --- | --- |
| **Controladora** | **Arduino Mega 2560** com **Mega Sensor Shield V2.0**, alimentação externa pelos bornes do shield e conexão USB serial (`9600 bps`) com o PC. |
| **Trilho / Esteira** | Perfil de alumínio V-slot com correia dentada, tensor impresso em 3D na extremidade livre e carro móvel (curso medido de `450 mm`). |
| **Acionamento da esteira** | Motor de passo acoplado a placa driver de passo (módulo com CI driver e 4 LEDs indicadores A/B/C/D) ligada ao shield. |
| **Fins de curso** | 2 módulos de chave fim de curso com LED indicador nas extremidades do trilho (`FIMA1` e `FIMA2`). |
| **Braço robótico** | Braço articulado impresso em 3D montado sobre o carro da esteira, com **3 servos SG90 (9g)** para **Base**, **Ombro** e **Cotovelo** (`0..180°`, centro em `90°`) + **1 servo SG90** para a **Garra (pinça)**. |
| **Visão** | Sensor **Microsoft Xbox 360 Kinect** (câmera RGB + mapa de profundidade) posicionado junto à bancada para detecção de peças e vigia. |

---

## 2. Adaptação e firmware resumido

Em relação ao firmware completo do módulo de transporte do Doctor (`Transporte_firmware.ino`), esta montagem usa uma **versão resumida**:

- **Mantido:** controle dos 4 servos do braço/pinça, motor de passo da esteira com leitura dos fins de curso (`FIMA1` / `FIMA2`), calibração de curso (`CALIBRACAO`), retorno à origem (`RETORNO_CARRO` / `INICIO`), relatório de posição (`POSSERVA`, `POSFIMSERVA`, `flgFIMA1`, `flgFIMA2`) e protocolo serial a `9600 bps` (linhas terminadas em `LF`).
- **Removido / não utilizado na bancada:** tela Nextion (`Serial1`), impressora térmica (`Serial2`/`Serial3`), leitor de cartão SD, sensor de temperatura/umidade (`DHT11`), relés e módulos externos de pH/pipeta/misturador/centrífuga.

### Pinagem herdada do Doctor (`Transporte_firmware.ino`)

- **Servos:** Base = `6`, Ombro = `5`, Cotovelo = `7`, Garra = `4`
- **Motor de passo (esteira):** `IN1 = 27`, `IN2 = 26`, `IN3 = 29`, `IN4 = 28`
- **Fins de curso da esteira:** `FIMA1 = 22`, `FIMA2 = 23`

### Comandos principais do protocolo (`9600 bps`, `LF`)

- **Consulta e calibração:** `MAN`, `CALIBRACAO`, `POSFIMSERVA`, `RETORNO_CARRO`
- **Braço e garra:** `ATIVABRACO`, `BRACOOFF`, `MOVESERVO=<eixo>,<angulo>`
- **Esteira:** `MOVEPASSO=<posicao>`, `MOVEDIR=<passos>`, `MOVEESQ=<passos>`
- **Respostas observadas:** `POSFIMSERVA=<passos>`, `POSSERVA=<passos>`, `flgFIMA1=ON|OFF`, `flgFIMA2=ON|OFF`, `flgComando=false`

> **Atenção:** ao abrir a porta serial pela primeira vez, o Arduino reinicia pelo sinal DTR e o `setup()` recolhe o carro até a origem (`POSSERVA=0`, `POSFIMSERVA=0`), exigindo `CALIBRACAO` antes de mover a esteira por posição absoluta.

---

## 3. Uso no MultiArm

1. **Etapa `1 Robo`:** selecione **Doctor - braco de 3 servos com pinca** (`doctor.robo01`, com esteira de `450 mm` ativada). Use **Ler curso** ou **Calibrar e ler** informando a porta serial da placa.
2. **Etapa `2 Conexao`:** escolha o driver **Doctor - firmware de transporte (porta serial)** e a porta COM da placa.
3. **Etapa `3 Manual`:** clique em **Habilitar** no rodapé e use **Mover para o alvo** (ou **Mover ao soltar (jog)**) para acionar esteira, juntas e garra.
4. **Etapa `6 Visao` (ou menu `Dispositivo -> Kinect`):** selecione o Kinect Xbox 360, calibre a mesa e capture a imagem da bancada.

---

## 4. Registro fotográfico (`imgs/`)

| Arquivo | Conteúdo |
| --- | --- |
| [01_bancada_eletronica.jpg](imgs/01_bancada_eletronica.jpg) | Vista geral da eletrônica na bancada (Arduino Mega + Sensor Shield V2.0, alimentação e cabeamento). |
| [02_arduino_mega_sensor_shield.jpg](imgs/02_arduino_mega_sensor_shield.jpg) | Detalhe do Arduino Mega 2560 com Sensor Shield V2.0 e conexões dos servos e driver de passo. |
| [03_driver_motor_passo.jpg](imgs/03_driver_motor_passo.jpg) | Placa driver do motor de passo da esteira com LEDs indicadores. |
| [04_motor_passo_fim_de_curso.jpg](imgs/04_motor_passo_fim_de_curso.jpg) | Motor de passo na extremidade do trilho V-slot e chave fim de curso com LED aceso. |
| [05_braco_sg90_sobre_carro.jpg](imgs/05_braco_sg90_sobre_carro.jpg) | Braço robótico impresso em 3D (servos SG90 9g) montado sobre o carro móvel da esteira. |
| [06_kinect_e_fim_de_curso.jpg](imgs/06_kinect_e_fim_de_curso.jpg) | Sensor Xbox 360 Kinect posicionado junto ao trilho e à chave fim de curso oposta. |
| [07_tensor_correia_trilho.jpg](imgs/07_tensor_correia_trilho.jpg) | Extremidade do trilho de alumínio com tensor de correia dentada impresso em 3D e fim de curso. |
| [08_kinect_frontal.jpg](imgs/08_kinect_frontal.jpg) | Vista frontal do sensor Xbox 360 Kinect sobre a bancada da esteira. |
