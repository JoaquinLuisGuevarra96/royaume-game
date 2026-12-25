extends Node3D

const SAVE_PATH := "user://save.json"
const AUTOSAVE_INTERVAL := 120.0
const SAVE_SLOT_COUNT := 3

var current_slot: int = 0
var autosave_timer: float = 0.0
var last_load_error: String = ""

var money: int = 200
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
# T-053: unmet needs tracking.
var resident_unmet_houses: int = 0
# T-053: person names for hover info. Residents and visitors share the list.
const PERSON_NAMES := [
	"Alice", "Willem", "Agnes", "Hugh", "Maud", "Geoffrey",
	"Edith", "Roger", "Isabel", "Walter", "Juliana", "Ralph",
]
# T-053: how near the mouse ground point must be to count as a hover on a person.
const PERSON_HOVER_RADIUS := 40.0
# T-053: residents gain a new need the longer they live in town. The first needs
# are the household wants (ale and food); the town adds the rest.
const BASE_NEED_COUNT := 2
const NEED_GROWTH_DAYS := 2
const NEED_PROGRESSION := ["ale", "food", "company", "order"]
# T-090: why the last restock button press did nothing.
var last_restock_message: String = ""

# Values system (T-036, hexagonal). Town-level scores (0..100) for six axes.
var values: ValuesSystem = ValuesSystem.new()

# Backward-compatible facades for the values system (single source of truth: values).
var value_military: float:
	get: return values.value_military
	set(v): values.value_military = v
var value_wealth: float:
	get: return values.value_wealth
	set(v): values.value_wealth = v
var value_science: float:
	get: return values.value_science
	set(v): values.value_science = v
var value_culture: float:
	get: return values.value_culture
	set(v): values.value_culture = v
var value_nature: float:
	get: return values.value_nature
	set(v): values.value_nature = v
var value_faith: float:
	get: return values.value_faith
	set(v): values.value_faith = v

var build_mode: String = ""
# T-052: advisor quest chain. Each full round asks for one more building of
# each kind and pays more, so tasks scale with town growth.
const QUEST_STEPS := [
	{"building": "inn", "label": "Place an inn", "reward": 25},
	{"building": "housing", "label": "Build housing for residents", "reward": 25},
	{"building": "farm", "label": "Build a farm for grain", "reward": 30},
	{"building": "tavern", "label": "Build a tavern for passerbys", "reward": 35},
	{"building": "market", "label": "Build a market for trade", "reward": 40},
]
const QUEST_REWARD_PER_ROUND := 10
var quest_index: int = 0  # completed advisor tasks
# T-075: micro view (view inside the inn). The town grid stays the one source of truth.
var micro_view_active: bool = false
var micro_view_cell: Vector2i = Vector2i(-1, -1)
var micro_note: String = ""
# Cell under the mouse, used by Enter and the View inside action.
var hover_cell: Vector2i = Vector2i(-1, -1)
var total_income: int = 0
var total_expenses: int = 0

const INCOME_PER_VISIT := 10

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
# Stock model: visitor buildings keep their own stock and refill by cart.
const VISITOR_STOCK_TARGET := 8
const TAVERN_GRAIN_TARGET := 4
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

# Per-building stock (T-065): cell (Vector2i) -> {good: int}. Owned by Economy; facades below.
var economy: Economy = Economy.new()
var save_system: SaveSystem = SaveSystem.new()

# T-087: carts that carry goods along the roads. One node per live haul.
var cart_nodes: Dictionary = {}  # haul id -> Node3D

var building_stock: Dictionary:
	get: return economy.building_stock
	set(v): economy.building_stock = v
var business_timers: Dictionary:
	get: return economy.business_timers
	set(v): economy.business_timers = v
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

# T-067: demolish buildings. Instant removal, half the build cost back.
const DEMOLISH_REFUND_PERCENT := 50

