program test_laser_feed;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, multicnc_laser_config;

var
  Checks: Integer = 0;

procedure Check(Cond: Boolean; const Msg: string);
begin
  if not Cond then
  begin
    Writeln('FAIL: ', Msg);
    Halt(1);
  end;
  Inc(Checks);
end;

function CountFWords(const ALine: string): Integer;
var
  I, N: Integer;
  InParen: Boolean;
  C: Char;
begin
  Result := 0;
  InParen := False;
  N := Length(ALine);
  for I := 1 to N do
  begin
    C := ALine[I];
    if C = '(' then InParen := True
    else if (C = ')') and InParen then InParen := False
    else if (C = ';') and not InParen then Break
    else if not InParen and (UpCase(C) = 'F') and
      (I < N) and (ALine[I + 1] in ['0'..'9', '.']) then
      Inc(Result);
  end;
end;

var
  Src, OutLines: TStringList;
  S: TLaserSettings;
  I: Integer;
  Joined: string;
begin
  Src := TStringList.Create;
  try
    Src.Add('G0 X0 Y0');
    Src.Add('G1 X10 F600');
    Src.Add('G1X10F600');
    Src.Add('G2 X20 Y20 I5 J0 F450.5');
    Src.Add('G3 X10 Y10 I-5 J0 F300 ; arco com F999 no comentario');
    Src.Add('G1 X30 ; linha sem F (F123 no comentario)');
    Src.Add('(comentario com F500) G1 X40 F200');
    Src.Add('G1 X50');
    Src.Add('X60 F700');
    Src.Add('N10 G1 X70 F710');
    Src.Add('G90 G1 X80 F 720');
    Src.Add('F730');
    Src.Add('G38.2 Z-5 F50');
    Src.Add('$J=G91 X1 F740');

    S := DefaultLaserSettings;
    S.WorkMode := lwmCut;
    S.CutFeed := 800;
    S.PassCount := 1;
    S.OverrideSpeeds := True;

    OutLines := TransformGCodeForLaser(Src, S);
    try
      Joined := OutLines.Text;
      Check(Pos('G1 X10 F800', Joined) > 0, 'G1 X10 F600 vira G1 X10 F800');
      Check(Pos('G1X10F800', Joined) > 0, 'G1X10F600 vira G1X10F800');
      Check(Pos('G2 X20 Y20 I5 J0 F800', Joined) > 0, 'G2 troca F existente');
      Check(Pos('G3 X10 Y10 I-5 J0 F800 ; arco com F999 no comentario', Joined) > 0,
        'G3 troca F e preserva comentario com F');
      Check(Pos('G1 X30 ; linha sem F (F123 no comentario)', Joined) > 0,
        'linha sem F com F no comentario nao muda');
      Check(Pos('(comentario com F500) G1 X40 F800', Joined) > 0,
        'comentario antes do comando nao e alterado e F do comando troca');
      Check(OutLines.IndexOf('G1 X50') >= 0, 'linha sem F nao muda');
      Check(OutLines.IndexOf('X60 F800') >= 0, 'linha modal sem G1 tambem troca');
      Check(OutLines.IndexOf('N10 G1 X70 F800') >= 0, 'linha numerada troca');
      Check(OutLines.IndexOf('G90 G1 X80 F800') >= 0, 'G90 antes do G1 e espaco depois do F');
      Check(OutLines.IndexOf('F800') >= 0, 'F sozinho troca');
      Check(OutLines.IndexOf('G38.2 Z-5 F50') >= 0, 'sondagem mantem a velocidade dela');
      Check(OutLines.IndexOf('$J=G91 X1 F740') >= 0, 'comando do GRBL nao muda');
      for I := 0 to OutLines.Count - 1 do
        Check(CountFWords(OutLines[I]) <= 1, 'no maximo um F por linha: ' + OutLines[I]);
    finally
      OutLines.Free;
    end;

    S.OverrideSpeeds := False;
    OutLines := TransformGCodeForLaser(Src, S);
    try
      Joined := OutLines.Text;
      Check(Pos('G1 X10 F600', Joined) > 0, 'OverrideSpeeds=False preserva F600');
      Check(Pos('G1X10F600', Joined) > 0, 'OverrideSpeeds=False preserva G1X10F600');
      Check(Pos('F800', Joined) = 0, 'OverrideSpeeds=False nao injeta F800');
    finally
      OutLines.Free;
    end;
  finally
    Src.Free;
  end;
  Src:=TStringList.Create;
  try
    Src.Add('m03s700 ; S900 comment');
    Src.Add('G1 X1 F100 S100');
    Src.Add('G1 X2 S0');
    S:=DefaultLaserSettings;
    S.PassPower:=20; S.MaxPower:=15; S.PassCount:=2; S.PassZStep:=0.1;
    OutLines:=TransformGCodeForLaser(Src,S);
    try
      Check(OutLines.IndexOf('M4S150 ; S900 comment')>=0,'compact mode and power cap');
      Check(OutLines.IndexOf('G1 X1 F100 S100')>=0,'lower source modulation preserved');
      Check(OutLines.IndexOf('G1 X2 S0')>=0,'zero source power preserved');
      Check(OutLines.IndexOf('M5 S0')>=0,'known initial off state');
      Check(OutLines.IndexOf('G91')>=0,'Z step uses separate modal command');
      Check(OutLines.IndexOf('G90')>OutLines.IndexOf('G91'),'absolute mode restored');
      S.PassPower:=0;
    finally OutLines.Free;end;
    OutLines:=TransformGCodeForLaser(Src,S);
    try Check(OutLines.IndexOf('M4S0 ; S900 comment')>=0,'zero configured power never raises output');
    finally OutLines.Free;end;
  finally Src.Free;end;
  Writeln('Laser feed and power: OK checks=', Checks);
end.
