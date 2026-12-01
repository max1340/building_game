class_name WorldRenderer
extends Node2D

const TS: int = MapGenerator.TILE_SIZE


class BuildingLayerNode extends Node2D:
	var owner_wr: WorldRenderer

	func _draw() -> void:
		if owner_wr != null:
			owner_wr._draw_buildings(self)


class ItemLayerNode extends Node2D:
	var owner_wr: WorldRenderer

	func _draw() -> void:
		if owner_wr != null:
			owner_wr._draw_items(self)


class OverlayLayerNode extends Node2D:
	var owner_wr: WorldRenderer

	func _draw() -> void:
		if owner_wr != null:
			owner_wr._draw_overlays(self)


var sim: FactorySim
var assets: ProceduralAssets
var tick_alpha: float = 0.0
var elapsed_time: float = 0.0

var selected_building: String = ""
var build_dir: int = Recipes.DIR_RIGHT
var hover_tile: Vector2i = Vector2i(-1, -1)
var player_tile: Vector2i = Vector2i(-1, -1)
var interact_prompt_pos: Vector2i = Vector2i(-1, -1)
var interact_prompt_text: String = ""

var _building_layer: BuildingLayerNode
var _item_layer: ItemLayerNode
var _overlay_layer: OverlayLayerNode


func _ready() -> void:
	_building_layer = BuildingLayerNode.new()
	_building_layer.owner_wr = self
	_building_layer.z_index = 1
	add_child(_building_layer)

	_item_layer = ItemLayerNode.new()
	_item_layer.owner_wr = self
	_item_layer.z_index = 2
	add_child(_item_layer)

	_overlay_layer = OverlayLayerNode.new()
	_overlay_layer.owner_wr = self
	_overlay_layer.z_index = 5
	add_child(_overlay_layer)


func setup(p_sim: FactorySim, p_assets: ProceduralAssets) -> void:
	sim = p_sim
	assets = p_assets


func refresh_visuals(p_tick_alpha: float, p_elapsed: float) -> void:
	tick_alpha = p_tick_alpha
	elapsed_time = p_elapsed
	_building_layer.queue_redraw()
	_item_layer.queue_redraw()
	_overlay_layer.queue_redraw()


func _tile_center(pos: Vector2i) -> Vector2:
	return Vector2(float(pos.x) * float(TS) + 16.0, float(pos.y) * float(TS) + 16.0)


func _draw_dir_arrow(canvas: CanvasItem, center: Vector2, dir: int, dist: float, col: Color, size: float) -> void:
	var dv: Vector2i = Recipes.dir_to_vec(dir)
	var fwd: Vector2 = Vector2(float(dv.x), float(dv.y))
	var side: Vector2 = fwd.orthogonal()
	var tip: Vector2 = center + fwd * (dist + size)
	var base: Vector2 = center + fwd * (dist - size * 0.6)
	var pts: PackedVector2Array = PackedVector2Array([
		tip,
		base + side * size,
		base - side * size,
	])
	canvas.draw_colored_polygon(pts, col)


