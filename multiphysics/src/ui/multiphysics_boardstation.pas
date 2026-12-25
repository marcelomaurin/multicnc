unit multiphysics_boardstation;

{ Bancada da placa (etapa Circuito): desenho da placa com LEDs e botoes vivos,
  saidas e serial no centro; arquivos, execucao, entradas, analise e
  alimentacao no painel da direita. So simula: nao grava em placa nenhuma e
  nao abre porta serial. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls, ComCtrls, Spin,
  LCLType, StrUtils, fpjson, jsonparser, multisuite_controls, multisuite_icons, makepcb_model, makepcb_render,
  multiphysics_board, multiphysics_boardsim;

const
  FIRMWARE_FILE = '.msfw.json';

type
  TBoardView = class(TCustomControl)
  private
    FRenderer: TMPRenderer;
    FBoard: TSimBoard;
    FSim: TBoardSim;
    FPressed: Integer;            { entrada apertada com o mouse }
    FOnInput: TNotifyEvent;
    function ViewPort: TMPViewport;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    MarkOn: Boolean;
    MarkX, MarkY: Double;
    Selected: Integer;            { entrada escolhida na lista ou no desenho }
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { ponto da tela no centro do componente (testes) }
    function PartPoint(C: Integer): TPoint;
    property OnInput: TNotifyEvent read FOnInput write FOnInput;
  end;

  TBoardStatusEvent = procedure(const S: string) of object;

  TBoardStation = class(TComponent)
  private
    FTimer: TTimer;
    FLast: QWord;
    FSimTime, FRealTime: Double;
    FTick: Integer;
    FUpdating: Boolean;
    FFindings: TBoardFindings;
    FProgram: string;
    FNets: array of Integer;
    FOnStatus: TBoardStatusEvent;
    LbFiles, LbRun, LbInput, LbFinding: TLabel;
    EdSupply: TFloatSpinEdit;
    CbPlus, CbMinus: TComboBox;
    LsFindings, LsInputs, LsOutputs: TListBox;
    CkInput: TCheckBox;
    TrInput: TTrackBar;
    MmSerial: TMemo;
    EdSerial: TEdit;
    BtRun, BtPause: TSuiteButton;
    function Btn(AParent: TWinControl; const AName, AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind;
      Handler: TNotifyEvent): TSuiteButton;
    function Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer; Bold: Boolean = False): TLabel;
    function List(AParent: TWinControl; const AName: string; X, Y, W, H: Integer): TListBox;
    procedure Status(const S: string);
    procedure FillNets;
    procedure FillInputs;
    procedure FillFindings;
    procedure FillOutputs;
    procedure ShowFiles;
    procedure ShowInput;
    procedure UpdateButtons;
    procedure OpenBoardClick(Sender: TObject);
    procedure OpenProgramClick(Sender: TObject);
    procedure AnalyzeClick(Sender: TObject);
    procedure RunClick(Sender: TObject);
    procedure PauseClick(Sender: TObject);
    procedure RestartClick(Sender: TObject);
    procedure SupplyChange(Sender: TObject);
    procedure FindingClick(Sender: TObject);
    procedure InputClick(Sender: TObject);
    procedure InputChange(Sender: TObject);
    procedure ViewInput(Sender: TObject);
    procedure SendClick(Sender: TObject);
    procedure SerialKey(Sender: TObject; var Key: Char);
    procedure TimerTick(Sender: TObject);
    function GetRunning: Boolean;
  public
    Board: TSimBoard;
    Sim: TBoardSim;
    Center: TPanel;               { vai no lugar do grafico }
    View: TBoardView;
    { cada etapa do teste de placa tem a sua pagina: arquivos e alimentacao, ligacoes e programa rodando }
    constructor CreateStation(AOwner: TComponent; FilePage, CheckPage, RunPage, Work: TWinControl; Y: Integer);
    destructor Destroy; override;
    { levantam excecao com a explicacao e mantem o que estava aberto }
    procedure LoadBoard(const FN: string);
    procedure LoadProgram(const FN: string);      { .hex ou firmware.msfw.json }
    procedure Analyze;
    { False = nao pode rodar; o motivo fica na tela }
    function Start: Boolean;
    procedure Pause;
    { um passo de Dt segundos, como o temporizador faz }
    procedure Advance(Dt: Double; MaxMs: Integer);
    function HasBoard: Boolean;
    { problemas e saidas, para o relatorio }
    function ReportText: string;
    { fecha a placa e o programa (teste novo) }
    procedure CloseAll;
    { reaplica tensao e redes escolhidas nos campos }
    procedure ApplySupply;
    property ProgramFile: string read FProgram;
    property Running: Boolean read GetRunning;
    property Findings: TBoardFindings read FFindings;
    property OnStatus: TBoardStatusEvent read FOnStatus write FOnStatus;
  end;

function IsBoardFile(const FN: string): Boolean;
function IsFirmwareFile(const FN: string): Boolean;

