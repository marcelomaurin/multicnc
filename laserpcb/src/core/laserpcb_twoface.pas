unit laserpcb_twoface;
{ Frente e verso no mesmo G-code. Entre as faces o programa desliga o laser,
  recua e emite M0 com a marca TROCAR FACE: o MultiCNC para, pede para virar a
  placa e so continua com a confirmacao do operador.

  A placa e virada da esquerda para a direita e encosta no mesmo canto. Um
  ponto em X vai para (borda esquerda x 2 + largura da chapa) - X. Vale para
  qualquer rotacao e numero de copias, por isso o verso e espelhado aqui, na
  mesa inteira, e nao copia por copia. }
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils, Math, laserpcb_types, laserpcb_job, laserpcb_project, laserpcb_layout,
  laserpcb_geom, laserpcb_roles, laserpcb_gcode;
const
  LP_FLIP_LINE = 'M0 (MSG,TROCAR FACE: vire a placa da esquerda para a direita)';
{ borda esquerda e largura da chapa usadas; larguras 0 = so as placas }
procedure LPStockEdges(P: TLaserPCBProject; out Left, Width: Double);
{ a camada sai nesta face? corte e furos sem face definida saem no verso, por
  ultimo: cortar antes soltaria a placa }
function LPOnFace(P: TLaserPCBProject; Op: TLPOperation; Bottom: Boolean): Boolean;
function LPTwoFaceProgram(P: TLaserPCBProject): TStringList;
implementation

procedure LPStockEdges(P: TLaserPCBProject; out Left, Width: Double);
var I: Integer; L: TLaserLayoutItem; R: Double;
begin
  if P.StockWidth > 0 then begin Left := P.StockX; Width := P.StockWidth; Exit; end;
  Left := 0; R := 0;
  for I := 0 to P.Layout.Count - 1 do
  begin
    L := P.Layout.Item(I);
    if (I = 0) or (L.X < Left) then Left := L.X;
    if (I = 0) or (L.X + L.PlacedWidth > R) then R := L.X + L.PlacedWidth;
  end;
  Width := R - Left;
end;

function LPOnFace(P: TLaserPCBProject; Op: TLPOperation; Bottom: Boolean): Boolean;
var S: TLPSource;
begin
  if Op.Mode = cmOutline then Exit(Bottom);
  if Op.CopperLayer > 0 then
  begin
    S := P.CopperSource(Op.CopperLayer);
    if S = nil then Exit(False);
    if Bottom then Exit(S.Role = lrBottomCopper) else Exit(S.Role = lrTopCopper);
  end;
  case Op.Mode of
    cmDrillMarks: Result := Bottom;
    cmLayerHatch:
    begin
      if (Op.SourceLayer < 0) or (Op.SourceLayer >= P.SourceCount) then Exit(not Bottom);
      Result := (P.Source(Op.SourceLayer).Role in [lrBottomCopper, lrBottomMask, lrBottomSilk]) = Bottom;
    end;
  else
    Result := True;   { isolar "a face ativa" vale para as duas }
  end;
end;

function FaceJob(P: TLaserPCBProject; Bottom: Boolean): TLaserPCBJob;
const NAMES: array[Boolean] of string = ('Frente', 'Verso');
var I, K, N: Integer; Raw: TLaserPCBJob; Pt: TPathPoint; Left, Width: Double; Errors: TStringList;
  Role: TLPLayerRole; Z: TKeepOut; Out_: Boolean;
