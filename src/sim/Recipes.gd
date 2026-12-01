class_name Recipes
extends RefCounted

const DIR_RIGHT: int = 0
const DIR_DOWN: int = 1
const DIR_LEFT: int = 2
const DIR_UP: int = 3

const ITEM_ORDER: Array[String] = [
	"coal",
	"iron",
	"copper",
	"quartz",
	"iron_plate",
	"copper_wire",
	"quartz_cell",
	"reinforced_hull",
	"copper_stabilizer",
	"launch_core",
]

const BUILDING_ORDER: Array[String] = [
	"belt",
	"splitter",
	"pylon",
	"miner",
	"smelter",
	"assembler",
	"generator",
	"storage",
]

const ASSEMBLER_RECIPES_ORDER: Array[String] = [
	"reinforced_hull",
	"copper_stabilizer",
	"launch_core",
]

const ITEMS: Dictionary = {
	"coal": {
		"name": "Уголь",
		"short": "УГ",
		"color": Color(0.16, 0.17, 0.19),
		"accent": Color(0.32, 0.34, 0.38),
	},
	"iron": {
		"name": "Железная руда",
		"short": "ЖР",
		"color": Color(0.50, 0.55, 0.60),
		"accent": Color(0.70, 0.75, 0.80),
	},
	"copper": {
		"name": "Медная руда",
		"short": "МР",
		"color": Color(0.75, 0.44, 0.25),
		"accent": Color(0.90, 0.60, 0.36),
	},
	"quartz": {
		"name": "Кварц",
		"short": "КВ",
		"color": Color(0.76, 0.89, 0.96),
		"accent": Color(0.94, 0.98, 1.00),
	},
	"iron_plate": {
		"name": "Железная плита",
		"short": "ПЛ",
		"color": Color(0.66, 0.71, 0.77),
		"accent": Color(0.86, 0.90, 0.95),
	},
	"copper_wire": {
		"name": "Медный провод",
		"short": "ПР",
		"color": Color(0.87, 0.54, 0.30),
		"accent": Color(0.98, 0.72, 0.44),
	},
	"quartz_cell": {
		"name": "Кварцевый элемент",
		"short": "ЭЛ",
		"color": Color(0.62, 0.86, 0.95),
		"accent": Color(0.92, 0.99, 1.00),
	},
	"reinforced_hull": {
		"name": "Усиленный корпус",
		"short": "КР",
		"color": Color(0.58, 0.64, 0.69),
		"accent": Color(0.89, 0.68, 0.30),
	},
	"copper_stabilizer": {
		"name": "Медный стабилизатор",
		"short": "СТ",
		"color": Color(0.82, 0.53, 0.29),
		"accent": Color(0.95, 0.81, 0.48),
	},
	"launch_core": {
		"name": "Ядро запуска",
		"short": "ЯД",
		"color": Color(0.86, 0.75, 0.45),
		"accent": Color(0.72, 0.93, 0.99),
	},
}

const SMELTER_RECIPES: Dictionary = {
	"iron": {"output": "iron_plate", "ticks": 4},
	"copper": {"output": "copper_wire", "ticks": 4},
	"quartz": {"output": "quartz_cell", "ticks": 4},
}

const ASSEMBLER_RECIPES: Dictionary = {
	"reinforced_hull": {
		"name": "Усиленный корпус",
		"inputs": {"iron_plate": 3},
		"output": "reinforced_hull",
		"ticks": 6,
	},
	"copper_stabilizer": {
		"name": "Медный стабилизатор",
		"inputs": {"iron_plate": 2, "copper_wire": 2},
		"output": "copper_stabilizer",
		"ticks": 6,
	},
	"launch_core": {
		"name": "Ядро запуска",
		"inputs": {"copper_stabilizer": 2, "quartz_cell": 2},
		"output": "launch_core",
		"ticks": 6,
	},
}

