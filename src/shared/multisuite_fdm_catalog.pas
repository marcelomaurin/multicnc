unit multisuite_fdm_catalog;
{$mode objfpc}{$H+}
interface
{ Manufacturer specifications; verification date is recorded per model. FDM/FFF only.
  Catalog presence is not a tested firmware or transport implementation.
  MaxSpeed=0 means not recorded, never zero feed. See docs/CATALOGO_IMPRESSORAS_FDM.md. }
type
  TFDMExtruder = (fdeDirect, fdeBowden);
  TFDMModel = record
    Brand, Model: string;
    X,Y,Z,Nozzle,Filament: Double;
    MaxHotend,MaxBed,MaxSpeed: Integer;
    Workflow,SourceURL,Notes: string;
    Extruder: TFDMExtruder;
    MaxTravelSpeed: Integer;
    VerifiedOn: string;
  end;
const
  FDM_RESEARCH_DATE = '2026-11-01';
  FDM_MODEL_COUNT = 24;
  FDM_MODELS: array[0..FDM_MODEL_COUNT-1] of TFDMModel = (
    (Brand:'Creality';Model:'K2';X:260;Y:260;Z:260;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:600;Workflow:'Creality Print';
     SourceURL:'https://www.creality.com/es/support/k2-series-3d-printer';
     Notes:'Wi-Fi / USB; CFS opcional.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-10-15'),
    (Brand:'Creality';Model:'K2 Pro';X:300;Y:300;Z:300;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:110;MaxSpeed:600;Workflow:'Creality Print';
     SourceURL:'https://www.creality.com/support/k2-series';
     Notes:'Camara aquecida ate 60 C; Wi-Fi / LAN / USB.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-10-15'),
    (Brand:'Creality';Model:'K2 Plus';X:350;Y:350;Z:350;Nozzle:0.4;Filament:1.75;
     MaxHotend:350;MaxBed:120;MaxSpeed:600;Workflow:'Creality Print';
     SourceURL:'https://www.creality.com/products/creality-k2-plus-cfs-combo';
     Notes:'Camara aquecida ate 60 C; CFS opcional. Limite publicado de 350 C nao altera o teto do controlador.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-10-15'),
    (Brand:'Creality';Model:'K1C';X:220;Y:220;Z:250;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:600;Workflow:'Creality Print';
     SourceURL:'https://www.creality.com/products/k1c-carbon-3d-printer';
     Notes:'CoreXY; bico resistente a abrasao; USB / LAN / Creality Cloud.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-10-15'),
    (Brand:'Bambu Lab';Model:'A1 mini';X:180;Y:180;Z:180;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:80;MaxSpeed:500;Workflow:'Bambu Studio';
     SourceURL:'https://us.store.bambulab.com/products/a1-mini?id=543566369394393101';
     Notes:'AMS lite opcional; mesa ate 80 C.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-10-15'),
    (Brand:'Bambu Lab';Model:'A1';X:256;Y:256;Z:256;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:500;Workflow:'Bambu Studio';
     SourceURL:'https://us.store.bambulab.com/products/a1?variant=41583355232392';
     Notes:'AMS lite opcional; Wi-Fi / microSD.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-10-15'),
    (Brand:'Bambu Lab';Model:'P1S';X:256;Y:256;Z:256;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:500;Workflow:'Bambu Studio';
     SourceURL:'https://us.store.bambulab.com/products/p1s?id=583855874739507213';
     Notes:'CoreXY fechada; AMS opcional; considerar area de exclusao do cortador no perfil oficial.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-10-15'),
    (Brand:'Bambu Lab';Model:'X1 Carbon';X:256;Y:256;Z:256;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:110;MaxSpeed:500;Workflow:'Bambu Studio';
     SourceURL:'https://public-cdn.bambulab.com/store/bambulab-X1-carbon-tech-specs.pdf?v=20250715085516';
     Notes:'Mesa: 110 C em 220 V, 120 C em 110 V; catalogo usa 110 C. Area de exclusao deve vir do perfil oficial.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-10-15'),
    (Brand:'Prusa Research';Model:'Original Prusa MK4S';X:250;Y:210;Z:220;Nozzle:0.4;Filament:1.75;
     MaxHotend:290;MaxBed:120;MaxSpeed:0;Workflow:'PrusaSlicer';
     SourceURL:'https://www.prusa3d.com/product/original-prusa-mk4s-3d-printer-7/?gQT=2';
     Notes:'Nextruder; bico CHT de alto fluxo; velocidade maxima nao cadastrada sem valor de referencia comparavel.';Extruder:fdeDirect;MaxTravelSpeed:0;VerifiedOn:'2026-10-15'),
    (Brand:'Elegoo';Model:'Neptune 4 Pro';X:225;Y:225;Z:265;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:110;MaxSpeed:500;Workflow:'Elegoo Cura / perfil Klipper oficial';
     SourceURL:'https://www.elegoo.com/en-gb/products/elegoo-neptune-4-pro-fdm-3d-printer';
     Notes:'Klipper; area util 225 x 225, nao confundir com placa PEI de 235 x 235 mm.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-10-15'),
    (Brand:'Anycubic';Model:'Kobra 3 V2';X:255;Y:255;Z:260;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:110;MaxSpeed:600;Workflow:'Anycubic Slicer Next';
     SourceURL:'https://www.anycubic.com/en/kobra-3-v2-combo';
     Notes:'Kobra OS; LeviQ 3.0; ACE Pro opcional. Nao confundir com a Kobra 3 original.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-10-15') ,
    (Brand:'Creality';Model:'Ender-3 V3 KE';X:220;Y:220;Z:240;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:500;Workflow:'Creality Print';
     SourceURL:'https://www.creality.com/compare/compare-ender-3-v3-series';
     Notes:'Creality OS (Klipper); altura util 240 mm, nao 250 mm.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-11-01'),
    (Brand:'Sovol';Model:'SV06';X:220;Y:220;Z:250;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:0;Workflow:'Cura / perfil Sovol';
     SourceURL:'https://www.sovol.tech/products/sovol-sv06-3d-printer';
     Notes:'Marlin; velocidade recomendada ate 80 mm/s; maxima nao publicada. Placa fisica 235 mm, area util 220 mm.';Extruder:fdeDirect;MaxTravelSpeed:0;VerifiedOn:'2026-11-01'),
    (Brand:'Sovol';Model:'SV06 Plus';X:300;Y:300;Z:340;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:0;Workflow:'Cura / perfil Sovol';
     SourceURL:'https://www.sovol.tech/products/sovol-sv06plus-3d-printer';
     Notes:'Marlin; velocidade recomendada ate 150 mm/s; maxima nao cadastrada.';Extruder:fdeDirect;MaxTravelSpeed:0;VerifiedOn:'2026-11-01'),
    (Brand:'Sovol';Model:'SV07 Plus';X:300;Y:300;Z:350;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:500;Workflow:'OrcaSlicer / perfil Klipper Sovol';
     SourceURL:'https://www.sovol3d.com/blogs/news/sovol-sv07-vs-sv07-plus-comparison';
     Notes:'Klipper; 500 mm/s anunciados, 250 mm/s recomendados no manual; mesa 100 C.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-11-01'),
    (Brand:'QIDI';Model:'Q1 Pro';X:245;Y:245;Z:240;Nozzle:0.4;Filament:1.75;
     MaxHotend:350;MaxBed:120;MaxSpeed:600;Workflow:'QIDI Slicer / QIDI Studio';
     SourceURL:'https://us.qidi3d.com/products/q1-pro-3d-printer';
     Notes:'Camara ate 60 C; limite publicado de 350 C nao eleva o teto do controlador.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-11-01'),
    (Brand:'QIDI';Model:'Plus4';X:305;Y:305;Z:280;Nozzle:0.4;Filament:1.75;
     MaxHotend:370;MaxBed:120;MaxSpeed:600;Workflow:'QIDI Studio';
     SourceURL:'https://us.qidi3d.com/blogs/news/qidi-3d-printer-comparison';
     Notes:'Camara ate 65 C; limite publicado de 370 C nao eleva o teto do controlador.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-11-01'),
    (Brand:'Flashforge';Model:'Adventurer 5M';X:220;Y:220;Z:220;Nozzle:0.4;Filament:1.75;
     MaxHotend:280;MaxBed:110;MaxSpeed:0;Workflow:'Orca-Flashforge / FlashPrint';
     SourceURL:'https://en.fss.flashforge.com/10000/software/3e6cd3b54f2c29a7a662c8f397e1ecc6.pdf';
     Notes:'600 mm/s e velocidade de deslocamento, nao velocidade de impressao garantida; modelo aberto.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-11-01'),
    (Brand:'Flashforge';Model:'Adventurer 5M Pro';X:220;Y:220;Z:220;Nozzle:0.4;Filament:1.75;
     MaxHotend:280;MaxBed:110;MaxSpeed:0;Workflow:'Orca-Flashforge / FlashPrint';
     SourceURL:'https://en.fss.flashforge.com/10000/software/3e6cd3b54f2c29a7a662c8f397e1ecc6.pdf';
     Notes:'Modelo fechado; 600 mm/s e velocidade maxima de deslocamento.';Extruder:fdeDirect;MaxTravelSpeed:600;VerifiedOn:'2026-11-01'),
    (Brand:'UltiMaker';Model:'S5';X:330;Y:240;Z:300;Nozzle:0.4;Filament:2.85;
     MaxHotend:280;MaxBed:140;MaxSpeed:0;Workflow:'UltiMaker Cura';
     SourceURL:'https://ultimaker.com/3d-printers/s-series/ultimaker-s5/';
     Notes:'Duas extrusoras Bowden, filamento 2,85 mm; usar areas de exclusao e print cores do perfil oficial.';Extruder:fdeBowden;MaxTravelSpeed:0;VerifiedOn:'2026-11-01'),
    (Brand:'UltiMaker';Model:'S7';X:330;Y:240;Z:300;Nozzle:0.4;Filament:2.85;
     MaxHotend:280;MaxBed:140;MaxSpeed:0;Workflow:'UltiMaker Cura';
     SourceURL:'https://um-support-files.ultimaker.com/manuals/user-manual/S7/PT-UltiMaker-S7-V1.2.pdf';
     Notes:'Duas extrusoras Bowden, filamento 2,85 mm; base flexivel ate 140 C; perfil oficial necessario.';Extruder:fdeBowden;MaxTravelSpeed:0;VerifiedOn:'2026-11-01'),
    (Brand:'Raise3D';Model:'E2';X:330;Y:240;Z:240;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:110;MaxSpeed:0;Workflow:'ideaMaker';
     SourceURL:'https://www.raise3d.com/public/media/2023/06/Raise3D_E2-Technical-Specifications_V3.0.pdf';
     Notes:'IDEX: volume de uma extrusora; com duas, X util 295 mm. 150 mm/s e deslocamento.';Extruder:fdeDirect;MaxTravelSpeed:150;VerifiedOn:'2026-11-01'),
    (Brand:'Raise3D';Model:'Pro3';X:300;Y:300;Z:300;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:120;MaxSpeed:0;Workflow:'ideaMaker';
     SourceURL:'https://www.raise3d.com/pro3-series/';
     Notes:'Volume de uma extrusora; com duas, X util 255 mm. 150 mm/s e deslocamento.';Extruder:fdeDirect;MaxTravelSpeed:150;VerifiedOn:'2026-11-01'),
    (Brand:'Bambu Lab';Model:'P1P';X:256;Y:256;Z:256;Nozzle:0.4;Filament:1.75;
     MaxHotend:300;MaxBed:100;MaxSpeed:500;Workflow:'Bambu Studio';
     SourceURL:'https://public-cdn.bambulab.com/store/bambulab-P1P-tech-specs.pdf';
     Notes:'CoreXY aberta; respeitar area de exclusao do cortador no perfil oficial.';Extruder:fdeDirect;MaxTravelSpeed:500;VerifiedOn:'2026-11-01')
  );
implementation
end.
