unit multiphysics_netlist;

{ Netlist no estilo SPICE para o solver de circuitos (multiphysics_circuit_newton).

  Linhas (sem diferenciar maiusculas; '*' ou ';' comeca comentario; '+' no
  comeco continua a linha de cima):
    R1 a b 1k          resistor
    C1 a 0 10u         capacitor (ic=5: tensao inicial)
    L1 a b 1m          indutor (ic=0.1: corrente inicial)
    V1 a 0 12          fonte de tensao DC (AC 1: amplitude na varredura .ac)
    V2 a 0 SIN(0 5 50) senoide: offset, amplitude, frequencia
    V3 a 0 PULSE(0 5 0 1u 1u 1m 2m)   v1 v2 atraso subida descida largura periodo
    I1 a b 0.1         fonte de corrente de a para b
    D1 anodo catodo [modelo]          sem modelo: Is = 1e-14
    Q1 coletor base emissor modelo    NPN ou PNP
    M1 d g s 2 0.5     NMOS: Vth, K; ou o nome de um .model NMOS/PMOS
    E1 a b c d 10      fonte controlada: V(a,b) = 10 x V(c,d)
    S1 a b c d modelo  chave comandada por V(c,d)
    .model NOME D(IS= N= BV= IBV=)
    .model NOME NPN(IS= BF= BR=)      ou PNP
    .model NOME NMOS(VTO= KP= LAMBDA=) ou PMOS
    .model NOME SW(RON= ROFF= VT= VH=)
    .tran 10u 5m       passo e tempo final; parte dos capacitores descarregados
    .dc V1 0 10 0.1    varre uma fonte: inicio, fim, passo
    .ac dec 20 10 1meg pontos por decada, frequencia inicial e final
    .probe a b         nos registrados (padrao: todos)
  Modelos ja incluidos: 1N4148, 1N4007, 1N5819, BZX5V1, BZX12, 2N2222, 2N3904,
  2N3906, BC547, BC557.
  Um .tran, .dc ou .ac por vez. O que nao e entendido e recusado, nunca ignorado.
  Sufixos: f p n u m k meg g. No '0' ou 'gnd' = terra. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, StrUtils, multisuite_numfmt, multiphysics_circuit_newton;

type
  TNetlistSweep = (nsNone, nsTran, nsDC, nsAC);

  TNetlistResult = record
    Ok: Boolean;
    Message: string;
    Ignored: string;               { parametros de .model que este solver nao usa }
    DCNodes: TStringList;          { 'no=valor' do ponto DC }
    HasTran: Boolean;
    TranStep, TranStop: Double;
    Probes: TStringList;
    Sweep: TNetlistSweep;
    XLabel: string;                { grandeza do eixo X: tempo, tensao ou frequencia }
    Times: array of Double;             { eixo X: s, V (ou A) ou Hz }
    Values: array of array of Double;   { [amostra][probe]; no .ac, amplitude }
    Phases: array of array of Double;   { so no .ac, em graus }
  end;

{ interpreta e resolve; Result.DCNodes e Result.Probes sao criados aqui e
  devem ser liberados por quem chama (FreeNetlistResult) }
function RunNetlist(const Text: string): TNetlistResult;
procedure FreeNetlistResult(var R: TNetlistResult);
function ParseSpiceValue(const S: string; out V: Double): Boolean;

implementation

function ParseSpiceValue(const S: string; out V: Double): Boolean;
var
  T, Num, Suf: string;
  I: Integer;
  M: Double;
begin
  T := LowerCase(Trim(S));
  I := 1;
  while (I <= Length(T)) and (T[I] in ['0'..'9', '.', '-', '+', 'e']) do
  begin
    { 'e' so faz parte do numero se vier seguido de digito ou sinal }
    if (T[I] = 'e') and not ((I < Length(T)) and (T[I + 1] in ['0'..'9', '-', '+'])) then Break;
    Inc(I);
  end;
  Num := Copy(T, 1, I - 1);
  Suf := Copy(T, I, MaxInt);
  Result := TryStrToFloat(Num, V, InvariantFS);
  if not Result then Exit;
  M := 1;
  if Copy(Suf, 1, 3) = 'meg' then M := 1e6
  else if Suf <> '' then
    case Suf[1] of
      'f': M := 1e-15;
      'p': M := 1e-12;
      'n': M := 1e-9;
      'u': M := 1e-6;
      'm': M := 1e-3;
      'k': M := 1e3;
      'g': M := 1e9;
    end;
  V := V * M;
end;

procedure FreeNetlistResult(var R: TNetlistResult);
begin
  FreeAndNil(R.DCNodes);
  FreeAndNil(R.Probes);
end;

const
  BUILTIN_MODELS =
    '.model 1n4148 d(is=2.52n n=1.752 bv=100 ibv=100u)'#10 +
    '.model 1n4007 d(is=7.03n n=1.808 bv=1000 ibv=5u)'#10 +
    '.model 1n5819 d(is=31.7u n=1.373 bv=40 ibv=1m)'#10 +
    '.model bzx5v1 d(is=1n n=1.5 bv=5.1 ibv=5m)'#10 +
    '.model bzx12 d(is=1n n=1.5 bv=12 ibv=5m)'#10 +
    '.model 2n2222 npn(is=14.3f bf=200 br=6)'#10 +
    '.model 2n3904 npn(is=6.73f bf=300 br=0.74)'#10 +
    '.model 2n3906 pnp(is=1.41f bf=180 br=5)'#10 +
    '.model bc547 npn(is=18f bf=300 br=5)'#10 +
    '.model bc557 pnp(is=20f bf=250 br=5)'#10;

type
  TNetModel = record
    Name, Kind: string;
    Keys: array of string;
    Vals: array of Double;
  end;

function RunNetlist(const Text: string): TNetlistResult;
var
  L, W, Nodes, Sources: TStringList;
  C: TNewtonCircuit;
  I, J, K, El, Steps, SweepEl, LineNo: Integer;
  Line, Name, SweepName: string;
  A, B, D, SA, SB, SStep, F, Mag: Double;
  Models: array of TNetModel;
  Re, Im: array of Double;
  P: array[0..6] of Double;

  procedure Bad(const S: string);
  begin
    raise Exception.CreateFmt('Linha %d: %s em "%s"', [LineNo, S, Line]);
  end;

  function Val(Idx: Integer; out V: Double): Boolean;
  begin
    Result := (Idx < W.Count) and ParseSpiceValue(W[Idx], V);
    if not Result then Bad('valor invalido');
  end;

  procedure Node(Idx: Integer);
  var
    N: string;
  begin
    if Idx >= W.Count then Bad('falta um no');
    N := LowerCase(W[Idx]);
    if (N <> '0') and (N <> 'gnd') and (Nodes.IndexOf(N) < 0) then Nodes.Add(N);
  end;

  { separa em palavras; '=' gruda nome e valor }
  procedure Split(const S: string);
  var
    T: string;
    X: Integer;
  begin
    T := StringReplace(StringReplace(StringReplace(S, '(', ' ', [rfReplaceAll]), ')', ' ', [rfReplaceAll]), ',', ' ', [rfReplaceAll]);
    T := StringReplace(T, #9, ' ', [rfReplaceAll]);
    while Pos(' =', T) > 0 do T := StringReplace(T, ' =', '=', [rfReplaceAll]);
    while Pos('= ', T) > 0 do T := StringReplace(T, '= ', '=', [rfReplaceAll]);
    W.DelimitedText := T;
    for X := W.Count - 1 downto 0 do if W[X] = '' then W.Delete(X);
  end;

  { nome=valor no fim da linha, a partir de From; recusa o que sobrar }
  function Option(From: Integer; const Key: string; out V: Double): Boolean;
  var
    X, E: Integer;
  begin
    Result := False;
    V := 0;
    for X := From to W.Count - 1 do
    begin
      E := Pos('=', W[X]);
      if (E = 0) or not SameText(Copy(W[X], 1, E - 1), Key) then Bad('nao entendi "' + W[X] + '"');
      if not ParseSpiceValue(Copy(W[X], E + 1, MaxInt), V) then Bad('valor invalido');
      Result := True;
    end;
  end;

  procedure NoMore(From: Integer);
  begin
    if W.Count > From then Bad('nao entendi "' + W[From] + '"');
  end;

  procedure AddModel;
  const
    KINDS: array[0..5] of string = ('d', 'npn', 'pnp', 'nmos', 'pmos', 'sw');
    { parametros de cada tipo; os de carga e resistencia do SPICE nao existem neste solver }
    KNOWN: array[0..5] of string = (' is n bv ibv ', ' is bf br ', ' is bf br ', ' vto kp lambda ', ' vto kp lambda ', ' ron roff vt vh ');
  var
    M: TNetModel;
    X, E, T: Integer;
    Key: string;
    V: Double;
  begin
    if W.Count < 3 then Bad('.model precisa de nome e tipo');
    M.Name := LowerCase(W[1]);
    M.Kind := LowerCase(W[2]);
    M.Keys := nil; M.Vals := nil;
    T := -1;
    for X := 0 to High(KINDS) do if KINDS[X] = M.Kind then T := X;
    if T < 0 then Bad('tipo de modelo "' + W[2] + '" desconhecido (D, NPN, PNP, NMOS, PMOS ou SW)');
    for X := 3 to W.Count - 1 do
    begin
      E := Pos('=', W[X]);
      if E = 0 then Bad('nao entendi "' + W[X] + '"');
      Key := LowerCase(Copy(W[X], 1, E - 1));
      if not ParseSpiceValue(Copy(W[X], E + 1, MaxInt), V) then Bad('valor invalido');
      if Pos(' ' + Key + ' ', KNOWN[T]) = 0 then
      begin
        { o resultado nao usa: diz qual, em vez de fingir que usou }
        if Pos(M.Name + '.' + Key, Result.Ignored) = 0 then
          Result.Ignored := Result.Ignored + IfThen(Result.Ignored <> '', ', ', '') + M.Name + '.' + Key;
        Continue;
      end;
      SetLength(M.Keys, Length(M.Keys) + 1); SetLength(M.Vals, Length(M.Vals) + 1);
      M.Keys[High(M.Keys)] := Key; M.Vals[High(M.Vals)] := V;
    end;
    SetLength(Models, Length(Models) + 1);
    Models[High(Models)] := M;
  end;

  { o ultimo com o nome vale: o usuario pode trocar um modelo incluido }
  function FindModel(const N: string): Integer;
  var
    X: Integer;
  begin
    Result := -1;
    for X := 0 to High(Models) do if Models[X].Name = LowerCase(N) then Result := X;
    if Result < 0 then Bad('modelo "' + N + '" nao definido (use .model)');
  end;

  function Par(M: Integer; const Key: string; Default: Double): Double;
  var
    X: Integer;
  begin
    Result := Default;
    for X := 0 to High(Models[M].Keys) do if Models[M].Keys[X] = Key then Result := Models[M].Vals[X];
  end;

  procedure SetSweep(K2: TNetlistSweep);
  begin
    if Result.Sweep <> nsNone then Bad('use so um .tran, .dc ou .ac por vez');
    Result.Sweep := K2;
  end;

  { fonte V ou I: [DC] valor, SIN(...), PULSE(...) e AC amplitude }
  procedure Source(IsV: Boolean);
  var
    X, Q: Integer;
    DCVal, ACVal: Double;
    T: string;
  begin
    X := 3; DCVal := 0; ACVal := 0; El := -1;
    if W.Count < 4 then Bad('falta o valor da fonte');
    while X < W.Count do
    begin
      T := LowerCase(W[X]);
      if T = 'dc' then Inc(X)
      else if T = 'ac' then
      begin
        ACVal := 1;
        if (X + 1 < W.Count) and ParseSpiceValue(W[X + 1], ACVal) then Inc(X) else ACVal := 1;
        Inc(X);
      end
      else if (T = 'sin') or (T = 'pulse') then
      begin
        if not IsV then Bad(UpperCase(T) + ' so vale para fonte de tensao');
        FillChar(P, SizeOf(P), 0);
        Q := 0;
        Inc(X);
        while (X < W.Count) and (Q <= 6) and ParseSpiceValue(W[X], A) do begin P[Q] := A; Inc(Q); Inc(X); end;
        if T = 'sin' then
        begin
          if Q < 3 then Bad('valor invalido: SIN precisa de offset, amplitude e frequencia');
          if Q > 3 then Bad('SIN aceita so offset, amplitude e frequencia');
          El := C.AddSineSource(W[1], W[2], P[0], P[1], P[2]);
        end
        else
        begin
          if Q < 7 then Bad('valor invalido: PULSE precisa de v1 v2 atraso subida descida largura periodo');
          El := C.AddPulseSource(W[1], W[2], P[0], P[1], P[2], P[3], P[4], P[5], P[6]);
        end;
      end
      else
      begin
        Val(X, DCVal);
        Inc(X);
      end;
    end;
    if El < 0 then
      if IsV then El := C.AddVSource(W[1], W[2], DCVal) else El := C.AddISource(W[1], W[2], DCVal);
    C.SetACMagnitude(El, ACVal);
    Sources.AddObject(Name, TObject(PtrInt(El)));
  end;

  procedure SizeResult(Count: Integer);
  begin
    SetLength(Result.Times, Count);
    SetLength(Result.Values, Count);
  end;

  procedure Sample(Idx: Integer; X: Double);
  var
    Q: Integer;
  begin
    Result.Times[Idx] := X;
    SetLength(Result.Values[Idx], Result.Probes.Count);
    for Q := 0 to Result.Probes.Count - 1 do Result.Values[Idx][Q] := C.NodeVoltage(Result.Probes[Q]);
  end;

begin
  Result := Default(TNetlistResult);
  Result.DCNodes := TStringList.Create;
  Result.Probes := TStringList.Create;
  L := TStringList.Create; W := TStringList.Create; Nodes := TStringList.Create; Sources := TStringList.Create;
  C := TNewtonCircuit.Create;
  Models := nil;
  SweepName := ''; SA := 0; SB := 0; SStep := 0; SweepEl := -1;
  try
    try
      W.Delimiter := ' ';
      W.StrictDelimiter := False;
      C.Clear;
      L.Text := BUILTIN_MODELS;
      LineNo := 0;
      for I := 0 to L.Count - 1 do begin Line := L[I]; Split(Line); if W.Count > 0 then AddModel; end;
      L.Text := Text;
      { comentario, continuacao com '+' (a linha fica vazia, a contagem nao muda) }
      K := -1;
      for I := 0 to L.Count - 1 do
      begin
        Line := Trim(L[I]);
        J := Pos(';', Line);
        if J > 0 then Line := Trim(Copy(Line, 1, J - 1));
        if (Line <> '') and (Line[1] = '*') then Line := '';
        if (Line <> '') and (Line[1] = '+') then
        begin
          LineNo := I + 1;
          if K < 0 then Bad('continuacao sem linha anterior');
          L[K] := L[K] + ' ' + Copy(Line, 2, MaxInt);
          Line := '';
        end;
        L[I] := Line;
        if Line <> '' then K := I;
      end;
      for I := 0 to L.Count - 1 do
      begin
        Line := L[I]; LineNo := I + 1;
        if not SameText(Copy(Line, 1, 6), '.model') then Continue;
        Split(Line);
        AddModel;
      end;
      for I := 0 to L.Count - 1 do
      begin
        Line := L[I]; LineNo := I + 1;
        Split(Line);
        if W.Count = 0 then Continue;
        Name := LowerCase(W[0]);
        if Name[1] = '.' then
        begin
          if Name = '.end' then Break;
          if (Name = '.model') or (Name = '.op') or (Name = '.title') then Continue;
          if Name = '.tran' then
          begin
            SetSweep(nsTran);
            Val(1, Result.TranStep); Val(2, Result.TranStop);
            if (W.Count > 3) and not SameText(W[3], 'uic') then NoMore(3);
            Result.HasTran := True;
          end
          else if Name = '.dc' then
          begin
            SetSweep(nsDC);
            if W.Count < 5 then Bad('.dc precisa de fonte, inicio, fim e passo');
            SweepName := LowerCase(W[1]);
            Val(2, SA); Val(3, SB); Val(4, SStep);
            NoMore(5);
          end
          else if Name = '.ac' then
          begin
            SetSweep(nsAC);
            if (W.Count < 5) or not SameText(W[1], 'dec') then Bad('.ac precisa de: dec, pontos por decada, frequencia inicial e final');
            Val(2, SStep); Val(3, SA); Val(4, SB);
            NoMore(5);
          end
          else if (Name = '.probe') or (Name = '.print') then
          begin
            for J := 1 to W.Count - 1 do Result.Probes.Add(LowerCase(W[J]));
          end
          else Bad('comando ' + W[0] + ' nao existe aqui');
          Continue;
        end;
        if W.Count < 3 then raise Exception.CreateFmt('Linha %d incompleta: "%s"', [LineNo, Line]);
        Node(1); Node(2);
        case Name[1] of
          'r': begin Val(3, A); if A <= 0 then Bad('resistencia deve ser > 0'); NoMore(4); C.AddResistor(W[1], W[2], A); end;
          'c': begin Val(3, A); if A <= 0 then Bad('capacitancia deve ser > 0'); El := C.AddCapacitor(W[1], W[2], A);
                 if Option(4, 'ic', B) then C.SetInitialVoltage(El, B); end;
          'l': begin Val(3, A); if A <= 0 then Bad('indutancia deve ser > 0'); El := C.AddInductor(W[1], W[2], A);
                 if Option(4, 'ic', B) then C.SetInitialCurrent(El, B); end;
          'i': Source(False);
          'v': Source(True);
          'd':
            if W.Count = 3 then C.AddDiode(W[1], W[2])
            else
            begin
              NoMore(4);
              K := FindModel(W[3]);
              if Models[K].Kind <> 'd' then Bad('o modelo nao e de diodo');
              C.AddDiode(W[1], W[2], Par(K, 'is', 1e-14), Par(K, 'n', 1), Par(K, 'bv', 0), Par(K, 'ibv', 1e-3));
            end;
          'q':
            begin
              Node(3);
              if W.Count < 5 then Bad('falta o modelo do transistor');
              NoMore(5);
              K := FindModel(W[4]);
              if (Models[K].Kind <> 'npn') and (Models[K].Kind <> 'pnp') then Bad('o modelo nao e NPN nem PNP');
              C.AddBJT(W[1], W[2], W[3], Par(K, 'is', 1e-16), Par(K, 'bf', 100), Par(K, 'br', 1), Models[K].Kind = 'pnp');
            end;
          'e':
            begin
              Node(3); Node(4); Val(5, A); NoMore(6);
              C.AddVCVS(W[1], W[2], W[3], W[4], A);
            end;
          's':
            begin
              Node(3); Node(4);
              if W.Count < 6 then Bad('falta o modelo da chave');
              NoMore(6);
              K := FindModel(W[5]);
              if Models[K].Kind <> 'sw' then Bad('o modelo nao e SW');
              C.AddSwitch(W[1], W[2], W[3], W[4], Par(K, 'ron', 1), Par(K, 'roff', 1e6), Par(K, 'vt', 0), Par(K, 'vh', 0.05));
            end;
          'm':
            begin
              Node(3);
              if W.Count < 5 then Bad('faltam Vth e K, ou o modelo');
              { quarto no (substrato) ligado a fonte, como no SPICE }
              if (W.Count = 6) and SameText(W[4], W[3]) then W.Delete(4);
              if ParseSpiceValue(W[4], A) and (W.Count = 6) then
              begin
                Val(5, B);
                C.AddNMOS(W[1], W[2], W[3], A, B);
              end
              else
              begin
                if W.Count > 5 then Bad('o substrato precisa estar ligado a fonte');
                K := FindModel(W[4]);
                if Models[K].Kind = 'nmos' then C.AddNMOS(W[1], W[2], W[3], Par(K, 'vto', 1), Par(K, 'kp', 2e-5), Par(K, 'lambda', 0))
                else if Models[K].Kind = 'pmos' then C.AddPMOS(W[1], W[2], W[3], Par(K, 'vto', -1), Par(K, 'kp', 2e-5), Par(K, 'lambda', 0))
                else Bad('o modelo nao e NMOS nem PMOS');
              end;
            end;
          else raise Exception.CreateFmt('Linha %d: elemento "%s" desconhecido', [LineNo, W[0]]);
        end;
      end;
      if Nodes.Count = 0 then raise Exception.Create('A netlist esta vazia.');
      for J := 0 to Result.Probes.Count - 1 do
        if Nodes.IndexOf(Result.Probes[J]) < 0 then raise Exception.Create('.probe: o no "' + Result.Probes[J] + '" nao existe');
      if not C.SolveDC then raise Exception.Create('Ponto DC nao convergiu: ' + C.LastError);
      for J := 0 to Nodes.Count - 1 do
        Result.DCNodes.Add(Nodes[J] + '=' + FloatToStr(C.NodeVoltage(Nodes[J]), InvariantFS));
      if Result.Probes.Count = 0 then Result.Probes.Assign(Nodes);
      case Result.Sweep of
        nsTran:
          begin
            Result.XLabel := 'Tempo (s)';
            if (Result.TranStep <= 0) or (Result.TranStop <= 0) then raise Exception.Create('.tran precisa de passo e tempo final > 0');
            if Result.TranStop / Result.TranStep > 200000 then raise Exception.Create('.tran com mais de 200000 passos: aumente o passo');
            Steps := Ceil(Result.TranStop / Result.TranStep - 1e-6);
            SizeResult(Steps + 1);
            { transitorio parte de capacitores descarregados (UIC), como um degrau }
            if not C.BeginTransient(Result.TranStep, True) then raise Exception.Create('Transitorio: ' + C.LastError);
            for K := 0 to Steps do
            begin
              if K > 0 then
                if not C.StepTransient then raise Exception.CreateFmt('Transitorio parou em t=%g: %s', [C.Time, C.LastError]);
              Sample(K, C.Time);
            end;
          end;
        nsDC:
          begin
            J := Sources.IndexOf(SweepName);
            if J < 0 then raise Exception.Create('.dc: a fonte "' + SweepName + '" nao existe');
            SweepEl := PtrInt(Sources.Objects[J]);
            if SweepName[1] = 'v' then Result.XLabel := UpperCase(SweepName) + ' (V)' else Result.XLabel := UpperCase(SweepName) + ' (A)';
            if (SStep = 0) or ((SB - SA) / SStep < 0) then raise Exception.Create('.dc: o passo nao leva do inicio ao fim');
            if (SB - SA) / SStep > 20000 then raise Exception.Create('.dc com mais de 20000 pontos: aumente o passo');
            Steps := Floor((SB - SA) / SStep + 1e-6);
            SizeResult(Steps + 1);
            for K := 0 to Steps do
            begin
              C.SetSourceValue(SweepEl, SA + K * SStep);
              if not C.SolveDC then raise Exception.CreateFmt('.dc parou em %g: %s', [SA + K * SStep, C.LastError]);
              Sample(K, SA + K * SStep);
            end;
          end;
        nsAC:
          begin
            Result.XLabel := 'Frequencia (Hz)';
            if (SStep < 1) or (SA <= 0) or (SB <= SA) then raise Exception.Create('.ac: use pontos >= 1 e 0 < inicial < final');
            Steps := Ceil(SStep * Log10(SB / SA) - 1e-6);
            if Steps > 5000 then raise Exception.Create('.ac com mais de 5000 pontos');
            SizeResult(Steps + 1);
            SetLength(Result.Phases, Steps + 1);
            SetLength(Re, Nodes.Count); SetLength(Im, Nodes.Count);
            Mag := 0;
            for K := 0 to Steps do
            begin
              F := SA * Power(10, K / SStep);
              if K = Steps then F := SB;
              if not C.SolveAC(F, Re, Im) then raise Exception.CreateFmt('.ac parou em %g Hz: %s', [F, C.LastError]);
              Result.Times[K] := F;
              SetLength(Result.Values[K], Result.Probes.Count);
              SetLength(Result.Phases[K], Result.Probes.Count);
              for J := 0 to Result.Probes.Count - 1 do
              begin
                El := C.NodeIndex(Result.Probes[J]);
                D := Sqrt(Sqr(Re[El]) + Sqr(Im[El]));
                Mag := Max(Mag, D);
                Result.Values[K][J] := D;
                Result.Phases[K][J] := RadToDeg(ArcTan2(Im[El], Re[El]));
              end;
            end;
            if Mag = 0 then raise Exception.Create('.ac: nenhuma fonte tem amplitude AC (escreva, por exemplo, V1 in 0 AC 1)');
          end;
      end;
      Result.Ok := True;
      Result.Message := Format('%d nos resolvidos', [Nodes.Count]);
      if Result.Ignored <> '' then Result.Message := Result.Message + '. Parametros de modelo sem efeito: ' + Result.Ignored;
    except
      on E: Exception do
      begin
        Result.Ok := False;
        Result.Message := E.Message;
      end;
    end;
  finally
    C.Free; Nodes.Free; Sources.Free; W.Free; L.Free;
  end;
end;

end.
