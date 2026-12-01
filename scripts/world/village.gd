class_name Village
extends Node3D
## Vilarejo procedural: duas ruas em cruz, casas de madeira em lotes, galpões, um
## trailer, árvores, cercas, postes, carros e objetos soltos. Tudo destrutível.
##
## Cada casa é uma Structure de peças construtivas (painéis de parede, águas do
## telhado, empenas, chaminé, parede interna) com ligações que rompem. O vento de
## falha de cada tipo vem dos Graus de Dano da Escala Fujita Melhorada para casa de
## 1 a 2 famílias (FR12): ver docs/pesquisa/02-escala-ef-e-dano.md.
##
## `detail`: 1 = paredes e águas inteiras · 2 = painéis de ~2,7 m (padrão)

## Vento de falha nominal por tipo de peça (m/s, rajada de 3 s).
const V_ROOF := 53.0      # FR12 DOD 6: grandes seções do telhado removidas (esperado 54,5)
const V_WALL := 60.0      # FR12 DOD 7: paredes externas caem (esperado 59)
const V_GABLE := 56.0
const V_INNER := 68.0     # FR12 DOD 8: só os cômodos internos de pé (esperado 68)
const V_CHIMNEY := 44.0   # FR12 DOD 4: chaminé e deck do telhado (esperado 43)
const V_SHED := 40.0      # galpão leve / casa móvel (tomba a 44, destruída a 57)
const V_FENCE := 34.0     # cerca de madeira (estimativa: 30 a 38)
const V_TREE := 43.0      # árvore: desenraiza a 39-42, tronco parte a 46-49
const V_POLE := 53.0      # poste de madeira (esperado 53)

## Massa por área (kg/m²): parede de estrutura leve de madeira com revestimento e
## telhado de compensado com telha asfáltica.
const WALL_DENSITY := 45.0
const ROOF_DENSITY := 28.0

const HOUSE_COLORS: Array[Color] = [
	Color(0.86, 0.84, 0.78), Color(0.74, 0.8, 0.84), Color(0.85, 0.78, 0.62), Color(0.62, 0.7, 0.62),
	Color(0.8, 0.62, 0.55), Color(0.7, 0.7, 0.72), Color(0.9, 0.88, 0.7), Color(0.6, 0.66, 0.76),
]
const ROOF_COLORS: Array[Color] = [
	Color(0.2, 0.2, 0.22), Color(0.33, 0.2, 0.16), Color(0.25, 0.27, 0.3), Color(0.3, 0.3, 0.26), Color(0.4, 0.24, 0.2),
]
const CAR_COLORS: Array[Color] = [
	Color(0.7, 0.1, 0.08), Color(0.12, 0.2, 0.5), Color(0.8, 0.8, 0.82), Color(0.1, 0.1, 0.11), Color(0.85, 0.7, 0.1), Color(0.2, 0.4, 0.25),
]

var manager: DebrisManager
var detail := 2
var seed_value := 7

var _rng := RandomNumberGenerator.new()
var _cube: BoxMesh
var _materials: Dictionary = {}
var _footprints: Array[Rect2] = []
var _tree_shader: Shader = preload("res://shaders/spatial/tree.gdshader")
var counts := {"casas": 0, "arvores": 0, "cercas": 0, "carros": 0, "postes": 0, "objetos": 0, "pecas": 0}


