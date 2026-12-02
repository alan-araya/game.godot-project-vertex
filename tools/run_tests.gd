extends SceneTree
## Testes da física que não precisam de GPU. Rodar sem janela:
##   godot --headless --path . --script tools/run_tests.gd
## Sai com código 0 se tudo passou. O que depende da GPU (o solver contra o modelo)
## é conferido por `-- --selftest` na cena principal.

var _failures := 0
var _checks := 0
var _world: Node3D


func _initialize() -> void:
	_run()


func _run() -> void:
	# os corpos de teste precisam estar na árvore: espera o primeiro quadro
	await process_frame
	print("== modelo do vórtice ==")
	_test_vatistas()
	_test_cyclostrophic()
	_test_boundary_layer()
	_test_continuity()
	_test_ef_presets()
	_test_funnel()
	print("== cargas de vento ==")
	_test_aero()
	print("== falha progressiva ==")
	_test_structure()
	print("== destruição fina: quebra por impacto ==")
	_test_fracture()
	print("== destruição fina: árvore, tronco × raiz ==")
	_test_tree()
	print("== árvores dos modelos prontos: folhas e galhos ==")
	_test_tree_models()
	print("== destruição fina: vidro ==")
	_test_glass()
	print("== destruição fina: míssil de vento ==")
	_test_missile()
	print("== atmosfera (fase 4): chuva, raio, cabos, som ==")
	_test_atmosphere()
	print("== qualidade automática (fase 5) ==")
	_test_auto_quality()
	print("== câmera de voo livre ==")
	_test_camera()
	print("== chuva em espaço de tela ==")
	_test_rain_streaks()
	print("== detritos leves: atlas e categorias ==")
	_test_debris_sprites()
	print("")
	print("TESTES: %d verificações, %d falhas -> %s" % [_checks, _failures, "PASSOU" if _failures == 0 else "FALHOU"])
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, text: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  [%s] %s" % ["ok" if ok else "FALHOU", text])


func _near(a: float, b: float, tol: float) -> bool:
	return absf(a - b) <= tol


# ---- perfil tangencial ------------------------------------------------------

func _test_vatistas() -> void:
	_check(_near(TornadoModel.vatistas(1.0), 1.0, 1e-6), "Vatistas n=2 vale 1 no raio do vento máximo")
	var best := 0.0
	var at := 0.0
	for i in 4000:
		var rho := 0.001 + i * 0.002
		var v := TornadoModel.vatistas(rho)
		if v > best:
			best = v
			at = rho
	_check(_near(at, 1.0, 0.003) and _near(best, 1.0, 1e-4), "o pico do perfil fica em rho = 1 (achado %.3f, valor %.4f)" % [at, best])
	_check(_near(TornadoModel.vatistas(0.01) / 0.01, sqrt(2.0), 1e-3), "núcleo: rotação de corpo rígido (v/rho -> raiz de 2)")
	_check(_near(TornadoModel.vatistas(50.0) * 50.0, sqrt(2.0), 1e-3), "fora: vórtice potencial (v·rho -> raiz de 2)")


## dp/dr = rho·v²/r: a integral numérica tem de dar a forma fechada pi/2 - atan(rho²).
func _test_cyclostrophic() -> void:
	_check(_near(TornadoModel.vatistas_deficit(0.0), PI * 0.5, 1e-9), "déficit central = (pi/2)·rho_ar·V² = 1,571·rho_ar·V²")
	for rho0: float in [0.0, 0.5, 1.0, 2.0]:
		var sum := 0.0
		var steps := 200000
		var top := 400.0
		var dr := (top - rho0) / steps
		for i in steps:
			var r := rho0 + (i + 0.5) * dr
			var v := TornadoModel.vatistas(r)
			sum += v * v / r * dr
		# cauda de 400 ao infinito: v² / r = 2 / r³ -> 1 / r²
		sum += 1.0 / (top * top)
		_check(_near(sum, TornadoModel.vatistas_deficit(rho0), 2e-4), "equilíbrio ciclostrófico em rho = %.1f: integral %.5f, forma fechada %.5f" % [rho0, sum, TornadoModel.vatistas_deficit(rho0)])
	var m := TornadoModel.new()
	m.apply_ef(5)
	m.subvortices = 0
	m.vmax = 95.0
	var hpa := m.pressure_deficit(m.center) / 100.0
	# Manchester, SD (2003): 100 hPa medidos com Vmax de 92 a 98 m/s
	_check(hpa > 80.0 and hpa < 135.0, "déficit central com vmax de 95 m/s: %.0f hPa (medido em Manchester SD 2003: 100 hPa)" % hpa)


func _test_boundary_layer() -> void:
	var m := TornadoModel.new()
	var best := 0.0
	var at := 0.0
	for i in 4000:
		var z := i * 0.01
		var g := m.boundary_layer(z)
		if g > best:
			best = g
			at = z
	_check(_near(best, 1.0, 2e-3), "camada limite normalizada: pico = 1 (achado %.4f)" % best)
	_check(at > 2.0 and at < 15.0, "o vento máximo fica a poucos metros do chão (%.1f m)" % at)
	_check(_near(m.boundary_layer(0.0), 0.0, 1e-9), "vento zero no chão")
	_check(_near(m.boundary_layer(500.0), TornadoModel.ALOFT, 1e-3), "acima da camada limite: %.3f do pico (o chão é ~13%% mais forte)" % m.boundary_layer(500.0))


## O par influxo radial + subida tem de ser sem divergência (com o núcleo de raio constante).
func _test_continuity() -> void:
	var m := TornadoModel.new()
	m.apply_ef(3)
	m.translation = Vector3.ZERO
	m.ambient = Vector3.ZERO
	m.widen = 0.0
	m.two_cell = 0.0
	m.center = Vector3.ZERO
	var worst := 0.0
	var scale := m.radial_max() / m.core_radius
	var h := 0.01
	for r: float in [5.0, 15.0, 26.0, 40.0, 80.0]:
		for z: float in [1.0, 3.0, 5.0, 12.0, 40.0]:
			var ur_p := m.wind_at(Vector3(r + h, z, 0.0)).x
			var ur_m := m.wind_at(Vector3(r - h, z, 0.0)).x
			var w_p := m.wind_at(Vector3(r, z + h, 0.0)).y
			var w_m := m.wind_at(Vector3(r, z - h, 0.0)).y
			var div := ((r + h) * ur_p - (r - h) * ur_m) / (2.0 * h * r) + (w_p - w_m) / (2.0 * h)
			worst = maxf(worst, absf(div) / scale)
	_check(worst < 1e-3, "continuidade: divergência máxima = %.6f × (Ur / R)" % worst)
	var inflow := m.wind_at(Vector3(m.core_radius, m.inflow_depth * 0.577, 0.0)).x
	_check(_near(-inflow, m.radial_max(), 0.02 * m.radial_max()), "influxo máximo = vmax / razão de giro (%.1f m/s, esperado %.1f)" % [-inflow, m.radial_max()])


## Cada preset tem de produzir, em relação ao chão, um pico dentro da sua classe EF.
func _test_ef_presets() -> void:
	for level in 6:
		var m := TornadoModel.new()
		m.apply_ef(level)
		m.center = Vector3.ZERO
		var peak := 0.0
		for phase_step in 8:
			m.sub_phase = TAU * phase_step / 8.0
			for a in 72:
				var ang := TAU * a / 72.0
				for k: float in [0.7, 0.85, 1.0, 1.15, 1.3]:
					for z: float in [3.0, 4.0, 6.0, 10.0]:
						var p := Vector3(cos(ang), 0.0, sin(ang)) * (m.core_radius * k) + Vector3(0.0, z, 0.0)
						peak = maxf(peak, m.wind_at(p).length())
		var got := TornadoModel.ef_of(peak)
		_check(got == level, "preset %s: pico de %.1f m/s a até 10 m do chão -> EF%d" % [TornadoModel.EF_PRESETS[level].name, peak, got])


func _test_funnel() -> void:
	var m := TornadoModel.new()
	m.apply_ef(0)
	_check(m.funnel_radius(0.0) == 0.0, "EF0: o funil de condensação não chega ao chão (base da nuvem a %d m)" % int(SimConfig.CLOUD_BASE))
	m.apply_ef(4)
	_check(m.funnel_radius(0.0) > 5.0, "EF4: o funil toca o chão (raio %.0f m)" % m.funnel_radius(0.0))
	_check(m.funnel_radius(200.0) > m.funnel_radius(50.0), "o funil alarga com a altura (%.0f m a 50 m, %.0f m a 200 m)" % [m.funnel_radius(50.0), m.funnel_radius(200.0)])
	# o funil toca o chão quando o déficit central passa de rho·g·z_base
	var need_v := sqrt(SimConfig.GRAVITY * SimConfig.CLOUD_BASE / (PI * 0.5)) / TornadoModel.ALOFT
	m.vmax = need_v * 1.02
	m.subvortices = 0
	var above := m.funnel_radius(0.0) > 0.0
	m.vmax = need_v * 0.98
	_check(above and m.funnel_radius(0.0) == 0.0, "limiar do funil no chão: vmax = %.1f m/s" % need_v)


# ---- cargas ---------------------------------------------------------------------

func _piece(kind: Piece.Kind, size: Vector3, mass: float, xform: Transform3D) -> Piece:
	var cube := BoxMesh.new()
	if _world == null:
		_world = Node3D.new()
		root.add_child(_world)
	var p := Piece.make_box(_world, xform, size, mass, null, kind, cube)
	return p


