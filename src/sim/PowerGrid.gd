class_name PowerGrid
extends RefCounted

enum State {
	NORMAL = 0,
	BROWNOUT = 1,
	BLACKOUT = 2,
}

const LINK_RADIUS: float = 6.0
const LINK_RADIUS_SQ: int = 36
const PYLON_LIGHT_RADIUS: float = 5.0


func _collect_bfs_graph(
	seeds: Array[Vector2i],
	all_nodes: Array[Vector2i]
) -> Dictionary:
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for s: Vector2i in seeds:
		if not visited.has(s):
			visited[s] = true
			queue.append(s)

	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for candidate: Vector2i in all_nodes:
			if visited.has(candidate):
				continue
			if (cur - candidate).length_squared() <= LINK_RADIUS_SQ:
				visited[candidate] = true
				queue.append(candidate)

	var cables: Array[Array] = []
	var reached: Array[Vector2i] = []
	for k_var: Variant in visited.keys():
		if k_var is Vector2i:
			reached.append(k_var)

	for i: int in range(reached.size()):
		for j: int in range(i + 1, reached.size()):
			var a: Vector2i = reached[i]
			var b: Vector2i = reached[j]
			if (a - b).length_squared() <= LINK_RADIUS_SQ:
				cables.append([a, b])

	return {
		"nodes": visited,
		"cables": cables,
	}


func evaluate(buildings: Dictionary, elevator_pos: Vector2i) -> Dictionary:
	var all_generators: Array[Vector2i] = []
	var active_generators: Array[Vector2i] = []
	var pylons: Array[Vector2i] = []
	var consumers: Array[Vector2i] = []
	var all_grid_nodes: Array[Vector2i] = []

	for pos_var: Variant in buildings.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var
		var b: Dictionary = buildings[pos]
		var bid: String = String(b.get("id", ""))
		if bid == "generator":
			all_generators.append(pos)
			all_grid_nodes.append(pos)
			var fuel_ticks: int = int(b.get("fuel_ticks", 0))
			var coal: int = int(b.get("coal", 0))
			if fuel_ticks > 0 or coal > 0:
				active_generators.append(pos)
		elif bid == "pylon":
			pylons.append(pos)
			all_grid_nodes.append(pos)
		elif bid == "miner" or bid == "smelter" or bid == "assembler":
			consumers.append(pos)

	var structural: Dictionary = _collect_bfs_graph(all_generators, all_grid_nodes)
	var structural_nodes: Dictionary = structural["nodes"]
	var structural_cables: Array[Array] = structural["cables"]

	var powered: Dictionary = _collect_bfs_graph(active_generators, all_grid_nodes)
	var powered_nodes: Dictionary = powered["nodes"]
	var active_cables: Array[Array] = powered["cables"]

	var powered_pylons: Array[Vector2i] = []
	for p: Vector2i in pylons:
		if powered_nodes.has(p):
			powered_pylons.append(p)

	var powered_machines: Dictionary = {}
	var demand_nodes: Dictionary = powered_nodes if not active_generators.is_empty() else structural_nodes
	var consumption_w: int = 0

	for p: Vector2i in pylons:
		if demand_nodes.has(p):
			consumption_w += int(Recipes.get_building_def("pylon").get("watts_use", 5))

	for m_pos: Vector2i in consumers:
		var has_link: bool = false
		for n_var: Variant in demand_nodes.keys():
			if n_var is Vector2i:
				var n_pos: Vector2i = n_var
				if (m_pos - n_pos).length_squared() <= LINK_RADIUS_SQ:
					has_link = true
					break
		if has_link:
			var mb: Dictionary = buildings[m_pos]
			var mbid: String = String(mb.get("id", ""))
			consumption_w += int(Recipes.get_building_def(mbid).get("watts_use", 0))
			if not active_generators.is_empty():
				powered_machines[m_pos] = true

	var generation_w: int = active_generators.size() * 80
	var state: int = State.NORMAL
	if generation_w <= 0:
		state = State.BLACKOUT
	elif consumption_w > generation_w:
		state = State.BROWNOUT

	var elevator_powered: bool = false
	if state != State.BLACKOUT:
		for n_var: Variant in powered_nodes.keys():
			if n_var is Vector2i:
				var n_pos: Vector2i = n_var
				if (n_pos - elevator_pos).length_squared() <= LINK_RADIUS_SQ:
					elevator_powered = true
					break

	return {
		"state": state,
		"generation_w": generation_w,
		"consumption_w": consumption_w,
		"active_generators": active_generators,
		"all_generators": all_generators,
		"powered_nodes": powered_nodes,
		"powered_pylons": powered_pylons,
		"powered_machines": powered_machines,
		"active_cables": active_cables,
		"structural_cables": structural_cables,
		"elevator_powered": elevator_powered,
	}
