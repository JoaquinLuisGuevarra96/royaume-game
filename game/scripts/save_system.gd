class_name SaveSystem
extends RefCounted

# Back-reference to the main node (set in main._ready).
var main: Node = null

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
		"market_ale_stock": main.market_ale_stock,
		"market_food_stock": main.market_food_stock,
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
	var f := FileAccess.open(main._save_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	main.current_slot = slot
	return true

func load_game(slot: int = -1) -> bool:
	main.last_load_error = ""
	if slot < 0:
		slot = main.current_slot
	if not FileAccess.file_exists(main._save_path(slot)):
		main.last_load_error = "Slot %d is empty - no save to load." % (slot + 1)
		return false
	var f := FileAccess.open(main._save_path(slot), FileAccess.READ)
	if f == null:
		main.last_load_error = "Slot %d could not be opened." % (slot + 1)
		return false
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		main.last_load_error = "Slot %d is broken - the save file cannot be read." % (slot + 1)
		return false
	var parsed: Dictionary = json.data
	var g = main._get_grid()
	if g != null and parsed.has("placed") and parsed["placed"] is Array:
		g.load_placed_from_array(parsed["placed"])
	if g != null and g.has_method("load_buildings_from_array"):
		if parsed.has("buildings") and parsed["buildings"] is Array:
			g.load_buildings_from_array(parsed["buildings"])
		else:
			g.load_buildings_from_array([])
	main.worker_assignments.clear()
	if parsed.has("worker_assignments") and parsed["worker_assignments"] is Array:
		for e in parsed["worker_assignments"]:
			var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
			main.worker_assignments[cell] = int(e.get("count", 0))
	main._sync_worker_assignments()
	# Per-inn state (T-076): restore if present; old saves keep the default.
	main.inn_states.clear()
	if parsed.has("inn_states") and parsed["inn_states"] is Array:
		for e in parsed["inn_states"]:
			if not (e is Dictionary):
				continue
			var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
			main.inn_states[cell] = {
				"level": clampi(int(e.get("level", main.inn_level)), 1, main.INN_MAX_LEVEL),
				"rooms": clampi(int(e.get("rooms", main.inn_rooms)), 1, main.INN_MAX_ROOMS),
				"occupied": clampi(int(e.get("occupied", 0)), 0, main.INN_MAX_ROOMS),
			}
	if parsed.has("building_stock") and parsed["building_stock"] is Array:
		main.economy._load_building_stock(parsed["building_stock"])
	else:
		var tg: Dictionary = {"grain": 0, "ale": 0, "food": 0, "ore": 0, "tools": 0}
		if parsed.has("town_goods") and parsed["town_goods"] is Dictionary:
			var saved_goods: Dictionary = parsed["town_goods"]
			for good in main.GOODS:
				tg[good] = clampi(int(saved_goods.get(good, 0)), 0, main.GOOD_STOCK_CAP)
		else:
			if parsed.has("inn_ale_stock"):
				tg["ale"] += int(parsed["inn_ale_stock"])
			if parsed.has("inn_food_stock"):
				tg["food"] += int(parsed["inn_food_stock"])
			if parsed.has("farm_stocks") and parsed["farm_stocks"] is Array:
				for e in parsed["farm_stocks"]:
					if e is Dictionary:
						tg["grain"] += int(e.get("count", 0))
		var farm_cell: Vector2i = Vector2i(-1, -1)
		var brew_cell: Vector2i = Vector2i(-1, -1)
		var inn_cell: Vector2i = Vector2i(-1, -1)
		var gg = main._get_grid()
		if gg != null and gg.has_method("get_buildings_array"):
			for b in gg.get_buildings_array():
				if not (b is Dictionary):
					continue
				var cell := Vector2i(int(b.get("x", 0)), int(b.get("y", 0)))
				var bt: String = str(b.get("type", ""))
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
	if parsed.has("business_timers") and parsed["business_timers"] is Array:
		for e in parsed["business_timers"]:
			var tcell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
			main.business_timers[tcell] = float(e.get("t", 0.0))
	# T-087: carts in flight. Old saves load no carts.
	if parsed.has("hauls") and parsed["hauls"] is Array:
		main.economy._load_hauls(parsed["hauls"])
	else:
		main.economy._load_hauls([])
	main.market_ale_stock = int(parsed.get("market_ale_stock", main.market_ale_stock))
	main.market_food_stock = int(parsed.get("market_food_stock", main.market_food_stock))
	main.tax_timer = float(parsed.get("tax_timer", main.tax_timer))
	main.court_timer = float(parsed.get("court_timer", main.court_timer))
	main.crime = float(parsed.get("crime", main.crime))
	main.curfew_active = bool(parsed.get("curfew_active", main.curfew_active))
	main.caravan_present = bool(parsed.get("caravan_present", main.caravan_present))
	main.caravan_visit_timer = float(parsed.get("caravan_visit_timer", main.caravan_visit_timer))
	main.caravan_arrival_timer = float(parsed.get("caravan_arrival_timer", main.caravan_arrival_timer))
	main.market_day_active = bool(parsed.get("market_day_active", main.market_day_active))
	main.last_market_day = int(parsed.get("last_market_day", main.last_market_day))
	main.tutorial_step = int(parsed.get("tutorial_step", 0))
	# T-052: old saves have no quest_index; the chain then starts at the first task.
	main.quest_index = maxi(int(parsed.get("quest_index", 0)), 0)
	main.tutorial_skipped = bool(parsed.get("tutorial_skipped", false))
	main.weather = str(parsed.get("weather", "clear"))
	main.inn_level = clampi(int(parsed.get("inn_level", 1)), 1, main.INN_MAX_LEVEL)
	if parsed.has("inn_rooms"):
		main.inn_rooms = clampi(int(parsed.get("inn_rooms", main.inn_level + 1)), 1, main.INN_MAX_ROOMS)
	else:
		main.inn_rooms = clampi(main.inn_level + 1, 1, main.INN_MAX_ROOMS)
	main.inn_occupied = clampi(int(parsed.get("inn_occupied", 0)), 0, main.inn_rooms)
	main.inn_last_reset_day = int(parsed.get("inn_last_reset_day", 1))
	# T-053: the day this save was made, used below for records with no joined_day.
	var load_day: int = int(parsed.get("time_day", main._get_today()))
	main.residents = []
	if parsed.has("residents") and parsed["residents"] is Array:
		for e in parsed["residents"]:
			if e is Dictionary:
				var rec: Dictionary = e.duplicate()
				if not rec.has("age"):
					rec["age"] = "adult"
				# T-053: an old save has no joined_day. Start the need clock today so
				# residents do not gain every new need at once.
				if not rec.has("joined_day"):
					rec["joined_day"] = load_day
				main.residents.append(rec)
	main.next_resident_id = int(parsed.get("next_resident_id", 1))
	if main.next_resident_id < 1:
		main.next_resident_id = 1
	main.resident_needs_food = int(parsed.get("resident_needs_food", 0))
	main.resident_needs_drink = int(parsed.get("resident_needs_drink", 0))
	main.clear_resident_entities()
	main.clear_passerbys()
	if parsed.has("resident_entities") and parsed["resident_entities"] is Array:
		for e in parsed["resident_entities"]:
			if e is Dictionary:
				main.spawn_resident_entity(Vector2(float(e.get("x", 0)), float(e.get("z", e.get("y", 0)))), 2, int(e.get("id", -1)))
	main.values.value_military = float(parsed.get("value_military", 0.0))
	main.values.value_wealth = float(parsed.get("value_wealth", 0.0))
	main.values.value_science = float(parsed.get("value_science", 0.0))
	main.values.value_culture = float(parsed.get("value_culture", 0.0))
	main.values.value_nature = float(parsed.get("value_nature", 0.0))
	main.values.value_faith = float(parsed.get("value_faith", 0.0))
	var ts = main._get_time()
	if ts != null:
		ts.hour = float(parsed.get("time_hour", 8.0))
		ts.day = int(parsed.get("time_day", 1))
		ts.speed = float(parsed.get("speed", 1.0))
		ts.paused = bool(parsed.get("paused", false))
	main.money = int(parsed.get("money", main.money))
	main.population = int(parsed.get("population", main.population))
	main.happiness = float(parsed.get("happiness", main.happiness))
	main.total_income = int(parsed.get("total_income", main.total_income))
	main.total_expenses = int(parsed.get("total_expenses", main.total_expenses))
	main.researched = []
	if parsed.has("researched") and parsed["researched"] is Array:
		for t in parsed["researched"]:
			if main.TECHS.has(str(t)):
				main.researched.append(str(t))
	main.current_research = str(parsed.get("current_research", ""))
	if main.current_research != "" and not main.TECHS.has(main.current_research):
		main.current_research = ""
	main.research_hours_left = float(parsed.get("research_hours_left", 0.0))
	# T-068: restore the daily event log. Old saves load an empty log.
	main.day_log = []
	if parsed.has("day_log") and parsed["day_log"] is Array:
		for e in parsed["day_log"]:
			if not (e is Dictionary):
				continue
			var evs: Array = []
			if e.get("events") is Array:
				for x in e["events"]:
					evs.append(str(x))
			main.day_log.append({"day": int(e.get("day", 0)), "income": int(e.get("income", 0)), "expenses": int(e.get("expenses", 0)), "net": int(e.get("net", 0)), "events": evs})
	main.day_events = []
	if parsed.has("day_events") and parsed["day_events"] is Array:
		for x in parsed["day_events"]:
			main.day_events.append(str(x))
	if ts != null:
		main._day_log_day = int(ts.day)
	else:
		main._day_log_day = int(parsed.get("day_log_day", 1))
	main._day_log_income_mark = int(parsed.get("day_log_income_mark", main.total_income))
	main._day_log_expense_mark = int(parsed.get("day_log_expense_mark", main.total_expenses))
	main.current_slot = clampi(int(parsed.get("slot", slot)), 0, main.SAVE_SLOT_COUNT - 1)
	if main.micro_view_active:
		main.exit_micro_view()
	main.micro_view_active = false
	main.micro_view_cell = Vector2i(-1, -1)
	main.micro_note = ""
	var cam = main._get_camera()
	if cam != null:
		if parsed.has("camera") and parsed["camera"] is Dictionary and (parsed["camera"] as Dictionary).size() > 0 and cam.has_method("apply_save_state"):
			cam.apply_save_state(parsed["camera"])
		elif cam.has_method("reset_to_default"):
			cam.reset_to_default()
	return true
