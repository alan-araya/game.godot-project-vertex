class_name Structure
extends RefCounted
## Um conjunto de peças presas umas às outras e ao chão (casa, cerca, árvore, poste).
##
## Modelo de falha (grafo de suporte, no espírito do NVIDIA Blast):
##  - cada peça tem ligações com peso para as vizinhas e, se for o caso, para o chão;
##  - a resistência da peça vale `strength` × (peso das ligações que restam / peso total);
##  - a carga do vento sai de Aero.attached_load com o vento de referência da estrutura;
##  - carga > resistência: a peça se solta e as vizinhas perdem a ligação com ela
##    (ficam mais fracas: falha progressiva);
##  - peça que perdeu todo caminho até o chão cai junto.
##
## Fase 3: o vidro das janelas estilhaça antes de qualquer peça cair (a casa passa a
## contar como aberta) e o impacto de detrito tira resistência da peça (`hit`).

var id := 0
var name := ""
var pieces: Array[Piece] = []
## pontos em volta da estrutura onde o vento livre é amostrado
var ref_points := PackedVector3Array()
var center := Vector3.ZERO
## caixa que a estrutura ocupa no mapa de obstáculos enquanto está de pé (pode ser vazia)
var solid_box := AABB()
var solid_height_roofless := 0.0
## alguma parede ou telhado já se foi: o vento entra e a pressão interna sobe
var breached := false
var attached_count := 0
## vento de falha mais baixo entre as peças presas (para pular a avaliação com vento fraco)
var weakest := 1.0e9
var done := false
## vento de referência da última avaliação (m/s) e um ponto do telhado para soltar telhas
var last_speed := 0.0
var last_wind := Vector3.ZERO

## caixa do mundo que envolve todas as peças (para achar o alvo de um detrito)
var bounds := AABB()
## menor vento que estilhaça um vidro ainda inteiro (1e9 = não há mais vidro)
var glass_min := 1.0e9
## peças cujo vidro acabou de quebrar: o DebrisManager esvazia e solta os cacos
var shattered: Array[Piece] = []
var is_tree := false

var _roof_total := 0
var _wall_total := 0


func add(piece: Piece) -> int:
	piece.structure = self
	piece.index = pieces.size()
	pieces.append(piece)
	return piece.index


func bond(a: int, b: int, weight: float) -> void:
	pieces[a].bonds.append(b)
	pieces[a].bond_w.append(weight)
	pieces[b].bonds.append(a)
	pieces[b].bond_w.append(weight)


## Liga automaticamente as peças que se tocam (caixas do mundo infladas em `margin`).
## `weight_of` recebe os dois tipos e devolve o peso da ligação (0 = não liga).
func bond_touching(margin: float, weight_of: Callable) -> void:
	var boxes: Array[AABB] = []
	for p in pieces:
		boxes.append(_world_box(p).grow(margin))
	for i in pieces.size():
		for j in range(i + 1, pieces.size()):
			if boxes[i].intersects(boxes[j]):
				var w: float = weight_of.call(pieces[i].kind, pieces[j].kind)
				if w > 0.0:
					bond(i, j, w)


static func _world_box(p: Piece) -> AABB:
	var b := p.body.global_basis
	var e := Vector3(
		absf(b.x.x) * p.half.x + absf(b.y.x) * p.half.y + absf(b.z.x) * p.half.z,
		absf(b.x.y) * p.half.x + absf(b.y.y) * p.half.y + absf(b.z.y) * p.half.z,
		absf(b.x.z) * p.half.x + absf(b.y.z) * p.half.y + absf(b.z.z) * p.half.z)
	return AABB(p.body.global_position - e, e * 2.0)


## Fecha a montagem: prende as peças e calibra a resistência de cada uma.
func finalize() -> void:
	attached_count = 0
	weakest = 1.0e9
	is_tree = pieces.size() == 1 and pieces[0].kind == Piece.Kind.TREE
	for p in pieces:
		p.breaks_left = Fracture.levels(p.kind)
		var box := _world_box(p)
		bounds = box if p.index == 0 else bounds.merge(box)
		if p.glass_v > 0.0 and not p.glass_broken:
			glass_min = minf(glass_min, p.glass_v)
		p.total_w = p.ground_w
		for w in p.bond_w:
			p.total_w += w
		p.remaining_w = p.total_w
		var normal_y := (p.body.global_basis * p.normal_local).y
		p.strength = Aero.strength_for(p, normal_y)
		p.attach()
		attached_count += 1
		weakest = minf(weakest, p.v_fail)
		if p.kind == Piece.Kind.ROOF:
			_roof_total += 1
		elif p.kind == Piece.Kind.WALL:
			_wall_total += 1


