unit multiscan3d_tape;
{ Fita de marcadores em volta da mesa giratoria. Cada marcador e um quadrado preto
  com 16 bits dentro; lendo a fita, o programa sabe o angulo de cada quadro, o
  eixo, o raio e a altura da mesa, com qualquer peca e qualquer velocidade.
  Em Pascal puro. Os codigos sao os de Reed-Muller (1,4): qualquer par difere em
  pelo menos 8 bits, entao ate 2 bits lidos errado ainda sao corrigidos. }
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math, airgbdscan;
const
  TAPE_MAX_TAGS = 30;
  TAG_CELLS = 6;        { borda + 4 bits + borda }
  PITCH_CELLS = 7.5;    { de um marcador ao seguinte }
  TAPE_CELLS = 8;       { altura da fita, com margem branca de uma celula }
type
  TTapeTag = record
    ID: Integer;
    UL,UR: Double;                      { colunas da borda esquerda e direita }
    TopY: Double;                       { alto da fita, em mm }
    Points: array[0..4] of TVec3;       { pontos medidos sobre a fita }
    Count: Integer;
  end;
  TTapeTags = array of TTapeTag;
  { acompanha a fita quadro a quadro }
  TTapeTracker = class
  private
    FFrames: array of TTapeTags;
    FAngles: array of Double;
    FHasAngle: array of Boolean;
    FCal: TScanCalibration;
    FTagAngle: array[0..TAPE_MAX_TAGS-1] of Double;
    function TagPhi(const T:TTapeTag; AX,AZ,R:Double; out Phi:Double):Boolean;
    function FitCircle:Boolean;
    function SolveAngles(AX,AZ,R:Double):Double;
  public
    AxisX,AxisZ,Radius,FloorY,ResidualDeg: Double;
    constructor Create(const Cal:TScanCalibration);
    procedure Add(const Tags:TTapeTags);
    { eixo, raio e angulos com tudo o que ja foi visto; Final = ajuste fino }
    function Solve(Final:Boolean):Boolean;
    function Count:Integer;
    function HasAngle(I:Integer):Boolean;
    function Angle(I:Integer):Double;   { radianos, continuo }
    function TurnDegrees:Double;        { quanto ja girou desde o primeiro quadro }
  end;
{ quantos marcadores e que celula cabem numa mesa desse diametro }
procedure TapeLayout(DiameterMM:Double; out Tags:Integer; out CellMM:Double);
{ tinta num ponto da fita: AlongCells a partir do primeiro marcador, DownCells a partir do alto }
function TapeInk(AlongCells,DownCells:Double; Tags:Integer):Boolean;
function FindTapeTags(F:TScanFrame; const Cal:TScanCalibration):TTapeTags;
{ folhas A4 deitadas, em tamanho real }
procedure SaveTapePDF(const FileName:string; DiameterMM:Double);
implementation
uses StrUtils;

function TagCode(ID:Integer):Word;
var I,A,P:Integer;
begin
  { 0 e 16 seriam todo branco e todo preto }
  A:=ID+1; if A>=16 then Inc(A); Result:=0;
  for I:=0 to 15 do begin
    P:=(A shr 4) and 1; if (A and I and 1)<>0 then P:=P xor 1; if (A and I and 2)<>0 then P:=P xor 1;
    if (A and I and 4)<>0 then P:=P xor 1; if (A and I and 8)<>0 then P:=P xor 1;
    if P<>0 then Result:=Result or (1 shl I);
  end;
end;

procedure TapeLayout(DiameterMM:Double; out Tags:Integer; out CellMM:Double);
begin
  if (DiameterMM<100) or (DiameterMM>800) then raise Exception.Create('Diâmetro da mesa: use de 100 a 800 mm');
  Tags:=EnsureRange(Floor(Pi*DiameterMM/56),6,TAPE_MAX_TAGS);
  CellMM:=Pi*DiameterMM/Tags/PITCH_CELLS;
end;

