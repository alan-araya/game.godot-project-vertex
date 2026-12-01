class_name DebrisManager
extends Node
## Liga o vento ao mundo físico. Um gerenciador só, sem script por corpo:
##
##  - estruturas (casas, cercas, árvores): avaliadas em rodízio, ~6 vezes por segundo;
##    quem passa do limite vira detrito (Structure.evaluate);
##  - peças soltas: força aerodinâmica recalculada em rodízio (~20 Hz) a partir do
##    vento que a GPU devolve (WindProbe) e mantida entre as atualizações em
##    `constant_force` / `constant_torque` do corpo;
##  - cada peça que se solta avisa as partículas (lascas) e o solver (baforada de pó),
##    e a estrutura refaz a sua caixa no mapa de obstáculos do vento.

const RHO := SimConfig.RHO_AIR
## rodízio: cada peça solta é atualizada uma vez a cada FORCE_SLICES ticks de física
const FORCE_SLICES := 3
const STRUCT_SLICES := 10
## abaixo deste vento (m/s) não se aplica força: o corpo pode dormir
const MIN_WIND := 6.0
## peça solta mais longe que isto do centro some (m)
const KILL_RADIUS := 520.0
## teto de peças soltas simultâneas: as mais antigas e paradas saem primeiro
const MAX_FREE := 900
## coeficiente de sustentação de um objeto apoiado no chão, sobre a área em planta
const GROUND_LIFT := 0.4
## sustentação de uma placa em autorrotação (Magnus)
const MAGNUS_CL := 0.42
## intensidade de turbulência (desvio padrão / média) das rajadas sobre os corpos
const TURBULENCE := 0.3
## vento (m/s) em que a cobertura do telhado começa a se soltar
const SHED_WIND := 28.0

var probe: WindProbe
var model: TornadoModel
var sim: WindSim
var obstacles: ObstacleMap
var bursts: BurstParticles
var time_scale := 1.0

var structures: Array[Structure] = []
var free: Array[Piece] = []

## estatísticas para o HUD e para os testes
var released_total := 0
var airborne := 0
var fastest := 0.0
var highest := 0.0
var peak_ground_wind := 0.0
var first_release_wind := 0.0
var shed_events := 0

var debug := false
var dbg_ratio := 0.0
var dbg_text := ""

var _tick := 0
var _time := 0.0
var _next_id := 1
var _puff_budget := 0


func setup(p_probe: WindProbe, p_model: TornadoModel, p_sim: WindSim, p_obstacles: ObstacleMap) -> void:
	probe = p_probe
	model = p_model
	sim = p_sim
	obstacles = p_obstacles


func add_structure(s: Structure) -> void:
	s.id = _next_id
	_next_id += 1
	s.finalize()
	structures.append(s)
	obstacles.set_boxes(s.id, s.obstacle_boxes())


## Peça que já nasce solta (carro, lixeira): só entra na lista de forças.
func add_free(piece: Piece) -> void:
	piece.attached = false
	piece.set_free_layers()
	free.append(piece)


func clear() -> void:
	for s in structures:
		obstacles.set_boxes(s.id, [] as Array[AABB])
	structures.clear()
	free.clear()
	released_total = 0
	first_release_wind = 0.0
	peak_ground_wind = 0.0


func _physics_process(delta: float) -> void:
	if probe == null or time_scale <= 0.0:
		return
	_tick += 1
	_time += delta * time_scale
	_puff_budget = 3

	# ---- estruturas ----------------------------------------------------------
	var slot := _tick % STRUCT_SLICES
	for i in range(slot, structures.size(), STRUCT_SLICES):
		var s := structures[i]
		if s.done:
			continue
		var released := s.evaluate(probe)
		_shed_covering(s)
		if released.is_empty():
			continue
		for p in released:
			_on_released(p)
		obstacles.set_boxes(s.id, s.obstacle_boxes())

	# ---- peças soltas ----------------------------------------------------------
	var hold := delta * FORCE_SLICES
	var fslot := _tick % FORCE_SLICES
	var count := free.size()
	for i in range(fslot, count, FORCE_SLICES):
		_apply_wind(free[i], hold)

	if _tick % 30 == 0:
		_housekeeping()


## Antes de o telhado falhar a cobertura já vai embora: telhas soltas a partir de
## ~28 m/s (FR12, grau de dano 2: esperado 35 m/s, mínimo 28). Sai como partícula.
func _shed_covering(s: Structure) -> void:
	if bursts == null or s.last_speed < SHED_WIND:
		return
	var roofs: Array[Piece] = []
	for p in s.pieces:
		if p.attached and p.kind == Piece.Kind.ROOF:
			roofs.append(p)
	if roofs.is_empty():
		return
	var chance := clampf((s.last_speed - SHED_WIND) / 25.0, 0.0, 1.0)
	if randf() > chance:
		return
	var p: Piece = roofs[randi() % roofs.size()]
	var at := p.body.global_transform * Vector3(randf_range(-p.half.x, p.half.x), p.half.y + 0.05, randf_range(-p.half.z, p.half.z))
	bursts.emit(at, s.last_wind * 0.4 + Vector3(0.0, 3.0, 0.0), p.color.lightened(0.1), 2 + int(chance * 6.0), 0.5)
	shed_events += 1


