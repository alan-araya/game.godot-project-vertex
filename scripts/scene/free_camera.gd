class_name FreeCamera
extends Camera3D
## Câmera de voo livre, no estilo de editor 3D / drone, com a órbita como modo alternativo.
##
##   voar     W/S frente/trás na direção do olhar · A/D lateral · Q desce · E sobe
##            Shift ×4 · Ctrl ×¼ · a roda do mouse muda a velocidade base
##   olhar    botão direito segurado captura o mouse e gira (yaw/pitch, sem roll)
##   orbitar  botão esquerdo arrastando gira em volta do ponto olhado; com ele segurado,
##            a roda aproxima e afasta
##   deslocar botão do meio arrastando
##
## O estado é a própria pose (`pos`, `yaw`, `pitch`): os modos automáticos (órbita de
## cinema, ida suave para um ponto, carona no tornado) escrevem nela, e por isso largar
## qualquer um deles nunca dá pulo: a câmera continua de onde estava.
##
## Não há distância mínima a nada: dá para atravessar o funil. Os únicos limites são o
## chão, o teto e o raio do cenário (`limit`).

signal user_moved
## a velocidade base mudou (m/s): o HUD mostra por um instante
signal speed_changed(speed: float)

## limites da posição: altura mínima (não passa para baixo do chão), altura máxima e
## raio horizontal em volta da origem (m)
const MIN_HEIGHT := 0.6
const MAX_HEIGHT := 600.0
const MAX_RADIUS := 1500.0
## o olhar para a 1° do zênite e do nadir (sem isso o yaw degenera)
const MAX_PITCH := deg_to_rad(89.0)
const SPEED_MIN := 1.0
const SPEED_MAX := 400.0
## um deslocamento do ponto de carona maior que isto num frame é um teletransporte (o
## tornado saiu de cena e nasceu outro): a câmera vai até lá voando em vez de pular
const CARRY_JUMP := 8.0

## velocidade base do voo (m/s); a roda multiplica ou divide por `speed_step`
@export var speed := 24.0
@export var speed_step := 1.2
@export var boost := 4.0
@export var slow := 0.25
## inércia: taxa (1/s) com que a velocidade vai para a pedida, ao acelerar e ao soltar
@export var accel_rate := 7.0
@export var brake_rate := 5.0
## radianos por pixel de mouse (olhar) e voltas por altura de tela arrastada (órbita)
@export var look_sensitivity := 0.0022
@export var orbit_turns := 1.0
@export var zoom_step := 0.88

## teclado e mouse valem (o main desliga com a tela inicial aberta)
var input_enabled := true
## órbita automática em volta de `cinema_center`
var cinematic := false
var cinema_center := Vector3.ZERO
## carona: com `carry` ligado a câmera sofre a mesma translação de `anchor` (o main põe
## aqui o centro do tornado), e continua livre para voar e olhar
var carry := false
var anchor := Vector3.ZERO

## pose
var pos := Vector3(150.0, 26.0, 165.0)
var yaw := 0.0
var pitch := 0.0
var velocity := Vector3.ZERO
## ponto olhado: pivô da órbita e mira do clarão dos raios
var target := Vector3.ZERO
var focus_distance := 160.0

## entradas simuladas (testes e `--cam-test`): eixos de movimento (direita, cima, frente)
## em -1..1, giro em pixels de mouse por segundo e Shift
var sim_move := Vector3.ZERO
var sim_look := Vector2.ZERO
var sim_boost := false

var _looking := false
var _orbiting := false
var _panning := false
var _saved_mouse := Vector2.ZERO
var _last_anchor := Vector3.ZERO
var _has_anchor := false
## ida suave: de (pos, yaw, pitch) até um destino em `_goto_time` segundos
var _goto_active := false
var _goto_clock := 0.0
var _goto_time := 1.0
var _goto_from := Vector3.ZERO
var _goto_from_yaw := 0.0
var _goto_from_pitch := 0.0
var _goto_to := Vector3.ZERO
var _goto_to_yaw := 0.0
var _goto_to_pitch := 0.0
var _goto_focus := 100.0
## destino em relação a `anchor` (acompanha o tornado enquanto voa até ele)
var _goto_relative := false
var _cinema_snap := false


