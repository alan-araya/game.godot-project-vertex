class_name Fracture
extends RefCounted
## Destruição fina (fase 3): as regras de quebra, em funções puras que os testes sem GPU
## conferem, e as duas trocas de corpo (painel -> tábuas, árvore -> toco + copa).
## Fórmulas, limiares e fontes em docs/FISICA.md ("Destruição fina").
##
##  1. peça solta que bate com variação brusca de velocidade >= break_speed() vira tábuas;
##  2. árvore: parte no tronco se M_quebra < M_tomba (ForestGALES), senão desenraiza;
##  3. míssil de vento: detrito rápido tira resistência da peça presa em que bate;
##  4. (o vidro fica em Structure: é uma regra de vento, não de impacto).

# ---- 1. quebra por impacto -----------------------------------------------------------

## Madeira estrutural de conífera. MOR: faixa de 30 a 45 MPa em docs/pesquisa/02 (seção 5);
## densidade: a da tábua 2×4 em docs/pesquisa/03 (5.2). Módulo de elasticidade: ~10 GPa é
## o valor típico de tabela para pinho/abeto estrutural (de memória, não reconferido).
const WOOD_MOR := 40.0e6
const WOOD_E := 10.0e9
const WOOD_RHO := 500.0
## Fração da energia perdida no choque que vira flexão da peça (o resto vai para o giro,
## para o outro corpo e para o amassamento local). Estimativa.
const IMPACT_EFFICIENCY := 0.5
## Pedaços por painel e largura alvo de uma tábua (m). Estimativa visual.
const MIN_PARTS := 3
const MAX_PARTS := 6
const BOARD_WIDTH := 0.7
## espessura das paredes de um galpão que se desmancha em placas (m). Estimativa.
const SHELL_THICKNESS := 0.08


## Velocidade em que a energia cinética de uma viga iguala a energia elástica de flexão
## que ela guarda na ruptura (viga biapoiada com carga no meio: U = MOR²·V / (18·E)):
##   ½·rho·V·v² = MOR²·V/(18·E)  ->  v_c = MOR / (3·raiz(E·rho))
## Não depende do tamanho da peça. Para a madeira acima: 5,96 m/s.
static func critical_speed() -> float:
	return WOOD_MOR / (3.0 * sqrt(WOOD_E * WOOD_RHO))


## Variação brusca de velocidade (m/s) que quebra uma peça solta: v_c / raiz(eficiência).
## 8,4 m/s, o mesmo que cair deitada de 3,6 m.
static func break_speed() -> float:
	return critical_speed() / sqrt(IMPACT_EFFICIENCY)


## Quantos níveis de quebra a peça ainda tem: painel -> tábuas (1); galpão -> placas ->
## tábuas (2). Tábua não quebra de novo.
static func levels(kind: Piece.Kind) -> int:
	match kind:
		Piece.Kind.WALL, Piece.Kind.ROOF, Piece.Kind.GABLE, Piece.Kind.INNER, Piece.Kind.FENCE:
			return 1
		Piece.Kind.SHED:
			return 2
		_:
			return 0


## Impacto entre duas leituras da velocidade (m/s). Duas condições, e vale a menor:
##  - a velocidade mudou de fato (|v_agora - v_antes|);
##  - a força do vento e a gravidade não explicam a mudança (o que sobra da conta é o
##    impulso dos contatos por unidade de massa).
## A primeira tira a peça prensada pelo vento contra uma parede (força de contato grande
## e constante, velocidade parada); a segunda tira o voo livre em vento forte.
static func contact_dv(v_now: Vector3, v_before: Vector3, force: Vector3, mass: float, dt: float) -> float:
	return minf(contact_impulse(v_now, v_before, force, mass, dt).length(), (v_now - v_before).length())


## O impulso dos contatos por unidade de massa, como vetor (m/s): aponta para longe do
## que a peça tocou.
static func contact_impulse(v_now: Vector3, v_before: Vector3, force: Vector3, mass: float, dt: float) -> Vector3:
	var expected := (force / maxf(mass, 0.001) + Vector3(0.0, -SimConfig.GRAVITY, 0.0)) * dt
	return v_now - v_before - expected


static func breaks(dv: float) -> bool:
	return dv >= break_speed()


