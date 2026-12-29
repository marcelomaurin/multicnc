unit multiphysics_studydoc;

{ Documento completo de um estudo: titulos, textos, tabelas, imagens,
  conclusoes calculadas e a secao opcional da IA. Sai em HTML de um arquivo so
  (imagens dentro dele), pronto para imprimir em A4, e em texto puro, que e o
  que a IA recebe. Sem janela: a montagem fica com quem conhece o teste. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math;

type
  { como a conclusao aparece: atende, atencao, nao atende ou so informa }
  TFindingMark = (fmOk, fmWarn, fmBad, fmInfo);
  TStringArray = array of string;

  TStudyDoc = class
  private
    FHtml, FPlain: TStringList;
    FAISlot, FImages, FFindings: Integer;
    FWorst: TFindingMark;
    FInTable: Boolean;
    FCols: TStringArray;
  public
    Title, Lang: string;
    RightToLeft: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure Heading(const S: string);
    procedure SubHeading(const S: string);
    procedure Text(const S: string);
    procedure Note(const S: string);
    { tabela: BeginTable com os titulos das colunas (vazio = sem cabecalho), Row e EndTable }
    procedure BeginTable(const Cols: array of string);
    procedure Row(const Cells: array of string);
    procedure EndTable;
    { Png = conteudo do arquivo PNG. Half = meia largura da pagina }
    procedure Image(const Png, Caption: string; Half: Boolean = False);
    procedure Finding(Mark: TFindingMark; const S: string);
    { texto como foi escrito: registro, G-code, netlist }
    procedure Pre(const S: string);
    { aqui entra a analise por IA, se houver }
    procedure PlaceAI;
    { AnswerMarkdown: resposta da IA. Head e Warning ja traduzidos }
    procedure SetAI(const Head, Warning, AnswerMarkdown: string);
    function Html: string;
    { sem imagens e sem a secao da IA }
    function Plain: string;
    property ImageCount: Integer read FImages;
    property FindingCount: Integer read FFindings;
    property Worst: TFindingMark read FWorst;
  end;

function HtmlEscape(const S: string): string;
{ so o que uma IA costuma usar: titulos, listas, negrito, tabelas e paragrafos }
function MarkdownToHtml(const S: string): string;
{ numeros da resposta que nao estao nos dados, nem arredondados ou em outra
  unidade (x 10, 100, 1000...). Numeros inteiros ate 12 nao contam }
function UnknownNumbers(const Answer, Data: string): string;
{ 4 algarismos, sem zeros sobrando }
function Sig4(V: Double): string;
{ 2 algarismos, para porcentagem }
function Sig2(V: Double): string;

implementation

uses base64;

function SigN(V: Double; N: Integer): string;
var
  D: Integer;
begin
  if IsNan(V) or IsInfinite(V) then Exit('-');
  if V = 0 then Exit('0');
  if (Abs(V) >= 1e7) or (Abs(V) < 1e-4) then Exit(FormatFloat('0.###E+00', V));
  D := EnsureRange(N - 1 - Floor(Log10(Abs(V))), 0, 7);
  Result := FormatFloat('0.' + StringOfChar('#', D), V);
end;

function Sig4(V: Double): string;
begin
  Result := SigN(V, 4);
end;

function Sig2(V: Double): string;
begin
  if Abs(V) < 0.001 then Result := '0' else Result := SigN(V, 2);
end;

function HtmlEscape(const S: string): string;
begin
  Result := StringReplace(StringReplace(StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]),
    '>', '&gt;', [rfReplaceAll]), '"', '&quot;', [rfReplaceAll]);
end;

function Inline(const S: string): string;
var
  P: Integer;
  Open: Boolean;
begin
  Result := StringReplace(HtmlEscape(S), '`', '', [rfReplaceAll]);
  Open := False;
  repeat
    P := Pos('**', Result);
    if P = 0 then Break;
    Delete(Result, P, 2);
    if Open then Insert('</b>', Result, P) else Insert('<b>', Result, P);
    Open := not Open;
  until False;
  if Open then Result := Result + '</b>';
