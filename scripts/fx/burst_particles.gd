class_name BurstParticles
extends GPUParticles3D
## Lascas, telhas e folhas que saem quando uma peça se solta. Mesmo shader de
## partícula da poeira (seguem o vento da simulação), mas nascem em "eventos": a CPU
## reserva uma faixa de índices para cada evento e o shader renasce essas partículas
## no ponto pedido. Até 8 eventos por frame; o resto espera o frame seguinte.

const PROCESS_SHADER := preload("res://shaders/particles/debris.gdshader")
const DRAW_SHADER := preload("res://shaders/spatial/debris_draw.gdshader")
const MAX_EVENTS := 8

var _material: ShaderMaterial
var _seed := 0
var _cursor := 0
var _queue: Array[Dictionary] = []


static func make_process_material(burst: int, count: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PROCESS_SHADER
	m.set_shader_parameter("box_min", SimConfig.BOX_MIN)
	m.set_shader_parameter("box_size", SimConfig.BOX_SIZE)
	m.set_shader_parameter("burst", burst)
	m.set_shader_parameter("amount", count)
	return m


## Atlas dos detritos (folhas, lascas, telha, revestimento, papel, vidro, terra...), gerado
## por tools/gen_debris_atlas.py. As células e as categorias estão em DebrisSprites.
const ATLAS := "res://assets/textures/debris_atlas.png"


static func make_quad() -> QuadMesh:
	var draw := ShaderMaterial.new()
	draw.shader = DRAW_SHADER
	if ResourceLoader.exists(ATLAS):
		draw.set_shader_parameter("atlas", load(ATLAS))
		draw.set_shader_parameter("has_atlas", true)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = draw
	return quad


static func configure(p: GPUParticles3D) -> void:
	p.lifetime = 1.0e6
	p.explosiveness = 1.0
	p.randomness = 0.0
	p.one_shot = false
	p.fixed_fps = 0
	p.interpolate = false
	p.fract_delta = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-400, -4, -400), Vector3(800, 500, 800))
	p.emitting = true


func setup(quality: Dictionary) -> void:
	name = "Bursts"
	amount = int(quality.leaves)
	_material = make_process_material(1, amount)
	process_material = _material
	draw_pass_1 = make_quad()
	configure(self)


## Liga o campo de velocidade (Texture3DRD) nos dois sistemas.
static func bind_wind(p: GPUParticles3D, vel: Texture3DRD) -> void:
	(p.process_material as ShaderMaterial).set_shader_parameter("vel_tex", vel)


## `color` tinge o que a célula deixa tingir (tinta, telha, folha verde); `cat` é a categoria
## (DebrisSprites.Cat), que escolhe as formas.
func emit(position: Vector3, velocity: Vector3, color: Color, count: int, radius: float, cat: int) -> void:
	if _queue.size() < 64:
		_queue.append({"pos": position, "vel": velocity, "color": DebrisSprites.color(color, cat), "count": count, "radius": radius})


func update(sim_dt: float) -> void:
	_seed = (_seed + 104729) % 1000003
	_material.set_shader_parameter("sim_dt", sim_dt)
	_material.set_shader_parameter("frame_seed", _seed)
	if sim_dt <= 0.0:
		_material.set_shader_parameter("event_count", 0)
		return
	var n := mini(_queue.size(), MAX_EVENTS)
	var pos: Array[Vector4] = []
	var vel: Array[Vector4] = []
	var col: Array[Vector4] = []
	var ranges: Array[Vector2i] = []
	for i in MAX_EVENTS:
		if i < n:
			var e: Dictionary = _queue[i]
			var p: Vector3 = e.pos
			var v: Vector3 = e.vel
			var c: Color = e.color
			pos.append(Vector4(p.x, p.y, p.z, e.radius))
			vel.append(Vector4(v.x, v.y, v.z, 0.0))
			# alpha: categoria (DebrisSprites.code)
			col.append(Vector4(c.r, c.g, c.b, c.a))
			ranges.append(Vector2i(_cursor, e.count))
			_cursor = (_cursor + int(e.count)) % amount
		else:
			pos.append(Vector4.ZERO)
			vel.append(Vector4.ZERO)
			col.append(Vector4.ZERO)
			ranges.append(Vector2i.ZERO)
	_queue = _queue.slice(n)
	_material.set_shader_parameter("event_count", n)
	_material.set_shader_parameter("event_pos", pos)
	_material.set_shader_parameter("event_vel", vel)
	_material.set_shader_parameter("event_color", col)
	_material.set_shader_parameter("event_range", ranges)
