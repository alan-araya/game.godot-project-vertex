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
##
## Fase 3 (regras em Fracture): a cada atualização do rodízio a velocidade da peça solta
## é comparada com a da atualização anterior. O que a força do vento e a gravidade não
## explicam é o impulso de um contato. Daí saem, sem sinal de contato nem script por corpo:
##  - a quebra: painel, empena, cerca e galpão que batem forte viram tábuas e placas;
##  - o míssil de vento: detrito rápido que bate numa peça presa tira resistência dela;
##  - e, pelo vento, o vidro que estilhaça e os galhos que saem antes de a árvore cair.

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
## teto de pedaços (tábuas e placas) vivos ao mesmo tempo: os mais antigos e parados são
## reciclados para dar lugar aos novos
const MAX_FRAGMENTS := 320
## Os pedaços só usam a folga que as peças inteiras deixam sob MAX_FREE, menos esta
## reserva; com o vilarejo quase todo no chão (EF5) o teto de pedaços cai até o mínimo.
const FRAGMENT_RESERVE := 200
const MIN_FRAGMENTS := 80
## quebras por tick de física (cada uma cria de 3 a 6 corpos)
const BREAKS_PER_TICK := 1
## um pedaço só pode ser reciclado depois deste tempo solto (s) e abaixo desta velocidade (m/s)
const RECYCLE_AGE := 3.0
const RECYCLE_SPEED := 1.0
## abaixo desta velocidade (m/s) a peça deitada no chão conta como parada
const REST_SPEED := 0.3
## Ticks de física depois de se soltar em que a peça não quebra nem conta como míssil:
## ela nasce encostada (ou encaixada) nas vizinhas ainda presas e o Jolt a empurra para
## fora com um tranco de ~10 m/s, que não é impacto. 0,5 s.
const RELEASE_GRACE := 30
## amortecimento angular (1/s) da árvore solta: a copa crava os galhos e não rola. Estimativa.
const TREE_ROLL_DAMP := 2.5
## cor dos cacos de vidro
const GLASS_COLOR := Color(0.78, 0.88, 0.92)

## Eventos para o som (fase 4). Só avisam: nada da física depende de quem escuta.
## `kind` é Piece.Kind; a massa em kg; `dv` a variação brusca de velocidade (m/s).
signal piece_released(position: Vector3, kind: int, mass: float)
signal piece_broken(position: Vector3, kind: int, mass: float)
signal piece_hit(position: Vector3, mass: float, dv: float)
signal glass_shattered(position: Vector3)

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
var asleep := 0
var fastest := 0.0
var highest := 0.0
var peak_ground_wind := 0.0
var first_release_wind := 0.0
var shed_events := 0
## fase 3
var fragments: Array[Piece] = []
var breaks_total := 0
var fragments_total := 0
var recycled_total := 0
var missile_hits := 0
var missile_releases := 0
var glass_broken := 0
var trees_snapped := 0
var trees_uprooted := 0
## galhos principais soltos e cartões de folha perdidos (soma das árvores)
var limbs_broken := 0
var leaves_lost := 0.0
## imprime cada quebra, impacto e árvore partida com a posição (--debug-breaks)
var log_events := false
## liga ou desliga cada regra (para medir e para os testes A/B)
var enable_breaks := true
var enable_missiles := true
## custo do script deste nó por tick de física (ms): média e pico desde a última linha WORLD
var script_ms_sum := 0.0
var script_ms_max := 0.0
var script_ticks := 0
## para a medição do passo do Jolt e dos engasgos (main._track_frame): relógio (µs) do fim
## do último tick, quantos ticks já rodaram e o custo do último (ms)
var last_tick_end := 0
var ticks_done := 0
var script_ms_last := 0.0
## custo por parte do tick (µs): estruturas, peças soltas, limpeza; e chamadas de _apply_wind
var _part_sum: Array[int] = [0, 0, 0]
var _part_max: Array[int] = [0, 0, 0]
var _calls := 0
var _calls_sum := 0

var debug := false
var dbg_ratio := 0.0
var dbg_text := ""