function TapeInk(AlongCells,DownCells:Double; Tags:Integer):Boolean;
var K,X,Y:Integer; A:Double;
begin
  A:=AlongCells; while A<0 do A:=A+Tags*PITCH_CELLS; while A>=Tags*PITCH_CELLS do A:=A-Tags*PITCH_CELLS;
  K:=Trunc(A/PITCH_CELLS); X:=Floor(A-K*PITCH_CELLS); Y:=Floor(DownCells)-1;
  if (X<0) or (X>=TAG_CELLS) or (Y<0) or (Y>=TAG_CELLS) then Exit(False);
  if (X=0) or (X=TAG_CELLS-1) or (Y=0) or (Y=TAG_CELLS-1) then Exit(True);
  Result:=(TagCode(K) shr ((Y-1)*4+X-1)) and 1<>0;
end;

function PopCount(W:Word):Integer;
begin Result:=0; while W<>0 do begin Inc(Result,W and 1); W:=W shr 1; end; end;

function FindTapeTags(F:TScanFrame; const Cal:TScanCalibration):TTapeTags;
var W,H,HW,I,J,K,X,Y,X0,X1,Y0,Y1,Head,Tail,BW,BH,Dist,Best,BestID,N,M:Integer; Sum:array of Int64; G:array of Integer;
    Black:array of Boolean; Queue:array of Integer; Q:array[0..3] of record X,Y:Double; E:Integer; end;
    White,Dark,Thr,D,U,V:Double; Bits:Word; T:TTapeTag; Zs:array[0..63] of Word; Dup:Boolean;
  function Area(A,B,C,E:Integer):Int64;
  begin Result:=Sum[E*(W+1)+C]-Sum[B*(W+1)+C]-Sum[E*(W+1)+A]+Sum[B*(W+1)+A]; end;
  procedure Point(A,B:Double; out PX,PY:Double);
  begin
    PX:=(1-B)*((1-A)*Q[0].X+A*Q[1].X)+B*((1-A)*Q[3].X+A*Q[2].X);
    PY:=(1-B)*((1-A)*Q[0].Y+A*Q[1].Y)+B*((1-A)*Q[3].Y+A*Q[2].Y);
  end;
  function Sample(A,B:Double):Double;
  var PX,PY,FX,FY:Double; IX,IY:Integer;
  begin
    Point(A,B,PX,PY); PX:=EnsureRange(PX,0,W-1.001); PY:=EnsureRange(PY,0,H-1.001);
    IX:=Trunc(PX); IY:=Trunc(PY); FX:=PX-IX; FY:=PY-IY;
    Result:=(1-FY)*((1-FX)*G[IY*W+IX]+FX*G[IY*W+IX+1])+FY*((1-FX)*G[(IY+1)*W+IX]+FX*G[(IY+1)*W+IX+1]);
  end;
  procedure Corner(C,E:Integer);
  begin if E<Q[C].E then begin Q[C].E:=E; Q[C].X:=X; Q[C].Y:=Y; end; end;
  procedure Visit(P:Integer);
  begin if Black[P] then begin Black[P]:=False; Queue[Tail]:=P; Inc(Tail); end; end;
