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
const V_GLASS := 43.0     # FR12 DOD 3: vidros de portas e janelas quebrados (esperado 42,9; 35,3 a 51,0)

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
const TRIM_COLORS: Array[Color] = [
	Color(0.9, 0.9, 0.86), Color(0.9, 0.9, 0.86), Color(0.86, 0.82, 0.72), Color(0.3, 0.3, 0.31),
]
const DOOR_COLORS: Array[Color] = [
	Color(0.36, 0.13, 0.1), Color(0.14, 0.22, 0.3), Color(0.16, 0.25, 0.17), Color(0.3, 0.2, 0.13), Color(0.12, 0.12, 0.13),
]
const SH_PAINT := preload("res://shaders/spatial/paint.gdshader")
const SH_SIDING := preload("res://shaders/spatial/siding.gdshader")
const SH_SHINGLES := preload("res://shaders/spatial/shingles.gdshader")
const SH_MASONRY := preload("res://shaders/spatial/masonry.gdshader")
const SH_WOOD := preload("res://shaders/spatial/wood.gdshader")
const SH_OPENING := preload("res://shaders/spatial/opening.gdshader")
const SH_SLAB := preload("res://shaders/spatial/slab.gdshader")

## Tinta de dentro das casas (gesso pintado): branco-gelo, areia, cinza quente, verde e azul
## claros. Cada casa sorteia uma cor e uma cor de destaque (ver `_house_vis`).
const INTERIOR_COLORS: Array[Color] = [
	Color(0.86, 0.84, 0.78), Color(0.84, 0.79, 0.68), Color(0.78, 0.76, 0.72), Color(0.74, 0.79, 0.72),
	Color(0.73, 0.78, 0.82), Color(0.86, 0.8, 0.72), Color(0.88, 0.87, 0.84),
]
## Largura exposta da ripa do revestimento (m): 5, 6 e 7 polegadas.
const LAPS: Array[float] = [0.13, 0.15, 0.18]

const CAR_COLORS: Array[Color] = [
	Color(0.7, 0.1, 0.08), Color(0.12, 0.2, 0.5), Color(0.8, 0.8, 0.82), Color(0.1, 0.1, 0.11), Color(0.85, 0.7, 0.1), Color(0.2, 0.4, 0.25),
]

## emitido no fim de `build` (os cabos dos postes são refeitos a partir de `poles`)
signal built

var manager: DebrisManager
## postes na ordem de cada linha: {"piece": Piece, "pos": Vector3, "line": 0 rua x / 1 rua z}
var poles: Array[Dictionary] = []
var detail := 2
var seed_value := 7

var _rng := RandomNumberGenerator.new()
var _cube: BoxMesh
var _materials: Dictionary = {}
var _footprints: Array[Rect2] = []
## Só para a aparência (espécie, enfeites, tons). O `_rng` continua sendo consumido
## exatamente como na fase 1, então o traçado do vilarejo, as massas e os ventos de
## falha não mudam quando a imagem muda.
var _vis := RandomNumberGenerator.new()
## As árvores têm o seu: mexer nos enfeites das casas não troca as espécies de lugar.
var _tree_vis := RandomNumberGenerator.new()
## Sorteios da fase 3 (vento de quebra de cada vidro, esbeltez e raiz de cada árvore):
## gerador próprio, para não mexer no traçado nem na aparência das fases 1 e 2.
var _fx := RandomNumberGenerator.new()
## Enfeites dos móveis e dos objetos soltos (fase 5): gerador próprio, pelo mesmo motivo.
var _prop_vis := RandomNumberGenerator.new()
## Aparência da casa em camadas (tinta de dentro, largura da ripa, cômodos da laje, tubos):
## gerador próprio, para não deslocar nenhum sorteio de `_vis` nem de `_rng`.
var _house_vis := RandomNumberGenerator.new()
var counts := {"casas": 0, "arvores": 0, "cercas": 0, "carros": 0, "postes": 0, "objetos": 0, "pecas": 0, "troncos": 0}


func build(p_manager: DebrisManager, p_detail: int, p_seed: int) -> void:
	manager = p_manager
	detail = clampi(p_detail, 1, 2)
	seed_value = p_seed
	_rng.seed = p_seed
	_vis.seed = p_seed * 7919 + 13
	_tree_vis.seed = p_seed * 104729 + 71
	_fx.seed = p_seed * 15485863 + 29
	_prop_vis.seed = p_seed * 32452843 + 11
	_house_vis.seed = p_seed * 49979687 + 17
	_cube = Piece.unit_cube()
	_footprints.clear()
	poles.clear()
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

	print("Vilarejo: %d casas, %d árvores (%d partem no tronco), %d trechos de cerca, %d carros, %d postes, %d objetos soltos · %d peças em %d estruturas (detalhe %d, semente %d)" % [
		counts.casas, counts.arvores, counts.troncos, counts.cercas, counts.carros, counts.postes, counts.objetos, counts.pecas, manager.structures.size(), detail, seed_value])
	built.emit()


## Refaz o vilarejo do zero (tecla R).
func rebuild() -> void:
	manager.clear()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	build(manager, detail, seed_value)


