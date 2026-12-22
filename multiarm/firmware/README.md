# Firmware Doctor

Cópia de referência do firmware do módulo de transporte/braço do repositório **Doctor** (`marcelomaurin/doctor`), conforme tarefa `D04` em [docs/tasks.md](../docs/tasks.md).

- **Origem:** `https://github.com/marcelomaurin/doctor`
- **Commit:** `c740f9cd75e84dc91e8007b861466e283d7b6358` (`main`)
- **Licença do repositório de origem:** não informada (não há arquivo `LICENSE` ou `COPYING` na raiz; o `README.md` apenas descreve o projeto como *open source / open hardware* sem especificar licença).
- **Caminho original:** `eletronica/firmware/modulo transporte/Transporte_firmware/Transporte_firmware.ino`
- **SHA-256:** `f99f615c684a68c50bdf3f7ff9f9e6c22c5801ead583fcf5f044db12b8d4aa1c`
- **Verificação:** arquivo idêntico byte a byte (`85.198` bytes, mesmo SHA-256) ao do commit `c740f9cd75e84dc91e8007b861466e283d7b6358` em `C:\projetos\maurinsoft\doctor`.

## Placa e pinagem

- **Placa alvo:** Arduino Mega 2560 com Sensor Shield V2.0 (evidenciada por `docs/MEGA-SensorShieldV20-1024.jpg` no repositório de origem e pelo uso de pinos `20..33`, `53`, `A9` e `Serial2`).
- **Pinos definidos em `Transporte_firmware.ino`:**
  - **Servos do braço:** `Br01_PIN = 6`, `Br02_PIN = 5`, `Br03_PIN = 7`, `Br04_PIN = 4` (garra)
  - **Motor de passo 01 (transporte/esteira):** `IN1_01 = 27`, `IN2_01 = 26`, `IN3_01 = 29`, `IN4_01 = 28`
  - **Fins de curso:** `pinFIMA1 = 22`, `pinFIMA2 = 23`, `pinFIMB1 = 24`, `pinFIMB2 = 25`, `pinFIMC1 = 30`, `pinFIMC2 = 31`
  - **Pinos de localização (`pinLoc01..08`):** `22..29` (definidos sobre os mesmos pinos acima no código de origem)
  - **Relés:** `pinRELE01 = 32`, `pinRELE02 = 33`
  - **I2C:** `pinSDA = 20`, `pinSCL = 21`
  - **SoftwareSerial (`SerialMod2`):** `pinSerialRXMod2 = 11`, `pinSerialTXMod2 = 10`
  - **Cartão SD (SPI CS):** `pinSD = 53`
  - **Sensor de temperatura e umidade:** `DHT22Pin = A9`. Apesar do nome do pino, o código está configurado para **DHT11** (`DHTTYPE DHT11`; a linha do DHT22 está comentada)
  - **Speaker / Buzzer:** `speakerPin = 13`
  - **Portas seriais hardware:** todas a `9600 bps`: `Serial` (host/PC), `Serial1` (tela Nextion), `Serial2` e `Serial3` (impressora térmica)

## Bibliotecas usadas pelo firmware

- **Incluídas diretamente por `Transporte_firmware.ino`:**
  - `DHT.h` → `DHT_sensor_library` **1.4.6** (dependência: `Adafruit_Unified_Sensor` **1.1.14**)
  - `Adafruit_Thermal.h` → `Adafruit_Thermal_Printer_Library` **1.4.1**
  - Bibliotecas padrão do núcleo Arduino/AVR (versão dependente da IDE/core instalado): `Stepper.h`, `Wire.h`, `SPI.h`, `SD.h`, `SoftwareSerial.h`, `Servo.h`, `stdio.h`, `string.h`
- **Presentes em `libraries/` no repositório de origem, sem `#include` direto em `Transporte_firmware.ino`:**
  - `Adafruit_BusIO` **1.16.2**, `Adafruit_Fingerprint_Sensor_Library` **2.1.3**, `Adafruit_GFX_Library` **1.11.11**, `Adafruit_GPS_Library` **1.7.5**, `Cat_GFX_Thermal_Printer_Library` **0.0.1**, `DallasTemperature` **3.9.0**, `OneWire` **2.3.8**
- As bibliotecas de terceiros de `libraries/` não foram copiadas para `multiarm/firmware/` para evitar caminhos longos no Windows.

## Protocolo serial observado no firmware
- **Velocidade:** `9600 bps`, linhas terminadas em `LF` (`\n`).
- **Inicialização (`setup()` / `WellComeConsole()`):** ao abrir a porta serial (reset por DTR), a placa imprime `flgComando=false`, `Starting modules...`, `Bem vindo`, `DOCTOR - Automacao Laboratorial`, `Projeto Doctor`, `Versao:...` e `MAN para ajuda`.
- **Sondagem passiva / leitura:** `POSFIMSERVA\n` responde `POSFIMSERVA=<passos>` seguido de `flgComando=false`, sem acionar motores.
