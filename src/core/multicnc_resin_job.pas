unit multicnc_resin_job;

{ MultiCNC - trabalho de impressora de resina (MSLA).

  Impressoras de resina (Creality HALOT, Elegoo Mars/Saturn, Anycubic Photon,
  Phrozen Sonic, Prusa SL1S) nao recebem G-code linha a linha pela serial:
  leem um arquivo de camadas do pendrive (ou pela rede, no app do fabricante).
  Aqui o MultiCNC:
  - le o pacote ZIP do MultiSlicer (ou o "ZIP" do CHITUBOX): run.gcode +
    1.png..N.png + preview.png;
  - confere o pacote contra a impressora cadastrada (resolucao da tela,
    area, curso Z, altura de camada, numero de imagens, exposicao);
  - copia o arquivo para o pendrive/pasta escolhida.
  O formato nativo da Creality HALOT (.cxdlpv4) sai do proprio MultiCNC
  (multicnc_resin_export); os demais (.ctb, .goo, .pwmb...) saem do
  CHITUBOX ou do UVtools a partir do mesmo pacote. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math, StrUtils, zipper, multisuite_resin_catalog;

type
  TResinJob = record
    FileName: string;
    PrinterName, MachineCode, NativeFormat, ResinName, Generator: string;
    ResX, ResY: Integer;
    MachineX, MachineY, MachineZ: Double;
    LayerHeight: Double;
    Layers, BottomLayers, ImageCount: Integer;
    Exposure, BottomExposure, LightOff: Double;      { s }
    LiftHeight, LiftSpeed, RetractSpeed: Double;     { mm, mm/min }
    BottomLiftHeight, BottomLiftSpeed: Double;       { mm, mm/min }
    BottomLightOff: Double;                          { s }
    LightPWM, BottomLightPWM: Integer;
    Price: Double;
    EstimatedSeconds: Integer;
    VolumeML, Grams: Double;
    AntiAlias: Integer;
    Mirror: Boolean;
    HasPreview: Boolean;
    ZipBytes: Int64;
  end;

{ False + Err quando o arquivo nao e um pacote de resina legivel }
function LoadResinJob(const AFileName: string; out Job: TResinJob; out Err: string): Boolean;
{ le so o texto do run.gcode (para testes e para o cabecalho) }
procedure ParseResinGCode(Lines: TStrings; var Job: TResinJob);
{ confere contra o modelo de catalogo; Errors impede levar a impressora }
procedure CheckResinJob(const Job: TResinJob; const M: TResinModel; Errors, Warnings: TStrings);
function ResinJobSummary(const Job: TResinJob): string;
{ copia para a pasta (raiz do pendrive); devolve o caminho final }
function CopyResinJob(const Job: TResinJob; const DestDir: string): string;
function IsResinPackage(const AFileName: string): Boolean;

implementation

function NumOf(const V: string; Def: Double): Double;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := '.';
  Result := StrToFloatDef(Trim(V), Def, FS);
end;

procedure ParseResinGCode(Lines: TStrings; var Job: TResinJob);
var I, P: Integer; S, K, V: string;
begin
  for I := 0 to Lines.Count - 1 do
  begin
    S := Trim(Lines[I]);
    if (S = '') or (S[1] <> ';') then Continue;
    P := Pos(':', S);
    if P = 0 then Continue;
    K := LowerCase(Trim(Copy(S, 2, P - 2)));
    V := Trim(Copy(S, P + 1, MaxInt));
    if K = 'machinetype' then Job.PrinterName := V
    else if K = 'machinecode' then Job.MachineCode := V
    else if K = 'nativeformat' then Job.NativeFormat := V
    else if K = 'resin' then Job.ResinName := V
    else if K = 'generator' then Job.Generator := V
    else if K = 'resolutionx' then Job.ResX := StrToIntDef(V, 0)
    else if K = 'resolutiony' then Job.ResY := StrToIntDef(V, 0)
    else if K = 'machinex' then Job.MachineX := NumOf(V, 0)
    else if K = 'machiney' then Job.MachineY := NumOf(V, 0)
    else if K = 'machinez' then Job.MachineZ := NumOf(V, 0)
    else if K = 'layerheight' then Job.LayerHeight := NumOf(V, 0)
    else if K = 'totallayer' then Job.Layers := StrToIntDef(V, 0)
    else if (K = 'bottomlayercount') or (K = 'bottomlaycount') then Job.BottomLayers := StrToIntDef(V, 0)
    else if K = 'normalexposuretime' then Job.Exposure := NumOf(V, 0)
    else if (K = 'bottomlayerexposuretime') or (K = 'bottomlayexposuretime') then Job.BottomExposure := NumOf(V, 0)
    else if K = 'lightofftime' then Job.LightOff := NumOf(V, 0)
    else if K = 'normallayerliftheight' then Job.LiftHeight := NumOf(V, 0)
    else if K = 'normallayerliftspeed' then Job.LiftSpeed := NumOf(V, 0)
    else if K = 'normaldropspeed' then Job.RetractSpeed := NumOf(V, 0)
    else if K = 'bottomlayerliftheight' then Job.BottomLiftHeight := NumOf(V, 0)
    else if K = 'bottomlayerliftspeed' then Job.BottomLiftSpeed := NumOf(V, 0)
    else if K = 'bottomlightofftime' then Job.BottomLightOff := NumOf(V, 0)
    else if K = 'normalpwmlight' then Job.LightPWM := StrToIntDef(V, 255)
    else if K = 'bottompwmlight' then Job.BottomLightPWM := StrToIntDef(V, 255)
    else if K = 'price' then Job.Price := NumOf(V, 0)
    else if K = 'estimatedprinttime' then Job.EstimatedSeconds := Round(NumOf(V, 0))
    else if K = 'volume' then Job.VolumeML := NumOf(V, 0)
    else if K = 'weight' then Job.Grams := NumOf(V, 0)
    else if K = 'antialiaslevel' then Job.AntiAlias := StrToIntDef(V, 1)
    else if K = 'mirror' then Job.Mirror := V = '1'
    else if (K = 'projecttype') and SameText(V, 'mirror_LCD') then Job.Mirror := True;
  end;
end;

function IsResinPackage(const AFileName: string): Boolean;
begin
  Result := SameText(ExtractFileExt(AFileName), '.zip');
end;

function LoadResinJob(const AFileName: string; out Job: TResinJob; out Err: string): Boolean;
var
  U: TUnZipper; I: Integer; Name, TmpDir: string; HasGCode: Boolean; L: TStringList; Info: TSearchRec;
begin
  Result := False; Err := '';
  Job := Default(TResinJob);
  Job.LightPWM := 255; Job.BottomLightPWM := 255;
  Job.FileName := ExpandFileName(AFileName);
  if not FileExists(AFileName) then begin Err := 'Arquivo nao encontrado.'; Exit; end;
  if FindFirst(AFileName, faAnyFile, Info) = 0 then
  begin
    Job.ZipBytes := Info.Size;
    FindClose(Info);
  end;
  HasGCode := False;
  U := TUnZipper.Create;
  try
    try
      U.FileName := AFileName;
      U.Examine;
      for I := 0 to U.Entries.Count - 1 do
      begin
        Name := LowerCase(U.Entries[I].ArchiveFileName);
        if Name = 'run.gcode' then HasGCode := True
        else if Name = 'preview.png' then Job.HasPreview := True
        else if (ExtractFileExt(Name) = '.png') and (StrToIntDef(ChangeFileExt(Name, ''), 0) > 0) then
          Inc(Job.ImageCount);
      end;
      if not HasGCode then
      begin
        Err := 'O ZIP nao tem run.gcode: nao e um pacote de camadas de resina.';
        Exit;
      end;
      TmpDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'multicnc_resin_' + IntToStr(GetProcessID);
      ForceDirectories(TmpDir);
      U.OutputPath := TmpDir;
      L := TStringList.Create;
      try
        U.Files.Clear;
        U.Files.Add('run.gcode');
        U.UnZipFiles(U.Files);
        L.LoadFromFile(IncludeTrailingPathDelimiter(TmpDir) + 'run.gcode');
        ParseResinGCode(L, Job);
      finally
        L.Free;
        DeleteFile(IncludeTrailingPathDelimiter(TmpDir) + 'run.gcode');
        RemoveDir(TmpDir);
      end;
      if (Job.ResX <= 0) or (Job.ResY <= 0) or (Job.LayerHeight <= 0) then
      begin
        Err := 'run.gcode sem resolucao da tela ou altura de camada.';
        Exit;
      end;
      Result := True;
    except
      on E: Exception do Err := 'Pacote de resina ilegivel: ' + E.Message;
    end;
  finally
    U.Free;
  end;
end;

procedure CheckResinJob(const Job: TResinJob; const M: TResinModel; Errors, Warnings: TStrings);
var Height: Double;
begin
  if (Job.ResX <> M.ResX) or (Job.ResY <> M.ResY) then
    Errors.Add(Format('Resolucao do pacote %d x %d px diferente da tela da %s %s (%d x %d px). ' +
      'Fatie de novo para esta impressora.', [Job.ResX, Job.ResY, M.Brand, M.Model, M.ResX, M.ResY]));
  if (Job.MachineX > 0) and ((Abs(Job.MachineX - M.X) > 0.5) or (Abs(Job.MachineY - M.Y) > 0.5)) then
    Warnings.Add(Format('Area da tela no pacote %.2f x %.2f mm; a %s tem %.2f x %.2f mm.',
      [Job.MachineX, Job.MachineY, M.Model, M.X, M.Y]));
  Height := Job.Layers * Job.LayerHeight;
  if Height > M.Z + 1e-6 then
    Errors.Add(Format('Altura do trabalho %.1f mm passa do curso Z da impressora (%.0f mm).', [Height, M.Z]));
  if (Job.LayerHeight < M.MinLayer - 1e-9) or (Job.LayerHeight > M.MaxLayer + 1e-9) then
    Warnings.Add(Format('Camada de %.3f mm fora da faixa do fabricante (%.3f a %.3f mm).',
      [Job.LayerHeight, M.MinLayer, M.MaxLayer]));
  if (Job.Layers > 0) and (Job.ImageCount <> Job.Layers) then
    Errors.Add(Format('O pacote tem %d imagens e o run.gcode pede %d camadas.', [Job.ImageCount, Job.Layers]));
  if Job.Layers <= 0 then Errors.Add('O run.gcode nao informa o numero de camadas.');
  if (Job.Exposure <= 0) or (Job.Exposure > 60) then
    Warnings.Add(Format('Exposicao normal de %.1f s fora do usual (0..60 s).', [Job.Exposure]));
  if (Job.BottomExposure > 0) and (Job.BottomExposure < Job.Exposure) then
    Warnings.Add('Exposicao de base menor que a normal: a peca pode soltar da plataforma.');
  if Job.Mirror <> M.MirrorX then
    Warnings.Add('Espelhamento do pacote diferente do esperado para esta tela; confira no software do fabricante.');
end;

function ResinJobSummary(const Job: TResinJob): string;
begin
  Result := Format('%s | %d camadas de %.3f mm (%.1f mm) | tela %d x %d px | exposicao %.1f s, base %.1f s x %d | ' +
    'tempo %d h %.2d min | resina %.2f ml (%s)',
    [IfThen(Job.PrinterName <> '', Job.PrinterName, '-'), Job.Layers, Job.LayerHeight, Job.Layers * Job.LayerHeight,
     Job.ResX, Job.ResY, Job.Exposure, Job.BottomExposure, Job.BottomLayers,
     Job.EstimatedSeconds div 3600, (Job.EstimatedSeconds div 60) mod 60, Job.VolumeML,
     IfThen(Job.ResinName <> '', Job.ResinName, '-')]);
end;

function CopyResinJob(const Job: TResinJob; const DestDir: string): string;
var Src, Dst: TFileStream;
begin
  if not DirectoryExists(DestDir) then raise Exception.Create('Pasta de destino nao encontrada: ' + DestDir);
  Result := IncludeTrailingPathDelimiter(DestDir) + ExtractFileName(Job.FileName);
  if SameText(ExpandFileName(Result), ExpandFileName(Job.FileName)) then Exit;
  Src := TFileStream.Create(Job.FileName, fmOpenRead or fmShareDenyWrite);
  try
    Dst := TFileStream.Create(Result, fmCreate);
    try
      Dst.CopyFrom(Src, 0);
    finally
      Dst.Free;
    end;
  finally
    Src.Free;
  end;
end;

end.
