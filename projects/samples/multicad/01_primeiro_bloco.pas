{ Exemplo 1: um bloco de 40 x 20 x 10 mm. }
var
  bloco: Integer;
begin
  NovaPeca('Primeiro bloco');
  EsbocoPlano('superior');       { desenhar no plano deitado }
  Retangulo(0, 0, 40, 20);       { centro em 0, 0; 40 por 20 mm }
  bloco := Extrudar(10);         { levantar 10 mm }
  Chanfro(bloco, 'topo', 1);     { quebrar a quina de cima }
  Mostrar('Volume: ' + Numero(Volume) + ' mm3');
end.
