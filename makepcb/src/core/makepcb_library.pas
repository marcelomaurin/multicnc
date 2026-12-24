unit makepcb_library;

{ Biblioteca de footprints do MakePCB (galeria de componentes).

  Familias no estilo do PCB Wizard: resistores, capacitores, diodos/LEDs,
  transistores, circuitos integrados, conectores, diversos e pads/vias.
  Medidas em mm; passo padrao de 0,1 pol (2,54 mm). A origem de cada
  footprint e o centro dos pads, para girar no proprio lugar.

  Pads de furo passante: redondo 1,8 mm / furo 0,8 mm; pino 1 de CIs e
  conectores e quadrado. Os pads ficam com folga para isolacao a laser. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, makepcb_model;

type
  TMPLibrary = class
  private
    FItems: TList;
    FRemoved: TList;     { removidos da galeria, mas ainda podem estar na placa }
    FCategories: TStringList;
    FUserStamp, FSharedError: string;
    function Add(const AName, ACategory, ADesc, APrefix, AValue: string): TMPFootprint;
    procedure Build;
    procedure Axial(const AName, ADesc: string; PitchIn: Double; Kind: TMPBodyKind;
      BodyL, BodyD: Double; Color: LongWord; const Prefix, Value, Category: string);
    procedure Radial(const AName, ADesc: string; Pitch, BodyD: Double; Kind: TMPBodyKind;
      Color: LongWord; const Prefix, Value, Category: string; Polarized: Boolean);
    procedure DIL(Pins: Integer; RowIn: Double);
    procedure Header(Cols, Rows: Integer);
    procedure Terminal(Ways: Integer);
    procedure SILPack(Pins: Integer);
    procedure Chip(const AName, ADesc: string; PadW, PadH, Span: Double; Kind: TMPBodyKind;
      BodyL, BodyW: Double; Color: LongWord; const Prefix, Value: string);
    procedure SOIC(Pins: Integer);
    { CI DIP com nome de peca (microcontrolador, memoria...); RowMM = fileiras }
    procedure DILPart(const AName, ACategory, ADesc: string; Pins: Integer; RowMM: Double;
      const Prefix, Value: string);
    { CI SMD de duas fileiras; Row = centro a centro das fileiras de pads }
    procedure SOICPart(const AName, ACategory, ADesc: string; Pins: Integer; Row, BodyW: Double;
      const Prefix, Value: string);
    { CI SMD de quatro lados (TQFP); Span = centro a centro de pads opostos }
    procedure QFP(const AName, ACategory, ADesc: string; PerSide: Integer; Pitch, Span, BodyW: Double;
      const Prefix, Value: string);
    { modulo/placa com duas fileiras de pinos de 2,54 mm (ESP32, NodeMCU, Arduino Nano) }
    procedure Module(const AName, ADesc: string; PerSide: Integer; RowMM, BodyL, BodyW: Double;
      Color: LongWord; const Prefix, Value: string);
    { modulo com uma fileira de pinos e corpo deslocado para um lado (LCD, sensores) }
    procedure SILModule(const AName, ACategory, ADesc: string; Pins: Integer; Pitch, BodyL, BodyW,
      BodyDY: Double; Color: LongWord; const Prefix, Value: string);
    { oscilador em lata metalica, 4 pinos nos cantos de um DIP-8 ou DIP-14 }
    procedure OscCan(const AName, ADesc: string; RowXMM: Double; const PinNames: array of string);
    { TO-92 e TO-220 com nomes de pinos (reguladores, MOSFETs, sensores) }
    procedure TO92Part(const AName, ACategory, ADesc, P1, P2, P3, Prefix, Value: string);
    procedure TO220Part(const AName, ACategory, ADesc, P1, P2, P3, Prefix, Value: string);
    { TO-220 de 5 pinos em linha, passo 1,7 mm (LM2596, TDA2030) }
    procedure TO220Five(const AName, ACategory, ADesc, Prefix, Value: string);
    { soquete DIP (torneado/estampado) ou ZIF para CI; RowMM = fileiras }
    procedure Socket(Pins: Integer; RowMM: Double; Zif: Boolean);
    { barra femea de 2,54 mm (soquete para modulos e placas) }
    procedure FemaleHeader(Cols, Rows: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    function Count: Integer;
    function Item(I: Integer): TMPFootprint;
    function Find(const AName: string): TMPFootprint;
    { para TMPDocument.LoadFromFile }
    function Resolve(const AName: string): TMPFootprint;
    property Categories: TStringList read FCategories;
    { footprints de uma categoria, na ordem da galeria }
    procedure ListCategory(const ACategory: string; Into: TList);
    { biblioteca do usuario ("Meus componentes") }
    procedure AddUser(FP: TMPFootprint);
    procedure RemoveUser(const AName: string);
    function UserCount: Integer;
    procedure LoadUserFile(const FileName: string);
    procedure SaveUserFile(const FileName: string);
    { MakePCB e LaserPCB abertos juntos usam o mesmo arquivo: SyncUserFile traz o
      que o outro gravou ou apagou; StoreUser e DeleteUser releem antes de gravar,
      para um nao apagar o componente criado no outro }
    procedure SyncUserFile(const FileName: string);
    procedure StoreUser(FP: TMPFootprint; const FileName: string);
    procedure DeleteUser(const AName, FileName: string);
    function UserFileChanged(const FileName: string): Boolean;
    { biblioteca completa num unico JSON, comum a todos os programas }
    procedure LoadSharedFile(const FileName: string);
    procedure SaveSharedFile(const FileName: string);
    { copia de Other o que falta aqui (menos os componentes do usuario) }
    procedure KeepExtras(Other: TMPLibrary);
    { erro ao ler o JSON comum (fica a lista interna); vazio = sem erro }
    property SharedError: string read FSharedError;
  end;

const
  MP_USER_CATEGORY = 'Meus componentes';
  MP_SHARED_FILE = 'componentes_pcb.json';
  MP_GROUP_ORDER: array[0..22] of string = ('Resistores', 'Capacitores', 'Protecao',
    'Diodos e LEDs', 'Transistores', 'Circuitos integrados', 'Microcontroladores',
    'Processadores e perifericos',
    'Memorias', 'Conversores AD/DA', 'Logica e flip-flops', 'Amplificadores e comparadores',
    'Reguladores e alimentacao', 'Drivers e potencia', 'Interface e comunicacao', 'Sensores',
    'Clock e temporizadores', 'Modulos', 'Conectores', 'Soquetes e barras femea', 'Diversos',
    'SMD', 'Pads e vias');
  MP_PAD = 1.8;
  MP_DRILL = 0.8;
  MP_PITCH = 2.54;

function MakePCBLibrary: TMPLibrary;
{ arquivo padrao da biblioteca do usuario }
function MPUserLibraryFile: string;
{ JSON comum: ao lado do executavel ou, nos fontes, em bin/. Vazio = nao achou }
function MPSharedLibraryFile: string;

implementation

uses fpjson, jsonparser;

function MPUserLibraryFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'makepcb_componentes.json';
end;

function MPSharedLibraryFile: string;
var
  Dir, Parent: string;
begin
  Dir := ExtractFileDir(ExpandFileName(ParamStr(0)));
  Result := IncludeTrailingPathDelimiter(Dir) + MP_SHARED_FILE;
  if FileExists(Result) then Exit;
  repeat
    Result := IncludeTrailingPathDelimiter(Dir) + 'bin' + PathDelim + MP_SHARED_FILE;
    if FileExists(Result) then Exit;
    Parent := ExtractFileDir(Dir);
    if Parent = Dir then Break;
    Dir := Parent;
  until Dir = '';
  Result := '';
end;

function FileStamp(const FileName: string): string;
var
  SR: TSearchRec;
begin
  Result := '';
  if FindFirst(FileName, faAnyFile, SR) = 0 then
  begin
    Result := IntToStr(SR.Time) + '/' + IntToStr(SR.Size);
    FindClose(SR);
  end;
end;

var
  GLibrary: TMPLibrary = nil;

function MakePCBLibrary: TMPLibrary;
begin
  if GLibrary = nil then
  begin
    GLibrary := TMPLibrary.Create;
    try
      GLibrary.LoadSharedFile(MPSharedLibraryFile);
    except
      on E: Exception do GLibrary.FSharedError := E.Message;
    end;
  end;
  Result := GLibrary;
end;

constructor TMPLibrary.Create;
begin
  inherited Create;
  FItems := TList.Create;
  FRemoved := TList.Create;
  FCategories := TStringList.Create;
  Build;
end;

destructor TMPLibrary.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do TObject(FItems[I]).Free;
  FItems.Free;
  for I := 0 to FRemoved.Count - 1 do TObject(FRemoved[I]).Free;
  FRemoved.Free;
  FCategories.Free;
  inherited Destroy;
end;

function TMPLibrary.Count: Integer;
begin
  Result := FItems.Count;
end;

function TMPLibrary.Item(I: Integer): TMPFootprint;
begin
  Result := TMPFootprint(FItems[I]);
end;

function TMPLibrary.Find(const AName: string): TMPFootprint;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if SameText(Item(I).Name, AName) then Exit(Item(I));
  Result := nil;
end;

function TMPLibrary.Resolve(const AName: string): TMPFootprint;
begin
  Result := Find(AName);
end;

procedure TMPLibrary.ListCategory(const ACategory: string; Into: TList);
var
  I: Integer;
begin
  Into.Clear;
  for I := 0 to Count - 1 do
    if SameText(Item(I).Category, ACategory) then Into.Add(Item(I));
end;

function TMPLibrary.Add(const AName, ACategory, ADesc, APrefix, AValue: string): TMPFootprint;
begin
  if Find(AName) <> nil then raise Exception.Create('Footprint repetido: ' + AName);
  Result := TMPFootprint.Create;
  Result.Name := AName;
  Result.Category := ACategory;
  Result.Description := ADesc;
  Result.RefPrefix := APrefix;
  Result.DefaultValue := AValue;
  FItems.Add(Result);
  if FCategories.IndexOf(ACategory) < 0 then FCategories.Add(ACategory);
end;

{ ---- construtores de familias ---- }

procedure TMPLibrary.Axial(const AName, ADesc: string; PitchIn: Double; Kind: TMPBodyKind;
  BodyL, BodyD: Double; Color: LongWord; const Prefix, Value, Category: string);
var
  F: TMPFootprint;
  H: Double;
begin
  F := Add(AName, Category, ADesc, Prefix, Value);
  H := PitchIn * MP_INCH / 2;
  if Kind in [bkDiode] then
    F.AddPad('1', -H, 0, psSquare, MP_PAD, MP_PAD, MP_DRILL)   { catodo quadrado }
  else
    F.AddPad('1', -H, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', H, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-BodyL / 2, -BodyD / 2, BodyL / 2, BodyD / 2);
  F.AddLine(-H + 1.2, 0, -BodyL / 2, 0);
  F.AddLine(BodyL / 2, 0, H - 1.2, 0);
  if Kind = bkDiode then F.AddLine(-BodyL / 2 + 0.8, -BodyD / 2, -BodyL / 2 + 0.8, BodyD / 2);
  F.SetBody(Kind, -BodyL / 2, -BodyD / 2, BodyL / 2, BodyD / 2, Color);
end;

procedure TMPLibrary.Radial(const AName, ADesc: string; Pitch, BodyD: Double; Kind: TMPBodyKind;
  Color: LongWord; const Prefix, Value, Category: string; Polarized: Boolean);
var
  F: TMPFootprint;
  Pad, Side: Double;
begin
  F := Add(AName, Category, ADesc, Prefix, Value);
  { passo curto: pad menor para manter 0,6 mm entre os pads (isolacao) }
  Pad := Max(1.3, Min(MP_PAD, Pitch - 0.6));
  if Polarized then
    F.AddPad('1', -Pitch / 2, 0, psSquare, Pad, Pad, MP_DRILL)
  else
    F.AddPad('1', -Pitch / 2, 0, psRound, Pad, Pad, MP_DRILL);
  F.AddPad('2', Pitch / 2, 0, psRound, Pad, Pad, MP_DRILL);
  F.AddCircle(0, 0, BodyD / 2);
  if Polarized then
  begin
    { sinal + ao lado do positivo: pad 1 no capacitor, pad 2 (anodo) no LED }
    Side := -1;
    if Kind = bkLED then Side := 1;
    F.AddLine(Side * (BodyD / 2 + 1.6), 1.2, Side * (BodyD / 2 + 0.4), 1.2);
    F.AddLine(Side * (BodyD / 2 + 1.0), 0.6, Side * (BodyD / 2 + 1.0), 1.8);
  end;
  F.SetBody(Kind, -BodyD / 2, -BodyD / 2, BodyD / 2, BodyD / 2, Color);
end;

procedure TMPLibrary.DIL(Pins: Integer; RowIn: Double);
begin
  DILPart('DIL-' + IntToStr(Pins) + ' 0.' + IntToStr(Round(RowIn * 10)), 'Circuitos integrados',
    Format('%d pinos, fileiras a %.1f pol', [Pins, RowIn]), Pins, RowIn * MP_INCH, 'IC', '');
end;

procedure TMPLibrary.DILPart(const AName, ACategory, ADesc: string; Pins: Integer; RowMM: Double;
  const Prefix, Value: string);
var
  F: TMPFootprint;
  N, I: Integer;
  Row, X0, X, L: Double;
  Shape: TMPPadShape;
begin
  N := Pins div 2;
  Row := RowMM;
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  X0 := -(N - 1) * MP_PITCH / 2;
  { pinos 1..N embaixo (esq->dir), N+1..2N em cima (dir->esq) }
  for I := 0 to N - 1 do
  begin
    X := X0 + I * MP_PITCH;
    if I = 0 then Shape := psSquare else Shape := psOblong;
    F.AddPad(IntToStr(I + 1), X, -Row / 2, Shape, 1.5, 2.2, MP_DRILL);
  end;
  for I := 0 to N - 1 do
  begin
    X := X0 + (N - 1 - I) * MP_PITCH;
    F.AddPad(IntToStr(N + I + 1), X, Row / 2, psOblong, 1.5, 2.2, MP_DRILL);
  end;
  L := N * MP_PITCH;
  F.AddRect(-L / 2, -Row / 2 + 1.6, L / 2, Row / 2 - 1.6);
  F.AddCircle(-L / 2, 0, 0.9);   { chanfro do pino 1 }
  F.SetBody(bkIC, -L / 2, -Row / 2 + 1.6, L / 2, Row / 2 - 1.6, $2D2D2D);
end;

procedure TMPLibrary.Header(Cols, Rows: Integer);
var
  F: TMPFootprint;
  C, R, K: Integer;
  X0, Y0: Double;
  Shape: TMPPadShape;
begin
  if Rows = 1 then
    F := Add(Format('Barra 1x%d', [Cols]), 'Conectores', Format('%d pinos, passo 0,1 pol', [Cols]), 'J', '')
  else
    F := Add(Format('Barra %dx%d', [Rows, Cols]), 'Conectores', Format('%d pinos (IDC), passo 0,1 pol', [Cols * Rows]), 'J', '');
  X0 := -(Cols - 1) * MP_PITCH / 2;
  Y0 := -(Rows - 1) * MP_PITCH / 2;
  K := 0;
  for C := 0 to Cols - 1 do
    for R := 0 to Rows - 1 do
    begin
      Inc(K);
      if K = 1 then Shape := psSquare else Shape := psRound;
      F.AddPad(IntToStr(K), X0 + C * MP_PITCH, Y0 + R * MP_PITCH, Shape, 1.7, 1.7, 1.0);
    end;
  F.AddRect(X0 - 1.27, Y0 - 1.27, -X0 + 1.27, -Y0 + 1.27);
  F.SetBody(bkHeader, X0 - 1.27, Y0 - 1.27, -X0 + 1.27, -Y0 + 1.27, $1E1E1E);
end;

procedure TMPLibrary.Terminal(Ways: Integer);
var
  F: TMPFootprint;
  I: Integer;
  X0, P: Double;
  Shape: TMPPadShape;
begin
  P := 5.08;
  F := Add(Format('Borne %d vias', [Ways]), 'Conectores', 'Borne de parafuso, passo 5,08 mm', 'TB', '');
  X0 := -(Ways - 1) * P / 2;
  for I := 0 to Ways - 1 do
  begin
    if I = 0 then Shape := psSquare else Shape := psRound;
    F.AddPad(IntToStr(I + 1), X0 + I * P, 0, Shape, 2.6, 2.6, 1.3);
  end;
  F.AddRect(X0 - 2.54, -3.8, -X0 + 2.54, 3.8);
  F.SetBody(bkTerminal, X0 - 2.54, -3.8, -X0 + 2.54, 3.8, $2E6FD0);
end;

procedure TMPLibrary.SILPack(Pins: Integer);
var
  F: TMPFootprint;
  I: Integer;
  X0: Double;
  Shape: TMPPadShape;
begin
  F := Add(Format('Rede SIL-%d', [Pins]), 'Resistores',
    Format('Rede de resistores, %d pinos em linha', [Pins]), 'RN', '10K');
  X0 := -(Pins - 1) * MP_PITCH / 2;
  for I := 0 to Pins - 1 do
  begin
    if I = 0 then Shape := psSquare else Shape := psRound;
    F.AddPad(IntToStr(I + 1), X0 + I * MP_PITCH, 0, Shape, MP_PAD, MP_PAD, MP_DRILL);
  end;
  F.AddRect(X0 - 1.27, -1.3, -X0 + 1.27, 1.3);
  F.SetBody(bkIC, X0 - 1.27, -1.3, -X0 + 1.27, 1.3, $243B7A);
end;

procedure TMPLibrary.Chip(const AName, ADesc: string; PadW, PadH, Span: Double; Kind: TMPBodyKind;
  BodyL, BodyW: Double; Color: LongWord; const Prefix, Value: string);
var
  F: TMPFootprint;
begin
  { 2 pads SMD; Span = distancia entre centros }
  F := Add(AName, 'SMD', ADesc, Prefix, Value);
  F.AddPad('1', -Span / 2, 0, psSquare, PadW, PadH, 0);
  F.AddPad('2', Span / 2, 0, psSquare, PadW, PadH, 0);
  F.AddRect(-Span / 2 - PadW / 2 - 0.3, -PadH / 2 - 0.3, Span / 2 + PadW / 2 + 0.3, PadH / 2 + 0.3);
  if Kind in [bkDiode, bkLED] then
    F.AddLine(-Span / 2 - PadW / 2 - 0.6, -PadH / 2, -Span / 2 - PadW / 2 - 0.6, PadH / 2);
  F.SetBody(Kind, -BodyL / 2, -BodyW / 2, BodyL / 2, BodyW / 2, Color);
end;

procedure TMPLibrary.SOIC(Pins: Integer);
begin
  SOICPart('SOIC-' + IntToStr(Pins), 'SMD', Format('CI SMD %d pinos, passo 1,27 mm', [Pins]),
    Pins, 5.4, 3.9, 'IC', '');
end;

procedure TMPLibrary.SOICPart(const AName, ACategory, ADesc: string; Pins: Integer; Row, BodyW: Double;
  const Prefix, Value: string);
var
  F: TMPFootprint;
  N, I: Integer;
  X0, X, L: Double;
const
  PITCH = 1.27;
begin
  N := Pins div 2;
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  X0 := -(N - 1) * PITCH / 2;
  for I := 0 to N - 1 do
  begin
    X := X0 + I * PITCH;
    F.AddPad(IntToStr(I + 1), X, -Row / 2, psSquare, 0.65, 1.8, 0);
  end;
  for I := 0 to N - 1 do
  begin
    X := X0 + (N - 1 - I) * PITCH;
    F.AddPad(IntToStr(N + I + 1), X, Row / 2, psSquare, 0.65, 1.8, 0);
  end;
  L := N * PITCH + 0.2;
  F.AddRect(-L / 2, -BodyW / 2, L / 2, BodyW / 2);
  F.AddCircle(-L / 2 + 0.7, -BodyW / 2 + 0.75, 0.3);
  F.SetBody(bkIC, -L / 2, -BodyW / 2, L / 2, BodyW / 2, $2D2D2D);
end;

procedure TMPLibrary.QFP(const AName, ACategory, ADesc: string; PerSide: Integer; Pitch, Span, BodyW: Double;
  const Prefix, Value: string);
var
  F: TMPFootprint;
  I, K: Integer;
  P0, PadL, PadW: Double;
begin
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  P0 := (PerSide - 1) * Pitch / 2;
  PadL := 1.5;
  { folga minima de 0,5 mm entre pads para isolar a laser }
  PadW := Pitch - 0.5;
  K := 0;
  { anti-horario a partir do canto superior esquerdo: esquerda (desce),
    baixo (vai a direita), direita (sobe), cima (vai a esquerda) }
  for I := 0 to PerSide - 1 do begin Inc(K); F.AddPad(IntToStr(K), -Span / 2, P0 - I * Pitch, psSquare, PadL, PadW, 0); end;
  for I := 0 to PerSide - 1 do begin Inc(K); F.AddPad(IntToStr(K), -P0 + I * Pitch, -Span / 2, psSquare, PadW, PadL, 0); end;
  for I := 0 to PerSide - 1 do begin Inc(K); F.AddPad(IntToStr(K), Span / 2, -P0 + I * Pitch, psSquare, PadL, PadW, 0); end;
  for I := 0 to PerSide - 1 do begin Inc(K); F.AddPad(IntToStr(K), P0 - I * Pitch, Span / 2, psSquare, PadW, PadL, 0); end;
  F.AddRect(-BodyW / 2, -BodyW / 2, BodyW / 2, BodyW / 2);
  F.AddCircle(-BodyW / 2 + 1.0, BodyW / 2 - 1.0, 0.4);
  F.SetBody(bkIC, -BodyW / 2, -BodyW / 2, BodyW / 2, BodyW / 2, $2D2D2D);
end;

procedure TMPLibrary.Module(const AName, ADesc: string; PerSide: Integer; RowMM, BodyL, BodyW: Double;
  Color: LongWord; const Prefix, Value: string);
var
  F: TMPFootprint;
  I: Integer;
  X0: Double;
  Shape: TMPPadShape;
begin
  F := Add(AName, 'Modulos', ADesc, Prefix, Value);
  X0 := -(PerSide - 1) * MP_PITCH / 2;
  { mesma numeracao de um DIP: 1..N embaixo, N+1..2N em cima voltando }
  for I := 0 to PerSide - 1 do
  begin
    if I = 0 then Shape := psSquare else Shape := psRound;
    F.AddPad(IntToStr(I + 1), X0 + I * MP_PITCH, -RowMM / 2, Shape, 1.7, 1.7, 1.0);
  end;
  for I := 0 to PerSide - 1 do
    F.AddPad(IntToStr(PerSide + I + 1), X0 + (PerSide - 1 - I) * MP_PITCH, RowMM / 2, psRound, 1.7, 1.7, 1.0);
  F.AddRect(-BodyL / 2, -BodyW / 2, BodyL / 2, BodyW / 2);
  F.SetBody(bkTerminal, -BodyL / 2, -BodyW / 2, BodyL / 2, BodyW / 2, Color);
end;

procedure TMPLibrary.SILModule(const AName, ACategory, ADesc: string; Pins: Integer; Pitch, BodyL, BodyW,
  BodyDY: Double; Color: LongWord; const Prefix, Value: string);
var
  F: TMPFootprint;
  I: Integer;
  X0: Double;
  Shape: TMPPadShape;
begin
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  X0 := -(Pins - 1) * Pitch / 2;
  for I := 0 to Pins - 1 do
  begin
    if I = 0 then Shape := psSquare else Shape := psRound;
    F.AddPad(IntToStr(I + 1), X0 + I * Pitch, 0, Shape, Min(1.7, Pitch - 0.6), Min(1.7, Pitch - 0.6), 1.0);
  end;
  F.AddRect(-BodyL / 2, BodyDY - BodyW / 2, BodyL / 2, BodyDY + BodyW / 2);
  F.SetBody(bkTerminal, -BodyL / 2, BodyDY - BodyW / 2, BodyL / 2, BodyDY + BodyW / 2, Color);
end;

procedure TMPLibrary.OscCan(const AName, ADesc: string; RowXMM: Double; const PinNames: array of string);
var
  F: TMPFootprint;
  BL: Double;
begin
  { PinNames: pino 1 (canto inferior esquerdo), depois anti-horario }
  F := Add(AName, 'Clock e temporizadores', ADesc, 'X', '16MHz');
  F.AddPad(PinNames[0], -RowXMM / 2, -3.81, psSquare, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad(PinNames[1], RowXMM / 2, -3.81, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad(PinNames[2], RowXMM / 2, 3.81, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad(PinNames[3], -RowXMM / 2, 3.81, psRound, MP_PAD, MP_PAD, MP_DRILL);
  BL := RowXMM / 2 + 2.6;
  F.AddRect(-BL, -6.4, BL, 6.4);
  F.SetBody(bkCrystal, -BL, -6.4, BL, 6.4, $B0BEC5);
end;

procedure TMPLibrary.TO92Part(const AName, ACategory, ADesc, P1, P2, P3, Prefix, Value: string);
var
  F: TMPFootprint;
begin
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  F.AddPad(P1, -2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad(P2, 0, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad(P3, 2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddLine(-2.4, -1.6, 2.4, -1.6);
  F.AddCircle(0, 0.6, 2.5);
  F.SetBody(bkTransistor, -2.5, -1.6, 2.5, 3.1, $222222);
end;

procedure TMPLibrary.TO220Part(const AName, ACategory, ADesc, P1, P2, P3, Prefix, Value: string);
var
  F: TMPFootprint;
begin
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  F.AddPad(P1, -2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad(P2, 0, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad(P3, 2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddRect(-5.2, -1.6, 5.2, 3.0);
  F.AddLine(-5.2, 1.9, 5.2, 1.9);
  F.SetBody(bkPower, -5.2, -1.6, 5.2, 3.0, $2A2A2A);
end;

procedure TMPLibrary.TO220Five(const AName, ACategory, ADesc, Prefix, Value: string);
var
  F: TMPFootprint;
  I: Integer;
  Shape: TMPPadShape;
begin
  F := Add(AName, ACategory, ADesc, Prefix, Value);
  for I := 0 to 4 do
  begin
    if I = 0 then Shape := psSquare else Shape := psOblong;
    F.AddPad(IntToStr(I + 1), (I - 2) * 1.7, 0, Shape, 1.2, 2.2, 0.8);
  end;
  F.AddRect(-5.2, -1.6, 5.2, 3.0);
  F.AddLine(-5.2, 1.9, 5.2, 1.9);
  F.SetBody(bkPower, -5.2, -1.6, 5.2, 3.0, $2A2A2A);
end;

procedure TMPLibrary.Socket(Pins: Integer; RowMM: Double; Zif: Boolean);
var
  F: TMPFootprint;
  N, I: Integer;
  X0, L, W, Ext: Double;
  Shape: TMPPadShape;
  Nm, Ds: string;
begin
  N := Pins div 2;
  if Zif then
  begin
    Nm := Format('Soquete ZIF %d pinos', [Pins]);
    Ds := Format('Soquete ZIF (forca zero, alavanca) para DIP-%d, fileiras a %.2f mm', [Pins, RowMM]);
  end
  else
  begin
    Nm := Format('Soquete DIP-%d %s', [Pins, StringReplace(FormatFloat('0.0', RowMM / MP_INCH), ',', '.', [])]);
    Ds := Format('Soquete para CI DIP-%d, fileiras a %.2f mm', [Pins, RowMM]);
  end;
  F := Add(Nm, 'Soquetes e barras femea', Ds, 'J', '');
  X0 := -(N - 1) * MP_PITCH / 2;
  for I := 0 to N - 1 do
  begin
    if I = 0 then Shape := psSquare else Shape := psOblong;
    F.AddPad(IntToStr(I + 1), X0 + I * MP_PITCH, -RowMM / 2, Shape, 1.5, 2.2, 1.0);
  end;
  for I := 0 to N - 1 do
    F.AddPad(IntToStr(N + I + 1), X0 + (N - 1 - I) * MP_PITCH, RowMM / 2, psOblong, 1.5, 2.2, 1.0);
  L := N * MP_PITCH + 0.6;
  W := RowMM + 2.6;
  if Zif then
  begin
    { corpo largo; a alavanca fica do lado do pino 1 }
    Ext := 8.0;
    W := RowMM + 7.6;
    F.AddRect(-L / 2 - Ext, -W / 2, L / 2, W / 2);
    F.AddLine(-L / 2 - Ext + 1.5, -W / 2 + 1.5, -L / 2 - Ext + 1.5, W / 2 - 1.5);
    F.SetBody(bkHeader, -L / 2 - Ext, -W / 2, L / 2, W / 2, $1E8C3C);
  end
  else
  begin
    F.AddRect(-L / 2, -W / 2, L / 2, W / 2);
    F.AddRect(-L / 2 + 1.0, -RowMM / 2 + 1.4, L / 2 - 1.0, RowMM / 2 - 1.4);
    F.AddCircle(-L / 2, 0, 0.9);
    F.SetBody(bkHeader, -L / 2, -W / 2, L / 2, W / 2, $1E1E1E);
  end;
end;

procedure TMPLibrary.FemaleHeader(Cols, Rows: Integer);
var
  F: TMPFootprint;
  C, R, K: Integer;
  X0, Y0: Double;
  Shape: TMPPadShape;
begin
  if Rows = 1 then
    F := Add(Format('Barra femea 1x%d', [Cols]), 'Soquetes e barras femea',
      Format('Barra femea de %d pinos, passo 0,1 pol (soquete de modulo)', [Cols]), 'J', '')
  else
    F := Add(Format('Barra femea %dx%d', [Rows, Cols]), 'Soquetes e barras femea',
      Format('Barra femea de %d pinos (%d x %d), passo 0,1 pol', [Cols * Rows, Rows, Cols]), 'J', '');
  X0 := -(Cols - 1) * MP_PITCH / 2;
  Y0 := -(Rows - 1) * MP_PITCH / 2;
  K := 0;
  for C := 0 to Cols - 1 do
    for R := 0 to Rows - 1 do
    begin
      Inc(K);
      if K = 1 then Shape := psSquare else Shape := psRound;
      F.AddPad(IntToStr(K), X0 + C * MP_PITCH, Y0 + R * MP_PITCH, Shape, 1.7, 1.7, 1.0);
    end;
  F.AddRect(X0 - 1.27, Y0 - 1.27, -X0 + 1.27, -Y0 + 1.27);
  F.SetBody(bkHeader, X0 - 1.27, Y0 - 1.27, -X0 + 1.27, -Y0 + 1.27, $1E1E1E);
end;

procedure TMPLibrary.AddUser(FP: TMPFootprint);
var
  Old: TMPFootprint;
begin
  FP.UserDefined := True;
  if FP.Category = '' then FP.Category := MP_USER_CATEGORY;
  Old := Find(FP.Name);
  if (Old <> nil) and not Old.UserDefined then
    raise Exception.Create('Ja existe um componente da biblioteca com o nome ' + FP.Name);
  if Old <> nil then
  begin
    { atualiza no lugar: componentes ja colocados continuam apontando para ele }
    Old.Assign(FP);
    FP.Free;
    Exit;
  end;
  FItems.Add(FP);
  if FCategories.IndexOf(FP.Category) < 0 then FCategories.Add(FP.Category);
end;

procedure TMPLibrary.RemoveUser(const AName: string);
var
  I: Integer;
begin
  for I := FItems.Count - 1 downto 0 do
    if Item(I).UserDefined and SameText(Item(I).Name, AName) then
    begin
      { mantido em memoria: pode estar em uso na placa aberta }
      FRemoved.Add(Item(I));
      FItems.Delete(I);
    end;
end;

function TMPLibrary.UserCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Item(I).UserDefined then Inc(Result);
end;

procedure TMPLibrary.LoadUserFile(const FileName: string);
var
  D: TJSONData;
  A: TJSONArray;
  I: Integer;
  FP: TMPFootprint;
  S: TStringList;
begin
  if not FileExists(FileName) then Exit;
  S := TStringList.Create;
  try
    S.LoadFromFile(FileName);
    D := GetJSON(S.Text);
  finally
    S.Free;
  end;
  try
    if not (D is TJSONObject) then Exit;
    A := TJSONObject(D).Get('footprints', TJSONArray(nil));
    if A = nil then Exit;
    for I := 0 to A.Count - 1 do
      if A.Items[I] is TJSONObject then
      begin
        FP := TMPFootprint.Create;
        FP.LoadFromJSON(A.Objects[I]);
        if (FP.Name = '') or ((Find(FP.Name) <> nil) and not Find(FP.Name).UserDefined) then
          FP.Free
        else
          AddUser(FP);
      end;
  finally
    D.Free;
  end;
end;

procedure TMPLibrary.SyncUserFile(const FileName: string);
var
  Disk: TMPLibrary;
  I: Integer;
begin
  { sem arquivo (ainda nao criado ou pasta fora do ar) nada e descartado }
  if not FileExists(FileName) then Exit;
  Disk := TMPLibrary.Create;
  try
    Disk.LoadUserFile(FileName);   { arquivo invalido: excecao, e nada muda aqui }
    for I := Count - 1 downto 0 do
      if Item(I).UserDefined and (Disk.Find(Item(I).Name) = nil) then RemoveUser(Item(I).Name);
  finally
    Disk.Free;
  end;
  LoadUserFile(FileName);
  FUserStamp := FileStamp(FileName);
end;

procedure TMPLibrary.StoreUser(FP: TMPFootprint; const FileName: string);
begin
  SyncUserFile(FileName);
  AddUser(FP);
  SaveUserFile(FileName);
end;

procedure TMPLibrary.DeleteUser(const AName, FileName: string);
begin
  SyncUserFile(FileName);
  RemoveUser(AName);
  SaveUserFile(FileName);
end;

function TMPLibrary.UserFileChanged(const FileName: string): Boolean;
begin
  Result := FileExists(FileName) and (FileStamp(FileName) <> FUserStamp);
end;

procedure TMPLibrary.LoadSharedFile(const FileName: string);
var
  D: TJSONData;
  A: TJSONArray;
  I, K: Integer;
  FP, Old: TMPFootprint;
  S: TStringList;
  New: TList;
begin
  if (FileName = '') or not FileExists(FileName) then Exit;
  S := TStringList.Create;
  New := TList.Create;
  D := nil;
  try
    S.LoadFromFile(FileName);
    D := GetJSON(S.Text);
    if not (D is TJSONObject) or (TJSONObject(D).Get('format', '') <> 'makepcb-library') then
      raise Exception.Create('Biblioteca de componentes invalida: ' + FileName);
    A := TJSONObject(D).Get('footprints', TJSONArray(nil));
    if (A = nil) or (A.Count = 0) then raise Exception.Create('Biblioteca de componentes vazia: ' + FileName);
    { le tudo antes de mudar a lista: um erro no meio nao deixa metade }
    for I := 0 to A.Count - 1 do
    begin
      FP := TMPFootprint.Create;
      New.Add(FP);
      FP.LoadFromJSON(A.Objects[I]);
      if (Trim(FP.Name) = '') or (Length(FP.Pads) = 0) then
        raise Exception.Create('Componente sem nome ou sem pads na biblioteca, posicao ' + IntToStr(I + 1));
      for K := 0 to High(FP.Pads) do
        if (FP.Pads[K].W <= 0) or (FP.Pads[K].H <= 0) or (FP.Pads[K].Drill < 0) then
          raise Exception.Create('Pad invalido na biblioteca: ' + FP.Name);
    end;
    for I := 0 to New.Count - 1 do
    begin
      FP := TMPFootprint(New[I]);
      Old := Find(FP.Name);
      if Old <> nil then Old.Assign(FP)
      else
      begin
        New[I] := nil;
        FItems.Add(FP);
      end;
      if FCategories.IndexOf(FP.Category) < 0 then FCategories.Add(FP.Category);
    end;
  finally
    for I := 0 to New.Count - 1 do TObject(New[I]).Free;
    New.Free;
    D.Free;
    S.Free;
  end;
end;

procedure TMPLibrary.KeepExtras(Other: TMPLibrary);
var
  I: Integer;
  F: TMPFootprint;
begin
  for I := 0 to Other.Count - 1 do
    if not Other.Item(I).UserDefined and (Find(Other.Item(I).Name) = nil) then
    begin
      F := TMPFootprint.Create;
      F.Assign(Other.Item(I));
      FItems.Add(F);
      if FCategories.IndexOf(F.Category) < 0 then FCategories.Add(F.Category);
    end;
end;

{ numeros curtos (ate 6 casas), para o arquivo poder ser lido e editado }
function CompactJSON(D: TJSONData): string;
var
  I: Integer;
  FS: TFormatSettings;
begin
  Result := '';
  if D is TJSONObject then
  begin
    for I := 0 to D.Count - 1 do
    begin
      if I > 0 then Result := Result + ',';
      Result := Result + '"' + StringToJSONString(TJSONObject(D).Names[I]) + '":' + CompactJSON(D.Items[I]);
    end;
    Result := '{' + Result + '}';
  end
  else if D is TJSONArray then
  begin
    for I := 0 to D.Count - 1 do
    begin
      if I > 0 then Result := Result + ',';
      Result := Result + CompactJSON(D.Items[I]);
    end;
    Result := '[' + Result + ']';
  end
  else if D is TJSONFloatNumber then
  begin
    FS := DefaultFormatSettings;
    FS.DecimalSeparator := '.';
    Result := FormatFloat('0.0#####', D.AsFloat, FS);
    if Result = '-0.0' then Result := '0.0';
  end
  else Result := D.AsJSON;
end;

procedure TMPLibrary.SaveSharedFile(const FileName: string);
var
  O: TJSONObject;
  S: TStringList;
  I: Integer;
  Line: string;
begin
  S := TStringList.Create;
  try
    S.LineBreak := #10;
    S.Add('{"format":"makepcb-library","version":1,"footprints":[');
    for I := 0 to Count - 1 do
      if not Item(I).UserDefined then
      begin
        O := TJSONObject.Create;
        try
          Item(I).SaveToJSON(O);
          Line := CompactJSON(O);
        finally
          O.Free;
        end;
        if S.Count > 1 then S[S.Count - 1] := S[S.Count - 1] + ',';
        S.Add(Line);
      end;
    S.Add(']}');
    S.SaveToFile(FileName);
  finally
    S.Free;
  end;
end;

procedure TMPLibrary.SaveUserFile(const FileName: string);
var
  Root, O: TJSONObject;
  A: TJSONArray;
  I: Integer;
  S: TStringList;
begin
  Root := TJSONObject.Create;
  S := TStringList.Create;
  try
    Root.Add('format', 'makepcb-library');
    Root.Add('version', 1);
    A := TJSONArray.Create;
    for I := 0 to Count - 1 do
      if Item(I).UserDefined then
      begin
        O := TJSONObject.Create;
        Item(I).SaveToJSON(O);
        A.Add(O);
      end;
    Root.Add('footprints', A);
    S.Text := Root.FormatJSON;
    ForceDirectories(ExtractFileDir(FileName));
    S.SaveToFile(FileName);
    FUserStamp := FileStamp(FileName);
  finally
    S.Free;
    Root.Free;
  end;
end;

procedure TMPLibrary.Build;
var
  F: TMPFootprint;
  I, K: Integer;
begin
  { ---------- Resistores ---------- }
  Axial('Resistor 0.3 pol', 'Resistor 1/8 W, 7,6 mm', 0.3, bkResistor, 3.6, 1.8, $D9C28F, 'R', '1K', 'Resistores');
  Axial('Resistor 0.4 pol', 'Resistor 1/4 W, 10,2 mm', 0.4, bkResistor, 6.3, 2.4, $D9C28F, 'R', '1K', 'Resistores');
  Axial('Resistor 0.5 pol', 'Resistor 1/2 W, 12,7 mm', 0.5, bkResistor, 9.0, 3.2, $D9C28F, 'R', '1K', 'Resistores');
  F := Add('Resistor vertical', 'Resistores', 'Resistor em pe, 2,54 mm', 'R', '1K');
  F.AddPad('1', -1.27, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 1.27, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(-1.27, 0, 1.6);
  F.SetBody(bkResistor, -2.9, -1.4, 0.4, 1.4, $D9C28F);
  F := Add('Potenciometro', 'Resistores', 'Potenciometro, 3 pinos a 5,08 mm', 'VR', '10K');
  F.AddPad('1', -5.08, 0, psRound, 2.0, 2.0, 1.0);
  F.AddPad('2', 0, 0, psRound, 2.0, 2.0, 1.0);
  F.AddPad('3', 5.08, 0, psRound, 2.0, 2.0, 1.0);
  F.AddRect(-7.5, -2.5, 7.5, 7.5);
  F.AddCircle(0, 3.5, 3.0);
  F.SetBody(bkPot, -7.5, -2.5, 7.5, 7.5, $1E5AA8);
  F := Add('Trimpot', 'Resistores', 'Trimpot horizontal, 3 pinos', 'VR', '10K');
  F.AddPad('1', -2.54, -2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 0, 2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('3', 2.54, -2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(0, 0, 4.6);
  F.SetBody(bkPot, -4.6, -4.6, 4.6, 4.6, $F2F2F2);
  F := Add('LDR', 'Resistores', 'Fotoresistor (ORP12), 5,08 mm', 'LDR', '');
  F.AddPad('1', -2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(0, 0, 4.4);
  F.SetBody(bkLDR, -4.4, -4.4, 4.4, 4.4, $C8A15A);
  SILPack(8);
  SILPack(9);

  { ---------- Capacitores ---------- }
  Radial('Ceramico 0.1 pol', 'Capacitor ceramico, 2,54 mm', 2.54, 4.0, bkCapCeramic, $E0892C, 'C', '100nF', 'Capacitores', False);
  Radial('Ceramico 0.2 pol', 'Capacitor ceramico, 5,08 mm', 5.08, 5.5, bkCapCeramic, $E0892C, 'C', '100nF', 'Capacitores', False);
  F := Add('Poliester 0.2 pol', 'Capacitores', 'Capacitor de poliester, 5,08 mm', 'C', '100nF');
  F.AddPad('1', -2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-3.6, -1.8, 3.6, 1.8);
  F.SetBody(bkCapFilm, -3.6, -1.8, 3.6, 1.8, $B71C1C);
  F := Add('Poliester 0.4 pol', 'Capacitores', 'Capacitor de poliester, 10,16 mm', 'C', '1uF');
  F.AddPad('1', -5.08, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 5.08, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-6.5, -2.5, 6.5, 2.5);
  F.SetBody(bkCapFilm, -6.5, -2.5, 6.5, 2.5, $B71C1C);
  Radial('Eletrolitico 5 mm', 'Eletrolitico radial, D5 mm, passo 2,0 mm', 2.0, 5.0, bkCapElectrolytic, $1F4E9A, 'C', '10uF', 'Capacitores', True);
  Radial('Eletrolitico 6.3 mm', 'Eletrolitico radial, D6,3 mm, passo 2,5 mm', 2.5, 6.3, bkCapElectrolytic, $1F4E9A, 'C', '47uF', 'Capacitores', True);
  Radial('Eletrolitico 8 mm', 'Eletrolitico radial, D8 mm, passo 3,5 mm', 3.5, 8.0, bkCapElectrolytic, $1F4E9A, 'C', '100uF', 'Capacitores', True);
  Radial('Eletrolitico 10 mm', 'Eletrolitico radial, D10 mm, passo 5,0 mm', 5.0, 10.0, bkCapElectrolytic, $1F4E9A, 'C', '470uF', 'Capacitores', True);
  Axial('Eletrolitico axial', 'Eletrolitico axial, 15,2 mm', 0.6, bkCapElectrolytic, 10.0, 5.0, $1F4E9A, 'C', '100uF', 'Capacitores');

  { ---------- Diodos e LEDs ---------- }
  Axial('Diodo 0.3 pol', 'Diodo de sinal (1N4148), 7,6 mm', 0.3, bkDiode, 3.6, 1.8, $C9341F, 'D', '1N4148', 'Diodos e LEDs');
  Axial('Diodo 0.4 pol', 'Diodo retificador (1N4007), 10,2 mm', 0.4, bkDiode, 5.0, 2.7, $222222, 'D', '1N4007', 'Diodos e LEDs');
  Axial('Diodo 0.5 pol', 'Diodo de potencia (1N5408), 12,7 mm', 0.5, bkDiode, 7.5, 5.0, $222222, 'D', '1N5408', 'Diodos e LEDs');
  Radial('LED 3 mm', 'LED 3 mm, passo 2,54 mm (catodo quadrado)', 2.54, 3.0, bkLED, $E53935, 'D', 'Vermelho', 'Diodos e LEDs', True);
  Radial('LED 5 mm', 'LED 5 mm, passo 2,54 mm (catodo quadrado)', 2.54, 5.0, bkLED, $43A047, 'D', 'Verde', 'Diodos e LEDs', True);
  F := Add('Ponte retificadora', 'Diodos e LEDs', 'Ponte DIL 4 pinos (W04)', 'BR', 'W04');
  F.AddPad('+', -2.54, -2.54, psSquare, MP_PAD, MP_PAD, 1.0);
  F.AddPad('~', 2.54, -2.54, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('-', 2.54, 2.54, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('~', -2.54, 2.54, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddCircle(0, 0, 4.6);
  F.SetBody(bkPower, -4.6, -4.6, 4.6, 4.6, $2B2B2B);

  { ---------- Transistores ---------- }
  F := Add('TO-92', 'Transistores', 'Transistor TO-92 (E B C), passo 2,54 mm', 'Q', 'BC548');
  F.AddPad('E', -2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad('B', 0, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad('C', 2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddLine(-2.4, -1.6, 2.4, -1.6);
  F.AddCircle(0, 0.6, 2.5);
  F.SetBody(bkTransistor, -2.5, -1.6, 2.5, 3.1, $222222);
  F := Add('TO-126', 'Transistores', 'Transistor TO-126 (E C B), passo 2,29 mm', 'Q', 'BD139');
  F.AddPad('E', -2.29, 0, psOblong, 1.5, 2.2, 1.0);
  F.AddPad('C', 0, 0, psOblong, 1.5, 2.2, 1.0);
  F.AddPad('B', 2.29, 0, psOblong, 1.5, 2.2, 1.0);
  F.AddRect(-4.0, -1.3, 4.0, 1.5);
  F.SetBody(bkTransistor, -4.0, -1.3, 4.0, 1.5, $2A2A2A);
  F := Add('TO-220', 'Transistores', 'TO-220 deitado/em pe, passo 2,54 mm (7805, TIP120)', 'Q', '7805');
  F.AddPad('1', -2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad('2', 0, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad('3', 2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddRect(-5.2, -1.6, 5.2, 3.0);
  F.AddLine(-5.2, 1.9, 5.2, 1.9);
  F.SetBody(bkPower, -5.2, -1.6, 5.2, 3.0, $2A2A2A);

  { ---------- Circuitos integrados ---------- }
  DIL(8, 0.3);
  DIL(14, 0.3);
  DIL(16, 0.3);
  DIL(18, 0.3);
  DIL(20, 0.3);
  DIL(24, 0.6);
  DIL(28, 0.3);
  DIL(28, 0.6);
  DIL(40, 0.6);

  { ---------- Conectores ---------- }
  for I := 2 to 10 do Header(I, 1);
  Header(5, 2);
  Terminal(2);
  Terminal(3);
  F := Add('Bateria 9 V', 'Conectores', 'Clip de bateria (fios), 2 pads', 'B', '9V');
  F.AddPad('+', -2.54, 0, psSquare, 2.2, 2.2, 1.0);
  F.AddPad('-', 2.54, 0, psRound, 2.2, 2.2, 1.0);
  F.AddLine(-4.4, 2.0, -3.4, 2.0);
  F.AddLine(-3.9, 1.5, -3.9, 2.5);
  F.SetBody(bkTerminal, -4.0, -1.6, 4.0, 1.6, $B71C1C);

  { ---------- Diversos ---------- }
  F := Add('Cristal HC-49', 'Diversos', 'Cristal HC-49/US, passo 4,88 mm', 'X', '16MHz');
  F.AddPad('1', -2.44, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 2.44, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-5.6, -2.3, 5.6, 2.3);
  F.SetBody(bkCrystal, -5.6, -2.3, 5.6, 2.3, $B0BEC5);
  F := Add('Botao 6x6', 'Diversos', 'Chave tactil 6 x 6 mm, 4 pinos', 'SW', '');
  F.AddPad('1', -3.25, -2.25, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('2', 3.25, -2.25, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('3', -3.25, 2.25, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('4', 3.25, 2.25, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddRect(-3.0, -3.0, 3.0, 3.0);
  F.AddCircle(0, 0, 1.75);
  F.SetBody(bkSwitch, -3.0, -3.0, 3.0, 3.0, $3A3A3A);
  F := Add('Buzzer 12 mm', 'Diversos', 'Buzzer/LS, D12 mm, passo 7,6 mm', 'LS', '');
  F.AddPad('+', -3.8, 0, psSquare, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('-', 3.8, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(0, 0, 6.0);
  F.SetBody(bkBuzzer, -6.0, -6.0, 6.0, 6.0, $1A1A1A);
  F := Add('Furo de fixacao M3', 'Diversos', 'Furo nao metalizado 3,2 mm', 'H', '');
  F.AddPad('1', 0, 0, psRound, 3.2, 3.2, 3.2, False);
  F.AddCircle(0, 0, 3.0);
  F.SetBody(bkPad, -1.6, -1.6, 1.6, 1.6, $9E9E9E);

  { ---------- SMD (pads maiores que o IPC, para isolacao a laser) ---------- }
  Chip('0805', 'Resistor/capacitor SMD 0805', 1.2, 1.4, 2.0, bkChip, 2.0, 1.25, $1E1E1E, 'R', '1K');
  Chip('1206', 'Resistor/capacitor SMD 1206', 1.6, 1.8, 3.0, bkChip, 3.2, 1.6, $1E1E1E, 'R', '1K');
  Chip('LED 1206', 'LED SMD 1206 (catodo no pad 1)', 1.6, 1.8, 3.0, bkLED, 3.2, 1.6, $43A047, 'D', 'Verde');
  Chip('SOD-123', 'Diodo SMD SOD-123 (catodo no pad 1)', 1.2, 1.4, 3.3, bkDiode, 2.7, 1.6, $222222, 'D', '1N4148W');
  F := Add('SOT-23', 'SMD', 'Transistor SMD SOT-23 (1 B, 2 E, 3 C)', 'Q', 'BC847');
  F.AddPad('1', -0.95, -1.1, psSquare, 0.9, 1.3, 0);
  F.AddPad('2', 0.95, -1.1, psSquare, 0.9, 1.3, 0);
  F.AddPad('3', 0, 1.1, psSquare, 0.9, 1.3, 0);
  F.AddRect(-1.6, -0.75, 1.6, 0.75);
  F.SetBody(bkTransistor, -1.5, -0.7, 1.5, 0.7, $222222);
  SOIC(8);
  SOIC(14);
  SOIC(16);

  { ---------- Capacitores (mais) ---------- }
  Radial('Ceramico multicamada 0.1 pol', 'Capacitor multicamada (MLCC), 2,54 mm', 2.54, 3.5, bkCapCeramic, $2C89E0, 'C', '100nF', 'Capacitores', False);
  Radial('Tantalo 0.1 pol', 'Tantalo gota, passo 2,54 mm (+ no pad quadrado)', 2.54, 4.5, bkCapElectrolytic, $1EB4E6, 'C', '10uF', 'Capacitores', True);
  Radial('Tantalo 0.2 pol', 'Tantalo gota, passo 5,08 mm (+ no pad quadrado)', 5.08, 6.0, bkCapElectrolytic, $1EB4E6, 'C', '47uF', 'Capacitores', True);
  Radial('Eletrolitico 12.5 mm', 'Eletrolitico radial, D12,5 mm, passo 5,0 mm', 5.0, 12.5, bkCapElectrolytic, $1F4E9A, 'C', '1000uF', 'Capacitores', True);
  Radial('Eletrolitico 16 mm', 'Eletrolitico radial, D16 mm, passo 7,5 mm', 7.5, 16.0, bkCapElectrolytic, $1F4E9A, 'C', '2200uF', 'Capacitores', True);
  Radial('Eletrolitico 18 mm', 'Eletrolitico radial, D18 mm, passo 7,5 mm', 7.5, 18.0, bkCapElectrolytic, $1F4E9A, 'C', '4700uF', 'Capacitores', True);
  F := Add('Poliester 0.6 pol', 'Capacitores', 'Capacitor de poliester, 15,24 mm', 'C', '2.2uF');
  F.AddPad('1', -7.62, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 7.62, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-9.0, -3.0, 9.0, 3.0);
  F.SetBody(bkCapFilm, -9.0, -3.0, 9.0, 3.0, $B71C1C);
  F := Add('Capacitor X2 15 mm', 'Capacitores', 'Capacitor de supressao X2 (rede eletrica), passo 15 mm', 'C', '100nF X2');
  F.AddPad('1', -7.5, 0, psRound, 2.0, 2.0, 1.0);
  F.AddPad('2', 7.5, 0, psRound, 2.0, 2.0, 1.0);
  F.AddRect(-9.0, -3.5, 9.0, 3.5);
  F.SetBody(bkCapFilm, -9.0, -3.5, 9.0, 3.5, $2B7BC4);
  F := Add('Trimmer capacitivo', 'Capacitores', 'Capacitor variavel (trimmer), 3 pinos a 2,54/5,08 mm', 'VC', '5-30pF');
  F.AddPad('1', -2.54, -2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 0, 2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('3', 2.54, -2.54, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(0, 0, 3.5);
  F.SetBody(bkPot, -3.5, -3.5, 3.5, 3.5, $2C89E0);

  { ---------- Protecao ---------- }
  Radial('Varistor 7 mm', 'Varistor (MOV) disco 7 mm, passo 5,0 mm', 5.0, 7.5, bkCapCeramic, $8A4A1E, 'RV', '07D471K', 'Protecao', False);
  Radial('Varistor 10 mm', 'Varistor (MOV) disco 10 mm, passo 7,5 mm', 7.5, 11.0, bkCapCeramic, $8A4A1E, 'RV', '10D471K', 'Protecao', False);
  Radial('Varistor 14 mm', 'Varistor (MOV) disco 14 mm, passo 7,5 mm', 7.5, 15.5, bkCapCeramic, $8A4A1E, 'RV', '14D471K', 'Protecao', False);
  Radial('Varistor 20 mm', 'Varistor (MOV) disco 20 mm, passo 10 mm', 10.0, 21.5, bkCapCeramic, $8A4A1E, 'RV', '20D471K', 'Protecao', False);
  Radial('Fusivel PTC', 'Fusivel rearmavel (PTC) radial, passo 5,08 mm', 5.08, 7.0, bkCapCeramic, $1E8CC8, 'F', '500mA', 'Protecao', False);
  Radial('Termistor NTC', 'Termistor NTC disco, passo 5,08 mm', 5.08, 5.5, bkCapCeramic, $1E1E1E, 'TH', '10K', 'Protecao', False);
  Axial('Diodo TVS 0.5 pol', 'Supressor de transientes P6KE (catodo quadrado)', 0.5, bkDiode, 7.6, 3.6, $222222, 'D', 'P6KE6.8A', 'Protecao');
  F := Add('Porta-fusivel 5x20', 'Protecao', 'Porta-fusivel de placa 5 x 20 mm, passo 22,6 mm', 'F', '1A');
  F.AddPad('1', -11.3, -2.5, psRound, 2.6, 2.6, 1.3);
  F.AddPad('1', -11.3, 2.5, psRound, 2.6, 2.6, 1.3);
  F.AddPad('2', 11.3, -2.5, psRound, 2.6, 2.6, 1.3);
  F.AddPad('2', 11.3, 2.5, psRound, 2.6, 2.6, 1.3);
  F.AddRect(-13.0, -4.5, 13.0, 4.5);
  F.SetBody(bkTerminal, -13.0, -4.5, 13.0, 4.5, $3A3A3A);

  { ---------- Diodos (mais) ---------- }
  Axial('Zener 0.4 pol', 'Diodo zener DO-41 (catodo quadrado)', 0.4, bkDiode, 5.0, 2.7, $3070E0, 'DZ', '1N4742A', 'Diodos e LEDs');
  Axial('Schottky 0.4 pol', 'Diodo Schottky 1N5819, DO-41', 0.4, bkDiode, 5.0, 2.7, $222222, 'D', '1N5819', 'Diodos e LEDs');
  F := Add('LED bicolor 3 pinos', 'Diodos e LEDs', 'LED 5 mm bicolor, 3 pinos a 2,54 mm (catodo comum no centro)', 'D', 'Verm/Verde');
  F.AddPad('1', -2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 0, 0, psSquare, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('3', 2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddCircle(0, 0, 2.9);
  F.SetBody(bkLED, -2.9, -2.9, 2.9, 2.9, $3BB0F5);
  F := Add('LED RGB 5 mm', 'Diodos e LEDs', 'LED RGB 5 mm, 4 pinos a 2,54 mm (R, comum, G, B)', 'D', 'RGB');
  F.AddPad('R', -3.81, 0, psRound, 1.5, 1.5, MP_DRILL);
  F.AddPad('K', -1.27, 0, psSquare, 1.5, 1.5, MP_DRILL);
  F.AddPad('G', 1.27, 0, psRound, 1.5, 1.5, MP_DRILL);
  F.AddPad('B', 3.81, 0, psRound, 1.5, 1.5, MP_DRILL);
  F.AddCircle(0, 0, 2.9);
  F.SetBody(bkLED, -2.9, -2.9, 2.9, 2.9, $F0F0F0);
  DILPart('Display 7 segmentos', 'Diodos e LEDs', 'Display 0,56 pol de 1 digito, 10 pinos (fileiras a 15,24 mm)', 10, 15.24, 'DS', '5161AS');

  { ---------- Transistores e reguladores (mais) ---------- }
  F := Add('TO-92 MOSFET', 'Transistores', 'MOSFET TO-92 (S G D), passo 2,54 mm', 'Q', '2N7000');
  F.AddPad('S', -2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad('G', 0, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddPad('D', 2.54, 0, psOblong, 1.4, 2.0, MP_DRILL);
  F.AddLine(-2.4, -1.6, 2.4, -1.6);
  F.AddCircle(0, 0.6, 2.5);
  F.SetBody(bkTransistor, -2.5, -1.6, 2.5, 3.1, $222222);
  F := Add('LM317 (TO-220)', 'Transistores', 'Regulador ajustavel TO-220 (ADJ, OUT, IN)', 'U', 'LM317');
  F.AddPad('ADJ', -2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad('OUT', 0, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddPad('IN', 2.54, 0, psOblong, 1.8, 2.6, 1.1);
  F.AddRect(-5.2, -1.6, 5.2, 3.0);
  F.SetBody(bkPower, -5.2, -1.6, 5.2, 3.0, $2A2A2A);
  F := Add('SOT-223', 'SMD', 'Regulador SMD SOT-223 (AMS1117): 1 GND/ADJ, 2 OUT, 3 IN, aba OUT', 'U', 'AMS1117-3.3');
  F.AddPad('1', -2.3, -3.15, psSquare, 1.0, 1.8, 0);
  F.AddPad('2', 0, -3.15, psSquare, 1.0, 1.8, 0);
  F.AddPad('3', 2.3, -3.15, psSquare, 1.0, 1.8, 0);
  F.AddPad('4', 0, 3.15, psSquare, 3.4, 2.0, 0);
  F.AddRect(-3.3, -1.8, 3.3, 1.8);
  F.SetBody(bkPower, -3.3, -1.8, 3.3, 1.8, $2A2A2A);

  { ---------- Circuitos integrados (mais encapsulamentos) ---------- }
  DIL(4, 0.3);
  DIL(6, 0.3);
  DIL(24, 0.3);
  DIL(32, 0.6);
  SOICPart('SOIC-16W', 'SMD', 'CI SMD 16 pinos largo (300 mil), passo 1,27 mm', 16, 9.4, 7.5, 'IC', '');
  SOICPart('SOIC-28W', 'SMD', 'CI SMD 28 pinos largo (300 mil), passo 1,27 mm', 28, 9.4, 7.5, 'IC', '');
  QFP('TQFP-32', 'SMD', 'CI SMD 32 pinos, 7 x 7 mm, passo 0,8 mm (pads de 0,3 mm: laser fino)', 8, 0.8, 8.5, 7.0, 'IC', '');
  QFP('TQFP-44', 'SMD', 'CI SMD 44 pinos, 10 x 10 mm, passo 0,8 mm (pads de 0,3 mm: laser fino)', 11, 0.8, 11.5, 10.0, 'IC', '');

  { ---------- Microcontroladores ---------- }
  DILPart('ATmega328P (DIP-28)', 'Microcontroladores', 'AVR 8 bits, 32 KB flash (Arduino Uno)', 28, 7.62, 'U', 'ATmega328P');
  DILPart('ATmega8 (DIP-28)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash', 28, 7.62, 'U', 'ATmega8A');
  DILPart('ATmega16/32 (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 16/32 KB flash, 32 E/S', 40, 15.24, 'U', 'ATmega32A');
  DILPart('ATmega1284P (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 128 KB flash, 16 KB RAM', 40, 15.24, 'U', 'ATmega1284P');
  DILPart('ATtiny85 (DIP-8)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, 6 E/S', 8, 7.62, 'U', 'ATtiny85');
  DILPart('ATtiny84 (DIP-14)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, 12 E/S', 14, 7.62, 'U', 'ATtiny84');
  DILPart('ATtiny2313 (DIP-20)', 'Microcontroladores', 'AVR 8 bits, 2 KB flash, UART', 20, 7.62, 'U', 'ATtiny2313');
  DILPart('AT89S52 (DIP-40)', 'Microcontroladores', '8051, 8 KB flash', 40, 15.24, 'U', 'AT89S52');
  QFP('ATmega328P-AU (TQFP-32)', 'Microcontroladores', 'AVR 8 bits SMD (Arduino Nano/Pro Mini)', 8, 0.8, 8.5, 7.0, 'U', 'ATmega328P-AU');
  DILPart('PIC12F675 (DIP-8)', 'Microcontroladores', 'PIC 8 bits, 1,75 KB flash, ADC', 8, 7.62, 'U', 'PIC12F675');
  DILPart('PIC16F84A (DIP-18)', 'Microcontroladores', 'PIC 8 bits, 1,75 KB flash', 18, 7.62, 'U', 'PIC16F84A');
  DILPart('PIC16F628A (DIP-18)', 'Microcontroladores', 'PIC 8 bits, 3,5 KB flash, UART', 18, 7.62, 'U', 'PIC16F628A');
  DILPart('PIC16F88 (DIP-18)', 'Microcontroladores', 'PIC 8 bits, 7 KB flash, ADC', 18, 7.62, 'U', 'PIC16F88');
  DILPart('PIC16F876A (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 14 KB flash, ADC', 28, 7.62, 'U', 'PIC16F876A');
  DILPart('PIC16F877A (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 14 KB flash, ADC, 33 E/S', 40, 15.24, 'U', 'PIC16F877A');
  DILPart('PIC18F2550 (DIP-28)', 'Microcontroladores', 'PIC 8 bits com USB, 32 KB flash', 28, 7.62, 'U', 'PIC18F2550');
  DILPart('PIC18F4550 (DIP-40)', 'Microcontroladores', 'PIC 8 bits com USB, 32 KB flash', 40, 15.24, 'U', 'PIC18F4550');

  { ---------- Modulos (confira as medidas com a placa em maos) ---------- }
  Module('ESP32 DevKit 30 pinos', 'ESP32 DevKit V1 (DOIT), 2 x 15 pinos, fileiras a 25,4 mm', 15, 25.4, 51.5, 28.5, $1E1E1E, 'U', 'ESP32');
  Module('ESP32 DevKitC 38 pinos', 'ESP32 DevKitC, 2 x 19 pinos, fileiras a 25,4 mm', 19, 25.4, 55.0, 28.0, $1E1E1E, 'U', 'ESP32');
  Module('NodeMCU ESP8266 v2', 'NodeMCU Amica (ESP-12E), 2 x 15 pinos, fileiras a 22,86 mm', 15, 22.86, 48.5, 26.0, $1E1E1E, 'U', 'ESP8266');
  Module('NodeMCU ESP8266 v3', 'NodeMCU LoLin (ESP-12E), 2 x 15 pinos, fileiras a 27,94 mm', 15, 27.94, 58.0, 31.0, $1E1E1E, 'U', 'ESP8266');
  Module('Wemos D1 mini', 'Wemos D1 mini (ESP8266), 2 x 8 pinos, fileiras a 22,86 mm', 8, 22.86, 34.2, 25.6, $1E1E1E, 'U', 'ESP8266');
  Module('ESP-01', 'ESP-01 (ESP8266), barra 2 x 4 pinos', 4, 2.54, 24.8, 14.3, $1E1E1E, 'U', 'ESP8266');
  Module('Arduino Nano', 'Arduino Nano, 2 x 15 pinos, fileiras a 15,24 mm', 15, 15.24, 43.2, 18.5, $8A4A1E, 'U', 'Nano');
  Module('Arduino Pro Mini', 'Arduino Pro Mini, 2 x 12 pinos, fileiras a 15,24 mm', 12, 15.24, 33.0, 18.0, $8A4A1E, 'U', 'Pro Mini');
  Module('nRF24L01', 'Radio nRF24L01, barra 2 x 4 pinos', 4, 2.54, 29.0, 15.0, $1E1E1E, 'U', 'nRF24L01');
  SILModule('LCD 16x2', 'Modulos', 'Display LCD 16 x 2 (HD44780), 16 pinos a 2,54 mm', 16, 2.54, 80.0, 36.0, -16.5, $3C8F3C, 'LCD', '16x2');
  SILModule('HC-SR04', 'Modulos', 'Sensor ultrassonico, 4 pinos (VCC TRIG ECHO GND)', 4, 2.54, 45.0, 20.0, -9.0, $8A4A1E, 'U', 'HC-SR04');
  SILModule('DHT11/DHT22', 'Modulos', 'Sensor de temperatura e umidade, 4 pinos', 4, 2.54, 15.5, 7.8, -3.0, $B5874A, 'U', 'DHT22');
  SILModule('Modulo I2C 4 pinos', 'Modulos', 'Placa de sensor I2C (GND VCC SCL SDA)', 4, 2.54, 20.0, 15.0, -6.0, $8A4A1E, 'U', 'I2C');

  { ---------- Memorias ---------- }
  DILPart('24C02/24LC256 (DIP-8)', 'Memorias', 'EEPROM serial I2C (E2PROM)', 8, 7.62, 'U', '24LC256');
  DILPart('93C46 (DIP-8)', 'Memorias', 'EEPROM serial Microwire', 8, 7.62, 'U', '93C46');
  DILPart('25LC640 (DIP-8)', 'Memorias', 'EEPROM serial SPI', 8, 7.62, 'U', '25LC640');
  SOICPart('W25Q32 (SOIC-8)', 'Memorias', 'Flash serial SPI 32 Mbit', 8, 5.4, 3.9, 'U', 'W25Q32');
  DILPart('2716 (DIP-24)', 'Memorias', 'EPROM 2 KB (apagavel por UV)', 24, 15.24, 'U', '2716');
  DILPart('27C256 (DIP-28)', 'Memorias', 'EPROM 32 KB (apagavel por UV)', 28, 15.24, 'U', '27C256');
  DILPart('27C512 (DIP-28)', 'Memorias', 'EPROM 64 KB (apagavel por UV)', 28, 15.24, 'U', '27C512');
  DILPart('27C010 (DIP-32)', 'Memorias', 'EPROM 128 KB (apagavel por UV)', 32, 15.24, 'U', '27C010');
  DILPart('28C64 (DIP-28)', 'Memorias', 'EEPROM paralela 8 KB (E2PROM)', 28, 15.24, 'U', '28C64');
  DILPart('28C256 (DIP-28)', 'Memorias', 'EEPROM paralela 32 KB (E2PROM)', 28, 15.24, 'U', '28C256');
  DILPart('6264 (DIP-28)', 'Memorias', 'SRAM 8 KB', 28, 15.24, 'U', '6264');
  DILPart('62256 (DIP-28)', 'Memorias', 'SRAM 32 KB', 28, 15.24, 'U', '62256');

  { ---------- Conversores AD/DA ---------- }
  DILPart('ADC0804 (DIP-20)', 'Conversores AD/DA', 'Conversor A/D 8 bits, 1 canal, saida paralela', 20, 7.62, 'U', 'ADC0804');
  DILPart('ADC0808/0809 (DIP-28)', 'Conversores AD/DA', 'Conversor A/D 8 bits, 8 canais', 28, 15.24, 'U', 'ADC0809');
  DILPart('MCP3008 (DIP-16)', 'Conversores AD/DA', 'Conversor A/D 10 bits, 8 canais, SPI', 16, 7.62, 'U', 'MCP3008');
  DILPart('MCP3208 (DIP-16)', 'Conversores AD/DA', 'Conversor A/D 12 bits, 8 canais, SPI', 16, 7.62, 'U', 'MCP3208');
  DILPart('PCF8591 (DIP-16)', 'Conversores AD/DA', 'A/D e D/A 8 bits, 4 entradas, I2C', 16, 7.62, 'U', 'PCF8591');
  DILPart('DAC0808 (DIP-16)', 'Conversores AD/DA', 'Conversor D/A 8 bits', 16, 7.62, 'U', 'DAC0808');
  DILPart('MCP4921 (DIP-8)', 'Conversores AD/DA', 'Conversor D/A 12 bits, SPI', 8, 7.62, 'U', 'MCP4921');
  SILModule('ADS1115 (modulo)', 'Conversores AD/DA', 'Modulo A/D 16 bits, 4 canais, I2C, 10 pinos', 10, 2.54, 28.0, 17.5, -7.5, $8A4A1E, 'U', 'ADS1115');

  { ---------- Logica e flip-flops ---------- }
  DILPart('74HC00 (DIP-14)', 'Logica e flip-flops', '4 portas NAND de 2 entradas', 14, 7.62, 'U', '74HC00');
  DILPart('74HC04 (DIP-14)', 'Logica e flip-flops', '6 inversores', 14, 7.62, 'U', '74HC04');
  DILPart('74HC08 (DIP-14)', 'Logica e flip-flops', '4 portas AND de 2 entradas', 14, 7.62, 'U', '74HC08');
  DILPart('74HC14 (DIP-14)', 'Logica e flip-flops', '6 inversores Schmitt trigger', 14, 7.62, 'U', '74HC14');
  DILPart('74HC32 (DIP-14)', 'Logica e flip-flops', '4 portas OR de 2 entradas', 14, 7.62, 'U', '74HC32');
  DILPart('74HC86 (DIP-14)', 'Logica e flip-flops', '4 portas XOR de 2 entradas', 14, 7.62, 'U', '74HC86');
  DILPart('74HC74 (DIP-14)', 'Logica e flip-flops', '2 flip-flops tipo D', 14, 7.62, 'U', '74HC74');
  DILPart('74HC73 (DIP-14)', 'Logica e flip-flops', '2 flip-flops JK', 14, 7.62, 'U', '74HC73');
  DILPart('74HC76 (DIP-16)', 'Logica e flip-flops', '2 flip-flops JK com preset e clear', 16, 7.62, 'U', '74HC76');
  DILPart('74HC174 (DIP-16)', 'Logica e flip-flops', '6 flip-flops tipo D', 16, 7.62, 'U', '74HC174');
  DILPart('74HC273 (DIP-20)', 'Logica e flip-flops', '8 flip-flops tipo D com clear', 20, 7.62, 'U', '74HC273');
  DILPart('74HC373 (DIP-20)', 'Logica e flip-flops', '8 latches tipo D, saida tri-state', 20, 7.62, 'U', '74HC373');
  DILPart('74HC374 (DIP-20)', 'Logica e flip-flops', '8 flip-flops tipo D, saida tri-state', 20, 7.62, 'U', '74HC374');
  DILPart('74HC138 (DIP-16)', 'Logica e flip-flops', 'Decodificador 3 para 8', 16, 7.62, 'U', '74HC138');
  DILPart('74HC165 (DIP-16)', 'Logica e flip-flops', 'Registrador de deslocamento paralelo-serie', 16, 7.62, 'U', '74HC165');
  DILPart('74HC595 (DIP-16)', 'Logica e flip-flops', 'Registrador de deslocamento serie-paralelo com latch', 16, 7.62, 'U', '74HC595');
  DILPart('CD4013 (DIP-14)', 'Logica e flip-flops', '2 flip-flops tipo D (CMOS 4000)', 14, 7.62, 'U', 'CD4013');
  DILPart('CD4027 (DIP-16)', 'Logica e flip-flops', '2 flip-flops JK (CMOS 4000)', 16, 7.62, 'U', 'CD4027');
  DILPart('CD4017 (DIP-16)', 'Logica e flip-flops', 'Contador decimal com 10 saidas', 16, 7.62, 'U', 'CD4017');
  DILPart('CD4060 (DIP-16)', 'Logica e flip-flops', 'Contador binario de 14 estagios com oscilador', 16, 7.62, 'U', 'CD4060');

  { ---------- Clock e temporizadores ---------- }
  OscCan('Oscilador DIP-14', 'Oscilador a cristal em lata, formato DIP-14 (1 NC, 7 GND, 8 saida, 14 VCC)', 15.24, ['1', '7', '8', '14']);
  OscCan('Oscilador DIP-8', 'Oscilador a cristal em lata, formato DIP-8 (1 NC, 4 GND, 5 saida, 8 VCC)', 7.62, ['1', '4', '5', '8']);
  F := Add('Cristal HC-49/S', 'Clock e temporizadores', 'Cristal HC-49/S baixo perfil, passo 4,88 mm', 'X', '8MHz');
  F.AddPad('1', -2.44, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 2.44, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-5.6, -2.0, 5.6, 2.0);
  F.SetBody(bkCrystal, -5.6, -2.0, 5.6, 2.0, $B0BEC5);
  Radial('Cristal 32.768 kHz', 'Cristal de relogio cilindrico 2 x 6 mm, passo 1,9 mm', 1.9, 2.4, bkCrystal, $B0BEC5, 'X', '32.768kHz', 'Clock e temporizadores', False);
  F := Add('Ressonador ceramico', 'Clock e temporizadores', 'Ressonador ceramico com capacitores, 3 pinos a 2,54 mm (centro GND)', 'X', '16MHz');
  F.AddPad('1', -2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('2', 0, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddPad('3', 2.54, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.AddRect(-4.0, -1.8, 4.0, 1.8);
  F.SetBody(bkCrystal, -4.0, -1.8, 4.0, 1.8, $2C89E0);
  DILPart('NE555 (DIP-8)', 'Clock e temporizadores', 'Temporizador 555', 8, 7.62, 'U', 'NE555');
  DILPart('NE556 (DIP-14)', 'Clock e temporizadores', 'Temporizador duplo 556', 14, 7.62, 'U', 'NE556');
  DILPart('DS1307 (DIP-8)', 'Clock e temporizadores', 'Relogio de tempo real (RTC) I2C, cristal 32.768 kHz', 8, 7.62, 'U', 'DS1307');
  DILPart('PCF8563 (DIP-8)', 'Clock e temporizadores', 'Relogio de tempo real (RTC) I2C', 8, 7.62, 'U', 'PCF8563');
  SOICPart('DS3231 (SOIC-16W)', 'Clock e temporizadores', 'RTC I2C de alta precisao com cristal interno', 16, 9.4, 7.5, 'U', 'DS3231');

  { ---------- Conectores (mais) ---------- }
  for I := 11 to 16 do Header(I, 1);
  Header(20, 1);
  Header(40, 1);
  Header(3, 2);
  Header(4, 2);
  Header(8, 2);
  Header(10, 2);
  Header(20, 2);
  Terminal(4);
  for I := 2 to 6 do
  begin
    F := Add(Format('JST XH %d pinos', [I]), 'Conectores', Format('Conector JST XH, %d pinos, passo 2,5 mm', [I]), 'J', '');
    for K := 0 to I - 1 do
      if K = 0 then F.AddPad('1', -(I - 1) * 1.25, 0, psSquare, 1.7, 1.7, 1.0)
      else F.AddPad(IntToStr(K + 1), -(I - 1) * 1.25 + K * 2.5, 0, psRound, 1.7, 1.7, 1.0);
    F.AddRect(-(I - 1) * 1.25 - 2.45, -2.35, (I - 1) * 1.25 + 2.45, 3.4);
    F.SetBody(bkHeader, -(I - 1) * 1.25 - 2.45, -2.35, (I - 1) * 1.25 + 2.45, 3.4, $F0F0F0);
  end;
  F := Add('Jack DC 2.1 mm', 'Conectores', 'Conector de alimentacao P4 (2,1 mm) de placa', 'J', '12V');
  F.AddPad('1', 0, 0, psOblong, 2.0, 3.5, 1.2);
  F.AddPad('2', -6.0, 0, psOblong, 2.0, 3.5, 1.2);
  F.AddPad('3', -3.0, 4.7, psOblong, 3.5, 2.0, 1.2);
  F.AddRect(-13.7, -4.5, 0.8, 4.5);
  F.SetBody(bkTerminal, -13.7, -4.5, 0.8, 4.5, $1A1A1A);
  F := Add('USB-B', 'Conectores', 'Conector USB tipo B de placa (1 VBUS, 2 D-, 3 D+, 4 GND)', 'J', 'USB');
  F.AddPad('1', 1.25, -1.0, psSquare, 1.4, 1.4, 0.95);
  F.AddPad('2', -1.25, -1.0, psRound, 1.4, 1.4, 0.95);
  F.AddPad('3', -1.25, 1.0, psRound, 1.4, 1.4, 0.95);
  F.AddPad('4', 1.25, 1.0, psRound, 1.4, 1.4, 0.95);
  F.AddPad('S', 6.02, -4.7, psRound, 3.0, 3.0, 2.3);
  F.AddPad('S', -6.02, -4.7, psRound, 3.0, 3.0, 2.3);
  F.AddRect(-6.0, -12.0, 6.0, 4.3);
  F.SetBody(bkTerminal, -6.0, -12.0, 6.0, 4.3, $C0C0C0);

  { ---------- Diversos (mais) ---------- }
  Axial('Indutor axial 0.4 pol', 'Indutor axial (tipo resistor), 10,2 mm', 0.4, bkResistor, 6.3, 2.6, $3A8A5A, 'L', '100uH', 'Diversos');
  Radial('Indutor radial 8 mm', 'Indutor radial (choque), D8 mm, passo 5,0 mm', 5.0, 8.0, bkCapFilm, $303030, 'L', '100uH', 'Diversos', False);
  F := Add('Chave tactil 12x12', 'Diversos', 'Chave tactil 12 x 12 mm, 4 pinos', 'SW', '');
  F.AddPad('1', -6.25, -2.5, psRound, 2.0, 2.0, 1.1);
  F.AddPad('2', 6.25, -2.5, psRound, 2.0, 2.0, 1.1);
  F.AddPad('3', -6.25, 2.5, psRound, 2.0, 2.0, 1.1);
  F.AddPad('4', 6.25, 2.5, psRound, 2.0, 2.0, 1.1);
  F.AddRect(-6.0, -6.0, 6.0, 6.0);
  F.AddCircle(0, 0, 3.5);
  F.SetBody(bkSwitch, -6.0, -6.0, 6.0, 6.0, $3A3A3A);

  { ---------- Amplificadores e comparadores ---------- }
  DILPart('LM741 (DIP-8)', 'Amplificadores e comparadores', 'Amplificador operacional simples', 8, 7.62, 'U', 'LM741');
  DILPart('TL071 (DIP-8)', 'Amplificadores e comparadores', 'Amp. op. JFET simples, baixo ruido', 8, 7.62, 'U', 'TL071');
  DILPart('TL072 (DIP-8)', 'Amplificadores e comparadores', 'Amp. op. JFET duplo (audio)', 8, 7.62, 'U', 'TL072');
  DILPart('TL074 (DIP-14)', 'Amplificadores e comparadores', 'Amp. op. JFET quadruplo', 14, 7.62, 'U', 'TL074');
  DILPart('NE5532 (DIP-8)', 'Amplificadores e comparadores', 'Amp. op. duplo de audio, baixo ruido', 8, 7.62, 'U', 'NE5532');
  DILPart('LM358 (DIP-8)', 'Amplificadores e comparadores', 'Amplificador operacional duplo', 8, 7.62, 'U', 'LM358');
  DILPart('LM324 (DIP-14)', 'Amplificadores e comparadores', 'Amplificador operacional quadruplo', 14, 7.62, 'U', 'LM324');
  DILPart('CA3140 (DIP-8)', 'Amplificadores e comparadores', 'Amp. op. com entrada MOSFET', 8, 7.62, 'U', 'CA3140');
  DILPart('MCP6002 (DIP-8)', 'Amplificadores e comparadores', 'Amp. op. duplo rail-to-rail, 1,8 a 6 V', 8, 7.62, 'U', 'MCP6002');
  DILPart('INA128 (DIP-8)', 'Amplificadores e comparadores', 'Amplificador de instrumentacao', 8, 7.62, 'U', 'INA128');
  DILPart('LM393 (DIP-8)', 'Amplificadores e comparadores', 'Comparador duplo', 8, 7.62, 'U', 'LM393');
  DILPart('LM339 (DIP-14)', 'Amplificadores e comparadores', 'Comparador quadruplo', 14, 7.62, 'U', 'LM339');
  DILPart('LM311 (DIP-8)', 'Amplificadores e comparadores', 'Comparador rapido simples', 8, 7.62, 'U', 'LM311');
  DILPart('LM386 (DIP-8)', 'Amplificadores e comparadores', 'Amplificador de audio 0,5 W', 8, 7.62, 'U', 'LM386');
  DILPart('TDA2822 (DIP-8)', 'Amplificadores e comparadores', 'Amplificador de audio estereo 1 W', 8, 7.62, 'U', 'TDA2822M');
  TO220Five('TDA2030 (TO-220-5)', 'Amplificadores e comparadores', 'Amplificador de audio 14 W (1 +IN, 2 -IN, 3 GND/-V, 4 OUT, 5 +V)', 'U', 'TDA2030A');
  SOICPart('LM358 (SOIC-8)', 'Amplificadores e comparadores', 'Amplificador operacional duplo SMD', 8, 5.4, 3.9, 'U', 'LM358D');

  { ---------- Reguladores e alimentacao ---------- }
  TO220Part('7805 (TO-220)', 'Reguladores e alimentacao', 'Regulador 5 V 1,5 A (IN, GND, OUT)', 'IN', 'GND', 'OUT', 'U', '7805');
  TO220Part('7812 (TO-220)', 'Reguladores e alimentacao', 'Regulador 12 V 1,5 A (IN, GND, OUT)', 'IN', 'GND', 'OUT', 'U', '7812');
  TO220Part('7905 (TO-220)', 'Reguladores e alimentacao', 'Regulador negativo -5 V (GND, IN, OUT)', 'GND', 'IN', 'OUT', 'U', '7905');
  TO220Part('LM1084 (TO-220)', 'Reguladores e alimentacao', 'Regulador LDO 5 A ajustavel (ADJ, OUT, IN)', 'ADJ', 'OUT', 'IN', 'U', 'LM1084-ADJ');
  TO220Part('LM2940 (TO-220)', 'Reguladores e alimentacao', 'Regulador LDO 5 V 1 A (IN, GND, OUT)', 'IN', 'GND', 'OUT', 'U', 'LM2940-5.0');
  TO92Part('78L05 (TO-92)', 'Reguladores e alimentacao', 'Regulador 5 V 100 mA (OUT, GND, IN)', 'OUT', 'GND', 'IN', 'U', '78L05');
  TO92Part('LM317L (TO-92)', 'Reguladores e alimentacao', 'Regulador ajustavel 100 mA (ADJ, OUT, IN)', 'ADJ', 'OUT', 'IN', 'U', 'LM317L');
  TO92Part('TL431 (TO-92)', 'Reguladores e alimentacao', 'Referencia de tensao ajustavel (REF, A, K)', 'REF', 'A', 'K', 'U', 'TL431');
  TO92Part('MCP1700 (TO-92)', 'Reguladores e alimentacao', 'Regulador LDO 3,3 V 250 mA (GND, IN, OUT)', 'GND', 'IN', 'OUT', 'U', 'MCP1700-3302');
  TO220Five('LM2576 (TO-220-5)', 'Reguladores e alimentacao', 'Regulador chaveado buck 3 A (1 VIN, 2 OUT, 3 GND, 4 FB, 5 ON/OFF)', 'U', 'LM2576-5.0');
  TO220Five('LM2596 (TO-220-5)', 'Reguladores e alimentacao', 'Regulador chaveado buck 3 A, 150 kHz (1 VIN, 2 OUT, 3 GND, 4 FB, 5 ON/OFF)', 'U', 'LM2596-ADJ');
  DILPart('MC34063 (DIP-8)', 'Reguladores e alimentacao', 'Conversor DC-DC buck/boost/inversor', 8, 7.62, 'U', 'MC34063A');
  DILPart('ICL7660 (DIP-8)', 'Reguladores e alimentacao', 'Inversor de tensao por bomba de carga', 8, 7.62, 'U', 'ICL7660');
  DILPart('TL494 (DIP-16)', 'Reguladores e alimentacao', 'Controlador PWM para fontes chaveadas', 16, 7.62, 'U', 'TL494');
  DILPart('UC3842 (DIP-8)', 'Reguladores e alimentacao', 'Controlador PWM modo corrente (fonte flyback)', 8, 7.62, 'U', 'UC3842');
  DILPart('SG3525 (DIP-16)', 'Reguladores e alimentacao', 'Controlador PWM (inversores)', 16, 7.62, 'U', 'SG3525A');
  SOICPart('TP4056 (SOIC-8)', 'Reguladores e alimentacao', 'Carregador de bateria Li-ion 1 A', 8, 5.4, 3.9, 'U', 'TP4056');
  F := Add('SOT-89', 'SMD', 'Regulador/transistor SMD SOT-89 (1, 2 aba, 3)', 'U', '78L05');
  F.AddPad('1', -1.5, -2.0, psSquare, 0.9, 1.4, 0);
  F.AddPad('2', 0, -2.0, psSquare, 0.9, 1.4, 0);
  F.AddPad('3', 1.5, -2.0, psSquare, 0.9, 1.4, 0);
  F.AddPad('2', 0, 1.0, psSquare, 1.8, 2.2, 0);
  F.AddRect(-2.3, -1.3, 2.3, 1.3);
  F.SetBody(bkPower, -2.3, -1.3, 2.3, 1.3, $2A2A2A);
  SILModule('Modulo LM2596', 'Modulos', 'Conversor buck LM2596 (IN+ IN- OUT- OUT+ nos fios/pinos)', 4, 2.54, 43.0, 21.0, -8.5, $3070C8, 'U', 'LM2596');
  SILModule('Modulo TP4056', 'Modulos', 'Carregador Li-ion TP4056 com protecao (B+ B- OUT+ OUT-)', 4, 2.54, 26.0, 17.0, -6.5, $3070C8, 'U', 'TP4056');

  { ---------- Drivers e potencia ---------- }
  DILPart('L293D (DIP-16)', 'Drivers e potencia', 'Ponte H dupla para motores', 16, 7.62, 'U', 'L293D');
  DILPart('ULN2003 (DIP-16)', 'Drivers e potencia', 'Driver Darlington de 7 canais (reles, motor de passo)', 16, 7.62, 'U', 'ULN2003A');
  DILPart('ULN2803 (DIP-18)', 'Drivers e potencia', 'Driver Darlington de 8 canais', 18, 7.62, 'U', 'ULN2803A');
  DILPart('IR2110 (DIP-14)', 'Drivers e potencia', 'Driver de MOSFET meia ponte (high/low side)', 14, 7.62, 'U', 'IR2110');
  DILPart('IR2104 (DIP-8)', 'Drivers e potencia', 'Driver de MOSFET meia ponte', 8, 7.62, 'U', 'IR2104');
  DILPart('TC4427 (DIP-8)', 'Drivers e potencia', 'Driver de gate duplo 1,5 A', 8, 7.62, 'U', 'TC4427');
  DILPart('TPIC6B595 (DIP-20)', 'Drivers e potencia', 'Registrador de deslocamento com saidas de potencia', 20, 7.62, 'U', 'TPIC6B595');
  DILPart('MAX7219 (DIP-24)', 'Drivers e potencia', 'Driver de display 8 digitos / matriz 8x8, SPI', 24, 15.24, 'U', 'MAX7219');
  DILPart('TM1637 (DIP-20)', 'Drivers e potencia', 'Driver de display de 7 segmentos, 2 fios', 20, 7.62, 'U', 'TM1637');
  TO220Part('IRF540N (TO-220)', 'Drivers e potencia', 'MOSFET canal N 100 V 33 A (G, D, S)', 'G', 'D', 'S', 'Q', 'IRF540N');
  TO220Part('IRFZ44N (TO-220)', 'Drivers e potencia', 'MOSFET canal N 55 V 49 A (G, D, S)', 'G', 'D', 'S', 'Q', 'IRFZ44N');
  TO220Part('IRLZ44N (TO-220)', 'Drivers e potencia', 'MOSFET canal N nivel logico (G, D, S)', 'G', 'D', 'S', 'Q', 'IRLZ44N');
  TO220Part('IRF9540 (TO-220)', 'Drivers e potencia', 'MOSFET canal P 100 V 19 A (G, D, S)', 'G', 'D', 'S', 'Q', 'IRF9540');
  TO220Part('TIP120 (TO-220)', 'Drivers e potencia', 'Darlington NPN 60 V 5 A (B, C, E)', 'B', 'C', 'E', 'Q', 'TIP120');
  TO220Part('TIP31C (TO-220)', 'Drivers e potencia', 'Transistor NPN 100 V 3 A (B, C, E)', 'B', 'C', 'E', 'Q', 'TIP31C');
  TO220Part('TIP42C (TO-220)', 'Drivers e potencia', 'Transistor PNP 100 V 6 A (B, C, E)', 'B', 'C', 'E', 'Q', 'TIP42C');
  TO220Part('BT136 (TO-220)', 'Drivers e potencia', 'TRIAC 600 V 4 A (MT1, MT2, G)', 'MT1', 'MT2', 'G', 'Q', 'BT136');
  TO220Part('BTA16 (TO-220)', 'Drivers e potencia', 'TRIAC isolado 600 V 16 A (MT1, MT2, G)', 'MT1', 'MT2', 'G', 'Q', 'BTA16-600B');
  TO220Part('TIC106 (TO-220)', 'Drivers e potencia', 'SCR 400 V 5 A (K, A, G)', 'K', 'A', 'G', 'Q', 'TIC106D');
  Module('Driver A4988', 'Driver de motor de passo A4988 (Pololu), 2 x 8 pinos, fileiras a 12,7 mm', 8, 12.7, 20.3, 15.2, $2E7D32, 'U', 'A4988');
  Module('Driver DRV8825', 'Driver de motor de passo DRV8825 (Pololu), 2 x 8 pinos, fileiras a 12,7 mm', 8, 12.7, 20.3, 15.2, $7A3B8A, 'U', 'DRV8825');
  Module('Driver TB6612FNG', 'Ponte H dupla TB6612FNG, 2 x 8 pinos, fileiras a 15,24 mm', 8, 15.24, 20.3, 20.3, $8A4A1E, 'U', 'TB6612FNG');
  F := Add('Rele 5 V (SRD)', 'Drivers e potencia', 'Rele de placa 10 A tipo SRD-05VDC, 5 pinos (confira as medidas)', 'K', 'SRD-05VDC');
  F.AddPad('COM', -6.0, 0, psSquare, 2.4, 2.4, 1.3);
  F.AddPad('B1', -4.0, -6.0, psRound, 2.2, 2.2, 1.1);
  F.AddPad('B2', -4.0, 6.0, psRound, 2.2, 2.2, 1.1);
  F.AddPad('NC', 8.0, -6.0, psRound, 2.4, 2.4, 1.3);
  F.AddPad('NO', 8.0, 6.0, psRound, 2.4, 2.4, 1.3);
  F.AddRect(-8.6, -7.8, 10.6, 7.8);
  F.SetBody(bkTerminal, -8.6, -7.8, 10.6, 7.8, $1E5AA8);
  SILModule('Modulo rele 1 canal', 'Modulos', 'Modulo de rele 5 V com opto (VCC GND IN)', 3, 2.54, 50.0, 26.0, -11.0, $1E5AA8, 'K', 'Rele');

  { ---------- Interface e comunicacao ---------- }
  DILPart('MAX232 (DIP-16)', 'Interface e comunicacao', 'Conversor RS-232 / TTL 5 V', 16, 7.62, 'U', 'MAX232');
  DILPart('MAX3232 (DIP-16)', 'Interface e comunicacao', 'Conversor RS-232 / TTL 3 a 5,5 V', 16, 7.62, 'U', 'MAX3232');
  DILPart('MAX485 (DIP-8)', 'Interface e comunicacao', 'Transceptor RS-485 / RS-422', 8, 7.62, 'U', 'MAX485');
  DILPart('MCP2515 (DIP-18)', 'Interface e comunicacao', 'Controlador CAN com SPI', 18, 7.62, 'U', 'MCP2515');
  DILPart('MCP2551 (DIP-8)', 'Interface e comunicacao', 'Transceptor CAN', 8, 7.62, 'U', 'MCP2551');
  DILPart('PCF8574 (DIP-16)', 'Interface e comunicacao', 'Expansor de 8 E/S I2C (LCD I2C)', 16, 7.62, 'U', 'PCF8574');
  DILPart('MCP23017 (DIP-28)', 'Interface e comunicacao', 'Expansor de 16 E/S I2C', 28, 7.62, 'U', 'MCP23017');
  DILPart('MCP23S17 (DIP-28)', 'Interface e comunicacao', 'Expansor de 16 E/S SPI', 28, 7.62, 'U', 'MCP23S17');
  DILPart('74HC245 (DIP-20)', 'Interface e comunicacao', 'Transceptor de barramento 8 bits', 20, 7.62, 'U', '74HC245');
  DILPart('74HC244 (DIP-20)', 'Interface e comunicacao', 'Buffer de barramento 8 bits tri-state', 20, 7.62, 'U', '74HC244');
  DILPart('74HC4051 (DIP-16)', 'Interface e comunicacao', 'Multiplexador analogico 8 canais', 16, 7.62, 'U', '74HC4051');
  DILPart('CD4051 (DIP-16)', 'Interface e comunicacao', 'Multiplexador analogico 8 canais (CMOS 4000)', 16, 7.62, 'U', 'CD4051');
  DILPart('CD4066 (DIP-14)', 'Interface e comunicacao', '4 chaves analogicas bilaterais', 14, 7.62, 'U', 'CD4066');
  DILPart('PC817 (DIP-4)', 'Interface e comunicacao', 'Optoacoplador de transistor', 4, 7.62, 'U', 'PC817');
  DILPart('4N25 (DIP-6)', 'Interface e comunicacao', 'Optoacoplador de transistor com base', 6, 7.62, 'U', '4N25');
  DILPart('6N137 (DIP-8)', 'Interface e comunicacao', 'Optoacoplador rapido 10 Mbit/s', 8, 7.62, 'U', '6N137');
  DILPart('MOC3021 (DIP-6)', 'Interface e comunicacao', 'Optoacoplador com TRIAC (acionar TRIAC)', 6, 7.62, 'U', 'MOC3021');
  DILPart('MOC3041 (DIP-6)', 'Interface e comunicacao', 'Opto TRIAC com deteccao de passagem por zero', 6, 7.62, 'U', 'MOC3041');
  DILPart('TLP250 (DIP-8)', 'Interface e comunicacao', 'Opto driver de gate de IGBT/MOSFET', 8, 7.62, 'U', 'TLP250');
  SOICPart('CH340G (SOIC-16)', 'Interface e comunicacao', 'Conversor USB / serial (cristal 12 MHz)', 16, 5.4, 3.9, 'U', 'CH340G');
  SOICPart('CH340C (SOIC-16)', 'Interface e comunicacao', 'Conversor USB / serial com oscilador interno', 16, 5.4, 3.9, 'U', 'CH340C');
  SOICPart('MAX485 (SOIC-8)', 'Interface e comunicacao', 'Transceptor RS-485 SMD', 8, 5.4, 3.9, 'U', 'MAX485ESA');
  SILModule('Modulo MAX485', 'Modulos', 'Modulo RS-485 MAX485, lado TTL (RO RE DE DI)', 4, 2.54, 44.0, 14.0, -5.0, $3070C8, 'U', 'MAX485');
  SILModule('Modulo CAN MCP2515', 'Modulos', 'Modulo CAN MCP2515 + TJA1050 (INT SCK SI SO CS GND VCC)', 7, 2.54, 44.0, 28.0, -12.0, $3070C8, 'U', 'MCP2515');
  SILModule('Modulo LCD I2C', 'Modulos', 'Adaptador I2C para LCD (PCF8574), lado de controle', 4, 2.54, 42.0, 19.0, -7.5, $1E1E1E, 'U', 'PCF8574');

  { ---------- Sensores ---------- }
  TO92Part('LM35 (TO-92)', 'Sensores', 'Sensor de temperatura analogico 10 mV/C (+VS, OUT, GND)', '+VS', 'OUT', 'GND', 'U', 'LM35');
  TO92Part('DS18B20 (TO-92)', 'Sensores', 'Sensor de temperatura digital 1-Wire (GND, DQ, VDD)', 'GND', 'DQ', 'VDD', 'U', 'DS18B20');
  TO92Part('TMP36 (TO-92)', 'Sensores', 'Sensor de temperatura analogico (+VS, OUT, GND)', '+VS', 'OUT', 'GND', 'U', 'TMP36');
  TO92Part('A3144 (TO-92)', 'Sensores', 'Sensor Hall digital (VCC, GND, OUT)', 'VCC', 'GND', 'OUT', 'U', 'A3144');
  TO92Part('SS49E (TO-92)', 'Sensores', 'Sensor Hall linear (VCC, GND, OUT)', 'VCC', 'GND', 'OUT', 'U', 'SS49E');
  TO92Part('TSOP38238 (receptor IR)', 'Sensores', 'Receptor de controle remoto 38 kHz (OUT, GND, VS)', 'OUT', 'GND', 'VS', 'U', 'TSOP38238');
  SOICPart('ACS712 (SOIC-8)', 'Sensores', 'Sensor de corrente por efeito Hall 5/20/30 A', 8, 5.4, 3.9, 'U', 'ACS712');
  SILModule('MPU6050 (GY-521)', 'Modulos', 'Acelerometro e giroscopio I2C, 8 pinos', 8, 2.54, 21.0, 16.0, -6.5, $3070C8, 'U', 'MPU6050');
  SILModule('BMP280/BME280', 'Modulos', 'Sensor de pressao (e umidade) I2C/SPI, 6 pinos', 6, 2.54, 15.0, 11.5, -4.5, $8A4A1E, 'U', 'BME280');
  SILModule('HC-05/HC-06 Bluetooth', 'Modulos', 'Modulo Bluetooth serial, 6 pinos', 6, 2.54, 37.0, 16.0, -6.5, $3070C8, 'U', 'HC-05');
  SILModule('RC522 RFID', 'Modulos', 'Leitor RFID 13,56 MHz, SPI, 8 pinos', 8, 2.54, 60.0, 40.0, -18.0, $3070C8, 'U', 'RC522');
  SILModule('OLED 0.96 I2C', 'Modulos', 'Display OLED 128 x 64 I2C (GND VCC SCL SDA)', 4, 2.54, 27.0, 27.0, -11.5, $1E1E1E, 'DS', 'SSD1306');
  SILModule('Display TM1637 4 digitos', 'Modulos', 'Display de 4 digitos com TM1637 (CLK DIO VCC GND)', 4, 2.54, 42.0, 24.0, -10.0, $1E1E1E, 'DS', 'TM1637');
  SILModule('Matriz MAX7219', 'Modulos', 'Matriz de LEDs 8 x 8 com MAX7219 (VCC GND DIN CS CLK)', 5, 2.54, 32.0, 32.0, -14.0, $3070C8, 'DS', 'MAX7219');
  SILModule('Modulo cartao SD', 'Modulos', 'Leitor de cartao micro SD, SPI, 6 pinos', 6, 2.54, 42.0, 24.0, -10.0, $3070C8, 'U', 'SD');
  SILModule('Sensor PIR HC-SR501', 'Modulos', 'Sensor de presenca PIR (VCC OUT GND)', 3, 2.54, 32.0, 24.0, 0.0, $2E7D32, 'U', 'HC-SR501');
  SILModule('Encoder KY-040', 'Modulos', 'Encoder rotativo com botao (GND + SW DT CLK)', 5, 2.54, 26.0, 19.0, -8.0, $3070C8, 'SW', 'KY-040');
  SILModule('Joystick analogico', 'Modulos', 'Joystick 2 eixos com botao (GND +5V VRX VRY SW)', 5, 2.54, 34.0, 26.0, -11.5, $1E1E1E, 'U', 'Joystick');
  SILModule('Modulo RTC DS3231', 'Modulos', 'Relogio de tempo real DS3231 com bateria (32K SQW SCL SDA VCC GND)', 6, 2.54, 38.0, 22.0, -9.5, $3070C8, 'U', 'DS3231');
  SILModule('Modulo HX711', 'Modulos', 'Amplificador de celula de carga, lado do microcontrolador (GND DT SCK VCC)', 4, 2.54, 34.0, 20.0, -8.5, $2E7D32, 'U', 'HX711');

  { ---------- Placas de desenvolvimento ---------- }
  Module('Raspberry Pi Pico', 'Raspberry Pi Pico (RP2040), 2 x 20 pinos, fileiras a 17,78 mm', 20, 17.78, 51.0, 21.0, $2E7D32, 'U', 'RP2040');
  Module('STM32 Blue Pill', 'STM32F103C8T6 "Blue Pill", 2 x 20 pinos, fileiras a 15,24 mm', 20, 15.24, 53.0, 22.8, $8A3A1E, 'U', 'STM32F103');
  Module('Arduino Pro Micro', 'Arduino Pro Micro (ATmega32U4), 2 x 12 pinos, fileiras a 15,24 mm', 12, 15.24, 33.0, 18.0, $8A4A1E, 'U', 'ATmega32U4');
  Module('ESP32-CAM', 'ESP32-CAM, 2 x 8 pinos, fileiras a 22,86 mm', 8, 22.86, 40.0, 27.0, $1E1E1E, 'U', 'ESP32-CAM');
  Module('Seeed XIAO', 'Seeed XIAO (SAMD21/ESP32-C3/RP2040), 2 x 7 pinos, fileiras a 15,24 mm', 7, 15.24, 21.0, 17.8, $1E1E1E, 'U', 'XIAO');
  Module('ESP32-C3 SuperMini', 'ESP32-C3 SuperMini, 2 x 8 pinos, fileiras a 15,24 mm', 8, 15.24, 22.5, 18.0, $1E1E1E, 'U', 'ESP32-C3');

  { ---------- Microcontroladores (mais) ---------- }
  DILPart('ATtiny13A (DIP-8)', 'Microcontroladores', 'AVR 8 bits, 1 KB flash', 8, 7.62, 'U', 'ATtiny13A');
  DILPart('ATtiny45 (DIP-8)', 'Microcontroladores', 'AVR 8 bits, 4 KB flash', 8, 7.62, 'U', 'ATtiny45');
  DILPart('ATtiny44 (DIP-14)', 'Microcontroladores', 'AVR 8 bits, 4 KB flash, 12 E/S', 14, 7.62, 'U', 'ATtiny44');
  DILPart('ATmega168 (DIP-28)', 'Microcontroladores', 'AVR 8 bits, 16 KB flash', 28, 7.62, 'U', 'ATmega168');
  DILPart('ATmega644P (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 64 KB flash', 40, 15.24, 'U', 'ATmega644P');
  DILPart('ATmega8535 (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, ADC', 40, 15.24, 'U', 'ATmega8535');
  DILPart('AT89C2051 (DIP-20)', 'Microcontroladores', '8051, 2 KB flash, 15 E/S', 20, 7.62, 'U', 'AT89C2051');
  DILPart('PIC16F690 (DIP-20)', 'Microcontroladores', 'PIC 8 bits, 7 KB flash, ADC, EUSART', 20, 7.62, 'U', 'PIC16F690');
  DILPart('PIC16F648A (DIP-18)', 'Microcontroladores', 'PIC 8 bits, 7 KB flash, UART', 18, 7.62, 'U', 'PIC16F648A');
  DILPart('PIC16F886 (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 14 KB flash, ADC', 28, 7.62, 'U', 'PIC16F886');
  DILPart('PIC16F887 (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 14 KB flash, ADC, 35 E/S', 40, 15.24, 'U', 'PIC16F887');
  DILPart('PIC18F25K22 (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 32 KB flash, 64 MHz', 28, 7.62, 'U', 'PIC18F25K22');
  DILPart('PIC18F45K22 (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 32 KB flash, 64 MHz', 40, 15.24, 'U', 'PIC18F45K22');
  DILPart('PIC12F683 (DIP-8)', 'Microcontroladores', 'PIC 8 bits, 3,5 KB flash, ADC, PWM', 8, 7.62, 'U', 'PIC12F683');
  DILPart('dsPIC30F4011 (DIP-40)', 'Microcontroladores', 'DSC 16 bits para controle de motores', 40, 15.24, 'U', 'dsPIC30F4011');
  DILPart('PIC32MX250 (DIP-28)', 'Microcontroladores', 'PIC 32 bits com USB, 128 KB flash', 28, 7.62, 'U', 'PIC32MX250F128B');
  DILPart('MSP430G2553 (DIP-20)', 'Microcontroladores', 'TI MSP430 16 bits de baixo consumo', 20, 7.62, 'U', 'MSP430G2553');
  DILPart('LPC810 (DIP-8)', 'Microcontroladores', 'ARM Cortex-M0+ LPC810, 4 KB flash', 8, 7.62, 'U', 'LPC810');
  DILPart('STC89C52 (DIP-40)', 'Microcontroladores', '8051 compativel, 8 KB flash', 40, 15.24, 'U', 'STC89C52RC');
  SOICPart('CH32V003 (SOIC-8)', 'Microcontroladores', 'RISC-V 32 bits, 16 KB flash (SOP-8)', 8, 5.4, 3.9, 'U', 'CH32V003J4M6');
  SOICPart('ATtiny85 (SOIC-8)', 'Microcontroladores', 'AVR 8 bits SMD (SOIC-8 largo 208 mil)', 8, 7.4, 5.3, 'U', 'ATtiny85-20SU');
  QFP('ATmega32U4 (TQFP-44)', 'Microcontroladores', 'AVR 8 bits com USB (Leonardo, Pro Micro); pads de 0,3 mm', 11, 0.8, 11.5, 10.0, 'U', 'ATmega32U4-AU');

  { ---------- Memorias (mais) ---------- }
  DILPart('23LC1024 (DIP-8)', 'Memorias', 'SRAM serial SPI 128 KB', 8, 7.62, 'U', '23LC1024');
  DILPart('AT24C32 (DIP-8)', 'Memorias', 'EEPROM serial I2C 4 KB (E2PROM)', 8, 7.62, 'U', 'AT24C32');
  DILPart('FM24C64 (DIP-8)', 'Memorias', 'FRAM serial I2C 8 KB', 8, 7.62, 'U', 'FM24C64');
  DILPart('SST39SF010 (DIP-32)', 'Memorias', 'Flash paralela 128 KB (substitui EPROM)', 32, 15.24, 'U', 'SST39SF010A');
  DILPart('AT28C16 (DIP-24)', 'Memorias', 'EEPROM paralela 2 KB (E2PROM)', 24, 15.24, 'U', 'AT28C16');
  SOICPart('W25Q128 (SOIC-8)', 'Memorias', 'Flash serial SPI 128 Mbit (208 mil)', 8, 7.4, 5.3, 'U', 'W25Q128');
  SOICPart('24LC256 (SOIC-8)', 'Memorias', 'EEPROM serial I2C SMD', 8, 5.4, 3.9, 'U', '24LC256');

  { ---------- Logica (mais) ---------- }
  DILPart('74HC02 (DIP-14)', 'Logica e flip-flops', '4 portas NOR de 2 entradas', 14, 7.62, 'U', '74HC02');
  DILPart('74HC10 (DIP-14)', 'Logica e flip-flops', '3 portas NAND de 3 entradas', 14, 7.62, 'U', '74HC10');
  DILPart('74HC20 (DIP-14)', 'Logica e flip-flops', '2 portas NAND de 4 entradas', 14, 7.62, 'U', '74HC20');
  DILPart('74HC125 (DIP-14)', 'Logica e flip-flops', '4 buffers tri-state', 14, 7.62, 'U', '74HC125');
  DILPart('74HC132 (DIP-14)', 'Logica e flip-flops', '4 portas NAND Schmitt trigger', 14, 7.62, 'U', '74HC132');
  DILPart('74HC151 (DIP-16)', 'Logica e flip-flops', 'Multiplexador 8 para 1', 16, 7.62, 'U', '74HC151');
  DILPart('74HC157 (DIP-16)', 'Logica e flip-flops', '4 multiplexadores 2 para 1', 16, 7.62, 'U', '74HC157');
  DILPart('74HC161 (DIP-16)', 'Logica e flip-flops', 'Contador binario sincrono 4 bits', 16, 7.62, 'U', '74HC161');
  DILPart('74HC193 (DIP-16)', 'Logica e flip-flops', 'Contador crescente/decrescente 4 bits', 16, 7.62, 'U', '74HC193');
  DILPart('74HC164 (DIP-14)', 'Logica e flip-flops', 'Registrador de deslocamento serie-paralelo 8 bits', 14, 7.62, 'U', '74HC164');
  DILPart('74HC283 (DIP-16)', 'Logica e flip-flops', 'Somador completo 4 bits', 16, 7.62, 'U', '74HC283');
  DILPart('74HC4040 (DIP-16)', 'Logica e flip-flops', 'Contador binario de 12 estagios', 16, 7.62, 'U', '74HC4040');
  DILPart('74HC4094 (DIP-16)', 'Logica e flip-flops', 'Registrador de deslocamento com latch', 16, 7.62, 'U', '74HC4094');
  DILPart('74LS47 (DIP-16)', 'Logica e flip-flops', 'Decodificador BCD para 7 segmentos (anodo comum)', 16, 7.62, 'U', '74LS47');
  DILPart('CD4001 (DIP-14)', 'Logica e flip-flops', '4 portas NOR (CMOS 4000)', 14, 7.62, 'U', 'CD4001');
  DILPart('CD4011 (DIP-14)', 'Logica e flip-flops', '4 portas NAND (CMOS 4000)', 14, 7.62, 'U', 'CD4011');
  DILPart('CD4069 (DIP-14)', 'Logica e flip-flops', '6 inversores (CMOS 4000)', 14, 7.62, 'U', 'CD4069');
  DILPart('CD4093 (DIP-14)', 'Logica e flip-flops', '4 NAND Schmitt trigger (CMOS 4000)', 14, 7.62, 'U', 'CD4093');
  DILPart('CD4040 (DIP-16)', 'Logica e flip-flops', 'Contador binario de 12 estagios (CMOS 4000)', 16, 7.62, 'U', 'CD4040');
  DILPart('CD4511 (DIP-16)', 'Logica e flip-flops', 'Decodificador BCD para 7 segmentos com latch (catodo comum)', 16, 7.62, 'U', 'CD4511');
  DILPart('CD4026 (DIP-16)', 'Logica e flip-flops', 'Contador decimal com saida para 7 segmentos', 16, 7.62, 'U', 'CD4026');
  DILPart('CD4046 (DIP-16)', 'Logica e flip-flops', 'PLL com VCO', 16, 7.62, 'U', 'CD4046');
  DILPart('CD4094 (DIP-16)', 'Logica e flip-flops', 'Registrador de deslocamento com latch (CMOS 4000)', 16, 7.62, 'U', 'CD4094');
  SOICPart('74HC595 (SOIC-16)', 'Logica e flip-flops', 'Registrador de deslocamento serie-paralelo SMD', 16, 5.4, 3.9, 'U', '74HC595D');

  { ---------- Conversores AD/DA (mais) ---------- }
  DILPart('MCP3002 (DIP-8)', 'Conversores AD/DA', 'Conversor A/D 10 bits, 2 canais, SPI', 8, 7.62, 'U', 'MCP3002');
  DILPart('MCP3204 (DIP-14)', 'Conversores AD/DA', 'Conversor A/D 12 bits, 4 canais, SPI', 14, 7.62, 'U', 'MCP3204');
  DILPart('MCP4822 (DIP-8)', 'Conversores AD/DA', 'Conversor D/A 12 bits duplo, SPI (MCP4822)', 8, 7.62, 'U', 'MCP4822');
  DILPart('ICL7107 (DIP-40)', 'Conversores AD/DA', 'A/D 3 1/2 digitos com driver de LED (voltimetro)', 40, 15.24, 'U', 'ICL7107');
  DILPart('ICL7106 (DIP-40)', 'Conversores AD/DA', 'A/D 3 1/2 digitos com driver de LCD (multimetro)', 40, 15.24, 'U', 'ICL7106');
  DILPart('TLC549 (DIP-8)', 'Conversores AD/DA', 'Conversor A/D 8 bits serial', 8, 7.62, 'U', 'TLC549');
  DILPart('AD7705 (DIP-16)', 'Conversores AD/DA', 'Conversor A/D sigma-delta 16 bits, 2 canais', 16, 7.62, 'U', 'AD7705');
  DILPart('TDA1543 (DIP-8)', 'Conversores AD/DA', 'Conversor D/A de audio I2S estereo (TDA1543)', 8, 7.62, 'U', 'TDA1543');
  SOICPart('HX711 (SOIC-16)', 'Conversores AD/DA', 'A/D 24 bits para celula de carga', 16, 5.4, 3.9, 'U', 'HX711');

  { ---------- Clock e temporizadores (mais) ---------- }
  DILPart('ICM7555 (DIP-8)', 'Clock e temporizadores', 'Temporizador 555 CMOS de baixo consumo', 8, 7.62, 'U', 'ICM7555');
  DILPart('LM567 (DIP-8)', 'Clock e temporizadores', 'Decodificador de tom (PLL)', 8, 7.62, 'U', 'LM567');
  DILPart('XR2206 (DIP-16)', 'Clock e temporizadores', 'Gerador de funcoes (seno, quadrada, triangular)', 16, 7.62, 'U', 'XR2206');
  DILPart('DS1302 (DIP-8)', 'Clock e temporizadores', 'Relogio de tempo real serial 3 fios', 8, 7.62, 'U', 'DS1302');

  { ---------- Processadores e perifericos (computadores classicos e retro) ---------- }
  DILPart('Z80 CPU (DIP-40)', 'Processadores e perifericos', 'Zilog Z80 / Z84C00, 8 bits (MSX, ZX Spectrum, CP/M)', 40, 15.24, 'U', 'Z84C0010');
  DILPart('Z80 PIO (DIP-40)', 'Processadores e perifericos', 'Z80 PIO: 2 portas paralelas de 8 bits', 40, 15.24, 'U', 'Z84C20');
  DILPart('Z80 CTC (DIP-28)', 'Processadores e perifericos', 'Z80 CTC: 4 contadores/temporizadores', 28, 15.24, 'U', 'Z84C30');
  DILPart('Z80 SIO (DIP-40)', 'Processadores e perifericos', 'Z80 SIO: 2 canais seriais', 40, 15.24, 'U', 'Z84C40');
  DILPart('Z80 DART (DIP-40)', 'Processadores e perifericos', 'Z80 DART: 2 canais seriais assincronos', 40, 15.24, 'U', 'Z84C90');
  DILPart('8080 (DIP-40)', 'Processadores e perifericos', 'Intel 8080A, 8 bits', 40, 15.24, 'U', '8080A');
  DILPart('8085 (DIP-40)', 'Processadores e perifericos', 'Intel 8085, 8 bits (kits didaticos)', 40, 15.24, 'U', '8085A');
  DILPart('8086 (DIP-40)', 'Processadores e perifericos', 'Intel 8086, 16 bits', 40, 15.24, 'U', '8086');
  DILPart('8088 (DIP-40)', 'Processadores e perifericos', 'Intel 8088, 16 bits com barramento de 8 (IBM PC)', 40, 15.24, 'U', '8088');
  DILPart('8087 (DIP-40)', 'Processadores e perifericos', 'Coprocessador matematico 8087', 40, 15.24, 'U', '8087');
  DILPart('V20 / V30 (DIP-40)', 'Processadores e perifericos', 'NEC V20 / V30 (compativeis 8088 / 8086)', 40, 15.24, 'U', 'uPD70108');
  DILPart('8031/8051 (DIP-40)', 'Processadores e perifericos', 'Intel 8031 / 8051 / 8751 (MCS-51)', 40, 15.24, 'U', '8051');
  DILPart('8048 (DIP-40)', 'Processadores e perifericos', 'Intel 8048 / 8748 (MCS-48)', 40, 15.24, 'U', '8048');
  DILPart('6502 (DIP-40)', 'Processadores e perifericos', 'MOS 6502 / WDC 65C02, 8 bits (Apple II, C64, NES)', 40, 15.24, 'U', 'W65C02S');
  DILPart('65C816 (DIP-40)', 'Processadores e perifericos', 'WDC 65C816, 16 bits (SNES, Apple IIgs)', 40, 15.24, 'U', 'W65C816S');
  DILPart('6800 (DIP-40)', 'Processadores e perifericos', 'Motorola 6800, 8 bits', 40, 15.24, 'U', 'MC6800');
  DILPart('6802 (DIP-40)', 'Processadores e perifericos', 'Motorola 6802, 8 bits com RAM e clock', 40, 15.24, 'U', 'MC6802');
  DILPart('6809 (DIP-40)', 'Processadores e perifericos', 'Motorola 6809 / 6309, 8 bits (TRS-80 CoCo)', 40, 15.24, 'U', 'MC6809');
  DILPart('68008 (DIP-48)', 'Processadores e perifericos', 'Motorola 68008, 32 bits com barramento de 8 (Sinclair QL)', 48, 15.24, 'U', 'MC68008');
  DILPart('68000 (DIP-64)', 'Processadores e perifericos', 'Motorola 68000, 16/32 bits (Amiga, Mega Drive), fileiras a 22,86 mm', 64, 22.86, 'U', 'MC68000');
  DILPart('TMS9900 (DIP-64)', 'Processadores e perifericos', 'TI TMS9900, 16 bits (TI-99/4A), fileiras a 22,86 mm', 64, 22.86, 'U', 'TMS9900');
  DILPart('CDP1802 (DIP-40)', 'Processadores e perifericos', 'RCA 1802 COSMAC, 8 bits CMOS', 40, 15.24, 'U', 'CDP1802');
  DILPart('8255 PPI (DIP-40)', 'Processadores e perifericos', 'Interface paralela programavel, 24 E/S', 40, 15.24, 'U', '82C55');
  DILPart('8251 USART (DIP-28)', 'Processadores e perifericos', 'Comunicacao serial programavel', 28, 15.24, 'U', '8251A');
  DILPart('8253/8254 PIT (DIP-24)', 'Processadores e perifericos', '3 contadores/temporizadores programaveis', 24, 15.24, 'U', '82C54');
  DILPart('8259 PIC (DIP-28)', 'Processadores e perifericos', 'Controlador de interrupcoes programavel', 28, 15.24, 'U', '8259A');
  DILPart('8237 DMA (DIP-40)', 'Processadores e perifericos', 'Controlador de DMA de 4 canais', 40, 15.24, 'U', '8237A');
  DILPart('8279 (DIP-40)', 'Processadores e perifericos', 'Interface de teclado e display', 40, 15.24, 'U', '8279');
  DILPart('8284 (DIP-18)', 'Processadores e perifericos', 'Gerador de clock para 8086/8088', 18, 7.62, 'U', '8284A');
  DILPart('8288 (DIP-20)', 'Processadores e perifericos', 'Controlador de barramento 8086/8088', 20, 7.62, 'U', '8288');
  DILPart('16550 UART (DIP-40)', 'Processadores e perifericos', 'UART com FIFO (portas COM do PC)', 40, 15.24, 'U', 'TL16C550');
  DILPart('6522 VIA (DIP-40)', 'Processadores e perifericos', 'Adaptador de interface versatil (2 portas, timers)', 40, 15.24, 'U', 'W65C22');
  DILPart('6551 ACIA (DIP-28)', 'Processadores e perifericos', 'Comunicacao serial assincrona (familia 6502)', 28, 15.24, 'U', 'W65C51');
  DILPart('6821 PIA (DIP-40)', 'Processadores e perifericos', 'Interface paralela (familia 6800)', 40, 15.24, 'U', 'MC6821');
  DILPart('6850 ACIA (DIP-24)', 'Processadores e perifericos', 'Comunicacao serial assincrona (familia 6800)', 24, 15.24, 'U', 'MC6850');
  DILPart('6845 CRTC (DIP-40)', 'Processadores e perifericos', 'Controlador de video CRT', 40, 15.24, 'U', 'MC6845');
  DILPart('TMS9918 VDP (DIP-40)', 'Processadores e perifericos', 'Processador de video (MSX, ColecoVision)', 40, 15.24, 'U', 'TMS9918A');
  DILPart('AY-3-8910 (DIP-40)', 'Processadores e perifericos', 'Gerador de som programavel PSG (MSX, Spectrum 128)', 40, 15.24, 'U', 'AY-3-8910');
  DILPart('YM2149 (DIP-40)', 'Processadores e perifericos', 'Gerador de som PSG compativel AY-3-8910', 40, 15.24, 'U', 'YM2149F');
  DILPart('SN76489 (DIP-16)', 'Processadores e perifericos', 'Gerador de som (Master System, ColecoVision)', 16, 7.62, 'U', 'SN76489AN');
  DILPart('SID 6581/8580 (DIP-28)', 'Processadores e perifericos', 'Sintetizador de som do Commodore 64', 28, 15.24, 'U', 'MOS6581');
  DILPart('GAL16V8 (DIP-20)', 'Processadores e perifericos', 'Logica programavel (decodificacao de enderecos)', 20, 7.62, 'U', 'ATF16V8B');
  DILPart('GAL22V10 (DIP-24)', 'Processadores e perifericos', 'Logica programavel 22V10 (DIP-24 estreito)', 24, 7.62, 'U', 'ATF22V10C');

  { ---------- Soquetes e barras femea ---------- }
  Socket(8, 7.62, False);
  Socket(14, 7.62, False);
  Socket(16, 7.62, False);
  Socket(18, 7.62, False);
  Socket(20, 7.62, False);
  Socket(24, 7.62, False);
  Socket(28, 7.62, False);
  Socket(24, 15.24, False);
  Socket(28, 15.24, False);
  Socket(32, 15.24, False);
  Socket(40, 15.24, False);
  Socket(48, 15.24, False);
  Socket(64, 22.86, False);
  Socket(24, 15.24, True);
  Socket(28, 15.24, True);
  Socket(32, 15.24, True);
  Socket(40, 15.24, True);
  for I := 2 to 10 do FemaleHeader(I, 1);
  FemaleHeader(12, 1);
  FemaleHeader(15, 1);
  FemaleHeader(19, 1);
  FemaleHeader(20, 1);
  FemaleHeader(3, 2);
  FemaleHeader(4, 2);
  FemaleHeader(8, 2);
  FemaleHeader(20, 2);
  F := Add('Soquete TO-5 (3 pinos)', 'Soquetes e barras femea', 'Soquete redondo para transistor/LED, 3 pinos em linha a 2,54 mm', 'J', '');
  F.AddPad('1', -2.54, 0, psSquare, MP_PAD, MP_PAD, 1.0);
  F.AddPad('2', 0, 0, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('3', 2.54, 0, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddRect(-4.0, -1.5, 4.0, 1.5);
  F.SetBody(bkHeader, -4.0, -1.5, 4.0, 1.5, $1E1E1E);
  F := Add('Soquete de cristal HC-49', 'Soquetes e barras femea', 'Soquete de 2 pinos para cristal HC-49, passo 4,88 mm', 'J', '');
  F.AddPad('1', -2.44, 0, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddPad('2', 2.44, 0, psRound, MP_PAD, MP_PAD, 1.0);
  F.AddRect(-4.2, -1.5, 4.2, 1.5);
  F.SetBody(bkHeader, -4.2, -1.5, 4.2, 1.5, $1E1E1E);

  { ---------- Microcontroladores (familias AVR, PIC, 8051, MSP430 e outros) ---------- }
  DILPart('ATmega48/88 (DIP-28)', 'Microcontroladores', 'AVR 8 bits, 4/8 KB flash (pinagem do ATmega328P)', 28, 7.62, 'U', 'ATmega88PA');
  DILPart('ATmega164P/324P (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 16/32 KB flash, 2 UARTs', 40, 15.24, 'U', 'ATmega324PA');
  DILPart('ATmega162 (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 16 KB flash, barramento externo', 40, 15.24, 'U', 'ATmega162');
  DILPart('ATmega8515 (DIP-40)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, barramento externo', 40, 15.24, 'U', 'ATmega8515');
  DILPart('ATmega4809 (DIP-40)', 'Microcontroladores', 'megaAVR 0-series, 48 KB flash (Arduino Nano Every)', 40, 15.24, 'U', 'ATmega4809');
  DILPart('AVR128DA28 (DIP-28)', 'Microcontroladores', 'AVR DA, 128 KB flash, 24 MHz', 28, 7.62, 'U', 'AVR128DA28');
  DILPart('AVR64DD28 (DIP-28)', 'Microcontroladores', 'AVR DD, 64 KB flash, E/S multitensao', 28, 7.62, 'U', 'AVR64DD28');
  DILPart('ATtiny26 (DIP-20)', 'Microcontroladores', 'AVR 8 bits, 2 KB flash, ADC', 20, 7.62, 'U', 'ATtiny26');
  DILPart('ATtiny861 (DIP-20)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, PWM rapido', 20, 7.62, 'U', 'ATtiny861A');
  DILPart('ATtiny88 (DIP-28)', 'Microcontroladores', 'AVR 8 bits, 8 KB flash, 28 pinos', 28, 7.62, 'U', 'ATtiny88');
  DILPart('ATtiny4313 (DIP-20)', 'Microcontroladores', 'AVR 8 bits, 4 KB flash, UART', 20, 7.62, 'U', 'ATtiny4313');
  SOICPart('ATtiny202/402 (SOIC-8)', 'Microcontroladores', 'tinyAVR 0-series, programacao UPDI', 8, 5.4, 3.9, 'U', 'ATtiny402');
  SOICPart('ATtiny412 (SOIC-8)', 'Microcontroladores', 'tinyAVR 1-series, 4 KB flash, UPDI', 8, 5.4, 3.9, 'U', 'ATtiny412');
  SOICPart('ATtiny1614 (SOIC-14)', 'Microcontroladores', 'tinyAVR 1-series, 16 KB flash, UPDI', 14, 5.4, 3.9, 'U', 'ATtiny1614');
  SOICPart('ATtiny3216 (SOIC-20W)', 'Microcontroladores', 'tinyAVR 1-series, 32 KB flash, UPDI', 20, 9.4, 7.5, 'U', 'ATtiny3216');
  QFP('ATmega328PB (TQFP-32)', 'Microcontroladores', 'AVR 8 bits SMD com 2 UARTs; pads de 0,3 mm', 8, 0.8, 8.5, 7.0, 'U', 'ATmega328PB-AU');
  QFP('ATmega644PA (TQFP-44)', 'Microcontroladores', 'AVR 8 bits SMD, 64 KB flash; pads de 0,3 mm', 11, 0.8, 11.5, 10.0, 'U', 'ATmega644PA-AU');
  QFP('LGT8F328P (QFP-32)', 'Microcontroladores', 'Compativel ATmega328P, 32 MHz; pads de 0,3 mm', 8, 0.8, 8.5, 7.0, 'U', 'LGT8F328P');
  DILPart('AT89C51/S51 (DIP-40)', 'Microcontroladores', '8051, 4 KB flash', 40, 15.24, 'U', 'AT89S51');
  DILPart('AT89C4051 (DIP-20)', 'Microcontroladores', '8051, 4 KB flash, 15 E/S', 20, 7.62, 'U', 'AT89C4051');
  DILPart('STC12C5A60S2 (DIP-40)', 'Microcontroladores', '8051 de 1 ciclo, 60 KB flash, ADC', 40, 15.24, 'U', 'STC12C5A60S2');
  DILPart('STC15W408AS (DIP-28)', 'Microcontroladores', '8051 de 1 ciclo, 8 KB flash, oscilador interno', 28, 7.62, 'U', 'STC15W408AS');
  SOICPart('CH552G (SOIC-16)', 'Microcontroladores', '8051 com USB nativo, 16 KB flash', 16, 5.4, 3.9, 'U', 'CH552G');
  DILPart('PIC10F200 (DIP-8)', 'Microcontroladores', 'PIC 8 bits minimo, 256 palavras', 8, 7.62, 'U', 'PIC10F200');
  DILPart('PIC12F629 (DIP-8)', 'Microcontroladores', 'PIC 8 bits, 1,75 KB flash', 8, 7.62, 'U', 'PIC12F629');
  DILPart('PIC12F1840 (DIP-8)', 'Microcontroladores', 'PIC 8 bits melhorado, 7 KB flash, EUSART', 8, 7.62, 'U', 'PIC12F1840');
  DILPart('PIC16F18313 (DIP-8)', 'Microcontroladores', 'PIC 8 bits, 3,5 KB flash, CLC', 8, 7.62, 'U', 'PIC16F18313');
  DILPart('PIC16F676 (DIP-14)', 'Microcontroladores', 'PIC 8 bits, 1,75 KB flash, ADC', 14, 7.62, 'U', 'PIC16F676');
  DILPart('PIC16F1503 (DIP-14)', 'Microcontroladores', 'PIC 8 bits melhorado, 3,5 KB flash', 14, 7.62, 'U', 'PIC16F1503');
  DILPart('PIC16F1827 (DIP-18)', 'Microcontroladores', 'PIC 8 bits melhorado, 7 KB flash', 18, 7.62, 'U', 'PIC16F1827');
  DILPart('PIC16F1847 (DIP-18)', 'Microcontroladores', 'PIC 8 bits melhorado, 14 KB flash', 18, 7.62, 'U', 'PIC16F1847');
  DILPart('PIC16F18446 (DIP-20)', 'Microcontroladores', 'PIC 8 bits, 28 KB flash, ADC2', 20, 7.62, 'U', 'PIC16F18446');
  DILPart('PIC16F1938 (DIP-28)', 'Microcontroladores', 'PIC 8 bits melhorado, 28 KB flash, LCD', 28, 7.62, 'U', 'PIC16F1938');
  DILPart('PIC16F1939 (DIP-40)', 'Microcontroladores', 'PIC 8 bits melhorado, 28 KB flash, LCD', 40, 15.24, 'U', 'PIC16F1939');
  DILPart('PIC18F2520 (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 32 KB flash', 28, 7.62, 'U', 'PIC18F2520');
  DILPart('PIC18F4520 (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 32 KB flash', 40, 15.24, 'U', 'PIC18F4520');
  DILPart('PIC18F2620 (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 64 KB flash', 28, 7.62, 'U', 'PIC18F2620');
  DILPart('PIC18F4620 (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 64 KB flash', 40, 15.24, 'U', 'PIC18F4620');
  DILPart('PIC18F26K22 (DIP-28)', 'Microcontroladores', 'PIC 8 bits, 64 KB flash, 64 MHz', 28, 7.62, 'U', 'PIC18F26K22');
  DILPart('PIC18F46K22 (DIP-40)', 'Microcontroladores', 'PIC 8 bits, 64 KB flash, 64 MHz', 40, 15.24, 'U', 'PIC18F46K22');
  DILPart('PIC18F2455 (DIP-28)', 'Microcontroladores', 'PIC 8 bits com USB, 24 KB flash', 28, 7.62, 'U', 'PIC18F2455');
  DILPart('PIC18F4455 (DIP-40)', 'Microcontroladores', 'PIC 8 bits com USB, 24 KB flash', 40, 15.24, 'U', 'PIC18F4455');
  DILPart('PIC18F2580 (DIP-28)', 'Microcontroladores', 'PIC 8 bits com CAN, 32 KB flash', 28, 7.62, 'U', 'PIC18F2580');
  DILPart('PIC24FJ64GA002 (DIP-28)', 'Microcontroladores', 'PIC 16 bits, 64 KB flash, pinos remapeaveis', 28, 7.62, 'U', 'PIC24FJ64GA002');
  DILPart('dsPIC30F2010 (DIP-28)', 'Microcontroladores', 'DSC 16 bits para controle de motores', 28, 7.62, 'U', 'dsPIC30F2010');
  DILPart('dsPIC33FJ128GP802 (DIP-28)', 'Microcontroladores', 'DSC 16 bits, 128 KB flash, DAC de audio', 28, 7.62, 'U', 'dsPIC33FJ128GP802');
  DILPart('PIC32MX170 (DIP-28)', 'Microcontroladores', 'PIC 32 bits MIPS, 256 KB flash', 28, 7.62, 'U', 'PIC32MX170F256B');
  QFP('PIC18F45K22 (TQFP-44)', 'Microcontroladores', 'PIC 8 bits SMD, 32 KB flash; pads de 0,3 mm', 11, 0.8, 11.5, 10.0, 'U', 'PIC18F45K22-I/PT');
  QFP('PIC16F877A (TQFP-44)', 'Microcontroladores', 'PIC 8 bits SMD, 14 KB flash; pads de 0,3 mm', 11, 0.8, 11.5, 10.0, 'U', 'PIC16F877A-I/PT');
  DILPart('MSP430G2231 (DIP-14)', 'Microcontroladores', 'TI MSP430 16 bits, 2 KB flash', 14, 7.62, 'U', 'MSP430G2231');
  DILPart('MSP430G2452 (DIP-20)', 'Microcontroladores', 'TI MSP430 16 bits, 8 KB flash', 20, 7.62, 'U', 'MSP430G2452');
  DILPart('Propeller P8X32A (DIP-40)', 'Microcontroladores', 'Parallax Propeller, 8 nucleos de 32 bits', 40, 15.24, 'U', 'P8X32A-D40');
  DILPart('Z8F0823 (DIP-20)', 'Microcontroladores', 'Zilog Z8 Encore! XP, 8 KB flash', 20, 7.62, 'U', 'Z8F0823PH');
  DILPart('Z86E04 (DIP-18)', 'Microcontroladores', 'Zilog Z8 OTP, 1 KB', 18, 7.62, 'U', 'Z86E04');
  DILPart('MC68HC11 (DIP-48)', 'Microcontroladores', 'Motorola 68HC11, 8 bits (robotica classica)', 48, 15.24, 'U', 'MC68HC11A1');
  DILPart('MC68HC908 (DIP-16)', 'Microcontroladores', 'Freescale 68HC908, 8 bits, 4 KB flash', 16, 7.62, 'U', 'MC68HC908QY4');
  DILPart('BASIC Stamp 2 (DIP-24)', 'Microcontroladores', 'Modulo Parallax BS2 no formato DIP-24', 24, 15.24, 'U', 'BS2');
  DILPart('Picaxe 08M2 (DIP-8)', 'Microcontroladores', 'PICAXE 8 pinos (programavel em BASIC)', 8, 7.62, 'U', 'PICAXE-08M2');
  DILPart('Picaxe 20M2 (DIP-20)', 'Microcontroladores', 'PICAXE 20 pinos', 20, 7.62, 'U', 'PICAXE-20M2');
  DILPart('ARM LPC1114 (DIP-28)', 'Microcontroladores', 'NXP ARM Cortex-M0, 32 KB flash', 28, 15.24, 'U', 'LPC1114FN28');

  { ---------- Pads e vias ---------- }
  F := Add('Pad redondo', 'Pads e vias', 'Pad avulso 1,8 mm / furo 0,8 mm', '', '');
  F.AddPad('1', 0, 0, psRound, MP_PAD, MP_PAD, MP_DRILL);
  F.SetBody(bkPad, -0.9, -0.9, 0.9, 0.9, 0);
  F := Add('Pad grande', 'Pads e vias', 'Pad avulso 2,5 mm / furo 1,0 mm (fios)', '', '');
  F.AddPad('1', 0, 0, psRound, 2.5, 2.5, 1.0);
  F.SetBody(bkPad, -1.25, -1.25, 1.25, 1.25, 0);
  F := Add('Pad quadrado', 'Pads e vias', 'Pad avulso quadrado 1,8 mm', '', '');
  F.AddPad('1', 0, 0, psSquare, MP_PAD, MP_PAD, MP_DRILL);
  F.SetBody(bkPad, -0.9, -0.9, 0.9, 0.9, 0);
  F := Add('Via', 'Pads e vias', 'Via 1,2 mm / furo 0,6 mm (dupla face)', '', '');
  F.AddPad('1', 0, 0, psRound, 1.2, 1.2, 0.6);
  F.SetBody(bkPad, -0.6, -0.6, 0.6, 0.6, 0);

  { ordem dos grupos na galeria: passivos, semicondutores, CIs por funcao,
    modulos, conectores e o resto; categorias fora da lista ficam no fim }
  for I := High(MP_GROUP_ORDER) downto 0 do
  begin
    K := FCategories.IndexOf(MP_GROUP_ORDER[I]);
    if K > 0 then FCategories.Move(K, 0);
  end;
end;

finalization
  FreeAndNil(GLibrary);
end.
