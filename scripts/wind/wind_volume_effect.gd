class_name WindVolumeEffect
extends CompositorEffect
## Raymarch do tornado + filtro temporal + composição, como efeito do Compositor.
## Roda depois dos transparentes e antes do glow e do tone mapping do Godot.
##
##   1. volume_march      raio por pixel numa textura reduzida (lê a profundidade deste frame)
##   2. volume_resolve    mistura com o histórico (ping-pong entre dois alvos)
##   3. volume_scene_copy cópia da cor da cena
##   4. volume_composite  fundo × transmissão + luz do volume, chuva e granizo (riscos em
##                        espaço de tela, sem partículas), vinheta, grão

## Ajustes expostos no painel: [chave, rótulo, mínimo, máximo]
const TUNABLES: Array = [
	["dens_gain", "opacidade do volume", 0.0, 4.0], ["deck_density", "camada de nuvem (1/m)", 0.0, 0.03],
	["sun", "luz do sol", 0.0, 8.0], ["sky", "luz do céu", 0.0, 4.0], ["history", "filtro temporal", 0.0, 0.9],
	["vignette", "vinheta", 0.0, 1.5], ["grain", "grão", 0.0, 0.1],
	["inside_clear", "densidade com a câmera dentro do funil", 0.05, 1.0],
]

var look: Dictionary = {
	"dens_gain": 1.0,
	"deck_density": 0.016,
	"sun": 1.5,
	"sky": 0.8,
	"history": 0.6,
	"vignette": 0.45,
	"grain": 0.02,
	# Ajuda de visualização, não física: com a câmera dentro do funil condensado o volume
	# inteiro é desenhado com esta fração da densidade (1 = sem ajuda: neblina fechada).
	"inside_clear": 0.3,
}
var sun_color := Color(1.0, 0.86, 0.68)
var sky_color := Color(0.42, 0.47, 0.5)
var fog_color := Color(0.5, 0.52, 0.5)
var flash := 0.0
## direção da cena para o raio (unitária): o clarão acende o volume desse lado
var flash_dir := Vector3(0.0, 1.0, 0.0)
var post_time := 0.0
var cam_near := 0.1
var cam_far := 3000.0
## multiplicador da densidade neste frame (interior_gain; o main atualiza com a câmera)
var interior := 1.0
## chuva em espaço de tela: os 5 vec4 `rain_*` do bloco VolumeParams, montados por Rain
## na thread principal (um vetor novo por frame; a thread de render só lê). Zeros = sem chuva.
var rain := PackedFloat32Array([0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])

var sim: WindSim
var kit: GpuKit
var steps := 72
var render_scale := 0.6
var max_width := 1152
var volume_size := Vector2i.ZERO

## cópia do modelo feita na thread principal a cada frame (a thread de render só lê)
var _model_snapshot := PackedFloat32Array([0, 0, 0, 28, 58, 0.004, 0, 0, 1, 0, 0, 0.85, 0.45, 0])

var _params: RID
var _full_size := Vector2i.ZERO
var _color: RID
var _depth: RID
var _raw: RID
var _history: Array[RID] = []
var _scene_copy: RID
var _march: GpuKit.Pass
var _resolve: Array[GpuKit.Pass] = []
var _copy: GpuKit.Pass
var _composite: Array[GpuKit.Pass] = []
var _frame := 0
var _disposed := false
## pedido de troca de resolução (set_detail): a thread de render refaz os alvos no próximo frame
var _resize_pending := false


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT


func setup(p_sim: WindSim, quality: Dictionary) -> void:
	sim = p_sim
	kit = GpuKit.new()
	steps = quality.steps
	render_scale = quality.scale
	max_width = quality.max_width
	var zero := PackedFloat32Array()
	zero.resize(22 * 4)
	zero.fill(0.0)
	_params = kit.uniform_buffer(zero.to_byte_array())


## Troca a escala e os passos do raymarch em execução (governador de qualidade).
func set_detail(scale: float, march_steps: int) -> void:
	render_scale = scale
	steps = march_steps
	_resize_pending = true


## Thread principal, uma vez por frame.
func sync_model(m: TornadoModel) -> void:
	_model_snapshot = PackedFloat32Array([
		m.center.x, 0.0, m.center.z, m.core_radius,
		m.vmax, m.widen, m.tilt.x, m.tilt.y,
		m.intensity, float(m.subvortices), m.sub_phase, m.sub_orbit, m.sub_strength, float(m.mode)])


## Multiplicador da densidade para uma câmera em `cam`: 1 fora do funil condensado,
## `inside_clear` bem dentro dele, com a passagem suave ao atravessar a parede. O funil
## condensado é neblina homogênea: sem isto, de dentro só se vê cinza. É uma muleta até
## as nuvens terem estrutura por dentro (núcleo oco, parede com detalhe).
static func interior_gain(cam: Vector3, m: TornadoModel, cloud_base: float, inside_clear: float) -> float:
	if m.mode != 0 or inside_clear >= 1.0:
		return 1.0
	var funnel := m.funnel_radius(cam.y, cloud_base)
	if funnel <= 0.0:
		return 1.0
	var r := Vector2(cam.x - m.center.x, cam.z - m.center.z).length()
	return lerpf(inside_clear, 1.0, smoothstep(funnel * 0.75, funnel * 1.25 + 3.0, r))


func dispose() -> void:
	if _disposed:
		return
	_disposed = true
	enabled = false
	sim = null
	if kit != null:
		kit.free_all()
		kit = null


