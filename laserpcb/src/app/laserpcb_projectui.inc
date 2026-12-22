{ Menu Arquivo: abrir, salvar e Sobre. }
procedure TLaserPCBForm.BuildMenu;
var Main:TMainMenu;Root:TMenuItem;
  procedure Add(const ACaption:string;Handler:TNotifyEvent;Key:TShortCut=0;ATag:Integer=0);
  var M:TMenuItem;
  begin
    M:=TMenuItem.Create(Main);M.Caption:=ACaption;M.OnClick:=Handler;M.ShortCut:=Key;M.Tag:=ATag;Root.Add(M);
  end;
begin
  Main:=TMainMenu.Create(Self);
  Root:=TMenuItem.Create(Main);Root.Caption:='Arquivo';Main.Items.Add(Root);
  Add('Novo trabalho',@NewClick,ShortCut(VK_N,[ssCtrl]));
  Add('Abrir projeto...',@OpenProjectClick,ShortCut(VK_O,[ssCtrl]));
  Add('Salvar',@SaveProjectClick,ShortCut(VK_S,[ssCtrl]));
  Add('Salvar como...',@SaveProjectAsClick,ShortCut(VK_S,[ssCtrl,ssShift]));
  Add('-',nil);
  Add('Importar arquivos...',@OpenClick);
  Add('Exportar modelo 3D...',@Export3DClick);
  Add('-',nil);
  Add('Setup...',@SetupClick);
  Add('Cortar a placa',@KindToolClick,0,Ord(lkBoardCut));
  Add('Furar a placa',@KindToolClick,0,Ord(lkHoleCut));
  Add('Gerar frente e verso...',@TwoFaceMenuClick);
  Add('-',nil);
  Add('Sobre o LaserPCB',@AboutClick);
  Add('Sair',@ExitClick);
  Menu:=Main;
end;

{ Leva para o projeto o que ainda esta so nos campos da tela. }
function TLaserPCBForm.CurrentProjectText:string;
begin
  SyncDesign;ReadSettings;Result:=LPProjectText(P);
end;

procedure TLaserPCBForm.MarkSaved(const FileName:string);
begin
  FProjectFile:=FileName;
  if FileName='' then Caption:='LaserPCB - MultiSuite' else Caption:='LaserPCB - '+ExtractFileName(FileName);
  FSavedText:='';
  if (P.SourceCount>0) or P.HasSVG then
    try FSavedText:=CurrentProjectText;except end; { campo invalido: conta como alterado }
end;

function TLaserPCBForm.ProjectModified:Boolean;
begin
  if (P.SourceCount=0) and not P.HasSVG then Exit(False);
  try Result:=CurrentProjectText<>FSavedText;except Result:=True;end;
end;

function TLaserPCBForm.CanDiscard:Boolean;
begin
  Result:=True;
  if not ConfirmUnsaved or not ProjectModified then Exit;
  case MessageDlg('LaserPCB',SuiteTr('Salvar as alteracoes do projeto?'),mtConfirmation,[mbYes,mbNo,mbCancel],0) of
    mrYes:Result:=SaveProject(False);
    mrNo:Result:=True;
  else Result:=False;end;
end;

function TLaserPCBForm.SaveProjectTo(const FileName:string):Boolean;
begin
  Result:=False;
  try
    if (P.SourceCount>0) or P.HasSVG then CurrentProjectText;
    LPSaveProject(FileName,DesignLib,P);
    MarkSaved(FileName);
    Status.Caption:=SuiteTr('Projeto salvo:')+' '+ExtractFileName(FileName);Result:=True;
  except on E:Exception do ShowError(E);end;
end;

function TLaserPCBForm.SaveProject(AskName:Boolean):Boolean;
var D:TSaveDialog;
begin
  if not AskName and (FProjectFile<>'') then Exit(SaveProjectTo(FProjectFile));
  Result:=False;
  if (P.SourceCount=0) and not P.HasSVG then
  begin Status.Caption:=SuiteTr('Crie ou importe uma placa antes de salvar o projeto.');Exit;end;
  D:=TSaveDialog.Create(Self);
  try
    D.Filter:=SuiteTr('Projeto LaserPCB (*.lpcb)|*.lpcb');D.DefaultExt:='lpcb';D.Options:=D.Options+[ofOverwritePrompt];
    D.FileName:=FProjectFile;
    if D.Execute then Result:=SaveProjectTo(D.FileName);
  finally D.Free;end;
