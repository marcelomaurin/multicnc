unit multicam_main;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses multisuite_numfmt, multisuite_i18n, Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, CheckLst, Math,
  Graphics, multisuite_controls, multisuite_icons,
  multicam_types, multicam_job, multicam_profile, multicam_engine, multicam_validator, multicam_gcode,
  multisuite_context, multisuite_taskrefs, multisuite_taskresult, multisuite_meshbounds, multisuite_gcode_writer,
  multisuite_partfeatures, multicam_partplan, multicam_i18n;
type
  TMultiCAMForm = class(TForm)
  private
    J: TCamJob;
    Header: TSuiteHeader;
    BuildBtn, ExportBtn, PartBtn: TSuiteButton;
    StatusLabel: TLabel;
    procedure PartClick(Sender: TObject);
    function LabelAt(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Section(AParent: TWinControl; const AText: string; AIcon: TSuiteIconKind; Y: Integer): TSuiteSectionTitle;
    function E(AParent: TWinControl; const ACaption, Value: string; X, Y: Integer): TEdit;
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
const
  FIELD_W = 142;   { dois campos por linha no painel lateral }
  COL2_X = 172;

function TMultiCAMForm.LabelAt(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, H);
  Result.WordWrap := True;
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMultiCAMForm.Section(AParent: TWinControl; const AText: string; AIcon: TSuiteIconKind;
  Y: Integer): TSuiteSectionTitle;
begin
  Result := TSuiteSectionTitle.CreateTitle(Self, AText, AIcon, clSuitePrimary);
  Result.Parent := AParent;
  Result.SetBounds(16, Y, 296, 22);
end;

function TMultiCAMForm.E(AParent: TWinControl; const ACaption, Value: string; X, Y: Integer): TEdit;
begin
  LabelAt(AParent, ACaption, X, Y, FIELD_W, 18);
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y + 20, FIELD_W, 28);
  Result.Text := Value;
  Result.TextHint := ACaption;
end;

constructor TMultiCAMForm.Create(AOwner: TComponent);
var
  Side: TScrollBox;
  Footer, Work: TPanel;
