// Programa de teste do simulador: entradas e saidas de uma placa com ATmega328P.
const int BOTAO = 2;   // para GND, com pull-up interno
const int LED = 13;    // acende com o botao apertado
const int PWM = 9;     // brilho proporcional a A0
const int PISCA = 12;  // troca a cada 100 ms

unsigned long ultimo = 0;
bool estado = false;

void setup() {
  pinMode(BOTAO, INPUT_PULLUP);
  pinMode(LED, OUTPUT);
  pinMode(PISCA, OUTPUT);
  Serial.begin(9600);
  Serial.println("inicio");
}

void loop() {
  digitalWrite(LED, digitalRead(BOTAO) == LOW ? HIGH : LOW);
  int v = analogRead(A0);
  analogWrite(PWM, v / 4);
  if (millis() - ultimo >= 100) {
    ultimo += 100;
    estado = !estado;
    digitalWrite(PISCA, estado);
    if (Serial.available()) { Serial.print("eco "); Serial.println((char)Serial.read()); }
    Serial.print("A0="); Serial.print(v);
    Serial.print(" raiz="); Serial.println(sqrt((float)v), 3);
  }
}
