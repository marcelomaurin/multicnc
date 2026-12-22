program test_makerouter;

{ Testes do nucleo do MakeRouter: Clipper, zero virtual, formas, JSON,
  percursos (perfil, pontes, bolsao, furacao, gravacao, V-Carve), importacao
  DXF/SVG, G-code (contrato,
  validador e analisador do MultiCNC) e simulacao do material. }

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, Math, laserpcb_geom, makerouter_types, makerouter_project,
  makerouter_clip, makerouter_cam, makerouter_gcode, makerouter_sim, makerouter_import,
  multisuite_gcode_writer, multicnc_types, multicnc_safety, multicnc_gcode_analyzer,
  multisuite_numfmt;

var
  Passed, Failed: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHOU: ', What);
  end;
end;

function Near(A, B, Tol: Double): Boolean;
begin
  Result := Abs(A - B) <= Tol;
end;

{ distancia de um ponto ao contorno (segmentos) de caminhos }
function DistToPaths(const P: TLPPaths; X, Y: Double): Double;
var I, J: Integer; A, B: TLPPoint; DX, DY, T, D: Double;
begin
  Result := MaxDouble;
  for I := 0 to High(P) do
    for J := 1 to High(P[I]) do
    begin
      A := P[I][J - 1]; B := P[I][J];
      DX := B.X - A.X; DY := B.Y - A.Y;
      if DX * DX + DY * DY < 1e-18 then T := 0
      else T := EnsureRange(((X - A.X) * DX + (Y - A.Y) * DY) / (DX * DX + DY * DY), 0, 1);
      D := Hypot(X - (A.X + T * DX), Y - (A.Y + T * DY));
      if D < Result then Result := D;
    end;
end;

function MinZ(const M: TMRMoves): Double;
var I: Integer;
begin
  Result := MaxDouble;
  for I := 0 to High(M) do if not M[I].Rapid then Result := Min(Result, M[I].Z);
end;

procedure TestClip;
var A, R: TLPPaths; P: TLPPath;
begin
  P := nil;
  LPAddPoint(P, 0, 0); LPAddPoint(P, 100, 0); LPAddPoint(P, 100, 50); LPAddPoint(P, 0, 50); LPAddPoint(P, 0, 0);
  A := nil; LPAddPath(A, P);
  R := MROffset(A, 3);
  Check(Length(R) = 1, 'offset +3: um contorno');
  Check(Near(MRRegionArea(R), 5000 + 2 * 150 * 3 + Pi * 9, 0.5), 'offset +3: area com cantos redondos');
  R := MROffset(A, -3);
  Check(Near(MRRegionArea(R), 94 * 44, 0.01), 'offset -3: area');
  Check(LPIsClosed(R[0], 1e-9), 'offset: contorno fechado');
  Check(MRInside(A, 50, 25) and not MRInside(A, 150, 25), 'ponto dentro/fora');
  R := MROffset(A, -30);
  Check(Length(R) = 0, 'offset maior que a forma some');
end;

procedure TestDatum;
var P: TMRProject; D: TLPPoint; M, O: TMRMove; X: TMRDatumXY;
const EX: array[TMRDatumXY] of Double = (0, 150, 300, 0, 150, 300, 0, 150, 300);
  EY: array[TMRDatumXY] of Double = (0, 0, 0, 100, 100, 100, 200, 200, 200);
begin
  P := TMRProject.Create;
  try
    P.Material.Width := 300; P.Material.Height := 200; P.Material.Thickness := 18;
    for X := Low(TMRDatumXY) to High(TMRDatumXY) do
    begin
      P.Material.DatumXY := X;
      D := P.DatumPoint;
      Check(Near(D.X, EX[X], 1e-9) and Near(D.Y, EY[X], 1e-9), 'zero ' + MR_DATUM_CODES[X]);
    end;
    M.X := 10; M.Y := 20; M.Z := -5; M.Rapid := False; M.F := 100;
    P.Material.DatumXY := dxyC; P.Material.DatumZ := dzTop;
    O := P.ToOutput(M);
    Check(Near(O.X, -140, 1e-9) and Near(O.Y, -80, 1e-9) and Near(O.Z, -5, 1e-9), 'saida com zero no centro');
    P.Material.DatumZ := dzTable;
    O := P.ToOutput(M);
    Check(Near(O.Z, 13, 1e-9), 'zero Z na mesa soma a espessura');
  finally
    P.Free;
  end;
end;

