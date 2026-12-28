program test_resin_net;
{ MultiCNC - envio do arquivo da impressora de resina pela rede (Wi-Fi).
  Sempre: DES (vetor do FIPS), token da HALOT (conferido com biblioteca
  independente), chave de envio, qCompress, HTTP Digest (exemplo da RFC 2617),
  catalogo com o tipo de conexao de cada modelo.
  Com as impressoras simuladas (tests/fake_resin_printers.py, que define as
  variaveis RESIN_FAKE_*): envio real para HALOT, Elegoo SDCP e PrusaLink. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, multicnc_types, multicnc_equipment, multisuite_resin_catalog, multicnc_resin_net;

var
  Fails: Integer = 0;

procedure Check(OK: Boolean; const Msg: string);
begin
  if OK then WriteLn('ok   ', Msg)
  else begin WriteLn('FAIL ', Msg); Inc(Fails); end;
end;

function HexOf(const B: TDesBlock): string;
var I: Integer;
begin
  Result := '';
  for I := 0 to 7 do Result := Result + LowerCase(IntToHex(B[I], 2));
end;

procedure TestCrypto;
const
  K: TDesBlock = ($13, $34, $57, $79, $9B, $BC, $DF, $F1);
  P: TDesBlock = ($01, $23, $45, $67, $89, $AB, $CD, $EF);
var B, U: TBytes; I: Integer;
begin
  Check(HexOf(DesEncryptBlock(K, P)) = '85e813540f0ab405', 'DES: vetor classico do FIPS 46');
  Check(HalotToken('1234', True) = 'lTAPwGi4umM=', 'token HALOT senha de 4 caracteres');
  Check(HalotToken('abcdef', True) = 'ew6S28CZ2WasR7ACiBVuXA==', 'token HALOT senha longa (com bloco fixo)');
  Check(HalotToken('abcdef', False) = 'ew6S28CZ2WY=', 'token HALOT senha longa (so 8 bytes)');
  Check(HalotToken('12345678', False) = 'uUR3lPKfxcE=', 'token HALOT senha de 8 caracteres');
  try
    HalotToken('123456789', True);
    Check(False, 'senha HALOT com mais de 8 caracteres e recusada');
  except
    on E: EResinNet do Check(Pos('1 a 8', E.Message) > 0, 'senha HALOT com mais de 8 caracteres e recusada');
  end;
  B := TBytes.Create(1, 2, 3, $FF, $FF, $FF, $FF);
  Check(HalotUploadKey(B) = '-1', 'chave de envio negativa (-1)');
  B := TBytes.Create(0, 0, 0, $80);
  Check(HalotUploadKey(B) = '-80000000', 'chave de envio no menor inteiro');
  B := TBytes.Create(9, $2A, 0, 0, 0);
  Check(HalotUploadKey(B) = '2a', 'chave de envio positiva em hexa');
  SetLength(B, 100000);
  for I := 0 to High(B) do B[I] := (I * 7) and $FF;
  U := QtUncompress(QtCompress(B, 0, Length(B)));
  Check((Length(U) = Length(B)) and CompareMem(@U[0], @B[0], Length(B)), 'qCompress ida e volta');
  Check(DigestAuthorization('Digest realm="testrealm@host.com", qop="auth,auth-int", ' +
    'nonce="dcd98b7102dd2f0e8b11d0f600bfb0c093", opaque="5ccc069c403ebaf9f0171e9517f40e41"',
    'Mufasa', 'Circle Of Life', 'GET', '/dir/index.html', '0a4f113b').Contains(
    'response="6629fae49393a05397450978507c4ef1"'), 'HTTP Digest: exemplo da RFC 2617');
end;

procedure TestCatalog;
var K: Integer; H: string; Port: Word;
begin
  K := FindResinModel('Creality', 'HALOT-R6');
  Check((K >= 0) and (RESIN_MODELS[K].Link = rlHalot), 'HALOT-R6 envia pela rede (HALOT)');
  K := FindResinModel('Elegoo', 'Saturn 4 Ultra');
  Check((K >= 0) and (RESIN_MODELS[K].Link = rlSdcpWS), 'Saturn 4 Ultra envia pela rede (SDCP)');
  K := FindResinModel('Prusa', 'SL1S');
  Check((K >= 0) and (RESIN_MODELS[K].Link = rlPrusaLink), 'SL1S envia pelo PrusaLink');
  K := FindResinModel('Elegoo', 'Mars 3');
  Check((K >= 0) and (RESIN_MODELS[K].Link = rlUSB), 'Mars 3 so pelo pendrive');
  Check(ResinLinkFromId('halot', rlUSB) = rlHalot, 'id da conexao relido');
  Check(ResinLinkFromId('xyz', rlUSB) = rlUSB, 'id desconhecido cai no padrao');
  Check(ResinLinkAcceptsFile(rlHalot, 'a.cxdlp', 'cxdlp') and not ResinLinkAcceptsFile(rlHalot, 'a.zip', 'cxdlp'),
    'HALOT recebe .cxdlp e recusa o .zip');
  Check(ResinLinkAcceptsFile(rlSdcpWS, 'a.GOO', 'goo'), 'Elegoo recebe .goo');
  SplitHostPort('http://192.168.0.50:8080/', 80, H, Port);
  Check((H = '192.168.0.50') and (Port = 8080), 'endereco com http:// e porta');
  SplitHostPort(' 10.0.0.7 ', 18188, H, Port);
  Check((H = '10.0.0.7') and (Port = 18188), 'endereco sem porta usa a padrao');
end;

procedure TestEquipment;
var FN: string; Store: TEquipmentStore; P: TEquipmentProfile;
begin
  FN := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'test_resin_net_equipment.json';
  DeleteFile(FN); DeleteFile(FN + '.bak');
  Store := TEquipmentStore.Create(FN);
  try
    P := DefaultEquipmentProfile;
    P.Name := 'HALOT da oficina'; P.MachineType := mtResin3D;
    P.Brand := 'Creality'; P.Model := 'HALOT-MAGE PRO';
    P.ResinLink := 'halot'; P.ResinHost := '192.168.0.77'; P.ResinPassword := 'ab12';
    Store.Put(P);
  finally
    Store.Free;
  end;
  Store := TEquipmentStore.Create(FN);
  try
    Store.Load;
    P := Store.Item(0);
    Check((P.ResinLink = 'halot') and (P.ResinHost = '192.168.0.77') and (P.ResinPassword = 'ab12'),
      'cadastro guarda conexao, IP e senha da impressora de resina');
  finally
    Store.Free;
  end;
  DeleteFile(FN); DeleteFile(FN + '.bak');
end;

procedure TestFake;
var S: TResinNetSettings; Dir, Msg, BusyFile: string;
    FS1, FS2: TFileStream;
begin
  Dir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('RESIN_FAKE_DIR'));
  S := DefaultResinNetSettings;
  S.StartPrint := True;

  S.Link := rlHalot; S.Host := GetEnvironmentVariable('RESIN_FAKE_HALOT'); S.Password := 'errada';
  try
    ResinTestConnection(S);
    Check(False, 'HALOT recusa senha errada');
  except
    on E: EResinNet do Check(Pos('TOKEN_ERROR', E.Message) > 0, 'HALOT recusa senha errada');
  end;
  S.Password := 'abcdef';
  BusyFile := Dir + 'ocupada_halot.cxdlp';
  FS1 := TFileStream.Create(Dir + 'peca_halot.cxdlp', fmOpenRead or fmShareDenyNone);
  try
    FS2 := TFileStream.Create(BusyFile, fmCreate);
    try
      FS2.CopyFrom(FS1, 0);
    finally
      FS2.Free;
    end;
  finally
    FS1.Free;
  end;
  try
    Msg := ResinSendFile(S, BusyFile, nil);
    Check(False, 'HALOT ocupada deve recusar START_PRINT: ' + Msg);
  except
    on E: EResinNet do
      Check((Pos('PRINT_BUSY', E.Message) > 0) and (Pos('Impressao iniciada', E.Message) = 0),
        'HALOT ocupada recusa START_PRINT com motivo (' + E.Message + ')');
  end;
  DeleteFile(BusyFile);
  try
    Msg := ResinTestConnection(S);
    Check(Pos('1.2.3-fake', Msg) > 0, 'HALOT: teste de conexao (' + Msg + ')');
    Msg := ResinSendFile(S, Dir + 'peca_halot.cxdlp', nil);
    Check(Pos('Impressao iniciada', Msg) > 0, 'HALOT: ' + Msg);
  except
    on E: Exception do Check(False, 'HALOT: ' + E.Message);
  end;
  try
    ResinSendFile(S, Dir + 'peca_sdcp.goo', nil);
    Check(False, 'HALOT recusa arquivo de outro fabricante');
  except
    on E: EResinNet do Check(Pos('formato nativo', E.Message) > 0, 'HALOT recusa arquivo de outro fabricante');
  end;

  S.Link := rlSdcpWS; S.Host := GetEnvironmentVariable('RESIN_FAKE_SDCP'); S.Password := '';
  try
    Msg := ResinSendFile(S, Dir + 'peca_sdcp.goo', nil);
    Check(Pos('Impressao iniciada', Msg) > 0, 'Elegoo SDCP: ' + Msg);
  except
    on E: Exception do Check(False, 'Elegoo SDCP: ' + E.Message);
  end;

  S.Link := rlPrusaLink; S.Host := GetEnvironmentVariable('RESIN_FAKE_PRUSA');
  S.User := 'maker'; S.Password := 'segredo';
  try
    Msg := ResinTestConnection(S);
    Check(Pos('PrusaLink SL1S fake', Msg) > 0, 'PrusaLink: teste com Digest');
    Msg := ResinSendFile(S, Dir + 'peca_prusa.sl1s', nil);
    Check(Pos('enviado', Msg) > 0, 'PrusaLink: ' + Msg);
  except
    on E: Exception do Check(False, 'PrusaLink: ' + E.Message);
  end;
  S.Password := 'errada';
  try
    ResinSendFile(S, Dir + 'peca_prusa.sl1s', nil);
    Check(False, 'PrusaLink recusa senha errada');
  except
    on E: EResinNet do Check(Pos('autenticacao', E.Message) > 0, 'PrusaLink recusa senha errada');
  end;
end;

begin
  TestCrypto;
  TestCatalog;
  TestEquipment;
  if GetEnvironmentVariable('RESIN_FAKE_HALOT') <> '' then TestFake
  else WriteLn('(sem impressoras simuladas: rode tests/fake_resin_printers.py para o teste de rede)');
  WriteLn('falhas: ', Fails);
  if Fails > 0 then Halt(1);
end.
