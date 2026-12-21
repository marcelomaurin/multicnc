unit multiarm_cmdeditor;

{ MultiArm - editor de comandos: protocolos dos bracos (dialetos do
  tradutor), comandos do usuario (macros) e referencia do padrao.

  Os protocolos prontos (Doctor, Padrao MultiArm, SSC-32, G-code) ficam so
  para leitura: "Duplicar" cria uma copia editavel. A edicao acontece numa
  copia da biblioteca; "Salvar" devolve tudo de uma vez. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Grids, Dialogs,
  multisuite_controls, multisuite_icons, multisuite_i18n, multiarm_protocol;

type
  TMACommandEditor = class(TForm)
  private
    FTarget: TMAProtocolLibrary;
    FLib: TMAProtocolLibrary;
    FCur: Integer;
    FMacroCur: Integer;
    FUpdating: Boolean;
    Pages: TPageControl;
    StatusLbl: TLabel;
    { protocolos }
    DialectList: TListBox;
    NameEdit, DecEdit, BaudEdit, GripOpenEdit, GripClosedEdit, TrackEdit, TimeEdit, FeedEdit,
      OkEdit, ErrEdit: TEdit;
    LineEndBox: TComboBox;
    NotesMemo: TMemo;
    CmdGrid, AxisGrid: TStringGrid;
    ReadOnlyLbl: TLabel;
    DupButton, DelButton, AxisAddButton, AxisDelButton: TSuiteButton;
    { macros }
    MacroList: TListBox;
    MacroNameEdit, MacroDescEdit: TEdit;
    MacroBody: TMemo;
    function Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
      AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
    function Edit(AParent: TWinControl; const ACaption: string; X, Y, W: Integer): TEdit;
    procedure BuildDialectTab(P: TWinControl);
    procedure BuildMacroTab(P: TWinControl);
    procedure BuildReferenceTab(P: TWinControl);
    procedure FillDialectList;
    procedure LoadDialect(I: Integer);
    function StoreDialect(out AError: string): Boolean;
    procedure FillMacroList;
    procedure LoadMacro(I: Integer);
    procedure SetStatus(const S: string; AError: Boolean = False);
    procedure DialectSelect(Sender: TObject);
    procedure DupClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure AxisAddClick(Sender: TObject);
    procedure AxisDelClick(Sender: TObject);
    procedure MacroSelect(Sender: TObject);
    procedure MacroNewClick(Sender: TObject);
    procedure MacroApplyClick(Sender: TObject);
    procedure MacroDelClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    constructor CreateFor(AOwner: TComponent; ALib: TMAProtocolLibrary; const ASelectId: string);
    destructor Destroy; override;
    { para os testes }
    property Lib: TMAProtocolLibrary read FLib;
  end;

{ abre o editor; True se o usuario salvou (ALib ja atualizada) }
function EditProtocols(AOwner: TComponent; ALib: TMAProtocolLibrary; const ASelectId: string): Boolean;

implementation

var
  FS: TFormatSettings;

function Num(V: Double): string;
begin
  Result := FormatFloat('0.######', V, FS);
end;

function ParseD(const S: string; out V: Double): Boolean;
begin
  Result := TryStrToFloat(StringReplace(Trim(S), ',', '.', []), V, FS) and not IsNan(V);
end;

function EditProtocols(AOwner: TComponent; ALib: TMAProtocolLibrary; const ASelectId: string): Boolean;
var F: TMACommandEditor;
begin
  F := TMACommandEditor.CreateFor(AOwner, ALib, ASelectId);
  try
    SuiteTranslateForm(F);
    Result := F.ShowModal = mrOk;
  finally F.Free; end;
end;

function TMACommandEditor.Btn(AParent: TWinControl; const AText: string; X, Y, W: Integer;
  AIcon: TSuiteIconKind; AHandler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 34);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := AHandler;
end;

function TMACommandEditor.Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.SetBounds(X, Y, W, H);
  Result.WordWrap := True;
  Result.Caption := AText;
  Result.Font.Color := clSuiteMuted;
end;

function TMACommandEditor.Edit(AParent: TWinControl; const ACaption: string; X, Y, W: Integer): TEdit;
begin
  Lbl(AParent, ACaption, X, Y, W, 18);
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y + 20, W, 28);
end;

