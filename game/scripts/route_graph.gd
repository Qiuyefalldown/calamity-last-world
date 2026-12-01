extends RefCounted
## Current deterministic route generation and topology sampling.

const NODE_TYPES := ["mine", "lab", "hunt", "home", "forge", "rest", "monument", "stellar_altar", "devil_contract"]
const WEIGHTS := {"mine": 40, "lab": 40, "hunt": 40, "home": 15, "forge": 15, "rest": 24, "monument": 3, "stellar_altar": 3, "devil_contract": 3}
const LAYER_COUNT := 5
const COLUMN_COUNT := 4
const CACHE_LIMIT := 16
static var _recent_graphs: Dictionary = {}
static var _recent_keys: Array = []

static func generate(seed_value: Variant, stage: int) -> Dictionary:
	var cache_key := "%s:%d" % [str(seed_value), stage]
	if _recent_graphs.has(cache_key): return _recent_graphs[cache_key].duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("route-v3:%s:%d" % [str(seed_value), stage])
	var columns: Array = []
	for _attempt in range(256):
		columns.clear()
		for _layer in range(LAYER_COUNT - 1): columns.append(_pick_columns(rng, rng.randi_range(2, 3)))
		columns.append(_pick_columns(rng, rng.randi_range(2, 4)))
		if _compatible_layers(columns): break
	if not _compatible_layers(columns): columns = [[0, 1], [0, 1], [0, 1], [0, 1], [0, 1]]

	var graph := {"version": 3, "stage": stage, "layers": [], "nodes": {}, "edges": {}}
	for layer in range(LAYER_COUNT):
		var nodes: Array = []
		for column in columns[layer]:
			var kind := _pick_type(rng) if layer < LAYER_COUNT - 1 else _pick_boss_approach_type(rng)
			var node := {"id": "l%d-c%d" % [layer, column], "layer": layer, "column": column, "type": kind}
			nodes.append(node)
			graph.nodes[node.id] = node
			graph.edges[node.id] = []
		graph.layers.append(nodes)
	for layer in range(LAYER_COUNT - 1):
		var previous: Array = graph.layers[layer]
		var next: Array = graph.layers[layer + 1]
		var pairs: Array = _eligible_pairs(previous, next)
		var masks: Array = _sparse_edge_masks(previous, next, pairs)
		var mask: int = masks[rng.randi_range(0, masks.size() - 1)]
		for pair_index in range(pairs.size()):
			if mask & (1 << pair_index):
				var pair: Dictionary = pairs[pair_index]
				_add_edge(graph, pair.source_id, pair.destination_id)
	for node_id in graph.edges: graph.edges[node_id].sort()
	_cache_graph(cache_key, graph)
	return graph

static func _pick_type(rng: RandomNumberGenerator) -> String:
	var total_weight := 0
	for kind in NODE_TYPES: total_weight += int(WEIGHTS[kind])
	var roll := rng.randi_range(1, total_weight)
	var total := 0
	for kind in NODE_TYPES:
		total += int(WEIGHTS[kind])
		if roll <= total: return kind
	return "mine"

static func _pick_boss_approach_type(rng: RandomNumberGenerator) -> String:
	# Condition the same event weights on the two allowed approach types.
	var rest_weight := int(WEIGHTS.rest)
	return "rest" if rng.randi_range(1, rest_weight + int(WEIGHTS.forge)) <= rest_weight else "forge"

static func _cache_graph(cache_key: String, graph: Dictionary) -> void:
	if _recent_keys.size() >= CACHE_LIMIT: _recent_graphs.erase(_recent_keys.pop_front())
	_recent_keys.append(cache_key)
	_recent_graphs[cache_key] = graph.duplicate(true)

static func _pick_columns(rng: RandomNumberGenerator, count: int) -> Array[int]:
	var pool: Array[int] = [0, 1, 2, 3]
	for i in range(count):
		var j := rng.randi_range(i, pool.size() - 1)
		var temp := pool[i]
		pool[i] = pool[j]
		pool[j] = temp
	var result := pool.slice(0, count)
	result.sort()
	return result

static func _compatible_layers(columns: Array) -> bool:
	if columns.size() != LAYER_COUNT: return false
	for layer in range(LAYER_COUNT - 1):
		if not _has_sparse_transition(columns[layer], columns[layer + 1]): return false
	return true

static func _has_sparse_transition(previous_columns: Array, next_columns: Array) -> bool:
	var previous_nodes: Array = []
	var next_nodes: Array = []
	for column in previous_columns: previous_nodes.append({"column": column, "id": str(column)})
	for column in next_columns: next_nodes.append({"column": column, "id": str(column)})
	var pairs: Array = _eligible_pairs(previous_nodes, next_nodes)
	return not _sparse_edge_masks(previous_nodes, next_nodes, pairs).is_empty()

static func _eligible_pairs(previous: Array, next: Array) -> Array:
	var pairs: Array = []
	for source_index in range(previous.size()):
		var source: Dictionary = previous[source_index]
		for destination_index in range(next.size()):
			var destination: Dictionary = next[destination_index]
			if absi(int(source.column) - int(destination.column)) <= 1:
				pairs.append({"source_index": source_index, "destination_index": destination_index, "source_id": source.id, "destination_id": destination.id})
	return pairs

static func _sparse_edge_masks(previous: Array, next: Array, pairs: Array) -> Array:
	var valid_masks: Array = []
	var crossing_masks: Array[int] = []
	for pair_index in range(pairs.size()):
		var pair: Dictionary = pairs[pair_index]
		var conflicts := 0
		for other_index in range(pair_index + 1, pairs.size()):
			var other: Dictionary = pairs[other_index]
			if pair.source_index != other.source_index and pair.destination_index != other.destination_index and pair.source_index < other.source_index and pair.destination_index > other.destination_index:
				conflicts |= 1 << other_index
		crossing_masks.append(conflicts)
	for mask in range(1, 1 << pairs.size()):
		var has_crossing := false
		for pair_index in range(pairs.size()):
			if mask & (1 << pair_index) and mask & crossing_masks[pair_index]:
				has_crossing = true
				break
		if has_crossing: continue
		var outgoing := PackedInt32Array()
		var incoming := PackedInt32Array()
		outgoing.resize(previous.size())
		incoming.resize(next.size())
		var edge_count := 0
		for pair_index in range(pairs.size()):
			if mask & (1 << pair_index):
				var pair: Dictionary = pairs[pair_index]
				outgoing[pair.source_index] += 1
				incoming[pair.destination_index] += 1
				edge_count += 1
		if edge_count == pairs.size(): continue
		var has_branch := false
		var has_merge := false
		var covers_all := true
		for degree in outgoing:
			if degree == 0: covers_all = false
			if degree > 1: has_branch = true
		for degree in incoming:
			if degree == 0: covers_all = false
			if degree > 1: has_merge = true
		if covers_all and has_branch and has_merge: valid_masks.append(mask)
	return valid_masks

static func _add_edge(graph: Dictionary, source_id: String, destination_id: String) -> void:
	if graph.edges.has(source_id) and not graph.edges[source_id].has(destination_id): graph.edges[source_id].append(destination_id)
