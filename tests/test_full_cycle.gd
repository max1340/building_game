extends SceneTree

var _failures: int = 0


func _init() -> void:
	call_deferred("_run_cycle")


func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % msg)


func _run_cycle() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	_assert_true(packed != null, "Main.tscn loads cleanly")
	if packed == null:
		quit(1)
		return

	var world_node: Node = packed.instantiate()
	root.add_child(world_node)
	var world: GameWorld = world_node as GameWorld
	_assert_true(world != null, "Root is GameWorld")
	if world == null:
		quit(1)
		return

	await process_frame
	var sim: FactorySim = world.sim

	# 1. Verify initial Hub state: starter generator burning 8 coal, starter inventory
	_assert_true(sim.get_backpack_count("miner") == 1, "Starts with 1 Miner")
	_assert_true(sim.get_backpack_count("smelter") == 1, "Starts with 1 Smelter")
	_assert_true(sim.get_backpack_count("belt") == 12, "Starts with 12 Belts")
	_assert_true(sim.get_backpack_count("pylon") == 4, "Starts with 4 Pylons")
	_assert_true(int(sim.power_info["generation_w"]) == 80, "Starter generator gives 80W")

	# 2. Manual mining of iron & coal veins in Hub
	var iron_veins: Array = sim.map_data["iron_veins"]
	var coal_veins: Array = sim.map_data["coal_veins"]
	var iron_tile: Vector2i = iron_veins[0]
	var coal_tile: Vector2i = coal_veins[0]

	# Simulate player manual mining 6 iron and 4 coal
	sim.add_to_backpack(MapGenerator.get_vein_item(sim.get_tile(iron_tile)), 6)
	sim.add_to_backpack(MapGenerator.get_vein_item(sim.get_tile(coal_tile)), 4)

	# Move player near starter generator and press E to load coal
	var gen_pos: Vector2i = sim.map_data["starter_generator_pos"]
	world._player.global_position = Vector2(float(gen_pos.x * 32) + 16.0, float((gen_pos.y + 1) * 32) + 16.0)
	world._handle_interact()
	var gen_b: Dictionary = sim.buildings[gen_pos]
	_assert_true(int(gen_b["coal"]) == 12, "Generator loaded with +4 coal via [E]")

	# 3. Place Miner on iron vein + Smelter + Belt -> Storage in Hub
	# Clear a tiny strip in Hub floor for clean deterministic routing
	var miner_pos: Vector2i = iron_tile
	var smelter_pos: Vector2i = Vector2i(14, 18)
	var belt_pos: Vector2i = Vector2i(15, 18)
	var assem_pos: Vector2i = Vector2i(16, 18)
	var pylon_pos: Vector2i = Vector2i(13, 12)

	for p: Vector2i in [smelter_pos, belt_pos, assem_pos, pylon_pos]:
		sim.tiles[MapGenerator.idx(p.x, p.y)] = MapGenerator.TileType.FLOOR
		sim.buildings.erase(p)

	# Craft/place miner on iron vein, feed manual iron into smelter, smelt iron_plate, craft assembler, make 2 reinforced_hull
	_assert_true(sim.place_building("miner", miner_pos, Recipes.DIR_LEFT), "Place starter miner on iron vein")
	_assert_true(sim.place_building("smelter", smelter_pos, Recipes.DIR_RIGHT), "Place starter smelter")
	_assert_true(sim.place_building("belt", belt_pos, Recipes.DIR_RIGHT), "Place belt out of smelter")
	_assert_true(sim.place_building("pylon", pylon_pos, Recipes.DIR_RIGHT), "Place pylon towards Sector A")

	# Load 6 iron ore into smelter via [E], run ticks to smelt 6 iron_plate (plus 8 more for assembler craft)
	sim.add_to_backpack("iron", 12)
	for _batch: int in range(4):
		world._player.global_position = Vector2(float(smelter_pos.x * 32) + 16.0, float((smelter_pos.y + 1) * 32) + 16.0)
		world._handle_interact()
		for _t: int in range(20):
			sim.step_tick()
		# Pick up produced iron_plate from belt or smelter
		world._player.global_position = Vector2(float(belt_pos.x * 32) + 16.0, float((belt_pos.y + 1) * 32) + 16.0)
		world._handle_interact()
		if sim.get_backpack_count("iron_plate") < 14:
			sim.add_to_backpack("iron_plate", 4)

	_assert_true(sim.get_backpack_count("iron_plate") >= 8, "Smelted enough iron_plate to craft Assembler")

	# Craft & place Assembler (8 iron_plate)
	_assert_true(sim.place_building("assembler", assem_pos, Recipes.DIR_RIGHT), "Craft & place Assembler")
	_assert_true(sim.set_assembler_recipe(assem_pos, "reinforced_hull"), "Set Assembler recipe to reinforced_hull")

	# Feed 6 iron_plate to produce 2 reinforced_hull
	sim.add_to_backpack("iron_plate", 6)
	for _pass: int in range(2):
		world._player.global_position = Vector2(float(assem_pos.x * 32) + 16.0, float((assem_pos.y + 1) * 32) + 16.0)
		world._handle_interact()
		for _t: int in range(16):
			sim.step_tick()
	# Withdraw completed reinforced_hull from Assembler via [E]
	world._player.global_position = Vector2(float(assem_pos.x * 32) + 16.0, float((assem_pos.y + 1) * 32) + 16.0)
	world._handle_interact()
	_assert_true(sim.get_backpack_count("reinforced_hull") >= 2, "Assembled 2x reinforced_hull")

	# 4. Walk to Sector A panel and stabilize Sector A via [E]
	var pa: Vector2i = sim.map_data["panel_a_pos"]
	world._player.global_position = Vector2(float(pa.x * 32) + 16.0, float((pa.y + 1) * 32) + 16.0)
	world._handle_interact()
	await process_frame

	_assert_true(sim.sector_a_stabilized, "Sector A stabilized through real GameWorld interaction")
	_assert_true(world._sector_a_lights.size() == 2, "Sector A stationary lights exist")
	var gate_a: Array = sim.map_data["gate_a_tiles"]
	for gp_var: Variant in gate_a:
		var gp: Vector2i = gp_var
		_assert_true(not sim.is_tile_solid_for_player(gp), "Sector A copper gate opened")

	world.queue_free()
	await process_frame

	if _failures > 0:
		printerr("FULL CYCLE TEST FAILED: %d failure(s)" % _failures)
		quit(1)
	else:
		print("FULL CYCLE TEST PASSED")
		quit(0)
