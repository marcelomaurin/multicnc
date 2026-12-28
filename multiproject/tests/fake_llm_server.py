#!/usr/bin/env python3
"""Servidor de IA simulado (API compativel com OpenAI: /v1/chat/completions), sem rede externa.

Uso: python3 multiproject/tests/fake_llm_server.py BINARIO_DO_TESTE [argumentos]
O nome do modelo escolhe o comportamento:
  simulado        a 1a resposta vem quebrada e a 2a certa (nova tentativa)
  bom, lentoN     resposta certa, na hora ou depois de N segundos
  ruim            sempre fora do contrato
  inventa         o capitulo 'build' da documentacao traz um numero que nao existe
  erroNNN         recusa com o codigo HTTP NNN
  mudo            nunca responde (tempo esgotado)
/v1/images/generations devolve um PNG; "recusada" ou "demorada" no texto da opcao mudam o comportamento.
O pedido diz o contrato (MultiProject.AIPlan, AIAnalyst, AIFeasibility ou AIAdvice) e a resposta segue ele.
Passa ao teste MP_FAKE_LLM=porta e MULTIPROJECT_AI_CONFIG=arquivo, que o teste escreve.
"""
import base64, json, os, re, struct, subprocess, sys, tempfile, threading, time, zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

pedidos = []
trava = threading.Lock()

def plano(objective_ref):
    return {"format": "MultiProject.AIPlan", "schema_version": 1, "objective_ref": objective_ref,
             "tasks": [{"ref": "a", "parent_ref": "", "name": "Modelar suporte", "short": "Peca", "long": "",
                        "kind": "part", "process": "print3d", "duration": "4h",
                        "tech_spec": {"items": [{"key": "material", "value": "PETG", "unit": ""}], "text": ""},
                        "func_spec": ["Cabe o celular de 75 mm"]},
                       {"ref": "b", "parent_ref": "", "name": "Testar no carro", "short": "Teste", "long": "",
                        "kind": "general", "process": "none", "duration": "1h",
                        "tech_spec": {"items": [], "text": ""}, "func_spec": ["Nao cai em lombada"]}],
             "links": [{"from_ref": "a", "to_ref": "b", "type": "FS", "lag": "0h", "artifact": False}],
             "notes": "simulado"}

def capitulo(prompt, modelo):
    cap = re.search(r'"chapter":"([a-z_]+)"', prompt)[1]
    if modelo == "inventa" and cap == "build":
        return {"format": "MultiProject.AIChapter", "schema_version": 1, "chapter": cap, "paragraphs": ["Tem 777 mm de altura."]}
    return {"format": "MultiProject.AIChapter", "schema_version": 1, "chapter": cap,
            "paragraphs": ["Este texto liga e explica o que os registros dizem."]}

# ---- MA09: a lista, a ficha e a segunda leitura
def lista():
    def t(ref, name, kind, process, req, after):
        return {"ref": ref, "name": name, "short": "Serve ao motor", "kind": kind, "process": process, "duration": "6h", "requirements": req, "after": after}
    return {"format": "MultiProject.AITaskList", "schema_version": 1, "tasks": [
        t("a1", "Carcaca do motor", "part", "none", ["RQ-01"], []), t("a2", "Tampa do motor", "part", "none", ["RQ-02"], ["a1"]),
        t("a3", "Montagem do motor", "assembly", "none", ["RQ-01", "RQ-02"], ["a1", "a2"])]}