# ---- materiais ---------------------------------------------------------------

## Um material por (shader, parâmetros): peças iguais dividem o mesmo e o Godot as
## instancia. O que varia de peça para peça vai em uniform de instância (`piece_seed`).
func _shader_mat(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var key := shader.resource_path + str(params)
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = shader
	for name: String in params:
		m.set_shader_parameter(name, params[name])
	_materials[key] = m
	return m


## Cor lisa (carro, móvel, guarnição).
func _material(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> ShaderMaterial:
	return _shader_mat(SH_PAINT, {"base_color": color, "roughness": snappedf(roughness, 0.01), "metallic": metallic})


## Semente por peça para os shaders descasarem o padrão entre painéis iguais.
func _seed_meshes(body: Node3D) -> void:
	for child in body.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).set_instance_shader_parameter(&"piece_seed", _vis.randf())


func _vary(v: float) -> float:
	return v * _rng.randf_range(0.9, 1.1)


func _box_piece(parent: Node3D, xform: Transform3D, size: Vector3, mass: float, color: Color, kind: Piece.Kind, material: Material = null) -> Piece:
	var piece := Piece.make_box(parent, xform, size, mass, material if material != null else _material(color), kind, _cube)
	piece.color = color
	_seed_meshes(piece.body)
	counts.pecas += 1
	return piece


## Enfeite sem física preso a uma peça (janela, porta, roda): voa junto com ela.
func _decor(body: Node3D, local: Transform3D, size: Vector3, color: Color, roughness: float = 0.5, rng: RandomNumberGenerator = null) -> MeshInstance3D:
	return _decor_mat(body, local, size, _material(color, roughness), rng)


## `rng`: de onde sai a semente do padrão (o padrão é `_vis`; os enfeites da fase 5 usam
## `_prop_vis`, para não deslocar a sequência que decide a aparência das casas).
func _decor_mat(body: Node3D, local: Transform3D, size: Vector3, material: Material, rng: RandomNumberGenerator = null) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _cube
	mesh.material_override = material
	mesh.transform = local.scaled_local(size)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.set_instance_shader_parameter(&"piece_seed", (rng if rng != null else _vis).randf())
	body.add_child(mesh)
	return mesh


## Painéis da mesma parede (ou da mesma água) dividem a semente e sabem onde estão nela:
## o padrão do shader passa de um para o outro sem emenda.
func _continue_pattern(piece: Piece, seed_value_side: float, offset: Vector3) -> void:
	var mesh := piece.body.get_child(1) as MeshInstance3D
	mesh.set_instance_shader_parameter(&"piece_seed", seed_value_side)
	mesh.set_instance_shader_parameter(&"piece_offset", offset)


## Marca um enfeite como janela de vidro da peça: estilhaça com o vento (cada peça
## sorteia o seu limiar, ±10% em volta de V_GLASS) ou com o impacto de um detrito.
func _glaze(piece: Piece, window: MeshInstance3D) -> void:
	piece.windows.append(window)
	if piece.glass_v <= 0.0:
		piece.glass_v = V_GLASS * _fx.randf_range(0.9, 1.1)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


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
	var trim: Color = TRIM_COLORS[_vis.randi() % TRIM_COLORS.size()]
	var door_color: Color = DOOR_COLORS[_vis.randi() % DOOR_COLORS.size()]
	var shutters := _vis.randf() < 0.45
	# casa em camadas: tinta de dentro (e a de uma parede de destaque) e a largura da ripa
	var paint: Color = INTERIOR_COLORS[_house_vis.randi() % INTERIOR_COLORS.size()]
	var accent: Color = INTERIOR_COLORS[_house_vis.randi() % INTERIOR_COLORS.size()].darkened(0.06)
	var lap: float = LAPS[_house_vis.randi() % LAPS.size()]
	var wall_mat := _shader_mat(SH_SIDING, {"base_color": wall_color, "trim_color": trim, "interior_color": paint, "accent_color": accent, "lap": lap})
	# empena em tábuas em pé com mata-junta, um tom abaixo da parede; por dentro, o sótão
	var gable_mat := _shader_mat(SH_SIDING, {"base_color": wall_color.darkened(0.07), "trim_color": trim, "vertical": true, "lap": 0.28, "skirt": 0.0,
		"inner_side": 1, "contact_ao": false})
	var inner_mat := _shader_mat(SH_SIDING, {"mode": 2, "thick": 0.12, "interior_color": paint, "accent_color": accent})
	var roof_mat := _shader_mat(SH_SHINGLES, {"base_color": roof_color})
	var window_mat := _shader_mat(SH_OPENING, {"trim_color": trim})
	var door_mat := _shader_mat(SH_OPENING, {"trim_color": trim, "leaf_color": door_color, "door": true})
	var concrete := _shader_mat(SH_MASONRY, {"base_color": Color(0.5, 0.5, 0.48)})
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
	slab_mesh.material_override = _shader_mat(SH_SLAB, {})
	slab.add_child(slab_mesh)
	root.add_child(slab)
	slab.global_transform = base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.15, 0.0))
	var floor_y := 0.3
	_slab_rooms(slab, slab_mesh, W, D, T)

	# ---- paredes: 4 lados em painéis ----
	var sides := [
		{"len": W, "center": Vector3(0.0, 0.0, D * 0.5 - T * 0.5), "yaw": 0.0, "front": true},
		{"len": W, "center": Vector3(0.0, 0.0, -D * 0.5 + T * 0.5), "yaw": PI, "front": false},
		{"len": D - 2.0 * T, "center": Vector3(W * 0.5 - T * 0.5, 0.0, 0.0), "yaw": PI * 0.5, "front": false},
		{"len": D - 2.0 * T, "center": Vector3(-W * 0.5 + T * 0.5, 0.0, 0.0), "yaw": -PI * 0.5, "front": false},
	]
	var door_panel := _rng.randi_range(0, 2)
	for side: Dictionary in sides:
		var side_seed := _vis.randf()
		var length: float = side.len
		var n := 1 if detail == 1 else maxi(2, roundi(length / 2.7))
		var pw := length / n
		var side_xf := Transform3D(Basis(Vector3.UP, side.yaw), side.center)
		for i in n:
			var local := side_xf * Transform3D(Basis.IDENTITY, Vector3((i + 0.5) * pw - length * 0.5, floor_y + H * 0.5, 0.0))
			var size := Vector3(pw, H, T)
			var piece := _box_piece(root, base * local, size, pw * H * WALL_DENSITY, wall_color, Piece.Kind.WALL, wall_mat)
			piece.normal_local = Vector3(0, 0, 1)
			piece.area = pw * H
			piece.v_fail = _vary(V_WALL) * quality
			piece.ground_w = 0.5
			s.add(piece)
			_continue_pattern(piece, side_seed, Vector3((i + 0.5) * pw, 0.0, 0.0))
			var face := T * 0.5
			# janela ou porta, do lado de fora do painel
			if side.front and i == mini(door_panel, n - 1):
				_decor_mat(piece.body, _at(0.0, -H * 0.5 + 1.08, face + 0.025), Vector3(1.08, 2.16, 0.07), door_mat)
				_porch(piece.body, slab, local.origin.x, H, D, face, trim, roof_mat, concrete)
				# a porta vista de dentro (meia-altura negativa = porta)
				piece.skin.set_instance_shader_parameter(&"wall_opening", Vector4((i + 0.5) * pw, 1.08, 0.54, -1.08))
			elif pw > 1.6 and (side.front or _vis.randf() < 0.8):
				var ww := minf(1.3, pw * 0.5)
				_glaze(piece, _decor_mat(piece.body, _at(0.0, 0.15, face + 0.025), Vector3(ww + 0.17, 1.42, 0.07), window_mat))
				# a janela vista de dentro, em coordenadas da parede (u, altura do piso)
				piece.skin.set_instance_shader_parameter(&"wall_opening", Vector4((i + 0.5) * pw, H * 0.5 + 0.15, (ww + 0.17) * 0.5, 0.71))
				# peitoril
				_decor(piece.body, _at(0.0, 0.15 - 0.735, face + 0.06), Vector3(ww + 0.33, 0.05, 0.14), trim, 0.7)
				if shutters and pw > ww + 1.0:
					for sx: float in [-1.0, 1.0]:
						_decor(piece.body, _at(sx * (ww * 0.5 + 0.26), 0.15, face + 0.018), Vector3(0.3, 1.42, 0.036), door_color, 0.7)
			# guarnição de canto: cobre o topo de madeira crua do painel da ponta
			if side.len == W and (i == 0 or i == n - 1):
				var cx := (-1.0 if i == 0 else 1.0) * pw * 0.5
				_decor(piece.body, _at(cx - signf(cx) * 0.06, 0.0, face + 0.012), Vector3(0.12, H, 0.024), trim, 0.7)
				_decor(piece.body, _at(cx + signf(cx) * 0.012, 0.0, 0.012), Vector3(0.024, H, T + 0.024), trim, 0.7)

	# ---- parede interna (o "cômodo interno" que sobra por último) ----
	var inner_len := D - 2.0 * T - 0.1
	var inner_n := 1 if detail == 1 else 2
	for i in inner_n:
		var pw := inner_len / inner_n
		var local := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(W * 0.12, floor_y + H * 0.5, (i + 0.5) * pw - inner_len * 0.5))
		var piece := _box_piece(root, base * local, Vector3(pw, H, 0.12), pw * H * 28.0, Color(0.88, 0.86, 0.8), Piece.Kind.INNER, inner_mat)
		_continue_pattern(piece, piece.skin.get_instance_shader_parameter(&"piece_seed"), Vector3((i + 0.5) * pw, 0.0, 0.0))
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
		mesh.material_override = gable_mat
		body.add_child(mesh)
		_seed_meshes(body)
		# janelinha do sótão
		var attic := _decor_mat(body, _at(0.0, -rise * 0.12, T * 0.5 + 0.02), Vector3(0.62, minf(0.72, rise * 0.4), 0.06), window_mat)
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
		# para a quebra: a malha é um prisma de base D e altura `rise`, em metros
		piece.skin = mesh
		piece.extent = Vector3(D, rise, T)
		piece.prism = true
		_glaze(piece, attic)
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
		var water_seed := _vis.randf()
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
				# (o sorteio do tom é da fase 1; a variação por painel agora é do shader)
				var piece := _box_piece(root, base * Transform3D(tilt, local_pos), size, pw * ps * ROOF_DENSITY, roof_color.lerp(Color(0.5, 0.5, 0.5), _rng.randf() * 0.08), Piece.Kind.ROOF, roof_mat)
				piece.normal_local = Vector3(0, 1, 0)
				piece.area = pw * ps
				piece.v_fail = _vary(V_ROOF) * quality
				s.add(piece)
				# a água desce para +z local de um lado da casa e para -z do outro
				(piece.body.get_child(1) as MeshInstance3D).set_instance_shader_parameter(&"slope_dir", side)
				_continue_pattern(piece, water_seed, Vector3((ix + 0.5) * pw, 0.0, side * along))
				if js == ns - 1:
					# beiral: testeira e calha
					_decor(piece.body, _at(0.0, -0.05, side * (ps * 0.5 + 0.014)), Vector3(pw, 0.18, 0.028), trim, 0.7)
					_decor(piece.body, _at(0.0, -0.07, side * (ps * 0.5 + 0.08)), Vector3(pw, 0.09, 0.11), Color(0.32, 0.33, 0.34), 0.45)
				if js == 0:
					# cumeeira
					_decor(piece.body, _at(0.0, RT * 0.5 + 0.012, -side * (ps * 0.5 - 0.09)), Vector3(pw, 0.045, 0.22), roof_color.darkened(0.25), 0.9)
				if ix == 0 or ix == nx - 1:
					# tabeira na ponta do telhado, sobre a empena
					var ex := (-1.0 if ix == 0 else 1.0) * (pw * 0.5 + 0.014)
					_decor(piece.body, _at(ex, -0.05, 0.0), Vector3(0.028, 0.18, ps), trim, 0.7)

	# ---- chaminé ----
	if _rng.randf() < 0.6:
		var cx := _rng.randf_range(-W * 0.3, W * 0.3)
		var ch := rise + 1.3
		var piece := _box_piece(root, base * Transform3D(Basis.IDENTITY, Vector3(cx, floor_y + H + ch * 0.5 + 0.3, D * 0.18)), Vector3(0.8, ch, 0.8), 0.64 * ch * 900.0, Color(0.5, 0.26, 0.2), Piece.Kind.CHIMNEY,
			_shader_mat(SH_MASONRY, {"base_color": Color(0.5, 0.26, 0.2), "bricks": true}))
		piece.normal_local = Vector3(1, 0, 0)
		piece.area = 0.8 * ch
		piece.v_fail = _vary(V_CHIMNEY)
		s.add(piece)
		_decor_mat(piece.body, _at(0.0, ch * 0.5 + 0.04, 0.0), Vector3(0.96, 0.08, 0.96), concrete)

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


