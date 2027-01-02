unit multisuite_print_audit;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Math;
{ Static checks do not establish actual temperature or homing success;
  the firmware must acknowledge G28/M109 and retain its protections. }
function AuditPrintProgram(Lines:TStrings; MaxHotend,MaxBed:Double; out Reason:string):Boolean;
implementation
function AuditPrintProgram(Lines:TStrings; MaxHotend,MaxBed:Double; out Reason:string):Boolean;
const
  MIN_EXTRUDE_TEMP = 150.0;
var I,J,K:Integer; U,Token:string; Letter,CurKind:Char; FS:TFormatSettings;
    V:array['A'..'Z'] of Double;
    HasNum,Present:array['A'..'Z'] of Boolean;
    CurVal,Val:Double;
    HomedX,HomedY,HomedZ,Metric,RelativeE,Heated:Boolean;
    EPos,Delta,Target:Double;
  function Fail(const Msg:string):Boolean;
  begin Reason:=Format('Linha %d: %s',[I+1,Msg]);Result:=False;end;

  procedure ResetCmd;
  begin
    CurKind:=#0; CurVal:=0;
    FillChar(HasNum,SizeOf(HasNum),0);
    FillChar(Present,SizeOf(Present),0);
    FillChar(V,SizeOf(V),0);
  end;

  function CheckTemp(Cmd:Integer; TVal:Double):Boolean;
  begin
    if (TVal<0) or ((Cmd in [104,109]) and (TVal>MaxHotend)) or
       ((Cmd in [140,190]) and (TVal>MaxBed)) then
      Exit(Fail('Temperatura excede o perfil da maquina'));
    Result:=True;
  end;

  function AuditCmd:Boolean;
  var Cmd:Integer;
  begin
    Result:=True;
    if CurKind=#0 then Exit;
    if HasNum['F'] and (V['F']<=0) then Exit(Fail('Avanco deve ser positivo'));
    if CurKind='G' then begin
      if (CurVal<0) or (CurVal>10000) then Exit(Fail('Comando G invalido'));
      Cmd:=Trunc(CurVal);
      if CurVal<>Cmd then Exit(True);
      case Cmd of
        20: Metric:=False;
        21: Metric:=True;
        28: begin
          { G28 O (opcional) nao pode marcar eixos nao referenciados como homed. }
          if not Present['O'] then begin
            if not (Present['X'] or Present['Y'] or Present['Z']) then begin
              HomedX:=True; HomedY:=True; HomedZ:=True;
            end else begin
              if Present['X'] then HomedX:=True;
              if Present['Y'] then HomedY:=True;
              if Present['Z'] then HomedZ:=True;
            end;
          end;
        end;
        90: RelativeE:=False;
        91: RelativeE:=True;
        92: if HasNum['E'] then EPos:=V['E'];
        0..3: if HasNum['E'] then begin
          if RelativeE then Delta:=V['E'] else Delta:=V['E']-EPos;
          if RelativeE then EPos:=EPos+Delta else EPos:=V['E'];
          if Delta>0 then begin
            if not Metric then Exit(Fail('Extrusao em polegadas nao suportada'));
            if not (HomedX and HomedY and HomedZ) then Exit(Fail('Extrusao exige G28 completo no arquivo'));
            if not Heated then Exit(Fail('Extrusao exige espera M109 com alvo positivo'));
          end;
        end;
      end;
    end else if CurKind='M' then begin
      if (CurVal<0) or (CurVal>10000) then Exit(Fail('Comando M invalido'));
      Cmd:=Trunc(CurVal);
      if CurVal<>Cmd then Exit(Fail('Comando M fracionario invalido'));
      case Cmd of
        18,84: begin HomedX:=False; HomedY:=False; HomedZ:=False; end;
        82: RelativeE:=False;
        83: RelativeE:=True;
        200: if not HasNum['D'] or (V['D']<>0) then Exit(Fail('Extrusao volumetrica exige conversao antes da execucao'));
        220,221: if not HasNum['S'] or (V['S']<>100) then Exit(Fail('Override deve ser 100% no programa auditado'));
        302: Exit(Fail('Alteracao da protecao de extrusao a frio exige revisao do arquivo'));
        104,109,140,190: begin
          if HasNum['S'] and not CheckTemp(Cmd, V['S']) then Exit(False);
          if HasNum['R'] and not CheckTemp(Cmd, V['R']) then Exit(False);
          if HasNum['S'] then Target:=V['S'] else if HasNum['R'] then Target:=V['R'] else Exit(True);
          if Cmd=109 then Heated:=Target>=MIN_EXTRUDE_TEMP;
          if (Cmd=104) and (Target<MIN_EXTRUDE_TEMP) then Heated:=False;
        end;
      end;
    end;
  end;

  function ParamNeedsNumber(Kind:Char; CodeVal:Double; P:Char):Boolean;
  var CInt:Integer;
  begin
    Result:=False;
    if (Kind=#0) or (CodeVal<0) or (CodeVal>10000) then Exit;
    CInt:=Trunc(CodeVal);
    if CodeVal<>CInt then Exit;
    if Kind='G' then
      Result:=((CInt=0) or (CInt=1) or (CInt=2) or (CInt=3) or (CInt=92)) and (P in ['X','Y','Z','E','F'])
    else if Kind='M' then
      Result:=(((CInt=104) or (CInt=109) or (CInt=140) or (CInt=190)) and (P in ['S','R','T'])) or
              ((CInt=200) and (P='D')) or
              (((CInt=220) or (CInt=221)) and (P='S'));
  end;

begin
  Result:=False;Reason:='';HomedX:=False;HomedY:=False;HomedZ:=False;Metric:=True;RelativeE:=False;Heated:=False;EPos:=0;
  FS:=DefaultFormatSettings;FS.DecimalSeparator:='.';FS.ThousandSeparator:=#0;
  for I:=0 to Lines.Count-1 do begin
    U:=UpperCase(Trim(Lines[I]));
    J:=Pos(';',U);if J>0 then Delete(U,J,MaxInt);
    repeat
      J:=Pos('(',U);if J=0 then Break;
      K:=J;while (K<=Length(U)) and (U[K]<>')') do Inc(K);Delete(U,J,K-J+1);
    until False;
    { Remove checksum *NN no fim da linha }
    J:=Pos('*',U);if J>0 then Delete(U,J,MaxInt);
    U:=Trim(U);
    if U='' then Continue;
    { Remove numeracao de linha opcional N<digitos> no inicio }
    if (U[1]='N') and (Length(U)>=2) and (U[2] in ['0'..'9',' ',#9]) then begin
      J:=2; while (J<=Length(U)) and (U[J] in [' ',#9]) do Inc(J);
      K:=J; while (J<=Length(U)) and (U[J] in ['0'..'9']) do Inc(J);
      if J>K then begin Delete(U,1,J-1); U:=Trim(U); end;
    end;
    if U='' then Continue;
    { Macros are checked by the selected firmware compatibility layer. }
    if not (U[1] in ['G','M']) then Continue;
    ResetCmd;
    J:=1;
    while J<=Length(U) do begin
      if U[J] in [' ',#9] then begin Inc(J); Continue; end;
      Letter:=U[J]; Inc(J);
      if not (Letter in ['A'..'Z']) then Continue;
      while (J<=Length(U)) and (U[J] in [' ',#9]) do Inc(J);
      K:=J; while (J<=Length(U)) and (U[J] in ['0'..'9','+','-','.']) do Inc(J);
      Token:=Copy(U,K,J-K);
      if Letter in ['G','M'] then begin
        if CurKind<>#0 then begin
          if not AuditCmd then Exit(False);
          ResetCmd;
        end;
        if (Token='') or not TryStrToFloat(Token,Val,FS) or IsNan(Val) or IsInfinite(Val) then
          Exit(Fail('Parametro numerico ausente ou invalido'));
        CurKind:=Letter; CurVal:=Val;
        { M117/M118 carregam texto livre no restante da linha }
        if (CurKind='M') and ((CurVal=117) or (CurVal=118)) then Break;
        Continue;
      end;
      Present[Letter]:=True;
      if Token='' then begin
        if ParamNeedsNumber(CurKind, CurVal, Letter) then
          Exit(Fail('Parametro numerico ausente ou invalido'));
        Continue;
      end;
      if not TryStrToFloat(Token,Val,FS) or IsNan(Val) or IsInfinite(Val) then
        Exit(Fail('Parametro numerico invalido'));
      V[Letter]:=Val; HasNum[Letter]:=True;
    end;
    if not AuditCmd then Exit(False);
  end;
  Result:=True;
end;
end.