constructor TMACommandEditor.CreateFor(AOwner: TComponent; ALib: TMAProtocolLibrary; const ASelectId: string);
var
  Header: TSuiteHeader; Footer: TPanel; Tab: TTabSheet; B: TSuiteButton; Err: string; I: Integer;
begin
  inherited CreateNew(AOwner, 1);
  FTarget := ALib;
  FLib := TMAProtocolLibrary.Create;
  FLib.LoadFromJSON(ALib.ToJSON, Err);
  FCur := -1;
  FMacroCur := -1;
  Caption := 'Editor de comandos • MultiArm';
  Width := 1120; Height := 780;
  Constraints.MinWidth := 980; Constraints.MinHeight := 640;
  Position := poOwnerFormCenter;
  Font.Name := SUITE_FONT; Font.Size := 10;
  Color := clSuiteSurface;

  Header := TSuiteHeader.Create(Self);
  Header.Parent := Self; Header.Align := alTop; Header.Height := 72;
  Header.Setup('Editor de comandos', 'Protocolos dos bracos, comandos do usuario e o padrao MultiArm', sikTerminal);

  Footer := TPanel.Create(Self);
  Footer.Parent := Self; Footer.Align := alBottom; Footer.Height := 60;
  Footer.BevelOuter := bvNone; Footer.Color := clSuiteCard;
  StatusLbl := Lbl(Footer, '', 16, 12, 700, 40);
  StatusLbl.Anchors := [akLeft, akTop, akRight];
  B := Btn(Footer, 'Cancelar', Footer.Width - 270, 13, 120, sikClose, @CancelClick);
  B.Anchors := [akTop, akRight];
  B := Btn(Footer, 'Salvar', Footer.Width - 140, 13, 124, sikSave, @SaveClick);
  B.SetLook(sbsSolid, clSuitePrimary, sikSave);
  B.Anchors := [akTop, akRight];

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self; Pages.Align := alClient;
  Pages.BorderSpacing.Around := 8;
  Tab := TTabSheet.Create(Self); Tab.PageControl := Pages; Tab.Caption := 'Protocolos dos bracos';
  BuildDialectTab(Tab);
  Tab := TTabSheet.Create(Self); Tab.PageControl := Pages; Tab.Caption := 'Meus comandos';
  BuildMacroTab(Tab);
  Tab := TTabSheet.Create(Self); Tab.PageControl := Pages; Tab.Caption := 'Referencia do padrao';
  BuildReferenceTab(Tab);

  FillDialectList;
  I := FLib.IndexOfDialect(ASelectId);
  if I < 0 then I := 0;
  DialectList.ItemIndex := I;
  LoadDialect(I);
  FillMacroList;
  if MacroList.Count > 0 then begin MacroList.ItemIndex := 0; LoadMacro(0); end;
end;

destructor TMACommandEditor.Destroy;
begin
  FLib.Free;
  inherited Destroy;
end;

