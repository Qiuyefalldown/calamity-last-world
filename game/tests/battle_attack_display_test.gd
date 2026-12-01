extends SceneTree

const Run = preload("res://scripts/run.gd")
const Slot = preload("res://scripts/screens/battle_slot.gd")
const Playback = preload("res://scripts/combat_playback.gd")

var checks := 0
var failures := 0
var app: Control

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func setup_battle(seed_value: int) -> Dictionary:
	app.run.new_run(seed_value)
	app.run.start_battle(false, 4)
	var battle: Dictionary = app.run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	app.page = "game"
	app.mode = "play"
	app.render()
	return battle

func attack_label(card: Dictionary, enemy: bool = false, context: Dictionary = {}) -> Label:
	var slot := Slot.create(app, card, 0, enemy, context)
	app.fx.add_child(slot)
	return slot.find_child("AttackValue", true, false) as Label

func close_slot(label: Label) -> void:
	if is_instance_valid(label):
		label.get_parent().get_parent().get_parent().queue_free()

func color_is(label: Label, expected: Color) -> bool:
	return label != null and label.get_theme_color("font_color").is_equal_approx(expected)

func exercise() -> void:
	root.size = Vector2i(720, 1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = "user://battle_attack_display_fixture.json"
	root.add_child(app)
	await process_frame

	var battle := setup_battle(86131)
	var zombie: Dictionary = app.run.unit("zombie")
	battle.board[0] = zombie
	battle.enemy[0] = app.run.unit("flinx", false)
	app.run.apply_entry("enemy", 0)
	var frozen_atk := int(zombie.atk)
	var frozen_hp := int(zombie.hp)
	app.profile.data.settings.reduced_motion = true
	var frozen_label := attack_label(zombie)
	check(frozen_label != null and frozen_label.text == "1攻" and color_is(frozen_label, Color("e99a8c")), "Flinx entry shows the Zombie's reduced current attack in red")
	check(int(zombie.atk) == frozen_atk and int(zombie.hp) == frozen_hp, "Attack display does not modify the resolved unit")
	var frozen_health := frozen_label.get_parent().get_node("HealthValue") as Label
	check(frozen_health != null and frozen_health.text == "%d血" % frozen_hp and color_is(frozen_health, Color("e6dfce")), "Only the attack value changes color; health stays neutral")
	close_slot(frozen_label)

	battle = setup_battle(86132)
	var left_slime: Dictionary = app.run.unit("slime")
	var crystal: Dictionary = app.run.unit("crystal")
	battle.board[0] = left_slime
	battle.board[1] = crystal
	app.run.apply_entry("board", 1)
	var buffed_label := attack_label(left_slime)
	check(buffed_label != null and buffed_label.text == "2攻" and color_is(buffed_label, Color("91dca0")), "Crystal entry bonus displays in green over the Slime's entry attack")
	check(int(left_slime.atk) == 2 and int(left_slime.hp) == int(left_slime.max_hp), "Crystal's resolved attack bonus and health remain intact")
	close_slot(buffed_label)

	battle = setup_battle(86133)
	left_slime = app.run.unit("slime")
	crystal = app.run.unit("crystal")
	battle.board[0] = left_slime
	battle.board[1] = crystal
	app.run.apply_entry("board", 1)
	battle.enemy[0] = app.run.unit("flinx", false)
	app.run.apply_entry("enemy", 0)
	var neutral_label := attack_label(left_slime)
	check(int(left_slime.atk) == int(left_slime.base_atk) and neutral_label != null and color_is(neutral_label, Color("d7b97d")), "Crystal and Flinx effects cancel to the neutral gold attack color")
	close_slot(neutral_label)

	battle = setup_battle(86134)
	var aura_target: Dictionary = app.run.unit("slime")
	var aura_source: Dictionary = app.run.unit("crimulan_blight_slime")
	battle.board[0] = aura_target
	battle.board[1] = aura_source
	app.render()
	await process_frame
	var playback := Playback.new()
	app.fx.add_child(playback)
	playback.configure(app, app.ally_slots, app.enemy_slots)
	var snapshot_board: Array = [aura_target.duplicate(true), aura_source.duplicate(true), null, null]
	var snapshot_enemy: Array = [null, null, null, null]
	playback._refresh_slots({"board_after": snapshot_board, "enemy_after": snapshot_enemy}, false)
	var playback_label := playback.slots.board[0].find_child("AttackValue", true, false) as Label
	check(playback_label != null and playback_label.text == "2攻" and color_is(playback_label, Color("91dca0")), "Playback slot refresh uses the event snapshot's slime aura")
	check(int(aura_target.atk) == int(aura_target.base_atk), "Snapshot aura rendering does not alter the final model card")
	playback.cancel()
	await process_frame

	battle = setup_battle(86135)
	var damage_step := {"owner":"board", "kind":"damage", "before":20, "after":18, "amount":2, "source_side":"enemy", "source_lane":0}
	var feedback := Playback.new()
	app.fx.add_child(feedback)
	feedback.configure(app, app.ally_slots, app.enemy_slots)
	var owner_hits: Array[int] = []
	feedback.owner_hit.connect(func(amount: int) -> void: owner_hits.append(amount))
	await feedback._play_vital_steps({}, [damage_step], true)
	check(owner_hits == [2], "Vitals-only damage to the player emits one owner hit for its recorded amount")
	await feedback._play_vital_steps({}, [damage_step])
	check(owner_hits == [2], "Attack playback vital steps do not duplicate the attack's hit feedback")
	feedback.cancel()
	await process_frame

	battle = setup_battle(86136)
	var calamitas: Dictionary = app.run.unit("calamitas")
	calamitas.statuses = {
		"sulfur_burn": {"next_tick": 2},
		"weak_hex": {"next_tick": 2}
	}
	var trait_slot := Slot.create(app, calamitas, 0, false)
	app.fx.add_child(trait_slot)
	await process_frame
	var trait_value := trait_slot.find_child("TraitValue", true, false) as Label
	var status_badges := trait_slot.find_child("StatusBadges", true, false) as HBoxContainer
	var portrait_shell := trait_slot.find_child("PortraitShell", true, false) as Control
	check(trait_value != null and trait_value.is_visible_in_tree() and trait_value.get_global_rect().size.y > 14 and trait_value.text.contains("孱弱巫咒") and trait_value.text.contains("血脉相连"), "Battle slot visibly displays every trait on a multi-trait unit")
	check(status_badges != null and status_badges.get_child_count() == 2 and portrait_shell != null, "Both unit statuses appear as portrait overlays")
	check(trait_slot.custom_minimum_size.y == 155 and portrait_shell.custom_minimum_size.y == 40, "Status badges stay inside the existing portrait area")
	trait_slot.queue_free()
	battle.owner_statuses = {"board":{"sulfur_burn":{"next_tick":2}}, "enemy":{"weak_hex":{"next_tick":2}}}
	app.page = "game"
	app.render()
	await process_frame
	var owner_status_warning: Label
	for candidate in app.find_children("*", "Label", true, false):
		if candidate.text.contains("玩家：硫火"):
			owner_status_warning = candidate
			break
	check(owner_status_warning != null and owner_status_warning.custom_minimum_size.y == 32, "Owner statuses share the fixed-height warning line")

	print("BATTLE ATTACK DISPLAY: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