implementation

function IsBoardFile(const FN: string): Boolean;
begin
  Result := SameText(ExtractFileExt(FN), '.mpcb') or SameText(ExtractFileExt(FN), '.lpcb');
end;

function IsFirmwareFile(const FN: string): Boolean;
begin
  Result := SameText(ExtractFileExt(FN), '.hex') or
    SameText(Copy(FN, Length(FN) - Length(FIRMWARE_FILE) + 1, MaxInt), FIRMWARE_FILE);
end;

{ ---------------- desenho ---------------- }

constructor TBoardView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered := True;
  Color := clSuiteSurface;
  FRenderer := TMPRenderer.Create;
  FRenderer.Mode := vmRealWorld;
  FRenderer.ShowRatsnest := False;
  FRenderer.ShowGrid := False;
  FPressed := -1;
  Selected := -1;
end;

destructor TBoardView.Destroy;
begin
  FRenderer.Free;
  inherited Destroy;
end;

function TBoardView.ViewPort: TMPViewport;
begin
  Result.Scale := Max(0.1, Min((ClientWidth - 40) / Max(1, FBoard.Doc.BoardW), (ClientHeight - 40) / Max(1, FBoard.Doc.BoardH)));
  Result.OX := (ClientWidth - FBoard.Doc.BoardW * Result.Scale) / 2;
  Result.OY := (ClientHeight + FBoard.Doc.BoardH * Result.Scale) / 2;
end;

function TBoardView.PartPoint(C: Integer): TPoint;
var
  Q: TMPPoint;
begin
  with FBoard.Doc.Component(C) do
    Q := LocalToWorld((Footprint.BodyX1 + Footprint.BodyX2) / 2, (Footprint.BodyY1 + Footprint.BodyY2) / 2);
  Result := MPToScreen(ViewPort, Q.X, Q.Y);
end;

function LedColor(const Value: string): TColor;
var
  S: string;
begin
  S := LowerCase(Value);
  if Pos('verm', S) > 0 then Result := RGBToColor(255, 50, 40)
  else if Pos('azul', S) > 0 then Result := RGBToColor(70, 130, 255)
  else if Pos('amar', S) > 0 then Result := RGBToColor(255, 215, 40)
  else if Pos('branc', S) > 0 then Result := RGBToColor(255, 255, 255)
  else if Pos('laranj', S) > 0 then Result := RGBToColor(255, 140, 30)
  else Result := RGBToColor(70, 255, 90);
end;

procedure TBoardView.Paint;
var
  V: TMPViewport;
  I, R, K: Integer;
  P: TPoint;
  Glow: Double;
  C, Dark: TColor;
  B: TMPRect;

  function Mix(A, Z: TColor; T: Double): TColor;
  begin
    Result := RGBToColor(Round(Red(A) + (Red(Z) - Red(A)) * T), Round(Green(A) + (Green(Z) - Green(A)) * T),
      Round(Blue(A) + (Blue(Z) - Blue(A)) * T));
  end;

begin
  Canvas.Brush.Color := ColorToRGB(Color);
  Canvas.FillRect(ClientRect);
  if (FBoard = nil) or (FBoard.Doc.ComponentCount = 0) then
  begin
    Canvas.Font.Color := clSuiteMuted;
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(24, 24, 'Abra uma placa do MakePCB (.mpcb) ou do LaserPCB (.lpcb).');
    Exit;
  end;
  V := ViewPort;
  FRenderer.Doc := FBoard.Doc;
  FRenderer.Paint(Canvas, V, ClientRect);
  for I := 0 to FBoard.Doc.ComponentCount - 1 do
    if FBoard.PartKind(I) = pkLED then
    begin
      P := PartPoint(I);
      with FBoard.Doc.Component(I).Footprint do
        R := Max(4, Round(Max(BodyX2 - BodyX1, BodyY2 - BodyY1) * V.Scale * 0.5));
      C := LedColor(FBoard.Doc.Component(I).Value);
      Dark := Mix(clBlack, C, 0.28);
      { o olho percebe a corrente de forma comprimida }
      Glow := Min(1, Sqrt(Max(0, FSim.Part[I].Current) / 0.010));
      if FSim.Part[I].Current < 1e-5 then Glow := 0;
      Canvas.Pen.Style := psClear;
      Canvas.Brush.Style := bsSolid;
      if Glow > 0.05 then
        for K := 3 downto 1 do
        begin
          Canvas.Brush.Color := Mix(RGBToColor(30, 90, 50), C, Glow * (0.55 - 0.13 * K));
          Canvas.Ellipse(P.X - R - 3 * K, P.Y - R - 3 * K, P.X + R + 3 * K, P.Y + R + 3 * K);
        end;
      Canvas.Brush.Color := Mix(Dark, C, Glow);
      Canvas.Ellipse(P.X - R, P.Y - R, P.X + R, P.Y + R);
      Canvas.Pen.Style := psSolid;
    end;
  for I := 0 to High(FSim.Inputs) do
    if FSim.Inputs[I].Comp >= 0 then
    begin
      B := FBoard.Doc.Component(FSim.Inputs[I].Comp).Bounds;
      if (FSim.Inputs[I].Kind = pkSwitch) and (FSim.Inputs[I].Value >= 0.5) then
      begin
        P := PartPoint(FSim.Inputs[I].Comp);
        R := Max(4, Round(1.75 * V.Scale));
        Canvas.Brush.Style := bsSolid;
        Canvas.Brush.Color := clSuitePrimary;
        Canvas.Pen.Color := clWhite;
        Canvas.Ellipse(P.X - R, P.Y - R, P.X + R, P.Y + R);
      end;
      if I = Selected then
      begin
        Canvas.Brush.Style := bsClear;
        Canvas.Pen.Color := MP_SELECT_COLOR;
        Canvas.Pen.Width := 2;
        P := MPToScreen(V, B.MinX, B.MaxY);
        Canvas.Rectangle(P.X - 4, P.Y - 4, MPToScreen(V, B.MaxX, B.MinY).X + 5, MPToScreen(V, B.MaxX, B.MinY).Y + 5);
        Canvas.Pen.Width := 1;
      end;
    end;
  if MarkOn then
  begin
    P := MPToScreen(V, MarkX, MarkY);
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Width := 3;
    Canvas.Pen.Color := clRed;
    Canvas.Ellipse(P.X - 14, P.Y - 14, P.X + 14, P.Y + 14);
    Canvas.Pen.Width := 1;
  end;
