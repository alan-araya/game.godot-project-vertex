class_name TreeBuilder
extends RefCounted
## Malhas de árvore geradas em código: tronco cônico com raízes aparentes, dois níveis
## de galhos e folhagem em tufos (elipsoides de baixa contagem, amassados; o shader
## recorta a silhueta).
##
## Toda malha é feita no tamanho nominal (altura H = 10 m, raio de copa R = 3 m, base na
## origem) e o vilarejo a escala no MeshInstance3D. São VARIANTS malhas por espécie,
## reusadas por todas as árvores: o Godot instancia as iguais.
##
## Superfície 0 = casca (bark.gdshader) · superfície 1 = folhagem (tree.gdshader).
## Atributos que o balanço no vento usa:
##   UV2.x   altura relativa (0 no chão, 1 no topo): a árvore verga com o quadrado dela
##   UV2.y   w1: peso do galho de 1º nível (0 no tronco, 0,5 na ponta e daí em diante)
##   COLOR   r = fase do galho de 1º nível · g = w2 (peso do galho de 2º nível e do tufo)
##           b = fase do galho de 2º nível · a = 1
##   UV      casca: x em volta do galho (0..1), y ao longo (m)
##           folhagem: x = profundidade na copa (0 miolo, 1 casca) · y = tom do tufo

enum Species { OAK, POPLAR, CONIFER, SHRUB }

const H := 10.0
const R := 3.0
const VARIANTS := 3

static var _cache: Dictionary = {}
## eixo do tronco de cada malha ({pts, radii}) e a malha só da casca (para o toco)
static var _trunks: Dictionary = {}
static var _stumps: Dictionary = {}
static var _trunk_tmp: Dictionary = {}
static var _ico_dirs := PackedVector3Array()
static var _ico_faces := PackedInt32Array()
static var _ico_base_faces := PackedInt32Array()


## Malha da espécie (variante 0..VARIANTS-1), feita uma vez e guardada.
static func mesh(species: Species, variant: int) -> ArrayMesh:
	var key := species * 16 + variant
	if not _cache.has(key):
		_cache[key] = _build(species, variant)
	return _cache[key]


## Centro e raio do tronco na altura `y` (m, no tamanho nominal da malha).
static func trunk_at(species: Species, variant: int, y: float) -> Dictionary:
	mesh(species, variant)
	var path: Dictionary = _trunks.get(species * 16 + variant, {})
	if path.is_empty():
		return {"center": Vector3(0.0, y, 0.0), "radius": 0.2}
	return {"center": _path_point(path, y), "radius": _path_radius(path, y)}


## Só a superfície da casca da mesma malha: é o que o toco desenha (cortado no shader).
static func stump_mesh(species: Species, variant: int) -> ArrayMesh:
	var key := species * 16 + variant
	if not _stumps.has(key):
		var full := mesh(species, variant)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(0))
		m.custom_aabb = full.custom_aabb
		_stumps[key] = m
	return _stumps[key]


static func triangle_count(m: ArrayMesh) -> int:
	var total := 0
	for s in m.get_surface_count():
		total += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total


static func _new_surface() -> Dictionary:
	return {
		"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
		"uv2": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array(),
	}


