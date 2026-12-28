program test_tol;

{ CAD3: testes da tabela ISO 286 (1 a 500 mm, bordas de faixa), combinacao de
  ajustes, cotas/tolerancias/acabamento na folha, conferencia e desfazer. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, Math,
  multicad_types, multicad_document, multicad_sketch, multicad_extrude,
  multicad_rebuild, multicad_mesh, multicad_sheet, multicad_tol,
  multicad_drawing, multicad_undo;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if Cond then
  begin
    Inc(Passed);
    WriteLn('  ok   ', Msg);
  end
  else
  begin
    Inc(Failed);
    WriteLn('FALHA ', Msg);
  end;
end;

const
  BAND_MAX: array[0..12] of Double = (3, 6, 10, 18, 30, 50, 80, 120, 180, 250, 315, 400, 500);
  H7_UP: array[0..12] of Double = (0.010, 0.012, 0.015, 0.018, 0.021, 0.025, 0.030, 0.035, 0.040, 0.046, 0.052, 0.057, 0.063);
  CLASS_CODE: array[0..11] of string = ('H7', 'H8', 'G7', 'F8', 'N7', 'P7', 'h6', 'g6', 'f7', 'k6', 'n6', 'p6');
  EXPECTED_UM: array[0..11,0..12,0..1] of Integer = (
    ((10,0), (12,0), (15,0), (18,0), (21,0), (25,0), (30,0), (35,0), (40,0), (46,0), (52,0), (57,0), (63,0)),
    ((14,0), (18,0), (22,0), (27,0), (33,0), (39,0), (46,0), (54,0), (63,0), (72,0), (81,0), (89,0), (97,0)),
    ((12,2), (16,4), (20,5), (24,6), (28,7), (34,9), (40,10), (47,12), (54,14), (61,15), (69,17), (75,18), (83,20)),
    ((20,6), (28,10), (35,13), (43,16), (53,20), (64,25), (76,30), (90,36), (106,43), (122,50), (137,56), (151,62), (165,68)),
    ((-4,-14), (-4,-16), (-4,-19), (-5,-23), (-7,-28), (-8,-33), (-9,-39), (-10,-45), (-12,-52), (-14,-60), (-14,-66), (-16,-73), (-17,-80)),
    ((-6,-16), (-8,-20), (-9,-24), (-11,-29), (-14,-35), (-17,-42), (-21,-51), (-24,-59), (-28,-68), (-33,-79), (-36,-88), (-41,-98), (-45,-108)),
    ((0,-6), (0,-8), (0,-9), (0,-11), (0,-13), (0,-16), (0,-19), (0,-22), (0,-25), (0,-29), (0,-32), (0,-36), (0,-40)),
    ((-2,-8), (-4,-12), (-5,-14), (-6,-17), (-7,-20), (-9,-25), (-10,-29), (-12,-34), (-14,-39), (-15,-44), (-17,-49), (-18,-54), (-20,-60)),
    ((-6,-16), (-10,-22), (-13,-28), (-16,-34), (-20,-41), (-25,-50), (-30,-60), (-36,-71), (-43,-83), (-50,-96), (-56,-108), (-62,-119), (-68,-131)),
    ((6,0), (9,1), (10,1), (12,1), (15,2), (18,2), (21,2), (25,3), (28,3), (33,4), (36,4), (40,4), (45,5)),
    ((10,4), (16,8), (19,10), (23,12), (28,15), (33,17), (39,20), (45,23), (52,27), (60,31), (66,34), (73,37), (80,40)),
    ((12,6), (20,12), (24,15), (29,18), (35,22), (42,26), (51,32), (59,37), (68,43), (79,50), (88,56), (98,62), (108,68)));
var
  Up, Low, MinC, MaxC: Double;
  Err, UseD, SumTxt, Json: string;
  I, J: Integer;
  LoBand:Double;
  D, D2: TCadDocument;
  S: TCadSketch;
  E: TCadExtrude;
  RB: TCadRebuilder;
  Sh: TCadSheet;
  Dm: TCadSheetDim;
  Ms: array of TCadMesh;
  Dw: TCadDrawing;
  Audit: TStringList;
  Undo: TCadUndoStack;
begin
  { 1. O20 H7 e O20 g6 + combinacao }
  Check(CadIso286Lookup(20, 'H7', Up, Low, Err) and
    SameValue(Up, 0.021, 1e-6) and SameValue(Low, 0.0, 1e-6),
    'O20 H7 da +0,021/0');
  Check(CadIso286Lookup(20, 'g6', Up, Low, Err) and
    SameValue(Up, -0.007, 1e-6) and SameValue(Low, -0.020, 1e-6),
    'O20 g6 da -0,007/-0,020');
  Check(CadIso286FitPair(20, 'H7', 'g6', MinC, MaxC, UseD, Err) and
    SameValue(MinC, 0.007, 1e-6) and SameValue(MaxC, 0.041, 1e-6) and (UseD = 'desliza'),
    'combinacao O20 H7/g6 da folga de 0,007 a 0,041 (desliza)');
  SumTxt := CadIso286FitSummary(20, 'g6', 'H7');
  Check((Pos('19,980', SumTxt) > 0) and (Pos('19,993', SumTxt) > 0) and (Pos('0,007', SumTxt) > 0),
    'resumo explica em mm e em uso: ' + SumTxt);

  { 2. Bordas de todas as 13 faixas (ex.: 18 pertence a 10..18, 18.01 a 18..30) }
  for I := 0 to 12 do
    Check(CadIso286Lookup(BAND_MAX[I], 'H7', Up, Low, Err) and SameValue(Up, H7_UP[I], 1e-6),
      Format('borda superior faixa %g mm -> +%.3f', [BAND_MAX[I], H7_UP[I]]));
  Check(CadIso286Lookup(18.01, 'H7', Up, Low, Err) and SameValue(Up, 0.021, 1e-6),
    '18,01 mm passa para faixa 18..30 (+0,021)');
  Check((not CadIso286Lookup(500.1, 'H7', Up, Low, Err)) and (Pos('500', Err) > 0),
    'acima de 500 mm recusa com aviso');

  { Valores e fronteiras de todas as 12 classes, 13 faixas.
    O oraculo e literal, nao lido do arquivo de producao. }
  for J:=0 to High(CLASS_CODE) do
    for I:=0 to High(BAND_MAX) do begin
      Check(CadIso286Lookup(BAND_MAX[I],CLASS_CODE[J],Up,Low,Err) and
        SameValue(Up,EXPECTED_UM[J,I,0]*0.001,1e-9) and
        SameValue(Low,EXPECTED_UM[J,I,1]*0.001,1e-9),
        Format('%s: limite superior %.3f mm',[CLASS_CODE[J],BAND_MAX[I]]));
      if I=0 then LoBand:=1 else LoBand:=BAND_MAX[I-1]+0.001;
      Check(CadIso286Lookup(LoBand,CLASS_CODE[J],Up,Low,Err) and
        SameValue(Up,EXPECTED_UM[J,I,0]*0.001,1e-9) and
        SameValue(Low,EXPECTED_UM[J,I,1]*0.001,1e-9),
        Format('%s: inicio da faixa %.3f mm',[CLASS_CODE[J],LoBand]));
    end;
  Check(not CadIso286Lookup(0.5,'H7',Up,Low,Err),'abaixo de 1 mm rejeitado');
  Check(not CadIso286Lookup(20,'h7',Up,Low,Err),'codigo de classe distingue caixa');
  Check(not CadIso286FitPair(20,'g6','H7',MinC,MaxC,UseD,Err),'par de ajuste invertido rejeitado');

  { 3. Escolha pelo uso }
  Check((CadIso286CodeForUse(fukSlide, False) = 'g6') and
        (CadIso286CodeForUse(fukSnug, False) = 'h6') and
        (CadIso286CodeForUse(fukPress, False) = 'p6'),
    'codigo pelo uso (desliza/justo/prensa)');

  { 4. Cotas, tolerancias, acabamento e conferencia na folha }
  D := TCadDocument.Create;
  D2 := TCadDocument.Create;
  RB := TCadRebuilder.Create(D);
  Audit := TStringList.Create;
  Undo := TCadUndoStack.Create;
  try
    S := D.AddSketch('plane:1', 'Suporte');
    S.AddLine(0, 0, 80, 0); S.AddLine(80, 0, 80, 50);
    S.AddLine(80, 50, 0, 50); S.AddLine(0, 50, 0, 0);
    S.AddCircle(40, 25, 10);
    E := D.AddExtrude(S.Id, 20, False);
    RB.Rebuild;
    SetLength(Ms, 1); Ms[0] := RB.Body(0).Mesh;

    Sh := D.AddSheet('Folha 1');
    CadInitDefaultSheet(Ms, Sh, 'Suporte', D.MaterialData.Name);
    Sh.TitleBlock.GeneralTol := CadIso2768Text(itfMedium);
    Dm := Sh.AddDim(Sh.View(0).Id, sdkLinearH, 0, 0, 80, 0, 80, E.Id, 'width');
    Dm.TolKind := tkFit;
    Dm.FitCode := 'H7';
    Dm.TolPlus := 0.030;
    Dm.TolMinus := 0;
    Sh.AddGeomTol(Sh.View(0).Id, gtkFlatness, 0.05, 'A', 10, 55);
    Sh.AddFinish(Sh.View(0).Id, 1.6, 40, 50);

    Dw := CadMakeDrawing(Ms, Sh);
    try
      CadAuditDrawing(Sh, Dw, Audit);
      Check(Pos('OK:', Audit.Text) > 0, 'conferencia sem cota faltando ou repetida');
    finally
      Dw.Free;
    end;

    { 5. Round-trip JSON e Ctrl+Z desfazendo cota e peca juntos }
    Undo.Reset(D.ToJSON);
    S.Clear;
    S.AddLine(0, 0, 100, 0); S.AddLine(100, 0, 100, 50);
    S.AddLine(100, 50, 0, 50); S.AddLine(0, 50, 0, 0);
    S.AddCircle(50, 25, 10);
    Dm.Value := 100;
    Dm.X2 := 100;
    Undo.Push(D.ToJSON);
    Json := Undo.Undo;
    Check(D2.LoadFromJSON(Json, Err) and (Abs(D2.Sheet(0).Dim(0).Value - 80) < 1e-6),
      'Ctrl+Z desfaz mudanca na cota e na peca juntas');
  finally
    Undo.Free;
    Audit.Free;
    RB.Free;
    D2.Free;
    D.Free;
  end;

  WriteLn(Format('test_tol: %d passaram, %d falharam', [Passed, Failed]));
  if Failed > 0 then Halt(1);
end.