procedure TMACommandEditor.BuildDialectTab(P: TWinControl);
var LeftP: TPanel; S: TScrollBox; K: TMACmdKind; Y: Integer;
begin
  LeftP := TPanel.Create(Self);
  LeftP.Parent := P; LeftP.Align := alLeft; LeftP.Width := 250;
  LeftP.BevelOuter := bvNone; LeftP.Color := clSuiteCard;
  Lbl(LeftP, 'PROTOCOLOS', 12, 12, 220, 20).Font.Style := [fsBold];
  DialectList := TListBox.Create(Self);
  DialectList.Parent := LeftP; DialectList.SetBounds(12, 36, 226, 420);
  DialectList.Anchors := [akLeft, akTop, akBottom];
  DialectList.OnClick := @DialectSelect;
  DupButton := Btn(LeftP, 'Duplicar', 12, 466, 108, sikCopy, @DupClick);
  DupButton.Anchors := [akLeft, akBottom];
  DelButton := Btn(LeftP, 'Excluir', 130, 466, 108, sikTrash, @DelClick);
  DelButton.Anchors := [akLeft, akBottom];
  Lbl(LeftP, 'Os protocolos prontos sao so leitura: duplique para criar o do seu braco.', 12, 510, 226, 60)
    .Anchors := [akLeft, akBottom];

  S := TScrollBox.Create(Self);
  S.Parent := P; S.Align := alClient; S.BorderStyle := bsNone; S.Color := clSuiteCard;
  S.HorzScrollBar.Visible := False; S.VertScrollBar.Tracking := True;
  ReadOnlyLbl := Lbl(S, '', 16, 8, 780, 20);
  ReadOnlyLbl.Font.Color := clSuiteWarning;
  NameEdit := Edit(S, 'Nome', 16, 32, 360);
  LineEndBox := TComboBox.Create(Self);
  Lbl(S, 'Fim de linha', 392, 32, 110, 18);
  LineEndBox.Parent := S; LineEndBox.SetBounds(392, 52, 110, 28);
  LineEndBox.Style := csDropDownList;
  LineEndBox.Items.CommaText := 'LF,CR,CRLF';
  DecEdit := Edit(S, 'Casas decimais', 518, 32, 110);
  BaudEdit := Edit(S, 'Velocidade (bps)', 644, 32, 140);
  GripOpenEdit := Edit(S, 'Garra aberta {garra}', 16, 88, 140);
  GripClosedEdit := Edit(S, 'Garra fechada', 172, 88, 140);
  TrackEdit := Edit(S, 'mm por unidade da esteira', 328, 88, 170);
  TimeEdit := Edit(S, 'Tempo a 100% (ms)', 514, 88, 130);
  FeedEdit := Edit(S, 'Avanco a 100% {feed}', 660, 88, 124);
  OkEdit := Edit(S, 'Resposta de confirmacao (trechos separados por |)', 16, 144, 376);
  ErrEdit := Edit(S, 'Resposta de erro', 408, 144, 376);
  Lbl(S, 'Notas', 16, 200, 200, 18);
  NotesMemo := TMemo.Create(Self);
  NotesMemo.Parent := S; NotesMemo.SetBounds(16, 220, 768, 52);
  NotesMemo.ScrollBars := ssVertical;

  Y := 284;
  Lbl(S, 'COMANDOS: o texto que sai para o equipamento em cada comando do padrao. Vazio = o equipamento nao tem.',
    16, Y, 768, 20).Font.Style := [fsBold];
  CmdGrid := TStringGrid.Create(Self);
  CmdGrid.Parent := S; CmdGrid.SetBounds(16, Y + 24, 768, 380);
  CmdGrid.ColCount := 3; CmdGrid.FixedCols := 1; CmdGrid.FixedRows := 1;
  CmdGrid.RowCount := Ord(High(TMACmdKind)) + 2;
  CmdGrid.ColWidths[0] := 120; CmdGrid.ColWidths[1] := 300; CmdGrid.ColWidths[2] := 340;
  CmdGrid.Cells[0, 0] := 'Comando'; CmdGrid.Cells[1, 0] := 'Modelo no equipamento';
  CmdGrid.Cells[2, 0] := 'O que faz';
  CmdGrid.Options := CmdGrid.Options + [goEditing, goColSizing] - [goRangeSelect];
  CmdGrid.DefaultRowHeight := 24;
  for K := Low(TMACmdKind) to High(TMACmdKind) do
  begin
    CmdGrid.Cells[0, Ord(K) + 1] := MA_COMMANDS[K].Name;
    CmdGrid.Cells[2, Ord(K) + 1] := MA_COMMANDS[K].Syntax + ' - ' + MA_COMMANDS[K].Help;
  end;

  Y := Y + 418;
  Lbl(S, 'EIXOS: valor no equipamento = (angulo - 90) x escala + deslocamento. Eixo sem canal nao existe no equipamento.',
    16, Y, 768, 20).Font.Style := [fsBold];
  AxisGrid := TStringGrid.Create(Self);
  AxisGrid.Parent := S; AxisGrid.SetBounds(16, Y + 24, 520, 200);
  AxisGrid.ColCount := 4; AxisGrid.FixedCols := 1; AxisGrid.FixedRows := 1;
  AxisGrid.ColWidths[0] := 70; AxisGrid.ColWidths[1] := 120; AxisGrid.ColWidths[2] := 150; AxisGrid.ColWidths[3] := 150;
  AxisGrid.Cells[0, 0] := 'Eixo'; AxisGrid.Cells[1, 0] := 'Canal {ch}';
  AxisGrid.Cells[2, 0] := 'Escala'; AxisGrid.Cells[3, 0] := 'Deslocamento';
  AxisGrid.Options := AxisGrid.Options + [goEditing] - [goRangeSelect];
  AxisGrid.DefaultRowHeight := 24;
  AxisAddButton := Btn(S, 'Mais eixo', 552, Y + 24, 140, sikNew, @AxisAddClick);
  AxisDelButton := Btn(S, 'Menos eixo', 552, Y + 64, 140, sikTrash, @AxisDelClick);

  Y := Y + 236;
  Lbl(S, 'MARCADORES: {eixo} {angulo} {ch} {v} (por eixo); [[...]] repete o trecho para cada eixo em MOVEJUNTAS; ' +
    '{garra} {pct} (garra); {mm} {passos} {t} (esteira); {n} (passos relativos); {ms} {s} (espera); ' +
    '{vel} {tempo} {feed} (velocidade); \n separa linhas.', 16, Y, 768, 60);
