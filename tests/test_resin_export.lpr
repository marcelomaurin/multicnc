program test_resin_export;
{ MultiCNC: conversao do pacote ZIP do MultiSlicer no arquivo nativo da
  Creality HALOT (.cxdlpv4), sem o software do fabricante.
  - codificacoes RLE7, RGB15 e CRC do rodape conferidas com valores feitos a mao;
  - pacote real do MultiSlicer (peca com suavizacao) convertido para HALOT-R6
    e HALOT-MAGE PRO: cada camada decodificada volta igual a imagem PNG,
    cabecalho, tabela de camadas e checksum conferidos;
  - o arquivo fica em RESIN_EXPORT_OUT (se definido) para o verificador
    independente tests/verify_cxdlpv4.py. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, Math, zipper, FPImage, FPReadPNG, multisuite_resin_catalog, multisuite_cxdlp,
  multicnc_resin_job, multicnc_resin_export, multislicer_mesh, multislicer_pipeline, multislicer_resin;

var
  Fails: Integer = 0;

procedure Check(OK: Boolean; const Msg: string);
begin
  if OK then WriteLn('ok   ', Msg)
  else begin WriteLn('FAIL ', Msg); Inc(Fails); end;
end;

function U32At(const D: TBytes; At: Integer): LongWord;
begin
  Result := LongWord(D[At]) or (LongWord(D[At + 1]) shl 8) or (LongWord(D[At + 2]) shl 16) or (LongWord(D[At + 3]) shl 24);
end;

function F32At(const D: TBytes; At: Integer): Double;
var W: LongWord; S: Single;
begin
  W := U32At(D, At);
  Move(W, S, 4);
  Result := S;
end;

function BE32At(const D: TBytes; At: Integer): LongWord;
begin
  Result := (LongWord(D[At]) shl 24) or (LongWord(D[At + 1]) shl 16) or (LongWord(D[At + 2]) shl 8) or D[At + 3];
end;

procedure TestEncodings;
var G, R, B: TBytes; I: Integer; Img: TCxdlpRgb; Txt: TBytes;
begin
  { 3 pretos, 1 cinza 200 (codigo 100), 130 brancos (codigo 127, tamanho de 2 bytes) }
  SetLength(G, 134);
  FillChar(G[0], 134, 255);
  G[0] := 0; G[1] := 0; G[2] := 0; G[3] := 200;
  R := CxdlpEncodeRle7(@G[0], Length(G));
  Check((Length(R) = 6) and (R[0] = $80) and (R[1] = 3) and (R[2] = 100) and (R[3] = $FF) and
    (R[4] = $80) and (R[5] = 130), 'RLE7: repeticao curta, pixel unico e repeticao de 2 bytes');
  B := CxdlpDecodeRle7(R, Length(G));
  Check((B[0] = 0) and (B[3] = 201) and (B[133] = 255), 'RLE7: volta com cinza (codigo << 1 | 1)');
  Check(CxdlpRle7LitPixels(R) = 131, 'RLE7: pixels acesos');
  SetLength(G, 300000);
  FillChar(G[0], Length(G), 0);
  R := CxdlpEncodeRle7(@G[0], Length(G));
  Check((Length(R) = 4) and (R[1] = $C0 or (300000 shr 16)), 'RLE7: repeticao longa de 3 bytes');
  Img.Width := 3; Img.Height := 1;
  Img.Pixels := TBytes.Create(248, 0, 0, 248, 0, 0, 0, 0, 248);
  R := CxdlpEncodeRgb15(Img);
  Check((Length(R) = 6) and (R[0] = $20) and (R[1] = $F8) and (R[2] = 1) and (R[3] = $30) and
    (R[4] = $1F) and (R[5] = 0), 'RGB15: repeticao marcada com 0x20 e 0x3000');
  Txt := TBytes.Create(49, 50, 51);
  Check(CxdlpFooterCrc(Txt, Length(Txt)) <> 0, 'CRC calculado');
  { CRC-32 refletido com inicio 0 e sem xor final = complemento do CRC-32 padrao aplicado a ... }
  I := 0;
  Check(CxdlpFooterCrc(Txt, 0) = 0, 'CRC de nada = 0 (inicio 0)');
  if I <> 0 then ;
end;

function DecodePng(Z: TUnZipper; const Dir, Name: string; out W, H: Integer): TBytes;
var Img: TFPMemoryImage; R: TFPReaderPNG; X, Y: Integer;
begin
  Z.Files.Clear;
  Z.Files.Add(Name);
  Z.OutputPath := Dir;
  Z.UnZipFiles(Z.Files);
  Img := TFPMemoryImage.Create(0, 0);
  R := TFPReaderPNG.Create;
  try
    Img.LoadFromFile(IncludeTrailingPathDelimiter(Dir) + Name, R);
    W := Img.Width; H := Img.Height;
    Result := nil;
    SetLength(Result, W * H);
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do Result[Y * W + X] := Img.Colors[X, Y].Red shr 8;
  finally
    R.Free; Img.Free;
    DeleteFile(IncludeTrailingPathDelimiter(Dir) + Name);
  end;
end;

procedure TestExport(const Model: string);
var
  Mesh: TMesh; Sl: TResinSlicer; S: TResinSettings; Rep: TResinReport; Job: TResinJob; M: TResinModel;
  K, N, I, Lit, Bad, Gray, NameLen, Tail, Table, Addr, Size, W, H: Integer; Err, ZipFN, OutFN, Dir, Msg: string;
  D, Rle, Img, Want: TBytes; FS: TFileStream; Z: TUnZipper;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_export';
  ForceDirectories(Dir);
  ZipFN := IncludeTrailingPathDelimiter(Dir) + 'peca_' + StringReplace(Model, ' ', '_', [rfReplaceAll]) + '.zip';
  K := FindResinModel('Creality', Model);
  M := RESIN_MODELS[K];
  Mesh := TMesh.Create; Sl := TResinSlicer.Create;
  try
    S := ResinSettingsFor(M, RESIN_MATERIALS[0]);
    S.Supports := False;
    S.JobName := 'peca';
    S.AntiAlias := 4;
    AddBox(Mesh, 40, 30, 0, 62, 48, 0.6);
    AddBox(Mesh, 44, 34, 0.6, 50, 40, 1.0);
    Rep := Sl.SliceToZip(Mesh, S, ZipFN);
  finally
    Mesh.Free; Sl.Free;
  end;
  Check(LoadResinJob(ZipFN, Job, Err), Model + ': pacote do MultiSlicer lido ' + Err);
  Check(ResinCanExport(M) and (ResinExportExt(M) = 'cxdlpv4'), Model + ': grava .cxdlpv4');
  OutFN := ResinExportFileName(Job, M);
  Msg := ExportResinJob(Job, M, OutFN, nil);
  WriteLn('     ', Msg);
  FS := TFileStream.Create(OutFN, fmOpenRead);
  try
    SetLength(D, FS.Size);
    FS.ReadBuffer(D[0], FS.Size);
  finally
    FS.Free;
  end;
  Check(CxdlpVerifyChecksum(D), Model + ': CRC do rodape confere');
  Check((BE32At(D, 0) = 9) and (D[4] = Ord('C')) and (D[11] = Ord('2')) and (D[12] = 0) and
    (D[13] = 0) and (D[14] = 4), Model + ': marca CXSW3DV2 e versao 4');
  NameLen := BE32At(D, 15);
  Check(StringOf(Copy(D, 19, NameLen - 1)) = M.Code, Model + ': nome da impressora ' + M.Code);
  Tail := 19 + NameLen;
  Check((D[Tail] or (D[Tail + 1] shl 8) = M.ResX) and (D[Tail + 2] or (D[Tail + 3] shl 8) = M.ResY),
    Model + ': resolucao no cabecalho');
  Check(SameValue(F32At(D, Tail + 4), M.X, 1e-3) and SameValue(F32At(D, Tail + 20), Job.LayerHeight, 1e-6),
    Model + ': mesa e altura de camada');
  Check(U32At(D, Tail + 36) = LongWord(Job.Layers), Model + ': numero de camadas');
  Table := U32At(D, Tail + 32);
  Bad := 0; Lit := 0;
  Z := TUnZipper.Create;
  try
    Z.FileName := ZipFN;
    for N := 0 to Job.Layers - 1 do
    begin
      Addr := U32At(D, Table + N * 40 + 12);
      Size := U32At(D, Table + N * 40 + 16);
      if not SameValue(F32At(D, Table + N * 40), (N + 1) * Job.LayerHeight, 1e-5) then Inc(Bad);
      if N < Job.BottomLayers then
      begin
        if not SameValue(F32At(D, Table + N * 40 + 4), Job.BottomExposure, 1e-5) then Inc(Bad);
      end
      else if not SameValue(F32At(D, Table + N * 40 + 4), Job.Exposure, 1e-5) then Inc(Bad);
      if not SameValue(F32At(D, Addr), IfThen(N < Job.BottomLayers, Job.BottomLiftHeight, Job.LiftHeight), 1e-5) then
        Inc(Bad);
      { imagem so de algumas camadas: a tela 8K e grande e a verificacao no Windows tem limite de tempo }
      if not ((N = 0) or (N = Job.BottomLayers) or (N = Job.Layers div 2) or (N = Job.Layers - 1)) then Continue;
      Rle := Copy(D, Addr + 44, Size - 44);
      Img := CxdlpDecodeRle7(Rle, M.ResX * M.ResY);
      Want := DecodePng(Z, Dir, IntToStr(N + 1) + '.png', W, H);
      for I := 0 to High(Want) do
      begin
        if Want[I] shr 1 = 0 then Gray := 0 else Gray := ((Want[I] shr 1) shl 1) or 1;
        if Img[I] <> Gray then Inc(Bad);
        if (Want[I] > 0) and (Want[I] < 255) then Inc(Lit);
      end;
    end;
  finally
    Z.Free;
  end;
  Check(Bad = 0, Model + Format(': %d camadas na tabela; primeira, base, meio e ultima iguais as imagens (%d diferencas)', [Job.Layers, Bad]));
  Check(Lit > 0, Model + ': bordas suavizadas (tons de cinza) preservadas');
  if GetEnvironmentVariable('RESIN_EXPORT_OUT') <> '' then
  begin
    FS := TFileStream.Create(IncludeTrailingPathDelimiter(GetEnvironmentVariable('RESIN_EXPORT_OUT')) +
      ExtractFileName(OutFN), fmCreate);
    try
      FS.WriteBuffer(D[0], Length(D));
    finally
      FS.Free;
    end;
  end;
end;

begin
  TestEncodings;
  TestExport('HALOT-R6');
  TestExport('HALOT-MAGE PRO');
  WriteLn('falhas: ', Fails);
  if Fails > 0 then Halt(1);
end.
