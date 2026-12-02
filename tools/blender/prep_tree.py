"""Prepara os modelos de árvore baixados (art_source/trees) para o Project Vortex.

Reprodutível e sem passos manuais. Rodar da raiz do projeto:

    blender --background --factory-startup --python tools/blender/prep_tree.py
    blender --background --factory-startup --python tools/blender/prep_tree.py -- oak_0 poplar_1   (só essas)

Para cada modelo de origem:
  1. importa o glTF sem soldar vértices (cada ilha de UV do autor é um pedaço: tronco em
     duas metades, cada galho um tubo) e aplica as transformações;
  2. normaliza: base do tronco na origem, Z para cima, altura H = 10 m;
  3. casca: rotula as ilhas (tronco = as que tocam o chão), solda por distância, reduz
     (Decimate) e volta a separar nas fronteiras entre ilhas; monta a hierarquia pelas
     juntas (BFS a partir do tronco) e escolhe os galhos principais (os maiores filhos
     diretos do tronco, por volume de madeira da sub-árvore);
  4. folhagem: cada ilha é um cartão; o cartão fica preso ao vértice de casca mais
     próximo (e com ele ao galho principal daquele vértice).
Para cada variação (VARIANTS): deforma (copa mais estreita ou larga, elipse, tronco
esticado, inclinação; os cartões andam pelo centro e não se deformam), tira galhos se
pedido, grava os canais que os shaders leem e exporta assets/trees/<nome>.glb + .json.
As texturas são reduzidas uma vez por espécie (assets/trees/<origem>_*.png/jpg), e o
sprite das folhas que voam (leaf_sprites.png) é recortado do atlas do carvalho e do junípero.

Canais da malha (convenção de scripts/world/tree_builder.gd e inc/tree_sway.gdshaderinc):
  UV (TEXCOORD_0)    o UV do modelo (casca e atlas de folha)
  UV2 (TEXCOORD_1)   x = altura / H · y = w1 (peso do galho de 1º nível: 0 no tronco,
                     até 0,5 na ponta do galho principal; os de 2º nível partem do valor
                     do pai na junta e vão a 0,5)
  COLOR (COLOR_0)    r = fase do galho de 1º nível · g = w2 (peso do 2º nível) ·
                     b = fase do galho de 2º nível · a = (número do galho principal) / 16,
                     0 no tronco e nos galhos que não se soltam
  CUSTOM0 (TEXCOORD_2) folha: x = profundidade na copa (0 miolo, 1 borda) · y = sorteio
                     fixo do cartão (0..1: a copa perde primeiro os de valor baixo)
                     casca: x = 1 se o pedaço sai no LOD 1 (galho fino), y = 0
Os cartões copiam os canais de balanço do ponto de casca que os sustenta: andam juntos
com o galho e não descolam.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_source", "trees")
OUT = os.path.join(ROOT, "assets", "trees")

H = 10.0
## densidade da madeira verde (kg/m³): a mesma STEM_DENSITY de scripts/world/fracture.gd
WOOD_DENSITY = 850.0
## altura (fração de H) abaixo da qual uma ilha de casca conta como tronco
TRUNK_Z = 0.03

SOURCES = {
    "oak": {
        "file": "oak/scene.gltf", "bark": "bark", "leaf": "branches_projection",
        # 5,7 mil triângulos de casca: 30% fica (o tronco e os galhos são tubos lisos)
        "bark_ratio": 0.29, "max_limbs": 6, "min_share": 0.04,
        "textures": {
            "bark": ("oak/textures/bark_diffuse.jpeg", "oak_bark.jpg", 1024),
            "leaf": ("oak/textures/branches_projection_diffuse.png", "oak_leaf.png", 1024),
        },
    },
    "juniper": {
        "file": "juniper/scene.gltf", "bark": "Tree_0Mat", "leaf": "Tree_1Mat",
        "bark_ratio": 0.75, "max_limbs": 5, "min_share": 0.015, "trunk_z": 0.008,
        # 64 cartões só: a folhagem é copiada duas vezes, girada em volta do tronco
        # (ângulo, deslocamento em z em m, escala da altura)
        "dup": [(120.0, 0.25, 0.97), (240.0, -0.2, 1.0)],
        "textures": {
            "bark": ("juniper/textures/Tree_0Mat_baseColor.png", "juniper_bark.jpg", 512),
            "bark_normal": ("juniper/textures/Tree_0Mat_normal.png", "juniper_bark_normal.png", 512),
            "leaf": ("juniper/textures/Tree_1Mat_baseColor.png", "juniper_leaf.png", 1024),
        },
    },
}

## Deformações por variação (tudo no tamanho nominal, H = 10 m):
##   crown_r   raio de copa alvo (m): a casca e os centros dos cartões além de `core_r`
##             do eixo se aproximam ou se afastam dele
##   ellipse   achata a copa numa direção (0 = redonda) · ellipse_deg = a direção
##   zmap      remapeamento da altura por nós (fração de H, entra → sai)
##   lean      inclinação do topo (m) na direção lean_deg, com o quadrado da altura
##   card      escala dos cartões em volta do próprio centro
##   drop      galhos principais retirados (pelo rank de tamanho, 0 = o maior)
VARIANTS = {
    "oak_0": {"src": "oak", "crown_r": 3.5, "ellipse": 0.0, "card": 1.05},
    "oak_1": {"src": "oak", "crown_r": 3.3, "ellipse": 0.18, "ellipse_deg": 40, "lean": 0.35, "lean_deg": 200, "card": 1.0, "drop": [2]},
    "oak_2": {"src": "oak", "crown_r": 3.7, "ellipse": 0.12, "ellipse_deg": 120, "zmap": [(0, 0), (0.3, 0.26), (1, 1)], "card": 1.1, "drop": [4]},
    # álamo: o carvalho com a copa apertada numa coluna e o tronco esticado
    "poplar_0": {"src": "oak", "crown_r": 1.5, "core_r": 0.3, "zmap": [(0, 0), (0.3, 0.4), (1, 1)], "card": 0.8},
    "poplar_1": {"src": "oak", "crown_r": 1.35, "core_r": 0.3, "ellipse": 0.15, "ellipse_deg": 70, "zmap": [(0, 0), (0.3, 0.42), (1, 1)], "lean": 0.25, "lean_deg": 30, "card": 0.8},
    "poplar_2": {"src": "oak", "crown_r": 1.65, "core_r": 0.3, "zmap": [(0, 0), (0.3, 0.36), (1, 1)], "card": 0.85, "drop": [1]},
    # conífera: o junípero, um pouco mais largo (a copa dele é uma coluna fina)
    "conifer_0": {"src": "juniper", "crown_r": 1.7, "core_r": 0.15, "card": 1.55},
    "conifer_1": {"src": "juniper", "crown_r": 1.55, "core_r": 0.15, "ellipse": 0.15, "ellipse_deg": 10, "lean": 0.2, "lean_deg": 90, "card": 1.5},
    "conifer_2": {"src": "juniper", "crown_r": 1.85, "core_r": 0.15, "zmap": [(0, 0), (0.15, 0.1), (1, 1)], "card": 1.6, "drop": [0]},
    # arbusto: o carvalho com o tronco encolhido até virar um toco escondido na copa
    "shrub_0": {"src": "oak", "crown_r": 3.4, "core_r": 0.2, "zmap": [(0, 0), (0.22, 0.04), (0.35, 0.16), (1, 1)], "card": 1.25},
    "shrub_1": {"src": "oak", "crown_r": 3.2, "core_r": 0.2, "ellipse": 0.2, "ellipse_deg": 60, "zmap": [(0, 0), (0.22, 0.05), (0.35, 0.18), (1, 1)], "card": 1.2, "drop": [3]},
    "shrub_2": {"src": "oak", "crown_r": 3.6, "core_r": 0.2, "zmap": [(0, 0), (0.22, 0.03), (0.35, 0.14), (1, 1)], "card": 1.3, "drop": [0]},
}


def log(*a):
    print("[prep_tree]", *a, flush=True)


# ---- importação e normalização ---------------------------------------------------------

def import_source(cfg):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, cfg["file"]), merge_vertices=False)
    bark = leaf = None
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        names = [s.material.name for s in o.material_slots if s.material]
        if any(cfg["bark"] in n for n in names):
            bark = o
        elif any(cfg["leaf"] in n for n in names):
            leaf = o
    assert bark is not None and leaf is not None, "não achei casca/folha"
    out = []
    for o in (bark, leaf):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        out.append(bm)
    return out


def normalize(bark, leaf):
    zs = [v.co.z for v in bark.verts]
    zmin = min(zs)
    zmax = max(max(zs), max(v.co.z for v in leaf.verts))
    hraw = zmax - zmin
    base = [v.co for v in bark.verts if v.co.z < zmin + 0.02 * hraw]
    cx = sum(p.x for p in base) / len(base)
    cy = sum(p.y for p in base) / len(base)
    k = H / hraw
    for bm in (bark, leaf):
        for v in bm.verts:
            v.co = Vector(((v.co.x - cx) * k, (v.co.y - cy) * k, (v.co.z - zmin) * k))
    log("altura original %.3f, escala %.6g" % (hraw, k))


def face_islands(bm):
    """Rótulo de ilha por face (faces ligadas por vértice)."""
    bm.faces.ensure_lookup_table()
    label = [-1] * len(bm.faces)
    n = 0
    for f in bm.faces:
        if label[f.index] >= 0:
            continue
        stack = [f]
        label[f.index] = n
        while stack:
            g = stack.pop()
            for v in g.verts:
                for h in v.link_faces:
                    if label[h.index] < 0:
                        label[h.index] = n
                        stack.append(h)
        n += 1
    return label, n


def bm_to_object(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---- casca: ilhas, redução e hierarquia ---------------------------------------------------

def prepare_bark(bark, cfg):
    label, n = face_islands(bark)
    lay = bark.faces.layers.int.new("island")
    # tronco = todas as ilhas que descem até perto do chão (o carvalho tem o tronco em
    # duas metades de UV)
    low = [1e9] * n
    for f in bark.faces:
        for v in f.verts:
            low[label[f.index]] = min(low[label[f.index]], v.co.z)
    remap = {}
    nxt = 1
    for i in range(n):
        if low[i] < cfg.get("trunk_z", TRUNK_Z) * H:
            remap[i] = 0
        else:
            remap[i] = nxt
            nxt += 1
    for f in bark.faces:
        f[lay] = remap[label[f.index]]
    log("casca: %d ilhas, %d no tronco" % (n, sum(1 for i in range(n) if remap[i] == 0)))

    # solda, reduz e separa de novo nas fronteiras
    bmesh.ops.remove_doubles(bark, verts=bark.verts[:], dist=0.004)
    ob = bm_to_object(bark, "bark_tmp")
    if cfg["bark_ratio"] < 0.999:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = cfg["bark_ratio"]
        mod.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    else:
        me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    lay = bm.faces.layers.int.get("island")
    assert lay is not None, "o Decimate perdeu o atributo de ilha"
    joints = {}
    cut = []
    for e in bm.edges:
        ids = {f[lay] for f in e.link_faces}
        if len(ids) > 1:
            cut.append(e)
            mid = (e.verts[0].co + e.verts[1].co) * 0.5
            ids = sorted(ids)
            for a in ids:
                for b in ids:
                    if a != b:
                        joints.setdefault((a, b), []).append(mid.copy())
    bmesh.ops.split_edges(bm, edges=cut)
    log("casca reduzida: %d triângulos, %d arestas de junta" % (len(bm.faces), len(cut)))
    return bm, joints


def island_stats(bm, lay):
    """Área, centro, eixo principal e raio médio de cada ilha (para o volume de madeira)."""
    pts = {}
    area = {}
    for f in bm.faces:
        i = f[lay]
        area[i] = area.get(i, 0.0) + f.calc_area()
        for v in f.verts:
            pts.setdefault(i, {})[v.index] = v.co.copy()
    stats = {}
    for i, d in pts.items():
        p = list(d.values())
        c = sum(p, Vector()) / len(p)
        # eixo principal por iteração de potência na covariância
        cov = [[0.0] * 3 for _ in range(3)]
        for q in p:
            r = q - c
            for a in range(3):
                for b in range(3):
                    cov[a][b] += r[a] * r[b]
        ax = Vector((0.3, 0.4, 0.86))
        for _ in range(30):
            nx = Vector([sum(cov[a][b] * ax[b] for b in range(3)) for a in range(3)])
            if nx.length < 1e-12:
                break
            ax = nx.normalized()
        rad = sum(((q - c) - ax * (q - c).dot(ax)).length for q in p) / len(p)
        stats[i] = {"area": area[i], "center": c, "axis": ax, "radius": rad,
                    "volume": area[i] * rad * 0.5, "pts": p}
    return stats


def hierarchy(stats, joints):
    """Pai de cada ilha: BFS pelas juntas a partir do tronco; ilha solta vai para a mais perto."""
    parent = {0: None}
    joint_at = {}
    order = [0]
    queue = [0]
    adj = {}
    for (a, b), mids in joints.items():
        adj.setdefault(a, []).append(b)
    while queue:
        a = queue.pop(0)
        for b in sorted(adj.get(a, []), key=lambda b: -stats[b]["volume"]):
            if b not in parent:
                parent[b] = a
                mids = joints[(a, b)]
                joint_at[b] = sum(mids, Vector()) / len(mids)
                order.append(b)
                queue.append(b)
    loose = [i for i in stats if i not in parent]
    while loose:
        best = None
        for i in loose:
            kd = KDTree(len(stats[i]["pts"]))
            for k, q in enumerate(stats[i]["pts"]):
                kd.insert(q, k)
            kd.balance()
            for j in order:
                for q in stats[j]["pts"][:: max(1, len(stats[j]["pts"]) // 200)]:
                    co, _, dist = kd.find(q)
                    if best is None or dist < best[0]:
                        best = (dist, i, j, (co + q) * 0.5)
        _, i, j, at = best
        parent[i] = j
        joint_at[i] = at
        order.append(i)
        loose.remove(i)
    return parent, joint_at, order


def subtree_volume(stats, parent, order):
    vol = {i: stats[i]["volume"] for i in stats}
    for i in reversed(order):
        p = parent[i]
        if p is not None:
            vol[p] += vol[i]
    return vol


# ---- folhagem ------------------------------------------------------------------------------

def cards_of(leaf):
    label, n = face_islands(leaf)
    cards = [[] for _ in range(n)]
    for f in leaf.faces:
        cards[label[f.index]].append(f.index)
    return cards


# ---- deformação ----------------------------------------------------------------------------

def make_deform(v, natural_r, core_r):
    s = (v["crown_r"] - core_r) / max(natural_r - core_r, 1e-3)
    e = v.get("ellipse", 0.0)
    ed = math.radians(v.get("ellipse_deg", 0.0))
    knots = v.get("zmap", [(0, 0), (1, 1)])
    lean = v.get("lean", 0.0)
    ld = math.radians(v.get("lean_deg", 0.0))

    def zmap(z):
        t = z / H
        for (a0, b0), (a1, b1) in zip(knots[:-1], knots[1:]):
            if t <= a1 or (a1, b1) == knots[-1]:
                f = (t - a0) / max(a1 - a0, 1e-6)
                return (b0 + (b1 - b0) * f) * H
        return z

    def deform(p):
        x, y, z = p.x, p.y, p.z
        r = math.hypot(x, y)
        if r > core_r:
            th = math.atan2(y, x)
            k = s * (1.0 + e * math.cos(2.0 * (th - ed)))
            r2 = core_r + (r - core_r) * k
            x, y = math.cos(th) * r2, math.sin(th) * r2
        z2 = zmap(z)
        f = (z2 / H) ** 2
        return Vector((x + math.cos(ld) * lean * f, y + math.sin(ld) * lean * f, z2))

    return deform


# ---- uma variação ----------------------------------------------------------------------------

def build_variant(name, v, base):
    rnd = random.Random(hash_name(name))
    bark0, leaf0 = base["bark"], base["leaf"]
    stats, parent, joint_at, order = base["stats"], base["parent"], base["joint_at"], base["order"]
    limbs = base["limbs"]
    core_r = v.get("core_r", base["core_r"])
    deform = make_deform(v, base["natural_r"], core_r)
    dropped = {limbs[k] for k in v.get("drop", []) if k < len(limbs)}
    kept_limbs = [i for i in limbs if i not in dropped]
    limb_id = {}
    for i in order:
        if i == 0:
            continue
        root = i
        while parent[root] != 0:
            root = parent[root]
        limb_id[i] = root
    gone = {i for i in order if i != 0 and limb_id[i] in dropped}

    bark = bark0.copy()
    lay = bark.faces.layers.int.get("island")
    uv0 = bark.loops.layers.uv.active
    dead = [f for f in bark.faces if f[lay] in gone]
    bmesh.ops.delete(bark, geom=dead, context="FACES")
    for vv in bark.verts:
        vv.co = deform(vv.co)
    bark.normal_update()

    # base, comprimento, fase e pesos de cada ilha (depois da deformação)
    pts = {}
    for f in bark.faces:
        for vv in f.verts:
            pts.setdefault(f[lay], {})[vv.index] = vv.co
    info = {}
    for i in order:
        if i in gone or i not in pts:
            continue
        p = list(pts[i].values())
        if i == 0:
            info[0] = {"base": Vector(), "len": 1.0, "p1": 0.0, "p2": 0.0, "level": 0}
            continue
        b = deform(joint_at[i])
        ln = max((q - b).length for q in p)
        anc = parent[i]
        while anc not in info:
            anc = parent[anc]
        par = info[anc]
        level = par["level"] + 1
        d = {"base": b, "len": max(ln, 0.05), "level": level}
        if level == 1:
            d["p1"] = rnd.random()
            d["p2"] = 0.0
            d["w1_0"], d["w2_0"] = 0.0, 0.0
        else:
            d["p1"] = par["p1"]
            d["p2"] = rnd.random() if level == 2 else par["p2"]
            w1, w2 = channels(par, b)
            d["w1_0"], d["w2_0"] = w1, w2
        info[i] = d

    def ident(i):
        if i == 0:
            return 0
        root = limb_id[i]
        return kept_limbs.index(root) + 1 if root in kept_limbs else 0

    # volumes e massas na geometria final
    st = island_stats(bark, lay)

    # folhagem: cada cartão anda pelo centro e copia os canais do ponto de casca que o sustenta
    leaf = leaf0.copy()
    leaf.faces.ensure_lookup_table()
    luv = leaf.loops.layers.uv.active
    kd = KDTree(len(base["bark_pts"]))
    for k, (q, isl) in enumerate(base["bark_pts"]):
        kd.insert(q, k)
    kd.balance()
    card_data = []
    remove = []
    for ci, faces in enumerate(base["cards"]):
        vs = {vv.index: vv for fi in faces for vv in leaf.faces[fi].verts}
        c0 = sum((vv.co for vv in vs.values()), Vector()) / len(vs)
        co, k, _ = kd.find(c0)
        isl = base["bark_pts"][k][1]
        if isl in gone:
            remove.extend(leaf.faces[fi] for fi in faces)
            continue
        c1 = deform(c0)
        for vv in vs.values():
            vv.co = c1 + (vv.co - c0) * v.get("card", 1.0)
        card_data.append((faces, isl, deform(co), c1, base["card_r"][ci]))
    leaf.normal_update()
    # cartões: normal metade a do cartão, metade a radial da copa (a luz vê um volume só)
    zc = sum(c[3].z for c in card_data) / len(card_data)
    rh = sorted(math.hypot(c[3].x, c[3].y) for c in card_data)[int(len(card_data) * 0.92)]
    rv = sorted(abs(c[3].z - zc) for c in card_data)[int(len(card_data) * 0.92)]
    crown_c = Vector((0.0, 0.0, zc))

    verts, tris, mats = [], [], []
    l_uv0, l_uv1, l_uv2, l_col, l_nrm = [], [], [], [], []
    tri_limb = []
    tri_island = []
    # casca
    vmap = {}
    for f in bark.faces:
        i = f[lay]
        d = info[i]
        lid = ident(i)
        # galho fino (não é tronco nem a ilha-mãe de um galho principal): sai no LOD 1
        small = i != 0 and i not in base["limbs"] and st[i]["volume"] < base["small_vol"]
        tri = []
        for loop in f.loops:
            vv = loop.vert
            if vv.index not in vmap:
                vmap[vv.index] = len(verts)
                verts.append(vv.co.copy())
            tri.append(vmap[vv.index])
            w1, w2 = channels(d, vv.co) if i != 0 else (0.0, 0.0)
            l_uv0.append(tuple(loop[uv0].uv))
            l_uv1.append((max(vv.co.z, 0.0) / H, w1))
            l_uv2.append((1.0 if small else 0.0, 0.0))
            l_col.append((d["p1"], w2, d["p2"], lid / 16.0))
            l_nrm.append(vv.normal.copy())
        tris.append(tri)
        mats.append(0)
        tri_limb.append(lid)
        tri_island.append(i)
    n_bark = len(tris)
    # folhagem
    leaf.faces.ensure_lookup_table()
    for faces, isl, at, c1, r in card_data:
        d = info[isl]
        w1, w2 = channels(d, at) if isl != 0 else (0.0, 0.0)
        w2 = min(w2 + 0.06, 0.65)
        lid = ident(isl)
        dd = Vector((c1.x / rh, c1.y / rh, (c1.z - zc) / rv))
        depth = min(dd.length, 1.0)
        radial = (c1 - crown_c)
        radial = Vector((radial.x / rh, radial.y / rh, radial.z / rv)).normalized()
        lmap = {}
        for fi in faces:
            f = leaf.faces[fi]
            fn = f.normal
            tri = []
            for loop in f.loops:
                vv = loop.vert
                if vv.index not in lmap:
                    lmap[vv.index] = len(verts)
                    verts.append(vv.co.copy())
                tri.append(lmap[vv.index])
                l_uv0.append(tuple(loop[luv].uv))
                l_uv1.append((max(at.z, 0.0) / H, w1))
                l_uv2.append((depth, r))
                l_col.append((d["p1"], w2, d["p2"], lid / 16.0))
                n = (fn * 0.35 + radial * 0.65)
                l_nrm.append(n.normalized() if n.length > 1e-6 else radial)
            tris.append(tri)
            mats.append(1)
            tri_limb.append(lid)
            tri_island.append(isl)
    n_leaf = len(tris) - n_bark

    # ---- dados para o jogo (coordenadas do Godot: x, z, -y) ----
    def g(p):
        return [round(p.x, 4), round(p.z, 4), round(-p.y, 4)]

    trunk = trunk_axis(bark, lay)
    wood_total = sum(s["volume"] for s in st.values()) * WOOD_DENSITY
    limb_json = []
    for n_i, root in enumerate(kept_limbs):
        members = [i for i in info if i != 0 and limb_id.get(i) == root and i in st]
        vol = sum(st[i]["volume"] for i in members)
        com = sum((st[i]["center"] * st[i]["volume"] for i in members), Vector()) / max(vol, 1e-9)
        b = info[root]["base"]
        tip_d = max(max((q - b).length for q in st[i]["pts"]) for i in members)
        tip = max((q for i in members for q in st[i]["pts"]), key=lambda q: (q - b).length)
        cards_n = sum(1 for c in card_data if limb_id.get(c[1]) == root)
        limb_json.append({
            "id": n_i + 1, "base": g(b), "dir": g((tip - b).normalized()), "length": round(tip_d, 3),
            "radius": round(st[root]["radius"], 3), "com": g(com),
            "mass": round(vol * WOOD_DENSITY, 1), "wood_share": round(vol * WOOD_DENSITY / wood_total, 4),
            "cards": cards_n, "card_share": round(cards_n / max(len(card_data), 1), 4),
            "triangles": sum(1 for t in tri_limb if t == n_i + 1),
        })
    lod1 = sum(1 for k in range(n_bark) if l_uv2[k * 3][0] < 0.5) + n_leaf
    meta = {
        "name": name, "source": v["src"], "H": H,
        "crown_radius": round(rh, 3), "crown_center": g(crown_c), "crown_half_height": round(rv, 3),
        "triangles": {"total": len(tris), "bark": n_bark, "leaves": n_leaf},
        "cards": len(card_data),
        "wood_mass": round(wood_total, 1),
        "trunk": {"pts": [g(p) for p in trunk[0]], "radii": [round(r, 4) for r in trunk[1]]},
        "limbs": limb_json,
        "textures": base["textures"],
        "leaf_mean": base["leaf_mean"],
        "bark_mean": base["bark_mean"],
    }

    # ---- malhas ----
    mat_bark = bpy.data.materials.get("bark") or bpy.data.materials.new("bark")
    mat_leaf = bpy.data.materials.get("leaf") or bpy.data.materials.new("leaf")
    objs = [make_mesh("tree", verts, tris, mats, l_uv0, l_uv1, l_uv2, l_col, l_nrm, (mat_bark, mat_leaf))]
    for n_i in range(len(kept_limbs)):
        sel = [k for k in range(len(tris)) if tri_limb[k] == n_i + 1]
        if not sel:
            continue
        sv, st_tris, remapv = [], [], {}
        su0, su1, su2, sc, sn, sm = [], [], [], [], [], []
        for k in sel:
            t = []
            for j, vi in enumerate(tris[k]):
                if vi not in remapv:
                    remapv[vi] = len(sv)
                    sv.append(verts[vi])
                t.append(remapv[vi])
                li = k * 3 + j
                su0.append(l_uv0[li])
                su1.append((0.0, 0.0))
                su2.append(l_uv2[li])
                sc.append((0.0, 0.0, 0.0, 0.0))
                sn.append(l_nrm[li])
            st_tris.append(t)
            sm.append(mats[k])
        objs.append(make_mesh("limb_%d" % (n_i + 1), sv, st_tris, sm, su0, su1, su2, sc, sn, (mat_bark, mat_leaf)))
    export(objs, os.path.join(OUT, name + ".glb"))
    write_import(os.path.join(OUT, name + ".glb"), "scene")
    with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=1)
    for o in objs:
        bpy.data.objects.remove(o)
    log("%s: %d triângulos (casca %d, folha %d em %d cartões; LOD1 %d), %d galhos principais, raio de copa %.2f m" % (
        name, len(tris), n_bark, n_leaf, len(card_data), lod1, len(kept_limbs), rh))
    bark.free()
    leaf.free()


def channels(d, p):
    """w1, w2 de um ponto `p` de uma ilha com dados `d`."""
    if d["level"] == 0:
        return 0.0, 0.0
    t = min((p - d["base"]).length / d["len"], 1.0)
    if d["level"] == 1:
        return 0.5 * t, 0.0
    return d["w1_0"] + (0.5 - d["w1_0"]) * t, d["w2_0"] + (0.5 - d["w2_0"]) * t


def trunk_axis(bm, lay):
    """Centro e raio do tronco a cada 0,5 m (fatias da ilha 0)."""
    pts = [vv.co.copy() for vv in {vv for f in bm.faces if f[lay] == 0 for vv in f.verts}]
    top = max(p.z for p in pts)
    out_p, out_r = [], []
    z = 0.0
    while z <= top + 1e-3:
        sl = [p for p in pts if abs(p.z - z) < 0.25]
        if len(sl) >= 3:
            c = sum(sl, Vector()) / len(sl)
            c.z = z
            r = sum(math.hypot(p.x - c.x, p.y - c.y) for p in sl) / len(sl)
            out_p.append(c)
            out_r.append(r)
        z += 0.5
    return out_p, out_r


def make_mesh(name, verts, tris, mats, uv0, uv1, uv2, col, nrm, materials):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in verts], [], [tuple(t) for t in tris])
    for m in materials:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mats)
    for p in me.polygons:
        p.use_smooth = True
    # (o exportador glTF grava v' = 1 - v; o UV do modelo já veio virado na importação,
    # os canais próprios são desvirados aqui para chegar ao Godot com o valor certo)
    for lname, data, flip in (("UVMap", uv0, False), ("UV2", uv1, True), ("UV3", uv2, True)):
        layer = me.uv_layers.new(name=lname)
        layer.data.foreach_set("uv", [c for uv in data for c in ((uv[0], 1.0 - uv[1]) if flip else uv)])
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    ca.data.foreach_set("color", [c for rgba in col for c in rgba])
    me.color_attributes.active_color = ca
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.normals_split_custom_set([tuple(n) for n in nrm])
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def export(objs, path):
    for o in bpy.data.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_texcoords=True, export_normals=True,
        export_tangents=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_materials="PLACEHOLDER", export_image_format="NONE", export_yup=True, export_apply=False,
        export_extras=False, export_animations=False)


def write_import(path, kind, extra=None):
    """Arquivo .import do Godot com os parâmetros certos (mantém o uid se já existir)."""
    uid = ""
    imp = path + ".import"
    if os.path.exists(imp):
        for line in open(imp, encoding="utf-8"):
            if line.startswith("uid="):
                uid = line.strip()
    if kind == "scene":
        head = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n'
        params = {"meshes/ensure_tangents": "false", "meshes/generate_lods": "false",
                  "meshes/create_shadow_meshes": "false", "meshes/light_baking": "0",
                  "meshes/force_disable_compression": "true", "animation/import": "false"}
    else:
        head = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n'
        params = {"compress/mode": "2", "mipmaps/generate": "true", "detect_3d/compress_to": "0"}
    params.update(extra or {})
    with open(imp, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + (uid + "\n" if uid else "") + "\n[params]\n\n")
        for k, v in params.items():
            fh.write("%s=%s\n" % (k, v))


def hash_name(s):
    h = 2166136261
    for ch in s.encode():
        h = ((h ^ ch) * 16777619) & 0xFFFFFFFF
    return h


# ---- texturas -----------------------------------------------------------------------------

def reduce_textures(cfg):
    out = {}
    for key, (src, dst, size) in cfg["textures"].items():
        img = bpy.data.images.load(os.path.join(SRC, src))
        if img.size[0] > size:
            img.scale(size, size)
        path = os.path.join(OUT, dst)
        img.filepath_raw = path
        img.file_format = "JPEG" if dst.endswith(".jpg") else "PNG"
        if dst.endswith(".jpg"):
            bpy.context.scene.render.image_settings.file_format = "JPEG"
            bpy.context.scene.render.image_settings.quality = 88
            img.save_render(path)
        else:
            img.save()
        out[key] = dst
        bpy.data.images.remove(img)
        extra = {}
        if key == "leaf":
            extra = {"mipmaps/preserve_alpha_test_coverage": "true", "mipmaps/alpha_test_threshold": "0.5"}
        elif key == "bark_normal":
            extra = {"compress/normal_map": "1"}
        write_import(path, "texture", extra)
    return out


def leaf_mean(path):
    """Cor média dos texels opacos do atlas (o shader tinge em relação a ela)."""
    img = bpy.data.images.load(path)
    px = pixels(img)
    bpy.data.images.remove(img)
    op = px[px[:, :, 3] > 0.5][:, :3]
    return [round(float(c), 4) for c in op.mean(axis=0)]


def texture_mean(path):
    """Cor média da textura inteira (casca), em sRGB como no arquivo."""
    img = bpy.data.images.load(path)
    px = pixels(img)
    bpy.data.images.remove(img)
    return [round(float(c), 4) for c in px[:, :, :3].reshape(-1, 3).mean(axis=0)]


def pixels(img):
    """Pixels como matriz (linha 0 = topo da imagem), floats 0..1."""
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[::-1]


def leaf_sprites():
    """Três células de 128²: duas folhas do carvalho e um raminho do junípero (partículas)."""
    cells = [
        ("oak/textures/branches_projection_diffuse.png", (490, 1400, 600, 1560)),
        ("oak/textures/branches_projection_diffuse.png", (1350, 2750, 1510, 2860)),
        ("juniper/textures/Tree_1Mat_baseColor.png", (170, 560, 330, 760)),
    ]
    cw = 128
    out = np.zeros((cw, cw * 3, 4), dtype=np.float32)
    for c, (src, (x0, y0, x1, y1)) in enumerate(cells):
        img = bpy.data.images.load(os.path.join(SRC, src))
        px = pixels(img)
        bpy.data.images.remove(img)
        side = max(x1 - x0, y1 - y0)
        cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        jj, ii = np.mgrid[0:cw, 0:cw]
        sx = (cx + (ii / cw - 0.5) * side).astype(int)
        sy = (cy + (jj / cw - 0.5) * side).astype(int)
        ok = (sx >= x0) & (sx < x1) & (sy >= y0) & (sy < y1)
        cell = px[np.clip(sy, 0, px.shape[0] - 1), np.clip(sx, 0, px.shape[1] - 1)]
        cell[~ok] = 0.0
        out[:, c * cw:(c + 1) * cw] = cell
    sp = bpy.data.images.new("leaf_sprites", cw * 3, cw, alpha=True)
    sp.pixels.foreach_set(out[::-1].ravel())
    sp.filepath_raw = os.path.join(OUT, "leaf_sprites.png")
    sp.file_format = "PNG"
    sp.save()
    write_import(sp.filepath_raw, "texture", {"mipmaps/preserve_alpha_test_coverage": "true"})


# ---- principal -----------------------------------------------------------------------------

def prepare_source(key):
    cfg = SOURCES[key]
    log("== origem %s ==" % key)
    bark, leaf = import_source(cfg)
    normalize(bark, leaf)
    duplicate_cards(leaf, cfg.get("dup", []))
    bark, joints = prepare_bark(bark, cfg)
    lay = bark.faces.layers.int.get("island")
    stats = island_stats(bark, lay)
    parent, joint_at, order = hierarchy(stats, joints)
    sub = subtree_volume(stats, parent, order)
    total = sub[0]
    first = sorted([i for i in order if parent.get(i) == 0], key=lambda i: -sub[i])
    limbs = [i for i in first if sub[i] >= cfg["min_share"] * total][: cfg["max_limbs"]]
    log("hierarquia: %d ilhas, %d filhas do tronco; galhos principais %s (fração da madeira %s)" % (
        len(order), len(first), limbs, [round(sub[i] / total, 3) for i in limbs]))
    for i in first:
        log("  filha %d: volume da sub-árvore %.4f m³ (%.1f%%), %d ilhas" % (
            i, sub[i], 100 * sub[i] / total, sum(1 for j in order if root_of(j, parent) == i)))
    cards = cards_of(leaf)
    leaf.faces.ensure_lookup_table()
    rnd = random.Random(1234)
    card_r = [rnd.random() for _ in cards]
    bark_pts = []
    for f in bark.faces:
        for vv in f.verts:
            bark_pts.append((vv.co.copy(), f[lay]))
    centers = []
    for faces in cards:
        vs = {vv.index: vv.co for fi in faces for vv in leaf.faces[fi].verts}
        centers.append(sum(vs.values(), Vector()) / len(vs))
    hd = sorted(math.hypot(c.x, c.y) for c in centers)
    natural_r = hd[int(len(hd) * 0.92)]
    trunk_r = trunk_axis(bark, lay)[1]
    small_vol = 0.01 * total
    tex = reduce_textures(cfg)
    mean = leaf_mean(os.path.join(OUT, tex["leaf"]))
    bark_mean = texture_mean(os.path.join(OUT, tex["bark"]))
    log("cartões %d, raio natural da copa %.2f m, raio do tronco na base %.2f m, cor média da folha %s" % (
        len(cards), natural_r, trunk_r[0] if trunk_r else -1, mean))
    return {"bark": bark, "leaf": leaf, "stats": stats, "parent": parent, "joint_at": joint_at,
            "order": order, "limbs": limbs, "cards": cards, "card_r": card_r, "bark_pts": bark_pts,
            "natural_r": natural_r, "core_r": 0.6, "small_vol": small_vol, "textures": tex, "leaf_mean": mean,
            "bark_mean": bark_mean}


def duplicate_cards(leaf, copies):
    """Copia a folhagem girada em volta do tronco (copa rala demais no original)."""
    if not copies:
        return
    geom = leaf.verts[:] + leaf.edges[:] + leaf.faces[:]
    for deg, dz, k in copies:
        new = bmesh.ops.duplicate(leaf, geom=geom)["geom"]
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        for v in new:
            if isinstance(v, bmesh.types.BMVert):
                x, y, z = v.co
                v.co = Vector((x * ca - y * sa, x * sa + y * ca, z * k + dz))
    log("folhagem copiada %d vezes: %d faces" % (len(copies), len(leaf.faces)))


def root_of(i, parent):
    if i == 0:
        return None
    while parent[i] != 0:
        i = parent[i]
    return i


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = argv or list(VARIANTS)
    os.makedirs(OUT, exist_ok=True)
    by_src = {}
    for n in names:
        by_src.setdefault(VARIANTS[n]["src"], []).append(n)
    for src, ns in by_src.items():
        base = prepare_source(src)
        for n in ns:
            build_variant(n, VARIANTS[n], base)
    if not argv:
        leaf_sprites()
    log("pronto")


main()
