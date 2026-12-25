extends CanvasLayer

var _main: Node
var _ts: Node
var _grid: Node
var lbl_money: Label
var lbl_goal: Label
# T-082: goal and next-step panel.
var goal_panel: PanelContainer
var lbl_next_step: Label
var lbl_next_action: Label
var lbl_pop: Label
var lbl_happy: Label
var lbl_date: Label
var lbl_speed: Label
var lbl_budget_income: Label
var lbl_budget_expenses: Label
var lbl_budget_net: Label
var budget_panel: PanelContainer
var budget_open: bool = false
var tech_panel: PanelContainer
var tech_open: bool = false
var lbl_techs: Dictionary = {}
var btn_techs: Dictionary = {}
var lbl_build: Label
var lbl_hover: Label
# T-052: advisor quest.
var advisor_panel: PanelContainer
var lbl_quest: Label
# T-077: placement hologram reason line.
var lbl_build_reason: Label
var help_panel: PanelContainer
var help_open: bool = false
var lbl_help: Label
# T-048: save and load panel with 3 slots and a preview of each slot.
var save_panel: PanelContainer
var save_open: bool = false
var save_slot_labels: Array = []
var lbl_save_error: Label
var lbl_alerts: Label
var lbl_needs: Label
# T-090: short note after an action button (restock), shown in the alert line.
var _action_note: String = ""
var _action_note_timer: float = 0.0
# T-090: remember the micro view state so the macro panels are only switched
# when it opens or closes, not every frame.
var _prev_micro: bool = false
# T-056: font size scaling.
var font_scale_index: int = 0
const FONT_SCALES := [1.0, 1.25, 1.5]
var lbl_stock: Label
var build_menu: PanelContainer
var btn_toggle_build: Button
var lbl_hint: Label
var lbl_sound: Label
var lbl_trade: Label
var lbl_court: Label
var debug_overlay: Label
var dashboard_panel: PanelContainer
var dashboard_open: bool = false
var lbl_dash_money: Label
var lbl_dash_income: Label
var lbl_dash_passerbys: Label
var lbl_dash_pop: Label
var lbl_dash_spawn: Label
var lbl_inn_level: Label
var btn_inn_upgrade: Button
var lbl_inn_rooms: Label
var btn_add_room: Button
var btn_auto_pause: Button
var lbl_inn_occupied: Label
var lbl_inn_appeal: Label
# Performance pass (T-033): skip work for hidden panels.
var _tech_sig: String = ""
# T-064: visible coin feedback.
var _last_money: int = -1
# T-045: early-game goal and win condition.
var _goal_met: bool = false
# T-071: auto-pause on a new alert.
var auto_pause_enabled: bool = true
var _prev_alerts: Array = []
var _auto_paused_alert: String = ""
var _was_paused: bool = false
var _first_alert_check: bool = true
const GOAL_POP: int = 10
const GOAL_MONEY: int = 500
var _money_flash: float = 0.0
var _money_flash_color: Color = Color.WHITE
# T-047: floating income text at a building.
const INCOME_FLOAT_DURATION := 0.9
const INCOME_FLOAT_RISE := 36.0
# T-089: developer path overlay lines (F1).
var _debug_lines: Array = []
# T-047: warning markers above buildings with a stock shortage or other alert.
var _warning_markers: Dictionary = {}
var _warning_targets: Dictionary = {}
var _warning_recompute_timer: float = 0.0
var _last_warning_building_count: int = -1
# T-075: micro view panel for the inn and its short note.
var micro_panel: PanelContainer
# T-076: contextual per-building action panel.
var context_panel: PanelContainer
# T-078: alias for the hover info panel (same node as context_panel).
var info_panel: PanelContainer
var hover_panel: PanelContainer
var lbl_context_title: Label
var lbl_context_info: Label
var lbl_info_hint: Label
var _last_ctx_cell: Vector2i = Vector2i(-999, -999)
var _last_hover_cell: Vector2i = Vector2i(-999, -999)
var _last_hover_mouse_pos: Vector2 = Vector2(-999, -999)
var _last_mouse_pos: Vector2 = Vector2(-999, -999)
var lbl_micro_title: Label
var lbl_micro_status: Label
var lbl_micro_rooms: Label
var lbl_micro_appeal: Label
var lbl_micro_stock: Label
var lbl_micro_income: Label
var lbl_micro_visitors: Label
var lbl_micro_note: Label
# T-086: trade panel for market buy/sell and caravan import/export.
var trade_panel: PanelContainer
var trade_open: bool = false
var lbl_trade_market: Label
var lbl_trade_caravan: Label
var lbl_trade_status: Label
# T-068: daily event log panel.
var event_log_panel: PanelContainer
var event_log_open: bool = false
var event_log_box: VBoxContainer
var _day_log_sig: String = ""
# T-067: demolish buildings from the building info panel with a confirm click.
var btn_demolish: Button
var btn_demolish_cancel: Button
var _pending_demolish_cell: Vector2i = Vector2i(-1, -1)

const HELP_LINES := [
	"Help (F10 to close)",
	"Move the map: WASD or arrow keys",
	"Zoom: mouse wheel, + or -",
	"Pan the view: right or middle mouse drag",
	"Turn the view 45 degrees: Q or E",
	"Pause: P or Space",
	"Auto-pause on new alert: F7",
	"Speed: 1, 2 or 4",
	"Build: I inn, V tavern, M market, H housing, G farm, L counting house, J courthouse",
	"More keys: Town Hall and Brewery are in the Buildings menu",
	"Actions: O restock inn, C sell produce, U curfew, B budget, T tech, K sound",
	"Trade: F6 opens buy, sell, import and export",
	"Cancel build: Esc",
	"View inside inn: point at the inn, Enter (Esc returns to town)",
	"Demolish: hover a building and click Demolish twice to confirm",
	"Save or load: F5",
	"Daily log: F9",
	"Help: F10",
	"Dashboard: F2 (sound, trade and court status)",
	"Developer tools: F1 debug, F2 dashboard, F3 god mode, F4 grant money in god mode",
]

const BUILD_TOOLTIPS := {
	"inn": "Houses visitors and earns coins. Upgrade rooms and appeal.",
	"tavern": "Sells ale to visitors.",
	"market": "Buys and sells goods; trade hub.",
	"housing": "Homes for residents.",
	"farm": "Grows grain.",
	"counting_house": "Collects taxes.",
	"courthouse": "Lowers crime.",
	"town_hall": "Town center; required for new residents.",
	"brewery": "Turns grain into ale.",
}

const BUILD_NAMES := {
	"inn": "Inn",
	"tavern": "Tavern",
	"market": "Market",
	"housing": "Housing",
	"farm": "Farm",
	"counting_house": "Counting House",
	"courthouse": "Courthouse",
	"town_hall": "Town Hall",
	"brewery": "Brewery",
}