# as conferencias recusam ficha copiada da vizinha: cada peca fala do que e so dela
SO_DELA = {
    "T-0001": ("segura os dois imas a distancia certa do rotor e recebe o mancal de tras", "Se deformar, os imas raspam no rotor e o motor nao gira",
               ["Desenhar o corpo por revolucao, com o diametro numa medida so.", "Abrir os rebaixos dos imas depois do corpo pronto."],
               "O PETG impresso fecha o furo do mancal em ate 0,2 mm: medir antes de encaixar.", "Se o ima comprado passar de 25 mm."),
    "T-0002": ("fecha a frente do motor e guia a ponta do eixo de 5 mm", "Uma tampa inclinada prende o eixo na primeira volta",
               ["Comecar pelo disco da frente e levantar a aba na mesma linha de centro.", "Furar o centro por ultimo, com 5,2 mm."],
               "Impressa em pe, a aba sai oval: deitar a face lisa na mesa.", "Se o eixo recebido medir mais de 5 mm no paquimetro."),
    "T-0003": ("junta carcaca, rotor e tampa num conjunto que gira", "Montagem fora de ordem deixa o rotor preso entre os imas",
               ["Colar os imas com os polos opostos e esperar 24 h.", "Encaixar rotor e tampa, girando com a mao a cada parafuso."],
               "Ima solto puxa a chave e pode prender o dedo: guardar as ferramentas a 30 cm.", "Se o rotor encostar nos imas depois de centrado.")}
TOPICOS = [("Folgas", "0,4", "mm"), ("Parafusos e torque", "0,5", "N·m"), ("Movimento permitido", "360", "graus")]

def ficha(prompt, modelo):
    dados = json.JSONDecoder().raw_decode(prompt[prompt.index("DADOS:") + 6:].lstrip())[0]
    t = dados["task"]; t["requirements"] = t["requirements"] or ["RQ-01"]; nome = t["name"]; tid = t["id"]
    base = {"format": "MultiProject.AISheet", "schema_version": 1, "task": tid}
    if modelo == "duvida" and tid == "T-0002":
        return dict(ficha(prompt, "bom"), doubts=[{"question": "O eixo pode ter 6 mm?", "suggestion": "6 mm"}])
    if modelo == "raso":
        return dict(base, parts={"context": {"text": "Fazer " + nome}, "spec": {"text": "Deve ser resistente."}})
    k = int(tid[-1])
    serve, seNao, passos, risco, para = SO_DELA.get(tid, SO_DELA["T-0001"])
    vaga = " Deve ser leve." if modelo == "vago" and "missing" not in dados and tid == "T-0001" else ""
    pedido = " Pedido da pessoa: " + dados["wish"] if "wish" in dados else ""
    parts = {
        "context": {"text": "%s %s.%s" % (nome, serve, pedido)},
        "purpose": {"text": "%s.%s" % (seNao, vaga)},
        "requirements": {"items": [{"ref": r} for r in t["requirements"]]},
        "inputs": {"items": [{"name": "Requisito de " + nome, "ref": t["requirements"][0], "text": "medida aprovada"}]},
        "spec": {"items": [
            {"name": "Diametro externo", "value": str(60 - 2 * k), "unit": "mm", "tolerance": "±0,3 mm", "source": t["requirements"][0]},
            {"name": "Parede", "value": "3", "unit": "mm", "tolerance": "±0,2 mm", "source": "analista"},
            {"name": "Furos", "value": "3,2", "unit": "mm", "source": "analista", "text": "quatro furos na face da frente"},
            {"name": "Material", "value": "PETG", "source": "analista"},
            {"name": "Massa maxima", "value": str(80 - k), "unit": "g", "source": "analista"}] +
            ([{"name": n, "value": v, "unit": u, "source": "analista"} for n, v, u in TOPICOS] if t["kind"] == "assembly" else [])},
        "interfaces": {"not_applicable": True, "text": "%s se fixa so pelos quatro furos." % nome},
        "procedure": {"items": [{"text": p} for p in passos]},
        "decisions": {"items": [{"name": "Material de " + nome, "source": "analista", "text": "PETG em vez de PLA, porque o motor passa de 55 graus."}]},
        "limits": {"text": "Nao mudar o diametro externo de %d mm de %s." % (60 - 2 * k, nome)},
        "risks": {"text": risco},
        "outputs": {"items": [{"name": "peca%d.mcad" % k, "text": "Pasta pecas, medidas nomeadas."}]},
        "acceptance": {"items": [{"text": "Diametro externo de %d mm, com 0,3 mm de tolerancia" % (60 - 2 * k), "how": "Paquimetro em tres pontos"}]},
        "ask": {"text": para},
        "references": {"not_applicable": True, "text": "Nenhuma imagem foi confirmada para %s." % nome}}
    return dict(base, parts=parts)

