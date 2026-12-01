class_name DustParticles
extends GPUParticles3D
## Detritos leves contínuos (terra, palha, folhas): GPUParticles3D com shader próprio
## que amostra o campo de velocidade da simulação. Nascem no chão onde o vento passa
## do limiar de levantamento. A quantidade vem do preset de qualidade.

const PROCESS_SHADER := preload("res://shaders/particles/debris.gdshader")
const DRAW_SHADER := preload("res://shaders/spatial/debris_draw.gdshader")

var _material: ShaderMaterial
var _seed := 0


func setup(quality: Dictionary) -> void:
	name = "Dust"
	_material = BurstParticles.make_process_material(0, int(quality.dust))
	process_material = _material
	draw_pass_1 = BurstParticles.make_quad()
	amount = int(quality.dust)
	BurstParticles.configure(self)


## Fração das partículas que podem nascer (governador de qualidade): as outras ficam paradas
## fora de cena.
func set_fraction(fraction: float) -> void:
	_material.set_shader_parameter("active_fraction", clampf(fraction, 0.0, 1.0))


func update(sim_dt: float, model: TornadoModel) -> void:
	_seed = (_seed + 7919) % 1000003
	_material.set_shader_parameter("sim_dt", sim_dt)
	_material.set_shader_parameter("frame_seed", _seed)
	_material.set_shader_parameter("storm_center", model.center)
	_material.set_shader_parameter("spawn_radius", model.core_radius * 3.5 + 20.0)
	_material.set_shader_parameter("whole_box", 1.0 if model.mode == 1 else 0.0)
	_material.set_shader_parameter("lift_wind", 13.0)
