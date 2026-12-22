{ Setup por tipo, ferramentas de corte e furo, e frente/verso. }

procedure TLaserPCBForm.LoadSetup;
begin
  Setup.Clear;
  try Setup.LoadFromFile(LPSetupFile);
  except on E:Exception do begin Setup.Clear;Log.Lines.Add(LPTrBackendMessage(E.Message));end;end;
end;

{ Valores do Setup nas camadas que ainda nao tem os seus. }
procedure TLaserPCBForm.FillNewLayers;
var I:Integer;
begin
  for I:=0 to P.OperationCount-1 do
    if (P.Operation(I).Power=0) and (P.Operation(I).Feed=0) then LPApplySetup(P,Setup,P.Operation(I));
end;

procedure TLaserPCBForm.SetupClick(Sender:TObject);
var F:TLaserSetupForm;In_:TLPEstimateInput;I,N:Integer;V:Double;
begin
  try
    CommitLayerEditor;
    In_:=Default(TLPEstimateInput);
    In_.Source:=TLPLaserSource(EnsureRange(P.Profile.LaserSource,0,Ord(High(TLPLaserSource))));
    In_.OpticalW:=Number(OpticalPower,SuiteTr('Potencia optica'));In_.SpotMM:=Number(Spot,SuiteTr('Feixe'));
    In_.CopperUM:=P.Profile.CopperUM;In_.BoardMM:=P.Profile.BoardMM;In_.MaxFeed:=P.Profile.MaxFeed;
    In_.CopperEv:=P.Profile.CopperEv;In_.CutEv:=P.Profile.CutEv;
    F:=TLaserSetupForm.CreateFor(Self,Setup,In_);
    try
      if F.ShowModal<>mrOK then Exit;
      F.Setup.SaveToFile(LPSetupFile);
      Setup.Assign(F.Setup);
      if TryParseFloat(F.Watts.Text,V) and (V>0) then
      begin FUpdating:=True;try OpticalPower.Text:=FloatToStr(V,InvariantFS);finally FUpdating:=False;end;end;
      N:=0;
      if F.ApplyToJob.Checked then
      begin
        P.Profile.SMax:=Number(SMax,'S-max');
        for I:=0 to P.OperationCount-1 do if LPApplySetup(P,Setup,P.Operation(I)) then Inc(N);
      end;
      LoadLayerEditor;Layers.Invalidate;
      if N>0 then SettingsChanged(nil);
      Status.Caption:=Format(SuiteTr('Setup salvo. Aplicado em %d camada(s) deste trabalho.'),[N]);
    finally F.Free;end;
  except on E:Exception do ShowError(E);end;
end;

{ Indicar o tipo ajusta processo, face e os valores do Setup. }
procedure TLaserPCBForm.KindChanged(Sender:TObject);
var Op:TLPOperation;K:TLPLayerKind;
begin
  if FUpdating then Exit;
  Op:=SelectedOperation;
  if (Op=nil) or (KindBox.ItemIndex<0) then Exit;
  { gravar o editor repoe a lista: le o tipo antes }
  K:=TLPLayerKind(KindBox.ItemIndex);CommitLayerEditor;
  try
    LPSetKind(P,Op,K);UseSetup(Op,K);
  except on E:Exception do begin LoadLayerEditor;ShowError(E);end;end;
end;

procedure TLaserPCBForm.UseSetup(Op:TLPOperation;K:TLPLayerKind);
var Ok:Boolean;
begin
  P.Profile.SMax:=Number(SMax,'S-max');
  Ok:=LPApplySetup(P,Setup,Op);
  { valores de outro tipo nao podem ficar: potencia de corte numa trilha estraga a placa }
  if not Ok then begin Op.Power:=0;Op.Feed:=0;Op.Estimated:=False;Op.FollowTrack:=K=lkHoleMark;P.FollowTrackValues;end;
  LoadLayerEditor;Layers.Invalidate;SettingsChanged(nil);
  if Ok then Status.Caption:=Format(SuiteTr('%s: %.0f%%, %.0f mm/min, do Setup.'),[SuiteTr(LayerKindName(K)),Setup.Items[K].Percent,Setup.Items[K].Feed],InvariantFS)
  else if Op.FollowTrack then Status.Caption:=SuiteTr(LayerKindName(K))+SuiteTr(': usa a mesma potência e velocidade da trilha.')
  else Status.Caption:=SuiteTr(LayerKindName(K))+' '+SuiteTr('sem valores. Defina a potência e a velocidade em Arquivo > Setup.');
end;

