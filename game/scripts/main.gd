extends Node3D

const SAVE_PATH := "user://save.json"
const AUTOSAVE_INTERVAL := 120.0
const SAVE_SLOT_COUNT := 3

var current_slot: int = 0
var autosave_timer: float = 0.0
var last_load_error: String = ""

var money: int = 100
var population: int = 0
var happiness: float = 50.0
var inn_level: int = 1
# Inn rework v2 (T-044): rooms are the source of lodging capacity.
var inn_rooms: int = 2
var inn_occupied: int = 0
# T-076: per-building inn state. Keyed by Vector2i cell -> {level, rooms, occupied}.
var inn_states: Dictionary = {}
var inn_last_reset_day: int = 1

# Per-resident tracking (T-034). Economy still uses the aggregate `population`.
var residents: Array = []
var next_resident_id: int = 1

# Resident entities (T-037). Moving entity nodes; aggregate economy stays unchanged.
var resident_entities: Array = []

# Resident needs (T-035). Aggregate needs per 4 residents: food and drink units demanded.
var resident_needs_food: int = 0
var resident_needs_drink: int = 0

# Values system (T-036, hexagonal). Town-level scores (0..100) for six axes.
var value_military: float = 0.0
var value_wealth: float = 0.0
var value_science: float = 0.0
var value_culture: float = 0.0
var value_nature: float = 0.0
var value_faith: float = 0.0

var build_mode: String = ""
# T-075: micro view (view inside the inn). The town grid stays the one source of truth.
var micro_view_active: bool = false
var micro_view_cell: Vector2i = Vector2i(-1, -1)
var micro_note: String = ""
# Cell under the mouse, used by Enter and the View inside action.
var hover_cell: Vector2i = Vector2i(-1, -1)
var total_income: int = 0
var total_expenses: int = 0

const INCOME_PER_VISIT := 10

# Values system (T-036, hexagonal). Complement pairs (adjacent, mutual boosters) and
# opposite pairs (across the hex, threshold-gated inverses).
const VALUE_COMPLEMENTS := {
	"military": ["wealth", "faith"],
	"wealth": ["military", "science"],
	"science": ["wealth", "culture"],
	"culture": ["science", "nature"],
	"nature": ["culture", "faith"],
	"faith": ["nature", "military"],
}
const VALUE_OPPOSITES := {
	"military": "culture",
	"wealth": "nature",
	"science": "faith",
	"culture": "military",
	"nature": "wealth",
	"faith": "science",
}
const VALUE_NAMES := ["military", "wealth", "science", "culture", "nature", "faith"]
const VALUE_OPPOSITE_PAIRS := [["military", "culture"], ["wealth", "nature"], ["science", "faith"]]
const INN_COST := 50
const TAVERN_COST := 100
const TAVERN_INCOME := 20
const TAVERN_STOCK_BONUS := 10
const MARKET_COST := 150
const HOUSING_COST := 80
const FARM_COST := 70
const COUNTING_HOUSE_COST := 120
const COUNTING_HOUSE_INCOME := 8
const COURTHOUSE_COST := 150
const TOWN_HALL_COST := 200
const COURT_INTERVAL := 60.0
const COURT_FINE := 6
const COURT_CRIME_REDUCTION := 5.0
const COURT_CURFEW_CRIME_REDUCTION := 3.0
const CURFEW_HAPPINESS_COST := 0.5
const TAX_INTERVAL := 60.0
const FARM_INTERVAL := 60.0
const FARM_AMOUNT := 5
const RESIDENTS_PER_HOUSE := 4
const CONSUMPTION_INTERVAL := 60.0
const RENT_PER_RESIDENT := 1
const RESIDENCY_FEE := 10
const MARKET_INCOME := 5
const MARKET_BUY_PRICE_ALE := 4
const MARKET_BUY_PRICE_FOOD := 3
const MARKET_SELL_PRICE_ALE := 2
const MARKET_SELL_PRICE_FOOD := 1
const RESTOCK_COST := 20
const RESTOCK_AMOUNT := 5
const SERVED_BONUS := 5
const TAVERN_FARM_BONUS := 2

# Inn upgrade (T-029): one town-wide inn level, 1 to 3.
const INN_MAX_LEVEL := 3
const INN_UPGRADE_COSTS := {2: 100, 3: 250}
const INN_LEVEL_INCOME := 3
const INN_LEVEL_APPEAL := 0.5
# Inn rework v2 (T-044): buildable rooms and lodging.
const INN_ROOM_COST := 50
const INN_MAX_ROOMS := 10
const INN_LODGING_PRICE := 5

# Town interconnection (T-030): one good registry and one capped town stock.
const GOOD_STOCK_CAP := 40
const GOODS := {
	"grain": {"name": "Grain", "price": 1, "category": "food"},
	"ale": {"name": "Ale", "price": 2, "category": "drink"},
	"food": {"name": "Food", "price": 1, "category": "food"},
	"ore": {"name": "Ore", "price": 3, "category": "material"},
	"tools": {"name": "Tools", "price": 6, "category": "craft"},
}
const BREWERY_COST := 140
const BREWERY_INTERVAL := 30.0
const BREWERY_UPKEEP := 3
# A business definition drives the generic tick. tech_boosted businesses keep their tech effects.
const BUSINESS_DEFS := {
	"farm": {"inputs": {}, "outputs": {"grain": FARM_AMOUNT}, "interval": FARM_INTERVAL, "upkeep": 0, "cost": FARM_COST, "tech_boosted": true},
	"brewery": {"inputs": {"grain": 3}, "outputs": {"ale": 1}, "interval": BREWERY_INTERVAL, "upkeep": BREWERY_UPKEEP, "cost": BREWERY_COST, "tech_boosted": false},
}

# External economy (Phase 8, T-019): outside (caravan) prices.
const OUTSIDE_BUY_PRICE_ALE := 3
const OUTSIDE_BUY_PRICE_FOOD := 2
const OUTSIDE_SELL_PRICE_ALE := 6
const OUTSIDE_SELL_PRICE_FOOD := 5
const CARAVAN_VISIT_INTERVAL := 60.0
const CARAVAN_VISIT_DURATION := 15.0
const MARKET_DAY_INTERVAL := 7
const MARKET_DAY_STALL_FEE := 10

# Per-building stock (T-065): cell (Vector2i) -> {good: int}.
var building_stock: Dictionary = {}
var business_timers: Dictionary = {}  # Vector2i (business cell) -> float
var market_ale_stock: int = 0
var market_food_stock: int = 0
var worker_assignments: Dictionary = {}  # Vector2i -> int (assigned workers per business building)
var tax_timer: float = 0.0
var court_timer: float = 0.0
# Performance pass (T-033): cached building counts, refreshed at most every 0.5 s.
const BUILDING_COUNT_REFRESH := 0.5
var cached_counting_houses: int = 0
var cached_courthouses: int = 0
var _building_count_timer: float = 0.0
var _building_counts_valid: bool = false
var crime: float = 0.0
var curfew_active: bool = false
var caravan_timer: float = 0.0
var caravan_present: bool = false
var caravan_visit_timer: float = 0.0
var caravan_arrival_timer: float = 0.0
var market_day_active: bool = false
var last_market_day: int = 0

# Developer tools (Phase 12, T-020): runtime-only state, not persisted.
var debug_mode: bool = false
var god_mode: bool = false
var consumption_timer: float = 0.0
const CARAVAN_INTERVAL := 30.0
const CARAVAN_AMOUNT := 5

