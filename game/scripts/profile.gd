extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const CardDefinitionMigration = preload("res://scripts/card_definition_migration.gd")
const CardBalanceMigration = preload("res://scripts/card_balance_migration.gd")
const Audio = preload("res://scripts/audio_manager.gd")
const ExpeditionRecords = preload("res://scripts/expedition_records.gd")
const InheritanceEligibility = preload("res://scripts/inheritance_eligibility.gd")
const ENDINGS = ["烛火熄灭", "旅人离席", "无瑕的实验", "未被写完的世界", "灰烬里的房子", "金色继承人", "残页守望者"]
const DEFAULT_DATA = {"version":1,"balance_version":1,"owned":[],"seen":[],"bosses":[],"endings":[],"runs":[],"settings":{"music":0.45,"sfx":0.65,"text_scale":1.0,"reduced_motion":false,"high_contrast":false,"haptics":true},"music":{}}
var path = "user://profile_v1.json"
var data = DEFAULT_DATA.duplicate(true)

func load_profile() -> void:
 data = DEFAULT_DATA.duplicate(true)
 if FileAccess.file_exists(path):
  var stored = JSON.parse_string(FileAccess.get_file_as_string(path))
  if stored is Dictionary and stored.get("version",0) == 1:
   var legacy_balance: bool = not stored.has("balance_version")
   if not legacy_balance and not _is_integer_version(stored.balance_version, 1):
    stored = {}
   if stored is Dictionary:
    _load_profile_data(stored, legacy_balance)
 for id in Catalog.starter(): discover(id,true)

func _load_profile_data(stored: Dictionary, legacy_balance: bool) -> void:
 data.balance_version = 1
 for key in ["owned", "seen"]:
  if stored.get(key) is Array:
   data[key] = _valid_card_ids(stored[key], false)
 if stored.get("bosses") is Array:
  data.bosses = _valid_card_ids(stored.bosses, true)
 if stored.get("endings") is Array:
  data.endings = _valid_endings(stored.endings)
 if stored.get("runs") is Array:
  data.runs = _valid_runs(stored.runs, legacy_balance)
 if stored.get("settings") is Dictionary:
  for key in ["music", "sfx", "text_scale"]:
   if stored.settings.has(key) and _is_finite_number(stored.settings[key]):
    var minimum = 0.9 if key == "text_scale" else 0.0
    var maximum = 1.25 if key == "text_scale" else 1.0
    data.settings[key] = clampf(float(stored.settings[key]), minimum, maximum)
  for key in ["reduced_motion", "high_contrast", "haptics"]:
   if stored.settings.get(key) is bool:
    data.settings[key] = stored.settings[key]
 if stored.get("music") is Dictionary:
  for key in stored.music:
   if key is String and Audio.TRACKS.has(key) and stored.music[key] is String:
    data.music[key] = stored.music[key]

func _is_integer_version(value: Variant, expected: int) -> bool:
 return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and floor(float(value)) == float(value) and int(value) == expected

func _is_finite_number(value: Variant) -> bool:
 return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))

func _valid_card_ids(values: Array, bosses_only: bool) -> Array:
 var result: Array = []
 for value in values:
  if value == "slime": value = "blue_slime"
  if not value is String or not Catalog.CARDS.has(value): continue
  if bosses_only and not Catalog.CARDS[value].get("boss", false): continue
  if not result.has(value): result.append(value)
 return result

func _valid_endings(values: Array) -> Array:
 var result: Array = []
 for value in values:
  if value is String and ENDINGS.has(value) and not result.has(value):
   result.append(value)
 return result

func _valid_runs(values: Array, legacy_balance: bool = false) -> Array:
 var result: Array = []
 var seen := {}
 for record in values:
  if not record is Dictionary: continue
  var candidate: Dictionary = record.duplicate(true)
  if legacy_balance and not CardBalanceMigration.migrate_record(candidate): continue
  if not CardDefinitionMigration.migrate_legacy_run_record(candidate): continue
  if not ExpeditionRecords.valid_run_record(candidate) or seen.has(candidate.id): continue
  seen[candidate.id] = true
  result.append(candidate)
 return result

func discover(id: String, owned: bool = false) -> void:
 if not Catalog.CARDS.has(id): return
 if not data.seen.has(id): data.seen.append(id)
 if owned and not data.owned.has(id): data.owned.append(id)

func record_run(state: Dictionary) -> void:
 for id in state.get("deck", []):
  if id is String: discover(id,true)
 for id in state.get("defeated", []):
  if not id is String: continue
  discover(id,true)
  if not data.bosses.has(id): data.bosses.append(id)
 if state.get("battle") is Dictionary:
  for unit in state.battle.get("board", []):
   if unit is Dictionary and unit.get("id", "") is String: discover(unit.id,true)
  for unit in state.battle.get("enemy", []):
   if unit is Dictionary and unit.get("id", "") is String: discover(unit.id)
 if state.get("phase", "") == "ending" and state.get("ending", "") is String and not data.endings.has(state.ending): data.endings.append(state.ending)
 if state.get("phase", "") == "ending": archive_run(state)

func archive_run(state: Dictionary, abandoned: bool = false) -> bool:
 if not state.has("run_id") or not state.run_id is String or state.run_id.is_empty(): return false
 for existing in data.runs:
  if existing.id == state.run_id: return false
 var result := "abandoned" if abandoned else "death" if state.get("ending", "") == "烛火熄灭" or int(state.get("hp", 1)) <= 0 else "left" if state.get("ending", "") == "旅人离席" else "victory" if state.get("phase", "") == "ending" else "left"
 var record := ExpeditionRecords.make_record(state, result)
 if not ExpeditionRecords.valid_run_record(record): return false
 data.runs.append(record)
 while data.runs.size() > 10000: data.runs.pop_front()
 return true

func inheritance_candidates() -> Array:
 return inheritance_source().get("inheritance", []).duplicate(true)

func inheritance_source() -> Dictionary:
 if data.runs.is_empty(): return {}
 var last: Dictionary = data.runs[data.runs.size() - 1]
 return last.duplicate(true) if InheritanceEligibility.eligible_record(last) else {}

func save() -> bool:
 var file = FileAccess.open(path + ".tmp",FileAccess.WRITE)
 if file == null: return false
 file.store_string(JSON.stringify(data))
 file.flush()
 file.close()
 return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path)) == OK
