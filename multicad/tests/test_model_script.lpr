program test_model_script;

{ Pascal Script de modelagem: comandos, erros com linha, e o encaixe da porca
  no parafuso dos exemplos de projects/samples/multicad. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,cwstring,{$ENDIF}
  Classes, SysUtils, Math, multicad_types, multicad_document, multicad_feature,
  multicad_rebuild, multicad_mesh, multicad_csg, multicad_occt, multicad_modelscript;

var
  Passed, Failed: Integer;

procedure Check(C: Boolean; const S: string);
begin
  if C then begin Inc(Passed); WriteLn('PASS: ', S); end
  else begin Inc(Failed); WriteLn('FALHOU: ', S); end;
end;

function Samples: string;
begin
  Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + '../../projects/samples/multicad/');
end;

function ReadText(const Fn: string): string;
var L: TStringList;
begin
  L := TStringList.Create;
  try L.LoadFromFile(Fn); Result := L.Text; finally L.Free; end;
end;

type
  TPart = class
    Doc: TCadDocument; RB: TCadRebuilder; Log: TStringList; R: TCadScriptResult;
    constructor Create(const Src: string);
    destructor Destroy; override;
  end;

constructor TPart.Create(const Src: string);
begin
  Doc := TCadDocument.Create; RB := TCadRebuilder.Create(Doc); Log := TStringList.Create;
  R := CadRunModelScript(Src, Doc, RB, Log);
end;

destructor TPart.Destroy;
begin
  Log.Free; RB.Free; Doc.Free;
  inherited Destroy;
end;

procedure Expect(const Src, Part: string; Line: Integer; const What: string);
var P: TPart;
begin
  P := TPart.Create(Src);
  try
    Check(not P.R.Ok and ((Part = '') or (Pos(Part, P.R.Error) > 0)) and (P.R.Line = Line),
      What + ' [ok=' + BoolToStr(P.R.Ok, True) + ' linha ' + IntToStr(P.R.Line) + ': ' + P.R.Error + ']');
  finally P.Free; end;
end;

procedure TestBasics;
var P: TPart; D: TCadDocument; Err: string; B: TCadBox3; Hex: Double;
begin
  P := TPart.Create(ReadText(Samples + '01_primeiro_bloco.pas'));
  try
    Check(P.R.Ok, 'exemplo 1 roda: ' + P.R.Error);
    if P.R.Ok then
    begin
      B := P.RB.Body(0).Mesh.Bounds;
      Check((Abs(B.Max.X - B.Min.X - 40) < 1E-6) and (Abs(B.Max.Y - B.Min.Y - 10) < 1E-6) and
        (Abs(B.Max.Z - B.Min.Z - 20) < 1E-6) and (Abs(B.Min.Y) < 1E-6), 'bloco 40 x 20, 10 de altura, apoiado no zero');
      { chanfro de 1 mm no topo: secao vai de 40x20 a 38x18 }
      Check(Abs(P.RB.TotalVolume - (40 * 20 * 9 + (800 + 684 + 4 * 39 * 19) / 6)) < 0.01, 'volume do bloco com chanfro');
      D := TCadDocument.Create;
      try Check(D.LoadFromJSON(P.Doc.ToJSON, Err) and (D.Count = P.Doc.Count), 'a peça do script salva e reabre'); finally D.Free; end;
    end;
  finally P.Free; end;
  P := TPart.Create(ReadText(Samples + '02_placa_com_furos.pas'));
  try
    Check(P.R.Ok, 'exemplo 2 roda: ' + P.R.Error);
    Check(P.R.Ok and (Abs(P.RB.TotalVolume - (60 * 40 * 5 - 4 * Pi * Sqr(2.25) * 5)) < 1.0), 'placa perde o volume de quatro furos');
  finally P.Free; end;
  P := TPart.Create('begin EsbocoPlano(''superior''); Sextavado(0,0,13); Extrudar(10); end.');
  try
    Hex := Sqrt(3) / 2 * Sqr(13) * 10;
    Check(P.R.Ok and (Abs(P.RB.TotalVolume - Hex) < 0.01), 'sextavado de chave 13 tem 13 mm entre faces');
  finally P.Free; end;
end;

