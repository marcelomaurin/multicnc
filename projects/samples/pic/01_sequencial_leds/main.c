/* Sequencial de 4 LEDs com troca de efeito - PIC16F628A
   Compilador: MPLAB XC8 (xc8-cc -mcpu=16F628A main.c). Oscilador interno, 4 MHz.
   RB1 a RB4 (pinos 7 a 10): LEDs. RB0 (pino 6): botao para o GND. */
#include <xc.h>
#include <stdint.h>

#pragma config FOSC = INTOSCIO   /* oscilador interno; RA6 e RA7 livres */
#pragma config WDTE = OFF, PWRTE = ON, MCLRE = ON, BOREN = ON
#pragma config LVP = OFF, CPD = OFF, CP = OFF

#define _XTAL_FREQ 4000000UL
#define BOTAO PORTBbits.RB0

static const uint8_t efeitos[3][6] = {
    {0x1, 0x2, 0x4, 0x8, 0x4, 0x2},   /* vai e volta */
    {0x1, 0x3, 0x7, 0xF, 0x0, 0x0},   /* enche */
    {0x5, 0xA, 0x5, 0xA, 0x5, 0xA}    /* alternado */
};

void main(void) {
    uint8_t efeito = 0, passo = 0, antes = 1, i;

    CMCON = 0x07;                 /* comparadores desligados */
    TRISA = 0xFF;
    PORTB = 0x00;
    TRISB = 0x01;                 /* RB0 entrada, o resto saida */
    OPTION_REGbits.nRBPU = 0;     /* pull-up interno no RB0 */

    while (1) {
        PORTB = (uint8_t)(efeitos[efeito][passo] << 1);
        for (i = 0; i < 15; i++) {          /* 150 ms, lendo o botao a cada 10 ms */
            __delay_ms(10);
            if (antes && !BOTAO) {
                if (++efeito > 2) efeito = 0;
                passo = 5;                  /* recomeca o efeito novo do zero */
            }
            antes = BOTAO;
        }
        if (++passo > 5) passo = 0;
    }
}
