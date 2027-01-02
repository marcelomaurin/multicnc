unit multicnc_i18n;

{ GERADO por tools/gen_app_i18n.py a partir de src/app/multicnc_i18n.txt.
  Nao edite aqui: edite o .txt e gere de novo.
  Registra as traducoes da interface na tabela da suite (multisuite_i18n). }

{$mode objfpc}{$H+}{$codepage utf8}

interface

implementation

uses multisuite_i18n;

const
  MULTICNC_I18N_TR: array[0..12] of TTrEntry = (
    (S: (
      'Confirmação do posicionamento',
      'Position check',
      'Confirmación de la posición',
      'Conferma della posizione',
      'Confirmation de la position',
      'Position bestätigen',
      'Проверка положения',
      '确认位置',
      'स्थिति की पुष्टि',
      '位置の確認',
      'تأكيد الموضع'
    )),
    (S: (
      'Contorno concluído pela controladora. A peça está posicionada corretamente para iniciar?',
      'The controller finished the outline. Is the part positioned correctly to start?',
      'La controladora terminó el contorno. ¿La pieza está bien colocada para empezar?',
      'Il controller ha completato il contorno. Il pezzo è posizionato correttamente per iniziare?',
      'Le contrôleur a terminé le contour. La pièce est-elle bien placée pour démarrer ?',
      'Die Steuerung hat die Kontur abgefahren. Liegt das Werkstück richtig zum Starten?',
      'Контроллер завершил обвод контура. Деталь расположена правильно для запуска?',
      '控制器已完成轮廓。工件位置是否正确，可以开始吗？',
      'कंट्रोलर ने रूपरेखा पूरी कर ली है। क्या शुरू करने के लिए पार्ट सही जगह पर है?',
      'コントローラーが輪郭を完了しました。開始するためのワークの位置は正しいですか？',
      'أكمل المتحكم المحيط. هل القطعة في الموضع الصحيح للبدء؟'
    )),
    (S: (
      'Pausar o laser',
      'Pause the laser',
      'Pausar el láser',
      'Mettere in pausa il laser',
      'Mettre le laser en pause',
      'Laser anhalten',
      'Пауза лазера',
      '暂停激光',
      'लेज़र रोकें',
      'レーザーの一時停止',
      'إيقاف الليزر مؤقتًا'
    )),
    (S: (
      'Pausar vai interromper o trabalho. Parar agora?',
      'Pausing will end the job. Stop now?',
      'Pausar interrumpirá el trabajo. ¿Parar ahora?',
      'La pausa interromperà il lavoro. Fermare ora?',
      'La pause interrompra le travail. Arrêter maintenant ?',
      'Das Anhalten bricht den Auftrag ab. Jetzt stoppen?',
      'Пауза прервёт задание. Остановить сейчас?',
      '暂停将终止任务。现在停止吗？',
      'रोकने पर काम बंद हो जाएगा। अभी बंद करें?',
      '一時停止すると作業が中断されます。今すぐ停止しますか？',
      'سيؤدي الإيقاف المؤقت إلى إنهاء العمل. هل تريد التوقف الآن؟'
    )),
    (S: (
      'Confira a posição do zero',
      'Check the zero position',
      'Revise la posición del cero',
      'Controlla la posizione dello zero',
      'Vérifiez la position du zéro',
      'Nullpunktlage prüfen',
      'Проверьте положение нуля',
      '检查零点位置',
      'शून्य की स्थिति जाँचें',
      'ゼロ点の位置を確認',
      'تحقق من موضع الصفر'
    )),
    (S: (
      'Contando do zero da peça, o trabalho sai de 0 até o curso da máquina:',
      'Measured from the part zero, the job leaves the range from 0 to the machine travel:',
      'Contando desde el cero de la pieza, el trabajo sale del rango de 0 al recorrido de la máquina:',
      'Contando dallo zero del pezzo, il lavoro esce dall''intervallo da 0 alla corsa della macchina:',
      'À partir du zéro pièce, le travail sort de la plage de 0 à la course de la machine :',
      'Vom Werkstücknullpunkt aus verlässt der Auftrag den Bereich von 0 bis zum Verfahrweg:',
      'От нуля детали задание выходит за пределы от 0 до хода станка:',
      '从工件零点计算，任务超出了 0 到机床行程的范围：',
      'पार्ट के शून्य से गिनने पर काम 0 से मशीन की सीमा के बाहर जाता है:',
      'ワークゼロから数えると、作業が 0 から機械ストロークまでの範囲を超えます：',
      'بالحساب من صفر القطعة، يخرج العمل عن النطاق من 0 إلى مدى حركة الآلة:'
    )),
    (S: (
      'Com o zero no centro ou no meio da mesa isso é normal. Há espaço livre para esse movimento?',
      'With the zero at the center or in the middle of the table this is normal. Is there free room for this movement?',
      'Con el cero en el centro o en medio de la mesa esto es normal. ¿Hay espacio libre para este movimiento?',
      'Con lo zero al centro o a metà del piano è normale. C''è spazio libero per questo movimento?',
      'Avec le zéro au centre ou au milieu de la table, c''est normal. Y a-t-il assez de place pour ce mouvement ?',
      'Mit dem Nullpunkt in der Mitte des Tisches ist das normal. Ist für diese Bewegung genug Platz?',
      'Если ноль в центре или посередине стола, это нормально. Достаточно ли места для этого движения?',
      '零点在中心或工作台中部时这是正常的。此运动有足够空间吗？',
      'शून्य केंद्र में या टेबल के बीच में हो तो यह सामान्य है। क्या इस गति के लिए खाली जगह है?',
      'ゼロ点が中心やテーブルの中央にある場合は正常です。この動きのための空きはありますか？',
      'هذا طبيعي عندما يكون الصفر في المركز أو وسط الطاولة. هل توجد مساحة كافية لهذه الحركة؟'
    )),
    (S: (
      'Início cancelado: confira a posição do zero na mesa.',
      'Start canceled: check the zero position on the table.',
      'Inicio cancelado: revise la posición del cero en la mesa.',
      'Avvio annullato: controlla la posizione dello zero sul piano.',
      'Démarrage annulé : vérifiez la position du zéro sur la table.',
      'Start abgebrochen: Nullpunktlage auf dem Tisch prüfen.',
      'Запуск отменён: проверьте положение нуля на столе.',
      '已取消启动：请检查工作台上的零点位置。',
      'शुरुआत रद्द: टेबल पर शून्य की स्थिति जाँचें।',
      '開始を中止しました：テーブル上のゼロ点を確認してください。',
      'أُلغي البدء: تحقق من موضع الصفر على الطاولة.'
    )),
    (S: (
      'Início bloqueado pela análise do programa (%d erros). Primeiro: %s',
      'Start blocked by the program check (%d errors). First: %s',
      'Inicio bloqueado por el análisis del programa (%d errores). Primero: %s',
      'Avvio bloccato dall''analisi del programma (%d errori). Primo: %s',
      'Démarrage bloqué par l''analyse du programme (%d erreurs). Première : %s',
      'Start durch die Programmprüfung gesperrt (%d Fehler). Erster: %s',
      'Запуск заблокирован проверкой программы (ошибок: %d). Первая: %s',
      '程序分析阻止了启动（%d 个错误）。第一个：%s',
      'प्रोग्राम की जाँच ने शुरुआत रोकी (%d त्रुटियाँ)। पहली: %s',
      'プログラムの解析により開始できません（エラー %d 件）。最初：%s',
      'منع تحليل البرنامج البدء (%d أخطاء). الأول: %s'
    )),
    (S: (
      'Temperatura não aplicada: %s',
      'Temperature not applied: %s',
      'Temperatura no aplicada: %s',
      'Temperatura non applicata: %s',
      'Température non appliquée : %s',
      'Temperatur nicht übernommen: %s',
      'Температура не применена: %s',
      '温度未应用：%s',
      'तापमान लागू नहीं हुआ: %s',
      '温度は適用されませんでした：%s',
      'لم تُطبَّق درجة الحرارة: %s'
    )),
    (S: (
      'Aquecedores podem continuar ligados: %s',
      'The heaters may still be on: %s',
      'Los calentadores pueden seguir encendidos: %s',
      'I riscaldatori potrebbero essere ancora accesi: %s',
      'Les chauffages sont peut-être encore allumés : %s',
      'Die Heizungen sind möglicherweise noch an: %s',
      'Нагреватели могут быть ещё включены: %s',
      '加热器可能仍在工作：%s',
      'हीटर अभी भी चालू हो सकते हैं: %s',
      'ヒーターがまだオンの可能性があります：%s',
      'قد تظل السخانات تعمل: %s'
    )),
    (S: (
      'ATENÇÃO: ao continuar, o spindle ou o laser volta a ligar. Afaste as mãos.',
      'WARNING: when you continue, the spindle or laser turns on again. Keep your hands away.',
      'ATENCIÓN: al continuar, el husillo o el láser vuelve a encenderse. Aleje las manos.',
      'ATTENZIONE: continuando, il mandrino o il laser si riaccende. Allontana le mani.',
      'ATTENTION : en continuant, la broche ou le laser se rallume. Éloignez les mains.',
      'ACHTUNG: Beim Fortsetzen schaltet sich Spindel oder Laser wieder ein. Hände weg.',
      'ВНИМАНИЕ: при продолжении шпиндель или лазер снова включится. Уберите руки.',
      '注意：继续后主轴或激光会重新开启。请将手移开。',
      'चेतावनी: जारी रखने पर स्पिंडल या लेज़र फिर चालू होगा। हाथ दूर रखें।',
      '注意：続行するとスピンドルまたはレーザーが再びオンになります。手を離してください。',
      'تحذير: عند المتابعة سيعمل المغزل أو الليزر مجددًا. أبعد يديك.'
    )),
    (S: (
      'a fresa está na altura do bloco: use Subir 5 mm antes de mover em X/Y.',
      'the cutter is at block height: use Raise 5 mm before moving in X/Y.',
      'la fresa está a la altura del bloque: use Subir 5 mm antes de mover en X/Y.',
      'la fresa è all''altezza del blocco: usa Alza 5 mm prima di muovere in X/Y.',
      'la fraise est à la hauteur du bloc : utilisez Monter 5 mm avant de bouger en X/Y.',
      'der Fräser steht auf Blockhöhe: vor X/Y-Bewegungen 5 mm anheben.',
      'фреза на высоте заготовки: поднимите её на 5 мм перед движением по X/Y.',
      '铣刀处于毛坯高度：在 X/Y 移动前请先抬高 5 毫米。',
      'कटर ब्लॉक की ऊँचाई पर है: X/Y में चलाने से पहले 5 मिमी ऊपर उठाएँ।',
      'カッターがブロックの高さにあります：X/Y 移動の前に 5 mm 上げてください。',
      'القاطع على ارتفاع الكتلة: ارفعه 5 مم قبل الحركة في X/Y.'
    ))
  );

initialization
  SuiteRegisterTr(MULTICNC_I18N_TR);

end.
