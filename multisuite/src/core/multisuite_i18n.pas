unit multisuite_i18n;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Controls, Menus, ComCtrls, StdCtrls, Forms;

type
  TSuiteLang = (
    slPtBR, { Português (default) }
    slEnUS, { Inglês }
    slEsES, { Espanhol }
    slItIT, { Italiano }
    slFrFR, { Francês }
    slDeDE, { Alemão }
    slRuRU, { Russo }
    slZhCN, { Chinês }
    slHiIN, { Indiano (Hindi) }
    slJaJP, { Japonês }
    slArSA  { Árabe }
  );

const
  SUITE_LANG_CODES: array[TSuiteLang] of string = (
    'pt-BR', 'en-US', 'es-ES', 'it-IT', 'fr-FR',
    'de-DE', 'ru-RU', 'zh-CN', 'hi-IN', 'ja-JP', 'ar-SA'
  );

  SUITE_LANG_NAMES: array[TSuiteLang] of string = (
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

type
  { um texto em todos os idiomas; S[slPtBR] e o texto do codigo }
  TTrEntry = record
    S: array[TSuiteLang] of string;
  end;

function SuiteCurrentLang: TSuiteLang;
{ tabela de traducoes de um aplicativo (chame no initialization da unidade
  de traducoes do app); consultada depois da tabela da suite }
procedure SuiteRegisterTr(const Entries: array of TTrEntry);
procedure SuiteSetLang(ALang: TSuiteLang; ASave: Boolean = True);
function SuiteLangFromCode(const ACode: string): TSuiteLang;
function SuiteTr(const APtBR: string): string;
procedure SuiteTranslateForm(ARoot: TComponent);

implementation

uses
  IniFiles, LazFileUtils, LazUTF8, ExtCtrls;

const
  TR_TABLE: array[0..128] of TTrEntry = (
    (S: (
      'Modelagem paramétrica de peças  /  MultiSuite',
      'Parametric part modeling  /  MultiSuite',
      'Modelado paramétrico de piezas  /  MultiSuite',
      'Modellazione parametrica di parti  /  MultiSuite',
      'Modélisation paramétrique de pièces  /  MultiSuite',
      'Parametrische Bauteilmodellierung  /  MultiSuite',
      'Параметрическое моделирование деталей  /  MultiSuite',
      '参数化零件建模  /  MultiSuite',
      'पैरामीट्रिक पार्ट मॉडलिंग  /  MultiSuite',
      'パラメトリック部品モデリング  /  MultiSuite',
      'النمذجة البارامترية للأجزاء  /  MultiSuite'
    )),
    (S: (
      'Logos, textos, vetores e imagens para gravacao e corte a laser',
      'Logos, texts, vectors and images for laser engraving and cutting',
      'Logotipos, textos, vectores e imágenes para grabado y corte láser',
      'Loghi, testi, vettori e immagini per incisione e taglio laser',
      'Logos, textes, vecteurs et images pour gravure et découpe laser',
      'Logos, Texte, Vektoren und Bilder für Lasergravur und -schnitt',
      'Логотипы, тексты, векторы и изображения для лазерной гравировки и резки',
      '用于激光雕刻和切割的徽标、文字、矢量和图像',
      'लेज़र एनग्रेविंग और कटिंग के लिए लोगो, टेक्स्ट, वेक्टर और छवियां',
      'レーザー彫刻・切断用のロゴ、テキスト、ベクター、画像',
      'شعارات ونصوص ومتجهات وصور للنقش والقطع بالليزر'
    )),
    (S: (
      'Preparacao de placas  /  MultiSuite',
      'Board preparation  /  MultiSuite',
      'Preparación de placas  /  MultiSuite',
      'Preparazione schede  /  MultiSuite',
      'Préparation de cartes  /  MultiSuite',
      'Platinenvorbereitung  /  MultiSuite',
      'Подготовка плат  /  MultiSuite',
      '电路板准备  /  MultiSuite',
      'बोर्ड तैयारी  /  MultiSuite',
      '基板準備  /  MultiSuite',
      'إعداد اللوحات  /  MultiSuite'
    )),
    (S: (
      'Projeto de placas do zero  /  MultiSuite',
      'PCB design from scratch  /  MultiSuite',
      'Diseño de placas desde cero  /  MultiSuite',
      'Progettazione PCB da zero  /  MultiSuite',
      'Conception de PCB de zéro  /  MultiSuite',
      'Leiterplattendesign von Grund auf  /  MultiSuite',
      'Проектирование плат с нуля  /  MultiSuite',
      '从零开始的 PCB 设计  /  MultiSuite',
      'शुरू से पीसीबी डिज़ाइन  /  MultiSuite',
      'ゼロからの基板設計  /  MultiSuite',
      'تصميم اللوحات من الصفر  /  MultiSuite'
    )),
    (S: (
      'Projeto e usinagem de madeira  /  MultiSuite',
      'Wood design and machining  /  MultiSuite',
      'Diseño y mecanizado de madera  /  MultiSuite',
      'Progettazione e lavorazione legno  /  MultiSuite',
      'Conception et usinage du bois  /  MultiSuite',
      'Holzdesign und -bearbeitung  /  MultiSuite',
      'Проектирование и обработка дерева  /  MultiSuite',
      '木工设计与加工  /  MultiSuite',
      'लकड़ी डिज़ाइन और मशीनिंग  /  MultiSuite',
      '木工設計・加工  /  MultiSuite',
      'تصميم وتصنيع الأخشاب  /  MultiSuite'
    )),
    (S: (
      'Montagem Eletromecânica & Manual • MultiSuite',
      'Electromechanical Assembly & Manual • MultiSuite',
      'Ensamblaje Electromecánico y Manual • MultiSuite',
      'Assemblaggio Elettromeccanico e Manuale • MultiSuite',
      'Assemblage Électromécanique & Manuel • MultiSuite',
      'Elektromechanische Montage & Handbuch • MultiSuite',
      'Электромеханическая сборка и руководство • MultiSuite',
      '机电装配与手册 • MultiSuite',
      'इलेक्ट्रोमैकेनिकल असेंबली और मैनुअल • MultiSuite',
      '電気機械組立・マニュアル • MultiSuite',
      'التجميع الكهروميكانيكي والدليل • MultiSuite'
    )),
    (S: (
      'Simulacao fisica da montagem: estrutural, termica, modal, escoamento, sistema e circuitos',
      'Assembly physics simulation: structural, thermal, modal, flow, system and circuits',
      'Simulación física: estructural, térmica, modal, flujo, sistemas y circuitos',
      'Simulazione fisica: strutturale, termica, modale, flusso, sistema e circuiti',
      'Simulation physique : structurelle, thermique, modale, fluide, système et circuits',
      'Physikalische Simulation: Struktur, Thermik, Modal, Strömung, System und Schaltungen',
      'Физическое моделирование: прочность, тепло, модальный анализ, потоки, системы и цепи',
      '装配物理仿真：结构、热力学、模态、流体、系统与电路',
      'भौतिक सिमुलेशन: संरचनात्मक, थर्मल, मोडल, प्रवाह, सिस्टम और सर्किट',
      '物理シミュレーション：構造・熱・固有値・流体・システム・回路',
      'المحاكاة الفيزيائية: الهيكلي والحراري والتدفق والأنظمة والدوائر'
    )),
    (S: (
      'Gestao de projetos mecanicos e eletronicos  /  MultiSuite',
      'Mechanical and electronic project management  /  MultiSuite',
      'Gestión de proyectos mecánicos y electrónicos  /  MultiSuite',
      'Gestione progetti meccanici ed elettronici  /  MultiSuite',
      'Gestion de projets mécaniques et électroniques  /  MultiSuite',
      'Verwaltung mechanischer und elektronischer Projekte  /  MultiSuite',
      'Управление механическими и электронными проектами  /  MultiSuite',
      '机械与电子项目管理  /  MultiSuite',
      'यांत्रिक और इलेक्ट्रॉनिक परियोजना प्रबंधन  /  MultiSuite',
      '機械・電子プロジェクト管理  /  MultiSuite',
      'إدارة المشاريع الميكانيكية والإلكترونية  /  MultiSuite'
    )),
    (S: (
      'Fresagem de placas na CNC Router  /  MultiSuite',
      'PCB milling on CNC Router  /  MultiSuite',
      'Fresado de placas en CNC Router  /  MultiSuite',
      'Fresatura schede su CNC Router  /  MultiSuite',
      'Fraisage de cartes sur CNC Router  /  MultiSuite',
      'Platinenfräsen auf CNC-Router  /  MultiSuite',
      'Фрезерование плат на ЧПУ  /  MultiSuite',
      'CNC 雕刻机电路板铣削  /  MultiSuite',
      'सीएनसी राउटर पर पीसीबी मिलिंग  /  MultiSuite',
      'CNCルーターでの基板加工  /  MultiSuite',
      'تفريز اللوحات على جهاز CNC  /  MultiSuite'
    )),
    (S: (
      'Equipamentos e programas CNC',
      'CNC machines and programs',
      'Equipos y programas CNC',
      'Macchine e programmi CNC',
      'Équipements et programmes CNC',
      'CNC-Maschinen und -Programme',
      'Станки и программы ЧПУ',
      'CNC 设备与程序',
      'सीएनसी मशीनें और प्रोग्राम',
      'CNC機器とプログラム',
      'أجهزة وبرامج CNC'
    )),
    (S: ('Desfazer', 'Undo', 'Deshacer', 'Annulla', 'Annuler', 'Rückgängig', 'Отменить', '撤销', 'पूर्ववत करें', '元に戻す', 'تراجع')),
    (S: ('Refazer', 'Redo', 'Rehacer', 'Ripeti', 'Rétablir', 'Wiederholen', 'Повторить', '重做', 'फिर से करें', 'やり直し', 'إعادة')),
    (S: ('Novo', 'New', 'Nuevo', 'Nuovo', 'Nouveau', 'Neu', 'Создать', '新建', 'नया', '新規', 'جديد')),
    (S: ('Abrir', 'Open', 'Abrir', 'Apri', 'Ouvrir', 'Öffnen', 'Открыть', '打开', 'खोलें', '開く', 'فتح')),
    (S: ('Abrir...', 'Open...', 'Abrir...', 'Apri...', 'Ouvrir...', 'Öffnen...', 'Открыть...', '打开...', 'खोलें...', '開く...', 'فتح...')),
    (S: ('Salvar', 'Save', 'Guardar', 'Salva', 'Enregistrer', 'Speichern', 'Сохранить', '保存', 'सहेजें', '保存', 'حفظ')),
    (S: ('Salvar como', 'Save as', 'Guardar como', 'Salva con nome', 'Enregistrer sous', 'Speichern unter', 'Сохранить как', '另存为', 'इस रूप में सहेजें', '名前を付けて保存', 'حفظ باسم')),
    (S: ('Salvar como...', 'Save as...', 'Guardar como...', 'Salva con nome...', 'Enregistrer sous...', 'Speichern unter...', 'Сохранить как...', '另存为...', 'इस रूप में सहेजें...', '名前を付けて保存...', 'حفظ باسم...')),
    (S: ('Sair', 'Exit', 'Salir', 'Esci', 'Quitter', 'Beenden', 'Выход', '退出', 'बाहर निकलें', '終了', 'خروج')),
    (S: ('Fechar', 'Close', 'Cerrar', 'Chiudi', 'Fermer', 'Schließen', 'Закрыть', '关闭', 'बंद करें', '閉じる', 'إغلاق')),
    (S: ('Cancelar', 'Cancel', 'Cancelar', 'Annulla', 'Annuler', 'Abbrechen', 'Отмена', '取消', 'रद्द करें', 'キャンセル', 'إلغاء')),
    (S: ('Aplicar', 'Apply', 'Aplicar', 'Applica', 'Appliquer', 'Anwenden', 'Применить', '应用', 'लागू करें', '適用', 'تطبيق')),
    (S: ('Arquivo', 'File', 'Archivo', 'File', 'Fichier', 'Datei', 'Файл', '文件', 'फ़ाइल', 'ファイル', 'ملف')),
    (S: ('Editar', 'Edit', 'Editar', 'Modifica', 'Édition', 'Bearbeiten', 'Правка', '编辑', 'संपादित करें', '編集', 'تحرير')),
    (S: ('Exibir', 'View', 'Ver', 'Visualizza', 'Affichage', 'Ansicht', 'Вид', '视图', 'देखें', '表示', 'عرض')),
    (S: ('Inserir', 'Insert', 'Insertar', 'Inserisci', 'Insérer', 'Einfügen', 'Вставка', '插入', 'सम्मिलित करें', '挿入', 'إدراج')),
    (S: ('Programar', 'Program', 'Programar', 'Programmare', 'Programmer', 'Programmieren', 'Программирование', '编程', 'प्रोग्रामिंग', 'プログラミング', 'البرمجة')),
    (S: ('Digitalização 3D com Kinect', '3D scanning with Kinect', 'Escaneo 3D con Kinect', 'Scansione 3D con Kinect', 'Numérisation 3D avec Kinect', '3D-Scan mit Kinect', '3D-сканирование с Kinect', '使用 Kinect 进行 3D 扫描', 'Kinect से 3D स्कैनिंग', 'Kinect による 3D スキャン', 'مسح ثلاثي الأبعاد باستخدام Kinect')),
    (S: ('Programação, código e scripts', 'Programming, code and scripts', 'Programación, código y scripts', 'Programmazione, codice e script', 'Programmation, code et scripts', 'Programmierung, Code und Skripte', 'Программирование, код и скрипты', '编程、代码和脚本', 'प्रोग्रामिंग, कोड और स्क्रिप्ट', 'プログラミング、コードとスクリプト', 'البرمجة والكود والبرامج النصية')),
    (S: ('Edite programas, scripts e firmware com o MNote2.', 'Edit programs, scripts and firmware with MNote2.', 'Edite programas, scripts y firmware con MNote2.', 'Modifica programmi, script e firmware con MNote2.', 'Modifiez programmes, scripts et firmware avec MNote2.', 'Programme, Skripte und Firmware mit MNote2 bearbeiten.', 'Редактируйте программы, скрипты и прошивки в MNote2.', '使用 MNote2 编辑程序、脚本和固件。', 'MNote2 से प्रोग्राम, स्क्रिप्ट और फर्मवेयर संपादित करें।', 'MNote2でプログラム、スクリプト、ファームウェアを編集します。', 'حرر البرامج والبرامج النصية والبرامج الثابتة باستخدام MNote2.')),
    (S: ('Ferramentas', 'Tools', 'Herramientas', 'Strumenti', 'Outils', 'Werkzeuge', 'Инструменты', '工具', 'उपकरण', 'ツール', 'أدوات')),
    (S: ('Sobre', 'About', 'Acerca de', 'Informazioni', 'À propos', 'Über', 'О программе', '关于', 'के बारे में', '情報', 'حول')),
    (S: ('Ajuda', 'Help', 'Ayuda', 'Aiuto', 'Aide', 'Hilfe', 'Справка', '帮助', 'सहायता', 'ヘルプ', 'مساعدة')),
    (S: ('Operações', 'Features', 'Operaciones', 'Funzioni', 'Fonctions', 'Features', 'Операции', '特征', 'फ़ीचर', 'フィーチャー', 'الميزات')),
    (S: ('Esboço', 'Sketch', 'Croquis', 'Schizzo', 'Esquisse', 'Skizze', 'Эскиз', '草图', 'स्केच', 'スケッチ', 'رسم')),
    (S: ('Avaliar', 'Evaluate', 'Evaluar', 'Valuta', 'Évaluer', 'Evaluieren', 'Оценка', '评估', 'मूल्यांकन', '評価', 'تقييم')),
    (S: ('Exportar', 'Export', 'Exportar', 'Esporta', 'Exporter', 'Exportieren', 'Экспорт', '导出', 'निर्यात', 'エクスポート', 'تصدير')),
    (S: ('Importar', 'Import', 'Importar', 'Importa', 'Importer', 'Importieren', 'Импорт', '导入', 'आयात', 'インポート', 'استيراد')),
    (S: ('Configurações', 'Settings', 'Configuración', 'Impostazioni', 'Paramètres', 'Einstellungen', 'Настройки', '设置', 'सेटिंग्स', '設定', 'الإعدادات')),
    (S: ('Conectar', 'Connect', 'Conectar', 'Connetti', 'Connecter', 'Verbinden', 'Подключить', '连接', 'कनेक्ट करें', '接続', 'اتصال')),
    (S: ('Desconectar', 'Disconnect', 'Desconectar', 'Disconnetti', 'Déconnecter', 'Trennen', 'Отключить', '断开', 'डिस्कनेक्ट करें', '切断', 'قطع الاتصال')),
    (S: ('Iniciar', 'Start', 'Iniciar', 'Avvia', 'Démarrer', 'Starten', 'Старт', '开始', 'प्रारंभ करें', '開始', 'بدء')),
    (S: ('Pausar', 'Pause', 'Pausar', 'Pausa', 'Pause', 'Pause', 'Пауза', '暂停', 'रोकें', '一時停止', 'إيقاف مؤقت')),
    (S: ('Parar', 'Stop', 'Detener', 'Ferma', 'Arrêter', 'Stopp', 'Стоп', '停止', 'रोकें', '停止', 'إيقاف')),
    (S: ('Simular', 'Simulate', 'Simular', 'Simula', 'Simuler', 'Simulieren', 'Симуляция', '仿真', 'सिमुलेट करें', 'シミュレーション', 'محاكاة')),
    (S: ('Gerar G-code', 'Generate G-code', 'Generar G-code', 'Genera G-code', 'Générer G-code', 'G-Code erzeugen', 'Создать G-код', '生成 G 代码', 'G-code जनरेट करें', 'Gコード生成', 'إنشاء G-code')),
    (S: ('Ressalto extrudado', 'Extruded Boss', 'Saliente extruir', 'Estrusione', 'Bossage extrudé', 'Linear ausgetragen', 'Вытянутая бобышка', '拉伸凸台', 'एक्सट्रूडेड बॉस', '押し出しボス', 'بثق بارز')),
    (S: ('Ressalto revolucionado', 'Revolved Boss', 'Saliente revolución', 'Rivoluzione', 'Bossage avec révolution', 'Rotationsaufsatz', 'Повернутая бобышка', '旋转凸台', 'रिवॉल्व्ड बॉस', '回転ボス', 'بثق دوراني')),
    (S: ('Ressalto varrido', 'Swept Boss', 'Saliente barrido', 'Sweep', 'Bossage balayé', 'Ausgetragenes Profil', 'Бобышка по траектории', '扫描凸台', 'स्वेप्ट बॉस', 'スイープボス', 'بثق مسحوب')),
    (S: ('Corte extrudado', 'Extruded Cut', 'Corte extruir', 'Taglio estruso', 'Enlèvement extrudé', 'Linearer Schnitt', 'Вытянутый вырез', '拉伸切除', 'एक्सट्रूडेड कट', '押し出しカット', 'قطع بالبثق')),
    (S: ('Corte revolucionado', 'Revolved Cut', 'Corte revolución', 'Taglio rivoluzione', 'Enlèvement révolution', 'Rotationsschnitt', 'Повернутый вырез', '旋转切除', 'रिवॉल्व्ड कट', '回転カット', 'قطع دوراني')),
    (S: ('Corte varrido', 'Swept Cut', 'Corte barrido', 'Taglio sweep', 'Enlèvement balayé', 'Schnitt entlang Bahn', 'Вырез по траектории', '扫描切除', 'स्वेप्ट कट', 'スイープカット', 'قطع مسحوب')),
    (S: ('Plano', 'Plane', 'Plano', 'Piano', 'Plan', 'Ebene', 'Плоскость', '基准面', 'प्लेन', '平面', 'مستوى')),
    (S: ('Furo', 'Hole', 'Taladro', 'Foro', 'Perçage', 'Bohrung', 'Отверстие', '孔', 'छेद', '穴', 'ثقب')),
    (S: ('Rosca', 'Thread', 'Rosca', 'Filettatura', 'Filetage', 'Gewinde', 'Резьба', '螺纹', 'थ्रेड', 'ねじ', 'سن لولبي')),
    (S: ('Engrenagem', 'Gear', 'Engranaje', 'Ingranaggio', 'Engrenage', 'Zahnrad', 'Шестерня', '齿轮', 'गियर', '歯車', 'ترس')),
    (S: ('Padrão linear', 'Linear Pattern', 'Matriz lineal', 'Ripetizione lineare', 'Répétition linéaire', 'Lineares Muster', 'Линейный массив', '线性阵列', 'रैखिक पैटर्न', '直線パターン', 'نمط خطي')),
    (S: ('Padrão circular', 'Circular Pattern', 'Matriz circular', 'Ripetizione circolare', 'Répétition circulaire', 'Kreismuster', 'Круговой массив', '圆周阵列', 'वृत्ताकार पैटर्न', '円形パターン', 'نمط دائري')),
    (S: ('Espelhar', 'Mirror', 'Simetría', 'Specchia', 'Symétrie', 'Spiegeln', 'Зеркало', '镜像', 'मिरर', 'ミラー', 'مرآة')),
    (S: ('Filete', 'Fillet', 'Redondeo', 'Raccordo', 'Congé', 'Verrundung', 'Скругление', '圆角', 'फिलेट', 'フィレット', 'استدارة')),
    (S: ('Chanfro', 'Chamfer', 'Chaflán', 'Smusso', 'Chanfrein', 'Fase', 'Фаска', '倒角', 'चैम्फर', '面取り', 'شطف')),
    (S: ('Casca', 'Shell', 'Vaciado', 'Svuotamento', 'Coque', 'Schale', 'Оболочка', '抽壳', 'शेल', 'シェル', 'قشرة')),
    (S: ('Redimensionar', 'Resize / Scale', 'Redimensionar', 'Ridimensiona', 'Redimensionner', 'Skalieren', 'Масштаб', '缩放', 'आकार बदलें', 'サイズ変更', 'تغيير الحجم')),
    (S: ('Sair do esboço', 'Exit Sketch', 'Salir del croquis', 'Esci dallo schizzo', 'Quitter l''esquisse', 'Skizze schließen', 'Выйти из эскиза', '退出草图', 'स्केच से बाहर निकलें', 'スケッチ終了', 'إنهاء الرسم')),
    (S: ('Selecionar', 'Select', 'Seleccionar', 'Seleziona', 'Sélectionner', 'Auswählen', 'Выбрать', '选择', 'चुनें', '選択', 'تحديد')),
    (S: ('Linha', 'Line', 'Línea', 'Linea', 'Ligne', 'Linie', 'Линия', '直线', 'रेखा', '線', 'خط')),
    (S: ('Retângulo', 'Rectangle', 'Rectángulo', 'Rettangolo', 'Rectangle', 'Rechteck', 'Прямоугольник', '矩形', 'आयत', '長方形', 'مستطيل')),
    (S: ('Círculo', 'Circle', 'Círculo', 'Cerchio', 'Cercle', 'Kreis', 'Окружность', '圆', 'वृत्त', '円', 'دائرة')),
    (S: ('Arco 3 pts', '3-Pt Arc', 'Arco 3 pts', 'Arco 3 punti', 'Arc 3 pts', '3-Punkt-Bogen', 'Дуга по 3 точкам', '三点圆弧', '3-बिंदु चाप', '3点円弧', 'قوس 3 نقاط')),
    (S: ('Arco centro', 'Center Arc', 'Arco centro', 'Arco centro', 'Arc centre', 'Mittelpunktbogen', 'Дуга из центра', '圆心圆弧', 'केंद्र चाप', '中心円弧', 'قوس مركز')),
    (S: ('Ranhura', 'Slot', 'Ranura', 'Asola', 'Rainure', 'Langloch', 'Паз', '直槽口', 'स्लॉट', 'スロット', 'شق')),
    (S: ('Polígono', 'Polygon', 'Polígono', 'Poligono', 'Polygone', 'Polygon', 'Многоугольник', '多边形', 'बहुभुज', '多角形', 'مضلع')),
    (S: ('Texto', 'Text', 'Texto', 'Testo', 'Texte', 'Text', 'Текст', '文字', 'टेक्स्ट', 'テキスト', 'نص')),
    (S: ('Aparar', 'Trim', 'Recortar', 'Taglia', 'Ajuster', 'Trimmen', 'Отсечь', '剪裁', 'ट्रिम', 'トリム', 'قص')),
    (S: ('Cota', 'Dimension', 'Cota', 'Quota', 'Cotation', 'Bemaßung', 'Размер', '尺寸', 'आयाम', '寸法', 'بُعد')),
    (S: ('Relação', 'Relation', 'Relación', 'Relazione', 'Relation', 'Beziehung', 'Взаимосвязь', '几何关系', 'संबंध', '拘束', 'علاقة')),
    (S: ('Construção', 'Construction', 'Construcción', 'Costruzione', 'Construction', 'Konstruktion', 'Вспомогательная', '构造线', 'निर्माण', '作図', 'إنشائي')),
    (S: ('Excluir', 'Delete', 'Eliminar', 'Elimina', 'Supprimer', 'Löschen', 'Удалить', '删除', 'हटाएं', '削除', 'حذف')),
    (S: ('Grade', 'Grid', 'Rejilla', 'Griglia', 'Grille', 'Raster', 'Сетка', '网格', 'ग्रिड', 'グリッド', 'شبكة')),
    (S: ('Imã grade', 'Grid Snap', 'Ajuste rejilla', 'Aggancio griglia', 'Magnétisme grille', 'Rasterfang', 'Привязка к сетке', '网格捕捉', 'ग्रिड स्नैप', 'グリッドスナップ', 'التقاط الشبكة')),
    (S: ('Vista anterior', 'Previous View', 'Vista anterior', 'Vista precedente', 'Vue précédente', 'Vorherige Ansicht', 'Предыдущий вид', '上一视图', 'पिछला दृश्य', '前のビュー', 'العرض السابق')),
    (S: ('Roda mouse', 'Mouse Wheel', 'Rueda ratón', 'Rotella mouse', 'Molette souris', 'Mausrad', 'Колесо мыши', '鼠标滚轮', 'माउस व्हील', 'マウスホイール', 'عجلة الفأرة')),
    (S: ('Medir', 'Measure', 'Medir', 'Misura', 'Mesurer', 'Messen', 'Измерить', '测量', 'मापें', '測定', 'قياس')),
    (S: ('Massa', 'Mass', 'Masa', 'Massa', 'Masse', 'Masse', 'Масса', '质量', 'द्रव्यमान', '質量', 'الكتلة')),
    (S: ('Propriedades de massa', 'Mass Properties', 'Propiedades físicas', 'Proprietà di massa', 'Propriétés de masse', 'Masseneigenschaften', 'Массовые характеристики', '质量属性', 'द्रव्यमान गुण', '質量特性', 'خصائص الكتلة')),
    (S: ('Seção', 'Section', 'Sección', 'Sezione', 'Coupe', 'Schnitt', 'Сечение', '剖面', 'अनुभाग', '断面', 'مقطع')),
    (S: ('Material', 'Material', 'Material', 'Materiale', 'Matériau', 'Material', 'Материал', '材料', 'सामग्री', '材質', 'المادة')),
    (S: ('Frontal', 'Front', 'Alzado', 'Frontale', 'Face', 'Vorne', 'Спереди', '前视', 'सामने', '正面', 'أمامي')),
    (S: ('Superior', 'Top', 'Planta', 'Superiore', 'Dessus', 'Oben', 'Сверху', '俯视', 'ऊपर', '平面', 'علوي')),
    (S: ('Direita', 'Right', 'Vista lateral', 'Destra', 'Droite', 'Rechts', 'Справа', '右视', 'दाएं', '右側面', 'يمين')),
    (S: ('Isométrica', 'Isometric', 'Isométrica', 'Isometrica', 'Isométrique', 'Isometrisch', 'Изометрия', '等轴测', 'आइसोमेट्रिक', '等角投影', 'متساوي القياس')),
    (S: ('Normal a', 'Normal To', 'Normal a', 'Normale a', 'Normal à', 'Normal zu', 'Перпендикулярно', '正视于', 'लंबवत', '面に垂直', 'عمودي على')),
    (S: ('Enquadrar', 'Fit All', 'Zoom ajustar', 'Adatta tutto', 'Zoom tout', 'Alles einpassen', 'Вписать', '整屏显示', 'सभी फ़िट करें', '全体表示', 'ملاءمة الكل')),
    (S: ('Perspectiva', 'Perspective', 'Perspectiva', 'Prospettiva', 'Perspective', 'Perspektive', 'Перспектива', '透视', 'परिप्रेक्ष्य', '透視投影', 'منظور')),
    (S: ('Planos padrão', 'Standard Planes', 'Planos estándar', 'Piani standard', 'Plans standard', 'Standardebenen', 'Стандартные плоскости', '基准面', 'मानक प्लेन', '標準平面', 'المستويات القياسية')),
    (S: ('Reconstruir', 'Rebuild', 'Reconstruir', 'Ricostruisci', 'Reconstruire', 'Neu aufbauen', 'Перестроить', '重建', 'पुनर्निर्माण', '再構築', 'إعادة بناء')),
    (S: ('Modelar peça por IA...', 'AI 3D Modeling...', 'Modelar pieza por IA...', 'Modellazione 3D IA...', 'Modélisation 3D IA...', 'KI-3D-Modellierung...', 'ИИ 3D-моделирование...', 'AI 3D 建模...', 'AI 3D मॉडलिंग...', 'AI 3Dモデリング...', 'النمذجة ثلاثية الأبعاد بالذكاء الاصطناعي...')),
    (S: ('Configuração da IA...', 'AI Settings...', 'Configuración de IA...', 'Impostazioni IA...', 'Paramètres IA...', 'KI-Einstellungen...', 'Настройки ИИ...', 'AI 设置...', 'AI सेटिंग्स...', 'AI設定...', 'إعدادات الذكاء الاصطناعي...')),
    (S: ('Núcleo OpenCascade / Pascal', 'OpenCascade / Pascal Kernel', 'Núcleo OpenCascade / Pascal', 'Kernel OpenCascade / Pascal', 'Noyau OpenCascade / Pascal', 'OpenCascade / Pascal-Kernel', 'Ядро OpenCascade / Pascal', 'OpenCascade / Pascal 内核', 'OpenCascade / Pascal कर्नेल', 'OpenCascade / Pascal カーネル', 'نواة OpenCascade / Pascal')),
    (S: ('Renomear', 'Rename', 'Renombrar', 'Rinomina', 'Renommer', 'Umbenennen', 'Переименовать', '重命名', 'नाम बदलें', '名前の変更', 'إعادة تسمية')),
    (S: ('Mostrar volume', 'Show volume', 'Mostrar volumen', 'Mostra volume', 'Afficher le volume', 'Volumen anzeigen', 'Показать объем', '显示体积', 'आयतन दिखाएं', '体積を表示', 'إظهار الحجم')),
    (S: ('Mostrar peso', 'Show weight', 'Mostrar peso', 'Mostra peso', 'Afficher le poids', 'Gewicht anzeigen', 'Показать вес', '显示重量', 'वजन दिखाएं', '重量を表示', 'إظهار الوزن')),
    (S: ('Volume e peso...', 'Volume & weight...', 'Volumen y peso...', 'Volume e peso...', 'Volume et poids...', 'Volumen & Gewicht...', 'Объем и вес...', '体积与重量...', 'आयतन और वजन...', '体積と重量...', 'الحجم والوزن...')),
    (S: ('Conexão', 'Connection', 'Conexión', 'Connessione', 'Connexion', 'Verbindung', 'Подключение', '连接', 'कनेक्शन', '接続', 'الاتصال')),
    (S: ('Porta', 'Port', 'Puerto', 'Porta', 'Port', 'Port', 'Порт', '端口', 'पोर्ट', 'ポート', 'المنفذ')),
    (S: ('Velocidade', 'Speed', 'Velocidad', 'Velocità', 'Vitesse', 'Geschwindigkeit', 'Скорость', '速度', 'गति', '速度', 'السرعة')),
    (S: ('Enviar', 'Send', 'Enviar', 'Invia', 'Envoyer', 'Senden', 'Отправить', '发送', 'भेजें', '送信', 'إرسال')),
    (S: ('Limpar', 'Clear', 'Limpiar', 'Pulisci', 'Effacer', 'Leeren', 'Очистить', '清除', 'साफ़ करें', 'クリア', 'مسح')),
    (S: ('Carregar', 'Load', 'Cargar', 'Carica', 'Charger', 'Laden', 'Загрузить', '加载', 'लोड करें', '読込', 'تحميل')),
    (S: ('Gerar', 'Generate', 'Generar', 'Genera', 'Générer', 'Erzeugen', 'Создать', '生成', 'उत्पन्न करें', '生成', 'إنشاء')),
    (S: ('Fatiar', 'Slice', 'Laminar', 'Affetta', 'Trancher', 'Slicen', 'Нарезать', '切片', 'स्लाइस', 'スライス', 'تقطيع')),
    (S: ('Visualizar', 'Preview', 'Previsualizar', 'Anteprima', 'Aperçu', 'Vorschau', 'Предпросмотр', '预览', 'पूर्वावलोकन', 'プレビュー', 'معاينة')),
    (S: ('Camadas', 'Layers', 'Capas', 'Livelli', 'Couches', 'Ebenen', 'Слои', '图层', 'परतें', 'レイヤー', 'الطبقات')),
    (S: ('Temperatura', 'Temperature', 'Temperatura', 'Temperatura', 'Température', 'Temperatur', 'Температура', '温度', 'तापमान', '温度', 'الحرارة')),
    (S: ('Mesa', 'Bed / Table', 'Cama / Mesa', 'Piatto / Tavolo', 'Plateau / Table', 'Bett / Tisch', 'Стол', '热床/工作台', 'बेड / टेबल', 'ベッド/テーブル', 'الطاولة')),
    (S: ('Eixo', 'Axis', 'Eje', 'Asse', 'Axe', 'Achse', 'Ось', '轴', 'अक्ष', '軸', 'المحور')),
    (S: ('Origem', 'Origin', 'Origen', 'Origine', 'Origine', 'Ursprung', 'Начало', '原点', 'मूल', '原点', 'الأصل')),
    (S: ('Zerar', 'Zero / Home', 'Poner a cero', 'Azzera', 'Mise à zéro', 'Nullen', 'Обнулить', '归零', 'शून्य करें', 'ゼロ設定', 'تصفير')),
    (S: ('Mover', 'Move', 'Mover', 'Sposta', 'Déplacer', 'Bewegen', 'Переместить', '移动', 'स्थानांतरित करें', '移動', 'تحريك')),
    (S: ('Rotacionar', 'Rotate', 'Rotar', 'Ruota', 'Pivoter', 'Drehen', 'Повернуть', '旋转', 'घुमाएं', '回転', 'تدوير')),
    (S: ('Componente', 'Component', 'Componente', 'Componente', 'Composant', 'Komponente', 'Компонент', '元件', 'घटक', 'コンポーネント', 'مكوّن')),
    (S: ('Placa', 'Board', 'Placa', 'Scheda', 'Carte', 'Platine', 'Плата', '电路板', 'बोर्ड', '基板', 'اللوحة')),
    (S: ('Corte', 'Cut', 'Corte', 'Taglio', 'Découpe', 'Schnitt', 'Резка', '切割', 'कट', '切断', 'قطع')),
    (S: ('Gravação', 'Engraving', 'Grabado', 'Incisione', 'Gravure', 'Gravur', 'Гравировка', '雕刻', 'एनग्रेविंग', '彫刻', 'نقش')),
    (S: ('Potência', 'Power', 'Potencia', 'Potenza', 'Puissance', 'Leistung', 'Мощность', '功率', 'शक्ति', '出力', 'الطاقة')),
    (S: ('Resultados', 'Results', 'Resultados', 'Risultati', 'Résultats', 'Ergebnisse', 'Результаты', '结果', 'परिणाम', '結果', 'النتائج')),
    (S: ('Projeto', 'Project', 'Proyecto', 'Progetto', 'Projet', 'Projekt', 'Проект', '项目', 'परियोजना', 'プロジェクト', 'المشروع')),
    (S: ('Gerar perfil retangular', 'Generate rectangular profile', 'Generar perfil rectangular', 'Genera profilo rettangolare', 'Générer profil rectangulaire', 'Rechteckprofil erzeugen', 'Создать прямоугольный профиль', '生成矩形轮廓', 'आयताकार प्रोफ़ाइल बनाएं', '矩形プロファイル生成', 'إنشاء ملف مستطيل')),
    (S: ('Validar e exportar G-code', 'Validate & export G-code', 'Validar y exportar G-code', 'Valida ed esporta G-code', 'Valider et exporter G-code', 'Prüfen & G-Code exportieren', 'Проверить и экспортировать G-код', '验证并导出 G 代码', 'G-code सत्यापित और निर्यात करें', 'Gコード検証・出力', 'التحقق وتصدير G-code'))
  );

  TR_EXTRA: array[0..8] of TTrEntry = (
    (S: ('Editar operação', 'Edit feature', 'Editar operación', 'Modifica funzione', 'Modifier la fonction', 'Feature bearbeiten', 'Редактировать элемент', '编辑特征', 'फ़ीचर संपादित करें', 'フィーチャー編集', 'تحرير الميزة')),
    (S: ('Editar esboço', 'Edit sketch', 'Editar croquis', 'Modifica schizzo', 'Modifier l''esquisse', 'Skizze bearbeiten', 'Редактировать эскиз', '编辑草图', 'स्केच संपादित करें', 'スケッチ編集', 'تحرير الرسم')),
    (S: ('Suprimir', 'Suppress', 'Suprimir', 'Sospendi', 'Supprimer', 'Unterdrücken', 'Погасить', '压缩', 'दबाएं', '抑制', 'كبت')),
    (S: ('Cancelar supressão', 'Unsuppress', 'Desactivar supresión', 'Riattiva', 'Annuler la suppression', 'Unterdrückung aufheben', 'Высветить', '解除压缩', 'दबाना रद्द करें', '抑制解除', 'إلغاء الكبت')),
    (S: ('Ocultar', 'Hide', 'Ocultar', 'Nascondi', 'Cacher', 'Ausblenden', 'Скрыть', '隐藏', 'छिपाएं', '非表示', 'إخفاء')),
    (S: ('Mostrar', 'Show', 'Mostrar', 'Mostra', 'Afficher', 'Anzeigen', 'Показать', '显示', 'दिखाएं', '表示', 'إظهار')),
    (S: ('Retroceder até aqui', 'Rollback here', 'Retroceder hasta aquí', 'Ripristina qui', 'Revenir ici', 'Hier zurückrollen', 'Откатить сюда', '回退到此处', 'यहाँ रोलबैक करें', 'ここにロールバック', 'التراجع إلى هنا')),
    (S: ('Retroceder até o fim', 'Roll to end', 'Ir al final', 'Ripristina alla fine', 'Revenir à la fin', 'Bis Ende rollen', 'В конец', '回退到末尾', 'अंत तक रोल करें', '末尾にロール', 'التراجع إلى النهاية')),
    (S: ('Novo esboço neste plano', 'New sketch on this plane', 'Nuevo croquis en este plano', 'Nuovo schizzo su questo piano', 'Nouvelle esquisse sur ce plan', 'Neue Skizze auf dieser Ebene', 'Новый эскиз на плоскости', '在此基准面上新建草图', 'इस प्लेन पर नया स्केच', 'この平面に新規スケッチ', 'رسم جديد على هذا المستوى'))
  );

type
  TTrSlot = (tsCaption, tsHint, tsRadioItem, tsStatusPanel);

  TTrCacheEntry = record
    Obj: TObject;
    Slot: TTrSlot;
    Index: Integer;
    Orig: string;
    SetVal: string;
  end;

  TTrCleanupObserver = class(TComponent)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

var
  GCurrentLang: TSuiteLang = slPtBR;
  GPrevLang: TSuiteLang = slPtBR;
  GEntries: array of TTrCacheEntry = nil;
  GObserver: TTrCleanupObserver = nil;
  GAppTr: array of TTrEntry = nil;

procedure TTrCleanupObserver.Notification(AComponent: TComponent; Operation: TOperation);
var I, Last: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  I := 0;
  while I < Length(GEntries) do
  begin
    if GEntries[I].Obj = AComponent then
    begin
      Last := High(GEntries);
      if I < Last then GEntries[I] := GEntries[Last];
      SetLength(GEntries, Last);
    end
    else
      Inc(I);
  end;
end;

procedure SuiteRegisterTr(const Entries: array of TTrEntry);
var I, N: Integer;
begin
  N := Length(GAppTr);
  SetLength(GAppTr, N + Length(Entries));
  for I := 0 to High(Entries) do
    GAppTr[N + I] := Entries[I];
end;

function LangConfigPath: string;
var
  Dir: string;
begin
  { mesma pasta alternativa das outras configuracoes (testes) }
  Dir := GetEnvironmentVariableUTF8('MULTISUITE_CONFIG_DIR');
  if Dir <> '' then Exit(IncludeTrailingPathDelimiter(Dir) + 'language.ini');
  {$IFDEF WINDOWS}
  Dir := GetEnvironmentVariableUTF8('LOCALAPPDATA');
  if Dir = '' then Dir := GetUserDir;
  if Dir = '' then Exit('');
  {$ELSE}
  Dir := GetEnvironmentVariableUTF8('XDG_CONFIG_HOME');
  if Dir = '' then Dir := IncludeTrailingPathDelimiter(GetUserDir) + '.config';
  {$ENDIF}
  Result := IncludeTrailingPathDelimiter(Dir) + 'Maurinsoft' + PathDelim +
    'MultiSuite' + PathDelim + 'language.ini';
end;

procedure LoadSuiteLang;
var
  Fn: string;
  Ini: TMemIniFile;
begin
  Fn := LangConfigPath;
  if (Fn = '') or not FileExistsUTF8(Fn) then Exit;
  Ini := TMemIniFile.Create(Fn);
  try
    GCurrentLang := SuiteLangFromCode(Ini.ReadString('Geral', 'idioma', 'pt-BR'));
  finally
    Ini.Free;
  end;
end;

procedure SaveSuiteLang;
var
  Fn: string;
  Ini: TMemIniFile;
begin
  Fn := LangConfigPath;
  if Fn = '' then Exit;
  if not ForceDirectoriesUTF8(ExtractFileDir(Fn)) then Exit;
  Ini := TMemIniFile.Create(Fn);
  try
    Ini.WriteString('Geral', 'idioma', SUITE_LANG_CODES[GCurrentLang]);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

function SuiteCurrentLang: TSuiteLang;
begin
  Result := GCurrentLang;
end;

procedure SuiteSetLang(ALang: TSuiteLang; ASave: Boolean);
begin
  if ALang <> GCurrentLang then GPrevLang := GCurrentLang;
  GCurrentLang := ALang;
  if ASave then
    SaveSuiteLang;
end;

function SuiteLangFromCode(const ACode: string): TSuiteLang;
var
  L: TSuiteLang;
  S: string;
begin
  S := Trim(ACode);
  for L := Low(TSuiteLang) to High(TSuiteLang) do
    if SameText(S, SUITE_LANG_CODES[L]) or SameText(S, SUITE_LANG_NAMES[L]) then
      Exit(L);
  if Pos('en', LowerCase(S)) = 1 then Exit(slEnUS);
  if Pos('es', LowerCase(S)) = 1 then Exit(slEsES);
  if Pos('it', LowerCase(S)) = 1 then Exit(slItIT);
  if Pos('fr', LowerCase(S)) = 1 then Exit(slFrFR);
  if Pos('de', LowerCase(S)) = 1 then Exit(slDeDE);
  if Pos('ru', LowerCase(S)) = 1 then Exit(slRuRU);
  if Pos('zh', LowerCase(S)) = 1 then Exit(slZhCN);
  if Pos('hi', LowerCase(S)) = 1 then Exit(slHiIN);
  if Pos('ja', LowerCase(S)) = 1 then Exit(slJaJP);
  if Pos('ar', LowerCase(S)) = 1 then Exit(slArSA);
  Result := slPtBR;
end;

function SuiteTr(const APtBR: string): string;
var
  I: Integer;
begin
  if (GCurrentLang = slPtBR) or (APtBR = '') then
    Exit(APtBR);
  for I := Low(TR_TABLE) to High(TR_TABLE) do
    if TR_TABLE[I].S[slPtBR] = APtBR then
      Exit(TR_TABLE[I].S[GCurrentLang]);
  for I := Low(TR_EXTRA) to High(TR_EXTRA) do
    if TR_EXTRA[I].S[slPtBR] = APtBR then
      Exit(TR_EXTRA[I].S[GCurrentLang]);
  for I := 0 to High(GAppTr) do
    if GAppTr[I].S[slPtBR] = APtBR then
      Exit(GAppTr[I].S[GCurrentLang]);
  Result := APtBR;
end;

{ o programa pode ter posto o texto ja traduzido (SuiteTr) no idioma anterior:
  acha o original em portugues, para a troca de idioma alcancar esse texto }
function OriginalText(const S: string): string;

  function Find(L: TSuiteLang; out Orig: string): Boolean;
  var I: Integer;
  begin
    Result := False; Orig := S;
    if L = slPtBR then Exit;
    for I := 0 to High(GAppTr) do
      if GAppTr[I].S[L] = S then begin Orig := GAppTr[I].S[slPtBR]; Exit(True); end;
    for I := Low(TR_TABLE) to High(TR_TABLE) do
      if TR_TABLE[I].S[L] = S then begin Orig := TR_TABLE[I].S[slPtBR]; Exit(True); end;
    for I := Low(TR_EXTRA) to High(TR_EXTRA) do
      if TR_EXTRA[I].S[L] = S then begin Orig := TR_EXTRA[I].S[slPtBR]; Exit(True); end;
  end;

begin
  Result := S;
  if (S = '') or (SuiteTr(S) <> S) then Exit;   { ja e o original }
  if not Find(GPrevLang, Result) then Find(GCurrentLang, Result);
end;

function RememberOrig(Obj: TObject; Slot: TTrSlot; Index: Integer; const CurrentText: string): string;
var
  I, Idx: Integer;
begin
  if Obj = nil then Exit(OriginalText(CurrentText));
  if GObserver = nil then GObserver := TTrCleanupObserver.Create(nil);
  Idx := -1;
  for I := 0 to High(GEntries) do
    if (GEntries[I].Obj = Obj) and (GEntries[I].Slot = Slot) and (GEntries[I].Index = Index) then
    begin
      Idx := I;
      Break;
    end;
  if Idx < 0 then
  begin
    if Obj is TComponent then TComponent(Obj).FreeNotification(GObserver);
    Idx := Length(GEntries);
    SetLength(GEntries, Idx + 1);
    GEntries[Idx].Obj := Obj;
    GEntries[Idx].Slot := Slot;
    GEntries[Idx].Index := Index;
    Result := OriginalText(CurrentText);
    GEntries[Idx].Orig := Result;
    GEntries[Idx].SetVal := SuiteTr(Result);
  end
  else
  begin
    { o programa trocou o texto depois da ultima traducao (status, avisos):
      o texto novo passa a ser o original }
    if CurrentText <> GEntries[Idx].SetVal then
      GEntries[Idx].Orig := OriginalText(CurrentText);
    Result := GEntries[Idx].Orig;
    GEntries[Idx].SetVal := SuiteTr(Result);
  end;
end;

procedure TranslateMenu(Item: TMenuItem);
var
  I: Integer;
  Orig: string;
begin
  if Item = nil then Exit;
  if (Item.Caption <> '') and (Item.Caption <> '-') then
  begin
    Orig := RememberOrig(Item, tsCaption, 0, Item.Caption);
    Item.Caption := SuiteTr(Orig);
  end;
  for I := 0 to Item.Count - 1 do
    TranslateMenu(Item.Items[I]);
end;

procedure SuiteTranslateForm(ARoot: TComponent);
var
  I: Integer;
  C: TComponent;
  Ctrl: TControl;
  Orig: string;
begin
  if ARoot = nil then Exit;
  if ARoot is TControl then
  begin
    Ctrl := TControl(ARoot);
    if not (Ctrl is TCustomComboBox) and not (Ctrl is TCustomEdit) and
       not (Ctrl is TCustomMemo) then
    begin
      Orig := RememberOrig(Ctrl, tsCaption, 0, Ctrl.Caption);
      if Orig <> '' then
        Ctrl.Caption := SuiteTr(Orig);
    end;
    if Ctrl.Hint <> '' then
    begin
      Orig := RememberOrig(Ctrl, tsHint, 0, Ctrl.Hint);
      if Orig <> '' then
        Ctrl.Hint := SuiteTr(Orig);
    end;
    if Ctrl is TCustomRadioGroup then
    begin
      for I := 0 to TCustomRadioGroup(Ctrl).Items.Count - 1 do
      begin
        Orig := RememberOrig(Ctrl, tsRadioItem, I, TCustomRadioGroup(Ctrl).Items[I]);
        TCustomRadioGroup(Ctrl).Items[I] := SuiteTr(Orig);
      end;
    end
    else if Ctrl is TStatusBar then
    begin
      for I := 0 to TStatusBar(Ctrl).Panels.Count - 1 do
      begin
        Orig := RememberOrig(Ctrl, tsStatusPanel, I, TStatusBar(Ctrl).Panels[I].Text);
        if Orig <> '' then
          TStatusBar(Ctrl).Panels[I].Text := SuiteTr(Orig);
      end;
    end;
  end
  else if ARoot is TMenuItem then
  begin
    TranslateMenu(TMenuItem(ARoot));
    Exit;
  end
  else if ARoot is TPopupMenu then
  begin
    for I := 0 to TPopupMenu(ARoot).Items.Count - 1 do
      TranslateMenu(TPopupMenu(ARoot).Items[I]);
    Exit;
  end
  else if ARoot is TMainMenu then
  begin
    for I := 0 to TMainMenu(ARoot).Items.Count - 1 do
      TranslateMenu(TMainMenu(ARoot).Items[I]);
    Exit;
  end;

  for I := 0 to ARoot.ComponentCount - 1 do
  begin
    C := ARoot.Components[I];
    SuiteTranslateForm(C);
  end;
  if ARoot is TWinControl then
    for I := 0 to TWinControl(ARoot).ControlCount - 1 do
    begin
      Ctrl := TWinControl(ARoot).Controls[I];
      if Ctrl.Owner <> ARoot then
        SuiteTranslateForm(Ctrl);
    end;
end;

initialization
  LoadSuiteLang;

finalization
  FreeAndNil(GObserver);
  SetLength(GEntries, 0);

end.
