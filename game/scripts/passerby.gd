extends Node2D

signal visited_inn(cell: Vector2i)
signal visited_tavern(cell: Vector2i)
signal visited_market(cell: Vector2i)

const SPEED := 80.0
const CELL_SIZE := 64
const GRID_W := 24
const GRID_H := 16
const MARGIN := 64.0
# T-057: the main road is row 8. Passerbys walk along it and then to a building.
const ROAD_ROW := 8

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
# Manual direction movement (set_direction) keeps the 8-direction behavior (T-021).
var _manual_move := false
# T-057: each passerby wants one building type and walks to the nearest
# reachable building of that type.
var wanted_type := "inn"
var target_cell := Vector2i(-1, -1)
var _target_resolved := false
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
	_manual_move = true

func set_direction_8(index: int) -> void:
	if index < 0 or index >= DIRECTIONS_8.size():
		return
	direction = DIRECTIONS_8[index].normalized()
	unit_direction = direction
	_manual_move = true

func get_direction_index() -> int:
	for i in range(DIRECTIONS_8.size()):
		if direction.is_equal_approx(DIRECTIONS_8[i].normalized()):
			return i
	return -1

func _cache_grid_methods() -> void:
	if _grid_checked:
		return
	_grid_checked = true
	_has_inn_at = grid.has_method("is_inn_at")
	_has_tavern_at = grid.has_method("is_tavern_at")
	_has_market_at = grid.has_method("is_market_at")

func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / CELL_SIZE)), int(floor(pos.y / CELL_SIZE)))

func _wanted_building_at(cell: Vector2i) -> bool:
	if grid == null:
		return false
	match wanted_type:
		"inn":
			return _has_inn_at and grid.is_inn_at(cell)
		"tavern":
			return _has_tavern_at and grid.is_tavern_at(cell)
		"market":
			return _has_market_at and grid.is_market_at(cell)
	return false

func _resolve_target() -> void:
	_target_resolved = true
	target_cell = Vector2i(-1, -1)
	if grid == null or not grid.has_method("find_nearest_building"):
		return
	var from_cell := Vector2i(int(floor(position.x / CELL_SIZE)), ROAD_ROW)
	target_cell = grid.find_nearest_building(wanted_type, from_cell)

func _visit_if_wanted(cell: Vector2i) -> bool:
	if not _wanted_building_at(cell):
		return false
	if not _visited:
		_visited = true
		match wanted_type:
			"inn":
				visited_inn.emit(cell)
			"tavern":
				visited_tavern.emit(cell)
			"market":
				visited_market.emit(cell)
	queue_free()
	return true

func _check_bounds() -> void:
	if position.x < -MARGIN or position.x > GRID_W * CELL_SIZE + MARGIN or position.y < -MARGIN or position.y > GRID_H * CELL_SIZE + MARGIN:
		queue_free()

func _process_path(delta: float) -> void:
	_cache_grid_methods()
	if not _target_resolved:
		_resolve_target()
	if target_cell != Vector2i(-1, -1) and not _wanted_building_at(target_cell):
		_resolve_target()
	if _visit_if_wanted(_cell_at(position)):
		return
	var road_y := float(ROAD_ROW * CELL_SIZE)
	var step := SPEED * delta
	if step <= 0.0:
		return
	if target_cell == Vector2i(-1, -1):
		# No matching building: keep moving east along the road to the other end.
		position.x += step
		return
	var target_x := float(target_cell.x * CELL_SIZE) + CELL_SIZE * 0.5
	var target_y := float(target_cell.y * CELL_SIZE) + CELL_SIZE * 0.5
	if absf(position.x - target_x) > 0.5:
		if absf(position.y - road_y) > 0.5:
			position.y = move_toward(position.y, road_y, step)
		else:
			position.x = move_toward(position.x, target_x, step)
	else:
		position.y = move_toward(position.y, target_y, step)

func _process(delta: float) -> void:
	# Keep the sprite upright under a rotated view.
	var _cam = get_viewport().get_camera_2d()
	if _cam != null and rotation != _cam.rotation:
		rotation = _cam.rotation
	if time_sys != null and time_sys.paused:
		return
	# T-049: game speed scales walking, not only the clock.
	var sim_delta: float = delta * (float(time_sys.speed) if time_sys != null else 1.0)
	if grid != null and not _manual_move:
		_process_path(sim_delta)
		_check_bounds()
		return
	position += unit_direction * SPEED * sim_delta
	if grid != null:
		_cache_grid_methods()
		if _visit_if_wanted(_cell_at(position)):
			return
	# Despawn when out of grid bounds (supports all 8 directions).
	_check_bounds()
