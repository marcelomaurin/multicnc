program test_sketch_script;

{ O script de figuras 2D do esboco (o que a IA do esboco escreve). }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  Classes, SysUtils, multicad_types, multicad_document, multicad_sketch, multicad_profile, multicad_solver, multicad_modelscript, multicad_sketchscript;

var
  Passed, Failed, I: Integer;
  S: TCadSketch; Ids: TCadIdArray; R: TCadScriptResult; Log: TStringList; P: TCadProfileResult; T: QWord;
  A, B, X, Src: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What, ' ', X); end else begin Inc(Failed); WriteLn('FALHOU: ', What, ' ', X); end;
  X := '';
end;

function Run(const AText: string): Boolean;
begin
  R := CadRunSketchScript(AText, S, Log, Ids); Result := R.Ok; if not Result then X := Format('%d: %s', [R.Line, R.Error]) else X := '';
end;

begin
  SetMultiByteConversionCodePage(CP_UTF8); SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  Log := TStringList.Create; S := TCadSketch.Create;
  Check(Run('const'#10'  L = 80; A = 50; F = 5; B = 8;'#10'var I, J: Integer;'#10'begin'#10'  Retangulo(0, 0, L, A);'#10'  for I := 0 to 1 do for J := 0 to 1 do Circulo((2*I-1)*(L/2-B), (2*J-1)*(A/2-B), F);'#10'end.'), 'chapa com quatro furos ');
  P := CadSketchProfiles(S); Check(P.Ok and (Length(P.Regions) = 1) and (Length(P.Regions[0].Holes) = 4), 'um contorno com quatro vazios');
  Check((S.EntityCount = 8) and (Length(Ids) = 8) and (Log.Count = 5), 'diz quais são as figuras novas');
  I := S.EntityCount; Check(Run('begin Circulo(0, 0, 10); end.') and (S.EntityCount = I + 1) and (Length(Ids) = 1), 'acrescenta ao que já existe');
  A := '';
  Check(not Run('begin Circulo(0, 0, 4); Linha(1, 1, 1, 1); end.') and (S.EntityCount = I + 1) and (Pos('mesmo ponto', X) > 0), 'com erro no meio, o esboço volta ao que era: ');
  Check(not Run('begin'#10'  Circulo(0, 0, 4);'#10'  Extrudar(10);'#10'end.') and (Pos('só há figuras 2D', X) > 0) and (R.Line = 3), 'não faz sólido: ');
  Check(not Run('begin EsbocoPlano(''superior''); end.') and (Pos('plano já está escolhido', X) > 0), 'não troca de plano: ');
  Check(not Run('begin MC025(0,0,1,1,''normal''); end.'), 'nome interno recusado: ');
  Check(not Run('begin while True do; end.') , 'repetição sem fim para: ');
  Check(not Run('begin while True do Circulo(0, 0, 5); end.') and (S.EntityCount = I + 1), 'figuras sem fim param: ');
  Check(not Run('begin end.'), 'sem figura é erro: ');
  Check(not Run('var Z: Double; begin Z := 0; Circulo(0, 0, 1/Z); end.'), 'divisão por zero: ');
  Check(not Run('begin Circulo(0, 0, -5); end.') and (S.EntityCount = I + 1), 'medida negativa: ');

  FreeAndNil(S); S := TCadSketch.Create;
  Check(Run('begin'#10'Linha(-10, 0, 10, 0); Arco(10, 5, 10, 0, 10, 10); Linha(10, 10, -10, 10); Arco3Pontos(-10, 10, -15, 5, -10, 0); Linha(0, -5, 0, 15, ''centro''); Linha(-20, 5, 20, 5, ''apoio'');'#10'end.'), 'linhas, arcos, centro e apoio ');
  P := CadSketchProfiles(S); Check(P.Ok and (Length(P.Loops) = 1) and (S.ConstraintCount = 4), Format('fecha, e os quatro cantos ficam ligados (%d) %s', [S.ConstraintCount, P.Message]));
  Check(CadSolveSketch(S).Converged, 'o esboço continua resolvendo');
  FreeAndNil(S); S := TCadSketch.Create;
  Check(Run('begin Elipse(0, 0, 40, 20, 30); Rasgo(50, 0, 70, 0, 6); Sextavado(-50, 0, 13); Poligono(0, 40, 20, 5); Ponto(1, 2); Mostrar(''oi '' + Numero(2.5)); end.') and (Log.IndexOf('oi 2.5') >= 0), 'elipse, rasgo, sextavado, polígono, ponto ');
  P := CadSketchProfiles(S); Check(P.Ok and (Length(P.Loops) = 4), 'quatro contornos ' + P.Message);
  T := GetTickCount64; Check(CadSolveSketch(S).Converged, 'resolve'); WriteLn('   ', GetTickCount64 - T, ' ms');
  FreeAndNil(S); S := TCadSketch.Create;
  Src := 'var I: Integer; A, B: Double; begin for I := 0 to 199 do begin A := I*2*Pi/200; B := (I+1)*2*Pi/200; Linha((20+2*Cos(12*A))*Cos(A), (20+2*Cos(12*A))*Sin(A), (20+2*Cos(12*B))*Cos(B), (20+2*Cos(12*B))*Sin(B)); end; end.';
  Check(Run(Src), 'contorno de 200 linhas '); T := GetTickCount64; CadSolveSketch(S); WriteLn('   ', GetTickCount64 - T, ' ms'); P := CadSketchProfiles(S); Check(P.Ok, 'fecha ' + P.Message);

  Check(CadSketchAIAnswer('Pronto:'#10'```pascal'#10'begin Circulo(0,0,5); end.'#10'```'#10, A, B) and (A = 'begin Circulo(0,0,5); end.') and (B = 'Pronto:'), 'separa o programa');
  Check(CadSketchAIAnswer('begin'#10'end.', A, B) and (B = ''), 'programa solto');
  Check(not CadSketchAIAnswer('Qual o diâmetro?', A, B) and (B = 'Qual o diâmetro?'), 'pergunta, sem programa: ' + B);
  A := CadSketchAIInstructions; Check((Pos('MC025', A) = 0) and (Pos('Extrudar', A) = 0) and (Pos('Tipo: string', A) > 0), 'a IA só recebe os comandos 2D');
  A := CadSketchAIRequest('um furo', 'Plano Frontal', S, 'begin end.', 'linha 1'); Check((Pos('Plano Frontal', A) > 0) and (Pos('linha de 22, 0', A) > 0) and (Pos('e mais 120', A) > 0) and (Pos('linha 1', A) > 0), 'o pedido leva o plano, as figuras, o script e o erro');
  S.Free; Log.Free;
  WriteLn(Passed, ' passaram, ', Failed, ' falharam'); Halt(Ord(Failed > 0));
end.
