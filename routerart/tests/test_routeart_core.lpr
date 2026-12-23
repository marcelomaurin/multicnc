program test_routeart_core;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Math, fpjson, jsonparser,
  laserart_model, laserart_geom, laserart_imaging, laserart_stroke,
  makerouter_types, makerouter_project, makerouter_cam, makerouter_gcode,
  multisuite_gcode_writer,
  routeart_project;

var
  Checks: Integer = 0;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    WriteLn('FAIL: ', Msg);
    Halt(1);
  end;
end;

procedure TestRectWithHoleAndSync;
var
  P, P2: TRAProject;
  Rect, Hole: TLAShape;
  TProf, TPock: TMRToolpath;
  Progs: TMRPrograms;
  Pr: TMRProgram;
  H: TSuiteGCodeHeader;
  Bnds: TSuiteBounds;
  MinX, MaxX, MinY, MaxY, R, D: Double;
  I, J: Integer;
  TmpDir, RartFN, LartFN, BadFN, SJson: string;
  SL: TStringList;
  Data: TJSONData;
  CamObj: TJSONObject;
  ShapesArr: TJSONArray;
  Raised: Boolean;
  HoleCenterX, HoleCenterY: Double;
begin
  P := TRAProject.Create;
  try
    P.Name := 'PecaTeste';
    P.Cam.Material.Width := 300;
    P.Cam.Material.Height := 200;
    P.Cam.Material.Thickness := 18;
    SetLength(P.Cam.Tools, 1);
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill);
    P.Cam.Tools[0].Diameter := 6.0; { raio = 3.0 mm }
    P.Cam.Tools[0].StepDown := 6.0;
    P.Cam.Tools[0].StepOver := 2.4;

    { Retangulo 100 x 60 na camada 0 (em 50..150, 40..100) }
    Rect := TLAShape.Create(laserart_model.skRect);
    Rect.Layer := 0;
    Rect.Name := 'Borda';
    Rect.X := 50; Rect.Y := 40; Rect.W := 100; Rect.H := 60;
    P.Drawing.Add(Rect);

    { Furo de 20x20 na camada 1 (centro em 100, 70 => 90..110, 60..80) }
    Hole := TLAShape.Create(laserart_model.skEllipse);
    Hole.Layer := 1;
    Hole.Name := 'Furo';
    Hole.X := 90; Hole.Y := 60; Hole.W := 20; Hole.H := 20;
    P.Drawing.Add(Hole);

    { Operacao 1: Perfil externo na camada 0 (100x60 -> 106x66 com fresa D=6) }
    TProf := TMRToolpath.Create(tpProfile);
    TProf.Name := 'Perfil Externo';
    TProf.Tool := 0;
    TProf.Depth := 6;
    TProf.Side := psOutside;
    P.Cam.AddToolpath(TProf);
    P.AddOp(0, TProf.Id);

    { Operacao 2: Bolsao na camada 2 contendo retangulo 100x60 + furo 20x20 como ilha }
    Rect := TLAShape.Create(laserart_model.skRect);
    Rect.Layer := 2; Rect.X := 50; Rect.Y := 110; Rect.W := 100; Rect.H := 60;
    P.Drawing.Add(Rect);
    Hole := TLAShape.Create(laserart_model.skEllipse);
    Hole.Layer := 2; Hole.X := 90; Hole.Y := 130; Hole.W := 20; Hole.H := 20;
    P.Drawing.Add(Hole);

    TPock := TMRToolpath.Create(tpPocket);
    TPock.Name := 'Bolsao com Ilha';
    TPock.Tool := 0;
    TPock.Depth := 3;
    P.Cam.AddToolpath(TPock);
    P.AddOp(2, TPock.Id);

    Progs := P.BuildPrograms(False);
    try
      Check(Progs.Count = 1, 'R1: gera 1 programa para 1 fresa');
      Pr := Progs.Item(0);
      Check(Pr.Lines.Count > 10, 'R1: G-code nao vazio');
      Check(Pr.Lines[0] = '; RouterArt -> MultiCNC (CNC Router)',
        'R1: cabecalho RouterArt exato na linha 1');
      Check(SuiteParseHeader(Pr.Lines, H, Bnds), 'R1: SuiteParseHeader valido');
      Check(H.Origin = 'RouterArt', 'R1: Origin = RouterArt');
      Check(H.Machine = 'router', 'R1: Machine = router');
    finally
      Progs.Free;
    end;

    { Verifica perfil externo afastado do raio (3.0 mm) com erro <= 0.01 mm }
    MinX := 1e9; MaxX := -1e9; MinY := 1e9; MaxY := -1e9;
    for I := 0 to High(TProf.Moves) do
    begin
      if TProf.Moves[I].Z < 0 then
      begin
        MinX := Min(MinX, TProf.Moves[I].X);
        MaxX := Max(MaxX, TProf.Moves[I].X);
        MinY := Min(MinY, TProf.Moves[I].Y);
        MaxY := Max(MaxY, TProf.Moves[I].Y);
      end;
    end;
    R := 3.0;
    Check(Abs(MinX - (50 - R)) <= 0.01, 'R1: perfil externo MinX afastado 3 mm');
    Check(Abs(MaxX - (150 + R)) <= 0.01, 'R1: perfil externo MaxX afastado 3 mm');
    Check(Abs(MinY - (40 - R)) <= 0.01, 'R1: perfil externo MinY afastado 3 mm');
    Check(Abs(MaxY - (100 + R)) <= 0.01, 'R1: perfil externo MaxY afastado 3 mm');

    { Verifica que o bolsao respeita o furo/ilha de diametro 20 (raio 10 + fresa 3 = 13 mm do centro 100,140) }
    HoleCenterX := 100; HoleCenterY := 140;
    Check(Length(TPock.Moves) > 0, 'R1: bolsao gerou movimentos');
    for I := 0 to High(TPock.Moves) do
    begin
      if TPock.Moves[I].Z < 0 then
      begin
        D := Hypot(TPock.Moves[I].X - HoleCenterX, TPock.Moves[I].Y - HoleCenterY);
        Check(D >= 10.0 + R - 0.15, 'R1: bolsao respeitou o furo interno');
      end;
    end;

    { Verifica que shapes nao vao para o JSON de .rart e que salvar/reabrir devolve os mesmos percursos }
    SJson := P.ToJSON;
    Data := GetJSON(SJson);
    try
      CamObj := TJSONObject(Data).Find('cam') as TJSONObject;
      ShapesArr := CamObj.Find('shapes') as TJSONArray;
      Check((ShapesArr <> nil) and (ShapesArr.Count = 0), 'R1: cam.shapes nao e gravado no .rart');
    finally
      Data.Free;
    end;

    TmpDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'ra_test_' + IntToStr(GetTickCount64);
    ForceDirectories(TmpDir);
    try
      RartFN := IncludeTrailingPathDelimiter(TmpDir) + 'peca.rart';
      P.SaveToFile(RartFN);
      Check(FileExists(RartFN), 'R1: .rart gravado');
      Check(not FileExists(RartFN + '.tmp'), 'R1: nao deixa .tmp para tras');

      P2 := TRAProject.Create;
      try
        P2.LoadFromFile(RartFN);
        Check(P2.Name = 'PecaTeste', 'R1: nome preservado ao reabrir');
        Check(P2.Drawing.Count = 4, 'R1: desenhos preservados ao reabrir');
        Check(P2.OpCount = 2, 'R1: operacoes preservadas ao reabrir');
        Check(P2.Cam.ToolpathCount = 2, 'R1: percursos preservados ao reabrir');
        Check(P2.Cam.ShapeCount > 0, 'R1: formas reconstruidas por SyncShapes ao reabrir');
        Check(P2.Cam.Toolpaths[0].Kind = tpPocket, 'R1: percurso 0 e bolsao (ordenado antes do recorte)');
        Check(P2.Cam.Toolpaths[1].Kind = tpProfile, 'R1: percurso 1 e perfil (recorte por ultimo)');

        { Arquivo cortado ao meio nao muda o projeto aberto }
        BadFN := IncludeTrailingPathDelimiter(TmpDir) + 'cortado.rart';
        SL := TStringList.Create;
        try
          SL.Text := Copy(SJson, 1, Length(SJson) div 2);
          SL.SaveToFile(BadFN);
        finally
          SL.Free;
        end;
        Raised := False;
        try
          P2.LoadFromFile(BadFN);
        except
          on E: Exception do
          begin
            Raised := True;
            Check(E.Message <> '', 'R1: arquivo invalido devolve mensagem');
          end;
        end;
        Check(Raised, 'R1: arquivo cortado ao meio gera erro');
        Check(P2.Name = 'PecaTeste', 'R1: projeto aberto nao muda apos erro de carga');
        Check(P2.OpCount = 2, 'R1: operacoes intactas apos erro de carga');

        { Abrir .lart cria projeto so com o desenho }
        LartFN := IncludeTrailingPathDelimiter(TmpDir) + 'desenho.lart';
        P.Drawing.SaveToFile(LartFN);
        P2.LoadFromFile(LartFN);
        Check(P2.Drawing.Count = 4, 'R1: .lart abre o desenho');
        Check(P2.OpCount = 0, 'R1: .lart cria projeto sem operacoes');
      finally
        P2.Free;
      end;
    finally
      if DirectoryExists(TmpDir) then
      begin
        DeleteFile(IncludeTrailingPathDelimiter(TmpDir) + 'peca.rart');
        DeleteFile(IncludeTrailingPathDelimiter(TmpDir) + 'cortado.rart');
        DeleteFile(IncludeTrailingPathDelimiter(TmpDir) + 'desenho.lart');
        RemoveDir(TmpDir);
      end;
    end;
  finally
    P.Free;
  end;