# T-068: daily event log. One entry per finished in-game day.
var day_log: Array = []
var day_events: Array = []
var _day_log_day: int = 1
var _day_log_income_mark: int = 0
var _day_log_expense_mark: int = 0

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
	economy.main = self
	save_system.main = self
	grid = get_node_or_null("GridMap")
	time_sys = get_node_or_null("TimeSystem")
	_reset_day_log_tracking()
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)
	audio_player.volume_db = 0.0
	audio_player.tree_exiting.connect(audio_player.stop)
	music_player = AudioStreamPlayer.new()
	add_child(music_player)
	music_player.stream = _make_music()
	music_player.volume_db = MUSIC_VOLUME_DB
	music_player.tree_exiting.connect(music_player.stop)
	if audio_enabled:
		music_player.play()

func _exit_tree() -> void:
	if audio_player != null:
		audio_player.stop()
		audio_player.stream = null
		audio_player.free()
		audio_player = null
	if music_player != null:
		music_player.stop()
		music_player.stream = null
		music_player.free()
		music_player = null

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
				KEY_C:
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
	# T-068: log the building in today's events.
	record_event("Built %s" % btype.capitalize())
	# T-052: check quest progress.
	if has_method("check_quest"):
		check_quest(btype)
	return true

# T-052: advisor quest helpers.
func get_quest_step() -> Dictionary:
	return QUEST_STEPS[quest_index % QUEST_STEPS.size()]

# T-052: how many buildings of the current kind the task asks for.
func get_quest_target() -> int:
	return 1 + quest_index / QUEST_STEPS.size()

func get_quest_reward() -> int:
	var round: int = quest_index / QUEST_STEPS.size()
	return int(get_quest_step().get("reward", 25)) + QUEST_REWARD_PER_ROUND * round

func check_quest(btype: String) -> void:
	var step: Dictionary = get_quest_step()
	if btype != str(step.get("building", "")):
		return
	if get_building_count(btype) < get_quest_target():
		return
	var reward: int = get_quest_reward()
	money += reward
	total_income += reward
	quest_index += 1
	record_event("Quest complete: %s (+%d)" % [str(step.get("label", "")), reward])

func get_quest_text() -> String:
	var step: Dictionary = get_quest_step()
	var target: int = get_quest_target()
	var have: int = mini(get_building_count(str(step.get("building", ""))), target)
	return "Advisor quest: %s (%d/%d, reward: %d coins)" % [str(step.get("label", "")), have, target, get_quest_reward()]

# T-067: demolish a placed building. Instant, with half the build cost back.
func can_demolish(cell: Vector2i) -> bool:
	var g = _get_grid()
	return g != null and ("buildings" in g) and g.buildings.has(cell)

func get_demolish_refund(cell: Vector2i) -> int:
	var g = _get_grid()
	if g == null or not ("buildings" in g) or not g.buildings.has(cell):
		return 0
	var btype: String = str(g.buildings[cell])
	return int(get_building_cost(btype) * DEMOLISH_REFUND_PERCENT / 100)

func demolish_building(cell: Vector2i) -> bool:
	var g = _get_grid()
	if g == null or not g.has_method("remove_building") or not ("buildings" in g):
		return false
	if not g.buildings.has(cell):
		play_sfx("denied")
		return false
	if micro_view_active and micro_view_cell == cell:
		exit_micro_view()
	var btype: String = str(g.buildings[cell])
	var refund: int = get_demolish_refund(cell)
	g.remove_building(cell)
	# T-067: clean per-building state (also done by on_building_removed).
	inn_states.erase(cell)
	economy.building_stock.erase(cell)
	economy.business_timers.erase(cell)
	economy.remove_hauls_at(cell)
	worker_assignments.erase(cell)
	if not god_mode and refund > 0:
		money += refund
		total_income += refund
	_building_counts_valid = false
	_sync_worker_assignments()
	play_sfx("build")
	# T-068: log the demolition in today's events.
	record_event("Demolished %s" % btype.capitalize())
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
func on_building_placed(_cell: Vector2i, _btype: String) -> void:
	# T-076: per-inn state is created lazily on first per-building action.
	pass

