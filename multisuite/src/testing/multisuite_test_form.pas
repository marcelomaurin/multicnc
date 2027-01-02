unit multisuite_test_form;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Forms, Controls, StdCtrls, ComCtrls, Dialogs,
  multisuite_paths, multisuite_test_types, multisuite_test_catalog, multisuite_test_runner;
type
  TTestCenterForm = class;

  TTestRunThread = class(TThread)
  private
    FForm: TTestCenterForm;
    FRoot: string;
    FCur: TTestResult;
    FReportFile, FReportErr: string;
    procedure PublishOne;
    procedure PublishDone;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TTestCenterForm; const ARoot: string);
  end;

  TTestCenterForm = class(TForm)
  private
    Root: string;
    List: TListView;
    Log: TMemo;
    Btn: TButton;
    FWorker: TTestRunThread;
    procedure RunClick(Sender: TObject);
    procedure StopWorker;
    procedure AppendResult(const R: TTestResult);
    procedure FinishRun(const AReportFile, AErr: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

implementation

constructor TTestRunThread.Create(AForm: TTestCenterForm; const ARoot: string);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FForm := AForm;
  FRoot := ARoot;
end;

procedure TTestRunThread.PublishOne;
begin
  if (FForm <> nil) and not (csDestroying in FForm.ComponentState) then
    FForm.AppendResult(FCur);
end;

procedure TTestRunThread.PublishDone;
begin
  if (FForm <> nil) and not (csDestroying in FForm.ComponentState) then
    FForm.FinishRun(FReportFile, FReportErr);
end;

procedure TTestRunThread.Execute;
var C: TTestDefinitions; Results: TTestResultArray; I, DoneCount: Integer;
begin
  C := DefaultTestCatalog;
  SetLength(Results, Length(C));
  DoneCount := 0;
  FReportFile := '';
  FReportErr := '';
  for I := 0 to High(C) do
  begin
    if Terminated then Break;
    Results[I] := TSuiteTestRunner.RunOne(FRoot, C[I]);
    DoneCount := I + 1;
    FCur := Results[I];
    if not Terminated then Synchronize(@PublishOne);
  end;
  if not Terminated then
  begin
    SetLength(Results, DoneCount);
    FReportFile := SuiteConfigDir + 'reports' + DirectorySeparator + 'multisuite_test_report.txt';
    try
      TSuiteTestRunner.SaveReport(FReportFile, Results);
    except
      on E: Exception do FReportErr := E.Message;
    end;
    Synchronize(@PublishDone);
  end;
end;

constructor TTestCenterForm.Create(AOwner: TComponent);
var C: TListColumn; I: Integer;
begin
  inherited CreateNew(AOwner);
  Caption := 'MultiSuite - Central de Testes';
  Width := 1000;
  Height := 650;
  Root := SuiteRootForExecutable(ParamStr(0));
  for I := 1 to ParamCount - 1 do
    if ParamStr(I) = '--suite-root' then Root := ExpandFileName(ParamStr(I + 1));
  Btn := TButton.Create(Self);
  Btn.Parent := Self;
  Btn.Align := alTop;
  Btn.Height := 45;
  Btn.Caption := 'Executar bateria de testes';
  Btn.OnClick := @RunClick;
  List := TListView.Create(Self);
  List.Parent := Self;
  List.Align := alTop;
  List.Height := 330;
  List.ViewStyle := vsReport;
  C := List.Columns.Add; C.Caption := 'Ferramenta'; C.Width := 160;
  C := List.Columns.Add; C.Caption := 'Teste'; C.Width := 300;
  C := List.Columns.Add; C.Caption := 'Status'; C.Width := 100;
  C := List.Columns.Add; C.Caption := 'Tempo'; C.Width := 100;
  Log := TMemo.Create(Self);
  Log.Parent := Self;
  Log.Align := alClient;
  Log.ScrollBars := ssAutoBoth;
end;

destructor TTestCenterForm.Destroy;
begin
  StopWorker;
  inherited Destroy;
end;

procedure TTestCenterForm.StopWorker;
begin
  if FWorker = nil then Exit;
  FWorker.Terminate;
  while not FWorker.Finished do
  begin
    CheckSynchronize(10);
    Sleep(5);
  end;
  FWorker.WaitFor;
  FreeAndNil(FWorker);
end;

procedure TTestCenterForm.AppendResult(const R: TTestResult);
var It: TListItem;
begin
  It := List.Items.Add;
  It.Caption := R.Tool;
  It.SubItems.Add(R.Name);
  It.SubItems.Add(TestStatusName(R.Status));
  It.SubItems.Add(IntToStr(R.DurationMS) + ' ms');
  if R.Output <> '' then
  begin
    Log.Lines.Add('--- ' + R.Tool + ' / ' + R.Name + ' ---');
    Log.Lines.Add(R.Output);
  end;
end;

procedure TTestCenterForm.FinishRun(const AReportFile, AErr: string);
begin
  if AErr <> '' then ShowMessage(AErr)
  else if AReportFile <> '' then Log.Lines.Add('Relatorio salvo: ' + AReportFile);
  Btn.Enabled := True;
end;

procedure TTestCenterForm.RunClick(Sender: TObject);
begin
  if FWorker <> nil then
  begin
    if not FWorker.Finished then Exit;
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  Btn.Enabled := False;
  List.Items.Clear;
  Log.Clear;
  FWorker := TTestRunThread.Create(Self, Root);
end;

end.
