program test_agentops;

{ A lista de operacoes que a IA devolve (CAD6): contas com origem na ficha,
  recusas, a placa de quatro furos, a esfera e o suporte, e as medidas tiradas
  do solido. Roda com o nucleo OpenCascade, se houver, e com o Pascal
  (MULTICAD_KERNEL=pascal). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, Math, fpjson, jsonparser, multicad_types, multicad_document, multicad_feature, multicad_rebuild,
  multicad_occt, multicad_agentops;

var
  Passed, Failed: Integer;
  OutBuf: array[0..0] of Char;

procedure Check(C: Boolean; const S: string);
begin
  if C then begin Inc(Passed); WriteLn('PASS: ', S); end
  else begin Inc(Failed); WriteLn('FALHOU: ', S); end;
end;

const
  PLATE_SHEET =
    '{"purpose":{"text":"Segura o motor."},"spec":{"items":[{"name":"Comprimento","value":"100","unit":"mm","tolerance":"±0,3 mm"},' +
    '{"name":"Largura","value":"60","unit":"mm"},{"name":"Espessura","value":"5","unit":"mm"},' +
    '{"name":"Diâmetro dos quatro furos","value":"4","unit":"mm"},{"name":"Material","value":"PETG"},' +
    '{"name":"Massa máxima","value":"40","unit":"g"}]},"interfaces":{"items":[{"name":"Distância entre furos","value":"80","unit":"mm"},' +
    '{"name":"Distância entre furos na largura","value":"4","unit":"cm"}]}}';
  PLATE_PLAN =
    '{"operacoes":[{"op":"extrudar","id":"placa","nome":"Placa","perfil":[{"forma":"retangulo","tamanho":["M1","M2"]}],"altura":"M3"},' +
    '{"op":"furo","id":"furos","nome":"Furos","em":{"face":"placa","lado":"topo"},"pontos":[["M5/2","M6/2"],["-M5/2","M6/2"],["M5/2","-M6/2"],["-M5/2","-M6/2"]],"diametro":"M4","passante":true},' +
    '{"op":"material","nome":"PETG"}],"medidas":[{"nome":"Comprimento","como":"tamanho_x"},{"nome":"Largura","como":"tamanho_y"},' +
    '{"nome":"Espessura","como":"altura","de":"placa"},{"nome":"Diâmetro dos quatro furos","como":"diametro","de":"furos"},' +
    '{"nome":"Material","como":"material"},{"nome":"Massa máxima","como":"massa"},{"nome":"Não existe","como":"altura"}]}';
  BALL_SHEET =
    '{"context":{"text":"Esfera decorativa de 10 cm em ABS, com um suporte."},"spec":{"items":[{"name":"Diâmetro da esfera","value":"10","unit":"cm"},' +
    '{"name":"Diâmetro do suporte","value":"60","unit":"mm"},{"name":"Altura do suporte","value":"20","unit":"mm"},{"name":"Material","value":"ABS"}]}}';

type
  TJob = class
    Sheet: TCadPlanSheet; Plan: TCadPlan; Doc: TCadDocument; RB: TCadRebuilder; Err: string; Ok: Boolean;
    { ACoarse: malha mais grossa sem OpenCascade, para o corte da esfera caber no tempo do CI }
    constructor Create(const ASheet, APlan: string; ACoarse: Double = 0);
    destructor Destroy; override;
    function Got(const AName: string): string;
    function V: Double;
  end;

function SheetOf(const S: string): TCadPlanSheet;
var J: TJSONData;
begin
  Result := TCadPlanSheet.Create; J := GetJSON(S);
  Result.ReadSheet(TJSONObject(J)); J.Free;
end;

constructor TJob.Create(const ASheet, APlan: string; ACoarse: Double);
begin
  Sheet := SheetOf(ASheet); Plan := TCadPlan.Create(Sheet); Doc := TCadDocument.Create; RB := TCadRebuilder.Create(Doc);
  if (ACoarse > 0) and not OcctAvailable then RB.ChordTol := ACoarse;
  Ok := Plan.Parse(APlan, Err);
  while Ok and (Plan.Done < Plan.Count) do Ok := Plan.Step(Doc, RB, Err);
  if Ok then Ok := Plan.Finished(RB, Err);
end;

destructor TJob.Destroy;
begin
  RB.Free; Doc.Free; Plan.Free; Sheet.Free;
  inherited Destroy;
end;

function TJob.Got(const AName: string): string;
var M: TCadPlanMeasure;
begin
  Result := '';
  for M in Plan.Measure(Doc, RB, nil) do if M.Name = AName then Result := Trim(M.Value + ' ' + M.UnitName);
end;

function TJob.V: Double;
begin Result := RB.TotalVolume; end;

procedure Refuses(S: TCadPlanSheet; const AExpr, APart: string);
var E: string;
begin
  E := '';
  try S.Eval(AExpr); except on X: ECadPlan do E := X.Message; end;
  Check(Pos(APart, E) > 0, 'recusa "' + AExpr + '": ' + E);
end;

procedure TestNumbers;
var S: TCadPlanSheet;
begin
  S := SheetOf(PLATE_SHEET);
  try
    Check((Length(S.Numbers) = 6) and (S.Numbers[0].Mm = 100) and (S.Numbers[4].Mm = 80) and (S.Numbers[5].Mm = 40), 'seis comprimentos, com cm virando mm' + LineEnding + S.NumberList);
    Check(Length(S.Asks) = 6, 'seis linhas pedidas em spec');
    Check(Abs(S.Eval('M1/2 - 2*M4') - 42) < 1E-9, 'M1/2 - 2*M4 = 42');
    Check(Abs(S.Eval('-(M1 + M2)/4') + 40) < 1E-9, '-(M1+M2)/4 = -40');
    Check(S.Eval('0') = 0, 'zero não precisa de origem');
    Refuses(S, '5', 'não vem da ficha'); Refuses(S, '3', 'não é um comprimento'); Refuses(S, 'M1+2', 'sem origem');
    Refuses(S, 'M9', 'não existe'); Refuses(S, 'M1*M2', 'não é um comprimento'); Refuses(S, 'M1*0.5', 'não vem da ficha');
    Refuses(S, 'M1/0', 'divisão por zero'); Refuses(S, '(M1', 'parêntese'); Refuses(S, 'M1; drop', 'não entendi'); Refuses(S, '', 'falta');
    S.AddSaid('Diâmetro 60 mm, altura 2 cm', 'Suporte', 'resposta');
    Check((Length(S.Numbers) = 8) and (S.Numbers[7].Mm = 20), 'a resposta da pessoa vira medida' + LineEnding + S.NumberList);
  finally S.Free; end;
  S := SheetOf(BALL_SHEET);
  try Check(Length(S.Numbers) = 3, 'o número da frase não repete o da especificação'); finally S.Free; end;
  S := SheetOf('{"context":{"text":"Uma esfera de 10 cm, de até 300 mm de base"}}');
  try Check((Length(S.Numbers) = 1) and (S.Numbers[0].Mm = 100), 'medida só na frase serve, e limite não'); finally S.Free; end;
end;

procedure TestPlate;
var J: TJob; Ex: Double;
begin
  J := TJob.Create(PLATE_SHEET, PLATE_PLAN);
  try
    Check(J.Ok, 'placa: ' + J.Err);
    Ex := 100 * 60 * 5 - 4 * Pi * 4 * 5;
    Check(Abs(J.V - Ex) < 3, Format('placa: volume %.3f, conta %.3f', [J.V, Ex]));
    Check(J.Got('Comprimento') = '100 mm', 'comprimento medido: ' + J.Got('Comprimento'));
    Check(J.Got('Largura') = '60 mm', 'largura medida: ' + J.Got('Largura'));
    Check(J.Got('Espessura') = '5 mm', 'espessura medida: ' + J.Got('Espessura'));
    Check(J.Got('Diâmetro dos quatro furos') = '4 mm', 'furo medido: ' + J.Got('Diâmetro dos quatro furos'));
    Check(J.Got('Material') = 'PETG', 'material: ' + J.Got('Material'));
    Check(Pos('37,', J.Got('Massa máxima')) = 1, 'massa: ' + J.Got('Massa máxima'));
    Check(J.Got('Não existe') = '', 'medida fora da ficha não é informada');
    Check(J.Plan.Mismatch(J.Plan.Measure(J.Doc, J.RB, nil)) = '', 'nada diferente da ficha');
    Check(J.Doc.FindByName('Furos') <> nil, 'a operação fica na árvore com o nome da lista');
  finally J.Free; end;
  J := TJob.Create(StringReplace(PLATE_SHEET, '"60"', '"70"', []), PLATE_PLAN);
  try Check(J.Ok and (J.Got('Largura') = '70 mm'), 'ficha com 70 de largura muda a largura medida: ' + J.Got('Largura')); finally J.Free; end;
  { medida trocada pela IA: a peca sai com 60 no x e o programa percebe }
  J := TJob.Create(PLATE_SHEET, StringReplace(PLATE_PLAN, '["M1","M2"]', '["M2","M1"]', []));
  try Check(J.Err <> '', 'eixos trocados: furo fora da face é recusado: ' + J.Err); finally J.Free; end;
end;

procedure TestBall;
var J: TJob; Ex: Double;
begin
  J := TJob.Create(BALL_SHEET, '{"operacoes":[{"op":"esfera","id":"bola","nome":"Esfera","diametro":"M1","altura_centro":"M1/2"},{"op":"material","nome":"ABS"}],' +
    '"medidas":[{"nome":"Diâmetro da esfera","como":"diametro","de":"bola"},{"nome":"Material","como":"material"}]}');
  try
    Ex := Pi * 1E6 / 6;
    Check(J.Ok, 'esfera: ' + J.Err);
    Check(Abs(J.V / Ex - 1) < 0.01, Format('esfera: volume %.0f, conta %.0f', [J.V, Ex]));
    Check(J.Got('Diâmetro da esfera') = '10 cm', 'diâmetro medido na unidade da ficha: ' + J.Got('Diâmetro da esfera'));
  finally J.Free; end;
  { berco: cilindro com a esfera tirada, encaixando 1/4 da altura }
  J := TJob.Create(BALL_SHEET, '{"operacoes":[{"op":"extrudar","id":"base","nome":"Suporte","perfil":[{"forma":"circulo","diametro":"M2"}],"altura":"M3"},' +
    '{"op":"esfera","id":"berco","nome":"Berço","corte":true,"diametro":"M1","altura_centro":"M1/2 + M3/2"}],' +
    '"medidas":[{"nome":"Altura do suporte","como":"altura"},{"nome":"Diâmetro do suporte","como":"diametro","de":"base"}]}', 0.2);
  try
    Check(J.Ok, 'suporte: ' + J.Err);
    { calota de 9 mm (R=50, raio 30) limitada a 10 mm: h = 50 - 40 = 10 }
    Ex := Pi * 900 * 20 - Pi * 100 * (150 - 10) / 3;
    Check(Abs(J.V / Ex - 1) < 0.02, Format('suporte: volume %.0f, conta %.0f', [J.V, Ex]));
    Check((J.Got('Diâmetro do suporte') = '60 mm'), 'suporte medido: ' + J.Got('Diâmetro do suporte') + ', ' + J.Got('Altura do suporte'));
  finally J.Free; end;
  J := TJob.Create(BALL_SHEET, '{"operacoes":[{"op":"revolucionar","id":"anel","nome":"Anel","centro":["0","M3"],"perfil_rz":[["M2/4","0"],["M2/2","0"],["M2/2","M3"],["M2/4","M3"]]}]}');
  try Check(J.Ok and (Abs(J.V / (Pi * (900 - 225) * 20) - 1) < 0.01), Format('anel fora do centro: %.0f %s', [J.V, J.Err])); finally J.Free; end;
end;

procedure TestColor;

  procedure Color(const AMaterial, AColor: string; AWant: Integer; const AGot: string);
  var J: TJob;
  begin
    J := TJob.Create('{"spec":{"items":[{"name":"Lado","value":"20","unit":"mm"},{"name":"Material","value":"' + AMaterial + '"}]}}',
      '{"operacoes":[{"op":"extrudar","id":"b","nome":"B","perfil":[{"forma":"retangulo","tamanho":["M1","M1"]}],"altura":"M1"},{"op":"material","nome":"ABS"' + AColor + '}],"medidas":[{"nome":"Material","como":"material"}]}');
    try Check(J.Ok and (J.Doc.MaterialColor = AWant) and (J.Got('Material') = AGot), AMaterial + AColor + ': ' + IntToHex(J.Doc.MaterialColor, 6) + ' ' + J.Got('Material') + J.Err); finally J.Free; end;
  end;

begin
  Color('ABS branco', '', $F0F0F0, 'ABS branco'); Color('ABS, cor branca', ',"cor":"branca"', $F0F0F0, 'ABS branco');
  Color('ABS', '', -1, 'ABS'); Color('ABS', ',"cor":"azul"', -1, 'ABS');
end;

procedure TestShapes;
var J: TJob; B: TCadBox3;
const S = '{"spec":{"items":[{"name":"A","value":"40","unit":"mm"},{"name":"B","value":"20","unit":"mm"},{"name":"C","value":"10","unit":"mm"},{"name":"R","value":"3","unit":"mm"}]}}';

  procedure Shape(const APlan, AWhat: string; AVol: Double; ATol: Double = 0.5);
  begin
    J := TJob.Create(S, '{"operacoes":[' + APlan + ']}');
    try Check(J.Ok and (Abs(J.V - AVol) < ATol), Format('%s: volume %.2f, conta %.2f %s', [AWhat, J.V, AVol, J.Err])); finally J.Free; end;
  end;

const
  BOX = '{"op":"extrudar","id":"b","nome":"Bloco","perfil":[{"forma":"retangulo","tamanho":["M1","M2"]}],"altura":"M3"}';
begin
  Shape(BOX + ',{"op":"extrudar","id":"t","nome":"Pino","em":{"face":"b","lado":"topo"},"perfil":[{"forma":"retangulo","centro":["M1/4","M2/4"],"tamanho":["M3","M3"]}],"altura":"M3"}', 'ressalto no topo', 9000);
  Shape(BOX + ',{"op":"cortar","id":"t","nome":"Rasgo","em":{"face":"b","lado":"topo"},"perfil":[{"forma":"retangulo","tamanho":["M3","M3"]}],"profundidade":"M3/2"}', 'rasgo cego no topo', 7500);
  Shape(BOX + ',{"op":"cortar","id":"t","nome":"Rasgo","em":{"face":"b","lado":"frente"},"perfil":[{"forma":"retangulo","centro":["0","M3/2"],"tamanho":["M3","M4"]}],"profundidade":"M4"}', 'rasgo na frente', 8000 - 90);
  Shape(BOX + ',{"op":"furo","id":"t","nome":"Furo","em":{"face":"b","lado":"direita"},"pontos":[["M2/4","M3/2"]],"diametro":"M4","passante":true}', 'furo de lado a lado', 8000 - Pi * 2.25 * 40, 3);
  Shape(BOX + ',{"op":"cortar","id":"t","nome":"Janela","em":{"plano":"frontal"},"perfil":[{"forma":"retangulo","centro":["0","M3/2"],"tamanho":["M3","M4"]}],"passante":true}', 'janela passante pelo plano frontal', 8000 - 600);
  Shape(BOX + ',{"op":"filete","id":"f","nome":"Cantos","de":"b","lado":"verticais","raio":"M4"}', 'quatro cantos arredondados', 8000 - (4 - Pi) * 9 * 10, 1.5);
  Shape(BOX + ',{"op":"chanfro","id":"f","nome":"Quina","de":"b","lado":"topo","medida":"M4"}', 'chanfro no topo', 8000 - (9 / 2 * 120 - 4 * 27 / 3), 1);
  Shape(BOX + ',{"op":"extrudar","id":"p","nome":"Parede","em":{"plano":"frontal","distancia":"M2/2 - M4"},"perfil":[{"forma":"poligono","pontos":[["-M1/2","0"],["M1/2","0"],["0","M1"]]}],"altura":"M4"}', 'parede em triângulo no fundo', 8000 + (800 - (40 + 30) / 2 * 10) * 3);
  J := TJob.Create(S, '{"operacoes":[' + BOX + ',{"op":"extrudar","id":"p","nome":"Parede","em":{"plano":"frontal","distancia":"M2/2"},"perfil":[{"forma":"retangulo","centro":["0","M3/2"],"tamanho":["M3","M3"]}],"altura":"M4"},' +
    '{"op":"extrudar","id":"q","nome":"Aba","em":{"plano":"lateral","distancia":"M1/2"},"perfil":[{"forma":"retangulo","centro":["0","M3/2"],"tamanho":["M3","M3"]}],"altura":"M4"}]}');
  try
    B := J.RB.Body(0).Mesh.Bounds;
    Check(J.Ok and (Abs(B.Min.Z + 13) < 1E-6) and (Abs(B.Max.Z - 10) < 1E-6) and (Abs(B.Max.X - 23) < 1E-6) and (Abs(B.Min.Y) < 1E-6),
      Format('fundo é -Z e direita é +X: z %.2f a %.2f, x até %.2f %s', [B.Min.Z, B.Max.Z, B.Max.X, J.Err]));
  finally J.Free; end;
end;

procedure Fails(const AWhat, ASheet, APlan, APart: string);
var J: TJob; Clean: Boolean;
begin
  J := TJob.Create(ASheet, APlan);
  try
    { com erro na operacao, nada dela pode ficar na peca }
    Clean := (J.Plan.Done > 0) or (J.Doc.Count = 4);
    Check(not J.Ok and (Pos(APart, J.Err) > 0) and Clean, AWhat + ': ' + J.Err);
  finally J.Free; end;
end;

procedure TestRefusals;
const
  A = '{"op":"extrudar","id":"a","nome":"A","perfil":[{"forma":"circulo","diametro":"M1"}],"altura":"M3"}';
begin
  Fails('texto solto', PLATE_SHEET, 'Claro, vou desenhar.', 'JSON');
  Fails('lista vazia', PLATE_SHEET, '{"operacoes":[]}', 'vazia');
  Fails('operação de fora', PLATE_SHEET, '{"operacoes":[{"op":"apagar_arquivo","id":"x"}]}', 'indisponível');
  Fails('número inventado', PLATE_SHEET, '{"operacoes":[{"op":"extrudar","id":"a","nome":"A","perfil":[{"forma":"circulo","diametro":60}],"altura":"M3"}]}', 'não vem da ficha');
  Fails('altura negativa', PLATE_SHEET, '{"operacoes":[{"op":"extrudar","id":"a","nome":"A","perfil":[{"forma":"circulo","diametro":"M1"}],"altura":"-M3"}]}', 'maior que zero');
  Fails('material de fora', PLATE_SHEET, '{"operacoes":[' + A + ',{"op":"material","nome":"ABS"}]}', 'não está na ficha');
  Fails('material desconhecido', PLATE_SHEET, '{"operacoes":[' + A + ',{"op":"material","nome":"Kryptonita"}]}', 'tabela');
  Fails('referência a operação que não existe', PLATE_SHEET, '{"operacoes":[' + A + ',{"op":"filete","id":"f","nome":"F","de":"z","lado":"topo","raio":"M4"}]}', 'anterior');
  Fails('id repetido', PLATE_SHEET, '{"operacoes":[' + A + ',' + A + ']}', 'se repete');
  Fails('raio que não cabe', PLATE_SHEET, '{"operacoes":[' + A + ',{"op":"filete","id":"f","nome":"F","de":"a","lado":"topo","raio":"M1"}]}', 'operação 2');
  Fails('partes soltas', PLATE_SHEET, '{"operacoes":[' + A + ',{"op":"extrudar","id":"b","nome":"B","perfil":[{"forma":"circulo","centro":["2*M1","0"],"diametro":"M2"}],"altura":"M3"}]}', 'pedaços soltos');
  Fails('contorno aberto ou cruzado', PLATE_SHEET, '{"operacoes":[{"op":"extrudar","id":"a","nome":"A","perfil":[{"forma":"poligono","pontos":[["0","0"],["M1","0"],["0","M1"],["M1","M1"]]}],"altura":"M3"}]}', 'operação 1');
end;

procedure TestQuestion;
var S: TCadPlanSheet; P: TCadPlan; E: string; Q: TCadPlanQuestion;
begin
  S := SheetOf(BALL_SHEET); P := TCadPlan.Create(S);
  try
    Check(P.Parse('```json'#10'{"perguntas":[{"pergunta":"Que tamanho tem o suporte?","medida":"Tamanho do suporte","opcoes":[{"resposta":"Diâmetro 60 mm","efeito":"Firme."}]}],"operacoes":[]}'#10'```', E), 'pergunta com cerca de código: ' + E);
    Q := P.Question(0);
    Check((P.QuestionCount = 1) and (Q.Subject = 'Tamanho do suporte') and (Length(Q.Answers) = 1) and (Q.Why <> ''), 'pergunta completa');
  finally P.Free; S.Free; end;
end;

begin
  SetTextBuf(Output, OutBuf, 1);
  TestNumbers; TestPlate; TestBall; TestColor; TestShapes; TestRefusals; TestQuestion;
  WriteLn(Format('PASS test_agentops: %d verificações, falhas=%d, OpenCascade=%s', [Passed + Failed, Failed, BoolToStr(OcctAvailable, True)]));
  if Failed > 0 then Halt(1);
end.
