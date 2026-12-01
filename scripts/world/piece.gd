class_name Piece
extends RefCounted
## Uma peça do cenário: um corpo rígido que começa presa (congelada) e vira detrito
## quando a carga do vento passa da resistência das suas ligações.
##
## Para a aerodinâmica toda peça é uma caixa (meias-dimensões `half`, no espaço local
## do corpo), mesmo que a malha seja outra coisa (árvore, carro).

enum Kind { WALL, ROOF, GABLE, CHIMNEY, INNER, TREE, FENCE, POLE, CAR, PROP, SHED }

const LAYER_GROUND := 1
const LAYER_ATTACHED := 2
const LAYER_DEBRIS := 4

var body: RigidBody3D
var kind: Kind = Kind.PROP
var half := Vector3.ONE * 0.5
var mass := 10.0
var attached := false
## normal de fora (paredes) ou de cima (telhado), no espaço local do corpo
var normal_local := Vector3.UP
## área carregada pelo vento enquanto presa (m²)
var area := 1.0
## coeficiente de força normal da face (placa plana ~1,2; copa de árvore porosa ~0,35)
var cn := 1.2
## vento de falha nominal (m/s), com tudo em volta ainda no lugar
var v_fail := 50.0
## resistência (N) com todas as ligações inteiras
var strength := 0.0
## ligações: índices dos vizinhos na estrutura e o peso de cada uma
var bonds := PackedInt32Array()
var bond_w := PackedFloat32Array()
var ground_w := 0.0
var total_w := 0.0
var remaining_w := 0.0
var structure: Structure
var index := -1
var color := Color(0.6, 0.5, 0.4)
## segundos desde que se soltou
var free_time := 0.0
## maior vento que a peça sentiu (m/s), para o registro de dano
var peak_wind := 0.0
## fase própria das rajadas de pequena escala que a peça sente
var phase := randf() * 1000.0


## Corpo rígido em forma de caixa com malha de cubo (compartilhada) na escala certa.
static func make_box(parent: Node3D, xform: Transform3D, size: Vector3, p_mass: float, material: Material, p_kind: Kind, cube: Mesh) -> Piece:
	var piece := Piece.new()
	piece.kind = p_kind
	piece.half = size * 0.5
	piece.mass = p_mass
	var body := RigidBody3D.new()
	body.mass = p_mass
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.scale = size
	mesh.material_override = material
	body.add_child(mesh)
	parent.add_child(body)
	body.global_transform = xform
	piece.body = body
	piece._configure()
	return piece


## Peça em volta de um corpo já montado (árvore, carro): `p_half` é a caixa aerodinâmica.
static func wrap(body: RigidBody3D, p_half: Vector3, p_mass: float, p_kind: Kind) -> Piece:
	var piece := Piece.new()
	piece.kind = p_kind
	piece.half = p_half
	piece.mass = p_mass
	body.mass = p_mass
	piece.body = body
	piece._configure()
	return piece


func _configure() -> void:
	body.can_sleep = true
	body.continuous_cd = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	body.angular_damp = 0.05
	var material := PhysicsMaterial.new()
	material.friction = 0.7
	material.bounce = 0.1
	body.physics_material_override = material
	set_free_layers()


func set_free_layers() -> void:
	body.collision_layer = LAYER_DEBRIS
	body.collision_mask = LAYER_GROUND | LAYER_ATTACHED | LAYER_DEBRIS


## Prende a peça: corpo congelado como estático, fora da simulação de física.
func attach() -> void:
	attached = true
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.collision_layer = LAYER_ATTACHED
	body.collision_mask = 0


func release() -> void:
	attached = false
	body.freeze = false
	set_free_layers()
	body.sleeping = false


func position() -> Vector3:
	return body.global_position