func _test_aero() -> void:
	_check(_near(Aero.q(50.0), 1500.0, 1.0), "pressão dinâmica a 50 m/s = %.0f Pa" % Aero.q(50.0))
	var wall := _piece(Piece.Kind.WALL, Vector3(2.7, 2.8, 0.2), 340.0, Transform3D.IDENTITY)
	wall.area = 2.7 * 2.8
	wall.v_fail = 60.0
	wall.normal_local = Vector3(0, 0, 1)
	var strength := Aero.strength_for(wall, 0.0)
	_check(_near(Aero.attached_load(wall, 60.0, 1.0, false, 0.0, 0.0), strength, 1.0), "parede: a carga no vento de falha (60 m/s) é igual à resistência (%.0f N)" % strength)
	var breached := Aero.attached_load(wall, 60.0, 1.0, true, 0.0, 0.0)
	_check(breached > strength * 1.2, "casa aberta: pressão interna sobe a carga em %.0f%%" % ((breached / strength - 1.0) * 100.0))
	var side := Aero.attached_load(wall, 60.0, 0.0, false, 0.0, 0.0)
	_check(side < strength and side > strength * 0.3, "parede de lado para o vento: só a sucção (%.0f%% da carga de frente)" % (side / strength * 100.0))

	var roof := _piece(Piece.Kind.ROOF, Vector3(3.0, 0.14, 2.5), 3.0 * 2.5 * 28.0, Transform3D.IDENTITY)
	roof.area = 7.5
	roof.v_fail = 53.0
	var roof_strength := Aero.strength_for(roof, 1.0)
	var with_core := Aero.attached_load(roof, 45.0, 1.0, false, 6000.0, 1.0)
	_check(with_core > roof_strength, "telhado: 45 m/s não arrancam sozinhos, mas com 60 hPa de déficit do núcleo arrancam")
	_check(Aero.attached_load(roof, 45.0, 1.0, false, 0.0, 1.0) < roof_strength, "telhado resiste a 45 m/s sem o déficit de pressão")

	# número de Tachikawa e decolagem (docs/pesquisa/03)
	_check(_near(Aero.tachikawa(4.04 * sqrt(20.0), 1.0, 20.0), 1.0, 0.01), "Tachikawa K = 1 em U = 4,04·raiz(m/A)")
	var plywood := sqrt(2.0 * 6.7 * SimConfig.GRAVITY / (SimConfig.RHO_AIR * DebrisManager.GROUND_LIFT))
	_check(plywood > 12.0 and plywood < 22.0, "compensado (6,7 kg/m²) decola do chão com %.0f m/s" % plywood)
	var wall_takeoff := sqrt(2.0 * Village.WALL_DENSITY * SimConfig.GRAVITY / (SimConfig.RHO_AIR * DebrisManager.GROUND_LIFT))
	_check(wall_takeoff > 38.0 and wall_takeoff < 50.0, "painel de parede (45 kg/m²) decola do chão com %.0f m/s (EF1-EF2)" % wall_takeoff)
	# carro de 1500 kg: desliza perto de 43 m/s (Fujita: 39; Schmidlin: tomba a 52)
	var slide := Aero.sliding_speed(1500.0, 0.7, 0.9, 4.4 * 1.25, DebrisManager.GROUND_LIFT, 4.4 * 1.8)
	_check(slide > 36.0 and slide < 54.0, "carro de 1500 kg começa a deslizar com %.0f m/s (medido: 39 a 52)" % slide)
	var car_takeoff := sqrt(2.0 * 1500.0 * SimConfig.GRAVITY / (SimConfig.RHO_AIR * DebrisManager.GROUND_LIFT * 4.4 * 1.8))
	_check(car_takeoff > 70.0 and car_takeoff < 100.0, "carro só decola com %.0f m/s (EF4-EF5)" % car_takeoff)
	_check(_near(Aero.terminal_speed(45.0, 1.0, 1.2), 24.8, 0.3), "queda terminal de um painel de parede de lado: %.1f m/s" % Aero.terminal_speed(45.0, 1.0, 1.2))


# ---- estrutura ---------------------------------------------------------------------

class FakeProbe:
	extends WindProbe
	var wind := Vector3.ZERO

	func _init() -> void:
		super(null, TornadoModel.new())

	func wind_at(_p: Vector3) -> Vector3:
		return wind

	func pressure_deficit(_p: Vector3) -> float:
		return 0.0


## Três painéis de parede em linha, só o primeiro preso ao chão, e um de telhado em cima.
func _test_structure() -> void:
	var s := Structure.new()
	var pieces: Array[Piece] = []
	for i in 3:
		var p := _piece(Piece.Kind.WALL, Vector3(2.0, 2.8, 0.2), 250.0, Transform3D(Basis.IDENTITY, Vector3(i * 2.0, 1.4, 0.0)))
		p.area = 5.6
		p.v_fail = 60.0
		p.normal_local = Vector3(0, 0, 1)
		p.ground_w = 0.5 if i == 0 else 0.0
		s.add(p)
		pieces.append(p)
	var roof := _piece(Piece.Kind.ROOF, Vector3(6.0, 0.14, 2.0), 330.0, Transform3D(Basis.IDENTITY, Vector3(2.0, 2.9, 0.0)))
	roof.area = 12.0
	roof.v_fail = 50.0
	s.add(roof)
	s.bond_touching(0.12, func(a: Piece.Kind, b: Piece.Kind) -> float: return 0.15 if a == b else 0.3)
	s.ref_points.append(Vector3(0, 3, 5))
	s.finalize()
	_check(pieces[0].bonds.size() == 2 and pieces[1].bonds.size() == 3 and roof.bonds.size() == 3, "ligações por contato: parede-parede e parede-telhado")

	var probe := FakeProbe.new()
	probe.wind = Vector3(0, 0, 40.0)
	_check(s.evaluate(probe).is_empty() and s.attached_count == 4, "40 m/s: nada se solta")
	probe.wind = Vector3(0, 0, 51.5)
	var gone := s.evaluate(probe)
	_check(gone.size() == 1 and gone[0] == roof, "51,5 m/s: só o telhado (vento de falha 50) se solta")
	_check(s.breached, "sem o telhado a casa passa a contar como aberta")
	var capacity_after := pieces[1].strength * pieces[1].remaining_w / pieces[1].total_w
	_check(capacity_after < pieces[1].strength * 0.6, "a parede do meio perdeu a ligação com o telhado: resistência cai para %.0f%%" % (capacity_after / pieces[1].strength * 100.0))
	probe.wind = Vector3(0, 0, 80.0)
	gone = s.evaluate(probe)
	_check(s.attached_count == 0 and s.done, "80 m/s: tudo se vai; quem perdeu o caminho até o chão cai junto (%d peças)" % gone.size())
	_check(_near(s.damage(), 1.0, 1e-6), "dano = 100%")


# ---- destruição fina (fase 3) -------------------------------------------------------

