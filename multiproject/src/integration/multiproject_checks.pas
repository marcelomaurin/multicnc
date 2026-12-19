unit multiproject_checks;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, multiproject_types;
function PJCheckArtifact(K: TPJTaskKind; const FileName: string; out Verified: Boolean; out Msg: string): Boolean;
implementation
uses fpjson, jsonparser, multisuite_gcode_writer, multiproject_kinds,
  makepcb_model, makepcb_library, makepcb_drc,
  multicad_document, multicad_rebuild,
  multisuite_resin_catalog, multisuite_cxdlp, multicnc_resin_job;

{ Impressao 3D de resina (MSLA): nao ha G-code. A entrega e o pacote .zip do
  MultiSlicer (conferido contra o catalogo pela linha machineCode) ou o arquivo
  nativo da impressora. O .cxdlpv4/.cxdlp da Creality HALOT e conferido pela
  marca e pelo CRC; os demais formatos nativos so sao aceitos como anexados. }
function IsResinArtifact(const FileName: string): Boolean;
var E: string;
begin
  E := LowerCase(ExtractFileExt(FileName));
  Result := (E = '.zip') or (E = '.cxdlp') or (E = '.cxdlpv4') or (E = '.goo') or (E = '.ctb') or
    (E = '.pwmb') or (E = '.pwma') or (E = '.pm3') or (E = '.sl1') or (E = '.sl1s') or (E = '.prz');
end;

function CheckResinArtifact(const FileName: string; out Verified: Boolean; out Msg: string): Boolean;
var
  E, Err: string; Job: TResinJob; K, I: Integer; M: TResinModel; Errors, Warnings: TStringList;
  F: TFileStream; D: TBytes;
begin
  Result := False; Verified := False;
  E := LowerCase(ExtractFileExt(FileName));
  if E = '.zip' then
  begin
    Verified := True;
    if not LoadResinJob(FileName, Job, Err) then begin Msg := 'Pacote de resina invalido: ' + Err; Exit; end;
    K := -1;
    for I := 0 to RESIN_MODEL_COUNT - 1 do
      if (Job.MachineCode <> '') and SameText(RESIN_MODELS[I].Code, Job.MachineCode) then begin K := I; Break; end;
    if K < 0 then
    begin
      Result := Job.Layers > 0;
      if Result then
        Msg := Format('Pacote de resina com %d camadas; impressora "%s" fora do catalogo (confira no MultiCNC)',
          [Job.Layers, Job.MachineCode])
      else Msg := 'Pacote de resina sem camadas';
      Exit;
    end;
    M := RESIN_MODELS[K];
    Errors := TStringList.Create; Warnings := TStringList.Create;
    try
      CheckResinJob(Job, M, Errors, Warnings);
      if Errors.Count > 0 then begin Msg := 'Pacote nao confere com a ' + M.Model + ': ' + Errors[0]; Exit; end;
    finally
      Errors.Free; Warnings.Free;
    end;
    Result := True;
    Msg := Format('Pacote de resina conferido para %s %s: %d camadas', [M.Brand, M.Model, Job.Layers]);
    Exit;
  end;
  if (E = '.cxdlp') or (E = '.cxdlpv4') then
  begin
    Verified := True;
    F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(D, F.Size);
      if F.Size > 0 then F.ReadBuffer(D[0], F.Size);
    finally
      F.Free;
    end;
    if (Length(D) < 32) or (D[4] <> Ord('C')) or (D[5] <> Ord('X')) or (D[6] <> Ord('S')) or (D[7] <> Ord('W')) then
    begin Msg := 'Arquivo da HALOT sem a marca CXSW3D'; Exit; end;
    if not CxdlpVerifyChecksum(D) then begin Msg := 'Arquivo da HALOT com CRC errado (arquivo corrompido)'; Exit; end;
    Result := True; Msg := 'Arquivo da HALOT conferido (marca e CRC)';
    Exit;
  end;
  Result := True;
  Msg := 'Arquivo nativo de resina anexado; o conteudo nao e verificado pelo MultiProject';
end;
function HasNonempty(const Pattern: string): Boolean;
var S: TSearchRec;
begin
  Result := False;
  if FindFirst(Pattern, faAnyFile, S) <> 0 then Exit;
  try
    repeat
      if ((S.Attr and faDirectory) = 0) and (S.Size > 0) then Exit(True);
    until FindNext(S) <> 0;
  finally FindClose(S); end;
