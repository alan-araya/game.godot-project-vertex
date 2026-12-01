class_name CarBuilder
extends RefCounted
## Malha de carro (sedã) gerada em código, uma só, reusada por todos os carros (o Godot
## instancia as iguais; a cor da lataria é o material da superfície 0).
##
## Em metros, com a origem no centro da caixa de colisão do carro (4,4 × 1,25 × 1,8 m):
## x para a frente, chão em y = -0,625. A física do carro não usa esta malha: continua
## sendo a caixa e os coeficientes de Village._car.
##
## Superfícies:
##   0 lataria · 1 vidro · 2 preto fosco (pneus, para-choques, caixas de roda, assoalho, grade)
##   3 metal claro (calotas, faróis) · 4 lanterna vermelha

const SURFACES := 5
const LENGTH := 4.4
const WIDTH := 1.8
const HEIGHT := 1.25
const GROUND := -HEIGHT * 0.5
const WHEEL_R := 0.32
const WHEEL_X := 1.35
const ARCH_R := 0.4
## assoalho (vão livre de 0,2 m), linha de cintura e teto
const FLOOR := GROUND + 0.2
const BELT := 0.25
const ROOF := 0.64

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func triangle_count() -> int:
	var total := 0
	var m := mesh()
	for s in m.get_surface_count():
		total += (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


static func _build() -> ArrayMesh:
	var tools: Array[SurfaceTool] = []
	for s in SURFACES:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(st)
	var half_w := WIDTH * 0.5
	var wheel_y := GROUND + WHEEL_R

	# ---- carroceria de baixo: perfil lateral extrudado ----
	# anti-horário visto de +z: assoalho de trás para a frente (com as caixas de roda),
	# frente, capô, cintura, porta-malas, traseira. `dark` marca as arestas de baixo.
	var profile := PackedVector2Array()
	var dark: Array[bool] = []
	var add := func(p: Vector2, is_dark: bool) -> void:
		profile.append(p)
		dark.append(is_dark)
	# ângulo em que a caixa de roda encontra o assoalho (negativo: abaixo do eixo da roda)
	var low := asin((FLOOR - wheel_y) / ARCH_R)
	add.call(Vector2(-2.12, FLOOR), true)
	for wx: float in [-WHEEL_X, WHEEL_X]:
		# o arco passa por cima da roda, de trás para a frente
		for k in 9:
			var a := lerpf(PI - low, low, k / 8.0)
			add.call(Vector2(wx + cos(a) * ARCH_R, wheel_y + sin(a) * ARCH_R), true)
	add.call(Vector2(2.12, FLOOR), false)
	add.call(Vector2(2.2, -0.3), false)
	add.call(Vector2(2.2, -0.02), false)
	add.call(Vector2(2.13, 0.1), false)
	add.call(Vector2(0.95, BELT - 0.01), false)
	add.call(Vector2(-1.62, BELT), false)
	add.call(Vector2(-2.12, 0.21), false)
	add.call(Vector2(-2.2, 0.07), false)
	add.call(Vector2(-2.2, -0.3), false)

	var n := profile.size()
	var tris := Geometry2D.triangulate_polygon(profile)
	for side: float in [-1.0, 1.0]:
		var normal := Vector3(0.0, 0.0, side)
		for t in range(0, tris.size(), 3):
			_tri(tools[0], _v(profile[tris[t]], side * half_w), _v(profile[tris[t + 1]], side * half_w), _v(profile[tris[t + 2]], side * half_w), normal)
	for i in n:
		var p := profile[i]
		var q := profile[(i + 1) % n]
		var edge := q - p
		var normal := Vector3(edge.y, -edge.x, 0.0).normalized()
		_quad(tools[2 if dark[i] else 0], _v(p, -half_w), _v(q, -half_w), _v(q, half_w), _v(p, half_w), normal)

	# ---- cabine: tronco de pirâmide, vidros um pouco para fora de cada face ----
	var b: Array[Vector3] = [Vector3(0.95, BELT, -0.84), Vector3(0.95, BELT, 0.84), Vector3(-1.62, BELT, 0.84), Vector3(-1.62, BELT, -0.84)]
	var t: Array[Vector3] = [Vector3(0.28, ROOF, -0.69), Vector3(0.28, ROOF, 0.69), Vector3(-1.02, ROOF, 0.69), Vector3(-1.02, ROOF, -0.69)]
	_quad_auto(tools[0], t[0], t[1], t[2], t[3], Vector3.UP)
	for f in 4:
		var g := (f + 1) % 4
		var face_normal := (b[g] - b[f]).cross(t[f] - b[f]).normalized()
		if face_normal.dot((b[f] + b[g]) * 0.5 - Vector3(-0.35, BELT, 0.0)) < 0.0:
			face_normal = -face_normal
		_quad_auto(tools[0], b[f], b[g], t[g], t[f], face_normal)
		# vidro: para-brisa e vigia inteiros; nas laterais, duas janelas com a coluna no meio
		var spans: Array = [[0.07, 0.93]] if f == 0 or f == 2 else [[0.05, 0.47], [0.53, 0.95]]
		for span: Array in spans:
			var u0: float = span[0]
			var u1: float = span[1]
			var out := face_normal * 0.006
			_quad_auto(tools[1],
				_bilerp(b[f], b[g], t[g], t[f], u0, 0.1) + out, _bilerp(b[f], b[g], t[g], t[f], u1, 0.1) + out,
				_bilerp(b[f], b[g], t[g], t[f], u1, 0.9) + out, _bilerp(b[f], b[g], t[g], t[f], u0, 0.9) + out, face_normal)

	# ---- para-choques, grade, faróis e lanternas ----
	_box(tools[2], Vector3(2.19, -0.32, 0.0), Vector3(0.12, 0.2, WIDTH - 0.04))
	_box(tools[2], Vector3(-2.19, -0.32, 0.0), Vector3(0.12, 0.2, WIDTH - 0.04))
	_box(tools[2], Vector3(2.2, -0.11, 0.0), Vector3(0.02, 0.13, 0.86))
	for side: float in [-1.0, 1.0]:
		_box(tools[3], Vector3(2.2, -0.1, side * 0.66), Vector3(0.024, 0.13, 0.36))
		_box(tools[4], Vector3(-2.2, -0.05, side * 0.64), Vector3(0.024, 0.14, 0.42))
		# retrovisor
		_box(tools[0], Vector3(0.8, BELT + 0.07, side * (half_w + 0.03)), Vector3(0.12, 0.09, 0.14))

	# ---- rodas: pneu e calota ----
	for wx: float in [-WHEEL_X, WHEEL_X]:
		for side: float in [-1.0, 1.0]:
			_wheel(tools[2], tools[3], Vector3(wx, wheel_y, side * (half_w - 0.115)), side)

	var m := ArrayMesh.new()
	for st in tools:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	m.custom_aabb = AABB(Vector3(-LENGTH * 0.5 - 0.1, GROUND, -half_w - 0.12), Vector3(LENGTH + 0.2, HEIGHT + 0.1, WIDTH + 0.24))
	return m


static func _v(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


static func _bilerp(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float, v: float) -> Vector3:
	return a.lerp(b, u).lerp(d.lerp(c, u), v)


## Triângulo com a frente virada para `normal` (o Godot desenha a face de ordem horária).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var keep := b
		b = c
		c = keep
	for v: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_tri(st, a, b, c, normal)
	_tri(st, a, c, d, normal)


## Quadrilátero plano ou quase: a normal de cada triângulo é a geométrica, do lado de `toward`.
static func _quad_auto(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, toward: Vector3) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p: Vector3 = tri[0]
		var q: Vector3 = tri[1]
		var r: Vector3 = tri[2]
		var normal := (q - p).cross(r - p).normalized()
		if normal.dot(toward) < 0.0:
			normal = -normal
		_tri(st, p, q, r, normal)


static func _box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var corners: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := center
				p[axis] += side * h[axis]
				p[u] += k.x * h[u]
				p[w] += k.y * h[w]
				corners.append(p)
			_quad(st, corners[0], corners[1], corners[2], corners[3], normal)


## Roda com o eixo em z: banda de rodagem, as duas faces do pneu e a calota do lado de fora.
static func _wheel(tire: SurfaceTool, hub: SurfaceTool, center: Vector3, side: float) -> void:
	var segments := 14
	var half := 0.105
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var r0 := Vector3(cos(a0), sin(a0), 0.0)
		var r1 := Vector3(cos(a1), sin(a1), 0.0)
		var z0 := Vector3(0.0, 0.0, -half)
		var z1 := Vector3(0.0, 0.0, half)
		_quad(tire, center + r0 * WHEEL_R + z0, center + r1 * WHEEL_R + z0, center + r1 * WHEEL_R + z1, center + r0 * WHEEL_R + z1, ((r0 + r1) * 0.5).normalized())
		for face: float in [-1.0, 1.0]:
			var z := Vector3(0.0, 0.0, face * half)
			_tri(tire, center + z, center + r0 * WHEEL_R + z, center + r1 * WHEEL_R + z, Vector3(0.0, 0.0, face))
		var out := Vector3(0.0, 0.0, side * (half + 0.004))
		_tri(hub, center + out, center + r0 * 0.19 + out, center + r1 * 0.19 + out, Vector3(0.0, 0.0, side))
