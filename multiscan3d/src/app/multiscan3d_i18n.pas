unit multiscan3d_i18n;
{$mode objfpc}{$H+}{$codepage utf8}
interface
implementation
uses multisuite_i18n;
const Entries:array[0..9] of TTrEntry=(
(S:('Novo Scan','New Scan','Nuevo escaneo','Nuova scansione','Nouveau scan','Neuer Scan','Новое сканирование','新建扫描','नया स्कैन','新規スキャン','مسح جديد')),
(S:('Abrir Scan','Open Scan','Abrir escaneo','Apri scansione','Ouvrir scan','Scan öffnen','Открыть скан','打开扫描','स्कैन खोलें','スキャンを開く','فتح مسح')),
(S:('Malha 3D','3D mesh','Malla 3D','Mesh 3D','Maillage 3D','3D-Netz','3D-сетка','3D 网格','3D जाल','3D メッシュ','شبكة ثلاثية الأبعاد')),
(S:('Detectar','Detect','Detectar','Rileva','Détecter','Erkennen','Обнаружить','检测','पता लगाएँ','検出','اكتشاف')),
(S:('Faixa de profundidade','Depth range','Rango de profundidad','Intervallo di profondità','Plage de profondeur','Tiefenbereich','Диапазон глубины','深度范围','गहराई सीमा','深度範囲','نطاق العمق')),
(S:('1. Câmera Kinect Xbox 360','1. Kinect Xbox 360 camera','1. Cámara Kinect Xbox 360','1. Camera Kinect Xbox 360','1. Caméra Kinect Xbox 360','1. Kinect Xbox 360 Kamera','1. Камера Kinect Xbox 360','1. Kinect Xbox 360 摄像头','1. Kinect Xbox 360 कैमरा','1. Kinect Xbox 360 カメラ','1. كاميرا Kinect Xbox 360')),
(S:('2. Calibração e distância','2. Calibration and range','2. Calibración y distancia','2. Calibrazione e distanza','2. Étalonnage et distance','2. Kalibrierung und Abstand','2. Калибровка и дистанция','2. 校准与距离','2. अंशांकन और दूरी','2. 校正と距離','2. المعايرة والمسافة')),
(S:('3. Capturar fundo vazio','3. Capture empty background','3. Capturar fondo vacío','3. Acquisisci sfondo vuoto','3. Capturer le fond vide','3. Leeren Hintergrund aufnehmen','3. Снять пустой фон','3. 捕获空背景','3. खाली पृष्ठभूमि कैप्चर करें','3. 背景を撮影','3. التقاط الخلفية الفارغة')),
(S:('4. Iniciar scan (5 segundos)','4. Start scan (5 seconds)','4. Iniciar escaneo (5 segundos)','4. Avvia scansione (5 secondi)','4. Démarrer scan (5 secondes)','4. Scan starten (5 Sekunden)','4. Начать скан (5 секунд)','4. 开始扫描（5 秒）','4. स्कैन शुरू करें (5 सेकंड)','4. スキャン開始（5 秒）','4. بدء المسح (5 ثوان)')),
(S:('Digitalização 3D e engenharia reversa','3D scanning and reverse engineering','Escaneo 3D e ingeniería inversa','Scansione 3D e ingegneria inversa','Numérisation 3D et rétro-ingénierie','3D-Scan und Reverse Engineering','3D-сканирование и обратное проектирование','3D 扫描与逆向工程','3D स्कैनिंग और रिवर्स इंजीनियरिंग','3D スキャンとリバースエンジニアリング','المسح ثلاثي الأبعاد والهندسة العكسية'))
);
initialization
  SuiteRegisterTr(Entries);
end.