unit multiproject_fake_agent;

{ Um agente de mentira: segue docs/MENSAGENS_ENTRE_PROGRAMAS.md. Entrega sempre a
  mesma placa de quatro furos, desenhada com o documento do MultiCAD, e as medidas
  que devolve sao copiadas da ficha: um agente de verdade mede a peca. Anda um passo por Tick, para o teste mandar no tempo. Serve tambem de
  exemplo para quem for escrever um de verdade. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, fpjson, multisuite_agentmsg;

type
  TFakeAgent = class
  private
    FBox: TSuiteAgentBox;
    FArtifact, FQuestionId: string;
    FWork: Boolean;
    FLast: TJSONObject;
    procedure Finish;
    procedure ReadAll;
  public
    Step, Steps, Runs: Integer;    // Runs: quantas vezes comecou um pedido
    AskAt: Integer;                // pergunta ao chegar neste passo; 0 = nunca
    Subject, Question, Part: string;
    Wrong: string;                 // esta medida sai 1 a mais
    Skip: string;                  // e esta ele nao mede
    Difference: string;
    Script: string;                // cria este script ao lado da peca, e avisa
    WaitFor: string;               // espera a pessoa na janela dele, com este motivo
    Picture: string;               // imagem que entrega junto, na pasta da peca
    BadHash, Waiting, Cancelled, Done: Boolean;
    LastAnswer, LastOrigin, LastAdjust, Refused: string;
    constructor Create(const AArtifact, ATask: string);
    destructor Destroy; override;
    procedure Tick;
    procedure Close;
    property Box: TSuiteAgentBox read FBox;
  end;

implementation

uses aisha256, multicad_document, multicad_sketch;

const
  WORK: array[1..7] of string = ('esboço', 'extrusão', 'furos', 'corte', 'filetes', 'material', 'salvar');

constructor TFakeAgent.Create(const AArtifact, ATask: string);
begin
  FArtifact := AArtifact; Steps := 7; Part := 'spec';
  FBox := TSuiteAgentBox.Create(SuiteAgentFolder(AArtifact), sasAgent, 'MultiCAD', ATask, '');
end;

destructor TFakeAgent.Destroy;
begin
  FBox.Free; FLast.Free;
  inherited Destroy;
end;

procedure TFakeAgent.ReadAll;
var M: TSuiteAgentMessage; D: TJSONData; Mine: TList; I: Integer;
begin
  repeat
    M := FBox.Next;
    if M = nil then Break;
    if M.Refused <> sarNone then Refused := SuiteAgentRefusalName(M.Refused)
    else
    case M.Kind of
      SAK_REQUEST:
        begin
          Step := 0; FWork := True; Waiting := False; Cancelled := False; Done := False; FQuestionId := ''; LastAdjust := M.Body.Get('adjust', '');
          FreeAndNil(FLast); FLast := TJSONObject(M.Body.Objects['sheet'].Clone);
          { reaberto no meio: o que ja fiz deste pedido esta nas minhas mensagens }
          Mine := FBox.Mine;
          for I := 0 to Mine.Count - 1 do
          begin
            with TSuiteAgentMessage(Mine[I]) do
              if Request = M.Id then
                case Kind of
                  SAK_STATUS: Step := Body.Get('step', 0);
                  SAK_QUESTION: begin FQuestionId := Id; Waiting := True; end;
                  SAK_RESULT: begin Done := True; FWork := False; end;
                end;
            TObject(Mine[I]).Free;
          end;
          Mine.Free;
          if FWork and (Step = 0) then Inc(Runs);
        end;
      SAK_ANSWER:
        begin
          LastAnswer := M.Body.Get('answer', ''); LastOrigin := M.Body.Get('origin', ''); Waiting := False;
          D := M.Body.Find('sheet'); FreeAndNil(FLast); FLast := TJSONObject(D.Clone);
        end;
      SAK_CANCEL: begin FWork := False; Cancelled := True; Waiting := False; end;
    end;
    M.Free;
  until False;
end;

procedure TFakeAgent.Finish;
var Doc: TCadDocument; K: TCadSketch; F, M, D, A: TJSONArray; I: Integer; N, V, H, Err: string; X: Integer;
begin
  Doc := TCadDocument.Create;
  try
    Doc.NewPart; Doc.Name := 'Placa';
    K := Doc.AddSketch('plane:2'); K.AddRectangle(-50, -30, 50, 30); Doc.AddExtrude(K.Id, 5);
    K := Doc.AddSketch('plane:2');
    for I := 0 to 3 do K.AddCircle(40 - 80 * (I mod 2), 20 - 40 * (I div 2), 2);
    Doc.AddExtrude(K.Id, 5, True);
    if not Doc.SaveToFile(FArtifact, Err) then raise Exception.Create(Err);
  finally Doc.Free; end;
  H := AISha256File(FArtifact); if BadHash then H := StringOfChar('0', 64);
  F := TJSONArray.Create([TJSONObject.Create(['path', ExtractFileName(FArtifact), 'sha256', H, 'role', 'primary'])]);
  if Picture <> '' then F.Add(TJSONObject.Create(['path', Picture, 'sha256', AISha256File(ExtractFilePath(FArtifact) + Picture), 'role', 'image']));
  M := TJSONArray.Create; D := TJSONArray.Create;
  if Difference <> '' then D.Add(Difference);
  A := nil; if FLast.Find('spec') is TJSONObject then A := FLast.Objects['spec'].Get('items', TJSONArray(nil));
  if A <> nil then
    for I := 0 to A.Count - 1 do
    begin
      N := A.Objects[I].Get('name', ''); V := A.Objects[I].Get('value', '');
      if N = Skip then Continue;
      if (N = Wrong) and TryStrToInt(V, X) then V := IntToStr(X + 1);
      M.Add(TJSONObject.Create(['name', N, 'value', V, 'unit', A.Objects[I].Get('unit', '')]));
    end;
  if FBox.Send(SAK_RESULT, TJSONObject.Create(['files', F, 'measures', M, 'differences', D]), '', Err) <> '' then begin Done := True; FWork := False; end;
end;

procedure TFakeAgent.Tick;
var Err: string; O: TJSONObject;
begin
  ReadAll; FBox.Beat;
  if not FWork or Waiting then Exit;
  if (AskAt > 0) and (Step + 1 = AskAt) and (FQuestionId = '') then
  begin
    O := TJSONObject.Create(['question', Question, 'part', Part, 'why', 'Sem isso não fecho o contorno.',
      'options', TJSONArray.Create([TJSONObject.Create(['answer', '2 mm', 'effect', 'Fica mais vivo.']), TJSONObject.Create(['answer', '5 mm', 'effect', 'Fica mais redondo.'])])]);
    if Subject <> '' then O.Add('subject', Subject);
    FQuestionId := FBox.Send(SAK_QUESTION, O, '', Err); Waiting := True;
    Exit;
  end;
  if WaitFor <> '' then
  begin
    FBox.Send(SAK_STATUS, TJSONObject.Create(['step', Step, 'steps', Steps, 'doing', WaitFor, 'wait', True]), '', Err);
    Exit;
  end;
  if (Script <> '') and (Step = 0) then
  begin
    with TStringList.Create do try Text := 'program Peca;'; SaveToFile(ExtractFilePath(FArtifact) + Script); finally Free; end;
    FBox.Send(SAK_STATUS, TJSONObject.Create(['step', 0, 'steps', 1, 'doing', 'script pronto', 'script', Script]), '', Err);
  end;
  Inc(Step);
  FBox.Send(SAK_STATUS, TJSONObject.Create(['step', Step, 'steps', Steps, 'doing', WORK[(Step - 1) mod 7 + 1]]), '', Err);
  if Step = Steps then Finish;
end;

procedure TFakeAgent.Close;
begin
  FBox.Beat(True);
end;

end.
