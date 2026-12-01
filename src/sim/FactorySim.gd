class_name FactorySim
extends RefCounted

const TICK_RATE: float = 4.0
const TICK_INTERVAL: float = 0.25
const STORAGE_CAPACITY: int = 24
const MACHINE_BUFFER_MAX: int = 4
const GENERATOR_COAL_MAX: int = 24
const GENERATOR_BURN_TICKS: int = 32
const REQUIRED_ELEVATOR_WATTS: int = 120

signal sector_stabilized(sector_id: String)
signal contract_won(ticks: int)

var seed_val: int = 1
var map_data: Dictionary = {}
var tiles: Array[int] = []
var buildings: Dictionary = {}
var backpack: Dictionary = {}
var power_grid: PowerGrid = PowerGrid.new()
var power_info: Dictionary = {}
var tick_count: int = 0

var sector_a_panel_items: int = 0
var sector_a_stabilized: bool = false
var sector_b_panel_items: int = 0
var sector_b_stabilized: bool = false
var elevator_cores: int = 0
var contract_completed: bool = false


func init_new_game(new_seed: int) -> void:
	seed_val = new_seed
	map_data = MapGenerator.generate(new_seed)
	var src_tiles: Array[int] = map_data["tiles"]
	tiles = src_tiles.duplicate()
	buildings.clear()
	backpack.clear()
	tick_count = 0

	sector_a_panel_items = 0
	sector_a_stabilized = false
	sector_b_panel_items = 0
	sector_b_stabilized = false
	elevator_cores = 0
	contract_completed = false

	# Starter generator in Hub with 8 coal (1 ignited on tick 1 or immediately active)
	var starter_gen_pos: Vector2i = map_data["starter_generator_pos"]
	var gen: Dictionary = _make_building_dict("generator", Recipes.DIR_RIGHT, true)
	gen["starter"] = true
	gen["coal"] = 8
	gen["fuel_ticks"] = 0
	buildings[starter_gen_pos] = gen

	# Starter player inventory
	backpack["miner"] = 1
	backpack["smelter"] = 1
	backpack["belt"] = 12
	backpack["pylon"] = 4

	refresh_power()


func _make_building_dict(building_id: String, dir: int, paid_with_item: bool) -> Dictionary:
	var b: Dictionary = {
		"id": building_id,
		"dir": posmod(dir, 4),
		"paid_with_item": paid_with_item,
		"starter": false,
	}
	match building_id:
		"belt":
			b["item"] = ""
			b["from_pos"] = Vector2i(-1, -1)
			b["moved_this_tick"] = false
		"splitter":
			b["item"] = ""
			b["from_pos"] = Vector2i(-1, -1)
			b["moved_this_tick"] = false
			b["toggle"] = 0
		"miner":
			b["work_progress"] = 0
			b["output_item"] = ""
		"smelter":
			b["input_item"] = ""
			b["input_count"] = 0
			b["active_input"] = ""
			b["work_progress"] = 0
			b["output_item"] = ""
		"assembler":
			b["recipe_id"] = "reinforced_hull"
			b["inputs"] = {}
			b["crafting"] = false
			b["work_progress"] = 0
			b["output_count"] = 0
		"generator":
			b["coal"] = 0
			b["fuel_ticks"] = 0
		"storage":
			b["items"] = {}
	return b


func get_tile(pos: Vector2i) -> int:
	if not MapGenerator.in_bounds(pos):
		return MapGenerator.TileType.WALL
	return tiles[MapGenerator.idx(pos.x, pos.y)]


func is_terminal_tile(pos: Vector2i) -> bool:
	if map_data.is_empty():
		return false
	var pa: Vector2i = map_data["panel_a_pos"]
	var pb: Vector2i = map_data["panel_b_pos"]
	var el: Vector2i = map_data["elevator_pos"]
	return pos == pa or pos == pb or pos == el


func is_tile_solid_for_player(pos: Vector2i) -> bool:
	var t: int = get_tile(pos)
	if MapGenerator.is_tile_solid(t, sector_a_stabilized, sector_b_stabilized):
		return true
	if is_terminal_tile(pos):
		return true
	if buildings.has(pos):
		var b: Dictionary = buildings[pos]
		return Recipes.is_building_solid(String(b.get("id", "")))
	return false


func refresh_power() -> void:
	if map_data.is_empty():
		return
	var el_pos: Vector2i = map_data["elevator_pos"]
	power_info = power_grid.evaluate(buildings, el_pos)


func add_to_backpack(item_id: String, amount: int) -> void:
	if amount <= 0 or item_id == "":
		return
	backpack[item_id] = int(backpack.get(item_id, 0)) + amount


