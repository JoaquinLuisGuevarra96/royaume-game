extends Node2D

const CELL_SIZE := 64
const GRID_W := 24
const GRID_H := 16
const SPRITE_LIFT := 8.0
# T-057: main road on row 8; passerbys reach businesses within 4 rows of it.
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

func _ready() -> void:
	if ResourceLoader.exists("res://assets/sprites/inn.png"):
		tex_inn = load("res://assets/sprites/inn.png")
	if ResourceLoader.exists("res://assets/sprites/tavern.png"):
		tex_tavern = load("res://assets/sprites/tavern.png")
	if ResourceLoader.exists("res://assets/sprites/market.png"):
		tex_market = load("res://assets/sprites/market.png")
	if ResourceLoader.exists("res://assets/sprites/housing.png"):
		tex_housing = load("res://assets/sprites/housing.png")
	if ResourceLoader.exists("res://assets/sprites/farm.png"):
		tex_farm = load("res://assets/sprites/farm.png")
	if ResourceLoader.exists("res://assets/sprites/road.png"):
		tex_road = load("res://assets/sprites/road.png")
	if ResourceLoader.exists("res://assets/sprites/counting_house.png"):
		tex_counting_house = load("res://assets/sprites/counting_house.png")
	if ResourceLoader.exists("res://assets/sprites/courthouse.png"):
		tex_courthouse = load("res://assets/sprites/courthouse.png")
	if ResourceLoader.exists("res://assets/sprites/grass.png"):
		tex_grass = load("res://assets/sprites/grass.png")

var placed: Dictionary = {}  # Vector2i -> Color
var buildings: Dictionary = {}  # Vector2i -> String (building type)
var zones: Dictionary = {}  # Vector2i -> String (zone type)

func _draw() -> void:
	if tex_grass != null:
		draw_texture_rect(tex_grass, Rect2(0, 0, GRID_W * CELL_SIZE, GRID_H * CELL_SIZE), true)
	else:
		draw_rect(Rect2(0, 0, GRID_W * CELL_SIZE, GRID_H * CELL_SIZE), Color(0.42, 0.62, 0.32))
	# T-057: draw the main road as terrain under the buildings. It is not in
	# placed, so building placement on row 8 stays allowed.
	for x in range(GRID_W):
		var road_rect := Rect2(x * CELL_SIZE, ROAD_ROW * CELL_SIZE, CELL_SIZE, CELL_SIZE)
		if tex_road != null:
			draw_texture_rect(tex_road, road_rect, false)
		else:
			draw_rect(road_rect, Color(0.62, 0.52, 0.38))
	for x in range(GRID_W + 1):
		draw_line(Vector2(x * CELL_SIZE, 0), Vector2(x * CELL_SIZE, GRID_H * CELL_SIZE), Color(0.25, 0.25, 0.25), 1.0)
	for y in range(GRID_H + 1):
		draw_line(Vector2(0, y * CELL_SIZE), Vector2(GRID_W * CELL_SIZE, y * CELL_SIZE), Color(0.25, 0.25, 0.25), 1.0)
	for cell in zones:
		var z: String = str(zones[cell])
		var zc: Color = Color(0.5, 0.5, 0.5, 0.35)
		if z == "residential":
			zc = Color(0.2, 0.4, 0.9, 0.35)
		elif z == "commercial":
			zc = Color(0.2, 0.8, 0.3, 0.35)
		elif z == "farming":
			zc = Color(0.8, 0.6, 0.2, 0.35)
		draw_rect(Rect2(cell.x * CELL_SIZE, cell.y * CELL_SIZE, CELL_SIZE, CELL_SIZE), zc)
	for cell in placed:
		var r := Rect2(cell.x * CELL_SIZE, cell.y * CELL_SIZE, CELL_SIZE, CELL_SIZE)
		if tex_road != null:
			draw_texture_rect(tex_road, r, false)
		else:
			var c: Color = placed[cell]
			draw_rect(r, c)
	for cell in buildings:
		var btype: String = buildings[cell]
		# 2.5D presentation: small shadow and sprite lift.
		var shadow := Rect2(cell.x * CELL_SIZE + 8.0, cell.y * CELL_SIZE + CELL_SIZE - 10.0, CELL_SIZE - 16.0, 10.0)
		draw_rect(shadow, Color(0.0, 0.0, 0.0, 0.25))
		var r := Rect2(cell.x * CELL_SIZE, cell.y * CELL_SIZE - SPRITE_LIFT, CELL_SIZE, CELL_SIZE)
		var tex: Texture2D = null
		match btype:
			"inn":
				tex = tex_inn
			"tavern":
				tex = tex_tavern
			"market":
				tex = tex_market
			"housing":
				tex = tex_housing
			"farm":
				tex = tex_farm
			"counting_house":
				tex = tex_counting_house
			"courthouse":
				tex = tex_courthouse
		if tex != null:
			draw_texture_rect(tex, r, false)
		else:
			var bc: Color = Color(0.2, 0.4, 0.7)
			match btype:
				"inn":
					bc = Color(0.2, 0.4, 0.7)
				"tavern":
					bc = Color(0.5, 0.2, 0.6)
				"market":
					bc = Color(0.8, 0.7, 0.2)
				"housing":
					bc = Color(0.7, 0.4, 0.2)
				"farm":
					bc = Color(0.3, 0.6, 0.2)
				"counting_house":
					bc = Color(0.6, 0.5, 0.2)
				"courthouse":
					bc = Color(0.45, 0.35, 0.55)
				"town_hall":
					bc = Color(0.7, 0.6, 0.3)
				"brewery":
					bc = Color(0.55, 0.35, 0.15)
			draw_rect(r, bc)