## Cômodos desenhados na laje (`slab.gdshader`): a parede interna de verdade (x = 0,12 W)
## e três divisórias só de desenho (o lado maior em sala e cozinha, o menor em quarto,
## banheiro e outro quarto). No banheiro, dois tubos de PVC saem do piso (enfeites).
func _slab_rooms(slab: Node3D, slab_mesh: MeshInstance3D, W: float, D: float, T: float) -> void:
	var inner_x := W * 0.12
	var za := _house_vis.randf_range(-0.15, 0.2) * D
	var zb := _house_vis.randf_range(-0.2, 0.05) * D
	var xb := lerpf(inner_x, W * 0.5 - T, _house_vis.randf_range(0.45, 0.6))
	slab_mesh.set_instance_shader_parameter(&"slab_rooms", Vector4(inner_x, za, zb, xb))
	slab_mesh.set_instance_shader_parameter(&"piece_seed", _house_vis.randf())
	# respiro do esgoto e a saída de água junto à parede do fundo do banheiro (a laje tem o
	# centro a 0,15 m do chão: o piso fica a +0,15)
	var pvc := _material(Color(0.86, 0.86, 0.83), 0.5)
	var back := -D * 0.5 + T + 0.12
	_decor_mat(slab, _at(xb + 0.35, 0.15 + 0.22, back), Vector3(0.09, 0.44, 0.09), pvc, _house_vis)
	_decor_mat(slab, _at(xb + 0.62, 0.15 + 0.12, back + 0.02), Vector3(0.05, 0.24, 0.05), _material(Color(0.62, 0.4, 0.24), 0.35, 0.6), _house_vis)


