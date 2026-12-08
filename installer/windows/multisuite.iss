#ifndef MyAppName
  #define MyAppName "MultiSuite Bandeja"
#endif
#include "..\..\dist\version.iss"
#ifndef SetupSeq
  #define SetupSeq "020"
#endif
#ifndef MyAppPublisher
  #define MyAppPublisher "Maurinsoft"
#endif
#ifndef MyAppExeName
  #define MyAppExeName "multisuite_tray.exe"
#endif
#ifndef OutputExeName
  #define OutputExeName "setup_multcnc_" + SetupSeq
#endif

[Setup]
AppId={{A9D52D62-2B20-4A38-A44B-6A975EF41F9D}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
VersionInfoVersion={#MyBinaryVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\MultiSuite
DefaultGroupName=MultiSuite
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename={#OutputExeName}
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
WizardStyle=modern
WizardImageFile=..\..\dist\installer-images\welcome.bmp
WizardSizePercent=120
UninstallDisplayIcon={app}\multisuite_tray.exe
CloseApplications=yes
ChangesAssociations=yes

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Types]
Name: "full"; Description: "Instalacao Completa (Instalar todas as ferramentas)"
Name: "compact"; Description: "Instalacao Basica (MultiCNC, SimuCNC e MultiSuite Bandeja)"
Name: "custom"; Description: "Instalacao Personalizada (Escolher as ferramentas desejadas)"; Flags: iscustom

[Components]
Name: "tools"; Description: "Ferramentas do MultiSuite"; Types: full compact custom; Flags: fixed
Name: "tools\multicnc"; Description: "MultiCNC - Controle de Maquinas CNC (GRBL, Marlin, Simulador)"; Types: full compact custom
Name: "tools\tray"; Description: "MultiSuite Bandeja - Ferramentas ao lado do relogio"; Types: full compact custom
Name: "tools\simucnc"; Description: "SimuCNC - Simulador de maquina (impressora, router e laser) com porta serial virtual"; Types: full compact custom; Flags: fixed
Name: "tools\multiproject"; Description: "MultiProject - Gestao de Projetos Mecanicos e Eletronicos (tarefas, grafo, Gantt)"; Types: full custom
Name: "tools\multicad"; Description: "MultiCAD - Modelagem e Desenho CAD 2D/3D"; Types: full custom
Name: "tools\multiassembly"; Description: "MultiAssembly - Montagem Eletromecanica"; Types: full custom
Name: "tools\multiphysics"; Description: "MultiPhysics - Simulacao Fisica, Termica e Dinamica"; Types: full custom
Name: "tools\multicam"; Description: "MultiCAM - CAM e Simulacao CNC Router"; Types: full custom
Name: "tools\multislicer"; Description: "MultiSlicer - Fatiador para Impressao 3D"; Types: full custom
Name: "tools\makepcb"; Description: "MakePCB - Projeto de Placas do Zero (Gerber/Excellon)"; Types: full custom
Name: "tools\makerouter"; Description: "MakeRouter - Projeto e usinagem de madeira na CNC Router"; Types: full custom
Name: "tools\routerpcb"; Description: "RouterPCB - Fresagem de PCB na CNC Router (isolacao, furacao, recorte, nivelamento)"; Types: full custom
Name: "tools\laserpcb"; Description: "LaserPCB - Preparacao e Gravacao de PCB a Laser"; Types: full custom
Name: "tools\laserart"; Description: "LaserArt - Vetorizacao e Gravacao de Imagens a Laser"; Types: full custom
Name: "extra"; Description: "Recursos Complementares"; Types: full compact custom
Name: "extra\docs"; Description: "Documentacao e Manuais do Sistema (atalhos na Area de Trabalho)"; Types: full compact custom

[Dirs]
Name: "{userdocs}\MultiSuite Projects"

[Files]
Source: "..\..\installer\windows\multisuite_updater.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\installer\windows\calculix_manager.ps1"; DestDir: "{app}\solvers"; Components: tools\multiphysics; Flags: ignoreversion
Source: "..\..\installer\windows\calculix_catalog.json"; DestDir: "{app}\solvers"; Components: tools\multiphysics; Flags: ignoreversion
Source: "..\..\dist\app\qa-tests.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\app\multicnc.exe"; DestDir: "{app}"; Components: tools\multicnc; Flags: ignoreversion
Source: "..\..\dist\app\multisuite_tray.exe"; DestDir: "{app}"; Components: tools\tray; Flags: ignoreversion
Source: "..\..\dist\app\SimuCNC.exe"; DestDir: "{app}"; Components: tools\simucnc; Flags: ignoreversion
Source: "..\..\dist\app\multiproject.exe"; DestDir: "{app}"; Components: tools\multiproject; Flags: ignoreversion
Source: "..\..\dist\app\models\multiproject\*"; DestDir: "{app}\models\multiproject"; Components: tools\multiproject; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\dist\app\multicad.exe"; DestDir: "{app}"; Components: tools\multicad; Flags: ignoreversion
Source: "..\..\dist\app\mcad_occt.dll"; DestDir: "{app}"; Components: tools\multicad; Flags: ignoreversion
Source: "..\..\dist\app\multiassembly.exe"; DestDir: "{app}"; Components: tools\multiassembly; Flags: ignoreversion
Source: "..\..\dist\app\models\components\mec\*"; DestDir: "{app}\models\components\mec"; Components: tools\multiassembly; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\dist\app\multiphysics.exe"; DestDir: "{app}"; Components: tools\multiphysics; Flags: ignoreversion
Source: "..\..\dist\app\multicam.exe"; DestDir: "{app}"; Components: tools\multicam; Flags: ignoreversion
Source: "..\..\dist\app\multislicer.exe"; DestDir: "{app}"; Components: tools\multislicer; Flags: ignoreversion
Source: "..\..\dist\app\makepcb.exe"; DestDir: "{app}"; Components: tools\makepcb; Flags: ignoreversion
Source: "..\..\dist\app\makerouter.exe"; DestDir: "{app}"; Components: tools\makerouter; Flags: ignoreversion
Source: "..\..\dist\app\routerpcb.exe"; DestDir: "{app}"; Components: tools\routerpcb; Flags: ignoreversion
Source: "..\..\dist\app\laserpcb.exe"; DestDir: "{app}"; Components: tools\laserpcb; Flags: ignoreversion
Source: "..\..\dist\app\laserart.exe"; DestDir: "{app}"; Components: tools\laserart; Flags: ignoreversion
Source: "..\..\dist\app\documentation\*"; DestDir: "{app}\documentation"; Components: extra\docs; Flags: ignoreversion recursesubdirs createallsubdirs

Source: "..\..\dist\app\build-manifest.json"; DestDir: "{app}"; Flags: ignoreversion

Source: "..\..\dist\installer-images\slide*.bmp"; Flags: dontcopy

[Tasks]
Name: "calculix_install"; Description: "Baixar e instalar CalculiX usando manifesto confiavel selecionado pelo usuario"; GroupDescription: "Motores de simulacao:"; Components: tools\multiphysics; Flags: unchecked
Name: "calculix_status"; Description: "Verificar o estado do CalculiX apos instalar o MultiPhysics (nao baixa sem manifesto confiavel)"; GroupDescription: "Motores de simulacao:"; Components: tools\multiphysics; Flags: unchecked
Name: "autoupdate"; Description: "Verificar atualizacoes automaticamente ao iniciar o Windows"; GroupDescription: "Atualizacoes:"; Flags: checkedonce
Name: "desktopicon_tray"; Description: "Criar atalho da bandeja na area de trabalho"; GroupDescription: "Atalhos da Area de Trabalho:"; Components: tools\tray; Flags: unchecked
Name: "desktopicon_cnc"; Description: "Criar atalho do MultiCNC na area de trabalho"; GroupDescription: "Atalhos da Area de Trabalho:"; Components: tools\multicnc; Flags: unchecked
Name: "trayautostart"; Description: "Iniciar a MultiSuite Bandeja com o Windows"; GroupDescription: "Bandeja:"; Components: tools\tray; Flags: checkedonce


[InstallDelete]
Type: files; Name: "{app}\multipcb.exe"
Type: files; Name: "{autoprograms}\MultiSuite\MultiPCB.lnk"
Type: files; Name: "{app}\multisuite.exe"
Type: files; Name: "{app}\multisuite_test_center.exe"
Type: files; Name: "{autoprograms}\MultiSuite\Central de Testes.lnk"
Type: files; Name: "{autoprograms}\MultiSuite\MultiSuite.lnk"
Type: files; Name: "{autodesktop}\MultiSuite.lnk"

[Icons]
Name: "{autodesktop}\MultiSuite Bandeja"; Filename: "{app}\multisuite_tray.exe"; Tasks: desktopicon_tray; Components: tools\tray
Name: "{autoprograms}\MultiSuite\MultiCNC"; Filename: "{app}\multicnc.exe"; Components: tools\multicnc
Name: "{autodesktop}\MultiCNC"; Filename: "{app}\multicnc.exe"; Tasks: desktopicon_cnc; Components: tools\multicnc
Name: "{autoprograms}\MultiSuite\MultiSuite Bandeja"; Filename: "{app}\multisuite_tray.exe"; Components: tools\tray
Name: "{autoprograms}\MultiSuite\SimuCNC"; Filename: "{app}\SimuCNC.exe"; Components: tools\simucnc
Name: "{autoprograms}\MultiSuite\MultiProject"; Filename: "{app}\multiproject.exe"; Components: tools\multiproject
Name: "{autoprograms}\MultiSuite\MultiCAD"; Filename: "{app}\multicad.exe"; Components: tools\multicad
Name: "{autoprograms}\MultiSuite\MultiAssembly"; Filename: "{app}\multiassembly.exe"; Components: tools\multiassembly
Name: "{autoprograms}\MultiSuite\MultiPhysics"; Filename: "{app}\multiphysics.exe"; Components: tools\multiphysics
Name: "{autoprograms}\MultiSuite\MultiCAM"; Filename: "{app}\multicam.exe"; Components: tools\multicam
Name: "{autoprograms}\MultiSuite\MultiSlicer"; Filename: "{app}\multislicer.exe"; Components: tools\multislicer
Name: "{autoprograms}\MultiSuite\MakePCB"; Filename: "{app}\makepcb.exe"; Components: tools\makepcb
Name: "{autoprograms}\MultiSuite\MakeRouter"; Filename: "{app}\makerouter.exe"; Components: tools\makerouter
Name: "{autoprograms}\MultiSuite\RouterPCB"; Filename: "{app}\routerpcb.exe"; Components: tools\routerpcb
Name: "{autoprograms}\MultiSuite\LaserPCB"; Filename: "{app}\laserpcb.exe"; Components: tools\laserpcb
Name: "{autoprograms}\MultiSuite\LaserArt"; Filename: "{app}\laserart.exe"; Components: tools\laserart

; Documentacao disponivel na Area de Trabalho quando o componente e instalado.
Name: "{autodesktop}\Documentacao MultiSuite\Abrir documentacao"; Filename: "{app}\documentation\docs\index.html"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual MultiCAD 0.0.8.4"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_MultiCAD_0.0.8.4_PT-BR.pdf"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual MultiCNC 0.1.0.3"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_MultiCNC_0.1.0.3_PT-BR.pdf"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual LaserArt 0.02.1"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_LaserArt_0.02.1_PT-BR.pdf"; Components: extra\docs

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "MultiSuiteUpdater"; ValueData: """{sys}\WindowsPowerShell\v1.0\powershell.exe"" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File ""{app}\multisuite_updater.ps1"" -InstalledVersion ""{#MyAppVersion}"""; Flags: uninsdeletevalue; Tasks: autoupdate
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "MultiSuiteTray"; ValueData: """{app}\multisuite_tray.exe"" --tray"; Flags: uninsdeletevalue; Tasks: trayautostart; Components: tools\tray

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ""{app}\solvers\calculix_manager.ps1"" -Action Install -ManifestPath ""{code:GetCalculixManifest}"""; Description: "Baixar e instalar CalculiX (SHA-256 obrigatorio)"; Flags: runhidden waituntilterminated; Tasks: calculix_install; Components: tools\multiphysics; Check: HasCalculixManifest
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ""{app}\solvers\calculix_manager.ps1"" -Action Status"; Description: "Verificar instalacao gerenciada do CalculiX"; Flags: postinstall skipifsilent; Tasks: calculix_status; Components: tools\multiphysics
Filename: "{app}\multisuite_tray.exe"; Parameters: "--tray"; Description: "Iniciar a MultiSuite Bandeja"; Flags: nowait postinstall skipifsilent; Components: tools\tray

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/im multisuite_tray.exe /f"; Flags: runhidden; RunOnceId: "FecharBandeja"; Components: tools\tray

[Code]
var
  ProjectImage: TBitmapImage;
  ProjectCaption: TNewStaticText;
  CurrentSlide: Integer;
  CalculixManifestPage: TInputFileWizardPage;

function GetCalculixManifest(Param: String): String;
begin
  Result := CalculixManifestPage.Values[0];
end;

function HasCalculixManifest: Boolean;
begin
  Result := FileExists(GetCalculixManifest(''));
end;

{ A pagina do manifesto so aparece quando a tarefa de baixar o CalculiX
  foi marcada; sem ela a instalacao segue direto. }
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = CalculixManifestPage.ID) and not WizardIsTaskSelected('calculix_install');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = CalculixManifestPage.ID) and WizardIsTaskSelected('calculix_install') then
  begin
    if not HasCalculixManifest then
    begin
      MsgBox('Selecione um manifesto JSON confiavel para baixar o CalculiX. Sem ele, desmarque a tarefa de instalacao do CalculiX.', mbError, MB_OK);
      Result := False;
    end;
  end;
