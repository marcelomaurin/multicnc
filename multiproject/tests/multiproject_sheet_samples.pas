unit multiproject_sheet_samples;

{ As duas carcacas de docs/DOCUMENTACAO_DAS_TAREFAS.md: a rasa, que tem de ser
  recusada, e a detalhada, que tem de passar. E a tampa, vizinha da carcaca. }

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses fpjson, jsonparser, aitasksheet;

const
  SHEET_SHALLOW =
    '{"context":{"text":"Modelar a carcaça do motor."},"spec":{"text":"Deve ser resistente.","items":[{"name":"Material","value":"PETG"},{"name":"Parede","value":"3"}]}}';

  SHEET_BODY =
    '{"context":{"text":"A carcaça segura os dois ímãs e o mancal traseiro do motor DC didático de 12 V. A tampa (T-0002) encaixa nela."},' +
    '"purpose":{"text":"Mantém os ímãs a distância certa do rotor. Se deformar, o rotor raspa e o motor não gira."},' +
    '"requirements":{"items":[{"ref":"RQ-01"}]},' +
    '"inputs":{"items":[{"name":"Diâmetro externo máximo","ref":"RQ-01","text":"60 mm"}]},' +
    '"spec":{"items":[{"name":"Diâmetro externo","value":"60","unit":"mm","tolerance":"±0,3 mm","source":"RQ-01"},' +
      '{"name":"Parede","value":"3","unit":"mm","tolerance":"±0,2 mm","source":"analista","text":"não deforma com a força de 4 N dos ímãs"},' +
      '{"name":"Alojamento do rolamento","value":"22","unit":"mm","tolerance":"+0,15/+0,10 mm","source":"catálogo do rolamento 608"},' +
      '{"name":"Furos dos parafusos","value":"3,2","unit":"mm","source":"analista","text":"quatro furos passantes na face da tampa"},' +
      '{"name":"Material","value":"PETG","source":"analista"},{"name":"Massa máxima","value":"80","unit":"g","source":"analista"}]},' +
    '"interfaces":{"items":[{"name":"Encaixe da tampa","value":"54","unit":"mm","source":"analista","ref":"T-0002","text":"folga de 0,2 mm no diâmetro"}]},' +
    '"procedure":{"items":[{"text":"Desenhar o corpo por revolução, para mudar o diâmetro numa medida só."},{"text":"Fazer os rebaixos dos ímãs depois do corpo, com as medidas nomeadas."}]},' +
    '"decisions":{"items":[{"name":"Material","source":"analista","text":"PETG em vez de PLA, porque a bobina passa de 55 °C."}]},' +
    '"limits":{"text":"Não mudar o diâmetro externo de 60 mm. Não supor a medida do ímã."},' +
    '"risks":{"text":"O PETG impresso fecha o furo em até 0,2 mm: medir o furo de 22 mm antes de montar."},' +
    '"outputs":{"items":[{"name":"carcaca.mcad","text":"Pasta pecas. Corpo com medidas nomeadas."},{"name":"carcaca.stl","text":"Impressão com a face da tampa para baixo."}]},' +
    '"acceptance":{"items":[{"text":"Diâmetro externo de 60 mm, com tolerância de 0,3 mm","how":"Paquímetro em três pontos"},{"text":"O rolamento entra com a mão e não cai quando a peça é virada","how":"Encaixar e virar a peça três vezes"}]},' +
    '"ask":{"text":"Se o ímã comprado tiver medida diferente de 25 x 10 x 5 mm."},' +
    '"references":{"not_applicable":true,"text":"Nenhuma imagem foi confirmada para esta peça."}}';

  SHEET_LID =
    '{"context":{"text":"A tampa fecha a frente do motor DC didático e recebe o eixo. Encaixa na carcaça (T-0001)."},' +
    '"purpose":{"text":"Alinha o eixo com o mancal traseiro. Torta, o eixo prende."},' +
    '"requirements":{"items":[{"ref":"RQ-02"}]},' +
    '"inputs":{"items":[{"name":"Encaixe da tampa","ref":"T-0001","text":"54 mm, da carcaça"}]},' +
    '"spec":{"items":[{"name":"Diâmetro da aba","value":"53,8","unit":"mm","tolerance":"±0,1 mm","source":"T-0001"},{"name":"Espessura","value":"4","unit":"mm","source":"analista"},' +
      '{"name":"Furo do eixo","value":"5,2","unit":"mm","source":"RQ-02"},{"name":"Material","value":"PETG","source":"T-0001"},{"name":"Massa máxima","value":"25","unit":"g","source":"analista"}]},' +
    '"interfaces":{"items":[{"name":"Encaixe da tampa","value":"5,4","unit":"cm","source":"T-0001","ref":"T-0001"}]},' +
    '"procedure":{"items":[{"text":"Desenhar o disco e depois a aba, na mesma linha de centro."},{"text":"Abrir o furo do eixo por último."}]},' +
    '"decisions":{"items":[{"text":"Aba por dentro da carcaça, para o lado de fora ficar liso."}]},' +
    '"limits":{"text":"Não mudar o encaixe de 54 mm sem mudar a carcaça."},' +
    '"risks":{"text":"Impressa em pé, a aba sai oval: imprimir deitada."},' +
    '"outputs":{"items":[{"name":"tampa.mcad","text":"Pasta pecas."}]},' +
    '"acceptance":{"items":[{"text":"A aba entra na carcaça com a mão","how":"Encaixar nas quatro posições dos furos"}]},' +
    '"ask":{"text":"Se o eixo escolhido não tiver 5 mm."},' +
    '"references":{"not_applicable":true,"text":"Nenhuma imagem foi confirmada para esta peça."}}';

function SheetParts(const S: string): TAISheetParts;

implementation

function SheetParts(const S: string): TAISheetParts;
var D: TJSONData;
begin
  D := GetJSON(S);
  try Result := AISheetPartsFromJSON(TJSONObject(D)); finally D.Free; end;
end;

end.
