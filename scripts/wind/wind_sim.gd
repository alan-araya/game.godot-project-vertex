class_name WindSim
extends RefCounted
## Simulação de vento 3D na GPU: cadeia fixa de compute shaders, 60 passos/s.
##
##   vel   (grade cheia, RGBA16F)  xyz velocidade (m/s) · w déficit de pressão do modelo (kPa)
##   dens  (grade cheia, RGBA16F)  r condensado · g poeira · b pó de destroço · a extinção (1/m)
##   prs   (R32F)                  pressão da projeção (uma textura, gravada no lugar pelo SOR;
##                                 duas em ping-pong com o Jacobi de `--pressure=jacobi`)
##   rhs   (RG32F)                 r divergência · g máscara de sólido (a célula e os 6 vizinhos)
##   curl  (RGBA16F)               vorticidade
##   shadow (metade)               r luz do sol que chega · g oclusão do céu
##   probe (64×32×64)              cópia reduzida de vel, lida de volta pela CPU (WindProbe)
##   obst  (2D, R32F)              altura dos obstáculos por coluna (ObstacleMap)
##
## velocidade: advecção -> forças (relaxamento para o modelo do vórtice, turbulência,
##             arrasto) -> vorticidade -> confinamento -> divergência -> pressão (SOR
##             vermelho-preto, 8 varreduras) -> projeção
## densidade:  advecção -> fontes (condensação pelo déficit de pressão, poeira, destroços)
##
## Grade colocada (tudo no centro da célula). Todas as cadeias começam e terminam
## no índice 0 de cada par de texturas.

## Ajustes expostos no painel: [chave, rótulo, mínimo, máximo]
const TUNABLES: Array = [
	["nudge", "relaxamento para o modelo (1/s)", 0.0, 6.0], ["confine", "confinamento de vorticidade", 0.0, 12.0],
	["turbulence", "turbulência (1/s)", 0.0, 1.5], ["gust", "rajadas", 0.0, 0.6], ["ground_drag", "arrasto do chão (1/s)", 0.0, 6.0],
	["cond_rate", "condensação (1/s)", 0.1, 8.0], ["cond_fade", "evaporação (1/s)", 0.05, 4.0],
	["dust_rate", "poeira levantada", 0.0, 3.0], ["dust_wind", "vento que levanta poeira (m/s)", 4.0, 40.0],
	["dust_fall", "queda da poeira (m/s)", 0.0, 6.0], ["dust_fade", "dissipação da poeira (1/s)", 0.0, 1.0],
	["dust_base", "poeira na base do funil (1/s)", 0.0, 8.0],
	["hollow", "núcleo oco do funil (0 = maciço)", 0.0, 0.98], ["ragged", "erosão da borda do funil", 0.0, 2.5],
]

const MAX_PUFFS := 8

var kit: GpuKit
var quality: Dictionary
var grid: Vector3i
var cells: int
var cell := 1.0
var frame := 0
var time := 0.0
var ready := false

var model: TornadoModel

## Parâmetros do solver.
var u: Dictionary = {
	"nudge": 2.0,
	"confine": 3.0,
	"turbulence": 0.35,
	"gust": 0.12,
	"ground_drag": 1.5,
	"cond_rate": 3.0,
	"cond_fade": 0.7,
	"dust_rate": 0.22,
	"dust_wind": 16.0,
	"dust_fall": 1.5,
	"dust_fade": 0.2,
	"smoke_fade": 0.25,
	# nuvem de detritos na base do funil (fase 4): fonte extra onde o vento junto ao chão passa de ~40 m/s.
	# Era 1,5 e fazia um disco marrom liso e opaco; desde dez/2026 a forma da nuvem de detritos é
	# analítica (debris_sigma em volume_march.comp) e o solver só acrescenta o que o vento faz
	# com ela (rastro, casas no caminho) e a sombra dela na cena. Visual, não entra no dano.
	"dust_base": 0.5,
	# base da nuvem (m). O funil condensa onde o déficit de pressão cobre a coluna de ar até
	# ela: daqui o valor vai para dens_sources.comp (este bloco), para o raymarch
	# (WindVolumeEffect lê esta mesma chave) e para TornadoModel.funnel_radius (o HUD passa).
	"cloud_base": SimConfig.CLOUD_BASE,
	# Aparência do condensado (arte, não física; valem para o solver e para o raymarch, que
	# usam a mesma função de forma, inc/cloud_shape.glslinc): quanto o eixo do funil é oco
	# (0 = maciço) e a amplitude da erosão da borda por ruído.
	"hollow": 0.95,
	"ragged": 1.0,
	# Sobre-relaxação da pressão (wind_sor.comp): 1 = Gauss-Seidel puro. Com poucas
	# varreduras e a pressão do passo anterior como chute, o laço fica instável quando
	# (omega - 1)^varreduras passa de ~0,35 (medido: docs/DESEMPENHO.md); 1,6 com 8
	# varreduras dá 0,017.
	"sor_omega": 1.6,
}

