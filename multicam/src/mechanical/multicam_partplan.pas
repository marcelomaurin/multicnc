unit multicam_partplan;
{$mode objfpc}{$H+}
{ Percurso completo de uma peca lida da malha (multisuite_partfeatures):
  faceamento do excesso de material, bolsoes, furos e recortes passantes e,
  por ultimo, o contorno externo com pontes para a peca nao soltar.

  Zero da peca: canto inferior esquerdo da caixa da peca, Z no topo do
  material (profundidades negativas). }
interface
uses Classes, SysUtils, Math, multicam_types, multicam_job, multicam_hsm, multicam_mechanical,
  multisuite_geometry, multisuite_partfeatures;

type
  TPartPlanOptions = record
    TabCount: Integer;       // pontes no contorno externo (0 = nenhuma)
    TabWidth: Double;        // mm
    TabHeight: Double;       // mm acima do fundo
    ThroughExtra: Double;    // mm abaixo da peca nos cortes passantes
    StockExtraTop: Double;   // mm de material acima da peca (faceamento)
  end;

function DefaultPartPlanOptions: TPartPlanOptions;
{ Selected[i] liga ou desliga A.Features[i]; vazio = todas. Devolve o numero de operacoes geradas. }
function BuildPartJob(J: TCamJob; const A: TPartAnalysis; const Selected: array of Boolean;
  const O: TPartPlanOptions; Log: TStrings): Integer;
function CirclePolygon(CX, CY, D: Double; Segments: Integer = 72): TPolygon2D;

implementation

function DefaultPartPlanOptions: TPartPlanOptions;
begin
  Result.TabCount := 4; Result.TabWidth := 6; Result.TabHeight := 1.5;
  Result.ThroughExtra := 0.2; Result.StockExtraTop := 0;
end;

function CirclePolygon(CX, CY, D: Double; Segments: Integer): TPolygon2D;
var I: Integer;
begin
  SetLength(Result, Segments);
  for I := 0 to Segments - 1 do
    Result[I] := Pt(CX + D / 2 * Cos(2 * Pi * I / Segments), CY + D / 2 * Sin(2 * Pi * I / Segments));
end;

function NewTemp(J: TCamJob): TCamJob;
begin
  Result := TCamJob.Create;
  Result.Tool := J.Tool; Result.Settings := J.Settings; Result.Stock := J.Stock;
end;

{ acrescenta a operacao T ao trabalho, subindo para a altura segura entre elas }
procedure Append(J, T: TCamJob; ZShift: Double);
var I: Integer; M: TPathMove;
begin
  if T.Count = 0 then Exit;
  if J.Count > 0 then
  begin
    M := J.Move(J.Count - 1);
    if M.P.Z < J.Settings.SafeZ then J.AddMove(M.P.X, M.P.Y, J.Settings.SafeZ, True);
  end;
  for I := 0 to T.Count - 1 do
  begin
    M := T.Move(I);
    if M.P.Z < J.Settings.SafeZ - 1e-9 then J.AddMove(M.P.X, M.P.Y, M.P.Z - ZShift, M.Rapid)
    else J.AddMove(M.P.X, M.P.Y, M.P.Z, M.Rapid);
  end;
  M := J.Move(J.Count - 1);
  if M.P.Z < J.Settings.SafeZ then J.AddMove(M.P.X, M.P.Y, J.Settings.SafeZ, True);
end;

procedure Peck(J: TCamJob; X, Y, FinalDepth: Double);
var Z: Double;
begin
  J.AddMove(X, Y, J.Settings.SafeZ, True);
  J.AddMove(X, Y, 0.5, True);
  Z := 0;
  repeat
    Z := Max(FinalDepth, Z - J.Settings.StepDown);
    J.AddMove(X, Y, Z, False);
    if Z > FinalDepth then J.AddMove(X, Y, Z + 0.5, True); // alivia o cavaco
  until Z <= FinalDepth;
  J.AddMove(X, Y, J.Settings.SafeZ, True);
end;

function BuildPartJob(J: TCamJob; const A: TPartAnalysis; const Selected: array of Boolean;
  const O: TPartPlanOptions; Log: TStrings): Integer;
var T: TCamJob; I, Pass, Rings: Integer; F: TPartFeature; Dt, Shift, Z, Margin, MinSide: Double;
  Tabs: TTabSettings; Order: array of Integer;

  function Use(Idx: Integer): Boolean;
  begin
    Result := (Length(Selected) = 0) or ((Idx <= High(Selected)) and Selected[Idx]);
  end;

  procedure Note(const S: string);
  begin
    if Log <> nil then Log.Add(S);
  end;

