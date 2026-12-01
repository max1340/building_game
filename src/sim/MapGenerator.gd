class_name MapGenerator
extends RefCounted

const MAP_W: int = 40
const MAP_H: int = 32
const TILE_SIZE: int = 32

enum TileType {
	WALL = 0,
	FLOOR = 1,
	HAZARD_FLOOR = 2,
	MAG_FLOOR = 3,
	GATE_A = 4,
	GATE_B = 5,
	VEIN_COAL = 6,
	VEIN_IRON = 7,
	VEIN_COPPER = 8,
	VEIN_QUARTZ = 9,
}


static func idx(x: int, y: int) -> int:
	return y * MAP_W + x


static func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < MAP_W and pos.y >= 0 and pos.y < MAP_H


static func is_vein(tile_type: int) -> bool:
	return (
		tile_type == TileType.VEIN_COAL
		or tile_type == TileType.VEIN_IRON
		or tile_type == TileType.VEIN_COPPER
		or tile_type == TileType.VEIN_QUARTZ
	)


static func get_vein_item(tile_type: int) -> String:
	match tile_type:
		TileType.VEIN_COAL:
			return "coal"
		TileType.VEIN_IRON:
			return "iron"
		TileType.VEIN_COPPER:
			return "copper"
		TileType.VEIN_QUARTZ:
			return "quartz"
		_:
			return ""


static func is_tile_solid(tile_type: int, gate_a_open: bool, gate_b_open: bool) -> bool:
	if tile_type == TileType.WALL:
		return true
	if tile_type == TileType.GATE_A and not gate_a_open:
		return true
	if tile_type == TileType.GATE_B and not gate_b_open:
		return true
	return false


static func _fill_rect(tiles: Array[int], rect: Rect2i, tile_type: int) -> void:
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			if x >= 0 and x < MAP_W and y >= 0 and y < MAP_H:
				tiles[idx(x, y)] = tile_type


static func _place_vein_patch(
	tiles: Array[int],
	rng: RandomNumberGenerator,
	origin: Vector2i,
	bounds: Rect2i,
	count: int,
	tile_type: int,
	forbidden: Dictionary
) -> Array[Vector2i]:
	var placed: Array[Vector2i] = []
	var frontier: Array[Vector2i] = [origin]
	var visited: Dictionary = {}
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
		Vector2i(0, -1),
	]
	while placed.size() < count and frontier.size() > 0:
		var pick_idx: int = rng.randi_range(0, frontier.size() - 1)
		var cur: Vector2i = frontier[pick_idx]
		frontier.remove_at(pick_idx)
		if visited.has(cur):
			continue
		visited[cur] = true
		if not bounds.has_point(cur):
			continue
		if forbidden.has(cur):
			continue
		if tiles[idx(cur.x, cur.y)] == TileType.WALL:
			continue
		tiles[idx(cur.x, cur.y)] = tile_type
		placed.append(cur)
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if not visited.has(nxt) and bounds.has_point(nxt):
				frontier.append(nxt)
	return placed


static func _surround_hazard(tiles: Array[int], center: Vector2i) -> void:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var p: Vector2i = center + Vector2i(dx, dy)
			if in_bounds(p):
				var t: int = tiles[idx(p.x, p.y)]
				if t == TileType.FLOOR or t == TileType.MAG_FLOOR:
					tiles[idx(p.x, p.y)] = TileType.HAZARD_FLOOR


