{ Exemplo 2: placa com quatro furos, feitos com uma repeticao. }
const
  Comprimento = 60;
  Largura = 40;
  Espessura = 5;
  Borda = 8;                     { distancia do furo ate a beirada }
var
  placa, i: Integer;
  x, y: Double;
begin
  NovaPeca('Placa com quatro furos');
  EsbocoPlano('superior');
  Retangulo(0, 0, Comprimento, Largura);
  placa := Extrudar(Espessura);

  EsbocoNaFace(placa, 'topo');
  for i := 0 to 3 do
  begin
    x := Comprimento / 2 - Borda;
    y := Largura / 2 - Borda;
    if (i = 1) or (i = 2) then x := -x;
    if i >= 2 then y := -y;
    Circulo(x, y, FuroDePassagem('M4'));
  end;
  CortarTudo;
end.