func _draw_buildings(canvas: CanvasItem) -> void:
	if sim == null or assets == null or sim.map_data.is_empty():
		return

	var p_info: Dictionary = sim.power_info
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))
	var powered_machines: Dictionary = p_info.get("powered_machines", {})
	var powered_nodes: Dictionary = p_info.get("powered_nodes", {})

	# Draw fixed sector terminals
	_draw_terminal_panel(
		canvas,
		sim.map_data["panel_a_pos"],
		sim.sector_a_panel_items,
		2,
		sim.sector_a_stabilized,
		Color("#D69731"),
		"A"
	)
	_draw_terminal_panel(
		canvas,
		sim.map_data["panel_b_pos"],
		sim.sector_b_panel_items,
		2,
		sim.sector_b_stabilized,
		Color("#5896B8"),
		"Б"
	)
	_draw_elevator_terminal(canvas, sim.map_data["elevator_pos"], p_info)

	# Draw all placed buildings
	var belt_scroll: float = fposmod(elapsed_time * 32.0, 8.0)
	for pos_var: Variant in sim.buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = sim.buildings[pos]
		var bid: String = String(b.get("id", ""))
		var dir: int = int(b.get("dir", 0))
		var tl: Vector2 = Vector2(float(pos.x * TS), float(pos.y * TS))
		var ctr: Vector2 = tl + Vector2(16.0, 16.0)

		match bid:
			"belt":
				var fv: Vector2 = Vector2(Recipes.dir_to_vec(dir))
				var sv: Vector2 = fv.orthogonal()
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#25292E"))
				canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#3B4148"))
				for k: int in range(-1, 3):
					var offset_f: float = -10.0 + float(k) * 8.0 + belt_scroll
					if offset_f > 11.0 or offset_f < -11.0:
						continue
					var p0: Vector2 = ctr + fv * offset_f - sv * 8.0
					var p1: Vector2 = ctr + fv * offset_f + sv * 8.0
					canvas.draw_line(p0, p1, Color("#59626C"), 2.0)
				_draw_dir_arrow(canvas, ctr, dir, 7.0, Color("#C49435", 0.9), 4.0)

			"splitter":
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#24282D"))
				canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#505862"))
				canvas.draw_rect(Rect2(tl + Vector2(7, 7), Vector2(18, 18)), Color("#343A40"))
				_draw_dir_arrow(canvas, ctr, dir, 8.0, Color("#E0A63A"), 4.2)
				_draw_dir_arrow(canvas, ctr, posmod(dir + 1, 4), 8.0, Color("#E0A63A"), 4.2)

			"pylon":
				var is_lit: bool = powered_nodes.has(pos) and p_state != PowerGrid.State.BLACKOUT
				var flicker: float = 1.0
				if is_lit and p_state == PowerGrid.State.BROWNOUT:
					flicker = 0.45 + 0.55 * sin(elapsed_time * 19.0 + float(pos.x * 3 + pos.y))
				canvas.draw_rect(Rect2(ctr - Vector2(8, 8), Vector2(16, 16)), Color("#2B3036"))
				canvas.draw_rect(Rect2(ctr - Vector2(6, 6), Vector2(12, 12)), Color("#4B535C"))
				canvas.draw_circle(ctr, 5.0, Color("#202428"))
				var lamp_col: Color = Color("#FFCF87", flicker) if is_lit else Color("#3E352B")
				canvas.draw_circle(ctr, 3.6, lamp_col)

			"miner":
				var m_powered: bool = powered_machines.has(pos)
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#25292D"))
				canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#515A63"))
				var spin: float = elapsed_time * (6.0 if m_powered else 0.0)
				canvas.draw_circle(ctr, 7.0, Color("#30363C"))
				canvas.draw_line(
					ctr + Vector2.RIGHT.rotated(spin) * 5.5,
					ctr - Vector2.RIGHT.rotated(spin) * 5.5,
					Color("#C9963B"),
					2.5
				)
				canvas.draw_line(
					ctr + Vector2.UP.rotated(spin) * 5.5,
					ctr - Vector2.UP.rotated(spin) * 5.5,
					Color("#C9963B"),
					2.5
				)
				_draw_dir_arrow(canvas, ctr, dir, 10.5, Color("#D6A03E"), 3.8)
				var led_m: Color = Color("#7AC47E") if m_powered else Color("#B84A39")
				canvas.draw_circle(tl + Vector2(6, 6), 2.2, led_m)

			"smelter":
				var s_powered: bool = powered_machines.has(pos)
				var active_in: String = String(b.get("active_input", ""))
				var is_hot: bool = s_powered and active_in != ""
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#22262A"))
				canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#474E55"))
				canvas.draw_circle(ctr, 7.5, Color("#1D2024"))
				var hearth_col: Color = Color("#FF9E3D") if is_hot else Color("#4A3423")
				canvas.draw_circle(ctr, 5.2, hearth_col)
				if is_hot:
					var glow: float = 0.65 + 0.35 * sin(elapsed_time * 9.0)
					canvas.draw_circle(ctr, 8.5, Color("#FF9E3D", 0.28 * glow))
				_draw_dir_arrow(canvas, ctr, dir, 10.5, Color("#D6A03E"), 3.8)
				var prog_s: float = clampf(float(b.get("work_progress", 0)) / 8.0, 0.0, 1.0)
				if prog_s > 0.0:
					canvas.draw_rect(Rect2(tl + Vector2(5, 25), Vector2(22.0 * prog_s, 2.5)), Color("#FFAF4D"))
				var led_s: Color = Color("#7AC47E") if s_powered else Color("#B84A39")
				canvas.draw_circle(tl + Vector2(6, 6), 2.2, led_s)

			"assembler":
				var a_powered: bool = powered_machines.has(pos)
				var rec_id: String = String(b.get("recipe_id", "reinforced_hull"))
				var rec_col: Color = Recipes.get_item_color(rec_id)
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#20252A"))
				canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#45505A"))
				canvas.draw_rect(Rect2(tl + Vector2(8, 8), Vector2(16, 16)), Color("#283038"))
				canvas.draw_rect(Rect2(tl + Vector2(11, 11), Vector2(10, 10)), rec_col)
				_draw_dir_arrow(canvas, ctr, dir, 10.5, Color("#D6A03E"), 3.8)
				var prog_a: float = clampf(float(b.get("work_progress", 0)) / 12.0, 0.0, 1.0)
				if prog_a > 0.0:
					canvas.draw_rect(Rect2(tl + Vector2(5, 25), Vector2(22.0 * prog_a, 2.5)), Color("#82C7DB"))
				var led_a: Color = Color("#7AC47E") if a_powered else Color("#B84A39")
				canvas.draw_circle(tl + Vector2(6, 6), 2.2, led_a)

			"generator":
				var coal: int = int(b.get("coal", 0))
				var ft: int = int(b.get("fuel_ticks", 0))
				var burning: bool = ft > 0 or coal > 0
				canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#1E2226"))
				canvas.draw_rect(Rect2(tl + Vector2(3, 3), Vector2(26, 26)), Color("#40474F"))
				var box_col: Color = Color("#E87A2B") if burning else Color("#2C2824")
				canvas.draw_rect(Rect2(tl + Vector2(6, 7), Vector2(11, 16)), box_col)
				canvas.draw_rect(Rect2(tl + Vector2(19, 6), Vector2(7, 18)), Color("#5C6670"))
				var coal_ratio: float = clampf(float(coal) / 16.0, 0.0, 1.0)
				canvas.draw_rect(Rect2(tl + Vector2(5, 25), Vector2(22, 3)), Color("#1A1D20"))
				if coal_ratio > 0.0:
					canvas.draw_rect(Rect2(tl + Vector2(5, 25), Vector2(22.0 * coal_ratio, 3)), Color("#FFAF4D"))

			"storage":
				var total: int = sim.get_storage_total(b)
				canvas.draw_rect(Rect2(tl + Vector2(3, 4), Vector2(26, 24)), Color("#2A2622"))
				canvas.draw_rect(Rect2(tl + Vector2(5, 6), Vector2(22, 20)), Color("#625849"))
				canvas.draw_rect(Rect2(tl + Vector2(5, 6), Vector2(22, 5)), Color("#847763"))
				canvas.draw_rect(Rect2(tl + Vector2(13, 10), Vector2(6, 4)), Color("#CFA646"))
				var fill_r: float = clampf(float(total) / float(FactorySim.STORAGE_CAPACITY), 0.0, 1.0)
				if fill_r > 0.0:
					canvas.draw_rect(Rect2(tl + Vector2(6, 22), Vector2(20.0 * fill_r, 3)), Color("#7AC47E"))


