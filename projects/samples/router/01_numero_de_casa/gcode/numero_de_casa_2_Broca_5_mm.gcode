; MakeRouter -> MultiCNC (CNC Router)
; MS-CONTRACT: 1
; MS-MACHINE: router
; MS-DATUM: XY=BL Z=TOP
; MS-STOCK: W=220 H=140 T=15
; MS-BOUNDS: X0=21.5 X1=198.5 Y0=67.5 Y1=72.5 Z0=-15.5 Z1=10
; MS-TOOL: T5 "Broca 5 mm" D=5
; MS-STAGE: 2/3 Furos dos parafusos
; Numero de casa
; Zero: canto inferior esquerdo do material, Z no topo do material
G21
G90
G94
G0 Z10
M3 S12000
G4 P3
; Furos dos parafusos
G0 Z5
G0 X24 Y70
G0 Z1
G1 Z0 F300
G1 Z-5
G0 Z1
G0 Z-4.5
G1 Z-10
G0 Z1
G0 Z-9.5
G1 Z-15
G0 Z1
G0 Z-14.5
G1 Z-15.5
G0 Z5
G0 X196 Y70
G0 Z1
G1 Z0
G1 Z-5
G0 Z1
G0 Z-4.5
G1 Z-10
G0 Z1
G0 Z-9.5
G1 Z-15
G0 Z1
G0 Z-14.5
G1 Z-15.5
G0 Z5
G0 Z10
M5
G0 X0 Y0
M2
