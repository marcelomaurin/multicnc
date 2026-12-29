program test_sketch_pen_ui;

{ A caneta do esboco na janela de verdade. A mesa digitalizadora generica chega
  ao Windows como mouse: apertar, arrastar e soltar o botao esquerdo.
  Uso: test_sketch_pen_ui [pasta_das_capturas] }

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Math, Forms, Controls, Graphics, multicad_types, multicad_document, multicad_sketch, multicad_sketchtools, multicad_profile,
  multicad_refgeom, multicad_camera, multicad_view3d, multicad_i18n, multisuite_i18n, multicad_main, multisuite_controls;

type
  TPenView = class(TCadView3D)
    procedure Pen(AKind, X, Y: Integer; ATwice: Boolean = False);
  end;
  TGuard = class procedure Oops(Sender: TObject; E: Exception); end;

var
  Passed, Failed, N, Undo: Integer; Main: TMainForm; View: TPenView; Shots, Err: string; Fr: TCadFrame; Guard: TGuard; P: TCadProfileResult; LX, LY: Double;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then begin Inc(Passed); WriteLn('PASS: ', What); end else begin Inc(Failed); WriteLn('FALHOU: ', What); end;
end;

procedure TGuard.Oops(Sender: TObject; E: Exception);
begin WriteLn('FALHOU: ', E.Message); Halt(1); end;

{ 0 aperta, 1 arrasta, 2 solta, 3 passa sem apertar }
procedure TPenView.Pen(AKind, X, Y: Integer; ATwice: Boolean);
begin
  case AKind of
    0: begin MouseMove([], X, Y); if ATwice then MouseDown(mbLeft, [ssLeft, ssDouble], X, Y) else MouseDown(mbLeft, [ssLeft], X, Y); end;
    1: MouseMove([ssLeft], X, Y);
    2: MouseUp(mbLeft, [], X, Y);
    3: MouseMove([], X, Y);
  end;
end;

procedure Pump;
begin Application.ProcessMessages; Sleep(15); Main.View3D.Repaint; Application.ProcessMessages; end;

procedure Shot(const AName: string);
var B: TBitmap; G: TPortableNetworkGraphic;
begin
  if Shots = '' then Exit;
  Pump; B := Main.GetFormImage; G := TPortableNetworkGraphic.Create;
  try G.Assign(B); G.SaveToFile(IncludeTrailingPathDelimiter(Shots) + AName + '.png'); finally G.Free; B.Free; end;
end;

function At(X, Y: Double): TPoint;
var Q: TCadScreenPt;
begin Q := View.Camera.Project(FrameToWorld(Fr, V2(X, Y))); Result := Point(Round(Q.X), Round(Q.Y)); end;

procedure Put(AKind: Integer; X, Y: Double; ATwice: Boolean = False);
var Q: TPoint;
begin LX := X; LY := Y; Q := At(X, Y); View.Pen(AKind, Q.X, Q.Y, ATwice); Application.ProcessMessages; end;

{ arrasta ate la, com a mao tremendo }
procedure Go(X, Y: Double);
var I: Integer; X0, Y0: Double;
begin X0 := LX; Y0 := LY; for I := 1 to 30 do Put(1, X0 + (X - X0) * I / 30 + 0.5 * Sin(I * 0.7 + X), Y0 + (Y - Y0) * I / 30 + 0.5 * Cos(I * 0.9 + Y)); LX := X; LY := Y; end;

function Tool(const ACaption: string): TSuiteButton;
var I: Integer;
begin
  Result := nil; for I := 0 to Main.CommandRibbon.ControlCount - 1 do
    if (Main.CommandRibbon.Controls[I] is TSuiteButton) and Main.CommandRibbon.Controls[I].Visible and (TSuiteButton(Main.CommandRibbon.Controls[I]).Caption = ACaption) then Result := TSuiteButton(Main.CommandRibbon.Controls[I]);
end;

function S: TCadSketch; begin Result := Main.SketchEditor.Sketch; end;

