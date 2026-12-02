class_name AutoQuality
extends RefCounted
## Qualidade automática (fase 5), em duas partes:
##
##  1. Na partida, sem `--q`: escolhe o preset pela GPU. O nome do adaptador dá o palpite
##     e uma medição de alguns passos do solver confirma ou corrige (`choose`). O Godot
##     não informa a memória de vídeo, então ela não entra na conta.
##  2. Em execução: um governador que baixa, um degrau por vez, o que não muda a física
##     (raymarch, partículas, sombras) quando o fps mediano fica abaixo de FPS_LOW por
##     alguns segundos, e avisa no HUD. A grade do solver nunca muda no meio da execução.
##
## `--q=...` na linha de comando (ou a escolha na tela inicial) desliga as duas partes.

const ORDER: Array[String] = ["low", "medium", "high", "ultra"]

## Custo de um passo de simulação (ms de GPU, velocidade + densidade) que ainda deixa
## folga para a cena, as sombras e o raymarch dentro dos 16,6 ms: acima disso o preset
## desce; para subir, o de cima tem de caber em STEP_BUDGET_UP.
const STEP_BUDGET := 7.5
const STEP_BUDGET_UP := 6.0
const BENCH_WARMUP := 4
const BENCH_STEPS := 12

## governador
const FPS_LOW := 50.0
## janela da mediana (s), espera depois de cada troca (s) e tempo inicial sem medir (s)
const WINDOW := 3.0
const SETTLE := 5.0
const WARMUP := 8.0

## Degraus do governador, do que menos se nota para o que mais se nota.
##   scale / steps: fração da resolução e dos passos do raymarch
##   dust:          fração das partículas de poeira desenhadas (a chuva não é mais partícula)
##   shadow:        distância das sombras do sol (m) · atlas: lado do atlas de sombras
##   ssao:          oclusão de ambiente ligada
##   post:          1 = o pós-processamento do preset inteiro; 0 = sem os extras dos presets
##                  altos (SSIL, penumbra do sol, MSAA, SSAO acima de média: WorldEnv.limit_post)
## Sombras, SSAO e pós-processamento são limites: o degrau nunca liga nem aumenta o que o
## perfil do preset (SimConfig.POST) não tinha.
const LEVELS: Array[Dictionary] = [
	{"label": "completa", "scale": 1.0, "steps": 1.0, "dust": 1.0, "shadow": 1.0e4, "atlas": 16384, "ssao": true, "post": 1.0},
	{"label": "raymarch 80%, pós-processamento básico", "scale": 0.8, "steps": 0.8, "dust": 1.0, "shadow": 340.0, "atlas": 4096, "ssao": true, "post": 0.0},
	{"label": "raymarch 80%, pós básico, partículas 50%", "scale": 0.8, "steps": 0.8, "dust": 0.5, "shadow": 340.0, "atlas": 4096, "ssao": true, "post": 0.0},
	{"label": "raymarch 80%, pós básico, partículas 50%, sombras até 200 m", "scale": 0.8, "steps": 0.8, "dust": 0.5, "shadow": 200.0, "atlas": 2048, "ssao": true, "post": 0.0},
	{"label": "raymarch 60%, partículas 25%, sombras até 140 m, sem oclusão de ambiente", "scale": 0.6, "steps": 0.65, "dust": 0.25, "shadow": 140.0, "atlas": 2048, "ssao": false, "post": 0.0},
]

var enabled := false
var level := 0
## texto para o HUD ("" enquanto está na qualidade completa)
var notice := ""
## fps mediano da última janela
var median_fps := 0.0
## depuração (--governor-test): finge este fps
var fake_fps := 0.0

var _times := PackedFloat32Array()
var _span := 0.0
var _clock := 0.0
var _hold := WARMUP


# ---- 1. preset pela GPU ------------------------------------------------------