func _ready() -> void:
	_main = get_parent()
	# T-060: small top bar: Money, Day and time, Speed, Population, Happiness.
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 32
	add_child(top_bar)

	lbl_money = _make_label("Money: 0")
	lbl_money.tooltip_text = "Coins you have. Earned from visitors, taxes and sales."
	lbl_goal = _make_label("Goal: 10 pop, 500 coins")
	lbl_goal.tooltip_text = "Current goal: reach 10 population and 500 coins."
	lbl_goal.anchor_left = 0.5
	lbl_goal.anchor_right = 0.5
	lbl_goal.offset_top = 32.0
	lbl_goal.offset_bottom = 52.0
	lbl_goal.offset_left = -140.0
	lbl_goal.offset_right = 140.0
	lbl_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_pop = _make_label("Population: 0")
	lbl_pop.tooltip_text = "Number of residents living in the town."
	lbl_happy = _make_label("Happiness: 0")
	lbl_happy.tooltip_text = "Average happiness (0 to 100). Higher means more visitors."
	lbl_date = _make_label("Day 1, 08:00")
	lbl_date.tooltip_text = "Current in-game day and time."
	lbl_speed = _make_label("Speed: 1x")
	lbl_speed.tooltip_text = "Game speed. Change with 1, 2, 4 or the Speed buttons."
	for l in [lbl_money, lbl_date, lbl_speed, lbl_pop, lbl_happy]:
		top_bar.add_child(l)
	# T-056: font size toggle.
	var btn_font := Button.new()
	btn_font.text = "Font 100%"
	btn_font.tooltip_text = "Change UI font size."
	btn_font.pressed.connect(_on_font_pressed)
	top_bar.add_child(btn_font)
	add_child(lbl_goal)

	# T-047: stock display for each good (below the top bar).
	# T-079: keep it clear of the centered goal label.
	lbl_stock = _make_label("Stock: ale 0, food 0, grain 0")
	lbl_stock.tooltip_text = "Town stock of goods: ale, food, grain."
	lbl_stock.anchor_left = 0.5
	lbl_stock.anchor_right = 0.5
	lbl_stock.offset_top = 32.0
	lbl_stock.offset_bottom = 52.0
	lbl_stock.offset_left = 140.0
	lbl_stock.offset_right = 400.0
	lbl_stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(lbl_stock)

	# Budget view: toggled with B (D-008).
	budget_panel = PanelContainer.new()
	budget_panel.name = "BudgetPanel"
	budget_panel.anchor_left = 1.0
	budget_panel.anchor_right = 1.0
	budget_panel.offset_left = -220.0
	budget_panel.offset_top = 40.0
	budget_panel.offset_right = -8.0
	budget_panel.offset_bottom = 150.0
	budget_panel.visible = false
	add_child(budget_panel)
	var budget_box := VBoxContainer.new()
	budget_panel.add_child(budget_box)
	budget_box.add_child(_make_label("Budget (B)"))
	lbl_budget_income = _make_label("Income: 0")
	lbl_budget_income.tooltip_text = "Total income so far."
	lbl_budget_expenses = _make_label("Expenses: 0")
	lbl_budget_expenses.tooltip_text = "Total expenses so far."
	lbl_budget_net = _make_label("Net: 0")
	lbl_budget_net.tooltip_text = "Income minus expenses."
	for l in [lbl_budget_income, lbl_budget_expenses, lbl_budget_net]:
		budget_box.add_child(l)

	# Tech panel: toggled with T (T-008). One row per tech with a Research button.
	tech_panel = PanelContainer.new()
	tech_panel.name = "TechPanel"
	tech_panel.offset_left = 224.0
	tech_panel.offset_top = 40.0
	tech_panel.offset_right = 784.0
	tech_panel.offset_bottom = 600.0
	tech_panel.visible = false
	add_child(tech_panel)
	# T-079: scroll the tech list so all 20 rows fit.
	var tech_scroll := ScrollContainer.new()
	tech_scroll.name = "TechScroll"
	tech_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tech_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tech_panel.add_child(tech_scroll)
	var tech_box := VBoxContainer.new()
	tech_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tech_scroll.add_child(tech_box)
	tech_box.add_child(_make_label("Techs (T)"))
	for tech_id in _main.get_techs().keys():
		var row := HBoxContainer.new()
		var lbl := _make_label("")
		lbl.custom_minimum_size = Vector2(420, 0)
		var btn := Button.new()
		btn.text = "Research"
		btn.pressed.connect(_on_research_pressed.bind(tech_id))
		row.add_child(lbl)
		row.add_child(btn)
		tech_box.add_child(row)
		lbl_techs[tech_id] = lbl
		btn_techs[tech_id] = btn

	# Build menu: left panel listing buildings (playability slice 1).
	build_menu = PanelContainer.new()
	build_menu.name = "BuildMenu"
	build_menu.offset_left = 8.0
	build_menu.offset_top = 72.0
	build_menu.offset_right = 214.0
	build_menu.offset_bottom = 680.0
	add_child(build_menu)
	# T-089: collapsible build/actions menu toggle.
	btn_toggle_build = Button.new()
	btn_toggle_build.name = "ToggleBuildMenu"
	btn_toggle_build.text = "Hide Build Menu"
	# Keep the toggle below the top bar (32 px) and above the menu, so it never
	# overlaps the top bar and there is nothing above it that can eat the click.
	btn_toggle_build.offset_left = 8.0
	btn_toggle_build.offset_top = 40.0
	btn_toggle_build.offset_right = 200.0
	btn_toggle_build.offset_bottom = 68.0
	btn_toggle_build.z_index = 5
	btn_toggle_build.pressed.connect(_toggle_build_menu)
	add_child(btn_toggle_build)
	# T-063: split Buildings and Actions into two tabs so Buildings are easy to scan.
	var build_tabs := TabContainer.new()
	build_tabs.name = "BuildTabs"
	build_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	build_menu.add_child(build_tabs)

	# Buildings tab.
	var buildings_scroll := ScrollContainer.new()
	buildings_scroll.name = "Buildings"
	buildings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build_tabs.add_child(buildings_scroll)
	var buildings_box := VBoxContainer.new()
	buildings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buildings_scroll.add_child(buildings_box)
	buildings_box.add_child(_make_label("Buildings"))
	var build_items := [
		["Inn (I)", "inn", _main.INN_COST],
		["Tavern (V)", "tavern", _main.TAVERN_COST],
		["Market (M)", "market", _main.MARKET_COST],
		["Housing (H)", "housing", _main.HOUSING_COST],
		["Farm (G)", "farm", _main.FARM_COST],
		["Counting House (L)", "counting_house", _main.COUNTING_HOUSE_COST],
		["Courthouse (J)", "courthouse", _main.COURTHOUSE_COST],
		["Town Hall", "town_hall", _main.TOWN_HALL_COST],
		["Brewery", "brewery", _main.BREWERY_COST],
	]
	for item in build_items:
		var btn := Button.new()
		btn.text = "%s - %d" % [item[0], item[2]]
		var btype: String = item[1]
		btn.tooltip_text = str(BUILD_TOOLTIPS.get(btype, ""))
		# T-050: consistent building icon on each build button.
		var icon_path: String = "res://assets/sprites/%s.png" % btype
		if not ResourceLoader.exists(icon_path):
			icon_path = "res://assets/icon.svg"
		var tex: Texture2D = load(icon_path) as Texture2D
		if tex != null:
			btn.icon = tex
		btn.pressed.connect(func():
			if _main != null:
				_main.build_mode = btype
		)
		buildings_box.add_child(btn)

	# Actions tab.
	var actions_scroll := ScrollContainer.new()
	actions_scroll.name = "Actions"
	actions_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build_tabs.add_child(actions_scroll)
	var actions_box := VBoxContainer.new()
	actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_scroll.add_child(actions_box)
	actions_box.add_child(_make_label("Actions"))
	actions_box.add_child(_make_label("-- Economy --"))
	var btn_restock := Button.new()
	btn_restock.text = "Restock Inn (O)"
	btn_restock.pressed.connect(func():
		if _main != null and _main.has_method("restock_inn"):
			_main.restock_inn()
			# T-090: a refused restock now says why, instead of doing nothing.
			if _main.has_method("get_restock_message"):
				show_action_note(str(_main.get_restock_message()))
	)
	actions_box.add_child(btn_restock)
	actions_box.add_child(_make_label("-- Inn --"))
	# Inn upgrade (T-029): town-wide level from the Actions tab.
	lbl_inn_level = _make_label("Inn level: 1")
	lbl_inn_level.name = "InnLevel"
	lbl_inn_level.tooltip_text = "Current inn level."
	actions_box.add_child(lbl_inn_level)
	btn_inn_upgrade = Button.new()
	btn_inn_upgrade.name = "InnUpgrade"
	btn_inn_upgrade.text = "Upgrade Inn - 100"
	btn_inn_upgrade.pressed.connect(func():
		if _main != null and _main.has_method("upgrade_inn"):
			_main.upgrade_inn()
	)
	actions_box.add_child(btn_inn_upgrade)
	# Inn rework v2 (T-044): rooms, occupancy, appeal, add room.
	lbl_inn_rooms = _make_label("Inn rooms: 2")
	lbl_inn_rooms.name = "InnRooms"
	lbl_inn_rooms.tooltip_text = "Rooms and occupied beds."
	actions_box.add_child(lbl_inn_rooms)
	btn_add_room = Button.new()
	btn_add_room.name = "InnAddRoom"
	btn_add_room.text = "Add Room - 50"
	btn_add_room.pressed.connect(func():
		if _main != null and _main.has_method("add_inn_room"):
			_main.add_inn_room()
	)
	actions_box.add_child(btn_add_room)
	lbl_inn_occupied = _make_label("Occupied: 0")
	lbl_inn_occupied.name = "InnOccupied"
	lbl_inn_occupied.tooltip_text = "Occupied beds."
	actions_box.add_child(lbl_inn_occupied)
	lbl_inn_appeal = _make_label("Appeal: 1.0")
	lbl_inn_appeal.name = "InnAppeal"
	lbl_inn_appeal.tooltip_text = "Inn appeal; higher draws more visitors."
	actions_box.add_child(lbl_inn_appeal)
	actions_box.add_child(_make_label("-- Town --"))
	var btn_sell := Button.new()
	btn_sell.text = "Sell Produce (C)"
	btn_sell.pressed.connect(func():
		if _main != null and _main.has_method("sell_produce"):
			_main.sell_produce(1)
	)
	actions_box.add_child(btn_sell)
	var btn_curfew := Button.new()
	btn_curfew.text = "Toggle Curfew (U)"
	btn_curfew.pressed.connect(func():
		if _main != null and _main.has_method("toggle_curfew"):
			_main.toggle_curfew()
	)
	actions_box.add_child(btn_curfew)
	var btn_pause := Button.new()
	btn_pause.text = "Pause (P)"
	btn_pause.pressed.connect(func():
		if _main != null and _main.has_method("toggle_pause"):
			_main.toggle_pause()
	)
	actions_box.add_child(btn_pause)
	btn_auto_pause = Button.new()
	btn_auto_pause.text = "Auto-pause: on (F7)"
	btn_auto_pause.pressed.connect(func():
		auto_pause_enabled = not auto_pause_enabled
		btn_auto_pause.text = "Auto-pause: %s (F7)" % ("on" if auto_pause_enabled else "off")
		if not auto_pause_enabled and lbl_alerts != null:
			lbl_alerts.modulate = Color.WHITE
	)
	actions_box.add_child(btn_auto_pause)
	actions_box.add_child(_make_label("-- Speed --"))
	for spd in [1.0, 2.0, 4.0]:
		var btn_spd := Button.new()
		btn_spd.text = "Speed %s" % str(int(spd))
		var s: float = spd
		btn_spd.pressed.connect(func():
			if _main != null and _main.has_method("set_game_speed"):
				_main.set_game_speed(s)
		)
		actions_box.add_child(btn_spd)
	var btn_sound := Button.new()
	btn_sound.text = "Sound (K)"
	btn_sound.pressed.connect(func():
		if _main != null and _main.has_method("toggle_audio"):
			_main.toggle_audio()
			if lbl_sound != null:
				lbl_sound.text = "Sound: %s (K)" % ("on" if _main.audio_enabled else "off")
	)
	actions_box.add_child(btn_sound)
	var btn_budget := Button.new()
	btn_budget.text = "Budget (B)"
	btn_budget.pressed.connect(func():
		toggle_budget()
	)
	actions_box.add_child(btn_budget)
	var btn_tech := Button.new()
	btn_tech.text = "Tech (T)"
	btn_tech.pressed.connect(func():
		toggle_tech()
	)
	actions_box.add_child(btn_tech)
	var btn_help := Button.new()
	btn_help.text = "Help (F10)"
	btn_help.pressed.connect(func():
		toggle_help()
	)
	actions_box.add_child(btn_help)
	# T-086: trade and market panel.
	var btn_trade := Button.new()
	btn_trade.text = "Trade (F6)"
	btn_trade.pressed.connect(func():
		toggle_trade_panel()
	)
	actions_box.add_child(btn_trade)
	# T-068: daily event log panel.
	var btn_event_log := Button.new()
	btn_event_log.text = "Event Log (F9)"
	btn_event_log.pressed.connect(func():
		toggle_event_log()
	)
	actions_box.add_child(btn_event_log)
	# T-046: skip the onboarding tutorial.
	var btn_skip_tut := Button.new()
	btn_skip_tut.text = "Skip Tutorial"
	btn_skip_tut.pressed.connect(func():
		if _main != null and _main.has_method("skip_tutorial"):
			_main.skip_tutorial()
	)
	actions_box.add_child(btn_skip_tut)
	# T-075: view inside the hovered building (inn only in this slice).
	var btn_view_inside := Button.new()
	btn_view_inside.text = "View Inside (Enter)"
	btn_view_inside.name = "ViewInside"
	btn_view_inside.pressed.connect(func():
		if _main != null and _main.has_method("view_inside_hovered"):
			_main.view_inside_hovered()
	)
	actions_box.add_child(btn_view_inside)
	# T-061: toggle weather for testing flow factors.
	var btn_weather := Button.new()
	btn_weather.text = "Toggle Weather"
	btn_weather.pressed.connect(func():
		if _main != null and _main.has_method("set_weather") and _main.has_method("get_weather"):
			_main.set_weather("rain" if _main.get_weather() == "clear" else "clear")
	)
	actions_box.add_child(btn_weather)

	# T-060: build prompt above the tutorial hint. Shows what will be placed.
	lbl_build = _make_label("")
	lbl_build.name = "BuildPrompt"
	lbl_build.anchor_top = 1.0
	lbl_build.anchor_bottom = 1.0
	lbl_build.offset_top = -96.0
	lbl_build.offset_bottom = -64.0
	lbl_build.offset_left = 224.0
	lbl_build.custom_minimum_size = Vector2(700, 0)
	add_child(lbl_build)

	# T-060: Help panel, toggled with F10 or the Help button.
	help_panel = PanelContainer.new()
	help_panel.name = "HelpPanel"
	help_panel.offset_left = 224.0
	help_panel.offset_top = 40.0
	help_panel.offset_right = 900.0
	help_panel.offset_bottom = 380.0
	help_panel.visible = false
	add_child(help_panel)
	var help_box := VBoxContainer.new()
	help_panel.add_child(help_box)
	lbl_help = _make_label("")
	help_box.add_child(lbl_help)

	# T-048: save and load panel, toggled with F5.
	save_panel = PanelContainer.new()
	save_panel.name = "SaveLoadPanel"
	save_panel.offset_left = 224.0
	save_panel.offset_top = 40.0
	save_panel.offset_right = 820.0
	save_panel.offset_bottom = 280.0
	save_panel.visible = false
	add_child(save_panel)
	var save_box := VBoxContainer.new()
	save_panel.add_child(save_box)
	save_box.add_child(_make_label("Save and Load (F5 to close)"))
	var slot_count48: int = 3
	if _main != null and _main.has_method("get_save_slot_count"):
		slot_count48 = int(_main.get_save_slot_count())
	for si in range(slot_count48):
		var slot_i: int = si
		var save_row := HBoxContainer.new()
		save_box.add_child(save_row)
		var slot_lbl := _make_label("Slot %d: Empty" % (slot_i + 1))
		slot_lbl.name = "SaveSlot%d" % (slot_i + 1)
		slot_lbl.custom_minimum_size = Vector2(360, 0)
		save_row.add_child(slot_lbl)
		save_slot_labels.append(slot_lbl)
		var btn_save_slot := Button.new()
		btn_save_slot.name = "SaveSlot%dButton" % (slot_i + 1)
		btn_save_slot.text = "Save"
		btn_save_slot.pressed.connect(func():
			save_to_slot(slot_i)
		)
		save_row.add_child(btn_save_slot)
		var btn_load_slot := Button.new()
		btn_load_slot.name = "LoadSlot%dButton" % (slot_i + 1)
		btn_load_slot.text = "Load"
		btn_load_slot.pressed.connect(func():
			load_from_slot(slot_i)
		)
		save_row.add_child(btn_load_slot)
	lbl_save_error = _make_label("")
	lbl_save_error.name = "SaveError"
	save_box.add_child(lbl_save_error)
	# T-084: short note on what happens to moving people on load.
	var lbl_save_note := _make_label("Note: passerbys reset on load; residents are restored.")
	lbl_save_note.name = "SaveNote"
	save_box.add_child(lbl_save_note)

	# T-060: hover info for a building under the mouse (follows cursor).
	lbl_hover = _make_label("")
	lbl_hover.name = "HoverInfo"
	lbl_hover.anchor_left = 0.0
	lbl_hover.anchor_right = 0.0
	lbl_hover.offset_left = 0.0
	lbl_hover.offset_top = 0.0
	lbl_hover.offset_right = 360.0
	lbl_hover.offset_bottom = 72.0
	lbl_hover.visible = false
	add_child(lbl_hover)
	# T-077: reason line for invalid placement (follows cursor).
	lbl_build_reason = _make_label("")
	lbl_build_reason.name = "BuildReason"
	lbl_build_reason.anchor_left = 0.0
	lbl_build_reason.anchor_right = 0.0
	lbl_build_reason.offset_left = 0.0
	lbl_build_reason.offset_top = 0.0
	lbl_build_reason.offset_right = 260.0
	lbl_build_reason.offset_bottom = 24.0
	lbl_build_reason.visible = false
	add_child(lbl_build_reason)

	# Tutorial hint above alerts.
	lbl_hint = _make_label("Tutorial: place an inn (I) to attract passerbys.")
	lbl_hint.tooltip_text = "Tutorial hint."
	lbl_hint.name = "TutorialHint"
	# Move tutorial hint to the bottom-right to avoid the build menu and placement text.
	lbl_hint.anchor_left = 1.0
	lbl_hint.anchor_right = 1.0
	lbl_hint.anchor_top = 1.0
	lbl_hint.anchor_bottom = 1.0
	lbl_hint.offset_left = -720.0
	lbl_hint.offset_right = -8.0
	lbl_hint.offset_top = -64.0
	lbl_hint.offset_bottom = -32.0
	lbl_hint.custom_minimum_size = Vector2(700, 0)
	lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(lbl_hint)

	# T-060: sound, trade and court status live in the dashboard, not the top bar.
	lbl_sound = _make_label("Sound: on (K)")
	lbl_trade = _make_label("Trade: caravan away")
	lbl_court = _make_label("Court: 0, crime 0, curfew off (U)")

	# Debug overlay label (developer tools, T-020). Visible only when debug mode is on.
	debug_overlay = _make_label("Debug: off")
	debug_overlay.name = "DebugOverlay"
	debug_overlay.visible = false
	debug_overlay.anchor_top = 0.0
	debug_overlay.anchor_bottom = 0.0
	debug_overlay.offset_top = 36.0
	debug_overlay.offset_left = 8.0
	debug_overlay.custom_minimum_size = Vector2(900, 0)
	add_child(debug_overlay)

	# Dashboard panel (developer tools, T-020). Live numbers.
	dashboard_panel = PanelContainer.new()
	dashboard_panel.name = "DashboardPanel"
	dashboard_panel.anchor_left = 1.0
	dashboard_panel.anchor_right = 1.0
	dashboard_panel.offset_left = -260.0
	dashboard_panel.offset_top = 120.0
	dashboard_panel.offset_right = -8.0
	dashboard_panel.offset_bottom = 420.0
	dashboard_panel.visible = false
	add_child(dashboard_panel)
	var dash_box := VBoxContainer.new()
	dashboard_panel.add_child(dash_box)
	dash_box.add_child(_make_label("Info (F2)"))
	lbl_dash_money = _make_label("Money: 0")
	lbl_dash_money.tooltip_text = "Coins you have."
	lbl_dash_income = _make_label("Income: 0")
	lbl_dash_income.tooltip_text = "Total income so far."
	lbl_dash_passerbys = _make_label("Passerbys: 0")
	lbl_dash_passerbys.tooltip_text = "Visitors walking through the town."
	lbl_dash_pop = _make_label("Population: 0")
	lbl_dash_pop.tooltip_text = "Number of residents."
	lbl_dash_spawn = _make_label("Spawn: 5.0s")
	lbl_dash_spawn.tooltip_text = "Time until the next passerby spawns."
	for l in [lbl_dash_money, lbl_dash_income, lbl_dash_passerbys, lbl_dash_pop, lbl_dash_spawn, lbl_sound, lbl_trade, lbl_court]:
		dash_box.add_child(l)

	# Alert bar at the bottom.
	lbl_alerts = _make_label("Alerts: none")
	lbl_alerts.tooltip_text = "Alerts about stock, roads and services."
	# T-053: show unmet resident needs.
	lbl_needs = _make_label("Needs: 0 unmet")
	lbl_needs.tooltip_text = "Houses without food or drink this cycle."
	lbl_alerts.anchor_top = 1.0
	lbl_alerts.anchor_bottom = 1.0
	lbl_alerts.offset_top = -32.0
	lbl_alerts.offset_bottom = 0.0
	lbl_alerts.offset_left = 8.0
	lbl_alerts.custom_minimum_size = Vector2(400, 0)
	# T-079: wrap alerts so they stay on screen.
	lbl_alerts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_alerts.clip_text = true
	add_child(lbl_alerts)

	# T-075: micro view panel for the inn. Shown instead of the macro panels.
	micro_panel = PanelContainer.new()
	micro_panel.name = "MicroPanel"
	micro_panel.offset_left = 8.0
	micro_panel.offset_top = 40.0
	micro_panel.offset_right = 424.0
	micro_panel.offset_bottom = 300.0
	micro_panel.visible = false
	add_child(micro_panel)
	var micro_box := VBoxContainer.new()
	micro_panel.add_child(micro_box)
	lbl_micro_title = _make_label("Inn")
	lbl_micro_title.name = "MicroTitle"
	lbl_micro_status = _make_label("Level 1")
	lbl_micro_status.name = "MicroStatus"
	lbl_micro_rooms = _make_label("Rooms: 0, occupied beds: 0")
	lbl_micro_rooms.name = "MicroRooms"
	lbl_micro_appeal = _make_label("Appeal: 1.0")
	lbl_micro_appeal.name = "MicroAppeal"
	lbl_micro_stock = _make_label("Stock: ale 0, food 0")
	lbl_micro_stock.name = "MicroStock"
	lbl_micro_income = _make_label("Income per visit: 0")
	lbl_micro_income.name = "MicroIncome"
	lbl_micro_visitors = _make_label("Visitors: 0")
	lbl_micro_visitors.name = "MicroVisitors"
	var btn_back_town := Button.new()
	btn_back_town.name = "BackToTown"
	btn_back_town.text = "Back to town (Esc)"
	btn_back_town.pressed.connect(func():
		if _main != null and _main.has_method("exit_micro_view"):
			_main.exit_micro_view()
	)
	for ml in [lbl_micro_title, lbl_micro_status, lbl_micro_rooms, lbl_micro_appeal, lbl_micro_stock, lbl_micro_income, lbl_micro_visitors]:
		micro_box.add_child(ml)
	micro_box.add_child(btn_back_town)

	# T-076/T-078: building info panel (shown on hover).
	context_panel = PanelContainer.new()
	context_panel.name = "ContextPanel"
	# T-090: the info panel sits right of the build menu, below the goal panel.
	context_panel.offset_left = 224.0
	context_panel.offset_top = 160.0
	context_panel.offset_right = 536.0
	context_panel.offset_bottom = 400.0
	context_panel.visible = false
	add_child(context_panel)
	info_panel = context_panel
	hover_panel = context_panel
	var ctx_box := VBoxContainer.new()
	context_panel.add_child(ctx_box)
	lbl_context_title = _make_label("")
	lbl_context_title.name = "ContextTitle"
	lbl_context_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctx_box.add_child(lbl_context_title)
	lbl_context_info = _make_label("")
	lbl_context_info.name = "ContextInfo"
	lbl_context_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_context_info.custom_minimum_size = Vector2(300, 0)
	ctx_box.add_child(lbl_context_info)
	lbl_info_hint = _make_label("Press Enter to view inside.")
	lbl_info_hint.name = "InfoHint"
	lbl_info_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctx_box.add_child(lbl_info_hint)
	# T-067: demolish button; the first click arms it, the second click confirms.
	var ctx_actions := HBoxContainer.new()
	ctx_actions.name = "ContextActions"
	ctx_box.add_child(ctx_actions)
	btn_demolish = Button.new()
	btn_demolish.name = "DemolishButton"
	btn_demolish.text = "Demolish"
	btn_demolish.pressed.connect(_on_demolish_pressed)
	ctx_actions.add_child(btn_demolish)
	btn_demolish_cancel = Button.new()
	btn_demolish_cancel.name = "DemolishCancel"
	btn_demolish_cancel.text = "Cancel"
	btn_demolish_cancel.visible = false
	btn_demolish_cancel.pressed.connect(_cancel_demolish)
	ctx_actions.add_child(btn_demolish_cancel)

	# T-086: trade panel for market and caravan trade.
	trade_panel = PanelContainer.new()
	trade_panel.name = "TradePanel"
	trade_panel.offset_left = 224.0
	trade_panel.offset_top = 40.0
	trade_panel.offset_right = 700.0
	trade_panel.offset_bottom = 380.0
	trade_panel.visible = false
	add_child(trade_panel)
	var trade_box := VBoxContainer.new()
	trade_panel.add_child(trade_box)
	trade_box.add_child(_make_label("Trade (F6 to close)"))
	lbl_trade_market = _make_label("Market stock: ale 0, food 0")
	lbl_trade_market.name = "TradeMarketStock"
	trade_box.add_child(lbl_trade_market)
	var trade_market_row := HBoxContainer.new()
	trade_box.add_child(trade_market_row)
	for item in [["Buy Ale", "buy_ale"], ["Buy Food", "buy_food"], ["Sell Ale", "sell_ale"], ["Sell Food", "sell_food"]]:
		var tb := Button.new()
		tb.text = item[0]
		tb.name = item[1]
		var action: String = item[1]
		tb.pressed.connect(func():
			_do_trade(action, 1)
		)
		trade_market_row.add_child(tb)
	lbl_trade_caravan = _make_label("Caravan: away")
	lbl_trade_caravan.name = "TradeCaravan"
	lbl_trade_caravan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_trade_caravan.custom_minimum_size = Vector2(440, 0)
	trade_box.add_child(lbl_trade_caravan)
	var trade_caravan_row := HBoxContainer.new()
	trade_box.add_child(trade_caravan_row)
	for item in [["Import Ale", "import_ale"], ["Import Food", "import_food"], ["Export Ale", "export_ale"], ["Export Food", "export_food"]]:
		var cb := Button.new()
		cb.text = item[0]
		cb.name = item[1]
		var action2: String = item[1]
		cb.pressed.connect(func():
			_do_trade(action2, 1)
		)
		trade_caravan_row.add_child(cb)
	lbl_trade_status = _make_label("Choose a trade action.")
	lbl_trade_status.name = "TradeStatus"
	lbl_trade_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_trade_status.custom_minimum_size = Vector2(440, 0)
	trade_box.add_child(lbl_trade_status)

	# T-068: daily event log panel.
	event_log_panel = PanelContainer.new()
	event_log_panel.name = "EventLogPanel"
	event_log_panel.offset_left = 224.0
	event_log_panel.offset_top = 40.0
	event_log_panel.offset_right = 760.0
	event_log_panel.offset_bottom = 520.0
	event_log_panel.visible = false
	add_child(event_log_panel)
	var log_scroll := ScrollContainer.new()
	log_scroll.name = "EventLogScroll"
	log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	event_log_panel.add_child(log_scroll)
	event_log_box = VBoxContainer.new()
	event_log_box.name = "EventLogBox"
	event_log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_scroll.add_child(event_log_box)

	# T-082: goal and next-step panel.
	goal_panel = PanelContainer.new()
	goal_panel.name = "GoalPanel"
	# T-090: the goal and next-step panel sits right of the build menu, not on it.
	goal_panel.offset_left = 224.0
	goal_panel.offset_top = 40.0
	goal_panel.offset_right = 536.0
	goal_panel.offset_bottom = 150.0
	goal_panel.visible = true
	add_child(goal_panel)
	var goal_box := VBoxContainer.new()
	goal_panel.add_child(goal_box)
	lbl_next_step = _make_label("")
	lbl_next_step.name = "NextStep"
	lbl_next_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_box.add_child(lbl_next_step)
	lbl_next_action = lbl_next_step

	# T-052: advisor quest panel (right side to avoid the build menu).
	advisor_panel = PanelContainer.new()
	advisor_panel.name = "AdvisorPanel"
	advisor_panel.anchor_left = 1.0
	advisor_panel.anchor_right = 1.0
	advisor_panel.offset_left = -328.0
	advisor_panel.offset_top = 40.0
	advisor_panel.offset_right = -8.0
	advisor_panel.offset_bottom = 120.0
	advisor_panel.visible = true
	add_child(advisor_panel)
	var adv_box := VBoxContainer.new()
	advisor_panel.add_child(adv_box)
	lbl_quest = _make_label("")
	lbl_quest.name = "QuestLabel"
	lbl_quest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_quest.custom_minimum_size = Vector2(300, 0)
	adv_box.add_child(lbl_quest)

	# T-075: short note when a building has nothing inside (or only the inn is ready).
	lbl_micro_note = _make_label("")
	lbl_micro_note.name = "MicroNote"
	lbl_micro_note.offset_top = 56.0
	lbl_micro_note.offset_bottom = 76.0
	lbl_micro_note.offset_left = 224.0
	lbl_micro_note.custom_minimum_size = Vector2(700, 0)
	add_child(lbl_micro_note)

