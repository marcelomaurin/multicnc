unit multisuite_meshbounds;
{$mode objfpc}{$H+}
{ Caixa envolvente de uma peca em malha (STL binario/ASCII ou OBJ).
  Usado pelas ferramentas de fabricacao para dimensionar o trabalho a
  partir da peca entregue pelo MultiCAD, sem carregar a malha inteira. }
interface
uses Classes, SysUtils;
type
  TSuiteMeshBounds = record
    MinX, MinY, MinZ, MaxX, MaxY, MaxZ: Double;
    Vertices: Int64;
  end;
function SuiteMeshBounds(const FileName: string; out B: TSuiteMeshBounds; out Err: string): Boolean;
implementation
uses Math;

procedure AddPoint(var B: TSuiteMeshBounds; X, Y, Z: Double);
begin
  if IsNan(X) or IsNan(Y) or IsNan(Z) or IsInfinite(X) or IsInfinite(Y) or IsInfinite(Z) then Exit;
  if B.Vertices = 0 then
  begin
    B.MinX := X; B.MaxX := X; B.MinY := Y; B.MaxY := Y; B.MinZ := Z; B.MaxZ := Z;
  end
  else
  begin
    if X < B.MinX then B.MinX := X; if X > B.MaxX then B.MaxX := X;
    if Y < B.MinY then B.MinY := Y; if Y > B.MaxY then B.MaxY := Y;
    if Z < B.MinZ then B.MinZ := Z; if Z > B.MaxZ then B.MaxZ := Z;
  end;
  Inc(B.Vertices);
end;

function ParseTriple(const S: string; out X, Y, Z: Double): Boolean;
var Parts: TStringArray; FS: TFormatSettings; L: TStringList; I: Integer;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  L := TStringList.Create;
  try
    Parts := S.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
    for I := 0 to High(Parts) do L.Add(Parts[I]);
    Result := (L.Count >= 3) and TryStrToFloat(L[0], X, FS) and TryStrToFloat(L[1], Y, FS)
      and TryStrToFloat(L[2], Z, FS);
  finally L.Free; end;
end;

function ReadTextBounds(const FileName, Prefix: string; var B: TSuiteMeshBounds): Boolean;
var F: TextFile; S: string; X, Y, Z: Double;
begin
  AssignFile(F, FileName); Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F, S); S := TrimLeft(S);
      if SameText(Copy(S, 1, Length(Prefix)), Prefix) and
        ParseTriple(Copy(S, Length(Prefix) + 1, MaxInt), X, Y, Z) then AddPoint(B, X, Y, Z);
    end;
  finally CloseFile(F); end;
  Result := B.Vertices > 0;
end;

function ReadBinaryStl(const FileName: string; var B: TSuiteMeshBounds; out IsBinary: Boolean): Boolean;
var S: TFileStream; Count, I, K: LongWord; V: array[0..11] of Single; Attr: Word;
begin
  Result := False; IsBinary := False;
  S := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    if S.Size < 84 then Exit;
    S.Position := 80; Count := 0; S.ReadBuffer(Count, 4);
    Count := LEtoN(Count);
    if Int64(84) + Int64(Count) * 50 <> S.Size then Exit;
    IsBinary := True;
    for I := 1 to Count do
    begin
      S.ReadBuffer(V, SizeOf(V)); S.ReadBuffer(Attr, 2);
      for K := 1 to 3 do AddPoint(B, V[K * 3], V[K * 3 + 1], V[K * 3 + 2]);
    end;
    Result := B.Vertices > 0;
  finally S.Free; end;
end;

function SuiteMeshBounds(const FileName: string; out B: TSuiteMeshBounds; out Err: string): Boolean;
var Ext: string; IsBinary: Boolean;
begin
  B := Default(TSuiteMeshBounds); Err := ''; Result := False;
  if not FileExists(FileName) then begin Err := 'Arquivo nao encontrado: ' + FileName; Exit; end;
  Ext := LowerCase(ExtractFileExt(FileName));
  try
    if Ext = '.stl' then
    begin
      Result := ReadBinaryStl(FileName, B, IsBinary);
      if not IsBinary then Result := ReadTextBounds(FileName, 'vertex ', B);
    end
    else if Ext = '.obj' then Result := ReadTextBounds(FileName, 'v ', B)
    else Err := 'Formato sem leitura de dimensoes: ' + Ext;
    if (not Result) and (Err = '') then Err := 'Nenhum vertice encontrado em ' + ExtractFileName(FileName);
  except on E: Exception do begin Result := False; Err := E.Message; end; end;
end;

end.
