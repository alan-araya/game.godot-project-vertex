class_name WorldEnv
extends RefCounted
## Céu de tempestade, luz e chão. Tudo montado em código.
##
## A luz vem baixa, do lado onde o céu está aberto (a faixa clara do horizonte atrás
## da tempestade): é o que desenha a silhueta escura do funil. O sol direto quase não
## passa pela camada de nuvem, então o ambiente manda mais que a luz direcional.

const GROUND_SHADER := preload("res://shaders/spatial/ground.gdshader")
const SKY_SHADER := preload("res://shaders/sky/storm_sky.gdshader")
## O plano do chão vai além do plano distante da câmera (3 km): quem o faz sumir é a
## névoa do volume (atmosphere() em inc/volume_common.glslinc), não a borda da malha.
const GROUND_SIZE := 9000.0

## As mesmas cores que o raymarch usa (WindVolumeEffect.sun_color / sky_color /
## fog_color): a cena e o volume têm de parecer iluminados pelo mesmo céu.
const SUN_COLOR := Color(1.0, 0.86, 0.68)
const SKY_COLOR := Color(0.42, 0.47, 0.5)
const FOG_COLOR := Color(0.4, 0.43, 0.44)
## Ganho HDR da faixa clara do horizonte do lado do sol (céu e névoa distante): ela tem de
## ser o elemento mais brilhante do quadro, 8 a 25 vezes a base da nuvem (guia, §3.7).
const HORIZON_GAIN := 2.6

var environment: Environment
var sun: DirectionalLight3D
var ground: StaticBody3D
var flash_light: DirectionalLight3D
var _overcast := false


func setup(root: Node3D, world_environment: WorldEnvironment) -> void:
	# ---- céu -----------------------------------------------------------
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("sun_dir", SimConfig.SUN_DIR.normalized())
	sky_material.set_shader_parameter("sun_color", SUN_COLOR)
	sky_material.set_shader_parameter("horizon_cool", FOG_COLOR)
	sky_material.set_shader_parameter("horizon_warm", Color(0.98, 0.86, 0.68) * HORIZON_GAIN)
	var sky := Sky.new()
	sky.sky_material = sky_material
	# Modo REALTIME (pede radiância de 256). O céu não muda no tempo, mas no modo QUALITY
	# o cálculo da radiância custa um engasgo de ~0,45 s na partida; medido, o REALTIME
	# não custa fps a mais.
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Metade da luz ambiente vem do céu desenhado (quente do lado do sol) e metade de uma
	# cor fixa: a luz difusa da camada de nuvem, que o shader de céu não tem.
	environment.ambient_light_sky_contribution = 0.5
	environment.ambient_light_color = SKY_COLOR.lightened(0.25)
	environment.ambient_light_energy = 1.7
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	# A névoa de distância é a do volume (WindVolumeEffect: a mesma função para a cena, o céu
	# e a nuvem, que é o que fecha o horizonte sem emenda). A do Environment só liga com
	# `--no-volume` (main.gd), para a cena não ficar sem névoa nenhuma.
	environment.fog_enabled = false
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = FOG_COLOR
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.0
	# a distância puxa para a cor do céu naquela direção: quente para o lado do sol
	environment.fog_aerial_perspective = 0.4
	environment.fog_sun_scatter = 0.12
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	environment.glow_bloom = 0.02
	# oclusão de ambiente: o sol direto é fraco, então é ela que assenta as casas no chão
	environment.ssao_enabled = true
	environment.ssao_radius = 1.8
	environment.ssao_intensity = 1.8
	environment.ssao_power = 1.4
	environment.ssao_light_affect = 0.12
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 0.94
	# SSIL e SDFGI ficam desligados: medidos no preset high com o tornado sobre o vilarejo,
	# custam ~12% e ~25% de fps, e o SDFGI não acompanha peças que voam.
	world_environment.environment = environment

	# ---- luz -------------------------------------------------------------
	# Sol baixo (19° acima do horizonte), passando por baixo da camada de nuvem.
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	root.add_child(sun)
	sun.look_at_from_position(SimConfig.SUN_DIR * 100.0, Vector3.ZERO, Vector3.UP)
	sun.light_color = SUN_COLOR
	sun.light_energy = 1.45
	sun.light_angular_distance = 0.0
	sun.shadow_enabled = true
	# 4 cascatas até 340 m (o vilarejo tem ~250 m e a câmera larga fica a ~230 m do
	# centro). As duas primeiras são curtas: é nelas que se vê a sombra das ripas, das
	# cercas e das folhas de perto.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 340.0
	sun.directional_shadow_split_1 = 0.055
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.4
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_fade_start = 0.85
	sun.directional_shadow_pancake_size = 30.0
	sun.shadow_blur = 1.2
	# sol rasante: pouco viés na profundidade (senão a sombra descola do pé da parede)
	# e o resto no viés pela normal, que é o que tira o serrilhado das faces de lado
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.1
	RenderingServer.directional_shadow_atlas_set_size(4096, true)

	# clarão de relâmpago: luz de cima, sem sombra, ligada por instantes
	flash_light = DirectionalLight3D.new()
	flash_light.name = "Lightning"
	root.add_child(flash_light)
	flash_light.rotation_degrees = Vector3(-70.0, 40.0, 0.0)
	flash_light.light_color = Color(0.78, 0.85, 1.0)
	flash_light.light_energy = 0.0
	flash_light.shadow_enabled = false

	# ---- chão --------------------------------------------------------------
	ground = StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	var plane := WorldBoundaryShape3D.new()
	shape.shape = plane
	ground.add_child(shape)
	var physics := PhysicsMaterial.new()
	physics.friction = 0.8
	physics.bounce = 0.05
	ground.physics_material_override = physics

	var mesh := PlaneMesh.new()
	mesh.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	mesh.subdivide_width = 8
	mesh.subdivide_depth = 8
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(instance)
	root.add_child(ground)


## Liga, desliga ou muda uma parte cara da cena (para medir, e para o governador de qualidade).
func debug_set(key: String, value: float) -> void:
	match key:
		"shadows":
			sun.shadow_enabled = value > 0.5
		"shadow_dist":
			sun.directional_shadow_max_distance = value
		"splits":
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if value < 3.0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		"atlas":
			RenderingServer.directional_shadow_atlas_set_size(int(value), true)
		"ssao":
			environment.ssao_enabled = value > 0.5
		"glow":
			environment.glow_enabled = value > 0.5
		_:
			push_warning("WorldEnv.debug_set: chave desconhecida: " + key)


## Furacão: céu todo coberto, sem sol direto (a luz é a difusa da camada de nuvem). No
## tornado o sol baixo entra por baixo da base, pelo lado do céu aberto.
func set_overcast(on: bool) -> void:
	if on == _overcast:
		return
	_overcast = on
	sun.light_energy = 0.22 if on else 1.45
	environment.ambient_light_sky_contribution = 0.15 if on else 0.5
	environment.ambient_light_energy = 1.9 if on else 1.7


func set_flash(amount: float) -> void:
	flash_light.light_energy = amount * 2.2


## O clarão vem de onde o raio caiu: aponta a luz de `from` (um ponto do canal) para `to`.
func aim_flash(from: Vector3, to: Vector3) -> void:
	var dir := to - from
	if dir.length_squared() < 1.0 or absf(dir.normalized().y) > 0.995:
		return
	flash_light.look_at_from_position(from, to, Vector3.UP)
