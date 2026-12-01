class_name Aero
extends RefCounted
## Cargas de vento. Fórmulas e fontes em docs/FISICA.md ("Cargas de vento").
##
## Peça presa: pressão dinâmica × área × coeficiente, como numa norma de vento
## (ASCE 7): p = q · (GCp - GCpi), q = ½·rho·V².
## Peça solta: força normal em cada par de faces da caixa, F = ½·rho·Cn·A·|v_n|·v_n,
## que dá arrasto num corpo compacto e sustentação numa placa inclinada.

const RHO := SimConfig.RHO_AIR

## Sucção média no telhado de duas águas (GCp de campo do ASCE 7-10 é -0,9; as
## bordas chegam a -1,7: 1,0 é a média ponderada usada para a água inteira).
const C_ROOF := 1.0
## Parede a barlavento (+0,8) mais a sucção de sotavento (-0,5).
const C_WALL_FRONT := 0.8
const C_WALL_SUCTION := 0.5
## Pressão interna: casa fechada e casa com abertura (ASCE 7: ±0,18 e ±0,55).
const C_INT_CLOSED := 0.18
const C_INT_BREACHED := 0.55
## Fração da queda de pressão do núcleo que vira carga: a casa vaza, então só uma
## parte do déficit fica presa do lado de dentro (estimativa; ver docs/pesquisa/03).
const K_VENT := 0.2


## Árvore solta (a desenraizada, ou a copa da que partiu no tronco). Arrasto de copa do
## HWIND / ForestGALES (docs/pesquisa/02, seção 5, e pesquisa/03, tabela de formas):
## C_d = 0,29 sobre a área da copa, e a copa se perfila com o vento: acima de 20 m/s a
## área exposta cai para 40% da de repouso (fator de perfilamento do HWIND, Peltola et al.
## 1999: de memória, não reconferido; a pesquisa/02 anota "até ~20%"). A copa é porosa:
## não sustenta a diferença de pressão que levanta uma placa do chão.
const TREE_CD := 0.29
const TREE_STREAMLINE := 0.4


## Coeficiente de força normal da caixa aerodinâmica da árvore solta (meias-dimensões
## `half` = 0,8·r_copa × h/2 × 0,8·r_copa, como em Village._tree): o valor que faz o
## arrasto de lado da caixa valer C_d × perfilamento × área da copa (pi·r²). Na fase 1 a
## árvore solta era a caixa cheia com C_n = 0,4: seis vezes mais arrasto, e a sustentação
## de placa sobre toda a área em planta (decolava deitada com menos de 45 m/s).
static func free_tree_cn(half: Vector3) -> float:
	var crown_r := half.x / 0.8
	return TREE_CD * TREE_STREAMLINE * PI * crown_r * crown_r / (4.0 * half.x * half.y)


static func q(speed: float) -> float:
	return 0.5 * RHO * speed * speed


## Coeficiente de carga de uma peça presa. `facing` = |normal · direção do vento| (0..1).
static func attached_coefficient(kind: Piece.Kind, facing: float, breached: bool) -> float:
	var c_int := C_INT_BREACHED if breached else C_INT_CLOSED
	match kind:
		Piece.Kind.ROOF:
			return C_ROOF + c_int
		Piece.Kind.WALL, Piece.Kind.GABLE, Piece.Kind.INNER:
			return C_WALL_FRONT * facing + C_WALL_SUCTION + c_int
		Piece.Kind.TREE, Piece.Kind.POLE, Piece.Kind.CHIMNEY:
			return 1.0
		_:
			return 1.1 * facing + 0.15


## Carga (N) numa peça presa. `pdef` = déficit de pressão do núcleo (Pa).
static func attached_load(piece: Piece, speed: float, facing: float, breached: bool, pdef: float, normal_y: float) -> float:
	var load := q(speed) * piece.area * piece.cn / 1.2 * attached_coefficient(piece.kind, facing, breached)
	if piece.kind == Piece.Kind.ROOF:
		# o déficit de pressão puxa o telhado para cima; o peso segura
		load += K_VENT * pdef * piece.area - piece.mass * SimConfig.GRAVITY * normal_y
	elif piece.kind == Piece.Kind.WALL or piece.kind == Piece.Kind.GABLE:
		load += K_VENT * pdef * piece.area * 0.5
	return maxf(load, 0.0)


## Resistência (N) que faz a peça falhar exatamente em `v_fail`, com vento de frente,
## casa fechada e sem déficit de pressão: é a calibração pela escala EF.
static func strength_for(piece: Piece, normal_y: float) -> float:
	return maxf(attached_load(piece, piece.v_fail, 1.0, false, 0.0, normal_y), 1.0)


## Número de Tachikawa: força aerodinâmica / peso. Perto de 1 o objeto começa a voar.
static func tachikawa(speed: float, area: float, mass: float) -> float:
	return RHO * speed * speed * area / (2.0 * mass * SimConfig.GRAVITY)


## Velocidade terminal de queda (m/s) de um corpo de massa m, área A e arrasto Cd.
static func terminal_speed(mass: float, area: float, cd: float) -> float:
	return sqrt(2.0 * mass * SimConfig.GRAVITY / (RHO * area * cd))


## Vento que faz deslizar um objeto apoiado no chão (atrito mu, área frontal A_f,
## sustentação C_L sobre a área em planta A_p).
static func sliding_speed(mass: float, mu: float, cd: float, a_front: float, cl: float, a_plan: float) -> float:
	return sqrt(2.0 * mu * mass * SimConfig.GRAVITY / (RHO * (cd * a_front + mu * cl * a_plan)))
