unit multicad_meshimport;

{ MultiCAD - leitura de malhas de outros programas: STL (texto e binario),
  OBJ, PLY (texto e binario little-endian), OFF e 3MF.

  A malha vira um TCadMesh com os triangulos agrupados por plano: triangulos
  coplanares (mesma normal e mesma distancia da origem) formam uma face com
  nome "<prefixo>/f<n>", para receber esbocos, cortes e medidas. Depois o
  rebuild transforma a malha em solido pelo OpenCascade (mcad_from_mesh),
  quando ele esta disponivel e a malha nao e grande demais.

  Eixos: STL, OBJ, PLY, OFF e 3MF costumam vir com Z para cima (impressoras e
  a maior parte dos CADs); o MultiCAD usa Y para cima. Com ZUp = True o ponto
  (x, y, z) entra como (x, z, -y), o inverso da exportacao STL padrao
  ("Y do modelo -> Z"). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, SysUtils, multicad_types, multicad_mesh;

type
  TCadVec3Array = array of TCadVec3;

const
  CAD_MESH_IMPORT_EXTS: array[0..4] of string = ('stl', 'obj', 'ply', 'off', '3mf');

{ True quando a extensao e de malha }
function CadIsMeshFile(const AFileName: string): Boolean;
{ Le o arquivo; levanta Exception com a causa. Unidades do 3MF sao convertidas para mm. }
function CadReadMeshFile(const AFileName, APrefix: string; AZUp: Boolean): TCadMesh;
{ Triangulos lidos (3 pontos cada), sem agrupar; para os testes }
function CadReadMeshTriangles(const AFileName: string): TCadVec3Array;

implementation

uses Math, StrUtils, zipper, DOM, XMLRead;

function CadIsMeshFile(const AFileName: string): Boolean;
var E: string; I: Integer;
begin
  E := LowerCase(Copy(ExtractFileExt(AFileName), 2, MaxInt));
  for I := 0 to High(CAD_MESH_IMPORT_EXTS) do
    if E = CAD_MESH_IMPORT_EXTS[I] then Exit(True);
  Result := False;
end;

type
  TTriList = record
    P: TCadVec3Array;
    N: Integer;
  end;

procedure AddTri(var L: TTriList; const A, B, C: TCadVec3);
begin
  if L.N + 3 > Length(L.P) then SetLength(L.P, Max(96, Length(L.P) * 2));
  L.P[L.N] := A; L.P[L.N + 1] := B; L.P[L.N + 2] := C;
  Inc(L.N, 3);
end;

{ poligono convexo/simples em leque }
procedure AddPoly(var L: TTriList; const Pts: TCadVec3Array; Count: Integer);
var I: Integer;
begin
  for I := 1 to Count - 2 do AddTri(L, Pts[0], Pts[I], Pts[I + 1]);
end;

function Num(const S: string): Double;
var FS: TFormatSettings; Code: Integer;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  Val(S, Result, Code);
  if Code <> 0 then
    if not TryStrToFloat(S, Result, FS) then
      raise Exception.Create('Número inválido no arquivo: "' + Copy(S, 1, 30) + '"');
  if IsNan(Result) or IsInfinite(Result) or (Abs(Result) > 1e9) then
    raise Exception.Create('Coordenada inválida no arquivo.');
end;

function LoadBytes(const FN: string): TBytes;
var F: TFileStream;
begin
  Result := nil;
  F := TFileStream.Create(FN, fmOpenRead or fmShareDenyWrite);
  try
    if F.Size > 1024 * 1024 * 1024 then raise Exception.Create('Arquivo maior que 1 GB.');
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

{ palavras separadas por espaco/tab }
procedure SplitWords(const S: string; W: TStrings);
var I, St: Integer;
begin
  W.Clear;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and (S[I] in [' ', #9, #13]) do Inc(I);
    St := I;
    while (I <= Length(S)) and not (S[I] in [' ', #9, #13]) do Inc(I);
    if I > St then W.Add(Copy(S, St, I - St));
  end;
end;

function F32(const D: TBytes; At: Integer): Double;
var W: LongWord; S: Single;
begin
  W := LongWord(D[At]) or (LongWord(D[At + 1]) shl 8) or (LongWord(D[At + 2]) shl 16) or (LongWord(D[At + 3]) shl 24);
  Move(W, S, 4);
  Result := S;
  if IsNan(Result) or IsInfinite(Result) or (Abs(Result) > 1e9) then
    raise Exception.Create('Coordenada inválida no arquivo.');
end;

{ ---------------- STL ---------------- }

procedure ReadSTL(const D: TBytes; var L: TTriList);
var
  N, I, At: Integer; Txt: TStringList; W: TStringList; Pts: TCadVec3Array; K: Integer; Head: string;
begin
  if Length(D) >= 84 then
  begin
    N := Integer(LongWord(D[80]) or (LongWord(D[81]) shl 8) or (LongWord(D[82]) shl 16) or (LongWord(D[83]) shl 24));
    if (N >= 0) and (Int64(84) + Int64(N) * 50 = Length(D)) then
    begin
      for I := 0 to N - 1 do
      begin
        At := 84 + I * 50 + 12;
        AddTri(L, V3(F32(D, At), F32(D, At + 4), F32(D, At + 8)),
          V3(F32(D, At + 12), F32(D, At + 16), F32(D, At + 20)),
          V3(F32(D, At + 24), F32(D, At + 28), F32(D, At + 32)));
      end;
      Exit;
    end;
  end;
  SetLength(Head, Min(5, Length(D)));
  if Length(Head) > 0 then Move(D[0], Head[1], Length(Head));
  if not SameText(Head, 'solid') then raise Exception.Create('STL inválido (nem binário nem texto).');
  Txt := TStringList.Create; W := TStringList.Create;
  try
    SetLength(Head, Length(D));
    Move(D[0], Head[1], Length(D));
    Txt.Text := Head;
    SetLength(Pts, 3); K := 0;
    for I := 0 to Txt.Count - 1 do
    begin
      SplitWords(Txt[I], W);
      if (W.Count = 4) and SameText(W[0], 'vertex') then
      begin
        if K < 3 then Pts[K] := V3(Num(W[1]), Num(W[2]), Num(W[3]));
        Inc(K);
      end
      else if (W.Count >= 1) and SameText(W[0], 'endloop') then
      begin
        if K = 3 then AddTri(L, Pts[0], Pts[1], Pts[2]);
        K := 0;
      end;
    end;
  finally
    Txt.Free; W.Free;
  end;
end;

{ ---------------- OBJ ---------------- }

procedure ReadOBJ(const FN: string; var L: TTriList);
var
  Txt, W: TStringList; V: TCadVec3Array; NV, I, K, Idx: Integer; Pts: TCadVec3Array; S: string;
begin
  Txt := TStringList.Create; W := TStringList.Create;
  try
    Txt.LoadFromFile(FN);
    NV := 0; V := nil;
    for I := 0 to Txt.Count - 1 do
    begin
      S := Trim(Txt[I]);
      if (Length(S) < 2) or (S[1] = '#') then Continue;
      SplitWords(S, W);
      if W[0] = 'v' then
      begin
        if W.Count < 4 then raise Exception.CreateFmt('OBJ: vértice incompleto na linha %d.', [I + 1]);
        if NV >= Length(V) then SetLength(V, Max(64, Length(V) * 2));
        V[NV] := V3(Num(W[1]), Num(W[2]), Num(W[3]));
        Inc(NV);
      end
      else if W[0] = 'f' then
      begin
        SetLength(Pts, W.Count - 1);
        for K := 1 to W.Count - 1 do
        begin
          Idx := StrToIntDef(ExtractWord(1, W[K], ['/']), 0);
          if Idx < 0 then Idx := NV + Idx + 1;      { indice relativo }
          if (Idx < 1) or (Idx > NV) then
            raise Exception.CreateFmt('OBJ: face com vértice inexistente na linha %d.', [I + 1]);
          Pts[K - 1] := V[Idx - 1];
        end;
        if Length(Pts) >= 3 then AddPoly(L, Pts, Length(Pts));
      end;
    end;
  finally
    Txt.Free; W.Free;
  end;
end;

{ ---------------- OFF ---------------- }

procedure ReadOFF(const FN: string; var L: TTriList);
var
  Txt, W, Tok: TStringList; I, K, NV, NF, P, Cnt: Integer; V, Pts: TCadVec3Array; S: string;
begin
  Txt := TStringList.Create; W := TStringList.Create; Tok := TStringList.Create;
  try
    Txt.LoadFromFile(FN);
    for I := 0 to Txt.Count - 1 do
    begin
      S := Txt[I];
      K := Pos('#', S);
      if K > 0 then S := Copy(S, 1, K - 1);
      SplitWords(S, W);
      Tok.AddStrings(W);
    end;
    if (Tok.Count = 0) or not AnsiEndsText('OFF', Tok[0]) then raise Exception.Create('OFF inválido.');
    P := 1;
    NV := StrToInt(Tok[P]); NF := StrToInt(Tok[P + 1]); Inc(P, 3);
    SetLength(V, NV);
    for I := 0 to NV - 1 do
    begin
      V[I] := V3(Num(Tok[P]), Num(Tok[P + 1]), Num(Tok[P + 2]));
      Inc(P, 3);
    end;
    for I := 0 to NF - 1 do
    begin
      Cnt := StrToInt(Tok[P]); Inc(P);
      SetLength(Pts, Cnt);
      for K := 0 to Cnt - 1 do
      begin
        if (StrToInt(Tok[P + K]) < 0) or (StrToInt(Tok[P + K]) >= NV) then raise Exception.Create('OFF: índice inválido.');
        Pts[K] := V[StrToInt(Tok[P + K])];
      end;
      Inc(P, Cnt);
      { cores opcionais no fim da linha nao sao separadas aqui: OFF com cor por face nao e suportado }
      if Cnt >= 3 then AddPoly(L, Pts, Cnt);
    end;
  finally
    Txt.Free; W.Free; Tok.Free;
  end;
end;

{ ---------------- PLY ---------------- }

procedure ReadPLY(const D: TBytes; var L: TTriList);
type
  TProp = record Name, Kind, CountKind: string; IsList: Boolean; end;
var
  HeadEnd, I, K, P, NV, NF, Cnt, Idx, J: Integer; Line, Fmt: string; Lines, W: TStringList;
  VProps, FProps: array of TProp; Cur: Char; V, Pts: TCadVec3Array; X, Y, Z: Double;
  Body: string; Tok: TStringList; TP: Integer;

  function TypeSize(const T: string): Integer;
  begin
    if (T = 'char') or (T = 'uchar') or (T = 'int8') or (T = 'uint8') then Result := 1
    else if (T = 'short') or (T = 'ushort') or (T = 'int16') or (T = 'uint16') then Result := 2
    else if (T = 'double') or (T = 'float64') then Result := 8
    else Result := 4;
  end;

  function ReadBin(const T: string): Double;
  var Q: QWord; Dd: Double; W32: LongWord; Sg: Single; Bt, Jb: Integer;
  begin
    Bt := TypeSize(T);
    if P + Bt > Length(D) then raise Exception.Create('PLY: arquivo truncado.');
    Q := 0;
    for Jb := Bt - 1 downto 0 do Q := (Q shl 8) or D[P + Jb];
    Inc(P, Bt);
    if (T = 'float') or (T = 'float32') then begin W32 := Q; Move(W32, Sg, 4); Result := Sg; end
    else if (T = 'double') or (T = 'float64') then begin Move(Q, Dd, 8); Result := Dd; end
    else if (T = 'char') or (T = 'int8') then Result := ShortInt(Q)
    else if (T = 'short') or (T = 'int16') then Result := SmallInt(Q)
    else if (T = 'int') or (T = 'int32') then Result := LongInt(Q)
    else Result := Q;
  end;

  function ReadVal(const T: string): Double;
  begin
    if Fmt = 'ascii' then
    begin
      if TP >= Tok.Count then raise Exception.Create('PLY: arquivo truncado.');
      Result := Num(Tok[TP]);
      Inc(TP);
    end
    else Result := ReadBin(T);
  end;

begin
  HeadEnd := -1;
  for I := 0 to Min(Length(D), 65536) - 10 do
    if (D[I] = Ord('e')) and (D[I + 1] = Ord('n')) and (D[I + 2] = Ord('d')) and (D[I + 3] = Ord('_')) and
       (D[I + 4] = Ord('h')) then
    begin
      HeadEnd := I;
      Break;
    end;
  if HeadEnd < 0 then raise Exception.Create('PLY: cabeçalho sem end_header.');
  SetLength(Line, HeadEnd);
  Move(D[0], Line[1], HeadEnd);
  P := HeadEnd;
  while (P < Length(D)) and (D[P] <> 10) do Inc(P);
  Inc(P);
  Lines := TStringList.Create; W := TStringList.Create; Tok := TStringList.Create;
  try
    Lines.Text := Line;
    Fmt := ''; NV := 0; NF := 0; Cur := ' ';
    VProps := nil; FProps := nil;
    for I := 0 to Lines.Count - 1 do
    begin
      SplitWords(Lines[I], W);
      if W.Count = 0 then Continue;
      if (W[0] = 'format') and (W.Count > 1) then Fmt := W[1]
      else if (W[0] = 'element') and (W.Count > 2) then
      begin
        if W[1] = 'vertex' then begin NV := StrToInt(W[2]); Cur := 'v'; end
        else if W[1] = 'face' then begin NF := StrToInt(W[2]); Cur := 'f'; end
        else Cur := 'x';
      end
      else if (W[0] = 'property') and (Cur in ['v', 'f']) then
      begin
        if Cur = 'v' then begin SetLength(VProps, Length(VProps) + 1); K := High(VProps); end
        else begin SetLength(FProps, Length(FProps) + 1); K := High(FProps); end;
        if W[1] = 'list' then
        begin
          if Cur = 'v' then raise Exception.Create('PLY: lista em vértice não suportada.');
          FProps[K].IsList := True; FProps[K].CountKind := W[2]; FProps[K].Kind := W[3]; FProps[K].Name := W[4];
        end
        else if Cur = 'v' then begin VProps[K].Kind := W[1]; VProps[K].Name := W[2]; end
        else begin FProps[K].Kind := W[1]; FProps[K].Name := W[2]; end;
      end
      else if (W[0] = 'element') then Cur := 'x';
    end;
    if (Fmt <> 'ascii') and (Fmt <> 'binary_little_endian') then
      raise Exception.Create('PLY: formato "' + Fmt + '" não suportado (use texto ou binário little-endian).');
    if Fmt = 'ascii' then
    begin
      SetLength(Body, Length(D) - P);
      if Length(Body) > 0 then Move(D[P], Body[1], Length(Body));
      Lines.Text := Body;
      for I := 0 to Lines.Count - 1 do
      begin
        SplitWords(Lines[I], W);
        Tok.AddStrings(W);
      end;
      TP := 0;
    end;
    SetLength(V, NV);
    for I := 0 to NV - 1 do
    begin
      X := 0; Y := 0; Z := 0;
      for K := 0 to High(VProps) do
        if VProps[K].Name = 'x' then X := ReadVal(VProps[K].Kind)
        else if VProps[K].Name = 'y' then Y := ReadVal(VProps[K].Kind)
        else if VProps[K].Name = 'z' then Z := ReadVal(VProps[K].Kind)
        else ReadVal(VProps[K].Kind);
      V[I] := V3(X, Y, Z);
    end;
    for I := 0 to NF - 1 do
      for K := 0 to High(FProps) do
        if FProps[K].IsList then
        begin
          Cnt := Round(ReadVal(FProps[K].CountKind));
          SetLength(Pts, Cnt);
          for J := 0 to Cnt - 1 do
          begin
            Idx := Round(ReadVal(FProps[K].Kind));
            if (Idx < 0) or (Idx >= NV) then raise Exception.Create('PLY: índice de vértice inválido.');
            Pts[J] := V[Idx];
          end;
          if (FProps[K].Name = 'vertex_indices') or (FProps[K].Name = 'vertex_index') then
            if Cnt >= 3 then AddPoly(L, Pts, Cnt);
        end
        else ReadVal(FProps[K].Kind);
  finally
    Lines.Free; W.Free; Tok.Free;
  end;
end;

{ ---------------- 3MF ---------------- }

type
  T3MFReader = class
    Doc: TXMLDocument;
    procedure CreateStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
  end;

procedure T3MFReader.CreateStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := TMemoryStream.Create;
end;

procedure T3MFReader.DoneStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  try
    if (Doc = nil) and AnsiEndsText('.model', AItem.ArchiveFileName) then
    begin
      AStream.Position := 0;
      ReadXMLFile(Doc, AStream);
    end;
  finally
    FreeAndNil(AStream);
  end;
end;

procedure Read3MF(const FN: string; var L: TTriList);
var
  U: TUnZipper; R: T3MFReader; Root, Obj, Mesh, Node, Item: TDOMNode; V: TCadVec3Array; NV: Integer;
  Scale: Double; Units: string; I, A, B, C: Integer;

  function Attr(N: TDOMNode; const Name: string): string;
  var X: TDOMNode;
  begin
    Result := '';
    if (N = nil) or (N.Attributes = nil) then Exit;
    X := N.Attributes.GetNamedItem(Name);
    if X <> nil then Result := X.NodeValue;
  end;

  function Child(N: TDOMNode; const Name: string): TDOMNode;
  begin
    Result := N.FirstChild;
    while (Result <> nil) and (Result.NodeName <> Name) do Result := Result.NextSibling;
  end;

begin
  U := TUnZipper.Create; R := T3MFReader.Create;
  try
    U.FileName := FN;
    U.OnCreateStream := @R.CreateStream;
    U.OnDoneStream := @R.DoneStream;
    U.UnZipAllFiles;
    if R.Doc = nil then raise Exception.Create('3MF sem o arquivo 3D/3dmodel.model.');
    Root := R.Doc.DocumentElement;
    Units := LowerCase(Attr(Root, 'unit'));
    if Units = 'micron' then Scale := 0.001
    else if Units = 'centimeter' then Scale := 10
    else if Units = 'meter' then Scale := 1000
    else if Units = 'inch' then Scale := 25.4
    else if Units = 'foot' then Scale := 304.8
    else Scale := 1;
    Node := Child(Root, 'resources');
    if Node = nil then raise Exception.Create('3MF sem recursos.');
    Obj := Node.FirstChild;
    while Obj <> nil do
    begin
      if Obj.NodeName = 'object' then
      begin
        Mesh := Child(Obj, 'mesh');
        if Mesh <> nil then
        begin
          NV := 0; V := nil;
          Item := Child(Mesh, 'vertices');
          if Item <> nil then
          begin
            Item := Item.FirstChild;
            while Item <> nil do
            begin
              if Item.NodeName = 'vertex' then
              begin
                if NV >= Length(V) then SetLength(V, Max(64, Length(V) * 2));
                V[NV] := V3(Num(Attr(Item, 'x')) * Scale, Num(Attr(Item, 'y')) * Scale, Num(Attr(Item, 'z')) * Scale);
                Inc(NV);
              end;
              Item := Item.NextSibling;
            end;
          end;
          Item := Child(Mesh, 'triangles');
          if Item <> nil then
          begin
            Item := Item.FirstChild;
            while Item <> nil do
            begin
              if Item.NodeName = 'triangle' then
              begin
                A := StrToIntDef(Attr(Item, 'v1'), -1); B := StrToIntDef(Attr(Item, 'v2'), -1);
                C := StrToIntDef(Attr(Item, 'v3'), -1);
                if (A < 0) or (B < 0) or (C < 0) or (A >= NV) or (B >= NV) or (C >= NV) then
                  raise Exception.Create('3MF: triângulo com vértice inexistente.');
                AddTri(L, V[A], V[B], V[C]);
              end;
              Item := Item.NextSibling;
            end;
          end;
        end;
      end;
      Obj := Obj.NextSibling;
    end;
    I := 0;
    if I <> 0 then ;
  finally
    R.Doc.Free;
    R.Free;
    U.Free;
  end;
end;

{ ---------------- entrada ---------------- }

function ReadTriangles(const AFileName: string): TTriList;
var E: string;
begin
  Result := Default(TTriList);
  if not FileExists(AFileName) then raise Exception.Create('Arquivo não encontrado: ' + AFileName);
  E := LowerCase(ExtractFileExt(AFileName));
  if E = '.stl' then ReadSTL(LoadBytes(AFileName), Result)
  else if E = '.obj' then ReadOBJ(AFileName, Result)
  else if E = '.off' then ReadOFF(AFileName, Result)
  else if E = '.ply' then ReadPLY(LoadBytes(AFileName), Result)
  else if E = '.3mf' then Read3MF(AFileName, Result)
  else raise Exception.Create('Formato de malha não suportado: ' + E);
  if Result.N = 0 then raise Exception.Create('O arquivo não tem triângulos.');
end;

function CadReadMeshTriangles(const AFileName: string): TCadVec3Array;
var L: TTriList;
begin
  L := ReadTriangles(AFileName);
  Result := Copy(L.P, 0, L.N);
end;

{$push}{$Q-}{$R-}
function PlaneHash(Nx, Ny, Nz, D: Int64): QWord;
begin
  Result := QWord(Nx) * 73856093 xor QWord(Ny) * 19349663 xor QWord(Nz) * 83492791 xor QWord(D) * 2654435761;
end;
{$pop}

function CadReadMeshFile(const AFileName, APrefix: string; AZUp: Boolean): TCadMesh;
type
  TPlaneKey = record Nx, Ny, Nz, D: Int64; Face: Integer; end;
var
  L: TTriList; I, K, Face, A, B, C: Integer; P: array[0..2] of TCadVec3; N: TCadVec3; Len: Double;
  Keys: array of TPlaneKey; NK: Integer; Hash: array of Integer; H: QWord; Key: TPlaneKey; Generic: Integer;

  function Fix(const Q: TCadVec3): TCadVec3;
  begin
    if AZUp then Result := V3(Q.X, Q.Z, -Q.Y) else Result := Q;
  end;

begin
  L := ReadTriangles(AFileName);
  Result := TCadMesh.Create;
  try
    NK := 0; Keys := nil;
    SetLength(Hash, 1 shl 16);
    for I := 0 to High(Hash) do Hash[I] := -1;
    Generic := -1;
    for I := 0 to L.N div 3 - 1 do
    begin
      for K := 0 to 2 do P[K] := Fix(L.P[I * 3 + K]);
      N := VCross(VSub(P[1], P[0]), VSub(P[2], P[0]));
      Len := VLen(N);
      if Len < 1e-14 then Continue;          { triangulo degenerado }
      N := VScale(N, 1 / Len);
      { mesma normal (~0,06 grau) e mesmo plano (~0,001 mm) = mesma face }
      Key.Nx := Round(N.X * 1000); Key.Ny := Round(N.Y * 1000); Key.Nz := Round(N.Z * 1000);
      Key.D := Round(VDot(N, P[0]) * 1000);
      H := PlaneHash(Key.Nx, Key.Ny, Key.Nz, Key.D) and QWord(High(Hash));
      Face := -1;
      K := Hash[H];
      while K >= 0 do
      begin
        if (Keys[K].Nx = Key.Nx) and (Keys[K].Ny = Key.Ny) and (Keys[K].Nz = Key.Nz) and (Keys[K].D = Key.D) then
        begin
          Face := Keys[K].Face;
          Break;
        end;
        H := (H + 1) and QWord(High(Hash));
        K := Hash[H];
      end;
      if Face < 0 then
      begin
        if NK < 4000 then
        begin
          Face := Result.AddPlaneFace(Format('%s/f%d', [APrefix, NK + 1]), P[0], N);
          if NK >= Length(Keys) then SetLength(Keys, Max(64, Length(Keys) * 2));
          Key.Face := Face;
          Keys[NK] := Key;
          Hash[H] := NK;
          Inc(NK);
        end
        else
        begin
          { superficie muito facetada: o resto vai numa face so }
          if Generic < 0 then Generic := Result.AddFace(CadFaceInfo(APrefix + '/malha', skPlane, P[0], N));
          Face := Generic;
        end;
      end;
      A := Result.AddVertex(P[0]); B := Result.AddVertex(P[1]); C := Result.AddVertex(P[2]);
      Result.AddTri(A, B, C, Face);
    end;
    if Result.TriCount = 0 then raise Exception.Create('Todos os triângulos do arquivo são degenerados.');
    Result.RefreshPlaneNormals;
  except
    Result.Free;
    raise;
  end;
end;

end.
