unit multicad_sketchaidlg;

{ MultiCAD - a IA do esboco: a pessoa escreve o que quer desenhar, a IA escreve
  um script so de figuras 2D, e a previa mostra o resultado. Nada muda no
  esboco antes de Inserir. A IA que faz a peca em 3D e outra (multicad_agentbar). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Graphics,
  multicad_types, multicad_sketch, multicad_aiask, multicad_aiconfig;

type
  TCadSketchAsk = function(const ASystem, AUser: string): ICadAIReply of object;
  TCadSketchConfig = function: TCadAIConfig of object;
  TCadSketchConfigure = procedure of object;

  TCadSketchAIDialog = class(TForm)
  private
    FPlane: string;
    FBase, FDraft: TCadSketch;      { o esboco de hoje, e ele com as figuras novas }
    FBaseCount, FFixes, FSaid: Integer;
    FConfig: TCadSketchConfig;
    FConfigure: TCadSketchConfigure;
    FAsk: TCadSketchAsk;
    FReply: ICadAIReply;
    FSince: QWord;
    FTimer: TTimer;
    FRan: string;                   { o script que a previa mostra }
    FWho: string;                   { a espera da permissao para este servico }
    FAskText, FScript, FLog: TMemo;
    FPreview: TPaintBox;
    FStatus: TLabel;
    FGo, FRun, FSetup, FOk: TButton;
    procedure GoClick(Sender: TObject);
    procedure RunClick(Sender: TObject);
    procedure SetupClick(Sender: TObject);
    procedure OkClick(Sender: TObject);
    procedure ScriptChange(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure PaintPreview(Sender: TObject);
    function Allowed: Boolean;
    function AskText(const ASystem, AUser: string): ICadAIReply;
    procedure Send(const AError: string);
    procedure Stop;
    procedure Say(const AText: string; ABad: Boolean = False);
    function RunScript(out AError: string): Boolean;
    procedure Buttons;
  public
    { APlane: nome do plano, para mostrar. ABase: o esboco aberto, ou nil }
    constructor CreateFor(AOwner: TComponent; const APlane: string; ABase: TCadSketch;
      AConfig: TCadSketchConfig; AConfigure: TCadSketchConfigure; AAsk: TCadSketchAsk = nil);
    destructor Destroy; override;
    function Script: string;
  end;

implementation

uses Math, fpjson, multicad_log, multicad_i18n, multicad_textai, multicad_modelscript, multicad_sketchscript, multicad_profile;

const
  MAX_FIXES = 3;

constructor TCadSketchAIDialog.CreateFor(AOwner: TComponent; const APlane: string; ABase: TCadSketch;
  AConfig: TCadSketchConfig; AConfigure: TCadSketchConfigure; AAsk: TCadSketchAsk);
var Left_, Right_, Foot: TPanel;

  function Panel(AParent: TWinControl; AAlign: TAlign): TPanel;
  begin
    Result := TPanel.Create(Self); Result.Parent := AParent; Result.Align := AAlign; Result.BevelOuter := bvNone; Result.Caption := '';
  end;

  procedure Title(AParent: TWinControl; const S: string; ATop: Integer);
  var L: TLabel;
  begin
    L := TLabel.Create(Self); L.Parent := AParent; L.Top := ATop; L.Align := alTop; L.Caption := S; L.BorderSpacing.Around := 4; L.WordWrap := True;
  end;

  function Memo(AParent: TWinControl; const AName: string; AAlign: TAlign; ATop, AHeight: Integer): TMemo;
  begin
    Result := TMemo.Create(Self); Result.Name := AName; Result.Parent := AParent; Result.Top := ATop; Result.Height := AHeight; Result.Align := AAlign;
    Result.Lines.Clear; Result.ScrollBars := ssAutoVertical; Result.BorderSpacing.Around := 4;
  end;

  function Button(const AName, S: string; AAlign: TAlign; AClick: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self); Result.Name := AName; Result.Parent := Foot; Result.Caption := S; Result.Align := AAlign;
    Result.BorderSpacing.Around := 6; Result.Constraints.MinWidth := 110; Result.AutoSize := True; Result.OnClick := AClick;
    { a ordem de criacao e a da esquerda para a direita }
    if AAlign = alLeft then Result.Left := 1000 + Foot.ControlCount * 200 else Result.Left := 0;
  end;

var B: TButton;
begin
  inherited CreateNew(AOwner);
  Name := 'SketchAIDialog'; Caption := Format(CadTr('Assistente de IA do esboço: %s'), [APlane]);
  FPlane := APlane; FBase := ABase; FConfig := AConfig; FConfigure := AConfigure; FAsk := AAsk;
  if FBase <> nil then FBaseCount := FBase.EntityCount;
  Position := poOwnerFormCenter; BorderIcons := [biSystemMenu, biMaximize]; ClientWidth := 1000; ClientHeight := 660;
  Constraints.MinWidth := 760; Constraints.MinHeight := 480;

  Foot := Panel(Self, alBottom); Foot.Height := 46;
  FStatus := TLabel.Create(Self); FStatus.Name := 'SketchAIStatus'; FStatus.Parent := Self; FStatus.Align := alBottom; FStatus.Top := 0;
  FStatus.BorderSpacing.Around := 8; FStatus.WordWrap := True; FStatus.ShowAccelChar := False;
  Left_ := Panel(Self, alLeft); Left_.Width := 480; Right_ := Panel(Self, alClient);

  Title(Left_, CadTr('O que desenhar neste plano (só figuras 2D, medidas em mm)'), 0);
  FAskText := Memo(Left_, 'SketchAIAsk', alTop, 40, 180);
  Title(Left_, CadTr('Script'), 400);
  FScript := Memo(Left_, 'SketchAIScript', alClient, 500, 100);
  FScript.Font.Name := {$IFDEF WINDOWS}'Consolas'{$ELSE}'Monospace'{$ENDIF}; FScript.WordWrap := False; FScript.ScrollBars := ssAutoBoth; FScript.OnChange := @ScriptChange;
  Title(Right_, CadTr('Prévia'), 0);
  FLog := Memo(Right_, 'SketchAILog', alBottom, 500, 170); FLog.ReadOnly := True;
  FPreview := TPaintBox.Create(Self); FPreview.Name := 'SketchAIPreview'; FPreview.Parent := Right_; FPreview.Align := alClient; FPreview.BorderSpacing.Around := 4;
  FPreview.OnPaint := @PaintPreview;

  FGo := Button('SketchAIGo', CadTr('Gerar com IA'), alLeft, @GoClick);
  FRun := Button('SketchAIRun', CadTr('Executar este script'), alLeft, @RunClick);
  FSetup := Button('SketchAISetup', CadTr('Configurar IA'), alLeft, @SetupClick);
  B := Button('SketchAICancel', CadTr('Cancelar'), alRight, nil); B.Cancel := True; B.ModalResult := mrCancel;
  FOk := Button('SketchAIOK', CadTr('Inserir no esboço'), alRight, @OkClick);
  FTimer := TTimer.Create(Self); FTimer.Enabled := False; FTimer.Interval := 150; FTimer.OnTimer := @Tick;
  Say(CadTr('Escreva o que quer e clique em Gerar com IA. O esboço só muda quando você clicar em Inserir.'));
  Buttons; ActiveControl := FAskText;
end;

destructor TCadSketchAIDialog.Destroy;
begin
  FReply := nil; FDraft.Free;
  inherited Destroy;
end;

function TCadSketchAIDialog.Script: string;
begin
  Result := FScript.Text;
end;

procedure TCadSketchAIDialog.Say(const AText: string; ABad: Boolean);
begin
  FStatus.Caption := AText; if ABad then FStatus.Font.Color := $002020C0 else FStatus.Font.Color := clDefault;
end;

procedure TCadSketchAIDialog.Buttons;
var W: Boolean;
begin
  W := FReply <> nil;
  if W then FGo.Caption := CadTr('Parar') else if FWho <> '' then FGo.Caption := CadTr('Permitir e gerar') else FGo.Caption := CadTr('Gerar com IA');
  FRun.Enabled := not W and (Trim(FScript.Text) <> ''); FSetup.Enabled := not W;
  FOk.Enabled := FRun.Enabled; FAskText.ReadOnly := W; FScript.ReadOnly := W;
end;

procedure TCadSketchAIDialog.ScriptChange(Sender: TObject);
begin
  Buttons;
end;

{ a chave, e a permissao para o texto sair do computador }
function TCadSketchAIDialog.Allowed: Boolean;
var C: TCadAIConfig; P: TCadTextAIProvider; M, K, E, Who: string; Local: Boolean;
begin
  if FAsk <> nil then Exit(True);
  Result := False; C := FConfig(); CadAIPick(C, C.Script, P, M, K, E);
  if CadTextAIRequiresKey[P] and (Trim(K) = '') then
  begin Say(CadTr('Falta escolher a IA e a chave dela. Clique em Configurar IA.'), True); FWho := ''; Buttons; Exit; end;
  Who := CadAIWho(P, E, Local);
  if Local or CadAIHasConsent(Who) then Exit(True);
  if FWho = Who then begin CadAISaveConsent(Who); Exit(True); end;
  FWho := Who; Buttons;
  Say(Format(CadTr('O pedido e as figuras deste esboço serão enviados para %s. Se concorda, clique em Permitir e gerar.'), [Who]));
end;

function TCadSketchAIDialog.AskText(const ASystem, AUser: string): ICadAIReply;
var C: TCadAIConfig; P: TCadTextAIProvider; M, K, E: string;
begin
  if FAsk <> nil then Exit(FAsk(ASystem, AUser));
  C := FConfig(); CadAIPick(C, C.Script, P, M, K, E); FLog.Lines.Add(CadTextAIProviderNames[P] + ', ' + M);
  Result := CadAskAI(P, M, K, E, ASystem, AUser);
end;

procedure TCadSketchAIDialog.Send(const AError: string);
begin
  CadLog('SKETCH.AI.ASK', Format('fix=%d', [FFixes])); FSince := GetTickCount64; FSaid := -1;
  FReply := AskText(CadSketchAIInstructions, CadSketchAIRequest(FAskText.Text, FPlane, FBase, FScript.Text, AError));
  FTimer.Enabled := True; Buttons;
end;

procedure TCadSketchAIDialog.Stop;
begin
  FTimer.Enabled := False; FReply := nil; Buttons;
end;

procedure TCadSketchAIDialog.GoClick(Sender: TObject);
begin
  if FReply <> nil then begin Stop; Say(CadTr('Parado. Nada mudou no esboço.')); Exit; end;
  if Trim(FAskText.Text) = '' then begin Say(CadTr('Escreva primeiro o que desenhar.'), True); if FAskText.CanFocus then FAskText.SetFocus; Exit; end;
  if not Allowed then Exit;
  FWho := ''; FFixes := 0; FLog.Lines.Clear; FLog.Lines.Add(CadTr('Pedindo o script à IA...')); Say(CadTr('Pedindo o script à IA...')); Send('');
end;

procedure TCadSketchAIDialog.SetupClick(Sender: TObject);
begin
  FConfigure(); FWho := ''; Buttons;
end;

procedure TCadSketchAIDialog.Tick(Sender: TObject);
var R: ICadAIReply; P, Note, Err: string; N: Integer;
begin
  if FReply = nil then begin FTimer.Enabled := False; Exit; end;
  if not FReply.Ready then
  begin
    N := (GetTickCount64 - FSince) div 1000;
    if (N > 0) and (N <> FSaid) then begin FSaid := N; Say(Format(CadTr('Esperando a resposta há %d s.'), [N])); end;
    Exit;
  end;
  R := FReply; Stop;
  if R.Error <> '' then
  begin CadLog('SKETCH.AI.ERROR', R.Error); FLog.Lines.Add(R.Error); Say(CadTr('A IA não respondeu:') + ' ' + R.Error, True); Exit; end;
  if not CadSketchAIAnswer(R.Answer, P, Note) then
  begin
    { sem programa: e uma pergunta }
    FLog.Lines.Add(Note); Say(CadTr('A IA precisa de mais informação. Complete o pedido e gere de novo:') + ' ' + Copy(Note, 1, 300), True); Exit;
  end;
  FScript.Text := P; FLog.Lines.Add(CadTr('Script recebido. Desenhando...'));
  if RunScript(Err) then Exit;
  Inc(FFixes);
  if FFixes > MAX_FIXES then begin Say(CadTr('A IA não conseguiu corrigir o script. Mude o pedido ou o script e tente de novo.') + ' ' + Err, True); Exit; end;
  FLog.Lines.Add(Format(CadTr('Pedindo a correção à IA (%d de %d)...'), [FFixes, MAX_FIXES])); Send(Err);
end;

{ desenha numa copia; o esboco aberto nao e tocado }
function TCadSketchAIDialog.RunScript(out AError: string): Boolean;
var D: TCadSketch; R: TCadScriptResult; Ids: TCadIdArray; P: TCadProfileResult; S: string; J: TJSONObject;
begin
  AError := ''; FRan := ''; D := TCadSketch.Create;
  try
    if FBase <> nil then
    begin J := TJSONObject.Create; try FBase.SaveParams(J); D.LoadParams(J); finally J.Free; end; end;
    R := CadRunSketchScript(FScript.Text, D, FLog.Lines, Ids); Result := R.Ok;
    if Result then
    begin
      FreeAndNil(FDraft); FDraft := D; D := nil; FRan := FScript.Text;
      P := CadSketchProfiles(FDraft);
      S := Format(CadTr('Pronto: %d figuras novas.'), [Length(Ids)]);
      if P.Ok then S := S + ' ' + Format(CadTr('Contornos fechados: %d.'), [Length(P.Loops)])
      else S := S + ' ' + CadTr('Atenção: o contorno ainda não serve para extrudar.') + ' ' + P.Message;
      FLog.Lines.Add(S); Say(S + ' ' + CadTr('Confira a prévia e clique em Inserir no esboço.'), not P.Ok);
    end
    else
    begin
      FreeAndNil(FDraft); AError := R.Error; if R.Line > 0 then AError := Format(CadTr('linha %d, coluna %d: %s'), [R.Line, R.Col, R.Error]);
      FLog.Lines.Add(CadTr('Erro no script:') + ' ' + AError); Say(CadTr('Erro no script:') + ' ' + AError, True);
      CadLog('SKETCH.AI.SCRIPT', AError);
    end;
  finally D.Free; end;
  FPreview.Invalidate; Buttons;
end;

procedure TCadSketchAIDialog.RunClick(Sender: TObject);
var E: string;
begin
  FLog.Lines.Clear; RunScript(E);
end;

procedure TCadSketchAIDialog.OkClick(Sender: TObject);
var E: string;
begin
  { o script foi mudado depois da previa: vale o que esta escrito }
  if (FRan <> FScript.Text) and not RunScript(E) then Exit;
  ModalResult := mrOK;
end;

procedure TCadSketchAIDialog.PaintPreview(Sender: TObject);
var C: TCanvas; S: TCadSketch; I: Integer; X0, Y0, X1, Y1, K: Double; E: TSketchEntity;

  procedure Grow(X, Y: Double);
  begin X0 := Min(X0, X); X1 := Max(X1, X); Y0 := Min(Y0, Y); Y1 := Max(Y1, Y); end;

  function At(X, Y: Double): TPoint;
  begin
    Result.X := Round(FPreview.Width / 2 + (X - (X0 + X1) / 2) * K); Result.Y := Round(FPreview.Height / 2 - (Y - (Y0 + Y1) / 2) * K);
  end;

  procedure Curve(const O: TCadVec2; R, A, Sweep: Double);
  var J, N: Integer; T: Double;
  begin
    N := Max(8, Ceil(Sweep / (Pi / 48))); C.MoveTo(At(O.X + R * Cos(A), O.Y + R * Sin(A)));
    for J := 1 to N do begin T := A + Sweep * J / N; C.LineTo(At(O.X + R * Cos(T), O.Y + R * Sin(T))); end;
  end;

  procedure Around(const Q: TSketchEntity);
  begin
    case Q.Kind of
      seLine: begin Grow(Q.P1.X, Q.P1.Y); Grow(Q.P2.X, Q.P2.Y); end;
      seCircle, seArc: begin Grow(Q.P1.X - Q.Radius, Q.P1.Y - Q.Radius); Grow(Q.P1.X + Q.Radius, Q.P1.Y + Q.Radius); end;
    else Grow(Q.P1.X, Q.P1.Y); end;
  end;

var A, B: Double; P: TPoint;
begin
  C := FPreview.Canvas; C.Brush.Color := clWhite; C.Pen.Color := $00D8D0C8; C.Rectangle(0, 0, FPreview.Width, FPreview.Height);
  if FDraft <> nil then S := FDraft else S := FBase;
  X0 := 0; X1 := 0; Y0 := 0; Y1 := 0;
  if S <> nil then for I := 0 to S.EntityCount - 1 do Around(S.Entity(I));
  if X1 - X0 < 1E-6 then begin X0 := X0 - 10; X1 := X1 + 10; end; if Y1 - Y0 < 1E-6 then begin Y0 := Y0 - 10; Y1 := Y1 + 10; end;
  K := Min((FPreview.Width - 30) / (X1 - X0), (FPreview.Height - 30) / (Y1 - Y0)); if K <= 0 then Exit;
  { a origem }
  P := At(0, 0); C.Pen.Color := $005050E0; C.MoveTo(P.X - 8, P.Y); C.LineTo(P.X + 9, P.Y); C.MoveTo(P.X, P.Y - 8); C.LineTo(P.X, P.Y + 9);
  if S = nil then Exit;
  for I := 0 to S.EntityCount - 1 do
  begin
    E := S.Entity(I); C.Brush.Style := bsClear;
    if I < FBaseCount then C.Pen.Color := $00909090 else C.Pen.Color := $00D05A20;
    if E.Construction or E.Centerline then begin C.Pen.Style := psDash; C.Pen.Width := 1; end else begin C.Pen.Style := psSolid; C.Pen.Width := 2; end;
    case E.Kind of
      seLine: begin C.MoveTo(At(E.P1.X, E.P1.Y)); C.LineTo(At(E.P2.X, E.P2.Y)); end;
      seCircle: Curve(E.P1, E.Radius, 0, 2 * Pi);
      seArc:
        begin
          A := ArcTan2(E.P2.Y - E.P1.Y, E.P2.X - E.P1.X); B := ArcTan2(E.P3.Y - E.P1.Y, E.P3.X - E.P1.X); if B <= A then B := B + 2 * Pi;
          Curve(E.P1, E.Radius, A, B - A);
        end;
    else begin P := At(E.P1.X, E.P1.Y); C.Ellipse(P.X - 3, P.Y - 3, P.X + 4, P.Y + 4); end;
    end;
  end;
  C.Pen.Style := psSolid; C.Pen.Width := 1; C.Brush.Style := bsSolid;
end;

end.
