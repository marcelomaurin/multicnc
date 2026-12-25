unit multiphysics_circuit_newton;

{$mode objfpc}{$H+}

{ Solver de circuitos nao lineares por MNA (Modified Nodal Analysis) com
  Newton-Raphson global - mesma familia de algoritmos do SPICE.

  - Elementos: R, fonte de tensao DC/senoidal, fonte de corrente, C, L,
    diodo (Shockley, com N e Is) e NMOS nivel 1 (Vth, K, lambda); diodos e
    MOSFETs participam da iteracao global (antes eram avaliados isolados).
  - Convergencia robusta: limitacao de tensao de juncao (pnjlim do SPICE),
    gmin em paralelo com as juncoes, "gmin stepping" e "source stepping"
    quando o Newton direto falha.
  - Transitorio com regra trapezoidal (padrao SPICE: 2a ordem, A-estavel,
    preserva oscilacoes LC) ou Euler implicito; condicoes iniciais pelo ponto
    de operacao DC ou por valores definidos (UIC).
  - Fatoracao LU densa com pivoteamento parcial (circuitos de ate algumas
    centenas de nos). }

interface

uses Classes, SysUtils, Math;

type
  TIntegrationMethod = (imTrapezoidal, imBackwardEuler);

  TCktElementKind = (ekResistor, ekVSource, ekISource, ekCapacitor, ekInductor, ekDiode, ekNMOS,
    ekBJT, ekVCVS, ekSwitch);

  TCktElement = record
    Kind: TCktElementKind;
    A, B, C: Integer;        // nos (NMOS: A=dreno, B=porta, C=fonte; BJT: A=coletor, B=base, C=emissor)
    D: Integer;              // VCVS e chave: controle entre C (+) e D (-)
    Polarity: Integer;       // 1 = NMOS/NPN, -1 = PMOS/PNP
    BV, IBV: Double;         // diodo: tensao (0 = sem ruptura) e corrente de ruptura (zener)
    BF, BR: Double;          // BJT: ganho direto e reverso
    ROn, ROff, VT, VH: Double; // chave: resistencias, limiar e meia faixa de transicao
    Pulse: Boolean;          // V = PULSE(Value V2 TD TR TF PW PER)
    V2, TD, TR, TF, PW, PER: Double;
    ACMag: Double;           // amplitude na analise AC
    Value: Double;           // R, V(DC), I, C, L, Is
    Amplitude, Frequency, Phase: Double; // fonte senoidal: V = Value + Amp*sin(2*pi*f*t + Phase)
    N: Double;               // fator de idealidade do diodo
    Vth, K, Lambda: Double;  // NMOS
    Branch: Integer;         // indice da corrente de ramo (V, L)
    // estado do transitorio
    VPrev, IPrev: Double;
    VLast: Double;           // ultima tensao de juncao (limitacao)
    VLast2: Double;          // ultima Vgs (NMOS)
    HasIC: Boolean;
    IC: Double;
  end;

  TNewtonCircuit = class
  private
    FNodes: TStringList;
    FEls: array of TCktElement;
    FBranches: Integer;
    FX: array of Double;          // solucao [tensoes nos 1..N, correntes de ramo]
    FTime, FStep: Double;
    FMethod: TIntegrationMethod;
    FTransient: Boolean;
    FFirstStep: Boolean;
    FLimited: Boolean;            // algum diodo ou NMOS ainda com a tensao limitada
    FGmin, FSourceScale: Double;
    FLastIterations: Integer;
    FError: string;
    FMaxIter: Integer;
    FRelTol, FVnTol, FAbsTol: Double;
    function Size: Integer;
    function NodeV(Node: Integer): Double; inline;
    function NewtonSolve: Boolean;
    procedure Stamp(var M: array of Double; var RHS: array of Double; NS: Integer);
    function LUSolve(var M: array of Double; var RHS: array of Double; NS: Integer): Boolean;
    function AddElement(const E: TCktElement): Integer;
    procedure AcceptStep;
    function SourceValue(const E: TCktElement): Double;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function Node(const Name: string): Integer; // '0'/'gnd' = terra
    function AddResistor(const A, B: string; R: Double): Integer;
    function AddVSource(const Plus, Minus: string; V: Double): Integer;
    function AddSineSource(const Plus, Minus: string; Offset, Amp, Freq: Double; Phase: Double = 0): Integer;
    function AddISource(const FromN, ToN: string; I: Double): Integer;
    function AddCapacitor(const A, B: string; C: Double): Integer;
    function AddInductor(const A, B: string; L: Double): Integer;
    function AddDiode(const Anode, Cathode: string; ISat: Double = 1e-14; N: Double = 1;
      BV: Double = 0; IBV: Double = 1e-3): Integer;
    function AddPulseSource(const Plus, Minus: string; V1, V2, TD, TR, TF, PW, PER: Double): Integer;
    { Ebers-Moll de transporte; PNP com IsPNP }
    function AddBJT(const Collector, Base, Emitter: string; ISat, BF: Double; BR: Double = 1; IsPNP: Boolean = False): Integer;
    function AddPMOS(const Drain, Gate, Source: string; Vth, K: Double; Lambda: Double = 0): Integer;
    function AddVCVS(const Plus, Minus, CtlPlus, CtlMinus: string; Gain: Double): Integer;
    { ROn com o controle acima de VT + VH, ROff abaixo de VT - VH, transicao suave }
    function AddSwitch(const A, B, CtlPlus, CtlMinus: string; ROn, ROff, VT: Double; VH: Double = 0.05): Integer;
    procedure SetACMagnitude(Element: Integer; Mag: Double);
    { pequenos sinais em torno do ultimo ponto DC: tensao complexa de cada no }
    function SolveAC(Freq: Double; out Re, Im: array of Double): Boolean;
    function NodeIndex(const Name: string): Integer;   { posicao em Re/Im; -1 = terra ou inexistente }
    function AddNMOS(const Drain, Gate, Source: string; Vth, K: Double; Lambda: Double = 0): Integer;
    procedure SetInitialVoltage(Element: Integer; V: Double); // capacitor (UIC)
    procedure SetInitialCurrent(Element: Integer; I: Double); // indutor (UIC)
    procedure SetSourceValue(Element: Integer; V: Double);
    function SourceValueOf(Element: Integer): Double;
    function SolveDC: Boolean;
    { Inicia transitorio. UseIC=True usa as condicoes iniciais definidas
      (capacitores sem IC comecam em 0); caso contrario parte do ponto DC. }
    function BeginTransient(Step: Double; UseIC: Boolean = False;
      Method: TIntegrationMethod = imTrapezoidal): Boolean;
    function StepTransient: Boolean;
    function NodeVoltage(const Name: string): Double;
    function ElementCurrent(Element: Integer): Double;
    function ElementVoltage(Element: Integer): Double;
    property Time: Double read FTime;
    property LastIterations: Integer read FLastIterations;
    property LastError: string read FError;
    property MaxIterations: Integer read FMaxIter write FMaxIter;
  end;