{ Botoes Cortar a placa / Furar a placa: usa a camada desse tipo ou cria uma. }
procedure TLaserPCBForm.KindToolClick(Sender:TObject);
var K:TLPLayerKind;Op:TLPOperation;I,At:Integer;Convert:Boolean;
begin
  Convert:=False;K:=TLPLayerKind(TComponent(Sender).Tag);Op:=nil;At:=-1;
  try
    SyncDesign;CommitLayerEditor;
    for I:=0 to P.OperationCount-1 do if LPKindOf(P,P.Operation(I))=K then begin At:=I;Break;end;
    { furar: a camada automatica de furos passa a cortar, em vez de marcar e cortar }
    if (At<0) and (K=lkHoleCut) then
      for I:=0 to P.OperationCount-1 do
        if (P.Operation(I).Mode=cmDrillMarks) and P.Operation(I).FollowTrack then begin At:=I;Convert:=True;Break;end;
    if At>=0 then begin Op:=P.Operation(At);LPSetKind(P,Op,K);end
    else
    begin
      Op:=P.AddOperation(cmIsolation,'',0);At:=P.OperationCount-1;
      try LPSetKind(P,Op,K);except FEditOp:=nil;P.DeleteOperation(At);raise;end;
    end;
    Op.Output:=True;Op.Show:=True;
    { o corte e sempre o ultimo; os furos ficam antes dele }
    if K=lkBoardCut then while At<P.OperationCount-1 do begin P.MoveOperation(At,1);Inc(At);end
    else while (At>0) and (P.Operation(At-1).Mode=cmOutline) do begin P.MoveOperation(At,-1);Dec(At);end;
    FEditOp:=nil;Layers.Selected:=At;FEditOp:=Op;
    if Convert or (Op.Power=0) or (Op.Feed=0) then UseSetup(Op,K)
    else begin LoadLayerEditor;Layers.Invalidate;SettingsChanged(nil);Status.Caption:=SuiteTr(LayerKindName(K))+' '+SuiteTr('ligado, com os valores que a camada já tinha.');end;
    FocusPage(3);
  except on E:Exception do ShowError(E);end;
end;

{ Projeto antigo ou camada desligada: nao gerar a placa sem os furos sem avisar. }
function TLaserPCBForm.CheckHoles:Boolean;
var A:Integer;Msg:string;
begin
  Result:=True;
  if not P.HolesLeftOut then Exit;
  Msg:=Format(SuiteTr('Esta placa tem %d furos, mas a Saída da camada de furos está desligada.'),[P.Drills.HoleCount])+LineEnding+LineEnding+
    SuiteTr('Sim: incluir os furos.')+LineEnding+SuiteTr('Não: gerar sem os furos.');
  if Assigned(OnAskHoles) then A:=OnAskHoles(Msg)
  else A:=MessageDlg(SuiteTr('Furos da placa'),Msg,mtConfirmation,[mbYes,mbNo,mbCancel],0);
  if A=mrYes then begin P.IncludeHoles;FEditOp:=nil;Layers.Selected:=Layers.Selected;LoadLayerEditor;Layers.Invalidate;end
  else Result:=A=mrNo;
end;

procedure TLaserPCBForm.TwoFaceChanged(Sender:TObject);
var V:Double;
begin
  if FUpdating then Exit;
  P.TwoFaces:=TwoFaceBox.Checked;
  if TryParseFloat(StockXEdit.Text,V) and FiniteNumber(V) then P.StockX:=V;
  if TryParseFloat(StockWEdit.Text,V) and FiniteNumber(V) and (V>=0) then P.StockWidth:=V;
  StockXEdit.Enabled:=P.TwoFaces;StockWEdit.Enabled:=P.TwoFaces;
  FExportedFile:='';SendButton.Enabled:=False;
end;

procedure TLaserPCBForm.LoadTwoFace;
begin
  FUpdating:=True;
  try
    TwoFaceBox.Checked:=P.TwoFaces;StockXEdit.Text:=FloatToStr(P.StockX,InvariantFS);
    StockWEdit.Text:=FloatToStr(P.StockWidth,InvariantFS);
    StockXEdit.Enabled:=P.TwoFaces;StockWEdit.Enabled:=P.TwoFaces;
  finally FUpdating:=False;end;
end;

function TLaserPCBForm.TwoFaceProgram:TStringList;
begin
  StockChecked;SyncDesign;ReadSettings;Log.Clear;
  if not CheckDesign(Log.Lines) then raise Exception.Create(Trim(Log.Lines.Text));
  try Result:=LPTwoFaceProgram(P);
  finally
    { a previa volta a face da tela }
    try P.GenerateOperations;except end;
    View.Invalidate;Layers.Invalidate;
  end;
end;

procedure TLaserPCBForm.StockChecked;
begin
  Number(StockXEdit,SuiteTr('Borda esquerda da chapa'));
  if Number(StockWEdit,SuiteTr('Largura da chapa'))<0 then raise Exception.Create(SuiteTr('Largura da chapa inválida.'));
end;

procedure TLaserPCBForm.TwoFaceMenuClick(Sender:TObject);
begin
  TwoFaceBox.Checked:=True;P.TwoFaces:=True;LoadTwoFace;FocusPage(4);ExportClick(Sender);
end;

function TLaserPCBForm.Design3DDoc:TMPDocument;
begin
  if P.HasSVG or(P.Width<=0)or(P.Height<=0) then
    raise Exception.Create(SuiteTr('Crie uma placa no botao Placas ou importe Gerber antes da vista 3D.'));
  SyncDesign;
  Result:=TMPDocument.Create;
  try
    { o circuito salvo no projeto (componentes, trilhas e areas) }
    if P.ComponentSetJSON<>'' then LPLoadPCBDesign(Result,DesignLib,P.ComponentSetJSON);
    Result.BoardW:=P.Width;Result.BoardH:=P.Height;
    if FProjectFile<>'' then Result.Name:=ChangeFileExt(ExtractFileName(FProjectFile),'');
  except Result.Free;raise;end;
end;

procedure TLaserPCBForm.Export3DClick(Sender:TObject);
var Doc:TMPDocument;S:string;
begin
  try
    Doc:=Design3DDoc;
    try S:=MPExport3DDialog(Self,Doc,bfBareCopper);finally Doc.Free;end;
    if S<>'' then Status.Caption:=SuiteTr('Modelo 3D exportado:')+' '+ExtractFileName(S);
  except on E:Exception do ShowError(E);end;
end;
