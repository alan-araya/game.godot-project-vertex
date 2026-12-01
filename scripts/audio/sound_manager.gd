class_name SoundManager
extends Node
## Som. Todos os arquivos saem de tools/gen_audio.py (ruído moldado e senoides
## amortecidas; nenhum asset de terceiros) e ficam em assets/audio/.
##
##   rugido do tornado  dois laços (grave e médio) num ponto a 30 m de altura no eixo do
##                      vórtice; volume e tom pela força (vmax × intensidade) e pela distância
##   vento no ouvinte   dois laços (sopro e assobio), pelo vento amostrado na câmera
##   chuva              um laço, pela chuva na câmera; pedras de granizo avulsas
##   eventos            peça que se solta, quebra, bate, vidro: vozes posicionais com teto
##   trovão             atrasado pela distância do raio (340 m/s)
##
## Tudo passa por um limitador no bus Master. O volume de cada camada é calculado aqui
## (em dB) e não pela atenuação do AudioStreamPlayer3D, que só cuida do lado de onde vem
## o som. O custo por frame deste script é medido (`cpu_line`); a mixagem roda na thread
## de áudio do Godot e não entra nessa conta.

const DIR := "res://assets/audio/"
## vozes de evento simultâneas
const VOICES := 12
## Eventos que podem começar por segundo, e quantos de uma vez depois de um silêncio. Com
## o tornado em cima do vilarejo chegam centenas de impactos por segundo: tocar todos vira
## um chiado contínuo e custa vozes; passam os mais importantes e mais próximos.
const EVENTS_PER_SECOND := 11.0
const EVENT_BURST := 3.0
## um evento importante (peça que se solta, quebra, vidro) vale como se estivesse este
## tanto mais perto (m) que uma pancada comum
const PRIORITY_REACH := 80.0
## evento mais longe que isto da câmera não toca (m)
const EVENT_RANGE := 320.0
## distância (m) em que um evento toca no volume nominal; dobrou a distância, -6 dB
const EVENT_UNIT := 14.0
## velocidade do som (m/s): o atraso do trovão
const SOUND_SPEED := 340.0
## altura (m) da fonte do rugido sobre o centro do vórtice
const ROAR_HEIGHT := 30.0
## vmax × intensidade (m/s) em que o rugido toca no volume nominal (um EF4: estimativa)
const ROAR_REFERENCE := 70.0
## teto do limitador (dB) e ganho geral
const CEILING_DB := -1.0

var muted := false
## ganho geral (dB), no painel de ajustes
var master_db := 0.0
## níveis atuais (dB) de cada camada, para o --profile e para a depuração
var levels := {"rugido": -80.0, "grave": -80.0, "vento": -80.0, "assobio": -80.0, "chuva": -80.0}
var events_played := 0
var events_dropped := 0
var thunders := 0

var _rumble: AudioStreamPlayer3D
var _roar: AudioStreamPlayer3D
var _wind_low: AudioStreamPlayer
var _wind_high: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer3D] = []
var _thunder: Array[AudioStreamPlayer3D] = []
var _streams: Dictionary = {}
var _pending: Array[Dictionary] = []
var _thunder_queue: Array[Dictionary] = []
var _clock := 0.0
var _hail_wait := 0.0
var _budget := EVENT_BURST
var _rng := RandomNumberGenerator.new()
var _record: AudioEffectRecord
var _record_path := ""
var _cpu_sum := 0.0
var _cpu_max := 0.0
var _cpu_n := 0
var _cam := Vector3.ZERO
var _ok := false


