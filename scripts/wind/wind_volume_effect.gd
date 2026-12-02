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

## Ajustes expostos no painel: [chave, rótulo, mínimo, máximo]. Todos são parâmetros de
## aparência (arte), calibrados contra docs/pesquisa/07-referencias-visuais.md; a física do
## funil (onde condensa) não está aqui.
const TUNABLES: Array = [
	["dens_gain", "opacidade do volume", 0.0, 4.0],
	["sun", "luz do sol", 0.0, 8.0], ["sky", "luz do céu (ganho geral do ambiente)", 0.0, 4.0],
	["ambient", "luz do horizonte no condensado", 0.0, 1.0],
	["wall_drop", "nuvem-parede: rebaixamento (fração da base)", 0.0, 0.5], ["wall_radius", "nuvem-parede: largura", 0.4, 2.0],
	["slot", "fenda clara: distância ao eixo", 0.5, 4.0], ["bend", "curvatura do eixo (m)", 0.0, 40.0],
	["soft", "suavidade da borda", 0.3, 3.0],
	["debris", "nuvem de detritos (analítica)", 0.0, 3.0],
	["haze", "névoa (1/km)", 0.0, 6.0], ["haze_near", "névoa escura sob a tempestade até (m)", 50.0, 2000.0],
	["rain_curtain", "cortina de chuva distante (1/km)", 0.0, 4.0],
	["history", "filtro temporal", 0.0, 0.9],
	["vignette", "vinheta", 0.0, 1.5], ["grain", "grão", 0.0, 0.1],
	["inside_clear", "densidade com a câmera dentro do funil (1 = sem ajuda)", 0.05, 1.0],
]

var look: Dictionary = {
	"dens_gain": 1.0,
	"sun": 1.1,
	"sky": 0.8,
	# luz que o condensado recebe do horizonte, como fração da cor da névoa distante
	"ambient": 0.14,
	# nuvem-parede: quanto a base desce em volta do eixo (fração da altura da base; a
	# referência pede de 1/4 a 1/2) e multiplicador do raio (o raio base é 4·R0 + 60 m)
	"wall_drop": 0.38,
	"wall_radius": 1.0,
	# fenda clara: multiplicador da distância do eixo à borda da nuvem do lado do sol
	"slot": 1.0,
	"bend": 12.0,
	"soft": 1.0,
	# nuvem de detritos e poeira em volta da base do funil (debris_sigma em volume_march.comp):
	# multiplicador da extinção. A forma e a força vêm do modelo; isto é só a opacidade.
	"debris": 1.0,
	# névoa: extinção junto ao chão (1/km) e até onde ela tem a cor escura de debaixo da tempestade
	"haze": 0.9,
	"haze_near": 450.0,
	"rain_curtain": 1.3,
	"history": 0.6,
	"vignette": 0.45,
	"grain": 0.02,
	# Ajuda de visualização que ficou desligada (1 = sem ajuda): com a câmera dentro do funil
	# o volume inteiro era desenhado com esta fração da densidade, porque o condensado era
	# neblina homogênea. Agora o funil é um tubo com parede e núcleo oco (cs_hollow em
	# inc/cloud_shape.glslinc) e não precisa disto; a chave fica para comparar.
	"inside_clear": 1.0,
}
var sun_color := Color(1.0, 0.86, 0.68)
var sky_color := Color(0.42, 0.47, 0.5)
## névoa distante: cinza-frio do lado oposto ao sol, creme do lado do céu aberto (a faixa
## clara do horizonte; a mesma cor de `horizon_warm` em storm_sky.gdshader)
var fog_color := Color(0.4, 0.43, 0.44)
var horizon_color := Color(0.98, 0.86, 0.68) * WorldEnv.HORIZON_GAIN
## névoa de perto, na sombra da tempestade
var haze_color := Color(0.07, 0.078, 0.082)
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

## vec4 do bloco VolumeParams (22 fixos + 5 da chuva)
const PARAM_VEC4 := 27

var sim: WindSim
var kit: GpuKit
var steps := 72
var render_scale := 0.6
var max_width := 1152
var volume_size := Vector2i.ZERO

## cópia do modelo feita na thread principal a cada frame (a thread de render só lê)
var _model_snapshot := PackedFloat32Array([0, 0, 0, 28, 58, 0.004, 0, 0, 1, 0, 0, 0.85, 0.45, 0, 3, 0, 1, 0.25])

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
	zero.resize(PARAM_VEC4 * 4)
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
		m.intensity, float(m.subvortices), m.sub_phase, m.sub_orbit, m.sub_strength, float(m.mode),
		m.ambient.x, m.ambient.y, m.ambient.z, m.two_cell])