## Entrada da casa: patamar e degrau de concreto (ficam com a fundação), e uma cobertura
## com dois pilaretes presa ao painel da porta (voa com ele). `door_x` é a posição da
## porta ao longo da fachada, no espaço da casa.
func _porch(panel: Node3D, slab: Node3D, door_x: float, H: float, D: float, face: float, trim: Color, roof_mat: Material, concrete: Material) -> void:
	# a fundação tem o centro a 0,15 m do chão
	_decor_mat(slab, _at(door_x, -0.02, D * 0.5 + 0.15 + 0.6), Vector3(2.3, 0.26, 1.2), concrete)
	_decor_mat(slab, _at(door_x, -0.085, D * 0.5 + 0.15 + 1.2 + 0.17), Vector3(1.5, 0.13, 0.34), concrete)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(11.0))
	_decor_mat(panel, Transform3D(tilt, Vector3(0.0, -H * 0.5 + 2.5, face + 0.62)), Vector3(2.2, 0.08, 1.3), roof_mat)
	_decor(panel, _at(0.0, -H * 0.5 + 2.44, face + 1.2), Vector3(2.2, 0.14, 0.03), trim, 0.7)
	for sx: float in [-1.0, 1.0]:
		_decor(panel, _at(sx * 0.98, -H * 0.5 + 1.17, face + 1.12), Vector3(0.09, 2.42, 0.09), trim, 0.7)