func build(p_manager: DebrisManager, p_detail: int, p_seed: int) -> void:
	manager = p_manager
	detail = clampi(p_detail, 1, 2)
	seed_value = p_seed
	_rng.seed = p_seed
	_cube = BoxMesh.new()
	_cube.size = Vector3.ONE
	_footprints.clear()
	for key: String in counts:
		counts[key] = 0

	# ---- lotes ao longo das duas ruas -------------------------------------
	var lots: Array[Dictionary] = []
	for side: float in [-1.0, 1.0]:
		for x: float in [-76.0, -50.0, -24.0, 24.0, 50.0, 76.0]:
			lots.append({"pos": Vector3(x, 0.0, side * 17.5), "yaw": 0.0 if side < 0.0 else PI})
		for z: float in [-72.0, -46.0, 46.0, 72.0]:
			lots.append({"pos": Vector3(side * 17.5, 0.0, z), "yaw": PI * 0.5 if side < 0.0 else -PI * 0.5})

	for lot in lots:
		var roll := _rng.randf()
		var pos: Vector3 = lot.pos + Vector3(_rng.randf_range(-1.5, 1.5), 0.0, _rng.randf_range(-1.0, 1.0))
		if roll < 0.74:
			_house(pos, lot.yaw)
		elif roll < 0.86:
			_shed(pos, lot.yaw, Vector3(_rng.randf_range(5.0, 7.0), _rng.randf_range(2.6, 3.4), _rng.randf_range(4.0, 5.5)))
		elif roll < 0.93:
			_trailer(pos, lot.yaw)
		# senão: lote vazio

	_poles()
	_cars()
	_trees()
	_props()

	print("Vilarejo: %d casas, %d árvores, %d trechos de cerca, %d carros, %d postes, %d objetos soltos · %d peças em %d estruturas (detalhe %d, semente %d)" % [
		counts.casas, counts.arvores, counts.cercas, counts.carros, counts.postes, counts.objetos, counts.pecas, manager.structures.size(), detail, seed_value])


## Refaz o vilarejo do zero (tecla R).
func rebuild() -> void:
	manager.clear()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	build(manager, detail, seed_value)


# ---- materiais ---------------------------------------------------------------

func _material(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), roughness, metallic]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_materials[key] = m
	return m


func _vary(v: float) -> float:
	return v * _rng.randf_range(0.9, 1.1)


func _box_piece(parent: Node3D, xform: Transform3D, size: Vector3, mass: float, color: Color, kind: Piece.Kind) -> Piece:
	var piece := Piece.make_box(parent, xform, size, mass, _material(color), kind, _cube)
	piece.color = color
	counts.pecas += 1
	return piece


## Enfeite sem física preso a uma peça (janela, porta, roda).
func _decor(body: Node3D, local: Transform3D, size: Vector3, color: Color, roughness: float = 0.5) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _cube
	mesh.material_override = _material(color, roughness)
	mesh.transform = local.scaled_local(size)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)


func _claim(center: Vector3, size: Vector2, yaw: float) -> void:
	var s := size
	if absf(sin(yaw)) > 0.7:
		s = Vector2(size.y, size.x)
	_footprints.append(Rect2(Vector2(center.x, center.z) - s * 0.5, s))


func _is_free(p: Vector2, margin: float) -> bool:
	if absf(p.x) < 5.5 + margin or absf(p.y) < 5.5 + margin:
		return absf(p.x) > 122.0 or absf(p.y) > 122.0
	for r in _footprints:
		if r.grow(margin).has_point(p):
			return false
	return true


# ---- casa ------------------------------------------------------------------------

static func _house_bond(a: Piece.Kind, b: Piece.Kind) -> float:
	var pair := [a, b]
	if Piece.Kind.CHIMNEY in pair:
		return 0.5
	if Piece.Kind.INNER in pair:
		return 0.25 if (Piece.Kind.WALL in pair) else (0.15 if a != b else 0.2)
	if a == Piece.Kind.WALL and b == Piece.Kind.WALL:
		return 0.15
	if a == Piece.Kind.ROOF and b == Piece.Kind.ROOF:
		return 0.2
	if Piece.Kind.GABLE in pair:
		return 0.5 if (Piece.Kind.WALL in pair) else 0.2
	return 0.3   # parede com telhado


