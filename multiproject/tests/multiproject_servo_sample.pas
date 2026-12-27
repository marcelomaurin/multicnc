unit multiproject_servo_sample;

{ O caso das telas 4 e 5 da MA10: braco para tampinhas, o servo comprado e 2 mm
  mais largo que o do catalogo. Nove atividades, tres atingidas. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, aireviewcycle, aiprojectduration, aitaskgraph, multiproject_types, multiproject_document;

{ parado na duvida D-0001, com T-0001 e T-0002 prontas e T-0003 impressa }
procedure BuildServoArm(P: TPJProject);
{ responde a duvida: abre a revisao B }
procedure AnswerServo(P: TPJProject);
{ a proposta certa para cada uma }
function ServoProposal(P: TPJProject; const AId: string): TAIReviewItem;
{ as nove de uma vez, como o analista faria }
procedure ProposeServo(P: TPJProject);

implementation

procedure BuildServoArm(P: TPJProject);
var Err, Q: string; T: TPJTask;

  procedure Add(const AId: string; AKind: TPJTaskKind; const AName, ADur, AAfter: string; ACost: Double; AState: TPJTaskState);
  begin
    T := P.AddTask('', AKind, AName, AName);
    if T.Id <> AId then raise Exception.Create('ID ' + T.Id);
    if not P.SetDurationText(AId, ADur, Err) then raise Exception.Create(Err);
    if (AAfter <> '') and not P.SetPredecessorsText(AId, AAfter, Err) then raise Exception.Create(Err);
    P.FindTask(AId).FixedCost := ACost; P.FindTask(AId).State := AState;
  end;

begin
  P.Clear;
  P.Name := 'Braço para tampinhas'; P.Author := 'Marcelo'; P.Revision := 'A';
  P.ObjectiveShort := 'Braço que pega uma tampinha e põe numa caixa';
  P.StartDate := EncodeDate(2029, 1, 10) + EncodeTime(8, 0, 0, 0);
  Add('T-0001', tkPart, 'Base', '6h', '', 18, tsDone);
  T.AddTechItem('Diâmetro', '90', 'mm');
  Add('T-0002', tkPart, 'Braço', '4h', 'T-0001', 11, tsDone);
  T.AddTechItem('Alojamento', '12,4', 'mm'); T.AddTechItem('Comprimento', '120', 'mm');
  Add('T-0003', tkPart, 'Antebraço', '4h', 'T-0002', 9, tsReview);
  T.AddTechItem('Largura', '18', 'mm'); T.AddCriterion('CA-01', 'O servo entra sem forçar');
  T.FuncSpec[0].State := csPassed; T.FuncSpec[0].Evidence := 'medido';
  T.Artifact.Path := 'pecas/antebraco.mcad'; T.Artifact.Hash := 'aaaa'; T.Artifact.Status := 'valid';
  Add('T-0004', tkPart, 'Garra', '3h', 'T-0003', 7, tsPlanned);
  T.AddTechItem('Encaixe', '18,2', 'mm');
  Add('T-0005', tkAssembly, 'Montagem', '4h', 'T-0004', 0, tsPlanned);
  Add('T-0006', tkValidation, 'Simulação', '4h', 'T-0005', 0, tsPlanned);
  Add('T-0007', tkPurchase, 'Compra dos servos', '1h', '', 180, tsDone);
  Add('T-0008', tkElectronics, 'Placa de controle', '6h', 'T-0007', 62, tsPlanned);
  Add('T-0009', tkGeneral, 'Teste com as tampinhas', '4h', 'T-0006;T-0008', 25, tsPlanned);
  P.Mode := pmAssisted;
  Q := P.AddDecision('O servo comprado é 2 mm mais largo que o do catálogo. O que muda?', 'MultiCAD', 'T-0003', Err);
  if Q <> 'D-0001' then raise Exception.Create('duvida ' + Q + Err);
  P.ClearHistory;
end;

procedure AnswerServo(P: TPJProject);
var Err: string;
begin
  if not P.ResolveDecision('D-0001', 'Usar o servo comprado e alargar as peças', '', 'Marcelo', Err) then raise Exception.Create(Err);
end;

function ServoProposal(P: TPJProject; const AId: string): TAIReviewItem;
begin
  Result := Default(TAIReviewItem); Result.Ref := AId; Result.By := 'analista';
  case AId of
    'T-0002':
      begin
        Result.Impact := ariAdjust; Result.Note := 'O servo entra neste alojamento.';
        SetLength(Result.Changes, 2);
        Result.Changes[0] := AIReviewChange('spec', 'Alojamento', '12,4', '14,4', 'mm');
        Result.Changes[1] := AIReviewChange('duration', '', P.FormatDur(P.FindTask(AId).Duration), '5h');
      end;
    'T-0003':
      begin
        Result.Impact := ariInvalid; Result.Note := 'A peça impressa não serve.';
        SetLength(Result.Changes, 3);
        Result.Changes[0] := AIReviewChange('spec', 'Largura', '18', '20', 'mm');
        Result.Changes[1] := AIReviewChange('duration', '', P.FormatDur(P.FindTask(AId).Duration), '7h');
        Result.Changes[2] := AIReviewChange('cost', '', '9', '18');
      end;
    'T-0004':
      begin
        Result.Impact := ariAdjust; Result.Note := 'Prende no antebraço.';
        SetLength(Result.Changes, 2);
        Result.Changes[0] := AIReviewChange('spec', 'Encaixe', '18,2', '20,2', 'mm');
        Result.Changes[1] := AIReviewChange('duration', '', P.FormatDur(P.FindTask(AId).Duration), '4h');
      end;
    'T-0001': Result.Note := 'Não usa o servo.';
    'T-0005': Result.Note := 'A ordem de montagem é a mesma.';
    'T-0007': Result.Note := 'O servo já foi comprado, e é o que será usado.';
    'T-0008': Result.Note := 'O conector do servo é o mesmo.';
    else Result.Note := 'Usa as peças já alargadas, sem mudar o que faz.';
  end;
end;

procedure ProposeServo(P: TPJProject);
var I: Integer;
begin
  P.BeginChange('Propor a revisão');
  try for I := 0 to P.Count - 1 do P.Reviews.Propose(ServoProposal(P, P[I].Id)); finally P.EndChange; end;
end;

end.
