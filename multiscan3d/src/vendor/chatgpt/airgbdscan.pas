unit airgbdscan;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math;
type
  { quadro sem a peca: quem captura pode pular e seguir }
  EScanEmptyFrame = class(Exception);
  TRGB = packed record R,G,B: Byte; end;
  TVec3 = record X,Y,Z: Double; end;
  TScanCalibration = record
    FX,FY,CX,CY,AxisX,AxisY,AxisZ: Double;
    MinMM,MaxMM,DeltaMM: Word;
  end;
  TScanFrame = class
    Width,Height: Integer;
    StampMS: QWord;
    DepthStamp,ColorStamp: LongWord;
    SyncMS: Integer; // diferenca entre cor e profundidade
    Depth: array of Word;
    Color: array of TRGB;
    Mask: array of Byte;
    Profile: array[0..2] of Integer;
    DistanceMM: Double;
    constructor Create(W,H: Integer);
    procedure SaveRaw(const FN:string);
    class function LoadRaw(const FN:string):TScanFrame;
  end;
  TScanSignature = array of Single; // imagem reduzida: ocupacao, relevo e cor por celula
  TScanQuad = record
    P: array[0..3] of TVec3;
    RGB: TRGB;
    Observed: Boolean;
  end;
  TScanMesh = class
    Faces: array of TScanQuad;
    Count: Integer;
    VolumeMM3, VoxelMM: Double;
    UnknownFaces: Integer;
    procedure Add(const A,B,C,D:TVec3; const RGB:TRGB; Observed:Boolean);
    procedure ExportAll(const Folder:string);
  end;
  TAIRGBDScan = class(TComponent)
  private
    FBackground:TScanFrame;
    FFrames:TList;
    FCal:TScanCalibration;
    FSigs:array of TScanSignature;
    FCandidate:Integer;
    FMaxChange:Double;
    FRefMM:Double;
    FAngles:array of Double;
    FFloorY:Double;
    FPeriod:Double;
    FDirection:Integer;
    function BestReturn:Integer;
    function RefineTurn(Best:Integer):Double;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure Configure(const Cal:TScanCalibration; Direction:Integer);
    procedure SetBackground(Frame:TScanFrame);
    procedure ApplyDetectedGeometry(const Cal:TScanCalibration; Direction:Integer);
    procedure Segment(Frame:TScanFrame);
    function AddFrame(Frame:TScanFrame):Boolean; // ownership transfer on success
    function FinishTurn:Boolean; // fim da captura: usa a volta ja vista, se houver
    function FrameCount:Integer;
    function Frame(Index:Integer):TScanFrame;
    function PeriodSeconds:Double;
    { angulo do quadro em radianos, ja com o sentido: medido (fita da mesa) ou, sem isso, pelo tempo }
    function FrameAngle(Index:Integer):Double;
    procedure SetMeasuredAngles(const Angles:array of Double);
    { guarda um quadro sem procurar a volta: o angulo vem depois }
    procedure AddLoose(F:TScanFrame);
    { faixa e tampo medidos na propria mesa; separa a peca de novo em todos os quadros }
    procedure SetTable(MinMM,MaxMM:Integer; FloorY:Double);
    procedure Resegment;
    procedure DropFrame(Index:Integer);
    function RPM:Double;
    function BuildMesh(VoxelMM:Double):TScanMesh;
    procedure ExportPoints(const FN:string);
    property Calibration:TScanCalibration read FCal;
  end;
function V3(X,Y,Z:Double):TVec3;
function ProjectPoint(const Cal:TScanCalibration; X,Y:Integer; DepthMM:Word):TVec3;
function ToObject(const Cal:TScanCalibration; const P:TVec3; Angle:Double):TVec3;
{ preto absoluto marca o ponto que a camera de cor nao viu }
function UnknownColor:TRGB;
function IsUnknownColor(const C:TRGB):Boolean;
function Signature(F:TScanFrame; RefMM:Double):TScanSignature;
function SignatureDistance(const A,B:TScanSignature):Double;
implementation
uses fpjson;
const TOLERATED_VIEWS = 40;
const RawMagic: array[0..3] of Char = ('R','G','D','1');
function UnknownColor:TRGB;
begin Result.R:=0; Result.G:=0; Result.B:=0; end;
function IsUnknownColor(const C:TRGB):Boolean;
begin Result:=(C.R=0) and (C.G=0) and (C.B=0); end;
function V3(X,Y,Z:Double):TVec3;
begin Result.X:=X; Result.Y:=Y; Result.Z:=Z; end;
function ProjectPoint(const Cal:TScanCalibration; X,Y:Integer; DepthMM:Word):TVec3;
begin Result:=V3((X-Cal.CX)*DepthMM/Cal.FX,(Cal.CY-Y)*DepthMM/Cal.FY,DepthMM); end;
function ToObject(const Cal:TScanCalibration; const P:TVec3; Angle:Double):TVec3;
var X,Z,C,S:Double;
begin X:=P.X-Cal.AxisX; Z:=P.Z-Cal.AxisZ; C:=Cos(Angle); S:=Sin(Angle);
  Result:=V3(C*X-S*Z,P.Y-Cal.AxisY,S*X+C*Z); end;
