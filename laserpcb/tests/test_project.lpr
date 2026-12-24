program test_project;
{ Projeto .lpcb: salvar e abrir o trabalho inteiro, pela tela e pelo modelo. }
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Controls,Menus,Classes,SysUtils,Graphics,
  laserpcb_main,laserpcb_project,laserpcb_projectfile,laserpcb_types,laserpcb_roles,
  laserpcb_drill,laserpcb_job,laserpcb_layout,makepcb_model,makepcb_library;
procedure Check(OK:Boolean;const Msg:string);
begin if not OK then raise Exception.Create(Msg);end;

const DATA='laserpcb/tests/data/';
var Main,Other:TLaserPCBForm;Lib:TMPLibrary;Dir,FN,GFN,SFN,Before,S:string;
  Op:TLPOperation;L:TStringList;I,N:Integer;Item:TLaserLayoutItem;Cut:Double;M:TMenuItem;

procedure CopyTo(const Name:string);
begin L.LoadFromFile(DATA+Name);L.SaveToFile(Dir+Name);end;
function CutOf(F:TLaserPCBForm):Double;
begin F.Project.GenerateOperations;Result:=F.Project.Operation(0).CutLength;end;
procedure Snapshot(F:TLaserPCBForm;const Name:string);
var B:TBitmap;PNG:TPortableNetworkGraphic;
begin
  if ParamCount=0 then Exit;
  ForceDirectories(ParamStr(1));F.Repaint;Application.ProcessMessages;
  B:=F.GetFormImage;PNG:=TPortableNetworkGraphic.Create;
  try PNG.Assign(B);PNG.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1))+Name+'.png');
  finally PNG.Free;B.Free;end;
end;
function NewForm:TLaserPCBForm;
begin
  Result:=TLaserPCBForm.Create(nil);Result.Position:=poDesigned;
  Result.SetBounds(-2400,20,1240,850);Result.Show;Application.ProcessMessages;
