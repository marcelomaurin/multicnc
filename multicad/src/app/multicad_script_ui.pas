unit multicad_script_ui;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, Forms;
procedure InstallMultiCADScriptMenu(AForm:TForm);
implementation
uses SysUtils, Menus, Dialogs, Controls, Process, multicad_aiconfig, multicad_textai,
  multicad_modelscript, multicad_script_cli, multicad_document, multicad_rebuild,
  multicad_mesh;
type
  TCadScriptMenu=class(TComponent)
    procedure OpenClick(Sender:TObject);
    procedure NewClick(Sender:TObject);
    procedure AIClick(Sender:TObject);
  private
    function SaveNew(const Source:string; out FileName:string):Boolean;
    procedure LaunchEditor(const FileName:string);
  end;
procedure TCadScriptMenu.LaunchEditor(const FileName:string);
var Exe,S:string; P:TProcess; I:Integer;
begin
  Exe:=GetEnvironmentVariable('MULTICAD_MNOTE2_EXE');
  if Exe='' then Exe:=IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)))+
    'MNote2'{$IFDEF WINDOWS}+'.exe'{$ENDIF};
  if not FileExists(Exe) then
    raise Exception.Create('MNote2 não localizado. Configure MULTICAD_MNOTE2_EXE. O script permanece salvo em '+FileName);
  P:=TProcess.Create(nil);
  try
    P.Executable:=Exe;
    P.Parameters.Add(ExpandFileName(FileName));
    for I:=1 to GetEnvironmentVariableCount do begin
      S:=GetEnvironmentString(I);
      if not SameText(Copy(S,1,19),'MNOTE_MULTICAD_EXE=') then
        P.Environment.Add(S);
    end;
    P.Environment.Add('MNOTE_MULTICAD_EXE='+ExpandFileName(ParamStr(0)));
    P.Execute;
  finally P.Free;end;
end;
function TCadScriptMenu.SaveNew(const Source:string; out FileName:string):Boolean;
var D:TSaveDialog; F:TStringList;
begin
  Result:=False; FileName:='';
  D:=TSaveDialog.Create(nil);
  try
    D.Title:='Salvar novo script MultiCAD';
    D.Filter:='MultiCAD Script (*.mcscript)|*.mcscript';
    D.DefaultExt:='mcscript';
    if not D.Execute then Exit;
    FileName:=ExpandFileName(D.FileName);
    if not SameText(ExtractFileExt(FileName),'.mcscript') then
      raise Exception.Create('Use a extensão .mcscript.');
    if FileExists(FileName) then raise Exception.Create('Escolha um nome novo; o script existente não será sobrescrito.');
    F:=TStringList.Create;
    try F.Text:=Source; F.SaveToFile(FileName);finally F.Free;end;
    Result:=True;
  finally D.Free;end;
end;
procedure TCadScriptMenu.OpenClick(Sender:TObject);
var D:TOpenDialog;
begin
  D:=TOpenDialog.Create(nil);
  try
    D.Title:='Editar script MultiCAD no MNote2'; D.Filter:='MultiCAD Script (*.mcscript)|*.mcscript';
    D.Options:=D.Options+[ofFileMustExist];
    if D.Execute then
      try LaunchEditor(D.FileName);except on E:Exception do ShowMessage(E.Message);end;
  finally D.Free;end;
end;
procedure TCadScriptMenu.NewClick(Sender:TObject);
var Fn:string;
begin
  try
    if SaveNew('begin'+LineEnding+'  EsbocoPlano(''superior'');'+LineEnding+
      '  Retangulo(0,0,40,20);'+LineEnding+'  Extrudar(10);'+LineEnding+'end.',Fn)
      then LaunchEditor(Fn);
  except on E:Exception do ShowMessage(E.Message);end;
end;
procedure TCadScriptMenu.AIClick(Sender:TObject);
var C:TCadAIConfig; Provider:TCadTextAIProvider; Prompt,Answer,Err,Fn,SysPrompt:string;
  Doc:TCadDocument; R:TCadRebuilder; L:TStringList; X:TCadScriptResult; I:Integer;
begin
  Prompt:='';
  if not InputQuery('Gerar script MultiCAD com IA','Descreva a peça e suas dimensões em mm:',Prompt) then Exit;
  if Trim(Prompt)='' then Exit;
  try
    C:=LoadCadAIConfig; Provider:=C.TextProvider;
    SysPrompt:='Crie uma peça paramétrica MultiCAD. Responda SOMENTE com código Pascal Script completo, sem Markdown. '+
      'Use exclusivamente os comandos do catálogo; medidas em mm, graus e ponto decimal. '+
      'Use os códigos de condição aceitos, IDs retornados pelas operações e referências explícitas. '+
      'Não use arquivos, rede, processos, APIs externas ou identificadores internos. '+
      'Não invente funções. Para extrusão simples use EsbocoPlano, Retangulo e Extrudar; para furos use esboço na face e Ponto. '+
      'As capacidades são experimentais: não use plano com quantidade maior que 1.'+LineEnding+CadScriptCapabilitiesJSON;
    if not CadTextAISend(Provider,C.TextModels[Provider],C.TextKeys[Provider],
      C.TextEndpoints[Provider],SysPrompt,Prompt,Answer,Err) then
      raise Exception.Create('Falha da IA de texto configurada: '+Err);
    Answer:=Trim(Answer);
    { Não executar texto de explicação/fences, nem alterar a peça aberta. }
    if Pos('```',Answer)>0 then raise Exception.Create('A IA retornou Markdown em vez do script. Tente novamente.');
    Doc:=TCadDocument.Create; R:=nil; L:=nil;
    try
      R:=TCadRebuilder.Create(Doc); L:=TStringList.Create;
      X:=CadRunModelScript(Answer,Doc,R,L);
      if not X.Ok then raise Exception.CreateFmt('Script rejeitado (linha %d, coluna %d): %s',[X.Line,X.Col,X.Error]);
      if R.BodyCount=0 then raise Exception.Create('O script não gerou corpo sólido.');
      for I:=0 to R.BodyCount-1 do if not R.Body(I).Mesh.CheckClosed(Err) then
        raise Exception.Create('Malha inválida: '+Err);
      if MessageDlg('Script validado em documento separado. Volume: '+FloatToStr(R.TotalVolume)+
        ' mm³. Deseja salvar o código para revisão no MNote2?',mtConfirmation,[mbYes,mbNo],0)<>mrYes then Exit;
    finally L.Free; R.Free; Doc.Free;end;
    if SaveNew(Answer,Fn) then LaunchEditor(Fn);
  except on E:Exception do ShowMessage(E.Message);end;
end;
procedure InstallMultiCADScriptMenu(AForm:TForm);
var H:TCadScriptMenu; Root,Item:TMenuItem; M:TMainMenu;
  procedure Add(const Title:string; Event:TNotifyEvent);
  begin Item:=TMenuItem.Create(Root);Item.Caption:=Title;Item.OnClick:=Event;Root.Add(Item);end;
begin
  M:=AForm.Menu;
  if M=nil then begin M:=TMainMenu.Create(AForm);AForm.Menu:=M;end;
  H:=TCadScriptMenu.Create(AForm);
  Root:=TMenuItem.Create(M);Root.Caption:='Script MultiCAD';M.Items.Add(Root);
  Add('Novo script no MNote2...',@H.NewClick);
  Add('Editar script no MNote2...',@H.OpenClick);
  Add('Gerar script com IA...',@H.AIClick);
end;
end.
