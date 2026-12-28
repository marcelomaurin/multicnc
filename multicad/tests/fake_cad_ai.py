#!/usr/bin/env python3
"""IA de mentira para o ensaio do MultiCAD com o MultiProject (CAD6). Le o pedido
como uma IA leria: procura as medidas da ficha pelo nome e escreve o script em Pascal.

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
    raio = c("raio dos cantos externos")
    valores = dict(re.findall(r"^(M\d+) = ([\d,.]+) mm", pedido.split("\nFICHA:")[0], re.M))
    usados = sorted({m for m in (x, y, z, d, dx, raio) if m}, key=lambda m: int(m[1:]))
    programa = "const\n" + "".join("  %s = %s;\n" % (m, valores[m].replace(",", ".")) for m in usados) + "var\n  P, E, F: Integer;\nbegin\n"
    programa += "  EsbocoPlano('superior');\n  Retangulo(0, 0, %s, %s);\n  P := Extrudar(%s);\n  Renomear(P, 'Placa');\n" % (x, y, z)
    programa += "  E := EsbocoNaFace(P, 'topo');\n"
    for a in ("", "-"):
        for b in ("", "-"):
            programa += "  Ponto(%s%s/2, %s(%s/2 - 2*%s));\n" % (a, dx, b, y, z)
    programa += "  F := Furo(E, %s);\n  Renomear(F, 'Furos dos parafusos');\n" % d
    if raio:
        programa += "  F := Filete(P, 'verticais', %s);\n  Renomear(F, 'Cantos externos');\n" % raio
    programa += "  Material('PETG');\nend."
    return {"programa": programa, "medidas": [
        {"nome": "Comprimento", "como": "tamanho_x"}, {"nome": "Largura", "como": "tamanho_y"}, {"nome": "Espessura", "como": "altura"},
        {"nome": "Diâmetro dos quatro furos", "como": "diametro", "de": "Furos dos parafusos"}, {"nome": "Raio dos cantos externos", "como": "raio", "de": "Cantos externos"},
        {"nome": "Material", "como": "material"}, {"nome": "Massa máxima", "como": "massa"}]}


def escrever(pedido):
    """a resposta como a IA a escreve: o programa num bloco, o resto no outro"""
    r = responder(pedido)
    programa = r.pop("programa", "")
    texto = "```json\n" + json.dumps(r, ensure_ascii=False) + "\n```"
    return "```pascal\n" + programa + "\n```\n" + texto if programa else texto


def servir(porta):
    from http.server import BaseHTTPRequestHandler, HTTPServer

    class H(BaseHTTPRequestHandler):
        def do_POST(self):
            corpo = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            texto = escrever(corpo["messages"][-1]["content"])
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
        texto = escrever(sys.argv[sys.argv.index("--print") + 1])
        print(json.dumps({"status": "SUCCESS", "response": texto}, ensure_ascii=False))
