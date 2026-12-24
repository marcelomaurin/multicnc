/* Dado eletronico de 7 LEDs - PIC16F628A
   Compilador: MPLAB XC8 (xc8-cc -mcpu=16F628A main.c). Oscilador interno, 4 MHz.
   RB1 (pino 7): LED do centro.  RB2 (pino 8): diagonal D1 e D7.
   RB3 (pino 9): diagonal D2 e D6.  RB4 (pino 10): lados D3 e D5.
   RB0 (pino 6): botao para o GND. */
#include <xc.h>
#include <stdint.h>

#pragma config FOSC = INTOSCIO
#pragma config WDTE = OFF, PWRTE = ON, MCLRE = ON, BOREN = ON
#pragma config LVP = OFF, CPD = OFF, CP = OFF

#define _XTAL_FREQ 4000000UL
#define BOTAO PORTBbits.RB0

/* bit 0 centro, bit 1 diagonal, bit 2 outra diagonal, bit 3 lados */
static const uint8_t faces[6] = {0x1, 0x2, 0x3, 0x6, 0x7, 0xE};

static void mostra(uint8_t face) { PORTB = (uint8_t)(faces[face] << 1); }

void main(void) {
    uint8_t face = 0, i;
    uint16_t espera;

    CMCON = 0x07;
    TRISA = 0xFF;
    PORTB = 0x00;
    TRISB = 0x01;
    OPTION_REGbits.nRBPU = 0;
    mostra(face);

    while (1) {
        if (!BOTAO) {
            /* enquanto o botao esta apertado o contador gira rapido demais para
               o olho: quem decide o numero e o instante em que se solta */
            while (!BOTAO) {
                if (++face > 5) face = 0;
                mostra(face);
            }
            /* desacelera por mais algumas faces, como um dado rolando */
            for (i = 0; i < 8; i++) {
                if (++face > 5) face = 0;
                mostra(face);
                for (espera = 0; espera < 20u + 15u * i; espera++) __delay_ms(1);
            }
            __delay_ms(30);
        }
    }
}
