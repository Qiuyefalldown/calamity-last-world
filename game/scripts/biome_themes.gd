extends RefCounted
## Data registry for regional palettes and pixel decorations. Definitions are
## copied on both input and output so callers cannot mutate shared mod data.

const DATA_PATH := "res://content/biomes.json"
const FALLBACK_ID := "grassland"
const MAX_STAGE_MAPPINGS := 128
const REQUIRED_PALETTE_COLORS := ["bg", "ground", "table", "trim", "detail", "accent"]
static var _themes: Dictionary = {}
static var _stage_theme_ids: Array = []
static var _loaded := false
static var _loading := false

static func _ensure_loaded() -> void:
	if not _loaded:
		reload()

static func reload() -> bool:
	_loading = true
	_loaded = true
	_themes.clear()
	_stage_theme_ids.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("Biome themes data is missing: " + DATA_PATH)
		_loading = false
		return false
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_warning("Biome themes data could not be opened: " + DATA_PATH)
		_loading = false
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("Biome themes data must contain an object")
		_loading = false
		return false
	var raw_stages: Variant = parsed.get("stage_themes", [])
	var raw_themes: Variant = parsed.get("themes", [])
	if not raw_themes is Array:
		_loading = false
		return false
	var accepted := true
	for definition in raw_themes:
		if not register_theme(definition):
			accepted = false
	if not raw_stages is Array:
		accepted = false
	else:
		for raw_id in raw_stages:
			if raw_id is String and _themes.has(raw_id):
				_stage_theme_ids.append(raw_id)
			else:
				_stage_theme_ids.append(FALLBACK_ID)
				accepted = false
	_loading = false
	return accepted

static func reset() -> bool:
	return reload()

static func _is_hex_color(value: String) -> bool:
	var hex := value.strip_edges()
	if hex.begins_with("#"):
		hex = hex.substr(1)
	if hex.length() != 6 and hex.length() != 8:
		return false
	for index in range(hex.length()):
		if not hex[index] in "0123456789abcdefABCDEF":
			return false
	return true

static func valid_definition(definition: Variant) -> bool:
	if not definition is Dictionary:
		return false
	var raw_id: Variant = definition.get("id", "")
	var raw_terrain: Variant = definition.get("terrain", "")
	if not raw_id is String or not raw_terrain is String:
		return false
	var id: String = raw_id.strip_edges()
	var palette: Variant = definition.get("palette", {})
	var decor: Variant = definition.get("decor", [])
	var terrain: String = raw_terrain.strip_edges()
	if id.is_empty() or terrain.is_empty() or not palette is Dictionary or not decor is Array:
		return false
	for required_color in REQUIRED_PALETTE_COLORS:
		if not palette.has(required_color):
			return false
	for color_key in palette:
		var value: Variant = palette[color_key]
		if not color_key is String or not value is String or not _is_hex_color(value):
			return false
	for item in decor:
		if not item is String or item.strip_edges().is_empty():
			return false
	return true

static func register_theme(definition: Variant) -> bool:
	if not _loading: _ensure_loaded()
	if not valid_definition(definition): return false
	var id: String = definition.id.strip_edges()
	var value: Dictionary = definition.duplicate(true)
	value.id = id
	value.terrain = value.terrain.strip_edges()
	for color_key in value.palette:
		value.palette[color_key] = value.palette[color_key].strip_edges().trim_prefix("#")
	_themes[id] = value
	return true

static func get_theme(id: String) -> Dictionary:
	_ensure_loaded()
	if _themes.has(id):
		return _themes[id].duplicate(true)
	if _themes.has(FALLBACK_ID):
		return _themes[FALLBACK_ID].duplicate(true)
	return {}

static func ids() -> Array:
	_ensure_loaded()
	var result := _themes.keys()
	result.sort()
	return result

static func stage_theme_ids() -> Array:
	_ensure_loaded()
	return _stage_theme_ids.duplicate()

static func set_stage_theme(stage: int, theme_id: String) -> bool:
	_ensure_loaded()
	if stage < 0 or stage >= MAX_STAGE_MAPPINGS or not _themes.has(theme_id):
		return false
	while _stage_theme_ids.size() <= stage:
		_stage_theme_ids.append(FALLBACK_ID)
	_stage_theme_ids[stage] = theme_id
	return true

static func for_stage(stage: int) -> Dictionary:
	_ensure_loaded()
	var id := FALLBACK_ID
	if stage >= 0 and stage < _stage_theme_ids.size():
		id = str(_stage_theme_ids[stage])
	var definition := get_theme(id)
	definition["region_mode"] = "battle"
	return definition

static func for_location(state: Dictionary, page: String) -> Dictionary:
	_ensure_loaded()
	var stage := int(state.get("stage", 0))
	var phase := str(state.get("phase", ""))
	var mode := "camp"
	var definition: Dictionary
	match page:
		"map":
			definition = for_stage(stage)
			mode = "route"
		"game":
			if phase == "battle":
				definition = for_stage(stage)
				mode = "battle"
			else:
				definition = get_theme(FALLBACK_ID)
				mode = "camp"
		"forge":
			definition = for_stage(stage)
			mode = "forge"
		"lab":
			definition = get_theme("lab")
			mode = "lab"
		"shop", "market":
			definition = get_theme(FALLBACK_ID)
			mode = "camp"
		"menu", "settings", "archive", "deck", "room":
			definition = get_theme(FALLBACK_ID)
			mode = "menu"
		_:
			definition = get_theme(FALLBACK_ID)
			mode = "camp"
	definition["region_mode"] = mode
	return definition
