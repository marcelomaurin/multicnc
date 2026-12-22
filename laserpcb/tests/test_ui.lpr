program test_ui;
{$mode objfpc}{$H+}
uses Types, Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, ComCtrls, Menus, Graphics,
  laserpcb_main, laserpcb_project, laserpcb_projectfile, laserpcb_job, laserpcb_gcode,
  laserpcb_layertable, laserpcb_setup, laserpcb_setupform, laserpcb_boardform,
  laserpcb_powerest, laserpcb_powerform, laserpcb_referenceform, laserpcb_componentsform,
  laserpcb_testgrid, laserpcb_testgridform, laserpcb_msgtr, laserpcb_cam,
  laserpcb_drill, laserpcb_layout, laserpcb_excellon, laserpcb_gerber,
  laserpcb_raster, laserpcb_types, multisuite_controls, multisuite_i18n;
type
  TI18nRow = record PtBR, En, Ja: string; end;
  TUIWarnHelper = class
    function Ask(const Msg:string):Integer;
  end;
var F:TLaserPCBForm; DataDir, GCodePt, GCodeEn, ProjPt, ProjEn:string; N:Integer;
  I18nRows: array of TI18nRow; WarnAskCount: Integer; WarnHelper: TUIWarnHelper;
function TUIWarnHelper.Ask(const Msg:string):Integer;
begin if Msg<>'' then Inc(WarnAskCount); Result:=mrNo; end;
procedure Check(Ok:Boolean; const Msg:string);
begin if not Ok then raise Exception.Create(Msg);end;
function FindButton(C:TWinControl; const Text:string):TSuiteButton;
var I:Integer; R:TSuiteButton;
begin
  Result:=nil;
  for I:=0 to C.ControlCount-1 do
  begin
    if (C.Controls[I] is TSuiteButton) and (TSuiteButton(C.Controls[I]).Caption=Text) then Exit(TSuiteButton(C.Controls[I]));
    if C.Controls[I] is TWinControl then
    begin R:=FindButton(TWinControl(C.Controls[I]),Text);if R<>nil then Exit(R);end;
  end;
end;
procedure Click(const Text:string);
var B:TSuiteButton;
begin B:=FindButton(F,Text);Check(B<>nil,'Button missing: '+Text);B.Click;Application.ProcessMessages;end;
procedure SetField(const LabelText,Value:string);
var I,J:Integer; L:TLabel; Edit:TEdit;
begin
  for I:=0 to F.ComponentCount-1 do if F.Components[I] is TLabel then
  begin
    L:=TLabel(F.Components[I]);if L.Caption<>LabelText then Continue;
    for J:=0 to L.Parent.ControlCount-1 do if L.Parent.Controls[J] is TEdit then
    begin
      Edit:=TEdit(L.Parent.Controls[J]);
      if Edit.Top=L.Top+20 then begin Edit.Text:=Value;Exit;end;
    end;
  end;
  raise Exception.Create('Field missing: '+LabelText);
end;
function FindCombo(const Item:string):TComboBox;
var I:Integer;
begin
  Result:=nil;
  for I:=0 to F.ComponentCount-1 do
    if (F.Components[I] is TComboBox) and (TComboBox(F.Components[I]).Items.IndexOf(Item)>=0) then
      Exit(TComboBox(F.Components[I]));
end;
function FindCheck(const Text:string):TCheckBox;
var I:Integer;
begin
  for I:=0 to F.ComponentCount-1 do
    if (F.Components[I] is TCheckBox) and (TCheckBox(F.Components[I]).Caption=Text) then Exit(TCheckBox(F.Components[I]));
  raise Exception.Create('Check missing: '+Text);
end;
function LabelStarting(const Prefix:string):Boolean;
var I:Integer;
begin
  Result:=False;
  for I:=0 to F.ComponentCount-1 do
    if (F.Components[I] is TLabel) and (Pos(Prefix,TLabel(F.Components[I]).Caption)=1) then Exit(True);
end;
function Badge:string;
var I:Integer;
begin
  Result:='';
  for I:=0 to F.ComponentCount-1 do if F.Components[I] is TSuiteBadge then Exit(TSuiteBadge(F.Components[I]).Caption);