## Móveis: caixas soltas dentro da casa. Só voam depois que as paredes se vão.
func _furniture(root: Node3D, base: Transform3D, W: float, D: float, floor_y: float) -> void:
	for i in _rng.randi_range(3, 6):
		var size := Vector3(_rng.randf_range(0.6, 2.0), _rng.randf_range(0.5, 1.6), _rng.randf_range(0.5, 1.0))
		var at := Vector3(_rng.randf_range(-W * 0.4, W * 0.4), floor_y + size.y * 0.5 + 0.02, _rng.randf_range(-D * 0.38, D * 0.38))
		var color := Color.from_hsv(_rng.randf_range(0.02, 0.12), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.3, 0.7))
		# o móvel é a caixa de sempre (mesma massa e mesma aerodinâmica); a forma diz o que ele é
		var tall := size.y > 1.1
		var sofa := not tall and size.x > 1.3
		var furniture_mat: Material = null
		if not sofa:
			furniture_mat = _shader_mat(SH_WOOD, {"base_color": color, "grain_long": not tall, "weather": 0.08})
		var piece := _box_piece(root, base * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), size, size.x * size.y * size.z * 90.0, color, Piece.Kind.PROP, furniture_mat)
		piece.cn = 1.1
		piece.body.sleeping = true
		manager.add_free(piece)
		counts.objetos += 1
		_furnish(piece.body, size, color, tall, sofa)


## Enfeites que dão forma ao móvel (sem colisão, voam com ele). Guarda-roupa: fresta das
## portas e puxadores; sofá: encosto e braços; cômoda ou mesa: gavetas.
func _furnish(body: Node3D, size: Vector3, color: Color, tall: bool, sofa: bool) -> void:
	var front := size.z * 0.5
	var dark := color.darkened(0.55)
	var metal := Color(0.62, 0.6, 0.55)
	if tall:
		_decor(body, _at(0.0, 0.0, front + 0.003), Vector3(0.014, size.y * 0.94, 0.006), dark, 0.9, _prop_vis)
		for sx: float in [-1.0, 1.0]:
			_decor(body, _at(sx * 0.06, 0.05, front + 0.02), Vector3(0.022, 0.16, 0.03), metal, 0.3, _prop_vis)
		_decor(body, _at(0.0, size.y * 0.5 + 0.015, 0.0), Vector3(size.x + 0.05, 0.03, size.z + 0.04), color.darkened(0.2), 0.7, _prop_vis)
	elif sofa:
		var cloth := color.lerp(Color(0.42, 0.44, 0.48), 0.35)
		_decor(body, _at(0.0, size.y * 0.5 + 0.2, -front + 0.1), Vector3(size.x, 0.42, 0.2), cloth.darkened(0.08), 0.95, _prop_vis)
		for sx: float in [-1.0, 1.0]:
			_decor(body, _at(sx * (size.x * 0.5 - 0.09), size.y * 0.5 + 0.09, 0.0), Vector3(0.18, 0.2, size.z), cloth.darkened(0.15), 0.95, _prop_vis)
		# costura entre as almofadas do assento
		_decor(body, _at(0.0, size.y * 0.5 + 0.002, 0.08), Vector3(0.012, 0.006, size.z - 0.2), cloth.darkened(0.5), 0.95, _prop_vis)
	else:
		var drawers := 2 if size.y > 0.75 else 1
		for k in drawers:
			var y := size.y * (float(k + 1) / float(drawers + 1) - 0.5)
			_decor(body, _at(0.0, y - size.y * 0.5 / float(drawers + 1), front + 0.003), Vector3(size.x * 0.92, 0.012, 0.006), dark, 0.9, _prop_vis)
			_decor(body, _at(0.0, y, front + 0.018), Vector3(0.14, 0.022, 0.03), metal, 0.3, _prop_vis)
		_decor(body, _at(0.0, size.y * 0.5 + 0.012, 0.0), Vector3(size.x + 0.04, 0.024, size.z + 0.03), color.darkened(0.15), 0.6, _prop_vis)


# ---- galpão e trailer ---------------------------------------------------------------

