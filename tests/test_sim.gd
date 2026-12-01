extends SceneTree

var _failures: int = 0


func _init() -> void:
	_run_all()
	if _failures > 0:
		printerr("TESTS FAILED: %d failure(s)" % _failures)
		quit(1)
	else:
		print("ALL TESTS PASSED")
		quit(0)


func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % msg)


func _assert_eq_int(actual: int, expected: int, msg: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%d, actual=%d)" % [msg, expected, actual])


func _assert_eq_str(actual: String, expected: String, msg: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%s, actual=%s)" % [msg, expected, actual])


func _clear_hub_floor(sim: FactorySim, rect: Rect2i) -> void:
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			var p: Vector2i = Vector2i(x, y)
			sim.buildings.erase(p)
			sim.tiles[MapGenerator.idx(x, y)] = MapGenerator.TileType.FLOOR


func _run_all() -> void:
	_test_belt_chain_and_loop()
	_test_splitter_50_50()
	_test_miner_smelter_assembler_chain()
	_test_power_grid_brownout_blackout()
	_test_map_generator_seeds()
	_test_sector_stabilization_and_victory()


func _test_belt_chain_and_loop() -> void:
	var sim: FactorySim = FactorySim.new()
	sim.init_new_game(101)
	_clear_hub_floor(sim, Rect2i(7, 13, 12, 5))
	sim.add_to_backpack("belt", 30)
	sim.add_to_backpack("storage", 5)

	# Place 6 belts rightwards from (8, 15) to (13, 15), storage at (14, 15)
	for x: int in range(8, 14):
		_assert_true(sim.place_building("belt", Vector2i(x, 15), Recipes.DIR_RIGHT), "Place belt")
	_assert_true(sim.place_building("storage", Vector2i(14, 15), Recipes.DIR_RIGHT), "Place storage")

	# Seed 4 contiguous items at x = 8, 9, 10, 11 (zero gaps)
	for x: int in range(8, 12):
		var b: Dictionary = sim.buildings[Vector2i(x, 15)]
		b["item"] = "iron"

	# Step 1: all 4 move 1 tile synchronously (9, 10, 11, 12) without gaps or duplication
	sim.step_tick()
	for x: int in range(9, 13):
		var b: Dictionary = sim.buildings[Vector2i(x, 15)]
		_assert_eq_str(String(b["item"]), "iron", "Belt at x=%d should hold iron after 1 tick" % x)
	_assert_eq_str(String(sim.buildings[Vector2i(8, 15)]["item"]), "", "Belt at x=8 cleared")

	# Step 5 more ticks -> all 4 arrive in storage without loss or duplication
	for _t: int in range(5):
		sim.step_tick()
	var st: Dictionary = sim.buildings[Vector2i(14, 15)]
	_assert_eq_int(int(st["items"].get("iron", 0)), 4, "Storage received exact 4 items")
	for x: int in range(8, 14):
		_assert_eq_str(String(sim.buildings[Vector2i(x, 15)]["item"]), "", "Belts empty after transfer")

	# Closed 2x2 belt loop fully filled -> rotates cleanly without losing items
	_clear_hub_floor(sim, Rect2i(8, 13, 4, 4))
	_assert_true(sim.place_building("belt", Vector2i(9, 14), Recipes.DIR_RIGHT), "Loop belt 0")
	_assert_true(sim.place_building("belt", Vector2i(10, 14), Recipes.DIR_DOWN), "Loop belt 1")
	_assert_true(sim.place_building("belt", Vector2i(10, 15), Recipes.DIR_LEFT), "Loop belt 2")
	_assert_true(sim.place_building("belt", Vector2i(9, 15), Recipes.DIR_UP), "Loop belt 3")
	sim.buildings[Vector2i(9, 14)]["item"] = "coal"
	sim.buildings[Vector2i(10, 14)]["item"] = "iron"
	sim.buildings[Vector2i(10, 15)]["item"] = "copper"
	sim.buildings[Vector2i(9, 15)]["item"] = "quartz"
	sim.step_tick()
	_assert_eq_str(String(sim.buildings[Vector2i(10, 14)]["item"]), "coal", "Loop rotated coal")
	_assert_eq_str(String(sim.buildings[Vector2i(10, 15)]["item"]), "iron", "Loop rotated iron")
	_assert_eq_str(String(sim.buildings[Vector2i(9, 15)]["item"]), "copper", "Loop rotated copper")
	_assert_eq_str(String(sim.buildings[Vector2i(9, 14)]["item"]), "quartz", "Loop rotated quartz")


