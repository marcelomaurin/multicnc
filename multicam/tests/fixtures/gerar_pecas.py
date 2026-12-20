"""Gera as pecas de teste da leitura de peca do MultiCAM (rodar uma vez; os STL ficam no repositorio).
Requer: pip install manifold3d numpy"""
import struct, os
import numpy as np
from manifold3d import Manifold, CrossSection

AQUI = os.path.dirname(os.path.abspath(__file__))

def salvar_stl(m, nome):
    mesh = m.to_mesh()
    v = np.asarray(mesh.vert_properties)[:, :3]
    t = np.asarray(mesh.tri_verts)
    with open(os.path.join(AQUI, nome), "wb") as f:
        f.write(b"MultiCAM peca de teste".ljust(80, b" "))
        f.write(struct.pack("<I", len(t)))
        for a, b, c in t:
            p, q, r = v[a], v[b], v[c]
            n = np.cross(q - p, r - p); l = np.linalg.norm(n); n = n / l if l else n
            f.write(struct.pack("<12fH", *n, *p, *q, *r, 0))

def caixa(x0, y0, z0, x1, y1, z1):
    return Manifold.cube([x1 - x0, y1 - y0, z1 - z0]).translate([x0, y0, z0])

def cilindro(x, y, d, z0, z1, seg=48):
    return Manifold.cylinder(z1 - z0, d / 2, d / 2, seg).translate([x, y, z0])

# tampa 80 x 40 x 12 deslocada (10, 5, 2): furos, recorte, bolsao com degrau
tampa = caixa(0, 0, 0, 80, 40, 12)
tampa -= cilindro(10, 10, 6, -1, 13)
tampa -= cilindro(70, 10, 6, -1, 13)
tampa -= cilindro(40, 10, 14, -1, 13)
tampa -= caixa(60, 24, -1, 72, 34, 13)          # recorte passante 12 x 10
tampa -= caixa(26, 22, 9, 50, 36, 13)           # bolsao 24 x 14, 3 mm
tampa -= caixa(34, 26, 6, 42, 32, 13)           # bolsao interno 8 x 6, 6 mm
salvar_stl(tampa.translate([10, 5, 2]), "tampa.stl")

# suporte em L (contorno nao retangular), 6 mm, com furo de 5 mm
l = CrossSection([[[0, 0], [50, 0], [50, 15], [15, 15], [15, 40], [0, 40]]]).extrude(6)
l -= cilindro(7.5, 30, 5, -1, 7)
salvar_stl(l, "suporte_l.stl")

# bloco com chanfro no topo: deve gerar aviso de superficie inclinada
pts = [[x, y, z] for x in (0, 30) for y in (0, 20) for z in (0,)] + \
      [[0, y, 10] for y in (0, 20)] + [[27, y, 10] for y in (0, 20)] + [[30, y, 7] for y in (0, 20)]
b = Manifold.hull_points(pts)
salvar_stl(b, "bloco_chanfro.stl")
print("ok")
