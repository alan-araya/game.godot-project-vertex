class_name WindProbe
extends RefCounted
## O vento da GPU visto pela CPU. A cada poucos frames a textura `probe` do WindSim
## (64×32×64, RGBA16F: xyz velocidade, w déficit de pressão em kPa) é lida de volta
## sem travar o frame (texture_get_data_async) e fica disponível para sample().
##
## É daqui que saem as forças aerodinâmicas dos corpos rígidos: o que empurra uma
## casa é o mesmo campo que o raymarch desenha, com obstáculos e turbulência.
## Enquanto a primeira leitura não chega (ou sem GPU), responde o modelo analítico.

var sim: WindSim
var model: TornadoModel
var size := SimConfig.PROBE_SIZE
## leituras recebidas (0 = ainda no modelo analítico)
var readbacks := 0
## idade da última leitura, em passos de simulação
var latency_frames := 0

var _data := PackedByteArray()
var _pending := false
var _requested_frame := 0
var _inv_cell: Vector3
var _stride_y := 0
var _stride_z := 0


func _init(p_sim: WindSim, p_model: TornadoModel) -> void:
	sim = p_sim
	model = p_model
	_inv_cell = Vector3(size) / SimConfig.BOX_SIZE
	_stride_y = size.x * 8
	_stride_z = size.x * size.y * 8


## Pede uma leitura (thread de render). Uma por vez: se a anterior não voltou, espera.
func request_gpu() -> void:
	if _pending or sim == null or not sim.ready:
		return
	_pending = true
	_requested_frame = sim.frame
	var err := sim.kit.rd.texture_get_data_async(sim.probe_tex, 0, _on_data)
	if err != OK:
		_pending = false


func _on_data(bytes: PackedByteArray) -> void:
	_pending = false
	if bytes.size() == size.x * size.y * size.z * 8:
		_data = bytes
		readbacks += 1
		if sim != null:
			latency_frames = sim.frame - _requested_frame


func has_data() -> bool:
	return not _data.is_empty()


## Vento (m/s) num ponto do mundo. Trilinear dentro da caixa; fora dela, o modelo.
func wind_at(p: Vector3) -> Vector3:
	if _data.is_empty():
		return model.wind_at(p)
	var g := (p - SimConfig.BOX_MIN) * _inv_cell - Vector3(0.5, 0.5, 0.5)
	if g.x < 0.0 or g.z < 0.0 or g.x > size.x - 1.0 or g.z > size.z - 1.0 or g.y > size.y - 1.0:
		return model.wind_at(p)
	g.y = maxf(g.y, 0.0)
	var x0 := mini(int(g.x), size.x - 2)
	var y0 := mini(int(g.y), size.y - 2)
	var z0 := mini(int(g.z), size.z - 2)
	var fx := g.x - x0
	var fy := g.y - y0
	var fz := g.z - z0
	var o := z0 * _stride_z + y0 * _stride_y + x0 * 8
	var c00 := _texel(o).lerp(_texel(o + 8), fx)
	var c10 := _texel(o + _stride_y).lerp(_texel(o + _stride_y + 8), fx)
	var c01 := _texel(o + _stride_z).lerp(_texel(o + _stride_z + 8), fx)
	var c11 := _texel(o + _stride_z + _stride_y).lerp(_texel(o + _stride_z + _stride_y + 8), fx)
	var v := c00.lerp(c10, fy).lerp(c01.lerp(c11, fy), fz)
	# a célula de baixo da sonda é a média de 0 a 4 m: junto ao chão vale a camada limite
	var first := SimConfig.BOX_SIZE.y / size.y * 0.5
	if p.y < first:
		v *= model.boundary_layer(maxf(p.y, 0.0)) / maxf(model.boundary_layer(first), 0.05)
	return v


func _texel(o: int) -> Vector3:
	return Vector3(_data.decode_half(o), _data.decode_half(o + 2), _data.decode_half(o + 4))


## Déficit de pressão (Pa). Vem do modelo: a pressão do núcleo é analítica e não
## precisa da grade (ver docs/FISICA.md).
func pressure_deficit(p: Vector3) -> float:
	return model.pressure_deficit(p)
