unit multiphysics_tests;

{ Tipos de teste do MultiPhysics e as etapas de cada um. O programa abre sem
  opcoes; Novo teste escolhe um tipo e a janela mostra so as etapas dele. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses SysUtils, multiphysics_types;

type
  TTestKind = (tkNone, tkStatic, tkContact, tkThermal, tkThermoMech, tkModal, tkLife, tkCFD, tkDrag, tkFloat,
    tkMotor, tkCNC, tkBoard, tkNetlist, tkVirtualAxis);

  TTestStep = (tsData, tsParts, tsContacts, tsMaterial, tsLoads, tsMesh, tsSolve, tsResults,
    tsLifeMaterial, tsLifeLoads, tsLifeResult,
    tsFluid, tsTunnel, tsBody, tsFloat,
    tsMotor, tsMotorRun,
    tsAxes, tsProgram, tsProgramCheck, tsMachine,
    tsBoardFile, tsBoardCheck, tsBoardRun,
    tsNetlist, tsNetResult, tsAxisLoad, tsAxisMotor, tsAxisMove, tsAxisResult);
  TTestSteps = array of TTestStep;
  TBoundaryKinds = set of TBoundaryKind;

  TTestInfo = record
    Code: string;             { gravado no .mphys }
    Title: string;
    Description: string;      { uma linha no assistente }
    Files: string;            { extensoes aceitas, separadas por ';'; vazio = nao usa arquivo }
    FilesHint: string;
  end;

const
  TEST_INFO: array[TTestKind] of TTestInfo = (
    (Code: ''; Title: ''; Description: ''; Files: ''; FilesHint: ''),
    (Code: 'static'; Title: 'Resistencia de peca'; Description: 'Deslocamento, tensao e fator de seguranca sob forca ou pressao';
      Files: '.mcad;.massembly;.mphys'; FilesHint: 'Peça do MultiCAD (.mcad), montagem ou outro teste (opcional)'),
    (Code: 'contact'; Title: 'Montagem com contatos'; Description: 'Pecas coladas umas nas outras recebendo carga juntas';
      Files: '.massembly;.mphys'; FilesHint: 'Montagem do MultiAssembly ou outro teste (opcional)'),
    (Code: 'thermal'; Title: 'Termica'; Description: 'Temperatura das pecas com calor, conveccao e potencia dissipada';
      Files: '.massembly;.mphys'; FilesHint: 'Montagem do MultiAssembly ou outro teste (opcional)'),
    (Code: 'thermomech'; Title: 'Termomecanica'; Description: 'Tensao causada pela dilatacao, junto com as cargas';
      Files: '.massembly;.mphys'; FilesHint: 'Montagem do MultiAssembly ou outro teste (opcional)'),
    (Code: 'modal'; Title: 'Vibracao (modal)'; Description: 'Frequencias naturais e formas de vibrar';
      Files: '.massembly;.mphys'; FilesHint: 'Montagem do MultiAssembly ou outro teste (opcional)'),
    (Code: 'life'; Title: 'Fadiga e corrosao'; Description: 'Vida util com carga repetida e perda de espessura';
      Files: ''; FilesHint: 'Este teste não usa arquivo'),
    (Code: 'cfd'; Title: 'Escoamento 3D'; Description: 'Ar ou agua em volta da peca: velocidade, pressao e arrasto';
      Files: '.mcad;.massembly;.mphys'; FilesHint: 'Modelo do MultiCAD (.mcad), montagem ou outro teste (opcional)'),
    (Code: 'drag'; Title: 'Arrasto e empuxo'; Description: 'Conta rapida com area, coeficiente de arrasto e altitude';
      Files: ''; FilesHint: 'Este teste não usa arquivo'),
    (Code: 'float'; Title: 'Flutuacao'; Description: 'Calado, estabilidade e angulo em que o casco vira';
      Files: '.massembly;.mphys'; FilesHint: 'Montagem do MultiAssembly ou outro teste (opcional)'),
    (Code: 'motor'; Title: 'Motor e controle'; Description: 'Fonte, motor DC, carga e controlador ao longo do tempo';
      Files: '.mcad;.mphys'; FilesHint: 'Motor em 3D do MultiCAD (.mcad) ou teste salvo (.mphys) (opcional)'),
    (Code: 'cnc'; Title: 'Maquina CNC'; Description: 'Confere um G-code no curso, na velocidade e no torque da maquina';
      Files: '.nc;.gcode;.ngc;.tap;.cnc;.gco'; FilesHint: 'Programa em G-code (opcional: dá para digitar depois)'),
    (Code: 'board'; Title: 'Placa eletronica'; Description: 'Ligacoes, correntes e o programa rodando na placa';
      Files: '.mpcb;.lpcb;.hex;.json'; FilesHint: 'Placa do MakePCB ou LaserPCB e o programa .hex'),
    (Code: 'netlist'; Title: 'Circuito (netlist)'; Description: 'Tensoes em DC, no tempo e na frequencia, no estilo SPICE';
      Files: '.cir;.net;.sp;.txt'; FilesHint: 'Netlist (opcional: dá para digitar depois)'),
    (Code: 'virtual_axis'; Title: 'Eixo virtual'; Description: 'Simula motor de passo, carga, torque e perda de passos';
      Files: ''; FilesHint: 'Este teste não usa arquivo'));

{ MultiPart: a etapa Contatos entra quando ha mais de uma peca }
function StepsOf(Kind: TTestKind; MultiPart: Boolean = False): TTestSteps;
function StepTitle(Kind: TTestKind; Step: TTestStep): string;
function KindFromCode(const Code: string): TTestKind;
function HasStep(const Steps: TTestSteps; Step: TTestStep): Boolean;
{ usa pecas, malha e a vista 3D }
function IsPartsKind(Kind: TTestKind): Boolean;
{ resolvido por elementos finitos }
function IsFEMKind(Kind: TTestKind): Boolean;
{ condicoes que fazem sentido em cada tipo }
function AllowedBC(Kind: TTestKind): TBoundaryKinds;
function AcceptsFile(Kind: TTestKind; const FileName: string): Boolean;
{ arquivo antigo, sem o tipo gravado }
function InferKind(const Physics: array of TPhysicsKind; Contacts: Integer): TTestKind;

implementation

function StepsOf(Kind: TTestKind; MultiPart: Boolean): TTestSteps;

  procedure Put(const A: array of TTestStep);
  var
    I: Integer;
  begin
    for I := 0 to High(A) do
    begin
      if (A[I] = tsContacts) and (Kind <> tkContact) and not MultiPart then Continue;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := A[I];
    end;
  end;

begin
  Result := nil;
  if Kind = tkNone then Exit;
  Put([tsData]);
  case Kind of
    tkStatic, tkContact, tkThermal, tkThermoMech, tkModal:
      Put([tsParts, tsContacts, tsMaterial, tsLoads, tsMesh, tsSolve, tsResults]);
    tkLife: Put([tsLifeMaterial, tsLifeLoads, tsLifeResult]);
    tkCFD: Put([tsParts, tsMesh, tsFluid, tsTunnel, tsResults]);
    tkDrag: Put([tsFluid, tsBody]);
    tkFloat: Put([tsParts, tsMaterial, tsMesh, tsFluid, tsFloat]);
    tkMotor: Put([tsMotor, tsMotorRun]);
    tkCNC: Put([tsAxes, tsProgram, tsProgramCheck, tsMachine]);
    tkBoard: Put([tsBoardFile, tsBoardCheck, tsBoardRun]);
    tkNetlist: Put([tsNetlist, tsNetResult]);
    tkVirtualAxis: Put([tsAxisLoad, tsAxisMotor, tsAxisMove, tsAxisResult]);
  end;
end;

function StepTitle(Kind: TTestKind; Step: TTestStep): string;
begin
  case Step of
    tsData: Result := 'Dados do teste';
    tsParts: Result := 'Pecas';
    tsContacts: Result := 'Contatos';
    tsMaterial: Result := 'Materiais';
    tsLoads:
      case Kind of
        tkThermal: Result := 'Calor e temperaturas';
        tkModal: Result := 'Fixacoes';
        tkThermoMech: Result := 'Calor, fixacoes e cargas';
        else Result := 'Fixacoes e cargas';
      end;
    tsMesh: Result := 'Malha';
    tsSolve: Result := 'Analise';
    tsResults: Result := 'Resultados';
    tsLifeMaterial: Result := 'Material e ambiente';
    tsLifeLoads: Result := 'Carga repetida';
    tsLifeResult: Result := 'Vida util';
    tsFluid: Result := 'Fluido';
    tsTunnel: Result := 'Tunel de vento';
    tsBody: Result := 'Corpo e calculo';
    tsFloat: Result := 'Flutuacao';
    tsMotor: Result := 'Fonte e motor';
    tsMotorRun: Result := 'Ensaio';
    tsAxes: Result := 'Maquina';
    tsProgram: Result := 'Programa';
    tsProgramCheck: Result := 'Verificacao';
    tsMachine: Result := 'Falhas e homing';
    tsBoardFile: Result := 'Placa e programa';
    tsBoardCheck: Result := 'Ligacoes';
    tsBoardRun: Result := 'Rodar o programa';
    tsNetlist: Result := 'Netlist';
    tsNetResult, tsAxisResult: Result := 'Resultado';
    tsAxisLoad: Result := 'Eixo e carga';
    tsAxisMotor: Result := 'Motor';
    tsAxisMove: Result := 'Movimento';
  end;
end;

function KindFromCode(const Code: string): TTestKind;
begin
  for Result := Succ(tkNone) to High(TTestKind) do
    if SameText(TEST_INFO[Result].Code, Code) then Exit;
  Result := tkNone;
end;

function HasStep(const Steps: TTestSteps; Step: TTestStep): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to High(Steps) do if Steps[I] = Step then Exit;
  Result := False;
end;

function IsPartsKind(Kind: TTestKind): Boolean;
begin
  Result := HasStep(StepsOf(Kind), tsParts);
end;

function IsFEMKind(Kind: TTestKind): Boolean;
begin
  Result := Kind in [tkStatic, tkContact, tkThermal, tkThermoMech, tkModal];
end;

function AllowedBC(Kind: TTestKind): TBoundaryKinds;
begin
  case Kind of
    tkThermal: Result := [bkTemperature, bkHeatFlux, bkConvection, bkHeatPower];
    tkModal: Result := [bkFixed, bkDisplacement];
    tkThermoMech: Result := [bkFixed, bkDisplacement, bkForce, bkPressure, bkGravity, bkTemperature, bkHeatFlux, bkConvection, bkHeatPower];
    else Result := [bkFixed, bkDisplacement, bkForce, bkPressure, bkGravity];
  end;
end;

function AcceptsFile(Kind: TTestKind; const FileName: string): Boolean;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(FileName));
  Result := (E <> '') and (Pos(';' + E + ';', ';' + TEST_INFO[Kind].Files + ';') > 0);
end;

function InferKind(const Physics: array of TPhysicsKind; Contacts: Integer): TTestKind;
var
  I: Integer;
  S, T, M, F: Boolean;
begin
  S := False; T := False; M := False; F := False;
  for I := 0 to High(Physics) do
    case Physics[I] of
      pkStructural: S := True;
      pkThermal: T := True;
      pkModal: M := True;
      pkFluidDrag: F := True;
    end;
  if F then Result := tkCFD
  else if M then Result := tkModal
  else if S and T then Result := tkThermoMech
  else if T then Result := tkThermal
  else if Contacts > 0 then Result := tkContact
  else Result := tkStatic;
end;

end.