var _tick := 0
var _time := 0.0
var _next_id := 1
var _puff_budget := 0
var _break_budget := 0
var _delta := 1.0 / 60.0
var _rng := RandomNumberGenerator.new()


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
	fragments.clear()
	breaks_total = 0
	fragments_total = 0
	recycled_total = 0
	missile_hits = 0
	missile_releases = 0
	glass_broken = 0
	trees_snapped = 0
	trees_uprooted = 0
	limbs_broken = 0
	leaves_lost = 0.0
	released_total = 0
	first_release_wind = 0.0
	peak_ground_wind = 0.0


func _physics_process(delta: float) -> void:
	if probe == null or time_scale <= 0.0:
		return
	var t0 := Time.get_ticks_usec()
	_tick += 1
	_time += delta * time_scale
	_puff_budget = 3
	_break_budget = BREAKS_PER_TICK
	_delta = delta

	# ---- estruturas ----------------------------------------------------------
	var slot := _tick % STRUCT_SLICES
	for i in range(slot, structures.size(), STRUCT_SLICES):
		var s := structures[i]
		if s.done:
			continue
		var released := s.evaluate(probe)
		_shed_covering(s)
		if s.is_tree:
			_shed_branches(s, not released.is_empty())
		if not s.shattered.is_empty():
			_glass_bursts(s)
		if released.is_empty():
			continue
		_release_all(s, released)

	var t1 := Time.get_ticks_usec()
	# ---- peças soltas ----------------------------------------------------------
	var hold := delta * FORCE_SLICES
	var fslot := _tick % FORCE_SLICES
	var count := free.size()
	# Nem toda peça precisa das 20 atualizações por segundo: os pedaços (tábuas) vão a
	# cada duas voltas do rodízio (10 Hz) e quem está dormindo no chão a cada quatro
	# (5 Hz: é só para o vento poder acordá-la).
	@warning_ignore("integer_division")
	var turn := _tick / FORCE_SLICES
	for i in range(fslot, count, FORCE_SLICES):
		var p := free[i]
		var body := p.body
		if not is_instance_valid(body):
			continue
		var visit := turn + i
		if body.sleeping:
			if (visit & 3) == 0:
				_apply_wind(p, hold, i)
		elif not p.fragment:
			_apply_wind(p, hold, i)
		elif (visit & 1) == 0:
			_apply_wind(p, hold * 2.0, i)

	var t2 := Time.get_ticks_usec()
	if _tick % 30 == 0:
		_housekeeping()
	last_tick_end = Time.get_ticks_usec()
	_part_sum[0] += t1 - t0
	_part_sum[1] += t2 - t1
	_part_sum[2] += last_tick_end - t2
	_part_max[0] = maxi(_part_max[0], t1 - t0)
	_part_max[1] = maxi(_part_max[1], t2 - t1)
	_part_max[2] = maxi(_part_max[2], last_tick_end - t2)
	_calls_sum += _calls
	_calls = 0
	ticks_done += 1
	var ms := (last_tick_end - t0) / 1000.0
	script_ms_last = ms
	script_ms_sum += ms
	script_ms_max = maxf(script_ms_max, ms)
	script_ticks += 1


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
	bursts.emit(at, s.last_wind * 0.4 + Vector3(0.0, 3.0, 0.0), p.color.lightened(0.1), 2 + int(chance * 6.0), 0.5, DebrisSprites.Cat.ROOF)
	shed_events += 1