constructor TScanFrame.Create(W,H:Integer);
begin inherited Create; if (W<1) or (H<1) or (W>1920) or (H>1080) then raise Exception.Create('Dimensões RGB-D inválidas');
  Width:=W; Height:=H; SetLength(Depth,W*H); SetLength(Color,W*H); SetLength(Mask,W*H);
end;
procedure TScanFrame.SaveRaw(const FN:string);
var F:TFileStream;
begin
  if FileExists(FN) then raise Exception.Create('Captura existente: '+FN);
  F:=TFileStream.Create(FN,fmCreate);
  try F.WriteBuffer(RawMagic,4); F.WriteBuffer(Width,4); F.WriteBuffer(Height,4);
    F.WriteBuffer(StampMS,8); F.WriteBuffer(DepthStamp,4); F.WriteBuffer(ColorStamp,4);
    F.WriteBuffer(Depth[0],Length(Depth)*2); F.WriteBuffer(Color[0],Length(Color)*3);
    F.WriteBuffer(Mask[0],Length(Mask));
  finally F.Free; end;
end;
class function TScanFrame.LoadRaw(const FN:string):TScanFrame;
var F:TFileStream; M:array[0..3] of Char; W,H:Integer;
begin Result:=nil; F:=TFileStream.Create(FN,fmOpenRead or fmShareDenyWrite);
  try F.ReadBuffer(M,4); if not CompareMem(@M,@RawMagic,4) then raise Exception.Create('Formato RGB-D inválido');
    F.ReadBuffer(W,4); F.ReadBuffer(H,4);
    Result:=TScanFrame.Create(W,H);
    try
      if F.Size<>28+Int64(W)*H*6 then raise Exception.Create('Tamanho RGB-D inválido');
      F.ReadBuffer(Result.StampMS,8); F.ReadBuffer(Result.DepthStamp,4); F.ReadBuffer(Result.ColorStamp,4);
      F.ReadBuffer(Result.Depth[0],W*H*2); F.ReadBuffer(Result.Color[0],W*H*3); F.ReadBuffer(Result.Mask[0],W*H);
    except FreeAndNil(Result); raise; end;
  finally F.Free; end;
end;
constructor TAIRGBDScan.Create(AOwner:TComponent);
begin inherited Create(AOwner); FFrames:=TList.Create; FCandidate:=-1; FFloorY:=-1e9; end;
destructor TAIRGBDScan.Destroy;
var I:Integer;
begin for I:=0 to FFrames.Count-1 do TObject(FFrames[I]).Free; FFrames.Free; FBackground.Free; inherited Destroy; end;
procedure TAIRGBDScan.Configure(const Cal:TScanCalibration; Direction:Integer);
begin
  if (FFrames.Count<>0) or Assigned(FBackground) then raise Exception.Create('Crie novo scan para recalibrar');
  if IsNan(Cal.FX) or IsInfinite(Cal.FX) or IsNan(Cal.FY) or IsInfinite(Cal.FY) or
    (Cal.FX<=0) or (Cal.FY<=0) or IsNan(Cal.CX) or IsInfinite(Cal.CX) or IsNan(Cal.CY) or IsInfinite(Cal.CY) or
    IsNan(Cal.AxisX) or IsInfinite(Cal.AxisX) or IsNan(Cal.AxisY) or IsInfinite(Cal.AxisY) or
    IsNan(Cal.AxisZ) or IsInfinite(Cal.AxisZ) or (Cal.AxisZ<=0) or
    (Cal.MinMM<200) or (Cal.MaxMM>1200) or (Cal.MaxMM<=Cal.MinMM) or (Cal.DeltaMM<5) or (Cal.DeltaMM>100) or
    (Abs(Direction)<>1) then raise Exception.Create('Calibração ou faixa inválida');
  FCal:=Cal; FDirection:=Direction;
end;
procedure TAIRGBDScan.ApplyDetectedGeometry(const Cal:TScanCalibration; Direction:Integer);
begin if ((FPeriod<=0) and (Length(FAngles)=0)) or (Abs(Direction)<>1) then raise Exception.Create('Geometria não validada'); FCal.AxisX:=Cal.AxisX; FCal.AxisY:=Cal.AxisY; FCal.AxisZ:=Cal.AxisZ; FDirection:=Direction; end;
procedure TAIRGBDScan.SetBackground(Frame:TScanFrame);
begin if (Frame=nil) or (FCal.FX<=0) or Assigned(FBackground) then raise Exception.Create('Fundo inválido');
  if (FCal.CX<0) or (FCal.CX>=Frame.Width) or (FCal.CY<0) or (FCal.CY>=Frame.Height) then raise Exception.Create('Centro óptico fora do frame');
  FBackground:=Frame;
