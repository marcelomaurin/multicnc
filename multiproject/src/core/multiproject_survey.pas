unit multiproject_survey;

{ O que o analista precisa saber antes de qualquer tarefa (MA03): os assuntos
  que todo projeto assistido tem. O registro (respostas, requisitos, fala que
  sustenta) e o TAISurvey, da biblioteca CHATGPT. Sem tela.

  "needed" e o que so sai com a fala da pessoa. Os outros assuntos dependem do
  projeto: numa peca parada nao se pergunta por emergencia. O analista pode
  dizer que um nao se aplica, com o motivo, e a pessoa ve isso antes de
  confirmar. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, aisurvey, multiproject_lang;

type
  TPJTopic = record
    Id, Group, Caption: string;
    Needed: Boolean;
  end;

const
  { o pedido inteiro numa frase: o analista refaz a cada fala }
  PJ_RESULT = 'result';
  PJ_GROUPS: array[0..4] of TPJTopic = (
    (Id: 'what'; Group: ''; Caption: 'O que é'; Needed: True),
    (Id: 'how'; Group: ''; Caption: 'Funcionamento'; Needed: True),
    (Id: 'spec'; Group: ''; Caption: 'Especificações'; Needed: False),
    (Id: 'limits'; Group: ''; Caption: 'Limites'; Needed: True),
    (Id: 'check'; Group: ''; Caption: 'Como conferir'; Needed: True));
  PJ_TOPICS: array[0..22] of TPJTopic = (
    (Id: PJ_RESULT; Group: 'what'; Caption: 'O que vai ser feito'; Needed: True),
    (Id: 'purpose'; Group: 'what'; Caption: 'Para que serve'; Needed: True),
    (Id: 'users'; Group: 'what'; Caption: 'Quem usa'; Needed: False),
    (Id: 'place'; Group: 'what'; Caption: 'Onde vai ficar'; Needed: False),
    (Id: 'similar'; Group: 'what'; Caption: 'O que já existe parecido'; Needed: False),
    (Id: 'sequence'; Group: 'how'; Caption: 'O que acontece, em ordem'; Needed: False),
    (Id: 'roles'; Group: 'how'; Caption: 'O que a pessoa faz e o que ele faz'; Needed: False),
    (Id: 'failure'; Group: 'how'; Caption: 'Quando dá errado'; Needed: False),
    (Id: 'control'; Group: 'how'; Caption: 'Ligar, parar e emergência'; Needed: False),
    (Id: 'sizes'; Group: 'spec'; Caption: 'Medidas'; Needed: False),
    (Id: 'load'; Group: 'spec'; Caption: 'Peso e carga'; Needed: False),
    (Id: 'speed'; Group: 'spec'; Caption: 'Velocidade ou tempo'; Needed: False),
    (Id: 'power'; Group: 'spec'; Caption: 'Energia'; Needed: False),
    (Id: 'materials'; Group: 'spec'; Caption: 'Materiais'; Needed: False),
    (Id: 'precision'; Group: 'spec'; Caption: 'Precisão'; Needed: False),
    (Id: 'environment'; Group: 'spec'; Caption: 'Calor, água e poeira'; Needed: False),
    (Id: 'looks'; Group: 'spec'; Caption: 'Aparência'; Needed: False),
    (Id: 'out_of_scope'; Group: 'limits'; Caption: 'O que fica de fora'; Needed: False),
    (Id: 'resources'; Group: 'limits'; Caption: 'Máquinas e recursos que tem'; Needed: False),
    (Id: 'quantity'; Group: 'limits'; Caption: 'Quantidade'; Needed: False),
    (Id: 'deadline'; Group: 'limits'; Caption: 'Prazo'; Needed: False),
    (Id: 'cost'; Group: 'limits'; Caption: 'Custo'; Needed: False),
    (Id: 'done_when'; Group: 'check'; Caption: 'Pronto quando'; Needed: True));

{ garante os assuntos de sempre, na ordem; os do projeto ficam }
procedure PJDefineSurvey(S: TAISurvey);
{ nome do assunto em portugues, como vai para a IA e para o arquivo }
function PJTopicName(const X: TAISurveyItem): string;
{ o mesmo, no idioma da tela }
function PJTopicText(const X: TAISurveyItem): string;
function PJGroupText(const AGroup: string): string;
function PJGroupKnown(const AGroup: string): Boolean;
{ tem algo a gravar? }
function PJSurveyUsed(S: TAISurvey): Boolean;

implementation

procedure PJDefineSurvey(S: TAISurvey);
var T: TPJTopic;
begin
  for T in PJ_TOPICS do
    { projeto ja confirmado antes de existir este assunto continua confirmado }
    if (T.Id <> PJ_RESULT) or (S.Version = 0) then S.Define(T.Id, T.Group, '', T.Needed);
end;

function PJTopicName(const X: TAISurveyItem): string;
var T: TPJTopic;
begin
  for T in PJ_TOPICS do if SameText(T.Id, X.Id) then Exit(T.Caption);
  Result := X.Caption;
  if Result = '' then Result := X.Id;
end;

function PJTopicText(const X: TAISurveyItem): string;
var T: TPJTopic;
begin
  for T in PJ_TOPICS do if SameText(T.Id, X.Id) then Exit(PJT(T.Caption));
  Result := PJTopicName(X);
end;

function PJGroupText(const AGroup: string): string;
var T: TPJTopic;
begin
  for T in PJ_GROUPS do if T.Id = AGroup then Exit(PJT(T.Caption));
  Result := PJT(PJ_GROUPS[2].Caption);
end;

function PJGroupKnown(const AGroup: string): Boolean;
var T: TPJTopic;
begin
  for T in PJ_GROUPS do if T.Id = AGroup then Exit(True);
  Result := False;
end;

function PJSurveyUsed(S: TAISurvey): Boolean;
var I: Integer;
begin
  Result := (S.RequirementCount > 0) or (S.Version > 0);
  for I := 0 to S.Count - 1 do Result := Result or (S[I].State <> assOpen) or (S[I].Caption <> '');
end;

end.
