extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const Difficulty = preload("res://scripts/difficulty_rules.gd")
const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const Run = preload("res://scripts/run.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const Afflictions = preload("res://scripts/combat_afflictions.gd")
const SAVE_PATH := "user://difficulty_rules_fixture.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_new_difficulty_values()
	_boss_deck_and_entity_health()
	_boss_body_damage_is_linked()
	_legacy_migration_and_atomic_rejection()
	_save_roundtrips_and_terminal_states()
	_boss_combat_edges()
	_blocked_forecast_preserves_entity()
	_legacy_battle_and_death_roundtrips()
	_malformed_entity_metadata()
	for suffix in ["", ".tmp"]:
		var path := ProjectSettings.globalize_path(SAVE_PATH + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("DIFFICULTY RULES TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _new_difficulty_values() -> void:
	var run := Run.new()
	check(run.new_run(41001), "新远征可创建")
	check(run.state.hp == 20 and run.state.max_hp == 20 and run.state.difficulty_version == 1, "新远征生命和难度版本使用新规则")
	check(run.start_battle(false) and run.state.battle.enemy_hp == 25 and run.state.battle.enemy_max_hp == 25, "普通战斗各区域敌方生命固定为25")
	check(not run.state.battle.has("hazard"), "新战斗不创建旧hazard字段")
	for stage in range(Catalog.BOSSES.size()):
		var region := Run.new()
		region.new_run(41010 + stage)
		region.state.stage = stage
		check(region.start_battle() and region.state.battle.enemy_max_hp == 25, "各地区普通战均为25生命 " + str(stage))

func _boss_deck_and_entity_health() -> void:
	for index in range(Catalog.BOSSES.size()):
		var run := Run.new()
		run.new_run(42000 + index)
		run.state.stage = index
		run.ensure_campaign_data()
		check(run.start_battle(true), "第%d个Boss战可启动" % (index + 1))
		var boss_id := str(Catalog.BOSSES[index].id)
		var expected := int(Catalog.card(boss_id).hp) * 2
		check(run.state.battle.enemy_hp == expected and run.state.battle.enemy_max_hp == expected, "%s本体生命取基础卡牌生命的两倍" % boss_id)
		check(run.state.battle.enemy_draw.count(boss_id) + _boss_entity_count(run.state.battle) == 1, "%s只加入一张敌方牌堆或预告实体" % boss_id)
		check(run.state.battle.boss_health_mode == 1 and run.state.battle.boss_entity_uid >= 0, "%s使用验证过的实体生命模式" % boss_id)
		for _attempt in range(12):
			if int(run.state.battle.boss_entity_uid) > 0: break
			run.state.battle.enemy[0] = null
			run.spawn_enemy()
		check(run.state.battle.boss_entity_uid > 0, "%s可从初始牌堆正常预告/入场" % boss_id)
		var rng_before: int = run.rng.state
		var deck_before: Array = run.state.battle.enemy_draw.duplicate(true)
		check(not EnemyReinforcements.insert_cards(run.state.battle, [boss_id], run.rng), "%s不能由牌堆补充重复Boss" % boss_id)
		check(run.rng.state == rng_before and run.state.battle.enemy_draw == deck_before, "%s拒绝复制时不改牌堆或随机状态" % boss_id)
		var free_lane := -1
		for lane in range(run.battle_lane_count()):
			if run.state.battle.enemy[lane] == null or not bool(run.state.battle.enemy[lane].get("boss_entity", false)):
				free_lane = lane
				break
		if free_lane >= 0: run.state.battle.enemy[free_lane] = null
		run.state.battle.enemy_draw.clear()
		run.spawn_enemy()
		check(run.state.battle.enemy_draw.count(boss_id) == 0 and _boss_entity_count(run.state.battle) == 1, "%s牌堆耗尽重建普通卡时不会生成Boss副本" % boss_id)

func _boss_body_damage_is_linked() -> void:
	var run := _start_with_boss_entity("calamitas")
	if run == null: return
	var battle: Dictionary = run.state.battle
	var entity_lane := _boss_entity_lane(battle)
	check(entity_lane >= 0, "Boss实体最终进入敌方场上或预告队列")
	var before := int(battle.enemy_hp)
	run.damage_enemy(7)
	check(battle.enemy_hp == before, "Boss战禁止直接伤害敌方本体")
	check(run.damage_owner_direct("enemy", 7) == 0 and battle.enemy_hp == before, "敌方本体直接伤害入口受统一保护")
	if entity_lane < 0: return
	var boss: Dictionary = battle.enemy[entity_lane]
	check(boss.has("boss_entity") and boss.boss_entity and boss.unit_uid == battle.boss_entity_uid, "唯一Boss卡以uid关联至敌方实例")
	var damage := run.damage_unit("enemy", entity_lane, 5)
	check(damage == 5 and boss.hp == before - 5 and battle.enemy_hp == boss.hp, "Boss卡实际失血与敌方血条同步")
	var healed := run.heal_unit("enemy", entity_lane, 2)
	check(healed == 2 and battle.enemy_hp == boss.hp and battle.enemy_hp == before - 3, "Boss卡治疗与敌方血条同步")

func _legacy_migration_and_atomic_rejection() -> void:
	var data := {"phase":"camp", "hp":36, "max_hp":42}
	check(Difficulty.migrate_save(data) and data.hp == 26 and data.max_hp == 26 and data.difficulty_version == 1, "活动旧档迁移生命并保留+6上限")
	var migrated := data.duplicate(true)
	check(Difficulty.migrate_save(data) and data == migrated, "难度迁移幂等")
	var low := {"phase":"camp", "hp":1, "max_hp":12}
	check(Difficulty.migrate_save(low) and low.hp == 1 and low.max_hp == 1, "旧档低生命上限按减16并至少保留1")
	var ended := {"phase":"ending", "hp":17, "max_hp":42}
	check(Difficulty.migrate_save(ended) and ended.hp == 17 and ended.max_hp == 42, "结束档保留历史生命和上限")
	for invalid in [
		{"phase":"camp", "hp":36, "max_hp":42, "difficulty_version":2},
		{"phase":"camp", "hp":36.5, "max_hp":42},
		{"phase":"camp", "hp":43, "max_hp":42},
		{"phase":"camp", "hp":{"nested":1}, "max_hp":42},
	]:
		var before: Dictionary = invalid.duplicate(true)
		check(not Difficulty.migrate_save(invalid) and invalid == before, "非法生命或难度版本拒绝且不部分改写")

func _save_roundtrips_and_terminal_states() -> void:
	var run := _start_with_boss_entity("desert")
	if run == null: return
	var lane := _boss_entity_lane(run.state.battle)
	if lane < 0: return
	run.damage_unit("enemy", lane, 2)
	check(run.save_to(SAVE_PATH), "Boss实体在场受伤时可保存")
	var loaded := Run.new()
	check(loaded.load_from(SAVE_PATH), "Boss实体在场快照可读回")
	if loaded.state.has("battle"):
		var loaded_lane := _boss_entity_lane(loaded.state.battle)
		check(loaded_lane >= 0 and loaded.state.battle.enemy_hp == loaded.state.battle.enemy[loaded_lane].hp, "读档保留同一Boss实体和同步生命")
	var active := run.state.duplicate(true)
	active.erase("difficulty_version")
	active.hp = 36
	active.max_hp = 42
	active.seed = str(run.rng.seed)
	active.rng = str(run.rng.state)
	var old_battle: Dictionary = active.battle.duplicate(true)
	_write_json(SAVE_PATH, active)
	var migrated := Run.new()
	check(migrated.load_from(SAVE_PATH), "真实旧活动档迁移后可读")
	check(migrated.state.hp == 26 and migrated.state.max_hp == 26 and migrated.state.difficulty_version == 1, "磁盘迁移保留加成并更新难度版本")
	for key in ["enemy", "enemy_queue", "enemy_draw", "turn", "boss_health_mode", "boss_entity_uid", "enemy_hp", "enemy_max_hp"]:
		check(migrated.state.battle.get(key) == old_battle.get(key), "旧活动快照的%s原样保留" % key)
	var bad := active.duplicate(true)
	bad.difficulty_version = 99
	var bad_before := bad.duplicate(true)
	_write_json(SAVE_PATH, bad)
	var blocked := Run.new()
	check(not blocked.load_from(SAVE_PATH), "真实磁盘未知难度版本被拒绝")
	check(blocked.state.is_empty(), "拒绝加载不部分写入Run状态")
	check(bad == bad_before, "非法版本输入保留原字典")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func _start_with_boss_entity(boss_id: String) -> Run:
	var stage := 0
	for i in range(Catalog.BOSSES.size()):
		if str(Catalog.BOSSES[i].id) == boss_id: stage = i
	for seed in range(1, 200):
		var run := Run.new()
		run.new_run(seed * 101 + stage)
		run.state.stage = stage
		run.ensure_campaign_data()
		if not run.start_battle(true): continue
		if _boss_entity_count(run.state.battle) == 1:
			var queue_lane := -1
			for lane in range(run.battle_lane_count()):
				var pending: Variant = run.state.battle.enemy_queue[lane]
				if pending is Dictionary and bool(pending.get("boss_entity", false)): queue_lane = lane
			if queue_lane >= 0:
				run.state.battle.enemy[queue_lane] = null
				run.end_turn()
			if _boss_entity_lane(run.state.battle) >= 0: return run
	check(false, "无法从正常Boss开局和预告流程建立实体夹具 " + boss_id)
	return null

func _boss_combat_edges() -> void:
	var queen := _start_with_boss_entity("calamitas")
	if queen == null: return
	var lane := _boss_entity_lane(queen.state.battle)
	var boss: Dictionary = queen.state.battle.enemy[lane]
	check(boss.hp == 30 and queen.state.battle.enemy_hp == 30, "女巫卡和本体共用30生命")
	queen.damage_unit_direct("enemy", lane, 15)
	check(boss.hp == 15 and boss.get("bloodline_triggered", false), "翻倍生命的女巫在15血召唤兄弟")
	check(queen.damage_unit("enemy", lane, 4) == 0 and queen.damage_unit_direct("enemy", lane, 2) == 0
		and boss.hp == 15 and queen.state.battle.enemy_hp == 15, "兄弟保护同时阻止单位伤害和血条损失")
	for brother_lane in range(queen.battle_lane_count()):
		var brother: Variant = queen.state.battle.enemy[brother_lane]
		if brother is Dictionary and brother.get("bloodline_source_uid", 0) == boss.unit_uid:
			queen.damage_unit_direct("enemy", brother_lane, int(brother.hp))
	check(queen.damage_unit_direct("enemy", lane, 2) == 2 and queen.state.battle.enemy_hp == 13,
		"兄弟全部离场后，实际持续失血同步血条")
	check(queen.heal_owner("enemy", 3) == 3 and boss.hp == 16 and queen.state.battle.enemy_hp == 16,
		"敌方本体治疗委托给真实Boss卡，避免两套生命分叉")
	check(queen.unit("calamitas").max_hp == 15 and Catalog.card("calamitas").hp == 15,
		"玩家Boss卡及静态图鉴保持基础生命")

	var slime := _start_with_boss_entity("slimegod")
	if slime == null: return
	lane = _boss_entity_lane(slime.state.battle)
	var full_hp := int(slime.state.battle.enemy_hp)
	check(slime.damage_unit("enemy", lane, 1) == 0 and slime.state.battle.enemy_hp == full_hp,
		"护甲归零伤害不会削减共享血条")
	slime.damage_unit_direct("enemy", lane, 3)
	Afflictions.apply_unit(slime, "enemy", lane, "sulfur_burn")
	slime.state.battle.turn += 1
	Afflictions.start_turn(slime, "enemy")
	check(slime.state.battle.enemy_hp == full_hp - 4 and slime.state.battle.enemy[lane].hp == full_hp - 4,
		"Boss卡的实际持续失血绕过护甲后仍同步血条")

	var attacks := _start_with_boss_entity("desert")
	if attacks == null: return
	lane = _boss_entity_lane(attacks.state.battle)
	_keep_only_boss(attacks)
	attacks.state.battle.board[lane] = attacks.unit("eye")
	attacks.state.battle.board[(lane + 1) % attacks.battle_lane_count()] = attacks.unit("wall")
	full_hp = int(attacks.state.battle.enemy_hp)
	attacks.end_turn()
	check(attacks.state.battle.enemy_hp == full_hp, "飞行绕过、空列攻击及压迫均不能直接打Boss本体")

	var trace := _start_with_boss_entity("desert")
	if trace == null: return
	lane = _boss_entity_lane(trace.state.battle)
	_keep_only_boss(trace)
	trace.state.battle.board[lane] = trace.unit("zombie")
	trace.end_turn()
	var attack_event: Dictionary = {}
	for event in trace.attack_sequence():
		if event.get("kind", "") == "attack" and event.get("source_side", "") == "board":
			attack_event = event
			break
	check(not attack_event.is_empty() and attack_event.damage_dealt == 2,
		"单位和血条同步掉2血时，动画记录只计一次伤害")
	var rage := _start_with_boss_entity("desert")
	if rage == null: return
	lane = _boss_entity_lane(rage.state.battle)
	_keep_only_boss(rage)
	full_hp = int(rage.state.battle.enemy_hp)
	rage.state.battle.rage = 6
	check(rage.activate_meter("rage") and rage.state.battle.enemy_hp == full_hp - 2,
		"怒气的扫场可伤Boss卡，4点直接本体伤害被阻止")
	rage.damage_unit_direct("enemy", lane, int(rage.state.battle.enemy[lane].hp))
	var paladin_lane := (lane + 1) % rage.battle_lane_count()
	rage.state.battle.enemy[paladin_lane] = rage.unit("token_ebonian_paladin", false)
	rage.kill_unit("enemy", paladin_lane)
	check(rage.state.battle.enemy_hp == 0 and rage.heal_owner("enemy", 3) == 0,
		"Boss死亡后圣卫掉落治疗不会复活已归零的共享生命")
	check(rage.check_result() and rage.state.phase == "boss_reward" and rage.save_to(SAVE_PATH),
		"真实Boss实体死亡后可正常奖励和保存")

func _legacy_battle_and_death_roundtrips() -> void:
	var undrawn := _start_with_undrawn_boss()
	if undrawn == null: return
	var raw := _saved_json(undrawn)
	var old: Dictionary = raw.duplicate(true)
	old.erase("difficulty_version")
	old.hp = 36
	old.max_hp = 42
	old.battle.erase("boss_health_mode")
	old.battle.erase("boss_entity_uid")
	old.battle.enemy_draw.erase(str(old.battle.boss_id))
	old.battle.enemy_hp = 20
	old.battle.enemy_max_hp = 20
	old.battle.hazard = 1
	var snapshot: Dictionary = old.battle.duplicate(true)
	_write_json(SAVE_PATH, old)
	var loaded := Run.new()
	check(loaded.load_from(SAVE_PATH) and loaded.state.hp == 26 and loaded.state.max_hp == 26,
		"真实旧Boss快照通过玩家基础生命迁移")
	if loaded.state.is_empty(): return
	for key in snapshot:
		var loaded_value: Variant = JSON.parse_string(JSON.stringify(loaded.state.battle.get(key)))
		var saved_value: Variant = JSON.parse_string(JSON.stringify(snapshot[key]))
		check(loaded_value == saved_value, "旧战场保留快照字段 " + str(key))
	loaded.damage_enemy(3)
	check(loaded.state.battle.enemy_hp == 17, "无实体的旧Boss战可沿当前快照正常结束")
	loaded.state.battle.enemy_hp = 0
	check(loaded.check_result() and loaded.claim_boss(false) and loaded.start_battle(false)
		and loaded.state.battle.enemy_hp == 25 and loaded.state.max_hp == 26,
		"旧战斗结束后的下一场采用新敌方规则并保留生命加成")
	undrawn.state.hp = 0
	undrawn.check_result()
	check(undrawn.state.battle.boss_entity_uid == 0 and undrawn.save_to(SAVE_PATH),
		"Boss尚未抽到时玩家死亡，保留牌堆中的Boss并可保存")
	var dead := Run.new()
	check(dead.load_from(SAVE_PATH) and dead.state.phase == "ending", "Boss未出场的死亡存档可读回")
	var queen := _start_finale()
	if queen == null: return
	var lane := _boss_entity_lane(queen.state.battle)
	queen.damage_unit_direct("enemy", lane, 20)
	queen.end_turn()
	check(queen.state.battle.can_spare and queen.spare_final(), "10血阈值仍可触发原停战结局")
	check(queen.state.phase == "ending" and queen.state.battle.enemy_hp == 10
		and queen.state.battle.enemy[lane].hp == 10 and queen.save_to(SAVE_PATH),
		"停战保留Boss的实际生命，结局快照可保存")
	var spared := Run.new()
	check(spared.load_from(SAVE_PATH) and spared.state.get("spared", false), "真实停战结局可正常读回")

func _malformed_entity_metadata() -> void:
	var ordinary := Run.new()
	ordinary.new_run(45001)
	ordinary.start_battle()
	var raw := _saved_json(ordinary)
	for without_mode in [false, true]:
		for invalid in [null, {}, [], "0", false, 0.5, -1, 2147483648]:
			var bad: Dictionary = raw.duplicate(true)
			if without_mode: bad.battle.erase("boss_health_mode")
			bad.battle.boss_entity_uid = invalid
			check(not SaveValidation.valid_state(bad), "普通或旧模式拒绝非法Boss实例UID " + str(invalid))
	var boss := _start_with_undrawn_boss()
	if boss == null: return
	raw = _saved_json(boss)
	for invalid in [null, {}, [], "1", true, 0.5, 2]:
		var bad: Dictionary = raw.duplicate(true)
		bad.battle.boss_health_mode = invalid
		check(not SaveValidation.valid_state(bad), "拒绝非法Boss生命模式 " + str(invalid))
	var missing: Dictionary = raw.duplicate(true)
	missing.battle.enemy_draw.erase(str(missing.battle.boss_id))
	check(not SaveValidation.valid_state(missing), "未出场Boss不能从保存的牌堆消失")
	var duplicate: Dictionary = raw.duplicate(true)
	duplicate.battle.enemy_draw.append(str(duplicate.battle.boss_id))
	check(not SaveValidation.valid_state(duplicate), "保存牌堆拒绝第二张当前Boss")
	var guarded := Run.new()
	guarded.new_run(45002)
	guarded.state.ore = 77
	var before: Dictionary = guarded.state.duplicate(true)
	_write_json(SAVE_PATH, duplicate)
	check(not guarded.load_from(SAVE_PATH) and guarded.state == before, "损坏的实体存档原子拒绝且保留已运行远征")

func _start_with_undrawn_boss() -> Run:
	for seed in range(1, 200):
		var run := Run.new()
		run.new_run(46000 + seed)
		run.start_battle(true)
		if int(run.state.battle.boss_entity_uid) == 0: return run
	check(false, "无法建立Boss尚在初始牌堆的正常开局")
	return null

func _keep_only_boss(run: Run) -> void:
	var lane := _boss_entity_lane(run.state.battle)
	for index in range(run.battle_lane_count()):
		if index != lane: run.state.battle.enemy[index] = null
	run.state.battle.enemy_queue.fill(null)
	run.state.battle.board.fill(null)

func _saved_json(run: Run) -> Dictionary:
	if not run.save_to(SAVE_PATH):
		check(false, "测试夹具无法通过正常保存入口")
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))

func _blocked_forecast_preserves_entity() -> void:
	var run := _start_with_boss_entity("desert")
	if run == null: return
	var battle: Dictionary = run.state.battle
	var lane := _boss_entity_lane(battle)
	var boss: Dictionary = battle.enemy[lane]
	_keep_only_boss(run)
	battle.enemy_queue[lane] = boss
	battle.enemy[lane] = run.unit("zombie", false)
	battle.enemy[lane].hp = 1
	check(run.heal_owner("enemy", 3) == 0 and battle.enemy[lane].hp == 1,
		"Boss在预告队列时，本体治疗不会误治同列前排小怪")
	var uid := int(boss.unit_uid)
	run.end_turn()
	check(battle.enemy_queue[lane].unit_uid == uid and battle.enemy[lane].id == "zombie",
		"同列被占据时Boss预告原位待命且保留身份")
	check(run.save_to(SAVE_PATH), "阻塞的Boss预告可保存")
	var loaded := Run.new()
	check(loaded.load_from(SAVE_PATH) and loaded.state.battle.enemy_queue[lane].unit_uid == uid,
		"读档保留待命Boss的身份和预告列")
	run.damage_unit_direct("enemy", lane, 1)
	run.end_turn()
	check(battle.enemy[lane].unit_uid == uid and battle.enemy[lane].hp == battle.enemy_hp,
		"前排空出后Boss正常入场并保持共享生命")

func _start_finale() -> Run:
	var run := Run.new()
	run.new_run(47001)
	# This fixture exercises campaign persistence, independently of survival balance.
	run.state.max_hp = 1000
	run.state.hp = 1000
	for stage in range(Catalog.BOSSES.size()):
		if not run.start_battle(true):
			check(false, "最终战夹具无法启动区域 " + str(stage))
			return null
		var lane := -1
		for _turn in range(30):
			lane = _boss_entity_lane(run.state.battle)
			if lane >= 0: break
			for index in range(run.battle_lane_count()):
				var ordinary: Variant = run.state.battle.enemy[index]
				if ordinary is Dictionary: run.damage_unit_direct("enemy", index, int(ordinary.hp))
			run.end_turn()
		if lane < 0:
			check(false, "正常战斗流程未抽到区域Boss " + str(stage))
			return null
		if stage == Catalog.BOSSES.size() - 1: return run
		run.damage_unit_direct("enemy", lane, int(run.state.battle.enemy[lane].hp))
		if not run.check_result() or not run.claim_boss(false):
			check(false, "最终战夹具无法领取已击败Boss奖励 " + str(stage))
			return null
	check(false, "最终战夹具未到达至尊灾厄")
	return null

func _boss_entity_count(battle: Dictionary) -> int:
	var count := 0
	for side in ["enemy", "enemy_queue"]:
		for unit in battle.get(side, []):
			if unit is Dictionary and bool(unit.get("boss_entity", false)): count += 1
	return count

func _boss_entity_lane(battle: Dictionary) -> int:
	for lane in range(battle.get("enemy", []).size()):
		var unit: Variant = battle.enemy[lane]
		if unit is Dictionary and bool(unit.get("boss_entity", false)): return lane
	return -1

func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(data))
	file.close()