func on_building_removed(cell: Vector2i) -> void:
	# T-067: clean all per-building state so the tile can be reused.
	inn_states.erase(cell)
	economy.building_stock.erase(cell)
	economy.business_timers.erase(cell)
	economy.remove_hauls_at(cell)
	worker_assignments.erase(cell)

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
	record_event("Caravan arrived")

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
	var buildings: Dictionary = economy._get_buildings_ref()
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
	return "Debug: grid=%d buildings=%d passerbys=%d pop=%d money=%d research=%s caravan=%s carts=%d\nPaths (F1): yellow road to supplier, cyan cart route" % [grid_cells, building_count, get_passerby_count(), population, money, research, "yes" if caravan_present else "no", economy.hauls.size()]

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
	return economy.get_farm_stock_total()

func get_building_stock(cell: Vector2i, good: String) -> int:
	return economy.get_building_stock(cell, good)

func add_building_stock(cell: Vector2i, good: String, amount: int) -> int:
	return economy.add_building_stock(cell, good, amount)

func take_building_stock(cell: Vector2i, good: String, amount: int) -> int:
	return economy.take_building_stock(cell, good, amount)

func get_good_stock(good: String) -> int:
	return economy.get_good_stock(good)

func add_good(good: String, amount: int) -> int:
	return economy.add_good(good, amount)

func take_good(good: String, amount: int) -> int:
	return economy.take_good(good, amount)

func get_business_def(btype: String) -> Dictionary:
	return economy.get_business_def(btype)

# T-087: local goods movement. Carts carry goods along the roads.
func get_haul_count() -> int:
	return economy.hauls.size()

func get_haul_block_reason(cell: Vector2i, good: String) -> String:
	return economy.haul_block_reason(cell, good)

# Keeps one cart node per live haul and drops the nodes of finished hauls.
func sync_carts() -> void:
	var container := get_node_or_null("Carts")
	if container == null:
		container = Node3D.new()
		container.name = "Carts"
		add_child(container)
	var seen: Array = []
	for h in economy.hauls:
		var id: int = int(h.get("id", 0))
		seen.append(id)
		var node = cart_nodes.get(id)
		if node == null or not is_instance_valid(node):
			node = load("res://scripts/cart.gd").new()
			container.add_child(node)
			cart_nodes[id] = node
		node.position = economy.get_haul_position(h)
		if node.has_method("set_good"):
			node.set_good(str(h.get("good", "")))
	for id in cart_nodes.keys():
		if seen.has(id):
			continue
		var old = cart_nodes[id]
		if is_instance_valid(old):
			old.queue_free()
		cart_nodes.erase(id)

func clear_carts() -> void:
	economy.hauls.clear()
	for id in cart_nodes.keys():
		var node = cart_nodes[id]
		if is_instance_valid(node):
			node.queue_free()
	cart_nodes.clear()

func _get_buildings_ref() -> Dictionary:
	return economy._get_buildings_ref()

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
	residents.append({"id": rid, "name": get_person_name(rid - 1), "origin": origin, "age": age, "housing_cell": Vector2i(-1, -1), "employed_building": "", "joined_day": _get_today()})
	return rid

# T-053: the in-game day today, or 1 when there is no time system.
func _get_today() -> int:
	var ts = _get_time()
	return int(ts.day) if ts != null else 1

# T-053: one shared name list for residents and visitors.
func get_person_name(index: int) -> String:
	return str(PERSON_NAMES[posmod(index, PERSON_NAMES.size())])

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

func get_unmet_needs() -> int:
	return resident_unmet_houses

# T-053: the share of houses whose wants (ale and food) are met, 0.0 to 1.0.
func get_want_satisfaction() -> float:
	var houses: Array = _get_housing_cells()
	if houses.is_empty():
		return 1.0
	var met: int = 0
	for cell in houses:
		if _house_wants_met(cell):
			met += 1
	return float(met) / float(houses.size())

# T-053: the needs a resident has on a day, oldest first. A resident gains one
# new need every NEED_GROWTH_DAYS days in town.
func get_resident_needs_list(rid: int, day: int = -1) -> Array:
	if day < 0:
		day = _get_today()
	var rec: Dictionary = get_resident_by_id(rid)
	if rec.is_empty():
		return []
	var grown: int = (day - int(rec.get("joined_day", 1))) / NEED_GROWTH_DAYS
	return NEED_PROGRESSION.slice(0, clampi(BASE_NEED_COUNT + maxi(0, grown), BASE_NEED_COUNT, NEED_PROGRESSION.size()))

