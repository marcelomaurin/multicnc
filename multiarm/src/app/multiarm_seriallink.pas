unit multiarm_seriallink;

{ MultiArm - porta serial real para o driver de braco (TMALink), sobre o
  transporte serial da suite (multicnc_chatgpt_serial / AISerial). }

{$mode objfpc}{$H+}
{$interfaces corba}

interface

uses
  Classes, SysUtils, multiarm_serialdriver, multicnc_chatgpt_serial;

type
  TMASerialLink = class(TMALink)
  private
    FPort: string;
    FBaud: Integer;
    FSerial: TChatGPTSerialTransport;
    procedure SerialData(const AData: string);
  public
    constructor Create(const APort: string; ABaud: Integer);
    destructor Destroy; override;
    function Open(out AError: string): Boolean; override;
    procedure Close; override;
    function IsOpen: Boolean; override;
    function Send(const AData: string; out AError: string): Boolean; override;
    procedure Poll; override;
    function Describe: string; override;
  end;

{ portas seriais presentes no computador }
procedure ListSerialPorts(AList: TStrings);

implementation

uses
  {$IFDEF WINDOWS}Registry, Windows{$ENDIF};

procedure ListSerialPorts(AList: TStrings);
{$IFDEF WINDOWS}
var R: TRegistry; Names: TStringList; I: Integer;
{$ELSE}
var SR: TSearchRec; P: string;
{$ENDIF}
begin
  AList.Clear;
  {$IFDEF WINDOWS}
  R := TRegistry.Create(KEY_READ);
  Names := TStringList.Create;
  try
    R.RootKey := HKEY_LOCAL_MACHINE;
    if R.OpenKeyReadOnly('HARDWARE\DEVICEMAP\SERIALCOMM') then
    begin
      R.GetValueNames(Names);
      for I := 0 to Names.Count - 1 do
        AList.Add(R.ReadString(Names[I]));
    end;
  finally Names.Free; R.Free; end;
  {$ELSE}
  for P in ['/dev/ttyUSB*', '/dev/ttyACM*'] do
    if FindFirst(P, faAnyFile, SR) = 0 then
    begin
      repeat AList.Add('/dev/' + SR.Name); until FindNext(SR) <> 0;
      FindClose(SR);
    end;
  {$ENDIF}
end;

constructor TMASerialLink.Create(const APort: string; ABaud: Integer);
begin
  inherited Create;
  FPort := APort;
  FBaud := ABaud;
end;

destructor TMASerialLink.Destroy;
begin
  Close;
  inherited Destroy;
end;

procedure TMASerialLink.SerialData(const AData: string);
begin
  if Assigned(OnData) then OnData(AData);
end;

function TMASerialLink.Open(out AError: string): Boolean;
begin
  AError := '';
  Close;
  FSerial := TChatGPTSerialTransport.Create(FPort, FBaud);
  FSerial.SetOnData(@SerialData);
  Result := FSerial.Connect;
  if not Result then
  begin
    AError := 'Nao abriu ' + FPort + ': ' + FSerial.LastError;
    FreeAndNil(FSerial);
  end;
end;

procedure TMASerialLink.Close;
begin
  if FSerial = nil then Exit;
  FSerial.SetOnData(nil);
  FSerial.Disconnect;
  FreeAndNil(FSerial);
end;

function TMASerialLink.IsOpen: Boolean;
begin
  Result := (FSerial <> nil) and FSerial.IsConnected;
end;

function TMASerialLink.Send(const AData: string; out AError: string): Boolean;
begin
  AError := '';
  Result := IsOpen and FSerial.Send(AData);
  if not Result then
    if FSerial <> nil then AError := FSerial.LastError else AError := 'porta fechada';
end;

procedure TMASerialLink.Poll;
begin
  if IsOpen then FSerial.Poll;
end;

function TMASerialLink.Describe: string;
begin
  Result := FPort + ' ' + IntToStr(FBaud) + ' bps';
end;

end.