procedure TestShapes;
var S: TMRShape; Q: TLPPaths; B: TLPRect;
begin
  S := TMRShape.Create(skRect);
  try
    S.X := 50; S.Y := 30; S.W := 100; S.H := 60; S.Corner := 10;
    Q := S.Paths(0.001);
    Check((Length(Q) = 1) and LPIsClosed(Q[0], 1e-9), 'retangulo fechado');
    Check(Near(Abs(LPSignedArea(Q[0])), 6000 - (4 - Pi) * 100, 0.2), 'retangulo arredondado: area');
    B := S.Bounds;
    Check(Near(B.MinX, 0, 0.01) and Near(B.MaxX, 100, 0.01) and Near(B.MinY, 0, 0.01) and Near(B.MaxY, 60, 0.01), 'retangulo: caixa');
    S.Kind := skStar; S.Sides := 5; S.Radius := 20; S.Rotation := 0;
    Q := S.Paths;
    Check(Length(Q[0]) = 11, 'estrela de 5 pontas: 10 vertices + fechamento');
    S.Kind := skCircle; S.Radius := 10;
    Q := S.Paths(0.001);
    Check(Near(Abs(LPSignedArea(Q[0])), Pi * 100, 0.5), 'circulo: area');
    S.Kind := skText; S.Text := 'AB'; S.TextHeight := 10;
    Q := S.Paths;
    Check((Length(Q) >= 2) and not S.IsClosed, 'texto: tracos abertos');
    S.Kind := skRect; S.Corner := 0; S.Rotation := 90;
    B := S.Bounds;
    Check(Near(B.MaxX - B.MinX, 60, 0.01) and Near(B.MaxY - B.MinY, 100, 0.01), 'rotacao de 90 graus');
  finally
    S.Free;
  end;
end;

procedure TestJSON;
var A, B: TMRProject; I: Integer;
begin
  A := TMRProject.Create; B := TMRProject.Create;
  try
    MRLoadExample(A);
    A.Material.DatumXY := dxyTR; A.Material.DatumZ := dzTable;
    B.FromJSON(A.ToJSON);
    Check(B.ShapeCount = A.ShapeCount, 'JSON: formas');
    Check(B.ToolpathCount = A.ToolpathCount, 'JSON: percursos');
    Check((B.Material.DatumXY = dxyTR) and (B.Material.DatumZ = dzTable), 'JSON: zero');
    Check(Length(B.Tools) = Length(A.Tools), 'JSON: ferramentas');
    for I := 0 to A.ToolpathCount - 1 do
      Check((B.Toolpaths[I].Kind = A.Toolpaths[I].Kind) and Near(B.Toolpaths[I].Depth, A.Toolpaths[I].Depth, 1e-9) and
        (Length(B.Toolpaths[I].ShapeIds) = Length(A.Toolpaths[I].ShapeIds)) and
        (B.Toolpaths[I].Tabs = A.Toolpaths[I].Tabs), 'JSON: percurso ' + A.Toolpaths[I].Name);
    Check(Near(B.ShapeById(A.Shapes[0].Id).Corner, A.Shapes[0].Corner, 1e-9), 'JSON: parametros da forma');
  finally
    A.Free; B.Free;
  end;
end;

procedure TestLevels;
var L: TDoubleArray;
begin
  L := MRDepthLevels(0, 18.5, 6);
  Check((Length(L) = 4) and Near(L[3], -18.5, 1e-9) and Near(L[0], -6, 1e-9), 'niveis 18,5 em passos de 6');
  L := MRDepthLevels(0, 6.005, 3);
  Check((Length(L) = 2) and Near(L[1], -6.005, 1e-9), 'sobra de centesimos vai na ultima passada');
  L := MRDepthLevels(2, 5, 10);
  Check((Length(L) = 1) and Near(L[0], -5, 1e-9), 'inicio abaixo do topo');
end;

function FindByName(P: TMRProject; const N: string): TMRToolpath;
var I: Integer;
begin
  for I := 0 to P.ToolpathCount - 1 do if P.Toolpaths[I].Name = N then Exit(P.Toolpaths[I]);
  Result := nil;
end;

procedure TestProfile;
var P: TMRProject; T: TMRToolpath; Src: TLPPaths; I, AtFinal, AtTab: Integer; R, D, ZTab: Double;
  Ok: Boolean;
begin
  P := TMRProject.Create;
  try
    MRLoadExample(P);
    T := FindByName(P, 'Recorte com pontes');
    MRGenerate(P, T);
    R := P.Tools[T.Tool].Diameter / 2;
    Src := P.ShapeById(T.ShapeIds[0]).Paths(0.001);
    ZTab := -(T.Depth - T.TabHeight);
    AtFinal := 0; AtTab := 0; Ok := True;
    for I := 0 to High(T.Moves) do
      if not T.Moves[I].Rapid and (T.Moves[I].Z < -0.5) then
      begin
        D := DistToPaths(Src, T.Moves[I].X, T.Moves[I].Y);
        if not Near(D, R, 0.02) then Ok := False;
        if Near(T.Moves[I].Z, -T.Depth, 1e-6) then Inc(AtFinal);
        if Near(T.Moves[I].Z, ZTab, 1e-6) then Inc(AtTab);
      end;
    Check(Ok, 'perfil por fora: todo corte a R da forma');
    Check(Near(MinZ(T.Moves), -T.Depth, 1e-6), 'perfil: chega a profundidade final');
    Check(AtFinal > 0, 'perfil: passada final');
    Check(AtTab >= 2 * T.Tabs, 'perfil: pontes na altura certa');
    { sentido concordante: contorno externo no sentido horario }
    T.Direction := cdConventional; T.Tabs := 0; MRGenerate(P, T);
    Check(Near(MinZ(T.Moves), -T.Depth, 1e-6), 'perfil discordante gera');
    T.Side := psInside; MRGenerate(P, T);
    Ok := True;
    for I := 0 to High(T.Moves) do
      if not T.Moves[I].Rapid and (T.Moves[I].Z < -0.5) then
        if not MRInside(Src, T.Moves[I].X, T.Moves[I].Y) then Ok := False;
    Check(Ok, 'perfil por dentro fica dentro da forma');
    { validacao }
    T.Depth := P.Material.Thickness + 5;
    Ok := False;
    try MRGenerate(P, T); except Ok := True; end;
    Check(Ok, 'profundidade muito alem da espessura recusa');
  finally
    P.Free;
  end;
