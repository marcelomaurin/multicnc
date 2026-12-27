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

def certa(prompt, modelo=""):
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
