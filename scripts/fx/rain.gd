class_name Rain
extends RefCounted
## Chuva e granizo, sem partículas. Esta classe decide o "tempo" (quanto chove em cada
## lugar, se há granizo, quanto o chão já molhou) e monta os parâmetros do desenho, que é
## feito em espaço de tela no passe de composição (shaders/compute/volume_composite.comp):
## riscos em cilindros em volta da câmera, alinhados com o movimento da gota em relação a
## ela. Aqui se calcula esse movimento, uma vez por frame, na CPU:
##
##     v_rel = vento no ponto da câmera + queda (W_RAIN para baixo) − velocidade da câmera
##
## O vento é o que a CPU já amostra (WindProbe.wind_at): nenhuma textura 3D é lida por
## pixel. Chuva quase horizontal no furacão e junto do tornado sai daí, e também a chuva
## que "vem de frente" quando a câmera voa depressa.
##
## Saídas: `gpu` (bloco `rain_*` de VolumeParams, lido por WindVolumeEffect), o uniform
## global `rain_wet` (chão molhado, ground.gdshader) e `rate_at_camera` / `hail_at_camera`
## (som e HUD).

## Chuva de fundo de um tornado, longe do funil (fração da chuva cheia) e raio do reforço
## em volta dele, em raios do núcleo (com um mínimo em metros). Estimativas: o tornado
## clássico fica na borda da cortina de chuva da supercélula.
const TORNADO_BASE := 0.3
const STORM_RADIUS_K := 6.0
const STORM_RADIUS_MIN := 120.0
## raio da faixa de granizo em volta da tempestade (m): estimativa
const HAIL_RADIUS := 250.0
## segundos de chuva cheia para o chão ficar encharcado, e para secar depois (estimativas)
const WET_TIME := 9.0
const DRY_TIME := 180.0
## Velocidade terminal (m/s): gota de 2 a 5 mm cai a 6–9 m/s (Gunn & Kinzer, 1949); pedra
## de granizo de ~4 cm, perto de 20 m/s (faixa do NSSL citada de memória: 11 a 18 m/s para
## 2,5 a 4,5 cm, 20 a 32 m/s para 5 a 10 cm. Conferir.)
## altura acima da câmera em que o vento da chuva é lido (m)
const WIND_SAMPLE_UP := 4.0
const W_RAIN := 8.0
const W_HAIL := 20.0
## Tempo de exposição (s): o risco é o caminho da gota, em relação à câmera, nesse tempo.
## 1/30 s é perto do que o olho e uma câmera de vídeo integram (estimativa).
const EXPOSURE := 1.0 / 30.0
const STREAK_MIN := 0.16
const STREAK_MAX := 1.5
## luz que a gota espalha: a cor do céu (WorldEnv.SKY_COLOR, clareada) vezes este ganho.
## Somada à imagem em HDR: discreta de propósito.
const TINT := Color(0.6, 0.66, 0.7)
const BRIGHTNESS := 0.075
const FLASH_GAIN := 1.4
## a fase volta a zero a cada tantos metros (precisão do float na GPU)
const PHASE_WRAP := 4096.0

## multiplicador do usuário (painel de ajustes, --rain=X): 0 desliga a chuva
var rain_gain := 1.0
## granizo: -1 = episódios automáticos; 0..1 = fixo (painel, --hail=X)
var hail_override := -1.0

## leitura para o som, o HUD e o chão
var rate_at_camera := 0.0
var hail_at_camera := 0.0
var wetness := 0.0
## quanto da chuva do lugar é desenhada (0 dentro do funil condensado e acima da nuvem)
var visibility := 1.0
## abrigo (0..1): 1 com a câmera debaixo de um teto (as camadas de perto não são desenhadas)
var shelter := 0.0
## movimento da gota em relação à câmera (m/s), já suavizado
var relative_velocity := Vector3(0.0, -W_RAIN, 0.0)

## os 5 vec4 `rain_*` de VolumeParams (um vetor novo por frame: a thread de render só lê)
var gpu := PackedFloat32Array([0, -1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])

var _time := 0.0
var _phase := 0.0
var _hail_phase := 0.0
var _gust := Vector2.ZERO
var _wind := Vector3.ZERO
var _cam_vel := Vector3.ZERO
var _last_cam := Vector3.ZERO
var _has_cam := false
var _e1 := Vector3(1.0, 0.0, 0.0)


## Intensidade da chuva (0..1) num ponto do chão.
func rate_at(p: Vector3, model: TornadoModel) -> float:
	var a := _amounts(model)
	var d := Vector2(p.x - model.center.x, p.z - model.center.z)
	return clampf(a.x + a.y * exp(-d.length_squared() / (a.z * a.z)), 0.0, 1.0)


## x = fundo · y = reforço em volta da tempestade · z = raio do reforço (m)
func _amounts(model: TornadoModel) -> Vector3:
	var grow := model.intensity
	if model.mode == 1:
		# furacão: chove em todo lugar, mais forte quanto mais forte o vento (categoria 1 já é chuva cheia)
		return Vector3(clampf(model.ambient.length() / 38.0, 0.5, 1.0) * grow * rain_gain, 0.0, 1.0)
	var radius := maxf(model.core_radius * STORM_RADIUS_K, STORM_RADIUS_MIN)
	return Vector3(TORNADO_BASE * grow * rain_gain, (1.0 - TORNADO_BASE) * grow * rain_gain, radius)


