extends CanvasLayer

var _main: Node
var _ts: Node
var _grid: Node
var lbl_money: Label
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
var lbl_zone: Label
var lbl_stock: Label
var lbl_build: Label
var lbl_alerts: Label
var build_menu: PanelContainer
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
var lbl_inn_level: Label
var btn_inn_upgrade: Button
var lbl_inn_rooms: Label
var btn_add_room: Button
var lbl_inn_occupied: Label
var lbl_inn_appeal: Label
# Performance pass (T-033): skip work for hidden panels.
var _tech_sig: String = ""

func _ready() -> void:
	_main = get_parent()
	var top_bar := HBoxContainer.new()
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 32
	add_child(top_bar)

	lbl_money = _make_label("Money: 0")
	lbl_pop = _make_label("Population: 0")
	lbl_happy = _make_label("Happiness: 0")
	lbl_date = _make_label("Day 1, 08:00")
	lbl_speed = _make_label("Speed: 1x")
	lbl_zone = _make_label("Zone: none")
	lbl_stock = _make_label("Stock: 0/0")
	lbl_build = _make_label("Build: none (I inn, V tavern, M market, H housing, G farm)")
	for l in [lbl_money, lbl_pop, lbl_happy, lbl_date, lbl_speed, lbl_zone, lbl_stock, lbl_build]:
		top_bar.add_child(l)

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
	lbl_budget_expenses = _make_label("Expenses: 0")
	lbl_budget_net = _make_label("Net: 0")
	for l in [lbl_budget_income, lbl_budget_expenses, lbl_budget_net]:
		budget_box.add_child(l)

	# Tech panel: toggled with T (T-008). One row per tech with a Research button.
	tech_panel = PanelContainer.new()
	tech_panel.name = "TechPanel"
	tech_panel.offset_left = 8.0
	tech_panel.offset_top = 40.0
	tech_panel.offset_right = 560.0
	tech_panel.offset_bottom = 600.0
	tech_panel.visible = false
	add_child(tech_panel)
	var tech_box := VBoxContainer.new()
	tech_panel.add_child(tech_box)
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
	build_menu.offset_top = 40.0
	build_menu.offset_right = 214.0
	build_menu.offset_bottom = 680.0
	add_child(build_menu)
	# The menu has more rows than the panel height, so it scrolls inside the panel.
	var build_scroll := ScrollContainer.new()
	build_scroll.name = "BuildScroll"
	build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build_menu.add_child(build_scroll)
	var build_box := VBoxContainer.new()
	build_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_scroll.add_child(build_box)
	build_box.add_child(_make_label("Build"))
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
		btn.pressed.connect(func():
			if _main != null:
				_main.build_mode = btype
		)
		build_box.add_child(btn)

	# Zones section: paint tiles as zones (primary path, keys stay as shortcuts).
	build_box.add_child(_make_label("Zones"))
	var zone_items := [
		["Residential (R)", "zone_residential"],
		["Commercial (C)", "zone_commercial"],
		["Farming (F)", "zone_farming"],
		["Clear (X)", "zone_clear"],
	]
	for item in zone_items:
		var btn := Button.new()
		btn.text = item[0]
		var ztype: String = item[1]
		btn.pressed.connect(func():
			if _main != null:
				_main.build_mode = ztype
		)
		build_box.add_child(btn)

	# Actions section: trigger other actions from the menu (keys stay as shortcuts).
	build_box.add_child(_make_label("Actions"))
	var btn_restock := Button.new()
	btn_restock.text = "Restock Inn (O)"
	btn_restock.pressed.connect(func():
		if _main != null and _main.has_method("restock_inn"):
			_main.restock_inn()
	)
	build_box.add_child(btn_restock)
	# Inn upgrade (T-029): town-wide level from the Actions section.
	lbl_inn_level = _make_label("Inn level: 1")
	lbl_inn_level.name = "InnLevel"
	build_box.add_child(lbl_inn_level)
	btn_inn_upgrade = Button.new()
	btn_inn_upgrade.name = "InnUpgrade"
	btn_inn_upgrade.text = "Upgrade Inn - 100"
	btn_inn_upgrade.pressed.connect(func():
		if _main != null and _main.has_method("upgrade_inn"):
			_main.upgrade_inn()
	)
	build_box.add_child(btn_inn_upgrade)
	# Inn rework v2 (T-044): rooms, occupancy, appeal, add room.
	lbl_inn_rooms = _make_label("Inn rooms: 2")
	lbl_inn_rooms.name = "InnRooms"
	build_box.add_child(lbl_inn_rooms)
	btn_add_room = Button.new()
	btn_add_room.name = "InnAddRoom"
	btn_add_room.text = "Add Room - 50"
	btn_add_room.pressed.connect(func():
		if _main != null and _main.has_method("add_inn_room"):
			_main.add_inn_room()
	)
	build_box.add_child(btn_add_room)
	lbl_inn_occupied = _make_label("Occupied: 0")
	lbl_inn_occupied.name = "InnOccupied"
	build_box.add_child(lbl_inn_occupied)
	lbl_inn_appeal = _make_label("Appeal: 1.0")
	lbl_inn_appeal.name = "InnAppeal"
	build_box.add_child(lbl_inn_appeal)
	var btn_sell := Button.new()
	btn_sell.text = "Sell Produce (S)"
	btn_sell.pressed.connect(func():
		if _main != null and _main.has_method("sell_produce"):
			_main.sell_produce(1)
	)
	build_box.add_child(btn_sell)
	var btn_curfew := Button.new()
	btn_curfew.text = "Toggle Curfew (U)"
	btn_curfew.pressed.connect(func():
		if _main != null and _main.has_method("toggle_curfew"):
			_main.toggle_curfew()
	)
	build_box.add_child(btn_curfew)
	var btn_pause := Button.new()
	btn_pause.text = "Pause (P)"
	btn_pause.pressed.connect(func():
		if _main != null and _main.has_method("toggle_pause"):
			_main.toggle_pause()
	)
	build_box.add_child(btn_pause)
	for spd in [1.0, 2.0, 4.0]:
		var btn_spd := Button.new()
		btn_spd.text = "Speed %s" % str(int(spd))
		var s: float = spd
		btn_spd.pressed.connect(func():
			if _main != null and _main.has_method("set_game_speed"):
				_main.set_game_speed(s)
		)
		build_box.add_child(btn_spd)
	var btn_sound := Button.new()
	btn_sound.text = "Sound (K)"
	btn_sound.pressed.connect(func():
		if _main != null and _main.has_method("toggle_audio"):
			_main.toggle_audio()
			if lbl_sound != null:
				lbl_sound.text = "Sound: %s (K)" % ("on" if _main.audio_enabled else "off")
	)
	build_box.add_child(btn_sound)
	var btn_budget := Button.new()
	btn_budget.text = "Budget (B)"
	btn_budget.pressed.connect(func():
		toggle_budget()
	)
	build_box.add_child(btn_budget)
	var btn_tech := Button.new()
	btn_tech.text = "Tech (T)"
	btn_tech.pressed.connect(func():
		toggle_tech()
	)
	build_box.add_child(btn_tech)
	var btn_debug := Button.new()
	btn_debug.text = "Debug (F1)"
	btn_debug.pressed.connect(func():
		toggle_debug()
	)
	build_box.add_child(btn_debug)
	var btn_dash := Button.new()
	btn_dash.text = "Dashboard (F2)"
	btn_dash.pressed.connect(func():
		toggle_dashboard()
	)
	build_box.add_child(btn_dash)
	var btn_god := Button.new()
	btn_god.text = "God Mode (F3)"
	btn_god.pressed.connect(func():
		toggle_god()
	)
	build_box.add_child(btn_god)

	# Tutorial hint above alerts.
	lbl_hint = _make_label("Tutorial: place an inn (I) to attract passerbys.")
	lbl_hint.name = "TutorialHint"
	lbl_hint.anchor_top = 1.0
	lbl_hint.anchor_bottom = 1.0
	lbl_hint.offset_top = -64.0
	lbl_hint.offset_bottom = -32.0
	# Keep the hint clear of the build menu on the left.
	lbl_hint.offset_left = 224.0
	lbl_hint.custom_minimum_size = Vector2(700, 0)
	add_child(lbl_hint)

	# Sound status label in top bar.
	lbl_sound = _make_label("Sound: on (K)")
	top_bar.add_child(lbl_sound)

	# Trade status label in top bar (external economy, T-019).
	lbl_trade = _make_label("Trade: caravan away")
	top_bar.add_child(lbl_trade)

	# Courthouse and law status in top bar (T-025).
	lbl_court = _make_label("Court: 0, crime 0, curfew off (U)")
	top_bar.add_child(lbl_court)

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
	dashboard_panel.offset_top = 160.0
	dashboard_panel.offset_right = -8.0
	dashboard_panel.offset_bottom = 320.0
	dashboard_panel.visible = false
	add_child(dashboard_panel)
	var dash_box := VBoxContainer.new()
	dashboard_panel.add_child(dash_box)
	dash_box.add_child(_make_label("Dashboard (F2)"))
	lbl_dash_money = _make_label("Money: 0")
	lbl_dash_income = _make_label("Income: 0")
	lbl_dash_passerbys = _make_label("Passerbys: 0")
	lbl_dash_pop = _make_label("Population: 0")
	for l in [lbl_dash_money, lbl_dash_income, lbl_dash_passerbys, lbl_dash_pop]:
		dash_box.add_child(l)

	# Alert bar at the bottom.
	lbl_alerts = _make_label("Alerts: none")
	lbl_alerts.anchor_top = 1.0
	lbl_alerts.anchor_bottom = 1.0
	lbl_alerts.offset_top = -32.0
	lbl_alerts.offset_bottom = 0.0
	lbl_alerts.offset_left = 8.0
	lbl_alerts.custom_minimum_size = Vector2(400, 0)
	add_child(lbl_alerts)

