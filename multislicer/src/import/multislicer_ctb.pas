unit multislicer_ctb;
{$mode objfpc}{$H+}
{ Leitura de arquivos fatiados de resina do CHITUBOX: .ctb e .cbddlp/.photon.

  Formato (inteiros e floats de 32 bits, little-endian), como documentado
  pelo UVtools (ChituboxFile):
  - cabecalho de 112 bytes: magia, versao, mesa X/Y/Z, altura total e de
    camada, exposicoes, camadas de base, resolucao, enderecos das tabelas,
    numero de camadas, tempo de impressao, nivel de suavizacao, PWM e a
    chave de embaralhamento das camadas;
  - tabela de camadas (36 bytes cada): Z, exposicao, espera, endereco e
    tamanho da imagem e pagina (enderecos acima de 4 GB);
  - imagem RLE:
    * CTB: 7 bits de cinza; bit 7 ligado = segue o comprimento da sequencia
      (1 a 4 bytes, prefixo 0/10/110/1110). Com chave <> 0 os bytes da camada
      sao embaralhados por XOR (LayerRleCrypt);
    * CBDDLP: um plano por nivel de suavizacao; bit 7 = pixel aceso, 7 bits
      = comprimento.

  O CTB "criptografado" (magia $12FD0107, CHITUBOX 1.9+ e CTB v4/v5 novos)
  usa AES e nao e lido: converta no UVtools ou exporte como CTB v3/v4 comum.

  Imagem devolvida: ResX*ResY bytes, 0 = apagado, 255 = aceso, linha 0 no
  topo, a mesma convencao da previa de resina do MultiSlicer. }
interface
uses Classes, SysUtils, Math;

const
  CTB_MAGIC_CBDDLP = $12FD0019;
  CTB_MAGIC_CTB = $12FD0086;
  CTB_MAGIC_ENCRYPTED = $12FD0107;

type
  ECtbError = class(Exception);

  TCtbLayer = record
    Z, Exposure, LightOff: Single;
    Address: Int64;
    Size: LongWord;
  end;

  TCtbFile = class
  private
    FFileName: string;
    FMagic, FVersion, FKey: LongWord;
    FBedX, FBedY, FBedZ, FTotalHeight, FLayerHeight: Double;
    FExposure, FBottomExposure, FLightOff: Double;
    FBottomLayers, FResX, FResY, FPrintTime, FAntiAlias: Integer;
    FLayers: array of array of TCtbLayer;  { [nivel AA][camada]; CTB tem um nivel }
    function GetLayerCount: Integer;
    procedure DecodeCtb(Index: Integer; const Data: TBytes; var Img: TBytes);
    procedure DecodeCbddlp(const Data: TBytes; Level: Integer; var Img: TBytes);
    function ReadData(const L: TCtbLayer): TBytes;
  public
    procedure LoadFromFile(const FN: string);
    { imagem da camada (0 = primeira) }
    procedure DecodeLayer(Index: Integer; var Img: TBytes);
    function LayerZ(Index: Integer): Double;
    function LayerExposure(Index: Integer): Double;
    function IsCbddlp: Boolean;
    function FormatName: string;
    property FileName: string read FFileName;
    property Version: LongWord read FVersion;
    property ResX: Integer read FResX;
    property ResY: Integer read FResY;
    property BedX: Double read FBedX;
    property BedY: Double read FBedY;
    property BedZ: Double read FBedZ;
    property TotalHeight: Double read FTotalHeight;
    property LayerHeight: Double read FLayerHeight;
    property Exposure: Double read FExposure;
    property BottomExposure: Double read FBottomExposure;
    property LightOffDelay: Double read FLightOff;
    property BottomLayers: Integer read FBottomLayers;
    property PrintSeconds: Integer read FPrintTime;
    property AntiAlias: Integer read FAntiAlias;
    property LayerCount: Integer read GetLayerCount;
  end;

{ desembaralha/embaralha os bytes de uma camada CTB (a operacao e simetrica) }
procedure CtbLayerCrypt(Seed: LongWord; LayerIndex: Integer; var Data: TBytes);

implementation

type
  TCtbHeader = packed record
    Magic, Version: LongWord;
    BedX, BedY, BedZ: Single;
    Unknown1, Unknown2: LongWord;
    TotalHeight, LayerHeight, Exposure, BottomExposure, LightOff: Single;
    BottomLayers, ResX, ResY: LongWord;
    PreviewLarge, LayerTable, LayerCount, PreviewSmall, PrintTime, Projector: LongWord;
    ParamsOffset, ParamsSize, AntiAlias: LongWord;
    LightPWM, BottomLightPWM: Word;
    Key, SlicerOffset, SlicerSize: LongWord;
  end;

  TCtbLayerDef = packed record
    Z, Exposure, LightOff: Single;
    Address, Size, Page, TableSize, Unknown3, Unknown4: LongWord;
  end;

