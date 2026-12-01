class_name TornadoModel
extends RefCounted
## Modelo analítico do vórtice: o "campo alvo" para o qual o solver da GPU relaxa.
## Espelho em CPU de shaders/compute/inc/wind_common.glslinc (target_wind): mudou uma
## fórmula lá, mude aqui. tools/run_tests.gd confere as propriedades do modelo e
## `--selftest` confere a GPU contra este arquivo.
##
## Fórmulas e fontes: docs/FISICA.md.

const RHO_AIR := SimConfig.RHO_AIR

## Faixas da Escala Fujita Melhorada (rajada de 3 s, m/s): limite inferior de cada classe.
const EF_LIMITS: Array[float] = [29.0, 38.0, 49.5, 60.5, 74.0, 89.5]

## Presets por classe EF: pico do vento em relação ao chão (m/s, o que a escala mede:
## giro + influxo + translação + subvórtices), raio do vento máximo (m) e translação
## (m/s). O pico fica no meio da faixa da classe; `apply_ef` acha o vmax do vórtice que
## produz esse pico. Raio e translação por classe são estimativa (não há tabela
## publicada): ver docs/pesquisa/01-modelos-de-vortice.md.
const EF_PRESETS: Array[Dictionary] = [
	{"name": "EF0", "peak": 33.5, "radius": 10.0, "translation": 8.0, "subvortices": 0, "two_cell": 0.0},
	{"name": "EF1", "peak": 43.5, "radius": 15.0, "translation": 9.0, "subvortices": 0, "two_cell": 0.0},
	{"name": "EF2", "peak": 54.5, "radius": 20.0, "translation": 10.0, "subvortices": 0, "two_cell": 0.0},
	{"name": "EF3", "peak": 66.5, "radius": 26.0, "translation": 11.0, "subvortices": 0, "two_cell": 0.25},
	{"name": "EF4", "peak": 80.5, "radius": 33.0, "translation": 12.0, "subvortices": 3, "two_cell": 0.5},
	{"name": "EF5", "peak": 97.0, "radius": 42.0, "translation": 13.0, "subvortices": 4, "two_cell": 0.6},
]

## Furacão (vento reto): vento sustentado de 1 min a 10 m, por categoria Saffir-Simpson
## (m/s, meio da faixa). Índice 0 = tempestade tropical.
const HURRICANE_PRESETS: Array[Dictionary] = [
	{"name": "Tempestade tropical", "wind": 25.0},
	{"name": "Categoria 1", "wind": 38.0},
	{"name": "Categoria 2", "wind": 46.0},
	{"name": "Categoria 3", "wind": 54.0},
	{"name": "Categoria 4", "wind": 64.0},
	{"name": "Categoria 5", "wind": 78.0},
]

## 0 = tornado · 1 = vento reto (furacão)
var mode := 0
var center := Vector3.ZERO          ## centro do vórtice no chão
var core_radius := 28.0             ## raio do vento máximo junto ao chão (m)
var vmax := 56.0                    ## vento tangencial máximo junto ao chão (m/s)
var swirl := 2.0                    ## razão de giro: vmax / influxo radial máximo
var inflow_depth := 5.0             ## altura da camada de influxo (m): o ar entra rente ao chão e vira para cima no canto
var bl_delta := 1.2                 ## escala da camada limite (m): pico do vento a ~4 m do chão
var translation := Vector3(11.0, 0.0, 0.0)
var widen := 0.004                  ## alargamento do núcleo por metro de altura
var tilt := Vector2.ZERO            ## inclinação do eixo (m por m de altura)
var two_cell := 0.25                ## 0 = uma célula · 1 = descida forte no eixo
var subvortices := 0
var sub_phase := 0.0
var sub_orbit := 0.85
var sub_strength := 0.2
var ambient := Vector3(3.0, 0.0, 1.0)   ## vento ambiente a 10 m (m/s)
var roughness := 0.1                ## z0 (m): campo aberto com casas baixas
var hand := 1.0                     ## +1 ciclônico (anti-horário visto de cima, hemisfério norte)
var intensity := 1.0                ## 0..1: envelope de formação e dissipação
var ef := 3


func apply_ef(level: int) -> void:
	ef = clampi(level, 0, 5)
	var p: Dictionary = EF_PRESETS[ef]
	mode = 0
	core_radius = p.radius
	subvortices = p.subvortices
	two_cell = p.two_cell
	translation = translation.normalized() * float(p.translation) if translation.length() > 0.01 else Vector3(float(p.translation), 0, 0)
	ambient = ambient.normalized() * 4.0 if ambient.length() > 0.01 else Vector3(3.0, 0.0, 1.0)
	calibrate_peak(float(p.peak))


## Maior vento em relação ao chão que o modelo produz perto do núcleo (m/s), com a
## intensidade em 1: varre o anel do vento máximo em ângulo, raio, altura e fase dos
## subvórtices.
func peak_ground_wind() -> float:
	var keep_intensity := intensity
	var keep_phase := sub_phase
	intensity = 1.0
	var peak := 0.0
	var phases := 4 if subvortices > 0 else 1
	for ph in phases:
		sub_phase = TAU * ph / float(phases * maxi(subvortices, 1))
		for a in 36:
			var ang := TAU * a / 36.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			for k: float in [0.8, 1.0, 1.2]:
				for z: float in [3.0, 5.0, 8.0]:
					peak = maxf(peak, wind_at(center + dir * (core_radius * k) + Vector3(0.0, z, 0.0)).length())
	intensity = keep_intensity
	sub_phase = keep_phase
	return peak


