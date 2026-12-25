class_name SaveSystem
extends RefCounted

# Back-reference to the main node (set in main._ready).
var main: Node = null

# Map size, used to reject out-of-bounds cells on load (matches grid_map.gd).
const GRID_W := 24
const GRID_H := 16

func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)

func _backup_path(slot: int) -> String:
	return main._save_path(slot) + ".bak"

func _num(v, def: float) -> float:
	if v is int or v is float:
		return float(v)
	return def

func _int(v, def: int) -> int:
	if v is int or v is float:
		return int(v)
	return def

func _bool(v, def: bool) -> bool:
	if v is bool:
		return v
	return def

func _str(v, def: String) -> String:
	if v is String:
		return v
	return def

func _cell_ok(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < GRID_W and y < GRID_H

func save_game(slot: int = -1) -> bool:
	if slot < 0:
		slot = main.current_slot
	var g = main._get_grid()
	if g == null:
		return false
	var placed_arr: Array = []
	var placed: Dictionary = g.get_placed()
	for cell in placed:
		var c: Color = placed[cell]
		placed_arr.append({"x": cell.x, "y": cell.y, "r": c.r, "g": c.g, "b": c.b})
	var zones_arr: Array = []
	var buildings_arr: Array = []
	if g.has_method("get_buildings_array"):
		buildings_arr = g.get_buildings_array()
	var inn_states_arr: Array = []
	for cell in main.inn_states:
		var st: Dictionary = main.inn_states[cell]
		inn_states_arr.append({"x": cell.x, "y": cell.y, "level": int(st.get("level", main.inn_level)), "rooms": int(st.get("rooms", main.inn_rooms)), "occupied": int(st.get("occupied", 0))})
	main._sync_worker_assignments()
	var assignments_arr: Array = []
	for cell in main.worker_assignments:
		assignments_arr.append({"x": cell.x, "y": cell.y, "count": int(main.worker_assignments[cell])})
	var ts = main._get_time()
	var data := {
		"slot": slot,
		"placed": placed_arr,
		"time_hour": ts.hour if ts != null else 8.0,
		"time_day": ts.day if ts != null else 1,
		"speed": ts.speed if ts != null else 1.0,
		"paused": ts.paused if ts != null else false,
		"money": main.money,
		"population": main.population,
		"happiness": main.happiness,
		"total_income": main.total_income,
		"total_expenses": main.total_expenses,
		"researched": main.researched,
		"current_research": main.current_research,
		"research_hours_left": main.research_hours_left,
		"zones": zones_arr,
		"buildings": buildings_arr,
		"inn_states": inn_states_arr,
		"worker_assignments": assignments_arr,
		"building_stock": main.economy._building_stock_save(),
		"business_timers": main.economy._business_timers_array(),
		"hauls": main.economy._hauls_save(),
		"caravan_ale_stock": main.caravan_ale_stock,
		"caravan_food_stock": main.caravan_food_stock,
		"tax_timer": main.tax_timer,
		"court_timer": main.court_timer,
		"crime": main.crime,
		"curfew_active": main.curfew_active,
		"caravan_present": main.caravan_present,
		"caravan_visit_timer": main.caravan_visit_timer,
		"caravan_arrival_timer": main.caravan_arrival_timer,
		"market_day_active": main.market_day_active,
		"last_market_day": main.last_market_day,
		"day_log": main.day_log.duplicate(true),
		"day_events": main.day_events.duplicate(),
		"day_log_day": main._day_log_day,
		"day_log_income_mark": main._day_log_income_mark,
		"day_log_expense_mark": main._day_log_expense_mark,
		"camera": (main._get_camera().get_save_state() if (main._get_camera() != null and main._get_camera().has_method("get_save_state")) else {}),
		"tutorial_step": main.tutorial_step,
		# T-052: keep the advisor chain where it is, so a reload does not pay again.
		"quest_index": main.quest_index,
		"tutorial_skipped": main.tutorial_skipped,
		"weather": main.weather,
		"inn_level": main.inn_level,
		"inn_rooms": main.inn_rooms,
		"inn_occupied": main.inn_occupied,
		"inn_last_reset_day": main.inn_last_reset_day,
		"residents": main.residents.duplicate(),
		"next_resident_id": main.next_resident_id,
		"resident_needs_food": main.resident_needs_food,
		"resident_needs_drink": main.resident_needs_drink,
		"resident_entities": main._resident_entities_save(),
		"value_military": main.values.value_military,
		"value_wealth": main.values.value_wealth,
		"value_science": main.values.value_science,
		"value_culture": main.values.value_culture,
		"value_nature": main.values.value_nature,
		"value_faith": main.values.value_faith,
	}
	# T-094: write to a temp file, keep one backup of the previous save, then
	# rename the temp file into place. A crash leaves the old save intact.
	var path: String = main._save_path(slot)
	var abs_path: String = _abs(path)
	var tmp_path: String = abs_path + ".tmp"
	var bak_path: String = _abs(_backup_path(slot))
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_path)
		if DirAccess.copy_absolute(abs_path, bak_path) != OK:
			DirAccess.remove_absolute(tmp_path)
			return false
	if DirAccess.rename_absolute(tmp_path, abs_path) != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_path)
		if DirAccess.rename_absolute(tmp_path, abs_path) != OK:
			DirAccess.remove_absolute(tmp_path)
			return false
	main.current_slot = slot
	return true