const
  CTB_PAGE = Int64(4294967296);   { 2^32: enderecos com pagina (CTB v3+) }

{$push}{$Q-}{$R-}
procedure CtbLayerCrypt(Seed: LongWord; LayerIndex: Integer; var Data: TBytes);
var Init, Key: LongWord; I, K: Integer;
begin
  if Seed = 0 then Exit;
  Init := Seed * LongWord($2D83CDAC) + LongWord($D8A83423);
  Key := (LongWord(LayerIndex) * LongWord($1E1530CD) + LongWord($EC3D47CD)) * Init;
  K := 0;
  for I := 0 to High(Data) do
  begin
    Data[I] := Data[I] xor Byte(Key shr (8 * K));
    Inc(K);
    if (K and 3) = 0 then
    begin
      Key := Key + Init;
      K := 0;
    end;
  end;
end;
{$pop}

procedure TCtbFile.LoadFromFile(const FN: string);
var
  F: TFileStream;
  H: TCtbHeader;
  D: TCtbLayerDef;
  I, A, Levels: Integer;
begin
  FFileName := FN;
  FLayers := nil;
  F := TFileStream.Create(FN, fmOpenRead or fmShareDenyWrite);
  try
    if F.Size < SizeOf(H) then raise ECtbError.Create('Arquivo CTB curto demais.');
    F.ReadBuffer(H, SizeOf(H));
    FMagic := LEtoN(H.Magic);
    if FMagic = CTB_MAGIC_ENCRYPTED then
      raise ECtbError.Create('CTB criptografado (CHITUBOX 1.9 ou mais novo) nao e suportado. ' +
        'Converta no UVtools ou exporte do CHITUBOX como CTB v3.');
    if (FMagic <> CTB_MAGIC_CTB) and (FMagic <> CTB_MAGIC_CBDDLP) then
      raise ECtbError.CreateFmt('Nao e um arquivo CTB/CBDDLP (assinatura $%.8x).', [FMagic]);
    FVersion := LEtoN(H.Version);
    FBedX := H.BedX; FBedY := H.BedY; FBedZ := H.BedZ;
    FTotalHeight := H.TotalHeight; FLayerHeight := H.LayerHeight;
    FExposure := H.Exposure; FBottomExposure := H.BottomExposure; FLightOff := H.LightOff;
    FBottomLayers := LEtoN(H.BottomLayers);
    FResX := LEtoN(H.ResX); FResY := LEtoN(H.ResY);
    FPrintTime := LEtoN(H.PrintTime);
    FKey := LEtoN(H.Key);
    FAntiAlias := Max(1, Integer(LEtoN(H.AntiAlias)));
    if (FResX <= 0) or (FResY <= 0) or (FResX > 20000) or (FResY > 20000) then
      raise ECtbError.CreateFmt('Resolucao invalida no CTB: %d x %d.', [FResX, FResY]);
    if (H.LayerCount = 0) or (H.LayerCount > 200000) then
      raise ECtbError.Create('CTB sem camadas.');
    { CBDDLP guarda um plano de imagem por nivel de suavizacao }
    if IsCbddlp then Levels := FAntiAlias else Levels := 1;
    if Int64(H.LayerTable) + Int64(H.LayerCount) * Levels * SizeOf(D) > F.Size then
      raise ECtbError.Create('Tabela de camadas fora do arquivo (CTB corrompido).');
    SetLength(FLayers, Levels, H.LayerCount);
    F.Position := LEtoN(H.LayerTable);
    for A := 0 to Levels - 1 do
      for I := 0 to Integer(H.LayerCount) - 1 do
      begin
        F.ReadBuffer(D, SizeOf(D));
        FLayers[A][I].Z := D.Z;
        FLayers[A][I].Exposure := D.Exposure;
        FLayers[A][I].LightOff := D.LightOff;
        FLayers[A][I].Size := LEtoN(D.Size);
        FLayers[A][I].Address := Int64(LEtoN(D.Address));
        if FVersion >= 3 then
          FLayers[A][I].Address := FLayers[A][I].Address + Int64(LEtoN(D.Page)) * CTB_PAGE;
        if FLayers[A][I].Address + FLayers[A][I].Size > F.Size then
          raise ECtbError.CreateFmt('Camada %d fora do arquivo (CTB corrompido).', [I + 1]);
      end;
  finally
    F.Free;
  end;