# Tech tree v1 (T-008) skeleton plus v2 present-feature techs (T-010) and v1 gameplay effects (tech-effects session).
const TECHS := {
	"heavy_plow": {"name": "Heavy Plow", "group": "Agriculture", "cost": 60, "hours": 12.0, "requires": "", "unlocks": "Farm output +2 per farm"},
	"three_field": {"name": "Three-Field Rotation", "group": "Agriculture", "cost": 100, "hours": 24.0, "requires": "heavy_plow", "unlocks": "Farm output +3 per farm"},
	"horse_collar": {"name": "Horse Collar", "group": "Agriculture", "cost": 80, "hours": 16.0, "requires": "heavy_plow", "unlocks": "Farm interval 60s to 45s"},
	"crop_rotation": {"name": "Crop Rotation", "group": "Agriculture", "cost": 120, "hours": 24.0, "requires": "three_field", "unlocks": "Farm output +4 per farm"},
	"stone_buildings": {"name": "Stone Buildings", "group": "Construction", "cost": 120, "hours": 24.0, "requires": "", "unlocks": "Residents per house 4 to 6"},
	"road_improvements": {"name": "Road Improvements", "group": "Construction", "cost": 70, "hours": 16.0, "requires": "", "unlocks": "Passerbys spawn every 3s"},
	"frugal_construction": {"name": "Frugal Construction", "group": "Construction", "cost": 90, "hours": 20.0, "requires": "", "unlocks": "Inn costs 35 money"},
	"stone_walls": {"name": "Stone Walls", "group": "Construction", "cost": 150, "hours": 30.0, "requires": "stone_buildings", "unlocks": "Housing costs 60 money"},
	"water_mill": {"name": "Water Mill", "group": "Industry", "cost": 150, "hours": 36.0, "requires": "stone_buildings", "unlocks": "Farm output +2 per farm"},
	"windmill": {"name": "Windmill", "group": "Industry", "cost": 160, "hours": 32.0, "requires": "water_mill", "unlocks": "Farm output +3 per farm"},
	"forge_improvements": {"name": "Forge Improvements", "group": "Industry", "cost": 180, "hours": 36.0, "requires": "water_mill", "unlocks": "Farm costs 55 money"},
	"brewing": {"name": "Brewing", "group": "Industry", "cost": 140, "hours": 28.0, "requires": "water_mill", "unlocks": "Inn restock adds 7 each"},
	"scales_ledgers": {"name": "Scales and Ledgers", "group": "Trade", "cost": 100, "hours": 24.0, "requires": "", "unlocks": "Market income +2 per visit"},
	"hospitality": {"name": "Hospitality", "group": "Trade", "cost": 80, "hours": 18.0, "requires": "", "unlocks": "Inn income +5 per visit"},
	"bookkeeping": {"name": "Bookkeeping", "group": "Trade", "cost": 60, "hours": 12.0, "requires": "", "unlocks": "Research costs 25% less"},
	"tavern_keeping": {"name": "Tavern Keeping", "group": "Trade", "cost": 100, "hours": 20.0, "requires": "", "unlocks": "Tavern income +5 per visit"},
	"banking": {"name": "Banking", "group": "Trade", "cost": 140, "hours": 28.0, "requires": "bookkeeping", "unlocks": "Export prices +1 per unit"},
	"guilds": {"name": "Guilds", "group": "Social", "cost": 90, "hours": 18.0, "requires": "", "unlocks": "Tavern income +3 per visit"},
	"courts": {"name": "Courts", "group": "Social", "cost": 110, "hours": 22.0, "requires": "", "unlocks": "Court fine +2, crime reduction +2"},
	"schools": {"name": "Schools", "group": "Social", "cost": 160, "hours": 32.0, "requires": "courts", "unlocks": "Research speed +25%"},
}

var researched: Array = []
var current_research: String = ""
var research_hours_left: float = 0.0

var grid: Node
var time_sys: Node
var audio_enabled: bool = true
var audio_player: AudioStreamPlayer
var music_player: AudioStreamPlayer

# Audio pass (T-032): one code-generated tone per named sound effect.
const SFX_TONES := {
	"build": [440.0, 0.09],
	"upgrade": [660.0, 0.14],
	"denied": [160.0, 0.16],
	"income": [880.0, 0.07],
	"restock": [520.0, 0.08],
	"research": [1040.0, 0.18],
}
const MUSIC_VOLUME_DB := -12.0

# Tutorial v2 (Phase 12, T-028): ordered guided objectives.
const TUTORIAL_OBJECTIVES := [
	{"id": "place_inn", "text": "Tutorial: place an inn (I). Passerbys walk to inns and pay coins. Goods and stock keep the inn ready for visits."},
	{"id": "earn_income", "text": "Tutorial: wait for passerbys to visit and earn income. Stock food and ale so each visit pays more coins."},
	{"id": "build_housing", "text": "Tutorial: build housing (H) for new residents. Residents live in housing and work at your businesses."},
	{"id": "employ_residents", "text": "Tutorial: employ residents at your businesses. Staff turns goods into stock and earns income."},
	{"id": "research_tech", "text": "Tutorial: open the tech panel (T) and research a tech. Techs unlock new buildings and upgrades."},
]
var tutorial_step: int = 0
var tutorial_skipped: bool = false
var weather: String = "clear"

func _ready() -> void:
	grid = get_node_or_null("GridMap")
	time_sys = get_node_or_null("TimeSystem")
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)
	audio_player.volume_db = 0.0
	music_player = AudioStreamPlayer.new()
	add_child(music_player)
	music_player.stream = _make_music()
	music_player.volume_db = MUSIC_VOLUME_DB
	if audio_enabled:
		music_player.play()

func _get_grid() -> Node:
	if grid == null:
		grid = get_node_or_null("GridMap")
	return grid

func _get_time() -> Node:
	if time_sys == null:
		time_sys = get_node_or_null("TimeSystem")
	return time_sys

func _get_camera() -> Node:
	return get_node_or_null("Camera3D")

# T-075: view inside the inn (T-062 slice 1). Only the inn has an interior.
func is_micro_view() -> bool:
	return micro_view_active

func get_micro_view_cell() -> Vector2i:
	return micro_view_cell

func get_micro_note() -> String:
	return micro_note

func enter_micro_view(cell: Vector2i) -> bool:
	var g = _get_grid()
	if g == null or not ("buildings" in g):
		return false
	var buildings: Dictionary = g.buildings
	if not buildings.has(cell) or str(buildings[cell]) != "inn":
		micro_note = "Nothing to see inside"
		return false
	micro_note = ""
	build_mode = ""
	micro_view_active = true
	micro_view_cell = cell
	var cam = _get_camera()
	if cam != null and cam.has_method("enter_micro"):
		cam.enter_micro(cell)
	return true

func exit_micro_view() -> void:
	if not micro_view_active:
		return
	micro_view_active = false
	micro_view_cell = Vector2i(-1, -1)
	var cam = _get_camera()
	if cam != null and cam.has_method("exit_micro"):
		cam.exit_micro()

func view_inside_hovered() -> bool:
	if micro_view_active:
		return false
	return enter_micro_view(hover_cell)

func _unhandled_input(event: InputEvent) -> void:
	var g = _get_grid()
	var ts = _get_time()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# T-075: no building placement in the micro view.
		if micro_view_active:
			return
		if g != null and g.has_method("screen_to_cell"):
			var cell: Vector2i = g.screen_to_cell(get_viewport().get_mouse_position())
			if build_mode != "" and g.has_method("place_building"):
				try_place_building(cell, build_mode)
				build_mode = ""
	elif event is InputEventKey and event.pressed and not event.echo:
		if ts != null:
			match event.keycode:
				KEY_P, KEY_SPACE:
					ts.set_paused(not ts.paused)
				KEY_1:
					ts.set_speed(1.0)
				KEY_2:
					ts.set_speed(2.0)
				KEY_4:
					ts.set_speed(4.0)
				KEY_ENTER, KEY_KP_ENTER:
					# T-075: Enter on the hovered building enters the inn micro view.
					if not micro_view_active:
						view_inside_hovered()
				KEY_I:
					if not micro_view_active:
						build_mode = "inn"
				KEY_V:
					if not micro_view_active:
						build_mode = "tavern"
				KEY_M:
					if not micro_view_active:
						build_mode = "market"
				KEY_H:
					if not micro_view_active:
						build_mode = "housing"
				KEY_G:
					if not micro_view_active:
						build_mode = "farm"
				KEY_L:
					if not micro_view_active:
						build_mode = "counting_house"
				KEY_J:
					if not micro_view_active:
						build_mode = "courthouse"
				KEY_U:
					toggle_curfew()
				KEY_O:
					restock_inn()
				KEY_S:
					sell_produce(1)
				KEY_ESCAPE:
					# T-075: Escape returns to the town from the micro view;
					# in the macro view it still cancels build mode.
					if micro_view_active:
						exit_micro_view()
					else:
						build_mode = ""

func get_building_cost(btype: String) -> int:
	match btype:
		"inn":
			return get_inn_cost()
		"tavern":
			return TAVERN_COST
		"market":
			return MARKET_COST
		"counting_house":
			return COUNTING_HOUSE_COST
		"courthouse":
			return COURTHOUSE_COST
		"town_hall":
			return TOWN_HALL_COST
		"brewery":
			return BREWERY_COST
		"housing":
			return get_housing_cost()
		"farm":
			return get_farm_cost()
		_:
			return 0