end;
procedure TAIRGBDScan.Segment(Frame:TScanFrame);
var I,J,N,Head,Tail,Best,LabelID,X,Y,K,Lo,Hi,OutOfRange,InRange:Integer; Queue,Labels:array of Integer; B,D:Word; Sum:Int64;
  procedure Visit(P:Integer);
  begin if (Frame.Mask[P]=1) and (Labels[P]=0) then begin Labels[P]:=LabelID; Queue[Tail]:=P; Inc(Tail); end; end;
begin
  if (FBackground=nil) or (Frame.Width<>FBackground.Width) or (Frame.Height<>FBackground.Height) then raise Exception.Create('Fundo incompatível');
  N:=Length(Frame.Depth); FillChar(Frame.Mask[0],N,0); FillChar(Frame.Profile,SizeOf(Frame.Profile),0);
  OutOfRange:=0; InRange:=0;
  for I:=0 to N-1 do begin D:=Frame.Depth[I]; B:=FBackground.Depth[I];
    if (D>0) and ((B=0) or (Integer(B)-Integer(D)>=FCal.DeltaMM)) and
      ((FCal.CY-I div Frame.Width)*D/FCal.FY>=FFloorY) then
      if (D>=FCal.MinMM) and (D<=FCal.MaxMM) then begin Frame.Mask[I]:=1; Inc(InRange); end else Inc(OutOfRange);
  end;
  if InRange<20 then begin Frame.DistanceMM:=0; FillChar(Frame.Mask[0],N,0); Exit; end;
  SetLength(Queue,N); SetLength(Labels,N); Best:=0; LabelID:=0; K:=0;
  for I:=0 to N-1 do if (Frame.Mask[I]=1) and (Labels[I]=0) then
  begin Inc(LabelID); Head:=0; Tail:=0; Visit(I);
    while Head<Tail do begin J:=Queue[Head]; Inc(Head); X:=J mod Frame.Width; Y:=J div Frame.Width;
      if X>0 then Visit(J-1); if X<Frame.Width-1 then Visit(J+1);
      if Y>0 then Visit(J-Frame.Width); if Y<Frame.Height-1 then Visit(J+Frame.Width);
    end;
    if Tail>Best then begin Best:=Tail; K:=LabelID; end;
  end;
  Lo:=Frame.Width; Hi:=-1; Sum:=0;
  for I:=0 to N-1 do begin
    if (Best<20) or (Labels[I]<>K) then Frame.Mask[I]:=0
    else begin X:=I mod Frame.Width; Lo:=Min(Lo,X); Hi:=Max(Hi,X); Sum:=Sum+Frame.Depth[I]; end;
  end;
  Frame.DistanceMM:=0;
  if Best<20 then Exit;
  Frame.DistanceMM:=Sum/Best;
  for I:=0 to N-1 do if Frame.Mask[I]=1 then
    Inc(Frame.Profile[Min(2,((I mod Frame.Width)-Lo)*3 div (Hi-Lo+1))]);
end;
{ Uma imagem de ate 80x60 celulas da peca. Poucas celulas no quadro inteiro
  confundem posicoes diferentes de uma peca pequena. }
function Signature(F:TScanFrame; RefMM:Double):TScanSignature;
var X,Y,I,J,CS,GW:Integer; U:Double; C:TRGB;
begin
  CS:=Max(1,F.Width div 80); GW:=(F.Width+CS-1) div CS; U:=1/(CS*CS);
  Result:=nil; SetLength(Result,GW*((F.Height+CS-1) div CS)*5);
  for Y:=0 to F.Height-1 do for X:=0 to F.Width-1 do begin I:=Y*F.Width+X;
    if F.Mask[I]=0 then Continue; J:=((Y div CS)*GW+X div CS)*5; C:=F.Color[I];
    Result[J]:=Result[J]+U; Result[J+1]:=Result[J+1]+U*(F.Depth[I]-RefMM)/200;
    Result[J+2]:=Result[J+2]+U*C.R/255; Result[J+3]:=Result[J+3]+U*C.G/255; Result[J+4]:=Result[J+4]+U*C.B/255;
  end;
end;
{ 0 = mesma vista; perto de 1 = sem relacao }
function SignatureDistance(const A,B:TScanSignature):Double;
var I:Integer; Sum,Area,O:Double;
begin
  Sum:=0; Area:=0; I:=0;
  while I<Length(A) do begin
    O:=Max(A[I],B[I]);
    if O>0 then begin Area:=Area+O;
      Sum:=Sum+Abs(A[I]-B[I])+Abs(A[I+1]-B[I+1])+(Abs(A[I+2]-B[I+2])+Abs(A[I+3]-B[I+3])+Abs(A[I+4]-B[I+4]))/3; end;
    Inc(I,5);
  end;
  if Area>0 then Result:=Sum/Area else Result:=0;
