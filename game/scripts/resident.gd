extends Node2D

const SPEED := 60.0
const CELL_SIZE := 64
const GRID_W := 24
const GRID_H := 16
const MARGIN := 64.0

const DIRECTIONS_8 := [
	Vector2(0, -1),
	Vector2(1, -1),
	Vector2(1, 0),
	Vector2(1, 1),
	Vector2(0, 1),
	Vector2(-1, 1),
	Vector2(-1, 0),
	Vector2(-1, -1),
]

var direction := Vector2.RIGHT
var unit_direction := Vector2.RIGHT
var time_sys: Node = null
var grid: Node = null
var tex: Texture2D = null

func _ready() -> void:
	if ResourceLoader.exists("res://assets/sprites/passerby.png"):
		tex = load("res://assets/sprites/passerby.png")

func _draw() -> void:
	if tex != null:
		draw_texture_rect(tex, Rect2(-16, -16, 32, 32), false)
	else:
		draw_rect(Rect2(-8, -8, 16, 16), Color(0.3, 0.7, 0.3))

func set_direction_8(index: int) -> void:
	if index < 0 or index >= DIRECTIONS_8.size():
		return
	direction = DIRECTIONS_8[index].normalized()
	unit_direction = direction

func _process(delta: float) -> void:
	# Keep the sprite upright under a rotated view.
	var _cam = get_viewport().get_camera_2d()
	if _cam != null and rotation != _cam.rotation:
		rotation = _cam.rotation
	if time_sys != null and time_sys.paused:
		return
	# T-049: game speed scales walking, not only the clock.
	var sim_delta: float = delta * (float(time_sys.speed) if time_sys != null else 1.0)
	position += unit_direction * SPEED * sim_delta
	if position.x < -MARGIN or position.x > GRID_W * CELL_SIZE + MARGIN or position.y < -MARGIN or position.y > GRID_H * CELL_SIZE + MARGIN:
		queue_free()