const
  THERMAL_VOLTAGE = 0.025852; // kT/q a 300 K

implementation

constructor TNewtonCircuit.Create;
begin
  inherited Create;
  FNodes := TStringList.Create;
  FNodes.CaseSensitive := False;
  FMaxIter := 150;
  FRelTol := 1e-4;
  FVnTol := 1e-6;
  FAbsTol := 1e-12;
  Clear;
end;

destructor TNewtonCircuit.Destroy;
begin
  FNodes.Free;
  inherited Destroy;
end;

procedure TNewtonCircuit.Clear;
begin
  FNodes.Clear;
  SetLength(FEls, 0);
  FBranches := 0;
  SetLength(FX, 0);
  FTime := 0;
  FTransient := False;
  FGmin := 1e-12;
  FSourceScale := 1;
end;

function TNewtonCircuit.Node(const Name: string): Integer;
var L: string;
begin
  L := LowerCase(Trim(Name));
  if (L = '0') or (L = 'gnd') or (L = '') then Exit(0);
  Result := FNodes.IndexOf(L);
  if Result < 0 then Result := FNodes.Add(L);
  Inc(Result); // 1-based; 0 e o terra
end;

function TNewtonCircuit.Size: Integer;
begin
  Result := FNodes.Count + FBranches;
end;

function TNewtonCircuit.NodeV(Node: Integer): Double;
begin
  if (Node <= 0) or (Node > Length(FX)) then Result := 0 else Result := FX[Node - 1];
end;

function TNewtonCircuit.AddElement(const E: TCktElement): Integer;
begin
  Result := Length(FEls);
  SetLength(FEls, Result + 1);
  FEls[Result] := E;
end;

function Blank(K: TCktElementKind): TCktElement;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Kind := K;
  Result.Branch := -1;
  Result.N := 1;
  Result.Polarity := 1;
end;

function TNewtonCircuit.SourceValue(const E: TCktElement): Double;
var
  T: Double;
begin
  Result := E.Value;
  if E.Pulse then
  begin
    if not FTransient or (FTime < E.TD) then Exit;
    T := FTime - E.TD;
    if E.PER > 0 then T := T - E.PER * Floor(T / E.PER);
    if T < E.TR then Result := E.Value + (E.V2 - E.Value) * T / E.TR
    else if T < E.TR + E.PW then Result := E.V2
    else if T < E.TR + E.PW + E.TF then Result := E.V2 + (E.Value - E.V2) * (T - E.TR - E.PW) / E.TF;
  end
  else if E.Frequency > 0 then
    Result := E.Value + E.Amplitude * Sin(2 * Pi * E.Frequency * FTime + E.Phase);
end;

function TNewtonCircuit.AddResistor(const A, B: string; R: Double): Integer;
var E: TCktElement;
begin
  if R <= 0 then raise Exception.Create('Resistencia deve ser positiva');
  E := Blank(ekResistor); E.A := Node(A); E.B := Node(B); E.Value := R;
  Result := AddElement(E);
end;

function TNewtonCircuit.AddVSource(const Plus, Minus: string; V: Double): Integer;
var E: TCktElement;
begin
  E := Blank(ekVSource); E.A := Node(Plus); E.B := Node(Minus); E.Value := V;
  E.Branch := FBranches; Inc(FBranches);
  Result := AddElement(E);
end;

function TNewtonCircuit.AddSineSource(const Plus, Minus: string; Offset, Amp, Freq, Phase: Double): Integer;
begin
  Result := AddVSource(Plus, Minus, Offset);
  FEls[Result].Amplitude := Amp;
  FEls[Result].Frequency := Freq;
  FEls[Result].Phase := Phase;
