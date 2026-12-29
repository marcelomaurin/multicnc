unit multiphysics_materials;
{$mode objfpc}{$H+}
interface
uses SysUtils,multiphysics_types;
procedure CompleteMaterial(var M:TMaterial);
function Steel:TMaterial;function Aluminum:TMaterial;function ABSPlastic:TMaterial;
function Iron:TMaterial;function PLAPlastic:TMaterial;function Acrylic:TMaterial;function Glass:TMaterial;
function Gold:TMaterial;function Silver:TMaterial;function Copper:TMaterial;function Lead:TMaterial;
function StainlessSteel304:TMaterial;function Brass:TMaterial;function Bronze:TMaterial;function Titanium:TMaterial;
function PETGPlastic:TMaterial;function Nylon:TMaterial;function PVC:TMaterial;function PTFE:TMaterial;
function SiliconeRubber:TMaterial;function NaturalRubber:TMaterial;
function FR4:TMaterial;function Silicon:TMaterial;function AluminaCeramic:TMaterial;function WoodGeneric:TMaterial;
{ biblioteca indexavel: material completo (CompleteMaterial ja aplicado) }
function MaterialCount:Integer;
function MaterialByIndex(I:Integer):TMaterial;
{ fratura fragil: vale a maior tracao; os outros sao avaliados por von Mises }
function IsBrittle(C:TMaterialClass):Boolean;
{ busca pelo nome exato (sem diferenciar maiusculas); -1 se nao achar }
function FindMaterial(const Name:string):Integer;

