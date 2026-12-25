extends RefCounted

# T-053: hover text helpers for moving people (resident entities and visitors).
# Kept out of main.gd so the scan and text rules live in one small module.

static func resident_info(main: Node, rid: int) -> String:
	var rec: Dictionary = main.get_resident_by_id(rid)
	if rec.is_empty():
		return ""
	var nm: String = str(rec.get("name", main.get_person_name(rid - 1)))
	var age: String = str(rec.get("age", "adult"))
	var origin: String = str(rec.get("origin", "unknown"))
	var home: Vector2i = rec.get("housing_cell", Vector2i(-1, -1))
	var home_text: String = "none"
	var need_parts: Array = []
	var want_text: String = "none"
	if home != Vector2i(-1, -1):
		home_text = "(%d,%d)" % [home.x, home.y]
		var target: int = int(main.economy.HOUSE_LARDER_TARGET)
		var ale: int = main.economy.get_building_stock(home, "ale")
		var food: int = main.economy.get_building_stock(home, "food") + main.economy.get_building_stock(home, "grain")
		need_parts.append("ale %d/%d" % [ale, target])
		need_parts.append("food %d/%d" % [food, target])
		if ale < target and food < target:
			want_text = "ale and food"
		elif ale < target:
			want_text = "ale"
		elif food < target:
			want_text = "food"
	for need in main.get_resident_needs_list(rid).slice(int(main.BASE_NEED_COUNT)):
		var n: String = str(need)
		need_parts.append("%s %s" % [n, "met" if main.is_resident_need_met(n) else "miss"])
	var need_text: String = ", ".join(need_parts) if not need_parts.is_empty() else "none"
	var job: String = str(rec.get("employed_building", ""))
	if job == "":
		job = "unemployed"
	return "%s - %s, from %s, home %s, job %s | needs %s, wants %s" % [nm, age, origin, home_text, job, need_text, want_text]

static func person_info(main: Node, node: Node) -> String:
	if node == null:
		return ""
	var rid = node.get("resident_id")
	if rid != null:
		return resident_info(main, int(rid))
	var want = node.get("wanted_type")
	if want == null:
		return ""
	var vname = node.get("person_name")
	var nm: String = str(vname) if vname != null else "Stranger"
	return "%s - visitor from outside, home none, job none | wants %s" % [nm, str(want)]

static func _nearest_in(nodes: Array, world_pos: Vector3, radius: float, best: Node3D, best_d2: float) -> Node3D:
	for n in nodes:
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var dx: float = n.position.x - world_pos.x
		if absf(dx) > radius:
			continue
		var dz: float = n.position.z - world_pos.z
		if absf(dz) > radius:
			continue
		var d2: float = dx * dx + dz * dz
		if d2 <= best_d2:
			best_d2 = d2
			best = n
	return best

# T-053: info for the person nearest a ground point, or "" when none is near.
# The radius check rejects most nodes with cheap comparisons before any
# distance math, and no temporary person array is built.
static func info_near(main: Node, world_pos: Vector3, radius: float) -> String:
	var best: Node3D = null
	var best_d2: float = radius * radius
	# Resident entities first, then live visitors.
	var residents: Array = main.resident_entities
	best = _nearest_in(residents, world_pos, radius, best, best_d2)
	if best != null:
		var rid = best.get("resident_id")
		if rid != null:
			return resident_info(main, int(rid))
	var sp = main.get_node_or_null("Passerbys")
	if sp != null:
		for c in sp.get_children():
			if not (c is Node3D):
				continue
			var dx: float = c.position.x - world_pos.x
			if absf(dx) > radius:
				continue
			var dz: float = c.position.z - world_pos.z
			if absf(dz) > radius:
				continue
			var d2: float = dx * dx + dz * dz
			if d2 <= best_d2:
				best_d2 = d2
				best = c
	if best == null:
		return ""
	return person_info(main, best)

static func info_for_cell(main: Node, cell: Vector2i) -> String:
	var centre := Vector3(float(cell.x) * 64.0 + 32.0, 0.0, float(cell.y) * 64.0 + 32.0)
	return info_near(main, centre, float(main.PERSON_HOVER_RADIUS))
