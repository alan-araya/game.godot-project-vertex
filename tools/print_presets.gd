extends SceneTree
## Imprime a tabela dos presets EF (para a documentação):
##   godot --headless --path . --script tools/print_presets.gd

func _initialize() -> void:
	print("classe | pico (m/s) | vmax do vórtice | influxo | raio | translação | déficit central (hPa) | funil no chão (m) | funil a 100 m (m)")
	for level in 6:
		var m := TornadoModel.new()
		m.apply_ef(level)
		m.center = Vector3.ZERO
		print("%s | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f | %.0f | %.0f" % [
			TornadoModel.EF_PRESETS[level].name, m.peak_ground_wind(), m.vmax, m.radial_max(), m.core_radius,
			m.translation.length(), m.pressure_deficit(Vector3.ZERO) / 100.0, m.funnel_radius(0.0), m.funnel_radius(100.0)])
	quit(0)