end;

function MarkdownToHtml(const S: string): string;
var
  L: TStringList;
  I, N, K: Integer;
  T, Par, List: string;

  procedure Flush;
  begin
    if Par <> '' then Result := Result + '<p>' + Par + '</p>' + LineEnding;
    Par := '';
  end;

  procedure Close;
  begin
    Flush;
    if List <> '' then Result := Result + '</' + List + '>' + LineEnding;
    List := '';
  end;

  procedure Item(const Tag, V: string);
  begin
    if List <> Tag then begin Close; Result := Result + '<' + Tag + '>'; List := Tag; end;
    Result := Result + '<li>' + Inline(V) + '</li>';
  end;

  procedure TableRow(V: string);
  var
    C: string;
    P: Integer;
  begin
    if List <> 'table' then begin Close; Result := Result + '<table>'; List := 'table'; end;
    if V[1] = '|' then Delete(V, 1, 1);
    if (V <> '') and (V[Length(V)] = '|') then Delete(V, Length(V), 1);
    C := StringReplace(StringReplace(StringReplace(V, '-', '', [rfReplaceAll]), ':', '', [rfReplaceAll]), '|', '', [rfReplaceAll]);
    if Trim(C) = '' then Exit;
    Result := Result + '<tr>';
    repeat
      P := Pos('|', V);
      if P = 0 then C := V else C := Copy(V, 1, P - 1);
      Result := Result + '<td>' + Inline(Trim(C)) + '</td>';
      Delete(V, 1, P);
    until P = 0;
    Result := Result + '</tr>';
  end;

begin
  Result := ''; Par := ''; List := '';
  L := TStringList.Create;
  try
    L.Text := S;
    for I := 0 to L.Count - 1 do
    begin
      T := Trim(L[I]);
      if (T = '') or (Pos('```', T) = 1) then begin Close; Continue; end;
      if (T = '---') or (T = '***') then begin Close; Continue; end;
      N := 0;
      while (N < Length(T)) and (T[N + 1] = '#') do Inc(N);
      if (N > 0) and (N < Length(T)) and (T[N + 1] = ' ') then
      begin
        Close;
        Result := Result + '<h3>' + Inline(Trim(Copy(T, N + 1, MaxInt))) + '</h3>' + LineEnding;
        Continue;
      end;
      if T[1] = '|' then begin TableRow(T); Continue; end;
      if (Length(T) > 2) and (T[1] in ['-', '*', '+']) and (T[2] = ' ') then begin Item('ul', Copy(T, 3, MaxInt)); Continue; end;
      K := 1;
      while (K <= Length(T)) and (T[K] in ['0'..'9']) do Inc(K);
      if (K > 1) and (K <= 3) and (K < Length(T)) and (T[K] in ['.', ')']) and (T[K + 1] = ' ') then
      begin Item('ol', Copy(T, K + 2, MaxInt)); Continue; end;
      if List <> '' then Close;
      if Par <> '' then Par := Par + ' ';
      Par := Par + Inline(T);
    end;
    Close;
  finally
    L.Free;
  end;
end;