func setup(debris: DebrisManager, start_muted: bool, record_path: String = "", enabled: bool = true) -> void:
	name = "Sound"
	if not enabled:
		return
	_rng.seed = 2199
	for key: String in ["tornado_rumble", "tornado_roar", "wind_low", "wind_high", "rain"]:
		_load(key, true)
	for key: String in ["thunder_near_1", "thunder_near_2", "thunder_far_1", "thunder_far_2", "wood_crack_1", "wood_crack_2", "wood_crack_3",
			"wood_crack_4", "impact_1", "impact_2", "impact_3", "glass_1", "glass_2", "hail_hit_1", "hail_hit_2"]:
		_load(key, false)
	_ok = _streams.size() == 20
	if not _ok:
		push_warning("Som desligado: faltam arquivos em assets/audio/ (rode tools/gen_audio.py e reimporte).")
		return

	# limitador no Master: a soma das camadas nunca passa do teto
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = CEILING_DB
		limiter.pre_gain_db = 0.0
		limiter.release = 0.15
		AudioServer.add_bus_effect(0, limiter)
	if record_path != "":
		# depuração (--audio-dump=<wav>): grava a saída do Master, depois do limitador
		_record = AudioEffectRecord.new()
		_record.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(0, _record)
		_record.set_recording_active(true)
		_record_path = record_path
	set_muted(start_muted)

	_rumble = _loop_3d("tornado_rumble")
	_roar = _loop_3d("tornado_roar")
	_wind_low = _loop_2d("wind_low")
	_wind_high = _loop_2d("wind_high")
	_rain = _loop_2d("rain")
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		v.unit_size = EVENT_UNIT
		v.max_db = 3.0
		v.max_distance = EVENT_RANGE * 1.3
		v.max_polyphony = 1
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		v.area_mask = 0
		add_child(v)
		_voices.append(v)
	for i in 2:
		var t := AudioStreamPlayer3D.new()
		t.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		t.panning_strength = 0.6
		t.area_mask = 0
		add_child(t)
		_thunder.append(t)

	debris.piece_released.connect(_on_released)
	debris.piece_broken.connect(_on_broken)
	debris.piece_hit.connect(_on_hit)
	debris.glass_shattered.connect(_on_glass)


func _load(key: String, loop: bool) -> void:
	var path := DIR + key + ".wav"
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStreamWAV
	if stream == null:
		return
	# O arquivo é periódico (gerado no domínio da frequência): o laço fecha sem emenda. O
	# laço já vem da importação (assets/audio/*.wav.import: edit/loop_mode=2, PCM sem
	# compressão); isto aqui só vale se alguém reimportar com os padrões.
	if loop and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
	_streams[key] = stream