begin
  Result := 0;
  J.Clear;
  if not A.Ok then begin Note('Peca nao analisada: ' + A.Error); Exit; end;
  Dt := J.Tool.Diameter;
  if (Dt <= 0) or (J.Settings.StepDown <= 0) then begin Note('Configure diametro da fresa e passo de descida.'); Exit; end;
  Shift := Max(0, O.StockExtraTop);
  T := nil;
  try
    { 1. faceamento do excesso acima da peca }
    if Shift > 0 then
    begin
      Margin := Dt / 2;
      Z := 0;
      repeat
        Z := Max(-Shift, Z - J.Settings.StepDown);
        T := NewTemp(J); T.Settings.StepOver := 0.4;
        TMechanicalCAM.Facing(T, -Margin, -Margin, A.SizeX + 2 * Margin, A.SizeY + 2 * Margin, Z);
        Append(J, T, 0); FreeAndNil(T);
      until Z <= -Shift;
      Inc(Result);
      Note(Format('Faceamento: %.2f mm acima da peca', [Shift]));
    end;
    { 2. bolsoes, do mais raso ao mais fundo; 3. furos e recortes; 4. contorno }
    SetLength(Order, 0);
    for Pass := 0 to 2 do
      for I := 0 to High(A.Features) do
        if Use(I) and (((Pass = 0) and (A.Features[I].Kind = pfPocket)) or
          ((Pass = 1) and (A.Features[I].Kind in [pfThroughHole, pfThroughCut])) or
          ((Pass = 2) and (A.Features[I].Kind = pfOutline))) then
        begin
          SetLength(Order, Length(Order) + 1); Order[High(Order)] := I;
        end;
    { bolsoes rasos antes dos fundos (o degrau de cima abre caminho) }
    for I := 0 to High(Order) - 1 do
      for Pass := I + 1 to High(Order) do
        if (A.Features[Order[I]].Kind = pfPocket) and (A.Features[Order[Pass]].Kind = pfPocket) and
          (A.Features[Order[Pass]].Depth < A.Features[Order[I]].Depth) then
        begin
          Rings := Order[I]; Order[I] := Order[Pass]; Order[Pass] := Rings;
        end;

    for I := 0 to High(Order) do
    begin
      F := A.Features[Order[I]];
      T := NewTemp(J);
      try
        case F.Kind of
          pfPocket:
            begin
              Rings := THSMCAM.OffsetPocket(T, F.Shape, -F.Depth);
              if Rings = 0 then Note('Ignorado (menor que a fresa): ' + PartFeatureText(F))
              else begin Append(J, T, Shift); Inc(Result); Note('Bolsao: ' + PartFeatureText(F)); end;
            end;
          pfThroughHole, pfThroughCut:
            begin
              if F.IsCircle and (F.Diameter < Dt * 0.98) then
                Note(Format('Ignorado: furo de %.2f mm e menor que a fresa de %.2f mm (use broca ou fresa menor).', [F.Diameter, Dt]))
              else if F.IsCircle and (F.Diameter <= Dt * 1.02) then
              begin
                Peck(T, F.CenterX, F.CenterY, -(F.Depth + O.ThroughExtra));
                Append(J, T, Shift); Inc(Result); Note('Furacao: ' + PartFeatureText(F));
              end
              else
              begin
                MinSide := Min(F.SizeX, F.SizeY);
                if MinSide <= 4 * Dt then
                begin
                  if F.IsCircle then Rings := THSMCAM.OffsetPocket(T, CirclePolygon(F.CenterX, F.CenterY, F.Diameter), -(F.Depth + O.ThroughExtra))
                  else Rings := THSMCAM.OffsetPocket(T, F.Shape, -(F.Depth + O.ThroughExtra));
                  if Rings = 0 then Note('Ignorado (menor que a fresa): ' + PartFeatureText(F))
                  else begin Append(J, T, Shift); Inc(Result); Note('Esvaziado: ' + PartFeatureText(F)); end;
                end
                else
                begin
                  THSMCAM.CompensatedProfile(T, F.Shape, csInside, -(F.Depth + O.ThroughExtra), 0, False, NoTabs);
                  Append(J, T, Shift); Inc(Result);
                  Note('Contorno interno: ' + PartFeatureText(F) + ' (o miolo solta no fim; prenda-o antes do ultimo passe)');
                end;
              end;
            end;
          pfOutline:
            begin
              Tabs := NoTabs;
              if O.TabCount > 0 then
              begin
                Tabs.Count := O.TabCount; Tabs.Width := O.TabWidth;
                Tabs.Height := Min(O.TabHeight, F.Depth * 0.5);
              end;
              THSMCAM.CompensatedProfile(T, F.Shape, csOutside, -(F.Depth + O.ThroughExtra), 0, False, Tabs);
              Append(J, T, Shift); Inc(Result);
              if Tabs.Count > 0 then
                Note(Format('Contorno externo com %d pontes de %.1f mm: %s', [Tabs.Count, Tabs.Width, PartFeatureText(F)]))
              else
                Note('Contorno externo sem pontes: ' + PartFeatureText(F));
            end;
        end;
      finally
        FreeAndNil(T);
      end;
    end;
  except
    on E: Exception do begin T.Free; Note('Erro ao gerar percurso: ' + E.Message); J.Clear; Result := 0; Exit; end;
  end;
  J.Operation := coProfileOutside;
end;

end.
