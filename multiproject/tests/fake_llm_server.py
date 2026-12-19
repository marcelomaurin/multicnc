#!/usr/bin/env python3
"""Servidor de IA simulado (API compativel com OpenAI: /v1/chat/completions), sem rede externa.

Uso: python3 multiproject/tests/fake_llm_server.py BINARIO_DO_TESTE
Responde em sequencia as respostas da lista RESPOSTAS (a 1a propositalmente quebrada, para
testar a nova tentativa), grava os pedidos recebidos e roda o teste Pascal com MP_FAKE_LLM=porta.
"""
import json, os, re, subprocess, sys, threading
from http.server import BaseHTTPRequestHandler, HTTPServer

pedidos = []

def respostas(objective_ref):
    plano = {"format": "MultiProject.AIPlan", "schema_version": 1, "objective_ref": objective_ref,
             "tasks": [{"ref": "a", "parent_ref": "", "name": "Modelar suporte", "short": "Peca", "long": "",
                        "kind": "part", "process": "print3d", "duration": "4h",
                        "tech_spec": {"items": [{"key": "material", "value": "PETG", "unit": ""}], "text": ""},
                        "func_spec": ["Cabe o celular de 75 mm"]},
                       {"ref": "b", "parent_ref": "", "name": "Testar no carro", "short": "Teste", "long": "",
                        "kind": "general", "process": "none", "duration": "1h",
                        "tech_spec": {"items": [], "text": ""}, "func_spec": ["Nao cai em lombada"]}],
             "links": [{"from_ref": "a", "to_ref": "b", "type": "FS", "lag": "0h", "artifact": False}],
             "notes": "simulado"}
    return ["Claro! ```json\n{\"format\":\"MultiProject.AIPlan\",\"schema_version\":1,\"tasks\":[",
            "```json\n" + json.dumps(plano) + "\n```"]

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))))
        pedidos.append(body)
        prompt = body["messages"][-1]["content"]
        # o pedido traz o exemplo do contrato antes dos dados: vale a ultima ocorrencia que nao e o exemplo
        refs = [r for r in re.findall(r'"objective_ref"\s*:\s*"([^"]*)"', prompt) if r != "id do objetivo"]
        ref = refs[0] if refs else ""
        seq = respostas(ref)
        txt = seq[min(len(pedidos) - 1, len(seq) - 1)]
        out = json.dumps({"id": "x", "object": "chat.completion", "model": body.get("model", ""),
                          "choices": [{"index": 0, "message": {"role": "assistant", "content": txt},
                                       "finish_reason": "stop"}]}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)

srv = HTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
rc = subprocess.call([sys.argv[1]], env=dict(os.environ, MP_FAKE_LLM=str(srv.server_address[1])))
ok = rc == 0 and len(pedidos) == 2 and "recusada pelo verificador" in pedidos[1]["messages"][-1]["content"]
print(("ok   " if ok else "FAIL ") + "servidor: %d pedidos, o 2o pediu correcao com o motivo" % len(pedidos))
sys.exit(0 if ok else 1)
