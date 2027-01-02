unit multiscan3d_autocal;
{$mode objfpc}{$H+}
interface
uses SysUtils, Math, airgbdscan;
type TAxisEvidence = record A,B: TVec3; Angle: Double; end;
     TAxisEvidenceArray = array of TAxisEvidence;
function FitAxis(const E: TAxisEvidenceArray; var Cal:TScanCalibration; out Direction:Integer; out ErrorMM:Double):Boolean;
function EstimateGeometry(S:TAIRGBDScan; var Cal:TScanCalibration; out Direction:Integer; out Voxel,ErrorMM:Double):Boolean;
function FitAxisByShape(S:TAIRGBDScan; var Cal:TScanCalibration; out Direction:Integer; out ErrorMM:Double):Boolean;
function LastGeometryDiag:string;
function LastGeometryMethod:string; // 'cor' ou 'forma'
implementation
const
  PAL_BUCKETS = 16384;
  PAL_MASK    = PAL_BUCKETS - 1;
  Y_BAND_MM   = 15.0;
type
  TObservation = record
    Used: Boolean;
    Key: Int64;
    N: Integer;
    X,Y,Z,XX,YY: Double;
  end;
  TPalette = array of TObservation;
var
  GLastDiag: string = '';
  GMethod: string = '';

function LastGeometryDiag:string;
begin
  Result := GLastDiag;
end;

function LastGeometryMethod:string;
begin
  Result := GMethod;
end;

function Median(var A:array of Double):Double;
  procedure Sort(L,R:Integer);
  var I,J:Integer; P,T:Double;
  begin I:=L; J:=R; P:=A[(L+R) div 2]; repeat
    while A[I]<P do Inc(I); while A[J]>P do Dec(J); if I<=J then begin T:=A[I]; A[I]:=A[J]; A[J]:=T; Inc(I); Dec(J); end;
    until I>J; if L<J then Sort(L,J); if I<R then Sort(I,R);
  end;
begin if Length(A)=0 then Exit(0); Sort(0,High(A)); Result:=A[Length(A) div 2]; end;

function FitAxis(const E: TAxisEvidenceArray; var Cal:TScanCalibration; out Direction:Integer; out ErrorMM:Double):Boolean;
var D,I,N,BestN,Count:Integer; C,S,U,V,Q,X,Z,AX,AZ,Err,Best,Other:Double; PX,PZ,Residual:array of Double;
begin
  Result:=False; Direction:=0; ErrorMM:=0; Best:=1e30; Other:=1e30; BestN:=0;
  GLastDiag:='';
  if Length(E)<8 then
  begin
    GLastDiag:=Format('poucas evidências visuais (%d, mínimo 8)',[Length(E)]);
    Exit;
  end;
  for D:=-1 to 1 do begin
    if D=0 then Continue; SetLength(PX,Length(E)); SetLength(PZ,Length(E)); N:=0;
    for I:=0 to High(E) do begin
      C:=Cos(D*E[I].Angle); S:=Sin(D*E[I].Angle); Q:=2*(1-C);
      if (Q<0.12) or (Abs(E[I].A.Y-E[I].B.Y)>12) then Continue;
      U:=E[I].B.X-C*E[I].A.X-S*E[I].A.Z;
      V:=E[I].B.Z+S*E[I].A.X-C*E[I].A.Z;
      PX[N]:=((1-C)*U+S*V)/Q; PZ[N]:=(-S*U+(1-C)*V)/Q; Inc(N);
    end;
    if N<8 then Continue; SetLength(PX,N); SetLength(PZ,N); AX:=Median(PX); AZ:=Median(PZ);
    SetLength(Residual,Length(E)); Count:=0;
    for I:=0 to High(E) do begin C:=Cos(D*E[I].Angle); S:=Sin(D*E[I].Angle);
      X:=AX+C*(E[I].A.X-AX)+S*(E[I].A.Z-AZ); Z:=AZ-S*(E[I].A.X-AX)+C*(E[I].A.Z-AZ);
      Err:=Sqrt(Sqr(X-E[I].B.X)+Sqr(Z-E[I].B.Z)+Sqr(E[I].A.Y-E[I].B.Y));
      Residual[I]:=Err; if Err<=15 then Inc(Count);
    end;
    Err:=Median(Residual);
    if Err<Best then begin Other:=Best; Best:=Err; BestN:=Count; Direction:=D; Cal.AxisX:=AX; Cal.AxisZ:=AZ; end else Other:=Min(Other,Err);
  end;
  ErrorMM:=Best;
  Result:=(Direction<>0) and (Best<=12) and (BestN>=Max(8,Ceil(Length(E)*0.65))) and (Other>Best+4) and (Cal.AxisZ>=Cal.MinMM) and (Cal.AxisZ<=Cal.MaxMM);
  if not Result then
  begin
    if Direction=0 then
      GLastDiag:=Format('sem pares angulares válidos (%d evidências)',[Length(E)])
    else if (Cal.AxisZ<Cal.MinMM) or (Cal.AxisZ>Cal.MaxMM) then
      GLastDiag:=Format('eixo Z estimado (%.0f mm) fora da faixa %d-%d mm (erro=%.1f mm, %d/%d inliers)',[Cal.AxisZ,Cal.MinMM,Cal.MaxMM,Best,BestN,Length(E)])
    else if Other<=Best+4 then
      GLastDiag:=Format('sentido de rotação ambíguo (melhor=%.1f mm vs oposto=%.1f mm, %d evidências)',[Best,Other,Length(E)])
    else
      GLastDiag:=Format('ajuste de eixo impreciso (erro=%.1f mm, inliers=%d/%d)',[Best,BestN,Length(E)]);
  end;