func _loop_3d(key: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[key]
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.panning_strength = 0.5
	p.volume_db = -80.0
	p.max_db = 6.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	# sem Area3D de reverberação no projeto: máscara 0 poupa a consulta de física por frame
	p.area_mask = 0
	add_child(p)
	p.play(_rng.randf() * 5.0)
	return p


func _loop_2d(key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[key]
	p.volume_db = -80.0
	add_child(p)
	p.play(_rng.randf() * 5.0)
	return p


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)


func is_ready() -> bool:
	return _ok


static func _db(gain: float) -> float:
	return maxf(linear_to_db(maxf(gain, 1.0e-5)), -80.0)


## Uma vez por frame. `wind_speed` é o vento (m/s) na câmera; `rain` e `hail` de 0 a 1;
## `time_scale` 0 em pausa.
func update(delta: float, camera: Camera3D, model: TornadoModel, wind_speed: float, rain: float, hail: float, time_scale: float) -> void:
	if not _ok:
		return
	var t0 := Time.get_ticks_usec()
	_clock += delta
	_cam = camera.global_position
	var k := 1.0 - exp(-delta * 5.0)
	var live := 1.0 if time_scale > 0.0 else 0.0
	# câmera lenta: o som desce de tom junto
	AudioServer.playback_speed_scale = clampf(time_scale, 0.25, 2.0) if time_scale > 0.0 else 1.0
	AudioServer.set_bus_volume_db(0, master_db)

	# ---- rugido do tornado -------------------------------------------------
	var source := model.center + Vector3(0.0, ROAR_HEIGHT, 0.0)
	_rumble.global_position = source
	_roar.global_position = source
	var strength := model.vmax * model.intensity / ROAR_REFERENCE if model.mode == 0 else 0.0
	var dist := _cam.distance_to(source)
	# Espalhamento esférico a partir de dois raios do núcleo: -6 dB cada vez que a distância
	# dobra. O médio perde mais com a distância que o grave (o ar absorve os agudos), então
	# de longe sobra o ronco e de perto entra o rugido: 1,3 e 0,8 do espalhamento (estimativa).
	var spread := -20.0 * log(maxf(dist, model.core_radius * 2.0) / (model.core_radius * 2.0)) / log(10.0)
	var near := clampf(1.0 - dist / 220.0, 0.0, 1.0)
	var roar_db := -2.0 + _db(strength) * 1.5 + spread * 1.3
	var rumble_db := -1.0 + _db(strength) * 1.5 + spread * 0.8 + 5.0 * near
	# mais forte e mais perto = mais grave
	var pitch := clampf(1.12 - 0.22 * minf(strength, 1.3) - 0.1 * near, 0.7, 1.15)
	_fade(_roar, roar_db if live > 0.0 else -80.0, k, &"rugido")
	_fade(_rumble, rumble_db if live > 0.0 else -80.0, k, &"grave")
	_roar.pitch_scale = lerpf(_roar.pitch_scale, pitch, k)
	_rumble.pitch_scale = lerpf(_rumble.pitch_scale, pitch * 0.95, k)

	# ---- vento no ouvinte -----------------------------------------------------
	# a pressão do som de vento cresce mais rápido que a velocidade (aqui U^1,5: estimativa)
	var u := wind_speed
	_fade(_wind_low, (-5.0 + _db(pow(clampf(u / 40.0, 0.0, 1.2), 1.5))) if live > 0.0 else -80.0, k, &"vento")
	_fade(_wind_high, (-9.0 + _db(smoothstep(10.0, 45.0, u))) if live > 0.0 else -80.0, k, &"assobio")
	_wind_low.pitch_scale = lerpf(_wind_low.pitch_scale, 0.8 + 0.5 * clampf(u / 60.0, 0.0, 1.0), k)
	_wind_high.pitch_scale = lerpf(_wind_high.pitch_scale, 0.85 + 0.45 * clampf(u / 60.0, 0.0, 1.0), k)

	# ---- chuva e granizo ----------------------------------------------------------
	_fade(_rain, (-8.0 + _db(rain)) if live > 0.0 else -80.0, k, &"chuva")
	if hail > 0.02 and live > 0.0:
		_hail_wait -= delta
		if _hail_wait <= 0.0:
			# até ~9 pedras por segundo perto do ouvinte
			_hail_wait = _rng.randf_range(0.08, 0.2) / hail
			var at := _cam + Vector3(_rng.randf_range(-12.0, 12.0), -_cam.y * 0.8, _rng.randf_range(-12.0, 12.0))
			_pending.append({"key": "hail_hit_%d" % _rng.randi_range(1, 2), "pos": at, "db": -10.0, "pitch": _rng.randf_range(0.8, 1.4), "rank": 0})

	# ---- eventos: os mais importantes e mais próximos; o resto do frame é descartado ----
	_budget = minf(_budget + delta * EVENTS_PER_SECOND * live, EVENT_BURST)
	if not _pending.is_empty():
		while _budget >= 1.0 and not _pending.is_empty():
			var best := 0
			var best_score := 1.0e12
			for i in _pending.size():
				var e: Dictionary = _pending[i]
				var score: float = _cam.distance_to(e.pos) - float(e.rank) * PRIORITY_REACH
				if score < best_score:
					best_score = score
					best = i
			var pick: Dictionary = _pending[best]
			_pending.remove_at(best)
			if _cam.distance_to(pick.pos) > EVENT_RANGE or live <= 0.0:
				events_dropped += 1
				continue
			_start_voice(pick)
			_budget -= 1.0
		events_dropped += _pending.size()
		_pending.clear()

	# ---- trovões que chegaram -----------------------------------------------------
	if not _thunder_queue.is_empty():
		for i in range(_thunder_queue.size() - 1, -1, -1):
			var th: Dictionary = _thunder_queue[i]
			if _clock >= th.due:
				_thunder_queue.remove_at(i)
				_play_thunder(th)

	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_cpu_sum += ms
	_cpu_max = maxf(_cpu_max, ms)
	_cpu_n += 1


func _fade(player: Node, target_db: float, k: float, key: StringName) -> void:
	var now: float = lerpf(player.volume_db, clampf(target_db, -80.0, 6.0), k)
	player.volume_db = now
	levels[key] = now


## Escolhe uma voz livre; se não houver, rouba a que está mais perto do fim.
func _start_voice(e: Dictionary) -> void:
	var voice: AudioStreamPlayer3D = null
	var oldest := -1.0
	for v in _voices:
		if not v.playing:
			voice = v
			break
		var done := v.get_playback_position() / maxf(v.stream.get_length(), 0.01)
		if done > oldest:
			oldest = done
			voice = v
	voice.stream = _streams[e.key]
	voice.global_position = e.pos
	voice.volume_db = e.db
	voice.pitch_scale = e.pitch
	voice.play()
	events_played += 1


func _queue(key: String, variants: int, pos: Vector3, db: float, pitch: float, rank: int) -> void:
	if not _ok:
		return
	if _pending.size() >= 24:
		events_dropped += 1
		return
	_pending.append({"key": "%s_%d" % [key, _rng.randi_range(1, variants)], "pos": pos, "db": db, "pitch": pitch * _rng.randf_range(0.88, 1.14), "rank": rank})


## Peça maior soa mais grave e mais forte (tom ∝ massa^-0,15: estimativa).
static func _mass_pitch(mass: float) -> float:
	return clampf(pow(maxf(mass, 1.0) / 80.0, -0.15), 0.55, 1.5)


func _on_released(pos: Vector3, kind: int, mass: float) -> void:
	match kind:
		Piece.Kind.CHIMNEY, Piece.Kind.CAR, Piece.Kind.PROP:
			_queue("impact", 3, pos, -4.0, _mass_pitch(mass), 1)
		Piece.Kind.TREE, Piece.Kind.POLE:
			# tronco e poste: estalo longo e grave
			_queue("wood_crack", 4, pos, 3.0, 0.6, 2)
		_:
			_queue("wood_crack", 4, pos, -2.0, _mass_pitch(mass), 1)


func _on_broken(pos: Vector3, _kind: int, mass: float) -> void:
	_queue("wood_crack", 4, pos, 0.0, _mass_pitch(mass) * 1.1, 1)


func _on_hit(pos: Vector3, mass: float, dv: float) -> void:
	# pancada: mais forte quanto maior a variação de velocidade (8 m/s = nominal)
	if mass < 4.0:
		return
	_queue("impact", 3, pos, clampf(-6.0 + 20.0 * log(maxf(dv, 1.0) / 8.0) / log(10.0), -18.0, 3.0), _mass_pitch(mass), 0)


func _on_glass(pos: Vector3) -> void:
	_queue("glass", 2, pos, -3.0, 1.0, 1)


## Trovão de um raio a `distance` metros, na direção de `from`: toca depois de distance / 340 s.
func thunder(distance: float, from: Vector3) -> void:
	if not _ok:
		return
	_thunder_queue.append({"due": _clock + distance / SOUND_SPEED, "dist": distance, "from": from})


func _play_thunder(th: Dictionary) -> void:
	var dist: float = th.dist
	var player := _thunder[thunders % 2]
	# de perto, o estalo; de longe só chega o ronco (o ar absorve os agudos)
	var key := ("thunder_near_%d" if dist < 330.0 else "thunder_far_%d") % _rng.randi_range(1, 2)
	player.stream = _streams[key]
	var from: Vector3 = th.from
	player.global_position = _cam + (from - _cam).normalized() * 40.0
	player.volume_db = clampf(2.0 - 16.0 * log(maxf(dist, 150.0) / 150.0) / log(10.0), -14.0, 2.0)
	player.pitch_scale = _rng.randf_range(0.9, 1.08)
	player.play()
	thunders += 1
	levels["trovao"] = player.volume_db


## Custo do script por frame desde a última chamada, e os níveis: vai na linha PERF.
func cpu_line() -> String:
	if not _ok:
		return "som desligado"
	var avg := _cpu_sum / maxf(_cpu_n, 1.0)
	var peak := _cpu_max
	_cpu_sum = 0.0
	_cpu_max = 0.0
	_cpu_n = 0
	var busy := 0
	for v in _voices:
		if v.playing:
			busy += 1
	return "som %.3f ms (pico %.3f) · dB rugido %.0f grave %.0f vento %.0f assobio %.0f chuva %.0f · vozes %d/%d · eventos %d (descartados %d) · trovões %d%s" % [
		avg, peak, levels.rugido, levels.grave, levels.vento, levels.assobio, levels.chuva, busy, VOICES, events_played, events_dropped, thunders, " · MUDO" if muted else ""]


## Fecha a gravação de depuração (--audio-dump). Chamado na saída.
func finish() -> void:
	AudioServer.playback_speed_scale = 1.0
	if _ok:
		# para tudo: sair (ou recarregar a cena) com um laço tocando deixa o stream preso
		_ok = false
		for child in get_children():
			if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
				child.stop()
	if _record == null or _record_path == "":
		return
	_record.set_recording_active(false)
	var take := _record.get_recording()
	if take != null:
		DirAccess.make_dir_recursive_absolute(_record_path.get_base_dir())
		var err := take.save_to_wav(_record_path)
		print("ÁUDIO gravado em %s (%.1f s) err=%d" % [_record_path, take.get_length(), err])
	_record_path = ""
