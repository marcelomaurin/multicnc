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
      Check(Pos('G1 X50', Joined) > 0, 'linha sem F nao muda');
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
  Writeln('Laser feed: OK checks=', Checks);
end.