begin
  Result:=nil; W:=F.Width; H:=F.Height; HW:=Max(6,W div 32);
  SetLength(G,W*H); SetLength(Sum,(W+1)*(H+1)); SetLength(Black,W*H); SetLength(Queue,W*H);
  for Y:=0 to H-1 do for X:=0 to W-1 do begin I:=Y*W+X; G[I]:=(F.Color[I].R+2*F.Color[I].G+F.Color[I].B) div 4;
    Sum[(Y+1)*(W+1)+X+1]:=Sum[Y*(W+1)+X+1]+Sum[(Y+1)*(W+1)+X]-Sum[Y*(W+1)+X]+G[I]; end;
  for Y:=0 to H-1 do for X:=0 to W-1 do begin X0:=Max(0,X-HW); X1:=Min(W,X+HW+1); Y0:=Max(0,Y-HW); Y1:=Min(H,Y+HW+1);
    Black[Y*W+X]:=G[Y*W+X]+6<Area(X0,Y0,X1,Y1)/((X1-X0)*(Y1-Y0)); end;
  for I:=0 to W*H-1 do if Black[I] then begin
    Head:=0; Tail:=0; X0:=W; X1:=-1; Y0:=H; Y1:=-1; for K:=0 to 3 do Q[K].E:=MaxInt; Visit(I);
    while Head<Tail do begin J:=Queue[Head]; Inc(Head); X:=J mod W; Y:=J div W;
      X0:=Min(X0,X); X1:=Max(X1,X); Y0:=Min(Y0,Y); Y1:=Max(Y1,Y);
      Corner(0,X+Y); Corner(1,Y-X); Corner(2,-X-Y); Corner(3,X-Y);
      if X>0 then Visit(J-1); if X<W-1 then Visit(J+1); if Y>0 then Visit(J-W); if Y<H-1 then Visit(J+W);
    end;
    BW:=X1-X0+1; BH:=Y1-Y0+1;
    if (BH<12) or (BW<13) or (BH>H div 3) or (BW>BH*1.4) or (BW<BH*0.3) or (Tail<BW*BH*0.3) then Continue;
    if (X0<3) or (Y0<3) or (X1>W-4) or (Y1>H-4) then Continue;
    { do centro dos pixels do canto para a borda de fora }
    Q[0].X:=Q[0].X-0.5; Q[3].X:=Q[3].X-0.5; Q[1].X:=Q[1].X+0.5; Q[2].X:=Q[2].X+0.5;
    Q[0].Y:=Q[0].Y-0.5; Q[1].Y:=Q[1].Y-0.5; Q[2].Y:=Q[2].Y+0.5; Q[3].Y:=Q[3].Y+0.5;
    White:=0; for K:=0 to 5 do White:=White+Sample((K+0.5)/6,-0.1)+Sample((K+0.5)/6,1.1); White:=White/12;
    Dark:=0; for K:=0 to 5 do Dark:=Dark+Sample((K+0.5)/6,1/12)+Sample((K+0.5)/6,11/12)+Sample(1/12,(K+0.5)/6)+Sample(11/12,(K+0.5)/6); Dark:=Dark/24;
    if White-Dark<25 then Continue;
    Thr:=(White+Dark)/2; N:=0;
    for K:=0 to 5 do begin
      if Sample((K+0.5)/6,1/12)>Thr then Inc(N); if Sample((K+0.5)/6,11/12)>Thr then Inc(N);
      if Sample(1/12,(K+0.5)/6)>Thr then Inc(N); if Sample(11/12,(K+0.5)/6)>Thr then Inc(N); end;
    if N>2 then Continue;
    Bits:=0; for Y:=0 to 3 do for X:=0 to 3 do if Sample((X+1.5)/6,(Y+1.5)/6)<Thr then Bits:=Bits or (1 shl (Y*4+X));
    Best:=99; BestID:=-1; for K:=0 to TAPE_MAX_TAGS-1 do begin Dist:=PopCount(Bits xor TagCode(K)); if Dist<Best then begin Best:=Dist; BestID:=K; end; end;
    { de lado, com poucos pixels por celula, so aceita leitura perfeita }
    if Best>IfThen(BW<20,0,2) then Continue;
    T:=Default(TTapeTag); T.ID:=BestID; T.UL:=(Q[0].X+Q[3].X)/2; T.UR:=(Q[1].X+Q[2].X)/2; D:=0;
    for K:=0 to 4 do begin N:=0;
      for J:=0 to 15 do begin Point(0.1+0.2*K,0.05+0.06*J,U,V); M:=Round(V)*W+Round(U);
        if F.Depth[M]>0 then begin Zs[N]:=F.Depth[M]; Inc(N); end; end;
      if N<6 then Continue;
      for J:=1 to N-1 do begin M:=Zs[J]; Y:=J-1; while (Y>=0) and (Zs[Y]>M) do begin Zs[Y+1]:=Zs[Y]; Dec(Y); end; Zs[Y+1]:=M; end;
      { a mediana de verdade: o degrau do sensor passa de 2 mm }
      M:=0; for J:=N div 4 to N-1-N div 4 do M:=M+Zs[J]; V:=M/(N-2*(N div 4)); D:=D+V;
      Point(0.1+0.2*K,0.5,U,White); T.Points[T.Count]:=V3((U-Cal.CX)*V/Cal.FX,0,V); Inc(T.Count);
    end;
    if T.Count<2 then Continue; D:=D/T.Count;
    { margem branca de uma celula acima do marcador }
    U:=(Q[0].Y+Q[1].Y)/2; V:=(Q[2].Y+Q[3].Y)/2; T.TopY:=(Cal.CY-(U-(V-U)/6))*D/Cal.FY;
    Dup:=False; for K:=0 to High(Result) do if Result[K].ID=BestID then begin Dup:=True; if T.UR-T.UL>Result[K].UR-Result[K].UL then Result[K]:=T; end;
    if Dup then Continue;
    SetLength(Result,Length(Result)+1); Result[High(Result)]:=T;
  end;