func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(120, 0)
	return l

func _on_font_pressed() -> void:
	font_scale_index = (font_scale_index + 1) % FONT_SCALES.size()
	_apply_font_scale()
	# update button text
	for c in get_children():
		if c is HBoxContainer and c.name == "TopBar":
			for b in c.get_children():
				if b is Button and str(b.text).begins_with("Font"):
					b.text = "Font %d%%" % int(FONT_SCALES[font_scale_index] * 100)

func _apply_font_scale() -> void:
	var t := Theme.new()
	t.default_font_size = int(16 * FONT_SCALES[font_scale_index])
	# A CanvasLayer has no theme, so put the theme on each Control child. The
	# theme then reaches every label and panel below it.
	for c in get_children():
		if c is Control:
			c.theme = t

func _toggle_build_menu() -> void:
	if build_menu == null:
		return
	build_menu.visible = not build_menu.visible
	if btn_toggle_build != null:
		btn_toggle_build.text = "Show Build Menu" if not build_menu.visible else "Hide Build Menu"

func get_help_text() -> String:
	return "\n".join(HELP_LINES)

func toggle_help() -> void:
	help_open = not help_open
	if help_panel != null:
		help_panel.visible = help_open
	if lbl_help != null:
		lbl_help.text = get_help_text()
	# T-079: opening one panel closes the others that share its space.
	if help_open:
		for other in [save_panel, tech_panel, budget_panel, dashboard_panel, trade_panel, event_log_panel]:
			if other != null:
				other.visible = false
		save_open = false
		tech_open = false
		budget_open = false
		dashboard_open = false
		trade_open = false
		event_log_open = false

