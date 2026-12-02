class_name DebrisSprites
extends RefCounted
## Categorias dos detritos leves e as células do atlas (assets/textures/debris_atlas.png,
## gerado por tools/gen_debris_atlas.py). Três espelhos manuais desta tabela, que o teste
## (tools/run_tests.gd) confere um contra o outro:
##   - CELLS (nome, proporção, tinta)  ↔  CELLS em tools/gen_debris_atlas.py;
##   - CELLS (proporção, tamanhos)     ↔  CELL_SHAPE em shaders/particles/debris.gdshader;
##   - POOL                            ↔  POOL em shaders/particles/debris.gdshader;
##   - CELLS (tinta, efeitos)          ↔  CELL_LOOK em shaders/spatial/debris_draw.gdshader.
##
## O emissor (BurstParticles.emit) passa a categoria no alpha da cor do evento (code()); o
## shader de partícula sorteia uma das 8 entradas de POOL daquela categoria (sorteio fixo por
## partícula) e grava a célula escolhida no alpha da cor da partícula (cell_code()).

enum Cat { LEAF, NEEDLE, WOOD, TWIG, ROOF, WALL, INNER, PAINTED, GLASS, GROUND, MASONRY, PROP }
const CAT_COUNT := 12
const POOL_SIZE := 8
const COLS := 8
const ROWS := 4

## tinta: 0 a cor é a do sprite · 1 a cor da partícula pinta tudo · 2 só o que é cinza no sprite
## efeitos (soma): 1 translucidez de folha · 2 vidro (brilho forte) · 4 brilho de plástico
## [nome, proporção largura/comprimento, comprimento mínimo e máximo (m), tinta, efeitos]
const CELLS := [
	["folha_lobada_a", 0.62, 0.07, 0.12, 1, 1], ["folha_lobada_b", 0.60, 0.07, 0.12, 1, 1],
	["folha_oval", 0.58, 0.06, 0.11, 1, 1], ["folha_lanceolada", 0.36, 0.07, 0.12, 1, 1],
	["folha_seca_lobada", 0.62, 0.07, 0.12, 0, 1], ["folha_seca_oval", 0.58, 0.06, 0.11, 0, 1],
	["folha_seca_enrolada", 0.50, 0.05, 0.10, 0, 1], ["raminho_agulha", 0.55, 0.12, 0.25, 1, 1],
	["lasca_longa", 0.16, 0.20, 0.60, 0, 0], ["tabua_quebrada", 0.26, 0.30, 0.60, 0, 0],
	["toco_tabua", 0.50, 0.12, 0.30, 0, 0], ["farpas", 0.14, 0.10, 0.35, 0, 0],
	["graveto", 0.32, 0.15, 0.40, 0, 0], ["graveto_bifurcado", 0.50, 0.15, 0.35, 0, 0],
	["casca", 0.60, 0.05, 0.15, 0, 0], ["tabua_pintada", 0.28, 0.25, 0.60, 2, 0],
	["telha_aba", 0.70, 0.20, 0.33, 1, 0], ["telha_tira", 0.45, 0.25, 0.35, 1, 0],
	["telha_caco", 0.85, 0.15, 0.28, 1, 0], ["revestimento_ripa", 0.40, 0.20, 0.50, 2, 0],
	["revestimento_caco", 0.75, 0.15, 0.40, 2, 0], ["isolante", 0.80, 0.10, 0.40, 0, 0],
	["papel", 0.80, 0.10, 0.30, 0, 0], ["plastico", 0.70, 0.15, 0.40, 0, 4],
	["caco_vidro", 0.50, 0.05, 0.15, 0, 2], ["cacos_vidro", 0.80, 0.04, 0.12, 0, 2],
	["torrao", 0.90, 0.06, 0.16, 0, 0], ["torroes", 0.85, 0.08, 0.20, 0, 0],
	["palha", 0.30, 0.15, 0.40, 0, 0], ["capim", 0.50, 0.12, 0.30, 0, 1],
	["cascalho", 1.00, 0.08, 0.18, 0, 0], ["caco_alvenaria", 0.80, 0.06, 0.16, 1, 0],
]

## 8 células por categoria (repetir uma célula aumenta a chance dela)
const POOL := [
	[0, 1, 2, 3, 0, 2, 4, 5],          # LEAF: folha verde da copa, um quarto seca
	[7, 7, 7, 7, 7, 7, 12, 14],        # NEEDLE: raminho de agulha, às vezes graveto ou casca
	[8, 9, 10, 11, 8, 9, 11, 14],      # WOOD: madeira crua quebrada (galho, poste, miolo)
	[12, 13, 12, 13, 14, 14, 11, 8],   # TWIG: raminhos com casca
	[16, 17, 18, 16, 17, 18, 10, 9],   # ROOF: telha asfáltica e um pouco do deck de madeira
	[19, 20, 19, 20, 15, 21, 22, 11],  # WALL: revestimento pintado, isolante, papel
	[22, 21, 20, 22, 23, 10, 15, 8],   # INNER: papel, isolante, plástico, madeira
	[15, 15, 19, 20, 9, 8, 11, 15],    # PAINTED: tábua pintada (cerca, galpão)
	[24, 25, 24, 25, 24, 25, 24, 25],  # GLASS: cacos
	[26, 27, 30, 28, 29, 0, 4, 6],     # GROUND: poeira do chão (terra, cascalho, palha, folhas)
	[31, 31, 30, 26, 31, 27, 31, 30],  # MASONRY: chaminé
	[23, 22, 31, 10, 24, 23, 20, 11],  # PROP: carro, móvel, lixeira
]

## categorias cujas partículas (só as dos eventos) caem devagar como folha: tau 0,12 a 0,2 s
const LEAFY := [Cat.LEAF, Cat.NEEDLE]


## Alpha da cor do evento para a categoria.
static func code(cat: int) -> float:
	return (float(cat) + 0.5) / 16.0


static func decode(alpha: float) -> int:
	return clampi(int(alpha * 16.0), 0, CAT_COUNT - 1)


## Alpha da cor da partícula: a célula (0..31) e se ela cai como folha (mesma conta do shader).
static func cell_code(cell: int, leafy: bool) -> float:
	return (float(cell) + 0.5) / 64.0 + (0.5 if leafy else 0.0)


static func cell_of(alpha: float) -> int:
	return int(fposmod(alpha * 2.0, 1.0) * 32.0)


## Cor do evento: rgb da peça (o que tinge), alpha = categoria.
static func color(rgb: Color, cat: int) -> Color:
	return Color(rgb.r, rgb.g, rgb.b, code(cat))


## O que sai de cada tipo de peça quando ela se solta, quebra ou leva um míssil.
static func category_for_kind(kind: int) -> int:
	match kind:
		Piece.Kind.WALL, Piece.Kind.GABLE:
			return Cat.WALL
		Piece.Kind.ROOF:
			return Cat.ROOF
		Piece.Kind.CHIMNEY:
			return Cat.MASONRY
		Piece.Kind.INNER:
			return Cat.INNER
		Piece.Kind.TREE:
			return Cat.LEAF
		Piece.Kind.FENCE, Piece.Kind.SHED:
			return Cat.PAINTED
		Piece.Kind.POLE:
			return Cat.WOOD
		_:
			return Cat.PROP