func try_place_building(cell: Vector2i, btype: String = "inn") -> bool:
	var g = _get_grid()
	if g == null or not g.has_method("place_building"):
		return false
	var cost := get_building_cost(btype)
	if not god_mode and money < cost:
		play_sfx("denied")
		return false
	if not g.place_building(cell, btype):
		play_sfx("denied")
		return false
	if not god_mode:
		money -= cost
		total_expenses += cost
	_building_counts_valid = false
	_sync_worker_assignments()
	play_sfx("build")
	return true

# T-077: reason why a cell cannot be built on (empty string = allowed).
func get_placement_reason(cell: Vector2i, btype: String = "inn") -> String:
	var g = _get_grid()
	if g == null:
		return "no grid"
	if g.placed.has(cell) or g.buildings.has(cell):
		return "cell occupied"
	if g.has_method("get_reach_problem"):
		var rp: String = g.get_reach_problem(cell)
		if rp != "":
			return rp
	var cost := get_building_cost(btype)
	if not god_mode and money < cost:
		return "not enough coins"
	return ""

func toggle_audio() -> void:
	audio_enabled = not audio_enabled
	if audio_player != null:
		audio_player.volume_db = 0.0 if audio_enabled else -80.0
	if music_player != null:
		music_player.volume_db = MUSIC_VOLUME_DB if audio_enabled else -80.0
		if audio_enabled:
			if not music_player.playing:
				music_player.play()
		else:
			music_player.stop()

func play_sfx(sfx_name: String) -> void:
	if not audio_enabled or audio_player == null:
		return
	var tone: Array = SFX_TONES.get(sfx_name, [440.0, 0.08])
	audio_player.stream = _make_beep(float(tone[0]), float(tone[1]))
	audio_player.play()

# Short looping tune: eight sine notes that fade out, generated in code.
func _make_music() -> AudioStreamWAV:
	var sample_rate := 22050
	var notes := [220.0, 277.18, 329.63, 277.18, 246.94, 293.66, 349.23, 293.66]
	var note_dur := 0.4
	var note_len := int(sample_rate * note_dur)
	var samples := note_len * notes.size()
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var n: int = i / note_len
		var f: float = float(notes[n % notes.size()])
		var t: float = float(i - n * note_len) / float(sample_rate)
		var env: float = 1.0 - min(t / note_dur, 1.0)
		var v := int(sin(t * f * TAU) * 6000.0 * env)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = samples
	return stream