end;

procedure TBoardView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  Q: TMPPoint;
  B: TMPRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or (FBoard = nil) or (FBoard.Doc.ComponentCount = 0) then Exit;
  Q := MPToBoard(ViewPort, X, Y);
  for I := 0 to High(FSim.Inputs) do
  begin
    if FSim.Inputs[I].Comp < 0 then Continue;
    B := FBoard.Doc.Component(FSim.Inputs[I].Comp).Bounds;
    if (Q.X < B.MinX) or (Q.X > B.MaxX) or (Q.Y < B.MinY) or (Q.Y > B.MaxY) then Continue;
    Selected := I;
    if FSim.Inputs[I].Kind = pkSwitch then
    begin
      FPressed := I;
      FSim.SetInput(I, 1);
    end;
    if Assigned(FOnInput) then FOnInput(Self);
    Invalidate;
    Exit;
  end;
end;

procedure TBoardView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button <> mbLeft) or (FPressed < 0) then Exit;
  if FPressed <= High(FSim.Inputs) then FSim.SetInput(FPressed, 0);
  FPressed := -1;
  if Assigned(FOnInput) then FOnInput(Self);
  Invalidate;
end;

{ ---------------- montagem da tela ---------------- }

function TBoardStation.Btn(AParent: TWinControl; const AName, AText: string; X, Y, W: Integer; AIcon: TSuiteIconKind;
  Handler: TNotifyEvent): TSuiteButton;
begin
  Result := TSuiteButton.Create(Self);
  Result.Name := AName;
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 30);
  Result.Caption := AText;
  Result.SetLook(sbsSoft, clSuitePrimary, AIcon);
  Result.OnClick := Handler;
end;

function TBoardStation.Lbl(AParent: TWinControl; const AText: string; X, Y, W, H: Integer; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False;
  Result.SetBounds(X, Y, W, H);
  Result.Caption := AText;
  if Bold then
  begin
    Result.Font.Style := [fsBold];
    Result.Font.Color := clSuiteText;
  end
  else Result.Font.Color := clSuiteMuted;
end;

function TBoardStation.List(AParent: TWinControl; const AName: string; X, Y, W, H: Integer): TListBox;
begin
  Result := TListBox.Create(Self);
  Result.Name := AName;
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, H);
  Result.ShowHint := True;
end;

constructor TBoardStation.CreateStation(AOwner: TComponent; FilePage, CheckPage, RunPage, Work: TWinControl; Y: Integer);
var
  Strip, Left, Right, Send: TPanel;
  Split: TSplitter;
  L: TLabel;