{ leituras possiveis de um numero escrito: 3.645 pode ser 3,645 ou 3645 }
function Readings(const S: string; out A, B: Double; out Dec: Integer): Boolean;
var
  FS: TFormatSettings;
  T: string;
  P1, P2: Integer;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.'; FS.ThousandSeparator := #0;
  T := S; B := NaN; Dec := 0;
  P1 := LastDelimiter('.,', T);
  if P1 > 0 then
  begin
    P2 := LastDelimiter('.,', Copy(T, 1, P1 - 1));
    { o ultimo separador e o decimal, a nao ser que se repita (1.234.567) }
    if (P2 > 0) and (T[P1] = T[P2]) then
      T := StringReplace(StringReplace(T, '.', '', [rfReplaceAll]), ',', '', [rfReplaceAll])
    else
    begin
      Dec := Length(T) - P1;
      if (Dec = 3) and (P2 = 0) then
        B := StrToFloatDef(StringReplace(StringReplace(T, '.', '', [rfReplaceAll]), ',', '', [rfReplaceAll]), NaN, FS);
      T := StringReplace(StringReplace(Copy(T, 1, P1 - 1), '.', '', [rfReplaceAll]), ',', '', [rfReplaceAll]) + '.' + Copy(T, P1 + 1, MaxInt);
    end;
  end;
  Result := TryStrToFloat(T, A, FS);
end;

function Numbers(const S: string): TStringArray;
var
  I, J: Integer;
begin
  Result := nil;
  I := 1;
  while I <= Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then begin Inc(I); Continue; end;
    J := I;
    while (J <= Length(S)) and ((S[J] in ['0'..'9']) or ((S[J] in ['.', ',']) and (J < Length(S)) and (S[J + 1] in ['0'..'9']))) do Inc(J);
    { TET10, D3Q19, Apoio1: faz parte de um nome }
    if (I = 1) or not (S[I - 1] in ['A'..'Z', 'a'..'z', '_']) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(S, I, J - I);
      { 5.2E-9 }
      if (J < Length(S)) and (S[J] in ['E', 'e']) and (S[J + 1] in ['+', '-', '0'..'9']) then
      begin
        Inc(J);
        if S[J] in ['+', '-'] then Inc(J);
        while (J <= Length(S)) and (S[J] in ['0'..'9']) do Inc(J);
      end;
    end;
    I := J;
  end;
end;

function UnknownNumbers(const Answer, Data: string): string;
var
  A, D: TStringArray;
  V: array of Double;
  I, N, Dec: Integer;
  X, Y: Double;

  function Known(Z: Double): Boolean;
  var
    J, E: Integer;
    W, Tol: Double;
  begin
    Result := True;
    { arredondado na ultima casa escrita, ou 1% }
    Tol := Max(0.51 * Power(10, -Dec), 0.01 * Abs(Z));
    for J := 0 to N - 1 do
    begin
      if Abs(V[J] - Z) <= Tol then Exit;
      for E := 1 to 6 do
      begin
        W := V[J] * Power(10, E);
        if Abs(W - Z) <= 0.01 * Abs(Z) then Exit;
        W := V[J] / Power(10, E);
        if Abs(W - Z) <= 0.01 * Abs(Z) then Exit;
      end;
    end;
    Result := False;
  end;

begin
  Result := '';
  D := Numbers(Data); N := 0;
  SetLength(V, 2 * Length(D));
  for I := 0 to High(D) do
    if Readings(D[I], X, Y, Dec) then
    begin
      V[N] := X; Inc(N);
      if not IsNan(Y) then begin V[N] := Y; Inc(N); end;
    end;
  A := Numbers(Answer);
  for I := 0 to High(A) do
  begin
    if not Readings(A[I], X, Y, Dec) then Continue;
    if (Dec = 0) and (X <= 12) then Continue;
    if Known(X) or (not IsNan(Y) and Known(Y)) then Continue;
    if Pos(' ' + A[I] + ';', ' ' + Result + ';') > 0 then Continue;
    if Result <> '' then Result := Result + '; ';
    Result := Result + A[I];
  end;
end;

{ ---------------- o documento ---------------- }

constructor TStudyDoc.Create;
begin
  inherited Create;
  FHtml := TStringList.Create; FPlain := TStringList.Create;
  FAISlot := -1; FWorst := fmInfo; Lang := 'pt-BR';
end;

destructor TStudyDoc.Destroy;
begin
  FHtml.Free; FPlain.Free;
  inherited Destroy;
end;

