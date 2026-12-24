class_name Economy
extends RefCounted

# Back-reference to the main node (set in main._ready).
var main: Node = null

# Per-building stock (T-065): cell (Vector2i) -> {good: int}.
var building_stock: Dictionary = {}
# Generic business timers: Vector2i (business cell) -> float.
var business_timers: Dictionary = {}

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
func _ensure_building_stock(cell: Vector2i) -> Dictionary:
	if not building_stock.has(cell):
		building_stock[cell] = {"grain": 0, "ale": 0, "food": 0, "ore": 0, "tools": 0}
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

func find_nearest_with_stock(cell: Vector2i, good: String) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_dist: float = 1e9
	for other in building_stock:
		if other == cell:
			continue
		if get_building_stock(other, good) <= 0:
			continue
		var d: float = Vector2(cell).distance_to(Vector2(other))
		if d < best_dist:
			best_dist = d
			best = other
	return best

func pull_stock(to_cell: Vector2i, good: String, amount: int) -> int:
	if amount <= 0:
		return 0
	var source: Vector2i = find_nearest_with_stock(to_cell, good)
	if source != Vector2i(-1, -1):
		var avail: int = get_building_stock(source, good)
		var want: int = min(amount, avail)
		var moved: int = take_building_stock(source, good, want)
		if moved > 0:
			add_building_stock(to_cell, good, moved)
		return moved
	return 0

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
		if get_building_stock(cell, good) < cap:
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

func _load_building_stock(arr: Array) -> void:
	building_stock.clear()
	for e in arr:
		if not (e is Dictionary):
			continue
		var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
		var stocks: Dictionary = {}
		if e.has("stocks") and e["stocks"] is Dictionary:
			stocks = e["stocks"].duplicate()
		building_stock[cell] = {"grain": 0, "ale": 0, "food": 0, "ore": 0, "tools": 0}
		for good in main.GOODS:
			building_stock[cell][good] = clampi(int(stocks.get(good, 0)), 0, main.GOOD_STOCK_CAP)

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
			if not _run_business_cycle(cell, btype, def):
				t = 0.0
		business_timers[cell] = t

func _run_business_cycle(cell: Vector2i, btype: String, def: Dictionary) -> bool:
	var cap = main.GOOD_STOCK_CAP
	var inputs: Dictionary = def.get("inputs", {})
	var outputs: Dictionary = _business_outputs(def)
	for good in outputs:
		if get_building_stock(cell, good) + int(outputs[good]) > cap:
			return false
	for good in inputs:
		var need: int = cap - get_building_stock(cell, good)
		if need > 0:
			pull_stock(cell, good, need)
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
