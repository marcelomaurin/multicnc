unit multiphysics_solid;

{ Superficie fechada de uma peca vinda do CAD (triangulos com o nome da face),
  em metros e nas coordenadas da peca. E dela que sai a malha do calculo com
  furos, recortes e curvas (ver multiphysics_solidmesh). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, multiphysics_vector, multiphysics_geometry;

type
  TSolidTri = record
    A, B, C: Integer;
    Face: Integer;            { indice em FaceNames }
  end;

  TSolidShape = class
  public
    Verts: array of TVector3;
    Tris: array of TSolidTri;
    FaceNames: TStringList;   { sem o nome da peca: 'cad/Extrusao1/fim' }
    constructor Create;
    destructor Destroy; override;
    function FaceIndex(const Name: string): Integer;
    function Volume: Double;
    function Area: Double;
    procedure Bounds(out Lo, Hi: TVector3);
    { cada aresta em exatamente dois triangulos, um em cada sentido }
    function IsClosed: Boolean;
    { texto compacto para o arquivo do projeto; guardado, porque a forma nao muda }
    function VertsText: string;
    function TrisText: string;
    procedure SetText(const V, T: string);
  private
    FVertsText, FTrisText: string;
  end;

implementation

constructor TSolidShape.Create;
begin
  inherited Create;
  FaceNames := TStringList.Create;
  FaceNames.CaseSensitive := True;
end;

destructor TSolidShape.Destroy;
begin
  FaceNames.Free;
  inherited Destroy;
end;

function TSolidShape.FaceIndex(const Name: string): Integer;
begin
  Result := FaceNames.IndexOf(Name);
  if Result < 0 then Result := FaceNames.Add(Name);
end;

function TSolidShape.Volume: Double;
var
  I: Integer;
  O, X: TVector3;
begin
  Result := 0;
  if Length(Verts) = 0 then Exit;
  O := Verts[0];
  for I := 0 to High(Tris) do
  begin
    X := VCross(VSub(Verts[Tris[I].B], O), VSub(Verts[Tris[I].C], O));
    Result := Result + VDot(VSub(Verts[Tris[I].A], O), X) / 6;
  end;
end;

function TSolidShape.Area: Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Tris) do
    Result := Result + 0.5 * VLength(VCross(VSub(Verts[Tris[I].B], Verts[Tris[I].A]), VSub(Verts[Tris[I].C], Verts[Tris[I].A])));
end;

procedure TSolidShape.Bounds(out Lo, Hi: TVector3);
var
  I: Integer;
begin
  Lo := V3(0, 0, 0); Hi := Lo;
  if Length(Verts) = 0 then Exit;
  Lo := Verts[0]; Hi := Lo;
  for I := 1 to High(Verts) do
  begin
    Lo := V3(Min(Lo.X, Verts[I].X), Min(Lo.Y, Verts[I].Y), Min(Lo.Z, Verts[I].Z));
    Hi := V3(Max(Hi.X, Verts[I].X), Max(Hi.Y, Verts[I].Y), Max(Hi.Z, Verts[I].Z));
  end;
end;

