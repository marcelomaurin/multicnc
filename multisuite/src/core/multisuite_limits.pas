unit multisuite_limits;

{ Limites comuns aos programas da suite. }

{$mode objfpc}{$H+}

interface

const
  { maior arquivo de G-code que o MultiCNC abre }
  MULTICNC_MAX_PROGRAM_BYTES = 200 * 1024 * 1024;

implementation

end.
