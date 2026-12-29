program test_sketch_pen;

{ A caneta do esboco: tracos tremidos viram poucas figuras, que fecham, aceitam
  cota e viram solido. O tremor e sempre o mesmo (semente fixa). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, Math, multicad_types, multicad_document, multicad_sketch, multicad_profile, multicad_solver, multicad_sketchtools, multicad_sketchpen,
  multicad_rebuild, multicad_extrude;

type TPts = array of TCadVec2;

var
  Passed, Failed, N, I, K, Good: Integer; Doc: TCadDocument; S: TCadSketch; Ses: TCadSketchSession; Ink: TPts; P: TCadProfileResult; RB: TCadRebuilder; A, B: Double; T: QWord;

function Kinds: string; forward;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What, ' ', Kinds); end else begin Inc(Failed); WriteLn('FALHOU: ', What, ' ', Kinds); end;
end;

procedure Fresh;
begin
  FreeAndNil(Ses); FreeAndNil(Doc); Doc := TCadDocument.Create; S := Doc.AddSketch('plane:1'); Ses := TCadSketchSession.Create(Doc, S); Ses.PickTol := 1.5; Ses.Tool := tkPen; Ink := nil;
end;

{ a mao: erro lento de ate AShake mm, que vai e volta }
procedure Go(X, Y: Double; AShake: Double = 0.4);
var J, M: Integer; X0, Y0, L, T, E: Double;
begin
  if Ink = nil then begin SetLength(Ink, 1); Ink[0] := V2(X, Y); Exit; end;
  X0 := Ink[High(Ink)].X; Y0 := Ink[High(Ink)].Y; L := Sqrt(Sqr(X - X0) + Sqr(Y - Y0)); M := Max(1, Round(L / 0.8));
  for J := 1 to M do
  begin
    T := J / M; E := AShake * Sin(Pi * T) * Sin(T * 9 + X0); SetLength(Ink, Length(Ink) + 1);
    Ink[High(Ink)] := V2(X0 + (X - X0) * T - (Y - Y0) / L * E + (Random - 0.5) * AShake * 0.5, Y0 + (Y - Y0) * T + (X - X0) / L * E + (Random - 0.5) * AShake * 0.5);
  end;
end;

procedure Round_(CX, CY, R, A0, A1: Double; AShake: Double = 0.4);
var J, M: Integer; A, Q: Double;
begin
  M := Max(4, Round(Abs(A1 - A0) * Pi / 180 * R / 0.8));
  for J := 0 to M do
  begin
    A := DegToRad(A0 + (A1 - A0) * J / M); Q := R + AShake * 2 * Sin(2 * A + 1) + (Random - 0.5) * AShake * 0.5;
    SetLength(Ink, Length(Ink) + 1); Ink[High(Ink)] := V2(CX + Q * Cos(A), CY + Q * Sin(A));
  end;
end;

function Kinds: string;
var J: Integer;
begin
  Result := ''; for J := 0 to S.EntityCount - 1 do case S.Entity(J).Kind of seLine: Result := Result + 'L'; seArc: Result := Result + 'A'; seCircle: Result := Result + 'C'; else Result := Result + '?'; end;
end;

function Draw: Integer;
begin Result := Ses.PenStroke(Ink); Ink := nil; end;

{ o comprimento de uma cota posta entre itens }
procedure Dim(AEnt: Integer; const V: string);
begin Check(Ses.AddSmartDimension(PickItem(AEnt, 0), PickItem(0, 0), False, V) > 0, 'aceita a cota ' + V); Ses.Solve; Check(Ses.LastSolve.Converged, 'e o desenho segue a cota'); end;