begin
  if Bottom then begin Role := lrBottomCopper; P.Side := lsBottom; end
  else begin Role := lrTopCopper; P.Side := lsTop; end;
  P.ActiveCopperIndex := 0;
  for I := 1 to P.CopperLayerCount do
    if P.CopperSource(I).Role = Role then P.SelectCopperLayer(I);
  N := 0;
  for I := 0 to P.OperationCount - 1 do
    with P.Operation(I) do
    begin
      Output := Output and LPOnFace(P, P.Operation(I), Bottom);
      Show := Output;
      if Output then begin Inc(N); CopperLayer := 0; end;
    end;
  if N = 0 then raise Exception.Create(NAMES[Bottom] + ': nenhuma camada com Saída ligada nesta face.');
  P.MirrorBottom := False;
  P.GenerateOperations;
  Errors := TStringList.Create;
  try
    if not P.ValidateOperations(Errors, False) then
      raise Exception.Create(NAMES[Bottom] + ': ' + Trim(Errors.Text));
  finally Errors.Free; end;
  Result := P.BuildOperationsJob;
  if not Bottom then Exit;
  Raw := Result;
  Result := TLaserPCBJob.Create;
  try
    Result.Profile := Raw.Profile; Result.Width := Raw.Width; Result.Height := Raw.Height; Result.Side := lsBottom;
    LPStockEdges(P, Left, Width);
    for I := 0 to Raw.Count - 1 do
    begin
      Pt := Raw.RawPoint(I);
      Pt.X := 2 * Left + Width - Pt.X;
      Out_ := (Pt.X < -1e-6) or (Pt.X > P.Layout.BedWidth + 1e-6);
      for K := 0 to P.Layout.KeepOutCount - 1 do
      begin
        Z := P.Layout.KeepOut(K);
        Out_ := Out_ or ((Pt.X > Z.X) and (Pt.X < Z.X + Z.Width) and (Pt.Y > Z.Y) and (Pt.Y < Z.Y + Z.Height));
      end;
      if Out_ then
        raise Exception.Create('Verso: com a placa virada o desenho sai da mesa ou entra numa zona proibida. ' +
          'Confira a borda e a largura da chapa.');
      Result.AddPointWithParams(Pt.X, Pt.Y, Pt.LaserOn, Pt.Power, Pt.Feed);
    end;
    Raw.Free;
  except
    Raw.Free; Result.Free;
    raise;
  end;
end;

function LPTwoFaceProgram(P: TLaserPCBProject): TStringList;
type TSaved = record Output, Show: Boolean; Copper: Integer; end;
var Saved: array of TSaved; I, Copper: Integer; Side: TPCBLayerSide; Mirror, Cut: Boolean;
  Face: Boolean; J: TLaserPCBJob;

  procedure Restore;
  var K: Integer;
  begin
    for K := 0 to P.OperationCount - 1 do
      with P.Operation(K) do
      begin Output := Saved[K].Output; Show := Saved[K].Show; CopperLayer := Saved[K].Copper; end;
  end;

begin
  if P.HasSVG then raise Exception.Create('Frente e verso requer uma placa PCB; o SVG tem uma face só.');
  if not FiniteNumber(P.StockX) or not FiniteNumber(P.StockWidth) or (P.StockWidth < 0) then
    raise Exception.Create('Borda ou largura da chapa inválida.');
  { corte so por ultimo: depois dele a placa esta solta }
  Cut := False;
  for I := 0 to P.OperationCount - 1 do
    if P.Operation(I).Output then
      if P.Operation(I).Mode = cmOutline then Cut := True
      else if Cut and LPOnFace(P, P.Operation(I), True) then
        raise Exception.Create('Deixe o corte da placa como última camada: depois dele a placa fica solta.');
  Saved := nil;
  SetLength(Saved, P.OperationCount);
  for I := 0 to High(Saved) do
  begin
    Saved[I].Output := P.Operation(I).Output; Saved[I].Show := P.Operation(I).Show;
    Saved[I].Copper := P.Operation(I).CopperLayer;
  end;
  Side := P.Side; Copper := P.ActiveCopperIndex; Mirror := P.MirrorBottom;
  Result := TStringList.Create;
  try
    try
      TLaserGCodeExporter.AddHeader(Result);
      Result.Add('; Frente e verso: M0 TROCAR FACE entre as faces');
      for Face := False to True do
      begin
        if Face then
        begin
          Result.Add('M5'); Result.Add('G0 X0 Y0');
          Result.Add(LP_FLIP_LINE);
          Result.Add('; FACE 2/2 VERSO');
          Result.Add('G21'); Result.Add('G90'); Result.Add('G94'); Result.Add('M5');
        end
        else Result.Add('; FACE 1/2 FRENTE');
        Restore;
        J := FaceJob(P, Face);
        try TLaserGCodeExporter.AppendJob(J, Result); finally J.Free; end;
      end;
      Result.Add('M5');
    except
      Result.Free;
      raise;
    end;
  finally
    Restore;
    P.Side := Side; P.ActiveCopperIndex := Copper; P.MirrorBottom := Mirror;
    P.InvalidateOperations;
  end;
end;

end.