func toggle_save_panel() -> void:
	save_open = not save_open
	if save_panel != null:
		save_panel.visible = save_open
	if save_open:
		# T-079: close the other panels that share the space.
		for other in [help_panel, tech_panel, budget_panel, dashboard_panel, trade_panel, event_log_panel]:
			if other != null:
				other.visible = false
		help_open = false
		tech_open = false
		budget_open = false
		dashboard_open = false
		trade_open = false
		event_log_open = false
		_refresh_save_panel()

func _refresh_save_panel() -> void:
	if _main == null or not _main.has_method("get_slot_info"):
		return
	for i in range(save_slot_labels.size()):
		var lab: Label = save_slot_labels[i]
		var info: Dictionary = _main.get_slot_info(i)
		if not bool(info.get("exists", false)):
			_set_text(lab, "Slot %d: Empty" % (i + 1))
		elif not bool(info.get("valid", false)):
			_set_text(lab, "Slot %d: Broken save" % (i + 1))
		else:
			_set_text(lab, "Slot %d: Day %d, Money %d, Population %d" % [i + 1, int(info.get("day", 1)), int(info.get("money", 0)), int(info.get("population", 0))])

func save_to_slot(slot: int) -> bool:
	if _main == null or not _main.has_method("save_game"):
		return false
	var ok: bool = _main.save_game(slot)
	_refresh_save_panel()
	if lbl_save_error != null:
		lbl_save_error.text = "" if ok else "Could not save to slot %d." % (slot + 1)
	return ok

func load_from_slot(slot: int) -> bool:
	if _main == null or not _main.has_method("load_game"):
		return false
	var ok: bool = _main.load_game(slot)
	_refresh_save_panel()
	if lbl_save_error != null:
		if ok:
			lbl_save_error.text = ""
		else:
			var err: String = ""
			if "last_load_error" in _main:
				err = str(_main.last_load_error)
			if err == "":
				err = "Could not load slot %d." % (slot + 1)
			lbl_save_error.text = err
	return ok

func get_build_prompt_text() -> String:
	if _main == null:
		return ""
	var bm: String = str(_main.build_mode)
	if bm == "":
		return ""
	var nm: String = str(BUILD_NAMES.get(bm, bm.capitalize()))
	return "Placing %s - click a tile, Esc to cancel" % nm

func show_action_note(text: String) -> void:
	_action_note = text
	_action_note_timer = 6.0

func get_action_note() -> String:
	return _action_note

func get_person_hover_info(cell: Vector2i) -> String:
	if _main == null or not _main.has_method("get_person_info_for_cell"):
		return ""
	return str(_main.get_person_info_for_cell(cell))

