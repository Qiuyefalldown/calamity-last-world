extends RefCounted
## Data-only Mod entry point. All definitions are validated before a manifest is applied.
const Biomes=preload("res://scripts/biome_themes.gd")
const Packs=preload("res://scripts/card_packs.gd")
const MOTION_PATH="res://content/ui_motion.json"
const MAX_MANIFEST_BYTES=65536

static func load_enabled(directories: Array=["res://mods","user://mods"]) -> Dictionary:
 Biomes.reload()
 Packs.reset_catalog()
 var options: Variant=JSON.parse_string(FileAccess.get_file_as_string(MOTION_PATH))
 var report={"loaded":[],"errors":[],"motion":options.duplicate(true) if options is Dictionary else {}}
 for directory in directories:
  if not directory is String or not DirAccess.dir_exists_absolute(directory):continue
  var folders=Array(DirAccess.get_directories_at(directory))
  folders.sort()
  for folder in folders.slice(0,32):
   var path=directory.path_join(folder).path_join("mod.json")
   if not FileAccess.file_exists(path):continue
   var file=FileAccess.open(path,FileAccess.READ)
   if file==null or file.get_length()>MAX_MANIFEST_BYTES:
    report.errors.append(str(folder)+"：无法读取或配置过大")
    continue
   var manifest: Variant=JSON.parse_string(file.get_as_text())
   if manifest is Dictionary and manifest.get("enabled",true)==false:continue
   if not valid_manifest(manifest):
    report.errors.append(str(folder)+"：配置格式无效，已跳过")
    continue
   for theme in manifest.get("themes",[]):Biomes.register_theme(theme)
   for stage in manifest.get("stage_themes",{}):Biomes.set_stage_theme(int(stage),manifest.stage_themes[stage])
   for pack in manifest.get("packs",[]):Packs.register_pack(pack,true)
   report.motion.merge(manifest.get("ui_motion",{}),true)
   report.loaded.append(manifest.id)
 return report

static func valid_manifest(value: Variant) -> bool:
 if not value is Dictionary or not value.get("id") is String or value.id.is_empty() or value.id.length()>64:return false
 if value.has("enabled") and not value.enabled is bool:return false
 var themes: Variant=value.get("themes",[])
 var packs: Variant=value.get("packs",[])
 var stages: Variant=value.get("stage_themes",{})
 var motion: Variant=value.get("ui_motion",{})
 if not themes is Array or themes.size()>64 or not packs is Array or packs.size()>64 or not stages is Dictionary or stages.size()>128 or not motion is Dictionary:return false
 var known=Biomes.ids()
 var seen={}
 for theme in themes:
  if not Biomes.valid_definition(theme):return false
  var id: String=theme.id.strip_edges()
  if seen.has(id):return false
  seen[id]=true
  if not known.has(id):known.append(id)
 seen={}
 for pack in packs:
  if not Packs.valid_definition(pack) or seen.has(pack.id):return false
  seen[pack.id]=true
 for stage in stages:
  if not stage is String or not stage.is_valid_int() or str(int(stage))!=stage or int(stage)<0 or int(stage)>=128:return false
  if not stages[stage] is String or not known.has(stages[stage]):return false
 for key in motion:
  if not key in ["press_scale","release_seconds","page_seconds"]:return false
  var number: Variant=motion[key]
  if not (number is float or number is int) or not is_finite(float(number)):return false
  if key=="press_scale":
   if number<0.9 or number>1.0:return false
  elif number<0.05 or number>0.6:return false
 return true
