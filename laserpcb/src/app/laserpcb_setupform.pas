unit laserpcb_setupform;
{$mode objfpc}{$H+}{$codepage utf8}
{ Janela Arquivo > Setup: potência (%), velocidade e passadas por tipo. }
interface
uses Classes, SysUtils, Math, Forms, Controls, StdCtrls, Dialogs,
  multisuite_controls, multisuite_icons, multisuite_numfmt, multisuite_i18n,
  laserpcb_types, laserpcb_powerest, laserpcb_setup, laserpcb_msgtr;
type
  TLaserSetupForm=class(TForm)
  private
    FPercent,FFeed,FPasses:array[TLPLayerKind] of TEdit;
    FProcess:array[TLPLayerKind] of TComboBox;
    FNote:array[TLPLayerKind] of TLabel;
    FWatts:TEdit;FApply:TCheckBox;FInput:TLPEstimateInput;
    FSetup:TLPSetup;FLoading:Boolean;
    function Text(const S:string;X,Y,W:Integer):TLabel;
    procedure Show_;
    procedure Edited(Sender:TObject);
    procedure EstimateClick(Sender:TObject);
    procedure SaveClick(Sender:TObject);
    procedure CancelClick(Sender:TObject);
  public
    constructor CreateFor(AOwner:TComponent;ASetup:TLPSetup;const AInput:TLPEstimateInput);
    destructor Destroy;override;
    { lê a tela; erro cita o tipo }
    procedure ReadFields;
    property Setup:TLPSetup read FSetup;
    property ApplyToJob:TCheckBox read FApply;
    property Watts:TEdit read FWatts;
  end;
implementation

function TLaserSetupForm.Text(const S:string;X,Y,W:Integer):TLabel;
begin
  Result:=TLabel.Create(Self);Result.Parent:=Self;Result.AutoSize:=False;Result.SetBounds(X,Y,W,20);
  Result.Caption:=S;Result.Font.Color:=clSuiteMuted;
end;

constructor TLaserSetupForm.CreateFor(AOwner:TComponent;ASetup:TLPSetup;const AInput:TLPEstimateInput);
var H:TSuiteHeader;K:TLPLayerKind;Y:Integer;L:TLabel;
  function Edit(const AName:string;X,W:Integer):TEdit;
  begin
    Result:=TEdit.Create(Self);Result.Parent:=Self;Result.Name:=AName;Result.SetBounds(X,Y,W,28);
    Result.Tag:=Ord(K);Result.OnChange:=@Edited;
  end;
  procedure Button(const AName,ACaption:string;X,W:Integer;Icon:TSuiteIconKind;Solid:Boolean;Handler:TNotifyEvent);
  var B:TSuiteButton;
  begin
    B:=TSuiteButton.Create(Self);B.Parent:=Self;B.Name:=AName;B.SetBounds(X,Y,W,34);B.Caption:=ACaption;
    if Solid then B.SetLook(sbsSolid,clSuitePrimary,Icon) else B.SetLook(sbsSoft,clSuitePrimary,Icon);
    B.OnClick:=Handler;
  end;
begin
  inherited CreateNew(AOwner);
  FLoading:=True;
  FSetup:=TLPSetup.Create;FSetup.Assign(ASetup);FInput:=AInput;
  Caption:='LaserPCB - Setup';ClientWidth:=900;ClientHeight:=640;BorderStyle:=bsDialog;
  Position:=poOwnerFormCenter;Font.Name:='Segoe UI';Font.Size:=9;Color:=clSuiteSurface;
  H:=TSuiteHeader.Create(Self);H.Parent:=Self;H.Align:=alTop;H.Height:=60;
  H.Setup('Setup','Potência, velocidade e passadas usadas ao indicar o tipo da camada',sikFlame);
  Text('Tipo',20,76,220);Text('Potência (%)',250,76,100);Text('Velocidade (mm/min)',360,76,130);
  Text('Passadas',500,76,80);Text('O que o laser retira',590,76,150);
  Y:=98;
  for K:=Low(K) to High(K) do
  begin
    L:=Text(SuiteTr(LayerKindName(K)),20,Y+5,225);L.Font.Color:=clSuiteText;
    FPercent[K]:=Edit('Percent'+IntToStr(Ord(K)),250,90);
    FFeed[K]:=Edit('Feed'+IntToStr(Ord(K)),360,110);
    FPasses[K]:=Edit('Passes'+IntToStr(Ord(K)),500,70);
    FNote[K]:=Text('',750,Y+5,140);
    if K in [lkTrackTop,lkTrackBottom] then
    begin
      FProcess[K]:=TComboBox.Create(Self);FProcess[K].Parent:=Self;FProcess[K].Name:='Process'+IntToStr(Ord(K));
      FProcess[K].SetBounds(590,Y,150,28);FProcess[K].Style:=csDropDownList;FProcess[K].Tag:=Ord(K);
      FProcess[K].Items.Add(SuiteTr('Tinta sobre o cobre'));FProcess[K].Items.Add(SuiteTr('Cobre, direto'));
      FProcess[K].OnChange:=@Edited;
    end;
    Inc(Y,36);
  end;
  L:=Text('Não há valor universal: dependem do seu laser, do foco e do material. Zero = não definido. '+
    'Teste num retalho antes da placa. Laser de diodo azul dificilmente corta ou fura placa cobreada; nesse caso use o RouterPCB.',20,Y+6,860);
  L.WordWrap:=True;L.Height:=40;Inc(Y,52);
  Text('Potência óptica do laser (W)',20,Y+5,190);FWatts:=Edit('SetupWatts',215,80);
  FWatts.OnChange:=nil;FWatts.Text:=FloatToStr(AInput.OpticalW,InvariantFS);
  Button('SetupEstimate','Estimar pela potência do laser',310,280,sikWand,False,@EstimateClick);Inc(Y,50);
  FApply:=TCheckBox.Create(Self);FApply.Parent:=Self;FApply.Name:='SetupApply';FApply.SetBounds(20,Y+6,420,24);
  FApply.Caption:='Aplicar também nas camadas deste trabalho';FApply.Checked:=True;
  Button('SetupSave','Salvar Setup',560,160,sikSave,True,@SaveClick);
  Button('SetupCancel','Cancelar',730,150,sikClose,False,@CancelClick);
  ClientHeight:=Y+50;
  FLoading:=False;Show_;
  SuiteTranslateForm(Self);