function Lines(const S: string): string;
begin
  Result := StringReplace(StringReplace(HtmlEscape(S), #13#10, #10, [rfReplaceAll]), #10, '<br>', [rfReplaceAll]);
end;

procedure TStudyDoc.Heading(const S: string);
begin
  FHtml.Add('<h2>' + HtmlEscape(S) + '</h2>'); FPlain.Add(''); FPlain.Add('## ' + S);
end;

procedure TStudyDoc.SubHeading(const S: string);
begin
  FHtml.Add('<h3>' + HtmlEscape(S) + '</h3>'); FPlain.Add('### ' + S);
end;

procedure TStudyDoc.Text(const S: string);
begin
  FHtml.Add('<p>' + Lines(S) + '</p>'); FPlain.Add(S);
end;

procedure TStudyDoc.Note(const S: string);
begin
  FHtml.Add('<p class="note">' + Lines(S) + '</p>'); FPlain.Add(S);
end;

procedure TStudyDoc.BeginTable(const Cols: array of string);
var
  I: Integer;
  H: string;
begin
  FHtml.Add(BoolToStr(Length(Cols) = 0, '<table class="kv">', '<table>')); FInTable := True;
  SetLength(FCols, Length(Cols));
  if Length(Cols) = 0 then Exit;
  H := '<thead><tr>';
  for I := 0 to High(Cols) do begin FCols[I] := Cols[I]; H := H + '<th>' + HtmlEscape(Cols[I]) + '</th>'; end;
  FHtml.Add(H + '</tr></thead>');
end;

procedure TStudyDoc.Row(const Cells: array of string);
var
  I: Integer;
  H, T: string;
begin
  H := '<tr>'; T := '- ';
  for I := 0 to High(Cells) do
  begin
    if (I = 0) and (Length(FCols) = 0) then H := H + '<th>' + Lines(Cells[I]) + '</th>' else H := H + '<td>' + Lines(Cells[I]) + '</td>';
    if (I > 0) and ((I > 1) or (Length(FCols) > 0)) then T := T + '; ' else if I > 0 then T := T + ': ';
    if (I <= High(FCols)) and (FCols[I] <> '') then T := T + FCols[I] + ': ';
    T := T + StringReplace(StringReplace(Cells[I], #13#10, ', ', [rfReplaceAll]), #10, ', ', [rfReplaceAll]);
  end;
  FHtml.Add(H + '</tr>'); FPlain.Add(T);
end;

procedure TStudyDoc.EndTable;
begin
  if FInTable then FHtml.Add('</table>');
  FInTable := False; FCols := nil;
end;

procedure TStudyDoc.Image(const Png, Caption: string; Half: Boolean);
begin
  if Png = '' then Exit;
  Inc(FImages);
  if Half then FHtml.Add('<figure class="half">') else FHtml.Add('<figure>');
  FHtml.Add('<img alt="' + HtmlEscape(Caption) + '" src="data:image/png;base64,' + EncodeStringBase64(Png) + '">');
  FHtml.Add('<figcaption>' + HtmlEscape(Caption) + '</figcaption></figure>');
end;

procedure TStudyDoc.Finding(Mark: TFindingMark; const S: string);
const
  CLS: array[TFindingMark] of string = ('ok', 'warn', 'bad', 'info');
  SIGN: array[TFindingMark] of string = ('&#10003;', '!', '&#10007;', '&#8226;');
  WORD: array[TFindingMark] of string = ('[OK] ', '[!] ', '[X] ', '- ');
  RANK: array[TFindingMark] of Integer = (1, 2, 3, 0);
begin
  Inc(FFindings);
  if RANK[Mark] > RANK[FWorst] then FWorst := Mark;
  FHtml.Add('<div class="find ' + CLS[Mark] + '"><span>' + SIGN[Mark] + '</span><div>' + Lines(S) + '</div></div>');
  FPlain.Add(WORD[Mark] + S);
end;

procedure TStudyDoc.Pre(const S: string);
begin
  FHtml.Add('<pre>' + HtmlEscape(TrimRight(S)) + '</pre>'); FPlain.Add(TrimRight(S));
end;

procedure TStudyDoc.PlaceAI;
begin
  FAISlot := FHtml.Count; FHtml.Add('');
end;

procedure TStudyDoc.SetAI(const Head, Warning, AnswerMarkdown: string);
begin
  if FAISlot < 0 then PlaceAI;
  FHtml[FAISlot] := '<section class="ai"><h2>' + HtmlEscape(Head) + '</h2><p class="note">' + Lines(Warning) + '</p>' +
    MarkdownToHtml(AnswerMarkdown) + '</section>';
end;

function TStudyDoc.Html: string;
begin
  Result := '<!doctype html>' + LineEnding + '<html lang="' + Lang + '"';
  if RightToLeft then Result := Result + ' dir="rtl"';
  Result := Result + '><head><meta charset="utf-8"><title>' + HtmlEscape(Title) + '</title><style>' + LineEnding +
    '@page{size:A4;margin:15mm 14mm}' +
    'body{font-family:"Segoe UI","Noto Sans",Arial,sans-serif;font-size:10.5pt;line-height:1.45;color:#0f172a;max-width:182mm;margin:8mm auto}' +
    '@media print{body{margin:0;max-width:none}}*{-webkit-print-color-adjust:exact;print-color-adjust:exact}' +
    'h1{font-size:20pt;line-height:1.2;margin:0 0 4mm;color:#1e3a8a}h2{font-size:14pt;margin:8mm 0 2mm;padding-bottom:1mm;border-bottom:1px solid #cbd5e1;break-after:avoid}' +
    'h3{font-size:11.5pt;margin:4mm 0 1mm;break-after:avoid}p{margin:0 0 2mm;overflow-wrap:anywhere}.note{color:#475569;font-size:9.5pt}' +
    'table{border-collapse:collapse;margin:1mm 0 4mm;width:100%;font-size:9.5pt}th,td{border:1px solid #e2e8f0;padding:1.2mm 2mm;text-align:start;vertical-align:top;overflow-wrap:anywhere}' +
    '.kv th{width:42%}th{background:#f1f5f9;font-weight:600}tr{break-inside:avoid}thead{display:table-header-group}' +
    'figure{margin:2mm 0 4mm;break-inside:avoid}figure img{width:100%;border:1px solid #e2e8f0}figcaption{font-size:9pt;color:#475569;text-align:center}' +
    'figure.half{display:inline-block;width:48.5%;margin:1mm .5% 3mm}' +
    '.find{display:flex;gap:2.5mm;padding:1.8mm 2.5mm;margin:0 0 1.5mm;border-inline-start:1.2mm solid;background:#f8fafc;break-inside:avoid}.find span{font-weight:700;width:4mm;text-align:center}' +
    '.ok{border-color:#16a34a}.ok span{color:#16a34a}.warn{border-color:#d97706}.warn span{color:#d97706}.bad{border-color:#dc2626}.bad span{color:#dc2626}.info{border-color:#94a3b8}' +
    'pre{background:#f8fafc;padding:2.5mm;white-space:pre-wrap;overflow-wrap:anywhere;font-size:8.5pt;margin:0 0 3mm}' +
    '.ai{border:1px solid #a78bfa;background:#faf5ff;padding:1mm 4mm 2mm;margin-top:8mm}.ai h2{margin-top:2mm;border-color:#ddd6fe}' +
    '</style></head><body>' + LineEnding + '<h1>' + HtmlEscape(Title) + '</h1>' + LineEnding + FHtml.Text + '</body></html>' + LineEnding;
end;

function TStudyDoc.Plain: string;
begin
  Result := '# ' + Title + LineEnding + FPlain.Text;
end;

end.