implementation
function Steel:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Aco carbono';Result.Density:=7850;Result.YoungModulus:=200e9;Result.Poisson:=0.30;Result.ThermalConductivity:=50;Result.SpecificHeat:=470;Result.ThermalExpansion:=12e-6;Result.YieldStrength:=250e6;Result.ElectricalResistivity:=1.43e-7;end;
function Aluminum:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Aluminio';Result.Density:=2700;Result.YoungModulus:=69e9;Result.Poisson:=0.33;Result.ThermalConductivity:=205;Result.SpecificHeat:=900;Result.ThermalExpansion:=23e-6;Result.YieldStrength:=150e6;Result.ElectricalResistivity:=2.82e-8;end;
function ABSPlastic:TMaterial;begin Result:=Default(TMaterial);Result.Name:='ABS';Result.Density:=1040;Result.YoungModulus:=2.1e9;Result.Poisson:=0.35;Result.ThermalConductivity:=0.18;Result.SpecificHeat:=1300;Result.ThermalExpansion:=90e-6;Result.YieldStrength:=40e6;Result.ElectricalResistivity:=1e14;end;
function Iron:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Ferro puro';Result.Density:=7874;Result.YoungModulus:=211e9;Result.Poisson:=0.29;Result.ThermalConductivity:=80.4;Result.SpecificHeat:=449;Result.ThermalExpansion:=11.8e-6;Result.YieldStrength:=50e6;Result.ElectricalResistivity:=9.71e-8;end;
function PLAPlastic:TMaterial;begin Result:=Default(TMaterial);Result.Name:='PLA';Result.Density:=1240;Result.YoungModulus:=3.5e9;Result.Poisson:=0.36;Result.ThermalConductivity:=0.13;Result.SpecificHeat:=1800;Result.ThermalExpansion:=68e-6;Result.YieldStrength:=60e6;Result.ElectricalResistivity:=1e14;end;
function Acrylic:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Acrilico PMMA';Result.Density:=1180;Result.YoungModulus:=3.2e9;Result.Poisson:=0.35;Result.ThermalConductivity:=0.19;Result.SpecificHeat:=1470;Result.ThermalExpansion:=70e-6;Result.YieldStrength:=65e6;Result.ElectricalResistivity:=1e13;end;
function Glass:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Vidro soda-cal generico';Result.Density:=2500;Result.YoungModulus:=70e9;Result.Poisson:=0.22;Result.ThermalConductivity:=1.0;Result.SpecificHeat:=840;Result.ThermalExpansion:=9e-6;Result.YieldStrength:=33e6;Result.ElectricalResistivity:=1e10;end;
function Gold:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Ouro';Result.Density:=19320;Result.YoungModulus:=79e9;Result.Poisson:=0.44;Result.ThermalConductivity:=318;Result.SpecificHeat:=129;Result.ThermalExpansion:=14.2e-6;Result.YieldStrength:=100e6;Result.ElectricalResistivity:=2.44e-8;end;
function Silver:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Prata';Result.Density:=10490;Result.YoungModulus:=83e9;Result.Poisson:=0.37;Result.ThermalConductivity:=429;Result.SpecificHeat:=235;Result.ThermalExpansion:=18.9e-6;Result.YieldStrength:=55e6;Result.ElectricalResistivity:=1.59e-8;end;
function Copper:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Cobre';Result.Density:=8960;Result.YoungModulus:=110e9;Result.Poisson:=0.34;Result.ThermalConductivity:=401;Result.SpecificHeat:=385;Result.ThermalExpansion:=16.5e-6;Result.YieldStrength:=70e6;Result.ElectricalResistivity:=1.68e-8;end;
function Lead:TMaterial;begin Result:=Default(TMaterial);Result.Name:='Chumbo';Result.Density:=11340;Result.YoungModulus:=16e9;Result.Poisson:=0.44;Result.ThermalConductivity:=35.3;Result.SpecificHeat:=128;Result.ThermalExpansion:=28.9e-6;Result.YieldStrength:=12e6;Result.ElectricalResistivity:=2.2e-7;end;
function StainlessSteel304:TMaterial;begin Result:=Steel;Result.Name:='Aco inox 304';Result.Density:=8000;Result.YoungModulus:=193e9;Result.ThermalConductivity:=16.2;Result.SpecificHeat:=500;Result.ThermalExpansion:=17.2e-6;Result.YieldStrength:=215e6;Result.ElectricalResistivity:=7.2e-7;end;
function Brass:TMaterial;begin Result:=Copper;Result.Name:='Latao';Result.Density:=8500;Result.YoungModulus:=100e9;Result.Poisson:=0.34;Result.ThermalConductivity:=109;Result.SpecificHeat:=380;Result.ThermalExpansion:=20e-6;Result.YieldStrength:=200e6;Result.ElectricalResistivity:=6.5e-8;end;
function Bronze:TMaterial;begin Result:=Copper;Result.Name:='Bronze';Result.Density:=8800;Result.YoungModulus:=110e9;Result.ThermalConductivity:=60;Result.SpecificHeat:=377;Result.ThermalExpansion:=18e-6;Result.YieldStrength:=200e6;Result.ElectricalResistivity:=8.5e-8;end;
function Titanium:TMaterial;begin Result:=Steel;Result.Name:='Titanio';Result.Density:=4500;Result.YoungModulus:=116e9;Result.Poisson:=0.34;Result.ThermalConductivity:=21.9;Result.SpecificHeat:=523;Result.ThermalExpansion:=8.6e-6;Result.YieldStrength:=275e6;Result.ElectricalResistivity:=4.2e-7;end;
function PETGPlastic:TMaterial;begin Result:=PLAPlastic;Result.Name:='PETG';Result.Density:=1270;Result.YoungModulus:=2.1e9;Result.ThermalConductivity:=0.2;Result.SpecificHeat:=1200;Result.YieldStrength:=50e6;Result.ElectricalResistivity:=1e14;end;
function Nylon:TMaterial;begin Result:=ABSPlastic;Result.Name:='Nylon PA';Result.Density:=1140;Result.YoungModulus:=2.5e9;Result.ThermalConductivity:=0.25;Result.SpecificHeat:=1700;Result.YieldStrength:=70e6;Result.ElectricalResistivity:=1e12;end;
function PVC:TMaterial;begin Result:=ABSPlastic;Result.Name:='PVC rigido';Result.Density:=1400;Result.YoungModulus:=3e9;Result.ThermalConductivity:=0.19;Result.SpecificHeat:=900;Result.YieldStrength:=50e6;Result.ElectricalResistivity:=1e14;end;
function PTFE:TMaterial;begin Result:=ABSPlastic;Result.Name:='PTFE / Teflon';Result.Density:=2200;Result.YoungModulus:=0.5e9;Result.Poisson:=0.46;Result.ThermalConductivity:=0.25;Result.SpecificHeat:=1000;Result.ThermalExpansion:=120e-6;Result.YieldStrength:=23e6;Result.ElectricalResistivity:=1e18;end;
function SiliconeRubber:TMaterial;begin Result:=ABSPlastic;Result.Name:='Borracha de silicone';Result.Density:=1100;Result.YoungModulus:=5e6;Result.Poisson:=0.49;Result.ThermalConductivity:=0.2;Result.SpecificHeat:=1500;Result.YieldStrength:=5e6;Result.ElectricalResistivity:=1e14;end;
function NaturalRubber:TMaterial;begin Result:=SiliconeRubber;Result.Name:='Borracha natural';Result.Density:=930;Result.YoungModulus:=3e6;Result.ThermalConductivity:=0.13;Result.SpecificHeat:=1900;end;
function FR4:TMaterial;begin Result:=ABSPlastic;Result.Name:='FR-4 PCB';Result.Density:=1850;Result.YoungModulus:=22e9;Result.Poisson:=0.14;Result.ThermalConductivity:=0.3;Result.SpecificHeat:=1200;Result.ThermalExpansion:=14e-6;Result.YieldStrength:=300e6;Result.ElectricalResistivity:=1e14;end;
function Silicon:TMaterial;begin Result:=Glass;Result.Name:='Silicio';Result.Density:=2330;Result.YoungModulus:=130e9;Result.Poisson:=0.28;Result.ThermalConductivity:=148;Result.SpecificHeat:=700;Result.ThermalExpansion:=2.6e-6;Result.YieldStrength:=7000e6;Result.ElectricalResistivity:=2300;end;
function AluminaCeramic:TMaterial;begin Result:=Glass;Result.Name:='Ceramica alumina';Result.Density:=3900;Result.YoungModulus:=370e9;Result.Poisson:=0.22;Result.ThermalConductivity:=30;Result.SpecificHeat:=880;Result.ThermalExpansion:=8e-6;Result.YieldStrength:=300e6;Result.ElectricalResistivity:=1e12;end;
function WoodGeneric:TMaterial;begin Result:=ABSPlastic;Result.Name:='Madeira generica';Result.Density:=650;Result.YoungModulus:=10e9;Result.Poisson:=0.35;Result.ThermalConductivity:=0.12;Result.SpecificHeat:=1700;Result.ThermalExpansion:=5e-6;Result.YieldStrength:=40e6;Result.ElectricalResistivity:=1e10;end;
{ Tensao de ruptura (Pa), so onde ha fonte; 0 = nao informada, e o programa
  pede o valor em vez de supor. Fontes:
  - tabelas "Typical tensile strengths" e "Typical properties of annealed
    elements" (Howatson, Lund e Todd) do artigo Ultimate tensile strength da
    Wikipedia: ASTM A36 (minimo), cobre, latao, ABS, PMMA e vidro (flexao),
    nailon, silicio, pinho, ferro, ouro, prata e chumbo;
  - fichas com dados do MatWeb: 6063-T5 (186/145 MPa) e 304 (505/215 MPa);
  - artigo FR-4 da Wikipedia: flexao, sentido mais fraco (45 000 psi). }