end;

destructor TLaserSetupForm.Destroy;
begin FSetup.Free;inherited Destroy;end;

procedure TLaserSetupForm.Show_;
var K:TLPLayerKind;
begin
  FLoading:=True;
  try
    for K:=Low(K) to High(K) do
    begin
      FPercent[K].Text:=FloatToStr(FSetup.Items[K].Percent,InvariantFS);
      FFeed[K].Text:=FloatToStr(FSetup.Items[K].Feed,InvariantFS);
      FPasses[K].Text:=IntToStr(FSetup.Items[K].Passes);
      if FProcess[K]<>nil then FProcess[K].ItemIndex:=EnsureRange(Ord(FSetup.Items[K].Process),0,1);
      if not FSetup.Defined(K) then FNote[K].Caption:=SuiteTr('não definido')
      else if FSetup.Items[K].Estimated then FNote[K].Caption:=SuiteTr('estimado, testar')
      else FNote[K].Caption:='';
    end;
  finally FLoading:=False;end;
end;

procedure TLaserSetupForm.Edited(Sender:TObject);
var K:TLPLayerKind;
begin
  if FLoading then Exit;
  K:=TLPLayerKind(TComponent(Sender).Tag);
  FSetup.Items[K].Estimated:=False;FNote[K].Caption:='';
end;

procedure TLaserSetupForm.ReadFields;
var K:TLPLayerKind;V,F:Double;N:Integer;
begin
  for K:=Low(K) to High(K) do
  begin
    if not TryParseFloat(FPercent[K].Text,V) or not (V>=0) or not (V<=100) then
      raise Exception.Create(SuiteTr(LayerKindName(K))+SuiteTr(': potência deve estar entre 0 e 100%.'));
    if not TryParseFloat(FFeed[K].Text,F) or not (F>=0) or not (F<=100000) then
      raise Exception.Create(SuiteTr(LayerKindName(K))+SuiteTr(': velocidade inválida.'));
    if not TryStrToInt(Trim(FPasses[K].Text),N) or (N<1) or (N>1000) then
      raise Exception.Create(SuiteTr(LayerKindName(K))+SuiteTr(': use de 1 a 1000 passadas.'));
    if (V>0)<>(F>0) then raise Exception.Create(SuiteTr(LayerKindName(K))+SuiteTr(': informe potência e velocidade, ou deixe as duas em zero.'));
    FSetup.Items[K].Percent:=V;FSetup.Items[K].Feed:=F;FSetup.Items[K].Passes:=N;
    if FProcess[K]<>nil then FSetup.Items[K].Process:=TLaserProcess(FProcess[K].ItemIndex);
  end;
end;

procedure TLaserSetupForm.EstimateClick(Sender:TObject);
var W:Double;Skipped:string;
begin
  try
    if not TryParseFloat(FWatts.Text,W) or not (W>0) or not (W<=1000) then
      raise Exception.Create(SuiteTr('Informe a potência óptica do laser em W (não é a potência elétrica).'));
    ReadFields;FInput.OpticalW:=W;
    Skipped:=FSetup.Estimate(FInput);Show_;
    if Skipped<>'' then MessageDlg(SuiteTr('Sem estimativa viável'),SuiteTr('Estes tipos ficaram como estavam:')+Skipped,mtWarning,[mbOK],0);
  except on E:Exception do MessageDlg(SuiteTr('Setup'),LPTrBackendMessage(E.Message),mtWarning,[mbOK],0);end;
end;

procedure TLaserSetupForm.SaveClick(Sender:TObject);
begin
  try ReadFields;ModalResult:=mrOK;
  except on E:Exception do MessageDlg(SuiteTr('Setup'),LPTrBackendMessage(E.Message),mtWarning,[mbOK],0);end;
end;
procedure TLaserSetupForm.CancelClick(Sender:TObject);
begin ModalResult:=mrCancel;end;
end.