end;

function TNewtonCircuit.AddISource(const FromN, ToN: string; I: Double): Integer;
var E: TCktElement;
begin
  E := Blank(ekISource); E.A := Node(FromN); E.B := Node(ToN); E.Value := I;
  Result := AddElement(E);
end;

function TNewtonCircuit.AddCapacitor(const A, B: string; C: Double): Integer;
var E: TCktElement;
begin
  if C <= 0 then raise Exception.Create('Capacitancia deve ser positiva');
  E := Blank(ekCapacitor); E.A := Node(A); E.B := Node(B); E.Value := C;
  Result := AddElement(E);
end;

function TNewtonCircuit.AddInductor(const A, B: string; L: Double): Integer;
var E: TCktElement;
begin
  if L <= 0 then raise Exception.Create('Indutancia deve ser positiva');
  E := Blank(ekInductor); E.A := Node(A); E.B := Node(B); E.Value := L;
  E.Branch := FBranches; Inc(FBranches);
  Result := AddElement(E);
end;

function TNewtonCircuit.AddDiode(const Anode, Cathode: string; ISat, N, BV, IBV: Double): Integer;
var E: TCktElement;
begin
  E := Blank(ekDiode); E.A := Node(Anode); E.B := Node(Cathode);
  E.Value := Max(ISat, 1e-30); E.N := Max(N, 0.1);
  E.BV := Max(0.0, BV); E.IBV := Max(IBV, 1e-12);
  Result := AddElement(E);
end;

function TNewtonCircuit.AddPulseSource(const Plus, Minus: string; V1, V2, TD, TR, TF, PW, PER: Double): Integer;
begin
  Result := AddVSource(Plus, Minus, V1);
  FEls[Result].Pulse := True;
  FEls[Result].V2 := V2; FEls[Result].TD := Max(0.0, TD);
  FEls[Result].TR := Max(0.0, TR); FEls[Result].TF := Max(0.0, TF);
  FEls[Result].PW := Max(0.0, PW); FEls[Result].PER := Max(0.0, PER);
end;

function TNewtonCircuit.AddBJT(const Collector, Base, Emitter: string; ISat, BF, BR: Double; IsPNP: Boolean): Integer;
var E: TCktElement;
begin
  if (ISat <= 0) or (BF <= 0) or (BR <= 0) then raise Exception.Create('Transistor: IS, BF e BR devem ser positivos');
  E := Blank(ekBJT); E.A := Node(Collector); E.B := Node(Base); E.C := Node(Emitter);
  E.Value := ISat; E.BF := BF; E.BR := BR;
  if IsPNP then E.Polarity := -1;
  Result := AddElement(E);
end;

function TNewtonCircuit.AddPMOS(const Drain, Gate, Source: string; Vth, K, Lambda: Double): Integer;
begin
  Result := AddNMOS(Drain, Gate, Source, Abs(Vth), K, Lambda);
  FEls[Result].Polarity := -1;
end;

function TNewtonCircuit.AddVCVS(const Plus, Minus, CtlPlus, CtlMinus: string; Gain: Double): Integer;
var E: TCktElement;
begin
  E := Blank(ekVCVS); E.A := Node(Plus); E.B := Node(Minus); E.C := Node(CtlPlus); E.D := Node(CtlMinus);
  E.Value := Gain; E.Branch := FBranches; Inc(FBranches);
  Result := AddElement(E);
end;

function TNewtonCircuit.AddSwitch(const A, B, CtlPlus, CtlMinus: string; ROn, ROff, VT, VH: Double): Integer;
var E: TCktElement;
begin
  if (ROn <= 0) or (ROff <= 0) then raise Exception.Create('Chave: RON e ROFF devem ser positivos');
  E := Blank(ekSwitch); E.A := Node(A); E.B := Node(B); E.C := Node(CtlPlus); E.D := Node(CtlMinus);
  E.ROn := ROn; E.ROff := ROff; E.VT := VT; E.VH := Max(Abs(VH), 0.01);
  Result := AddElement(E);
end;

procedure TNewtonCircuit.SetACMagnitude(Element: Integer; Mag: Double);
begin
  FEls[Element].ACMag := Mag;
end;

function TNewtonCircuit.AddNMOS(const Drain, Gate, Source: string; Vth, K, Lambda: Double): Integer;
var E: TCktElement;
begin
  E := Blank(ekNMOS); E.A := Node(Drain); E.B := Node(Gate); E.C := Node(Source);
  E.Vth := Vth; E.K := K; E.Lambda := Max(0.0, Lambda);
  Result := AddElement(E);
end;

procedure TNewtonCircuit.SetInitialVoltage(Element: Integer; V: Double);
begin
  FEls[Element].HasIC := True;
  FEls[Element].IC := V;
end;

procedure TNewtonCircuit.SetInitialCurrent(Element: Integer; I: Double);
begin
  FEls[Element].HasIC := True;
  FEls[Element].IC := I;
end;

procedure TNewtonCircuit.SetSourceValue(Element: Integer; V: Double);
begin
  FEls[Element].Value := V;
end;

function TNewtonCircuit.SourceValueOf(Element: Integer): Double;
begin
  Result := FEls[Element].Value;
