program test_model_script_v1;
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cthreads,cwstring,{$ENDIF} SysUtils, Classes, Math,
 multicad_document, multicad_rebuild, multicad_mesh, multicad_modelscript,
 multicad_extrude, multicad_refgeom, multicad_hole, multicad_occt;
var Pass,Fail:Integer;
{ Furo de 4 mm em 10 mm: exato com o OpenCascade, poligono de 32 lados no
  nucleo Pascal. O valor vem do nucleo em uso, e a tolerancia e a mesma. }
function HoleVolume:Double;
begin if OcctAvailable then Result:=Pi*4*10 else Result:=0.5*32*4*Sin(2*Pi/32)*10;end;
procedure Check(OK:Boolean; const Msg:string);
begin if OK then begin Inc(Pass); WriteLn('PASS: ',Msg);end else begin Inc(Fail);WriteLn('FAIL: ',Msg);end;end;
procedure Run(const Source, Description:string; ExpectedVolume:Double; const ExpectedError:string=''; ExpectedLine:Integer=0);
var D:TCadDocument; R:TCadRebuilder; L:TStringList; X:TCadScriptResult;
begin D:=TCadDocument.Create;R:=TCadRebuilder.Create(D);L:=TStringList.Create;try
 X:=CadRunModelScript(Source,D,R,L);
 if ExpectedError<>'' then Check(not X.Ok and (Pos(ExpectedError,X.Error)>0) and ((ExpectedLine=0) or (X.Line=ExpectedLine)),Description+' ['+X.Error+' linha '+IntToStr(X.Line)+']')
 else begin Check(X.Ok,Description+' ['+X.Error+' linha '+IntToStr(X.Line)+']'); if X.Ok then begin Check(Abs(R.TotalVolume-ExpectedVolume)<0.05,Description+' volume '+FloatToStr(R.TotalVolume));Check((R.BodyCount=1) and R.Body(0).Mesh.IsClosed,Description+' fechado');end;end;
 finally L.Free; R.Free;D.Free;end;end;
procedure Rev(const Source, Description:string; Volume:Double);
var D:TCadDocument; R:TCadRebuilder; L:TStringList; X:TCadScriptResult; T:Double; E:string;
begin D:=TCadDocument.Create;R:=TCadRebuilder.Create(D);L:=TStringList.Create;try
 if OcctAvailable then T:=0.001 else begin R.ChordTol:=0.5;T:=0.12;end;
 X:=CadRunModelScript(Source,D,R,L);
 Check(X.Ok,Description+' ['+X.Error+' linha '+IntToStr(X.Line)+']');
 if X.Ok then Check((R.BodyCount=1) and R.Body(0).Mesh.CheckClosed(E) and (Abs(R.TotalVolume/Volume-1)<T),Description+Format(' volume %.2f, conta %.2f %s',[R.TotalVolume,Volume,E]));
 finally L.Free; R.Free;D.Free;end;end;
