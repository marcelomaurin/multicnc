// Semaforo com botao de pedestre - Arduino Uno / ATmega328P a 16 MHz
// Saidas: D8 verde, D9 amarelo e D10 vermelho (carros); D11 vermelho e
// D12 verde (pedestre). Entrada: D2, botao para o GND (pull-up interno).

const byte CARRO_VERDE = 8, CARRO_AMARELO = 9, CARRO_VERMELHO = 10;
const byte PED_VERMELHO = 11, PED_VERDE = 12;
const byte BOTAO = 2;

const unsigned long T_VERDE_MIN = 4000;   // verde minimo dos carros
const unsigned long T_AMARELO = 2000;
const unsigned long T_SEGURANCA = 1000;   // tudo vermelho
const unsigned long T_PEDESTRE = 5000;
const unsigned long T_PISCA = 2000;       // verde do pedestre piscando

enum Estado { VERDE, AMARELO, SEGURANCA, PEDESTRE, PISCANDO };
Estado estado = VERDE;
unsigned long inicio = 0;
bool pedido = false;

void luzes(bool cVd, bool cAm, bool cVm, bool pVd) {
  digitalWrite(CARRO_VERDE, cVd);
  digitalWrite(CARRO_AMARELO, cAm);
  digitalWrite(CARRO_VERMELHO, cVm);
  digitalWrite(PED_VERDE, pVd);
  digitalWrite(PED_VERMELHO, !pVd);
}

void muda(Estado novo) {
  estado = novo;
  inicio = millis();
  switch (novo) {
    case VERDE:     luzes(HIGH, LOW, LOW, LOW);  Serial.println(F("carros: verde")); break;
    case AMARELO:   luzes(LOW, HIGH, LOW, LOW);  Serial.println(F("carros: amarelo")); break;
    case SEGURANCA: luzes(LOW, LOW, HIGH, LOW);  Serial.println(F("carros: vermelho")); break;
    case PEDESTRE:  luzes(LOW, LOW, HIGH, HIGH); Serial.println(F("pedestre: atravesse")); break;
    case PISCANDO:  Serial.println(F("pedestre: termine a travessia")); break;
  }
}

void setup() {
  for (byte p = CARRO_VERDE; p <= PED_VERDE; p++) pinMode(p, OUTPUT);
  pinMode(BOTAO, INPUT_PULLUP);
  Serial.begin(9600);
  muda(VERDE);
}

void loop() {
  unsigned long t = millis() - inicio;
  // o pedido fica guardado ate a travessia; nao precisa segurar o botao
  if (digitalRead(BOTAO) == LOW && estado == VERDE && !pedido) {
    pedido = true;
    Serial.println(F("pedido registrado"));
  }
  switch (estado) {
    case VERDE:     if (pedido && t >= T_VERDE_MIN) muda(AMARELO); break;
    case AMARELO:   if (t >= T_AMARELO) muda(SEGURANCA); break;
    case SEGURANCA: if (t >= T_SEGURANCA) { pedido = false; muda(PEDESTRE); } break;
    case PEDESTRE:  if (t >= T_PEDESTRE) muda(PISCANDO); break;
    case PISCANDO:
      digitalWrite(PED_VERDE, (t / 250) % 2);
      if (t >= T_PISCA) muda(VERDE);
      break;
  }
}