end;
function TAIRGBDScan.BestReturn:Integer;
var K:Integer; D,Best:Double;
begin
  Result:=-1; Best:=1e30;
  if FCandidate>=0 then for K:=FCandidate to High(FSigs) do begin
    D:=SignatureDistance(FSigs[0],FSigs[K]); if D<Best then begin Best:=D; Result:=K; end; end;
end;
{ A volta termina onde a diferenca para o inicio e minima, e esse ponto quase
  nunca cai em cima de um quadro. Ajusta uma parabola em torno do minimo, com
  os tres primeiros quadros como referencia, e usa a media. }
function TAIRGBDScan.RefineTurn(Best:Integer):Double;
var J,K,M,H,N:Integer; Sum,D,Low,T0,T1,T2,E0,E1,E2,A,B:Double;
  function E(R,Q:Integer):Double; begin Result:=Sqr(SignatureDistance(FSigs[R],FSigs[Q])); end;
  function T(Q:Integer):Double; begin Result:=(Frame(Q).StampMS-Frame(0).StampMS)/1000; end;
begin
  H:=Max(1,Round(Best/72)); Sum:=0; N:=0;
  for J:=0 to 2 do begin
    M:=-1; Low:=1e30;
    for K:=Max(FCandidate,Best+J-2*H) to Min(High(FSigs),Best+J+2*H) do begin D:=E(J,K); if D<Low then begin Low:=D; M:=K; end; end;
    if (M-H<=J) or (M+H>High(FSigs)) then Continue;
    T1:=T(M); T0:=T(M-H)-T1; T2:=T(M+H)-T1; E1:=E(J,M); E0:=E(J,M-H)-E1; E2:=E(J,M+H)-E1;
    A:=(E0/T0-E2/T2)/(T0-T2); B:=E0/T0-A*T0;
    if A<=0 then Continue;
    Sum:=Sum+T1+EnsureRange(-B/(2*A),T0,T2)-T(J); Inc(N);
  end;
  if N>0 then Result:=Sum/N else Result:=T(Best);
end;
function TAIRGBDScan.FinishTurn:Boolean;
var B:Integer;
begin
  if FPeriod=0 then begin B:=BestReturn; if B>=0 then FPeriod:=RefineTurn(B); end;
  Result:=FPeriod>0;
end;
function TAIRGBDScan.AddFrame(Frame:TScanFrame):Boolean;
var S:TScanSignature; Dist,Elapsed:Double; N:Integer;
begin
  if Frame=nil then raise Exception.Create('Frame vazio');
  if FFrames.Count>=240 then raise Exception.Create('Limite de capturas');
  if (FFrames.Count>0) and (Frame.StampMS<=Self.Frame(FFrames.Count-1).StampMS) then raise Exception.Create('Timestamp não crescente');
  Segment(Frame);
  if Frame.DistanceMM=0 then raise EScanEmptyFrame.Create('Objeto sem profundidade válida na faixa configurada');
  N:=FFrames.Count; if N=0 then FRefMM:=Frame.DistanceMM; S:=Signature(Frame,FRefMM);
  SetLength(FSigs,N+1); FSigs[N]:=S; FFrames.Add(Frame);
  if N>0 then begin Dist:=SignatureDistance(FSigs[0],S); FMaxChange:=Max(FMaxChange,Dist);
    Elapsed:=(Frame.StampMS-Self.Frame(0).StampMS)/1000;
    if (FCandidate<0) and (N>=12) and (Elapsed>=2) and (FMaxChange>0.15) and
      (Dist<Min(0.25,FMaxChange*0.3)) then FCandidate:=N;
    { o primeiro quadro parecido vem antes da volta completa: segue ate passar do minimo }
    if (FPeriod=0) and (FCandidate>=0) and (N>=BestReturn+Max(4,FCandidate div 15)) then FinishTurn;
  end;
  Result:=FPeriod>0;
end;
function TAIRGBDScan.FrameAngle(Index:Integer):Double;
begin
  if Index<Length(FAngles) then Result:=FAngles[Index]
  else if FPeriod>0 then Result:=FDirection*2*Pi*(Frame(Index).StampMS-Frame(0).StampMS)/1000/FPeriod
  else raise Exception.Create('Rotação ainda não detectada');
end;
procedure TAIRGBDScan.SetMeasuredAngles(const Angles:array of Double);
var I:Integer;
begin if Length(Angles)<>FFrames.Count then raise Exception.Create('Um ângulo por quadro'); SetLength(FAngles,Length(Angles)); for I:=0 to High(Angles) do FAngles[I]:=Angles[I]; end;
procedure TAIRGBDScan.AddLoose(F:TScanFrame);
begin
  if F=nil then raise Exception.Create('Frame vazio');
  if FFrames.Count>=240 then raise Exception.Create('Limite de capturas');
  Segment(F); if F.DistanceMM=0 then raise EScanEmptyFrame.Create('Objeto sem profundidade válida na faixa configurada');
  FFrames.Add(F);