func place_tile(cell: Vector2i, color: Color = Color(0.6, 0.4, 0.2)) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	placed[cell] = color
	queue_redraw()
	return true

func remove_tile(cell: Vector2i) -> void:
	if placed.erase(cell):
		queue_redraw()

func place_building(cell: Vector2i, btype: String = "inn") -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	if placed.has(cell) or buildings.has(cell):
		return false
	buildings[cell] = btype
	queue_redraw()
	return true

func get_buildings() -> Dictionary:
	return buildings.duplicate()

func set_zone(cell: Vector2i, zone: String) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= GRID_W or cell.y >= GRID_H:
		return false
	if zone == "" or zone == "clear" or zone == "none":
		zones.erase(cell)
	else:
		zones[cell] = zone
	queue_redraw()
	return true

func get_zone(cell: Vector2i) -> String:
	return str(zones.get(cell, ""))

func get_zones() -> Dictionary:
	return zones.duplicate()

func load_zones_from_array(arr: Array) -> void:
	zones.clear()
	for e in arr:
		var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
		var z := str(e.get("zone", ""))
		if z != "":
			zones[cell] = z
	queue_redraw()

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

func remove_building(cell: Vector2i) -> void:
	if buildings.erase(cell):
		queue_redraw()

func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / CELL_SIZE)), int(floor(world_pos.y / CELL_SIZE)))

func is_road_cell(cell: Vector2i) -> bool:
	return cell.y == ROAD_ROW and cell.x >= 0 and cell.x < GRID_W

# T-057: empty when passerbys can reach the cell; otherwise the reason why not.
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

# Nearest reachable building of the given type, or (-1, -1) when none exists.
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
	var out: Array = []
	for cell in buildings:
		var bt: String = str(buildings[cell])
		if not PASSERBY_BUSINESSES.has(bt):
			continue
		var problem: String = get_reach_problem(cell)
		if problem != "":
			out.append({"x": cell.x, "y": cell.y, "type": bt, "problem": problem})
	return out

func get_placed() -> Dictionary:
	return placed.duplicate()

func load_placed_from_array(arr: Array) -> void:
	placed.clear()
	for e in arr:
		var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
		var c := Color(float(e.get("r", 0.6)), float(e.get("g", 0.4)), float(e.get("b", 0.2)))
		placed[cell] = c
	queue_redraw()

func get_buildings_array() -> Array:
	var arr: Array = []
	for cell in buildings:
		arr.append({"x": cell.x, "y": cell.y, "type": str(buildings[cell])})
	return arr

func load_buildings_from_array(arr: Array) -> void:
	buildings.clear()
	for e in arr:
		var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
		buildings[cell] = str(e.get("type", "inn"))
	queue_redraw()
