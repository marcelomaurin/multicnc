unit multicad_import;

{ MultiCAD - solido importado de outro programa de CAD.

  Formatos (CadImportFormat):
  - STEP (.step/.stp), IGES (.iges/.igs) e BREP (.brep) pelo OpenCascade;
  - malhas STL, OBJ, PLY, OFF e 3MF (multicad_meshimport), que viram solido
    pelo OpenCascade quando ele esta disponivel. Malhas costumam vir com Z para
    cima: ZUp gira para o Y para cima do MultiCAD.
  Arquivos nativos de SolidWorks (.sldprt/.sldasm), Inventor, Creo, CATIA e NX
  sao formatos fechados: exporte STEP (ou IGES) no programa de origem.

  Guarda o caminho do arquivo (relativo a pasta do .mcad quando possivel). O
  solido entra como corpo novo; as faces recebem "<nome>/f1", "<nome>/f2"...
  na ordem do arquivo e podem receber esbocos, cortes, filetes etc. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, multicad_types, multicad_feature;

type
  TCadImportStep = class(TCadFeature)
  public
    FileName: string;
    ZUp: Boolean;          { malhas: arquivo com Z para cima }
    constructor Create; override;
    { 'step', 'iges', 'brep', 'mesh' ou '' (desconhecido) }
    function ImportFormat: string;
    procedure SaveParams(O: TJSONObject); override;
    procedure LoadParams(O: TJSONObject); override;
    function Validate: string; override;
    { Caminho completo (relativo a ADocFile). }
    function ResolvedPath(const ADocFile: string): string;
  end;

{ formato pela extensao: 'step', 'iges', 'brep', 'mesh' ou '' }
function CadImportFormat(const AFileName: string): string;

const
  CAD_IMPORT_FILTER = 'Todos os formatos de CAD|*.step;*.stp;*.iges;*.igs;*.brep;*.brp;*.stl;*.obj;*.ply;*.off;*.3mf;' +
    '*.STEP;*.STP;*.IGES;*.IGS;*.STL;*.OBJ;*.PLY;*.OFF;*.3MF' +
    '|STEP (*.step;*.stp)|*.step;*.stp;*.STEP;*.STP|IGES (*.iges;*.igs)|*.iges;*.igs;*.IGES;*.IGS' +
    '|BREP do OpenCascade (*.brep)|*.brep;*.brp|STL (*.stl)|*.stl;*.STL|OBJ (*.obj)|*.obj;*.OBJ' +
    '|PLY (*.ply)|*.ply;*.PLY|OFF (*.off)|*.off;*.OFF|3MF (*.3mf)|*.3mf;*.3MF';

implementation

constructor TCadImportStep.Create;
begin
  inherited Create;
  SetKind(cfImport);
  ZUp := True;
end;

function CadImportFormat(const AFileName: string): string;
var E: string;
begin
  E := LowerCase(ExtractFileExt(AFileName));
  if (E = '.step') or (E = '.stp') then Result := 'step'
  else if (E = '.iges') or (E = '.igs') then Result := 'iges'
  else if (E = '.brep') or (E = '.brp') then Result := 'brep'
  else if (E = '.stl') or (E = '.obj') or (E = '.ply') or (E = '.off') or (E = '.3mf') then Result := 'mesh'
  else Result := '';
end;

function TCadImportStep.ImportFormat: string;
begin
  Result := CadImportFormat(FileName);
end;

procedure TCadImportStep.SaveParams(O: TJSONObject);
begin
  O.Add('file', FileName);
  if ImportFormat = 'mesh' then O.Add('z_up', ZUp);
end;

procedure TCadImportStep.LoadParams(O: TJSONObject);
begin
  FileName := JStr(O, 'file', '');
  ZUp := JBool(O, 'z_up', True);
end;

function TCadImportStep.Validate: string;
begin
  if Trim(FileName) = '' then
    Result := 'Escolha o arquivo a importar'
  else if ImportFormat = '' then
    Result := 'Formato não suportado: ' + ExtractFileExt(FileName)
  else
    Result := '';
end;

function TCadImportStep.ResolvedPath(const ADocFile: string): string;
begin
  Result := FileName;
  if (Result <> '') and (ExtractFileDrive(Result) = '') and (Copy(Result, 1, 1) <> PathDelim) and (ADocFile <> '') then
    Result := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFilePath(ADocFile)) + Result);
end;

initialization
  RegisterCadFeature(cfImport, TCadImportStep);

end.
