unit multicam_main;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses multisuite_numfmt, multisuite_i18n, Classes, SysUtils, Forms, Controls, StdCtrls, Dialogs, CheckLst, Math,
  multicam_types, multicam_job, multicam_profile, multicam_engine, multicam_validator, multicam_gcode,
  multisuite_context, multisuite_taskrefs, multisuite_taskresult, multisuite_meshbounds, multisuite_gcode_writer,
  multisuite_partfeatures, multicam_partplan;
type
  TMultiCAMForm = class(TForm)
  private
    J: TCamJob;
    BuildBtn, ExportBtn, PartBtn: TButton;
    LangCombo: TComboBox;
    procedure PartClick(Sender: TObject);
    procedure LangComboChanged(Sender: TObject);
    function E(const ACaption, Value: string): TEdit;
  public
    { arquivo de destino entregue pelo MultiProject (--new/--file); vazio = perguntar }
    TaskTarget: string;
    Log: TMemo;
    W, H, Depth, Diameter, StepDown, SafeZ, Feed, Plunge, RPM, TabsEdit: TEdit;
    { peca lida da malha (contorno, furos, recortes e bolsoes) }
    Part: TPartAnalysis;
    PartName: string;
    Features: TCheckListBox;
    function JobForTest: TCamJob;
    procedure BuildClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    constructor Create(AOwner: TComponent); override;
    { preenche medidas a partir da peca do MultiCAD e da especificacao da tarefa }
    procedure ApplyTask(const C: TSuiteContext);
    function ImportPart(const FileName: string): Boolean;
    procedure SaveGCode(const FileName: string);
    destructor Destroy; override;
  end;
implementation
function TMultiCAMForm.E(const ACaption, Value: string): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Self;
  Result.Align := alTop;
  Result.Text := Value;
  Result.TextHint := ACaption;
end;
constructor TMultiCAMForm.Create(AOwner: TComponent);
var
  L: TSuiteLang;
begin
  inherited Create(AOwner);
  Caption := 'MultiCAM - CNC Router';
  Width := 900;
  Height := 650;
  J := TCamJob.Create;
  J.Tool := DefaultRouterTool;
  J.Settings := DefaultCamSettings;
  LangCombo := TComboBox.Create(Self);
  LangCombo.Parent := Self;
  LangCombo.Align := alTop;
  LangCombo.Style := csDropDownList;
  for L := Low(TSuiteLang) to High(TSuiteLang) do
    LangCombo.Items.Add(SUITE_LANG_NAMES[L]);
  LangCombo.ItemIndex := Ord(SuiteCurrentLang);
  LangCombo.OnChange := @LangComboChanged;
  W := E('Largura (mm)', '50');
  H := E('Altura (mm)', '30');
  Depth := E('Profundidade final negativa', '-2');
  Diameter := E('Diametro ferramenta', '3.175');
  StepDown := E('Step-down', '0.5');
  SafeZ := E('Safe Z', '5');
  Feed := E('Feed - configurar', '0');
  Plunge := E('Plunge - configurar', '0');
  RPM := E('Spindle RPM - configurar', '0');
  TabsEdit := E('Pontes no contorno externo', '4');
  PartBtn := TButton.Create(Self);
  PartBtn.Parent := Self;
  PartBtn.Align := alTop;
  PartBtn.Caption := 'Abrir peca (STL/OBJ)...';
  PartBtn.OnClick := @PartClick;
  Features := TCheckListBox.Create(Self);
  Features.Parent := Self;
  Features.Align := alTop;
  Features.Height := 140;
  Features.Hint := 'Operacoes encontradas na peca; desmarque o que nao quer usinar';
  Features.ShowHint := True;
  BuildBtn := TButton.Create(Self);
  BuildBtn.Parent := Self;
  BuildBtn.Align := alTop;
  BuildBtn.Caption := 'Gerar percurso';
  BuildBtn.OnClick := @BuildClick;
  ExportBtn := TButton.Create(Self);
  ExportBtn.Parent := Self;
  ExportBtn.Align := alTop;
  ExportBtn.Caption := 'Validar e exportar G-code';
  ExportBtn.OnClick := @ExportClick;
  Log := TMemo.Create(Self);
  Log.Parent := Self;
  Log.Align := alClient;
  Log.Lines.Add('Configure ferramenta e corte antes de exportar.');
  if SuiteCurrentLang <> slPtBR then
    SuiteTranslateForm(Self);
end;
destructor TMultiCAMForm.Destroy;
begin
  J.Free;
  inherited;
end;
procedure TMultiCAMForm.LangComboChanged(Sender: TObject);
begin
  if (LangCombo = nil) or (LangCombo.ItemIndex < 0) then Exit;
  SuiteSetLang(TSuiteLang(LangCombo.ItemIndex));
  SuiteTranslateForm(Self);