# T-053: a need gained over time is met by a building in town.
func is_resident_need_met(need: String) -> bool:
	match need:
		"company":
			return get_building_count("tavern") > 0
		"order":
			return get_building_count("courthouse") > 0
	return true

# T-053: unmet new needs cost a little happiness at the end of a day. Call it once
# per finished day so a need is not charged twice. Ale and food are not charged
# here: household consumption already handles them.
func _apply_new_needs_cost(day: int) -> int:
	var unmet: int = 0
	for r in residents:
		if not (r is Dictionary):
			continue
		for need in get_resident_needs_list(int(r.get("id", -1)), day).slice(BASE_NEED_COUNT):
			if not is_resident_need_met(str(need)):
				unmet += 1
	if unmet > 0:
		happiness = max(happiness - min(0.2 * float(unmet), 1.0), 0.0)
	return unmet

# T-053: a house has its wants met when it holds a full ale and food larder.
func _house_wants_met(cell: Vector2i) -> bool:
	var target: int = int(economy.HOUSE_LARDER_TARGET)
	var ale: int = economy.get_building_stock(cell, "ale")
	var food: int = economy.get_building_stock(cell, "food") + economy.get_building_stock(cell, "grain")
	return ale >= target and food >= target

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

func spawn_resident_entity(pos: Vector2 = Vector2(64.0, 64.0), dir_index: int = 2, resident_id: int = -1) -> Node:
	var container: Node = get_node_or_null("Residents")
	if container == null:
		container = self
	var r = load("res://scripts/resident.gd").new()
	r.position = Vector3(pos.x, 0.0, pos.y)
	r.time_sys = get_node_or_null("TimeSystem")
	var g = _get_grid()
	r.grid = g
	# T-053: link the moving person to a resident record so hover shows real data.
	if resident_id < 0:
		resident_id = _unlinked_resident_id()
	r.resident_id = resident_id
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
			out.append({"x": int(e.position.x), "z": int(e.position.z), "id": int(e.get("resident_id")) if e.get("resident_id") != null else -1})
	return out

# T-053: the first resident record that no live entity shows yet, or -1.
func _unlinked_resident_id() -> int:
	for r in residents:
		var rid: int = int(r.get("id", -1))
		var linked: bool = false
		for e in resident_entities:
			if is_instance_valid(e) and e.get("resident_id") != null and int(e.get("resident_id")) == rid:
				linked = true
				break
		if not linked:
			return rid
	return -1

# T-053: a resident's hover text: name, age, origin, home, job, needs and wants.
func get_resident_person_info(rid: int) -> String:
	var rec: Dictionary = get_resident_by_id(rid)
	if rec.is_empty():
		return ""
	var nm: String = str(rec.get("name", get_person_name(rid - 1)))
	var age: String = str(rec.get("age", "adult"))
	var origin: String = str(rec.get("origin", "unknown"))
	var home: Vector2i = rec.get("housing_cell", Vector2i(-1, -1))
	var home_text: String = "none"
	var need_parts: Array = []
	var need_text: String = "none"
	var want_text: String = "none"
	if home != Vector2i(-1, -1):
		home_text = "(%d,%d)" % [home.x, home.y]
		var target: int = int(economy.HOUSE_LARDER_TARGET)
		var ale: int = economy.get_building_stock(home, "ale")
		var food: int = economy.get_building_stock(home, "food") + economy.get_building_stock(home, "grain")
		need_parts.append("ale %d/%d" % [ale, target])
		need_parts.append("food %d/%d" % [food, target])
		if ale < target and food < target:
			want_text = "ale and food"
		elif ale < target:
			want_text = "ale"
		elif food < target:
			want_text = "food"
	# T-053: needs gained over time also show on the card.
	for need in get_resident_needs_list(rid).slice(BASE_NEED_COUNT):
		var n: String = str(need)
		need_parts.append("%s %s" % [n, "met" if is_resident_need_met(n) else "miss"])
	need_text = ", ".join(need_parts) if not need_parts.is_empty() else "none"
	var job: String = str(rec.get("employed_building", ""))
	if job == "":
		job = "unemployed"
	return "%s - %s, from %s, home %s, job %s | needs %s, wants %s" % [nm, age, origin, home_text, job, need_text, want_text]

