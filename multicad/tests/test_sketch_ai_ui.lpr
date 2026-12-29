program test_sketch_ai_ui;

{ A IA do esboco na janela de verdade, com uma IA de mentira: botao direito num
  plano e botao Assistente de IA. Uso: test_sketch_ai_ui [pasta_das_capturas] }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, Menus, LMessages, LCLType, ComCtrls, multicad_types, multicad_document, multicad_feature,
  multicad_refgeom, multicad_sketch, multicad_sketchtools, multicad_profile, multicad_i18n, multicad_aiask, multicad_sketchaidlg, multicad_main, multisuite_controls, multisuite_i18n;

type
  TReply = class(TInterfacedObject, ICadAIReply)
    FAnswer: string;
    function Ready: Boolean; function Answer: string; function Error: string;
  end;
  TDriver = class
    Mode, Calls: Integer; System_, Said: string; Answers: array of string; Hold: Boolean;
    function Ask(const ASystem, AUser: string): ICadAIReply;
    procedure Modal(Sender: TObject);
    procedure Drive(Data: PtrInt);
    procedure Oops(Sender: TObject; E: Exception);
  end;

var
  Passed, Failed: Integer; Main: TMainForm; D: TDriver; S: TCadSketch; Pl: TCadPlane; P: TCadProfileResult; Shots, Before: string; N: Integer;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
end;

function TReply.Ready: Boolean; begin Result := not D.Hold; end;
function TReply.Answer: string; begin Result := FAnswer; end;
function TReply.Error: string; begin if FAnswer = '' then Result := 'HTTP 503: servidor ocupado' else Result := ''; end;

function TDriver.Ask(const ASystem, AUser: string): ICadAIReply;
var R: TReply;
begin
  R := TReply.Create; if Calls <= High(Answers) then R.FAnswer := Answers[Calls]; Inc(Calls); System_ := ASystem; Said := AUser; Result := R;
end;

procedure TDriver.Oops(Sender: TObject; E: Exception);
begin WriteLn('FALHOU: ', E.Message); Halt(1); end;

procedure TDriver.Modal(Sender: TObject);
begin Application.QueueAsyncCall(@Drive, 0); end;

procedure Shot(F: TForm; const AName: string);
var B: TBitmap; G: TPortableNetworkGraphic;
begin
  if Shots = '' then Exit;
  Application.ProcessMessages; B := F.GetFormImage; G := TPortableNetworkGraphic.Create;
  try G.Assign(B); G.SaveToFile(IncludeTrailingPathDelimiter(Shots) + AName + '.png'); finally G.Free; B.Free; end;
end;

procedure TDriver.Drive(Data: PtrInt);
var F: TCadSketchAIDialog; I: Integer;

  function B(const AName: string): TButton; begin Result := TButton(F.FindComponent('SketchAI' + AName)); end;
  function M(const AName: string): TMemo; begin Result := TMemo(F.FindComponent('SketchAI' + AName)); end;
  function Status: string; begin Result := TLabel(F.FindComponent('SketchAIStatus')).Caption; end;
  procedure Wait; var T: QWord; begin T := GetTickCount64; repeat Application.ProcessMessages; Sleep(5); until (B('Go').Caption <> 'Parar') or (GetTickCount64 - T > 8000); end;