func _on_released(p: Piece) -> void:
	released_total += 1
	free.append(p)
	var where := p.position()
	var wind := probe.wind_at(where + Vector3(0.0, 2.0, 0.0))
	if first_release_wind <= 0.0:
		first_release_wind = p.peak_wind
	# sai com um quinto do vento: a ligação cede num estalo, não do repouso
	p.body.linear_velocity = wind * 0.2 + Vector3(0.0, 1.5, 0.0)
	p.body.angular_velocity = Vector3(randf_range(-2.0, 2.0), randf_range(-1.0, 1.0), randf_range(-2.0, 2.0))
	var size := p.area
	if bursts != null:
		bursts.emit(where, wind * 0.5, p.color, clampi(int(size * 3.0), 4, 28), sqrt(size) * 0.6)
	if _puff_budget > 0 and p.kind != Piece.Kind.FENCE:
		_puff_budget -= 1
		sim.add_puff(where, clampf(size * 0.06, 0.1, 0.6))


## Força do vento numa peça solta: pressão normal em cada par de faces da caixa.
func _apply_wind(p: Piece, hold: float) -> void:
	var body := p.body
	if not is_instance_valid(body):
		return
	var pos := body.global_position
	var half := p.half
	var span := maxf(half.x, maxf(half.y, half.z))
	# O vento que conta é o da parte exposta da peça, nunca abaixo de 1 m: uma tábua
	# deitada no chão não fica "escondida" dentro do primeiro palmo da camada limite.
	var at := Vector3(pos.x, maxf(pos.y + span * 0.5, 1.0), pos.z)
	var wind := probe.wind_at(at)
	var speed2 := wind.length_squared()
	# Dentro da caixa de obstáculo de uma casa a grade tem vento zero, mas a peça que
	# acabou de se soltar da parede está exposta: o vento nunca vale menos que 60% do
	# campo livre do modelo naquele ponto.
	var open_wind := model.wind_at(at) * 0.6
	if open_wind.length_squared() > speed2:
		wind = open_wind
		speed2 = wind.length_squared()
	# Turbulência abaixo da grade: rajadas de ~1 s, isotrópicas, com intensidade
	# proporcional ao vento local (TI ~ 0,3 junto ao chão de um tornado). A média é
	# zero, mas o chão barra o movimento para baixo: o saldo é a peça ser levantada.
	var speed := sqrt(speed2)
	var t := _time + p.phase
	wind += Vector3(
		sin(t * 4.1) + sin(t * 9.7 + 1.3),
		sin(t * 5.3 + 2.1) + sin(t * 11.9 + 0.4),
		sin(t * 4.7 + 4.2) + sin(t * 8.3 + 2.9)) * (speed * TURBULENCE * 0.7071)
	speed2 = wind.length_squared()
	if speed2 < MIN_WIND * MIN_WIND and body.linear_velocity.length_squared() < 4.0:
		if body.constant_force != Vector3.ZERO:
			body.constant_force = Vector3.ZERO
			body.constant_torque = Vector3.ZERO
		return

	var rel := wind - body.linear_velocity
	var rel_speed := rel.length()
	if rel_speed < 0.5:
		body.constant_force = Vector3.ZERO
		body.constant_torque = Vector3.ZERO
		return
	var basis := body.global_basis
	var k := 0.5 * RHO * p.cn
	var force := Vector3.ZERO
	var torque := Vector3.ZERO
	var rel_dir := rel / rel_speed

	for axis in 3:
		var n: Vector3 = basis[axis]
		var a: Vector3 = basis[(axis + 1) % 3]
		var b: Vector3 = basis[(axis + 2) % 3]
		var ha: float = half[(axis + 1) % 3]
		var hb: float = half[(axis + 2) % 3]
		var vn := rel.dot(n)
		var f := k * 4.0 * ha * hb * absf(vn) * vn
		var fv := n * f
		force += fv
		# centro de pressão: numa placa inclinada ele fica a barlavento do centro, o
		# que faz a peça girar (autorrotação) em vez de planar parada
		var ta := rel_dir.dot(a)
		var tb := rel_dir.dot(b)
		var slip := 1.0 - absf(vn) / rel_speed
		var offset := (a * (ta * ha) + b * (tb * hb)) * (-0.22 * slip)
		torque += offset.cross(fv)

	# Placa em autorrotação: o giro desvia o escoamento e gera sustentação de Magnus,
	# perpendicular ao vento relativo (C_LA ~ 0,42 com a razão de giro em 0,64:
	# Tachikawa 1983; ver docs/pesquisa/03). É o que faz telha e compensado planar longe.
	var omega := body.angular_velocity
	var spin := omega.length() * span / rel_speed
	if spin > 0.05:
		var lift_dir := omega.cross(rel_dir)
		var ll := lift_dir.length()
		if ll > 0.01:
			var plate := 4.0 * maxf(half.x * half.y, maxf(half.y * half.z, half.z * half.x))
			force += lift_dir / ll * (0.5 * RHO * MAGNUS_CL * plate * rel_speed * rel_speed * minf(spin / 0.64, 1.0))

	# amortecimento aerodinâmico da rotação
	var face := 4.0 * (half.x * half.y + half.y * half.z + half.z * half.x) / 3.0
	torque -= body.angular_velocity * (k * face * span * span * (rel_speed + 1.0) * 0.12)

	# teto: a força nunca muda a velocidade em mais da metade do vento relativo por atualização
	var limit := p.mass * rel_speed * 0.5 / hold
	var fl := force.length()
	if fl > limit:
		force *= limit / fl
		torque *= limit / fl

	# Objeto apoiado no chão: o ar acelera por cima dele e a pressão cai (sustentação
	# C_L ~ 0,4 sobre a área em planta). É o que decide a decolagem:
	# U_voa = sqrt(2·m·g / (rho·C_L·A_planta)).
	if pos.y < span + 0.8:
		var plan := 4.0 * (absf(basis.x.y) * half.y * half.z + absf(basis.y.y) * half.x * half.z + absf(basis.z.y) * half.x * half.y)
		var horizontal := Vector2(rel.x, rel.z).length_squared()
		force.y += 0.5 * RHO * GROUND_LIFT * plan * horizontal

	if debug:
		var ratio := force.length() / (p.mass * 9.81)
		if ratio > dbg_ratio:
			dbg_ratio = ratio
			dbg_text = "tipo=%d massa=%.0f vento=%.1f rel=%.1f F/peso=%.2f Fy/peso=%.2f y=%.1f vel=%.1f dormindo=%s" % [
				p.kind, p.mass, sqrt(speed2), rel_speed, ratio, force.y / (p.mass * 9.81), pos.y, body.linear_velocity.length(), body.sleeping]
	body.constant_force = force
	body.constant_torque = torque
	if body.sleeping and fl > p.mass * 2.0:
		body.sleeping = false
	p.peak_wind = maxf(p.peak_wind, sqrt(speed2))


