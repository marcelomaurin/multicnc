#!/usr/bin/env python3
"""IA de mentira para o ensaio do MultiCAD com o MultiProject (CAD6). Le o pedido
como uma IA leria: procura as medidas da ficha pelo nome e monta a lista.

Como linha de comando (o caminho vai no endereco do Antigravity):
  fake_cad_ai.py --print PEDIDO ...
Como servidor compativel com OpenAI, sem rede externa:
  fake_cad_ai.py --servir PORTA

O arquivo fake_cad_ai.pergunta, ao lado deste ou em FAKE_CAD_DIR, guarda o nome de
uma medida que ela exige: se a ficha nao tiver, ela pergunta.
"""
import json, os, re, sys

AQUI = os.environ.get("FAKE_CAD_DIR", os.path.dirname(os.path.abspath(__file__)))


def responder(pedido):
    codigos = {}
    for m in re.finditer(r"^(M\d+) = [^,]*?(?:,\d+)? \w+, (.+?) \(", pedido.split("\nFICHA:")[0], re.M):
        codigos.setdefault(m[2].strip().lower(), m[1])

    def c(nome):
        return next((v for k, v in codigos.items() if k.startswith(nome)), None)

    exige = os.path.join(AQUI, "fake_cad_ai.pergunta")
    if os.path.exists(exige):
        nome = open(exige, encoding="utf-8").read().strip()
        if c(nome.lower()) is None:
            return {"perguntas": [{"pergunta": "Quanto mede: " + nome + "?", "medida": nome, "porque": "A ficha nao diz.",
                    "opcoes": [{"resposta": "2 mm", "efeito": "Menor."}, {"resposta": "4 mm", "efeito": "Maior."}]}], "operacoes": []}
    x, y, z, d, dx = c("comprimento"), c("largura"), c("espessura"), c("diâmetro dos quatro furos"), c("distância entre furos")
    ops = [{"op": "extrudar", "id": "placa", "nome": "Placa", "perfil": [{"forma": "retangulo", "tamanho": [x, y]}], "altura": z},
           {"op": "furo", "id": "furos", "nome": "Furos dos parafusos", "em": {"face": "placa", "lado": "topo"}, "diametro": d, "passante": True,
            "pontos": [[a + dx + "/2", b + "(" + y + "/2 - 2*" + z + ")"] for a in ("", "-") for b in ("", "-")]}]
    raio = c("raio dos cantos externos")
    if raio:
        ops.append({"op": "filete", "id": "cantos", "nome": "Cantos externos", "de": "placa", "lado": "verticais", "raio": raio})
    ops.append({"op": "material", "nome": "PETG"})
    return {"operacoes": ops, "medidas": [
        {"nome": "Comprimento", "como": "tamanho_x"}, {"nome": "Largura", "como": "tamanho_y"}, {"nome": "Espessura", "como": "altura"},
        {"nome": "Diâmetro dos quatro furos", "como": "diametro", "de": "furos"}, {"nome": "Raio dos cantos externos", "como": "raio", "de": "cantos"},
        {"nome": "Material", "como": "material"}, {"nome": "Massa máxima", "como": "massa"}]}


def servir(porta):
    from http.server import BaseHTTPRequestHandler, HTTPServer

    class H(BaseHTTPRequestHandler):
        def do_POST(self):
            corpo = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            texto = json.dumps(responder(corpo["messages"][-1]["content"]), ensure_ascii=False)
            fora = json.dumps({"choices": [{"message": {"role": "assistant", "content": texto}}]}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(fora)))
            self.end_headers(); self.wfile.write(fora)

        def log_message(self, *a):
            pass

    HTTPServer(("127.0.0.1", porta), H).serve_forever()


if __name__ == "__main__":
    if sys.argv[1] == "--servir":
        servir(int(sys.argv[2]))
    else:
        texto = json.dumps(responder(sys.argv[sys.argv.index("--print") + 1]), ensure_ascii=False)
        print(json.dumps({"status": "SUCCESS", "response": texto}, ensure_ascii=False))
