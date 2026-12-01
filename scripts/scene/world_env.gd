class_name WorldEnv
extends RefCounted
## Céu de tempestade, luz e chão. Tudo montado em código.
##
## A luz vem baixa, do lado onde o céu está aberto (a faixa clara do horizonte atrás
## da tempestade): é o que desenha a silhueta escura do funil. O sol direto quase não
## passa pela camada de nuvem, então o ambiente manda mais que a luz direcional.

const GROUND_SHADER := preload("res://shaders/spatial/ground.gdshader")
const GROUND_SIZE := 2400.0

var environment: Environment
var sun: DirectionalLight3D
var ground: StaticBody3D
var flash_light: DirectionalLight3D


func setup(root: Node3D, world_environment: WorldEnvironment) -> void:
	# ---- céu -----------------------------------------------------------
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.2, 0.225, 0.24)
	sky_material.sky_horizon_color = Color(0.62, 0.62, 0.55)
	sky_material.sky_curve = 0.09
	sky_material.ground_bottom_color = Color(0.12, 0.13, 0.12)
	sky_material.ground_horizon_color = Color(0.62, 0.62, 0.55)
	sky_material.sun_angle_max = 0.0
	sky_material.sun_curve = 0.01
	sky_material.energy_multiplier = 0.85
	var sky := Sky.new()
	sky.sky_material = sky_material

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = Color(0.5, 0.52, 0.5)
	environment.fog_density = 0.0011
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.3
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	environment.glow_bloom = 0.02
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 1.6
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 0.92
	world_environment.environment = environment

	# ---- luz -------------------------------------------------------------
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	root.add_child(sun)
	sun.look_at_from_position(SimConfig.SUN_DIR * 100.0, Vector3.ZERO, Vector3.UP)
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 420.0
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5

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


func set_flash(amount: float) -> void:
	flash_light.light_energy = amount * 2.2