end;
function NonemptyArray(O: TJSONObject; const Key: string): Boolean;
var D: TJSONData;
begin
  D := O.Find(Key);
  Result := (D is TJSONArray) and (TJSONArray(D).Count > 0);
end;

function CheckObjects(O: TJSONObject; const Key: string; IDs: TStringList): Boolean;
var D, Item: TJSONData; A: TJSONArray; I: Integer; Id: string;
begin
  Result := False;
  D := O.Find(Key);
  if not (D is TJSONArray) then Exit;
  A := TJSONArray(D);
  if A.Count = 0 then Exit;
  for I := 0 to A.Count-1 do
  begin
    Item := A.Items[I];
    if not (Item is TJSONObject) then Exit;
    Id := Trim(TJSONObject(Item).Get('id', ''));
    if (Id = '') or (IDs.IndexOf(Id) >= 0) then Exit;
    IDs.Add(Id);
  end;
  Result := True;
end;

function CheckReferences(O: TJSONObject; const Key, FromKey, ToKey: string; IDs: TStringList): Boolean;
var D, Item: TJSONData; A: TJSONArray; I: Integer; Ref: string;
begin
  Result := False;
  D := O.Find(Key);
  if not (D is TJSONArray) then Exit;
  A := TJSONArray(D);
  for I := 0 to A.Count-1 do
  begin
    Item := A.Items[I];
    if not (Item is TJSONObject) then Exit;
    Ref := TJSONObject(Item).Get(FromKey, '');
    if IDs.IndexOf(Ref) < 0 then Exit;
    if ToKey <> '' then
      if IDs.IndexOf(TJSONObject(Item).Get(ToKey, '')) < 0 then Exit;
  end;
  Result := True;
end;

function CheckEngineeringDocument(K: TPJTaskKind; O: TJSONObject; out Msg: string): Boolean;
var IDs: TStringList; D: TJSONData;
begin
  Result := False;
  IDs := TStringList.Create;
  try
    IDs.CaseSensitive := True;
    if K = tkAssembly then
    begin
      Msg := 'Montagem invalida: versao, componentes ou referencias';
      if O.Get('schema_version', '') <> '1.0' then Exit;
      if not CheckObjects(O, 'components', IDs) then Exit;
      if not CheckReferences(O, 'wires', 'from_component', 'to_component', IDs) then Exit;
      if not CheckReferences(O, 'relations', 'a', 'b', IDs) then Exit;
      Msg := 'Estrutura da montagem conferida; aprovacao de engenharia depende da revisao';
    end
    else
    begin
      Msg := 'Estudo invalido: formato, pecas ou configuracao de fisica';
      if (O.Get('app', '') <> 'MultiPhysics') or (O.Get('format', 0) <> 1) then Exit;
      if not CheckObjects(O, 'parts', IDs) then Exit;
      if not CheckReferences(O, 'boundary_conditions', 'part', '', IDs) then Exit;
      D := O.Find('settings');
      if not (D is TJSONObject) then Exit;
      if not NonemptyArray(TJSONObject(D), 'physics') then Exit;
      Msg := 'Estrutura do estudo conferida; resultado do solver exige evidencia no criterio de aceite';
    end;
    Result := True;
  finally IDs.Free; end;
end;

function PJCheckArtifact(K: TPJTaskKind; const FileName: string; out Verified: Boolean; out Msg: string): Boolean;
var L, Errors: TStringList; J: TJSONData; H: TSuiteGCodeHeader; B: TSuiteBounds;
    Expected, Folder, Base: string; I: Integer; PCB: TMPDocument; Issues: TMPDrcIssues;
    CAD: TCadDocument; RB: TCadRebuilder; Info: TPJKindInfo;
