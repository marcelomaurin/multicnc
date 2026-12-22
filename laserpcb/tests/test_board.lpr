program test_board;
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, laserpcb_project, laserpcb_geom, laserpcb_types, laserpcb_raster, makepcb_model, laserpcb_components;
procedure Check(OK:Boolean;const Msg:string);
begin if not OK then raise Exception.Create(Msg); end;
procedure Near(A,B:Double;const Msg:string);
begin Check(Abs(A-B)<1e-6,Msg); end;
var P:TLaserPCBProject; Q:TLPPoint; Rejected:Boolean;
  FN:string; Text:TStringList;
  Doc:TMPDocument; T:TMPTrack; A,A2:TMPArea; Shorts:TLPShortIssues; MinClr:Double;
  procedure AddRectArea(D:TMPDocument; L:TMPLayer; X1,Y1,X2,Y2:Double);
  var Ar:TMPArea;
  begin
    Ar:=D.AddArea(L); SetLength(Ar.Points,4);
    Ar.Points[0]:=MPPoint(X1,Y1); Ar.Points[1]:=MPPoint(X2,Y1);
    Ar.Points[2]:=MPPoint(X2,Y2); Ar.Points[3]:=MPPoint(X1,Y2);
  end;
  { malha recortada com polaridade clara (LPC) em volta de uma ilha de 2 mm }
  function PourGap(const ClearDia:string; Bridge:Boolean):Integer;
  begin
    P.CreateBoard(40,40,1);
    Text.Text:='%FSLAX24Y24*%'+#10+'%MOMM*%'+#10+'%TF.FileFunction,Copper,L1,Top*%'+#10+
      '%ADD10C,2*%'+#10+'%ADD11C,'+ClearDia+'*%'+#10+'%ADD12C,0.4*%'+#10+
      'G36*'+#10+'X50000Y50000D02*'+#10+'X250000Y50000D01*'+#10+'X250000Y250000D01*'+#10+
      'X50000Y250000D01*'+#10+'X50000Y50000D01*'+#10+'G37*'+#10+
      '%LPC*%'+#10+'D11*'+#10+'X150000Y150000D03*'+#10+'%LPD*%'+#10+
      'D10*'+#10+'X150000Y150000D03*'+#10;
    if Bridge then Text.Add('D12*'+#10+'X150000Y150000D02*'+#10+'X200000Y150000D01*');
    Text.Add('M02*'); Text.SaveToFile(FN); P.ImportFile(FN);
    P.Profile.SpotMM:=0.5;
    Result:=Length(P.CheckSpotClearance(MinClr));
  end;
  procedure CheckClearPolarity;
  begin
    Check((PourGap('2.4',False)=1) and (Abs(MinClr-0.2)<0.02),'Pad inside a cleared pour, gap < spot');
    Check(PourGap('4',False)=0,'Pad inside a cleared pour, gap > spot');
    Check(PourGap('2.4',True)=0,'Pad tied to the pour by a track');
  end;
  { malha com contorno longo e muitas ilhas: a conferencia nao pode travar a tela }
  procedure CheckManyIslands;
  var I,K:Integer; Start:QWord;
  begin
    Doc:=TMPDocument.Create;
    try
      Doc.BoardW:=200; Doc.BoardH:=200; Doc.DoubleSided:=False;
      A:=Doc.AddArea(mlTopCopper); SetLength(A.Points,4002);
      for I:=0 to 3999 do A.Points[I]:=MPPoint(5+I*0.04,60+0.02*(I and 1));
      A.Points[4000]:=MPPoint(165,150); A.Points[4001]:=MPPoint(5,150);
      for I:=0 to 49 do for K:=0 to 29 do AddRectArea(Doc,mlTopCopper,6+I*3,10+K*1.6,8+I*3,11+K*1.6);
      P.CreateBoard(200,200,1); LPApplyComponents(Doc,P); P.Profile.SpotMM:=0.5;
      Start:=GetTickCount64; Shorts:=P.CheckSpotClearance(MinClr);
      WriteLn('1500 ilhas e malha de 4000 pontos: ',GetTickCount64-Start,' ms');
      Check(Length(Shorts)=0,'Many islands, no short');
      Check(GetTickCount64-Start<5000,'Spot check is too slow');
    finally Doc.Free; end;
  end;
  { cobre de verdade em (X,Y), pela mesma imagem usada para gerar as trilhas }
  function CopperAt(X,Y:Double):Boolean;
  var M:TLPMask; R:TLPRect; I:Integer;
  begin
    R:=LPEmptyRect; LPRectInclude(R,0,0); LPRectInclude(R,60,40);
    M:=TLPMask.Create(R,0.05);
    try
      for I:=0 to P.SourceCount-1 do
        if P.Source(I).FileName='Componentes - cobre Top' then M.DrawGerber(P.Source(I).Layer);
      Result:=M.Get(M.ColOf(X),M.RowOf(Y))<>0;
    finally M.Free; end;
  end;
  procedure CheckSpotCases;
  begin
    Doc:=TMPDocument.Create;
    try
      { 1. Folga maior que o feixe (feixe 0.5 mm, trilha 1 mm em Y=10 -> borda superior 10.5; ilha Y=11.1..15 -> folga 0.6 mm) }
      P.CreateBoard(60,40,2);
      P.Profile.SpotMM:=0.5;
      Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(5,10); T.AddPoint(25,10);
      AddRectArea(Doc,mlTopCopper,5,11.1,25,15);
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check(Length(Shorts)=0,'Gap > spot should not warn');

      { 2. Folga igual ao feixe (borda trilha 10.5; ilha Y=11.0..15 -> folga 0.5 mm = feixe) }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(5,10); T.AddPoint(25,10);
      AddRectArea(Doc,mlTopCopper,5,11.0,25,15);
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check(Length(Shorts)=0,'Gap = spot should not warn');

      { 3a. A malha e recortada em volta da trilha (Clearance 0.5): mesmo desenhada
        a partir de 10.8, o cobre so comeca em 11.0. Nao pode haver alarme falso }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(5,10); T.AddPoint(25,10);
      AddRectArea(Doc,mlTopCopper,5,10.8,25,15);
      LPApplyComponents(Doc,P);
      Check(not CopperAt(15,10.9) and CopperAt(15,11.1),'Pour is cut around the track');
      Check(Length(P.CheckSpotClearance(MinClr))=0,'No false alarm in a pour cut around the track');

      { 3b. Malha com recorte de 0.3 mm em volta da trilha: folga menor que o feixe }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(8,10); T.AddPoint(20,10);
      AddRectArea(Doc,mlTopCopper,5,5,25,15); Doc.Area(0).Clearance:=0.3;
      LPApplyComponents(Doc,P);
      Check(not CopperAt(15,10.65) and CopperAt(15,10.9),'Pour cut 0.3 mm');
      Shorts:=P.CheckSpotClearance(MinClr);
      Check((Length(Shorts)=1) and (Abs(MinClr-0.3)<0.02),Format('Track inside a pour cut 0.3 mm (%d, %.3f)',[Length(Shorts),MinClr]));

      { 3. Folga menor que o feixe: trilha com ilha (borda trilha 10.5; ilha Y=10.8..15 -> folga 0.3 mm < 0.5 mm) }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(5,10); T.AddPoint(25,10);
      AddRectArea(Doc,mlTopCopper,5,10.8,25,15); Doc.Area(0).Clearance:=0;
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check((Length(Shorts)=1) and (Abs(MinClr-0.3)<0.02),'Track vs island < spot');

      { 4. Ilha com ilha menor que o feixe + sem alarme entre partes ja ligadas }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      AddRectArea(Doc,mlTopCopper,5,5,15,15); Doc.Area(0).Clearance:=0;
      AddRectArea(Doc,mlTopCopper,15.25,5,25,15);
      { Trilha tocando a primeira ilha (ja ligada): nao deve gerar alarme }
      T:=Doc.AddTrack(mlTopCopper,1.0); T.AddPoint(5,10); T.AddPoint(10,10);
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check((Length(Shorts)=1) and (Abs(MinClr-0.25)<0.02),'Island vs island < spot and connected track ignored');

      { 5. As duas faces (Top e Bottom independentes, ambas com curto) }
      AddRectArea(Doc,mlBottomCopper,5,20,15,30);
      AddRectArea(Doc,mlBottomCopper,15.2,20,25,30);
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check((Length(Shorts)=2) and (Abs(MinClr-0.2)<0.02),'Both Top and Bottom short warnings');

      { 6. Mesmas coordenadas em faces opostas nao dao curto entre si }
      Doc.Clear; Doc.BoardW:=60; Doc.BoardH:=40; Doc.DoubleSided:=True;
      AddRectArea(Doc,mlTopCopper,5,5,15,15);
      AddRectArea(Doc,mlBottomCopper,15.1,5,25,15);
      LPApplyComponents(Doc,P);
      Shorts:=P.CheckSpotClearance(MinClr);
      Check(Length(Shorts)=0,'Opposite faces do not short');
    finally Doc.Free; end;
  end;
begin
 try
  P:=TLaserPCBProject.Create; Text:=TStringList.Create;
  FN:=GetTempFileName(GetTempDir,'brd');
  try
    P.CreateBoard(80.5,50.25,1);
    Check((P.Side=lsTop) and (P.CopperLayerName(1)='Top'),'Single Top default');
    P.CreateBoard(80.5,50.25,1,True);
    Check(P.CopperLayerCount=1,'Single copper layer');
    Check(P.Side=lsBottom,'Single sided uses Bottom');
    Check(P.MirrorBottom,'Bottom mirrored by default');
    Near(P.Width,80.5,'Board width mm'); Near(P.Height,50.25,'Board height mm');
    Check((P.Layout.Count=1) and (Length(P.OutlinePaths)=1),'Real board and closed outline');
    Q:=P.WorldPoint(P.Layout.Item(0),LPPoint(10,7));
    Near(Q.X,5+80.5-10,'Bottom mirror in actual machine coordinates');
    Near(Q.Y,12,'Bottom keeps Y');
    P.CreateBoard(80,50,2);
    Check(P.CopperLayerCount=2,'Double copper layer');
    Check(P.CopperLayerName(1)='Top','Double Top');
    Check(P.CopperLayerName(2)='Bottom (espelhada)','Double Bottom');
    P.SelectCopperLayer(1);
    Q:=P.WorldPoint(P.Layout.Item(0),LPPoint(10,7)); Near(Q.X,15,'Top not mirrored');
    P.SelectCopperLayer(2);
    Q:=P.WorldPoint(P.Layout.Item(0),LPPoint(10,7)); Near(Q.X,75,'Bottom mirrored');
    P.CreateBoard(90,60,4);
    Check(P.CopperLayerCount=4,'N copper layers');
    Check(P.CopperLayerName(2)='Inner 1','Inner naming');
    Check(P.CopperLayerName(3)='Inner 2','Second inner naming');
    P.SelectCopperLayer(2);
    Check(P.CurrentCopperLayer=P.CopperSource(2).Layer,'Inner copper selected for CAM');
    Text.Text:='%FSLAX24Y24*%'+#10+'%MOMM*%'+#10+
      '%TF.FileFunction,Copper,L2,Inr*%'+#10+'%ADD10C,1*%'+#10+
      'D10*'+#10+'X100000Y100000D03*'+#10+'M02*';
    Text.SaveToFile(FN); P.ImportFile(FN);
    Check((P.CopperLayerCount=4) and (P.SourceCount=5),'Import replaces template without extra layer');
    Check(not P.CopperSource(2).Template,'Inner Gerber populated');
    Check(P.CopperSource(1).Template,'Inner import preserves Top');
    Check(P.CurrentCopperLayer.ShapeCount>0,'Inner CAM geometry available');
    P.ImportFile(FN);
    Check((P.CopperLayerCount=4) and (P.SourceCount=5),'Reimport preserves stack index');
    Near(P.Width,90,'Imported copper preserves board width');
    Rejected:=False;
    try P.CreateBoard(500,50,2); except on E:Exception do Rejected:=True; end;
    Check(Rejected and (P.CopperLayerCount=4),'Oversize rejected before replacing project');
    Rejected:=False;
    try P.CreateBoard(50,50,0); except on E:Exception do Rejected:=True; end;
    Check(Rejected and (P.CopperLayerCount=4),'Invalid count preserves project');
    P.Clear; Check(P.CopperLayerCount=0,'New job clears stack');
    CheckSpotCases;
    CheckClearPolarity;
    CheckManyIslands;
    WriteLn('PASS: PCB templates, mm dimensions, N layers, Bottom mirror, Gerber replacement and spot clearance');
  finally Text.Free; P.Free; DeleteFile(FN); end;
 except on E:Exception do begin WriteLn('FAIL: ',E.Message); Halt(1); end;
 end;
end.