end;

constructor TTapeTracker.Create(const Cal:TScanCalibration);
begin inherited Create; FCal:=Cal; end;
procedure TTapeTracker.Add(const Tags:TTapeTags);
begin SetLength(FFrames,Length(FFrames)+1); FFrames[High(FFrames)]:=Tags; end;
function TTapeTracker.Count:Integer; begin Result:=Length(FFrames); end;
function TTapeTracker.HasAngle(I:Integer):Boolean; begin Result:=(I<Length(FHasAngle)) and FHasAngle[I]; end;
function TTapeTracker.Angle(I:Integer):Double; begin Result:=FAngles[I]; end;
function TTapeTracker.TurnDegrees:Double;
var I:Integer; A,B:Double; First:Boolean;
begin A:=0; B:=0; First:=True; for I:=0 to High(FAngles) do if FHasAngle[I] then begin if First then begin A:=FAngles[I]; B:=A; First:=False; end; A:=Min(A,FAngles[I]); B:=Max(B,FAngles[I]); end;
  Result:=RadToDeg(B-A); end;

{ angulo do meio do marcador na mesa: media dos angulos das duas bordas, porque o
  meio na imagem nao e o meio no cilindro }
function TTapeTracker.TagPhi(const T:TTapeTag; AX,AZ,R:Double; out Phi:Double):Boolean;
  function Edge(U:Double; out P:Double):Boolean;
  var K,A,B,C,D,Z:Double;
  begin K:=(U-FCal.CX)/FCal.FX; A:=K*K+1; B:=-2*(K*AX+AZ); C:=AX*AX+AZ*AZ-R*R; D:=B*B-4*A*C; Result:=D>0; if not Result then Exit;
    Z:=(-B-Sqrt(D))/(2*A); P:=ArcTan2(K*Z-AX,AZ-Z); end;
var A,B:Double;
begin Result:=Edge(T.UL,A) and Edge(T.UR,B); if Result then begin Phi:=(A+B)/2; Result:=Abs(Phi)<DegToRad(55); end; end;