begin
  inherited Create(AOwner);
  Board := TSimBoard.Create;
  Sim := TBoardSim.Create(Board);

  Btn(FilePage, 'BoardOpenButton', 'Abrir placa...', 16, Y, 140, sikFolder, @OpenBoardClick);
  Btn(FilePage, 'BoardProgramButton', 'Abrir programa...', 166, Y, 140, sikFolder, @OpenProgramClick);
  LbFiles := Lbl(FilePage, '', 16, Y + 40, 290, 40);
  BtRun := Btn(RunPage, 'BoardRunButton', 'Rodar', 16, Y, 90, sikPlay, @RunClick);
  BtPause := Btn(RunPage, 'BoardPauseButton', 'Pausar', 112, Y, 90, sikPause, @PauseClick);
  Btn(RunPage, 'BoardRestartButton', 'Reiniciar', 208, Y, 98, sikUndo, @RestartClick);
  LbRun := Lbl(RunPage, '', 16, Y + 38, 290, 50);

  Lbl(RunPage, 'Entradas', 16, Y + 94, 290, 18, True);
  LsInputs := List(RunPage, 'BoardInputs', 16, Y + 114, 290, 200);
  LsInputs.OnClick := @InputClick;
  CkInput := TCheckBox.Create(Self);
  CkInput.Name := 'BoardInputCheck';
  CkInput.Parent := RunPage;
  CkInput.SetBounds(16, Y + 322, 190, 22);
  CkInput.OnChange := @InputChange;
  LbInput := Lbl(RunPage, '', 206, Y + 324, 100, 18);
  LbInput.Alignment := taRightJustify;
  TrInput := TTrackBar.Create(Self);
  TrInput.Name := 'BoardInputTrack';
  TrInput.Parent := RunPage;
  TrInput.SetBounds(10, Y + 346, 302, 32);
  TrInput.Max := 100;
  TrInput.TickStyle := tsNone;
  TrInput.OnChange := @InputChange;

  Lbl(CheckPage, 'Problemas encontrados', 16, Y + 6, 180, 18, True);
  Btn(CheckPage, 'BoardAnalyzeButton', 'Analisar', 206, Y, 100, sikTarget, @AnalyzeClick);
  LsFindings := List(CheckPage, 'BoardFindings', 16, Y + 38, 290, 300);
  LbFinding := Lbl(CheckPage, 'Escolha um problema para ver o texto inteiro e o lugar na placa.', 16, Y + 346, 290, 150);
  LsFindings.OnClick := @FindingClick;

  Lbl(FilePage, 'Alimentacao (V)', 16, Y + 96, 100, 18);
  EdSupply := TFloatSpinEdit.Create(Self);
  EdSupply.Name := 'BoardSupply';
  EdSupply.Parent := FilePage;
  EdSupply.SetBounds(16, Y + 115, 90, 26);
  EdSupply.MinValue := 1.8;
  EdSupply.MaxValue := 24;
  EdSupply.Increment := 0.1;
  EdSupply.DecimalPlaces := 2;
  EdSupply.Value := 5;
  EdSupply.OnChange := @SupplyChange;
  Lbl(FilePage, 'Rede do positivo', 116, Y + 96, 190, 18);
  CbPlus := TComboBox.Create(Self);
  CbPlus.Name := 'BoardPlus';
  CbPlus.Parent := FilePage;
  CbPlus.Style := csDropDownList;
  CbPlus.SetBounds(116, Y + 115, 190, 26);
  CbPlus.OnChange := @SupplyChange;
  Lbl(FilePage, 'Rede do GND', 116, Y + 148, 190, 18);
  CbMinus := TComboBox.Create(Self);
  CbMinus.Name := 'BoardMinus';
  CbMinus.Parent := FilePage;
  CbMinus.Style := csDropDownList;
  CbMinus.SetBounds(116, Y + 167, 190, 26);
  CbMinus.OnChange := @SupplyChange;

  Center := TPanel.Create(Self);
  Center.Parent := Work;
  Center.Align := alClient;
  Center.BevelOuter := bvNone;
  Center.Visible := False;
  Strip := TPanel.Create(Self);
  Strip.Parent := Center;
  Strip.Align := alBottom;
  Strip.Height := 170;
  Strip.BevelOuter := bvNone;
  Left := TPanel.Create(Self);
  Left.Parent := Strip;
  Left.Align := alLeft;
  Left.Width := 330;
  Left.BevelOuter := bvNone;
  Left.Color := clSuiteCard;
  L := Lbl(Left, '  Saidas', 0, 0, 100, 20, True);
  L.Align := alTop;
  LsOutputs := List(Left, 'BoardOutputs', 0, 20, 100, 100);
  LsOutputs.Align := alClient;
  Split := TSplitter.Create(Self);
  Split.Parent := Strip;
  Split.Align := alLeft;
  Split.Left := 400;
  Right := TPanel.Create(Self);
  Right.Parent := Strip;
  Right.Align := alClient;
  Right.BevelOuter := bvNone;
  Right.Color := clSuiteCard;
  L := Lbl(Right, '  Serial do programa', 0, 0, 100, 20, True);
  L.Align := alTop;
  Send := TPanel.Create(Self);
  Send.Parent := Right;
  Send.Align := alBottom;
  Send.Height := 34;
  Send.BevelOuter := bvNone;
  Btn(Send, 'BoardSendButton', 'Enviar', 0, 2, 90, sikSend, @SendClick).Align := alRight;
  EdSerial := TEdit.Create(Self);
  EdSerial.Name := 'BoardSerialEdit';
  EdSerial.Text := '';
  EdSerial.Parent := Send;
  EdSerial.Align := alClient;
  EdSerial.OnKeyPress := @SerialKey;
  MmSerial := TMemo.Create(Self);
  MmSerial.Name := 'BoardSerialMemo';
  MmSerial.Clear;
  MmSerial.Parent := Right;
  MmSerial.Align := alClient;
  MmSerial.ReadOnly := True;
  MmSerial.ScrollBars := ssAutoVertical;
  MmSerial.Font.Name := 'Consolas';
  View := TBoardView.Create(Self);
  View.Parent := Center;
  View.Align := alClient;
  View.FBoard := Board;
  View.FSim := Sim;
  View.OnInput := @ViewInput;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 40;
  FTimer.OnTimer := @TimerTick;
  ShowFiles;
  ShowInput;
  UpdateButtons;