## Galhos e folhas saem antes de a árvore cair (regras em Fracture, docs/FISICA.md 6.7):
##  - a copa rala de verdade a partir de 26,8 m/s (grau de dano 1): `leaf_loss` sobe com o
##    vento de referência e nunca desce; os cartões somem no shader na ordem do sorteio de
##    cada um e o mesmo tanto sai como partícula de folha;
##  - os galhos principais saem um a um a partir de 33,1 m/s (grau de dano 2): somem da
##    malha e viram corpo rígido (se o teto de peças soltas deixar);
##  - raminhos finos saem como lascas escuras, como antes.
## A área da copa presa cai com o que se foi (Fracture.crown_factor).
## `falling` = a árvore acabou de se soltar nesta avaliação: a copa ainda perde as folhas
## daquele vento (a mesma rajada que a derrubou), mas nenhum galho sai mais dela.
func _shed_branches(s: Structure, falling: bool = false) -> void:
	var p := s.pieces[0]
	if (not p.attached and not falling) or p.tree.is_empty() or s.last_speed < Fracture.BRANCH_SMALL_WIND * (1.0 - Fracture.LEAF_SCATTER):
		return
	var t := p.tree
	var mesh: MeshInstance3D = t.mesh
	var speed := s.last_speed
	var crown_r := p.half.x / 0.8
	var crown := s.center
	# ---- folhas ----
	var loss := Fracture.leaf_loss(speed, float(t.v_bare), float(t.leaf_scatter))
	if loss > float(t.leaf_loss) + 0.002:
		# os cartões de sorteio entre o valor antigo e o novo, nos galhos que ainda estão lá
		var cards := (loss - float(t.leaf_loss)) * float(t.cards) * (1.0 - float(t.card_gone))
		t.leaf_loss = loss
		mesh.set_instance_shader_parameter(&"leaf_loss", loss)
		leaves_lost += cards
		t.leaf_carry = float(t.leaf_carry) + cards * Fracture.LEAF_PARTICLES_PER_CARD
		var n := mini(int(t.leaf_carry), 40)
		if n > 0:
			t.leaf_carry = float(t.leaf_carry) - n
			if bursts != null:
				var leaf_kind := DebrisSprites.Cat.NEEDLE if int(t.species) == TreeBuilder.Species.CONIFER else DebrisSprites.Cat.LEAF
				bursts.emit(crown, s.last_wind * 0.6, p.color, n, crown_r * 0.75, leaf_kind)
		p.area = float(t.area0) * Fracture.crown_factor(loss, float(t.card_gone))
	# ---- galhos principais ----
	var winds: Array = t.limb_winds
	var next := int(t.next_limb)
	if not falling and next < winds.size() and speed >= float(winds[next][0]):
		t.next_limb = next + 1
		_break_limb(p, s, t.limbs[int(winds[next][1])])
	# ---- raminhos ----
	if bursts == null or speed < Fracture.BRANCH_LARGE_WIND:
		return
	var chance := clampf((speed - Fracture.BRANCH_LARGE_WIND) / 25.0, 0.0, 1.0) * 0.3
	if randf() > chance:
		return
	var at := crown + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * p.half.x
	bursts.emit(at, s.last_wind * 0.35, Color(0.24, 0.18, 0.13), 2 + int(chance * 6.0), p.half.x * 0.4, DebrisSprites.Cat.TWIG)
	shed_events += 1


## Solta um galho principal: some da árvore e nasce como corpo rígido (pedaço reciclável,
## sem colisão entre detritos), se o teto de peças soltas deixar.
func _break_limb(p: Piece, s: Structure, limb: Dictionary) -> void:
	# o galho entra como pedaço: recicla um pedaço parado antigo se o teto pedir
	var cap := fragment_cap()
	if fragments.size() + 1 > cap:
		_recycle(fragments.size() + 1 - cap)
	var room := free.size() < MAX_FREE and fragments.size() < cap
	var part := Fracture.break_limb(p, limb, room)
	limbs_broken += 1
	var at := p.body.global_transform * Vector3.ZERO
	p.area = float(p.tree.area0) * Fracture.crown_factor(float(p.tree.leaf_loss), float(p.tree.card_gone))
	if part != null:
		at = part.position()
		part.set_fragment_layers()
		part.body.angular_damp = TREE_ROLL_DAMP
		part.body.linear_velocity = s.last_wind * 0.25 + Vector3(0.0, 1.0, 0.0)
		part.body.angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5), randf_range(-1.0, 1.0))
		part.last_vel = part.body.linear_velocity
		part.last_tick = _tick
		part.release_tick = _tick
		part.attached = false
		free.append(part)
		fragments.append(part)
	piece_broken.emit(at, Piece.Kind.TREE, Fracture.limb_mass(float(p.tree.mass0), float(limb.wood_share)))
	if bursts != null:
		bursts.emit(at, s.last_wind * 0.35, Color(0.62, 0.5, 0.33), 8, 0.6, DebrisSprites.Cat.WOOD)
	if log_events:
		print("GALHO %d de %s em %s com %.1f m/s (%.0f kg%s)" % [int(limb.id), s.name, _where(at), s.last_speed,
			Fracture.limb_mass(float(p.tree.mass0), float(limb.wood_share)), "" if part != null else ", sem corpo: teto"])