## Casa de madeira de um andar com telhado de duas águas. `yaw` gira a frente para a rua.
func _house(pos: Vector3, yaw: float) -> void:
	var W := _rng.randf_range(9.0, 12.5)     # ao longo da rua (x local)
	var D := _rng.randf_range(7.0, 8.8)      # profundidade (z local)
	var H := 2.8
	var T := 0.2
	var pitch := deg_to_rad(_rng.randf_range(24.0, 32.0))
	var overhang := 0.45
	var quality := _rng.randf_range(0.9, 1.1)
	var wall_color: Color = HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()]
	var roof_color: Color = ROOF_COLORS[_rng.randi() % ROOF_COLORS.size()]
	var trim := Color(0.93, 0.93, 0.9)
	var base := Transform3D(Basis(Vector3.UP, yaw), pos)

	var root := Node3D.new()
	root.name = "Casa%d" % counts.casas
	add_child(root)
	var s := Structure.new()
	s.name = root.name
	s.center = pos + Vector3(0.0, H * 0.5, 0.0)
	_claim(pos, Vector2(W + 2.0, D + 2.0), yaw)

	# fundação: fica para sempre (é o que sobra num EF5: "laje varrida")
	var slab := StaticBody3D.new()
	slab.collision_layer = Piece.LAYER_GROUND
	slab.collision_mask = 0
	var slab_shape := CollisionShape3D.new()
	var slab_box := BoxShape3D.new()
	slab_box.size = Vector3(W + 0.3, 0.3, D + 0.3)
	slab_shape.shape = slab_box
	slab.add_child(slab_shape)
	var slab_mesh := MeshInstance3D.new()
	slab_mesh.mesh = _cube
	slab_mesh.scale = slab_box.size
	slab_mesh.material_override = _material(Color(0.5, 0.5, 0.48), 0.95)
	slab.add_child(slab_mesh)
	root.add_child(slab)
	slab.global_transform = base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 0.0))
	var floor_y := 0.3

	# ---- paredes: 4 lados em painéis ----
	var sides := [
		{"len": W, "center": Vector3(0.0, 0.0, D * 0.5 - T * 0.5), "yaw": 0.0, "front": true},
		{"len": W, "center": Vector3(0.0, 0.0, -D * 0.5 + T * 0.5), "yaw": PI, "front": false},
		{"len": D - 2.0 * T, "center": Vector3(W * 0.5 - T * 0.5, 0.0, 0.0), "yaw": PI * 0.5, "front": false},
		{"len": D - 2.0 * T, "center": Vector3(-W * 0.5 + T * 0.5, 0.0, 0.0), "yaw": -PI * 0.5, "front": false},
	]
	var door_panel := _rng.randi_range(0, 2)
	for side: Dictionary in sides:
		var length: float = side.len
		var n := 1 if detail == 1 else maxi(2, roundi(length / 2.7))
		var pw := length / n
		var side_xf := Transform3D(Basis(Vector3.UP, side.yaw), side.center)
		for i in n:
			var local := side_xf * Transform3D(Basis.IDENTITY, Vector3((i + 0.5) * pw - length * 0.5, floor_y + H * 0.5, 0.0))
			var size := Vector3(pw, H, T)
			var piece := _box_piece(root, base * local, size, pw * H * WALL_DENSITY, wall_color, Piece.Kind.WALL)
			piece.normal_local = Vector3(0, 0, 1)
			piece.area = pw * H
			piece.v_fail = _vary(V_WALL) * quality
			piece.ground_w = 0.5
			s.add(piece)
			# janela ou porta, do lado de fora do painel
			if side.front and i == mini(door_panel, n - 1):
				_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, -H * 0.5 + 1.05, T * 0.5 + 0.02)), Vector3(0.95, 2.1, 0.05), Color(0.32, 0.2, 0.14), 0.6)
			elif pw > 1.6:
				_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, T * 0.5 + 0.02)), Vector3(minf(1.3, pw * 0.5), 1.15, 0.05), Color(0.1, 0.13, 0.17), 0.15)
				_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, T * 0.5 + 0.01)), Vector3(minf(1.3, pw * 0.5) + 0.16, 1.31, 0.04), trim, 0.7)

	# ---- parede interna (o "cômodo interno" que sobra por último) ----
	var inner_len := D - 2.0 * T - 0.1
	var inner_n := 1 if detail == 1 else 2
	for i in inner_n:
		var pw := inner_len / inner_n
		var local := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(W * 0.12, floor_y + H * 0.5, (i + 0.5) * pw - inner_len * 0.5))
		var piece := _box_piece(root, base * local, Vector3(pw, H, 0.12), pw * H * 28.0, Color(0.88, 0.86, 0.8), Piece.Kind.INNER)
		piece.normal_local = Vector3(0, 0, 1)
		piece.area = pw * H
		piece.v_fail = _vary(V_INNER) * quality
		piece.ground_w = 0.6
		s.add(piece)

	# ---- empenas (triângulos nas duas pontas) ----
	var rise := tan(pitch) * D * 0.5
	for end: float in [-1.0, 1.0]:
		var body := RigidBody3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(D, rise, T)
		var mesh := MeshInstance3D.new()
		mesh.mesh = prism
		mesh.material_override = _material(wall_color)
		body.add_child(mesh)
		var shape := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		hull.points = PackedVector3Array([
			Vector3(-D * 0.5, -rise * 0.5, -T * 0.5), Vector3(D * 0.5, -rise * 0.5, -T * 0.5), Vector3(0.0, rise * 0.5, -T * 0.5),
			Vector3(-D * 0.5, -rise * 0.5, T * 0.5), Vector3(D * 0.5, -rise * 0.5, T * 0.5), Vector3(0.0, rise * 0.5, T * 0.5)])
		shape.shape = hull
		body.add_child(shape)
		root.add_child(body)
		body.global_transform = base * Transform3D(Basis(Vector3.UP, PI * 0.5 * end), Vector3(end * (W * 0.5 - T * 0.5), floor_y + H + rise * 0.5, 0.0))
		var piece := Piece.wrap(body, Vector3(D * 0.35, rise * 0.5, T * 0.5), D * rise * 0.5 * WALL_DENSITY, Piece.Kind.GABLE)
		piece.normal_local = Vector3(0, 0, 1)
		piece.area = D * rise * 0.5
		piece.v_fail = _vary(V_GABLE) * quality
		piece.color = wall_color
		counts.pecas += 1
		s.add(piece)

	# ---- telhado: duas águas em painéis ----
	var slope_len := (D * 0.5 + overhang) / cos(pitch)
	var roof_len := W + 2.0 * overhang
	var nx := 1 if detail == 1 else maxi(2, roundi(roof_len / 3.0))
	var ns := 1 if detail == 1 else 2
	var RT := 0.14
	for side: float in [-1.0, 1.0]:
		# água que desce para +z (side = 1) ou -z (side = -1)
		var tilt := Basis(Vector3.RIGHT, side * pitch)
		for ix in nx:
			for js in ns:
				var pw := roof_len / nx
				var ps := slope_len / ns
				# distância da cumeeira ao centro do painel, medida ao longo da água
				var along := (js + 0.5) * ps
				var local_pos := Vector3(
					(ix + 0.5) * pw - roof_len * 0.5,
					floor_y + H + rise - sin(pitch) * along + RT * 0.5,
					side * cos(pitch) * along)
				var size := Vector3(pw, RT, ps)
				var piece := _box_piece(root, base * Transform3D(tilt, local_pos), size, pw * ps * ROOF_DENSITY, roof_color.lerp(Color(0.5, 0.5, 0.5), _rng.randf() * 0.08), Piece.Kind.ROOF)
				piece.normal_local = Vector3(0, 1, 0)
				piece.area = pw * ps
				piece.v_fail = _vary(V_ROOF) * quality
				s.add(piece)

	# ---- chaminé ----
	if _rng.randf() < 0.6:
		var cx := _rng.randf_range(-W * 0.3, W * 0.3)
		var ch := rise + 1.3
		var piece := _box_piece(root, base * Transform3D(Basis.IDENTITY, Vector3(cx, floor_y + H + ch * 0.5 + 0.3, D * 0.18)), Vector3(0.8, ch, 0.8), 0.64 * ch * 900.0, Color(0.5, 0.26, 0.2), Piece.Kind.CHIMNEY)
		piece.normal_local = Vector3(1, 0, 0)
		piece.area = 0.8 * ch
		piece.v_fail = _vary(V_CHIMNEY)
		s.add(piece)

	s.bond_touching(0.12, _house_bond)

	# vento de referência: quatro pontos a 6 m das paredes, na altura do beiral
	for offset: Vector3 in [Vector3(W * 0.5 + 6.0, H, 0.0), Vector3(-W * 0.5 - 6.0, H, 0.0), Vector3(0.0, H, D * 0.5 + 6.0), Vector3(0.0, H, -D * 0.5 - 6.0)]:
		s.ref_points.append(base * offset)

	# caixa no mapa de obstáculos (alinhada ao mundo: os lotes giram de 90 em 90 graus)
	var ext := Vector3(W, 0.0, D) if absf(sin(yaw)) < 0.7 else Vector3(D, 0.0, W)
	s.solid_box = AABB(pos - Vector3(ext.x * 0.5, 0.0, ext.z * 0.5), Vector3(ext.x, floor_y + H + rise * 0.6, ext.z))
	s.solid_height_roofless = floor_y + H
	manager.add_structure(s)
	counts.casas += 1

	_furniture(root, base, W, D, floor_y)
	if _rng.randf() < 0.7:
		_fence_yard(base, W, D)
	if _rng.randf() < 0.55:
		_car(base * Transform3D(Basis(Vector3.UP, PI * 0.5 + _rng.randf_range(-0.1, 0.1)), Vector3(W * 0.5 + 2.6, 0.0, D * 0.5 + 1.0)))