end;

{ Limitacao de tensao de juncao do SPICE: impede passos exponenciais que
  fariam exp() estourar e o Newton divergir. }
function PnjLim(VNew, VOld, NVt, Vcrit: Double): Double;
var Arg: Double;
begin
  Result := VNew;
  if (VNew > Vcrit) and (Abs(VNew - VOld) > 2 * NVt) then begin
    if VOld > 0 then begin
      Arg := 1 + (VNew - VOld) / NVt;
      if Arg > 0 then Result := VOld + NVt * Ln(Arg) else Result := Vcrit;
    end else
      Result := NVt * Ln(Max(VNew / NVt, 1e-30));
  end;
end;

procedure DiodeModel(Vd, ISat, NVt: Double; out Id, Gd: Double);
var E: Double;
begin
  if Vd > 40 * NVt then begin
    // extrapolacao linear acima de 40*NVt para evitar overflow
    E := Exp(40);
    Id := ISat * (E * (1 + (Vd / NVt - 40)) - 1);
    Gd := ISat * E / NVt;
  end else if Vd < -5 * NVt then begin
    Id := -ISat;
    Gd := 0;
  end else begin
    E := Exp(Vd / NVt);
    Id := ISat * (E - 1);
    Gd := ISat * E / NVt;
  end;
end;

{ diodo com ruptura: abaixo de -BV conduz ao contrario, tambem em exponencial }
procedure ZenerModel(Vd, ISat, NVt, BV, IBV: Double; out Id, Gd: Double);
var Ir, Gr: Double;
begin
  DiodeModel(Vd, ISat, NVt, Id, Gd);
  if BV <= 0 then Exit;
  DiodeModel(-(Vd + BV), IBV, NVt, Ir, Gr);
  { +IBV: a corrente reversa e IBV exatamente em -BV e some antes dela }
  Id := Id - (Ir + IBV);
  Gd := Gd + Gr;
end;

procedure SwitchModel(V, ROn, ROff, VT, VH: Double; out G, DG: Double);
var X, LOn, LOff, S: Double;
begin
  LOn := Ln(1 / ROn); LOff := Ln(1 / ROff);
  X := (V - VT) / VH;
  if X >= 1 then begin G := 1 / ROn; DG := 0; end
  else if X <= -1 then begin G := 1 / ROff; DG := 0; end
  else begin
    S := (X + 1) / 2;
    G := Exp(LOff + (LOn - LOff) * S * S * (3 - 2 * S));
    DG := G * (LOn - LOff) * 6 * S * (1 - S) / (2 * VH);
  end;
end;

procedure NMOSModel(Vgs, Vds, Vth, K, Lambda: Double; out Id, Gm, Gds: Double);
var Vov: Double;
begin
  Vov := Vgs - Vth;
  if Vov <= 0 then begin
    Id := 0; Gm := 0; Gds := 0;
  end else if Vds < Vov then begin
    Id := K * (Vov * Vds - 0.5 * Vds * Vds) * (1 + Lambda * Vds);
    Gm := K * Vds * (1 + Lambda * Vds);
    Gds := K * (Vov - Vds) * (1 + Lambda * Vds) + K * (Vov * Vds - 0.5 * Vds * Vds) * Lambda;
  end else begin
    Id := 0.5 * K * Vov * Vov * (1 + Lambda * Vds);
    Gm := K * Vov * (1 + Lambda * Vds);
    Gds := 0.5 * K * Vov * Vov * Lambda;
  end;
end;

procedure TNewtonCircuit.Stamp(var M: array of Double; var RHS: array of Double; NS: Integer);
var
  I, NN, Br, A, B, C, D, S: Integer;
  E: TCktElement;
  G, Ieq, Vd, Id, Gd, NVt, Vcrit, Vgs, Vds, Gm, Gds: Double;
  Pol, Vbe, Vbc, IF_, GF, IR, GR, Ic, Ib: Double;
  Swap: Boolean;

  procedure AddG(P, Q: Integer; Val: Double);
  begin
    if (P > 0) and (Q > 0) then M[(P - 1) * NS + (Q - 1)] := M[(P - 1) * NS + (Q - 1)] + Val;
  end;

  procedure Conductance(P, Q: Integer; Val: Double);
  begin
    AddG(P, P, Val); AddG(Q, Q, Val); AddG(P, Q, -Val); AddG(Q, P, -Val);
  end;

  procedure Current(FromN, ToN: Integer; Val: Double);
  begin
    // corrente Val saindo de FromN e entrando em ToN
    if FromN > 0 then RHS[FromN - 1] := RHS[FromN - 1] - Val;
    if ToN > 0 then RHS[ToN - 1] := RHS[ToN - 1] + Val;
  end;

  procedure SetM(R, Cc: Integer; Val: Double);
  begin
    M[R * NS + Cc] := M[R * NS + Cc] + Val;
  end;

