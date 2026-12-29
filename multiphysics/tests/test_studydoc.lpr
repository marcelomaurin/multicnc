program test_studydoc;
{ O documento do estudo sem janela: HTML, texto para a IA, Markdown, numeros
  que a IA inventou, limite de temperatura do material e o PDF. }
{$mode objfpc}{$H+}{$codepage utf8}
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, multiphysics_types, multiphysics_materials, multiphysics_studydoc, multiphysics_pdf, multiphysics_check;

const
  DATA = 'Força 1.234,5 N; tensão 81,83 MPa; flecha 0,2093 mm; malha 3645 nós TET10; variação 7,43%; 1,063E-9 N; ruptura 24.438,3 N';

var
  D: TStudyDoc;
  H, T, Dir, FN, E: string;
  F: TFileStream;
  Head: array[0..3] of AnsiChar;

function HeatPlate(const N: string): TMaterial;
var
  Junk: array[0..511] of Byte;
begin
  { suja a pilha: o material nao pode herdar lixo nos campos que nao informa }
  FillChar(Junk, SizeOf(Junk), $5A);
  if Junk[7] = 0 then Exit(Default(TMaterial));
  Result := MaterialByIndex(FindMaterial(N));
end;

begin
  Section('Documento');
  D := TStudyDoc.Create;
  try
    D.Title := 'Viga <1> & "2"';
    D.Heading('Conclusões');
    D.Finding(fmOk, 'aguenta'); D.Finding(fmWarn, 'pouca folga');
    Check((D.FindingCount = 2) and (D.Worst = fmWarn), 'conta as conclusoes e guarda a pior');
    D.BeginTable(['Grandeza', 'Valor']); D.Row(['Tensão <b>', '81,83 MPa']); D.EndTable;
    D.Image('PNGDEMENTIRA', 'Força x flexão');
    D.PlaceAI;
    H := D.Html;
    Check(Pos('Viga &lt;1&gt; &amp; ', H) > 0, 'titulo escapado');
    Check((Pos('Tensão &lt;b&gt;', H) > 0) and (Pos('Tensão <b>', H) = 0), 'celula escapada');
    Check((D.ImageCount = 1) and (Pos('data:image/png;base64,', H) > 0) and (Pos('Força x flexão', H) > 0), 'imagem dentro do arquivo, com legenda');
    Check(Pos('Análise por IA', H) = 0, 'sem IA, nenhuma parte de IA');
    T := D.Plain;
    Check((Pos('81,83 MPa', T) > 0) and (Pos('base64', T) = 0) and (Pos('PNGDEMENTIRA', T) = 0), 'o texto para a IA tem os numeros e nao tem imagem');
    D.SetAI('Análise por IA', 'pode ter erros', '## O que mostra'#10'- item **forte**'#10'<script>alert(1)</script>');
    H := D.Html;
    Check((Pos('Análise por IA', H) > 0) and (Pos('pode ter erros', H) > 0) and (Pos('<b>forte</b>', H) > 0), 'com IA, parte separada com aviso');
    Check((Pos('<script', H) = 0) and (Pos('&lt;script&gt;', H) > 0), 'HTML vindo da IA nao e executado');
    D.RightToLeft := True; D.Lang := 'ar-SA';
    Check(Pos('<html lang="ar-SA" dir="rtl">', D.Html) > 0, 'arabe da direita para a esquerda');

    Section('Markdown');
    H := MarkdownToHtml('## Título'#10'texto um'#10'texto dois'#10#10'1. a'#10'2. b'#10#10'| x | y |'#10'|---|---|'#10'| 1 | 2 |');
    Check(Pos('<h3>Título</h3>', H) > 0, 'titulo');
    Check(Pos('<p>texto um texto dois</p>', H) > 0, 'paragrafo junta as linhas');
    Check((Pos('<ol><li>a</li><li>b</li></ol>', H) > 0), 'lista numerada');
    Check((Pos('<td>x</td>', H) > 0) and (Pos('<td>2</td>', H) > 0) and (Pos('---', H) = 0), 'tabela sem a linha de tracos');
    Check(MarkdownToHtml('') = '', 'vazio');

    Section('Numeros que nao estao no estudo');
    Check(UnknownNumbers('A tensão é 81,83 MPa, cerca de 82, com 3645 nós e 7,4%.', DATA) = '', 'copiados e arredondados passam: ' + UnknownNumbers('A tensão é 81,83 MPa, cerca de 82, com 3645 nós e 7,4%.', DATA));
    Check(UnknownNumbers('Força de 1,2345 kN e 0,0818 GPa.', DATA) = '', 'troca de unidade por mil passa');
    Check(UnknownNumbers('A tensão é 97,2 MPa.', DATA) = '97,2', 'inventado aparece');
    Check(UnknownNumbers('97,2 e de novo 97,2; e 555.', DATA) = '97,2; 555', 'cada um uma vez');
    Check(UnknownNumbers('Siga 3 passos.', DATA) = '', 'contagem pequena nao conta');

    Section('Numeros curtos');
    DefaultFormatSettings.DecimalSeparator := ',';
    Check((Sig4(81.83456) = '81,83') and (Sig4(2) = '2') and (Sig4(0) = '0'), 'quatro algarismos: ' + Sig4(81.83456));
    Check((Sig2(7.43) = '7,4') and (Sig2(3e-8) = '0'), 'dois algarismos e resto de conta vira zero');

    Section('Material sem lixo de memoria');
    Check(HeatPlate('Aco carbono').MaxServiceTemperature = 0, 'aco sem limite de uso informado fica zero');
    Check(HeatPlate('ABS').MaxServiceTemperature = 80, 'ABS tem limite de 80 graus');

    Section('PDF');
    Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'mpdoc ação ' + IntToStr(GetProcessID);
    ForceDirectories(Dir); FN := Dir + '/estudo é.pdf';
    if PdfPrinter = '' then WriteLn('NÃO TESTADO: nenhum navegador que grave PDF nesta máquina')
    else
    begin
      Check(HtmlToPdf(D.Html, FN, E), 'cria o PDF em pasta com espaço e acento ' + E);
      Head[0] := #0;
      if FileExists(FN) then
      begin
        F := TFileStream.Create(FN, fmOpenRead); try F.ReadBuffer(Head, 4); Check((Head = '%PDF') and (F.Size > 5000), 'arquivo PDF de verdade'); finally F.Free; end;
      end else Check(False, 'arquivo PDF de verdade');
      F := TFileStream.Create(FN, fmOpenRead or fmShareExclusive);
      try {$IFDEF WINDOWS}Check(not HtmlToPdf(D.Html, FN, E) and (E = FN), 'PDF aberto em outro programa: avisa');{$ENDIF} finally F.Free; end;
    end;
    DeleteFile(FN); Check(RemoveDir(Dir), 'nada sobra na pasta');
  finally
    D.Free;
  end;
  Finish('documento do estudo');
end.