func _test_fracture() -> void:
	var vc := Fracture.critical_speed()
	_check(_near(vc, 5.96, 0.02), "velocidade crítica da madeira, MOR / (3·raiz(E·rho)) = %.2f m/s" % vc)
	var vb := Fracture.break_speed()
	_check(_near(vb, 8.43, 0.03) and _near(vb * vb / (2.0 * SimConfig.GRAVITY), 3.6, 0.1),
		"limiar de quebra: variação brusca de %.1f m/s (cair deitada de %.1f m)" % [vb, vb * vb / (2.0 * SimConfig.GRAVITY)])
	_check(not Fracture.breaks(vb - 0.5) and Fracture.breaks(vb + 0.5), "abaixo do limiar a peça fica inteira, acima quebra")

	# o vento e a gravidade não contam como impacto: só o que sobra da conta
	var force := Vector3(900.0, 300.0, 0.0)
	var v0 := Vector3(12.0, -3.0, 4.0)
	var dt := 0.05
	var v1 := v0 + (force / 60.0 + Vector3(0.0, -SimConfig.GRAVITY, 0.0)) * dt
	_check(Fracture.contact_dv(v1, v0, force, 60.0, dt) < 1.0e-4, "voo livre com vento e gravidade: variação de contato = 0")
	_check(_near(Fracture.contact_dv(Vector3.ZERO, Vector3(0.0, -10.0, 0.0), Vector3.ZERO, 60.0, dt), 10.0, 1.0e-3),
		"queda a 10 m/s que para no chão: impacto de 10 m/s (quebra)")
	_check(Fracture.contact_dv(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 60.0, dt) < Fracture.MISSILE_MIN_DV, "peça parada no chão não é impacto (só o peso)")
	# cerca de 30 kg prensada contra uma parede por 6 kN de vento: a parede devolve a força
	# inteira (200 m/s² × 0,05 s = 10 m/s de impulso por leitura), mas nada bateu
	_check(Fracture.contact_dv(Vector3.ZERO, Vector3.ZERO, Vector3(6000.0, 0.0, 0.0), 30.0, dt) < 1.0e-6
		and Fracture.contact_impulse(Vector3.ZERO, Vector3.ZERO, Vector3(6000.0, 0.0, 0.0), 30.0, dt).length() > Fracture.break_speed(),
		"peça prensada pelo vento contra a parede não é impacto: a velocidade não mudou")

	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var size := Vector3(2.7, 2.8, 0.2)
	var strips := Fracture.plan_strips(size, 0, rng)
	var share := 0.0
	var width := 0.0
	var moment := 0.0
	for part in strips:
		share += float(part.share)
		width += float(part.size.x)
		moment += float(part.share) * float(part.pos.x)
	_check(strips.size() >= Fracture.MIN_PARTS and strips.size() <= Fracture.MAX_PARTS and _near(width, 2.7, 1.0e-4),
		"painel de 2,7 m vira %d tábuas que somam a largura dele" % strips.size())
	_check(_near(share, 1.0, 1.0e-5) and absf(moment) < 1.0e-4, "plano de corte: as frações de massa somam 1 e o centro de massa não muda")

	# troca de verdade: painel solto voando e girando
	var mass := 2.7 * 2.8 * Village.WALL_DENSITY
	var wall := _piece(Piece.Kind.WALL, size, mass, Transform3D(Basis(Vector3.UP, 0.6), Vector3(3.0, 5.0, -2.0)))
	wall.breaks_left = Fracture.levels(Piece.Kind.WALL)
	wall.color = Color(0.2, 0.4, 0.6)
	wall.body.linear_velocity = Vector3(18.0, -6.0, 3.0)
	wall.body.angular_velocity = Vector3(0.0, 2.0, 0.0)
	var parts := Fracture.shatter(wall, rng)
	var total := 0.0
	var same := true
	var worst_dv := 0.0
	for f in parts:
		total += f.mass
		same = same and f.color == wall.color and f.fragment and f.breaks_left == 0 and not f.attached and _near(f.body.mass, f.mass, 1.0e-4)
		worst_dv = maxf(worst_dv, (f.body.linear_velocity - Vector3(18.0, -6.0, 3.0)).length())
	_check(parts.size() >= 3 and parts.size() <= 6 and _near(total, mass, 1.0e-3), "quebra conserva a massa: %d pedaços somam %.1f kg (painel: %.1f kg)" % [parts.size(), total, mass])
	_check(same and worst_dv < 2.0 * 1.4 + 1.3, "os pedaços herdam cor e velocidade (desvio máximo %.1f m/s, do giro e do estalo) e não quebram de novo" % worst_dv)
	_check(wall.body.is_queued_for_deletion(), "o corpo do painel inteiro é liberado")

	var gable := Fracture.plan_prism(Vector3(8.0, 2.2, 0.2), rng)
	share = 0.0
	var inside := true
	for part in gable:
		share += float(part.share)
		inside = inside and float(part.size.y) <= 2.2 + 1.0e-4 and _near(float(part.pos.y) - float(part.size.y) * 0.5, -1.1, 1.0e-4)
	_check(_near(share, 1.0, 1.0e-5) and inside, "empena: %d tábuas em pé na base do triângulo, frações somam 1" % gable.size())

	# galpão: dois níveis (placas, depois tábuas), massa conservada nos dois
	var shed_mass := 900.0
	var shed := _piece(Piece.Kind.SHED, Vector3(6.0, 3.0, 4.5), shed_mass, Transform3D(Basis.IDENTITY, Vector3(40.0, 1.5, 0.0)))
	shed.breaks_left = Fracture.levels(Piece.Kind.SHED)
	var plates := Fracture.shatter(shed, rng)
	total = 0.0
	for f in plates:
		total += f.mass
	var boards := Fracture.shatter(plates[0], rng)
	var plate_mass := plates[0].mass
	var board_total := 0.0
	var final_level := true
	for f in boards:
		board_total += f.mass
		final_level = final_level and f.breaks_left == 0 and Fracture.shatter(f, rng).is_empty() and not f.body.is_queued_for_deletion()
	_check(plates.size() == 5 and _near(total, shed_mass, 1.0e-3) and plates[0].breaks_left == 1, "galpão vira 5 placas (4 paredes e a cobertura) com a mesma massa")
	_check(boards.size() >= 3 and _near(board_total, plate_mass, 1.0e-3) and final_level, "uma placa do galpão ainda quebra em %d tábuas, e a tábua não quebra mais (último nível)" % boards.size())
	_check(Fracture.levels(Piece.Kind.CAR) == 0 and Fracture.levels(Piece.Kind.CHIMNEY) == 0 and Fracture.levels(Piece.Kind.TREE) == 0, "carro, chaminé e árvore não quebram por este caminho")

	# enfeites (fase 5): a janela da parede que quebra é cortada nas mesmas linhas das tábuas
	var glazed := _piece(Piece.Kind.WALL, Vector3(2.7, 2.8, 0.2), 340.0, Transform3D(Basis.IDENTITY, Vector3(60.0, 5.0, 0.0)))
	glazed.breaks_left = 1
	var window := MeshInstance3D.new()
	window.mesh = Piece.unit_cube()
	window.transform = Transform3D(Basis.from_scale(Vector3(1.4, 1.42, 0.07)), Vector3(0.2, 0.15, 0.125))
	glazed.body.add_child(window)
	var canopy := MeshInstance3D.new()
	canopy.mesh = Piece.unit_cube()
	canopy.transform = Transform3D(Basis(Vector3.RIGHT, 0.2).scaled_local(Vector3(2.2, 0.08, 1.3)), Vector3(0.0, 1.1, 0.7))
	glazed.body.add_child(canopy)
	var planks := Fracture.shatter(glazed, rng)
	var slices := 0
	var slice_width := 0.0
	var tilted := 0
	var fits := true
	for plank in planks:
		for child in plank.body.get_children():
			var decor := child as MeshInstance3D
			if decor == null or decor == plank.skin:
				continue
			if absf(decor.transform.basis.y.z) > 0.01:
				tilted += 1
				continue
			slices += 1
			slice_width += decor.transform.basis.x.x
			fits = fits and absf(decor.transform.origin.x) + decor.transform.basis.x.x * 0.5 <= plank.half.x + 1.0e-4
	_check(slices >= 2 and _near(slice_width, 1.4, 1.0e-4) and fits,
		"a janela da parede que quebra é repartida entre as tábuas: %d fatias que somam %.2f m, cada uma dentro da sua tábua" % [slices, slice_width])
	_check(tilted == 1, "o enfeite inclinado (cobertura da entrada) vai inteiro para a tábua mais próxima")


