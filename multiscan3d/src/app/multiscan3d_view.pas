unit multiscan3d_view;
{ Modelo em 3D sem placa de video: arrastar gira, roda do mouse aproxima, botao
  direito arrasta a vista e dois cliques voltam ao comeco. }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,Math,Controls,Graphics,LCLType,GraphType;
type
  TPoint3f=record X,Y,Z:Single; end;
  TMeshView=class(TCustomControl)
  private
    FV:array of TPoint3f; FC:array of LongWord; FF:array of array[0..2] of Integer;
    FBuffer:TBitmap; FDepth:array of Single;
    FCenter:TPoint3f; FSize:Double;
    FYaw,FPitch,FZoom,FPanX,FPanY:Double; FDrag,FPan:Boolean; FX,FY:Integer;
    procedure Render;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(B:TMouseButton; S:TShiftState; X,Y:Integer); override;
    procedure MouseMove(S:TShiftState; X,Y:Integer); override;
    procedure MouseUp(B:TMouseButton; S:TShiftState; X,Y:Integer); override;
    function DoMouseWheel(S:TShiftState; Delta:Integer; P:TPoint):Boolean; override;
    procedure DblClick; override;
    procedure EraseBackground(DC:HDC); override;
  public
    constructor Create(AOwner:TComponent); override;
    destructor Destroy; override;
    procedure LoadPLY(const FileName:string);
    procedure ResetView;
    procedure Rotate(DYaw,DPitch:Double);
    function Triangles:Integer;
    function SizeMM:TPoint3f;
    property Buffer:TBitmap read FBuffer;
  end;
implementation
constructor TMeshView.Create(AOwner:TComponent);
begin inherited Create(AOwner); FBuffer:=TBitmap.Create; FBuffer.PixelFormat:=pf32bit; ResetView; end;
destructor TMeshView.Destroy; begin FBuffer.Free; inherited Destroy; end;
procedure TMeshView.EraseBackground(DC:HDC); begin end;
function TMeshView.Triangles:Integer; begin Result:=Length(FF); end;
procedure TMeshView.ResetView;
begin FYaw:=DegToRad(35); FPitch:=DegToRad(25); FZoom:=1; FPanX:=0; FPanY:=0; if FBuffer<>nil then begin Render; Invalidate; end; end;
procedure TMeshView.Rotate(DYaw,DPitch:Double);
begin FYaw:=FYaw+DYaw; FPitch:=EnsureRange(FPitch+DPitch,-Pi/2,Pi/2); Render; Invalidate; end;
function TMeshView.SizeMM:TPoint3f;
var I:Integer; A,B:TPoint3f;
begin A.X:=1e9; A.Y:=1e9; A.Z:=1e9; B.X:=-1e9; B.Y:=-1e9; B.Z:=-1e9;
  for I:=0 to High(FV) do begin A.X:=Min(A.X,FV[I].X); A.Y:=Min(A.Y,FV[I].Y); A.Z:=Min(A.Z,FV[I].Z); B.X:=Max(B.X,FV[I].X); B.Y:=Max(B.Y,FV[I].Y); B.Z:=Max(B.Z,FV[I].Z); end;
  Result.X:=B.X-A.X; Result.Y:=B.Y-A.Y; Result.Z:=B.Z-A.Z; FCenter.X:=(A.X+B.X)/2; FCenter.Y:=(A.Y+B.Y)/2; FCenter.Z:=(A.Z+B.Z)/2; end;
