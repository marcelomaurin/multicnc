unit multiarm_doctor_track;

{ MultiArm - curso da esteira lido do firmware de transporte do Doctor
  (eletronica/firmware/modulo transporte/Transporte_firmware.ino).

  O firmware mede o curso em passos do motor: CALIBRACAO volta o carro ate o
  fim de curso FIMA1 (zera posSERVA), vai ate o FIMA2 contando os passos e
  volta. O total fica em posFIMSERVA, e o comando POSFIMSERVA responde
  "POSFIMSERVA=<passos>". Os comandos sao comparados com strcmp incluindo o
  "\n" final, portanto a linha termina so com LF.

  O firmware nao converte passos em mm: o MultiArm guarda os mm por passo
  (medida mecanica, feita uma vez) e calcula o curso.

  Cuidados conhecidos do firmware (registrados em docs/tasks.md):
  - abrir a porta costuma reiniciar o Arduino (DTR) e o setup() leva o carro
    ao inicio; posFIMSERVA fica em RAM e volta a 0;
  - posFIMSERVA tambem e regravado quando o FIMA2 solta, logo pode ficar
    alguns blocos de 50 passos abaixo do curso real: na calibracao vale o
    maior valor impresso, que e o do encosto (MaxTravelSteps);
  - CALIBRACAO imprime flgComando=false tres vezes, a primeira logo no inicio:
    o fim e a linha "Fim de calibracao" (CalibrationDone);
  - os lacos de calibracao nao tem limite de tempo no firmware.

  Esta unit e so o protocolo (sem porta): montar comandos e interpretar
  respostas. Deve migrar para o driver Doctor da biblioteca (tarefa L03). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math;

const
  DOCTOR_BAUD = 9600;
  DOCTOR_CMD_TRAVEL = 'POSFIMSERVA'#10;
  DOCTOR_CMD_CALIBRATE = 'CALIBRACAO'#10;
  DOCTOR_TRAVEL_KEY = 'POSFIMSERVA=';
  { tempo de espera pela calibracao (o carro vai e volta) }
  DOCTOR_CALIBRATE_TIMEOUT_MS = 180000;
  DOCTOR_QUERY_TIMEOUT_MS = 4000;
  { espera depois de abrir a porta: o Arduino reinicia e leva o carro ao inicio }
  DOCTOR_BOOT_WAIT_MS = 3000;

type
  { junta os bytes recebidos em linhas e guarda o ultimo POSFIMSERVA= }
  TDoctorTrackReader = class
  private
    FPartial: string;
    FLines: TStringList;
    FTravelSteps: Int64;
    FTravelCount: Integer;
    FUnknownCommand: Boolean;
    FDoneCount: Integer;
    FMaxTravel: Int64;
    FCalEnded, FCalDone: Boolean;
    FIsDoctor: Boolean;
    FVersion: string;
    procedure HandleLine(const ALine: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Reset;
    procedure Feed(const AData: string);
    { quantas respostas POSFIMSERVA= chegaram desde Reset }
    property TravelCount: Integer read FTravelCount;
    property TravelSteps: Int64 read FTravelSteps;
    { o encosto no fim de curso; ao soltar, o firmware regrava um valor menor }
    property MaxTravelSteps: Int64 read FMaxTravel;
    { calibracao terminou e a consulta feita depois dela foi respondida }
    property CalibrationDone: Boolean read FCalDone;
    property UnknownCommand: Boolean read FUnknownCommand;
    { comandos terminados (o firmware imprime flgComando=false ao fim de cada um) }
    property DoneCount: Integer read FDoneCount;
    { True quando a saida serial corresponde ao banner/protocolo do Doctor }
    property IsDoctor: Boolean read FIsDoctor;
    property Version: string read FVersion;
    { ultimas linhas recebidas (para o registro) }
    property Lines: TStringList read FLines;
  end;

{ extrai o nome da porta (ex.: 'COM3 - Doctor' -> 'COM3') }
function ExtractSerialPortName(const AText: string): string;
{ curso em mm; False com AError quando os dados nao servem }
function DoctorTravelMm(ASteps: Int64; AMmPerStep: Double; out AMm: Double; out AError: string): Boolean;

implementation

const
  MAX_LINES = 200;

constructor TDoctorTrackReader.Create;
begin
  inherited Create;
  FLines := TStringList.Create;
end;

destructor TDoctorTrackReader.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

procedure TDoctorTrackReader.Reset;
begin
  FPartial := '';
  FLines.Clear;
  FTravelSteps := 0;
  FTravelCount := 0;
  FUnknownCommand := False;
  FDoneCount := 0;
  FMaxTravel := 0;
  FCalEnded := False;
  FCalDone := False;
  FIsDoctor := False;
  FVersion := '';
end;

procedure TDoctorTrackReader.HandleLine(const ALine: string);
var S, U, V: string; P: Integer; N: Int64;
begin
  S := Trim(ALine);
  if S = '' then Exit;
  FLines.Add(S);
  while FLines.Count > MAX_LINES do FLines.Delete(0);
  U := UpperCase(S);
  if Pos('fim de calibracao', LowerCase(S)) = 1 then FCalEnded := True;
  if Pos('Cmd nao reconhecido', S) > 0 then FUnknownCommand := True;
  if Pos('flgcomando=false', LowerCase(S)) > 0 then Inc(FDoneCount);
  if (Pos('DOCTOR - AUTOMACAO LABORATORIAL', U) > 0) or
     (Pos('PROJETO DOCTOR', U) > 0) or
     (Pos('MOVESERVO=NRO_SERVO', U) > 0) then
    FIsDoctor := True;
  if Pos('VERSAO:', U) = 1 then
    FVersion := Trim(Copy(S, 8, MaxInt));
  { o firmware tambem imprime POSFIMSERVA= durante a calibracao: vale o ultimo }
  P := Pos(UpperCase(DOCTOR_TRAVEL_KEY), U);
  if P = 1 then
  begin
    V := Trim(Copy(S, Length(DOCTOR_TRAVEL_KEY) + 1, MaxInt));
    if TryStrToInt64(V, N) then
    begin
      FTravelSteps := N;
      FMaxTravel := Max(FMaxTravel, N);
      if FCalEnded then FCalDone := True;
      Inc(FTravelCount);
      FIsDoctor := True;
    end;
  end;
end;

procedure TDoctorTrackReader.Feed(const AData: string);
var I: Integer; C: Char;
begin
  for I := 1 to Length(AData) do
  begin
    C := AData[I];
    if (C = #10) or (C = #13) then
    begin
      HandleLine(FPartial);
      FPartial := '';
    end
    else
      FPartial := FPartial + C;
  end;
  if Length(FPartial) > 4096 then FPartial := '';
end;

function ExtractSerialPortName(const AText: string): string;
var P: Integer;
begin
  Result := Trim(AText);
  P := Pos(' ', Result);
  if P > 0 then Result := Trim(Copy(Result, 1, P - 1));
end;

function DoctorTravelMm(ASteps: Int64; AMmPerStep: Double; out AMm: Double; out AError: string): Boolean;
begin
  Result := False; AMm := 0; AError := '';
  if ASteps <= 0 then
  begin
    AError := 'O firmware informou curso de ' + IntToStr(ASteps) + ' passos: a esteira ainda nao foi ' +
      'calibrada desde que a placa ligou. Use "Calibrar e ler".';
    Exit;
  end;
  if IsNan(AMmPerStep) or IsInfinite(AMmPerStep) or (AMmPerStep <= 0) then
  begin
    AError := 'Informe os mm por passo da esteira (medida da mecanica).';
    Exit;
  end;
  AMm := ASteps * AMmPerStep;
  if AMm > 10000 then
  begin
    AError := Format('Curso calculado de %.0f mm parece errado; confira os mm por passo.', [AMm]);
    Exit;
  end;
  Result := True;
end;

end.
