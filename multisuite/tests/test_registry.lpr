program test_registry;
{$mode objfpc}{$H+}
uses multisuite_types,multisuite_registry;
var R:TSuiteRegistry;
begin R:=TSuiteRegistry.Create;try if R.Count<>16 then Halt(1);if R.Find(stiMNote2)<0 then Halt(14);if R.Tool(R.Find(stiMNote2)).Executable<>'MNote2' then Halt(15);if R.Tool(R.Find(stiMNote2)).ProjectFile<>'mnote2/src/MNote2.lpi' then Halt(16);if Ord(stiMNote2)<>16 then Halt(17);if R.Find(stiMultiProject)<0 then Halt(11);if R.Find(stiMultiArm)<0 then Halt(12);if R.Find(stiRouterArt)<0 then Halt(13);if R.Find(stiMultiCAD)<0 then Halt(2);if R.Find(stiMultiCNC)<0 then Halt(3);if R.Find(stiMultiAssembly)<0 then Halt(4);if R.Find(stiMultiPhysics)<0 then Halt(5);if R.Find(stiMakePCB)<0 then Halt(6);if R.Find(stiRouterPCB)<0 then Halt(7);if R.Find(stiMakeRouter)<0 then Halt(8);if R.Find(stiSimuCNC)<0 then Halt(9);if R.Find(stiReservedPCB)>=0 then Halt(10);Writeln('MultiSuite registry: OK tools=',R.Count);finally R.Free;end;end.