end;
procedure LoadI18nTable;
var P:string; L,Parts:TStringList; I:Integer; Line:string;
begin
  P:='laserpcb/src/app/laserpcb_i18n.txt';
  if not FileExists(P) then P:=IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)))+'..\src\app\laserpcb_i18n.txt';
  Check(FileExists(P),'laserpcb_i18n.txt not found');
  L:=TStringList.Create; Parts:=TStringList.Create;
  try
    L.LoadFromFile(P);
    SetLength(I18nRows,0);
    for I:=0 to L.Count-1 do
    begin
      Line:=Trim(L[I]);
      if (Line='') or (Line[1]='#') then Continue;
      Parts.Clear;
      while Pos(' || ',Line)>0 do
      begin
        Parts.Add(Trim(Copy(Line,1,Pos(' || ',Line)-1)));
        Delete(Line,1,Pos(' || ',Line)+3);
      end;
      Parts.Add(Trim(Line));
      if Parts.Count=11 then
      begin
        SetLength(I18nRows,Length(I18nRows)+1);
        I18nRows[High(I18nRows)].PtBR:=Parts[0];
        I18nRows[High(I18nRows)].En:=Parts[1];
        I18nRows[High(I18nRows)].Ja:=Parts[9];
      end;
    end;
    Check(Length(I18nRows)>400,'laserpcb_i18n.txt loaded too few rows');
  finally L.Free; Parts.Free; end;
end;
function IsIgnoredScreenText(const S:string):Boolean;
var V:Double;
begin
  if (S='') or (S='-') or (S='#') or (S='X') or (S='Y') or (S='S-max') or
     (S='Top') or (S='Bottom') or (S='Setup') or (S='LaserPCB') or
     (S='LaserPCB - Setup') or (S='mm/min') or (S='0') or (S='90') or (S='180') or (S='270') or
     (S='Português (Brasil)') or (S='English') or (S='日本語') or
     (Pos('LaserPCB - ',S)=1) or (Pos(' | ',S)>0) or (Pos('  -  ',S)>0) or
     (Pos('%.',S)>0) or TryStrToFloat(StringReplace(S,',','.',[rfReplaceAll]),V) then
    Exit(True);
  Result:=False;
end;
function MatchesFormatTemplate(const Candidate, Template: string): Boolean;
var
  P, CPos, NextPos: Integer;
  Rest, Lit: string;
begin
  Result := False;
  if Pos('%', Template) = 0 then Exit;
  Rest := Template;
  CPos := 1;
  while Rest <> '' do
  begin
    P := Pos('%', Rest);
    if P = 0 then
    begin
      Result := Pos(Rest, Copy(Candidate, CPos, MaxInt)) > 0;
      Exit;
    end;
    Lit := Copy(Rest, 1, P - 1);
    if Lit <> '' then
    begin
      NextPos := Pos(Lit, Copy(Candidate, CPos, MaxInt));
      if NextPos = 0 then Exit;
      CPos := CPos + NextPos - 1 + Length(Lit);
    end;
    Delete(Rest, 1, P);
    while (Rest <> '') and (Rest[1] in ['0'..'9', '.']) do Delete(Rest, 1, 1);
    if Rest <> '' then Delete(Rest, 1, 1);
  end;
  Result := True;
end;
function InI18nTable(const S:string; Lang:TSuiteLang):Boolean;
var I:Integer;
begin
  for I:=0 to High(I18nRows) do
  begin
    if ((Lang=slEnUS) and (I18nRows[I].En=S)) or ((Lang=slJaJP) and (I18nRows[I].Ja=S)) or
       ((Lang=slPtBR) and (I18nRows[I].PtBR=S)) then Exit(True);
    if (Lang<>slPtBR) and (SuiteTr(I18nRows[I].PtBR)=S) and (S<>I18nRows[I].PtBR) then Exit(True);
    if (Lang=slEnUS) and MatchesFormatTemplate(S, I18nRows[I].En) then Exit(True);
    if (Lang=slJaJP) and MatchesFormatTemplate(S, I18nRows[I].Ja) then Exit(True);
    if (Lang=slPtBR) and MatchesFormatTemplate(S, I18nRows[I].PtBR) then Exit(True);
  end;
  { Fallback: multisuite_i18n common strings }
  Result:=(S='OK') or (S='Cancel') or (S='キャンセル');