func _test_splitter_50_50() -> void:
	var sim: FactorySim = FactorySim.new()
	sim.init_new_game(102)
	_clear_hub_floor(sim, Rect2i(7, 13, 10, 6))
	sim.add_to_backpack("belt", 20)
	sim.add_to_backpack("splitter", 2)
	sim.add_to_backpack("storage", 4)

	# Feeder belt (9, 15) -> Splitter (10, 15) facing RIGHT
	# Output 0 (RIGHT) -> Belt (11, 15) -> Storage A (12, 15)
	# Output 1 (DOWN)  -> Belt (10, 16) -> Storage B (10, 17)
	_assert_true(sim.place_building("belt", Vector2i(9, 15), Recipes.DIR_RIGHT), "Feeder belt")
	_assert_true(sim.place_building("splitter", Vector2i(10, 15), Recipes.DIR_RIGHT), "Splitter")
	_assert_true(sim.place_building("belt", Vector2i(11, 15), Recipes.DIR_RIGHT), "Out belt A")
	_assert_true(sim.place_building("storage", Vector2i(12, 15), Recipes.DIR_RIGHT), "Storage A")
	_assert_true(sim.place_building("belt", Vector2i(10, 16), Recipes.DIR_DOWN), "Out belt B")
	_assert_true(sim.place_building("storage", Vector2i(10, 17), Recipes.DIR_DOWN), "Storage B")

	# Feed 10 items, 1 every 2 ticks
	for i: int in range(10):
		sim.buildings[Vector2i(9, 15)]["item"] = "iron_plate"
		sim.step_tick()
		sim.step_tick()
	for _t: int in range(6):
		sim.step_tick()

	var count_a: int = int(sim.buildings[Vector2i(12, 15)]["items"].get("iron_plate", 0))
	var count_b: int = int(sim.buildings[Vector2i(10, 17)]["items"].get("iron_plate", 0))
	_assert_eq_int(count_a, 5, "Splitter output A received 5 items")
	_assert_eq_int(count_b, 5, "Splitter output B received 5 items")


func _test_miner_smelter_assembler_chain() -> void:
	var sim: FactorySim = FactorySim.new()
	sim.init_new_game(103)
	_clear_hub_floor(sim, Rect2i(7, 12, 12, 8))
	sim.add_to_backpack("generator", 2)
	sim.add_to_backpack("miner", 4)
	sim.add_to_backpack("smelter", 4)
	sim.add_to_backpack("assembler", 2)
	sim.add_to_backpack("belt", 20)
	sim.add_to_backpack("storage", 2)
	sim.add_to_backpack("coal", 20)

	# Generator at (10, 14) with coal
	_assert_true(sim.place_building("generator", Vector2i(10, 14), Recipes.DIR_RIGHT), "Place generator")
	sim.buildings[Vector2i(10, 14)]["coal"] = 10

	# Iron vein at (8, 15) -> Miner -> Smelter (9, 15) -> Assembler (10, 15)
	sim.tiles[MapGenerator.idx(8, 15)] = MapGenerator.TileType.VEIN_IRON
	_assert_true(sim.place_building("miner", Vector2i(8, 15), Recipes.DIR_RIGHT), "Place iron miner")
	_assert_true(sim.place_building("smelter", Vector2i(9, 15), Recipes.DIR_RIGHT), "Place iron smelter")

	# Copper vein at (10, 17) -> Miner (UP) -> Smelter (10, 16) (UP) -> Assembler (10, 15) (RIGHT) -> Storage (11, 15)
	sim.tiles[MapGenerator.idx(10, 17)] = MapGenerator.TileType.VEIN_COPPER
	_assert_true(sim.place_building("miner", Vector2i(10, 17), Recipes.DIR_UP), "Place copper miner")
	_assert_true(sim.place_building("smelter", Vector2i(10, 16), Recipes.DIR_UP), "Place copper smelter")
	_assert_true(sim.place_building("assembler", Vector2i(10, 15), Recipes.DIR_RIGHT), "Place assembler")
	_assert_true(sim.set_assembler_recipe(Vector2i(10, 15), "copper_stabilizer"), "Set copper_stabilizer recipe")
	_assert_true(sim.place_building("storage", Vector2i(11, 15), Recipes.DIR_RIGHT), "Place storage")

	# Total load = 2 miners (20W) + 2 smelters (30W) + 1 assembler (20W) = 70W <= 80W (NORMAL)
	sim.refresh_power()
	_assert_eq_int(int(sim.power_info["state"]), PowerGrid.State.NORMAL, "Chain power is NORMAL")
	_assert_eq_int(int(sim.power_info["consumption_w"]), 70, "Chain consumption is 70W")

	# Run 40 ticks (enough for 2+ copper_stabilizer crafts: miner 5 + smelter 4 + assembler 6)
	for _t: int in range(40):
		sim.step_tick()

	var produced: int = int(sim.buildings[Vector2i(11, 15)]["items"].get("copper_stabilizer", 0))
	_assert_true(produced >= 2, "Produced >= 2 copper_stabilizer via full automated chain (got %d)" % produced)