end;
begin
  try
    Application.Initialize;Lib:=MakePCBLibrary;L:=TStringList.Create;Main:=nil;Other:=nil;
    Dir:=GetTempFileName(GetTempDir,'lpt');DeleteFile(Dir);ForceDirectories(Dir);Dir:=IncludeTrailingPathDelimiter(Dir);
    FN:=Dir+'placa com espaço.lpcb';GFN:=Dir+'gerber.lpcb';SFN:=Dir+'svg.lpcb';
    try
      Main:=NewForm;
      { menu }
      S:='';for I:=0 to Main.Menu.Items.Count-1 do S:=S+Main.Menu.Items[I].Caption+'|';
      Check(S='Arquivo|Exportar|Ferramentas|Sobre|Sair|','Menu bar: '+S);
      S:='';for I:=0 to Main.Menu.Items[0].Count-1 do S:=S+Main.Menu.Items[0].Items[I].Caption+'|';
      Check((Pos('Abrir projeto...|Salvar|Salvar como...|',S)>0),'Menu entries: '+S);
      S:='';for I:=0 to 2 do S:=S+Main.Menu.Items[1].Items[I].Caption+'|';
      Check(S='MultiPhysics|MakeRouter|MNote2|','Export entries: '+S);
      Check(Main.Menu.Items[1].Items[0].Enabled and Assigned(Main.Menu.Items[1].Items[0].OnClick) and not Main.Menu.Items[1].Items[2].Enabled,'MultiPhysics on, MNote2 off');
      Check(not Main.ProjectModified,'Empty work has nothing to lose');
      Check(not Main.SaveProjectTo(FN) and not FileExists(FN),'Empty work is not saved');

      { circuito criado no programa }
      Main.Project.CreateBoard(80,60,2);
      Main.PCBDesign.Clear;Main.PCBDesign.BoardW:=80;Main.PCBDesign.BoardH:=60;
      Main.PCBDesign.AddComponent(Lib.Find('Resistor 0.4 pol'),20,20);
      Main.PCBDesign.AddComponent(Lib.Find('Resistor 0.4 pol'),50,20);Main.PCBDesign.AddWire(0,0,1,0);
      Main.PCBEditor.Changed;
      Check(Main.SaveProjectTo(FN),'Save new project');
      Check(Main.ProjectFile=FN,'File name remembered');
      Main.Project.SelectCopperLayer(1);
      Main.Project.ClearOperations;
      Op:=Main.Project.AddOperation(cmIsolation,'Isolação à mão',7);
      Op.Power:=1000;Op.Feed:=123.456;Op.Passes:=3;Op.Repeats:=4;Op.Overlap:=0.35;
      Op.Process:=lpDirectAblation;Op.CopperLayer:=1;Op.Estimated:=True;
      Op:=Main.Project.AddOperation(cmDrillMarks,'Furos',6);Op.MarkKind:=mkCutHole;Op.MarkDiameter:=0.7;Op.Output:=False;Op.Show:=False;
      Main.Project.AddCopy;Item:=Main.Project.Layout.Item(1);Item.X:=150.25;Item.Y:=33;Item.Rotation:=90;Item.Locked:=True;
      Main.Project.Layout.AddKeepOut(1,2,3,4);Main.Project.Profile.SpotMM:=0.1;
      LPSaveProject(FN,Lib,Main.Project);Before:=LPProjectText(Main.Project);Cut:=CutOf(Main);

      Other:=NewForm;Other.OpenFile(FN);
      Check(Other.ProjectFile=FN,'Project opened: '+Other.Caption);
      Check(LPProjectText(Other.Project)=Before,'Reopened project is identical');
      Check(not Other.ProjectModified,'Freshly opened project is unmodified');
      Check(Other.Project.OperationCount=2,'Deleted default layers stay deleted');
      Check((Other.PCBDesign.ComponentCount=2) and (Other.PCBDesign.WireCount=1),'Circuit restored for editing');
      Check(Abs(CutOf(Other)-Cut)<1e-6,'Same toolpaths after reopening');
      Snapshot(Other,'projeto-aberto');
      Other.Project.Operation(0).Feed:=200;
      { o campo da tela manda na camada selecionada; a outra camada vem do modelo }
      Other.Project.Operation(1).Feed:=77;
      Check(Other.ProjectModified,'Change detected');
      Check(Other.SaveProjectTo(FN) and not Other.ProjectModified,'Saving over the file clears the change');

      { erro nao destroi o trabalho aberto nem o arquivo }
      L.Text:='{"format":"laserpcb","version":1}';L.SaveToFile(Dir+'ruim.lpcb');
      Before:=LPProjectText(Other.Project);N:=Other.PCBDesign.ComponentCount;
      Other.OpenFile(Dir+'ruim.lpcb');
      Check((LPProjectText(Other.Project)=Before) and (Other.PCBDesign.ComponentCount=N) and (Other.ProjectFile=FN),'Bad file keeps current work');
      L.Text:='nada';L.SaveToFile(Dir+'ruim.lpcb');Other.OpenFile(Dir+'ruim.lpcb');
      Check(LPProjectText(Other.Project)=Before,'Non-JSON file keeps current work');

      { Gerber + Excellon: abre mesmo sem os originais }
      CopyTo('demo-F_Cu.gtl');CopyTo('demo-B_Cu.gbl');CopyTo('demo-Edge_Cuts.gm1');CopyTo('demo-F_Silkscreen.gto');
      CopyTo('demo-PTH.drl');CopyTo('demo-NPTH-slot.drl');
      M:=Main.Menu.Items[0].Items[0];M.Click;
      Check((Main.ProjectFile='') and (Main.Project.SourceCount=0),'New from menu');
      Main.OpenFile(ExcludeTrailingPathDelimiter(Dir));
      N:=Main.Project.Drills.HoleCount;Check(N>0,'Gerber folder imported');
      Check(Main.SaveProjectTo(GFN),'Save Gerber project');Before:=LPProjectText(Main.Project);
      Main.Project.Operation(0).Power:=100;Main.Project.Operation(0).Feed:=100;Cut:=CutOf(Main);
      for I:=0 to Main.Project.SourceCount-1 do DeleteFile(Main.Project.Source(I).FileName);
      for I:=0 to Main.Project.DrillFiles.Count-1 do DeleteFile(Main.Project.DrillFiles[I]);
      Other.OpenFile(GFN);
      Check((Other.ProjectFile=GFN) and (LPProjectText(Other.Project)=Before),'Gerber project opens without the originals');
      Check(Other.Project.Drills.HoleCount=N,'Holes restored');
      Check(Abs(CutOf(Other)-Cut)<1e-6,'Gerber toolpaths identical');
      Check(not Other.PCBEditor.Visible,'Gerber project opens in the preview');

      { SVG }
      L.Text:='<svg xmlns="http://www.w3.org/2000/svg" width="20mm" height="10mm" viewBox="0 0 20 10"><path d="M1 1 L19 1 L19 9" fill="none" stroke="black"/></svg>';
      L.SaveToFile(Dir+'arte.svg');
      M.Click;Main.OpenFile(Dir+'arte.svg');Check(Main.SaveProjectTo(SFN),'Save SVG project');
      Before:=LPProjectText(Main.Project);DeleteFile(Dir+'arte.svg');
      Other.OpenFile(SFN);
      Check(Other.Project.HasSVG and (LPProjectText(Other.Project)=Before),'SVG project opens without the original');
      Check(CutOf(Other)>0,'SVG paths restored');
      WriteLn('PASS: menu, circuit/Gerber/SVG project roundtrip, embedded originals, modified state and failed-open safety');
    finally
      Main.Free;Other.Free;
      DeleteFile(FN);DeleteFile(GFN);DeleteFile(SFN);DeleteFile(Dir+'ruim.lpcb');
      RemoveDir(Dir);L.Free;
    end;
  except on E:Exception do begin WriteLn('FAIL: ',E.Message);Halt(1);end;end;
end.
