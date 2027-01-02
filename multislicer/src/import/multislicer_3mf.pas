unit multislicer_3mf;
{$mode objfpc}{$H+}
{ Importacao de 3MF (ISO/IEC 25422) - formato de projeto dos fatiadores atuais.
  Monta a cena de <build>: cada item com a sua transformacao, e os componentes
  aninhados, inclusive os guardados em outro .model do mesmo arquivo (atributo
  path da extensao Production). Sem <build>, entram todos os objetos de malha.
  A unidade do modelo e convertida para milimetros. }
interface
uses Classes, SysUtils, Math, zipper, DOM, XMLRead, multislicer_types, multislicer_mesh;
type T3MFImporter = class
 public
  class function Load(const FN: string; M: TMesh): Boolean;
 end;
implementation

function InvFloat(const S: string): Double;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(S, 0, FS);
end;

const
  MAX_DEPTH = 16;             { componentes dentro de componentes; corta ciclo }
  MAX_TRIANGLES = 20000000;

type
  { x' = x*m0 + y*m3 + z*m6 + m9, na ordem em que o 3MF escreve }
  TMat = array[0..11] of Double;

  TReader = class
    FN, Dir: string;
    Mesh: TMesh;
    Scale: Double;
    Docs: TStringList;        { caminho dentro do 3MF -> TXMLDocument }
    Made: TStringList;        { arquivos extraidos }
    constructor Create;
    destructor Destroy; override;
    function DocOf(APath: string): TXMLDocument;
    function FindObject(ADoc: TXMLDocument; const AId: string): TDOMElement;
    procedure AddObject(const APath, AId: string; const M: TMat; Depth: Integer);
    procedure AddMesh(E: TDOMElement; const M: TMat);
  end;

const
  IDENT: TMat = (1,0,0, 0,1,0, 0,0,1, 0,0,0);

function Local(N: TDOMNode): string;
var I: Integer;
begin
  Result := string(N.NodeName); I := Pos(':', Result);
  if I > 0 then Delete(Result, 1, I);
end;

{ primeiro filho direto com esse nome; nil = nao ha }
function Child(N: TDOMNode; const AName: string): TDOMElement;
var C: TDOMNode;
begin
  Result := nil;
  if N = nil then Exit;
  C := N.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (Local(C) = AName) then Exit(TDOMElement(C));
    C := C.NextSibling;
  end;
end;

function Attr(E: TDOMElement; const AName: string): string;
begin Result := string(E.GetAttribute(DOMString(AName))); end;

{ atributo path, com qualquer prefixo }
function PathAttr(E: TDOMElement): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to E.Attributes.Length - 1 do
    if Local(E.Attributes[I]) = 'path' then Exit(string(E.Attributes[I].NodeValue));
end;

function ParseMat(const S: string): TMat;
var P: TStringArray; I, N: Integer; FS: TFormatSettings;
begin
  Result := IDENT;
  if Trim(S) = '' then Exit;
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  P := S.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
  N := Length(P);
  if N <> 12 then raise Exception.Create('3MF: transformação inválida.');
  for I := 0 to 11 do
    if not TryStrToFloat(P[I], Result[I], FS) or IsNan(Result[I]) or IsInfinite(Result[I]) then
      raise Exception.Create('3MF: transformação inválida.');
end;

{ primeiro A (de dentro), depois B (de fora) }
function Compose(const A, B: TMat): TMat;
var R, C: Integer;
begin
  for R := 0 to 3 do
    for C := 0 to 2 do
    begin
      Result[R * 3 + C] := A[R * 3] * B[C] + A[R * 3 + 1] * B[3 + C] + A[R * 3 + 2] * B[6 + C];
      if R = 3 then Result[R * 3 + C] := Result[R * 3 + C] + B[9 + C];
    end;
end;

function Det(const M: TMat): Double;
begin
  Result := M[0] * (M[4] * M[8] - M[5] * M[7]) - M[1] * (M[3] * M[8] - M[5] * M[6]) + M[2] * (M[3] * M[7] - M[4] * M[6]);
end;

constructor TReader.Create;
begin Docs := TStringList.Create; Made := TStringList.Create; end;

destructor TReader.Destroy;
var I: Integer;
begin
  for I := 0 to Docs.Count - 1 do Docs.Objects[I].Free;
  for I := 0 to Made.Count - 1 do DeleteFile(Made[I]);
  Docs.Free; Made.Free;
  inherited Destroy;
end;

function TReader.DocOf(APath: string): TXMLDocument;
var I: Integer; Z: TUnZipper; L: TStringList; Sub, F: string;
begin
  Result := nil;
  while (APath <> '') and (APath[1] = '/') do Delete(APath, 1, 1);
  { o caminho vem do arquivo: nao sai da pasta temporaria }
  if (APath = '') or (Pos('..', APath) > 0) or (Pos(':', APath) > 0) or (Pos('\', APath) > 0) then Exit;
  I := Docs.IndexOf(APath);
  if I >= 0 then Exit(TXMLDocument(Docs.Objects[I]));
  Sub := Dir + IntToStr(Docs.Count);
  Z := TUnZipper.Create; L := TStringList.Create;
  try
    Z.FileName := FN; Z.OutputPath := Sub; Z.Flat := True;
    L.Add(APath);
    Z.UnZipFiles(L);
  finally L.Free; Z.Free; end;
  F := IncludeTrailingPathDelimiter(Sub) + ExtractFileName(StringReplace(APath, '/', PathDelim, [rfReplaceAll]));
  if FileExists(F) then
  begin
    Made.Add(F);
    ReadXMLFile(Result, F);
  end;
  Docs.AddObject(APath, Result);
end;

function TReader.FindObject(ADoc: TXMLDocument; const AId: string): TDOMElement;
var C: TDOMNode;
begin
  Result := nil;
  if ADoc = nil then Exit;
  C := Child(ADoc.DocumentElement, 'resources');
  if C = nil then Exit;
  C := C.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'object') and (Attr(TDOMElement(C), 'id') = AId) then Exit(TDOMElement(C));
    C := C.NextSibling;
  end;
end;

procedure TReader.AddMesh(E: TDOMElement; const M: TMat);
var
  V: array of TVec3;
  N: Integer;
  C: TDOMNode;
  T: TTriangle;
  Swap: TVec3;
  Mirror: Boolean;
  X, Y, Z: Double;

  function Pick(const AName: string; out P: TVec3): Boolean;
  var I: Integer;
  begin
    I := StrToIntDef(Attr(TDOMElement(C), AName), -1);
    Result := (I >= 0) and (I < N);
    if Result then P := V[I];
  end;

begin
  V := nil; N := 0;
  C := Child(E, 'vertices');
  if C <> nil then C := C.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'vertex') then
    begin
      if N >= Length(V) then SetLength(V, N * 2 + 64);
      X := InvFloat(Attr(TDOMElement(C), 'x')); Y := InvFloat(Attr(TDOMElement(C), 'y')); Z := InvFloat(Attr(TDOMElement(C), 'z'));
      V[N].X := (X * M[0] + Y * M[3] + Z * M[6] + M[9]) * Scale;
      V[N].Y := (X * M[1] + Y * M[4] + Z * M[7] + M[10]) * Scale;
      V[N].Z := (X * M[2] + Y * M[5] + Z * M[8] + M[11]) * Scale;
      Inc(N);
    end;
    C := C.NextSibling;
  end;
  { espelhado: troca a ordem para a normal continuar para fora }
  Mirror := Det(M) < 0;
  C := Child(E, 'triangles');
  if C <> nil then C := C.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'triangle') and
      Pick('v1', T.A) and Pick('v2', T.B) and Pick('v3', T.C) then
    begin
      if Mirror then begin Swap := T.B; T.B := T.C; T.C := Swap; end;
      if Mesh.Count >= MAX_TRIANGLES then raise Exception.Create('3MF: triângulos demais.');
      Mesh.Add(T);
    end;
    C := C.NextSibling;
  end;