begin
  SetMultiByteConversionCodePage(CP_UTF8); RandSeed := 7; Doc := nil; Ses := nil;
  Fresh; Go(-30, -10); Go(28, -8.5); Check((Draw = 1) and (Kinds = 'L') and (Abs(S.Entity(0).P1.Y - S.Entity(0).P2.Y) < 1E-6), 'traço quase deitado vira linha deitada: ');
  Fresh; Go(-30, -10); Go(20, 20); Check((Draw = 1) and (Kinds = 'L') and (S.ConstraintCount = 0), 'traço inclinado vira linha livre: ');
  Fresh; Round_(5, 5, 20, 40, 395); Check((Draw = 1) and (Kinds = 'C') and (Abs(S.Entity(0).Radius - 20) < 1), 'redondo vira círculo: '); Dim(S.Entity(0).Id, '42'); Check(Abs(S.Entity(0).Radius - 21) < 1E-3, 'diâmetro 42');
  Fresh; Round_(0, 0, 20, 90, 460); Check((Draw = 1) and (Kinds = 'C'), 'círculo que passa do começo: '); Check(Sqrt(Sqr(S.Entity(0).P1.X) + Sqr(S.Entity(0).P1.Y)) < 1E-6, 'centro perto da origem prende na origem');
  Fresh; Round_(0, 0, 25, 20, 160); Check((Draw = 1) and (Kinds = 'A') and (Abs(S.Entity(0).Radius - 25) < 2.5), 'arco: ');
  Fresh; Round_(0, 0, 25, 160, 20); Check((Draw = 1) and (Kinds = 'A') and (S.Entity(0).P2.X > 0), 'arco no sentido do relógio: ');

  { retangulo num traco so, com o fim passando do comeco }
  Fresh; Go(-40, -25); Go(41, -24); Go(40, 26); Go(-39, 24); Go(-40.5, -27); Check((Draw = 4) and (Kinds = 'LLLL'), 'retângulo: ');
  P := CadSketchProfiles(S); Check(P.Ok and (Length(P.Regions) = 1) and (Abs(P.Regions[0].Area - 80 * 50) < 350), 'fecha: ' + P.Message);
  Check(Abs(S.Entity(0).P1.Y - S.Entity(0).P2.Y) < 1E-6, 'lados deitados e em pé'); Dim(S.Entity(0).Id, '100'); Dim(S.Entity(1).Id, '60');
  P := CadSketchProfiles(S); Check(P.Ok and (Abs(P.Regions[0].Area - 6000) < 0.01), 'com as duas cotas, 100 x 60 exatos');
  RB := TCadRebuilder.Create(Doc); Doc.AddExtrude(S.Id, 10); RB.Rebuild; Check((RB.BodyCount = 1) and (Abs(RB.TotalVolume - 60000) < 1), Format('vira sólido: %.1f mm3', [RB.TotalVolume])); RB.Free;

  { comeca no meio de um lado, e nao chega a fechar }
  Fresh; Go(0, -25); Go(40, -25); Go(40, 25); Go(-40, 25); Go(-40, -25); Go(-3, -25.5); Check((Draw = 4) and CadSketchProfiles(S).Ok, 'começa no meio do lado: ');
  Fresh; Go(0, 30); Go(-30, -20); Go(30, -20); Go(1, 29); Check((Draw = 3) and (Kinds = 'LLL') and CadSketchProfiles(S).Ok, 'triângulo: ');
  { meia lua: reta e arco }
  Fresh; Go(-25, 0); Go(25, 0); Round_(0, 0, 25, 2, 178); Check((Draw = 2) and (Kinds = 'LA') and CadSketchProfiles(S).Ok, 'meia-lua: ');
  { oblongo, sem canto }
  Fresh; Go(-20, -10); Go(20, -10); Round_(20, 0, 10, -88, 88); Go(-20, 10); Round_(-20, 0, 10, 92, 268); N := Draw; Check((N > 2) and (N < 13) and CadSketchProfiles(S).Ok and Ses.LastSolve.Converged, Format('oblongo: %d figuras %s', [N, Kinds]));
  { curva livre fechada }
  Fresh; for I := 0 to 260 do begin A := 2 * Pi * I / 260; SetLength(Ink, I + 1); Ink[I] := V2((30 + 7 * Cos(3 * A)) * Cos(A), (30 + 7 * Cos(3 * A)) * Sin(A)); end;
  T := GetTickCount64; N := Draw; Check((N > 4) and (N < 26) and CadSketchProfiles(S).Ok, Format('forma livre fechada: %d figuras %s, %d restrições', [N, Kinds, S.ConstraintCount])); Check(GetTickCount64 - T < 1500, Format('em %d ms', [GetTickCount64 - T]));
  P := CadSketchProfiles(S); B := 0;
  for I := 0 to High(P.Regions[0].Outer.Poly) do begin A := ArcTan2(P.Regions[0].Outer.Poly[I].Y, P.Regions[0].Outer.Poly[I].X); B := Max(B, Abs(Sqrt(Sqr(P.Regions[0].Outer.Poly[I].X) + Sqr(P.Regions[0].Outer.Poly[I].Y)) - (30 + 7 * Cos(3 * A)))); end;
  Check(B < Ses.PickTol, Format('acompanha o traço: no máximo %.2f mm longe dele', [B]));
  { S aberto }
  Fresh; Round_(0, 15, 15, 0, 270, 0.2); Round_(0, -15, 15, 90, -180, 0.2); N := Draw; Check((N >= 2) and (N < 10) and (Pos('L', Kinds) = 0), 'um S: ');
  { quatro tracos soltos se juntam pelas pontas }
  Fresh; Go(-30, -20); Go(30, -20); Draw; Go(31, -19); Go(30, 21); Draw; Go(29, 20); Go(-30, 19); Draw; Go(-31, 20); Go(-29, -19); Draw;
  Check((Kinds = 'LLLL') and CadSketchProfiles(S).Ok, 'quatro traços soltos fecham: ' + Kinds + ' ' + CadSketchProfiles(S).Message);
  { nao mexe no que ja tem medida }
  Fresh; Go(-30, 0); Go(30, 0); Draw; Dim(S.Entity(0).Id, '60'); Go(30, 0); Go(31, 20); Draw; Check(Ses.LastSolve.Converged and (Abs(Abs(S.Entity(0).P2.X - S.Entity(0).P1.X) - 60) < 1E-6), 'a medida que já havia fica');
  Fresh; Ink := nil; SetLength(Ink, 2); Ink[0] := V2(5, 5); Ink[1] := V2(5.3, 5.1); Check((Draw = 0) and (S.EntityCount = 0) and (S.ConstraintCount = 0), 'toque sem traço não desenha');
  Fresh; SetLength(Ink, 1); Ink[0] := V2(0, 0); Check(Draw = 0, 'um ponto só'); Fresh; SetLength(Ink, 3); for I := 0 to 2 do Ink[I] := V2(1, 1); Check(Draw = 0, 'pontos repetidos');
  Fresh; SetLength(Ink, 2); Ink[0] := V2(0, 0); Ink[1] := V2(40, 0.5); Check((Draw = 1) and (Kinds = 'L'), 'traço rápido, de dois pontos');

  { traco curto e tremido, em volta de um retangulo ja feito }
  Fresh; Ses.PickTol := 1.53; for I := 0 to 30 do begin SetLength(Ink, I + 1); Ink[I] := V2(-30 + I / 3 + 0.5 * Sin(I * 0.7 - 20) * Ord(I > 0), 8 * I / 30 + 0.5 * Cos(I * 0.9 + 8) * Ord(I > 0)); end;
  Check((Draw = 1) and (Kinds = 'L'), 'traço curto e tremido é uma linha');

  { muitas maos: tamanhos, tremores e giros }
  Good := 0;
  for K := 1 to 60 do
  begin
    Fresh; A := 30 + Random(60); Go(-A, -A / 2, 0.7); Go(A + Random * 2, -A / 2 + Random * 3, 0.7); Go(A, A / 2, 0.7); Go(-A, A / 2 - Random * 3, 0.7); Go(-A + Random * 4 - 2, -A / 2 + Random * 6 - 3, 0.7);
    if (Draw = 4) and (Kinds = 'LLLL') and CadSketchProfiles(S).Ok then Inc(Good) else WriteLn('   ', K, ' ', Kinds, ' ', CadSketchProfiles(S).Message);
  end; Check(Good >= 57, Format('retângulos à mão: %d de 60', [Good]));
  Good := 0;
  for K := 1 to 60 do
  begin
    Fresh; A := Random(360); Round_(Random(20), Random(20), 12 + Random(40), A, A + 340 + Random(40), 0.4 + Random * 0.4); if (Draw = 1) and (Kinds = 'C') then Inc(Good);
  end; Check(Good >= 57, Format('círculos à mão: %d de 60', [Good]));
  Good := 0;
  for K := 1 to 40 do
  begin
    Fresh; A := Random(60); for I := 0 to 6 do Go(40 * Cos(DegToRad(A + 60 * I)), 40 * Sin(DegToRad(A + 60 * I)), 0.5); if (Draw = 6) and (Kinds = 'LLLLLL') and CadSketchProfiles(S).Ok then Inc(Good);
  end; Check(Good >= 36, Format('sextavados à mão: %d de 40', [Good]));
  Ses.Free; Doc.Free; WriteLn(Passed, ' passaram, ', Failed, ' falharam'); Halt(Ord(Failed > 0));
end.
