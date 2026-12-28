unit multicad_script_cli;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses Classes, SysUtils;
{ Explicit user-facing command line; scripts themselves cannot access files. }
function CadScriptCommandLine(out ExitStatus:Integer):Boolean;
function CadScriptCapabilitiesJSON:string;
implementation
uses fpjson, multicad_modelscript, multicad_document, multicad_rebuild,
  multicad_mesh, multicad_occt, multicad_scriptpost;

{ Sem console, escrever no StdErr de um programa de janela derruba o processo. }
procedure Complain(const S:string);
begin {$I-}WriteLn(StdErr,S);{$I+} if IOResult<>0 then ;end;

function CadScriptCapabilitiesJSON:string;
var O,M:TJSONObject; A:TJSONArray; C:TCadScriptCommand; I:Integer;
begin O:=TJSONObject.Create;try
  O.Add('format','multicad-modelscript-api'); O.Add('version','0.1-overloads');
  O.Add('extension','.mcscript'); O.Add('occt_available',OcctAvailable);
  O.Add('max_source',CAD_SCRIPT_MAX_SOURCE); O.Add('max_steps',CAD_SCRIPT_MAX_STEPS);
  O.Add('execution_mode','new');
  O.Add('direction_fields','Condicao:string; Profundidade:Double; Expressao:string; Inverter:Boolean; ReferenciaDirecao:string; Alvo:string; Deslocamento:Double; InverterDeslocamento:Boolean; TransladarSuperficie:Boolean; Inclinacao:Double; InclinacaoParaFora:Boolean');
  O.Add('extrusion_fields','Inicio:string; ReferenciaInicio:string; DeslocamentoInicio:Double; InverterInicio:Boolean; Direcao1:TDirecaoExtrusao; Direcao2:TDirecaoExtrusao; UsarDirecao2:Boolean; Fino:Boolean; TipoFino:string; Espessura1:Double; Espessura2:Double; InverterFino:Boolean; TamparExtremidades:Boolean; EspessuraTampa:Double; Contornos:string; Mesclar:Boolean; InverterLadoCorte:Boolean; EscopoTodos:Boolean; EscopoAutomatico:Boolean; Corpos:string');
  O.Add('hole_fields','Esboco:Integer; Tipo:string; Medida:string; Ajuste:string; PassoFino:Boolean; Diametro:Double; Condicao:string; Profundidade:Double; PontaBroca:Boolean; Inverter:Boolean; ComprimentoRosca:Double');
  O.Add('revolve_fields','Esboco:Integer; Eixo:string; Condicao:string; Angulo:Double; Inverter:Boolean; UsarDirecao2:Boolean; Angulo2:Double; Contornos:string; Mesclar:Boolean; InverterLadoCorte:Boolean');
  A:=TJSONArray.Create; O.Add('methods',A);
  for I:=0 to CadScriptCommandCount-1 do begin C:=CadScriptCommand(I); M:=TJSONObject.Create; A.Add(M);
    M.Add('name',C.Name); M.Add('signature',C.Decl); M.Add('help',C.Help); M.Add('snippet',C.Snippet); M.Add('implemented',True);
  end;
  Result:=O.FormatJSON;
finally O.Free;end;end;

procedure NewTextFile(const Fn,S:string);
var F:TFileStream;
begin
  if FileExists(Fn) or DirectoryExists(Fn) then raise Exception.Create('Arquivo de saida ja existe');
  if not DirectoryExists(ExtractFileDir(Fn)) then raise Exception.Create('Diretorio de saida inexistente');
  F:=TFileStream.Create(Fn,fmCreate);try if Length(S)>0 then F.WriteBuffer(S[1],Length(S));finally F.Free;end;
end;

function ReadScript(const Fn:string):string;
var F:TFileStream;
begin F:=TFileStream.Create(Fn,fmOpenRead or fmShareDenyWrite);try
  if F.Size>CAD_SCRIPT_MAX_SOURCE+3 then raise Exception.Create('Script maior que 64 KB');
  SetLength(Result,F.Size);if F.Size>0 then F.ReadBuffer(Result[1],F.Size);
  if Copy(Result,1,3)=#$EF#$BB#$BF then Delete(Result,1,3);
finally F.Free;end;end;

function CadScriptCommandLine(out ExitStatus:Integer):Boolean;
var SourcePath,ResultPath,OutputPath,Mode,Show,Key,Msg,Src:string;
  I,J:Integer; D:TCadDocument; R:TCadRebuilder; Log:TStringList;
  O:TJSONObject; X:TCadScriptResult; By:TCadShownBy;
