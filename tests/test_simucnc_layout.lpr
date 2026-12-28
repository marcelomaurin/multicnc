program test_simucnc_layout;
{$mode objfpc}{$H+}
uses Interfaces, Forms, SysUtils, Controls, ComCtrls, ExtCtrls, StdCtrls,
  simuform, simucnc_halot_form, multisuite_i18n, multisuite_controls;
type
  TTestErrors = class
    procedure OnException(Sender:TObject; E:Exception);
  end;
var Errors:TTestErrors;
    F:TMainForm; Pages:TPageControl; MachineScroll:TScrollBox;
    SimulationPanel, TrafficPanel, Toolbar:TPanel; Header:TSuiteHeader;
    View:TControl; Volume:TCheckBox; PositionPanel:TPanel; L:TSuiteLang; I:Integer; Resin:THalotSimForm;
procedure TTestErrors.OnException(Sender:TObject; E:Exception);
begin
  Writeln(StdErr,'FAIL test_simucnc_layout: ',E.ClassName,': ',E.Message);
  Halt(1);
end;
procedure Check(Condition:Boolean; const Msg:string);
begin
  if not Condition then raise Exception.Create(Msg);
end;
procedure CheckToolbar;
var J:Integer; C:TControl;
begin
  for J:=0 to Toolbar.ControlCount-1 do
  begin
    C:=Toolbar.Controls[J];
    Check((C.Left>=0) and (C.Top>=0) and (C.Left+C.Width<=Toolbar.ClientWidth) and
          (C.Top+C.Height<=Toolbar.ClientHeight),'Toolbar control outside bounds: '+C.Caption);
  end;
end;
procedure Run;
begin
  F:=TMainForm.Create(nil);
  try
    F.Show; Application.ProcessMessages;
    Pages:=F.FindComponent('CompactPages') as TPageControl;
    MachineScroll:=F.FindComponent('MachineScroll') as TScrollBox;
    SimulationPanel:=F.FindComponent('SimulationPanel') as TPanel;
    TrafficPanel:=F.FindComponent('TrafficPanel') as TPanel;
    Toolbar:=F.FindComponent('ViewToolbar') as TPanel;
    Header:=F.FindComponent('SimuHeader') as TSuiteHeader;
    View:=F.FindComponent('PrinterView') as TControl;
    Volume:=F.FindComponent('WorkVolumeCheck') as TCheckBox;
    PositionPanel:=F.FindComponent('PositionPanel') as TPanel;
    Check((Volume<>nil) and (PositionPanel<>nil) and (PositionPanel.Caption=''),'DRO panel caption leaked');
    F.SetBounds(0,0,1024,690); Application.ProcessMessages;
    Check(F.Width<=1024,'Form minimum width exceeds 1024');
    Check(Pages.Visible and (Pages.PageCount=3),'Compact layout lacks three pages');
    Check(MachineScroll.Parent=Pages.Pages[0],'Machine settings not reachable');
    Check(SimulationPanel.Parent=Pages.Pages[1],'Simulation not reachable');
    Check(TrafficPanel.Parent=Pages.Pages[2],'Traffic not reachable');
    for I:=0 to 2 do
    begin
      Pages.ActivePageIndex:=I; Application.ProcessMessages;
      Check(Pages.Pages[I].ClientWidth>0,'Page has no visible content');
    end;
    Pages.ActivePageIndex:=1; Application.ProcessMessages; CheckToolbar;
    { 680 logical pixels aproximam a area util em 1024 px a escala 150%;
      nao substitui um teste real de DPI do sistema operacional. }
    F.SetBounds(0,0,680,500); Application.ProcessMessages; CheckToolbar;
    for L:=Low(TSuiteLang) to High(TSuiteLang) do
    begin
      Header.LangCombo.ItemIndex:=Ord(L);
      if Assigned(Header.LangCombo.OnChange) then Header.LangCombo.OnChange(Header.LangCombo);
      Application.ProcessMessages;
      Check(Pages.Pages[0].Caption=SuiteTr('EQUIPAMENTO'),'Untranslated machine tab');
      Check(Pages.Pages[1].Caption=SuiteTr('Simulação'),'Untranslated simulation tab');
      Check(Pages.Pages[2].Caption=SuiteTr('REGISTRO'),'Untranslated traffic tab');
      Check(Volume.Caption=SuiteTr('Volume'),'Untranslated work volume');
      CheckToolbar;
    end;
    F.SetBounds(0,0,1400,780); Application.ProcessMessages;
    Check(not Pages.Visible,'Wide layout not restored');
    Check((MachineScroll.Parent=F) and (SimulationPanel.Parent=F) and (TrafficPanel.Parent=F),
          'Wide layout lost panels');
    Check(F.FindComponent('PrinterView')=View,'Resize replaced simulation state');
    CheckToolbar;
    Resin:=THalotSimForm.Create(nil);
    try
      Resin.Show; Application.ProcessMessages;
      Check(Assigned(Resin.FindComponent('HalotStart')),'HALOT start unavailable');
      Check(Assigned(Resin.FindComponent('HalotView')),'HALOT view unavailable');
      Check(Assigned(Resin.FindComponent('HalotState')),'HALOT status unavailable');
      Check((Resin.FindComponent('HalotControls') as TPanel).Top >=
        (Resin.FindComponent('HalotHeader') as TControl).Top + (Resin.FindComponent('HalotHeader') as TControl).Height,
        'HALOT controls are above or overlap the header');
    finally Resin.Free; end;
    Writeln('PASS: compact/wide layouts, three reachable panes, 11 languages, toolbar bounds, HALOT window');
  finally
    F.Free;
  end;
end;

begin
  RequireDerivedFormResource:=False;
  Errors:=TTestErrors.Create;
  Application.OnException:=@Errors.OnException;
  try
    try
      Application.Initialize;
      Run;
    except on E:Exception do Errors.OnException(nil,E); end;
  finally
    Application.OnException:=nil;
    Errors.Free;
  end;
end.
