"""Atlas dos detritos leves (assets/textures/debris_atlas.png), gerado em código.

    python tools/gen_debris_atlas.py              # grava o atlas
    python tools/gen_debris_atlas.py --preview    # e também docs/media/sujeira-atlas.png

Depois: godot --path . --headless --import

8 × 4 células de 128 px (1024 × 512, RGBA). Cada célula é um sprite de detrito desenhado no
espaço físico dele: o eixo comprido é o vertical da célula e a largura é `aspect` × a altura;
o desenho é esticado na horizontal para encher a célula, e a partícula desfaz o esticão com o
retângulo na mesma proporção (ver CELLS em scripts/fx/debris_sprites.gd, que é o espelho desta
tabela, e debris.gdshader / debris_draw.gdshader).

Tinta (coluna `tint`):
  0  a cor é a do sprite (madeira crua, terra, papel, vidro, folha seca...);
  1  o sprite é cinza (sRGB ~0,73, linear ~0,5) e a cor da partícula pinta tudo (folha verde
     pela cor da copa, telha pela cor do telhado);
  2  só o que é cinza no sprite recebe a cor (a tinta); o que tem saturação (madeira crua da
     ponta quebrada, lascado da tinta) fica como está.

Nada de asset de terceiros: só polígonos, ruído de valor e sombreado simples. Semente fixa por
célula: o mesmo script grava sempre o mesmo PNG. Precisa de Pillow e NumPy.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures", "debris_atlas.png")
PREVIEW = os.path.join(ROOT, "docs", "media", "sujeira-atlas.png")

CELL = 128
COLS, ROWS = 8, 4
SS = 4                     # superamostragem: desenha a 512 px e reduz (borda suave)
N = CELL * SS
GRAY = 0.73                # cinza das células tingidas (sRGB): ~0,5 linear

# nome, aspect (largura / altura), tinta: espelho de DebrisSprites.CELLS (o teste confere)
CELLS = [
    ("folha_lobada_a", 0.62, 1), ("folha_lobada_b", 0.60, 1), ("folha_oval", 0.58, 1), ("folha_lanceolada", 0.36, 1),
    ("folha_seca_lobada", 0.62, 0), ("folha_seca_oval", 0.58, 0), ("folha_seca_enrolada", 0.50, 0), ("raminho_agulha", 0.55, 1),
    ("lasca_longa", 0.16, 0), ("tabua_quebrada", 0.26, 0), ("toco_tabua", 0.50, 0), ("farpas", 0.14, 0),
    ("graveto", 0.32, 0), ("graveto_bifurcado", 0.50, 0), ("casca", 0.60, 0), ("tabua_pintada", 0.28, 2),
    ("telha_aba", 0.70, 1), ("telha_tira", 0.45, 1), ("telha_caco", 0.85, 1), ("revestimento_ripa", 0.40, 2),
    ("revestimento_caco", 0.75, 2), ("isolante", 0.80, 0), ("papel", 0.80, 0), ("plastico", 0.70, 0),
    ("caco_vidro", 0.50, 0), ("cacos_vidro", 0.80, 0), ("torrao", 0.90, 0), ("torroes", 0.85, 0),
    ("palha", 0.30, 0), ("capim", 0.50, 0), ("cascalho", 1.00, 0), ("caco_alvenaria", 0.80, 1),
]


# ---- base: grade física, ruído, máscaras ---------------------------------------------------

class Canvas:
    """Uma célula em desenho: x em [-aspect/2, aspect/2], y em [-0,5, 0,5] (y para baixo)."""

    def __init__(self, aspect, seed):
        self.a = aspect
        self.rng = np.random.default_rng(seed)
        j, i = np.mgrid[0:N, 0:N]
        self.x = ((i + 0.5) / N - 0.5) * aspect
        self.y = (j + 0.5) / N - 0.5
        self.rgb = np.zeros((N, N, 3), np.float32)
        self.alpha = np.zeros((N, N), np.float32)

    def px(self, pts):
        """Pontos físicos -> pixels."""
        return [((x / self.a + 0.5) * N, (y + 0.5) * N) for x, y in pts]

    def poly(self, pts):
        img = Image.new("L", (N, N), 0)
        ImageDraw.Draw(img).polygon(self.px(pts), fill=255)
        return np.asarray(img, np.float32) / 255.0

    def lines(self, segs, width):
        """Segmentos ((x0, y0), (x1, y1), largura em fração da altura)."""
        img = Image.new("L", (N, N), 0)
        d = ImageDraw.Draw(img)
        for (p0, p1), w in zip(segs, width):
            a, b = self.px([p0, p1])
            d.line([a, b], fill=255, width=max(1, int(w * N)))
            r = w * N * 0.5
            for c in (a, b):
                d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=255)
        return np.asarray(img, np.float32) / 255.0

    def noise(self, freq, octaves=1, gain=0.5):
        """Ruído de valor (fbm) em coordenadas físicas, 0..1."""
        total = np.zeros((N, N), np.float32)
        amp, norm, f = 1.0, 0.0, freq
        for _ in range(octaves):
            m = int(np.ceil(f * max(self.a, 1.0))) + 3
            lat = self.rng.random((m, m)).astype(np.float32)
            gx = (self.x + self.a * 0.5) * f
            gy = (self.y + 0.5) * f
            x0 = np.floor(gx).astype(int)
            y0 = np.floor(gy).astype(int)
            fx = gx - x0
            fy = gy - y0
            fx = fx * fx * (3 - 2 * fx)
            fy = fy * fy * (3 - 2 * fy)
            v00 = lat[y0 % m, x0 % m]
            v10 = lat[y0 % m, (x0 + 1) % m]
            v01 = lat[(y0 + 1) % m, x0 % m]
            v11 = lat[(y0 + 1) % m, (x0 + 1) % m]
            total += amp * ((v00 * (1 - fx) + v10 * fx) * (1 - fy) + (v01 * (1 - fx) + v11 * fx) * fy)
            norm += amp
            amp *= gain
            f *= 2.0
        return total / norm

    def paint(self, mask, color):
        """Pinta `color` (rgb ou campo NxNx3) onde a máscara cobre."""
        m = mask[..., None]
        col = np.asarray(color, np.float32)
        if col.ndim == 1:
            col = np.broadcast_to(col, (N, N, 3))
        self.rgb = self.rgb * (1 - m) + col * m
        self.alpha = np.maximum(self.alpha, mask)


def blur(field, radius_frac):
    img = Image.fromarray(np.clip(field * 255, 0, 255).astype(np.uint8))
    img = img.filter(ImageFilter.GaussianBlur(radius_frac * N))
    return np.asarray(img, np.float32) / 255.0


def bevel(mask, radius_frac=0.03):
    """0 na borda, 1 no miolo: dá espessura aparente (borda escura, miolo cheio)."""
    b = blur(mask, radius_frac)
    return np.clip((b - 0.5) * 2.0, 0.0, 1.0)


def dome_light(mask, radius_frac, light=(-0.55, -0.6, 0.58)):
    """Sombreado de corpo redondo (torrão, pedra): altura = máscara borrada, luz de cima à esquerda."""
    h = blur(mask, radius_frac)
    gy, gx = np.gradient(h * N * radius_frac * 1.6)
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    l = np.asarray(light, np.float32)
    l /= np.linalg.norm(l)
    return np.clip(n @ l, 0.0, 1.0)


def jag(rng, n, amp):
    return (rng.random(n) - 0.5) * 2.0 * amp


def ragged_rect(cv, x0, x1, y0, y1, top=0.0, bottom=0.0, side=0.0, n=9):
    """Retângulo com as pontas rasgadas (amplitude `top`/`bottom`) e os lados irregulares."""
    rng = cv.rng
    pts = []
    xs = np.linspace(x0, x1, n)
    for k, x in enumerate(xs):                       # topo, da esquerda para a direita
        pts.append((x, y0 + abs(jag(rng, 1, top)[0]) * (1.0 if 0 < k < n - 1 else 0.3)))
    ys = np.linspace(y0, y1, n)[1:-1]
    for y in ys:                                     # lado direito
        pts.append((x1 + jag(rng, 1, side)[0], y))
    for k, x in enumerate(xs[::-1]):                 # base, da direita para a esquerda
        pts.append((x, y1 - abs(jag(rng, 1, bottom)[0]) * (1.0 if 0 < k < n - 1 else 0.3)))
    for y in ys[::-1]:                               # lado esquerdo
        pts.append((x0 + jag(rng, 1, side)[0], y))
    return pts


def blob(cv, cx, cy, rx, ry, rough, n=28, spin=0.0):
    rng = cv.rng
    t = np.linspace(0, 2 * np.pi, n, endpoint=False) + spin
    r = 1.0 + jag(rng, n, rough)
    r = (r + np.roll(r, 1) + np.roll(r, -1)) / 3.0
    return [(cx + np.cos(a) * rx * k, cy + np.sin(a) * ry * k) for a, k in zip(t, r)]


# ---- folhas ----------------------------------------------------------------------------------

def leaf_mask(cv, kind, bend=0.04, width=0.48, lobe_n=4.6):
    """Folha com a nervura central no eixo y (pecíolo embaixo). `width` = meia largura / aspect."""
    t = np.clip((0.44 - cv.y) / 0.9, 0.0, 1.0)        # 0 na base (y = +0,44, embaixo), 1 na ponta
    w = cv.a * width
    if kind == "oak":
        env = np.sin(np.pi * np.clip(t, 0, 1) ** 0.85) ** 0.7
        lobes = 0.42 + 0.58 * np.abs(np.sin(t * np.pi * lobe_n + 0.4)) ** 0.6
        half = w * env * lobes
    elif kind == "oval":
        half = w * np.sin(np.pi * t) ** 0.75 * (1.0 - 0.25 * t)
    else:                                             # lanceolada
        half = w * np.sin(np.pi * t ** 0.8) ** 1.1
    serr = 1.0 + 0.05 * np.sin(t * 90.0)              # serrilhado fino da borda
    mid = bend * np.sin(np.pi * t)                    # a nervura curva um pouco
    body = (np.abs(cv.x - mid) < half * serr) & (t > 0.0) & (t < 1.0)
    stem = (np.abs(cv.x - mid) < 0.012) & (cv.y > 0.38) & (cv.y < 0.49)
    return body.astype(np.float32), stem.astype(np.float32), t, mid, half


def leaf_shade(cv, t, mid, half, base, vein_gain=0.10):
    """Nervuras e volume da folha sobre a cor de base (rgb)."""
    dx = cv.x - mid
    rib = np.exp(-(dx / 0.010) ** 2)
    # nervuras laterais: sobem da central para a borda
    lat = np.abs(np.sin((t * 1.0 - np.abs(dx) / max(cv.a, 0.3) * 0.9) * np.pi * 7.0))
    lat = np.clip(1.0 - lat * 6.0, 0.0, 1.0) * (np.abs(dx) < half * 0.85)
    edge = np.clip(np.abs(dx) / np.maximum(half, 1e-3), 0.0, 1.0)
    tone = 1.0 + vein_gain * (rib * 1.2 + lat * 0.5) - 0.18 * edge ** 3
    tone *= 0.94 + 0.12 * cv.noise(18.0, 3)
    # um lado da nervura pega mais luz que o outro (a folha dobra na nervura)
    tone *= np.where(dx > 0, 1.03, 0.95)
    return np.asarray(base, np.float32) * tone[..., None]


def cell_leaf(cv, kind, base, dry=False, curl=False, lobe_n=4.6):
    body, stem, t, mid, half = leaf_mask(cv, kind, bend=cv.rng.uniform(-0.05, 0.05), lobe_n=lobe_n)
    if curl:
        # folha seca enrolada: as bordas viram para dentro (mais estreita e escura num lado)
        body = body * (np.abs(cv.x - mid) < half * 0.8)
    col = leaf_shade(cv, t, mid, half, base)
    if dry:
        spots = cv.noise(10.0, 3)
        col *= (0.8 + 0.35 * spots)[..., None]
        col = col * np.where((spots > 0.68)[..., None], np.asarray([0.6, 0.5, 0.4]), 1.0)
        rim = np.clip(np.abs(cv.x - mid) / np.maximum(half, 1e-3), 0, 1) ** 4
        col *= (1.0 - 0.35 * rim)[..., None]
    if curl:
        side = np.clip((cv.x - mid) / np.maximum(half, 1e-3), -1, 1)
        col *= (0.75 + 0.3 * (1 - side ** 2))[..., None]
    cv.paint(body, col)
    cv.paint(stem, np.asarray(base, np.float32) * 0.8)


def cell_needles(cv):
    """Raminho de junípero: haste e escamas/agulhas (cinza: a cor vem da copa)."""
    rng = cv.rng
    segs, widths = [], []
    stem_top, stem_bot = -0.47, 0.47
    segs.append(((0.0, stem_bot), (0.02, stem_top)))
    widths.append(0.018)
    for k in range(3):                                # dois raminhos laterais
        y0 = rng.uniform(-0.25, 0.25)
        side = -1 if k % 2 == 0 else 1
        end = (side * cv.a * 0.38, y0 - rng.uniform(0.2, 0.32))
        segs.append(((0.01, y0), end))
        widths.append(0.012)
    stems = cv.lines(segs, widths)
    needles, nw = [], []
    for (p0, p1), _ in zip(segs, widths):
        for s in np.linspace(0.05, 0.97, 22):
            px = p0[0] + (p1[0] - p0[0]) * s
            py = p0[1] + (p1[1] - p0[1]) * s
            for side in (-1, 1):
                ang = np.arctan2(p1[1] - p0[1], p1[0] - p0[0]) + side * rng.uniform(0.5, 0.9)
                ln = rng.uniform(0.05, 0.09)
                needles.append(((px, py), (px + np.cos(ang) * ln, py + np.sin(ang) * ln)))
                nw.append(0.007)
    nm = cv.lines(needles, nw)
    shade = (0.85 + 0.25 * cv.noise(30.0, 2))[..., None]
    cv.paint(nm, np.asarray([GRAY] * 3) * shade)
    cv.paint(stems, np.asarray([0.55, 0.5, 0.45]) * shade)


# ---- madeira ---------------------------------------------------------------------------------

WOOD = np.asarray([0.80, 0.66, 0.46])


def wood_color(cv, base=WOOD, rings=26.0):
    """Veio ao longo do eixo comprido (y): faixas em x deformadas por ruído lento."""
    warp = cv.noise(1.5, 2) * 0.6 + cv.noise(6.0, 1) * 0.08
    g = np.sin(2 * np.pi * (cv.x * rings * 2.2 + warp * 1.6))
    late = np.clip(g, 0.0, 1.0) ** 3                   # lenho tardio: linhas finas mais escuras
    fleck = cv.noise(40.0, 2)
    tone = 1.0 - 0.17 * late + 0.06 * (fleck - 0.5)
    tone *= 0.93 + 0.12 * cv.noise(4.0, 2)
    return base[None, None, :] * tone[..., None]


def splinter_poly(cv, width, length=0.96, n=14):
    """Lasca: fusiforme, com dentes nas duas pontas e lados serrilhados."""
    rng = cv.rng
    ys = np.linspace(-length / 2, length / 2, n)
    left, right = [], []
    for k, y in enumerate(ys):
        tt = k / (n - 1)
        w = width * (np.sin(np.pi * tt) ** 0.8) * (0.75 + 0.25 * rng.random())
        left.append((-w * 0.5 + jag(rng, 1, width * 0.04)[0], y))
        right.append((w * 0.5 + jag(rng, 1, width * 0.04)[0], y))
    return left + right[::-1]


def cell_splinter(cv):
    w = cv.a * 0.9
    m = cv.poly(splinter_poly(cv, w))
    col = wood_color(cv, WOOD * 1.03) * (0.8 + 0.25 * bevel(m, 0.01))[..., None]
    cv.paint(m, col)


def cell_splinters(cv):
    for k in range(3):
        sub = Canvas(cv.a, cv.rng.integers(1 << 30))
        w = cv.a * cv.rng.uniform(0.25, 0.38)
        pts = splinter_poly(sub, w, length=cv.rng.uniform(0.7, 0.95), n=10)
        dx = (k - 1) * cv.a * 0.3
        rot = cv.rng.uniform(-0.12, 0.12)
        pts = [(x * np.cos(rot) - y * np.sin(rot) * 0.15 + dx, y) for x, y in pts]
        m = cv.poly(pts)
        col = wood_color(cv, WOOD * cv.rng.uniform(0.92, 1.05)) * (0.82 + 0.22 * bevel(m, 0.008))[..., None]
        cv.paint(m, col)


def cell_plank(cv, painted=False):
    a = cv.a
    pts = ragged_rect(cv, -a * 0.46, a * 0.46, -0.48, 0.48, top=0.22, bottom=0.06, side=0.004, n=8)
    m = cv.poly(pts)
    col = wood_color(cv) * (0.78 + 0.28 * bevel(m, 0.012))[..., None]
    if painted:
        # face pintada (cinza: a cor vem da peça) com lascado da tinta e a ponta quebrada crua
        raw_end = np.clip((-0.2 - cv.y) / 0.08, 0.0, 1.0) * (cv.noise(6.0, 2) > 0.35)
        chips = (cv.noise(14.0, 3) > 0.7).astype(np.float32)
        brush = 0.93 + 0.1 * cv.noise(3.0, 1) + 0.04 * np.sin(cv.x / a * 40.0 + cv.noise(5.0) * 4)
        paint = np.asarray([GRAY] * 3)[None, None, :] * brush[..., None] * (0.82 + 0.22 * bevel(m, 0.012))[..., None]
        keep = np.clip(1.0 - np.maximum(raw_end, chips), 0, 1)[..., None]
        col = paint * keep + col * (1 - keep)
    cv.paint(m, col)
    if not painted:
        # furo de prego, ferrugem em volta
        hole = cv.poly(blob(cv, 0.0, 0.3, a * 0.05, 0.012, 0.2, n=10))
        cv.rgb = cv.rgb * (1 - hole[..., None] * 0.75)


def cell_board_chunk(cv):
    a = cv.a
    pts = ragged_rect(cv, -a * 0.45, a * 0.45, -0.46, 0.46, top=0.18, bottom=0.16, side=0.01, n=7)
    m = cv.poly(pts)
    col = wood_color(cv, WOOD * 0.96, rings=16.0) * (0.78 + 0.28 * bevel(m, 0.015))[..., None]
    cv.paint(m, col)
    for y in (-0.15, 0.2):
        hole = cv.poly(blob(cv, cv.rng.uniform(-a * 0.2, a * 0.2), y, a * 0.035, 0.018, 0.2, n=10))
        cv.rgb = cv.rgb * (1 - hole[..., None] * 0.7)
        rust = blur(hole, 0.02)
        cv.rgb = cv.rgb * (1 - rust[..., None] * np.asarray([0.2, 0.35, 0.5]))


BARK = np.asarray([0.36, 0.29, 0.22])


def cell_twig(cv, fork=False):
    rng = cv.rng
    segs, widths = [((0.0, 0.48), (cv.a * 0.05, -0.48))], [0.075]
    if fork:
        segs = [((0.0, 0.48), (0.0, 0.0)), ((0.0, 0.02), (-cv.a * 0.38, -0.46)), ((0.0, 0.02), (cv.a * 0.36, -0.42))]
        widths = [0.08, 0.06, 0.055]
    for _ in range(3):
        y0 = rng.uniform(-0.3, 0.35)
        side = rng.choice([-1, 1])
        segs.append(((0.0, y0), (side * cv.a * rng.uniform(0.3, 0.45), y0 - rng.uniform(0.1, 0.22))))
        widths.append(0.028)
    m = cv.lines(segs, widths)
    shade = 0.6 + 0.5 * bevel(m, 0.01)
    streak = 0.85 + 0.3 * cv.noise(30.0, 2)
    col = BARK[None, None, :] * (shade * streak)[..., None]
    # pontas quebradas mais claras (madeira à mostra)
    tip = np.clip(1.0 - np.hypot(cv.x, cv.y - 0.47) / 0.03, 0, 1)
    col = col * (1 - tip[..., None]) + WOOD * 0.9 * tip[..., None]
    cv.paint(m, col)


def cell_bark(cv):
    m = cv.poly(blob(cv, 0.0, 0.0, cv.a * 0.42, 0.46, 0.18, n=22))
    cracks = np.abs(np.sin(cv.x / cv.a * 22.0 + cv.noise(3.0, 2) * 5.0))
    tone = (0.55 + 0.5 * np.clip(cracks * 1.4 - 0.3, 0, 1)) * (0.7 + 0.4 * bevel(m, 0.03))
    col = BARK[None, None, :] * 0.9 * tone[..., None] * (0.9 + 0.2 * cv.noise(20.0, 2))[..., None]
    cv.paint(m, col)


# ---- telha, revestimento, isolante, papel, plástico ----------------------------------------

def granules(cv, base=GRAY, spread=0.16):
    """Grânulos minerais da telha asfáltica: pontos de brilho diferente."""
    g = cv.rng.random((N // 6 + 1, N // 6 + 1)).astype(np.float32)
    g = np.kron(g, np.ones((6, 6), np.float32))[:N, :N]
    g = 0.6 * g + 0.4 * cv.noise(70.0, 1)
    tone = 1.0 + spread * (g - 0.5) * 2.0
    tone *= 0.94 + 0.1 * cv.noise(6.0, 2)
    return np.asarray([base] * 3)[None, None, :] * tone[..., None]


def cell_shingle(cv, form):
    a = cv.a
    if form == "aba":
        pts = ragged_rect(cv, -a * 0.47, a * 0.47, -0.45, 0.47, top=0.12, bottom=0.01, side=0.01, n=9)
    elif form == "tira":
        pts = ragged_rect(cv, -a * 0.46, a * 0.46, -0.48, 0.48, top=0.05, bottom=0.12, side=0.008, n=10)
    else:
        pts = blob(cv, 0, 0, a * 0.5, 0.49, 0.35, n=7, spin=0.3)
    m = cv.poly(pts)
    if form == "tira":
        # rasgo entre duas abas
        slot = (np.abs(cv.x) < a * 0.04) & (cv.y > 0.05)
        m = m * (1 - slot)
    col = granules(cv) * (0.8 + 0.25 * bevel(m, 0.01))[..., None]
    # faixa de cima (fica embaixo da fiada seguinte): menos grânulo, mais escura, com a tira de selante
    top = np.clip((-0.12 - cv.y) / 0.04, 0, 1) if form != "caco" else 0.0
    col *= (1.0 - 0.18 * top)[..., None] if form != "caco" else 1.0
    if form != "caco":
        seal = np.exp(-((cv.y + 0.08) / 0.018) ** 2) * 0.25
        col *= (1.0 - seal)[..., None]
    cv.paint(m, col)


def cell_siding(cv, chunk=False):
    a = cv.a
    if chunk:
        pts = blob(cv, 0, 0, a * 0.5, 0.5, 0.4, n=6, spin=0.6)
    else:
        pts = ragged_rect(cv, -a * 0.46, a * 0.46, -0.48, 0.48, top=0.2, bottom=0.14, side=0.005, n=8)
    m = cv.poly(pts)
    lap = (cv.x / a + 0.5) * (2.0 if not chunk else 3.0)
    f = lap - np.floor(lap)
    band = 0.84 + 0.2 * f                              # cada ripa clareia de baixo para cima
    shadow = np.clip(1.0 - (1.0 - f) / 0.06, 0, 1)    # linha de sombra na sobreposição
    tone = band * (1.0 - 0.45 * (f > 0.94)) * (0.95 + 0.08 * cv.noise(4.0, 2))
    paint = np.asarray([GRAY] * 3)[None, None, :] * tone[..., None]
    raw = wood_color(cv, WOOD * 0.9, rings=14.0)
    # borda quebrada mostra a madeira; lascado da tinta
    rim = 1.0 - bevel(m, 0.02)
    chips = (cv.noise(12.0, 3) > 0.72).astype(np.float32)
    keep = np.clip(1.0 - np.maximum(rim * (cv.noise(8.0, 2) > 0.45), chips), 0, 1)[..., None]
    col = (paint * keep + raw * (1 - keep)) * (0.85 + 0.2 * bevel(m, 0.012))[..., None]
    if chunk:
        # canto arrancado mostra o compensado de trás (OSB: lascas cruzadas)
        osb = np.clip((cv.x / a + cv.y - 0.45) / 0.06, 0, 1)
        flakes = 0.8 + 0.35 * cv.noise(22.0, 2)
        col = col * (1 - osb[..., None]) + (WOOD * 0.85)[None, None, :] * flakes[..., None] * osb[..., None]
    cv.paint(m, col)


def cell_insulation(cv):
    base = blob(cv, 0, 0, cv.a * 0.42, 0.42, 0.25, n=26)
    m = cv.poly(base)
    fuzz = cv.noise(60.0, 2)
    m = np.clip(blur(m, 0.04) * 1.6 - 0.3 + (fuzz - 0.5) * 0.9, 0, 1)
    m = (m > 0.5).astype(np.float32)
    fibers = 0.85 + 0.25 * np.abs(np.sin(cv.x * 160.0 + cv.noise(4.0, 2) * 20.0)) * cv.noise(30.0, 1)
    tone = fibers * (0.72 + 0.35 * dome_light(m, 0.06))
    col = np.asarray([0.86, 0.7, 0.64])[None, None, :] * tone[..., None]
    cv.paint(m, col)


def facets(cv, n_lines=7):
    """Amassado: soma de dobras retas em direções sorteadas -> facetas com luz diferente."""
    s = np.zeros((N, N), np.float32)
    for _ in range(n_lines):
        ang = cv.rng.uniform(0, np.pi)
        off = cv.rng.uniform(-0.3, 0.3)
        d = cv.x * np.cos(ang) + cv.y * np.sin(ang) - off
        s += np.sign(d) * cv.rng.uniform(0.04, 0.09)
        s += np.exp(-(d / 0.006) ** 2) * 0.12      # vinco claro
    return s


def cell_paper(cv):
    m = cv.poly(ragged_rect(cv, -cv.a * 0.42, cv.a * 0.4, -0.44, 0.42, top=0.1, bottom=0.08, side=0.05, n=6))
    tone = 0.9 + facets(cv) + 0.04 * cv.noise(10.0, 2)
    col = np.asarray([0.88, 0.87, 0.82])[None, None, :] * tone[..., None]
    # linhas de texto impresso, apagadas
    rows = (np.abs(((cv.y + 0.4) / 0.045) % 1.0 - 0.5) < 0.12) & (np.abs(cv.x) < cv.a * 0.3) & (cv.y < 0.25)
    words = cv.noise(28.0, 1) > 0.35
    col *= (1.0 - 0.35 * (rows & words))[..., None]
    cv.paint(m, col * (0.85 + 0.15 * bevel(m, 0.01))[..., None])


def cell_plastic(cv):
    m = cv.poly(blob(cv, 0, 0, cv.a * 0.45, 0.45, 0.3, n=14, spin=1.0))
    tone = 0.9 + facets(cv, 9) * 0.7 + 0.05 * cv.noise(8.0, 2)
    col = np.asarray([0.55, 0.66, 0.78])[None, None, :] * tone[..., None]
    cv.paint(m, col)


# ---- vidro, terra, palha, cascalho, alvenaria ----------------------------------------------

def shard(cv, cx, cy, size, n=None):
    rng = cv.rng
    n = n or rng.integers(3, 5)
    t = np.sort(rng.uniform(0, 2 * np.pi, n))
    r = rng.uniform(0.55, 1.0, n)
    return [(cx + np.cos(a) * size * k * cv.a / max(cv.a, 0.5), cy + np.sin(a) * size * k) for a, k in zip(t, r)]


def paint_glass(cv, pts):
    m = cv.poly(pts)
    rim = 1.0 - bevel(m, 0.025)
    ang = cv.rng.uniform(0, np.pi)
    streak = np.exp(-(((cv.x * np.cos(ang) + cv.y * np.sin(ang)) - cv.rng.uniform(-0.1, 0.1)) / 0.03) ** 2)
    inner = np.asarray([0.58, 0.66, 0.68])
    col = inner[None, None, :] * (1.0 + 0.5 * rim + 0.6 * streak)[..., None]
    col = np.minimum(col + (rim > 0.6)[..., None] * 0.15, 1.0)
    cv.paint(m, col)


def cell_glass(cv, many=False):
    if many:
        for k in range(4):
            paint_glass(cv, shard(cv, cv.rng.uniform(-0.22, 0.22) * cv.a, cv.rng.uniform(-0.25, 0.25), cv.rng.uniform(0.2, 0.3)))
    else:
        rng = cv.rng
        pts = [(-cv.a * 0.4, 0.46), (cv.a * 0.42, 0.38), (cv.a * 0.05, -0.47), (-cv.a * 0.15, -0.1 + rng.uniform(-0.05, 0.05))]
        paint_glass(cv, pts)


SOIL = np.asarray([0.40, 0.30, 0.20])


def cell_clods(cv, count):
    rng = cv.rng
    for k in range(count):
        if count == 1:
            cx, cy, r = 0.0, 0.0, 0.42
        else:
            cx, cy, r = rng.uniform(-0.22, 0.22) * cv.a, rng.uniform(-0.25, 0.25), rng.uniform(0.15, 0.24)
        m = cv.poly(blob(cv, cx, cy, r * cv.a / max(cv.a, 0.5), r, 0.3, n=20))
        crumbs = cv.noise(45.0, 2)
        m = m * (crumbs > 0.25 * (1.0 - bevel(m, 0.04)))
        light = dome_light(m, 0.05)
        grains = (cv.noise(55.0, 1) > 0.72) * 0.25
        tone = (0.5 + 0.65 * light) * (0.9 + 0.2 * cv.noise(15.0, 2)) + grains
        col = SOIL[None, None, :] * rng.uniform(0.85, 1.1) * tone[..., None]
        cv.paint(m, col)


STRAW = np.asarray([0.80, 0.70, 0.42])


def cell_straw(cv, grass=False):
    rng = cv.rng
    segs, widths, cols = [], [], []
    for k in range(9 if not grass else 11):
        x0 = rng.uniform(-0.35, 0.35) * cv.a
        ang = rng.uniform(-0.22, 0.22) * (2.0 if grass else 1.0)
        ln = rng.uniform(0.6, 0.95)
        y0 = 0.47 if grass else rng.uniform(0.3, 0.47)
        segs.append(((x0, y0), (x0 + np.sin(ang) * ln * cv.a, y0 - np.cos(ang) * ln)))
        widths.append(rng.uniform(0.012, 0.022) if not grass else rng.uniform(0.014, 0.026))
        if grass:
            green = rng.random() < 0.65
            cols.append(np.asarray([0.42, 0.52, 0.2]) if green else np.asarray([0.66, 0.6, 0.34]))
        else:
            cols.append(STRAW * rng.uniform(0.85, 1.08))
    for seg, w, c in zip(segs, widths, cols):
        m = cv.lines([seg], [w])
        rib = 0.75 + 0.35 * bevel(m, 0.004)
        cv.paint(m, c[None, None, :] * (rib * (0.92 + 0.12 * cv.noise(25.0)))[..., None])
    if grass:
        root = cv.poly(blob(cv, 0, 0.4, cv.a * 0.3, 0.08, 0.3, n=14))
        cv.paint(root, SOIL[None, None, :] * (0.6 + 0.5 * dome_light(root, 0.03))[..., None])


def cell_gravel(cv):
    rng = cv.rng
    for k in range(7):
        cx, cy = rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.08, 0.16)
        m = cv.poly(blob(cv, cx, cy, r, r * rng.uniform(0.7, 1.0), 0.12, n=10, spin=rng.uniform(0, 3)))
        base = np.asarray([0.6, 0.57, 0.52]) * rng.uniform(0.75, 1.15) + rng.uniform(-0.04, 0.04, 3)
        tone = (0.45 + 0.7 * dome_light(m, 0.03)) * (0.92 + 0.16 * cv.noise(40.0))
        cv.paint(m, base[None, None, :] * tone[..., None])


def cell_masonry(cv):
    a = cv.a
    pts = blob(cv, 0, 0, a * 0.46, 0.46, 0.22, n=7, spin=0.4)
    m = cv.poly(pts)
    pores = (cv.noise(50.0, 1) > 0.78) * 0.2
    # uma face lisa (a do tijolo) e a quebrada mais áspera; um resto de argamassa clara (sem cor)
    face = (cv.x + cv.y * 0.6 > 0.05).astype(np.float32)
    tone = (0.85 + 0.15 * face) * (0.88 + 0.18 * cv.noise(18.0, 2)) - pores
    col = np.asarray([GRAY] * 3)[None, None, :] * tone[..., None] * (0.8 + 0.25 * bevel(m, 0.02))[..., None]
    cv.paint(m, col)


# ---- montagem --------------------------------------------------------------------------------

def draw(index, name, aspect):
    cv = Canvas(aspect, 1000 + index * 7919)
    green = [GRAY] * 3
    if name == "folha_lobada_a":
        cell_leaf(cv, "oak", green)
    elif name == "folha_lobada_b":
        cell_leaf(cv, "oak", green, lobe_n=3.6)
    elif name == "folha_oval":
        cell_leaf(cv, "oval", green)
    elif name == "folha_lanceolada":
        cell_leaf(cv, "lance", green)
    elif name == "folha_seca_lobada":
        cell_leaf(cv, "oak", [0.55, 0.36, 0.17], dry=True, lobe_n=5.4)
    elif name == "folha_seca_oval":
        cell_leaf(cv, "oval", [0.78, 0.6, 0.22], dry=True)
    elif name == "folha_seca_enrolada":
        cell_leaf(cv, "oval", [0.5, 0.34, 0.18], dry=True, curl=True)
    elif name == "raminho_agulha":
        cell_needles(cv)
    elif name == "lasca_longa":
        cell_splinter(cv)
    elif name == "tabua_quebrada":
        cell_plank(cv)
    elif name == "toco_tabua":
        cell_board_chunk(cv)
    elif name == "farpas":
        cell_splinters(cv)
    elif name == "graveto":
        cell_twig(cv)
    elif name == "graveto_bifurcado":
        cell_twig(cv, fork=True)
    elif name == "casca":
        cell_bark(cv)
    elif name == "tabua_pintada":
        cell_plank(cv, painted=True)
    elif name == "telha_aba":
        cell_shingle(cv, "aba")
    elif name == "telha_tira":
        cell_shingle(cv, "tira")
    elif name == "telha_caco":
        cell_shingle(cv, "caco")
    elif name == "revestimento_ripa":
        cell_siding(cv)
    elif name == "revestimento_caco":
        cell_siding(cv, chunk=True)
    elif name == "isolante":
        cell_insulation(cv)
    elif name == "papel":
        cell_paper(cv)
    elif name == "plastico":
        cell_plastic(cv)
    elif name == "caco_vidro":
        cell_glass(cv)
    elif name == "cacos_vidro":
        cell_glass(cv, many=True)
    elif name == "torrao":
        cell_clods(cv, 1)
    elif name == "torroes":
        cell_clods(cv, 4)
    elif name == "palha":
        cell_straw(cv)
    elif name == "capim":
        cell_straw(cv, grass=True)
    elif name == "cascalho":
        cell_gravel(cv)
    elif name == "caco_alvenaria":
        cell_masonry(cv)
    else:
        raise ValueError(name)
    return cv


def dilate_color(rgb, alpha, steps=6):
    """Estende a cor para fora do recorte (os mipmaps não puxam preto para a borda)."""
    w = (alpha > 0.02).astype(np.float32)
    acc = rgb * w[..., None]
    for _ in range(steps):
        num = blur3(acc)
        den = blur3(w)
        grow = (w < 0.5) & (den > 1e-3)
        acc = np.where(grow[..., None], num / np.maximum(den, 1e-3)[..., None], acc)
        w = np.where(grow, 1.0, w)
    return np.where((w > 0.5)[..., None], acc, np.mean(rgb[alpha > 0.5], axis=0) if np.any(alpha > 0.5) else 0.5)


def blur3(a):
    p = np.pad(a, [(1, 1), (1, 1)] + [(0, 0)] * (a.ndim - 2), mode="edge")
    return sum(p[1 + dy:1 + dy + a.shape[0], 1 + dx:1 + dx + a.shape[1]] for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0


def build():
    atlas = np.zeros((ROWS * CELL, COLS * CELL, 4), np.float32)
    for index, (name, aspect, _tint) in enumerate(CELLS):
        cv = draw(index, name, aspect)
        rgb = np.clip(cv.rgb, 0.0, 1.0)
        a = np.clip(cv.alpha, 0.0, 1.0)
        # redução 4× com a cor ponderada pela cobertura (sem halo escuro)
        img_c = Image.fromarray((rgb * a[..., None] * 255).astype(np.uint8)).resize((CELL, CELL), Image.BOX)
        img_a = Image.fromarray((a * 255).astype(np.uint8)).resize((CELL, CELL), Image.BOX)
        ca = np.asarray(img_a, np.float32) / 255.0
        cc = np.asarray(img_c, np.float32) / 255.0 / np.maximum(ca, 1e-3)[..., None]
        cc = dilate_color(np.clip(cc, 0, 1), ca)
        # borda dura o bastante para o recorte (alpha scissor a 0,5) e suave nos mipmaps
        r, c = divmod(index, COLS)
        atlas[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL, :3] = cc
        atlas[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL, 3] = ca
    return atlas


def preview(atlas):
    """Atlas ampliado 2×, sobre fundo neutro em xadrez, com o nome e o número de cada célula."""
    h, w = atlas.shape[:2]
    scale = 2
    yy, xx = np.mgrid[0:h, 0:w]
    check = np.where(((xx // 16) + (yy // 16)) % 2 == 0, 0.42, 0.36)[..., None]
    rgb = atlas[..., :3] * atlas[..., 3:] + check * (1 - atlas[..., 3:])
    src = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
    img = Image.new("RGB", (w * scale, h * scale), (92, 92, 92))
    # cada célula volta à proporção física (o atlas guarda o desenho esticado na largura)
    for index, (name, aspect, tint) in enumerate(CELLS):
        r, c = divmod(index, COLS)
        cell = src.crop((c * CELL, r * CELL, (c + 1) * CELL, (r + 1) * CELL))
        cw = max(8, int(CELL * scale * aspect))
        cell = cell.resize((cw, CELL * scale), Image.LANCZOS)
        img.paste(cell, (c * CELL * scale + (CELL * scale - cw) // 2, r * CELL * scale))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("arial.ttf", 15)
    except OSError:
        font = ImageFont.load_default()
    for index, (name, aspect, tint) in enumerate(CELLS):
        r, c = divmod(index, COLS)
        x, y = c * CELL * scale, r * CELL * scale
        d.rectangle([x, y, x + CELL * scale - 1, y + CELL * scale - 1], outline=(20, 20, 20))
        label = "%d %s%s" % (index, name, " *" if tint else "")
        d.text((x + 5, y + 4), label, fill=(255, 255, 255), font=font, stroke_width=2, stroke_fill=(0, 0, 0))
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    img.save(PREVIEW)
    print("prévia:", PREVIEW, img.size)


def main():
    atlas = build()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    print("atlas:", OUT, atlas.shape[1], "x", atlas.shape[0], "·", len(CELLS), "células")
    for index, (name, aspect, tint) in enumerate(CELLS):
        r, c = divmod(index, COLS)
        cov = atlas[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL, 3]
        print("  %2d %-20s aspect %.2f tinta %d cobertura %.0f%%" % (index, name, aspect, tint, 100.0 * np.mean(cov > 0.5)))
    if "--preview" in sys.argv:
        preview(atlas)


if __name__ == "__main__":
    main()
