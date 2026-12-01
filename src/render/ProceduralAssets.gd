class_name ProceduralAssets
extends RefCounted

const TS: int = 32

var tile_set: TileSet
var item_textures: Dictionary = {}
var building_icons: Dictionary = {}
var light_radial: ImageTexture
var light_cone: ImageTexture


func _init() -> void:
	_build_tile_set()
	_build_item_textures()
	_build_building_icons()
	_build_light_textures()


func _hash2(x: int, y: int, seed_val: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7fffffff
	return float(n % 1000) / 1000.0


func _draw_concrete_tile(img: Image, ox: int, oy: int, seed_val: int) -> void:
	var base_a: Color = Color("#33373B")
	var base_b: Color = Color("#2E3236")
	for y: int in range(TS):
		for x: int in range(TS):
			var c: Color = base_a if ((x + y) % 2 == 0) else base_b
			var h: float = _hash2(x, y, seed_val)
			c = c.lightened((h - 0.5) * 0.08)
			if x == 0 or y == 0:
				c = c.darkened(0.18)
			elif x == 16 and y % 4 != 0:
				c = c.darkened(0.08)
			img.set_pixel(ox + x, oy + y, c)


func _draw_wall_tile(img: Image, ox: int, oy: int) -> void:
	var top_col: Color = Color("#4A5056")
	var bevel_hi: Color = Color("#5F666E")
	var bevel_lo: Color = Color("#3A3F45")
	var front_col: Color = Color("#232629")
	for y: int in range(TS):
		for x: int in range(TS):
			var c: Color = top_col
			if y >= 22:
				c = front_col
				if y == 22:
					c = Color("#1B1E21")
				elif y == 31:
					c = Color("#17191C")
				elif x % 8 == 0:
					c = Color("#2C3034")
			else:
				if y <= 1 or x <= 1:
					c = bevel_hi
				elif y >= 20 or x >= 30:
					c = bevel_lo
				else:
					var h: float = _hash2(x, y, 71)
					c = top_col.lightened((h - 0.5) * 0.05)
			img.set_pixel(ox + x, oy + y, c)
	# Corner rivets on top plate
	for rp: Vector2i in [Vector2i(4, 4), Vector2i(27, 4), Vector2i(4, 17), Vector2i(27, 17)]:
		img.set_pixel(ox + rp.x, oy + rp.y, Color("#2E3237"))


func _draw_hazard_tile(img: Image, ox: int, oy: int) -> void:
	_draw_concrete_tile(img, ox, oy, 19)
	var amber: Color = Color("#B58927")
	var dark: Color = Color("#1F2226")
	for y: int in range(TS):
		for x: int in range(TS):
			var is_border: bool = (y < 5 or y >= 27 or x < 4 or x >= 28)
			if is_border:
				var stripe: int = ((x + y) / 5) % 2
				img.set_pixel(ox + x, oy + y, amber if stripe == 0 else dark)


func _draw_mag_tile(img: Image, ox: int, oy: int) -> void:
	var base: Color = Color("#2A3038")
	var coil: Color = Color("#465C73")
	var seam: Color = Color("#1E2329")
	for y: int in range(TS):
		for x: int in range(TS):
			var c: Color = base
			if x == 0 or y == 0 or x == 31 or y == 31:
				c = seam
			elif (x >= 6 and x <= 25) and (y == 8 or y == 16 or y == 24):
				c = coil
			elif (x == 8 or x == 23) and (y >= 6 and y <= 25):
				c = coil.darkened(0.2)
			img.set_pixel(ox + x, oy + y, c)


func _draw_gate_tile(img: Image, ox: int, oy: int, accent: Color) -> void:
	var frame: Color = Color("#3D4349")
	var dark: Color = Color("#1B1E22")
	for y: int in range(TS):
		for x: int in range(TS):
			var c: Color = frame
			if x < 4 or x >= 28:
				c = Color("#2C3136")
			elif y % 6 < 2:
				c = dark
			elif y >= 13 and y <= 18:
				var stripe: int = ((x + y) / 4) % 2
				c = accent if stripe == 0 else dark
			img.set_pixel(ox + x, oy + y, c)


func _draw_vein_tile(img: Image, ox: int, oy: int, main_c: Color, hi_c: Color, seed_val: int) -> void:
	_draw_concrete_tile(img, ox, oy, seed_val)
	var clusters: Array[Vector2i] = [
		Vector2i(9, 10),
		Vector2i(21, 9),
		Vector2i(14, 18),
		Vector2i(22, 22),
		Vector2i(8, 23),
	]
	for cl: Vector2i in clusters:
		for dy: int in range(-4, 5):
			for dx: int in range(-4, 5):
				var dist_sq: int = dx * dx + dy * dy
				var threshold: int = 12 + int(_hash2(cl.x + dx, cl.y + dy, seed_val) * 6.0)
				if dist_sq <= threshold:
					var px: int = clampi(cl.x + dx, 2, TS - 3)
					var py: int = clampi(cl.y + dy, 2, TS - 3)
					var col: Color = hi_c if (dx + dy < -1) else main_c
					if dist_sq > threshold - 3:
						col = main_c.darkened(0.32)
					img.set_pixel(ox + px, oy + py, col)


func _build_tile_set() -> void:
	var atlas: Image = Image.create(TS * 10, TS, false, Image.FORMAT_RGBA8)
	_draw_wall_tile(atlas, MapGenerator.TileType.WALL * TS, 0)
	_draw_concrete_tile(atlas, MapGenerator.TileType.FLOOR * TS, 0, 11)
	_draw_hazard_tile(atlas, MapGenerator.TileType.HAZARD_FLOOR * TS, 0)
	_draw_mag_tile(atlas, MapGenerator.TileType.MAG_FLOOR * TS, 0)
	_draw_gate_tile(atlas, MapGenerator.TileType.GATE_A * TS, 0, Color("#C98E2B"))
	_draw_gate_tile(atlas, MapGenerator.TileType.GATE_B * TS, 0, Color("#4D88A8"))
	_draw_vein_tile(atlas, MapGenerator.TileType.VEIN_COAL * TS, 0, Color("#1A1C20"), Color("#363A42"), 31)
	_draw_vein_tile(atlas, MapGenerator.TileType.VEIN_IRON * TS, 0, Color("#6D7885"), Color("#9AA7B5"), 41)
	_draw_vein_tile(atlas, MapGenerator.TileType.VEIN_COPPER * TS, 0, Color("#B86736"), Color("#DF8D56"), 53)
	_draw_vein_tile(atlas, MapGenerator.TileType.VEIN_QUARTZ * TS, 0, Color("#8CC4DC"), Color("#DDF6FF"), 67)

	var atlas_tex: ImageTexture = ImageTexture.create_from_image(atlas)
	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(TS, TS)
	var src: TileSetAtlasSource = TileSetAtlasSource.new()
	src.texture = atlas_tex
	src.texture_region_size = Vector2i(TS, TS)
	for i: int in range(10):
		src.create_tile(Vector2i(i, 0))
	tile_set.add_source(src, 0)


func _fill_rect_img(img: Image, rect: Rect2i, col: Color) -> void:
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height():
				img.set_pixel(x, y, col)


func _fill_circle_img(img: Image, center: Vector2, radius: float, col: Color) -> void:
	var r2: float = radius * radius
	for y: int in range(img.get_height()):
		for x: int in range(img.get_width()):
			var dx: float = float(x) + 0.5 - center.x
			var dy: float = float(y) + 0.5 - center.y
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, col)