## Avalia a carga do vento em todas as peças presas. Devolve as que se soltaram.
func evaluate(probe: WindProbe) -> Array[Piece]:
	var released: Array[Piece] = []
	if done:
		return released

	# vento de referência: o mais forte entre os pontos em volta (vento livre, fora
	# da esteira da própria casa)
	var wind := Vector3.ZERO
	var best := -1.0
	for point in ref_points:
		var w := probe.wind_at(point)
		var s := w.length_squared()
		if s > best:
			best = s
			wind = w
	var speed := wind.length()
	last_speed = speed
	last_wind = wind
	if speed >= glass_min:
		_glass_by_wind(speed)
	if speed < weakest * 0.55:
		return released
	var dir := wind / maxf(speed, 0.001)
	var pdef := probe.pressure_deficit(center)
	var roofless := _roof_total > 0 and _count(Piece.Kind.ROOF) * 2 < _roof_total

	for p in pieces:
		if not p.attached:
			continue
		p.peak_wind = maxf(p.peak_wind, speed)
		# copa que rala: a área da árvore é a que sobra com este vento (Fracture.tree_area_at)
		if p.kind == Piece.Kind.TREE and p.tree.has("area0"):
			p.area = Fracture.tree_area_at(p.tree, speed)
		var normal := p.body.global_basis * p.normal_local
		var facing := absf(normal.dot(dir))
		var load := Aero.attached_load(p, speed, facing, breached, pdef, normal.y)
		var capacity := p.strength * (p.remaining_w / maxf(p.total_w, 1.0e-6)) * p.health
		# sem o telhado as paredes perdem o travamento do topo
		if roofless and p.kind == Piece.Kind.WALL:
			capacity *= 0.85
		if load > capacity:
			_detach(p, released)

	if not released.is_empty():
		_drop_unsupported(released)
		_refresh()
	return released


## Vidro: cada janela tem o seu vento de quebra (FR12, grau de dano 3). Com um vidro
## quebrado a casa conta como aberta: a pressão interna sobe de 0,18 para 0,55.
func _glass_by_wind(speed: float) -> void:
	glass_min = 1.0e9
	for p in pieces:
		if p.glass_v <= 0.0 or p.glass_broken or not p.attached:
			continue
		if speed >= p.glass_v:
			break_glass(p)
		else:
			glass_min = minf(glass_min, p.glass_v)


## Estilhaça o vidro de uma peça (pelo vento ou por um detrito). Devolve se quebrou agora.
func break_glass(p: Piece) -> bool:
	if p.glass_v <= 0.0 or p.glass_broken:
		return false
	p.glass_broken = true
	for window in p.windows:
		if is_instance_valid(window):
			window.set_instance_shader_parameter(&"glass_broken", 1.0)
	if p.attached:
		breached = true
	shattered.append(p)
	return true


## Impacto de detrito numa peça presa: tira `damage` (fração) da resistência; se não
## sobra nada, a peça se solta na hora (e leva quem ficou sem apoio). Devolve as soltas.
func hit(p: Piece, damage: float) -> Array[Piece]:
	var released: Array[Piece] = []
	if not p.attached or damage <= 0.0:
		return released
	p.health = maxf(0.0, p.health - damage)
	if p.health <= 0.0:
		_detach(p, released)
		_drop_unsupported(released)
	_refresh()
	return released


func _count(kind: Piece.Kind) -> int:
	var n := 0
	for p in pieces:
		if p.attached and p.kind == kind:
			n += 1
	return n


func _detach(p: Piece, released: Array[Piece]) -> void:
	p.release()
	released.append(p)
	for k in p.bonds.size():
		var other := pieces[p.bonds[k]]
		other.remaining_w = maxf(0.0, other.remaining_w - p.bond_w[k])


## Solta tudo que não tem mais caminho de ligações até uma peça presa ao chão.
func _drop_unsupported(released: Array[Piece]) -> void:
	var supported := PackedByteArray()
	supported.resize(pieces.size())
	supported.fill(0)
	var stack: Array[int] = []
	for p in pieces:
		if p.attached and p.ground_w > 0.0:
			supported[p.index] = 1
			stack.append(p.index)
	while not stack.is_empty():
		var i: int = stack.pop_back()
		for j in pieces[i].bonds:
			if supported[j] == 0 and pieces[j].attached:
				supported[j] = 1
				stack.append(j)
	for p in pieces:
		if p.attached and supported[p.index] == 0:
			_detach(p, released)


func _refresh() -> void:
	attached_count = 0
	weakest = 1.0e9
	for p in pieces:
		if p.attached:
			attached_count += 1
			# peça danificada por detrito falha com menos vento: carga vai com o quadrado dele
			weakest = minf(weakest, p.v_fail * sqrt(p.health))
		elif p.kind == Piece.Kind.WALL or p.kind == Piece.Kind.ROOF or p.kind == Piece.Kind.GABLE or p.kind == Piece.Kind.SHED:
			breached = true
	done = attached_count == 0


## Caixas sólidas para o mapa de obstáculos do vento, conforme o que ainda está de pé.
func obstacle_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	if solid_box.size.x <= 0.0 or _wall_total == 0:
		if solid_box.size.x > 0.0 and attached_count > 0:
			out.append(solid_box)
		return out
	var walls := _count(Piece.Kind.WALL)
	if walls * 2 < _wall_total:
		return out
	var box := solid_box
	if _roof_total > 0 and _count(Piece.Kind.ROOF) * 2 < _roof_total:
		box.size.y = solid_height_roofless
	out.append(box)
	return out


## Fração das peças que já se soltaram (0 = intacta, 1 = destruída).
func damage() -> float:
	if pieces.is_empty():
		return 0.0
	return 1.0 - float(attached_count) / float(pieces.size())
