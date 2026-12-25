extends Node3D

const CELL_SIZE := 64.0
const GRID_W := 24
const GRID_H := 16
const SPRITE_LIFT := 8.0
const ROAD_ROW := 8
const ROAD_REACH_ROWS := 4
const PASSERBY_BUSINESSES := ["inn", "tavern", "market"]

var tex_inn: Texture2D
var tex_tavern: Texture2D
var tex_market: Texture2D
var tex_housing: Texture2D
var tex_farm: Texture2D
var tex_road: Texture2D
var tex_counting_house: Texture2D
var tex_courthouse: Texture2D
var tex_grass: Texture2D
var tex_town_hall: Texture2D
var tex_brewery: Texture2D

var placed: Dictionary = {}  # Vector2i -> Color
var buildings: Dictionary = {}  # Vector2i -> String
# Cached building counts by type; updated on every place, remove and load.
var building_counts: Dictionary = {}
var buildings_version: int = 0
var _unreachable_cache: Array = []
var _unreachable_dirty: bool = true

var _ground: MeshInstance3D
var _placed_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D
var _building_nodes: Dictionary = {}  # Vector2i -> Node3D
# T-077: placement hologram preview.
var hologram: Node3D = null
var _hologram_sprite: Sprite3D = null

func _ready() -> void:
	_load_textures()
	_build_ground()

func _load_textures() -> void:
	var pairs := {
		"inn": "res://assets/sprites/inn.png",
		"tavern": "res://assets/sprites/tavern.png",
		"market": "res://assets/sprites/market.png",
		"housing": "res://assets/sprites/housing.png",
		"farm": "res://assets/sprites/farm.png",
		"road": "res://assets/sprites/road.png",
		"counting_house": "res://assets/sprites/counting_house.png",
		"courthouse": "res://assets/sprites/courthouse.png",
		"grass": "res://assets/sprites/grass.png",
		"town_hall": "res://assets/sprites/town_hall.png",
		"brewery": "res://assets/sprites/brewery.png",
	}
	for k in pairs:
		var p: String = pairs[k]
		if ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			match k:
				"inn": tex_inn = t
				"tavern": tex_tavern = t
				"market": tex_market = t
				"housing": tex_housing = t
				"farm": tex_farm = t
				"road": tex_road = t
				"counting_house": tex_counting_house = t
				"courthouse": tex_courthouse = t
				"grass": tex_grass = t
				"town_hall": tex_town_hall = t
				"brewery": tex_brewery = t

func _build_ground() -> void:
	_ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(GRID_W * CELL_SIZE, GRID_H * CELL_SIZE)
	_ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tex_grass != null:
		mat.albedo_texture = tex_grass
		mat.uv1_scale = Vector3(GRID_W, GRID_H, 1)
	else:
		mat.albedo_color = Color(0.42, 0.62, 0.32)
	_ground.material_override = mat
	_ground.position = Vector3(GRID_W * CELL_SIZE * 0.5, 0.0, GRID_H * CELL_SIZE * 0.5)
	add_child(_ground)
	# road strip
	_add_road_strip(ROAD_ROW)

func _add_road_strip(row: int) -> void:
	for x in range(GRID_W):
		_place_flat_tile(Vector2i(x, row), Color(0.62, 0.52, 0.38), tex_road)

func _place_flat_tile(cell: Vector2i, color: Color, tex: Texture2D = null) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(CELL_SIZE, CELL_SIZE)
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tex != null:
		mat.albedo_texture = tex
	else:
		mat.albedo_color = color
	mi.material_override = mat
	mi.position = Vector3(cell.x * CELL_SIZE + CELL_SIZE * 0.5, 0.01, cell.y * CELL_SIZE + CELL_SIZE * 0.5)
	mi.rotation_degrees = Vector3(-90, 0, 0)
	add_child(mi)
	_placed_nodes[cell] = mi

func place_tile(cell: Vector2i, color: Color = Color(0.6, 0.4, 0.2)) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	placed[cell] = color
	_unreachable_dirty = true
	if not _placed_nodes.has(cell):
		_place_flat_tile(cell, color, tex_road)
	return true

func remove_tile(cell: Vector2i) -> void:
	if placed.erase(cell):
		_unreachable_dirty = true
		if _placed_nodes.has(cell):
			var n = _placed_nodes[cell]
			if is_instance_valid(n):
				n.queue_free()
			_placed_nodes.erase(cell)

func place_building(cell: Vector2i, btype: String = "inn") -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	if placed.has(cell) or buildings.has(cell):
		return false
	buildings[cell] = btype
	building_counts[btype] = int(building_counts.get(btype, 0)) + 1
	buildings_version += 1
	_unreachable_dirty = true
	place_building_node(cell, btype)
	# T-076: notify main so per-building inn state can be initialized.
	var m = get_parent()
	if m != null and m.has_method("on_building_placed"):
		m.on_building_placed(cell, btype)
	return true