begin
  F := nil; for I := 0 to Screen.FormCount - 1 do if Screen.Forms[I] is TCadSketchAIDialog then F := TCadSketchAIDialog(Screen.Forms[I]);
  if F = nil then begin Check(False, 'a janela da IA abriu'); Halt(1); end;
  Calls := 0;
  case Mode of
    1: { plano: o primeiro script vem errado e a IA corrige }
      begin
        Check(Pos('Plano Frontal', F.Caption) > 0, 'a janela diz o plano: ' + F.Caption);
        B('Go').Click; Check((Calls = 0) and (Pos('primeiro', Status) > 0), 'sem pedido não chama a IA'); Check(not B('OK').Enabled, 'sem script não insere');
        M('Ask').Text := 'chapa 80 x 50 com quatro furos de 5'; Answers := ['```pascal'#10'begin'#10'  Retangulo(0, 0, 80, 50);'#10'  Extrudar(10);'#10'end.'#10'```',
          '```pascal'#10'const'#10'  L = 80; { largura }'#10'  A = 50; { altura }'#10'  F = 5; { furos }'#10'  B = 8; { distância da borda }'#10'var'#10'  I, J: Integer;'#10'begin'#10'  Retangulo(0, 0, L, A);'#10'  for I := 0 to 1 do'#10'    for J := 0 to 1 do'#10'      Circulo((2*I - 1) * (L/2 - B), (2*J - 1) * (A/2 - B), F);'#10'  Rasgo(-12, 0, 12, 0, 10);'#10'end.'#10'```'];
        Hold := True; B('Go').Click; Check((B('Go').Caption = 'Parar') and not B('OK').Enabled, 'enquanto espera, dá para parar'); Hold := False; Wait;
        Check((Calls = 2) and (Pos('Extrudar não existe', Said) > 0) and (Pos('Plano Frontal', Said) > 0), 'o script com sólido volta para a IA corrigir');
        Check((Pos('Rasgo(-12', M('Script').Text) > 0) and B('OK').Enabled and (Pos('Contornos fechados: 6', Status) > 0), 'o script aparece, com a prévia: ' + Status);
        Check(Main.Document.ToJSON = Before, 'nada mudou na peça antes de inserir'); Shot(F, 'ia_esboco_janela'); B('OK').Click;
      end;
    2: { esboco aberto: pergunta, depois figura nova, e script mudado a mao }
      begin
        Check(Pos('Plano Frontal', F.Caption) > 0, 'esboço aberto: mesma janela'); M('Ask').Text := 'mais um furo'; Answers := ['Qual é o diâmetro do furo?']; B('Go').Click; Wait;
        Check((Pos('Qual é o diâmetro', Status) > 0) and not B('OK').Enabled, 'a pergunta da IA aparece'); Check(Pos('círculo de diâmetro 5', Said) > 0, 'a IA recebe as figuras que já existem');
        Calls := 0; Answers := []; B('Go').Click; Wait; Check(Pos('503', Status) > 0, 'falha da IA aparece: ' + Status);
        Calls := 0; Answers := ['```pascal'#10'begin Circulo(0, 18, 6); end.'#10'```']; B('Go').Click; Wait; M('Script').Text := 'begin Circulo(0, 18, 4) end.'; Shot(F, 'ia_esboco_aberto'); B('OK').Click;
        Check(F.ModalResult = mrOK, 'o script mudado à mão é conferido e entra');
      end;
    3: B('Cancel').Click;
    4: begin Check(Pos('Meu plano', F.Caption) > 0, 'plano criado pela pessoa: ' + F.Caption); M('Script').Text := 'begin Circulo(0, 0, 30); end.'; B('Run').Click; Check((Calls = 0) and B('OK').Enabled, 'dá para rodar um script sem IA'); B('OK').Click; end;
  end;
end;

procedure Pump;
begin Application.ProcessMessages; Sleep(20); Application.ProcessMessages; end;

procedure Pick(const AName: string);
var I: Integer;
begin
  for I := 0 to Main.FeatureTree.Items.Count - 1 do if Main.FeatureTree.Items[I].Text = AName then begin Main.FeatureTree.Selected := Main.FeatureTree.Items[I]; Exit; end;
  Check(False, 'na árvore: ' + AName);
end;

{ botao direito, Editar esboço com IA }
procedure Menu(const ACaption: string);
var M: TPopupMenu; I: Integer;
begin
  M := Main.FeatureTree.PopupMenu; M.OnPopup(M);
  for I := 0 to M.Items.Count - 1 do if M.Items[I].Caption = ACaption then begin Check(M.Items[I].Enabled, 'menu: ' + ACaption); M.Items[I].Click; Pump; Exit; end;
  Check(False, 'menu sem ' + ACaption);
end;

function Tool(const ACaption: string): TSuiteButton;
var I: Integer;
begin
  Result := nil; for I := 0 to Main.CommandRibbon.ControlCount - 1 do
    if (Main.CommandRibbon.Controls[I] is TSuiteButton) and Main.CommandRibbon.Controls[I].Visible and (TSuiteButton(Main.CommandRibbon.Controls[I]).Caption = ACaption) then Result := TSuiteButton(Main.CommandRibbon.Controls[I]);
end;

begin
  Shots := ParamStr(1); if Shots <> '' then ForceDirectories(Shots); CadSetLang(slPtBR);
  D := TDriver.Create; Application.Initialize; Application.CreateForm(TMainForm, Main); Main.SetBounds(0, 0, 1500, 940); Main.Show; Pump;
  Application.OnException := @D.Oops; Application.OnModalBegin := @D.Modal; Main.SketchAsk := @D.Ask;
  Before := Main.Document.ToJSON; N := Main.Document.Count; Pick('Plano Frontal');
  D.Mode := 3; Menu('Editar esboço com IA'); Check((Main.Document.ToJSON = Before) and (Main.SketchEditor = nil), 'Cancelar não cria esboço');
  Pick('Plano Frontal'); D.Mode := 1; Menu('Editar esboço com IA');
  Check((Main.SketchEditor <> nil) and (Main.Document.Count = N + 1), 'inserir cria um esboço e o deixa aberto'); if Main.SketchEditor = nil then Halt(1);
  S := Main.SketchEditor.Sketch; Check(S.PlaneRef = 'plane:' + IntToStr(MCAD_ID_FRONTAL), 'no plano clicado: ' + S.PlaneRef);
  P := CadSketchProfiles(S); Check(P.Ok and (Length(P.Regions) = 1) and (Length(P.Regions[0].Holes) = 5), 'as figuras estão lá'); Check(Main.Rebuilder.BodyCount = 0, 'nenhum sólido foi criado');
  Pump; Shot(Main, 'ia_esboco_inserido');
  N := S.EntityCount; Check((Tool('Assistente de IA') <> nil) and Tool('Assistente de IA').Enabled, 'botão Assistente de IA na aba Esboço');
  D.Mode := 2; Tool('Assistente de IA').Click; Pump; Check(Main.SketchEditor.Sketch.EntityCount = N + 1, 'o assistente acrescenta ao esboço aberto');
  Main.DoUndo; Pump; Check(Main.SketchEditor.Sketch.EntityCount = N, 'um Ctrl+Z tira o que a IA pôs');
  Main.ExitSketchMode; Pump; Check((Tool('Assistente de IA') = nil) or not Tool('Assistente de IA').Enabled, 'sem esboço aberto o botão não age');
  Pl := Main.Document.AddPlane(ptOffset, ['plane:' + IntToStr(MCAD_ID_SUPERIOR)], 25); Pl.Name := 'Meu plano'; Main.RefreshModel; Pump; Pick('Meu plano');
  D.Mode := 4; Menu('Editar esboço com IA'); Check((Main.SketchEditor <> nil) and (Main.SketchEditor.Sketch.PlaneRef = 'plane:' + IntToStr(Pl.Id)), 'esboço no plano criado pela pessoa');
  N := Main.SketchEditor.Sketch.Id; Main.ExitSketchMode; Main.Document.AddExtrude(N, 5); Main.RefreshModel; Check(Main.Rebuilder.BodyCount = 1, 'e o esboço vira sólido depois, pela pessoa');
  Pick(Main.Document.FindById(N).Name); D.Mode := 3; Menu('Editar esboço com IA'); Check(Main.SketchEditor = nil, 'num esboço pronto, cancelar não mexe');
  Pick('Origem'); Main.FeatureTree.PopupMenu.OnPopup(nil); Check(not Main.FeatureTree.PopupMenu.Items[2].Enabled and not Main.FeatureTree.PopupMenu.Items[1].Enabled and (Main.FeatureTree.PopupMenu.Items[4].Caption = 'Suprimir') and (Main.FeatureTree.PopupMenu.Items[13].Caption = 'Novo esboço neste plano'), 'os outros itens do menu continuam no lugar');
  Application.OnException := nil; Application.OnModalBegin := nil; Main.Document.Modified := False;
  WriteLn(Passed, ' passaram, ', Failed, ' falharam'); Halt(Ord(Failed > 0));
end.