function LibraryUltimate(const Name:string):Double;
const
  N:array[0..15] of string=('Aco carbono','Aluminio','Aco inox 304','Ferro puro','Cobre','Latao','Ouro','Prata',
    'Chumbo','ABS','Nylon PA','Acrilico PMMA','Vidro soda-cal generico','FR-4 PCB','Silicio','Madeira generica');
  V:array[0..15] of Double=(400e6,186e6,505e6,350e6,210e6,500e6,100e6,170e6,12e6,43e6,75e6,87e6,41e6,310e6,7000e6,40e6);
var
  I:Integer;
begin
  for I:=0 to High(N) do if SameText(N[I],Name) then Exit(V[I]);
  Result:=0;
end;

procedure CompleteMaterial(var M:TMaterial);
begin
 M.UltimateStrength:=LibraryUltimate(M.Name);
 if Pos('ABS',M.Name)>0 then begin M.MaterialClass:=mcPolymer;M.Emissivity:=0.95;M.MaxServiceTemperature:=80;M.MeltingTemperature:=220;end
 else if Pos('PLA',M.Name)>0 then begin M.MaterialClass:=mcPolymer;M.Emissivity:=0.95;M.MaxServiceTemperature:=55;M.MeltingTemperature:=170;end
 else if Pos('PETG',M.Name)>0 then begin M.MaterialClass:=mcPolymer;M.Emissivity:=0.95;M.MaxServiceTemperature:=70;M.MeltingTemperature:=240;end
 else if(Pos('Borracha',M.Name)>0)then begin M.MaterialClass:=mcElastomer;M.Emissivity:=0.95;M.MaxServiceTemperature:=100;end
 else if(Pos('Vidro',M.Name)>0)then begin M.MaterialClass:=mcGlass;M.Emissivity:=0.9;M.MaxServiceTemperature:=500;M.MeltingTemperature:=1400;end
 else if(Pos('FR-4',M.Name)>0)then begin M.MaterialClass:=mcComposite;M.Emissivity:=0.9;M.MaxServiceTemperature:=130;end
 else if(Pos('Silicio',M.Name)>0)then begin M.MaterialClass:=mcSemiconductor;M.Emissivity:=0.7;M.MaxServiceTemperature:=150;M.MeltingTemperature:=1414;end
 else if(Pos('Ceramica',M.Name)>0)then begin M.MaterialClass:=mcCeramic;M.Emissivity:=0.9;M.MaxServiceTemperature:=1000;M.MeltingTemperature:=2072;end
 else if(Pos('Madeira',M.Name)>0)then begin M.MaterialClass:=mcWood;M.Emissivity:=0.9;M.MaxServiceTemperature:=100;end
 else begin M.MaterialClass:=mcMetal;M.Emissivity:=0.3;end;