end;

procedure TMACommandEditor.BuildMacroTab(P: TWinControl);
var LeftP: TPanel; S: TPanel;
begin
  LeftP := TPanel.Create(Self);
  LeftP.Parent := P; LeftP.Align := alLeft; LeftP.Width := 250;
  LeftP.BevelOuter := bvNone; LeftP.Color := clSuiteCard;
  Lbl(LeftP, 'MEUS COMANDOS', 12, 12, 220, 20).Font.Style := [fsBold];
  MacroList := TListBox.Create(Self);
  MacroList.Parent := LeftP; MacroList.SetBounds(12, 36, 226, 420);
  MacroList.Anchors := [akLeft, akTop, akBottom];
  MacroList.OnClick := @MacroSelect;
  Btn(LeftP, 'Novo', 12, 466, 108, sikNew, @MacroNewClick).Anchors := [akLeft, akBottom];
  Btn(LeftP, 'Excluir', 130, 466, 108, sikTrash, @MacroDelClick).Anchors := [akLeft, akBottom];

  S := TPanel.Create(Self);
  S.Parent := P; S.Align := alClient; S.BevelOuter := bvNone; S.Color := clSuiteCard;
  Lbl(S, 'Um comando seu e uma lista de linhas do padrao com {1}, {2}... no lugar dos argumentos. ' +
    'Depois de salvo, use no script como qualquer comando: PEGAR=120 chama PEGAR com {1} = 120. ' +
    'Um comando pode chamar outro.', 16, 12, 760, 44);
  MacroNameEdit := Edit(S, 'Nome (letras, numeros e _)', 16, 60, 240);
  MacroDescEdit := Edit(S, 'Descricao', 272, 60, 504);
  Lbl(S, 'Linhas do comando', 16, 116, 300, 18);
  MacroBody := TMemo.Create(Self);
  MacroBody.Parent := S; MacroBody.SetBounds(16, 136, 760, 380);
  MacroBody.Anchors := [akLeft, akTop, akRight, akBottom];
  MacroBody.ScrollBars := ssBoth; MacroBody.WordWrap := False;
  MacroBody.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'monospace'{$ENDIF};
  Btn(S, 'Aplicar comando', 16, 528, 200, sikTarget, @MacroApplyClick).Anchors := [akLeft, akBottom];
end;

procedure TMACommandEditor.BuildReferenceTab(P: TWinControl);
var M: TMemo; K: TMACmdKind;
begin
  M := TMemo.Create(Self);
  M.Parent := P; M.Align := alClient; M.BorderSpacing.Around := 8;
  M.ReadOnly := True; M.ScrollBars := ssVertical;
  M.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'monospace'{$ENDIF};
  M.Lines.Add('PADRAO DE COMANDOS MULTIARM - a sintaxe do firmware Doctor para qualquer braco');
  M.Lines.Add('Uma linha por comando: NOME ou NOME=arg1,arg2 ; ponto decimal; comentarios com # ; ou //');
  M.Lines.Add('Angulo: 90 = centro da junta. Eixo: juntas do braco a partir de 1, sem a esteira.');
  M.Lines.Add('');
  M.Lines.Add('Comandos do Doctor (iguais ao firmware):');
  for K := Low(TMACmdKind) to High(TMACmdKind) do
    if MA_COMMANDS[K].Doctor then
      M.Lines.Add(Format(SuiteTr('  %-24s %s'), [MA_COMMANDS[K].Syntax, MA_COMMANDS[K].Help]));
  M.Lines.Add('');
  M.Lines.Add('Extensoes do padrao (o Doctor nao tem; o tradutor converte ou o computador faz):');
  for K := Low(TMACmdKind) to High(TMACmdKind) do
    if not MA_COMMANDS[K].Doctor then
      M.Lines.Add(Format(SuiteTr('  %-24s %s'), [MA_COMMANDS[K].Syntax, MA_COMMANDS[K].Help]));
  M.Lines.Add('');
  M.Lines.Add('Equipamento com firmware no padrao: responde OK a cada linha e ERRO=motivo quando recusa.');
  M.Lines.Add('Detalhes: multiarm/docs/PADRAO_COMANDOS.md');