end;

procedure TestPocket;
var P: TMRProject; T: TMRToolpath; S: TMRShape; I, J, K: Integer; X, Y, R, Best, D: Double;
  Region: TLPPaths; Ok: Boolean; Fin: TLPPaths; Seg: TLPPath;
begin
  P := TMRProject.Create;
  try
    MRLoadExample(P);
    T := FindByName(P, 'Bolsao 6 mm');
    MRGenerate(P, T);
    R := P.Tools[T.Tool].Diameter / 2;
    S := P.ShapeById(T.ShapeIds[0]);
    Region := S.Paths(0.001);
    Check(Near(MinZ(T.Moves), -6, 1e-6), 'bolsao: profundidade');
    { segmentos na profundidade final }
    Fin := nil;
    for I := 1 to High(T.Moves) do
      if not T.Moves[I].Rapid and Near(T.Moves[I].Z, -6, 1e-6) and Near(T.Moves[I - 1].Z, -6, 1e-6) then
      begin
        Seg := nil;
        LPAddPoint(Seg, T.Moves[I - 1].X, T.Moves[I - 1].Y);
        LPAddPoint(Seg, T.Moves[I].X, T.Moves[I].Y);
        LPAddPath(Fin, Seg);
      end;
    { cobertura: todo ponto do bolsao fica a ate R de algum corte }
    Ok := True; K := 0;
    Y := S.Y - S.H / 2 + 0.5;
    while Y < S.Y + S.H / 2 do
    begin
      X := S.X - S.W / 2 + 0.5;
      while X < S.X + S.W / 2 do
      begin
        if MRInside(Region, X, Y) then
        begin
          Inc(K);
          Best := DistToPaths(Fin, X, Y);
          if Best > R + 0.05 then Ok := False;
        end;
        X := X + 1.7;
      end;
      Y := Y + 1.3;
    end;
    Check(Ok and (K > 100), Format('bolsao limpo por completo (%d pontos)', [K]));
    { nenhum corte invade a parede }
    Ok := True;
    for I := 0 to High(T.Moves) do
      if not T.Moves[I].Rapid and (T.Moves[I].Z < -0.1) then
      begin
        D := DistToPaths(Region, T.Moves[I].X, T.Moves[I].Y);
        if not MRInside(Region, T.Moves[I].X, T.Moves[I].Y) or (D < R - 0.02) then Ok := False;
      end;
    Check(Ok, 'bolsao: fresa nao invade a parede');
    { fresa maior que o bolsao }
    P.Tools[T.Tool].Diameter := 80;
    Ok := False;
    try MRGenerate(P, T); except Ok := True; end;
    Check(Ok, 'fresa maior que o bolsao recusa');
    if J = 0 then;
  finally
    P.Free;
  end;
end;

procedure TestDrillEngrave;
var P: TMRProject; T: TMRToolpath; I, Plunges, Holes: Integer;
begin
  P := TMRProject.Create;
  try
    MRLoadExample(P);
    T := FindByName(P, 'Furos 5 mm');
    MRGenerate(P, T);
    Holes := 0; Plunges := 0;
    for I := 0 to High(T.Moves) do
    begin
      if not T.Moves[I].Rapid and Near(T.Moves[I].Z, -T.Depth, 1e-6) then Inc(Holes);
      if not T.Moves[I].Rapid and (T.Moves[I].Z < -0.1) then Inc(Plunges);
    end;
    Check(Holes = 4, 'furacao: 4 furos ate o fundo');
    Check(Plunges = 4 * 4, 'furacao: bicadas de 6 mm ate 19 mm (4 por furo)');
    T := FindByName(P, 'Gravar texto');
    MRGenerate(P, T);
    Check(Near(MinZ(T.Moves), -1.5, 1e-6), 'gravacao: profundidade');
  finally
    P.Free;
  end;
end;

