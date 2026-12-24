program test_tools;
{ Setup por tipo, cortar/furar e frente e verso no mesmo programa. }
{$mode objfpc}{$H+}{$codepage utf8}
uses Interfaces,Forms,Controls,StdCtrls,Menus,Classes,SysUtils,Math,Graphics,
  laserpcb_main,laserpcb_project,laserpcb_setup,laserpcb_setupform,laserpcb_twoface,laserpcb_types,
  laserpcb_drill,laserpcb_job,laserpcb_layout,laserpcb_powerest,laserpcb_projectfile,
  makepcb_model,makepcb_library,makepcb_board3d,makepcb_view3d,multisuite_controls,multisuite_paths,multicnc_programstop;
var N:Integer=0;
procedure Check(OK:Boolean;const Msg:string);
begin Inc(N);if not OK then raise Exception.Create(Msg);end;
type TAsk=class N,Answer:Integer;function Ask(const M:string):Integer;end;
function TAsk.Ask(const M:string):Integer;begin Inc(N);Result:=Answer;end;
var Asker:TAsk;F:TLaserPCBForm;Lib:TMPLibrary;P:TLaserPCBProject;Dir,Txt:string;Flip:Boolean;
  Se,Se2:TLPSetup;In_:TLPEstimateInput;Op:TLPOperation;K:TLPLayerKind;L:TStringList;
  I,J,At,Holes:Integer;SF:TLaserSetupForm;JA,JB:TLaserPCBJob;Left,Width,X,Y,MinX,MaxX:Double;Raised:Boolean;V3:TMPBoard3DForm;
function Find(const Nm:string):TComponent;
begin Result:=F.FindComponent(Nm);Check(Result<>nil,'Controle: '+Nm);end;
procedure Snap(C:TCustomForm;const Nm:string);
var B:TBitmap;G:TPortableNetworkGraphic;
begin
  if ParamCount=0 then Exit;
  ForceDirectories(ParamStr(1));C.Repaint;Application.ProcessMessages;B:=C.GetFormImage;G:=TPortableNetworkGraphic.Create;
  try G.Assign(B);G.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1))+Nm+'.png');finally G.Free;B.Free;end;
end;
function KindCount(Kd:TLPLayerKind):Integer;
var Q:Integer;
begin Result:=0;for Q:=0 to P.OperationCount-1 do if LPKindOf(P,P.Operation(Q))=Kd then Inc(Result);end;
function OpOf(Kd:TLPLayerKind):TLPOperation;
var Q:Integer;
begin Result:=nil;for Q:=0 to P.OperationCount-1 do if LPKindOf(P,P.Operation(Q))=Kd then Exit(P.Operation(Q));end;
function Num(const Line:string;C:Char;out V:Double):Boolean;
var A,B:Integer;FS:TFormatSettings;
begin
  FS:=DefaultFormatSettings;FS.DecimalSeparator:='.';A:=Pos(C,Line);Result:=A>0;if not Result then Exit;
  B:=A+1;while (B<=Length(Line)) and (Line[B] in ['0'..'9','.','-']) do Inc(B);
  Result:=TryStrToFloat(Copy(Line,A+1,B-A-1),V,FS);
