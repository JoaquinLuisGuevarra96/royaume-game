extends Node3D

const SPEED := 60.0
const CELL_SIZE := 64.0
const GRID_W := 24
const GRID_H := 16
const MARGIN := 64.0

const DIRECTIONS_8 := [
	Vector3(0, 0, -1),
	Vector3(1, 0, -1),
	Vector3(1, 0, 0),
	Vector3(1, 0, 1),
	Vector3(0, 0, 1),
	Vector3(-1, 0, 1),
	Vector3(-1, 0, 0),
	Vector3(-1, 0, -1),
]

var direction := Vector3.RIGHT
var unit_direction := Vector3.RIGHT
# T-053: link the moving person to their resident record (name, origin, home, job).
var resident_id := -1
var time_sys: Node = null
var grid: Node = null
var tex: Texture2D = null
var _sprite: Sprite3D = null

func _ready() -> void:
	if ResourceLoader.exists("res://assets/sprites/passerby.png"):
		tex = load("res://assets/sprites/passerby.png")
	_sprite = Sprite3D.new()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.texture = tex
	if tex != null:
		var tw := float(tex.get_width())
		if tw > 0.0:
			_sprite.pixel_size = 32.0 / tw
			# Lift the sprite so the feet touch the ground (node origin), not the centre.
			_sprite.position = Vector3(0.0, float(tex.get_height()) * _sprite.pixel_size * 0.5, 0.0)
	add_child(_sprite)

func set_direction_8(index: int) -> void:
	if index < 0 or index >= DIRECTIONS_8.size():
		return
	direction = DIRECTIONS_8[index].normalized()
	unit_direction = direction

func _process(delta: float) -> void:
	if time_sys != null and time_sys.paused:
		return
	var sim_delta: float = delta * (float(time_sys.speed) if time_sys != null else 1.0)
	position += unit_direction * SPEED * sim_delta
	if position.x < -MARGIN or position.x > GRID_W * CELL_SIZE + MARGIN or position.z < -MARGIN or position.z > GRID_H * CELL_SIZE + MARGIN:
		queue_free()