func get_backpack_count(item_id: String) -> int:
	return int(backpack.get(item_id, 0))


func can_afford_building(building_id: String) -> bool:
	if get_backpack_count(building_id) >= 1:
		return true
	var bdef: Dictionary = Recipes.get_building_def(building_id)
	if bdef.is_empty():
		return false
	var cost: Dictionary = bdef["cost"]
	for k_var: Variant in cost.keys():
		var item_id: String = String(k_var)
		var need: int = int(cost[k_var])
		if get_backpack_count(item_id) < need:
			return false
	return true


func can_place_building(building_id: String, pos: Vector2i) -> bool:
	if not MapGenerator.in_bounds(pos):
		return false
	if Recipes.get_building_def(building_id).is_empty():
		return false
	if is_terminal_tile(pos):
		return false
	if buildings.has(pos):
		return false
	var t: int = get_tile(pos)
	if MapGenerator.is_tile_solid(t, sector_a_stabilized, sector_b_stabilized):
		return false
	if building_id == "miner":
		return MapGenerator.is_vein(t)
	if MapGenerator.is_vein(t):
		return false
	return true


func place_building(building_id: String, pos: Vector2i, dir: int) -> bool:
	if not can_place_building(building_id, pos):
		return false
	if not can_afford_building(building_id):
		return false

	var paid_with_item: bool = false
	if get_backpack_count(building_id) >= 1:
		backpack[building_id] = get_backpack_count(building_id) - 1
		paid_with_item = true
	else:
		var bdef: Dictionary = Recipes.get_building_def(building_id)
		var cost: Dictionary = bdef["cost"]
		for k_var: Variant in cost.keys():
			var item_id: String = String(k_var)
			var need: int = int(cost[k_var])
			backpack[item_id] = get_backpack_count(item_id) - need
		var craft_yield: int = int(bdef.get("craft_yield", 1))
		if craft_yield > 1:
			add_to_backpack(building_id, craft_yield - 1)
			paid_with_item = true

	var b: Dictionary = _make_building_dict(building_id, dir, paid_with_item)
	buildings[pos] = b
	refresh_power()
	return true


func rotate_building(pos: Vector2i) -> bool:
	if not buildings.has(pos):
		return false
	var b: Dictionary = buildings[pos]
	var bid: String = String(b.get("id", ""))
	if not Recipes.is_building_rotatable(bid):
		return false
	b["dir"] = posmod(int(b.get("dir", 0)) + 1, 4)
	return true


func set_building_dir(pos: Vector2i, dir: int) -> bool:
	if not buildings.has(pos):
		return false
	var b: Dictionary = buildings[pos]
	var bid: String = String(b.get("id", ""))
	if not Recipes.is_building_rotatable(bid):
		return false
	b["dir"] = posmod(dir, 4)
	return true


func set_assembler_recipe(pos: Vector2i, recipe_id: String) -> bool:
	if not buildings.has(pos):
		return false
	var b: Dictionary = buildings[pos]
	if String(b.get("id", "")) != "assembler":
		return false
	if Recipes.get_assembler_recipe(recipe_id).is_empty():
		return false
	if String(b.get("recipe_id", "")) == recipe_id:
		return true

	# Refund any buffered inputs when switching recipe cleanly
	var inputs: Dictionary = b["inputs"]
	for k_var: Variant in inputs.keys():
		var item_id: String = String(k_var)
		add_to_backpack(item_id, int(inputs[k_var]))
	inputs.clear()
	b["crafting"] = false
	b["work_progress"] = 0
	var out_cnt: int = int(b.get("output_count", 0))
	if out_cnt > 0:
		var old_recipe: Dictionary = Recipes.get_assembler_recipe(String(b.get("recipe_id", "")))
		var old_out: String = String(old_recipe.get("output", ""))
		add_to_backpack(old_out, out_cnt)
		b["output_count"] = 0
	b["recipe_id"] = recipe_id
	return true