func get_hover_info(cell: Vector2i) -> String:
	if _grid == null or _main == null:
		return ""
	if not ("buildings" in _grid):
		return ""
	var b: Dictionary = _grid.buildings
	if not b.has(cell):
		return ""
	var btype: String = str(b[cell])
	match btype:
		"inn":
			var lvl: int = _main.get_inn_level_for(cell)
			var rooms: int = _main.get_inn_rooms_for(cell)
			var occ: int = _main.get_inn_occupied_for(cell)
			var appeal: float = _main.get_inn_appeal_for(cell)
			return "Inn (%d,%d) - level %d, rooms %d/%d, appeal %.1f (stock: ale %d, food %d)" % [cell.x, cell.y, lvl, occ, rooms, appeal, _main.economy.get_building_stock(cell, "ale"), _main.economy.get_building_stock(cell, "food")]
		"tavern":
			var ti: int = int(_main.get_tavern_income()) if _main.has_method("get_tavern_income") else 0
			return "Tavern (%d,%d) - sells ale; a visit pays %d (stock: ale %d, food %d)" % [cell.x, cell.y, ti, _main.economy.get_building_stock(cell, "ale"), _main.economy.get_building_stock(cell, "food")]
		"market":
			var mi: int = int(_main.get_market_income()) if _main.has_method("get_market_income") else 0
			return "Market (%d,%d) - sells goods; a visit pays %d (stock: ale %d, food %d, grain %d)" % [cell.x, cell.y, mi, _main.economy.get_building_stock(cell, "ale"), _main.economy.get_building_stock(cell, "food"), _main.economy.get_building_stock(cell, "grain")]
		"housing":
			return "Housing (%d,%d) - homes for residents" % [cell.x, cell.y]
		"farm":
			return "Farm (%d,%d) - grows grain (stock: grain %d)" % [cell.x, cell.y, _main.economy.get_building_stock(cell, "grain")]
		"counting_house":
			return "Counting House (%d,%d) - collects taxes" % [cell.x, cell.y]
		"courthouse":
			return "Courthouse (%d,%d) - lowers crime" % [cell.x, cell.y]
		"town_hall":
			return "Town Hall (%d,%d) - town center" % [cell.x, cell.y]
		"brewery":
			# T-087: say why the brewery has no grain.
			var brew_haul: String = _main.economy.haul_block_reason(cell, "grain")
			var brew_note: String = ""
			if brew_haul == "cart on the way" or brew_haul.find("no road") >= 0:
				brew_note = " (" + brew_haul + ")"
			return "Brewery (%d,%d) - turns grain into ale (stock: grain %d, ale %d)%s" % [cell.x, cell.y, _main.economy.get_building_stock(cell, "grain"), _main.economy.get_building_stock(cell, "ale"), brew_note]
	return "%s (%d,%d)" % [btype.capitalize(), cell.x, cell.y]

func get_alert_text() -> String:
	if lbl_alerts == null:
		return ""
	return lbl_alerts.text

func toggle_budget() -> void:
	budget_open = not budget_open
	if budget_panel != null:
		budget_panel.visible = budget_open
	if budget_open:
		# T-079: close the other panels that share the space.
		for other in [help_panel, save_panel, tech_panel, dashboard_panel, trade_panel, event_log_panel]:
			if other != null:
				other.visible = false
		help_open = false
		save_open = false
		tech_open = false
		dashboard_open = false
		trade_open = false
		event_log_open = false

func toggle_tech() -> void:
	tech_open = not tech_open
	if tech_panel != null:
		tech_panel.visible = tech_open
	if tech_open:
		# T-079: close the other panels that share the space.
		for other in [help_panel, save_panel, budget_panel, dashboard_panel, trade_panel, event_log_panel]:
			if other != null:
				other.visible = false
		help_open = false
		save_open = false
		budget_open = false
		dashboard_open = false
		trade_open = false
		event_log_open = false

func toggle_debug() -> void:
	if _main != null and _main.has_method("toggle_debug"):
		_main.toggle_debug()
	if debug_overlay != null:
		debug_overlay.visible = _main.debug_mode if _main != null else false

func toggle_dashboard() -> void:
	dashboard_open = not dashboard_open
	if dashboard_panel != null:
		dashboard_panel.visible = dashboard_open
	if dashboard_open:
		# T-079: close the other panels that share the space.
		for other in [help_panel, save_panel, tech_panel, budget_panel, trade_panel, event_log_panel]:
			if other != null:
				other.visible = false
		help_open = false
		save_open = false
		tech_open = false
		budget_open = false
		trade_open = false
		event_log_open = false

# T-086: trade panel toggles and actions.
func toggle_trade_panel() -> void:
	trade_open = not trade_open
	if trade_panel != null:
		trade_panel.visible = trade_open
	if trade_open:
		for other in [help_panel, save_panel, tech_panel, budget_panel, dashboard_panel, event_log_panel]:
			if other != null:
				other.visible = false
		help_open = false
		save_open = false
		tech_open = false
		budget_open = false
		dashboard_open = false
		event_log_open = false
		_update_trade_panel()

func _trade_label(action_name: String) -> String:
	match action_name:
		"buy_ale": return "Buy ale"
		"buy_food": return "Buy food"
		"sell_ale": return "Sell ale"
		"sell_food": return "Sell food"
		"import_ale": return "Import ale"
		"import_food": return "Import food"
		"export_ale": return "Export ale"
		"export_food": return "Export food"
	return action_name.capitalize()

func _trade_block_reason(action_name: String) -> String:
	if _main == null:
		return "no town"
	match action_name:
		"buy_ale":
			if _main.money < int(_main.MARKET_BUY_PRICE_ALE):
				return "not enough coins"
			if int(_main.market_ale_stock) < 1:
				return "no market ale stock"
		"buy_food":
			if _main.money < int(_main.MARKET_BUY_PRICE_FOOD):
				return "not enough coins"
			if int(_main.market_food_stock) < 1:
				return "no market food stock"
		"sell_ale":
			if _main.economy.get_good_stock("ale") < 1:
				return "no town ale stock"
		"sell_food":
			if _main.economy.get_good_stock("food") < 1:
				return "no town food stock"
		"import_ale":
			if not _main.is_caravan_present():
				return "no caravan here"
			if _main.money < _main.get_outside_buy_price_ale():
				return "not enough coins"
		"import_food":
			if not _main.is_caravan_present():
				return "no caravan here"
			if _main.money < _main.get_outside_buy_price_food():
				return "not enough coins"
		"export_ale":
			if not _main.is_caravan_present():
				return "no caravan here"
			if int(_main.market_ale_stock) < 1:
				return "no market ale stock"
		"export_food":
			if not _main.is_caravan_present():
				return "no caravan here"
			if int(_main.market_food_stock) < 1:
				return "no market food stock"
	return "requirements not met"

func _do_trade(action_name: String, amount: int = 1) -> bool:
	if _main == null:
		return false
	var ok: bool = false
	match action_name:
		"buy_ale": ok = _main.buy_ale(amount)
		"buy_food": ok = _main.buy_food(amount)
		"sell_ale": ok = _main.sell_ale(amount)
		"sell_food": ok = _main.sell_food(amount)
		"import_ale": ok = _main.import_ale(amount)
		"import_food": ok = _main.import_food(amount)
		"export_ale": ok = _main.export_ale(amount)
		"export_food": ok = _main.export_food(amount)
	if lbl_trade_status != null:
		if ok:
			lbl_trade_status.text = "Done: %s x%d" % [_trade_label(action_name), amount]
		else:
			lbl_trade_status.text = "Cannot %s: %s" % [_trade_label(action_name).to_lower(), _trade_block_reason(action_name)]
	_update_trade_panel()
	return ok

func _update_trade_panel() -> void:
	if _main == null or lbl_trade_market == null:
		return
	var ma: int = int(_main.market_ale_stock)
	var mf: int = int(_main.market_food_stock)
	var ta: int = int(_main.economy.get_good_stock("ale"))
	var tf: int = int(_main.economy.get_good_stock("food"))
	_set_text(lbl_trade_market, "Market stock: ale %d, food %d | Town stock: ale %d, food %d" % [ma, mf, ta, tf])
	var prices: String = "Market prices: buy ale %d, food %d; sell ale %d, food %d" % [int(_main.MARKET_BUY_PRICE_ALE), int(_main.MARKET_BUY_PRICE_FOOD), int(_main.MARKET_SELL_PRICE_ALE), int(_main.MARKET_SELL_PRICE_FOOD)]
	if _main.is_caravan_present():
		_set_text(lbl_trade_caravan, "Caravan here. Import ale %d, food %d; export ale %d, food %d. %s" % [int(_main.get_outside_buy_price_ale()), int(_main.get_outside_buy_price_food()), int(_main.get_outside_sell_price_ale()), int(_main.get_outside_sell_price_food()), prices])
	else:
		_set_text(lbl_trade_caravan, "Caravan away (import and export wait for it). %s" % prices)

# T-068: daily event log panel.
func toggle_event_log() -> void:
	event_log_open = not event_log_open
	if event_log_panel != null:
		event_log_panel.visible = event_log_open
	if event_log_open:
		for other in [help_panel, save_panel, tech_panel, budget_panel, dashboard_panel, trade_panel]:
			if other != null:
				other.visible = false
		help_open = false
		save_open = false
		tech_open = false
		budget_open = false
		dashboard_open = false
		trade_open = false
		_day_log_sig = ""
		_refresh_event_log()

func _refresh_event_log() -> void:
	if event_log_box == null or _main == null or not _main.has_method("get_day_log"):
		return
	var log: Array = _main.get_day_log()
	var parts: Array = ["Event log (F9 to close)"]
	for i in range(log.size() - 1, -1, -1):
		var e: Dictionary = log[i]
		var line: String = "Day %d: income +%d, expenses -%d, net %+d" % [int(e.get("day", 0)), int(e.get("income", 0)), int(e.get("expenses", 0)), int(e.get("net", 0))]
		var evs: Array = e.get("events", [])
		if evs.size() > 0:
			line += " | " + ", ".join(evs)
		parts.append(line)
	if _main.has_method("get_current_day_summary"):
		var summary: Dictionary = _main.get_current_day_summary()
		var today: String = "Today (Day %d so far): income +%d, expenses -%d, net %+d" % [int(summary.get("day", 1)), int(summary.get("income", 0)), int(summary.get("expenses", 0)), int(summary.get("net", 0))]
		var today_evs: Array = summary.get("events", [])
		if today_evs.size() > 0:
			today += " | " + ", ".join(today_evs)
		parts.append(today)
	var sig: String = "\n".join(parts)
	if sig == _day_log_sig:
		return
	_day_log_sig = sig
	for c in event_log_box.get_children():
		c.queue_free()
	for line in parts:
		var lbl := _make_label(str(line))
		lbl.name = "EventLogLine"
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(520, 0)
		event_log_box.add_child(lbl)