func remove_building(cell: Vector2i) -> void:
	if buildings.has(cell):
		var removed_type: String = str(buildings[cell])
		buildings.erase(cell)
		building_counts[removed_type] = maxi(int(building_counts.get(removed_type, 0)) - 1, 0)
		buildings_version += 1
		_unreachable_dirty = true
		if _building_nodes.has(cell):
			var n = _building_nodes[cell]
			if is_instance_valid(n):
				n.queue_free()
			_building_nodes.erase(cell)
		# T-076: notify main so per-building inn state can be cleaned up.
		var m = get_parent()
		if m != null and m.has_method("on_building_removed"):
			m.on_building_removed(cell)

func _tex_for(btype: String) -> Texture2D:
	match btype:
		"inn": return tex_inn
		"tavern": return tex_tavern
		"market": return tex_market
		"housing": return tex_housing
		"farm": return tex_farm
		"counting_house": return tex_counting_house
		"courthouse": return tex_courthouse
		"town_hall": return tex_town_hall
		"brewery": return tex_brewery
	return null

func _color_for(btype: String) -> Color:
	match btype:
		"inn": return Color(0.2, 0.4, 0.7)
		"tavern": return Color(0.5, 0.2, 0.6)
		"market": return Color(0.8, 0.7, 0.2)
		"housing": return Color(0.7, 0.4, 0.2)
		"farm": return Color(0.3, 0.6, 0.2)
		"counting_house": return Color(0.6, 0.5, 0.2)
		"courthouse": return Color(0.45, 0.35, 0.55)
		"town_hall": return Color(0.7, 0.6, 0.3)
		"brewery": return Color(0.55, 0.35, 0.15)
	return Color(0.2, 0.4, 0.7)

func get_buildings() -> Dictionary:
	return buildings.duplicate()

func is_inn_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "inn"
func is_tavern_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "tavern"
func is_market_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "market"
func is_housing_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "housing"
func is_farm_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "farm"
func is_courthouse_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "courthouse"
func is_town_hall_at(cell: Vector2i) -> bool:
	return buildings.has(cell) and str(buildings[cell]) == "town_hall"

func screen_to_cell(screen_pos: Vector2) -> Vector2i:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2i(-1, -1)
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := -from.y / dir.y
	var hit := from + dir * t
	return Vector2i(int(floor(hit.x / CELL_SIZE)), int(floor(hit.z / CELL_SIZE)))

func get_road_row() -> int:
	return ROAD_ROW

func is_road_cell(cell: Vector2i) -> bool:
	return cell.y == ROAD_ROW and cell.x >= 0 and cell.x < GRID_W

func get_reach_problem(cell: Vector2i) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return "outside the map"
	var dist: int = absi(cell.y - ROAD_ROW)
	if dist == 0:
		return ""
	if dist > ROAD_REACH_ROWS:
		return "too far from the road"
	var step := 1 if cell.y > ROAD_ROW else -1
	var y: int = ROAD_ROW + step
	while y != cell.y:
		var c := Vector2i(cell.x, y)
		if buildings.has(c) or placed.has(c):
			return "path blocked"
		y += step
	return ""