function FNum(X: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  Result := FloatToStrF(X, ffGeneral, 12, 0, FS);
end;

function TSolidShape.VertsText: string;
var
  L: TStringList;
  I: Integer;
begin
  if (FVertsText = '') and (Length(Verts) > 0) then
  begin
    L := TStringList.Create;
    try
      L.LineBreak := ' ';
      for I := 0 to High(Verts) do
        L.Add(FNum(Verts[I].X) + ' ' + FNum(Verts[I].Y) + ' ' + FNum(Verts[I].Z));
      FVertsText := Trim(L.Text);
    finally
      L.Free;
    end;
  end;
  Result := FVertsText;
end;

function TSolidShape.TrisText: string;
var
  L: TStringList;
  I: Integer;
begin
  if (FTrisText = '') and (Length(Tris) > 0) then
  begin
    L := TStringList.Create;
    try
      L.LineBreak := ' ';
      for I := 0 to High(Tris) do L.Add(Format('%d %d %d %d', [Tris[I].A, Tris[I].B, Tris[I].C, Tris[I].Face]));
      FTrisText := Trim(L.Text);
    finally
      L.Free;
    end;
  end;
  Result := FTrisText;
end;

procedure TSolidShape.SetText(const V, T: string);
var
  N, P: Integer;
  FS: TFormatSettings;
  D: Double;

  function Next(const S: string; out W: string): Boolean;
  var
    Q: Integer;
  begin
    while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
    Q := P;
    while (P <= Length(S)) and (S[P] > ' ') do Inc(P);
    W := Copy(S, Q, P - Q);
    Result := W <> '';
  end;

var
  W: string;
  X: array[0..3] of Double;
  I: array[0..3] of Integer;
  K: Integer;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  FVertsText := ''; FTrisText := '';
  Verts := nil; Tris := nil;
  P := 1; N := 0;
  repeat
    for K := 0 to 2 do
    begin
      if not Next(V, W) then
      begin
        if K = 0 then Break;
        raise Exception.Create('Forma da peça incompleta no arquivo');
      end;
      if not TryStrToFloat(W, D, FS) or IsNan(D) or IsInfinite(D) then raise Exception.Create('Forma da peça com número inválido no arquivo');
      X[K] := D;
    end;
    if W = '' then Break;
    if N >= Length(Verts) then SetLength(Verts, 256 + 2 * N);
    Verts[N] := V3(X[0], X[1], X[2]);
    Inc(N);
  until False;
  SetLength(Verts, N);
  P := 1; N := 0;
  repeat
    for K := 0 to 3 do
    begin
      if not Next(T, W) then
      begin
        if K = 0 then Break;
        raise Exception.Create('Forma da peça incompleta no arquivo');
      end;
      if not TryStrToInt(W, I[K]) or (I[K] < 0) or ((K < 3) and (I[K] > High(Verts))) or
         ((K = 3) and (I[K] >= FaceNames.Count)) then
        raise Exception.Create('Forma da peça com número inválido no arquivo');
    end;
    if W = '' then Break;
    if N >= Length(Tris) then SetLength(Tris, 256 + 2 * N);
    Tris[N].A := I[0]; Tris[N].B := I[1]; Tris[N].C := I[2]; Tris[N].Face := I[3];
    Inc(N);
  until False;
  SetLength(Tris, N);
end;

type
  TInt64Array = array of Int64;

procedure SortInt64(var A: TInt64Array; L, R: Integer);
var
  P, Q: Integer;
  V, T: Int64;
begin
  while L < R do
  begin
    V := A[(L + R) shr 1]; P := L; Q := R;
    repeat
      while A[P] < V do Inc(P);
      while V < A[Q] do Dec(Q);
      if P <= Q then
      begin
        T := A[P]; A[P] := A[Q]; A[Q] := T;
        Inc(P); Dec(Q);
      end;
    until P > Q;
    if Q - L < R - P then begin SortInt64(A, L, Q); L := P; end
    else begin SortInt64(A, P, R); R := Q; end;
  end;
end;

function TSolidShape.IsClosed: Boolean;
var
  K, K2: TInt64Array;
  I, J, N, U, V: Integer;
begin
  Result := False;
  if Length(Tris) < 4 then Exit;
  SetLength(K, 3 * Length(Tris)); SetLength(K2, Length(K));
  N := 0;
  for I := 0 to High(Tris) do
    for J := 0 to 2 do
    begin
      case J of
        0: begin U := Tris[I].A; V := Tris[I].B; end;
        1: begin U := Tris[I].B; V := Tris[I].C; end;
        else begin U := Tris[I].C; V := Tris[I].A; end;
      end;
      if U = V then Exit;
      K[N] := Int64(U) shl 32 or V;
      K2[N] := Int64(V) shl 32 or U;
      Inc(N);
    end;
  SortInt64(K, 0, N - 1);
  SortInt64(K2, 0, N - 1);
  { toda aresta A-B tem uma B-A }
  for I := 0 to N - 1 do
    if K[I] <> K2[I] then Exit;
  Result := True;
end;

end.