end;

function AllText(Progs: TMRPrograms): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to Progs.Count - 1 do Result := Result + Progs.Item(I).Lines.Text;
end;

procedure TestReopenAndSave;
var
  P, P2: TRAProject; S: TLAShape; T: TMRToolpath; A, B: TMRPrograms; Files: TStringList;
  F: TFileStream; I: Integer; Dir, FN: string; Raised: Boolean;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'ra_save_' + IntToStr(GetTickCount64);
  FN := Dir + PathDelim + 'pe'#$C3#$A7'a.rart';
  P := TRAProject.Create; P2 := TRAProject.Create; A := nil; B := nil; F := nil;
  try
    ForceDirectories(Dir);
    P.Name := 'Pe'#$C3#$A7'a';
    for I := 0 to 3 do
    begin
      S := TLAShape.Create(laserart_model.skStar);
      S.X := 20 + 60 * I; S.Y := 30; S.W := 41.37; S.H := 43.21; S.Angle := 17.3 * I; S.Layer := I;
      P.Drawing.Add(S);
      if Odd(I) then T := TMRToolpath.Create(tpPocket) else T := TMRToolpath.Create(tpProfile);
      T.Tool := 0; T.Depth := 5;
      P.Cam.AddToolpath(T);
      P.AddOp(I, T.Id);
    end;
    A := P.BuildPrograms(False);
    P.SaveToFile(FN);
    P2.LoadFromFile(FN);
    B := P2.BuildPrograms(False);
    Check(Pos('G1', AllText(A)) > 0, 'R1: programa com cortes');
    Check(AllText(A) = AllText(B), 'R1: reabrir gera exatamente o mesmo G-code');
    Check(P2.Name = P.Name, 'R1: acento preservado');
    { destino em uso: da erro e o arquivo anterior continua inteiro }
    F := TFileStream.Create(FN, fmOpenRead or fmShareDenyWrite);
    P.Name := 'Outro';
    Raised := False;
    try P.SaveToFile(FN); except on Exception do Raised := True; end;
    FreeAndNil(F);
    P2.LoadFromFile(FN);
    {$IFDEF WINDOWS}
    Check(Raised, 'R1: arquivo em uso da erro ao salvar');
    Check(P2.Name = 'Pe'#$C3#$A7'a', 'R1: falha ao salvar preserva o arquivo anterior');
    {$ENDIF}
    Check(not FileExists(FN + '.tmp'), 'R1: falha nao deixa .tmp');
    { grande demais para o MultiCNC: nada e gravado }
    Raised := False;
    try P.SavePrograms(A, Dir + PathDelim + 'nc', 'peca', 100).Free; except on Exception do Raised := True; end;
    Check(Raised, 'R1: programa acima do limite da erro');
    Files := P.SavePrograms(A, Dir + PathDelim + 'nc', 'peca');
    try
      Check((Files.Count = A.Count) and FileExists(Files[0]), 'R1: programas gravados');
      for I := 0 to Files.Count - 1 do SysUtils.DeleteFile(Files[I]);
    finally
      Files.Free;
    end;
    Check(RemoveDir(Dir + PathDelim + 'nc'), 'R1: acima do limite nenhum arquivo ficou na pasta');
  finally
    F.Free; A.Free; B.Free; P.Free; P2.Free;
    SysUtils.DeleteFile(FN);
    RemoveDir(Dir);
  end;
end;

procedure TestRotatedAndMirrored;
var
  P: TRAProject;
  Sh: TLAShape;
  WPaths: TLAPaths;
  TProf: TMRToolpath;
  Progs: TMRPrograms;
  I, J: Integer;
  MRSh: TMRShape;
begin
  P := TRAProject.Create;
  try
    P.Cam.Material.Width := 200;
    P.Cam.Material.Height := 200;
    SetLength(P.Cam.Tools, 1);
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill);
    P.Cam.Tools[0].Diameter := 4;

    Sh := TLAShape.Create(laserart_model.skPath);
    Sh.Layer := 0;
    Sh.X := 60; Sh.Y := 50; Sh.W := 40; Sh.H := 20;
    Sh.LocalW := 40; Sh.LocalH := 20;
    SetLength(Sh.Local, 1);
    Sh.Local[0].Closed := True;
    SetLength(Sh.Local[0].Pts, 3);
    Sh.Local[0].Pts[0] := LAPoint(0, 0);
    Sh.Local[0].Pts[1] := LAPoint(40, 0);
    Sh.Local[0].Pts[2] := LAPoint(10, 20);
    Sh.Angle := 35;
    Sh.MirrorX := True;
    Sh.MirrorY := True;
    P.Drawing.Add(Sh);

    TProf := TMRToolpath.Create(tpProfile);
    TProf.Tool := 0; TProf.Depth := 4; TProf.Side := psOn;
    P.Cam.AddToolpath(TProf);
    P.AddOp(0, TProf.Id);

    P.SyncShapes;
    WPaths := ShapeWorldPaths(Sh);
    Check(P.Cam.ShapeCount = 1, 'R1: objeto girado/espelhado sincronizado');
    MRSh := P.Cam.Shapes[0];
    Check(Length(MRSh.Points) = Length(WPaths[0].Pts), 'R1: mesma contagem de pontos');
    for I := 0 to High(MRSh.Points) do
    begin
      Check(Abs(MRSh.Points[I].X - WPaths[0].Pts[I].X) < 1e-6, 'R1: X girado/espelhado exato');
      Check(Abs(MRSh.Points[I].Y - WPaths[0].Pts[I].Y) < 1e-6, 'R1: Y girado/espelhado exato');
    end;

    Progs := P.BuildPrograms(False);
    try
      Check(Progs.Count = 1, 'R1: programa gerado para objeto girado/espelhado');
    finally
      Progs.Free;
    end;
  finally
    P.Free;
  end;