func _draw_terminal_panel(
	canvas: CanvasItem,
	pos: Vector2i,
	cur_items: int,
	max_items: int,
	done: bool,
	accent: Color,
	_tag: String
) -> void:
	var tl: Vector2 = Vector2(float(pos.x * TS), float(pos.y * TS))
	canvas.draw_rect(Rect2(tl + Vector2(2, 2), Vector2(28, 28)), Color("#1D2125"))
	canvas.draw_rect(Rect2(tl + Vector2(4, 4), Vector2(24, 24)), Color("#464E56"))
	var status_col: Color = Color("#63BD72") if done else accent
	canvas.draw_rect(Rect2(tl + Vector2(7, 7), Vector2(18, 10)), Color("#181C20"))
	canvas.draw_rect(Rect2(tl + Vector2(9, 9), Vector2(14, 6)), status_col)
	for i: int in range(max_items):
		var slot_col: Color = Color("#74CF82") if i < cur_items else Color("#2B3036")
		canvas.draw_rect(Rect2(tl + Vector2(7 + i * 10, 20), Vector2(8, 5)), slot_col)


func _draw_elevator_terminal(canvas: CanvasItem, pos: Vector2i, p_info: Dictionary) -> void:
	var tl: Vector2 = Vector2(float(pos.x * TS), float(pos.y * TS))
	var el_powered: bool = bool(p_info.get("elevator_powered", false))
	var gen_w: int = int(p_info.get("generation_w", 0))
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))
	var ready_power: bool = el_powered and p_state == PowerGrid.State.NORMAL and gen_w >= FactorySim.REQUIRED_ELEVATOR_WATTS
	canvas.draw_rect(Rect2(tl + Vector2(1, 1), Vector2(30, 30)), Color("#1B2025"))
	canvas.draw_rect(Rect2(tl + Vector2(3, 3), Vector2(26, 26)), Color("#4D565F"))
	var core_col: Color = Color("#74CF82") if ready_power else Color("#D69731")
	canvas.draw_circle(tl + Vector2(16, 13), 6.5, core_col)
	for i: int in range(2):
		var c_col: Color = Color("#7AE0F2") if i < sim.elevator_cores else Color("#282D33")
		canvas.draw_rect(Rect2(tl + Vector2(7 + i * 10, 22), Vector2(8, 5)), c_col)


