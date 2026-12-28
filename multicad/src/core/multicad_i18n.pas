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
  CAD_EXTRA_DICT: array[0..87] of TCadTrEntry = (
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
    (S: ('Lateral esquerda', 'Left', 'Perfil izquierdo', 'Sinistra', 'Gauche', 'Links', 'Слева', '左视', 'बायाँ', '左側面', 'يسار')),
    { peca feita por IA (CAD6) }
    (S: ('A IA pode desenhar a peça da %s com as medidas da ficha.', 'AI can draw the part for %s using the measurements in the sheet.', 'La IA puede dibujar la pieza de %s con las medidas de la ficha.', 'L''IA può disegnare il pezzo di %s con le misure della scheda.', 'L''IA peut dessiner la pièce de %s avec les mesures de la fiche.', 'Die KI kann das Teil für %s mit den Maßen aus dem Blatt zeichnen.', 'ИИ может начертить деталь для %s по размерам из карточки.', 'AI 可以按任务单中的尺寸绘制 %s 的零件。', 'AI शीट के मापों से %s का भाग बना सकती है।', 'AIがシートの寸法で %s の部品を作図できます。', 'يمكن للذكاء الاصطناعي رسم قطعة %s بمقاسات البطاقة.')),
    (S: ('Desenhar com IA', 'Draw with AI', 'Dibujar con IA', 'Disegna con IA', 'Dessiner avec l''IA', 'Mit KI zeichnen', 'Начертить с ИИ', '用 AI 绘制', 'AI से बनाएँ', 'AIで作図', 'الرسم بالذكاء الاصطناعي')),
    (S: ('Ver a ficha', 'View sheet', 'Ver la ficha', 'Vedi la scheda', 'Voir la fiche', 'Blatt ansehen', 'Открыть карточку', '查看任务单', 'शीट देखें', 'シートを見る', 'عرض البطاقة')),
    (S: ('Agora não', 'Not now', 'Ahora no', 'Non ora', 'Pas maintenant', 'Nicht jetzt', 'Не сейчас', '暂不', 'अभी नहीं', '今はしない', 'ليس الآن')),
    (S: ('Esta peça tem trabalho feito à mão.', 'This part has work done by hand.', 'Esta pieza tiene trabajo hecho a mano.', 'Questo pezzo contiene lavoro fatto a mano.', 'Cette pièce contient du travail fait à la main.', 'Dieses Teil enthält Handarbeit.', 'В этой детали есть ручная работа.', '此零件包含手工完成的内容。', 'इस भाग में हाथ से किया गया काम है।', 'この部品には手作業の内容があります。', 'تحتوي هذه القطعة على عمل يدوي.')),
    (S: ('Refazer com IA começa a peça de novo. Desfazer traz a de agora de volta.', 'Redo with AI starts the part over. Undo brings the current one back.', 'Rehacer con IA empieza la pieza de nuevo. Deshacer recupera la actual.', 'Rifai con IA ricomincia il pezzo. Annulla riporta quello attuale.', 'Refaire avec l''IA recommence la pièce. Annuler rétablit l''actuelle.', 'Mit KI neu machen beginnt das Teil von vorn. Rückgängig holt das jetzige zurück.', '«Переделать с ИИ» начинает деталь заново. Отмена вернёт текущую.', '用 AI 重做会重新开始此零件。撤销可恢复当前零件。', 'AI से फिर बनाना भाग को नए सिरे से शुरू करता है। पूर्ववत् करने से अभी वाला लौट आता है।', 'AIでやり直すと部品を最初から作ります。元に戻すで今の部品に戻ります。', 'إعادة العمل بالذكاء الاصطناعي تبدأ القطعة من جديد. التراجع يعيد الحالية.')),
    (S: ('Refazer com IA', 'Redo with AI', 'Rehacer con IA', 'Rifai con IA', 'Refaire avec l''IA', 'Mit KI neu machen', 'Переделать с ИИ', '用 AI 重做', 'AI से फिर बनाएँ', 'AIでやり直す', 'إعادة بالذكاء الاصطناعي')),
    (S: ('Deixar como está', 'Leave as is', 'Dejar como está', 'Lascia com''è', 'Laisser tel quel', 'So lassen', 'Оставить как есть', '保持原样', 'ऐसे ही रहने दें', 'このままにする', 'اتركها كما هي')),
    (S: ('Falta configurar a IA no MultiCAD.', 'AI is not set up in MultiCAD.', 'Falta configurar la IA en MultiCAD.', 'L''IA non è configurata in MultiCAD.', 'L''IA n''est pas configurée dans MultiCAD.', 'Die KI ist in MultiCAD nicht eingerichtet.', 'ИИ в MultiCAD не настроен.', 'MultiCAD 尚未配置 AI。', 'MultiCAD में AI सेट नहीं है।', 'MultiCADでAIが設定されていません。', 'لم يتم إعداد الذكاء الاصطناعي في MultiCAD.')),
    (S: ('Escolha o serviço da IA de texto e informe a chave.', 'Choose the text AI service and enter the key.', 'Elija el servicio de IA de texto e indique la clave.', 'Scegli il servizio di IA testuale e inserisci la chiave.', 'Choisissez le service d''IA de texte et indiquez la clé.', 'Text-KI-Dienst wählen und Schlüssel eingeben.', 'Выберите службу текстового ИИ и укажите ключ.', '选择文本 AI 服务并填写密钥。', 'टेक्स्ट AI सेवा चुनें और कुंजी दें।', 'テキストAIのサービスを選び、キーを入力してください。', 'اختر خدمة الذكاء النصي وأدخل المفتاح.')),
    (S: ('Configurar', 'Set up', 'Configurar', 'Configura', 'Configurer', 'Einrichten', 'Настроить', '配置', 'सेट करें', '設定', 'إعداد')),
    (S: ('Para desenhar, o texto da ficha vai para %s. Pode enviar?', 'To draw, the sheet text goes to %s. OK to send?', 'Para dibujar, el texto de la ficha va a %s. ¿Se puede enviar?', 'Per disegnare, il testo della scheda va a %s. Posso inviarlo?', 'Pour dessiner, le texte de la fiche est envoyé à %s. D''accord ?', 'Zum Zeichnen geht der Blatttext an %s. Senden?', 'Для черчения текст карточки отправится в %s. Отправить?', '绘制时会将任务单文本发送给 %s。可以发送吗？', 'बनाने के लिए शीट का पाठ %s को जाएगा। भेजें?', '作図のためシートの文章を %s に送ります。送信してよいですか？', 'للرسم يُرسل نص البطاقة إلى %s. هل أرسله؟')),
    (S: ('A resposta vale também para as próximas peças.', 'The answer also applies to the next parts.', 'La respuesta vale también para las próximas piezas.', 'La risposta vale anche per i prossimi pezzi.', 'La réponse vaut aussi pour les prochaines pièces.', 'Die Antwort gilt auch für die nächsten Teile.', 'Ответ действует и для следующих деталей.', '此回答也适用于之后的零件。', 'यह उत्तर अगले भागों पर भी लागू होगा।', 'この回答は次の部品にも適用されます。', 'تسري الإجابة على القطع التالية أيضًا.')),
    (S: ('Pode enviar', 'Send', 'Enviar', 'Invia', 'Envoyer', 'Senden', 'Отправить', '发送', 'भेजें', '送信する', 'إرسال')),
    (S: ('A IA está lendo a ficha da %s e montando a lista de operações.', 'AI is reading the sheet for %s and building the list of operations.', 'La IA está leyendo la ficha de %s y preparando la lista de operaciones.', 'L''IA legge la scheda di %s e prepara l''elenco delle operazioni.', 'L''IA lit la fiche de %s et prépare la liste des opérations.', 'Die KI liest das Blatt zu %s und erstellt die Liste der Schritte.', 'ИИ читает карточку %s и составляет список операций.', 'AI 正在读取 %s 的任务单并生成操作列表。', 'AI %s की शीट पढ़कर कार्यों की सूची बना रही है।', 'AIが %s のシートを読み、操作の一覧を作っています。', 'يقرأ الذكاء الاصطناعي بطاقة %s ويُعد قائمة العمليات.')),
    (S: ('Conferindo as operações da %s antes de desenhar.', 'Checking the operations for %s before drawing.', 'Comprobando las operaciones de %s antes de dibujar.', 'Controllo delle operazioni di %s prima di disegnare.', 'Vérification des opérations de %s avant de dessiner.', 'Die Schritte für %s werden vor dem Zeichnen geprüft.', 'Проверка операций %s перед черчением.', '绘制前正在检查 %s 的操作。', 'बनाने से पहले %s के कार्य जाँचे जा रहे हैं।', '作図の前に %s の操作を確認しています。', 'جارٍ فحص عمليات %s قبل الرسم.')),
    (S: ('Desenhando a %s, passo %d de %d.', 'Drawing %s, step %d of %d.', 'Dibujando %s, paso %d de %d.', 'Disegno di %s, passo %d di %d.', 'Dessin de %s, étape %d sur %d.', '%s wird gezeichnet, Schritt %d von %d.', 'Черчение %s, шаг %d из %d.', '正在绘制 %s，第 %d 步，共 %d 步。', '%s बन रहा है, चरण %d / %d।', '%s を作図中、手順 %d / %d。', 'رسم %s، الخطوة %d من %d.')),
    (S: ('Fazendo a %s para o MultiProject, passo %d de %d.', 'Making %s for MultiProject, step %d of %d.', 'Haciendo %s para MultiProject, paso %d de %d.', 'Realizzazione di %s per MultiProject, passo %d di %d.', 'Réalisation de %s pour MultiProject, étape %d sur %d.', '%s wird für MultiProject erstellt, Schritt %d von %d.', 'Выполняется %s для MultiProject, шаг %d из %d.', '正在为 MultiProject 制作 %s，第 %d 步，共 %d 步。', 'MultiProject के लिए %s बन रहा है, चरण %d / %d।', 'MultiProject用に %s を作成中、手順 %d / %d。', 'تنفيذ %s لصالح MultiProject، الخطوة %d من %d.')),
    (S: ('Parar', 'Stop', 'Parar', 'Ferma', 'Arrêter', 'Anhalten', 'Остановить', '停止', 'रोकें', '停止', 'إيقاف')),
    (S: ('Falta uma medida para desenhar.', 'A measurement is missing.', 'Falta una medida para dibujar.', 'Manca una misura per disegnare.', 'Il manque une mesure pour dessiner.', 'Zum Zeichnen fehlt ein Maß.', 'Для черчения не хватает размера.', '缺少绘制所需的尺寸。', 'बनाने के लिए एक माप नहीं है।', '作図に必要な寸法が足りません。', 'ينقص مقاس للرسم.')),
    (S: ('Esperando uma resposta no MultiProject.', 'Waiting for an answer in MultiProject.', 'Esperando una respuesta en MultiProject.', 'In attesa di una risposta in MultiProject.', 'En attente d''une réponse dans MultiProject.', 'Warten auf eine Antwort in MultiProject.', 'Ожидается ответ в MultiProject.', '正在等待 MultiProject 中的回答。', 'MultiProject में उत्तर की प्रतीक्षा है।', 'MultiProjectでの回答を待っています。', 'بانتظار إجابة في MultiProject.')),
    (S: ('Responder', 'Answer', 'Responder', 'Rispondi', 'Répondre', 'Antworten', 'Ответить', '回答', 'उत्तर दें', '回答する', 'إجابة')),
    (S: ('Pausado, porque você mudou a peça.', 'Paused, because you changed the part.', 'En pausa, porque usted cambió la pieza.', 'In pausa, perché hai modificato il pezzo.', 'En pause, car vous avez modifié la pièce.', 'Pausiert, weil Sie das Teil geändert haben.', 'Пауза: вы изменили деталь.', '已暂停，因为您修改了零件。', 'रुका है, क्योंकि आपने भाग बदला।', '部品が変更されたため、一時停止しました。', 'متوقف مؤقتًا لأنك غيّرت القطعة.')),
    (S: ('Continuar daqui', 'Continue from here', 'Continuar desde aquí', 'Continua da qui', 'Continuer d''ici', 'Von hier weiter', 'Продолжить отсюда', '从这里继续', 'यहाँ से जारी रखें', 'ここから続ける', 'المتابعة من هنا')),
    (S: ('Assumir a peça', 'Take over the part', 'Asumir la pieza', 'Prendi in carico il pezzo', 'Reprendre la pièce', 'Teil übernehmen', 'Взять деталь себе', '接手零件', 'भाग खुद संभालें', '自分で仕上げる', 'تولي القطعة')),
    (S: ('O MultiProject parou este trabalho.', 'MultiProject stopped this work.', 'MultiProject detuvo este trabajo.', 'MultiProject ha fermato questo lavoro.', 'MultiProject a arrêté ce travail.', 'MultiProject hat diese Arbeit angehalten.', 'MultiProject остановил эту работу.', 'MultiProject 已停止此工作。', 'MultiProject ने यह काम रोक दिया।', 'MultiProjectがこの作業を停止しました。', 'أوقف MultiProject هذا العمل.')),
    (S: ('Fechar', 'Close', 'Cerrar', 'Chiudi', 'Fermer', 'Schließen', 'Закрыть', '关闭', 'बंद करें', '閉じる', 'إغلاق')),
    (S: ('Parado por você.', 'Stopped by you.', 'Detenido por usted.', 'Fermato da te.', 'Arrêté par vous.', 'Von Ihnen angehalten.', 'Остановлено вами.', '已由您停止。', 'आपने रोका।', '停止しました。', 'أوقفته أنت.')),
    (S: ('Continuar', 'Continue', 'Continuar', 'Continua', 'Continuer', 'Weiter', 'Продолжить', '继续', 'जारी रखें', '続ける', 'متابعة')),
    (S: ('A IA não conseguiu fazer a peça.', 'AI could not make the part.', 'La IA no pudo hacer la pieza.', 'L''IA non è riuscita a fare il pezzo.', 'L''IA n''a pas réussi à faire la pièce.', 'Die KI konnte das Teil nicht erstellen.', 'ИИ не смог сделать деталь.', 'AI 未能制作零件。', 'AI भाग नहीं बना सकी।', 'AIは部品を作れませんでした。', 'لم يتمكن الذكاء الاصطناعي من صنع القطعة.')),
    (S: ('Tentar de novo', 'Try again', 'Intentar de nuevo', 'Riprova', 'Réessayer', 'Erneut versuchen', 'Повторить', '重试', 'फिर कोशिश करें', 'もう一度試す', 'المحاولة مجددًا')),
    (S: ('A peça está com você.', 'The part is in your hands.', 'La pieza está en sus manos.', 'Il pezzo è nelle tue mani.', 'La pièce est entre vos mains.', 'Das Teil liegt bei Ihnen.', 'Деталь у вас.', '零件由您处理。', 'भाग आपके पास है।', '部品はあなたが担当しています。', 'القطعة في عهدتك.')),
    (S: ('Quando terminar, ela é medida e entregue ao MultiProject.', 'When you finish, it is measured and delivered to MultiProject.', 'Cuando termine, se mide y se entrega a MultiProject.', 'Quando hai finito, viene misurato e consegnato a MultiProject.', 'Quand vous aurez fini, elle est mesurée et remise à MultiProject.', 'Wenn Sie fertig sind, wird es gemessen und an MultiProject übergeben.', 'Когда закончите, она измеряется и передаётся в MultiProject.', '完成后会测量并交付给 MultiProject。', 'पूरा होने पर इसे मापकर MultiProject को दिया जाता है।', '完了すると、測定してMultiProjectに渡します。', 'عند الانتهاء تُقاس وتُسلَّم إلى MultiProject.')),
    (S: ('Entregar ao MultiProject', 'Deliver to MultiProject', 'Entregar a MultiProject', 'Consegna a MultiProject', 'Remettre à MultiProject', 'An MultiProject übergeben', 'Передать в MultiProject', '交付给 MultiProject', 'MultiProject को दें', 'MultiProjectに渡す', 'التسليم إلى MultiProject')),
    (S: ('Pronto.', 'Done.', 'Listo.', 'Fatto.', 'Terminé.', 'Fertig.', 'Готово.', '完成。', 'पूरा हुआ।', '完了。', 'تم.')),
    (S: ('A peça foi desenhada, medida e salva.', 'The part was drawn, measured and saved.', 'La pieza se dibujó, midió y guardó.', 'Il pezzo è stato disegnato, misurato e salvato.', 'La pièce a été dessinée, mesurée et enregistrée.', 'Das Teil wurde gezeichnet, gemessen und gespeichert.', 'Деталь начерчена, измерена и сохранена.', '零件已绘制、测量并保存。', 'भाग बनाया, मापा और सहेजा गया।', '部品を作図し、測定して保存しました。', 'رُسمت القطعة وقيست وحُفظت.')),
    (S: ('A peça foi medida e entregue ao MultiProject.', 'The part was measured and delivered to MultiProject.', 'La pieza se midió y se entregó a MultiProject.', 'Il pezzo è stato misurato e consegnato a MultiProject.', 'La pièce a été mesurée et remise à MultiProject.', 'Das Teil wurde gemessen und an MultiProject übergeben.', 'Деталь измерена и передана в MultiProject.', '零件已测量并交付给 MultiProject。', 'भाग मापकर MultiProject को दिया गया।', '部品を測定し、MultiProjectに渡しました。', 'قيست القطعة وسُلِّمت إلى MultiProject.')),
    (S: ('Ficha da tarefa', 'Task sheet', 'Ficha de la tarea', 'Scheda dell''attività', 'Fiche de la tâche', 'Aufgabenblatt', 'Карточка задачи', '任务单', 'कार्य शीट', 'タスクシート', 'بطاقة المهمة')),
    (S: ('Novo script no MNote2...', 'New script in MNote2...', 'Nuevo script en MNote2...', 'Nuovo script in MNote2...', 'Nouveau script dans MNote2...', 'Neues Skript in MNote2...', 'Новый скрипт в MNote2...', '在 MNote2 中新建脚本...', 'MNote2 में नई स्क्रिप्ट...', 'MNote2で新規スクリプト...', 'نص برمجي جديد في MNote2...')),
    (S: ('Abrir script no MNote2...', 'Open script in MNote2...', 'Abrir script en MNote2...', 'Apri script in MNote2...', 'Ouvrir un script dans MNote2...', 'Skript in MNote2 öffnen...', 'Открыть скрипт в MNote2...', '在 MNote2 中打开脚本...', 'MNote2 में स्क्रिप्ट खोलें...', 'MNote2でスクリプトを開く...', 'فتح نص برمجي في MNote2...')),
    (S: ('Abrir script no MNote2', 'Open script in MNote2', 'Abrir script en MNote2', 'Apri script in MNote2', 'Ouvrir un script dans MNote2', 'Skript in MNote2 öffnen', 'Открыть скрипт в MNote2', '在 MNote2 中打开脚本', 'MNote2 में स्क्रिप्ट खोलें', 'MNote2でスクリプトを開く', 'فتح نص برمجي في MNote2')),
    (S: ('Gerar script com IA...', 'Generate script with AI...', 'Generar script con IA...', 'Genera script con IA...', 'Générer un script par IA...', 'Skript mit KI erzeugen...', 'Создать скрипт с помощью ИИ...', '用 AI 生成脚本...', 'AI से स्क्रिप्ट बनाएँ...', 'AIでスクリプトを生成...', 'إنشاء نص برمجي بالذكاء الاصطناعي...')),
    (S: ('Gerar script com IA', 'Generate script with AI', 'Generar script con IA', 'Genera script con IA', 'Générer un script par IA', 'Skript mit KI erzeugen', 'Создать скрипт с помощью ИИ', '用 AI 生成脚本', 'AI से स्क्रिप्ट बनाएँ', 'AIでスクリプトを生成', 'إنشاء نص برمجي بالذكاء الاصطناعي')),
    (S: ('Script do MultiCAD', 'MultiCAD script', 'Script de MultiCAD', 'Script di MultiCAD', 'Script MultiCAD', 'MultiCAD-Skript', 'Скрипт MultiCAD', 'MultiCAD 脚本', 'MultiCAD स्क्रिप्ट', 'MultiCADスクリプト', 'نص برمجي لـ MultiCAD')),
    (S: ('Salvar novo script', 'Save new script', 'Guardar nuevo script', 'Salva nuovo script', 'Enregistrer le nouveau script', 'Neues Skript speichern', 'Сохранить новый скрипт', '保存新脚本', 'नई स्क्रिप्ट सहेजें', '新規スクリプトを保存', 'حفظ النص البرمجي الجديد')),
    (S: ('Use a extensão .mcscript.', 'Use the .mcscript extension.', 'Use la extensión .mcscript.', 'Usa l''estensione .mcscript.', 'Utilisez l''extension .mcscript.', 'Verwenden Sie die Endung .mcscript.', 'Используйте расширение .mcscript.', '请使用 .mcscript 扩展名。', '.mcscript एक्सटेंशन का उपयोग करें।', '拡張子 .mcscript を使ってください。', 'استخدم الامتداد .mcscript.')),
    (S: ('Já existe um script com este nome. Escolha outro.', 'A script with this name already exists. Choose another.', 'Ya existe un script con este nombre. Elija otro.', 'Esiste già uno script con questo nome. Scegline un altro.', 'Un script porte déjà ce nom. Choisissez-en un autre.', 'Ein Skript mit diesem Namen existiert bereits. Wählen Sie einen anderen.', 'Скрипт с таким именем уже есть. Выберите другое.', '已存在同名脚本，请换一个名称。', 'इस नाम की स्क्रिप्ट पहले से है। दूसरा नाम चुनें।', '同じ名前のスクリプトがあります。別の名前にしてください。', 'يوجد نص برمجي بهذا الاسم. اختر اسمًا آخر.')),
    (S: ('O MNote2, que edita e roda os scripts, não foi encontrado. Deseja indicar onde ele está?', 'MNote2, which edits and runs the scripts, was not found. Do you want to show where it is?', 'No se encontró MNote2, que edita y ejecuta los scripts. ¿Desea indicar dónde está?', 'MNote2, che modifica ed esegue gli script, non è stato trovato. Vuoi indicare dove si trova?', 'MNote2, qui modifie et exécute les scripts, est introuvable. Voulez-vous indiquer où il est ?', 'MNote2, das die Skripte bearbeitet und ausführt, wurde nicht gefunden. Möchten Sie angeben, wo es liegt?', 'MNote2, который редактирует и запускает скрипты, не найден. Указать, где он находится?', '未找到用于编辑和运行脚本的 MNote2。要指定它的位置吗？', 'स्क्रिप्ट संपादित करने और चलाने वाला MNote2 नहीं मिला। क्या आप बताना चाहेंगे कि वह कहाँ है?', 'スクリプトを編集・実行するMNote2が見つかりません。場所を指定しますか？', 'لم يُعثر على MNote2 الذي يحرر النصوص البرمجية ويشغلها. هل تريد تحديد مكانه؟')),
    (S: ('O MNote2 já está aberto e vai fechar para abrir este script. Salve lá o que você mudou antes de continuar. Script: %s. Abrir agora?', 'MNote2 is already open and will close to open this script. Save your changes there before continuing. Script: %s. Open now?', 'MNote2 ya está abierto y se cerrará para abrir este script. Guarde allí sus cambios antes de continuar. Script: %s. ¿Abrir ahora?', 'MNote2 è già aperto e si chiuderà per aprire questo script. Salva lì le modifiche prima di continuare. Script: %s. Aprire ora?', 'MNote2 est déjà ouvert et se fermera pour ouvrir ce script. Enregistrez-y vos modifications avant de continuer. Script : %s. Ouvrir maintenant ?', 'MNote2 ist bereits geöffnet und wird geschlossen, um dieses Skript zu öffnen. Speichern Sie dort zuerst Ihre Änderungen. Skript: %s. Jetzt öffnen?', 'MNote2 уже открыт и закроется, чтобы открыть этот скрипт. Сначала сохраните в нём изменения. Скрипт: %s. Открыть сейчас?', 'MNote2 已打开，打开此脚本时它将关闭。请先在其中保存更改。脚本：%s。现在打开吗？', 'MNote2 पहले से खुला है और यह स्क्रिप्ट खोलने के लिए बंद होगा। पहले वहाँ अपने बदलाव सहेजें। स्क्रिप्ट: %s। अभी खोलें?', 'MNote2はすでに開いており、このスクリプトを開くために閉じます。先に変更を保存してください。スクリプト: %s。今すぐ開きますか？', 'برنامج MNote2 مفتوح وسيُغلق لفتح هذا النص البرمجي. احفظ تغييراتك فيه أولًا. النص: %s. هل تريد الفتح الآن؟')),
    (S: ('Onde está o MNote2?', 'Where is MNote2?', '¿Dónde está MNote2?', 'Dov''è MNote2?', 'Où est MNote2 ?', 'Wo ist MNote2?', 'Где находится MNote2?', 'MNote2 在哪里？', 'MNote2 कहाँ है?', 'MNote2の場所', 'أين يوجد MNote2؟')),
    (S: ('Descreva a peça e suas dimensões em mm:', 'Describe the part and its dimensions in mm:', 'Describa la pieza y sus medidas en mm:', 'Descrivi il pezzo e le sue misure in mm:', 'Décrivez la pièce et ses dimensions en mm :', 'Beschreiben Sie das Teil und seine Maße in mm:', 'Опишите деталь и её размеры в мм:', '描述零件及其尺寸（毫米）：', 'भाग और उसके माप mm में बताएँ:', '部品と寸法（mm）を説明してください:', 'صف القطعة وأبعادها بالمليمتر:')),
    (S: ('A IA não respondeu', 'The AI did not answer', 'La IA no respondió', 'L''IA non ha risposto', 'L''IA n''a pas répondu', 'Die KI hat nicht geantwortet', 'ИИ не ответил', 'AI 没有响应', 'AI ने उत्तर नहीं दिया', 'AIが応答しませんでした', 'لم يرد الذكاء الاصطناعي')),
    (S: ('A IA não devolveu só o script. Tente de novo.', 'The AI did not return only the script. Try again.', 'La IA no devolvió solo el script. Inténtelo de nuevo.', 'L''IA non ha restituito solo lo script. Riprova.', 'L''IA n''a pas renvoyé uniquement le script. Réessayez.', 'Die KI hat nicht nur das Skript geliefert. Versuchen Sie es erneut.', 'ИИ вернул не только скрипт. Попробуйте ещё раз.', 'AI 返回的不只是脚本，请重试。', 'AI ने केवल स्क्रिप्ट नहीं दी। फिर कोशिश करें।', 'AIがスクリプト以外も返しました。もう一度お試しください。', 'لم يُرجع الذكاء الاصطناعي النص البرمجي وحده. حاول مرة أخرى.')),
    (S: ('O script tem erro na linha %d, coluna %d: %s', 'The script has an error at line %d, column %d: %s', 'El script tiene un error en la línea %d, columna %d: %s', 'Lo script ha un errore alla riga %d, colonna %d: %s', 'Le script a une erreur à la ligne %d, colonne %d : %s', 'Das Skript hat einen Fehler in Zeile %d, Spalte %d: %s', 'Ошибка в скрипте, строка %d, столбец %d: %s', '脚本第 %d 行第 %d 列有错误：%s', 'स्क्रिप्ट में पंक्ति %d, स्तंभ %d पर त्रुटि: %s', 'スクリプトの%d行%d列にエラー: %s', 'في النص البرمجي خطأ في السطر %d، العمود %d: %s')),
    (S: ('O script não criou nenhum sólido.', 'The script did not create any solid.', 'El script no creó ningún sólido.', 'Lo script non ha creato alcun solido.', 'Le script n''a créé aucun solide.', 'Das Skript hat keinen Körper erzeugt.', 'Скрипт не создал ни одного тела.', '脚本没有创建任何实体。', 'स्क्रिप्ट ने कोई ठोस नहीं बनाया।', 'スクリプトはソリッドを作成しませんでした。', 'لم ينشئ النص البرمجي أي مجسم.')),
    (S: ('A peça do script não ficou fechada', 'The script''s part is not closed', 'La pieza del script no quedó cerrada', 'Il pezzo dello script non è chiuso', 'La pièce du script n''est pas fermée', 'Das Teil des Skripts ist nicht geschlossen', 'Деталь из скрипта не замкнута', '脚本生成的零件未封闭', 'स्क्रिप्ट का भाग बंद नहीं है', 'スクリプトの部品が閉じていません', 'قطعة النص البرمجي غير مغلقة')),
    (S: ('O script funciona e a peça tem %s mm³. Salvar e abrir no MNote2?', 'The script works and the part has %s mm³. Save it and open in MNote2?', 'El script funciona y la pieza tiene %s mm³. ¿Guardar y abrir en MNote2?', 'Lo script funziona e il pezzo ha %s mm³. Salvare e aprire in MNote2?', 'Le script fonctionne et la pièce fait %s mm³. Enregistrer et ouvrir dans MNote2 ?', 'Das Skript funktioniert, das Teil hat %s mm³. Speichern und in MNote2 öffnen?', 'Скрипт работает, объём детали %s мм³. Сохранить и открыть в MNote2?', '脚本可用，零件体积为 %s mm³。保存并在 MNote2 中打开？', 'स्क्रिप्ट काम करती है और भाग %s mm³ का है। सहेजकर MNote2 में खोलें?', 'スクリプトは動作し、部品は %s mm³ です。保存してMNote2で開きますか？', 'النص البرمجي يعمل وحجم القطعة %s مم³. هل تريد حفظه وفتحه في MNote2؟'))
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