## Galpão leve: uma peça só. É o caso "MVP": descola inteiro e sai voando.
func _shed(pos: Vector3, yaw: float, size: Vector3, trailer: bool = false) -> void:
	var s := Structure.new()
	s.name = "Galpao"
	var color := Color(0.5, 0.2, 0.15) if _rng.randf() < 0.5 else Color(0.55, 0.57, 0.6)
	var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0.0, size.y * 0.5, 0.0)), size, (size.x * size.y + size.y * size.z) * 2.0 * 22.0 + size.x * size.z * 20.0, color, Piece.Kind.SHED,
		_shader_mat(SH_SIDING, {"base_color": color, "mode": 1, "vertical": not trailer, "lap": 0.22 if trailer else 0.3, "skirt": 0.0,
			# galpão cinza = chapa trapezoidal galvanizada; vermelho = tábuas; trailer = lambri por dentro
			"metal": not trailer and color.b > color.r, "inner_look": 1 if trailer else 0}))
	piece.normal_local = Vector3(0, 0, 1)
	piece.area = maxf(size.x, size.z) * size.y
	piece.v_fail = _vary(V_SHED)
	piece.ground_w = 1.0
	_decor(piece.body, Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5 + 0.06, 0.0)), Vector3(size.x + 0.4, 0.12, size.z + 0.4), Color(0.3, 0.3, 0.32), 0.6)
	var trim := Color(0.86, 0.86, 0.82)
	if trailer:
		_decor_mat(piece.body, _at(-size.x * 0.22, -size.y * 0.5 + 1.1, size.z * 0.5 + 0.025), Vector3(1.0, 2.1, 0.07),
			_shader_mat(SH_OPENING, {"trim_color": trim, "leaf_color": Color(0.8, 0.8, 0.78), "door": true}))
		for wx: float in [-0.4, 0.08, 0.34]:
			_glaze(piece, _decor_mat(piece.body, _at(size.x * wx, 0.25, size.z * 0.5 + 0.025), Vector3(1.2, 1.0, 0.07), _shader_mat(SH_OPENING, {"trim_color": trim})))
	else:
		# porta dupla de celeiro
		_decor_mat(piece.body, _at(0.0, -size.y * 0.5 + 1.1, size.z * 0.5 + 0.03), Vector3(1.9, 2.2, 0.06),
			_shader_mat(SH_WOOD, {"base_color": color.darkened(0.25).lerp(Color(0.3, 0.25, 0.2), 0.4), "planks": 0.19, "weather": 0.5}))
		_decor(piece.body, _at(0.0, -size.y * 0.5 + 2.26, size.z * 0.5 + 0.04), Vector3(2.1, 0.12, 0.05), trim, 0.7)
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
	_shed(pos, yaw, Vector3(11.0, 2.9, 3.6), true)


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
	# ripas em pé recortadas no shader; a peça continua sendo a caixa inteira
	var fence_mat := _shader_mat(SH_WOOD, {"base_color": color, "pickets": 0.13, "weather": 0.25 if color.r > 0.6 else 0.6})
	for i in n:
		var at := from + dir * ((i + 0.5) * seg) + Vector3(0.0, 0.62, 0.0)
		var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, yaw), at), Vector3(seg - 0.04, 1.2, 0.06), seg * 1.2 * 14.0, color, Piece.Kind.FENCE, fence_mat)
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
		_pole(Vector3(x, 0.0, 6.2), 0)
	for z: float in [-100.0, -60.0, 60.0, 100.0]:
		_pole(Vector3(-6.2, 0.0, z), 1)


## `line`: 0 = poste da rua ao longo de x, 1 = da rua ao longo de z. Só muda o enfeite: a
## cruzeta fica atravessada ao vão (os cabos de PowerLines saem dos isoladores).
func _pole(pos: Vector3, line: int) -> void:
	var h := 9.0
	var body := RigidBody3D.new()
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.11
	cyl.bottom_radius = 0.15
	cyl.height = h
	cyl.radial_segments = 8
	mesh.mesh = cyl
	mesh.material_override = _shader_mat(SH_WOOD, {"base_color": Color(0.3, 0.22, 0.15), "weather": 0.55})
	body.add_child(mesh)
	_seed_meshes(body)
	var across := Basis(Vector3.UP, PI * 0.5) if line == 0 else Basis.IDENTITY
	_decor_mat(body, Transform3D(across, Vector3(0.0, h * 0.5 - 0.6, 0.0)), Vector3(2.2, 0.12, 0.12), _shader_mat(SH_WOOD, {"base_color": Color(0.28, 0.2, 0.14), "weather": 0.55, "grain_long": true}))
	# isoladores
	for ix: float in [-0.95, -0.35, 0.35, 0.95]:
		_decor(body, Transform3D(Basis.IDENTITY, across * Vector3(ix, h * 0.5 - 0.47, 0.0)), Vector3(0.07, 0.14, 0.07), Color(0.55, 0.6, 0.62), 0.3)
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
	poles.append({"piece": piece, "pos": pos, "line": line})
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
##
## A física é a caixa de sempre (4,4 × 1,25 × 1,8 m, mesmos coeficientes). O desenho é a
## malha do CarBuilder (fase 5): carroceria com capô e porta-malas, cabine com vidros,
## caixas de roda, rodas redondas, para-choques, faróis e lanternas.
func _car(xform: Transform3D) -> void:
	var L := CarBuilder.LENGTH
	var Wd := CarBuilder.WIDTH
	var body := RigidBody3D.new()
	var color: Color = CAR_COLORS[_rng.randi() % CAR_COLORS.size()]
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(L, CarBuilder.HEIGHT, Wd)
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = CarBuilder.mesh()
	mesh.set_surface_override_material(0, _material(color, 0.28, 0.35))
	mesh.set_surface_override_material(1, _material(Color(0.04, 0.055, 0.07), 0.06))
	mesh.set_surface_override_material(2, _material(Color(0.045, 0.045, 0.05), 0.85))
	mesh.set_surface_override_material(3, _material(Color(0.72, 0.73, 0.75), 0.25, 0.6))
	mesh.set_surface_override_material(4, _material(Color(0.5, 0.03, 0.03), 0.3))
	# as sete caixas do carro antigo consumiam sete sorteios de `_vis`: a sequência (e com
	# ela a aparência das casas que vêm depois) continua a mesma
	mesh.set_instance_shader_parameter(&"piece_seed", _vis.randf())
	for k in 6:
		_vis.randf()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mesh)
	add_child(body)
	# apoiado no chão: o centro da caixa a meia altura (antes nascia 15 cm acima e caía ao acordar)
	body.global_transform = xform * Transform3D(Basis.IDENTITY, Vector3(0.0, CarBuilder.HEIGHT * 0.5 + 0.01, 0.0))
	var piece := Piece.wrap(body, Vector3(L * 0.5, 0.62, Wd * 0.5), 1500.0, Piece.Kind.CAR)
	piece.cn = 0.9
	piece.color = color
	if manager.log_events:
		print("CARRO em (%.0f, %.0f), rumo %.0f graus" % [body.global_position.x, body.global_position.z, rad_to_deg(body.global_rotation.y)])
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