func _test_tree() -> void:
	# exemplo da pesquisa/02: d = 0,30 m, MOR = 40 MPa, f_nó = 0,85 -> 90 kN·m
	_check(_near(Fracture.snap_moment(0.3, 40.0e6) / 1000.0, 90.1, 0.3), "momento de quebra do tronco de 30 cm: %.1f kN·m (ForestGALES)" % (Fracture.snap_moment(0.3, 40.0e6) / 1000.0))
	_check(_near(Fracture.snap_moment(0.6, 40.0e6) / Fracture.snap_moment(0.3, 40.0e6), 8.0, 1.0e-6), "o momento de quebra cresce com d³")
	var oak := Fracture.tree_mode(TreeBuilder.Species.OAK, 10.0, 0.5, 0.5)
	_check(not oak.snap and oak.m_snap > oak.m_uproot, "carvalho atarracado (d = %.0f cm): a raiz cede antes (%.0f contra %.0f kN·m) -> desenraiza" % [oak.dbh * 100.0, oak.m_uproot / 1000.0, oak.m_snap / 1000.0])
	var poplar := Fracture.tree_mode(TreeBuilder.Species.POPLAR, 12.0, 0.8, 0.9)
	_check(poplar.snap, "álamo esguio e bem enraizado (d = %.0f cm): o tronco parte antes (%.0f contra %.0f kN·m)" % [poplar.dbh * 100.0, poplar.m_snap / 1000.0, poplar.m_uproot / 1000.0])
	var loose := Fracture.tree_mode(TreeBuilder.Species.POPLAR, 12.0, 0.8, 0.0)
	_check(not loose.snap and _near(loose.m_snap, poplar.m_snap, 1.0e-6), "o mesmo álamo com raiz fraca (C_reg mínimo) desenraiza: o solo decide")
	_check(not Fracture.tree_mode(TreeBuilder.Species.SHRUB, 3.5, 1.0, 1.0).snap, "arbusto nunca parte no tronco")
	# a mistura do vilarejo: a escala EF põe o tronco partido ~7 m/s acima do desenraizamento,
	# com ±20%: algo como 1 árvore em 7 parte antes de tombar
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var snapped := 0
	for i in 4000:
		var pick := rng.randf()
		var species := TreeBuilder.Species.OAK
		if pick < 0.2:
			species = TreeBuilder.Species.POPLAR
		elif pick < 0.44:
			species = TreeBuilder.Species.CONIFER
		elif pick < 0.57:
			species = TreeBuilder.Species.SHRUB
		if Fracture.tree_mode(species, rng.randf_range(7.0, 13.0), rng.randf(), rng.randf()).snap:
			snapped += 1
	var fraction := snapped / 4000.0
	_check(fraction > 0.05 and fraction < 0.3, "no vilarejo %.0f%% das árvores partem no tronco, o resto desenraiza" % (fraction * 100.0))

	# troca de verdade: toco estático + copa solta, massa conservada
	if _world == null:
		_world = Node3D.new()
		root.add_child(_world)
	var h := 12.0
	var trunk_r := 0.16 + h * 0.018
	var trunk_h := 8.0
	var com := h * 0.4
	var body := RigidBody3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = TreeBuilder.mesh(TreeBuilder.Species.POPLAR, 0)
	mesh.position = Vector3(0.0, -com, 0.0)
	mesh.scale = Vector3(1.0, h / TreeBuilder.H, 1.0)
	body.add_child(mesh)
	var trunk_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(trunk_r * 1.6, trunk_h, trunk_r * 1.6)
	trunk_shape.shape = box
	trunk_shape.position = Vector3(0.0, trunk_h * 0.5 - com, 0.0)
	body.add_child(trunk_shape)
	_world.add_child(body)
	body.global_position = Vector3(80.0, com, 0.0)
	var tree := Piece.wrap(body, Vector3(2.0, h * 0.5, 2.0), 700.0, Piece.Kind.TREE)
	var cut := 1.8
	tree.tree = {"snap": true, "cut": cut, "species": TreeBuilder.Species.POPLAR, "variant": 0, "mesh": mesh,
		"trunk_shape": trunk_shape, "trunk_r": trunk_r, "trunk_h": trunk_h, "com": com, "h": h}
	var before := _world.get_child_count()
	Fracture.snap_tree(tree)
	var stump := _world.get_child(_world.get_child_count() - 1) as StaticBody3D
	var stump_kg := Fracture.stump_mass(trunk_r, cut)
	_check(_world.get_child_count() == before + 1 and stump != null and stump.collision_layer == Piece.LAYER_GROUND,
		"árvore partida: o toco fica como corpo estático na camada do chão")
	_check(_near(tree.mass + stump_kg, 700.0, 1.0e-3) and _near(body.mass, tree.mass, 1.0e-4), "toco (%.0f kg) + copa (%.0f kg) = massa da árvore" % [stump_kg, tree.mass])
	var bottom := trunk_shape.position.y - box.size.y * 0.5 + com
	var stump_box := (stump.get_child(1) as CollisionShape3D).shape as BoxShape3D
	_check(_near(bottom, cut, 1.0e-4) and _near(stump_box.size.y, cut, 1.0e-4), "a colisão do tronco é dividida no corte (%.1f m do chão)" % cut)
	_check(Fracture.BRANCH_LARGE_WIND < Village.V_TREE * 0.9 and Fracture.BRANCH_SMALL_WIND < Fracture.BRANCH_LARGE_WIND,
		"galhos saem antes de a árvore cair: pequenos a %.1f, grandes a %.1f, árvore a ~%.0f m/s" % [Fracture.BRANCH_SMALL_WIND, Fracture.BRANCH_LARGE_WIND, Village.V_TREE])

	# árvore solta (fase 5): arrasto de copa porosa e perfilada do HWIND, sem sustentação
	# de placa. Árvore típica do vilarejo: 10 m de altura, copa de 3 m de raio.
	var th := 10.0
	var tr := 3.0
	var t_half := Vector3(tr * 0.8, th * 0.5, tr * 0.8)
	var t_trunk := 0.16 + th * 0.018
	var t_mass := 420.0 * t_trunk * t_trunk * PI * th + 30.0 * tr * tr * tr
	var side := 4.0 * t_half.x * t_half.y
	var cda := Aero.free_tree_cn(t_half) * side
	_check(_near(cda, Aero.TREE_CD * Aero.TREE_STREAMLINE * PI * tr * tr, 1.0e-3),
		"árvore solta: Cd·A de lado = 0,29 × 0,4 × área da copa = %.1f m² (a caixa da fase 1 dava %.1f m²)" % [cda, 0.4 * side])
	var weight := t_mass * SimConfig.GRAVITY
	var pull_ef3 := Aero.q(66.5) * cda / weight
	var pull_ef5 := Aero.q(97.0) * cda / weight
	_check(pull_ef3 < 0.7 and Aero.q(66.5) * 0.4 * side / weight > 1.5,
		"árvore de %.0f kg no pico de um EF3 (66,5 m/s): arrasto de %.0f%% do peso, não vence o atrito de 0,7 e fica onde caiu (antes: %.0f%%, voava)" % [
			t_mass, pull_ef3 * 100.0, Aero.q(66.5) * 0.4 * side / weight * 100.0])
	_check(pull_ef5 > 0.7 and pull_ef5 < 1.5, "no pico de um EF5 (97 m/s) o arrasto passa do atrito (%.0f%% do peso): a árvore é arrastada, não levada pelo ar" % (pull_ef5 * 100.0))
	var fall := Aero.terminal_speed(t_mass, side, Aero.free_tree_cn(t_half))
	_check(fall > 70.0, "a corrente ascendente não sustenta a árvore solta: queda terminal de %.0f m/s" % fall)
	# na hora de se soltar o gerenciador troca os coeficientes da peça
	var loose_body := RigidBody3D.new()
	_world.add_child(loose_body)
	loose_body.global_position = Vector3(120.0, th * 0.4, 0.0)
	var loose_tree := Piece.wrap(loose_body, t_half, t_mass, Piece.Kind.TREE)
	loose_tree.cn = 0.4
	loose_tree.tree = {"snap": false}
	var keeper := DebrisManager.new()
	keeper.probe = FakeProbe.new()
	keeper.model = TornadoModel.new()
	keeper._on_released(loose_tree)
	_check(_near(loose_tree.cn, Aero.free_tree_cn(t_half), 1.0e-6) and loose_tree.lift_k == 0.0 and Piece.new().lift_k == 1.0,
		"ao se soltar, a árvore troca a caixa-placa pela copa porosa (C_n %.3f, sem sustentação no chão nem Magnus); as outras peças não mudam" % loose_tree.cn)
	keeper.queue_free()


