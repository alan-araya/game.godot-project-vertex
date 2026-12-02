class_name TuningPanel
extends PanelContainer
## Painel de ajustes ao vivo (tecla G): um slider por parâmetro, com o valor e a unidade
## ao lado, e um botão que restaura os padrões.
##
##   tempestade   parâmetros do TornadoModel. O "pico" é o vento em relação ao chão que a
##                escala EF mede: mexer nele, no raio, na razão de giro, na translação ou nos
##                subvórtices refaz a bisseção de `calibrate_peak` (com um pequeno atraso,
##                para não recalcular a cada pixel que o slider anda).
##   solver       WindSim.TUNABLES (chaves de WindSim.u)
##   imagem       WindVolumeEffect.TUNABLES (chaves de WindVolumeEffect.look)
##   atmosfera    chuva, granizo, relâmpagos, volume do som
##
## Fechado, o painel fica invisível e não recebe o mouse. Nenhum controle pega o foco do
## teclado: as teclas continuam indo para a simulação.

const INK := Hud.INK
const DIM := Hud.DIM
const ACCENT := Hud.ACCENT
const WIDTH := 440.0
## atraso (s) entre soltar o slider e recalibrar o vmax
const RECALIBRATE_DELAY := 0.12
## modos de anti-aliasing do perfil de pós-processamento (SimConfig.POST_BASE.aa)
const AA_MODES: Array[String] = ["none", "fxaa", "smaa", "taa", "msaa2", "msaa4"]
const QUALITY_NAMES: Array[String] = ["muito baixa", "baixa", "média", "alta", "ultra"]

var _main: Node
var _mono: Font
var _list: VBoxContainer
var _rows: Array[Dictionary] = []
var _recalibrate_in := -1.0
var _loading := false
## as primeiras linhas são da tempestade: o "restaurar" as devolve ao preset da classe
var _storm_rows := 0
var _swirl_default := 2.0
var _sub_default := 0.2