end;

destructor TBoardStation.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  Sim.Free;
  Board.Free;
  inherited Destroy;
end;

procedure TBoardStation.Status(const S: string);
begin
  if Assigned(FOnStatus) then FOnStatus(S);
end;

function TBoardStation.HasBoard: Boolean;
begin
  Result := Board.Doc.ComponentCount > 0;
end;

procedure TBoardStation.ApplySupply;
begin
  SupplyChange(nil);
end;

procedure TBoardStation.CloseAll;
var
  Empty: TMPDocument;
begin
  Pause;
  Empty := TMPDocument.Create;
  try
    Board.Assign(Empty);
  finally
    Empty.Free;
  end;
  Board.FileName := '';
  FProgram := '';
  Sim.MCU.Unload;
  FFindings := nil;
  View.MarkOn := False;
  View.Selected := -1;
  MmSerial.Clear;
  FillNets;
  Sim.Rebuild;
  FillInputs;
  LsFindings.Items.Clear;
  LsOutputs.Items.Clear;
  ShowFiles;
  UpdateButtons;
  View.Invalidate;
end;

function TBoardStation.ReportText: string;
begin
  Result := LbFiles.Caption + LineEnding + Format('Alimentacao: %.2f V, positivo em %s, GND em %s',
    [EdSupply.Value, CbPlus.Text, CbMinus.Text]) + LineEnding + LineEnding + 'Ligacoes:' + LineEnding + LsFindings.Items.Text;
  if Sim.MCU.Cycles > 0 then
    Result := Result + LineEnding + Format('Programa: %.2f s rodados', [Sim.MCU.Seconds]) + LineEnding + LsOutputs.Items.Text +
      IfThen(MmSerial.Text <> '', LineEnding + 'Serial:' + LineEnding + MmSerial.Text, '');
end;

function TBoardStation.GetRunning: Boolean;
begin
  Result := FTimer.Enabled;
end;

procedure TBoardStation.ShowFiles;
var
  A, B: string;
begin
  if HasBoard then A := ExtractFileName(Board.FileName) else A := 'nenhuma';
  if FProgram <> '' then B := ExtractFileName(FProgram) else B := 'nenhum (.hex)';
  LbFiles.Caption := 'Placa: ' + A + LineEnding + 'Programa: ' + B;
end;

procedure TBoardStation.UpdateButtons;
begin
  BtRun.Enabled := HasBoard and not Running;
  BtPause.Enabled := Running;
  if Running then Exit;
  if not HasBoard then LbRun.Caption := 'Abra a placa e o programa compilado do ATmega328P.'
  else if Sim.Problem <> '' then LbRun.Caption := Sim.Problem
  else if Sim.MCU.Cycles = 0 then LbRun.Caption := 'Pronto para rodar.'
  else LbRun.Caption := Format('Parado em %.2f s de programa.', [Sim.MCU.Seconds]);
end;

{ ---------------- arquivos ---------------- }

procedure TBoardStation.LoadBoard(const FN: string);
begin
  Board.LoadFromFile(FN);
  Pause;
  Sim.Supply := EdSupply.Value;
  View.MarkOn := False;
  View.Selected := -1;
  MmSerial.Clear;
  FillNets;
  Sim.Rebuild;
  FillInputs;
  Analyze;
  FillOutputs;
  ShowFiles;
  UpdateButtons;
  View.Invalidate;
end;

procedure TBoardStation.LoadProgram(const FN: string);
var
  L: TStringList;
  J: TJSONData;
  O: TJSONObject;
  Image, Other, Fam, Chip: string;
