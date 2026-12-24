program gen_samples;
{ Gera os arquivos de projects/samples: placas roteadas, Gerber, lista de
  pecas, projetos do MakeRouter, G-code e figuras. Os textos dos README.md sao
  escritos a mao; so os trechos entre <!-- gerado --> e <!-- fim --> mudam.
  Uso: gen_samples <raiz do repositorio> }
{$mode objfpc}{$H+}
uses
  Interfaces, Classes, SysUtils, Math, Types, Graphics, makepcb_model, makepcb_library, makepcb_bom,
  makepcb_route, makepcb_drc, makepcb_gerber, makepcb_render, makepcb_font, makerouter_types, makerouter_project,
  makerouter_cam, makerouter_gcode, makerouter_sim;
var
  Root: string;
  Doc: TMPDocument;
  Pr: TMRProject;
  Failed: Boolean = False;
  Inv: TFormatSettings;

procedure Fail(const S: string);
begin
  WriteLn('ERRO: ', S); Failed := True;
end;

procedure SavePNG(B: TBitmap; const FN: string);
var P: TPortableNetworkGraphic;
begin
  P := TPortableNetworkGraphic.Create;
  try P.Assign(B); P.SaveToFile(FN); finally P.Free; end;
end;

{ troca o trecho gerado do README, que tem de existir }
procedure UpdateReadme(const Dir, Body: string);
const A = '<!-- gerado -->'; Z = '<!-- fim -->';
var L: TStringList; S: string; I, J: Integer; FN: string;
begin
  FN := Dir + 'README.md';
  if not FileExists(FN) then begin Fail('falta ' + FN); Exit; end;
  L := TStringList.Create;
  try
    L.LineBreak := #10;
    L.LoadFromFile(FN); S := L.Text;
    I := Pos(A, S); J := Pos(Z, S);
    if (I = 0) or (J < I) then begin Fail('sem marcas em ' + FN); Exit; end;
    L.Text := Copy(S, 1, I + Length(A) - 1) + #10 + Body + Copy(S, J, MaxInt);
    L.SaveToFile(FN);
  finally L.Free; end;
end;

{ ---- placas ---- }

procedure Board(const AName: string; W, H, Track: Double; Parts: array of string; Title: string = '');
var I: Integer; F: TStringArray; FP: TMPFootprint; C: TMPComponent;
begin
  Doc.Clear;
  Doc.Name := AName; Doc.BoardW := W; Doc.BoardH := H;
  Doc.TrackWidth := Track; Doc.Clearance := 0.4; Doc.Grid := 1.27; Doc.DoubleSided := False;
  for I := 0 to High(Parts) do
  begin
    F := Parts[I].Split('|');          { ref|footprint|valor|x|y|giro }
    FP := MakePCBLibrary.Find(F[1]);
    if FP = nil then begin Fail('footprint ' + F[1]); Continue; end;
    C := Doc.AddComponent(FP, StrToFloat(F[3], Inv), StrToFloat(F[4], Inv));
    C.Ref := F[0]; C.Value := F[2]; C.Rotation := StrToInt(F[5]);
  end;
  for I := 0 to 3 do
  begin
    C := Doc.AddComponent(MakePCBLibrary.Find('Furo de fixacao M3'), 4 + (I mod 2) * (W - 8), 4 + (I div 2) * (H - 8));
    C.Ref := 'H' + IntToStr(I + 1);
  end;
  if Title <> '' then Doc.AddText(Title, W / 2 - MPTextWidth(Title, 2) / 2, 1.6, 2, mlTopSilk);
end;

{ "GND: U1.8 C1.2" - numero = posicao do terminal, a partir de 1 }
procedure Nets(const N: array of string);
var I, J, A, PA, B, PB: Integer; F: TStringArray; S: string;
  procedure Pin(const T: string; out C, P: Integer);
  var K: Integer;
  begin
    K := Pos('.', T); C := Doc.IndexOfComponent(Doc.FindComponent(Copy(T, 1, K - 1))); P := StrToInt(Copy(T, K + 1, 9)) - 1;
    if (C < 0) or (P < 0) or (P >= Doc.Component(C).PadCount) then raise Exception.Create('terminal ' + T);
  end;
begin
  for I := 0 to High(N) do
  begin
    S := Trim(Copy(N[I], Pos(':', N[I]) + 1, MaxInt)); F := S.Split(' ');
    Pin(F[0], A, PA);
    for J := 1 to High(F) do begin Pin(F[J], B, PB); Doc.AddWire(A, PA, B, PB); A := B; PA := PB; end;
  end;
  Doc.Changed;
end;

