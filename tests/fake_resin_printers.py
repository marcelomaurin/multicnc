#!/usr/bin/env python3
"""Impressoras de resina simuladas na rede local, para testar o envio por Wi-Fi do MultiCNC.

So usa a biblioteca padrao do Python. Simula:
  - Creality HALOT: WebSocket (porta da HALOT), VERSION_CHECK, GET_PRINT_STATUS com token DES,
    START_FILE + blocos binarios comprimidos (qCompress) + START_DATA/CHECK_DATA, START_PRINT;
  - Elegoo SDCP v3: HTTP POST multipart /uploadFile/upload em blocos + WebSocket /websocket (Cmd 128);
  - Prusa PrusaLink: HTTP Digest em /api/version e POST multipart /api/files/local.

Uso: python3 tests/fake_resin_printers.py BINARIO_DO_TESTE
Sobe as tres impressoras em portas livres, roda o teste Pascal com as portas nas variaveis
de ambiente e confere se os bytes que chegaram sao iguais aos arquivos enviados.
"""
import base64
import hashlib
import json
import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import zlib

HALOT_PASSWORD = "abcdef"
# tokens calculados com DES-ECB (chave "a85e9d68") por biblioteca independente (pycryptodome)
HALOT_TOKENS = {"ew6S28CZ2WasR7ACiBVuXA==", "ew6S28CZ2WY="}
PRUSA_USER, PRUSA_PASS, PRUSA_REALM, PRUSA_NONCE = "maker", "segredo", "Printer API", "n0nce42"

received = {}       # nome do servico -> {"name": ..., "data": bytes, "printed": ...}
lock = threading.Lock()


def recv_until(conn, marker):
    data = b""
    while marker not in data:
        chunk = conn.recv(65536)
        if not chunk:
            raise ConnectionError("fechou")
        data += chunk
    head, rest = data.split(marker, 1)
    return head, rest


def recv_exact(conn, n, buf):
    while len(buf) < n:
        chunk = conn.recv(65536)
        if not chunk:
            raise ConnectionError("fechou")
        buf += chunk
    return buf[:n], buf[n:]


def parse_headers(head):
    lines = head.decode("latin-1").split("\r\n")
    hdr = {}
    for line in lines[1:]:
        if ":" in line:
            k, v = line.split(":", 1)
            hdr[k.strip().lower()] = v.strip()
    return lines[0], hdr


def parse_multipart(body, boundary):
    parts = {}
    for part in body.split(b"--" + boundary.encode()):
        if b"\r\n\r\n" not in part:
            continue
        h, content = part.split(b"\r\n\r\n", 1)
        if content.endswith(b"\r\n"):
            content = content[:-2]
        h = h.decode("latin-1")
        name = h.split('name="', 1)[1].split('"', 1)[0]
        fname = h.split('filename="', 1)[1].split('"', 1)[0] if 'filename="' in h else None
        parts[name] = (content, fname)
    return parts


class WS:
    """Servidor WebSocket minimo (um cliente)."""

    def __init__(self, conn, rest=b""):
        self.conn, self.buf = conn, rest

    @staticmethod
    def accept(conn, hdr):
        key = hdr["sec-websocket-key"]
        acc = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
        conn.sendall(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                      "Sec-WebSocket-Accept: %s\r\n\r\n" % acc).encode())

    def recv(self):
        h, self.buf = recv_exact(self.conn, 2, self.buf)
        op, ln = h[0] & 0x0F, h[1] & 0x7F
        if not h[1] & 0x80:
            raise ValueError("cliente tem de mascarar os quadros")
        if ln == 126:
            e, self.buf = recv_exact(self.conn, 2, self.buf); ln = struct.unpack("!H", e)[0]
        elif ln == 127:
            e, self.buf = recv_exact(self.conn, 8, self.buf); ln = struct.unpack("!Q", e)[0]
        mask, self.buf = recv_exact(self.conn, 4, self.buf)
        p, self.buf = recv_exact(self.conn, ln, self.buf)
        return op, bytes(b ^ mask[i & 3] for i, b in enumerate(p))

    def send_text(self, obj):
        p = json.dumps(obj).encode()
        head = bytes([0x81]) + (bytes([len(p)]) if len(p) < 126 else bytes([126]) + struct.pack("!H", len(p)))
        self.conn.sendall(head + p)


