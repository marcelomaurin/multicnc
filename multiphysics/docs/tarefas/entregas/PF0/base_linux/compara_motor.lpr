program compara_motor;
{ Mesma entrada nos modelos repetidos. So mede: nao altera o MultiPhysics. }
{$mode objfpc}{$H+}
uses SysUtils, multiphysics_stepper_physics, multiphysics_motion_models, multiphysics_machine_runtime, multiphysics_cnc_program;
var P:TStepperPhysical; M:TStepperModel; S:TLeadScrewModel; R:TMachineRuntime; A:TAxisRuntime; C:TCNCSetup; Q:TCNCProgramResult; I,N:Integer; Load:Double; First:Double;
begin
  DefaultFormatSettings.DecimalSeparator:='.';
  for N:=0 to 1 do begin
    if N=0 then Load:=0.5 else Load:=0.2;
    writeln('--- carga ',Load:0:2,' N.m; motor 1.2 N.m; v0 100 mm/s; alvo 75 mm/s; 80 passos/mm');
    P:=Default(TStepperPhysical);P.RunningTorque:=1.2;P.HoldingTorque:=1.2;P.LoadTorque:=Load;P.StepsPerMM:=80;
    I:=ExecuteSteps(P,10);writeln('ExecuteSteps(10): feitos=',I,' perdidos=',P.LostSteps);
    M:=Default(TStepperModel);M.StepsPerRev:=200;M.Microsteps:=4;M.MaxTorque:=1.2;for I:=1 to 10 do StepperPulse(M,1);
    S.PitchMM:=10;S.Efficiency:=1;writeln(Format('StepperPulse x10: angulo=%.7f rad, %.4f mm (nao usa carga)',[M.Angle,ScrewLinearPosition(S,M.Angle)]));
    R:=TMachineRuntime.Create;try
      A:=R.AddAxis('X',0,300,80,1.2);A.NoLoadSpeed:=100;A.Accel:=1000;A.Motor.LoadTorque:=Load;R.Start;R.CommandAxis('X',50,75);First:=-1;
      for I:=1 to 5000 do begin R.Step;if(First<0)and(A.State.LostSteps>0)then First:=R.Time;end;
      writeln(Format('TMachineRuntime 50 mm: t=%.3f s dt=%.4f pos=%.3f perdidos=%d primeira perda=%.4f s parada="%s"',[R.Time,R.Dt,A.State.PositionMM,A.State.LostSteps,First,R.TripReason]));
    finally R.Free;end;
    C:=DefaultCNCSetup;with C.Axes[0]do begin MinMM:=0;MaxMM:=300;MaxSpeed:=6000;Accel:=1000;Torque:=1.2;NoLoadSpeed:=6000;LoadTorque:=Load;AccelTorque:=0;end;C.Offset[0]:=0;
    Q:=RunCNCProgram('G21'#10'G90'#10'G1 X50 F4500'#10,C);
    writeln(Format('RunCNCProgram 50 mm: x final=%.3f t=%.3f s erros=%d',[Q.Points[High(Q.Points)].X,Q.TotalTime,Q.Errors]));
    for I:=0 to High(Q.Issues)do writeln('  linha ',Q.Issues[I].Line,': ',Q.Issues[I].Text);
  end;
end.
