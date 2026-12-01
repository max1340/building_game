class_name GameWorld
extends Node2D

const TS: int = MapGenerator.TILE_SIZE
const INTERACT_RANGE_PX: float = 82.0
const MINE_INTERVAL: float = 0.45

var sim: FactorySim = FactorySim.new()
var assets: ProceduralAssets
var audio: ProceduralAudio

var _tile_layer: TileMapLayer
var _canvas_mod: CanvasModulate
var _wall_physics_root: Node2D
var _building_physics_root: Node2D
var _occluder_root: Node2D
var _static_light_root: Node2D
var _pylon_light_root: Node2D
var _renderer: WorldRenderer
var _player: PlayerController
var _camera: Camera2D
var _hud: GameHUD

var _sector_a_lights: Array[PointLight2D] = []
var _sector_b_lights: Array[PointLight2D] = []
var _pylon_lights: Dictionary = {}
var _building_colliders: Dictionary = {}

var _tick_accum: float = 0.0
var _elapsed_time: float = 0.0
var _camera_trauma: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _selected_building: String = ""
var _build_dir: int = Recipes.DIR_RIGHT
var _lmb_held: bool = false
var _belt_drag_active: bool = false
var _belt_last_tile: Vector2i = Vector2i(-1, -1)
var _mine_timer: float = 0.0


func _ready() -> void:
	_shake_rng.seed = 404
	assets = ProceduralAssets.new()

	_tile_layer = TileMapLayer.new()
	_tile_layer.tile_set = assets.tile_set
	_tile_layer.z_index = 0
	add_child(_tile_layer)

	_canvas_mod = CanvasModulate.new()
	_canvas_mod.color = Color("#161A20")
	add_child(_canvas_mod)

	_wall_physics_root = Node2D.new()
	add_child(_wall_physics_root)

	_building_physics_root = Node2D.new()
	add_child(_building_physics_root)

	_occluder_root = Node2D.new()
	add_child(_occluder_root)

	_static_light_root = Node2D.new()
	add_child(_static_light_root)

	_pylon_light_root = Node2D.new()
	add_child(_pylon_light_root)

	_renderer = WorldRenderer.new()
	add_child(_renderer)

	_player = PlayerController.new()
	add_child(_player)
	_player.setup_lights(assets)
	_player.suit_evacuated.connect(_on_player_evacuated)
	_player.steam_hit_taken.connect(_on_steam_hit_taken)
	_player.low_charge_warning.connect(_on_low_charge_warning)

	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.35, 1.35)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 9.0
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = MapGenerator.MAP_W * TS
	_camera.limit_bottom = MapGenerator.MAP_H * TS
	add_child(_camera)

	audio = ProceduralAudio.new()
	add_child(audio)

	_hud = GameHUD.new()
	add_child(_hud)
	_hud.building_selected.connect(_on_hud_building_selected)
	_hud.assembler_recipe_selected.connect(_on_hud_recipe_selected)
	_hud.machine_interact_requested.connect(_on_hud_machine_interact)
	_hud.new_run_requested.connect(_on_new_run_requested)

	start_new_run(42)


func start_new_run(new_seed: int) -> void:
	sim.init_new_game(new_seed)
	_tick_accum = 0.0
	_elapsed_time = 0.0
	_camera_trauma = 0.0
	_selected_building = ""
	_build_dir = Recipes.DIR_RIGHT
	_belt_drag_active = false
	_mine_timer = 0.0

	var hub_center: Vector2i = sim.map_data["hub_center"]
	var spawn_world: Vector2 = Vector2(float(hub_center.x * TS) + 16.0, float(hub_center.y * TS) + 16.0)
	_player.global_position = spawn_world
	_player.suit_charge = 100.0
	_player.evac_lock_timer = 0.0
	_player.velocity = Vector2.ZERO
	_camera.global_position = spawn_world

	_renderer.setup(sim, assets)
	_hud.setup(sim, assets)
	_hud.select_building("")

	_sync_tilemap()
	_rebuild_wall_physics_and_occluders()
	_rebuild_static_lights()
	_sync_building_colliders_and_lights()


func _sync_tilemap() -> void:
	_tile_layer.clear()
	for y: int in range(MapGenerator.MAP_H):
		for x: int in range(MapGenerator.MAP_W):
			var t: int = sim.tiles[MapGenerator.idx(x, y)]
			_tile_layer.set_cell(Vector2i(x, y), 0, Vector2i(t, 0))