func _test_power_grid_brownout_blackout() -> void:
	var sim: FactorySim = FactorySim.new()
	sim.init_new_game(104)
	_clear_hub_floor(sim, Rect2i(7, 12, 16, 8))
	sim.add_to_backpack("generator", 2)
	sim.add_to_backpack("pylon", 10)
	sim.add_to_backpack("smelter", 10)
	sim.add_to_backpack("coal", 10)

	# Generator at (8, 15) with exactly 1 coal (32 ticks)
	_assert_true(sim.place_building("generator", Vector2i(8, 15), Recipes.DIR_RIGHT), "Gen")
	sim.buildings[Vector2i(8, 15)]["coal"] = 1

	# Pylon at (14, 15) -> distance = 6 (connected!)
	_assert_true(sim.place_building("pylon", Vector2i(14, 15), Recipes.DIR_RIGHT), "Pylon at dist 6")
	# Pylon at (21, 15) -> distance = 7 from (14, 15) (disconnected!)
	_assert_true(sim.place_building("pylon", Vector2i(21, 15), Recipes.DIR_RIGHT), "Pylon at dist 7")
	sim.refresh_power()
	var powered_nodes: Dictionary = sim.power_info["powered_nodes"]
	_assert_true(powered_nodes.has(Vector2i(14, 15)), "Pylon at 6 tiles connected via BFS")
	_assert_true(not powered_nodes.has(Vector2i(21, 15)), "Pylon at 7 tiles NOT connected")

	# Overload (> 80W): 1 pylon (5W) + 6 smelters (90W) = 95W > 80W -> BROWNOUT
	for i: int in range(6):
		_assert_true(sim.place_building("smelter", Vector2i(9 + i, 14), Recipes.DIR_RIGHT), "Smelter %d" % i)
	sim.refresh_power()
	_assert_eq_int(int(sim.power_info["state"]), PowerGrid.State.BROWNOUT, "Grid enters BROWNOUT on >80W")

	# Verify Smelter slows to half speed (8 ticks instead of 4) in BROWNOUT
	var s0: Dictionary = sim.buildings[Vector2i(9, 14)]
	s0["input_item"] = "iron"
	s0["input_count"] = 1
	for _t: int in range(4):
		sim.step_tick()
	_assert_eq_str(String(s0["output_item"]), "", "Smelter NOT done at 4 ticks in BROWNOUT")
	for _t: int in range(4):
		sim.step_tick()
	_assert_eq_str(String(s0["output_item"]), "iron_plate", "Smelter finishes at 8 ticks in BROWNOUT")

	# Run remaining 24 ticks of the 32-tick coal -> BLACKOUT
	for _t: int in range(24):
		sim.step_tick()
	_assert_eq_int(int(sim.power_info["state"]), PowerGrid.State.BLACKOUT, "Grid enters BLACKOUT after 32 ticks")
	_assert_eq_int(int(sim.power_info["generation_w"]), 0, "Generation is 0W in BLACKOUT")
	_assert_eq_int(Array(sim.power_info["powered_pylons"]).size(), 0, "No powered pylons in BLACKOUT")

	# Verify Smelter does NOT progress in BLACKOUT
	var s1: Dictionary = sim.buildings[Vector2i(10, 14)]
	s1["input_item"] = "iron"
	s1["input_count"] = 1
	for _t: int in range(10):
		sim.step_tick()
	_assert_eq_str(String(s1["output_item"]), "", "Smelter halted during BLACKOUT")