func _render_callback(_effect_callback_type: int, render_data: RenderData) -> void:
	if _disposed or sim == null or kit == null or not sim.ready:
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene_data := render_data.get_render_scene_data()
	if buffers == null or scene_data == null:
		return
	var full := buffers.get_internal_size()
	if full.x < 16 or full.y < 16:
		return
	var color := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	if not color.is_valid() or not depth.is_valid():
		return
	if _resize_pending:
		_resize_pending = false
		_rebuild(Vector2i.ZERO, color, depth)
	if full != _full_size or color != _color or depth != _depth:
		_rebuild(full, color, depth)
	if not kit.ok:
		return

	kit.update_buffer(_params, _pack_params(scene_data, full))

	var i := _frame & 1
	kit.rd.capture_timestamp("wind:raymarch")
	kit.run(_march)
	kit.rd.capture_timestamp("wind:resolve")
	kit.run(_resolve[i])
	kit.run(_copy)
	kit.rd.capture_timestamp("wind:composite")
	kit.run(_composite[i])
	kit.rd.capture_timestamp("wind:volume_end")
	_frame += 1


## O alvo do raymarch tem tamanho fixo: refaz quando a janela (ou os buffers da cena) muda.
func _rebuild(full: Vector2i, color: RID, depth: RID) -> void:
	kit.release_pass(_march)
	kit.release_pass(_copy)
	for p in _resolve:
		kit.release_pass(p)
	for p in _composite:
		kit.release_pass(p)
	_resolve.clear()
	_composite.clear()
	if full != _full_size:
		kit.release(_raw)
		if full == Vector2i.ZERO:
			# só solta os alvos (troca de escala): a chamada seguinte os refaz no tamanho novo
			kit.release(_scene_copy)
			for rid in _history:
				kit.release(rid)
			_raw = RID()
			_scene_copy = RID()
			_history.clear()
			_full_size = full
			return
		kit.release(_scene_copy)
		for rid in _history:
			kit.release(rid)
		var s := minf(render_scale, float(max_width) / float(full.x))
		volume_size = Vector2i(ceili(full.x * s / 8.0) * 8, ceili(full.y * s / 8.0) * 8)
		_raw = kit.texture_2d(volume_size, GpuKit.F_RGBA16F, "volumeRaw")
		_history = [kit.texture_2d(volume_size, GpuKit.F_RGBA16F, "volumeA"), kit.texture_2d(volume_size, GpuKit.F_RGBA16F, "volumeB")]
		_scene_copy = kit.texture_2d(full, GpuKit.F_RGBA16F, "sceneCopy")
		for rid in _history:
			kit.clear_2d(rid, volume_size)
	_full_size = full
	_color = color
	_depth = depth

	var lin := kit.linear_clamp
	var near := kit.nearest_clamp
	var vol_groups := GpuKit.groups_2d(volume_size)
	var full_groups := GpuKit.groups_2d(full)

	_march = kit.make_pass("volume_march", [
		GpuKit.ubo(_params), GpuKit.tex(lin, sim.dens[0]), GpuKit.tex(lin, sim.shadow_tex),
		GpuKit.tex(kit.linear_repeat, sim.noise_tex), GpuKit.tex(near, depth), GpuKit.img(_raw)], vol_groups)
	_copy = kit.make_pass("volume_scene_copy", [GpuKit.img(color), GpuKit.img(_scene_copy)], full_groups)
	for i in 2:
		# quadro par: grava em A lendo B; quadro ímpar: o contrário
		var out := _history[i]
		var prev := _history[1 - i]
		_resolve.append(kit.make_pass("volume_resolve", [GpuKit.ubo(_params), GpuKit.tex(near, _raw), GpuKit.tex(near, prev), GpuKit.img(out)], vol_groups))
		_composite.append(kit.make_pass("volume_composite", [
			GpuKit.ubo(_params), GpuKit.tex(near, _scene_copy), GpuKit.tex(lin, out), GpuKit.img(color), GpuKit.tex(near, depth)], full_groups))


## Espelho do bloco VolumeParams de inc/volume_common.glslinc (std140, só vec4).
func _pack_params(scene_data: RenderSceneData, full: Vector2i) -> PackedByteArray:
	var cam := scene_data.get_cam_transform()
	var proj := scene_data.get_cam_projection()
	var eye := cam.origin
	var right := cam.basis.x.normalized() / absf(proj.x.x)
	var up := cam.basis.y.normalized() / absf(proj.y.y)
	var fwd := -cam.basis.z.normalized()
	var sun := SimConfig.SUN_DIR.normalized()
	var b := SimConfig.BOX_MIN
	var s := SimConfig.BOX_SIZE
	var m := _model_snapshot
	var f := PackedFloat32Array([
		eye.x, eye.y, eye.z, cam_near,
		right.x, right.y, right.z, cam_far,
		up.x, up.y, up.z, float(_frame % 64),
		fwd.x, fwd.y, fwd.z, float(steps),
		b.x, b.y, b.z, float(sim.u.cloud_base),
		s.x, s.y, s.z, SimConfig.RENDER_TOP,
		sun.x, sun.y, sun.z, look.sun,
		sun_color.r, sun_color.g, sun_color.b, look.sky,
		sky_color.r, sky_color.g, sky_color.b, look.history,
		m[0], m[1], m[2], m[3],
		m[4], m[5], m[6], m[7],
		look.dens_gain * interior, look.deck_density, post_time, m[8],
		float(volume_size.x), float(volume_size.y), float(full.x), float(full.y),
		fog_color.r, fog_color.g, fog_color.b, SimConfig.RENDER_RADIUS,
		m[9], m[10], m[11], m[12],
		look.vignette, look.grain, flash, m[13],
		flash_dir.x, flash_dir.y, flash_dir.z, 0.0,
	])
	var r := rain
	if r.size() == 20:
		f.append_array(r)
	else:
		f.resize(22 * 4)
	return f.to_byte_array()