begin
  NN := FNodes.Count;
  for I := 0 to High(FEls) do begin
    E := FEls[I];
    A := E.A; B := E.B;
    case E.Kind of
      ekResistor: Conductance(A, B, 1 / E.Value);
      ekISource: Current(A, B, E.Value * FSourceScale);
      ekVSource: begin
        Br := NN + E.Branch;
        if A > 0 then begin SetM(A - 1, Br, 1); SetM(Br, A - 1, 1); end;
        if B > 0 then begin SetM(B - 1, Br, -1); SetM(Br, B - 1, -1); end;
        RHS[Br] := SourceValue(E) * FSourceScale;
      end;
      ekCapacitor:
        if FTransient then begin
          if (FMethod = imBackwardEuler) or FFirstStep then begin
            G := E.Value / FStep;
            Ieq := G * E.VPrev;
          end else begin
            G := 2 * E.Value / FStep;
            Ieq := G * E.VPrev + E.IPrev;
          end;
          Conductance(A, B, G);
          Current(B, A, Ieq); // fonte equivalente de A para B internamente
        end else
          Conductance(A, B, FGmin); // aberto em DC
      ekInductor: begin
        Br := NN + E.Branch;
        if A > 0 then begin SetM(A - 1, Br, 1); SetM(Br, A - 1, 1); end;
        if B > 0 then begin SetM(B - 1, Br, -1); SetM(Br, B - 1, -1); end;
        if FTransient then begin
          // v = Req*i - Veq
          if (FMethod = imBackwardEuler) or FFirstStep then begin
            SetM(Br, Br, -E.Value / FStep);
            RHS[Br] := -E.Value / FStep * E.IPrev;
          end else begin
            SetM(Br, Br, -2 * E.Value / FStep);
            RHS[Br] := -2 * E.Value / FStep * E.IPrev - E.VPrev;
          end;
        end; // DC: curto (v = 0)
      end;
      ekDiode: begin
        NVt := E.N * THERMAL_VOLTAGE;
        Vcrit := NVt * Ln(NVt / (Sqrt(2) * E.Value));
        Vd := NodeV(A) - NodeV(B);
        if (E.BV > 0) and (Vd < -E.BV + 10 * NVt) then
          { a ruptura e outra juncao, virada: limita a tensao alem de BV }
          Vd := -(PnjLim(-(Vd + E.BV), -(E.VLast + E.BV), NVt, Max(NVt, NVt * Ln(NVt / (Sqrt(2) * E.IBV)))) + E.BV)
        else
          Vd := PnjLim(Vd, E.VLast, NVt, Vcrit);
        if Abs(Vd - (NodeV(A) - NodeV(B))) > FRelTol * Abs(Vd) + FVnTol then FLimited := True;
        FEls[I].VLast := Vd;
        ZenerModel(Vd, E.Value, NVt, E.BV, E.IBV, Id, Gd);
        Gd := Gd + FGmin;
        Ieq := Id - Gd * Vd;
        Conductance(A, B, Gd);
        Current(A, B, Ieq);
      end;
      ekNMOS: begin
        D := E.A; C := E.B; S := E.C;   // dreno, porta, fonte
        Pol := E.Polarity;
        Vds := Pol * (NodeV(D) - NodeV(S));
        Swap := Vds < 0;                // simetria dreno/fonte
        if Swap then begin Br := D; D := S; S := Br; Vds := -Vds; end;
        Vgs := Pol * (NodeV(C) - NodeV(S));
        // limitacao simples de Vgs entre iteracoes
        if Abs(Vgs - E.VLast2) > 2 then begin
          Vgs := E.VLast2 + 2 * Sign(Vgs - E.VLast2);
          FLimited := True;
        end;
        FEls[I].VLast2 := Vgs;
        NMOSModel(Vgs, Vds, E.Vth, E.K, E.Lambda, Id, Gm, Gds);
        Gds := Gds + FGmin;
        Ieq := Id - Gm * Vgs - Gds * Vds;
        AddG(D, D, Gds); AddG(D, S, -Gds - Gm); AddG(D, C, Gm);
        AddG(S, D, -Gds); AddG(S, S, Gds + Gm); AddG(S, C, -Gm);
        Current(D, S, Pol * Ieq);
      end;
      ekBJT: begin
        D := E.A; C := E.B; S := E.C;   // coletor, base, emissor
        Pol := E.Polarity;
        NVt := THERMAL_VOLTAGE;
        Vcrit := NVt * Ln(NVt / (Sqrt(2) * E.Value));
        Vgs := Pol * (NodeV(C) - NodeV(S));
        Vbe := PnjLim(Vgs, E.VLast, NVt, Vcrit);
        if Abs(Vbe - Vgs) > FRelTol * Abs(Vbe) + FVnTol then FLimited := True;
        Vds := Pol * (NodeV(C) - NodeV(D));
        Vbc := PnjLim(Vds, E.VLast2, NVt, Vcrit);
        if Abs(Vbc - Vds) > FRelTol * Abs(Vbc) + FVnTol then FLimited := True;
        FEls[I].VLast := Vbe;
        FEls[I].VLast2 := Vbc;
        DiodeModel(Vbe, E.Value, NVt, IF_, GF);
        DiodeModel(Vbc, E.Value, NVt, IR, GR);
        GF := GF + FGmin; GR := GR + FGmin;
        Ic := IF_ - IR - IR / E.BR;
        Ib := IF_ / E.BF + IR / E.BR;
        { dIc/dVbe = GF; dIc/dVbc = -GR (1 + 1/BR); dIb/dVbe = GF/BF; dIb/dVbc = GR/BR }
        Gm := GF; Gds := -GR * (1 + 1 / E.BR);
        AddG(D, C, Gm + Gds); AddG(D, S, -Gm); AddG(D, D, -Gds);
        Current(D, 0, Pol * (Ic - Gm * Vbe - Gds * Vbc));
        AddG(C, C, GF / E.BF + GR / E.BR); AddG(C, S, -GF / E.BF); AddG(C, D, -GR / E.BR);
        Current(C, 0, Pol * (Ib - GF / E.BF * Vbe - GR / E.BR * Vbc));
        AddG(S, C, -(Gm + Gds) - GF / E.BF - GR / E.BR);
        AddG(S, S, Gm + GF / E.BF);
        AddG(S, D, Gds + GR / E.BR);
        Current(S, 0, -Pol * (Ic + Ib - (Gm + GF / E.BF) * Vbe - (Gds + GR / E.BR) * Vbc));
      end;
      ekVCVS: begin
        Br := NN + E.Branch;
        if A > 0 then begin SetM(A - 1, Br, 1); SetM(Br, A - 1, 1); end;
        if B > 0 then begin SetM(B - 1, Br, -1); SetM(Br, B - 1, -1); end;
        if E.C > 0 then SetM(Br, E.C - 1, -E.Value);
        if E.D > 0 then SetM(Br, E.D - 1, E.Value);
      end;
      ekSwitch: begin
        Vgs := NodeV(E.C) - NodeV(E.D);
        if Abs(Vgs - E.VLast2) > 2 * E.VH then begin
          { atravessa a transicao aos poucos; longe dela o valor nao muda nada }
          if (Abs(Vgs - E.VT) < 2 * E.VH) or (Abs(E.VLast2 - E.VT) < 2 * E.VH) or ((Vgs > E.VT) <> (E.VLast2 > E.VT)) then begin
            if Abs(E.VLast2 - E.VT) > 1.5 * E.VH then E.VLast2 := E.VT + 1.5 * E.VH * Sign(E.VLast2 - E.VT);
            if Abs(Vgs - E.VLast2) > 2 * E.VH then begin
              Vgs := E.VLast2 + 2 * E.VH * Sign(Vgs - E.VLast2);
              FLimited := True;
            end;
          end;
        end;
        FEls[I].VLast2 := Vgs;
        SwitchModel(Vgs, E.ROn, E.ROff, E.VT, E.VH, G, Gd);
        Vds := NodeV(A) - NodeV(B);
        Gm := Gd * Vds;
        Conductance(A, B, G);
        AddG(A, E.C, Gm); AddG(A, E.D, -Gm); AddG(B, E.C, -Gm); AddG(B, E.D, Gm);
        Current(A, B, -Gm * Vgs);
      end;
    end;
  end;
  // gmin de cada no ao terra melhora o condicionamento em nos flutuantes
  for I := 0 to NN - 1 do M[I * NS + I] := M[I * NS + I] + FGmin;