func _draw_items(canvas: CanvasItem) -> void:
	if sim == null or assets == null:
		return
	for pos_var: Variant in sim.buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = sim.buildings[pos]
		var bid: String = String(b.get("id", ""))
		if bid != "belt" and bid != "splitter":
			continue
		var item_id: String = String(b.get("item", ""))
		if item_id == "":
			continue
		var tex_var: Variant = assets.item_textures.get(item_id, null)
		if not (tex_var is Texture2D):
			continue
		var tex: Texture2D = tex_var
		var world_pos: Vector2 = _tile_center(pos)
		if bool(b.get("moved_this_tick", false)):
			var fp: Vector2i = b.get("from_pos", Vector2i(-1, -1))
			if fp.x >= 0 and fp.y >= 0:
				var from_world: Vector2 = _tile_center(fp)
				world_pos = from_world.lerp(world_pos, tick_alpha)
		canvas.draw_texture(tex, world_pos - Vector2(8.0, 8.0))


func _draw_sagging_cable(canvas: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var sag: float = minf(22.0, a.distance_to(b) * 0.12)
	mid.y += sag
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 8
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var omt: float = 1.0 - t
		var p: Vector2 = omt * omt * a + 2.0 * omt * t * mid + t * t * b
		pts.append(p)
	canvas.draw_polyline(pts, col, width, true)


func _draw_overlays(canvas: CanvasItem) -> void:
	if sim == null or sim.map_data.is_empty():
		return

	var p_info: Dictionary = sim.power_info
	var p_state: int = int(p_info.get("state", PowerGrid.State.BLACKOUT))

	# 1. Power cables
	var struct_cables: Array = p_info.get("structural_cables", [])
	for pair_var: Variant in struct_cables:
		var pair: Array = pair_var
		var a: Vector2 = _tile_center(pair[0]) - Vector2(0.0, 4.0)
		var b: Vector2 = _tile_center(pair[1]) - Vector2(0.0, 4.0)
		_draw_sagging_cable(canvas, a, b, Color("#1C2024", 0.9), 2.4)

	if p_state != PowerGrid.State.BLACKOUT:
		var active_cables: Array = p_info.get("active_cables", [])
		var glow_alpha: float = 0.72
		if p_state == PowerGrid.State.BROWNOUT:
			glow_alpha = 0.2 + 0.55 * absf(sin(elapsed_time * 16.0))
		for pair_var: Variant in active_cables:
			var pair: Array = pair_var
			var a: Vector2 = _tile_center(pair[0]) - Vector2(0.0, 4.0)
			var b: Vector2 = _tile_center(pair[1]) - Vector2(0.0, 4.0)
			_draw_sagging_cable(canvas, a, b, Color("#FFCF87", glow_alpha), 1.4)

	# 2. Sector A steam pipes & jets
	var pipes: Array = sim.map_data["steam_pipes"]
	for pipe_var: Variant in pipes:
		var pipe: Dictionary = pipe_var
		var py: int = int(pipe["y"])
		var xs: int = int(pipe["x_start"])
		var xe: int = int(pipe["x_end"])
		var pipe_y: float = float(py * TS) + 5.0
		var x0: float = float(xs * TS)
		var x1: float = float((xe + 1) * TS)
		canvas.draw_line(Vector2(x0, pipe_y), Vector2(x1, pipe_y), Color("#5D6670"), 5.0)
		canvas.draw_line(Vector2(x0, pipe_y - 1.5), Vector2(x1, pipe_y - 1.5), Color("#85909B"), 1.5)
		if sim.sector_a_stabilized:
			continue
		var st: Dictionary = FactorySim.get_steam_pipe_state(pipe, elapsed_time)
		var phase_name: String = String(st["state"])
		var pt: float = float(st["t"])
		for px: int in range(xs, xe + 1):
			var noz: Vector2 = Vector2(float(px * TS) + 16.0, pipe_y + 3.0)
			if phase_name == "warn":
				var pulse: float = 0.45 + 0.55 * sin(pt * 24.0)
				canvas.draw_circle(noz + Vector2(0.0, 6.0), 4.0 + pt * 3.0, Color("#E8B968", 0.55 * pulse))
				canvas.draw_line(noz, noz + Vector2(0.0, 14.0), Color("#F0D9B5", 0.45 * pulse), 2.0)
			elif phase_name == "burst":
				for puff: int in range(3):
					var offset_y: float = 6.0 + float(puff) * 8.0 + fmod(pt * 28.0, 6.0)
					var rad: float = 9.0 + float(puff) * 2.5
					canvas.draw_circle(noz + Vector2(0.0, offset_y), rad, Color(0.92, 0.95, 0.98, 0.72))

	# 3. Sector B magnetic field distortion lines
	if not sim.sector_b_stabilized:
		var mag_rect: Rect2i = sim.map_data["sector_b_rect"]
		var wave_shift: float = fmod(elapsed_time * 26.0, 32.0)
		for row: int in range(mag_rect.position.y + 1, mag_rect.position.y + mag_rect.size.y - 1, 2):
			var wy: float = float(row * TS) + 16.0
			var x_start: float = float((mag_rect.position.x + 1) * TS)
			var x_end: float = float(34 * TS)
			var a_mag: float = 0.22 + 0.12 * sin(elapsed_time * 3.5 + float(row))
			canvas.draw_line(
				Vector2(x_start + wave_shift * 0.4, wy),
				Vector2(x_end, wy),
				Color("#6D9EC2", a_mag),
				1.5
			)

	# 4. Build ghost preview
	if selected_building != "" and MapGenerator.in_bounds(hover_tile):
		var tl: Vector2 = Vector2(float(hover_tile.x * TS), float(hover_tile.y * TS))
		var ctr: Vector2 = tl + Vector2(16.0, 16.0)
		var can_place: bool = sim.can_place_building(selected_building, hover_tile) and sim.can_afford_building(selected_building)
		if Recipes.is_building_solid(selected_building) and hover_tile == player_tile:
			can_place = false
		var frame_col: Color = Color("#79C77E", 0.9) if can_place else Color("#D95B52", 0.9)
		var fill_col: Color = Color("#79C77E", 0.22) if can_place else Color("#D95B52", 0.22)
		canvas.draw_rect(Rect2(tl + Vector2(1, 1), Vector2(30, 30)), fill_col)
		canvas.draw_rect(Rect2(tl + Vector2(1, 1), Vector2(30, 30)), frame_col, false, 2.0)

		var icon_var: Variant = assets.building_icons.get(selected_building, null)
		if icon_var is Texture2D:
			var icon_tex: Texture2D = icon_var
			canvas.draw_texture(icon_tex, tl + Vector2(2, 2), Color(1.0, 1.0, 1.0, 0.75))

		if Recipes.is_building_rotatable(selected_building):
			_draw_dir_arrow(canvas, ctr, build_dir, 12.0, Color("#FFCF87", 0.95), 4.5)
			if selected_building == "splitter":
				_draw_dir_arrow(canvas, ctr, posmod(build_dir + 1, 4), 12.0, Color("#FFCF87", 0.95), 4.5)

		if selected_building == "pylon":
			canvas.draw_arc(ctr, PowerGrid.PYLON_LIGHT_RADIUS * float(TS), 0.0, TAU, 48, Color("#FFCF87", 0.35), 1.5)
			for pos_var: Variant in sim.buildings.keys():
				if not (pos_var is Vector2i):
					continue
				var pos: Vector2i = pos_var
				var b: Dictionary = sim.buildings[pos]
				var bid: String = String(b.get("id", ""))
				if bid == "pylon" or bid == "generator":
					if (pos - hover_tile).length_squared() <= PowerGrid.LINK_RADIUS_SQ:
						canvas.draw_line(ctr, _tile_center(pos), Color("#FFCF87", 0.7), 1.5)

	# 5. World-space [E] prompt
	if interact_prompt_text != "" and MapGenerator.in_bounds(interact_prompt_pos):
		var p_ctr: Vector2 = _tile_center(interact_prompt_pos) + Vector2(0.0, -24.0)
		var font: Font = ThemeDB.fallback_font
		var text_w: float = font.get_string_size(interact_prompt_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 11).x
		var box_w: float = maxf(46.0, text_w + 14.0)
		var box_rect: Rect2 = Rect2(p_ctr - Vector2(box_w * 0.5, 10.0), Vector2(box_w, 18.0))
		canvas.draw_rect(box_rect, Color("#16191D", 0.9))
		canvas.draw_rect(box_rect, Color("#FFCF87", 0.85), false, 1.0)
		canvas.draw_string(
			font,
			Vector2(box_rect.position.x + 7.0, box_rect.position.y + 13.0),
			interact_prompt_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			11,
			Color("#F0E6D2")
		)