func _housekeeping() -> void:
	airborne = 0
	fastest = 0.0
	highest = 0.0
	var kept: Array[Piece] = []
	for p in free:
		var body := p.body
		if not is_instance_valid(body):
			continue
		var pos := body.global_position
		if pos.y < -10.0 or Vector2(pos.x, pos.z).length() > KILL_RADIUS or pos.y > 900.0:
			body.queue_free()
			continue
		p.free_time += 0.5
		if pos.y > p.half.length() + 1.0:
			airborne += 1
			highest = maxf(highest, pos.y)
		fastest = maxf(fastest, body.linear_velocity.length())
		kept.append(p)
	# muita peça solta: tira as paradas mais antigas
	if kept.size() > MAX_FREE:
		var extra := kept.size() - MAX_FREE
		var i := 0
		while extra > 0 and i < kept.size():
			var p := kept[i]
			if p.body.sleeping and p.kind != Piece.Kind.CAR:
				p.body.queue_free()
				kept.remove_at(i)
				extra -= 1
			else:
				i += 1
	free = kept

	# vento máximo a 3 m do chão em volta do núcleo (o que a escala EF mede)
	if model.mode == 0:
		var best := 0.0
		for a in 12:
			var ang := TAU * a / 12.0
			var at := model.center + Vector3(cos(ang), 0.0, sin(ang)) * model.core_radius + Vector3(0.0, 3.0, 0.0)
			best = maxf(best, probe.wind_at(at).length())
		peak_ground_wind = best
	else:
		peak_ground_wind = probe.wind_at(Vector3(0.0, 3.0, 0.0)).length()


func damage_fraction() -> float:
	var total := 0
	var gone := 0
	for s in structures:
		total += s.pieces.size()
		gone += s.pieces.size() - s.attached_count
	return float(gone) / maxf(float(total), 1.0)


func stats_line() -> String:
	if debug:
		print("DEBRIS maior força: ", dbg_text)
		dbg_ratio = 0.0
	return "estruturas=%d peças soltas=%d (total %d) no ar=%d mais rápida=%.1f m/s mais alta=%.0f m · dano %.0f%% · vento a 3 m %.1f m/s · 1ª falha com %.1f m/s" % [
		structures.size(), free.size(), released_total, airborne, fastest, highest, damage_fraction() * 100.0, peak_ground_wind, first_release_wind]