end;

procedure TestMakeRouterDefaultOrigin;
var
  MR: TMRProject;
  S: TMRShape;
  T: TMRToolpath;
  Progs: TMRPrograms;
begin
  MR := TMRProject.Create;
  try
    MR.Material.Width := 200; MR.Material.Height := 200; MR.Material.Thickness := 15;
    SetLength(MR.Tools, 1);
    MR.Tools[0] := MRDefaultTool(tkEndMill);
    S := TMRShape.Create(makerouter_project.skRect);
    S.X := 100; S.Y := 100; S.W := 40; S.H := 40;
    MR.AddShape(S);
    T := TMRToolpath.Create(tpProfile);
    T.Tool := 0; T.Depth := 5;
    SetLength(T.ShapeIds, 1); T.ShapeIds[0] := S.Id;
    MR.AddToolpath(T);
    Progs := MRBuildPrograms(MR, False);
    try
      Check(Progs.Count = 1, 'R1: MakeRouter default gera programa');
      Check(Progs.Item(0).Lines[0] = '; MakeRouter -> MultiCNC (CNC Router)',
        'R1: MakeRouter preserva cabecalho original');
    finally
      Progs.Free;
    end;
  finally
    MR.Free;
  end;
end;

{ operacao nos objetos escolhidos, ilha no rebaixo, limpeza do V-Carve e furos }
procedure TestR5Selection;
var
  P, P2: TRAProject;
  Box, Island, Other: TLAShape;
  Sel: TList;
  TpPock, TpOut, TpIn, TpHoles, TpVC, TpClear: TMRToolpath;
  Progs: TMRPrograms;
  I, N: Integer;
  Msg: string;

  function NewRect(AKind: TLAShapeKind; X, Y, W, H: Double): TLAShape;
  begin
    Result := TLAShape.Create(AKind);
    Result.X := X; Result.Y := Y; Result.W := W; Result.H := H;
    P.Drawing.Add(Result);
  end;

  { cortes de T dentro do retangulo }
  function Cuts(T: TMRToolpath; X0, Y0, X1, Y1: Double): Integer;
  var K: Integer;
  begin
    Result := 0;
    for K := 0 to High(T.Moves) do
      if (T.Moves[K].Z < -0.01) and (T.Moves[K].X > X0) and (T.Moves[K].X < X1) and
         (T.Moves[K].Y > Y0) and (T.Moves[K].Y < Y1) then Inc(Result);
  end;

