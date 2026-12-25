program test_circuit_netlist;

{ Netlist SPICE: sufixos, divisor DC, diodo, carga RC (B9) e erros. }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, Math, multisuite_numfmt, multiphysics_netlist, multiphysics_check;

var
  R: TNetlistResult;
  V, Tau, Expected: Double;
  K, Idx: Integer;
  Ok: Boolean;

function DC(const N: string): Double;
begin
  Result := StrToFloatDef(R.DCNodes.Values[N], NaN, InvariantFS);
end;

procedure Refused(const T, Word, What: string);
begin
  R := RunNetlist(T);
  Check(not R.Ok and (Pos(Word, R.Message) > 0), 'recusado: ' + What + ' (' + R.Message + ')');
  FreeNetlistResult(R);
end;

begin
  Section('Valores com sufixo');
  Check(ParseSpiceValue('4k7', V) and SameValue(V, 4000), '4k7 le a parte numerica 4 com sufixo k (SPICE)');
  Check(ParseSpiceValue('10u', V) and SameValue(V, 10e-6), '10u = 10e-6');
  Check(ParseSpiceValue('2.2meg', V) and SameValue(V, 2.2e6), '2.2meg = 2,2e6');
  Check(ParseSpiceValue('1e-3', V) and SameValue(V, 1e-3), '1e-3 sem sufixo');
  Check(not ParseSpiceValue('abc', V), 'texto invalido recusado');

  Section('Divisor e diodo (DC)');
  R := RunNetlist('* divisor'#10'V1 in 0 10'#10'R1 in mid 1k'#10'R2 mid 0 1k'#10);
  Check(R.Ok, 'resolve: ' + R.Message);
  if R.Ok then CheckNear(StrToFloat(R.DCNodes.Values['mid'], InvariantFS), 5, 1e-9, 'Vmid = 5 V');
  FreeNetlistResult(R);
  R := RunNetlist('V1 a 0 5'#10'R1 a k 1k'#10'D1 k 0'#10);
  Check(R.Ok, 'diodo resolve: ' + R.Message);
  if R.Ok then
  begin
    V := StrToFloat(R.DCNodes.Values['k'], InvariantFS);
    Check((V > 0.55) and (V < 0.8), Format('queda no diodo %.3f V (0,55 a 0,8)', [V]));
  end;
  FreeNetlistResult(R);

  Section('B9 carga RC: v(t) = V (1 - exp(-t/RC))');
  R := RunNetlist('V1 in 0 10'#10'R1 in out 1k'#10'C1 out 0 1u'#10'.tran 10u 5m'#10'.probe out'#10);
  Check(R.Ok and R.HasTran, 'transitorio resolve: ' + R.Message);
  if R.Ok then
  begin
    Tau := 1e3 * 1e-6;
    Ok := True;
    for K := 1 to 5 do
    begin
      Idx := Round(K * Tau / 10e-6);
      Expected := 10 * (1 - Exp(-R.Times[Idx] / Tau));
      if Abs(R.Values[Idx][0] - Expected) > 0.005 * 10 then
      begin
        Ok := False;
        Writeln(Format('        t=%g v=%g esperado %g', [R.Times[Idx], R.Values[Idx][0], Expected]));
      end;
    end;
    Check(Ok, 'v(t) em t = tau..5 tau dentro de 0,5% do fundo de escala');
  end;
  FreeNetlistResult(R);

  Section('Zener, transistor, PULSE, fonte controlada e chave');
  R := RunNetlist('V1 in 0 12'#10'R1 in z 470'#10'D1 0 z BZX5V1'#10);
  Check(R.Ok and (Abs(DC('z') - 5.1) < 0.1), Format('zener de 5,1 V segura a tensao (%.3f V): %s', [DC('z'), R.Message]));
  FreeNetlistResult(R);
  R := RunNetlist('V1 in 0 3'#10'R1 in z 470'#10'D1 0 z BZX5V1'#10);
  Check(R.Ok and (Abs(DC('z') - 3) < 0.01), Format('abaixo da ruptura o zener nao conduz (%.3f V)', [DC('z')]));
  FreeNetlistResult(R);
  { ativa: Ib = (5 - Vbe)/430k ~ 10 uA; Ic = 100 Ib; Vc = 10 - 1k Ic }
  R := RunNetlist('.model T1 NPN(IS=1e-15 BF=100)'#10'VCC c1 0 10'#10'VB b1 0 5'#10'RB b1 b 430k'#10'RC c1 c 1k'#10'Q1 c b 0 T1'#10);
  V := 100 * (5 - DC('b')) / 430e3;
  Check(R.Ok and (DC('b') > 0.6) and (DC('b') < 0.8) and (Abs(DC('c') - (10 - 1000 * V)) < 0.01), Format('NPN na regiao ativa: Ic = BF Ib (Vbe %.3f, Vc %.3f): %s', [DC('b'), DC('c'), R.Message]));
  FreeNetlistResult(R);
  R := RunNetlist('VCC c1 0 5'#10'VB b1 0 5'#10'RB b1 b 1k'#10'RC c1 c 220'#10'Q1 c b 0 2N2222'#10);
  Check(R.Ok and (DC('c') > 0) and (DC('c') < 0.2), Format('NPN saturado: Vce = %.3f V', [DC('c')]));
  FreeNetlistResult(R);
  R := RunNetlist('VCC e 0 5'#10'RB b 0 4.3k'#10'RC c 0 220'#10'Q1 c b e BC557'#10);
  Check(R.Ok and (DC('c') > 4.8) and (DC('e') - DC('b') > 0.6), Format('PNP como chave: carga recebe %.3f V: %s', [DC('c'), R.Message]));
  FreeNetlistResult(R);
  R := RunNetlist('V1 g 0 0'#10'VCC s 0 5'#10'M1 d g s PCH'#10'R1 d 0 1k'#10'.model PCH PMOS(VTO=-2 KP=0.5)'#10);
  Check(R.Ok and (DC('d') > 4.9), Format('PMOS com a porta em 0 V conduz (%.3f V): %s', [DC('d'), R.Message]));
  FreeNetlistResult(R);
  R := RunNetlist('V1 a 0 0.5'#10'E1 b 0 a 0 10'#10'R1 b 0 1k'#10);
  Check(R.Ok and (Abs(DC('b') - 5) < 1e-6), 'fonte controlada: 10 x 0,5 V = 5 V');
  FreeNetlistResult(R);
  R := RunNetlist('V1 a 0 10'#10'VC k 0 5'#10'S1 a b k 0 CH'#10'R1 b 0 99'#10'.model CH SW(RON=1 ROFF=1MEG VT=2.5)'#10);
  Check(R.Ok and (Abs(DC('b') - 9.9) < 1e-3), Format('chave fechada: 99/(99+1) de 10 V (%.4f)', [DC('b')]));
  FreeNetlistResult(R);
  R := RunNetlist('V1 a 0 10'#10'VC k 0 0'#10'S1 a b k 0 CH'#10'R1 b 0 99'#10'.model CH SW(RON=1 ROFF=1MEG VT=2.5)'#10);
  Check(R.Ok and (DC('b') < 0.001), 'chave aberta: a carga nao recebe tensao');
  FreeNetlistResult(R);
  R := RunNetlist('V1 a 0 PULSE(0 5 1m 10u 10u 1m 2m)'#10'R1 a 0 1k'#10'.tran 50u 5m'#10);
  Check(R.Ok and (R.Values[10][0] = 0) and (Abs(R.Values[30][0] - 5) < 1e-9) and (R.Values[50][0] = 0) and (Abs(R.Values[70][0] - 5) < 1e-9),
    'PULSE: 0 no atraso, 5 V no pulso, 0 na folga, 5 V no periodo seguinte: ' + R.Message);
  FreeNetlistResult(R);

  Section('Varreduras .dc e .ac');
  R := RunNetlist('V1 in 0 0'#10'R1 in z 470'#10'D1 0 z BZX5V1'#10'.dc V1 0 12 0.5'#10'.probe z'#10);
  Check(R.Ok and (Length(R.Times) = 25) and (Abs(R.Values[4][0] - 2) < 0.01) and (Abs(R.Values[24][0] - 5.1) < 0.1),
    '.dc: a saida acompanha a entrada e para em 5,1 V: ' + R.Message);
  FreeNetlistResult(R);
  { passa-baixas de 159,155 Hz: |H| = 0,7071 e -45 graus no corte }
  R := RunNetlist('V1 in 0 AC 1'#10'R1 in out 1k'#10'C1 out 0 1u'#10'.ac dec 100 159.15494 15915.494'#10'.probe out'#10);
  Check(R.Ok and (Length(R.Times) = 201), '.ac: 100 pontos por decada em 2 decadas: ' + R.Message);
  if R.Ok then
  begin
    CheckNear(R.Values[0][0], Sqrt(0.5), 1e-6, 'RC no corte: ganho 0,7071');
    CheckNear(R.Phases[0][0], -45, 1e-5, 'RC no corte: fase -45 graus');
    CheckNear(R.Values[200][0], 1 / Sqrt(1 + 1e4), 1e-6, 'RC a 100 vezes o corte: ganho 1/100');
  end;
  FreeNetlistResult(R);
  { RLC serie na ressonancia: v no R = entrada }
  R := RunNetlist('V1 in 0 AC 1'#10'L1 in a 1m'#10'C1 a out 1u'#10'R1 out 0 10'#10'.ac dec 1 5032.9212 50329.212'#10'.probe out'#10);
  Check(R.Ok and (Abs(R.Values[0][0] - 1) < 1e-6) and (Abs(R.Phases[0][0]) < 0.01), 'RLC serie na ressonancia: ganho 1 e fase 0: ' + R.Message);
  FreeNetlistResult(R);

  Section('Nada e ignorado em silencio');
  Refused('V1 a 0 5'#10'D1 a 0 SEMMODELO'#10, 'SEMMODELO', 'modelo que nao existe');
  Refused('V1 a 0 5'#10'R1 a 0 1k tc=3'#10, 'tc', 'parametro desconhecido no resistor');
  Refused('V1 a 0 5'#10'R1 a 0 1k'#10'.four 1k'#10, '.four', 'comando desconhecido');
  Refused('V1 a 0 5'#10'R1 a 0 1k'#10'.probe zz'#10, 'zz', '.probe de um no que nao existe');
  Refused('V1 a 0 5'#10'R1 a 0 1k'#10'.dc V9 0 1 0.1'#10, 'v9', '.dc de uma fonte que nao existe');
  Refused('V1 a 0 5'#10'R1 a 0 1k'#10'.ac dec 10 1 100'#10, 'AC', '.ac sem fonte AC');
  R := RunNetlist('V1 a 0 5'#10'R1 a k 1k'#10'D1 k 0 DX'#10'.model DX D(IS=1n CJO=4p)'#10);
  Check(R.Ok and (Pos('dx.cjo', R.Message) > 0), 'parametro de modelo sem efeito e avisado: ' + R.Message);
  FreeNetlistResult(R);

  Section('Erros');
  R := RunNetlist('R1 a 0 0'#10);
  Check(not R.Ok and (Pos('resistencia', R.Message) > 0), 'resistencia zero recusada: ' + R.Message);
  FreeNetlistResult(R);
  R := RunNetlist('X1 a 0 1'#10);
  Check(not R.Ok and (Pos('desconhecido', R.Message) > 0), 'elemento desconhecido recusado');
  FreeNetlistResult(R);
  Finish('netlist e circuitos');
end.