end;
function TMultiCAMForm.JobForTest: TCamJob;
begin
  Result := J;
end;

procedure TMultiCAMForm.PartClick(Sender: TObject);
var D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Peca 3D (*.stl;*.obj)|*.stl;*.obj';
    if D.Execute then ImportPart(D.FileName);
  finally D.Free; end;
end;

procedure TMultiCAMForm.BuildClick(Sender: TObject);
var Sel: array of Boolean; I, N: Integer; O: TPartPlanOptions;
begin
  J.Tool.Diameter := ParseFloatDef(Diameter.Text, 0);
  J.Settings.StepDown := ParseFloatDef(StepDown.Text, 0);
  J.Settings.SafeZ := ParseFloatDef(SafeZ.Text, 0);
  if Part.Ok and (Features.Count = Length(Part.Features)) then
  begin
    SetLength(Sel, Features.Count);
    for I := 0 to Features.Count - 1 do Sel[I] := Features.Checked[I];
    O := DefaultPartPlanOptions;
    O.TabCount := Max(0, StrToIntDef(Trim(TabsEdit.Text), O.TabCount));
    { material mais grosso que a peca: faceia o excesso antes }
    O.StockExtraTop := Abs(ParseFloatDef(Depth.Text, 0)) - Part.Height;
    if O.StockExtraTop < 0.01 then O.StockExtraTop := 0;
    N := BuildPartJob(J, Part, Sel, O, Log.Lines);
    Log.Lines.Add(Format('Percurso da peca: %d operacoes, %d movimentos', [N, J.Count]));
    Exit;
  end;
  TCamEngine.RectangleProfile(J, 0, 0, ParseFloatDef(W.Text, 0), ParseFloatDef(H.Text, 0),
    ParseFloatDef(Depth.Text, -1), True);
  Log.Lines.Add(Format('Toolpath: %d movimentos', [J.Count]));
end;
procedure TMultiCAMForm.SaveGCode(const FileName: string);
var Wr: TSuiteGCodeWriter; Hd: TSuiteGCodeHeader; L: TStringList; I: Integer; M: TPathMove;
  CurZ: Double;
begin
  { contrato da suite (cabecalho MS-*): o MultiProject confere o arquivo e o
    MultiCNC mostra limites, ferramenta e zero antes de executar }
  ForceDirectories(ExtractFilePath(ExpandFileName(FileName)));
  Wr := TSuiteGCodeWriter.Create(J.Settings.SafeZ);
  try
    Wr.RapidZ(J.Settings.SafeZ); CurZ := J.Settings.SafeZ;
    if J.Tool.SpindleRPM > 0 then Wr.SpindleOn(J.Tool.SpindleRPM, 2);
    for I := 0 to J.Count - 1 do
    begin
      M := J.Move(I);
      if M.Rapid then
      begin
        if M.P.Z > CurZ then begin Wr.RapidZ(M.P.Z); Wr.Rapid(M.P.X, M.P.Y); end
        else begin Wr.Rapid(M.P.X, M.P.Y); if M.P.Z <> CurZ then Wr.RapidZ(M.P.Z); end;
      end
      else if M.P.Z < CurZ then Wr.Feed(M.P.X, M.P.Y, M.P.Z, J.Tool.Plunge)
      else Wr.Feed(M.P.X, M.P.Y, M.P.Z, J.Tool.Feed);
      CurZ := M.P.Z;
    end;
    Wr.SpindleOff;
    Hd := SuiteEmptyHeader;
    Hd.Origin := 'MultiCAM'; Hd.Machine := 'router';
    Hd.DatumXY := 'BL'; Hd.DatumZ := 'TOP';
    Hd.StockW := ParseFloatDef(W.Text, 0); Hd.StockH := ParseFloatDef(H.Text, 0);
    Hd.StockT := Abs(ParseFloatDef(Depth.Text, 0));
    Hd.ToolNumber := 1; Hd.ToolName := 'Fresa'; Hd.ToolDiameter := J.Tool.Diameter;
    if Part.Ok then
    begin
      Hd.StockW := Part.SizeX; Hd.StockH := Part.SizeY;
      Hd.StockT := Max(Part.Height, Hd.StockT);
      Hd.Title := 'Peca ' + PartName;
    end
    else
      Hd.Title := 'Perfil retangular';
    Hd.ZeroText := 'canto inferior esquerdo, Z no topo do material';
    L := Wr.Build(Hd);
    try L.SaveToFile(FileName); finally L.Free; end;
  finally
    Wr.Free;
  end;
  Log.Lines.Add('Gerado: ' + FileName);
end;

procedure TMultiCAMForm.ExportClick(Sender: TObject);
var
  D: TSaveDialog;
  Errs: TStringList;