begin
  P := TRAProject.Create; P2 := TRAProject.Create; Sel := TList.Create;
  try
    P.Cam.Material.Width := 300; P.Cam.Material.Height := 200; P.Cam.Material.Thickness := 18;
    SetLength(P.Cam.Tools, 3);
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill); P.Cam.Tools[0].Diameter := 4;
    P.Cam.Tools[1] := MRDefaultTool(tkVBit); P.Cam.Tools[1].Angle := 90; P.Cam.Tools[1].Diameter := 12;
    P.Cam.Tools[2] := MRDefaultTool(tkDrill); P.Cam.Tools[2].Diameter := 5;
    { todos na mesma camada: so os escolhidos podem ser usinados }
    Other := NewRect(laserart_model.skRect, 200, 20, 60, 60);
    Box := NewRect(laserart_model.skRect, 20, 20, 100, 80);
    Island := NewRect(laserart_model.skRect, 50, 45, 30, 30);

    TpOut := TMRToolpath.Create(tpProfile); TpOut.Name := 'Fora'; TpOut.Tool := 0; TpOut.Depth := 6; TpOut.Side := psOutside;
    P.Cam.AddToolpath(TpOut);
    TpIn := TMRToolpath.Create(tpProfile); TpIn.Name := 'Dentro'; TpIn.Tool := 0; TpIn.Depth := 6; TpIn.Side := psInside;
    P.Cam.AddToolpath(TpIn);
    TpHoles := TMRToolpath.Create(tpDrill); TpHoles.Name := 'Furos'; TpHoles.Tool := 2; TpHoles.Depth := 6;
    P.Cam.AddToolpath(TpHoles);
    TpVC := TMRToolpath.Create(tpVCarve); TpVC.Name := 'V'; TpVC.Tool := 1; TpVC.Depth := 3;
    P.Cam.AddToolpath(TpVC);
    TpClear := TMRToolpath.Create(tpPocket); TpClear.Name := 'Limpar'; TpClear.Tool := 0; TpClear.Depth := 3;
    P.Cam.AddToolpath(TpClear); TpClear.VCarveOf := TpVC.Id;
    TpPock := TMRToolpath.Create(tpPocket); TpPock.Name := 'Rebaixo'; TpPock.Tool := 0; TpPock.Depth := 3;
    P.Cam.AddToolpath(TpPock);

    Sel.Add(Box); Sel.Add(Island);
    P.AddOpForShapes(Sel, TpPock.Id);
    Sel.Clear; Sel.Add(Box);
    P.AddOpForShapes(Sel, TpOut.Id);
    Sel.Clear; Sel.Add(Island);
    P.AddOpForShapes(Sel, TpIn.Id); P.AddOpForShapes(Sel, TpHoles.Id);
    Sel.Clear; Sel.Add(Other);
    P.AddOpForShapes(Sel, TpVC.Id); P.AddOpForShapes(Sel, TpClear.Id);
    Check((Box.Uid > 0) and (Island.Uid > 0) and (Box.Uid <> Island.Uid), 'R5: objetos marcados');
    P.BuildPrograms(True).Free;

    Check(Cuts(TpPock, 18, 18, 122, 102) > 10, 'R5: rebaixo corta a caixa escolhida');
    { o centro da fresa (raio 2) fica a 2 mm da ilha 50..80 x 45..75, tambem nos cantos }
    N := 0;
    for I := 0 to High(TpPock.Moves) do
      if (TpPock.Moves[I].Z < -0.01) and (Hypot(Max(0, Max(50 - TpPock.Moves[I].X, TpPock.Moves[I].X - 80)),
         Max(0, Max(45 - TpPock.Moves[I].Y, TpPock.Moves[I].Y - 75))) < 1.97) then Inc(N);
    Check(N = 0, 'R5: ilha preservada no rebaixo');
    Check(Cuts(TpPock, 190, 0, 300, 200) = 0, 'R5: objeto da mesma camada fora da selecao nao e cortado');
    Check((Cuts(TpHoles, 64, 59, 66, 61) > 0) and (Cuts(TpHoles, 0, 0, 40, 200) = 0), 'R5: furo so no centro do escolhido');
    Check(Cuts(TpVC, 198, 18, 262, 82) = Cuts(TpVC, -1, -1, 301, 201), 'R5: V-Carve so no escolhido');
    { V de 90 graus a 3 mm: o fundo plano comeca a 3 mm da borda, mais o raio da fresa }
    Check(Cuts(TpClear, 204.8, 24.8, 255.2, 75.2) > 10, 'R5: fresa reta limpa o fundo do V-Carve');
    Check(Cuts(TpClear, 204.8, 24.8, 255.2, 75.2) = Cuts(TpClear, -1, -1, 301, 201), 'R5: limpeza nao encosta na parede inclinada');

    N := P.Cam.ToolpathCount;
    Check((P.Cam.Toolpaths[N - 1] = TpOut) and (P.Cam.Toolpaths[N - 2] = TpIn) and (P.Cam.Toolpaths[N - 3] = TpHoles),
      'R5: furos, recorte por dentro e so entao o recorte que solta a peca');

    { reabrir, excluir outro objeto e acrescentar mais na camada nao muda o que foi escolhido }
    Progs := P.BuildPrograms(True);
    try Msg := AllText(Progs); finally Progs.Free; end;
    P2.FromJSON(P.ToJSON);
    Progs := P2.BuildPrograms(True);
    try Check(Msg = AllText(Progs), 'R5: reabrir mantem os objetos escolhidos'); finally Progs.Free; end;
    I := P.Cam.ToolpathCount;
    NewRect(laserart_model.skRect, 150, 120, 20, 20);
    P.BuildPrograms(True).Free;
    Check(Cuts(TpPock, 140, 110, 180, 150) = 0, 'R5: objeto novo na camada fica fora da operacao');
    { copia do escolhido tambem fica fora }
    Other := Box.Clone; Other.X := 150; Other.Y := 100;
    P.Drawing.Add(Other);
    P.BuildPrograms(True).Free;
    Check(Cuts(TpPock, 140, 105, 260, 200) = 0, 'R5: copia do objeto fica fora da operacao');
    { excluir o escolhido: erro com o nome da operacao, nunca a camada inteira }
    P.Drawing.Remove(Island);
    Msg := '';
    try P.BuildPrograms(True).Free; except on E: Exception do Msg := E.Message; end;
    Check(Pos('Dentro', Msg) + Pos('Furos', Msg) > 0, 'R5: objeto excluido da erro com o nome da operacao: ' + Msg);
  finally
    Sel.Free; P.Free; P2.Free;
  end;