# T-053: hover text for one moving person: resident info or a visitor's wish.
func get_person_info(node: Node) -> String:
	if node == null:
		return ""
	var rid = node.get("resident_id")
	if rid != null:
		return get_resident_person_info(int(rid))
	var want = node.get("wanted_type")
	if want == null:
		return ""
	var vname = node.get("person_name")
	var nm: String = str(vname) if vname != null else "Stranger"
	return "%s - visitor from outside, home none, job none | wants %s" % [nm, str(want)]

# T-053: the people a hover can pick: resident entities and live visitors.
func _person_nodes() -> Array:
	var out: Array = []
	for e in resident_entities:
		if is_instance_valid(e):
			out.append(e)
	var sp = get_node_or_null("Passerbys")
	if sp != null:
		for c in sp.get_children():
			if c is Node3D:
				out.append(c)
	return out

# T-053: info for the person nearest a ground point, or "" when none is near.
func get_person_info_near(world_pos: Vector3, radius: float = PERSON_HOVER_RADIUS) -> String:
	var best: Node3D = null
	var best_d: float = radius
	for n in _person_nodes():
		var d: float = Vector2(n.position.x - world_pos.x, n.position.z - world_pos.z).length()
		if d <= best_d:
			best_d = d
			best = n
	if best == null:
		return ""
	return get_person_info(best)

# T-053: info for the person on a cell, or "" when none is near.
func get_person_info_for_cell(cell: Vector2i) -> String:
	var centre := Vector3(float(cell.x) * 64.0 + 32.0, 0.0, float(cell.y) * 64.0 + 32.0)
	return get_person_info_near(centre)

# Values system (T-036, hexagonal).
func get_values() -> Dictionary:
	return values.get_values()

func get_value(name: String) -> float:
	return values.get_value(name)

func set_value(name: String, amount: float) -> void:
	values.set_value(name, amount)

func get_value_complements(name: String) -> Array:
	return values.get_value_complements(name)

func get_value_opposite(name: String) -> String:
	return values.get_value_opposite(name)

func get_value_harmony() -> float:
	return values.get_value_harmony()

func get_value_happiness_bonus() -> float:
	return values.get_value_happiness_bonus()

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

# T-088: residents eat from the larder of their house. A cart brings more from a
# road-reachable building; a house with no road stays hungry.
func _get_housing_cells() -> Array:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return []
	var cells: Array = []
	for cell in g.buildings:
		if str(g.buildings[cell]) == "housing":
			cells.append(cell)
	cells.sort()
	return cells

func _refill_house_larder(cell: Vector2i, good: String) -> void:
	var target: int = economy.HOUSE_LARDER_TARGET
	if good == "food":
		# Grain counts as food for a house, so the cart hauls grain when no
		# building holds food.
		var have_food: int = economy.get_building_stock(cell, "food") + economy.get_building_stock(cell, "grain")
		if have_food >= target:
			return
		if economy.has_pending_haul(cell, "food") or economy.has_pending_haul(cell, "grain"):
			return
		if economy.request_haul(cell, "food", target - have_food):
			return
		economy.request_haul(cell, "grain", target - have_food)
		return
	var have: int = economy.get_building_stock(cell, good)
	if have >= target:
		return
	economy.request_haul(cell, good, target - have)

# Visitor buildings (inn, tavern) keep their own stock and refill by cart.
func _refill_good(cell: Vector2i, good: String, target: int) -> void:
	var have: int = economy.get_building_stock(cell, good)
	if have >= target or economy.has_pending_haul(cell, good):
		return
	economy.request_haul(cell, good, target - have)

func _refill_visitors() -> void:
	var buildings: Dictionary = economy._get_buildings_ref()
	for cell in buildings:
		var btype: String = str(buildings[cell])
		if btype == "inn":
			_refill_good(cell, "ale", VISITOR_STOCK_TARGET)
			_refill_good(cell, "food", VISITOR_STOCK_TARGET)
		elif btype == "tavern":
			_refill_good(cell, "ale", VISITOR_STOCK_TARGET)
			_refill_good(cell, "food", VISITOR_STOCK_TARGET)
			_refill_good(cell, "grain", TAVERN_GRAIN_TARGET)