end;
{ o que esta abaixo de FloorY nao e peca }
procedure TAIRGBDScan.SetTable(MinMM,MaxMM:Integer; FloorY:Double);
begin
  FCal.MinMM:=EnsureRange(MinMM,200,1100); FCal.MaxMM:=EnsureRange(MaxMM,FCal.MinMM+1,1200); FFloorY:=FloorY;
end;
procedure TAIRGBDScan.Resegment;
var I:Integer;
begin for I:=FFrames.Count-1 downto 0 do begin Segment(Frame(I)); if Frame(I).DistanceMM=0 then DropFrame(I); end; end;
procedure TAIRGBDScan.DropFrame(Index:Integer);
var I:Integer;
begin
  Frame(Index).Free; FFrames.Delete(Index);
  if Index<Length(FSigs) then begin for I:=Index to High(FSigs)-1 do FSigs[I]:=FSigs[I+1]; SetLength(FSigs,Length(FSigs)-1); end;
  if Index<Length(FAngles) then begin for I:=Index to High(FAngles)-1 do FAngles[I]:=FAngles[I+1]; SetLength(FAngles,Length(FAngles)-1); end;
end;
function TAIRGBDScan.FrameCount:Integer; begin Result:=FFrames.Count; end;
function TAIRGBDScan.Frame(Index:Integer):TScanFrame; begin Result:=TScanFrame(FFrames[Index]); end;
function TAIRGBDScan.PeriodSeconds:Double; begin Result:=FPeriod; end;
function TAIRGBDScan.RPM:Double; begin if FPeriod>0 then Result:=60/FPeriod else Result:=0; end;
procedure TScanMesh.Add(const A,B,C,D:TVec3; const RGB:TRGB; Observed:Boolean);
begin if Count=Length(Faces) then SetLength(Faces,Max(128,Count*2));
  Faces[Count].P[0]:=A; Faces[Count].P[1]:=B; Faces[Count].P[2]:=C; Faces[Count].P[3]:=D;
  Faces[Count].RGB:=RGB; Faces[Count].Observed:=Observed; if not Observed then Inc(UnknownFaces); Inc(Count); end;
function TAIRGBDScan.BuildMesh(VoxelMM:Double):TScanMesh;
var Lo,Hi,P,Q,A,B,C,D:TVec3; F:TScanFrame; I,J,K,X,Y,Z,NX,NY,NZ,Idx,Step,Views,Votes,XX,YY,H,RR,GG,BB,NC,Against,MaxAgainst:Integer;
  S,CosA,SinA,Angle,XC,YC,ZC,Tol:Double; Occ:array of Byte; CS,SS:array of Double; Used:array of Integer;
  RGB:TRGB; Rejected:Boolean;
  function Index(A,B,C:Integer):Integer; begin Result:=(C*NY+B)*NX+A; end;
  function Solid(A,B,C:Integer):Boolean;
  begin Result:=(A>=0) and (A<NX) and (B>=0) and (B<NY) and (C>=0) and (C<NZ);
    if Result then Result:=Occ[Index(A,B,C)]<>0; end;
  function Corner(A,B,C:Integer):TVec3; begin Result:=V3(Lo.X+A*VoxelMM,Lo.Y+B*VoxelMM,Lo.Z+C*VoxelMM); end;
  procedure FaceColor(const Point:TVec3; out Color:TRGB; out Observed:Boolean);
  var V,U,W,Posn:Integer; VX,VY,VZ:Double; FF:TScanFrame;
  begin RR:=0; GG:=0; BB:=0; NC:=0;
    for V:=0 to Views-1 do begin FF:=Self.Frame(Used[V]); VX:=FCal.AxisX+CS[V]*Point.X+SS[V]*Point.Z;
      VY:=FCal.AxisY+Point.Y; VZ:=FCal.AxisZ-SS[V]*Point.X+CS[V]*Point.Z; if VZ<=0 then Continue;
      U:=Round(FCal.CX+FCal.FX*VX/VZ); W:=Round(FCal.CY-FCal.FY*VY/VZ);
      if (U<0) or (U>=FF.Width) or (W<0) or (W>=FF.Height) then Continue;
      Posn:=W*FF.Width+U;
      if (FF.Mask[Posn]<>0) and (Abs(VZ-FF.Depth[Posn])<=Tol*2) and not IsUnknownColor(FF.Color[Posn]) then
      begin Inc(RR,FF.Color[Posn].R); Inc(GG,FF.Color[Posn].G); Inc(BB,FF.Color[Posn].B); Inc(NC); end;
    end;
    Observed:=NC>0; if Observed then begin Color.R:=RR div NC; Color.G:=GG div NC; Color.B:=BB div NC; end
    else begin Color.R:=128; Color.G:=128; Color.B:=128; end;
  end;
  procedure Quad(const A,B,C,D:TVec3);
  var Color:TRGB; Known:Boolean;
  begin FaceColor(V3((A.X+B.X+C.X+D.X)/4,(A.Y+B.Y+C.Y+D.Y)/4,(A.Z+B.Z+C.Z+D.Z)/4),Color,Known);
    Result.Add(A,B,C,D,Color,Known); end;
