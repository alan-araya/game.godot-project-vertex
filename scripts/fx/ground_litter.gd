class_name GroundLitter
extends RefCounted
## Rastro de sujeira no chão: um mapa 2D de 64 × 64 (4 m por texel) sobre a caixa da simulação
## que guarda o maior vento junto ao chão que já passou por cada lugar, convertido em "quanto
## de sujeira ficou" (0..1). `ground.gdshader` lê o mapa (uniform global `ground_litter`) e
## suja a grama e o asfalto: terra arrastada, grama arrancada, cisco claro.
##
## A fonte é a sonda (WindProbe, a 2 m do chão): 4 linhas do mapa por frame (256 leituras,
## ~0,3 ms), o mapa inteiro a cada 16 frames, enviado à GPU de uma vez. Só sobe: o que o
## tornado sujou fica sujo. Aparência, não física: nada lê o mapa de volta.

const SIZE := 64
const ROWS_PER_FRAME := 4
## vento (m/s, a 2 m) em que a sujeira começa e em que o chão fica todo sujo. Estimativa: o
## começo fica um pouco acima do vento em que a telha começa a sair (DebrisManager.SHED_WIND,
## 28 m/s); o cheio, no meio do EF2 (60 m/s), quando as casas já perderam o telhado.
const V_START := 32.0
const V_FULL := 60.0

var texture: ImageTexture
var _image: Image
var _data := PackedByteArray()
var _row := 0


func _init() -> void:
	_data.resize(SIZE * SIZE)
	_data.fill(0)
	_image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_L8, _data)
	texture = ImageTexture.create_from_image(_image)


func clear() -> void:
	_data.fill(0)
	_image.set_data(SIZE, SIZE, false, Image.FORMAT_L8, _data)
	texture.update(_image)


## Chamado por frame. Sem leitura da sonda ainda, espera (o modelo custaria 5× mais).
func update(probe: WindProbe) -> void:
	if probe == null or not probe.has_data():
		return
	var cell := SimConfig.BOX_SIZE.x / SIZE
	for r in ROWS_PER_FRAME:
		var z := SimConfig.BOX_MIN.z + (_row + 0.5) * cell
		var base := _row * SIZE
		for i in SIZE:
			var w := probe.wind_at(Vector3(SimConfig.BOX_MIN.x + (i + 0.5) * cell, 2.0, z))
			var speed := Vector2(w.x, w.z).length()
			var dirt := clampf((speed - V_START) / (V_FULL - V_START), 0.0, 1.0)
			var v := int(dirt * 255.0)
			if v > _data[base + i]:
				_data[base + i] = v
		_row = (_row + 1) % SIZE
		if _row == 0:
			_image.set_data(SIZE, SIZE, false, Image.FORMAT_L8, _data)
			texture.update(_image)
