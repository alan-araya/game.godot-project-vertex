class_name ObstacleMap
extends RefCounted
## Mapa de obstáculos do vento: uma altura (m) por coluna da grade do solver.
## Cada estrutura registra as caixas que ainda estão de pé; quando uma peça se solta
## o mapa é refeito e enviado para a GPU no próximo passo (o vento passa a atravessar
## a casa sem telhado, por exemplo).

var size: Vector2i
var heights := PackedFloat32Array()
var dirty := true

## caixas alinhadas ao mundo: id -> [AABB]
var _boxes: Dictionary = {}
var _cell := 1.0


func _init(grid_xz: Vector2i) -> void:
	size = grid_xz
	_cell = SimConfig.BOX_SIZE.x / float(size.x)
	heights.resize(size.x * size.y)
	heights.fill(0.0)


## Registra (ou troca) as caixas sólidas de um dono. Lista vazia remove.
func set_boxes(id: int, boxes: Array[AABB]) -> void:
	if boxes.is_empty():
		if _boxes.erase(id):
			dirty = true
		return
	_boxes[id] = boxes
	dirty = true


## Refaz o mapa se algo mudou. Devolve true quando há um mapa novo para enviar.
func rebuild() -> bool:
	if not dirty:
		return false
	dirty = false
	heights.fill(0.0)
	var origin := Vector2(SimConfig.BOX_MIN.x, SimConfig.BOX_MIN.z)
	for id: int in _boxes:
		for box: AABB in _boxes[id]:
			# só entra a coluna cujo centro está dentro da caixa, e só o que tem pelo
			# menos meia célula de espessura (cerca fina não bloqueia o vento na grade)
			if box.size.x < _cell * 0.5 or box.size.z < _cell * 0.5:
				continue
			var x0 := maxi(0, ceili((box.position.x - origin.x) / _cell - 0.5))
			var x1 := mini(size.x - 1, floori((box.end.x - origin.x) / _cell - 0.5))
			var z0 := maxi(0, ceili((box.position.z - origin.y) / _cell - 0.5))
			var z1 := mini(size.y - 1, floori((box.end.z - origin.y) / _cell - 0.5))
			var top := box.end.y
			for z in range(z0, z1 + 1):
				var row := z * size.x
				for x in range(x0, x1 + 1):
					if top > heights[row + x]:
						heights[row + x] = top
	return true
