class_name Economy
extends RefCounted

# Back-reference to the main node (set in main._ready).
var main: Node = null

# Per-building stock (T-065): cell (Vector2i) -> {good: int}.
var building_stock: Dictionary = {}
# Generic business timers: Vector2i (business cell) -> float.
var business_timers: Dictionary = {}

# Local goods movement (T-087): carts carry goods along the roads.
# One haul job = {id, good, amount, from, to, path, seg, t}.
const HAUL_SPEED := 2.0      # cells per second of game time
const HAUL_LOAD := 4         # goods a single cart carries
const MAX_HAULS := 12        # live carts cap, to protect the frame time
const HOUSE_LARDER_TARGET := 4 # T-088: a house keeps this much ale and food
const HAUL_CELL_SIZE := 64.0 # matches grid_map.CELL_SIZE
var hauls: Array = []
var _next_haul_id: int = 1

func _get_grid() -> Node:
	if main == null:
		return null
	return main._get_grid()

func _get_buildings_ref() -> Dictionary:
	var g = _get_grid()
	if g == null:
		return {}
	var b = g.get("buildings")
	if b is Dictionary:
		return b
	if g.has_method("get_buildings"):
		return g.get_buildings()
	return {}

# ---- per-building stock helpers ----
func _empty_stock() -> Dictionary:
	var stock: Dictionary = {}
	for good in main.GOODS:
		stock[good] = 0
	return stock

func _ensure_building_stock(cell: Vector2i) -> Dictionary:
	if not building_stock.has(cell):
		building_stock[cell] = _empty_stock()
	return building_stock[cell]

func get_building_stock(cell: Vector2i, good: String) -> int:
	if not building_stock.has(cell):
		return 0
	var s: Dictionary = building_stock[cell]
	return int(s.get(good, 0))

func add_building_stock(cell: Vector2i, good: String, amount: int) -> int:
	var goods = main.GOODS
	if not goods.has(good) or amount <= 0:
		return 0
	var cap = main.GOOD_STOCK_CAP
	var s: Dictionary = _ensure_building_stock(cell)
	var cur: int = int(s.get(good, 0))
	var moved: int = min(amount, cap - cur)
	if moved <= 0:
		return 0
	s[good] = cur + moved
	return moved

func take_building_stock(cell: Vector2i, good: String, amount: int) -> int:
	if not main.GOODS.has(good) or amount <= 0:
		return 0
	if not building_stock.has(cell):
		return 0
	var s: Dictionary = building_stock[cell]
	var cur: int = int(s.get(good, 0))
	var moved: int = min(amount, cur)
	if moved <= 0:
		return 0
	s[good] = cur - moved
	return moved

func get_total_stock(good: String) -> int:
	var total: int = 0
	for cell in building_stock:
		var s: Dictionary = building_stock[cell]
		total += int(s.get(good, 0))
	return total

# T-088: houses keep a larder, so they are never a source of goods for others.
func _is_supplier_cell(cell: Vector2i) -> bool:
	var buildings: Dictionary = _get_buildings_ref()
	if not buildings.has(cell):
		return false
	return str(buildings[cell]) != "housing"

# Market purchase destination: the first market building (by cell order) with
# room for the whole amount. Returns (-1, -1) when no market can take it.
func find_market_with_room(good: String, amount: int) -> Vector2i:
	if not main.GOODS.has(good) or amount <= 0:
		return Vector2i(-1, -1)
	var buildings: Dictionary = _get_buildings_ref()
	var best: Vector2i = Vector2i(-1, -1)
	for cell in buildings:
		if str(buildings[cell]) != "market":
			continue
		_ensure_building_stock(cell)
		if get_building_stock(cell, good) + amount > int(main.GOOD_STOCK_CAP):
			continue
		if best == Vector2i(-1, -1) or cell.x < best.x or (cell.x == best.x and cell.y < best.y):
			best = cell
	return best

# ---- local goods movement (T-087) ----
# A road path joins two buildings when both have a clear column to the fixed main
# road. Waypoints: the source, its road gate, the target road gate, the target.
func get_road_path(from_cell: Vector2i, to_cell: Vector2i) -> Array:
	var g = _get_grid()
	if g == null or not g.has_method("get_reach_problem"):
		return []
	if from_cell == to_cell:
		return []
	if g.get_reach_problem(from_cell) != "" or g.get_reach_problem(to_cell) != "":
		return []
	if not g.has_method("get_road_row"):
		return []
	var road_row: int = int(g.get_road_row())
	var raw: Array = [from_cell, Vector2i(from_cell.x, road_row), Vector2i(to_cell.x, road_row), to_cell]
	var path: Array = [raw[0]]
	for i in range(1, raw.size()):
		if raw[i] != path[path.size() - 1]:
			path.append(raw[i])
	return path