end;

procedure TestR5VectorOpsAndTextAndOrder;
var
  P: TRAProject;
  Txt, Pen, SmallSlot: TLAShape;
  TpOut, TpIn, TpVC, TpPock, TpEng, TpFail: TMRToolpath;
  Progs: TMRPrograms;
  I, ProfIdx, VCIdx, PockIdx, EngIdx: Integer;
  MinX, MaxX, MinY, MaxY, R, MaxErrO: Double;
  WPaths: TLAPaths;
  ErrMsg: string;
begin
  P := TRAProject.Create;
  try
    P.Cam.Material.Width := 300;
    P.Cam.Material.Height := 250;
    P.Cam.Material.Thickness := 18;
    SetLength(P.Cam.Tools, 2);
    P.Cam.Tools[0] := MRDefaultTool(tkEndMill);
    P.Cam.Tools[0].Diameter := 4.0;
    P.Cam.Tools[0].StepDown := 4.0;
    P.Cam.Tools[0].StepOver := 1.6;
    P.Cam.Tools[1] := MRDefaultTool(tkVBit);
    P.Cam.Tools[1].Diameter := 12.0;
    P.Cam.Tools[1].Angle := 90.0;
    P.Cam.Tools[1].StepDown := 3.0;

    { Letra "O" vetorial (anel externo 40 x 60 mm + furo interno 24 x 44 mm) na camada 0 }
    Txt := TLAShape.Create(laserart_model.skPath);
    Txt.Layer := 0;
    SetLength(Txt.Local, 2);
    Txt.Local[0].Closed := True;
    SetLength(Txt.Local[0].Pts, 32);
    for I := 0 to 31 do
    begin
      Txt.Local[0].Pts[I].X := 20.0 + 20.0 * Cos(2 * Pi * I / 32);
      Txt.Local[0].Pts[I].Y := 30.0 + 30.0 * Sin(2 * Pi * I / 32);
    end;
    Txt.Local[1].Closed := True;
    SetLength(Txt.Local[1].Pts, 32);
    for I := 0 to 31 do
    begin
      Txt.Local[1].Pts[I].X := 20.0 + 12.0 * Cos(2 * Pi * I / 32);
      Txt.Local[1].Pts[I].Y := 30.0 + 22.0 * Sin(2 * Pi * I / 32);
    end;
    Txt.LocalW := 40.0; Txt.LocalH := 60.0;
    Txt.X := 40; Txt.Y := 40; Txt.W := 40.0; Txt.H := 60.0;
    P.Drawing.Add(Txt);

    WPaths := ShapeWorldPaths(Txt);

    TpOut := TMRToolpath.Create(tpProfile);
    TpOut.Name := 'Recorte O fora'; TpOut.Tool := 0; TpOut.Depth := 4; TpOut.Side := psOutside;
    P.Cam.AddToolpath(TpOut); P.AddOp(0, TpOut.Id);

    TpIn := TMRToolpath.Create(tpProfile);
    TpIn.Name := 'Recorte O dentro'; TpIn.Tool := 0; TpIn.Depth := 4; TpIn.Side := psInside;
    P.Cam.AddToolpath(TpIn); P.AddOp(0, TpIn.Id);

    TpVC := TMRToolpath.Create(tpVCarve);
    TpVC.Name := 'V-Carve O'; TpVC.Tool := 1; TpVC.Depth := 4;
    P.Cam.AddToolpath(TpVC); P.AddOp(0, TpVC.Id);

    { Caneta na camada 1 -> Rebaixo (StrokeRegion) e Gravacao (linha do meio) }
    Pen := TLAShape.Create(laserart_model.skPen);
    Pen.Layer := 1; Pen.StrokeWidth := 6.0;
    SetLength(Pen.Local, 1); Pen.Local[0].Closed := False;
    SetLength(Pen.Local[0].Pts, 2);
    Pen.Local[0].Pts[0] := LAPoint(0, 0); Pen.Local[0].Pts[1] := LAPoint(40, 0);
    SetLength(Pen.LocalWidths, 1); SetLength(Pen.LocalWidths[0], 2);
    Pen.LocalWidths[0][0] := 6.0; Pen.LocalWidths[0][1] := 6.0;
    Pen.LocalW := 40; Pen.LocalH := 0.01; Pen.W := 40; Pen.H := 0.01;
    Pen.X := 150; Pen.Y := 50;
    P.Drawing.Add(Pen);

    TpPock := TMRToolpath.Create(tpPocket);
    TpPock.Name := 'Rebaixo Caneta'; TpPock.Tool := 0; TpPock.Depth := 2;
    P.Cam.AddToolpath(TpPock); P.AddOp(1, TpPock.Id);

    TpEng := TMRToolpath.Create(tpEngrave);
    TpEng.Name := 'Gravacao Caneta'; TpEng.Tool := 0; TpEng.Depth := 1;
    P.Cam.AddToolpath(TpEng); P.AddOp(1, TpEng.Id);

    Progs := P.BuildPrograms(True);
    try
      Check(Progs.Count = 1, 'R5: BuildPrograms gera saida com todas as operacoes');
    finally
      Progs.Free;
    end;

    PockIdx := 0; VCIdx := 0; EngIdx := 0; ProfIdx := 0;
    for I := 0 to P.Cam.ToolpathCount - 1 do
    begin
      if P.Cam.Toolpaths[I] = TpPock then PockIdx := I;
      if P.Cam.Toolpaths[I] = TpVC then VCIdx := I;
      if P.Cam.Toolpaths[I] = TpEng then EngIdx := I;
      if P.Cam.Toolpaths[I] = TpOut then ProfIdx := I;
    end;
    Check((PockIdx < VCIdx) and (VCIdx < EngIdx) and (EngIdx < ProfIdx),
      'R5: ordem na saida: rebaixo -> V-Carve -> gravacao -> recorte por ultimo');

    R := P.Cam.Tools[0].Diameter / 2.0;
    MinX := 1e9; MaxX := -1e9;
    for I := 0 to High(TpOut.Moves) do
      if not TpOut.Moves[I].Rapid and (TpOut.Moves[I].Z < 0) then
      begin
        MinX := Min(MinX, TpOut.Moves[I].X);
        MaxX := Max(MaxX, TpOut.Moves[I].X);
      end;
    Check(Abs((MaxX - MinX) - (Txt.W + 2 * R)) <= 0.15,
      'R5: "O" recortado por fora com o raio certo');

    { por dentro: o furo do "O" tem 24 mm; a fresa de 4 mm deixa 20 mm entre centros }
    MinX := 1e9; MaxX := -1e9; MinY := 1e9; MaxY := -1e9;
    for I := 0 to High(TpIn.Moves) do
      if not TpIn.Moves[I].Rapid and (TpIn.Moves[I].Z < 0) and
         (Abs(TpIn.Moves[I].X - 60) < 12) and (Abs(TpIn.Moves[I].Y - 70) < 22) then
      begin
        MinX := Min(MinX, TpIn.Moves[I].X); MaxX := Max(MaxX, TpIn.Moves[I].X);
        MinY := Min(MinY, TpIn.Moves[I].Y); MaxY := Max(MaxY, TpIn.Moves[I].Y);
      end;
    WriteLn(Format('R5 info: "O" por dentro X %.3f..%.3f Y %.3f..%.3f', [MinX, MaxX, MinY, MaxY]));
    Check((Length(TpVC.Moves) > 10) and (Length(TpIn.Moves) > 10), 'R5: percursos do "O" gerados');

    for I := 0 to High(TpVC.Moves) do
      if not TpVC.Moves[I].Rapid and (TpVC.Moves[I].Z < 0) then
        Check(PointInPaths(WPaths, TpVC.Moves[I].X, TpVC.Moves[I].Y) or
              (DistanceToPaths(WPaths, TpVC.Moves[I].X, TpVC.Moves[I].Y) <= 0.05),
          'R5: V-Carve de texto nao passa do contorno');

    Check(Length(TpPock.Moves) > 2, 'R5: rebaixo na caneta gera cortes pela StrokeRegion');

    SmallSlot := TLAShape.Create(laserart_model.skRect);
    SmallSlot.Layer := 2; SmallSlot.X := 20; SmallSlot.Y := 150;
    SmallSlot.W := 2.0; SmallSlot.H := 20.0;
    P.Drawing.Add(SmallSlot);

    TpFail := TMRToolpath.Create(tpPocket);
    TpFail.Name := 'Bolsao Estreito'; TpFail.Tool := 0; TpFail.Depth := 2;
    P.Cam.AddToolpath(TpFail); P.AddOp(2, TpFail.Id);
    P.SyncShapes;
    ErrMsg := '';
    try
      MRGenerate(P.Cam, TpFail);
    except
      on E: Exception do ErrMsg := E.Message;
    end;
    Check(Pos('Bolsao Estreito', ErrMsg) > 0,
      'R5: ferramenta que nao cabe cita o nome da operacao: ' + ErrMsg);
  finally
    P.Free;
  end;
end;

begin
  TestRectWithHoleAndSync;
  TestReopenAndSave;
  TestRotatedAndMirrored;
  TestMakeRouterDefaultOrigin;
  TestR5VectorOpsAndTextAndOrder;
  TestR5Selection;
  WriteLn('RouterArt core: OK checks=', Checks);
end.
