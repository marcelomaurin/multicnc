unit multicnc_resin_export;

{ MultiCNC - converte o pacote de camadas do MultiSlicer (ZIP: run.gcode +
  1.png..N.png + preview.png) no arquivo nativo da impressora de resina, sem
  passar pelo software do fabricante.

  Formatos:
  - Creality HALOT: .cxdlpv4 (multisuite_cxdlp, porte do gravador MIT do ResinDeck).

  A conferencia do pacote contra a impressora (CheckResinJob) vem antes: aqui
  so se converte um pacote ja conferido. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, zipper, FPImage, FPReadPNG,
  multisuite_resin_catalog, multisuite_cxdlp, multicnc_resin_job;

type
  TResinExportProgress = procedure(const Done, Total: Int64; const Stage: string) of object;

{ True quando o MultiCNC sabe gravar o formato nativo deste modelo }
function ResinCanExport(const M: TResinModel): Boolean;
{ extensao do arquivo gravado (sem ponto) }
function ResinExportExt(const M: TResinModel): string;
{ nome sugerido: mesmo nome do pacote com a extensao nativa }
function ResinExportFileName(const Job: TResinJob; const M: TResinModel): string;
{ converte; devolve uma frase para o log. Levanta Exception com a causa. }
function ExportResinJob(const Job: TResinJob; const M: TResinModel; const DestFile: string;
  Progress: TResinExportProgress = nil): string;

implementation

type
  { acesso direto aos bytes da imagem cinza (FData e protegido) }
  TGrayImage = class(TFPCompactImgGray8Bit)
  public
    function Pixels: PByte;
  end;

  TLayerCollector = class
  public
    ResX, ResY, Total, Done: Integer;
    Layers: array of TBytes;
    Preview: TCxdlpRgb;
    Progress: TResinExportProgress;
    Error: string;
    procedure CreateStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure DoneStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
  end;

function TGrayImage.Pixels: PByte;
begin
  Result := FData;
end;

function ResinCanExport(const M: TResinModel): Boolean;
begin
  Result := SameText(M.NativeFormat, 'cxdlp');
end;

function ResinExportExt(const M: TResinModel): string;
begin
  if SameText(M.NativeFormat, 'cxdlp') then Result := 'cxdlpv4'
  else Result := LowerCase(M.NativeFormat);
end;

function ResinExportFileName(const Job: TResinJob; const M: TResinModel): string;
begin
  Result := ChangeFileExt(Job.FileName, '.' + ResinExportExt(M));
end;

function LoadPng(AStream: TStream): TFPMemoryImage;
var R: TFPReaderPNG;
begin
  Result := TFPMemoryImage.Create(0, 0);
  R := TFPReaderPNG.Create;
  try
    AStream.Position := 0;
    try
      Result.LoadFromStream(AStream, R);
    except
      Result.Free;
      raise;
    end;
  finally
    R.Free;
  end;
end;

procedure TLayerCollector.CreateStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := TMemoryStream.Create;
end;

procedure TLayerCollector.DoneStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
var
  Name: string; Index, X, Y: Integer; Img: TFPMemoryImage; G: TGrayImage; R: TFPReaderPNG; C: TFPColor;
begin
  try
    if Error <> '' then Exit;
    Name := LowerCase(AItem.ArchiveFileName);
    if ExtractFileExt(Name) <> '.png' then Exit;
    if Name = 'preview.png' then
    begin
      Img := LoadPng(AStream);
      try
        Preview.Width := Img.Width; Preview.Height := Img.Height;
        SetLength(Preview.Pixels, Img.Width * Img.Height * 3);
        for Y := 0 to Img.Height - 1 do
          for X := 0 to Img.Width - 1 do
          begin
            C := Img.Colors[X, Y];
            Preview.Pixels[(Y * Img.Width + X) * 3] := C.Red shr 8;
            Preview.Pixels[(Y * Img.Width + X) * 3 + 1] := C.Green shr 8;
            Preview.Pixels[(Y * Img.Width + X) * 3 + 2] := C.Blue shr 8;
          end;
      finally
        Img.Free;
      end;
      Exit;
    end;
    Index := StrToIntDef(ChangeFileExt(Name, ''), 0);
    if (Index < 1) or (Index > Length(Layers)) then Exit;
    { camada: decodifica direto numa imagem cinza de 8 bits e codifica dos bytes,
      sem passar pixel a pixel por TFPColor (telas 8K tem 33 milhoes de pixels) }
    G := TGrayImage.Create(0, 0);
    R := TFPReaderPNG.Create;
    try
      AStream.Position := 0;
      G.LoadFromStream(AStream, R);
      if (G.Width <> ResX) or (G.Height <> ResY) then
      begin
        Error := Format('A camada %s tem %d x %d px; a tela tem %d x %d px.', [Name, G.Width, G.Height, ResX, ResY]);
        Exit;
      end;
      Layers[Index - 1] := CxdlpEncodeRle7(G.Pixels, ResX * ResY);
      Inc(Done);
      if Assigned(Progress) then Progress(Done, Total, 'Convertendo camadas');
    finally
      R.Free;
      G.Free;
    end;
  finally
    FreeAndNil(AStream);
  end;
end;

{ previa padrao quando o pacote nao traz preview.png: tela escura }
function BlankPreview: TCxdlpRgb;
var I: Integer;
begin
  Result.Width := 120; Result.Height := 120;
  SetLength(Result.Pixels, 120 * 120 * 3);
  for I := 0 to High(Result.Pixels) do Result.Pixels[I] := 24;
end;

function ExportCxdlp(const Job: TResinJob; const M: TResinModel; const DestFile: string;
  Progress: TResinExportProgress): string;
var
  U: TUnZipper; Col: TLayerCollector; F: TCxdlpFile; Data: TBytes; I: Integer; Out: TFileStream; Tmp: string;
begin
  Col := TLayerCollector.Create;
  U := TUnZipper.Create;
  try
    Col.ResX := Job.ResX; Col.ResY := Job.ResY;
    Col.Total := Job.Layers;
    Col.Progress := Progress;
    SetLength(Col.Layers, Job.Layers);
    U.FileName := Job.FileName;
    U.OnCreateStream := @Col.CreateStream;
    U.OnDoneStream := @Col.DoneStream;
    U.UnZipAllFiles;
    if Col.Error <> '' then raise Exception.Create(Col.Error);
    for I := 0 to High(Col.Layers) do
      if Col.Layers[I] = nil then
        raise Exception.CreateFmt('O pacote nao tem a imagem da camada %d.png.', [I + 1]);

    F := Default(TCxdlpFile);
    F.Printer := M.Code;                      { o HALOT BOX grava o codigo do modelo: HALOT-R6, CL-103... }
    F.ResX := Job.ResX; F.ResY := Job.ResY;
    F.BedX := M.X; F.BedY := M.Y; F.BedZ := M.Z;
    F.LayerHeight := Job.LayerHeight;
    F.BottomLayers := Job.BottomLayers;
    F.PrintTime := Job.EstimatedSeconds;
    F.AntiAlias := Max(1, Job.AntiAlias);
    F.LightPWM := EnsureRange(Job.LightPWM, 1, 255);
    F.BottomLightPWM := EnsureRange(Job.BottomLightPWM, 1, 255);
    F.Params.LiftHeight := Job.LiftHeight;
    F.Params.LiftSpeed := Job.LiftSpeed;
    F.Params.RetractSpeed := Job.RetractSpeed;
    F.Params.BottomLiftHeight := IfThen(Job.BottomLiftHeight > 0, Job.BottomLiftHeight, Job.LiftHeight);
    F.Params.BottomLiftSpeed := IfThen(Job.BottomLiftSpeed > 0, Job.BottomLiftSpeed, Job.LiftSpeed);
    F.Params.Exposure := Job.Exposure;
    F.Params.BottomExposure := Job.BottomExposure;
    F.Params.LightOff := Job.LightOff;
    F.Params.BottomLightOff := IfThen(Job.BottomLightOff > 0, Job.BottomLightOff, Job.LightOff);
    F.Params.VolumeMl := Job.VolumeML;
    F.Params.WeightG := Job.Grams;
    F.Params.Cost := Job.Price;
    if (F.Params.LiftHeight <= 0) or (F.Params.LiftSpeed <= 0) or (F.Params.RetractSpeed <= 0) then
      raise Exception.Create('O run.gcode nao informa elevacao e velocidades: fatie de novo no MultiSlicer.');
    if Col.Preview.Width = 0 then Col.Preview := BlankPreview;
    F.PreviewSmall := CxdlpScaleRgb(Col.Preview, 120, 120);
    F.PreviewLarge := CxdlpScaleRgb(Col.Preview, 300, 300);
    F.Layers := Col.Layers;
    if Assigned(Progress) then Progress(Job.Layers, Job.Layers, 'Gravando o arquivo');
    Data := CxdlpBytes(F);
  finally
    U.Free;
    Col.Free;
  end;
  { grava num temporario e troca: nunca deixa um arquivo pela metade no pendrive }
  Tmp := DestFile + '.tmp';
  Out := TFileStream.Create(Tmp, fmCreate);
  try
    Out.WriteBuffer(Data[0], Length(Data));
  finally
    Out.Free;
  end;
  if FileExists(DestFile) and not DeleteFile(DestFile) then
  begin
    DeleteFile(Tmp);
    raise Exception.Create('Nao foi possivel substituir ' + DestFile);
  end;
  if not RenameFile(Tmp, DestFile) then raise Exception.Create('Nao foi possivel gravar ' + DestFile);
  Result := Format('Arquivo %s gravado para a %s %s (%d camadas, %.1f MB).',
    [ExtractFileName(DestFile), M.Brand, M.Model, Job.Layers, Length(Data) / 1048576]);
end;

function ExportResinJob(const Job: TResinJob; const M: TResinModel; const DestFile: string;
  Progress: TResinExportProgress): string;
var Errors, Warnings: TStringList;
begin
  Errors := TStringList.Create; Warnings := TStringList.Create;
  try
    CheckResinJob(Job, M, Errors, Warnings);
    if Errors.Count > 0 then raise Exception.Create('O pacote nao confere com a impressora: ' + Errors[0]);
  finally
    Errors.Free; Warnings.Free;
  end;
  if SameText(M.NativeFormat, 'cxdlp') then Result := ExportCxdlp(Job, M, DestFile, Progress)
  else
    raise Exception.CreateFmt('O MultiCNC ainda nao grava o formato .%s (%s %s). Converta o pacote no %s ' +
      'ou no UVtools.', [M.NativeFormat, M.Brand, M.Model, M.Workflow]);
end;

end.