# T-067: demolish button handlers.
func _on_demolish_pressed() -> void:
	if _main == null or _grid == null:
		return
	var cell: Vector2i = _last_ctx_cell
	if not _grid.buildings.has(cell):
		return
	if _pending_demolish_cell != cell:
		_pending_demolish_cell = cell
		return
	if _main.has_method("demolish_building"):
		_main.demolish_building(cell)
	_cancel_demolish()

func _cancel_demolish() -> void:
	_pending_demolish_cell = Vector2i(-1, -1)

func toggle_god() -> void:
	if _main != null and _main.has_method("toggle_god"):
		_main.toggle_god()

func _on_research_pressed(tech_id: String) -> void:
	if _main != null and _main.has_method("start_research"):
		_main.start_research(tech_id)

func _tech_status(tech_id: String, tech: Dictionary) -> String:
	if _main.is_researched(tech_id):
		return "Researched"
	if _main.current_research == tech_id:
		return "Researching (%.1f h left)" % _main.research_hours_left
	var req: String = tech.get("requires", "")
	if req != "" and not _main.is_researched(req):
		return "Locked: needs %s" % str(_main.get_techs()[req].get("name", req))
	if _main.money < int(tech.get("cost", 0)):
		return "Not enough money"
	return "Available"

func _unhandled_input(event: InputEvent) -> void:
	# T-079: in the micro view, macro panels must not open over the MicroPanel.
	if _main != null and _main.has_method("is_micro_view") and bool(_main.is_micro_view()):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			toggle_budget()
		elif event.keycode == KEY_T:
			toggle_tech()
		elif event.keycode == KEY_K:
			if _main != null and _main.has_method("toggle_audio"):
				_main.toggle_audio()
				if lbl_sound != null:
					lbl_sound.text = "Sound: %s (K)" % ("on" if _main.audio_enabled else "off")
		elif event.keycode == KEY_F1:
			toggle_debug()
		elif event.keycode == KEY_F2:
			toggle_dashboard()
		elif event.keycode == KEY_F3:
			toggle_god()
		elif event.keycode == KEY_F5:
			toggle_save_panel()
		elif event.keycode == KEY_F6:
			toggle_trade_panel()
		elif event.keycode == KEY_F9:
			toggle_event_log()
		elif event.keycode == KEY_F10:
			toggle_help()
		elif event.keycode == KEY_F7:
			auto_pause_enabled = not auto_pause_enabled
			if btn_auto_pause != null:
				btn_auto_pause.text = "Auto-pause: %s (F7)" % ("on" if auto_pause_enabled else "off")
			if not auto_pause_enabled and lbl_alerts != null:
				lbl_alerts.modulate = Color.WHITE
		elif event.keycode == KEY_F4:
			if _main != null and _main.has_method("grant_money") and _main.is_god_mode():
				_main.grant_money(1000)

# Performance pass (T-033): skip Label.text writes when the text is unchanged,
# so the HUD does not trigger layout work every frame.
func _set_text(label: Label, text: String) -> void:
	if label != null and label.text != text:
		label.text = text

func show_income_at(cell: Vector2i, amount: int) -> void:
	if _grid == null or _main == null or amount <= 0:
		return
	var world_pos := Vector3((cell.x + 0.5) * 64.0, 0.0, (cell.y + 0.5) * 64.0)
	var screen_pos := Vector2(world_pos.x, world_pos.z)
	var cam = _main.get_viewport().get_camera_3d()
	if cam != null:
		screen_pos = cam.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = "+%d" % amount
	lbl.modulate = Color(0.3, 0.9, 0.4, 1.0)
	lbl.position = screen_pos + Vector2(-12.0, -12.0)
	lbl.z_index = 100
	add_child(lbl)
	var tween := create_tween()
	tween.tween_property(lbl, "position:y", lbl.position.y - INCOME_FLOAT_RISE, INCOME_FLOAT_DURATION)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, INCOME_FLOAT_DURATION)
	tween.finished.connect(lbl.queue_free)

func _world_to_screen(world_pos: Vector3) -> Vector2:
	var cam = _main.get_viewport().get_camera_3d()
	if cam == null:
		return Vector2(world_pos.x, world_pos.z)
	return cam.unproject_position(world_pos)

# T-089: developer overlay. Yellow is the road path from the hovered building
# to a supplier; cyan is a live cart route. F1 turns it on and off.
const DEBUG_ROAD_COLOR := Color(1.0, 0.9, 0.2, 0.9)
const DEBUG_CART_COLOR := Color(0.3, 0.9, 1.0, 0.9)

func _debug_goods_for(cell: Vector2i) -> Array:
	if _grid == null or not _grid.buildings.has(cell):
		return []
	var btype: String = str(_grid.buildings[cell])
	var def: Dictionary = _main.get_business_def(btype)
	if not def.is_empty():
		return def.get("inputs", {}).keys()
	if btype == "inn" or btype == "tavern" or btype == "market" or btype == "housing":
		return ["ale", "food"]
	return []

func _get_debug_line(index: int) -> Line2D:
	while _debug_lines.size() <= index:
		var ln := Line2D.new()
		ln.width = 3.0
		ln.z_index = 40
		ln.visible = false
		add_child(ln)
		_debug_lines.append(ln)
	return _debug_lines[index]

func _hide_debug_lines(from_index: int) -> void:
	for i in range(from_index, _debug_lines.size()):
		_debug_lines[i].visible = false

func _draw_debug_path(index: int, path: Array, color: Color) -> int:
	if path.size() < 2:
		return index
	var pts := PackedVector2Array()
	for c in path:
		pts.append(_world_to_screen(Vector3((c.x + 0.5) * 64.0, 8.0, (c.y + 0.5) * 64.0)))
	var ln := _get_debug_line(index)
	ln.points = pts
	ln.default_color = color
	ln.visible = true
	return index + 1

func _update_debug_paths(active: bool) -> void:
	if not active or _main == null or _grid == null:
		_hide_debug_lines(0)
		return
	var idx: int = 0
	var cell: Vector2i = _main.hover_cell
	if _grid.buildings.has(cell):
		for good in _debug_goods_for(cell):
			var source: Vector2i = _main.economy.find_road_supplier(cell, good)
			if source == Vector2i(-1, -1):
				continue
			idx = _draw_debug_path(idx, _main.economy.get_road_path(source, cell), DEBUG_ROAD_COLOR)
	for h in _main.economy.hauls:
		idx = _draw_debug_path(idx, h["path"], DEBUG_CART_COLOR)
	_hide_debug_lines(idx)

# T-075: fill the inn micro panel from the live town state (one simulation).
func _update_micro_panel() -> void:
	if _main == null:
		return
	var cell: Vector2i = _main.get_micro_view_cell()
	_set_text(lbl_micro_title, "Inn (%d,%d)" % [cell.x, cell.y])
	var lvl76: int = _main.get_inn_level_for(cell)
	var rooms76: int = _main.get_inn_rooms_for(cell)
	var occ76: int = _main.get_inn_occupied_for(cell)
	var appeal76: float = _main.get_inn_appeal_for(cell)
	_set_text(lbl_micro_status, "Level %d" % lvl76)
	_set_text(lbl_micro_rooms, "Rooms: %d, occupied beds: %d" % [rooms76, occ76])
	_set_text(lbl_micro_appeal, "Appeal: %.1f" % appeal76)
	_set_text(lbl_micro_stock, "Stock: ale %d, food %d" % [int(_main.economy.get_building_stock(cell, "ale")), int(_main.economy.get_building_stock(cell, "food"))])
	_set_text(lbl_micro_income, "Income per visit: %d" % int(_main.get_income_per_visit()))
	_set_text(lbl_micro_visitors, "Visitors: %d" % int(_main.get_inn_occupied()))

func _update_warning_markers(delta: float) -> void:
	if _grid == null or not is_instance_valid(_grid) or _main == null:
		return
	if not ("buildings" in _grid):
		return
	# T-075: warning markers belong to the macro view; clear them in the micro view.
	if _main.has_method("is_micro_view") and _main.is_micro_view():
		for mcell in _warning_markers:
			var mlbl: Label = _warning_markers[mcell]
			if is_instance_valid(mlbl):
				mlbl.queue_free()
		_warning_markers.clear()
		_warning_targets.clear()
		_warning_recompute_timer = 0.0
		_last_warning_building_count = -1
		return
	var building_count: int = _grid.buildings.size()
	var force: bool = (delta == 0.0
		or building_count != _last_warning_building_count)
	_warning_recompute_timer += delta
	if force or _warning_recompute_timer >= 0.25:
		_warning_recompute_timer = 0.0
		_last_warning_building_count = building_count
		var new_targets: Dictionary = {}
		if _grid.has_method("get_unreachable_businesses"):
			for b in _grid.get_unreachable_businesses():
				var key := Vector2i(int(b.get("x", 0)), int(b.get("y", 0)))
				new_targets[key] = str(b.get("problem", "cannot get visitors"))
		var buildings: Dictionary = _grid.buildings
		for cell in buildings:
			var btype: String = str(buildings[cell])
			var reason: String = ""
			# Input empty warnings.
			if btype == "brewery" and _main.economy.get_building_stock(cell, "grain") <= 0:
				# T-087: a cart on the way is not a problem; a missing road is.
				var brew_reason: String = _main.economy.haul_block_reason(cell, "grain")
				if brew_reason.find("no road") >= 0:
					reason = brew_reason
				elif brew_reason == "":
					reason = "low grain stock"
			elif (btype == "inn" or btype == "tavern") and _main.economy.get_building_stock(cell, "ale") <= 0:
				reason = "low ale stock"
			elif (btype == "inn" or btype == "tavern") and _main.economy.get_building_stock(cell, "food") <= 0:
				reason = "low food stock"
			# Output full warnings.
			if reason == "":
				if btype == "farm" and _main.economy.get_building_stock(cell, "grain") >= _main.GOOD_STOCK_CAP:
					reason = "grain storage full"
				elif btype == "brewery" and _main.economy.get_building_stock(cell, "ale") >= _main.GOOD_STOCK_CAP:
					reason = "ale storage full"
				elif (btype == "inn" or btype == "tavern") and (
					_main.economy.get_building_stock(cell, "ale") >= _main.GOOD_STOCK_CAP
					or _main.economy.get_building_stock(cell, "food") >= _main.GOOD_STOCK_CAP):
					reason = "storage full"
			if reason != "":
				new_targets[cell] = reason
		_warning_targets = new_targets
	var targets: Dictionary = _warning_targets
	# ensure markers exist and update positions
	for cell in targets:
		if not _warning_markers.has(cell):
			var lbl := Label.new()
			lbl.text = "!"
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var ls := LabelSettings.new()
			ls.font_size = 28
			ls.font_color = Color(1.0, 0.15, 0.15, 1.0)
			ls.outline_size = 6
			ls.outline_color = Color(0.0, 0.0, 0.0, 1.0)
			lbl.label_settings = ls
			lbl.custom_minimum_size = Vector2(32, 32)
			lbl.z_index = 50
			add_child(lbl)
			_warning_markers[cell] = lbl
		var lbl: Label = _warning_markers[cell]
		lbl.set_meta("reason", str(targets[cell]))
		# T-083: position the marker above the building top, so it stays put at any zoom/yaw.
		var world_pos := Vector3((cell.x + 0.5) * 64.0, 64.0, (cell.y + 0.5) * 64.0)
		var screen_pos := _world_to_screen(world_pos)
		lbl.position = screen_pos + Vector2(-16.0, -24.0)
	# remove markers no longer needed
	var to_remove: Array = []
	for cell in _warning_markers:
		if not targets.has(cell):
			to_remove.append(cell)
	for cell in to_remove:
		var lbl: Label = _warning_markers[cell]
		if is_instance_valid(lbl):
			lbl.queue_free()
		_warning_markers.erase(cell)