end;

procedure TLaserPCBForm.SaveProjectClick(Sender:TObject);
begin SaveProject(False);end;
procedure TLaserPCBForm.SaveProjectAsClick(Sender:TObject);
begin SaveProject(True);end;

procedure TLaserPCBForm.OpenProjectClick(Sender:TObject);
var D:TOpenDialog;
begin
  D:=TOpenDialog.Create(Self);
  try
    D.Filter:=SuiteTr('Projetos (*.lpcb;*.mpcb)|*.lpcb;*.mpcb|Projeto LaserPCB (*.lpcb)|*.lpcb|Circuito PCB (*.mpcb)|*.mpcb');
    D.Options:=D.Options+[ofFileMustExist];
    if D.Execute and CanDiscard then OpenFile(D.FileName);
  finally D.Free;end;
end;

procedure TLaserPCBForm.LoadProjectFile(const FileName:string);
begin
  FEditOp:=nil;
  LPOpenProject(FileName,DesignLib,P,DesignDoc);
  DesignEditor.CancelOperation;DesignEditor.Visible:=False;View.Visible:=True;
  FDesignDirty:=False;FDesignStamp:=P.ComponentSetJSON;
  DesignEditor.Doc:=DesignDoc;DesignEditor.ClearHistory;
  FUpdating:=True;
  try
    BedW.Text:=FloatToStr(P.Layout.BedWidth,InvariantFS);BedH.Text:=FloatToStr(P.Layout.BedHeight,InvariantFS);
    Margin.Text:=FloatToStr(P.Layout.Margin,InvariantFS);Spacing.Text:=FloatToStr(P.Layout.Spacing,InvariantFS);
    Spot.Text:=FloatToStr(P.Profile.SpotMM,InvariantFS);SMax.Text:=FloatToStr(P.Profile.SMax,InvariantFS);
    OpticalPower.Text:=FloatToStr(P.Profile.OpticalPowerW,InvariantFS);
    Res.Text:=FloatToStr(P.Resolution,InvariantFS);Mirror.Checked:=P.MirrorBottom;
    DrillMin.Text:=FloatToStr(P.DrillFilter.MinDiameter,InvariantFS);
    DrillMax.Text:=FloatToStr(P.DrillFilter.MaxDiameter,InvariantFS);
    DrillPTH.Checked:=P.DrillFilter.IncludePlated;DrillNPTH.Checked:=P.DrillFilter.IncludeNonPlated;
    Layers.Selected:=-1;SourceBox.ItemIndex:=-1;
  finally FUpdating:=False;end;
  { as camadas vem do arquivo: nao recriar as que o usuario excluiu }
  FKeepLayers:=True;
  try RefreshSources;finally FKeepLayers:=False;end;
  RefreshSelection(nil);
  LoadTwoFace;Log.Lines.Assign(P.Warnings);LPTrBackendLines(Log.Lines);FocusPage(0);
  if not P.HasSVG then P.RebuildMasks;
  View.Invalidate;
  State.Caption:=SuiteTr('Aguardando validacao');State.DotColor:=clSuiteWarning;
  Summary.Caption:=SuiteTr('Atualize as trajetorias para ver o resumo.');Estimate.Caption:='';
end;

procedure TLaserPCBForm.AboutClick(Sender:TObject);
var V:TVersionQuad;Version:string;
begin
  Version:='';
  try if GetProgramVersion(V) then Version:=VersionQuadToStr(V);except end;
  MessageDlg(SuiteTr('Sobre o LaserPCB'),
    SuiteTr('LaserPCB - Maurinsoft / MultiSuite')+LineEnding+
    SuiteTr('Preparacao de placas de circuito impresso para laser.')+LineEnding+LineEnding+
    SuiteTr('Versao:')+' '+Version+LineEnding+SuiteTr('Compilacao:')+' '+{$I %DATE%}+' '+{$I %TIME%}+LineEnding+
    SuiteTr('Executavel:')+' '+ParamStr(0),mtInformation,[mbOK],0);
end;

procedure TLaserPCBForm.ExitClick(Sender:TObject);
begin Close;end;
procedure TLaserPCBForm.FormCloseQuery(Sender:TObject;var CanClose:Boolean);
begin CanClose:=CanDiscard;end;
