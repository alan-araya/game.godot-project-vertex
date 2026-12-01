extends Node3D
## Project Vortex: orquestra a simulação de vento (GPU), o vilarejo destrutível, os
## detritos, o raymarch do funil e o HUD.
##
## Argumentos do projeto (depois de `--` na linha de comando):
##   --q=low|medium|high|ultra     preset de qualidade (sem isto: escolhido pela GPU, com o
##                                 governador de qualidade ligado; ver AutoQuality)
##   --ef=0..5                     classe do tornado (padrão: 3)
##   --hurricane=0..5              modo furacão (vento reto), categoria Saffir-Simpson
##   --still --at=x,z              tornado parado num ponto (padrão: anda pelo vilarejo)
##   --start=x,z --heading=graus   ponto e rumo iniciais da trajetória
##   --no-village --no-volume --no-particles   desliga uma parte (para medir ou depurar)
##   --detail=1|2                  fratura das casas: 1 paredes e águas inteiras, 2 painéis
##   --seed=N                      semente do vilarejo
##   --cam=wide|street|chase|top|cinema|close|trees   câmera inicial
##   --cam-at=x,y,z --cam-to=x,y,z posição e alvo da câmera (passa por cima de --cam)
##   --hud=0                       esconde o HUD
##   --menu / --no-menu            força ou dispensa a tela inicial (sem argumentos de cena ela aparece;
##                                 com --ef, --hurricane, --shot, --selftest, --profile ou --quit-after, não)
##   --panel                       já abre com o painel de ajustes (tecla G)
##   --mute / --sound              sem som / com som (as execuções automáticas, com --selftest,
##                                 --quit-after ou --quit-after-shot, já começam mudas; tecla M)
##   --no-sound                    não monta o som (para medir o custo dele)
##   --lightning-every=S           intervalo médio entre relâmpagos (padrão 10 s)
##   --panel-test                  depuração: mexe nos sliders do painel por código e imprime o resultado
##   --rain=X --hail=X             chuva (0 desliga, 1 padrão) e granizo fixo (0..1; sem isso, em episódios)
##   --no-rain --no-cables         desliga a chuva e o granizo, ou os cabos dos postes
##   --lightning-at=S[,graus,m]    força um raio aos S segundos (rumo e distância opcionais)
##   --lightning-hold=S            depuração: segura o raio aceso por S segundos (para o screenshot)
##   --audio-dump=<wav>            depuração: grava a saída de áudio (depois do limitador) e salva ao sair
##   --menu-test=ef|hurricane,N,q  depuração: abre a tela inicial e "clica" em começar depois de 2 s
##   --time-scale=X                câmera lenta (0.25) ou acelerado
##   --set=chave=valor,...         parâmetro do solver (chaves de WindSim.u)
##   --look=chave=valor,...        parâmetro do raymarch (chaves de WindVolumeEffect.look)
##   --shot=<png> --shot-after=S --quit-after-shot      screenshot
##   --shot=<base.png> --shot-times=3,6,10 --quit-after-shot   série no tempo
##   --profile=S                   imprime fps, passos/s e tempo de GPU a cada S segundos
##   --diag                        com --profile, mede a divergência antes/depois da projeção
##   --marks                       com --profile, tempo de GPU de cada etapa da velocidade
##   --env=chave=valor,...         depuração do custo da cena: shadows=0|1, shadow_dist=m, splits=2|4,
##                                 atlas=lado, ssao=0|1, glow=0|1 (WorldEnv.debug_set)
##   --hitches                     imprime os engasgos (frames acima de 40 ms) sem o resto do --profile
##   --hitch-ms=X                  limiar do engasgo em ms (padrão 40)
##   --governor=0|1                desliga ou liga o governador de qualidade (sem --q ele já vem ligado)
##   --governor-test=FPS           depuração: o governador age como se o fps mediano fosse este
##   --no-probe --no-render-time   depuração: sem a leitura da sonda, sem a medição de render do Godot
##   --pressure=sor|jacobi --iters=N   solver da pressão e número de varreduras (para medir)
##   --debug-breaks                imprime cada quebra, míssil, vidro e árvore partida, com a posição
##   --no-breaks --no-missiles     desliga a quebra por impacto ou o míssil de vento (para medir)
##   --selftest                    confere a GPU contra o modelo analítico e sai
##   --quit-after=S                sai depois de S segundos

const SIM_DT := SimConfig.SIM_DT

@onready var camera: OrbitCamera = $Camera
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var hud_layer: CanvasLayer = $HUD

var args: Dictionary = {}
var quality: Dictionary
var kit: GpuKit
var model: TornadoModel
var sim: WindSim
var probe: WindProbe
var obstacles: ObstacleMap
var volume: WindVolumeEffect
var world: WorldEnv
var hud: Hud
var village: Village
var debris: DebrisManager
var dust: DustParticles
var bursts: BurstParticles
var rain: RainParticles
var bolt: LightningBolt
var lines: PowerLines
var sound: SoundManager
var ui_layer: CanvasLayer
var panel: TuningPanel
var menu: StartMenu
## qualidade automática: escolha do preset na partida e governador em execução (AutoQuality)
var governor: AutoQuality

## Argumentos que sobrevivem ao recarregar a cena (a tela inicial troca o preset de
## qualidade recarregando tudo): passam por cima dos da linha de comando.
static var restart_args: Dictionary = {}

## pico do vento em relação ao chão pedido ao modelo (m/s): o do preset da classe, ou o do painel
var peak_target := 66.5
## intervalo médio entre relâmpagos (s)
var lightning_interval := 10.0

var sim_time := 0.0
var time_scale := 1.0
var paused := false
var fps := 0.0
var sim_rate := 0.0
var follow := false