begin
  inherited Create(AOwner);
  Caption := 'MultiCAM - CNC Router';
  Width := 1100;
  Height := 760;
  Constraints.MinWidth := 900;
  Constraints.MinHeight := 640;
  Position := poScreenCenter;
  Font.Name := SUITE_FONT;
  Font.Size := 10;
  Color := clSuiteSurface;
  J := TCamJob.Create;
  J.Tool := DefaultRouterTool;
  J.Settings := DefaultCamSettings;

  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 72;
  Header.Setup('MultiCAM', 'Percursos de fresamento 2,5D para router CNC  /  MultiSuite', sikCAM);

  Footer := TPanel.Create(Self);
  Footer.Parent := Self;
  Footer.Align := alBottom;
  Footer.Height := 64;
  Footer.BevelOuter := bvNone;
  Footer.Color := clSuiteCard;
  StatusLabel := LabelAt(Footer, 'Abra a peca ou informe as medidas do perfil retangular.', 18, 22, 420, 22);
  StatusLabel.Anchors := [akLeft, akTop, akRight];
  ExportBtn := TSuiteButton.Create(Self);
  ExportBtn.Parent := Footer;
  ExportBtn.Align := alRight;
  ExportBtn.Width := 230;
  ExportBtn.BorderSpacing.Around := 14;
  ExportBtn.Caption := 'Validar e exportar G-code';
  ExportBtn.SetLook(sbsSolid, clSuitePrimary, sikExport);
  ExportBtn.OnClick := @ExportClick;
  BuildBtn := TSuiteButton.Create(Self);
  BuildBtn.Parent := Footer;
  BuildBtn.Align := alRight;
  BuildBtn.Width := 170;
  BuildBtn.BorderSpacing.Top := 14;
  BuildBtn.BorderSpacing.Bottom := 14;
  BuildBtn.Caption := 'Gerar percurso';
  BuildBtn.SetLook(sbsSoft, clSuitePrimary, sikCAM);
  BuildBtn.OnClick := @BuildClick;

  Side := TScrollBox.Create(Self);
  Side.Parent := Self;
  Side.Align := alLeft;
  Side.Width := 344;
  Side.BorderStyle := bsNone;
  Side.Color := clSuiteCard;
  Side.HorzScrollBar.Visible := False;

  Section(Side, 'PECA', sikFile, 16);
  PartBtn := TSuiteButton.Create(Self);
  PartBtn.Parent := Side;
  PartBtn.SetBounds(16, 44, 296, 34);
  PartBtn.Caption := 'Abrir peca (STL/OBJ)...';
  PartBtn.SetLook(sbsSoft, clSuitePrimary, sikFolder);
  PartBtn.OnClick := @PartClick;
  LabelAt(Side, 'Operacoes encontradas na peca (desmarque o que nao quer usinar):', 16, 86, 296, 36);
  Features := TCheckListBox.Create(Self);
  Features.Parent := Side;
  Features.SetBounds(16, 124, 296, 120);
  Features.Hint := 'Operacoes encontradas na peca; desmarque o que nao quer usinar';
  Features.ShowHint := True;

  Section(Side, 'MATERIAL E PERFIL', sikRect, 260);
  W := E(Side, 'Largura X (mm)', '50', 16, 288);
  H := E(Side, 'Altura Y (mm)', '30', COL2_X, 288);
  Depth := E(Side, 'Profundidade final (mm)', '-2', 16, 344);
  TabsEdit := E(Side, 'Pontes no contorno', '4', COL2_X, 344);

  Section(Side, 'FERRAMENTA', sikTarget, 412);
  Diameter := E(Side, 'Diametro da fresa (mm)', '3.175', 16, 440);
  StepDown := E(Side, 'Passo vertical (mm)', '0.5', COL2_X, 440);
  SafeZ := E(Side, 'Z seguro (mm)', '5', 16, 496);

  Section(Side, 'CORTE', sikGauge, 564);
  Feed := E(Side, 'Avanco (mm/min)', '0', 16, 592);
  Plunge := E(Side, 'Mergulho (mm/min)', '0', COL2_X, 592);
  RPM := E(Side, 'Rotacao do spindle (RPM)', '0', 16, 648);
  LabelAt(Side, 'Avanco, mergulho e rotacao precisam ser configurados para a fresa e o material antes de exportar.',
    16, 708, 296, 54);

  Work := TPanel.Create(Self);
  Work.Parent := Self;
  Work.Align := alClient;
  Work.BevelOuter := bvNone;
  Work.Color := clSuiteSurface;
  Work.BorderSpacing.Around := 12;
  Section(Work, 'REGISTRO', sikTerminal, 0).Align := alTop;
  Log := TMemo.Create(Self);
  Log.Parent := Work;
  Log.Align := alClient;
  Log.BorderSpacing.Top := 6;
  Log.ReadOnly := True;
  Log.ScrollBars := ssAutoVertical;
  Log.Color := clSuiteCard;
  Log.Lines.Add(SuiteTr('Configure ferramenta e corte antes de exportar.'));
end;
destructor TMultiCAMForm.Destroy;
begin
  J.Free;
  inherited;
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
    StatusLabel.Caption := Format(SuiteTr('Percurso da peca: %d operacoes, %d movimentos'), [N, J.Count]);
    Exit;
  end;
  TCamEngine.RectangleProfile(J, 0, 0, ParseFloatDef(W.Text, 0), ParseFloatDef(H.Text, 0),
    ParseFloatDef(Depth.Text, -1), True);
  Log.Lines.Add(Format('Toolpath: %d movimentos', [J.Count]));
  StatusLabel.Caption := Format(SuiteTr('Perfil retangular: %d movimentos'), [J.Count]);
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
    { sai do material girando; so entao desliga }
    if CurZ < J.Settings.SafeZ then Wr.RapidZ(J.Settings.SafeZ);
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
  StatusLabel.Caption := Format(SuiteTr('G-code gerado: %s'), [ExtractFileName(FileName)]);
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
    if not TCamValidator.Validate(J, Errs) then
    begin
      Log.Lines.AddStrings(Errs);
      StatusLabel.Caption := SuiteTr('Corrija os itens do registro antes de exportar.');
      Exit;
    end;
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
