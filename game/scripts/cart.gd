extends Node3D

# T-087: a cart that carries goods along the roads. No sprite yet: a small
# colored box, like the fallback look for buildings without art.

const CART_SIZE := Vector3(18.0, 10.0, 14.0)
const GOOD_COLORS := {
	"grain": Color(0.85, 0.75, 0.2),
	"ale": Color(0.6, 0.4, 0.15),
	"food": Color(0.7, 0.5, 0.3),
	"ore": Color(0.5, 0.5, 0.55),
	"tools": Color(0.45, 0.45, 0.5),
}
const DEFAULT_COLOR := Color(0.75, 0.6, 0.35)

var _mesh: MeshInstance3D

func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = CART_SIZE
	_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = DEFAULT_COLOR
	_mesh.material_override = mat
	_mesh.position = Vector3(0.0, CART_SIZE.y * 0.5, 0.0)
	add_child(_mesh)

func set_good(good: String) -> void:
	if _mesh == null:
		return
	var mat := _mesh.material_override as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_color = GOOD_COLORS.get(good, DEFAULT_COLOR)