end;
function IsBrittle(C:TMaterialClass):Boolean;
begin
  Result:=C in [mcCeramic,mcGlass,mcSemiconductor,mcComposite,mcWood];
end;

function MaterialCount:Integer;
begin
  Result:=25;
end;

function MaterialByIndex(I:Integer):TMaterial;
begin
  case I of
    0: Result:=Steel;
    1: Result:=Aluminum;
    2: Result:=StainlessSteel304;
    3: Result:=Iron;
    4: Result:=Copper;
    5: Result:=Brass;
    6: Result:=Bronze;
    7: Result:=Titanium;
    8: Result:=Gold;
    9: Result:=Silver;
    10: Result:=Lead;
    11: Result:=ABSPlastic;
    12: Result:=PLAPlastic;
    13: Result:=PETGPlastic;
    14: Result:=Nylon;
    15: Result:=PVC;
    16: Result:=PTFE;
    17: Result:=Acrylic;
    18: Result:=SiliconeRubber;
    19: Result:=NaturalRubber;
    20: Result:=Glass;
    21: Result:=FR4;
    22: Result:=Silicon;
    23: Result:=AluminaCeramic;
    24: Result:=WoodGeneric;
    else Result:=Steel;
  end;
  CompleteMaterial(Result);
end;

function FindMaterial(const Name:string):Integer;
var
  I:Integer;
begin
  for I:=0 to MaterialCount-1 do
    if SameText(MaterialByIndex(I).Name,Name) then Exit(I);
  Result:=-1;
end;

end.