procedure CheckForMultiCNC(L: TStrings; const What: string);
var I, Bad: Integer; Reason: string; B: TGCodeBounds;
begin
  Bad := 0;
  for I := 0 to L.Count - 1 do
    if (L[I] <> '') and (L[I][1] <> ';') and
      not TSafetyValidator.CheckCommand(msIdle, L[I], Reason) then
    begin
      Inc(Bad);
      if Bad = 1 then Writeln('  ', What, ': ', L[I], ' -> ', Reason);
    end;
  Check(Bad = 0, What + ': linhas aceitas pelo validador do MultiCNC');
  Check(TGCodeAnalyzer.Analyze(L, B) and B.HasMotion, What + ': analisador do MultiCNC');
end;

procedure TestGCode;
var P: TMRProject; Progs, Progs2: TMRPrograms; I, M0: Integer; Err: TStringList;
  H: TSuiteGCodeHeader; B, B2: TSuiteBounds; Dir: string; Files: TStringList;
begin
  P := TMRProject.Create;
  Err := TStringList.Create;
  try
    MRLoadExample(P);
    Progs := MRBuildPrograms(P, False);
    try
      Check(Progs.Count = 4, 'G-code: 4 programas (troca de ferramenta entre eles)');
      for I := 0 to Progs.Count - 1 do
      begin
        Err.Clear;
        Check(Progs.Item(I).Lines[0] = '; MakeRouter -> MultiCNC (CNC Router)', 'G-code: primeira linha');
        Check(SuiteCheckGCode(Progs.Item(I).Lines, Err), 'G-code: contrato ' + Progs.Item(I).Suffix);
        CheckForMultiCNC(Progs.Item(I).Lines, 'G-code ' + Progs.Item(I).Suffix);
        Check(SuiteParseHeader(Progs.Item(I).Lines, H, B) and (H.DatumXY = 'BL') and (H.DatumZ = 'TOP') and
          Near(H.StockW, 320, 1e-9) and B.Valid, 'G-code: cabecalho legivel ' + Progs.Item(I).Suffix);
        Check((H.Origin = 'MakeRouter') and (H.Machine = 'router'), 'G-code: origem e maquina');
      end;
      Check(Progs.TotalSeconds > 60, 'G-code: tempo estimado');
      SuiteParseHeader(Progs.Item(3).Lines, H, B);
      Check((B.X0 < 10) and (B.X1 > 310) and Near(B.Z0, -18.5, 1e-6), 'G-code: caixa do recorte');
      { zero no centro desloca exatamente W/2, H/2 }
      P.Material.DatumXY := dxyC;
      P.MarkAllDirty;
      Progs2 := MRBuildPrograms(P, False);
      try
        SuiteParseHeader(Progs2.Item(3).Lines, H, B2);
        Check(Near(B2.X0, B.X0 - 160, 0.0011) and Near(B2.Y0, B.Y0 - 110, 0.0011) and
          Near(B2.X1, B.X1 - 160, 0.0011), 'G-code: zero no centro desloca (-W/2, -H/2)');
        Check(H.DatumXY = 'C', 'G-code: cabecalho com zero C');
      finally
        Progs2.Free;
      end;
      P.Material.DatumZ := dzTable;
      Progs2 := MRBuildPrograms(P, False);
      try
        SuiteParseHeader(Progs2.Item(3).Lines, H, B2);
        Check(Near(B2.Z0, -0.5, 0.0011) and (H.DatumZ = 'TABLE'), 'G-code: zero na mesa (fundo = -0,5)');
      finally
        Progs2.Free;
      end;
      { arquivo unico com pausas }
      P.Material.DatumZ := dzTop; P.Material.DatumXY := dxyBL;
      Progs2 := MRBuildPrograms(P, True);
      try
        M0 := 0;
        for I := 0 to Progs2.Item(0).Lines.Count - 1 do if Progs2.Item(0).Lines[I] = 'M0' then Inc(M0);
        Check((Progs2.Count = 1) and (M0 = 3), 'G-code: arquivo unico com 3 trocas (M0)');
        CheckForMultiCNC(Progs2.Item(0).Lines, 'G-code unico');
        Dir := GetTempDir + 'mr_test_' + IntToStr(GetProcessID);
        Files := MRSavePrograms(Progs2, Dir, 'Placa exemplo');
        Check((Files.Count = 1) and FileExists(Files[0]) and (Pos('Placa_exemplo_completo.gcode', Files[0]) > 0), 'grava o arquivo');
        DeleteFile(Files[0]); RemoveDir(Dir);
        Files.Free;
      finally
        Progs2.Free;
      end;
      { nenhum percurso ligado }
      for I := 0 to P.ToolpathCount - 1 do P.Toolpaths[I].Enabled := False;
      Progs2 := nil;
      try
        try Progs2 := MRBuildPrograms(P, False); Check(False, 'sem percursos deveria falhar');
        except Check(True, 'sem percursos ligados recusa'); end;
      finally
        Progs2.Free;
      end;
    finally
      Progs.Free;
    end;
  finally
    Err.Free;
    P.Free;
  end;
end;

procedure TestSim;
var P: TMRProject; S: TMRStock; I: Integer; T: TMRToolpath; Px: TMRPixels; Err: TStringList;
  C, R: Integer;
