# Assistente de digitalizacao MultiScan3D

## Fluxo
1. Detectar e selecionar o Kinect: previa RGB-D continua, sem parametros manuais.
2. Preparar cena vazia: conferir profundidade central, selecionar faixa permitida (800–1000 mm ou 800–1200 mm), capturar fundo.
3. Posicionar a peca: previa com segmentacao sobreposta em verde, manter camera nivelada e plataforma fixa.
4. Digitalizar: contagem regressiva de cinco segundos com frames, capturas RGB-D, periodo estimado, ajuste do eixo vertical e do sentido, reconstrucao CPU.
5. Conferir resultado: malha e arquivos de saida; parametros calculados somente leitura.

A previa e um processo independente, interrompido antes de abrir o sensor para outra etapa. Os frames temporarios sao publicados por renomeacao; a janela acompanha o mais recente. Os frames gravados de scan continuam como evidencias. A captura de scan tem alvo de 5 Hz, limitada pelo sensor e CPU.

## Calibracao
O Kinect fornece profundidade registrada; o modelo optico inicial usa a focal nominal RGB de Kinect v1 (531,15 px para 640x480) e centro geometrico. Nao se trata de calibracao individual medida. A faixa e uma restricao, nao a distancia medida. Eixo X/Z e sentido sao estimados por correspondencias de cores locais e ajuste robusto em dois sentidos; Y representa o limite inferior observado. Voxel deriva da amostragem e erro do ajuste. A malha e recusada se nao houver evidencias suficientes. A rotina exige camera nivelada, giro aproximadamente constante e detalhes de cor distinguiveis; simetria ainda pode confundir a estimativa da volta. A tecnologia nao substitui calibracao metrologica. Dados em calibracao.json.

## Testes
Windows FPC/Lazarus: compilacao do aplicativo; teste sintetico do ajuste com 6 verificacoes, regressao da malha 12, projeto 6. Sem ensaio fisico do Kinect ou validacao de precisao. Captura da primeira etapa conferida.