## Árvore: tronco, galhos e copa num corpo só, preso ao chão pela raiz. A malha vem do
## TreeBuilder (um punhado por espécie, reusado) e balança no shader lendo o vento da
## simulação; quando a carga passa do limite, a árvore desenraiza inteira ou parte no
## tronco (o toco fica), conforme o critério do ForestGALES (Fracture.tree_mode).
##
## A física é a da fase 1: mesmas formas de colisão (caixa do tronco + esfera da copa),
## mesmas fórmulas de massa, área, `v_fail` e ponto de referência. Só o arbusto é novo:
## é a mesma árvore com 38% da altura.
func _tree(pos: Vector3) -> void:
	var h := _rng.randf_range(7.0, 13.0)
	var crown_k := _rng.randf_range(0.26, 0.34)
	# os três sorteios da cor da folha da fase 1 e os oito das bolas da copa antiga:
	# consumidos para a sequência do `_rng` (e com ela o resto do vilarejo) não mudar
	var tone := Vector3(_rng.randf(), _rng.randf(), _rng.randf())
	for k in 8:
		_rng.randf()

	var pick := _tree_vis.randf()
	var species := TreeBuilder.Species.OAK
	if pick < 0.2:
		species = TreeBuilder.Species.POPLAR
	elif pick < 0.44:
		species = TreeBuilder.Species.CONIFER
	elif pick < 0.57:
		species = TreeBuilder.Species.SHRUB
		h *= 0.38
	var crown_r := h * crown_k
	var trunk_h := h - crown_r * 1.3
	var trunk_r := 0.16 + h * 0.018
	# origem do corpo no centro de massa (40% da altura)
	var com := h * 0.4
	var body := RigidBody3D.new()

	# cores naturais, pouco saturadas: verde-oliva a verde-escuro, conífera mais azulada
	var leaf: Color
	var bark := Color(0.25, 0.19, 0.14)
	match species:
		TreeBuilder.Species.CONIFER:
			leaf = Color.from_hsv(lerpf(0.29, 0.38, tone.x), lerpf(0.3, 0.45, tone.y), lerpf(0.13, 0.2, tone.z))
			bark = Color(0.22, 0.15, 0.11)
		TreeBuilder.Species.POPLAR:
			leaf = Color.from_hsv(lerpf(0.19, 0.27, tone.x), lerpf(0.38, 0.52, tone.y), lerpf(0.26, 0.36, tone.z))
			bark = Color(0.36, 0.35, 0.31)
		TreeBuilder.Species.SHRUB:
			leaf = Color.from_hsv(lerpf(0.2, 0.33, tone.x), lerpf(0.35, 0.55, tone.y), lerpf(0.18, 0.3, tone.z))
		_:
			leaf = Color.from_hsv(lerpf(0.2, 0.3, tone.x), lerpf(0.4, 0.58, tone.y), lerpf(0.18, 0.3, tone.z))
	var tree := MeshInstance3D.new()
	var variant := _tree_vis.randi() % TreeBuilder.VARIANTS
	tree.mesh = TreeBuilder.mesh(species, variant)
	# modelo pronto (assets/trees) ou o gerador procedural: TreeBuilder escolhe o material
	var mats := TreeBuilder.materials(species, variant)
	tree.set_surface_override_material(0, mats[0])
	tree.set_surface_override_material(1, mats[1])
	tree.set_instance_shader_parameter(&"leaf_tint", leaf)
	tree.set_instance_shader_parameter(&"bark_tint", bark.lerp(Color(0.3, 0.26, 0.2), _tree_vis.randf() * 0.5))
	tree.set_instance_shader_parameter(&"leaf_size", 0.0 if species == TreeBuilder.Species.CONIFER else 1.0)
	tree.set_instance_shader_parameter(&"leaf_loss", 0.0)
	tree.set_instance_shader_parameter(&"limbs_gone", 0.0)
	# a malha nominal tem 10 m de altura e 3 m de raio de copa
	tree.position = Vector3(0.0, -com, 0.0)
	tree.scale = Vector3(crown_r / TreeBuilder.R, h / TreeBuilder.H, crown_r / TreeBuilder.R)
	body.add_child(tree)

	var trunk_shape := CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Vector3(trunk_r * 1.6, trunk_h, trunk_r * 1.6)
	trunk_shape.shape = tb
	trunk_shape.position = Vector3(0.0, trunk_h * 0.5 - com, 0.0)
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
	# tronco × raiz: momento de quebra do tronco contra o de tombamento da raiz
	var mode := Fracture.tree_mode(species, h, _fx.randf(), _fx.randf())
	var cut := h * _fx.randf_range(Fracture.SNAP_HEIGHT_MIN, Fracture.SNAP_HEIGHT_MAX)
	piece.tree = {"snap": mode.snap, "cut": cut, "species": species, "variant": variant, "mesh": tree,
		"trunk_shape": trunk_shape, "trunk_r": trunk_r, "trunk_h": trunk_h, "com": com, "h": h}
	# Folhas e galhos principais (Fracture.setup_tree_loss). Sorteios num gerador próprio,
	# semeado pela posição: os geradores do vilarejo seguem na mesma sequência de antes.
	var loss_rng := RandomNumberGenerator.new()
	loss_rng.seed = hash(Vector2i(roundi(pos.x * 100.0), roundi(pos.z * 100.0))) + _rng.seed
	var area0 := piece.area
	# a resistência sai calibrada com a copa que a árvore ainda tem no vento de falha;
	# depois da calibração a área volta a ser a da copa cheia
	piece.area = area0 * Fracture.setup_tree_loss(piece.tree, species, variant, mass, piece.v_fail, loss_rng)
	piece.tree.area0 = area0
	if mode.snap:
		counts.troncos += 1
		# a malha do toco e o material ficam prontos agora: nada de engasgo na hora da quebra
		TreeBuilder.stump_mesh(species, variant)
		Fracture.raw_wood_material()
		Fracture.splinter_mesh()
		if manager.log_events:
			print("ÁRVORE que parte: espécie %d em (%.0f, %.0f), altura %.1f m, d = %.0f cm, falha a %.1f m/s" % [species, pos.x, pos.z, h, float(mode.dbh) * 100.0, piece.v_fail])
	elif manager.log_events:
		print("ÁRVORE espécie %d variante %d em (%.0f, %.0f), altura %.1f m, falha a %.1f m/s" % [species, variant, pos.x, pos.z, h, piece.v_fail])
	counts.pecas += 1
	var s := Structure.new()
	s.name = "Arvore"
	s.center = pos + Vector3(0.0, h * 0.7, 0.0)
	s.add(piece)
	s.ref_points.append(pos + Vector3(0.0, h - crown_r, 0.0))
	manager.add_structure(s)
	piece.area = area0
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
		var prop_mat: Material = null
		if roll >= 0.8:
			prop_mat = _shader_mat(SH_WOOD, {"base_color": color, "grain_long": true, "weather": 0.3})
		elif roll >= 0.6:
			prop_mat = _shader_mat(SH_WOOD, {"base_color": color, "planks": 0.16, "weather": 0.35})
		var piece := _box_piece(self, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), size, size.x * size.y * size.z * density, color, Piece.Kind.PROP, prop_mat)
		piece.body.sleeping = true
		manager.add_free(piece)
		if roll < 0.35:
			# lixeira: tampa mais larga, puxador e duas rodas atrás
			_decor(piece.body, _at(0.0, size.y * 0.5 + 0.03, 0.02), Vector3(0.66, 0.07, 0.7), color.darkened(0.3), 0.6, _prop_vis)
			_decor(piece.body, _at(0.0, size.y * 0.5 - 0.06, -size.z * 0.5 - 0.035), Vector3(0.42, 0.035, 0.05), color.darkened(0.45), 0.6, _prop_vis)
			for sx: float in [-1.0, 1.0]:
				_decor(piece.body, _at(sx * 0.27, -size.y * 0.5 + 0.09, -size.z * 0.5 + 0.02), Vector3(0.05, 0.19, 0.19), Color(0.05, 0.05, 0.05), 0.9, _prop_vis)
		elif roll < 0.6:
			# fardo de feno: dois barbantes em volta
			for sx: float in [-1.0, 1.0]:
				_decor(piece.body, _at(sx * 0.36, 0.0, 0.0), Vector3(0.025, size.y + 0.012, size.z + 0.012), Color(0.28, 0.22, 0.12), 0.9, _prop_vis)
		counts.objetos += 1
		placed += 1
