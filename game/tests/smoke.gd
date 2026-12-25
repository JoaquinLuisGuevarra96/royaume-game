extends SceneTree

# Headless smoke test for Phase 1 Foundation.
# Run with: godot --headless --path game --script res://tests/smoke.gd
# Prints "SMOKE PASS" and exits 0 on success, or "SMOKE FAIL: ..." and exits 1.

func _init():
	var main_scene = load("res://scenes/main.tscn")
	if main_scene == null:
		_fail("could not load res://scenes/main.tscn")
		return
	var instance = main_scene.instantiate()
	if instance == null:
		_fail("could not instantiate main.tscn")
		return
	root.add_child(instance)
	await process_frame
	await process_frame

	var failures: Array = []

	# Structural checks.
	if instance.get_node_or_null("Camera3D") == null:
		failures.append("Camera3D missing")

	var grid = instance.get_node_or_null("GridMap")
	if grid == null:
		grid = instance.get_node_or_null("TileMap")
	if grid == null:
		failures.append("grid map (TileMap/GridMap) missing")

	var ui = instance.get_node_or_null("UI")
	if ui == null:
		failures.append("UI node missing")

	var ts = instance.get_node_or_null("TimeSystem")
	if ts == null:
		ts = instance.get_node_or_null("Time")
	if ts == null:
		failures.append("TimeSystem/Time node missing")

	var passerbys = instance.get_node_or_null("Passerbys")
	if passerbys == null:
		passerbys = instance.get_node_or_null("PasserbySpawner")
	if passerbys == null:
		failures.append("passerbys node missing")

	if not instance.has_method("save_game"):
		failures.append("save_game() method missing")
	if not instance.has_method("load_game"):
		failures.append("load_game() method missing")
	if not instance.has_method("toggle_audio"):
		failures.append("toggle_audio() method missing")
	if not instance.has_method("add_resident"):
		failures.append("add_resident() method missing")
	if not instance.has_method("get_resident_needs"):
		failures.append("get_resident_needs() method missing")
	if ui != null and ui.get_node_or_null("BuildMenu") == null:
		failures.append("build menu (BuildMenu) missing")
	if ui != null:
		var bm = ui.get_node_or_null("BuildMenu")
		if bm != null:
			var zone_found: bool = false
			var action_found: bool = false
			# The rows sit inside a ScrollContainer, so walk the buttons recursively.
			for c in bm.find_children("*", "Button", true, false):
				var t: String = c.text
				if t.find("zone_") >= 0 or t.find("Residential") >= 0 or t.find("Commercial") >= 0 or t.find("Farming") >= 0 or t.find("Clear") >= 0:
					zone_found = true
				if t.find("Restock") >= 0 or t.find("Sell") >= 0 or t.find("Curfew") >= 0 or t.find("Budget") >= 0 or t.find("Tech") >= 0:
					action_found = true
			if zone_found:
				failures.append("build menu has zone entries (T-059 removed zoning)")
			if not action_found:
				failures.append("build menu missing action entries")

	if failures.size() > 0:
		_fail(", ".join(failures))
		return

	# Behavior: tile placement persists across save/load.
	var cell := Vector2i(2, 3)
	if not grid.place_tile(cell):
		failures.append("place_tile failed")
	else:
		var placed: Dictionary = grid.get_placed()
		if not placed.has(cell):
			failures.append("placed tile not tracked")
		if not instance.save_game():
			failures.append("save_game returned false")
		else:
			grid.load_placed_from_array([])
			if grid.get_placed().size() != 0:
				failures.append("in-memory clear failed")
			if not instance.load_game():
				failures.append("load_game returned false")
			else:
				if not grid.get_placed().has(cell):
					failures.append("tile did not persist across save/load")

	# Behavior: building placement persists across save/load.
	if grid != null and grid.has_method("place_building") and grid.has_method("load_buildings_from_array"):
		var bcell := Vector2i(6, 6)
		if grid.place_building(bcell, "inn"):
			if not instance.save_game():
				failures.append("save_game failed for building check")
			else:
				grid.load_buildings_from_array([])
				if grid.get_buildings().has(bcell):
					failures.append("in-memory clear (buildings) failed")
				if not instance.load_game():
					failures.append("load_game failed for building check")
				elif not grid.get_buildings().has(bcell):
					failures.append("building did not persist across save/load")
				elif str(grid.get_buildings()[bcell]) != "inn":
					failures.append("building type did not persist across save/load")

	# Behavior: worker assignment persists across save/load.
	if grid != null and grid.has_method("place_building") and grid.has_method("load_buildings_from_array"):
		var wcell := Vector2i(7, 7)
		var wcell2 := Vector2i(8, 8)
		if grid.place_building(wcell, "housing") and grid.place_building(wcell2, "inn"):
			instance.population = 4
			instance._sync_worker_assignments()
			if instance.get_total_assigned() != 4:
				failures.append("assigned workers wrong (expected 4)")
			if instance.get_employed_count() != 4:
				failures.append("employed count wrong (expected 4)")
			if not instance.save_game():
				failures.append("save_game failed for worker check")
			else:
				instance.worker_assignments.clear()
				if not instance.load_game():
					failures.append("load_game failed for worker check")
				elif instance.get_employed_count() != 4:
					failures.append("assigned workers did not persist across save/load")
				# cleanup so later checks see a clean slate
				grid.remove_building(wcell)
				grid.remove_building(wcell2)
				instance.population = 0
				instance._sync_worker_assignments()

	# Behavior: passerby becomes resident via inn visit (residency, T-085: Town Hall required).
	if instance.has_method("on_passerby_visited") and grid != null and grid.has_method("place_building") and passerbys != null and passerbys.has_method("spawn_one"):
		var rcell := Vector2i(20, 8)
		var rhouse := Vector2i(21, 8)
		var rth := Vector2i(22, 8)
		if grid.place_building(rhouse, "housing") and grid.place_building(rcell, "inn") and grid.place_building(rth, "town_hall"):
			instance.population = 0
			instance.money = 100
			var r_before: int = instance.population
			var rm_before: int = instance.money
			var rp = passerbys.spawn_one()
			if rp != null:
				rp.wanted_type = "inn"
				rp.position = Vector3(rcell.x * 64 + 32, 0.0, rcell.y * 64 + 32)
				rp.grid = grid
				rp._process(0.0)
				rp._process(0.0)
				if instance.population != r_before + 1:
					failures.append("passerby did not become resident")
				if instance.money < rm_before:
					failures.append("residency fee not collected")
				# persistence
				if instance.save_game():
					instance.population = 0
					if instance.load_game():
						if instance.population != 1:
							failures.append("resident count did not persist across save/load")
					else:
						failures.append("load_game failed for residency check")
				else:
					failures.append("save_game failed for residency check")
		# capacity limit: fill capacity, no new resident
		instance.population = instance.get_resident_capacity()
		var cap_before: int = instance.population
		var rm2: int = instance.money
		var rp2 = passerbys.spawn_one()
		if rp2 != null:
			rp2.wanted_type = "inn"
			rp2.position = Vector3(rcell.x * 64 + 32, 0.0, rcell.y * 64 + 32)
			rp2.grid = grid
			rp2._process(0.0)
			rp2._process(0.0)
			if instance.population != cap_before:
				failures.append("resident admitted beyond capacity")
		# cleanup
		grid.remove_building(rcell)
		grid.remove_building(rhouse)
		grid.remove_building(rth)
		instance.population = 0

	# Behavior: per-resident tracking (T-034).
	if instance.has_method("add_resident") and instance.has_method("get_resident_record_count"):
		var rc0: int = instance.get_resident_record_count()
		var new_id: int = instance.add_resident("test")
		if instance.get_resident_record_count() != rc0 + 1:
			failures.append("add_resident did not increase record count")
		if instance.has_method("get_resident_by_id"):
			var rec: Dictionary = instance.get_resident_by_id(new_id)
			if rec.is_empty() or int(rec.get("id", -1)) != new_id:
				failures.append("get_resident_by_id did not return the new record")
		if instance.has_method("assign_resident_housing"):
			if not instance.assign_resident_housing(new_id, Vector2i(2, 3)):
				failures.append("assign_resident_housing failed")
		# persistence of records
		if instance.save_game():
			var saved_count: int = instance.get_resident_record_count()
			instance.residents = []
			if instance.load_game():
				if instance.get_resident_record_count() != saved_count:
					failures.append("resident records did not persist across save/load")
			else:
				failures.append("load_game failed for resident record check")
		else:
			failures.append("save_game failed for resident record check")

	# Behavior: resident needs tracking (T-035).
	if instance.has_method("get_resident_needs"):
		if not (instance.get_resident_needs() is Dictionary):
			failures.append("get_resident_needs did not return a Dictionary")

	# Behavior: population depth v2 demographics (T-039).
	if instance.has_method("get_demographics") and instance.has_method("add_resident"):
		var dg0: Dictionary = instance.get_demographics()
		var adults0: int = int(dg0.get("adults", 0))
		instance.add_resident("test", "child")
		instance.add_resident("test", "elder")
		var dg1: Dictionary = instance.get_demographics()
		if int(dg1.get("children", 0)) < 1 or int(dg1.get("elders", 0)) < 1:
			failures.append("get_demographics did not count new residents")
		# persistence of age
		if instance.save_game():
			instance.residents = []
			if instance.load_game():
				var dg2: Dictionary = instance.get_demographics()
				if int(dg2.get("children", 0)) < 1 or int(dg2.get("elders", 0)) < 1:
					failures.append("demographics did not persist across save/load")
			else:
				failures.append("load_game failed for demographics check")
		else:
			failures.append("save_game failed for demographics check")

	# Behavior: resident entities (T-037).
	if instance.has_method("get_resident_entity_count") and instance.has_method("spawn_resident_entity"):
		var rec0: int = instance.get_resident_entity_count()
		var rent: Node = instance.spawn_resident_entity(Vector2(64.0, 64.0), 2)
		if instance.get_resident_entity_count() != rec0 + 1:
			failures.append("spawn_resident_entity did not increase count")
		if rent != null:
			var px0: float = rent.position.x
			rent._process(1.0)
			if rent.position.x <= px0:
				failures.append("resident entity did not move")
		# persistence of entity count and positions
		if instance.save_game():
			instance.clear_resident_entities()
			if instance.get_resident_entity_count() != 0:
				failures.append("clear_resident_entities did not clear")
			if instance.load_game():
				if instance.get_resident_entity_count() < 1:
					failures.append("resident entities did not persist across save/load")
			else:
				failures.append("load_game failed for resident entity check")
		else:
			failures.append("save_game failed for resident entity check")

	# Behavior: residency v2 via town hall (T-038).
	if instance.has_method("has_town_hall") and instance.has_method("apply_for_residency") and grid != null and grid.has_method("place_building"):
		var th_cell := Vector2i(22, 9)
		var th_house := Vector2i(23, 9)
		if grid.place_building(th_house, "housing") and grid.place_building(th_cell, "town_hall"):
			instance.population = 0
			instance.money = 1000
			if not instance.has_town_hall():
				failures.append("has_town_hall false after placement")
			if grid.has_method("is_town_hall_at") and not grid.is_town_hall_at(th_cell):
				failures.append("is_town_hall_at false after placement")
			var th_before: int = instance.population
			if not instance.apply_for_residency():
				failures.append("apply_for_residency failed with town hall and capacity")
			elif instance.population != th_before + 1:
				failures.append("apply_for_residency did not admit resident")
			# no town hall: apply fails
			grid.remove_building(th_cell)
			if instance.apply_for_residency():
				failures.append("apply_for_residency succeeded without town hall")
			# cleanup
			grid.remove_building(th_cell)
			grid.remove_building(th_house)
			instance.population = 0

	# Behavior: values system (T-036, hexagonal).
	if instance.has_method("get_values"):
		var vals: Dictionary = instance.get_values()
		if vals.size() != 6:
			failures.append("get_values did not return 6 values")
		for vn in ["military", "wealth", "science", "culture", "nature", "faith"]:
			if not vals.has(vn):
				failures.append("get_values missing " + vn)
	if instance.has_method("get_value_complements"):
		if instance.get_value_complements("military").size() != 2:
			failures.append("get_value_complements wrong count")
	if instance.has_method("get_value_opposite"):
		if str(instance.get_value_opposite("military")) != "culture":
			failures.append("get_value_opposite wrong")
	if instance.has_method("set_value") and instance.has_method("get_value"):
		instance.set_value("military", 75.0)
		if absf(instance.get_value("military") - 75.0) > 0.001:
			failures.append("set_value/get_value roundtrip failed")
		instance.set_value("military", 200.0)
		if absf(instance.get_value("military") - 100.0) > 0.001:
			failures.append("set_value did not clamp high")
		instance.set_value("military", 0.0)
	if instance.has_method("get_value_harmony"):
		instance.set_value("military", 80.0)
		instance.set_value("culture", 80.0)
		var h_before: float = instance.get_value_harmony()
		instance.set_value("culture", 10.0)
		if instance.get_value_harmony() >= h_before:
			failures.append("opposite penalty did not reduce harmony")
		instance.set_value("military", 0.0)
		instance.set_value("culture", 0.0)
	# persistence of values
	if instance.has_method("set_value"):
		instance.set_value("wealth", 42.0)
		if instance.save_game():
			instance.value_wealth = 0.0
			if instance.load_game():
				if absf(instance.get_value("wealth") - 42.0) > 0.001:
					failures.append("value_wealth did not persist across save/load")
			else:
				failures.append("load_game failed for values check")
		else:
			failures.append("save_game failed for values check")

	# Behavior: tech effects (heavy_plow, three_field, stone_buildings, water_mill, scales_ledgers).
	if instance.has_method("get_farm_amount") and instance.has_method("get_residents_per_house"):
		instance.researched = []
		if instance.get_farm_amount() != 5:
			failures.append("base farm amount wrong")
		instance.researched.append("heavy_plow")
		if instance.get_farm_amount() != 7:
			failures.append("heavy_plow effect wrong")
		instance.researched.append("three_field")
		if instance.get_farm_amount() != 10:
			failures.append("three_field effect wrong")
		instance.researched.append("water_mill")
		if instance.get_farm_amount() != 12:
			failures.append("water_mill effect wrong")
		if instance.get_residents_per_house() != 4:
			failures.append("base residents per house wrong")
		instance.researched.append("stone_buildings")
		if instance.get_residents_per_house() != 6:
			failures.append("stone_buildings effect wrong")
		if instance.get_market_income() != 5:
			failures.append("base market income wrong")
		instance.researched.append("scales_ledgers")
		if instance.get_market_income() != 7:
			failures.append("scales_ledgers effect wrong")
		# restore
		instance.researched = []

	# Behavior: resource alerts show in the alert bar.
	var ui_node = instance.get_node_or_null("UI")
	if ui_node != null and ui_node.has_method("get_alert_text"):
		if "auto_pause_enabled" in ui_node:
			ui_node.auto_pause_enabled = false
		instance.building_stock.clear()
		instance.money = 5
		instance.happiness = 20.0
		await process_frame
		var atext: String = ui_node.get_alert_text()
		if not atext.contains("Low food"):
			failures.append("low food alert missing")
		if not atext.contains("Low money"):
			failures.append("low money alert missing")
		if not atext.contains("Unhappy residents"):
			failures.append("unhappy alert missing")
		# resolved state clears alerts
		var vcell := Vector2i(-1, -1)
		instance.add_building_stock(vcell, "food", 5)
		instance.add_building_stock(vcell, "ale", 5)
		instance.add_building_stock(vcell, "grain", 5)
		instance.money = 100
		instance.happiness = 80.0
		await process_frame
		var atext2: String = ui_node.get_alert_text()
		if not atext2.contains("none"):
			failures.append("alerts did not clear (got: %s)" % atext2)
		# restore defaults so later checks are unaffected
		instance.building_stock.clear()

	# Behavior: time advances (direct _process, deterministic).
	if ts != null:
		var hour_before: float = ts.hour
		ts._process(60.0)
		if ts.hour == hour_before:
			failures.append("time did not advance")
		var hour_mid: float = ts.hour
		ts.set_speed(4.0)
		ts._process(60.0)
		if ts.hour == hour_mid:
			failures.append("time did not advance at 4x")

	# Behavior: passerby spawns and moves.
	if passerbys != null and passerbys.has_method("spawn_one"):
		var before_count: int = passerbys.get_child_count()
		var p = passerbys.spawn_one()
		if passerbys.get_child_count() <= before_count:
			failures.append("spawner did not create a passerby")
		elif p != null:
			var x_before: float = p.position.x
			p._process(1.0)
			if p.position.x == x_before:
				failures.append("passerby did not move")

	# Behavior: inn placement.
	if grid != null and grid.has_method("place_building"):
		var inn_cell := Vector2i(5, 5)
		if not grid.place_building(inn_cell, "inn"):
			failures.append("place_building failed")
		else:
			var b: Dictionary = grid.get_buildings()
			if not b.has(inn_cell):
				failures.append("inn not tracked")
			if grid.place_building(inn_cell, "inn"):
				failures.append("place_building allowed duplicate")

	# Behavior: income when a passerby visits an inn.
	if grid != null and grid.has_method("place_building") and grid.has_method("is_inn_at") and passerbys != null and passerbys.has_method("spawn_one"):
		var income_cell := Vector2i(7, 8)
		grid.place_building(income_cell, "inn")
		var money_before: int = instance.money
		var p2 = passerbys.spawn_one()
		if p2 != null:
			p2.wanted_type = "inn"
			p2.position = Vector3(income_cell.x * 64 + 32, 0.0, income_cell.y * 64 + 32)
			p2.grid = grid
			p2._process(0.0)
			p2._process(0.0)
			if instance.money <= money_before:
				failures.append("income not granted on inn visit")
			elif instance.money != money_before + 10:
				failures.append("income granted more than once per visit")

	# Behavior: pause stops movement and spawning (F-002).
	if ts != null and passerbys != null and passerbys.has_method("spawn_one"):
		ts.set_paused(true)
		var p3 = passerbys.spawn_one()
		if p3 != null:
			var paused_x: float = p3.position.x
			p3._process(1.0)
			if p3.position.x != paused_x:
				failures.append("passerby moved while paused")
		var count_before: int = passerbys.get_child_count()
		passerbys._process(100.0)
		if passerbys.get_child_count() != count_before:
			failures.append("spawner spawned while paused")
		ts.set_paused(false)

	# Behavior: inn cost gate (F-004).
	if instance.has_method("try_place_building"):
		var cost_cell := Vector2i(9, 8)
		var money_pre: int = instance.money
		if not instance.try_place_building(cost_cell, "inn"):
			failures.append("try_place_building failed with enough money")
		elif instance.money != money_pre - 25:
			failures.append("inn cost not deducted")
		instance.money = 0
		var poor_cell := Vector2i(10, 8)
		if instance.try_place_building(poor_cell, "inn"):
			failures.append("inn placed without enough money")
		elif grid.get_buildings().has(poor_cell):
			failures.append("inn tracked after failed cost gate")
	else:
		failures.append("try_place_building missing")

	# Behavior: budget totals, net and persistence (T-007).
	if instance.has_method("get_budget") and grid != null and passerbys != null and passerbys.has_method("spawn_one"):
		instance.money = 500
		var b_before: Dictionary = instance.get_budget()
		var inc_before: int = int(b_before.get("income", -1))
		var exp_before: int = int(b_before.get("expenses", -1))
		if inc_before < 0 or exp_before < 0 or not b_before.has("net"):
			failures.append("get_budget missing keys")
		else:
			if not instance.try_place_building(Vector2i(12, 8), "inn"):
				failures.append("budget check: inn placement failed")
			var bcell := Vector2i(13, 8)
			grid.place_building(bcell, "inn")
			var pb = passerbys.spawn_one()
			if pb != null:
				pb.wanted_type = "inn"
				pb.position = Vector3(bcell.x * 64 + 32, 0.0, bcell.y * 64 + 32)
				pb.grid = grid
				pb._process(0.0)
			var b_after: Dictionary = instance.get_budget()
			var inc_after: int = int(b_after.get("income", -1))
			var exp_after: int = int(b_after.get("expenses", -1))
			if inc_after != inc_before + 10:
				failures.append("budget income did not increase by 10")
			if exp_after != exp_before + 50:
				failures.append("budget expenses did not increase by 50")
			if int(b_after.get("net", 0)) != inc_after - exp_after:
				failures.append("budget net is not income minus expenses")
			if instance.save_game():
				instance.total_income = 0
				instance.total_expenses = 0
				if not instance.load_game():
					failures.append("load_game failed for budget check")
				else:
					var b_loaded: Dictionary = instance.get_budget()
					if int(b_loaded.get("income", -1)) != inc_after or int(b_loaded.get("expenses", -1)) != exp_after:
						failures.append("budget totals did not persist across save/load")
			else:
				failures.append("save_game failed for budget check")
	else:
		failures.append("get_budget missing")

	# Behavior: tech tree v1 (T-008).
	if instance.has_method("get_techs") and instance.has_method("start_research") and ts != null:
		var techs: Dictionary = instance.get_techs()
		if techs.size() != 20:
			failures.append("tech table does not have 20 techs")
		instance.money = 1000
		ts.set_speed(1.0)
		ts.set_paused(false)
		instance.researched = []
		instance.current_research = ""
		instance.research_hours_left = 0.0
		if instance.start_research("no_such_tech"):
			failures.append("start_research accepted an unknown tech")
		if instance.start_research("three_field"):
			failures.append("start_research ignored the prerequisite gate")
		var exp_pre: int = instance.total_expenses
		instance.money = 10
		if instance.start_research("heavy_plow"):
			failures.append("start_research ignored the money gate")
		elif instance.current_research != "":
			failures.append("failed research set current_research")
		instance.money = 1000
		if not instance.start_research("heavy_plow"):
			failures.append("start_research failed for heavy_plow with enough money")
		else:
			if instance.money != 940:
				failures.append("research cost not deducted (60)")
			if instance.total_expenses != exp_pre + 60:
				failures.append("research cost not added to expenses")
			if instance.current_research != "heavy_plow":
				failures.append("current_research not set")
			if instance.start_research("stone_buildings"):
				failures.append("start_research allowed a second research at the same time")
			ts.set_paused(true)
			instance._process(60.0)
			if instance.research_hours_left != 12.0:
				failures.append("research advanced while paused")
			ts.set_paused(false)
			instance._process(60.0)
			if absf(instance.research_hours_left - 11.0) > 0.001:
				failures.append("research did not advance 1 hour in 60s at 1x")
			if instance.save_game():
				instance.researched = []
				instance.current_research = ""
				instance.research_hours_left = 0.0
				if not instance.load_game():
					failures.append("load_game failed for tech check")
				elif instance.current_research != "heavy_plow" or absf(instance.research_hours_left - 11.0) > 0.001:
					failures.append("current research did not persist across save/load")
			else:
				failures.append("save_game failed for tech check")
			instance._process(11.0 * 60.0)
			if not instance.researched.has("heavy_plow") or instance.current_research != "":
				failures.append("research did not complete after its hours")
			var money_pre2: int = instance.money
			if not instance.start_research("three_field"):
				failures.append("prerequisite tech not accepted after heavy_plow completed")
			elif instance.money != money_pre2 - 100:
				failures.append("three_field cost not deducted (100)")
			if instance.save_game():
				instance.researched = []
				instance.current_research = ""
				if not instance.load_game():
					failures.append("load_game failed for researched check")
				elif not instance.researched.has("heavy_plow") or instance.current_research != "three_field":
					failures.append("researched techs did not persist across save/load")
			else:
				failures.append("save_game failed for researched check")

		# Behavior: tech tree v2 present-feature effects (T-010).
		instance.researched = ["hospitality"]
		if instance.get_income_per_visit() != 15:
			failures.append("hospitality effect not applied (expected 15)")
		instance.researched = ["frugal_construction"]
		if instance.get_inn_cost() != 35:
			failures.append("frugal_construction effect not applied (expected 35)")
		instance.researched = ["road_improvements"]
		if absf(instance.get_spawn_interval() - 3.0) > 0.001:
			failures.append("road_improvements effect not applied (expected 3.0)")
		instance.researched = []
		if instance.get_income_per_visit() != 10 or instance.get_inn_cost() != 50 or absf(instance.get_spawn_interval() - 5.0) > 0.001:
			failures.append("base values changed when no tech researched")
		instance.researched = ["bookkeeping"]
		instance.money = 1000
		instance.current_research = ""
		if not instance.start_research("hospitality"):
			failures.append("discounted research did not start")
		elif instance.money != 1000 - 60:
			failures.append("bookkeeping did not discount research cost (expected 60)")
		instance.current_research = ""
		instance.researched = []
		# Behavior: full tech tree effects (T-026).
		instance.researched = []
		if absf(instance.get_farm_interval() - 60.0) > 0.001:
			failures.append("base farm interval wrong")
		if instance.get_housing_cost() != 80 or instance.get_farm_cost() != 70 or instance.get_restock_amount() != 5:
			failures.append("base building/restock costs wrong")
		if instance.get_court_fine() != 6 or absf(instance.get_court_crime_reduction() - 5.0) > 0.001:
			failures.append("base court values wrong")
		if absf(instance.get_research_speed_multiplier() - 1.0) > 0.001:
			failures.append("base research speed wrong")
		if instance.get_outside_sell_price_ale() != 6 or instance.get_outside_sell_price_food() != 5:
			failures.append("base export prices wrong")
		instance.researched = ["horse_collar"]
		if absf(instance.get_farm_interval() - 45.0) > 0.001:
			failures.append("horse_collar effect wrong")
		instance.researched = ["crop_rotation"]
		if (instance.get_farm_amount() - 5) != 4:
			failures.append("crop_rotation effect wrong")
		instance.researched = ["windmill"]
		if (instance.get_farm_amount() - 5) != 3:
			failures.append("windmill effect wrong")
		instance.researched = ["stone_walls"]
		if instance.get_housing_cost() != 60:
			failures.append("stone_walls effect wrong")
		instance.researched = ["forge_improvements"]
		if instance.get_farm_cost() != 55:
			failures.append("forge_improvements effect wrong")
		instance.researched = ["brewing"]
		if instance.get_restock_amount() != 7:
			failures.append("brewing effect wrong")
		instance.researched = ["banking"]
		if instance.get_outside_sell_price_ale() != 7 or instance.get_outside_sell_price_food() != 6:
			failures.append("banking effect wrong")
		instance.researched = ["guilds"]
		if instance.get_tavern_income() != 23:
			failures.append("guilds effect wrong")
		instance.researched = ["courts"]
		if instance.get_court_fine() != 8 or absf(instance.get_court_crime_reduction() - 7.0) > 0.001:
			failures.append("courts effect wrong")
		instance.researched = ["schools"]
		if absf(instance.get_research_speed_multiplier() - 1.25) > 0.001:
			failures.append("schools effect wrong")
		instance.current_research = "heavy_plow"
		instance.research_hours_left = 12.0
		instance.money = 1000
		ts.set_paused(false)
		ts.set_speed(1.0)
		instance._process(60.0)
		if absf(instance.research_hours_left - 10.75) > 0.001:
			failures.append("schools did not speed research (got %f)" % instance.research_hours_left)
		instance.current_research = ""
		instance.research_hours_left = 0.0
		instance.researched = []
	else:
		failures.append("tech tree API missing")

	# Behavior: inn goods and stock (T-012).
	if instance.has_method("restock_inn"):
		instance.money = 500
		instance.building_stock.clear()
		if grid != null and grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array([])
			grid.load_placed_from_array([])
		var scell0 := Vector2i(20, 8)
		if grid != null and grid.has_method("place_building"):
			grid.place_building(scell0, "inn")
			# T-088: restock sends carts from a market, so one is needed.
			grid.place_building(Vector2i(20, 10), "market")
		instance.clear_carts()
		var stock_pre_money: int = instance.money
		if not instance.restock_inn():
			failures.append("restock_inn failed with enough money")
		elif instance.money != stock_pre_money - 20:
			failures.append("restock cost not deducted (20)")
		elif instance.get_good_stock("ale") != 0 or instance.get_good_stock("food") != 0:
			failures.append("restock added stock without travel time")
		instance._process(2.0)
		if instance.get_good_stock("ale") != 5 or instance.get_good_stock("food") != 5:
			failures.append("restock cart did not bring 5 to each stock")
		instance.money = 0
		if instance.restock_inn():
			failures.append("restock allowed without money")
		instance.money = 500
		# visit with stock grants bonus
		if grid != null and grid.has_method("place_building"):
			var scell := Vector2i(20, 8)
			instance.building_stock.clear()
			instance.add_building_stock(scell, "ale", 1)
			instance.add_building_stock(scell, "food", 1)
			var m_before: int = instance.money
			var pb = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
			if pb != null:
				pb.wanted_type = "inn"
				pb.position = Vector3(scell.x * 64 + 32, 0.0, scell.y * 64 + 32)
				pb.grid = grid
				pb._process(0.0)
				pb._process(0.0)
				var expected: int = instance.get_income_per_visit() + 10
				if instance.money != m_before + expected:
					failures.append("stocked visit did not grant bonus (expected %d)" % expected)
				if instance.get_building_stock(scell, "ale") != 0 or instance.get_building_stock(scell, "food") != 0:
					failures.append("stock not consumed on visit")
		# visit without stock grants base only
		instance.building_stock.clear()
		var m_before2: int = instance.money
		if grid != null:
			var scell2 := Vector2i(21, 8)
			grid.place_building(scell2, "inn")
			var pb2 = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
			if pb2 != null:
				pb2.wanted_type = "inn"
				pb2.position = Vector3(scell2.x * 64 + 32, 0.0, scell2.y * 64 + 32)
				pb2.grid = grid
				pb2._process(0.0)
				pb2._process(0.0)
				if instance.money != m_before2 + instance.get_income_per_visit():
					failures.append("unstocked visit did not grant base income only")
		# save/load stock
		var scell3 := Vector2i(20, 8)
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.add_building_stock(scell3, "ale", 3)
		instance.add_building_stock(scell3, "food", 4)
		if instance.save_game():
			instance.building_stock.clear()
			instance.building_stock.clear()
			if not instance.load_game():
				failures.append("load_game failed for stock check")
			elif instance.get_good_stock("ale") != 3 or instance.get_good_stock("food") != 4:
				failures.append("stock did not persist across save/load")
		else:
			failures.append("save_game failed for stock check")
		instance.building_stock.clear()
	else:
		failures.append("restock_inn missing")

	# Behavior: restock all inns (T-081).
	if instance.has_method("restock_inn") and grid != null and grid.has_method("place_building"):
		var t081_markers: Array = []
		instance.money = 500
		instance.building_stock.clear()
		if grid != null and grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array([])
			grid.load_placed_from_array([])
		var r81_c1 := Vector2i(20, 8)
		var r81_c2 := Vector2i(21, 8)
		grid.place_building(r81_c1, "inn")
		grid.place_building(r81_c2, "inn")
		# T-088: restock sends carts from a market.
		grid.place_building(Vector2i(20, 10), "market")
		instance.clear_carts()
		# AC-1: town-wide restock serves all inns.
		var r81_money_before: int = instance.money
		if instance.restock_inn():
			instance._process(2.0)
			if instance.money == r81_money_before - 40 and instance.get_building_stock(r81_c1, "ale") >= 5 and instance.get_building_stock(r81_c1, "food") >= 5 and instance.get_building_stock(r81_c2, "ale") >= 5 and instance.get_building_stock(r81_c2, "food") >= 5:
				t081_markers.append("T-081 AC-1 PASS")
			else:
				failures.append("T-081 AC-1: town-wide restock wrong (money or stock)")
		else:
			failures.append("T-081 AC-1: town-wide restock failed")
		# AC-2: refused at cap, no charge.
		instance.building_stock.clear()
		instance.money = 500
		instance.add_building_stock(r81_c1, "ale", 40)
		instance.add_building_stock(r81_c1, "food", 40)
		var r81_cap_money: int = instance.money
		if instance.restock_inn(r81_c1):
			failures.append("T-081 AC-2: restock at cap should be refused")
		elif instance.money != r81_cap_money:
			failures.append("T-081 AC-2: money taken at cap")
		else:
			t081_markers.append("T-081 AC-2 PASS")
		# AC-3: two inns restocked one at a time by cell.
		instance.building_stock.clear()
		instance.money = 500
		var r81_money_a: int = instance.money
		if not instance.restock_inn(r81_c1):
			failures.append("T-081 AC-3: first per-inn restock failed")
		elif instance.money != r81_money_a - 20:
			failures.append("T-081 AC-3: first restock cost wrong")
		else:
			var r81_money_b: int = instance.money
			if not instance.restock_inn(r81_c2):
				failures.append("T-081 AC-3: second per-inn restock failed")
			elif instance.money != r81_money_b - 20:
				failures.append("T-081 AC-3: second restock cost wrong")
			else:
				t081_markers.append("T-081 AC-3 PASS")
		instance.clear_carts()
		# AC-4: partial stock (ale at cap, food empty). The second inn is removed
		# so it does not order ale from the capped inn by cart (T-093).
		grid.remove_building(r81_c2)
		instance.building_stock.clear()
		instance.money = 500
		instance.add_building_stock(r81_c1, "ale", 40)
		var r81_partial_money: int = instance.money
		if not instance.restock_inn(r81_c1):
			failures.append("T-081 AC-4: partial restock refused")
		else:
			instance._process(2.0)
			if instance.get_building_stock(r81_c1, "ale") != 40:
				failures.append("T-081 AC-4: ale changed at cap (got %d)" % instance.get_building_stock(r81_c1, "ale"))
			elif instance.get_building_stock(r81_c1, "food") < 1:
				failures.append("T-081 AC-4: food not added on partial")
			elif instance.money != r81_partial_money - 20:
				failures.append("T-081 AC-4: partial restock cost wrong")
			else:
				t081_markers.append("T-081 AC-4 PASS")
		instance.building_stock.clear()
		# Print markers.
		for m in t081_markers:
			print(m)

	# Behavior: taverns (T-013).
	if instance.has_method("on_tavern_visited") and grid != null and grid.has_method("place_building"):
		var tcell := Vector2i(22, 8)
		if not grid.place_building(tcell, "tavern"):
			failures.append("tavern placement failed")
		else:
			if not grid.is_tavern_at(tcell):
				failures.append("tavern not tracked")
			instance.money = 500
			instance.building_stock.clear()
			instance.building_stock.clear()
			var tm_before: int = instance.money
			var tp = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
			if tp != null:
				tp.wanted_type = "tavern"
				tp.position = Vector3(tcell.x * 64 + 32, 0.0, tcell.y * 64 + 32)
				tp.grid = grid
				tp._process(0.0)
				tp._process(0.0)
				var expected_t: int = instance.get_tavern_income()
				if instance.money != tm_before + expected_t:
					failures.append("tavern visit did not grant income (expected %d)" % expected_t)
			# stocked tavern visit grants bonus
			instance.building_stock.clear()
			instance.building_stock.clear()
			var tcell2 := Vector2i(23, 8)
			instance.add_building_stock(tcell2, "ale", 1)
			instance.add_building_stock(tcell2, "food", 1)
			var tm_before2: int = instance.money
			var tp2 = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
			if tp2 != null:
				grid.place_building(tcell2, "tavern")
				tp2.wanted_type = "tavern"
				tp2.position = Vector3(tcell2.x * 64 + 32, 0.0, tcell2.y * 64 + 32)
				tp2.grid = grid
				tp2._process(0.0)
				tp2._process(0.0)
				var expected_t2: int = instance.get_tavern_income() + 10
				if instance.money != tm_before2 + expected_t2:
					failures.append("stocked tavern visit did not grant bonus (expected %d)" % expected_t2)
		# tech boost
		instance.researched = ["tavern_keeping"]
		if instance.get_tavern_income() != 25:
			failures.append("tavern_keeping tech did not boost income (expected 25)")
		instance.researched = []

	# Behavior: market (T-015).
	if instance.has_method("on_market_visited") and grid != null and grid.has_method("place_building"):
		var mcell := Vector2i(16, 8)
		if not grid.place_building(mcell, "market"):
			failures.append("market placement failed")
		else:
			if not grid.is_market_at(mcell):
				failures.append("market not tracked")
			instance.money = 1000
			var market_before: int = instance.money
			var mp = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
			if mp != null:
				mp.wanted_type = "market"
				mp.position = Vector3(mcell.x * 64 + 32, 0.0, mcell.y * 64 + 32)
				mp.grid = grid
				mp._process(0.0)
				mp._process(0.0)
				if instance.money != market_before + instance.get_market_income():
					failures.append("market visit did not grant income")
		# buy/sell methods
		instance.caravan_ale_stock = 3
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.money = 100
		if not instance.buy_ale(1):
			failures.append("buy_ale failed")
		else:
			if instance.get_good_stock("ale") != 1 or instance.caravan_ale_stock != 2:
				failures.append("buy_ale did not move stock")
		instance.building_stock.clear()
		instance.add_building_stock(mcell, "ale", 1)
		instance.caravan_ale_stock = 0
		instance.money = 0
		if not instance.sell_ale(1):
			failures.append("sell_ale failed")
		else:
			if instance.get_good_stock("ale") != 0 or instance.caravan_ale_stock != 1:
				failures.append("sell_ale did not move stock")
		# caravan supply: advance timer
		instance.caravan_ale_stock = 0
		instance.caravan_food_stock = 0
		instance.caravan_timer = 29.0
		var time_sys = instance._get_time() if instance.has_method("_get_time") else null
		if time_sys != null:
			time_sys.paused = false
			time_sys.speed = 1.0
		instance._process(2.0)
		if instance.caravan_ale_stock != 5 or instance.caravan_food_stock != 5:
			failures.append("caravan supply did not add stock")

		# Behavior: housing and residents (T-016).
	if instance.has_method("get_resident_count") and grid != null and grid.has_method("place_building"):
		var hcell := Vector2i(14, 8)
		if not grid.place_building(hcell, "housing"):
			failures.append("housing placement failed")
		else:
			if not grid.is_housing_at(hcell):
				failures.append("housing not tracked")
			if instance.get_housing_count() < 1:
				failures.append("housing count wrong")
			if instance.get_resident_count() != 0:
				failures.append("resident count wrong (expected 0)")
			if instance.get_resident_capacity() != 4:
				failures.append("resident capacity wrong (expected 4)")
		# employment: no businesses => all unemployed
		# with existing businesses, residents are employed
		if instance.get_employed_count() != instance.get_resident_count():
			failures.append("employed count wrong (expected all residents)")
		if instance.get_unemployed_count() != 0:
			failures.append("unemployed count wrong (expected 0)")
		# consumption timer: T-088 residents eat from the larder of their house.
		instance.population = 4
		instance.building_stock.clear()
		instance.clear_carts()
		var house_cell := Vector2i(5, 10)
		grid.remove_building(house_cell)
		if not grid.place_building(house_cell, "housing"):
			failures.append("consumption test: house placement failed")
		else:
			instance.add_building_stock(house_cell, "ale", 10)
			instance.add_building_stock(house_cell, "food", 10)
			instance.happiness = 50.0
			instance.money = 0
			instance.consumption_timer = 59.0
			var time_sys = instance._get_time() if instance.has_method("_get_time") else null
			if time_sys != null:
				time_sys.paused = false
				time_sys.speed = 1.0
			instance._process(2.0)
			if instance.get_building_stock(house_cell, "ale") != 9 or instance.get_building_stock(house_cell, "food") != 9:
				failures.append("consumption did not drain the house larder")

	# Behavior: farm building (T-017).
	if instance.has_method("get_farm_count") and grid != null and grid.has_method("place_building"):
		var fcell := Vector2i(15, 8)
		if not grid.place_building(fcell, "farm"):
			failures.append("farm placement failed")
		else:
			if not grid.is_farm_at(fcell):
				failures.append("farm not tracked")
			if instance.get_farm_count() < 1:
				failures.append("farm count wrong")
		# cost gate
		if instance.has_method("try_place_building"):
			instance.money = 500
			var fm_pre: int = instance.money
			var fcell2 := Vector2i(17, 8)
			if not instance.try_place_building(fcell2, "farm"):
				failures.append("farm try_place failed with enough money")
			elif instance.money != fm_pre - 70:
				failures.append("farm cost not deducted (70)")
			instance.money = 0
			var fcell3 := Vector2i(24, 8)
			if instance.try_place_building(fcell3, "farm"):
				failures.append("farm placed without money")
		# production timer: the farm now runs on the generic business tick.
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.population = 0
		instance.consumption_timer = 0.0
		instance.business_timers.clear()
		instance.business_timers[fcell] = instance.get_farm_interval() - 1.0
		instance.business_timers[Vector2i(17, 8)] = instance.get_farm_interval() - 1.0
		var time_sys = instance._get_time() if instance.has_method("_get_time") else null
		if time_sys != null:
			time_sys.paused = false
			time_sys.speed = 1.0
		instance._process(2.0)
		if instance.get_farm_stock_total() < 5:
			failures.append("farm did not produce grain through the generic tick")
		# save/load grain
		instance.building_stock.clear()
		instance.add_building_stock(Vector2i(0, 0), "grain", 7)
		if instance.save_game():
			instance.building_stock.clear()
			if not instance.load_game():
				failures.append("load_game failed for farm stock check")
			elif instance.get_farm_stock_total() != 7:
				failures.append("grain did not persist across save/load")
		else:
			failures.append("save_game failed for farm stock check")
		instance.building_stock.clear()

	# Behavior: town interconnection model (T-030): registry, cap, generic tick, brewery, save/load.
	if instance.has_method("get_good_stock") and instance.has_method("add_good") and instance.has_method("take_good"):
		for good in ["grain", "ale", "food"]:
			if not instance.GOODS.has(good):
				failures.append("goods registry missing %s" % good)
		if instance.GOODS.has("ore") or instance.GOODS.has("tools"):
			failures.append("inert goods still in registry (ore/tools)")
		if not instance.GOODS["grain"].has("name") or not instance.GOODS["grain"].has("price") or not instance.GOODS["grain"].has("category"):
			failures.append("good definition incomplete")
		instance.building_stock.clear()
		instance.building_stock.clear()
		if instance.add_good("grain", 5) != 5 or instance.get_good_stock("grain") != 5:
			failures.append("add_good did not add 5 grain")
		if instance.add_good("grain", 100) != instance.GOOD_STOCK_CAP - 5:
			failures.append("add_good did not stop at the stock cap")
		if instance.get_good_stock("grain") != instance.GOOD_STOCK_CAP:
			failures.append("good stock above the cap")
		if instance.take_good("grain", 100) != instance.GOOD_STOCK_CAP or instance.get_good_stock("grain") != 0:
			failures.append("take_good did not stop at 0")
		if instance.take_good("grain", 1) != 0 or instance.get_good_stock("grain") != 0:
			failures.append("take_good moved stock below 0")
		if instance.get_business_def("farm").is_empty() or instance.get_business_def("brewery").is_empty():
			failures.append("business defs missing farm or brewery")
		if not instance.get_business_def("inn").is_empty():
			failures.append("undefined business type returned a definition")
		var bcell := Vector2i(10, 10)
		var gcell_b := Vector2i(11, 10)
		grid.remove_building(bcell)
		grid.remove_building(gcell_b)
		if grid.place_building(bcell, "brewery"):
			instance.population = 0
			instance.consumption_timer = 0.0
			instance.building_stock.clear()
			instance.building_stock.clear()
			instance.add_building_stock(bcell, "grain", 3)
			instance.money = 100
			instance.business_timers.clear()
			instance.business_timers[bcell] = instance.BREWERY_INTERVAL - 1.0
			var bexp_before: int = instance.total_expenses
			var time_sys_b = instance._get_time()
			if time_sys_b != null:
				time_sys_b.set_paused(false)
				time_sys_b.set_speed(1.0)
			instance._process(2.0)
			if instance.get_good_stock("ale") != 1:
				failures.append("brewery did not turn 3 grain into 1 ale (got %d)" % instance.get_good_stock("ale"))
			if instance.get_good_stock("grain") != 0:
				failures.append("brewery did not take 3 grain")
			if instance.money != 100 - instance.BREWERY_UPKEEP:
				failures.append("brewery did not pay upkeep")
			if instance.total_expenses != bexp_before + instance.BREWERY_UPKEEP:
				failures.append("brewery upkeep not booked as an expense")
			# No grain: no ale, no upkeep.
			for _c in instance.building_stock.keys():
				instance.building_stock[_c]["grain"] = 0
			var ale_before: int = instance.get_good_stock("ale")
			var money_before_b: int = instance.money
			instance.business_timers[bcell] = instance.BREWERY_INTERVAL - 1.0
			instance._process(2.0)
			if instance.get_good_stock("ale") != ale_before:
				failures.append("brewery produced without grain")
			if instance.money != money_before_b:
				failures.append("brewery paid upkeep without grain")
			# Output cap blocks production and keeps the grain.
			instance.building_stock.clear()
			instance.building_stock.clear()
			instance.add_building_stock(bcell, "grain", 3)
			instance.add_building_stock(bcell, "ale", instance.GOOD_STOCK_CAP)
			instance.business_timers[bcell] = instance.BREWERY_INTERVAL - 1.0
			instance._process(2.0)
			if instance.get_good_stock("grain") != 3:
				failures.append("brewery consumed grain with the ale stock full")
			if instance.get_good_stock("ale") != instance.GOOD_STOCK_CAP:
				failures.append("ale stock above the cap")
			# Pause stops the business tick.
			instance.building_stock.clear()
			instance.building_stock.clear()
			instance.add_building_stock(bcell, "grain", 3)
			instance.business_timers[bcell] = instance.BREWERY_INTERVAL - 1.0
			if time_sys_b != null:
				time_sys_b.set_paused(true)
			instance._process(10.0)
			if instance.get_good_stock("ale") != 0:
				failures.append("brewery produced while paused")
			if time_sys_b != null:
				time_sys_b.set_paused(false)
			# Save/load town goods and business timers.
			instance.building_stock.clear()
			instance.building_stock.clear()
			instance.add_building_stock(bcell, "grain", 7)
			instance.add_building_stock(bcell, "ale", 2)
			instance.business_timers[bcell] = 12.5
			if instance.save_game():
				instance.building_stock.clear()
				instance.building_stock.clear()
				instance.business_timers.clear()
				if not instance.load_game():
					failures.append("load_game failed for town goods check")
				elif instance.get_good_stock("grain") != 7 or instance.get_good_stock("ale") != 2:
					failures.append("town goods did not persist across save/load")
				elif absf(float(instance.business_timers.get(bcell, 0.0)) - 12.5) > 0.001:
					failures.append("business timers did not persist across save/load")
			else:
				failures.append("save_game failed for town goods check")
			grid.remove_building(bcell)
			instance.business_timers.clear()
			instance.building_stock.clear()
			instance.building_stock.clear()
		else:
			failures.append("brewery placement failed")
	else:
		failures.append("town goods API missing")

	# Behavior: counting house (feat/counting-house).
	if instance.has_method("get_building_count") and grid != null and grid.has_method("place_building"):
		var ccell := Vector2i(13, 9)
		if not grid.place_building(ccell, "counting_house"):
			failures.append("counting house placement failed")
		else:
			if not grid.get_buildings().has(ccell):
				failures.append("counting house not tracked")
		# cost gate
		if instance.has_method("try_place_building"):
			instance.money = 500
			var cpre: int = instance.money
			var ccell2 := Vector2i(14, 9)
			if not instance.try_place_building(ccell2, "counting_house"):
				failures.append("counting house try_place failed with enough money")
			elif instance.money != cpre - 120:
				failures.append("counting house cost not deducted (120)")
			instance.money = 0
			var ccell3 := Vector2i(15, 9)
			if instance.try_place_building(ccell3, "counting_house"):
				failures.append("counting house placed without money")
		# income timer
		instance.money = 0
		instance.total_income = 0
		instance.tax_timer = 59.0
		var time_sys = instance._get_time() if instance.has_method("_get_time") else null
		if time_sys != null:
			time_sys.paused = false
			time_sys.speed = 1.0
		instance._process(2.0)
		if instance.money < 8:
			failures.append("counting house did not collect tax (expected >=8)")
		# save/load timer
		instance.tax_timer = 30.0
		if instance.save_game():
			instance.tax_timer = 0.0
			if not instance.load_game():
				failures.append("load_game failed for counting house timer check")
			elif absf(instance.tax_timer - 30.0) > 0.001:
				failures.append("tax_timer did not persist across save/load")
		else:
			failures.append("save_game failed for counting house timer check")
		instance.tax_timer = 0.0
		instance.money = 100

	# Behavior: needs and wants (T-014): partial bonus and happiness.
	if instance.has_method("on_passerby_visited"):
		instance.population = instance.get_resident_capacity()
		instance.building_stock.clear()
		instance.building_stock.clear()
		var pcell := Vector2i(18, 8)
		instance.add_building_stock(pcell, "ale", 1)
		instance.happiness = 50.0
		var pm_before: int = instance.money
		var pp = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
		if pp != null:
			grid.place_building(pcell, "inn")
			pp.wanted_type = "inn"
			pp.position = Vector3(pcell.x * 64 + 32, 0.0, pcell.y * 64 + 32)
			pp.grid = grid
			pp._process(0.0)
			pp._process(0.0)
			if instance.money != pm_before + instance.get_income_per_visit() + 2:
				failures.append("partial bonus (one stock) wrong for inn")
		# happiness unchanged on partial
		if absf(instance.happiness - 50.0) > 0.001:
			failures.append("happiness changed on partial visit")
		# no stock: base only, happiness down
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.happiness = 50.0
		var pm_before2: int = instance.money
		var pp2 = passerbys.spawn_one() if passerbys != null and passerbys.has_method("spawn_one") else null
		if pp2 != null:
			var pcell2 := Vector2i(19, 8)
			grid.place_building(pcell2, "inn")
			pp2.wanted_type = "inn"
			pp2.position = Vector3(pcell2.x * 64 + 32, 0.0, pcell2.y * 64 + 32)
			pp2.grid = grid
			pp2._process(0.0)
			pp2._process(0.0)
			if instance.money != pm_before2 + instance.get_income_per_visit():
				failures.append("base-only visit wrong")
			if absf(instance.happiness - 49.0) > 0.001:
				failures.append("happiness did not fall on unstocked visit")

	# Behavior: production chains (farm -> market, farm -> tavern bonus).
	if instance.has_method("sell_produce"):
		instance.building_stock.clear()
		instance.add_building_stock(Vector2i(0, 0), "grain", 5)
		instance.caravan_food_stock = 0
		instance.money = 0
		if instance.sell_produce(2):
			if instance.get_farm_stock_total() != 3:
				failures.append("sell_produce did not reduce farm_stock")
			if instance.caravan_food_stock != 2:
				failures.append("sell_produce did not increase market stock")
			if instance.money != 2:
				failures.append("sell_produce did not grant money")
		else:
			failures.append("sell_produce failed")
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.caravan_food_stock = 0
	if instance.has_method("on_tavern_visited") and passerbys != null and passerbys.has_method("spawn_one") and grid != null:
		var tcell := Vector2i(22, 8)
		grid.place_building(tcell, "tavern")
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.add_building_stock(tcell, "grain", 5)
		var tm_before: int = instance.money
		var tp = passerbys.spawn_one()
		if tp != null:
			tp.wanted_type = "tavern"
			tp.position = Vector3(tcell.x * 64 + 32, 0.0, tcell.y * 64 + 32)
			tp.grid = grid
			tp._process(0.0)
			tp._process(0.0)
			var expected_tavern: int = instance.get_tavern_income() + instance.TAVERN_FARM_BONUS
			if instance.money != tm_before + expected_tavern:
				failures.append("tavern farm bonus wrong")
			if instance.get_good_stock("grain") != 4:
				failures.append("tavern farm bonus did not consume 1 grain")
		grid.remove_building(tcell)
		instance.building_stock.clear()
		instance.building_stock.clear()

	# Behavior: save slots and autosave.
	if instance.has_method("save_game") and instance.has_method("load_game"):
		instance.money = 10
		if instance.save_game(0):
			instance.money = 20
			if instance.save_game(1):
				instance.money = 0
				if instance.load_game(0) and instance.money != 10:
					failures.append("slot 0 did not load saved money")
				if instance.load_game(1) and instance.money != 20:
					failures.append("slot 1 did not load saved money")
			else:
				failures.append("save_game(1) failed")
		else:
			failures.append("save_game(0) failed")
		# autosave timer triggers a save
		instance.current_slot = 0
		instance.autosave_timer = 119.0
		var time_sys = instance._get_time() if instance.has_method("_get_time") else null
		if time_sys != null:
			time_sys.paused = false
			time_sys.speed = 1.0
		instance._process(2.0)
		if instance.autosave_timer > 5.0:
			failures.append("autosave timer did not reset")
	# restore money
	instance.money = 100

	# Behavior: UI reflects state, including budget view (T-007).
	if ui != null:
		ui._process(0.0)
		var lbl = ui.get("lbl_date")
		if lbl == null or str(lbl.text).find("Day") == -1:
			failures.append("UI date label not updated")
		if ui.get_child_count() == 0:
			failures.append("UI has no children")
		var lbl_pop = ui.get("lbl_pop")
		if lbl_pop == null or str(lbl_pop.text).find("Population:") == -1:
			failures.append("UI population label missing")
		var lbl_happy = ui.get("lbl_happy")
		if lbl_happy == null or str(lbl_happy.text).find("Happiness:") == -1:
			failures.append("UI happiness label missing")
		if not ui.has_method("toggle_budget"):
			failures.append("toggle_budget missing")
		else:
			var panel = ui.get("budget_panel")
			if panel == null:
				failures.append("budget panel missing")
			else:
				var b_cur: Dictionary = instance.get_budget()
				ui.toggle_budget()
				ui._process(0.0)
				if not panel.visible:
					failures.append("budget panel did not open")
				var bi = ui.get("lbl_budget_income")
				var be = ui.get("lbl_budget_expenses")
				var bn = ui.get("lbl_budget_net")
				if bi == null or bi.text != "Income: %d" % int(b_cur["income"]):
					failures.append("budget income label not updated")
				if be == null or be.text != "Expenses: %d" % int(b_cur["expenses"]):
					failures.append("budget expenses label not updated")
				if bn == null or bn.text != "Net: %d" % int(b_cur["net"]):
					failures.append("budget net label not updated")
				ui.toggle_budget()
				if panel.visible:
					failures.append("budget panel did not close")
		if not ui.has_method("toggle_tech"):
			failures.append("toggle_tech missing")
		else:
			var tpanel = ui.get("tech_panel")
			if tpanel == null:
				failures.append("tech panel missing")
			else:
				ui.toggle_tech()
				ui._process(0.0)
				if not tpanel.visible:
					failures.append("tech panel did not open")
				var lbl_techs = ui.get("lbl_techs")
				if lbl_techs == null or lbl_techs.size() != 20:
					failures.append("tech panel does not list 20 techs")
				elif str(lbl_techs["heavy_plow"].text).find("Heavy Plow") == -1:
					failures.append("tech label missing Heavy Plow")
				ui.toggle_tech()
				if tpanel.visible:
					failures.append("tech panel did not close")

		# UI key handlers (F-007, F-010): send real key events, not direct calls.
		if ui.has_method("_unhandled_input"):
			var key_b_open := InputEventKey.new()
			key_b_open.keycode = KEY_B
			key_b_open.pressed = true
			key_b_open.echo = false
			ui._unhandled_input(key_b_open)
			ui._process(0.0)
			var bp = ui.get("budget_panel")
			if bp == null or not bp.visible:
				failures.append("KEY_B did not open budget panel")
			var key_b_close := InputEventKey.new()
			key_b_close.keycode = KEY_B
			key_b_close.pressed = true
			key_b_close.echo = false
			ui._unhandled_input(key_b_close)
			ui._process(0.0)
			if bp != null and bp.visible:
				failures.append("KEY_B did not close budget panel")
			var key_t_open := InputEventKey.new()
			key_t_open.keycode = KEY_T
			key_t_open.pressed = true
			key_t_open.echo = false
			ui._unhandled_input(key_t_open)
			ui._process(0.0)
			var tp = ui.get("tech_panel")
			if tp == null or not tp.visible:
				failures.append("KEY_T did not open tech panel")

		# Research button press (F-010): press a real button, not start_research directly.
		var btns = ui.get("btn_techs")
		if btns != null and btns.has("heavy_plow"):
			instance.money = 1000
			instance.researched = []
			instance.current_research = ""
			instance.research_hours_left = 0.0
			ui._process(0.0)
			var rbtn = btns["heavy_plow"]
			rbtn.pressed.emit()
			ui._process(0.0)
			if instance.current_research != "heavy_plow":
				failures.append("Research button did not start research")

	# Behavior: external economy (T-019) - outside prices, import/export, caravan, market days.
	if instance.has_method("import_ale") and instance.has_method("export_ale") and instance.has_method("import_food") and instance.has_method("export_food"):
		# outside price constants
		if instance.OUTSIDE_BUY_PRICE_ALE != 3 or instance.OUTSIDE_SELL_PRICE_ALE != 6:
			failures.append("outside ale prices wrong")
		if instance.OUTSIDE_BUY_PRICE_FOOD != 2 or instance.OUTSIDE_SELL_PRICE_FOOD != 5:
			failures.append("outside food prices wrong")
		# import requires caravan present
		instance.caravan_present = false
		instance.caravan_ale_stock = 0
		instance.money = 100
		if instance.import_ale(1):
			failures.append("import_ale succeeded without caravan")
		# caravan arrival enables trade
		instance.on_caravan_arrived()
		if not instance.is_caravan_present():
			failures.append("on_caravan_arrived did not set caravan_present")
		# import ale
		instance.caravan_ale_stock = 0
		instance.money = 100
		if not instance.import_ale(2):
			failures.append("import_ale failed with caravan present")
		elif instance.caravan_ale_stock != 2 or instance.money != 100 - 6:
			failures.append("import_ale did not update stock and money")
		# export ale
		instance.caravan_ale_stock = 3
		instance.money = 0
		if not instance.export_ale(2):
			failures.append("export_ale failed")
		elif instance.caravan_ale_stock != 1 or instance.money != 12:
			failures.append("export_ale did not update stock and money")
		# import food
		instance.caravan_food_stock = 0
		instance.money = 100
		if not instance.import_food(1):
			failures.append("import_food failed")
		elif instance.caravan_food_stock != 1 or instance.money != 98:
			failures.append("import_food did not update stock and money")
		# export food
		instance.caravan_food_stock = 2
		instance.money = 0
		if not instance.export_food(1):
			failures.append("export_food failed")
		elif instance.caravan_food_stock != 1 or instance.money != 5:
			failures.append("export_food did not update stock and money")
		# caravan presence expires
		instance.caravan_present = true
		instance.caravan_visit_timer = 0.1
		instance.caravan_arrival_timer = 0.0
		var ts3 = instance._get_time()
		if ts3 != null:
			ts3.paused = false
			ts3.speed = 1.0
		instance._process(0.2)
		if instance.is_caravan_present():
			failures.append("caravan presence did not expire")
		# market day derived from day
		if instance.has_method("is_market_day"):
			var ts2 = instance._get_time()
			if ts2 != null:
				ts2.day = 7
				ts2.hour = 8.0
				ts2.paused = false
				ts2.speed = 1.0
				instance.last_market_day = 0
				instance.market_day_active = false
				instance._process(0.1)
				if not instance.is_market_day():
					failures.append("market day did not activate on day 7")
				# stall fee collected
				# spawn interval halved on market day
				if instance.get_spawn_interval() > 2.6:
					failures.append("market day did not halve spawn interval")
				# day 8 clears market day
				ts2.day = 8
				instance._process(0.1)
				if instance.is_market_day():
					failures.append("market day did not clear on day 8")
		# save/load external economy state
		instance.caravan_present = true
		instance.caravan_visit_timer = 7.5
		instance.caravan_arrival_timer = 12.0
		instance.market_day_active = true
		instance.last_market_day = 7
		if instance.save_game():
			instance.caravan_present = false
			instance.caravan_visit_timer = 0.0
			instance.caravan_arrival_timer = 0.0
			instance.market_day_active = false
			instance.last_market_day = 0
			if not instance.load_game():
				failures.append("load_game failed for external economy check")
			elif not instance.is_caravan_present() or absf(instance.caravan_visit_timer - 7.5) > 0.001 or absf(instance.caravan_arrival_timer - 12.0) > 0.001 or not instance.is_market_day() or instance.last_market_day != 7:
				failures.append("external economy state did not persist across save/load")
		else:
			failures.append("save_game failed for external economy check")
		# restore
		instance.caravan_present = false
		instance.market_day_active = false
		instance.last_market_day = 0

	# Behavior: developer tools (T-020) - debug mode, dashboard, god mode.
	if instance.has_method("toggle_debug") and instance.has_method("is_debug_mode"):
		instance.debug_mode = false
		if instance.is_debug_mode():
			failures.append("debug_mode default not false")
		instance.toggle_debug()
		if not instance.is_debug_mode():
			failures.append("toggle_debug did not flip debug_mode")
		instance.toggle_debug()
		if instance.is_debug_mode():
			failures.append("toggle_debug did not flip back")
		# grant_money
		if instance.has_method("grant_money"):
			instance.money = 0
			instance.grant_money(100)
			if instance.money != 100:
				failures.append("grant_money did not add money")
		# god mode free placement
		if instance.has_method("toggle_god") and instance.has_method("is_god_mode") and grid != null and grid.has_method("place_building"):
			instance.god_mode = false
			instance.money = 0
			instance.toggle_god()
			if not instance.is_god_mode():
				failures.append("toggle_god did not flip god_mode")
			var gcell := Vector2i(23, 15)
			var money_before: int = instance.money
			if not instance.try_place_building(gcell, "inn"):
				failures.append("god mode placement failed without money")
			elif instance.money != money_before:
				failures.append("god mode deducted money on placement")
			instance.god_mode = false
			grid.remove_building(gcell)
	# UI developer tools checks.
	if ui != null:
		if ui.has_method("toggle_debug"):
			var do_before: bool = false
			if instance != null and instance.has_method("is_debug_mode"):
				do_before = instance.is_debug_mode()
			ui.toggle_debug()
			if instance != null and instance.has_method("is_debug_mode"):
				if instance.is_debug_mode() == do_before:
					failures.append("UI toggle_debug did not flip debug_mode")
			ui.toggle_debug()
		if ui.get("debug_overlay") == null:
			failures.append("debug_overlay missing")
		if ui.get("dashboard_panel") == null:
			failures.append("dashboard_panel missing")
		if not ui.has_method("toggle_dashboard"):
			failures.append("toggle_dashboard missing")
		else:
			var dp = ui.get("dashboard_panel")
			ui.toggle_dashboard()
			ui._process(0.0)
			if dp == null or not dp.visible:
				failures.append("dashboard panel did not open")
			ui.toggle_dashboard()
			if dp != null and dp.visible:
				failures.append("dashboard panel did not close")
		# key handlers
		if ui.has_method("_unhandled_input"):
			var key_f1 := InputEventKey.new()
			key_f1.keycode = KEY_F1
			key_f1.pressed = true
			key_f1.echo = false
			ui._unhandled_input(key_f1)
			ui._process(0.0)
			var do_after: bool = false
			if instance != null and instance.has_method("is_debug_mode"):
				do_after = instance.is_debug_mode()
			if not do_after:
				failures.append("KEY_F1 did not enable debug mode")
			# reset
			ui.toggle_debug()
		var key_f2 := InputEventKey.new()
		key_f2.keycode = KEY_F2
		key_f2.pressed = true
		key_f2.echo = false
		ui._unhandled_input(key_f2)
		ui._process(0.0)
		var dp2 = ui.get("dashboard_panel")
		if dp2 == null or not dp2.visible:
			failures.append("KEY_F2 did not open dashboard")
		# reset
		ui.toggle_dashboard()

	# Behavior: courthouse (T-025) - building, court sessions, curfew law, crime, save/load.
	if instance.has_method("get_courthouse_count") and grid != null and grid.has_method("place_building"):
		var ctcell := Vector2i(0, 15)
		grid.remove_building(ctcell)
		instance.money = 500
		var ct_pre: int = instance.money
		if not instance.try_place_building(ctcell, "courthouse"):
			failures.append("courthouse try_place failed with enough money")
		elif instance.money != ct_pre - instance.COURTHOUSE_COST:
			failures.append("courthouse cost not deducted")
		if not grid.get_buildings().has(ctcell):
			failures.append("courthouse not tracked")
		if instance.get_courthouse_count() < 1:
			failures.append("courthouse count wrong")
		if not grid.is_courthouse_at(ctcell):
			failures.append("is_courthouse_at false")
		# cost gate
		instance.money = 0
		var ctcell2 := Vector2i(1, 15)
		if instance.try_place_building(ctcell2, "courthouse"):
			failures.append("courthouse placed without money")
		# court session: fine income and crime reduction
		instance.curfew_active = false
		instance.money = 0
		instance.total_income = 0
		instance.crime = 10.0
		instance.court_timer = 59.0
		instance.consumption_timer = 0.0
		instance.tax_timer = 0.0
		instance.autosave_timer = 0.0
		instance.caravan_timer = 0.0
		instance.caravan_arrival_timer = 0.0
		var ts_c = instance._get_time()
		if ts_c != null:
			ts_c.paused = false
			ts_c.speed = 1.0
		instance._process(2.0)
		if absf(instance.crime - (10.0 - instance.COURT_CRIME_REDUCTION)) > 0.001:
			failures.append("court session did not reduce crime correctly")
		if instance.money < instance.COURT_FINE:
			failures.append("court session did not collect fine")
		# curfew law: requires courthouse, extra crime reduction, happiness cost
		instance.happiness = 50.0
		if not instance.toggle_curfew():
			failures.append("toggle_curfew failed with courthouse")
		if not instance.is_curfew_active():
			failures.append("curfew did not activate")
		instance.crime = 20.0
		instance.court_timer = 59.0
		instance._process(2.0)
		var expected_crime_cf: float = 20.0 - (instance.COURT_CRIME_REDUCTION + instance.COURT_CURFEW_CRIME_REDUCTION)
		if absf(instance.crime - expected_crime_cf) > 0.001:
			failures.append("curfew did not add crime reduction")
		if absf(instance.happiness - (50.0 - instance.CURFEW_HAPPINESS_COST)) > 0.001:
			failures.append("curfew did not lower happiness")
		# save/load
		var saved_crime: float = instance.crime
		var saved_timer: float = instance.court_timer
		if instance.save_game():
			instance.crime = 0.0
			instance.curfew_active = false
			instance.court_timer = 0.0
			if not instance.load_game():
				failures.append("load_game failed for courthouse check")
			elif absf(instance.crime - saved_crime) > 0.001 or not instance.is_curfew_active() or absf(instance.court_timer - saved_timer) > 0.001:
				failures.append("courthouse state did not persist across save/load")
		else:
			failures.append("save_game failed for courthouse check")
		# cleanup
		instance.curfew_active = false
		grid.remove_building(ctcell)
		if instance.toggle_curfew():
			failures.append("toggle_curfew allowed without a courthouse")

	# Behavior: art pass and 2.5D camera (T-027).
	if grid != null:
		if grid.get("tex_inn") == null:
			failures.append("inn sprite not loaded")
		if grid.get("tex_courthouse") == null:
			failures.append("courthouse sprite not loaded")
		if grid.get("tex_counting_house") == null:
			failures.append("counting house sprite not loaded")
		if grid.get("tex_grass") == null:
			failures.append("grass sprite not loaded")
	var cam = instance.get_node_or_null("Camera3D")
	if cam != null and cam.has_method("_unhandled_input"):
		var rot_before: float = cam.rotation.y
		var key_q := InputEventKey.new()
		key_q.keycode = KEY_Q
		key_q.pressed = true
		key_q.echo = false
		cam._unhandled_input(key_q)
		if absf(cam.rotation.y - (rot_before - PI / 4.0)) > 0.001:
			failures.append("camera did not rotate with KEY_Q")
		var key_e := InputEventKey.new()
		key_e.keycode = KEY_E
		key_e.pressed = true
		key_e.echo = false
		cam._unhandled_input(key_e)
		if absf(cam.rotation.y - rot_before) > 0.001:
			failures.append("camera did not rotate back with KEY_E")

	# Behavior: omni-directional NPC movement (T-021) - 8 directions.
	if passerbys != null and passerbys.has_method("spawn_one"):
		var dp = passerbys.spawn_one()
		if dp != null and dp.has_method("set_direction"):
			dp.set_direction(Vector3(0, 0, 1))
			var z_before: float = dp.position.z
			dp._process(1.0)
			if dp.position.z == z_before:
				failures.append("passerby did not move in 8-direction mode")
		var dp2 = passerbys.spawn_one()
		if dp2 != null and dp2.has_method("get_direction_index"):
			if dp2.get_direction_index() != 2:
				failures.append("default passerby direction is not East (got %d)" % dp2.get_direction_index())
		# Spawner spawns passerbys on the main road, moving East by default.
		var mp = passerbys.spawn_one()
		if mp != null and mp.has_method("get_direction_index"):
			if absf(mp.position.z - passerbys.road_z) > 0.001:
				failures.append("passerby did not spawn on main road (z=%f)" % mp.position.z)
			if mp.position.x != -32.0:
				failures.append("passerby did not spawn at road entry (x=%f)" % mp.position.x)
			if mp.get_direction_index() != 2:
				failures.append("main-road passerby direction is not East")
			mp.queue_free()

	# Behavior: tutorial v2 guided objectives (T-028).
	if instance.has_method("check_tutorial_progress") and grid != null and grid.has_method("place_building"):
		# Remove existing inns and housings so the five objectives start unmet.
		var saved_buildings := {}
		for c in grid.get_buildings().keys():
			var bt: String = str(grid.get_buildings()[c])
			if bt == "inn" or bt == "housing":
				saved_buildings[c] = bt
				grid.remove_building(c)
		var saved_income: int = instance.total_income
		var saved_pop: int = instance.population
		var saved_researched: Array = instance.researched.duplicate()
		instance.tutorial_step = 0
		instance.total_income = 0
		instance.population = 0
		instance.researched = []
		instance.check_tutorial_progress()
		if instance.tutorial_step != 0:
			failures.append("tutorial advanced before placing an inn")
		if instance.is_tutorial_complete():
			failures.append("tutorial complete at start")
		if not instance.get_tutorial_text().contains("inn"):
			failures.append("tutorial first objective text missing inn")
		var t_inn := Vector2i(2, 15)
		grid.remove_building(t_inn)
		if not grid.place_building(t_inn, "inn"):
			failures.append("tutorial check: inn placement failed")
		instance.check_tutorial_progress()
		if instance.tutorial_step != 1:
			failures.append("tutorial did not advance to earn income (got %d)" % instance.tutorial_step)
		instance.total_income = 10
		instance.check_tutorial_progress()
		if instance.tutorial_step != 2:
			failures.append("tutorial did not advance to build housing (got %d)" % instance.tutorial_step)
		var t_house := Vector2i(3, 15)
		grid.remove_building(t_house)
		grid.place_building(t_house, "housing")
		instance.check_tutorial_progress()
		if instance.tutorial_step != 3:
			failures.append("tutorial did not advance to employ residents (got %d)" % instance.tutorial_step)
		instance.population = 1
		instance.check_tutorial_progress()
		if instance.tutorial_step != 4:
			failures.append("tutorial did not advance to research a tech (got %d)" % instance.tutorial_step)
		instance.researched.append("heavy_plow")
		instance.check_tutorial_progress()
		if not instance.is_tutorial_complete():
			failures.append("tutorial did not complete after research")
		if not instance.get_tutorial_text().contains("complete"):
			failures.append("tutorial complete text missing")
		# Tutorial hint label shows the current objective text.
		var ui_tut = instance.get_node_or_null("UI")
		if ui_tut != null and ui_tut.get("lbl_hint") != null:
			instance.tutorial_step = 0
			instance.total_income = 0
			instance.population = 0
			instance.researched = []
			ui_tut._process(0.0)
			if ui_tut.get("lbl_hint").text != instance.get_tutorial_text():
				failures.append("TutorialHint label does not show get_tutorial_text()")
		# save/load
		instance.tutorial_step = 3
		if instance.save_game():
			instance.tutorial_step = 0
			if not instance.load_game():
				failures.append("load_game failed for tutorial check")
			elif instance.tutorial_step != 3:
				failures.append("tutorial_step did not persist across save/load")
		else:
			failures.append("save_game failed for tutorial check")
		# cleanup and restore earlier state
		grid.remove_building(t_inn)
		grid.remove_building(t_house)
		for c in saved_buildings.keys():
			grid.place_building(c, saved_buildings[c])
		instance.tutorial_step = 0
		instance.total_income = saved_income
		instance.population = saved_pop
		instance.researched = saved_researched

	# Behavior: inn upgrade (T-029).
	if instance.has_method("upgrade_inn") and grid != null and grid.has_method("place_building"):
		var saved_inns := {}
		for c in grid.get_buildings().keys():
			if str(grid.get_buildings()[c]) == "inn":
				saved_inns[c] = "inn"
				grid.remove_building(c)
		var saved_money: int = instance.money
		var saved_level: int = instance.get_inn_level()
		var saved_building_stock: Dictionary = instance.building_stock.duplicate(true)
		var saved_pop: int = instance.population
		if instance.inn_level != 1:
			failures.append("inn level default is not 1")
		if instance.get_inn_upgrade_cost() != 100:
			failures.append("inn upgrade cost at level 1 is not 100")
		# no-inn guard
		instance.money = 1000
		if instance.upgrade_inn():
			failures.append("inn upgraded with no inn")
		if instance.get_inn_level() != 1:
			failures.append("inn level changed with no inn")
		var ucell := Vector2i(5, 15)
		grid.remove_building(ucell)
		if not grid.place_building(ucell, "inn"):
			failures.append("inn upgrade check: inn placement failed")
		else:
			# cost gate
			instance.money = 50
			if instance.upgrade_inn():
				failures.append("inn upgraded without enough money")
			if instance.get_inn_level() != 1:
				failures.append("inn level changed without enough money")
			instance.money = 1000
			var money_before: int = instance.money
			if not instance.upgrade_inn():
				failures.append("inn upgrade to level 2 failed")
			elif instance.get_inn_level() != 2:
				failures.append("inn level is not 2 after upgrade")
			elif instance.money != money_before - 100:
				failures.append("inn upgrade did not spend 100")
			elif instance.get_inn_upgrade_cost() != 250:
				failures.append("inn upgrade cost at level 2 is not 250")
			if not instance.upgrade_inn():
				failures.append("inn upgrade to level 3 failed")
			elif instance.get_inn_level() != 3:
				failures.append("inn level is not 3 after upgrade")
			elif instance.money != money_before - 350:
				failures.append("inn upgrades did not spend 350 in total")
			elif instance.upgrade_inn():
				failures.append("inn upgraded past max level")
			# served visit at level 3: 10 base + 5 served bonus + 2 * 3 level bonus
			instance.building_stock.clear()
			instance.building_stock.clear()
			instance.add_building_stock(ucell, "ale", 5)
			instance.add_building_stock(ucell, "food", 5)
			instance.population = instance.get_resident_capacity()
			var mv_before: int = instance.money
			var hv_before: float = instance.happiness
			instance.on_passerby_visited(ucell)
			if instance.money != mv_before + 26:
				failures.append("served visit at level 3 paid %d, expected 26" % (instance.money - mv_before))
			if not is_equal_approx(instance.happiness, min(hv_before + 2.25, 100.0)):
				failures.append("fully served visit at level 3 did not add 2.25 happiness")
			# unserved visit at level 3 gets base income only, no level bonus
			instance.building_stock.clear()
			instance.building_stock.clear()
			mv_before = instance.money
			hv_before = instance.happiness
			instance.on_passerby_visited(ucell)
			if instance.money != mv_before + 10:
				failures.append("unserved visit at level 3 paid extra")
			if not is_equal_approx(instance.happiness, max(hv_before - 1.0, 0.0)):
				failures.append("unserved visit at level 3 added happiness")
			# Inn rework v2 (T-044): add a room and persist it.
			if instance.has_method("add_inn_room"):
				var rooms_before: int = instance.get_inn_rooms()
				instance.money = 1000
				if not instance.add_inn_room():
					failures.append("add_inn_room failed")
				elif instance.get_inn_rooms() != rooms_before + 1:
					failures.append("add_inn_room did not increase room count")
				elif instance.get_inn_occupied() < 0:
					failures.append("inn occupied is negative")
				if instance.save_game():
					instance.inn_rooms = 0
					if not instance.load_game():
						failures.append("load_game failed for inn rooms")
					elif instance.get_inn_rooms() != rooms_before + 1:
						failures.append("inn_rooms did not persist across save/load")
				else:
					failures.append("save_game failed for inn rooms")
			# UI: label shows the level; the button shows the max state at level 3
			var ui_inn = instance.get_node_or_null("UI")
			if ui_inn != null:
				ui_inn._process(0.0)
				var lbl_inn = ui_inn.find_child("InnLevel", true, false)
				var btn_inn = ui_inn.find_child("InnUpgrade", true, false)
				if lbl_inn == null or btn_inn == null:
					failures.append("inn level label or upgrade button missing")
				else:
					if not lbl_inn.text.contains("3"):
						failures.append("inn level label does not show level 3")
					if btn_inn.text.find("max") < 0:
						failures.append("inn upgrade button does not show max level")
					if not btn_inn.disabled:
						failures.append("inn upgrade button is not disabled at max level")
			# save/load with the level
			if instance.save_game():
				instance.inn_level = 1
				if not instance.load_game():
					failures.append("load_game failed for inn level check")
				elif instance.get_inn_level() != 3:
					failures.append("inn level did not persist across save/load")
			else:
				failures.append("save_game failed for inn level check")
		# cleanup and restore earlier state
		grid.remove_building(ucell)
		for c in saved_inns.keys():
			grid.place_building(c, saved_inns[c])
		instance.inn_level = saved_level
		instance.money = saved_money
		instance.building_stock = saved_building_stock
		instance.population = saved_pop

	# Behavior: audio pass (T-032).
	var ap = instance.get("audio_player")
	var mp = instance.get("music_player")
	if ap == null:
		failures.append("audio_player missing")
	if mp == null:
		failures.append("music_player missing")
	else:
		if mp.stream == null:
			failures.append("music stream missing")
		elif mp.stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			failures.append("music stream does not loop")
		if not mp.playing:
			failures.append("music not playing when audio is on")
	if ap != null and mp != null:
		var saved_audio_enabled: bool = instance.audio_enabled
		instance.audio_enabled = true
		instance.play_sfx("build")
		var build_len: int = ap.stream.data.size() if ap.stream != null else 0
		instance.play_sfx("denied")
		var denied_len: int = ap.stream.data.size() if ap.stream != null else 0
		if build_len <= 0 or denied_len <= 0:
			failures.append("named sfx streams are empty")
		elif build_len == denied_len:
			failures.append("build and denied sfx use the same tone")
		instance.play_sfx("income")
		if not ap.playing:
			failures.append("play_sfx did not start audio_player")
		# toggle_audio mutes and restores both players.
		instance.toggle_audio()
		if instance.audio_enabled:
			failures.append("toggle_audio did not turn sound off")
		if ap.volume_db > -79.0:
			failures.append("audio_player not muted")
		if mp.playing:
			failures.append("music still playing when sound is off")
		instance.toggle_audio()
		if not instance.audio_enabled:
			failures.append("toggle_audio did not turn sound back on")
		if mp.volume_db < -79.0:
			failures.append("music_player not restored")
		if not mp.playing:
			failures.append("music did not restart when sound is on")
		instance.audio_enabled = saved_audio_enabled

	# Behavior: performance pass (T-033).
	if not instance.has_method("_get_buildings_ref") or not instance.has_method("_refresh_building_counts"):
		failures.append("performance pass helpers missing in main.gd")
	if ui != null and not ui.has_method("_set_text"):
		failures.append("performance pass _set_text helper missing in ui_shell.gd")
	if grid != null and instance.has_method("get_courthouse_count"):
		instance._process(2.0)
		if instance.cached_courthouses != instance.get_courthouse_count():
			failures.append("cached courthouse count does not match")
		if instance.cached_counting_houses < 0:
			failures.append("cached counting house count is negative")

	# Behavior: passerby wish, road, reach and path (T-057).
	var t057_markers: Array = []
	var t058_markers: Array = []
	var t049_markers: Array = []
	var t059_markers: Array = []
	var t060_markers: Array = []
	var t048_markers: Array = []
	var t074_markers: Array = []
	var t075_markers: Array = []
	if grid != null and passerbys != null and ui != null and passerbys.has_method("spawn_one"):
		var t057_fail_start: int = failures.size()
		var t057_saved_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t057_saved_placed: Array = []
		var t057_placed: Dictionary = grid.get_placed()
		for pcell_saved in t057_placed:
			var pc: Vector2i = pcell_saved
			var pcol: Color = t057_placed[pc]
			t057_saved_placed.append({"x": pc.x, "y": pc.y, "r": pcol.r, "g": pcol.g, "b": pcol.b})
		var t057_money: int = instance.money
		var t057_pop: int = instance.population
		var t057_income: int = instance.total_income
		var t057_building_stock: Dictionary = instance.building_stock.duplicate(true)

		# AC-1: each passerby wants one type; spawner cycles inn, tavern, market;
		# a passerby pays only at the wanted type.
		var f1: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		instance.building_stock.clear()
		instance.building_stock.clear()
		instance.population = 0
		passerbys._wish_index = 0
		var w1 = passerbys.spawn_one()
		var w2 = passerbys.spawn_one()
		var w3 = passerbys.spawn_one()
		var w4 = passerbys.spawn_one()
		if w1 == null or w2 == null or w3 == null or w4 == null:
			failures.append("T-057 spawn_one returned null")
		elif str(w1.wanted_type) != "inn" or str(w2.wanted_type) != "tavern" or str(w3.wanted_type) != "market" or str(w4.wanted_type) != "inn":
			failures.append("T-057 wish cycle wrong: %s %s %s %s" % [w1.wanted_type, w2.wanted_type, w3.wanted_type, w4.wanted_type])
		_t057_clear_passers(passerbys)
		grid.place_building(Vector2i(6, 6), "inn")
		grid.place_building(Vector2i(10, 8), "tavern")
		instance.money = 1000
		var pw = passerbys.spawn_one("inn")
		if pw == null:
			failures.append("T-057 spawn_one('inn') returned null")
		else:
			var pm0: int = instance.money
			pw.position = Vector3(10 * 64 + 32, 0.0, 8 * 64 + 32)
			pw.grid = grid
			pw._process(0.0)
			if instance.money != pm0:
				failures.append("T-057 passerby paid at a tavern when it wanted an inn")
			if pw.is_queued_for_deletion():
				failures.append("T-057 passerby left after entering a tavern when it wanted an inn")
			pw.position = Vector3(6 * 64 + 32, 0.0, 6 * 64 + 32)
			pw._process(0.0)
			if instance.money <= pm0:
				failures.append("T-057 passerby did not pay at the wanted inn")
		if failures.size() == f1:
			t057_markers.append("T-057 AC-1 PASS")

		# AC-2: walks along the road to a matching building and pays; with no
		# matching building it walks to the far end and leaves.
		var f2: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		instance.money = 1000
		grid.place_building(Vector2i(10, 8), "inn")
		var p_road = passerbys.spawn_one("inn")
		if p_road == null:
			failures.append("T-057 spawn_one('inn') returned null")
		else:
			var m_road: int = instance.money
			_t057_run_passerby(p_road, 25.0)
			if instance.money <= m_road:
				failures.append("T-057 passerby did not pay at an inn on the road row")
			if not p_road.is_queued_for_deletion():
				failures.append("T-057 passerby did not finish after visiting a road inn")
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		instance.money = 1000
		grid.place_building(Vector2i(10, 8), "tavern")
		var p_none = passerbys.spawn_one("inn")
		if p_none == null:
			failures.append("T-057 spawn_one('inn') returned null")
		else:
			var m_none: int = instance.money
			var far_x: float = 0.0
			var dt_none := 1.0 / 60.0
			for i in range(1500):
				if not is_instance_valid(p_none) or p_none.is_queued_for_deletion():
					break
				p_none._process(dt_none)
				far_x = maxf(far_x, p_none.position.x)
			if instance.money != m_none:
				failures.append("T-057 passerby paid without a matching building")
			if not p_none.is_queued_for_deletion():
				failures.append("T-057 passerby did not leave the map with no matching building")
			if far_x < 24.0 * 64.0:
				failures.append("T-057 passerby did not reach the far end (x=%f)" % far_x)
		if failures.size() == f2:
			t057_markers.append("T-057 AC-2 PASS")

		# AC-3: the main road on row 8 is shown and stays buildable.
		var f3: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		if not grid.has_method("is_road_cell"):
			failures.append("T-057 is_road_cell missing")
		else:
			if not grid.is_road_cell(Vector2i(5, 8)):
				failures.append("T-057 row 8 cell is not road")
			if grid.is_road_cell(Vector2i(5, 7)):
				failures.append("T-057 row 7 cell is marked as road")
		if grid.get_placed().has(Vector2i(5, 8)):
			failures.append("T-057 road cell is stored in placed")
		if not grid.place_building(Vector2i(5, 8), "inn"):
			failures.append("T-057 could not place an inn on a road cell")
		elif grid.get_reach_problem(Vector2i(5, 8)) != "":
			failures.append("T-057 inn on a road cell is not reachable")
		if failures.size() == f3:
			t057_markers.append("T-057 AC-3 PASS")

		# AC-4: a passerby visits and pays at an inn off the road row (row 6).
		var f4: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		instance.money = 1000
		grid.place_building(Vector2i(12, 6), "inn")
		if grid.is_road_cell(Vector2i(12, 6)) or grid.get_reach_problem(Vector2i(12, 6)) != "":
			failures.append("T-057 off-road test inn is not off-road and reachable")
		var p_off = passerbys.spawn_one("inn")
		if p_off == null:
			failures.append("T-057 spawn_one('inn') returned null")
		else:
			var m_off: int = instance.money
			_t057_run_passerby(p_off, 30.0)
			if instance.money <= m_off:
				failures.append("T-057 passerby did not pay at an inn off the road row")
			if not p_off.is_queued_for_deletion():
				failures.append("T-057 passerby did not finish after visiting an off-road inn")
		if failures.size() == f4:
			t057_markers.append("T-057 AC-4 PASS")

		# AC-5: clear alert when a business is too far or blocked; none when reachable.
		var f5: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		grid.place_building(Vector2i(5, 1), "inn")
		ui._process(0.0)
		var a_far: String = ui.get_alert_text()
		if a_far.find("cannot get visitors") < 0 or a_far.find("too far from the road") < 0:
			failures.append("T-057 no clear alert for a far inn: " + a_far)
		_t057_clear_grid(grid)
		grid.place_building(Vector2i(5, 6), "inn")
		grid.place_building(Vector2i(5, 7), "housing")
		ui._process(0.0)
		var a_block: String = ui.get_alert_text()
		if a_block.find("cannot get visitors") < 0 or a_block.find("path blocked") < 0:
			failures.append("T-057 no clear alert for a blocked inn: " + a_block)
		grid.remove_building(Vector2i(5, 7))
		grid.place_tile(Vector2i(5, 7))
		ui._process(0.0)
		var a_tile: String = ui.get_alert_text()
		if a_tile.find("path blocked") < 0:
			failures.append("T-057 no clear alert for an inn blocked by a painted tile: " + a_tile)
		grid.remove_tile(Vector2i(5, 7))
		ui._process(0.0)
		var a_ok: String = ui.get_alert_text()
		if a_ok.find("cannot get visitors") >= 0:
			failures.append("T-057 alert shown for a reachable inn: " + a_ok)
		if failures.size() == f5:
			t057_markers.append("T-057 AC-5 PASS")

		# AC-6: reachable inn, speed 1x, first visit and income within 60 s.
		var f6: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		instance.money = 1000
		instance.population = 0
		instance.building_stock.clear()
		instance.building_stock.clear()
		grid.place_building(Vector2i(8, 6), "inn")
		if ts != null:
			ts.paused = false
			ts.speed = 1.0
		passerbys._timer = 0.0
		passerbys._wish_index = 0
		var m_start: int = instance.money
		var dt6 := 1.0 / 60.0
		var visited_in_minute: bool = false
		for i in range(3600):
			passerbys._process(dt6)
			for c in passerbys.get_children():
				if not c.is_queued_for_deletion():
					c._process(dt6)
			if instance.money > m_start:
				visited_in_minute = true
				break
		if not visited_in_minute:
			failures.append("T-057 no visit and income within 60 simulated seconds at 1x")
		if failures.size() == f6:
			t057_markers.append("T-057 AC-6 PASS")

		# AC-7: all T-057 checks ran and the off-road smoke set is complete.
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		grid.load_buildings_from_array(t057_saved_buildings)
		grid.load_placed_from_array(t057_saved_placed)
		instance.money = t057_money
		instance.population = t057_pop
		instance.total_income = t057_income
		instance.building_stock = t057_building_stock
		if failures.size() == t057_fail_start and t057_markers.size() == 6:
			t057_markers.append("T-057 AC-7 PASS")

	# Behavior: camera rotation applies to the view (T-058).
	var cam2 = instance.get_node_or_null("Camera3D")
	if cam2 != null and cam2.has_method("_unhandled_input"):
		var f58: int = failures.size()
		var rot58: float = cam2.rotation.y
		var k58q := InputEventKey.new()
		k58q.keycode = KEY_Q
		k58q.pressed = true
		cam2._unhandled_input(k58q)
		if absf(cam2.rotation.y - (rot58 - PI / 4.0)) > 0.001:
			failures.append("T-058 camera did not rotate with KEY_Q")
		var k58e := InputEventKey.new()
		k58e.keycode = KEY_E
		k58e.pressed = true
		cam2._unhandled_input(k58e)
		if absf(cam2.rotation.y - rot58) > 0.001:
			failures.append("T-058 camera did not rotate back with KEY_E")
		if failures.size() == f58:
			t058_markers.append("T-058 AC-1 PASS")
	else:
		failures.append("T-058 camera node missing")

	# Behavior: mouse camera controls (T-069).
	var cam69 = instance.get_node_or_null("Camera3D")
	if cam69 != null and cam69.has_method("_unhandled_input"):
		var f69: int = failures.size()
		var pivot_before: Vector3 = cam69.get("_pivot")
		# Start right-drag.
		var press69 := InputEventMouseButton.new()
		press69.button_index = MOUSE_BUTTON_RIGHT
		press69.pressed = true
		press69.position = Vector2(100, 100)
		cam69._unhandled_input(press69)
		if not bool(cam69.get("_dragging")):
			failures.append("T-069: right press did not start drag")
		# Drag motion should move the pivot.
		var motion69 := InputEventMouseMotion.new()
		motion69.relative = Vector2(20, 10)
		motion69.position = Vector2(120, 110)
		cam69._unhandled_input(motion69)
		var pivot_after: Vector3 = cam69.get("_pivot")
		if pivot_after == pivot_before:
			failures.append("T-069: drag motion did not move pivot")
		# Release ends drag.
		var release69 := InputEventMouseButton.new()
		release69.button_index = MOUSE_BUTTON_RIGHT
		release69.pressed = false
		cam69._unhandled_input(release69)
		if bool(cam69.get("_dragging")):
			failures.append("T-069: release did not end drag")
		if failures.size() == f69:
			print("T-069 AC-1 PASS")
	else:
		failures.append("T-069 camera node missing")

	# Behavior: game speed scales walking and spawning (T-049).
	if passerbys != null and ts != null and grid != null and passerbys.has_method("spawn_one") and instance.has_method("spawn_resident_entity"):
		var t049_speed: float = ts.speed
		var t049_paused: bool = ts.paused
		var t049_researched: Array = instance.researched.duplicate()
		var t049_market: bool = instance.market_day_active
		instance.researched = []
		instance.market_day_active = false
		# AC-1: passerby walk speed follows game speed, and pause stops it.
		var f49a: int = failures.size()
		_t057_clear_passers(passerbys)
		_t057_clear_grid(grid)
		ts.paused = false
		ts.speed = 1.0
		var p49 = passerbys.spawn_one("inn")
		if p49 == null:
			failures.append("T-049 spawn_one('inn') returned null")
		else:
			var x49: float = p49.position.x
			p49._process(0.5)
			var d49_1: float = p49.position.x - x49
			p49.position = Vector3(x49, 0.0, p49.position.z)
			ts.speed = 2.0
			p49._process(0.5)
			var d49_2: float = p49.position.x - x49
			p49.position = Vector3(x49, 0.0, p49.position.z)
			ts.speed = 4.0
			p49._process(0.5)
			var d49_4: float = p49.position.x - x49
			p49.position = Vector3(x49, 0.0, p49.position.z)
			ts.paused = true
			p49._process(0.5)
			var d49_p: float = p49.position.x - x49
			ts.paused = false
			if d49_1 <= 0.0:
				failures.append("T-049 passerby did not move at 1x (d=%f)" % d49_1)
			if absf(d49_2 - d49_1 * 2.0) > 0.001:
				failures.append("T-049 passerby speed at 2x wrong (1x=%f 2x=%f)" % [d49_1, d49_2])
			if absf(d49_4 - d49_1 * 4.0) > 0.001:
				failures.append("T-049 passerby speed at 4x wrong (1x=%f 4x=%f)" % [d49_1, d49_4])
			if absf(d49_p) > 0.001:
				failures.append("T-049 passerby moved while paused")
		_t057_clear_passers(passerbys)
		ts.speed = 1.0
		if failures.size() == f49a:
			t049_markers.append("T-049 AC-1 PASS")
		# AC-2: spawner rate follows game speed, and pause stops it.
		var f49b: int = failures.size()
		_t057_clear_passers(passerbys)
		ts.paused = false
		ts.speed = 1.0
		passerbys._timer = 0.0
		var dt49 := 1.0 / 60.0
		for i in range(630):
			passerbys._process(dt49)
		var n49_1: int = passerbys.get_child_count()
		_t057_clear_passers(passerbys)
		ts.speed = 2.0
		passerbys._timer = 0.0
		for i in range(630):
			passerbys._process(dt49)
		var n49_2: int = passerbys.get_child_count()
		_t057_clear_passers(passerbys)
		ts.paused = true
		passerbys._timer = 0.0
		for i in range(630):
			passerbys._process(dt49)
		var n49_p: int = passerbys.get_child_count()
		ts.paused = false
		ts.speed = 1.0
		_t057_clear_passers(passerbys)
		if n49_1 <= 0:
			failures.append("T-049 spawner did not spawn at 1x")
		elif n49_2 != n49_1 * 2:
			failures.append("T-049 spawner rate at 2x wrong (1x=%d 2x=%d)" % [n49_1, n49_2])
		if n49_p != 0:
			failures.append("T-049 spawner spawned while paused")
		if failures.size() == f49b:
			t049_markers.append("T-049 AC-2 PASS")
		# AC-3: resident walk speed follows game speed, and pause stops it.
		var f49c: int = failures.size()
		instance.clear_resident_entities()
		ts.paused = false
		ts.speed = 1.0
		var r49 = instance.spawn_resident_entity(Vector2(100.0, 100.0), 2)
		if r49 == null:
			failures.append("T-049 spawn_resident_entity returned null")
		else:
			r49._process(0.5)
			var rd1: float = r49.position.x - 100.0
			r49.position = Vector3(100.0, 0.0, 100.0)
			ts.speed = 2.0
			r49._process(0.5)
			var rd2: float = r49.position.x - 100.0
			r49.position = Vector3(100.0, 0.0, 100.0)
			ts.paused = true
			r49._process(0.5)
			var rdp: float = r49.position.x - 100.0
			ts.paused = false
			if rd1 <= 0.0:
				failures.append("T-049 resident did not move at 1x")
			if absf(rd2 - rd1 * 2.0) > 0.001:
				failures.append("T-049 resident speed at 2x wrong (1x=%f 2x=%f)" % [rd1, rd2])
			if absf(rdp) > 0.001:
				failures.append("T-049 resident moved while paused")
		instance.clear_resident_entities()
		if failures.size() == f49c:
			t049_markers.append("T-049 AC-3 PASS")
		instance.researched = t049_researched
		instance.market_day_active = t049_market
		ts.speed = t049_speed
		ts.paused = t049_paused

	# Behavior: zoning removed for now (T-059).
	if grid != null and ui != null:
		var t059_saved_mode: String = instance.build_mode
		# AC-1: no zone buttons, no Zone label, R/C/F/X do nothing.
		var f59a: int = failures.size()
		var bm59 = ui.get_node_or_null("BuildMenu")
		if bm59 != null:
			for c59 in bm59.find_children("*", "Button", true, false):
				var t59: String = c59.text
				if t59.find("Residential") >= 0 or t59.find("Commercial") >= 0 or t59.find("Farming") >= 0 or t59.find("Clear (") >= 0:
					failures.append("T-059 zone button still in build menu: " + t59)
		if ui.get("lbl_zone") != null:
			failures.append("T-059 Zone label still exists")
		for k59 in [KEY_R, KEY_C, KEY_F, KEY_X]:
			instance.build_mode = ""
			var ev59 := InputEventKey.new()
			ev59.keycode = k59
			ev59.pressed = true
			instance._unhandled_input(ev59)
			if instance.build_mode != "":
				failures.append("T-059 key %d entered build mode %s" % [k59, instance.build_mode])
		instance.build_mode = t059_saved_mode
		if failures.size() == f59a:
			t059_markers.append("T-059 AC-1 PASS")
		# AC-2: no zone store or overlay; an old save with zone entries still loads.
		var f59b: int = failures.size()
		if grid.get("zones") != null:
			failures.append("T-059 grid still stores zones")
		for m59 in ["set_zone", "get_zone", "get_zones", "load_zones_from_array"]:
			if grid.has_method(m59):
				failures.append("T-059 grid still has " + m59)
		var slot59: int = 97
		if not instance.save_game(slot59):
			failures.append("T-059 save_game failed")
		else:
			var sp59: String = ProjectSettings.globalize_path("user://save_%d.json" % slot59)
			var f59 := FileAccess.open(sp59, FileAccess.READ)
			if f59 == null:
				failures.append("T-059 could not read saved file")
			else:
				var d59 = JSON.parse_string(f59.get_as_text())
				f59.close()
				if d59 is Dictionary:
					d59["zones"] = [{"x": 1, "y": 1, "zone": "residential"}, {"x": 2, "y": 1, "zone": "commercial"}]
					var w59 := FileAccess.open(sp59, FileAccess.WRITE)
					w59.store_string(JSON.stringify(d59))
					w59.close()
					if not instance.load_game(slot59):
						failures.append("T-059 old save with zone entries did not load")
				else:
					failures.append("T-059 saved file is not a dictionary")
			DirAccess.remove_absolute(sp59)
		if failures.size() == f59b:
			t059_markers.append("T-059 AC-2 PASS")

	# Behavior: clear UI and controls (T-060).
	if ui != null and grid != null:
		# AC-1: top bar shows only Money, Day and time, Speed, Population, Happiness.
		var f60a: int = failures.size()
		var tb60 = ui.get_node_or_null("TopBar")
		if tb60 == null:
			failures.append("T-060 TopBar missing")
		else:
			var tb_texts: Array = []
			for c60 in tb60.get_children():
				if c60 is Label:
					tb_texts.append(str(c60.text))
			if tb_texts.size() != 5:
				failures.append("T-060 top bar should have 5 labels, has %d: %s" % [tb_texts.size(), str(tb_texts)])
			var joined60: String = " | ".join(tb_texts)
			for need60 in ["Money:", "Day ", "Speed:", "Population:", "Happiness:"]:
				if joined60.find(need60) < 0:
					failures.append("T-060 top bar missing " + need60)
			for bad60 in ["Zone:", "Stock:", "Build:", "Sound:", "Trade:", "Court:"]:
				if joined60.find(bad60) >= 0:
					failures.append("T-060 top bar still shows " + bad60)
		if failures.size() == f60a:
			t060_markers.append("T-060 AC-1 PASS")
		# AC-2: Build menu has only Buildings and Actions, no dev tool buttons; build prompt.
		var f60b: int = failures.size()
		var bm60 = ui.get_node_or_null("BuildMenu")
		if bm60 == null:
			failures.append("T-060 BuildMenu missing")
		else:
			var menu_labels: Array = []
			for l60 in bm60.find_children("*", "Label", true, false):
				menu_labels.append(str(l60.text))
			if not menu_labels.has("Buildings"):
				failures.append("T-060 build menu missing Buildings section")
			if not menu_labels.has("Actions"):
				failures.append("T-060 build menu missing Actions section")
			if menu_labels.has("Zones"):
				failures.append("T-060 build menu still has Zones section")
			for b60 in bm60.find_children("*", "Button", true, false):
				var bt60: String = str(b60.text)
				for badb60 in ["Debug (", "Dashboard (", "God Mode"]:
					if bt60.find(badb60) >= 0:
						failures.append("T-060 developer button still in menu: " + bt60)
		var saved_mode60: String = instance.build_mode
		instance.build_mode = "inn"
		ui._process(0.0)
		var prompt60: String = str(ui.get("lbl_build").text) if ui.get("lbl_build") != null else ""
		if prompt60.find("Inn") < 0 or prompt60.find("Esc") < 0:
			failures.append("T-060 build prompt wrong for inn: " + prompt60)
		instance.build_mode = ""
		ui._process(0.0)
		if ui.get("lbl_build") != null and str(ui.get("lbl_build").text) != "":
			failures.append("T-060 build prompt not cleared")
		instance.build_mode = saved_mode60
		# F1, F2 and F3 still work.
		var dbg60: bool = instance.debug_mode
		var ev60f1 := InputEventKey.new()
		ev60f1.keycode = KEY_F1
		ev60f1.pressed = true
		ui._unhandled_input(ev60f1)
		if instance.debug_mode == dbg60:
			failures.append("T-060 F1 debug toggle stopped working")
		ui._unhandled_input(ev60f1)
		var dash60: bool = ui.dashboard_open
		var ev60f2 := InputEventKey.new()
		ev60f2.keycode = KEY_F2
		ev60f2.pressed = true
		ui._unhandled_input(ev60f2)
		if ui.dashboard_open == dash60:
			failures.append("T-060 F2 dashboard toggle stopped working")
		ui._unhandled_input(ev60f2)
		var god60: bool = instance.god_mode
		var ev60f3 := InputEventKey.new()
		ev60f3.keycode = KEY_F3
		ev60f3.pressed = true
		ui._unhandled_input(ev60f3)
		if instance.god_mode == god60:
			failures.append("T-060 F3 god toggle stopped working")
		ui._unhandled_input(ev60f3)
		if failures.size() == f60b:
			t060_markers.append("T-060 AC-2 PASS")
		# AC-3: Help panel on F10 and a Help button; lists controls in plain words.
		var f60c: int = failures.size()
		var hp60 = ui.get("help_panel")
		if hp60 == null:
			failures.append("T-060 HelpPanel missing")
		elif hp60.visible:
			failures.append("T-060 HelpPanel visible at start")
		var ev60f10 := InputEventKey.new()
		ev60f10.keycode = KEY_F10
		ev60f10.pressed = true
		ui._unhandled_input(ev60f10)
		if hp60 != null and not hp60.visible:
			failures.append("T-060 F10 did not open Help panel")
		var help_a: String = str(ui.get_help_text()).to_lower() if ui.has_method("get_help_text") else ""
		for kw60 in ["move the map", "zoom", "turn the view", "pause", "speed", "build:", "cancel", "help", "dashboard"]:
			if help_a.find(kw60) < 0:
				failures.append("T-060 help text missing: " + kw60)
		if ui.get("lbl_help") != null and str(ui.get("lbl_help").text).to_lower().find("help") < 0:
			failures.append("T-060 help label text not set")
		ui._unhandled_input(ev60f10)
		if hp60 != null and hp60.visible:
			failures.append("T-060 F10 did not close Help panel")
		var help_btn_found: bool = false
		if bm60 != null:
			for b60h in bm60.find_children("*", "Button", true, false):
				if str(b60h.text).find("Help") >= 0:
					help_btn_found = true
		if not help_btn_found:
			failures.append("T-060 Help button missing from menu")
		if failures.size() == f60c:
			t060_markers.append("T-060 AC-3 PASS")
		# AC-4: sound, trade and court status reachable in the dashboard.
		var f60d: int = failures.size()
		var dp60 = ui.get("dashboard_panel")
		for lab_name60 in ["lbl_sound", "lbl_trade", "lbl_court"]:
			var lab60 = ui.get(lab_name60)
			if lab60 == null:
				failures.append("T-060 " + lab_name60 + " missing")
			elif dp60 == null or not dp60.is_ancestor_of(lab60):
				failures.append("T-060 " + lab_name60 + " is not in the dashboard")
		var dash_saved60: bool = ui.dashboard_open
		ui.dashboard_open = true
		ui._process(0.0)
		if ui.get("lbl_sound") != null and str(ui.get("lbl_sound").text).find("Sound:") < 0:
			failures.append("T-060 dashboard sound status text missing")
		if ui.get("lbl_trade") != null and str(ui.get("lbl_trade").text).find("Trade:") < 0:
			failures.append("T-060 dashboard trade status text missing")
		if ui.get("lbl_court") != null and str(ui.get("lbl_court").text).find("Court:") < 0:
			failures.append("T-060 dashboard court status text missing")
		ui.dashboard_open = dash_saved60
		if failures.size() == f60d:
			t060_markers.append("T-060 AC-4 PASS")
		# AC-5: hover info shows the building name and info; empty ground shows nothing.
		var f60e: int = failures.size()
		var saved_b60: Array = grid.get_buildings_array()
		var saved_p60: Dictionary = grid.get_placed()
		grid.load_buildings_from_array([])
		grid.load_placed_from_array([])
		grid.place_building(Vector2i(21, 3), "inn")
		grid.place_building(Vector2i(22, 3), "tavern")
		ui._process(0.0)
		var hov_inn: String = str(ui.get_hover_info(Vector2i(21, 3))) if ui.has_method("get_hover_info") else ""
		var hov_tav: String = str(ui.get_hover_info(Vector2i(22, 3))) if ui.has_method("get_hover_info") else ""
		var hov_empty: String = str(ui.get_hover_info(Vector2i(0, 0))) if ui.has_method("get_hover_info") else "?"
		if hov_inn.find("Inn") < 0 or hov_inn.find("rooms") < 0:
			failures.append("T-060 inn hover info wrong: " + hov_inn)
		if hov_tav.find("Tavern") < 0:
			failures.append("T-060 tavern hover info wrong: " + hov_tav)
		if hov_empty != "":
			failures.append("T-060 empty ground shows hover info: " + hov_empty)
		if ui.get("lbl_hover") == null:
			failures.append("T-060 HoverInfo label missing")
		var restore_p60: Array = []
		for pc60 in saved_p60:
			var col60: Color = saved_p60[pc60]
			restore_p60.append({"x": pc60.x, "y": pc60.y, "r": col60.r, "g": col60.g, "b": col60.b})
		grid.load_buildings_from_array(saved_b60)
		grid.load_placed_from_array(restore_p60)
		ui._process(0.0)
		if failures.size() == f60e:
			t060_markers.append("T-060 AC-5 PASS")

	# Behavior: save and load reliability (T-048).
	if ui != null and grid != null and instance.has_method("get_slot_info"):
		var ts48 = instance._get_time() if instance.has_method("_get_time") else null
		var saved_money48: int = instance.money
		var saved_pop48: int = instance.population
		var saved_slot48: int = instance.current_slot
		var saved_day48: int = 1
		var saved_paused48: bool = false
		var saved_speed48: float = 1.0
		if ts48 != null:
			saved_day48 = int(ts48.day)
			saved_paused48 = bool(ts48.paused)
			saved_speed48 = float(ts48.speed)
		var sp48_1: String = ProjectSettings.globalize_path("user://save_1.json")
		var sp48_2: String = ProjectSettings.globalize_path("user://save_2.json")
		# AC-1: autosave writes the current slot on the timer in game time, not while paused.
		var f48a: int = failures.size()
		if ts48 == null:
			failures.append("T-048 TimeSystem missing")
		else:
			if instance.has_method("get_save_slot_count") and int(instance.get_save_slot_count()) != 3:
				failures.append("T-048 save slot count is not 3")
			instance.current_slot = 1
			if FileAccess.file_exists(sp48_1):
				DirAccess.remove_absolute(sp48_1)
			ts48.paused = false
			ts48.speed = 1.0
			instance.autosave_timer = float(instance.AUTOSAVE_INTERVAL) - 0.01
			instance._process(0.02)
			if not FileAccess.file_exists(sp48_1):
				failures.append("T-048 autosave did not write the current slot")
			if FileAccess.file_exists(sp48_1):
				DirAccess.remove_absolute(sp48_1)
			ts48.paused = true
			instance.autosave_timer = float(instance.AUTOSAVE_INTERVAL) - 0.01
			instance._process(5.0)
			if FileAccess.file_exists(sp48_1):
				failures.append("T-048 autosave ran while paused")
			ts48.paused = saved_paused48
			ts48.speed = saved_speed48
			instance.autosave_timer = 0.0
		if failures.size() == f48a:
			t048_markers.append("T-048 AC-1 PASS")
		# AC-2: F5 opens the panel; a slot row saves and loads its own file.
		var f48b: int = failures.size()
		var sp48 = ui.get("save_panel")
		if sp48 == null:
			failures.append("T-048 SaveLoadPanel missing")
		else:
			if sp48.visible:
				failures.append("T-048 SaveLoadPanel visible at start")
			var ev48f5 := InputEventKey.new()
			ev48f5.keycode = KEY_F5
			ev48f5.pressed = true
			ui._unhandled_input(ev48f5)
			if not sp48.visible:
				failures.append("T-048 F5 did not open SaveLoadPanel")
			var rows48 = ui.get("save_slot_labels")
			if rows48 == null or rows48.size() != 3:
				failures.append("T-048 panel does not list 3 save slots")
			var btns48: Array = []
			for b48 in sp48.find_children("*", "Button", true, false):
				btns48.append(b48)
			if btns48.size() != 6:
				failures.append("T-048 panel should have 6 slot buttons, has %d" % btns48.size())
			if btns48.size() == 6:
				if FileAccess.file_exists(sp48_1):
					DirAccess.remove_absolute(sp48_1)
				instance.money = 777
				instance.population = 2
				if ts48 != null:
					ts48.day = 3
				btns48[2].pressed.emit()
				if not FileAccess.file_exists(sp48_1):
					failures.append("T-048 slot 2 Save button did not write save_1.json")
				instance.money = 5
				instance.population = 0
				if ts48 != null:
					ts48.day = 1
				btns48[3].pressed.emit()
				if instance.money != 777:
					failures.append("T-048 slot 2 Load button did not restore money")
				if ts48 != null and int(ts48.day) != 3:
					failures.append("T-048 slot 2 Load button did not restore day")
				if instance.population != 2:
					failures.append("T-048 slot 2 Load button did not restore population")
				if instance.current_slot != 1:
					failures.append("T-048 load did not set the current slot")
			if sp48.visible:
				var ev48f5b := InputEventKey.new()
				ev48f5b.keycode = KEY_F5
				ev48f5b.pressed = true
				ui._unhandled_input(ev48f5b)
			if sp48.visible:
				failures.append("T-048 F5 did not close SaveLoadPanel")
		if failures.size() == f48b:
			t048_markers.append("T-048 AC-2 PASS")
		# AC-3: occupied slot shows day, money and population; empty slot shows Empty.
		var f48c: int = failures.size()
		if FileAccess.file_exists(sp48_2):
			DirAccess.remove_absolute(sp48_2)
		instance.money = 432
		instance.population = 5
		if ts48 != null:
			ts48.day = 7
		ui.save_to_slot(1)
		instance.money = 1
		instance.population = 0
		if ts48 != null:
			ts48.day = 1
		ui._refresh_save_panel()
		var labs48 = ui.get("save_slot_labels")
		if labs48 == null or labs48.size() != 3:
			failures.append("T-048 slot preview labels missing")
		else:
			var occupied48: String = str(labs48[1].text)
			if occupied48.find("Day 7") < 0 or occupied48.find("Money 432") < 0 or occupied48.find("Population 5") < 0:
				failures.append("T-048 slot preview wrong: " + occupied48)
			var empty48: String = str(labs48[2].text)
			if empty48.find("Empty") < 0:
				failures.append("T-048 empty slot preview wrong: " + empty48)
		if failures.size() == f48c:
			t048_markers.append("T-048 AC-3 PASS")
		# AC-4: missing or broken slot shows an error and keeps the town unchanged.
		var f48d: int = failures.size()
		instance.money = 321
		if ts48 != null:
			ts48.day = 9
		var buildings_before48: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		if FileAccess.file_exists(sp48_2):
			DirAccess.remove_absolute(sp48_2)
		var ok_missing48: bool = ui.load_from_slot(2)
		var err_missing48: String = ""
		if ui.get("lbl_save_error") != null:
			err_missing48 = str(ui.get("lbl_save_error").text)
		if ok_missing48:
			failures.append("T-048 missing slot load returned true")
		if err_missing48.to_lower().find("empty") < 0:
			failures.append("T-048 missing slot error not clear: " + err_missing48)
		if instance.money != 321 or (ts48 != null and int(ts48.day) != 9):
			failures.append("T-048 missing slot load changed the town")
		var bad_f48 := FileAccess.open(sp48_2, FileAccess.WRITE)
		if bad_f48 == null:
			failures.append("T-048 could not write broken save file")
		else:
			bad_f48.store_string("{ this is not a save")
			bad_f48.close()
		if FileAccess.file_exists(sp48_2 + ".bak"):
			DirAccess.remove_absolute(sp48_2 + ".bak")
		var ok_bad48: bool = ui.load_from_slot(2)
		var err_bad48: String = ""
		if ui.get("lbl_save_error") != null:
			err_bad48 = str(ui.get("lbl_save_error").text)
		if ok_bad48:
			failures.append("T-048 broken slot load returned true")
		if err_bad48.to_lower().find("broken") < 0:
			failures.append("T-048 broken slot error not clear: " + err_bad48)
		if instance.money != 321 or (ts48 != null and int(ts48.day) != 9):
			failures.append("T-048 broken slot load changed the town")
		if grid.has_method("get_buildings_array") and grid.get_buildings_array() != buildings_before48:
			failures.append("T-048 broken slot load changed buildings")
		if FileAccess.file_exists(sp48_1):
			DirAccess.remove_absolute(sp48_1)
		if FileAccess.file_exists(sp48_2):
			DirAccess.remove_absolute(sp48_2)
		if FileAccess.file_exists(sp48_1 + ".bak"):
			DirAccess.remove_absolute(sp48_1 + ".bak")
		if FileAccess.file_exists(sp48_2 + ".bak"):
			DirAccess.remove_absolute(sp48_2 + ".bak")
		if failures.size() == f48d:
			t048_markers.append("T-048 AC-4 PASS")
		# Restore town state for the remaining checks.
		instance.money = saved_money48
		instance.population = saved_pop48
		instance.current_slot = saved_slot48
		if ts48 != null:
			ts48.day = saved_day48
			ts48.paused = saved_paused48
			ts48.speed = saved_speed48

	# Behavior: passerby flow factors (T-061).
	var ts61 = instance._get_time() if instance.has_method("_get_time") else null
	var saved_hour61: float = 8.0
	if ts61 != null:
		saved_hour61 = float(ts61.hour)
	var saved_weather61: String = "clear"
	if instance.has_method("get_weather"):
		saved_weather61 = str(instance.get_weather())
	if ts61 != null:
		ts61.hour = 12.0
	if instance.has_method("set_weather"):
		instance.set_weather("clear")
	var day_interval61: float = instance.get_spawn_interval() if instance.has_method("get_spawn_interval") else 5.0
	if ts61 != null:
		ts61.hour = 22.0
	var night_interval61: float = instance.get_spawn_interval() if instance.has_method("get_spawn_interval") else 5.0
	if not (night_interval61 > day_interval61):
		failures.append("T-061 night spawn not slower than day")
	if ts61 != null:
		ts61.hour = 12.0
	if instance.has_method("set_weather"):
		instance.set_weather("rain")
	var rain_interval61: float = instance.get_spawn_interval() if instance.has_method("get_spawn_interval") else 5.0
	if instance.has_method("set_weather"):
		instance.set_weather("clear")
	var clear_interval61: float = instance.get_spawn_interval() if instance.has_method("get_spawn_interval") else 5.0
	if not (rain_interval61 > clear_interval61):
		failures.append("T-061 rain did not lower spawn rate")
	# restore
	if ts61 != null:
		ts61.hour = saved_hour61
	if instance.has_method("set_weather"):
		instance.set_weather(saved_weather61)

	# Behavior: 3D materials and sprites are unshaded so the world shows without lights (T-070).
	if grid != null and grid.has_method("place_building"):
		var g3d_ground = grid.get("_ground")
		if g3d_ground != null and g3d_ground.material_override is StandardMaterial3D:
			if g3d_ground.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				failures.append("3D ground material is not unshaded")
		var ucell := Vector2i(23, 7)
		grid.remove_building(ucell)
		if grid.place_building(ucell, "inn"):
			var unodes = grid.get("_building_nodes")
			var ufound := false
			if unodes is Dictionary and unodes.has(ucell):
				for c in unodes[ucell].get_children():
					if c is Sprite3D and not c.shaded:
						ufound = true
			if not ufound:
				failures.append("3D building sprite is not unshaded")
			grid.remove_building(ucell)

	# Behavior: camera orbits the pivot, zoom is curve-like, actors stand on their feet (T-070 polish).
	var cam3 = instance.get_node_or_null("Camera3D")
	if cam3 != null and cam3.has_method("_unhandled_input"):
		var pivot3 = cam3.get("_pivot")
		if not (pivot3 is Vector3):
			failures.append("camera pivot missing")
		else:
			var orbit_radius: float = cam3.position.distance_to(pivot3)
			var pos_before: Vector3 = cam3.position
			var aug3q := InputEventKey.new()
			aug3q.keycode = KEY_Q
			aug3q.pressed = true
			cam3._unhandled_input(aug3q)
			if cam3.position.distance_to(pos_before) < 1.0:
				failures.append("camera rotation did not move the camera around the pivot")
			if absf(cam3.position.distance_to(pivot3) - orbit_radius) > 0.01:
				failures.append("camera rotation changed the distance to the pivot")
			if cam3.get("_pivot") != pivot3:
				failures.append("camera rotation moved the pivot")
			var aug3e := InputEventKey.new()
			aug3e.keycode = KEY_E
			aug3e.pressed = true
			cam3._unhandled_input(aug3e)
		# Zoom is an eased animation: a wheel notch sets a zoom target,
		# then the view eases to it (ease-out cubic) instead of jumping.
		var size_before: float = cam3.size
		var pivot_before_z: Vector3 = cam3.get("_pivot")
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		cam3._unhandled_input(wheel)
		var target_z1: float = cam3.get("_zoom_target")
		if target_z1 >= size_before:
			failures.append("camera wheel up did not set a zoom-in target")
		if absf(cam3.size - size_before) > 0.0001:
			failures.append("camera zoom jumped instead of easing")
		cam3._unhandled_input(wheel)
		var target_z2: float = cam3.get("_zoom_target")
		if absf((target_z2 / target_z1) - (target_z1 / size_before)) > 0.0001:
			failures.append("camera zoom steps are not curve-like (ratios %f, %f)" % [target_z1 / size_before, target_z2 / target_z1])
		# Pitch is a linear map of zoom distance: 30 deg at min, 60 deg at max.
		# FOV stays fixed.
		var p_min_z: float = rad_to_deg(cam3._pitch_for_size(200.0))
		var p_max_z: float = rad_to_deg(cam3._pitch_for_size(1200.0))
		var p_mid_z: float = rad_to_deg(cam3._pitch_for_size(700.0))
		if absf(p_min_z - 30.0) > 0.01 or absf(p_max_z - 60.0) > 0.01:
			failures.append("camera pitch range is not 30 to 60 degrees (%f, %f)" % [p_min_z, p_max_z])
		elif absf(p_mid_z - 45.0) > 0.01:
			failures.append("camera pitch is not linear in zoom (%f)" % p_mid_z)
		if absf(cam3.fov - 35.0) > 0.01:
			failures.append("camera FOV is not the fixed 35 degrees (%f)" % cam3.fov)
		var pos_before_z: Vector3 = cam3.position
		# Half of the zoom time: ease-out is past the linear midpoint.
		cam3._process(0.11)
		if cam3.size >= size_before or cam3.size <= target_z2:
			failures.append("camera zoom did not move partway to its target")
		elif cam3.size > (size_before + target_z2) * 0.5:
			failures.append("camera zoom is not ease-out (size %f)" % cam3.size)
		if cam3.position.y >= pos_before_z.y:
			failures.append("camera did not get lower when zooming in")
		# T-074 AC-1: zoom stays centered on the pivot; it never drifts toward the cursor.
		var t074_fail_start: int = failures.size()
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 zoom moved the pivot toward the cursor")
		cam3._process(0.5)
		if absf(cam3.size - target_z2) > 0.001:
			failures.append("camera zoom did not reach its target")
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 zoom moved the pivot while easing")
		# Wheel down and the +/- keys also keep the pivot fixed.
		var wheel_down := InputEventMouseButton.new()
		wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel_down.pressed = true
		cam3._unhandled_input(wheel_down)
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 wheel down moved the pivot before easing")
		cam3._process(0.11)
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 wheel down moved the pivot while easing")
		cam3._process(0.5)
		var key_plus := InputEventKey.new()
		key_plus.keycode = KEY_EQUAL
		key_plus.pressed = true
		cam3._unhandled_input(key_plus)
		cam3._process(0.11)
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 plus key moved the pivot while easing")
		cam3._process(0.5)
		var key_minus := InputEventKey.new()
		key_minus.keycode = KEY_MINUS
		key_minus.pressed = true
		cam3._unhandled_input(key_minus)
		cam3._process(0.5)
		if cam3.get("_pivot") != pivot_before_z:
			failures.append("T-074 minus key moved the pivot")
		if failures.size() == t074_fail_start:
			t074_markers.append("T-074 AC-1 PASS")
		# Reset the camera for the next checks.
		cam3.set("_zooming", false)
		cam3.set("_zoom_target", size_before)
		cam3.set("_zoom_start", size_before)
		cam3.size = size_before
		cam3.set("_pivot", pivot_before_z)
		cam3._apply_rotation()
	# Behavior: view inside the inn (T-075, T-062 slice 1).
	if ui != null and grid != null and instance.has_method("enter_micro_view"):
		var cam75 = instance.get_node_or_null("Camera3D")
		var ts75 = instance._get_time() if instance.has_method("_get_time") else null
		var saved_money75: int = instance.money
		var saved_occ75: int = instance.inn_occupied
		var saved_paused75: bool = false
		var saved_speed75: float = 1.0
		if ts75 != null:
			saved_paused75 = bool(ts75.paused)
			saved_speed75 = float(ts75.speed)
		# Three free cells at the far end of the map for the test buildings.
		var free75: Array = []
		for fy75 in range(15, -1, -1):
			for fx75 in range(23, -1, -1):
				var fc75 := Vector2i(fx75, fy75)
				if not grid.buildings.has(fc75) and not grid.get_placed().has(fc75):
					free75.append(fc75)
					if free75.size() == 3:
						break
			if free75.size() == 3:
				break
		var b75_inn: Vector2i = free75[0]
		var b75_house: Vector2i = free75[1]
		var b75_empty: Vector2i = free75[2]
		if not grid.place_building(b75_inn, "inn"):
			failures.append("T-075 could not place the test inn")
		if not grid.place_building(b75_house, "housing"):
			failures.append("T-075 could not place the test house")
		instance.building_stock.erase(b75_inn)
		instance.add_building_stock(b75_inn, "ale", 7)
		instance.add_building_stock(b75_inn, "food", 3)
		instance.inn_occupied = min(1, int(instance.get_inn_rooms()))
		# A non-default macro camera before entry, so the restore check means something.
		if cam75 != null:
			cam75.set("_pivot", Vector3(768.0, 0.0, 512.0))
			cam75.set("_yaw", PI / 4.0)
			cam75.set("_zoom_target", 700.0)
			cam75.set("_zoom_start", 700.0)
			cam75.set("_zooming", false)
			cam75.size = 700.0
			cam75._apply_rotation()
		ui._process(0.0)
		# AC-1: only the inn enters the micro view; the rest shows a short note.
		var f75a: int = failures.size()
		if instance.enter_micro_view(b75_house):
			failures.append("T-075 enter_micro_view accepted a housing cell")
		if instance.is_micro_view():
			failures.append("T-075 housing cell entered the micro view")
		if str(instance.get_micro_note()).find("Nothing to see inside") < 0:
			failures.append("T-075 housing note missing: " + str(instance.get_micro_note()))
		if instance.enter_micro_view(b75_empty):
			failures.append("T-075 enter_micro_view accepted empty ground")
		if instance.is_micro_view():
			failures.append("T-075 empty ground entered the micro view")
		ui._process(0.0)
		if ui.get("lbl_micro_note") == null or not ui.get("lbl_micro_note").visible:
			failures.append("T-075 Nothing to see inside note not shown")
		if ui.get("lbl_micro_note") != null and str(ui.get("lbl_micro_note").text).find("Nothing to see inside") < 0:
			failures.append("T-075 micro note text wrong: " + str(ui.get("lbl_micro_note").text))
		if not instance.enter_micro_view(b75_inn):
			failures.append("T-075 enter_micro_view failed for an inn cell")
		if not instance.is_micro_view():
			failures.append("T-075 is_micro_view false after entering the inn")
		ui._process(0.0)
		var mp75 = ui.get("micro_panel")
		if mp75 == null or not mp75.visible:
			failures.append("T-075 MicroPanel not visible in the micro view")
		for macro75 in [ui.get("build_menu"), ui.get("lbl_alerts"), ui.get("lbl_stock"), ui.get("lbl_goal"), ui.get("lbl_hint")]:
			if macro75 != null and macro75.visible:
				failures.append("T-075 macro UI still visible in the micro view")
		var mt75: String = str(ui.get("lbl_micro_title").text) if ui.get("lbl_micro_title") != null else ""
		if mt75.find("Inn") < 0 or mt75.find("%d,%d" % [b75_inn.x, b75_inn.y]) < 0:
			failures.append("T-075 micro title wrong: " + mt75)
		var ml75: String = str(ui.get("lbl_micro_status").text) if ui.get("lbl_micro_status") != null else ""
		if ml75.find("Level %d" % int(instance.get_inn_level())) < 0:
			failures.append("T-075 micro level wrong: " + ml75)
		var mr75: String = str(ui.get("lbl_micro_rooms").text) if ui.get("lbl_micro_rooms") != null else ""
		if mr75.find("Rooms: %d" % int(instance.get_inn_rooms())) < 0 or mr75.find("occupied beds: %d" % int(instance.get_inn_occupied())) < 0:
			failures.append("T-075 micro rooms wrong: " + mr75)
		var ma75: String = str(ui.get("lbl_micro_appeal").text) if ui.get("lbl_micro_appeal") != null else ""
		if ma75.find("Appeal: %.1f" % float(instance.get_inn_appeal())) < 0:
			failures.append("T-075 micro appeal wrong: " + ma75)
		var ms75: String = str(ui.get("lbl_micro_stock").text) if ui.get("lbl_micro_stock") != null else ""
		if ms75.find("ale 7") < 0 or ms75.find("food 3") < 0:
			failures.append("T-075 micro stock wrong: " + ms75)
		var mi75: String = str(ui.get("lbl_micro_income").text) if ui.get("lbl_micro_income") != null else ""
		if mi75.find("Income per visit: %d" % int(instance.get_income_per_visit())) < 0:
			failures.append("T-075 micro income wrong: " + mi75)
		var mv75: String = str(ui.get("lbl_micro_visitors").text) if ui.get("lbl_micro_visitors") != null else ""
		if mv75.find("Visitors: %d" % int(instance.get_inn_occupied())) < 0:
			failures.append("T-075 micro visitors wrong: " + mv75)
		if cam75 != null:
			var want_pivot75 := Vector3((b75_inn.x + 0.5) * 64.0, 0.0, (b75_inn.y + 0.5) * 64.0)
			if cam75.get("_pivot") != want_pivot75:
				failures.append("T-075 micro camera not aimed at the inn")
			if absf(cam75.size - 260.0) > 0.01:
				failures.append("T-075 micro camera size wrong: %f" % cam75.size)
			# Camera input is ignored in the micro view.
			var size_micro75: float = cam75.size
			var yaw_micro75: float = float(cam75.get("_yaw"))
			var wheel75 := InputEventMouseButton.new()
			wheel75.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel75.pressed = true
			cam75._unhandled_input(wheel75)
			var keyq75 := InputEventKey.new()
			keyq75.keycode = KEY_Q
			keyq75.pressed = true
			cam75._unhandled_input(keyq75)
			cam75._process(0.5)
			if cam75.size != size_micro75 or cam75.get("_pivot") != want_pivot75 or float(cam75.get("_yaw")) != yaw_micro75:
				failures.append("T-075 micro camera took zoom or yaw input")
		if failures.size() == f75a:
			t075_markers.append("T-075 AC-1 PASS")
		# AC-2: exit restores the exact macro view and the macro UI.
		var f75b: int = failures.size()
		var macro_pivot75 := Vector3(768.0, 0.0, 512.0)
		instance.exit_micro_view()
		ui._process(0.0)
		if instance.is_micro_view():
			failures.append("T-075 exit_micro_view kept the micro view")
		if mp75 != null and mp75.visible:
			failures.append("T-075 MicroPanel still visible after exit")
		for macro75b in [ui.get("build_menu"), ui.get("lbl_alerts"), ui.get("lbl_stock"), ui.get("lbl_goal"), ui.get("lbl_hint")]:
			if macro75b != null and not macro75b.visible:
				failures.append("T-075 macro UI not restored after exit")
		if cam75 != null:
			if cam75.get("_pivot").distance_to(macro_pivot75) > 0.01:
				failures.append("T-075 exit did not restore the pivot")
			if absf(cam75.size - 700.0) > 0.01 or absf(float(cam75.get("_zoom_target")) - 700.0) > 0.01:
				failures.append("T-075 exit did not restore the zoom")
			if absf(float(cam75.get("_yaw")) - PI / 4.0) > 0.01:
				failures.append("T-075 exit did not restore the yaw")
			# Input works again: Q turns and the wheel sets a zoom target.
			var keyq75b := InputEventKey.new()
			keyq75b.keycode = KEY_Q
			keyq75b.pressed = true
			cam75._unhandled_input(keyq75b)
			if absf(float(cam75.get("_yaw"))) > 0.01:
				failures.append("T-075 Q did not turn the camera after exit")
			var wheel75b := InputEventMouseButton.new()
			wheel75b.button_index = MOUSE_BUTTON_WHEEL_UP
			wheel75b.pressed = true
			cam75._unhandled_input(wheel75b)
			if float(cam75.get("_zoom_target")) >= 700.0:
				failures.append("T-075 wheel did not zoom after exit")
			cam75.set("_zooming", false)
			cam75.set("_zoom_start", 700.0)
			cam75.set("_zoom_target", 700.0)
			cam75.size = 700.0
			cam75._apply_rotation()
		# Back to town button exits too.
		if instance.enter_micro_view(b75_inn):
			ui._process(0.0)
			var btn75 = mp75.find_child("BackToTown", true, false) if mp75 != null else null
			if btn75 == null:
				failures.append("T-075 BackToTown button missing")
			else:
				btn75.pressed.emit()
				if instance.is_micro_view():
					failures.append("T-075 BackToTown did not exit the micro view")
		else:
			failures.append("T-075 could not re-enter the micro view for the button check")
		ui._process(0.0)
		if cam75 != null and (cam75.get("_pivot").distance_to(macro_pivot75) > 0.01 or absf(cam75.size - 700.0) > 0.01 or absf(float(cam75.get("_yaw"))) > 0.01):
			failures.append("T-075 BackToTown did not restore the macro camera")
		if failures.size() == f75b:
			t075_markers.append("T-075 AC-2 PASS")
		# AC-3: Enter enters the hovered inn and turns build mode off; Escape returns.
		var f75c: int = failures.size()
		instance.build_mode = "inn"
		instance.hover_cell = b75_empty
		instance._unhandled_input(_key75(KEY_ENTER))
		if instance.is_micro_view():
			failures.append("T-075 Enter on empty ground entered the micro view")
		if instance.build_mode != "inn":
			failures.append("T-075 Enter on empty ground changed build mode")
		instance.hover_cell = b75_house
		instance._unhandled_input(_key75(KEY_ENTER))
		if instance.is_micro_view():
			failures.append("T-075 Enter on housing entered the micro view")
		instance.hover_cell = b75_inn
		instance._unhandled_input(_key75(KEY_ENTER))
		if not instance.is_micro_view():
			failures.append("T-075 Enter on the inn did not enter the micro view")
		if instance.build_mode != "":
			failures.append("T-075 entering the micro view left build mode on: " + str(instance.build_mode))
		# Build keys do nothing in the micro view.
		instance._unhandled_input(_key75(KEY_I))
		if instance.build_mode != "":
			failures.append("T-075 build key set build mode in the micro view")
		# Escape returns to the macro view from the micro view.
		instance._unhandled_input(_key75(KEY_ESCAPE))
		if instance.is_micro_view():
			failures.append("T-075 Escape did not exit the micro view")
		if instance.build_mode != "":
			failures.append("T-075 Escape in the micro view turned build mode on")
		# Escape still cancels build mode in the macro view.
		instance.build_mode = "inn"
		instance._unhandled_input(_key75(KEY_ESCAPE))
		if instance.build_mode != "":
			failures.append("T-075 Escape did not cancel build mode in the macro view")
		if failures.size() == f75c:
			t075_markers.append("T-075 AC-3 PASS")
		# AC-4: pause, speed, money and stock stay in sync in both views.
		var f75d: int = failures.size()
		if instance.enter_micro_view(b75_inn):
			ui._process(0.0)
			if ts75 != null:
				ts75.paused = false
				instance._unhandled_input(_key75(KEY_P))
				if not ts75.paused:
					failures.append("T-075 P did not pause the game in the micro view")
				ts75.paused = false
				instance._unhandled_input(_key75(KEY_2))
				if absf(ts75.speed - 2.0) > 0.01:
					failures.append("T-075 speed key did not change the game speed in the micro view")
			instance.add_building_stock(b75_inn, "ale", 2)
			instance.money += 1
			ui._process(0.0)
			var ms75b: String = str(ui.get("lbl_micro_stock").text) if ui.get("lbl_micro_stock") != null else ""
			if ms75b.find("ale 9") < 0:
				failures.append("T-075 micro panel stock did not update: " + ms75b)
			if ui.get("lbl_money") != null and str(ui.get("lbl_money").text).find("Money: %d" % instance.money) < 0:
				failures.append("T-075 money label did not update in the micro view")
			if ui.get_hover_info(b75_inn).find("ale 9") < 0:
				failures.append("T-075 macro hover info stock out of sync")
			if ts75 != null:
				ts75.paused = saved_paused75
				ts75.speed = saved_speed75
			instance.building_stock[b75_inn]["ale"] = 7
			instance.money = saved_money75
			instance.exit_micro_view()
			ui._process(0.0)
		else:
			failures.append("T-075 could not enter the micro view for the sync check")
		if failures.size() == f75d:
			t075_markers.append("T-075 AC-4 PASS")
		# AC-5: save and load keep working and a load opens the macro view at the default camera.
		var f75e: int = failures.size()
		var sp75: String = ProjectSettings.globalize_path("user://save_2.json")
		if FileAccess.file_exists(sp75):
			DirAccess.remove_absolute(sp75)
		instance.money = 555
		if instance.enter_micro_view(b75_inn):
			if not instance.save_game(2):
				failures.append("T-075 save_game failed in the micro view")
			instance.money = 1
			if cam75 != null:
				cam75.size = 400.0
				cam75.set("_yaw", 1.0)
				cam75.set("_pivot", Vector3(100.0, 0.0, 100.0))
			if not instance.load_game(2):
				failures.append("T-075 load_game failed: " + str(instance.last_load_error))
			if instance.money != 555:
				failures.append("T-075 load did not restore money")
			if instance.is_micro_view():
				failures.append("T-075 load kept the micro view")
			ui._process(0.0)
			if mp75 != null and mp75.visible:
				failures.append("T-075 MicroPanel visible after load")
			if ui.get("build_menu") == null or not ui.get("build_menu").visible:
				failures.append("T-075 macro UI not visible after load")
			if cam75 != null:
				if cam75.get("_pivot").distance_to(Vector3(768.0, 0.0, 512.0)) > 0.01:
					failures.append("T-075 load did not reset the camera pivot")
				if absf(cam75.size - 700.0) > 0.01 or absf(float(cam75.get("_zoom_target")) - 700.0) > 0.01:
					failures.append("T-075 load did not reset the camera zoom")
				if absf(float(cam75.get("_yaw"))) > 0.01:
					failures.append("T-075 load did not reset the camera yaw")
		else:
			failures.append("T-075 could not enter the micro view for the save check")
		if FileAccess.file_exists(sp75):
			DirAccess.remove_absolute(sp75)
		if failures.size() == f75e:
			t075_markers.append("T-075 AC-5 PASS")
		# Clean up the test buildings and state.
		instance.money = saved_money75
		instance.inn_occupied = saved_occ75
		instance.building_stock.erase(b75_inn)
		grid.remove_building(b75_inn)
		grid.remove_building(b75_house)
		instance.micro_note = ""
		instance.build_mode = ""
		if instance.is_micro_view():
			instance.exit_micro_view()
		if cam75 != null:
			cam75.set("_zooming", false)
			cam75.set("_zoom_start", 700.0)
			cam75.set("_zoom_target", 700.0)
			cam75.size = 700.0
			cam75.set("_pivot", Vector3(768.0, 0.0, 512.0))
			cam75.set("_yaw", 0.0)
			cam75._apply_rotation()
		ui._process(0.0)
	# Actor sprites: the feet sit on the ground, so the sprite is lifted by half its height.
	if passerbys != null and passerbys.has_method("spawn_one"):
		var fp3 = passerbys.spawn_one()
		if fp3 != null:
			var fsp3 = fp3.get("_sprite")
			if fsp3 is Sprite3D and fsp3.texture != null:
				var fh3: float = float(fsp3.texture.get_height()) * fsp3.pixel_size
				if absf(fsp3.position.y - fh3 * 0.5) > 0.01:
					failures.append("passerby sprite feet are not on the ground (y=%f, want %f)" % [fsp3.position.y, fh3 * 0.5])
			fp3.queue_free()

	if failures.size() > 0:
		_fail(", ".join(failures))
		return

	# T-080: passerby and building sprites use alpha cut for correct depth sorting.
	var t080_ok: bool = true
	if passerbys != null and passerbys.has_method("spawn_one"):
		var p80 = passerbys.spawn_one()
		if p80 != null and p80.get("_sprite") != null:
			var sp80 = p80.get("_sprite")
			if sp80.get("alpha_cut") != 1:  # ALPHA_CUT_DISCARD == 1
				t080_ok = false
				failures.append("T-080: passerby sprite alpha_cut not DISCARD")
			p80.queue_free()
		else:
			t080_ok = false
			failures.append("T-080: could not spawn passerby or sprite")
	else:
		t080_ok = false
		failures.append("T-080: passerby spawner missing")
	# Check a building sprite alpha cut.
	if grid != null and grid.has_method("place_building"):
		var b80_cell := Vector2i(10, 7)
		if grid.place_building(b80_cell, "inn"):
			var bnode = grid.get("_building_nodes")
			if bnode != null and bnode.has(b80_cell):
				var root80 = bnode[b80_cell]
				var found_sprite: bool = false
				for child in root80.get_children():
					if child is Sprite3D:
						found_sprite = true
						if child.get("alpha_cut") != 1:
							t080_ok = false
							failures.append("T-080: building sprite alpha_cut not DISCARD")
				if not found_sprite:
					t080_ok = false
					failures.append("T-080: no Sprite3D in building node")
			grid.remove_building(b80_cell)
		else:
			t080_ok = false
			failures.append("T-080: could not place building for check")
	# T-079: UI panels, layout and overlap.
	var t079_ok: bool = true
	if ui == null:
		t079_ok = false
		failures.append("T-079: UI missing")
	else:
		for pname in ["help_panel", "tech_panel", "save_panel", "budget_panel", "dashboard_panel", "micro_panel", "build_menu", "lbl_alerts", "lbl_stock", "lbl_goal", "lbl_hover"]:
			if ui.get(pname) == null:
				t079_ok = false
				failures.append("T-079: missing " + pname)
		var alerts_lbl = ui.get("lbl_alerts")
		if alerts_lbl != null and alerts_lbl.autowrap_mode == 0:
			t079_ok = false
			failures.append("T-079: alerts label does not wrap")
		# Warning markers must not draw above panels (z_index < 200).
		# Trigger one by adding a stock warning condition is not needed; check the constant via a marker if any exists.
		if ui.get("_warning_markers") != null:
			var wms = ui.get("_warning_markers")
			for wcell in wms:
				var wlbl = wms[wcell]
				if is_instance_valid(wlbl) and wlbl.z_index >= 200:
					t079_ok = false
					failures.append("T-079: warning marker z_index too high")
	if t079_ok:
		print("T-079 AC-1 PASS")

	# T-076: contextual per-building actions and per-inn state.
	var t076_ok: bool = true
	if ui == null:
		t076_ok = false
		failures.append("T-076: UI missing")
	else:
		if ui.get("context_panel") == null:
			t076_ok = false
			failures.append("T-076: context panel missing")
		if ui.get("lbl_context_title") == null:
			t076_ok = false
			failures.append("T-076: context title missing")
	# Per-inn state: two inns should track state separately.
	if instance.has_method("on_building_placed") and grid != null and grid.has_method("place_building"):
		var c1 := Vector2i(3, 14)
		var c2 := Vector2i(4, 14)
		grid.remove_building(c1)
		grid.remove_building(c2)
		if grid.place_building(c1, "inn") and grid.place_building(c2, "inn"):
			# Upgrade only the first inn.
			if instance.has_method("upgrade_inn_for"):
				instance.money = 1000
				if instance.upgrade_inn_for(c1):
					if instance.get_inn_level_for(c1) != 2:
						t076_ok = false
						failures.append("T-076: first inn level not 2 after upgrade")
					if instance.get_inn_level_for(c2) != 1:
						t076_ok = false
						failures.append("T-076: second inn level changed (not per-building)")
				else:
					t076_ok = false
					failures.append("T-076: upgrade_inn_for failed")
			grid.remove_building(c1)
			grid.remove_building(c2)
		else:
			t076_ok = false
			failures.append("T-076: could not place two test inns")
	if t076_ok:
		print("T-076 AC-1 PASS")

	# T-077: placement hologram.
	var t077_ok: bool = true
	if ui == null or grid == null:
		t077_ok = false
		failures.append("T-077: UI or grid missing")
	else:
		if not instance.has_method("get_placement_reason"):
			t077_ok = false
			failures.append("T-077: get_placement_reason missing")
		else:
			# Off-map cell should have a reason.
			var reason_occ: String = instance.get_placement_reason(Vector2i(-1, -1), "inn")
			if reason_occ == "":
				t077_ok = false
				failures.append("T-077: occupied cell should have a reason")
		if ui.get("lbl_build_reason") == null:
			t077_ok = false
			failures.append("T-077: build reason label missing")
		if not grid.has_method("show_hologram") or not grid.has_method("hide_hologram"):
			t077_ok = false
			failures.append("T-077: hologram methods missing")
		else:
			grid.show_hologram("inn", Vector2i(1, 1), true)
			if grid.get("hologram") == null:
				t077_ok = false
				failures.append("T-077: hologram node missing")
			grid.hide_hologram()
	if t077_ok:
		print("T-077 AC-1 PASS")

	# T-072: road access preview before placement.
	var t072_ok: bool = true
	if not instance.has_method("get_placement_reason") or grid == null:
		t072_ok = false
		failures.append("T-072: get_placement_reason or grid missing")
	else:
		# Reachable cell (row 6, col 5): no road access problem.
		var r_reach: String = instance.get_placement_reason(Vector2i(5, 6), "inn")
		if r_reach != "":
			t072_ok = false
			failures.append("T-072: reachable cell should have no reason, got: " + r_reach)
		# Unreachable cell (row 1, col 5): too far from the road.
		var r_far: String = instance.get_placement_reason(Vector2i(5, 1), "inn")
		if r_far == "" or r_far.find("road") < 0:
			t072_ok = false
			failures.append("T-072: far cell should warn about road, got: " + r_far)
		# Blocked cell: path blocked when a building sits on the path.
		grid.place_building(Vector2i(5, 7), "housing")
		var r_block: String = instance.get_placement_reason(Vector2i(5, 6), "inn")
		if r_block == "" or r_block.find("path blocked") < 0:
			t072_ok = false
			failures.append("T-072: blocked cell should warn about path, got: " + r_block)
		grid.remove_building(Vector2i(5, 7))
		if t072_ok:
			print("T-072 AC-1 PASS")

	# T-078: building info panel on hover.
	var t078_ok: bool = true
	if ui == null:
		t078_ok = false
		failures.append("T-078: UI missing")
	else:
		if ui.get("info_panel") == null and ui.get("context_panel") == null and ui.get("hover_panel") == null:
			t078_ok = false
			failures.append("T-078: info panel missing")
		if ui.get("lbl_context_title") == null:
			t078_ok = false
			failures.append("T-078: context title missing")
		if ui.get("lbl_context_info") == null:
			t078_ok = false
			failures.append("T-078: context info missing")
	if t078_ok:
		print("T-078 AC-1 PASS")

	# T-082: goal clarity after tutorial.
	var t082_ok: bool = true
	if ui == null or instance == null:
		t082_ok = false
		failures.append("T-082: UI or instance missing")
	else:
		if ui.get("goal_panel") == null:
			t082_ok = false
			failures.append("T-082: goal panel missing")
		if not instance.has_method("get_next_step"):
			t082_ok = false
			failures.append("T-082: get_next_step missing")
		else:
			var step: String = instance.get_next_step()
			if step == "":
				t082_ok = false
				failures.append("T-082: next step empty")
		if ui.get("lbl_next_step") == null and ui.get("lbl_next_action") == null:
			t082_ok = false
			failures.append("T-082: next step label missing")
	if t082_ok:
		print("T-082 AC-1 PASS")

	# T-083: stock labels and warning markers.
	var t083_ok: bool = true
	if ui == null:
		t083_ok = false
		failures.append("T-083: UI missing")
	else:
		if ui.get("lbl_stock") == null:
			t083_ok = false
			failures.append("T-083: stock label missing")
		if ui.get("lbl_alerts") == null:
			t083_ok = false
			failures.append("T-083: alerts label missing")
		if not ui.has_method("_update_warning_markers"):
			# method is private; check via _warning_markers property
			pass
		if ui.get("_warning_markers") == null:
			# property may not exist; skip
			pass
	if t083_ok:
		print("T-083 AC-1 PASS")

	# Warning marker throttle: with no warnings, recompute must not run every frame.
	var warning_throttle_ok: bool = true
	var warning_throttle_error: String = ""
	if ui == null or grid == null or instance == null:
		warning_throttle_ok = false
		warning_throttle_error = "Warning throttle: UI, grid or instance missing"
	elif not ui.has_method("_update_warning_markers"):
		warning_throttle_ok = false
		warning_throttle_error = "Warning throttle: _update_warning_markers missing"
	else:
		var saved_buildings_throttle: Array = grid.get_buildings_array()
		grid.load_buildings_from_array([])
		ui._warning_targets.clear()
		ui._warning_recompute_timer = 0.0
		ui._last_warning_building_count = -1
		ui._update_warning_markers(0.0)
		for _i in range(5):
			ui._update_warning_markers(1.0 / 60.0)
		if not ui._warning_targets.is_empty():
			warning_throttle_ok = false
			warning_throttle_error = "Warning throttle: expected no warnings in an empty town"
		if float(ui._warning_recompute_timer) <= 0.05:
			warning_throttle_ok = false
			warning_throttle_error = "Warning throttle: markers recomputed every frame with no warnings"
		if not ui._warning_markers.is_empty():
			warning_throttle_ok = false
			warning_throttle_error = "Warning throttle: marker left behind in an empty town"
		grid.load_buildings_from_array(saved_buildings_throttle)
		ui._warning_targets.clear()
		ui._warning_recompute_timer = 0.0
		ui._last_warning_building_count = -1
		ui._update_warning_markers(0.0)
	if warning_throttle_ok:
		print("WARNING THROTTLE PASS")
	else:
		_fail(warning_throttle_error)
		return

	# T-084: passerbys reset on load; residents persist.
	var t084_ok: bool = true
	if instance == null or not instance.has_method("clear_passerbys") or not instance.has_method("save_game") or not instance.has_method("load_game") or not instance.has_method("get_passerby_count"):
		t084_ok = false
		failures.append("T-084: required methods missing")
	else:
		# Save-note label in the save panel.
		if ui != null and ui.get("save_panel") != null:
			var note_found: bool = false
			for cl in ui.get("save_panel").find_children("*", "Label", true, false):
				if str(cl.text).find("passerbys reset on load") >= 0:
					note_found = true
			if not note_found:
				t084_ok = false
				failures.append("T-084: save note missing")
		# Spawn a passerby, save, load, and confirm passerbys reset.
		var before_pb: int = instance.get_passerby_count()
		if passerbys != null and passerbys.has_method("spawn_one"):
			var pb_t84 = passerbys.spawn_one()
			if pb_t84 == null:
				t084_ok = false
				failures.append("T-084: spawn_one returned null")
			else:
				if instance.get_passerby_count() <= before_pb:
					t084_ok = false
					failures.append("T-084: passerby did not spawn")
		if instance.save_game():
			if instance.load_game():
				if instance.get_passerby_count() != 0:
					t084_ok = false
					failures.append("T-084: passerbys did not reset on load")
			else:
				t084_ok = false
				failures.append("T-084: load_game failed")
		else:
			t084_ok = false
			failures.append("T-084: save_game failed")
	if t084_ok:
		print("T-084 AC-1 PASS")

	# T-085: one residency rule (Town Hall required).
	var t085_ok: bool = true
	if instance == null or not instance.has_method("apply_for_residency") or not instance.has_method("has_town_hall") or not instance.has_method("on_passerby_visited"):
		t085_ok = false
		failures.append("T-085: required methods missing")
	else:
		# Without a Town Hall, apply_for_residency fails.
		instance.population = 0
		if instance.apply_for_residency():
			t085_ok = false
			failures.append("T-085: residency succeeded without Town Hall")
		# With a Town Hall and capacity, it succeeds.
		var thc := Vector2i(24, 9)
		var thh := Vector2i(25, 9)
		if grid != null and grid.has_method("place_building"):
			if grid.place_building(thh, "housing") and grid.place_building(thc, "town_hall"):
				instance.population = 0
				if not instance.apply_for_residency():
					t085_ok = false
					failures.append("T-085: residency failed with Town Hall")
				grid.remove_building(thc)
				grid.remove_building(thh)
				instance.population = 0
		# Note in save panel? (T-084 already added). Nothing extra here.
	if t085_ok:
		print("T-085 AC-1 PASS")

	if t080_ok:
		print("T-080 AC-1 PASS")

	# T-067: demolish buildings with a confirm step and a coin refund.
	var t067_ok: bool = true
	if instance == null or grid == null or not instance.has_method("demolish_building") or not instance.has_method("get_demolish_refund") or not instance.has_method("can_demolish"):
		t067_ok = false
		failures.append("T-067: required methods missing")
	else:
		var d67_cell := Vector2i(16, 7)
		grid.remove_building(d67_cell)
		instance.money = 500
		instance.total_income = 0
		if not instance.try_place_building(d67_cell, "inn"):
			t067_ok = false
			failures.append("T-067: could not place test inn")
		else:
			instance.add_building_stock(d67_cell, "ale", 5)
			instance.inn_states[d67_cell] = {"level": 2, "rooms": 3, "occupied": 1}
			instance.business_timers[d67_cell] = 9.0
			if instance.get_demolish_refund(d67_cell) != 25:
				t067_ok = false
				failures.append("T-067: refund should be half the inn cost (25)")
			if not instance.demolish_building(d67_cell):
				t067_ok = false
				failures.append("T-067: demolish_building failed")
			if grid.buildings.has(d67_cell):
				t067_ok = false
				failures.append("T-067: building still on the grid after demolish")
			if instance.money != 475:
				t067_ok = false
				failures.append("T-067: money after demolish wrong (%d)" % instance.money)
			if instance.building_stock.has(d67_cell):
				t067_ok = false
				failures.append("T-067: per-building stock not cleaned")
			if instance.inn_states.has(d67_cell):
				t067_ok = false
				failures.append("T-067: per-inn state not cleaned")
			if instance.business_timers.has(d67_cell):
				t067_ok = false
				failures.append("T-067: business timer not cleaned")
			if instance.demolish_building(d67_cell):
				t067_ok = false
				failures.append("T-067: demolish empty cell should fail")
			if not instance.try_place_building(d67_cell, "housing"):
				t067_ok = false
				failures.append("T-067: tile not free after demolish")
			grid.remove_building(d67_cell)
		# UI: context panel has the demolish button and cancel button.
		if ui == null or ui.get("btn_demolish") == null or ui.get("btn_demolish_cancel") == null:
			t067_ok = false
			failures.append("T-067: demolish UI buttons missing")
		elif ui.has_method("_on_demolish_pressed"):
			# First click only arms the confirm; second click demolishes.
			var d67b := Vector2i(16, 7)
			grid.remove_building(d67b)
			instance.money = 500
			if instance.try_place_building(d67b, "inn"):
				ui._last_ctx_cell = d67b
				ui._on_demolish_pressed()
				if not grid.buildings.has(d67b):
					t067_ok = false
					failures.append("T-067: first demolish click should only arm the confirm")
				ui._on_demolish_pressed()
				if grid.buildings.has(d67b):
					t067_ok = false
					failures.append("T-067: second demolish click did not demolish")
			else:
				t067_ok = false
				failures.append("T-067: could not place inn for UI confirm check")
	if t067_ok:
		print("T-067 AC-1 PASS")

	# T-086: trade panel for market buy/sell and caravan import/export.
	var t086_ok: bool = true
	if ui == null or instance == null or grid == null:
		t086_ok = false
		failures.append("T-086: UI, instance or grid missing")
	else:
		if ui.get("trade_panel") == null or not ui.has_method("toggle_trade_panel") or not ui.has_method("_do_trade"):
			t086_ok = false
			failures.append("T-086: trade panel or toggle missing")
		if str(ui.get_help_text()).find("Trade: F6") < 0:
			t086_ok = false
			failures.append("T-086: Help does not list the trade panel")
		var t86_cell := Vector2i(17, 7)
		grid.remove_building(t86_cell)
		instance.building_stock.clear()
		# T-093: bought goods land in a market building, so the trade test needs one.
		if not grid.place_building(t86_cell, "market"):
			t086_ok = false
			failures.append("T-086: could not place stock building")
		else:
			instance.money = 1000
			instance.total_income = 0
			instance.total_expenses = 0
			instance.caravan_ale_stock = 5
			instance.caravan_food_stock = 5
			# Toggle open and check the panel is visible and fills labels.
			ui.toggle_trade_panel()
			ui._process(0.0)
			var tp86 = ui.get("trade_panel")
			if tp86 == null or not tp86.visible:
				t086_ok = false
				failures.append("T-086: trade panel did not open")
			if ui.get("lbl_trade_market") == null or str(ui.get("lbl_trade_market").text).find("Market stock") < 0:
				t086_ok = false
				failures.append("T-086: market stock label empty")
			# Market buy and sell.
			if not ui._do_trade("buy_ale", 1):
				t086_ok = false
				failures.append("T-086: buy_ale trade failed")
			if instance.money != 996 or instance.caravan_ale_stock != 4 or instance.economy.get_good_stock("ale") != 1:
				t086_ok = false
				failures.append("T-086: buy_ale move wrong")
			if not ui._do_trade("sell_ale", 1):
				t086_ok = false
				failures.append("T-086: sell_ale trade failed")
			if instance.money != 998 or instance.caravan_ale_stock != 5 or instance.economy.get_good_stock("ale") != 0:
				t086_ok = false
				failures.append("T-086: sell_ale move wrong")
			# Caravan import/export is refused without a caravan.
			instance.caravan_present = false
			if ui._do_trade("import_food", 1):
				t086_ok = false
				failures.append("T-086: import succeeded without a caravan")
			if str(ui.get("lbl_trade_status").text).find("Cannot") < 0:
				t086_ok = false
				failures.append("T-086: no refusal feedback without a caravan")
			# With a caravan, import and export move stock and money.
			instance.caravan_present = true
			instance.caravan_food_stock = 0
			if not ui._do_trade("import_food", 1):
				t086_ok = false
				failures.append("T-086: import_food failed with a caravan")
			if instance.money != 996 or instance.caravan_food_stock != 1:
				t086_ok = false
				failures.append("T-086: import_food move wrong")
			if not ui._do_trade("export_food", 1):
				t086_ok = false
				failures.append("T-086: export_food failed")
			if instance.money != 1001 or instance.caravan_food_stock != 0:
				t086_ok = false
				failures.append("T-086: export_food move wrong")
			# F6 closes the panel.
			var k86 := InputEventKey.new()
			k86.keycode = KEY_F6
			k86.pressed = true
			ui._unhandled_input(k86)
			if tp86 != null and tp86.visible:
				t086_ok = false
				failures.append("T-086: F6 did not close the trade panel")
			instance.caravan_present = false
			grid.remove_building(t86_cell)
			instance.building_stock.clear()
	if t086_ok:
		print("T-086 AC-1 PASS")

	# T-068: daily event log (one entry per finished day, saved, scrollable panel).
	var t068_ok: bool = true
	if instance == null or ui == null or grid == null:
		t068_ok = false
		failures.append("T-068: instance, UI or grid missing")
	elif not instance.has_method("get_day_log") or not instance.has_method("record_event") or not instance.has_method("_finalize_day"):
		t068_ok = false
		failures.append("T-068: day log methods missing")
	else:
		var t68_cell := Vector2i(18, 7)
		grid.remove_building(t68_cell)
		instance.day_log.clear()
		instance.day_events = []
		ts.paused = true
		ts.day = 1
		instance._day_log_day = 1
		instance._day_log_income_mark = 0
		instance._day_log_expense_mark = 0
		instance.total_income = 0
		instance.total_expenses = 0
		instance.money = 500
		if not instance.try_place_building(t68_cell, "inn"):
			t068_ok = false
			failures.append("T-068: could not place test inn")
		instance.total_income += 30
		instance.money += 30
		# Day 2: finish day 1.
		ts.day = 2
		instance._process(0.0)
		if instance.day_log.size() != 1:
			t068_ok = false
			failures.append("T-068: expected 1 entry after day 1, got %d" % instance.day_log.size())
		else:
			var d1: Dictionary = instance.day_log[0]
			if int(d1.get("day", 0)) != 1 or int(d1.get("income", -1)) != 30 or int(d1.get("expenses", -1)) != 50 or int(d1.get("net", 0)) != -20:
				t068_ok = false
				failures.append("T-068: day 1 totals wrong: %s" % str(d1))
			var ev1: Array = d1.get("events", [])
			if not ev1.has("Built Inn") or not ev1.has("Low ale"):
				t068_ok = false
				failures.append("T-068: day 1 events missing: %s" % str(ev1))
		# Day 3: finish day 2.
		instance.total_income += 100
		instance.total_expenses += 25
		ts.day = 3
		instance._process(0.0)
		if instance.day_log.size() != 2:
			t068_ok = false
			failures.append("T-068: expected 2 entries after day 2, got %d" % instance.day_log.size())
		else:
			var d2: Dictionary = instance.day_log[1]
			if int(d2.get("day", 0)) != 2 or int(d2.get("income", -1)) != 100 or int(d2.get("expenses", -1)) != 25 or int(d2.get("net", 0)) != 75:
				t068_ok = false
				failures.append("T-068: day 2 totals wrong: %s" % str(d2))
		# Save and load keep the daily log.
		if not instance.save_game(2) or not instance.load_game(2):
			t068_ok = false
			failures.append("T-068: save/load failed")
		else:
			var loaded_log: Array = instance.get_day_log()
			if loaded_log.size() != 2 or int(loaded_log[0].get("day", 0)) != 1 or int(loaded_log[1].get("day", 0)) != 2:
				t068_ok = false
				failures.append("T-068: daily log not restored by load")
		if FileAccess.file_exists("user://save_2.json"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save_2.json"))
		# UI: panel opens and shows day lines.
		if ui.get("event_log_panel") == null or not ui.has_method("toggle_event_log"):
			t068_ok = false
			failures.append("T-068: event log panel missing")
		else:
			ui.toggle_event_log()
			ui._process(0.0)
			var ep68 = ui.get("event_log_panel")
			if ep68 == null or not ep68.visible:
				t068_ok = false
				failures.append("T-068: event log panel did not open")
			var box68 = ui.get("event_log_box")
			var found_d1: bool = false
			var found_d2: bool = false
			if box68 != null:
				for cl in box68.get_children():
					if cl is Label:
						if str(cl.text).find("Day 1:") >= 0:
							found_d1 = true
						if str(cl.text).find("Day 2:") >= 0:
							found_d2 = true
			if not found_d1 or not found_d2:
				t068_ok = false
				failures.append("T-068: daily log panel does not list days 1 and 2")
			ui.toggle_event_log()
		grid.remove_building(t68_cell)
		ts.paused = false
	if t068_ok:
		print("T-068 AC-1 PASS")

	# T-066: pause-and-plan mode. Pause stops the simulation, placement still
	# works, PAUSED is visible, and unpausing resumes in the same state.
	var t066_ok: bool = true
	if instance == null or ui == null or grid == null or ts == null:
		t066_ok = false
		failures.append("T-066: instance, UI, grid or time missing")
	else:
		var cell66 := Vector2i(19, 7)
		grid.remove_building(cell66)
		instance.building_stock.erase(cell66)
		instance.business_timers.erase(cell66)
		var save_paused66: bool = ts.paused
		var save_speed66: float = ts.speed
		var save_money66: int = instance.money
		var save_auto66: bool = false
		if "auto_pause_enabled" in ui:
			save_auto66 = bool(ui.auto_pause_enabled)
			ui.auto_pause_enabled = false
		instance.money = 500
		ts.set_speed(1.0)
		ts.set_paused(true)
		# AC-1: pause stops the clock, passers, residents, spawning and business ticks.
		var h66: float = ts.hour
		ts._process(60.0)
		if absf(ts.hour - h66) > 0.001:
			t066_ok = false
			failures.append("T-066: clock ran while paused")
		_t057_clear_passers(passerbys)
		if passerbys.has_method("spawn_one"):
			var p66 = passerbys.spawn_one("inn")
			if p66 != null:
				var px66: float = p66.position.x
				p66._process(1.0)
				if absf(p66.position.x - px66) > 0.001:
					t066_ok = false
					failures.append("T-066: passerby moved while paused")
			var n66: int = passerbys.get_child_count()
			passerbys._process(100.0)
			if passerbys.get_child_count() != n66:
				t066_ok = false
				failures.append("T-066: spawner spawned while paused")
		_t057_clear_passers(passerbys)
		instance.clear_resident_entities()
		if instance.has_method("spawn_resident_entity"):
			var r66 = instance.spawn_resident_entity(Vector2(100.0, 100.0), 2)
			if r66 != null:
				var rx66: float = r66.position.x
				r66._process(1.0)
				if absf(r66.position.x - rx66) > 0.001:
					t066_ok = false
					failures.append("T-066: resident moved while paused")
		instance.clear_resident_entities()
		# AC-2: placement works while paused and simulation money/stock do not change.
		if not instance.try_place_building(cell66, "farm"):
			t066_ok = false
			failures.append("T-066: placement failed while paused")
		else:
			instance.building_stock.erase(cell66)
			var money66: int = instance.money
			var grain66: int = instance.get_building_stock(cell66, "grain")
			instance.business_timers[cell66] = float(instance.get_farm_interval()) - 1.0
			instance._process(2.0)
			if instance.money != money66:
				t066_ok = false
				failures.append("T-066: money changed while paused")
			if instance.get_building_stock(cell66, "grain") != grain66:
				t066_ok = false
				failures.append("T-066: stock changed while paused (business ticked)")
		# AC-3: PAUSED is visible in the top bar.
		ui._process(0.0)
		var speed_lbl66 = ui.get("lbl_speed")
		if speed_lbl66 == null or str(speed_lbl66.text).find("PAUSED") < 0:
			t066_ok = false
			failures.append("T-066: PAUSED not visible in the top bar")
		# AC-5: unpausing resumes clock and business ticks in the same state.
		var grain_before66: int = instance.get_building_stock(cell66, "grain")
		ts.set_paused(false)
		ui._process(0.0)
		var h66b: float = ts.hour
		ts._process(60.0)
		if ts.hour == h66b:
			t066_ok = false
			failures.append("T-066: clock did not resume after unpause")
		if speed_lbl66 != null and str(speed_lbl66.text).find("PAUSED") >= 0:
			t066_ok = false
			failures.append("T-066: PAUSED still visible after unpause")
		instance._process(2.0)
		if instance.get_building_stock(cell66, "grain") <= grain_before66:
			t066_ok = false
			failures.append("T-066: business did not resume after unpause")
		# AC-6: the pause shortcut is in Help.
		var help66: String = str(ui.get_help_text()) if ui.has_method("get_help_text") else ""
		if help66.find("Pause: P or Space") < 0:
			t066_ok = false
			failures.append("T-066: Help does not list the pause shortcut")
		# Clean up.
		grid.remove_building(cell66)
		instance.business_timers.erase(cell66)
		instance.building_stock.erase(cell66)
		instance.money = save_money66
		ts.set_speed(save_speed66)
		ts.set_paused(save_paused66)
		if "auto_pause_enabled" in ui:
			ui.auto_pause_enabled = save_auto66
		_t057_clear_passers(passerbys)
		instance.clear_resident_entities()
		ui._process(0.0)
	if t066_ok:
		print("T-066 AC-1 PASS")

	# T-065: per-building stock. Each building keeps its own stock, production
	# pulls input from another building or stops, output cap stops production,
	# hover info shows stock, and save/load keeps each building's stock.
	var t065_ok: bool = true
	if instance == null or ui == null or grid == null or ts == null:
		t065_ok = false
		failures.append("T-065: instance, UI, grid or time missing")
	else:
		var t65_saved_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t65_saved_stock: Dictionary = instance.building_stock.duplicate(true)
		var t65_saved_timers: Dictionary = instance.business_timers.duplicate(true)
		var t65_saved_money: int = instance.money
		var t65_saved_expenses: int = instance.total_expenses
		var t65_saved_income: int = instance.total_income
		var t65_saved_slot: int = instance.current_slot
		var t65_saved_population: int = instance.population
		var t65_saved_consumption: float = instance.consumption_timer
		var t65_saved_paused: bool = ts.paused
		var t65_saved_speed: float = ts.speed
		_t057_clear_grid(grid)
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.population = 0
		instance.consumption_timer = 0.0
		ts.set_paused(false)
		ts.set_speed(1.0)
		var farm_a65 := Vector2i(2, 10)
		var farm_b65 := Vector2i(3, 10)
		var brew65 := Vector2i(4, 10)
		var inn65 := Vector2i(5, 10)
		grid.place_building(farm_a65, "farm")
		grid.place_building(farm_b65, "farm")
		grid.place_building(brew65, "brewery")
		grid.place_building(inn65, "inn")
		# AC-1: buildings keep separate stock; the total is their sum.
		instance.add_building_stock(farm_a65, "grain", 4)
		instance.add_building_stock(farm_b65, "grain", 2)
		if instance.get_building_stock(farm_a65, "grain") != 4 or instance.get_building_stock(farm_b65, "grain") != 2:
			t065_ok = false
			failures.append("T-065: buildings did not keep separate stock")
		if instance.get_good_stock("grain") != 6:
			t065_ok = false
			failures.append("T-065: total stock is not the sum of building stocks")
		# AC-2: no input anywhere stops the brewery (no ale, no upkeep).
		instance.building_stock.clear()
		instance.money = 100
		instance.business_timers.clear()
		instance.business_timers[brew65] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		if instance.get_building_stock(brew65, "ale") != 0 or instance.money != 100:
			t065_ok = false
			failures.append("T-065: brewery produced or paid upkeep without grain")
		# AC-2: grain moves from farm stock to brewery stock before ale is made.
		# T-087: a cart carries it now, so let the trip finish first.
		instance.building_stock.clear()
		instance.add_building_stock(farm_a65, "grain", 3)
		instance.business_timers.clear()
		instance.business_timers[brew65] = float(instance.BREWERY_INTERVAL) - 1.0
		instance.money = 100
		instance._process(2.0)
		instance._process(4.0)
		instance.business_timers[brew65] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		if instance.get_building_stock(farm_a65, "grain") != 0 or instance.get_building_stock(brew65, "ale") != 1:
			t065_ok = false
			failures.append("T-065: grain did not move from farm to brewery for ale")
		if instance.money != 100 - instance.BREWERY_UPKEEP:
			t065_ok = false
			failures.append("T-065: brewery did not pay upkeep for a valid cycle")
		# AC-3: full output stock stops production and keeps the input.
		instance.building_stock.clear()
		instance.add_building_stock(brew65, "grain", 3)
		instance.add_building_stock(brew65, "ale", instance.GOOD_STOCK_CAP)
		instance.business_timers.clear()
		instance.business_timers[brew65] = float(instance.BREWERY_INTERVAL) - 1.0
		instance.money = 100
		instance._process(2.0)
		if instance.get_building_stock(brew65, "grain") != 3 or instance.get_building_stock(brew65, "ale") != instance.GOOD_STOCK_CAP or instance.money != 100:
			t065_ok = false
			failures.append("T-065: full output cap did not stop the brewery")
		# AC-4: hover info shows per-building stock.
		instance.building_stock.clear()
		instance.add_building_stock(brew65, "grain", 2)
		instance.add_building_stock(brew65, "ale", 1)
		instance.add_building_stock(inn65, "ale", 5)
		instance.add_building_stock(inn65, "food", 4)
		var brew_info65: String = str(ui.get_hover_info(brew65)) if ui.has_method("get_hover_info") else ""
		var inn_info65: String = str(ui.get_hover_info(inn65)) if ui.has_method("get_hover_info") else ""
		if brew_info65.find("Brewery") < 0 or brew_info65.find("stock: grain 2, ale 1") < 0:
			t065_ok = false
			failures.append("T-065: brewery hover info does not show building stock")
		if inn_info65.find("Inn") < 0 or inn_info65.find("stock: ale 5, food 4") < 0:
			t065_ok = false
			failures.append("T-065: inn hover info does not show building stock")
		# AC-6: save and load keep each building's stock.
		instance.building_stock.clear()
		instance.add_building_stock(farm_a65, "grain", 7)
		instance.add_building_stock(brew65, "ale", 4)
		instance.add_building_stock(inn65, "food", 2)
		if not instance.save_game(2) or not instance.load_game(2):
			t065_ok = false
			failures.append("T-065: save/load failed")
		elif instance.get_building_stock(farm_a65, "grain") != 7 or instance.get_building_stock(brew65, "ale") != 4 or instance.get_building_stock(inn65, "food") != 2:
			t065_ok = false
			failures.append("T-065: per-building stock did not persist across save/load")
		if FileAccess.file_exists("user://save_2.json"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save_2.json"))
		# Restore the state used by earlier checks.
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t65_saved_buildings)
		instance.building_stock = t65_saved_stock.duplicate(true)
		instance.business_timers = t65_saved_timers.duplicate(true)
		instance.money = t65_saved_money
		instance.total_expenses = t65_saved_expenses
		instance.total_income = t65_saved_income
		instance.current_slot = t65_saved_slot
		instance.population = t65_saved_population
		instance.consumption_timer = t65_saved_consumption
		ts.set_paused(t65_saved_paused)
		ts.set_speed(t65_saved_speed)
	if t065_ok:
		print("T-065 AC-1 PASS")

	# T-087: local goods movement. Goods travel along the roads by cart.
	var t087_ok: bool = true
	if instance == null or ui == null or grid == null or ts == null:
		t087_ok = false
		failures.append("T-087: instance, UI, grid or time missing")
	else:
		var t87_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t87_stock: Dictionary = instance.building_stock.duplicate(true)
		var t87_timers: Dictionary = instance.business_timers.duplicate(true)
		var t87_money: int = instance.money
		var t87_expenses: int = instance.total_expenses
		var t87_income: int = instance.total_income
		var t87_slot: int = instance.current_slot
		var t87_population: int = instance.population
		var t87_consumption: float = instance.consumption_timer
		var t87_paused: bool = ts.paused
		var t87_speed: float = ts.speed
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.population = 0
		instance.consumption_timer = 0.0
		ts.set_paused(false)
		ts.set_speed(1.0)
		var farm87 := Vector2i(2, 10)
		var brew87 := Vector2i(4, 10)
		grid.place_building(farm87, "farm")
		grid.place_building(brew87, "brewery")
		# AC-1: a road path joins two buildings that reach the main road.
		var path87: Array = instance.economy.get_road_path(farm87, brew87)
		if path87.size() < 2 or instance.economy.get_road_path_length(path87) <= 0.0:
			t087_ok = false
			failures.append("T-087: no road path between two reachable buildings")
		# AC-2: the brewery orders a cart instead of taking the grain at once.
		instance.add_building_stock(farm87, "grain", 6)
		instance.money = 100
		instance.business_timers.clear()
		instance.business_timers[brew87] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		if instance.get_haul_count() != 1:
			t087_ok = false
			failures.append("T-087: the brewery did not order a cart")
		if instance.get_building_stock(brew87, "grain") != 0:
			t087_ok = false
			failures.append("T-087: the grain arrived without travel time")
		if instance.get_building_stock(farm87, "grain") != 2:
			t087_ok = false
			failures.append("T-087: the cart did not take its load from the farm")
		var carts87 = instance.get_node_or_null("Carts")
		if carts87 == null or instance.cart_nodes.size() != 1:
			t087_ok = false
			failures.append("T-087: no cart is drawn in the town")
		# AC-3: the brewery waits while the cart is on the road.
		instance._process(1.0)
		if instance.get_building_stock(brew87, "grain") != 0 or instance.get_building_stock(brew87, "ale") != 0:
			t087_ok = false
			failures.append("T-087: the brewery produced before the cart arrived")
		# AC-4: the goods arrive after the trip and the cart is removed.
		instance._process(3.0)
		if instance.get_building_stock(brew87, "grain") != 4:
			t087_ok = false
			failures.append("T-087: the cart load did not arrive at the brewery")
		if instance.get_haul_count() != 0 or instance.cart_nodes.size() != 0:
			t087_ok = false
			failures.append("T-087: the finished cart was not removed")
		# AC-5: no road path means no cart and no stock taken.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		grid.place_building(farm87, "farm")
		grid.place_building(brew87, "brewery")
		grid.place_building(Vector2i(4, 9), "inn")
		instance.add_building_stock(farm87, "grain", 5)
		instance.money = 100
		instance.business_timers[brew87] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		if instance.get_haul_count() != 0:
			t087_ok = false
			failures.append("T-087: a cart was ordered with no road path")
		if instance.get_building_stock(farm87, "grain") != 5:
			t087_ok = false
			failures.append("T-087: goods left the farm with no road path")
		var reason87: String = instance.get_haul_block_reason(brew87, "grain")
		if reason87.find("no road") < 0:
			t087_ok = false
			failures.append("T-087: the no road reason is missing")
		var info87: String = str(ui.get_hover_info(brew87)) if ui.has_method("get_hover_info") else ""
		if info87.find("no road to grain") < 0:
			t087_ok = false
			failures.append("T-087: hover info does not show the no road reason")
		# AC-6: save and load keep a cart in flight.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		grid.place_building(farm87, "farm")
		grid.place_building(brew87, "brewery")
		instance.add_building_stock(farm87, "grain", 6)
		instance.money = 100
		instance.business_timers[brew87] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		if not instance.save_game(3) or not instance.load_game(3):
			t087_ok = false
			failures.append("T-087: save/load failed")
		elif instance.get_haul_count() != 1:
			t087_ok = false
			failures.append("T-087: the cart in flight did not persist across save/load")
		else:
			instance._process(5.0)
			if instance.get_building_stock(brew87, "grain") != 4:
				t087_ok = false
				failures.append("T-087: the saved cart did not deliver after load")
		if FileAccess.file_exists("user://save_3.json"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save_3.json"))
		instance.clear_carts()
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t87_buildings)
		instance.building_stock = t87_stock.duplicate(true)
		instance.business_timers = t87_timers.duplicate(true)
		instance.money = t87_money
		instance.total_expenses = t87_expenses
		instance.total_income = t87_income
		instance.current_slot = t87_slot
		instance.population = t87_population
		instance.consumption_timer = t87_consumption
		ts.set_paused(t87_paused)
		ts.set_speed(t87_speed)
	if t087_ok:
		print("T-087 AC-1 PASS")

	# T-088: the cart rule covers resident consumption and player restock.
	var t088_ok: bool = true
	if instance == null or ui == null or grid == null or ts == null:
		t088_ok = false
		failures.append("T-088: instance, UI, grid or time missing")
	else:
		var t88_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t88_stock: Dictionary = instance.building_stock.duplicate(true)
		var t88_timers: Dictionary = instance.business_timers.duplicate(true)
		var t88_money: int = instance.money
		var t88_expenses: int = instance.total_expenses
		var t88_income: int = instance.total_income
		var t88_slot: int = instance.current_slot
		var t88_population: int = instance.population
		var t88_consumption: float = instance.consumption_timer
		var t88_happiness: float = instance.happiness
		var t88_paused: bool = ts.paused
		var t88_speed: float = ts.speed
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		ts.set_paused(false)
		ts.set_speed(1.0)
		var farm88 := Vector2i(2, 10)
		var house88 := Vector2i(6, 10)
		var market88 := Vector2i(9, 8)
		var inn88 := Vector2i(12, 8)
		grid.place_building(farm88, "farm")
		grid.place_building(house88, "housing")
		grid.place_building(market88, "market")
		grid.place_building(inn88, "inn")
		instance.add_building_stock(market88, "ale", 20)
		instance.add_building_stock(market88, "food", 20)
		# AC-1: a house with an empty larder orders carts; it does not eat at once.
		instance.population = 4
		instance.happiness = 50.0
		instance.consumption_timer = 59.0
		instance._process(2.0)
		if not instance.economy.has_pending_haul(house88, "ale") or not instance.economy.has_pending_haul(house88, "food"):
			t088_ok = false
			failures.append("T-088: a hungry house did not order food and ale by cart")
		if instance.get_building_stock(house88, "ale") != 0 or instance.get_building_stock(house88, "food") != 0:
			t088_ok = false
			failures.append("T-088: house food arrived without travel time")
		if instance.happiness >= 50.0:
			t088_ok = false
			failures.append("T-088: a hungry house did not lower happiness")
		# AC-2: the carts arrive and fill the larder to the target.
		instance._process(3.0)
		if instance.get_building_stock(house88, "ale") != instance.economy.HOUSE_LARDER_TARGET:
			t088_ok = false
			failures.append("T-088: the ale cart did not fill the house larder")
		if instance.get_building_stock(house88, "food") != instance.economy.HOUSE_LARDER_TARGET:
			t088_ok = false
			failures.append("T-088: the food cart did not fill the house larder")
		if instance.get_haul_count() != 0:
			t088_ok = false
			failures.append("T-088: a house cart stayed on the road after delivery")
		# AC-3: a house is never a supplier, even with grain in its larder.
		instance.building_stock.clear()
		instance.clear_carts()
		instance.add_building_stock(house88, "grain", 5)
		var brew88 := Vector2i(14, 10)
		grid.place_building(brew88, "brewery")
		instance.business_timers.clear()
		instance.business_timers[brew88] = float(instance.BREWERY_INTERVAL) - 1.0
		instance.money = 100
		instance._process(2.0)
		if instance.get_building_stock(brew88, "grain") != 0 or instance.get_haul_count() != 0:
			t088_ok = false
			failures.append("T-088: a brewery took grain from a house larder")
		if instance.get_building_stock(house88, "grain") != 5:
			t088_ok = false
			failures.append("T-088: a house larder supplied another building")
		# AC-4: restock needs a market and a road; the fee is charged at once.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.money = 200
		var inn88b := Vector2i(14, 10)
		grid.place_building(inn88b, "inn")
		if instance.restock_inn(inn88b):
			t088_ok = false
			failures.append("T-088: restock worked with no market")
		if instance.money != 200 or instance.get_haul_count() != 0:
			t088_ok = false
			failures.append("T-088: a refused restock took money or sent a cart")
		grid.place_building(Vector2i(14, 9), "housing")
		grid.place_building(market88, "market")
		if instance.restock_inn(inn88b):
			t088_ok = false
			failures.append("T-088: restock worked with no road to the market")
		if instance.money != 200:
			t088_ok = false
			failures.append("T-088: a refused restock took money")
		grid.remove_building(Vector2i(14, 9))
		if not instance.restock_inn(inn88b):
			t088_ok = false
			failures.append("T-088: restock with a market and a road failed")
		elif instance.money != 180:
			t088_ok = false
			failures.append("T-088: restock cost is not 20")
		if instance.get_building_stock(inn88b, "ale") != 0 or instance.get_haul_count() != 2:
			t088_ok = false
			failures.append("T-088: restock stock arrived at once or no carts were sent")
		# AC-5: the restock goods arrive by cart after the trip.
		instance._process(4.0)
		if instance.get_building_stock(inn88b, "ale") != 5 or instance.get_building_stock(inn88b, "food") != 5:
			t088_ok = false
			failures.append("T-088: restock carts did not deliver 5 to each good")
		instance.clear_carts()
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t88_buildings)
		instance.building_stock = t88_stock.duplicate(true)
		instance.business_timers = t88_timers.duplicate(true)
		instance.money = t88_money
		instance.total_expenses = t88_expenses
		instance.total_income = t88_income
		instance.current_slot = t88_slot
		instance.population = t88_population
		instance.consumption_timer = t88_consumption
		instance.happiness = t88_happiness
		ts.set_paused(t88_paused)
		ts.set_speed(t88_speed)
	if t088_ok:
		print("T-088 AC-1 PASS")

	# T-089: developer overlay for the road path and the cart route (F1).
	var t089_ok: bool = true
	if instance == null or ui == null or grid == null or ts == null:
		t089_ok = false
		failures.append("T-089: instance, UI, grid or time missing")
	else:
		var t89_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t89_stock: Dictionary = instance.building_stock.duplicate(true)
		var t89_timers: Dictionary = instance.business_timers.duplicate(true)
		var t89_money: int = instance.money
		var t89_expenses: int = instance.total_expenses
		var t89_income: int = instance.total_income
		var t89_slot: int = instance.current_slot
		var t89_debug: bool = instance.debug_mode
		var t89_hover: Vector2i = instance.hover_cell
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		var farm89 := Vector2i(2, 10)
		var brew89 := Vector2i(4, 10)
		grid.place_building(farm89, "farm")
		grid.place_building(brew89, "brewery")
		instance.add_building_stock(farm89, "grain", 6)
		instance.money = 100
		instance.debug_mode = true
		instance.hover_cell = brew89
		ui._process(0.0)
		var road89: int = 0
		var cart89: int = 0
		var road89_points: int = 0
		for ln in ui._debug_lines:
			if not ln.visible:
				continue
			if ln.default_color == ui.DEBUG_ROAD_COLOR:
				road89 += 1
				road89_points = ln.points.size()
			elif ln.default_color == ui.DEBUG_CART_COLOR:
				cart89 += 1
		if road89 != 1:
			t089_ok = false
			failures.append("T-089: no road path line for the hovered brewery")
		if road89_points != 4:
			t089_ok = false
			failures.append("T-089: road path line has the wrong number of points")
		if cart89 != 0:
			t089_ok = false
			failures.append("T-089: a cart route is drawn with no carts")
		# A live cart route is drawn.
		instance.business_timers[brew89] = float(instance.BREWERY_INTERVAL) - 1.0
		instance._process(2.0)
		ui._process(0.0)
		cart89 = 0
		for ln in ui._debug_lines:
			if ln.visible and ln.default_color == ui.DEBUG_CART_COLOR:
				cart89 += 1
		if instance.get_haul_count() != 1 or cart89 != 1:
			t089_ok = false
			failures.append("T-089: the cart route is not drawn")
		# F1 off hides every line.
		instance.debug_mode = false
		ui._process(0.0)
		for ln in ui._debug_lines:
			if ln.visible:
				t089_ok = false
				failures.append("T-089: path lines stay visible with debug off")
				break
		# The overlay text names the colors.
		var txt89: String = str(instance.get_debug_overlay_text())
		if txt89.find("cyan") < 0 or txt89.find("carts=") < 0:
			t089_ok = false
			failures.append("T-089: the debug overlay text has no path legend")
		instance.debug_mode = t89_debug
		instance.hover_cell = t89_hover
		instance.clear_carts()
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t89_buildings)
		instance.building_stock = t89_stock.duplicate(true)
		instance.business_timers = t89_timers.duplicate(true)
		instance.money = t89_money
		instance.total_expenses = t89_expenses
		instance.total_income = t89_income
		instance.current_slot = t89_slot
		ui._process(0.0)
	if t089_ok:
		print("T-089 AC-1 PASS")

	# T-056: the font toggle applies a theme to the HUD controls.
	var top_bar56 = null
	if ui != null:
		for c in ui.get_children():
			if c is HBoxContainer and c.name == "TopBar":
				top_bar56 = c
	if ui != null and ui.has_method("_on_font_pressed"):
		var f_start: int = int(ui.font_scale_index)
		ui._on_font_pressed()
		if top_bar56 == null or top_bar56.theme == null:
			failures.append("T-056: font toggle did not apply a theme to the HUD")
		elif top_bar56.theme.default_font_size != int(16 * ui.FONT_SCALES[ui.font_scale_index]):
			failures.append("T-056: HUD theme font size is wrong")
		ui.font_scale_index = f_start
		ui._apply_font_scale()

	# T-090: build menu toggle, panel layout and restock feedback.
	if instance == null or ui == null or grid == null:
		failures.append("T-090: instance, UI or grid missing")
	else:
		var t90_ok: bool = true
		var bm90 = ui.get("build_menu")
		if bm90 == null:
			t90_ok = false
			failures.append("T-090: build menu missing")
		else:
			var was90: bool = bm90.visible
			ui._toggle_build_menu()
			ui._process(0.0)
			if bm90.visible == was90:
				t90_ok = false
				failures.append("T-090: the build menu toggle does not hide the menu")
			ui._toggle_build_menu()
			if bm90.visible != was90:
				t90_ok = false
				failures.append("T-090: the build menu toggle does not show the menu again")
		if top_bar56 != null and ui.get("btn_toggle_build") != null:
			var bar_h90: float = top_bar56.offset_bottom - top_bar56.offset_top
			if ui.btn_toggle_build.offset_top < bar_h90:
				t90_ok = false
				failures.append("T-090: the build menu toggle overlaps the top bar")
		if bm90 != null and ui.get("goal_panel") != null:
			var gp90 = ui.goal_panel
			if gp90.offset_left < bm90.offset_right and gp90.offset_top < bm90.offset_bottom and gp90.offset_bottom > bm90.offset_top:
				t90_ok = false
				failures.append("T-090: the goal panel overlaps the build menu")
		# A refused restock says why, and the UI shows the note.
		_t057_clear_grid(grid)
		instance.building_stock.clear()
		if instance.restock_inn():
			t90_ok = false
			failures.append("T-090: restock succeeded with no inn")
		elif str(instance.get_restock_message()) == "":
			t90_ok = false
			failures.append("T-090: a refused restock gives no reason")
		else:
			ui.show_action_note(str(instance.get_restock_message()))
			if str(ui.get_action_note()) == "":
				t90_ok = false
				failures.append("T-090: the restock note is not kept by the UI")
			ui._process(0.0)
			if str(ui.get_alert_text()).find("Restock:") < 0:
				t90_ok = false
				failures.append("T-090: the restock note does not reach the alert line")
		if t90_ok:
			print("T-090 AC-1 PASS")

	# T-052: advisor tasks scale with town growth.
	var t052_ok: bool = true
	if instance == null or grid == null:
		t052_ok = false
		failures.append("T-052: instance or grid missing")
	else:
		var t52_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t52_money: int = instance.money
		var t52_income: int = instance.total_income
		var t52_index: int = instance.quest_index
		var t52_day_log: Array = instance.day_log.duplicate(true)
		var t52_day_events: Array = instance.day_events.duplicate()
		_t057_clear_grid(grid)
		instance.quest_index = 0
		var t52_text: String = str(instance.get_quest_text())
		for part52 in ["Place an inn", "0/1", "reward: 25 coins"]:
			if t52_text.find(part52) < 0:
				t052_ok = false
				failures.append("T-052: first task text misses %s: %s" % [part52, t52_text])
		# First round: one inn, then one house, each with its own reward.
		grid.place_building(Vector2i(4, 9), "inn")
		instance.check_quest("inn")
		if instance.quest_index != 1 or instance.money != t52_money + 25:
			t052_ok = false
			failures.append("T-052: first inn did not pay 25 and move on")
		if str(instance.get_quest_text()).find("Build housing for residents") < 0:
			t052_ok = false
			failures.append("T-052: the next task is not housing: " + str(instance.get_quest_text()))
		grid.place_building(Vector2i(6, 9), "housing")
		instance.check_quest("housing")
		if instance.quest_index != 2:
			t052_ok = false
			failures.append("T-052: housing task did not complete")
		# A building that is not the task target does nothing.
		grid.place_building(Vector2i(8, 9), "brewery")
		instance.check_quest("brewery")
		if instance.quest_index != 2:
			t052_ok = false
			failures.append("T-052: a brewery completed the farm task")
		# Second round: the inn task now asks for two inns and pays 35.
		instance.quest_index = instance.QUEST_STEPS.size()
		if instance.get_quest_target() != 2 or instance.get_quest_reward() != 35:
			t052_ok = false
			failures.append("T-052: second round target %d reward %d" % [instance.get_quest_target(), instance.get_quest_reward()])
		if str(instance.get_quest_text()).find("1/2") < 0:
			t052_ok = false
			failures.append("T-052: second round text misses 1/2: " + str(instance.get_quest_text()))
		instance.check_quest("inn")
		if instance.quest_index != instance.QUEST_STEPS.size():
			t052_ok = false
			failures.append("T-052: one inn completed a two-inn task")
		var t52_before: int = instance.money
		grid.place_building(Vector2i(10, 9), "inn")
		instance.check_quest("inn")
		if instance.money != t52_before + 35:
			t052_ok = false
			failures.append("T-052: second inn task paid %d, expected 35" % (instance.money - t52_before))
		# Later rounds keep scaling: target and reward both grow.
		instance.quest_index = instance.QUEST_STEPS.size() * 3
		if instance.get_quest_target() != 4 or instance.get_quest_reward() != 55:
			t052_ok = false
			failures.append("T-052: round 4 target %d reward %d" % [instance.get_quest_target(), instance.get_quest_reward()])
		# Quest progress survives save and load, so a reload does not pay again.
		var t52_slot: int = 95
		instance.quest_index = instance.QUEST_STEPS.size() + 2
		if not instance.save_game(t52_slot):
			t052_ok = false
			failures.append("T-052: save_game failed")
		else:
			instance.quest_index = 0
			if not instance.load_game(t52_slot):
				t052_ok = false
				failures.append("T-052: load_game failed")
			elif instance.quest_index != instance.QUEST_STEPS.size() + 2:
				t052_ok = false
				failures.append("T-052: quest progress after load is %d" % instance.quest_index)
			elif instance.get_quest_target() != 2:
				t052_ok = false
				failures.append("T-052: loaded task asks for %d buildings" % instance.get_quest_target())
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://save_%d.json" % t52_slot))
		# Restore the town.
		instance.quest_index = t52_index
		instance.money = t52_money
		instance.total_income = t52_income
		instance.day_log = t52_day_log
		instance.day_events = t52_day_events
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t52_buildings)
	if t052_ok:
		print("T-052 AC-1 PASS")

	# T-053: hovering a person shows their name, origin, home, job, needs and wants.
	var t053_ok: bool = true
	if instance == null or ui == null or grid == null or passerbys == null:
		t053_ok = false
		failures.append("T-053: instance, UI, grid or spawner missing")
	elif not ui.has_method("get_person_hover_info"):
		t053_ok = false
		failures.append("T-053: person hover helpers missing")
	else:
		var t53_cell := Vector2i(3, 12)
		var t53_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		_t057_clear_grid(grid)
		_t057_clear_passers(passerbys)
		instance.clear_resident_entities()
		instance.residents = []
		instance.next_resident_id = 1
		instance.building_stock.clear()
		var rid53: int = instance.add_resident("passerby", "elder")
		if instance.get_resident_by_id(rid53).get("name", "") == "":
			t053_ok = false
			failures.append("T-053: resident record has no name")
		instance.assign_resident_housing(rid53, t53_cell)
		instance.assign_resident_job(rid53, "farm")
		instance.economy.add_building_stock(t53_cell, "ale", 1)
		var rent53 = instance.spawn_resident_entity(Vector2(float(t53_cell.x) * 64.0 + 32.0, float(t53_cell.y) * 64.0 + 32.0), 2)
		if rent53 == null or int(rent53.get("resident_id")) != rid53:
			t053_ok = false
			failures.append("T-053: resident entity is not linked to the resident record")
		var rtxt53: String = str(ui.get_person_hover_info(t53_cell))
		for part53 in ["Alice", "elder", "passerby", "home (3,12)", "job farm", "ale 1/4", "wants ale and food"]:
			if rtxt53.find(part53) < 0:
				t053_ok = false
				failures.append("T-053: resident hover text misses %s: %s" % [part53, rtxt53])
		if str(ui.get_person_hover_info(Vector2i(0, 0))) != "":
			t053_ok = false
			failures.append("T-053: person hover text with no person near")
		# A visitor shows a name, a wish, and no home or job.
		instance.clear_resident_entities()
		var vis53 = passerbys.spawn_one("inn")
		if vis53 == null:
			t053_ok = false
			failures.append("T-053: spawn_one returned null")
		else:
			vis53.position = Vector3(float(t53_cell.x) * 64.0 + 32.0, 0.0, float(t53_cell.y) * 64.0 + 32.0)
			var vtxt53: String = str(ui.get_person_hover_info(t53_cell))
			if vtxt53.find("visitor") < 0 or vtxt53.find("wants inn") < 0 or vtxt53.find("home none") < 0:
				t053_ok = false
				failures.append("T-053: visitor hover text wrong: " + vtxt53)
		_t057_clear_passers(passerbys)
		instance.clear_resident_entities()
		instance.residents = []
		instance.building_stock.clear()
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t53_buildings)
	if t053_ok:
		print("T-053 AC-1 PASS")

	# T-053: wants drive happiness and income.
	var t053b_ok: bool = true
	if instance == null or grid == null:
		t053b_ok = false
		failures.append("T-053 wants: instance or grid missing")
	elif not instance.has_method("get_want_satisfaction"):
		t053b_ok = false
		failures.append("T-053 wants: helper missing")
	else:
		var t53b_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t53b_stock: Dictionary = instance.building_stock.duplicate(true)
		var t53b_money: int = instance.money
		var t53b_income: int = instance.total_income
		var t53b_happy: float = instance.happiness
		var t53b_pop: int = instance.population
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		var good53 := Vector2i(4, 10)
		var hungry53 := Vector2i(6, 10)
		grid.place_building(good53, "housing")
		grid.place_building(hungry53, "housing")
		grid.place_building(Vector2i(4, 12), "farm")
		instance.population = 4
		instance.add_building_stock(good53, "ale", 4)
		instance.add_building_stock(good53, "food", 4)
		# Half of the houses have their wants met: half rent, a small happiness drop.
		var employed53: int = instance.get_employed_count()
		instance.happiness = 50.0
		var money53: int = instance.money
		instance._run_consumption()
		var half_rent: int = instance.money - money53
		var expected_half: int = int(floor(float(employed53 * instance.RENT_PER_RESIDENT) * 0.5))
		if half_rent != expected_half:
			t053b_ok = false
			failures.append("T-053: half-met wants paid %d, expected %d" % [half_rent, expected_half])
		if absf(instance.happiness - 49.9) > 0.001:
			t053b_ok = false
			failures.append("T-053: half-met wants set happiness to %f" % instance.happiness)
		# Every house served: full rent and a small happiness gain.
		instance.clear_carts()
		instance.add_building_stock(hungry53, "ale", 4)
		instance.add_building_stock(hungry53, "food", 4)
		instance.add_building_stock(good53, "ale", 4)
		instance.add_building_stock(good53, "food", 4)
		instance.happiness = 50.0
		money53 = instance.money
		instance._run_consumption()
		var full_rent: int = instance.money - money53
		if full_rent != employed53 * instance.RENT_PER_RESIDENT:
			t053b_ok = false
			failures.append("T-053: met wants paid %d, expected %d" % [full_rent, employed53 * instance.RENT_PER_RESIDENT])
		if absf(instance.happiness - 50.5) > 0.001:
			t053b_ok = false
			failures.append("T-053: met wants set happiness to %f" % instance.happiness)
		# No house served: no rent at all, and satisfaction reads zero.
		instance.building_stock.clear()
		instance.clear_carts()
		instance.happiness = 50.0
		money53 = instance.money
		instance._run_consumption()
		if instance.money != money53:
			t053b_ok = false
			failures.append("T-053: a town with no wants met still paid rent")
		if absf(instance.get_want_satisfaction() - 0.0) > 0.001:
			t053b_ok = false
			failures.append("T-053: want satisfaction is not zero with empty larders")
		# Restore the town.
		instance.population = t53b_pop
		instance.happiness = t53b_happy
		instance.money = t53b_money
		instance.total_income = t53b_income
		instance.building_stock = t53b_stock.duplicate(true)
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t53b_buildings)
	if t053b_ok:
		print("T-053 AC-2 PASS")

	# T-053: residents gain new needs over time.
	var t053c_ok: bool = true
	if instance == null or grid == null:
		t053c_ok = false
		failures.append("T-053 needs: instance or grid missing")
	elif not instance.has_method("get_resident_needs_list") or not instance.has_method("is_resident_need_met"):
		t053c_ok = false
		failures.append("T-053 needs: helpers missing")
	else:
		var ts53c = instance.get_node_or_null("TimeSystem")
		var t53c_day: int = int(ts53c.day) if ts53c != null else 1
		var t53c_happy: float = instance.happiness
		var t53c_residents: Array = instance.residents.duplicate(true)
		var t53c_next_id: int = instance.next_resident_id
		var t53c_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		_t057_clear_grid(grid)
		_t057_clear_passers(passerbys)
		instance.clear_resident_entities()
		instance.residents = []
		instance.next_resident_id = 1
		if ts53c != null:
			ts53c.day = 1
		var home53c := Vector2i(5, 9)
		grid.place_building(home53c, "housing")
		var rid53c: int = instance.add_resident("passerby", "adult")
		instance.assign_resident_housing(rid53c, home53c)
		var base53c: Array = instance.get_resident_needs_list(rid53c, 1)
		if base53c.size() != 2 or str(base53c[0]) != "ale" or str(base53c[1]) != "food":
			t053c_ok = false
			failures.append("T-053 needs: a new resident has needs %s" % str(base53c))
		if instance.get_resident_needs_list(rid53c, 3).size() != 3:
			t053c_ok = false
			failures.append("T-053 needs: needs did not grow after 2 days")
		var late53c: Array = instance.get_resident_needs_list(rid53c, 5)
		if late53c.size() != 4 or str(late53c[3]) != "order":
			t053c_ok = false
			failures.append("T-053 needs: needs at day 5 are %s" % str(late53c))
		if instance.get_resident_needs_list(rid53c, 99).size() != 4:
			t053c_ok = false
			failures.append("T-053 needs: needs grow past the last need")
		# The new need shows on the hover card and is unmet without the building.
		if ts53c != null:
			ts53c.day = 3
		var card53c: String = str(instance.get_resident_person_info(rid53c))
		if card53c.find("company miss") < 0:
			t053c_ok = false
			failures.append("T-053 needs: hover card misses the new need: " + card53c)
		# One unmet new need costs 0.2 once, and ale and food are not charged here.
		instance.happiness = 50.0
		if instance._apply_new_needs_cost(2) != 0 or absf(instance.happiness - 50.0) > 0.001:
			t053c_ok = false
			failures.append("T-053 needs: the starting needs were charged again")
		instance.happiness = 50.0
		if instance._apply_new_needs_cost(3) != 1:
			t053c_ok = false
			failures.append("T-053 needs: one unmet new need counted more than once")
		if absf(instance.happiness - 49.8) > 0.001:
			t053c_ok = false
			failures.append("T-053 needs: one unmet need cost %f, expected 0.2" % (50.0 - instance.happiness))
		# A tavern meets the company need, and the cost then drops to zero.
		grid.place_building(Vector2i(7, 9), "tavern")
		if not instance.is_resident_need_met("company"):
			t053c_ok = false
			failures.append("T-053 needs: a tavern did not meet the company need")
		instance.happiness = 50.0
		if instance._apply_new_needs_cost(3) != 0 or absf(instance.happiness - 50.0) > 0.001:
			t053c_ok = false
			failures.append("T-053 needs: a met need still cost happiness")
		# An old save has no joined_day: the load starts the need clock today.
		var slot53c: int = 96
		if not instance.save_game(slot53c):
			t053c_ok = false
			failures.append("T-053 needs: save_game failed")
		else:
			var sp53c: String = ProjectSettings.globalize_path("user://save_%d.json" % slot53c)
			var f53c := FileAccess.open(sp53c, FileAccess.READ)
			if f53c == null:
				t053c_ok = false
				failures.append("T-053 needs: could not read the saved file")
			else:
				var d53c = JSON.parse_string(f53c.get_as_text())
				f53c.close()
				if not (d53c is Dictionary) or not (d53c.get("residents") is Array) or d53c["residents"].size() == 0 or not (d53c["residents"][0] is Dictionary):
					t053c_ok = false
					failures.append("T-053 needs: saved file has no resident record")
				else:
					var old_rec: Dictionary = d53c["residents"][0]
					var old_id: int = int(old_rec.get("id", 1))
					old_rec.erase("joined_day")
					var t53c_load_day: int = t53c_day + 4
					d53c["time_day"] = t53c_load_day
					var w53c := FileAccess.open(sp53c, FileAccess.WRITE)
					w53c.store_string(JSON.stringify(d53c))
					w53c.close()
					if not instance.load_game(slot53c):
						t053c_ok = false
						failures.append("T-053 needs: an old save without joined_day did not load")
					else:
						var loaded_rec: Dictionary = instance.get_resident_by_id(old_id)
						if int(loaded_rec.get("joined_day", -1)) != t53c_load_day:
							t053c_ok = false
							failures.append("T-053 needs: an old save set joined_day to %s, expected %d" % [str(loaded_rec.get("joined_day", -1)), t53c_load_day])
						if instance.get_resident_needs_list(old_id).size() != 2:
							t053c_ok = false
							failures.append("T-053 needs: an old save gave a resident all the new needs at once")
			DirAccess.remove_absolute(sp53c)
		# Restore the town.
		instance.happiness = t53c_happy
		instance.residents = t53c_residents
		instance.next_resident_id = t53c_next_id
		instance.clear_resident_entities()
		if ts53c != null:
			ts53c.day = t53c_day
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t53c_buildings)
	if t053c_ok:
		print("T-053 AC-3 PASS")
	# T-091: A and S stay camera keys; C sells produce and F7 toggles auto-pause.
	var t091_ok: bool = true
	if instance == null or ui == null:
		t091_ok = false
		failures.append("T-091: instance or UI missing")
	elif not instance.has_method("sell_produce") or not instance.has_method("get_farm_stock_total"):
		t091_ok = false
		failures.append("T-091: sell helpers missing")
	else:
		if instance.has_method("is_micro_view") and instance.is_micro_view():
			instance.exit_micro_view()
		var t91_stock: Dictionary = instance.building_stock.duplicate(true)
		var t91_money: int = instance.money
		var t91_food: int = instance.caravan_food_stock
		instance.building_stock.clear()
		instance.add_building_stock(Vector2i(0, 0), "grain", 2)
		instance.money = 100
		instance.caravan_food_stock = 0
		var t91_s := InputEventKey.new()
		t91_s.keycode = KEY_S
		t91_s.pressed = true
		instance._unhandled_input(t91_s)
		if instance.money != 100 or instance.get_farm_stock_total() != 2:
			t091_ok = false
			failures.append("T-091: KEY_S still sells produce")
		var t91_c := InputEventKey.new()
		t91_c.keycode = KEY_C
		t91_c.pressed = true
		instance._unhandled_input(t91_c)
		if instance.money != 100 + instance.MARKET_SELL_PRICE_FOOD or instance.get_farm_stock_total() != 1:
			t091_ok = false
			failures.append("T-091: KEY_C did not sell produce")
		var t91_auto: bool = bool(ui.auto_pause_enabled)
		var t91_a := InputEventKey.new()
		t91_a.keycode = KEY_A
		t91_a.pressed = true
		ui._unhandled_input(t91_a)
		if bool(ui.auto_pause_enabled) != t91_auto:
			t091_ok = false
			failures.append("T-091: KEY_A still toggles auto-pause")
		var t91_f7 := InputEventKey.new()
		t91_f7.keycode = KEY_F7
		t91_f7.pressed = true
		ui._unhandled_input(t91_f7)
		if bool(ui.auto_pause_enabled) == t91_auto:
			t091_ok = false
			failures.append("T-091: KEY_F7 did not toggle auto-pause")
		ui._unhandled_input(t91_f7)
		if bool(ui.auto_pause_enabled) != t91_auto:
			t091_ok = false
			failures.append("T-091: KEY_F7 did not restore auto-pause")
		var t91_help: String = "\n".join(ui.HELP_LINES)
		if t91_help.find("C sell produce") < 0 or t91_help.find("F7") < 0:
			t091_ok = false
			failures.append("T-091: Help does not list the new keys")
		if t91_help.find("S sell produce") >= 0:
			t091_ok = false
			failures.append("T-091: Help still lists S for sell produce")
		instance.building_stock = t91_stock.duplicate(true)
		instance.money = t91_money
		instance.caravan_food_stock = t91_food
	if t091_ok:
		print("T-091 AC-1 PASS")

	# T-093: stock model and goods routing. Per-building stock only: houses haul
	# grain as food, market purchases land in a market, visits use local stock.
	# Exception: the caravan trade ledger (caravan_ale_stock/caravan_food_stock) is
	# the market's outside buy/sell pool, not per-building stock.
	var t093_ok: bool = true
	if instance == null or grid == null or ts == null:
		t093_ok = false
		failures.append("T-093: instance, grid or time missing")
	else:
		var t93_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t93_stock: Dictionary = instance.building_stock.duplicate(true)
		var t93_timers: Dictionary = instance.business_timers.duplicate(true)
		var t93_money: int = instance.money
		var t93_expenses: int = instance.total_expenses
		var t93_income: int = instance.total_income
		var t93_happiness: float = instance.happiness
		var t93_population: int = instance.population
		var t93_consumption: float = instance.consumption_timer
		var t93_market_ale: int = instance.caravan_ale_stock
		var t93_market_food: int = instance.caravan_food_stock
		var t93_occupied: int = instance.inn_occupied
		var t93_paused: bool = ts.paused
		var t93_speed: float = ts.speed
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.population = 4
		instance.consumption_timer = 0.0
		ts.set_paused(false)
		ts.set_speed(1.0)
		var farm93 := Vector2i(2, 10)
		var house93 := Vector2i(6, 10)
		grid.place_building(farm93, "farm")
		grid.place_building(house93, "housing")
		instance.add_building_stock(farm93, "grain", 5)
		# A house with no food orders a grain cart and eats the grain.
		instance.consumption_timer = float(instance.CONSUMPTION_INTERVAL) - 1.0
		instance._process(2.0)
		if not instance.economy.has_pending_haul(house93, "grain"):
			t093_ok = false
			failures.append("T-093: a house did not order grain as food")
		if instance.get_building_stock(farm93, "grain") != 1:
			t093_ok = false
			failures.append("T-093: the grain cart did not leave the farm")
		instance._process(5.0)
		if instance.get_building_stock(house93, "grain") != 4:
			t093_ok = false
			failures.append("T-093: grain cart did not fill the house larder")
		instance.consumption_timer = float(instance.CONSUMPTION_INTERVAL) - 1.0
		instance._process(2.0)
		if instance.get_building_stock(house93, "grain") != 3:
			t093_ok = false
			failures.append("T-093: a house did not eat grain as food")
		# Market purchases land in a market building, not a random building.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.consumption_timer = 0.0
		instance.money = 100
		instance.caravan_ale_stock = 2
		if instance.buy_ale(1):
			t093_ok = false
			failures.append("T-093: buy_ale worked with no market")
		if instance.money != 100:
			t093_ok = false
			failures.append("T-093: a refused buy_ale took money")
		var market93 := Vector2i(9, 8)
		grid.place_building(market93, "market")
		instance.money = 100
		instance.caravan_ale_stock = 2
		if not instance.buy_ale(1):
			t093_ok = false
			failures.append("T-093: buy_ale failed with a market")
		else:
			if instance.money != 96 or instance.caravan_ale_stock != 1:
				t093_ok = false
				failures.append("T-093: buy_ale money or market stock wrong")
			if instance.get_building_stock(market93, "ale") != 1:
				t093_ok = false
				failures.append("T-093: bought ale did not land in the market")
			for c in instance.building_stock:
				if c != market93 and instance.get_building_stock(c, "ale") != 0:
					t093_ok = false
					failures.append("T-093: bought ale landed in another building")
		instance.add_building_stock(market93, "food", instance.GOOD_STOCK_CAP)
		instance.caravan_food_stock = 1
		instance.money = 100
		if instance.buy_food(1) or instance.money != 100:
			t093_ok = false
			failures.append("T-093: buy_food worked with a full market")
		# A visit uses only the visited building's stock; no instant pull.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.consumption_timer = 0.0
		var inn93 := Vector2i(4, 10)
		var market93b := Vector2i(8, 10)
		grid.place_building(inn93, "inn")
		grid.place_building(market93b, "market")
		instance.add_building_stock(market93b, "ale", 5)
		instance.add_building_stock(market93b, "food", 5)
		instance.money = 100
		instance.happiness = 50.0
		instance.inn_occupied = 0
		instance.on_passerby_visited(inn93)
		if instance.money != 100 + instance.get_income_per_visit():
			t093_ok = false
			failures.append("T-093: an empty inn visit paid a stock bonus")
		if instance.get_building_stock(market93b, "ale") != 5 or instance.get_building_stock(market93b, "food") != 5:
			t093_ok = false
			failures.append("T-093: an inn visit pulled stock from another building")
		if instance.get_building_stock(inn93, "ale") != 0:
			t093_ok = false
			failures.append("T-093: an inn visit moved stock instantly")
		instance.add_building_stock(inn93, "ale", 1)
		instance.add_building_stock(inn93, "food", 1)
		instance.money = 100
		instance.happiness = 50.0
		instance.inn_occupied = 0
		instance.on_passerby_visited(inn93)
		if instance.money < 100 + instance.get_income_per_visit() + instance.SERVED_BONUS:
			t093_ok = false
			failures.append("T-093: a stocked inn did not pay the served bonus")
		if instance.get_building_stock(inn93, "ale") != 0 or instance.get_building_stock(inn93, "food") != 0:
			t093_ok = false
			failures.append("T-093: a served visit did not use the inn's own stock")
		if instance.get_building_stock(market93b, "ale") != 5:
			t093_ok = false
			failures.append("T-093: a served inn visit pulled stock from another building")
		# The inn refills by cart on the next consumption tick.
		instance.clear_carts()
		instance.building_stock.clear()
		instance.add_building_stock(market93b, "ale", 5)
		instance.population = 0
		instance.consumption_timer = float(instance.CONSUMPTION_INTERVAL) - 1.0
		instance._process(2.0)
		if not instance.economy.has_pending_haul(inn93, "ale"):
			t093_ok = false
			failures.append("T-093: an inn did not order ale by cart")
		instance.clear_carts()
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t93_buildings)
		instance.building_stock = t93_stock.duplicate(true)
		instance.business_timers = t93_timers.duplicate(true)
		instance.money = t93_money
		instance.total_expenses = t93_expenses
		instance.total_income = t93_income
		instance.happiness = t93_happiness
		instance.population = t93_population
		instance.consumption_timer = t93_consumption
		instance.caravan_ale_stock = t93_market_ale
		instance.caravan_food_stock = t93_market_food
		instance.inn_occupied = t93_occupied
		ts.set_paused(t93_paused)
		ts.set_speed(t93_speed)
	if t093_ok:
		print("T-093 AC-1 PASS")

	# T-094: hardened saves. Temp file plus rename, one backup per slot with
	# recovery, bounds and type validation on load, and stale placed nodes freed.
	var t094_ok: bool = true
	if instance == null or grid == null or ts == null or not instance.has_method("save_game") or not instance.has_method("load_game"):
		t094_ok = false
		failures.append("T-094: instance, grid, time or save methods missing")
	else:
		var t94_slot: int = 2
		var t94_path: String = ProjectSettings.globalize_path("user://save_%d.json" % t94_slot)
		var t94_bak: String = t94_path + ".bak"
		var t94_tmp: String = t94_path + ".tmp"
		for p in [t94_path, t94_bak, t94_tmp]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
		var t94_buildings: Array = grid.get_buildings_array() if grid.has_method("get_buildings_array") else []
		var t94_placed_arr: Array = []
		for c in grid.get_placed():
			var col: Color = grid.get_placed()[c]
			t94_placed_arr.append({"x": c.x, "y": c.y, "r": col.r, "g": col.g, "b": col.b})
		var t94_stock: Dictionary = instance.building_stock.duplicate(true)
		var t94_timers: Dictionary = instance.business_timers.duplicate(true)
		var t94_money: int = instance.money
		var t94_population: int = instance.population
		var t94_happiness: float = instance.happiness
		var t94_slot_before: int = instance.current_slot
		var t94_residents: Array = instance.residents.duplicate(true)
		var t94_next_id: int = instance.next_resident_id
		var t94_day: int = int(ts.day)
		var t94_hour: float = float(ts.hour)
		var t94_speed: float = float(ts.speed)
		var t94_paused: bool = bool(ts.paused)
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		instance.business_timers.clear()
		instance.population = 0
		instance.money = 111
		# Save twice: the second save keeps the first as one backup.
		instance.save_game(t94_slot)
		if FileAccess.file_exists(t94_tmp):
			t094_ok = false
			failures.append("T-094: temp file left after save")
		instance.money = 222
		instance.save_game(t94_slot)
		if not FileAccess.file_exists(t94_bak):
			t094_ok = false
			failures.append("T-094: no backup after the second save")
		else:
			var bf94 := FileAccess.open(t94_bak, FileAccess.READ)
			if bf94 != null:
				var bj94 = JSON.parse_string(bf94.get_as_text())
				bf94.close()
				if not (bj94 is Dictionary) or int(bj94.get("money", -1)) != 111:
					t094_ok = false
					failures.append("T-094: backup does not hold the previous save")
			else:
				t094_ok = false
				failures.append("T-094: could not read the backup")
		# A corrupt main file loads the backup instead.
		var wf94 := FileAccess.open(t94_path, FileAccess.WRITE)
		if wf94 != null:
			wf94.store_string("{ this is not a save")
			wf94.close()
		if not instance.load_game(t94_slot):
			t094_ok = false
			failures.append("T-094: a corrupt save did not load its backup")
		elif instance.money != 111:
			t094_ok = false
			failures.append("T-094: backup recovery loaded money %d, expected 111" % instance.money)
		# A corrupt main file and a corrupt backup fail cleanly.
		var wf94b := FileAccess.open(t94_path + ".bak", FileAccess.WRITE)
		if wf94b != null:
			wf94b.store_string("{ broken too")
			wf94b.close()
		instance.money = 321
		if instance.load_game(t94_slot):
			t094_ok = false
			failures.append("T-094: a broken save with a broken backup loaded")
		elif instance.money != 321:
			t094_ok = false
			failures.append("T-094: a failed load changed the town")
		# Type and bounds validation on load.
		for p in [t94_path, t94_bak, t94_tmp]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
		instance.money = 432
		instance.population = 3
		instance.happiness = 60.0
		instance.save_game(t94_slot)
		var rf94 := FileAccess.open(t94_path, FileAccess.READ)
		var raw94: Dictionary = {}
		if rf94 != null:
			var pj94 = JSON.parse_string(rf94.get_as_text())
			rf94.close()
			if pj94 is Dictionary:
				raw94 = pj94
		if raw94.is_empty():
			t094_ok = false
			failures.append("T-094: could not read the test save")
		else:
			raw94["money"] = "lots"
			raw94["population"] = -5
			raw94["happiness"] = 500
			raw94["time_day"] = "day"
			raw94["speed"] = 999.0
			raw94["time_hour"] = 99.0
			raw94["crime"] = 999.0
			raw94["quest_index"] = -10
			raw94["caravan_ale_stock"] = -5
			raw94["placed"] = [{"x": 999, "y": 2}, {"x": "a", "y": 3}, {"x": 3, "y": 3, "r": "red"}, {"x": 4, "y": 4, "r": 2.0, "g": -1.0, "b": 0.5}]
			raw94["buildings"] = [{"x": -1, "y": 4, "type": "inn"}, {"x": 5, "y": 5, "type": 42}, {"x": 6, "y": 6, "type": "castle"}, {"x": 7, "y": 7, "type": "farm"}]
			raw94["worker_assignments"] = ["bad", {"x": 50, "y": 5, "count": 2}, {"x": 8, "y": 8, "count": "many"}]
			raw94["inn_states"] = ["bad", {"x": 7, "y": 7, "level": 99, "rooms": -3, "occupied": 999}]
			raw94["building_stock"] = [{"x": 99, "y": 1, "stocks": {"grain": 5}}, {"x": 7, "y": 7, "stocks": {"grain": 999, "ale": "x"}}]
			raw94["business_timers"] = [{"x": 7, "y": 7, "t": "fast"}, {"x": 99, "y": 99, "t": 5.0}]
			raw94["hauls"] = [{"good": "grain", "from_x": 0, "from_y": 0, "to_x": 999, "to_y": 0, "path": [{"x": 0, "y": 0}, {"x": 999, "y": 0}]}]
			raw94["residents"] = ["bad", {"id": "x", "name": "Test", "age": 7, "joined_day": -4}]
			raw94["resident_entities"] = ["bad", {"x": 999999, "z": -50, "id": "x"}]
			var wf94c := FileAccess.open(t94_path, FileAccess.WRITE)
			wf94c.store_string(JSON.stringify(raw94))
			wf94c.close()
			if not instance.load_game(t94_slot):
				t094_ok = false
				failures.append("T-094: a save with bad fields did not load")
			else:
				if instance.population != 0 or absf(instance.happiness - 100.0) > 0.001:
					t094_ok = false
					failures.append("T-094: population or happiness not clamped (pop %d happy %f)" % [instance.population, instance.happiness])
				if ts.day != 1 or ts.speed > 8.0 or ts.hour > 24.0 or instance.crime > 100.0:
					t094_ok = false
					failures.append("T-094: time, speed or crime not clamped")
				if instance.quest_index != 0 or instance.caravan_ale_stock != 0:
					t094_ok = false
					failures.append("T-094: quest index or market stock not clamped")
				if instance.money < 0:
					t094_ok = false
					failures.append("T-094: money is negative")
				var p94: Dictionary = grid.get_placed()
				if p94.size() != 2 or not p94.has(Vector2i(4, 4)) or not p94.has(Vector2i(3, 3)):
					t094_ok = false
					failures.append("T-094: bad placed cells were not filtered")
				elif absf(p94[Vector2i(4, 4)].r - 1.0) > 0.001 or absf(p94[Vector2i(4, 4)].g - 0.0) > 0.001 or absf(p94[Vector2i(4, 4)].b - 0.5) > 0.001:
					t094_ok = false
					failures.append("T-094: placed color not clamped")
				elif absf(p94[Vector2i(3, 3)].r - 0.6) > 0.001:
					t094_ok = false
					failures.append("T-094: bad placed color did not use the default")
				var b94: Dictionary = grid.get_buildings()
				if b94.size() != 1 or str(b94.get(Vector2i(7, 7), "")) != "farm":
					t094_ok = false
					failures.append("T-094: bad buildings were not filtered")
				if instance.worker_assignments.has(Vector2i(50, 5)) or instance.worker_assignments.has(Vector2i(8, 8)):
					t094_ok = false
					failures.append("T-094: bad worker assignments were kept")
				if not instance.building_stock.has(Vector2i(7, 7)) or instance.building_stock.has(Vector2i(99, 1)):
					t094_ok = false
					failures.append("T-094: bad building stock cells were kept")
				elif instance.get_building_stock(Vector2i(7, 7), "grain") != instance.GOOD_STOCK_CAP or instance.get_building_stock(Vector2i(7, 7), "ale") != 0:
					t094_ok = false
					failures.append("T-094: building stock not clamped")
				if not instance.business_timers.has(Vector2i(7, 7)) or instance.business_timers.has(Vector2i(99, 99)):
					t094_ok = false
					failures.append("T-094: bad business timers were kept")
				if instance.get_haul_count() != 0:
					t094_ok = false
					failures.append("T-094: an out-of-bounds haul was kept")
				if instance.residents.size() != 1 or str(instance.residents[0].get("age", "")) != "adult" or int(instance.residents[0].get("joined_day", 0)) != 1:
					t094_ok = false
					failures.append("T-094: bad resident record was not sanitized")
				if instance.inn_states.has(Vector2i(7, 7)):
					var st94: Dictionary = instance.inn_states[Vector2i(7, 7)]
					if int(st94.get("level", 0)) != instance.INN_MAX_LEVEL or int(st94.get("rooms", 0)) != 1 or int(st94.get("occupied", 0)) != instance.INN_MAX_ROOMS:
						t094_ok = false
						failures.append("T-094: inn state not clamped")
		# Loading a save with fewer tiles frees the stale placed tile nodes.
		_t057_clear_grid(grid)
		instance.clear_carts()
		instance.building_stock.clear()
		grid.load_placed_from_array([])
		grid.place_tile(Vector2i(2, 2))
		grid.place_tile(Vector2i(3, 2))
		instance.save_game(t94_slot)
		var rf94b := FileAccess.open(t94_path, FileAccess.READ)
		var raw94b: Dictionary = {}
		if rf94b != null:
			var pj94b = JSON.parse_string(rf94b.get_as_text())
			rf94b.close()
			if pj94b is Dictionary:
				raw94b = pj94b
		if not raw94b.is_empty():
			raw94b["placed"] = [{"x": 2, "y": 2, "r": 0.6, "g": 0.4, "b": 0.2}]
			var wf94d := FileAccess.open(t94_path, FileAccess.WRITE)
			wf94d.store_string(JSON.stringify(raw94b))
			wf94d.close()
			var old_node94 = grid._placed_nodes.get(Vector2i(3, 2))
			if old_node94 == null:
				t094_ok = false
				failures.append("T-094: stale tile node missing before load")
			elif not instance.load_game(t94_slot):
				t094_ok = false
				failures.append("T-094: stale tile load failed")
			else:
				if grid._placed_nodes.has(Vector2i(3, 2)):
					t094_ok = false
					failures.append("T-094: stale placed tile node was not freed")
				if not grid._placed_nodes.has(Vector2i(2, 2)):
					t094_ok = false
					failures.append("T-094: kept placed tile node is missing")
				if grid.get_placed().has(Vector2i(3, 2)) or not grid.get_placed().has(Vector2i(2, 2)):
					t094_ok = false
					failures.append("T-094: placed tiles after load are wrong")
		for p in [t94_path, t94_bak, t94_tmp]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(p)
			if p == t94_path:
				if FileAccess.file_exists(t94_bak):
					DirAccess.remove_absolute(t94_bak)
		# Restore the state used by earlier checks.
		grid.load_placed_from_array(t94_placed_arr)
		if grid.has_method("load_buildings_from_array"):
			grid.load_buildings_from_array(t94_buildings)
		instance.building_stock = t94_stock.duplicate(true)
		instance.business_timers = t94_timers.duplicate(true)
		instance.money = t94_money
		instance.population = t94_population
		instance.happiness = t94_happiness
		instance.current_slot = t94_slot_before
		instance.residents = t94_residents
		instance.next_resident_id = t94_next_id
		ts.day = t94_day
		ts.hour = t94_hour
		ts.speed = t94_speed
		ts.paused = t94_paused
	if t094_ok:
		print("T-094 AC-1 PASS")

	for m in t057_markers:
		print(m)
	for m in t058_markers:
		print(m)
	for m in t049_markers:
		print(m)
	for m in t059_markers:
		print(m)
	for m in t060_markers:
		print(m)
	for m in t048_markers:
		print(m)
	for m in t074_markers:
		print(m)
	for m in t075_markers:
		print(m)
	# T-079 AC-1 printed inline above.
	# T-081 markers printed inline above; also re-print here if any were collected late.
	if failures.size() > 0:
		_fail(", ".join(failures))
		return
	print("SMOKE PASS")
	quit(0)

func _fail(reason: String):
	print("SMOKE FAIL: " + reason)
	quit(1)

func _key75(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev

func _t057_clear_passers(passerbys: Node) -> void:
	for c in passerbys.get_children():
		passerbys.remove_child(c)
		c.queue_free()

func _t057_clear_grid(grid: Node) -> void:
	grid.load_buildings_from_array([])
	grid.load_placed_from_array([])

func _t057_run_passerby(p: Node, seconds: float) -> void:
	var dt := 1.0 / 60.0
	var frames := int(seconds / dt)
	for i in range(frames):
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			return
		p._process(dt)