end;

function TNewtonCircuit.LUSolve(var M: array of Double; var RHS: array of Double; NS: Integer): Boolean;
var I, J, K, P: Integer; Mx, T, F: Double;
begin
  Result := False;
  for I := 0 to NS - 1 do begin
    P := I; Mx := Abs(M[I * NS + I]);
    for K := I + 1 to NS - 1 do
      if Abs(M[K * NS + I]) > Mx then begin Mx := Abs(M[K * NS + I]); P := K; end;
    if Mx < 1e-300 then begin FError := 'Matriz singular (no flutuante ou laco de fontes de tensao)'; Exit; end;
    if P <> I then begin
      for J := 0 to NS - 1 do begin T := M[I * NS + J]; M[I * NS + J] := M[P * NS + J]; M[P * NS + J] := T; end;
      T := RHS[I]; RHS[I] := RHS[P]; RHS[P] := T;
    end;
    for K := I + 1 to NS - 1 do begin
      F := M[K * NS + I] / M[I * NS + I];
      if F = 0 then Continue;
      for J := I to NS - 1 do M[K * NS + J] := M[K * NS + J] - F * M[I * NS + J];
      RHS[K] := RHS[K] - F * RHS[I];
    end;
  end;
  for I := NS - 1 downto 0 do begin
    T := RHS[I];
    for J := I + 1 to NS - 1 do T := T - M[I * NS + J] * RHS[J];
    RHS[I] := T / M[I * NS + I];
  end;
  Result := True;
end;

function TNewtonCircuit.NewtonSolve: Boolean;
var NS, It, I: Integer; M, RHS: array of Double; Conv: Boolean; Tol: Double;
begin
  Result := False;
  NS := Size;
  if NS = 0 then Exit(True);
  if Length(FX) <> NS then begin
    SetLength(FX, NS);
    FillChar(FX[0], NS * SizeOf(Double), 0);
  end;
  SetLength(M, NS * NS);
  SetLength(RHS, NS);
  for It := 1 to FMaxIter do begin
    FillChar(M[0], NS * NS * SizeOf(Double), 0);
    FillChar(RHS[0], NS * SizeOf(Double), 0);
    FLimited := False;
    Stamp(M, RHS, NS);
    if not LUSolve(M, RHS, NS) then Exit;
    // com a juncao limitada, tensoes paradas ainda nao sao a solucao
    Conv := not FLimited;
    for I := 0 to NS - 1 do begin
      if IsNan(RHS[I]) or IsInfinite(RHS[I]) then begin FError := 'Divergencia numerica'; Exit; end;
      if I < FNodes.Count then Tol := FRelTol * Max(Abs(RHS[I]), Abs(FX[I])) + FVnTol
      else Tol := FRelTol * Max(Abs(RHS[I]), Abs(FX[I])) + FAbsTol;
      if Abs(RHS[I] - FX[I]) > Tol then Conv := False;
    end;
    Move(RHS[0], FX[0], NS * SizeOf(Double));
    FLastIterations := It;
    if Conv and (It > 1) then Exit(True);
  end;
  FError := Format('Newton nao convergiu em %d iteracoes', [FMaxIter]);