def serve(port_holder, handler):
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", 0))
    srv.listen(5)
    port_holder.append(srv.getsockname()[1])

    def loop():
        while True:
            c, _ = srv.accept()
            threading.Thread(target=lambda: safe(handler, c), daemon=True).start()
    threading.Thread(target=loop, daemon=True).start()


def safe(handler, c):
    try:
        handler(c)
    except (ConnectionError, OSError):
        pass
    except Exception as e:  # noqa: BLE001 - mostra o erro do simulador no log do teste
        print("simulador:", repr(e), file=sys.stderr)
    finally:
        c.close()


# ---------------- HALOT ----------------
def halot(c):
    head, rest = recv_until(c, b"\r\n\r\n")
    _, hdr = parse_headers(head)
    WS.accept(c, hdr)
    ws = WS(c, rest)
    upload = None
    while True:
        op, p = ws.recv()
        if op == 8:
            return
        if op == 2:
            if upload is None:
                continue
            raw = zlib.decompress(p[4:])
            assert struct.unpack("!I", p[:4])[0] == len(raw), "tamanho do qCompress"
            upload["data"] += raw
            if len(upload["data"]) >= upload["size"]:
                ok = (upload["key"] == halot_key(upload["data"]))
                with lock:
                    received["halot"] = {"name": upload["name"], "data": bytes(upload["data"]), "printed": None}
                ws.send_text({"cmd": "CHECK_DATA", "checkstate": 1 if ok else 3})
            else:
                ws.send_text({"cmd": "START_DATA", "received": str(len(upload["data"])), "errorcode": 0})
            continue
        msg = json.loads(p)
        cmd = msg.get("cmd")
        if cmd == "VERSION_CHECK":
            ws.send_text({"cmd": "VERSION_CHECK", "version": "1.2.3-fake"})
        elif cmd == "GET_PRINT_STATUS":
            st = "PRINT_GENERAL" if msg.get("token") in HALOT_TOKENS else "TOKEN_ERROR"
            ws.send_text({"cmd": "GET_PRINT_STATUS", "printStatus": st})
        elif cmd == "START_FILE":
            upload = {"name": msg["filename"], "size": int(msg["size"]), "key": msg["key"], "data": bytearray()}
            ws.send_text({"cmd": "START_FILE", "errorcode": 0, "compress": "true"})
        elif cmd == "START_PRINT":
            ok = msg.get("token") in HALOT_TOKENS
            if ok and msg.get("filename", "").startswith("ocupada_"):
                ws.send_text({"cmd": "START_PRINT", "printStatus": "PRINT_BUSY", "errorcode": 1})
            elif not ok:
                with lock:
                    received["halot"]["printed"] = "TOKEN_ERROR"
                ws.send_text({"cmd": "START_PRINT", "printStatus": "TOKEN_ERROR", "errorcode": 1})
            else:
                with lock:
                    received["halot"]["printed"] = msg["filename"]
                ws.send_text({"cmd": "START_PRINT", "printStatus": "PRINT_PROCESSING"})


def halot_key(data):
    v = struct.unpack("<i", bytes(data[-4:]))[0]
    return ("-%x" % -v) if v < 0 else ("%x" % v)


# ---------------- Elegoo SDCP ----------------
sdcp_files = {}


def sdcp(c):
    head, rest = recv_until(c, b"\r\n\r\n")
    line, hdr = parse_headers(head)
    method, path, _ = line.split(" ")
    if hdr.get("upgrade", "").lower() == "websocket" and path == "/websocket":
        WS.accept(c, hdr)
        ws = WS(c, rest)
        op, p = ws.recv()
        msg = json.loads(p)
        d = msg["Data"]
        name = d["Data"]["Filename"]
        ack = 0 if name.startswith("/local/") and name[7:] in sdcp_files else 2
        if ack == 0:
            with lock:
                received["sdcp"]["printed"] = name
        ws.send_text({"Id": msg.get("Id", ""), "Data": {"Cmd": d["Cmd"], "Data": {"Ack": ack},
                      "RequestID": d["RequestID"], "MainboardID": d["MainboardID"], "TimeStamp": 0},
                      "Topic": "sdcp/response/" + d["MainboardID"]})
        try:
            ws.recv()
        except Exception:  # noqa: BLE001
            pass
        return
    body, _ = recv_exact(c, int(hdr["content-length"]), rest)
    assert method == "POST" and path == "/uploadFile/upload", line
    parts = parse_multipart(body, hdr["content-type"].split("boundary=", 1)[1])
    data, fname = parts["File"]
    off, total = int(parts["Offset"][0]), int(parts["TotalSize"][0])
    md5 = parts["S-File-MD5"][0].decode()
    f = sdcp_files.setdefault(fname, bytearray())
    assert off == len(f), "offset fora de ordem"
    f += data
    if len(f) == total:
        assert hashlib.md5(f).hexdigest() == md5, "MD5"
        with lock:
            received["sdcp"] = {"name": fname, "data": bytes(f), "printed": None}
    reply = json.dumps({"code": "000000", "messages": None, "data": None, "success": True}).encode()
    c.sendall(b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % len(reply) + reply)