end;

procedure TReader.AddObject(const APath, AId: string; const M: TMat; Depth: Integer);
var O, E: TDOMElement; C: TDOMNode; P: string;
begin
  if Depth > MAX_DEPTH then raise Exception.Create('3MF: componentes aninhados demais ou em ciclo.');
  O := FindObject(DocOf(APath), AId);
  { faltar uma parte em silencio daria uma peca incompleta }
  if O = nil then raise Exception.Create('3MF: o objeto ' + AId + ' não está no arquivo.');
  E := Child(O, 'mesh');
  if E <> nil then begin AddMesh(E, M); Exit; end;
  E := Child(O, 'components');
  if E = nil then Exit;
  C := E.FirstChild;
  while C <> nil do
  begin
    if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'component') then
    begin
      P := PathAttr(TDOMElement(C)); if P = '' then P := APath;
      AddObject(P, Attr(TDOMElement(C), 'objectid'), Compose(ParseMat(Attr(TDOMElement(C), 'transform')), M), Depth + 1);
    end;
    C := C.NextSibling;
  end;
end;

class function T3MFImporter.Load(const FN: string; M: TMesh): Boolean;
const ROOT = '3D/3dmodel.model';
var
  R: TReader;
  D: TXMLDocument;
  ModelUnit, P: string;
  C: TDOMNode;
  Items, I: Integer;
begin
  Result := False;
  if not FileExists(FN) then Exit;
  M.Clear;
  R := TReader.Create;
  try
    R.FN := FN; R.Mesh := M;
    R.Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'ms3mf_' + IntToStr(GetProcessID) + '_' + IntToStr(GetTickCount64) + '_';
    try D := R.DocOf(ROOT); except Exit; end;
    if D = nil then Exit;
    ModelUnit := LowerCase(string(D.DocumentElement.GetAttribute('unit')));
    if ModelUnit = 'micron' then R.Scale := 0.001
    else if ModelUnit = 'centimeter' then R.Scale := 10
    else if ModelUnit = 'inch' then R.Scale := 25.4
    else if ModelUnit = 'foot' then R.Scale := 304.8
    else if ModelUnit = 'meter' then R.Scale := 1000
    else R.Scale := 1;
    Items := 0;
    C := Child(D.DocumentElement, 'build');
    if C <> nil then C := C.FirstChild;
    while C <> nil do
    begin
      if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'item') then
      begin
        Inc(Items);
        P := PathAttr(TDOMElement(C)); if P = '' then P := ROOT;
        R.AddObject(P, Attr(TDOMElement(C), 'objectid'), ParseMat(Attr(TDOMElement(C), 'transform')), 0);
      end;
      C := C.NextSibling;
    end;
    if Items = 0 then
    begin
      C := Child(D.DocumentElement, 'resources');
      if C <> nil then C := C.FirstChild;
      while C <> nil do
      begin
        if (C.NodeType = ELEMENT_NODE) and (Local(C) = 'object') and (Child(C, 'mesh') <> nil) then
          R.AddMesh(Child(C, 'mesh'), IDENT);
        C := C.NextSibling;
      end;
    end;
    Result := M.Count > 0;
  finally
    I := R.Docs.Count; P := R.Dir;
    R.Free;
    while I > 0 do begin Dec(I); RemoveDir(P + IntToStr(I)); end;
  end;
end;

end.