## Móveis: caixas soltas dentro da casa. Só voam depois que as paredes se vão.
func _furniture(root: Node3D, base: Transform3D, W: float, D: float, floor_y: float) -> void:
	for i in _rng.randi_range(3, 6):
		var size := Vector3(_rng.randf_range(0.6, 2.0), _rng.randf_range(0.5, 1.6), _rng.randf_range(0.5, 1.0))
		var at := Vector3(_rng.randf_range(-W * 0.4, W * 0.4), floor_y + size.y * 0.5 + 0.02, _rng.randf_range(-D * 0.38, D * 0.38))
		var color := Color.from_hsv(_rng.randf_range(0.02, 0.12), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.3, 0.7))
		var piece := _box_piece(root, base * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), size, size.x * size.y * size.z * 90.0, color, Piece.Kind.PROP)
		piece.cn = 1.1
		piece.body.sleeping = true
		manager.add_free(piece)
		counts.objetos += 1


# ---- galpão e trailer ---------------------------------------------------------------

## Galpão leve: uma peça só. É o caso "MVP": descola inteiro e sai voando.
func _shed(pos: Vector3, yaw: float, size: Vector3) -> void:
	var s := Structure.new()
	s.name = "Galpao"
	var color := Color(0.5, 0.2, 0.15) if _rng.randf() < 0.5 else Color(0.55, 0.57, 0.6)
	var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, size.y * 0.5, 0.0)), size, (size.x * size.y + size.y * size.z) * 2.0 * 22.0 + size.x * size.z * 20.0, color, Piece.Kind.SHED)
	piece.normal_local = Vector3(0, 0, 1)
	piece.area = maxf(size.x, size.z) * size.y
	piece.v_fail = _vary(V_SHED)
	piece.ground_w = 1.0
	_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5 + 0.06, 0.0)), Vector3(size.x + 0.4, 0.12, size.z + 0.4), Color(0.3, 0.3, 0.32), 0.6)
	_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, -size.y * 0.5 + 1.1, size.z * 0.5 + 0.02)), Vector3(1.8, 2.2, 0.05), Color(0.2, 0.16, 0.12), 0.7)
	s.add(piece)
	s.center = pos + Vector3(0.0, size.y * 0.5, 0.0)
	var r := maxf(size.x, size.z) * 0.5 + 5.0
	for a in 4:
		s.ref_points.append(pos + Vector3(cos(a * PI * 0.5) * r, size.y, sin(a * PI * 0.5) * r))
	var ext := Vector3(size.x, 0.0, size.z) if absf(sin(yaw)) < 0.7 else Vector3(size.z, 0.0, size.x)
	s.solid_box = AABB(pos - Vector3(ext.x * 0.5, 0.0, ext.z * 0.5), Vector3(ext.x, size.y, ext.z))
	_claim(pos, Vector2(size.x + 2.0, size.z + 2.0), yaw)
	manager.add_structure(s)


