program test_multiscan_autocal;
{$mode objfpc}{$H+}
uses SysUtils,Math,airgbdscan,multiscan3d_autocal;
var E:TAxisEvidenceArray; C:TScanCalibration; D,Dir,I,N:Integer; A,Co,Si,R:Double;
procedure Check(B:Boolean;const S:string);
begin Inc(N); if not B then begin Writeln('FAIL ',S); Halt(1); end; Writeln('OK ',S); end;
begin
  C:=Default(TScanCalibration); C.MinMM:=800; C.MaxMM:=1000; SetLength(E,24);
  for D:=-1 to 1 do begin if D=0 then Continue;
    for I:=0 to High(E) do begin A:=0.5+0.02*(I mod 6); E[I].Angle:=A;
      E[I].A:=V3(15+30*Cos(I*0.31),I mod 5,910+30*Sin(I*0.31));
      Co:=Cos(D*A); Si:=Sin(D*A);
      E[I].B:=V3(15+Co*(E[I].A.X-15)+Si*(E[I].A.Z-910),E[I].A.Y,910-Si*(E[I].A.X-15)+Co*(E[I].A.Z-910));
    end;
    Check(FitAxis(E,C,Dir,R),'detecta eixo e direcao'); Check((Dir=D) and (Abs(C.AxisX-15)<0.001) and (Abs(C.AxisZ-910)<0.001),'centro e sentido corretos');
  end;
  for I:=0 to High(E) do E[I].B:=E[I].A;
  Check(not FitAxis(E,C,Dir,R),'rejeita movimento ambiguo');
  SetLength(E,1); Check(not FitAxis(E,C,Dir,R),'rejeita pouca evidencia'); Writeln('PASS MultiScan3D automatico: ',N);
end.