func _test_map_generator_seeds() -> void:
	for s: int in [1, 42, 777, 2026]:
		var md: Dictionary = MapGenerator.generate(s)
		_assert_eq_int(int(md["width"]), 40, "Map width 40")
		_assert_eq_int(int(md["height"]), 32, "Map height 32")
		_assert_true(MapGenerator.verify_connectivity(md), "Seed %d passes BFS connectivity" % s)
		_assert_true(Array(md["steam_pipes"]).size() == 2, "2 steam pipes in Sector A")
		_assert_true(Array(md["coal_veins"]).size() >= 4, "Coal veins present")
		_assert_true(Array(md["iron_veins"]).size() >= 4, "Iron veins present")
		_assert_true(Array(md["copper_veins"]).size() >= 4, "Copper veins present")
		_assert_true(Array(md["quartz_veins"]).size() >= 4, "Quartz veins present")


func _test_sector_stabilization_and_victory() -> void:
	var sim: FactorySim = FactorySim.new()
	sim.init_new_game(42)

	# Test Sector A stabilization
	var pa: Vector2i = sim.map_data["panel_a_pos"]
	sim.add_to_backpack("reinforced_hull", 2)
	var res_a: Dictionary = sim.interact_at(pa)
	_assert_true(bool(res_a["success"]), "Sector A panel interaction succeeds")
	_assert_true(sim.sector_a_stabilized, "Sector A stabilized")
	var gate_a: Array = sim.map_data["gate_a_tiles"]
	for gp_var: Variant in gate_a:
		var gp: Vector2i = gp_var
		_assert_true(not sim.is_tile_solid_for_player(gp), "Gate A opened after stabilization")

	# Test Sector B stabilization
	var pb: Vector2i = sim.map_data["panel_b_pos"]
	sim.add_to_backpack("copper_stabilizer", 2)
	var res_b: Dictionary = sim.interact_at(pb)
	_assert_true(bool(res_b["success"]), "Sector B panel interaction succeeds")
	_assert_true(sim.sector_b_stabilized, "Sector B stabilized")

	# Test Sector V victory condition: needs >= 120W NORMAL + connected pylon + 2 launch_core
	var el: Vector2i = sim.map_data["elevator_pos"]
	sim.add_to_backpack("launch_core", 2)
	sim.add_to_backpack("generator", 1)
	sim.add_to_backpack("coal", 5)
	sim.add_to_backpack("pylon", 6)

	# Place 2nd generator in Hub to reach 160W (>= 120W)
	var gen2_pos: Vector2i = Vector2i(13, 18)
	_assert_true(sim.place_building("generator", gen2_pos, Recipes.DIR_RIGHT), "Place 2nd generator")
	sim.buildings[gen2_pos]["coal"] = 5

	# Chain pylons south from (13, 18) to elevator (14, 27): (13, 22), (14, 26)
	_assert_true(sim.place_building("pylon", Vector2i(13, 22), Recipes.DIR_RIGHT), "Pylon south 1")
	_assert_true(sim.place_building("pylon", Vector2i(14, 26), Recipes.DIR_RIGHT), "Pylon south 2")
	sim.refresh_power()
	_assert_true(bool(sim.power_info["elevator_powered"]), "Elevator powered by pylon chain")

	var res_v: Dictionary = sim.interact_at(el)
	_assert_true(bool(res_v["success"]), "Elevator launch_core interaction succeeds")
	_assert_true(sim.contract_completed, "Contract completed when >=120W NORMAL + 2 cores + pylon")