func dismantle_building(pos: Vector2i) -> bool:
	if not buildings.has(pos):
		return false
	var b: Dictionary = buildings[pos]
	var bid: String = String(b.get("id", ""))
	var is_starter: bool = bool(b.get("starter", false))
	var paid_with_item: bool = bool(b.get("paid_with_item", false))

	if is_starter or paid_with_item:
		add_to_backpack(bid, 1)
	else:
		var bdef: Dictionary = Recipes.get_building_def(bid)
		var cost: Dictionary = bdef["cost"]
		for k_var: Variant in cost.keys():
			add_to_backpack(String(k_var), int(cost[k_var]))

	# Refund internal contents
	match bid:
		"belt", "splitter":
			add_to_backpack(String(b.get("item", "")), 1)
		"miner":
			add_to_backpack(String(b.get("output_item", "")), 1)
		"smelter":
			add_to_backpack(String(b.get("input_item", "")), int(b.get("input_count", 0)))
			add_to_backpack(String(b.get("active_input", "")), 1)
			add_to_backpack(String(b.get("output_item", "")), 1)
		"assembler":
			var inputs: Dictionary = b["inputs"]
			for k_var: Variant in inputs.keys():
				add_to_backpack(String(k_var), int(inputs[k_var]))
			var out_cnt: int = int(b.get("output_count", 0))
			if out_cnt > 0:
				var rec: Dictionary = Recipes.get_assembler_recipe(String(b.get("recipe_id", "")))
				add_to_backpack(String(rec.get("output", "")), out_cnt)
		"generator":
			add_to_backpack("coal", int(b.get("coal", 0)))
		"storage":
			var items: Dictionary = b["items"]
			for k_var: Variant in items.keys():
				add_to_backpack(String(k_var), int(items[k_var]))

	buildings.erase(pos)
	refresh_power()
	return true


func get_storage_total(b: Dictionary) -> int:
	var total: int = 0
	var items: Dictionary = b["items"]
	for k_var: Variant in items.keys():
		total += int(items[k_var])
	return total


func _is_belt_like(bid: String) -> bool:
	return bid == "belt" or bid == "splitter"


func _get_splitter_target(pos: Vector2i, b: Dictionary, offset: int) -> Vector2i:
	var d: int = posmod(int(b.get("dir", 0)) + offset, 4)
	return pos + Recipes.dir_to_vec(d)


func _accepts_from_direction(target_pos: Vector2i, from_pos: Vector2i) -> bool:
	if not buildings.has(target_pos):
		return false
	var tb: Dictionary = buildings[target_pos]
	var tbid: String = String(tb.get("id", ""))
	var tdir: int = int(tb.get("dir", 0))
	if tbid == "belt":
		var out_tile: Vector2i = target_pos + Recipes.dir_to_vec(tdir)
		return from_pos != out_tile
	if tbid == "splitter":
		var out0: Vector2i = _get_splitter_target(target_pos, tb, 0)
		var out1: Vector2i = _get_splitter_target(target_pos, tb, 1)
		return from_pos != out0 and from_pos != out1
	if tbid == "smelter" or tbid == "assembler":
		var out_tile: Vector2i = target_pos + Recipes.dir_to_vec(tdir)
		return from_pos != out_tile
	return true


func _can_non_belt_sink_accept(target_pos: Vector2i, from_pos: Vector2i, item_id: String) -> bool:
	if item_id == "":
		return false
	var el_pos: Vector2i = map_data["elevator_pos"]
	if target_pos == el_pos:
		return item_id == "launch_core" and elevator_cores < 2

	if not buildings.has(target_pos):
		return false
	var tb: Dictionary = buildings[target_pos]
	var tbid: String = String(tb.get("id", ""))
	if _is_belt_like(tbid):
		return false
	if not _accepts_from_direction(target_pos, from_pos):
		return false

	match tbid:
		"generator":
			return item_id == "coal" and int(tb.get("coal", 0)) < GENERATOR_COAL_MAX
		"storage":
			return get_storage_total(tb) < STORAGE_CAPACITY
		"smelter":
			if Recipes.get_smelter_output(item_id) == "":
				return false
			var cur_in: String = String(tb.get("input_item", ""))
			var cur_cnt: int = int(tb.get("input_count", 0))
			return cur_in == "" or cur_cnt == 0 or (cur_in == item_id and cur_cnt < MACHINE_BUFFER_MAX)
		"assembler":
			var rec: Dictionary = Recipes.get_assembler_recipe(String(tb.get("recipe_id", "")))
			if rec.is_empty():
				return false
			var req_inputs: Dictionary = rec["inputs"]
			if not req_inputs.has(item_id):
				return false
			var cur_buf: Dictionary = tb["inputs"]
			return int(cur_buf.get(item_id, 0)) < MACHINE_BUFFER_MAX
		_:
			return false


func _insert_into_non_belt_sink(target_pos: Vector2i, from_pos: Vector2i, item_id: String) -> bool:
	if not _can_non_belt_sink_accept(target_pos, from_pos, item_id):
		return false
	var el_pos: Vector2i = map_data["elevator_pos"]
	if target_pos == el_pos:
		elevator_cores += 1
		return true

	var tb: Dictionary = buildings[target_pos]
	var tbid: String = String(tb.get("id", ""))
	match tbid:
		"generator":
			tb["coal"] = int(tb.get("coal", 0)) + 1
			return true
		"storage":
			var items: Dictionary = tb["items"]
			items[item_id] = int(items.get(item_id, 0)) + 1
			return true
		"smelter":
			tb["input_item"] = item_id
			tb["input_count"] = int(tb.get("input_count", 0)) + 1
			return true
		"assembler":
			var cur_buf: Dictionary = tb["inputs"]
			cur_buf[item_id] = int(cur_buf.get(item_id, 0)) + 1
			return true
		_:
			return false


