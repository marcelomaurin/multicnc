unit laserpcb_projectfile;
{ Arquivo de projeto do LaserPCB (.lpcb): o trabalho inteiro num arquivo so.
  O .mpcb continua sendo o circuito, compartilhado com o MakePCB. }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes,SysUtils,fpjson,jsonparser,makepcb_model,makepcb_library,
  laserpcb_project,laserpcb_components;
const
  LP_PROJECT_EXT='.lpcb';
function LPProjectText(Project:TLaserPCBProject):string;
procedure LPSaveProject(const FileName:string;Lib:TMPLibrary;Project:TLaserPCBProject);
{ Em caso de erro, Project e Doc ficam como estavam. }
procedure LPOpenProject(const FileName:string;Lib:TMPLibrary;Project:TLaserPCBProject;Doc:TMPDocument);
implementation

function LPProjectText(Project:TLaserPCBProject):string;
var O:TJSONObject;
begin
  O:=Project.StateToJSON;
  try Result:=O.AsJSON;finally O.Free;end;
end;

procedure Restore(O:TJSONObject;Lib:TMPLibrary;Project:TLaserPCBProject;Doc:TMPDocument);
var Circuit:TJSONObject;
begin
  Project.LoadStateGeometry(O);
  Doc.Clear;
  Circuit:=O.Get('circuit',TJSONObject(nil));
  if Circuit<>nil then
  begin
    LPLoadPCBDesign(Doc,Lib,Circuit.AsJSON);
    LPApplyComponents(Doc,Project);
  end;
  Project.LoadStateSettings(O);
end;

procedure Check(O:TJSONObject;Lib:TMPLibrary);
var P:TLaserPCBProject;D:TMPDocument;
begin
  D:=nil;P:=TLaserPCBProject.Create;
  try D:=TMPDocument.Create;Restore(O,Lib,P,D);finally D.Free;P.Free;end;
end;

function ParseProject(const Text:string):TJSONObject;
var D:TJSONData;
begin
  D:=GetJSON(Text);
  if not (D is TJSONObject) then begin D.Free;raise Exception.Create('O arquivo nao e um projeto LaserPCB');end;
  Result:=TJSONObject(D);
end;

procedure LPSaveProject(const FileName:string;Lib:TMPLibrary;Project:TLaserPCBProject);
var Text,Temp:string;O:TJSONObject;S:TStringList;
begin
  if (Project.SourceCount=0) and not Project.HasSVG then
    raise Exception.Create('Crie ou importe uma placa antes de salvar o projeto.');
  Text:=LPProjectText(Project);
  { so grava o que comprovadamente abre de novo }
  O:=ParseProject(Text);
  try Check(O,Lib);finally O.Free;end;
  Temp:=FileName+'.tmp';S:=TStringList.Create;
  try S.Text:=Text;S.SaveToFile(Temp);finally S.Free;end;
  if FileExists(FileName) and not DeleteFile(FileName) then
  begin
    DeleteFile(Temp);
    raise Exception.Create('Nao foi possivel substituir '+FileName);
  end;
  if not RenameFile(Temp,FileName) then raise Exception.Create('Projeto gravado em '+Temp+', mas nao foi possivel renomear.');
end;

procedure LPOpenProject(const FileName:string;Lib:TMPLibrary;Project:TLaserPCBProject;Doc:TMPDocument);
var S:TStringList;O:TJSONObject;
begin
  if not FileExists(FileName) then raise Exception.Create('Arquivo nao encontrado: '+FileName);
  O:=nil;S:=TStringList.Create;
  try
    S.LoadFromFile(FileName);O:=ParseProject(S.Text);
    Check(O,Lib);
    Restore(O,Lib,Project,Doc);
  finally O.Free;S.Free;end;
end;
end.
