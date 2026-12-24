// Luz automatica com ajuste e aviso sonoro - Arduino Uno / ATmega328P a 16 MHz
// A0: LDR (mais luz = tensao maior). A1: trimpot do ponto de disparo.
// D9: LED da lampada. D8: buzzer ativo. Serial 9600.

const byte LUZ = A0, AJUSTE = A1, LAMPADA = 9, BUZZER = 8;
const int HISTERESE = 40;                   // evita piscar perto do ponto
const unsigned long CONFIRMA = 500;         // precisa ficar assim por 0,5 s
const unsigned long BIP = 100;

bool acesa = false;
unsigned long desde = 0, bipAte = 0, relatorio = 0;

void setup() {
  pinMode(LAMPADA, OUTPUT);
  pinMode(BUZZER, OUTPUT);
  Serial.begin(9600);
  Serial.println(F("luz automatica pronta"));
}

void loop() {
  int luz = analogRead(LUZ);
  int ponto = analogRead(AJUSTE);
  bool quer = acesa ? (luz < ponto + HISTERESE) : (luz < ponto - HISTERESE);
  if (quer == acesa) desde = millis();      // nada a mudar: zera a confirmacao
  if (millis() - desde >= CONFIRMA) {
    acesa = quer;
    desde = millis();
    digitalWrite(LAMPADA, acesa);
    digitalWrite(BUZZER, HIGH);
    bipAte = millis() + BIP;
    Serial.println(acesa ? F("escureceu: lampada ligada") : F("clareou: lampada desligada"));
  }
  if (bipAte && millis() >= bipAte) { digitalWrite(BUZZER, LOW); bipAte = 0; }
  if (millis() - relatorio >= 1000) {
    relatorio = millis();
    Serial.print(F("luz=")); Serial.print(luz);
    Serial.print(F(" ponto=")); Serial.println(ponto);
  }
}