func _make_beep(freq: float = 440.0, duration: float = 0.08) -> AudioStreamWAV:
	var sample_rate := 22050
	var samples := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(sample_rate)
		var v := int(sin(t * freq * TAU) * 12000.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	return stream

func get_building_count(btype: String) -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n := 0
	for b in buildings.values():
		if str(b) == btype:
			n += 1
	return n

func get_income_per_visit() -> int:
	if is_researched("hospitality"):
		return 15
	return 10

# Inn upgrade (T-029). The upgrade needs at least one inn in the town.
func get_inn_level() -> int:
	return inn_level

func get_inn_rooms() -> int:
	return inn_rooms

func get_inn_occupied() -> int:
	return inn_occupied

func get_inn_appeal() -> float:
	var appeal: float = 1.0
	appeal += float(inn_rooms - 2) * 0.1
	appeal += float(inn_level - 1) * INN_LEVEL_APPEAL
	if is_researched("hospitality"):
		appeal += 0.5
	return appeal

# T-076: hooks called by GridMap when a building is placed or removed.
func on_building_placed(cell: Vector2i, btype: String) -> void:
	# T-076: per-inn state is created lazily on first per-building action.
	pass

func on_building_removed(cell: Vector2i) -> void:
	inn_states.erase(cell)

# T-076: per-building inn state helpers.
func _ensure_inn_state(cell: Vector2i) -> Dictionary:
	if not inn_states.has(cell):
		inn_states[cell] = {"level": inn_level, "rooms": inn_rooms, "occupied": inn_occupied}
	return inn_states[cell]

func get_inn_level_for(cell: Vector2i) -> int:
	if inn_states.has(cell):
		return int(inn_states[cell].get("level", inn_level))
	return inn_level

func get_inn_rooms_for(cell: Vector2i) -> int:
	if inn_states.has(cell):
		return int(inn_states[cell].get("rooms", inn_rooms))
	return inn_rooms

func get_inn_occupied_for(cell: Vector2i) -> int:
	if inn_states.has(cell):
		return int(inn_states[cell].get("occupied", inn_occupied))
	return inn_occupied

func get_inn_appeal_for(cell: Vector2i) -> float:
	var lvl: int = get_inn_level_for(cell)
	var rooms: int = get_inn_rooms_for(cell)
	var appeal: float = 1.0
	appeal += float(rooms - 2) * 0.1
	appeal += float(lvl - 1) * INN_LEVEL_APPEAL
	if is_researched("hospitality"):
		appeal += 0.5
	return appeal

func upgrade_inn_for(cell: Vector2i) -> bool:
	if get_building_count("inn") == 0:
		return false
	if not inn_states.has(cell):
		inn_states[cell] = {"level": inn_level, "rooms": inn_rooms, "occupied": inn_occupied}
	var st: Dictionary = inn_states[cell]
	var lvl: int = int(st.get("level", 1))
	if lvl >= INN_MAX_LEVEL:
		return false
	var cost: int = int(INN_UPGRADE_COSTS.get(lvl + 1, 0))
	if not god_mode:
		if money < cost:
			return false
		money -= cost
		total_expenses += cost
	st["level"] = lvl + 1
	st["rooms"] = max(int(st.get("rooms", 2)), (lvl + 1) + 1)
	inn_states[cell] = st
	play_sfx("upgrade")
	return true

func add_inn_room_for(cell: Vector2i) -> bool:
	if get_building_count("inn") == 0:
		return false
	if not inn_states.has(cell):
		inn_states[cell] = {"level": inn_level, "rooms": inn_rooms, "occupied": inn_occupied}
	var st: Dictionary = inn_states[cell]
	var rooms: int = int(st.get("rooms", 2))
	if rooms >= INN_MAX_ROOMS:
		return false
	var cost: int = INN_ROOM_COST
	if not god_mode:
		if money < cost:
			return false
		money -= cost
		total_expenses += cost
	st["rooms"] = rooms + 1
	inn_states[cell] = st
	play_sfx("upgrade")
	return true

func get_room_cost() -> int:
	return INN_ROOM_COST

func add_inn_room() -> bool:
	if get_building_count("inn") == 0:
		return false
	if inn_rooms >= INN_MAX_ROOMS:
		return false
	var cost: int = INN_ROOM_COST
	if not god_mode:
		if money < cost:
			return false
		money -= cost
		total_expenses += cost
	inn_rooms += 1
	play_sfx("upgrade")
	return true

func get_inn_upgrade_cost() -> int:
	return int(INN_UPGRADE_COSTS.get(inn_level + 1, 0))

func upgrade_inn() -> bool:
	if get_building_count("inn") == 0:
		return false
	if inn_level >= INN_MAX_LEVEL:
		return false
	var cost: int = get_inn_upgrade_cost()
	if not god_mode:
		if money < cost:
			return false
		money -= cost
		total_expenses += cost
	inn_level += 1
	# Keep room count in step with the level, but never reduce rooms added by the player.
	inn_rooms = max(inn_rooms, inn_level + 1)
	play_sfx("upgrade")
	return true

func get_inn_cost() -> int:
	if is_researched("frugal_construction"):
		return 35
	return 50

func get_housing_cost() -> int:
	if is_researched("stone_walls"):
		return 60
	return HOUSING_COST

func get_farm_cost() -> int:
	if is_researched("forge_improvements"):
		return 55
	return FARM_COST

func get_weather() -> String:
	return weather

func set_weather(w: String) -> void:
	if w == "clear" or w == "rain":
		weather = w

func get_spawn_interval() -> float:
	var base: float = 5.0
	if is_researched("road_improvements"):
		base = 3.0
	# T-061: day/night factor.
	var hour: float = 8.0
	if time_sys != null:
		hour = float(time_sys.hour)
	if hour < 6.0 or hour >= 18.0:
		base = base * 2.0
	# T-061: weather factor.
	if weather == "rain":
		base = base * 2.0
	if market_day_active:
		base = base * 0.5
		if base < 1.0:
			base = 1.0
	if get_building_count("inn") > 0:
		var appeal: float = get_inn_appeal()
		if appeal > 0.0:
			base = base / appeal
			if base < 1.0:
				base = 1.0
	return base

func get_tavern_income() -> int:
	var base: int = TAVERN_INCOME
	if is_researched("tavern_keeping"):
		base += 5
	if is_researched("guilds"):
		base += 3
	return base

func get_market_income() -> int:
	var income: int = MARKET_INCOME
	if is_researched("scales_ledgers"):
		income += 2
	return income

# External economy (T-019).
func get_outside_buy_price_ale() -> int:
	return OUTSIDE_BUY_PRICE_ALE

func get_outside_buy_price_food() -> int:
	return OUTSIDE_BUY_PRICE_FOOD

func get_outside_sell_price_ale() -> int:
	return OUTSIDE_SELL_PRICE_ALE + (1 if is_researched("banking") else 0)

func get_outside_sell_price_food() -> int:
	return OUTSIDE_SELL_PRICE_FOOD + (1 if is_researched("banking") else 0)

func is_caravan_present() -> bool:
	return caravan_present

func on_caravan_arrived() -> void:
	caravan_present = true
	caravan_visit_timer = CARAVAN_VISIT_DURATION

func is_market_day() -> bool:
	return market_day_active

func get_market_count() -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n: int = 0
	for cell in buildings:
		if str(buildings[cell]) == "market":
			n += 1
	return n

func _refresh_building_counts() -> void:
	cached_counting_houses = 0
	cached_courthouses = 0
	var buildings: Dictionary = _get_buildings_ref()
	for cell in buildings:
		var bt: String = str(buildings[cell])
		if bt == "counting_house":
			cached_counting_houses += 1
		elif bt == "courthouse":
			cached_courthouses += 1

func get_courthouse_count() -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n: int = 0
	for cell in buildings:
		if str(buildings[cell]) == "courthouse":
			n += 1
	return n

func has_town_hall() -> bool:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return false
	var buildings: Dictionary = g.get_buildings()
	for cell in buildings:
		if str(buildings[cell]) == "town_hall":
			return true
	return false

func apply_for_residency() -> bool:
	# Residency v2 (T-038): a passerby applies at the town hall. Admits one
	# resident when a town hall exists and housing capacity is available.
	if not has_town_hall():
		return false
	if population >= get_resident_capacity():
		return false
	population += 1
	money += RESIDENCY_FEE
	total_income += RESIDENCY_FEE
	add_resident("applicant")
	return true

func get_crime() -> float:
	return crime

func is_curfew_active() -> bool:
	return curfew_active

func toggle_pause() -> void:
	var ts = _get_time()
	if ts != null and ts.has_method("set_paused"):
		ts.set_paused(not ts.paused)

func set_game_speed(s: float) -> void:
	var ts = _get_time()
	if ts != null and ts.has_method("set_speed"):
		ts.set_speed(s)

func toggle_curfew() -> bool:
	if get_courthouse_count() <= 0:
		return false
	curfew_active = not curfew_active
	return true

func get_court_fine() -> int:
	if is_researched("courts"):
		return COURT_FINE + 2
	return COURT_FINE

func get_court_crime_reduction() -> float:
	if is_researched("courts"):
		return COURT_CRIME_REDUCTION + 2.0
	return COURT_CRIME_REDUCTION

func get_research_speed_multiplier() -> float:
	if is_researched("schools"):
		return 1.25
	return 1.0

# Developer tools (Phase 12, T-020).
func toggle_debug() -> void:
	debug_mode = not debug_mode

func is_debug_mode() -> bool:
	return debug_mode

func toggle_god() -> void:
	god_mode = not god_mode

func is_god_mode() -> bool:
	return god_mode

func grant_money(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	total_income += amount

func get_passerby_count() -> int:
	var ps = get_node_or_null("Passerbys")
	if ps == null:
		return 0
	return ps.get_child_count()

# T-084: passerbys are transient. On load they are cleared (reset to the road
# edge) instead of being saved and restored. Residents are saved and restored.
func clear_passerbys() -> void:
	var ps = get_node_or_null("Passerbys")
	if ps == null:
		return
	for c in ps.get_children():
		ps.remove_child(c)
		c.queue_free()
	# Reset the spawner so the next passerby starts fresh.
	if ps is Node and "_timer" in ps:
		ps._timer = 0.0
	if ps is Node and "_wish_index" in ps:
		ps._wish_index = 0

func get_debug_overlay_text() -> String:
	var g = _get_grid()
	var building_count: int = 0
	if g != null and g.has_method("get_buildings"):
		building_count = g.get_buildings().size()
	var grid_cells: int = 0
	if g != null and g.has_method("get_placed"):
		grid_cells = g.get_placed().size()
	var research: String = current_research if current_research != "" else "none"
	return "Debug: grid=%d buildings=%d passerbys=%d pop=%d money=%d research=%s caravan=%s" % [grid_cells, building_count, get_passerby_count(), population, money, research, "yes" if caravan_present else "no"]

func import_ale(n: int = 1) -> bool:
	if n <= 0 or not caravan_present:
		return false
	var cost: int = n * OUTSIDE_BUY_PRICE_ALE
	if money < cost:
		return false
	money -= cost
	total_expenses += cost
	market_ale_stock += n
	return true

func import_food(n: int = 1) -> bool:
	if n <= 0 or not caravan_present:
		return false
	var cost: int = n * OUTSIDE_BUY_PRICE_FOOD
	if money < cost:
		return false
	money -= cost
	total_expenses += cost
	market_food_stock += n
	return true

func export_ale(n: int = 1) -> bool:
	if n <= 0 or not caravan_present:
		return false
	if market_ale_stock < n:
		return false
	market_ale_stock -= n
	var gain: int = n * get_outside_sell_price_ale()
	money += gain
	total_income += gain
	return true

func export_food(n: int = 1) -> bool:
	if n <= 0 or not caravan_present:
		return false
	if market_food_stock < n:
		return false
	market_food_stock -= n
	var gain: int = n * get_outside_sell_price_food()
	money += gain
	total_income += gain
	return true

func get_farm_count() -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n: int = 0
	for cell in buildings:
		if str(buildings[cell]) == "farm":
			n += 1
	return n

func get_farm_stock_total() -> int:
	return get_good_stock("grain")

# Per-building stock helpers (T-065).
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
	if not GOODS.has(good) or amount <= 0:
		return 0
	var s: Dictionary = _ensure_building_stock(cell)
	var cur: int = int(s.get(good, 0))
	var moved: int = min(amount, GOOD_STOCK_CAP - cur)
	if moved <= 0:
		return 0
	s[good] = cur + moved
	return moved

func take_building_stock(cell: Vector2i, good: String, amount: int) -> int:
	if not GOODS.has(good) or amount <= 0:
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

# Per-building stock aggregate (T-065): sum of all building stocks.
func get_good_stock(good: String) -> int:
	if not GOODS.has(good):
		return 0
	return get_total_stock(good)

func add_good(good: String, amount: int) -> int:
	# Adds to the first building with room.
	if not GOODS.has(good) or amount <= 0:
		return 0
	# Ensure every placed building has a stock entry, then pick the first with room.
	var g = _get_grid()
	if g != null and g.has_method("get_buildings_array"):
		for b in g.get_buildings_array():
			if b is Dictionary:
				_ensure_building_stock(Vector2i(int(b.get("x", 0)), int(b.get("y", 0))))
	var target: Vector2i = Vector2i(-1, -1)
	for cell in building_stock:
		if get_building_stock(cell, good) < GOOD_STOCK_CAP:
			target = cell
			break
	if target == Vector2i(-1, -1):
		return 0
	var cur: int = get_building_stock(target, good)
	var moved: int = min(amount, GOOD_STOCK_CAP - cur)
	if moved <= 0:
		return 0
	add_building_stock(target, good, moved)
	return moved

func take_good(good: String, amount: int) -> int:
	# Drains from buildings in order.
	if not GOODS.has(good) or amount <= 0:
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

func get_business_def(btype: String) -> Dictionary:
	if not BUSINESS_DEFS.has(btype):
		return {}
	return BUSINESS_DEFS[btype]

func _business_interval(def: Dictionary) -> float:
	if bool(def.get("tech_boosted", false)):
		return get_farm_interval()
	return float(def.get("interval", 0.0))

func _business_outputs(def: Dictionary) -> Dictionary:
	if bool(def.get("tech_boosted", false)):
		return {"grain": get_farm_amount()}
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
		for good in GOODS:
			building_stock[cell][good] = clampi(int(stocks.get(good, 0)), 0, GOOD_STOCK_CAP)

# Generic business tick (T-030): each building reads its definition.
# Performance pass (T-033): read the grid building dictionary without copying it.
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

func _process_businesses(delta: float) -> void:
	var buildings: Dictionary = _get_buildings_ref()
	if buildings.is_empty():
		business_timers.clear()
		return
	# Performance pass (T-033): update timers in place; drop timers for removed buildings.
	if business_timers.size() > 0:
		for cell in business_timers.keys():
			if not buildings.has(cell):
				business_timers.erase(cell)
	# Keep building_stock entries even for removed buildings (tests and safety).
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
	var inputs: Dictionary = def.get("inputs", {})
	var outputs: Dictionary = _business_outputs(def)
	# Output cap check first: if full, do not pull inputs.
	for good in outputs:
		if get_building_stock(cell, good) + int(outputs[good]) > GOOD_STOCK_CAP:
			return false
	# Pull inputs from the nearest source before checking availability.
	for good in inputs:
		var need: int = GOOD_STOCK_CAP - get_building_stock(cell, good)
		if need > 0:
			pull_stock(cell, good, need)
	for good in inputs:
		if get_building_stock(cell, good) < int(inputs[good]):
			return false
	var upkeep: int = int(def.get("upkeep", 0))
	if upkeep > 0:
		if money < upkeep:
			return false
		money -= upkeep
		total_expenses += upkeep
	for good in inputs:
		take_building_stock(cell, good, int(inputs[good]))
	for good in outputs:
		add_building_stock(cell, good, int(outputs[good]))
	return true

func get_farm_amount() -> int:
	var amount: int = 5
	if is_researched("heavy_plow"):
		amount += 2
	if is_researched("three_field"):
		amount += 3
	if is_researched("water_mill"):
		amount += 2
	if is_researched("crop_rotation"):
		amount += 4
	if is_researched("windmill"):
		amount += 3
	return amount

func get_farm_interval() -> float:
	if is_researched("horse_collar"):
		return 45.0
	return FARM_INTERVAL

func get_residents_per_house() -> int:
	if is_researched("stone_buildings"):
		return 6
	return 4

func get_housing_count() -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n: int = 0
	for cell in buildings:
		if str(buildings[cell]) == "housing":
			n += 1
	return n

func get_business_count() -> int:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return 0
	var buildings: Dictionary = g.get_buildings()
	var n: int = 0
	for cell in buildings:
		var b: String = str(buildings[cell])
		if b == "inn" or b == "tavern" or b == "market" or b == "farm" or b == "counting_house" or b == "courthouse" or b == "brewery":
			n += 1
	return n

func get_resident_count() -> int:
	return population

func get_resident_capacity() -> int:
	return get_housing_count() * get_residents_per_house()

func add_resident(origin: String = "passerby", age: String = "adult") -> int:
	var rid: int = next_resident_id
	next_resident_id += 1
	residents.append({"id": rid, "origin": origin, "age": age, "housing_cell": Vector2i(-1, -1), "employed_building": ""})
	return rid

func get_resident_record_count() -> int:
	return residents.size()

func get_resident_by_id(rid: int) -> Dictionary:
	for r in residents:
		if int(r.get("id", -1)) == rid:
			return r.duplicate()
	return {}

func assign_resident_housing(rid: int, cell: Vector2i) -> bool:
	for r in residents:
		if int(r.get("id", -1)) == rid:
			r["housing_cell"] = cell
			return true
	return false

func assign_resident_job(rid: int, building: String) -> bool:
	for r in residents:
		if int(r.get("id", -1)) == rid:
			r["employed_building"] = building
			return true
	return false

func get_resident_needs() -> Dictionary:
	return {"food": resident_needs_food, "drink": resident_needs_drink}

# Population depth v2 (T-039): demographics. Counts residents by age group.
func get_demographics() -> Dictionary:
	var children: int = 0
	var adults: int = 0
	var elders: int = 0
	for r in residents:
		match str(r.get("age", "adult")):
			"child":
				children += 1
			"elder":
				elders += 1
			_:
				adults += 1
	return {"children": children, "adults": adults, "elders": elders}

# Resident entities (T-037). Moving entities; aggregate economy stays unchanged.
func get_resident_entity_count() -> int:
	var alive: int = 0
	for e in resident_entities:
		if is_instance_valid(e):
			alive += 1
	return alive

func spawn_resident_entity(pos: Vector2 = Vector2(64.0, 64.0), dir_index: int = 2) -> Node:
	var container: Node = get_node_or_null("Residents")
	if container == null:
		container = self
	var r = load("res://scripts/resident.gd").new()
	r.position = Vector3(pos.x, 0.0, pos.y)
	r.time_sys = get_node_or_null("TimeSystem")
	var g = _get_grid()
	r.grid = g
	r.set_direction_8(dir_index)
	container.add_child(r)
	resident_entities.append(r)
	return r

func clear_resident_entities() -> void:
	for e in resident_entities:
		if is_instance_valid(e):
			e.queue_free()
	resident_entities.clear()

func _resident_entities_save() -> Array:
	var out: Array = []
	for e in resident_entities:
		if is_instance_valid(e):
			out.append({"x": int(e.position.x), "z": int(e.position.z)})
	return out

# Values system (T-036, hexagonal).
func get_values() -> Dictionary:
	return {
		"military": value_military,
		"wealth": value_wealth,
		"science": value_science,
		"culture": value_culture,
		"nature": value_nature,
		"faith": value_faith,
	}

func get_value(name: String) -> float:
	match name:
		"military":
			return value_military
		"wealth":
			return value_wealth
		"science":
			return value_science
		"culture":
			return value_culture
		"nature":
			return value_nature
		"faith":
			return value_faith
		_:
			return 0.0

func set_value(name: String, amount: float) -> void:
	var v: float = clamp(amount, 0.0, 100.0)
	match name:
		"military":
			value_military = v
		"wealth":
			value_wealth = v
		"science":
			value_science = v
		"culture":
			value_culture = v
		"nature":
			value_nature = v
		"faith":
			value_faith = v

func get_value_complements(name: String) -> Array:
	if VALUE_COMPLEMENTS.has(name):
		return (VALUE_COMPLEMENTS[name] as Array).duplicate()
	return []

func get_value_opposite(name: String) -> String:
	return str(VALUE_OPPOSITES.get(name, ""))

func get_value_harmony() -> float:
	# Base contribution from each score (scaled down).
	var harmony: float = 0.0
	for n in VALUE_NAMES:
		harmony += get_value(n) * 0.1
	# Complement boost: both members of a pair at or above 50.
	var complement_boost: float = 0.0
	for n in VALUE_NAMES:
		for c in get_value_complements(n):
			if get_value(n) >= 50.0 and get_value(c) >= 50.0:
				complement_boost += 5.0
	complement_boost = complement_boost / 2.0
	harmony += complement_boost
	# Opposite penalty: threshold-gated inverse when the gap exceeds 30.
	var opposite_penalty: float = 0.0
	for pair in VALUE_OPPOSITE_PAIRS:
		var a: String = str(pair[0])
		var b: String = str(pair[1])
		var gap: float = absf(get_value(a) - get_value(b))
		if gap > 30.0:
			opposite_penalty += (gap - 30.0) * 0.5
	harmony -= opposite_penalty
	return harmony

func get_value_happiness_bonus() -> float:
	return clamp(get_value_harmony() * 0.05, -5.0, 5.0)

func _business_cells_sorted() -> Array:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return []
	var buildings: Dictionary = g.get_buildings()
	var cells: Array = []
	for cell in buildings:
		var b: String = str(buildings[cell])
		if b == "inn" or b == "tavern" or b == "market" or b == "farm" or b == "counting_house" or b == "courthouse" or b == "brewery":
			cells.append(cell)
	cells.sort()
	return cells

func _sync_worker_assignments() -> void:
	var cells: Array = _business_cells_sorted()
	var new_assign: Dictionary = {}
	for cell in cells:
		new_assign[cell] = 0
	var total_slots: int = cells.size() * get_residents_per_house()
	var residents: int = get_resident_count()
	var to_assign: int = min(residents, total_slots)
	for cell in cells:
		if to_assign <= 0:
			break
		var give: int = min(get_residents_per_house(), to_assign)
		new_assign[cell] = give
		to_assign -= give
	worker_assignments = new_assign

func get_assigned_workers(cell: Vector2i) -> int:
	_sync_worker_assignments()
	return int(worker_assignments.get(cell, 0))

func get_total_assigned() -> int:
	_sync_worker_assignments()
	var total: int = 0
	for v in worker_assignments.values():
		total += int(v)
	return total

func get_employed_count() -> int:
	return get_total_assigned()

func get_unemployed_count() -> int:
	return get_resident_count() - get_employed_count()

func _run_consumption() -> void:
	var residents: int = get_resident_count()
	if residents <= 0:
		resident_needs_food = 0
		resident_needs_drink = 0
		return
	var demand: int = max(1, residents / 4)
	resident_needs_drink = demand
	resident_needs_food = demand
	# Ale and food come from building stock; grain counts as food for residents.
	var total_ale: int = get_good_stock("ale")
	var total_food: int = get_good_stock("food") + get_good_stock("grain")
	var had_stock: bool = total_ale >= demand and total_food >= demand
	if had_stock:
		# Drain from virtual then building stocks.
		take_good("ale", demand)
		var rem_food: int = demand
		var tf: int = take_good("food", rem_food)
		rem_food -= tf
		if rem_food > 0:
			take_good("grain", rem_food)
		happiness = min(happiness + 0.5, 100.0)
	else:
		happiness = max(happiness - 1.0, 0.0)
	var employed: int = get_employed_count()
	money += employed * RENT_PER_RESIDENT
	total_income += employed * RENT_PER_RESIDENT
	var unemployed: int = get_unemployed_count()
	if unemployed > 0:
		happiness = max(happiness - 0.5, 0.0)
		crime = min(crime + 1.0, 100.0)

func on_market_visited(cell: Vector2i = Vector2i(-1, -1)) -> void:
	money += MARKET_INCOME
	total_income += MARKET_INCOME
	_show_income_at(cell, MARKET_INCOME)

func buy_ale(n: int = 1) -> bool:
	var cost: int = n * MARKET_BUY_PRICE_ALE
	if money < cost or market_ale_stock < n:
		return false
	if add_good("ale", n) < n:
		return false
	money -= cost
	total_expenses += cost
	market_ale_stock -= n
	return true

func buy_food(n: int = 1) -> bool:
	var cost: int = n * MARKET_BUY_PRICE_FOOD
	if money < cost or market_food_stock < n:
		return false
	if add_good("food", n) < n:
		return false
	money -= cost
	total_expenses += cost
	market_food_stock -= n
	return true

func sell_ale(n: int = 1) -> bool:
	if n <= 0 or take_good("ale", n) < n:
		return false
	market_ale_stock += n
	money += n * MARKET_SELL_PRICE_ALE
	total_income += n * MARKET_SELL_PRICE_ALE
	return true

func sell_food(n: int = 1) -> bool:
	if n <= 0 or take_good("food", n) < n:
		return false
	market_food_stock += n
	money += n * MARKET_SELL_PRICE_FOOD
	total_income += n * MARKET_SELL_PRICE_FOOD
	return true

func sell_produce(n: int = 1) -> bool:
	if n <= 0 or take_good("grain", n) < n:
		return false
	market_food_stock += n
	money += n * MARKET_SELL_PRICE_FOOD
	total_income += n * MARKET_SELL_PRICE_FOOD
	play_sfx("restock")
	return true

func on_tavern_visited(cell: Vector2i = Vector2i(-1, -1)) -> void:
	var gain: int = get_tavern_income()
	# Farm stock (grain) for the tavern bonus: pull and consume from buildings.
	if get_total_stock("grain") > 0:
		pull_stock(cell, "grain", 1)
		take_building_stock(cell, "grain", 1)
		gain += TAVERN_FARM_BONUS
	pull_stock(cell, "ale", 1)
	pull_stock(cell, "food", 1)
	var had_both: bool = get_building_stock(cell, "ale") > 0 and get_building_stock(cell, "food") > 0
	var had_one: bool = (get_building_stock(cell, "ale") > 0) != (get_building_stock(cell, "food") > 0)
	var had_none: bool = get_building_stock(cell, "ale") <= 0 and get_building_stock(cell, "food") <= 0
	if had_both:
		take_building_stock(cell, "ale", 1)
		take_building_stock(cell, "food", 1)
		gain += TAVERN_STOCK_BONUS
	elif had_one:
		if get_building_stock(cell, "ale") > 0:
			take_building_stock(cell, "ale", 1)
		else:
			take_building_stock(cell, "food", 1)
		gain += 4
	if had_both:
		happiness = min(happiness + 1.0, 100.0)
	elif had_none:
		happiness = max(happiness - 1.0, 0.0)
	money += gain
	total_income += gain
	_show_income_at(cell, gain)

func on_passerby_visited(cell: Vector2i = Vector2i(-1, -1)) -> void:
	var gain: int = get_income_per_visit()
	# The inn level bonus applies only to a served visit (ale or food).
	var level_bonus: int = (inn_level - 1) * INN_LEVEL_INCOME
	# Pull from nearest source if the inn is empty.
	pull_stock(cell, "ale", 1)
	pull_stock(cell, "food", 1)
	var had_both: bool = get_building_stock(cell, "ale") > 0 and get_building_stock(cell, "food") > 0
	var had_one: bool = (get_building_stock(cell, "ale") > 0) != (get_building_stock(cell, "food") > 0)
	var had_none: bool = get_building_stock(cell, "ale") <= 0 and get_building_stock(cell, "food") <= 0
	if had_both:
		take_building_stock(cell, "ale", 1)
		take_building_stock(cell, "food", 1)
		gain += SERVED_BONUS
		gain += level_bonus
	elif had_one:
		if get_building_stock(cell, "ale") > 0:
			take_building_stock(cell, "ale", 1)
		else:
			take_building_stock(cell, "food", 1)
		gain += 2
		gain += level_bonus
	if had_both:
		happiness = min(happiness + 1.0 + (inn_level - 1) * INN_LEVEL_APPEAL, 100.0)
	elif had_none:
		happiness = max(happiness - 1.0, 0.0)
	var visit_total: int = gain
	# Lodging (T-044): a fully served guest stays one night if a room is free.
	if had_both and inn_occupied < inn_rooms:
		inn_occupied += 1
		money += INN_LODGING_PRICE
		total_income += INN_LODGING_PRICE
		visit_total += INN_LODGING_PRICE
		happiness = min(happiness + 0.25, 100.0)
	money += gain
	total_income += gain
	play_sfx("income")
	# Residency: a passerby may settle if housing capacity is available (legal process: fee + housing).
	if population < get_resident_capacity():
		population += 1
		money += RESIDENCY_FEE
		total_income += RESIDENCY_FEE
		visit_total += RESIDENCY_FEE
		add_resident("passerby")
	_show_income_at(cell, visit_total)

func _show_income_at(cell: Vector2i, amount: int) -> void:
	if cell.x < 0 or cell.y < 0 or amount <= 0:
		return
	var ui = get_node_or_null("UI")
	if ui != null and ui.has_method("show_income_at"):
		ui.show_income_at(cell, amount)

func restock_inn(cell: Vector2i = Vector2i(-1, -1)) -> bool:
	# Determine target inns.
	var targets: Array = []
	var g = _get_grid()
	if cell != Vector2i(-1, -1):
		# Restock a single inn at the given cell.
		if g != null and g.has_method("get_buildings"):
			var buildings: Dictionary = g.get_buildings()
			if buildings.has(cell) and str(buildings[cell]) == "inn":
				targets.append(cell)
		if targets.is_empty():
			play_sfx("denied")
			return false
	else:
		# Town-wide: restock every inn.
		if g != null and g.has_method("get_buildings_array"):
			for b in g.get_buildings_array():
				if b is Dictionary and str(b.get("type", "")) == "inn":
					targets.append(Vector2i(int(b.get("x", 0)), int(b.get("y", 0))))
		if targets.is_empty():
			play_sfx("denied")
			return false
	# Filter to inns that can take at least one unit of ale or food.
	var restockable: Array = []
	for t in targets:
		_ensure_building_stock(t)
		var ale_room: int = GOOD_STOCK_CAP - get_building_stock(t, "ale")
		var food_room: int = GOOD_STOCK_CAP - get_building_stock(t, "food")
		if ale_room > 0 or food_room > 0:
			restockable.append(t)
	if restockable.is_empty():
		play_sfx("denied")
		return false
	# Check money.
	var total_cost: int = RESTOCK_COST * restockable.size()
	if money < total_cost:
		play_sfx("denied")
		return false
	# Charge and add stock.
	money -= total_cost
	total_expenses += total_cost
	var amount: int = get_restock_amount()
	for t in restockable:
		add_building_stock(t, "ale", amount)
		add_building_stock(t, "food", amount)
	play_sfx("restock")
	return true

func get_restock_amount() -> int:
	if is_researched("brewing"):
		return 7
	return RESTOCK_AMOUNT

func get_budget() -> Dictionary:
	return {"income": total_income, "expenses": total_expenses, "net": total_income - total_expenses}

func get_techs() -> Dictionary:
	return TECHS

func is_researched(tech_id: String) -> bool:
	return researched.has(tech_id)

func _is_tutorial_objective_done(step: int) -> bool:
	match step:
		0:
			return get_building_count("inn") > 0
		1:
			return total_income > 0
		2:
			return get_housing_count() > 0
		3:
			return get_employed_count() > 0
		4:
			return researched.size() > 0
	return false

func check_tutorial_progress() -> int:
	while tutorial_step < TUTORIAL_OBJECTIVES.size() and _is_tutorial_objective_done(tutorial_step):
		tutorial_step += 1
	return tutorial_step

func is_tutorial_complete() -> bool:
	return check_tutorial_progress() >= TUTORIAL_OBJECTIVES.size()

func skip_tutorial() -> void:
	tutorial_step = TUTORIAL_OBJECTIVES.size()
	tutorial_skipped = true

func get_tutorial_text() -> String:
	var step: int = check_tutorial_progress()
	if step >= TUTORIAL_OBJECTIVES.size():
		return "Tutorial complete: your town is running. Keep growing!"
	return str(TUTORIAL_OBJECTIVES[step].get("text", ""))

# T-082: short next-step hint for the goal panel.
func get_next_step() -> String:
	var g = _get_grid()
	if g == null:
		return ""
	# No inn yet.
	if not ("buildings" in g) or g.buildings.size() == 0:
		return "Build an inn (I) to attract passerbys."
	var has_inn: bool = false
	var has_housing: bool = false
	for cell in g.buildings:
		var bt: String = str(g.buildings[cell])
		if bt == "inn":
			has_inn = true
		if bt == "housing":
			has_housing = true
	if not has_inn:
		return "Build an inn (I) to attract passerbys."
	if not has_housing:
		return "Build housing (H) for residents."
	if money < 100:
		return "Sell produce (S) to earn coins."
	if not is_researched("basic_tools") and TECHS.has("basic_tools"):
		return "Research a tech (T)."
	return "Expand the town and climb the tech tree."

func start_research(tech_id: String) -> bool:
	if not TECHS.has(tech_id) or researched.has(tech_id) or current_research != "":
		return false
	var tech: Dictionary = TECHS[tech_id]
	var req: String = tech.get("requires", "")
	if req != "" and not researched.has(req):
		return false
	var base_cost: int = int(tech.get("cost", 0))
	var cost: int = base_cost
	if is_researched("bookkeeping"):
		cost = int(round(base_cost * 0.75))
	if money < cost:
		return false
	money -= cost
	total_expenses += cost
	current_research = tech_id
	research_hours_left = float(tech.get("hours", 0.0))
	return true

func _process(delta: float) -> void:
	# T-075: track the cell under the mouse for Enter and View inside.
	var g_hover = _get_grid()
	if g_hover != null and g_hover.has_method("screen_to_cell"):
		hover_cell = g_hover.screen_to_cell(get_viewport().get_mouse_position())
	# Caravan supply runs with game time; paused or no TimeSystem = no supply.
	var ts = _get_time()
	if ts != null and not ts.paused:
		# Inn rework v2 (T-044): guests leave after one night.
		if ts.day != inn_last_reset_day:
			inn_occupied = 0
			inn_last_reset_day = ts.day
		caravan_timer += delta * ts.speed
		if caravan_timer >= CARAVAN_INTERVAL:
			caravan_timer -= CARAVAN_INTERVAL
			market_ale_stock += CARAVAN_AMOUNT
			market_food_stock += CARAVAN_AMOUNT
		# Caravan visits (trade routes, T-019).
		caravan_arrival_timer += delta * ts.speed
		if caravan_arrival_timer >= CARAVAN_VISIT_INTERVAL:
			caravan_arrival_timer -= CARAVAN_VISIT_INTERVAL
			on_caravan_arrived()
		if caravan_present:
			caravan_visit_timer -= delta * ts.speed
			if caravan_visit_timer <= 0.0:
				caravan_visit_timer = 0.0
				caravan_present = false
		# Market days (T-019): every MARKET_DAY_INTERVAL in-game days.
		var current_day: int = ts.day
		if current_day % MARKET_DAY_INTERVAL == 0 and current_day != last_market_day:
			last_market_day = current_day
			market_day_active = true
			money += MARKET_DAY_STALL_FEE
			total_income += MARKET_DAY_STALL_FEE
		elif current_day % MARKET_DAY_INTERVAL != 0:
			market_day_active = false
		consumption_timer += delta * ts.speed
		if consumption_timer >= CONSUMPTION_INTERVAL:
			consumption_timer -= CONSUMPTION_INTERVAL
			_run_consumption()
		# Generic business production (T-030): the farm, the brewery and future businesses.
		_process_businesses(delta * ts.speed)
		# Performance pass (T-033): refresh cached building counts at most every 0.5 s.
		_building_count_timer += delta * ts.speed
		if not _building_counts_valid or _building_count_timer >= BUILDING_COUNT_REFRESH:
			_building_count_timer = 0.0
			_building_counts_valid = true
			_refresh_building_counts()
		# Tax collection from counting houses (independent timer).
		var _ch_count: int = cached_counting_houses
		if _ch_count > 0:
			tax_timer += delta * ts.speed
			if tax_timer >= TAX_INTERVAL:
				tax_timer -= TAX_INTERVAL
				money += COUNTING_HOUSE_INCOME * _ch_count
				total_income += COUNTING_HOUSE_INCOME * _ch_count
		# Courthouse sessions: fines and crime reduction (T-025).
		var _court_count: int = cached_courthouses
		if _court_count > 0:
			court_timer += delta * ts.speed
			if court_timer >= COURT_INTERVAL:
				court_timer -= COURT_INTERVAL
				var _fine: int = get_court_fine() * _court_count
				money += _fine
				total_income += _fine
				var _reduction: float = get_court_crime_reduction() * _court_count
				if curfew_active:
					_reduction += COURT_CURFEW_CRIME_REDUCTION * _court_count
					happiness = max(happiness - CURFEW_HAPPINESS_COST, 0.0)
				crime = max(crime - _reduction, 0.0)
	# Autosave timer (runs with game time).
	if ts != null and not ts.paused:
		autosave_timer += delta * ts.speed
		if autosave_timer >= AUTOSAVE_INTERVAL:
			autosave_timer -= AUTOSAVE_INTERVAL
			save_game(current_slot)
	# Research advances only with running game time; paused or no TimeSystem = no progress.
	if current_research == "" or ts == null or ts.paused:
		return
	research_hours_left -= delta * ts.speed * get_research_speed_multiplier() / 60.0
	if research_hours_left <= 0.0:
		researched.append(current_research)
		current_research = ""
		research_hours_left = 0.0
		play_sfx("research")

func get_save_slot_count() -> int:
	return SAVE_SLOT_COUNT

func get_slot_info(slot: int) -> Dictionary:
	var info := {"exists": false, "valid": false, "day": 0, "money": 0, "population": 0}
	if slot < 0 or slot >= SAVE_SLOT_COUNT:
		return info
	var path := _save_path(slot)
	if not FileAccess.file_exists(path):
		return info
	info["exists"] = true
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return info
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		return info
	var parsed: Dictionary = json.data
	info["valid"] = true
	info["day"] = int(parsed.get("time_day", 1))
	info["money"] = int(parsed.get("money", 0))
	info["population"] = int(parsed.get("population", 0))
	return info

func _save_path(slot: int) -> String:
	return "user://save_%d.json" % slot

func save_game(slot: int = -1) -> bool:
	if slot < 0:
		slot = current_slot
	var g = _get_grid()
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
	_sync_worker_assignments()
	var assignments_arr: Array = []
	for cell in worker_assignments:
		assignments_arr.append({"x": cell.x, "y": cell.y, "count": int(worker_assignments[cell])})
	var ts = _get_time()
	var data := {
		"slot": slot,
		"placed": placed_arr,
		"time_hour": ts.hour if ts != null else 8.0,
		"time_day": ts.day if ts != null else 1,
		"speed": ts.speed if ts != null else 1.0,
		"paused": ts.paused if ts != null else false,
		"money": money,
		"population": population,
		"happiness": happiness,
		"total_income": total_income,
		"total_expenses": total_expenses,
		"researched": researched,
		"current_research": current_research,
		"research_hours_left": research_hours_left,
		"zones": zones_arr,
		"buildings": buildings_arr,
		"worker_assignments": assignments_arr,
		"building_stock": _building_stock_save(),
		"business_timers": _business_timers_array(),
		"market_ale_stock": market_ale_stock,
		"market_food_stock": market_food_stock,
		"tax_timer": tax_timer,
		"court_timer": court_timer,
		"crime": crime,
		"curfew_active": curfew_active,
		"caravan_present": caravan_present,
		"caravan_visit_timer": caravan_visit_timer,
		"caravan_arrival_timer": caravan_arrival_timer,
		"market_day_active": market_day_active,
		"last_market_day": last_market_day,
		"tutorial_step": tutorial_step,
		"tutorial_skipped": tutorial_skipped,
		"weather": weather,
		"inn_level": inn_level,
		"inn_rooms": inn_rooms,
		"inn_occupied": inn_occupied,
		"inn_last_reset_day": inn_last_reset_day,
		"residents": residents.duplicate(),
		"next_resident_id": next_resident_id,
		"resident_needs_food": resident_needs_food,
		"resident_needs_drink": resident_needs_drink,
		"resident_entities": _resident_entities_save(),
		"value_military": value_military,
		"value_wealth": value_wealth,
		"value_science": value_science,
		"value_culture": value_culture,
		"value_nature": value_nature,
		"value_faith": value_faith,
	}
	var f := FileAccess.open(_save_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	current_slot = slot
	return true

func load_game(slot: int = -1) -> bool:
	last_load_error = ""
	if slot < 0:
		slot = current_slot
	if not FileAccess.file_exists(_save_path(slot)):
		last_load_error = "Slot %d is empty - no save to load." % (slot + 1)
		return false
	var f := FileAccess.open(_save_path(slot), FileAccess.READ)
	if f == null:
		last_load_error = "Slot %d could not be opened." % (slot + 1)
		return false
	var txt := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		last_load_error = "Slot %d is broken - the save file cannot be read." % (slot + 1)
		return false
	var parsed: Dictionary = json.data
	var g = _get_grid()
	if g != null and parsed.has("placed") and parsed["placed"] is Array:
		g.load_placed_from_array(parsed["placed"])
	if g != null and g.has_method("load_buildings_from_array"):
		if parsed.has("buildings") and parsed["buildings"] is Array:
			g.load_buildings_from_array(parsed["buildings"])
		else:
			g.load_buildings_from_array([])
	worker_assignments.clear()
	if parsed.has("worker_assignments") and parsed["worker_assignments"] is Array:
		for e in parsed["worker_assignments"]:
			var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
			worker_assignments[cell] = int(e.get("count", 0))
	_sync_worker_assignments()
	# Per-building stock (T-065): load if present, else migrate from old town_goods.
	if parsed.has("building_stock") and parsed["building_stock"] is Array:
		_load_building_stock(parsed["building_stock"])
	else:
		# Migrate old saves: distribute town stock into buildings.
		var tg: Dictionary = {"grain": 0, "ale": 0, "food": 0, "ore": 0, "tools": 0}
		if parsed.has("town_goods") and parsed["town_goods"] is Dictionary:
			var saved_goods: Dictionary = parsed["town_goods"]
			for good in GOODS:
				tg[good] = clampi(int(saved_goods.get(good, 0)), 0, GOOD_STOCK_CAP)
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
		var gg = _get_grid()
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
			add_building_stock(farm_cell, "grain", tg["grain"])
		if brew_cell != Vector2i(-1, -1) and tg["ale"] > 0:
			add_building_stock(brew_cell, "ale", tg["ale"])
		elif inn_cell != Vector2i(-1, -1) and tg["ale"] > 0:
			add_building_stock(inn_cell, "ale", tg["ale"])
		if inn_cell != Vector2i(-1, -1) and tg["food"] > 0:
			add_building_stock(inn_cell, "food", tg["food"])
	business_timers.clear()
	if parsed.has("business_timers") and parsed["business_timers"] is Array:
		for e in parsed["business_timers"]:
			var tcell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
			business_timers[tcell] = float(e.get("t", 0.0))
	market_ale_stock = int(parsed.get("market_ale_stock", market_ale_stock))
	market_food_stock = int(parsed.get("market_food_stock", market_food_stock))
	tax_timer = float(parsed.get("tax_timer", tax_timer))
	court_timer = float(parsed.get("court_timer", court_timer))
	crime = float(parsed.get("crime", crime))
	curfew_active = bool(parsed.get("curfew_active", curfew_active))
	caravan_present = bool(parsed.get("caravan_present", caravan_present))
	caravan_visit_timer = float(parsed.get("caravan_visit_timer", caravan_visit_timer))
	caravan_arrival_timer = float(parsed.get("caravan_arrival_timer", caravan_arrival_timer))
	market_day_active = bool(parsed.get("market_day_active", market_day_active))
	last_market_day = int(parsed.get("last_market_day", last_market_day))
	# Old saves without tutorial_step load at step 0.
	tutorial_step = int(parsed.get("tutorial_step", 0))
	tutorial_skipped = bool(parsed.get("tutorial_skipped", false))
	weather = str(parsed.get("weather", "clear"))
	# Old saves without inn_level load at level 1; the loaded level is clamped.
	inn_level = clampi(int(parsed.get("inn_level", 1)), 1, INN_MAX_LEVEL)
	# Inn rework v2 (T-044): room count from save, or migrate from inn_level.
	if parsed.has("inn_rooms"):
		inn_rooms = clampi(int(parsed.get("inn_rooms", inn_level + 1)), 1, INN_MAX_ROOMS)
	else:
		inn_rooms = clampi(inn_level + 1, 1, INN_MAX_ROOMS)
	inn_occupied = clampi(int(parsed.get("inn_occupied", 0)), 0, inn_rooms)
	inn_last_reset_day = int(parsed.get("inn_last_reset_day", 1))
	# Per-resident tracking (T-034): old saves load with an empty array.
	residents = []
	if parsed.has("residents") and parsed["residents"] is Array:
		for e in parsed["residents"]:
			if e is Dictionary:
				var rec: Dictionary = e.duplicate()
				if not rec.has("age"):
					rec["age"] = "adult"
				residents.append(rec)
	next_resident_id = int(parsed.get("next_resident_id", 1))
	if next_resident_id < 1:
		next_resident_id = 1
	# Resident needs (T-035): old saves default to 0.
	resident_needs_food = int(parsed.get("resident_needs_food", 0))
	resident_needs_drink = int(parsed.get("resident_needs_drink", 0))
	# Resident entities (T-037): old saves load with none. Clear then restore positions.
	clear_resident_entities()
	# T-084: passerbys are transient; reset them on load.
	clear_passerbys()
	if parsed.has("resident_entities") and parsed["resident_entities"] is Array:
		for e in parsed["resident_entities"]:
			if e is Dictionary:
				spawn_resident_entity(Vector2(float(e.get("x", 0)), float(e.get("z", e.get("y", 0)))), 2)
	# Values system (T-036): old saves default to 0.
	value_military = float(parsed.get("value_military", 0.0))
	value_wealth = float(parsed.get("value_wealth", 0.0))
	value_science = float(parsed.get("value_science", 0.0))
	value_culture = float(parsed.get("value_culture", 0.0))
	value_nature = float(parsed.get("value_nature", 0.0))
	value_faith = float(parsed.get("value_faith", 0.0))
	var ts = _get_time()
	if ts != null:
		ts.hour = float(parsed.get("time_hour", 8.0))
		ts.day = int(parsed.get("time_day", 1))
		ts.speed = float(parsed.get("speed", 1.0))
		ts.paused = bool(parsed.get("paused", false))
	money = int(parsed.get("money", money))
	population = int(parsed.get("population", population))
	happiness = float(parsed.get("happiness", happiness))
	total_income = int(parsed.get("total_income", total_income))
	total_expenses = int(parsed.get("total_expenses", total_expenses))
	researched = []
	if parsed.has("researched") and parsed["researched"] is Array:
		for t in parsed["researched"]:
			if TECHS.has(str(t)):
				researched.append(str(t))
	current_research = str(parsed.get("current_research", ""))
	if current_research != "" and not TECHS.has(current_research):
		current_research = ""
	research_hours_left = float(parsed.get("research_hours_left", 0.0))
	current_slot = clampi(int(parsed.get("slot", slot)), 0, SAVE_SLOT_COUNT - 1)
	# T-075 AC-5: a load always opens the macro view at the default camera.
	if micro_view_active:
		exit_micro_view()
	micro_view_active = false
	micro_view_cell = Vector2i(-1, -1)
	micro_note = ""
	var cam = _get_camera()
	if cam != null and cam.has_method("reset_to_default"):
		cam.reset_to_default()
	return true
