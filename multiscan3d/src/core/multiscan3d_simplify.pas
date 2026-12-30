unit multiscan3d_simplify;
{ Reduz os triangulos por erro quadrico (Garland e Heckbert): junta arestas onde a
  superficie muda menos que MaxErrorMM. Partes planas ficam com poucos triangulos. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, airgbdscan;
type
  TTriangle = array[0..2] of Integer;
  TSimpleMesh = record V:array of TVec3; T:array of TTriangle; end;
function WeldMesh(M:TScanMesh):TSimpleMesh;
procedure SimplifyMesh(var M:TSimpleMesh; TargetTriangles:Integer; MaxErrorMM:Double);
function MeshVolume(const M:TSimpleMesh):Double;
{ arestas de furo: com numero impar de triangulos. Shared conta as de quatro ou
  mais, onde duas partes da peca so se tocam; o fatiador aceita }
function OpenEdges(const M:TSimpleMesh; out Shared:Integer):Integer;
procedure SaveBinarySTL(const FileName:string; const M:TSimpleMesh);
implementation
type TQuadric=array[0..9] of Double;
function Cross(const A,B:TVec3):TVec3; begin Result:=V3(A.Y*B.Z-A.Z*B.Y,A.Z*B.X-A.X*B.Z,A.X*B.Y-A.Y*B.X); end;
function Dot(const A,B:TVec3):Double; begin Result:=A.X*B.X+A.Y*B.Y+A.Z*B.Z; end;
function Minus(const A,B:TVec3):TVec3; begin Result:=V3(A.X-B.X,A.Y-B.Y,A.Z-B.Z); end;
function Unit_(const A:TVec3):TVec3; var L:Double; begin L:=Sqrt(Dot(A,A)); if L<1e-12 then Result:=V3(0,0,0) else Result:=V3(A.X/L,A.Y/L,A.Z/L); end;

{$push}{$Q-}{$R-}
function HashOf(const P:TVec3):QWord;
var A:array[0..2] of QWord absolute P;
begin Result:=(A[0]*QWord($9E3779B97F4A7C15)) xor (A[1]*QWord($C2B2AE3D27D4EB4F)) xor (A[2]*QWord($165667B19E3779F9)); Result:=Result xor (Result shr 29); Result:=Result xor (Result shr 13); end;
{$pop}
function WeldMesh(M:TScanMesh):TSimpleMesh;
{ os vertices iguais da malha saem do mesmo calculo: a comparacao e exata }
var Table:array of Integer; Mask,I,J,K,S,N,NT:Integer; Q:array[0..3] of Integer; P:TVec3;
  procedure Tri(A,B,C:Integer);
  begin if (A=B) or (B=C) or (A=C) then Exit; Result.T[NT][0]:=A; Result.T[NT][1]:=B; Result.T[NT][2]:=C; Inc(NT); end;
begin
  Result.V:=nil; Result.T:=nil; K:=1024; while K<M.Count*8 do K:=K*2; Mask:=K-1; SetLength(Table,K); for I:=0 to K-1 do Table[I]:=-1;
  SetLength(Result.V,M.Count*4); SetLength(Result.T,M.Count*2); N:=0; NT:=0;
  for I:=0 to M.Count-1 do begin
    for J:=0 to 3 do begin P:=M.Faces[I].P[J]; S:=Integer(HashOf(P) and Mask);
      while (Table[S]>=0) and ((Result.V[Table[S]].X<>P.X) or (Result.V[Table[S]].Y<>P.Y) or (Result.V[Table[S]].Z<>P.Z)) do S:=(S+1) and Mask;
      if Table[S]<0 then begin Table[S]:=N; Result.V[N]:=P; Inc(N); end; Q[J]:=Table[S]; end;
    Tri(Q[0],Q[1],Q[2]); Tri(Q[0],Q[2],Q[3]); end;
  SetLength(Result.V,N); SetLength(Result.T,NT);
end;

procedure Compact(var M:TSimpleMesh; const Map:array of Integer; Count:Integer);
var I:Integer; V:array of TVec3;
begin SetLength(V,Count); for I:=0 to High(Map) do if Map[I]>=0 then V[Map[I]]:=M.V[I]; SetLength(M.V,Count); for I:=0 to Count-1 do M.V[I]:=V[I]; end;
procedure SimplifyMesh(var M:TSimpleMesh; TargetTriangles:Integer; MaxErrorMM:Double);
const ROUNDS=40;
var Q:array of TQuadric; Alive,Dirty:array of Boolean; First,Next_:array of Integer;
    I,J,K,R,A,B,Live,NV:Integer; Limit:Double; P,N:TVec3; Map:array of Integer; Moved:Boolean;
  procedure AddPlane(var X:TQuadric; const N:TVec3; D:Double);
  begin X[0]:=X[0]+N.X*N.X; X[1]:=X[1]+N.X*N.Y; X[2]:=X[2]+N.X*N.Z; X[3]:=X[3]+N.X*D; X[4]:=X[4]+N.Y*N.Y; X[5]:=X[5]+N.Y*N.Z; X[6]:=X[6]+N.Y*D; X[7]:=X[7]+N.Z*N.Z; X[8]:=X[8]+N.Z*D; X[9]:=X[9]+D*D; end;
  function Error_(const X:TQuadric; const P:TVec3):Double;
  begin Result:=X[0]*P.X*P.X+2*X[1]*P.X*P.Y+2*X[2]*P.X*P.Z+2*X[3]*P.X+X[4]*P.Y*P.Y+2*X[5]*P.Y*P.Z+2*X[6]*P.Y+X[7]*P.Z*P.Z+2*X[8]*P.Z+X[9]; end;
  function Best(A,B:Integer; out P:TVec3):Double;
  var X:TQuadric; K:Integer; D,E:Double; C:array[0..2] of TVec3;
  begin
    for K:=0 to 9 do X[K]:=Q[A][K]+Q[B][K];
    D:=X[0]*(X[4]*X[7]-X[5]*X[5])-X[1]*(X[1]*X[7]-X[5]*X[2])+X[2]*(X[1]*X[5]-X[4]*X[2]);
    C[0]:=M.V[A]; C[1]:=M.V[B]; C[2]:=V3((C[0].X+C[1].X)/2,(C[0].Y+C[1].Y)/2,(C[0].Z+C[1].Z)/2);
    if Abs(D)>1e-3 then begin
      P.X:=-(X[3]*(X[4]*X[7]-X[5]*X[5])-X[1]*(X[6]*X[7]-X[5]*X[8])+X[2]*(X[6]*X[5]-X[4]*X[8]))/D;
      P.Y:=-(X[0]*(X[6]*X[7]-X[8]*X[5])-X[3]*(X[1]*X[7]-X[5]*X[2])+X[2]*(X[1]*X[8]-X[6]*X[2]))/D;
      P.Z:=-(X[0]*(X[4]*X[8]-X[6]*X[5])-X[1]*(X[1]*X[8]-X[6]*X[2])+X[3]*(X[1]*X[5]-X[4]*X[2]))/D;
      if Dot(Minus(P,C[2]),Minus(P,C[2]))<4*Dot(Minus(C[0],C[1]),Minus(C[0],C[1])) then Exit(Max(0,Error_(X,P))); end;
    Result:=1e30; for K:=0 to 2 do begin E:=Max(0,Error_(X,C[K])); if E<Result then begin Result:=E; P:=C[K]; end; end;
  end;
  { quantos vizinhos em comum: mais de 2 estragaria a superficie }
  function Common(A,B:Integer):Integer;
  var L,U,K,J,W:Integer; Seen:array[0..63] of Integer; NS:Integer; F:Boolean;
  begin Result:=0; NS:=0; L:=First[A];
    while L>=0 do begin if Alive[L div 3] then for K:=0 to 2 do begin W:=M.T[L div 3][K]; if (W=A) or (W=B) then Continue; F:=False; for J:=0 to NS-1 do if Seen[J]=W then F:=True; if not F then begin if NS>63 then Exit(99); Seen[NS]:=W; Inc(NS); end; end; L:=Next_[L]; end;
    U:=First[B]; while U>=0 do begin if Alive[U div 3] then for K:=0 to 2 do begin W:=M.T[U div 3][K]; for J:=0 to NS-1 do if Seen[J]=W then begin Seen[J]:=-1; Inc(Result); end; end; U:=Next_[U]; end; end;
  function Flips(A,B:Integer; const P:TVec3):Boolean;
  var L,T,K:Integer; O,N1,N2:TVec3; C:array[0..2] of TVec3; HasB:Boolean;
  begin Result:=False; L:=First[A];
    while L>=0 do begin T:=L div 3; if Alive[T] then begin HasB:=False;
        for K:=0 to 2 do begin C[K]:=M.V[M.T[T][K]]; if M.T[T][K]=B then HasB:=True; end;
        if not HasB then begin N1:=Unit_(Cross(Minus(C[1],C[0]),Minus(C[2],C[0]))); for K:=0 to 2 do if M.T[T][K]=A then C[K]:=P;
          O:=Cross(Minus(C[1],C[0]),Minus(C[2],C[0])); N2:=Unit_(O); if Dot(N1,N2)<0.3 then Exit(True);
          { nada de triangulo agulha }
          if Sqrt(Dot(O,O))<0.02*Max(Dot(Minus(C[1],C[0]),Minus(C[1],C[0])),Max(Dot(Minus(C[2],C[0]),Minus(C[2],C[0])),Dot(Minus(C[2],C[1]),Minus(C[2],C[1])))) then Exit(True); end; end;
      L:=Next_[L]; end; end;
begin
  NV:=Length(M.V); SetLength(Q,NV); SetLength(Alive,Length(M.T)); SetLength(Dirty,NV); SetLength(First,NV); SetLength(Next_,Length(M.T)*3);
  for I:=0 to NV-1 do FillChar(Q[I],SizeOf(TQuadric),0);
  for I:=0 to High(M.T) do begin Alive[I]:=True; P:=M.V[M.T[I][0]]; N:=Unit_(Cross(Minus(M.V[M.T[I][1]],P),Minus(M.V[M.T[I][2]],P))); for K:=0 to 2 do AddPlane(Q[M.T[I][K]],N,-Dot(N,P)); end;
  Live:=Length(M.T);
  for R:=1 to ROUNDS do begin
    if Live<=TargetTriangles then Break;
    for I:=0 to NV-1 do begin First[I]:=-1; Dirty[I]:=False; end;
    for I:=0 to High(M.T) do if Alive[I] then for K:=0 to 2 do begin J:=M.T[I][K]; Next_[I*3+K]:=First[J]; First[J]:=I*3+K; end;
    Limit:=Sqr(MaxErrorMM)*Power(Min(1,R/(ROUNDS*0.6)),3); Moved:=False;
    for I:=0 to High(M.T) do if Alive[I] then for K:=0 to 2 do begin A:=M.T[I][K]; B:=M.T[I][(K+1) mod 3];
      if Dirty[A] or Dirty[B] or (Best(A,B,P)>Limit) or (Common(A,B)<>2) or Flips(A,B,P) or Flips(B,A,P) then Continue;
      M.V[A]:=P; for J:=0 to 9 do Q[A][J]:=Q[A][J]+Q[B][J];
      { a vizinhanca inteira espera a proxima rodada, quando as listas sao refeitas }
      J:=First[B]; while J>=0 do begin if Alive[J div 3] then begin Dirty[M.T[J div 3][0]]:=True; Dirty[M.T[J div 3][1]]:=True; Dirty[M.T[J div 3][2]]:=True;
          if (M.T[J div 3][0]=A) or (M.T[J div 3][1]=A) or (M.T[J div 3][2]=A) then begin Alive[J div 3]:=False; Dec(Live); end else M.T[J div 3][J mod 3]:=A; end; J:=Next_[J]; end;
      J:=First[A]; while J>=0 do begin if Alive[J div 3] then begin Dirty[M.T[J div 3][0]]:=True; Dirty[M.T[J div 3][1]]:=True; Dirty[M.T[J div 3][2]]:=True; end; J:=Next_[J]; end;
      Dirty[A]:=True; Dirty[B]:=True; Moved:=True; Break; end;
    if not Moved and (R>ROUNDS*0.6) then Break;
  end;
  J:=0; for I:=0 to High(M.T) do if Alive[I] then begin M.T[J]:=M.T[I]; Inc(J); end; SetLength(M.T,J);
  SetLength(Map,NV); for I:=0 to NV-1 do Map[I]:=-1; K:=0;
  for I:=0 to High(M.T) do for J:=0 to 2 do begin A:=M.T[I][J]; if Map[A]<0 then begin Map[A]:=K; Inc(K); end; M.T[I][J]:=Map[A]; end;
  Compact(M,Map,K);
end;

function MeshVolume(const M:TSimpleMesh):Double;
var I:Integer;
begin Result:=0; for I:=0 to High(M.T) do Result:=Result+Dot(M.V[M.T[I][0]],Cross(M.V[M.T[I][1]],M.V[M.T[I][2]]))/6; end;

function OpenEdges(const M:TSimpleMesh; out Shared:Integer):Integer;
var Keys:array of QWord; I,K,N:Integer; A,B:QWord;
  procedure Sort(L,R:Integer);
  var I,J:Integer; P,T:QWord;
  begin while L<R do begin I:=L; J:=R; P:=Keys[(L+R) div 2]; repeat while Keys[I]<P do Inc(I); while Keys[J]>P do Dec(J); if I<=J then begin T:=Keys[I]; Keys[I]:=Keys[J]; Keys[J]:=T; Inc(I); Dec(J); end; until I>J; if J-L<R-I then begin Sort(L,J); L:=I; end else begin Sort(I,R); R:=J; end; end; end;
begin
  SetLength(Keys,Length(M.T)*3); for I:=0 to High(M.T) do for K:=0 to 2 do begin A:=M.T[I][K]; B:=M.T[I][(K+1) mod 3]; if A>B then Keys[I*3+K]:=(B shl 32) or A else Keys[I*3+K]:=(A shl 32) or B; end;
  if Length(Keys)>1 then Sort(0,High(Keys)); Result:=0; Shared:=0; I:=0;
  while I<Length(Keys) do begin N:=1; while (I+N<Length(Keys)) and (Keys[I+N]=Keys[I]) do Inc(N); if Odd(N) then Inc(Result) else if N>2 then Inc(Shared); Inc(I,N); end;
end;

procedure SaveBinarySTL(const FileName:string; const M:TSimpleMesh);
type TRec=packed record F:array[0..11] of Single; A:Word; end;
var F:TFileStream; H:array[0..79] of Char; B:array of TRec; I,K:Integer; N,P:TVec3; C:LongWord;
begin
  FillChar(H,80,0); H[0]:='M'; H[1]:='S'; H[2]:='3'; H[3]:='D'; SetLength(B,Length(M.T));
  for I:=0 to High(M.T) do begin N:=Unit_(Cross(Minus(M.V[M.T[I][1]],M.V[M.T[I][0]]),Minus(M.V[M.T[I][2]],M.V[M.T[I][0]]))); B[I].F[0]:=N.X; B[I].F[1]:=N.Y; B[I].F[2]:=N.Z; B[I].A:=0;
    for K:=0 to 2 do begin P:=M.V[M.T[I][K]]; B[I].F[3+K*3]:=P.X; B[I].F[4+K*3]:=P.Y; B[I].F[5+K*3]:=P.Z; end; end;
  F:=TFileStream.Create(FileName,fmCreate); try F.WriteBuffer(H,80); C:=Length(B); F.WriteBuffer(C,4); if C>0 then F.WriteBuffer(B[0],Length(B)*SizeOf(TRec)); finally F.Free; end;
end;
end.