end;

function HashSlot(const P:TPalette; Key:Int64; CreateNew:Boolean):Integer;
var Slot,Step:Integer;
begin
  Slot:=Integer((QWord(Key) * 2654435761) and PAL_MASK);
  for Step:=0 to PAL_MASK do
  begin
    if not P[Slot].Used then
    begin
      if CreateNew then
      begin
        P[Slot].Used:=True;
        P[Slot].Key:=Key;
        Exit(Slot);
      end
      else
        Exit(-1);
    end;
    if P[Slot].Key=Key then Exit(Slot);
    Slot:=(Slot+1) and PAL_MASK;
  end;
  Result:=-1;
end;

procedure GetPalette(F:TScanFrame; const Cal:TScanCalibration; out P:TPalette);
var I,X,Y,ColorKey,Band,Slot:Integer; Key:Int64; C:TRGB; V:TVec3;
begin
  SetLength(P,PAL_BUCKETS);
  FillChar(P[0],Length(P)*SizeOf(TObservation),0);
  for I:=0 to High(F.Mask) do if F.Mask[I]<>0 then begin C:=F.Color[I];
    if Max(C.R,Max(C.G,C.B))-Min(C.R,Min(C.G,C.B))<25 then Continue;
    ColorKey:=(C.R shr 4)*256+(C.G shr 4)*16+(C.B shr 4);
    X:=I mod F.Width; Y:=I div F.Width;
    V:=ProjectPoint(Cal,X,Y,F.Depth[I]);
    Band:=Floor(V.Y/Y_BAND_MM)+1024;
    if Band<0 then Band:=0;
    Key:=Int64(Band)*4096+ColorKey;
    Slot:=HashSlot(P,Key,True);
    if Slot<0 then Continue;
    Inc(P[Slot].N);
    with P[Slot] do begin X:=X+V.X; Y:=Y+V.Y; Z:=Z+V.Z; XX:=XX+Sqr(V.X); YY:=YY+Sqr(V.Y); end;
  end;
  for I:=0 to High(P) do with P[I] do if Used and (N>0) then begin
    X:=X/N; Y:=Y/N; Z:=Z/N; XX:=Max(0,XX/N-Sqr(X)); YY:=Max(0,YY/N-Sqr(Y));
  end;
end;

{ Eixo e sentido so pela forma: os pontos de um quadro, girados em torno do eixo
  candidato, tem de cair sobre a superficie medida em outro quadro. Serve para
  peca cinza ou de uma cor so. }
type
  TShapePair = record
    F: TScanFrame;       { quadro que confere }
    Angle: Double;       { giro com sinal entre os dois }
    P: array of TVec3;
  end;
  TShapePairs = array of TShapePair;
const
  SHAPE_CAP = 20.0;      { mm; acima disso o ponto nao pertence a superficie }
  SHAPE_MAX_ERROR = 6.0;

function ShapeError(const Pairs:TShapePairs; const Cal:TScanCalibration; Dir,Turns:Integer; AX,AZ:Double):Double;
var I,K,U,V,J,N:Integer; C,Sn,X,Z,D,DX,DZ,Sum:Double;
begin
  Sum:=0; N:=0;
  for I:=0 to High(Pairs) do with Pairs[I] do begin
    C:=Cos(Dir*Angle/Turns); Sn:=Sin(Dir*Angle/Turns);
    for K:=0 to High(P) do begin
      DX:=P[K].X-AX; DZ:=P[K].Z-AZ; X:=AX+C*DX+Sn*DZ; Z:=AZ-Sn*DX+C*DZ;
      if Z<=1 then begin Sum:=Sum+SHAPE_CAP; Inc(N); Continue; end;
      U:=Round(Cal.CX+Cal.FX*X/Z); V:=Round(Cal.CY-Cal.FY*P[K].Y/Z);
      if (U<0) or (U>=F.Width) or (V<0) or (V>=F.Height) then Continue;
      J:=V*F.Width+U; if F.Depth[J]=0 then Continue;
      Inc(N);
      if F.Mask[J]=0 then Sum:=Sum+SHAPE_CAP
      else begin D:=Z-F.Depth[J];
        if D>SHAPE_CAP then Sum:=Sum+SHAPE_CAP/2   { atras da superficie: pode estar so escondido }
        else Sum:=Sum+Min(Abs(D),SHAPE_CAP); end;
    end;
  end;
  if N<200 then Result:=SHAPE_CAP else Result:=Sum/N;