begin
  Shots := ParamStr(1); if Shots <> '' then ForceDirectories(Shots); CadSetLang(slPtBR); Guard := TGuard.Create;
  Application.Initialize; Application.CreateForm(TMainForm, Main); Main.SetBounds(0, 0, 1500, 940); Main.Show; Application.OnException := @Guard.Oops;
  N := Main.Document.AddSketch('plane:' + IntToStr(MCAD_ID_FRONTAL)).Id; Main.RefreshModel; Main.EditSketchById(N); Pump;
  View := TPenView(Main.View3D); if not Main.Rebuilder.SketchFrame(S, Fr, Err) then Halt(1);
  Check((Tool('Caneta') <> nil) and Tool('Caneta').Enabled, 'botão Caneta na aba Esboço'); Tool('Caneta').Click; Pump; Check(Main.SketchEditor.Session.Tool = tkPen, 'caneta escolhida');
  Put(3, 10, 10); Check(S.EntityCount = 0, 'passar sem encostar não desenha'); Put(0, 10, 10); Put(2, 10, 10); Check(S.EntityCount = 0, 'um toque não desenha');

  Main.MarkModified; Put(0, -40, -20); Go(40, -21); Go(41, 20); Go(-40, 21); Check(S.EntityCount = 0, 'enquanto desenha, só a tinta'); Shot('caneta_traco'); Go(-40.5, -18); Put(2, -40.5, -18); Pump;
  Check(S.EntityCount = 4, Format('soltou: o traço vira retângulo (%d figuras)', [S.EntityCount])); P := CadSketchProfiles(S); Check(P.Ok, 'fechado ' + P.Message);
  { em seguida, como duplo clique, um redondo dentro }
  Put(0, 8, 0, True); for N := 0 to 40 do Put(1, 8.4 * Cos(N * Pi / 19.5), 8 * Sin(N * Pi / 19.5)); Put(2, LX, LY); Pump;
  Check((S.EntityCount = 5) and (S.Entity(4).Kind = seCircle), 'traço rápido em seguida vira círculo'); Shot('caneta_figuras');
  Put(0, -20, 0); Go(-10, 5); Main.SketchEditor.Escape; Put(2, -10, 5); Pump; Check((S.EntityCount = 5) and (Main.SketchEditor.Session.Tool = tkPen), 'Esc no meio larga o traço e a caneta continua');
  Put(0, -30, 0); Go(-20, 8); Put(3, -20, 8); Pump; Check(S.EntityCount = 6, Format('caneta que saiu da mesa termina o traço (%d) %s tol %.2f', [S.EntityCount, Main.SketchEditor.Session.LastMessage, Main.SketchEditor.Session.PickTol])); Main.DoUndo; Pump; Check(S.EntityCount = 5, 'Ctrl+Z tira só o último traço');
  { as medidas, depois }
  Undo := S.Entity(0).Id; N := S.Entity(4).Id; Main.SketchEditor.Session.AddSmartDimension(PickItem(Undo, 0), PickItem(0, 0), False, '90'); Main.SketchEditor.Session.AddSmartDimension(PickItem(S.Entity(1).Id, 0), PickItem(0, 0), False, '50');
  Main.SketchEditor.Session.AddSmartDimension(PickItem(N, 0), PickItem(0, 0), False, '20'); Main.SketchEditor.Session.Solve; Main.SketchEditor.View3DChanged; Shot('caneta_medidas');
  P := CadSketchProfiles(S); Check(P.Ok and (Abs(P.Regions[0].Area - (4500 - Pi * 100)) < 0.5), 'com as cotas, 90 x 50 e furo de 20 exatos');
  N := S.Id; Main.ExitSketchMode; Main.Document.AddExtrude(N, 10); Main.RefreshModel; Main.View3D.FitAll; Check((Main.Rebuilder.BodyCount = 1) and (Abs(Main.Rebuilder.TotalVolume - 10 * (4500 - Pi * 100)) < 10), 'e vira sólido'); Shot('caneta_solido');
  Application.OnException := nil; Main.Document.Modified := False;
  WriteLn(Passed, ' passaram, ', Failed, ' falharam'); Halt(Ord(Failed > 0));
end.
