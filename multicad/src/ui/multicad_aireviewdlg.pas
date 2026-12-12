unit multicad_aireviewdlg;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses Classes;

function RequestCadReview(Owner: TComponent; Port: Integer;
  const Model, Question, Diagnostic: string; out Reply, Error: string): Boolean;

implementation

uses SysUtils, Forms, Controls, StdCtrls, ExtCtrls, multicad_aireview;

type
  TReviewThread = class(TThread)
  private
    FPort: Integer;
    FModel, FQuestion, FDiagnostic: string;
  protected
    procedure Execute; override;
  public
    Reply, Error: string;
    constructor Create(Port: Integer; const Model, Question, Diagnostic: string);
  end;

  TReviewWaitForm = class(TForm)
  private
    FJob: TReviewThread;
    FDone: Boolean;
    procedure StartJob(Sender: TObject);
    procedure JobEnded(Sender: TObject);
    procedure CanClose(Sender: TObject; var Allow: Boolean);
  public
    constructor CreateWait(AOwner: TComponent; Job: TReviewThread);
  end;

constructor TReviewThread.Create(Port: Integer; const Model, Question, Diagnostic: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FPort := Port; FModel := Model; FQuestion := Question; FDiagnostic := Diagnostic;
end;

procedure TReviewThread.Execute;
begin
  try
    Reply := CadAIRequestLocal(FPort, FModel, FQuestion, FDiagnostic);
  except on E: Exception do Error := E.Message; end;
end;

constructor TReviewWaitForm.CreateWait(AOwner: TComponent; Job: TReviewThread);
var L: TLabel;
begin
  inherited CreateNew(AOwner);
  FJob := Job;
  Caption := 'MultiCAD - revisão por IA local';
  Position := poScreenCenter; BorderStyle := bsDialog;
  ClientWidth := 470; ClientHeight := 100;
  L := TLabel.Create(Self); L.Parent := Self; L.Align := alClient;
  L.AutoSize := False; L.WordWrap := True; L.Alignment := taCenter; L.Layout := tlCenter;
  L.Caption := 'Consultando o modelo local. Nenhuma alteração será aplicada nesta etapa.';
  OnShow := @StartJob; OnCloseQuery := @CanClose;
  FJob.OnTerminate := @JobEnded;
end;

procedure TReviewWaitForm.StartJob(Sender: TObject);
begin
  OnShow := nil;
  FJob.Start;
end;

procedure TReviewWaitForm.JobEnded(Sender: TObject);
begin
  FDone := True;
  ModalResult := mrOk;
end;

procedure TReviewWaitForm.CanClose(Sender: TObject; var Allow: Boolean);
begin
  Allow := FDone;
end;

function RequestCadReview(Owner: TComponent; Port: Integer;
  const Model, Question, Diagnostic: string; out Reply, Error: string): Boolean;
var Job: TReviewThread; Dialog: TReviewWaitForm;
begin
  Reply := ''; Error := ''; Result := False;
  Job := TReviewThread.Create(Port, Model, Question, Diagnostic);
  Dialog := nil;
  try
    Dialog := TReviewWaitForm.CreateWait(Owner, Job);
    Dialog.ShowModal;
    Job.WaitFor;
    Reply := Job.Reply; Error := Job.Error;
    Result := Error = '';
  finally
    Job.OnTerminate := nil;
    Dialog.Free; Job.Free;
  end;
end;

end.
