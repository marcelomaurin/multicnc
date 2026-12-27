{ Exemplo 4: porca para o parafuso do exemplo 3. Use a mesma Medida. }
const
  Medida = 'M8';
  Folga = 0.15;                  { por lado, para impressora 3D }
var
  corpo, furo: Integer;
begin
  NovaPeca('Porca ' + Medida);
  Material('PLA');

  { corpo sextavado }
  EsbocoPlano('superior');
  Sextavado(0, 0, Chave(Medida));
  corpo := Extrudar(AlturaPorca(Medida));

  { furo: menor que o parafuso, porque a rosca ainda vai crescer para fora }
  EsbocoNaFace(corpo, 'topo');
  Circulo(0, 0, FuroDaRosca(Medida));
  furo := CortarTudo;

  { entrada chanfrada dos dois lados }
  Chanfro(furo, 'topo', Passo(Medida) / 2);
  Chanfro(furo, 'base', Passo(Medida) / 2);

  Rosca(furo, Medida, 0, Folga);
  Mostrar('Porca ' + Medida + ' pronta.');
end.