begin
  Result := False; Verified := False; Msg := 'Arquivo nao encontrado';
  if not FileExists(FileName) then Exit;
  if (K = tkPrint3D) and IsResinArtifact(FileName) then
  begin
    try
      Result := CheckResinArtifact(FileName, Verified, Msg);
    except on E: Exception do begin Result := False; Msg := E.Message; end; end;
    Exit;
  end;
  L := TStringList.Create; Errors := TStringList.Create; J := nil;
  try
    try
      L.LoadFromFile(FileName);
      if L.Count = 0 then begin Msg := 'Arquivo vazio'; Exit; end;
      Info := PJKindInfo(K);
      if PJIsGCode(FileName) then
      begin
        Verified := True;
        if not Info.Fabrication then begin Msg := 'Este tipo exige o documento da ferramenta'; Exit; end;
        if not SuiteParseHeader(L, H, B) then begin Msg := 'Cabecalho MS ausente ou invalido'; Exit; end;
        Expected := '';
        case K of
          tkPrint3D: Expected := 'printer3d';
          tkRouter: Expected := 'router';
          tkLaserCut, tkLaserArt: Expected := 'laser';
        end;
        if ((Expected <> '') and (H.Machine <> Expected)) or
          ((K = tkPCBFab) and (H.Machine <> 'laser') and (H.Machine <> 'router')) then
        begin Msg := 'MS-MACHINE incompativel com a tarefa: ' + H.Machine; Exit; end;
        if not SuiteCheckGCode(L, Errors, H.Machine = 'printer3d') then begin Msg := Errors.Text; Exit; end;
        Result := True; Msg := 'G-code e MS-MACHINE conferidos'; Exit;
      end;
      if Info.HasTool and not SameText(ExtractFileExt(FileName), Info.Extension) then
      begin Msg := 'Extensao incompativel: esperado ' + Info.Extension; Exit; end;
      if K=tkLathe then
      begin
        Verified:=True;
        Result:=SameText(ExtractFileExt(FileName),'.md') and
          (Pos('# Folha de processo de torno',L.Text)>0) and (Pos('| Operacao |',L.Text)>0);
        if Result then Msg:='Folha de processo manual anexada' else Msg:='Esperada folha de processo de torno em Markdown';
        Exit;
      end;
      J := GetJSON(L.Text);
      if not (J is TJSONObject) then begin Msg := 'Documento JSON deve ser um objeto'; Exit; end;
      if K = tkPart then
      begin
        Verified := True; CAD := TCadDocument.Create;
        try
          if not CAD.LoadFromFile(FileName, Msg) then Exit;
          RB := TCadRebuilder.Create(CAD);
          try
            if RB.Rebuild <> 0 then begin Msg := 'Falha ao reconstruir a peca'; Exit; end;
            if RB.BodyCount < 1 then begin Msg := 'Peca sem corpo solido'; Exit; end;
          finally RB.Free; end;
        finally CAD.Free; end;
        Result := True; Msg := 'Peca reconstruida com corpo solido';
      end
      else if K = tkElectronics then
      begin
        Verified := True; PCB := TMPDocument.Create;
        try
          PCB.FromJSON(L.Text, @MakePCBLibrary.Resolve);
          Issues := MPCheckDesign(PCB);
          if Length(Issues) > 0 then begin Msg := 'DRC: ' + Issues[0].Text; Exit; end;
          Base := Trim(PCB.Name);
          for I := 1 to Length(Base) do
            if not (Base[I] in ['A'..'Z','a'..'z','0'..'9','-','_']) then Base[I] := '_';
          if Base = '' then Base := 'placa';
          Folder := ExtractFilePath(FileName) + Base + '_gerber' + DirectorySeparator;
          if not HasNonempty(Folder + '*.gbl') or not HasNonempty(Folder + '*.drl') then
          begin Msg := 'Faltam Gerber/Excellon em ' + Folder; Exit; end;
        finally PCB.Free; end;
        Result := True; Msg := 'DRC sem erros; Gerber e Excellon encontrados';
      end
      else if K in [tkAssembly, tkValidation] then
      begin
        Result := CheckEngineeringDocument(K, TJSONObject(J), Msg);
        Verified := Result;
      end
      else if Info.Fabrication then
      begin
        Result := True;
        Msg := 'Documento de preparacao; vincule o G-code exportado para verificar a fabricacao';
      end
      else begin Result := True; Msg := 'Nao verificado: verificador especifico ainda indisponivel'; end;
    except on E: Exception do begin Result := False; Msg := E.Message; end; end;
  finally J.Free; Errors.Free; L.Free; end;
end;
end.