end;

function TNewtonCircuit.SolveDC: Boolean;
var K: Integer; G: Double;
begin
  FError := '';
  FTransient := False;
  FGmin := 1e-12;
  FSourceScale := 1;
  SetLength(FX, 0);
  Result := NewtonSolve;
  if Result then Exit;
  // gmin stepping: resolve com gmin alto e reduz gradualmente
  SetLength(FX, 0);
  G := 1e-2;
  Result := True;
  while G >= 1e-12 do begin
    FGmin := G;
    if not NewtonSolve then begin Result := False; Break; end;
    G := G / 10;
  end;
  FGmin := 1e-12;
  if Result then begin
    Result := NewtonSolve;
    if Result then Exit;
  end;
  // source stepping: rampa das fontes de 0 a 100%
  SetLength(FX, 0);
  Result := True;
  for K := 1 to 20 do begin
    FSourceScale := K / 20;
    if not NewtonSolve then begin Result := False; Break; end;
  end;
  FSourceScale := 1;
  if not Result then FError := 'Ponto de operacao DC nao encontrado: ' + FError;
end;

function TNewtonCircuit.NodeIndex(const Name: string): Integer;
begin
  Result := FNodes.IndexOf(LowerCase(Trim(Name)));
end;

{ (G + j w B) x = b resolvido como sistema real de ordem 2N }
function TNewtonCircuit.SolveAC(Freq: Double; out Re, Im: array of Double): Boolean;
var
  NS, I, J, Br, NN: Integer;
  M, RHS, Big, B2: array of Double;
  W: Double;

  procedure AddB(P, Q: Integer; Val: Double);   { parte imaginaria de A[P,Q] }
  begin
    if (P < 0) or (Q < 0) then Exit;
    Big[P * 2 * NS + Q + NS] := Big[P * 2 * NS + Q + NS] - Val;
    Big[(P + NS) * 2 * NS + Q] := Big[(P + NS) * 2 * NS + Q] + Val;
  end;

begin
  Result := False;
  NS := Size; NN := FNodes.Count;
  if (NS = 0) or (Length(FX) <> NS) then begin FError := 'AC exige o ponto DC antes'; Exit; end;
  SetLength(M, NS * NS); SetLength(RHS, NS);
  FillChar(M[0], NS * NS * SizeOf(Double), 0);
  FillChar(RHS[0], NS * SizeOf(Double), 0);
  FTransient := False;
  Stamp(M, RHS, NS);
  SetLength(Big, 4 * NS * NS); SetLength(B2, 2 * NS);
  FillChar(Big[0], Length(Big) * SizeOf(Double), 0);
  FillChar(B2[0], Length(B2) * SizeOf(Double), 0);
  for I := 0 to NS - 1 do
    for J := 0 to NS - 1 do begin
      Big[I * 2 * NS + J] := M[I * NS + J];
      Big[(I + NS) * 2 * NS + J + NS] := M[I * NS + J];
    end;
  W := 2 * Pi * Freq;
  for I := 0 to High(FEls) do
    case FEls[I].Kind of
      ekCapacitor: begin
        AddB(FEls[I].A - 1, FEls[I].A - 1, W * FEls[I].Value);
        AddB(FEls[I].B - 1, FEls[I].B - 1, W * FEls[I].Value);
        if (FEls[I].A > 0) and (FEls[I].B > 0) then begin
          AddB(FEls[I].A - 1, FEls[I].B - 1, -W * FEls[I].Value);
          AddB(FEls[I].B - 1, FEls[I].A - 1, -W * FEls[I].Value);
        end;
      end;
      ekInductor: begin
        Br := NN + FEls[I].Branch;
        AddB(Br, Br, -W * FEls[I].Value);
      end;
      ekVSource: B2[NN + FEls[I].Branch] := FEls[I].ACMag;
      ekISource: begin
        if FEls[I].A > 0 then B2[FEls[I].A - 1] := B2[FEls[I].A - 1] - FEls[I].ACMag;
        if FEls[I].B > 0 then B2[FEls[I].B - 1] := B2[FEls[I].B - 1] + FEls[I].ACMag;
      end;
    end;
  if not LUSolve(Big, B2, 2 * NS) then Exit;
  for I := 0 to Min(NN - 1, High(Re)) do begin Re[I] := B2[I]; Im[I] := B2[I + NS]; end;
  Result := True;
end;