func _trailer(pos: Vector3, yaw: float) -> void:
	_shed(pos, yaw, Vector3(11.0, 2.9, 3.6))


# ---- cercas ----------------------------------------------------------------------------

## Cerca de madeira no fundo e nas laterais do quintal, em trechos de 2 m.
func _fence_yard(base: Transform3D, W: float, D: float) -> void:
	var back := -D * 0.5 - _rng.randf_range(7.0, 10.0)
	var half_w := W * 0.5 + 2.5
	var color := Color(0.8, 0.78, 0.72) if _rng.randf() < 0.5 else Color(0.45, 0.32, 0.2)
	_fence_line(base * Vector3(-half_w, 0.0, back), base * Vector3(half_w, 0.0, back), color)
	_fence_line(base * Vector3(-half_w, 0.0, back), base * Vector3(-half_w, 0.0, -D * 0.5), color)
	_fence_line(base * Vector3(half_w, 0.0, back), base * Vector3(half_w, 0.0, -D * 0.5), color)


func _fence_line(from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	var n := maxi(1, roundi(length / 2.0))
	var dir := (to - from) / length
	var yaw := atan2(-dir.z, dir.x)
	var s := Structure.new()
	s.name = "Cerca"
	s.center = (from + to) * 0.5 + Vector3(0.0, 0.6, 0.0)
	var seg := length / n
	for i in n:
		var at := from + dir * ((i + 0.5) * seg) + Vector3(0.0, 0.62, 0.0)
		var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, yaw), at), Vector3(seg - 0.04, 1.2, 0.06), seg * 1.2 * 14.0, color, Piece.Kind.FENCE)
		piece.normal_local = Vector3(0, 0, 1)
		piece.area = seg * 1.2
		piece.v_fail = _vary(V_FENCE)
		piece.ground_w = 0.7
		var index := s.add(piece)
		if i > 0:
			s.bond(index - 1, index, 0.15)
		s.ref_points.append(at + Vector3(0.0, 0.5, 0.0))
	manager.add_structure(s)
	counts.cercas += n