function TTapeTracker.FitCircle:Boolean;
var I,J,K,L,N,Round_,Used:Integer; P:array of TVec3; M:array[0..2,0..3] of Double; V:array[0..3] of Double; E,D,S,Lim:Double;
begin
  Result:=False; N:=0; for I:=0 to High(FFrames) do for J:=0 to High(FFrames[I]) do Inc(N,FFrames[I][J].Count);
  if N<8 then Exit; SetLength(P,N); N:=0;
  for I:=0 to High(FFrames) do for J:=0 to High(FFrames[I]) do for K:=0 to FFrames[I][J].Count-1 do begin P[N]:=FFrames[I][J].Points[K]; Inc(N); end;
  Lim:=1e9;
  for Round_:=0 to 4 do begin
    FillChar(M,SizeOf(M),0); Used:=0;
    for I:=0 to N-1 do begin
      if Round_>0 then begin E:=Abs(Sqrt(Sqr(P[I].X-AxisX)+Sqr(P[I].Z-AxisZ))-Radius); if E>Lim then Continue; end;
      { x2+z2 = 2ax x + 2az z + c, com z medido a partir de 1000 para nao perder precisao }
      V[0]:=P[I].X; V[1]:=P[I].Z-1000; V[2]:=1; V[3]:=Sqr(V[0])+Sqr(V[1]); Inc(Used);
      for J:=0 to 2 do for K:=0 to 3 do M[J,K]:=M[J,K]+V[J]*V[K];
    end;
    if Used<8 then Exit;
    for J:=0 to 2 do begin L:=J; for K:=J+1 to 2 do if Abs(M[K,J])>Abs(M[L,J]) then L:=K; if Abs(M[L,J])<1e-6 then Exit;
      if L<>J then for K:=0 to 3 do begin S:=M[J,K]; M[J,K]:=M[L,K]; M[L,K]:=S; end;
      for L:=0 to 2 do if L<>J then begin D:=M[L,J]/M[J,J]; for K:=J to 3 do M[L,K]:=M[L,K]-D*M[J,K]; end; end;
    AxisX:=M[0,3]/M[0,0]/2; AxisZ:=M[1,3]/M[1,1]/2; S:=M[2,3]/M[2,2]+Sqr(AxisX)+Sqr(AxisZ); if S<=0 then Exit;
    Radius:=Sqrt(S); AxisZ:=AxisZ+1000; Lim:=12;
  end;
  Result:=(Radius>30) and (Radius<500) and (Used>=N*0.6);
end;

function WrapPi(A:Double):Double;
begin while A>Pi do A:=A-2*Pi; while A<-Pi do A:=A+2*Pi; Result:=A; end;

{ girando a mesa de A, o marcador que nasce em Phi0 aparece em Phi0-A. Resolve os
  angulos dos quadros e a posicao dos marcadores juntos, sem supor passo igual:
  a emenda da fita nao precisa ser perfeita. Devolve o erro medio, em graus. }
function TTapeTracker.SolveAngles(AX,AZ,R:Double):Double;
var I,J,K,Pass,N,NF:Integer; Phi:array of array of Double; Good:array of array of Boolean; SF,CF,W,A,Last:Double;
    M:array[0..TAPE_MAX_TAGS-1,0..TAPE_MAX_TAGS-1] of Double; D:array[0..TAPE_MAX_TAGS-1] of Double; SumW,SumR:Double; Known:array[0..TAPE_MAX_TAGS-1] of Boolean; Err:Double; Grew:Boolean;
