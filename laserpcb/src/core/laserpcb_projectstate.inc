{ Estado completo do trabalho em JSON (arquivo .lpcb): placa, arquivos
  importados (conteudo original embutido), circuito, copias na mesa, maquina e
  camadas de corte. Mascaras e trajetorias sao recalculadas ao abrir.
  LoadStateGeometry vem antes do circuito e LoadStateSettings depois. }

function LPReadBytes(const FileName: string): RawByteString;
var F: TFileStream;
begin
  Result := '';
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[1], F.Size);
  finally F.Free; end;
end;

{ Os leitores usam o nome do arquivo (extensao, NPTH): o conteudo embutido vai
  para uma pasta temporaria com o nome original. }
function LPUnpackFile(const OriginalName: string; const Content: RawByteString): string;
var Dir: string; F: TFileStream;
begin
  if (ExtractFileName(OriginalName) = '') or (Content = '') then
    raise Exception.Create('Projeto com arquivo importado vazio ou sem nome');
  Dir := GetTempFileName(GetTempDir, 'lpcb');
  DeleteFile(Dir);
  if not ForceDirectories(Dir) then raise Exception.Create('Nao foi possivel criar a pasta temporaria');
  Result := IncludeTrailingPathDelimiter(Dir) + ExtractFileName(OriginalName);
  F := TFileStream.Create(Result, fmCreate);
  try F.WriteBuffer(Content[1], Length(Content)); finally F.Free; end;
end;
procedure LPDropUnpacked(const FileName: string);
begin
  if FileName = '' then Exit;
  DeleteFile(FileName); RemoveDir(ExtractFileDir(FileName));
end;

function LPEnum(O: TJSONObject; const Key: string; Max: Integer; Default: Integer = 0): Integer;
begin
  Result := O.Get(Key, Default);
  if (Result < 0) or (Result > Max) then raise Exception.Create('Projeto: valor invalido em ' + Key);
end;

function TLaserPCBProject.StateToJSON: TJSONObject;
var O, Item: TJSONObject; A: TJSONArray; I, K: Integer; S: TLPSource; B: TLPRect;
  Machine: TLaserProfile; Op: TLPOperation; L: TLaserLayoutItem;