func _process(_delta: float) -> void:
	if _main == null:
		_main = get_parent()
		if _main == null:
			return
	if _ts == null or not is_instance_valid(_ts):
		_ts = _main.get_node_or_null("TimeSystem")
	if _grid == null or not is_instance_valid(_grid):
		_grid = _main.get_node_or_null("GridMap")
	if _ts != null:
		_set_text(lbl_date, "Day %d, %02d:%02d" % [_ts.day, int(_ts.hour), int((_ts.hour - int(_ts.hour)) * 60)])
		# T-066: show a clear PAUSED state in the top bar.
		if _ts.paused:
			_set_text(lbl_speed, "PAUSED - Speed: %dx" % int(_ts.speed))
		else:
			_set_text(lbl_speed, "Speed: %dx" % int(_ts.speed))
	# T-064: flash the money label when coins change.
	if _last_money >= 0 and _main.money != _last_money:
		_money_flash = 0.4
		_money_flash_color = Color(0.3, 0.9, 0.4) if _main.money > _last_money else Color(0.95, 0.35, 0.35)
	_last_money = _main.money
	_set_text(lbl_money, "Money: %d" % _main.money)
	# T-052: advisor quest label.
	if lbl_quest != null and _main.has_method("get_quest_text"):
		_set_text(lbl_quest, _main.get_quest_text())
	if _money_flash > 0.0:
		_money_flash -= _delta
		if lbl_money != null:
			lbl_money.modulate = _money_flash_color.lerp(Color.WHITE, 1.0 - (_money_flash / 0.4))
	# T-090: fade the action note.
	if _action_note_timer > 0.0:
		_action_note_timer = maxf(_action_note_timer - _delta, 0.0)
		if _action_note_timer <= 0.0:
			_action_note = ""
	else:
		if lbl_money != null:
			lbl_money.modulate = Color.WHITE
	if _main != null:
		_set_text(lbl_build, get_build_prompt_text())
	# T-075: the micro view hides the macro panels and shows the inn panel.
	var micro75: bool = _main.has_method("is_micro_view") and bool(_main.is_micro_view())
	if micro_panel != null and micro_panel.visible != micro75:
		micro_panel.visible = micro75
	# T-090: only switch the macro items when the micro view opens or closes.
	# The old every-frame check forced the build menu back on after the player
	# hid it, so the Show/Hide Build Menu button looked broken.
	if _prev_micro != micro75:
		for macro_item75 in [lbl_alerts, lbl_stock, lbl_goal, lbl_hint, lbl_build, lbl_build_reason, lbl_info_hint]:
			if macro_item75 != null:
				macro_item75.visible = not micro75
		if build_menu != null:
			build_menu.visible = not micro75
		if btn_toggle_build != null:
			btn_toggle_build.text = "Show Build Menu" if micro75 else "Hide Build Menu"
		if goal_panel != null:
			goal_panel.visible = not micro75
		if micro75 and context_panel != null:
			context_panel.visible = false
		_prev_micro = micro75
	# T-090: keep the goal panel clear of the full panels.
	if goal_panel != null and not micro75:
		var any_panel: bool = tech_open or help_open or save_open or budget_open or trade_open or event_log_open or dashboard_open
		if goal_panel.visible == any_panel:
			goal_panel.visible = not any_panel
	if micro75:
		# T-086/T-068: trade and event log belong to the macro view.
		trade_open = false
		event_log_open = false
		if trade_panel != null and trade_panel.visible:
			trade_panel.visible = false
		if event_log_panel != null and event_log_panel.visible:
			event_log_panel.visible = false
		_cancel_demolish()
	if micro75 and micro_panel != null:
		_update_micro_panel()
	if lbl_micro_note != null:
		var note75: String = ""
		if _main.has_method("get_micro_note"):
			note75 = str(_main.get_micro_note())
		_set_text(lbl_micro_note, note75)
		lbl_micro_note.visible = note75 != ""
	# T-045: show progress toward the early-game goal.
	if not _goal_met and _main.population >= GOAL_POP and _main.money >= GOAL_MONEY:
		_goal_met = true
	if _goal_met:
		_set_text(lbl_goal, "Goal met: town thrives!")
	else:
		_set_text(lbl_goal, "Goal: pop %d/%d, coins %d/%d" % [_main.population, GOAL_POP, _main.money, GOAL_MONEY])
	if lbl_next_step != null and _main != null and _main.has_method("get_next_step"):
		_set_text(lbl_next_step, _main.get_next_step())
	_set_text(lbl_pop, "Population: %d" % _main.population)
	_set_text(lbl_happy, "Happiness: %d" % int(_main.happiness))
	# T-048: keep the save slot previews current while the panel is open.
	if save_panel != null and save_open:
		_refresh_save_panel()
	# T-086/T-068: keep trade and event log panels current while open.
	if not micro75 and trade_open and trade_panel != null:
		_update_trade_panel()
	if not micro75 and event_log_open and event_log_panel != null:
		_refresh_event_log()
	# T-060: hover info for the building under the mouse.
	# T-064: hide hover while the budget panel is open to avoid overlap.
	if lbl_hover != null and _grid != null and _main != null:
		var _mouse_pos_h: Vector2 = _main.get_viewport().get_mouse_position()
		var hover_cell: Vector2i
		if _mouse_pos_h == _last_hover_mouse_pos:
			hover_cell = _last_hover_cell
		else:
			_last_hover_mouse_pos = _mouse_pos_h
			hover_cell = _grid.screen_to_cell(_mouse_pos_h)
			_last_hover_cell = hover_cell
		# T-053: a person on the hovered cell shows their card, not the building.
		var person_text: String = get_person_hover_info(hover_cell)
		var hover_text: String = person_text if person_text != "" else get_hover_info(hover_cell)
		if person_text == "" and _warning_markers.has(hover_cell):
			var m: Label = _warning_markers[hover_cell]
			if is_instance_valid(m) and m.has_meta("reason"):
				hover_text += " - warning: %s" % str(m.get_meta("reason"))
		_set_text(lbl_hover, hover_text)
		lbl_hover.visible = hover_text != "" and not budget_open and not help_open and not tech_open and not save_open and not trade_open and not event_log_open and not micro75
		if lbl_hover.visible and _main != null:
			var mp: Vector2 = _main.get_viewport().get_mouse_position()
			var vp: Vector2 = _main.get_viewport().get_visible_rect().size
			var hp: Vector2 = lbl_hover.size
			if hp.x <= 0.0:
				hp.x = 360.0
			if hp.y <= 0.0:
				hp.y = 72.0
			var nx: float = mp.x + 16.0
			var ny: float = mp.y + 16.0
			if nx + hp.x > vp.x:
				nx = mp.x - hp.x - 16.0
			if ny + hp.y > vp.y:
				ny = mp.y - hp.y - 16.0
			if nx < 0.0:
				nx = 0.0
			if ny < 0.0:
				ny = 0.0
			lbl_hover.position = Vector2(nx, ny)
	# T-077: placement hologram follows the cursor in build mode.
	if _grid != null and _main != null and not micro75:
		var bm: String = str(_main.build_mode)
		if bm != "":
			var hcell: Vector2i = _grid.screen_to_cell(_main.get_viewport().get_mouse_position())
			var reason: String = ""
			if _main.has_method("get_placement_reason"):
				reason = _main.get_placement_reason(hcell, bm)
			var valid: bool = (reason == "")
			if _grid.has_method("show_hologram"):
				_grid.show_hologram(bm, hcell, valid)
			if lbl_build_reason != null:
				if reason != "":
					_set_text(lbl_build_reason, reason)
					lbl_build_reason.visible = true
					if _main != null:
						var mp2: Vector2 = _main.get_viewport().get_mouse_position()
						var vp2: Vector2 = _main.get_viewport().get_visible_rect().size
						var rp: Vector2 = lbl_build_reason.size
						if rp.x <= 0.0:
							rp.x = 260.0
						if rp.y <= 0.0:
							rp.y = 24.0
						var rx: float = mp2.x + 16.0
						var ry: float = mp2.y + 16.0
						if rx + rp.x > vp2.x:
							rx = mp2.x - rp.x - 16.0
						if ry + rp.y > vp2.y:
							ry = mp2.y - rp.y - 16.0
						if rx < 0.0:
							rx = 0.0
						if ry < 0.0:
							ry = 0.0
						lbl_build_reason.position = Vector2(rx, ry)
				else:
					lbl_build_reason.visible = false
		else:
			if _grid.has_method("hide_hologram"):
				_grid.hide_hologram()
			if lbl_build_reason != null:
				lbl_build_reason.visible = false
	# T-076/T-078: show building info panel on hover.
	if context_panel != null and _grid != null and _main != null and (micro75 or str(_main.build_mode) != ""):
		if context_panel.visible:
			context_panel.visible = false
		_cancel_demolish()
	if context_panel != null and _grid != null and _main != null and not micro75 and str(_main.build_mode) == "":
		var mouse_pos: Vector2 = _main.get_viewport().get_mouse_position()
		# T-067: keep the panel open while the mouse is over it, so its buttons are clickable.
		var over_ctx: bool = context_panel.visible and context_panel.get_global_rect().has_point(mouse_pos)
		var ctx_cell: Vector2i
		if over_ctx:
			ctx_cell = _last_ctx_cell
		elif mouse_pos != _last_mouse_pos:
			_last_mouse_pos = mouse_pos
			ctx_cell = _grid.screen_to_cell(mouse_pos)
			_last_ctx_cell = ctx_cell
		else:
			ctx_cell = _last_ctx_cell
		if _grid.buildings.has(ctx_cell):
			var btype: String = str(_grid.buildings[ctx_cell])
			if not context_panel.visible:
				context_panel.visible = true
			if lbl_context_title != null:
				_set_text(lbl_context_title, btype.capitalize() + " (%d,%d)" % [ctx_cell.x, ctx_cell.y])
			if lbl_context_info != null:
				var info: String = get_hover_info(ctx_cell)
				_set_text(lbl_context_info, info)
			if lbl_info_hint != null:
				var btype2: String = str(_grid.buildings[ctx_cell])
				lbl_info_hint.visible = (btype2 == "inn")
			# T-067: demolish button state (first click arms, second confirms).
			if _pending_demolish_cell != Vector2i(-1, -1) and _pending_demolish_cell != ctx_cell:
				_cancel_demolish()
			if btn_demolish != null:
				var refund: int = int(_main.get_demolish_refund(ctx_cell)) if _main.has_method("get_demolish_refund") else 0
				if _pending_demolish_cell == ctx_cell:
					var armed: String = "Confirm demolish (+%d)" % refund
					if btn_demolish.text != armed:
						btn_demolish.text = armed
					if btn_demolish_cancel != null and not btn_demolish_cancel.visible:
						btn_demolish_cancel.visible = true
				else:
					var idle: String = "Demolish (+%d coins)" % refund
					if btn_demolish.text != idle:
						btn_demolish.text = idle
					if btn_demolish_cancel != null and btn_demolish_cancel.visible:
						btn_demolish_cancel.visible = false
		else:
			if context_panel.visible:
				context_panel.visible = false
			_cancel_demolish()
	# Tutorial hint: guided objectives (Phase 12, T-028).
	if lbl_hint != null and _main != null and _main.has_method("get_tutorial_text"):
		_set_text(lbl_hint, _main.get_tutorial_text())
	# Inn level label and upgrade button (T-029).
	if lbl_inn_level != null and _main != null and _main.has_method("get_inn_level"):
		var ilvl: int = _main.get_inn_level()
		_set_text(lbl_inn_level, "Inn level: %d/%d" % [ilvl, _main.INN_MAX_LEVEL])
		if btn_inn_upgrade != null:
			if ilvl >= _main.INN_MAX_LEVEL:
				btn_inn_upgrade.text = "Inn max level"
				btn_inn_upgrade.disabled = true
			else:
				var icost: int = _main.get_inn_upgrade_cost()
				btn_inn_upgrade.text = "Upgrade Inn - %d" % icost
				btn_inn_upgrade.disabled = _main.money < icost
	# Inn rework v2 (T-044): rooms, occupancy, appeal, add room.
	if lbl_inn_rooms != null and _main != null and _main.has_method("get_inn_rooms"):
		_set_text(lbl_inn_rooms, "Inn rooms: %d/%d" % [_main.get_inn_rooms(), _main.INN_MAX_ROOMS])
	if btn_add_room != null and _main != null and _main.has_method("get_room_cost"):
		var rcost: int = _main.get_room_cost()
		btn_add_room.text = "Add Room - %d" % rcost
		if _main.has_method("get_inn_rooms") and _main.get_inn_rooms() >= _main.INN_MAX_ROOMS:
			btn_add_room.text = "Inn rooms max"
			btn_add_room.disabled = true
		else:
			btn_add_room.disabled = _main.money < rcost
	if lbl_inn_occupied != null and _main != null and _main.has_method("get_inn_occupied"):
		_set_text(lbl_inn_occupied, "Occupied: %d/%d" % [_main.get_inn_occupied(), _main.get_inn_rooms()])
	if lbl_inn_appeal != null and _main != null and _main.has_method("get_inn_appeal"):
		_set_text(lbl_inn_appeal, "Appeal: %.1f" % _main.get_inn_appeal())
	if lbl_sound != null and _main != null:
		_set_text(lbl_sound, "Sound: %s (K)" % ("on" if _main.audio_enabled else "off"))
	if lbl_trade != null and _main != null:
		var cp: bool = false
		if _main.has_method("is_caravan_present"):
			cp = _main.is_caravan_present()
		var md: bool = false
		if _main.has_method("is_market_day"):
			md = _main.is_market_day()
		_set_text(lbl_trade, "Trade: %s%s" % ["caravan here" if cp else "caravan away", " (market day)" if md else ""])
	if lbl_court != null and _main != null:
		var cc: int = 0
		if "cached_courthouses" in _main:
			cc = _main.cached_courthouses
		elif _main.has_method("get_courthouse_count"):
			cc = _main.get_courthouse_count()
		var cr: float = 0.0
		if _main.has_method("get_crime"):
			cr = _main.get_crime()
		var law: bool = false
		if _main.has_method("is_curfew_active"):
			law = _main.is_curfew_active()
		_set_text(lbl_court, "Court: %d, crime %d, curfew %s (U)" % [cc, int(cr), "on" if law else "off"])
	# Debug overlay (developer tools, T-020).
	if debug_overlay != null and _main != null:
		var dm: bool = false
		if _main.has_method("is_debug_mode"):
			dm = _main.is_debug_mode()
		if debug_overlay.visible != dm:
			debug_overlay.visible = dm
		if dm and _main.has_method("get_debug_overlay_text"):
			debug_overlay.text = _main.get_debug_overlay_text()
		_update_debug_paths(dm)
	# Dashboard (developer tools, T-020).
	if dashboard_panel != null and _main != null and dashboard_open:
		_set_text(lbl_dash_money, "Money: %d" % _main.money)
		if lbl_dash_income != null and _main.has_method("get_budget"):
			var b: Dictionary = _main.get_budget()
			_set_text(lbl_dash_income, "Income: %d" % int(b.get("income", 0)))
		if lbl_dash_passerbys != null and _main.has_method("get_passerby_count"):
			_set_text(lbl_dash_passerbys, "Passerbys: %d" % _main.get_passerby_count())
		_set_text(lbl_dash_pop, "Population: %d" % _main.population)
		if lbl_dash_spawn != null and _main.has_method("get_spawn_interval"):
			_set_text(lbl_dash_spawn, "Spawn: %.1fs (%s, %s)" % [_main.get_spawn_interval(), _main.get_weather(), ("day" if (_main.time_sys != null and _main.time_sys.hour >= 6.0 and _main.time_sys.hour < 18.0) else "night")])
	var _s_ale: int = 0
	var _s_food: int = 0
	var _s_grain: int = 0
	if _main != null:
		_s_ale = _main.economy.get_good_stock("ale")
		_s_food = _main.economy.get_good_stock("food")
		_s_grain = _main.economy.get_good_stock("grain")
	if lbl_stock != null and _main != null:
		_set_text(lbl_stock, "Total stock: ale %d, food %d, grain %d" % [_s_ale, _s_food, _s_grain])
	if lbl_alerts != null and _main != null:
		var alerts: Array = []
		if _s_ale <= 0:
			alerts.append("Low ale")
		if _s_food + _s_grain <= 0:
			alerts.append("Low food")
		if _s_grain <= 0:
			alerts.append("Low grain")
		if _main.money < 20:
			alerts.append("Low money")
		if _main.happiness < 40.0 or (_main.has_method("get_unemployed_count") and _main.get_unemployed_count() > 0):
			alerts.append("Unhappy residents")
		# T-057: clear signal when a business cannot get visitors.
		if _grid != null and _grid.has_method("get_unreachable_businesses"):
			for b in _grid.get_unreachable_businesses():
				alerts.append("%s (%d,%d) cannot get visitors: %s" % [str(b.get("type", "building")).capitalize(), int(b.get("x", 0)), int(b.get("y", 0)), str(b.get("problem", ""))])
		var alert_text: String = "Alerts: none" if alerts.is_empty() else "Alerts: " + ", ".join(alerts)
		# T-090: show the last action result beside the alerts. It is not an alert,
		# so it does not trigger auto-pause.
		if _action_note != "":
			alert_text += " | " + _action_note
		_set_text(lbl_alerts, alert_text)
		# T-071: auto-pause on a new alert.
		var new_alerts: Array = []
		for a in alerts:
			if not _prev_alerts.has(a):
				new_alerts.append(a)
		var currently_paused: bool = (_ts != null and _ts.paused)
		if _first_alert_check:
			_first_alert_check = false
		elif auto_pause_enabled and not currently_paused and new_alerts.size() > 0 and _auto_paused_alert == "":
			if _main.has_method("toggle_pause"):
				_main.toggle_pause()
			_auto_paused_alert = str(new_alerts[0])
			if lbl_alerts != null:
				lbl_alerts.modulate = Color(1.0, 0.3, 0.3)
		# Reset highlight when alerts clear or auto-pause is off.
		if alerts.is_empty() or not auto_pause_enabled:
			if lbl_alerts != null:
				lbl_alerts.modulate = Color.WHITE
		_prev_alerts = alerts.duplicate()
		# Track pause state to detect unpause and clear the auto-paused alert.
		if _was_paused and not currently_paused:
			_auto_paused_alert = ""
		_was_paused = currently_paused
	# T-053: show unmet resident needs.
	if lbl_needs != null and _main != null and _main.has_method("get_unmet_needs"):
		_set_text(lbl_needs, "Needs: %d unmet house(s)" % _main.get_unmet_needs())
	_update_warning_markers(_delta)
	if budget_open and lbl_budget_income != null:
		var budget: Dictionary = {"income": 0, "expenses": 0, "net": 0}
		if _main.has_method("get_budget"):
			budget = _main.get_budget()
		_set_text(lbl_budget_income, "Income: %d" % int(budget.get("income", 0)))
		_set_text(lbl_budget_expenses, "Expenses: %d" % int(budget.get("expenses", 0)))
		_set_text(lbl_budget_net, "Net: %d" % int(budget.get("net", 0)))
	if tech_open and lbl_techs.size() > 0:
		var tech_sig: String = "%s|%s|%d|%.1f" % [str(_main.researched), str(_main.current_research), _main.money, _main.research_hours_left]
		if tech_sig != _tech_sig:
			_tech_sig = tech_sig
			var techs: Dictionary = _main.get_techs() if _main.has_method("get_techs") else {}
			for tech_id in lbl_techs:
				if not techs.has(tech_id):
					continue
				var tech: Dictionary = techs[tech_id]
				var status := _tech_status(tech_id, tech)
				var label: Label = lbl_techs[tech_id]
				_set_text(label, "%s (%s) - %d money, %d h - unlocks: %s [%s]" % [tech["name"], tech["group"], int(tech["cost"]), int(tech["hours"]), tech["unlocks"], status])
				var btn: Button = btn_techs[tech_id]
				btn.disabled = status != "Available"