func _can_belt_accept_from(target_pos: Vector2i, from_pos: Vector2i) -> bool:
	if not buildings.has(target_pos):
		return false
	var tb: Dictionary = buildings[target_pos]
	var tbid: String = String(tb.get("id", ""))
	if not _is_belt_like(tbid):
		return false
	if String(tb.get("item", "")) != "":
		return false
	return _accepts_from_direction(target_pos, from_pos)


func _step_belts_and_splitters() -> void:
	var belt_positions: Array[Vector2i] = []
	var splitter_positions: Array[Vector2i] = []
	for pos_var: Variant in buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = buildings[pos]
		var bid: String = String(b.get("id", ""))
		if bid == "belt":
			b["moved_this_tick"] = false
			belt_positions.append(pos)
		elif bid == "splitter":
			b["moved_this_tick"] = false
			splitter_positions.append(pos)

	belt_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	splitter_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)

	# Pass 1: belts pushing into non-belt sinks
	for pos: Vector2i in belt_positions:
		var b: Dictionary = buildings[pos]
		var item_id: String = String(b.get("item", ""))
		if item_id == "":
			continue
		var target: Vector2i = pos + Recipes.dir_to_vec(int(b.get("dir", 0)))
		if _insert_into_non_belt_sink(target, pos, item_id):
			b["item"] = ""
			b["moved_this_tick"] = true

	# Pass 2: iterative chain propagation across belts & splitters
	var outer_changed: bool = true
	while outer_changed:
		outer_changed = false

		var belt_changed: bool = true
		while belt_changed:
			belt_changed = false
			for v: Vector2i in belt_positions:
				var vb: Dictionary = buildings[v]
				if String(vb.get("item", "")) != "":
					continue
				var vdir: int = int(vb.get("dir", 0))
				var candidates: Array[Vector2i] = []
				for d: int in range(4):
					var u: Vector2i = v + Recipes.dir_to_vec(d)
					if not buildings.has(u):
						continue
					var ub: Dictionary = buildings[u]
					if String(ub.get("id", "")) != "belt":
						continue
					if bool(ub.get("moved_this_tick", false)):
						continue
					var uitem: String = String(ub.get("item", ""))
					if uitem == "":
						continue
					if not _accepts_from_direction(v, u):
						continue
					var u_target: Vector2i = u + Recipes.dir_to_vec(int(ub.get("dir", 0)))
					if u_target == v:
						candidates.append(u)
				if candidates.is_empty():
					continue
				var chosen: Vector2i = candidates[0]
				var found_inline: bool = false
				for cu: Vector2i in candidates:
					var cub: Dictionary = buildings[cu]
					if int(cub.get("dir", 0)) == vdir:
						chosen = cu
						found_inline = true
						break
				if not found_inline and candidates.size() > 1:
					chosen = candidates[posmod(tick_count + v.x + v.y, candidates.size())]
				var cb: Dictionary = buildings[chosen]
				vb["item"] = String(cb.get("item", ""))
				vb["from_pos"] = chosen
				vb["moved_this_tick"] = true
				cb["item"] = ""
				cb["moved_this_tick"] = true
				belt_changed = true
				outer_changed = true

		# Pull into empty splitters from unmoved belts
		for s: Vector2i in splitter_positions:
			var sb: Dictionary = buildings[s]
			if String(sb.get("item", "")) != "":
				continue
			var candidates: Array[Vector2i] = []
			for d: int in range(4):
				var u: Vector2i = s + Recipes.dir_to_vec(d)
				if not buildings.has(u):
					continue
				var ub: Dictionary = buildings[u]
				if String(ub.get("id", "")) != "belt":
					continue
				if bool(ub.get("moved_this_tick", false)):
					continue
				if String(ub.get("item", "")) == "":
					continue
				if not _accepts_from_direction(s, u):
					continue
				if u + Recipes.dir_to_vec(int(ub.get("dir", 0))) == s:
					candidates.append(u)
			if candidates.is_empty():
				continue
			var chosen: Vector2i = candidates[posmod(tick_count + s.x + s.y, candidates.size())]
			var cb: Dictionary = buildings[chosen]
			sb["item"] = String(cb.get("item", ""))
			sb["from_pos"] = chosen
			sb["moved_this_tick"] = true
			cb["item"] = ""
			cb["moved_this_tick"] = true
			outer_changed = true

		# Advance splitters (strict 50/50 alternating output)
		for s: Vector2i in splitter_positions:
			var sb: Dictionary = buildings[s]
			var sitem: String = String(sb.get("item", ""))
			if sitem == "" or bool(sb.get("moved_this_tick", false)):
				continue
			var toggle: int = int(sb.get("toggle", 0))
			var moved_split: bool = false
			for attempt: int in range(2):
				var out_idx: int = posmod(toggle + attempt, 2)
				var target: Vector2i = _get_splitter_target(s, sb, out_idx)
				if _insert_into_non_belt_sink(target, s, sitem):
					sb["item"] = ""
					sb["moved_this_tick"] = true
					sb["toggle"] = 1 - out_idx
					moved_split = true
					outer_changed = true
					break
				if _can_belt_accept_from(target, s):
					var tb: Dictionary = buildings[target]
					tb["item"] = sitem
					tb["from_pos"] = s
					tb["moved_this_tick"] = true
					sb["item"] = ""
					sb["moved_this_tick"] = true
					sb["toggle"] = 1 - out_idx
					moved_split = true
					outer_changed = true
					break
			if moved_split:
				continue

	# Pass 3: closed full loops of belts (rotate simultaneously)
	var visited_cycle: Dictionary = {}
	for start_pos: Vector2i in belt_positions:
		if visited_cycle.has(start_pos):
			continue
		var sb_start: Dictionary = buildings[start_pos]
		if bool(sb_start.get("moved_this_tick", false)) or String(sb_start.get("item", "")) == "":
			continue
		var chain: Array[Vector2i] = []
		var chain_map: Dictionary = {}
		var cur: Vector2i = start_pos
		var valid_cycle: bool = false
		while true:
			if chain_map.has(cur):
				var cycle_start: int = int(chain_map[cur])
				chain = chain.slice(cycle_start)
				valid_cycle = chain.size() >= 2
				break
			if visited_cycle.has(cur) or not buildings.has(cur):
				break
			var cb: Dictionary = buildings[cur]
			if String(cb.get("id", "")) != "belt" or bool(cb.get("moved_this_tick", false)) or String(cb.get("item", "")) == "":
				break
			chain_map[cur] = chain.size()
			chain.append(cur)
			var nxt: Vector2i = cur + Recipes.dir_to_vec(int(cb.get("dir", 0)))
			if not _accepts_from_direction(nxt, cur):
				break
			cur = nxt

		for cp: Vector2i in chain:
			visited_cycle[cp] = true

		if valid_cycle:
			var saved_items: Array[String] = []
			for cp: Vector2i in chain:
				var cb2: Dictionary = buildings[cp]
				saved_items.append(String(cb2.get("item", "")))
			var n: int = chain.size()
			for i: int in range(n):
				var src_p: Vector2i = chain[i]
				var dst_p: Vector2i = chain[(i + 1) % n]
				var db: Dictionary = buildings[dst_p]
				db["item"] = saved_items[i]
				db["from_pos"] = src_p
				db["moved_this_tick"] = true