end;

procedure ShowProjectSlide(Index: Integer);
var
  Caption: String;
begin
  if Index = CurrentSlide then Exit;
  CurrentSlide := Index;
  ProjectImage.Bitmap.LoadFromFile(ExpandConstant('{tmp}\slide' + IntToStr(Index) + '.bmp'));
  case Index of
    0: Caption := 'MultiCNC - Controle de routers, lasers e impressoras 3D';
    1: Caption := 'MakePCB - Do projeto da placa aos arquivos de fabricacao';
    2: Caption := 'MakeRouter - Projeto e usinagem de madeira';
    3: Caption := 'SimuCNC - Simulacao da maquina antes da fabricacao';
    4: Caption := 'LaserPCB - Placas, componentes compartilhados e preparacao a laser';
    5: Caption := 'LaserArt - Desenhos, vetores e gravacao a laser';
    6: Caption := 'MultiSlicer 0.1.0.2 - Fatiamento para impressoras de filamento e de resina';
  end;
  ProjectCaption.Caption := Caption;
end;

procedure InitializeWizard;
var
  I, ImageTop: Integer;
begin
  CalculixManifestPage := CreateInputFilePage(wpSelectTasks, 'Pacote CalculiX',
    'Manifesto de versao confiavel',
    'Para instalar CalculiX, escolha um manifesto JSON que contenha versao, URL HTTPS, SHA-256 e caminho do executavel. O download nao ocorre sem sua escolha explicita.');
  CalculixManifestPage.Add('Manifesto JSON:', 'JSON files|*.json|All files|*.*', '.json');
  for I := 0 to 6 do
    ExtractTemporaryFile('slide' + IntToStr(I) + '.bmp');
  CurrentSlide := -1;
  ImageTop := WizardForm.ProgressGauge.Top + WizardForm.ProgressGauge.Height + ScaleY(18);
  ProjectImage := TBitmapImage.Create(WizardForm);
  ProjectImage.Parent := WizardForm.InstallingPage;
  ProjectImage.SetBounds(0, ImageTop, WizardForm.InstallingPage.ClientWidth,
    WizardForm.InstallingPage.ClientHeight - ImageTop - ScaleY(24));
  ProjectImage.Stretch := True;
  ProjectCaption := TNewStaticText.Create(WizardForm);
  ProjectCaption.Parent := WizardForm.InstallingPage;
  ProjectCaption.SetBounds(0, ProjectImage.Top + ProjectImage.Height + ScaleY(4),
    WizardForm.InstallingPage.ClientWidth, ScaleY(20));
  ShowProjectSlide(0);
end;

procedure CurInstallProgressChanged(CurProgress, MaxProgress: Integer);
var
  Slide: Integer;
begin
  if MaxProgress <= 0 then Exit;
  Slide := Trunc((CurProgress * 1.0 / MaxProgress) * 7);
  if Slide > 6 then Slide := 6;
  ShowProjectSlide(Slide);
end;