begin
  if ((FPeriod<=0) and (Length(FAngles)=0)) or (FrameCount<13) then raise Exception.Create('Volta não detectada');
  if IsNan(VoxelMM) or IsInfinite(VoxelMM) or (VoxelMM<2) or (VoxelMM>30) then raise Exception.Create('Voxel deve estar entre 2 e 30 mm');
  Lo:=V3(1e9,1e9,1e9); Hi:=V3(-1e9,-1e9,-1e9); Step:=Max(1,(FrameCount-1) div 48);
  SetLength(Used,0); SetLength(CS,0); SetLength(SS,0);
  I:=0;
  while I<FrameCount-1 do begin F:=Frame(I);
    Angle:=FrameAngle(I);
    J:=Length(Used); SetLength(Used,J+1); SetLength(CS,J+1); SetLength(SS,J+1);
    Used[J]:=I; CS[J]:=Cos(Angle); SS[J]:=Sin(Angle);
    for Y:=0 to F.Height-1 do for X:=0 to F.Width-1 do
      if F.Mask[Y*F.Width+X]<>0 then begin P:=ToObject(FCal,ProjectPoint(FCal,X,Y,F.Depth[Y*F.Width+X]),Angle);
        Lo.X:=Min(Lo.X,P.X); Lo.Y:=Min(Lo.Y,P.Y); Lo.Z:=Min(Lo.Z,P.Z);
        Hi.X:=Max(Hi.X,P.X); Hi.Y:=Max(Hi.Y,P.Y); Hi.Z:=Max(Hi.Z,P.Z); end;
    Inc(I,Step);
  end;
  Views:=Length(Used);
  Lo:=V3(Lo.X-VoxelMM,Lo.Y-VoxelMM,Lo.Z-VoxelMM);
  NX:=Ceil((Hi.X-Lo.X)/VoxelMM)+1; NY:=Ceil((Hi.Y-Lo.Y)/VoxelMM)+1; NZ:=Ceil((Hi.Z-Lo.Z)/VoxelMM)+1;
  if (NX<3) or (NY<3) or (NZ<3) or (Int64(NX)*NY*NZ>1000000) then raise Exception.Create('Grade muito grande: aumente voxel');
  { uma vista com falha nao pode apagar material sozinha }
  MaxAgainst:=Max(1,Views div TOLERATED_VIEWS);
  SetLength(Occ,NX*NY*NZ); Tol:=Max(VoxelMM*1.5,12); H:=0;
  for Z:=1 to NZ-2 do for Y:=1 to NY-2 do for X:=1 to NX-2 do begin
    P:=V3(Lo.X+(X+0.5)*VoxelMM,Lo.Y+(Y+0.5)*VoxelMM,Lo.Z+(Z+0.5)*VoxelMM); Votes:=0; Against:=0; Rejected:=False;
    for I:=0 to Views-1 do begin F:=Frame(Used[I]); XC:=FCal.AxisX+CS[I]*P.X+SS[I]*P.Z; YC:=FCal.AxisY+P.Y; ZC:=FCal.AxisZ-SS[I]*P.X+CS[I]*P.Z;
      if ZC<=0 then begin Rejected:=True; Break; end; XX:=Round(FCal.CX+FCal.FX*XC/ZC); YY:=Round(FCal.CY-FCal.FY*YC/ZC);
      if (XX<0) or (XX>=F.Width) or (YY<0) or (YY>=F.Height) then Continue;
      Idx:=YY*F.Width+XX;
      if F.Depth[Idx]=0 then Continue;
      if (F.Mask[Idx]=0) or (ZC<F.Depth[Idx]-Tol) then begin Inc(Against); if Against>MaxAgainst then begin Rejected:=True; Break; end; Continue; end;
      Inc(Votes);
    end;
    if (not Rejected) and (Votes>=Max(6,Views div 2)) then
    begin Occ[Index(X,Y,Z)]:=1; Inc(H); end;
  end;
  if H=0 then raise Exception.Create('Nenhum voxel consistente; confira eixo/calibracao/rotacao');
  Result:=TScanMesh.Create;
  try
    Result.VolumeMM3:=H*VoxelMM*VoxelMM*VoxelMM; Result.VoxelMM:=VoxelMM;
    for Z:=0 to NZ-1 do for Y:=0 to NY-1 do for X:=0 to NX-1 do if Solid(X,Y,Z) then begin
      if not Solid(X-1,Y,Z) then Quad(Corner(X,Y,Z),Corner(X,Y,Z+1),Corner(X,Y+1,Z+1),Corner(X,Y+1,Z));
      if not Solid(X+1,Y,Z) then Quad(Corner(X+1,Y,Z),Corner(X+1,Y+1,Z),Corner(X+1,Y+1,Z+1),Corner(X+1,Y,Z+1));
      if not Solid(X,Y-1,Z) then Quad(Corner(X,Y,Z),Corner(X+1,Y,Z),Corner(X+1,Y,Z+1),Corner(X,Y,Z+1));
      if not Solid(X,Y+1,Z) then Quad(Corner(X,Y+1,Z),Corner(X,Y+1,Z+1),Corner(X+1,Y+1,Z+1),Corner(X+1,Y+1,Z));
      if not Solid(X,Y,Z-1) then Quad(Corner(X,Y,Z),Corner(X,Y+1,Z),Corner(X+1,Y+1,Z),Corner(X+1,Y,Z));
      if not Solid(X,Y,Z+1) then Quad(Corner(X,Y,Z+1),Corner(X+1,Y,Z+1),Corner(X+1,Y+1,Z+1),Corner(X,Y+1,Z+1));
    end;
  except Result.Free; raise; end;