func _clear_children(node: Node) -> void:
	for ch: Node in node.get_children():
		ch.queue_free()


func _rebuild_wall_physics_and_occluders() -> void:
	_clear_children(_wall_physics_root)
	_clear_children(_occluder_root)

	# Horizontal greedy runs for walls and closed gates
	for y: int in range(MapGenerator.MAP_H):
		var x: int = 0
		while x < MapGenerator.MAP_W:
			var t: int = sim.get_tile(Vector2i(x, y))
			if not MapGenerator.is_tile_solid(t, sim.sector_a_stabilized, sim.sector_b_stabilized):
				x += 1
				continue
			var x_start: int = x
			while x < MapGenerator.MAP_W:
				var nt: int = sim.get_tile(Vector2i(x, y))
				if not MapGenerator.is_tile_solid(nt, sim.sector_a_stabilized, sim.sector_b_stabilized):
					break
				x += 1
			var x_end: int = x - 1
			var span_w: float = float((x_end - x_start + 1) * TS)

			var sb: StaticBody2D = StaticBody2D.new()
			sb.collision_layer = 1
			sb.position = Vector2(float(x_start * TS) + span_w * 0.5, float(y * TS) + 16.0)
			var cs: CollisionShape2D = CollisionShape2D.new()
			var rect: RectangleShape2D = RectangleShape2D.new()
			rect.size = Vector2(span_w, float(TS))
			cs.shape = rect
			sb.add_child(cs)
			_wall_physics_root.add_child(sb)

			# Light occluder inset 2px so wall tops catch warm light while casting shadows
			var occ: LightOccluder2D = LightOccluder2D.new()
			var poly: OccluderPolygon2D = OccluderPolygon2D.new()
			poly.cull_mode = OccluderPolygon2D.CULL_CLOCKWISE
			var lx0: float = float(x_start * TS) + 2.0
			var lx1: float = float((x_end + 1) * TS) - 2.0
			var ly0: float = float(y * TS) + 2.0
			var ly1: float = float((y + 1) * TS) - 2.0
			poly.polygon = PackedVector2Array([
				Vector2(lx0, ly0),
				Vector2(lx1, ly0),
				Vector2(lx1, ly1),
				Vector2(lx0, ly1),
			])
			occ.occluder = poly
			_occluder_root.add_child(occ)

	# Solid colliders for fixed terminals
	for t_pos: Vector2i in [
		sim.map_data["panel_a_pos"],
		sim.map_data["panel_b_pos"],
		sim.map_data["elevator_pos"],
	]:
		var tsb: StaticBody2D = StaticBody2D.new()
		tsb.collision_layer = 1
		tsb.position = Vector2(float(t_pos.x * TS) + 16.0, float(t_pos.y * TS) + 16.0)
		var tcs: CollisionShape2D = CollisionShape2D.new()
		var trect: RectangleShape2D = RectangleShape2D.new()
		trect.size = Vector2(28.0, 28.0)
		tcs.shape = trect
		tsb.add_child(tcs)
		_wall_physics_root.add_child(tsb)


func _make_sector_light(world_pos: Vector2, energy: float, scale_val: float) -> PointLight2D:
	var pl: PointLight2D = PointLight2D.new()
	pl.texture = assets.light_radial
	pl.position = world_pos
	pl.color = Color("#FFCF87")
	pl.energy = energy
	pl.texture_scale = scale_val
	pl.shadow_enabled = true
	pl.shadow_color = Color(0.0, 0.0, 0.0, 0.82)
	pl.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_static_light_root.add_child(pl)
	return pl


func _rebuild_static_lights() -> void:
	_clear_children(_static_light_root)
	_sector_a_lights.clear()
	_sector_b_lights.clear()

	# Central Hub lights (always lit at start)
	var hc: Vector2i = sim.map_data["hub_center"]
	_make_sector_light(Vector2(float((hc.x - 3) * TS), float((hc.y - 2) * TS)), 0.95, 1.85)
	_make_sector_light(Vector2(float((hc.x + 4) * TS), float((hc.y + 2) * TS)), 0.95, 1.85)

	# Sector A stationary lights (activated upon stabilization)
	var e_a: float = 0.95 if sim.sector_a_stabilized else 0.0
	_sector_a_lights.append(_make_sector_light(Vector2(14.0 * TS, 4.5 * TS), e_a, 1.75))
	_sector_a_lights.append(_make_sector_light(Vector2(20.0 * TS, 4.0 * TS), e_a, 1.40))

	# Sector B stationary lights (activated upon stabilization)
	var e_b: float = 0.95 if sim.sector_b_stabilized else 0.0
	_sector_b_lights.append(_make_sector_light(Vector2(29.0 * TS, 15.0 * TS), e_b, 1.85))
	_sector_b_lights.append(_make_sector_light(Vector2(35.5 * TS, 16.0 * TS), e_b, 1.40))