begin
  J.Tool.Feed := ParseFloatDef(Feed.Text, 0);
  J.Tool.Plunge := ParseFloatDef(Plunge.Text, 0);
  J.Tool.SpindleRPM := StrToIntDef(RPM.Text, 0);
  Errs := TStringList.Create;
  try
    if not TCamValidator.Validate(J, Errs) then begin Log.Lines.AddStrings(Errs); Exit; end;
  finally Errs.Free; end;
  if TaskTarget <> '' then
  begin
    { tarefa do MultiProject: grava direto no artefato esperado }
    SaveGCode(TaskTarget);
    Log.Lines.Add('Arquivo da tarefa atualizado; volte ao MultiProject para verificar.');
    Exit;
  end;
  D := TSaveDialog.Create(Self);
  try
    D.Filter := 'G-code|*.gcode';
    if D.Execute then SaveGCode(D.FileName);
  finally
    D.Free;
  end;
end;

function TMultiCAMForm.ImportPart(const FileName: string): Boolean;
var B: TSuiteMeshBounds; Err: string; FS: TFormatSettings; I: Integer;
begin
  Result := SuiteMeshBounds(FileName, B, Err);
  if not Result then begin Log.Lines.Add('Peca nao lida: ' + Err); Exit; end;
  Features.Items.Clear;
  Part := AnalyzePartFile(FileName);
  PartName := ExtractFileName(FileName);
  if Part.Ok then
  begin
    for I := 0 to High(Part.Features) do
    begin
      Features.Items.Add(PartFeatureText(Part.Features[I]));
      Features.Checked[I] := True;
    end;
    for I := 0 to High(Part.Warnings) do Log.Lines.Add('Aviso: ' + Part.Warnings[I]);
  end
  else
    Log.Lines.Add('Formas da peca nao reconhecidas (' + Part.Error + '); sera usado o perfil retangular.');
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  W.Text := FormatFloat('0.###', B.MaxX - B.MinX, FS);
  H.Text := FormatFloat('0.###', B.MaxY - B.MinY, FS);
  if B.MaxZ - B.MinZ > 0 then Depth.Text := FormatFloat('0.###', -(B.MaxZ - B.MinZ), FS);
  Log.Lines.Add(Format('Peca %s: %s x %s x %s mm, %d operacoes encontradas',
    [ExtractFileName(FileName), W.Text, H.Text, FormatFloat('0.###', B.MaxZ - B.MinZ, FS), Features.Count]));
end;

procedure TMultiCAMForm.ApplyTask(const C: TSuiteContext);
var Inputs: TStringList; I: Integer; V, Brief: string; X: Double; DotFS: TFormatSettings;
  function Spec(const Keys: array of string): string;
  var K: Integer;
  begin
    Result := '';
    for K := Low(Keys) to High(Keys) do
    begin
      Result := SuiteTaskTechValue(C.TaskFile, Keys[K]);
      if Result <> '' then Exit;
    end;
  end;
begin
  DotFS := DefaultFormatSettings; DotFS.DecimalSeparator := '.';
  if C.NewFileName <> '' then TaskTarget := C.NewFileName
  else if (C.FileName <> '') and SameText(ExtractFileExt(C.FileName), '.gcode') then TaskTarget := C.FileName;
  if (TaskTarget <> '') and not SameText(ExtractFileExt(TaskTarget), '.gcode') then
    TaskTarget := ChangeFileExt(TaskTarget, '.gcode');
  if C.TaskFile = '' then Exit;
  Brief := SuiteTaskBrief(C.TaskFile);
  if Brief <> '' then Log.Lines.Add('Tarefa: ' + Brief);
  Inputs := TStringList.Create;
  try
    try
      SuiteTaskInputs(C.TaskFile, ['.stl', '.obj'], Inputs, True);
      for I := 0 to Inputs.Count - 1 do
        if ImportPart(Inputs[I]) then Break;
    except on Ex: Exception do Log.Lines.Add(Ex.Message); end;
  finally Inputs.Free; end;
  { a especificacao tecnica da tarefa tem a palavra final sobre as medidas }
  V := Spec(['largura']); if V <> '' then W.Text := V;
  V := Spec(['comprimento', 'altura']); if V <> '' then H.Text := V;
  V := Spec(['profundidade', 'espessura']);
  if (V <> '') and TryParseFloat(V, X) then Depth.Text := FormatFloat('0.###', -Abs(X), DotFS);
  V := Spec(['diametro_ferramenta', 'fresa', 'diametro_fresa']); if V <> '' then Diameter.Text := V;
  V := Spec(['avanco', 'feed']); if V <> '' then Feed.Text := V;
  V := Spec(['mergulho', 'plunge']); if V <> '' then Plunge.Text := V;
  V := Spec(['rotacao', 'rpm']); if V <> '' then RPM.Text := V;
  if TaskTarget <> '' then Log.Lines.Add('Destino da tarefa: ' + TaskTarget);
end;
end.