# ---- postes -----------------------------------------------------------------------------

func _poles() -> void:
	for x: float in [-105.0, -78.0, -52.0, -26.0, 26.0, 52.0, 78.0, 105.0]:
		_pole(Vector3(x, 0.0, 6.2))
	for z: float in [-100.0, -60.0, 60.0, 100.0]:
		_pole(Vector3(-6.2, 0.0, z))


func _pole(pos: Vector3) -> void:
	var h := 9.0
	var body := RigidBody3D.new()
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.11
	cyl.bottom_radius = 0.15
	cyl.height = h
	cyl.radial_segments = 8
	mesh.mesh = cyl
	mesh.material_override = _material(Color(0.3, 0.22, 0.15), 0.9)
	body.add_child(mesh)
	_decor(body, Transform3D(Basis.IDENTITY, Vector3(0.0, h * 0.5 - 0.6, 0.0)), Vector3(2.2, 0.12, 0.12), Color(0.28, 0.2, 0.14), 0.9)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.28, h, 0.28)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos + Vector3(0.0, h * 0.5, 0.0)
	var piece := Piece.wrap(body, Vector3(0.14, h * 0.5, 0.14), 420.0, Piece.Kind.POLE)
	piece.normal_local = Vector3(1, 0, 0)
	piece.area = 0.28 * h + 0.5
	piece.v_fail = _vary(V_POLE)
	piece.ground_w = 1.0
	piece.color = Color(0.3, 0.22, 0.15)
	counts.pecas += 1
	var s := Structure.new()
	s.name = "Poste"
	s.center = pos + Vector3(0.0, h * 0.5, 0.0)
	s.add(piece)
	s.ref_points.append(pos + Vector3(0.0, h * 0.75, 0.0))
	manager.add_structure(s)
	counts.postes += 1