func _sync_building_colliders_and_lights() -> void:
	# Remove deleted colliders
	var to_del_col: Array[Vector2i] = []
	for pos_var: Variant in _building_colliders.keys():
		var pos: Vector2i = pos_var
		if not sim.buildings.has(pos):
			to_del_col.append(pos)
	for pos: Vector2i in to_del_col:
		var node: Node = _building_colliders[pos]
		node.queue_free()
		_building_colliders.erase(pos)

	# Remove deleted pylon lights
	var to_del_light: Array[Vector2i] = []
	for pos_var: Variant in _pylon_lights.keys():
		var pos: Vector2i = pos_var
		var keep: bool = sim.buildings.has(pos) and String(sim.buildings[pos].get("id", "")) == "pylon"
		if not keep:
			var lnode: Node = _pylon_lights[pos]
			lnode.queue_free()
			to_del_light.append(pos)
	for pos: Vector2i in to_del_light:
		_pylon_lights.erase(pos)

	# Add missing colliders and pylon lights
	for pos_var: Variant in sim.buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = sim.buildings[pos]
		var bid: String = String(b.get("id", ""))

		if Recipes.is_building_solid(bid) and not _building_colliders.has(pos):
			var sb: StaticBody2D = StaticBody2D.new()
			sb.collision_layer = 1
			sb.position = Vector2(float(pos.x * TS) + 16.0, float(pos.y * TS) + 16.0)
			var cs: CollisionShape2D = CollisionShape2D.new()
			var rect: RectangleShape2D = RectangleShape2D.new()
			rect.size = Vector2(26.0, 26.0)
			cs.shape = rect
			sb.add_child(cs)
			_building_physics_root.add_child(sb)
			_building_colliders[pos] = sb

		if bid == "pylon" and not _pylon_lights.has(pos):
			var pl: PointLight2D = PointLight2D.new()
			pl.texture = assets.light_radial
			pl.position = Vector2(float(pos.x * TS) + 16.0, float(pos.y * TS) + 16.0)
			pl.color = Color("#FFCF87")
			pl.texture_scale = (PowerGrid.PYLON_LIGHT_RADIUS * float(TS) * 2.0) / 256.0
			pl.energy = 0.0
			pl.shadow_enabled = true
			pl.shadow_color = Color(0.0, 0.0, 0.0, 0.82)
			pl.shadow_filter = Light2D.SHADOW_FILTER_PCF5
			_pylon_light_root.add_child(pl)
			_pylon_lights[pos] = pl


func _process(delta: float) -> void:
	_elapsed_time += delta

	# Simulation discrete ticks at 4 Hz
	_tick_accum += delta
	while _tick_accum >= FactorySim.TICK_INTERVAL:
		_tick_accum -= FactorySim.TICK_INTERVAL
		sim.step_tick()

	var p_tile: Vector2i = _world_to_tile(_player.global_position)
	var m_tile: Vector2i = _world_to_tile(get_global_mouse_position())

	# Update player environmental lighting & magnetic field checks
	var in_safe: bool = _is_player_in_safe_light(p_tile)
	var in_mag: bool = (not sim.sector_b_stabilized) and sim.get_tile(p_tile) == MapGenerator.TileType.MAG_FLOOR
	_player.in_safe_light = in_safe
	_player.in_mag_zone = in_mag

	# Sector A steam jet hazard
	_check_steam_hazard()

	# Manual mining when LMB held in Hands mode
	_process_manual_mining(delta, m_tile)

	# Update pylon PointLight2D energies
	_update_pylon_lights()

	# Smooth camera follow + steam trauma shake
	var shake_offset: Vector2 = Vector2.ZERO
	if _camera_trauma > 0.0:
		_camera_trauma = maxf(0.0, _camera_trauma - delta * 2.2)
		var mag: float = _camera_trauma * _camera_trauma * 10.0
		shake_offset = Vector2(
			_shake_rng.randf_range(-mag, mag),
			_shake_rng.randf_range(-mag, mag)
		)
	_camera.global_position = _player.global_position
	_camera.offset = shake_offset

	# Update WorldRenderer & HUD
	var prompt_data: Dictionary = _find_nearest_interactable()
	_renderer.selected_building = _selected_building
	_renderer.build_dir = _build_dir
	_renderer.hover_tile = m_tile
	_renderer.player_tile = p_tile
	_renderer.interact_prompt_pos = prompt_data["pos"]
	_renderer.interact_prompt_text = String(prompt_data["text"])
	_renderer.refresh_visuals(_tick_accum / FactorySim.TICK_INTERVAL, _elapsed_time)

	_hud.update_hud(
		_player.suit_charge,
		_player.evac_lock_timer,
		_elapsed_time,
		in_safe,
		in_mag,
		delta
	)