func _ready() -> void:
	pos = position
	_apply()


func _exit_tree() -> void:
	_release_mouse()


# ---- limites (funções puras, conferidas em tools/run_tests.gd) ---------------------

static func clamp_position(p: Vector3) -> Vector3:
	var flat := Vector2(p.x, p.z).limit_length(MAX_RADIUS)
	return Vector3(flat.x, clampf(p.y, MIN_HEIGHT, MAX_HEIGHT), flat.y)


static func forward_of(p_yaw: float, p_pitch: float) -> Vector3:
	var c := cos(p_pitch)
	return Vector3(-sin(p_yaw) * c, sin(p_pitch), -cos(p_yaw) * c)


## yaw e pitch de quem olha na direção `dir` (x = yaw, y = pitch).
static func angles_of(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	return Vector2(atan2(-d.x, -d.z), clampf(asin(clampf(d.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH))


# ---- comandos ---------------------------------------------------------------------

## Coloca a câmera numa posição olhando para um alvo, sem animação.
func place(position_world: Vector3, look_target: Vector3) -> void:
	_goto_active = false
	velocity = Vector3.ZERO
	# a carona recomeça daqui (o tornado pode ter sido reposicionado junto)
	_has_anchor = false
	pos = clamp_position(position_world)
	_look_toward(look_target)
	_apply()


## Liga ou desliga a órbita automática. Ligada pela tecla, a câmera vai até a órbita
## voando; com `snap` (tela inicial, --cam=cinema) já começa nela.
func set_cinematic(on: bool, snap: bool = false) -> void:
	cinematic = on
	_cinema_snap = on and snap
	if on:
		_goto_active = false
		velocity = Vector3.ZERO


## Leva a câmera suavemente até uma posição, olhando para um alvo. Com `relative`, o
## destino acompanha `anchor` (o tornado anda enquanto a câmera voa até ele).
func fly_to(position_world: Vector3, look_target: Vector3, seconds: float = 1.8, relative: bool = false) -> void:
	cinematic = false
	velocity = Vector3.ZERO
	_goto_active = true
	_goto_clock = 0.0
	_goto_time = maxf(seconds, 0.05)
	_goto_from = pos
	_goto_from_yaw = yaw
	_goto_from_pitch = pitch
	_goto_relative = relative
	var dest := clamp_position(position_world)
	var a := angles_of(look_target - dest) if look_target.distance_squared_to(dest) > 1.0e-6 else Vector2(yaw, pitch)
	_goto_to = dest - anchor if relative else dest
	if relative:
		_goto_from = pos - anchor
	_goto_to_yaw = a.x
	_goto_to_pitch = a.y
	_goto_focus = clampf(look_target.distance_to(dest), 2.0, 900.0)


func is_flying_to() -> bool:
	return _goto_active


func set_speed(value: float) -> void:
	speed = clampf(value, SPEED_MIN, SPEED_MAX)
	speed_changed.emit(speed)


func _look_toward(look_target: Vector3) -> void:
	var offset := look_target - pos
	if offset.length_squared() < 1.0e-6:
		return
	var a := angles_of(offset)
	yaw = a.x
	pitch = a.y
	focus_distance = clampf(offset.length(), 2.0, 900.0)


# ---- entrada ----------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# soltar o botão direito sempre libera o mouse, mesmo em cima de um painel
	if _looking and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_release_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_interrupt()
					_looking = true
					_saved_mouse = mb.position
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			MOUSE_BUTTON_LEFT:
				_orbiting = mb.pressed
				if mb.pressed:
					_interrupt()
					_pick_focus()
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
				if mb.pressed:
					_interrupt()
					_pick_focus()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_wheel(1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_wheel(-1.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		# o botão pode ter sido solto em cima de um painel da interface (que engole o evento)
		if _orbiting and not (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_orbiting = false
		if _panning and not (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
			_panning = false
		if _looking:
			turn(mm.relative * look_sensitivity)
		elif _orbiting:
			orbit(mm.relative / _screen_height() * TAU * orbit_turns)
		elif _panning:
			var scale_m := focus_distance * tan(deg_to_rad(fov) * 0.5) * 2.0 / _screen_height()
			pos = clamp_position(pos + (-basis.x * mm.relative.x + basis.y * mm.relative.y) * scale_m)


func _screen_height() -> float:
	var viewport := get_viewport()
	return maxf(viewport.get_visible_rect().size.y, 1.0) if viewport != null else 900.0


func _wheel(direction: float) -> void:
	if _orbiting:
		# com a órbita segurada a roda aproxima e afasta do ponto olhado
		_interrupt()
		var pivot := pos + forward_of(yaw, pitch) * focus_distance
		focus_distance = clampf(focus_distance * (zoom_step if direction > 0.0 else 1.0 / zoom_step), 1.0, 900.0)
		pos = clamp_position(pivot - forward_of(yaw, pitch) * focus_distance)
	else:
		set_speed(speed * (speed_step if direction > 0.0 else 1.0 / speed_step))


## O pivô da órbita é o ponto olhado: onde o raio do centro da tela passa mais perto do
## eixo do tornado (`anchor`), se passa a menos de PIVOT_REACH dele, ou onde encontra o
## chão; olhando para o céu vazio, a distância de foco que a câmera já tinha.
const PIVOT_REACH := 45.0

func _pick_focus() -> void:
	focus_distance = focus_for(pos, forward_of(yaw, pitch), anchor, focus_distance)


static func focus_for(from: Vector3, fwd: Vector3, axis_point: Vector3, fallback: float) -> float:
	var ground := from.y / -fwd.y if fwd.y < -0.02 else INF
	var flat := Vector2(fwd.x, fwd.z)
	var to_axis := Vector2(axis_point.x - from.x, axis_point.z - from.z)
	if flat.length_squared() > 1.0e-4:
		var along := to_axis.dot(flat) / flat.length_squared()
		var miss := (to_axis - flat * along).length()
		if along > 2.0 and along < ground and miss < PIVOT_REACH:
			return clampf(along, 2.0, 900.0)
	return clampf(ground if ground < INF else fallback, 2.0, 900.0)


func _release_mouse() -> void:
	if not _looking:
		return
	_looking = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_saved_mouse)


## Qualquer comando manual larga a câmera automática e a ida suave, sem mexer na pose.
func _interrupt() -> void:
	cinematic = false
	_goto_active = false
	user_moved.emit()


## Gira o olhar (radianos; x para a direita, y para baixo, como o mouse).
func turn(delta_angles: Vector2) -> void:
	yaw = wrapf(yaw - delta_angles.x, -PI, PI)
	pitch = clampf(pitch - delta_angles.y, -MAX_PITCH, MAX_PITCH)


## Gira em volta do ponto olhado, que fica onde está.
func orbit(delta_angles: Vector2) -> void:
	var pivot := pos + forward_of(yaw, pitch) * focus_distance
	turn(delta_angles)
	var wanted := pivot - forward_of(yaw, pitch) * focus_distance
	pos = clamp_position(wanted)
	if not pos.is_equal_approx(wanted):
		# bateu no chão ou no teto: continua mirando o pivô
		_look_toward(pivot)


# ---- frame --------------------------------------------------------------------------

## Eixos de movimento pedidos (direita, cima, frente), cada um em -1..1.
func _move_axes() -> Vector3:
	var m := sim_move
	if input_enabled:
		m.x += float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		m.y += float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		m.z += float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	return m.clamp(-Vector3.ONE, Vector3.ONE)


## Chamar uma vez por frame (o main controla a ordem). `delta` é o tempo real do frame;
## `time` é o tempo da simulação (só a órbita de cinema usa).
func update(delta: float, time: float) -> void:
	if _looking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_release_mouse()
	# carona: a mesma translação do tornado
	var shift := anchor - _last_anchor if _has_anchor else Vector3.ZERO
	_last_anchor = anchor
	_has_anchor = true
	if carry and not cinematic and shift != Vector3.ZERO:
		if shift.length() > CARRY_JUMP:
			if not _goto_active:
				fly_to(pos + shift, pos + shift + forward_of(yaw, pitch) * focus_distance, 3.0, true)
				_goto_from = pos - anchor
		elif not (_goto_active and _goto_relative):
			pos += shift
			if _goto_active:
				_goto_from += shift

	var axes := _move_axes()
	if axes != Vector3.ZERO or sim_look != Vector2.ZERO:
		if cinematic or _goto_active:
			_interrupt()
	if sim_look != Vector2.ZERO:
		turn(sim_look * delta * look_sensitivity)

	if cinematic:
		var a := time * 0.05 + 0.6
		var r := 190.0 + sin(time * 0.07) * 50.0
		var look_at_point := cinema_center + Vector3(0.0, 38.0, 0.0)
		var orbit_pos := clamp_position(look_at_point + Vector3(cos(a) * r, -10.0 + sin(time * 0.09) * 14.0, sin(a) * r))
		# entra na órbita voando (2/s) em vez de pular para ela
		var k := 1.0 if _cinema_snap else 1.0 - exp(-delta * 2.0)
		_cinema_snap = false
		pos = pos.lerp(orbit_pos, k)
		var want := angles_of(look_at_point - pos)
		yaw = lerp_angle(yaw, want.x, k)
		pitch = lerpf(pitch, want.y, k)
		focus_distance = lerpf(focus_distance, clampf(pos.distance_to(look_at_point), 2.0, 900.0), k)
		velocity = Vector3.ZERO
	elif _goto_active:
		_goto_clock += delta
		var k := smoothstep(0.0, 1.0, clampf(_goto_clock / _goto_time, 0.0, 1.0))
		var base := anchor if _goto_relative else Vector3.ZERO
		pos = clamp_position(base + _goto_from.lerp(_goto_to, k))
		yaw = lerp_angle(_goto_from_yaw, _goto_to_yaw, k)
		pitch = lerpf(_goto_from_pitch, _goto_to_pitch, k)
		focus_distance = lerpf(focus_distance, _goto_focus, k)
		if _goto_clock >= _goto_time:
			_goto_active = false
	else:
		# voo com inércia: a velocidade vai para a pedida por uma exponencial (igual em
		# qualquer taxa de quadros), e a posição integra a média das duas pontas do frame
		var fast := sim_boost or (input_enabled and Input.is_physical_key_pressed(KEY_SHIFT))
		var gentle := input_enabled and Input.is_physical_key_pressed(KEY_CTRL)
		var top := speed * (boost if fast else 1.0) * (slow if gentle else 1.0)
		var fwd := forward_of(yaw, pitch)
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var wanted := (right * axes.x + Vector3.UP * axes.y + fwd * axes.z).limit_length(1.0) * top
		var rate := accel_rate if axes != Vector3.ZERO else brake_rate
		var k := exp(-delta * rate)
		# solução exata de dv/dt = (wanted - v)·rate no intervalo, e a integral dela
		var next := wanted + (velocity - wanted) * k
		var moved := wanted * delta + (velocity - wanted) * ((1.0 - k) / rate)
		var free := pos + moved
		pos = clamp_position(free)
		velocity = next
		if not pos.is_equal_approx(free):
			# encostou num limite: zera a componente que empurra contra ele
			if pos.y != free.y:
				velocity.y = 0.0
			if pos.x != free.x or pos.z != free.z:
				velocity.x = 0.0
				velocity.z = 0.0
		if velocity.length_squared() < 1.0e-6:
			velocity = Vector3.ZERO
	_apply()


func _apply() -> void:
	var fwd := forward_of(yaw, pitch)
	target = pos + fwd * focus_distance
	position = pos
	basis = Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ)