begin
  Result := TJSONObject.Create;
  try
    Result.Add('format', 'laserpcb'); Result.Add('version', LASERPCB_FILE_VERSION);
    { maquina: potencia, velocidade e passadas pertencem a cada camada }
    Machine := Profile;
    Machine.Power := 0; Machine.Feed := 0; Machine.Passes := 1; Machine.Process := lpMaskResist;
    Result.Add('machine', TLaserProfileIO.ToJSON(Machine));
    Result.Add('resolution', Resolution);
    Result.Add('side', Ord(Side)); Result.Add('copper_index', ActiveCopperIndex);
    Result.Add('mirror_bottom', MirrorBottom);
    Result.Add('two_faces', TwoFaces); Result.Add('stock_x', StockX); Result.Add('stock_width', StockWidth);
    O := TJSONObject.Create; Result.Add('drill_filter', O);
    O.Add('min', DrillFilter.MinDiameter); O.Add('max', DrillFilter.MaxDiameter);
    O.Add('plated', DrillFilter.IncludePlated); O.Add('non_plated', DrillFilter.IncludeNonPlated);

    O := TJSONObject.Create; Result.Add('bed', O);
    O.Add('width', Layout.BedWidth); O.Add('height', Layout.BedHeight);
    O.Add('margin', Layout.Margin); O.Add('spacing', Layout.Spacing);
    A := TJSONArray.Create; O.Add('keep_outs', A);
    for I := 0 to Layout.KeepOutCount-1 do
      A.Add(TJSONArray.Create([Layout.KeepOut(I).X, Layout.KeepOut(I).Y,
        Layout.KeepOut(I).Width, Layout.KeepOut(I).Height]));
    A := TJSONArray.Create; O.Add('copies', A);
    for I := 0 to Layout.Count-1 do
    begin
      L := Layout.Item(I); Item := TJSONObject.Create; A.Add(Item);
      Item.Add('name', L.Name); Item.Add('x', L.X); Item.Add('y', L.Y);
      Item.Add('rotation', L.Rotation); Item.Add('scale_x', L.ScaleX); Item.Add('scale_y', L.ScaleY);
      Item.Add('mirror_x', L.MirrorX); Item.Add('mirror_y', L.MirrorY); Item.Add('locked', L.Locked);
    end;

    if HasSVG then
    begin
      O := TJSONObject.Create; Result.Add('svg', O);
      O.Add('file', FSVGFile); O.Add('data', EncodeStringBase64(FSVGData));
    end;
    A := TJSONArray.Create; Result.Add('sources', A);
    for I := 0 to SourceCount-1 do
    begin
      S := Source(I); Item := TJSONObject.Create; A.Add(Item);
      if S.ComponentGeometry then
      begin
        for K := 0 to High(FComponentSources) do if FComponentSources[K] = S then Item.Add('component', K);
        Continue;
      end;
      Item.Add('file', S.FileName); Item.Add('role', Ord(S.Role)); Item.Add('copper_index', S.CopperIndex);
      Item.Add('template', S.Template);
      if not S.Template then Item.Add('data', EncodeStringBase64(S.Data))
      else if S.Layer.TraceCount > 0 then
      begin
        B := LPPathsBounds(S.Layer.TracePaths);
        Item.Add('width', LPRectWidth(B)); Item.Add('height', LPRectHeight(B));
      end;
    end;
    A := TJSONArray.Create; Result.Add('drills', A);
    for I := 0 to DrillFiles.Count-1 do
    begin
      Item := TJSONObject.Create; A.Add(Item);
      Item.Add('file', DrillFiles[I]); Item.Add('data', EncodeStringBase64(FDrillData[I]));
    end;
    if ComponentSetJSON <> '' then Result.Add('circuit', GetJSON(ComponentSetJSON));

    A := TJSONArray.Create; Result.Add('layers', A);
    for I := 0 to OperationCount-1 do
    begin
      Op := Operation(I); Item := TJSONObject.Create; A.Add(Item);
      Item.Add('name', Op.Name); Item.Add('color', Op.ColorIndex);
      Item.Add('mode', Ord(Op.Mode)); Item.Add('process', Ord(Op.Process));
      Item.Add('copper_layer', Op.CopperLayer); Item.Add('source_layer', Op.SourceLayer);
      Item.Add('power', Op.Power); Item.Add('feed', Op.Feed); Item.Add('overlap', Op.Overlap);
      Item.Add('passes', Op.Passes); Item.Add('repeats', Op.Repeats); Item.Add('estimated', Op.Estimated);
      Item.Add('follow_track', Op.FollowTrack);
      Item.Add('mark_kind', Ord(Op.MarkKind)); Item.Add('mark_diameter', Op.MarkDiameter);
      Item.Add('output', Op.Output); Item.Add('show', Op.Show);
    end;
  except Result.Free; raise; end;
end;

procedure TLaserPCBProject.LoadStateGeometry(O: TJSONObject);
var Bed, Item: TJSONObject; A: TJSONArray; I, K: Integer; S: TLPSource; W, H: Double;
  Outline: TLPPath; D: TLPDrillFile; Data: RawByteString; Temp: string; J: TLaserPCBJob;
  L: TLaserLayoutItem;
