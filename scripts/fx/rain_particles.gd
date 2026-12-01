class_name RainParticles
extends Node3D
## Chuva e granizo levados pelo vento: dois GPUParticles3D com shader próprio
## (shaders/particles/rain.gdshader), num volume que acompanha a câmera.
##
## Também é quem decide o "tempo": quanto chove em cada lugar, se há granizo e quanto o
## chão já molhou (uniform global `rain_wet`, lido pelo ground.gdshader). O som da chuva
## lê `rate_at_camera`.

const PROCESS_SHADER := preload("res://shaders/particles/rain.gdshader")
const DRAW_SHADER := preload("res://shaders/spatial/rain_draw.gdshader")
## meia-caixa do volume de chuva em volta da câmera (m)
const VOLUME_HALF := Vector3(36.0, 24.0, 36.0)
## Chuva de fundo de um tornado, longe do funil (fração da chuva cheia) e raio do reforço
## em volta dele, em raios do núcleo (com um mínimo em metros). Estimativas: o tornado
## clássico fica na borda da cortina de chuva da supercélula.
const TORNADO_BASE := 0.3
const STORM_RADIUS_K := 6.0
const STORM_RADIUS_MIN := 120.0
## segundos de chuva cheia para o chão ficar encharcado, e para secar depois (estimativas)
const WET_TIME := 9.0
const DRY_TIME := 180.0

## multiplicador do usuário (painel de ajustes, --rain=X): 0 desliga a chuva
var rain_gain := 1.0
## granizo: -1 = episódios automáticos; 0..1 = fixo (painel, --hail=X)
var hail_override := -1.0

## leitura para o som, o HUD e o chão
var rate_at_camera := 0.0
var hail_at_camera := 0.0
var wetness := 0.0

var _rain: GPUParticles3D
var _hail: GPUParticles3D
var _rain_mat: ShaderMaterial
var _hail_mat: ShaderMaterial
var _rain_draw: ShaderMaterial
var _hail_draw: ShaderMaterial
var _seed := 0
var _last_cam := Vector3.ZERO
var _has_cam := false
var _time := 0.0


func setup(quality: Dictionary, vel: Texture3DRD) -> void:
	name = "Rain"
	_rain = _make_system("Drops", int(quality.rain), 0)
	_hail = _make_system("Hail", int(quality.hail), 1)
	_rain_mat = _rain.process_material
	_hail_mat = _hail.process_material
	_rain_draw = (_rain.draw_pass_1 as QuadMesh).material
	_hail_draw = (_hail.draw_pass_1 as QuadMesh).material
	_hail_draw.set_shader_parameter("solid", 1.0)
	_hail_draw.set_shader_parameter("tint", Color(0.92, 0.95, 1.0))
	_hail_draw.set_shader_parameter("brightness", 0.9)
	for m: ShaderMaterial in [_rain_mat, _hail_mat]:
		m.set_shader_parameter("vel_tex", vel)
		m.set_shader_parameter("box_min", SimConfig.BOX_MIN)
		m.set_shader_parameter("box_size", SimConfig.BOX_SIZE)
		m.set_shader_parameter("volume_half", VOLUME_HALF)


