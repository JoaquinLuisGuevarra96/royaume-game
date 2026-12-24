extends SceneTree

const ITERATIONS := 100
const DT := 1.0 / 60.0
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
	var instance = main_scene.instantiate()
	root.add_child(instance)
	await process_frame
	await process_frame
	var grid = instance.get_node_or_null("GridMap")
	var ui = instance.get_node_or_null("UI")
	var spawner = instance.get_node_or_null("Passerbys")
	var ts = instance.get_node_or_null("TimeSystem")
	if grid == null or ui == null or spawner == null or ts == null:
		print("MISSING")
		quit(1)
		return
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
	for w in range(10):
		instance._process(DT)
		ui._process(DT)
		for p in passers:
			p._process(DT)
	for p in passers:
		if is_instance_valid(p):
			p.position.z = 14.0 * 64.0
			p.position.x = 10.0 + passers.find(p) * 5.0
	var t_main := 0
	var t_ui := 0
	var t_pass := 0
	for n in range(ITERATIONS):
		var s := Time.get_ticks_usec()
		instance._process(DT)
		t_main += Time.get_ticks_usec() - s
		s = Time.get_ticks_usec()
		ui._process(DT)
		t_ui += Time.get_ticks_usec() - s
		s = Time.get_ticks_usec()
		for p in passers:
			if is_instance_valid(p):
				p._process(DT)
		t_pass += Time.get_ticks_usec() - s
	print("PROF main_ms=%.4f ui_ms=%.4f pass_ms=%.4f total_ms=%.4f" % [float(t_main)/ITERATIONS/1000.0, float(t_ui)/ITERATIONS/1000.0, float(t_pass)/ITERATIONS/1000.0, float(t_main+t_ui+t_pass)/ITERATIONS/1000.0])
	quit(0)
