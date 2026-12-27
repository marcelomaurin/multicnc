  { Palavras que nao dizem quanto. So incomodam em frase sem numero. A pessoa
    acrescenta as dela em multiproject_palavras_vagas.txt, na pasta de
    configuracao, uma por linha. Sem acento nao faz diferenca. }
  PJ_VAGUE: array[0..85] of string = (
    { pt }
    'resistente', 'leve', 'rápido', 'rápida', 'adequado', 'adequada', 'apropriado', 'apropriada', 'se necessário', 'se for necessário',
    'etc', 'e outros', 'bem firme', 'firme', 'forte', 'robusto', 'robusta', 'bom acabamento', 'boa qualidade', 'alta qualidade',
    'suficiente', 'razoável', 'conveniente', 'de preferência', 'quando possível', 'se possível', 'mais ou menos', 'aproximadamente', 'algum', 'alguma',
    'conforme necessário', 'a definir', 'a combinar', 'padrão de mercado',
    { en }
    'strong', 'lightweight', 'fast', 'adequate', 'appropriate', 'suitable', 'if necessary', 'as needed', 'robust', 'good quality', 'sufficient', 'reasonable', 'to be defined', 'tbd',
    { es }
    'ligero', 'ligera', 'adecuado', 'adecuada', 'si es necesario', 'resistentes', 'suficientes', 'por definir',
    { it }
    'leggero', 'leggera', 'adeguato', 'adeguata', 'se necessario', 'da definire',
    { fr }
    'léger', 'légère', 'adéquat', 'approprié', 'si nécessaire', 'solide', 'à définir',
    { de }
    'stabil', 'leicht', 'geeignet', 'angemessen', 'falls nötig', 'ausreichend', 'bei bedarf',
    { ru, zh, hi, ja, ar }
    'прочный', 'лёгкий', 'при необходимости', '适当', '必要时', '足够', 'मजबूत', 'ज़रूरत पड़ने पर', '適切', '必要に応じて');

  PJ_ID_PREFIXES: array[0..5] of string = ('RQ', 'RF', 'CF', 'T', 'D', 'V');
