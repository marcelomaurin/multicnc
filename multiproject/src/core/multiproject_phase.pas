unit multiproject_phase;

{ Fases do projeto assistido, num lugar so: Entender, Documentar, Aprovar,
  Produzir e Pronto. A fase que o projeto pulou nunca aparece como
  feita. Sem tela. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, aiapprovallog, multiproject_types, multiproject_document, multiproject_lang;

type
  TPJPhase = (phUnderstand, phDocument, phApprove, phProduce, phReady);
  TPJPhaseState = (psFuture, psCurrent, psWaiting, psDone, psMissing);

  TPJPhaseInfo = record
    State: TPJPhaseState;
    Hint: string;            // o resultado da fase, ou o que falta para chegar nela
  end;

function PhaseCaption(P: TPJPhase): string;
{ o projeto ja esta entendido: pode produzir }
function PJUnderstood(P: TPJProject): Boolean;
function PJPhase(P: TPJProject): TPJPhase;
function PJPhaseInfo(P: TPJProject; APhase: TPJPhase): TPJPhaseInfo;

implementation

function PhaseCaption(P: TPJPhase): string;
begin
  case P of
    phUnderstand: Result := PJT('Entender');
    phDocument: Result := PJT('Documentar');
    phApprove: Result := PJT('Aprovar');
    phProduce: Result := PJT('Produzir');
    else Result := PJT('Pronto');
  end;
end;

function PJUnderstood(P: TPJProject): Boolean;
begin
  Result := (Trim(P.ObjectiveShort) <> '') and (P.SurveyLock = '') and (P.FeasibilityLock = '');
end;

{ tarefas de trabalho ainda abertas; ATotal conta todas }
function OpenTasks(P: TPJProject; out ATotal: Integer): Integer;
var I: Integer;
begin
  Result := 0; ATotal := 0;
  for I := 0 to P.Count - 1 do
  begin
    if (P[I].Kind = tkSummary) or (P[I].State in [tsCancelled, tsSuggested]) then Continue;
    Inc(ATotal);
    if P[I].State <> tsDone then Inc(Result);
  end;
end;

function PJPhase(P: TPJProject): TPJPhase;
var Total, Open: Integer;
begin
  if not PJUnderstood(P) then Exit(phUnderstand);
  if P.DocumentLock <> '' then Exit(phDocument);
  if P.ApprovalLock <> '' then Exit(phApprove);
  Open := OpenTasks(P, Total);
  if Total = 0 then Exit(phProduce);
  if (Open = 0) and (P.DecisionLock = '') then Exit(phReady);
  Result := phProduce;
end;

function PJPhaseInfo(P: TPJProject; APhase: TPJPhase): TPJPhaseInfo;
var Current: TPJPhase; Total, Open: Integer;
begin
  Current := PJPhase(P);
  Open := OpenTasks(P, Total);
  Result.Hint := '';
  if APhase = Current then Result.State := psCurrent
  else if APhase < Current then Result.State := psDone
  else Result.State := psFuture;
  case APhase of
    phUnderstand:
      if Result.State = psDone then Result.Hint := PJT('O escopo foi avaliado e aceito.')
      else Result.Hint := PJT('Falta fechar o que o projeto precisa fazer e aceitar o escopo.');
    phDocument:
      if Result.State = psFuture then Result.Hint := PJT('Só começa com o projeto entendido.')
      else if Result.State = psCurrent then Result.Hint := P.DocumentLock
      { projeto que ja produzia antes de existir a documentacao }
      else if P.Docs.Count = 0 then begin Result.State := psMissing; Result.Hint := PJT('Este projeto começou sem documentação.'); end
      else Result.Hint := Format(PJT('Versão %d confirmada por %s.'), [P.Docs[P.Docs.Last].Number, P.Docs[P.Docs.Last].ConfirmedBy]);
    phApprove:
      begin
        if Result.State = psFuture then Result.Hint := PJT('Só começa com a documentação confirmada.')
        else if Result.State = psCurrent then
        begin
          Result.Hint := P.ApprovalLock;
          { a vez e de outra pessoa }
          if P.ApprovalStatus.State = aasWaiting then Result.State := psWaiting;
        end
        else if P.Docs.Count = 0 then begin Result.State := psMissing; Result.Hint := PJT('Este projeto começou sem documentação.'); end
        else Result.Hint := P.ApprovalText;
      end;
    phProduce:
      if (Result.State = psFuture) and (Current = phApprove) then Result.Hint := P.ApprovalLock
      else if Result.State = psFuture then Result.Hint := PJT('Só começa com a documentação confirmada.')
      else if Total = 0 then Result.Hint := PJT('O projeto está documentado. Falta criar as tarefas.')
      else if (Result.State = psCurrent) and (P.DecisionLock <> '') then
      begin Result.State := psWaiting; Result.Hint := P.DecisionLock; end
      else Result.Hint := Format(PJT('%d de %d tarefas concluídas.'), [Total - Open, Total]);
    phReady:
      if Result.State = psCurrent then Result.Hint := PJT('Todas as tarefas estão concluídas.')
      else if Total = 0 then Result.Hint := PJT('Falta criar e concluir as tarefas.')
      else Result.Hint := Format(PJT('%d de %d tarefas concluídas.'), [Total - Open, Total]);
  end;
end;

end.
