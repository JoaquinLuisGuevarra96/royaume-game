extends Node3D

signal visited_inn(cell: Vector2i)
signal visited_tavern(cell: Vector2i)
signal visited_market(cell: Vector2i)

const SPEED := 80.0
const CELL_SIZE := 64.0
const GRID_W := 24
const GRID_H := 16
const MARGIN := 64.0
const ROAD_ROW := 8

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
var _grid_checked := false
var _has_inn_at := false
var _has_tavern_at := false
var _has_market_at := false
var grid: Node = null
var time_sys: Node = null
var _visited := false
var _manual_move := false
var wanted_type := "inn"
# T-053: visitor name, shown on hover.
var person_name := "Stranger"
var target_cell := Vector2i(-1, -1)
var _target_resolved := false
var tex: Texture2D = null
var _sprite: Sprite3D = null

func _ready() -> void:
	if ResourceLoader.exists("res://assets/sprites/passerby.png"):
		tex = load("res://assets/sprites/passerby.png")
	_sprite = Sprite3D.new()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.texture = tex
	if tex != null:
		var tw := float(tex.get_width())
		if tw > 0.0:
			_sprite.pixel_size = 32.0 / tw
			# Lift the sprite so the feet touch the ground (node origin), not the centre.
			_sprite.position = Vector3(0.0, float(tex.get_height()) * _sprite.pixel_size * 0.5, 0.0)
	add_child(_sprite)

func set_direction(dir: Vector3) -> void:
	if dir == Vector3.ZERO:
		return
	var best_idx := 2
	var best_dot := -2.0
	var ndir := dir.normalized()
	for i in range(DIRECTIONS_8.size()):
		var d: Vector3 = DIRECTIONS_8[i].normalized()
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

func _cell_at(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / CELL_SIZE)), int(floor(pos.z / CELL_SIZE)))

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
	if position.x < -MARGIN or position.x > GRID_W * CELL_SIZE + MARGIN or position.z < -MARGIN or position.z > GRID_H * CELL_SIZE + MARGIN:
		queue_free()

func _process_path(delta: float) -> void:
	_cache_grid_methods()
	if not _target_resolved:
		_resolve_target()
	if target_cell != Vector2i(-1, -1) and not _wanted_building_at(target_cell):
		_resolve_target()
	if _visit_if_wanted(_cell_at(position)):
		return
	var road_z := float(ROAD_ROW * CELL_SIZE) + CELL_SIZE * 0.5
	var step := SPEED * delta
	if step <= 0.0:
		return
	if target_cell == Vector2i(-1, -1):
		if absf(position.z - road_z) > 0.5:
			position.z = move_toward(position.z, road_z, step)
		else:
			position.x += step
		return
	var target_x := float(target_cell.x * CELL_SIZE) + CELL_SIZE * 0.5
	var target_z := float(target_cell.y * CELL_SIZE) + CELL_SIZE * 0.5
	if absf(position.x - target_x) > 0.5:
		if absf(position.z - road_z) > 0.5:
			position.z = move_toward(position.z, road_z, step)
		else:
			position.x = move_toward(position.x, target_x, step)
	else:
		position.z = move_toward(position.z, target_z, step)

func _process(delta: float) -> void:
	if time_sys != null and time_sys.paused:
		return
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
	_check_bounds()