procedure TestErrors;
begin
  Expect('begin'#10'  Circulo(0,0,10);'#10'end.', 'Comece um desenho', 2, 'desenhar sem esboço');
  Expect('begin'#10'  EsbocoPlano(''superior'');'#10'  Circulo(0,0,-1);'#10'end.', 'maior que zero', 3, 'diâmetro negativo');
  Expect('begin'#10'  EsbocoPlano(''torto'');'#10'end.', 'Plano desconhecido', 2, 'plano que não existe');
  Expect('begin'#10'  EsbocoPlano(''superior'');'#10'  Cortar(5);'#10'end.', 'vazio', 3, 'corte com desenho vazio');
  Expect('begin'#10'  EsbocoPlano(''superior'');'#10'  Circulo(0,0,8);'#10'  Extrudar(5;'#10'end.', '', 4, 'erro de sintaxe');
  Expect('begin'#10'  while True do ;'#10'end.', 'repetiu demais', 2, 'repetição sem fim para sozinha');
  Expect('var h: Integer;'#10'begin'#10'  EsbocoPlano(''superior'');'#10'  Circulo(0,0,20);'#10'  h := Extrudar(5);'#10'  Rosca(h, ''M8'', 0, 0.1);'#10'end.',
    'não serve para M8', 6, 'rosca M8 em pino de 20 mm');
  Expect('begin'#10'  Rosca(99, ''M7'', 0, 0);'#10'end.', 'não é de um sólido', 2, 'operação que não existe');
  Expect('begin'#10'  EsbocoPlano(''superior'');'#10'  Linha(0,0,10,0); Linha(10,0,10,10);'#10'  Extrudar(5);'#10'end.', '', 4, 'contorno aberto');
  Expect('begin'#10'  Mostrar(''oi'');'#10'end.', 'sem criar', 3, 'programa sem sólido');
  Expect('begin'#10'  DeleteFile(''x'');'#10'end.', '', 2, 'o script não mexe em arquivos');
end;

{ Volume em que as duas pecas ocupam o mesmo lugar, com a porca na altura Z. }
function Clash(Bolt, Nut: TCadMesh; Z: Double): Double;
var N, R: TCadMesh; E: string; M: TCadMat4;
begin
  N := Nut.Clone;
  try
    M := MatTranslate(0, Z, 0);
    N.Transform(M);
    R := CadBoolean(Bolt, N, boIntersection, E);
    if R = nil then
    begin
      if (CadCsgLastFailed <> nil) and (CadCsgLastFailed.TriCount > 0) then
        Exit(Abs(CadCsgLastFailed.Volume));
      if E <> '' then WriteLn('  booleana: ', E);
      Exit(NaN);
    end;
    try Result := R.Volume; finally R.Free; end;
  finally N.Free; end;
end;

procedure TestFit;
var
  Bolt, Nut: TPart; I: Integer; Z, V, Best, Worst, T0: Double; BB: TCadBox3;
begin
  T0 := GetTickCount64;
  Bolt := TPart.Create(ReadText(Samples + '03_parafuso.pas'));
  Nut := TPart.Create(ReadText(Samples + '04_porca.pas'));
  try
    WriteLn('  tempo das duas peças: ', Round(GetTickCount64 - T0), ' ms');
    Write(Bolt.Log.Text, Nut.Log.Text);
    Check(Bolt.R.Ok, 'parafuso roda: ' + Bolt.R.Error);
    Check(Nut.R.Ok, 'porca roda: ' + Nut.R.Error);
    if not (Bolt.R.Ok and Nut.R.Ok) then Exit;
    Check((Bolt.RB.BodyCount = 1) and Bolt.RB.Body(0).Mesh.IsClosed, 'parafuso é um sólido fechado');
    Check((Nut.RB.BodyCount = 1) and Nut.RB.Body(0).Mesh.IsClosed, 'porca é um sólido fechado');
    BB := Bolt.RB.Body(0).Mesh.Bounds;
    WriteLn('  altura do parafuso: ', BB.Min.Y:0:3, ' a ', BB.Max.Y:0:3);
    Best := MaxDouble; Worst := 0;
    for I := 0 to 7 do
    begin
      Z := 12 + I * 1.25 / 8;
      V := Clash(Bolt.RB.Body(0).Mesh, Nut.RB.Body(0).Mesh, Z);
      WriteLn('  porca em ', Z:0:3, ' mm: interferência ', V:0:4, ' mm3');
      if not IsNan(V) then begin Best := Min(Best, V); Worst := Max(Worst, V); end;
    end;
    Check(Best < 0.01, 'na altura certa a porca entra sem tocar no parafuso');
    Check(Worst > 3, 'fora do passo os filetes se cruzam: a rosca segura de verdade');
  finally Nut.Free; Bolt.Free; end;
end;

begin
  WriteLn('OpenCascade: ', OcctAvailable);
  TestBasics;
  TestErrors;
  TestFit;
  WriteLn(Format('test_model_script: %d passaram, %d falharam', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