func get_road_path_length(path: Array) -> float:
	var total: float = 0.0
	for i in range(1, path.size()):
		var a: Vector2i = path[i - 1]
		var b: Vector2i = path[i]
		total += absf(float(a.x - b.x)) + absf(float(a.y - b.y))
	return total

func has_pending_haul(to_cell: Vector2i, good: String) -> bool:
	for h in hauls:
		if h["to"] == to_cell and str(h["good"]) == good:
			return true
	return false

# Nearest building that has the good and a road path to the destination.
func find_road_supplier(cell: Vector2i, good: String) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_dist: float = 1e9
	for other in building_stock:
		if other == cell or get_building_stock(other, good) <= 0:
			continue
		if not _is_supplier_cell(other):
			continue
		var path: Array = get_road_path(other, cell)
		if path.size() < 2:
			continue
		var d: float = get_road_path_length(path)
		if d < best_dist:
			best_dist = d
			best = other
	return best

# Order a cart. The goods leave the source at once and arrive when the cart does.
func request_haul(to_cell: Vector2i, good: String, amount: int) -> bool:
	if amount <= 0 or hauls.size() >= MAX_HAULS:
		return false
	if has_pending_haul(to_cell, good):
		return false
	var source: Vector2i = find_road_supplier(to_cell, good)
	if source == Vector2i(-1, -1):
		return false
	var path: Array = get_road_path(source, to_cell)
	if path.size() < 2:
		return false
	var load: int = min(amount, min(HAUL_LOAD, get_building_stock(source, good)))
	if load <= 0:
		return false
	take_building_stock(source, good, load)
	hauls.append({
		"id": _next_haul_id,
		"good": good,
		"amount": load,
		"from": source,
		"to": to_cell,
		"path": path,
		"seg": 0,
		"t": 0.0,
	})
	_next_haul_id += 1
	return true

# T-088: explicit delivery (used by restock). The fee buys the goods, so the
# source stock is not touched; only the road and the destination room matter.
func order_delivery(from_cell: Vector2i, to_cell: Vector2i, good: String, amount: int) -> bool:
	if amount <= 0 or hauls.size() >= MAX_HAULS:
		return false
	if not main.GOODS.has(good):
		return false
	if has_pending_haul(to_cell, good):
		return false
	var room: int = int(main.GOOD_STOCK_CAP) - get_building_stock(to_cell, good)
	if room <= 0:
		return false
	var path: Array = get_road_path(from_cell, to_cell)
	if path.size() < 2:
		return false
	var load: int = mini(amount, room)
	hauls.append({
		"id": _next_haul_id,
		"good": good,
		"amount": load,
		"from": from_cell,
		"to": to_cell,
		"path": path,
		"seg": 0,
		"t": 0.0,
	})
	_next_haul_id += 1
	return true

func get_haul_position(haul: Dictionary) -> Vector3:
	var path: Array = haul.get("path", [])
	if path.is_empty():
		return Vector3.ZERO
	var seg: int = clampi(int(haul.get("seg", 0)), 0, path.size() - 1)
	var a: Vector2i = path[seg]
	var b: Vector2i = path[mini(seg + 1, path.size() - 1)]
	var t: float = clampf(float(haul.get("t", 0.0)), 0.0, 1.0)
	var cx: float = lerpf(float(a.x), float(b.x), t)
	var cy: float = lerpf(float(a.y), float(b.y), t)
	return Vector3(cx * HAUL_CELL_SIZE + HAUL_CELL_SIZE * 0.5, 0.0, cy * HAUL_CELL_SIZE + HAUL_CELL_SIZE * 0.5)

func _process_hauls(delta: float) -> void:
	if hauls.is_empty() or delta <= 0.0:
		return
	var done_ids: Array = []
	for h in hauls:
		var path: Array = h["path"]
		var seg: int = int(h["seg"])
		var t: float = float(h["t"])
		var step: float = HAUL_SPEED * delta
		while step > 0.0 and seg < path.size() - 1:
			var a: Vector2i = path[seg]
			var b: Vector2i = path[seg + 1]
			var seg_len: float = absf(float(a.x - b.x)) + absf(float(a.y - b.y))
			if seg_len <= 0.0:
				seg += 1
				t = 0.0
				continue
			var remain: float = (1.0 - t) * seg_len
			if step < remain:
				t += step / seg_len
				step = 0.0
			else:
				step -= remain
				seg += 1
				t = 0.0
		h["seg"] = seg
		h["t"] = t
		if seg >= path.size() - 1:
			done_ids.append(h["id"])
	if done_ids.is_empty():
		return
	var keep: Array = []
	for h in hauls:
		if done_ids.has(h["id"]):
			add_building_stock(h["to"], str(h["good"]), int(h["amount"]))
		else:
			keep.append(h)
	hauls = keep