## Cacos claros de cada janela que acabou de estilhaçar.
func _glass_bursts(s: Structure) -> void:
	for p in s.shattered:
		glass_broken += 1
		glass_shattered.emit(p.position())
		if bursts != null:
			for window in p.windows:
				if is_instance_valid(window):
					# a maior parte dos cacos cai ali mesmo; o vento leva o resto
					bursts.emit(window.global_position, s.last_wind * 0.25, GLASS_COLOR, 10, 0.35, DebrisSprites.Cat.GLASS)
		if log_events:
			print("VIDRO %s em %s com %.1f m/s" % [s.name, _where(p.position()), s.last_speed])
	s.shattered.clear()


## Peças que a estrutura acabou de soltar: viram detrito e a caixa de obstáculo é refeita.
func _release_all(s: Structure, released: Array[Piece]) -> void:
	for p in released:
		# o vidro não sobrevive à queda do painel
		s.break_glass(p)
		_on_released(p)
	if not s.shattered.is_empty():
		_glass_bursts(s)
	obstacles.set_boxes(s.id, s.obstacle_boxes())


static func _where(v: Vector3) -> String:
	return "(%.0f, %.1f, %.0f)" % [v.x, v.y, v.z]


func _on_released(p: Piece) -> void:
	released_total += 1
	free.append(p)
	if p.kind == Piece.Kind.TREE:
		# tronco × raiz: decidido na criação da árvore pelo critério do ForestGALES
		var snap: bool = p.tree.get("snap", false)
		if snap:
			Fracture.snap_tree(p)
			trees_snapped += 1
			if log_events:
				print("ÁRVORE partida em %s com %.1f m/s (corte a %.1f m)" % [_where(p.position()), p.peak_wind, float(p.tree.cut)])
		else:
			trees_uprooted += 1
			if log_events:
				print("ÁRVORE desenraizada em %s com %.1f m/s (falha nominal a %.1f m/s, copa com %.0f%% da área)" % [_where(p.position()), p.peak_wind, p.v_fail,
					100.0 * p.area / maxf(float(p.tree.get("area0", p.area)), 1.0e-6)])
		# Solta, a árvore deixa de ser a caixa-placa da fase 1: arrasto de copa porosa e
		# perfilada (HWIND) e nenhuma sustentação de placa (ver Aero.free_tree_cn).
		p.cn = Aero.free_tree_cn(p.half)
		p.lift_k = 0.0
		# a copa não rola como a esfera da sua forma de colisão: os galhos cravam no chão
		# e travam o giro (amortecimento angular: estimativa)
		p.body.angular_damp = TREE_ROLL_DAMP
	var where := p.position()
	piece_released.emit(where, p.kind, p.mass)
	var wind := probe.wind_at(where + Vector3(0.0, 2.0, 0.0))
	if first_release_wind <= 0.0:
		first_release_wind = p.peak_wind
	# sai com um quinto do vento: a ligação cede num estalo, não do repouso
	p.body.linear_velocity = wind * 0.2 + Vector3(0.0, 1.5, 0.0)
	p.body.angular_velocity = Vector3(randf_range(-2.0, 2.0), randf_range(-1.0, 1.0), randf_range(-2.0, 2.0))
	p.last_vel = p.body.linear_velocity
	p.last_tick = _tick
	p.release_tick = _tick
	var size := p.area
	if bursts != null:
		bursts.emit(where, wind * 0.5, p.color, clampi(int(size * 3.0), 4, 28), sqrt(size) * 0.6, DebrisSprites.category_for_kind(p.kind))
	if _puff_budget > 0 and p.kind != Piece.Kind.FENCE:
		_puff_budget -= 1
		sim.add_puff(where, clampf(size * 0.06, 0.1, 0.6))