func _test_tree_models() -> void:
	# ---- limiares e curva da desfolha ----
	var bare := Fracture.LEAF_BARE_HARDWOOD
	_check(Fracture.leaf_loss(Fracture.BRANCH_SMALL_WIND - 0.1, bare) == 0.0 and Fracture.leaf_loss(Fracture.BRANCH_SMALL_WIND + 2.0, bare) > 0.0,
		"a copa começa a ralar no grau de dano 1 das árvores (%.1f m/s)" % Fracture.BRANCH_SMALL_WIND)
	_check(_near(Fracture.leaf_loss(bare, bare), Fracture.LEAF_LOSS_MAX, 1.0e-6) and _near(Fracture.leaf_loss(Fracture.LEAF_BARE_SOFTWOOD, Fracture.LEAF_BARE_SOFTWOOD), Fracture.LEAF_LOSS_MAX, 1.0e-6),
		"copa quase nua (%.0f%%) no grau de dano 5: %.1f m/s folhosa, %.1f m/s conífera" % [Fracture.LEAF_LOSS_MAX * 100.0, bare, Fracture.LEAF_BARE_SOFTWOOD])
	# ordem estável: o estado só sobe (vento que vai e volta não devolve folha) e os cartões
	# que somem são sempre os de sorteio mais baixo, na mesma ordem
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cards := PackedFloat32Array()
	for i in 300:
		cards.append(rng.randf())
	var state := 0.0
	var gone_before := {}
	var stable := true
	for v in [20.0, 30.0, 35.0, 28.0, 41.0, 33.0, 47.0, 39.0, 55.0, 44.0, 62.0]:
		state = maxf(state, Fracture.leaf_loss(v, bare))
		var gone_now := {}
		var highest_gone := -1.0
		var lowest_kept := 2.0
		for i in cards.size():
			if cards[i] < state:
				gone_now[i] = true
				highest_gone = maxf(highest_gone, cards[i])
			else:
				lowest_kept = minf(lowest_kept, cards[i])
		for i in gone_before:
			if not gone_now.has(i):
				stable = false
		if highest_gone >= lowest_kept:
			stable = false
		gone_before = gone_now
	_check(stable and gone_before.size() > 200, "ordem estável: com o vento indo e voltando o cartão que sumiu não volta e sai sempre o de sorteio mais baixo (%d de 300 no fim)" % gone_before.size())
	# a carga v²·fator cresce com o vento: a árvore calibrada cai no seu v_fail
	var monotone := true
	var last := 0.0
	for k in 90:
		var v := 25.0 + k * 0.5
		var load := v * v * Fracture.crown_factor(Fracture.leaf_loss(v, bare), 0.0)
		if load <= last:
			monotone = false
		last = load
	var expo := log((48.0 * 48.0 * Fracture.crown_factor(Fracture.leaf_loss(48.0, bare), 0.0)) / (30.0 * 30.0 * Fracture.crown_factor(Fracture.leaf_loss(30.0, bare), 0.0))) / log(48.0 / 30.0)
	_check(monotone and expo > 1.0 and expo < 2.0, "a carga da copa que rala ainda cresce com o vento até 70 m/s (expoente %.2f entre 30 e 48 m/s, árvore perfilada: 1 a 1,5)" % expo)
	var winds := Fracture.limb_winds(6, rng)
	var order_ok := winds.size() == 6
	var seen := {}
	for k in winds.size():
		var w: float = winds[k][0]
		seen[int(winds[k][1])] = true
		if w < Fracture.BRANCH_LARGE_WIND or w > Fracture.BRANCH_LARGE_WIND * Fracture.LIMB_SPREAD or (k > 0 and w < float(winds[k - 1][0])):
			order_ok = false
	_check(order_ok and seen.size() == 6, "galhos principais saem um a um entre %.1f (grau de dano 2) e %.1f m/s, cada um uma vez" % [Fracture.BRANCH_LARGE_WIND, Fracture.BRANCH_LARGE_WIND * Fracture.LIMB_SPREAD])
	var drops := 0
	for i in 2000:
		if TreeBuilder.lod1_drops_card(rng.randf()):
			drops += 1
	_check(_near(drops / 2000.0, TreeBuilder.LOD1_CARD_DROP, 0.04), "o LOD 1 deixa de fora %.0f%% dos cartões (sorteio próprio)" % (drops / 20.0))

	# ---- reserva procedural: sem os modelos tudo continua funcionando ----
	TreeBuilder.use_models = false
	TreeBuilder.reset()
	var proc := TreeBuilder.mesh(TreeBuilder.Species.OAK, 0)
	var proc_mats := TreeBuilder.materials(TreeBuilder.Species.OAK, 0)
	_check(not TreeBuilder.has_model(TreeBuilder.Species.OAK, 0) and proc.get_surface_count() == 2 and TreeBuilder.limbs(TreeBuilder.Species.OAK, 0).is_empty()
		and TreeBuilder.card_count(TreeBuilder.Species.OAK, 0) == TreeBuilder.PROCEDURAL_CARDS and proc_mats[0].shader == TreeBuilder.SH_BARK,
		"sem os modelos: malha procedural (%d triângulos), sem galhos que saem, material procedural" % TreeBuilder.triangle_count(proc))
	var t_proc := {"mesh": null}
	var f_proc := Fracture.setup_tree_loss(t_proc, TreeBuilder.Species.OAK, 0, 1000.0, 43.0, rng)
	_check(t_proc.limb_winds.is_empty() and f_proc < 1.0 and f_proc > 0.5, "sem os modelos a copa ainda rala (fator de área %.2f no vento de falha)" % f_proc)
	TreeBuilder.use_models = true
	TreeBuilder.reset()

	# ---- modelos prontos (pulados se os assets não estiverem no projeto) ----
	if not TreeBuilder.has_model(TreeBuilder.Species.OAK, 0):
		print("  (assets/trees ausente: verificações dos modelos puladas)")
		return
	var coherent := true
	var budget := true
	var worst := 0
	var notes := []
	for sp in 4:
		for var_i in TreeBuilder.VARIANTS:
			if not TreeBuilder.has_model(sp, var_i):
				coherent = false
				notes.append("%d/%d sem modelo" % [sp, var_i])
				continue
			var m := TreeBuilder.mesh(sp, var_i)
			var meta := TreeBuilder.meta(sp, var_i)
			var tris := TreeBuilder.triangle_count(m)
			worst = maxi(worst, tris)
			budget = budget and tris <= 3500
			if tris != int(meta.triangles.total):
				coherent = false
				notes.append("%d/%d triângulos %d contra %d" % [sp, var_i, tris, meta.triangles.total])
			var share := 0.0
			for limb: Dictionary in TreeBuilder.limbs(sp, var_i):
				share += float(limb.card_share)
				var lm := TreeBuilder.limb_mesh(sp, var_i, int(limb.id))
				if lm == null or TreeBuilder.triangle_count(lm) != int(limb.triangles):
					coherent = false
					notes.append("%d/%d galho %d" % [sp, var_i, limb.id])
			if share > 1.0 or (m.surface_get_format(1) & Mesh.ARRAY_FORMAT_CUSTOM0) == 0:
				coherent = false
	_check(coherent, ".json coerente com o .glb nas 12 malhas (triângulos, galhos e malha de cada galho)%s" % ("" if notes.is_empty() else ": " + ", ".join(notes)))
	_check(budget, "orçamento: no máximo %d triângulos por árvore no nível principal (alvo ~3 mil)" % worst)
	var oak_axis := TreeBuilder.trunk_at(TreeBuilder.Species.OAK, 0, 1.6)
	var village_r := 0.16 + 10.0 * 0.018
	_check(float(oak_axis.radius) > village_r * 0.6 and float(oak_axis.radius) < village_r * 1.6,
		"tronco do carvalho a 1,6 m: raio %.2f m no modelo, colisão de %.2f m (o carvalho velho é mais grosso)" % [oak_axis.radius, village_r])

	# ---- galho que sai: massa conservada, malha e bits ----
	if _world == null:
		_world = Node3D.new()
		root.add_child(_world)
	var body := RigidBody3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = TreeBuilder.mesh(TreeBuilder.Species.OAK, 0)
	mesh.position = Vector3(0.0, -4.0, 0.0)
	body.add_child(mesh)
	_world.add_child(body)
	body.global_position = Vector3(-80.0, 4.0, 40.0)
	var tree_kg := 2200.0
	var tree := Piece.wrap(body, Vector3(2.4, 5.0, 2.4), tree_kg, Piece.Kind.TREE)
	tree.tree = {"species": TreeBuilder.Species.OAK, "variant": 0, "mesh": mesh}
	var factor := Fracture.setup_tree_loss(tree.tree, TreeBuilder.Species.OAK, 0, tree_kg, 43.0, rng)
	tree.tree.area0 = 28.0
	var limbs: Array = tree.tree.limbs
	var parts_kg := 0.0
	var made := 0
	var bits := 0
	var cards_gone := 0.0
	for limb: Dictionary in limbs:
		var part := Fracture.break_limb(tree, limb, true)
		bits |= 1 << (int(limb.id) - 1)
		cards_gone += float(limb.card_share)
		if part != null:
			made += 1
			parts_kg += part.mass
			if made == 1:
				_check(part.body.get_child_count() == 2 and part.body.global_position.y > 4.0 and part.kind == Piece.Kind.TREE,
					"galho %d: corpo rígido com a malha dele, nascido na copa (%.1f m), %.0f kg" % [limb.id, part.body.global_position.y, part.mass])
	_check(made == limbs.size() and limbs.size() >= 3 and _near(parts_kg + tree.mass, tree_kg, 1.0e-3) and _near(body.mass, tree.mass, 1.0e-3),
		"%d galhos (%.0f kg) + o resto da árvore (%.0f kg) = %.0f kg: massa conservada" % [made, parts_kg, tree.mass, tree_kg])
	_check(int(tree.tree.limbs_gone) == bits and _near(float(mesh.get_instance_shader_parameter(&"limbs_gone")), float(bits), 1.0e-6) and _near(float(tree.tree.card_gone), cards_gone, 1.0e-6),
		"os galhos que saíram somem da malha da árvore (bits %d no uniform de instância) e levam %.0f%% dos cartões" % [bits, cards_gone * 100.0])
	_check(factor < 1.0 and factor > 0.4, "carvalho calibrado com a copa do vento de falha: %.0f%% da área a 43 m/s" % (factor * 100.0))


## Casa mínima: uma parede com janela presa ao chão e uma água de telhado em cima.
func _glass_house(x: float, glass_v: float) -> Structure:
	var s := Structure.new()
	var wall := _piece(Piece.Kind.WALL, Vector3(2.7, 2.8, 0.2), 340.0, Transform3D(Basis.IDENTITY, Vector3(x, 1.4, 0.0)))
	wall.area = 2.7 * 2.8
	wall.v_fail = 60.0
	wall.normal_local = Vector3(0, 0, 1)
	wall.ground_w = 0.5
	wall.glass_v = glass_v
	s.add(wall)
	var roof := _piece(Piece.Kind.ROOF, Vector3(2.7, 0.14, 2.5), 190.0, Transform3D(Basis.IDENTITY, Vector3(x, 2.9, 0.0)))
	roof.area = 2.7 * 2.5
	roof.v_fail = 53.0
	s.add(roof)
	s.bond(0, 1, 0.3)
	s.ref_points.append(Vector3(x, 3.0, 6.0))
	s.finalize()
	return s


func _test_glass() -> void:
	var probe := FakeProbe.new()
	var s := _glass_house(100.0, Village.V_GLASS)
	probe.wind = Vector3(0, 0, 40.0)
	s.evaluate(probe)
	_check(not s.pieces[0].glass_broken and not s.breached, "40 m/s: o vidro aguenta e a casa segue fechada")
	probe.wind = Vector3(0, 0, 45.0)
	var gone := s.evaluate(probe)
	_check(s.pieces[0].glass_broken and s.breached and gone.is_empty() and s.attached_count == 2,
		"45 m/s: o vidro estilhaça (limiar %.0f m/s), a casa conta como aberta e nenhuma peça caiu" % Village.V_GLASS)
	_check(s.shattered.size() == 1 and s.glass_min > 1.0e8, "a janela quebrada é avisada uma vez só (para os cacos)")
	# com a casa aberta o telhado sai com menos vento: 53·raiz(1,18 / 1,55) = 46 m/s
	var closed := _glass_house(120.0, 0.0)
	probe.wind = Vector3(0, 0, 49.0)
	var gone_open := s.evaluate(probe)
	var gone_closed := closed.evaluate(probe)
	_check(gone_open.size() == 1 and gone_open[0].kind == Piece.Kind.ROOF and gone_closed.is_empty(),
		"49 m/s: o telhado da casa de vidro quebrado sai; o da casa fechada (falha a 53) fica")
	_check(Village.V_GLASS < Village.V_ROOF and Village.V_GLASS * 1.1 < Village.V_WALL, "o vidro quebra antes de o telhado e as paredes caírem")


func _test_missile() -> void:
	var nominal := Fracture.nominal_wall_strength()
	_check(_near(Fracture.missile_test_energy() / 1000.0, 6.8, 0.05), "míssil de ensaio: tábua de 6,8 kg a 44,7 m/s = %.1f kJ" % (Fracture.missile_test_energy() / 1000.0))
	_check(_near(Fracture.missile_damage(Fracture.MISSILE_MASS, Fracture.MISSILE_SPEED, nominal), 1.0, 1.0e-6),
		"o míssil de ensaio solta o painel de parede nominal (resistência %.1f kN, trabalho em %.2f m)" % [nominal / 1000.0, Fracture.missile_test_energy() / nominal])
	_check(not Fracture.is_missile(10.0, 9.0) and not Fracture.is_missile(25.0, 1.0) and Fracture.is_missile(25.0, 6.0),
		"só conta detrito rápido (>= %.1f m/s) que perde velocidade de repente (>= %.0f m/s)" % [Fracture.MISSILE_MIN_SPEED, Fracture.MISSILE_MIN_DV])
	var bin := Fracture.missile_damage(13.0, 20.0, nominal)
	_check(bin > 0.2 and bin < 0.6, "lixeira de 13 kg a 20 m/s tira %.0f%% da resistência do painel: enfraquece, não derruba" % (bin * 100.0))
	_check(not Fracture.missile_target(Piece.Kind.TREE) and Fracture.missile_target(Piece.Kind.WALL) and Fracture.missile_target(Piece.Kind.ROOF), "alvos: peças de casa, cerca e galpão; árvore e poste não")

	# duas casas iguais; uma leva um impacto que tira metade da resistência da parede
	var probe := FakeProbe.new()
	var hit_house := _glass_house(140.0, 0.0)
	var twin := _glass_house(160.0, 0.0)
	var gone := hit_house.hit(hit_house.pieces[0], 0.5)
	_check(gone.is_empty() and _near(hit_house.pieces[0].health, 0.5, 1.0e-6) and hit_house.attached_count == 2, "impacto com metade da energia: a peça fica, com 50% da resistência")
	# de frente a carga vai com (v / 60)²: com metade da resistência a parede cai acima de 42 m/s
	probe.wind = Vector3(0, 0, 46.0)
	var weak := hit_house.evaluate(probe)
	var strong := twin.evaluate(probe)
	var wall_fell := false
	for p in weak:
		wall_fell = wall_fell or p.kind == Piece.Kind.WALL
	var twin_wall_fell := false
	for p in strong:
		twin_wall_fell = twin_wall_fell or p.kind == Piece.Kind.WALL
	_check(wall_fell and not twin_wall_fell, "46 m/s: a parede atingida cai (falharia a 60), a gêmea intacta fica")
	var third := _glass_house(180.0, Village.V_GLASS)
	gone = third.hit(third.pieces[0], Fracture.missile_damage(Fracture.MISSILE_MASS, Fracture.MISSILE_SPEED, third.pieces[0].strength))
	_check(gone.size() == 2 and third.done, "impacto com a energia do ensaio: a parede se solta na hora e leva o telhado que ela apoiava")