end;

procedure TMACommandEditor.SetStatus(const S: string; AError: Boolean);
begin
  StatusLbl.Caption := SuiteTr(S);
  if AError then StatusLbl.Font.Color := clSuiteDanger else StatusLbl.Font.Color := clSuiteMuted;
end;

procedure TMACommandEditor.FillDialectList;
var I: Integer;
begin
  DialectList.Items.BeginUpdate;
  try
    DialectList.Items.Clear;
    for I := 0 to FLib.DialectCount - 1 do
      if FLib.Dialects[I].Builtin then DialectList.Items.Add(FLib.Dialects[I].Name + '  (pronto)')
      else DialectList.Items.Add(FLib.Dialects[I].Name);
  finally DialectList.Items.EndUpdate; end;
end;

procedure TMACommandEditor.LoadDialect(I: Integer);
var D: TMADialect; K: TMACmdKind; J: Integer; RO: Boolean;
begin
  FCur := I;
  if (I < 0) or (I >= FLib.DialectCount) then Exit;
  D := FLib.Dialects[I];
  FUpdating := True;
  try
    RO := D.Builtin;
    NameEdit.Text := D.Name;
    LineEndBox.ItemIndex := Max(0, LineEndBox.Items.IndexOf(UpperCase(D.LineEnd)));
    DecEdit.Text := IntToStr(D.Decimals);
    BaudEdit.Text := IntToStr(D.BaudRate);
    GripOpenEdit.Text := Num(D.GripOpen);
    GripClosedEdit.Text := Num(D.GripClosed);
    TrackEdit.Text := Num(D.TrackMmPerUnit);
    TimeEdit.Text := IntToStr(D.TimeBaseMs);
    FeedEdit.Text := Num(D.MaxFeed);
    OkEdit.Text := D.ReplyOk;
    ErrEdit.Text := D.ReplyError;
    NotesMemo.Text := D.Notes;
    for K := Low(TMACmdKind) to High(TMACmdKind) do
      CmdGrid.Cells[1, Ord(K) + 1] := D.Template(K);
    AxisGrid.RowCount := Length(D.Axes) + 1;
    for J := 0 to High(D.Axes) do
    begin
      AxisGrid.Cells[0, J + 1] := IntToStr(J + 1);
      AxisGrid.Cells[1, J + 1] := D.Axes[J].Channel;
      AxisGrid.Cells[2, J + 1] := Num(D.Axes[J].Scale);
      AxisGrid.Cells[3, J + 1] := Num(D.Axes[J].Offset);
    end;
    NameEdit.ReadOnly := RO; DecEdit.ReadOnly := RO; BaudEdit.ReadOnly := RO;
    GripOpenEdit.ReadOnly := RO; GripClosedEdit.ReadOnly := RO; TrackEdit.ReadOnly := RO;
    TimeEdit.ReadOnly := RO; FeedEdit.ReadOnly := RO; OkEdit.ReadOnly := RO; ErrEdit.ReadOnly := RO;
    NotesMemo.ReadOnly := RO; LineEndBox.Enabled := not RO;
    if RO then
    begin
      CmdGrid.Options := CmdGrid.Options - [goEditing];
      AxisGrid.Options := AxisGrid.Options - [goEditing];
      ReadOnlyLbl.Caption := 'Protocolo pronto (so leitura). Use Duplicar para criar uma copia editavel.';
    end
    else
    begin
      CmdGrid.Options := CmdGrid.Options + [goEditing];
      AxisGrid.Options := AxisGrid.Options + [goEditing];
      ReadOnlyLbl.Caption := 'Protocolo do usuario: edite e clique em Salvar.';
    end;
    DelButton.Enabled := not RO;
    AxisAddButton.Enabled := not RO;
    AxisDelButton.Enabled := not RO and (Length(D.Axes) > 0);
  finally FUpdating := False; end;