def releitura(prompt, modelo):
    tid = re.search(r'"task":"(T-\d+)"', prompt)[1]
    return {"format": "MultiProject.AISheetReview", "schema_version": 1, "task": tid, "questions": []}

# ---- MA10: o servo 2 mm mais largo muda tres pecas
MUDA = {"T-0002": ("adjust", "O servo entra neste alojamento.", ("Alojamento", "14,4"), "5h"),
        "T-0003": ("redo", "A peca impressa nao serve.", ("Largura", "20"), "7h"),
        "T-0004": ("adjust", "Prende no antebraco.", ("Encaixe", "20,2"), "4h")}

def repacto(prompt, modelo):
    dados = json.JSONDecoder().raw_decode(prompt[prompt.index("DADOS:") + 6:].lstrip())[0]
    itens = []
    for t in dados["tasks"]:
        m = None if modelo == "nada" else MUDA.get(t["id"])
        if not m:
            itens.append({"task": t["id"], "impact": "none", "reason": "Nao encosta no servo: " + t["name"], "changes": []}); continue
        medida = next(s for s in t["spec"] if s["name"] == m[2][0])
        motivo = m[1] + (" Pedido: " + dados["wish"] if "wish" in dados else "")
        itens.append({"task": t["id"], "impact": m[0], "reason": motivo, "changes": [
            {"field": "spec", "name": m[2][0], "old": medida["value"], "new": "19" if "wish" in dados else m[2][1], "unit": "mm"},
            {"field": "duration", "old": t["duration"], "new": m[3]}]})
    if modelo == "esquece": itens.pop()
    return {"format": "MultiProject.AIReview", "schema_version": 1, "review": re.search(r'"review":"([^"]*)"', prompt)[1], "items": itens}

# ---- o assistente, do pedido ao fim: o analista diz "Pronto" e deixa assunto em aberto
def ups(*itens):
    return [dict(zip(("item", "state", "value", "quote", "basis"), i + ("",) * (5 - len(i)))) for i in itens]

ANALISTA = {
    "quero criar um cubo de 10cm de lado na impressora 3D.": {"message": "Para que será usado? Quer maciço ou oco?", "survey_updates": ups(
        ("result", "answered", "Cubo de 100 mm de lado, impresso em 3D.", "quero criar um cubo de 10cm de lado na impressora 3D."),
        ("sizes", "answered", "Lado de 100 mm", "10cm de lado"), ("done_when", "answered", "Cubo de 100 mm impresso em 3D.", "quero criar um cubo de 10cm de lado na impressora 3D.")),
        "new_items": [{"id": "interior", "group": "spec", "caption": "Interior maciço ou oco"}],
        "requirements": [{"text": "Lado de 100 mm", "check": "Paquímetro", "item": "sizes"}], "asking": ["purpose", "interior"]},
    "Enfeite, oco": {"message": "Qual cor você quer?", "survey_updates": ups(
        ("result", "answered", "Cubo decorativo oco de 100 mm de lado, impresso em 3D.", "quero criar um cubo de 10cm de lado na impressora 3D."),
        ("purpose", "answered", "Enfeite", "Enfeite"), ("interior", "answered", "Oco", "oco"), ("materials", "estimated", "PLA", "", "Material comum para peças de enfeite."),
        ("done_when", "answered", "Cubo decorativo oco de 100 mm de lado impresso em 3D.", "quero criar um cubo de 10cm de lado na impressora 3D.")),
        "requirements": [{"text": "Interior oco", "check": "Ver no corte do modelo", "item": "interior"}], "asking": ["looks"], "quick_replies": ["Azul", "Branco"]},
    "quero que seja impresso em PETG azul": {"message": "Pronto, confira o resumo.", "survey_updates": ups(
        ("result", "answered", "Cubo decorativo oco de 100 mm de lado, impresso em 3D com PETG azul.", "quero que seja impresso em PETG azul"),
        ("materials", "answered", "PETG", "impresso em PETG azul"), ("looks", "answered", "Azul", "PETG azul"),
        ("done_when", "answered", "Cubo decorativo oco de 100 mm de lado, impresso em 3D com PETG azul.", "quero que seja impresso em PETG azul"))}}