static func _commit(m: ArrayMesh, d: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d.v
	arrays[Mesh.ARRAY_NORMAL] = d.n
	arrays[Mesh.ARRAY_TEX_UV] = d.uv
	arrays[Mesh.ARRAY_TEX_UV2] = d.uv2
	arrays[Mesh.ARRAY_COLOR] = d.c
	arrays[Mesh.ARRAY_INDEX] = d.i
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


static func _build(species: Species, variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (species + 1) + 104729 * (variant + 1)
	var bark := _new_surface()
	var leaf := _new_surface()
	_trunk_tmp = {}
	match species:
		Species.OAK:
			_oak(bark, leaf, rng)
		Species.POPLAR:
			_poplar(bark, leaf, rng)
		Species.CONIFER:
			_conifer(bark, leaf, rng)
		_:
			_shrub(bark, leaf, rng)
	_trunks[species * 16 + variant] = _trunk_tmp
	var m := ArrayMesh.new()
	_commit(m, bark)
	_commit(m, leaf)
	# o balanço desloca os vértices: folga na caixa de visibilidade
	m.custom_aabb = AABB(Vector3(-R * 2.2, -0.6, -R * 2.2), Vector3(R * 4.4, H * 1.25, R * 4.4))
	return m


# ---- espécies ---------------------------------------------------------------------

## Copa redonda e larga (carvalho): tronco curto que se abre em 5 ou 6 galhos grossos.
static func _oak(bark: Dictionary, leaf: Dictionary, rng: RandomNumberGenerator) -> void:
	var crown_c := Vector3(0.0, H - R, 0.0)
	var crown_r := Vector3(R, R * 0.85, R)
	var trunk := _trunk_path(rng, H * 0.7, 0.34, 0.12, 0.35)
	_trunk_tmp = trunk
	_tube(bark, trunk.pts, trunk.radii, 8, [0.0, 0.0], [0.0, 0.0], 0.0, 0.0, 5, rng.randf() * TAU)
	_roots(bark, rng, 0.34, 5)
	var n1 := rng.randi_range(5, 6)
	var az0 := rng.randf() * TAU
	for i in n1:
		var f := float(i) / float(n1 - 1)
		var az := az0 + TAU * (i * 0.382 + rng.randf_range(-0.04, 0.04))   # ângulo áureo: espalha
		var y0 := lerpf(0.3, 0.6, f) * H + rng.randf_range(-0.2, 0.2)
		var elev := deg_to_rad(lerpf(-28.0, 62.0, f) + rng.randf_range(-8.0, 8.0))
		var dir := Vector3(cos(az) * cos(elev), sin(elev), sin(az) * cos(elev))
		var tip := crown_c + dir * crown_r * 0.6
		var p1 := rng.randf()
		_limb(bark, leaf, rng, _path_point(trunk, y0), tip, _path_radius(trunk, y0) * 0.5, p1, crown_c, crown_r,
			2, 1.15, Vector3.ONE, 0.95)
	# o topo do tronco e o miolo da copa
	_tuft(leaf, rng, _path_point(trunk, H * 0.7) + Vector3(0.0, 1.0, 0.0), Vector3(1.6, 1.25, 1.6), crown_c, crown_r, rng.randf(), rng.randf(), 0.25)
	for k in 2:
		var a := rng.randf() * TAU
		var at := crown_c + Vector3(cos(a) * 0.9, rng.randf_range(-0.3, 1.0), sin(a) * 0.9)
		_tuft(leaf, rng, at, Vector3(1.7, 1.3, 1.7), crown_c, crown_r, rng.randf(), rng.randf(), 0.25)


## Copa alta e estreita (álamo): tronco reto até quase o topo, galhos curtos e em pé.
static func _poplar(bark: Dictionary, leaf: Dictionary, rng: RandomNumberGenerator) -> void:
	var crown_c := Vector3(0.0, H * 0.6, 0.0)
	var crown_r := Vector3(R * 0.5, H * 0.42, R * 0.5)
	var trunk := _trunk_path(rng, H * 0.92, 0.3, 0.05, 0.15)
	_trunk_tmp = trunk
	_tube(bark, trunk.pts, trunk.radii, 8, [0.0, 0.0], [0.0, 0.0], 0.0, 0.0, 4, rng.randf() * TAU)
	_roots(bark, rng, 0.3, 4)
	var n1 := 9
	var az0 := rng.randf() * TAU
	for i in n1:
		var f := float(i) / float(n1 - 1)
		var az := az0 + TAU * (i * 0.382 + rng.randf_range(-0.04, 0.04))
		var y0 := lerpf(0.2, 0.8, f) * H
		var reach := R * lerpf(0.42, 0.2, f * f) * rng.randf_range(0.85, 1.1)
		var tip := _path_point(trunk, y0) + Vector3(cos(az) * reach, lerpf(1.9, 1.2, f), sin(az) * reach)
		_limb(bark, leaf, rng, _path_point(trunk, y0), tip, _path_radius(trunk, y0) * 0.42, rng.randf(), crown_c, crown_r,
			1, 0.8, Vector3(0.8, 1.55, 0.8), 0.6)
	_tuft(leaf, rng, Vector3(0.0, H * 0.94, 0.0), Vector3(0.7, 1.3, 0.7), crown_c, crown_r, rng.randf(), rng.randf(), 0.35)


## Conífera: tronco reto, saias de ramos em andares e galhos secos embaixo da copa.
static func _conifer(bark: Dictionary, leaf: Dictionary, rng: RandomNumberGenerator) -> void:
	var crown_c := Vector3(0.0, H * 0.55, 0.0)
	var crown_r := Vector3(R * 0.95, H * 0.5, R * 0.95)
	var trunk := _trunk_path(rng, H * 0.97, 0.27, 0.03, 0.08)
	_trunk_tmp = trunk
	_tube(bark, trunk.pts, trunk.radii, 8, [0.0, 0.0], [0.0, 0.0], 0.0, 0.0, 4, rng.randf() * TAU)
	_roots(bark, rng, 0.27, 4)
	var tiers := 7
	var y_low := H * rng.randf_range(0.16, 0.22)
	for t in tiers:
		var f := float(t) / float(tiers - 1)
		var y_bot := lerpf(y_low, H * 0.86, f)
		var y_top := y_bot + lerpf(2.6, 1.5, f)
		var radius := R * lerpf(0.95, 0.24, pow(f, 0.85)) * rng.randf_range(0.92, 1.06)
		_skirt(leaf, rng, _path_point(trunk, y_bot), y_top - y_bot, radius, 14, crown_c, crown_r, rng.randf(), 0.25 + 0.5 * f)
	# ponteira
	_skirt(leaf, rng, Vector3(trunk.pts[trunk.pts.size() - 1].x, H * 0.9, trunk.pts[trunk.pts.size() - 1].z), H * 0.13, R * 0.14, 8, crown_c, crown_r, rng.randf(), 0.8)
	# galhos de 1º nível sob a saia de baixo, cada um com um raminho (2º nível)
	var n1 := 5
	var az0 := rng.randf() * TAU
	for i in n1:
		var az := az0 + TAU * (i * 0.382)
		var y0 := y_low + rng.randf_range(-0.9, 0.5)
		var start := _path_point(trunk, y0)
		var out := Vector3(cos(az), 0.0, sin(az))
		var tip := start + out * R * rng.randf_range(0.5, 0.8) + Vector3(0.0, rng.randf_range(-0.5, 0.1), 0.0)
		var p1 := rng.randf()
		var pts := PackedVector3Array([start, start.lerp(tip, 0.5) + Vector3(0.0, 0.12, 0.0), tip])
		_tube(bark, pts, PackedFloat32Array([0.07, 0.045, 0.015]), 4, [0.0, 0.5], [0.0, 0.0], p1, 0.0)
		var side := out.cross(Vector3.UP) * (1.0 if rng.randf() < 0.5 else -1.0)
		var twig_from := start.lerp(tip, 0.55)
		var twig_to := twig_from + (out * 0.5 + side).normalized() * 0.7 + Vector3(0.0, -0.1, 0.0)
		_tube(bark, PackedVector3Array([twig_from, twig_from.lerp(twig_to, 0.5), twig_to]), PackedFloat32Array([0.035, 0.022, 0.01]), 4,
			[0.27, 0.5], [0.0, 0.5], p1, rng.randf())


## Arbusto: vários caules desde o chão, copa baixa que chega quase ao solo.
static func _shrub(bark: Dictionary, leaf: Dictionary, rng: RandomNumberGenerator) -> void:
	var crown_c := Vector3(0.0, H * 0.55, 0.0)
	var crown_r := Vector3(R * 1.1, H * 0.48, R * 1.1)
	var n1 := rng.randi_range(4, 5)
	var az0 := rng.randf() * TAU
	for i in n1:
		var az := az0 + TAU * (float(i) / n1 + rng.randf_range(-0.05, 0.05))
		var out := Vector3(cos(az), 0.0, sin(az))
		var start := out * 0.25
		var tip := out * R * rng.randf_range(0.45, 0.7) + Vector3(0.0, H * rng.randf_range(0.5, 0.72), 0.0)
		_limb(bark, leaf, rng, start, tip, 0.2, rng.randf(), crown_c, crown_r, 3, 2.3, Vector3(1.0, 1.15, 1.0), 2.2)
	_tuft(leaf, rng, Vector3(0.0, H * 0.72, 0.0), Vector3(2.4, 2.6, 2.4), crown_c, crown_r, rng.randf(), rng.randf(), 0.3)
	_tuft(leaf, rng, Vector3(0.0, H * 0.4, 0.0), Vector3(2.6, 2.4, 2.6), crown_c, crown_r, rng.randf(), rng.randf(), 0.2)


# ---- peças da árvore ------------------------------------------------------------------

## Eixo do tronco: sobe com uma curva leve. Devolve {pts, radii}.
static func _trunk_path(rng: RandomNumberGenerator, height: float, r_base: float, r_top: float, wobble: float) -> Dictionary:
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var n := 7
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * wobble
	var bow := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * wobble
	for i in n:
		# anéis mais juntos perto do chão, onde a base alarga
		var f := pow(float(i) / float(n - 1), 1.6)
		var y := height * f
		pts.append(Vector3(0.0, y - (0.25 if i == 0 else 0.0), 0.0) + lean * f + bow * sin(f * PI))
		radii.append(lerpf(r_base, r_top, pow(f, 0.8)))
	return {"pts": pts, "radii": radii}


static func _path_point(path: Dictionary, y: float) -> Vector3:
	var pts: PackedVector3Array = path.pts
	for i in pts.size() - 1:
		if y <= pts[i + 1].y:
			var t := clampf((y - pts[i].y) / maxf(pts[i + 1].y - pts[i].y, 1.0e-4), 0.0, 1.0)
			return pts[i].lerp(pts[i + 1], t)
	return pts[pts.size() - 1]


static func _path_radius(path: Dictionary, y: float) -> float:
	var pts: PackedVector3Array = path.pts
	var radii: PackedFloat32Array = path.radii
	for i in pts.size() - 1:
		if y <= pts[i + 1].y:
			var t := clampf((y - pts[i].y) / maxf(pts[i + 1].y - pts[i].y, 1.0e-4), 0.0, 1.0)
			return lerpf(radii[i], radii[i + 1], t)
	return radii[radii.size() - 1]


## Raízes aparentes: tubos curtos que saem da base do tronco e mergulham no chão.
static func _roots(bark: Dictionary, rng: RandomNumberGenerator, r_base: float, count: int) -> void:
	var az0 := rng.randf() * TAU
	for i in count:
		var az := az0 + TAU * (float(i) / count + rng.randf_range(-0.06, 0.06))
		var out := Vector3(cos(az), 0.0, sin(az))
		var side := Vector3(-out.z, 0.0, out.x) * rng.randf_range(-0.25, 0.25)
		var reach := r_base * rng.randf_range(3.2, 4.6)
		var pts := PackedVector3Array([
			out * r_base * 0.3 + Vector3(0.0, r_base * 1.5, 0.0),
			out * r_base * 1.25 + Vector3(0.0, r_base * 0.5, 0.0) + side * 0.3,
			out * reach * 0.6 + Vector3(0.0, r_base * 0.12, 0.0) + side,
			out * reach + Vector3(0.0, -0.12, 0.0) + side * 1.6])
		_tube(bark, pts, PackedFloat32Array([r_base * 0.55, r_base * 0.4, r_base * 0.24, r_base * 0.1]), 5, [0.0, 0.0], [0.0, 0.0], 0.0, 0.0)


## Galho de 1º nível de `from` a `tip`, com `n2` galhos de 2º nível e um tufo em cada ponta.
static func _limb(bark: Dictionary, leaf: Dictionary, rng: RandomNumberGenerator, from: Vector3, tip: Vector3, radius: float,
		p1: float, crown_c: Vector3, crown_r: Vector3, n2: int, tuft_r: float, tuft_shape: Vector3, twig_len: float) -> void:
	var span := tip - from
	var sag := Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.1, 0.45), rng.randf_range(-0.2, 0.2)) * span.length() * 0.3
	var pts := PackedVector3Array([from, from + span * 0.35 + sag, from + span * 0.7 + sag * 0.7, tip])
	var radii := PackedFloat32Array([radius, radius * 0.7, radius * 0.45, radius * 0.2])
	_tube(bark, pts, radii, 6, [0.0, 0.5], [0.0, 0.0], p1, 0.0)
	_tuft(leaf, rng, tip, tuft_shape * tuft_r * rng.randf_range(0.95, 1.2), crown_c, crown_r, p1, rng.randf(), 0.5)
	var dir := span.normalized()
	for k in n2:
		var t := lerpf(0.45, 0.85, (k + rng.randf()) / n2)
		var start := _polyline(pts, t)
		# abre para fora da copa, desviando do galho pai
		var outward := ((start - crown_c) / crown_r).normalized()
		var swing := dir.cross(Vector3.UP).normalized() * (1.0 if (k % 2) == 0 else -1.0)
		var twig_dir := (outward * 0.9 + swing * 0.8 + dir * 0.4 + Vector3(0.0, rng.randf_range(-0.1, 0.5), 0.0)).normalized()
		var twig_tip := start + twig_dir * twig_len * rng.randf_range(0.8, 1.25)
		var p2 := rng.randf()
		var r2 := maxf(radius * 0.32, 0.02)
		_tube(bark, PackedVector3Array([start, start.lerp(twig_tip, 0.5) + Vector3(0.0, 0.08 * twig_len, 0.0), twig_tip]),
			PackedFloat32Array([r2, r2 * 0.65, r2 * 0.25]), 4, [0.5 * t, 0.5], [0.0, 0.5], p1, p2)
		_tuft(leaf, rng, twig_tip, tuft_shape * tuft_r * rng.randf_range(0.8, 1.05), crown_c, crown_r, p1, p2, 0.5)


