program test_multiproject_i18n;

{ Traducoes do MultiProject sob Xvfb.
  1. A tabela: 11 colunas, os mesmos % na mesma ordem, nada vazio e nada de
     portugues repetido em outra coluna fora da lista de excecoes.
  2. A janela em cada idioma, em todas as etapas e vistas, trocando pelo mesmo
     seletor do cabecalho: nenhum texto em portugues, nenhum botao cortado,
     nenhum rotulo maior que o seu lugar.
  3. Os dialogos, nos 11 idiomas.
  4. Ida e volta: o portugues volta igual, e o texto digitado e ainda nao
     aplicado, a etapa e a selecao ficam.
  Opcional: --shot <prefixo> salva capturas em alemao, russo, chines e arabe. }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, StrUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Grids, Graphics, Menus,
  LCLIntf, LCLType, Types, Process, LazUTF8,
  multisuite_i18n, multisuite_controls, multiproject_lang, multiproject_types, multiproject_document, multiproject_conflicts, aiconflictlog,
  multiproject_views, multiproject_main, multiproject_dpi, multiproject_newdlg, multiproject_finddlg, multiproject_decisiondlg,
  multiproject_review, multiproject_feasibility, aidecisionlog, aireferencelog, multiproject_refs, aichattranscript, aisurvey, multiproject_chat, multiproject_phase, aichatview, multiproject_analyst,
  multiproject_aidlg, multiproject_aiconfig, multiproject_ask, aiunifiedllm, aillmproviders, aifeasibilitylog, aidocversions, multiproject_docpanel, multiproject_sheet, multiproject_sheetpanel, multiproject_revpanel, multiproject_repactdlg, aiprojectduration, aitaskgraph, aitasksheet, multiproject_approval, aiapprovallog, multiproject_projectdoc, aireviewcycle, aiganttview, aiboardview;

const
  ALL_LANGS = [slEnUS, slEsES, slItIT, slFrFR, slDeDE, slRuRU, slZhCN, slHiIN, slJaJP, slArSA];
  { iguais ao portugues de proposito: teclas, siglas, marcas e filtros de arquivo }
  SAME_ALWAYS: array[0..12] of string = ('Ctrl+Z', 'Ctrl+Y', 'Ctrl+F2', 'Esc', '%s  /  MultiSuite',
    'PostgreSQL: %s', 'MultiProject (*.mproj)|*.mproj', 'CNC Router', 'Laser', '•  rev. %s  •  %s',
    '- %s [local]', '[local]', 'Total %s');
  { a palavra e a mesma nos dois idiomas; o espanhol fica no limite abaixo }
  SAME_WORDS: array[0..17] of string = ('it=Motivo: "%s"', 'en=Manual', 'en=Material', 'de=Material', 'de=Autor',
    'it=Tipo', 'it=Nome', 'it=E-mail', 'it=IA', 'it=IA %s', 'it=--- IA (%s) ---', 'it=&IA',
    'it=Analista', 'fr=IA', 'it=Requisito', 'it=Motivo', 'it=Data', 'de=Version');
  SAME_WORDS_FR: array[0..3] of string = ('fr=IA %s', 'fr=--- IA (%s) ---', 'fr=&IA', 'fr=ou');
  ES_SAME_MAX = 100;      { palavras espanholas iguais as portuguesas (Estado, Recursos, Aplicar...) }

