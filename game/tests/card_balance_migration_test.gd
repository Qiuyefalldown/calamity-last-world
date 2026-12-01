extends SceneTree

const Migration = preload("res://scripts/card_balance_migration.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Run = preload("res://scripts/run.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const SAVE_PATH := "user://card_balance_migration_fixture.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_atomic_and_idempotent()
	_battle_and_nested_units()
	_changed_inheritance_bases()
	_profile_history()
	_profile_versioned_history()
	_run_load_save_fixture()
	print("CARD BALANCE MIGRATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _atomic_and_idempotent() -> void:
	var invalid := {"upgrades":{"slime":{"attack":10000,"health":0},"blue_slime":{"attack":0,"health":1}}}
	var before: Dictionary = invalid.duplicate(true)
	check(not Migration.migrate(invalid) and invalid == before, "超上界升级合并失败且不部分改写")
	var valid := {"deck":["slime","blue_slime"],"upgrades":{"slime":{"attack":2,"health":1},"blue_slime":{"attack":3,"health":4}}}
	check(Migration.migrate(valid), "旧牌组和升级可迁移")
	check(valid.deck == ["blue_slime","blue_slime"] and valid.upgrades == {"blue_slime":{"attack":5,"health":5}}, "混合牌组和升级键正确合并")
	var once := valid.duplicate(true)
	check(Migration.migrate(valid) and valid == once, "balance_version 迁移幂等")
	var decoded: Variant = JSON.parse_string(JSON.stringify(valid))
	check(decoded is Dictionary and Migration.migrate(decoded) and int(decoded.balance_version) == 1 and int(decoded.upgrades.blue_slime.attack) == 5 and int(decoded.upgrades.blue_slime.health) == 5, "JSON 往返保持规范迁移数值")

func _battle_and_nested_units() -> void:
	var unit: Dictionary = Catalog.card("blue_slime").duplicate(true)
	unit.merge({"id":"slime","atk":7,"hp":1,"max_hp":5,"base_atk":4,"unit_uid":17,"statuses":{},"boss":false,"collapse_turn":2}, true)
	var nested: Dictionary = Catalog.card("blue_slime").duplicate(true)
	nested.merge({"id":"slime","atk":6,"hp":2,"max_hp":6,"base_atk":3,"unit_uid":18,"statuses":{},"boss":false}, true)
	var witch := {"id":"calamitas","unit_uid":21,"bloodline_triggered":true}
	var brother := {"id":"token_cataclysm","unit_uid":22}
	var run := {"inheritance":{"id":"slime","attack":3,"health":6,"deck_index":3},"battle":{"turn":4,"board":[unit,null],"enemy":[witch,brother],"enemy_queue":[null,null],"hand":["slime"],"hand_inherited":[true],"draw":["blue_slime"],"discard":[],"exiled":[],"enemy_draw":["slime"],"fusion_stacks":[[{"id":"slime","source":"board","unit":nested}],[]]}}
	check(Migration.migrate(run), "场上单位和融合嵌套副本迁移")
	var migrated: Dictionary = run.battle.board[0]
	var overlaid: Dictionary = run.battle.fusion_stacks[0][0].unit
	check(migrated.id == "blue_slime" and migrated.atk == 7 and migrated.hp == 1 and migrated.max_hp == 5 and migrated.unit_uid == 17, "保留受伤单位战斗属性与身份")
	check(migrated.collapse_turn == 5 and overlaid.id == "blue_slime" and overlaid.atk == 6 and overlaid.unit_uid == 18, "崩溃时点与融合嵌套实例保留")
	check(run.battle.hand == ["blue_slime"] and run.battle.enemy_draw == ["blue_slime"] and run.battle.fusion_stacks[0][0].id == "blue_slime", "手牌和敌方牌库卡 ID 迁移")
	check(run.inheritance.id == "blue_slime" and run.inheritance.health == 4 and run.inheritance.deck_index == 3 and run.battle.hand_inherited == [true], "继承实例索引与手牌标记保留并重设基础生命")
	check(run.battle.enemy[1].bloodline_source_uid == 21, "旧存档已触发女巫的同侧兄弟token补关联")

func _profile_history() -> void:
	var record := {"most_played_card":"slime","most_upgraded_card":"blue_slime","defeated_bosses":[],"card_counts":{"played":{"slime":2,"blue_slime":3},"upgraded":{},"acquired":{},"discarded":{}},"inheritance":[{"id":"slime","attack":2,"health":6,"upgrade_attack":1,"upgrade_health":1,"form":"","effect":"","spell":false}]}
	check(Migration.migrate_record(record), "Profile 远征历史迁移")
	check(record.most_played_card == "blue_slime" and record.card_counts.played.blue_slime == 5 and not record.card_counts.played.has("slime"), "历史统计合并")
	check(record.inheritance[0].id == "blue_slime" and record.inheritance[0].health == 4 and record.inheritance[0].attack == 2 and record.inheritance[0].upgrade_health == 1 and record.inheritance[0].upgrade_attack == 1, "历史继承属性按存储升级级数重算")

func _changed_inheritance_bases() -> void:
	var run := {"inheritance":{"id":"turtle","attack":1,"health":7,"deck_index":5},"balance_version":null}
	run.erase("balance_version")
	check(Migration.migrate(run) and run.inheritance.id == "turtle" and run.inheritance.attack == 2 and run.inheritance.health == 3 and run.inheritance.deck_index == 5, "陆龟继承换基数后不凭空增加生命")
	var witch := {"inheritance":{"id":"calamitas","attack":7,"health":15,"deck_index":2}}
	check(Migration.migrate(witch) and witch.inheritance.attack == 8 and witch.inheritance.health == 21, "女巫继承强化差额在新基数上保留")

func _profile_versioned_history() -> void:
	const Profile = preload("res://scripts/profile.gd")
	const Path := "user://profile_balance_migration_fixture.json"
	var history_option := {"id":"calamitas","attack":6,"health":13,"upgrade_attack":1,"upgrade_health":2,"form":"","effect":"","spell":false}
	var malformed_shell := {"version":1,"runs":[],"owned":[],"seen":[],"bosses":[],"endings":[],"settings":{},"music":{}}
	# A profile with no balance marker is legacy; its history option is migrated once.
	var run := Run.new()
	run.new_run(20261102)
	run.state.deck = ["calamitas"]
	var record := Run.Records.make_record(run.state, "victory")
	record.inheritance = [history_option]
	malformed_shell.runs = [record]
	var file := FileAccess.open(Path, FileAccess.WRITE)
	file.store_string(JSON.stringify(malformed_shell))
	file.close()
	var profile := Profile.new()
	profile.path = Path
	profile.load_profile()
	var migrated_option: Dictionary = profile.data.runs[0].inheritance[0]
	check(profile.data.balance_version == 1 and migrated_option.attack == 7 and migrated_option.health == 19, "Profile舊女巫繼承項按既有升級重算一次")
	check(profile.save(), "版本化Profile測試資料可保存")
	var reread := Profile.new()
	reread.path = Path
	reread.load_profile()
	check(reread.data.runs[0].inheritance[0].attack == 7 and reread.data.runs[0].inheritance[0].health == 19, "帶版本Profile再次讀取不重複遷移")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Path))