func _is_player_in_safe_light(p_tile: Vector2i) -> bool:
	var hub_rect: Rect2i = sim.map_data["hub_rect"]
	if hub_rect.has_point(p_tile):
		return true
	if sim.sector_a_stabilized:
		var sa: Rect2i = sim.map_data["sector_a_rect"]
		var sa_alc: Rect2i = sim.map_data["sector_a_alcove"]
		if sa.has_point(p_tile) or sa_alc.has_point(p_tile):
			return true
	if sim.sector_b_stabilized:
		var sb: Rect2i = sim.map_data["sector_b_rect"]
		if sb.has_point(p_tile):
			return true

	var p_info: Dictionary = sim.power_info
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))
	if p_state == PowerGrid.State.BLACKOUT:
		return false

	var max_dist_sq: float = pow(PowerGrid.PYLON_LIGHT_RADIUS * float(TS), 2.0)
	var powered_pylons: Array = p_info.get("powered_pylons", [])
	for py_var: Variant in powered_pylons:
		if py_var is Vector2i:
			var py: Vector2i = py_var
			var center: Vector2 = Vector2(float(py.x * TS) + 16.0, float(py.y * TS) + 16.0)
			if _player.global_position.distance_squared_to(center) <= max_dist_sq:
				return true

	var active_gens: Array = p_info.get("active_generators", [])
	for g_var: Variant in active_gens:
		if g_var is Vector2i:
			var gp: Vector2i = g_var
			var g_center: Vector2 = Vector2(float(gp.x * TS) + 16.0, float(gp.y * TS) + 16.0)
			if _player.global_position.distance_squared_to(g_center) <= max_dist_sq:
				return true

	return false


func _check_steam_hazard() -> void:
	if sim.sector_a_stabilized:
		return
	var pipes: Array = sim.map_data["steam_pipes"]
	var p_pos: Vector2 = _player.global_position
	for pipe_var: Variant in pipes:
		var pipe: Dictionary = pipe_var
		var st: Dictionary = FactorySim.get_steam_pipe_state(pipe, _elapsed_time)
		if String(st["state"]) != "burst":
			continue
		var py: int = int(pipe["y"])
		var xs: int = int(pipe["x_start"])
		var xe: int = int(pipe["x_end"])
		var hit_rect: Rect2 = Rect2(
			float(xs * TS) + 4.0,
			float(py * TS) + 4.0,
			float((xe - xs + 1) * TS) - 8.0,
			float(TS) + 4.0
		)
		if hit_rect.has_point(p_pos):
			_player.apply_steam_hit(Vector2(0.0, 1.0))
			break


func _update_pylon_lights() -> void:
	var p_info: Dictionary = sim.power_info
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))
	var powered_nodes: Dictionary = p_info.get("powered_nodes", {})
	for pos_var: Variant in _pylon_lights.keys():
		var pos: Vector2i = pos_var
		var pl: PointLight2D = _pylon_lights[pos]
		if p_state == PowerGrid.State.BLACKOUT or not powered_nodes.has(pos):
			pl.energy = 0.0
		elif p_state == PowerGrid.State.BROWNOUT:
			pl.energy = 0.30 + 0.58 * absf(sin(_elapsed_time * 18.0 + float(pos.x * 5 + pos.y)))
		else:
			pl.energy = 0.95


func _process_manual_mining(delta: float, m_tile: Vector2i) -> void:
	if not _lmb_held or _selected_building != "" or _player.evac_lock_timer > 0.0:
		_player.mining_active = false
		_mine_timer = 0.0
		return
	var t: int = sim.get_tile(m_tile)
	if not MapGenerator.is_vein(t):
		_player.mining_active = false
		_mine_timer = 0.0
		return
	var tile_world: Vector2 = Vector2(float(m_tile.x * TS) + 16.0, float(m_tile.y * TS) + 16.0)
	if _player.global_position.distance_to(tile_world) > INTERACT_RANGE_PX:
		_player.mining_active = false
		_mine_timer = 0.0
		return

	_player.mining_active = true
	_player.mining_target_world = tile_world
	_mine_timer += delta
	if _mine_timer >= MINE_INTERVAL:
		_mine_timer -= MINE_INTERVAL
		var ore: String = MapGenerator.get_vein_item(t)
		sim.add_to_backpack(ore, 1)
		audio.play_build_click(false)