end;

function FitAxisByShape(S:TAIRGBDScan; var Cal:TScanCalibration; out Direction:Integer; out ErrorMM:Double):Boolean;
const TurnList:array[0..3] of Integer=(1,2,3,4);
var Pairs:TShapePairs; I,J,K,D,T,Turn,N,Stride,Sel:Integer; Mean,CX0,Best,E,AX,AZ,BX,BZ,Step,Theta:Double;
    Err:array[-1..1,0..3] of Double; PX,PZ:array[-1..1,0..3] of Double; Moved:Boolean;
  procedure AddPair(A,B:TScanFrame; Ang:Double);
  var Q,X,Y,Cnt,M,W:Integer; DD:Word;
  begin
    W:=A.Width; Cnt:=0; for Q:=0 to High(A.Mask) do Inc(Cnt,A.Mask[Q]);
    M:=Max(1,Round(Sqrt(Cnt/220)));
    SetLength(Pairs,Length(Pairs)+1);
    with Pairs[High(Pairs)] do begin F:=B; Angle:=Ang; SetLength(P,0);
      Y:=2; while Y<A.Height-2 do begin X:=2; while X<W-2 do begin Q:=Y*W+X; DD:=A.Depth[Q];
          { so o miolo: na borda o sensor mistura a peca com o fundo }
          if (A.Mask[Q]<>0) and (A.Mask[Q-2]<>0) and (A.Mask[Q+2]<>0) and (A.Mask[Q-2*W]<>0) and (A.Mask[Q+2*W]<>0) and
             (Abs(Integer(A.Depth[Q-2])-A.Depth[Q+2])<25) then begin SetLength(P,Length(P)+1); P[High(P)]:=ProjectPoint(Cal,X,Y,DD); end;
          Inc(X,M); end; Inc(Y,M); end;
    end;
  end;
begin
  Result:=False; Direction:=0; ErrorMM:=0; Pairs:=nil; Mean:=0; CX0:=0; N:=0;
  Stride:=Max(1,S.FrameCount div 16); I:=0;
  while I<S.FrameCount do begin
    J:=I+1; while (J<S.FrameCount) and ((S.Frame(J).StampMS-S.Frame(I).StampMS)/1000<S.PeriodSeconds/9) do Inc(J);
    if J<S.FrameCount then begin
      Theta:=2*Pi*(S.Frame(J).StampMS-S.Frame(I).StampMS)/1000/S.PeriodSeconds;
      if Theta<=Pi/2 then begin AddPair(S.Frame(I),S.Frame(J),Theta); AddPair(S.Frame(J),S.Frame(I),-Theta); end;
    end;
    Mean:=Mean+S.Frame(I).DistanceMM; Inc(N);
    AX:=0; K:=0; for D:=0 to High(S.Frame(I).Mask) do if S.Frame(I).Mask[D]<>0 then begin AX:=AX+D mod S.Frame(I).Width; Inc(K); end;
    if K>0 then CX0:=CX0+(AX/K-Cal.CX)*S.Frame(I).DistanceMM/Cal.FX;
    Inc(I,Stride);
  end;
  if (N=0) or (Length(Pairs)<8) then begin GLastDiag:='poucos quadros para comparar a forma'; Exit; end;
  Mean:=Mean/N; CX0:=CX0/N;
  for D:=-1 to 1 do if D<>0 then for T:=0 to 3 do begin
    Turn:=TurnList[T]; Best:=1e30; BX:=CX0; BZ:=Mean;
    for J:=-2 to 16 do for K:=-5 to 5 do begin AX:=CX0+K*12; AZ:=Mean+J*15;
      E:=ShapeError(Pairs,Cal,D,Turn,AX,AZ); if E<Best then begin Best:=E; BX:=AX; BZ:=AZ; end; end;
    Step:=8;
    while Step>=0.25 do begin Moved:=False;
      for Sel:=0 to 3 do begin AX:=BX; AZ:=BZ;
        case Sel of 0:AX:=BX+Step; 1:AX:=BX-Step; 2:AZ:=BZ+Step; 3:AZ:=BZ-Step; end;
        E:=ShapeError(Pairs,Cal,D,Turn,AX,AZ); if E<Best then begin Best:=E; BX:=AX; BZ:=AZ; Moved:=True; Break; end; end;
      if not Moved then Step:=Step/2;
    end;
    Err[D,T]:=Best; PX[D,T]:=BX; PZ[D,T]:=BZ;
  end;
  if Err[1,0]<=Err[-1,0] then D:=1 else D:=-1;
  Best:=Err[D,0]; ErrorMM:=Best;
  for T:=1 to 3 do if Min(Err[1,T],Err[-1,T])<Best*0.75 then begin
    GLastDiag:=Format('a peça parece igual em mais de um lado e a volta foi fechada antes da hora (1/%d de volta); prenda nela algo que a deixe assimétrica, como um calço de um lado só',[TurnList[T]]); Exit; end;
  if Best>SHAPE_MAX_ERROR then begin GLastDiag:=Format('a forma não fecha em torno de um eixo vertical (erro=%.1f mm); confira câmera nivelada e giro constante',[Best]); Exit; end;
  if Err[-D,0]<Best*1.25+0.4 then begin GLastDiag:=Format('sentido de rotação ambíguo pela forma (%.1f mm vs %.1f mm)',[Best,Err[-D,0]]); Exit; end;
  if (PZ[D,0]<Cal.MinMM) or (PZ[D,0]>Cal.MaxMM) then begin GLastDiag:=Format('eixo Z estimado (%.0f mm) fora da faixa %d-%d mm',[PZ[D,0],Cal.MinMM,Cal.MaxMM]); Exit; end;
  Cal.AxisX:=PX[D,0]; Cal.AxisZ:=PZ[D,0]; Direction:=D; Result:=True;