end;
function Num(V:Double):string;
var FS:TFormatSettings;
begin FS:=DefaultFormatSettings; FS.DecimalSeparator:='.'; Result:=FloatToStrF(V,ffFixed,15,5,FS); end;
function PointStr(P:TVec3):string; begin Result:=Num(P.X)+' '+Num(P.Y)+' '+Num(P.Z); end;
procedure TAIRGBDScan.ExportPoints(const FN:string);
var F:TextFile; I,X,Y,N,J:Integer; R:TScanFrame; P:TVec3; A:Double;
begin if (FPeriod<=0) and (Length(FAngles)=0) then raise Exception.Create('Volta não detectada');
  if FileExists(FN) then raise Exception.Create('Arquivo existente');
  N:=0;
  for I:=0 to FrameCount-2 do begin R:=Frame(I); for Y:=0 to R.Height-1 do for X:=0 to R.Width-1 do if (X mod 3=0) and (Y mod 3=0) and (R.Mask[Y*R.Width+X]<>0) then Inc(N); end;
  AssignFile(F,FN); Rewrite(F);
  try Writeln(F,'ply'); Writeln(F,'format ascii 1.0'); Writeln(F,'comment unidades mm'); Writeln(F,'element vertex ',N);
    Writeln(F,'property float x'); Writeln(F,'property float y'); Writeln(F,'property float z'); Writeln(F,'property uchar red'); Writeln(F,'property uchar green'); Writeln(F,'property uchar blue'); Writeln(F,'end_header');
    for I:=0 to FrameCount-2 do begin R:=Frame(I); A:=FrameAngle(I);
      for Y:=0 to R.Height-1 do for X:=0 to R.Width-1 do begin J:=Y*R.Width+X; if (X mod 3<>0) or (Y mod 3<>0) or (R.Mask[J]=0) then Continue;
        P:=ToObject(FCal,ProjectPoint(FCal,X,Y,R.Depth[J]),A); Writeln(F,PointStr(P),' ',R.Color[J].R,' ',R.Color[J].G,' ',R.Color[J].B); end;
    end;
  finally CloseFile(F); end;
end;
procedure TScanMesh.ExportAll(const Folder:string);
var Big:array of Byte; STL,OBJ,PLY,MTL:TextFile; BMP:TFileStream; I,J,B,Side,Width,Stride,Row,Col,Idx,Size,Zero:Integer; Hdr:array[0..53] of Byte; Line:array of Byte; Q:TScanQuad; U,V:Double; Normal:TVec3;
  procedure Put32(P:Integer; Value:LongWord); begin Move(Value,Hdr[P],4); end;
  procedure Triangle(A,B,C:TVec3);
  begin
    Normal:=V3((B.Y-A.Y)*(C.Z-A.Z)-(B.Z-A.Z)*(C.Y-A.Y),(B.Z-A.Z)*(C.X-A.X)-(B.X-A.X)*(C.Z-A.Z),(B.X-A.X)*(C.Y-A.Y)-(B.Y-A.Y)*(C.X-A.X));
    U:=Sqrt(Sqr(Normal.X)+Sqr(Normal.Y)+Sqr(Normal.Z)); if U>0 then Normal:=V3(Normal.X/U,Normal.Y/U,Normal.Z/U);
    Writeln(STL,' facet normal ',PointStr(Normal)); Writeln(STL,'  outer loop');
    Writeln(STL,'   vertex ',PointStr(A)); Writeln(STL,'   vertex ',PointStr(B)); Writeln(STL,'   vertex ',PointStr(C)); Writeln(STL,'  endloop'); Writeln(STL,' endfacet');
  end;
  function Path(const Name:string):string; begin Result:=IncludeTrailingPathDelimiter(Folder)+Name; if FileExists(Result) then raise Exception.Create('Arquivo existente: '+Result); end;
