extends RefCounted
## Migration, normalization, and validation for persisted route-map data.

const RouteGraph = preload("res://scripts/route_graph.gd")

static func migrate_visited_history(graph: Dictionary, history: Array, stage: int, route_step: int) -> Dictionary:
	var migrated := graph.duplicate(true)
	var chosen_by_step := {}
	var required_ids := {}
	for record in history:
		if record is Dictionary and int(record.get("stage", -1)) == stage and int(record.get("step", -1)) < route_step and _valid_node_id(str(record.get("node_id", "")), int(record.get("step", -1))):
			required_ids[str(record.node_id)] = true
	for record in history:
		if not record is Dictionary or int(record.get("stage", -1)) != stage: continue
		var step := int(record.get("step", -1))
		if step < 0 or step >= route_step or step >= RouteGraph.LAYER_COUNT: continue
		var wanted_id := str(record.get("node_id", ""))
		var node: Dictionary = {}
		if _valid_node_id(wanted_id, step):
			if migrated.nodes.has(wanted_id):
				node = migrated.nodes[wanted_id]
			else:
				var column := int(wanted_id.get_slice("c", 1))
				if migrated.layers[step].size() >= 3:
					for removable in migrated.layers[step]:
						if not required_ids.has(str(removable.id)):
							_remove_node(migrated, str(removable.id))
							break
				node = _insert_node(migrated, step, column)
		else:
			for candidate in migrated.layers[step]:
				if candidate.type == str(record.get("choice", "")):
					node = candidate
					break
			if node.is_empty(): node = migrated.layers[step][0]
			record.node_id = str(node.id)
			record.route_version = 3
		var choice := str(record.get("choice", ""))
		if choice in ["mine", "ruins", "hunt", "rest", "forge", "home", "lab", "monument"]:
			_set_node_type(migrated, str(node.id), choice)
		chosen_by_step[step] = str(node.id)
		if not record.has("route_version"): record.route_version = 3

	for step in range(1, route_step):
		if not chosen_by_step.has(step - 1) or not chosen_by_step.has(step): continue
		var source_id: String = chosen_by_step[step - 1]
		var destination_id: String = chosen_by_step[step]
		if migrated.edges.has(source_id) and migrated.nodes.has(destination_id):
			_add_edge(migrated, source_id, destination_id)
	_ensure_transition_coverage(migrated)
	for node_id in migrated.edges: migrated.edges[node_id].sort()
	return migrated

static func _insert_node(graph: Dictionary, layer: int, column: int) -> Dictionary:
	var id := "l%d-c%d" % [layer, column]
	if graph.nodes.has(id): return graph.nodes[id]
	var node := {"id": id, "layer": layer, "column": column, "type": "rest" if layer == RouteGraph.LAYER_COUNT - 1 else "mine"}
	graph.layers[layer].append(node)
	graph.layers[layer].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.column) < int(b.column))
	graph.nodes[id] = node
	graph.edges[id] = []
	return node

static func _remove_node(graph: Dictionary, node_id: String) -> void:
	if not graph.nodes.has(node_id): return
	graph.nodes.erase(node_id)
	graph.edges.erase(node_id)
	for layer in graph.layers:
		for index in range(layer.size() - 1, -1, -1):
			if str(layer[index].id) == node_id: layer.remove_at(index)
	for source_id in graph.edges:
		graph.edges[source_id].erase(node_id)

static func _set_node_type(graph: Dictionary, node_id: String, kind: String) -> void:
	if graph.nodes.has(node_id): graph.nodes[node_id].type = kind
	for layer in graph.layers:
		for node in layer:
			if str(node.id) == node_id: node.type = kind