end;

function TMACommandEditor.StoreDialect(out AError: string): Boolean;
var D: TMADialect; K: TMACmdKind; J, N: Integer; V: Double; Ax: TMADialectAxes;

  function Need(E: TEdit; const What: string; out AV: Double): Boolean;
  begin
    Result := ParseD(E.Text, AV);
    if not Result then AError := What + ': numero invalido';
  end;

begin
  AError := '';
  Result := True;
  if (FCur < 0) or (FCur >= FLib.DialectCount) then Exit;
  D := FLib.Dialects[FCur];
  if D.Builtin then Exit;
  Result := False;
  if Trim(NameEdit.Text) = '' then begin AError := 'Informe o nome do protocolo'; Exit; end;
  if not TryStrToInt(Trim(DecEdit.Text), N) or (N < 0) or (N > 6) then
  begin AError := 'Casas decimais: 0 a 6'; Exit; end;
  D.Decimals := N;
  if not TryStrToInt(Trim(BaudEdit.Text), N) or (N < 300) then begin AError := 'Velocidade (bps) invalida'; Exit; end;
  D.BaudRate := N;
  if not Need(GripOpenEdit, 'Garra aberta', V) then Exit; D.GripOpen := V;
  if not Need(GripClosedEdit, 'Garra fechada', V) then Exit; D.GripClosed := V;
  if not Need(TrackEdit, 'mm por unidade da esteira', V) or (V < 0) then
  begin if AError = '' then AError := 'mm por unidade da esteira nao pode ser negativo'; Exit; end;
  D.TrackMmPerUnit := V;
  if not TryStrToInt(Trim(TimeEdit.Text), N) or (N < 0) then begin AError := 'Tempo a 100%: inteiro em ms'; Exit; end;
  D.TimeBaseMs := N;
  if not Need(FeedEdit, 'Avanco a 100%', V) then Exit; D.MaxFeed := V;
  D.Name := Trim(NameEdit.Text);
  D.LineEnd := LineEndBox.Text;
  D.ReplyOk := Trim(OkEdit.Text);
  D.ReplyError := Trim(ErrEdit.Text);
  D.Notes := Trim(NotesMemo.Text);
  for K := Low(TMACmdKind) to High(TMACmdKind) do
    D.SetTemplate(K, CmdGrid.Cells[1, Ord(K) + 1]);
  SetLength(Ax, AxisGrid.RowCount - 1);
  for J := 1 to AxisGrid.RowCount - 1 do
  begin
    Ax[J - 1].Channel := Trim(AxisGrid.Cells[1, J]);
    if not ParseD(AxisGrid.Cells[2, J], Ax[J - 1].Scale) or not ParseD(AxisGrid.Cells[3, J], Ax[J - 1].Offset) then
    begin
      AError := Format(SuiteTr('Eixo %d: escala e deslocamento precisam ser numeros'), [J]);
      Exit;
    end;
  end;
  D.Axes := Ax;
  DialectList.Items[FCur] := D.Name;
  Result := True;
end;

procedure TMACommandEditor.DialectSelect(Sender: TObject);
var E: string; I: Integer;
begin
  if FUpdating then Exit;
  I := DialectList.ItemIndex;
  if I = FCur then Exit;
  if not StoreDialect(E) then
  begin
    SetStatus(E, True);
    DialectList.ItemIndex := FCur;
    Exit;
  end;
  LoadDialect(I);
  SetStatus('');
end;

procedure TMACommandEditor.DupClick(Sender: TObject);
var E: string; D: TMADialect;
begin
  if (FCur < 0) or not StoreDialect(E) then begin SetStatus(E, True); Exit; end;
  D := FLib.AddCopy(FLib.Dialects[FCur], FLib.Dialects[FCur].Name + ' (copia)');
  FillDialectList;
  DialectList.ItemIndex := FLib.IndexOfDialect(D.Id);
  LoadDialect(DialectList.ItemIndex);
  SetStatus('Copia criada: ajuste o nome, os comandos e os eixos do seu braco.');
  NameEdit.SetFocus;
end;

