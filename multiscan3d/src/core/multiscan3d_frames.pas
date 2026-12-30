unit multiscan3d_frames;
{ Media de varios quadros com a mesa parada: baixa o ruido e descarta o ponto que
  fica pulando, como os da borda da peca. }
{$mode objfpc}{$H+}
interface
uses SysUtils, Math, airgbdscan;
type
  TFrameMean = class
  private
    FCount,FW,FH:Integer;
    FStamp:QWord;
    FSum,FSq:array of Int64;
    FN,FNC:array of Integer;
    FColor:array of array[0..2] of Integer;
  public
    procedure Clear;
    procedure Add(F:TScanFrame);          { nao fica com o quadro }
    function Mean:TScanFrame;
    property Count:Integer read FCount;
  end;
implementation
const MAX_JITTER = 12.0; { mm }
procedure TFrameMean.Clear;
begin FCount:=0; end;
procedure TFrameMean.Add(F:TScanFrame);
var I:Integer;
begin
  if FCount=0 then begin FW:=F.Width; FH:=F.Height; FStamp:=F.StampMS;
    FSum:=nil; FSq:=nil; FN:=nil; FNC:=nil; FColor:=nil;
    SetLength(FSum,FW*FH); SetLength(FSq,FW*FH); SetLength(FN,FW*FH); SetLength(FNC,FW*FH); SetLength(FColor,FW*FH); end
  else if (F.Width<>FW) or (F.Height<>FH) then raise Exception.Create('Quadros de tamanhos diferentes');
  Inc(FCount);
  for I:=0 to High(FSum) do begin
    if F.Depth[I]>0 then begin Inc(FSum[I],F.Depth[I]); Inc(FSq[I],Int64(F.Depth[I])*F.Depth[I]); Inc(FN[I]); end;
    if not IsUnknownColor(F.Color[I]) then begin Inc(FColor[I][0],F.Color[I].R); Inc(FColor[I][1],F.Color[I].G); Inc(FColor[I][2],F.Color[I].B); Inc(FNC[I]); end; end;
end;
function TFrameMean.Mean:TScanFrame;
var I:Integer; M:Double;
begin
  if FCount=0 then raise Exception.Create('Nenhum quadro para somar');
  Result:=TScanFrame.Create(FW,FH); Result.StampMS:=FStamp;
  for I:=0 to High(FSum) do begin
    if FN[I]*2>FCount then begin M:=FSum[I]/FN[I]; if FSq[I]/FN[I]-M*M<=Sqr(MAX_JITTER) then Result.Depth[I]:=Round(M); end;
    if FNC[I]>0 then begin Result.Color[I].R:=FColor[I][0] div FNC[I]; Result.Color[I].G:=FColor[I][1] div FNC[I]; Result.Color[I].B:=FColor[I][2] div FNC[I]; end; end;
end;
end.
