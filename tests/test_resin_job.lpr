program test_resin_job;
{ MultiCNC + impressora de resina (MSLA): cadastro do equipamento sem porta
  serial, leitura do pacote ZIP do MultiSlicer, conferencia contra a tela da
  impressora (HALOT-R6 x Saturn 3) e copia para o "pendrive". }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, multicnc_types, multicnc_equipment, multicnc_resin_job,
  multisuite_resin_catalog, multislicer_mesh, multislicer_pipeline, multislicer_resin;

var
  Fails: Integer = 0;

procedure Check(OK: Boolean; const Msg: string);
begin
  if OK then WriteLn('ok   ', Msg)
  else begin WriteLn('FAIL ', Msg); Inc(Fails); end;
end;

procedure TestEquipment;
var FN: string; Store: TEquipmentStore; P: TEquipmentProfile;
begin
  FN := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_equipment.json';
  DeleteFile(FN); DeleteFile(FN + '.bak');
  Store := TEquipmentStore.Create(FN);
  try
    P := DefaultEquipmentProfile;
    P.Name := 'Minha HALOT'; P.MachineType := mtResin3D;
    P.Brand := 'Creality'; P.Model := 'HALOT-R6';
    P.WorkX := 130.56; P.WorkY := 82.62; P.WorkZ := 160;
    P.SerialPort := '';  { resina nao usa porta serial }
    Store.Put(P);
    P.Model := '';
    try
      ValidateEquipment(P);
      Check(False, 'resina sem modelo e recusada');
    except
      on E: Exception do Check(Pos('resina', E.Message) > 0, 'resina sem modelo e recusada');
    end;
  finally
    Store.Free;
  end;
  Store := TEquipmentStore.Create(FN);
  try
    Store.Load;
    Check(Store.Count = 1, 'cadastro relido');
    P := Store.Item(0);
    Check((P.MachineType = mtResin3D) and (P.Model = 'HALOT-R6') and SameValue(P.WorkZ, 160),
      'tipo resina e modelo preservados');
    Check(MachineTypeToString(mtResin3D) = 'Resin3D', 'nome do tipo');
    Check(DefaultCapabilities(mtResin3D).Axes = [axZ], 'resina so tem eixo Z');
  finally
    Store.Free;
    DeleteFile(FN); DeleteFile(FN + '.bak');
  end;
end;

procedure TestJob;
var
  Mesh: TMesh; R: TResinSlicer; S: TResinSettings; Rep: TResinReport;
  Job: TResinJob; Err, ZipFN, Dest, Copied: string; Errors, Warnings, L: TStringList;
  K: Integer; T0: QWord;
begin
  ZipFN := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'halot_r6_caixa.zip';
  Dest := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_pendrive';
  Mesh := TMesh.Create; R := TResinSlicer.Create;
  Errors := TStringList.Create; Warnings := TStringList.Create;
  try
    K := FindResinModel('Creality', 'HALOT-R6');
    S := ResinSettingsFor(RESIN_MODELS[K], RESIN_MATERIALS[0]);
    S.Supports := False;
    S.JobName := 'caixa';
    AddBox(Mesh, 50, 30, 0, 70, 50, 1);   { 20 x 20 x 1 mm }
    T0 := GetTickCount64;
    Rep := R.SliceToZip(Mesh, S, ZipFN);
    WriteLn(Format('     20 camadas 2560 x 1620 em %d ms', [GetTickCount64 - T0]));
    Check(Rep.Layers = 20, 'HALOT-R6: 20 camadas');
    Check(IsResinPackage(ZipFN), 'extensao .zip e pacote de resina');
    Check(LoadResinJob(ZipFN, Job, Err), 'MultiCNC le o pacote ' + Err);
    Check((Job.ResX = 2560) and (Job.ResY = 1620) and (Job.Layers = 20) and (Job.ImageCount = 20),
      'resolucao, camadas e imagens');
    Check(SameValue(Job.LayerHeight, 0.05) and SameValue(Job.Exposure, S.Exposure) and
      SameValue(Job.BottomExposure, S.BottomExposure) and (Job.BottomLayers = S.BottomLayers),
      'exposicao lida do run.gcode');
    Check(Job.MachineCode = 'HALOT-R6', 'codigo da maquina');
    Check(Abs(Job.VolumeML - 0.4) < 0.02, Format('volume 400 mm3 (%.3f ml)', [Job.VolumeML]));
    Check(Pos('20 camadas', ResinJobSummary(Job)) > 0, 'resumo');
    CheckResinJob(Job, RESIN_MODELS[K], Errors, Warnings);
    Check(Errors.Count = 0, 'confere com a HALOT-R6 ' + Errors.Text);
    Errors.Clear; Warnings.Clear;
    CheckResinJob(Job, RESIN_MODELS[FindResinModel('Elegoo', 'Saturn 3')], Errors, Warnings);
    Check((Errors.Count > 0) and (Pos('Resolucao', Errors[0]) > 0), 'recusa na Saturn 3 (outra tela)');
    Job.Layers := 4000;
    Errors.Clear; Warnings.Clear;
    CheckResinJob(Job, RESIN_MODELS[K], Errors, Warnings);
    Check(Pos('curso Z', Errors.Text) > 0, 'altura acima do curso Z recusada');
    Check(Pos('imagens', Errors.Text) > 0, 'numero de imagens diferente recusado');
    Job.Layers := 20;
    ForceDirectories(Dest);
    Copied := CopyResinJob(Job, Dest);
    Check(FileExists(Copied) and (ExtractFileName(Copied) = 'halot_r6_caixa.zip'), 'copiado para o pendrive');
    { arquivo que nao e pacote de resina }
    L := TStringList.Create;
    try
      L.Text := 'G1 X10';
      L.SaveToFile(ChangeFileExt(ZipFN, '.bad.zip'));
    finally
      L.Free;
    end;
    Check(not LoadResinJob(ChangeFileExt(ZipFN, '.bad.zip'), Job, Err) and (Err <> ''), 'ZIP invalido recusado');
  finally
    Errors.Free; Warnings.Free; R.Free; Mesh.Free;
    DeleteFile(ZipFN); DeleteFile(ChangeFileExt(ZipFN, '.bad.zip'));
    DeleteFile(IncludeTrailingPathDelimiter(Dest) + 'halot_r6_caixa.zip');
    RemoveDir(Dest);
  end;
end;

begin
  try
    TestEquipment;
    TestJob;
  except
    on E: Exception do begin WriteLn('ERRO ', E.ClassName, ': ', E.Message); Inc(Fails); end;
  end;
  if Fails > 0 then begin WriteLn(Fails, ' falha(s)'); Halt(1); end;
  WriteLn('test_resin_job: MultiCNC resina OK (cadastro, pacote, conferencia, pendrive)');
end.
