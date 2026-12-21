extends Node2D

const SPAWN_INTERVAL := 5.0
# T-057: passerbys cycle their wanted building type: inn, tavern, market.
const WISHES := ["inn", "tavern", "market"]

const PASSERBY_SCRIPT = preload("res://scripts/passerby.gd")

var road_y := 8.0 * 64.0
var _timer := 0.0
var _wish_index := 0
# Performance pass (T-033): cache node references instead of resolving every frame.
var main_node: Node
var time_sys: Node
var grid: Node

func _ready() -> void:
	main_node = get_parent()
	if main_node != null:
		if main_node.has_node("TimeSystem"):
			time_sys = main_node.get_node("TimeSystem")
		if main_node.has_node("GridMap"):
			grid = main_node.get_node("GridMap")

func _process(delta: float) -> void:
	if time_sys != null and time_sys.paused:
		return
	var interval := SPAWN_INTERVAL
	if main_node != null and main_node.has_method("get_spawn_interval"):
		interval = main_node.get_spawn_interval()
	# T-049: game speed scales spawning, not only the clock.
	_timer += delta * (float(time_sys.speed) if time_sys != null else 1.0)
	if _timer >= interval:
		_timer -= interval
		spawn_one()

func spawn_one(wanted_type: String = "") -> Node2D:
	if main_node == null:
		main_node = get_parent()
	if time_sys == null and main_node != null and main_node.has_node("TimeSystem"):
		time_sys = main_node.get_node("TimeSystem")
	if grid == null and main_node != null and main_node.has_node("GridMap"):
		grid = main_node.get_node("GridMap")
	var p := PASSERBY_SCRIPT.new()
	p.position = Vector2(-32.0, road_y)
	p.time_sys = time_sys
	if wanted_type != "":
		p.wanted_type = wanted_type
	else:
		p.wanted_type = WISHES[_wish_index % WISHES.size()]
		_wish_index += 1
	if main_node != null:
		p.grid = grid
		if main_node.has_method("on_passerby_visited"):
			p.visited_inn.connect(main_node.on_passerby_visited)
		if main_node.has_method("on_tavern_visited"):
			p.visited_tavern.connect(main_node.on_tavern_visited)
		if main_node.has_method("on_market_visited"):
			p.visited_market.connect(main_node.on_market_visited)
	add_child(p)
	return p