static func generate(seed_val: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var tiles: Array[int] = []
	tiles.resize(MAP_W * MAP_H)
	for i: int in range(tiles.size()):
		tiles[i] = TileType.WALL

	var hub_rect: Rect2i = Rect2i(6, 11, 16, 11)
	var sector_a_room: Rect2i = Rect2i(8, 2, 15, 5)
	var sector_a_corridor: Rect2i = Rect2i(12, 7, 4, 4)
	var sector_a_alcove: Rect2i = Rect2i(18, 2, 5, 5)
	var sector_b_corridor: Rect2i = Rect2i(22, 14, 5, 5)
	var sector_b_room: Rect2i = Rect2i(27, 9, 11, 14)
	var sector_v_corridor: Rect2i = Rect2i(12, 22, 5, 3)
	var sector_v_room: Rect2i = Rect2i(9, 25, 12, 5)

	# Carve main rooms & corridors
	_fill_rect(tiles, hub_rect, TileType.FLOOR)
	_fill_rect(tiles, sector_a_corridor, TileType.FLOOR)
	_fill_rect(tiles, sector_a_room, TileType.FLOOR)
	_fill_rect(tiles, sector_b_corridor, TileType.FLOOR)
	_fill_rect(tiles, sector_b_room, TileType.FLOOR)
	_fill_rect(tiles, sector_v_corridor, TileType.FLOOR)
	_fill_rect(tiles, sector_v_room, TileType.FLOOR)

	# Sector A bulkhead & Gate A separating copper alcove
	for y: int in range(2, 7):
		tiles[idx(17, y)] = TileType.WALL
	tiles[idx(17, 3)] = TileType.GATE_A
	tiles[idx(17, 4)] = TileType.GATE_A

	# Sector B magnetic floor & bulkhead + Gate B separating quartz alcove
	for y: int in range(10, 22):
		for x: int in range(23, 34):
			if tiles[idx(x, y)] != TileType.WALL:
				tiles[idx(x, y)] = TileType.MAG_FLOOR
	for y: int in range(14, 19):
		tiles[idx(22, y)] = TileType.HAZARD_FLOOR
	for y: int in range(9, 23):
		tiles[idx(34, y)] = TileType.WALL
	tiles[idx(34, 15)] = TileType.GATE_B
	tiles[idx(34, 16)] = TileType.GATE_B

	# Key fixed/seeded coordinates
	var hub_center: Vector2i = Vector2i(13, 16)
	var starter_gen_pos: Vector2i = Vector2i(11, 15)
	var panel_a_pos: Vector2i = Vector2i(13 + rng.randi_range(0, 2), 3)
	var panel_b_pos: Vector2i = Vector2i(31 + rng.randi_range(0, 1), 11 + rng.randi_range(0, 2))
	var elevator_pos: Vector2i = Vector2i(14, 27)

	# Mark hazard aprons around terminals and steam jets
	_surround_hazard(tiles, panel_a_pos)
	_surround_hazard(tiles, panel_b_pos)
	_surround_hazard(tiles, elevator_pos)

	var steam_pipes: Array[Dictionary] = [
		{
			"y": 9,
			"x_start": 12,
			"x_end": 15,
			"phase_offset": 0.0,
			"period": 3.5,
			"warn_dur": 1.0,
			"burst_dur": 0.8,
		},
		{
			"y": 7,
			"x_start": 12,
			"x_end": 15,
			"phase_offset": 1.4,
			"period": 3.5,
			"warn_dur": 1.0,
			"burst_dur": 0.8,
		},
	]
	for pipe_info: Dictionary in steam_pipes:
		var py: int = int(pipe_info["y"])
		var xs: int = int(pipe_info["x_start"])
		var xe: int = int(pipe_info["x_end"])
		for px: int in range(xs, xe + 1):
			tiles[idx(px, py)] = TileType.HAZARD_FLOOR

	# Forbidden cells for veins/pillars
	var forbidden: Dictionary = {}
	forbidden[hub_center] = true
	forbidden[starter_gen_pos] = true
	forbidden[panel_a_pos] = true
	forbidden[panel_b_pos] = true
	forbidden[elevator_pos] = true
	for dx: int in range(-1, 2):
		for dy: int in range(-1, 2):
			forbidden[hub_center + Vector2i(dx, dy)] = true
			forbidden[starter_gen_pos + Vector2i(dx, dy)] = true

	# Mineral veins
	var coal_origin: Vector2i = Vector2i(
		7 + rng.randi_range(0, 2),
		13 + rng.randi_range(0, 2)
	)
	var iron_origin: Vector2i = Vector2i(
		17 + rng.randi_range(0, 2),
		13 + rng.randi_range(0, 3)
	)
	var copper_origin: Vector2i = Vector2i(
		19 + rng.randi_range(0, 2),
		3 + rng.randi_range(0, 2)
	)
	var quartz_origin: Vector2i = Vector2i(
		35 + rng.randi_range(0, 1),
		15 + rng.randi_range(0, 2)
	)

	var coal_veins: Array[Vector2i] = _place_vein_patch(
		tiles,
		rng,
		coal_origin,
		Rect2i(7, 12, 4, 5),
		5,
		TileType.VEIN_COAL,
		forbidden
	)
	var iron_veins: Array[Vector2i] = _place_vein_patch(
		tiles,
		rng,
		iron_origin,
		Rect2i(16, 12, 5, 7),
		6,
		TileType.VEIN_IRON,
		forbidden
	)
	var copper_veins: Array[Vector2i] = _place_vein_patch(
		tiles,
		rng,
		copper_origin,
		Rect2i(18, 2, 4, 4),
		5,
		TileType.VEIN_COPPER,
		forbidden
	)
	var quartz_veins: Array[Vector2i] = _place_vein_patch(
		tiles,
		rng,
		quartz_origin,
		Rect2i(35, 13, 3, 6),
		5,
		TileType.VEIN_QUARTZ,
		forbidden
	)

	# Protect veins & gate neighbors before optional interior pillars
	for p: Vector2i in coal_veins:
		forbidden[p] = true
	for p: Vector2i in iron_veins:
		forbidden[p] = true
	for p: Vector2i in copper_veins:
		forbidden[p] = true
	for p: Vector2i in quartz_veins:
		forbidden[p] = true
	for gpos: Vector2i in [
		Vector2i(16, 3), Vector2i(16, 4), Vector2i(18, 3), Vector2i(18, 4),
		Vector2i(33, 15), Vector2i(33, 16), Vector2i(35, 15), Vector2i(35, 16),
	]:
		forbidden[gpos] = true

	var candidate_pillars: Array[Vector2i] = [
		Vector2i(9, 19),
		Vector2i(18, 19),
		Vector2i(10, 4),
		Vector2i(29, 19),
		Vector2i(29, 11),
		Vector2i(11, 27),
	]
	var placed_pillars: Array[Vector2i] = []
	for i: int in range(3):
		var cp: Vector2i = candidate_pillars[rng.randi_range(0, candidate_pillars.size() - 1)]
		if not forbidden.has(cp) and tiles[idx(cp.x, cp.y)] == TileType.FLOOR or (
			not forbidden.has(cp) and tiles[idx(cp.x, cp.y)] == TileType.MAG_FLOOR
		):
			tiles[idx(cp.x, cp.y)] = TileType.WALL
			placed_pillars.append(cp)
			forbidden[cp] = true

	var map_data: Dictionary = {
		"seed": seed_val,
		"width": MAP_W,
		"height": MAP_H,
		"tiles": tiles,
		"hub_rect": hub_rect,
		"sector_a_rect": Rect2i(8, 2, 15, 9),
		"sector_a_alcove": sector_a_alcove,
		"sector_b_rect": Rect2i(22, 9, 16, 14),
		"sector_v_rect": Rect2i(9, 22, 12, 8),
		"hub_center": hub_center,
		"starter_generator_pos": starter_gen_pos,
		"panel_a_pos": panel_a_pos,
		"panel_b_pos": panel_b_pos,
		"elevator_pos": elevator_pos,
		"gate_a_tiles": [Vector2i(17, 3), Vector2i(17, 4)],
		"gate_b_tiles": [Vector2i(34, 15), Vector2i(34, 16)],
		"steam_pipes": steam_pipes,
		"coal_veins": coal_veins,
		"iron_veins": iron_veins,
		"copper_veins": copper_veins,
		"quartz_veins": quartz_veins,
	}

	if not verify_connectivity(map_data):
		for pp: Vector2i in placed_pillars:
			tiles[idx(pp.x, pp.y)] = TileType.MAG_FLOOR if pp.x >= 23 else TileType.FLOOR
		verify_connectivity(map_data)

	return map_data


static func _bfs_reachable(
	tiles: Array[int],
	start: Vector2i,
	gate_a_open: bool,
	gate_b_open: bool,
	blocked_terminals: Dictionary
) -> Dictionary:
	var visited: Dictionary = {}
	if not in_bounds(start):
		return visited
	var queue: Array[Vector2i] = [start]
	visited[start] = true
	var head: int = 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
		Vector2i(0, -1),
	]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if not in_bounds(nxt) or visited.has(nxt):
				continue
			if blocked_terminals.has(nxt):
				continue
			var t: int = tiles[idx(nxt.x, nxt.y)]
			if is_tile_solid(t, gate_a_open, gate_b_open):
				continue
			visited[nxt] = true
			queue.append(nxt)
	return visited


