unit multiphysics_fatigue;

{ Vida util de uma peca: fadiga por tensao (curva S-N), dano acumulado de
  Miner e perda de espessura por corrosao.

  Curva S-N de Basquin entre 0,9 Su em 1e3 ciclos e o limite de fadiga Se em
  1e6; com limite de fadiga (aco) a vida abaixo de Se e infinita, sem ele
  (aluminio) a reta continua. Tensao media corrigida por Goodman:
  Sar = Sa / (1 - Sm / Su). Para mais de um carregamento soma-se n / N (Miner).
  ESTIMATIVA: dado de catalogo, sem ensaio do material. }

{$mode objfpc}{$H+}

interface

uses SysUtils, Math, multiphysics_types, multiphysics_degradation;

type
  TFatigueMaterial = record
    Su: Double;               { tensao de ruptura, Pa }
    Se: Double;               { limite de fadiga corrigido, Pa, em 1e6 ciclos }
    HasLimit: Boolean;        { abaixo de Se nao falha }
  end;

  TFatigueLoad = record
    MaxStress, MinStress: Double;   { Pa }
    CyclesPerDay: Double;
  end;
  TFatigueLoads = array of TFatigueLoad;

  TLifePoint = record
    Years, Thickness, Damage, MaxStress: Double;
  end;

  TLifeResult = record
    Ok: Boolean;
    Message: string;
    Cycles: Double;           { do pior carregamento, sem corrosao; Infinity = nao falha }
    FatigueYears: Double;     { so fadiga, sem corrosao }
    LifeYears: Double;        { com a corrosao; Infinity = passa do horizonte }
    Damage: Double;           { no fim do horizonte pedido }
    SafetyStatic: Double;     { escoamento / tensao maxima, peca nova }
    History: array of TLifePoint;
  end;

{ amplitude equivalente com media zero; Infinity quando a media passa de Su }
function GoodmanAmplitude(MaxS, MinS, Su: Double): Double;
function CyclesToFailure(const M: TFatigueMaterial; Sar: Double): Double;
{ corrosao afina a peca e a tensao sobe na proporcao (Exponent 1 = tracao,
  2 = flexao de chapa); Rate em mm/ano }
function EstimateLife(const M: TFatigueMaterial; Yield: Double; const Loads: TFatigueLoads;
  ThicknessMM, RateMMYear, Horizon: Double; Exponent: Double = 1): TLifeResult;
{ taxa de corrosao pelo ambiente, com o modelo de multiphysics_degradation }
function CorrosionRateMMYear(const E: TCorrosionEnvironment; BaseRate: Double): Double;

implementation

function GoodmanAmplitude(MaxS, MinS, Su: Double): Double;
var
  Sa, Sm: Double;
begin
  Sa := Abs(MaxS - MinS) / 2;
  Sm := (MaxS + MinS) / 2;
  if Sm <= 0 then Exit(Sa);          { compressao media nao ajuda na conta: lado seguro }
  if Sm >= Su then Exit(Infinity);
  Result := Sa / (1 - Sm / Su);
end;

function CyclesToFailure(const M: TFatigueMaterial; Sar: Double): Double;
var
  B, S3: Double;
begin
  if Sar <= 0 then Exit(Infinity);
  if IsInfinite(Sar) or (Sar >= M.Su) then Exit(1);
  if M.HasLimit and (Sar <= M.Se) then Exit(Infinity);
  S3 := 0.9 * M.Su;
  B := Log10(S3 / M.Se) / 3;         { inclinacao entre 1e3 e 1e6 }
  if Sar >= S3 then
    { de 1 ciclo em Su ate 1e3 em 0,9 Su }
    Result := Power(10, 3 * Log10(M.Su / Sar) / Log10(1 / 0.9))
  else
    Result := 1e3 * Power(S3 / Sar, 1 / B);
end;

function CorrosionRateMMYear(const E: TCorrosionEnvironment; BaseRate: Double): Double;
var
  S: TDegradationState;
  C: TCorrosionModel;
  Mt: TMaterial;
begin
  InitDegradation(S, 1e6);
  Mt := Default(TMaterial);
  C.BaseRateMMPerYear := BaseRate; C.ActivationPer10C := 2; C.HumidityThreshold := 0.4;
  CorrosionStep(S, Mt, E, C, 365.25 * 24 * 3600);
  Result := S.InitialThickness - S.Thickness;