func setup(main: Node) -> void:
	_main = main
	name = "TuningPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "monospace"])
	_mono = mono

	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -WIDTH - 20.0
	offset_right = -20.0
	offset_top = 86.0
	offset_bottom = -20.0
	add_theme_stylebox_override("panel", make_box(Color(0.05, 0.06, 0.07, 0.84), Color(1, 1, 1, 0.12)))

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := make_label("AJUSTES AO VIVO", 14, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var reset := make_button("restaurar padrões", 11)
	reset.pressed.connect(_restore)
	head.add_child(reset)
	column.add_child(make_label("G fecha · os valores valem até restaurar ou trocar de classe", 10, DIM))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	scroll.add_child(_list)

	var model: TornadoModel = _main.model
	var sim: WindSim = _main.sim
	var volume: WindVolumeEffect = _main.volume

	_section("TEMPESTADE (MODELO DO VÓRTICE)")
	_row("pico em relação ao chão", "m/s", 25.0, 110.0, func() -> float: return _main.peak_target, _set_peak)
	_row("raio do núcleo", "m", 5.0, 60.0, func() -> float: return model.core_radius, _set_model.bind("core_radius"))
	_row("razão de giro", "", 0.5, 4.0, func() -> float: return model.swirl, _set_model.bind("swirl"))
	_row("translação", "m/s", 0.0, 25.0, func() -> float: return model.translation.length(), _set_translation)
	_row("subvórtices", "", 0.0, 6.0, func() -> float: return float(model.subvortices), _set_model.bind("subvortices"), 1.0)
	_row("força dos subvórtices", "× vmax", 0.0, 0.5, func() -> float: return model.sub_strength, _set_model.bind("sub_strength"))
	_row("duas células", "", 0.0, 1.0, func() -> float: return model.two_cell, func(v: float) -> void: model.two_cell = v)
	_row("vento do furacão a 10 m", "m/s", 15.0, 90.0, func() -> float: return model.ambient.length(), _set_hurricane)
	_storm_rows = _rows.size()
	_swirl_default = model.swirl
	_sub_default = model.sub_strength
	_row("base da nuvem", "m", 150.0, 320.0, func() -> float: return float(sim.u.cloud_base), func(v: float) -> void: sim.u.cloud_base = v)

	_section("SOLVER DO VENTO")
	for t: Array in WindSim.TUNABLES:
		var key: String = t[0]
		var parts := _split_unit(t[1])
		_row(parts[0], parts[1], t[2], t[3], func() -> float: return float(sim.u[key]), func(v: float) -> void: sim.u[key] = v)

	_section("IMAGEM (RAYMARCH)")
	for t: Array in WindVolumeEffect.TUNABLES:
		var key: String = t[0]
		var parts := _split_unit(t[1])
		_row(parts[0], parts[1], t[2], t[3], func() -> float: return float(volume.look[key]), func(v: float) -> void: volume.look[key] = v)

	var world: WorldEnv = _main.world
	if world != null and not world.post.is_empty():
		_section("PÓS-PROCESSAMENTO (PERFIL %s)" % str(world.post.name).to_upper())
		_row("anti-aliasing", "", 0.0, AA_MODES.size() - 1.0, func() -> float: return float(maxi(AA_MODES.find(str(world.post.aa)), 0)),
			func(v: float) -> void: _set_post("aa", AA_MODES[clampi(roundi(v), 0, AA_MODES.size() - 1)]), 1.0,
			func(v: float) -> String: return str(AA_MODES[clampi(roundi(v), 0, AA_MODES.size() - 1)]).to_upper())
		_row("oclusão de ambiente (SSAO)", "", -1.0, 4.0, func() -> float: return float(world.post.ssao_q) if int(world.post.ssao) != 0 else -1.0,
			_set_post_level.bind("ssao"), 1.0,
			func(v: float) -> String: return "desligada" if v < 0.0 else QUALITY_NAMES[clampi(roundi(v), 0, 4)])
		_row("luz indireta de tela (SSIL)", "", -1.0, 4.0, func() -> float: return float(world.post.ssil_q) if int(world.post.ssil) != 0 else -1.0,
			_set_post_level.bind("ssil"), 1.0,
			func(v: float) -> String: return "desligada" if v < 0.0 else QUALITY_NAMES[clampi(roundi(v), 0, 4)])
		_row("penumbra do sol (PCSS)", "°", 0.0, 3.0, func() -> float: return float(world.post.sun_angle), func(v: float) -> void: _set_post("sun_angle", v))
		_row("glow: intensidade", "", 0.0, 1.0, func() -> float: return float(world.post.glow_intensity), func(v: float) -> void: _set_post("glow_intensity", v))
		_row("glow: limiar HDR", "", 0.0, 4.0, func() -> float: return float(world.post.glow_threshold), func(v: float) -> void: _set_post("glow_threshold", v))

	_section("ATMOSFERA E SOM")
	if _main.rain != null:
		var rain: Rain = _main.rain
		_row("chuva", "×", 0.0, 1.5, func() -> float: return rain.rain_gain, func(v: float) -> void: rain.rain_gain = v)
		_row("granizo", "", -0.05, 1.0, func() -> float: return maxf(rain.hail_override, -0.05),
			func(v: float) -> void: rain.hail_override = v if v >= 0.0 else -1.0, 0.0,
			func(v: float) -> String: return "auto" if v < 0.0 else "%.2f" % v)
	_row("intervalo dos relâmpagos", "s", 2.0, 40.0, func() -> float: return _main.lightning_interval, func(v: float) -> void: _main.lightning_interval = v)
	if _main.sound != null:
		var sound: SoundManager = _main.sound
		_row("volume do som", "dB", -30.0, 6.0, func() -> float: return sound.master_db, func(v: float) -> void: sound.master_db = v)

	# o padrão de cada linha é o valor que ela tinha ao abrir o programa
	for r in _rows:
		r.default = r.getter.call()
	refresh()


static func make_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
	return box


static func make_label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Botão no estilo do HUD: texto claro, fundo translúcido, âmbar quando marcado.
static func make_button(text: String, size: int, toggle: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.07, 0.05))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.08, 0.07, 0.05))
	var normal := make_box(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.2))
	var hover := make_box(Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.4))
	var pressed := make_box(ACCENT, ACCENT)
	for box: StyleBoxFlat in [normal, hover, pressed]:
		box.content_margin_top = 5.0
		box.content_margin_bottom = 5.0
		box.content_margin_left = 12.0
		box.content_margin_right = 12.0
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## "relaxamento para o modelo (1/s)" -> ["relaxamento para o modelo", "1/s"]
static func _split_unit(text: String) -> PackedStringArray:
	var open := text.rfind(" (")
	if open > 0 and text.ends_with(")"):
		return PackedStringArray([text.substr(0, open), text.substr(open + 2, text.length() - open - 3)])
	return PackedStringArray([text, ""])


