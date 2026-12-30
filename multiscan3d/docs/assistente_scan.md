# Assistente de digitalização

## Etapas

1. **Conectar Kinect:** detectar, escolher o sensor e ver a imagem ao vivo.
2. **Preparar a cena:** câmera nivelada, mesa vazia no lugar, faixa de distância e captura do fundo. Só aparecem as faixas que o sensor alcança. Aqui ficam **Fita da mesa (PDF)** e **Girar a mesa à mão, parando**.
3. **Posicionar a peça:** a máscara verde mostra o que o programa entende como peça.
4. **Digitalizar:** contagem de 5 s, captura, cálculo e malha. Dá para cancelar a qualquer momento.
5. **Conferir resultado:** modelo em 3D; os parâmetros calculados são só leitura.

## Com a fita de marcadores

A fita tem marcadores pretos em pé, na borda da mesa. O programa acha os marcadores em cada quadro e tira deles o ângulo, o centro e a altura da mesa (`axis_method` = `fita`). Por isso aceita peça simétrica, de uma cor só e giro irregular, e separa mesa e peça pela geometria.

- A câmera precisa ver a borda da mesa durante a volta inteira.
- **Girar a mesa à mão, parando:** gire de 10 a 15 graus, pare e tire a mão. O programa soma os quadros parados, o que reduz o ruído, e avisa no registro quando a posição foi gravada.

## Sem a fita

O programa estima a volta pela repetição da imagem e o eixo pela cor da peça ou, sem cor suficiente, pela forma (`axis_method` = `cor` ou `forma`). Exige giro constante. Peça simétrica de uma cor só (cubo, bloco) fecha a volta antes da hora: o programa recusa e avisa.

## Lente

No Kinect 360 vale a lente nominal (531,15 px em 640x480). No Kinect One as medidas são lidas do aparelho. Não é calibração metrológica.

## Quadros com falha

Quadro sem a peça é descartado (`capturas/descartado-*.rgbd`) e a captura segue; depois de 10 seguidos, para. Falha de leitura é tolerada até 2 vezes seguidas. O total fica em `frames_skipped`, no `resultado.json`. Um quadro ruim sozinho não apaga material.

## Malha

As vistas são somadas num volume de distâncias (TSDF), ajustadas umas às outras e viram uma superfície lisa. `surface_residual_mm`, no `resultado.json`, é a distância média entre as vistas e a superfície: valor alto indica mesa torta, câmera que mexeu ou peça que escorregou.

## Juntar duas posições

Digitalize a peça em pé e depois deitada, em projetos separados, e use **Juntar com outra posição**. O programa procura o encaixe e recusa quando os dois não combinam ou quando há mais de um encaixe possível, como numa peça simétrica.
