extends SceneTree
const Mods=preload("res://scripts/content_mods.gd")
const Biomes=preload("res://scripts/biome_themes.gd")
const Packs=preload("res://scripts/card_packs.gd")
const QA="user://qa_content_mods035"
var checks=0
var failures=0
func check(value: bool,detail: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(detail)
func write_mod(folder: String,value: Dictionary) -> void:
 DirAccess.make_dir_recursive_absolute(QA.path_join(folder))
 var file=FileAccess.open(QA.path_join(folder).path_join("mod.json"),FileAccess.WRITE)
 file.store_string(JSON.stringify(value));file.close()
func _initialize() -> void:
 var theme=Biomes.get_theme("snow")
 theme.id="winter_dunes"
 var pack=Packs.catalog("desert")
 pack.id="winter_cache";pack.name="冻土补给";pack.biome="winter_dunes"
 var good={"id":"winter_test","themes":[theme],"packs":[pack],"stage_themes":{"0":"winter_dunes"},"ui_motion":{"page_seconds":0.25}}
 check(Mods.valid_manifest(good),"A data-only region/pack/motion Mod validates")
 var bad=good.duplicate(true)
 bad.id="broken_test";bad.themes[0].id="should_not_apply";bad.packs[0].draw_count={"bad":true}
 check(not Mods.valid_manifest(bad),"Nested invalid pack fields are rejected before applying a Mod")
 write_mod("10_good",good)
 write_mod("20_bad",bad)
 write_mod("30_disabled",{"id":"disabled_test","enabled":false})
 var report=Mods.load_enabled([QA])
 check(report.loaded==["winter_test"] and report.errors.size()==1,"Only valid enabled Mods load, with isolated diagnostics")
 check(Biomes.for_stage(0).id=="winter_dunes","A Mod can map an existing act to a new biome")
 check(Packs.catalog("winter_cache").biome=="winter_dunes","A Mod can register a themed pack")
 check(is_equal_approx(report.motion.page_seconds,0.25),"A Mod can configure page motion without changing game rules")
 check(not Biomes.ids().has("should_not_apply"),"Invalid Mods never leave partially applied theme data")
 var returned=Biomes.get_theme("winter_dunes")
 returned.palette.accent="000000"
 check(Biomes.get_theme("winter_dunes").palette.accent!=returned.palette.accent,"Theme callers cannot mutate registry definitions")
 for key in ["themes","packs","stage_themes","ui_motion"]:
  var broken=good.duplicate(true);broken[key]="wrong"
  check(not Mods.valid_manifest(broken),"Malformed %s section is rejected" % key)
 var broken=good.duplicate(true);broken.stage_themes={"9999999":"winter_dunes"}
 check(not Mods.valid_manifest(broken),"Unbounded stage mappings are rejected")
 broken=good.duplicate(true);broken.ui_motion.page_seconds=INF
 check(not Mods.valid_manifest(broken),"Nonfinite motion values are rejected")
 for folder in ["10_good","20_bad","30_disabled"]:
  DirAccess.remove_absolute(QA.path_join(folder).path_join("mod.json"))
  DirAccess.remove_absolute(QA.path_join(folder))
 DirAccess.remove_absolute(QA)
 Mods.load_enabled([])
 check(Biomes.for_stage(0).id=="desert" and Packs.catalog("winter_cache").is_empty(),"Reset restores the bundled catalog")
 print("CONTENT MOD TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)
