unit multiproject_ai_resources;
{$mode objfpc}{$H+}
interface
uses multiproject_document, fpjson;
procedure PJStageAIResources(P: TPJProject; T: TPJTask; Requests: TJSONArray);
procedure PJApplyAIResources(P: TPJProject; T: TPJTask);
implementation
uses Classes, SysUtils, Math, aiplancontract, multiproject_types;

procedure ReadRequest(P: TPJProject; O: TJSONObject; out Resource: TPJResource;
  out Name, UnitName: string; out Kind: TPJResourceType; out Amount: Double);
var ID: string; V: TJSONData;
begin
  ID:=AIPlanString(O,'resource_id',True); Name:=AIPlanString(O,'name',True);
  UnitName:=AIPlanString(O,'unit',True);
  if not TryResourceTypeFromName(AIPlanString(O,'kind'),Kind) or (Kind=rtCost) then
    raise EAIPlanContract.Create('Tipo de recurso IA invalido');
  V:=O.Find('amount');
  if (V=nil) or (V.JSONType<>jtNumber) then raise EAIPlanContract.Create('Quantidade de recurso numerica obrigatoria');
  Amount:=V.AsFloat;
  if IsNan(Amount) or IsInfinite(Amount) or (Amount<=0) or (Amount>1000000000) then
    raise EAIPlanContract.Create('Quantidade de recurso invalida');
  Resource:=nil;
  if ID<>'' then
  begin
    Resource:=P.FindResource(ID);
    if (Resource=nil) or not SameText(Resource.Id,ID) then
      raise EAIPlanContract.Create('Recurso inexistente: '+ID);
    Name:=Resource.Name;
  end
  else
  begin
    if Trim(Name)='' then raise EAIPlanContract.Create('Recurso novo sem nome');
    if not (Kind in [rtPerson,rtMaterial]) then
      raise EAIPlanContract.Create('Maquinas e IA precisam estar cadastradas');
    if (Kind=rtPerson) and (Pos('PAPEL: ',UpperCase(Name))<>1) then
      raise EAIPlanContract.Create('Novo recurso humano deve ser um papel generico (PAPEL: ...)');
    Resource:=P.FindResource(Name);
  end;
  if (Kind=rtMaterial) and (UnitName='') then raise EAIPlanContract.Create('Material sem unidade');
  if Resource<>nil then
  begin
    if Resource.RType<>Kind then raise EAIPlanContract.Create('Tipo de recurso divergente: '+Name);
    if (Kind=rtMaterial) and not SameText(Resource.MaterialUnit,UnitName) then
      raise EAIPlanContract.Create('Unidade de material divergente: '+Name);
  end;
  if Kind<>rtMaterial then
  begin
    if (Amount>1) or ((Resource<>nil) and (Amount>Resource.MaxUnits)) then
      raise EAIPlanContract.Create('Alocacao excede capacidade: '+Name);
  end;
end;

procedure PJStageAIResources(P: TPJProject; T: TPJTask; Requests: TJSONArray);
var I: Integer; O: TJSONObject; R: TPJResource; Name, U: string;
  K: TPJResourceType; A: Double; Seen: TStringList;
begin
  if Requests=nil then Exit;
  if Requests.Count>100 then raise EAIPlanContract.Create('Limite de recursos por tarefa');
  if (Requests.Count>0) and (T.Kind in [tkSummary,tkMilestone]) then
    raise EAIPlanContract.Create('Atribua recursos somente em tarefas executaveis');
  Seen:=TStringList.Create;
  try
    Seen.CaseSensitive:=False;
    for I:=0 to Requests.Count-1 do
    begin
      O:=AIPlanItem(Requests,I); ReadRequest(P,O,R,Name,U,K,A);
      if Seen.IndexOf(Name)>=0 then raise EAIPlanContract.Create('Recurso duplicado: '+Name);
      Seen.Add(Name);
      if K=rtMaterial then T.AddTechItem('Material proposto: '+Name,FloatToStr(A),U)
      else T.AddTechItem('Recurso proposto: '+Name,FloatToStr(A*100),'%');
    end;
    if T.Raw=nil then T.Raw:=TJSONObject.Create;
    T.Raw.Add('ai_resource_requests',Requests.Clone);
  finally Seen.Free; end;
end;

procedure PJApplyAIResources(P: TPJProject; T: TPJTask);
var Requests: TJSONArray; I, Index: Integer; O: TJSONObject; R: TPJResource;
  Name,U,Err: string; K: TPJResourceType; A: Double;
begin
  if (T.Origin.By<>'ai') or (T.Raw=nil) then Exit;
  Requests:=T.Raw.Get('ai_resource_requests',TJSONArray(nil));
  if Requests=nil then Exit;
  for I:=0 to Requests.Count-1 do
  begin
    O:=AIPlanItem(Requests,I); ReadRequest(P,O,R,Name,U,K,A);
    if R=nil then
    begin
      R:=P.AddResource(Name,K);
      if K=rtMaterial then R.MaterialUnit:=U else R.Role:=Name;
    end;
    { An explicitly edited assignment in a suggestion takes precedence. }
    if P.IndexOfAssignment(T.Id,R.Id)>=0 then Continue;
    if K=rtMaterial then
    begin
      if not P.SetMaterialQuantity(T.Id,R.Id,A,'ai',Err) then raise EPJError.Create(Err);
    end
    else
    begin
      if not P.Assign(T.Id,R.Id,A,Err) then raise EPJError.Create(Err);
      Index:=P.IndexOfAssignment(T.Id,R.Id);
      if Index>=0 then P.Assignments[Index].Source:='ai';
    end;
  end;
end;
end.