# ---- qualidade automática (fase 5) ------------------------------------------------------

func _test_auto_quality() -> void:
	var discrete := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var integrated := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	_check(AutoQuality.guess("NVIDIA GeForce RTX 4060 Laptop GPU", discrete) == "high"
		and AutoQuality.guess("NVIDIA GeForce RTX 4090", discrete) == "ultra"
		and AutoQuality.guess("NVIDIA GeForce GTX 1650", discrete) == "medium"
		and AutoQuality.guess("AMD Radeon RX 7800 XT", discrete) == "high",
		"palpite do preset pelo nome: RTX 4060 -> high, RTX 4090 -> ultra, GTX 1650 -> medium, RX 7800 XT -> high")
	_check(AutoQuality.guess("Intel(R) UHD Graphics 630", integrated) == "low"
		and AutoQuality.guess("AMD Radeon(TM) Graphics", integrated) == "low"
		and AutoQuality.guess("llvmpipe (LLVM 15.0.7, 256 bits)", RenderingDevice.DEVICE_TYPE_CPU) == "low"
		and AutoQuality.guess("GPU desconhecida", discrete) == "medium",
		"placa integrada e renderizador em CPU -> low; dedicada desconhecida -> medium")
	# governador: 12 s a 100 fps não mexem em nada; a 40 fps ele desce um degrau por vez
	var steady := AutoQuality.new()
	steady.enabled = true
	var changed := false
	for i in 1200:
		changed = steady.update(0.01, true) or changed
	_check(not changed and steady.level == 0 and steady.notice == "", "governador: a 100 fps a qualidade fica completa")
	var slow := AutoQuality.new()
	slow.enabled = true
	var first_drop := -1.0
	var drops := 0
	var clock := 0.0
	for i in 2400:
		clock += 0.025
		if slow.update(0.025, true):
			drops += 1
			if first_drop < 0.0:
				first_drop = clock
	_check(first_drop >= AutoQuality.WARMUP and first_drop < AutoQuality.WARMUP + AutoQuality.WINDOW + 1.0 and drops == AutoQuality.LEVELS.size() - 1,
		"governador: a 40 fps desce o primeiro degrau aos %.1f s e para no último (%d degraus em 60 s), com aviso para o HUD" % [first_drop, drops])
	var last: Dictionary = AutoQuality.LEVELS[AutoQuality.LEVELS.size() - 1]
	_check(slow.notice.contains("degrau 4") and float(last.scale) < 1.0 and not last.has("grid"), "nenhum degrau mexe na grade do solver")
	var off := AutoQuality.new()
	for i in 800:
		changed = off.update(0.025, true) or changed
	_check(not changed and off.level == 0, "governador desligado (com --q) não age")
	# pós-processamento por preset: low e medium não ganham nada caro; o governador só tira
	var low := SimConfig.post_profile("low")
	var medium := SimConfig.post_profile("medium")
	var before := SimConfig.post_profile("high", "antes")
	var cheap := true
	for p: Dictionary in [low, medium]:
		cheap = cheap and int(p.ssil) == 0 and int(p.sdfgi) == 0 and int(p.ssr) == 0 and float(p.sun_angle) == 0.0 \
			and int(p.ssao_q) <= int(before.ssao_q) and int(p.atlas) <= int(before.atlas) and not str(p.aa).begins_with("msaa")
	_check(cheap, "pós-processamento: low e medium não ligam SSIL, SDFGI, SSR, penumbra nem MSAA e não passam do perfil de antes")
	var over := SimConfig.post_profile("ultra", "antes,ssil=1,aa=taa,sun_angle=0.5")
	_check(int(over.ssil) == 1 and str(over.aa) == "taa" and is_equal_approx(float(over.sun_angle), 0.5) and int(over.ssao_q) == int(before.ssao_q),
		"--post=antes,chave=valor: parte do perfil de antes e troca só as chaves pedidas")
	var never_up := true
	for preset_name: String in AutoQuality.ORDER:
		var base := SimConfig.post_profile(preset_name)
		for level: Dictionary in AutoQuality.LEVELS:
			var p := WorldEnv.limit_post(base, level)
			never_up = never_up and int(p.ssao) <= int(base.ssao) and int(p.ssil) <= int(base.ssil) and int(p.ssao_q) <= int(base.ssao_q) \
				and float(p.shadow_dist) <= float(base.shadow_dist) and int(p.atlas) <= int(base.atlas) and float(p.sun_angle) <= float(base.sun_angle)
	var top_extra := WorldEnv.limit_post(SimConfig.post_profile("ultra"), AutoQuality.LEVELS[1])
	_check(never_up and int(top_extra.ssil) == 0 and float(top_extra.sun_angle) == 0.0 and WorldEnv.limit_post(low, AutoQuality.LEVELS[0]) == low,
		"governador: nenhum degrau liga ou aumenta o que o perfil do preset não tinha; o primeiro degrau tira os extras do ultra")


# ---- atmosfera (fase 4) ---------------------------------------------------------------

func _test_atmosphere() -> void:
	# raio: deslocamento do ponto médio
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var a := Vector3(40.0, 240.0, -30.0)
	var b := Vector3(10.0, 0.0, 20.0)
	var channel := LightningBolt._fractal(rng, a, b, 6, 0.16)
	var length := 0.0
	for i in channel.size() - 1:
		length += channel[i].distance_to(channel[i + 1])
	var straight := a.distance_to(b)
	_check(channel.size() == 65 and channel[0] == a and channel[64] == b, "raio: 6 níveis de ponto médio dão 65 pontos, com as duas pontas no lugar")
	_check(length > straight * 1.05 and length < straight * 2.0, "raio: o canal quebrado mede %.0f m para %.0f m em linha reta (entre 1,05 e 2 vezes)" % [length, straight])

	# chuva: fundo fraco longe do tornado, cheia em volta dele e no furacão
	var rain := Rain.new()
	var model := TornadoModel.new()
	model.apply_ef(3)
	model.center = Vector3.ZERO
	model.intensity = 1.0
	var far := rain.rate_at(Vector3(900.0, 0.0, 0.0), model)
	var near := rain.rate_at(Vector3(20.0, 0.0, 0.0), model)
	_check(_near(far, Rain.TORNADO_BASE, 0.01) and near > 0.95, "chuva do tornado: %.2f longe do funil, %.2f junto dele" % [far, near])
	model.apply_hurricane(1)
	var cat1 := rain.rate_at(Vector3(900.0, 0.0, 0.0), model)
	_check(_near(cat1, 1.0, 0.01) and rain.hail_level(model) == 0.0, "furacão de categoria 1: chuva cheia em todo lugar (%.2f) e sem granizo" % cat1)
	rain.rain_gain = 0.0
	_check(rain.rate_at(Vector3.ZERO, model) == 0.0, "ganho de chuva em zero desliga a chuva")

	# cabos: a constante do shader (tan θ = U² / 408) sai do arrasto e do peso do fio
	var drag_per_u2 := 0.5 * SimConfig.RHO_AIR * 1.0 * 0.012        # ½·ρ·C_d·d (N/m por (m/s)²)
	var weight := 0.3 * SimConfig.GRAVITY                            # m·g (N/m)
	_check(_near(weight / drag_per_u2, 408.0, 2.0), "cabo: peso / arrasto por U² = %.0f (o shader usa 408); a 20 m/s o fio desvia %.0f°" % [
		weight / drag_per_u2, rad_to_deg(atan(400.0 / 408.0))])
	var lines := PowerLines.new()
	var arrays := lines._mesh.surface_get_arrays(0)
	var vertex_count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	_check(vertex_count == PowerLines.OFFSETS.size() * (PowerLines.SEGMENTS + 1) * 2, "cabo: uma malha de %d vértices serve a todos os vãos (4 fios)" % vertex_count)
	lines.free()

	# som: o trovão atrasa pela distância e peça pesada soa mais grave
	_check(_near(510.0 / SoundManager.SOUND_SPEED, 1.5, 1.0e-6), "trovão de um raio a 510 m chega 1,5 s depois do clarão")
	_check(SoundManager._mass_pitch(1500.0) < SoundManager._mass_pitch(80.0) and SoundManager._mass_pitch(80.0) < SoundManager._mass_pitch(5.0),
		"tom dos impactos: carro %.2f, painel %.2f, tábua %.2f" % [SoundManager._mass_pitch(1500.0), SoundManager._mass_pitch(80.0), SoundManager._mass_pitch(5.0)])