end;
procedure CheckTextItem(const S,Context:string; Lang:TSuiteLang);
var I:Integer;
begin
  if IsIgnoredScreenText(S) then Exit;
  if Lang<>slPtBR then
  begin
    for I:=0 to High(I18nRows) do
      if I18nRows[I].PtBR=S then
      begin
        if (Lang=slEnUS) and (I18nRows[I].En<>I18nRows[I].PtBR) then
          raise Exception.Create('Untranslated pt-BR in '+Context+': '+S);
        if (Lang=slJaJP) and (I18nRows[I].Ja<>I18nRows[I].PtBR) then
          raise Exception.Create('Untranslated pt-BR in '+Context+': '+S);
      end;
  end;
  if not InI18nTable(S,Lang) then
    raise Exception.Create('Missing from i18n table in '+Context+': '+S);
end;
procedure CheckControlTexts(C:TComponent; Lang:TSuiteLang; const Context:string);
var I:Integer; Ctrl:TControl; Box:TComboBox; LV:TListView; Lines:TStringList;
  procedure CheckMenu(M:TMenuItem);
  var K:Integer;
  begin
    if (M.Caption<>'') and (M.Caption<>'-') then CheckTextItem(M.Caption,Context+' menu',Lang);
    for K:=0 to M.Count-1 do CheckMenu(M.Items[K]);
  end;
