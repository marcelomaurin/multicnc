program test_sketch_tools_ui;
{ MultiCAD na tela: botoes novos da faixa Esboco (rasgo, elipse, spline,
  estender, espelhar, deslocar, converter, filete de esboco, poligono) e o
  botao Eixo da faixa Operacoes, com cliques de mouse de verdade na vista. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cthreads,{$ENDIF} Interfaces, Classes, SysUtils, Math, Forms,
  Controls, Graphics, LMessages, LCLType, multicad_main, multicad_document, multicad_sketch,
  multicad_sketchtools, multicad_types, multicad_camera, multicad_view3d, multicad_refgeom,
  multicad_profile, multicad_equationsdlg, multisuite_controls;
type
  TViewAccess = class(TCadView3D)
    procedure DownAt(X,Y:Integer);
  end;
  TGuard = class
    procedure Error(Sender:TObject; E:Exception);
  end;
procedure TViewAccess.DownAt(X,Y:Integer);
begin MouseMove([],X,Y);MouseDown(mbLeft,[],X,Y);MouseUp(mbLeft,[],X,Y);end;
procedure TGuard.Error(Sender:TObject;E:Exception);
begin WriteLn('FAIL: UI exception ',E.Message);Halt(1);end;
var
  Main:TMainForm;D:TCadDocument;S:TCadSketch;Guard:TGuard;View:TViewAccess;
  FileName,Error:string;SketchId,N0,I,Checks,AxisId:Integer;Fr:TCadFrame;A:TCadAxis;
  P:TCadProfileResult;Hit:Boolean;S2,S3:TCadSketch;K:Integer;Dlg:TCadEquationsDialog;Errs:string;
  Pl:TCadPlane;Vol0:Double;
const
  NEW_BUTTONS: array[0..8] of string = ('Filete de esboço','Polígono','Rasgo','Estender','Elipse',
    'Spline','Deslocar entidades','Espelhar entidades','Converter entidades');
procedure Check(OK:Boolean;const Msg:string);
begin Inc(Checks);if not OK then raise Exception.Create(Msg);end;
procedure Pump;
begin Application.ProcessMessages;Sleep(20);Main.View3D.Repaint;Application.ProcessMessages;end;
function Button(const Caption:string):TSuiteButton;
var K:Integer;Ctl:TControl;
begin
  Result:=nil;
  for K:=0 to Main.CommandRibbon.ControlCount-1 do begin
    Ctl:=Main.CommandRibbon.Controls[K];
    if Ctl.Visible and (Ctl is TSuiteButton) and (TSuiteButton(Ctl).Caption=Caption) then Exit(TSuiteButton(Ctl));
  end;
end;
procedure Choose(const Caption:string);
var B:TSuiteButton;XY:PtrInt;
begin
  B:=Button(Caption);Check(B<>nil,'Botao existe: '+Caption);Check(B.Enabled,'Botao ativo: '+Caption);
  XY:=(B.Height div 2) shl 16 or (B.Width div 2);
  B.Perform(LM_LBUTTONDOWN,MK_LBUTTON,XY);B.Perform(LM_LBUTTONUP,0,XY);Pump;
end;
procedure Click(X,Y:Double);
var Q:TCadScreenPt;
begin Q:=View.Camera.Project(FrameToWorld(Fr,V2(X,Y)));View.DownAt(Round(Q.X),Round(Q.Y));Pump;end;
function Sk:TCadSketch;
begin Result:=Main.SketchEditor.Sketch;end;
begin
  Main:=nil;D:=nil;Guard:=TGuard.Create;
  FileName:=GetTempFileName(GetTempDir,'skt');DeleteFile(FileName);FileName:=ChangeFileExt(FileName,'.mcad');
  try
    try
      Application.Initialize;D:=TCadDocument.Create;S:=D.AddSketch('plane:1');SketchId:=S.Id;
      S.AddLine(-30,0,-10,0,True);  { de apoio: nao entra no perfil }
      { segunda peca: bloco com a cota "largura" para o gerenciador de variaveis }
      S2:=D.AddSketch('plane:2');K:=S2.AddRectangle(0,0,20,10);
      K:=S2.AddDimension(ckDistance,K,0,0,0,20);
      Check(S2.SetConstraintText(S2.ConstraintIndex(K),'largura=20',Error),'cota com nome');
      D.AddExtrude(S2.Id,5);
      Check(D.SaveToFile(FileName,Error),'Grava a peca semente');Application.CreateForm(TMainForm,Main);
      Main.SetBounds(-2400,20,1360,860);Main.Show;Application.OnException:=@Guard.Error;
      Check(Main.OpenFile(FileName),'Abre a peca');Main.EditSketchById(SketchId);View:=TViewAccess(Main.View3D);
      Check(Main.Rebuilder.SketchFrame(Sk,Fr,Error),'Referencial do esboco');Pump;
      for I:=0 to High(NEW_BUTTONS) do
        Check(Button(NEW_BUTTONS[I])<>nil,'Faixa Esboco tem: '+NEW_BUTTONS[I]);

      Choose('Rasgo');Check(Main.SketchEditor.Session.Tool=tkSlot,'Rasgo ativo');
      N0:=Sk.EntityCount;Click(0,0);Click(20,0);Click(10,4);
      Check(Sk.EntityCount=N0+4,'Rasgo pelos cliques: 2 retas e 2 arcos');

      Choose('Elipse');N0:=Sk.EntityCount;Click(0,30);Click(12,30);Click(0,35);
      Check(Sk.EntityCount>=N0+CAD_ELLIPSE_SEGMENTS,'Elipse pelos cliques');


      P:=CadSketchProfiles(Sk);
      Check(Length(P.Regions)>=2,'Rasgo e elipse viram perfis fechados: '+P.Message);
      Choose('Spline');N0:=Sk.EntityCount;Click(-40,40);Click(-30,50);Click(-20,40);
      Main.SketchEditor.Escape;Pump;
      Check(Sk.EntityCount=N0+2*CAD_SPLINE_SUBDIV,'Spline pelos cliques, Esc termina');
      Choose('Estender');Click(-10,0);
      Hit:=False;
      for I:=0 to Sk.EntityCount-1 do
        if (Sk.Entity(I).Kind=seArc) and (Abs(Hypot(Sk.Entity(0).P2.X-Sk.Entity(I).P1.X,Sk.Entity(0).P2.Y-Sk.Entity(I).P1.Y)-
           Hypot(Sk.Entity(I).P2.X-Sk.Entity(I).P1.X,Sk.Entity(I).P2.Y-Sk.Entity(I).P1.Y))<1E-6) then Hit:=True;
      Check(Hit and (Sk.Entity(0).P2.X>-5) and (Sk.Entity(0).P2.X<-3),'Estender leva a ponta ate o arco do rasgo');

      Main.ExitSketchMode;Pump;

      { eixo de referencia sem selecao: Frontal x Lateral = eixo Y }
      Main.View3D.Selected.Clear;Choose('Eixo');
      A:=nil;
      for I:=0 to Main.Document.Count-1 do
        if Main.Document[I] is TCadAxis then A:=TCadAxis(Main.Document[I]);
      Check(A<>nil,'Eixo criado pelo botao');AxisId:=A.Id;
      Main.AcceptEdit;Pump;
      A:=TCadAxis(Main.Document.FindById(AxisId));
      Check((A<>nil) and A.Valid,'Eixo valido depois de OK');
      Check(Abs(Abs(A.Direction.Y)-1)<1E-6,'Eixo Y');
      Check(Main.Document.SaveToFile(FileName,Error),'Grava');Check(Main.OpenFile(FileName),'Reabre');
      Check(Main.Document.FindById(AxisId) is TCadAxis,'Eixo sobrevive a reabrir');
      { equacoes e variaveis: a tabela lista "largura", trocar para 30 recalcula o bloco }
      Check(Button('Equações e variáveis')=nil,'Botao fica na aba Avaliar');
      Dlg:=TCadEquationsDialog.CreateFor(Main,Main.Document);
      try
        K:=-1;
        for I:=1 to Dlg.Grid.RowCount-1 do
          if Pos('.largura',Dlg.Grid.Cells[0,I])>0 then K:=I;
        Check(K>0,'Tabela lista a largura');
        Check(Dlg.Grid.Cells[1,K]='largura = 20','Expressao mostrada: '+Dlg.Grid.Cells[1,K]);
        Dlg.Grid.Cells[1,K]:='40-10';
        Check(Dlg.Apply(Errs) and (Dlg.ChangedCount=1),'Aplica a nova largura: '+Errs);
      finally Dlg.Free;end;
      Main.Rebuilder.Invalidate;Main.Rebuilder.Rebuild;
      Check(Abs(Main.Rebuilder.TotalVolume-30*10*5)<1E-3,Format('Bloco recalculado: %.3f',[Main.Rebuilder.TotalVolume]));
      { loft pela faixa: dois esbocos selecionados na ordem }
      Vol0:=Main.Rebuilder.TotalVolume;
      Pl:=Main.Document.AddPlane(ptOffset,['plane:1'],30);
      S2:=Main.Document.AddSketch('plane:1');S2.AddRectangle(60,-10,80,10);
      S3:=Main.Document.AddSketch('plane:'+IntToStr(Pl.Id));S3.AddRectangle(65,-5,75,5);
      Check(Main.Document.SaveToFile(FileName,Error),'Grava com os esbocos do loft');
      Check(Main.OpenFile(FileName),'Reabre');Pump;Vol0:=Main.Rebuilder.TotalVolume;
      Main.View3D.Selected.Clear;Main.View3D.Selected.Add('sketch:'+IntToStr(S2.Id));
      Main.View3D.Selected.Add('sketch:'+IntToStr(S3.Id));
      Choose('Ressalto por loft');Main.AcceptEdit;Pump;
      Main.Rebuilder.Invalidate;Main.Rebuilder.Rebuild;
      Check(Abs(Main.Rebuilder.TotalVolume-Vol0-7000)<1E-2,Format('Loft acrescenta o tronco de piramide: %.3f',[Main.Rebuilder.TotalVolume-Vol0]));
      WriteLn('PASS: ',Checks,' sketch tools UI checks (botoes, cliques, eixo, equacoes, loft, reabrir)');
    finally Application.OnException:=nil;Main.Free;D.Free;Guard.Free;DeleteFile(FileName);end;
  except on E:Exception do begin WriteLn('FAIL: ',E.Message,' (depois de ',Checks,' conferencias)');Halt(1);end;end;
end.
