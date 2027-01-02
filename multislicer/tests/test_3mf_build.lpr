program test_3mf_build;
{ 3MF com posicao, rotacao, espelho, componentes e outro .model. Gera os arquivos na pasta temporaria. }
{$mode objfpc}{$H+}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, Math, zipper, multislicer_types, multislicer_mesh, multislicer_3mf;

const
  TETRA = '<mesh><vertices><vertex x="0" y="0" z="0"/><vertex x="1" y="0" z="0"/><vertex x="0" y="2" z="0"/><vertex x="0" y="0" z="3"/></vertices>' +
    '<triangles><triangle v1="0" v2="2" v3="1"/><triangle v1="0" v2="1" v3="3"/><triangle v1="0" v2="3" v3="2"/><triangle v1="1" v2="2" v3="3"/></triangles></mesh>';
var
  Checks: Integer = 0; FN: string; M: TMesh;

procedure Check(V: Boolean; const S: string);
begin
  Inc(Checks);
  if not V then begin Writeln('FAIL: ', S); Halt(1); end;
end;

procedure Make(const AUnit, ARes, ABuild: string; const AOther: string = '');
var Z: TZipper; A, B: TStringStream;
begin
  Z := TZipper.Create; B := nil;
  A := TStringStream.Create('<?xml version="1.0"?><model unit="' + AUnit + '" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" ' +
    'xmlns:p="http://schemas.microsoft.com/3dmanufacturing/production/2015/06"><resources>' + ARes + '</resources>' + ABuild + '</model>');
  try
    Z.FileName := FN; Z.Entries.AddFileEntry(A, '3D/3dmodel.model');
    if AOther <> '' then
    begin
      B := TStringStream.Create('<?xml version="1.0"?><model unit="millimeter"><resources>' + AOther + '</resources><build/></model>');
      Z.Entries.AddFileEntry(B, '3D/Objects/peca.model');
    end;
    Z.ZipAllFiles;
  finally Z.Free; A.Free; B.Free; end;
end;

procedure Box(out L, H: TVec3; out Volume: Double);
var I: Integer; T: TTriangle;
  procedure P(const V: TVec3);
  begin
    L.X := Min(L.X, V.X); L.Y := Min(L.Y, V.Y); L.Z := Min(L.Z, V.Z);
    H.X := Max(H.X, V.X); H.Y := Max(H.Y, V.Y); H.Z := Max(H.Z, V.Z);
  end;
begin
  L.X := 1e9; L.Y := 1e9; L.Z := 1e9; H.X := -1e9; H.Y := -1e9; H.Z := -1e9; Volume := 0;
  for I := 0 to M.Count - 1 do
  begin
    T := M.Triangle(I); P(T.A); P(T.B); P(T.C);
    Volume := Volume + (T.A.X * (T.B.Y * T.C.Z - T.B.Z * T.C.Y) - T.A.Y * (T.B.X * T.C.Z - T.B.Z * T.C.X) + T.A.Z * (T.B.X * T.C.Y - T.B.Y * T.C.X)) / 6;
  end;
end;

procedure Expect(N: Integer; X0, Y0, Z0, X1, Y1, Z1, Vol: Double; const S: string);
var L, H: TVec3; V: Double;
begin
  Check(T3MFImporter.Load(FN, M), S + ': abre');
  Check(M.Count = N, S + ': triangulos ' + IntToStr(M.Count));
  Box(L, H, V);
  Check((Abs(L.X - X0) < 1e-4) and (Abs(L.Y - Y0) < 1e-4) and (Abs(L.Z - Z0) < 1e-4) and
    (Abs(H.X - X1) < 1e-4) and (Abs(H.Y - Y1) < 1e-4) and (Abs(H.Z - Z1) < 1e-4),
    S + Format(': caixa %g %g %g a %g %g %g', [L.X, L.Y, L.Z, H.X, H.Y, H.Z]));
  Check(Abs(V - Vol) < 1e-3 * Abs(Vol), S + Format(': volume %g', [V]));
end;

procedure Refused(const S: string);
var Ok: Boolean;
begin
  Ok := False;
  try T3MFImporter.Load(FN, M); except on E: Exception do Ok := Pos('3MF', E.Message) = 1; end;
  Check(Ok, S);
end;

begin
  FN := IncludeTrailingPathDelimiter(GetTempDir) + 'test_3mf_build_' + IntToStr(GetProcessID) + '.3mf';
  M := TMesh.Create;
  try
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '');
    Expect(4, 0, 0, 0, 1, 2, 3, 1, 'sem build');
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '<build><item objectid="1" transform="1 0 0 0 1 0 0 0 1 10 20 5"/></build>');
    Expect(4, 10, 20, 5, 11, 22, 8, 1, 'deslocado');
    Make('inch', '<object id="1">' + TETRA + '</object>', '<build><item objectid="1" transform="1 0 0 0 1 0 0 0 1 1 0 0"/></build>');
    Expect(4, 25.4, 0, 0, 50.8, 50.8, 76.2, 16387.064, 'polegada');
    { 90 graus em Z: x vai para y, y vai para -x }
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '<build><item objectid="1" transform="0 1 0 -1 0 0 0 0 1 0 0 0"/></build>');
    Expect(4, -2, 0, 0, 0, 1, 3, 1, 'girado');
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '<build><item objectid="1" transform="-1 0 0 0 1 0 0 0 1 0 0 0"/></build>');
    Expect(4, -1, 0, 0, 0, 2, 3, 1, 'espelhado continua com volume positivo');
    { so o item da mesa entra: o objeto 2, solto, fica fora; componente: dobra e desloca, depois o item desloca }
    Make('millimeter', '<object id="1">' + TETRA + '</object><object id="2">' + TETRA + '</object><object id="3"><components>' +
      '<component objectid="1"/><component objectid="1" transform="2 0 0 0 2 0 0 0 2 10 0 0"/></components></object>',
      '<build><item objectid="3" transform="1 0 0 0 1 0 0 0 1 0 100 0"/></build>');
    Expect(8, 0, 100, 0, 12, 104, 6, 9, 'componentes');
    Make('millimeter', '<object id="3"><components><component p:path="/3D/Objects/peca.model" objectid="7" transform="1 0 0 0 1 0 0 0 1 5 0 0"/></components></object>',
      '<build><item objectid="3"/></build>', '<object id="7">' + TETRA + '</object>');
    Expect(4, 5, 0, 0, 6, 2, 3, 1, 'outro .model');
    Make('millimeter', '<object id="3"><components><component objectid="3"/></components></object>', '<build><item objectid="3"/></build>');
    Refused('ciclo recusado');
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '<build><item objectid="9"/></build>');
    Refused('objeto que falta recusado');
    Make('millimeter', '<object id="1">' + TETRA + '</object>', '<build><item objectid="1" transform="1 0 0"/></build>');
    Refused('transformacao incompleta recusada');
  finally M.Free; DeleteFile(FN); end;
  Writeln('PASS: ', Checks, ' checks (3MF com posicao, componentes e outro .model)');
end.
