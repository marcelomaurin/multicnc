unit multisuite_resin_catalog;

{ Catalogo de impressoras 3D de resina (MSLA: tela LCD monocromatica + luz UV
  de 405 nm) e de resinas genericas, compartilhado pelo MultiSlicer (fatia em
  camadas de imagem) e pelo MultiCNC (cadastro do equipamento e conferencia
  do arquivo antes de levar a impressora).

  Pesquisa de 2026-12-07:
  - resolucao, area da tela e altura Z: fichas dos fabricantes e a tabela de
    maquinas do UVtools (UVtools.Core/Printer/Machine.cs, sn4k3/UVtools);
  - Creality HALOT-R6: a pagina do fabricante nao estava mais no ar; volume
    130,56 x 82,62 x 160 mm, tela 6,08" 2K, 0,01-0,2 mm por camada e 405 nm
    vem de revendas (filament2print, printer-hub, Micro Center, goodio).
    2560 x 1620 px sai do volume publicado com pixel de 51 um.

  Exposicao, elevacao e velocidades sao PONTOS DE PARTIDA. Cada resina e cada
  tela pedem calibracao (teste de exposicao, p. ex. a matriz do UVtools ou o
  "Cones of Calibration") antes de uma impressao longa.

  NativeFormat e o arquivo que a impressora le pelo pendrive. O MultiSlicer
  grava o pacote aberto ZIP (camadas PNG + run.gcode); o HALOT BOX, o
  CHITUBOX ou o UVtools (File > Convert to) convertem para o formato nativo. }