func _world_to_tile(wpos: Vector2) -> Vector2i:
	return Vector2i(floori(wpos.x / float(TS)), floori(wpos.y / float(TS)))


func _find_nearest_interactable() -> Dictionary:
	var best_pos: Vector2i = Vector2i(-1, -1)
	var best_dist: float = INTERACT_RANGE_PX
	var best_text: String = ""

	var candidates: Array[Vector2i] = [
		sim.map_data["panel_a_pos"],
		sim.map_data["panel_b_pos"],
		sim.map_data["elevator_pos"],
	]
	for pos_var: Variant in sim.buildings.keys():
		if pos_var is Vector2i:
			var bp: Vector2i = pos_var
			var bid: String = String(sim.buildings[bp].get("id", ""))
			if bid != "pylon":
				candidates.append(bp)

	for cpos: Vector2i in candidates:
		var cw: Vector2 = Vector2(float(cpos.x * TS) + 16.0, float(cpos.y * TS) + 16.0)
		var d: float = _player.global_position.distance_to(cw)
		if d <= best_dist:
			var label: String = _get_interact_label(cpos)
			if label != "":
				best_dist = d
				best_pos = cpos
				best_text = label

	return {"pos": best_pos, "text": best_text}


func _get_interact_label(pos: Vector2i) -> String:
	if pos == sim.map_data["panel_a_pos"]:
		return "[E] Щиток А (%d/2)" % sim.sector_a_panel_items if not sim.sector_a_stabilized else ""
	if pos == sim.map_data["panel_b_pos"]:
		return "[E] Щиток Б (%d/2)" % sim.sector_b_panel_items if not sim.sector_b_stabilized else ""
	if pos == sim.map_data["elevator_pos"]:
		return "[E] Подъёмник (%d/2)" % sim.elevator_cores if not sim.contract_completed else ""
	if sim.buildings.has(pos):
		var b: Dictionary = sim.buildings[pos]
		var bid: String = String(b.get("id", ""))
		match bid:
			"generator":
				return "[E] Уголь (%d)" % int(b.get("coal", 0))
			"storage":
				return "[E] Сундук (%d)" % sim.get_storage_total(b)
			"smelter", "assembler", "miner":
				return "[E] %s" % Recipes.get_building_name(bid)
			"belt", "splitter":
				if String(b.get("item", "")) != "":
					return "[E] Взять"
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if not ke.pressed or ke.echo:
			return
		match ke.physical_keycode:
			KEY_Q, KEY_0, KEY_ESCAPE:
				_hud.select_building("")
				_hud.close_inspector()
			KEY_1:
				_hud.select_building(Recipes.BUILDING_ORDER[0])
			KEY_2:
				_hud.select_building(Recipes.BUILDING_ORDER[1])
			KEY_3:
				_hud.select_building(Recipes.BUILDING_ORDER[2])
			KEY_4:
				_hud.select_building(Recipes.BUILDING_ORDER[3])
			KEY_5:
				_hud.select_building(Recipes.BUILDING_ORDER[4])
			KEY_6:
				_hud.select_building(Recipes.BUILDING_ORDER[5])
			KEY_7:
				_hud.select_building(Recipes.BUILDING_ORDER[6])
			KEY_8:
				_hud.select_building(Recipes.BUILDING_ORDER[7])
			KEY_R:
				_handle_rotate()
			KEY_E:
				_handle_interact()

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		var tile: Vector2i = _world_to_tile(get_global_mouse_position())
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_lmb_held = mb.pressed
			if mb.pressed:
				_handle_left_click(tile)
			else:
				_belt_drag_active = false
				_belt_last_tile = Vector2i(-1, -1)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_handle_right_click(tile)

	elif event is InputEventMouseMotion:
		if _lmb_held and _selected_building == "belt" and _belt_drag_active:
			var tile: Vector2i = _world_to_tile(get_global_mouse_position())
			_handle_belt_drag(tile)