static func _has_reachable_neighbor(visited: Dictionary, target: Vector2i) -> bool:
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(-1, 0),
		Vector2i(0, -1),
	]
	for d: Vector2i in dirs:
		if visited.has(target + d):
			return true
	return false


static func verify_connectivity(map_data: Dictionary) -> bool:
	var tiles: Array[int] = map_data["tiles"]
	var hub_center: Vector2i = map_data["hub_center"]
	var starter_gen: Vector2i = map_data["starter_generator_pos"]
	var panel_a: Vector2i = map_data["panel_a_pos"]
	var panel_b: Vector2i = map_data["panel_b_pos"]
	var elevator: Vector2i = map_data["elevator_pos"]

	var blocked: Dictionary = {}
	blocked[panel_a] = true
	blocked[panel_b] = true
	blocked[elevator] = true

	var pre_gate: Dictionary = _bfs_reachable(tiles, hub_center, false, false, blocked)
	if not pre_gate.has(starter_gen):
		return false
	if not _has_reachable_neighbor(pre_gate, panel_a):
		return false
	if not _has_reachable_neighbor(pre_gate, panel_b):
		return false
	if not _has_reachable_neighbor(pre_gate, elevator):
		return false

	var coal_veins: Array[Vector2i] = map_data["coal_veins"]
	var iron_veins: Array[Vector2i] = map_data["iron_veins"]
	var copper_veins: Array[Vector2i] = map_data["copper_veins"]
	var quartz_veins: Array[Vector2i] = map_data["quartz_veins"]
	if coal_veins.is_empty() or iron_veins.is_empty() or copper_veins.is_empty() or quartz_veins.is_empty():
		return false

	for p: Vector2i in coal_veins:
		if not pre_gate.has(p):
			return false
	for p: Vector2i in iron_veins:
		if not pre_gate.has(p):
			return false

	var post_gate: Dictionary = _bfs_reachable(tiles, hub_center, true, true, blocked)
	for p: Vector2i in copper_veins:
		if not post_gate.has(p):
			return false
	for p: Vector2i in quartz_veins:
		if not post_gate.has(p):
			return false

	return true
