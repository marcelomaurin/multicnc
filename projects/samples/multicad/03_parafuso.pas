{ Exemplo 3: parafuso sextavado. Troque Medida e Comprimento a vontade. }
const
  Medida = 'M8';
  Comprimento = 25;              { do lado de baixo da cabeca ate a ponta }
  Folga = 0.15;                  { por lado, para impressora 3D }
var
  cabeca, haste: Integer;
begin
  NovaPeca('Parafuso ' + Medida);
  Material('PLA');

  { cabeca sextavada }
  EsbocoPlano('superior');
  Sextavado(0, 0, Chave(Medida));
  cabeca := Extrudar(AlturaCabeca(Medida));

  { haste redonda em cima da cabeca }
  EsbocoNaFace(cabeca, 'topo');
  Circulo(0, 0, Nominal(Medida));
  haste := Extrudar(Comprimento);

  { ponta chanfrada: ajuda a entrar na porca }
  Chanfro(haste, 'topo', Passo(Medida));

  { rosca da ponta para baixo; 0 = a haste inteira }
  Rosca(haste, Medida, 0, Folga);
  Mostrar('Parafuso ' + Medida + ' pronto.');
end.