end;

function TCtbFile.GetLayerCount: Integer;
begin
  if Length(FLayers) = 0 then Result := 0 else Result := Length(FLayers[0]);
end;

function TCtbFile.IsCbddlp: Boolean;
begin
  Result := FMagic = CTB_MAGIC_CBDDLP;
end;

function TCtbFile.FormatName: string;
begin
  if IsCbddlp then Result := Format('CBDDLP v%d', [FVersion])
  else Result := Format('CTB v%d', [FVersion]);
end;

function TCtbFile.LayerZ(Index: Integer): Double;
begin
  Result := FLayers[0][Index].Z;
end;

function TCtbFile.LayerExposure(Index: Integer): Double;
begin
  Result := FLayers[0][Index].Exposure;
end;

function TCtbFile.ReadData(const L: TCtbLayer): TBytes;
var F: TFileStream;
begin
  Result := nil;
  SetLength(Result, L.Size);
  if L.Size = 0 then Exit;
  F := TFileStream.Create(FFileName, fmOpenRead or fmShareDenyWrite);
  try
    F.Position := L.Address;
    F.ReadBuffer(Result[0], L.Size);
  finally
    F.Free;
  end;
end;

procedure TCtbFile.DecodeCtb(Index: Integer; const Data: TBytes; var Img: TBytes);
var
  I, N, Total, Pix: Integer;
  B, Code: Byte;
  Len: LongWord;
  Grey: Byte;
begin
  Total := Length(Img);
  Pix := 0;
  I := 0;
  N := Length(Data);
  while (I < N) and (Pix < Total) do
  begin
    B := Data[I]; Inc(I);
    Grey := B and $7F;
    Grey := (Grey shl 1) or (Grey and 1);     { 7 bits -> 0..255 }
    Len := 1;
    if (B and $80) <> 0 then
    begin
      if I >= N then Break;
      Code := Data[I]; Inc(I);
      if (Code and $80) = 0 then Len := Code
      else if (Code and $C0) = $80 then
      begin
        if I >= N then Break;
        Len := (LongWord(Code and $3F) shl 8) or Data[I]; Inc(I);
      end
      else if (Code and $E0) = $C0 then
      begin
        if I + 1 >= N then Break;
        Len := (LongWord(Code and $1F) shl 16) or (LongWord(Data[I]) shl 8) or Data[I + 1]; Inc(I, 2);
      end
      else if (Code and $F0) = $E0 then
      begin
        if I + 2 >= N then Break;
        Len := (LongWord(Code and $0F) shl 24) or (LongWord(Data[I]) shl 16) or
          (LongWord(Data[I + 1]) shl 8) or Data[I + 2]; Inc(I, 3);
      end
      else
        raise ECtbError.CreateFmt('RLE invalido na camada %d.', [Index + 1]);
    end;
    if Len > LongWord(Total - Pix) then Len := Total - Pix;
    if Grey <> 0 then FillChar(Img[Pix], Len, Grey);
    Inc(Pix, Len);
  end;
end;

procedure TCtbFile.DecodeCbddlp(const Data: TBytes; Level: Integer; var Img: TBytes);
var I, Pix, Total, Len, K: Integer; B: Byte;
begin
  { conta em quantos niveis o pixel esta aceso; DecodeLayer converte para 0..255 }
  Total := Length(Img);
  Pix := 0;
  for I := 0 to High(Data) do
  begin
    if Pix >= Total then Break;
    B := Data[I];
    Len := Min(B and $7F, Total - Pix);
    if (B and $80) <> 0 then
      for K := Pix to Pix + Len - 1 do Inc(Img[K]);
    Inc(Pix, Len);
  end;
end;

procedure TCtbFile.DecodeLayer(Index: Integer; var Img: TBytes);
var Data: TBytes; A: Integer;
begin
  if (Index < 0) or (Index >= LayerCount) then
    raise ECtbError.CreateFmt('Camada %d nao existe.', [Index + 1]);
  SetLength(Img, FResX * FResY);
  FillChar(Img[0], Length(Img), 0);
  if IsCbddlp then
  begin
    for A := 0 to High(FLayers) do
    begin
      Data := ReadData(FLayers[A][Index]);
      DecodeCbddlp(Data, A, Img);
    end;
    for A := 0 to High(Img) do Img[A] := Img[A] * 255 div Length(FLayers);
  end
  else
  begin
    Data := ReadData(FLayers[0][Index]);
    CtbLayerCrypt(FKey, Index, Data);
    DecodeCtb(Index, Data, Img);
  end;
end;

end.
