class_name Hud
extends Control
## HUD: título, estado da tempestade (classe, vento medido, déficit de pressão),
## dano no vilarejo, desempenho e atalhos. Tudo montado em código.

const INK := Color("e8e6df")
const DIM := Color(0.91, 0.9, 0.87, 0.62)
const ACCENT := Color("ffb347")

var _storm: Label
var _wind: Label
var _damage: Label
var _perf: Label
var _notice: Label
## aviso passageiro no meio de baixo da tela (velocidade da câmera, vista escolhida)
var _note: Label
var _note_left := 0.0
var _mono: Font
var _clock := 0.0


func _init() -> void:
	name = "HudRoot"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "monospace"])
	_mono = mono


func setup(quality: Dictionary, grid: Vector3i, gpu_name: String) -> void:
	var left := VBoxContainer.new()
	left.position = Vector2(28, 20)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	left.add_child(_label("PROJECT VORTEX", 18, INK))
	left.add_child(_label("vento em GPU · compute shaders · Godot 4.8", 11, DIM))
	left.add_child(_spacer(10))
	_storm = _label("", 22, ACCENT)
	left.add_child(_storm)
	_wind = _label("", 13, INK, _mono)
	left.add_child(_wind)
	left.add_child(_spacer(6))
	_damage = _label("", 13, INK, _mono)
	left.add_child(_damage)

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-330, 20)
	right.custom_minimum_size = Vector2(302, 0)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	_perf = _label("", 12, INK, _mono)
	_perf.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_perf)
	var auto: bool = quality.get("auto", false)
	var info := _label("%s%s · grade %d×%d×%d\n%s" % [quality.name, " (escolhido pela GPU)" if auto else "", grid.x, grid.y, grid.z, gpu_name], 11, DIM, _mono)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(info)
	# aviso do governador de qualidade (vazio enquanto a qualidade está completa)
	_notice = _label("", 11, ACCENT, _mono)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size = Vector2(302, 0)
	right.add_child(_notice)

	var help := _label(
		"CÂMERA  W A S D voa · Q desce · E sobe · Shift ×4 · Ctrl ×¼ · roda: velocidade · botão direito: olhar · botão esquerdo: orbitar (com a roda aproxima) · botão do meio: deslocar\n"
		+ "N entra no núcleo · V sai para a vista larga · F1 vilarejo · F2 rua · F3 de cima · F4 perseguição · F acompanha o tornado · C câmera automática\n"
		+ "0-5 classe EF / categoria · T tornado · U furacão · setas dirigem o tornado · P parar/andar\n"
		+ "espaço pausa · [ ] câmera lenta · R refaz o vilarejo · G ajustes ao vivo · M som · H esconde o painel · Esc sai", 11, DIM)
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(28, -92)
	add_child(help)

	_note = _label("", 15, ACCENT)
	_note.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.position.y = -136
	_note.visible = false
	add_child(_note)


func set_notice(text: String) -> void:
	_notice.text = text


## Aviso passageiro (some sozinho): velocidade da câmera, vista escolhida.
func note(text: String, seconds: float = 1.8) -> void:
	if _note == null:
		return
	_note.text = text
	_note.modulate.a = 1.0
	_note.visible = true
	_note_left = seconds


func _process(delta: float) -> void:
	if _note_left > 0.0:
		_note_left -= delta
		_note.modulate.a = clampf(_note_left / 0.4, 0.0, 1.0)
		if _note_left <= 0.0:
			_note.visible = false


func _label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## Uma vez por frame; o texto só muda 5 vezes por segundo.
func set_state(main: Node) -> void:
	_clock += get_process_delta_time()
	if _clock < 0.2:
		return
	_clock = 0.0
	var model: TornadoModel = main.model
	var debris: DebrisManager = main.debris
	var wind := debris.peak_ground_wind
	var cloud_base: float = main.sim.u.cloud_base
	if model.mode == 1:
		_storm.text = "FURACÃO · %.0f m/s a 10 m (%.0f km/h)" % [model.ambient.length(), model.ambient.length() * 3.6]
		_wind.text = "vento medido a 3 m: %5.1f m/s (%3.0f km/h)" % [wind, wind * 3.6]
	else:
		var nominal: float = main.peak_target * model.intensity
		_storm.text = "TORNADO %s" % TornadoModel.EF_PRESETS[model.ef].name
		_wind.text = "pico em relação ao chão: %5.1f m/s (%3.0f km/h)\nmédia na sonda de 4 m, a 3 m do chão: %5.1f m/s\nnúcleo %.0f m · translação %.0f m/s · déficit de pressão %.0f hPa\nfunil no chão: %s" % [
			nominal, nominal * 3.6, wind,
			model.core_radius, model.translation.length(), model.pressure_deficit(model.center) / 100.0,
			("%.0f m de raio" % model.funnel_radius(0.0, cloud_base)) if model.funnel_radius(0.0, cloud_base) > 0.0 else "não toca (só a nuvem de detritos)"]
	_damage.text = "dano no vilarejo: %3.0f%% · peças soltas %d · no ar %d\nmais rápida %.0f m/s · mais alta %.0f m" % [
		debris.damage_fraction() * 100.0, debris.free.size(), debris.airborne, debris.fastest, debris.highest]
	_perf.text = "%.0f fps · %.0f passos/s%s%s" % [main.fps, main.sim_rate, " · PAUSA" if main.paused else ("" if is_equal_approx(main.time_scale, 1.0) else " · %.2f×" % main.time_scale),
		" · sem som" if main.sound != null and main.sound.muted else ""]