func _add_outline(img: Image, outline_col: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var copy: Image = img.duplicate()
	for y: int in range(h):
		for x: int in range(w):
			if copy.get_pixel(x, y).a > 0.1:
				continue
			var has_neighbor: bool = false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < w and ny >= 0 and ny < h:
					if copy.get_pixel(nx, ny).a > 0.1:
						has_neighbor = true
						break
			if has_neighbor:
				img.set_pixel(x, y, outline_col)


func _build_item_textures() -> void:
	for item_id: String in Recipes.ITEM_ORDER:
		var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var c: Color = Recipes.get_item_color(item_id)
		var hi: Color = Recipes.get_item_accent(item_id)
		match item_id:
			"coal":
				_fill_circle_img(img, Vector2(7.5, 8.0), 4.6, c)
				_fill_rect_img(img, Rect2i(5, 5, 3, 2), hi)
			"iron", "copper":
				_fill_circle_img(img, Vector2(7.0, 8.5), 4.2, c)
				_fill_circle_img(img, Vector2(10.0, 6.5), 2.8, hi)
			"quartz":
				for y: int in range(3, 13):
					var half_w: int = maxi(1, 4 - absi(y - 8) / 2)
					_fill_rect_img(img, Rect2i(8 - half_w, y, half_w * 2, 1), c)
				_fill_rect_img(img, Rect2i(7, 4, 2, 7), hi)
			"iron_plate":
				_fill_rect_img(img, Rect2i(3, 4, 10, 8), c)
				_fill_rect_img(img, Rect2i(3, 4, 10, 2), hi)
				_fill_rect_img(img, Rect2i(4, 10, 8, 1), c.darkened(0.25))
			"copper_wire":
				_fill_circle_img(img, Vector2(8.0, 8.0), 5.0, c)
				_fill_circle_img(img, Vector2(8.0, 8.0), 2.3, Color(0, 0, 0, 0))
				_fill_rect_img(img, Rect2i(5, 4, 5, 2), hi)
			"quartz_cell":
				_fill_rect_img(img, Rect2i(4, 3, 8, 10), Color("#37444F"))
				_fill_rect_img(img, Rect2i(5, 4, 6, 8), c)
				_fill_rect_img(img, Rect2i(6, 5, 2, 6), hi)
			"reinforced_hull":
				_fill_rect_img(img, Rect2i(2, 3, 12, 10), c)
				_fill_rect_img(img, Rect2i(3, 4, 10, 2), hi)
				_fill_rect_img(img, Rect2i(5, 7, 6, 3), c.darkened(0.3))
			"copper_stabilizer":
				_fill_rect_img(img, Rect2i(3, 4, 10, 8), Color("#3B4249"))
				_fill_rect_img(img, Rect2i(4, 5, 8, 2), c)
				_fill_rect_img(img, Rect2i(4, 9, 8, 2), hi)
			"launch_core":
				_fill_circle_img(img, Vector2(8.0, 8.0), 5.4, Color("#414850"))
				_fill_circle_img(img, Vector2(8.0, 8.0), 3.4, c)
				_fill_circle_img(img, Vector2(8.0, 8.0), 1.8, hi)

		_add_outline(img, Color(0.08, 0.09, 0.11, 0.92))
		item_textures[item_id] = ImageTexture.create_from_image(img)


func _build_building_icons() -> void:
	for bid: String in Recipes.BUILDING_ORDER:
		var img: Image = Image.create(28, 28, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		match bid:
			"belt":
				_fill_rect_img(img, Rect2i(3, 7, 22, 14), Color("#2B3036"))
				_fill_rect_img(img, Rect2i(5, 9, 18, 10), Color("#464E57"))
				for rx: int in [7, 13, 19]:
					_fill_rect_img(img, Rect2i(rx, 10, 2, 8), Color("#B88C32"))
			"splitter":
				_fill_rect_img(img, Rect2i(4, 4, 20, 20), Color("#464E56"))
				_fill_rect_img(img, Rect2i(6, 6, 16, 16), Color("#636D77"))
				_fill_rect_img(img, Rect2i(13, 12, 11, 4), Color("#D29B34"))
				_fill_rect_img(img, Rect2i(12, 13, 4, 11), Color("#D29B34"))
			"pylon":
				_fill_rect_img(img, Rect2i(9, 19, 10, 6), Color("#4E565E"))
				_fill_rect_img(img, Rect2i(12, 7, 4, 13), Color("#6D7680"))
				_fill_circle_img(img, Vector2(14.0, 7.0), 4.0, Color("#FFCF87"))
			"miner":
				_fill_rect_img(img, Rect2i(4, 5, 20, 18), Color("#58626B"))
				_fill_rect_img(img, Rect2i(7, 8, 14, 12), Color("#363C42"))
				_fill_rect_img(img, Rect2i(10, 10, 8, 8), Color("#C99233"))
			"smelter":
				_fill_rect_img(img, Rect2i(4, 4, 20, 20), Color("#4C5258"))
				_fill_rect_img(img, Rect2i(7, 8, 14, 12), Color("#24282C"))
				_fill_circle_img(img, Vector2(14.0, 14.0), 4.5, Color("#E88635"))
			"assembler":
				_fill_rect_img(img, Rect2i(3, 4, 22, 20), Color("#49535C"))
				_fill_rect_img(img, Rect2i(6, 7, 16, 14), Color("#2D353C"))
				_fill_rect_img(img, Rect2i(9, 10, 10, 8), Color("#6F90A8"))
			"generator":
				_fill_rect_img(img, Rect2i(3, 5, 22, 18), Color("#434A50"))
				_fill_rect_img(img, Rect2i(5, 8, 9, 12), Color("#D97A2E"))
				_fill_rect_img(img, Rect2i(16, 7, 7, 14), Color("#68727C"))
			"storage":
				_fill_rect_img(img, Rect2i(5, 6, 18, 16), Color("#5E5548"))
				_fill_rect_img(img, Rect2i(6, 7, 16, 4), Color("#8B7E6B"))
				_fill_rect_img(img, Rect2i(12, 11, 4, 4), Color("#C8A348"))

		_add_outline(img, Color(0.10, 0.11, 0.13, 0.95))
		building_icons[bid] = ImageTexture.create_from_image(img)


func _build_light_textures() -> void:
	var size: int = 256
	var rad_img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size) * 0.5
	for y: int in range(size):
		for x: int in range(size):
			var dx: float = (float(x) + 0.5 - half) / half
			var dy: float = (float(y) + 0.5 - half) / half
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.75 + 0.25 * a)
			rad_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	light_radial = ImageTexture.create_from_image(rad_img)

	# Directional flashlight cone pointing +X
	var cone_img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var origin_x: float = 20.0
	var origin_y: float = half
	var max_dist: float = float(size) - origin_x - 4.0
	var max_angle: float = deg_to_rad(36.0)
	for y: int in range(size):
		for x: int in range(size):
			var vx: float = float(x) + 0.5 - origin_x
			var vy: float = float(y) + 0.5 - origin_y
			var dist: float = sqrt(vx * vx + vy * vy)
			if vx < -12.0 or dist > max_dist:
				cone_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				continue
			var ang: float = absf(atan2(vy, maxf(1.0, vx)))
			var ang_fade: float = clampf(1.0 - (ang / max_angle), 0.0, 1.0)
			ang_fade = ang_fade * ang_fade
			var dist_fade: float = clampf(1.0 - (dist / max_dist), 0.0, 1.0)
			dist_fade = dist_fade * (1.4 - 0.4 * dist_fade)
			var near_fill: float = clampf(1.0 - (dist / 30.0), 0.0, 1.0) * 0.55
			var intensity: float = clampf(maxf(ang_fade * dist_fade, near_fill), 0.0, 1.0)
			cone_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, intensity))
	light_cone = ImageTexture.create_from_image(cone_img)
