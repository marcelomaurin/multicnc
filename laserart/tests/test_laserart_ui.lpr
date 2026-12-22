program test_laserart_ui;

{ Tela do LaserArt: importar uma foto, trocar o filtro e ver o resultado.
  Com um parametro, grava imagens da tela nessa pasta. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, Classes, SysUtils, Math, Controls, Graphics, StdCtrls, ComCtrls, Spin, LCLType,
  laserart_model, laserart_main;

var
  Fails, Checks: Integer;
  F: TLaserArtForm;

procedure Check(Cond: Boolean; const Msg: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    Writeln('  FALHA: ', Msg);
  end;
end;

function FindCombo(P: TWinControl; const Item: string): TComboBox;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if (P.Controls[I] is TComboBox) and (TComboBox(P.Controls[I]).Items.IndexOf(Item) >= 0) then
      Exit(TComboBox(P.Controls[I]));
    if P.Controls[I] is TWinControl then Result := FindCombo(TWinControl(P.Controls[I]), Item);
    if Result <> nil then Exit;
  end;
end;

function FindCaption(P: TWinControl; const Text: string): TControl;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to P.ControlCount - 1 do
  begin
    if P.Controls[I].Caption = Text then Exit(P.Controls[I]);
    if P.Controls[I] is TWinControl then Result := FindCaption(TWinControl(P.Controls[I]), Text);
    if Result <> nil then Exit;
  end;
end;

procedure Shot(const Name: string);
var
  B: TBitmap;
  P: TPortableNetworkGraphic;
begin
  if ParamCount = 0 then Exit;
  B := TBitmap.Create;
  P := TPortableNetworkGraphic.Create;
  try
    B.SetSize(F.ClientWidth, F.ClientHeight);
    F.PaintTo(B.Canvas, 0, 0);
    P.Assign(B);
    P.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + Name + '.png');
  finally
    P.Free;
    B.Free;
  end;
end;

var
  FN: string;
  B: TBitmap;
  X, Y, I, V: Integer;
  R: Double;
  Cb: TComboBox;
  Panel, Page: TWinControl;
  Size: TFloatSpinEdit;
  D: TLADither;
  Btn: TControl;
begin
  Application.Initialize;
  FN := GetTempDir + 'laserart_ui_foto.bmp';
  B := TBitmap.Create;
  try
    { esfera com sombra: luz, meio-tom e contorno na mesma imagem }
    B.SetSize(400, 300);
    for Y := 0 to 299 do
      for X := 0 to 399 do
      begin
        R := Hypot(X - 200, Y - 150);
        if R < 120 then V := Round(EnsureRange(250 - Hypot(X - 155, Y - 105) * 1.35, 10, 255))
        else V := 245;
        B.Canvas.Pixels[X, Y] := RGBToColor(V, V, V);
      end;
    B.SaveToFile(FN);
  finally
    B.Free;
  end;
  F := TLaserArtForm.Create(nil);
  try
    F.SetBounds(0, 0, 1280, 900);
    F.Show;
    Application.ProcessMessages;
    F.ImportFile(FN);
    Application.ProcessMessages;
    Cb := FindCombo(F, DitherName(ldStucki));
    Check(Cb <> nil, 'lista de filtros na tela');
    if Cb <> nil then
    begin
      Panel := Cb.Parent;
      Check(Panel.Visible, 'painel da imagem aparece ao importar');
      Page := Panel.Parent;
      while (Page <> nil) and not (Page is TTabSheet) do Page := Page.Parent;
      Check((Page <> nil) and (TTabSheet(Page).PageControl.ActivePage = Page), 'a aba do filtro abre ao importar');
      Check((Panel.Parent is TScrollBox) and Panel.Parent.HandleAllocated, 'aba com rolagem');
      Check(Cb.Items.Count = Ord(High(TLADither)) + 1, 'todos os filtros na lista');
      Check(Cb.Text = DitherName(ldFloyd), 'a lista mostra o filtro da imagem');
      Size := nil;
      for I := 0 to Panel.ControlCount - 1 do
      begin
        Check((Panel.Controls[I].Top + Panel.Controls[I].Height <= Panel.ClientHeight) and
          (Panel.Controls[I].Left + Panel.Controls[I].Width <= Panel.ClientWidth),
          'cabe no painel: ' + Panel.Controls[I].Caption);
        if (Size = nil) and (Panel.Controls[I] is TFloatSpinEdit) then Size := TFloatSpinEdit(Panel.Controls[I]);
      end;
      for I := 0 to Cb.Items.Count - 1 do
      begin
        D := LA_DITHER_ORDER[I];
        Cb.ItemIndex := I;
        Cb.OnChange(Cb);
        Application.ProcessMessages;
        Check(FindCaption(Panel, DitherHint(D)) <> nil, 'explica o filtro ' + DitherName(D));
        Check(Size.Enabled = (D in LA_CELL_DITHERS), 'tamanho so quando vale: ' + DitherName(D));
        Shot(Format('filtro_%d', [I]));
      end;
      Btn := FindCaption(Panel, 'Salvar imagem com filtro...');
      Check((Btn <> nil) and Assigned(TButton(Btn).OnClick), 'botao de salvar a imagem');
    end;
  finally
    F.Free;
    DeleteFile(FN);
  end;
  if Fails = 0 then
    Writeln(Format('LaserArt UI: OK (%d verificacoes)', [Checks]))
  else
  begin
    Writeln(Format('LaserArt UI: %d FALHA(S) em %d verificacoes', [Fails, Checks]));
    Halt(1);
  end;
end.
