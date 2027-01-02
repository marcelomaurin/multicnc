unit view;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, ZConnection, ZDataset, chaves, typeDB;

Type

  { TViews }

  TView = class(TObject)
  private
    ldefinicao : Tstringlist;
    lviewname : string;
    ldatabase : string;
    lTypeDB : TypeDatabase;
    lqry : TZReadOnlyQuery;
  public
    constructor create(zqry :TZReadOnlyQuery; pviewname : string; pDatabasename : string; pTypeDB : TypeDatabase);
    destructor Destroy; override;
    procedure VisualizaViewMy(viewname: string);
    procedure VisualizaViewPost(viewname: string);
    property definicao : TStringlist read ldefinicao;
    property viewname : string read lviewname;

  end;

implementation

{ TView }

constructor TView.create(zqry: TZReadOnlyQuery; pviewname: string;
  pDatabasename: string; pTypeDB: TypeDatabase);
begin
  lviewname := pviewname;
  ldatabase := pDatabasename;
  lTypeDB := pTypeDB;
  ldefinicao := TStringlist.create();
  lqry := zqry;
  if (lTypeDB = DBMysql) then
  begin
    VisualizaViewMy(viewname);
  end;
  if (lTypeDB = DBPostgres) then
  begin
    VisualizaViewPost(viewname);
  end;

end;

destructor TView.Destroy;
begin
  FreeAndNil(ldefinicao);
  inherited Destroy;
end;

procedure TView.VisualizaViewMy(viewname: string);
begin
    lqry.Close;
    lqry.SQL.Text := 'SELECT VIEW_DEFINITION FROM INFORMATION_SCHEMA.VIEWS ' +
                     'WHERE TABLE_SCHEMA = :schema ' +
                     'AND TABLE_NAME LIKE :viewname';
    lqry.ParamByName('schema').AsString := ldatabase;
    lqry.ParamByName('viewname').AsString := viewname;
    lqry.Open;
    lqry.First;
    ldefinicao.Clear;
    ldefinicao.Add(' create or replace view ' + viewname + ' AS ' + #13);
    if not lqry.EOF then
      ldefinicao.Add(lqry.FieldByName('VIEW_DEFINITION').AsString);
end;

procedure TView.VisualizaViewPost(viewname: string);
begin

end;

end.