func _read_save(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		return {}
	return json.data

func load_game(slot: int = -1) -> bool:
	main.last_load_error = ""
	if slot < 0:
		slot = main.current_slot
	var path: String = main._save_path(slot)
	if not FileAccess.file_exists(path):
		main.last_load_error = "Slot %d is empty - no save to load." % (slot + 1)
		return false
	var parsed: Dictionary = _read_save(path)
	if parsed.is_empty():
		# T-094: the main file is broken. Try the one backup for this slot.
		var bak_path: String = _backup_path(slot)
		if FileAccess.file_exists(bak_path):
			var bak_parsed: Dictionary = _read_save(bak_path)
			if not bak_parsed.is_empty():
				parsed = bak_parsed
		if parsed.is_empty():
			main.last_load_error = "Slot %d is broken - the save file cannot be read." % (slot + 1)
			return false
	var g = main._get_grid()
	# T-092: always replace placed tiles, so stale tiles are freed.
	if g != null and g.has_method("load_placed_from_array"):
		if parsed.get("placed") is Array:
			g.load_placed_from_array(parsed["placed"])
		else:
			g.load_placed_from_array([])
	if g != null and g.has_method("load_buildings_from_array"):
		if parsed.get("buildings") is Array:
			g.load_buildings_from_array(parsed["buildings"])
		else:
			g.load_buildings_from_array([])
	main.worker_assignments.clear()
	if parsed.get("worker_assignments") is Array:
		for e in parsed["worker_assignments"]:
			if not (e is Dictionary):
				continue
			var x: int = _int(e.get("x", -1), -1)
			var y: int = _int(e.get("y", -1), -1)
			if not _cell_ok(x, y):
				continue
			main.worker_assignments[Vector2i(x, y)] = maxi(_int(e.get("count", 0), 0), 0)
	main._sync_worker_assignments()
	# Per-inn state (T-076): restore if present; old saves keep the default.
	main.inn_states.clear()
	if parsed.get("inn_states") is Array:
		for e in parsed["inn_states"]:
			if not (e is Dictionary):
				continue
			var x: int = _int(e.get("x", -1), -1)
			var y: int = _int(e.get("y", -1), -1)
			if not _cell_ok(x, y):
				continue
			main.inn_states[Vector2i(x, y)] = {
				"level": clampi(_int(e.get("level", main.inn_level), main.inn_level), 1, main.INN_MAX_LEVEL),
				"rooms": clampi(_int(e.get("rooms", main.inn_rooms), main.inn_rooms), 1, main.INN_MAX_ROOMS),
				"occupied": clampi(_int(e.get("occupied", 0), 0), 0, main.INN_MAX_ROOMS),
			}
	if parsed.get("building_stock") is Array:
		main.economy._load_building_stock(parsed["building_stock"])
	else:
		var tg: Dictionary = {"grain": 0, "ale": 0, "food": 0}
		if parsed.get("town_goods") is Dictionary:
			var saved_goods: Dictionary = parsed["town_goods"]
			for good in main.GOODS:
				tg[good] = clampi(_int(saved_goods.get(good, 0), 0), 0, main.GOOD_STOCK_CAP)
		else:
			if parsed.has("inn_ale_stock"):
				tg["ale"] += maxi(_int(parsed.get("inn_ale_stock", 0), 0), 0)
			if parsed.has("inn_food_stock"):
				tg["food"] += maxi(_int(parsed.get("inn_food_stock", 0), 0), 0)
			if parsed.get("farm_stocks") is Array:
				for e in parsed["farm_stocks"]:
					if e is Dictionary:
						tg["grain"] += maxi(_int(e.get("count", 0), 0), 0)
		var farm_cell: Vector2i = Vector2i(-1, -1)
		var brew_cell: Vector2i = Vector2i(-1, -1)
		var inn_cell: Vector2i = Vector2i(-1, -1)
		var gg = main._get_grid()
		if gg != null and gg.has_method("get_buildings_array"):
			for b in gg.get_buildings_array():
				if not (b is Dictionary):
					continue
				var cell := Vector2i(_int(b.get("x", -1), -1), _int(b.get("y", -1), -1))
				if not _cell_ok(cell.x, cell.y):
					continue
				var bt: String = _str(b.get("type", ""), "")
				if bt == "farm" and farm_cell == Vector2i(-1, -1):
					farm_cell = cell
				elif bt == "brewery" and brew_cell == Vector2i(-1, -1):
					brew_cell = cell
				elif bt == "inn" and inn_cell == Vector2i(-1, -1):
					inn_cell = cell
		if farm_cell != Vector2i(-1, -1) and tg["grain"] > 0:
			main.add_building_stock(farm_cell, "grain", tg["grain"])
		if brew_cell != Vector2i(-1, -1) and tg["ale"] > 0:
			main.add_building_stock(brew_cell, "ale", tg["ale"])
		elif inn_cell != Vector2i(-1, -1) and tg["ale"] > 0:
			main.add_building_stock(inn_cell, "ale", tg["ale"])
		if inn_cell != Vector2i(-1, -1) and tg["food"] > 0:
			main.add_building_stock(inn_cell, "food", tg["food"])
	main.business_timers.clear()
	if parsed.get("business_timers") is Array:
		for e in parsed["business_timers"]:
			if not (e is Dictionary):
				continue
			var x: int = _int(e.get("x", -1), -1)
			var y: int = _int(e.get("y", -1), -1)
			if not _cell_ok(x, y):
				continue
			main.business_timers[Vector2i(x, y)] = maxf(_num(e.get("t", 0.0), 0.0), 0.0)
	# T-087: carts in flight. Old saves load no carts.
	if parsed.get("hauls") is Array:
		main.economy._load_hauls(parsed["hauls"])
	else:
		main.economy._load_hauls([])
	# Migrate old saves that used the market_* key names.
	var _ale_raw = parsed.get("caravan_ale_stock", parsed.get("market_ale_stock", main.caravan_ale_stock))
	var _food_raw = parsed.get("caravan_food_stock", parsed.get("market_food_stock", main.caravan_food_stock))
	main.caravan_ale_stock = maxi(_int(_ale_raw, main.caravan_ale_stock), 0)
	main.caravan_food_stock = maxi(_int(_food_raw, main.caravan_food_stock), 0)
	main.tax_timer = maxf(_num(parsed.get("tax_timer", main.tax_timer), main.tax_timer), 0.0)
	main.court_timer = maxf(_num(parsed.get("court_timer", main.court_timer), main.court_timer), 0.0)
	main.crime = clampf(_num(parsed.get("crime", main.crime), main.crime), 0.0, 100.0)
	main.curfew_active = _bool(parsed.get("curfew_active", main.curfew_active), main.curfew_active)
	main.caravan_present = _bool(parsed.get("caravan_present", main.caravan_present), main.caravan_present)
	main.caravan_visit_timer = maxf(_num(parsed.get("caravan_visit_timer", main.caravan_visit_timer), main.caravan_visit_timer), 0.0)
	main.caravan_arrival_timer = maxf(_num(parsed.get("caravan_arrival_timer", main.caravan_arrival_timer), main.caravan_arrival_timer), 0.0)
	main.market_day_active = _bool(parsed.get("market_day_active", main.market_day_active), main.market_day_active)
	main.last_market_day = maxi(_int(parsed.get("last_market_day", main.last_market_day), main.last_market_day), 0)
	main.tutorial_step = clampi(_int(parsed.get("tutorial_step", 0), 0), 0, main.TUTORIAL_OBJECTIVES.size())
	# T-052: old saves have no quest_index; the chain then starts at the first task.
	main.quest_index = maxi(_int(parsed.get("quest_index", 0), 0), 0)
	main.tutorial_skipped = _bool(parsed.get("tutorial_skipped", false), false)
	main.weather = _str(parsed.get("weather", "clear"), "clear")
	main.inn_level = clampi(_int(parsed.get("inn_level", 1), 1), 1, main.INN_MAX_LEVEL)
	if parsed.has("inn_rooms"):
		main.inn_rooms = clampi(_int(parsed.get("inn_rooms", main.inn_level + 1), main.inn_level + 1), 1, main.INN_MAX_ROOMS)
	else:
		main.inn_rooms = clampi(main.inn_level + 1, 1, main.INN_MAX_ROOMS)
	main.inn_occupied = clampi(_int(parsed.get("inn_occupied", 0), 0), 0, main.inn_rooms)
	main.inn_last_reset_day = maxi(_int(parsed.get("inn_last_reset_day", 1), 1), 1)
	# T-053: the day this save was made, used below for records with no joined_day.
	var load_day: int = maxi(_int(parsed.get("time_day", main._get_today()), main._get_today()), 1)
	main.residents = []
	if parsed.get("residents") is Array:
		for e in parsed["residents"]:
			if e is Dictionary:
				var rec: Dictionary = e.duplicate()
				if not rec.has("age") or not (rec["age"] is String):
					rec["age"] = "adult"
				if rec.has("id") and not (rec["id"] is int or rec["id"] is float):
					rec.erase("id")
				# T-053: an old save has no joined_day. Start the need clock today so
				# residents do not gain every new need at once.
				rec["joined_day"] = maxi(_int(rec.get("joined_day", load_day), load_day), 1)
				main.residents.append(rec)
	main.next_resident_id = maxi(_int(parsed.get("next_resident_id", 1), 1), 1)
	main.resident_needs_food = maxi(_int(parsed.get("resident_needs_food", 0), 0), 0)
	main.resident_needs_drink = maxi(_int(parsed.get("resident_needs_drink", 0), 0), 0)
	main.clear_resident_entities()
	main.clear_passerbys()
	if parsed.get("resident_entities") is Array:
		for e in parsed["resident_entities"]:
			if not (e is Dictionary):
				continue
			var ex: float = clampf(_num(e.get("x", 0.0), 0.0), 0.0, float(GRID_W) * 64.0)
			var ez: float = clampf(_num(e.get("z", e.get("y", 0.0)), 0.0), 0.0, float(GRID_H) * 64.0)
			main.spawn_resident_entity(Vector2(ex, ez), 2, _int(e.get("id", -1), -1))
	main.values.value_military = clampf(_num(parsed.get("value_military", 0.0), 0.0), 0.0, 100.0)
	main.values.value_wealth = clampf(_num(parsed.get("value_wealth", 0.0), 0.0), 0.0, 100.0)
	main.values.value_science = clampf(_num(parsed.get("value_science", 0.0), 0.0), 0.0, 100.0)
	main.values.value_culture = clampf(_num(parsed.get("value_culture", 0.0), 0.0), 0.0, 100.0)
	main.values.value_nature = clampf(_num(parsed.get("value_nature", 0.0), 0.0), 0.0, 100.0)
	main.values.value_faith = clampf(_num(parsed.get("value_faith", 0.0), 0.0), 0.0, 100.0)
	var ts = main._get_time()
	if ts != null:
		ts.hour = clampf(_num(parsed.get("time_hour", 8.0), 8.0), 0.0, 24.0)
		ts.day = maxi(_int(parsed.get("time_day", 1), 1), 1)
		ts.speed = clampf(_num(parsed.get("speed", 1.0), 1.0), 0.25, 8.0)
		ts.paused = _bool(parsed.get("paused", false), false)
	main.money = maxi(_int(parsed.get("money", main.money), main.money), 0)
	main.population = maxi(_int(parsed.get("population", main.population), main.population), 0)
	main.happiness = clampf(_num(parsed.get("happiness", main.happiness), main.happiness), 0.0, 100.0)
	main.total_income = maxi(_int(parsed.get("total_income", main.total_income), main.total_income), 0)
	main.total_expenses = maxi(_int(parsed.get("total_expenses", main.total_expenses), main.total_expenses), 0)
	main.researched = []
	if parsed.get("researched") is Array:
		for t in parsed["researched"]:
			if t is String and main.TECHS.has(t) and not main.researched.has(t):
				main.researched.append(t)
	main.current_research = _str(parsed.get("current_research", ""), "")
	if main.current_research != "" and not main.TECHS.has(main.current_research):
		main.current_research = ""
	main.research_hours_left = maxf(_num(parsed.get("research_hours_left", 0.0), 0.0), 0.0)
	# T-068: restore the daily event log. Old saves load an empty log.
	main.day_log = []
	if parsed.get("day_log") is Array:
		for e in parsed["day_log"]:
			if not (e is Dictionary):
				continue
			var evs: Array = []
			if e.get("events") is Array:
				for x in e["events"]:
					if x is String:
						evs.append(x)
			main.day_log.append({"day": maxi(_int(e.get("day", 0), 0), 0), "income": _int(e.get("income", 0), 0), "expenses": _int(e.get("expenses", 0), 0), "net": _int(e.get("net", 0), 0), "events": evs})
	main.day_events = []
	if parsed.get("day_events") is Array:
		for x in parsed["day_events"]:
			if x is String:
				main.day_events.append(x)
	if ts != null:
		main._day_log_day = maxi(int(ts.day), 1)
	else:
		main._day_log_day = maxi(_int(parsed.get("day_log_day", 1), 1), 1)
	main._day_log_income_mark = _int(parsed.get("day_log_income_mark", main.total_income), main.total_income)
	main._day_log_expense_mark = _int(parsed.get("day_log_expense_mark", main.total_expenses), main.total_expenses)
	main.current_slot = clampi(_int(parsed.get("slot", slot), slot), 0, main.SAVE_SLOT_COUNT - 1)
	if main.micro_view_active:
		main.exit_micro_view()
	main.micro_view_active = false
	main.micro_view_cell = Vector2i(-1, -1)
	main.micro_note = ""
	var cam = main._get_camera()
	if cam != null:
		var cam_state = parsed.get("camera")
		if cam_state is Dictionary and cam_state.size() > 0 and cam.has_method("apply_save_state"):
			var safe_cam: Dictionary = {}
			for k in ["pivot_x", "pivot_y", "pivot_z", "size", "yaw", "zoom_start", "zoom_target", "zoom_elapsed"]:
				if cam_state.has(k) and (cam_state[k] is int or cam_state[k] is float):
					safe_cam[k] = float(cam_state[k])
			if cam_state.has("zooming") and cam_state["zooming"] is bool:
				safe_cam["zooming"] = cam_state["zooming"]
			cam.apply_save_state(safe_cam)
		elif cam.has_method("reset_to_default"):
			cam.reset_to_default()
	return true
