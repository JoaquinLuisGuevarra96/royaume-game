extends Node2D

signal visited_inn
signal visited_tavern
signal visited_market

const SPEED := 80.0
const CELL_SIZE := 64
const GRID_W := 24
const GRID_H := 16
const MARGIN := 64.0

# 8 directions (N, NE, E, SE, S, SW, W, NW).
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
# Performance pass (T-033): cache the unit direction and grid method support.
var unit_direction := Vector2.RIGHT
var _grid_checked := false
var _has_inn_at := false
var _has_tavern_at := false
var _has_market_at := false
var grid: Node = null
var time_sys: Node = null
var _visited := false
var tex: Texture2D = null

func _ready() -> void:
	if ResourceLoader.exists("res://assets/sprites/passerby.png"):
		tex = load("res://assets/sprites/passerby.png")

func _draw() -> void:
	if tex != null:
		draw_texture_rect(tex, Rect2(-16, -16, 32, 32), false)
	else:
		draw_rect(Rect2(-8, -8, 16, 16), Color(0.2, 0.4, 0.8))

func set_direction(dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		return
	var best_idx := 2
	var best_dot := -2.0
	var ndir := dir.normalized()
	for i in range(DIRECTIONS_8.size()):
		var d: Vector2 = DIRECTIONS_8[i].normalized()
		var dotv: float = ndir.dot(d)
		if dotv > best_dot:
			best_dot = dotv
			best_idx = i
			direction = DIRECTIONS_8[best_idx].normalized()
		unit_direction = direction

func set_direction_8(index: int) -> void:
	if index < 0 or index >= DIRECTIONS_8.size():
		return
	direction = DIRECTIONS_8[index].normalized()
	unit_direction = direction

func get_direction_index() -> int:
	for i in range(DIRECTIONS_8.size()):
		if direction.is_equal_approx(DIRECTIONS_8[i].normalized()):
			return i
	return -1

func _process(delta: float) -> void:
	if time_sys != null and time_sys.paused:
		return
	position += unit_direction * SPEED * delta
	if grid != null:
		if not _grid_checked:
			_grid_checked = true
			_has_inn_at = grid.has_method("is_inn_at")
			_has_tavern_at = grid.has_method("is_tavern_at")
			_has_market_at = grid.has_method("is_market_at")
		var cell := Vector2i(int(floor(position.x / CELL_SIZE)), int(floor(position.y / CELL_SIZE)))
		if _has_inn_at and grid.is_inn_at(cell):
			if not _visited:
				_visited = true
				visited_inn.emit()
			queue_free()
			return
		if _has_tavern_at and grid.is_tavern_at(cell):
			if not _visited:
				_visited = true
				visited_tavern.emit()
			queue_free()
			return
		if _has_market_at and grid.is_market_at(cell):
			if not _visited:
				_visited = true
				visited_market.emit()
			queue_free()
			return
	# Despawn when out of grid bounds (supports all 8 directions).
	if position.x < -MARGIN or position.x > GRID_W * CELL_SIZE + MARGIN or position.y < -MARGIN or position.y > GRID_H * CELL_SIZE + MARGIN:
		queue_free()