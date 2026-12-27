unit multiproject_lang;

{ Traducao dos textos do MultiProject, sem depender da tela.

  PJT traduz um texto fixo ou um modelo de Format; a janela liga PJTranslator a
  SuiteTr. Sem ligacao (testes de console), devolve o portugues do codigo.

  PJTMsg traduz uma mensagem ja pronta, vinda do nucleo generico (biblioteca
  CHATGPT) ou gravada no .mproj em portugues: compara com os modelos abaixo,
  recorta os valores e monta de novo no idioma da tela. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TPJTranslator = function(const S: string): string;

var
  PJTranslator: TPJTranslator = nil;

function PJT(const S: string): string;
function PJTMsg(const S: string): string;

const
  { mensagens que chegam prontas a tela; so %s, para o recorte }
  PJ_MESSAGES: array of string = (
    { biblioteca: duracao, latencia, vinculos }
    'calendario sem horas de trabalho', 'duracao vazia', 'duracao sem numero: "%s"',
    'numero invalido na duracao: "%s"',
    'unidade desconhecida na duracao: "%s" (use min, h, d ou sem; prefixo e = decorrida)',
    'duracao fora da faixa: "%s"', 'latencia sem valor: "%s"',
    'latencia em % invalida: "%s" (use inteiro, ex.: -10%)', 'latencia: %s',
    'predecessora desconhecida: "%s"', 'predecessora vazia', 'predecessora repetida: %s',
    'tarefa inexistente: %s', '%s nao pode depender de si mesma', 'ja existe vinculo de %s para %s',
    'o vinculo %s -> %s fecharia o ciclo %s',
    { biblioteca: cronograma e recursos }
    '%s (manual) comeca em %s, mas os vinculos pedem %s',
    '%s deve iniciar em %s, mas os vinculos pedem %s',
    '%s deve terminar em %s, mas os vinculos pedem inicio em %s',
    '%s termina em %s, depois da data limite %s', '%s deveria iniciar ate %s e inicia em %s',
    '%s deveria terminar ate %s e termina em %s',
    '%s tem margem negativa de %s min (o cronograma nao fecha)',
    '%s superalocado de %s a %s: %s ao mesmo tempo (%s de %s)',
    { biblioteca: duvidas, revisao e viabilidade }
    'escreva a dúvida', 'escreva a resposta', 'informe quem aprovou a resposta',
    '%s já foi resolvida; registre outra dúvida', 'dúvida inexistente: %s',
    'descreva antes o que será feito', 'escreva as razões do parecer', 'informe quem avaliou',
    'parecer inviável precisa de pelo menos uma alternativa', 'informe quem aceitou o escopo',
    'este escopo já foi avaliado (%s); mude o escopo ou traga evidência nova',
    'não há revisão em andamento', 'item sem identificação', '%s já foi conferida nesta revisão',
    'escreva o que foi conferido', 'informe quem aprovou a revisão',
    { conferencia de arquivos, gravada no projeto }
    'Pacote de resina inválido: %s',
    'Pacote de resina com %s camadas; impressora "%s" fora do catálogo (confira no MultiCNC)',
    'Pacote de resina sem camadas', 'Pacote não confere com a %s: %s',
    'Pacote de resina conferido para %s: %s camadas', 'Arquivo da HALOT sem a marca CXSW3D',
    'Arquivo da HALOT com CRC errado (arquivo corrompido)', 'Arquivo da HALOT conferido (marca e CRC)',
    'Arquivo nativo de resina anexado; o conteúdo não é verificado pelo MultiProject',
    'Montagem inválida: versão, componentes ou referências',
    'Estrutura da montagem conferida; aprovação de engenharia depende da revisão',
    'Estudo inválido: formato, peças ou configuração de física',
    'Estrutura do estudo conferida; resultado do solver exige evidência no critério de aceite',
    'Arquivo não encontrado', 'Arquivo vazio', 'Este tipo exige o documento da ferramenta',
    'Cabeçalho MS ausente ou inválido', 'MS-MACHINE incompatível com a tarefa: %s',
    'G-code e MS-MACHINE conferidos', 'Extensão incompatível: esperado %s',
    'Folha de processo manual anexada', 'Esperada folha de processo de torno em Markdown',
    'Documento JSON deve ser um objeto', 'Falha ao reconstruir a peça', 'Peça sem corpo sólido',
    'Peça reconstruída com corpo sólido', 'Faltam Gerber/Excellon em %s',
    'DRC sem erros; Gerber e Excellon encontrados',
    'Documento de preparação; vincule o G-code exportado para verificar a fabricação',
    'Não verificado: verificador específico ainda indisponível',
    { estimativas, gravadas no projeto }
    'G-code não encontrado: %s', 'G-code vazio', '%s camadas', 'MultiSlicer: %s e %s g de filamento',
    'sem MS-PRINT do MultiSlicer: tempo pelo planejador do Grbl',
    'sem máquina atribuída: aceleração e avanço genéricos', 'G-code sem movimentos',
    'G-code sem tempo de execução', '%s análise parcial',
    'G-code: %s (%s movimentos, corte de %s mm)', 'Não foi possível estimar: %s',
    'Estimativa só para impressão, router, laser e placa',
    'Vincule o arquivo da fabricação (G-code ou documento da ferramenta)',
    'Gere o G-code na ferramenta: nenhum .gcode junto de %s',
    'Sem estimativa',
    { arquivo e banco }
    'arquivo não encontrado: %s', 'arquivo não é do MultiProject (format = "%s")',
    'arquivo sem "schema_version"',
    'arquivo da versão %s do formato; esta versão do MultiProject lê até a %s. Atualize o programa; o arquivo não foi alterado.',
    'Projeto não encontrado no banco de dados',
    'Conflito: projeto alterado por outra sessão ou excluído. Reabra o projeto antes de salvar.',
    { nomes de alteracao, mostrados ao desfazer e refazer }
    'Adicionar folga', 'Alterar duração', 'Alterar estado', 'Alterar predecessoras', 'Alterar tipo',
    'Alterar trabalho', 'Alterar vínculo', 'Aplicar estimativa', 'Aprovar revisão', 'Atribuir recurso',
    'Avançar tarefa', 'Checar viabilidade', 'Conferir artefatos', 'Conferir na revisão',
    'Conversa com o analista', 'Criar de modelo', 'Custo fixo', 'Data de status', 'Desvincular tarefas',
    'Editar objetivo', 'Editar recurso', 'Editar tarefa', 'Estimativa da fabricação', 'Excluir recurso',
    'Excluir tarefa', 'Identificar grupo de documentos', 'Importar máquinas do MultiCNC', 'Inserir recurso',
    'Inserir tarefa', 'Limiar de crítica', 'Limpar nivelamento', 'Lista de materiais do MultiAssembly',
    'Material da tarefa', 'Mover tarefa', 'Nivelar recursos', 'Novo calendário',
    'Organizar documento da tarefa', 'Prazos sugeridos pela IA', 'Prioridade',
    'Propor plano de tarefas por IA', 'Reatribuir recurso', 'Recuar tarefa', 'Recursos da tarefa',
    'Registrar dúvida', 'Registrar dúvidas do analista', 'Remover atribuição', 'Remover folga',
    'Renomear tarefa', 'Resolver dúvida', 'Tipo de tarefa', 'Usar o objetivo do analista', 'Vincular arquivo',
    'Vincular documento a tarefa', 'Vincular tarefas', 'Gerar sugestões', 'Aceitar sugestões',
    'Recusar sugestões', 'Alterar liberação para fabricação');

implementation

uses SysUtils;

function PJT(const S: string): string;
begin
  if Assigned(PJTranslator) then Result := PJTranslator(S) else Result := S;
end;

{ recorta os valores de S pelo modelo; False se nao combina }
function Cut(const S, Tpl: string; out V: array of string; out N: Integer): Boolean;
var P, Q, At_: Integer; Piece: string;
begin
  Result := False; N := 0;
  P := Pos('%s', Tpl);
  if P = 0 then Exit(S = Tpl);
  if Copy(S, 1, P - 1) <> Copy(Tpl, 1, P - 1) then Exit;
  At_ := P;
  repeat
    Q := Pos('%s', Tpl, P + 2);
    if Q = 0 then Piece := Copy(Tpl, P + 2, MaxInt) else Piece := Copy(Tpl, P + 2, Q - P - 2);
    if N > High(V) then Exit;
    if Q = 0 then
    begin
      { o ultimo pedaco fecha o texto }
      if Length(S) - Length(Piece) + 1 < At_ then Exit;
      if Copy(S, Length(S) - Length(Piece) + 1, MaxInt) <> Piece then Exit;
      V[N] := Copy(S, At_, Length(S) - Length(Piece) - At_ + 1); Inc(N);
      Exit(True);
    end;
    if Piece = '' then Exit;
    P := Q;
    Q := Pos(Piece, S, At_);
    if Q = 0 then Exit;
    V[N] := Copy(S, At_, Q - At_); Inc(N);
    At_ := Q + Length(Piece);
  until False;
end;

function PJTMsg(const S: string): string;
var I, K, N, P: Integer; V: array[0..7] of string; Tr: string;
begin
  Result := PJT(S);
  if (Result <> S) or (S = '') or not Assigned(PJTranslator) then Exit;
  for I := Low(PJ_MESSAGES) to High(PJ_MESSAGES) do
  begin
    if (Pos('%s', PJ_MESSAGES[I]) = 0) or not Cut(S, PJ_MESSAGES[I], V, N) then Continue;
    Tr := PJT(PJ_MESSAGES[I]);
    if Tr = PJ_MESSAGES[I] then Exit;
    { sem Format: o modelo pode ter % solto, e a ordem pode ser %1:s }
    Result := Tr;
    for K := 0 to N - 1 do
    begin
      P := Pos('%' + IntToStr(K) + ':s', Result);
      if P > 0 then
      begin
        Delete(Result, P, 3 + Length(IntToStr(K)));
        Insert(V[K], Result, P);
      end;
    end;
    P := 1;
    if Pos('%0:s', Tr) = 0 then
      for K := 0 to N - 1 do
      begin
        P := Pos('%s', Result, P);
        if P = 0 then Break;
        { so a mensagem dentro da mensagem se traduz: o resto e nome dado pela pessoa }
        if (PJ_MESSAGES[I] = 'latencia: %s') or (PJ_MESSAGES[I] = '%s análise parcial') then Tr := PJTMsg(V[K]) else Tr := V[K];
        Delete(Result, P, 2); Insert(Tr, Result, P); Inc(P, Length(Tr));
      end;
    Exit;
  end;
end;

initialization
  { os textos daqui sao UTF-8. Programa sem janela no Windows assume a pagina ANSI
    e estraga os acentos ao juntar textos; com janela, a LCL ja faz isto }
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);

end.
