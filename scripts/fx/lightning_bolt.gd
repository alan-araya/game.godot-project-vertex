class_name LightningBolt
extends MeshInstance3D
## O raio visível: uma linha quebrada e ramificada, gerada em código a cada descarga
## (deslocamento do ponto médio, 6 níveis no canal e 4 nos ramos), da base da nuvem ao
## chão ou de nuvem a nuvem. Fica aceso ~0,15 s em 2 ou 3 pulsos (as descargas de
## retorno). O main usa `energy` para o clarão e `distance` para atrasar o trovão.

const SHADER := preload("res://shaders/spatial/bolt.gdshader")
## distância da descarga à câmera (m)
const MIN_DISTANCE := 150.0
const MAX_DISTANCE := 600.0
## fração das descargas que vão ao chão (o resto fica entre nuvens)
const GROUND_SHARE := 0.7
## queda de cada pulso (s): o canal apaga em poucos centésimos
const PULSE_DECAY := 0.022

## brilho agora (0..1) e dados da última descarga
var energy := 0.0
var distance := 0.0
var top := Vector3.ZERO
var bottom := Vector3.ZERO
var to_ground := true
## depuração (--lightning-hold=S): segura o raio aceso por S segundos
var hold := 0.0

var _material: ShaderMaterial
var _age := 1.0e9
var _pulses: Array[Vector2] = []   # x = instante (s) · y = força
var _points := PackedVector3Array()
var _tangents := PackedVector3Array()
var _uvs := PackedVector2Array()
var _uv2s := PackedVector2Array()
var _indices := PackedInt32Array()


func _init() -> void:
	name = "LightningBolt"
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## Nova descarga em volta de `around`. `bearing` (rad) e `range_m` negativos = sorteados.
func strike(rng: RandomNumberGenerator, around: Vector3, cloud_base: float, bearing: float = -1.0, range_m: float = -1.0) -> void:
	if bearing < 0.0:
		bearing = rng.randf() * TAU
	if range_m < 0.0:
		range_m = rng.randf_range(MIN_DISTANCE, MAX_DISTANCE)
	distance = range_m
	var foot := Vector3(around.x + cos(bearing) * range_m, 0.0, around.z + sin(bearing) * range_m)
	to_ground = rng.randf() < GROUND_SHARE
	if to_ground:
		# sai de dentro da nuvem, um pouco deslocado do ponto onde toca o chão
		top = foot + Vector3(rng.randf_range(-70.0, 70.0), cloud_base + rng.randf_range(10.0, 40.0), rng.randf_range(-70.0, 70.0))
		bottom = foot
	else:
		# de nuvem a nuvem: quase horizontal, rente à base (meio escondido nela)
		var along := Vector3(-sin(bearing), 0.0, cos(bearing)) * rng.randf_range(120.0, 260.0)
		var mid := foot + Vector3(0.0, cloud_base + rng.randf_range(-25.0, 5.0), 0.0)
		top = mid - along + Vector3(0.0, rng.randf_range(0.0, 30.0), 0.0)
		bottom = mid + along + Vector3(0.0, rng.randf_range(-20.0, 20.0), 0.0)

	_points.clear()
	_tangents.clear()
	_uvs.clear()
	_uv2s.clear()
	_indices.clear()
	var channel := _fractal(rng, top, bottom, 6, 0.16)
	_ribbon(channel, 1.0, 1.0)
	# ramos: saem do canal para baixo e para fora, mais fracos; alguns se dividem de novo
	var branches := rng.randi_range(4, 8) if to_ground else rng.randi_range(2, 4)
	for b in branches:
		var at := rng.randi_range(4, channel.size() - 12)
		var start := channel[at]
		var dir := (channel[at + 3] - start).normalized()
		var out := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.9, 0.1), rng.randf_range(-1.0, 1.0)).normalized()
		var length := start.distance_to(bottom) * rng.randf_range(0.18, 0.5)
		var tip := start + (dir * 0.6 + out * 0.8).normalized() * length
		tip.y = maxf(tip.y, 4.0)
		var branch := _fractal(rng, start, tip, 4, 0.2)
		_ribbon(branch, 0.4, 0.5)
		if rng.randf() < 0.5:
			var from := branch[branch.size() >> 1]
			var twig_tip := from + (tip - start).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9)) * 0.45
			twig_tip.y = maxf(twig_tip.y, 4.0)
			_ribbon(_fractal(rng, from, twig_tip, 3, 0.2), 0.22, 0.35)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _tangents
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2s
	arrays[Mesh.ARRAY_INDEX] = _indices
	var built := ArrayMesh.new()
	built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = built
	# a fita é alargada no shader: folga na caixa de visibilidade
	custom_aabb = built.get_aabb().grow(6.0)

	# 2 ou 3 pulsos em ~0,12 s (descargas de retorno; o intervalo real é de 40 a 60 ms)
	_pulses = [Vector2(0.0, 1.0), Vector2(rng.randf_range(0.045, 0.06), rng.randf_range(0.5, 0.8))]
	if rng.randf() < 0.6:
		_pulses.append(Vector2(rng.randf_range(0.095, 0.115), rng.randf_range(0.6, 1.0)))
	_age = 0.0
	visible = true


## Linha quebrada de `a` a `b`: cada nível insere o ponto médio de cada trecho, deslocado
## de lado por uma fração do comprimento do trecho.
static func _fractal(rng: RandomNumberGenerator, a: Vector3, b: Vector3, levels: int, jitter: float) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	for level in levels:
		var next := PackedVector3Array()
		next.resize(pts.size() * 2 - 1)
		for i in pts.size() - 1:
			var p := pts[i]
			var q := pts[i + 1]
			var seg := q - p
			var length := seg.length()
			var side := seg.cross(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)))
			if side.length_squared() > 1.0e-6:
				side = side.normalized()
			next[i * 2] = p
			next[i * 2 + 1] = (p + q) * 0.5 + side * (length * jitter * rng.randf_range(0.3, 1.0))
		next[next.size() - 1] = pts[pts.size() - 1]
		pts = next
	return pts


## Acrescenta uma fita (dois vértices por ponto) às listas da malha. A ponta afina.
func _ribbon(pts: PackedVector3Array, glow: float, width: float) -> void:
	var base := _points.size()
	var n := pts.size()
	for i in n:
		var tangent := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var taper := 1.0 if width >= 1.0 else lerpf(1.0, 0.35, float(i) / float(n - 1))
		for s: float in [-1.0, 1.0]:
			_points.append(pts[i])
			_tangents.append(tangent)
			_uvs.append(Vector2(s, glow))
			_uv2s.append(Vector2(width * taper, 0.0))
	for i in n - 1:
		var k := base + i * 2
		_indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))


## Uma vez por frame. Devolve o brilho (0..1).
func update(delta: float) -> float:
	if not visible:
		energy = 0.0
		return 0.0
	_age += delta
	var e := 0.0
	for p in _pulses:
		if _age >= p.x:
			e += p.y * exp(-(_age - p.x) / PULSE_DECAY)
	if _age < hold:
		e = maxf(e, 0.6)
	energy = minf(e, 1.0)
	_material.set_shader_parameter("energy", energy)
	if energy < 0.004 and _age > 0.14:
		visible = false
		energy = 0.0
	return energy


## Ponto do canal de onde vem a luz do clarão.
func light_point() -> Vector3:
	return top.lerp(bottom, 0.35)