func _push_machine_output(pos: Vector2i, dir: int, item_id: String) -> bool:
	if item_id == "":
		return false
	var out_pos: Vector2i = pos + Recipes.dir_to_vec(dir)
	if _insert_into_non_belt_sink(out_pos, pos, item_id):
		return true
	if _can_belt_accept_from(out_pos, pos):
		var tb: Dictionary = buildings[out_pos]
		tb["item"] = item_id
		tb["from_pos"] = pos
		tb["moved_this_tick"] = true
		return true
	return false


func step_tick() -> void:
	tick_count += 1

	# 1. Ignite generators that need a new coal cycle
	for pos_var: Variant in buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = buildings[pos]
		if String(b.get("id", "")) == "generator":
			var ft: int = int(b.get("fuel_ticks", 0))
			var coal: int = int(b.get("coal", 0))
			if ft <= 0 and coal > 0:
				b["coal"] = coal - 1
				b["fuel_ticks"] = GENERATOR_BURN_TICKS

	# 2. Evaluate PowerGrid for this tick
	refresh_power()
	var pstate: int = int(power_info.get("state", PowerGrid.State.BLACKOUT))
	var powered_machines: Dictionary = power_info.get("powered_machines", {})

	# 3. Synchronous belts & splitters
	_step_belts_and_splitters()

	# 4. Machines (Miner, Smelter, Assembler)
	var machine_positions: Array[Vector2i] = []
	for pos_var: Variant in buildings.keys():
		if pos_var is Vector2i:
			var pos: Vector2i = pos_var
			var bid: String = String(buildings[pos].get("id", ""))
			if bid == "miner" or bid == "smelter" or bid == "assembler":
				machine_positions.append(pos)
	machine_positions.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)

	for pos: Vector2i in machine_positions:
		var b: Dictionary = buildings[pos]
		var bid: String = String(b.get("id", ""))
		var work_step: int = 0
		if powered_machines.has(pos):
			if pstate == PowerGrid.State.NORMAL:
				work_step = 2
			elif pstate == PowerGrid.State.BROWNOUT:
				work_step = 1

		match bid:
			"miner":
				if String(b.get("output_item", "")) == "" and work_step > 0:
					var vein_item: String = MapGenerator.get_vein_item(get_tile(pos))
					if vein_item != "":
						var prog: int = int(b.get("work_progress", 0)) + work_step
						if prog >= 10:
							prog -= 10
							b["output_item"] = vein_item
						b["work_progress"] = prog
				var out_m: String = String(b.get("output_item", ""))
				if out_m != "":
					if _push_machine_output(pos, int(b.get("dir", 0)), out_m):
						b["output_item"] = ""

			"smelter":
				var active_in: String = String(b.get("active_input", ""))
				if active_in == "" and String(b.get("output_item", "")) == "":
					var cnt: int = int(b.get("input_count", 0))
					var in_item: String = String(b.get("input_item", ""))
					if cnt > 0 and in_item != "":
						b["active_input"] = in_item
						b["input_count"] = cnt - 1
						if cnt - 1 <= 0:
							b["input_item"] = ""
						active_in = in_item

				if active_in != "" and String(b.get("output_item", "")) == "" and work_step > 0:
					var prog_s: int = int(b.get("work_progress", 0)) + work_step
					if prog_s >= 8:
						prog_s -= 8
						b["output_item"] = Recipes.get_smelter_output(active_in)
						b["active_input"] = ""
					b["work_progress"] = prog_s

				var out_s: String = String(b.get("output_item", ""))
				if out_s != "":
					if _push_machine_output(pos, int(b.get("dir", 0)), out_s):
						b["output_item"] = ""

			"assembler":
				var recipe_id: String = String(b.get("recipe_id", "reinforced_hull"))
				var rec: Dictionary = Recipes.get_assembler_recipe(recipe_id)
				var out_cnt: int = int(b.get("output_count", 0))
				if not rec.is_empty():
					if not bool(b.get("crafting", false)) and out_cnt < 2:
						var buf: Dictionary = b["inputs"]
						var req: Dictionary = rec["inputs"]
						var has_all: bool = true
						for k_var: Variant in req.keys():
							var rk: String = String(k_var)
							if int(buf.get(rk, 0)) < int(req[k_var]):
								has_all = false
								break
						if has_all:
							for k_var: Variant in req.keys():
								var rk: String = String(k_var)
								buf[rk] = int(buf.get(rk, 0)) - int(req[k_var])
							b["crafting"] = true
							b["work_progress"] = 0

					if bool(b.get("crafting", false)) and work_step > 0:
						var prog_a: int = int(b.get("work_progress", 0)) + work_step
						if prog_a >= 12:
							prog_a = 0
							b["crafting"] = false
							b["output_count"] = out_cnt + 1
						b["work_progress"] = prog_a

					if int(b.get("output_count", 0)) > 0:
						var out_item_a: String = String(rec.get("output", ""))
						if _push_machine_output(pos, int(b.get("dir", 0)), out_item_a):
							b["output_count"] = int(b.get("output_count", 0)) - 1

	# 5. Burn active generator fuel ticks
	for pos_var: Variant in buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = buildings[pos]
		if String(b.get("id", "")) == "generator":
			var ft: int = int(b.get("fuel_ticks", 0))
			if ft > 0:
				b["fuel_ticks"] = ft - 1

	# Re-evaluate power after burn tick so HUD/world immediately reflect depletion
	refresh_power()
	_check_victory()


