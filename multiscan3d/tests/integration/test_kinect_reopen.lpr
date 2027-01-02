program test_kinect_reopen;
{ Varreduras seguidas com um Kinect que nao fecha direito (fake_kinect10.lpr). So Windows.
  Uso: test_kinect_reopen <fake_kinect10.dll>. A DLL e copiada como Kinect10.dll para
  uma pasta nova, junto deste programa; nenhum Kinect real e aberto. }
{$mode objfpc}{$H+}
uses Classes,SysUtils,Process,aikinect360,airgbdscan,multiscan3d_job;
var Checks:Integer=0; Base,Exe:string;
procedure Check(OK:Boolean; const S:string);
begin if not OK then begin Writeln('FAIL ',S); Halt(1); end; Inc(Checks); Writeln('OK ',S); end;
procedure CopyOne(const A,B:string);
var X,Y:TFileStream;
begin X:=TFileStream.Create(A,fmOpenRead or fmShareDenyNone); try Y:=TFileStream.Create(B,fmCreate); try Y.CopyFrom(X,0); finally Y.Free; end; finally X.Free; end; end;
function Start(const Args:array of string):TProcess;
var I:Integer;
begin Result:=TProcess.Create(nil); Result.Executable:=Exe; for I:=0 to High(Args) do Result.Parameters.Add(Args[I]); Result.Execute; end;
function Finish(P:TProcess; LimitMS:Integer):Integer;
var T:QWord;
begin T:=GetTickCount64; while P.Running and (GetTickCount64-T<QWord(LimitMS)) do Sleep(20); if P.Running then begin P.Terminate(99); Result:=-1; end else Result:=P.ExitStatus; P.Free; end;
function Background(const Name:string):Integer;
var T:TScanSettings;
begin T:=Default(TScanSettings); T.Automatic:=True; T.Cal.MinMM:=800; T.Cal.MaxMM:=1000; T.Cal.DeltaMM:=20; SaveSettings(Base+Name,T); Result:=Finish(Start(['--background',Base+Name]),40000); end;
function WaitFrame(const Folder:string):Boolean;
var T:QWord; R:TSearchRec;
begin T:=GetTickCount64; Result:=False; while not Result and (GetTickCount64-T<20000) do begin Sleep(50); Result:=FindFirst(Folder+PathDelim+'live-*.rgbd',faAnyFile,R)=0; FindClose(R); end; end;
procedure Touch(const FN:string); begin TFileStream.Create(FN,fmCreate).Free; end;
var Code,I:Integer; G:TGUID; P:TProcess; T:QWord; D:string;
begin
  if RunScanCommand(Code) then Halt(Code);
  CreateGUID(G); Base:=IncludeTrailingPathDelimiter(GetTempDir)+'multiscan-reopen-'+GUIDToString(G)+PathDelim; CreateDir(Base);
  Exe:=Base+'scan.exe'; CopyOne(ParamStr(0),Exe); CopyOne(ParamStr(1),Base+'Kinect10.dll');
  for I:=1 to 3 do begin
    D:=Base+'previa'+IntToStr(I); CreateDir(D); P:=Start(['--preview',D,'0']);
    Check(WaitFrame(D),'previa com imagem, vez '+IntToStr(I));
    T:=GetTickCount64; Touch(D+PathDelim+'stop'); Check(Finish(P,8000)=0,'previa sai sozinha com o fechamento do sensor travado'); Check(GetTickCount64-T<6000,'sem passar do prazo da tela');
    Check(Background('fundo'+IntToStr(I))=0,'fundo gravado logo em seguida'); Check(FileExists(Base+'fundo'+IntToStr(I)+PathDelim+'fundo.rgbd'),'arquivo do fundo');
  end;
  { outra captura ainda segura o sensor: espera ela sair }
  D:=Base+'ocupado'; CreateDir(D); P:=Start(['--preview',D,'0']); Check(WaitFrame(D),'sensor ocupado por outra captura'); Touch(D+PathDelim+'stop');
  Check(Background('fundo-espera')=0,'espera o sensor ser solto, em vez de falhar'); Finish(P,8000);
  Writeln('PASS MultiScan3D reabertura do Kinect: ',Checks,' verificacoes; ',Base);
end.
