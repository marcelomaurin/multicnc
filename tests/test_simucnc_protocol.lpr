program test_simucnc_protocol;
{$mode objfpc}{$H+}
{ Deterministic local adapter test, no GUI, sockets or physical device. }
uses Classes, SysUtils, Math, aimarlinsimulator, aigcodeparser, simucnc_protocol;

type
  TProbe = class
    Lines: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Receive(Sender: TObject; const S: string);
  end;

constructor TProbe.Create;
begin
  inherited Create;
  Lines := TStringList.Create;
end;

destructor TProbe.Destroy;
begin Lines.Free; inherited Destroy; end;

procedure TProbe.Receive(Sender: TObject; const S: string);
begin Lines.Add(Trim(S)); end;

var Core: TAIMarlinSimulator; Wire: TSimuProtocol; Probe: TProbe;
    Checks, I: Integer; Partial: string;

procedure Check(Value: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Value then
  begin Writeln('FAIL: ', Msg, ' [', Probe.Lines.Text, ']'); Halt(1); end;
end;

procedure Clear;
begin Probe.Lines.Clear; end;

procedure Advance(Seconds: Double);
begin Core.Advance(Seconds); Wire.Pump; end;

begin
  Probe := TProbe.Create;
  Core := TAIMarlinSimulator.Create(nil);
  Core.OnResponse := @Probe.Receive;
  Wire := TSimuProtocol.Create(Core);
  try
    Wire.Grbl := True; Wire.Reset;
    Check((Probe.Lines.Count = 1) and (Pos('Grbl 1.1h', Probe.Lines[0]) = 1),
      'GRBL banner, no Marlin start');
    Clear;
    Wire.Feed('$'); Wire.Feed('I'#13#10);
    Check((Probe.Lines.Count = 2) and (Pos('[VER:', Probe.Lines[0]) = 1)
      and (Probe.Lines[1] = 'ok'), '$I fragmented, one ACK with CRLF');
    Clear;
    Wire.Feed('G90'#10'G1 X10 F60'#10'; comentario'#13#10'(outro)'#10'M5'#10);
    Check(Probe.Lines.Count = 0, 'no early acknowledgement of queued commands');
    Advance(0);
    Check((Probe.Lines.Count = 1) and (Probe.Lines[0] = 'ok'), 'G90 completes first');
    Advance(2);
    Check((Core.State.Position.X > 0) and (Core.State.Position.X < 10) and
      (Probe.Lines.Count = 1), 'move in progress, no ACK for following comments');
    Wire.Feed('!?');
    Check((Probe.Lines.Count = 2) and (Pos('<Hold:0|', Probe.Lines[1]) = 1),
      'GRBL realtime hold report');
    Advance(3);
    Check(Abs(Core.State.Position.X - 2) < 0.001, 'hold freezes position');
    Wire.Feed('~?');
    Check(Pos('<Run|', Probe.Lines[2]) = 1, 'resume reports running');
    Advance(8);
    Check(Abs(Core.State.Position.X - 10) < 0.001, 'resume reaches destination');
    Advance(0);
    Check((Probe.Lines.Count = 7) and (Probe.Lines[3] = 'ok') and
      (Probe.Lines[4] = 'ok') and (Probe.Lines[5] = 'ok') and (Probe.Lines[6] = 'ok'),
      'ordered exactly one ACK each for motion, two comments and M5');
    Clear;
    Wire.Feed('G2 X1 Y2 I3'#10'G1 X9999 F6000'#10'M5'#10);
    Check((Probe.Lines.Count = 1) and (Probe.Lines[0] = 'error:20'), 'unsupported arc rejected');
    Advance(0); Advance(0);
    Check((Probe.Lines.Count = 3) and (Probe.Lines[1] = 'error:15') and
      (Probe.Lines[2] = 'ok'), 'error does not also ACK or consume next ACK');
    Clear;
    Wire.Feed('M3 S100'#10); Advance(0);
    Check(Core.State.LaserPower = 100, 'virtual spindle/laser active');
    Wire.Feed('G1 X20 F60'#10'G1 X30 F60'#10'G1 X'); Advance(1);
    Clear;
    Wire.Feed(#24); Wire.Feed('G90'#10); Advance(0);
    Check((Probe.Lines.Count = 2) and (Pos('Grbl ', Probe.Lines[0]) = 1)
      and (Probe.Lines[1] = 'ok'), 'Ctrl-X drops partial line and queue; next command valid');
    Check(Core.State.LaserPower = 0, 'reset shuts down virtual power');
    Advance(30);
    Check(Core.IsIdle and (Core.State.Position.X = 0), 'no residual motion after reset');
    Clear;
    Wire.Feed(StringOfChar('X', 1025) + 'G1 X20'#10'G90'#10);
    Advance(0);
    Check((Probe.Lines.Count = 2) and (Probe.Lines[0] = 'error:11') and
      (Probe.Lines[1] = 'ok') and (Core.State.Position.X = 0),
      'overlong line discarded through terminator, next line intact');
    Clear;
    Wire.Feed('G4 P0.5'#10); Advance(0.1);
    Check(Probe.Lines.Count = 0, 'GRBL dwell uses seconds');
    Advance(0.5);
    Check((Probe.Lines.Count = 1) and (Probe.Lines[0] = 'ok'), 'dwell completed');

    Wire.Grbl := False; Clear; Wire.Reset;
    Check((Probe.Lines.Count = 1) and (Probe.Lines[0] = 'start'), 'Marlin startup unchanged');
    Clear;
    Wire.Feed('M11'); Wire.Feed('5'#13#10);
    Check((Probe.Lines.Count = 2) and (Pos('FIRMWARE_NAME:Marlin', Probe.Lines[0]) = 1)
      and (Probe.Lines[1] = 'ok'), 'Marlin firmware fragmentation');
    Clear;
    Partial := 'N1 G90';
    Wire.Feed(Partial+'*'+IntToStr(TAIGCodeParser.Checksum(Partial))+#10);
    Advance(0);
    Check((Probe.Lines.Count = 1) and (Probe.Lines[0] = 'ok') and
      (Core.LastLineNumber = 1), 'Marlin checksum and line number preserved');
    Clear;
    Wire.Feed('N2 G90*999'#10);
    Check((Probe.Lines.Count = 2) and (Pos('Error:', Probe.Lines[0]) = 1) and
      (Probe.Lines[1] = 'Resend:2'), 'bad checksum requests correct resend');
    Clear;
    Wire.Feed('G1 X3 F60'#10'; comentario'#10); Advance(1);
    Check(Probe.Lines.Count = 0, 'Marlin comment ACK waits for movement');
    Advance(2);
    Check((Probe.Lines.Count = 2) and (Probe.Lines[0] = 'ok') and
      (Probe.Lines[1] = 'ok'), 'Marlin motion and comment ACK');
    Clear;
    Wire.Feed('M105'#10);
    Check((Probe.Lines.Count = 1) and (Pos('ok T:', Probe.Lines[0]) = 1), 'Marlin temperature');
    Clear;
    Wire.Feed('$J=G91 X1 F60'#10);
    Check((Probe.Lines.Count = 1) and (Pos('Error:', Probe.Lines[0]) = 1) and
      (Core.State.Position.X = 3), 'GRBL jog cannot change Marlin state');
    Writeln('PASS test_simucnc_protocol: ', Checks, ' checks (GRBL, Marlin, fila e reset)');
  finally
    Wire.Free; Core.Free; Probe.Free;
  end;
end.