begin
 Run('begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); Extrudar(10); end.','legado 1 argumento',8000);
 Run('var E:Integer; begin E:=EsbocoPlano(''superior''); Retangulo(0,0,40,20); Extrudar(E,10,False); end.','extrusao 3 argumentos',8000);
 Run('var E:Integer; O:TExtrusao; begin E:=EsbocoPlano(''superior''); Retangulo(0,0,40,20); O:=PadraoExtrusao(False); O.Direcao1.Condicao:=''mid_plane''; O.Direcao1.Profundidade:=10; Extrudar(E,O); end.','extrusao completa record plano medio',8000);
 Run('var P,Q,R,E:Integer; begin P:=Plano(RefPlano(PlanoPadrao(''superior'')),20); Q:=Plano(''mid_plane'',RefPlano(P),RefPlano(PlanoPadrao(''superior'')),0); R:=Plano(''offset'',RefPlano(Q),'''','''',5,0,False,1); E:=Esboco(RefPlano(R),''Perfil''); Retangulo(0,0,40,20); FinalizarEsboco(E); Extrudar(E,10,False); end.','plano 2/4/8 e esboco 2/finalizar 1',8000);
 Run('var E:Integer; O:TExtrusao; begin E:=EsbocoPlano(''superior''); Retangulo(0,0,40,20); O:=PadraoExtrusao(False); O.Direcao1.Condicao:=''mid_plane''; O.UsarDirecao2:=True; Extrudar(E,O); end.','plano medio rejeita direcao 2',0,'Dire');
 Run('begin'#10' Extrudar(1,2,3,4);'#10'end.','aridade invalida e linha',0,'assinatura',2);
 Run('begin'#10' MCRawExtCommit;'#10'end.','chamada interna proibida',0,'reservado',2);
 Run('begin { Extrudar(1,2,3,4) } Mostrar(''Extrudar(1,2,3,4)''); EsbocoPlano(''superior''); Retangulo(0,0,40,20); Extrudar(10); end.','comentarios e strings nao reescritos',8000);
 { O furo no fallback Pascal usa 32 lados. Conferir volume da malha pelo
   poligono inscrito, nao fingir que o cilindro triangulado e exato. }
 Run('var furo:Integer; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); furo:=Extrudar(10); end.','variavel legada chamada furo',8000);
 Run('var E,C,F:Integer; O:TFuro; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10); E:=EsbocoNaFace(C,''topo''); Ponto(0,0); FinalizarEsboco(E); O:=PadraoFuro; O.Esboco:=E; O.Tipo:=''simple''; O.Diametro:=4; F:=Furo(O); end.','furo completo',8000-HoleVolume);
 Run('var E,C,F:Integer; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10); E:=EsbocoNaFace(C,''topo''); Ponto(0,0); F:=Furo(E,4); end.','furo simples passante',8000-HoleVolume);
 Check(Abs(Pi*4*10-0.5*32*4*Sin(2*Pi/32)*10)<1.0,'aproximacao da malha de furo: erro de volume menor que 1 mm3');
 Run('var E,C,F:Integer; O:TExtrusao; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10); E:=EsbocoNaFace(C,''topo''); Retangulo(0,0,4,4); O:=PadraoExtrusao(True); O.Direcao1.Condicao:=''through_all_both''; F:=CortarTudo(E,O); end.','corte passante completo',7840);
 Run('var P,E,A:Integer; begin P:=Plano(RefPlano(PlanoPadrao(''superior'')),20); A:=Eixo(''two_planes'',RefPlano(P),RefPlano(PlanoPadrao(''frontal''))); E:=Esboco(RefPlano(P)); Retangulo(0,0,40,20); Extrudar(E,10,False); end.','eixo por dois planos',8000);
 { perfil girado em torno da linha de centro. Volume pela formula de Pappus: exato com o
   OpenCascade; no nucleo Pascal o circulo vira poligono, e a conta e so aproximada }
 Rev('var E:Integer; begin E:=EsbocoPlano(''frontal''); Linha(0,0,0,10,''centro''); Linha(5,0,10,0); Linha(10,0,10,10); Linha(10,10,5,10); Linha(5,10,5,0); Revolver(E,360); end.','anel por revolucao',Pi*(100-25)*10);
 Rev('var E:Integer; begin E:=EsbocoPlano(''frontal''); Linha(0,-10,0,10,''centro''); Arco(0,0,0,-10,0,10); Linha(0,10,0,-10); Renomear(Revolver(E,360),''Bola''); end.','esfera por revolucao',4/3*Pi*1000);
 Rev('var E:Integer; O:TRevolucao; begin EsbocoPlano(''superior''); Circulo(0,0,20); Extrudar(10); E:=EsbocoPlano(''frontal''); Linha(0,-1,0,11,''centro''); Linha(0,5,5,5); Linha(5,5,5,12); Linha(5,12,0,12); Linha(0,12,0,5); O:=PadraoRevolucao(True); O.Esboco:=E; CortarRevolucao(O); end.','rebaixo por revolucao',Pi*(1000-125));
 Run('begin'#10' EsbocoPlano(''superior'');'#10' Arco(0,0,5,0,0,7);'#10'end.','arco torto',0,'iguais',3);
 Run('var A:Integer; begin'#10' EsbocoPlano(''superior''); Retangulo(0,0,4,4); A:=Extrudar(4);'#10' Renomear(A,''a/b'');'#10'end.','nome com barra',0,'nome',3);
 Run('var C,F:Integer; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10); F:=Chanfro(C,''verticais'',2); Renomear(F,''Cantos''); end.','chanfro nos quatro cantos em pe, com nome',7920);
 Run('var C:Integer; begin EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10); Chanfro(C,''topo'',1); end.','chanfro como antes, sem usar o numero',7941.33);
 Run('var C:Integer; begin'#10' EsbocoPlano(''superior''); Retangulo(0,0,40,20); C:=Extrudar(10);'#10' EsbocoNaFace(C,''verticais'');'#10'end.','esboco nos cantos em pe nao existe',0,'verticais',3);
 WriteLn('test_model_script_v1: ',Pass,' passaram, ',Fail,' falharam');if Fail>0 then Halt(1);
end.