var _booted := false
var _clock := 0.0
var _acc := 0.0
var _frames := 0
var _fps_frames := 0
var _fps_time := 0.0
var _sim_steps := 0
var _profile_every := 0.0
var _profile_clock := 0.0
## tempo de física por frame (ms) desde a última linha PERF: soma, pico e amostras
var _phys_sum := 0.0
var _phys_max := 0.0
var _phys_n := 0
## frame mais longo (s) desde a última linha PERF, pelo relógio de verdade (o `delta` do
## Godot é cortado em 8 passos de física, ~133 ms, e esconde os engasgos maiores)
var _worst_frame := 0.0
## relógio do frame anterior (µs) e os tempos reais dos frames do intervalo (ms)
var _last_usec := 0
var _frame_ms := PackedFloat32Array()
var _hitches := 0
## tempo do script deste nó no frame anterior (ms)
var _script_ms := 0.0
## passo do servidor de física (Jolt), medido do fim do último _physics_process do
## DebrisManager até o começo do _process: soma, pico e amostras do intervalo
var _jolt_sum := 0.0
var _jolt_max := 0.0
var _jolt_n := 0
var _jolt_seen := 0
## tempo real somado dos frames que tiveram tick de física e dos que não tiveram
var _tick_ms := 0.0
var _tick_n := 0
var _idle_ms := 0.0
var _idle_n := 0
## contadores de pipelines compilados (Performance.PIPELINE_COMPILATIONS_*) no frame anterior
var _pipelines := PackedInt32Array([0, 0, 0, 0, 0])
## o que aconteceu desde o frame anterior (para explicar um engasgo)
var _marks := PackedStringArray()
var _seen := {"soltas": 0, "quebras": 0, "pedacos": 0, "reciclados": 0, "vidros": 0, "raios": 0, "cabos": 0, "partidas": 0}
## acima disto (ms) o frame conta como engasgo e, com --profile, é impresso
const HITCH_MS := 40.0
## com --profile ou --hitches: mede o tempo real de cada frame e imprime os engasgos
var _track_frames := false
var _hitch_ms := HITCH_MS
var _prev_steps := 0
var _prev_ticks := 0
## tempo de render do viewport (ms, medido pelo Godot) somado desde a última linha PERF
var _render_cpu := 0.0
var _render_gpu := 0.0
var _shot_done := false
var _shot_busy := false
var _shot_index := 0
var _shot_times: Array[float] = []
var _still := false
var _flash := 0.0
var _next_flash := 6.0
var _selftest_done := false
var _rng := RandomNumberGenerator.new()
## sorteios dos raios: gerador próprio, para não mexer na sequência de `_rng`
var _bolt_rng := RandomNumberGenerator.new()
var _forced_strike := -1.0
var _strikes := 0
var _hurricane_category := 3
## classe escolhida pelo usuário (o painel pode levar `model.ef` para outra ao mexer no pico)
var _chosen_ef := 3
var _menu_test_done := false
var _quitting := false
var _panel_test_done := false
## sombra do volume (WindSim.shadow_tex) vista pelos shaders da cena
var _shadow_texture: Texture3DRD


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	args = _parse_args()
	if not restart_args.is_empty():
		args.merge(restart_args, true)
		restart_args = {}
	# Sem --q o preset é escolhido pela GPU (palpite pelo nome + medição de alguns passos do
	# solver) e o governador de qualidade fica ligado. --q=... desliga os dois.
	var auto := not args.has("q")
	var preset_name := str(args.get("q", "high"))
	if auto:
		var pick := AutoQuality.choose(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type())
		preset_name = str(pick.name)
		print("Qualidade automática: %s · palpite pelo nome: %s · passo do solver medido: %s -> preset %s (em %d ms)" % [
			RenderingServer.get_video_adapter_name(), pick.guess, pick.log, pick.name, Time.get_ticks_msec() - t0])
	quality = SimConfig.preset(preset_name)
	quality["auto"] = auto
	governor = AutoQuality.new()
	governor.enabled = (auto or str(args.get("governor", "0")) == "1") and str(args.get("governor", "1")) != "0" and not args.has("selftest")
	governor.fake_fps = float(args.get("governor-test", 0.0))
	if governor.fake_fps > 0.0:
		governor.enabled = true
	# medições: --pressure=jacobi|sor troca o solver da pressão e --iters=N o número de
	# iterações (Jacobi) ou de varreduras (SOR)
	if args.has("pressure"):
		quality["pressure"] = str(args.pressure)
	if args.has("iters"):
		quality["jacobi"] = int(args.iters)
		quality["sor"] = int(args.iters)
	time_scale = float(args.get("time-scale", 1.0))
	_profile_every = float(args.get("profile", 0.0))
	if _profile_every > 0.0 and not args.has("no-render-time"):
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_track_frames = _profile_every > 0.0 or args.has("hitches")
	_hitch_ms = float(args.get("hitch-ms", HITCH_MS))
	_rng.seed = int(args.get("seed", 7))
	_bolt_rng.seed = int(args.get("seed", 7)) * 7919 + 3
	if args.has("lightning-at"):
		_forced_strike = float(str(args["lightning-at"]).split(",")[0])

	kit = GpuKit.new()
	if not kit.ok:
		push_error("Sem RenderingDevice: rode com o renderizador Forward+ e com janela.")
		return

	# ---- modelo do vórtice --------------------------------------------------
	model = TornadoModel.new()
	model.apply_ef(int(args.get("ef", 3)))
	peak_target = float(TornadoModel.EF_PRESETS[model.ef].peak)
	_chosen_ef = model.ef
	if args.has("hurricane"):
		_hurricane_category = int(args.hurricane)
		model.apply_hurricane(_hurricane_category)
	_place_storm()

	# ---- simulação -----------------------------------------------------------
	sim = WindSim.new(kit, quality, model)
	if not sim.ready:
		push_error("Falha ao montar a simulação (veja os erros de shader acima).")
		return
	for pair in str(args.get("set", "")).split(",", false):
		var kv := pair.split("=")
		if kv.size() == 2 and sim.u.has(kv[0]):
			sim.u[kv[0]] = float(kv[1])
		else:
			push_warning("--set: parâmetro desconhecido: " + pair)
	sim.detail_marks = args.has("marks")
	probe = WindProbe.new(sim, model)
	obstacles = ObstacleMap.new(sim.obst_size)

	RenderingServer.global_shader_parameter_set(&"wind_vel", sim.vel_texture.get_rid())
	RenderingServer.global_shader_parameter_set(&"wind_noise", sim.noise_texture.get_rid())
	RenderingServer.global_shader_parameter_set(&"wind_box_min", SimConfig.BOX_MIN)
	RenderingServer.global_shader_parameter_set(&"wind_box_size", SimConfig.BOX_SIZE)
	# sombra do funil e da nuvem de detritos no chão, nas casas e nas árvores
	_shadow_texture = GpuKit.as_texture_3d(sim.shadow_tex)
	RenderingServer.global_shader_parameter_set(&"wind_shadow", _shadow_texture.get_rid())
	RenderingServer.global_shader_parameter_set(&"wind_sun_dir", SimConfig.SUN_DIR.normalized())

	# ---- mundo ---------------------------------------------------------------
	world = WorldEnv.new()
	world.setup(self, world_environment)
	# medições do custo de cada parte da cena (--env=chave=valor,...)
	for pair in str(args.get("env", "")).split(",", false):
		var ev := pair.split("=")
		if ev.size() == 2:
			world.debug_set(ev[0], float(ev[1]))

	debris = DebrisManager.new()
	debris.name = "Debris"
	add_child(debris)
	debris.setup(probe, model, sim, obstacles)
	debris.debug = args.has("debug-debris")
	debris.log_events = args.has("debug-breaks")
	debris.enable_breaks = not args.has("no-breaks")
	debris.enable_missiles = not args.has("no-missiles")

	if not args.has("no-particles"):
		bursts = BurstParticles.new()
		add_child(bursts)
		bursts.setup(quality)
		debris.bursts = bursts
		dust = DustParticles.new()
		add_child(dust)
		dust.setup(quality)
		BurstParticles.bind_wind(dust, sim.vel_texture)
		BurstParticles.bind_wind(bursts, sim.vel_texture)
		if not args.has("no-rain") and not args.has("selftest"):
			rain = RainParticles.new()
			add_child(rain)
			rain.setup(quality, sim.vel_texture)
			rain.rain_gain = float(args.get("rain", 1.0))
			if args.has("hail"):
				rain.hail_override = float(args.hail)

	# ---- raio e som ----------------------------------------------------------
	bolt = LightningBolt.new()
	add_child(bolt)
	bolt.hold = float(args.get("lightning-hold", 0.0))
	sound = SoundManager.new()
	add_child(sound)
	var quiet := args.has("mute") or ((args.has("selftest") or args.has("quit-after") or args.has("quit-after-shot")) and not args.has("sound"))
	sound.setup(debris, quiet, str(args.get("audio-dump", "")), not args.has("no-sound"))
	lightning_interval = float(args.get("lightning-every", lightning_interval))

	if not args.has("no-village") and not args.has("selftest"):
		village = Village.new()
		village.name = "Village"
		add_child(village)
		if not args.has("no-cables"):
			lines = PowerLines.new()
			add_child(lines)
			# o vilarejo refeito (tecla R) refaz os cabos
			village.built.connect(func() -> void: lines.build(village.poles))
		village.build(debris, int(args.get("detail", 2)), int(args.get("seed", 7)))

	# ---- raymarch --------------------------------------------------------------
	volume = WindVolumeEffect.new()
	volume.setup(sim, quality)
	volume.cam_near = camera.near
	volume.cam_far = camera.far
	for pair in str(args.get("look", "")).split(",", false):
		var lv := pair.split("=")
		if lv.size() == 2 and volume.look.has(lv[0]):
			volume.look[lv[0]] = float(lv[1])
		else:
			push_warning("--look: parâmetro desconhecido: " + pair)
	var compositor := Compositor.new()
	compositor.compositor_effects = [volume]
	if not args.has("no-volume"):
		camera.compositor = compositor

	# ---- HUD ---------------------------------------------------------------------
	hud = Hud.new()
	hud_layer.add_child(hud)
	hud.setup(quality, sim.grid, RenderingServer.get_video_adapter_name())
	if str(args.get("hud", "1")) == "0":
		hud_layer.visible = false

	# ---- painel de ajustes e tela inicial (camada própria, por cima do HUD) ----
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UI"
	ui_layer.layer = 2
	add_child(ui_layer)
	panel = TuningPanel.new()
	ui_layer.add_child(panel)
	panel.setup(self)
	panel.visible = args.has("panel")

	_apply_camera_arg(str(args.get("cam", "wide")))
	if args.has("cam-at") and args.has("cam-to"):
		camera.cinematic = false
		camera.place(_vec3_arg(str(args["cam-at"])), _vec3_arg(str(args["cam-to"])))
	if _menu_wanted():
		_open_menu()

	print("Vortex: preset %s · grade %dx%dx%d (%.1f M células, h = %.2f m) · %s · GPU %s · shaders em %d ms" % [
		quality.name, sim.grid.x, sim.grid.y, sim.grid.z, sim.cells / 1e6, sim.cell, _storm_label(),
		RenderingServer.get_video_adapter_name(), Time.get_ticks_msec() - t0])
	# fechar a janela também passa por _quit()
	get_tree().auto_accept_quit = false
	_booted = true