procedure TMeshView.LoadPLY(const FileName:string);
var S:TMemoryStream; P,E:PChar; NV,NF,I,K:Integer; L:string; D:TPoint3f; Last:Char;
  function Line:string;
  var A:PChar; begin A:=P; while (P<E) and not (P^ in [#10,#13]) do Inc(P); SetString(Result,A,P-A); while (P<E) and (P^ in [#10,#13]) do Inc(P); end;
  function Num:Double;
  var Neg:Boolean; F:Double;
  begin while (P<E) and (P^<=' ') do Inc(P); Neg:=(P<E) and (P^='-'); if Neg then Inc(P); Result:=0;
    if (P>=E) or not (P^ in ['0'..'9']) then raise Exception.Create('Modelo ilegível');
    while (P<E) and (P^ in ['0'..'9']) do begin Result:=Result*10+Ord(P^)-48; Inc(P); end;
    if (P<E) and (P^='.') then begin Inc(P); F:=0.1; while (P<E) and (P^ in ['0'..'9']) do begin Result:=Result+F*(Ord(P^)-48); F:=F/10; Inc(P); end; end; if Neg then Result:=-Result; end;
begin
  FV:=nil; FC:=nil; FF:=nil; S:=TMemoryStream.Create;
  try
    S.LoadFromFile(FileName); if S.Size<10 then raise Exception.Create('Modelo vazio'); P:=S.Memory; E:=P+S.Size-1; Last:=E^; if Last>' ' then raise Exception.Create('Modelo incompleto');
    NV:=0; NF:=0; if Line<>'ply' then raise Exception.Create('Modelo ilegível');
    repeat L:=Line; if Copy(L,1,15)='element vertex ' then NV:=StrToInt(Copy(L,16,20)); if Copy(L,1,13)='element face ' then NF:=StrToInt(Copy(L,14,20)); until (L='end_header') or (P>=E);
    if (NV<3) or (NF<1) or (NV>20000000) or (NF>20000000) then raise Exception.Create('Modelo sem triângulos');
    SetLength(FV,NV); SetLength(FC,NV); SetLength(FF,NF);
    for I:=0 to NV-1 do begin FV[I].X:=Num; FV[I].Y:=Num; FV[I].Z:=Num; FC[I]:=Round(Num) shl 16; FC[I]:=FC[I] or (LongWord(Round(Num)) shl 8); FC[I]:=FC[I] or LongWord(Round(Num)); Num; end;
    for I:=0 to NF-1 do begin if Round(Num)<>3 then raise Exception.Create('Modelo ilegível'); for K:=0 to 2 do begin FF[I][K]:=Round(Num); if (FF[I][K]<0) or (FF[I][K]>=NV) then raise Exception.Create('Modelo ilegível'); end; end;
  finally S.Free; end;
  D:=SizeMM; FSize:=Sqrt(Sqr(D.X)+Sqr(D.Y)+Sqr(D.Z)); ResetView;
end;
procedure TMeshView.Render;
var W,H,I,K,X,Y,X0,X1,Y0,Y1:Integer; SX,CX,SY,CY,Sc,A,B,L,Z,U,V,DN,NX,NY,NZ:Double; T:array of TPoint3f; P:array[0..2] of TPoint3f; Row:PLongWord; Rows:array of PByte; C,Bg:LongWord; Col:TColor;
begin
  W:=Max(1,ClientWidth); H:=Max(1,ClientHeight); FBuffer.SetSize(W,H); SetLength(FDepth,W*H); for I:=0 to High(FDepth) do FDepth[I]:=-1e30;
  Col:=ColorToRGB(Color); Bg:=$FF000000 or (LongWord(Red(Col)) shl 16) or (LongWord(Green(Col)) shl 8) or Blue(Col);
  FBuffer.BeginUpdate; try
    SetLength(Rows,H); for Y:=0 to H-1 do begin Rows[Y]:=FBuffer.RawImage.GetLineStart(Y); Row:=PLongWord(Rows[Y]); for X:=0 to W-1 do Row[X]:=Bg; end;
    if (Length(FF)>0) and (FSize>0) then begin
      SX:=Sin(FYaw); CX:=Cos(FYaw); SY:=Sin(FPitch); CY:=Cos(FPitch); Sc:=0.92*Min(W,H)/FSize*FZoom; SetLength(T,Length(FV));
      { X do modelo cresce para a esquerda do sensor: visto de frente, vai para a esquerda da tela }
      for I:=0 to High(FV) do begin NX:=FV[I].X-FCenter.X; NY:=FV[I].Y-FCenter.Y; NZ:=FV[I].Z-FCenter.Z; A:=CX*NX+SX*NZ; B:=-SX*NX+CX*NZ;
        T[I].X:=W/2+FPanX-A*Sc; T[I].Y:=H/2+FPanY-(CY*NY+SY*B)*Sc; T[I].Z:=(SY*NY-CY*B)*Sc; end;
      for I:=0 to High(FF) do begin
        for K:=0 to 2 do P[K]:=T[FF[I][K]];
        NX:=(P[1].Y-P[0].Y)*(P[2].Z-P[0].Z)-(P[1].Z-P[0].Z)*(P[2].Y-P[0].Y); NY:=(P[1].Z-P[0].Z)*(P[2].X-P[0].X)-(P[1].X-P[0].X)*(P[2].Z-P[0].Z); NZ:=(P[1].X-P[0].X)*(P[2].Y-P[0].Y)-(P[1].Y-P[0].Y)*(P[2].X-P[0].X);
        if Abs(NZ)<1e-9 then Continue; DN:=Sqrt(NX*NX+NY*NY+NZ*NZ); L:=0.35+0.65*Abs(0.3*NX+0.85*NZ)/DN; if L>1 then L:=1;
        C:=FC[FF[I][0]]; C:=$FF000000 or (LongWord(Round(((C shr 16) and 255)*L)) shl 16) or (LongWord(Round(((C shr 8) and 255)*L)) shl 8) or LongWord(Round((C and 255)*L));
        Y0:=Max(0,Floor(Min(P[0].Y,Min(P[1].Y,P[2].Y)))); Y1:=Min(H-1,Ceil(Max(P[0].Y,Max(P[1].Y,P[2].Y)))); X0:=Max(0,Floor(Min(P[0].X,Min(P[1].X,P[2].X)))); X1:=Min(W-1,Ceil(Max(P[0].X,Max(P[1].X,P[2].X))));
        for Y:=Y0 to Y1 do begin Row:=PLongWord(Rows[Y]); for X:=X0 to X1 do begin
            U:=((X-P[0].X)*(P[2].Y-P[0].Y)-(Y-P[0].Y)*(P[2].X-P[0].X))/NZ; V:=((P[1].X-P[0].X)*(Y-P[0].Y)-(P[1].Y-P[0].Y)*(X-P[0].X))/NZ;
            if (U<-0.001) or (V<-0.001) or (U+V>1.001) then Continue; Z:=P[0].Z+U*(P[1].Z-P[0].Z)+V*(P[2].Z-P[0].Z);
            if Z>FDepth[Y*W+X] then begin FDepth[Y*W+X]:=Z; Row[X]:=C; end; end; end;
      end; end;
  finally FBuffer.EndUpdate; end;
end;
procedure TMeshView.Paint; begin if (FBuffer.Width<>ClientWidth) or (FBuffer.Height<>ClientHeight) then Render; Canvas.Draw(0,0,FBuffer); end;
procedure TMeshView.Resize; begin inherited Resize; Invalidate; end;
procedure TMeshView.MouseDown(B:TMouseButton; S:TShiftState; X,Y:Integer); begin inherited; FDrag:=True; FPan:=B<>mbLeft; FX:=X; FY:=Y; end;
procedure TMeshView.MouseUp(B:TMouseButton; S:TShiftState; X,Y:Integer); begin inherited; FDrag:=False; end;
procedure TMeshView.MouseMove(S:TShiftState; X,Y:Integer);
begin inherited; if not FDrag then Exit; if FPan then begin FPanX:=FPanX+X-FX; FPanY:=FPanY+Y-FY; Render; Invalidate; end else Rotate((X-FX)*0.01,(Y-FY)*0.01); FX:=X; FY:=Y; end;
function TMeshView.DoMouseWheel(S:TShiftState; Delta:Integer; P:TPoint):Boolean;
begin FZoom:=EnsureRange(FZoom*Power(1.0015,Delta),0.2,20); Render; Invalidate; Result:=True; end;
procedure TMeshView.DblClick; begin inherited; ResetView; end;
end.