# ---------------- PrusaLink ----------------
def digest_ok(auth, method, uri):
    if not auth.startswith("Digest "):
        return False
    f = {}
    for item in auth[7:].split(","):
        k, v = item.strip().split("=", 1)
        f[k] = v.strip('"')
    ha1 = hashlib.md5(("%s:%s:%s" % (PRUSA_USER, PRUSA_REALM, PRUSA_PASS)).encode()).hexdigest()
    ha2 = hashlib.md5(("%s:%s" % (method, uri)).encode()).hexdigest()
    exp = hashlib.md5(("%s:%s:%s:%s:%s:%s" % (ha1, f["nonce"], f["nc"], f["cnonce"], f["qop"], ha2)).encode()).hexdigest()
    return f.get("response") == exp and f.get("uri") == uri and f.get("username") == PRUSA_USER


def prusa(c):
    head, rest = recv_until(c, b"\r\n\r\n")
    line, hdr = parse_headers(head)
    method, path, _ = line.split(" ")
    n = int(hdr.get("content-length", "0"))
    body, _ = recv_exact(c, n, rest)
    if not digest_ok(hdr.get("authorization", ""), method, path):
        c.sendall(('HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Digest realm="%s", nonce="%s", qop="auth"\r\n'
                   'Content-Length: 0\r\n\r\n' % (PRUSA_REALM, PRUSA_NONCE)).encode())
        return
    if path == "/api/version":
        reply = b'{"api":"0.1","server":"fake","text":"PrusaLink SL1S fake"}'
        c.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: %d\r\n\r\n" % len(reply) + reply)
        return
    parts = parse_multipart(body, hdr["content-type"].split("boundary=", 1)[1])
    data, fname = parts["file"]
    with lock:
        received["prusa"] = {"name": fname, "data": data, "printed": parts["print"][0].decode()}
    c.sendall(b"HTTP/1.1 201 Created\r\nContent-Length: 2\r\n\r\n{}")


def main():
    exe = sys.argv[1]
    ports = {}
    for name, h in (("halot", halot), ("sdcp", sdcp), ("prusa", prusa)):
        holder = []
        serve(holder, h)
        ports[name] = holder[0]
    tmp = tempfile.mkdtemp(prefix="resin_net_")
    files = {}
    for name, ext, size in (("halot", "cxdlp", 2_600_000), ("sdcp", "goo", 2_300_000), ("prusa", "sl1s", 300_000)):
        p = os.path.join(tmp, "peca_%s.%s" % (name, ext))
        with open(p, "wb") as f:
            f.write(os.urandom(size - 4) + struct.pack("<i", -123456))
        files[name] = p
    env = dict(os.environ, RESIN_FAKE_HALOT="127.0.0.1:%d" % ports["halot"],
               RESIN_FAKE_SDCP="127.0.0.1:%d" % ports["sdcp"], RESIN_FAKE_PRUSA="127.0.0.1:%d" % ports["prusa"],
               RESIN_FAKE_DIR=tmp)
    rc = subprocess.call([exe], env=env)
    fails = 0 if rc == 0 else 1
    for name, path in files.items():
        with open(path, "rb") as f:
            original = f.read()
        got = received.get(name)
        ok = got is not None and got["data"] == original and got["name"] == os.path.basename(path)
        print(("ok   " if ok else "FAIL ") + "%s recebeu o arquivo inteiro e igual" % name)
        fails += 0 if ok else 1
    checks = (("halot", "peca_halot.cxdlp"), ("sdcp", "/local/peca_sdcp.goo"), ("prusa", "true"))
    for name, exp in checks:
        ok = received.get(name, {}).get("printed") == exp
        print(("ok   " if ok else "FAIL ") + "%s iniciou a impressao (%s)" % (name, exp))
        fails += 0 if ok else 1
    print("falhas:", fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