func find_nearest_building(btype: String, from_cell: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_cost := -1
	for cell in buildings:
		if str(buildings[cell]) != btype:
			continue
		if get_reach_problem(cell) != "":
			continue
		var cost: int = absi(cell.x - from_cell.x) + absi(cell.y - ROAD_ROW)
		if best_cost < 0 or cost < best_cost or (cost == best_cost and (cell.x < best.x or (cell.x == best.x and cell.y < best.y))):
			best_cost = cost
			best = cell
	return best

func get_unreachable_businesses() -> Array:
	if _unreachable_dirty:
		var out: Array = []
		for cell in buildings:
			var bt: String = str(buildings[cell])
			if not PASSERBY_BUSINESSES.has(bt):
				continue
			var problem: String = get_reach_problem(cell)
			if problem != "":
				out.append({"x": cell.x, "y": cell.y, "type": bt, "problem": problem})
		_unreachable_cache = out
		_unreachable_dirty = false
	return _unreachable_cache

func get_placed() -> Dictionary:
	return placed.duplicate()

# T-094: skip entries with a wrong type or an out-of-bounds cell, and clamp
# the color. T-092: free placed tile nodes that are not in the new save.
func load_placed_from_array(arr: Array) -> void:
	var old_cells: Array = placed.keys()
	placed.clear()
	_unreachable_dirty = true
	for e in arr:
		if not (e is Dictionary):
			continue
		var ex = e.get("x", -1)
		var ey = e.get("y", -1)
		if not (ex is int or ex is float) or not (ey is int or ey is float):
			continue
		var cell := Vector2i(int(ex), int(ey))
		if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
			continue
		var er = e.get("r", 0.6)
		var eg = e.get("g", 0.4)
		var eb = e.get("b", 0.2)
		var cr: float = clampf(float(er) if (er is int or er is float) else 0.6, 0.0, 1.0)
		var cg: float = clampf(float(eg) if (eg is int or eg is float) else 0.4, 0.0, 1.0)
		var cb: float = clampf(float(eb) if (eb is int or eb is float) else 0.2, 0.0, 1.0)
		placed[cell] = Color(cr, cg, cb)
		if not _placed_nodes.has(cell):
			_place_flat_tile(cell, placed[cell], tex_road)
	for old in old_cells:
		if placed.has(old):
			continue
		if _placed_nodes.has(old):
			var n = _placed_nodes[old]
			if is_instance_valid(n):
				n.queue_free()
			_placed_nodes.erase(old)

func get_buildings_array() -> Array:
	var arr: Array = []
	for cell in buildings:
		arr.append({"x": cell.x, "y": cell.y, "type": str(buildings[cell])})
	return arr

const VALID_BUILDINGS := ["inn", "tavern", "market", "housing", "farm", "counting_house", "courthouse", "town_hall", "brewery"]

# T-094: skip entries with a wrong type, an out-of-bounds cell, or an unknown
# building type.
func load_buildings_from_array(arr: Array) -> void:
	buildings.clear()
	building_counts.clear()
	buildings_version += 1
	_unreachable_dirty = true
	# free existing building nodes
	for k in _building_nodes.keys():
		var n = _building_nodes[k]
		if is_instance_valid(n):
			n.queue_free()
	_building_nodes.clear()
	for e in arr:
		if not (e is Dictionary):
			continue
		var ex = e.get("x", -1)
		var ey = e.get("y", -1)
		if not (ex is int or ex is float) or not (ey is int or ey is float):
			continue
		var cell := Vector2i(int(ex), int(ey))
		if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
			continue
		var bt = e.get("type", "inn")
		if not (bt is String) or not VALID_BUILDINGS.has(bt):
			continue
		buildings[cell] = bt
		building_counts[bt] = int(building_counts.get(bt, 0)) + 1
		# create node
		place_building_node(cell, buildings[cell])

func get_building_count(btype: String) -> int:
	return int(building_counts.get(btype, 0))

func place_building_node(cell: Vector2i, btype: String) -> void:
	# helper used by load to create visuals without re-checking placement
	var root := Node3D.new()
	root.position = Vector3(cell.x * CELL_SIZE + CELL_SIZE * 0.5, 0.0, cell.y * CELL_SIZE + CELL_SIZE * 0.5)
	var sh := MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(CELL_SIZE - 16.0, 10.0)
	sh.mesh = sq
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.0, 0.0, 0.0, 0.25)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh.material_override = smat
	sh.position = Vector3(0.0, 0.02, CELL_SIZE * 0.5 - 5.0)
	sh.rotation_degrees = Vector3(-90, 0, 0)
	root.add_child(sh)
	var sp := Sprite3D.new()
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var tex: Texture2D = _tex_for(btype)
	if tex != null:
		sp.texture = tex
		var tw := float(tex.get_width())
		if tw > 0.0:
			sp.pixel_size = CELL_SIZE / tw
	else:
		var qm := QuadMesh.new()
		qm.size = Vector2(CELL_SIZE, CELL_SIZE)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = _color_for(btype)
		mi.material_override = m
		mi.position = Vector3(0.0, CELL_SIZE * 0.5, 0.0)
		root.add_child(mi)
	sp.position = Vector3(0.0, CELL_SIZE * 0.5, 0.0)
	root.add_child(sp)
	add_child(root)
	_building_nodes[cell] = root

# T-077: placement hologram preview.
func show_hologram(btype: String, cell: Vector2i, valid: bool) -> void:
	if hologram == null:
		hologram = Node3D.new()
		hologram.name = "Hologram"
		_hologram_sprite = Sprite3D.new()
		_hologram_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hologram_sprite.shaded = false
		_hologram_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		var tex: Texture2D = _tex_for(btype)
		if tex != null:
			_hologram_sprite.texture = tex
			var tw := float(tex.get_width())
			if tw > 0.0:
				_hologram_sprite.pixel_size = CELL_SIZE / tw
		_hologram_sprite.position = Vector3(0.0, CELL_SIZE * 0.5, 0.0)
		hologram.add_child(_hologram_sprite)
		add_child(hologram)
	# update texture if type changed
	var tex2: Texture2D = _tex_for(btype)
	if tex2 != null and _hologram_sprite.texture != tex2:
		_hologram_sprite.texture = tex2
		var tw2 := float(tex2.get_width())
		if tw2 > 0.0:
			_hologram_sprite.pixel_size = CELL_SIZE / tw2
	hologram.position = Vector3(cell.x * CELL_SIZE + CELL_SIZE * 0.5, 0.0, cell.y * CELL_SIZE + CELL_SIZE * 0.5)
	if valid:
		_hologram_sprite.modulate = Color(0.2, 1.0, 0.2, 0.6)
	else:
		_hologram_sprite.modulate = Color(1.0, 0.2, 0.2, 0.6)
	hologram.visible = true

func hide_hologram() -> void:
	if hologram != null:
		hologram.visible = false