func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(120, 0)
	return l

func get_alert_text() -> String:
	if lbl_alerts == null:
		return ""
	return lbl_alerts.text

func toggle_budget() -> void:
	budget_open = not budget_open
	budget_panel.visible = budget_open

func toggle_tech() -> void:
	tech_open = not tech_open
	tech_panel.visible = tech_open

func toggle_debug() -> void:
	if _main != null and _main.has_method("toggle_debug"):
		_main.toggle_debug()
	if debug_overlay != null:
		debug_overlay.visible = _main.debug_mode if _main != null else false

func toggle_dashboard() -> void:
	dashboard_open = not dashboard_open
	if dashboard_panel != null:
		dashboard_panel.visible = dashboard_open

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
		elif event.keycode == KEY_F4:
			if _main != null and _main.has_method("grant_money") and _main.is_god_mode():
				_main.grant_money(1000)

# Performance pass (T-033): skip Label.text writes when the text is unchanged,
# so the HUD does not trigger layout work every frame.
func _set_text(label: Label, text: String) -> void:
	if label != null and label.text != text:
		label.text = text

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
		_set_text(lbl_speed, "Speed: %dx%s" % [int(_ts.speed), " (paused)" if _ts.paused else ""])
	_set_text(lbl_money, "Money: %d" % _main.money)
	var zm: String = _main.build_mode if _main != null else ""
	if zm.begins_with("zone_"):
		_set_text(lbl_zone, "Zone: %s" % zm.substr(5))
	else:
		_set_text(lbl_zone, "Zone: none")
	if _main != null:
		_set_text(lbl_stock, "Stock: ale %d, food %d, grain %d" % [_main.get_good_stock("ale"), _main.get_good_stock("food"), _main.get_good_stock("grain")])
		var bm: String = _main.build_mode
		_set_text(lbl_build, "Build: %s" % (bm if bm != "" else "none"))
	_set_text(lbl_pop, "Population: %d" % _main.population)
	_set_text(lbl_happy, "Happiness: %d" % int(_main.happiness))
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
	# Dashboard (developer tools, T-020).
	if dashboard_panel != null and _main != null and dashboard_open:
		_set_text(lbl_dash_money, "Money: %d" % _main.money)
		if lbl_dash_income != null and _main.has_method("get_budget"):
			var b: Dictionary = _main.get_budget()
			_set_text(lbl_dash_income, "Income: %d" % int(b.get("income", 0)))
		if lbl_dash_passerbys != null and _main.has_method("get_passerby_count"):
			_set_text(lbl_dash_passerbys, "Passerbys: %d" % _main.get_passerby_count())
		_set_text(lbl_dash_pop, "Population: %d" % _main.population)
	if lbl_alerts != null and _main != null:
		var alerts: Array = []
		if _main.get_good_stock("food") + _main.get_good_stock("grain") <= 0:
			alerts.append("Low food")
		if _main.money < 20:
			alerts.append("Low money")
		if _main.happiness < 40.0 or (_main.has_method("get_unemployed_count") and _main.get_unemployed_count() > 0):
			alerts.append("Unhappy residents")
		# T-057: clear signal when a business cannot get visitors.
		if _grid != null and _grid.has_method("get_unreachable_businesses"):
			for b in _grid.get_unreachable_businesses():
				alerts.append("%s (%d,%d) cannot get visitors: %s" % [str(b.get("type", "building")).capitalize(), int(b.get("x", 0)), int(b.get("y", 0)), str(b.get("problem", ""))])
		if alerts.is_empty():
			_set_text(lbl_alerts, "Alerts: none")
		else:
			_set_text(lbl_alerts, "Alerts: " + ", ".join(alerts))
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
