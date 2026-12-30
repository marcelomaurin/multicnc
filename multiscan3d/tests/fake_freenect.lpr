library fake_freenect;
{ Kinect simulado com a mesma API do libfreenect_sync. Mostra uma peca girando em
  tempo real, sem espelhar (coluna cresce para a direita do sensor), e provoca,
  uma vez cada, um quadro vazio, um quadro com buraco e uma falha de leitura.
  FAKE_KINECT: 'fundo' (mesa vazia), 'cor' ou 'cinza'. }
{$mode objfpc}{$H+}
uses SysUtils, Math, fake_piece;
const W=640; H=480; FX=531.15; CX=319.5; CY=239.5; PERIOD=9.1;
var
  Depth: array[0..W*H-1] of Word;
  Color: array[0..W*H*3-1] of Byte;
  Start: QWord = 0;
  Stamp: LongWord = 0;
  DidEmpty,DidHole,DidFail: Boolean;

procedure Render(Ang:Double; Gray:Boolean);
var X,Y,J:Integer; C,S,T,DX:Double; O,D,P:TPoint3; K:LongWord;
begin
  C:=Cos(Ang); S:=Sin(Ang);
  { sensor na origem: X para a esquerda, Y para cima, Z para a frente; a peca gira
    em torno do eixo vertical (AXIS_X, BASE_Y, AXIS_Z) }
  O.X:=C*(-AXIS_X)-S*(-AXIS_Z); O.Y:=-BASE_Y; O.Z:=S*(-AXIS_X)+C*(-AXIS_Z);
  for Y:=150 to 330 do for X:=200 to 440 do begin
    J:=Y*W+X; DX:=(CX-X)/FX;
    D.X:=C*DX-S; D.Y:=(CY-Y)/FX; D.Z:=S*DX+C;
    T:=HitPiece(O,D); if T<=0 then Continue;
    P.X:=O.X+D.X*T; P.Y:=O.Y+D.Y*T; P.Z:=O.Z+D.Z*T;
    { ruido e degrau de disparidade do Kinect 360: uns 2,3 mm a 900 mm }
    Depth[J]:=Round(1/(Round((1/T)/2.85e-6+RandG(0,0.5))*2.85e-6));
    if Gray then begin Color[J*3]:=150; Color[J*3+1]:=152; Color[J*3+2]:=155; end
    else begin
      K:=LongWord((Floor(P.X/18)+20)*73856093) xor LongWord((Floor(P.Y/18)+20)*19349663) xor LongWord((Floor(P.Z/18)+20)*83492791);
      K:=LongWord((QWord(K)*2654435761) and $FFFFFFFF) shr 8;
      Color[J*3]:=K and 255; Color[J*3+1]:=(K shr 8) and 255; Color[J*3+2]:=(K shr 4) and 255;
    end;
  end;
end;

function freenect_sync_get_depth(out Data:Pointer; out TS:LongWord; Index,Format:LongInt):LongInt; cdecl;
var J,X,Y:Integer; T:Double; Mode:string;
begin
  if Start=0 then Start:=GetTickCount64;
  T:=(GetTickCount64-Start)/1000; Inc(Stamp,33); TS:=Stamp; Data:=@Depth[0]; Result:=0;
  if (T>10) and not DidFail then begin DidFail:=True; Exit(-1); end;
  for J:=0 to High(Depth) do Depth[J]:=1500;
  FillChar(Color,SizeOf(Color),60);
  Mode:=GetEnvironmentVariable('FAKE_KINECT');
  if Mode='fundo' then Exit;
  if (T>8) and not DidEmpty then begin DidEmpty:=True; Exit; end;
  Render(2*Pi*T/PERIOD,Mode='cinza');
  if (T>9) and not DidHole then begin DidHole:=True;
    for Y:=225 to 255 do for X:=295 to 340 do Depth[Y*W+X]:=1500; end;
end;
function freenect_sync_get_video(out Data:Pointer; out TS:LongWord; Index,Format:LongInt):LongInt; cdecl;
begin Data:=@Color[0]; TS:=Stamp; Result:=0; end;
procedure freenect_sync_stop; cdecl;
begin end;
exports freenect_sync_get_depth, freenect_sync_get_video, freenect_sync_stop;
begin
end.
