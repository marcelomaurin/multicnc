unit multicad_dxfimport;

{ MultiCAD - importa um desenho 2D DXF (AutoCAD, LibreCAD, QCAD, DraftSight,
  SolidWorks/Inventor "salvar como DXF"...) para dentro de um esboco.

  Entidades: LINE, CIRCLE, ARC, LWPOLYLINE e POLYLINE (com arcos por "bulge"),
  ELLIPSE e SPLINE (aproximadas por retas, como a elipse e a spline do
  esboco), INSERT de blocos (com escala, rotacao e deslocamento). TEXT, MTEXT,
  cotas e hachuras sao ignorados e contados no aviso. A unidade vem de
  $INSUNITS (polegada, pe, cm, m; sem unidade = mm).

  As extremidades sao unidas (a menos de 0,001 mm) para os perfis fecharem. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes, SysUtils, multicad_sketch;

type
  TCadDxfImportInfo = record
    Lines, Arcs, Circles, Approx, Ignored, Blocks: Integer;
    Scale: Double;              { mm por unidade do arquivo }
    MinX, MinY, MaxX, MaxY: Double;
    Warning: string;
  end;

{ Acrescenta as entidades de AFileName ao esboco S (no plano dele). Com
  ACenter, o desenho e deslocado para o centro do esboco ficar na origem. }
function CadImportDXF(const AFileName: string; S: TCadSketch; ACenter: Boolean = False): TCadDxfImportInfo;

implementation

uses Math, StrUtils, Generics.Collections;

type
  TPair = record Code: Integer; Value: string; end;
  TPairs = array of TPair;

  TPt = record X, Y: Double; end;

  { transformacao 2D acumulada (INSERT) }
  TXf = record
    A, B, C, D, E, F: Double;   { x' = A x + B y + E ; y' = C x + D y + F }
    S: Double;                  { escala media (raios) }
    Mirror: Boolean;            { determinante negativo: arcos invertem o sentido }
  end;

  TOp = (opLine, opArc, opCircle);
  TItem = record
    Op: TOp;
    X1, Y1, X2, Y2, CX, CY, R: Double;
  end;

  TImporter = class
    Pairs: TPairs;
    Blocks: specialize TDictionary<string, Integer>;  { nome -> indice do primeiro par do bloco }
    Items: array of TItem;
    NItems: Integer;
    Info: TCadDxfImportInfo;
    Depth: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Load(const FN: string);
    procedure ReadHeader;
    procedure IndexBlocks;
    procedure ReadEntities(First: Integer; const Xf: TXf; StopAtEndBlk: Boolean);
    procedure AddLine(const Xf: TXf; X1, Y1, X2, Y2: Double);
    procedure AddArc(const Xf: TXf; CX, CY, R, A0, A1: Double);   { graus, anti-horario }
    procedure AddCircle(const Xf: TXf; CX, CY, R: Double);
    procedure AddBulge(const Xf: TXf; X1, Y1, X2, Y2, Bulge: Double);
  end;

function NumOf(const S: string): Double;
var Code: Integer;
begin
  Val(Trim(S), Result, Code);
  if Code <> 0 then Result := 0;
  if IsNan(Result) or IsInfinite(Result) then Result := 0;
end;

function Ident: TXf;
begin
  Result := Default(TXf);
  Result.A := 1; Result.D := 1; Result.S := 1;
end;

function XfPt(const Xf: TXf; X, Y: Double): TPt;
begin
  Result.X := Xf.A * X + Xf.B * Y + Xf.E;
  Result.Y := Xf.C * X + Xf.D * Y + Xf.F;
end;

{ Xf aplicado depois de In (In primeiro) }
function XfCompose(const Outer, Inner: TXf): TXf;
begin
  Result.A := Outer.A * Inner.A + Outer.B * Inner.C;
  Result.B := Outer.A * Inner.B + Outer.B * Inner.D;
  Result.C := Outer.C * Inner.A + Outer.D * Inner.C;
  Result.D := Outer.C * Inner.B + Outer.D * Inner.D;
  Result.E := Outer.A * Inner.E + Outer.B * Inner.F + Outer.E;
  Result.F := Outer.C * Inner.E + Outer.D * Inner.F + Outer.F;
  Result.S := Outer.S * Inner.S;
  Result.Mirror := (Result.A * Result.D - Result.B * Result.C) < 0;
end;

constructor TImporter.Create;
begin
  inherited Create;
  Blocks := specialize TDictionary<string, Integer>.Create;
  Info := Default(TCadDxfImportInfo);
  Info.Scale := 1;
end;

destructor TImporter.Destroy;
begin
  Blocks.Free;
  inherited Destroy;
end;

procedure TImporter.Load(const FN: string);
var L: TStringList; I, N: Integer; Head: string;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(FN);
    if L.Count > 0 then Head := L[0] else Head := '';
    if AnsiStartsText('AutoCAD Binary DXF', Head) then
      raise Exception.Create('DXF binário não é suportado: salve como DXF de texto (ASCII).');
    N := L.Count div 2;
    SetLength(Pairs, N);
    for I := 0 to N - 1 do
    begin
      Pairs[I].Code := StrToIntDef(Trim(L[I * 2]), -9999);
      Pairs[I].Value := Trim(L[I * 2 + 1]);
      if Pairs[I].Code = -9999 then
        raise Exception.CreateFmt('DXF inválido perto da linha %d.', [I * 2 + 1]);
    end;
  finally
    L.Free;
  end;
end;

procedure TImporter.ReadHeader;
var I: Integer;
begin
  for I := 0 to High(Pairs) - 1 do
    if (Pairs[I].Code = 9) and (Pairs[I].Value = '$INSUNITS') and (Pairs[I + 1].Code = 70) then
    begin
      case StrToIntDef(Pairs[I + 1].Value, 0) of
        1: Info.Scale := 25.4;
        2: Info.Scale := 304.8;
        5: Info.Scale := 10;
        6: Info.Scale := 1000;
        7: Info.Scale := 1e6;
        8: Info.Scale := 25.4e-6;
        9: Info.Scale := 25.4e-3;
        10: Info.Scale := 914.4;
        14: Info.Scale := 100;
      else
        Info.Scale := 1;
      end;
      Exit;
    end
    else if (Pairs[I].Code = 0) and (Pairs[I].Value = 'ENDSEC') then
      ;
end;

procedure TImporter.IndexBlocks;
var I: Integer; InBlocks: Boolean; Name: string; K: Integer;
begin
  InBlocks := False;
  I := 0;
  while I <= High(Pairs) do
  begin
    if (Pairs[I].Code = 2) and (I > 0) and (Pairs[I - 1].Code = 0) and (Pairs[I - 1].Value = 'SECTION') then
      InBlocks := Pairs[I].Value = 'BLOCKS';
    if InBlocks and (Pairs[I].Code = 0) and (Pairs[I].Value = 'BLOCK') then
    begin
      Name := '';
      K := I + 1;
      while (K <= High(Pairs)) and (Pairs[K].Code <> 0) do
      begin
        if (Pairs[K].Code = 2) and (Name = '') then Name := Pairs[K].Value;
        Inc(K);
      end;
      if Name <> '' then Blocks.AddOrSetValue(UpperCase(Name), K);
      I := K;
      Continue;
    end;
    Inc(I);
  end;
end;

procedure TImporter.AddLine(const Xf: TXf; X1, Y1, X2, Y2: Double);
var A, B: TPt;
begin
  A := XfPt(Xf, X1, Y1); B := XfPt(Xf, X2, Y2);
  if Hypot(A.X - B.X, A.Y - B.Y) < 1e-9 then Exit;
  if NItems >= Length(Items) then SetLength(Items, Max(64, Length(Items) * 2));
  Items[NItems] := Default(TItem);
  Items[NItems].Op := opLine;
  Items[NItems].X1 := A.X; Items[NItems].Y1 := A.Y; Items[NItems].X2 := B.X; Items[NItems].Y2 := B.Y;
  Inc(NItems);
  Inc(Info.Lines);
end;

procedure TImporter.AddArc(const Xf: TXf; CX, CY, R, A0, A1: Double);
var C, P0, P1, T: TPt; Uniform: Boolean; N, K: Integer;
begin
  if R <= 1e-9 then Exit;
  Uniform := SameValue(Hypot(Xf.A, Xf.C), Hypot(Xf.B, Xf.D), 1e-6) and (Abs(Xf.A * Xf.B + Xf.C * Xf.D) < 1e-6);
  if not Uniform then
  begin
    { escala diferente em X e Y: o arco vira elipse; aproxima por retas }
    while A1 <= A0 do A1 := A1 + 360;
    N := Max(4, Round(64 * (A1 - A0) / 360));
    for K := 1 to N do
      AddLine(Xf, CX + R * Cos(DegToRad(A0 + (A1 - A0) * (K - 1) / N)), CY + R * Sin(DegToRad(A0 + (A1 - A0) * (K - 1) / N)),
        CX + R * Cos(DegToRad(A0 + (A1 - A0) * K / N)), CY + R * Sin(DegToRad(A0 + (A1 - A0) * K / N)));
    Inc(Info.Approx);
    Exit;
  end;
  C := XfPt(Xf, CX, CY);
  P0 := XfPt(Xf, CX + R * Cos(DegToRad(A0)), CY + R * Sin(DegToRad(A0)));
  P1 := XfPt(Xf, CX + R * Cos(DegToRad(A1)), CY + R * Sin(DegToRad(A1)));
  if Xf.Mirror then begin T := P0; P0 := P1; P1 := T; end;   { espelhado: sentido invertido }
  if NItems >= Length(Items) then SetLength(Items, Max(64, Length(Items) * 2));
  Items[NItems] := Default(TItem);
  Items[NItems].Op := opArc;
  Items[NItems].CX := C.X; Items[NItems].CY := C.Y; Items[NItems].R := R * Hypot(Xf.A, Xf.C);
  Items[NItems].X1 := P0.X; Items[NItems].Y1 := P0.Y; Items[NItems].X2 := P1.X; Items[NItems].Y2 := P1.Y;
  Inc(NItems);
  Inc(Info.Arcs);
end;

procedure TImporter.AddCircle(const Xf: TXf; CX, CY, R: Double);
var C: TPt;
begin
  if R <= 1e-9 then Exit;
  C := XfPt(Xf, CX, CY);
  if NItems >= Length(Items) then SetLength(Items, Max(64, Length(Items) * 2));
  Items[NItems] := Default(TItem);
  Items[NItems].Op := opCircle;
  Items[NItems].CX := C.X; Items[NItems].CY := C.Y; Items[NItems].R := R * Hypot(Xf.A, Xf.C);
  Inc(NItems);
  Inc(Info.Circles);
end;

{ trecho de polilinha com "bulge" = tan(angulo/4); positivo = anti-horario }
procedure TImporter.AddBulge(const Xf: TXf; X1, Y1, X2, Y2, Bulge: Double);
var Chord, Theta, R, MX, MY, H, CX, CY, A0, A1, NX, NY: Double;
begin
  if Abs(Bulge) < 1e-9 then begin AddLine(Xf, X1, Y1, X2, Y2); Exit; end;
  Chord := Hypot(X2 - X1, Y2 - Y1);
  if Chord < 1e-12 then Exit;
  Theta := 4 * ArcTan(Abs(Bulge));
  R := Chord / (2 * Sin(Theta / 2));
  MX := (X1 + X2) / 2; MY := (Y1 + Y2) / 2;
  H := R * Cos(Theta / 2);
  NX := -(Y2 - Y1) / Chord; NY := (X2 - X1) / Chord;   { normal a esquerda da corda }
  if Bulge > 0 then begin CX := MX + NX * H; CY := MY + NY * H; end
  else begin CX := MX - NX * H; CY := MY - NY * H; end;
  A0 := RadToDeg(ArcTan2(Y1 - CY, X1 - CX));
  A1 := RadToDeg(ArcTan2(Y2 - CY, X2 - CX));
  if Bulge > 0 then AddArc(Xf, CX, CY, R, A0, A1)
  else AddArc(Xf, CX, CY, R, A1, A0);
end;

procedure TImporter.ReadEntities(First: Integer; const Xf: TXf; StopAtEndBlk: Boolean);
var
  I, K, N, Flags, Idx: Integer; Kind: string; G: array[0..99] of Double;
  Xs, Ys, Bs: array of Double; Closed: Boolean; Sub: TXf; Name: string;
  Ang, Sx, Sy, Rx, Ry, MajX, MajY, Ratio, T0, T1, T, Px, Py, Lx, Ly: Double; Seg: Integer;

  procedure ReadGroups(var At: Integer);
  begin
    FillChar(G, SizeOf(G), 0);
    while (At <= High(Pairs)) and (Pairs[At].Code <> 0) do
    begin
      if (Pairs[At].Code >= 0) and (Pairs[At].Code <= 99) then G[Pairs[At].Code] := NumOf(Pairs[At].Value);
      Inc(At);
    end;
  end;

  procedure Poly(Count: Integer; IsClosed: Boolean);
  var J: Integer;
  begin
    for J := 0 to Count - 2 do AddBulge(Xf, Xs[J], Ys[J], Xs[J + 1], Ys[J + 1], Bs[J]);
    if IsClosed and (Count > 2) then AddBulge(Xf, Xs[Count - 1], Ys[Count - 1], Xs[0], Ys[0], Bs[Count - 1]);
  end;

begin
  I := First;
  while I <= High(Pairs) do
  begin
    if Pairs[I].Code <> 0 then begin Inc(I); Continue; end;
    Kind := Pairs[I].Value;
    if (Kind = 'ENDSEC') or (StopAtEndBlk and (Kind = 'ENDBLK')) or (Kind = 'EOF') then Exit;
    Inc(I);
    if Kind = 'LINE' then
    begin
      ReadGroups(I);
      AddLine(Xf, G[10], G[20], G[11], G[21]);
    end
    else if Kind = 'CIRCLE' then
    begin
      ReadGroups(I);
      AddCircle(Xf, G[10], G[20], G[40]);
    end
    else if Kind = 'ARC' then
    begin
      ReadGroups(I);
      AddArc(Xf, G[10], G[20], G[40], G[50], G[51]);
    end
    else if Kind = 'LWPOLYLINE' then
    begin
      Xs := nil; Ys := nil; Bs := nil; N := 0; Flags := 0;
      while (I <= High(Pairs)) and (Pairs[I].Code <> 0) do
      begin
        case Pairs[I].Code of
          70: Flags := StrToIntDef(Pairs[I].Value, 0);
          10: begin Inc(N); SetLength(Xs, N); SetLength(Ys, N); SetLength(Bs, N); Xs[N - 1] := NumOf(Pairs[I].Value); Bs[N - 1] := 0; end;
          20: if N > 0 then Ys[N - 1] := NumOf(Pairs[I].Value);
          42: if N > 0 then Bs[N - 1] := NumOf(Pairs[I].Value);
        end;
        Inc(I);
      end;
      Poly(N, (Flags and 1) <> 0);
    end
    else if Kind = 'POLYLINE' then
    begin
      ReadGroups(I);
      Closed := (Round(G[70]) and 1) <> 0;
      if (Round(G[70]) and (16 or 64)) <> 0 then
      begin
        Inc(Info.Ignored);      { malha poligonal 3D }
        while (I <= High(Pairs)) and not ((Pairs[I].Code = 0) and (Pairs[I].Value = 'SEQEND')) do Inc(I);
        Continue;
      end;
      Xs := nil; Ys := nil; Bs := nil; N := 0;
      while (I <= High(Pairs)) and (Pairs[I].Code = 0) and (Pairs[I].Value = 'VERTEX') do
      begin
        Inc(I);
        ReadGroups(I);
        Inc(N); SetLength(Xs, N); SetLength(Ys, N); SetLength(Bs, N);
        Xs[N - 1] := G[10]; Ys[N - 1] := G[20]; Bs[N - 1] := G[42];
      end;
      Poly(N, Closed);
    end
    else if Kind = 'ELLIPSE' then
    begin
      ReadGroups(I);
      MajX := G[11]; MajY := G[21]; Ratio := G[40]; T0 := G[41]; T1 := G[42];
      if T1 <= T0 then T1 := T1 + 2 * Pi;
      Rx := Hypot(MajX, MajY);
      if Rx > 0 then
      begin
        Seg := Max(8, Round(64 * (T1 - T0) / (2 * Pi)));
        for K := 0 to Seg do
        begin
          T := T0 + (T1 - T0) * K / Seg;
          Px := G[10] + MajX * Cos(T) - MajY * Ratio * Sin(T);
          Py := G[20] + MajY * Cos(T) + MajX * Ratio * Sin(T);
          if K > 0 then AddLine(Xf, Lx, Ly, Px, Py);
          Lx := Px; Ly := Py;
        end;
        Inc(Info.Approx);
      end;
    end
    else if Kind = 'SPLINE' then
    begin
      { usa os pontos de ajuste (11/21) quando ha; senao os de controle (10/20) }
      Xs := nil; Ys := nil; N := 0; K := 0; Flags := 0;
      Idx := I;
      while (Idx <= High(Pairs)) and (Pairs[Idx].Code <> 0) do
      begin
        if Pairs[Idx].Code = 11 then Inc(K);
        if Pairs[Idx].Code = 70 then Flags := StrToIntDef(Pairs[Idx].Value, 0);
        Inc(Idx);
      end;
      while (I <= High(Pairs)) and (Pairs[I].Code <> 0) do
      begin
        if ((K > 1) and (Pairs[I].Code = 11)) or ((K <= 1) and (Pairs[I].Code = 10)) then
        begin
          Inc(N); SetLength(Xs, N); SetLength(Ys, N); Xs[N - 1] := NumOf(Pairs[I].Value);
        end
        else if ((K > 1) and (Pairs[I].Code = 21)) or ((K <= 1) and (Pairs[I].Code = 20)) then
          if N > 0 then Ys[N - 1] := NumOf(Pairs[I].Value);
        Inc(I);
      end;
      for K := 1 to N - 1 do AddLine(Xf, Xs[K - 1], Ys[K - 1], Xs[K], Ys[K]);
      if ((Flags and 1) <> 0) and (N > 2) then AddLine(Xf, Xs[N - 1], Ys[N - 1], Xs[0], Ys[0]);
      if N > 1 then Inc(Info.Approx);
    end
    else if Kind = 'INSERT' then
    begin
      Name := '';
      Idx := I;
      while (Idx <= High(Pairs)) and (Pairs[Idx].Code <> 0) do
      begin
        if Pairs[Idx].Code = 2 then Name := UpperCase(Pairs[Idx].Value);
        Inc(Idx);
      end;
      ReadGroups(I);
      Sx := G[41]; Sy := G[42]; Ang := DegToRad(G[50]);
      if Sx = 0 then Sx := 1;
      if Sy = 0 then Sy := 1;
      if (Depth < 16) and Blocks.TryGetValue(Name, Idx) then
      begin
        Sub := Ident;
        Sub.A := Sx * Cos(Ang); Sub.B := -Sy * Sin(Ang);
        Sub.C := Sx * Sin(Ang); Sub.D := Sy * Cos(Ang);
        Sub.E := G[10]; Sub.F := G[20];
        Sub.S := Sqrt(Abs(Sx * Sy));
        Inc(Depth);
        ReadEntities(Idx, XfCompose(Xf, Sub), True);
        Dec(Depth);
        Inc(Info.Blocks);
      end
      else Inc(Info.Ignored);
    end
    else if (Kind = 'VERTEX') or (Kind = 'SEQEND') or (Kind = 'POINT') or (Kind = 'ATTRIB') then
      ReadGroups(I)
    else
    begin
      Inc(Info.Ignored);      { TEXT, MTEXT, DIMENSION, HATCH, SOLID, 3DFACE... }
      ReadGroups(I);
    end;
  end;
end;

function CadImportDXF(const AFileName: string; S: TCadSketch; ACenter: Boolean): TCadDxfImportInfo;
var
  Imp: TImporter; I, J, Start: Integer; Xf: TXf; Snap: array of TPt; NS: Integer; DX, DY: Double;

  procedure Grow(X, Y: Double);
  begin
    Imp.Info.MinX := Min(Imp.Info.MinX, X); Imp.Info.MaxX := Max(Imp.Info.MaxX, X);
    Imp.Info.MinY := Min(Imp.Info.MinY, Y); Imp.Info.MaxY := Max(Imp.Info.MaxY, Y);
  end;

  { une extremidades proximas (0,001 mm) ao primeiro ponto visto }
  procedure SnapPt(var X, Y: Double);
  var K: Integer;
  begin
    for K := 0 to NS - 1 do
      if Hypot(Snap[K].X - X, Snap[K].Y - Y) < 1e-3 then
      begin
        X := Snap[K].X; Y := Snap[K].Y;
        Exit;
      end;
    if NS >= Length(Snap) then SetLength(Snap, Max(64, NS * 2));
    Snap[NS].X := X; Snap[NS].Y := Y;
    Inc(NS);
  end;

begin
  if not FileExists(AFileName) then raise Exception.Create('Arquivo não encontrado: ' + AFileName);
  Imp := TImporter.Create;
  try
    Imp.Load(AFileName);
    Imp.ReadHeader;
    Imp.IndexBlocks;
    Start := -1;
    for I := 0 to High(Imp.Pairs) - 1 do
      if (Imp.Pairs[I].Code = 0) and (Imp.Pairs[I].Value = 'SECTION') and (Imp.Pairs[I + 1].Value = 'ENTITIES') then
      begin
        Start := I + 2;
        Break;
      end;
    if Start < 0 then raise Exception.Create('DXF sem seção ENTITIES.');
    Xf := Ident;
    Xf.A := Imp.Info.Scale; Xf.D := Imp.Info.Scale; Xf.S := Imp.Info.Scale;
    Imp.ReadEntities(Start, Xf, False);
    if Imp.NItems = 0 then raise Exception.Create('O DXF não tem linhas, arcos nem círculos.');
    Imp.Info.MinX := MaxDouble; Imp.Info.MinY := MaxDouble; Imp.Info.MaxX := -MaxDouble; Imp.Info.MaxY := -MaxDouble;
    for I := 0 to Imp.NItems - 1 do
      with Imp.Items[I] do
        if Op = opCircle then begin Grow(CX - R, CY - R); Grow(CX + R, CY + R); end
        else begin Grow(X1, Y1); Grow(X2, Y2); end;
    DX := 0; DY := 0;
    if ACenter then
    begin
      DX := -(Imp.Info.MinX + Imp.Info.MaxX) / 2;
      DY := -(Imp.Info.MinY + Imp.Info.MaxY) / 2;
    end;
    NS := 0; Snap := nil;
    for I := 0 to Imp.NItems - 1 do
      with Imp.Items[I] do
      begin
        X1 := X1 + DX; Y1 := Y1 + DY; X2 := X2 + DX; Y2 := Y2 + DY; CX := CX + DX; CY := CY + DY;
        if Op <> opCircle then begin SnapPt(X1, Y1); SnapPt(X2, Y2); end;
        case Op of
          opLine: S.AddLine(X1, Y1, X2, Y2);
          opArc: S.AddArc(CX, CY, X1, Y1, X2, Y2);
          opCircle: S.AddCircle(CX, CY, R);
        end;
      end;
    Result := Imp.Info;
    Result.MinX := Result.MinX + DX; Result.MaxX := Result.MaxX + DX;
    Result.MinY := Result.MinY + DY; Result.MaxY := Result.MaxY + DY;
    if Result.Ignored > 0 then
      Result.Warning := Format('%d entidades ignoradas (textos, cotas, hachuras ou 3D).', [Result.Ignored]);
    J := 0;
    if J <> 0 then ;
  finally
    Imp.Free;
  end;
end;

end.