func _check_victory() -> void:
	if contract_completed:
		return
	var pstate: int = int(power_info.get("state", PowerGrid.State.BLACKOUT))
	var gen_w: int = int(power_info.get("generation_w", 0))
	var el_powered: bool = bool(power_info.get("elevator_powered", false))
	if (
		elevator_cores >= 2
		and el_powered
		and pstate == PowerGrid.State.NORMAL
		and gen_w >= REQUIRED_ELEVATOR_WATTS
	):
		contract_completed = true
		contract_won.emit(tick_count)


func interact_at(pos: Vector2i) -> Dictionary:
	var panel_a: Vector2i = map_data["panel_a_pos"]
	var panel_b: Vector2i = map_data["panel_b_pos"]
	var el_pos: Vector2i = map_data["elevator_pos"]

	if pos == panel_a:
		if sector_a_stabilized:
			return {"success": true, "message": "Сектор А уже стабилизирован.", "event": "info"}
		var need_a: int = 2 - sector_a_panel_items
		var avail_a: int = get_backpack_count("reinforced_hull")
		if avail_a <= 0:
			return {
				"success": false,
				"message": "Нужен Усиленный корпус (%d/2)" % sector_a_panel_items,
				"event": "need_item",
			}
		var take_a: int = mini(need_a, avail_a)
		backpack["reinforced_hull"] = avail_a - take_a
		sector_a_panel_items += take_a
		if sector_a_panel_items >= 2:
			sector_a_stabilized = true
			var gate_a: Array = map_data["gate_a_tiles"]
			for gp_var: Variant in gate_a:
				if gp_var is Vector2i:
					var gp: Vector2i = gp_var
					tiles[MapGenerator.idx(gp.x, gp.y)] = MapGenerator.TileType.HAZARD_FLOOR
			sector_stabilized.emit("A")
			return {
				"success": true,
				"message": "Сектор А запитан! Пар отключён, шлюз к меди открыт.",
				"event": "sector_a_online",
			}
		return {
			"success": true,
			"message": "Установлен модуль в Сектор А (%d/2)." % sector_a_panel_items,
			"event": "insert",
		}

	if pos == panel_b:
		if sector_b_stabilized:
			return {"success": true, "message": "Сектор Б уже стабилизирован.", "event": "info"}
		var need_b: int = 2 - sector_b_panel_items
		var avail_b: int = get_backpack_count("copper_stabilizer")
		if avail_b <= 0:
			return {
				"success": false,
				"message": "Нужен Медный стабилизатор (%d/2)" % sector_b_panel_items,
				"event": "need_item",
			}
		var take_b: int = mini(need_b, avail_b)
		backpack["copper_stabilizer"] = avail_b - take_b
		sector_b_panel_items += take_b
		if sector_b_panel_items >= 2:
			sector_b_stabilized = true
			var gate_b: Array = map_data["gate_b_tiles"]
			for gp_var: Variant in gate_b:
				if gp_var is Vector2i:
					var gp: Vector2i = gp_var
					tiles[MapGenerator.idx(gp.x, gp.y)] = MapGenerator.TileType.HAZARD_FLOOR
			sector_stabilized.emit("B")
			return {
				"success": true,
				"message": "Сектор Б стабилизирован! Магнитное поле снято, кварц доступен.",
				"event": "sector_b_online",
			}
		return {
			"success": true,
			"message": "Установлен стабилизатор в Сектор Б (%d/2)." % sector_b_panel_items,
			"event": "insert",
		}

	if pos == el_pos:
		if elevator_cores < 2:
			var avail_c: int = get_backpack_count("launch_core")
			if avail_c > 0:
				var take_c: int = mini(2 - elevator_cores, avail_c)
				backpack["launch_core"] = avail_c - take_c
				elevator_cores += take_c
				_check_victory()
				if contract_completed:
					return {
						"success": true,
						"message": "Главный подъёмник запущен! Контракт выполнен.",
						"event": "victory",
					}
				return {
					"success": true,
					"message": "Ядро запуска загружено (%d/2)." % elevator_cores,
					"event": "insert",
				}
		_check_victory()
		if contract_completed:
			return {
				"success": true,
				"message": "Главный подъёмник запущен! Контракт выполнен.",
				"event": "victory",
			}
		if elevator_cores < 2:
			return {
				"success": false,
				"message": "Подъёмник: нужно Ядро запуска (%d/2)." % elevator_cores,
				"event": "need_item",
			}
		return {
			"success": false,
			"message": "Подведите кабель к подъёмнику и держите сеть >= 120 Вт без просадки.",
			"event": "need_power",
		}

	if not buildings.has(pos):
		return {"success": false, "message": "", "event": "none"}

	var b: Dictionary = buildings[pos]
	var bid: String = String(b.get("id", ""))
	match bid:
		"generator":
			var have_coal: int = get_backpack_count("coal")
			var cur_coal: int = int(b.get("coal", 0))
			var space: int = GENERATOR_COAL_MAX - cur_coal
			if have_coal > 0 and space > 0:
				var load_amt: int = mini(have_coal, space)
				backpack["coal"] = have_coal - load_amt
				b["coal"] = cur_coal + load_amt
				refresh_power()
				return {
					"success": true,
					"message": "Загружено %d угля в генератор." % load_amt,
					"event": "insert",
				}
			return {
				"success": false,
				"message": "Генератор: %d угля в буфере." % cur_coal,
				"event": "info",
			}

		"storage":
			var items: Dictionary = b["items"]
			var taken_total: int = 0
			for k_var: Variant in items.keys():
				var ik: String = String(k_var)
				var amt: int = int(items[k_var])
				if amt > 0:
					add_to_backpack(ik, amt)
					taken_total += amt
			items.clear()
			if taken_total > 0:
				return {
					"success": true,
					"message": "Забрано %d предм. из сундука." % taken_total,
					"event": "take",
				}
			return {"success": false, "message": "Сундук пуст.", "event": "info"}

		"miner":
			var out_m: String = String(b.get("output_item", ""))
			if out_m != "":
				add_to_backpack(out_m, 1)
				b["output_item"] = ""
				return {
					"success": true,
					"message": "Забрано: %s." % Recipes.get_item_name(out_m),
					"event": "take",
				}
			return {"success": false, "message": "В буре нет готовой руды.", "event": "info"}

		"smelter":
			var out_s: String = String(b.get("output_item", ""))
			if out_s != "":
				add_to_backpack(out_s, 1)
				b["output_item"] = ""
				return {
					"success": true,
					"message": "Забрано: %s." % Recipes.get_item_name(out_s),
					"event": "take",
				}
			# Otherwise try loading ore from backpack
			var cur_in: String = String(b.get("input_item", ""))
			var cur_cnt: int = int(b.get("input_count", 0))
			for ore: String in ["iron", "copper", "quartz"]:
				if cur_in != "" and cur_cnt > 0 and cur_in != ore:
					continue
				var have_ore: int = get_backpack_count(ore)
				if have_ore > 0 and cur_cnt < MACHINE_BUFFER_MAX:
					var amt_s: int = mini(have_ore, MACHINE_BUFFER_MAX - cur_cnt)
					backpack[ore] = have_ore - amt_s
					b["input_item"] = ore
					b["input_count"] = cur_cnt + amt_s
					return {
						"success": true,
						"message": "Загружено %d× %s в плавильню." % [amt_s, Recipes.get_item_name(ore)],
						"event": "insert",
					}
			return {"success": false, "message": "Плавильня пуста.", "event": "info"}

		"assembler":
			var rec: Dictionary = Recipes.get_assembler_recipe(String(b.get("recipe_id", "reinforced_hull")))
			var out_cnt: int = int(b.get("output_count", 0))
			if out_cnt > 0 and not rec.is_empty():
				var out_id: String = String(rec.get("output", ""))
				add_to_backpack(out_id, out_cnt)
				b["output_count"] = 0
				return {
					"success": true,
					"message": "Забрано %d× %s." % [out_cnt, Recipes.get_item_name(out_id)],
					"event": "take",
				}
			if not rec.is_empty():
				var req: Dictionary = rec["inputs"]
				var buf: Dictionary = b["inputs"]
				var loaded: int = 0
				for k_var: Variant in req.keys():
					var rk: String = String(k_var)
					var have_r: int = get_backpack_count(rk)
					var cur_r: int = int(buf.get(rk, 0))
					var space_r: int = MACHINE_BUFFER_MAX - cur_r
					if have_r > 0 and space_r > 0:
						var take_r: int = mini(have_r, space_r)
						backpack[rk] = have_r - take_r
						buf[rk] = cur_r + take_r
						loaded += take_r
				if loaded > 0:
					return {
						"success": true,
						"message": "Загружены компоненты в сборщик (%d)." % loaded,
						"event": "insert",
					}
			return {"success": false, "message": "Сборщик: нет ресурсов/продукции.", "event": "info"}

		"belt", "splitter":
			var bitem: String = String(b.get("item", ""))
			if bitem != "":
				add_to_backpack(bitem, 1)
				b["item"] = ""
				return {
					"success": true,
					"message": "Снято с ленты: %s." % Recipes.get_item_name(bitem),
					"event": "take",
				}
			return {"success": false, "message": "", "event": "none"}

	return {"success": false, "message": "", "event": "none"}


static func get_steam_pipe_state(pipe: Dictionary, elapsed_sec: float) -> Dictionary:
	var period: float = float(pipe.get("period", 3.5))
	var warn_dur: float = float(pipe.get("warn_dur", 1.0))
	var burst_dur: float = float(pipe.get("burst_dur", 0.8))
	var offset: float = float(pipe.get("phase_offset", 0.0))
	var phase: float = fposmod(elapsed_sec + offset, period)
	if phase < warn_dur:
		return {"state": "warn", "t": phase / warn_dur}
	if phase < warn_dur + burst_dur:
		return {"state": "burst", "t": (phase - warn_dur) / burst_dur}
	return {"state": "idle", "t": (phase - warn_dur - burst_dur) / maxf(0.01, period - warn_dur - burst_dur)}