begin
  P := TMRProject.Create; S := TMRStock.Create; Err := TStringList.Create;
  try
    MRLoadExample(P);
    MRGenerateAll(P, Err);
    Check(Err.Count = 0, 'simulacao: percursos gerados');
    S.Init(P.Material, 0.5);
    for I := 0 to P.ToolpathCount - 1 do
    begin
      T := P.Toolpaths[I];
      S.Apply(T.Moves, P.Tools[T.Tool]);
    end;
    C := Round(160 / 0.5); R := Round(70 / 0.5);
    Check(Near(S.Height(C, R), -6, 0.01), 'simulacao: fundo do bolsao a -6');
    C := Round(35 / 0.5); R := Round(35 / 0.5);
    Check(S.Height(C, R) <= -18, 'simulacao: furo atravessa');
    Check(Near(S.Height(2, 2), 0, 1e-6), 'simulacao: canto da chapa intocado');
    Check(S.RemovedVolume > 50000, Format('simulacao: volume removido %.0f mm3', [S.RemovedVolume]));
    Check(S.BelowBase > 0, 'simulacao: recorte passa da base (0,5 mm na base de sacrificio)');
    Px := S.Render(200, 140, 0);
    Check(Length(Px) = 200 * 140, 'simulacao: imagem');
  finally
    Err.Free; S.Free; P.Free;
  end;
end;

{ ---------------- V-Carve ---------------- }

function AddRect(P: TMRProject; X, Y, W, H: Double): Integer;
var S: TMRShape;
begin
  S := TMRShape.Create(skRect);
  S.X := X; S.Y := Y; S.W := W; S.H := H;
  Result := P.AddShape(S).Id;
end;

function NewVCarve(P: TMRProject; const Ids: array of Integer; Depth: Double): TMRToolpath;
var I: Integer;
begin
  Result := TMRToolpath.Create(tpVCarve);
  Result.Name := 'V-Carve teste';
  Result.Tool := 3;   { Fresa V 60 graus, 12 mm }
  Result.Depth := Depth;
  SetLength(Result.ShapeIds, Length(Ids));
  for I := 0 to High(Ids) do Result.ShapeIds[I] := Ids[I];
  P.AddToolpath(Result);
end;

{ nenhum ponto de corte passa da parede em V ideal (Z >= -dist / tan(A/2)) }
function NoGouge(const M: TMRMoves; const Region: TLPPaths; TanH, Tol: Double): Boolean;
var I: Integer; D: Double;
begin
  Result := True;
  for I := 0 to High(M) do
  begin
    if M[I].Rapid or (M[I].Z >= -1e-9) then Continue;
    if not MRInside(Region, M[I].X, M[I].Y) then Exit(False);
    D := DistToPaths(Region, M[I].X, M[I].Y);
    if M[I].Z < -(D / TanH) - Tol then Exit(False);
  end;
end;

procedure TestVCarve;
var P, Q: TMRProject; T, C: TMRToolpath; Err: TStringList; S: TMRStock; TanH, Cut1, Cut2, R: Double;
  Id, Id2: Integer; Region: TLPPaths; Progs: TMRPrograms; I: Integer; Circ: TMRShape;