func _handle_rotate() -> void:
	_build_dir = posmod(_build_dir + 1, 4)
	if _selected_building == "":
		var m_tile: Vector2i = _world_to_tile(get_global_mouse_position())
		if sim.rotate_building(m_tile):
			audio.play_build_click(false)


func _handle_interact() -> void:
	var target: Dictionary = _find_nearest_interactable()
	var pos: Vector2i = target["pos"]
	if pos.x >= 0:
		_trigger_interact_at(pos)


func _trigger_interact_at(pos: Vector2i) -> void:
	var res: Dictionary = sim.interact_at(pos)
	var msg: String = String(res.get("message", ""))
	var ev: String = String(res.get("event", ""))
	if msg != "":
		_hud.show_toast(msg)
	if ev == "sector_a_online":
		_sync_tilemap()
		_rebuild_wall_physics_and_occluders()
		_tween_lights_on(_sector_a_lights)
		audio.play_sector_online()
	elif ev == "sector_b_online":
		_sync_tilemap()
		_rebuild_wall_physics_and_occluders()
		_tween_lights_on(_sector_b_lights)
		audio.play_sector_online()
	elif ev == "victory":
		audio.play_sector_online()
	elif bool(res.get("success", false)):
		audio.play_build_click(false)


func _tween_lights_on(lights: Array[PointLight2D]) -> void:
	for pl: PointLight2D in lights:
		var tw: Tween = create_tween()
		tw.tween_property(pl, "energy", 0.95, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _try_place_at(tile: Vector2i, dir: int) -> bool:
	var p_tile: Vector2i = _world_to_tile(_player.global_position)
	if Recipes.is_building_solid(_selected_building) and tile == p_tile:
		_hud.show_toast("Нельзя строить на себе")
		return false
	if sim.place_building(_selected_building, tile, dir):
		_sync_building_colliders_and_lights()
		audio.play_build_click(false)
		return true
	return false


func _handle_left_click(tile: Vector2i) -> void:
	if _selected_building != "":
		if _selected_building == "belt":
			_belt_drag_active = true
			_belt_last_tile = tile
		_try_place_at(tile, _build_dir)
		return

	# Hands mode: inspect clickable machine if present
	if sim.buildings.has(tile):
		var bid: String = String(sim.buildings[tile].get("id", ""))
		if bid == "assembler" or bid == "smelter" or bid == "generator" or bid == "storage":
			_hud.open_inspector(tile)
			return
	_hud.close_inspector()


func _handle_belt_drag(tile: Vector2i) -> void:
	if tile == _belt_last_tile:
		return
	var diff: Vector2i = tile - _belt_last_tile
	if absi(diff.x) + absi(diff.y) != 1:
		_belt_last_tile = tile
		return
	var drag_dir: int = Recipes.vec_to_dir(diff)
	_build_dir = drag_dir
	sim.set_building_dir(_belt_last_tile, drag_dir)
	_try_place_at(tile, drag_dir)
	_belt_last_tile = tile


func _handle_right_click(tile: Vector2i) -> void:
	if sim.dismantle_building(tile):
		_sync_building_colliders_and_lights()
		audio.play_build_click(true)


func _on_hud_building_selected(bid: String) -> void:
	_selected_building = bid
	_belt_drag_active = false


func _on_hud_recipe_selected(pos: Vector2i, recipe_id: String) -> void:
	if sim.set_assembler_recipe(pos, recipe_id):
		audio.play_build_click(false)


func _on_hud_machine_interact(pos: Vector2i) -> void:
	var pw: Vector2 = Vector2(float(pos.x * TS) + 16.0, float(pos.y * TS) + 16.0)
	if _player.global_position.distance_to(pw) <= INTERACT_RANGE_PX:
		_trigger_interact_at(pos)
	else:
		_hud.show_toast("Подойдите ближе к станку")


func _on_new_run_requested() -> void:
	start_new_run(sim.seed_val + 1)


func _on_player_evacuated() -> void:
	var hc: Vector2i = sim.map_data["hub_center"]
	_player.global_position = Vector2(float(hc.x * TS) + 16.0, float(hc.y * TS) + 16.0)
	_hud.show_toast("Разряд костюма! Аварийная эвакуация в хаб (10 с)")
	audio.play_steam_hit()


func _on_steam_hit_taken(intensity: float) -> void:
	_camera_trauma = clampf(_camera_trauma + intensity * 0.85, 0.0, 1.0)
	_hud.show_toast("Выброс пара! -25% заряда костюма")
	audio.play_steam_hit()


func _on_low_charge_warning() -> void:
	audio.play_discharge_warning()