begin
  Result:=False; ExitStatus:=0;
  if ParamCount=0 then Exit;
  if SameText(ParamStr(1),'--script-capabilities') then begin Result:=True;
    try if ParamCount<>2 then raise Exception.Create('Informe caminho JSON novo');
      NewTextFile(ExpandFileName(ParamStr(2)),CadScriptCapabilitiesJSON);
    except on E:Exception do begin Complain(E.Message);ExitStatus:=2;end;end;Exit;
  end;
  if not SameText(ParamStr(1),'--script') then Exit;
  Result:=True; ExitStatus:=2; ResultPath:=''; OutputPath:=''; Mode:='new'; Show:='yes';
  O:=TJSONObject.Create; D:=nil; R:=nil; Log:=nil;
  try
    try
      if ParamCount<4 then raise Exception.Create('Uso: --script arquivo --result novo.json [--output nova.mcad] [--show yes|no]');
      SourcePath:=ExpandFileName(ParamStr(2)); I:=3;
      while I<=ParamCount do begin Key:=ParamStr(I);if I=ParamCount then raise Exception.Create('Parametro sem valor: '+Key);
        if SameText(Key,'--result') and (ResultPath='') then ResultPath:=ExpandFileName(ParamStr(I+1))
        else if SameText(Key,'--output') and (OutputPath='') then OutputPath:=ExpandFileName(ParamStr(I+1))
        else if SameText(Key,'--mode') then Mode:=ParamStr(I+1)
        else if SameText(Key,'--show') then Show:=ParamStr(I+1)
        else raise Exception.Create('Parametro desconhecido ou repetido: '+Key); Inc(I,2);end;
      if (ResultPath='') or not SameText(ExtractFileExt(ResultPath),'.json') then raise Exception.Create('Resultado JSON obrigatorio');
      if FileExists(ResultPath) then raise Exception.Create('Resultado ja existe');
      if not DirectoryExists(ExtractFileDir(ResultPath)) then raise Exception.Create('Diretorio do resultado inexistente');
      if not SameText(Mode,'new') then raise Exception.Create('Modo editar ainda nao disponivel; use new');
      if not (SameText(Show,'yes') or SameText(Show,'no')) then raise Exception.Create('Use --show yes ou --show no');
      if not (SameText(ExtractFileExt(SourcePath),'.mcscript') or SameText(ExtractFileExt(SourcePath),'.pas')) then raise Exception.Create('Extensao de script invalida');
      if OutputPath<>'' then begin
        if not SameText(ExtractFileExt(OutputPath),'.mcad') then raise Exception.Create('Saida deve ser .mcad');
        if not SameFileName(ExtractFileDir(OutputPath),ExtractFileDir(ResultPath)) then raise Exception.Create('Saida fora do diretorio do resultado');
        { Rodar de novo refaz a peca do proprio script, a de mesmo nome ao lado
          dele: quem chama ja perguntou. Qualquer outra peca continua protegida.
          SaveToFile troca o arquivo so depois de gravar o novo inteiro. }
        if FileExists(OutputPath) and not SameFileName(OutputPath,ChangeFileExt(SourcePath,'.mcad')) then
          raise Exception.Create('Peca de saida ja existe');
      end;
      Src:=ReadScript(SourcePath); D:=TCadDocument.Create;R:=TCadRebuilder.Create(D);Log:=TStringList.Create;
      X:=CadRunModelScript(Src,D,R,Log);
      if X.Ok then for J:=0 to R.BodyCount-1 do if not R.Body(J).Mesh.CheckClosed(Msg) then begin X.Ok:=False;X.Error:='Malha invalida: '+Msg;Break;end;
      if X.Ok and (OutputPath<>'') then if not D.SaveToFile(OutputPath,Msg) then begin X.Ok:=False;X.Error:=Msg;end;
      O.Add('ok',X.Ok); O.Add('error',X.Error);O.Add('line',X.Line);O.Add('column',X.Col);O.Add('steps',X.Steps);O.Add('log',Log.Text);
      if X.Ok then begin O.Add('volume_mm3',R.TotalVolume);if OutputPath<>'' then O.Add('artifact',OutputPath);ExitStatus:=0;
        if (OutputPath<>'') and SameText(Show,'yes') then begin
          { a peca ja esta pronta e salva: nao conseguir mostrar nao e erro do script }
          try By:=CadShowPiece(OutputPath);except on E:Exception do begin By:=csbNone;O.Add('show_error',E.Message);end;end;
          O.Add('shown',CAD_SHOWN_NAMES[By]);
        end;end else ExitStatus:=1;
    except on E:Exception do begin O.Clear;O.Add('ok',False);O.Add('error',E.Message);O.Add('line',0);O.Add('column',0);ExitStatus:=2;end;end;
    try if ResultPath<>'' then NewTextFile(ResultPath,O.FormatJSON) else Complain(O.AsJSON);
    except on E:Exception do begin Complain(E.Message);ExitStatus:=2;end;end;
  finally Log.Free;R.Free;D.Free;O.Free;end;
end;
end.