static func _polyline(pts: PackedVector3Array, t: float) -> Vector3:
	var s := t * (pts.size() - 1)
	var i := mini(int(s), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], s - i)


## Tubo ao longo de uma linha quebrada. `w1`/`w2` = pesos de balanço no começo e no fim;
## `roots` > 0 alarga a base em nervuras (só o tronco usa).
static func _tube(d: Dictionary, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int, w1: Array, w2: Array,
		p1: float, p2: float, roots: int = 0, root_phase: float = 0.0) -> void:
	var base: int = d.v.size()
	var n := pts.size()
	var along := 0.0
	var u := Vector3.ZERO
	for i in n:
		var tangent := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if i == 0:
			u = tangent.cross(Vector3.RIGHT if absf(tangent.x) < 0.9 else Vector3.FORWARD).normalized()
		else:
			# transporta o quadro do anel anterior: o tubo não torce
			u = (u - tangent * u.dot(tangent)).normalized()
		var v := tangent.cross(u).normalized()
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var f := float(i) / float(n - 1)
		for s in sides + 1:
			var a := TAU * s / sides
			var radial := u * cos(a) + v * sin(a)
			var r := radii[i]
			if roots > 0:
				# nervuras da base: somem em ~0,6 m de altura
				var rib := 0.5 + 0.5 * cos(a * roots + root_phase)
				r *= 1.0 + 1.1 * rib * rib * exp(-maxf(pts[i].y, 0.0) / 0.45)
			var p := pts[i] + radial * r
			d.v.append(p)
			d.n.append(radial)
			d.uv.append(Vector2(float(s) / sides, along))
			d.uv2.append(Vector2(clampf(p.y / H, 0.0, 1.0), lerpf(w1[0], w1[1], f)))
			d.c.append(Color(p1, lerpf(w2[0], w2[1], f), p2, 1.0))
	var ring := sides + 1
	for i in n - 1:
		for s in sides:
			var a0 := base + i * ring + s
			var a1 := a0 + 1
			var b0 := a0 + ring
			var b1 := b0 + 1
			d.i.append_array(PackedInt32Array([a0, b0, a1, a1, b0, b1]))