begin
  if Count=0 then raise Exception.Create('Malha vazia');
  AssignFile(STL,Path('modelo.stl')); AssignFile(OBJ,Path('modelo.obj')); AssignFile(PLY,Path('modelo.ply')); AssignFile(MTL,Path('modelo.mtl'));
  Side:=Ceil(Sqrt(Count)); Width:=Side*2; Stride:=(Width*3+3) and not 3;
  BMP:=TFileStream.Create(Path('textura.bmp'),fmCreate);
  try
    FillChar(Hdr,SizeOf(Hdr),0); Hdr[0]:=Ord('B'); Hdr[1]:=Ord('M'); Put32(2,54+Stride*Width); Put32(10,54); Put32(14,40);
    Put32(18,Width); Put32(22,Width); Hdr[26]:=1; Hdr[28]:=24; Put32(34,Stride*Width); BMP.WriteBuffer(Hdr,54);
    SetLength(Line,Stride);
    for Row:=0 to Width-1 do begin FillChar(Line[0],Stride,0);
      for Col:=0 to Width-1 do begin Idx:=(Row div 2)*Side+(Col div 2); if Idx>=Count then Continue;
        Line[3*Col]:=Faces[Idx].RGB.B; Line[3*Col+1]:=Faces[Idx].RGB.G; Line[3*Col+2]:=Faces[Idx].RGB.R; end;
      BMP.WriteBuffer(Line[0],Stride); end;
  finally BMP.Free; end;
  Rewrite(MTL); try Writeln(MTL,'newmtl scan'); Writeln(MTL,'Kd 1 1 1'); Writeln(MTL,'map_Kd textura.bmp'); finally CloseFile(MTL); end;
  SetLength(Big,1 shl 18); SetTextBuf(STL,Big[0],Length(Big)); Rewrite(STL); try
    Writeln(STL,'solid multiscan3d'); for I:=0 to Count-1 do begin Q:=Faces[I]; Triangle(Q.P[0],Q.P[1],Q.P[2]); Triangle(Q.P[0],Q.P[2],Q.P[3]); end; Writeln(STL,'endsolid multiscan3d');
  finally CloseFile(STL); end;
  SetTextBuf(OBJ,Big[0],Length(Big)); Rewrite(OBJ); try
    Writeln(OBJ,'# unidades mm; textura estimada por face'); Writeln(OBJ,'mtllib modelo.mtl'); Writeln(OBJ,'usemtl scan');
    for I:=0 to Count-1 do for J:=0 to 3 do Writeln(OBJ,'v ',PointStr(Faces[I].P[J]));
    for I:=0 to Count-1 do Writeln(OBJ,'vt ',Num(((I mod Side)*2+1)/Width),' ',Num(((I div Side)*2+1)/Width));
    for I:=0 to Count-1 do begin B:=4*I+1;
      Writeln(OBJ,'f ',B,'/',I+1,' ',B+1,'/',I+1,' ',B+2,'/',I+1); Writeln(OBJ,'f ',B,'/',I+1,' ',B+2,'/',I+1,' ',B+3,'/',I+1); end;
  finally CloseFile(OBJ); end;
  SetTextBuf(PLY,Big[0],Length(Big)); Rewrite(PLY); try
    Writeln(PLY,'ply'); Writeln(PLY,'format ascii 1.0'); Writeln(PLY,'comment unidades mm');
    Writeln(PLY,'element vertex ',Count*4); Writeln(PLY,'property float x'); Writeln(PLY,'property float y'); Writeln(PLY,'property float z');
    Writeln(PLY,'property uchar red'); Writeln(PLY,'property uchar green'); Writeln(PLY,'property uchar blue'); Writeln(PLY,'property uchar color_observed');
    Writeln(PLY,'element face ',Count*2); Writeln(PLY,'property list uchar int vertex_indices'); Writeln(PLY,'end_header');
    for I:=0 to Count-1 do for J:=0 to 3 do Writeln(PLY,PointStr(Faces[I].P[J]),' ',Faces[I].RGB.R,' ',Faces[I].RGB.G,' ',Faces[I].RGB.B,' ',Ord(Faces[I].Observed));
    for I:=0 to Count-1 do begin B:=4*I; Writeln(PLY,'3 ',B,' ',B+1,' ',B+2); Writeln(PLY,'3 ',B,' ',B+2,' ',B+3); end;
  finally CloseFile(PLY); end;
end;
end.