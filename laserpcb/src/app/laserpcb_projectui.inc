{ Barra de menu: Arquivo, Exportar, Ferramentas, Sobre e Sair. }
procedure TLaserPCBForm.BuildMenu;
var Main:TMainMenu;Root:TMenuItem;
  procedure Top(const ACaption:string;Handler:TNotifyEvent=nil);
  begin Root:=TMenuItem.Create(Main);Root.Caption:=ACaption;Root.OnClick:=Handler;Main.Items.Add(Root);end;
  procedure Add(const ACaption:string;Handler:TNotifyEvent;Key:TShortCut=0;ATag:Integer=0);
  var M:TMenuItem;
  begin
    M:=TMenuItem.Create(Main);M.Caption:=ACaption;M.OnClick:=Handler;M.ShortCut:=Key;M.Tag:=ATag;Root.Add(M);
  end;
begin
  Main:=TMainMenu.Create(Self);
  Top('Arquivo');
  Add('Novo trabalho',@NewClick,ShortCut(VK_N,[ssCtrl]));
  Add('Abrir projeto...',@OpenProjectClick,ShortCut(VK_O,[ssCtrl]));
  Add('Salvar',@SaveProjectClick,ShortCut(VK_S,[ssCtrl]));
  Add('Salvar como...',@SaveProjectAsClick,ShortCut(VK_S,[ssCtrl,ssShift]));
  Add('-',nil);
  Add('Importar arquivos...',@OpenClick);
  Top('Exportar');
  Add('MultiPhysics',@PhysicsClick);
  Add('MakeRouter',@ExportRouterClick);
  { desligado ate o MNote2 da suite saber receber a placa }
  Add('MNote2',nil);Root.Items[2].Enabled:=False;
  Add('-',nil);
  Add('Exportar modelo 3D...',@Export3DClick);
  Top('Ferramentas');
  Add('Setup...',@SetupClick);
  Add('Cortar a placa',@KindToolClick,0,Ord(lkBoardCut));
  Add('Furar a placa',@KindToolClick,0,Ord(lkHoleCut));
  Add('Gerar frente e verso...',@TwoFaceMenuClick);
  Top('Sobre',@AboutClick);
  Top('Sair',@ExitClick);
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

{ Contorno e furos em DXF, com o canto da placa em 0,0 (vista de cima). }
function TLaserPCBForm.OutlineDXF:string;
var O:TMPOutlines;H:TMPDxfHoles;Contour:TLPPaths;I,J,N:Integer;
begin
  SyncDesign;
  if (P.SourceCount=0) or (P.Width<=0) or (P.Height<=0) then
    raise Exception.Create(SuiteTr('Crie ou importe uma placa antes de exportar o contorno.'));
  O:=nil;H:=nil;Contour:=P.OutlinePaths;
  for I:=0 to High(Contour) do if Length(Contour[I])>1 then
  begin
    N:=Length(O);SetLength(O,N+1);SetLength(O[N],Length(Contour[I]));
    for J:=0 to High(Contour[I]) do O[N][J]:=MPPoint(Contour[I][J].X-P.OriginX,Contour[I][J].Y-P.OriginY);
  end;
  if O=nil then begin SetLength(O,1);O[0]:=MPRectOutline(P.Width,P.Height);end;
  SetLength(H,P.Drills.HoleCount);
  for I:=0 to High(H) do
  begin
    H[I].X:=P.Drills.Holes[I].X-P.OriginX;H[I].Y:=P.Drills.Holes[I].Y-P.OriginY;H[I].X2:=H[I].X;H[I].Y2:=H[I].Y;
    if P.Drills.Holes[I].Slot then
    begin H[I].X2:=P.Drills.Holes[I].X2-P.OriginX;H[I].Y2:=P.Drills.Holes[I].Y2-P.OriginY;end;
    H[I].Diameter:=P.Drills.Tools[P.Drills.Holes[I].Tool].Diameter;
  end;
  Result:=MPOutlineDXF(O,H);
end;

{ Analise das ligacoes e programa rodando na placa, a partir do projeto salvo. }
procedure TLaserPCBForm.PhysicsClick(Sender:TObject);
begin
  try
    SyncDesign;
    if P.ComponentSetJSON='' then
      raise Exception.Create(SuiteTr('Este projeto nao tem circuito: Gerber e SVG nao dizem quais sao os componentes. Abra a placa do MakePCB (.mpcb) ou desenhe o circuito.'));
    if (FProjectFile='') or ProjectModified then
    begin
      if (FProjectFile<>'') and (MessageDlg('LaserPCB',SuiteTr('Salvar as alteracoes do projeto?'),mtConfirmation,[mbYes,mbCancel],0)<>mrYes) then Exit;
      if not SaveProject(False) then Exit;
    end;
    if LaunchFile(stiMultiPhysics,ExpandFileName(FProjectFile)) then
      Status.Caption:=SuiteTr('Placa aberta no MultiPhysics.');
  except on E:Exception do ShowError(E);end;
end;

procedure TLaserPCBForm.ExportRouterClick(Sender:TObject);
var D:TSaveDialog;S:TStringList;
begin
  S:=TStringList.Create;D:=TSaveDialog.Create(Self);
  try
    try
      S.Text:=OutlineDXF;
      D.Filter:=SuiteTr('Contorno e furos (*.dxf)|*.dxf');D.DefaultExt:='dxf';D.Options:=D.Options+[ofOverwritePrompt];
      if FProjectFile<>'' then D.FileName:=ChangeFileExt(FProjectFile,'')+'-contorno.dxf' else D.FileName:='placa-contorno.dxf';
      if not D.Execute then Exit;
      S.SaveToFile(D.FileName);
      if LaunchFile(stiMakeRouter,ExpandFileName(D.FileName)) then
        Status.Caption:=SuiteTr('Contorno e furos abertos no MakeRouter.');
    except on E:Exception do ShowError(E);end;
  finally D.Free;S.Free;end;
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