## Palpite pelo nome e pelo tipo do adaptador (RenderingDevice.DeviceType).
static func guess(adapter_name: String, adapter_type: int) -> String:
	var n := adapter_name.to_lower()
	if adapter_type == RenderingDevice.DEVICE_TYPE_CPU or n.contains("llvmpipe") or n.contains("swiftshader") or n.contains("basic render"):
		return "low"
	# número do modelo: os 4 dígitos da série (RTX 4060, RX 7800, GTX 1660) ou 3 (Arc A770)
	var model := 0
	var regex := RegEx.new()
	regex.compile("(\\d{3,4})")
	var found := regex.search(n)
	if found != null:
		model = int(found.get_string(1))
	@warning_ignore("integer_division")
	var series := model / 1000
	# RTX xx60, xx70...: os dois últimos dígitos; RX x700, x800...: os três últimos
	var tier := model % 100
	var rx_tier := model % 1000
	if n.contains("rtx"):
		if series >= 4 and tier >= 80:
			return "ultra"
		if (series >= 3 and tier >= 60) or tier >= 70:
			return "high"
		return "medium"
	if n.contains("gtx") or n.contains("quadro"):
		return "medium" if model >= 1060 else "low"
	if n.contains("radeon rx") or n.contains(" rx "):
		if series >= 7 and rx_tier >= 900:
			return "ultra"
		if series >= 6 and rx_tier >= 700:
			return "high"
		return "medium" if series >= 5 else "low"
	if n.contains("arc"):
		return "medium"
	if n.contains("apple m"):
		return "medium"
	if adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or n.contains("intel") or n.contains("uhd") or n.contains("iris") or n.contains("radeon(tm) graphics") or n.contains("radeon graphics"):
		return "low"
	return "medium" if adapter_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else "low"


## Tempo de um passo do solver (ms) no preset dado: monta a simulação, roda alguns passos
## e espera a GPU terminar com uma leitura síncrona (só na partida: trava o frame).
static func bench(preset_name: String) -> float:
	var kit := GpuKit.new()
	if not kit.ok:
		return 1.0e9
	var model := TornadoModel.new()
	model.apply_ef(3)
	var sim := WindSim.new(kit, SimConfig.preset(preset_name), model)
	var ms := 1.0e9
	if sim.ready:
		for i in BENCH_WARMUP:
			sim.step_gpu(sim.prepare_step())
		kit.rd.texture_get_data(sim.obst_tex, 0)
		var t0 := Time.get_ticks_usec()
		for i in BENCH_STEPS:
			sim.step_gpu(sim.prepare_step())
		kit.rd.texture_get_data(sim.obst_tex, 0)
		ms = (Time.get_ticks_usec() - t0) / 1000.0 / BENCH_STEPS
	sim.dispose()
	kit.free_all()
	return ms


## Preset para esta máquina: {"name", "guess", "log"}. Mede o palpite; se o passo não
## cabe no orçamento, desce um preset e mede de novo; se sobra muito, tenta o de cima.
static func choose(adapter_name: String, adapter_type: int) -> Dictionary:
	var first := guess(adapter_name, adapter_type)
	var at := ORDER.find(first)
	var log := PackedStringArray()
	var ms := bench(ORDER[at])
	log.append("%s %.1f ms" % [ORDER[at], ms])
	while ms > STEP_BUDGET and at > 0:
		at -= 1
		ms = bench(ORDER[at])
		log.append("%s %.1f ms" % [ORDER[at], ms])
	if at == ORDER.find(first):
		# sobra: o preset de cima custa ~na proporção das células; só mede se a conta diz que cabe
		while at < ORDER.size() - 1:
			var here: Vector3i = SimConfig.PRESETS[ORDER[at]].grid
			var up: Vector3i = SimConfig.PRESETS[ORDER[at + 1]].grid
			var ratio := float(up.x * up.y * up.z) / float(here.x * here.y * here.z)
			if ms * ratio > STEP_BUDGET_UP:
				break
			var ms_up := bench(ORDER[at + 1])
			log.append("%s %.1f ms" % [ORDER[at + 1], ms_up])
			if ms_up > STEP_BUDGET_UP:
				break
			at += 1
			ms = ms_up
	return {"name": ORDER[at], "guess": first, "log": ", ".join(log)}


# ---- 2. governador -----------------------------------------------------------

## Uma vez por frame, com o tempo real do frame (s). Devolve true quando o degrau mudou
## (quem chama aplica LEVELS[level]).
func update(real_delta: float, active: bool) -> bool:
	if not enabled:
		return false
	_clock += real_delta
	if not active:
		_reset()
		return false
	_times.append(real_delta)
	_span += real_delta
	while _span > WINDOW and _times.size() > 1:
		_span -= _times[0]
		_times.remove_at(0)
	if _clock < _hold or _span < WINDOW * 0.9:
		return false
	var sorted := _times.duplicate()
	sorted.sort()
	median_fps = 1.0 / maxf(sorted[sorted.size() >> 1], 1.0e-4)
	if fake_fps > 0.0:
		median_fps = fake_fps
	if median_fps >= FPS_LOW or level >= LEVELS.size() - 1:
		return false
	level += 1
	notice = "qualidade automática: degrau %d de %d (%s) · estava a %.0f fps" % [level, LEVELS.size() - 1, LEVELS[level].label, median_fps]
	_reset()
	_hold = _clock + SETTLE
	return true


func _reset() -> void:
	_times.clear()
	_span = 0.0
