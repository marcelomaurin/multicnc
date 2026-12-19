unit multicad_equations;

{ MultiCAD - gerenciador de variaveis e equacoes (como "Equacoes" do
  SolidWorks): lista num lugar so todas as cotas dirigentes da peca, com o
  nome completo ("Esboço1.aresta" para nome proprio, "D1@Esboço1" para o
  automatico), a expressao digitada e o valor calculado, e permite trocar a
  expressao ou o nome de cada uma. A reconstrucao recalcula tudo em cadeia
  (TCadDocument.ApplyExpressions). Sem LCL: a janela fica em
  ui/multicad_equationsdlg. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, multicad_types, multicad_feature, multicad_document, multicad_sketch, multicad_solver;

type
  TCadVarItem = record
    SketchId: Integer;
    ConstraintId: Integer;
    Sketch: string;       { nome do esboco }
    Name: string;         { "aresta" ou "D1" }
    FullName: string;     { "Esboço1.aresta" ou "D1@Esboço1" }
    Custom: Boolean;      { nome proprio }
    Expr: string;         { expressao digitada (vazio = valor fixo) }
    Value: Double;        { mm ou graus }
    Angle: Boolean;
  end;
  TCadVarItems = array of TCadVarItem;

{ Todas as cotas dirigentes da peca, na ordem da arvore. }
function CadListVariables(ADoc: TCadDocument): TCadVarItems;
{ Texto para editar: "aresta = 35-10mm" (nome proprio) ou so a expressao. }
function CadVarEditText(const V: TCadVarItem): string;
{ Troca a expressao (e/ou o nome: "novo = expr") e recalcula o esboco. Se
  der erro ou conflito, volta ao que era e devolve False com AError. }
function CadSetVariable(ADoc: TCadDocument; const V: TCadVarItem; const AText: string;
  out AError: string): Boolean;

implementation

function CadListVariables(ADoc: TCadDocument): TCadVarItems;
var
  I, J: Integer;
  F: TCadFeature;
  S: TCadSketch;
  C: TSketchConstraint;
  V: TCadVarItem;
begin
  Result := nil;
  for I := 0 to ADoc.Count - 1 do
  begin
    F := ADoc[I];
    if not (F is TCadSketch) then
      Continue;
    S := TCadSketch(F);
    for J := 0 to S.ConstraintCount - 1 do
    begin
      C := S.Constraint(J);
      if not IsDimensionKind(C.Kind) or not C.Driving or (C.DimName = '') then
        Continue;
      V := Default(TCadVarItem);
      V.SketchId := S.Id;
      V.ConstraintId := C.Id;
      V.Sketch := S.Name;
      V.Name := C.DimName;
      V.Custom := S.HasCustomDimName(J);
      if V.Custom then
        V.FullName := S.Name + '.' + C.DimName
      else
        V.FullName := C.DimName + '@' + S.Name;
      V.Expr := C.Expr;
      V.Value := C.Value;
      V.Angle := C.Kind = ckAngle;
      Insert(V, Result, Length(Result));
    end;
  end;
end;

function CadVarEditText(const V: TCadVarItem): string;
begin
  if V.Expr <> '' then
    Result := V.Expr
  else
    Result := FormatFloat('0.####', V.Value);
  if V.Custom then
    Result := V.Name + ' = ' + Result;
end;

function CadSetVariable(ADoc: TCadDocument; const V: TCadVarItem; const AText: string;
  out AError: string): Boolean;
var
  F: TCadFeature;
  S: TCadSketch;
  Idx: Integer;
  Old: TSketchConstraint;
  Txt, N, E: string;
  R: TSketchSolveResult;
begin
  Result := False;
  AError := '';
  F := ADoc.FindById(V.SketchId);
  if not (F is TCadSketch) then
  begin
    AError := 'Esboço não encontrado: ' + V.Sketch;
    Exit;
  end;
  S := TCadSketch(F);
  Idx := S.ConstraintIndex(V.ConstraintId);
  if Idx < 0 then
  begin
    AError := 'Cota não encontrada: ' + V.FullName;
    Exit;
  end;
  Old := S.Constraint(Idx);
  Txt := Trim(AText);
  if Txt = '' then
  begin
    AError := 'Digite um valor ou uma expressão';
    Exit;
  end;
  { sem "nome =" numa cota com nome proprio: mantem o nome }
  if V.Custom and not CadSplitNamedValue(Txt, N, E) then
    Txt := V.Name + '=' + Txt;
  if not S.SetConstraintText(Idx, Txt, AError) then
    Exit;
  R := ADoc.SolveSketch(S);
  if R.Status = ssConflict then
  begin
    AError := R.Message;
    { volta ao que era: nome, expressao e valor }
    S.SetConstraintText(Idx, Old.DimName + '=0', N);
    S.SetConstraintExpr(Idx, Old.Expr);
    S.SetConstraintValue(Idx, Old.Value);
    ADoc.SolveSketch(S);
    Exit;
  end;
  ADoc.Modified := True;
  Result := True;
end;

end.