end;

function EstimateGeometry(S:TAIRGBDScan; var Cal:TScanCalibration; out Direction:Integer; out Voxel,ErrorMM:Double):Boolean;
var E:TAxisEvidenceArray; P,Q:TPalette; I,J,K,L,N,Slot:Integer;
    A,B:TScanFrame; Theta,Lo,Hi,Sum:Double; V:TVec3; ColorDiag:string;
begin
  Result:=False; Direction:=0; Voxel:=0; ErrorMM:=0; GLastDiag:='';
  if S.PeriodSeconds<=0 then begin GLastDiag:='período de rotação inválido'; Exit; end;
  N:=0; Lo:=1e10; Hi:=-1e10; Sum:=0;
  for I:=0 to S.FrameCount-1 do begin A:=S.Frame(I); Sum:=Sum+A.DistanceMM;
    for K:=0 to High(A.Mask) do if A.Mask[K]<>0 then begin V:=ProjectPoint(Cal,K mod A.Width,K div A.Width,A.Depth[K]); Lo:=Min(Lo,V.Y); Hi:=Max(Hi,V.Y); end;
    if N>=10000 then Continue; { ja ha pares de sobra; altura e distancia usam todos os quadros }
    J:=I+1; while (J<S.FrameCount) and ((S.Frame(J).StampMS-A.StampMS)/1000<S.PeriodSeconds/12) do Inc(J);
    if J>=S.FrameCount then Continue; B:=S.Frame(J); Theta:=2*Pi*(B.StampMS-A.StampMS)/1000/S.PeriodSeconds;
    if Theta>Pi/3 then Continue; GetPalette(A,Cal,P); GetPalette(B,Cal,Q);
    for L:=0 to High(P) do begin
      if (not P[L].Used) or (P[L].N<5) or (P[L].XX+P[L].YY>=100) then Continue;
      Slot:=HashSlot(Q,P[L].Key,False);
      if (Slot>=0) and (Q[Slot].N>=5) and (Q[Slot].XX+Q[Slot].YY<100) and (Abs(P[L].Y-Q[Slot].Y)<12) then begin
        SetLength(E,N+1); E[N].A:=V3(P[L].X,P[L].Y,P[L].Z); E[N].B:=V3(Q[Slot].X,Q[Slot].Y,Q[Slot].Z); E[N].Angle:=Theta; Inc(N);
        if N>=10000 then Break;
      end;
    end;
  end;
  Result:=FitAxis(E,Cal,Direction,ErrorMM); GMethod:='cor';
  if not Result then begin ColorDiag:=GLastDiag; GMethod:='forma'; Result:=FitAxisByShape(S,Cal,Direction,ErrorMM);
    if Result then GLastDiag:='' else GLastDiag:='pela forma: '+GLastDiag+'; pela cor: '+ColorDiag; end;
  if Result then begin Cal.AxisY:=Lo; Voxel:=Max(6,Min(20,Ceil(Max(2*Sum/S.FrameCount/Min(Cal.FX,Cal.FY),ErrorMM*1.5)))); end;
end;
end.