## Multiplicador da densidade para uma câmera em `cam`: 1 fora do funil condensado,
## `inside_clear` bem dentro dele, com a passagem suave ao atravessar a parede. Era a
## muleta de quando o condensado era neblina homogênea; com o núcleo oco o padrão de
## `inside_clear` é 1 e isto devolve sempre 1.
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
		GpuKit.tex(kit.linear_repeat, sim.cloud_tex), GpuKit.tex(near, depth), GpuKit.img(_raw)], vol_groups)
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
	var hurricane := m[13] > 0.5
	var base := float(sim.u.cloud_base)
	# raio da nuvem-parede: pelo menos 3 vezes mais larga que o funil em todas as classes
	var wall_radius: float = float(look.wall_radius) * clampf(4.0 * m[3] + 60.0, 100.0, 250.0)
	# tornado fraco tem nuvem-parede mais alta: ela desce no máximo ~30% do comprimento do
	# funil (senão esconde a corda do EF0-EF1). Comprimento do funil = cabeça de pressão no eixo.
	var funnel_len: float = PI * 0.5 * 0.7813 * m[4] * m[4] / SimConfig.GRAVITY
	var wall_drop: float = float(look.wall_drop) * base * clampf(0.75 * funnel_len / base, 0.25, 1.0)
	var slot: float = float(look.slot) * (1.9 * wall_radius + 60.0)
	var sun_gain: float = look.sun
	var far_cool := fog_color
	var far_warm := horizon_color
	var near_haze := haze_color
	var haze: float = float(look.haze) * 0.001
	var rain_curtain: float = float(look.rain_curtain) * 0.001
	if hurricane:
		# furacão (guia §6): céu baixo e cinza quase uniforme, sem sol direto, sem faixa clara;
		# a visibilidade cai com a categoria (extinção média de 2,2/km na tempestade tropical
		# a 7,5/km na categoria 5, variando em bandas: estimativa dentro da faixa do guia)
		var wind := Vector3(m[14], m[15], m[16]).length()
		sun_gain *= 0.04
		far_cool = Color(0.36, 0.385, 0.4)
		far_warm = far_cool
		near_haze = Color(0.25, 0.27, 0.28)
		haze = 0.001 * lerpf(2.2, 7.5, clampf((wind - 25.0) / 53.0, 0.0, 1.0)) * maxf(float(look.haze) / 0.9, 0.0)
		rain_curtain = 0.0
	var f := PackedFloat32Array([
		eye.x, eye.y, eye.z, cam_near,
		right.x, right.y, right.z, cam_far,
		up.x, up.y, up.z, float(_frame % 64),
		fwd.x, fwd.y, fwd.z, float(steps),
		b.x, b.y, b.z, base,
		s.x, s.y, s.z, SimConfig.RENDER_TOP,
		sun.x, sun.y, sun.z, sun_gain,
		sun_color.r, sun_color.g, sun_color.b, look.sky,
		sky_color.r, sky_color.g, sky_color.b, look.history,
		m[0], m[1], m[2], m[3],
		m[4], m[5], m[6], m[7],
		look.dens_gain * interior, look.debris, post_time, m[8],
		float(volume_size.x), float(volume_size.y), float(full.x), float(full.y),
		far_cool.r, far_cool.g, far_cool.b, SimConfig.RENDER_RADIUS,
		m[9], m[10], m[11], m[12],
		look.vignette, look.grain, flash, m[13],
		flash_dir.x, flash_dir.y, flash_dir.z, m[17],
		wall_drop, wall_radius, float(sim.u.hollow), float(sim.u.ragged),
		float(look.bend) * clampf(30.0 / maxf(m[3], 1.0), 0.5, 1.6), slot, look.soft, float(look.ambient) * float(look.sky) / 0.8,
		m[14], m[15], m[16], haze,
		far_warm.r, far_warm.g, far_warm.b, rain_curtain,
		near_haze.r, near_haze.g, near_haze.b, look.haze_near,
	])
	var r := rain
	if r.size() == 20:
		f.append_array(r)
	else:
		f.resize(PARAM_VEC4 * 4)
	return f.to_byte_array()
