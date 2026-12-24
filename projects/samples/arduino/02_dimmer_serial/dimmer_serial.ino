// Dimmer com medidor pela serial - Arduino Uno / ATmega328P a 16 MHz
// A0: potenciometro. D9: LED em PWM. D2: botao liga/desliga (pull-up interno).
// Serial 9600: mostra tensao e brilho. Comandos: L liga, D desliga,
// 0 a 9 fixa o brilho (0 a 100%), P volta ao potenciometro.

const byte POT = A0, LED = 9, BOTAO = 2;
const unsigned long DEBOUNCE = 30;

bool ligado = true;
int fixo = -1;                 // -1 = brilho pelo potenciometro
bool ultimaLeitura = HIGH, botao = HIGH;
unsigned long mudou = 0, relatorio = 0;

int mediaPot() {               // 8 leituras: reduz o ruido do A/D
  long soma = 0;
  for (byte i = 0; i < 8; i++) soma += analogRead(POT);
  return soma / 8;
}

void leBotao() {
  bool r = digitalRead(BOTAO);
  if (r != ultimaLeitura) { ultimaLeitura = r; mudou = millis(); }
  if (millis() - mudou >= DEBOUNCE && r != botao) {
    botao = r;
    if (botao == LOW) ligado = !ligado;
  }
}

void leSerial() {
  while (Serial.available()) {
    char c = Serial.read();
    if (c == 'L') ligado = true;
    else if (c == 'D') ligado = false;
    else if (c == 'P') fixo = -1;
    else if (c >= '0' && c <= '9') fixo = map(c - '0', 0, 9, 0, 255);
  }
}

void setup() {
  pinMode(LED, OUTPUT);
  pinMode(BOTAO, INPUT_PULLUP);
  Serial.begin(9600);
  Serial.println(F("dimmer pronto"));
}

void loop() {
  leBotao();
  leSerial();
  int a = mediaPot();
  int alvo = fixo >= 0 ? fixo : a / 4;
  // curva quadratica: o olho percebe o brilho de forma nao linear
  int pwm = ligado ? (int)((long)alvo * alvo / 255) : 0;
  analogWrite(LED, pwm);
  if (millis() - relatorio >= 500) {
    relatorio = millis();
    Serial.print(F("V="));
    Serial.print(a * 5.0 / 1023.0, 2);
    Serial.print(F(" pwm="));
    Serial.println(pwm);
  }
}
