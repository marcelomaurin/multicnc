#ifndef MyAppName
  #define MyAppName "MultiSuite Bandeja"
#endif
#include "..\..\dist\version.iss"
#ifndef SetupSeq
  #define SetupSeq ReadIni("..\VERSION.ini", "Version", "SetupSeq", "034")
#endif
#ifndef MyAppPublisher
  #define MyAppPublisher ReadIni("..\VERSION.ini", "Version", "AppPublisher", "Maurinsoft")
#endif
#ifndef MyAppExeName
  #define MyAppExeName "multisuite_tray.exe"
#endif
#ifndef CalculixVersion
; versao aprovada (com SHA-256) em calculix_catalog.json; build_release.ps1 confere
  #define CalculixVersion "2.23"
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
Name: "tools\multiarm"; Description: "MultiArm - Automacao com Bracos Roboticos (ensino, sequencias e simulacao)"; Types: full custom
Name: "tools\multicad"; Description: "MultiCAD - Modelagem e Desenho CAD 2D/3D"; Types: full custom
Name: "tools\multiscan3d"; Description: "MultiScan3D - Digitalizacao 3D com Kinect e mesa giratoria (o driver do Kinect nao vai junto)"; Types: full custom
Name: "tools\mnote2"; Description: "MNote2 - Editor de programas e de scripts em Pascal do MultiCAD e do MultiArm"; Types: full custom
Name: "tools\multiassembly"; Description: "MultiAssembly - Montagem Eletromecanica"; Types: full custom
Name: "tools\multiphysics"; Description: "MultiPhysics - Simulacao Fisica, Termica e Dinamica"; Types: full custom
Name: "tools\multicam"; Description: "MultiCAM - CAM e Simulacao CNC Router"; Types: full custom
Name: "tools\multislicer"; Description: "MultiSlicer - Fatiador para Impressao 3D"; Types: full custom
Name: "tools\makepcb"; Description: "MakePCB - Projeto de Placas do Zero (Gerber/Excellon)"; Types: full custom
Name: "tools\makerouter"; Description: "MakeRouter - Projeto e usinagem de madeira na CNC Router"; Types: full custom
Name: "tools\routerart"; Description: "RouterArt - Pecas em madeira e relevo 3D para CNC Router"; Types: full custom
Name: "tools\routerpcb"; Description: "RouterPCB - Fresagem de PCB na CNC Router (isolacao, furacao, recorte, nivelamento)"; Types: full custom
Name: "tools\laserpcb"; Description: "LaserPCB - Preparacao e Gravacao de PCB a Laser"; Types: full custom
Name: "tools\laserart"; Description: "LaserArt - Vetorizacao e Gravacao de Imagens a Laser"; Types: full custom
Name: "runtime"; Description: "Runtime de terceiros - complementos (add-ins) que NAO fazem parte do desenvolvimento do MultiSuite"; Types: full custom
Name: "runtime\calculix"; Description: "CalculiX {#CalculixVersion} - solver de elementos finitos usado pelo MultiPhysics (add-in de terceiros, GPL v2; baixado na instalacao, cerca de 26 MB)"; Types: full custom
Name: "extra"; Description: "Recursos Complementares"; Types: full compact custom
Name: "extra\docs"; Description: "Documentacao e Manuais do Sistema (atalhos na Area de Trabalho)"; Types: full compact custom

[Dirs]
Name: "{userdocs}\MultiSuite Projects"

