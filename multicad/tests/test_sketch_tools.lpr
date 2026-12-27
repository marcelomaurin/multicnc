program test_sketch_tools;
{ MultiCAD: ferramentas de esboco novas - filete, poligono, rasgo, estender,
  elipse, spline, deslocar, espelhar e converter entidades. Cada uma gera um
  perfil fechado utilizavel (quando faz sentido), resolve sem conflito e
  sobrevive a gravar/ler o .mcad. }
{$mode objfpc}{$H+}{$codepage utf8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, Math, multicad_types, multicad_document, multicad_sketch,
  multicad_sketchtools, multicad_profile, multicad_solver, multicad_rebuild, multicad_mesh,
  multicad_equations, multicad_refgeom, multicad_loft, multicad_feature;
var
  D, Loaded: TCadDocument; S, S2: TCadSketch; T: TCadSketchSession;
  E: TSketchEntity; Id, I, N, Checks, Lines, Arcs: Integer; Before, Error: string;
  P: TCadProfileResult; R: Double; RB: TCadRebuilder; MP: TCadMassProps; I3, Ax: TCadMat3x3;
  PM3: TCadVec3; Vars: TCadVarItems; K1, K2: Integer; Pl: TCadPlane; Lf: TCadLoft;

procedure Check(OK: Boolean; const Msg: string);
begin Inc(Checks); if not OK then raise Exception.Create(Msg); end;
procedure Near(A, B, Tol: Double; const Msg: string);
begin Check(Abs(A - B) < Tol, Msg + Format(' (%.6f / %.6f)', [A, B])); end;
procedure Fresh(ATool: TCadSketchToolKind);
begin
  FreeAndNil(T); D.NewPart; S := D.AddSketch('plane:1');
  T := TCadSketchSession.Create(D, S); T.PickTol := 0.2; T.Tool := ATool;
end;
function Snap(X, Y: Double): TCadSnap;
begin Result := Default(TCadSnap); Result.P := V2(X, Y); end;
procedure Count;
var K: Integer;
begin
  Lines := 0; Arcs := 0;
  for K := 0 to S.EntityCount - 1 do
    if not S.Entity(K).Construction then
      case S.Entity(K).Kind of seLine: Inc(Lines); seArc: Inc(Arcs); end;
end;
procedure ClosedArea(Area, Tol: Double; const Msg: string);
begin
  P := CadSketchProfiles(S);
  Check(P.Ok and (Length(P.Regions) = 1), Msg + ': um perfil fechado');
  Near(Abs(P.Regions[0].Outer.Area), Area, Tol, Msg + ': area');
end;
procedure Roundtrip(const Msg: string);
begin
  Before := D.ToJSON;
  Check(Loaded.LoadFromJSON(Before, Error) and (Loaded.ToJSON = Before), Msg + ': grava e le o .mcad');
  Check(T.LastSolve.Status <> ssConflict, Msg + ': sem conflito no solver');
end;

begin
  D := TCadDocument.Create; Loaded := TCadDocument.Create; T := nil;
  try
    try
      { filete de esboco no canto de um retangulo 20 x 10, raio 3 }
      Fresh(tkFillet);
      S.AddRectangle(0, 0, 20, 10); T.FilletRadius := 3;
      Check(T.Click(V2(20, 0)), 'filete aplicado no canto');
      Count; Check((Lines = 4) and (Arcs = 1), 'filete: 4 retas e 1 arco');
      ClosedArea(200 - (9 - Pi * 9 / 4), 0.05, 'filete');
      Roundtrip('filete');

      { poligono: hexagono inscrito em R=10 }
      Fresh(tkPolygon);
      T.Click(V2(0, 0)); Check(T.Click(V2(10, 0)), 'poligono criado');
      Count; Check(Lines = 6, 'poligono: 6 lados');
      ClosedArea(3 * Sqrt(3) / 2 * 100, 0.01, 'hexagono');
      Roundtrip('poligono');

      { rasgo: centros a 20 mm, largura 6 }
      Fresh(tkSlot);
      T.Click(V2(0, 0)); T.Click(V2(20, 0)); Check(T.Click(V2(10, 3)), 'rasgo criado');
      Count; Check((Lines = 2) and (Arcs = 2), 'rasgo: 2 retas e 2 arcos');
      ClosedArea(20 * 6 + Pi * 9, 0.15, 'rasgo');
      Roundtrip('rasgo');

      { estender: reta horizontal ate uma vertical e ate um circulo }
      Fresh(tkExtend);
      Id := S.AddLine(0, 0, 5, 0); S.AddLine(12, -5, 12, 5); S.AddCircle(-10, 0, 3);
      Check(T.Click(V2(5, 0)), 'estende a ponta direita');
      Near(S.Entity(S.EntityIndex(Id)).P2.X, 12, 1E-6, 'chega na reta vertical');
      Check(T.Click(V2(0, 0)), 'estende a ponta esquerda');
      Near(S.Entity(S.EntityIndex(Id)).P1.X, -7, 1E-6, 'chega no circulo');
      Check(not T.Click(V2(12, 5)), 'ponta sem nada adiante nao muda');
      Roundtrip('estender');

      { elipse 10 x 4 }
      Fresh(tkEllipse);
      T.Click(V2(0, 0)); T.Click(V2(10, 0)); Check(T.Click(V2(3, 4)), 'elipse criada');
      Count; Check(Lines = CAD_ELLIPSE_SEGMENTS, 'elipse: contorno de retas');
      ClosedArea(Pi * 10 * 4, Pi * 40 * 0.01, 'elipse');
      Roundtrip('elipse');

      { spline aberta por 4 pontos (Esc encerra) e fechada }
      Fresh(tkSpline);
      T.Click(V2(0, 0)); T.Click(V2(10, 5)); T.Click(V2(20, 0)); T.Click(V2(30, 5));
      T.Cancel;
      Count; Check(Lines = 3 * CAD_SPLINE_SUBDIV, 'spline aberta: 3 trechos');
      N := 0;
      for I := 0 to S.EntityCount - 1 do
      begin
        E := S.Entity(I);
        if (Abs(E.P2.X - 10) < 1E-6) and (Abs(E.P2.Y - 5) < 1E-6) then Inc(N);
      end;
      Check(N = 1, 'spline passa pelo ponto clicado');
      Roundtrip('spline');
      Fresh(tkSpline);
      T.Click(V2(0, 0)); T.Click(V2(10, 0)); T.Click(V2(10, 10)); T.Click(V2(0, 10));
      Check(T.Click(V2(0, 0)), 'spline fechada ao clicar no primeiro ponto');
      P := CadSketchProfiles(S);
      Check(P.Ok and (Length(P.Regions) = 1) and (Abs(P.Regions[0].Outer.Area) > 100),
        'spline fechada vira perfil (curva fora do quadrado)');

      { deslocar: quadrado 10 x 10 para fora 2 mm = 14 x 14 com cantos unidos }
      Fresh(tkSelect);
      Id := S.AddRectangle(0, 0, 10, 10);
      for I := 0 to 3 do Insert(PickItem(Id + I, 0), T.Selection, Length(T.Selection));
      Check(T.OffsetSelection(-2), 'deslocar quadrado');
      Count; Check(Lines = 8, 'deslocar: 4 retas novas');
      P := CadSketchProfiles(S);
      Check(P.Ok, 'deslocar: perfis validos');
      R := 0;
      for I := 0 to High(P.Regions) do R := Max(R, Abs(P.Regions[I].Outer.Area));
      Near(R, 196, 1E-4, 'deslocar: contorno externo 14 x 14');
      Fresh(tkSelect);
      Id := S.AddCircle(0, 0, 5);
      Insert(PickItem(Id, 0), T.Selection, 1);
      Check(T.OffsetSelection(1.5), 'deslocar circulo');
      Near(S.Entity(S.EntityCount - 1).Radius, 6.5, 1E-6, 'circulo deslocado R 6,5');
      Roundtrip('deslocar');

      { espelhar: triangulo espelhado numa linha de centro vertical x = 0 }
      Fresh(tkSelect);
      Id := S.AddLine(2, 0, 6, 0); S.AddLine(6, 0, 2, 4);
      N := S.AddCenterline(0, -5, 0, 5);
      Insert(PickItem(Id, 0), T.Selection, 0); Insert(PickItem(Id + 1, 0), T.Selection, 1);
      Insert(PickItem(N, 0), T.Selection, 2);
      Check(T.MirrorSelection, 'espelhar');
      E := S.Entity(S.EntityCount - 1);
      Near(E.P1.X, -6, 1E-6, 'espelho X'); Near(E.P2.X, -2, 1E-6, 'espelho X2'); Near(E.P2.Y, 4, 1E-6, 'espelho Y');
      Roundtrip('espelhar');

      { converter entidades de outro esboco do mesmo plano }
      FreeAndNil(T); D.NewPart;
      S2 := D.AddSketch('plane:1'); S2.AddRectangle(0, 0, 8, 6); S2.AddCircle(20, 0, 2);
      S := D.AddSketch('plane:1');
      T := TCadSketchSession.Create(D, S); T.PickTol := 0.2;
      Check(T.ConvertFrom(S2, []) = 5, 'converte 5 entidades');
      P := CadSketchProfiles(S);
      Check(P.Ok and (Length(P.Regions) = 2), 'convertido: retangulo e circulo fechados');
      R := 0;
      for I := 0 to High(P.Regions) do
        if Abs(Abs(P.Regions[I].Outer.Area) - 48) < 1E-6 then R := 48;
      Check(R = 48, 'convertido: retangulo 8 x 6');
      Check(T.ConvertFrom(S2, [S2.Entity(4).Id]) = 1, 'converte so a selecionada');
      Roundtrip('converter');

      { momentos de inercia: bloco 10 x 20 x 30 mm (V = 6000) }
      FreeAndNil(T); D.NewPart; S := D.AddSketch('plane:1'); S.AddRectangle(0, 0, 10, 20);
      D.AddExtrude(S.Id, 30);
      RB := TCadRebuilder.Create(D);
      try
        Check(RB.Rebuild = 0, 'bloco reconstruido');
        MP := RB.Body(0).Mesh.MassProps;
        Near(MP.Volume, 6000, 1E-6, 'volume do bloco');
        I3 := MP.Inertia;
        { eixos: X e Y no plano do esboco, Z na espessura (frontal = XY) }
        Near(I3[0, 0], 6000 * (20 * 20 + 30 * 30) / 12, 1E-3, 'Ixx = V(b2+c2)/12');
        Near(I3[1, 1], 6000 * (10 * 10 + 30 * 30) / 12, 1E-3, 'Iyy');
        Near(I3[2, 2], 6000 * (10 * 10 + 20 * 20) / 12, 1E-3, 'Izz');
        Near(I3[0, 1], 0, 1E-3, 'produto Ixy nulo no centro');
        CadCombineInertia([MP, MP], MP.Centroid, I3);
        Near(I3[2, 2], 2 * 6000 * 500 / 12, 1E-3, 'dois corpos iguais no mesmo lugar somam');
        MP.Centroid := V3(MP.Centroid.X + 10, MP.Centroid.Y, MP.Centroid.Z);
        CadCombineInertia([MP], V3(MP.Centroid.X - 10, MP.Centroid.Y, MP.Centroid.Z), I3);
        Near(I3[1, 1], 6000 * 1000 / 12 + 6000 * 100, 1E-3, 'eixos paralelos: Iyy + V.d2');
        CadPrincipalMoments(RB.Body(0).Mesh.MassProps.Inertia, PM3, Ax);
        Near(PM3.X, 250000, 1E-3, 'momento principal menor');
        Near(PM3.Z, 650000, 1E-3, 'momento principal maior');
      finally
        RB.Free;
      end;

      { gerenciador de variaveis: "aresta" e uma cota que depende dela }
      D.NewPart; S := D.AddSketch('plane:1');
      Id := S.AddLine(0, 0, 20, 0); S.AddConstraint(ckHorizontal, Id, 0, 0, 0);
      N := S.AddLine(0, 5, 10, 5); S.AddConstraint(ckHorizontal, N, 0, 0, 0);
      K1 := S.AddDimension(ckDistance, Id, 0, 0, 0, 20);
      K2 := S.AddDimension(ckDistance, N, 0, 0, 0, 10);
      Check(S.SetConstraintText(S.ConstraintIndex(K1), 'aresta=20', Error), 'nome proprio');
      Check(S.SetConstraintText(S.ConstraintIndex(K2), S.Name + '.aresta/2', Error), 'expressao dependente');
      D.SolveAllSketches;
      Vars := CadListVariables(D);
      Check(Length(Vars) = 2, 'duas cotas listadas');
      Check(Vars[0].FullName = S.Name + '.aresta', 'nome completo com nome proprio: ' + Vars[0].FullName);
      Check(Pos('@' + S.Name, Vars[1].FullName) > 0, 'nome automatico D@Esboco');
      Check(CadVarEditText(Vars[0]) = 'aresta = 20', 'texto para editar: ' + CadVarEditText(Vars[0]));
      Check(CadSetVariable(D, Vars[0], '35-10mm', Error), 'muda aresta para 35-10mm: ' + Error);
      D.SolveAllSketches;
      Vars := CadListVariables(D);
      Near(Vars[0].Value, 25, 1E-9, 'aresta = 25');
      Near(Vars[1].Value, 12.5, 1E-9, 'dependente recalculada em cadeia');
      Near(Hypot(S.Entity(S.EntityIndex(N)).P2.X - S.Entity(S.EntityIndex(N)).P1.X, 0), 12.5, 1E-6,
        'o desenho acompanha');
      Check(Vars[0].Name = 'aresta', 'nome preservado sem "nome ="');
      Check(not CadSetVariable(D, Vars[0], 'xyz*2', Error) and (Error <> ''), 'expressao invalida recusada');
      Vars := CadListVariables(D);
      Near(Vars[0].Value, 25, 1E-9, 'valor anterior mantido depois do erro');
      Check(Vars[0].Expr = '35-10mm', 'expressao anterior mantida: ' + Vars[0].Expr);
      Check(CadSetVariable(D, Vars[1], 'meia = aresta/5', Error), 'renomeia a dependente: ' + Error);
      Vars := CadListVariables(D);
      Check((Vars[1].Name = 'meia') and (Abs(Vars[1].Value - 5) < 1E-9), 'nome novo e valor');

      { loft: quadrado 20 x 20 em Z = 0 ate quadrado 10 x 10 em Z = 30 = tronco de piramide }
      D.NewPart; S := D.AddSketch('plane:1'); S.AddRectangle(-10, -10, 10, 10);
      Pl := D.AddPlane(ptOffset, ['plane:1'], 30);
      S2 := D.AddSketch('plane:' + IntToStr(Pl.Id)); S2.AddRectangle(-5, -5, 5, 5);
      Lf := TCadLoft.Create; SetLength(Lf.Sections, 2); Lf.Sections[0] := S.Id; Lf.Sections[1] := S2.Id;
      D.AddFeature(Lf);
      RB := TCadRebuilder.Create(D);
      try
        Check(RB.Rebuild = 0, 'loft reconstruido: ' + Lf.Message);
        Near(RB.TotalVolume, 30 / 3 * (400 + 100 + Sqrt(400 * 100)), 1E-3, 'loft = tronco de piramide (7000 mm3)');
      finally
        RB.Free;
      end;
      Before := D.ToJSON;
      Check(Loaded.LoadFromJSON(Before, Error) and (Loaded.ToJSON = Before), 'loft grava e le o .mcad');
      { circulo R10 ate quadrado 10 x 10, terceira secao circular: volume entre os limites }
      S2.Clear; S2.AddCircle(0, 0, 4);
      RB := TCadRebuilder.Create(D);
      try
        Check(RB.Rebuild = 0, 'loft quadrado -> circulo: ' + Lf.Message);
        R := RB.TotalVolume;
        Check((R > 30 * Pi * 16) and (R < 30 * 400), Format('volume plausivel %.1f', [R]));
      finally
        RB.Free;
      end;
      Lf.Sections[1] := Lf.Sections[0];
      RB := TCadRebuilder.Create(D);
      try
        RB.Rebuild;
        Check(Lf.State = fsError, 'secao repetida da erro');
      finally
        RB.Free;
      end;

      WriteLn('test_sketch_tools: ', Checks, ' conferencias OK');
    except
      on Ex: Exception do begin WriteLn('FALHOU: ', Ex.Message); ExitCode := 1; end;
    end;
  finally
    T.Free; D.Free; Loaded.Free;
  end;
end.