## Corta um painel em tábuas ao longo do eixo `axis` (0 = x, 2 = z), com larguras
## desiguais. Devolve [{pos, size, share}]: `share` é a fração da massa (soma 1).
static func plan_strips(size: Vector3, axis: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var length: float = size[axis]
	var n := clampi(roundi(length / BOARD_WIDTH), MIN_PARTS, MAX_PARTS)
	if length / n < 0.25:
		n = int(length / 0.25)
	if n < 2:
		return out
	var widths := PackedFloat32Array()
	var total := 0.0
	for i in n:
		var w := rng.randf_range(0.7, 1.3)
		widths.append(w)
		total += w
	var at := -length * 0.5
	for i in n:
		var w := widths[i] / total * length
		var part_size := size
		part_size[axis] = w
		var pos := Vector3.ZERO
		pos[axis] = at + w * 0.5
		out.append({"pos": pos, "size": part_size, "share": w / length})
		at += w
	return out


## Empena (triângulo de base size.x e altura size.y): tábuas em pé, cada uma com a
## altura do triângulo no seu meio. A massa vai na proporção da área de cada tábua.
static func plan_prism(size: Vector3, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var strips := plan_strips(size, 0, rng)
	var total := 0.0
	for part in strips:
		var x: float = part.pos.x
		var w: float = part.size.x
		var height := maxf(size.y * (1.0 - absf(x) / (size.x * 0.5)), 0.12)
		part.size = Vector3(w, height, size.z)
		part.pos = Vector3(x, -size.y * 0.5 + height * 0.5, 0.0)
		part.share = w * height
		total += w * height
	for part in strips:
		part.share = float(part.share) / total
	return strips


## Galpão (caixa oca): quatro paredes e a cobertura, massa na proporção da área.
static func plan_shell(size: Vector3) -> Array[Dictionary]:
	var t := SHELL_THICKNESS
	var wall_h := size.y - t
	var parts: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		parts.append({"pos": Vector3(0.0, -t * 0.5, side * (size.z - t) * 0.5), "size": Vector3(size.x, wall_h, t), "share": size.x * wall_h})
		parts.append({"pos": Vector3(side * (size.x - t) * 0.5, -t * 0.5, 0.0), "size": Vector3(t, wall_h, size.z - 2.0 * t), "share": (size.z - 2.0 * t) * wall_h})
	parts.append({"pos": Vector3(0.0, (size.y - t) * 0.5, 0.0), "size": Vector3(size.x, t, size.z), "share": size.x * size.z})
	var total := 0.0
	for part in parts:
		total += float(part.share)
	for part in parts:
		part.share = float(part.share) / total
	return parts


## Eixo local ao longo do qual a peça é cortada em tábuas (0 = x, 2 = z); -1 quando o
## plano não são tiras (o galpão, que se desmancha em paredes e cobertura).
static func split_axis(p: Piece) -> int:
	var size := p.extent if p.extent != Vector3.ZERO else p.half * 2.0
	if p.kind == Piece.Kind.SHED and p.breaks_left >= 2:
		return -1
	if p.prism:
		return 0
	# parede (a espessura é horizontal): tábuas em pé; telhado (espessura em y): corta o lado maior
	var axis := 0
	if size.y <= size.x and size.y <= size.z:
		axis = 0 if size.x >= size.z else 2
	elif size.x <= size.z:
		axis = 2
	return axis


## Plano de quebra de uma peça (vazio = não quebra).
static func plan(p: Piece, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var size := p.extent if p.extent != Vector3.ZERO else p.half * 2.0
	var axis := split_axis(p)
	if axis < 0:
		return plan_shell(size)
	if p.prism:
		return plan_prism(size, rng)
	return plan_strips(size, axis, rng)


## Reparte os enfeites da peça (janela, porta, peitoril, testeira, calha...) entre os
## pedaços, para não sumirem na quebra. O enfeite em caixa alinhada à peça é cortado nas
## mesmas linhas das tábuas: cada tábua leva a sua fatia, com o mesmo material e o padrão
## continuando (`piece_offset` e `piece_whole` dizem ao shader onde a fatia fica no enfeite
## inteiro). O que está inclinado (cobertura da entrada) ou num galpão (que não se corta
## em tiras) vai inteiro para o pedaço mais próximo. `axis` é o de split_axis().
static func split_decor(body: Node3D, skin: MeshInstance3D, parts: Array[Dictionary], pieces: Array[Piece], axis: int) -> int:
	var cube := Piece.unit_cube()
	var made := 0
	for child in body.get_children():
		var decor := child as MeshInstance3D
		if decor == null or decor == skin or not decor.visible:
			continue
		var t := decor.transform
		var b := t.basis
		var straight := decor.mesh == cube and absf(b.x.y) + absf(b.x.z) + absf(b.y.x) + absf(b.y.z) + absf(b.z.x) + absf(b.z.y) < 1.0e-4
		if axis < 0 or not straight:
			var best := 0
			var best_d := 1.0e18
			for k in parts.size():
				var d := (parts[k].pos as Vector3).distance_squared_to(t.origin)
				if d < best_d:
					best_d = d
					best = k
			body.remove_child(decor)
			decor.transform = Transform3D(b, t.origin - (parts[best].pos as Vector3))
			pieces[best].body.add_child(decor)
			made += 1
			continue
		var size := Vector3(absf(b.x.x), absf(b.y.y), absf(b.z.z))
		var lo := t.origin[axis] - size[axis] * 0.5
		var hi := t.origin[axis] + size[axis] * 0.5
		var seed_value: Variant = decor.get_instance_shader_parameter(&"piece_seed")
		var broken: Variant = decor.get_instance_shader_parameter(&"glass_broken")
		for k in parts.size():
			var part_pos: Vector3 = parts[k].pos
			var part_size: Vector3 = parts[k].size
			var a0 := maxf(lo, part_pos[axis] - part_size[axis] * 0.5)
			var a1 := minf(hi, part_pos[axis] + part_size[axis] * 0.5)
			if a1 - a0 < 0.01:
				continue
			var slice := MeshInstance3D.new()
			slice.mesh = cube
			slice.material_override = decor.material_override
			slice.cast_shadow = decor.cast_shadow
			var center := t.origin
			center[axis] = (a0 + a1) * 0.5
			var slice_size := size
			slice_size[axis] = a1 - a0
			slice.transform = Transform3D(Basis.from_scale(slice_size), center - part_pos)
			if seed_value != null:
				slice.set_instance_shader_parameter(&"piece_seed", seed_value)
			if broken != null:
				# janela: a fatia é de um painel solto, sem o cômodo atrás
				slice.set_instance_shader_parameter(&"glass_broken", broken)
				slice.set_instance_shader_parameter(&"detached", 1.0)
			slice.set_instance_shader_parameter(&"piece_offset", center - t.origin)
			slice.set_instance_shader_parameter(&"piece_whole", size * 0.5)
			pieces[k].body.add_child(slice)
			made += 1
	return made


## Troca a peça solta pelos seus pedaços: herdam posição, velocidade linear e angular,
## cor, material e o padrão do shader (mesma semente, deslocamento somado). O corpo
## antigo é liberado. Devolve os pedaços (vazio se a peça não quebra).
static func shatter(p: Piece, rng: RandomNumberGenerator) -> Array[Piece]:
	var out: Array[Piece] = []
	if p.breaks_left <= 0:
		return out
	var parts := plan(p, rng)
	if parts.is_empty():
		return out
	var body := p.body
	var parent := body.get_parent() as Node3D
	var xform := body.global_transform
	var velocity := body.linear_velocity
	var spin := body.angular_velocity
	var skin := p.skin
	var material: Material = skin.material_override if skin != null else null
	var seed_value: Variant = skin.get_instance_shader_parameter(&"piece_seed") if skin != null else null
	var offset: Variant = skin.get_instance_shader_parameter(&"piece_offset") if skin != null else null
	var slope: Variant = skin.get_instance_shader_parameter(&"slope_dir") if skin != null else null
	var opening: Variant = skin.get_instance_shader_parameter(&"wall_opening") if skin != null else null
	var shell := p.kind == Piece.Kind.SHED
	var axis := split_axis(p)
	for part in parts:
		var pos: Vector3 = part.pos
		var size: Vector3 = part.size
		var kind := Piece.Kind.WALL if shell else p.kind
		var piece := Piece.make_box(parent, xform * Transform3D(Basis.IDENTITY, pos), size, p.mass * float(part.share), material, kind, Piece.unit_cube())
		piece.set_fragment_layers()
		piece.breaks_left = p.breaks_left - 1
		piece.color = p.color
		piece.cn = p.cn
		piece.area = 4.0 * maxf(piece.half.x * piece.half.y, maxf(piece.half.y * piece.half.z, piece.half.z * piece.half.x))
		piece.peak_wind = p.peak_wind
		var arm := xform.basis * pos
		# cada pedaço leva a velocidade do ponto do painel onde estava, mais um empurrão
		# pequeno para fora (o estalo da quebra)
		var kick := arm.normalized() * rng.randf_range(0.3, 1.2) if arm.length_squared() > 1.0e-4 else Vector3.ZERO
		piece.body.linear_velocity = velocity + spin.cross(arm) + kick
		piece.body.angular_velocity = spin + Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
		piece.last_vel = piece.body.linear_velocity
		if seed_value != null:
			piece.skin.set_instance_shader_parameter(&"piece_seed", seed_value)
		piece.skin.set_instance_shader_parameter(&"piece_offset", (offset as Vector3 if offset != null else Vector3.ZERO) + pos)
		if slope != null:
			piece.skin.set_instance_shader_parameter(&"slope_dir", slope)
		if opening != null:
			# a janela ou a porta vista de dentro, em coordenadas da parede (não muda)
			piece.skin.set_instance_shader_parameter(&"wall_opening", opening)
		out.append(piece)
	split_decor(body, skin, parts, out, axis)
	body.queue_free()
	return out


# ---- 2. árvore: tronco × raiz --------------------------------------------------------

## ForestGALES / HWIND (docs/pesquisa/02, seção 5):
##   M_quebra = (pi/32)·f_nó·MOR·d³      M_tomba = C_reg·SW
## d = diâmetro à altura do peito (m), SW = massa do fuste (kg). Falha pelo menor.
const KNOT_FACTOR := 0.85
## MOR da madeira verde (Pa) por espécie: carvalho, álamo, conífera, arbusto. Faixas da
## pesquisa/02 (folhosas 45 a 70, coníferas 30 a 45 MPa); o álamo é folhosa de madeira
## fraca (~35 MPa, de memória).
const TREE_MOR: Array[float] = [55.0e6, 35.0e6, 38.0e6, 50.0e6]
## Esbeltez h/d da árvore isolada, por espécie. Estimativa: árvore de quintal é mais
## atarracada que a de povoamento (h/d de 80 a 100); o álamo é a mais esguia.
const TREE_SLENDERNESS: Array[float] = [40.0, 60.0, 52.0, 25.0]
## C_reg (N·m/kg): 110 a 180 na pesquisa/02 (marcado lá como não confirmado).
const C_REG_MIN := 110.0
const C_REG_MAX := 180.0
## Massa do fuste: madeira verde (~850 kg/m³) × fator de forma do tronco cônico (0,5).
## Estimativa.
const STEM_DENSITY := 850.0
const STEM_FORM := 0.5
## Altura do corte, em fração da altura da árvore (estimativa: o tronco parte baixo,
## onde o momento é maior).
const SNAP_HEIGHT_MIN := 0.12
const SNAP_HEIGHT_MAX := 0.2
## Galhos pequenos quebram a 26,8 m/s e os grandes a 33,1 m/s (escala EF, indicadores
## TH e TS, graus de dano 1 e 2: docs/pesquisa/02, 2.5).
const BRANCH_SMALL_WIND := 26.8
const BRANCH_LARGE_WIND := 33.1

## ---- folhas e galhos principais (árvores dos modelos prontos; ver docs/FISICA.md 6.7) ----
## A copa fica quase nua no grau de dano 5 das árvores ("descascadas, só tocos dos galhos
## maiores"): 63,9 m/s nas folhosas e 58,6 nas coníferas (escala EF, docs/pesquisa/02).
const LEAF_BARE_HARDWOOD := 63.9
const LEAF_BARE_SOFTWOOD := 58.6
## Fração máxima da copa que vai embora (raminhos presos aos galhos grossos ficam) e forma
## da curva entre 26,8 m/s e o vento de copa nua: estimativas.
const LEAF_LOSS_MAX := 0.95
const LEAF_LOSS_EXP := 0.8
## Sorteio por árvore do vento em que a desfolha começa (×0,92 a ×1,08): estimativa.
const LEAF_SCATTER := 0.08
## Fração do arrasto da copa que é folha; o resto é galho. Estimativa: decídua sem folha com
## metade do arrasto da copa cheia (a pesquisa/02 não traz número medido).
const LEAF_DRAG_SHARE := 0.5
## O último galho principal sai com 33,1 × LIMB_SPREAD m/s (53 m/s): todos se foram antes do
## grau de dano 5. Estimativa; o primeiro sai no grau de dano 2 (33,1 m/s).
const LIMB_SPREAD := 1.6
## partículas de folha por cartão que some (um cartão é um raminho com dezenas de folhas;
## a partícula é um punhado): estimativa visual
const LEAF_PARTICLES_PER_CARD := 1.6


## Fração da copa que já se foi com o vento de referência `speed` (0 = cheia).
static func leaf_loss(speed: float, v_bare: float, scatter: float = 1.0) -> float:
	var v0 := BRANCH_SMALL_WIND * scatter
	var t := clampf((speed - v0) / maxf(v_bare - v0, 1.0), 0.0, 1.0)
	return LEAF_LOSS_MAX * pow(t, LEAF_LOSS_EXP)


## Fator da área de arrasto da copa presa: a folhagem que já se foi (a dos cartões que
## sumiram e a dos galhos principais que saíram, `card_share_gone`) leva a parte de folha
## do arrasto; os galhos que ficam seguram o resto. Com LEAF_DRAG_SHARE = 0,5 a carga
## v²·fator ainda cresce com o vento até a copa nua (expoente ~1,4 entre 30 e 48 m/s, na
## faixa de 1 a 1,5 medida em árvores que se perfilam: estimativa, ver docs/FISICA.md 6.7).
static func crown_factor(loss: float, card_share_gone: float) -> float:
	var foliage_left := (1.0 - loss) * (1.0 - card_share_gone)
	return 1.0 - LEAF_DRAG_SHARE * (1.0 - foliage_left)


## Vento em que cada galho principal sai: estratificado entre 33,1 e 33,1 × LIMB_SPREAD
## (sobe com a ordem) e em ordem sorteada de galho. Devolve [[vento, índice do galho], ...].
static func limb_winds(count: int, rng: RandomNumberGenerator) -> Array:
	var order: Array[int] = []
	for i in count:
		order.append(i)
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	var out := []
	for k in count:
		var u := (k + rng.randf()) / maxf(count, 1)
		out.append([BRANCH_LARGE_WIND * lerpf(1.0, LIMB_SPREAD, u), order[k]])
	return out


## Massa do galho principal (kg): a fração de madeira dele no modelo (`wood_share`, do
## .json) aplicada à massa da árvore (a fórmula de massa do vilarejo não muda).
static func limb_mass(tree_mass: float, wood_share: float) -> float:
	return tree_mass * wood_share


## Área de arrasto da copa presa com o vento de referência `speed`: a perda de folhas e os
## galhos principais daquele vento já contam (o estado guardado em `t` só sobe), para a
## carga num vento que chega de repente ser a mesma de um que sobe devagar.
static func tree_area_at(t: Dictionary, speed: float) -> float:
	var loss := maxf(float(t.leaf_loss), leaf_loss(speed, float(t.v_bare), float(t.leaf_scatter)))
	var gone := float(t.card_gone)
	var winds: Array = t.limb_winds
	for k in range(int(t.next_limb), winds.size()):
		if speed >= float(winds[k][0]):
			gone += float(t.limbs[int(winds[k][1])].card_share)
	return float(t.area0) * crown_factor(loss, gone)


## Prepara o estado de folhas e galhos da árvore em `t` (o dicionário Piece.tree) e devolve
## o fator de área da copa no vento de falha `v_fail`. A resistência da árvore é calibrada
## com esse fator: os ventos de falha da escala EF foram observados em árvores que já
## perdiam folha e galho, e assim a árvore continua caindo no seu `v_fail` (a carga cresce
## com o vento mesmo com a copa raleando).
static func setup_tree_loss(t: Dictionary, species: int, variant: int, mass: float, v_fail: float, rng: RandomNumberGenerator) -> float:
	var limbs := TreeBuilder.limbs(species, variant)
	t.limbs = limbs
	t.limb_winds = limb_winds(limbs.size(), rng)
	t.next_limb = 0
	t.limbs_gone = 0
	t.card_gone = 0.0
	t.leaf_loss = 0.0
	t.leaf_carry = 0.0
	t.leaf_scatter = 1.0 + rng.randf_range(-LEAF_SCATTER, LEAF_SCATTER)
	t.v_bare = LEAF_BARE_SOFTWOOD if species == TreeBuilder.Species.CONIFER else LEAF_BARE_HARDWOOD
	t.cards = TreeBuilder.card_count(species, variant)
	t.mass0 = mass
	t.area0 = 1.0
	return tree_area_at(t, v_fail)


## Solta o galho principal `limb` (um item de TreeBuilder.limbs) da árvore presa `p`: o
## galho some da malha (bit em `limbs_gone`), a massa dele sai da árvore e, se `make_body`,
## nasce um corpo rígido com a malha só dele, no mesmo lugar. Devolve a peça (ou null).
static func break_limb(p: Piece, limb: Dictionary, make_body: bool) -> Piece:
	var t := p.tree
	var mesh: MeshInstance3D = t.mesh
	var id := int(limb.id)
	t.limbs_gone = int(t.limbs_gone) | (1 << (id - 1))
	mesh.set_instance_shader_parameter(&"limbs_gone", float(t.limbs_gone))
	t.card_gone = float(t.card_gone) + float(limb.card_share)
	var mass := limb_mass(float(t.mass0), float(limb.wood_share))
	p.mass = maxf(p.mass - mass, 1.0)
	p.body.mass = p.mass
	var lm := TreeBuilder.limb_mesh(t.species, t.variant, id)
	if not make_body or lm == null:
		return null
	var xf := mesh.global_transform
	var base: Vector3 = xf * (limb.base as Vector3)
	var span: Vector3 = xf.basis * ((limb.dir as Vector3) * float(limb.length))
	var length := maxf(span.length(), 0.5)
	var y := span / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	var body := RigidBody3D.new()
	body.name = "Galho"
	var skin := MeshInstance3D.new()
	skin.mesh = lm
	for s in mini(lm.get_surface_count(), 2):
		skin.set_surface_override_material(s, mesh.get_surface_override_material(s))
	for param in [&"bark_tint", &"leaf_tint", &"leaf_size", &"leaf_loss"]:
		skin.set_instance_shader_parameter(param, mesh.get_instance_shader_parameter(param))
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(skin)
	# caixa do galho com a folhagem dele: comprimento × ~22% de espessura (estimativa)
	var thick := clampf(length * 0.22, 0.3, 1.8)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(thick, length, thick)
	shape.shape = box
	body.add_child(shape)
	p.body.get_parent().add_child(body)
	# nasce dentro da esfera da copa da própria árvore: sem isto o galho fica pousado nela
	body.add_collision_exception_with(p.body)
	body.global_transform = Transform3D(Basis(x, y, z), base + span * 0.5)
	skin.global_transform = xf
	var piece := Piece.wrap(body, box.size * 0.5, mass, Piece.Kind.TREE)
	# copa porosa (C_d do HWIND sobre a silhueta) e sem sustentação de placa
	piece.cn = Aero.TREE_CD
	piece.lift_k = 0.0
	piece.color = p.color
	piece.skin = skin
	piece.area = length * thick
	return piece


static func snap_moment(dbh: float, mor: float) -> float:
	return PI / 32.0 * KNOT_FACTOR * mor * dbh * dbh * dbh


static func stem_mass(dbh: float, height: float) -> float:
	return STEM_DENSITY * STEM_FORM * PI * 0.25 * dbh * dbh * height


static func uproot_moment(stem: float, c_reg: float) -> float:
	return c_reg * stem


## Decide como a árvore falha. `slender` e `anchor` são sorteios 0..1 por árvore
## (esbeltez de 0,85 a 1,2 da espécie; C_reg de 110 a 180: solo e raiz).
static func tree_mode(species: int, height: float, slender: float, anchor: float) -> Dictionary:
	var ratio := TREE_SLENDERNESS[species] * lerpf(0.85, 1.2, slender)
	var dbh := height / ratio
	var c_reg := lerpf(C_REG_MIN, C_REG_MAX, anchor)
	var m_snap := snap_moment(dbh, TREE_MOR[species])
	var m_uproot := uproot_moment(stem_mass(dbh, height), c_reg)
	return {"dbh": dbh, "c_reg": c_reg, "m_snap": m_snap, "m_uproot": m_uproot, "snap": m_snap < m_uproot}


## Massa do toco (kg): o trecho do tronco abaixo do corte, com a mesma fórmula de massa
## do tronco que o vilarejo usa (cilindro de 420 kg/m³ com o raio da colisão).
static func stump_mass(trunk_r: float, cut: float) -> float:
	return 420.0 * trunk_r * trunk_r * PI * cut


static var _raw_wood: ShaderMaterial


## Madeira clara e crua do tronco rasgado (um material só, feito na primeira vez).
static func raw_wood_material() -> ShaderMaterial:
	if _raw_wood == null:
		_raw_wood = ShaderMaterial.new()
		_raw_wood.shader = load("res://shaders/spatial/paint.gdshader")
		_raw_wood.set_shader_parameter("base_color", Color(0.74, 0.6, 0.4))
		_raw_wood.set_shader_parameter("roughness", 0.9)
	return _raw_wood


static var _splinter: ArrayMesh


## Coroa de lascas de raio 1: a madeira rasgada onde o tronco partiu. Nove pontas de
## alturas desiguais em volta e o miolo fundo. Faces dos dois lados (o material corta
## as de trás). Feita uma vez; cada uso escala pelo raio do tronco.
static func splinter_mesh() -> ArrayMesh:
	if _splinter != null:
		return _splinter
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	var n := 9
	var base: Array[Vector3] = []
	var tips: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n
		var out := Vector3(cos(a), 0.0, sin(a))
		base.append(out * 1.02 + Vector3(0.0, -0.25, 0.0))
		# um lado do tronco rasga mais alto que o outro (a "dobradiça" da quebra)
		var height := rng.randf_range(0.25, 0.9) + 0.9 * maxf(cos(a - 0.8), 0.0)
		tips.append(out * rng.randf_range(0.62, 0.95) + Vector3(0.0, height, 0.0))
	var center := Vector3(0.0, 0.1, 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in n:
		var j := (i + 1) % n
		for tri: Array in [[base[i], tips[i], base[j]], [base[j], tips[i], tips[j]], [tips[i], center, tips[j]]]:
			for v: Vector3 in [tri[0], tri[1], tri[2], tri[2], tri[1], tri[0]]:
				st.add_vertex(v)
	st.generate_normals()
	_splinter = st.commit()
	return _splinter


## Parte a árvore: o toco fica no chão (corpo estático) e o corpo da peça passa a ser a
## copa com o resto do tronco. As duas partes desenham a mesma malha, cortada no shader
## da casca por um plano (`trunk_cut`). Chamar logo que a peça se solta, ainda no lugar.
static func snap_tree(p: Piece) -> void:
	var t := p.tree
	var body := p.body
	var mesh: MeshInstance3D = t.mesh
	var cut: float = t.cut
	var com: float = t.com
	var trunk_r: float = t.trunk_r
	var trunk_h: float = t.trunk_h
	var cut_nominal := cut / mesh.scale.y
	var axis: Dictionary = TreeBuilder.trunk_at(t.species, t.variant, cut_nominal)
	var radius: float = float(axis.radius) * mesh.scale.x
	# o ponto do eixo do tronco na altura do corte, no espaço do corpo
	var at: Vector3 = mesh.transform * Vector3(axis.center.x, cut_nominal, axis.center.z)
	var wood := raw_wood_material()

	# ---- toco ----
	var stump := StaticBody3D.new()
	stump.name = "Toco"
	stump.collision_layer = Piece.LAYER_GROUND
	stump.collision_mask = 0
	var stump_mesh := MeshInstance3D.new()
	stump_mesh.mesh = TreeBuilder.stump_mesh(t.species, t.variant)
	stump_mesh.set_surface_override_material(0, mesh.get_surface_override_material(0))
	stump_mesh.set_instance_shader_parameter(&"bark_tint", mesh.get_instance_shader_parameter(&"bark_tint"))
	stump_mesh.set_instance_shader_parameter(&"trunk_cut", Vector2(cut_nominal, -1.0))
	stump_mesh.transform = mesh.transform
	stump.add_child(stump_mesh)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(trunk_r * 1.6, cut, trunk_r * 1.6)
	shape.shape = box
	shape.position = Vector3(0.0, cut * 0.5 - com, 0.0)
	stump.add_child(shape)
	# a madeira rasgada do topo do toco: uma coroa de lascas clara
	var splinter := MeshInstance3D.new()
	splinter.mesh = splinter_mesh()
	splinter.material_override = wood
	splinter.transform = Transform3D(Basis(Vector3.UP, float(t.cut) * 7.0).scaled(Vector3(radius, radius, radius)), at)
	stump.add_child(splinter)
	body.get_parent().add_child(stump)
	stump.global_transform = body.global_transform

	# ---- copa com o resto do tronco ----
	mesh.set_instance_shader_parameter(&"trunk_cut", Vector2(cut_nominal, 1.0))
	# e a ponta rasgada do tronco que caiu: a mesma coroa, virada para baixo
	var cap := MeshInstance3D.new()
	cap.mesh = splinter_mesh()
	cap.material_override = wood
	cap.transform = Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3(radius, radius * 0.8, radius)), at + Vector3(0.0, radius * 0.1, 0.0))
	body.add_child(cap)
	var trunk_shape: CollisionShape3D = t.trunk_shape
	var rest := maxf(trunk_h - cut, 0.5)
	(trunk_shape.shape as BoxShape3D).size = Vector3(trunk_r * 1.6, rest, trunk_r * 1.6)
	trunk_shape.position = Vector3(0.0, cut + rest * 0.5 - com, 0.0)
	p.mass = maxf(p.mass - stump_mass(trunk_r, cut), 1.0)
	body.mass = p.mass


# ---- 3. míssil de vento --------------------------------------------------------------

## Míssil do ensaio de abrigo de tornado (FEMA P-361 / ICC 500: docs/pesquisa/03, 5.3):
## tábua 2×4 de 6,8 kg a 44,7 m/s = 6,8 kJ. Perfura parede comum de madeira.
const MISSILE_MASS := 6.8
const MISSILE_SPEED := 44.7
## Menor velocidade de míssil normalizada: 15,2 m/s (ensaio de envoltória do Código da
## Flórida, mesma tabela). Abaixo disso o detrito só empurra.
const MISSILE_MIN_SPEED := 15.2
## Variação de velocidade mínima no choque para contar como impacto (estimativa: tira
## os raspões e o ruído do contato).
const MISSILE_MIN_DV := 3.0
## Painel de parede nominal do vilarejo (2,7 × 2,8 m, falha a 60 m/s): a energia do
## míssil de ensaio é tomada como a que solta este painel inteiro. Estimativa: o ensaio
## mede perfuração, não a queda do painel.
const NOMINAL_WALL_AREA := 2.7 * 2.8
const NOMINAL_WALL_WIND := 60.0


static func missile_test_energy() -> float:
	return 0.5 * MISSILE_MASS * MISSILE_SPEED * MISSILE_SPEED


static func nominal_wall_strength() -> float:
	return Aero.q(NOMINAL_WALL_WIND) * NOMINAL_WALL_AREA * (Aero.C_WALL_FRONT + Aero.C_WALL_SUCTION + Aero.C_INT_CLOSED)


## Energia (J) que solta uma peça presa de resistência `strength` (N): a do míssil de
## ensaio, na proporção da resistência da peça para a do painel nominal. Equivale a um
## trabalho resistência × 0,28 m.
static func release_energy(strength: float) -> float:
	return missile_test_energy() * strength / nominal_wall_strength()


## Energia que o detrito entrega no choque: a da variação brusca de velocidade, nunca
## mais que a energia cinética com que ele chegou.
static func impact_energy(mass: float, dv: float, speed_before: float = 1.0e9) -> float:
	var v := minf(dv, speed_before)
	return 0.5 * mass * v * v


## O impulso (`push`, o vetor de contact_impulse) aponta para longe do alvo? `toward` vai
## do detrito ao ponto mais próximo do alvo. Tira o detrito que bateu no chão ao lado de
## uma cerca: o impulso é para cima e a cerca está de lado.
static func hits_target(push: Vector3, toward: Vector3) -> bool:
	var d := toward.length()
	if d < 0.05:
		return true
	return -push.normalized().dot(toward / d) > 0.5


## O detrito conta como míssil? Precisa vir rápido e perder velocidade de repente.
static func is_missile(speed_before: float, dv: float) -> bool:
	return speed_before >= MISSILE_MIN_SPEED and dv >= MISSILE_MIN_DV


## Fração da resistência que o impacto tira da peça presa (>= 1: solta na hora).
static func missile_damage(mass: float, dv: float, strength: float, speed_before: float = 1.0e9) -> float:
	return impact_energy(mass, dv, speed_before) / maxf(release_energy(strength), 1.0)


## Peças que o míssil danifica. Árvore e poste ficam de fora: são roliços e maciços,
## o detrito desvia (simplificação).
static func missile_target(kind: Piece.Kind) -> bool:
	return kind != Piece.Kind.TREE and kind != Piece.Kind.POLE and kind != Piece.Kind.CAR and kind != Piece.Kind.PROP