func _run_consumption() -> void:
	var residents: int = get_resident_count()
	if residents <= 0:
		resident_needs_food = 0
		resident_needs_drink = 0
		return
	var houses: Array = _get_housing_cells()
	var demand: int = 1  # one ale and one food per house each tick
	resident_needs_drink = demand * houses.size()
	resident_needs_food = demand * houses.size()
	var served_houses: int = 0
	for cell in houses:
		var got_ale: int = economy.take_building_stock(cell, "ale", demand)
		var got_food: int = economy.take_building_stock(cell, "food", demand)
		if got_food < demand:
			got_food += economy.take_building_stock(cell, "grain", demand - got_food)
		if got_ale >= demand and got_food >= demand:
			served_houses += 1
		# Order the next load by cart.
		_refill_house_larder(cell, "ale")
		_refill_house_larder(cell, "food")
	var want_ratio: float = 1.0
	if not houses.is_empty():
		want_ratio = float(served_houses) / float(houses.size())
		if served_houses == houses.size():
			happiness = min(happiness + 0.5, 100.0)
		elif served_houses == 0:
			happiness = max(happiness - 1.0, 0.0)
		else:
			# T-053: a town where some wants are unmet loses a little happiness.
			happiness = max(happiness - 0.1, 0.0)
	resident_unmet_houses = houses.size() - served_houses
	# T-053: rent follows how many houses have their wants met. A town where no
	# house wants are met pays no rent; a town where all are met pays full rent.
	var employed: int = get_employed_count()
	var rent: int = int(floor(float(employed * RENT_PER_RESIDENT) * want_ratio))
	money += rent
	total_income += rent
	var unemployed: int = get_unemployed_count()
	if unemployed > 0:
		happiness = max(happiness - 0.5, 0.0)
		crime = min(crime + 1.0, 100.0)

func on_market_visited(cell: Vector2i = Vector2i(-1, -1)) -> void:
	money += MARKET_INCOME
	total_income += MARKET_INCOME
	_show_income_at(cell, MARKET_INCOME)

# Stock model: bought goods land in a market building's own stock. They move
# from there by cart. With no market or no room, the purchase is refused.
func buy_ale(n: int = 1) -> bool:
	if n <= 0:
		return false
	var cost: int = n * MARKET_BUY_PRICE_ALE
	if money < cost or market_ale_stock < n:
		return false
	var dest: Vector2i = economy.find_market_with_room("ale", n)
	if dest == Vector2i(-1, -1):
		return false
	if economy.add_building_stock(dest, "ale", n) < n:
		return false
	money -= cost
	total_expenses += cost
	market_ale_stock -= n
	return true

func buy_food(n: int = 1) -> bool:
	if n <= 0:
		return false
	var cost: int = n * MARKET_BUY_PRICE_FOOD
	if money < cost or market_food_stock < n:
		return false
	var dest: Vector2i = economy.find_market_with_room("food", n)
	if dest == Vector2i(-1, -1):
		return false
	if economy.add_building_stock(dest, "food", n) < n:
		return false
	money -= cost
	total_expenses += cost
	market_food_stock -= n
	return true

func sell_ale(n: int = 1) -> bool:
	if n <= 0 or economy.take_good("ale", n) < n:
		return false
	market_ale_stock += n
	money += n * MARKET_SELL_PRICE_ALE
	total_income += n * MARKET_SELL_PRICE_ALE
	return true

func sell_food(n: int = 1) -> bool:
	if n <= 0 or economy.take_good("food", n) < n:
		return false
	market_food_stock += n
	money += n * MARKET_SELL_PRICE_FOOD
	total_income += n * MARKET_SELL_PRICE_FOOD
	return true

func sell_produce(n: int = 1) -> bool:
	if n <= 0 or economy.take_good("grain", n) < n:
		return false
	market_food_stock += n
	money += n * MARKET_SELL_PRICE_FOOD
	total_income += n * MARKET_SELL_PRICE_FOOD
	play_sfx("restock")
	return true

