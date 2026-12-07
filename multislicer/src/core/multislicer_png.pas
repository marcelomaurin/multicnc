unit multislicer_png;

{ Gravador PNG em tons de cinza (8 bits, sem filtro) e leitor do cabecalho.
  As camadas de uma impressora de resina chegam a 11520 x 5120 pixels: o
  TFPMemoryImage gastaria 8 bytes por pixel, entao a imagem vai direto do
  buffer de bytes para o zlib. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, zstream, crc;

{ Pixels: Width*Height bytes, linha 0 = topo da imagem. }
procedure WriteGrayPNG(Dest: TStream; const Pixels: array of Byte; Width, Height: Integer;
  Fast: Boolean = True);
procedure SaveGrayPNG(const FileName: string; const Pixels: array of Byte; Width, Height: Integer;
  Fast: Boolean = True);
{ le largura, altura e tipo de cor do IHDR; False se nao for PNG }
function ReadPNGHeader(Src: TStream; out Width, Height: Integer; out ColorType, BitDepth: Byte): Boolean;
{ decodifica um PNG cinza 8 bits sem entrelacamento (o que WriteGrayPNG grava) }
function ReadGrayPNG(Src: TStream; out Pixels: TBytes; out Width, Height: Integer): Boolean;

implementation

const
  PNG_SIG: array[0..7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);

procedure PutBE32(Dest: TStream; V: LongWord);
var B: array[0..3] of Byte;
begin
  B[0] := (V shr 24) and $FF; B[1] := (V shr 16) and $FF;
  B[2] := (V shr 8) and $FF; B[3] := V and $FF;
  Dest.WriteBuffer(B, 4);
end;

function GetBE32(Src: TStream): LongWord;
var B: array[0..3] of Byte;
begin
  Src.ReadBuffer(B, 4);
  Result := (LongWord(B[0]) shl 24) or (LongWord(B[1]) shl 16) or (LongWord(B[2]) shl 8) or B[3];
end;

procedure WriteChunk(Dest: TStream; const AType: AnsiString; Data: PByte; Len: LongWord);
var C: LongWord;
begin
  PutBE32(Dest, Len);
  Dest.WriteBuffer(AType[1], 4);
  C := crc32(0, nil, 0);
  C := crc32(C, PByte(@AType[1]), 4);
  if Len > 0 then
  begin
    Dest.WriteBuffer(Data^, Len);
    C := crc32(C, Data, Len);
  end;
  PutBE32(Dest, C);
end;

procedure WriteGrayPNG(Dest: TStream; const Pixels: array of Byte; Width, Height: Integer; Fast: Boolean);
var
  Hdr: array[0..12] of Byte;
  Raw: TMemoryStream;
  Z: TCompressionStream;
  Y: Integer;
  F: Byte;
  Level: TCompressionLevel;
begin
  if (Width <= 0) or (Height <= 0) or (Length(Pixels) < Width * Height) then
    raise Exception.Create('Imagem PNG invalida.');
  Dest.WriteBuffer(PNG_SIG, 8);
  Hdr[0] := (Width shr 24) and $FF; Hdr[1] := (Width shr 16) and $FF;
  Hdr[2] := (Width shr 8) and $FF; Hdr[3] := Width and $FF;
  Hdr[4] := (Height shr 24) and $FF; Hdr[5] := (Height shr 16) and $FF;
  Hdr[6] := (Height shr 8) and $FF; Hdr[7] := Height and $FF;
  Hdr[8] := 8;   { bits por amostra }
  Hdr[9] := 0;   { tons de cinza }
  Hdr[10] := 0; Hdr[11] := 0; Hdr[12] := 0;
  WriteChunk(Dest, 'IHDR', @Hdr[0], 13);
  if Fast then Level := clfastest else Level := cldefault;
  Raw := TMemoryStream.Create;
  try
    Z := TCompressionStream.Create(Level, Raw);
    try
      F := 0;
      for Y := 0 to Height - 1 do
      begin
        Z.WriteBuffer(F, 1);
        Z.WriteBuffer(Pixels[Y * Width], Width);
      end;
    finally
      Z.Free;
    end;
    WriteChunk(Dest, 'IDAT', Raw.Memory, Raw.Size);
  finally
    Raw.Free;
  end;
  WriteChunk(Dest, 'IEND', nil, 0);
end;

procedure SaveGrayPNG(const FileName: string; const Pixels: array of Byte; Width, Height: Integer; Fast: Boolean);
var FS: TFileStream;
begin
  FS := TFileStream.Create(FileName, fmCreate);
  try
    WriteGrayPNG(FS, Pixels, Width, Height, Fast);
  finally
    FS.Free;
  end;
end;

function ReadPNGHeader(Src: TStream; out Width, Height: Integer; out ColorType, BitDepth: Byte): Boolean;
var Sig: array[0..7] of Byte; T: array[0..3] of AnsiChar; Len: LongWord; I: Integer; B: array[0..4] of Byte;
begin
  Result := False; Width := 0; Height := 0; ColorType := 0; BitDepth := 0;
  try
    Src.ReadBuffer(Sig, 8);
    for I := 0 to 7 do if Sig[I] <> PNG_SIG[I] then Exit;
    Len := GetBE32(Src);
    Src.ReadBuffer(T, 4);
    if (T <> 'IHDR') or (Len <> 13) then Exit;
    Width := GetBE32(Src);
    Height := GetBE32(Src);
    Src.ReadBuffer(B, 5);
    BitDepth := B[0]; ColorType := B[1];
    Result := (Width > 0) and (Height > 0);
  except
    Result := False;
  end;
end;

function ReadGrayPNG(Src: TStream; out Pixels: TBytes; out Width, Height: Integer): Boolean;
var
  CT, BD: Byte; Len: LongWord; T: array[0..3] of AnsiChar;
  IDat: TMemoryStream; Z: TDecompressionStream; Row: TBytes; Y, X: Integer; F: Byte;
  Prev: TBytes; A, B, C, P, PA, PB, PC: Integer;
begin
  Result := False; Pixels := nil;
  if not ReadPNGHeader(Src, Width, Height, CT, BD) then Exit;
  if (CT <> 0) or (BD <> 8) then Exit;
  Src.Seek(4, soCurrent); { crc do IHDR }
  IDat := TMemoryStream.Create;
  try
    while Src.Position < Src.Size do
    begin
      Len := GetBE32(Src);
      Src.ReadBuffer(T, 4);
      if T = 'IDAT' then IDat.CopyFrom(Src, Len) else Src.Seek(Len, soCurrent);
      Src.Seek(4, soCurrent);
      if T = 'IEND' then Break;
    end;
    IDat.Position := 0;
    SetLength(Pixels, Width * Height);
    SetLength(Row, Width); SetLength(Prev, Width);
    FillChar(Prev[0], Width, 0);
    Z := TDecompressionStream.Create(IDat);
    try
      for Y := 0 to Height - 1 do
      begin
        Z.ReadBuffer(F, 1);
        Z.ReadBuffer(Row[0], Width);
        for X := 0 to Width - 1 do
        begin
          if X > 0 then A := Row[X - 1] else A := 0;
          B := Prev[X];
          if X > 0 then C := Prev[X - 1] else C := 0;
          case F of
            1: Row[X] := Byte(Row[X] + A);
            2: Row[X] := Byte(Row[X] + B);
            3: Row[X] := Byte(Row[X] + (A + B) div 2);
            4: begin
                 P := A + B - C; PA := Abs(P - A); PB := Abs(P - B); PC := Abs(P - C);
                 if (PA <= PB) and (PA <= PC) then Row[X] := Byte(Row[X] + A)
                 else if PB <= PC then Row[X] := Byte(Row[X] + B)
                 else Row[X] := Byte(Row[X] + C);
               end;
          end;
        end;
        Move(Row[0], Pixels[Y * Width], Width);
        Move(Row[0], Prev[0], Width);
      end;
    finally
      Z.Free;
    end;
    Result := True;
  finally
    IDat.Free;
  end;
end;

end.