func _exit_tree() -> void:
	_booted = false
	if sound != null:
		sound.finish()
	RenderingServer.global_shader_parameter_set(&"rain_wet", 0.0)
	for key: StringName in [&"wind_vel", &"wind_noise", &"wind_shadow"]:
		RenderingServer.global_shader_parameter_set(key, RID())
	if _shadow_texture != null:
		_shadow_texture.texture_rd_rid = RID()
	if camera != null:
		camera.compositor = null
	if volume != null:
		volume.dispose()
	if sim != null:
		sim.dispose()
	if kit != null:
		kit.free_all()


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var body := a.substr(2)
		var eq := body.find("=")
		if eq < 0:
			out[body] = true
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out


static func _vec2_arg(text: String, fallback: Vector2) -> Vector2:
	var parts := text.split(",")
	if parts.size() != 2:
		return fallback
	return Vector2(float(parts[0]), float(parts[1]))


static func _vec3_arg(text: String) -> Vector3:
	var parts := text.split(",")
	if parts.size() != 3:
		return Vector3.ZERO
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


func _storm_label() -> String:
	if model.mode == 1:
		return "furacão, %.0f m/s a 10 m" % model.ambient.length()
	return "tornado %s, vmax %.0f m/s, núcleo %.0f m" % [TornadoModel.EF_PRESETS[model.ef].name, model.vmax, model.core_radius]