[Files]
Source: "..\..\installer\windows\multisuite_updater.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\installer\windows\calculix_manager.ps1"; DestDir: "{app}\solvers"; Components: tools\multiphysics or runtime\calculix; Flags: ignoreversion
Source: "..\..\installer\windows\calculix_catalog.json"; DestDir: "{app}\solvers"; Components: tools\multiphysics or runtime\calculix; Flags: ignoreversion
; Termos e licencas do add-in CalculiX: copiados para {app}\licenses e mostrados no assistente
Source: "..\..\installer\windows\third_party\calculix\*.txt"; DestDir: "{app}\licenses\CalculiX"; Components: runtime\calculix; Flags: ignoreversion
Source: "..\..\installer\windows\third_party\calculix\*.txt"; Flags: dontcopy
Source: "..\..\dist\app\qa-tests.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\dist\app\multicnc.exe"; DestDir: "{app}"; Components: tools\multicnc; Flags: ignoreversion
Source: "..\..\dist\app\multisuite_tray.exe"; DestDir: "{app}"; Components: tools\tray; Flags: ignoreversion
Source: "..\..\dist\app\SimuCNC.exe"; DestDir: "{app}"; Components: tools\simucnc; Flags: ignoreversion
Source: "..\..\dist\app\multiproject.exe"; DestDir: "{app}"; Components: tools\multiproject; Flags: ignoreversion
; OpenSSL 1.1.1 (64 bits): sem ele o MultiProject nao fala com a IA por HTTPS
Source: "..\..\dist\app\libssl-1_1-x64.dll"; DestDir: "{app}"; Components: tools\multiproject; Flags: ignoreversion
Source: "..\..\dist\app\libcrypto-1_1-x64.dll"; DestDir: "{app}"; Components: tools\multiproject; Flags: ignoreversion
Source: "..\..\installer\windows\third_party\openssl\*.txt"; DestDir: "{app}\licenses\OpenSSL"; Components: tools\multiproject; Flags: ignoreversion
Source: "..\..\dist\app\multiarm.exe"; DestDir: "{app}"; Components: tools\multiarm; Flags: ignoreversion
Source: "..\..\dist\app\multiarmc.exe"; DestDir: "{app}"; Components: tools\multiarm; Flags: ignoreversion
Source: "..\..\dist\app\multiarm\samples\*"; DestDir: "{app}\multiarm\samples"; Components: tools\multiarm; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\dist\app\models\multiproject\*"; DestDir: "{app}\models\multiproject"; Components: tools\multiproject; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\dist\app\multicad.exe"; DestDir: "{app}"; Components: tools\multicad; Flags: ignoreversion
Source: "..\..\dist\app\mcad_occt.dll"; DestDir: "{app}"; Components: tools\multicad; Flags: ignoreversion
; MNote2, ultima versao do git (fetch_mnote2.py). Fica ao lado do multicad.exe, que e onde ele o procura para rodar o script
Source: "..\..\dist\mnote2\*"; Excludes: "\*.con,\db\*"; DestDir: "{app}"; Components: tools\mnote2; Flags: ignoreversion recursesubdirs createallsubdirs
; estes a pessoa muda: atualizar nao apaga a conexao nem o banco dela
Source: "..\..\dist\mnote2\*.con"; DestDir: "{app}"; Components: tools\mnote2; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\..\dist\mnote2\db\*"; DestDir: "{app}\db"; Components: tools\mnote2; Flags: onlyifdoesntexist uninsneveruninstall
Source: "..\..\dist\app\multiscan3d.exe"; DestDir: "{app}"; Components: tools\multiscan3d; Flags: ignoreversion
Source: "..\..\dist\app\multiassembly.exe"; DestDir: "{app}"; Components: tools\multiassembly; Flags: ignoreversion
Source: "..\..\dist\app\models\components\mec\*"; DestDir: "{app}\models\components\mec"; Components: tools\multiassembly; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\dist\app\multiphysics.exe"; DestDir: "{app}"; Components: tools\multiphysics; Flags: ignoreversion
Source: "..\..\dist\app\multicam.exe"; DestDir: "{app}"; Components: tools\multicam; Flags: ignoreversion
Source: "..\..\dist\app\multislicer.exe"; DestDir: "{app}"; Components: tools\multislicer; Flags: ignoreversion
Source: "..\..\dist\app\componentes_pcb.json"; DestDir: "{app}"; Components: tools\makepcb or tools\laserpcb; Flags: ignoreversion
Source: "..\..\dist\app\makepcb.exe"; DestDir: "{app}"; Components: tools\makepcb; Flags: ignoreversion
Source: "..\..\dist\app\makerouter.exe"; DestDir: "{app}"; Components: tools\makerouter; Flags: ignoreversion
Source: "..\..\dist\app\routeart.exe"; DestDir: "{app}"; Components: tools\routerart; Flags: ignoreversion
Source: "..\..\dist\app\routerpcb.exe"; DestDir: "{app}"; Components: tools\routerpcb; Flags: ignoreversion
Source: "..\..\dist\app\laserpcb.exe"; DestDir: "{app}"; Components: tools\laserpcb; Flags: ignoreversion
Source: "..\..\dist\app\laserart.exe"; DestDir: "{app}"; Components: tools\laserart; Flags: ignoreversion
Source: "..\..\dist\app\documentation\*"; DestDir: "{app}\documentation"; Components: extra\docs; Flags: ignoreversion recursesubdirs createallsubdirs