var vel: Array[RID] = []
var dens: Array[RID] = []
var prs: Array[RID] = []
var rhs_tex: RID
var curl_tex: RID
var shadow_tex: RID
var probe_tex: RID
var noise_tex: RID
## ruído de nuvem (Perlin-Worley + Worley): forma e erosão do condensado
var cloud_tex: RID
var obst_tex: RID
var obst_size: Vector2i

var vel_texture: Texture3DRD
var noise_texture: Texture3DRD

var vel_passes: Array[GpuKit.Pass] = []
var dens_passes: Array[GpuKit.Pass] = []
var light_passes: Array[GpuKit.Pass] = []
var probe_pass: GpuKit.Pass

## com true, step_gpu põe uma marca de tempo de GPU em cada etapa da velocidade (--marks)
var detail_marks := false
var _stage_at: Dictionary = {}
var _params: RID
var _sun: RID
var _diag_pass: GpuKit.Pass
var _diag_buf: RID
var _puffs: Array[Vector4] = []
var _obst_pending := PackedByteArray()


func _init(p_kit: GpuKit, p_quality: Dictionary, p_model: TornadoModel) -> void:
	kit = p_kit
	quality = p_quality
	model = p_model
	grid = quality.grid
	cells = grid.x * grid.y * grid.z
	cell = SimConfig.cell_size(grid)
	var half := Vector3i(grid.x >> 1, grid.y >> 1, grid.z >> 1)

	noise_tex = NoiseField.create(kit)
	cloud_tex = NoiseField.create_cloud(kit)
	vel = [_field(grid, "velA"), _field(grid, "velB")]
	dens = [_field(grid, "densA"), _field(grid, "densB")]
	# o Jacobi alterna entre duas texturas de pressão; o SOR grava no lugar e só usa uma
	prs = [_field(grid, "prsA", GpuKit.F_R32F)]
	if not _use_sor():
		prs.append(_field(grid, "prsB", GpuKit.F_R32F))
	rhs_tex = _field(grid, "rhs", GpuKit.F_RG32F)
	curl_tex = _field(grid, "curl")
	shadow_tex = _field(half, "shadow")
	probe_tex = _field(SimConfig.PROBE_SIZE, "probe")

	obst_size = Vector2i(grid.x, grid.z)
	obst_tex = kit.texture_2d(obst_size, GpuKit.F_R32F, "obstacles")
	kit.clear_2d(obst_tex, obst_size, GpuKit.F_R32F)

	vel_texture = GpuKit.as_texture_3d(vel[0])
	noise_texture = GpuKit.as_texture_3d(noise_tex)

	_params = kit.uniform_buffer(_pack_params())
	var s := SimConfig.SUN_DIR.normalized()
	_sun = kit.uniform_buffer(PackedFloat32Array([s.x, s.y, s.z, 0.0]).to_byte_array())

	_build_passes(half)
	ready = kit.ok


func _field(size: Vector3i, field_name: String, format: RenderingDevice.DataFormat = GpuKit.F_RGBA16F) -> RID:
	var rid := kit.texture_3d(size, format, field_name)
	kit.clear_3d(rid, size, format)
	return rid


