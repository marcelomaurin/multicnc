program test_contact_shape;
{ Contato pela superficie: caixas que se cruzam nao bastam. }
{$mode objfpc}{$H+}
uses Classes, SysUtils, multiphysics_vector, multiphysics_geometry, multiphysics_project, multiphysics_assembly_import;
var Checks: Integer = 0;
procedure Check(V: Boolean; const M: string);
begin Inc(Checks); if not V then begin Writeln('FAIL: ', M); Halt(1); end; end;

function Count(const A, B: TGeoPrimitive; RotZ: Double = 0): Integer;
var P: TPhysicsProject; X, Y: TPhysicsPart;
begin
  P := TPhysicsProject.Create;
  try
    X := TPhysicsPart.Create; X.ID := 'a'; X.AddPrimitive(A); X.RotZ := RotZ; P.AddPart(X);
    Y := TPhysicsPart.Create; Y.ID := 'b'; Y.AddPrimitive(B); P.AddPart(Y);
    DetectContacts(P, 0.0002, nil);
    Result := P.ContactCount;
  finally P.Free; end;
end;

begin
  Check(Count(BoxPrim('a', V3(0,0,0), V3(0.01,0.01,0.01)), BoxPrim('b', V3(0.01,0,0), V3(0.01,0.01,0.01))) = 1, 'faces encostadas');
  Check(Count(BoxPrim('a', V3(0,0,0), V3(0.01,0.01,0.01)), BoxPrim('b', V3(0.0105,0,0), V3(0.01,0.01,0.01))) = 0, 'folga de 0,5 mm');
  { cilindro no canto da caixa: as caixas se cruzam, as pecas nao }
  Check(Count(CylPrim('a', 'z', V3(0,0,0), 0.01, 0.02), BoxPrim('b', V3(0.008,0.008,0), V3(0.01,0.01,0.01))) = 0, 'cilindro longe do canto');
  Check(Count(CylPrim('a', 'z', V3(0,0,0), 0.01, 0.02), BoxPrim('b', V3(0.006,0.006,0), V3(0.01,0.01,0.01))) = 1, 'cilindro no canto');
  { eixo dentro do tubo, com folga e sem }
  Check(Count(CylPrim('a', 'z', V3(0,0,0), 0.02, 0.02, 0.01), CylPrim('b', 'z', V3(0,0,0), 0.005, 0.02)) = 0, 'eixo com 5 mm de folga no furo');
  Check(Count(CylPrim('a', 'z', V3(0,0,0), 0.02, 0.02, 0.01), CylPrim('b', 'z', V3(0,0,0), 0.01, 0.02)) = 1, 'eixo justo no furo');
  Check(Count(BoxPrim('a', V3(0,0,0), V3(0.05,0.05,0.05)), BoxPrim('b', V3(0.02,0.02,0.02), V3(0.005,0.005,0.005))) = 1, 'peca dentro da outra');
  { barra girada 45 graus }
  Check(Count(BoxPrim('a', V3(-0.05,-0.002,0), V3(0.1,0.004,0.01)), BoxPrim('b', V3(0.01,-0.03,0), V3(0.01,0.01,0.01)), 45) = 0, 'barra girada passa longe');
  Writeln('PASS: ', Checks, ' checks (contato pela superficie)');
end.