begin
  if C is TSuiteHeader then Exit;
  if (C is TEdit) or (C is TMemo) or (C is TListBox) or (C is TSuiteBadge) then Exit;
  if C is TControl then
  begin
    Ctrl:=TControl(C);
    if (Ctrl is TLabel) and (Ctrl.Name<>'LayerPowerInfo') and (Ctrl.Parent<>nil) and
       (Pos('Info',Ctrl.Name)=0) and (Pos('Summary',Ctrl.Name)=0) and (Pos('Estimate',Ctrl.Name)=0) then
    begin
      if Pos(#10,Ctrl.Caption)>0 then
      begin
        Lines:=TStringList.Create;
        try
          Lines.Text:=Ctrl.Caption;
          for I:=0 to Lines.Count-1 do
            CheckTextItem(Trim(Lines[I]),Context+' label',Lang);
        finally Lines.Free; end;
      end
      else
        CheckTextItem(Ctrl.Caption,Context+' label',Lang);
    end
    else if (Ctrl is TSuiteButton) or (Ctrl is TCheckBox) or (Ctrl is TButton) then
      CheckTextItem(Ctrl.Caption,Context+' btn/chk',Lang)
    else if Ctrl is TTabSheet then
      CheckTextItem(TTabSheet(Ctrl).Caption,Context+' tab',Lang)
    else if Ctrl is TComboBox then
    begin
      Box:=TComboBox(Ctrl);
      if (Box.Name<>'CopperSide') and (Box.Name<>'OperationCopper') and (Box.Name<>'DesignGroup') and
         (Box.Name<>'ComponentCategory') and (Box.Name<>'ComponentRotation') and (Box.Name<>'ComponentFace') and
         (Box.Items.IndexOf('Top')<0) then
        for I:=0 to Box.Items.Count-1 do
          CheckTextItem(Box.Items[I],Context+' combo',Lang);
    end
    else if Ctrl is TListView then
    begin
      LV:=TListView(Ctrl);
      for I:=0 to LV.Columns.Count-1 do
        CheckTextItem(LV.Columns[I].Caption,Context+' col',Lang);
    end;
  end;
  if C is TMainMenu then
    for I:=0 to TMainMenu(C).Items.Count-1 do CheckMenu(TMainMenu(C).Items[I]);
  for I:=0 to C.ComponentCount-1 do CheckControlTexts(C.Components[I],Lang,Context);
  if C is TWinControl then
    for I:=0 to TWinControl(C).ControlCount-1 do
      if TWinControl(C).Controls[I].Owner<>C then
        CheckControlTexts(TWinControl(C).Controls[I],Lang,Context);
end;
procedure CheckAllDialogs(Lang:TSuiteLang; const Tag:string);
var SF:TLaserSetupForm; BF:TPCBBoardForm; PF:TLaserPowerForm; RF:TLaserReferenceForm;
  CF:TLPComponentsForm; TF:TLaserTestGridForm; Setup:TLPSetup; EstIn:TLPEstimateInput;
begin
  Setup:=TLPSetup.Create; EstIn:=Default(TLPEstimateInput); EstIn.OpticalW:=5; EstIn.SpotMM:=0.1; EstIn.CopperUM:=35; EstIn.BoardMM:=1.6; EstIn.MaxFeed:=6000;
  SF:=TLaserSetupForm.CreateFor(F,Setup,EstIn);
  try CheckControlTexts(SF,Lang,Tag+'/Setup'); finally SF.Free; Setup.Free; end;
  BF:=TPCBBoardForm.Create(F);
  try BF.Configure(F.Project); CheckControlTexts(BF,Lang,Tag+'/Board'); finally BF.Free; end;
  PF:=TLaserPowerForm.Create(F);
  try PF.Configure(EstIn,ekPaint); CheckControlTexts(PF,Lang,Tag+'/Power'); finally PF.Free; end;
  RF:=TLaserReferenceForm.Create(F);
  try RF.Configure(5); CheckControlTexts(RF,Lang,Tag+'/Reference'); finally RF.Free; end;
  CF:=TLPComponentsForm.CreateFor(F,F.Project);
  try CheckControlTexts(CF,Lang,Tag+'/Components'); finally CF.Free; end;
  TF:=TLaserTestGridForm.Create(F);
  try TF.Configure(LPDefaultTestGrid,0.1,35,1.6,0,0); CheckControlTexts(TF,Lang,Tag+'/TestGrid'); finally TF.Free; end;
end;
procedure CheckLanguageRoundtrip;
var Job:TLaserPCBJob; TmpGCode:string; SL:TStringList;
  procedure ExportNow(out GCode, Proj:string);
  begin
    F.Project.GenerateOperations;
    Job:=F.Project.BuildOperationsJob;
    try
      TLaserGCodeExporter.ExportJob(Job,TmpGCode);
      SL.LoadFromFile(TmpGCode);
      GCode:=SL.Text;
    finally Job.Free; end;
    Proj:=LPProjectText(F.Project);
  end;
begin
  LoadI18nTable;
  TmpGCode:=IncludeTrailingPathDelimiter(GetTempDir)+'laserpcb_i18n_test.gcode';
  SL:=TStringList.Create;
  try
    ExportNow(GCodePt, ProjPt);
    { English }
    SuiteSetLang(slEnUS, False); F.RefreshLanguage; Application.ProcessMessages;
    Check(FindButton(F,'1  Board')<>nil,'English nav button missing');
    Check(FindButton(F,'Validate')<>nil,'English Validate button missing');
    Click('1  Board'); CheckControlTexts(F,slEnUS,'en/Page0');
    Click(SuiteTr('2  Posicionar componentes')); CheckControlTexts(F,slEnUS,'en/Page1');
    Click(SuiteTr('3  Trilhas')); CheckControlTexts(F,slEnUS,'en/Page2');
    Click('4  Layers and laser'); CheckControlTexts(F,slEnUS,'en/Page3');
    Click('5  Validate and generate'); CheckControlTexts(F,slEnUS,'en/Page4');
    CheckAllDialogs(slEnUS,'en');
    ExportNow(GCodeEn, ProjEn);
    Check(GCodePt=GCodeEn,'G-code changed between pt-BR and en');
    Check(ProjPt=ProjEn,'Project text changed between pt-BR and en');
    { camadas criadas em outro idioma: o nome vai para o projeto em portugues }
    N:=F.Project.OperationCount;
    Click(SuiteTr('Nova camada'));
    Check(F.Project.Operation(N).Name='Nova camada','new layer name in project: '+F.Project.Operation(N).Name);
    Click(SuiteTr('Excluir camada'));
    Click(SuiteTr('Marcar centros a laser'));
    Check(F.Project.Operation(F.Project.OperationCount-1).Name='Marcacao dos centros','hole layer name in project');
    Click(SuiteTr('Excluir camada'));
    Check(F.Project.OperationCount=N,'test layers removed');
    { estado posto durante o uso acompanha a troca de idioma }
    Check(Badge=SuiteTr('Alteracoes pendentes'),'English badge: '+Badge);
    { Japanese }
    SuiteSetLang(slJaJP, False); F.RefreshLanguage; Application.ProcessMessages;
    Check(FindButton(F,'1  基板')<>nil,'Japanese nav button missing');
    Check((Badge=SuiteTr('Alteracoes pendentes')) and (Badge<>'Alteracoes pendentes'),'Japanese badge: '+Badge);
    Click('1  基板'); CheckControlTexts(F,slJaJP,'ja/Page0');
    Click(SuiteTr('2  Posicionar componentes')); CheckControlTexts(F,slJaJP,'ja/Page1');
    Click(SuiteTr('3  Trilhas')); CheckControlTexts(F,slJaJP,'ja/Page2');
    Click('4  層とレーザー'); CheckControlTexts(F,slJaJP,'ja/Page3');
    Click('5  検証と生成'); CheckControlTexts(F,slJaJP,'ja/Page4');
    CheckAllDialogs(slJaJP,'ja');
    { Back to Portuguese }
    SuiteSetLang(slPtBR, False); F.RefreshLanguage; Application.ProcessMessages;
    Check(FindButton(F,'1  Placa')<>nil,'Portuguese nav button not restored');
    Check(Badge='Alteracoes pendentes','Portuguese badge: '+Badge);
    Check(FindButton(F,'Validar')<>nil,'Portuguese Validate button not restored');
    Check(FindButton(F,'Gerar G-code')<>nil,'Portuguese Export button not restored');
  finally
    DeleteFile(TmpGCode);
    SL.Free;
  end;
end;
procedure Snapshot(const Name:string);
var B:TBitmap; OutDir:string;
begin
  if ParamCount=0 then Exit;
  OutDir:=IncludeTrailingPathDelimiter(ParamStr(1));ForceDirectories(OutDir);
  Application.ProcessMessages;B:=F.GetFormImage;
  try B.SaveToFile(OutDir+Name+'.bmp');finally B.Free;end;
end;
procedure CheckCopperRendering;
var Image:TBitmap; Origin:TPoint; X,Y,Count:Integer;
begin
  Application.ProcessMessages; Image:=F.GetFormImage;
  try
    Origin:=F.ScreenToClient(F.Preview.ClientToScreen(Point(0,0))); Count:=0;
    Y:=Origin.Y+8;
    while Y<Origin.Y+F.Preview.ClientHeight-8 do
    begin
      X:=Origin.X+8;
      while X<Origin.X+F.Preview.ClientWidth-8 do
      begin
        if ColorToRGB(Image.Canvas.Pixels[X,Y])=RGBToColor(205,72,62) then Inc(Count);
        Inc(X,8);
      end;
      Inc(Y,8);
    end;
    Check(Count>100,'Copper bitmap pixel layout is incorrect');
  finally Image.Free;end;
end;
{ Todas as mensagens criadas no nucleo (origem, mensagem de exemplo e partes
  fixas), nos 11 idiomas: tem de mudar, sem sobra em portugues e sem perder
  nome nem numero. }
procedure CheckAllCoreMessages;
var L: TStringList; Lang: TSuiteLang; I, K, Bad: Integer; A, Parts: TStringArray; T, Why: string;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(DataDir+'mensagens_nucleo.txt');
    Check(L.Count >= 150,'core message list is short');
    Bad := 0;
    for Lang := Low(TSuiteLang) to High(TSuiteLang) do
    begin
      SuiteSetLang(Lang, False);
      for I := 0 to L.Count-1 do
      begin
        A := L[I].Split([#9]);
        if Length(A) < 3 then Continue;
        T := LPTrBackendMessage(A[1]); Why := '';
        if Lang = slPtBR then
        begin
          if T <> A[1] then Why := 'mudou em portugues';
        end
        else
        begin
          { algumas frases sao iguais em portugues e em espanhol }
          if (T = A[1]) and (Lang <> slEsES) then Why := 'sem traducao';
          Parts := A[2].Split(['|']);
          if (Why = '') and (Lang in [slEnUS,slJaJP]) then
            for K := 0 to High(Parts) do
              if (Parts[K] <> '') and (Pos(Parts[K],T) > 0) then Why := 'sobra em portugues';
          if (Pos('XQ1',A[1]) > 0) and (Pos('XQ1',T) = 0) then Why := 'perdeu o nome';
          if (Pos('0.123',A[1]) > 0) and (Pos('0.123',T) = 0) then Why := 'perdeu o numero';
        end;
        if Why <> '' then begin Inc(Bad); Writeln('  ',Ord(Lang),' ',Why,' [',A[0],'] ',A[1],' => ',T); end;
      end;
    end;
    SuiteSetLang(slPtBR, False);
    Check(Bad = 0,IntToStr(Bad)+' core messages with translation problems');
  finally L.Free; end;
end;
{ Trocar o idioma so muda texto: nao le os campos nem refaz trajetorias. }
procedure CheckLanguageKeepsWork;
var Est, Sum: TLabel; Old: string; Spot: Double;
begin
  Click('4  Camadas e laser'); Click('Atualizar trajetorias');
  Est := TLabel(F.FindComponent('EstimateLabel')); Sum := TLabel(F.FindComponent('SummaryLabel'));
  Check((Est <> nil) and (Est.Caption <> ''),'estimate shown');
  Old := Est.Caption; Spot := F.Project.Profile.SpotMM;
  SuiteSetLang(slEnUS, False); F.RefreshLanguage; Application.ProcessMessages;
  Check((Est.Caption <> Old) and (Est.Caption <> ''),'estimate follows the language');
  SuiteSetLang(slPtBR, False); F.RefreshLanguage; Application.ProcessMessages;
  Check(Est.Caption = Old,'estimate back in Portuguese: '+Old+' => '+Est.Caption);
  { campo invalido: as trajetorias ja foram descartadas ao digitar }
  SetField('Diametro calibrado do feixe (mm)','abc');
  try
    SuiteSetLang(slEnUS, False); F.RefreshLanguage; Application.ProcessMessages;
  except on E: Exception do Check(False,'language change read an invalid field: '+E.Message); end;
  Check(Est.Caption = '','no estimate without paths: '+Est.Caption);
  if Sum <> nil then Check(Sum.Caption = SuiteTr('Atualize as trajetorias para ver o resumo.'),'summary asks to update');
  Check(F.Project.Profile.SpotMM = Spot,'language change altered the project');
  SuiteSetLang(slPtBR, False); F.RefreshLanguage; Application.ProcessMessages;
  SetField('Diametro calibrado do feixe (mm)','0.2');
end;
procedure CheckBackendMessagesI18n(Form: TLaserPCBForm);
const
  SampleMsgs: array[0..5] of string = (
    'Trabalho inexistente',
    'C01 Trilhas: potencia nao calibrada',
    'Abertura D12 nao definida',
    'Arquivo nao encontrado: teste.gbr',
    'Parametros de isolacao invalidos',
    'U1 colide com U2'
  );
var
  Lang: TSuiteLang;
  I: Integer;
  T, RawMsg: string;
  Msk: TLPMask;
  DP: TLPDrillPlan;
  DF: TLPDrillFile;
  GJob: TLaserPCBJob;
  procedure AssertErrTranslated(const Folder, Msg: string; L: TSuiteLang);
  var Tr: string;
  begin
    Tr := LPTrBackendMessage(Msg);
    Check((Tr <> '') and (Tr <> Msg), Format('Erro de %s nao traduzido em %d: %s', [Folder, Ord(L), Msg]));
  end;
begin
  { 1. Percorre a tabela de mensagens nos 11 idiomas }
  for Lang := Low(TSuiteLang) to High(TSuiteLang) do
  begin
    SuiteSetLang(Lang, False);
    for I := Low(SampleMsgs) to High(SampleMsgs) do
    begin
      T := LPTrBackendMessage(SampleMsgs[I]);
      Check(T <> '', 'Mensagem vazia ao traduzir');
      if Lang <> slPtBR then
        Check(T <> SampleMsgs[I], Format('Mensagem nao traduzida no idioma %d: %s', [Ord(Lang), SampleMsgs[I]]));
    end;
  end;

  { 2. Provoca pelo menos um erro real de cada pasta em ingles e em japones }
  for I := 0 to 1 do
  begin
    if I = 0 then Lang := slEnUS else Lang := slJaJP;
    SuiteSetLang(Lang, False);
    Form.RefreshLanguage;
    Application.ProcessMessages;

    { core }
    RawMsg := '';
    try Form.Project.ImportFile('nao_existe_l4_test.gbr'); except on E: Exception do RawMsg := E.Message; end;
    AssertErrTranslated('core', RawMsg, Lang);

    { cam }
    RawMsg := '';
    Msk := nil;
    try
      Msk := TLPMask.Create(Form.Project.CopperMask.Area, 0);
    except on E: Exception do RawMsg := E.Message;
    end;
    Msk.Free;
    AssertErrTranslated('cam', RawMsg, Lang);

    { drill }
    RawMsg := '';
    DP := TLPDrillPlan.Create;
    try
      try DP.LaserMarks(Low(TLPMarkKind), 1, 0, 0.01); except on E: Exception do RawMsg := E.Message; end;
    finally DP.Free; end;
    AssertErrTranslated('drill', RawMsg, Lang);

    { export }
    RawMsg := '';
    GJob := nil;
    try TLaserGCodeExporter.ExportJob(GJob, 'out.gcode'); except on E: Exception do RawMsg := E.Message; end;
    AssertErrTranslated('export', RawMsg, Lang);

    { import }
    RawMsg := '';
    DF := TLPDrillFile.Create;
    try
      TLPExcellonReader.LoadFromString('X1000Y1000', DF);
      if DF.Warnings.Count > 0 then RawMsg := DF.Warnings[0];
    finally DF.Free; end;
    AssertErrTranslated('import', RawMsg, Lang);

    { layout }
    RawMsg := '';
    try Form.Project.Layout.AddKeepOut(0, 0, 0, 0); except on E: Exception do RawMsg := E.Message; end;
    AssertErrTranslated('layout', RawMsg, Lang);
  end;

  SuiteSetLang(slPtBR, False);
  Form.RefreshLanguage;
  Application.ProcessMessages;
end;
begin
  try
  DataDir:='laserpcb/tests/data/';
  if not FileExists(DataDir+'demo-F_Cu.gtl') then
    DataDir:=IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)))+'data'+PathDelim;
  Application.Initialize;
  SuiteSetLang(slPtBR, False);
  F:=TLaserPCBForm.Create(Application);
  try
    F.Show;Application.ProcessMessages;
    F.OpenFile(DataDir+'demo-F_Cu.gtl');F.OpenFile(DataDir+'demo-B_Cu.gbl');
    F.OpenFile(DataDir+'demo-Edge_Cuts.gm1');F.OpenFile(DataDir+'demo-F_Mask.gts');
    F.OpenFile(DataDir+'demo-F_Silkscreen.gto');F.OpenFile(DataDir+'demo-PTH.drl');
    F.OpenFile(DataDir+'demo-NPTH-slot.drl');
    SetField('Potencia calibrada (S)','250');SetField('Velocidade calibrada (mm/min)','600');
    SetField('Diametro calibrado do feixe (mm)','0.2');
    Click('4  Camadas e laser');
    Check(F.Project.OperationCount>=4,'UI default layers');
    Click('Atualizar trajetorias');
    Check(F.Project.Operation(0).Generated,'UI CAM not generated');
    Check(F.Project.CopperMask.CountSet>0,'UI copper preview empty');CheckCopperRendering;
    Snapshot('process');
    Click('Validar');Check(Badge='Trabalho valido','UI validation: '+Badge);Snapshot('validated');
    Click('1  Placa');Click('Duplicar');Click('Distribuir placas');
    Check(F.Project.Layout.Count=2,'UI copies');
    Click('Girar 90 graus');Check(F.Project.Layout.Item(1).Rotation=90,'UI rotate');
    SetField('Escala X','0');Click('Aplicar posicao');
    Check(F.Project.Layout.Item(1).ScaleX=1,'invalid scale mutated model');
    SetField('Escala X','1');Snapshot('position');
    Click('4  Camadas e laser');
    Check(FindButton(F,'Marcar centros a laser')<>nil,'Laser hole marking available');
    Check(FindButton(F,'Aneis para corte a laser')<>nil,'Laser hole paths available');
    Check(FindButton(F,'Gerar furacao (Router)')=nil,'Router drilling removed from laser UI');
    Snapshot('laser-holes');
    Click('4  Camadas e laser');FindCombo('Marcar furos (laser)').ItemIndex:=4;
    Click('Atualizar trajetorias');
    Check(F.Project.Operation(0).Mode=cmDrillMarks,'UI layer mode from editor');
    Check(Length(F.Project.Operation(0).ItemPaths[0])=F.Project.Drills.HoleCount,'UI drill marks');
    Snapshot('marks');FindCombo('Marcar furos (laser)').ItemIndex:=1;Click('Atualizar trajetorias');
    Check(F.Project.Operation(0).Mode=cmIsolation,'UI layer back to isolation');
    N:=F.Project.OperationCount;Click('Nova camada');
    Check(F.Project.OperationCount=N+1,'UI new layer');
    Check(F.Project.Operation(N).Power=0,'UI new layer uncalibrated');
    Click('Excluir camada');Check(F.Project.OperationCount=N,'UI delete layer');
    F.Width:=1040;F.Height:=680;Application.ProcessMessages;
    Check(FindButton(F,'Gerar G-code').Left>=0,'export button offscreen');
    Check(FindButton(F,'Abrir no MultiCNC').BoundsRect.Right<=FindButton(F,'Abrir no MultiCNC').Parent.ClientWidth,'send button offscreen');
    Snapshot('minimum');
    { Valida a velocidade de uma operacao com Saida ligada. O contorno
      selecionado apos excluir a camada nova continua com Saida desligada. }
    for N:=0 to F.ComponentCount-1 do if F.Components[N] is TLPLayerTable then
    begin
      TLPLayerTable(F.Components[N]).Selected:=0;
      TLPLayerTable(F.Components[N]).OnSelectLayer(F.Components[N],0);
    end;
    SetField('Velocidade calibrada (mm/min)','0');Click('Validar');
    Check(Badge<>'Trabalho valido','UI accepted uncalibrated speed');
    SetField('Velocidade calibrada (mm/min)','600');
    CheckLanguageRoundtrip;
    { L3: aviso nao bloqueante pede confirmacao antes de gerar }
    WarnAskCount:=0;
    WarnHelper:=TUIWarnHelper.Create;
    try
      F.Project.Drills.Warnings.Add('Ferramenta T99 sem diametro');
      F.OnAskWarnings:=@WarnHelper.Ask;
      Click('Gerar G-code');
      Check(WarnAskCount=1,'ExportClick asked confirmation on non-blocking warning');
      F.OnAskWarnings:=nil;
    finally WarnHelper.Free; end;

    { L4: tabela de mensagens nos 11 idiomas + erros reais das 6 pastas em en e ja }
    CheckBackendMessagesI18n(F);
    CheckLanguageKeepsWork;
    CheckAllCoreMessages;
    Writeln('PASS: native UI import, layers, CAM, preview, validation, copies, rotation, drilling, marks, invalid parameters, minimum size, i18n (en/ja/pt-BR)');
  finally F.Free;end;
  except on E:Exception do begin Writeln('FAIL: ',E.Message);Halt(1);end;end;
end.
