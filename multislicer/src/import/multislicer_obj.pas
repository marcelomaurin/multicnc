unit multislicer_obj;
{$mode objfpc}{$H+}
{ Importacao de OBJ (Wavefront).
  Le os vertices (v) e as faces (f). Faces com mais de 3 vertices viram um
  leque de triangulos; aceita indices negativos (relativos ao fim da lista) e
  as formas v, v/vt, v//vn e v/vt/vn. Grupos, materiais (.mtl), texturas e
  curvas sao ignorados. OBJ nao tem unidade: os valores entram como mm (use
  "Polegadas para mm" na etapa Modelo se a peca vier pequena demais). }
interface
uses Classes, SysUtils, multislicer_types, multislicer_mesh;
type TOBJImporter = class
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

{ separa por espacos/tabs }
procedure SplitWords(const L: string; W: TStrings);
var I, S: Integer;
begin
  W.Clear;
  I := 1;
  while I <= Length(L) do
  begin
    while (I <= Length(L)) and (L[I] in [' ', #9]) do Inc(I);
    S := I;
    while (I <= Length(L)) and not (L[I] in [' ', #9]) do Inc(I);
    if I > S then W.Add(Copy(L, S, I - S));
  end;
end;

class function TOBJImporter.Load(const FN: string; M: TMesh): Boolean;
var
  Lines, W: TStringList;
  V: array of TVec3;
  NV, I, K, P, Idx: Integer;
  L, Tok: string;
  Face: array of Integer;
  T: TTriangle;
begin
  Result := False;
  if not FileExists(FN) then Exit;
  M.Clear;
  Lines := TStringList.Create;
  W := TStringList.Create;
  try
    Lines.LoadFromFile(FN);
    SetLength(V, 1024);
    NV := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      L := Lines[I];
      P := Pos('#', L);
      if P > 0 then SetLength(L, P - 1);
      L := Trim(L);
      if Length(L) < 2 then Continue;
      if (L[1] = 'v') and (L[2] in [' ', #9]) then
      begin
        SplitWords(L, W);
        if W.Count < 4 then Continue;
        if NV = Length(V) then SetLength(V, NV * 2);
        V[NV].X := InvFloat(W[1]);
        V[NV].Y := InvFloat(W[2]);
        V[NV].Z := InvFloat(W[3]);
        Inc(NV);
      end
      else if (L[1] = 'f') and (L[2] in [' ', #9]) then
      begin
        SplitWords(L, W);
        SetLength(Face, 0);
        for K := 1 to W.Count - 1 do
        begin
          Tok := W[K];
          P := Pos('/', Tok);
          if P > 0 then SetLength(Tok, P - 1);
          Idx := StrToIntDef(Tok, 0);
          if Idx < 0 then Idx := NV + Idx       { -1 = ultimo vertice lido }
          else Idx := Idx - 1;                  { OBJ comeca em 1 }
          if (Idx < 0) or (Idx >= NV) then
            raise Exception.CreateFmt('OBJ: indice de vertice invalido na linha %d.', [I + 1]);
          SetLength(Face, Length(Face) + 1);
          Face[High(Face)] := Idx;
        end;
        for K := 1 to High(Face) - 1 do
        begin
          T.A := V[Face[0]];
          T.B := V[Face[K]];
          T.C := V[Face[K + 1]];
          M.Add(T);
        end;
      end;
    end;
    Result := M.Count > 0;
  finally
    W.Free;
    Lines.Free;
  end;
end;

end.
