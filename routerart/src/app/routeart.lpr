program routeart;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Classes, SysUtils, Forms,
  laserart_model, makerouter_types, makerouter_project, makerouter_gcode,
  routeart_main, routeart_project, routeart_relief, routeart_reliefcam;

{$R *.res}

function TryHeadlessExport: Boolean;
var
  I: Integer;
  OutDir, InFile, BaseName: string;
  RA: TRAProject;
  HM: TRAHeightMap;
  ShImg: TLAShape;
  Tp: TMRToolpath;
  Opts: TRAReliefCamOptions;
  Progs: TMRPrograms;
  Files: TStringList;
begin
  Result := False;
  OutDir := '';
  InFile := '';
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--export') and (I < ParamCount) then
    begin
      Inc(I);
      OutDir := ExpandFileName(ParamStr(I));
    end
    else if Copy(ParamStr(I), 1, 2) <> '--' then
      InFile := ExpandFileName(ParamStr(I));
    Inc(I);
  end;
  if OutDir = '' then Exit;
  Result := True;
  if (InFile = '') or not FileExists(InFile) then
  begin
    if IsConsole then WriteLn(StdErr, 'Uso: routeart --export <pasta> <arquivo.rart>');
    Halt(1);
  end;
  SetCurrentDir(ExtractFilePath(InFile));
  RA := TRAProject.Create;
  HM := TRAHeightMap.Create;
  try
    RA.LoadFromFile(InFile);
    if RA.Relief.Active then
    begin
      ShImg := RA.ReliefImage;
      if ShImg <> nil then
        HM.BuildFromShape(ShImg, RA.Cam.Material.Thickness, RA.Relief.Params)
      else
        HM.InitBlank(0, 0, RA.Cam.Material.Width, RA.Cam.Material.Height, RA.Relief.Params.CellSizeMm);
      if Length(RA.ReliefComps) > 0 then
        HM.ApplyComponents(RA.ReliefComps, RA.Cam.Material.Thickness, RA.Relief.Params.MinBaseMm);
      if RA.Relief.RoughId > 0 then
      begin
        Tp := RA.Cam.ToolpathById(RA.Relief.RoughId);
        if (Tp <> nil) and (Length(Tp.Moves) = 0) then
        begin
          Opts := RADefaultReliefCamOptions(rcmRoughing);
          Opts.AllowanceMm := RA.Relief.RoughAllowMm;
          Opts.StepOverPct := RA.Relief.RoughStepPct;
          if RA.Relief.ScanY then Opts.ScanDir := rsdY;
          RAGenerateReliefToolpath(RA.Cam, HM, Tp, Opts);
        end;
      end;
      if RA.Relief.FinishId > 0 then
      begin
        Tp := RA.Cam.ToolpathById(RA.Relief.FinishId);
        if (Tp <> nil) and (Length(Tp.Moves) = 0) then
        begin
          Opts := RADefaultReliefCamOptions(rcmFinishing);
          Opts.StepOverPct := RA.Relief.FinishStepPct;
          if RA.Relief.ScanY then Opts.ScanDir := rsdY;
          RAGenerateReliefToolpath(RA.Cam, HM, Tp, Opts);
        end;
      end;
    end;
    Progs := RA.BuildPrograms(False);
    try
      BaseName := ChangeFileExt(ExtractFileName(InFile), '');
      Files := RA.SavePrograms(Progs, OutDir, BaseName);
      try
        if IsConsole then
          for I := 0 to Files.Count - 1 do
            WriteLn(Files[I]);
      finally
        Files.Free;
      end;
    finally
      Progs.Free;
    end;
  finally
    HM.Free;
    RA.Free;
  end;
end;

begin
  if TryHeadlessExport then Exit;
  RequireDerivedFormResource := False;
  Application.Title := 'RouterArt';
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TRouterArtForm, RouterArtForm);
  if ParamCount >= 1 then
    RouterArtForm.OpenFile(ParamStr(1));
  Application.Run;
end.