type
  TSheet = record S: array[TSuiteLang] of string; end;

  { olha o dialogo aberto e fecha }
  TPeek = class
    Name: string;
    Seen: Boolean;
    Step: Integer;
    Saved: string;
    function Reply(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;
    function SaveAs(var AFile: string): Boolean;
    procedure Tick(Sender: TObject);
  end;

  TFailFast = class
    procedure OnException(Sender: TObject; E: Exception);
  end;

var
  Passed, Failed: Integer;
  F: TMultiProjectForm;
  Header: TSuiteHeader;
  ShotPrefix: string;
  Sheet: array of TSheet;
  UserText, PtTexts: TStringList;
  Peek: TPeek;
  LangName: string;

function TPeek.SaveAs(var AFile: string): Boolean;
begin
  AFile := GetTempDir(False) + ExtractFileName(AFile); Saved := AFile; Result := True;
end;

procedure TFailFast.OnException(Sender: TObject; E: Exception);
begin
  Writeln('EXCECAO NA TELA: ', E.ClassName, ': ', E.Message);
  DumpExceptionBackTrace(Output); Flush(Output);
  Halt(2);
end;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then Inc(Passed)
  else
  begin
    Inc(Failed);
    Writeln('FALHOU: ', What);
  end;
end;

procedure Pump;
var I: Integer;
begin
  for I := 1 to 4 do begin Application.ProcessMessages; Sleep(8); end;
end;

procedure Shot(const AName: string);
var Output: string;
begin
  if ShotPrefix = '' then Exit;
  Pump; F.Repaint; Pump;
  RunCommand('import', ['-window', 'root', ShotPrefix + AName + '.png'], Output);
end;

function SheetFile: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + '../src/app/multiproject_i18n.txt';
end;

function Marks(const S: string): string;
var I, J: Integer;
begin
  Result := ''; I := 1;
  while I < Length(S) do
  begin
    if S[I] = '%' then
    begin
      J := I + 1;
      while (J < Length(S)) and (S[J] in ['0'..'9', '.', ':']) do Inc(J);
      if S[J] in ['s', 'd', 'f', '%'] then begin Result := Result + Copy(S, I, J - I + 1) + ' '; I := J; end;
    end;
    Inc(I);
  end;
end;

function InList(const S: string; const A: array of string): Boolean;
var I: Integer;
begin
  for I := 0 to High(A) do if A[I] = S then Exit(True);
  Result := False;
end;

function LangCode(L: TSuiteLang): string;
begin
  Result := Copy(SUITE_LANG_CODES[L], 1, 2);
end;

function IsSameOk(L: TSuiteLang; const Pt: string): Boolean;
begin
  Result := InList(Pt, SAME_ALWAYS) or InList(LangCode(L) + '=' + Pt, SAME_WORDS) or
    InList(LangCode(L) + '=' + Pt, SAME_WORDS_FR);
end;

{ a linha que cabe palavra por palavra e nao cabe inteira prendia a LCL do GTK num laco }
procedure TestWrap;
var Bmp: TBitmap; W, I: Integer; T, L: string; Ok, Same: Boolean; R: TRect; Parts: TStringList;
const SAMPLES: array[0..3] of string = ('开始 26/10/2026 08:00   完成 26/10/2026 17:00'#10'总时差 8h   自由 8h',
  'Uma frase comum com palavras de tamanhos diferentes'#10#10'e outra linha.', 'Palavraenormesemnenhumespacoparaquebrar', '要开始对话，请选择一个。项目可按步骤继续。');
begin
  Bmp := TBitmap.Create; Parts := TStringList.Create;
  try
    Bmp.SetSize(4, 4); Bmp.Canvas.Font.Size := 10;
    Ok := True; Same := True;
    for T in SAMPLES do
      for W := 40 to 420 do
      begin
        Parts.Text := PJWrap(Bmp.Canvas, T, W);
        L := '';
        for I := 0 to Parts.Count - 1 do
        begin
          Ok := Ok and (Bmp.Canvas.TextWidth(Parts[I]) <= W);
          L := L + StringReplace(Parts[I], ' ', '', [rfReplaceAll]);
        end;
        Same := Same and (L = StringReplace(StringReplace(T, #10, '', [rfReplaceAll]), ' ', '', [rfReplaceAll]));
        R := PJTextRect(Bmp.Canvas, T, W);
        Ok := Ok and (R.Bottom > 0) and (R.Right <= W + 1);
      end;
    Check(Ok, 'toda linha quebrada cabe na largura');
    Check(Same, 'a quebra nao perde nem troca letra');
    Check(PJWrap(Bmp.Canvas, 'a'#10#10'b', 200) = 'a'#10#10'b', 'linha vazia fica');
  finally
    Parts.Free; Bmp.Free;
  end;
end;

procedure TestSheet;
var
  T: TStringList; I, N, P, EsSame: Integer; Rest, Part, Bad, Same: string; L: TSuiteLang; Row: TSheet;
begin
  T := TStringList.Create;
  EsSame := 0;
  try
    T.LoadFromFile(SheetFile);
    for I := 0 to T.Count - 1 do
    begin
      if (Trim(T[I]) = '') or (T[I][1] = '#') then Continue;
      Rest := T[I]; N := 0; Row := Default(TSheet);
      repeat
        P := Pos(' || ', Rest);
        if P > 0 then begin Part := Copy(Rest, 1, P - 1); Delete(Rest, 1, P + 3); end else Part := Rest;
        if N <= Ord(High(TSuiteLang)) then Row.S[TSuiteLang(N)] := Trim(Part);
        Inc(N);
      until P = 0;
      if N <> 11 then Check(False, Format('linha %d com %d colunas', [I + 1, N]));
      Bad := ''; Same := '';
      for L := Succ(Low(L)) to High(L) do
      begin
        if (Row.S[L] = '') or (Marks(Row.S[L]) <> Marks(Row.S[slPtBR])) then Bad := Bad + ' ' + LangCode(L);
        if (Row.S[L] = Row.S[slPtBR]) and not IsSameOk(L, Row.S[slPtBR]) then
          if L = slEsES then Inc(EsSame) else Same := Same + ' ' + LangCode(L);
        if PJT(Row.S[slPtBR]) <> Row.S[SuiteCurrentLang] then Bad := Bad + ' (fora da tabela gerada)';
      end;
      if Bad <> '' then Check(False, 'vazio ou % diferente em' + Bad + ': ' + Row.S[slPtBR]);
      if Same <> '' then Check(False, 'portugues copiado em' + Same + ': ' + Row.S[slPtBR]);
      SetLength(Sheet, Length(Sheet) + 1); Sheet[High(Sheet)] := Row;
    end;
  finally
    T.Free;
  end;
  Check(Length(Sheet) > 900, Format('tabela com %d textos', [Length(Sheet)]));
  Check(EsSame <= ES_SAME_MAX, Format('espanhol igual ao portugues: %d textos', [EsSame]));
end;

{ mensagens prontas da biblioteca: chegam em portugues e saem no idioma }
procedure TestMessages;
var I: Integer; M, Got, Want: string;
begin
  for I := 0 to High(PJ_MESSAGES) do
  begin
    M := StringReplace(PJ_MESSAGES[I], '%s', 'T-0001', [rfReplaceAll]);
    Got := PJTMsg(M);
    Want := StringReplace(SuiteTr(PJ_MESSAGES[I]), '%s', 'T-0001', [rfReplaceAll]);
    if (Got <> Want) or ((SuiteTr(PJ_MESSAGES[I]) = PJ_MESSAGES[I]) and (SuiteCurrentLang <> slEsES)) then
      Check(False, LangName + ' mensagem sem traducao: ' + M + ' -> ' + Got);
  end;
  Check(True, 'mensagens');
end;

procedure SwitchTo(L: TSuiteLang);
begin
  Header.LangCombo.ItemIndex := Ord(L);
  Header.LangCombo.OnChange(Header.LangCombo);
  LangName := LangCode(L);
  Pump;
end;

{ nomes dados pela pessoa nao se traduzem: saem do texto antes de conferir }
procedure CollectUserText;
var I, J: Integer; T: TPJTask;

  procedure Add(const S: string);
  begin
    if Length(Trim(S)) >= 2 then UserText.Add(Trim(S));
  end;

  function ByLength(A, B: Integer): Integer;
  begin Result := Length(UserText[B]) - Length(UserText[A]); end;

begin
  UserText.Clear;
  Add(F.Doc.Name); Add(F.Doc.ObjectiveShort); Add(F.Doc.ObjectiveLong); Add(F.Doc.ObjectiveScope); Add(F.Doc.Author);
  for I := 0 to F.Doc.Count - 1 do
  begin
    T := F.Doc.Tasks[I];
    Add(T.Name); Add(T.ShortDesc); Add(T.LongDesc); Add(T.TechText); Add(T.Notes);
    for J := 0 to High(T.TechItems) do begin Add(T.TechItems[J].Key); Add(T.TechItems[J].Value); Add(T.TechItems[J].UnitName); end;
    for J := 0 to High(T.FuncSpec) do begin Add(T.FuncSpec[J].Text); Add(T.FuncSpec[J].Evidence); end;
  end;
  for I := 0 to F.Doc.ResourceCount - 1 do
  begin
    Add(F.Doc.Resources[I].Name); Add(F.Doc.Resources[I].Email); Add(F.Doc.Resources[I].Role); Add(F.Doc.Resources[I].Group);
  end;
  for I := 0 to F.Doc.CalendarCount - 1 do
    for J := 0 to F.Doc.Calendars[I].ExceptionCount - 1 do Add(F.Doc.Calendars[I].ExceptionAt(J).Name);
  for I := 0 to F.Doc.Decisions.Count - 1 do
  begin Add(F.Doc.Decisions[I].Question); Add(F.Doc.Decisions[I].Answer); end;
  for I := 0 to UserText.Count - 1 do
    for J := I + 1 to UserText.Count - 1 do
      if ByLength(I, J) > 0 then UserText.Exchange(I, J);
end;

function Strip(const S: string): string;
var I: Integer;
begin
  Result := S;
  for I := 0 to UserText.Count - 1 do
    if Pos(UserText[I], Result) > 0 then Result := StringReplace(Result, UserText[I], '~', [rfReplaceAll]);
end;

function IsLetter(C: Char): Boolean;
begin
  Result := C in ['a'..'z', 'A'..'Z', #128..#255];
end;

{ acha na tela um pedaco de texto do codigo que a traducao deveria ter trocado }
function LeftOver(const S: string): string;
var
  I, P, Q: Integer; T, K: string; L: TSuiteLang;
begin
  Result := '';
  L := SuiteCurrentLang;
  T := Strip(S);
  if Trim(T) = '' then Exit;
  for I := 0 to High(Sheet) do
  begin
    if Sheet[I].S[L] = Sheet[I].S[slPtBR] then Continue;
    K := Sheet[I].S[slPtBR];
    { o pedaco fixo mais comprido do modelo }
    if Pos('%', K) > 0 then
    begin
      Q := Pos('%', K);
      if Q > Length(K) div 2 then K := Trim(Copy(K, 1, Q - 1))
      else K := Trim(Copy(K, RPos('%', K) + 2, MaxInt));
      if (Length(K) < 8) or (Pos('%', K) > 0) then Continue;
    end;
    { palavra curta pode existir no outro idioma: so vale o texto inteiro }
    if (Length(K) < 8) or (Pos(' ', K) = 0) then
    begin
      if Trim(T) = K then Exit(K);
      Continue;
    end;
    P := Pos(K, T);
    if P = 0 then Continue;
    if (P > 1) and IsLetter(T[P - 1]) then Continue;
    if (P + Length(K) <= Length(T)) and IsLetter(T[P + Length(K)]) then Continue;
    { a propria traducao pode conter o texto (espanhol) }
    if Pos(K, Sheet[I].S[L]) > 0 then Continue;
    Exit(K);
  end;
end;

{ sem os codigos, numeros e nomes de programa: sobra so o que e palavra }
function Words(const S: string): string;
const KNOWN: array[0..51] of string = ('MultiProject', 'MultiCAD', 'MultiCAM', 'MultiCNC', 'MultiAssembly', 'MultiPhysics',
  'MultiSlicer', 'MultiSuite', 'MakePCB', 'LaserPCB', 'LaserArt', 'RouterPCB', 'MakeRouter', 'G-code', 'Gantt', 'Demo',
  'Laser', 'CNC Router', 'Material', 'R$', 'OK', 'T-0', 'M-0', 'R-0', 'D-0', 'V-0', 'Esc', 'http', 'eh', 'mm',
  'OpenAI-compatible', 'OpenAI', 'neural-api', 'xAI', 'llama.cpp', 'RunPod', 'Qwen', 'OpenRouter', 'Ollama', 'Mistral',
  'Groq', 'Kimi', 'GLM', 'Google Antigravity', 'Antigravity', 'Codex', 'ChatGPT', 'Google Gemini', 'DeepSeek', 'Cerebras', 'Anthropic Claude', '•');
var I: Integer; T: string;
begin
  T := Strip(S);
  for I := 0 to High(KNOWN) do T := StringReplace(T, KNOWN[I], ' ', [rfReplaceAll]);
  Result := '';
  for I := 1 to Length(T) do if IsLetter(T[I]) then Result := Result + T[I] else Result := Result + ' ';
  Result := DelSpace1(Trim(Result));
  if UTF8Length(Result) < 3 then Result := '';
end;

procedure CheckText(const Where, S: string);
var K: string;
begin
  if Trim(S) = '' then Exit;
  K := Words(S);
  if (K = 'E Mail') or (K = 'local') then K := '';
  if (K <> '') and (SuiteCurrentLang = slPtBR) then PtTexts.Add(K)
  else if (K <> '') and not (SuiteCurrentLang in [slEsES, slItIT]) and (PtTexts.IndexOf(K) >= 0) and
    (SuiteTr(Trim(S)) = Trim(S)) and not IsSameOk(SuiteCurrentLang, Trim(S)) then
    Check(False, Format('%s, %s: fora da tabela: "%s"', [LangName, Where, S]));
  K := LeftOver(S);
  if K <> '' then
  begin
    { em espanhol muitas palavras coincidem com outras chaves }
    if (SuiteCurrentLang = slEsES) and (Pos(' ', K) = 0) then Exit;
    Check(False, Format('%s, %s: ficou "%s" em "%s"', [LangName, Where, K, S]));
  end;
end;

procedure ScanMenu(const Where: string; M: TMenuItem);
var I: Integer;
begin
  CheckText(Where + ' menu', M.Caption); CheckText(Where + ' menu', M.Hint);
  for I := 0 to M.Count - 1 do ScanMenu(Where, M[I]);
end;

{ altura que o texto pede na largura do rotulo }
function LabelNeeds(L: TLabel; out W: Integer): Integer;
var R: TRect; Bmp: TBitmap; Fl: Cardinal;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(4, 4);
    Bmp.Canvas.Font.Assign(L.Font);
    R := Rect(0, 0, L.Width, 10000);
    Fl := DT_CALCRECT or DT_NOPREFIX;
    if L.WordWrap then R := PJTextRect(Bmp.Canvas, L.Caption, L.Width)
    else DrawText(Bmp.Canvas.Handle, PChar(L.Caption), Length(L.Caption), R, Fl);
    W := R.Right - R.Left;
    Result := R.Bottom - R.Top;
  finally
    Bmp.Free;
  end;
end;

procedure ScanControl(const Where: string; C: TControl);
var I, J, W, H: Integer; G: TStringGrid; Cb: TCustomComboBox; Bmp: TBitmap; Icon: Boolean; Need: Integer; Pth: string;
begin
  { as outras paginas sao carregadas ao abrir, ja no idioma }
  if (C is TTabSheet) and (F.Pages.ActivePage <> C) then Exit;
  Pth := Where + ' ' + C.ClassName + ' ' + C.Name;
  CheckText(Pth + ' hint', C.Hint);
  if C is TSuiteHeader then Exit;
  if C is TLabel then
  begin
    CheckText(Pth, TLabel(C).Caption);
    if C.IsVisible and not TLabel(C).AutoSize and (Trim(TLabel(C).Caption) <> '') and (C <> F.StatusLabel) and (C <> F.InfoLabel) then
    begin
      H := LabelNeeds(TLabel(C), W);
      if (H > C.Height + 2) or (W > C.Width + 2) then
        Check(False, Format('%s, %s: rotulo cortado (%d x %d em %d x %d): %s', [LangName, Where, W, H, C.Width, C.Height, TLabel(C).Caption]));
    end;
  end
  else if C is TSuiteButton then
  begin
    CheckText(Pth, TSuiteButton(C).Caption);
    if C.IsVisible and (TSuiteButton(C).Caption <> '') then
    begin
      Icon := (F.ButtonShowsIcon(TSuiteButton(C)) or (GetParentForm(C) <> F)) and not (C.Parent is TPJAskPanel);
      Need := PJButtonNeeds(TSuiteButton(C), Icon);
      if C.Width < 90 then Dec(Need, 10);
      if Need > C.Width then
        Check(False, Format('%s, %s: botao cortado (%d de %d): %s', [LangName, Where, C.Width, Need, TSuiteButton(C).Caption]));
    end;
  end
  else if (C is TButton) or (C is TCheckBox) or (C is TRadioButton) then
  begin
    CheckText(Pth, C.Caption);
    if C.IsVisible then
    begin
      Bmp := TBitmap.Create;
      try
        Bmp.SetSize(4, 4); Bmp.Canvas.Font.Assign(C.Font);
        Need := Bmp.Canvas.TextWidth(C.Caption) + 12 + 12 * Ord(C is TCheckBox);
      finally
        Bmp.Free;
      end;
      if (Need > C.Width) and (C.Left + Need > C.Parent.ClientWidth) or ((C is TButton) and (Need > C.Width)) then
        Check(False, Format('%s, %s: texto cortado (%d de %d): %s', [LangName, Where, C.Width, Need, C.Caption]));
    end;
  end
  else if C is TCustomComboBox then
  begin
    Cb := TCustomComboBox(C);
    for I := 0 to Cb.Items.Count - 1 do CheckText(Pth, Cb.Items[I]);
  end
  else if C is TCustomListBox then
    for I := 0 to TCustomListBox(C).Items.Count - 1 do CheckText(Pth, TCustomListBox(C).Items[I])
  else if C is TCustomMemo then CheckText(Pth, TCustomMemo(C).Text)
  else if C is TCustomEdit then begin CheckText(Pth, TCustomEdit(C).Text); CheckText(Pth, TCustomEdit(C).TextHint); end
  else if C is TStringGrid then
  begin
    G := TStringGrid(C);
    for I := 0 to G.RowCount - 1 do for J := 0 to G.ColCount - 1 do CheckText(Pth, G.Cells[J, I]);
  end
  else if (C is TPanel) or (C is TCustomForm) or (C is TGroupBox) then CheckText(Pth, C.Caption);
  if C is TWinControl then
    for I := 0 to TWinControl(C).ControlCount - 1 do ScanControl(Where, TWinControl(C).Controls[I]);
end;

{ textos desenhados direto no canvas }
procedure ScanDrawn(const Where: string);
var I, J: Integer;
begin
  for I := 0 to 6 do CheckText(Where + ' coluna do Gantt', F.Gantt.ColumnCaptions[I]);
  Check(F.Gantt.MonthNames = SuiteTr('jan,fev,mar,abr,mai,jun,jul,ago,set,out,nov,dez'), LangName + ' meses do Gantt');
  Check(F.Team.MonthNames = F.Gantt.MonthNames, LangName + ' meses da equipe');
  for I := 0 to F.Board.CardCount - 1 do
  begin
    CheckText(Where + ' cartao', F.Board.Card(I).Title); CheckText(Where + ' cartao', F.Board.Card(I).Subtitle);
    CheckText(Where + ' cartao', F.Board.Card(I).Footer); CheckText(Where + ' cartao', F.Board.Card(I).Badge);
  end;
  for I := 0 to F.Network.NodeCount - 1 do
    for J := 0 to High(F.Network.Node(I).Lines) do CheckText(Where + ' rede', F.Network.Node(I).Lines[J]);
  for I := 0 to F.Team.RowCount - 1 do
  begin CheckText(Where + ' equipe', F.Team.Row(I).Title); CheckText(Where + ' equipe', F.Team.Row(I).Subtitle); end;
end;

procedure ScanAsk(const Where: string; P: TPJAskPanel; const AKept: string); forward;

procedure ScanWindow;
var N, I: Integer;
begin
  for N := 0 to PAGE_TASK do
  begin
    F.SelectTask('T-0002');
    F.ShowStep(N);
    Pump;
    ScanControl('etapa ' + IntToStr(N + 1), F);
    ScanDrawn('etapa ' + IntToStr(N + 1));
    if (SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA]) then Shot(Format('%s_etapa%d', [LangName, N + 1]));
  end;
  ScanAsk('janela', F.AskPanel, 'Nada mudou no projeto.');
  for I := 0 to F.ComponentCount - 1 do
    if F.Components[I] is TMenu then ScanMenu('janela', TMenu(F.Components[I]).Items);
end;

{ a faixa da IA, em cada falha e na espera, com o texto inteiro }
procedure ScanAsk(const Where: string; P: TPJAskPanel; const AKept: string);
var A: TPJAskFault;

  procedure One(const What: string);
  begin
    Application.ProcessMessages;
    CheckText(Where, P.Text);
    ScanControl(Where + ' ' + What, P);
    if P.WantedHeight > P.Height then
      Check(False, Format('%s, %s: a faixa corta o texto (%d em %d): %s', [LangName, Where, P.WantedHeight, P.Height, P.Text]));
  end;

begin
  for A := Succ(afNone) to High(A) do
  begin P.Failed(A, 'generativelanguage.googleapis.com', '~', AKept, 120); One('falha'); end;
  P.Ready(PJT('O rascunho da IA chegou. Usar apaga o que você escreveu.'), PJT('Usar o rascunho')); One('pronta');
  P.Ready(PJT('As tarefas propostas pela IA chegaram.'), PJT('Ver as sugestões')); One('pronta');
  P.Note('Envio cancelado.'); One('nota');
  P.Clear;
  Check(LeftOver(PJWaitText(46000, PJT('Lendo a sua resposta'), False)) + LeftOver(PJWaitText(6000, PJT('Montando as tarefas'), False)) +
    LeftOver(PJWaitText(6000, PJT('Lendo o andamento das tarefas'), False)) + LeftOver(PJWaitText(6000, PJT('Lendo o objetivo e os limites'), False)) +
    LeftOver(PJWaitText(6000, '', True)) = '', LangName + ' frases de espera');
end;

{ analista de mentira: anota um pouco, sugere e troca, depois responde tudo }
function TPeek.Reply(const AText: string; out AReply: TPJAnalystReply; out AReason: string): Boolean;

  procedure Put(const AItem: string; AState: TAISurveyState; const AValue: string);
  begin
    SetLength(AReply.Updates, Length(AReply.Updates) + 1);
    with AReply.Updates[High(AReply.Updates)] do begin Item := AItem; State := AState; Value := AValue; Basis := '~'; Quote := '~'; end;
  end;

var I: Integer;
begin
  Result := True; AReason := ''; AReply := Default(TPJAnalystReply); AReply.Message := '~?';
  Inc(Step);
  case Step of
    1: begin Put('purpose', assAnswered, '~'); Put('sizes', assAnswered, '~'); end;
    2: begin Put('sizes', assAnswered, '~~'); Put('load', assEstimated, '~'); end;
    else
      for I := 0 to F.Doc.Survey.Count - 1 do
        if not F.Doc.Survey.Resolved(I) then
          if F.Doc.Survey[I].Needed then Put(F.Doc.Survey[I].Id, assAnswered, '~') else Put(F.Doc.Survey[I].Id, assNotApplicable, '');
  end;
end;

procedure TPeek.Tick(Sender: TObject);
var D: TCustomForm; I: Integer;
begin
  if Seen then Exit;
  { sem gerenciador de janelas o dialogo pode nao ficar ativo: procura o que esta na tela }
  D := nil;
  for I := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[I] <> F) and Screen.CustomForms[I].Visible then D := Screen.CustomForms[I];
  if D = nil then Exit;
  Seen := True;
  ScanControl('dialogo ' + Name, D);
  if ShotPrefix <> '' then
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then
    begin
      for I := 1 to 6 do begin D.Repaint; Application.ProcessMessages; Sleep(10); end;
      Shot(LangName + '_' + Name);
    end;
  D.ModalResult := mrCancel;
end;

procedure Dialog(const AName: string; ADialog: TCustomForm);
begin
  Peek.Name := AName; Peek.Seen := False;
  try
    ADialog.ShowModal;
    Check(Peek.Seen, LangName + ' dialogo ' + AName);
  finally
    ADialog.Free;
  end;
end;

procedure PrepareProject; forward;

{ MA09: lista, ficha com e sem falta, liberada, cartoes. O texto da pessoa e "~" }
procedure ScanSheets;
var D: TPJSheetPanel; A, G: TAISheetParts; Q: TAISheetPart; K: TPJTaskKind; X: TAISheetIssue; Qs: TAISheetQuestions; T: TPJTask; Why, Cfg: string; L: TStringList;

  procedure Look(const What: string);
  var I: Integer; Q: TAISheetPart;
  begin
    F.RefreshAll; Pump;
    for I := 0 to D.View.PieceCount - 1 do CheckText('ficha ' + What, D.View.PieceText(I));
    for Q := Low(Q) to High(Q) do begin CheckText('aviso ' + What, D.View.NoteText(AI_SHEET_PARTS[Q])); if D.Side.Parts.Visible then CheckText('parte', D.Side.Parts.Missing[Q]); end;
    CheckText('ficha ' + What, D.HeaderText); CheckText('ficha ' + What, D.BadgeText);
    CheckText('coluna ' + What, D.Side.CountText); CheckText('coluna ' + What, D.Side.BodyText); CheckText('coluna ' + What, D.Side.NoteText); CheckText('estado', F.StatusText);
    ScanControl('fichas ' + What, F);
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then Shot(LangName + '_ficha_' + What);
  end;
  procedure Card(const What: string);
  var M: TAIChatItem; J: Integer;
  begin
    if not D.Card(M) then begin Check(False, LangName + ' cartao das fichas ' + What); Exit; end;
    CheckText('cartao ' + What, M.Title); CheckText('cartao ' + What, M.Text); CheckText('cartao ' + What, M.Detail); CheckText('cartao ' + What, M.Link);
    for J := 0 to High(M.Buttons) do CheckText('cartao ' + What, M.Buttons[J]);
  end;

begin
  D := F.SheetPanel; F.Doc.Author := '~'; D.Open(''); Look('vazia');
  { sugestoes: a lista espera a pessoa }
  T := F.Doc.AddTask('', tkGeneral, '~', '~'); T.State := tsSuggested; T.Origin.Rule := 'AITaskList'; T.Origin.By := 'ai'; Card('proposta'); Look('proposta'); D.Open(T.Id); Look('proposta_ficha'); T.State := tsPlanned;
  T := F.Doc.AddTask('', tkGeneral, '~~', '~~'); Card('faltam'); D.Open(T.Id); Look('sem');
  D.Side.Button(saByHand).Click; Look('em_branco'); Card('precisa');
  { uma ficha inteira de "~", com medida, e depois liberada }
  A := Default(TAISheetParts);
  for Q := Low(Q) to High(Q) do A[Q].Text := '~ 1 mm ' + IntToStr(Ord(Q));
  A[aspRequirements].Text := ''; AISheetAdd(A[aspRequirements], AISheetItem('', '', '', '')); A[aspRequirements].Items[0].Ref := F.Doc.Survey.Requirements[F.Doc.Survey.RequirementCount - 1].Id;
  A[aspSpec].Text := ''; AISheetAdd(A[aspSpec], AISheetItem('~', '1', 'mm', PJ_ANALYST)); A[aspSpec].Items[0].Tolerance := '~1';
  A[aspDecisions].Text := ''; AISheetAdd(A[aspDecisions], AISheetItem('~', '', '', PJ_ANALYST, '~'));
  A[aspAcceptance].Text := ''; AISheetAdd(A[aspAcceptance], AISheetItem('', '', '', '', '~ 1 mm')); A[aspAcceptance].Items[0].How := '~';
  A[aspOutputs].Text := ''; AISheetAdd(A[aspOutputs], AISheetItem('~', '', '', '', '~'));
  A[aspReferences].Text := '~~~~~~~~~'; A[aspReferences].NotApplicable := True;
  A[aspInputs].Text := ''; AISheetAdd(A[aspInputs], AISheetItem('~', '1', 'mm', PJ_ANALYST)); A[aspInterfaces] := A[aspInputs];
  Check(PJSetSheet(F.Doc, T, A, '~', Why), LangName + ' ficha: ' + Why);
  Check(PJSheetIssues(F.Doc, T) = nil, LangName + ' ficha sem falta');
  Look('completa'); PJReadByPerson(F.Doc, T, '~'); Look('pronta'); PJReleaseSheet(F.Doc, T, '~', Why); Look('liberada'); D.Open(''); Look('lista');
  { cada falta, em cada tipo de tarefa }
  G := A; G[aspSpec].Items[0].UnitName := ''; G[aspSpec].Items[0].Source := ''; G[aspInputs].Items[0].Source := ''; G[aspAcceptance].Items[0].How := ''; G[aspRequirements].Items := nil;
  G[aspRisks].Text := ''; G[aspReferences].Text := ''; G[aspContext].NotApplicable := True; G[aspLimits].Text := 'T-0099';
  for K := Low(K) to High(K) do
  begin
    T := F.Doc.FindTask(F.Doc[F.Doc.Count - 1].Id); T.Kind := K;
    for X in PJCheckParts(F.Doc, T, G) do CheckText('falta', PJSheetIssueText(X));
  end;
  T.Kind := tkGeneral; X := Default(TAISheetIssue); X.Quote := '~'; X.Sentence := '~'; X.Code := 'clash'; CheckText('falta', PJSheetIssueText(X)); X.Code := 'copied'; CheckText('falta', PJSheetIssueText(X)); X.Code := 'vague'; CheckText('falta', PJSheetIssueText(X));
  Check(PJSetSheet(F.Doc, T, A, '~', Why), LangName + ' ficha: ' + Why);
  Qs := nil; SetLength(Qs, 1); Qs[0].Part := aspRisks; Qs[0].Question := '~'; Qs[0].Suggestion := '~'; PJSheetRead(F.Doc, T, Qs, '~'); D.Open(T.Id); Look('pergunta'); Card('pergunta');
  { com IA configurada mudam os botoes; nada e enviado }
  Cfg := GetTempDir(False) + 'mp_i18n_ia.ini'; L := TStringList.Create;
  L.Text := '[LLM]'#10'Provider=OpenAI-compatible'#10'Model=~'#10'Token=x'#10'URL=http://127.0.0.1:9/v1/chat/completions'; L.SaveToFile(Cfg); L.Free;
  PJAIConfigFile := Cfg; Look('com_ia'); Card('com_ia'); D.Open(''); Look('lista_com_ia'); PJAIConfigFile := '-'; DeleteFile(Cfg);
  F.OnDocSaveAs := @Peek.SaveAs; D.SaveWord; F.OnDocSaveAs := nil; CheckText('estado', F.StatusText); DeleteFile(Peek.Saved);
  D.Open(''); PJAnswerQuestion(F.Doc, T, 0, '~', '~'); PJReadByPerson(F.Doc, T, '~'); Card('fim');
end;

{ MA10: a revisao em cada estado, com todos os campos que mudam }
procedure ScanReview;
var R: TPJReviewPanel; Why, Cfg: string; I: Integer; T: TPJTask; It: TAIReviewItem; L: TStringList; Rl: TAIApprovalRules;

  procedure Look(const What: string);
  var I, N: Integer; M: TAIChatItem; A: TPJReviewAct; B: TPJReviewSideAct;
  begin
    F.RefreshAll; R.Open; Pump;
    for I := 0 to R.RowCount - 1 do CheckText('revisao ' + What, R.RowText(I));
    CheckText('revisao ' + What, R.QuestionText); CheckText('revisao ' + What, R.Side.BodyText); CheckText('revisao ' + What, R.Side.NoteText); CheckText('estado', F.StatusText);
    for I := 0 to 4 do for N := 0 to 2 do CheckText('antes e depois', R.Side.CellText(I, N));
    if R.Card(M) then
    begin
      CheckText('cartao ' + What, M.Title); CheckText('cartao ' + What, M.Text); CheckText('cartao ' + What, M.Detail); CheckText('cartao ' + What, M.Badge);
      for I := 0 to High(M.Buttons) do CheckText('cartao ' + What, M.Buttons[I]);
    end;
    for A := Low(A) to High(A) do
      if R.Button(A).IsVisible then Check(PJButtonNeeds(R.Button(A), False) <= R.Button(A).Width + 10, Format('%s botao da revisao cortado: %s (%d)', [LangName, R.Button(A).Caption, R.Button(A).Width]));
    for B := Low(B) to High(B) do
      if R.Side.Button(B).IsVisible then Check(PJButtonNeeds(R.Side.Button(B), False) <= R.Side.Button(B).Width + 10, LangName + ' botao da coluna cortado: ' + R.Side.Button(B).Caption);
    ScanControl('revisao ' + What, F);
    CheckText('relatorio', PJReviewText(F.Doc));
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then Shot(LangName + '_revisao_' + What);
  end;
  procedure Propose(const ARef: string; AImpact: TAIReviewImpact; const AChanges: TAIReviewChanges);
  begin
    It := Default(TAIReviewItem); It.Ref := ARef; It.Impact := AImpact; It.Note := '~'; It.By := '~'; It.Changes := AChanges; F.Doc.Reviews.Propose(It);
  end;
  procedure Doubt;
  begin
    F.Doc.AddDecision('~', '~', 'T-0001', Why); F.RefreshAll; Look('parada');
    F.Doc.ResolveDecision(F.Doc.Decisions[F.Doc.Decisions.Count - 1].Id, '~', '~', '~', Why);
  end;

begin
  F.Doc.Modified := False; F.NewProject(pmAssisted); R := F.ReviewPanel; F.Doc.Name := '~'; F.Doc.Author := '~'; F.Doc.Revision := 'A'; Look('nenhuma');
  for I := 1 to 6 do
  begin
    T := F.Doc.AddTask('', tkPart, '~', '~'); T.AddTechItem('~', '1', 'mm'); T.AddCriterion('CA-01', '~'); T.FixedCost := 5; F.Doc.SetDurationText(T.Id, '4h', Why);
    if I > 1 then F.Doc.SetPredecessorsText(T.Id, F.Doc[I - 2].Id, Why); if I < 3 then T.State := tsDone;
  end;
  F.Doc.AddDecision('~', '~', 'T-0001', Why); F.Doc.ResolveDecision('D-0001', '~', '~', '~', Why);
  Look('comeco'); R.Button(raNone).Click; CheckText('campo', F.Chat.EditingLabel); F.Chat.CancelEdit;
  Propose('T-0001', ariInvalid, [AIReviewChange('spec', '~', '1', '2', 'mm'), AIReviewChange('duration', '', '4h', '8h'), AIReviewChange('cost', '', '5', '9')]);
  Propose('T-0002', ariNone, nil);
  Propose('T-0003', ariAdjust, [AIReviewChange('criterion', 'CA-01', '~', '~~'), AIReviewChange('summary', '', '~', '~~'), AIReviewChange('predecessors', '', 'T-0002', 'T-0001'),
    AIReviewChange('new_task', '~', '', '{"kind":"part","summary":"~","duration":"2h","after":["T-0002"],"before":["T-0004"]}'), AIReviewChange('spec', '~', '1', '', 'mm')]);
  Propose('T-0004', ariAdjust, [AIReviewChange('cancel', '', '', 'yes')]);
  Propose('T-0005', ariNone, nil); Propose('T-0006', ariNone, nil);
  Look('paga'); R.Button(raDisagree).Click; CheckText('campo', F.Chat.EditingLabel); F.Chat.Input.Text := '~'; F.Chat.Send; Look('discorda'); R.Button(raKeep).Click; Look('recusada');
  R.Back; CheckText('estado', F.StatusText); R.Accept('other'); R.Accept; Look('campos'); R.Accept; Look('retirar');
  Doubt; Look('antes_aceita'); R.Button(raDisagree).Click; F.Chat.Input.Text := '~'; F.Chat.Send; R.Button(raKeep).Click; Doubt; Look('antes_recusada');
  while R.Current <> '' do
  begin
    Why := R.Current;
    if not R.HasProposal then for I := 4 to 6 do Propose('T-000' + IntToStr(I), ariNone, nil);
    F.RefreshAll;
    if R.Button(raSame).Visible then begin Look('juntas'); R.ConfirmSame; end else if R.Button(raProject).Visible then R.Accept('project') else R.Accept;
    CheckText('estado', F.StatusText); if R.Current = Why then Break;
  end;
  Check(R.Current = '', LangName + ' revisao ate o fim: ' + F.StatusText); Look('pronta');
  { quem pode mudar vai para o aprovador }
  Rl := F.Doc.Approval.Rules; SetLength(Rl.Approvers, 1); Rl.Approvers[0] := Default(TAIApprover); Rl.Approvers[0].Id := 'AP-01'; Rl.Approvers[0].Name := '~'; Rl.Need := aanNeeded;
  F.Doc.Approval.SetRules(Rl, '~', Now, Why); Look('aprovador');
  { com IA mudam os botoes }
  R.Back; Cfg := GetTempDir(False) + 'mp_i18n_ia.ini'; L := TStringList.Create;
  L.Text := '[LLM]'#10'Provider=OpenAI-compatible'#10'Model=~'#10'Token=x'#10'URL=http://127.0.0.1:9/v1/chat/completions'; L.SaveToFile(Cfg); L.Free;
  PJAIConfigFile := Cfg; Look('com_ia'); PJAIConfigFile := '-'; DeleteFile(Cfg);
  R.Accept; R.Approve; CheckText('estado', F.StatusText); F.InsertClickForTest;
  Check(F.Doc.Reviews.ActiveIndex < 0, LangName + ' aprovada: ' + F.StatusText); Look('aprovada');
  { a tela Mudar }
  It := Default(TAIReviewItem); It.Ref := 'T-0005'; Peek.Name := 'mudar';
  with TPJRepactDialog.CreateFor(F, F.Doc, It, '') do
  try
    Show; Pump; SaveButton.Click; CheckText('mudar', ErrorLabel.Caption); ScanControl('mudar', TControl(Grid.Parent));
    Note.Text := '~'; Impact.ItemIndex := 0; Grid.Cells[2, 1] := '9h'; SaveButton.Click; CheckText('mudar', ErrorLabel.Caption);
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then Shot(LangName + '_mudar');
  finally Free; end;
end;

{ MA07: cartoes, folha, coluna da direita e versoes }
procedure ScanDocument;
const WAYS: array[0..3] of string = ('por mensagem', 'por e-mail', 'por telefone', 'pessoalmente');
var Rl: TAIApprovalRules; H, Back: TPJHeard; Dec: TAIApprovalDecision; Line: string; C: TPJChatPanel; D: TPJDocPanel; I: Integer; Why: string; Op: TAIFeasibilityOpinion; R: TAIReference;

  procedure Card(const What: string);
  var I, J: Integer; X: TAIChatItem;
  begin
    C.Rebuild; I := C.View.IndexOfId(What); Check(I >= 0, LangName + ' cartao ' + What);
    if I < 0 then Exit;
    X := C.View.Item(I);
    CheckText(What, X.Title); CheckText(What, X.Text); CheckText(What, X.Detail);
    for J := 0 to High(X.Buttons) do CheckText(What, X.Buttons[J]);
  end;
  procedure Sheet(const What: string);
  var I: Integer;
  begin
    F.RefreshAll; Pump;
    for I := 0 to D.View.PieceCount - 1 do CheckText('folha ' + What, D.View.PieceText(I));
    CheckText('folha ' + What, D.View.TalkText); CheckText('folha ' + What, D.View.OriginText);
    CheckText('coluna ' + What, D.Side.StateText); CheckText('coluna ' + What, D.Side.BodyText); CheckText('coluna ' + What, D.Side.NoteText);
    CheckText('coluna ' + What, D.Side.ChecksText); CheckText('coluna ' + What, D.Side.HistoryText); CheckText('coluna ' + What, D.Side.ApprovalText);
    CheckText('fase', F.StepBar.Step(1).Hint); CheckText('fase', F.StepBar.Step(3).Hint); CheckText('bloqueio', F.Doc.DecisionLock);
    ScanControl('documento ' + What, F);
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then Shot(LangName + '_documento_' + What);
  end;
  procedure Press(const What: string; N: Integer);
  begin
    C.Rebuild; Check(C.View.IndexOfId(What) >= 0, LangName + ' apertar ' + What);
    if C.View.IndexOfId(What) >= 0 then C.View.PressButton(C.View.IndexOfId(What), N);
    Pump;
  end;
  procedure Say(const S: string);
  begin C.Input.Text := S; C.Send; Pump; end;
  procedure Accept;
  begin
    Op := Default(TAIFeasibilityOpinion); Op.Verdict := afvViable; Op.Reasons := '~'; Op.Limits := '~'; Op.AssessedBy := '~'; Op.AcceptedBy := '~';
    F.Doc.AddFeasibility(Op, Why);
  end;

begin
  F.NewProject(pmAssisted); F.ShowChat; C := F.Chat; D := F.DocPanel; F.Doc.Name := '~'; F.Doc.Author := '~';
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, '~', '', '~', -1, Now, Why);
  F.Doc.Survey.SetItem('load', assEstimated, '~', '~', '', -1, Now, Why); F.Doc.Survey.SetItem('power', assNotApplicable, '', '~', '~', -1, Now, Why);
  F.Doc.Survey.AddRequirement('~', '', 'sizes', Now); F.Doc.Survey.AddRequirement('~', '~', 'load', Now);
  R := AIReference(arkIdea, arfPerson, '~'); F.Doc.Refs.Add(R, Now, Why); F.Doc.Refs.Decide('RF-01', arsConfirmed, '', Now, Why);
  R := AIReference(arkIdea, arfPerson, '~'); F.Doc.Refs.Add(R, Now, Why); F.Doc.Refs.Decide('RF-02', arsRejected, '~', Now, Why);
  Check(PJConfirmUnderstanding(F.Doc, Why), LangName + ' entendimento: ' + Why); Accept;
  Card('documentar');
  C.View.PressButton(C.View.IndexOfId('documentar'), 0); Sheet('rascunho');
  D.View.SetNote('build', PJT('Não consegui escrever o texto deste capítulo. O que está nos registros continua aqui.'), PJT('Tentar este de novo')); CheckText('aviso', D.View.NoteText('build'));
  Card('documento');
  D.Confirm; CheckText('estado', F.StatusText); Sheet('confirmada');
  F.Doc.Survey.SetItem('sizes', assAnswered, '~~', '', '~', -1, Now, Why); PJConfirmUnderstanding(F.Doc, Why); if F.Doc.FeasibilityLock <> '' then Accept;
  Sheet('desatualizada'); Card('documentar');
  D.Side.Button(daWrite).Click; D.Compare; Sheet('comparar'); D.Compare;
  F.OnDocSaveAs := @Peek.SaveAs; D.SaveWord; F.OnDocSaveAs := nil; Sheet('salvo'); DeleteFile(Peek.Saved);
  C.Quote('~'); CheckText('citar', C.Input.Text); C.Input.Text := '';
  D.ReadOnly := True; Sheet('leitura'); D.ReadOnly := False;
  { MA08: a aprovacao inteira, e a frase da resposta entendida de volta }
  D.Confirm; Card('aprovar'); Press('aprovar', 0); Card('preparar'); Press('preparar', 2); Check(C.EditingLabel <> '', LangName + ' pergunta quem'); CheckText('campo', C.EditingLabel);
  Say('~ (~@~); ~~'); Card('pedido'); Sheet('pedir');
  Press('pedido', 3);
  for I := 1 to 3 do begin Card('regras'); Press('regras', 2); Press('regras', 3); Press('regras', 4); end;
  Press('regras', 5); CheckText('campo', C.EditingLabel); Say('3'); Card('regras'); Press('regras', 1); CheckText('campo', C.EditingLabel); C.CancelEdit; Press('regras', 0);
  Rl := F.Doc.Approval.Rules; Rl.Quorum := 0; Check(PJSetApprovalRules(F.Doc, Rl, Why), LangName + ' regras: ' + Why);
  CheckText('pedido', PJRequestText(F.Doc)); Press('pedido', 4); Card('largar'); Press('largar', 1); Press('pedido', 2); Card('aguarda'); Sheet('aguardando');
  CheckText('lembrete', PJRequestText(F.Doc, True)); Press('aguarda', 5); Card('largar'); Press('largar', 1);
  Press('aguarda', 0); Card('quem'); Press('quem', 0); Card('oque');
  Press('oque', 1); CheckText('campo', C.EditingLabel); C.CancelEdit; Card('resposta'); Press('resposta', 1); CheckText('campo', C.EditingLabel); C.CancelEdit; Press('resposta', 2);
  for Dec := Low(Dec) to High(Dec) do
    for I := 0 to 2 do
    begin
      H := Default(TPJHeard); H.Kind := hkAnswer; H.Decision := Dec; H.Approver := F.Doc.Approval.Rules.Approvers[1].Id; H.Version := 2; H.At := Now - I;
      H.Through := PJT(WAYS[Ord(Dec) + I mod 2]);
      Line := PJAnswerLine(F.Doc, H, Now); CheckText('resposta', Line);
      Back := PJHear(F.Doc, Line, Now);
      Check((Back.Kind = hkAnswer) and (Back.Decision = Dec) and (Back.Approver = H.Approver) and (Back.Version = 2) and (Trunc(Back.At) = Trunc(H.At)) and (Back.Through = H.Through),
        LangName + ' frase entendida de volta: ' + Line + Format(' (%d %d %d "%s")', [Ord(Back.Kind), Ord(Back.Decision), Back.Version, Back.Through]));
    end;
  C.Input.Text := 'acho que ~~ aprovou'; C.Send; Pump; Card('certeza'); Press('certeza', 1);
  C.Input.Text := 'o Zé aprovou'; C.Send; Pump; Card('desconhecido'); Press('desconhecido', 1); Press('quem', 2);
  H.Decision := aadChanges; H.Reason := '~'; H.At := Now; Check(PJRecordAnswer(F.Doc, H, Why), LangName + ' registra: ' + Why); Card('recusa'); Sheet('recusada');
  H.Decision := aadApproved; H.Reason := ''; PJRecordAnswer(F.Doc, H, Why); H.Approver := F.Doc.Approval.Rules.Approvers[0].Id; PJRecordAnswer(F.Doc, H, Why);
  Check(F.Doc.DecisionLock = '', LangName + ' aprovada: ' + F.Doc.DecisionLock); Card('preparar'); Sheet('aprovada');
  ScanSheets;
  ScanReview;
end;

{ a conversa: saudacao, falta de IA, falas, propostas, espera, falha, so leitura; e as fases }
procedure ScanChat;
var C: TPJChatPanel; I: Integer; Side: Boolean; R: TPJAnalystReply; Why: string; Dr: TPJFeasibilityDraft; Opt: TAIDecisionOptions;
  Up: TPJSurveyUpdates; FN: string; Png: TPortableNetworkGraphic;

  procedure One(const What: string);
  var I, J: Integer; X: TAIChatItem;
  begin
    F.Chat.Rebuild; Application.ProcessMessages;
    for I := 0 to C.View.Count - 1 do
    begin
      X := C.View.Item(I);
      if X.Kind in [cikUser] then Continue;
      CheckText('conversa ' + What, X.Badge); CheckText('conversa ' + What, X.Title);
      { a linha da referencia confirmada so tem o que a pessoa escreveu }
      if Pos('✓ RF-', X.Text) <> 1 then CheckText('conversa ' + What, X.Text);
      CheckText('conversa ' + What, X.Detail); CheckText('conversa ' + What, X.Link);
      for J := 0 to High(X.Buttons) do CheckText('conversa ' + What, X.Buttons[J]);
    end;
    CheckText('conversa ' + What, C.View.NewText);
    if F.Known.Visible then for I := 0 to F.Known.List.RowCount - 1 do CheckText('o que ja sabemos', F.Known.List.RowText(I));
    ScanControl('conversa ' + What, F);
    for I := 0 to F.StepBar.Count - 1 do
    begin
      CheckText('fase', F.StepBar.Step(I).Caption); CheckText('fase', F.StepBar.Step(I).Hint);
      if F.StepBar.StepRect(I).Right > F.StepBar.Width then
        Check(False, Format('%s, fase fora da barra: %s', [LangName, F.StepBar.Step(I).Caption]));
    end;
    if SuiteCurrentLang in [slDeDE, slRuRU, slZhCN, slArSA] then Shot(LangName + '_conversa_' + What);
  end;

begin
  C := F.Chat;
  for I := 0 to F.StepBar.Count - 1 do CheckText('fase do exemplo', F.StepBar.Step(I).Hint);
  F.Doc.ObjectiveShort := ''; F.NewProject(pmAssisted);
  CheckText('novo projeto', F.StatusText);
  F.ShowChat; One('vazia');
  Check(C.View.IndexOfId('config') >= 0, LangName + ' cartao de escolher a IA');
  F.Doc.Conversation.Add(acrUser, '~', Now - 1);
  F.Doc.Conversation.Add(acrAssistant, '~?', Now);
  One('falas');
  Check(C.QuickCaption(0) <> '', LangName + ' saida para quem nao sabe');
  for I := 1 to 80 do F.Doc.Conversation.Add(acrAssistant, '~', Now);
  One('antigas');
  Check(C.View.IndexOfId('antes') >= 0, LangName + ' mensagens anteriores');
  R := Default(TPJAnalystReply); R.Message := '~'; R.HasObjective := True; R.ShortText := '~'; R.LongText := '~'; R.Scope := '~';
  SetLength(R.Doubts, 1); R.Doubts[0] := '~';
  C.ShowReply(R); One('propostas');
  C.View.PressButton(C.View.IndexOfId('objetivo'), 0);
  C.View.PressButton(C.View.IndexOfId('duvidas'), 0);
  One('usadas');
  { levantamento: anotado, corrigindo, valor sugerido, troca e o resumo }
  C.OnReply := @Peek.Reply;
  Peek.Step := 0; C.Rebuild;
  for I := 1 to 3 do
  begin
    C.Input.Text := '~'; C.Send; One('levantamento' + IntToStr(I));
    if I = 1 then
    begin
      C.ShowTopic('users'); One('assunto_aberto'); C.ShowTopic('sizes'); One('assunto');
      C.EditItem('sizes'); One('corrigir'); C.CancelEdit; end;
  end;
  Check(C.View.IndexOfId('entendimento') >= 0, LangName + ' resumo do entendimento');
  CheckText('bloqueio', F.Doc.DecisionLock);
  C.View.PressButton(C.View.IndexOfId('entendimento'), 1); One('quero_corrigir');
  C.View.PressButton(C.View.IndexOfId('entendimento'), 0); One('confirmado');
  C.OnReply := nil;
  { duvida, resposta esperando o registro, respondida; parecer nos dois sentidos }
  One('avaliar');
  Dr := Default(TPJFeasibilityDraft); Dr.Opinion.Verdict := afvUnviable; Dr.Opinion.Reasons := '~'; Dr.Opinion.Limits := '~'; Dr.Opinion.Alternatives := '~';
  C.ShowDraft(Dr); One('inviavel');
  Dr.Opinion.Verdict := afvViable; C.ShowDraft(Dr); One('viavel');
  F.Doc.AddDecision('~', '~', 'T-9999', Why); F.Doc.AddDecision('~', '~', '', Why); F.Doc.AddDecision('~', '~', '', Why);
  C.Rebuild; One('duvida');
  SetLength(Opt, 1); Opt[0].Answer := '~'; Opt[0].Effect := '~'; F.Doc.Decisions.SetOptions(F.Doc.Decisions[0].Id, Opt); One('saidas');
  C.NewDoubt(''); One('nova_duvida'); C.CancelEdit;
  C.AnswerDoubt(F.Doc.Decisions[0].Id); One('respondendo'); C.Input.Text := '~'; C.Send; One('registrar');
  CheckText('bloqueio', F.Doc.DecisionLock); CheckText('bloqueio', F.LockButton.Hint);
  { o que nao combina: com conta, suspeita, motivo, resolvida }
  F.Doc.Survey.AddRequirement('Gabinete até 300 mm', '', 'sizes', Now); F.Doc.Survey.AddRequirement('Conjunto interno de 380 mm', '', 'sizes', Now);
  F.Doc.Survey.AddRequirement('Largura de 300 mm', '', 'sizes', Now); F.Doc.Survey.AddRequirement('Largura de 2 kg', '', 'sizes', Now);
  PJCheckConflicts(F.Doc); C.Rebuild;
  Check(C.View.IndexOfId('conflito') >= 0, LangName + ' cartao do que nao combina');
  CheckText('bloqueio', F.Doc.DecisionLock); One('conflito');
  C.View.PressButton(C.View.IndexOfId('conflito'), 0); One('conflito_resolvido');
  C.View.PressButton(C.View.IndexOfId('conflito'), 1); One('conflito_motivo');
  C.Input.Text := '~'; C.Send; One('conflito_descartado');
  while F.Doc.Conflicts.FirstOpen >= 0 do PJDismissConflict(F.Doc, F.Doc.Conflicts[F.Doc.Conflicts.FirstOpen].Id, '~', Why);
  { imagens e referencias }
  FN := GetTempDir + Format('mp_i18n_%d_%d.png', [GetProcessID, GetTickCount64]);
  Png := TPortableNetworkGraphic.Create;
  try Png.SetSize(60, 40); Png.Canvas.FillRect(0, 0, 60, 40); Png.SaveToFile(FN); finally Png.Free; end;
  C.Attach(FN, '~'); One('anexada');
  C.Input.Text := '~'; C.Send; One('imagem');
  C.View.PressButton(C.View.IndexOfId('referencia'), 1); One('imagem_texto'); C.CancelEdit;
  C.View.PressButton(C.View.IndexOfId('referencia'), 0); One('imagem_guardada');
  C.Attach(FN, '~'); C.Input.Text := ''; C.Send; One('imagem_pergunta');
  C.View.PressButton(C.View.IndexOfId('referencia'), 4); One('imagem_descartada');
  C.GalleryButton.Click; One('galeria'); C.GalleryButton.Click;
  R := Default(TPJAnalystReply); R.Message := '~'; SetLength(R.Choices, 2);
  R.Choices[0].Title := '~'; R.Choices[1].Title := '~'; R.Choices[1].Detail := '~';
  PJApplyAnalystTurn(F.Doc, '~', R, Up); One('escolha');
  C.View.PressButton(C.View.IndexOfId('escolha'), 2); One('parecido'); C.CancelEdit;
  C.View.PressButton(C.View.IndexOfId('escolha'), 3); One('nenhuma');
  DeleteFile(PJRefFile(F.Doc, '', 0)); C.ForgetPictures; One('movida');
  C.View.PressButton(C.View.IndexOfId('quebrada'), 1); DeleteFile(FN);
  for Side in Boolean do
  begin
    if Side then begin F.ShowStep(1); F.ChatTab := True; F.ShowView(F.CurrentView); Pump; end;
    C.State.Failed(afNetwork, 'generativelanguage.googleapis.com', '~', 'Sua mensagem está guardada.', 120); One('falha' + IntToStr(Ord(Side)));
    C.State.Clear;
  end;
  C.ProjectOpened; One('volta');
  C.ReadOnlyReason := 'Este arquivo é só para leitura. Salve uma cópia para conversar.'; One('leitura');
  C.ReadOnlyReason := '';
  CheckText('permissao', PJT('Posso enviar esta conversa?') + PJT('Agora não') +
    Format(PJT('As mensagens, o objetivo e as dúvidas deste projeto vão para o provedor %s / %s. Nenhum arquivo será enviado.'), ['~', '~']));
  ScanDocument;
  Why := '';
  PrepareProject;
  Check(F.Doc.Count = 17, LangName + ' o exemplo voltou' + Why);
end;

{ configurar IA: cada escolha e cada estado da conta }
procedure ScanConfig;
var LLM: TAIUnifiedLLM; K: TAILLMProviderKind; D: TPJAIConfigDialog; T: QWord;
begin
  LLM := TAIUnifiedLLM.Create(nil);
  try
    for K in [llmCodex, llmAntigravity, llmDeepSeek, llmOllama] do
    begin
      LLM.ProviderKind := K; LLM.Model := ''; LLM.Endpoint := '';
      if K = llmCodex then LLM.Endpoint := '/nao/existe';
      D := TPJAIConfigDialog.CreateFor(F, LLM);
      try
        Peek.Seen := True;
        D.Show; T := GetTickCount64;
        while D.CheckingLogin and (GetTickCount64 - T < 5000) do begin Application.ProcessMessages; CheckSynchronize(5); end;
        Application.ProcessMessages;
        { nome de modelo e caminho sao dados: ficam so os textos do programa }
        D.Endpoint.Text := '';
        if D.Access = paAccount then while D.Model.Items.Count > 1 do D.Model.Items.Delete(1)
        else begin D.Model.Items.Clear; D.Model.Text := ''; end;
        ScanControl('configurar ' + AILLMProviderKindName(K), D);
        Check(D.Height <= PJPx(730), Format('%s: configurar IA cabe em 768: %d', [LangName, D.Height]));
        if SuiteCurrentLang in [slDeDE, slArSA] then Shot(LangName + '_config_' + IntToStr(Ord(K)));
      finally
        D.Free;
      end;
    end;
  finally
    LLM.Free;
  end;
  CheckText('conta', PJT('Verificando a conta...') + PJT('Conta do ChatGPT conectada. Gasta o limite do seu plano.') + PJT('O Codex está instalado, mas sem conta conectada.') +
    PJT('O Codex está com uma chave de API, que cobra por uso. Entre com a sua conta para usar o plano.') +
    PJT('Termine de entrar na página que abriu no navegador. Depois, clique em Verificar de novo.'));
end;

procedure ScanDialogs;
var U, P: Boolean;
begin
  Dialog('novo', TPJNewProjectDialog.CreateFor(F));
  Dialog('buscar', TPJFindDialog.CreateFor(F, F.Doc));
  CheckText('sobre', PJT('Sobre o MultiProject') + F.AboutText);
  Dialog('duvida', TPJDecisionDialog.CreateQuestion(F, 'T-0002'));
  Dialog('resposta', TPJDecisionDialog.CreateAnswer(F, F.Doc.Decisions[0]));
  Peek.Name := 'ia'; Peek.Seen := False;
  PJConfigureAI(F);
  Check(Peek.Seen, LangName + ' dialogo configurar IA');
  ScanConfig;
  Peek.Name := 'conselho'; Peek.Seen := False;
  PJShowAdvice(F, PJT('O que faço agora?'), '', True, True, U, P);
  Check(Peek.Seen, LangName + ' dialogo do conselho');
end;

procedure Snapshot(C: TControl; L: TStringList);
var I: Integer;
begin
  if C is TSuiteHeader then L.Add('cabecalho')
  else if C is TSuiteButton then L.Add(TSuiteButton(C).Caption)
  else if C is TStringGrid then L.Add(TStringGrid(C).Cells[0, 0])
  else if C is TCustomComboBox then L.Add(TCustomComboBox(C).Items.CommaText)
  else if C is TCustomListBox then L.Add(TCustomListBox(C).Items.CommaText)
  else if C <> F.StatusLabel then L.Add(C.Caption + '|' + C.Hint);
  if C is TWinControl then
    for I := 0 to TWinControl(C).ControlCount - 1 do Snapshot(TWinControl(C).Controls[I], L);
end;

procedure TestRoundTrip;
var A, B: TStringList; I: Integer; Diff: string;
begin
  A := TStringList.Create; B := TStringList.Create;
  try
    F.SelectTask('T-0002'); F.ShowStep(PAGE_TASK); Pump;
    F.TName.Text := 'Nome digitado e não aplicado';
    F.TNotes.Text := 'Anotação em curso';
    F.TProcess.ItemIndex := 2;
    Snapshot(F, A);
    SwitchTo(slDeDE); SwitchTo(slArSA); SwitchTo(slRuRU);
    Check(F.TName.Text = 'Nome digitado e não aplicado', 'texto digitado fica ao trocar: ' + F.TName.Text);
    Check(F.TNotes.Text = 'Anotação em curso', 'anotacao digitada fica ao trocar');
    Check((F.TProcess.ItemIndex = 2) and (F.TProcess.Text = 'фрезеровка CNC Router'), 'escolha da lista fica: ' + F.TProcess.Text);
    Check((F.CurrentStep = PAGE_TASK) and (F.SelectedTask <> nil) and (F.SelectedTask.Id = 'T-0002'), 'etapa e selecao ficam');
    Check(not F.Doc.Modified or (F.Doc.FindTask('T-0002').Name <> 'Nome digitado e não aplicado'), 'trocar nao aplica');
    SwitchTo(slPtBR);
    Snapshot(F, B);
    Diff := '';
    for I := 0 to A.Count - 1 do
      if (I >= B.Count) or (A[I] <> B[I]) then begin Diff := Diff + LineEnding + '   ' + A[I] + ' -> ' + IfThen(I < B.Count, B[I], '?'); end;
    Check((Diff = '') and (A.Count = B.Count), 'o portugues volta igual' + Diff);
  finally
    A.Free; B.Free;
  end;
end;

procedure PrepareProject;
var Op: TAIFeasibilityOpinion; Why: string; I: Integer;
begin
  F.LoadExample;
  Op := Default(TAIFeasibilityOpinion);
  Op.Verdict := afvViable; Op.Reasons := '~'; Op.AssessedBy := '~'; Op.AcceptedBy := '~';
  F.Doc.Mode := pmAssisted;
  for I := 0 to F.Doc.Survey.Count - 1 do F.Doc.Survey.SetItem(F.Doc.Survey[I].Id, assAnswered, '~', '', '~', -1, Now, Why);
  F.Doc.Survey.Confirm(Now, Why);
  F.Doc.AddFeasibility(Op, Why);
  F.Doc.AddDecision('Pergunta da pessoa', '~', 'T-0002', Why);
  F.Doc.ResolveDecision('D-0001', 'Resposta da pessoa', '~', '~', Why);
  F.RefreshAll;
  CollectUserText;
end;

var I: Integer; L, Before: TSuiteLang; T: TTimer;
begin
  Passed := 0; Failed := 0; ShotPrefix := '';
  for I := 1 to ParamCount - 1 do if ParamStr(I) = '--shot' then ShotPrefix := ParamStr(I + 1);
  Before := SuiteCurrentLang;
  SuiteSetLang(slPtBR, False);
  LangName := 'pt';
  UserText := TStringList.Create;
  PtTexts := TStringList.Create; PtTexts.Sorted := True; PtTexts.Duplicates := dupIgnore;
  PJAIConfigFile := '-';           { a IA configurada nesta maquina fica de fora }
  Application.Initialize;
  Application.OnException := @TFailFast(nil).OnException;
  Application.CreateForm(TMultiProjectForm, F);
  F.SetBounds(0, 0, PJPx(1360), PJPx(860));
  F.Show; Pump;
  for I := 0 to F.ComponentCount - 1 do if F.Components[I] is TSuiteHeader then Header := TSuiteHeader(F.Components[I]);
  Peek := TPeek.Create;
  T := TTimer.Create(nil); T.Interval := 60; T.OnTimer := @Peek.Tick;
  try
    TestWrap;
    TestSheet;
    PrepareProject;
    ScanWindow;      { em portugues valem as medidas, e os textos ficam para comparar }
    T.Enabled := True;
    ScanDialogs;
    T.Enabled := False;
    ScanChat;
    for L in ALL_LANGS do
    begin
      SwitchTo(L);
      Check(SuiteCurrentLang = L, 'idioma ' + LangName);
      TestMessages;
      Check((F.ChainList.Top < F.SuggestList.Top) and (F.SuggestList.Top - F.ChainList.Top - F.ChainList.Height >= 15),
        LangName + ' lateral: o titulo das sugestoes fica entre as duas listas');
      ScanWindow;
      T.Enabled := True;
      ScanDialogs;
      T.Enabled := False;
      ScanChat;
      Writeln('  ', LangName, ': conferido'); Flush(Output);
    end;
    SwitchTo(slPtBR);
    TestRoundTrip;
  finally
    SuiteSetLang(Before);
  end;
  T.Free; Peek.Free; UserText.Free; PtTexts.Free;
  F.Doc.Modified := False;
  if Failed = 0 then
    Writeln(Format('PASS: %d checks (tabela de %d textos em 11 idiomas, janela, dialogos, ida e volta)', [Passed, Length(Sheet)]))
  else
  begin
    Writeln(Format('FAIL: %d de %d checks', [Failed, Passed + Failed]));
    Halt(1);
  end;
end.