begin
  Image := FN;
  Other := '';
  if SameText(ExtractFileExt(FN), '.json') then
  begin
    { firmware.msfw.json, gravado pelo MNote2 }
    L := TStringList.Create;
    J := nil;
    try
      L.LoadFromFile(FN);
      J := GetJSON(L.Text);
      if not (J is TJSONObject) or (TJSONObject(J).Get('format', '') <> 'multisuite-firmware') then
        raise Exception.Create('Este arquivo nao e um programa da suite (firmware.msfw.json).');
      O := TJSONObject(J);
      if O.Get('version', 0) <> 1 then
        raise Exception.Create('Versao de firmware.msfw.json ainda nao suportada.');
      Fam := LowerCase(O.Get('family', ''));
      Chip := LowerCase(O.Get('mcu', ''));
      if (Fam <> 'avr') or (Pos('atmega328p', Chip) <> 1) then
        raise Exception.CreateFmt('O programa e para %s (%s). Por enquanto o MultiPhysics so roda programas do ATmega328P.',
          [Chip, UpperCase(Fam)]);
      Image := O.Get('image', '');
      if Image = '' then raise Exception.Create('O firmware.msfw.json nao diz qual e o arquivo .hex.');
      if ExtractFileDrive(Image) = '' then
        Image := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(FN)) + Image);
      if not FileExists(Image) then raise Exception.Create('Programa nao encontrado: ' + Image);
      Other := O.Get('board', '');
      if (Other <> '') and (ExtractFileDrive(Other) = '') then
        Other := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(FN)) + Other);
      if (Other <> '') and FileExists(Other) then LoadBoard(Other);
      Sim.MCU.LoadHexFile(Image);
      Sim.MCU.ClockHz := EnsureRange(O.Get('clock_hz', 16000000), 1000000, 20000000);
    finally
      J.Free;
      L.Free;
    end;
  end
  else
  begin
    Sim.MCU.LoadHexFile(Image);
    Sim.MCU.ClockHz := 16000000;
  end;
  Pause;
  FProgram := Image;
  MmSerial.Clear;
  Sim.Restart;
  ShowFiles;
  FillOutputs;
  UpdateButtons;
  View.Invalidate;
end;

procedure TBoardStation.OpenBoardClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Placa (*.mpcb;*.lpcb)|*.mpcb;*.lpcb';
    if not D.Execute then Exit;
    try
      LoadBoard(D.FileName);
    except
      on E: Exception do MessageDlg('Abrir placa', E.Message, mtError, [mbOK], 0);
    end;
  finally
    D.Free;
  end;
end;

