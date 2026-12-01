class_name PowerLines
extends Node3D
## Cabos entre postes vizinhos: quatro fios por vão, com catenária e balanço no shader
## (shaders/spatial/cable.gdshader, que tem as fórmulas). Sem corpo rígido nem colisão.
##
## Um vão arrebenta quando um dos seus dois postes deixa de estar preso: o fio solta
## daquele lado e fica pendurado no outro; quando o segundo poste cai, o fio some.

const SHADER := preload("res://shaders/spatial/cable.gdshader")
## postes mais afastados que isto não são ligados (o cruzamento das ruas e os vazios)
const MAX_SPAN := 60.0
const SEGMENTS := 24
## altura do topo dos isoladores (m) e a posição deles ao longo da cruzeta: os mesmos
## números de Village._pole
const ATTACH_HEIGHT := 8.62
const OFFSETS: Array[float] = [-0.95, -0.35, 0.35, 0.95]
## segundos da queda do fio e do sumiço
const FALL_TIME := 1.6
const FADE_TIME := 1.2

var spans: Array[Dictionary] = []
## vãos que já arrebentaram (para o HUD e para a linha WORLD)
var broken := 0

var _mesh: ArrayMesh
var _material: ShaderMaterial


func _init() -> void:
	name = "PowerLines"
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_mesh = _build_mesh()


## `poles`: lista de Village.poles ({"piece", "pos", "line"}), na ordem de cada linha.
func build(poles: Array[Dictionary]) -> void:
	for child in get_children():
		child.queue_free()
	spans.clear()
	broken = 0
	for i in poles.size() - 1:
		var a: Dictionary = poles[i]
		var b: Dictionary = poles[i + 1]
		if a.line != b.line:
			continue
		var pa: Vector3 = a.pos
		var pb: Vector3 = b.pos
		if pa.distance_to(pb) > MAX_SPAN:
			continue
		var instance := MeshInstance3D.new()
		instance.mesh = _mesh
		instance.material_override = _material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var top_a := pa + Vector3(0.0, ATTACH_HEIGHT, 0.0)
		var top_b := pb + Vector3(0.0, ATTACH_HEIGHT, 0.0)
		instance.set_instance_shader_parameter(&"span_a", top_a)
		instance.set_instance_shader_parameter(&"span_b", top_b)
		instance.set_instance_shader_parameter(&"snap", Vector3.ZERO)
		# a malha não tem posição própria (sai do shader): a caixa de visibilidade é a do vão
		instance.custom_aabb = AABB(pa, Vector3.ZERO).expand(pb).expand(top_a).expand(top_b).grow(8.0)
		add_child(instance)
		spans.append({"a": a.piece, "b": b.piece, "node": instance, "shape": 0, "age": 0.0, "fade": 0.0, "done": false})


## Uma vez por frame; `dt` já vem com a câmera lenta aplicada (0 em pausa).
func update(dt: float) -> void:
	for s in spans:
		if s.done:
			continue
		var a_up: bool = (s.a as Piece).attached
		var b_up: bool = (s.b as Piece).attached
		if s.shape == 0:
			if a_up and b_up:
				continue
			# solta do lado do poste que caiu (se foram os dois juntos, tanto faz o lado)
			s.shape = 1 if not a_up else 2
			broken += 1
		if dt <= 0.0:
			continue
		var falling: bool = s.age < FALL_TIME + 0.1
		s.age += dt
		var gone := not a_up and not b_up
		if gone:
			s.fade = minf(s.fade + dt / FADE_TIME, 1.0)
		if not falling and not gone:
			continue
		var node: MeshInstance3D = s.node
		node.set_instance_shader_parameter(&"snap", Vector3(s.shape, s.age, s.fade))
		if s.fade >= 1.0:
			node.visible = false
			s.done = true


## Quatro fitas de SEGMENTS trechos. UV = (t ao longo do vão, lado da fita), UV2.x = posição
## do isolador na cruzeta (m). Os vértices ficam na origem: o shader põe cada um no lugar.
func _build_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	for offset in OFFSETS:
		var base := vertices.size()
		for i in SEGMENTS + 1:
			for side: float in [-1.0, 1.0]:
				vertices.append(Vector3.ZERO)
				uvs.append(Vector2(float(i) / SEGMENTS, side))
				uv2s.append(Vector2(offset, 0.0))
		for i in SEGMENTS:
			var k := base + i * 2
			indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