begin
  if O.Get('format', '') <> 'laserpcb' then raise Exception.Create('O arquivo nao e um projeto LaserPCB');
  if O.Get('version', 0) <> LASERPCB_FILE_VERSION then
    raise Exception.Create('Versao do projeto nao suportada. Atualize o LaserPCB');
  Clear;
  Profile := TLaserProfileIO.FromJSON(O.Objects['machine']);
  Resolution := O.Get('resolution', 0.05);
  if not FiniteNumber(Resolution) or (Resolution < 0.001) then raise Exception.Create('Projeto: resolucao invalida');
  Bed := O.Objects['bed'];
  Layout.BedWidth := Bed.Floats['width']; Layout.BedHeight := Bed.Floats['height'];
  Layout.Margin := Bed.Floats['margin']; Layout.Spacing := Bed.Floats['spacing'];
  if not (Layout.BedWidth > 0) or not (Layout.BedHeight > 0) or not (Layout.Margin >= 0) or
    not (Layout.Spacing >= 0) or (2*Layout.Margin >= Min(Layout.BedWidth, Layout.BedHeight)) then
    raise Exception.Create('Projeto: mesa, margem ou espacamento invalidos');

  Item := O.Get('svg', TJSONObject(nil));
  if Item <> nil then
  begin
    Data := DecodeStringBase64(Item.Get('data', '')); J := TLaserPCBJob.Create; Temp := '';
    try
      Temp := LPUnpackFile(Item.Get('file', ''), Data);
      if not TSVGImporter.ImportFile(Temp, J) then raise Exception.Create('SVG sem vetores reconhecidos');
      FSVG.Free; FSVG := J; J := nil;
      FSVGFile := Item.Get('file', ''); FSVGData := Data; Mode := cmVectors;
    finally J.Free; LPDropUnpacked(Temp); end;
  end;

  A := O.Arrays['sources'];
  for I := 0 to A.Count-1 do
  begin
    Item := A.Objects[I]; S := TLPSource.Create; FSources.Add(S);
    if Item.IndexOfName('component') >= 0 then
    begin
      { preenchida pelo circuito; aqui so garante a mesma posicao na lista }
      K := LPEnum(Item, 'component', High(FComponentSources));
      if FComponentSources[K] <> nil then raise Exception.Create('Projeto: camada de componentes repetida');
      S.ComponentGeometry := True; FComponentSources[K] := S; Continue;
    end;
    S.FileName := Item.Get('file', '');
    S.Role := TLPLayerRole(LPEnum(Item, 'role', Ord(High(TLPLayerRole))));
    S.CopperIndex := LPEnum(Item, 'copper_index', 64);
    S.Template := Item.Get('template', False);
    if S.Template then
    begin
      W := Item.Get('width', 0.0); H := Item.Get('height', 0.0);
      if (W > 0) and (H > 0) then
      begin
        Outline := nil;
        LPAddPoint(Outline,0,0); LPAddPoint(Outline,W,0); LPAddPoint(Outline,W,H);
        LPAddPoint(Outline,0,H); LPAddPoint(Outline,0,0);
        S.Layer.AddTrace(Outline,0.01);
      end;
      Continue;
    end;
    S.Data := DecodeStringBase64(Item.Get('data', '')); Temp := '';
    try
      Temp := LPUnpackFile(S.FileName, S.Data);
      if not TLPGerberReader.LoadFromFile(Temp, S.Layer) then
        raise Exception.Create('Gerber sem geometria reconhecida: ' + ExtractFileName(S.FileName));
      S.Layer.FileName := S.FileName;
    finally LPDropUnpacked(Temp); end;
  end;
  A := O.Arrays['drills'];
  for I := 0 to A.Count-1 do
  begin
    Item := A.Objects[I]; Data := DecodeStringBase64(Item.Get('data', ''));
    D := TLPDrillFile.Create; Temp := '';
    try
      Temp := LPUnpackFile(Item.Get('file', ''), Data);
      if not TLPExcellonReader.LoadFromFile(Temp, D) then raise Exception.Create('Excellon sem furos reconhecidos');
      FImportedDrills.Merge(D); FImportedDrills.Warnings.AddStrings(D.Warnings);
      DrillFiles.Add(Item.Get('file', '')); FDrillData.Add(Data);
    finally D.Free; LPDropUnpacked(Temp); end;
  end;
  RefreshDrills; InvalidateCAM; UpdateBoard;

  Layout.Clear;
  A := Bed.Arrays['keep_outs'];
  for I := 0 to A.Count-1 do
    Layout.AddKeepOut(A.Arrays[I].Floats[0], A.Arrays[I].Floats[1], A.Arrays[I].Floats[2], A.Arrays[I].Floats[3]);
  A := Bed.Arrays['copies'];
  for I := 0 to A.Count-1 do
  begin
    Item := A.Objects[I]; L := Layout.AddItem(Item.Get('name', ''), Width, Height);
    L.X := Item.Floats['x']; L.Y := Item.Floats['y']; L.Rotation := Item.Floats['rotation'];
    L.ScaleX := Item.Floats['scale_x']; L.ScaleY := Item.Floats['scale_y'];
    if (Abs(L.ScaleX) < 1e-9) or (Abs(L.ScaleY) < 1e-9) then raise Exception.Create('Projeto: escala invalida');
    L.MirrorX := Item.Get('mirror_x', False); L.MirrorY := Item.Get('mirror_y', False);
    L.Locked := Item.Get('locked', False);
  end;