begin
  Result:=1e9; NF:=Length(FFrames); SetLength(Phi,NF); SetLength(Good,NF); SetLength(FAngles,NF); SetLength(FHasAngle,NF);
  FillChar(Known,SizeOf(Known),0);
  for I:=0 to NF-1 do begin SetLength(Phi[I],Length(FFrames[I])); SetLength(Good[I],Length(FFrames[I])); FHasAngle[I]:=False;
    for J:=0 to High(FFrames[I]) do Good[I][J]:=TagPhi(FFrames[I][J],AX,AZ,R,Phi[I][J]); end;
  I:=0; while (I<NF) and not FHasAngle[Max(0,I-1)] do begin
    for J:=0 to High(FFrames[I]) do if Good[I][J] then begin FHasAngle[I]:=True; FAngles[I]:=0; FTagAngle[FFrames[I][J].ID]:=Phi[I][J]; Known[FFrames[I][J].ID]:=True; end;
    if FHasAngle[I] then Break; Inc(I); end;
  { espalha a partir do primeiro quadro que viu a fita }
  repeat Grew:=False;
    for I:=0 to NF-1 do begin
      if not FHasAngle[I] then begin SF:=0; CF:=0; N:=0;
        for J:=0 to High(FFrames[I]) do if Good[I][J] and Known[FFrames[I][J].ID] then begin A:=FTagAngle[FFrames[I][J].ID]-Phi[I][J]; SF:=SF+Sin(A); CF:=CF+Cos(A); Inc(N); end;
        if N=0 then Continue; FHasAngle[I]:=True; FAngles[I]:=ArcTan2(SF,CF); Grew:=True; end;
      for J:=0 to High(FFrames[I]) do if Good[I][J] and not Known[FFrames[I][J].ID] then begin K:=FFrames[I][J].ID; Known[K]:=True; FTagAngle[K]:=Phi[I][J]+FAngles[I]; Grew:=True; end;
    end;
  until not Grew;
  { minimos quadrados: elimina os quadros e resolve so os marcadores (30x30) }
  for Pass:=0 to 5 do begin
    FillChar(M,SizeOf(M),0); FillChar(D,SizeOf(D),0);
    for K:=0 to TAPE_MAX_TAGS-1 do M[K,K]:=1e-6;
    for I:=0 to NF-1 do if FHasAngle[I] then begin SumW:=0; SumR:=0;
      for J:=0 to High(FFrames[I]) do if Good[I][J] then begin W:=Cos(Phi[I][J]); SumW:=SumW+W; SumR:=SumR+W*WrapPi(FTagAngle[FFrames[I][J].ID]-Phi[I][J]-FAngles[I]); end;
      if SumW=0 then Continue;
      for J:=0 to High(FFrames[I]) do if Good[I][J] then begin K:=FFrames[I][J].ID; W:=Cos(Phi[I][J]);
        M[K,K]:=M[K,K]+W; D[K]:=D[K]-W*(WrapPi(FTagAngle[K]-Phi[I][J]-FAngles[I])-SumR/SumW);
        for N:=0 to High(FFrames[I]) do if Good[I][N] then M[K,FFrames[I][N].ID]:=M[K,FFrames[I][N].ID]-W*Cos(Phi[I][N])/SumW; end; end;
    { a matriz e simetrica e positiva: elimina sem trocar linhas }
    for K:=0 to TAPE_MAX_TAGS-1 do for I:=K+1 to TAPE_MAX_TAGS-1 do if M[I,K]<>0 then begin A:=M[I,K]/M[K,K]; for J:=K to TAPE_MAX_TAGS-1 do M[I,J]:=M[I,J]-A*M[K,J]; D[I]:=D[I]-A*D[K]; end;
    for K:=TAPE_MAX_TAGS-1 downto 0 do begin A:=D[K]; for J:=K+1 to TAPE_MAX_TAGS-1 do A:=A-M[K,J]*D[J]; D[K]:=A/M[K,K]; end;
    for K:=0 to TAPE_MAX_TAGS-1 do FTagAngle[K]:=FTagAngle[K]+D[K];
    for I:=0 to NF-1 do if FHasAngle[I] then begin SF:=0; CF:=0;
      for J:=0 to High(FFrames[I]) do if Good[I][J] then begin W:=Cos(Phi[I][J]); A:=FTagAngle[FFrames[I][J].ID]-Phi[I][J]; SF:=SF+W*Sin(A); CF:=CF+W*Cos(A); end;
      if (SF<>0) or (CF<>0) then FAngles[I]:=ArcTan2(SF,CF);
      { marcador lido errado: sai o pior de cada quadro, se estiver longe }
      if Pass<4 then begin K:=-1; W:=DegToRad(5);
        for J:=0 to High(FFrames[I]) do if Good[I][J] then begin A:=Abs(WrapPi(FTagAngle[FFrames[I][J].ID]-Phi[I][J]-FAngles[I])); if A>W then begin W:=A; K:=J; end; end;
        if K>=0 then Good[I][K]:=False; end;
    end;
  end;
  Err:=0; N:=0; Last:=0; K:=0;
  for I:=0 to NF-1 do if FHasAngle[I] then begin
    for J:=0 to High(FFrames[I]) do if Good[I][J] then begin Err:=Err+Abs(WrapPi(FTagAngle[FFrames[I][J].ID]-Phi[I][J]-FAngles[I])); Inc(N); end;
    if K>0 then FAngles[I]:=Last+WrapPi(FAngles[I]-Last); Last:=FAngles[I]; Inc(K); end;
  if N>0 then Result:=RadToDeg(Err/N);