## Força do vento numa peça solta: pressão normal em cada par de faces da caixa.
func _apply_wind(p: Piece, hold: float, index: int = -1) -> void:
	var body := p.body
	if not is_instance_valid(body) or body.is_queued_for_deletion():
		return
	_calls += 1
	var pos := body.global_position
	if not body.sleeping and _impact(p, body, pos, index):
		return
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
	if spin > 0.05 and p.lift_k > 0.0:
		var lift_dir := omega.cross(rel_dir)
		var ll := lift_dir.length()
		if ll > 0.01:
			var plate := 4.0 * maxf(half.x * half.y, maxf(half.y * half.z, half.z * half.x))
			force += lift_dir / ll * (0.5 * RHO * MAGNUS_CL * p.lift_k * plate * rel_speed * rel_speed * minf(spin / 0.64, 1.0))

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
		force.y += 0.5 * RHO * GROUND_LIFT * p.lift_k * plan * horizontal
		# Zona morta: peça deitada, parada, com vento que não vence o atrito (0,7; aqui
		# 0,5 de folga) nem o peso. O atrito estático a seguraria de qualquer jeito, então
		# a força é zerada e o corpo pode dormir em vez de ficar tremendo no chão.
		var flat := 4.0 * maxf(half.x * half.y, maxf(half.y * half.z, half.z * half.x))
		if plan > 0.8 * flat and body.linear_velocity.length_squared() < REST_SPEED * REST_SPEED:
			var weight := p.mass * SimConfig.GRAVITY
			if force.y < 0.6 * weight and Vector2(force.x, force.z).length() < 0.5 * (weight - maxf(force.y, 0.0)):
				if body.constant_force != Vector3.ZERO:
					body.constant_force = Vector3.ZERO
					body.constant_torque = Vector3.ZERO
				return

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


## Acha o impacto: a variação de velocidade desde a última atualização que a força do
## vento e a gravidade não explicam veio de um contato. Devolve true se a peça foi
## trocada pelos pedaços (o corpo antigo não existe mais).
func _impact(p: Piece, body: RigidBody3D, pos: Vector3, index: int) -> bool:
	var vel := body.linear_velocity
	var before := p.last_vel
	var ticks := _tick - p.last_tick
	p.last_vel = vel
	var known := p.last_tick >= 0 and ticks > 0 and ticks <= FORCE_SLICES * 3
	p.last_tick = _tick
	if not known or _tick - p.release_tick < RELEASE_GRACE:
		return false
	if p.break_pending > 0.0 and enable_breaks and index >= 0:
		# bateu num tick em que a cota de quebras já tinha sido usada: quebra agora
		return _shatter(p, pos, vel, p.break_pending, index)
	if (vel - before).length_squared() < Fracture.MISSILE_MIN_DV * Fracture.MISSILE_MIN_DV:
		return false
	var push := Fracture.contact_impulse(vel, before, body.constant_force, p.mass, ticks * _delta)
	var dv := minf(push.length(), (vel - before).length())
	if dv < Fracture.MISSILE_MIN_DV:
		return false
	piece_hit.emit(pos, p.mass, dv)
	if enable_missiles and Fracture.is_missile(before.length(), dv):
		_missile(p, pos, before, push, dv, ticks * _delta)
	if enable_breaks and p.breaks_left > 0 and Fracture.breaks(dv) and index >= 0:
		return _shatter(p, pos, vel, dv, index)
	return false


