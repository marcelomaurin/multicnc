unit multiproject_agent_sample;

{ A peca simples da MA11: placa de fixacao com quatro furos. Projeto assistido,
  aprovado, com a ficha da T-0001 liberada. A T-0002 depende dela. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, aifeasibilitylog, aisurvey, aitasksheet, aitaskgraph, multiproject_types, multiproject_document;

procedure BuildPlate(P: TPJProject);
{ escreve, confirma e dispensa a aprovacao: o projeto volta a andar }
procedure FreePlate(P: TPJProject);
{ confere a revisao aberta sem mudar nada, aprova e libera de novo }
procedure ApprovePlate(P: TPJProject);

implementation

uses fpjson, jsonparser, multiproject_analyst, multiproject_projectdoc, multiproject_approval, multiproject_review, multiproject_sheet, aireviewcycle;

const
  SHEET =
    '{"context":{"text":"A placa segura o motor DC de 12 V na bancada. O suporte (T-0002) encosta nela."},' +
    '"purpose":{"text":"Mantém o motor parado. Se os furos saírem do lugar, os parafusos não entram."},' +
    '"requirements":{"items":[{"ref":"RQ-01"}]},' +
    '"inputs":{"items":[{"name":"Largura disponível na bancada","ref":"RQ-01","text":"60 mm"}]},' +
    '"spec":{"items":[{"name":"Comprimento","value":"100","unit":"mm","tolerance":"±0,3 mm","source":"analista"},' +
      '{"name":"Largura","value":"60","unit":"mm","tolerance":"±0,3 mm","source":"RQ-01"},' +
      '{"name":"Espessura","value":"5","unit":"mm","tolerance":"±0,2 mm","source":"analista"},' +
      '{"name":"Diâmetro dos quatro furos","value":"4","unit":"mm","tolerance":"+0,1/0 mm","source":"analista"},' +
      '{"name":"Material","value":"PETG","source":"analista"},{"name":"Massa máxima","value":"40","unit":"g","source":"analista"}]},' +
    '"interfaces":{"items":[{"name":"Distância entre furos","value":"80","unit":"mm","source":"analista","ref":"T-0002","text":"no comprimento"}]},' +
    '"procedure":{"items":[{"text":"Desenhar o retângulo e extrudar 5 mm."},{"text":"Abrir os quatro furos numa operação só."}]},' +
    '"decisions":{"items":[{"name":"Material","source":"analista","text":"PETG em vez de PLA, porque o motor passa de 55 °C."}]},' +
    '"limits":{"text":"Não mudar a largura de 60 mm. Não supor medida que falte."},' +
    '"risks":{"text":"O furo impresso fecha até 0,2 mm: medir antes de montar."},' +
    '"outputs":{"items":[{"name":"placa.mcad","text":"Pasta pecas. Corpo com medidas nomeadas."}]},' +
    '"acceptance":{"items":[{"text":"Comprimento de 100 mm, com tolerância de 0,3 mm","how":"Paquímetro em dois pontos"},{"text":"Os quatro parafusos M4 entram com a mão","how":"Colocar os quatro"}]},' +
    '"ask":{"text":"Se faltar qualquer medida."},' +
    '"references":{"not_applicable":true,"text":"Nenhuma imagem foi confirmada para esta peça."}}';

procedure Need(Cond: Boolean; const S: string);
begin
  if not Cond then raise Exception.Create('placa: ' + S);
end;

procedure FreePlate(P: TPJProject);
var Err: string; Op: TAIFeasibilityOpinion;
begin
  if not P.Survey.Confirmed then Need(PJConfirmUnderstanding(P, Err), Err);
  if P.FeasibilityLock <> '' then
  begin
    Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := 'Dá para fazer.'; Op.AssessedBy := 'IA'; Op.AcceptedBy := 'Marcelo';
    Need(P.AddFeasibility(Op, Err) <> '', Err);
  end;
  if P.DocumentLock <> '' then begin Err := PJWriteDoc(P); Need(Err = '', Err); Need(PJConfirmDoc(P, 'Marcelo', Err), Err); end;
  if P.ApprovalLock <> '' then Need(PJWaiveApproval(P, Err), Err);
  Need(P.DecisionLock = '', P.DecisionLock);
end;

procedure Release(P: TPJProject);
var Err: string; T: TPJTask;
begin
  T := P.FindTask('T-0001');
  if PJSheetState(P, T) = shReleased then Exit;
  if PJSheetState(P, T) = shOutdated then Need(PJSetSheet(P, T, PJSheetParts(T), 'IA', Err), Err);
  PJSheetRead(P, T, nil, 'IA');
  Need(PJReleaseSheet(P, T, 'Marcelo', Err), Err);
end;

procedure BuildPlate(P: TPJProject);
var I: Integer; Err: string; D: TJSONData;
begin
  P.Clear; P.Mode := pmAssisted; P.Author := 'Marcelo'; P.Name := 'Suporte do motor'; P.Revision := 'A';
  P.ObjectiveShort := 'Prender o motor na bancada';
  for I := 0 to P.Survey.Count - 1 do P.Survey.SetItem(P.Survey[I].Id, assAnswered, 'sem preferência', '', 'sem preferência', -1, Now, Err);
  P.Survey.SetItem('purpose', assAnswered, 'Prender o motor', '', 'Prender o motor', -1, Now, Err);
  P.Survey.AddRequirement('Largura de até 60 mm', 'Paquímetro', 'sizes', Now);
  P.Survey.AddRequirement('Os cantos externos da placa têm raio de 3 mm', 'Gabarito de raio', 'sizes', Now);
  P.AddTask('', tkPart, 'Placa', 'Placa com quatro furos'); P.AddTask('', tkPart, 'Suporte', 'Suporte do motor');
  Need(P.AddLink('T-0001', 'T-0002', atlFS, AINoLag, False, Err), Err);
  FreePlate(P);
  D := GetJSON(SHEET);
  try Need(PJSetSheet(P, P.FindTask('T-0001'), AISheetPartsFromJSON(TJSONObject(D)), 'IA', Err), Err); finally D.Free; end;
  for I := 0 to High(PJSheetIssues(P, P[0])) do Err := Err + ' ' + PJSheetIssueText(PJSheetIssues(P, P[0])[I]);
  Need(PJSheetIssues(P, P[0]) = nil, Err);
  Release(P);
  P.ClearHistory;
end;

procedure ApprovePlate(P: TPJProject);
var L: TPJStrings; It: TAIReviewItem; Err: string;
begin
  L := PJReviewPending(P);
  while L <> nil do
  begin
    It := Default(TAIReviewItem); It.Ref := L[0]; It.Impact := ariNone; It.Note := 'Não muda.'; It.Decision := ardAccepted; It.By := 'Marcelo';
    Need(PJReviewDecide(P, It, Err), Err); L := PJReviewPending(P);
  end;
  Need(PJReviewApprove(P, 'Marcelo', Err), Err);
  FreePlate(P); Release(P);
end;

end.