# Plain reason for the UI: "" means no problem.
func haul_block_reason(cell: Vector2i, good: String) -> String:
	if has_pending_haul(cell, good):
		return "cart on the way"
	if get_building_stock(cell, good) > 0:
		return ""
	if find_road_supplier(cell, good) != Vector2i(-1, -1):
		return "cart loading"
	return "no road to " + good

# Drop the carts that touch a removed building. Their load is lost.
func remove_hauls_at(cell: Vector2i) -> void:
	var keep: Array = []
	for h in hauls:
		if h["from"] == cell or h["to"] == cell:
			continue
		keep.append(h)
	hauls = keep

func _hauls_save() -> Array:
	var arr: Array = []
	for h in hauls:
		var path_arr: Array = []
		for c in h["path"]:
			path_arr.append({"x": c.x, "y": c.y})
		var from_cell: Vector2i = h["from"]
		var to_cell: Vector2i = h["to"]
		arr.append({
			"id": int(h["id"]),
			"good": str(h["good"]),
			"amount": int(h["amount"]),
			"from_x": from_cell.x,
			"from_y": from_cell.y,
			"to_x": to_cell.x,
			"to_y": to_cell.y,
			"path": path_arr,
			"seg": int(h["seg"]),
			"t": float(h["t"]),
		})
	return arr

# T-094: skip hauls with a wrong type, bad good name, or out-of-bounds cells.
func _load_hauls(arr: Array) -> void:
	hauls.clear()
	_next_haul_id = 1
	for e in arr:
		if not (e is Dictionary):
			continue
		var good_v = e.get("good", "")
		if not (good_v is String):
			continue
		var good: String = good_v
		if not main.GOODS.has(good):
			continue
		var from_x: int = _safe_int(e.get("from_x", -1), -1)
		var from_y: int = _safe_int(e.get("from_y", -1), -1)
		var to_x: int = _safe_int(e.get("to_x", -1), -1)
		var to_y: int = _safe_int(e.get("to_y", -1), -1)
		if not _cell_in_bounds(from_x, from_y) or not _cell_in_bounds(to_x, to_y):
			continue
		var path: Array = []
		var path_ok: bool = true
		if e.get("path") is Array:
			for c in e["path"]:
				if not (c is Dictionary):
					path_ok = false
					break
				var pcx: int = _safe_int(c.get("x", -1), -1)
				var pcy: int = _safe_int(c.get("y", -1), -1)
				if not _cell_in_bounds(pcx, pcy):
					path_ok = false
					break
				path.append(Vector2i(pcx, pcy))
		if not path_ok or path.size() < 2:
			continue
		var id: int = maxi(_safe_int(e.get("id", _next_haul_id), _next_haul_id), 1)
		hauls.append({
			"id": id,
			"good": good,
			"amount": clampi(_safe_int(e.get("amount", 0), 0), 0, main.GOOD_STOCK_CAP),
			"from": Vector2i(from_x, from_y),
			"to": Vector2i(to_x, to_y),
			"path": path,
			"seg": clampi(_safe_int(e.get("seg", 0), 0), 0, path.size() - 1),
			"t": clampf(float(e.get("t", 0.0)) if (e.get("t", 0.0) is int or e.get("t", 0.0) is float) else 0.0, 0.0, 1.0),
		})
		_next_haul_id = maxi(_next_haul_id, id + 1)

# ---- good helpers ----
func get_good_stock(good: String) -> int:
	if not main.GOODS.has(good):
		return 0
	return get_total_stock(good)

func add_good(good: String, amount: int) -> int:
	var goods = main.GOODS
	if not goods.has(good) or amount <= 0:
		return 0
	var g = _get_grid()
	if g != null and g.has_method("get_buildings_array"):
		for b in g.get_buildings_array():
			if b is Dictionary:
				_ensure_building_stock(Vector2i(int(b.get("x", 0)), int(b.get("y", 0))))
	var cap = main.GOOD_STOCK_CAP
	var target: Vector2i = Vector2i(-1, -1)
	for cell in building_stock:
		if get_building_stock(cell, good) < cap and _is_supplier_cell(cell):
			target = cell
			break
	if target == Vector2i(-1, -1):
		return 0
	var cur: int = get_building_stock(target, good)
	var moved: int = min(amount, cap - cur)
	if moved <= 0:
		return 0
	add_building_stock(target, good, moved)
	return moved