begin
  TanH := Tan(DegToRad(30));
  P := TMRProject.Create; Err := TStringList.Create; S := TMRStock.Create;
  try
    P.Material.Width := 200; P.Material.Height := 100; P.Material.Thickness := 18;
    { retangulo de largura L = 10: fundo no eixo medial = (L/2) / tan(A/2) }
    Id := AddRect(P, 100, 50, 60, 10);
    T := NewVCarve(P, [Id], 10);
    MRGenerate(P, T);
    Check(Near(MinZ(T.Moves), -5 / TanH, 0.2), Format('V-Carve: eixo medial a %.3f (esperado %.3f)',
      [MinZ(T.Moves), -5 / TanH]));
    Region := MRRegion(MRToolpathPaths(P, T, True), True);
    Check(NoGouge(T.Moves, Region, TanH, 0.02), 'V-Carve: nenhum ponto passa da parede em V');
    Check(T.Warnings = '', 'V-Carve: sem fundo plano nao avisa');
    S.Init(P.Material, 0.1);
    S.Apply(T.Moves, P.Tools[T.Tool]);
    Check(Near(S.Height(1000, 500), -5 / TanH, 0.3), Format('V-Carve: simulacao no eixo %.2f', [S.Height(1000, 500)]));
    Check(Near(S.Height(1000, 470), -2 / TanH, 0.2), Format('V-Carve: parede a 2 mm da borda %.2f', [S.Height(1000, 470)]));
    Check(Near(S.Height(1000, 440), 0, 1e-6), 'V-Carve: fora do vetor intocado');
    { profundidade limitada: fundo plano }
    P.DeleteToolpath(0);
    P.DeleteShape(Id);
    Id := AddRect(P, 100, 50, 60, 20);
    T := NewVCarve(P, [Id], 3);
    MRGenerate(P, T);
    Check(Near(MinZ(T.Moves), -3, 1e-6), 'V-Carve: fundo plano na profundidade maxima');
    Check(T.Warnings <> '', 'V-Carve: avisa que a V limpa o fundo plano');
    Region := MRRegion(MRToolpathPaths(P, T, True), True);
    Check(NoGouge(T.Moves, Region, TanH, 0.02), 'V-Carve plano: paredes sem invadir');
    S.Init(P.Material, 0.1);
    S.Apply(T.Moves, P.Tools[T.Tool]);
    Check(Near(S.Height(1000, 500), -3, 0.1), Format('V-Carve plano: fundo %.3f', [S.Height(1000, 500)]));
    Check(Near(S.Height(1000, 410), -1 / TanH, 0.15), 'V-Carve plano: parede a 1 mm');
    MRMovesLength(T.Moves, Cut1, R);
    { limpeza com fresa reta ligada }
    C := TMRToolpath.Create(tpPocket);
    C.Name := 'Limpeza'; C.Tool := 1; C.Depth := 3; C.VCarveOf := T.Id;
    SetLength(C.ShapeIds, 1); C.ShapeIds[0] := Id;
    P.AddToolpath(C);
    T.Dirty := True;
    Check(MRGenerateAll(P, Err) = 0, 'V-Carve + limpeza: gerados ' + Err.Text);
    Check(Near(MinZ(C.Moves), -3, 1e-6), 'limpeza: na profundidade do fundo plano');
    Check(NoGouge(C.Moves, Region, TanH, 0.01), 'limpeza: nao invade a parede em V');
    MRMovesLength(T.Moves, Cut2, R);
    Check(Cut2 < Cut1 * 0.6, Format('V-Carve com limpeza corta menos com a V (%.0f < %.0f mm)', [Cut2, Cut1]));
    S.Init(P.Material, 0.1);
    S.Apply(C.Moves, P.Tools[C.Tool]);
    S.Apply(T.Moves, P.Tools[T.Tool]);
    Check(Near(S.Height(1000, 500), -3, 0.06) and Near(S.Height(750, 500), -3, 0.1),
      Format('limpeza + V: fundo plano inteiro (%.3f %.3f)', [S.Height(1000, 500), S.Height(750, 500)]));
    { G-code: os dois programas validos no contrato e no MultiCNC }
    Progs := MRBuildPrograms(P, False);
    try
      Check(Progs.Count = 2, 'V-Carve: dois programas (reta e V)');
      for I := 0 to Progs.Count - 1 do
      begin
        Err.Clear;
        Check(SuiteCheckGCode(Progs.Item(I).Lines, Err), 'V-Carve: contrato ' + Progs.Item(I).Suffix);
        CheckForMultiCNC(Progs.Item(I).Lines, 'V-Carve G-code ' + Progs.Item(I).Suffix);
      end;
    finally
      Progs.Free;
    end;
    { JSON guarda o tipo e a ligacao }
    Q := TMRProject.Create;
    try
      Q.FromJSON(P.ToJSON);
      Check((Q.ToolpathCount = 2) and (Q.Toolpaths[0].Kind = tpVCarve) and
        (Q.Toolpaths[1].VCarveOf = Q.Toolpaths[0].Id), 'V-Carve: JSON ida e volta');
    finally
      Q.Free;
    end;
    { limpeza orfa e V-Carve com fresa reta sao recusados }
    P.DeleteToolpath(0);
    Err.Clear;
    Check(not MRValidateToolpath(P, P.Toolpaths[0], Err), 'limpeza sem V-Carve recusada');
    T := NewVCarve(P, [Id], 3);
    T.Tool := 0;
    Err.Clear;
    Check(not MRValidateToolpath(P, T, Err), 'V-Carve com fresa reta recusado');
    { anel (letra O): furo respeitado, fundo no meio do anel }
    P.DeleteToolpath(1); P.DeleteToolpath(0);
    Circ := TMRShape.Create(skCircle); Circ.X := 50; Circ.Y := 50; Circ.Radius := 20;
    Id := P.AddShape(Circ).Id;
    Circ := TMRShape.Create(skCircle); Circ.X := 50; Circ.Y := 50; Circ.Radius := 10;
    Id2 := P.AddShape(Circ).Id;
    T := NewVCarve(P, [Id, Id2], 10);
    MRGenerate(P, T);
    Region := MRRegion(MRToolpathPaths(P, T, True), True);
    Check(Near(MinZ(T.Moves), -5 / TanH, 0.2), 'V-Carve anel: fundo no meio');
    Check(NoGouge(T.Moves, Region, TanH, 0.02), 'V-Carve anel: furo e borda respeitados');
  finally
    S.Free; Err.Free; P.Free;
  end;
end;

{ ---------------- importacao ---------------- }

