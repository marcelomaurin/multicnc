unit multicad_text3ddlg;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, multicad_generatedmesh, multicad_aiconfig, multicad_text3d;

{ APrompt: texto inicial (ex.: especificacao da tarefa do MultiProject) }
function GenerateCadMesh(Owner: TComponent; var Config: TCadAIConfig; const APrompt: string = ''): TCadGeneratedMesh;

const
  { tamanho do texto que cada servico aceita, em caracteres }
  CAD_MESH_PROMPT_MAX: array[TCadAIProvider] of Integer = (800, 1024);

{ encurta no fim de uma frase ou linha, para o texto nao terminar no meio }
function CadShortPrompt(const AText: string; AMax: Integer): string;

var
  { a pessoa preferiu fazer a peca por script (multicad_scriptpanel) }
  CadMeshToScript: procedure(const AText: string) of object = nil;

implementation

uses SysUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Spin, Dialogs, LazUTF8, LCLIntf,
  multicad_document, multicad_i18n, multicad_rebuild, multicad_view3d,
  multicad_camera, multicad_feature, multicad_log;

function CadShortPrompt(const AText: string; AMax: Integer): string;
var N, Best: Integer;
begin
  Result := Trim(AText); if UTF8Length(Result) <= AMax then Exit;
  Result := UTF8Copy(Result, 1, AMax); Best := 0;
  for N := 1 to Length(Result) do
    if (Result[N] = #10) or ((Result[N] in ['.', ';', '!', '?']) and (N < Length(Result)) and (Result[N + 1] in [' ', #13, #10])) then Best := N;
  { sem frase: na ultima palavra }
  if Best < Length(Result) div 2 then
  begin Best := Length(Result); while (Best > 1) and (Result[Best] <> ' ') do Dec(Best); if Best = 1 then Best := Length(Result); end;
  Result := Trim(Copy(Result, 1, Best));
end;

type
  TCadText3DDialog = class(TForm)
  private
    FPrompt: TMemo;
    FConfig: TCadAIConfig;
    FNotice: TLabel;
    FProvider, FModel: TComboBox;
    FImage: TButton;
    FSize: TFloatSpinEdit;
    FSizeReference:TComboBox;
    FStatus, FCount: TLabel;
    FWhole: string;             { o texto inteiro, antes de encurtar }
    FShort: Boolean;
    FGenerate, FCancel, FConfigure, FOpenLog, FInsert: TButton;
    FTimer: TTimer;
    FJob: TCadText3DJob;
    FResult: TCadGeneratedMesh;
    FClosing: Boolean;
    FPreview: TCadView3D;
    FPreviewDoc: TCadDocument;
    FPreviewRebuild: TCadRebuilder;
    procedure PromptChanged(Sender: TObject);
    procedure PutPrompt(const AText: string);
    procedure GenerateClick(Sender: TObject);
    procedure GenerateImageClick(Sender: TObject);
    procedure StartGeneration(const ImageFile: string);
    procedure ProviderChanged(Sender: TObject);
    procedure ModelChanged(Sender: TObject);
    procedure ShowPreview;
    procedure ConfigureClick(Sender: TObject);
    procedure OpenLogClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure CheckJob(Sender: TObject);
    procedure CanClose(Sender: TObject; var Allow: Boolean);
    procedure SetRunning(Running: Boolean);
  public
    constructor Create(AOwner: TComponent; const Config: TCadAIConfig); reintroduce;
    destructor Destroy; override;
  end;

constructor TCadText3DDialog.Create(AOwner: TComponent; const Config: TCadAIConfig);

  function LabelAt(const Text: string; Y: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := Self;
    Result.Left := 16;
    Result.Top := Y;
    Result.Caption := Text;
  end;

  function ButtonAt(const Text: string; X: Integer; Handler: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;
    Result.Caption := Text;
    Result.SetBounds(X, 388, 123, 30);
    Result.OnClick := Handler;
  end;

begin
  inherited CreateNew(AOwner);
  Caption := 'MultiCAD · Modelar peça por IA';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 850;
  ClientHeight := 434;
  FConfig := Config;
  OnCloseQuery := @CanClose;

  LabelAt('Descreva a peça', 14);
  FPrompt := TMemo.Create(Self);
  FPrompt.Parent := Self;
  FPrompt.SetBounds(16, 35, 392, 88);
  FPrompt.ScrollBars := ssAutoVertical;
  FPrompt.Name := 'AIPrompt'; FPrompt.Lines.Clear;
  FCount := LabelAt('', 14); FCount.Name := 'AIPromptCount'; FCount.AutoSize := False; FCount.Alignment := taRightJustify; FCount.SetBounds(200, 14, 208, 18);

  LabelAt('Provedor', 132);
  FProvider := TComboBox.Create(Self);
  FProvider.Parent := Self;
  FProvider.SetBounds(16, 153, 145, 26);
  FProvider.Style := csDropDownList;
  FProvider.Items.Add(CadAIProviderNames[capMeshy]);
  FProvider.Items.Add(CadAIProviderNames[capTripo]);
  FProvider.ItemIndex := Ord(FConfig.Provider);
  FProvider.OnChange := @ProviderChanged;
  LabelAt('Modelo', 132).Left := 176;
  FModel := TComboBox.Create(Self);
  FModel.Parent := Self;
  FModel.SetBounds(176, 153, 232, 26);
  FModel.Style := csDropDownList;
  FModel.OnChange := @ModelChanged;
  LabelAt('Medida desejada (mm)', 196);
  FSizeReference := TComboBox.Create(Self);
  FSizeReference.Name := 'AISizeReference';
  FSizeReference.Parent := Self;
  FSizeReference.SetBounds(208, 217, 200, 26);
  FSizeReference.Style := csDropDownList;
  FSizeReference.Items.CommaText := '"Maior dimensão","Altura","Largura","Profundidade"';
  FSizeReference.ItemIndex := 0;
  FSize := TFloatSpinEdit.Create(Self);
  FSize.Parent := Self;
  FSize.SetBounds(16, 217, 175, 26);
  FSize.DecimalPlaces := 1;
  FSize.MinValue := 0.1;
  FSize.MaxValue := 100000;
  FSize.Value := 100;

  FGenerate := ButtonAt('Gerar por texto', 16, @GenerateClick);
  FGenerate.Top := 260;
  FImage := ButtonAt('Gerar por imagem', 147, @GenerateImageClick);
  FImage.Top := 260;
  FNotice := LabelAt('', 302);
  FNotice.SetBounds(16, 302, 392, 34);
  FNotice.AutoSize := False;
  FNotice.WordWrap := True;
  FStatus := LabelAt('', 344);
  FStatus.AutoSize := False;
  FStatus.Width := 392;
  FStatus.Height := 40;
  FStatus.WordWrap := True;
  FConfigure := ButtonAt('Configurar IA', 16, @ConfigureClick);
  FOpenLog := ButtonAt('Abrir log', 147, @OpenLogClick);
  if Assigned(CadMeshToScript) then
    with ButtonAt(CadTr('Fazer por script'), 278, nil) do begin Name := 'AIByScript'; ModalResult := mrRetry; Width := 130; Top := 260; end;
  FCancel := ButtonAt('Cancelar', 573, @CancelClick);
  FCancel.Cancel := True;
  FInsert := ButtonAt('Inserir peça', 704, nil);
  FInsert.ModalResult := mrOk;
  FInsert.Enabled := False;

  FPreviewDoc := TCadDocument.Create;
  FPreviewDoc.NewPart;
  FPreviewRebuild := TCadRebuilder.Create(FPreviewDoc);
  FPreview := TCadView3D.Create(Self);
  FPreview.Parent := Self;
  FPreview.SetBounds(427, 35, 400, 337);
  FPreview.SetView(svIso);
  LabelAt('Prévia 3D', 14).Left := 427;
  FPrompt.OnChange := @PromptChanged;
  ProviderChanged(nil);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 200;
  FTimer.OnTimer := @CheckJob;
  ActiveControl := FPrompt;
end;

destructor TCadText3DDialog.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  FJob.Free;
  FPreview.Free;
  FPreviewRebuild.Free;
  FPreviewDoc.Free;
  FResult.Free;
  inherited Destroy;
end;

procedure TCadText3DDialog.SetRunning(Running: Boolean);
begin
  FPrompt.Enabled := not Running;
  FSize.Enabled := not Running;
  FSizeReference.Enabled := not Running;
  FGenerate.Enabled := not Running;
  FProvider.Enabled := not Running;
  FModel.Enabled := not Running;
  FConfigure.Enabled := not Running;
  FImage.Enabled := not Running and (FProvider.ItemIndex = Ord(capTripo));
  FInsert.Enabled := not Running and (FResult <> nil);
  FTimer.Enabled := Running;
end;

{ o contador, e o aviso de que o texto foi encurtado }
procedure TCadText3DDialog.PromptChanged(Sender: TObject);
var N, Top_: Integer;
begin
  if Sender <> nil then FShort := False;
  N := UTF8Length(Trim(FPrompt.Text)); Top_ := CAD_MESH_PROMPT_MAX[TCadAIProvider(FProvider.ItemIndex)];
  FCount.Caption := Format(CadTr('%d de %d caracteres'), [N, Top_]);
  if N > Top_ then FCount.Font.Color := clRed else FCount.Font.Color := clDefault;
  if FShort then FStatus.Caption := Format(CadTr('O texto da tarefa foi encurtado para %d caracteres, o máximo deste provedor. Confira antes de gerar.'), [Top_])
  else if FJob = nil then FStatus.Caption := '';
end;

procedure TCadText3DDialog.PutPrompt(const AText: string);
var S: string;
begin
  FWhole := Trim(AText); S := CadShortPrompt(FWhole, CAD_MESH_PROMPT_MAX[TCadAIProvider(FProvider.ItemIndex)]);
  FPrompt.OnChange := nil; FPrompt.Text := S; FPrompt.OnChange := @PromptChanged;
  FShort := S <> FWhole; PromptChanged(nil);
end;

procedure TCadText3DDialog.ProviderChanged(Sender: TObject);
var
  Provider: TCadAIProvider;
  I: Integer;
  SelectedModel: string;
begin
  if FProvider.ItemIndex < 0 then Exit;
  Provider := TCadAIProvider(FProvider.ItemIndex);
  SelectedModel := CadAINormalizeModel(Provider, FConfig.Models[Provider]);
  FConfig.Models[Provider] := SelectedModel;
  FModel.Items.BeginUpdate;
  try
    FModel.Items.Clear;
    for I := 0 to CadAIModelCount(Provider) - 1 do
      FModel.Items.Add(CadAIModelAt(Provider, I));
    FModel.ItemIndex := FModel.Items.IndexOf(SelectedModel);
    if (FModel.ItemIndex < 0) and (FModel.Items.Count > 0) then
      FModel.ItemIndex := 0;
  finally
    FModel.Items.EndUpdate;
  end;
  if Provider = capTripo then
    FNotice.Caption := 'A Tripo recebe o texto ou a imagem. A geração e a conversão podem consumir créditos.'
  else
    FNotice.Caption := 'A Meshy recebe o texto. A geração pode consumir créditos.';
  FImage.Enabled := Provider = capTripo;
  { o limite muda com o provedor. O que a pessoa escreveu nao e trocado }
  if FShort then PutPrompt(FWhole) else PromptChanged(nil);
end;

procedure TCadText3DDialog.ModelChanged(Sender: TObject);
var Provider: TCadAIProvider;
begin
  if (FProvider.ItemIndex < 0) or (FModel.ItemIndex < 0) then Exit;
  Provider := TCadAIProvider(FProvider.ItemIndex);
  FConfig.Models[Provider] := CadAINormalizeModel(Provider, FModel.Text);
end;

procedure TCadText3DDialog.GenerateClick(Sender: TObject);
begin
  StartGeneration('');
end;

procedure TCadText3DDialog.GenerateImageClick(Sender: TObject);
var Picker: TOpenDialog;
begin
  if (FJob <> nil) or (FProvider.ItemIndex <> Ord(capTripo)) then Exit;
  Picker := TOpenDialog.Create(Self);
  try
    Picker.Title := 'Escolher imagem de referência para a Tripo';
    Picker.Filter := 'Imagens PNG e JPEG|*.png;*.jpg;*.jpeg';
    Picker.Options := [ofFileMustExist, ofPathMustExist, ofEnableSizing];
    if Picker.Execute then StartGeneration(Picker.FileName);
  finally
    Picker.Free;
  end;
end;

procedure TCadText3DDialog.StartGeneration(const ImageFile: string);
var Prompt, Key, Model, ProviderName: string; Provider: TCadAIProvider;
begin
  if FJob <> nil then Exit;
  Provider := TCadAIProvider(FProvider.ItemIndex);
  ProviderName := CadAIProviderNames[Provider];
  Prompt := Trim(FPrompt.Text);
  Model := Trim(FModel.Text);
  if Model = '' then Model := FConfig.Models[Provider];
  Key := FConfig.Keys[Provider];
  if Key = '' then Key := Trim(GetEnvironmentVariableUTF8(CadAIKeyVariables[Provider]));
  if (ImageFile = '') and (Prompt = '') then
    FStatus.Caption := CadTr('Descreva a peça antes de gerar.')
  else if (ImageFile = '') and (UTF8Length(Prompt) > CAD_MESH_PROMPT_MAX[Provider]) then
  begin
    { gerar gasta creditos: a pessoa confere o texto encurtado e clica de novo }
    PutPrompt(Prompt);
    FStatus.Caption := Format(CadTr('O texto passava do limite e foi encurtado para %d caracteres. Confira e clique de novo em Gerar por texto.'), [CAD_MESH_PROMPT_MAX[Provider]]);
  end
  else if (Key = '') or (Pos(#10, Key) > 0) or (Pos(#13, Key) > 0) or (Pos(#0, Key) > 0) then
    FStatus.Caption := 'Abra Configurar IA e informe a chave de ' + ProviderName + '.'
  else if not CadAIModelCompatible(Provider, Model) then
    FStatus.Caption := 'Selecione um modelo compatível com ' + ProviderName + '.'
  else
  begin
    FConfig.Models[Provider] := CadAINormalizeModel(Provider, Model);
    CadLog('AI.UI.START', Format('provider=%s model=%s key_len=%d size_mm=%.2f image=%s',
      [ProviderName, FConfig.Models[Provider], Length(Key), FSize.Value, BoolToStr(ImageFile <> '', True)]));
    if ImageFile <> '' then Prompt := '';
    { A failed new generation must not leave an old piece ready to insert. }
    FPreview.SetModel(nil, nil);
    FPreviewRebuild.Invalidate;
    FPreviewDoc.NewPart;
    FreeAndNil(FResult);
    FInsert.Enabled := False;
    FJob := TCadText3DJob.Create(Prompt, Key, FConfig.Models[Provider], FSize.Value, Provider, ImageFile);
    FStatus.Caption := 'Iniciando geração em ' + ProviderName + '…';
    FJob.Start;
    SetRunning(True);
  end;
end;

procedure TCadText3DDialog.ConfigureClick(Sender: TObject);
begin
  if FJob <> nil then Exit;
  if EditCadAIConfig(Self, FConfig) then
  begin
    FProvider.ItemIndex := Ord(FConfig.Provider);
    ProviderChanged(nil);
    FStatus.Caption := '';
  end;
end;

procedure TCadText3DDialog.OpenLogClick(Sender: TObject);
var LogFile: string;
begin
  LogFile := CadLogPath;
  if (LogFile = '') or not FileExists(LogFile) then
    FStatus.Caption := 'Arquivo de log ainda não encontrado.'
  else if not OpenDocument(LogFile) then
    FStatus.Caption := 'Não foi possível abrir o log: ' + LogFile;
end;

procedure TCadText3DDialog.CancelClick(Sender: TObject);
begin
  if FJob = nil then
    ModalResult := mrCancel
  else
  begin
    FClosing := True;
    FCancel.Enabled := False;
    FJob.Cancel;
    FStatus.Caption := 'Encerrando a espera local pela tarefa…';
  end;
end;

procedure TCadText3DDialog.CanClose(Sender: TObject; var Allow: Boolean);
begin
  Allow := FJob = nil;
  if not Allow then CancelClick(Sender);
end;

procedure TCadText3DDialog.ShowPreview;
var Candidate: TCadGeneratedMesh;
begin
  FPreview.SetModel(nil, nil);
  FPreviewRebuild.Invalidate;
  FPreviewDoc.NewPart;
  Candidate := FResult.CopyForPreview;
  try
    FPreviewDoc.AddFeature(Candidate);
  except
    Candidate.Free;
    raise;
  end;
  if FPreviewRebuild.Rebuild <> 0 then
    raise Exception.Create(Candidate.Message);
  FPreview.SetModel(FPreviewDoc, FPreviewRebuild);
  FPreview.FitAll;
  if Candidate.Message <> '' then FStatus.Caption := Candidate.Message
  else FStatus.Caption := 'Confira a prévia e clique em Inserir peça.';
end;

procedure TCadText3DDialog.CheckJob(Sender: TObject);
var Candidate: TCadGeneratedMesh;
begin
  if FJob.Finished then
  begin
    FJob.WaitFor;
    if not FClosing then
    begin
      FStatus.Caption := FJob.ErrorMessage;
      Candidate := FJob.TakeFeature;
      if Candidate <> nil then
      begin
        FreeAndNil(FResult);
        FResult := Candidate;
        case FSizeReference.ItemIndex of
          1: FResult.SizeReference := 'height';
          2: FResult.SizeReference := 'width';
          3: FResult.SizeReference := 'depth';
          else FResult.SizeReference := 'max';
        end;
        try
          ShowPreview;
        except
          on E: Exception do
          begin
            FreeAndNil(FResult);
            FStatus.Caption := E.Message;
          end;
        end;
      end;
    end;
    FreeAndNil(FJob);
    SetRunning(False);
    if FClosing then ModalResult := mrCancel;
    Exit;
  end;
  if FClosing then Exit;
  case FJob.Stage of
    2: FStatus.Caption := 'Gerando a malha 3D…';
    3: FStatus.Caption := 'Baixando e conferindo a malha…';
    4: FStatus.Caption := 'Enviando a imagem à Tripo…';
    5: FStatus.Caption := 'Convertendo a malha para STL…';
  end;
end;

function GenerateCadMesh(Owner: TComponent; var Config: TCadAIConfig; const APrompt: string): TCadGeneratedMesh;
var Dialog: TCadText3DDialog; R: Integer; Text: string;
begin
  Result := nil; Text := '';
  Dialog := TCadText3DDialog.Create(Owner, Config);
  try
    if (APrompt <> '') and (Trim(Dialog.FPrompt.Text) = '') then Dialog.PutPrompt(APrompt);
    R := Dialog.ShowModal;
    Text := Dialog.FPrompt.Text; if Dialog.FShort then Text := Dialog.FWhole;
    if R = mrOk then
    begin
      Result := Dialog.FResult;
      Dialog.FResult := nil;
    end;
    Config := Dialog.FConfig;
  finally
    Dialog.Free;
  end;
  if (R = mrRetry) and Assigned(CadMeshToScript) then CadMeshToScript(Text);
end;

end.