end;
begin
  try
    { o Setup do teste nunca e o do usuario }
    Dir:=GetEnvironmentVariable('MULTISUITE_CONFIG_DIR');
    if Dir='' then begin Writeln('FAIL: defina MULTISUITE_CONFIG_DIR para uma pasta de teste');Halt(1);end;
    DeleteFile(LPSetupFile);
    Application.Initialize;Lib:=MakePCBLibrary;L:=TStringList.Create;

    { Setup: vazio nao inventa valores; grava e le igual }
    Se:=TLPSetup.Create;Se2:=TLPSetup.Create;
    for K:=Low(K) to High(K) do Check(not Se.Defined(K),'Setup novo sem valores: '+LayerKindName(K));
    Se.Items[lkBoardCut].Percent:=100;Se.Items[lkBoardCut].Feed:=150;Se.Items[lkBoardCut].Passes:=8;
    Se.Items[lkHoleCut].Percent:=90;Se.Items[lkHoleCut].Feed:=140;Se.Items[lkHoleCut].Passes:=9;
    Se.Items[lkTrackTop].Percent:=35.5;Se.Items[lkTrackTop].Feed:=900;Se.Items[lkTrackTop].Passes:=2;
    Se.Items[lkTrackBottom].Percent:=45;Se.Items[lkTrackBottom].Feed:=800;Se.Items[lkTrackBottom].Process:=lpDirectAblation;
    Se.Items[lkTextTop].Percent:=20;Se.Items[lkTextTop].Feed:=1200;
    Se.Items[lkTextBottom].Percent:=22;Se.Items[lkTextBottom].Feed:=1100;
    Se.SaveToFile(LPSetupFile);Se2.LoadFromFile(LPSetupFile);
    for K:=Low(K) to High(K) do Check(CompareMem(@Se.Items[K],@Se2.Items[K],SizeOf(Double)*2+SizeOf(Integer)) and
      (Se.Items[K].Process=Se2.Items[K].Process),'Setup relido: '+LayerKindName(K));
    Se.Items[lkMask].Percent:=101;Raised:=False;try Se.SaveToFile(LPSetupFile);except Raised:=True;end;
    Check(Raised,'Setup recusa 101%');Se.Items[lkMask].Percent:=0;
    In_:=Default(TLPEstimateInput);In_.OpticalW:=20;In_.SpotMM:=0.1;In_.CopperUM:=35;In_.BoardMM:=1.6;In_.MaxFeed:=6000;
    Se2.Clear;Se2.Estimate(In_);
    Check(Se2.Defined(lkTrackTop) and Se2.Items[lkTrackTop].Estimated,'Estimativa preenche e fica marcada');

    F:=TLaserPCBForm.Create(nil);F.Position:=poDesigned;F.SetBounds(-2400,20,1240,850);F.Show;Application.ProcessMessages;
    P:=F.Project;
    Txt:='';for J:=0 to F.Menu.Items.Count-1 do for I:=0 to F.Menu.Items[J].Count-1 do Txt:=Txt+F.Menu.Items[J].Items[I].Caption+'|';
    Check((Pos('Setup...|',Txt)>0) and (Pos('Cortar a placa|',Txt)>0) and (Pos('Furar a placa|',Txt)>0) and
      (Pos('Exportar modelo 3D...|',Txt)>0) and (Pos('Gerar frente e verso...|',Txt)>0),'Menu: '+Txt);

    { sem placa: avisa e nao cria camada }
    TSuiteButton(Find('CutBoardTool')).Click;TSuiteButton(Find('DrillBoardTool')).Click;
    Check(P.OperationCount=0,'Sem placa nao ha corte');

    P.CreateBoard(80,60,2);
    F.PCBDesign.Clear;F.PCBDesign.BoardW:=80;F.PCBDesign.BoardH:=60;
    F.PCBDesign.AddComponent(Lib.Find('Resistor 0.4 pol'),20,15);F.PCBDesign.AddComponent(Lib.Find('Resistor 0.4 pol'),50,40);
    F.PCBDesign.AddWire(0,0,1,0);
    with F.PCBDesign.AddTrack(mlTopCopper,1) do begin AddPoint(20,30);AddPoint(30,30);end;
    with F.PCBDesign.AddTrack(mlBottomCopper,1) do begin AddPoint(10,25);AddPoint(25,25);end;
    F.PCBEditor.Changed;
    { os furos do componente ja vem ligados e com os valores da trilha }
    for I:=0 to F.ComponentCount-1 do if (F.Components[I] is TSuiteButton) and (Pos('Validar agora',TSuiteButton(F.Components[I]).Caption)>0) then TSuiteButton(F.Components[I]).Click;
    Op:=OpOf(lkHoleMark);
    Check((P.Drills.HoleCount=4) and (Op<>nil) and Op.Output and Op.Show and Op.Generated and not P.HolesLeftOut,'Furos do componente ligados');
    Check((Op.MarkKind=mkOutline) and (Op.Power=355) and (Op.Feed=900) and (Op.Passes=2) and (Length(Op.PathsFor(0))=4),'Furos com os valores da trilha');
    JA:=P.BuildOperationsJob;
    try
      Holes:=0;
      for J:=0 to P.Drills.HoleCount-1 do
        for I:=0 to JA.Count-1 do if JA.RawPoint(I).LaserOn then
        begin
          X:=P.Layout.Item(0).X+P.Drills.Holes[J].X-P.OriginX;Y:=P.Layout.Item(0).Y+P.Drills.Holes[J].Y-P.OriginY;
          if Sqrt(Sqr(JA.RawPoint(I).X-X)+Sqr(JA.RawPoint(I).Y-Y))<P.Drills.Tools[P.Drills.Holes[J].Tool].Diameter/2 then begin Inc(Holes);Break;end;
        end;
      Check(Holes=4,'Os 4 furos saem no trabalho: '+IntToStr(Holes));
    finally JA.Free;end;
    Snap(F,'furos');
    { projeto antigo: furos desligados e sem valores; pergunta antes de gerar }
    Asker:=TAsk.Create;F.OnAskHoles:=@Asker.Ask;
    Op.Output:=False;Op.Power:=0;Op.Feed:=0;Op.FollowTrack:=False;Op.MarkKind:=mkCenter;Asker.Answer:=mrCancel;
    for I:=0 to F.ComponentCount-1 do if (F.Components[I] is TSuiteButton) and (Pos('Salvar G-code',TSuiteButton(F.Components[I]).Caption)>0) then TSuiteButton(F.Components[I]).Click;
    Check((Asker.N=1) and not Op.Output,'Pergunta antes de gerar sem furos');
    P.IncludeHoles;P.FollowTrackValues;
    Check(Op.Output and (Op.Power=355) and (Op.MarkKind=mkOutline),'Incluir os furos do projeto antigo');
    TSuiteButton(Find('DrillBoardTool')).Click;TSuiteButton(Find('CutBoardTool')).Click;Application.ProcessMessages;
    Check((KindCount(lkHoleCut)=1) and (KindCount(lkBoardCut)=1),'Uma camada de furo e uma de corte');
    Op:=OpOf(lkBoardCut);
    Check(Op.Output and (Op.Power=1000) and (Op.Feed=150) and (Op.Passes=8),'Corte com os valores do Setup');
    Check(P.Operation(P.OperationCount-1)=Op,'Corte por ultimo');
    Op:=OpOf(lkHoleCut);
    Check(Op.Output and (Op.MarkKind=mkCutHole) and (Op.Power=900) and (Op.Feed=140) and (Op.Passes=9),'Furo com os valores do Setup');
    TSuiteButton(Find('CutBoardTool')).Click;Check(KindCount(lkBoardCut)=1,'Repetir nao duplica');
    Snap(F,'ferramentas');

    { indicar o tipo troca os valores; tipo sem valores fica em zero }
    TSuiteButton(Find('DrillBoardTool')).Click;
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkTrackBottom);TComboBox(Find('LayerKind')).OnChange(F);
    Op:=nil;for I:=0 to P.OperationCount-1 do if (P.Operation(I).Mode=cmIsolation) and (P.Operation(I).Power=450) then Op:=P.Operation(I);
    if Op=nil then for I:=0 to P.OperationCount-1 do with P.Operation(I) do Writeln(Name,' modo ',Ord(Mode),' S',Power:0:1,' F',Feed:0:1,' cobre ',CopperLayer);
    Check((Op<>nil) and (Op.Feed=800) and (Op.Process=lpDirectAblation) and (LPKindOf(P,Op)=lkTrackBottom),'Tipo Trilha (verso)');
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkTextTop);TComboBox(Find('LayerKind')).OnChange(F);
    Check((Op.Mode=cmLayerHatch) and (Op.Power=200) and (Op.Feed=1200),'Tipo Texto (frente)');
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkMask);TComboBox(Find('LayerKind')).OnChange(F);
    Check((Op.Mode=cmLayerHatch) and (LPKindOf(P,Op)=lkMask) and (Op.Power=0),'Mascara dos pads vem do projeto; sem Setup fica em zero');
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkTextTop);TComboBox(Find('LayerKind')).OnChange(F);
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkVector);TComboBox(Find('LayerKind')).OnChange(F);
    Check((Op.Power=200) and (LPKindOf(P,Op)=lkTextTop),'Tipo que a placa nao tem nao muda a camada');
    TComboBox(Find('LayerKind')).ItemIndex:=Ord(lkHoleMark);TComboBox(Find('LayerKind')).OnChange(F);
    Check(Op.FollowTrack and (Op.Power=355) and (Op.Feed=900) and (Op.MarkKind=mkCenter),'Marcar furo sem Setup usa os valores da trilha');

    { janela }
    SF:=TLaserSetupForm.CreateFor(F,Se,In_);
    TEdit(SF.FindComponent('Percent'+IntToStr(Ord(lkMask)))).Text:='30';
    Raised:=False;try SF.ReadFields;except Raised:=True;end;Check(Raised,'Potencia sem velocidade e recusada');
    TEdit(SF.FindComponent('Feed'+IntToStr(Ord(lkMask)))).Text:='700';SF.ReadFields;
    Check(SF.Setup.Defined(lkMask),'Janela le os campos');
    SF.Position:=poDesigned;SF.Left:=-2400;SF.Show;Snap(SF,'setup');SF.Free;

    { ---- frente e verso ---- }
    P.ClearOperations;TSuiteButton(Find('DrillBoardTool')).Click;P.ClearOperations;
    P.AddOperation(cmIsolation,'Isolar',1);P.AddOperation(cmDrillMarks,'Furos',6).MarkKind:=mkCutHole;P.AddOperation(cmOutline,'Corte',0);
    for I:=0 to 2 do begin Op:=P.Operation(I);Op.Power:=100*(I+1);Op.Feed:=500;Op.Passes:=1;end;
    P.Profile.SpotMM:=0.2;P.AddCopy;P.Layout.Item(1).X:=120;P.Layout.Item(1).Y:=20;P.Layout.Item(1).Rotation:=90;
    P.Layout.BedWidth:=400;P.Layout.BedHeight:=400;P.StockX:=0;P.StockWidth:=0;P.MirrorBottom:=True;P.SelectCopperLayer(1);
    Txt:=LPProjectText(P);
    L.Free;L:=LPTwoFaceProgram(P);
    Check(LPProjectText(P)=Txt,'Gerar as duas faces nao altera o projeto');
    if ParamCount>0 then L.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1))+'duas-faces.gcode');
    At:=-1;Holes:=0;
    for I:=0 to L.Count-1 do if IsProgramStop(L[I],Txt,Flip) then begin Inc(Holes);Check(Flip,'MultiCNC reconhece a troca');At:=I;end;
    Check((Holes=1) and (At>0),'Uma parada');Check((L[At-1]='G0 X0 Y0') and (L[At-2]='M5'),'Laser apagado e recuado antes da troca');
    Check(Length(L[At])<80,'Linha cabe no GRBL');
    { frente so com a isolacao; furos e corte no verso, corte por ultimo }
    for I:=0 to At do Check((Pos('S200',L[I])=0) and (Pos('S300',L[I])=0),'Frente sem furo e sem corte');
    J:=-1;Holes:=-1;
    for I:=At to L.Count-1 do begin if Pos('S200',L[I])>0 then Holes:=I;if (J<0) and (Pos('S300',L[I])>0) then J:=I;end;
    Check((Holes>0) and (J>Holes),'Furos antes do corte');
    { verso = espelho da mesa inteira em torno da chapa }
    LPStockEdges(P,Left,Width);
    Check((Abs(Left-P.Layout.Item(0).X)<1e-9) and (Abs(Left+Width-180)<1e-6),'Chapa automatica');
    MinX:=1e9;MaxX:=-1e9;
    for I:=J to L.Count-1 do if (Pos('G1',L[I])=1) and Num(L[I],'X',X) then begin MinX:=Min(MinX,X);MaxX:=Max(MaxX,X);end;
    Check((Abs(MinX-Left)<0.01) and (Abs(MaxX-Left-Width)<0.01),Format('Contorno do verso %.3f..%.3f',[MinX,MaxX]));
    { cada furo do verso cai sobre o furo da frente visto por tras }
    P.SelectCopperLayer(1);P.MirrorBottom:=False;P.Operation(0).Output:=False;P.Operation(2).Output:=False;P.GenerateOperations;
    JA:=P.BuildOperationsJob;
    try
      I:=At;Holes:=0;J:=0;
      while (I<L.Count) and (Pos('S200',L[I])=0) do Inc(I);
      while (I<L.Count) and (Pos('S300',L[I])=0) do
      begin
        if (Pos('G1',L[I])=1) and Num(L[I],'X',X) and Num(L[I],'Y',Y) then
        begin
          while (J<JA.Count) and not JA.RawPoint(J).LaserOn do Inc(J);
          Check((J<JA.Count) and (Abs(2*Left+Width-JA.RawPoint(J).X-X)<0.002) and (Abs(JA.RawPoint(J).Y-Y)<0.002),'Furo espelhado '+IntToStr(Holes));
          Inc(J);Inc(Holes);
        end;
        Inc(I);
      end;
      Check(Holes>50,'Furos conferidos: '+IntToStr(Holes));
    finally JA.Free;end;
    P.Operation(0).Output:=True;P.Operation(2).Output:=True;P.MirrorBottom:=True;
    { chapa maior: desloca o verso; fora da mesa e recusado }
    P.StockX:=2;P.StockWidth:=300;L.Free;L:=LPTwoFaceProgram(P);MinX:=1e9;MaxX:=-1e9;
    At:=0;while Pos('M0 (',L[At])<>1 do Inc(At);
    for I:=At to L.Count-1 do if (Pos('G1',L[I])=1) and Num(L[I],'X',X) then begin MinX:=Min(MinX,X);MaxX:=Max(MaxX,X);end;
    Check((Abs(MaxX-(304-Left))<0.01) and (Abs(MinX-(304-180))<0.01),Format('Chapa maior %.3f..%.3f',[MinX,MaxX]));
    P.StockWidth:=900;Raised:=False;try LPTwoFaceProgram(P).Free;except on E:Exception do Raised:=Pos('Verso',E.Message)=1;end;
    Check(Raised,'Verso fora da mesa recusado');P.StockWidth:=0;P.StockX:=0;
    P.MoveOperation(2,-1);Raised:=False;try LPTwoFaceProgram(P).Free;except Raised:=True;end;Check(Raised,'Corte antes dos furos recusado');P.MoveOperation(1,1);
    P.Operation(0).CopperLayer:=2;Raised:=False;try LPTwoFaceProgram(P).Free;except on E:Exception do Raised:=Pos('Frente',E.Message)=1;end;
    Check(Raised,'Frente vazia avisa');P.Operation(0).CopperLayer:=0;
    { fica no projeto }
    P.TwoFaces:=True;P.StockX:=3;P.StockWidth:=200;LPSaveProject(IncludeTrailingPathDelimiter(Dir)+'duas.lpcb',Lib,P);
    F.OpenFile(IncludeTrailingPathDelimiter(Dir)+'duas.lpcb');
    Check(P.TwoFaces and (P.StockX=3) and (P.StockWidth=200) and TCheckBox(Find('TwoFaces')).Checked and
      (TEdit(Find('StockWidth')).Text='200'),'Frente e verso salvo no projeto');
    for I:=0 to F.ComponentCount-1 do if (F.Components[I] is TSuiteButton) and (Pos('Validar e gerar',TSuiteButton(F.Components[I]).Caption)>0) then TSuiteButton(F.Components[I]).Click;
    F.Height:=1160;Application.ProcessMessages;Snap(F,'etapa5');
    V3:=TMPBoard3DForm.CreateFor(F,F.PCBDesign,'80.0 x 60.0 mm  /  LaserPCB',bfBareCopper);V3.Position:=poDesigned;V3.Left:=-2400;V3.Show;Application.ProcessMessages;
    At:=0;
    for I:=0 to V3.ComponentCount-1 do if V3.Components[I] is TSuiteButton then with TSuiteButton(V3.Components[I]) do
    begin
      if (Caption='Exportar 3D...') or (Caption='Fechar') then Inc(At);
      Check((Left>=0) and (Left+Width<=V3.ClientWidth),'Vista 3D: botao fora da janela: '+Caption);
    end;
    Check(At=2,'Vista 3D: exportar e fechar');Snap(V3,'vista3d');V3.Free;
    DeleteFile(IncludeTrailingPathDelimiter(Dir)+'duas.lpcb');DeleteFile(LPSetupFile);
    F.Free;Writeln('PASS: ',N,' checks (Setup, corte, furo, frente e verso)');
  except on E:Exception do begin Writeln('FAIL: ',E.Message);Halt(1);end;end;
end.
