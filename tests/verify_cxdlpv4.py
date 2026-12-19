#!/usr/bin/env python3
"""Leitor independente de arquivos .cxdlpv4 (Creality HALOT), para conferir o que o MultiCNC grava.

Escrito em Python a partir da descricao do leitor do ResinDeck (MIT) e do UVtools, sem usar o codigo
Pascal do MultiCNC. Confere: marca e versao, cabecalho, enderecos dentro do arquivo, previas RGB15
(tamanho decodificado), parametros, tabela de camadas (Z crescente, exposicao, area acesa), cada
camada RLE7 decodificando exatamente ResX*ResY pixels, e o CRC do rodape.

Uso: python3 tests/verify_cxdlpv4.py ARQUIVO.cxdlpv4 [...]
"""
import struct
import sys
import zlib


def crc_footer(data):
    # CRC-32 refletido (0xEDB88320), inicio 0, sem xor final:
    # zlib.crc32 usa inicio 0xFFFFFFFF e xor final; desfaz os dois.
    table = []
    for n in range(256):
        c = n
        for _ in range(8):
            c = (0xEDB88320 ^ (c >> 1)) if c & 1 else c >> 1
        table.append(c)
    crc = 0
    for b in data:
        crc = table[(crc ^ b) & 0xFF] ^ (crc >> 8)
    return crc


def rle7_count(rle):
    pixels = lit = i = 0
    n = len(rle)
    while i < n:
        code = rle[i]; i += 1
        stride = 1
        if code & 0x80:
            code &= 0x7F
            s = rle[i]
            if not s & 0x80:
                stride = s; i += 1
            elif (s & 0xC0) == 0x80:
                stride = ((s & 0x3F) << 8) | rle[i + 1]; i += 2
            elif (s & 0xE0) == 0xC0:
                stride = ((s & 0x1F) << 16) | (rle[i + 1] << 8) | rle[i + 2]; i += 3
            else:
                stride = ((s & 0x0F) << 24) | (rle[i + 1] << 16) | (rle[i + 2] << 8) | rle[i + 3]; i += 4
            if stride == 0:
                raise ValueError("repeticao de tamanho zero")
        pixels += stride
        if code:
            lit += stride
    return pixels, lit


def rgb15_pixels(data):
    words = struct.unpack("<%dH" % (len(data) // 2), data)
    i = total = 0
    while i < len(words):
        dot = words[i]; i += 1
        rep = 1
        if dot & 0x20:
            assert words[i] & 0x3000 == 0x3000, "palavra de repeticao sem 0x3000"
            rep += words[i] & 0xFFF; i += 1
        total += rep
    return total


def verify(path):
    d = open(path, "rb").read()
    errors = []
    msize = struct.unpack_from(">I", d, 0)[0]
    magic = d[4:4 + msize]
    if magic != b"CXSW3DV2\x00":
        errors.append("marca %r" % magic)
    version = struct.unpack_from(">H", d, 4 + msize)[0]
    if version != 4:
        errors.append("versao %d" % version)
    name_at = 4 + msize + 2
    nsize = struct.unpack_from(">I", d, name_at)[0]
    printer = d[name_at + 4:name_at + 4 + nsize].rstrip(b"\x00").decode("latin-1")
    t = name_at + 4 + nsize
    (res_x, res_y, bx, by, bz, height, lh, bottom, prev_s, table, count, prev_l, ptime, proj, params_at,
     params_size, aa, pwm, bpwm, enc, extra_at, extra_size) = struct.unpack_from("<HHfffffIIIIIIIIIIHHIII", d, t)
    n = len(d)
    for name, off in (("previa pequena", prev_s), ("previa grande", prev_l), ("parametros", params_at),
                      ("tabela", table), ("bloco extra", extra_at)):
        if not 0 < off < n:
            errors.append("%s fora do arquivo" % name)
    if params_size != 68 or extra_size != 76 or enc != 0:
        errors.append("tamanhos/cifra inesperados")
    if abs(height - count * lh) > 1e-3:
        errors.append("altura total %.4f != camadas x altura" % height)
    for name, off, maxw in (("pequena", prev_s, 120), ("grande", prev_l, 300)):
        w, h, data_at, length = struct.unpack_from("<4I", d, off)
        if not (0 < w <= maxw and 0 < h <= maxw) or data_at != off + 32:
            errors.append("previa %s %dx%d" % (name, w, h))
        elif rgb15_pixels(d[data_at:data_at + length]) != w * h:
            errors.append("previa %s nao decodifica %d pixels" % (name, w * h))
    p = struct.unpack_from("<10fI2f", d, params_at)
    bottom_lift, bottom_speed, lift, speed, retract = p[:5]
    if p[10] != bottom:
        errors.append("camadas de base nos parametros")
    for v, what in ((lift, "elevacao"), (speed, "velocidade"), (retract, "descida")):
        if not 0 < v < 1000:
            errors.append("%s %.2f" % (what, v))
    ex = struct.unpack_from("<19I", d, extra_at)
    if ex[9] != 4 or struct.unpack("<f", struct.pack("<I", ex[15]))[0] != p[11]:
        errors.append("bloco extra")
    pixel_area = (bx / res_x) * (by / res_y)
    last_z = 0.0
    end = table + 40 * count
    for i in range(count):
        z, expo, off, addr, size, _, _, area, _, _ = struct.unpack_from("<3f7I", d, table + 40 * i)
        if z <= last_z:
            errors.append("Z da camada %d nao cresce" % i)
        last_z = z
        if addr != end:
            errors.append("camada %d fora de ordem (%d != %d)" % (i, addr, end))
        lift_i = struct.unpack_from("<f", d, addr)[0]
        want_lift = bottom_lift if i < bottom else lift
        if abs(lift_i - want_lift) > 1e-4:
            errors.append("elevacao da camada %d" % i)
        pixels, lit = rle7_count(d[addr + 44:addr + size])
        if pixels != res_x * res_y:
            errors.append("camada %d decodifica %d pixels, tela tem %d" % (i, pixels, res_x * res_y))
        if area != int(lit * pixel_area):
            errors.append("area da camada %d" % i)
        end = addr + size
    if end != n - 4:
        errors.append("sobram %d bytes antes do CRC" % (n - 4 - end))
    if crc_footer(d[:-4]) != struct.unpack(">I", d[-4:])[0]:
        errors.append("CRC do rodape")
    print("%s %s: %s %dx%d, %d camadas de %.3f mm, mesa %.2f x %.2f x %.0f, elevacao %.1f mm a %.0f mm/min" % (
        "ok  " if not errors else "FAIL", path.split("/")[-1], printer, res_x, res_y, count, lh, bx, by, bz, lift, speed))
    for e in errors[:10]:
        print("     -", e)
    return not errors


if __name__ == "__main__":
    ok = all([verify(p) for p in sys.argv[1:]])
    sys.exit(0 if ok and len(sys.argv) > 1 else 1)