func take_good(good: String, amount: int) -> int:
	if not main.GOODS.has(good) or amount <= 0:
		return 0
	var remaining: int = amount
	var moved: int = 0
	for cell in building_stock:
		if remaining <= 0:
			break
		var t: int = take_building_stock(cell, good, remaining)
		moved += t
		remaining -= t
	return moved

func get_farm_stock_total() -> int:
	return get_good_stock("grain")

# ---- business defs / tick ----
func get_business_def(btype: String) -> Dictionary:
	if not main.BUSINESS_DEFS.has(btype):
		return {}
	return main.BUSINESS_DEFS[btype]

func _business_interval(def: Dictionary) -> float:
	if bool(def.get("tech_boosted", false)):
		return main.get_farm_interval()
	return float(def.get("interval", 0.0))

func _business_outputs(def: Dictionary) -> Dictionary:
	if bool(def.get("tech_boosted", false)):
		return {"grain": main.get_farm_amount()}
	return def.get("outputs", {})

func _business_timers_array() -> Array:
	var arr: Array = []
	for cell in business_timers:
		arr.append({"x": cell.x, "y": cell.y, "t": float(business_timers[cell])})
	return arr

func _building_stock_save() -> Array:
	var arr: Array = []
	for cell in building_stock:
		var s: Dictionary = building_stock[cell]
		arr.append({"x": cell.x, "y": cell.y, "stocks": s.duplicate()})
	return arr

func _cell_in_bounds(x: int, y: int) -> bool:
	var g = _get_grid()
	if g != null:
		return x >= 0 and y >= 0 and x < int(g.GRID_W) and y < int(g.GRID_H)
	return x >= 0 and y >= 0 and x < 24 and y < 16

func _safe_int(v, def: int) -> int:
	if v is int or v is float:
		return int(v)
	return def

# T-094: skip entries with a wrong type or an out-of-bounds cell; clamp amounts.
func _load_building_stock(arr: Array) -> void:
	building_stock.clear()
	for e in arr:
		if not (e is Dictionary):
			continue
		var x: int = _safe_int(e.get("x", -1), -1)
		var y: int = _safe_int(e.get("y", -1), -1)
		if not _cell_in_bounds(x, y):
			continue
		var cell := Vector2i(x, y)
		var stocks: Dictionary = {}
		if e.has("stocks") and e["stocks"] is Dictionary:
			stocks = e["stocks"]
		building_stock[cell] = _empty_stock()
		for good in main.GOODS:
			building_stock[cell][good] = clampi(_safe_int(stocks.get(good, 0), 0), 0, main.GOOD_STOCK_CAP)

func _process_businesses(delta: float) -> void:
	var buildings: Dictionary = _get_buildings_ref()
	if buildings.is_empty():
		business_timers.clear()
		return
	if business_timers.size() > 0:
		for cell in business_timers.keys():
			if not buildings.has(cell):
				business_timers.erase(cell)
	for cell in buildings:
		var btype: String = str(buildings[cell])
		var def: Dictionary = get_business_def(btype)
		if def.is_empty():
			continue
		var interval: float = _business_interval(def)
		if interval <= 0.0:
			continue
		var t: float = float(business_timers.get(cell, 0.0)) + delta
		if t >= interval:
			t -= interval
			if not _run_business_cycle(cell, def):
				t = 0.0
		business_timers[cell] = t

func _run_business_cycle(cell: Vector2i, def: Dictionary) -> bool:
	var cap = main.GOOD_STOCK_CAP
	var inputs: Dictionary = def.get("inputs", {})
	var outputs: Dictionary = _business_outputs(def)
	for good in outputs:
		if get_building_stock(cell, good) + int(outputs[good]) > cap:
			return false
	for good in inputs:
		var need: int = cap - get_building_stock(cell, good)
		if need > 0 and not has_pending_haul(cell, good):
			request_haul(cell, good, need)
	for good in inputs:
		if get_building_stock(cell, good) < int(inputs[good]):
			return false
	var upkeep: int = int(def.get("upkeep", 0))
	if upkeep > 0:
		if main.money < upkeep:
			return false
		main.money -= upkeep
		main.total_expenses += upkeep
	for good in inputs:
		take_building_stock(cell, good, int(inputs[good]))
	for good in outputs:
		add_building_stock(cell, good, int(outputs[good]))
	return true