# ---- carros ------------------------------------------------------------------------------

func _cars() -> void:
	for i in 7:
		var along_x := _rng.randf() < 0.6
		var t := _rng.randf_range(-100.0, 100.0)
		if absf(t) < 9.0:
			t += 18.0 * signf(t + 0.01)
		var lane := 1.8 * (1.0 if _rng.randf() < 0.5 else -1.0)
		var pos := Vector3(t, 0.0, lane) if along_x else Vector3(lane, 0.0, t)
		_car(Transform3D(Basis(Vector3.UP, (0.0 if along_x else PI * 0.5) + _rng.randf_range(-0.05, 0.05)), pos))


## Carro: corpo solto de 1500 kg. Não tem ligação nenhuma: quem o segura é o atrito.
## Em túnel de vento um sedã tomba com ~52 m/s e desliza antes disso (Schmidlin et al.).
func _car(xform: Transform3D) -> void:
	var L := 4.4
	var Wd := 1.8
	var Hb := 0.75
	var body := RigidBody3D.new()
	var color: Color = CAR_COLORS[_rng.randi() % CAR_COLORS.size()]
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(L, 1.25, Wd)
	shape.shape = box
	body.add_child(shape)
	_decor(body, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.1, 0.0)), Vector3(L, Hb, Wd), color, 0.3)
	_decor(body, Transform3D(Basis.IDENTITY, Vector3(-0.2, 0.52, 0.0)), Vector3(L * 0.5, 0.55, Wd * 0.9), color.darkened(0.15), 0.3)
	_decor(body, Transform3D(Basis.IDENTITY, Vector3(-0.2, 0.54, 0.0)), Vector3(L * 0.5 + 0.04, 0.4, Wd * 0.92), Color(0.07, 0.09, 0.11), 0.1)
	for wx: float in [-1.35, 1.35]:
		for wz: float in [-0.85, 0.85]:
			_decor(body, Transform3D(Basis.IDENTITY, Vector3(wx, -0.42, wz)), Vector3(0.66, 0.66, 0.24), Color(0.05, 0.05, 0.05), 0.9)
	for child in body.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(body)
	body.global_transform = xform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.78, 0.0))
	var piece := Piece.wrap(body, Vector3(L * 0.5, 0.62, Wd * 0.5), 1500.0, Piece.Kind.CAR)
	piece.cn = 0.9
	piece.color = color
	body.sleeping = true
	manager.add_free(piece)
	counts.carros += 1
	counts.pecas += 1


# ---- árvores -------------------------------------------------------------------------------

func _trees() -> void:
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 600:
		tries += 1
		var p := Vector2(_rng.randf_range(-118.0, 118.0), _rng.randf_range(-118.0, 118.0))
		if not _is_free(p, 2.5):
			continue
		_footprints.append(Rect2(p - Vector2(1.5, 1.5), Vector2(3.0, 3.0)))
		_tree(Vector3(p.x, 0.0, p.y))
		placed += 1


