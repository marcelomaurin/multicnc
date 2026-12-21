unit multicam_i18n;

{ GERADO por tools/gen_app_i18n.py a partir de multicam/src/app/multicam_i18n.txt.
  Nao edite aqui: edite o .txt e gere de novo.
  Registra as traducoes da interface na tabela da suite (multisuite_i18n). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

implementation

uses multisuite_i18n;

const
  MULTICAM_I18N_TR: array[0..28] of TTrEntry = (
    (S: (
      'Percursos de fresamento 2,5D para router CNC  /  MultiSuite',
      '2.5D milling toolpaths for CNC routers  /  MultiSuite',
      'Trayectorias de fresado 2,5D para router CNC  /  MultiSuite',
      'Percorsi di fresatura 2,5D per router CNC  /  MultiSuite',
      'Parcours de fraisage 2,5D pour défonceuse CNC  /  MultiSuite',
      '2,5D-Fräsbahnen für CNC-Fräsen  /  MultiSuite',
      'Траектории фрезерования 2,5D для фрезера ЧПУ  /  MultiSuite',
      '数控雕刻机 2.5D 铣削路径  /  MultiSuite',
      'CNC राउटर के लिए 2.5D मिलिंग टूलपाथ  /  MultiSuite',
      'CNCルーター用 2.5D 切削パス  /  MultiSuite',
      'مسارات تفريز 2.5D لراوتر CNC  /  MultiSuite'
    )),
    (S: (
      'Abra a peca ou informe as medidas do perfil retangular.',
      'Open the part or enter the rectangular profile dimensions.',
      'Abra la pieza o indique las medidas del perfil rectangular.',
      'Apri il pezzo o inserisci le misure del profilo rettangolare.',
      'Ouvrez la pièce ou saisissez les dimensions du profil rectangulaire.',
      'Öffnen Sie das Teil oder geben Sie die Maße des Rechteckprofils ein.',
      'Откройте деталь или введите размеры прямоугольного профиля.',
      '打开零件或输入矩形轮廓的尺寸。',
      'पार्ट खोलें या आयताकार प्रोफ़ाइल के माप दर्ज करें।',
      '部品を開くか、長方形プロファイルの寸法を入力してください。',
      'افتح القطعة أو أدخل أبعاد المقطع المستطيل.'
    )),
    (S: (
      'Validar e exportar G-code',
      'Validate and export G-code',
      'Validar y exportar G-code',
      'Convalida ed esporta G-code',
      'Valider et exporter le G-code',
      'G-Code prüfen und exportieren',
      'Проверить и экспортировать G-код',
      '验证并导出 G 代码',
      'G-code जांचें और निर्यात करें',
      'G コードを検証して書き出し',
      'تحقق وصدّر G-code'
    )),
    (S: (
      'Gerar percurso',
      'Generate toolpath',
      'Generar trayectoria',
      'Genera percorso',
      'Générer le parcours',
      'Fräsbahn erzeugen',
      'Построить траекторию',
      '生成刀路',
      'टूलपाथ बनाएं',
      'パスを生成',
      'إنشاء المسار'
    )),
    (S: (
      'Abrir peca (STL/OBJ)...',
      'Open part (STL/OBJ)...',
      'Abrir pieza (STL/OBJ)...',
      'Apri pezzo (STL/OBJ)...',
      'Ouvrir la pièce (STL/OBJ)...',
      'Teil öffnen (STL/OBJ)...',
      'Открыть деталь (STL/OBJ)...',
      '打开零件 (STL/OBJ)...',
      'पार्ट खोलें (STL/OBJ)...',
      '部品を開く (STL/OBJ)...',
      'فتح القطعة (STL/OBJ)...'
    )),
    (S: (
      'Operacoes encontradas na peca (desmarque o que nao quer usinar):',
      'Operations found in the part (uncheck what you do not want to machine):',
      'Operaciones encontradas en la pieza (desmarque lo que no quiera mecanizar):',
      'Operazioni trovate nel pezzo (deseleziona ciò che non vuoi lavorare):',
      'Opérations trouvées dans la pièce (décochez ce que vous ne voulez pas usiner) :',
      'Im Teil gefundene Operationen (abwählen, was nicht bearbeitet werden soll):',
      'Операции, найденные в детали (снимите отметку с ненужных):',
      '在零件中找到的操作（取消勾选不想加工的项）：',
      'पार्ट में मिले ऑपरेशन (जो मशीन नहीं करना है उसे अनचेक करें):',
      '部品で見つかった加工（加工しないものはチェックを外す）：',
      'العمليات الموجودة في القطعة (ألغِ تحديد ما لا تريد تشغيله):'
    )),
    (S: (
      'Operacoes encontradas na peca; desmarque o que nao quer usinar',
      'Operations found in the part; uncheck what you do not want to machine',
      'Operaciones encontradas en la pieza; desmarque lo que no quiera mecanizar',
      'Operazioni trovate nel pezzo; deseleziona ciò che non vuoi lavorare',
      'Opérations trouvées dans la pièce ; décochez ce que vous ne voulez pas usiner',
      'Im Teil gefundene Operationen; abwählen, was nicht bearbeitet werden soll',
      'Операции, найденные в детали; снимите отметку с ненужных',
      '在零件中找到的操作；取消勾选不想加工的项',
      'पार्ट में मिले ऑपरेशन; जो मशीन नहीं करना है उसे अनचेक करें',
      '部品で見つかった加工。加工しないものはチェックを外す',
      'العمليات الموجودة في القطعة؛ ألغِ تحديد ما لا تريد تشغيله'
    )),
    (S: (
      'PECA',
      'PART',
      'PIEZA',
      'PEZZO',
      'PIÈCE',
      'TEIL',
      'ДЕТАЛЬ',
      '零件',
      'पार्ट',
      '部品',
      'القطعة'
    )),
    (S: (
      'MATERIAL E PERFIL',
      'STOCK AND PROFILE',
      'MATERIAL Y PERFIL',
      'MATERIALE E PROFILO',
      'MATIÈRE ET PROFIL',
      'MATERIAL UND PROFIL',
      'ЗАГОТОВКА И ПРОФИЛЬ',
      '材料与轮廓',
      'सामग्री और प्रोफ़ाइल',
      '材料とプロファイル',
      'المادة والمقطع'
    )),
    (S: (
      'FERRAMENTA',
      'TOOL',
      'HERRAMIENTA',
      'UTENSILE',
      'OUTIL',
      'WERKZEUG',
      'ИНСТРУМЕНТ',
      '刀具',
      'टूल',
      '工具',
      'الأداة'
    )),
    (S: (
      'CORTE',
      'CUTTING',
      'CORTE',
      'TAGLIO',
      'COUPE',
      'SCHNITT',
      'РЕЗАНИЕ',
      '切削',
      'कटिंग',
      '切削',
      'القطع'
    )),
    (S: (
      'REGISTRO',
      'LOG',
      'REGISTRO',
      'REGISTRO',
      'JOURNAL',
      'PROTOKOLL',
      'ЖУРНАЛ',
      '日志',
      'लॉग',
      'ログ',
      'السجل'
    )),
    (S: (
      'Largura X (mm)',
      'Width X (mm)',
      'Ancho X (mm)',
      'Larghezza X (mm)',
      'Largeur X (mm)',
      'Breite X (mm)',
      'Ширина X (мм)',
      '宽度 X (mm)',
      'चौड़ाई X (mm)',
      '幅 X (mm)',
      'العرض X (مم)'
    )),
    (S: (
      'Altura Y (mm)',
      'Height Y (mm)',
      'Alto Y (mm)',
      'Altezza Y (mm)',
      'Hauteur Y (mm)',
      'Höhe Y (mm)',
      'Высота Y (мм)',
      '高度 Y (mm)',
      'ऊंचाई Y (mm)',
      '高さ Y (mm)',
      'الارتفاع Y (مم)'
    )),
    (S: (
      'Profundidade final (mm)',
      'Final depth (mm)',
      'Profundidad final (mm)',
      'Profondità finale (mm)',
      'Profondeur finale (mm)',
      'Endtiefe (mm)',
      'Конечная глубина (мм)',
      '最终深度 (mm)',
      'अंतिम गहराई (mm)',
      '最終深さ (mm)',
      'العمق النهائي (مم)'
    )),
    (S: (
      'Pontes no contorno',
      'Contour tabs',
      'Puentes en el contorno',
      'Ponticelli sul contorno',
      'Attaches du contour',
      'Haltestege am Umriss',
      'Перемычки контура',
      '轮廓连接桥',
      'कंटूर टैब',
      '輪郭のタブ',
      'جسور المحيط'
    )),
    (S: (
      'Diametro da fresa (mm)',
      'Cutter diameter (mm)',
      'Diámetro de la fresa (mm)',
      'Diametro della fresa (mm)',
      'Diamètre de la fraise (mm)',
      'Fräserdurchmesser (mm)',
      'Диаметр фрезы (мм)',
      '铣刀直径 (mm)',
      'कटर व्यास (mm)',
      'カッター径 (mm)',
      'قطر الفريزة (مم)'
    )),
    (S: (
      'Passo vertical (mm)',
      'Step-down (mm)',
      'Paso vertical (mm)',
      'Passo verticale (mm)',
      'Passe verticale (mm)',
      'Zustellung (mm)',
      'Шаг по Z (мм)',
      '每层下刀 (mm)',
      'स्टेप-डाउन (mm)',
      '切込み深さ (mm)',
      'الخطوة الرأسية (مم)'
    )),
    (S: (
      'Z seguro (mm)',
      'Safe Z (mm)',
      'Z seguro (mm)',
      'Z di sicurezza (mm)',
      'Z de sécurité (mm)',
      'Sicherheits-Z (mm)',
      'Безопасная Z (мм)',
      '安全高度 Z (mm)',
      'सुरक्षित Z (mm)',
      '安全 Z (mm)',
      'Z الآمن (مم)'
    )),
    (S: (
      'Avanco (mm/min)',
      'Feed rate (mm/min)',
      'Avance (mm/min)',
      'Avanzamento (mm/min)',
      'Avance (mm/min)',
      'Vorschub (mm/min)',
      'Подача (мм/мин)',
      '进给 (mm/min)',
      'फ़ीड (mm/min)',
      '送り速度 (mm/min)',
      'التغذية (مم/دقيقة)'
    )),
    (S: (
      'Mergulho (mm/min)',
      'Plunge rate (mm/min)',
      'Penetración (mm/min)',
      'Affondamento (mm/min)',
      'Plongée (mm/min)',
      'Eintauchen (mm/min)',
      'Врезание (мм/мин)',
      '下刀速度 (mm/min)',
      'प्लंज (mm/min)',
      '突込み速度 (mm/min)',
      'الغوص (مم/دقيقة)'
    )),
    (S: (
      'Rotacao do spindle (RPM)',
      'Spindle speed (RPM)',
      'Velocidad del husillo (RPM)',
      'Velocità mandrino (RPM)',
      'Vitesse de broche (tr/min)',
      'Spindeldrehzahl (U/min)',
      'Обороты шпинделя (об/мин)',
      '主轴转速 (RPM)',
      'स्पिंडल गति (RPM)',
      '主軸回転数 (RPM)',
      'سرعة عمود الدوران (RPM)'
    )),
    (S: (
      'Avanco, mergulho e rotacao precisam ser configurados para a fresa e o material antes de exportar.',
      'Feed, plunge and spindle speed must be set for the cutter and material before exporting.',
      'Avance, penetración y velocidad deben configurarse para la fresa y el material antes de exportar.',
      'Avanzamento, affondamento e velocità vanno impostati per la fresa e il materiale prima di esportare.',
      'L''avance, la plongée et la vitesse doivent être réglées pour la fraise et la matière avant l''export.',
      'Vorschub, Eintauchen und Drehzahl müssen vor dem Export für Fräser und Material eingestellt werden.',
      'Перед экспортом задайте подачу, врезание и обороты для фрезы и материала.',
      '导出前必须根据铣刀和材料设置进给、下刀和转速。',
      'निर्यात से पहले कटर और सामग्री के लिए फ़ीड, प्लंज और गति सेट करें।',
      '書き出す前に、カッターと材料に合わせて送り・突込み・回転数を設定してください。',
      'يجب ضبط التغذية والغوص والسرعة للفريزة والمادة قبل التصدير.'
    )),
    (S: (
      'Percurso da peca: %d operacoes, %d movimentos',
      'Part toolpath: %d operations, %d moves',
      'Trayectoria de la pieza: %d operaciones, %d movimientos',
      'Percorso del pezzo: %d operazioni, %d movimenti',
      'Parcours de la pièce : %d opérations, %d mouvements',
      'Teilbahn: %d Operationen, %d Bewegungen',
      'Траектория детали: %d операций, %d перемещений',
      '零件刀路：%d 个操作，%d 个移动',
      'पार्ट टूलपाथ: %d ऑपरेशन, %d मूव',
      '部品パス: %d 加工、%d 移動',
      'مسار القطعة: %d عمليات، %d حركات'
    )),
    (S: (
      'Perfil retangular: %d movimentos',
      'Rectangular profile: %d moves',
      'Perfil rectangular: %d movimientos',
      'Profilo rettangolare: %d movimenti',
      'Profil rectangulaire : %d mouvements',
      'Rechteckprofil: %d Bewegungen',
      'Прямоугольный профиль: %d перемещений',
      '矩形轮廓：%d 个移动',
      'आयताकार प्रोफ़ाइल: %d मूव',
      '長方形プロファイル: %d 移動',
      'مقطع مستطيل: %d حركات'
    )),
    (S: (
      'G-code gerado: %s',
      'G-code generated: %s',
      'G-code generado: %s',
      'G-code generato: %s',
      'G-code généré : %s',
      'G-Code erzeugt: %s',
      'G-код создан: %s',
      '已生成 G 代码：%s',
      'G-code बनाया गया: %s',
      'G コードを生成: %s',
      'تم إنشاء G-code: %s'
    )),
    (S: (
      'Corrija os itens do registro antes de exportar.',
      'Fix the items in the log before exporting.',
      'Corrija los elementos del registro antes de exportar.',
      'Correggi le voci del registro prima di esportare.',
      'Corrigez les éléments du journal avant d''exporter.',
      'Beheben Sie die Punkte im Protokoll vor dem Export.',
      'Исправьте пункты журнала перед экспортом.',
      '导出前请修正日志中的问题。',
      'निर्यात से पहले लॉग की बातें ठीक करें।',
      '書き出す前にログの項目を修正してください。',
      'صحّح بنود السجل قبل التصدير.'
    )),
    (S: (
      'MultiCAM - CNC Router',
      'MultiCAM - CNC Router',
      'MultiCAM - Router CNC',
      'MultiCAM - Router CNC',
      'MultiCAM - Défonceuse CNC',
      'MultiCAM - CNC-Fräse',
      'MultiCAM - Фрезер ЧПУ',
      'MultiCAM - 数控雕刻机',
      'MultiCAM - CNC राउटर',
      'MultiCAM - CNC ルーター',
      'MultiCAM - راوتر CNC'
    )),
    (S: (
      'Configure ferramenta e corte antes de exportar.',
      'Set up the tool and cutting before exporting.',
      'Configure la herramienta y el corte antes de exportar.',
      'Configura utensile e taglio prima di esportare.',
      'Configurez l''outil et la coupe avant d''exporter.',
      'Werkzeug und Schnitt vor dem Export einstellen.',
      'Настройте инструмент и резание перед экспортом.',
      '导出前请设置刀具和切削参数。',
      'निर्यात से पहले टूल और कटिंग सेट करें।',
      '書き出す前に工具と切削条件を設定してください。',
      'اضبط الأداة والقطع قبل التصدير.'
    ))
  );

initialization
  SuiteRegisterTr(MULTICAM_I18N_TR);

end.