# ---- câmera de voo livre ------------------------------------------------------------

## Avança a câmera `seconds` a `rate` quadros por segundo.
func _fly(cam: FreeCamera, seconds: float, rate: float) -> void:
	var frames := roundi(seconds * rate)
	for i in frames:
		cam.update(1.0 / rate, 0.0)


func _test_camera() -> void:
	# limites: chão, teto e raio do cenário
	var low := FreeCamera.clamp_position(Vector3(10.0, -5.0, 3.0))
	var high := FreeCamera.clamp_position(Vector3(0.0, 9000.0, 0.0))
	var far := FreeCamera.clamp_position(Vector3(3000.0, 50.0, -4000.0))
	_check(_near(low.y, FreeCamera.MIN_HEIGHT, 1.0e-5) and low.x == 10.0 and _near(high.y, FreeCamera.MAX_HEIGHT, 1.0e-3) and _near(Vector2(far.x, far.z).length(), FreeCamera.MAX_RADIUS, 0.01),
		"limites da câmera: chão a %.1f m, teto a %.0f m, raio de %.0f m (e mais nada: sem distância mínima)" % [low.y, high.y, Vector2(far.x, far.z).length()])

	# inércia igual em qualquer taxa de quadros
	var slow := FreeCamera.new()
	var fast := FreeCamera.new()
	for cam: FreeCamera in [slow, fast]:
		cam.place(Vector3(0.0, 50.0, 0.0), Vector3(0.0, 50.0, -100.0))
		cam.sim_move = Vector3(0.0, 0.0, 1.0)
	_fly(slow, 2.0, 30.0)
	_fly(fast, 2.0, 240.0)
	_check(slow.pos.distance_to(fast.pos) < 0.01 and _near(slow.velocity.length(), slow.speed, 0.01),
		"voo com inércia: 2 s para a frente dão %.2f m a 30 fps e %.2f m a 240 fps; velocidade final %.1f m/s (base %.0f)" % [
			-slow.pos.z, -fast.pos.z, slow.velocity.length(), slow.speed])
	var at_release := slow.pos
	slow.sim_move = Vector3.ZERO
	_fly(slow, 3.0, 30.0)
	_check(_near(slow.pos.distance_to(at_release), slow.speed / slow.brake_rate, 0.05) and slow.velocity == Vector3.ZERO,
		"soltar a tecla: a câmera desliza %.1f m e para (velocidade / taxa de freio = %.1f m)" % [slow.pos.distance_to(at_release), slow.speed / slow.brake_rate])
	fast.sim_boost = true
	_fly(fast, 2.0, 240.0)
	_check(_near(fast.velocity.length(), fast.speed * fast.boost, 0.1), "Shift: %.0f m/s (×%.0f)" % [fast.velocity.length(), fast.boost])
	slow.free()
	fast.free()

	# olhar: pitch limitado, sem roll
	var cam := FreeCamera.new()
	cam.place(Vector3(0.0, 20.0, 0.0), Vector3(50.0, 20.0, 0.0))
	cam.turn(Vector2(0.4, -30.0))
	cam.update(0.016, 0.0)
	_check(_near(cam.pitch, FreeCamera.MAX_PITCH, 1.0e-6) and absf(cam.basis.x.y) < 1.0e-6 and (-cam.basis.z).distance_to(FreeCamera.forward_of(cam.yaw, cam.pitch)) < 1.0e-5,
		"olhar: o pitch para em %.0f° e o horizonte fica nivelado (sem roll)" % rad_to_deg(cam.pitch))

	# atravessar o tornado: nada segura a câmera no eixo
	cam.place(Vector3(-80.0, 15.0, 0.0), Vector3(0.0, 15.0, 0.0))
	cam.sim_move = Vector3(0.0, 0.0, 1.0)
	var closest := 1.0e9
	for i in 480:
		cam.update(1.0 / 60.0, 0.0)
		closest = minf(closest, Vector2(cam.pos.x, cam.pos.z).length())
	_check(cam.pos.x > 80.0 and closest < 0.5, "voando reto, a câmera atravessa o eixo do tornado (passou a %.2f m dele) e sai do outro lado (x = %.0f m)" % [closest, cam.pos.x])

	# chão: descer não passa do piso e não acumula velocidade contra ele
	cam.place(Vector3(0.0, 6.0, 0.0), Vector3(0.0, 6.0, -10.0))
	cam.sim_move = Vector3(0.0, -1.0, 0.0)
	_fly(cam, 3.0, 60.0)
	_check(_near(cam.pos.y, FreeCamera.MIN_HEIGHT, 1.0e-5) and cam.velocity.y == 0.0, "descendo, a câmera para a %.1f m do chão" % cam.pos.y)
	cam.sim_move = Vector3.ZERO

	# ida suave para dentro do núcleo de um tornado que anda, e carona depois
	var center := Vector3(-40.0, 0.0, 5.0)
	var drift := Vector3(11.0, 0.0, 0.0)
	cam.place(Vector3(150.0, 26.0, 165.0), Vector3(0.0, 42.0, 0.0))
	cam.anchor = center
	cam.carry = true
	cam.update(1.0 / 60.0, 0.0)
	cam.fly_to(center + Vector3(0.0, 15.0, 0.0), center + Vector3(0.0, 300.0, 0.0), 2.2, true)
	var biggest_step := 0.0
	for i in 150:
		var before := cam.pos
		center += drift / 60.0
		cam.anchor = center
		cam.update(1.0 / 60.0, 0.0)
		biggest_step = maxf(biggest_step, cam.pos.distance_to(before))
	_check(cam.pos.distance_to(center + Vector3(0.0, 15.0, 0.0)) < 0.01 and _near(cam.pitch, FreeCamera.MAX_PITCH, 1.0e-4) and not cam.is_flying_to(),
		"tecla N: em 2,2 s a câmera está no eixo do tornado (que andou %.0f m), a 15 m do chão, olhando para cima" % (drift.length() * 2.5))
	_check(biggest_step < 4.0, "a ida é contínua: o maior passo num quadro foi %.2f m" % biggest_step)
	for i in 120:
		center += drift / 60.0
		cam.anchor = center
		cam.update(1.0 / 60.0, 0.0)
	_check(cam.pos.distance_to(center + Vector3(0.0, 15.0, 0.0)) < 0.01, "carona (F): 2 s depois a câmera continua no eixo, levada pelo tornado")
	# o tornado sai de cena e nasce outro a 400 m: a câmera vai voando, não pula
	var before_jump := cam.pos
	center += Vector3(300.0, 0.0, 260.0)
	cam.anchor = center
	cam.update(1.0 / 60.0, 0.0)
	var first_step := cam.pos.distance_to(before_jump)
	for i in 200:
		cam.anchor = center
		cam.update(1.0 / 60.0, 0.0)
	_check(first_step < 2.0 and cam.pos.distance_to(center + Vector3(0.0, 15.0, 0.0)) < 0.01,
		"tornado novo a %.0f m: primeiro quadro anda %.2f m e em 3 s a câmera chegou lá" % [Vector3(300.0, 0.0, 260.0).length(), first_step])
	cam.carry = false

	# câmera automática: mexer larga a órbita sem pulo
	cam.cinema_center = Vector3.ZERO
	cam.set_cinematic(true, true)
	for i in 30:
		cam.update(1.0 / 60.0, i / 60.0)
	var in_orbit := cam.pos
	cam.sim_move = Vector3(1.0, 0.0, 0.0)
	cam.update(1.0 / 60.0, 0.5)
	_check(not cam.cinematic and cam.pos.distance_to(in_orbit) < 0.2, "mexer na câmera automática larga a órbita sem pulo (andou %.3f m no quadro)" % cam.pos.distance_to(in_orbit))
	cam.sim_move = Vector3.ZERO

	# órbita manual: o ponto olhado fica no lugar
	cam.place(Vector3(60.0, 40.0, 60.0), Vector3(0.0, 0.0, 0.0))
	var pivot := cam.target
	cam.orbit(Vector2(0.7, 0.2))
	cam.update(0.0, 0.0)
	_check(cam.target.distance_to(pivot) < 0.01 and _near(cam.pos.distance_to(pivot), Vector3(60.0, 40.0, 60.0).length(), 0.01),
		"órbita: a câmera gira em volta do ponto olhado, que não sai do lugar")
	cam.free()

	# dentro do funil o volume é desenhado mais ralo (ajuda de visualização)
	var model := TornadoModel.new()
	model.apply_ef(3)
	model.center = Vector3.ZERO
	model.intensity = 1.0
	var funnel := model.funnel_radius(15.0)
	_check(funnel > 2.0 and _near(WindVolumeEffect.interior_gain(Vector3(0.0, 15.0, 0.0), model, SimConfig.CLOUD_BASE, 0.3), 0.3, 1.0e-6)
		and WindVolumeEffect.interior_gain(Vector3(funnel * 2.0 + 10.0, 15.0, 0.0), model, SimConfig.CLOUD_BASE, 0.3) == 1.0,
		"densidade do volume: 30%% com a câmera no eixo (funil de %.0f m de raio a 15 m), 100%% fora dele" % funnel)


# ---- chuva em espaço de tela ----------------------------------------------------------

