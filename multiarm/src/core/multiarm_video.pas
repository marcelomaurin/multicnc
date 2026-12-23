unit multiarm_video;

{ Grava a imagem da camera em AVI (Motion JPEG), sem programa externo.

  A tela so entrega o quadro (AddFrame); comprimir e gravar ficam em uma linha
  propria, para nao atrasar o robo nem a vigia. O tempo do video e o tempo real:
  quando falta quadro, o anterior e repetido. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, syncobjs, airobot_objects, multiarm_gemini;

type
  TMAVideoItem = class
    Image: TAIVisionImage;
    TimeMs: QWord;
    destructor Destroy; override;
  end;

  TMAVideoRecorder = class(TThread)
  private
    FFileName: string;
    FStream: TFileStream;
    FLock: TCriticalSection;
    FWake: TEvent;
    FQueue: TList;
    FWidth, FHeight, FFps, FFrames: Integer;
    FMaxBytes: Int64;
    FStartMs: QWord;
    FIndex: array of LongWord;      // posicao e tamanho de cada quadro
    FPrevious: RawByteString;
    FError: string;
    FBroken: Boolean;
    FMoviPos: Int64;
    procedure W32(V: LongWord);
    procedure W16(V: Word);
    procedure Tag(const S: RawByteString);
    procedure WriteHeader;
    procedure WriteFrame(const AJpeg: RawByteString);
    procedure Take(AItem: TMAVideoItem);
    procedure CloseFile;
    function GetBroken: Boolean;
  protected
    procedure Execute; override;
  public
    { cria o arquivo; excecao se a pasta nao deixar }
    constructor Create(const AFileName: string; AWidth, AHeight, AFps: Integer; ANow: QWord);
    destructor Destroy; override;
    { copia o quadro; False se a gravacao parou ou a fila esta cheia }
    function AddFrame(AImage: TAIVisionImage; ANow: QWord): Boolean;
    { grava o que esta na fila e fecha o arquivo; False com LastError se algo falhou }
    function Finish: Boolean;
    property FileName: string read FFileName;
    property Frames: Integer read FFrames;
    property Fps: Integer read FFps;
    property MaxBytes: Int64 read FMaxBytes write FMaxBytes;
    { disco cheio, limite do arquivo ou outro erro: chame Finish }
    property Broken: Boolean read GetBroken;
    property LastError: string read FError;
  end;

implementation

const
  QUEUE_LIMIT = 20;
  JPEG_QUALITY = 85;

destructor TMAVideoItem.Destroy;
begin
  Image.Free;
  inherited Destroy;
end;

constructor TMAVideoRecorder.Create(const AFileName: string; AWidth, AHeight, AFps: Integer; ANow: QWord);
begin
  FFileName := AFileName;
  FWidth := AWidth; FHeight := AHeight; FFps := Max(1, AFps);
  FStartMs := ANow;
  FMaxBytes := 1900 * Int64(1024 * 1024);   // o formato AVI simples vai ate 2 GB
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FQueue := TList.Create;
  FStream := TFileStream.Create(AFileName, fmCreate);
  WriteHeader;
  inherited Create(False);
end;

destructor TMAVideoRecorder.Destroy;
var I: Integer;
begin
  if FStream <> nil then Finish;
  inherited Destroy;
  if FQueue <> nil then
    for I := 0 to FQueue.Count - 1 do TObject(FQueue[I]).Free;
  FQueue.Free; FWake.Free; FLock.Free;
end;

procedure TMAVideoRecorder.W32(V: LongWord);
begin
  V := NtoLE(V);
  FStream.WriteBuffer(V, 4);
end;

procedure TMAVideoRecorder.W16(V: Word);
begin
  V := NtoLE(V);
  FStream.WriteBuffer(V, 2);
end;

procedure TMAVideoRecorder.Tag(const S: RawByteString);
begin
  FStream.WriteBuffer(S[1], 4);
end;

{ os tamanhos que ainda nao se conhecem ficam em zero e CloseFile preenche }
procedure TMAVideoRecorder.WriteHeader;
var I: Integer;
begin
  Tag('RIFF'); W32(0); Tag('AVI ');
  Tag('LIST'); W32(4 + 8 + 56 + 12 + 8 + 56 + 8 + 40); Tag('hdrl');
  Tag('avih'); W32(56);
  W32(1000000 div FFps); W32(0); W32(0); W32($10);   // tem indice
  W32(FFrames); W32(0); W32(1); W32(0); W32(FWidth); W32(FHeight);
  for I := 1 to 4 do W32(0);
  Tag('LIST'); W32(4 + 8 + 56 + 8 + 40); Tag('strl');
  Tag('strh'); W32(56);
  Tag('vids'); Tag('MJPG'); W32(0); W32(0); W32(0);
  W32(1); W32(FFps); W32(0); W32(FFrames); W32(0); W32($FFFFFFFF); W32(0);
  W16(0); W16(0); W16(FWidth); W16(FHeight);
  Tag('strf'); W32(40);
  W32(40); W32(FWidth); W32(FHeight); W16(1); W16(24); Tag('MJPG'); W32(FWidth * FHeight * 3);
  W32(0); W32(0); W32(0); W32(0);
  Tag('LIST'); FMoviPos := FStream.Position; W32(0); Tag('movi');
end;

procedure TMAVideoRecorder.WriteFrame(const AJpeg: RawByteString);
const Zero: Byte = 0;
var N: Integer;
begin
  N := Length(FIndex);
  if FFrames * 2 >= N then SetLength(FIndex, Max(1024, N * 2));
  FIndex[FFrames * 2] := FStream.Position - (FMoviPos + 4);
  FIndex[FFrames * 2 + 1] := Length(AJpeg);
  Tag('00dc'); W32(Length(AJpeg));
  FStream.WriteBuffer(AJpeg[1], Length(AJpeg));
  if Odd(Length(AJpeg)) then FStream.WriteBuffer(Zero, 1);
  Inc(FFrames);
end;

procedure TMAVideoRecorder.Take(AItem: TMAVideoItem);
var Slot: Int64; J: RawByteString;
begin
  if FBroken then Exit;
  if FStream.Position + Int64(FFrames) * 16 > FMaxBytes then
  begin
    FError := 'O video chegou ao tamanho maximo.';
    FBroken := True;
    Exit;
  end;
  Slot := Int64(AItem.TimeMs - FStartMs) * FFps div 1000;
  if Slot < FFrames then Exit;     // ja ha quadro para este instante
  J := ImageToJPEG(AItem.Image, JPEG_QUALITY);
  if J = '' then Exit;
  if FPrevious = '' then FPrevious := J;
  while FFrames < Slot do WriteFrame(FPrevious);
  WriteFrame(J);
  FPrevious := J;
end;

procedure TMAVideoRecorder.Execute;
var Item: TMAVideoItem; Last: Boolean;
begin
  repeat
    Last := Terminated;
    Item := nil;
    FLock.Acquire;
    try
      if FQueue.Count > 0 then
      begin
        Item := TMAVideoItem(FQueue[0]);
        FQueue.Delete(0);
      end;
    finally FLock.Release; end;
    if Item = nil then
    begin
      if Last then Break;
      FWake.WaitFor(200);
      Continue;
    end;
    try
      try
        Take(Item);
      except
        on E: Exception do begin FError := E.Message; FBroken := True; end;
      end;
    finally Item.Free; end;
  until False;
end;

procedure TMAVideoRecorder.CloseFile;
var I: Integer; MoviEnd, Total: Int64;
begin
  MoviEnd := FStream.Position;
  Tag('idx1'); W32(FFrames * 16);
  for I := 0 to FFrames - 1 do
  begin
    Tag('00dc'); W32($10); W32(FIndex[I * 2]); W32(FIndex[I * 2 + 1]);
  end;
  Total := FStream.Position;
  FStream.Position := 0;
  WriteHeader;
  FStream.Position := 4; W32(Total - 8);
  FStream.Position := FMoviPos; W32(MoviEnd - FMoviPos - 4);
end;

function TMAVideoRecorder.GetBroken: Boolean;
begin
  Result := FBroken;
end;

function TMAVideoRecorder.AddFrame(AImage: TAIVisionImage; ANow: QWord): Boolean;
var Item: TMAVideoItem;
begin
  Result := False;
  if FBroken or (FStream = nil) or (AImage = nil) or (AImage.Width <> FWidth) or (AImage.Height <> FHeight) then Exit;
  FLock.Acquire;
  try
    if FQueue.Count >= QUEUE_LIMIT then Exit;
    Item := TMAVideoItem.Create;
    Item.Image := TAIVisionImage.Create(0, 0);
    Item.Image.Assign(AImage);
    Item.TimeMs := Max(ANow, FStartMs);
    FQueue.Add(Item);
  finally FLock.Release; end;
  FWake.SetEvent;
  Result := True;
end;

function TMAVideoRecorder.Finish: Boolean;
begin
  if FStream <> nil then
  begin
    Terminate;
    FWake.SetEvent;
    WaitFor;
    try
      try
        CloseFile;
      except
        on E: Exception do FError := E.Message;
      end;
    finally FreeAndNil(FStream); end;
    if FFrames = 0 then
    begin
      SysUtils.DeleteFile(FFileName);
      if FError = '' then FError := 'A camera nao mandou imagem nova.';
    end;
  end;
  Result := (FError = '') and (FFrames > 0);
end;

end.