Source: "..\..\dist\app\build-manifest.json"; DestDir: "{app}"; Flags: ignoreversion

Source: "..\..\dist\installer-images\slide*.bmp"; Flags: dontcopy

[Tasks]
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
Name: "{autoprograms}\MultiSuite\MultiArm"; Filename: "{app}\multiarm.exe"; Components: tools\multiarm
Name: "{autoprograms}\MultiSuite\MultiCAD"; Filename: "{app}\multicad.exe"; Components: tools\multicad
Name: "{autoprograms}\MultiSuite\MultiScan3D"; Filename: "{app}\multiscan3d.exe"; Components: tools\multiscan3d
Name: "{autoprograms}\MultiSuite\MNote2"; Filename: "{app}\MNote2.exe"; Components: tools\mnote2
Name: "{autoprograms}\MultiSuite\MultiAssembly"; Filename: "{app}\multiassembly.exe"; Components: tools\multiassembly
Name: "{autoprograms}\MultiSuite\MultiPhysics"; Filename: "{app}\multiphysics.exe"; Components: tools\multiphysics
Name: "{autoprograms}\MultiSuite\MultiCAM"; Filename: "{app}\multicam.exe"; Components: tools\multicam
Name: "{autoprograms}\MultiSuite\MultiSlicer"; Filename: "{app}\multislicer.exe"; Components: tools\multislicer
Name: "{autoprograms}\MultiSuite\MakePCB"; Filename: "{app}\makepcb.exe"; Components: tools\makepcb
Name: "{autoprograms}\MultiSuite\MakeRouter"; Filename: "{app}\makerouter.exe"; Components: tools\makerouter
Name: "{autoprograms}\MultiSuite\RouterArt"; Filename: "{app}\routeart.exe"; Components: tools\routerart
Name: "{autoprograms}\MultiSuite\RouterPCB"; Filename: "{app}\routerpcb.exe"; Components: tools\routerpcb
Name: "{autoprograms}\MultiSuite\LaserPCB"; Filename: "{app}\laserpcb.exe"; Components: tools\laserpcb
Name: "{autoprograms}\MultiSuite\LaserArt"; Filename: "{app}\laserart.exe"; Components: tools\laserart

; Documentacao disponivel na Area de Trabalho quando o componente e instalado.
Name: "{autodesktop}\Documentacao MultiSuite\Abrir documentacao"; Filename: "{app}\documentation\docs\index.html"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual MultiCAD 0.0.8.4"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_MultiCAD_0.0.8.4_PT-BR.pdf"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual MultiCNC 0.1.0.3"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_MultiCNC_0.1.0.3_PT-BR.pdf"; Components: extra\docs
Name: "{autodesktop}\Documentacao MultiSuite\Manual LaserArt 0.02.1"; Filename: "{app}\documentation\docs\Manuals\Manual_do_Usuario_LaserArt_0.02.1_PT-BR.pdf"; Components: extra\docs