const BUILDINGS: Dictionary = {
	"belt": {
		"slot": 1,
		"name": "Лента",
		"cost": {"iron_plate": 1},
		"craft_yield": 4,
		"watts_use": 0,
		"watts_gen": 0,
		"solid_for_player": false,
		"rotatable": true,
	},
	"splitter": {
		"slot": 2,
		"name": "Сплиттер",
		"cost": {"iron_plate": 3},
		"craft_yield": 1,
		"watts_use": 0,
		"watts_gen": 0,
		"solid_for_player": true,
		"rotatable": true,
	},
	"pylon": {
		"slot": 3,
		"name": "Пилон",
		"cost": {"iron_plate": 2},
		"craft_yield": 1,
		"watts_use": 5,
		"watts_gen": 0,
		"solid_for_player": false,
		"rotatable": false,
	},
	"miner": {
		"slot": 4,
		"name": "Бур",
		"cost": {"iron_plate": 5},
		"craft_yield": 1,
		"watts_use": 10,
		"watts_gen": 0,
		"solid_for_player": true,
		"rotatable": true,
	},
	"smelter": {
		"slot": 5,
		"name": "Плавильня",
		"cost": {"iron_plate": 5},
		"craft_yield": 1,
		"watts_use": 15,
		"watts_gen": 0,
		"solid_for_player": true,
		"rotatable": true,
	},
	"assembler": {
		"slot": 6,
		"name": "Сборщик",
		"cost": {"iron_plate": 8},
		"craft_yield": 1,
		"watts_use": 20,
		"watts_gen": 0,
		"solid_for_player": true,
		"rotatable": true,
	},
	"generator": {
		"slot": 7,
		"name": "Генератор",
		"cost": {"iron_plate": 8, "copper_wire": 4},
		"craft_yield": 1,
		"watts_use": 0,
		"watts_gen": 80,
		"solid_for_player": true,
		"rotatable": false,
	},
	"storage": {
		"slot": 8,
		"name": "Сундук",
		"cost": {"iron_plate": 3},
		"craft_yield": 1,
		"watts_use": 0,
		"watts_gen": 0,
		"solid_for_player": true,
		"rotatable": false,
	},
}


static func dir_to_vec(dir: int) -> Vector2i:
	var d: int = posmod(dir, 4)
	match d:
		DIR_RIGHT:
			return Vector2i(1, 0)
		DIR_DOWN:
			return Vector2i(0, 1)
		DIR_LEFT:
			return Vector2i(-1, 0)
		_:
			return Vector2i(0, -1)


static func vec_to_dir(v: Vector2i) -> int:
	if v.x > 0:
		return DIR_RIGHT
	if v.y > 0:
		return DIR_DOWN
	if v.x < 0:
		return DIR_LEFT
	return DIR_UP


static func get_item_name(item_id: String) -> String:
	if ITEMS.has(item_id):
		var info: Dictionary = ITEMS[item_id]
		return String(info.get("name", item_id))
	return item_id


static func get_item_short(item_id: String) -> String:
	if ITEMS.has(item_id):
		var info: Dictionary = ITEMS[item_id]
		return String(info.get("short", item_id))
	return item_id


static func get_item_color(item_id: String) -> Color:
	if ITEMS.has(item_id):
		var info: Dictionary = ITEMS[item_id]
		var c: Variant = info.get("color", Color.WHITE)
		if c is Color:
			return c
	return Color.WHITE


static func get_item_accent(item_id: String) -> Color:
	if ITEMS.has(item_id):
		var info: Dictionary = ITEMS[item_id]
		var c: Variant = info.get("accent", Color.WHITE)
		if c is Color:
			return c
	return Color.WHITE


static func get_building_def(building_id: String) -> Dictionary:
	if BUILDINGS.has(building_id):
		var d: Dictionary = BUILDINGS[building_id]
		return d
	return {}


static func get_building_name(building_id: String) -> String:
	var d: Dictionary = get_building_def(building_id)
	return String(d.get("name", building_id))


static func is_building_solid(building_id: String) -> bool:
	var d: Dictionary = get_building_def(building_id)
	return bool(d.get("solid_for_player", false))


static func is_building_rotatable(building_id: String) -> bool:
	var d: Dictionary = get_building_def(building_id)
	return bool(d.get("rotatable", false))


static func get_smelter_output(input_item: String) -> String:
	if SMELTER_RECIPES.has(input_item):
		var r: Dictionary = SMELTER_RECIPES[input_item]
		return String(r.get("output", ""))
	return ""


static func get_assembler_recipe(recipe_id: String) -> Dictionary:
	if ASSEMBLER_RECIPES.has(recipe_id):
		var r: Dictionary = ASSEMBLER_RECIPES[recipe_id]
		return r
	return {}
