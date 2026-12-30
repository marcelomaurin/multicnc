library fake_freenect;
{ Kinect simulado com a mesma API do libfreenect_sync. Mostra uma peca girando em
  tempo real, sem espelhar (coluna cresce para a direita do sensor), e provoca,
  uma vez cada, um quadro vazio, um quadro com buraco, uma falha de leitura e uma
  cor de outro instante.
  FAKE_KINECT: 'fundo' (mesa vazia), 'cor' ou 'cinza'. Com a fita na mesa:
  'fita-fundo'; 'fita-bloco' (bloco cinza, igual a cada meia volta, giro irregular);
  'fita-mao' (giro a mao, parando); 'fita-pe' e 'fita-deitada' (duas posicoes). }
{$mode objfpc}{$H+}
uses SysUtils, Math, fake_piece, multiscan3d_tape;
const W=640; H=480; FX=531.15; CX=319.5; CY=239.5; PERIOD=9.1; TABLE_R=125.0;
var
  Depth: array[0..W*H-1] of Word;
  Color: array[0..W*H*3-1] of Byte;
  Start: QWord = 0;
  Stamp: LongWord = 0;
  DidEmpty,DidHole,DidFail,DidSkew: Boolean;

{ mesa redonda com a fita em volta }
procedure RenderTable(Ang:Double);
var X,Y,J,Tags,Hits,SX,SY,Ink:Integer; Cell,KX,KY,A,B,C,D,Z,T:Double;
begin
  TapeLayout(TABLE_R*2,Tags,Cell);
  for Y:=250 to 340 do for X:=200 to 440 do begin J:=Y*W+X; Hits:=0; Ink:=0; T:=0;
    for SY:=0 to 1 do for SX:=0 to 1 do begin
      KX:=(CX-(X-0.25+0.5*SX))/FX; KY:=(CY-(Y-0.25+0.5*SY))/FX; A:=KX*KX+1; B:=-2*(KX*AXIS_X+AXIS_Z); C:=Sqr(AXIS_X)+Sqr(AXIS_Z)-Sqr(TABLE_R); D:=B*B-4*A*C;
      if D<0 then Continue; Z:=(-B-Sqrt(D))/(2*A); if (KY*Z>BASE_Y) or (KY*Z<BASE_Y-TAPE_CELLS*Cell) then Continue; Inc(Hits); T:=Z;
      if TapeInk(-(ArcTan2(KX*Z-AXIS_X,AXIS_Z-Z)+Ang)*TABLE_R/Cell,(BASE_Y-KY*Z)/Cell,Tags) then Inc(Ink); end;
    if Hits=0 then Continue;
    Depth[J]:=Round(1/(Round((1/T)/2.85e-6+RandG(0,0.5))*2.85e-6)); FillChar(Color[J*3],3,Round(EnsureRange(200-160*Ink/Hits+RandG(0,4),0,255))); end;
end;
{ 24 posicoes; entre elas a mesa anda e a mao aparece na frente }
function HandAngle(T:Double; out Moving:Boolean):Double;
const STEP=1.7;
var K:Integer; F:Double;
begin K:=Trunc(T/STEP); F:=T/STEP-K; Moving:=F>0.75; Result:=DegToRad(15)*(K+Max(0,(F-0.75)/0.25)); end;
procedure Hand;
var X,Y:Integer;
begin for Y:=200 to 300 do for X:=400 to 460 do begin Depth[Y*W+X]:=820; FillChar(Color[(Y*W+X)*3],3,180); end; end;

procedure Render(Ang:Double; Gray:Boolean; Lying:Boolean=False);
var X,Y,J:Integer; C,S,T,DX:Double; O,D,P:TPoint3; K:LongWord;
begin
  C:=Cos(Ang); S:=Sin(Ang);
  { sensor na origem: X para a esquerda, Y para cima, Z para a frente; a peca gira
    em torno do eixo vertical (AXIS_X, BASE_Y, AXIS_Z) }
  O.X:=C*(-AXIS_X)-S*(-AXIS_Z); O.Y:=-BASE_Y; O.Z:=S*(-AXIS_X)+C*(-AXIS_Z);
  for Y:=150 to 330 do for X:=190 to 450 do begin
    J:=Y*W+X; DX:=(CX-X)/FX;
    D.X:=C*DX-S; D.Y:=(CY-Y)/FX; D.Z:=S*DX+C;
    if Lying then T:=HitPiece(FromLying(O,True),FromLying(D,False)) else T:=HitPiece(O,D); if T<=0 then Continue;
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
var J,X,Y:Integer; T,A:Double; Mode:string; Moving:Boolean;
begin
  if Start=0 then Start:=GetTickCount64;
  T:=(GetTickCount64-Start)/1000; Stamp:=LongWord(Round(T*60e6) and $FFFFFFFF); TS:=Stamp; Data:=@Depth[0]; Result:=0;
  if (T>10) and not DidFail then begin DidFail:=True; Exit(-1); end;
  for J:=0 to High(Depth) do Depth[J]:=1500;
  FillChar(Color,SizeOf(Color),60);
  Mode:=GetEnvironmentVariable('FAKE_KINECT');
  if Mode='fundo' then Exit;
  if Copy(Mode,1,4)='fita' then begin
    if Mode='fita-fundo' then begin RenderTable(0.4); Exit; end;
    if Mode='fita-mao' then begin A:=HandAngle(T,Moving); RenderTable(A); Render(A,True); if Moving then Hand; Exit; end;
    OnlyBase:=Mode='fita-bloco'; A:=2*Pi*T/PERIOD+0.5*Sin(T); RenderTable(A); Render(A,True,Mode='fita-deitada'); Exit; end;
  if (T>8) and not DidEmpty then begin DidEmpty:=True; Exit; end;
  Render(2*Pi*T/PERIOD,Mode='cinza'); Sleep(Random(90)); { o quadro chega atrasado, como num USB carregado }
  if (T>9) and not DidHole then begin DidHole:=True;
    for Y:=225 to 255 do for X:=295 to 340 do Depth[Y*W+X]:=1500; end;
end;
function freenect_sync_get_video(out Data:Pointer; out TS:LongWord; Index,Format:LongInt):LongInt; cdecl;
begin
  Data:=@Color[0]; TS:=Stamp; Result:=0;
  { uma vez, a cor vem de outro instante }
  if (GetTickCount64-Start>11000) and not DidSkew then begin DidSkew:=True; TS:=LongWord(Stamp-120*60000); FillChar(Color,SizeOf(Color),255); end;
end;
procedure freenect_sync_stop; cdecl;
begin end;
exports freenect_sync_get_depth, freenect_sync_get_video, freenect_sync_stop;
begin
end.
