program proto_linguagem;
{ Prototipo da linguagem do MultiArm (multiarm/docs/LINGUAGEM.md), com robo e camera falsos.
  Prova que os exemplos de samples/visao compilam e rodam no PascalScript. Uso: proto_linguagem arquivo.mpas ... }
{$mode delphi}{$H+}
uses SysUtils, Classes, uPSCompiler, uPSRuntime, uPSUtils;
type
  TObjeto = packed record Id: Integer; Nome: string; X, Y, Z, Angulo, Largura, Comprimento, Altura, Confianca: Double; Duvidoso: Boolean; end;
  TObjetos = array of TObjeto;
  TLugar = packed record Id: Integer; Area: string; X, Y: Double; Livre: Boolean; end;
  TTrajetoria = packed record Id: Integer; X, Y, Z: Double; Valida: Boolean; Erro: Double; Motivo: string; end;
  TRobo = class
    procedure Velocidade(P: Double); procedure MoverPara(X, Y, Z: Double);
    function Calcular(X, Y, Z, S: Double): TTrajetoria; procedure Seguir(const T: TTrajetoria); procedure Inicio; end;
  TGarra = class procedure Abrir; procedure Fechar; end;
  TCamera = class procedure Usar(const N: string); function Capturar: Boolean; end;
  TVisao = class function Detectar(const N, A: string): TObjetos; function DetectarTodos(const A: string; H: Double): TObjetos;
    procedure Ignorar(const O: TObjeto; const M: string); end;
  TAreas = class procedure Definir(const N: string; const P: array of Double);
    function LugarLivre(const A: string; const O: TObjeto; F: Double): TLugar; procedure Ocupar(const L: TLugar); end;
var Robo: TRobo; Garra: TGarra; Camera: TCamera; Visao: TVisao; Areas: TAreas; Rest, Slot, Moves: Integer; Fora: Boolean;
procedure P(const S: string); begin WriteLn('   ', S); end;
procedure TRobo.Velocidade(P: Double); begin end;
procedure TRobo.MoverPara(X, Y, Z: Double); begin Inc(Moves); end;
function TRobo.Calcular(X, Y, Z, S: Double): TTrajetoria; begin Result.Id := 7; Result.X := X; Result.Y := Y; Result.Z := Z; Result.Valida := not Fora; Result.Erro := 0.1; Result.Motivo := ''; if Fora then Result.Motivo := 'longe demais'; end;
procedure TRobo.Seguir(const T: TTrajetoria); begin if (T.Id <> 7) or not T.Valida then P('SEGUIR ERRADO'); Inc(Moves); end;
procedure TRobo.Inicio; begin end;
procedure TGarra.Abrir; begin end; procedure TGarra.Fechar; begin Dec(Rest); end;
procedure TCamera.Usar(const N: string); begin P('camera ' + N); end;
function TCamera.Capturar: Boolean; begin Result := True; end;
function Mk: TObjetos; var I: Integer; begin SetLength(Result, Rest); for I := 0 to Rest - 1 do begin
  FillChar(Result[I], SizeOf(TObjeto), 0); Result[I].Id := I; Result[I].Nome := 'peca'; Result[I].X := 130 + 10 * I; Result[I].Y := -60.5; Result[I].Z := 20; Result[I].Confianca := 91; end; end;
function TVisao.Detectar(const N, A: string): TObjetos; begin Result := Mk; end;
function TVisao.DetectarTodos(const A: string; H: Double): TObjetos; begin Result := Mk; end;
procedure TVisao.Ignorar(const O: TObjeto; const M: string); begin P(Format('ignora %d X=%.1f %s', [O.Id, O.X, M])); Dec(Rest); end;
procedure TAreas.Definir(const N: string; const P: array of Double); var I: Integer; S: string; begin S := ''; for I := 0 to High(P) do S := S + Format(' %.0f', [P[I]]); WriteLn('   area ', N, S); end;
function TAreas.LugarLivre(const A: string; const O: TObjeto; F: Double): TLugar; begin Inc(Slot); Result.Id := Slot; Result.Area := A; Result.X := 130; Result.Y := 30; Result.Livre := O.X > 100; end;
procedure TAreas.Ocupar(const L: TLugar); begin P(Format('ocupa %s %d', [L.Area, L.Id])); end;
procedure Registrar(const S: string); begin P('log ' + S); end;
procedure Falhar(const S: string); begin raise Exception.Create(S); end;
function Fmt(const S: string; const A: array of const): string; begin Result := Format(S, A); end;
function OnUses(C: TPSPascalCompiler; const Name: tbtString): Boolean;
begin
  Result := Name = 'SYSTEM'; if not Result then Exit;
  C.AddTypeS('TObjeto', 'record Id: Integer; Nome: string; X, Y, Z, Angulo, Largura, Comprimento, Altura, Confianca: Double; Duvidoso: Boolean; end');
  C.AddTypeS('TObjetos', 'array of TObjeto');
  C.AddTypeS('TLugar', 'record Id: Integer; Area: string; X, Y: Double; Livre: Boolean; end');
  C.AddTypeS('TTrajetoria', 'record Id: Integer; X, Y, Z: Double; Valida: Boolean; Erro: Double; Motivo: string; end');
  with C.AddClassN(nil, 'TRobo') do begin RegisterMethod('procedure Velocidade(P: Double)'); RegisterMethod('procedure MoverPara(X, Y, Z: Double)');
    RegisterMethod('function Calcular(X, Y, Z, S: Double): TTrajetoria'); RegisterMethod('procedure Seguir(const T: TTrajetoria)'); RegisterMethod('procedure Inicio'); end;
  with C.AddClassN(nil, 'TGarra') do begin RegisterMethod('procedure Abrir'); RegisterMethod('procedure Fechar'); end;
  with C.AddClassN(nil, 'TCamera') do begin RegisterMethod('procedure Usar(const N: string)'); RegisterMethod('function Capturar: Boolean'); end;
  with C.AddClassN(nil, 'TVisao') do begin RegisterMethod('function Detectar(const N, A: string): TObjetos'); RegisterMethod('function DetectarTodos(const A: string; H: Double): TObjetos'); RegisterMethod('procedure Ignorar(const O: TObjeto; const M: string)'); end;
  with C.AddClassN(nil, 'TAreas') do begin RegisterMethod('procedure Definir(const N: string; const P: array of Double)'); RegisterMethod('function LugarLivre(const A: string; const O: TObjeto; F: Double): TLugar'); RegisterMethod('procedure Ocupar(const L: TLugar)'); end;
  AddImportedClassVariable(C, 'Robo', 'TRobo'); AddImportedClassVariable(C, 'Garra', 'TGarra'); AddImportedClassVariable(C, 'Camera', 'TCamera');
  AddImportedClassVariable(C, 'Visao', 'TVisao'); AddImportedClassVariable(C, 'Areas', 'TAreas');
  C.AddDelphiFunction('procedure Registrar(const S: string)'); C.AddDelphiFunction('procedure Falhar(const S: string)');
  C.AddDelphiFunction('function Format(const S: string; const A: array of const): string');