## Árvore: tronco + copa num corpo só, presa ao chão pela raiz. A copa balança no
## shader lendo o vento da simulação; quando a carga passa do limite, desenraiza.
func _tree(pos: Vector3) -> void:
	var h := _rng.randf_range(7.0, 13.0)
	var crown_r := h * _rng.randf_range(0.26, 0.34)
	var trunk_h := h - crown_r * 1.3
	var trunk_r := 0.16 + h * 0.018
	# origem do corpo no centro de massa (40% da altura)
	var com := h * 0.4
	var body := RigidBody3D.new()

	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = trunk_r * 0.6
	cyl.bottom_radius = trunk_r
	cyl.height = trunk_h
	cyl.radial_segments = 8
	trunk.mesh = cyl
	trunk.material_override = _material(Color(0.24, 0.17, 0.11), 0.95)
	trunk.position = Vector3(0.0, trunk_h * 0.5 - com, 0.0)
	body.add_child(trunk)

	var leaf := Color.from_hsv(_rng.randf_range(0.22, 0.32), _rng.randf_range(0.5, 0.7), _rng.randf_range(0.22, 0.4))
	var crown_mat := ShaderMaterial.new()
	crown_mat.shader = _tree_shader
	crown_mat.set_shader_parameter("leaf_color", leaf)
	crown_mat.set_shader_parameter("tree_height", h)
	crown_mat.set_shader_parameter("base_offset", com)
	for k in 3:
		var blob := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var r := crown_r * (1.0 if k == 0 else _rng.randf_range(0.6, 0.8))
		sphere.radius = r
		sphere.height = r * 1.7
		sphere.radial_segments = 12
		sphere.rings = 6
		blob.mesh = sphere
		blob.material_override = crown_mat
		var off := Vector3.ZERO if k == 0 else Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.5, 0.4), _rng.randf_range(-1.0, 1.0)) * crown_r * 0.7
		blob.position = Vector3(0.0, h - crown_r - com, 0.0) + off
		body.add_child(blob)

	var trunk_shape := CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Vector3(trunk_r * 1.6, trunk_h, trunk_r * 1.6)
	trunk_shape.shape = tb
	trunk_shape.position = trunk.position
	body.add_child(trunk_shape)
	var crown_shape := CollisionShape3D.new()
	var cs := SphereShape3D.new()
	cs.radius = crown_r * 0.8
	crown_shape.shape = cs
	crown_shape.position = Vector3(0.0, h - crown_r - com, 0.0)
	body.add_child(crown_shape)

	add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), pos + Vector3(0.0, com, 0.0))

	var mass := 420.0 * trunk_r * trunk_r * PI * h + 30.0 * crown_r * crown_r * crown_r
	var piece := Piece.wrap(body, Vector3(crown_r * 0.8, h * 0.5, crown_r * 0.8), mass, Piece.Kind.TREE)
	# copa porosa e que se alinha com o vento: arrasto bem menor que o de uma placa
	piece.cn = 0.4
	piece.normal_local = Vector3(1, 0, 0)
	piece.area = PI * crown_r * crown_r
	piece.v_fail = _vary(V_TREE) * _rng.randf_range(0.9, 1.15)
	piece.ground_w = 1.0
	piece.color = leaf
	counts.pecas += 1
	var s := Structure.new()
	s.name = "Arvore"
	s.center = pos + Vector3(0.0, h * 0.7, 0.0)
	s.add(piece)
	s.ref_points.append(pos + Vector3(0.0, h - crown_r, 0.0))
	manager.add_structure(s)
	counts.arvores += 1


# ---- objetos soltos ---------------------------------------------------------------------------

func _props() -> void:
	var placed := 0
	var tries := 0
	while placed < 40 and tries < 400:
		tries += 1
		var p := Vector2(_rng.randf_range(-100.0, 100.0), _rng.randf_range(-100.0, 100.0))
		if not _is_free(p, 0.8):
			continue
		var roll := _rng.randf()
		var size: Vector3
		var density: float
		var color: Color
		if roll < 0.35:      # lixeira
			size = Vector3(0.6, 1.05, 0.6)
			density = 40.0
			color = Color(0.1, 0.3, 0.14) if _rng.randf() < 0.5 else Color(0.12, 0.14, 0.3)
		elif roll < 0.6:     # fardo de feno
			size = Vector3(1.4, 0.9, 0.9)
			density = 130.0
			color = Color(0.72, 0.6, 0.3)
		elif roll < 0.8:     # caixote
			size = Vector3.ONE * _rng.randf_range(0.6, 1.1)
			density = 110.0
			color = Color(0.5, 0.36, 0.2)
		else:                # mesa de jardim / tábua
			size = Vector3(1.8, 0.08, 0.9)
			density = 450.0
			color = Color(0.6, 0.5, 0.36)
		var at := Vector3(p.x, size.y * 0.5 + 0.02, p.y)
		var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), size, size.x * size.y * size.z * density, color, Piece.Kind.PROP)
		piece.body.sleeping = true
		manager.add_free(piece)
		counts.objetos += 1
		placed += 1
