unit multicad_script_resolver;
{$mode objfpc}{$H+}{$codepage utf8}
interface
uses SysUtils;
type
  TCadScriptRoute = record
    PublicName, Symbol: string;
    Arity: Integer;
  end;
function CadResolveCalls(const Source: string; const Routes: array of TCadScriptRoute;
  const Hidden: array of string; out Code, Err: string; out Row, Col: Integer): Boolean;
implementation
type TToken = record Pos, Len: Integer; end;
function IsIdent(C: Char): Boolean;
begin Result := C in ['a'..'z','A'..'Z','0'..'9','_']; end;
function IsStart(C: Char): Boolean;
begin Result := C in ['a'..'z','A'..'Z','_']; end;
function CadResolveCalls(const Source: string; const Routes: array of TCadScriptRoute;
  const Hidden: array of string; out Code, Err: string; out Row, Col: Integer): Boolean;
var T: array of TToken; N,I,J,K,L,A,D,B,Pick,Start: Integer; S,Tok: string; HasArg,Found: Boolean;
  procedure Token(P,Q:Integer);
  begin if N=Length(T) then SetLength(T,N+128); T[N].Pos:=P; T[N].Len:=Q-P; Inc(N); end;
  function WordAt(P:Integer):string;
  begin Result:=Copy(Source,T[P].Pos,T[P].Len); end;
  procedure Location(P:Integer);
  var X:Integer;
  begin Row:=1; Col:=1; for X:=1 to P-1 do if Source[X]=#10 then begin Inc(Row); Col:=1;end else Inc(Col); end;
  function ErrorAt(const M:string; P:Integer):Boolean;
  begin Err:=M; Location(P); Result:=False; end;
  function Starts(const V:string):Boolean;
  begin Result:=Copy(Source,I,Length(V))=V; end;
begin
  Result:=False; Code:=Source; Err:=''; Row:=0; Col:=0; I:=1; N:=0;
  while I<=Length(Source) do begin
    if Source[I]<=' ' then begin Inc(I); Continue; end;
    if Starts('//') then begin while (I<=Length(Source)) and (Source[I]<>#10) do Inc(I); Continue; end;
    if Starts('{') then begin Start:=I; Inc(I); while (I<=Length(Source)) and (Source[I]<>'}') do Inc(I);
      if I>Length(Source) then Exit(ErrorAt('Comentario nao fechado',Start)); Inc(I); Continue; end;
    if Starts('(*') then begin Start:=I; Inc(I,2); while (I<=Length(Source)) and not Starts('*)') do Inc(I);
      if I>Length(Source) then Exit(ErrorAt('Comentario nao fechado',Start)); Inc(I,2); Continue; end;
    Start:=I;
    if Source[I]='''' then begin Inc(I); while I<=Length(Source) do begin
      if Source[I]='''' then begin Inc(I); if (I<=Length(Source)) and (Source[I]='''') then begin Inc(I); Continue; end; Break; end; Inc(I); end;
    end else if IsStart(Source[I]) then begin Inc(I); while (I<=Length(Source)) and IsIdent(Source[I]) do Inc(I);end
    else Inc(I);
    Token(Start,I);
  end;
  for I:=0 to N-1 do begin
    S:=WordAt(I); if (S='') or not IsStart(S[1]) then Continue;
    for J:=0 to High(Hidden) do if SameText(S,Hidden[J]) then Exit(ErrorAt('Identificador interno reservado: '+S,T[I].Pos));
    Found:=False;
    for J:=0 to High(Routes) do begin
      if (not SameText(Routes[J].PublicName,Routes[J].Symbol)) and SameText(S,Routes[J].Symbol) then
        Exit(ErrorAt('Identificador interno reservado: '+S,T[I].Pos));
      if SameText(S,Routes[J].PublicName) then Found:=True;
    end;
    if not Found then Continue;
    if (I>0) and (WordAt(I-1)='.') then Continue;
    A:=0; HasArg:=False;
    if (I+1<N) and (WordAt(I+1)='(') then begin
      D:=1; B:=0; K:=I+2;
      while (K<N) and (D>0) do begin
        Tok:=WordAt(K);
        if Tok='(' then Inc(D) else if Tok=')' then Dec(D)
        else if Tok='[' then Inc(B) else if Tok=']' then Dec(B);
        if (D=1) and (B=0) and (Tok=',') then Inc(A);
        if D>0 then HasArg:=True;
        Inc(K);
      end;
      if D<>0 then Exit(ErrorAt('Parenteses nao fechados em '+S,T[I].Pos));
      if HasArg then Inc(A);
    end;
    Pick:=-1; L:=0;
    for J:=0 to High(Routes) do if SameText(S,Routes[J].PublicName) then begin
      Inc(L); if Routes[J].Arity=A then Pick:=J;
    end;
    if Pick<0 then begin
      { Identificadores sem parenteses podem ser variaveis de scripts legados. }
      if (I+1>=N) or (WordAt(I+1)<>'(') then Continue;
      Exit(ErrorAt(Format('%s: nenhuma assinatura com %d parametro(s)',[S,A]),T[I].Pos));
    end;
    if Length(Routes[Pick].Symbol)<>T[I].Len then Exit(ErrorAt('Catalogo com simbolo de tamanho invalido',T[I].Pos));
    for J:=1 to T[I].Len do Code[T[I].Pos+J-1]:=Routes[Pick].Symbol[J];
  end;
  Result:=True;
end;
end.