procedure DrawBoard(const FN: string);
var B: TBitmap; R: TMPRenderer; V: TMPViewport; Mg: Integer; K: Double; HH: Integer;
begin
  { esquerda: pecas; direita: cobre visto por cima }
  K := Min(9, 760 / Doc.BoardW); Mg := 12; HH := Round(Doc.BoardH * K) + 2 * Mg;
  B := TBitmap.Create; R := TMPRenderer.Create;
  try
    B.SetSize(2 * (Round(Doc.BoardW * K) + 2 * Mg), HH);
    B.Canvas.Brush.Color := clWhite; B.Canvas.FillRect(0, 0, B.Width, HH);
    R.Doc := Doc; R.ShowGrid := False; R.ShowRatsnest := False; V.Scale := K; V.OX := B.Width / 2 + Mg; V.OY := HH - Mg;
    R.Mode := vmNormal; R.Paint(B.Canvas, V, Rect(B.Width div 2, 0, B.Width, HH));
    V.OX := Mg; R.Mode := vmRealWorld; R.Paint(B.Canvas, V, Rect(0, 0, B.Width div 2, HH));
    SavePNG(B, FN);
  finally R.Free; B.Free; end;
end;

procedure FinishBoard(const Sub, FN, Ligacoes: string);
var Dir, S: string; R: TMPRouter; Res: TMPRouteResult; Iss: TMPDrcIssues; I, Holes, Tr: Integer; Bom: TMPBOM; L: TStringList; Best: Integer;
begin
  Dir := Root + 'projects/samples/' + Sub + '/';
  Best := 0;
  { uma face; se nao fechar, duas }
  repeat
    MPRipUp(Doc);
    R := TMPRouter.Create(Doc, Doc.TrackWidth, Doc.Clearance);
    try Res := R.RouteAll; finally R.Free; end;
    Best := Length(MPPendingConnections(Doc));
    if (Best = 0) or Doc.DoubleSided then Break;
    Doc.DoubleSided := True;
  until False;
  Iss := MPCheckDesign(Doc);
  WriteLn(Sub, ': ', Doc.ComponentCount, ' pecas, faces=', 1 + Ord(Doc.DoubleSided), ' pendentes=', Best, ' vias=', Res.Vias, ' DRC=', Length(Iss));
  for I := 0 to High(Iss) do Fail(Sub + ' ' + Iss[I].Text);
  if Best > 0 then Fail(Sub + ' ligacoes pendentes');
  Doc.SaveToFile(Dir + FN + '.mpcb');
  L := TStringList.Create;
  try
    ForceDirectories(Dir + 'gerber');
    MPExportFabrication(Doc, MPDefaultFabOptions(Dir + 'gerber', FN), L);
    Bom := MPBuildBOM(Doc);
    L.Text := MPBOMToCSV(Bom); L.SaveToFile(Dir + 'lista_de_pecas.csv');
  finally L.Free; end;
  DrawBoard(Dir + 'placa.png');
  Holes := 0; Tr := 0;
  for I := 0 to Doc.ComponentCount - 1 do
  begin
    for Tr := 0 to Doc.Component(I).PadCount - 1 do if Doc.Component(I).Footprint.Pads[Tr].Drill > 0 then Inc(Holes);
  end;
  S := Format('![Placa](placa.png)'#10#10'**Placa:** %.0f x %.0f mm, %s, trilha de %.1f mm, folga de %.1f mm, %d furos. Roteada por completo, sem erro na verificação (DRC).'#10#10,
    [Doc.BoardW, Doc.BoardH, BoolToStr(Doc.DoubleSided, 'duas faces', 'uma face (cobre embaixo)'), Doc.TrackWidth, Doc.Clearance, Holes], Inv);
  S := S + '### Lista de peças'#10#10'| Qtd. | Valor | Encapsulamento | Referências |'#10'| ---: | --- | --- | --- |'#10;
  for I := 0 to High(Bom) do
    S := S + Format('| %d | %s | %s | %s |'#10, [Bom[I].Quantity, Bom[I].Value, Bom[I].Footprint, Bom[I].Refs]);
  S := S + #10'### Ligações'#10#10'O número depois do ponto é o terminal (no CI, o pino).'#10#10 + Ligacoes + #10;
  UpdateReadme(Dir, S);
end;

procedure MakeBoard(const Sub, FN, Title: string; W, H, Track: Double; const Parts, N: array of string);
var S: string; I, K: Integer;
begin
  Board(Title, W, H, Track, Parts, Title);
  Nets(N);
  S := '| Rede | Terminais |'#10'| --- | --- |'#10;
  for I := 0 to High(N) do
  begin
    K := Pos(':', N[I]);
    S := S + '| ' + Copy(N[I], 1, K - 1) + ' | ' + StringReplace(Trim(Copy(N[I], K + 1, MaxInt)), ' ', ', ', [rfReplaceAll]) + ' |'#10;
  end;
  FinishBoard(Sub, FN, S);
end;

{$I gen_samples_boards.inc}
{$I gen_samples_router.inc}

begin
  Inv := DefaultFormatSettings; Inv.DecimalSeparator := '.'; Inv.ThousandSeparator := #0;
  Root := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  if not DirectoryExists(Root + 'projects') then begin WriteLn('Uso: gen_samples <raiz do repositorio>'); Halt(2); end;
  Doc := TMPDocument.Create; Pr := TMRProject.Create;
  try
    try AllBoards; AllRouter; except on E: Exception do Fail(E.Message); end;
  finally Pr.Free; Doc.Free; end;
  if Failed then Halt(1);
  WriteLn('PASS: exemplos gerados');
end.
