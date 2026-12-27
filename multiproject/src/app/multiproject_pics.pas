unit multiproject_pics;

{ Imagens das referencias na tela (MA05): abrir com cuidado, guardar a miniatura
  e a conferencia do arquivo, e a vista ampliada com setas.

  O formato e reconhecido pelo conteudo, nao pelo nome. O tamanho em pixels e
  lido antes de abrir: uma imagem pequena no disco pode ocupar gigabytes. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Contnrs, Types, Controls, Graphics, LCLType, aireferencelog, multisuite_controls,
  multiproject_types, multiproject_document, multiproject_refs, multiproject_dpi, multiproject_lang;

type
  TPJPicStore = class
  private type
    TEntry = class
      Path, Hash: string;
      Size, Time: Int64;
      State: TPJRefFile;
      Thumb: TBitmap;            // nil = nao abre
      destructor Destroy; override;
    end;
  private
    FItems: TFPObjectList;
    function Entry(P: TPJProject; const AProjectFile: string; I: Integer): TEntry;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    { miniatura da referencia I; nil se nao houver. Continua desta classe }
    function Thumb(P: TPJProject; const AProjectFile: string; I: Integer): TBitmap;
    function State(P: TPJProject; const AProjectFile: string; I: Integer): TPJRefFile;
  end;

  TPJShown = record
    FileName, Title, Detail: string;
  end;
  TPJShownList = array of TPJShown;

  { a imagem grande, por cima da conversa: setas comparam, Esc volta }
  TPJImageViewer = class(TCustomControl)
  private
    FItems: TPJShownList;
    FIndex: Integer;
    FPic: TBitmap;
    procedure Load;
    function CloseRect: TRect;
    function SideRect(ADelta: Integer): TRect;
  protected
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
  public
    OnClosed: TNotifyEvent;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Open(const AItems: TPJShownList; AIndex: Integer);
    procedure Close;
    procedure Step(ADelta: Integer);
    property Index: Integer read FIndex;
    property Picture: TBitmap read FPic;
  end;

{ abre PNG, JPEG ou BMP, ja virada como a foto foi tirada e reduzida para caber
  em AMax. nil com o motivo }
function PJLoadPicture(const AFile: string; AMax: Integer; out Err: string): TBitmap;
{ so olha o comeco do arquivo }
function PJIsPicture(const AFile: string): Boolean;

implementation

uses FPimage, IntfGraphics, LazUTF8;

const
  THUMB_MAX = 480;
  VIEW_MAX = 1800;
  MAX_PIXELS = 60 * 1000 * 1000;

type
  TPicKind = (pkNone, pkPng, pkJpeg, pkBmp);

{ tipo, tamanho em pixels e a orientacao gravada pela camera (1 a 8) }
function Sniff(S: TStream; out W, H: Int64; out Turn: Integer): TPicKind;
var B: array[0..29] of Byte; N, L, I, Cnt: Integer; M: Byte; Seg: TBytes; Little: Boolean; Off: Int64;

  function Big(K, Len: Integer): Int64;
  var J: Integer;
  begin
    Result := 0;
    for J := 0 to Len - 1 do Result := Result * 256 + B[K + J];
  end;

  function Num(K, Len: Integer): Int64;
  var J: Integer;
  begin
    Result := 0;
    if (K < 0) or (K + Len > Length(Seg)) then Exit;
    for J := 0 to Len - 1 do
      if Little then Result := Result or (Int64(Seg[K + J]) shl (8 * J)) else Result := Result * 256 + Seg[K + J];
  end;

begin
  Result := pkNone; W := 0; H := 0; Turn := 1; B[0] := 0;
  S.Position := 0;
  N := S.Read(B, SizeOf(B));
  if N < 26 then Exit;
  if (Big(0, 4) = $89504E47) and (Big(4, 4) = $0D0A1A0A) then
  begin
    W := Big(16, 4); H := Big(20, 4); Exit(pkPng);
  end;
  if (B[0] = Ord('B')) and (B[1] = Ord('M')) then
  begin
    W := LongInt(LEtoN(PLongWord(@B[18])^)); H := Abs(Int64(LongInt(LEtoN(PLongWord(@B[22])^)))); Exit(pkBmp);
  end;
  if (B[0] <> $FF) or (B[1] <> $D8) then Exit;
  S.Position := 2;
  while S.Read(B, 4) = 4 do
  begin
    if B[0] <> $FF then Exit;
    M := B[1]; L := Big(2, 2) - 2;
    if (M = $FF) then begin S.Position := S.Position - 3; Continue; end;
    if (L < 0) or (M = $DA) then Exit;
    if (M in [$C0..$CF]) and not (M in [$C4, $C8, $CC]) then
    begin
      if S.Read(B, 5) <> 5 then Exit;
      H := Big(1, 2); W := Big(3, 2); Exit(pkJpeg);
    end;
    if (M = $E1) and (L > 20) then
    begin
      SetLength(Seg, L);
      if S.Read(Seg[0], L) <> L then Exit;
      { Exif: a etiqueta $0112 do primeiro diretorio }
      if (Seg[0] = Ord('E')) and (Seg[1] = Ord('x')) and (Seg[2] = Ord('i')) and (Seg[3] = Ord('f')) then
      begin
        Little := Seg[6] = Ord('I');
        Off := 6 + Num(10, 4);
        if Off < L then
        begin
          Cnt := Num(Off, 2);
          for I := 0 to Min(Cnt, 200) - 1 do
            if Num(Off + 2 + 12 * I, 2) = $0112 then
              if Num(Off + 10 + 12 * I, 2) in [1..8] then Turn := Num(Off + 10 + 12 * I, 2);
        end;
      end;
    end
    else S.Position := S.Position + L;
  end;
end;

function PJIsPicture(const AFile: string): Boolean;
var F: TFileStream; W, H: Int64; T: Integer;
begin
  Result := False;
  try
    F := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
    try Result := Sniff(F, W, H, T) <> pkNone; finally F.Free; end;
  except
    on E: EStreamError do Result := False;
  end;
end;

{ 2 a 8: espelhada ou deitada }
procedure Straighten(ABmp: TBitmap; ATurn: Integer);
var A, B: TLazIntfImage; X, Y, NX, NY, W, H: Integer;
begin
  if ATurn < 2 then Exit;
  A := ABmp.CreateIntfImage;
  B := nil;
  try
    W := A.Width; H := A.Height;
    B := TLazIntfImage.Create(0, 0);
    B.DataDescription := A.DataDescription;
    if ATurn >= 5 then B.SetSize(H, W) else B.SetSize(W, H);
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        case ATurn of
          2: begin NX := W - 1 - X; NY := Y; end;
          3: begin NX := W - 1 - X; NY := H - 1 - Y; end;
          4: begin NX := X; NY := H - 1 - Y; end;
          5: begin NX := Y; NY := X; end;
          6: begin NX := H - 1 - Y; NY := X; end;
          7: begin NX := H - 1 - Y; NY := W - 1 - X; end;
          else begin NX := Y; NY := W - 1 - X; end;
        end;
        B.Colors[NX, NY] := A.Colors[X, Y];
      end;
    ABmp.LoadFromIntfImage(B);
  finally
    A.Free; B.Free;
  end;
end;

function PJLoadPicture(const AFile: string; AMax: Integer; out Err: string): TBitmap;
var F: TFileStream; W, H: Int64; Turn: Integer; K: TPicKind; G: TGraphic; Z: Double;
begin
  Result := nil; Err := ''; G := nil;
  try
    F := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
    try
      K := Sniff(F, W, H, Turn);
      if K = pkNone then begin Err := Format(PJT('%s não é PNG, JPEG nem BMP.'), [ExtractFileName(AFile)]); Exit; end;
      if (W <= 0) or (H <= 0) or (W > 65535) or (H > 65535) or (W * H > MAX_PIXELS) then
      begin Err := Format(PJT('%s é grande demais para abrir. Envie uma cópia menor.'), [ExtractFileName(AFile)]); Exit; end;
      case K of
        pkPng: G := TPortableNetworkGraphic.Create;
        pkJpeg: G := TJPEGImage.Create;
        else G := TBitmap.Create;
      end;
      F.Position := 0;
      G.LoadFromStream(F);
    finally
      F.Free;
    end;
    Z := Min(1, AMax / Max(G.Width, G.Height));
    Result := TBitmap.Create;
    Result.PixelFormat := pf24bit;
    Result.SetSize(Max(1, Round(G.Width * Z)), Max(1, Round(G.Height * Z)));
    Result.Canvas.Brush.Color := clWhite;      { transparente vira branco }
    Result.Canvas.FillRect(0, 0, Result.Width, Result.Height);
    Result.Canvas.AntialiasingMode := amOn;
    Result.Canvas.StretchDraw(Rect(0, 0, Result.Width, Result.Height), G);
    Straighten(Result, Turn);
  except
    on E: Exception do
    begin
      FreeAndNil(Result);
      Err := Format(PJT('Não consegui abrir %s. O arquivo pode estar danificado.'), [ExtractFileName(AFile)]);
    end;
  end;
  G.Free;
end;

{ ---------------- miniaturas ---------------- }

destructor TPJPicStore.TEntry.Destroy;
begin
  Thumb.Free;
  inherited Destroy;
end;

constructor TPJPicStore.Create;
begin
  FItems := TFPObjectList.Create(True);
end;

destructor TPJPicStore.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TPJPicStore.Clear;
begin
  FItems.Clear;
end;

{ a conversa e remontada a cada fala: so le o arquivo de novo se ele mudou }
function TPJPicStore.Entry(P: TPJProject; const AProjectFile: string; I: Integer): TEntry;
var F, Err: string; R: TSearchRec; Size, Time: Int64; K: Integer;
begin
  F := PJRefFile(P, AProjectFile, I); Size := -1; Time := -1;
  if (F <> '') and (FindFirst(F, faAnyFile, R) = 0) then begin Size := R.Size; Time := R.Time; FindClose(R); end;
  for K := 0 to FItems.Count - 1 do
  begin
    Result := TEntry(FItems[K]);
    if (Result.Path = F) and (Result.Size = Size) and (Result.Time = Time) and (Result.Hash = P.Refs[I].Hash) then Exit;
  end;
  Result := TEntry.Create;
  FItems.Add(Result);
  Result.Path := F; Result.Hash := P.Refs[I].Hash; Result.Size := Size; Result.Time := Time;
  Result.State := PJRefState(P, AProjectFile, I);
  if Size >= 0 then Result.Thumb := PJLoadPicture(F, THUMB_MAX, Err);
end;

function TPJPicStore.Thumb(P: TPJProject; const AProjectFile: string; I: Integer): TBitmap;
begin
  if P.Refs[I].Kind <> arkImage then Exit(nil);
  Result := Entry(P, AProjectFile, I).Thumb;
end;

function TPJPicStore.State(P: TPJProject; const AProjectFile: string; I: Integer): TPJRefFile;
begin
  if P.Refs[I].Kind <> arkImage then Exit(rfNone);
  Result := Entry(P, AProjectFile, I).State;
end;

{ ---------------- vista ampliada ---------------- }

constructor TPJImageViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True; TabStop := True; Visible := False;
end;

destructor TPJImageViewer.Destroy;
begin
  FPic.Free;
  inherited Destroy;
end;

procedure TPJImageViewer.Load;
var Err: string;
begin
  FreeAndNil(FPic);
  if FIndex <= High(FItems) then FPic := PJLoadPicture(FItems[FIndex].FileName, VIEW_MAX, Err);
  Invalidate;
end;

procedure TPJImageViewer.Open(const AItems: TPJShownList; AIndex: Integer);
begin
  if Length(AItems) = 0 then Exit;
  FItems := AItems; FIndex := EnsureRange(AIndex, 0, High(AItems));
  Load;
  Visible := True; BringToFront;
  if CanFocus then SetFocus;
end;

procedure TPJImageViewer.Close;
begin
  if not Visible then Exit;
  Visible := False;
  FreeAndNil(FPic);
  if Assigned(OnClosed) then OnClosed(Self);
end;

procedure TPJImageViewer.Step(ADelta: Integer);
begin
  if Length(FItems) < 2 then Exit;
  FIndex := (FIndex + ADelta + Length(FItems)) mod Length(FItems);
  Load;
end;

function TPJImageViewer.CloseRect: TRect;
begin
  Result := Bounds(ClientWidth - PJPx(48), PJPx(8), PJPx(40), PJPx(40));
end;

function TPJImageViewer.SideRect(ADelta: Integer): TRect;
begin
  Result := Bounds(PJPx(8), (ClientHeight - PJPx(48)) div 2, PJPx(40), PJPx(48));
  if ADelta > 0 then Types.OffsetRect(Result, ClientWidth - PJPx(56), 0);
end;

procedure TPJImageViewer.Paint;
var R: TRect; Z: Double; W, H, Y: Integer; S: string;

  procedure Sign(const ARect: TRect; const T: string);
  begin
    Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := clSuiteCard; Canvas.Pen.Color := clSuiteBorder;
    Canvas.RoundRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, PJPx(10), PJPx(10));
    Canvas.Font.Assign(Font); Canvas.Font.Size := 14; Canvas.Font.Color := clSuiteText; Canvas.Brush.Style := bsClear;
    Canvas.TextOut((ARect.Left + ARect.Right - Canvas.TextWidth(T)) div 2, (ARect.Top + ARect.Bottom - Canvas.TextHeight(T)) div 2, T);
  end;

  procedure Say(const T: string; ABold: Boolean; AColor: TColor);
  var L: string;
  begin
    if T = '' then Exit;
    Canvas.Font.Assign(Font);
    if Canvas.Font.Size = 0 then Canvas.Font.Size := 10;
    if ABold then Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := AColor; Canvas.Brush.Style := bsClear;
    for L in PJWrap(Canvas, T, ClientWidth - PJPx(32)).Split([#10]) do
    begin Canvas.TextOut(PJPx(16), Y, TrimRight(L)); Inc(Y, Canvas.TextHeight('Ág') + PJPx(2)); end;
  end;

begin
  Canvas.Brush.Style := bsSolid; Canvas.Brush.Color := clSuiteSurface; Canvas.FillRect(ClientRect);
  if FIndex > High(FItems) then Exit;
  R := Rect(PJPx(56), PJPx(56), ClientWidth - PJPx(56), ClientHeight - PJPx(104));
  if (FPic <> nil) and (R.Right > R.Left) and (R.Bottom > R.Top) then
  begin
    Z := Min((R.Right - R.Left) / FPic.Width, (R.Bottom - R.Top) / FPic.Height);
    W := Max(1, Round(FPic.Width * Z)); H := Max(1, Round(FPic.Height * Z));
    Canvas.StretchDraw(Bounds((R.Left + R.Right - W) div 2, (R.Top + R.Bottom - H) div 2, W, H), FPic);
  end;
  Y := PJPx(16);
  S := PJT('Esc volta');
  if Length(FItems) > 1 then
  begin
    S := Format(PJT('%d de %d. Setas para comparar, Esc volta'), [FIndex + 1, Length(FItems)]);
    Sign(SideRect(-1), '‹'); Sign(SideRect(1), '›');
  end;
  Say(S, False, clSuiteMuted);
  Sign(CloseRect, '✕');
  Y := ClientHeight - PJPx(92);
  Say(FItems[FIndex].Title, True, clSuiteText);
  Say(FItems[FIndex].Detail, False, clSuiteMuted);
end;

procedure TPJImageViewer.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_LEFT, VK_UP: begin Step(-1); Key := 0; end;
    VK_RIGHT, VK_DOWN, VK_SPACE: begin Step(1); Key := 0; end;
    VK_ESCAPE, VK_RETURN: begin Key := 0; Close; end;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TPJImageViewer.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if PtInRect(CloseRect, Point(X, Y)) or ((Length(FItems) > 1) and (PtInRect(SideRect(-1), Point(X, Y)) or PtInRect(SideRect(1), Point(X, Y)))) then
    Cursor := crHandPoint else Cursor := crDefault;
end;

procedure TPJImageViewer.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  if PtInRect(CloseRect, Point(X, Y)) then Close
  else if PtInRect(SideRect(-1), Point(X, Y)) then Step(-1)
  else if PtInRect(SideRect(1), Point(X, Y)) then Step(1);
end;

end.