[Registry]
; PrivilegesRequired=admin: HKLM aplica autostart para todos os usuarios da maquina (nao so o perfil do admin elevado).
; Nota: enquanto multisuite_updater.ps1 nao tiver assinatura Authenticode, usa -ExecutionPolicy Bypass;
; apos assinar os scripts de release, altere para AllSigned e acrescente -RequireAuthenticode.
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "MultiSuiteUpdater"; ValueData: """{sys}\WindowsPowerShell\v1.0\powershell.exe"" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File ""{app}\multisuite_updater.ps1"" -InstalledVersion ""{#MyAppVersion}"""; Flags: uninsdeletevalue; Tasks: autoupdate
Root: HKLM; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "MultiSuiteTray"; ValueData: """{app}\multisuite_tray.exe"" --tray"; Flags: uninsdeletevalue; Tasks: trayautostart; Components: tools\tray

[Run]
; Versao aprovada no catalogo instalado: URL HTTPS e SHA-256 fixados na release, sem perguntar
; nada ao usuario. runasoriginaluser garante instalacao no perfil LocalAppData do usuario que
; iniciou o instalador (mesmo sob elevacao UAC de conta padrao). Falha de rede nao interrompe a instalacao.
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ""{app}\solvers\calculix_manager.ps1"" -Action Install -Version {#CalculixVersion}"; StatusMsg: "Baixando e conferindo o add-in CalculiX {#CalculixVersion}..."; Flags: runhidden waituntilterminated runasoriginaluser; Components: runtime\calculix
Filename: "{app}\multisuite_tray.exe"; Parameters: "--tray"; Description: "Iniciar a MultiSuite Bandeja"; Flags: nowait postinstall skipifsilent runasoriginaluser; Components: tools\tray

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/im multisuite_tray.exe /f"; Flags: runhidden; RunOnceId: "FecharBandeja"; Components: tools\tray

[Code]
var
  ProjectImage: TBitmapImage;
  ProjectCaption: TNewStaticText;
  CurrentSlide: Integer;
  CalculixTermsPage: TOutputMsgMemoWizardPage;
  CalculixAccept, CalculixRefuse: TNewRadioButton;

{ Termos do add-in CalculiX: so aparecem com o componente marcado; Avancar
  so libera depois do aceite. Recusar = voltar e desmarcar o componente. }
function LoadTermsText: String;
var
  Names: array[0..2] of String;
  I: Integer;
  Part: AnsiString;
begin
  Names[0] := 'AVISO_TERCEIROS.txt';
  Names[1] := 'LICENSE_GPL2.txt';
  Names[2] := 'LICENSE_MINGW.txt';
  Result := '';
  for I := 0 to 2 do
  begin
    ExtractTemporaryFile(Names[I]);
    if LoadStringFromFile(ExpandConstant('{tmp}\' + Names[I]), Part) then
    begin
      if I > 0 then
        Result := Result + #13#10 + '==================== ' + Names[I] + ' ====================' + #13#10 + #13#10;
      Result := Result + String(Part);
    end;
  end;
end;

procedure UpdateCalculixNext;
begin
  if WizardForm.CurPageID = CalculixTermsPage.ID then
    WizardForm.NextButton.Enabled := CalculixAccept.Checked;
end;

procedure CalculixChoiceClick(Sender: TObject);
begin
  UpdateCalculixNext;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = CalculixTermsPage.ID) and not WizardIsComponentSelected('runtime\calculix');
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  UpdateCalculixNext;
end;

procedure CreateCalculixTermsPage;
var
  Gap, RadioH: Integer;
begin
  CalculixTermsPage := CreateOutputMsgMemoPage(wpSelectComponents,
    'Termos e licencas do complemento CalculiX',
    'Add-in de terceiros: nao faz parte do desenvolvimento do MultiSuite',
    'O CalculiX {#CalculixVersion} e um complemento de terceiros, licenciado pela GNU GPL v2. Leia os termos:',
    LoadTermsText);
  { O assistente e redimensionado depois do InitializeWizard: texto e botoes
    ficam ancorados na base da pagina para nao se sobreporem. }
  Gap := ScaleY(6);
  RadioH := ScaleY(18);
  CalculixRefuse := TNewRadioButton.Create(CalculixTermsPage);
  CalculixRefuse.Parent := CalculixTermsPage.Surface;
  CalculixRefuse.Caption := 'Nao aceito (volte e desmarque o CalculiX para instalar sem ele)';
  CalculixRefuse.SetBounds(0, CalculixTermsPage.SurfaceHeight - RadioH,
    CalculixTermsPage.SurfaceWidth, RadioH);
  CalculixRefuse.Anchors := [akLeft, akRight, akBottom];
  CalculixRefuse.Checked := True;
  CalculixRefuse.OnClick := @CalculixChoiceClick;
  CalculixAccept := TNewRadioButton.Create(CalculixTermsPage);
  CalculixAccept.Parent := CalculixTermsPage.Surface;
  CalculixAccept.Caption := 'Li e aceito os termos e licencas do CalculiX';
  CalculixAccept.SetBounds(0, CalculixRefuse.Top - Gap - RadioH,
    CalculixTermsPage.SurfaceWidth, RadioH);
  CalculixAccept.Anchors := [akLeft, akRight, akBottom];
  CalculixAccept.OnClick := @CalculixChoiceClick;
  CalculixTermsPage.RichEditViewer.Anchors := [akLeft, akTop, akRight, akBottom];
  CalculixTermsPage.RichEditViewer.Height := CalculixAccept.Top - Gap -
    CalculixTermsPage.RichEditViewer.Top;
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
  CreateCalculixTermsPage;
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
