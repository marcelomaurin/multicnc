unit multicad_scriptlink;

{ A janela do MultiCAD atende o script que o MNote2 rodou: mostra a peca nova
  se estiver livre. Com alteracao nao salva, edicao aberta ou pergunta na tela
  ela nao se oferece, e a peca aparece em outra janela. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, ExtCtrls, multicad_main;

type
  TCadScriptLink = class(TComponent)
  private
    FMain: TMainForm;
    FTimer: TTimer;
    FShown: Integer;
    procedure Timer(Sender: TObject);
  public
    constructor CreateFor(AMain: TMainForm);
    function Available: Boolean;
    { atende um aviso, se houver }
    procedure Poll;
    property Shown: Integer read FShown;
  end;

function StartCadScriptLink(AMain: TMainForm): TCadScriptLink;

implementation

uses
  multicad_scriptpost, multicad_log;

function StartCadScriptLink(AMain: TMainForm): TCadScriptLink;
begin
  Result := TCadScriptLink.CreateFor(AMain);
end;

constructor TCadScriptLink.CreateFor(AMain: TMainForm);
begin
  inherited Create(AMain);
  FMain := AMain;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := @Timer;
end;

function TCadScriptLink.Available: Boolean;
begin
  Result := not FMain.Document.Modified and not FMain.Editing and (Application.ModalLevel = 0);
end;

procedure TCadScriptLink.Timer(Sender: TObject);
begin
  FTimer.Enabled := False;
  try
    Poll;
  finally
    FTimer.Enabled := True;
  end;
end;

procedure TCadScriptLink.Poll;
var
  Piece: string;
begin
  if not Available then Exit;
  if not CadTakePiece(FMain.Document.FileName, Piece) then Exit;
  CadLog('SCRIPT.SHOW', Piece);
  if not FMain.OpenFile(Piece) then Exit;
  Inc(FShown);
  if FMain.WindowState = wsMinimized then FMain.WindowState := wsNormal;
  Application.BringToFront;
  FMain.BringToFront;
end;

end.