## Tufo de folhagem: icosfera de 80 triângulos amassada, em elipsoide de raios `radii`.
static func _tuft(d: Dictionary, rng: RandomNumberGenerator, center: Vector3, radii: Vector3, crown_c: Vector3, crown_r: Vector3,
		p1: float, p2: float, w2: float, satellites: int = 2) -> void:
	_ensure_ico()
	var base: int = d.v.size()
	var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
	var tone := rng.randf()
	radii.y *= 0.82
	for dir in _ico_dirs:
		var bump := rng.randf_range(0.74, 1.22)
		var local := (basis * dir) * bump
		var p := center + local * radii
		var rel := (p - crown_c) / crown_r
		# normal: metade a do tufo, metade a da copa inteira (a luz enxerga um volume só)
		var normal := ((basis * dir) * 0.55 + rel.normalized() * 0.45).normalized()
		d.v.append(p)
		d.n.append(normal)
		d.uv.append(Vector2(clampf(rel.length(), 0.0, 1.0), tone))
		d.uv2.append(Vector2(clampf(p.y / H, 0.0, 1.0), 0.5))
		d.c.append(Color(p1, w2, p2, 1.0))
	for k in _ico_faces:
		d.i.append(base + k)
	# ramos menores espetados no tufo (icosaedros de 20 faces): quebram o contorno de bola
	for k in satellites:
		var out := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.35, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var sat_c := center + out * radii * rng.randf_range(0.78, 0.98)
		var sat_r := radii * rng.randf_range(0.36, 0.5)
		var sat_basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		var sat_base: int = d.v.size()
		var sat_tone := clampf(tone + rng.randf_range(-0.25, 0.35), 0.0, 1.0)
		for j in 12:
			var dir := sat_basis * _ico_dirs[j]
			var p := sat_c + dir * sat_r * rng.randf_range(0.75, 1.25)
			var rel := (p - crown_c) / crown_r
			d.v.append(p)
			d.n.append((dir * 0.5 + out * 0.25 + rel.normalized() * 0.25).normalized())
			d.uv.append(Vector2(clampf(rel.length(), 0.0, 1.0), sat_tone))
			d.uv2.append(Vector2(clampf(p.y / H, 0.0, 1.0), 0.5))
			d.c.append(Color(p1, w2 * 1.3, p2, 1.0))
		for j in _ico_base_faces:
			d.i.append(sat_base + j)


