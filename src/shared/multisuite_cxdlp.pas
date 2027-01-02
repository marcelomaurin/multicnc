unit multisuite_cxdlp;

{ MultiSuite - gravacao do arquivo .cxdlpv4 das impressoras de resina Creality
  HALOT (o formato que o HALOT BOX e o CHITUBOX exportam para elas).

  Porte para Object Pascal do gravador do ResinDeck (core/formats/cxdlp.cpp,
  licenca MIT, Copyright (c) 2026 Alexandre Pansan,
  https://github.com/alexandre-pansan/ResinDeck). O gravador do ResinDeck
  reescreve byte a byte 27 arquivos reais do HALOT BOX e do CHITUBOX (teste
  "rewritesRealFilesExactly"); a descricao do formato vem do UVtools
  (CrealityCXDLPv4File.cs), sem codigo dele.

  Estrutura (inteiros e floats de 32 bits little-endian, salvo indicado):
  - tamanho da marca (BE) + "CXSW3DV2\0" + versao 4 (BE 16 bits) +
    tamanho do nome (BE) + nome da impressora ("HALOT-R6", "CL-103"...) +\0;
  - cauda do cabecalho (80 bytes): resolucao, mesa, altura, camada,
    camadas de base, enderecos das previas, da tabela de camadas e dos
    parametros, tempo, suavizacao, PWM da luz, cifra (0), bloco extra;
  - previa pequena (120x120) e grande (300x300) em RGB15 com repeticao;
  - parametros (68 bytes) e bloco extra (76 bytes, exposicoes nas palavras 14 e 15);
  - tabela de camadas (40 bytes cada): Z, exposicao, espera, endereco,
    tamanho, area acesa em mm2;
  - cada camada: 44 bytes (elevacao, velocidades, PWM) + imagem em RLE de 7 bits;
  - CRC-32 (refletido, 0xEDB88320, inicio 0, sem xor final) em big-endian. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math;

type
  TCxdlpParams = record
    BottomLiftHeight, BottomLiftSpeed, LiftHeight, LiftSpeed, RetractSpeed: Double; { mm e mm/min }
    VolumeMl, WeightG, Cost: Double;
    BottomLightOff, LightOff: Double;     { s }
    Exposure, BottomExposure: Double;     { s }
  end;

  { imagem RGB de 8 bits por canal, linha a linha }
  TCxdlpRgb = record
    Width, Height: Integer;
    Pixels: TBytes;
  end;

  TCxdlpFile = record
    Printer: string;                  { nome gravado no arquivo: "HALOT-R6", "CL-103"... }
    ResX, ResY: Integer;
    BedX, BedY, BedZ: Double;         { mm }
    LayerHeight: Double;              { mm }
    BottomLayers, PrintTime, AntiAlias: Integer;
    LightPWM, BottomLightPWM: Integer;
    Params: TCxdlpParams;
    PreviewSmall, PreviewLarge: TCxdlpRgb;
    Layers: array of TBytes;          { camadas ja codificadas com CxdlpEncodeRle7 }
  end;

{ RLE de 7 bits: Gray tem Count pixels de 0..255, linha a linha }
function CxdlpEncodeRle7(Gray: PByte; Count: Integer): TBytes;
function CxdlpDecodeRle7(const Rle: TBytes; Count: Integer): TBytes;
function CxdlpRle7LitPixels(const Rle: TBytes): Int64;
function CxdlpEncodeRgb15(const Img: TCxdlpRgb): TBytes;
function CxdlpFooterCrc(const Data: TBytes; Count: Integer): LongWord;
{ bytes do arquivo completo }
function CxdlpBytes(const F: TCxdlpFile): TBytes;
function CxdlpVerifyChecksum(const Data: TBytes): Boolean;
{ imagem de previa reduzida para caber em W x H mantendo a proporcao (media de area) }
function CxdlpScaleRgb(const Src: TCxdlpRgb; W, H: Integer): TCxdlpRgb;

implementation

const
  HEADER_TAIL_SIZE = 80;
  PREVIEW_SIZE = 32;
  PARAMS_SIZE = 68;
  LAYER_DEF_SIZE = 40;
  LAYER_DEF_EX_SIZE = 44;
  EXTRA_SIZE = 76;

type
  TByteBuf = record
    Data: TBytes;
    Len: SizeInt;
  end;

procedure BufNeed(var B: TByteBuf; N: Int64);
var Cap, Need: Int64;
begin
  if N <= 0 then Exit;
  Need := Int64(B.Len) + N;
  if Need <= Int64(Length(B.Data)) then Exit;
  if Need > High(SizeInt) then raise EOutOfMemory.Create('CXDLP: buffer overflow.');
  Cap := Int64(Length(B.Data));
  if Cap < 256 then Cap := 256;
  while Cap < Need do
  begin
    if Cap > High(SizeInt) div 2 then begin Cap := Need; Break; end;
    Cap := Cap * 2;
  end;
  SetLength(B.Data, SizeInt(Cap));
end;

procedure BufByte(var B: TByteBuf; V: Byte); inline;
begin
  BufNeed(B, 1);
  B.Data[B.Len] := V;
  Inc(B.Len);
end;

procedure BufBytes(var B: TByteBuf; const Src: TBytes; Count: SizeInt = -1);
begin
  if Count < 0 then Count := Length(Src);
  if Count <= 0 then Exit;
  BufNeed(B, Count);
  Move(Src[0], B.Data[B.Len], Count);
  Inc(B.Len, Count);
end;

procedure BufU16(var B: TByteBuf; V: Integer);
begin
  BufByte(B, V and $FF);
  BufByte(B, (V shr 8) and $FF);
end;

procedure BufU32(var B: TByteBuf; V: Int64);
var W: LongWord;
begin
  W := LongWord(V);
  BufByte(B, W and $FF); BufByte(B, (W shr 8) and $FF);
  BufByte(B, (W shr 16) and $FF); BufByte(B, (W shr 24) and $FF);
end;

procedure BufBE32(var B: TByteBuf; V: Int64);
var W: LongWord;
begin
  W := LongWord(V);
  BufByte(B, (W shr 24) and $FF); BufByte(B, (W shr 16) and $FF);
  BufByte(B, (W shr 8) and $FF); BufByte(B, W and $FF);
end;

procedure BufF32(var B: TByteBuf; V: Double);
var S: Single; W: LongWord;
begin
  S := V;
  Move(S, W, 4);
  BufU32(B, W);
end;

function BufResult(const B: TByteBuf): TBytes;
begin
  Result := Copy(B.Data, 0, B.Len);
end;

{ ---------------- codificacoes ---------------- }

function CxdlpEncodeRle7(Gray: PByte; Count: Integer): TBytes;
var B: TByteBuf; I, J: Integer; Code: Byte; N: LongWord;
begin
  B := Default(TByteBuf);
  I := 0;
  while I < Count do
  begin
    Code := Gray[I] shr 1;
    J := I;
    while (J < Count) and ((Gray[J] shr 1) = Code) do Inc(J);
    N := J - I;
    if N = 1 then BufByte(B, Code)
    else
    begin
      BufByte(B, Code or $80);
      if N < $80 then BufByte(B, N)
      else if N < $4000 then
      begin
        BufByte(B, $80 or (N shr 8)); BufByte(B, N and $FF);
      end
      else if N < $200000 then
      begin
        BufByte(B, $C0 or (N shr 16)); BufByte(B, (N shr 8) and $FF); BufByte(B, N and $FF);
      end
      else
      begin
        BufByte(B, $E0 or (N shr 24)); BufByte(B, (N shr 16) and $FF);
        BufByte(B, (N shr 8) and $FF); BufByte(B, N and $FF);
      end;
    end;
    I := J;
  end;
  Result := BufResult(B);
end;

{ le um codigo e o tamanho da repeticao; devolve o novo indice }
function Rle7Next(const Rle: TBytes; I: Integer; out Code: Byte; out Stride: Int64): Integer;
var S: LongWord; L: Integer;
  function At(K: Integer): LongWord;
  begin
    if K < L then Result := Rle[K] else Result := 0;
  end;
begin
  L := Length(Rle);
  Code := Rle[I]; Inc(I);
  Stride := 1;
  if (Code and $80) <> 0 then
  begin
    Code := Code and $7F;
    S := At(I);
    if (S and $80) = 0 then begin Stride := S; Inc(I); end
    else if (S and $C0) = $80 then begin Stride := ((S and $3F) shl 8) or At(I + 1); Inc(I, 2); end
    else if (S and $E0) = $C0 then begin Stride := ((S and $1F) shl 16) or (At(I + 1) shl 8) or At(I + 2); Inc(I, 3); end
    else begin Stride := ((S and $0F) shl 24) or (At(I + 1) shl 16) or (At(I + 2) shl 8) or At(I + 3); Inc(I, 4); end;
  end;
  Result := I;
end;

function CxdlpDecodeRle7(const Rle: TBytes; Count: Integer): TBytes;
var I: Integer; Pos, Stop: Int64; Code: Byte; Stride: Int64;
begin
  Result := nil;
  if Count <= 0 then Exit;
  SetLength(Result, Count);
  FillChar(Result[0], Count, 0);
  I := 0; Pos := 0;
  while (I < Length(Rle)) and (Pos < Count) do
  begin
    I := Rle7Next(Rle, I, Code, Stride);
    if Code <> 0 then
    begin
      Stop := Min(Pos + Stride, Int64(Count));
      if Pos < Stop then FillChar(Result[Pos], Stop - Pos, (Code shl 1) or 1);
    end;
    Inc(Pos, Stride);
  end;
end;

function CxdlpRle7LitPixels(const Rle: TBytes): Int64;
var I: Integer; Code: Byte; Stride: Int64;
begin
  Result := 0;
  I := 0;
  while I < Length(Rle) do
  begin
    I := Rle7Next(Rle, I, Code, Stride);
    if Code <> 0 then Inc(Result, Stride);
  end;
end;

function CxdlpEncodeRgb15(const Img: TCxdlpRgb): TBytes;
var Dots: array of Word; B: TByteBuf; N, I, J: Integer; PixelCount, P: Int64;
begin
  B := Default(TByteBuf);
  if (Img.Width < 0) or (Img.Height < 0) then
    raise EArgumentException.Create('CXDLP: dimensoes RGB invalidas.');
  if (Img.Width = 0) or (Img.Height = 0) then Exit(nil);
  PixelCount := Int64(Img.Width) * Int64(Img.Height);
  if (PixelCount > High(Integer) div 3) or (Int64(Length(Img.Pixels)) < PixelCount * 3) then
    raise EArgumentException.Create('CXDLP: buffer RGB insuficiente para Width*Height*3.');
  N := Integer(PixelCount);
  SetLength(Dots, N);
  for I := 0 to N - 1 do
  begin
    P := Int64(I) * 3;
    Dots[I] := ((Img.Pixels[P] shr 3) shl 11) or ((Img.Pixels[P + 1] shr 3) shl 6) or (Img.Pixels[P + 2] shr 3);
  end;
  I := 0;
  while I < N do
  begin
    J := I;
    while (J < N) and (Dots[J] = Dots[I]) and (J - I < $FFF) do Inc(J);
    if J - I = 1 then BufU16(B, Dots[I])
    else
    begin
      { como o CHITUBOX: repeticoes de ate 4095, palavra do tamanho marcada com 0x3000 }
      BufU16(B, Dots[I] or $20);
      BufU16(B, $3000 or (J - I - 1));
    end;
    I := J;
  end;
  Result := BufResult(B);
end;

var
  CrcTable: array[0..255] of LongWord;

procedure InitCrcTable;
var N, K: Integer; C: LongWord;
begin
  for N := 0 to 255 do
  begin
    C := N;
    for K := 0 to 7 do
      if (C and 1) <> 0 then C := $EDB88320 xor (C shr 1) else C := C shr 1;
    CrcTable[N] := C;
  end;
end;

function CxdlpFooterCrc(const Data: TBytes; Count: Integer): LongWord;
var I: Integer;
begin
  Result := 0;
  if Count > Length(Data) then Count := Length(Data);
  for I := 0 to Count - 1 do
    Result := CrcTable[(Result xor Data[I]) and $FF] xor (Result shr 8);
end;

function CxdlpVerifyChecksum(const Data: TBytes): Boolean;
var N: Integer; Stored: LongWord;
begin
  N := Length(Data);
  if N < 4 then Exit(False);
  Stored := (LongWord(Data[N - 4]) shl 24) or (LongWord(Data[N - 3]) shl 16) or
    (LongWord(Data[N - 2]) shl 8) or Data[N - 1];
  Result := CxdlpFooterCrc(Data, N - 4) = Stored;
end;

function CxdlpScaleRgb(const Src: TCxdlpRgb; W, H: Integer): TCxdlpRgb;
var K: Double; X, Y, SX, SY, X0, X1, Y0, Y1, C, Cnt: Integer; Sum: array[0..2] of Int64;
    SrcPixels, DstPixels: Int64;
begin
  Result := Default(TCxdlpRgb);
  if (Src.Width <= 0) or (Src.Height <= 0) or (W <= 0) or (H <= 0) then Exit;
  SrcPixels := Int64(Src.Width) * Int64(Src.Height);
  if (SrcPixels > High(Integer) div 3) or (Int64(Length(Src.Pixels)) < SrcPixels * 3) then Exit;
  K := Min(W / Src.Width, H / Src.Height);
  Result.Width := Max(1, Round(Src.Width * K));
  Result.Height := Max(1, Round(Src.Height * K));
  DstPixels := Int64(Result.Width) * Int64(Result.Height);
  if DstPixels > High(Integer) div 3 then begin Result := Default(TCxdlpRgb); Exit; end;
  SetLength(Result.Pixels, SizeInt(DstPixels * 3));
  for Y := 0 to Result.Height - 1 do
  begin
    Y0 := Trunc(Y * Src.Height / Result.Height);
    Y1 := Max(Y0 + 1, Trunc((Y + 1) * Src.Height / Result.Height));
    for X := 0 to Result.Width - 1 do
    begin
      X0 := Trunc(X * Src.Width / Result.Width);
      X1 := Max(X0 + 1, Trunc((X + 1) * Src.Width / Result.Width));
      Sum[0] := 0; Sum[1] := 0; Sum[2] := 0; Cnt := 0;
      for SY := Y0 to Min(Y1, Src.Height) - 1 do
        for SX := X0 to Min(X1, Src.Width) - 1 do
        begin
          for C := 0 to 2 do Inc(Sum[C], Src.Pixels[(Int64(SY) * Src.Width + SX) * 3 + C]);
          Inc(Cnt);
        end;
      for C := 0 to 2 do
        Result.Pixels[(Int64(Y) * Result.Width + X) * 3 + C] := Sum[C] div Max(1, Cnt);
    end;
  end;
end;

{ ---------------- arquivo ---------------- }

function CxdlpBytes(const F: TCxdlpFile): TBytes;
var
  Body, Tail: TByteBuf; Name: TBytes; TailAt, SmallAt, LargeAt, ParamsAt, ExtraAt, TableAt: Integer;
  Count, N, K: Integer; Address: Int64; Bottom: Boolean; PixelArea: Double; Crc: LongWord;
  Q: TCxdlpParams; Small, Large: TCxdlpRgb;

  function PlacePreview(const Thumb: TCxdlpRgb): Integer;
  var Img: TBytes; I: Integer;
  begin
    Img := CxdlpEncodeRgb15(Thumb);
    Result := Body.Len;
    BufU32(Body, Thumb.Width); BufU32(Body, Thumb.Height);
    BufU32(Body, Result + PREVIEW_SIZE); BufU32(Body, Length(Img));
    for I := 1 to 4 do BufU32(Body, 0);
    BufBytes(Body, Img);
  end;

begin
  if (F.ResX <= 0) or (F.ResY <= 0) then raise Exception.Create('CXDLP: resolucao invalida.');
  if Length(F.Layers) = 0 then raise Exception.Create('CXDLP: trabalho sem camadas.');
  Small := F.PreviewSmall; Large := F.PreviewLarge;
  if (Small.Width = 0) and (Large.Width > 0) then Small := CxdlpScaleRgb(Large, 120, 120);
  if (Large.Width = 0) and (Small.Width > 0) then Large := CxdlpScaleRgb(Small, 300, 300);
  if (Small.Width = 0) or (Large.Width = 0) then raise Exception.Create('CXDLP: previa ausente.');
  Q := F.Params;
  Count := Length(F.Layers);
  SetLength(Name, Length(F.Printer) + 1);
  for K := 1 to Length(F.Printer) do Name[K - 1] := Ord(F.Printer[K]);
  Name[High(Name)] := 0;

  Body := Default(TByteBuf);
  BufBE32(Body, 9);
  for K := 1 to 8 do BufByte(Body, Ord(string('CXSW3DV2')[K]));
  BufByte(Body, 0);
  BufByte(Body, 0); BufByte(Body, 4);              { versao 4, big-endian }
  BufBE32(Body, Length(Name));
  BufBytes(Body, Name);
  TailAt := Body.Len;
  for K := 1 to HEADER_TAIL_SIZE do BufByte(Body, 0);

  SmallAt := PlacePreview(Small);
  LargeAt := PlacePreview(Large);

  ParamsAt := Body.Len;
  BufF32(Body, Q.BottomLiftHeight); BufF32(Body, Q.BottomLiftSpeed);
  BufF32(Body, Q.LiftHeight); BufF32(Body, Q.LiftSpeed); BufF32(Body, Q.RetractSpeed);
  BufF32(Body, Q.VolumeMl); BufF32(Body, Q.WeightG); BufF32(Body, Q.Cost);
  BufF32(Body, Q.BottomLightOff); BufF32(Body, Q.LightOff);
  BufU32(Body, F.BottomLayers);
  BufF32(Body, Q.Exposure); BufF32(Body, Q.BottomExposure);
  for K := 1 to 4 do BufU32(Body, 0);

  ExtraAt := Body.Len;
  for K := 0 to 18 do
    if K = 9 then BufU32(Body, 4)            { sempre 4 nos arquivos do HALOT BOX e do CHITUBOX }
    else if K = 14 then BufF32(Body, Q.BottomExposure)
    else if K = 15 then BufF32(Body, Q.Exposure)
    else BufU32(Body, 0);

  TableAt := Body.Len;
  PixelArea := (F.BedX / F.ResX) * (F.BedY / F.ResY);
  Address := TableAt + Int64(LAYER_DEF_SIZE) * Count;
  for N := 0 to Count - 1 do
  begin
    Bottom := N < F.BottomLayers;
    BufF32(Body, (N + 1) * F.LayerHeight);
    if Bottom then BufF32(Body, Q.BottomExposure) else BufF32(Body, Q.Exposure);
    if Bottom then BufF32(Body, Q.BottomLightOff) else BufF32(Body, Q.LightOff);
    BufU32(Body, Address);
    BufU32(Body, LAYER_DEF_EX_SIZE + Length(F.Layers[N]));
    BufU32(Body, 0); BufU32(Body, 0);
    BufU32(Body, Trunc(CxdlpRle7LitPixels(F.Layers[N]) * PixelArea));  { area acesa em mm2 }
    BufU32(Body, 0); BufU32(Body, 0);
    Inc(Address, LAYER_DEF_EX_SIZE + Length(F.Layers[N]));
  end;
  if Address > High(LongWord) then raise Exception.Create('CXDLP: arquivo maior que 4 GB.');
  BufNeed(Body, Address - Body.Len + 4);
  for N := 0 to Count - 1 do
  begin
    Bottom := N < F.BottomLayers;
    if Bottom then BufF32(Body, Q.BottomLiftHeight) else BufF32(Body, Q.LiftHeight);
    if Bottom then BufF32(Body, Q.BottomLiftSpeed) else BufF32(Body, Q.LiftSpeed);
    BufU32(Body, 0); BufU32(Body, 0);
    BufF32(Body, Q.RetractSpeed);
    for K := 1 to 5 do BufU32(Body, 0);
    if Bottom then BufF32(Body, F.BottomLightPWM) else BufF32(Body, F.LightPWM);
    BufBytes(Body, F.Layers[N]);
  end;

  Tail := Default(TByteBuf);
  BufU16(Tail, F.ResX); BufU16(Tail, F.ResY);
  BufF32(Tail, F.BedX); BufF32(Tail, F.BedY); BufF32(Tail, F.BedZ);
  BufF32(Tail, Count * F.LayerHeight); BufF32(Tail, F.LayerHeight);
  BufU32(Tail, F.BottomLayers); BufU32(Tail, SmallAt); BufU32(Tail, TableAt); BufU32(Tail, Count);
  BufU32(Tail, LargeAt); BufU32(Tail, F.PrintTime); BufU32(Tail, 0); BufU32(Tail, ParamsAt); BufU32(Tail, PARAMS_SIZE);
  BufU32(Tail, F.AntiAlias); BufU16(Tail, F.LightPWM); BufU16(Tail, F.BottomLightPWM);
  BufU32(Tail, 0); BufU32(Tail, ExtraAt); BufU32(Tail, EXTRA_SIZE);
  Move(Tail.Data[0], Body.Data[TailAt], HEADER_TAIL_SIZE);

  Crc := CxdlpFooterCrc(Body.Data, Body.Len);
  BufBE32(Body, Crc);
  Result := BufResult(Body);
end;

initialization
  InitCrcTable;
end.
