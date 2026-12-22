extends SceneTree

# Headless performance benchmark for T-033.
# Run with: godot --headless --path game --script res://tests/perf.gd
# Fixed busy town (20 buildings, 40 passerbys). Times 300 iterations of the
# main update, the HUD update and one update for each passerby.
# Prints "PERF avg_ms=<x>" and "PERF PASS" when avg_ms <= 5.0, else exits 1.

const ITERATIONS := 300
const DT := 1.0 / 60.0
const MAX_AVG_MS := 5.0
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

	# Fixed town state.
	if grid.has_method("load_buildings_from_array"):
		grid.load_buildings_from_array([])
	var i := 0
	for btype in BUILDING_TYPES:
		var cell := Vector2i(1 + (i % 5), 1 + int(i / 5))
		grid.place_building(cell, btype)
		i += 1
	ts.paused = false
	ts.speed = 1.0
	instance.money = 10000
	instance.population = 0
	instance.tax_timer = 0.0
	instance.court_timer = 0.0
	instance.consumption_timer = 0.0
	instance.autosave_timer = 0.0
	for g in instance.GOODS:
		instance.add_building_stock(Vector2i(1, 1), g, 20)

	var passers: Array = []
	for k in range(PASSERBY_COUNT):
		var p = spawner.spawn_one()
		p.position = Vector3(10.0 + k * 5.0, 0.0, 14.0 * 64.0)
		passers.append(p)

	# Warm-up (10 iterations), then reset positions for the timed run.
	for w in range(10):
		instance._process(DT)
		ui._process(DT)
		for p in passers:
			p._process(DT)
	for p in passers:
		if is_instance_valid(p):
			p.position.z = 14.0 * 64.0
			p.position.x = 10.0 + passers.find(p) * 5.0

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
	print("PERF config iterations=%d buildings=%d passerbys=%d" % [ITERATIONS, BUILDING_TYPES.size(), passers.size()])
	print("PERF avg_ms=%.4f" % avg_ms)
	if avg_ms > MAX_AVG_MS:
		_fail("avg_ms %.4f above limit %.1f" % [avg_ms, MAX_AVG_MS])
		return
	print("PERF PASS")
	quit(0)

func _fail(reason: String) -> void:
	print("PERF FAIL: " + reason)
	quit(1)