## Saia de ramos de conífera: cone de `segments` gomos, borda em zigue-zague e caída.
static func _skirt(d: Dictionary, rng: RandomNumberGenerator, at: Vector3, height: float, radius: float, segments: int,
		crown_c: Vector3, crown_r: Vector3, p1: float, w2: float) -> void:
	var base: int = d.v.size()
	var tone := rng.randf()
	var spin := rng.randf() * TAU
	# três anéis (topo, meio, borda) e o anel de baixo, que fecha a saia por dentro
	var rings := [[0.06, 1.0], [0.55, 0.42], [1.0, 0.0], [0.3, 0.18]]
	for ri in rings.size():
		for s in segments + 1:
			var a := spin + TAU * s / segments
			var k := s % segments
			var jag := 1.0
			var drop := 0.0
			if ri == 2:
				# pontas alternadas: uma sai e cai, a seguinte recua
				jag = (1.12 if (k % 2) == 0 else 0.78) * (0.9 + 0.2 * _hash(k * 7.3 + tone * 91.0))
				drop = -0.22 * height * _hash(k * 3.1 + tone * 57.0)
			elif ri == 1:
				jag = 0.92 + 0.16 * _hash(k * 5.7 + tone * 13.0)
			var rr: float = radius * rings[ri][0] * jag
			var p := at + Vector3(cos(a) * rr, height * rings[ri][1] + drop, sin(a) * rr)
			var slope := Vector3(cos(a) * height, radius, sin(a) * height).normalized()
			if ri == 3:
				slope = Vector3(cos(a) * 0.3, -1.0, sin(a) * 0.3).normalized()
			var rel := (p - crown_c) / crown_r
			d.v.append(p)
			d.n.append(slope)
			d.uv.append(Vector2(clampf(0.35 + 0.65 * float(rings[ri][0]), 0.0, 1.0) if ri < 3 else 0.15, tone))
			d.uv2.append(Vector2(clampf(p.y / H, 0.0, 1.0), 0.5 * minf(1.0, float(rings[ri][0]) * 2.0)))
			d.c.append(Color(p1, w2 * float(rings[ri][0]) if ri < 3 else 0.0, _hash(k * 1.7 + tone * 31.0), 1.0))
	var ring := segments + 1
	for ri in rings.size() - 1:
		for s in segments:
			var a0 := base + ri * ring + s
			var a1 := a0 + 1
			var b0 := a0 + ring
			var b1 := b0 + 1
			d.i.append_array(PackedInt32Array([a0, a1, b0, a1, b1, b0]))