func _section(title: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	_list.add_child(gap)
	_list.add_child(make_label(title, 10, ACCENT))


func _row(label: String, unit: String, lo: float, hi: float, getter: Callable, setter: Callable, step: float = 0.0, format: Callable = Callable()) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	_list.add_child(line)
	var name_label := make_label(label, 11, INK)
	name_label.custom_minimum_size = Vector2(172, 0)
	name_label.clip_text = true
	line.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step if step > 0.0 else (hi - lo) / 400.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	line.add_child(slider)
	var value_label := make_label("", 11, INK, _mono)
	value_label.custom_minimum_size = Vector2(92, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value_label)
	var span := hi - lo
	var decimals := 0 if step >= 1.0 else (1 if span >= 20.0 else (2 if span >= 1.0 else (3 if span >= 0.05 else 4)))
	var row := {"slider": slider, "label": value_label, "getter": getter, "setter": setter, "unit": unit, "decimals": decimals, "format": format, "default": 0.0}
	_rows.append(row)
	slider.value_changed.connect(func(v: float) -> void:
		_show_value(row, v)
		if not _loading:
			setter.call(v))


func _show_value(row: Dictionary, v: float) -> void:
	var format: Callable = row.format
	var text: String = format.call(v) if format.is_valid() else ("%." + str(row.decimals) + "f") % v
	var unit: String = row.unit
	(row.label as Label).text = text if unit == "" else "%s %s" % [text, unit]


## Relê todos os valores (depois de trocar de classe EF pelo teclado, por exemplo).
func refresh() -> void:
	_loading = true
	for r in _rows:
		var v: float = r.getter.call()
		(r.slider as HSlider).set_value_no_signal(v)
		_show_value(r, v)
	_loading = false


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func _restore() -> void:
	# a tempestade volta ao preset da classe atual; o resto, ao valor de partida
	var model: TornadoModel = _main.model
	model.swirl = _swirl_default
	model.sub_strength = _sub_default
	_main.restore_storm()
	for r in _rows.slice(_storm_rows):
		r.setter.call(r.default)
	_recalibrate_in = -1.0
	refresh()


## Muda uma chave do perfil de pós-processamento e reaplica (vale até restaurar).
func _set_post(key: String, value: Variant) -> void:
	var world: WorldEnv = _main.world
	world.post[key] = value
	world.refresh_post()


## SSAO e SSIL: -1 desliga, 0..4 é a qualidade.
func _set_post_level(v: float, key: String) -> void:
	var world: WorldEnv = _main.world
	world.post[key] = 1 if v >= 0.0 else 0
	_set_post(key + "_q", maxi(roundi(v), 0))


func _set_peak(v: float) -> void:
	_main.peak_target = v
	_recalibrate_in = RECALIBRATE_DELAY


## Parâmetro do modelo que muda o pico em relação ao chão: recalibra o vmax em seguida.
func _set_model(v: float, property: String) -> void:
	var model: TornadoModel = _main.model
	if property == "subvortices":
		model.subvortices = roundi(v)
	else:
		model.set(property, v)
	_recalibrate_in = RECALIBRATE_DELAY


func _set_translation(v: float) -> void:
	_main.set_translation_speed(v)
	_recalibrate_in = RECALIBRATE_DELAY


func _set_hurricane(v: float) -> void:
	var model: TornadoModel = _main.model
	if model.mode == 1:
		model.ambient = model.ambient.normalized() * v


func _process(delta: float) -> void:
	if _recalibrate_in < 0.0:
		return
	_recalibrate_in -= delta
	if _recalibrate_in < 0.0:
		_main.recalibrate()


## Depuração (--panel-test): mexe nos sliders como o mouse mexeria e imprime o que mudou.
func self_test() -> void:
	var model: TornadoModel = _main.model
	var sim: WindSim = _main.sim
	print("PAINEL %d linhas · antes: pico %.1f m/s, vmax %.1f, núcleo %.0f m, base da nuvem %.0f m, funil no chão %.1f m" % [
		_rows.size(), _main.peak_target, model.vmax, model.core_radius, float(sim.u.cloud_base), model.funnel_radius(0.0, float(sim.u.cloud_base))])
	var by_name := {}
	for i in _rows.size():
		by_name[((_rows[i].slider as HSlider).get_parent().get_child(0) as Label).text] = _rows[i]
	(by_name["pico em relação ao chão"].slider as HSlider).value = 90.0
	(by_name["raio do núcleo"].slider as HSlider).value = 40.0
	(by_name["base da nuvem"].slider as HSlider).value = 180.0
	(by_name["turbulência"].slider as HSlider).value = 1.0
	(by_name["opacidade do volume"].slider as HSlider).value = 2.0
	var t0 := Time.get_ticks_usec()
	_main.recalibrate()
	_recalibrate_in = -1.0
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("PAINEL depois: pico pedido %.1f, pico medido no modelo %.1f m/s, vmax %.1f, classe EF%d, núcleo %.0f m, base %.0f m, funil no chão %.1f m, turbulência %.2f, opacidade %.2f · recalibrar levou %.0f ms" % [
		_main.peak_target, model.peak_ground_wind(), model.vmax, model.ef, model.core_radius, float(sim.u.cloud_base),
		model.funnel_radius(0.0, float(sim.u.cloud_base)), float(sim.u.turbulence), float((_main.volume as WindVolumeEffect).look.dens_gain), ms])
	_restore()
	print("PAINEL restaurado: pico %.1f m/s, vmax %.1f, núcleo %.0f m, base %.0f m, turbulência %.2f, opacidade %.2f" % [
		_main.peak_target, model.vmax, model.core_radius, float(sim.u.cloud_base), float(sim.u.turbulence), float((_main.volume as WindVolumeEffect).look.dens_gain)])
