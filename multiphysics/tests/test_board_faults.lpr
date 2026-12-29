program test_board_faults;
{ 21 defeitos postos em placas certas: a analise tem de apontar cada um, e as
  placas certas nao podem ter erro. Localiza as amostras a partir do executavel. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, makepcb_model, makepcb_library, makepcb_route, multiphysics_check, multiphysics_board, multiphysics_boardsim;
var R: string;
    B: TSimBoard; S: TBoardSim; M: array of array of Integer; Found: string; Errors: Integer; Volt: Double = 5; NoSup: Boolean = False;
{ O runner executa na pasta do teste; a raiz pode estar varios niveis acima. }
function FindSamplesRoot(const StartDir: string): string;
var Dir, ParentDir: string;
begin
  Result := '';
  Dir := IncludeTrailingPathDelimiter(ExpandFileName(StartDir));
  repeat
    if DirectoryExists(Dir + 'projects/samples') then
      Exit(Dir + 'projects/samples/');
    ParentDir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
    if (ParentDir = '') or (IncludeTrailingPathDelimiter(ParentDir) = Dir) then Exit;
    Dir := IncludeTrailingPathDelimiter(ParentDir);
  until False;
end;

procedure Load(const F: string);
var I,J: Integer;
begin
  FreeAndNil(S); FreeAndNil(B); B := TSimBoard.Create; B.LoadFromFile(R+F); MPRipUp(B.Doc); B.Doc.ComputeNets;
  SetLength(M, B.Doc.ComponentCount);
  for I:=0 to High(M) do begin SetLength(M[I], B.Doc.Component(I).PadCount); for J:=0 to High(M[I]) do M[I][J]:=B.Doc.PadNet(I,J); end;
end;
function C(const N: string): Integer; begin Result:=B.Doc.IndexOfComponent(B.Doc.FindComponent(N)); if Result<0 then raise Exception.Create('?'+N); end;
procedure Mv(const A: string; P: Integer; const D: string; Q: Integer); begin if D='' then M[C(A)][P-1]:=-1 else M[C(A)][P-1]:=M[C(D)][Q-1]; end;
procedure Merge(const A: string; P: Integer; const D: string; Q: Integer);
var X,Y,I,J: Integer; begin X:=M[C(A)][P-1]; Y:=M[C(D)][Q-1]; for I:=0 to High(M) do for J:=0 to High(M[I]) do if M[I][J]=X then M[I][J]:=Y; end;
procedure Swap(const A: string); var T: Integer; begin T:=M[C(A)][0]; M[C(A)][0]:=M[C(A)][1]; M[C(A)][1]:=T; end;
{ Want: trecho que precisa aparecer; '' = placa certa, sem nenhum erro }
procedure Go(const T, Want: string; const Hex: string = '');
var D: TMPDocument; I,J,N,LC,LP,MaxN: Integer; F: TBoardFindings; P: string; K: Integer; X: TSimBoard;
  procedure Show(const Fs: TBoardFindings);
  var Q: Integer;
  begin for Q:=0 to High(Fs) do begin if (Pos('Nao roteada',Fs[Q].Text)>0) or (Pos('não tem modelo',Fs[Q].Text)>0) then Continue; Found := Found + Fs[Q].Text + ' | '; if FindingLevelName(Fs[Q].Level) = 'ERRO' then Inc(Errors); end; end;
begin
  D:=TMPDocument.Create; D.FromJSON(B.Doc.ToJSON,@MakePCBLibrary.Find);
  while D.WireCount>0 do D.DeleteWire(D.WireCount-1);
  MaxN:=0; for I:=0 to High(M) do for J:=0 to High(M[I]) do MaxN:=Max(MaxN,M[I][J]);
  for N:=0 to MaxN do begin LC:=-1; LP:=-1; for I:=0 to High(M) do for J:=0 to High(M[I]) do if M[I][J]=N then begin if LC>=0 then D.AddWire(LC,LP,I,J); LC:=I; LP:=J; end; end;
  X:=TSimBoard.Create; X.Assign(D);
  if (X.MCU<0) and not NoSup then begin X.NetPlus:=X.Doc.PadNet(X.Doc.IndexOfComponent(X.Doc.FindComponent('TB1')),0); X.NetMinus:=X.Doc.PadNet(X.Doc.IndexOfComponent(X.Doc.FindComponent('TB1')),1); end;
  Found := ''; Errors := 0; Show(X.Analyze);
  S:=TBoardSim.Create(X); S.Supply:=Volt; S.Rebuild; S.CheckStatic; Show(S.TakeWarnings);
  if Hex<>'' then begin S.MCU.LoadHexFile(R+Hex); S.Restart; P:=S.Problem; if P<>'' then Found := Found + 'nao roda: ' + P
    else begin for K:=1 to 80 do begin S.Advance(0.05); if K=60 then for I:=0 to High(S.Inputs) do if S.Inputs[I].Comp>=0 then S.SetInput(I,1); end; Show(S.TakeWarnings); end; end;
  if Want = '' then Check(Errors = 0, T + ': nenhum erro ' + Found)
  else Check(Pos(Want, Found) > 0, T + ': aponta "' + Want + '"');
  FreeAndNil(S); X.Free; D.Free; Volt:=5; NoSup:=False;
end;
const SM='arduino/01_semaforo/semaforo'; DM='arduino/02_dimmer_serial/dimmer_serial'; F5='pcb/02_fonte_5v/fonte_5v.mpcb'; PT='pcb/01_pisca_transistores/pisca_transistores.mpcb';
begin
  R := FindSamplesRoot(ExtractFilePath(ExpandFileName(ParamStr(0))));
  if R = '' then R := FindSamplesRoot(GetCurrentDir);
  if R = '' then raise Exception.Create('Pasta projects/samples nao encontrada');
  Load(SM+'.mpcb'); Go('0 semaforo certo', '',SM+'.hex');
  Load(SM+'.mpcb'); Merge('TB1',1,'TB1',2); Go('1 VCC em curto com GND', 'Curto na alimentação',SM+'.hex');
  Load(SM+'.mpcb'); Swap('D1'); Go('2 LED invertido', 'D1 está invertido',SM+'.hex');
  Load(SM+'.mpcb'); Merge('R2',1,'R2',2); Go('3 LED sem resistor', 'D1 recebe 109 mA',SM+'.hex');
  Load(SM+'.mpcb'); Swap('C5'); Go('4 eletrolitico invertido', 'C5 está invertido',SM+'.hex');
  Load(SM+'.mpcb'); Mv('U1',20,'',0); Go('5 AVCC solto', 'U1.20 (VCC) do microcontrolador está solto',SM+'.hex');
  Load(SM+'.mpcb'); Mv('U1',9,'',0); Mv('U1',10,'',0); Go('6 cristal desligado do chip', 'X1 não chega aos pinos do cristal',SM+'.hex');
  Load(SM+'.mpcb'); Mv('U1',1,'TB1',2); Go('7 RESET preso no GND', 'U1.1 (RESET) está ligado ao GND',SM+'.hex');
  Load(SM+'.mpcb'); Merge('U1',14,'U1',15); Go('8 duas saidas ligadas entre si', 'O pino D8 do microcontrolador passa',SM+'.hex');
  Load(SM+'.mpcb'); Merge('U1',14,'U1',8); Go('9 saida em curto com GND', 'O pino D8 do microcontrolador passa 200 mA',SM+'.hex');
  Load(SM+'.mpcb'); Mv('TB1',1,'',0); Go('10 borne de entrada sem ligar no VCC', 'TB1 tem um pino solto',SM+'.hex');
  Load(SM+'.mpcb'); Swap('TB1'); Go('11 borne com polaridade trocada', 'TB1 está com o pino 1 no GND',SM+'.hex');
  Load(SM+'.mpcb'); Volt:=9; Go('12 alimentado com 9 V', 'chega direto no VCC',SM+'.hex');
  Load(SM+'.mpcb'); Mv('SW1',1,'',0); Go('13 botao solto', 'SW1: os pinos 1 e 2',SM+'.hex');
  Load(DM+'.mpcb'); Mv('VR1',3,'',0); Go('14 potenciometro sem VCC', 'VR1: uma das pontas está solta',DM+'.hex');
  Load(SM+'.mpcb'); B.Doc.FindComponent('R2').Value:='330K'; Go('15 resistor do LED de 330K em vez de 330R', 'D1 tem 330 kohm em série',SM+'.hex');
  Load(SM+'.mpcb'); Mv('C3',1,'',0); Mv('C3',2,'',0); Mv('C4',1,'',0); Mv('C4',2,'',0); Go('16 sem desacoplamento', 'C3.1 está solto',SM+'.hex');
  Load(F5); Volt:=12; Go('17 fonte 7805 certa', '');
  Load(F5); NoSup:=True; Go('17b fonte, sem escolher a alimentacao', '');
  Load(F5); Merge('U1',3,'U1',2); Go('18 saida do 7805 em curto com GND', 'U1.2 e U1.3 do regulador estão em curto');
  Load(F5); Volt:=12; Swap('D1'); Go('19 fonte: LED invertido', 'D1 está invertido');
  Load(F5); Volt:=5; Go('19b fonte com 5 V na entrada', 'U1 recebe pouca tensão');
  Load(PT); Go('20a pisca certo', '');
  Load(PT); Merge('R1',1,'R1',2); Go('20 pisca: LED sem resistor', 'R1 está em curto');
  Load(PT); Mv('Q1',2,'TB1',1); Go('21 pisca: base do transistor direto no 5 V', 'Q1: a base está ligada direto');
  B.Free;
  Finish('defeitos de placa');
end.
