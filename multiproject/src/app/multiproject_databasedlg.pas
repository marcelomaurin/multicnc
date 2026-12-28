unit multiproject_databasedlg;

{ O banco de dados do MultiCNC, visto e mudado pelo MultiProject. O endereco e um so
  para todos os programas (multisuite_database). A senha guardada nunca aparece aqui. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, StdCtrls, ExtCtrls, Graphics, LCLType, FileUtil,
  multisuite_controls, multisuite_database, multiproject_log, multiproject_lang, multiproject_dpi, multiproject_pg_link, multiproject_pg_store;

type
  TPJDatabaseForm = class(TForm)
  private
    FBase: TSuiteDatabase;
    FLaying: Boolean;
    LTitle, LSub, LHost, LPort, LName, LUser, LPassword, LStatus: TLabel;
    procedure Say(const S: string; AColor: TColor);
    procedure Place(Sender: TObject);
    procedure TestClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
    { False = falta um campo, e a tela ja disse qual }
    function Take(out D: TSuiteDatabase): Boolean;
    function Password_: string;
  public
    { trocada no teste }
    OnTest: function(const D: TSuiteDatabase; const APassword: string; out Tables: Boolean): string;
    CUse, CSecure: TCheckBox;
    EHost, EPort, EName, EUser, EPassword: TEdit;
    BTest, BSave, BCancel: TSuiteButton;
    constructor CreateFor(AOwner: TComponent);
    function StatusText: string;
  end;

{ True = gravou }
function PJShowDatabase(AOwner: TComponent): Boolean;

implementation

function PJShowDatabase(AOwner: TComponent): Boolean;
var F: TPJDatabaseForm;
begin
  F := TPJDatabaseForm.CreateFor(AOwner);
  try Result := F.ShowModal = mrOk; finally F.Free; end;
end;

constructor TPJDatabaseForm.CreateFor(AOwner: TComponent);

  function Text(const ACaption: string; ASize: Integer; ABold: Boolean): TLabel;
  begin
    Result := TLabel.Create(Self); Result.Parent := Self; Result.AutoSize := False; Result.WordWrap := True; Result.ShowAccelChar := False;
    Result.Font.Size := ASize; Result.Font.Color := clSuiteText; Result.Caption := ACaption;
    if ABold then Result.Font.Style := [fsBold];
  end;

  function Edit(const AText: string): TEdit;
  begin
    Result := TEdit.Create(Self); Result.Parent := Self; Result.Text := AText;
  end;

  function Check(const ACaption: string; AOn: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(Self); Result.Parent := Self; Result.Caption := ACaption; Result.Checked := AOn;
  end;

  function Button(const ACaption: string; AClick: TNotifyEvent): TSuiteButton;
  begin
    Result := TSuiteButton.Create(Self); Result.Parent := Self; Result.Caption := ACaption; Result.OnClick := AClick;
  end;

begin
  inherited CreateNew(AOwner);
  Caption := PJT('MultiProject · Banco de dados'); Position := poOwnerFormCenter; Color := clWhite; Font.Size := 10;
  OnTest := @PJTestDatabase; FBase := LoadSuiteDatabase(PJPGConfigFile);
  LTitle := Text(PJT('Banco de dados do MultiCNC'), 14, True);
  LSub := Text(PJT('Vale para todos os programas do MultiCNC neste computador. Sem banco, os projetos continuam em arquivos.'), 10, False); LSub.Font.Color := clSuiteMuted;
  CUse := Check(PJT('Usar o banco de dados'), FBase.Enabled);
  LHost := Text(PJT('Servidor (nome ou endereço)'), 10, False); EHost := Edit(FBase.Host);
  LPort := Text(PJT('Porta'), 10, False); EPort := Edit(IntToStr(FBase.Port));
  LName := Text(PJT('Nome do banco'), 10, False); EName := Edit(FBase.Name);
  LUser := Text(PJT('Usuário do banco'), 10, False); EUser := Edit(FBase.User);
  if SuiteDatabasePassword(FBase.PasswordVar) = '' then LPassword := Text(PJT('Senha do banco'), 10, False)
  else LPassword := Text(PJT('Senha do banco (vazio mantém a guardada)'), 10, False);
  EPassword := Edit(''); EPassword.EchoMode := emPassword;
  CSecure := Check(PJT('Só aceitar conexão criptografada'), (FBase.SSLMode = 'require') or (Pos('verify', FBase.SSLMode) = 1));
  LStatus := Text('', 10, False);
  BTest := Button(PJT('Testar a conexão'), @TestClick);
  BCancel := Button(PJT('Cancelar'), @CancelClick);
  BSave := Button(PJT('Salvar'), @SaveClick); BSave.SetLook(sbsSolid, clSuitePrimary);
  KeyPreview := True; OnKeyDown := @KeyPress_;
  SetBounds(0, 0, PJPx(620), PJPx(520)); Constraints.MinWidth := PJPx(480);
  OnResize := @Place; Place(nil);
end;

function TPJDatabaseForm.StatusText: string;
begin
  Result := LStatus.Caption;
end;

procedure TPJDatabaseForm.Say(const S: string; AColor: TColor);
begin
  if AColor = clSuiteDanger then PJLog('AVISO', 'banco de dados: ' + S);
  LStatus.Font.Color := AColor; LStatus.Caption := S; Place(nil);
end;

procedure TPJDatabaseForm.Place(Sender: TObject);
var Pad, Gap, W, Y, Half, Turn: Integer;

  function Put(L: TLabel; AX, AY, AW: Integer): Integer;
  begin
    Canvas.Font.Assign(L.Font); Result := PJTextRect(Canvas, L.Caption, AW).Bottom + PJPx(2);
    L.SetBounds(AX, AY, AW, Result);
  end;

  procedure Pair(L1: TLabel; E1: TEdit; W1: Integer; L2: TLabel; E2: TEdit);
  var H: Integer;
  begin
    H := Max(Put(L1, Pad, Y, W1), Put(L2, Pad + W1 + Gap, Y, W - W1 - Gap)); Inc(Y, H + PJPx(4));
    E1.SetBounds(Pad, Y, W1, PJPx(34)); E2.SetBounds(Pad + W1 + Gap, Y, W - W1 - Gap, PJPx(34)); Inc(Y, PJPx(46));
  end;

begin
  if FLaying or (BSave = nil) then Exit;
  FLaying := True;
  { a LCL pode mudar so o tamanho do rotulo na primeira volta, e a posicao na segunda }
  try for Turn := 1 to 2 do begin
    Pad := PJPx(24); Gap := PJPx(12); W := ClientWidth - 2 * Pad; Half := (W - Gap) div 2; Y := PJPx(16);
    Inc(Y, Put(LTitle, Pad, Y, W) + PJPx(2)); Inc(Y, Put(LSub, Pad, Y, W) + PJPx(12));
    CUse.SetBounds(Pad, Y, W, PJPx(26)); Inc(Y, PJPx(38));
    Pair(LHost, EHost, W - PJPx(140) - Gap, LPort, EPort);
    Pair(LName, EName, Half, LUser, EUser);
    Inc(Y, Put(LPassword, Pad, Y, W) + PJPx(4)); EPassword.SetBounds(Pad, Y, W, PJPx(34)); Inc(Y, PJPx(46));
    CSecure.SetBounds(Pad, Y, W, PJPx(26)); Inc(Y, PJPx(38));
    if LStatus.Caption <> '' then Inc(Y, Put(LStatus, Pad, Y, W) + PJPx(12)) else LStatus.SetBounds(Pad, Y, W, 0);
    BTest.SetBounds(Pad, Y, PJButtonNeeds(BTest, False) + PJPx(28), PJPx(36));
    BSave.Width := PJButtonNeeds(BSave, False) + PJPx(28); BCancel.Width := PJButtonNeeds(BCancel, False) + PJPx(28);
    if BTest.Width + BSave.Width + BCancel.Width + 2 * Gap > W then Inc(Y, PJPx(44));
    BSave.SetBounds(Pad + W - BSave.Width, Y, BSave.Width, PJPx(36));
    BCancel.SetBounds(BSave.Left - Gap - BCancel.Width, Y, BCancel.Width, PJPx(36));
    Constraints.MinHeight := 0; ClientHeight := Y + PJPx(56);
  end;
  finally FLaying := False; end;
end;

function TPJDatabaseForm.Take(out D: TSuiteDatabase): Boolean;
begin
  D := FBase; D.Enabled := CUse.Checked; D.Host := Trim(EHost.Text); D.Port := StrToIntDef(Trim(EPort.Text), 0);
  D.Name := Trim(EName.Text); D.User := Trim(EUser.Text);
  if not CSecure.Checked then begin if (D.SSLMode = 'require') or (Pos('verify', D.SSLMode) = 1) or (D.SSLMode = '') then D.SSLMode := 'prefer'; end
  else if Pos('verify', D.SSLMode) <> 1 then D.SSLMode := 'require';
  Result := SuiteDatabaseComplete(D);
  if not Result then Say(PJT('Preencha o servidor, a porta, o nome do banco e o usuário.'), clSuiteDanger);
end;

function TPJDatabaseForm.Password_: string;
begin
  Result := EPassword.Text;
  if Result = '' then Result := SuiteDatabasePassword(FBase.PasswordVar);
end;

procedure TPJDatabaseForm.TestClick(Sender: TObject);
var D: TSuiteDatabase; S: string; Tables: Boolean;
begin
  if not Take(D) then Exit;
  Screen.Cursor := crHourGlass;
  try S := OnTest(D, Password_, Tables); finally Screen.Cursor := crDefault; end;
  if S <> '' then Say(S, clSuiteDanger)
  else if Tables then Say(PJT('A conexão funcionou.'), clSuiteSuccess)
  else Say(PJT('A conexão funcionou, mas este banco ainda não tem as tabelas do MultiProject.'), clSuiteWarning);
end;

procedure TPJDatabaseForm.SaveClick(Sender: TObject);
var D: TSuiteDatabase; Old: string; Kept: Boolean;
begin
  if not Take(D) then begin if CUse.Checked then Exit; end;
  { a configuracao antiga traz os acessos de aprovar: vai junto na mudanca de lugar }
  Old := PJPGConfigFile;
  if (Old <> SuiteDatabaseFile) and FileExists(Old) and not FileExists(SuiteDatabaseFile) then
  begin
    ForceDirectories(ExtractFilePath(SuiteDatabaseFile)); CopyFile(Old, SuiteDatabaseFile);
  end;
  if SaveSuiteDatabase(D) <> '' then begin Say(PJT('Não consegui gravar a configuração do banco.'), clSuiteDanger); Exit; end;
  Kept := (EPassword.Text = '') or SetSuiteDatabasePassword(D.PasswordVar, EPassword.Text);
  FBase := D; EPassword.Text := '';
  if Kept then ModalResult := mrOk
  else Say(PJT('Configuração salva. Neste sistema a senha só vale até fechar o MultiProject.'), clSuiteWarning);
end;

procedure TPJDatabaseForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TPJDatabaseForm.KeyPress_(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then begin Key := 0; CancelClick(nil); end
  { nos botoes, o Enter e do proprio botao }
  else if (Key = VK_RETURN) and (ActiveControl is TCustomEdit) then begin Key := 0; SaveClick(nil); end;
end;

end.