func _build_passes(half: Vector3i) -> void:
	var lin := kit.linear_clamp
	var near := kit.nearest_clamp
	var g := GpuKit.groups_3d(grid)
	var T := func(rid: RID) -> RDUniform: return GpuKit.tex(lin, rid)
	var N := func(rid: RID) -> RDUniform: return GpuKit.tex(near, rid)
	var noise := func() -> RDUniform: return GpuKit.tex(kit.linear_repeat, noise_tex)
	var obst := func() -> RDUniform: return GpuKit.tex(near, obst_tex)
	var ubo := func() -> RDUniform: return GpuKit.ubo(_params)

	# ---- velocidade ------------------------------------------------------
	vel_passes.append(kit.make_pass("wind_advect", [ubo.call(), T.call(vel[0]), GpuKit.img(vel[1])], g))
	_stage("wind:forces")
	vel_passes.append(kit.make_pass("wind_forces", [ubo.call(), N.call(vel[1]), noise.call(), obst.call(), GpuKit.img(vel[0])], g))
	_stage("wind:confine")
	vel_passes.append(kit.make_pass("wind_curl", [ubo.call(), N.call(vel[0]), GpuKit.img(curl_tex)], g))
	vel_passes.append(kit.make_pass("wind_confine", [ubo.call(), N.call(curl_tex), N.call(vel[0]), GpuKit.img(vel[1])], g))
	_stage("wind:divergence")
	if _use_sor():
		# pressão no lugar: a divergência amortece a pressão do passo anterior na própria
		# textura e cada varredura são dois despachos de meia grade (vermelho, preto)
		vel_passes.append(kit.make_pass("wind_divergence", [ubo.call(), N.call(vel[1]), obst.call(), GpuKit.img(prs[0]), GpuKit.img(rhs_tex)], g, {"IN_PLACE": 1}, "divergenceInPlace"))
		_stage("wind:pressure")
		var half_x := GpuKit.groups_3d(Vector3i((grid.x + 1) >> 1, grid.y, grid.z))
		var red := kit.make_pass("wind_sor", [ubo.call(), GpuKit.img(prs[0]), N.call(rhs_tex)], half_x, {"PARITY": 0}, "sorRed")
		var black := kit.make_pass("wind_sor", [ubo.call(), GpuKit.img(prs[0]), N.call(rhs_tex)], half_x, {"PARITY": 1}, "sorBlack")
		var sweeps: int = quality.sor
		for i in sweeps:
			vel_passes.append(red)
			vel_passes.append(black)
	else:
		vel_passes.append(kit.make_pass("wind_divergence", [ubo.call(), N.call(vel[1]), N.call(prs[0]), obst.call(), GpuKit.img(prs[1]), GpuKit.img(rhs_tex)], g))
		_stage("wind:pressure")
		var odd := kit.make_pass("wind_jacobi", [ubo.call(), N.call(prs[1]), N.call(rhs_tex), GpuKit.img(prs[0])], g, {}, "jacobiOdd")
		var even := kit.make_pass("wind_jacobi", [ubo.call(), N.call(prs[0]), N.call(rhs_tex), GpuKit.img(prs[1])], g, {}, "jacobiEven")
		var iterations: int = quality.jacobi
		for i in range(0, iterations, 2):
			vel_passes.append(odd)
			vel_passes.append(even)
		vel_passes.append(odd)
	_stage("wind:project")
	vel_passes.append(kit.make_pass("wind_project", [ubo.call(), N.call(prs[0]), N.call(rhs_tex), N.call(vel[1]), GpuKit.img(vel[0])], g))

	# ---- densidade ---------------------------------------------------------
	dens_passes.append(kit.make_pass("dens_advect", [ubo.call(), T.call(dens[0]), T.call(vel[0]), noise.call(), GpuKit.img(dens[1])], g))
	dens_passes.append(kit.make_pass("dens_sources", [ubo.call(), N.call(dens[1]), N.call(vel[0]), noise.call(), obst.call(), GpuKit.img(dens[0])], g))

	# ---- luz e sonda ---------------------------------------------------------
	light_passes.append(kit.make_pass("light_shadow", [ubo.call(), T.call(dens[0]), GpuKit.img(shadow_tex), GpuKit.ubo(_sun)], GpuKit.groups_3d(half)))
	probe_pass = kit.make_pass("wind_probe", [T.call(vel[0]), GpuKit.img(probe_tex)], GpuKit.groups_3d(SimConfig.PROBE_SIZE))


## A pressão é resolvida por SOR vermelho-preto (padrão) ou pelo Jacobi antigo
## (`--pressure=jacobi`, que fica para comparar).
func _use_sor() -> bool:
	return str(quality.get("pressure", "sor")) == "sor"


## Marca de tempo de GPU antes do próximo passe da velocidade (só com `detail_marks`).
func _stage(mark: String) -> void:
	_stage_at[vel_passes.size()] = mark