## Troca a peça `free[index]` pelos seus pedaços, se o teto deixar.
func _shatter(p: Piece, pos: Vector3, vel: Vector3, dv: float, index: int) -> bool:
	if _break_budget <= 0:
		p.break_pending = dv
		return false
	p.break_pending = 0.0
	var want := Fracture.MAX_PARTS
	var cap := fragment_cap()
	if fragments.size() + want > cap:
		_recycle(fragments.size() + want - cap)
	if fragments.size() + want > cap or free.size() + want > MAX_FREE:
		return false
	var parts := Fracture.shatter(p, _rng)
	if parts.is_empty():
		p.breaks_left = 0
		return false
	_break_budget -= 1
	breaks_total += 1
	fragments_total += parts.size()
	piece_broken.emit(pos, p.kind, p.mass)
	if p.fragment:
		fragments.erase(p)
	for part in parts:
		part.last_tick = _tick
		fragments.append(part)
	free[index] = parts[0]
	for k in range(1, parts.size()):
		free.append(parts[k])
	if bursts != null:
		# lascas da cor da peça e da madeira crua de dentro
		bursts.emit(pos, vel * 0.5, p.color, clampi(int(p.area * 2.0), 6, 20), sqrt(p.area) * 0.5, DebrisSprites.category_for_kind(p.kind))
		bursts.emit(pos, vel * 0.5, Color(0.62, 0.5, 0.33), clampi(int(p.area * 1.5), 4, 14), sqrt(p.area) * 0.4, DebrisSprites.Cat.WOOD)
	if _puff_budget > 0 and pos.y < 4.0:
		_puff_budget -= 1
		sim.add_puff(pos, clampf(p.area * 0.04, 0.08, 0.4))
	if log_events:
		print("QUEBRA tipo=%d em %s dv=%.1f m/s -> %d pedaços (massa %.0f kg)" % [p.kind, _where(pos), dv, parts.size(), p.mass])
	return true


## Teto de pedaços vivos agora: a folga sob MAX_FREE depois das peças inteiras.
func fragment_cap() -> int:
	return clampi(MAX_FREE - FRAGMENT_RESERVE - (free.size() - fragments.size()), MIN_FRAGMENTS, MAX_FRAGMENTS)


## Libera até `count` pedaços, dos mais antigos para os mais novos, entre os que já
## estão parados (dormindo ou quase) há tempo suficiente.
func _recycle(count: int) -> void:
	var i := 0
	while count > 0 and i < fragments.size():
		var f := fragments[i]
		var body := f.body
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			fragments.remove_at(i)
			continue
		if f.free_time >= RECYCLE_AGE and (body.sleeping or body.linear_velocity.length_squared() < RECYCLE_SPEED * RECYCLE_SPEED):
			body.queue_free()
			fragments.remove_at(i)
			recycled_total += 1
			count -= 1
		else:
			i += 1


## Míssil de vento: o detrito `p` vinha a `before` e perdeu `dv` num contato. Se o que
## ele tocou é uma peça presa, ela perde resistência na proporção da energia do choque
## (Fracture.missile_damage) e o vidro dela estilhaça. Só roda quando há impacto, então
## a procura (estruturas pela caixa, depois peças pela caixa) custa quase nada.
func _missile(p: Piece, pos: Vector3, before: Vector3, push: Vector3, dv: float, dt: float) -> void:
	# a caixa do detrito, com folga, esticada para trás pelo último trecho percorrido
	# (o choque foi em algum ponto dele)
	var box := Structure._world_box(p).grow(0.35)
	var back := pos - before * dt
	box = box.merge(AABB(back - box.size * 0.5, box.size))
	var target: Piece = null
	var target_s: Structure = null
	var best := 1.0e9
	for s in structures:
		if s.done or not s.bounds.intersects(box):
			continue
		for q in s.pieces:
			if not q.attached or not Fracture.missile_target(q.kind):
				continue
			var qbox := Structure._world_box(q)
			if not qbox.intersects(box):
				continue
			# o ponto do alvo mais perto do detrito tem de estar do lado de onde veio o tranco
			var nearest := pos.clamp(qbox.position, qbox.end)
			if not Fracture.hits_target(push, nearest - pos):
				continue
			var d := nearest.distance_squared_to(pos)
			if d < best:
				best = d
				target = q
				target_s = s
	if target == null:
		return
	missile_hits += 1
	var speed := before.length()
	target_s.last_wind = before
	target_s.break_glass(target)
	var damage := Fracture.missile_damage(p.mass, dv, target.strength, speed)
	var released := target_s.hit(target, damage)
	if log_events:
		print("MÍSSIL %.0f kg a %.1f m/s (dv %.1f, %.1f kJ) em %s tipo=%d de %s: dano %.0f%%, resta %.0f%%%s" % [
			p.mass, speed, dv, Fracture.impact_energy(p.mass, dv, speed) / 1000.0, _where(pos), target.kind, target_s.name,
			damage * 100.0, target.health * 100.0, " -> soltou %d" % released.size() if not released.is_empty() else ""])
	if bursts != null:
		bursts.emit(pos, before * 0.2, target.color, clampi(int(damage * 20.0), 3, 16), 0.5, DebrisSprites.category_for_kind(target.kind))
	if not released.is_empty():
		missile_releases += released.size()
		_release_all(target_s, released)
	elif not target_s.shattered.is_empty():
		_glass_bursts(target_s)


