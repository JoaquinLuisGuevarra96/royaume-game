extends RefCounted

# T-060/T-078: building hover text. One small module so the HUD and the
# context panel show the same words, and ui_shell.gd stays smaller.

static func building_text(main: Node, grid: Node, cell: Vector2i) -> String:
	if grid == null or main == null or not ("buildings" in grid):
		return ""
	var b: Dictionary = grid.buildings
	if not b.has(cell):
		return ""
	var btype: String = str(b[cell])
	match btype:
		"inn":
			var lvl: int = main.get_inn_level_for(cell)
			var rooms: int = main.get_inn_rooms_for(cell)
			var occ: int = main.get_inn_occupied_for(cell)
			var appeal: float = main.get_inn_appeal_for(cell)
			return "Inn (%d,%d) - level %d, rooms %d/%d, appeal %.1f (stock: ale %d, food %d)" % [cell.x, cell.y, lvl, occ, rooms, appeal, main.economy.get_building_stock(cell, "ale"), main.economy.get_building_stock(cell, "food")]
		"tavern":
			var ti: int = int(main.get_tavern_income())
			return "Tavern (%d,%d) - sells ale; a visit pays %d (stock: ale %d, food %d)" % [cell.x, cell.y, ti, main.economy.get_building_stock(cell, "ale"), main.economy.get_building_stock(cell, "food")]
		"market":
			var mi: int = int(main.get_market_income())
			return "Market (%d,%d) - sells goods; a visit pays %d (stock: ale %d, food %d, grain %d)" % [cell.x, cell.y, mi, main.economy.get_building_stock(cell, "ale"), main.economy.get_building_stock(cell, "food"), main.economy.get_building_stock(cell, "grain")]
		"housing":
			return "Housing (%d,%d) - homes for residents" % [cell.x, cell.y]
		"farm":
			return "Farm (%d,%d) - grows grain (stock: grain %d)" % [cell.x, cell.y, main.economy.get_building_stock(cell, "grain")]
		"counting_house":
			return "Counting House (%d,%d) - collects taxes" % [cell.x, cell.y]
		"courthouse":
			return "Courthouse (%d,%d) - lowers crime" % [cell.x, cell.y]
		"town_hall":
			return "Town Hall (%d,%d) - town center" % [cell.x, cell.y]
		"brewery":
			# T-087: say why the brewery has no grain.
			var brew_haul: String = main.economy.haul_block_reason(cell, "grain")
			var brew_note: String = ""
			if brew_haul == "cart on the way" or brew_haul.find("no road") >= 0:
				brew_note = " (" + brew_haul + ")"
			return "Brewery (%d,%d) - turns grain into ale (stock: grain %d, ale %d)%s" % [cell.x, cell.y, main.economy.get_building_stock(cell, "grain"), main.economy.get_building_stock(cell, "ale"), brew_note]
	return "%s (%d,%d)" % [btype.capitalize(), cell.x, cell.y]