end;

function TTapeTracker.Solve(Final:Boolean):Boolean;
var I,J,N,S:Integer; E,Best,Step,A,B,C,X0,Z0,R0:Double; Moved:Boolean; Tops:array of Double;
  function Cost(X,Z,R:Double):Double;
  { o circulo medido pela profundidade segura o ajuste quando ha poucos quadros }
  begin Result:=SolveAngles(X,Z,R)+0.03*(Abs(X-X0)+Abs(Z-Z0)+Abs(R-R0)); end;
begin
  Result:=False; if not FitCircle then Exit;
  if Final then begin
    X0:=AxisX; Z0:=AxisZ; R0:=Radius; Best:=Cost(X0,Z0,R0); Step:=4;
    while Step>=0.5 do begin Moved:=False;
      for S:=0 to 5 do begin A:=AxisX; B:=AxisZ; C:=Radius;
        case S of 0:A:=A+Step; 1:A:=A-Step; 2:B:=B+Step; 3:B:=B-Step; 4:C:=C+Step; 5:C:=C-Step; end;
        E:=Cost(A,B,C); if E<Best then begin Best:=E; AxisX:=A; AxisZ:=B; Radius:=C; Moved:=True; Break; end; end;
      if not Moved then Step:=Step/2; end;
  end;
  ResidualDeg:=SolveAngles(AxisX,AxisZ,Radius);
  N:=0; Tops:=nil;
  for I:=0 to High(FFrames) do for J:=0 to High(FFrames[I]) do begin SetLength(Tops,N+1); Tops[N]:=FFrames[I][J].TopY; Inc(N); end;
  for I:=1 to N-1 do begin A:=Tops[I]; J:=I-1; while (J>=0) and (Tops[J]>A) do begin Tops[J+1]:=Tops[J]; Dec(J); end; Tops[J+1]:=A; end;
  if N=0 then Exit; FloorY:=Tops[N div 2];
  Result:=ResidualDeg<1.5;
end;

procedure SaveTapePDF(const FileName:string; DiameterMM:Double);
const PT=72/25.4; PAGE_W=297.0; PAGE_H=210.0; LEFT=14.0;
var Tags,PerRow,K,I,X,Y,Pages,Rows,P,R,Obj:Integer; Cell,X0,Y0,RowH:Double; Body,Pdf:string; Offs:array of Integer; FS:TFormatSettings;
  function N(V:Double):string; begin Result:=FormatFloat('0.###',V*PT,FS); end;
  { UTF-8 para a codificacao da fonte; so ha letras do portugues }
  function Latin(const S:string):string;
  var I:Integer;
  begin Result:=''; I:=1; while I<=Length(S) do begin if (Ord(S[I])=$C3) and (I<Length(S)) then begin Result:=Result+Chr(Ord(S[I+1])+$40); Inc(I,2); end else begin Result:=Result+S[I]; Inc(I); end; end; end;
  procedure Rect(AX,AY,AW,AH:Double); begin Body:=Body+N(AX)+' '+N(PAGE_H-AY-AH)+' '+N(AW)+' '+N(AH)+' re f'#10; end;
  procedure Text(AX,AY,Size:Double; const S:string); begin Body:=Body+'BT /F1 '+FormatFloat('0.#',Size,FS)+' Tf '+N(AX)+' '+N(PAGE_H-AY)+' Td ('+Latin(S)+') Tj ET'#10; end;
  procedure AddObj(const S:string); begin SetLength(Offs,Length(Offs)+1); Offs[High(Offs)]:=Length(Pdf); Pdf:=Pdf+IntToStr(Length(Offs))+' 0 obj'#10+S+#10'endobj'#10; end;