## Espelho do bloco SimParams de inc/wind_common.glslinc (std140, só vec4).
func _pack_params() -> PackedByteArray:
	var b := SimConfig.BOX_MIN
	var s := SimConfig.BOX_SIZE
	var m := model
	var f := PackedFloat32Array([
		b.x, b.y, b.z, SimConfig.SIM_DT,
		s.x, s.y, s.z, time,
		m.center.x, 0.0, m.center.z, m.core_radius,
		m.vmax, m.radial_max(), m.inflow_depth, m.bl_delta,
		m.translation.x, m.translation.y, m.translation.z, m.widen,
		m.tilt.x, m.tilt.y, m.two_cell, float(m.subvortices),
		m.ambient.x, m.ambient.y, m.ambient.z, float(m.mode),
		u.nudge, u.confine, u.turbulence, m.hand,
		u.ground_drag, m.roughness, u.cloud_base, m.intensity,
		m.sub_phase, m.sub_orbit, m.sub_strength, u.gust,
		u.cond_rate, u.dust_rate, u.dust_wind, u.dust_fall,
		u.cond_fade, u.dust_fade, u.smoke_fade, float(_puffs.size()),
		u.dust_base, u.sor_omega, u.hollow, u.ragged,
	])
	for i in MAX_PUFFS:
		var p := _puffs[i] if i < _puffs.size() else Vector4.ZERO
		f.append_array(PackedFloat32Array([p.x, p.y, p.z, p.w]))
	return f.to_byte_array()


## Baforada de pó de destroço no próximo passo (uma peça que se soltou, um impacto).
func add_puff(position: Vector3, strength: float) -> void:
	if _puffs.size() < MAX_PUFFS:
		_puffs.append(Vector4(position.x, position.y, position.z, strength))


## Mapa de obstáculos novo (R32F, obst_size): entra no próximo passo.
func set_obstacles(heights: PackedFloat32Array) -> void:
	_obst_pending = heights.to_byte_array()


## Solta as Texture3DRD antes de o kit liberar as texturas do RD.
func dispose() -> void:
	ready = false
	for t: Texture3DRD in [vel_texture, noise_texture]:
		if t != null:
			t.texture_rd_rid = RID()


## Empacota os parâmetros na thread principal; o resultado vai para step_gpu().
func prepare_step() -> Dictionary:
	time = fmod(frame * SimConfig.SIM_DT, 4096.0)
	var job := {"params": _pack_params(), "obst": _obst_pending}
	_obst_pending = PackedByteArray()
	_puffs.clear()
	frame += 1
	return job


## Um passo de 1/60 s. Chamar na thread de render (RenderingServer.call_on_render_thread).
func step_gpu(job: Dictionary) -> void:
	if not ready:
		return
	var obst: PackedByteArray = job.obst
	if not obst.is_empty():
		kit.rd.texture_update(obst_tex, 0, obst)
	kit.update_buffer(_params, job.params)
	kit.rd.capture_timestamp("wind:velocity")
	if detail_marks:
		for i in vel_passes.size():
			if _stage_at.has(i):
				kit.rd.capture_timestamp(_stage_at[i])
			kit.run(vel_passes[i])
	else:
		kit.run_all(vel_passes)
	kit.rd.capture_timestamp("wind:density")
	if detail_marks:
		kit.run(dens_passes[0])
		kit.rd.capture_timestamp("wind:dens_sources")
		kit.run(dens_passes[1])
	else:
		kit.run_all(dens_passes)
	kit.rd.capture_timestamp("wind:sim_end")


## Sombra do volume e sonda para a CPU: uma vez por frame que teve passo.
func after_steps_gpu() -> void:
	if not ready:
		return
	kit.rd.capture_timestamp("wind:light")
	kit.run_all(light_passes)
	kit.run(probe_pass)
	kit.rd.capture_timestamp("wind:light_end")


## Diagnóstico (leitura síncrona: só para medir, nunca no laço normal). Divergência
## RMS (1/s) antes e depois da projeção de pressão e a maior velocidade da grade.
func measure() -> Dictionary:
	if _diag_pass == null:
		var zero := PackedFloat32Array()
		zero.resize(64 * 4)
		zero.fill(0.0)
		_diag_buf = kit.storage_buffer(zero.to_byte_array())
		var near := kit.nearest_clamp
		_diag_pass = kit.make_pass("wind_diag", [
			GpuKit.ubo(_params), GpuKit.tex(near, vel[1]), GpuKit.tex(near, vel[0]), GpuKit.tex(near, rhs_tex), GpuKit.ssbo(_diag_buf)],
			Vector3i(1, 1, 1))
	kit.run(_diag_pass)
	var f := kit.rd.buffer_get_data(_diag_buf).to_float32_array()
	var before := 0.0
	var after := 0.0
	var count := 0.0
	var vmax := 0.0
	for t in 64:
		before += f[t * 4]
		after += f[t * 4 + 1]
		count += f[t * 4 + 2]
		vmax = maxf(vmax, f[t * 4 + 3])
	count = maxf(count, 1.0)
	return {"before": sqrt(before / count), "after": sqrt(after / count), "cells": int(count), "vmax": vmax}