end;

procedure TLaserPCBProject.LoadStateSettings(O: TJSONObject);
var A: TJSONArray; Item: TJSONObject; I: Integer; Op: TLPOperation;
begin
  Item := O.Objects['drill_filter'];
  DrillFilter.MinDiameter := Item.Get('min', 0.0); DrillFilter.MaxDiameter := Item.Get('max', 0.0);
  DrillFilter.IncludePlated := Item.Get('plated', True);
  DrillFilter.IncludeNonPlated := Item.Get('non_plated', True);
  MirrorBottom := O.Get('mirror_bottom', True);
  TwoFaces := O.Get('two_faces', False);
  StockX := O.Get('stock_x', 0.0); StockWidth := O.Get('stock_width', 0.0);
  if not FiniteNumber(StockX) or not FiniteNumber(StockWidth) or (StockWidth < 0) then
    raise Exception.Create('Projeto: chapa invalida');
  Side := TPCBLayerSide(LPEnum(O, 'side', Ord(High(TPCBLayerSide))));
  ActiveCopperIndex := 0;
  I := LPEnum(O, 'copper_index', 64);
  if I > 0 then SelectCopperLayer(I);
  ClearOperations;
  A := O.Arrays['layers'];
  for I := 0 to A.Count-1 do
  begin
    Item := A.Objects[I];
    Op := AddOperation(TLPCamMode(LPEnum(Item, 'mode', Ord(High(TLPCamMode)))),
      Item.Get('name', ''), Item.Get('color', 0));
    Op.Process := TLaserProcess(LPEnum(Item, 'process', Ord(High(TLaserProcess))));
    Op.CopperLayer := LPEnum(Item, 'copper_layer', 64);
    Op.SourceLayer := Item.Get('source_layer', -1);
    if (Op.SourceLayer < -1) or (Op.SourceLayer >= SourceCount) then Op.SourceLayer := -1;
    Op.Power := Item.Get('power', 0.0); Op.Feed := Item.Get('feed', 0.0); Op.Overlap := Item.Get('overlap', 0.2);
    Op.Passes := Item.Get('passes', 1); Op.Repeats := Item.Get('repeats', 1);
    Op.Estimated := Item.Get('estimated', False);
    Op.FollowTrack := Item.Get('follow_track', False);
    Op.MarkKind := TLPMarkKind(LPEnum(Item, 'mark_kind', Ord(High(TLPMarkKind))));
    Op.MarkDiameter := Item.Get('mark_diameter', 0.4);
    Op.Output := Item.Get('output', True); Op.Show := Item.Get('show', True);
    if not (Op.Power >= 0) or IsInfinite(Op.Power) or not (Op.Feed >= 0) or IsInfinite(Op.Feed) or
      not (Op.Overlap >= 0) or (Op.Overlap > 0.9) or (Op.Passes < 1) or (Op.Passes > 1000) or
      (Op.Repeats < 1) or (Op.Repeats > 1000) or not (Op.MarkDiameter > 0) then
      raise Exception.Create('Projeto: parametros invalidos na camada ' + Op.Name);
  end;
  InvalidateCAM;
end;
