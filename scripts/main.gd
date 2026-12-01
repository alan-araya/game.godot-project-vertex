extends Node3D
## Project Vortex: orquestra a simulação de vento (GPU), o vilarejo destrutível, os
## detritos, o raymarch do funil e o HUD.
##
## Argumentos do projeto (depois de `--` na linha de comando):
##   --q=low|medium|high|ultra     preset de qualidade (padrão: high)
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
##   --time-scale=X                câmera lenta (0.25) ou acelerado
##   --set=chave=valor,...         parâmetro do solver (chaves de WindSim.u)
##   --look=chave=valor,...        parâmetro do raymarch (chaves de WindVolumeEffect.look)
##   --shot=<png> --shot-after=S --quit-after-shot      screenshot
##   --shot=<base.png> --shot-times=3,6,10 --quit-after-shot   série no tempo
##   --profile=S                   imprime fps, passos/s e tempo de GPU a cada S segundos
##   --diag                        com --profile, mede a divergência antes/depois da projeção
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
var _shot_done := false
var _shot_busy := false
var _shot_index := 0
var _shot_times: Array[float] = []
var _still := false
var _flash := 0.0
var _next_flash := 6.0
var _selftest_done := false
var _rng := RandomNumberGenerator.new()
## sombra do volume (WindSim.shadow_tex) vista pelos shaders da cena
var _shadow_texture: Texture3DRD


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	args = _parse_args()
	quality = SimConfig.preset(str(args.get("q", "high")))
	time_scale = float(args.get("time-scale", 1.0))
	_profile_every = float(args.get("profile", 0.0))
	_rng.seed = int(args.get("seed", 7))

	kit = GpuKit.new()
	if not kit.ok:
		push_error("Sem RenderingDevice: rode com o renderizador Forward+ e com janela.")
		return

	# ---- modelo do vórtice --------------------------------------------------
	model = TornadoModel.new()
	model.apply_ef(int(args.get("ef", 3)))
	if args.has("hurricane"):
		model.apply_hurricane(int(args.hurricane))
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

	if not args.has("no-village") and not args.has("selftest"):
		village = Village.new()
		village.name = "Village"
		add_child(village)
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

	_apply_camera_arg(str(args.get("cam", "wide")))
	if args.has("cam-at") and args.has("cam-to"):
		camera.cinematic = false
		camera.place(_vec3_arg(str(args["cam-at"])), _vec3_arg(str(args["cam-to"])))

	print("Vortex: preset %s · grade %dx%dx%d (%.1f M células, h = %.2f m) · %s · GPU %s · shaders em %d ms" % [
		quality.name, sim.grid.x, sim.grid.y, sim.grid.z, sim.cells / 1e6, sim.cell, _storm_label(),
		RenderingServer.get_video_adapter_name(), Time.get_ticks_msec() - t0])
	_booted = true


func _exit_tree() -> void:
	_booted = false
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


func set_ef(level: int) -> void:
	var dir := model.translation.normalized()
	model.apply_ef(level)
	if _still:
		model.translation = Vector3.ZERO
	elif dir.length() > 0.5:
		model.translation = dir * float(TornadoModel.EF_PRESETS[model.ef].translation)
	print("Tempestade: " + _storm_label())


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
	match key:
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if model.mode == 1:
				model.apply_hurricane(key - KEY_0)
				print("Tempestade: " + _storm_label())
			else:
				set_ef(key - KEY_0)
		KEY_T:
			model.mode = 0
			set_ef(model.ef)
		KEY_U:
			model.apply_hurricane(3)
			print("Tempestade: " + _storm_label())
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
			get_tree().quit()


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
	RenderingServer.call_on_render_thread(sim.step_gpu.bind(sim.prepare_step()))
	sim_time += SIM_DT
	_sim_steps += 1


func _process(delta: float) -> void:
	if not _booted:
		return
	_clock += delta
	_frames += 1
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
	if steps > 0:
		RenderingServer.call_on_render_thread(sim.after_steps_gpu)
		if _frames % 3 == 0:
			RenderingServer.call_on_render_thread(probe.request_gpu)
	debris.time_scale = 0.0 if paused else time_scale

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

	_measure(delta)
	hud.set_state(self)
	if args.has("selftest"):
		_selftest()
	_auto_shot()
	if args.has("quit-after") and _clock >= float(args["quit-after"]):
		get_tree().quit()


func _lightning(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 5.0)
	_next_flash -= delta
	if _next_flash <= 0.0:
		_next_flash = _rng.randf_range(5.0, 16.0)
		_flash = _rng.randf_range(0.5, 1.0)
	# dois pulsos por relâmpago
	var pulse := _flash * (0.6 + 0.4 * sin(_clock * 70.0))
	world.set_flash(pulse * pulse)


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
		var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_phys_sum += phys
		_phys_max = maxf(_phys_max, phys)
		_phys_n += 1
		if _profile_clock >= _profile_every:
			_profile_clock = 0.0
			print("PERF t=%.1fs fps=%.1f sim=%.1f Hz volume=%dx%d sonda=%d (atraso %d passos) | %s" % [
				_clock, fps, sim_rate, volume.volume_size.x, volume.volume_size.y, probe.readbacks, probe.latency_frames, _gpu_times()])
			print("WORLD %s" % debris.stats_line())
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
		if ms >= 0.3:
			parts.append("%s %.1f" % [rd.get_captured_timestamp_name(i), ms])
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
	get_tree().quit(0 if failures == 0 else 1)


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
		get_tree().quit()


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
			get_tree().quit()