var F:TFileStream; Kids:string; PageBody:array of string;
begin
  FS:=DefaultFormatSettings; FS.DecimalSeparator:='.'; TapeLayout(DiameterMM,Tags,Cell);
  PerRow:=Max(1,Trunc((PAGE_W-2*LEFT-8)/(PITCH_CELLS*Cell))); RowH:=TAPE_CELLS*Cell+12; Rows:=Max(1,Trunc((PAGE_H-34)/RowH));
  Pages:=(Tags+PerRow*Rows-1) div (PerRow*Rows); SetLength(PageBody,Pages);
  for P:=0 to Pages-1 do begin Body:='';
    Text(LEFT,10,10,Format('MultiScan3D - fita para mesa de %s mm - folha %d de %d - imprima em 100%% (tamanho real)',[FormatFloat('0.#',DiameterMM,FS),P+1,Pages]));
    Text(LEFT,15,8,'Recorte as tiras na linha, emende na ordem dos números e cole em volta da mesa, com os números para baixo. O alto da fita fica na altura do tampo.');
    Text(LEFT,19.5,8,'Confira com régua: esta barra tem 100 mm.'); Rect(LEFT+70,17.5,100,1.5);
    for R:=0 to Rows-1 do begin Y0:=26+R*RowH;
      for I:=0 to PerRow-1 do begin K:=(P*Rows+R)*PerRow+I; if K>=Tags then Break; X0:=LEFT+I*PITCH_CELLS*Cell;
        for Y:=0 to TAPE_CELLS-1 do for X:=0 to TAG_CELLS-1 do if TapeInk(K*PITCH_CELLS+X+0.5,Y+0.5,Tags) then Rect(X0+X*Cell,Y0+Y*Cell,Cell+0.02,Cell+0.02);
        Text(X0,Y0+TAPE_CELLS*Cell-1.5,7,IntToStr(K+1));
        { linhas de corte }
        Rect(X0,Y0-0.1,PITCH_CELLS*Cell,0.1); Rect(X0,Y0+TAPE_CELLS*Cell,PITCH_CELLS*Cell,0.1);
        if (I=PerRow-1) or (K=Tags-1) then begin Rect(X0+PITCH_CELLS*Cell,Y0,0.1,TAPE_CELLS*Cell); Text(X0+PITCH_CELLS*Cell+1,Y0+6,6,'cole'); Text(X0+PITCH_CELLS*Cell+1,Y0+9,6,'aqui'); end;
      end; end;
    PageBody[P]:=Body; end;
  Pdf:='%PDF-1.4'#10; AddObj('<< /Type /Catalog /Pages 2 0 R >>');
  Kids:=''; for P:=0 to Pages-1 do Kids:=Kids+IntToStr(4+2*P)+' 0 R '; AddObj('<< /Type /Pages /Kids ['+Kids+'] /Count '+IntToStr(Pages)+' >>');
  AddObj('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>');
  for P:=0 to Pages-1 do begin
    AddObj('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 '+N(PAGE_W)+' '+N(PAGE_H)+'] /Resources << /Font << /F1 3 0 R >> >> /Contents '+IntToStr(5+2*P)+' 0 R >>');
    AddObj('<< /Length '+IntToStr(Length(PageBody[P]))+' >>'#10'stream'#10+PageBody[P]+'endstream'); end;
  Obj:=Length(Pdf); Pdf:=Pdf+'xref'#10'0 '+IntToStr(Length(Offs)+1)+#10'0000000000 65535 f '#10;
  for I:=0 to High(Offs) do Pdf:=Pdf+Format('%.10d 00000 n ',[Offs[I]])+#10;
  Pdf:=Pdf+'trailer << /Size '+IntToStr(Length(Offs)+1)+' /Root 1 0 R >>'#10'startxref'#10+IntToStr(Obj)+#10'%%EOF'#10;
  F:=TFileStream.Create(FileName,fmCreate); try F.WriteBuffer(Pdf[1],Length(Pdf)); finally F.Free; end;
end;
end.
