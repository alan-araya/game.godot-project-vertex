class_name StartMenu
extends Control
## Tela inicial: aparece sobre a cena já rodando (câmera automática ao fundo) quando o
## programa abre sem argumentos de cena. Escolhe-se a tempestade (tornado EF0 a EF5 ou
## furacão de categoria 1 a 5) e o preset de qualidade; "começar" avisa o main.
##
## Enquanto está aberta, cobre a tela e segura o mouse (a câmera não gira por baixo).

signal start_requested(kind: String, level: int, quality: String)

const INK := Hud.INK
const DIM := Hud.DIM
const ACCENT := Hud.ACCENT
const QUALITY_NOTES := {
	"low": "grade 96×48×96 · placa integrada",
	"medium": "grade 128×64×128 · GPU de entrada",
	"high": "grade 192×96×192 · RTX 3060 ou melhor",
	"ultra": "grade 224×112×224 · RTX 4080 ou melhor",
}

var kind := "ef"
var level := 3
var quality := "high"

var _storm_group := ButtonGroup.new()
var _quality_group := ButtonGroup.new()
var _summary: Label
var _quality_note: Label


func setup(current_quality: String, current_ef: int) -> void:
	name = "StartMenu"
	quality = current_quality
	level = current_ef
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.04, 0.42)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", TuningPanel.make_box(Color(0.05, 0.06, 0.07, 0.86), Color(1, 1, 1, 0.14)))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	column.add_child(TuningPanel.make_label("PROJECT VORTEX", 30, INK))
	column.add_child(TuningPanel.make_label("simulador de tornado e furacão · vento em GPU sobre um vilarejo destrutível", 12, DIM))
	column.add_child(_gap(10))

	column.add_child(TuningPanel.make_label("TORNADO · Escala Fujita Melhorada (pico de vento em relação ao chão)", 11, ACCENT))
	var tornado := HBoxContainer.new()
	tornado.add_theme_constant_override("separation", 6)
	column.add_child(tornado)
	for i in TornadoModel.EF_PRESETS.size():
		var preset: Dictionary = TornadoModel.EF_PRESETS[i]
		var text := "%s\n%.0f km/h" % [preset.name, float(preset.peak) * 3.6]
		tornado.add_child(_storm_button(text, "ef", i))

	column.add_child(_gap(4))
	column.add_child(TuningPanel.make_label("FURACÃO · Saffir-Simpson (vento sustentado a 10 m)", 11, ACCENT))
	var hurricane := HBoxContainer.new()
	hurricane.add_theme_constant_override("separation", 6)
	column.add_child(hurricane)
	for i in range(1, TornadoModel.HURRICANE_PRESETS.size()):
		var preset: Dictionary = TornadoModel.HURRICANE_PRESETS[i]
		var text := "categoria %d\n%.0f km/h" % [i, float(preset.wind) * 3.6]
		hurricane.add_child(_storm_button(text, "hurricane", i))

	column.add_child(_gap(4))
	column.add_child(TuningPanel.make_label("QUALIDADE", 11, ACCENT))
	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 6)
	column.add_child(quality_row)
	for key: String in ["low", "medium", "high", "ultra"]:
		var b := TuningPanel.make_button(key, 13, true)
		b.custom_minimum_size = Vector2(110, 0)
		b.button_group = _quality_group
		b.button_pressed = key == quality
		b.pressed.connect(_pick_quality.bind(key))
		quality_row.add_child(b)
	_quality_note = TuningPanel.make_label("", 11, DIM)
	column.add_child(_quality_note)

	column.add_child(_gap(10))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	column.add_child(foot)
	_summary = TuningPanel.make_label("", 13, INK)
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_summary)
	var go := TuningPanel.make_button("COMEÇAR", 18)
	go.custom_minimum_size = Vector2(190, 46)
	go.pressed.connect(confirm)
	foot.add_child(go)
	column.add_child(TuningPanel.make_label("Enter começa · Esc sai · depois: G ajustes ao vivo, M som, H esconde o painel", 10, DIM))
	_update_text()


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _storm_button(text: String, p_kind: String, p_level: int) -> Button:
	var b := TuningPanel.make_button(text, 13, true)
	b.custom_minimum_size = Vector2(104, 50)
	b.button_group = _storm_group
	b.button_pressed = p_kind == kind and p_level == level
	b.pressed.connect(_pick_storm.bind(p_kind, p_level))
	return b


func _pick_storm(p_kind: String, p_level: int) -> void:
	kind = p_kind
	level = p_level
	_update_text()


func _pick_quality(key: String) -> void:
	quality = key
	_update_text()


func _update_text() -> void:
	if kind == "ef":
		var p: Dictionary = TornadoModel.EF_PRESETS[level]
		_summary.text = "Tornado %s · pico de %.0f m/s · núcleo de %.0f m" % [p.name, float(p.peak), float(p.radius)]
	else:
		var p: Dictionary = TornadoModel.HURRICANE_PRESETS[level]
		_summary.text = "Furacão de categoria %d · %.0f m/s a 10 m" % [level, float(p.wind)]
	_quality_note.text = str(QUALITY_NOTES.get(quality, ""))


func confirm() -> void:
	start_requested.emit(kind, level, quality)