func on_tavern_visited(cell: Vector2i = Vector2i(-1, -1)) -> void:
	var gain: int = get_tavern_income()
	# Stock model: a visit uses only the tavern's own stock. Carts refill it.
	if economy.get_building_stock(cell, "grain") > 0:
		economy.take_building_stock(cell, "grain", 1)
		gain += TAVERN_FARM_BONUS
	var had_both: bool = economy.get_building_stock(cell, "ale") > 0 and economy.get_building_stock(cell, "food") > 0
	var had_one: bool = (economy.get_building_stock(cell, "ale") > 0) != (economy.get_building_stock(cell, "food") > 0)
	var had_none: bool = economy.get_building_stock(cell, "ale") <= 0 and economy.get_building_stock(cell, "food") <= 0
	if had_both:
		economy.take_building_stock(cell, "ale", 1)
		economy.take_building_stock(cell, "food", 1)
		gain += TAVERN_STOCK_BONUS
	elif had_one:
		if economy.get_building_stock(cell, "ale") > 0:
			economy.take_building_stock(cell, "ale", 1)
		else:
			economy.take_building_stock(cell, "food", 1)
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
	# Stock model: a visit uses only the inn's own stock. Carts refill it.
	var had_both: bool = economy.get_building_stock(cell, "ale") > 0 and economy.get_building_stock(cell, "food") > 0
	var had_one: bool = (economy.get_building_stock(cell, "ale") > 0) != (economy.get_building_stock(cell, "food") > 0)
	var had_none: bool = economy.get_building_stock(cell, "ale") <= 0 and economy.get_building_stock(cell, "food") <= 0
	if had_both:
		economy.take_building_stock(cell, "ale", 1)
		economy.take_building_stock(cell, "food", 1)
		gain += SERVED_BONUS
		gain += level_bonus
	elif had_one:
		if economy.get_building_stock(cell, "ale") > 0:
			economy.take_building_stock(cell, "ale", 1)
		else:
			economy.take_building_stock(cell, "food", 1)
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
	# Residency (T-085): a passerby settles only through the Town Hall path.
	if apply_for_residency():
		visit_total += RESIDENCY_FEE
	_show_income_at(cell, visit_total)

func _show_income_at(cell: Vector2i, amount: int) -> void:
	if cell.x < 0 or cell.y < 0 or amount <= 0:
		return
	var ui = get_node_or_null("UI")
	if ui != null and ui.has_method("show_income_at"):
		ui.show_income_at(cell, amount)

# T-088: restock is a cart trip from a market to each inn. The fee is charged at
# once; the ale and the food arrive when the carts do.
func _restock_targets(cell: Vector2i) -> Array:
	var targets: Array = []
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return targets
	if cell != Vector2i(-1, -1):
		if g.buildings.has(cell) and str(g.buildings[cell]) == "inn":
			targets.append(cell)
		return targets
	for c in g.buildings:
		if str(g.buildings[c]) == "inn":
			targets.append(c)
	targets.sort()
	return targets

# Nearest market with a road path to the inn, or (-1,-1) when there is none.
func find_restock_market(inn_cell: Vector2i) -> Vector2i:
	var g = _get_grid()
	if g == null or not g.has_method("get_buildings"):
		return Vector2i(-1, -1)
	var best: Vector2i = Vector2i(-1, -1)
	var best_len: float = 1e9
	for c in g.buildings:
		if str(g.buildings[c]) != "market":
			continue
		var path: Array = economy.get_road_path(c, inn_cell)
		if path.size() < 2:
			continue
		var d: float = economy.get_road_path_length(path)
		if d < best_len:
			best_len = d
			best = c
	return best