def analista(prompt, modelo):
    fala = json.JSONDecoder().raw_decode(prompt[prompt.index("DADOS:") + 6:].lstrip())[0]["user_message"]
    return dict({"format": "MultiProject.AIAnalyst", "schema_version": 2, "message": "", "survey_updates": [], "new_items": [], "requirements": [],
                 "asking": [], "quick_replies": [], "choices": [], "objective": None, "doubts": []}, **ANALISTA[fala])

def lista_cubo(prompt):
    req = sorted(set(re.findall(r"RQ-\d+", prompt[prompt.index("DADOS:"):])))
    def t(ref, name, kind, process, r, after):
        return {"ref": ref, "name": name, "short": name + " do pedido", "kind": kind, "process": process, "duration": "2h", "requirements": r, "after": after}
    return {"format": "MultiProject.AITaskList", "schema_version": 1, "tasks": [
        t("a1", "Desenhar o cubo", "part", "print3d", req, []), t("a2", "Conferir o cubo pronto", "general", "none", req[:1], ["a1"])]}

def certa(prompt, modelo=""):
    if modelo == "cubo" and '"MultiProject.AITaskList"' in prompt: return lista_cubo(prompt)
    if modelo == "cubo" and '"MultiProject.AIAnalyst"' in prompt: return analista(prompt, modelo)
    if modelo == "cubo" and '"MultiProject.AICongruence"' in prompt: return {"format": "MultiProject.AICongruence", "schema_version": 1, "suspicions": []}
    if '"MultiProject.AITaskList"' in prompt: return lista()
    if '"MultiProject.AIReview"' in prompt: return repacto(prompt, modelo)
    if '"MultiProject.AISheetReview"' in prompt: return releitura(prompt, modelo)
    if '"MultiProject.AISheet"' in prompt: return ficha(prompt, modelo)
    if "MultiProject.AIChapter" in prompt: return capitulo(prompt, modelo)
    if "MultiProject.AIAnalyst" in prompt:
        return {"format": "MultiProject.AIAnalyst", "schema_version": 1, "message": "Entendi. Qual a altura?",
                "objective": None, "doubts": []}
    if "MultiProject.AICongruence" in prompt:
        return {"format": "MultiProject.AICongruence", "schema_version": 1,
                "suspicions": [{"refs": ["place", "materials"], "reason": "Papelão aguenta ficar na chuva?"}]}
    if "MultiProject.AIFeasibility" in prompt:
        return {"format": "MultiProject.AIFeasibility", "schema_version": 1, "verdict": "viable",
                "reasons": "Existe pronto", "limits": "", "alternatives": [], "questions": []}
    if "MultiProject.AIAdvice" in prompt:
        return {"format": "MultiProject.AIAdvice", "schema_version": 1, "summary": "Comece pela peca", "next_steps": [],
                "blocked": [], "risks": ["prazo curto"], "duration_updates": [], "plan": None}
    # o pedido traz o exemplo do contrato antes dos dados: vale a ultima ocorrencia que nao e o exemplo
    refs = [r for r in re.findall(r'"objective_ref"\s*:\s*"([^"]*)"', prompt) if r != "id do objetivo"]
    return plano(refs[0] if refs else "")

