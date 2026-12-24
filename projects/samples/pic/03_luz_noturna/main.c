/* Luz noturna com LDR e ajuste - PIC12F675
   Compilador: MPLAB XC8 (xc8-cc -mcpu=12F675 main.c). Oscilador interno, 4 MHz.
   GP0/AN0 (pino 7): LDR (mais luz = tensao maior). GP1/AN1 (pino 6): trimpot.
   GP2 (pino 5): transistor dos LEDs. */
#include <xc.h>
#include <stdint.h>

#pragma config FOSC = INTRCIO    /* oscilador interno; GP4 e GP5 livres */
#pragma config WDTE = OFF, PWRTE = ON, MCLRE = OFF, BOREN = ON
#pragma config CP = OFF, CPD = OFF

#define _XTAL_FREQ 4000000UL
#define HISTERESE 40u

static uint16_t le(uint8_t canal) {
    /* bit 7 ADFM: resultado a direita; VCFG = 0: referencia no VDD */
    ADCON0 = (uint8_t)(0x81u | (canal << 2));
    __delay_us(30);                       /* carga do capacitor de amostra */
    ADCON0bits.GO_nDONE = 1;
    while (ADCON0bits.GO_nDONE) { }
    return ((uint16_t)ADRESH << 8) | ADRESL;
}

void main(void) {
    uint8_t acesa = 0, conta = 0, quer;
    uint16_t luz, ponto;

    GPIO = 0;
    CMCON = 0x07;                         /* comparador desligado */
    ANSEL = 0x53;                         /* AN0 e AN1 analogicos, FOSC/16 */
    TRISIO = 0x0B;                        /* GP0, GP1 e GP3 entradas */

    while (1) {
        luz = le(0);
        ponto = le(1);
        /* contas sem subtrair de "ponto": evita passar de zero */
        if (acesa) quer = (luz < ponto + HISTERESE);
        else       quer = (luz + HISTERESE < ponto);
        if (quer == acesa) conta = 0;
        else if (++conta >= 10) {         /* 10 x 50 ms seguidos: confirma */
            acesa = quer;
            conta = 0;
            GPIO = acesa ? 0x04 : 0x00;
        }
        __delay_ms(50);
    }
}
