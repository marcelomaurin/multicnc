unit multicad_i18n;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, multisuite_i18n;

type
  TCadLang = TSuiteLang;

const
  CAD_LANG_CODES: array[TCadLang] of string = (
    'pt-BR', 'en-US', 'es-ES', 'it-IT', 'fr-FR',
    'de-DE', 'ru-RU', 'zh-CN', 'hi-IN', 'ja-JP', 'ar-SA'
  );
  CAD_LANG_NAMES: array[TCadLang] of string = (
    'Português (BR)',
    'English',
    'Español',
    'Italiano',
    'Français',
    'Deutsch',
    'Русский',
    '中文',
    'हिन्दी',
    '日本語',
    'العربية'
  );

function CadCurrentLang: TCadLang;
procedure CadSetLang(ALang: TCadLang);
function CadLangFromCode(const ACode: string): TCadLang;
function CadTr(const APtBR: string): string;

implementation

function CadCurrentLang: TCadLang;
begin
  Result := SuiteCurrentLang;
end;

procedure CadSetLang(ALang: TCadLang);
begin
  SuiteSetLang(ALang);
end;

function CadLangFromCode(const ACode: string): TCadLang;
begin
  Result := SuiteLangFromCode(ACode);
end;

function CadTr(const APtBR: string): string;
begin
  Result := SuiteTr(APtBR);
end;

end.
