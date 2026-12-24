{ Placas de projects/samples }

procedure AllBoards;
begin
  { ---- Arduino (ATmega328P) ---- }
  MakeBoard('arduino/01_semaforo', 'semaforo', 'SEMAFORO', 100, 72, 0.6, [
    'U1|ATmega328P (DIP-28)|ATmega328P|50|36|0', 'X1|Cristal HC-49|16MHz|56|23|0',
    'C1|Ceramico 0.1 pol|22pF|49|18|0', 'C2|Ceramico 0.1 pol|22pF|63|18|0', 'C3|Ceramico 0.1 pol|100nF|44|26|0',
    'C4|Ceramico 0.1 pol|100nF|51|47|0', 'C5|Eletrolitico 6.3 mm|100uF|24|12|0', 'R1|Resistor 0.4 pol|10K|27|26|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'SW1|Botao 6x6|PEDESTRE|10|30|0', 'J1|Barra 1x4|SERIAL|84|10|0',
    'R2|Resistor 0.4 pol|330R|12|50|90', 'D1|LED 5 mm|Verde|12|63|0', 'R3|Resistor 0.4 pol|330R|26|50|90', 'D2|LED 5 mm|Amarelo|26|63|0',
    'R4|Resistor 0.4 pol|330R|40|53|90', 'D3|LED 5 mm|Vermelho|40|63|0', 'R5|Resistor 0.4 pol|330R|72|50|90', 'D4|LED 5 mm|Vermelho|72|63|0',
    'R6|Resistor 0.4 pol|330R|86|50|90', 'D5|LED 5 mm|Verde|86|63|0'], [
    'VCC (+5 V): TB1.1 C5.1 U1.7 C3.1 U1.20 C4.1 R1.1 J1.2', 'GND: TB1.2 C5.2 U1.8 C3.2 C1.2 C2.2 U1.22 C4.2 SW1.3 J1.1 D1.1 D2.1 D3.1 D4.1 D5.1',
    'RESET: U1.1 R1.2', 'XTAL1: U1.9 X1.1 C1.1', 'XTAL2: U1.10 X1.2 C2.1', 'RX (D0): U1.2 J1.3', 'TX (D1): U1.3 J1.4', 'D2 botao: U1.4 SW1.1',
    'D8 carro verde: U1.14 R2.1', 'LED D1: R2.2 D1.2', 'D9 carro amarelo: U1.15 R3.1', 'LED D2: R3.2 D2.2', 'D10 carro vermelho: U1.16 R4.1', 'LED D3: R4.2 D3.2',
    'D11 pedestre vermelho: U1.17 R5.1', 'LED D4: R5.2 D4.2', 'D12 pedestre verde: U1.18 R6.1', 'LED D5: R6.2 D5.2']);
  MakeBoard('arduino/02_dimmer_serial', 'dimmer_serial', 'DIMMER', 90, 65, 0.6, [
    'U1|ATmega328P (DIP-28)|ATmega328P|45|36|0', 'X1|Cristal HC-49|16MHz|51|23|0',
    'C1|Ceramico 0.1 pol|22pF|44|18|0', 'C2|Ceramico 0.1 pol|22pF|58|18|0', 'C3|Ceramico 0.1 pol|100nF|39|26|0',
    'C4|Ceramico 0.1 pol|100nF|46|47|0', 'C5|Eletrolitico 6.3 mm|100uF|24|12|0', 'C6|Ceramico 0.1 pol|100nF|34|50|0', 'R1|Resistor 0.4 pol|10K|24|26|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'SW1|Botao 6x6|LIGA|10|32|0', 'J1|Barra 1x4|SERIAL|74|10|0',
    'VR1|Potenciometro|10K|18|53|0', 'R2|Resistor 0.4 pol|330R|72|40|90', 'D1|LED 5 mm|Branco|72|54|0'], [
    'VCC (+5 V): TB1.1 C5.1 U1.7 C3.1 U1.20 C4.1 R1.1 J1.2 VR1.3', 'GND: TB1.2 C5.2 U1.8 C3.2 C1.2 C2.2 U1.22 C4.2 SW1.3 J1.1 VR1.1 C6.2 D1.1',
    'RESET: U1.1 R1.2', 'XTAL1: U1.9 X1.1 C1.1', 'XTAL2: U1.10 X1.2 C2.1', 'RX (D0): U1.2 J1.3', 'TX (D1): U1.3 J1.4', 'D2 botao: U1.4 SW1.1',
    'A0 potenciometro: U1.23 VR1.2 C6.1', 'D9 PWM: U1.15 R2.1', 'LED: R2.2 D1.2']);
  MakeBoard('arduino/03_luz_automatica', 'luz_automatica', 'LUZ AUTOMATICA', 95, 65, 0.6, [
    'U1|ATmega328P (DIP-28)|ATmega328P|47|36|0', 'X1|Cristal HC-49|16MHz|53|23|0',
    'C1|Ceramico 0.1 pol|22pF|46|18|0', 'C2|Ceramico 0.1 pol|22pF|60|18|0', 'C3|Ceramico 0.1 pol|100nF|41|26|0',
    'C4|Ceramico 0.1 pol|100nF|48|47|0', 'C5|Eletrolitico 6.3 mm|100uF|24|12|0', 'R1|Resistor 0.4 pol|10K|25|26|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'J1|Barra 1x4|SERIAL|78|10|0', 'LDR1|LDR|GL5528|11|50|0', 'R3|Resistor 0.4 pol|10K|11|38|90',
    'VR1|Trimpot|10K|30|53|0', 'R2|Resistor 0.4 pol|330R|80|44|90', 'D1|LED 5 mm|Branco|80|56|0', 'LS1|Buzzer 12 mm|5V ativo|78|28|0'], [
    'VCC (+5 V): TB1.1 C5.1 U1.7 C3.1 U1.20 C4.1 R1.1 J1.2 LDR1.1 VR1.3', 'GND: TB1.2 C5.2 U1.8 C3.2 C1.2 C2.2 U1.22 C4.2 J1.1 R3.1 VR1.1 D1.1 LS1.2',
    'RESET: U1.1 R1.2', 'XTAL1: U1.9 X1.1 C1.1', 'XTAL2: U1.10 X1.2 C2.1', 'RX (D0): U1.2 J1.3', 'TX (D1): U1.3 J1.4',
    'A0 luz: U1.23 LDR1.2 R3.2', 'A1 ajuste: U1.24 VR1.2', 'D8 buzzer: U1.14 LS1.1', 'D9 lampada: U1.15 R2.1', 'LED: R2.2 D1.2']);
  { ---- PIC ---- }
  MakeBoard('pic/01_sequencial_leds', 'sequencial_leds', 'SEQUENCIAL', 75, 60, 0.7, [
    'U1|PIC16F628A (DIP-18)|PIC16F628A|38|27|0', 'C1|Ceramico 0.1 pol|100nF|55|20|90', 'C2|Eletrolitico 6.3 mm|100uF|24|12|0', 'R1|Resistor 0.4 pol|10K|14|23|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'SW1|Botao 6x6|EFEITO|44|10|0',
    'R2|Resistor 0.4 pol|330R|15|40|90', 'D1|LED 5 mm|Vermelho|15|51|0', 'R3|Resistor 0.4 pol|330R|30|41|90', 'D2|LED 5 mm|Vermelho|30|51|0',
    'R4|Resistor 0.4 pol|330R|45|41|90', 'D3|LED 5 mm|Vermelho|45|51|0', 'R5|Resistor 0.4 pol|330R|60|40|90', 'D4|LED 5 mm|Vermelho|60|51|0'], [
    'VCC (+5 V): TB1.1 C2.1 R1.1 U1.14 C1.1', 'GND: TB1.2 C2.2 U1.5 C1.2 SW1.3 D1.1 D2.1 D3.1 D4.1', 'MCLR: U1.4 R1.2', 'RB0 botao: U1.6 SW1.1',
    'RB1: U1.7 R2.1', 'LED D1: R2.2 D1.2', 'RB2: U1.8 R3.1', 'LED D2: R3.2 D2.2', 'RB3: U1.9 R4.1', 'LED D3: R4.2 D3.2', 'RB4: U1.10 R5.1', 'LED D4: R5.2 D4.2']);
  MakeBoard('pic/02_dado_eletronico', 'dado_eletronico', 'DADO', 100, 60, 0.7, [
    'U1|PIC16F628A (DIP-18)|PIC16F628A|28|36|0', 'C1|Ceramico 0.1 pol|100nF|28|47|0', 'C2|Eletrolitico 6.3 mm|100uF|24|12|0', 'R1|Resistor 0.4 pol|10K|14|23|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'SW1|Botao 6x6|JOGAR|38|12|0',
    'R2|Resistor 0.4 pol|470R|54|50|0', 'R3|Resistor 0.4 pol|470R|54|44|0', 'R4|Resistor 0.4 pol|470R|54|38|0', 'R5|Resistor 0.4 pol|470R|54|32|0',
    'R6|Resistor 0.4 pol|470R|54|26|0', 'R7|Resistor 0.4 pol|470R|54|20|0', 'R8|Resistor 0.4 pol|470R|54|14|0',
    'D1|LED 5 mm|Vermelho|70|45|0', 'D2|LED 5 mm|Vermelho|90|45|0', 'D3|LED 5 mm|Vermelho|70|31|0', 'D4|LED 5 mm|Vermelho|80|31|0',
    'D5|LED 5 mm|Vermelho|90|31|0', 'D6|LED 5 mm|Vermelho|70|17|0', 'D7|LED 5 mm|Vermelho|90|17|0'], [
    'VCC (+5 V): TB1.1 C2.1 R1.1 U1.14 C1.1', 'GND: TB1.2 C2.2 U1.5 C1.2 SW1.3 D1.1 D2.1 D3.1 D4.1 D5.1 D6.1 D7.1', 'MCLR: U1.4 R1.2', 'RB0 botao: U1.6 SW1.1',
    'RB1 centro: U1.7 R5.1', 'RB2 diagonal 1: U1.8 R2.1 R8.1', 'RB3 diagonal 2: U1.9 R3.1 R7.1', 'RB4 lados: U1.10 R4.1 R6.1',
    'LED D1: R2.2 D1.2', 'LED D2: R3.2 D2.2', 'LED D3: R4.2 D3.2', 'LED D4: R5.2 D4.2', 'LED D5: R6.2 D5.2', 'LED D6: R7.2 D6.2', 'LED D7: R8.2 D7.2']);
  MakeBoard('pic/03_luz_noturna', 'luz_noturna', 'LUZ NOTURNA', 75, 50, 0.7, [
    'U1|PIC12F675 (DIP-8)|PIC12F675|36|26|0', 'C1|Ceramico 0.1 pol|100nF|24|24|90', 'C2|Eletrolitico 6.3 mm|100uF|24|12|0', 'R1|Resistor 0.4 pol|10K|38|12|0',
    'TB1|Borne 2 vias|5V|12|12|0', 'LDR1|LDR|GL5528|11|40|0', 'R2|Resistor 0.4 pol|10K|11|27|90', 'VR1|Trimpot|10K|28|40|0',
    'R3|Resistor 0.4 pol|2K2|46|38|0', 'Q1|TO-92|BC548|56|28|0', 'R4|Resistor 0.4 pol|100R|54|12|90', 'D1|LED 5 mm|Branco|68|22|90',
    'R5|Resistor 0.4 pol|100R|61|12|90', 'D2|LED 5 mm|Branco|68|36|90'], [
    'VCC (+5 V): TB1.1 C2.1 R1.1 U1.1 C1.1 LDR1.1 VR1.3 R4.1 R5.1', 'GND: TB1.2 C2.2 U1.8 C1.2 R2.1 VR1.1 Q1.1', 'GP3: U1.4 R1.2',
    'AN0 luz: U1.7 LDR1.2 R2.2', 'AN1 ajuste: U1.6 VR1.2', 'GP2: U1.5 R3.1', 'Base: R3.2 Q1.2', 'Coletor: Q1.3 D1.1 D2.1', 'LED D1: R4.2 D1.2', 'LED D2: R5.2 D2.2']);
  { ---- placas sem microcontrolador ---- }
  MakeBoard('pcb/01_pisca_transistores', 'pisca_transistores', 'PISCA-PISCA', 60, 48, 0.8, [
    'TB1|Borne 2 vias|5V|30|8|0', 'R1|Resistor 0.4 pol|330R|10|36|90', 'R2|Resistor 0.4 pol|47K|23|36|90', 'R3|Resistor 0.4 pol|47K|37|36|90', 'R4|Resistor 0.4 pol|330R|50|36|90',
    'D1|LED 5 mm|Vermelho|10|23|90', 'D2|LED 5 mm|Verde|50|23|90', 'C1|Eletrolitico 5 mm|10uF|23|25|0', 'C2|Eletrolitico 5 mm|10uF|37|25|180',
    'Q1|TO-92|BC548|18|15|180', 'Q2|TO-92|BC548|42|15|0'], [
    'VCC (+5 V): TB1.1 R1.2 R2.2 R3.2 R4.2', 'GND: TB1.2 Q1.1 Q2.1', 'LED D1: R1.1 D1.2', 'LED D2: R4.1 D2.2',
    'Coletor Q1: Q1.3 D1.1 C1.1', 'Coletor Q2: Q2.3 D2.1 C2.1', 'Base Q2: Q2.2 R3.1 C1.2', 'Base Q1: Q1.2 R2.1 C2.2']);
  MakeBoard('pcb/02_fonte_5v', 'fonte_5v', 'FONTE 5V', 80, 50, 1.4, [
    'TB1|Borne 2 vias|ENTRADA|11|20|90', 'F1|Fusivel PTC|500mA|23|13|0', 'BR1|Ponte retificadora|W04|27|28|0', 'C1|Eletrolitico 12.5 mm|1000uF 25V|42|17|0',
    'U1|TO-220|7805|52|38|0', 'C2|Ceramico 0.1 pol|100nF|41|34|0', 'C3|Ceramico 0.1 pol|100nF|62|32|0', 'C4|Eletrolitico 5 mm|10uF 16V|58|20|0',
    'R1|Resistor 0.4 pol|1K|66|12|0', 'D1|LED 3 mm|Verde|72|40|0', 'TB2|Borne 2 vias|SAIDA 5V|73|26|90'], [
    'Entrada A: TB1.1 F1.1', 'Apos o fusivel: F1.2 BR1.2', 'Entrada B: TB1.2 BR1.4', 'V+: BR1.1 C1.1 C2.1 U1.1',
    'GND: BR1.3 C1.2 C2.2 U1.2 C3.2 C4.2 D1.1 TB2.1', '+5 V: U1.3 C3.1 C4.1 R1.1 TB2.2', 'LED: R1.2 D1.2']);
  MakeBoard('pcb/03_sensor_de_luz', 'sensor_de_luz', 'SENSOR DE LUZ', 70, 50, 0.8, [
    'TB1|Borne 2 vias|5V|12|10|0', 'C1|Ceramico 0.1 pol|100nF|34|37|0', 'U1|LM358 (DIP-8)|LM358|36|26|0', 'LDR1|LDR|GL5528|11|38|0', 'R1|Resistor 0.4 pol|10K|11|25|90',
    'VR1|Trimpot|10K|23|37|0', 'R2|Resistor 0.4 pol|10K|25|13|0', 'R3|Resistor 0.4 pol|470K|42|13|0', 'R4|Resistor 0.4 pol|330R|56|13|0', 'D1|LED 5 mm|Branco|60|28|0'], [
    'VCC (+5 V): TB1.1 U1.8 C1.1 LDR1.1 VR1.3', 'GND: TB1.2 U1.4 C1.2 R1.1 VR1.1 D1.1 U1.5', 'Luz: LDR1.2 R1.2 U1.2', 'Ajuste: VR1.2 R2.1', 'Entrada +: R2.2 U1.3 R3.1',
    'Saida: U1.1 R3.2 R4.1', 'LED: R4.2 D1.2', 'Seguidor livre: U1.6 U1.7']);
  MakeBoard('pcb/04_amplificador_lm386', 'amplificador_lm386', 'AMPLIFICADOR', 80, 50, 0.9, [
    'J1|Barra 1x2|ENTRADA|10|38|90', 'VR1|Potenciometro|10K|22|35|0', 'U1|LM386 (DIP-8)|LM386|40|26|0', 'C1|Poliester 0.2 pol|100nF|24|22|0', 'C2|Eletrolitico 5 mm|10uF|50|40|0',
    'C3|Eletrolitico 8 mm|100uF|28|11|0', 'C4|Ceramico 0.1 pol|100nF|40|13|0', 'C5|Eletrolitico 8 mm|220uF|60|24|0', 'C6|Ceramico 0.1 pol|47nF|54|13|0', 'R1|Resistor 0.4 pol|10R|64|12|0',
    'TB1|Borne 2 vias|9V|12|11|0', 'TB2|Borne 2 vias|FALANTE|72|32|90'], [
    'VCC (+9 V): TB1.1 C3.1 C4.1 U1.6', 'GND: TB1.2 C3.2 C4.2 U1.4 U1.2 J1.2 VR1.1 C2.2 R1.2 TB2.1', 'Entrada: J1.1 VR1.3', 'Volume: VR1.2 C1.1', 'Entrada +: C1.2 U1.3',
    'Bypass: U1.7 C2.1', 'Saida: U1.5 C5.1 C6.1', 'Zobel: C6.2 R1.1', 'Falante: C5.2 TB2.2']);
end;
