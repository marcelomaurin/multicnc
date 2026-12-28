unit multiproject_agentwindow;

{ O andamento de uma tarefa feita por outro programa, numa janela propria: o
  mesmo cartao da conversa, para o modo Tradicional, que nao tem conversa. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, aichatview, multisuite_controls, multiproject_agentcards, multiproject_dpi, multiproject_lang;

type
  TPJAgentWindow = class(TForm)
  private
    FAgents: TPJAgentCards;
    procedure Button(Sender: TObject; AItem, AButton: Integer);
    procedure Link(Sender: TObject; AItem: Integer);
  public
    TaskId: string;
    View: TAIChatView;
    constructor CreateFor(AOwner: TComponent; AAgents: TPJAgentCards);
    procedure ShowTask(const AId, ATitle: string);
    { outro projeto }
    procedure ShowNothing;
    { alguma coisa andou }
    procedure Renew;
  end;

implementation

constructor TPJAgentWindow.CreateFor(AOwner: TComponent; AAgents: TPJAgentCards);
begin
  inherited CreateNew(AOwner);
  FAgents := AAgents; Width := PJPx(620); Height := PJPx(460); Position := poOwnerFormCenter; Color := clSuiteSurface;
  View := TAIChatView.Create(Self); View.Parent := Self; View.Align := alClient; View.ScalePct := PJPx(100);
  View.ColorBackground := clSuiteSurface; View.ColorCard := clSuiteCard; View.ColorBorder := clSuiteBorder;
  View.ColorText := clSuiteText; View.ColorMuted := clSuiteMuted; View.ColorUser := clSuitePrimary;
  View.ColorLink := clSuitePrimary; View.ColorDanger := clSuiteDanger;
  View.OnButton := @Button; View.OnLink := @Link;
end;

procedure TPJAgentWindow.ShowTask(const AId, ATitle: string);
begin
  TaskId := AId; Caption := Format(PJT('Andamento: %s'), [ATitle]);
  Renew; Show; BringToFront;
end;

procedure TPJAgentWindow.ShowNothing;
begin
  TaskId := ''; Hide;
end;

procedure TPJAgentWindow.Renew;
var L: TAIChatItems;
begin
  if TaskId = '' then Exit;
  L := FAgents.CardOf(TaskId);
  if L = nil then ShowNothing else View.SetItems(L);
end;

procedure TPJAgentWindow.Button(Sender: TObject; AItem, AButton: Integer);
begin
  if AButton <= High(View.Item(AItem).Buttons) then FAgents.Press(View.Item(AItem).Id, View.Item(AItem).Buttons[AButton]);
  Renew;
end;

procedure TPJAgentWindow.Link(Sender: TObject; AItem: Integer);
begin
  FAgents.PressLink(View.Item(AItem).Id); Renew;
end;

end.
