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
function CadHasTranslation(const APtBR: string; ALang: TCadLang): Boolean;

implementation

type
  TCadTrEntry = record
    S: array[TCadLang] of string;
  end;

const
  CAD_EXTRA_DICT: array[0..30] of TCadTrEntry = (
    (S: ('VISTAS', 'VIEWS', 'VISTAS', 'VISTE', 'VUES', 'ANSICHTEN', 'ВИДЫ', '视图', 'दृश्य', 'ビュー', 'المساقط')),
    (S: ('Nenhuma vista selecionada', 'No view selected', 'Ninguna vista seleccionada', 'Nessuna vista selezionata', 'Aucune vue sélectionnée', 'Keine Ansicht ausgewählt', 'Вид не выбран', '未选择视图', 'कोई दृश्य चयनित नहीं', 'ビューが選択されていません', 'لم يتم تحديد مسقط')),
    (S: ('Escala da vista', 'View scale', 'Escala de la vista', 'Scala della vista', 'Échelle de la vue', 'Ansichtsmaßstab', 'Масштаб вида', '视图比例', 'दृश्य पैमाना', 'ビュースケール', 'مقياس المسقط')),
    (S: ('Folha', 'Sheet', 'Hoja', 'Foglio', 'Feuille', 'Blatt', 'Лист', '图纸', 'शीट', 'シート', 'الورقة')),
    (S: ('Estilo', 'Style', 'Estilo', 'Stile', 'Style', 'Stil', 'Стиль', '样式', 'शैली', 'スタイル', 'النمط')),
    (S: ('Linhas', 'Lines', 'Líneas', 'Linee', 'Lignes', 'Linien', 'Линии', '线框', 'रेखाएँ', '線', 'خطوط')),
    (S: ('Mostrar linhas ocultas', 'Show hidden lines', 'Mostrar líneas ocultas', 'Mostra linee nascoste', 'Afficher les lignes cachées', 'Verdeckte Kanten anzeigen', 'Показать невидимые линии', '显示隐藏线', 'छिपी रेखाएँ दिखाएँ', '隠線を表示', 'إظهار الخطوط المخفية')),
    (S: ('Inverter setas do corte', 'Flip section arrows', 'Invertir flechas del corte', 'Inverti frecce di sezione', 'Inverser les flèches de coupe', 'Schnittpfeile umkehren', 'Перевернуть стрелки разреза', '反转剖面箭头', 'अनुभाग तीर उलटें', '断面矢印を反転', 'عكس أسهم القطع')),
    (S: ('Mover linha do corte...', 'Move section line...', 'Mover línea de corte...', 'Sposta linea di sezione...', 'Déplacer la ligne de coupe...', 'Schnittlinie verschieben...', 'Переместить линию разреза...', '移动剖切线...', 'अनुभाग रेखा ले जाएँ...', '断面線を移動...', 'تحريك خط القطع...')),
    (S: ('Remover vista', 'Remove view', 'Eliminar vista', 'Rimuovi vista', 'Supprimer la vue', 'Ansicht entfernen', 'Удалить вид', '移除视图', 'दृश्य हटाएँ', 'ビューを削除', 'إزالة المسقط')),
    (S: ('Erro na peça (%s): mantendo última folha válida.', 'Part error (%s): keeping last valid sheet.', 'Error en la pieza (%s): manteniendo última hoja válida.', 'Errore nella parte (%s): mantenuto ultimo foglio valido.', 'Erreur sur la pièce (%s) : conservation de la dernière feuille valide.', 'Fehler im Teil (%s): letztes gültiges Blatt beibehalten.', 'Ошибка детали (%s): сохранён последний корректный лист.', '零件错误(%s)：保留上一个有效图纸。', 'भाग त्रुटि (%s): अंतिम मान्य शीट रखी गई।', '部品エラー (%s): 最後の有効なシートを保持します。', 'خطأ في القطعة (%s): الإبقاء على آخر ورقة صالحة.')),
    (S: ('Esta peça importada não é fechada; o corte pode sair incompleto.', 'This imported part is not closed; the section may be incomplete.', 'Esta pieza importada no está cerrada; el corte puede salir incompleto.', 'Questa parte importata non è chiusa; la sezione potrebbe essere incompleta.', 'Cette pièce importée n''est pas fermée ; la coupe peut être incomplète.', 'Dieses importierte Teil ist nicht geschlossen; der Schnitt kann unvollständig sein.', 'Импортированная деталь не замкнута; разрез может быть неполным.', '此导入零件未闭合；剖面可能不完整。', 'यह आयातित भाग बंद नहीं है; अनुभाग अधूरा हो सकता है।', 'インポートされた部品が閉じていないため、断面が不完全になる場合があります。', 'هذه القطعة المستوردة غير مغلقة؛ قد يكون القطع غير مكتمل.')),
    (S: ('Não cabe em %s na escala %s.', 'Does not fit on %s at scale %s.', 'No cabe en %s a escala %s.', 'Non entra in %s in scala %s.', 'Ne tient pas sur %s à l''échelle %s.', 'Passt nicht auf %s im Maßstab %s.', 'Не помещается на %s в масштабе %s.', '按比例 %s 无法放入 %s。', 'पैमाना %s पर %s में फिट नहीं होता।', 'スケール %s では %s に収まりません。', 'لا يتناسب مع %s بمقياس %s.')),
    (S: ('Usar', 'Use', 'Usar', 'Usa', 'Utiliser', 'Verwenden', 'Использовать', '使用', 'उपयोग करें', '使用', 'استخدام')),
    (S: ('Escala %s fora da lista da norma.', 'Scale %s is not in standard list.', 'Escala %s fuera de la lista de la norma.', 'Scala %s fuori dalla lista standard.', 'Échelle %s hors de la liste standard.', 'Maßstab %s nicht in der Normliste.', 'Масштаб %s вне стандартного списка.', '比例 %s 不在标准列表中。', 'पैमाना %s मानक सूची में नहीं है।', 'スケール %s は標準リストにありません。', 'المقياس %s خارج القائمة القياسية.')),
    (S: ('face perdida', 'lost face', 'cara perdida', 'faccia persa', 'face perdue', 'Fläche verloren', 'грань потеряна', '面丢失', 'चेहरा खो गया', '面が見つかりません', 'وجه مفقود')),
    (S: ('alinhada', 'aligned', 'alineada', 'allineata', 'alignée', 'ausgerichtet', 'выровнен', '已对齐', 'संरेखित', '整列済み', 'محاذى')),
    (S: ('Corte', 'Section', 'Corte', 'Sezione', 'Coupe', 'Schnitt', 'Разрез', '剖视图', 'अनुभाग', '断面図', 'قطاع')),
    (S: ('Detalhe', 'Detail', 'Detalle', 'Dettaglio', 'Détail', 'Detail', 'Местный вид', '局部放大图', 'विवरण', '詳細図', 'تفصيل')),
    (S: ('Sem hachura', 'No hatch', 'Sin rayado', 'Senza tratteggio', 'Sans hachures', 'Ohne Schraffur', 'Без штриховки', '无剖面线', 'बिना हैचिंग', 'ハッチングなし', 'بدون تهشير')),
    (S: ('Remover corte', 'Remove section', 'Eliminar corte', 'Rimuovi sezione', 'Supprimer la coupe', 'Schnitt entfernen', 'Удалить разрез', '移除剖视图', 'अनुभाग हटाएँ', '断面図を削除', 'إزالة القطاع')),
    (S: ('Remover detalhe', 'Remove detail', 'Eliminar detalle', 'Rimuovi dettaglio', 'Supprimer le détail', 'Detail entfernen', 'Удалить местный вид', '移除局部放大图', 'विवरण हटाएँ', '詳細図を削除', 'إزالة التفصيل')),
    (S: ('Mover linha do corte', 'Move section line', 'Mover línea de corte', 'Sposta linea di sezione', 'Déplacer la ligne de coupe', 'Schnittlinie verschieben', 'Переместить линию разреза', '移动剖切线', 'अनुभाग रेखा ले जाएँ', '断面線を移動', 'تحريك خط القطع')),
    (S: ('Deslocamento perpendicular (mm):', 'Perpendicular offset (mm):', 'Desplazamiento perpendicular (mm):', 'Spostamento perpendicolare (mm):', 'Décalage perpendiculaire (mm) :', 'Senkrechter Versatz (mm):', 'Перпендикулярное смещение (мм):', '垂直偏移 (mm):', 'लंबवत ऑफ़सेट (मिमी):', '垂直オフセット (mm):', 'الإزاحة العمودية (مم):')),
    (S: ('A linha não passa pela peça.', 'The line does not cross the part.', 'La línea no pasa por la pieza.', 'La linea non attraversa la parte.', 'La ligne ne traverse pas la pièce.', 'Die Linie schneidet das Teil nicht.', 'Линия не проходит через деталь.', '该线未穿过零件。', 'रेखा भाग से नहीं गुजरती।', '線が部品を通過していません。', 'الخط لا يمر عبر القطعة.')),
    (S: ('Adicionar vista', 'Add view', 'Añadir vista', 'Aggiungi vista', 'Ajouter une vue', 'Ansicht hinzufügen', 'Добавить вид', '添加视图', 'दृश्य जोड़ें', 'ビューを追加', 'إضافة مسقط')),
    (S: ('Tamanho e escala', 'Size and scale', 'Tamaño y escala', 'Dimensione e scala', 'Taille et échelle', 'Größe und Maßstab', 'Размер и масштаб', '尺寸与比例', 'आकार और पैमाना', 'サイズとスケール', 'الحجم والمقياس')),
    (S: ('Carimbo', 'Title block', 'Cajetín', 'Cartiglio', 'Cartouche', 'Schriftfeld', 'Основная надпись', '标题栏', 'शीर्षक ब्लॉक', '表題欄', 'جدول العنوان')),
    (S: ('Voltar à peça', 'Back to part', 'Volver a la pieza', 'Torna alla parte', 'Retour à la pièce', 'Zurück zum Teil', 'Назад к детали', '返回零件', 'भाग पर वापस जाएँ', '部品に戻る', 'العودة إلى القطعة')),
    (S: ('Superior', 'Top', 'Planta', 'Superiore', 'Dessus', 'Oben', 'Сверху', '俯视', 'शीर्ष', '平面', 'أعلى')),
    (S: ('Lateral esquerda', 'Left', 'Perfil izquierdo', 'Sinistra', 'Gauche', 'Links', 'Слева', '左视', 'बायाँ', '左側面', 'يسار'))
  );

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

function FindExtraEntry(const APtBR: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(CAD_EXTRA_DICT) do
    if CAD_EXTRA_DICT[I].S[slPtBR] = APtBR then
      Exit(I);
  Result := -1;
end;

function CadHasTranslation(const APtBR: string; ALang: TCadLang): Boolean;
var
  Idx: Integer;
  OldLang: TCadLang;
begin
  Idx := FindExtraEntry(APtBR);
  if Idx >= 0 then
    Exit(Trim(CAD_EXTRA_DICT[Idx].S[ALang]) <> '');
  if ALang = slPtBR then Exit(True);
  OldLang := SuiteCurrentLang;
  try
    SuiteSetLang(ALang);
    Result := SuiteTr(APtBR) <> APtBR;
  finally
    SuiteSetLang(OldLang);
  end;
end;

function CadTr(const APtBR: string): string;
var
  Idx: Integer;
  L: TCadLang;
begin
  Idx := FindExtraEntry(APtBR);
  if Idx >= 0 then
  begin
    L := SuiteCurrentLang;
    Result := CAD_EXTRA_DICT[Idx].S[L];
    if Result = '' then Result := APtBR;
    Exit;
  end;
  Result := SuiteTr(APtBR);
end;

end.