func _test_rain_streaks() -> void:
	_check(_near(Rain.slant_degrees(Vector3.ZERO), 0.0, 1.0e-6) and _near(Rain.slant_degrees(Vector3(Rain.W_RAIN, 0.0, 0.0)), 45.0, 1.0e-3),
		"chuva: a prumo sem vento, a 45° com vento igual à queda (%.0f m/s)" % Rain.W_RAIN)
	var model := TornadoModel.new()
	model.apply_hurricane(5)
	model.intensity = 1.0
	var hurricane := Rain.slant_degrees(model.wind_at(Vector3(0.0, 10.0, 0.0)))
	_check(hurricane > 80.0, "furacão de categoria 5: risco a %.0f° da vertical (quase horizontal)" % hurricane)
	# câmera voando: a chuva vem de frente
	var ahead := Rain.drop_velocity(Vector3.ZERO, Vector3(0.0, 0.0, -60.0)).normalized()
	_check(ahead.z > 0.98, "câmera a 60 m/s no ar parado: a gota vem de frente (%.0f%% do movimento ao longo do voo)" % (ahead.z * 100.0))

	model.apply_ef(3)
	model.center = Vector3.ZERO
	model.intensity = 1.0
	var inside := Rain.visibility_at(Vector3(0.0, 15.0, 0.0), model, SimConfig.CLOUD_BASE)
	var outside := Rain.visibility_at(Vector3(120.0, 15.0, 0.0), model, SimConfig.CLOUD_BASE)
	var above := Rain.visibility_at(Vector3(400.0, SimConfig.CLOUD_BASE + 20.0, 0.0), model, SimConfig.CLOUD_BASE)
	_check(inside == 0.0 and outside == 1.0 and above == 0.0, "a chuva não é desenhada dentro do funil condensado nem acima da base da nuvem")

	# o bloco que vai para a GPU: eixo unitário na direção da gota, base ortonormal
	var rain := Rain.new()
	var cam := Camera3D.new()
	_world.add_child(cam)
	cam.global_position = Vector3(150.0, 5.0, 0.0)
	var wind := Vector3(20.0, 0.0, 0.0)
	for i in 240:
		rain.update(1.0 / 60.0, 1.0 / 60.0, 1.0, model, cam, wind, SimConfig.CLOUD_BASE, 0.0)
	var g := rain.gpu
	var axis := Vector3(g[0], g[1], g[2])
	var e1 := Vector3(g[4], g[5], g[6])
	var e2 := Vector3(g[8], g[9], g[10])
	var want := Rain.drop_velocity(wind, Vector3.ZERO).normalized()
	_check(g.size() == 20 and axis.distance_to(want) < 0.01 and absf(axis.dot(e1)) < 1.0e-4 and e2.distance_to(axis.cross(e1)) < 1.0e-4 and _near(e1.length(), 1.0, 1.0e-4),
		"chuva na GPU: 5 vec4, eixo dos riscos = vento de 20 m/s + queda (a %.0f° da vertical), base ortonormal" % Rain.slant_degrees(wind))
	_check(_near(g[7], rain.rate_at(cam.global_position, model), 1.0e-5) and g[15] >= Rain.STREAK_MIN and g[15] <= Rain.STREAK_MAX,
		"quantidade de chuva na câmera %.2f e risco de %.2f m (exposição de 1/30 s)" % [g[7], g[15]])
	var phase := g[3]
	rain.update(0.0, 1.0 / 60.0, 0.0, model, cam, wind, SimConfig.CLOUD_BASE, 0.0)
	_check(rain.gpu[3] == phase, "em pausa a chuva para no ar (a fase não anda)")
	cam.free()


# ---- detritos leves: atlas de sprites e categorias ------------------------------------------

## Lê uma tabela `const <tipo> NOME[n] = <tipo>[](...)` de um shader como lista de números.
func _shader_table(path: String, table: String) -> PackedFloat64Array:
	var text := FileAccess.get_file_as_string(path)
	var out := PackedFloat64Array()
	var at := text.find(table + "[")
	if at < 0:
		return out
	var open := text.find("](", at)
	var close := text.find(");", open)
	var body := text.substr(open + 2, close - open - 2).replace("vec4(", "").replace(")", "")
	for tok in body.split(",", false):
		var t := tok.strip_edges()
		if not t.is_empty():
			out.append(t.to_float())
	return out


func _test_debris_sprites() -> void:
	var cells: Array = DebrisSprites.CELLS
	_check(cells.size() == DebrisSprites.COLS * DebrisSprites.ROWS, "atlas 8 × 4: %d células na tabela" % cells.size())
	_check(DebrisSprites.POOL.size() == DebrisSprites.CAT_COUNT, "uma lista de células por categoria (%d)" % DebrisSprites.POOL.size())
	var ok := true
	for pool: Array in DebrisSprites.POOL:
		ok = ok and pool.size() == DebrisSprites.POOL_SIZE
		for c: int in pool:
			ok = ok and c >= 0 and c < cells.size()
	_check(ok, "cada categoria sorteia entre 8 células válidas")
	# código da categoria no alpha da cor do evento e da célula no da partícula: ida e volta
	var round_trip := true
	for cat in DebrisSprites.CAT_COUNT:
		round_trip = round_trip and DebrisSprites.decode(DebrisSprites.code(cat)) == cat
	for cell in cells.size():
		for leafy in [false, true]:
			var a := DebrisSprites.cell_code(cell, leafy)
			round_trip = round_trip and DebrisSprites.cell_of(a) == cell and (a >= 0.5) == leafy and a <= 1.0
	_check(round_trip, "categoria e célula sobrevivem ao alpha da cor (ida e volta)")
	# tamanhos plausíveis por família (m): folha 5-12 cm, lasca 10-60, telha 20-35, papel/isolante 10-40
	var families := {"folha_": [0.05, 0.12], "lasca": [0.1, 0.6], "farpas": [0.1, 0.6], "tabua": [0.1, 0.6],
		"telha_aba": [0.2, 0.35], "telha_tira": [0.2, 0.35], "papel": [0.1, 0.4], "isolante": [0.1, 0.4]}
	var sizes := true
	for row: Array in cells:
		for prefix: String in families:
			if str(row[0]).begins_with(prefix):
				var r: Array = families[prefix]
				sizes = sizes and float(row[2]) >= float(r[0]) - 1e-6 and float(row[3]) <= float(r[1]) + 1e-6 and float(row[2]) < float(row[3])
	_check(sizes, "tamanhos por família dentro do pedido (folha 5-12 cm, lasca 10-60, telha 20-35, papel 10-40)")
	var leaves_ok := true
	for c: int in DebrisSprites.POOL[DebrisSprites.Cat.LEAF]:
		leaves_ok = leaves_ok and str(cells[c][0]).begins_with("folha")
	for c: int in DebrisSprites.POOL[DebrisSprites.Cat.GLASS]:
		leaves_ok = leaves_ok and str(cells[c][0]).begins_with("caco")
	for c: int in DebrisSprites.POOL[DebrisSprites.Cat.ROOF]:
		leaves_ok = leaves_ok and (str(cells[c][0]).begins_with("telha") or str(cells[c][0]).contains("tabua"))
	_check(leaves_ok, "folha só sorteia folha, vidro só caco, telhado telha (e um pouco do deck)")
	var kinds := true
	for kind in Piece.Kind.values():
		var cat := DebrisSprites.category_for_kind(kind)
		kinds = kinds and cat >= 0 and cat < DebrisSprites.CAT_COUNT
	_check(kinds and DebrisSprites.category_for_kind(Piece.Kind.ROOF) == DebrisSprites.Cat.ROOF
		and DebrisSprites.category_for_kind(Piece.Kind.TREE) == DebrisSprites.Cat.LEAF, "todo tipo de peça tem categoria (telhado -> telha, árvore -> folha)")
	# espelhos: tabelas dos shaders iguais às do GDScript
	var shape := _shader_table("res://shaders/particles/debris.gdshader", "CELL_SHAPE")
	var same := shape.size() == cells.size() * 4
	for i in cells.size():
		if not same:
			break
		same = _near(shape[i * 4], float(cells[i][1]), 1e-4) and _near(shape[i * 4 + 1], float(cells[i][2]), 1e-4) and _near(shape[i * 4 + 2], float(cells[i][3]), 1e-4)
	_check(same, "CELL_SHAPE de debris.gdshader = proporção e tamanhos de DebrisSprites.CELLS")
	var pool_s := _shader_table("res://shaders/particles/debris.gdshader", "POOL")
	var pool_same := pool_s.size() == DebrisSprites.CAT_COUNT * DebrisSprites.POOL_SIZE
	for cat in DebrisSprites.CAT_COUNT:
		for k in DebrisSprites.POOL_SIZE:
			if pool_same:
				pool_same = int(pool_s[cat * 8 + k]) == int(DebrisSprites.POOL[cat][k])
	_check(pool_same, "POOL de debris.gdshader = DebrisSprites.POOL")
	var look := _shader_table("res://shaders/spatial/debris_draw.gdshader", "CELL_LOOK")
	var look_same := look.size() == cells.size()
	for i in cells.size():
		if look_same:
			look_same = int(look[i]) == int(cells[i][4]) * 8 + int(cells[i][5])
	_check(look_same, "CELL_LOOK de debris_draw.gdshader = tinta e efeitos de DebrisSprites.CELLS")
	# o gerador do atlas tem a mesma lista de células (nome, proporção, tinta)
	var gen := FileAccess.get_file_as_string("res://tools/gen_debris_atlas.py")
	var gen_same := not gen.is_empty()
	for row: Array in cells:
		if gen_same:
			gen_same = gen.contains("(\"%s\", %.2f, %d)" % [row[0], float(row[1]), int(row[4])])
	_check(gen_same, "tools/gen_debris_atlas.py tem as mesmas células (nome, proporção, tinta)")
	var atlas: Texture2D = load(BurstParticles.ATLAS)
	_check(atlas != null and atlas.get_width() == 1024 and atlas.get_height() == 512, "atlas importado: %s" % ("%dx%d" % [atlas.get_width(), atlas.get_height()] if atlas != null else "falta"))