static func _ensure_transition_coverage(graph: Dictionary) -> void:
	for _pass in range(RouteGraph.LAYER_COUNT):
		var prior_node_count: int = graph.nodes.size()
		for layer_index in range(graph.layers.size() - 1):
			var sources: Array = graph.layers[layer_index]
			var destinations: Array = graph.layers[layer_index + 1]
			for source in sources:
				if not graph.edges[source.id].is_empty(): continue
				var destination: Dictionary = _nearest_adjacent(destinations, int(source.column))
				if destination.is_empty():
					destination = _insert_node(graph, layer_index + 1, int(source.column))
					destinations = graph.layers[layer_index + 1]
				_add_edge(graph, str(source.id), str(destination.id))
			for destination in destinations:
				var has_incoming := false
				for source in graph.layers[layer_index]:
					if graph.edges[source.id].has(destination.id): has_incoming = true
				if has_incoming: continue
				var source: Dictionary = _nearest_adjacent(graph.layers[layer_index], int(destination.column))
				if source.is_empty(): source = _insert_node(graph, layer_index, int(destination.column))
				_add_edge(graph, str(source.id), str(destination.id))
		if graph.nodes.size() == prior_node_count: break

static func _nearest_adjacent(nodes: Array, column: int) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := RouteGraph.COLUMN_COUNT + 1
	for node in nodes:
		var distance := absi(int(node.column) - column)
		if distance <= 1 and distance < best_distance:
			best = node
			best_distance = distance
	return best

static func _valid_node_id(node_id: String, layer: int) -> bool:
	if not node_id.begins_with("l%d-c" % layer): return false
	var column_text := node_id.get_slice("c", 1)
	if not column_text.is_valid_int(): return false
	var column := int(column_text)
	return column >= 0 and column < RouteGraph.COLUMN_COUNT and node_id == "l%d-c%d" % [layer, column]