## Posição e rumo iniciais da tempestade.
func _place_storm() -> void:
	_still = args.has("still") or args.has("selftest")
	if _still:
		var at := _vec2_arg(str(args.get("at", "0,0")), Vector2.ZERO)
		model.center = Vector3(at.x, 0.0, at.y)
		model.translation = Vector3.ZERO
		model.intensity = 1.0
		return
	var start := _vec2_arg(str(args.get("start", "-230,22")), Vector2(-230.0, 22.0))
	var heading := deg_to_rad(float(args.get("heading", -6.0)))
	var speed := float(TornadoModel.EF_PRESETS[model.ef].translation)
	model.center = Vector3(start.x, 0.0, start.y)
	model.translation = Vector3(cos(heading), 0.0, sin(heading)) * speed
	model.intensity = 0.0 if not args.has("start") else 1.0


## Quando o tornado sai de cena, entra outro por um rumo sorteado, mirando o vilarejo.
func _respawn_storm() -> void:
	var bearing := _rng.randf() * TAU
	var from := Vector2(cos(bearing), sin(bearing)) * 240.0
	var aim := Vector2(_rng.randf_range(-45.0, 45.0), _rng.randf_range(-45.0, 45.0))
	var dir := (aim - from).normalized()
	model.center = Vector3(from.x, 0.0, from.y)
	model.translation = Vector3(dir.x, 0.0, dir.y) * model.translation.length()
	model.intensity = 0.0