procedure TNewtonCircuit.AcceptStep;
var I, NN: Integer; VE: Double;
begin
  NN := FNodes.Count;
  for I := 0 to High(FEls) do
    case FEls[I].Kind of
      ekCapacitor: begin
        VE := NodeV(FEls[I].A) - NodeV(FEls[I].B);
        if (FMethod = imBackwardEuler) or FFirstStep then
          FEls[I].IPrev := FEls[I].Value / FStep * (VE - FEls[I].VPrev)
        else
          FEls[I].IPrev := 2 * FEls[I].Value / FStep * (VE - FEls[I].VPrev) - FEls[I].IPrev;
        FEls[I].VPrev := VE;
      end;
      ekInductor: begin
        FEls[I].IPrev := FX[NN + FEls[I].Branch];
        FEls[I].VPrev := NodeV(FEls[I].A) - NodeV(FEls[I].B);
      end;
    end;
end;

function TNewtonCircuit.BeginTransient(Step: Double; UseIC: Boolean; Method: TIntegrationMethod): Boolean;
var I: Integer;
begin
  FError := '';
  if Step <= 0 then raise Exception.Create('Passo de tempo deve ser positivo');
  FStep := Step;
  FMethod := Method;
  FTime := 0;
  if UseIC then begin
    SetLength(FX, Size);
    if Size > 0 then FillChar(FX[0], Size * SizeOf(Double), 0);
    Result := True;
  end else
    Result := SolveDC;
  if not Result then Exit;
  for I := 0 to High(FEls) do
    case FEls[I].Kind of
      ekCapacitor: begin
        if UseIC then begin
          if FEls[I].HasIC then FEls[I].VPrev := FEls[I].IC else FEls[I].VPrev := 0;
        end else
          FEls[I].VPrev := NodeV(FEls[I].A) - NodeV(FEls[I].B);
        FEls[I].IPrev := 0;
      end;
      ekInductor: begin
        if UseIC then begin
          if FEls[I].HasIC then FEls[I].IPrev := FEls[I].IC else FEls[I].IPrev := 0;
        end else
          FEls[I].IPrev := FX[FNodes.Count + FEls[I].Branch];
        FEls[I].VPrev := 0;
      end;
    end;
  FTransient := True;
  // primeiro passo em Euler implicito: as derivadas iniciais (IPrev de C,
  // VPrev de L) nao sao conhecidas e o trapezio as exigiria
  FFirstStep := True;
end;

function TNewtonCircuit.StepTransient: Boolean;
begin
  if not FTransient then raise Exception.Create('Chame BeginTransient antes');
  FTime := FTime + FStep;
  Result := NewtonSolve;
  if not Result then begin
    FTime := FTime - FStep;
    Exit;
  end;
  AcceptStep;
  FFirstStep := False;
end;

function TNewtonCircuit.NodeVoltage(const Name: string): Double;
var L: string; I: Integer;
begin
  L := LowerCase(Trim(Name));
  if (L = '0') or (L = 'gnd') then Exit(0);
  I := FNodes.IndexOf(L);
  if I < 0 then raise Exception.Create('No inexistente: ' + Name);
  Result := NodeV(I + 1);
end;

function TNewtonCircuit.ElementVoltage(Element: Integer): Double;
begin
  Result := NodeV(FEls[Element].A) - NodeV(FEls[Element].B);
end;

function TNewtonCircuit.ElementCurrent(Element: Integer): Double;
var E: TCktElement; Id, Gd, Gm, Gds, Vds, Vgs: Double;
begin
  E := FEls[Element];
  case E.Kind of
    ekResistor: Result := (NodeV(E.A) - NodeV(E.B)) / E.Value;
    ekVSource, ekInductor, ekVCVS: Result := FX[FNodes.Count + E.Branch];
    ekISource: Result := E.Value;
    ekCapacitor: Result := E.IPrev;
    ekDiode: begin
      ZenerModel(NodeV(E.A) - NodeV(E.B), E.Value, E.N * THERMAL_VOLTAGE, E.BV, E.IBV, Id, Gd);
      Result := Id;
    end;
    ekBJT: begin   { corrente que entra no coletor }
      DiodeModel(E.Polarity * (NodeV(E.B) - NodeV(E.C)), E.Value, THERMAL_VOLTAGE, Id, Gd);
      DiodeModel(E.Polarity * (NodeV(E.B) - NodeV(E.A)), E.Value, THERMAL_VOLTAGE, Vds, Gd);
      Result := E.Polarity * (Id - Vds * (1 + 1 / E.BR));
    end;
    ekSwitch: begin
      SwitchModel(NodeV(E.C) - NodeV(E.D), E.ROn, E.ROff, E.VT, E.VH, Id, Gd);
      Result := Id * (NodeV(E.A) - NodeV(E.B));
    end;
    ekNMOS: begin
      Vds := E.Polarity * (NodeV(E.A) - NodeV(E.C));
      if Vds >= 0 then begin
        Vgs := E.Polarity * (NodeV(E.B) - NodeV(E.C));
        NMOSModel(Vgs, Vds, E.Vth, E.K, E.Lambda, Id, Gm, Gds);
        Result := E.Polarity * Id;
      end else begin
        Vgs := E.Polarity * (NodeV(E.B) - NodeV(E.A));
        NMOSModel(Vgs, -Vds, E.Vth, E.K, E.Lambda, Id, Gm, Gds);
        Result := -E.Polarity * Id;
      end;
    end;
  else
    Result := 0;
  end;
end;

end.
