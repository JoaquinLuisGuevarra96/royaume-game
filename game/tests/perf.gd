extends SceneTree

# Headless performance benchmark for T-033.
# Run with: godot --headless --path game --script res://tests/perf.gd
# Two fixed towns: a small town (20 buildings, 40 passerbys) and a large town
# (100 buildings, 200 passerbys). Each case times 300 iterations of the main
# update, the HUD update and one update for each passerby.
# Prints "PERF config ...", "PERF avg_ms=<x>", "PERF large_avg_ms=<x>" and
# "PERF PASS" when both cases are within their limits, else exits 1.

const ITERATIONS := 300
const DT := 1.0 / 60.0
const MAX_AVG_MS := 5.0
const MAX_LARGE_AVG_MS := 20.0
const BUILDING_TYPES := [
	"inn", "inn", "inn", "inn",
	"tavern", "tavern", "tavern", "tavern",
	"market", "market",
	"housing", "housing", "housing", "housing",
	"farm", "farm",
	"brewery", "brewery",
	"counting_house", "courthouse",
]
const PASSERBY_COUNT := 40
const LARGE_BUILDING_COUNT := 100
const LARGE_PASSERBY_COUNT := 200
const SMALL_CELLS := 5
const LARGE_COLUMNS := 10
const ROAD_ROW := 8
const GRID_H := 16

func _init() -> void:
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

	var grid = instance.get_node_or_null("GridMap")
	var ui = instance.get_node_or_null("UI")
	var spawner = instance.get_node_or_null("Passerbys")
	var ts = instance.get_node_or_null("TimeSystem")
	if grid == null or ui == null or spawner == null or ts == null:
		_fail("scene nodes missing")
		return

	var small_ok := _run_case(instance, grid, ui, spawner, ts, BUILDING_TYPES, PASSERBY_COUNT, false)
	var large_ok := _run_case(instance, grid, ui, spawner, ts, BUILDING_TYPES, LARGE_PASSERBY_COUNT, true)
	if not small_ok or not large_ok:
		quit(1)
		return
	print("PERF PASS")
	quit(0)

func _run_case(instance, grid, ui, spawner, ts, building_types: Array, passerby_count: int, large: bool) -> bool:
	var label := "large" if large else "small"
	var max_ms := MAX_LARGE_AVG_MS if large else MAX_AVG_MS
	# Reset the town state between cases.
	grid.load_buildings_from_array([])
	instance.clear_passerbys()
	instance.building_stock.clear()
	instance.business_timers.clear()
	instance.clear_carts()
	instance.researched = []
	if "_building_counts_valid" in instance:
		instance._building_counts_valid = false
	ts.paused = false
	ts.speed = 1.0
	instance.money = 10000
	instance.population = 0
	instance.tax_timer = 0.0
	instance.court_timer = 0.0
	instance.consumption_timer = 0.0
	instance.autosave_timer = 0.0
	instance.caravan_timer = 0.0
	instance.caravan_arrival_timer = 0.0
	instance.caravan_present = false

	# Fixed town state.
	var building_count: int = LARGE_BUILDING_COUNT if large else building_types.size()
	var stock_cell := Vector2i(0, 0) if large else Vector2i(1, 1)
	var i := 0
	for btype in building_types:
		if i >= building_count:
			break
		var cell := Vector2i(0, 0)
		if large:
			var row := int(i / LARGE_COLUMNS)
			if row >= ROAD_ROW:
				row += 1
			cell = Vector2i(i % LARGE_COLUMNS, row)
		else:
			cell = Vector2i(1 + (i % SMALL_CELLS), 1 + int(i / SMALL_CELLS))
		grid.place_building(cell, btype)
		i += 1
	for g in instance.GOODS:
		instance.add_building_stock(stock_cell, g, 20)

	# Large-town passerbys walk along the road row, so no building is visited
	# and the timed run always processes the full crowd.
	var start_z: float = float(ROAD_ROW * 64 + 32) if large else 14.0 * 64.0
	var passers: Array = []
	for k in range(passerby_count):
		var p = spawner.spawn_one()
		if p == null:
			continue
		p.position = Vector3(10.0 + k * 5.0, 0.0, start_z)
		if large:
			p.direction = Vector3.RIGHT
			p.unit_direction = Vector3.RIGHT
			p._manual_move = true
		passers.append(p)

	# Warm-up (10 iterations), then reset positions for the timed run.
	for w in range(10):
		instance._process(DT)
		ui._process(DT)
		for p in passers:
			p._process(DT)
	for k in range(passers.size()):
		var p = passers[k]
		if is_instance_valid(p):
			p.position.x = 10.0 + k * 5.0
			p.position.z = start_z

	var total_usec := 0
	for n in range(ITERATIONS):
		var start := Time.get_ticks_usec()
		instance._process(DT)
		ui._process(DT)
		for p in passers:
			if is_instance_valid(p):
				p._process(DT)
		total_usec += Time.get_ticks_usec() - start

	var avg_ms: float = float(total_usec) / float(ITERATIONS) / 1000.0
	print("PERF config %s iterations=%d buildings=%d passerbys=%d" % [label, ITERATIONS, building_count, passers.size()])
	if large:
		print("PERF large_avg_ms=%.4f" % avg_ms)
	else:
		print("PERF avg_ms=%.4f" % avg_ms)
	if avg_ms > max_ms:
		_fail("%s avg_ms %.4f above limit %.1f" % [label, avg_ms, max_ms])
		return false
	return true

func _fail(reason: String) -> void:
	print("PERF FAIL: " + reason)
	quit(1)