function DXF(const Body: string; Units: Integer): string;
begin
  Result := '0'#10'SECTION'#10'2'#10'HEADER'#10'9'#10'$INSUNITS'#10'70'#10 + IntToStr(Units) + #10 +
    '0'#10'ENDSEC'#10'0'#10'SECTION'#10'2'#10'ENTITIES'#10 + Body + '0'#10'ENDSEC'#10'0'#10'EOF'#10;
end;

function DLine(X1, Y1, X2, Y2: Double): string;
begin
  Result := Format('0'#10'LINE'#10'8'#10'0'#10'10'#10'%g'#10'20'#10'%g'#10'30'#10'0'#10'11'#10'%g'#10'21'#10'%g'#10'31'#10'0'#10,
    [X1, Y1, X2, Y2], InvariantFS);
end;

function ClosedCount(const R: TMRImportResult): Integer;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(R.Closed) do if R.Closed[I] then Inc(Result);
end;

procedure TestImport;
var R: TMRImportResult; Body, SVG, Msg: string; I, NCirc: Integer; A: Double; B: TLPRect;
  P: TMRProject; Ids: TMRIdArray; T: TMRToolpath; S: TMRShape;
begin
  { quatro LINE soltas (uma invertida) viram um quadrado fechado }
  Body := DLine(0, 0, 50, 0) + DLine(50, 50, 50, 0) + DLine(50, 50, 0, 50) + DLine(0, 50, 0, 0) +
    '0'#10'CIRCLE'#10'10'#10'100'#10'20'#10'100'#10'40'#10'10'#10 +
    { LWPOLYLINE com dois arcos de bulge 1: circulo de diametro 20 }
    '0'#10'LWPOLYLINE'#10'90'#10'2'#10'70'#10'1'#10'10'#10'200'#10'20'#10'0'#10'42'#10'1'#10 +
    '10'#10'220'#10'20'#10'0'#10'42'#10'1'#10 +
    '0'#10'ARC'#10'10'#10'0'#10'20'#10'200'#10'40'#10'10'#10'50'#10'0'#10'51'#10'90'#10 +
    { POLYLINE antiga: o ponto ficticio do cabecalho nao entra }
    '0'#10'POLYLINE'#10'66'#10'1'#10'10'#10'0'#10'20'#10'0'#10'30'#10'0'#10'70'#10'1'#10 +
    '0'#10'VERTEX'#10'10'#10'300'#10'20'#10'10'#10'70'#10'0'#10 +
    '0'#10'VERTEX'#10'10'#10'310'#10'20'#10'10'#10 +
    '0'#10'VERTEX'#10'10'#10'310'#10'20'#10'20'#10 +
    '0'#10'SEQEND'#10 +
    '0'#10'TEXT'#10'1'#10'ola'#10;
  R := MRImportDXFText(DXF(Body, 4));
  Check(Length(R.Paths) = 5, Format('DXF: 5 caminhos (%d)', [Length(R.Paths)]));
  Check(ClosedCount(R) = 4, 'DXF: quadrado emendado, circulo, bulge e POLYLINE fechados; arco aberto');
  NCirc := 0;
  for I := 0 to High(R.Paths) do
  begin
    A := Abs(LPSignedArea(R.Paths[I]));
    if R.Closed[I] and Near(A, 2500, 1e-6) then Inc(NCirc, 100);
    if R.Closed[I] and Near(A, Pi * 100, 0.5) then Inc(NCirc);
    if R.Closed[I] and Near(A, 50, 1e-6) then
    begin
      Inc(NCirc, 1000);
      B := LPPathsBounds(R.Paths);
      Check(LPPathsBounds(Copy(R.Paths, I, 1)).MinX >= 300 - 1e-9, 'DXF: POLYLINE sem o ponto (0,0) do cabecalho');
    end;
  end;
  Check(NCirc = 1102, Format('DXF: areas do quadrado, dos 2 circulos e da POLYLINE (%d)', [NCirc]));
  Check(Pos('texto', R.Warnings) > 0, 'DXF: texto avisado');
  Check(R.Units = 'mm', 'DXF: unidade mm');
  { polegadas }
  R := MRImportDXFText(DXF(DLine(0, 0, 1, 0), 1));
  Check((Length(R.Paths) = 1) and Near(LPPathLength(R.Paths[0]), 25.4, 1e-9), 'DXF: polegada vira 25,4 mm');
  { SPLINE cubica presa: comeca e termina nos pontos de controle extremos }
  Body := '0'#10'SPLINE'#10'70'#10'8'#10'71'#10'3'#10'72'#10'8'#10'73'#10'4'#10 +
    '40'#10'0'#10'40'#10'0'#10'40'#10'0'#10'40'#10'0'#10'40'#10'1'#10'40'#10'1'#10'40'#10'1'#10'40'#10'1'#10 +
    '10'#10'0'#10'20'#10'0'#10'10'#10'10'#10'20'#10'20'#10'10'#10'30'#10'20'#10'20'#10'10'#10'40'#10'20'#10'0'#10;
  R := MRImportDXFText(DXF(Body, 4));
  Check((Length(R.Paths) = 1) and Near(R.Paths[0][0].X, 0, 1e-9) and
    Near(R.Paths[0][High(R.Paths[0])].X, 40, 1e-9) and Near(LPPathsBounds(R.Paths).MaxY, 15, 0.01),
    'DXF: SPLINE avaliada (pontas e altura maxima 15)');

  { SVG: viewBox em mm, Y para baixo vira Y para cima }
  SVG := '<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg" width="100mm" height="50mm" viewBox="0 0 100 50">' +
    '<rect x="10" y="10" width="20" height="10"/>' +
    '<path d="M50,10 L70,10 70,30z"/>' +
    '<g transform="translate(10 0)"><circle cx="70" cy="25" r="5"/></g>' +
    '<path d="m 0 45 a 10 10 0 0 1 20 0"/>' +
    '<rect x="1" y="1" width="8" height="4" rx="1" style="display:none"/>' +
    '<text x="1" y="1">oi</text></svg>';
  R := MRImportSVGText(SVG);
  Check(Length(R.Paths) = 4, Format('SVG: 4 caminhos (%d)', [Length(R.Paths)]));
  Check(ClosedCount(R) = 3, 'SVG: rect, triangulo e circulo fechados; arco aberto');
  B := LPPathsBounds(Copy(R.Paths, 0, 1));
  Check(Near(B.MinX, 10, 1e-6) and Near(B.MinY, 30, 1e-6) and Near(B.MaxY, 40, 1e-6), 'SVG: rect com Y invertido');
  Check(Near(Abs(LPSignedArea(R.Paths[1])), 200, 1e-6), 'SVG: triangulo do path (comandos implicitos e z)');
  B := LPPathsBounds(Copy(R.Paths, 2, 1));
  Check(Near((B.MinX + B.MaxX) / 2, 80, 0.01) and Near(Abs(LPSignedArea(R.Paths[2])), Pi * 25, 0.4),
    Format('SVG: circulo com translate do grupo (cx %.3f area %.3f)', [(B.MinX + B.MaxX) / 2, Abs(LPSignedArea(R.Paths[2]))]));
  B := LPPathsBounds(Copy(R.Paths, 3, 1));
  Check(Near(B.MaxY, 15, 0.02) and Near(B.MinY, 5, 1e-6), 'SVG: arco relativo (meia volta de raio 10)');
  Check(Pos('texto', R.Warnings) > 0, 'SVG: texto avisado');
  R := MRImportSVGText('<svg xmlns="http://www.w3.org/2000/svg" width="96px" height="96px"><path d="M0 0H96"/></svg>');
  Check((Length(R.Paths) = 1) and Near(LPPathLength(R.Paths[0]), 25.4, 1e-6), 'SVG: 96 px = 25,4 mm');

  { no projeto: cabe e fica; V-Carve no contorno importado }
  P := TMRProject.Create;
  try
    R := MRImportSVGText(SVG);
    Ids := MRAddImportToProject(P, R, 'logo', Msg);
    Check((Length(Ids) = 4) and (P.ShapeCount = 4), 'importar: 4 formas no projeto');
    S := P.ShapeById(Ids[0]);
    Check((S.Kind = skPolyline) and S.Closed and Near(S.Bounds.MinX, 10, 1e-6), 'importar: polilinha fechada no lugar');
    Check(not P.ShapeById(Ids[3]).IsClosed, 'importar: arco continua aberto');
    T := NewVCarve(P, [Ids[1]], 5);
    MRGenerate(P, T);
    Check(Length(T.Moves) > 0, 'importar: V-Carve no triangulo importado');
    P.Clear;
    P.Material.Width := 40; P.Material.Height := 40;
    Ids := MRAddImportToProject(P, MRImportDXFText(DXF(DLine(-500, 0, 500, 0), 4)), 'x', Msg);
    Check(Near(P.ShapeById(Ids[0]).Bounds.MinX, -480, 1e-6) and (Pos('maior que o material', Msg) > 0),
      'importar: fora do material centraliza e avisa');
    { tpRelief: exige percurso calculado }
    T := TMRToolpath.Create(tpRelief);
    T.Name := 'Relevo'; T.Tool := 0; T.Depth := 5;
    P.AddToolpath(T);
    Msg := '';
    try MRGenerate(P, T); except on E: Exception do Msg := E.Message; end;
    Check(Msg <> '', 'tpRelief vazio/desatualizado pede para recalcular');
  finally
    P.Free;
  end;
end;

begin
  Passed := 0; Failed := 0;
  TestClip;
  TestDatum;
  TestShapes;
  TestJSON;
  TestLevels;
  TestProfile;
  TestPocket;
  TestDrillEngrave;
  TestGCode;
  TestSim;
  TestVCarve;
  TestImport;
  if Failed = 0 then
    Writeln(Format('PASS: %d checks (Clipper, zero virtual, formas, JSON, perfil, pontes, bolsao, furacao, gravacao, G-code, simulacao, V-Carve, DXF/SVG)', [Passed]))
  else
  begin
    Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed]));
    Halt(1);
  end;
end.