procedure TMACommandEditor.DelClick(Sender: TObject);
begin
  if (FCur < 0) or FLib.Dialects[FCur].Builtin then Exit;
  if MessageDlg(SuiteTr('Excluir o protocolo?'), FLib.Dialects[FCur].Name, mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  FLib.DeleteDialect(FCur);
  FCur := -1;
  FillDialectList;
  DialectList.ItemIndex := 0;
  LoadDialect(0);
end;

procedure TMACommandEditor.AxisAddClick(Sender: TObject);
var R: Integer;
begin
  R := AxisGrid.RowCount;
  AxisGrid.RowCount := R + 1;
  AxisGrid.Cells[0, R] := IntToStr(R);
  AxisGrid.Cells[1, R] := '';
  AxisGrid.Cells[2, R] := '1';
  AxisGrid.Cells[3, R] := '90';
  AxisDelButton.Enabled := True;
end;

procedure TMACommandEditor.AxisDelClick(Sender: TObject);
begin
  if AxisGrid.RowCount > 1 then AxisGrid.RowCount := AxisGrid.RowCount - 1;
  AxisDelButton.Enabled := AxisGrid.RowCount > 1;
end;

procedure TMACommandEditor.FillMacroList;
var I: Integer;
begin
  MacroList.Items.Clear;
  for I := 0 to High(FLib.Macros) do MacroList.Items.Add(FLib.Macros[I].Name);
end;

procedure TMACommandEditor.LoadMacro(I: Integer);
begin
  FMacroCur := I;
  if (I < 0) or (I > High(FLib.Macros)) then
  begin
    MacroNameEdit.Text := ''; MacroDescEdit.Text := ''; MacroBody.Clear;
    Exit;
  end;
  MacroNameEdit.Text := FLib.Macros[I].Name;
  MacroDescEdit.Text := FLib.Macros[I].Description;
  MacroBody.Text := FLib.Macros[I].Body;
end;

procedure TMACommandEditor.MacroSelect(Sender: TObject);
begin
  LoadMacro(MacroList.ItemIndex);
end;

procedure TMACommandEditor.MacroNewClick(Sender: TObject);
begin
  MacroList.ItemIndex := -1;
  LoadMacro(-1);
  MacroNameEdit.Text := 'PEGAR';
  MacroDescEdit.Text := 'Abre a pinca, desce o ombro ate {1} graus e fecha a pinca';
  MacroBody.Text := 'GARRA=0' + LineEnding + 'MOVESERVO=2,{1}' + LineEnding + 'GARRA=100' + LineEnding +
    'MOVESERVO=2,150';
  MacroNameEdit.SetFocus;
  SetStatus('Ajuste o nome e as linhas e clique em Aplicar comando.');
end;

procedure TMACommandEditor.MacroApplyClick(Sender: TObject);
var E, OldName: string; I: Integer;
begin
  OldName := '';
  if FMacroCur >= 0 then OldName := FLib.Macros[FMacroCur].Name;
  if not FLib.SetMacro(MacroNameEdit.Text, Trim(MacroDescEdit.Text), TrimRight(MacroBody.Text), E) then
  begin
    SetStatus(StringReplace(Trim(E), LineEnding, '  ', [rfReplaceAll]), True);
    Exit;
  end;
  { renomeado: a versao com o nome antigo sai }
  if (OldName <> '') and not SameText(OldName, Trim(MacroNameEdit.Text)) then
  begin
    I := FLib.MacroIndex(OldName);
    if I >= 0 then FLib.DeleteMacro(I);
  end;
  FillMacroList;
  I := FLib.MacroIndex(Trim(MacroNameEdit.Text));
  MacroList.ItemIndex := I;
  FMacroCur := I;
  SetStatus(Format(SuiteTr('Comando %s pronto para usar no script.'), [UpperCase(Trim(MacroNameEdit.Text))]));
end;

procedure TMACommandEditor.MacroDelClick(Sender: TObject);
begin
  if FMacroCur < 0 then Exit;
  FLib.DeleteMacro(FMacroCur);
  FillMacroList;
  LoadMacro(-1);
end;

procedure TMACommandEditor.SaveClick(Sender: TObject);
var E: string;
begin
  if not StoreDialect(E) then begin SetStatus(E, True); Pages.ActivePageIndex := 0; Exit; end;
  if not FTarget.LoadFromJSON(FLib.ToJSON, E) then begin SetStatus(E, True); Exit; end;
  ModalResult := mrOk;
end;

procedure TMACommandEditor.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

initialization
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
end.
