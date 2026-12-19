unit multicad_propman;

{ MultiCAD - PropertyManager (ARCHITECTURE 3B): painel de parametros da
  operacao em edicao, com OK / Cancelar no topo como no SolidWorks.

  Extrusao e corte: De, Direcao 1 (condicao final, inverter, profundidade,
  alvo, deslocamento, inclinacao), Direcao 2, Recurso fino, Mesclar /
  Inverter lado a cortar. Revolucao: eixo, condicao, angulo, Direcao 2.
  Plano: tipo, referencias, distancia/angulo, inverter, quantidade.

  Campos de referencia (fundo rosa quando ativos) recebem o que for
  clicado na vista (SetPickedRef). Campos numericos aceitam expressoes
  ("80/2", "1in", "D1@Esboço1"); invalido fica vermelho e nao aplica.
  Cada mudanca dispara OnChange (a janela reconstroi = previa ao vivo). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Controls, StdCtrls, ExtCtrls, ComCtrls, Forms, Graphics,
  multicad_types, multicad_units, multicad_document, multicad_feature,
  multicad_refgeom, multicad_extrude, multicad_revolve, multicad_hole, multicad_pattern,
  multicad_blend, multicad_sketch, multicad_threadop, multicad_gears, multicad_gear,
  multicad_threads, multicad_sweepop, multicad_scale, multicad_loft, multicad_draft, multicad_rib, multisuite_controls,
  multisuite_icons, multicad_log;

type
  TCadPropManager = class(TCustomPanel)
  private
    FDoc: TCadDocument;
    FFeature: TCadFeature;
    FIsNew: Boolean;
    FTitle: TLabel;
    FMsg: TLabel;
    FOk, FCancel: TSuiteButton;
    FBox: TScrollBox;
    FY: Integer;
    FUpdating: Boolean;
    FActiveRef: TEdit;
    FOnChange, FOnOK, FOnCancel: TNotifyEvent;
    { extrusao }
    cbStart, cbEnd1, cbEnd2, cbThin: TComboBox;
    edStartRef, edStartOff, edDepth1, edTarget1, edOff1, edDraft1, edDepth2,
      edTarget2, edThin1, edThin2: TEdit;
    ckDraftRev, ckRibFlip, ckRev1, ckDraft1, ckDraftOut1, ckDir2, ckRev2, ckThin, ckMerge, ckFlip, ckThinRev: TCheckBox;
    FEndMap1, FEndMap2: array of TCadEndCondition;
    { revolucao }
    edAxis, edAngle, edAngle2: TEdit;
    cbCond: TComboBox;
    ckRevR, ckDir2R: TCheckBox;
    { varredura }
    edSwProfile, edSwPath, edSwDia, edSwInner: TEdit;
    ckSwCircular: TCheckBox;
    { plano }
    cbPlaneType, cbAxisType: TComboBox;
    edRef: array[0..2] of TEdit;
    edDist, edPlaneAngle, edCount: TEdit;
    ckPlaneFlip: TCheckBox;
    { furo }
    cbHoleType, cbHoleSize, cbHoleFit, cbHoleEnd: TComboBox;
    edHoleDia, edHoleDepth, edThreadLen: TEdit;
    ckHoleFine, ckHoleTip, ckHoleRev: TCheckBox;
    lbHoleInfo: TLabel;
    { padroes e espelho }
    edSeeds, edDirA, edDirB, edSpacA, edSpacB, edCountA, edCountB, edPatAngle, edMirrorPlane: TEdit;
    ckRevA, ckRevB, ckUseB, ckEqual: TCheckBox;
    { rosca }
    edThFace, edThDia, edThPitch, edThLen, edThOff, edThClr: TEdit;
    cbThSize: TComboBox;
    ckThFine, ckThFlip, ckThLeft: TCheckBox;
    lbInfo: TLabel;
    { engrenagem }
    cbGKind, cbGTeeth: TComboBox;
    edGMod, edGCount, edGPress, edGHelix, edGWidth, edGShift, edGBack, edGBore, edGKeyW,
      edGKeyD, edGOuter, edGRackH, edGPlane, edGCenter, edGAngle, edGOff: TEdit;
    ckGLeft, ckGRev, ckGMerge: TCheckBox;
    { filete, chanfro e casca }
    lbItems: TListBox;
    FItemRefs: TStringList;
    FListActive: Boolean;
    edBlendR, edChD1, edChD2, edChAng, edShellT, edDraftAngle, edRibT: TEdit;
    cbChMode: TComboBox;
    ckChFlip, ckShellOut: TCheckBox;
    { redimensionar (escala) }
    pcScale: TPageControl;
    edScaleTarget, edScaleX, edScaleY, edScaleZ, edScalePct: TEdit;
    FScaleOrigDX, FScaleOrigDY, FScaleOrigDZ: Double;
    procedure BuildScale(S: TCadScale);
    procedure BuildDraft(F: TCadDraft);
    procedure BuildRib(F: TCadRib);
    procedure ReadRib(F: TCadRib);
    procedure ReadDraft(F: TCadDraft);
    procedure ReadScale(S: TCadScale);
    procedure ScaleTabChanged(Sender: TObject);
    procedure ScaleResetClick(Sender: TObject);
    procedure BuildThread(T: TCadModelThread);
    procedure ReadThread(T: TCadModelThread);
    procedure BuildGear(G: TCadGear);
    procedure ReadGear(G: TCadGear);
    procedure UpdateGearInfo(G: TCadGear);
    procedure BuildBlend(F: TCadFeature);
    procedure ReadBlend(F: TCadFeature);
    procedure AddItemList(const ACaption: string; const Refs: TCadStrArray);
    procedure ListEnter(Sender: TObject);
    procedure RemoveItemClick(Sender: TObject);
    procedure ClearItemsClick(Sender: TObject);
    procedure ItemsKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure BuildHole(H: TCadHole);
    procedure ReadHole(H: TCadHole);
    procedure BuildPattern(P: TCadPatternBase);
    procedure ReadPattern(P: TCadPatternBase);
    function SeedNames(P: TCadPatternBase): string;
    procedure Clear;
    function NewLabel(const S: string; Bold: Boolean = False): TLabel;
    procedure Section(const S: string);
    function AddCombo(const ACaption: string; const Items: array of string; AIndex: Integer): TComboBox;
    function AddCheck(const ACaption: string; AChecked: Boolean): TCheckBox;
    function AddEdit(const ACaption, AText: string): TEdit;
    function AddRef(const ACaption, AText: string): TEdit;
    function KeyEdit(E: TEdit; const AKey: string): TEdit;
    procedure Changed(Sender: TObject);
    procedure RefEnter(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    function Num(E: TEdit; out V: Double): Boolean;
    procedure ReadExtrude(X: TCadExtrude);
    procedure ReadRevolve(R: TCadRevolve);
    procedure ReadPlane(P: TCadPlane);
    procedure ReadAxis(A: TCadAxis);
    procedure ReadLoft(L: TCadLoft);
    procedure EnableExtrude(X: TCadExtrude);
    procedure BuildExtrude(X: TCadExtrude);
    procedure BuildRevolve(R: TCadRevolve);
    procedure BuildSweep(W: TCadSweep);
    procedure ReadSweep(W: TCadSweep);
    procedure BuildPlane(P: TCadPlane);
    procedure BuildAxis(A: TCadAxis);
    procedure BuildLoft(L: TCadLoft);
    procedure SetActiveRef(E: TEdit);
  public
    constructor Create(AOwner: TComponent); override;
    { Monta o painel para a operacao. AIsNew: Cancelar apaga a operacao. }
    procedure Edit(ADoc: TCadDocument; F: TCadFeature; AIsNew: Boolean);
    { Referencia clicada na vista. True se um campo a recebeu. }
    function SetPickedRef(const ARef: string): Boolean;
    procedure ShowMessageText(const S: string; IsError: Boolean);
    procedure SetExtrudeDepth(Direction: Integer; Depth: Double; const Expr: string = '');
    procedure SetScaleSourceSize(DX, DY, DZ: Double);
    procedure SetScaleAxes(SX, SY, SZ: Double);
    function IsScaleAxesMode: Boolean;
    { Texto calculado pela reconstrucao (medida da rosca, medidas da engrenagem). }
    procedure RefreshInfo;
    { Referencias da lista (arestas/faces do filete, chanfro ou casca). }
    function ItemRefs: TCadStrArray;
    destructor Destroy; override;
    property Feature: TCadFeature read FFeature;
    property IsNew: Boolean read FIsNew;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnOK: TNotifyEvent read FOnOK write FOnOK;
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

implementation

const
  ACTIVE_REF_COLOR = $00E6D2FF;   { rosa (BGR) }
  BAD_COLOR = $00C8C8FF;

{ O campo mostra o nome do esboco ("Esboço2"); aceita tambem "sketch:<id>". }
function SketchRefText(D: TCadDocument; AId: Integer): string;
var
  F: TCadFeature;
begin
  Result := '';
  if AId <= 0 then
    Exit;
  F := D.FindById(AId);
  if F is TCadSketch then
    Result := F.Name
  else
    Result := 'sketch:' + IntToStr(AId);
end;

function SketchRefId(D: TCadDocument; const S: string): Integer;
var
  T: string;
  K: Integer;
  F: TCadFeature;
begin
  T := Trim(S);
  if Pos('sketch:', T) = 1 then
  begin
    T := Copy(T, 8, MaxInt);
    K := Pos('/', T);
    if K > 0 then
      T := Copy(T, 1, K - 1);
    Exit(StrToIntDef(T, 0));
  end;
  F := D.FindByName(T);
  if F is TCadSketch then
    Result := F.Id
  else
    Result := 0;
end;

constructor TCadPropManager.Create(AOwner: TComponent);
var
  TopP: TPanel;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Color := clSuiteSurface;
  TopP := TPanel.Create(Self);
  TopP.Parent := Self;
  TopP.Align := alTop;
  TopP.Height := 74;
  TopP.BevelOuter := bvNone;
  TopP.Color := clSuiteCard;
  FTitle := TLabel.Create(Self);
  FTitle.Parent := TopP;
  FTitle.Left := 10;
  FTitle.Top := 6;
  FTitle.Font.Style := [fsBold];
  FTitle.Font.Height := -14;
  FOk := TSuiteButton.Create(Self);
  FOk.Parent := TopP;
  FOk.SetBounds(10, 32, 84, 30);
  FOk.Caption := 'OK';
  FOk.SetLook(sbsSolid, clSuiteSuccess, sikFlag);
  FOk.OnClick := @OkClick;
  FCancel := TSuiteButton.Create(Self);
  FCancel.Parent := TopP;
  FCancel.SetBounds(100, 32, 104, 30);
  FCancel.Caption := 'Cancelar';
  FCancel.SetLook(sbsSoft, clSuiteDanger, sikClose);
  FCancel.OnClick := @CancelClick;
  FMsg := TLabel.Create(Self);
  FMsg.Parent := Self;
  FMsg.Align := alTop;
  FMsg.WordWrap := True;
  FMsg.AutoSize := True;
  FMsg.BorderSpacing.Around := 6;
  FMsg.Caption := '';
  FBox := TScrollBox.Create(Self);
  FBox.Parent := Self;
  FBox.Align := alClient;
  FBox.BorderStyle := bsNone;
  FBox.HorzScrollBar.Visible := False;
  FBox.VertScrollBar.Tracking := True;
  FItemRefs := TStringList.Create;
end;

destructor TCadPropManager.Destroy;
begin
  FItemRefs.Free;
  inherited Destroy;
end;

function ItemCaption(const ARef: string): string;
var
  A, B: string;
begin
  if CadParseEdgeRef(ARef, A, B) then
    Result := 'Aresta  ' + A + '  ×  ' + B
  else if Pos('face:', ARef) = 1 then
    Result := 'Face  ' + Copy(ARef, 6, MaxInt)
  else
    Result := ARef;
end;

procedure TCadPropManager.AddItemList(const ACaption: string; const Refs: TCadStrArray);
var
  I: Integer;
  B: TSuiteButton;
begin
  NewLabel(ACaption);
  FItemRefs.Clear;
  lbItems := TListBox.Create(FBox);
  lbItems.Parent := FBox;
  lbItems.SetBounds(10, FY, 220, 96);
  lbItems.Color := ACTIVE_REF_COLOR;
  lbItems.OnEnter := @ListEnter;
  lbItems.OnKeyDown := @ItemsKeyDown;
  lbItems.Hint := 'Clique em arestas ou faces na vista (clicar de novo tira da lista)';
  lbItems.ShowHint := True;
  for I := 0 to High(Refs) do
  begin
    FItemRefs.Add(Refs[I]);
    lbItems.Items.Add(ItemCaption(Refs[I]));
  end;
  Inc(FY, 100);
  B := TSuiteButton.Create(FBox);
  B.Parent := FBox;
  B.SetBounds(10, FY, 106, 26);
  B.Caption := 'Remover';
  B.SetLook(sbsSoft, clSuiteDanger, sikTrash);
  B.OnClick := @RemoveItemClick;
  B := TSuiteButton.Create(FBox);
  B.Parent := FBox;
  B.SetBounds(124, FY, 106, 26);
  B.Caption := 'Limpar';
  B.SetLook(sbsSoft, clSuitePrimary, sikClose);
  B.OnClick := @ClearItemsClick;
  Inc(FY, 32);
  FListActive := True;
end;

function TCadPropManager.ItemRefs: TCadStrArray;
var
  I: Integer;
begin
  SetLength(Result, FItemRefs.Count);
  for I := 0 to FItemRefs.Count - 1 do
    Result[I] := FItemRefs[I];
end;

procedure TCadPropManager.ListEnter(Sender: TObject);
begin
  SetActiveRef(nil);
  FListActive := True;
  lbItems.Color := ACTIVE_REF_COLOR;
end;

procedure TCadPropManager.RemoveItemClick(Sender: TObject);
var
  I: Integer;
begin
  if lbItems = nil then
    Exit;
  I := lbItems.ItemIndex;
  if I < 0 then
    I := lbItems.Count - 1;
  if I < 0 then
    Exit;
  lbItems.Items.Delete(I);
  FItemRefs.Delete(I);
  Changed(Self);
end;

procedure TCadPropManager.ClearItemsClick(Sender: TObject);
begin
  if lbItems = nil then
    Exit;
  lbItems.Items.Clear;
  FItemRefs.Clear;
  Changed(Self);
end;

procedure TCadPropManager.ItemsKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = 46 then   { Delete }
  begin
    RemoveItemClick(Sender);
    Key := 0;
  end;
end;

procedure TCadPropManager.BuildBlend(F: TCadFeature);
var
  M: TCadChamferMode;
  Modes: array of string;
begin
  if F is TCadShell then
  begin
    Section('Parâmetros');
    edShellT := KeyEdit(AddEdit('Espessura (mm)', CadFmt(TCadShell(F).Thickness)), 'thickness');
    ckShellOut := AddCheck('Casca para fora', TCadShell(F).Outward);
    Section('Faces a remover');
    AddItemList('Clique nas faces abertas (nenhuma = oco fechado)', TCadShell(F).Faces);
  end
  else
  begin
    Section('Itens');
    AddItemList('Arestas ou faces (clique na vista)', TCadBlendBase(F).Edges);
    if F is TCadFillet3D then
    begin
      Section('Parâmetros do filete');
      edBlendR := KeyEdit(AddEdit('Raio (mm)', CadFmt(TCadFillet3D(F).Radius)), 'radius');
    end
    else
    begin
      SetLength(Modes, 0);
      for M := Low(TCadChamferMode) to High(TCadChamferMode) do
      begin
        SetLength(Modes, Length(Modes) + 1);
        Modes[High(Modes)] := CAD_CHAMFER_MODE_NAMES[M];
      end;
      Section('Parâmetros do chanfro');
      cbChMode := AddCombo('', Modes, Ord(TCadChamfer3D(F).Mode));
      edChD1 := KeyEdit(AddEdit('Distância (mm)', CadFmt(TCadChamfer3D(F).Distance)), 'distance');
      edChD2 := KeyEdit(AddEdit('Distância 2 (mm)', CadFmt(TCadChamfer3D(F).Distance2)), 'distance2');
      edChAng := KeyEdit(AddEdit('Ângulo (°)', CadFmt(TCadChamfer3D(F).Angle)), 'angle');
      ckChFlip := AddCheck('Inverter direção', TCadChamfer3D(F).Flip);
    end;
  end;
  NewLabel('Arestas: retas entre faces planas e');
  NewLabel('circulares entre plano e cilindro.');
  ReadBlend(F);
end;

procedure TCadPropManager.ReadBlend(F: TCadFeature);
var
  V: Double;
  C: TCadChamfer3D;
begin
  if F is TCadShell then
  begin
    if Num(edShellT, V) then
      TCadShell(F).Thickness := V;
    TCadShell(F).Outward := ckShellOut.Checked;
    TCadShell(F).Faces := ItemRefs;
  end
  else
  begin
    TCadBlendBase(F).Edges := ItemRefs;
    if F is TCadFillet3D then
    begin
      if Num(edBlendR, V) then
        TCadFillet3D(F).Radius := V;
    end
    else
    begin
      C := TCadChamfer3D(F);
      C.Mode := TCadChamferMode(Max(0, cbChMode.ItemIndex));
      if Num(edChD1, V) then C.Distance := V;
      if Num(edChD2, V) then C.Distance2 := V;
      if Num(edChAng, V) then C.Angle := V;
      C.Flip := ckChFlip.Checked;
      edChD2.Enabled := C.Mode = cmDistanceDistance;
      edChAng.Enabled := C.Mode = cmDistanceAngle;
      ckChFlip.Enabled := C.Mode <> cmDistance;
    end;
  end;
end;

procedure TCadPropManager.Clear;
var
  I: Integer;
begin
  FActiveRef := nil;
  edSeeds := nil;
  lbItems := nil;
  FListActive := False;
  if Assigned(FItemRefs) then
    FItemRefs.Clear;
  for I := FBox.ControlCount - 1 downto 0 do
    FBox.Controls[I].Free;
  FY := 6;
  cbStart := nil; cbEnd1 := nil; cbEnd2 := nil; cbThin := nil; cbCond := nil;
  cbPlaneType := nil;
  cbAxisType := nil;
  { os controles acima foram liberados: campos usados para comparar com o
    campo ativo nao podem guardar enderecos antigos (um controle novo pode
    nascer no mesmo endereco) }
  lbInfo := nil;
  edAxis := nil;
  edThFace := nil;
  edGPlane := nil;
  edGCenter := nil;
  edSwProfile := nil;
  edSwPath := nil;
  pcScale := nil;
  edScaleTarget := nil;
  edScaleX := nil;
  edScaleY := nil;
  edScaleZ := nil;
  edScalePct := nil;
end;

function TCadPropManager.NewLabel(const S: string; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(FBox);
  Result.Parent := FBox;
  Result.Left := 10;
  Result.Top := FY;
  Result.Caption := S;
  if Bold then
  begin
    Result.Font.Style := [fsBold];
    Result.Font.Color := clSuitePrimary;
  end;
  Inc(FY, 20);
end;

procedure TCadPropManager.Section(const S: string);
var
  B: TBevel;
begin
  Inc(FY, 6);
  B := TBevel.Create(FBox);
  B.Parent := FBox;
  B.Shape := bsTopLine;
  B.SetBounds(6, FY, 230, 4);
  Inc(FY, 4);
  NewLabel(S, True);
end;

function TCadPropManager.AddCombo(const ACaption: string; const Items: array of string;
  AIndex: Integer): TComboBox;
var
  I: Integer;
begin
  if ACaption <> '' then
    NewLabel(ACaption);
  Result := TComboBox.Create(FBox);
  Result.Parent := FBox;
  Result.Style := csDropDownList;
  Result.SetBounds(10, FY, 220, 24);
  for I := 0 to High(Items) do
    Result.Items.Add(Items[I]);
  Result.ItemIndex := AIndex;
  Result.OnChange := @Changed;
  Inc(FY, 30);
end;

function TCadPropManager.AddCheck(const ACaption: string; AChecked: Boolean): TCheckBox;
begin
  Result := TCheckBox.Create(FBox);
  Result.Parent := FBox;
  Result.SetBounds(10, FY, 220, 22);
  Result.Caption := ACaption;
  Result.Checked := AChecked;
  Result.OnChange := @Changed;
  Inc(FY, 24);
end;

function TCadPropManager.AddEdit(const ACaption, AText: string): TEdit;
begin
  if ACaption <> '' then
    NewLabel(ACaption);
  Result := TEdit.Create(FBox);
  Result.Parent := FBox;
  Result.SetBounds(10, FY, 220, 24);
  Result.Text := AText;
  Result.OnChange := @Changed;
  Inc(FY, 30);
end;

function TCadPropManager.KeyEdit(E: TEdit; const AKey: string): TEdit;
begin
  { campo com chave: guarda a expressao digitada na operacao (reavaliada a
    cada reconstrucao) e a mostra de volta ao editar }
  Result := E;
  E.HelpKeyword := AKey;
  if Assigned(FFeature) and (FFeature.ExprOf(AKey) <> '') then
    E.Text := FFeature.ExprOf(AKey);
  if E.Hint = '' then
  begin
    E.Hint := 'Aceita contas e variáveis: 35-10mm, Cubo.aresta*2, [Ressalto-Extrusão1].aresta';
    E.ShowHint := True;
  end;
end;

function TCadPropManager.AddRef(const ACaption, AText: string): TEdit;
begin
  Result := AddEdit(ACaption, AText);
  Result.OnEnter := @RefEnter;
  Result.Hint := 'Clique aqui e depois selecione na vista';
  Result.ShowHint := True;
end;

procedure TCadPropManager.SetActiveRef(E: TEdit);
var
  I: Integer;
begin
  for I := 0 to FBox.ControlCount - 1 do
    if (FBox.Controls[I] is TEdit) and Assigned(TEdit(FBox.Controls[I]).OnEnter) then
      TEdit(FBox.Controls[I]).Color := clWindow;
  FActiveRef := E;
  if Assigned(E) then
    E.Color := ACTIVE_REF_COLOR;
  if Assigned(E) then
  begin
    FListActive := False;
    if Assigned(lbItems) then
      lbItems.Color := clWindow;
  end;
end;

procedure TCadPropManager.RefEnter(Sender: TObject);
begin
  SetActiveRef(TEdit(Sender));
end;

function TCadPropManager.SetPickedRef(const ARef: string): Boolean;
var
  N, T: string;
  K: Integer;
begin
  if FListActive and Assigned(lbItems) and (ARef <> '') then
  begin
    { filete/chanfro: arestas e faces; casca: so faces }
    Result := (Pos('face:', ARef) = 1) or
      ((Pos('edge:', ARef) = 1) and not (FFeature is TCadShell));
    if not Result then
      Exit;
    K := FItemRefs.IndexOf(ARef);
    if K >= 0 then
    begin
      FItemRefs.Delete(K);
      lbItems.Items.Delete(K);
    end
    else
    begin
      FItemRefs.Add(ARef);
      lbItems.Items.Add(ItemCaption(ARef));
    end;
    Changed(Self);
    Exit;
  end;
  Result := Assigned(FActiveRef) and (ARef <> '');
  if not Result then
    Exit;
  { cada campo so aceita o tipo de referencia que entende }
  if (FActiveRef = edAxis) and Assigned(edAxis) then
  begin
    if (Pos('.', Copy(ARef, Pos('/', ARef) + 1, MaxInt)) > 0) and (Pos('sketch:', ARef) = 1) then
      Exit(False);   { ponto nao e eixo }
    if (Pos('sketch:', ARef) = 1) and (Pos('/', ARef) = 0) then
      Exit(False);   { o esboco inteiro nao e eixo }
    if Pos('plane:', ARef) = 1 then
      Exit(False);
  end;
  if (FActiveRef = edThFace) and Assigned(edThFace) and (Pos('face:', ARef) <> 1) then
    Exit(False);
  if Assigned(FActiveRef) and ((FActiveRef = edSwProfile) or (FActiveRef = edSwPath)) then
  begin
    { varredura: um clique em qualquer entidade escolhe o esboco inteiro }
    if Pos('sketch:', ARef) <> 1 then
      Exit(False);
    N := Copy(ARef, 8, MaxInt);
    K := Pos('/', N);
    if K > 0 then
      N := Copy(N, 1, K - 1);
    FActiveRef.Text := SketchRefText(FDoc, StrToIntDef(N, 0));
    { depois do perfil, o proximo clique vai para o caminho }
    if (FActiveRef = edSwProfile) and (Trim(edSwPath.Text) = '') then
      SetActiveRef(edSwPath);
    Exit;
  end;
  if (FActiveRef = edGPlane) and Assigned(edGPlane) and (Pos('plane:', ARef) <> 1) and
    (Pos('face:', ARef) <> 1) then
    Exit(False);
  if (FActiveRef = edGCenter) and Assigned(edGCenter) and (ARef <> 'origin') and
    not ((Pos('sketch:', ARef) = 1) and (Pos('.', ARef) > 0)) then
    Exit(False);
  if (FActiveRef = edSeeds) and Assigned(edSeeds) then
  begin
    { operacoes a repetir: clicar numa face acrescenta a operacao dela }
    if Pos('face:', ARef) <> 1 then
      Exit(False);
    N := Copy(ARef, 6, MaxInt);
    K := Pos('/', N);
    if K > 0 then
      N := Copy(N, 1, K - 1);
    T := Trim(edSeeds.Text);
    if Pos(N, T) = 0 then
    begin
      if T <> '' then
        T := T + '; ';
      edSeeds.Text := T + N;
    end;
    Exit;
  end;
  FActiveRef.Text := ARef;   { dispara Changed }
end;

procedure TCadPropManager.ShowMessageText(const S: string; IsError: Boolean);
begin
  FMsg.Caption := S;
  if IsError and (S<>'') then CadLog('ERROR.PROPERTY',S);
  if IsError then
    FMsg.Font.Color := clSuiteDanger
  else
    FMsg.Font.Color := clSuiteWarning;
end;

procedure TCadPropManager.SetExtrudeDepth(Direction: Integer; Depth: Double; const Expr: string);
var X: TCadExtrude; E: TEdit;
begin
  if not (FFeature is TCadExtrude) or IsNan(Depth) or IsInfinite(Depth) or (Depth<=CAD_TOL) then Exit;
  X:=TCadExtrude(FFeature);
  if Direction=1 then
  begin
    if not CadEndNeedsDepth(X.Dir1.EndCond) then Exit;
    X.Dir1.Depth:=Depth;X.Dir1.DepthExpr:=Expr;E:=edDepth1;
  end
  else if (Direction=2) and X.UseDir2 and CadEndNeedsDepth(X.Dir2.EndCond) then
  begin X.Dir2.Depth:=Depth;X.Dir2.DepthExpr:=Expr;E:=edDepth2;end
  else Exit;
  FUpdating:=True;
  try
    if Expr='' then E.Text:=CadFmt(Depth,4) else E.Text:=Expr;
    E.Color:=clWindow;
  finally FUpdating:=False;end;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function IsPlainNumber(const S: string): Boolean;
var
  V: Double;
begin
  Result := TryStrToFloat(StringReplace(Trim(S), ',', '.', []), V, DefaultFormatSettings) or
    TryStrToFloat(StringReplace(Trim(S), '.', ',', []), V);
end;

function TCadPropManager.Num(E: TEdit; out V: Double): Boolean;
var
  Err: string;
begin
  Result := Assigned(E) and FDoc.Eval(E.Text, V, Err);
  if Result and (E.HelpKeyword <> '') and Assigned(FFeature) then
  begin
    { numero puro: valor fixo; conta ou variavel: fica a expressao }
    if IsPlainNumber(E.Text) then
      FFeature.SetExpr(E.HelpKeyword, '')
    else
      FFeature.SetExpr(E.HelpKeyword, E.Text);
  end;
  if Assigned(E) then
  begin
    if Result then
    begin
      if E <> FActiveRef then
        E.Color := clWindow;
    end
    else
    begin
      CadLog('ERROR.INPUT','field='+E.Name+' value='+E.Text+' error='+Err);
      E.Color := BAD_COLOR;
    end;
  end;
end;


procedure TCadPropManager.Edit(ADoc: TCadDocument; F: TCadFeature; AIsNew: Boolean);
begin
  FDoc := ADoc;
  FFeature := F;
  FIsNew := AIsNew;
  FUpdating := True;
  try
    Clear;
    FTitle.Caption := F.Name;
    FMsg.Caption := '';
    if F is TCadExtrude then
      BuildExtrude(TCadExtrude(F))
    else if F is TCadRevolve then
      BuildRevolve(TCadRevolve(F))
    else if F is TCadSweep then
      BuildSweep(TCadSweep(F))
    else if F is TCadPlane then
      BuildPlane(TCadPlane(F))
    else if F is TCadAxis then
      BuildAxis(TCadAxis(F))
    else if F is TCadLoft then
      BuildLoft(TCadLoft(F))
    else if F is TCadHole then
      BuildHole(TCadHole(F))
    else if F is TCadPatternBase then
      BuildPattern(TCadPatternBase(F))
    else if (F is TCadBlendBase) or (F is TCadShell) then
      BuildBlend(F)
    else if F is TCadModelThread then
      BuildThread(TCadModelThread(F))
    else if F is TCadGear then
      BuildGear(TCadGear(F))
    else if F is TCadScale then
      BuildScale(TCadScale(F))
    else if F is TCadDraft then
      BuildDraft(TCadDraft(F))
    else if F is TCadRib then
      BuildRib(TCadRib(F))
    else
      NewLabel('Sem parâmetros editáveis');
  finally
    FUpdating := False;
  end;
end;

{ ---------- extrusao ---------- }

procedure TCadPropManager.BuildExtrude(X: TCadExtrude);
var
  Names: array of string;
  C: TCadEndCondition;
  I1, I2: Integer;
  T: TCadThinType;
  ThinNames: array of string;
  S: TCadExtrudeStart;
  StartNames: array of string;
begin
  SetLength(FEndMap1, 0);
  SetLength(Names, 0);
  I1 := 0;
  for C := Low(TCadEndCondition) to High(TCadEndCondition) do
    if CadEndAllowed(C, X.IsCut) then
    begin
      if C = X.Dir1.EndCond then
        I1 := Length(FEndMap1);
      SetLength(FEndMap1, Length(FEndMap1) + 1);
      FEndMap1[High(FEndMap1)] := C;
      SetLength(Names, Length(Names) + 1);
      Names[High(Names)] := CAD_END_NAMES[C];
    end;
  SetLength(StartNames, 0);
  for S := Low(TCadExtrudeStart) to High(TCadExtrudeStart) do
  begin
    SetLength(StartNames, Length(StartNames) + 1);
    StartNames[High(StartNames)] := CAD_START_NAMES[S];
  end;
  Section('De');
  cbStart := AddCombo('', StartNames, Ord(X.StartKind));
  edStartRef := AddRef('Superfície / vértice', X.StartRef);
  edStartOff := AddEdit('Deslocamento (mm)', CadFmt(X.StartOffset));
  Section('Direção 1');
  cbEnd1 := AddCombo('', Names, I1);
  ckRev1 := AddCheck('Inverter direção', X.Dir1.Reverse);
  if X.Dir1.DepthExpr <> '' then
    edDepth1 := AddEdit('Profundidade', X.Dir1.DepthExpr)
  else
    edDepth1 := AddEdit('Profundidade', CadFmt(X.Dir1.Depth));
  edDepth1.Name:='ExtrudeDepth1';
  edDepth1.Hint:='Arraste a seta na vista para ajustar. Shift faz ajuste fino.';edDepth1.ShowHint:=True;
  edTarget1 := AddRef('Face / vértice / corpo alvo', X.Dir1.Target);
  edOff1 := AddEdit('Distância de deslocamento', CadFmt(X.Dir1.Offset));
  ckDraft1 := AddCheck('Inclinação', Abs(X.Dir1.Draft) > 0);
  edDraft1 := AddEdit('Ângulo de inclinação (°)', CadFmt(Abs(X.Dir1.Draft)));
  ckDraftOut1 := AddCheck('Inclinação para fora', X.Dir1.DraftOutward);
  Section('Direção 2');
  ckDir2 := AddCheck('Direção 2', X.UseDir2);
  SetLength(FEndMap2, 0);
  SetLength(Names, 0);
  I2 := 0;
  for C := Low(TCadEndCondition) to High(TCadEndCondition) do
    if CadEndAllowed(C, X.IsCut) and (C <> ecMidPlane) and (C <> ecThroughAllBoth) then
    begin
      if C = X.Dir2.EndCond then
        I2 := Length(FEndMap2);
      SetLength(FEndMap2, Length(FEndMap2) + 1);
      FEndMap2[High(FEndMap2)] := C;
      SetLength(Names, Length(Names) + 1);
      Names[High(Names)] := CAD_END_NAMES[C];
    end;
  cbEnd2 := AddCombo('', Names, I2);
  edDepth2 := AddEdit('Profundidade', CadFmt(X.Dir2.Depth));
  edDepth2.Name:='ExtrudeDepth2';
  edTarget2 := AddRef('Alvo da direção 2', X.Dir2.Target);
  Section('Recurso fino');
  ckThin := AddCheck('Recurso fino', X.Thin);
  SetLength(ThinNames, 0);
  for T := Low(TCadThinType) to High(TCadThinType) do
  begin
    SetLength(ThinNames, Length(ThinNames) + 1);
    ThinNames[High(ThinNames)] := CAD_THIN_NAMES[T];
  end;
  cbThin := AddCombo('', ThinNames, Ord(X.ThinType));
  edThin1 := AddEdit('Espessura (mm)', CadFmt(X.ThinT1));
  edThin2 := AddEdit('Espessura 2 (mm)', CadFmt(X.ThinT2));
  ckThinRev := AddCheck('Inverter lado', X.ThinReverse);
  Section('Opções');
  if X.IsCut then
  begin
    ckFlip := AddCheck('Inverter lado a cortar', X.FlipSide);
    ckMerge := nil;
  end
  else
  begin
    ckMerge := AddCheck('Mesclar resultado', X.Merge);
    ckFlip := nil;
  end;
  NewLabel('Esboço: ' + IntToStr(X.SketchId));
  EnableExtrude(X);
end;

procedure TCadPropManager.EnableExtrude(X: TCadExtrude);
begin
  edStartRef.Enabled := X.StartKind in [esSurface, esVertex];
  edStartOff.Enabled := X.StartKind = esOffset;
  edDepth1.Enabled := CadEndNeedsDepth(X.Dir1.EndCond);
  edTarget1.Enabled := CadEndNeedsTarget(X.Dir1.EndCond);
  edOff1.Enabled := X.Dir1.EndCond = ecOffsetFromSurface;
  edDraft1.Enabled := ckDraft1.Checked;
  ckDraftOut1.Enabled := ckDraft1.Checked;
  cbEnd2.Enabled := X.UseDir2;
  edDepth2.Enabled := X.UseDir2 and CadEndNeedsDepth(X.Dir2.EndCond);
  edTarget2.Enabled := X.UseDir2 and CadEndNeedsTarget(X.Dir2.EndCond);
  ckDir2.Enabled := X.Dir1.EndCond <> ecMidPlane;
  cbThin.Enabled := X.Thin;
  edThin1.Enabled := X.Thin;
  edThin2.Enabled := X.Thin and (X.ThinType = ttTwoDirections);
  ckThinRev.Enabled := X.Thin;
end;

procedure TCadPropManager.ReadExtrude(X: TCadExtrude);
var
  V: Double;
begin
  X.StartKind := TCadExtrudeStart(Max(0, cbStart.ItemIndex));
  X.StartRef := Trim(edStartRef.Text);
  if Num(edStartOff, V) then
    X.StartOffset := V;
  if cbEnd1.ItemIndex >= 0 then
    X.Dir1.EndCond := FEndMap1[cbEnd1.ItemIndex];
  X.Dir1.Reverse := ckRev1.Checked;
  if Num(edDepth1, V) then
  begin
    X.Dir1.Depth := V;
    if IsPlainNumber(edDepth1.Text) then
      X.Dir1.DepthExpr := ''
    else
      X.Dir1.DepthExpr := Trim(edDepth1.Text);
  end;
  X.Dir1.Target := Trim(edTarget1.Text);
  if Num(edOff1, V) then
    X.Dir1.Offset := V;
  if ckDraft1.Checked and Num(edDraft1, V) then
    X.Dir1.Draft := V
  else if not ckDraft1.Checked then
    X.Dir1.Draft := 0;
  X.Dir1.DraftOutward := ckDraftOut1.Checked;
  X.UseDir2 := ckDir2.Checked and (X.Dir1.EndCond <> ecMidPlane);
  if cbEnd2.ItemIndex >= 0 then
    X.Dir2.EndCond := FEndMap2[cbEnd2.ItemIndex];
  if Num(edDepth2, V) then
    X.Dir2.Depth := V;
  X.Dir2.Target := Trim(edTarget2.Text);
  X.Thin := ckThin.Checked;
  X.ThinType := TCadThinType(Max(0, cbThin.ItemIndex));
  if Num(edThin1, V) then
    X.ThinT1 := V;
  if Num(edThin2, V) then
    X.ThinT2 := V;
  X.ThinReverse := ckThinRev.Checked;
  if Assigned(ckMerge) then
    X.Merge := ckMerge.Checked;
  if Assigned(ckFlip) then
    X.FlipSide := ckFlip.Checked;
  EnableExtrude(X);
end;

{ ---------- revolucao ---------- }

procedure TCadPropManager.BuildRevolve(R: TCadRevolve);
var
  S: TCadFeature;
  I: Integer;
  HasAxis: Boolean;
begin
  Section('Eixo de revolução');
  edAxis := AddRef('Eixo (vazio = linha de centro do esboço)', R.AxisRef);
  edAxis.Hint := 'Clique aqui e depois numa linha do esboço, aresta reta, eixo ou face cilíndrica';
  NewLabel('Clique numa linha do esboço,');
  NewLabel('aresta reta, eixo ou face cilíndrica.');
  S := FDoc.FindById(R.SketchId);
  HasAxis := False;
  if S is TCadSketch then
    for I := 0 to TCadSketch(S).EntityCount - 1 do
      if TCadSketch(S).Entity(I).Centerline then
        HasAxis := True;
  if (R.AxisRef = '') and not HasAxis then
    SetActiveRef(edAxis);
  Section('Direção 1');
  cbCond := AddCombo('', [CAD_REVOLVE_COND_NAMES[rcBlind], CAD_REVOLVE_COND_NAMES[rcMidPlane]], Ord(R.Cond));
  ckRevR := AddCheck('Inverter direção', R.Reverse);
  edAngle := KeyEdit(AddEdit('Ângulo (°)', CadFmt(R.Angle)), 'angle');
  Section('Direção 2');
  ckDir2R := AddCheck('Direção 2', R.UseDir2);
  edAngle2 := KeyEdit(AddEdit('Ângulo 2 (°)', CadFmt(R.Angle2)), 'angle2');
  Section('Opções');
  if R.IsCut then
  begin
    ckFlip := AddCheck('Inverter lado a cortar', R.FlipSide);
    ckMerge := nil;
  end
  else
  begin
    ckMerge := AddCheck('Mesclar resultado', R.Merge);
    ckFlip := nil;
  end;
  edAngle2.Enabled := R.UseDir2;
end;

procedure TCadPropManager.ReadRevolve(R: TCadRevolve);
var
  V: Double;
begin
  R.AxisRef := Trim(edAxis.Text);
  R.Cond := TCadRevolveCond(Max(0, cbCond.ItemIndex));
  R.Reverse := ckRevR.Checked;
  if Num(edAngle, V) then
    R.Angle := V;
  R.UseDir2 := ckDir2R.Checked and (R.Cond = rcBlind);
  if Num(edAngle2, V) then
    R.Angle2 := V;
  if R.UseDir2 and (R.Angle2 <= 0) then
    R.Angle2 := Min(10, 360 - R.Angle);
  if Assigned(ckMerge) then
    R.Merge := ckMerge.Checked;
  if Assigned(ckFlip) then
    R.FlipSide := ckFlip.Checked;
  edAngle2.Enabled := R.UseDir2;
  ckDir2R.Enabled := R.Cond = rcBlind;
end;

{ ---------- varredura ---------- }

procedure TCadPropManager.BuildSweep(W: TCadSweep);
begin
  Section('Perfil e caminho');
  ckSwCircular := AddCheck('Perfil circular', W.Circular);
  edSwDia := KeyEdit(AddEdit('Diâmetro (mm)', CadFmt(W.Diameter)), 'diameter');
  edSwInner := KeyEdit(AddEdit('Diâmetro interno (mm, 0 = maciço)', CadFmt(W.InnerDiameter)),
    'inner_diameter');
  edSwProfile := AddRef('Perfil (esboço fechado)', SketchRefText(FDoc, W.SketchId));
  edSwProfile.Hint := 'Clique aqui e depois no esboço do perfil (ex.: um círculo)';
  edSwPath := AddRef('Caminho (linhas e arcos)', SketchRefText(FDoc, W.PathSketchId));
  edSwPath.Hint := 'Clique aqui e depois no esboço do caminho';
  NewLabel('O perfil segue o caminho; use dois');
  NewLabel('círculos concêntricos para um tubo.');
  Section('Opções');
  if W.IsCut then
  begin
    ckFlip := AddCheck('Inverter lado a cortar', W.FlipSide);
    ckMerge := nil;
  end
  else
  begin
    ckMerge := AddCheck('Mesclar resultado', W.Merge);
    ckFlip := nil;
  end;
  edSwDia.Enabled := W.Circular;
  edSwInner.Enabled := W.Circular;
  edSwProfile.Enabled := not W.Circular;
  if W.PathSketchId <= 0 then
    SetActiveRef(edSwPath)
  else if not W.Circular and (W.SketchId <= 0) then
    SetActiveRef(edSwProfile);
end;

procedure TCadPropManager.ReadSweep(W: TCadSweep);
var
  V: Double;
begin
  W.Circular := ckSwCircular.Checked;
  if Num(edSwDia, V) then
    W.Diameter := V;
  if Num(edSwInner, V) then
    W.InnerDiameter := V;
  W.SketchId := SketchRefId(FDoc, edSwProfile.Text);
  W.PathSketchId := SketchRefId(FDoc, edSwPath.Text);
  if Assigned(ckMerge) then
    W.Merge := ckMerge.Checked;
  if Assigned(ckFlip) then
    W.FlipSide := ckFlip.Checked;
  edSwDia.Enabled := W.Circular;
  edSwInner.Enabled := W.Circular;
  edSwProfile.Enabled := not W.Circular;
  if W.Circular and (FActiveRef = edSwProfile) then
    SetActiveRef(edSwPath);
end;

{ ---------- rosca ---------- }

procedure TCadPropManager.BuildThread(T: TCadModelThread);
var
  Sizes: array of string;
  I, Sel: Integer;
begin
  Section('Face cilíndrica');
  edThFace := AddRef('Eixo (rosca externa) ou furo (interna)', T.FaceRef);
  NewLabel('Clique na face na vista.');
  SetLength(Sizes, CadThreadCount + 2);
  Sizes[0] := 'Automática (pela face)';
  Sel := 0;
  for I := 0 to CadThreadCount - 1 do
  begin
    Sizes[I + 1] := CadThread(I).Size;
    if SameText(CadThread(I).Size, T.Size) then
      Sel := I + 1;
  end;
  Sizes[High(Sizes)] := 'Personalizada';
  if T.Size = CAD_THREAD_CUSTOM then
    Sel := High(Sizes);
  Section('Medida (ISO métrica, 60°)');
  cbThSize := AddCombo('', Sizes, Sel);
  ckThFine := AddCheck('Passo fino', T.Fine);
  edThDia := KeyEdit(AddEdit('Diâmetro nominal (mm)', CadFmt(T.Diameter)), 'diameter');
  edThPitch := KeyEdit(AddEdit('Passo (mm)', CadFmt(T.Pitch)), 'pitch');
  Section('Comprimento');
  edThLen := KeyEdit(AddEdit('Comprimento (mm, 0 = face inteira)', CadFmt(T.Length)), 'length');
  edThOff := KeyEdit(AddEdit('Deslocamento do início (mm)', CadFmt(T.Offset)), 'offset');
  ckThFlip := AddCheck('Começar pela outra ponta', T.FlipStart);
  ckThLeft := AddCheck('Rosca esquerda', T.LeftHand);
  Section('Impressão 3D');
  edThClr := KeyEdit(AddEdit('Folga radial (mm)', CadFmt(T.Clearance)), 'clearance');
  NewLabel('FDM: 0,1 a 0,2 mm; usinagem: 0.');
  Section('Resultado');
  lbInfo := NewLabel('');
  lbInfo.WordWrap := True;
  lbInfo.Width := 220;
  lbInfo.AutoSize := True;
  if T.FaceRef = '' then
    SetActiveRef(edThFace);
  ReadThread(T);
end;

procedure TCadPropManager.ReadThread(T: TCadModelThread);
var
  V: Double;
  I: Integer;
begin
  T.FaceRef := Trim(edThFace.Text);
  I := cbThSize.ItemIndex;
  if I <= 0 then
    T.Size := ''
  else if I = cbThSize.Items.Count - 1 then
    T.Size := CAD_THREAD_CUSTOM
  else
    T.Size := cbThSize.Items[I];
  T.Fine := ckThFine.Checked;
  if Num(edThDia, V) then T.Diameter := V;
  if Num(edThPitch, V) then T.Pitch := V;
  if Num(edThLen, V) then T.Length := V;
  if Num(edThOff, V) then T.Offset := V;
  if Num(edThClr, V) then T.Clearance := V;
  T.FlipStart := ckThFlip.Checked;
  T.LeftHand := ckThLeft.Checked;
  edThDia.Enabled := T.Size = CAD_THREAD_CUSTOM;
  edThPitch.Enabled := T.Size = CAD_THREAD_CUSTOM;
  ckThFine.Enabled := T.Size <> CAD_THREAD_CUSTOM;
end;

{ ---------- engrenagem ---------- }

procedure TCadPropManager.BuildGear(G: TCadGear);
var
  K: TCadGearKind;
  T: TCadGearTeeth;
  Kinds, Teeth: array of string;
begin
  SetLength(Kinds, 0);
  for K := Low(TCadGearKind) to High(TCadGearKind) do
  begin
    SetLength(Kinds, Length(Kinds) + 1);
    Kinds[High(Kinds)] := CAD_GEAR_KIND_NAMES[K];
  end;
  SetLength(Teeth, 0);
  for T := Low(TCadGearTeeth) to High(TCadGearTeeth) do
  begin
    SetLength(Teeth, Length(Teeth) + 1);
    Teeth[High(Teeth)] := CAD_GEAR_TEETH_NAMES[T];
  end;
  Section('Tipo');
  cbGKind := AddCombo('', Kinds, Ord(G.Spec.Kind));
  cbGTeeth := AddCombo('', Teeth, Ord(G.Spec.Teeth));
  Section('Dentes');
  edGMod := KeyEdit(AddEdit('Módulo (mm)', CadFmt(G.Spec.Module)), 'module');
  edGCount := KeyEdit(AddEdit('Número de dentes', IntToStr(G.Spec.Count)), 'count');
  edGPress := KeyEdit(AddEdit('Ângulo de pressão (°)', CadFmt(G.Spec.Pressure)), 'pressure');
  edGHelix := KeyEdit(AddEdit('Ângulo de hélice (°)', CadFmt(G.Spec.Helix)), 'helix');
  ckGLeft := AddCheck('Hélice à esquerda', G.Spec.LeftHand);
  edGWidth := KeyEdit(AddEdit('Largura da face (mm)', CadFmt(G.Spec.Width)), 'width');
  edGShift := KeyEdit(AddEdit('Correção do perfil x (externa)', CadFmt(G.Spec.Shift)), 'shift');
  edGBack := KeyEdit(AddEdit('Folga no primitivo (mm)', CadFmt(G.Spec.Backlash)), 'backlash');
  Section('Corpo');
  edGBore := KeyEdit(AddEdit('Furo central (mm, 0 = sem)', CadFmt(G.Spec.Bore)), 'bore');
  edGKeyW := KeyEdit(AddEdit('Chaveta: largura (mm, 0 = sem)', CadFmt(G.Spec.KeyWidth)), 'key_width');
  edGKeyD := KeyEdit(AddEdit('Chaveta: profundidade (mm)', CadFmt(G.Spec.KeyDepth)), 'key_depth');
  edGOuter := KeyEdit(AddEdit('Anel: Ø externo (mm, 0 = automático)', CadFmt(G.Spec.OuterD)), 'outer_d');
  edGRackH := KeyEdit(AddEdit('Cremalheira: altura (mm, 0 = automática)', CadFmt(G.Spec.RackHeight)), 'rack_height');
  Section('Posição');
  edGPlane := AddRef('Plano ou face plana da base', G.PlaneRef);
  edGCenter := AddRef('Centro (ponto do esboço; vazio = origem)', G.CenterRef);
  edGAngle := KeyEdit(AddEdit('Giro em torno do eixo (°)', CadFmt(G.Angle)), 'angle');
  edGOff := KeyEdit(AddEdit('Afastar do plano (mm)', CadFmt(G.Offset)), 'offset');
  ckGRev := AddCheck('Inverter lado', G.Reverse);
  ckGMerge := AddCheck('Mesclar resultado', G.Merge);
  Section('Medidas');
  lbInfo := NewLabel('');
  lbInfo.WordWrap := True;
  lbInfo.Width := 220;
  lbInfo.AutoSize := True;
  ReadGear(G);
end;

procedure TCadPropManager.ReadGear(G: TCadGear);
var
  V: Double;
  N: Integer;
begin
  G.Spec.Kind := TCadGearKind(Max(0, cbGKind.ItemIndex));
  G.Spec.Teeth := TCadGearTeeth(Max(0, cbGTeeth.ItemIndex));
  if Num(edGMod, V) then G.Spec.Module := V;
  if TryStrToInt(Trim(edGCount.Text), N) then
  begin
    G.Spec.Count := N;
    edGCount.Color := clWindow;
  end
  else if Num(edGCount, V) then
    G.Spec.Count := Round(V);
  if Num(edGPress, V) then G.Spec.Pressure := V;
  if Num(edGHelix, V) then G.Spec.Helix := V;
  G.Spec.LeftHand := ckGLeft.Checked;
  if Num(edGWidth, V) then G.Spec.Width := V;
  if Num(edGShift, V) then G.Spec.Shift := V;
  if Num(edGBack, V) then G.Spec.Backlash := V;
  if Num(edGBore, V) then G.Spec.Bore := V;
  if Num(edGKeyW, V) then G.Spec.KeyWidth := V;
  if Num(edGKeyD, V) then G.Spec.KeyDepth := V;
  if Num(edGOuter, V) then G.Spec.OuterD := V;
  if Num(edGRackH, V) then G.Spec.RackHeight := V;
  G.PlaneRef := Trim(edGPlane.Text);
  G.CenterRef := Trim(edGCenter.Text);
  if Num(edGAngle, V) then G.Angle := V;
  if Num(edGOff, V) then G.Offset := V;
  G.Reverse := ckGRev.Checked;
  G.Merge := ckGMerge.Checked;
  edGHelix.Enabled := G.Spec.Teeth <> gtStraight;
  ckGLeft.Enabled := G.Spec.Teeth <> gtStraight;
  edGShift.Enabled := G.Spec.Kind = gkExternal;
  edGBore.Enabled := G.Spec.Kind = gkExternal;
  edGKeyW.Enabled := G.Spec.Kind = gkExternal;
  edGKeyD.Enabled := (G.Spec.Kind = gkExternal) and (G.Spec.KeyWidth > 0);
  edGOuter.Enabled := G.Spec.Kind = gkInternal;
  edGRackH.Enabled := G.Spec.Kind = gkRack;
  UpdateGearInfo(G);
end;

procedure TCadPropManager.UpdateGearInfo(G: TCadGear);
var
  I: TCadGearInfo;
  S: string;

  function F(V: Double): string;
  begin
    Result := FormatFloat('0.###', V);
  end;

begin
  if lbInfo = nil then
    Exit;
  I := CadGearInfo(G.Spec);
  case G.Spec.Kind of
    gkRack:
      S := 'Passo ' + F(I.CircPitch) + ' mm, comprimento ' + F(I.RackLength) + ' mm.' +
        LineEnding + 'Engrena com externa de mesmo módulo e ângulo de pressão; ' +
        'linha primitiva a d/2 do centro do pinhão.';
    gkInternal:
      S := 'Ø primitivo ' + F(I.PitchD) + ', Ø cabeça ' + F(I.TipD) + ', Ø pé ' + F(I.RootD) +
        ' mm.' + LineEnding + 'Pinhão de z dentes: centros a m(' + IntToStr(G.Spec.Count) +
        ' − z)/2. Use pelo menos 12 dentes a menos no pinhão.';
  else
    S := 'Ø primitivo ' + F(I.PitchD) + ', Ø externo ' + F(I.TipD) + ', Ø pé ' + F(I.RootD) +
      ', Ø base ' + F(I.BaseD) + ' mm.' + LineEnding + 'Par com z2 dentes: centros a m(' +
      IntToStr(G.Spec.Count) + ' + z2)/2.';
  end;
  if (G.Spec.Teeth <> gtStraight) and (G.Spec.Kind <> gkRack) then
    S := S + LineEnding + 'Giro dos dentes: ' + F(I.TwistDeg) + '°. O par usa hélices opostas ' +
      '(interna: a mesma mão).';
  if (G.Spec.Kind = gkExternal) and I.Undercut then
    S := S + LineEnding + 'Menos de ' + IntToStr(I.MinTeeth) + ' dentes: aumente a correção x.';
  lbInfo.Caption := S;
end;

procedure TCadPropManager.RefreshInfo;
begin
  if lbInfo = nil then
    Exit;
  if FFeature is TCadModelThread then
  begin
    if TCadModelThread(FFeature).Summary <> '' then
      lbInfo.Caption := 'Rosca ' + TCadModelThread(FFeature).Summary
    else
      lbInfo.Caption := '';
  end
  else if FFeature is TCadGear then
    UpdateGearInfo(TCadGear(FFeature));
end;

{ ---------- plano ---------- }

procedure TCadPropManager.BuildPlane(P: TCadPlane);
var
  Names: array of string;
  T: TCadPlaneType;
  I: Integer;
  S: string;
begin
  SetLength(Names, 0);
  for T := Succ(ptStandard) to High(TCadPlaneType) do
  begin
    SetLength(Names, Length(Names) + 1);
    Names[High(Names)] := CAD_PLANE_TYPE_NAMES[T];
  end;
  if P.PlaneType = ptStandard then
  begin
    NewLabel('Plano padrão (não editável)');
    Exit;
  end;
  Section('Tipo');
  cbPlaneType := AddCombo('', Names, Ord(P.PlaneType) - 1);
  Section('Referências');
  for I := 0 to 2 do
  begin
    S := '';
    if I <= High(P.Refs) then
      S := P.Refs[I];
    edRef[I] := AddRef(Format('Referência %d', [I + 1]), S);
  end;
  Section('Valores');
  edDist := KeyEdit(AddEdit('Distância (mm)', CadFmt(P.Distance)), 'distance');
  edPlaneAngle := KeyEdit(AddEdit('Ângulo (°)', CadFmt(P.Angle)), 'angle');
  ckPlaneFlip := AddCheck('Inverter', P.Flip);
  edCount := AddEdit('Número de planos', IntToStr(Max(1, P.Count)));
  SetActiveRef(edRef[0]);
end;

procedure TCadPropManager.ReadPlane(P: TCadPlane);
var
  V: Double;
  I, N: Integer;
begin
  if cbPlaneType = nil then
    Exit;
  P.PlaneType := TCadPlaneType(cbPlaneType.ItemIndex + 1);
  N := CAD_PLANE_TYPE_REFS[P.PlaneType];
  SetLength(P.Refs, N);
  for I := 0 to N - 1 do
    P.Refs[I] := Trim(edRef[I].Text);
  for I := 0 to 2 do
    edRef[I].Enabled := I < N;
  if Num(edDist, V) then
    P.Distance := V;
  if Num(edPlaneAngle, V) then
    P.Angle := V;
  P.Flip := ckPlaneFlip.Checked;
  P.Count := Max(1, StrToIntDef(Trim(edCount.Text), 1));
  edDist.Enabled := P.PlaneType in [ptOffset];
  edPlaneAngle.Enabled := P.PlaneType = ptAngle;
end;

{ ---------- eixo de referencia ---------- }

procedure TCadPropManager.BuildAxis(A: TCadAxis);
var
  Names: array of string;
  T: TCadAxisType;
  I: Integer;
  S: string;
begin
  SetLength(Names, 0);
  for T := Low(TCadAxisType) to High(TCadAxisType) do
  begin
    SetLength(Names, Length(Names) + 1);
    Names[High(Names)] := CAD_AXIS_TYPE_NAMES[T];
  end;
  Section('Tipo');
  cbAxisType := AddCombo('', Names, Ord(A.AxisType));
  Section('Referências');
  for I := 0 to 1 do
  begin
    S := '';
    if I <= High(A.Refs) then
      S := A.Refs[I];
    edRef[I] := AddRef(Format('Referência %d', [I + 1]), S);
    edRef[I].Hint := 'Clique aqui e depois na face, aresta, plano ou ponto';
  end;
  SetActiveRef(edRef[0]);
end;

procedure TCadPropManager.ReadAxis(A: TCadAxis);
var
  I, N: Integer;
begin
  if cbAxisType = nil then
    Exit;
  A.AxisType := TCadAxisType(Max(0, cbAxisType.ItemIndex));
  N := CAD_AXIS_TYPE_REFS[A.AxisType];
  SetLength(A.Refs, N);
  for I := 0 to N - 1 do
    A.Refs[I] := Trim(edRef[I].Text);
  for I := 0 to 1 do
    edRef[I].Enabled := I < N;
end;

{ ---------- inclinacao (angulo de saida) ---------- }

procedure TCadPropManager.BuildDraft(F: TCadDraft);
var
  Refs: TCadStrArray;
  I: Integer;
begin
  Section('Parâmetros');
  edDraftAngle := KeyEdit(AddEdit('Ângulo de saída (graus)', CadFmt(F.Angle)), 'angle');
  ckDraftRev := AddCheck('Inverter a direção de saída', F.Reverse);
  Section('Faces');
  Refs := nil;
  if F.Neutral <> '' then
  begin
    SetLength(Refs, 1);
    Refs[0] := F.Neutral;
  end;
  for I := 0 to High(F.Faces) do
  begin
    SetLength(Refs, Length(Refs) + 1);
    Refs[High(Refs)] := F.Faces[I];
  end;
  AddItemList('1ª = plano neutro (face plana); as demais são inclinadas', Refs);
end;

procedure TCadPropManager.ReadDraft(F: TCadDraft);
var
  V: Double;
  Refs: TCadStrArray;
  I: Integer;
begin
  if Num(edDraftAngle, V) then
    F.Angle := V;
  F.Reverse := ckDraftRev.Checked;
  Refs := ItemRefs;
  F.Neutral := '';
  F.Faces := nil;
  for I := 0 to High(Refs) do
    if Pos('face:', Refs[I]) = 1 then
      if F.Neutral = '' then
        F.Neutral := Refs[I]
      else
      begin
        SetLength(F.Faces, Length(F.Faces) + 1);
        F.Faces[High(F.Faces)] := Refs[I];
      end;
end;

{ ---------- nervura ---------- }

procedure TCadPropManager.BuildRib(F: TCadRib);
var
  Sk: TCadFeature;
begin
  Section('Esboço');
  Sk := FDoc.FindById(F.SketchId);
  if Assigned(Sk) then
    NewLabel(Sk.Name + ' (linha aberta)')
  else
    NewLabel('(esboço apagado)');
  Section('Parâmetros');
  edRibT := KeyEdit(AddEdit('Espessura (mm)', CadFmt(F.Thickness)), 'thickness');
  ckRibFlip := AddCheck('Inverter sentido', F.Flip);
  NewLabel('A nervura cresce no plano do esboço até encontrar o corpo.');
end;

procedure TCadPropManager.ReadRib(F: TCadRib);
var
  V: Double;
begin
  if Num(edRibT, V) then
    F.Thickness := V;
  F.Flip := ckRibFlip.Checked;
end;

{ ---------- loft ---------- }

procedure TCadPropManager.BuildLoft(L: TCadLoft);
var
  I: Integer;
  F: TCadFeature;
  S: string;
begin
  Section('Perfis (na ordem)');
  S := '';
  for I := 0 to High(L.Sections) do
  begin
    F := FDoc.FindById(L.Sections[I]);
    if Assigned(F) then
      S := S + Format('%d. %s', [I + 1, F.Name]) + LineEnding
    else
      S := S + Format('%d. (esboço apagado)', [I + 1]) + LineEnding;
  end;
  NewLabel(Trim(S));
  NewLabel('Para mudar os perfis: selecione os esboços na ordem (Ctrl) e clique em Ressalto por loft.');
  Section('Opções');
  ckMerge := AddCheck('Mesclar resultado', L.Merge);
end;

procedure TCadPropManager.ReadLoft(L: TCadLoft);
begin
  if Assigned(ckMerge) then
    L.Merge := ckMerge.Checked;
end;

{ ---------- furo ---------- }

procedure TCadPropManager.BuildHole(H: TCadHole);
var
  Types, Sizes, Fits, Ends: array of string;
  T: TCadHoleType;
  F: TCadHoleFit;
  E: TCadHoleEnd;
  I, Sel: Integer;
begin
  SetLength(Types, 0);
  for T := Low(TCadHoleType) to High(TCadHoleType) do
  begin
    SetLength(Types, Length(Types) + 1);
    Types[High(Types)] := CAD_HOLE_TYPE_NAMES[T];
  end;
  SetLength(Sizes, CadThreadCount);
  Sel := 0;
  for I := 0 to CadThreadCount - 1 do
  begin
    Sizes[I] := CadThread(I).Size;
    if SameText(Sizes[I], H.Size) then
      Sel := I;
  end;
  SetLength(Fits, 0);
  for F := Low(TCadHoleFit) to High(TCadHoleFit) do
  begin
    SetLength(Fits, Length(Fits) + 1);
    Fits[High(Fits)] := CAD_HOLE_FIT_NAMES[F];
  end;
  SetLength(Ends, 0);
  for E := Low(TCadHoleEnd) to High(TCadHoleEnd) do
  begin
    SetLength(Ends, Length(Ends) + 1);
    Ends[High(Ends)] := CAD_HOLE_END_NAMES[E];
  end;
  Section('Tipo de furo');
  cbHoleType := AddCombo('', Types, Ord(H.HoleType));
  Section('Especificação');
  cbHoleSize := AddCombo('Tamanho do parafuso', Sizes, Sel);
  cbHoleFit := AddCombo('Ajuste (ISO 273)', Fits, Ord(H.Fit));
  ckHoleFine := AddCheck('Passo fino', H.FinePitch);
  edHoleDia := KeyEdit(AddEdit('Diâmetro (furo simples, mm)', CadFmt(H.Diameter)), 'diameter');
  Section('Condição final');
  cbHoleEnd := AddCombo('', Ends, Ord(H.EndCond));
  edHoleDepth := KeyEdit(AddEdit('Profundidade (mm)', CadFmt(H.Depth)), 'depth');
  ckHoleTip := AddCheck('Ponta de broca 118°', H.DrillTip);
  edThreadLen := KeyEdit(AddEdit('Comprimento da rosca (0 = todo)', CadFmt(H.ThreadDepth)), 'thread_depth');
  ckHoleRev := AddCheck('Inverter direção', H.Reverse);
  Section('Resultado');
  lbHoleInfo := NewLabel(H.Description);
  NewLabel('Posições: pontos do esboço ' + IntToStr(H.SketchId));
  NewLabel('(edite o esboço para mover ou acrescentar furos)');
  ReadHole(H);
end;

procedure TCadPropManager.ReadHole(H: TCadHole);
var
  V: Double;
begin
  H.HoleType := TCadHoleType(Max(0, cbHoleType.ItemIndex));
  if cbHoleSize.ItemIndex >= 0 then
    H.Size := cbHoleSize.Items[cbHoleSize.ItemIndex];
  H.Fit := TCadHoleFit(Max(0, cbHoleFit.ItemIndex));
  H.FinePitch := ckHoleFine.Checked;
  if Num(edHoleDia, V) then
    H.Diameter := V;
  H.EndCond := TCadHoleEnd(Max(0, cbHoleEnd.ItemIndex));
  if Num(edHoleDepth, V) then
    H.Depth := V;
  H.DrillTip := ckHoleTip.Checked;
  if Num(edThreadLen, V) then
    H.ThreadDepth := V;
  H.Reverse := ckHoleRev.Checked;
  cbHoleSize.Enabled := H.HoleType <> htSimple;
  cbHoleFit.Enabled := H.HoleType in [htClearance, htCounterbore, htCountersink];
  ckHoleFine.Enabled := H.HoleType = htTapped;
  edHoleDia.Enabled := H.HoleType = htSimple;
  edHoleDepth.Enabled := H.EndCond = heBlind;
  ckHoleTip.Enabled := H.EndCond = heBlind;
  edThreadLen.Enabled := H.HoleType = htTapped;
  lbHoleInfo.Caption := H.Description;
end;

{ ---------- padroes e espelho ---------- }

function TCadPropManager.SeedNames(P: TCadPatternBase): string;
var
  I: Integer;
  F: TCadFeature;
begin
  Result := '';
  for I := 0 to High(P.Seeds) do
  begin
    F := FDoc.FindById(P.Seeds[I]);
    if F = nil then
      Continue;
    if Result <> '' then
      Result := Result + '; ';
    Result := Result + F.Name;
  end;
end;

procedure TCadPropManager.BuildPattern(P: TCadPatternBase);
var
  L: TCadLinearPattern;
  C: TCadCircularPattern;
begin
  Section('Operações a repetir');
  edSeeds := AddRef('Nomes (;) ou clique numa face da operação', SeedNames(P));
  if P is TCadLinearPattern then
  begin
    L := TCadLinearPattern(P);
    Section('Direção 1');
    edDirA := AddRef('x, y, z, linha, eixo ou face plana', L.Dir1);
    edSpacA := KeyEdit(AddEdit('Espaçamento (mm)', CadFmt(L.Spacing1)), 'spacing1');
    edCountA := AddEdit('Número de cópias (com a original)', IntToStr(L.Count1));
    ckRevA := AddCheck('Inverter direção', L.Reverse1);
    Section('Direção 2');
    ckUseB := AddCheck('Direção 2', L.UseDir2);
    edDirB := AddRef('x, y, z, linha, eixo ou face plana', L.Dir2);
    edSpacB := KeyEdit(AddEdit('Espaçamento (mm)', CadFmt(L.Spacing2)), 'spacing2');
    edCountB := AddEdit('Número de cópias', IntToStr(L.Count2));
    ckRevB := AddCheck('Inverter direção', L.Reverse2);
  end
  else if P is TCadCircularPattern then
  begin
    C := TCadCircularPattern(P);
    Section('Eixo');
    edDirA := AddRef('x, y, z, eixo, linha ou face cilíndrica', C.AxisRef);
    ckRevA := AddCheck('Inverter sentido', C.Reverse);
    Section('Cópias');
    edCountA := AddEdit('Número de cópias (com a original)', IntToStr(C.Count));
    edPatAngle := KeyEdit(AddEdit('Ângulo (°)', CadFmt(C.Angle)), 'angle');
    ckEqual := AddCheck('Espaçamento igual (ângulo = total)', C.EqualSpacing);
  end
  else if P is TCadMirror then
  begin
    Section('Plano do espelho');
    edMirrorPlane := AddRef('Plano ou face plana', TCadMirror(P).PlaneRef);
  end;
  SetActiveRef(edSeeds);
end;

procedure TCadPropManager.ReadPattern(P: TCadPatternBase);
var
  Parts: TStringList;
  I: Integer;
  F: TCadFeature;
  Ids: TCadIdArray;
  V: Double;
  L: TCadLinearPattern;
  C: TCadCircularPattern;
begin
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ';';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := edSeeds.Text;
    SetLength(Ids, 0);
    for I := 0 to Parts.Count - 1 do
    begin
      F := FDoc.FindByName(Trim(Parts[I]));
      if (F <> nil) and (F <> P) then
      begin
        SetLength(Ids, Length(Ids) + 1);
        Ids[High(Ids)] := F.Id;
      end;
    end;
    P.Seeds := Ids;
  finally
    Parts.Free;
  end;
  if P is TCadLinearPattern then
  begin
    L := TCadLinearPattern(P);
    L.Dir1 := Trim(edDirA.Text);
    if Num(edSpacA, V) then L.Spacing1 := V;
    L.Count1 := Max(1, StrToIntDef(Trim(edCountA.Text), L.Count1));
    L.Reverse1 := ckRevA.Checked;
    L.UseDir2 := ckUseB.Checked;
    L.Dir2 := Trim(edDirB.Text);
    if Num(edSpacB, V) then L.Spacing2 := V;
    L.Count2 := Max(1, StrToIntDef(Trim(edCountB.Text), L.Count2));
    L.Reverse2 := ckRevB.Checked;
    edDirB.Enabled := L.UseDir2;
    edSpacB.Enabled := L.UseDir2;
    edCountB.Enabled := L.UseDir2;
    ckRevB.Enabled := L.UseDir2;
  end
  else if P is TCadCircularPattern then
  begin
    C := TCadCircularPattern(P);
    C.AxisRef := Trim(edDirA.Text);
    C.Reverse := ckRevA.Checked;
    C.Count := Max(2, StrToIntDef(Trim(edCountA.Text), C.Count));
    if Num(edPatAngle, V) then C.Angle := V;
    C.EqualSpacing := ckEqual.Checked;
  end
  else if P is TCadMirror then
    TCadMirror(P).PlaneRef := Trim(edMirrorPlane.Text);
end;

{ ---------- eventos ---------- }

{ ---------- redimensionar (escala) ---------- }

procedure TCadPropManager.SetScaleSourceSize(DX, DY, DZ: Double);
var
  S: TCadScale;
begin
  if DX > CAD_TOL then FScaleOrigDX := DX else FScaleOrigDX := 100.0;
  if DY > CAD_TOL then FScaleOrigDY := DY else FScaleOrigDY := 100.0;
  if DZ > CAD_TOL then FScaleOrigDZ := DZ else FScaleOrigDZ := 100.0;
  if not (FFeature is TCadScale) then Exit;
  S := TCadScale(FFeature);
  FUpdating := True;
  try
    if edScaleX <> nil then
    begin
      edScaleX.Text := CadFmt(FScaleOrigDX * S.ScaleX, 2);
      edScaleX.Color := clWindow;
    end;
    if edScaleY <> nil then
    begin
      edScaleY.Text := CadFmt(FScaleOrigDY * S.ScaleY, 2);
      edScaleY.Color := clWindow;
    end;
    if edScaleZ <> nil then
    begin
      edScaleZ.Text := CadFmt(FScaleOrigDZ * S.ScaleZ, 2);
      edScaleZ.Color := clWindow;
    end;
    if edScalePct <> nil then
    begin
      edScalePct.Text := CadFmt(S.ScaleX * 100.0, 2);
      edScalePct.Color := clWindow;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TCadPropManager.SetScaleAxes(SX, SY, SZ: Double);
var
  S: TCadScale;
begin
  if not (FFeature is TCadScale) then Exit;
  if (SX <= 0.001) or (SY <= 0.001) or (SZ <= 0.001) then Exit;
  S := TCadScale(FFeature);
  S.ScaleX := SX;
  S.ScaleY := SY;
  S.ScaleZ := SZ;
  FUpdating := True;
  try
    if edScaleX <> nil then
    begin
      edScaleX.Text := CadFmt(FScaleOrigDX * S.ScaleX, 2);
      edScaleX.Color := clWindow;
    end;
    if edScaleY <> nil then
    begin
      edScaleY.Text := CadFmt(FScaleOrigDY * S.ScaleY, 2);
      edScaleY.Color := clWindow;
    end;
    if edScaleZ <> nil then
    begin
      edScaleZ.Text := CadFmt(FScaleOrigDZ * S.ScaleZ, 2);
      edScaleZ.Color := clWindow;
    end;
    if edScalePct <> nil then
    begin
      edScalePct.Text := CadFmt(S.ScaleX * 100.0, 2);
      edScalePct.Color := clWindow;
    end;
  finally
    FUpdating := False;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TCadPropManager.IsScaleAxesMode: Boolean;
begin
  Result := (FFeature is TCadScale) and (pcScale <> nil) and (pcScale.ActivePageIndex = 0);
end;

procedure TCadPropManager.BuildScale(S: TCadScale);
var
  TabAxes, TabProp: TTabSheet;
  Y: Integer;
  Btn: TSuiteButton;

  function TabLabel(AParent: TWinControl; const Text: string; AY: Integer): TLabel;
  begin
    Result := TLabel.Create(FBox);
    Result.Parent := AParent;
    Result.Left := 8;
    Result.Top := AY;
    Result.Caption := Text;
    Result.Font.Color := clSuiteText;
  end;

  function TabEdit(AParent: TWinControl; const AText: string; AY: Integer;
    ReadOnlyRef: Boolean = False): TEdit;
  begin
    Result := TEdit.Create(FBox);
    Result.Parent := AParent;
    Result.SetBounds(8, AY, 194, 24);
    Result.Text := AText;
    Result.OnChange := @Changed;
    if ReadOnlyRef then
    begin
      Result.ReadOnly := True;
      Result.OnEnter := @RefEnter;
    end;
  end;

begin
  if FScaleOrigDX <= CAD_TOL then FScaleOrigDX := 100.0;
  if FScaleOrigDY <= CAD_TOL then FScaleOrigDY := 100.0;
  if FScaleOrigDZ <= CAD_TOL then FScaleOrigDZ := 100.0;

  Section('Escala / Redimensionar');
  pcScale := TPageControl.Create(FBox);
  pcScale.Parent := FBox;
  pcScale.SetBounds(6, FY, 224, 290);

  TabAxes := TTabSheet.Create(pcScale);
  TabAxes.PageControl := pcScale;
  TabAxes.Caption := 'Eixos (mm)';

  TabProp := TTabSheet.Create(pcScale);
  TabProp.PageControl := pcScale;
  TabProp.Caption := 'Proporção (%)';

  { Aba 1: Eixos (mm) }
  Y := 8;
  TabLabel(TabAxes, 'Corpo (clique na vista)', Y);
  Inc(Y, 18);
  edScaleTarget := TabEdit(TabAxes, S.TargetBody, Y, True);
  FActiveRef := edScaleTarget;
  edScaleTarget.Color := ACTIVE_REF_COLOR;
  Inc(Y, 30);

  TabLabel(TabAxes, 'X (mm)', Y);
  Inc(Y, 18);
  edScaleX := TabEdit(TabAxes, CadFmt(FScaleOrigDX * S.ScaleX, 2), Y);
  Inc(Y, 28);

  TabLabel(TabAxes, 'Y (mm)', Y);
  Inc(Y, 18);
  edScaleY := TabEdit(TabAxes, CadFmt(FScaleOrigDY * S.ScaleY, 2), Y);
  Inc(Y, 28);

  TabLabel(TabAxes, 'Z (mm)', Y);
  Inc(Y, 18);
  edScaleZ := TabEdit(TabAxes, CadFmt(FScaleOrigDZ * S.ScaleZ, 2), Y);
  Inc(Y, 32);

  Btn := TSuiteButton.Create(FBox);
  Btn.Parent := TabAxes;
  Btn.SetBounds(8, Y, 194, 26);
  Btn.Caption := 'Restaurar 100%';
  Btn.SetLook(sbsSoft, clSuitePrimary, sikUndo);
  Btn.OnClick := @ScaleResetClick;
  Inc(Y, 32);

  TabLabel(TabAxes, 'Arraste as setas X, Y, Z na vista', Y);

  { Aba 2: Proporção (%) }
  Y := 12;
  TabLabel(TabProp, 'Proporção uniforme (%)', Y);
  Inc(Y, 20);
  edScalePct := TabEdit(TabProp, CadFmt(S.ScaleX * 100.0, 2), Y);
  Inc(Y, 34);

  Btn := TSuiteButton.Create(FBox);
  Btn.Parent := TabProp;
  Btn.SetBounds(8, Y, 194, 26);
  Btn.Caption := 'Restaurar 100%';
  Btn.SetLook(sbsSoft, clSuitePrimary, sikUndo);
  Btn.OnClick := @ScaleResetClick;

  if S.Mode = csmProportional then
    pcScale.ActivePageIndex := 1
  else
    pcScale.ActivePageIndex := 0;
  pcScale.OnChange := @ScaleTabChanged;
  Inc(FY, 296);
end;

procedure TCadPropManager.ReadScale(S: TCadScale);
var
  VX, VY, VZ, VPct: Double;
begin
  if edScaleTarget <> nil then
    S.TargetBody := Trim(edScaleTarget.Text);
  if (pcScale <> nil) and (pcScale.ActivePageIndex = 1) then
  begin
    S.Mode := csmProportional;
    if Num(edScalePct, VPct) and (VPct > 0.1) then
    begin
      S.ScaleX := VPct / 100.0;
      S.ScaleY := S.ScaleX;
      S.ScaleZ := S.ScaleX;
    end;
  end
  else
  begin
    S.Mode := csmAxes;
    if Num(edScaleX, VX) and (VX > CAD_TOL) and (FScaleOrigDX > CAD_TOL) then
      S.ScaleX := VX / FScaleOrigDX;
    if Num(edScaleY, VY) and (VY > CAD_TOL) and (FScaleOrigDY > CAD_TOL) then
      S.ScaleY := VY / FScaleOrigDY;
    if Num(edScaleZ, VZ) and (VZ > CAD_TOL) and (FScaleOrigDZ > CAD_TOL) then
      S.ScaleZ := VZ / FScaleOrigDZ;
  end;
  FMsg.Caption := S.Validate;
end;

procedure TCadPropManager.ScaleTabChanged(Sender: TObject);
var
  S: TCadScale;
begin
  if FUpdating or not (FFeature is TCadScale) then Exit;
  S := TCadScale(FFeature);
  FUpdating := True;
  try
    if (pcScale <> nil) and (pcScale.ActivePageIndex = 1) then
    begin
      S.Mode := csmProportional;
      S.ScaleY := S.ScaleX;
      S.ScaleZ := S.ScaleX;
      if edScalePct <> nil then
      begin
        edScalePct.Text := CadFmt(S.ScaleX * 100.0, 2);
        edScalePct.Color := clWindow;
      end;
    end
    else
    begin
      S.Mode := csmAxes;
      if edScaleX <> nil then edScaleX.Text := CadFmt(FScaleOrigDX * S.ScaleX, 2);
      if edScaleY <> nil then edScaleY.Text := CadFmt(FScaleOrigDY * S.ScaleY, 2);
      if edScaleZ <> nil then edScaleZ.Text := CadFmt(FScaleOrigDZ * S.ScaleZ, 2);
    end;
  finally
    FUpdating := False;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCadPropManager.ScaleResetClick(Sender: TObject);
begin
  SetScaleAxes(1.0, 1.0, 1.0);
end;

procedure TCadPropManager.Changed(Sender: TObject);
begin
  if FUpdating or (FFeature = nil) then
    Exit;
  FUpdating := True;
  try
    if FFeature is TCadExtrude then
      ReadExtrude(TCadExtrude(FFeature))
    else if FFeature is TCadRevolve then
      ReadRevolve(TCadRevolve(FFeature))
    else if FFeature is TCadSweep then
      ReadSweep(TCadSweep(FFeature))
    else if FFeature is TCadPlane then
      ReadPlane(TCadPlane(FFeature))
    else if FFeature is TCadAxis then
      ReadAxis(TCadAxis(FFeature))
    else if FFeature is TCadLoft then
      ReadLoft(TCadLoft(FFeature))
    else if FFeature is TCadDraft then
      ReadDraft(TCadDraft(FFeature))
    else if FFeature is TCadRib then
      ReadRib(TCadRib(FFeature))
    else if FFeature is TCadHole then
      ReadHole(TCadHole(FFeature))
    else if FFeature is TCadPatternBase then
      ReadPattern(TCadPatternBase(FFeature))
    else if (FFeature is TCadBlendBase) or (FFeature is TCadShell) then
      ReadBlend(FFeature)
    else if FFeature is TCadModelThread then
      ReadThread(TCadModelThread(FFeature))
    else if FFeature is TCadGear then
      ReadGear(TCadGear(FFeature))
    else if FFeature is TCadScale then
      ReadScale(TCadScale(FFeature));
  finally
    FUpdating := False;
  end;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCadPropManager.OkClick(Sender: TObject);
begin
  if Assigned(FOnOK) then
    FOnOK(Self);
end;

procedure TCadPropManager.CancelClick(Sender: TObject);
begin
  if Assigned(FOnCancel) then
    FOnCancel(Self);
end;

end.