procedure TBoardStation.OpenProgramClick(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Filter := 'Programa compilado (*.hex;*.msfw.json)|*.hex;*.msfw.json';
    if not D.Execute then Exit;
    try
      LoadProgram(D.FileName);
    except
      on E: Exception do MessageDlg('Abrir programa', E.Message, mtError, [mbOK], 0);
    end;
  finally
    D.Free;
  end;
end;

{ ---------------- alimentacao e analise ---------------- }

procedure TBoardStation.FillNets;
var
  I, N: Integer;
begin
  FUpdating := True;
  try
    CbPlus.Items.Clear;
    CbMinus.Items.Clear;
    FNets := nil;
    for I := 0 to Board.Doc.NetCount - 1 do
      if Board.NetPads(I) > 1 then
      begin
        N := Length(FNets);
        SetLength(FNets, N + 1);
        FNets[N] := I;
        CbPlus.Items.Add(Board.NetText(I));
        CbMinus.Items.Add(Board.NetText(I));
        if I = Board.NetPlus then CbPlus.ItemIndex := N;
        if I = Board.NetMinus then CbMinus.ItemIndex := N;
      end;
  finally
    FUpdating := False;
  end;
end;

procedure TBoardStation.SupplyChange(Sender: TObject);
begin
  if FUpdating then Exit;
  Pause;
  if CbPlus.ItemIndex >= 0 then Board.NetPlus := FNets[CbPlus.ItemIndex];
  if CbMinus.ItemIndex >= 0 then Board.NetMinus := FNets[CbMinus.ItemIndex];
  Sim.Supply := EdSupply.Value;
  Sim.Restart;
  if HasBoard then Analyze;
  FillOutputs;
  UpdateButtons;
end;

procedure TBoardStation.Analyze;
var
  W: TBoardFindings;
  I, N: Integer;
begin
  FFindings := Board.Analyze;
  if not Running then
  begin
    { o programa parado nao aciona nada: sobra o que a placa faz sozinha }
    Sim.Restart;
    Sim.CheckStatic;
    W := Sim.TakeWarnings;
    N := Length(FFindings);
    SetLength(FFindings, N + Length(W));
    for I := 0 to High(W) do FFindings[N + I] := W[I];
  end;
  FillFindings;
end;

procedure TBoardStation.FillFindings;
var
  I, Bad: Integer;
begin
  Bad := 0;
  LsFindings.Items.BeginUpdate;
  try
    LsFindings.Items.Clear;
    for I := 0 to High(FFindings) do
    begin
      LsFindings.Items.Add(FindingLevelName(FFindings[I].Level) + ': ' + FFindings[I].Text);
      if FFindings[I].Level = flError then Inc(Bad);
    end;
    if Length(FFindings) = 0 then LsFindings.Items.Add('Nenhum problema encontrado.');
  finally
    LsFindings.Items.EndUpdate;
  end;
  LsFindings.Hint := '';
  Status(Format('Analise da placa: %d erro(s), %d aviso(s) e nota(s).', [Bad, Length(FFindings) - Bad]));
end;

procedure TBoardStation.AnalyzeClick(Sender: TObject);
begin
  if not HasBoard then
  begin
    Status('Abra uma placa primeiro.');
    Exit;
  end;
  Pause;
  Analyze;
  FillOutputs;
  UpdateButtons;
end;

procedure TBoardStation.FindingClick(Sender: TObject);
var
  I: Integer;
begin
  I := LsFindings.ItemIndex;
  View.MarkOn := (I >= 0) and (I <= High(FFindings)) and FFindings[I].HasPos;
  if View.MarkOn then
  begin
    View.MarkX := FFindings[I].X;
    View.MarkY := FFindings[I].Y;
  end;
  if (I >= 0) and (I <= High(FFindings)) then
  begin
    { a lista corta textos longos: o texto inteiro vai para a barra e a dica }
    LsFindings.Hint := FFindings[I].Text;
    LbFinding.Caption := FFindings[I].Text;
    Status(FFindings[I].Text);
  end;
  View.Invalidate;
end;

{ ---------------- entradas ---------------- }

procedure TBoardStation.FillInputs;
var
  I: Integer;
begin
  LsInputs.Items.Clear;
  for I := 0 to High(Sim.Inputs) do LsInputs.Items.Add(Sim.Inputs[I].Text);
  if LsInputs.Items.Count > 0 then LsInputs.ItemIndex := 0;
  View.Selected := LsInputs.ItemIndex;
  ShowInput;
end;

procedure TBoardStation.ShowInput;
var
  I: Integer;
begin
  FUpdating := True;
  try
    I := LsInputs.ItemIndex;
    CkInput.Visible := False;
    TrInput.Visible := False;
    LbInput.Caption := '';
    if (I < 0) or (I > High(Sim.Inputs)) then Exit;
    case Sim.Inputs[I].Kind of
      pkSwitch:
        begin
          CkInput.Visible := True;
          CkInput.Caption := 'Apertado';
          CkInput.Checked := Sim.Inputs[I].Value >= 0.5;
        end;
      pkPot, pkLDR:
        begin
          TrInput.Visible := True;
          TrInput.Position := Round(Sim.Inputs[I].Value * 100);
          LbInput.Caption := IntToStr(TrInput.Position) + '%';
        end;
      else
        begin
          CkInput.Visible := True;
          CkInput.Caption := 'Aplicar tensao de fora';
          CkInput.Checked := Sim.Inputs[I].Value >= 0;
          TrInput.Visible := CkInput.Checked;
          if CkInput.Checked then
          begin
            TrInput.Position := Round(Sim.Inputs[I].Value / Sim.Supply * 100);
            LbInput.Caption := Format('%.2f V', [Sim.Inputs[I].Value]);
          end;
        end;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TBoardStation.InputClick(Sender: TObject);
begin
  View.Selected := LsInputs.ItemIndex;
  ShowInput;
  View.Invalidate;
end;

procedure TBoardStation.InputChange(Sender: TObject);
var
  I: Integer;
begin
  I := LsInputs.ItemIndex;
  if FUpdating or (I < 0) or (I > High(Sim.Inputs)) then Exit;
  case Sim.Inputs[I].Kind of
    pkSwitch: Sim.SetInput(I, Ord(CkInput.Checked));
    pkPot, pkLDR: Sim.SetInput(I, TrInput.Position / 100);
    else
      if not CkInput.Checked then Sim.SetInput(I, -1)
      else if Sender = CkInput then Sim.SetInput(I, 0)
      else Sim.SetInput(I, TrInput.Position / 100 * Sim.Supply);
  end;
  ShowInput;
  View.Invalidate;
end;

procedure TBoardStation.ViewInput(Sender: TObject);
begin
  if View.Selected <= LsInputs.Items.Count - 1 then LsInputs.ItemIndex := View.Selected;
  ShowInput;
end;

{ ---------------- execucao ---------------- }

function TBoardStation.Start: Boolean;
begin
  Result := Sim.Problem = '';
  if not Result then
  begin
    LbRun.Caption := Sim.Problem;
    Status(Sim.Problem);
    Exit;
  end;
  FLast := GetTickCount64;
  FSimTime := 0;
  FRealTime := 0;
  FTimer.Enabled := True;
  UpdateButtons;
  Status('Programa rodando na placa simulada.');
end;

procedure TBoardStation.Pause;
begin
  FTimer.Enabled := False;
  if HasBoard then FillOutputs;
  UpdateButtons;
end;

procedure TBoardStation.RunClick(Sender: TObject);
begin
  Start;
end;

procedure TBoardStation.PauseClick(Sender: TObject);
begin
  Pause;
end;

procedure TBoardStation.RestartClick(Sender: TObject);
begin
  if not HasBoard then Exit;
  Sim.Restart;
  MmSerial.Clear;
  FLast := GetTickCount64;
  FSimTime := 0;
  FRealTime := 0;
  FillOutputs;
  UpdateButtons;
  View.Invalidate;
end;

procedure TBoardStation.Advance(Dt: Double; MaxMs: Integer);
var
  S: string;
  W: TBoardFindings;
  I, N: Integer;
begin
  FSimTime := FSimTime + Sim.Advance(Dt, MaxMs);
  S := Sim.MCU.TakeSerial;
  if S <> '' then
  begin
    { bytes que nao sao texto viram ponto }
    for I := 1 to Length(S) do
      if (S[I] < ' ') and not (S[I] in [#9, #10, #13]) or (S[I] > '~') then S[I] := '.';
    if MmSerial.Lines.Count > 500 then
    begin
      MmSerial.Lines.BeginUpdate;
      while MmSerial.Lines.Count > 300 do MmSerial.Lines.Delete(0);
      MmSerial.Lines.EndUpdate;
    end;
    MmSerial.SelStart := MaxInt;
    MmSerial.SelText := S;
    MmSerial.SelStart := MaxInt;
  end;
  W := Sim.TakeWarnings;
  if Length(W) > 0 then
  begin
    { o que aparece rodando vai para o alto da lista }
    N := Length(FFindings);
    SetLength(FFindings, N + Length(W));
    for I := N - 1 downto 0 do FFindings[I + Length(W)] := FFindings[I];
    for I := 0 to High(W) do FFindings[I] := W[I];
    FillFindings;
    Status(W[0].Text);
  end;
  if Sim.MCU.Error <> '' then
  begin
    Pause;
    LbRun.Caption := Sim.MCU.Error;
    Status('Programa parou: ' + Sim.MCU.Error);
  end;
end;

procedure TBoardStation.TimerTick(Sender: TObject);
var
  T: QWord;
  Dt: Double;
begin
  T := GetTickCount64;
  Dt := Min(0.1, (T - FLast) / 1000);
  FLast := T;
  if Dt <= 0 then Exit;
  FRealTime := FRealTime + Dt;
  Advance(Dt, 30);
  Inc(FTick);
  if FTick mod 5 = 0 then
  begin
    FillOutputs;
    if Running then
      LbRun.Caption := Format('Rodando: %.1f s de programa, a %.0f%% da velocidade real. Placa: %.1f mA (sem o chip).',
        [Sim.MCU.Seconds, 100 * FSimTime / Max(0.001, FRealTime), Sim.SupplyCurrent * 1000]);
    if FRealTime > 2 then begin FRealTime := 0; FSimTime := 0; end;
  end;
  View.Invalidate;
end;

procedure TBoardStation.FillOutputs;
var
  L: TStringList;
  I, Top: Integer;
  R: TPartReading;
  S: string;
begin
  L := TStringList.Create;
  try
    if HasBoard then
    begin
      for I := 0 to Board.Doc.ComponentCount - 1 do
      begin
        R := Sim.Part[I];
        S := Board.Doc.Component(I).Ref;
        case Board.PartKind(I) of
          pkLED:
            if R.Current < 1e-5 then L.Add(S + ' (LED): apagado')
            else if R.Current > 0.98 * R.Peak then L.Add(Format('%s (LED): aceso, %.1f mA', [S, R.Current * 1000]))
            else L.Add(Format('%s (LED): %.0f%% do tempo aceso, pico %.1f mA', [S, 100 * R.Current / R.Peak, R.Peak * 1000]));
          pkBuzzer:
            if Abs(R.Current) < 1e-5 then L.Add(S + ' (buzzer): parado')
            else L.Add(Format('%s (buzzer): ligado, media de %.1f mA', [S, R.Current * 1000]));
        end;
      end;
      if Board.MCU >= 0 then
        for I := 0 to 23 do
          if (Board.MCUPad(I) >= 0) and Sim.PinIsOutput(I) then
            L.Add(Format('Pino %s: saida, media de %.2f V', [SignalName(I), Sim.PinVolts(I)]));
    end;
    if L.Text = LsOutputs.Items.Text then Exit;
    Top := LsOutputs.TopIndex;
    LsOutputs.Items.Assign(L);
    if Top < LsOutputs.Items.Count then LsOutputs.TopIndex := Top;
  finally
    L.Free;
  end;
end;

{ ---------------- serial ---------------- }

procedure TBoardStation.SendClick(Sender: TObject);
begin
  if (EdSerial.Text = '') or not Sim.MCU.Loaded then Exit;
  Sim.MCU.SendSerial(EdSerial.Text + #10);
  EdSerial.Text := '';
end;

procedure TBoardStation.SerialKey(Sender: TObject; var Key: Char);
begin
  if Key <> #13 then Exit;
  Key := #0;
  SendClick(nil);
end;

end.
