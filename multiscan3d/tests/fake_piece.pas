unit fake_piece;
{ Peca dos testes: base de 120 x 40 x 80 mm com uma torre num canto. A imagem dela
  no espelho e outra peca, o que permite conferir se o modelo saiu espelhado. }
{$mode objfpc}{$H+}
interface
type TPoint3=record X,Y,Z:Double; end;
const
  AXIS_X=12.0; BASE_Y=-50.0; AXIS_Z=900.0;
  PIECE_VOLUME=120*40*80+40*60*40;
  BOXES:array[0..1,0..1,0..2] of Double=(((-60,0,-40),(60,40,40)),((-60,40,-40),(-20,100,0)));
type TPose=(poStanding,poLying);
var
  OnlyBase:Boolean=False;      { so o bloco: igual a cada meia volta }
{ peca deitada: vai para a posicao normal dela }
function FromLying(const P:TPoint3; IsPoint:Boolean):TPoint3;
function HitPiece(const O,D:TPoint3):Double;   { distancia na direcao D, ou 0 }
function SurfaceDistance(const P:TPoint3):Double; { distancia ate a superficie }
implementation
uses Math;
function FromLying(const P:TPoint3; IsPoint:Boolean):TPoint3;
begin Result.X:=-P.Y; Result.Y:=P.X; Result.Z:=P.Z; if IsPoint then begin Result.X:=60-P.Y; Result.Y:=P.X+50; end; end;
function HitPiece(const O,D:TPoint3):Double;
var K,A:Integer; T0,T1,U,V,Best:Double; OO,DD:array[0..2] of Double;
begin
  OO[0]:=O.X; OO[1]:=O.Y; OO[2]:=O.Z; DD[0]:=D.X; DD[1]:=D.Y; DD[2]:=D.Z; Best:=1e9;
  for K:=0 to 1-Ord(OnlyBase) do begin T0:=-1e9; T1:=1e9;
    for A:=0 to 2 do begin
      if Abs(DD[A])<1e-9 then DD[A]:=1e-9;
      U:=(BOXES[K,0,A]-OO[A])/DD[A]; V:=(BOXES[K,1,A]-OO[A])/DD[A];
      T0:=Max(T0,Min(U,V)); T1:=Min(T1,Max(U,V));
    end;
    if (T0<=T1) and (T0>0) and (T0<Best) then Best:=T0;
  end;
  if Best<1e8 then Result:=Best else Result:=0;
end;
function SurfaceDistance(const P:TPoint3):Double;
var K,A:Integer; Q:array[0..2] of Double; D,Outside,Inside,Signed:Double;
begin
  Q[0]:=P.X; Q[1]:=P.Y; Q[2]:=P.Z; Signed:=1e9;
  for K:=0 to 1-Ord(OnlyBase) do begin Outside:=0; Inside:=-1e9;
    for A:=0 to 2 do begin D:=Max(BOXES[K,0,A]-Q[A],Q[A]-BOXES[K,1,A]); Inside:=Max(Inside,D); if D>0 then Outside:=Outside+Sqr(D); end;
    if Outside>0 then Signed:=Min(Signed,Sqrt(Outside)) else Signed:=Min(Signed,Inside);
  end;
  Result:=Abs(Signed);
end;
end.