func restock_inn(cell: Vector2i = Vector2i(-1, -1)) -> bool:
	var targets: Array = _restock_targets(cell)
	if targets.is_empty():
		last_restock_message = "Restock: build an inn first."
		play_sfx("denied")
		return false
	# Keep only inns with room and a market that has a road to them.
	var pairs: Array = []
	for t in targets:
		economy._ensure_building_stock(t)
		var ale_room: int = GOOD_STOCK_CAP - economy.get_building_stock(t, "ale")
		var food_room: int = GOOD_STOCK_CAP - economy.get_building_stock(t, "food")
		if ale_room <= 0 and food_room <= 0:
			continue
		var market: Vector2i = find_restock_market(t)
		if market == Vector2i(-1, -1):
			continue
		pairs.append([t, market])
	if pairs.is_empty():
		last_restock_message = "Restock: needs an inn with room and a market with a road to it."
		play_sfx("denied")
		return false
	var total_cost: int = RESTOCK_COST * pairs.size()
	if money < total_cost:
		last_restock_message = "Restock: needs %d coins." % total_cost
		play_sfx("denied")
		return false
	money -= total_cost
	total_expenses += total_cost
	var amount: int = get_restock_amount()
	for pair in pairs:
		economy.order_delivery(pair[1], pair[0], "ale", amount)
		economy.order_delivery(pair[1], pair[0], "food", amount)
	last_restock_message = "Restock: carts on the way to %d inn(s)." % pairs.size()
	play_sfx("restock")
	return true

# T-090: the last restock result, shown by the UI so a refused press is not silent.
func get_restock_message() -> String:
	return last_restock_message

func get_restock_amount() -> int:
	if is_researched("brewing"):
		return 7
	return RESTOCK_AMOUNT

func get_budget() -> Dictionary:
	return {"income": total_income, "expenses": total_expenses, "net": total_income - total_expenses}

# T-068: daily event log helpers.
func _reset_day_log_tracking() -> void:
	var ts = _get_time()
	_day_log_day = int(ts.day) if ts != null else 1
	_day_log_income_mark = total_income
	_day_log_expense_mark = total_expenses
	day_events = []

func record_event(text: String) -> void:
	if text == "" or day_events.has(text):
		return
	day_events.append(text)

func get_day_log() -> Array:
	return day_log.duplicate(true)

func get_current_day_summary() -> Dictionary:
	var inc: int = total_income - _day_log_income_mark
	var exp: int = total_expenses - _day_log_expense_mark
	return {"day": _day_log_day, "income": inc, "expenses": exp, "net": inc - exp, "events": day_events.duplicate()}

func _finalize_day(prev_day: int) -> void:
	var inc: int = total_income - _day_log_income_mark
	var exp: int = total_expenses - _day_log_expense_mark
	var events: Array = day_events.duplicate()
	# T-068: record shortages seen at the end of the day.
	if economy.get_good_stock("ale") <= 0 and not events.has("Low ale"):
		events.append("Low ale")
	if economy.get_good_stock("food") + economy.get_good_stock("grain") <= 0 and not events.has("Low food"):
		events.append("Low food")
	if economy.get_good_stock("grain") <= 0 and not events.has("Low grain"):
		events.append("Low grain")
	if money < 20 and not events.has("Low money"):
		events.append("Low money")
	# T-053: residents that gained new needs and have them unmet lose heart.
	if _apply_new_needs_cost(prev_day) > 0 and not events.has("Unmet needs"):
		events.append("Unmet needs")
	day_log.append({"day": prev_day, "income": inc, "expenses": exp, "net": inc - exp, "events": events})
	_day_log_income_mark = total_income
	_day_log_expense_mark = total_expenses
	day_events = []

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
	# T-068: close each finished day and start a new log entry.
	if ts != null and int(ts.day) != _day_log_day:
		while _day_log_day < int(ts.day):
			var prev_day: int = _day_log_day
			_day_log_day += 1
			_finalize_day(prev_day)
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
			record_event("Market day")
		elif current_day % MARKET_DAY_INTERVAL != 0:
			market_day_active = false
		consumption_timer += delta * ts.speed
		if consumption_timer >= CONSUMPTION_INTERVAL:
			consumption_timer -= CONSUMPTION_INTERVAL
			_run_consumption()
			_refill_visitors()
		# T-087: carts move along the roads and deliver their load on arrival. This
		# runs before production so a cart ordered this frame starts next frame.
		economy._process_hauls(delta * ts.speed)
		# Generic business production (T-030): the farm, the brewery and future businesses.
		economy._process_businesses(delta * ts.speed)
		sync_carts()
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
		if TECHS.has(current_research):
			record_event("Researched %s" % str(TECHS[current_research].get("name", current_research)))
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
	return save_system.save_game(slot)

func load_game(slot: int = -1) -> bool:
	return save_system.load_game(slot)