## Granizo (0..1): episódios de ~20 s a cada minuto e pouco, só no modo tornado (a pedra
## cai na corrente descendente ao lado do tornado; em furacão é raro).
func hail_level(model: TornadoModel) -> float:
	if hail_override >= 0.0:
		return hail_override
	if model.mode == 1:
		return 0.0
	var wave := sin(_time * 0.083 + 0.9) * 0.6 + sin(_time * 0.031 + 2.0) * 0.4
	return smoothstep(0.45, 0.8, wave) * model.intensity


## Movimento da gota em relação à câmera (m/s): vento + queda − velocidade da câmera.
static func drop_velocity(wind: Vector3, camera_velocity: Vector3, fall_speed: float = W_RAIN) -> Vector3:
	return wind + Vector3(0.0, -fall_speed, 0.0) - camera_velocity


## Inclinação do risco em relação à vertical (graus), para uma câmera parada.
static func slant_degrees(wind: Vector3, fall_speed: float = W_RAIN) -> float:
	var v := drop_velocity(wind, Vector3.ZERO, fall_speed)
	return rad_to_deg(atan2(Vector2(v.x, v.z).length(), -v.y))


## Quanto da chuva aparece para uma câmera em `cam`: nada dentro do funil condensado (lá
## é neblina, e a gota é jogada para fora pelo giro) nem acima da base da nuvem.
static func visibility_at(cam: Vector3, model: TornadoModel, cloud_base: float) -> float:
	var vis := 1.0 - smoothstep(cloud_base - 40.0, cloud_base, cam.y)
	if model.mode == 0:
		var funnel := model.funnel_radius(cam.y, cloud_base)
		if funnel > 0.0:
			var r := Vector2(cam.x - model.center.x, cam.z - model.center.z).length()
			vis *= smoothstep(funnel * 0.7, funnel * 1.4 + 2.0, r)
	return vis


## Uma vez por frame, depois da câmera. `sim_dt`: tempo de simulação que andou no frame
## (chão molhado, episódios de granizo); `delta`: tempo real; `rate`: escala de tempo
## (0 em pausa); `wind`: vento no ponto da câmera (m/s).
func update(sim_dt: float, delta: float, rate: float, model: TornadoModel, camera: Camera3D, wind: Vector3,
		cloud_base: float, flash: float, under_roof: bool = false) -> void:
	_time += sim_dt
	shelter = move_toward(shelter, 1.0 if under_roof else 0.0, delta * 3.0)
	var cam := camera.global_position
	var cam_vel := Vector3.ZERO
	if _has_cam and delta > 0.0:
		cam_vel = ((cam - _last_cam) / delta).limit_length(150.0)
	_last_cam = cam
	_has_cam = true
	# o vento da sonda tem turbulência e a câmera dá trancos: os dois entram suavizados
	_wind = _wind.lerp(wind, 1.0 - exp(-delta * 3.0))
	_cam_vel = _cam_vel.lerp(cam_vel, 1.0 - exp(-delta * 8.0))

	relative_velocity = drop_velocity(_wind, _cam_vel)
	var speed := relative_velocity.length()
	var axis := relative_velocity / speed if speed > 0.5 else Vector3.DOWN
	# base em volta do eixo, levada de um frame para o outro (transporte paralelo): o
	# desenho dos riscos não gira nem pula quando o eixo muda
	var e1 := _e1 - axis * _e1.dot(axis)
	if e1.length_squared() < 1.0e-4:
		e1 = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.FORWARD)
	_e1 = e1.normalized()
	var e2 := axis.cross(_e1)
	var step := delta * rate
	_phase = fposmod(_phase + speed * step, PHASE_WRAP)
	var hail_velocity := drop_velocity(_wind * 0.6, _cam_vel, W_HAIL)
	_hail_phase = fposmod(_hail_phase + hail_velocity.length() * step, PHASE_WRAP)
	_gust += Vector2(_wind.x, _wind.z) * step

	rate_at_camera = rate_at(cam, model)
	var hail := hail_level(model)
	var hd := Vector2(cam.x - model.center.x, cam.z - model.center.z)
	hail_at_camera = hail * exp(-hd.length_squared() / (HAIL_RADIUS * HAIL_RADIUS))
	visibility = visibility_at(cam, model, cloud_base)
	# a mesma luz espalhada num risco mais comprido fica mais fraca por pixel (até 60%)
	var streak := clampf(speed * EXPOSURE, STREAK_MIN, STREAK_MAX)
	var light := (BRIGHTNESS + flash * FLASH_GAIN) * clampf(0.4 / streak, 0.6, 1.0)
	gpu = PackedFloat32Array([
		axis.x, axis.y, axis.z, _phase,
		_e1.x, _e1.y, _e1.z, rate_at_camera * visibility,
		e2.x, e2.y, e2.z, hail_at_camera * visibility,
		TINT.r * light, TINT.g * light, TINT.b * light, streak,
		_hail_phase, _gust.x, _gust.y, shelter,
	])

	# chão: molha na proporção da chuva (a do vilarejo, no centro da cena) e seca devagar
	var town := rate_at(Vector3.ZERO, model)
	if sim_dt > 0.0:
		wetness = clampf(wetness + (town / WET_TIME - (1.0 - town) / DRY_TIME) * sim_dt, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set(&"rain_wet", wetness)
