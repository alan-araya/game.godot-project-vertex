class_name OrbitCamera
extends Camera3D
## Câmera orbital com amortecimento: arrastar gira, a roda do mouse aproxima,
## o botão direito desloca o alvo. Com `cinematic`, faz uma órbita automática.

signal user_moved

@export var target := Vector3(0.0, 25.0, 0.0)
@export var min_distance := 4.0
@export var max_distance := 900.0
## o chão é o limite: não deixa a câmera passar para baixo dele
@export var max_polar := PI * 0.495
@export var damping := 9.0
@export var zoom_step := 0.92

var cinematic := false
## centro da órbita automática (o main aponta para o tornado)
var cinema_center := Vector3.ZERO

var _yaw := 0.0
var _polar := 1.2
var _distance := 160.0
var _goal_yaw := 0.0
var _goal_polar := 1.2
var _goal_distance := 160.0
var _goal_target := Vector3.ZERO
var _dragging := false
var _panning := false


func _ready() -> void:
	_goal_target = target
	_from_position(global_position)
	_apply()


## Coloca a câmera numa posição olhando para um alvo, sem animação.
func place(position_world: Vector3, look_target: Vector3) -> void:
	target = look_target
	_goal_target = look_target
	_from_position(position_world)
	_apply()


func _from_position(position_world: Vector3) -> void:
	var offset := position_world - target
	_distance = clampf(offset.length(), min_distance, max_distance)
	_polar = clampf(acos(clampf(offset.y / maxf(offset.length(), 0.001), -1.0, 1.0)), 0.02, max_polar)
	_yaw = atan2(offset.x, offset.z)
	_goal_yaw = _yaw
	_goal_polar = _polar
	_goal_distance = _distance


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				if mb.pressed:
					_interrupt()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
				if mb.pressed:
					_interrupt()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_interrupt()
					_goal_distance = maxf(min_distance, _goal_distance * zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_interrupt()
					_goal_distance = minf(max_distance, _goal_distance / zoom_step)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		# o botão pode ter sido solto em cima de um painel da interface (que engole o evento)
		if _dragging and not (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_dragging = false
		if _panning and not (mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)):
			_panning = false
		var height := maxf(get_viewport().get_visible_rect().size.y, 1.0)
		if _dragging:
			# uma altura de tela arrastada = uma volta inteira
			_goal_yaw -= mm.relative.x / height * TAU
			_goal_polar = clampf(_goal_polar - mm.relative.y / height * TAU, 0.02, max_polar)
		elif _panning:
			var scale_m := _distance * tan(deg_to_rad(fov) * 0.5) * 2.0 / height
			_goal_target += (-global_basis.x * mm.relative.x + global_basis.y * mm.relative.y) * scale_m
			_goal_target.y = maxf(_goal_target.y, 0.2)


func _interrupt() -> void:
	if cinematic:
		cinematic = false
		_from_position(global_position)
	user_moved.emit()


## Chamar uma vez por frame (o main controla a ordem). `time` é o tempo da simulação.
func update(delta: float, time: float) -> void:
	if cinematic:
		var a := time * 0.05 + 0.6
		var r := 190.0 + sin(time * 0.07) * 50.0
		target = target.lerp(cinema_center + Vector3(0.0, 38.0, 0.0), 1.0 - exp(-delta * 1.5))
		_goal_target = target
		_from_position(target + Vector3(cos(a) * r, -10.0 + sin(time * 0.09) * 14.0, sin(a) * r))
	else:
		var k := 1.0 - exp(-delta * damping)
		_yaw = lerpf(_yaw, _goal_yaw, k)
		_polar = lerpf(_polar, _goal_polar, k)
		_distance = lerpf(_distance, _goal_distance, k)
		target = target.lerp(_goal_target, k)
	_apply()


func _apply() -> void:
	var s := sin(_polar)
	var offset := Vector3(s * sin(_yaw), cos(_polar), s * cos(_yaw)) * _distance
	var pos := target + offset
	pos.y = maxf(pos.y, 1.2)
	look_at_from_position(pos, target, Vector3.UP)