static func _hash(x: float) -> float:
	return fposmod(sin(x * 12.9898) * 43758.5453, 1.0)


## Icosfera de uma subdivisão: 42 direções, 80 faces. Feita uma vez.
static func _ensure_ico() -> void:
	if not _ico_dirs.is_empty():
		return
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	# o icosaedro sem subdividir (as 12 primeiras direções), com a frente no sentido horário
	for f in range(0, faces.size(), 3):
		_ico_base_faces.append_array(PackedInt32Array([faces[f], faces[f + 2], faces[f + 1]]))
	var mid := {}
	var out := PackedInt32Array()
	for f in range(0, faces.size(), 3):
		var tri := [faces[f], faces[f + 1], faces[f + 2]]
		var m := []
		for e in 3:
			var a: int = tri[e]
			var b: int = tri[(e + 1) % 3]
			var key := mini(a, b) * 64 + maxi(a, b)
			if not mid.has(key):
				verts.append(((verts[a] + verts[b]) * 0.5).normalized())
				mid[key] = verts.size() - 1
			m.append(mid[key])
		# o Godot desenha a frente no sentido horário: inverte a ordem do icosaedro
		for tri_out: Array in [[tri[0], m[2], m[0]], [tri[1], m[0], m[1]], [tri[2], m[1], m[2]], [m[0], m[2], m[1]]]:
			out.append_array(PackedInt32Array(tri_out))
	_ico_dirs = PackedVector3Array(verts)
	_ico_faces = out