func _housekeeping() -> void:
	airborne = 0
	fastest = 0.0
	highest = 0.0
	asleep = 0
	# acima do teto, os primeiros a sair são os pedaços parados mais antigos
	if free.size() > MAX_FREE:
		_recycle(free.size() - MAX_FREE)
	var kept: Array[Piece] = []
	for p in free:
		var body := p.body
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		if body.sleeping:
			asleep += 1
		var pos := body.global_position
		if pos.y < -10.0 or Vector2(pos.x, pos.z).length() > KILL_RADIUS or pos.y > 900.0:
			body.queue_free()
			continue
		p.free_time += 0.5
		if pos.y > p.half.length() + 1.0:
			airborne += 1
			highest = maxf(highest, pos.y)
		fastest = maxf(fastest, body.linear_velocity.length())
		if log_events and _tick % 120 == 0 and p.kind == Piece.Kind.TREE and not p.tree.is_empty() and p.tree.snap:
			print("COPA da árvore partida em %s a %.1f m/s" % [_where(pos), body.linear_velocity.length()])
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
	var alive: Array[Piece] = []
	for f in fragments:
		if is_instance_valid(f.body) and not f.body.is_queued_for_deletion():
			alive.append(f)
	fragments = alive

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
	var script_avg := script_ms_sum / maxf(script_ticks, 1.0)
	var script_peak := script_ms_max
	var ticks := maxf(script_ticks, 1.0)
	var parts := "estruturas %.2f (pico %.1f) · peças %.2f (pico %.1f; %.0f atualizações por tick) · limpeza %.2f (pico %.1f)" % [
		_part_sum[0] / ticks / 1000.0, _part_max[0] / 1000.0, _part_sum[1] / ticks / 1000.0, _part_max[1] / 1000.0, _calls_sum / ticks,
		_part_sum[2] / ticks / 1000.0, _part_max[2] / 1000.0]
	_part_sum = [0, 0, 0]
	_part_max = [0, 0, 0]
	_calls_sum = 0
	script_ms_sum = 0.0
	script_ms_max = 0.0
	script_ticks = 0
	return "estruturas=%d peças soltas=%d (total %d, dormindo %d) no ar=%d mais rápida=%.1f m/s mais alta=%.0f m · dano %.0f%% · vento a 3 m %.1f m/s · 1ª falha com %.1f m/s · quebras=%d pedaços=%d (reciclados %d) míssil=%d (soltou %d) vidros=%d árvores partidas=%d desenraizadas=%d galhos=%d cartões de folha=%.0f · script %.1f ms (pico %.1f)" % [
		structures.size(), free.size(), released_total, asleep, airborne, fastest, highest, damage_fraction() * 100.0, peak_ground_wind, first_release_wind,
		breaks_total, fragments.size(), recycled_total, missile_hits, missile_releases, glass_broken, trees_snapped, trees_uprooted, limbs_broken, leaves_lost, script_avg, script_peak] + " = " + parts