end;
procedure Run(const F: string; ARest: Integer);
var C: TPSPascalCompiler; E: TPSExec; CI: TPSRuntimeClassImporter; D: tbtString; I: Integer; L: TStringList;
begin
  WriteLn('== ', ExtractFileName(F), ' objetos=', ARest, ' fora=', Fora); Rest := ARest; Slot := 0; Moves := 0;
  L := TStringList.Create; L.LoadFromFile(F);
  C := TPSPascalCompiler.Create; E := TPSExec.Create; CI := TPSRuntimeClassImporter.Create;
  C.OnUses := OnUses; C.AllowNoBegin := False;
  if not C.Compile(L.Text) then begin for I := 0 to C.MsgCount - 1 do WriteLn('  ', C.Msg[I].MessageToString); Exit; end;
  for I := 0 to C.MsgCount - 1 do WriteLn('  ', C.Msg[I].MessageToString);
  C.GetOutput(D);
  with CI.Add(TRobo) do begin RegisterMethod(@TRobo.Velocidade, 'Velocidade'); RegisterMethod(@TRobo.MoverPara, 'MoverPara'); RegisterMethod(@TRobo.Calcular, 'Calcular'); RegisterMethod(@TRobo.Seguir, 'Seguir'); RegisterMethod(@TRobo.Inicio, 'Inicio'); end;
  with CI.Add(TGarra) do begin RegisterMethod(@TGarra.Abrir, 'Abrir'); RegisterMethod(@TGarra.Fechar, 'Fechar'); end;
  with CI.Add(TCamera) do begin RegisterMethod(@TCamera.Usar, 'Usar'); RegisterMethod(@TCamera.Capturar, 'Capturar'); end;
  with CI.Add(TVisao) do begin RegisterMethod(@TVisao.Detectar, 'Detectar'); RegisterMethod(@TVisao.DetectarTodos, 'DetectarTodos'); RegisterMethod(@TVisao.Ignorar, 'Ignorar'); end;
  with CI.Add(TAreas) do begin RegisterMethod(@TAreas.Definir, 'Definir'); RegisterMethod(@TAreas.LugarLivre, 'LugarLivre'); RegisterMethod(@TAreas.Ocupar, 'Ocupar'); end;
  RegisterClassLibraryRuntime(E, CI);
  E.RegisterDelphiFunction(@Registrar, 'Registrar', cdRegister); E.RegisterDelphiFunction(@Falhar, 'Falhar', cdRegister); E.RegisterDelphiFunction(@Fmt, 'Format', cdRegister);
  if not E.LoadData(D) then begin WriteLn('LOAD NAO'); Exit; end;
  SetVariantToClass(E.GetVarNo(E.GetVar('ROBO')), Robo); SetVariantToClass(E.GetVarNo(E.GetVar('GARRA')), Garra);
  SetVariantToClass(E.GetVarNo(E.GetVar('CAMERA')), Camera); SetVariantToClass(E.GetVarNo(E.GetVar('VISAO')), Visao); SetVariantToClass(E.GetVarNo(E.GetVar('AREAS')), Areas);
  if E.RunScript and (E.ExceptionCode = erNoError) then WriteLn('  OK movimentos=', Moves)
  else WriteLn('  PAROU: ', PSErrorToString(E.ExceptionCode, E.ExceptionString), ' movimentos=', Moves);
end;
var I: Integer;
begin
  FormatSettings.DecimalSeparator := '.';
  Robo := TRobo.Create; Garra := TGarra.Create; Camera := TCamera.Create; Visao := TVisao.Create; Areas := TAreas.Create;
  for I := 1 to ParamCount do try Fora := False; Run(ParamStr(I), 3); if I = 3 then begin Fora := True; Run(ParamStr(I), 2); end; except on E: Exception do WriteLn('  EXC ', E.ClassName, ' ', E.Message); end;
end.