## Toda saída passa por aqui: para os sons e dá alguns frames para o servidor de áudio
## soltar os laços (sair com um laço tocando deixa o stream "em uso" no fim do processo; a
## limpeza é feita por frame do laço principal, não por tempo).
func _quit(code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	if sound != null:
		sound.finish()
	for i in 10:
		await get_tree().process_frame
	get_tree().quit(code)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


## A tela inicial aparece quando o programa abre sem argumentos de cena. As execuções
## automáticas (testes, medições, screenshots) nunca param nela.
func _menu_wanted() -> bool:
	if args.has("no-menu"):
		return false
	if args.has("menu") or args.has("menu-test"):
		return true
	for key: String in ["ef", "hurricane", "shot", "selftest", "profile", "quit-after"]:
		if args.has(key):
			return false
	return true


func _open_menu() -> void:
	menu = StartMenu.new()
	ui_layer.add_child(menu)
	menu.setup(str(quality.name), model.ef)
	menu.start_requested.connect(_on_start)
	# a cena roda ao fundo com a câmera automática
	camera.cinematic = true
	hud_layer.visible = false
	panel.visible = false
	print("Tela inicial aberta (Enter começa; --no-menu dispensa)")


func _on_start(kind: String, level: int, quality_name: String) -> void:
	print("Tela inicial: %s %d, preset %s" % [kind, level, quality_name])
	if quality_name != str(quality.name):
		# outra grade: tudo da GPU é refeito, então a cena é recarregada com a escolha
		restart_args = {"q": quality_name, kind: str(level), "no-menu": true}
		sound.finish()
		get_tree().reload_current_scene.call_deferred()
		return
	menu.queue_free()
	menu = null
	hud_layer.visible = str(args.get("hud", "1")) != "0"
	if kind == "hurricane":
		_hurricane_category = level
		model.apply_hurricane(level)
		print("Tempestade: " + _storm_label())
	else:
		model.mode = 0
		set_ef(level)
	_place_storm()
	model.intensity = 0.0
	if village != null and debris.released_total > 0:
		village.rebuild()
	_apply_camera_arg(str(args.get("cam", "wide")))
	panel.refresh()


## Refaz a bisseção do vmax para o pico pedido (o painel chama depois de mexer no pico,
## no raio, na razão de giro, na translação ou nos subvórtices).
func recalibrate() -> void:
	if model.mode != 0:
		return
	model.calibrate_peak(peak_target)
	model.ef = clampi(TornadoModel.ef_of(peak_target), 0, 5)


func set_translation_speed(speed: float) -> void:
	var dir := model.translation.normalized() if model.translation.length() > 0.01 else Vector3(1.0, 0.0, 0.0)
	model.translation = dir * speed
	_still = speed < 0.01


## Volta a tempestade ao preset da classe (ou da categoria) atual.
func restore_storm() -> void:
	if model.mode == 1:
		model.apply_hurricane(_hurricane_category)
	else:
		set_ef(_chosen_ef)


func set_ef(level: int) -> void:
	var dir := model.translation.normalized()
	model.apply_ef(level)
	_chosen_ef = model.ef
	peak_target = float(TornadoModel.EF_PRESETS[model.ef].peak)
	if _still:
		model.translation = Vector3.ZERO
	elif dir.length() > 0.5:
		model.translation = dir * float(TornadoModel.EF_PRESETS[model.ef].translation)
	print("Tempestade: " + _storm_label())
	if panel != null:
		panel.refresh()


func _apply_camera_arg(cam_name: String) -> void:
	camera.cinematic = false
	match cam_name:
		"street":
			camera.place(Vector3(58.0, 2.2, 9.0), Vector3(-20.0, 16.0, 6.0))
		"chase":
			camera.place(model.center + Vector3(-95.0, 14.0, 70.0), model.center + Vector3(0.0, 30.0, 0.0))
			follow = true
		"top":
			camera.place(Vector3(0.0, 330.0, 60.0), Vector3(0.0, 0.0, 0.0))
		"cinema":
			camera.cinematic = true
		"close":
			camera.place(Vector3(38.0, 9.0, 44.0), Vector3(0.0, 9.0, 0.0))
		"trees":
			# de perto num grupo de árvores (semente 7: carvalhos, arbusto, conífera e um álamo ao fundo),
			# com o sol pelas costas e fora do caminho do tornado
			camera.place(Vector3(-45.0, 3.4, -63.0), Vector3(-27.0, 5.6, -85.0))
		_:
			camera.place(Vector3(150.0, 26.0, 165.0), Vector3(0.0, 42.0, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).physical_keycode
	if menu != null:
		# com a tela inicial aberta só valem Enter e Esc
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			menu.confirm()
		elif key == KEY_ESCAPE:
			_quit()
		return
	match key:
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if model.mode == 1:
				_hurricane_category = key - KEY_0
				model.apply_hurricane(_hurricane_category)
				panel.refresh()
				print("Tempestade: " + _storm_label())
			else:
				set_ef(key - KEY_0)
		KEY_T:
			model.mode = 0
			set_ef(_chosen_ef)
		KEY_U:
			_hurricane_category = 3
			model.apply_hurricane(3)
			panel.refresh()
			print("Tempestade: " + _storm_label())
		KEY_G:
			panel.toggle()
		KEY_M:
			sound.set_muted(not sound.muted)
		KEY_SPACE:
			paused = not paused
		KEY_F:
			follow = not follow
		KEY_C:
			camera.cinematic = not camera.cinematic
		KEY_H:
			hud_layer.visible = not hud_layer.visible
		KEY_R:
			if village != null:
				village.rebuild()
		KEY_P:
			_still = not _still
			if _still:
				model.translation = Vector3.ZERO
			else:
				model.translation = Vector3(float(TornadoModel.EF_PRESETS[model.ef].translation), 0.0, 0.0)
		KEY_BRACKETLEFT:
			time_scale = maxf(0.125, time_scale * 0.5)
		KEY_BRACKETRIGHT:
			time_scale = minf(2.0, time_scale * 2.0)
		KEY_ESCAPE:
			_quit()


## Setas: o usuário dirige o tornado.
func _steer(delta: float) -> void:
	if model.mode == 1:
		return
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		dir.z -= 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		dir.z += 1.0
	if dir == Vector3.ZERO:
		return
	# em relação à câmera, no plano do chão
	var fwd := -camera.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := camera.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var want := (right * dir.x - fwd * dir.z).normalized()
	var speed := maxf(model.translation.length(), float(TornadoModel.EF_PRESETS[model.ef].translation))
	model.translation = model.translation.lerp(want * speed, 1.0 - exp(-delta * 2.5))
	_still = false


## Um passo de simulação: sempre 1/60 s, não importa a taxa do monitor.
func _sim_step() -> void:
	model.advance(SIM_DT)
	# nasce fraco e ganha força em ~7 s (o funil desce da nuvem; o furacão chega aos poucos)
	model.intensity = minf(1.0, model.intensity + SIM_DT / 7.0)
	if model.mode == 0 and not _still:
		var c := Vector2(model.center.x, model.center.z)
		if c.length() > 290.0 and c.dot(Vector2(model.translation.x, model.translation.z)) > 0.0:
			_respawn_storm()
	if obstacles.rebuild():
		sim.set_obstacles(obstacles.heights)
		mark("mapa de obstáculos refeito")
	RenderingServer.call_on_render_thread(sim.step_gpu.bind(sim.prepare_step()))
	sim_time += SIM_DT
	_sim_steps += 1


func _process(delta: float) -> void:
	if not _booted:
		return
	var frame_start := Time.get_ticks_usec()
	var real_ms := (frame_start - _last_usec) / 1000.0 if _last_usec > 0 else delta * 1000.0
	_last_usec = frame_start
	if _track_frames:
		_track_frame(real_ms, frame_start)
	if governor.update(real_ms / 1000.0, not paused and menu == null):
		_apply_quality_level()
	_clock += delta
	_frames += 1
	_worst_frame = maxf(_worst_frame, real_ms / 1000.0)
	_steer(delta)

	var steps := 0
	if not paused:
		_acc += minf(delta, 0.05) * time_scale
		while _acc >= SIM_DT and steps < 2:
			_sim_step()
			_acc -= SIM_DT
			steps += 1
		if _acc > SIM_DT:
			_acc = 0.0
	_prev_steps = steps
	if steps > 0:
		RenderingServer.call_on_render_thread(sim.after_steps_gpu)
		if _frames % 3 == 0 and not args.has("no-probe"):
			RenderingServer.call_on_render_thread(probe.request_gpu)
	debris.time_scale = 0.0 if paused else time_scale

	if menu != null and args.has("menu-test") and not _menu_test_done and _clock > 2.0:
		_menu_test()
	if args.has("panel-test") and not _panel_test_done and _clock > 6.0:
		_panel_test_done = true
		panel.self_test()
	_lightning(delta)
	volume.sync_model(model)
	volume.post_time = sim_time
	volume.flash = _flash
	RenderingServer.global_shader_parameter_set(&"wind_time", sim_time)
	if dust != null:
		dust.update(steps * SIM_DT, model)
	if bursts != null:
		bursts.update(steps * SIM_DT)

	camera.cinema_center = model.center if model.mode == 0 else Vector3.ZERO
	if follow and not camera.cinematic and model.mode == 0:
		camera.target = camera.target.lerp(model.center + Vector3(0.0, 30.0, 0.0), 1.0 - exp(-delta * 2.0))
		camera._goal_target = camera.target
	camera.update(delta, sim_time)

	# ---- atmosfera e som (depois da câmera: a chuva e o ouvinte andam com ela) ----
	var listener := camera.global_position
	if rain != null:
		rain.update(steps * SIM_DT, delta, model, camera, _flash)
	if lines != null:
		lines.update(steps * SIM_DT)
	sound.update(delta, camera, model, probe.wind_at(listener).length(),
		rain.rate_at_camera if rain != null else 0.0, rain.hail_at_camera if rain != null else 0.0, 0.0 if paused else time_scale)

	_measure(delta)
	hud.set_state(self)
	if args.has("selftest"):
		_selftest()
	_auto_shot()
	if args.has("quit-after") and _clock >= float(args["quit-after"]):
		_quit()
	_script_ms = (Time.get_ticks_usec() - frame_start) / 1000.0


## O governador baixou um degrau: aplica o que ele pede (nada disto muda a física; a grade
## do solver fica como está) e avisa no HUD.
func _apply_quality_level() -> void:
	var level: Dictionary = AutoQuality.LEVELS[governor.level]
	volume.set_detail(float(quality.scale) * float(level.scale), maxi(16, int(float(quality.steps) * float(level.steps))))
	if dust != null:
		dust.set_fraction(float(level.dust))
	if rain != null:
		rain.set_fraction(float(level.rain))
	world.debug_set("shadow_dist", float(level.shadow))
	world.debug_set("atlas", float(level.atlas))
	world.debug_set("ssao", 1.0 if level.ssao else 0.0)
	hud.set_notice(governor.notice)
	print("GOVERNADOR t=%.1fs %s" % [_clock, governor.notice])


## Anota um acontecimento deste frame (aparece na linha ENGASGO se o frame seguinte demorar).
func mark(text: String) -> void:
	if _track_frames and _marks.size() < 12:
		_marks.append(text)


## Com --profile: guarda o tempo real do frame, mede o passo do Jolt e, se o frame passou
## de HITCH_MS, imprime o que aconteceu desde o anterior (o que se soltou, o que quebrou,
## quantos pipelines o Godot compilou) para achar a causa.
func _track_frame(real_ms: float, now: int) -> void:
	_frame_ms.append(real_ms)
	if debris.ticks_done != _jolt_seen:
		_jolt_seen = debris.ticks_done
		var jolt := (now - debris.last_tick_end) / 1000.0
		_jolt_sum += jolt
		_jolt_max = maxf(_jolt_max, jolt)
		_jolt_n += 1
		_tick_ms += real_ms
		_tick_n += 1
	else:
		_idle_ms += real_ms
		_idle_n += 1
	var counts := PackedInt32Array()
	for monitor: Performance.Monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		counts.append(int(Performance.get_monitor(monitor)))
	var now_seen := {"soltas": debris.released_total, "quebras": debris.breaks_total, "pedacos": debris.fragments_total,
		"reciclados": debris.recycled_total, "vidros": debris.glass_broken, "raios": _strikes,
		"cabos": lines.broken if lines != null else 0, "partidas": debris.trees_snapped}
	if real_ms >= _hitch_ms and _clock > 0.2:
		_hitches += 1
		var what := PackedStringArray()
		for key: String in now_seen:
			var d: int = int(now_seen[key]) - int(_seen[key])
			if d != 0:
				what.append("%s +%d" % [key, d])
		what.append_array(_marks)
		what.append("passos de vento no frame anterior: %d, ticks de física neste: %d" % [_prev_steps, debris.ticks_done - _prev_ticks])
		print("ENGASGO t=%.2fs %.0f ms | script do frame anterior %.1f ms · script da física %.1f ms · jolt %.1f ms | pipelines novos: tela %d malha %d superfície %d desenho %d especialização %d | %s" % [
			_clock, real_ms, _script_ms, debris.script_ms_last, (now - debris.last_tick_end) / 1000.0 if debris.ticks_done > 0 else 0.0,
			counts[0] - _pipelines[0], counts[1] - _pipelines[1], counts[2] - _pipelines[2], counts[3] - _pipelines[3], counts[4] - _pipelines[4],
			", ".join(what) if not what.is_empty() else "nada de novo"])
	_pipelines = counts
	_seen = now_seen
	_prev_ticks = debris.ticks_done
	_marks.clear()


## Relâmpago: sorteia a descarga, acende o raio (LightningBolt) e o clarão, que vem da
## direção dele, e agenda o trovão com o atraso da distância.
func _lightning(delta: float) -> void:
	_next_flash -= delta
	var forced := _forced_strike >= 0.0 and _clock >= _forced_strike
	if forced or (_next_flash <= 0.0 and not args.has("selftest")):
		_next_flash = _bolt_rng.randf_range(0.5, 1.5) * lightning_interval
		var bearing := -1.0
		var range_m := -1.0
		if forced:
			_forced_strike = -1.0
			var parts := str(args["lightning-at"]).split(",")
			if parts.size() >= 3:
				bearing = deg_to_rad(float(parts[1]))
				range_m = float(parts[2])
		var around := camera.global_position
		bolt.strike(_bolt_rng, around, float(sim.u.cloud_base), bearing, range_m)
		world.aim_flash(bolt.light_point(), camera.target)
		var to_bolt := bolt.light_point() - camera.target
		if to_bolt.length_squared() > 1.0:
			volume.flash_dir = to_bolt.normalized()
		mark("raio")
		sound.thunder(bolt.distance, bolt.light_point())
		_strikes += 1
	# o clarão segue os pulsos do raio; de longe ilumina menos (220 m / distância: estimativa)
	_flash = bolt.update(delta) * clampf(220.0 / maxf(bolt.distance, 1.0), 0.3, 1.0)
	world.set_flash(_flash)


## Depuração (--menu-test=ef,4,medium): escolhe na tela inicial e começa, como um clique.
func _menu_test() -> void:
	_menu_test_done = true
	var parts := str(args["menu-test"]).split(",")
	if parts.size() == 3:
		menu.kind = parts[0]
		menu.level = int(parts[1])
		menu.quality = parts[2]
	menu.confirm()


func _measure(dt: float) -> void:
	_fps_frames += 1
	_fps_time += dt
	if _fps_time >= 0.5:
		fps = _fps_frames / _fps_time
		sim_rate = _sim_steps / _fps_time
		_fps_frames = 0
		_fps_time = 0.0
		_sim_steps = 0
	if _profile_every > 0.0:
		_profile_clock += dt
		var viewport_rid := get_viewport().get_viewport_rid()
		_render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
		_render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
		var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_phys_sum += phys
		_phys_max = maxf(_phys_max, phys)
		_phys_n += 1
		if _profile_clock >= _profile_every:
			_profile_clock = 0.0
			var frames := maxf(_phys_n, 1.0)
			# fps do intervalo inteiro pelo relógio de verdade, e o percentil 99 do tempo de frame
			var sorted := _frame_ms.duplicate()
			sorted.sort()
			var total_ms := 0.0
			for ms in sorted:
				total_ms += ms
			var count := sorted.size()
			var p99: float = sorted[mini(count - 1, int(count * 0.99))] if count > 0 else 0.0
			print("PERF t=%.1fs fps=%.1f sim=%.1f Hz volume=%dx%d sonda=%d (atraso %d passos) | %s · pior frame %.0f ms · render méd cpu %.2f gpu %.2f ms · fps int=%.1f · p99 %.1f ms · engasgos %d" % [
				_clock, fps, sim_rate, volume.volume_size.x, volume.volume_size.y, probe.readbacks, probe.latency_frames, _gpu_times(), _worst_frame * 1000.0,
				_render_cpu / frames, _render_gpu / frames, count * 1000.0 / maxf(total_ms, 1.0), p99, _hitches])
			# "frame com tick" contra "frame sem tick": a diferença é o custo médio de um tick de
			# física inteiro (sincronização dos corpos com a cena + scripts + passo do Jolt)
			# (os monitores de corpos ativos e de pares de colisão do Godot dão zero com o Jolt)
			print("DESENHO chamadas %d · primitivas %d · objetos %d | FÍSICA jolt méd %.1f pico %.1f ms · frame com tick %.2f ms, sem tick %.2f ms" % [
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				_jolt_sum / maxf(_jolt_n, 1.0), _jolt_max, _tick_ms / maxf(_tick_n, 1.0), _idle_ms / maxf(_idle_n, 1.0)])
			_tick_ms = 0.0
			_tick_n = 0
			_idle_ms = 0.0
			_idle_n = 0
			_frame_ms.clear()
			_hitches = 0
			_jolt_sum = 0.0
			_jolt_max = 0.0
			_jolt_n = 0
			_worst_frame = 0.0
			_render_cpu = 0.0
			_render_gpu = 0.0
			print("WORLD %s" % debris.stats_line())
			print("SOM %s" % sound.cpu_line())
			print("ATMOSFERA chuva na câmera %.2f · granizo %.2f · chão molhado %.2f · raios %d · cabos arrebentados %d de %d" % [
				rain.rate_at_camera if rain != null else 0.0, rain.hail_at_camera if rain != null else 0.0, rain.wetness if rain != null else 0.0,
				_strikes, lines.broken if lines != null else 0, lines.spans.size() if lines != null else 0])
			if args.has("diag"):
				var d := sim.measure()
				print("DIAG divergência RMS antes=%.4f depois=%.4f 1/s (sobra %.1f%%) · vento máximo na grade %.1f m/s · %d células" % [
					d.before, d.after, 100.0 * d.after / maxf(d.before, 1e-9), d.vmax, d.cells])


## Tempo de GPU (ms) entre marcas consecutivas do último frame capturado.
func _gpu_times() -> String:
	var rd := kit.rd
	var count := rd.get_captured_timestamps_count()
	var parts := PackedStringArray()
	for i in count - 1:
		var ms := float(rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1e6
		if ms >= (0.05 if args.has("marks") else 0.3):
			# com a medição de render ligada o Godot põe as suas marcas: a do viewport é a cena
			var mark := rd.get_captured_timestamp_name(i)
			parts.append("%s %.1f" % ["cena" if mark.begins_with("vp_begin") else mark, ms])
	parts.append("process %.1f" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0))
	parts.append("physics %.1f" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))
	# o valor acima é o do último frame; estes são a média e o pico do intervalo
	parts.append("physics méd %.1f pico %.1f" % [_phys_sum / maxf(_phys_n, 1.0), _phys_max])
	_phys_sum = 0.0
	_phys_max = 0.0
	_phys_n = 0
	return " · ".join(parts)


## Confere o vento da GPU (lido pela sonda) contra o modelo analítico, com o tornado parado.
func _selftest() -> void:
	if _selftest_done or _clock < 10.0 or not probe.has_data():
		return
	_selftest_done = true
	var failures := 0
	var R := model.core_radius
	var sum_err := 0.0
	var n := 0
	print("SELFTEST vento tangencial a 40 m de altura (m/s): raio | GPU | modelo | erro")
	for k: float in [0.5, 1.0, 1.5, 2.0, 3.0]:
		var gpu := 0.0
		var ref := 0.0
		for a in 8:
			var ang := TAU * a / 8.0
			var er := Vector3(cos(ang), 0.0, sin(ang))
			var et := Vector3(er.z, 0.0, -er.x) * model.hand
			var p := model.center + er * (R * k) + Vector3(0.0, 40.0, 0.0)
			gpu += probe.wind_at(p).dot(et) / 8.0
			ref += model.wind_at(p).dot(et) / 8.0
		var err := absf(gpu - ref) / maxf(absf(ref), 1.0)
		sum_err += err
		n += 1
		print("SELFTEST   %.1f R (%5.1f m) | %6.2f | %6.2f | %5.1f%%" % [k, R * k, gpu, ref, err * 100.0])
	var mean_err := sum_err / n
	var ok_profile := mean_err < 0.15
	failures += 0 if ok_profile else 1
	print("SELFTEST perfil tangencial: erro médio %.1f%% (limite 15%%) -> %s" % [mean_err * 100.0, "ok" if ok_profile else "FALHOU"])

	var up := probe.wind_at(model.center + Vector3(R * 0.8, 60.0, 0.0)).y
	var ok_up := up > 2.0
	failures += 0 if ok_up else 1
	print("SELFTEST corrente ascendente a 0,8 R e 60 m: %.1f m/s (modelo %.1f) -> %s" % [
		up, model.wind_at(model.center + Vector3(R * 0.8, 60.0, 0.0)).y, "ok" if ok_up else "FALHOU"])

	var inflow := 0.0
	for a in 8:
		var ang := TAU * a / 8.0
		var er := Vector3(cos(ang), 0.0, sin(ang))
		inflow += probe.wind_at(model.center + er * R * 1.5 + Vector3(0.0, 6.0, 0.0)).dot(er) / 8.0
	var ok_in := inflow < -1.0
	failures += 0 if ok_in else 1
	print("SELFTEST influxo radial a 1,5 R e 6 m: %.1f m/s (negativo = para o eixo) -> %s" % [inflow, "ok" if ok_in else "FALHOU"])

	var d := sim.measure()
	# a grade colocada com Jacobi não zera a divergência; o critério é ela ficar pequena
	# perto da taxa de deformação do próprio vórtice (vmax / R) e cair com a projeção
	var strain := model.vmax / model.core_radius
	var ok_div: bool = d.after < d.before and d.after < 0.05 * strain
	failures += 0 if ok_div else 1
	print("SELFTEST divergência RMS antes=%.4f depois=%.4f 1/s (%.1f%% de vmax/R = %.2f 1/s; limite 5%%) -> %s" % [
		d.before, d.after, 100.0 * d.after / strain, strain, "ok" if ok_div else "FALHOU"])
	var ok_max: bool = d.vmax < model.vmax * 1.6 and d.vmax > model.vmax * 0.7
	failures += 0 if ok_max else 1
	print("SELFTEST vento máximo na grade %.1f m/s (vmax do modelo %.1f) -> %s" % [d.vmax, model.vmax, "ok" if ok_max else "FALHOU"])
	print("SELFTEST %s (%d falhas) · fps %.1f · sim %.1f Hz" % ["PASSOU" if failures == 0 else "FALHOU", failures, fps, sim_rate])
	_quit(0 if failures == 0 else 1)


func _auto_shot() -> void:
	if _shot_done or not args.has("shot"):
		return
	if args.has("shot-times"):
		_auto_shot_series()
		return
	if _clock < float(args.get("shot-after", 6.0)):
		return
	_shot_done = true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := str(args.shot)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := image.save_png(path)
	print("SHOT %s (%dx%d) err=%d fps=%.1f sim=%.1f Hz" % [path, image.get_width(), image.get_height(), err, fps, sim_rate])
	if args.has("quit-after-shot"):
		_quit()


## Série de screenshots numa execução só (para acompanhar a simulação no tempo).
func _auto_shot_series() -> void:
	if _shot_times.is_empty():
		for t in str(args["shot-times"]).split(",", false):
			_shot_times.append(float(t))
	if _shot_busy or _shot_index >= _shot_times.size() or _clock < _shot_times[_shot_index]:
		return
	_shot_busy = true
	var stamp := _shot_times[_shot_index]
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s_%05.1f.png" % [str(args.shot).get_basename(), stamp]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	image.save_png(path)
	print("SHOT %s fps=%.1f sim=%.1f Hz | %s" % [path.get_file(), fps, sim_rate, debris.stats_line()])
	_shot_index += 1
	_shot_busy = false
	if _shot_index >= _shot_times.size():
		_shot_done = true
		if args.has("quit-after-shot"):
			_quit()
