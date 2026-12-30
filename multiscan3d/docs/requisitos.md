# MultiScan3D — requisitos
RF01 Novo Scan; seleção do índice Kinect 360 e pasta.
RF02 Calibrar câmera e eixo de rotação; capturar fundo vazio.
RF03 Iniciar após 5 segundos, gravar RGB/D, timestamps e máscaras; permitir cancelar.
RF04 Detectar repetição da posição inicial e estimar RPM; rejeitar sequência estática ou incompleta.
RF05 Validar distância entre 800 e 1000 mm (perfil alternativo 800–1200).
RF06 Registrar perfil esquerdo, centro e direito e projetar todos os pontos válidos.
RF07 Reconstruir malha volumétrica em CPU. Exportar STL, PLY colorido, OBJ/MTL e BMP.
RF08 Registrar parâmetros, limitações e dados no projeto.
RNF01 Padrão visual MultiSuite; textos SuiteTr. RNF02 Sem hardware automático na abertura. RNF03 CPU, sem CUDA obrigatória. RNF04 Não sobrescrever capturas. RNF05 Não prometer precisão industrial. RNF06 Drivers reais testados somente com dispositivo.

Acrescentados em 30/12/2026:
RF09 Medir o ângulo por fita de marcadores, gerada em PDF pelo programa. RF10 Mesa girada à mão, somando quadros parados. RF11 Recalcular um scan gravado. RF12 Juntar dois scans da mesma peça. RF13 Gerar malha leve e projeto do MultiCAD.
O RF05 vale para o Kinect 360; as faixas oferecidas dependem do sensor.