def png(tom):
    def bloco(tipo, dados):
        return struct.pack(">I", len(dados)) + tipo + dados + struct.pack(">I", zlib.crc32(tipo + dados))
    linhas = b"".join(b"\0" + bytes([tom, 120, 200]) * 96 for _ in range(64))
    return (b"\x89PNG\r\n\x1a\n" + bloco(b"IHDR", struct.pack(">IIBBBBB", 96, 64, 8, 2, 0, 0, 0)) +
            bloco(b"IDAT", zlib.compress(linhas)) + bloco(b"IEND", b""))

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def envia(self, codigo, corpo):
        out = json.dumps(corpo).encode()
        try:
            self.send_response(codigo); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
        except OSError:
            pass      # o cliente desistiu
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))))
        if self.path.endswith("/images/generations"):
            # a palavra no texto da opcao escolhe o comportamento
            pedido = body.get("prompt", "")
            with trava: pedidos.append(body)
            if "recusada" in pedido:
                return self.envia(401, {"error": {"message": "recusado para " + self.headers.get("Authorization", "")}})
            if "demorada" in pedido: time.sleep(8)
            return self.envia(200, {"data": [{"b64_json": base64.b64encode(png(len(pedidos) * 40 % 256)).decode()}]})
        modelo = body.get("model", "")
        with trava:
            pedidos.append(body)
            vez = sum(1 for p in pedidos if p.get("model") == modelo)
        prompt = body["messages"][-1]["content"]
        # pensa: gasta o limite sem escrever, ate ter espaco; sopensa: nunca escreve
        limite = body.get("max_completion_tokens") or body.get("max_tokens") or 0
        if modelo == "sopensa" or (modelo == "pensa" and limite < 10000):
            return self.envia(200, {"id": "x", "object": "chat.completion", "model": modelo,
                "choices": [{"index": 0, "message": {"role": "assistant", "content": ""}, "finish_reason": "length"}],
                "usage": {"completion_tokens": limite}})
        m = re.match(r"erro(\d+)$", modelo)
        if m:
            chave = self.headers.get("Authorization", "")
            return self.envia(int(m[1]), {"error": {"message": "recusado para " + chave}})
        if modelo == "mudo":
            time.sleep(60); return
        m = re.match(r"lento(\d+)$", modelo)
        if m: time.sleep(int(m[1]))
        if modelo == "ruim": txt = "Nao sei responder nesse formato."
        elif modelo == "simulado" and vez == 1:
            txt = "Claro! ```json\n{\"format\":\"MultiProject.AIPlan\",\"schema_version\":1,\"tasks\":["
        else: txt = "```json\n" + json.dumps(certa(prompt, modelo)) + "\n```"
        self.envia(200, {"id": "x", "object": "chat.completion", "model": modelo,
                         "choices": [{"index": 0, "message": {"role": "assistant", "content": txt},
                                      "finish_reason": "stop"}]})

srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
srv.daemon_threads = True
threading.Thread(target=srv.serve_forever, daemon=True).start()
cfg = os.path.join(tempfile.mkdtemp(prefix="mp_ia_"), "chatgpt.ini")
rc = subprocess.call(sys.argv[1:], env=dict(os.environ, MP_FAKE_LLM=str(srv.server_address[1]), MULTIPROJECT_AI_CONFIG=cfg))
sim = [p for p in pedidos if p.get("model") == "simulado"]
if sim:
    ok = rc == 0 and len(sim) == 2 and "recusada pelo verificador" in sim[1]["messages"][-1]["content"]
    print(("ok   " if ok else "FAIL ") + "servidor: %d pedidos ao modelo simulado, o 2o pediu correcao com o motivo" % len(sim))
else:
    ok = rc == 0 and len(pedidos) > 0
    print(("ok   " if ok else "FAIL ") + "servidor: %d pedidos" % len(pedidos))
sys.exit(0 if ok else 1)