func _run_load_save_fixture() -> void:
	var source := Run.new()
	check(source.new_run(20261101) and source.start_battle(), "构造隔离Run加载夹具")
	var old_unit: Dictionary = source.unit("blue_slime")
	old_unit.id = "slime"
	old_unit.hp = 1
	old_unit.max_hp = 4
	old_unit.atk = 3
	source.state.battle.board[0] = old_unit
	source.state.battle.hand[0] = "slime"
	source.state.erase("balance_version")
	source.state.seed = str(source.rng.seed)
	source.state.rng = str(source.rng.state)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	check(file != null, "仅写入专属user测试夹具")
	if file == null: return
	file.store_string(JSON.stringify(source.state))
	file.close()
	var loaded := Run.new()
	var probe: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	var migrated := SaveValidation.migrate_legacy_definitions(probe)
	check(loaded.load_from(SAVE_PATH), "Run.load_from完成缺失版本旧档迁移")
	if loaded.state.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		return
	check(loaded.state.balance_version == 1 and loaded.state.battle.board[0].id == "blue_slime" and loaded.state.battle.board[0].hp == 1 and loaded.state.battle.board[0].max_hp == 4 and loaded.state.battle.board[0].atk == 3, "整体读档保留受伤单位动态值并规范balance_version")
	check(loaded.save_to(SAVE_PATH) and loaded.state.balance_version == 1, "迁移后同一隔离fixture可保存")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