static func validate_snapshot(value: Variant, stage: int, route_step: int, history: Array, current_route_version: int) -> bool:
	if not value is Dictionary or value.size() != 5: return false
	for key in ["version", "stage", "layers", "nodes", "edges"]:
		if not value.has(key): return false
	if not _is_integer(value.version) or int(value.version) not in [1, 2, 3]: return false
	if not _is_integer(value.stage) or int(value.stage) != stage: return false
	if not value.layers is Array or not value.nodes is Dictionary or not value.edges is Dictionary: return false
	var version := int(value.version)
	var expected_layers := 3 if version == 1 else RouteGraph.LAYER_COUNT
	if value.layers.size() != expected_layers: return false
	if value.nodes.size() < expected_layers * 2 or value.nodes.size() > expected_layers * RouteGraph.COLUMN_COUNT: return false
	if value.edges.size() != value.nodes.size(): return false
	var historical_nodes := {}
	for record in history:
		if record is Dictionary and int(record.get("stage", -1)) == stage and record.has("node_id"):
			historical_nodes[str(record.node_id)] = record
	var seen_ids := {}
	var layer_ids: Array = []
	for layer_index in range(expected_layers):
		var layer: Variant = value.layers[layer_index]
		if not layer is Array or layer.size() < 2 or layer.size() > RouteGraph.COLUMN_COUNT: return false
		if version == 1 and layer.size() != 3: return false
		if version == 2 and layer.size() > 3: return false
		if version == 3 and layer_index < RouteGraph.LAYER_COUNT - 1 and layer.size() > 3: return false
		var columns := {}
		var ids: Array = []
		for node_value in layer:
			if not node_value is Dictionary or node_value.size() != 4: return false
			for key in ["id", "layer", "column", "type"]:
				if not node_value.has(key): return false
			if not node_value.id is String or not _is_integer(node_value.layer) or not _is_integer(node_value.column) or not node_value.type is String: return false
			var node_id: String = node_value.id
			var column := int(node_value.column)
			if int(node_value.layer) != layer_index or column < 0 or column >= RouteGraph.COLUMN_COUNT or columns.has(column): return false
			if version == 1 and column >= 3: return false
			if not _valid_node_id(node_id, layer_index) or seen_ids.has(node_id): return false
			if not value.nodes.has(node_id) or value.nodes[node_id] != node_value: return false
			columns[column] = true
			seen_ids[node_id] = true
			ids.append(node_id)
		layer_ids.append(ids)
	if seen_ids.size() != value.nodes.size(): return false
	for node_id in value.nodes:
		if not node_id is String or not seen_ids.has(node_id) or not value.edges.has(node_id): return false
		var node: Dictionary = value.nodes[node_id]
		var kind: String = node.type
		var allowed := RouteGraph.NODE_TYPES
		if version == 1: allowed = ["mine", "ruins", "hunt"]
		elif version == 2: allowed = ["mine", "ruins", "hunt", "rest", "forge", "home", "lab", "monument"]
		if not kind in allowed:
			if not (version == 3 and historical_nodes.has(node_id) and int(historical_nodes[node_id].step) < route_step and kind in ["ruins"]): return false
		var outgoing: Variant = value.edges[node_id]
		if not outgoing is Array or outgoing.size() > RouteGraph.COLUMN_COUNT: return false
		var edge_seen := {}
		for destination_id in outgoing:
			if not destination_id is String or edge_seen.has(destination_id) or not seen_ids.has(destination_id): return false
			edge_seen[destination_id] = true
			var destination: Dictionary = value.nodes[destination_id]
			if int(destination.layer) != int(node.layer) + 1: return false
			if version >= 2 and absi(int(destination.column) - int(node.column)) > 1:
				var source_record: Dictionary = historical_nodes.get(node_id, {})
				var destination_record: Dictionary = historical_nodes.get(destination_id, {})
				var archived_path_edge := not source_record.is_empty() and not destination_record.is_empty()
				archived_path_edge = archived_path_edge and int(source_record.get("step", -1)) == int(node.layer) and int(destination_record.get("step", -1)) == int(source_record.get("step", -1)) + 1
				if not archived_path_edge: return false
			if version == 1 and absi(int(destination.column) - int(node.column)) > 2: return false
		if int(node.layer) < expected_layers - 1 and outgoing.is_empty(): return false
		if int(node.layer) == expected_layers - 1 and not outgoing.is_empty(): return false
	for layer_index in range(1, expected_layers):
		for node_id in layer_ids[layer_index]:
			var has_incoming := false
			for source_id in value.edges:
				if value.edges[source_id].has(node_id): has_incoming = true
			if not has_incoming: return false
	if version == 3:
		for node in value.layers[expected_layers - 1]:
			if node.type in ["rest", "forge"]: continue
			if not historical_nodes.has(node.id) or int(historical_nodes[node.id].step) != expected_layers - 1 or route_step <= expected_layers - 1: return false
	var records_by_step := {}
	for record in history:
		if not record is Dictionary or int(record.get("stage", -1)) != stage: continue
		var step := int(record.get("step", -1))
		if step < 0 or step >= route_step: continue
		if records_by_step.has(step): return false
		if version == 1 and not record.has("node_id"):
			var legacy_choice_found := false
			for legacy_node in value.layers[step]:
				if str(legacy_node.type) == str(record.get("choice", "")): legacy_choice_found = true
			if not legacy_choice_found: return false
			records_by_step[step] = ""
			continue
		if not record.has("node_id"): return false
		var node_id := str(record.node_id)
		if not value.nodes.has(node_id): return false
		var node: Dictionary = value.nodes[node_id]
		if int(node.layer) != step or node.type != str(record.get("choice", "")): return false
		if step > 0:
			if not records_by_step.has(step - 1): return false
			if version != 1 and not value.edges.get(records_by_step[step - 1], []).has(node_id): return false
		records_by_step[step] = node_id
	if current_route_version >= 2 and records_by_step.size() != route_step: return false
	return true

static func normalize_snapshot(value: Dictionary) -> void:
	for key in ["version", "stage"]:
		if value.has(key): value[key] = int(value[key])
	if value.get("layers", []) is Array:
		for layer in value.layers:
			if not layer is Array: continue
			for node in layer:
				if not node is Dictionary: continue
				for key in ["layer", "column"]:
					if node.has(key): node[key] = int(node[key])
	if value.get("nodes", {}) is Dictionary:
		for node_id in value.nodes:
			var node: Variant = value.nodes[node_id]
			if not node is Dictionary: continue
			for key in ["layer", "column"]:
				if node.has(key): node[key] = int(node[key])

static func _is_integer(value: Variant) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number

static func _add_edge(graph: Dictionary, source_id: String, destination_id: String) -> void:
	if graph.edges.has(source_id) and not graph.edges[source_id].has(destination_id): graph.edges[source_id].append(destination_id)
