program test_multiproject_links;
{$mode objfpc}{$H+}
{ cwstring: sem ela, programa sem janela no Linux rele em dobro os acentos do JSON }
uses {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, fpjson, aitaskgraph, multiproject_types,
  multiproject_document, multiproject_json, multiproject_states,
  multiproject_kinds, multiproject_artifacts, multiproject_checks,
  multiproject_taskctx, multiproject_sheet, multiproject_sheet_samples, multiproject_ai_contract, multiproject_rules, multisuite_context, multisuite_launcher, multisuite_taskrefs,
  multisuite_gcode_writer, multicad_document, multicad_rebuild, multicad_sketch,
  makepcb_model, makepcb_library, makepcb_gerber, multisuite_cxdlp, multisuite_taskresult;
var Passed: Integer; Root: string;
procedure Check(B: Boolean; const Msg: string);
begin if not B then raise Exception.Create(Msg); Inc(Passed); end;
procedure WriteText(const FN, S: string);
var L: TStringList;
begin L:=TStringList.Create; try L.Text:=S; L.SaveToFile(FN); finally L.Free; end; end;
procedure TestLinks;
var P,Q: TPJProject; A,B,C: TPJTask; O: TJSONObject; Args: TStringList;
    Ctx: TSuiteContext; Why, ProjectFile, FN: string; Verified: Boolean;
    W: TSuiteGCodeWriter; H: TSuiteGCodeHeader; L: TStringList; Lag: TAITaskLag;
begin
  ProjectFile:=Root+'projeto.mproj'; FN:=Root+'laser.gcode';
  P:=TPJProject.Create; Q:=TPJProject.Create;
  try
    A:=P.AddTask('',tkLaserCut,'Corte','Corte');
    B:=P.AddTask('',tkGeneral,'Montar','Montar');
    C:=P.AddTask('',tkGeneral,'Testar','Testar');
    Lag:=Default(TAITaskLag);
    Check(P.AddLink(A.Id,B.Id,atlFS,Lag,True,Why),'link A B');
    Check(P.AddLink(B.Id,C.Id,atlFS,Lag,True,Why),'link B C');
    Check(not CanSetState(P,A.Id,tsDone,Why),'sem artefato nao conclui');
    W:=TSuiteGCodeWriter.Create(5); H:=SuiteEmptyHeader; H.Machine:='laser'; H.Origin:='LaserArt';
    try W.RapidZ(5); W.Rapid(0,0); W.Feed(1,1,0,500); L:=W.Build(H);
      try L.SaveToFile(FN); finally L.Free; end;
    finally W.Free; end;
    Check(not PJCheckArtifact(tkPrint3D,FN,Verified,Why) and (Pos('MS-MACHINE',Why)>0),'laser recusado na impressora');
    Check(PJCheckArtifact(tkLaserCut,FN,Verified,Why) and Verified,'laser valido: '+Why);
    PJLinkArtifact(P,A,ProjectFile,FN);
    Check(PJRefreshArtifacts(P,ProjectFile,True,Why),'detecta arquivo');
    Check(A.Artifact.Status='valid','status valido');
    Check(SetTaskState(P,A.Id,tsDone,Why),'conclui com artefato valido: '+Why);
    PJRefreshArtifacts(P,ProjectFile,True,Why);
    P.MarkSaved;
    Check(not PJRefreshArtifacts(P,ProjectFile,False,Why),'sem mudanca nao atualiza');
    Check(not P.Modified,'poll sem mudanca nao suja documento');
    Check(not PJRefreshArtifacts(P,ProjectFile,True,Why) and not P.Modified,'conferencia sem mudanca preserva historico');
    WriteText(Root+'datasheet.pdf','documento de teste');
    PJAddTaskDocument(P,B,ProjectFile,Root+'datasheet.pdf');
    PJAddTaskDocument(P,B,ProjectFile,Root+'datasheet.pdf');
    O:=PJTaskContext(P,B,ProjectFile,Root+'montagem.massembly');
    try Check(O.Arrays['inputs'].Count=1,'contexto inclui entrada');
      Check(O.Arrays['inputs'].Strings[0]='laser.gcode','caminho relativo ao contexto');
      Check(O.Arrays['references'].Count=2,'documento e artefato sem duplicacao');
      Check(O.Arrays['references'].Objects[0].Get('path','')='datasheet.pdf','documento relativo');
      Check(O.Arrays['references'].Objects[0].Get('available',False),'documento disponivel');
    finally O.Free; end;
    PJWriteTaskContext(P,B,ProjectFile,Root+'montagem.massembly');
    Check(FileExists(Root+'montagem.massembly.task.json'),'grava contexto');
    L:=TStringList.Create;
    try
      SuiteTaskInputs(Root+'montagem.massembly.task.json',['.gcode'],L);
      Check((L.Count=1) and (L[0]=FN),'receptor resolve arquivos de entrada');
      SuiteTaskInputs(Root+'montagem.massembly.task.json',['.pdf'],L);
      Check(L.Count=0,'documento nao e importado sem solicitacao');
      SuiteTaskInputs(Root+'montagem.massembly.task.json',['.pdf'],L,True);
      Check((L.Count=1) and (L[0]=Root+'datasheet.pdf'),'documento relacionado pode ser selecionado');
    finally L.Free; end;
    Args:=TSuiteLauncher.BuildArguments(Root,Root+'novo arquivo.mcad',Root+'novo arquivo.mcad.task.json',True);
    try
      Check((Args.Count=6) and (Args[2]='--new') and (Args[4]='--task'),'argumentos --new/--task');
      Check(Args[3]=Root+'novo arquivo.mcad','espacos preservados');
    finally Args.Free; end;
    Args:=TSuiteLauncher.BuildArguments(Root,FN,'',False);
    try Check((Args.Count=4) and (Args[2]='--file'),'arquivo existente usa --file'); finally Args.Free; end;
    Ctx:=ParseSuiteContext(['--project',Root,'--new',Root+'novo.mcad','--task',Root+'novo.task.json']);
    Check((Ctx.NewFileName=Root+'novo.mcad') and (Ctx.TaskFile=Root+'novo.task.json'),'leitura do contexto');
    Ctx:=ParseSuiteContext(['--new',Root+'novo.mcad','--file',FN]);
    Check((Ctx.NewFileName='') and (Ctx.FileName=FN),'--file tem precedencia');
    Ctx:=ParseSuiteContext(['--new','--task',Root+'a.json']);
    Check((Ctx.NewFileName='') and (Ctx.TaskFile=Root+'a.json'),'argumento ausente nao consome opcao');
    ProjectFromJSONText(Q,ProjectToJSONText(P));
    Check((Q[0].Artifact.Hash=A.Artifact.Hash) and (Q[0].Artifact.Path='laser.gcode'),'artefato persiste');
    L:=TStringList.Create;
    try L.LoadFromFile(FN); L.Add('; changed'); L.SaveToFile(FN); finally L.Free; end;
    Check(PJRefreshArtifacts(P,ProjectFile,True,Why),'detecta alteracao');
    Check((A.State=tsReview) and (B.State=tsOutdated),'revisao e sucessora desatualizada');
    Check(C.State=tsOutdated,'propaga por toda a cadeia');
    Check(P.Undo,'desfaz conferencia');
    A:=P[0]; B:=P[1];
    Check((A.State=tsDone) and (B.State<>tsOutdated),'desfaz estado e hash juntos');
    DeleteFile(FN);
    Check(PJRefreshArtifacts(P,ProjectFile,True,Why) and (A.Artifact.Status='none'),'arquivo removido perde validade');
    Check(not CanSetState(P,A.Id,tsReview,Why),'arquivo removido nao fica pronto');
    WriteText(Root+'bad.mcad','{"format":"multicad", "features": []}');
    Check(not PJCheckArtifact(tkPart,Root+'bad.mcad',Verified,Why),'peca vazia recusada');
    WriteText(Root+'bad.mpcb','{');
    Check(not PJCheckArtifact(tkElectronics,Root+'bad.mpcb',Verified,Why),'JSON invalido recusado');
    WriteText(Root+'pending.massembly','{}');
    Check(not PJCheckArtifact(tkAssembly,Root+'pending.massembly',Verified,Why),'montagem vazia recusada');
    WriteText(Root+'pending.massembly','{"schema_version":"1.0","components":[{"id":"A"}],"wires":[],"relations":[]}');
    Check(PJCheckArtifact(tkAssembly,Root+'pending.massembly',Verified,Why) and Verified,'montagem estruturalmente valida');
    WriteText(Root+'pending.massembly','{"schema_version":"1.0","components":[{"id":"A"}],"wires":[],"relations":[{"a":"A","b":"B"}]}');
    Check(not PJCheckArtifact(tkAssembly,Root+'pending.massembly',Verified,Why),'referencia inexistente recusada');
    WriteText(Root+'study.mphys','{"format":1,"app":"MultiPhysics","parts":[{"id":"A"}],"boundary_conditions":[],"settings":{"physics":[0]}}');
    Check(PJCheckArtifact(tkValidation,Root+'study.mphys',Verified,Why) and Verified,'estrutura do estudo conferida');
    B:=P.AddTask('',tkValidation,'Estudo','Estudo');
    PJLinkArtifact(P,B,ProjectFile,Root+'study.mphys');
    PJRefreshArtifacts(P,ProjectFile,True,Why);
    Check(not CanSetState(P,B.Id,tsDone,Why),'estudo nao conclui sem criterio e evidencia');
    B.AddCriterion('F1','Resultado dentro do limite'); B.FuncSpec[0].State:=csPassed;
    Check(not CanSetState(P,B.Id,tsDone,Why),'estudo nao conclui sem evidencia');
    B.FuncSpec[0].Evidence:='Resultado conferido manualmente';
    Check(CanSetState(P,B.Id,tsDone,Why),'estudo com evidencia e criterio aprovado');
    Check(PJArtifactFile(B,'')='','caminho relativo sem raiz nao usa diretorio corrente');
  finally Q.Free; P.Free; end;
end;
procedure TestAIPlan;
const Prefix = '{"format":"MultiProject.AIPlan","schema_version":1,"objective_ref":"",'+
  '"tasks":[{"ref":"a","parent_ref":"","name":"Carcaca","short":"Modelar","long":"","kind":"part","process":"print3d","duration":"8h","tech_spec":{"items":[{"key":"material","value":"PETG","unit":""}],"text":""},"func_spec":["Conferir dimensoes"],"deadline":"2027-01-15","document_refs":["PROJECT:D1"],"resource_requests":[{"resource_id":"","name":"PETG","kind":"material","unit":"kg","amount":0.3},{"resource_id":"","name":"PAPEL: Projetista","kind":"person","unit":"","amount":0.5}]},'+
  '{"ref":"b","parent_ref":"","name":"Conferir","short":"Validar","long":"","kind":"general","process":"none","duration":"1h","tech_spec":{"items":[],"text":""},"func_spec":[]}],"links":[';
  Edge = '{"from_ref":"a","to_ref":"b","type":"FS","lag":"0h","artifact":true}';
  Back = '{"from_ref":"b","to_ref":"a","type":"FS","lag":"0h","artifact":false}';
  Suffix = '],"notes":"estimativa inicial"}';
var P: TPJProject; Why, Snapshot: string;
begin
  P:=TPJProject.Create;
  try
    P.ObjectiveShort:='Criar componente';
    if P.Raw=nil then P.Raw:=TJSONObject.Create;
    P.Raw.Add('attachments',TJSONArray.Create(['documentos/especificacao.pdf']));
    Check(Pos('especificacao.pdf',PJAIPlanPrompt(P))>0,'catalogo inclui nome do documento');
    Check(Pos('documentos/especificacao.pdf',PJAIPlanPrompt(P))=0,'prompt omite caminho completo');
    Snapshot:=ProjectToJSONText(P);
    Check(PJImportAIPlan(P,Prefix+Edge+','+Back+Suffix,'mock',Why)<0,'IA recusa ciclo');
    Check(ProjectToJSONText(P)=Snapshot,'IA recusada nao altera projeto');
    Check(PJImportAIPlan(P,StringReplace(Prefix,'PROJECT:D1','PROJECT:D999',[])+Edge+Suffix,'mock',Why)<0,'IA recusa documento inventado');
    Check(ProjectToJSONText(P)=Snapshot,'referencia invalida nao altera projeto');
    Check(PJImportAIPlan(P,Prefix+Edge+Suffix,'mock',Why)=2,'IA aceita plano valido: '+Why);
    Check((P.Count=2) and (P.LinkCount=1) and (P[0].State=tsSuggested) and
      (P[0].Origin.By='ai') and P[0].Duration.Estimated,'IA propoe sem executar');
    Check(P[0].Raw.Arrays['attachments'].Strings[0]='documentos/especificacao.pdf','referencia real vinculada a sugestao');
    Check((P.ResourceCount=0) and (P.AssignmentCount=0),'recursos IA aguardam aceite');
    Check(P[0].Deadline=EncodeDate(2027,1,15),'prazo sugerido');
    Check(PJDecideSuggestions(P,[P[0].Id],True,Why),'aceita recursos propostos: '+Why);
    Check((P.ResourceCount=2) and (P.AssignmentCount=2),'material e papel criados no aceite');
    Check((P.Assignments[0].Source='ai') and (Abs(P.Assignments[0].Quantity-0.3)<1E-8),'quantidade material com origem IA');
    Check(P.Undo and (P.ResourceCount=0) and (P[0].State=tsSuggested),'desfaz recursos e aceite juntos');
    Check(P.Undo and (P.Count=0),'plano IA pode ser desfeito como uma operacao');
  finally P.Free; end;
end;
procedure TestDocuments;
var PCB: TMPDocument; Lib: TMPLibrary; Files: TStringList;
    CAD: TCadDocument; Sketch: TCadSketch;
    Opt: TMPFabOptions; Verified: Boolean; Why, FN: string;
begin
  CAD:=TCadDocument.Create;
  try
    Sketch:=CAD.AddSketch('plane:1'); Sketch.AddRectangle(0,0,20,10);
    CAD.AddExtrude(Sketch.Id,5); FN:=Root+'peca.mcad';
    if not CAD.SaveToFile(FN,Why) then raise Exception.Create(Why);
  finally CAD.Free; end;
    Check(PJCheckArtifact(tkPart,FN,Verified,Why) and Verified,
      'peca real reconstruida: '+Why);
  PCB:=TMPDocument.Create; Files:=TStringList.Create;
  try
    PCB.Name:='Placa teste'; Lib:=MakePCBLibrary;
    PCB.AddComponent(Lib.Item(0),20,20);
    FN:=Root+'placa.mpcb'; PCB.SaveToFile(FN);
    Check(not PJCheckArtifact(tkElectronics,FN,Verified,Why),'sem Gerber nao aprova');
    Opt:=MPDefaultFabOptions(Root+'Placa_teste_gerber','Placa_teste');
    MPExportFabrication(PCB,Opt,Files);
    Check(PJCheckArtifact(tkElectronics,FN,Verified,Why) and Verified,'placa DRC e Gerber: '+Why);
    PCB.BoardW:=1; PCB.SaveToFile(FN);
    Check(not PJCheckArtifact(tkElectronics,FN,Verified,Why) and (Pos('DRC',Why)>0),'placa fora dos limites recusada');
  finally
    while Files.Count>0 do begin DeleteFile(Files[0]); Files.Delete(0); end;
    RemoveDir(Root+'Placa_teste_gerber'); Files.Free; PCB.Free;
  end;
  FN:=Root+'printer.gcode';
  WriteText(FN,'; MultiSlicer -> MultiCNC'+LineEnding+'; MS-CONTRACT: 1'+LineEnding+
    '; MS-MACHINE: printer3d'+LineEnding+'G21'+LineEnding+'G90'+LineEnding+
    'M104 S200'+LineEnding+'M109 S200'+LineEnding+'M82'+LineEnding+'G92 E0'+LineEnding+
    'G1 X1 Y1 Z0.2 E0.1 F1200'+LineEnding+'M104 S0'+LineEnding+'M84');
  Check(PJCheckArtifact(tkPrint3D,FN,Verified,Why) and Verified,'G-code da impressora aceito: '+Why);
end;
procedure CleanFiles;
var SR: TSearchRec;
begin
  if FindFirst(Root+'*',faAnyFile,SR)=0 then
  begin
    repeat if (SR.Attr and faDirectory)=0 then DeleteFile(Root+SR.Name); until FindNext(SR)<>0;
    FindClose(SR);
  end;
  RemoveDir(Root);
end;
procedure TestBrief;
var P: TPJProject; A: TPJTask; FN, S, Why: string; O: TJSONObject;
begin
  { o MultiCAD preenche "Modelar peca por IA" com o resumo da tarefa }
  FN := Root + 'suporte.mcad';
  P := TPJProject.Create;
  try
    A := P.AddTask('', tkPart, 'Suporte de motor', 'Suporte em L');
    A.LongDesc := 'Suporte em L para motor NEMA 17';
    A.AddTechItem('espessura', '4', 'mm');
    A.AddCriterion('c1', 'Furos de 3 mm alinhados ao motor');
    PJWriteTaskContext(P, A, Root + 'brief.mproj', FN);
    S := SuiteTaskBrief(FN + '.task.json');
    Check(Pos('Suporte de motor', S) = 1, 'resumo: nome primeiro: ' + S);
    Check(Pos('NEMA 17', S) > 0, 'resumo: descricao longa');
    Check(Pos('espessura: 4 mm', S) > 0, 'resumo: especificacao tecnica');
    Check(Pos('Requisito: Furos de 3 mm', S) > 0, 'resumo: requisito');
    { MA09: a ficha vai junto, e quem le a versao 1 nao percebe }
    O := PJTaskContext(P, A, Root + 'brief.mproj', FN);
    try Check((O.Find('sheet') = nil) and (O.Find('product') = nil), 'sem ficha, o arquivo e o de antes'); finally O.Free; end;
    P.Survey.AddRequirement('Diâmetro externo de até 60 mm', 'Paquímetro', 'sizes', Now); P.Survey.AddRequirement('Eixo de 5 mm', 'Paquímetro', 'sizes', Now);
    A.TechItems := nil; A.FuncSpec := nil; P.AddTask('', tkPart, 'Tampa', '');
    Check(PJSetSheet(P, A, SheetParts(SHEET_BODY), 'modelo', Why), 'ficha: ' + Why); PJReadByPerson(P, A, 'Marcelo');
    Check(PJReleaseSheet(P, A, 'Marcelo', Why), 'liberar: ' + Why);
    PJWriteTaskContext(P, A, Root + 'brief.mproj', FN);
    O := PJTaskContext(P, A, Root + 'brief.mproj', FN);
    try
      Check((O.Get('schema_version', 0) = 1) and (O.Objects['tech_spec'].Arrays['items'].Count > 3) and (O.Arrays['func_spec'].Count = 2), 'campos de sempre continuam preenchidos');
      Check((O.Objects['sheet'].Get('state', '') = 'released') and (O.Objects['sheet'].Objects['parts'].Count = 14) and (O.Objects['sheet'].Get('released_by', '') = 'Marcelo'), 'ficha inteira, liberada');
      Check((O.Objects['product'].Arrays['requirements'].Count = 1) and (O.Objects['product'].Arrays['requirements'].Objects[0].Get('id', '') = 'RQ-01'), 'so o requisito que ela cita');
    finally O.Free; end;
    S := SuiteTaskBrief(FN + '.task.json');
    Check((Pos('Suporte de motor', S) = 1) and (Pos('Parede: 3 mm', S) > 0) and (Pos('Requisito: ', S) > 0), 'leitor atual abre igual: ' + S);
    Check(SuiteTaskBrief('') = '', 'resumo: sem tarefa fica vazio');
    Check(SuiteTaskBrief(Root + 'nao_existe.task.json') = '', 'resumo: arquivo ausente fica vazio');
  finally
    P.Free;
  end;
end;

procedure TestPartToMultiCAM;
var P: TPJProject; A, B: TPJTask; L: TStringList; Lag: TAITaskLag; Why, PF, Part, Target: string;
begin
  { peca do MultiCAD com malha exportada ao lado: a usinagem recebe a malha }
  PF := Root + 'usinagem.mproj';
  ForceDirectories(Root + 'pecas'); Part := Root + 'pecas' + PathDelim + 'tampa.mcad';
  WriteText(Part, '{}'); WriteText(ChangeFileExt(Part, '.stl'), 'solid t'#10'endsolid t');
  P := TPJProject.Create; L := TStringList.Create;
  try
    A := P.AddTask('', tkPart, 'Tampa', 'Tampa usinada');
    A.Artifact.Path := 'pecas' + PathDelim + 'tampa.mcad';
    B := P.AddTask('', tkRouter, 'Usinar tampa', 'Usinar tampa');
    B.AddTechItem('ferramenta_sugerida', 'MultiCAM', '');
    B.AddTechItem('espessura', '6', 'mm');
    Lag := Default(TAITaskLag);
    Check(P.AddLink(A.Id, B.Id, atlFS, Lag, True, Why), 'multicam: liga peca a usinagem');
    Target := Root + 'fabricacao' + PathDelim + 'usinar.gcode'; ForceDirectories(ExtractFilePath(Target));
    PJWriteTaskContext(P, B, PF, Target);
    SuiteTaskInputs(Target + '.task.json', ['.stl'], L);
    Check((L.Count = 1) and SameText(ExtractFileName(L[0]), 'tampa.stl'), 'multicam: malha da peca chega como entrada: ' + L.Text);
    Check(SuiteTaskTechValue(Target + '.task.json', 'FERRAMENTA_SUGERIDA') = 'MultiCAM', 'multicam: le especificacao');
    Check(SuiteTaskTechValue(Target + '.task.json', 'espessura') = '6', 'multicam: le espessura');
    Check(SuiteTaskTechValue(Target + '.task.json', 'nao_tem') = '', 'multicam: chave ausente vazia');
  finally
    L.Free; P.Free;
  end;
end;

procedure TestRunResult;
var P: TPJProject; A: TPJTask; FN, PF, Why, Err: string; W: TSuiteGCodeWriter; H: TSuiteGCodeHeader; L: TStringList;
begin
  { a maquina terminou no MultiCNC: <artefato>.result.json conclui a tarefa de fabricacao }
  PF := Root + 'volta.mproj'; FN := Root + 'volta.gcode';
  P := TPJProject.Create;
  try
    A := P.AddTask('', tkLaserCut, 'Cortar base', 'Cortar base');
    W := TSuiteGCodeWriter.Create(5); H := SuiteEmptyHeader; H.Machine := 'laser'; H.Origin := 'LaserArt';
    try W.RapidZ(5); W.Rapid(0,0); W.Feed(2,2,0,500); L := W.Build(H);
      try L.SaveToFile(FN); finally L.Free; end;
    finally W.Free; end;
    PJLinkArtifact(P, A, PF, FN);
    PJRefreshArtifacts(P, PF, True, Why);
    Check(A.Artifact.Status = 'valid', 'volta: G-code valido');
    Check(SuiteWriteTaskResult(FN, '', 'MultiCNC', 'failed', 'Laser 1', 'Alarme 2', Now, Err), 'volta: grava erro');
    PJRefreshArtifacts(P, PF, False, Why);
    Check((A.State <> tsDone) and (A.Artifact.RunStatus = 'failed') and (Pos('com erro', Why) > 0), 'volta: erro avisa e nao conclui');
    Check(SuiteWriteTaskResult(FN, '', 'MultiCNC', 'done', 'Laser 1', 'ok', Now, Err), 'volta: grava fim');
    PJRefreshArtifacts(P, PF, False, Why);
    Check((A.State = tsDone) and (A.Artifact.RunStatus = 'done'), 'volta: maquina terminou conclui a tarefa: ' + Why);
    { arquivo trocado depois da execucao: o resultado antigo nao vale }
    A.State := tsPlanned;
    L := TStringList.Create;
    try L.LoadFromFile(FN); L.Add('; alterado'); L.SaveToFile(FN); finally L.Free; end;
    PJRefreshArtifacts(P, PF, True, Why);
    Check(A.State <> tsDone, 'volta: resultado de outro arquivo e ignorado');
  finally
    P.Free;
  end;
end;

procedure TestResin;
var F: TCxdlpFile; Gray, D: TBytes; FS: TFileStream; Verified: Boolean; Why: string;
  procedure Save(const FN: string; const B: TBytes);
  begin FS:=TFileStream.Create(FN,fmCreate); try FS.WriteBuffer(B[0],Length(B)); finally FS.Free; end; end;
begin
  { impressao de resina: arquivo da HALOT conferido pela marca e pelo CRC }
  F:=Default(TCxdlpFile);
  F.Printer:='HALOT-R6'; F.ResX:=8; F.ResY:=4; F.BedX:=8; F.BedY:=4; F.BedZ:=10; F.LayerHeight:=0.05;
  F.BottomLayers:=1; F.AntiAlias:=1; F.LightPWM:=255; F.BottomLightPWM:=255;
  F.Params.LiftHeight:=5; F.Params.LiftSpeed:=60; F.Params.RetractSpeed:=150; F.Params.Exposure:=2; F.Params.BottomExposure:=20;
  F.PreviewSmall.Width:=2; F.PreviewSmall.Height:=2; SetLength(F.PreviewSmall.Pixels,12);
  SetLength(Gray,32); FillChar(Gray[0],32,255);
  SetLength(F.Layers,2); F.Layers[0]:=CxdlpEncodeRle7(@Gray[0],32); F.Layers[1]:=F.Layers[0];
  D:=CxdlpBytes(F);
  Save(Root+'peca.cxdlpv4',D);
  Check(PJCheckArtifact(tkPrint3D,Root+'peca.cxdlpv4',Verified,Why) and Verified,'HALOT valido: '+Why);
  D[Length(D) div 2]:=D[Length(D) div 2] xor $FF;
  Save(Root+'ruim.cxdlpv4',D);
  Check(not PJCheckArtifact(tkPrint3D,Root+'ruim.cxdlpv4',Verified,Why) and (Pos('CRC',Why)>0),'HALOT corrompido recusado');
  Save(Root+'peca.goo',D);
  Check(PJCheckArtifact(tkPrint3D,Root+'peca.goo',Verified,Why) and not Verified,'Elegoo anexado sem verificacao');
  Check(not PJCheckArtifact(tkLaserCut,Root+'peca.cxdlpv4',Verified,Why),'arquivo de resina nao serve para laser');
end;

begin
  Root:=IncludeTrailingPathDelimiter(GetTempDir(False))+'multiproject-links-'+IntToStr(GetProcessID)+DirectorySeparator;
  ForceDirectories(Root);
  try
    try TestLinks; TestAIPlan; TestDocuments; TestResin; TestRunResult; TestBrief; TestPartToMultiCAM; Writeln('PASS: ',Passed,' checks');
    except on E: Exception do begin Writeln('FAIL: ',E.Message); ExitCode:=1; end; end;
  finally CleanFiles; end;
end.