{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, Math;

type
  { Como o arquivo chega na impressora:
    rlUSB       - so pelo pendrive (ou o Wi-Fi do modelo nao aceita envio local);
    rlHalot     - Creality HALOT pela rede: WebSocket porta 18188 + senha de rede da tela;
    rlSdcpWS    - Elegoo SDCP v3 pela rede: HTTP/WebSocket porta 3030 (Saturn 4 Ultra, Mars 5 Ultra...);
    rlPrusaLink - Prusa SL1/SL1S pela rede: PrusaLink (HTTP, chave da API ou Digest).
    O MultiCNC (multicnc_resin_net) faz o envio; o usuario pode trocar no cadastro. }
  TResinLink = (rlUSB, rlHalot, rlSdcpWS, rlPrusaLink);

  TResinModel = record
    Brand, Model, Code: string;        { Code = nome interno da maquina (UVtools) }
    ResX, ResY: Integer;               { pixels da tela; X = lado maior }
    X, Y, Z: Double;                   { area util em mm (tela e curso Z) }
    ScreenInch: Double;
    Wavelength: Integer;               { nm }
    MinLayer, MaxLayer: Double;        { mm }
    MirrorX: Boolean;                  { a tela espelha a imagem na horizontal }
    NativeFormat, Workflow: string;
    Link: TResinLink;                  { conexao padrao do modelo (pendrive ou rede) }
    { ponto de partida para resina padrao nesta tela }
    Exposure, BottomExposure: Double;  { s }
    BottomLayers: Integer;
    LiftHeight, LiftSpeed, RetractSpeed: Double; { mm e mm/min }
    SourceURL, Notes: string;
  end;

  TResinMaterial = record
    Name: string;
    Density: Double;                   { g/ml }
    ExposureFactor: Double;            { multiplica a exposicao da maquina }
    BottomFactor: Double;              { multiplica a exposicao das camadas de base }
    LightOffDelay: Double;             { s: espera para a resina assentar }
    PricePerLiter: Double;             { R$/L, so para estimativa }
    Notes: string;
  end;

const
  RESIN_LINK_NAMES: array[TResinLink] of string = (
    'USB drive only', 'Wi-Fi: Creality HALOT', 'Wi-Fi: Elegoo SDCP (WebSocket)', 'Wi-Fi/Ethernet: Prusa PrusaLink');
  RESIN_LINK_IDS: array[TResinLink] of string = ('usb', 'halot', 'sdcp', 'prusalink');

  RESIN_RESEARCH_DATE = '2026-12-07';
  RESIN_MODEL_COUNT = 18;
  RESIN_MODELS: array[0..RESIN_MODEL_COUNT - 1] of TResinModel = (
    { ---------------- Creality ---------------- }
    (Brand:'Creality';Model:'HALOT-R6';Code:'HALOT-R6';ResX:2560;ResY:1620;
     X:130.56;Y:82.62;Z:160;ScreenInch:6.08;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlHalot;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://filament2print.com/en/resin-lcddlpsla/2850-creality-halot-r6-lcd-3d-printer.html';
     Notes:'Tela 6,08" 2K monocromatica, pixel 51 um; pendrive USB ou Wi-Fi (HALOT BOX). Velocidade maxima publicada ~60 mm/h.'),
    (Brand:'Creality';Model:'HALOT-ONE';Code:'CL-60';ResX:2560;ResY:1620;
     X:128;Y:81;Z:160;ScreenInch:5.96;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 5,96" 2K (CL-60).'),
    (Brand:'Creality';Model:'HALOT-ONE PLUS';Code:'CL-79';ResX:4320;ResY:2560;
     X:172.8;Y:102.4;Z:160;ScreenInch:7.9;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlHalot;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 7,9" 4K (CL-79).'),
    (Brand:'Creality';Model:'HALOT-SKY';Code:'CL-89';ResX:3840;ResY:2400;
     X:192;Y:120;Z:200;ScreenInch:8.9;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlHalot;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 8,9" 4K (CL-89).'),
    (Brand:'Creality';Model:'HALOT-MAGE';Code:'CL-103L';ResX:7680;ResY:4320;
     X:228.096;Y:128.304;Z:230;ScreenInch:10.3;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:True;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlHalot;
     Exposure:2.2;BottomExposure:25;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 10,3" 8K (CL-103L), espelhada na horizontal.'),
    (Brand:'Creality';Model:'HALOT-MAGE PRO';Code:'CL-103';ResX:7680;ResY:4320;
     X:228.096;Y:128.304;Z:230;ScreenInch:10.3;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:True;NativeFormat:'cxdlp';Workflow:'HALOT BOX / CHITUBOX';Link:rlHalot;
     Exposure:2.0;BottomExposure:25;BottomLayers:4;LiftHeight:6;LiftSpeed:90;RetractSpeed:180;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 10,3" 8K (CL-103), espelhada na horizontal; tanque com aquecimento.'),
    (Brand:'Creality';Model:'LD-002H';Code:'LD-002H';ResX:2560;ResY:1620;
     X:130.56;Y:82.62;Z:160;ScreenInch:6.08;Wavelength:405;MinLayer:0.02;MaxLayer:0.1;
     MirrorX:False;NativeFormat:'ctb';Workflow:'CHITUBOX';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://github.com/sn4k3/UVtools/blob/master/UVtools.Core/Printer/Machine.cs';
     Notes:'Tela 6,08" 2K monocromatica.'),
    { ---------------- Elegoo ---------------- }
    (Brand:'Elegoo';Model:'Mars 3';Code:'Mars 3';ResX:4098;ResY:2560;
     X:143.43;Y:89.6;Z:175;ScreenInch:6.66;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'ctb';Workflow:'CHITUBOX / VOXELDANCE TANGO';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.elegoo.com/products/elegoo-mars-3-lcd-3d-printer';
     Notes:'Tela 6,66" 4K, pixel 35 um.'),
    (Brand:'Elegoo';Model:'Mars 4 9K';Code:'Mars 4 9K';ResX:8520;ResY:4320;
     X:153.36;Y:77.76;Z:175;ScreenInch:7;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'goo';Workflow:'CHITUBOX / VOXELDANCE TANGO';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.elegoo.com/products/elegoo-mars-4-9k-resin-3d-printer';
     Notes:'Tela 7" 9K, pixel 18 um.'),
    (Brand:'Elegoo';Model:'Saturn 2';Code:'Saturn 2';ResX:7680;ResY:4320;
     X:218.88;Y:123.12;Z:250;ScreenInch:10;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'ctb';Workflow:'CHITUBOX';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.elegoo.com/products/elegoo-saturn-2-8k-10-inches-mono-lcd-3d-printer';
     Notes:'Tela 10" 8K, pixel 28,5 um.'),
    (Brand:'Elegoo';Model:'Saturn 3';Code:'Saturn 3';ResX:11520;ResY:5120;
     X:218.88;Y:122.88;Z:250;ScreenInch:10;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'goo';Workflow:'CHITUBOX / VOXELDANCE TANGO';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.elegoo.com/products/elegoo-saturn-3-12k-resin-3d-printer';
     Notes:'Tela 10" 12K, pixel 19 x 24 um.'),
    (Brand:'Elegoo';Model:'Saturn 4 Ultra';Code:'Saturn 4 Ultra';ResX:11520;ResY:5120;
     X:218.88;Y:122.88;Z:220;ScreenInch:10;Wavelength:405;MinLayer:0.01;MaxLayer:0.2;
     MirrorX:False;NativeFormat:'goo';Workflow:'CHITUBOX / VOXELDANCE TANGO';Link:rlSdcpWS;
     Exposure:2.0;BottomExposure:25;BottomLayers:4;LiftHeight:6;LiftSpeed:90;RetractSpeed:180;
     SourceURL:'https://www.elegoo.com/products/saturn-4-ultra-resin-3d-printer';
     Notes:'Tela 10" 12K, pixel 19 x 24 um; tanque inclinavel e aquecimento.'),
    { ---------------- Anycubic ---------------- }
    (Brand:'Anycubic';Model:'Photon Mono 2';Code:'Photon Mono 2';ResX:4096;ResY:2560;
     X:143.36;Y:89.6;Z:165;ScreenInch:6.6;Wavelength:405;MinLayer:0.01;MaxLayer:0.15;
     MirrorX:False;NativeFormat:'pwma';Workflow:'Anycubic Photon Workshop';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.anycubic.com/products/photon-mono-2';
     Notes:'Tela 6,6" 4K+, pixel 35 um.'),
    (Brand:'Anycubic';Model:'Photon Mono X 6K';Code:'Photon Mono X 6K';ResX:5760;ResY:3600;
     X:195.84;Y:122.4;Z:245;ScreenInch:9.25;Wavelength:405;MinLayer:0.01;MaxLayer:0.15;
     MirrorX:False;NativeFormat:'pwmb';Workflow:'Anycubic Photon Workshop';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://www.anycubic.com/products/photon-mono-x-6k';
     Notes:'Tela 9,25" 6K, pixel 34 um.'),
    (Brand:'Anycubic';Model:'Photon Mono M5s';Code:'Photon Mono M5s';ResX:11520;ResY:5120;
     X:218.88;Y:122.88;Z:200;ScreenInch:10.1;Wavelength:405;MinLayer:0.01;MaxLayer:0.15;
     MirrorX:False;NativeFormat:'pm5s';Workflow:'Anycubic Photon Workshop';Link:rlUSB;
     Exposure:2.0;BottomExposure:25;BottomLayers:4;LiftHeight:6;LiftSpeed:90;RetractSpeed:180;
     SourceURL:'https://www.anycubic.com/products/photon-mono-m5s';
     Notes:'Tela 10,1" 12K, pixel 19 x 24 um; nivelamento automatico.'),
    { ---------------- Phrozen ---------------- }
    (Brand:'Phrozen';Model:'Sonic Mini 8K';Code:'Sonic Mini 8K';ResX:7500;ResY:3240;
     X:165;Y:71.28;Z:180;ScreenInch:7.1;Wavelength:405;MinLayer:0.01;MaxLayer:0.3;
     MirrorX:False;NativeFormat:'ctb';Workflow:'CHITUBOX';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://phrozen3d.com/products/sonic-mini-8k-resin-3d-printer';
     Notes:'Tela 7,1" 8K, pixel 22 um.'),
    (Brand:'Phrozen';Model:'Sonic Mighty 8K';Code:'Sonic Mighty 8K';ResX:7680;ResY:4320;
     X:218.88;Y:123.12;Z:235;ScreenInch:10;Wavelength:405;MinLayer:0.01;MaxLayer:0.3;
     MirrorX:False;NativeFormat:'ctb';Workflow:'CHITUBOX';Link:rlUSB;
     Exposure:2.5;BottomExposure:30;BottomLayers:4;LiftHeight:6;LiftSpeed:60;RetractSpeed:150;
     SourceURL:'https://phrozen3d.com/products/sonic-mighty-8k-resin-3d-printer';
     Notes:'Tela 10" 8K, pixel 28,5 um.'),
    { ---------------- Prusa ---------------- }
    (Brand:'Prusa Research';Model:'Original Prusa SL1S SPEED';Code:'SL1S';ResX:2560;ResY:1620;
     X:127;Y:80;Z:150;ScreenInch:5.96;Wavelength:405;MinLayer:0.025;MaxLayer:0.1;
     MirrorX:False;NativeFormat:'sl1s';Workflow:'PrusaSlicer';Link:rlPrusaLink;
     Exposure:2.0;BottomExposure:20;BottomLayers:4;LiftHeight:4;LiftSpeed:120;RetractSpeed:240;
     SourceURL:'https://www.prusa3d.com/product/original-prusa-sl1s-speed-3d-printer/';
     Notes:'Tela 5,96" 2,5K; tanque com mecanismo de inclinacao (tilt) no lugar de elevacao longa.')
  );

  RESIN_MATERIAL_COUNT = 6;
  RESIN_MATERIALS: array[0..RESIN_MATERIAL_COUNT - 1] of TResinMaterial = (
    (Name:'Resina padrao (Standard)';Density:1.10;ExposureFactor:1.0;BottomFactor:1.0;LightOffDelay:1.0;
     PricePerLiter:180;Notes:'Base de calibracao do catalogo.'),
    (Name:'ABS-Like';Density:1.10;ExposureFactor:1.2;BottomFactor:1.15;LightOffDelay:1.0;
     PricePerLiter:220;Notes:'Mais tenaz; cura mais lenta que a padrao.'),
    (Name:'Lavavel em agua (Water-Washable)';Density:1.10;ExposureFactor:1.0;BottomFactor:1.0;LightOffDelay:1.0;
     PricePerLiter:200;Notes:'Lavar em agua; secar antes da pos-cura.'),
    (Name:'Vegetal (Plant-Based)';Density:1.10;ExposureFactor:1.1;BottomFactor:1.1;LightOffDelay:1.0;
     PricePerLiter:220;Notes:'Baixo odor.'),
    (Name:'Tenaz / Engenharia (Tough)';Density:1.15;ExposureFactor:1.4;BottomFactor:1.3;LightOffDelay:1.5;
     PricePerLiter:320;Notes:'Mais viscosa: aumente a espera com luz apagada.'),
    (Name:'Alta resolucao 8K';Density:1.10;ExposureFactor:0.9;BottomFactor:0.9;LightOffDelay:1.0;
     PricePerLiter:240;Notes:'Pigmento fino para telas de pixel pequeno.')
  );

procedure GetResinBrands(AList: TStrings);
procedure GetResinModels(const ABrand: string; AList: TStrings);
{ marca + modelo sem diferenca de maiusculas, espacos ou hifens; aceita o
  codigo interno (CL-60) como modelo. -1 = nao achou }
function FindResinModel(const ABrand, AModel: string): Integer;
function ResinPixelX(const M: TResinModel): Double;   { mm }
function ResinPixelY(const M: TResinModel): Double;   { mm }
function ResinModelSummary(const M: TResinModel): string;
procedure GetResinMaterials(AList: TStrings);
function FindResinMaterial(const AName: string): Integer;
function ResinLinkFromId(const AId: string; Def: TResinLink): TResinLink;

implementation

function ResinLinkFromId(const AId: string; Def: TResinLink): TResinLink;
var L: TResinLink;
begin
  for L := Low(TResinLink) to High(TResinLink) do
    if SameText(RESIN_LINK_IDS[L], Trim(AId)) then Exit(L);
  Result := Def;
end;

function Norm(const S: string): string;
var I: Integer; C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := LowerCase(S[I]);
    if C in ['a'..'z', '0'..'9'] then Result := Result + C;
  end;
end;

procedure GetResinBrands(AList: TStrings);
var I: Integer;
begin
  AList.Clear;
  for I := 0 to RESIN_MODEL_COUNT - 1 do
    if AList.IndexOf(RESIN_MODELS[I].Brand) < 0 then AList.Add(RESIN_MODELS[I].Brand);
end;

procedure GetResinModels(const ABrand: string; AList: TStrings);
var I: Integer;
begin
  AList.Clear;
  for I := 0 to RESIN_MODEL_COUNT - 1 do
    if (ABrand = '') or SameText(RESIN_MODELS[I].Brand, ABrand) then
      AList.Add(RESIN_MODELS[I].Model);
end;

function FindResinModel(const ABrand, AModel: string): Integer;
var I: Integer; B, M, CB: string;
begin
  B := Norm(ABrand); M := Norm(AModel);
  if M = '' then Exit(-1);
  for I := 0 to RESIN_MODEL_COUNT - 1 do
  begin
    CB := Norm(RESIN_MODELS[I].Brand);
    if (B <> '') and (Pos(B, CB) = 0) and (Pos(CB, B) = 0) then Continue;
    if (M = Norm(RESIN_MODELS[I].Model)) or (M = Norm(RESIN_MODELS[I].Code)) or
       (M = CB + Norm(RESIN_MODELS[I].Model)) then Exit(I);
  end;
  Result := -1;
end;

function ResinPixelX(const M: TResinModel): Double;
begin
  Result := M.X / Max(1, M.ResX);
end;

function ResinPixelY(const M: TResinModel): Double;
begin
  Result := M.Y / Max(1, M.ResY);
end;

function ResinModelSummary(const M: TResinModel): string;
var FS: TFormatSettings;
begin
  FS := DefaultFormatSettings; FS.DecimalSeparator := ',';
  Result := Format('%s %s: tela %.2f" %d x %d px (pixel %.1f x %.1f um), area %.2f x %.2f x %.0f mm, %d nm. ' +
    'Arquivo da impressora: .%s (%s). Envio: %s.',
    [M.Brand, M.Model, M.ScreenInch, M.ResX, M.ResY, ResinPixelX(M) * 1000, ResinPixelY(M) * 1000,
     M.X, M.Y, M.Z, M.Wavelength, M.NativeFormat, M.Workflow, RESIN_LINK_NAMES[M.Link]], FS);
end;

procedure GetResinMaterials(AList: TStrings);
var I: Integer;
begin
  AList.Clear;
  for I := 0 to RESIN_MATERIAL_COUNT - 1 do AList.Add(RESIN_MATERIALS[I].Name);
end;

function FindResinMaterial(const AName: string): Integer;
var I: Integer;
begin
  for I := 0 to RESIN_MATERIAL_COUNT - 1 do
    if SameText(RESIN_MATERIALS[I].Name, AName) then Exit(I);
  Result := -1;
end;

end.
