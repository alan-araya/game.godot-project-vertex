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