end;

function EstimateLife(const M: TFatigueMaterial; Yield: Double; const Loads: TFatigueLoads;
  ThicknessMM, RateMMYear, Horizon, Exponent: Double): TLifeResult;
const
  N = 400;
var
  I, K: Integer;
  F, Dt, T, D, DYear, Peak, Smax, Th: Double;
  Failed: Boolean;

  function YearDamage(Factor: Double): Double;
  var
    J: Integer;
    C: Double;
  begin
    Result := 0;
    for J := 0 to High(Loads) do
    begin
      if Loads[J].CyclesPerDay <= 0 then Continue;
      C := CyclesToFailure(M, GoodmanAmplitude(Loads[J].MaxStress * Factor, Loads[J].MinStress * Factor, M.Su));
      if not IsInfinite(C) then Result := Result + Loads[J].CyclesPerDay * 365.25 / C;
    end;
  end;

begin
  Result := Default(TLifeResult);
  if (M.Su <= 0) or (M.Se <= 0) or (M.Se >= 0.9 * M.Su) then
  begin
    Result.Message := 'Informe a tensao de ruptura e um limite de fadiga menor que ela.';
    Exit;
  end;
  if (Length(Loads) = 0) or (ThicknessMM <= 0) or (Horizon <= 0) then
  begin
    Result.Message := 'Informe o carregamento, a espessura e o tempo de estudo.';
    Exit;
  end;
  Smax := 0; Result.Cycles := Infinity;
  for I := 0 to High(Loads) do
  begin
    Smax := Max(Smax, Max(Abs(Loads[I].MaxStress), Abs(Loads[I].MinStress)));
    Result.Cycles := Min(Result.Cycles, CyclesToFailure(M, GoodmanAmplitude(Loads[I].MaxStress, Loads[I].MinStress, M.Su)));
  end;
  if Yield <= 0 then Yield := M.Su;
  if Smax > 0 then Result.SafetyStatic := Yield / Smax else Result.SafetyStatic := Infinity;
  DYear := YearDamage(1);
  if DYear > 0 then Result.FatigueYears := 1 / DYear else Result.FatigueYears := Infinity;
  Dt := Horizon / N;
  D := 0; Failed := False;
  Result.LifeYears := Infinity;
  SetLength(Result.History, N + 1);
  K := 0;
  for I := 0 to N do
  begin
    T := I * Dt;
    Th := ThicknessMM - RateMMYear * T;
    if Th > 0 then F := Power(ThicknessMM / Th, Exponent) else F := Infinity;
    if IsInfinite(F) then Peak := Infinity else Peak := Smax * F;
    if I > 0 then
      { espessura no meio do intervalo }
      if ThicknessMM - RateMMYear * (T - Dt / 2) > 0 then
        D := D + Dt * YearDamage(Power(ThicknessMM / (ThicknessMM - RateMMYear * (T - Dt / 2)), Exponent));
    Result.History[I].Years := T;
    Result.History[I].Thickness := Max(0.0, Th);
    Result.History[I].Damage := Min(D, 1e6);
    if IsInfinite(Peak) then Result.History[I].MaxStress := M.Su else Result.History[I].MaxStress := Min(Peak, M.Su);
    K := I;
    if not Failed and ((D >= 1) or (Peak >= Yield)) then
    begin
      Failed := True;
      Result.LifeYears := T;
      if Th <= 0 then Result.Message := 'a corrosao consome a espessura'
      else if Peak >= Yield then Result.Message := 'a peca afina e passa do escoamento'
      else Result.Message := 'falha por fadiga';
      Break;
    end;
  end;
  SetLength(Result.History, K + 1);
  { falha antes do primeiro passo da tabela: usa a conta direta }
  if Failed and (RateMMYear <= 0) and not IsInfinite(Result.FatigueYears) then Result.LifeYears := Result.FatigueYears;
  Result.Damage := D;
  Result.Ok := True;
  if not Failed then Result.Message := Format('Passa dos %.0f anos do estudo (dano %.2f de 1)', [Horizon, D]);
end;

end.