## Ajusta vmax (bisseção) para o pico em relação ao chão valer `target` (m/s).
func calibrate_peak(target: float) -> void:
	var lo := 5.0
	var hi := 140.0
	for i in 18:
		vmax = (lo + hi) * 0.5
		if peak_ground_wind() > target:
			hi = vmax
		else:
			lo = vmax
	vmax = (lo + hi) * 0.5


func apply_hurricane(category: int) -> void:
	var p: Dictionary = HURRICANE_PRESETS[clampi(category, 0, 5)]
	mode = 1
	var dir := ambient.normalized() if ambient.length() > 0.01 else Vector3(1, 0, 0)
	ambient = dir * float(p.wind)


func radial_max() -> float:
	return vmax / maxf(swirl, 0.05)


## Classe EF de uma velocidade de vento (m/s); -1 abaixo de EF0.
static func ef_of(speed: float) -> int:
	var level := -1
	for i in EF_LIMITS.size():
		if speed >= EF_LIMITS[i]:
			level = i
	return level


static func vatistas(rho: float) -> float:
	var r2 := rho * rho
	return 1.41421356 * rho / sqrt(1.0 + r2 * r2)


static func vatistas_deficit(rho: float) -> float:
	return PI * 0.5 - atan(rho * rho)


## Razão entre o vento acima da camada limite e o pico junto ao chão.
const ALOFT := 0.8837


func boundary_layer(z: float) -> float:
	var s := z / bl_delta
	return (1.0 - exp(-s)) * (1.0 + 0.4 * exp(-s * 0.25)) / 1.1316


func log_profile(z: float) -> float:
	return log(maxf(z, roughness * 1.5) / roughness) / log(10.0 / roughness)


## Vento alvo (m/s) num ponto do mundo, em relação ao chão.
func wind_at(p: Vector3) -> Vector3:
	var z := maxf(p.y, 0.0)
	var v := ambient * log_profile(z)
	if mode == 1:
		return v * intensity

	var c := Vector2(center.x, center.z) + tilt * z
	var d := Vector2(p.x, p.z) - c
	var r := d.length() + 1.0e-4
	var er := d / r
	var et := Vector2(er.y, -er.x) * hand
	var R := core_radius * (1.0 + widen * z)
	var rho := r / R
	var g := boundary_layer(z)

	var vt := vmax * g * vatistas(rho)

	var ur_max := radial_max()
	var zeta := z / inflow_depth
	var z2 := 1.0 + zeta * zeta
	var fz := zeta * zeta / z2
	var dfz := 2.0 * zeta / (z2 * z2) / 0.649519
	var q := 1.0 / (1.0 + rho * rho)
	var ur := -ur_max * 2.0 * rho * q * dfz
	var w := 6.158403 * (inflow_depth / R) * ur_max * fz * q * q
	w *= 1.0 - two_cell * 2.0 * exp(-rho * rho * 4.0)

	var h := er * ur + et * vt

	for k in subvortices:
		var a := sub_phase + TAU * float(k) / float(subvortices)
		var sc := c + Vector2(cos(a), sin(a)) * R * sub_orbit
		var sd := Vector2(p.x, p.z) - sc
		var sr := sd.length() + 1.0e-4
		var srho := sr / (R * 0.22)
		h += Vector2(sd.y, -sd.x) / sr * hand * sub_strength * vmax * g * vatistas(srho)

	var carried := translation * exp(-rho * rho / 36.0) * g
	return (v + Vector3(h.x, w, h.y) + carried) * intensity


## Déficit de pressão (Pa, positivo no núcleo) do equilíbrio ciclostrófico.
func pressure_deficit(p: Vector3) -> float:
	if mode == 1:
		return 0.0
	var z := maxf(p.y, 0.0)
	var c := Vector2(center.x, center.z) + tilt * z
	var R := core_radius * (1.0 + widen * z)
	var rho := (Vector2(p.x, p.z) - c).length() / R
	var aloft2 := ALOFT * ALOFT
	var pdef := RHO_AIR * aloft2 * vmax * vmax * vatistas_deficit(rho)
	for k in subvortices:
		var a := sub_phase + TAU * float(k) / float(subvortices)
		var sc := c + Vector2(cos(a), sin(a)) * R * sub_orbit
		var srho := (Vector2(p.x, p.z) - sc).length() / (R * 0.22)
		pdef += RHO_AIR * aloft2 * sub_strength * sub_strength * vmax * vmax * vatistas_deficit(srho)
	return pdef * intensity * intensity


## Raio (m) do funil de condensação na altura z: onde o déficit de pressão iguala a
## pressão hidrostática entre z e a base da nuvem. 0 se o funil não chega nessa altura.
func funnel_radius(z: float, cloud_base: float = SimConfig.CLOUD_BASE) -> float:
	var need := RHO_AIR * SimConfig.GRAVITY * maxf(cloud_base - z, 0.0)
	var k := need / maxf(RHO_AIR * ALOFT * ALOFT * vmax * vmax * intensity * intensity, 1.0e-6)
	if k >= PI * 0.5:
		return 0.0
	var R := core_radius * (1.0 + widen * z)
	return R * sqrt(tan(PI * 0.5 - k))


## Avança o que muda sozinho no tempo: translação e órbita dos subvórtices.
func advance(dt: float) -> void:
	if mode == 0:
		center += translation * dt
		# com hand = +1 o ângulo (x, z) diminui: et = (sen a, -cos a)
		sub_phase = fmod(sub_phase - hand * 0.5 * vmax / maxf(core_radius * sub_orbit, 1.0) * dt, TAU)