func _make_system(system_name: String, count: int, hail: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = system_name
	var process := ShaderMaterial.new()
	process.shader = PROCESS_SHADER
	process.set_shader_parameter("hail", hail)
	p.process_material = process
	var draw := ShaderMaterial.new()
	draw.shader = DRAW_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = draw
	p.draw_pass_1 = quad
	p.amount = maxi(count, 1)
	BurstParticles.configure(p)
	# o volume anda com a câmera: a caixa de visibilidade cobre o mundo todo
	p.visibility_aabb = AABB(Vector3(-2000, -10, -2000), Vector3(4000, 600, 4000))
	add_child(p)
	return p


## Fração das gotas e pedras desenhadas (governador de qualidade). Só o desenho: quanto
## chove (som, chão molhado) não muda.
func set_fraction(fraction: float) -> void:
	for m: ShaderMaterial in [_rain_mat, _hail_mat]:
		m.set_shader_parameter("draw_fraction", clampf(fraction, 0.0, 1.0))


## Intensidade da chuva (0..1) num ponto do chão, pelas mesmas contas do shader.
func rate_at(p: Vector3, model: TornadoModel) -> float:
	var a := _amounts(model)
	var d := Vector2(p.x - model.center.x, p.z - model.center.z)
	return clampf(a.x + a.y * exp(-d.length_squared() / (a.z * a.z)), 0.0, 1.0)


## x = fundo · y = reforço em volta da tempestade · z = raio do reforço (m)
func _amounts(model: TornadoModel) -> Vector3:
	var grow := model.intensity
	if model.mode == 1:
		# furacão: chove em todo lugar, mais forte quanto mais forte o vento (categoria 1 já é chuva cheia)
		return Vector3(clampf(model.ambient.length() / 38.0, 0.5, 1.0) * grow * rain_gain, 0.0, 1.0)
	var radius := maxf(model.core_radius * STORM_RADIUS_K, STORM_RADIUS_MIN)
	return Vector3(TORNADO_BASE * grow * rain_gain, (1.0 - TORNADO_BASE) * grow * rain_gain, radius)


## Granizo (0..1): episódios de ~20 s a cada minuto e pouco, só no modo tornado (a pedra
## cai na corrente descendente ao lado do tornado; em furacão é raro).
func hail_level(model: TornadoModel) -> float:
	if hail_override >= 0.0:
		return hail_override
	if model.mode == 1:
		return 0.0
	var wave := sin(_time * 0.083 + 0.9) * 0.6 + sin(_time * 0.031 + 2.0) * 0.4
	return smoothstep(0.45, 0.8, wave) * model.intensity


func update(sim_dt: float, delta: float, model: TornadoModel, camera: Camera3D, flash: float) -> void:
	_time += sim_dt
	_seed = (_seed + 15485863) % 1000003
	var cam := camera.global_position
	var cam_vel := Vector3.ZERO
	if _has_cam and delta > 0.0:
		cam_vel = ((cam - _last_cam) / delta).limit_length(60.0)
	_last_cam = cam
	_has_cam = true
	# o volume fica um pouco à frente da câmera e nunca afunda no chão
	var fwd := -camera.global_basis.z
	var center := cam + Vector3(fwd.x, 0.0, fwd.z) * (VOLUME_HALF.x * 0.45)
	center.y = maxf(cam.y + 4.0, VOLUME_HALF.y)

	var a := _amounts(model)
	var hail := hail_level(model)
	_rain.visible = a.x + a.y > 0.001
	_hail.visible = hail > 0.001
	for m: ShaderMaterial in [_rain_mat, _hail_mat]:
		m.set_shader_parameter("sim_dt", sim_dt)
		m.set_shader_parameter("frame_seed", _seed)
		m.set_shader_parameter("cam_pos", cam)
		m.set_shader_parameter("cam_vel", cam_vel)
		m.set_shader_parameter("volume_center", center)
		m.set_shader_parameter("storm_center", model.center)
		m.set_shader_parameter("storm_radius", a.z)
		m.set_shader_parameter("ambient", model.ambient)
		m.set_shader_parameter("translation", model.translation)
		m.set_shader_parameter("storm_mode", float(model.mode))
		m.set_shader_parameter("vmax", model.vmax)
		m.set_shader_parameter("core_radius", model.core_radius)
		m.set_shader_parameter("hand", model.hand)
		m.set_shader_parameter("intensity", model.intensity)
		m.set_shader_parameter("bl_delta", model.bl_delta)
		m.set_shader_parameter("roughness_z0", model.roughness)
	_rain_mat.set_shader_parameter("amount_base", a.x)
	_rain_mat.set_shader_parameter("amount_storm", a.y)
	# o granizo cai numa faixa larga em volta da tempestade (250 m: estimativa)
	_hail_mat.set_shader_parameter("amount_base", 0.0)
	_hail_mat.set_shader_parameter("amount_storm", hail)
	_hail_mat.set_shader_parameter("storm_radius", 250.0)
	_rain_draw.set_shader_parameter("flash", flash)
	_hail_draw.set_shader_parameter("flash", flash)

	rate_at_camera = rate_at(cam, model)
	var hd := Vector2(cam.x - model.center.x, cam.z - model.center.z)
	hail_at_camera = hail * exp(-hd.length_squared() / (250.0 * 250.0))
	# chão: molha na proporção da chuva (a do vilarejo, no centro da cena) e seca devagar
	var town := rate_at(Vector3.ZERO, model)
	if sim_dt > 0.0:
		wetness = clampf(wetness + (town / WET_TIME - (1.0 - town) / DRY_TIME) * sim_dt, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"rain_wet", wetness)
