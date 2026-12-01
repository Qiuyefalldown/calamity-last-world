extends SceneTree

const AppScene = preload("res://main.tscn")
const FusionPopup = preload("res://scripts/screens/fusion_popup.gd")
const QA_SAVE := "user://fusion_popup_ui_test.json"
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_qa_files()
	app = AppScene.instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await process_frame
	app.run.new_run(20261029)
	assert(app.run.start_battle())
	app.run.state.battle.hand = ["token_gel", "token_gel"]
	app.run.state.battle.hand_inherited = [false, false]
	app.page = "game"
	app.render()
	FusionPopup.show_popup(app)
	await process_frame
	var popup := app.get_node_or_null("FusionPopup") as PopupPanel
	if not _expect(popup != null, "融合弹窗应出现"):
		return
	if not _expect(popup.find_child("RecipeCounter", true, false).text == "融合配方 · 1 / 7", "首屏配方页码错误"):
		return
	if not _expect(popup.find_child("RecipeTitle", true, false).text == "小史莱姆", "首个融合产物标题错误"):
		return
	if not _expect((popup.find_child("PreviousRecipe", true, false) as Button).disabled, "第一页上一页按钮应禁用"):
		return
	if not _expect(popup.find_child("FuseRecipe", true, false) == null, "配方页不得提供点击直接融合按钮"):
		return
	if not _expect(app.run.state.battle.hand == ["token_gel", "token_gel"], "查看配方不得消耗手牌材料"):
		return
	(popup.find_child("NextRecipe", true, false) as Button).pressed.emit()
	await process_frame
	if not _expect(popup.find_child("RecipeCounter", true, false).text == "融合配方 · 2 / 7", "下一页未切换配方"):
		return
	(popup.find_child("PreviousRecipe", true, false) as Button).pressed.emit()
	await process_frame
	if not _expect(popup.find_child("CloseFusion", true, false) != null, "配方页仍可关闭"):
		return
	(popup.find_child("CloseFusion", true, false) as Button).pressed.emit()
	await process_frame
	if not _expect(app.get_node_or_null("FusionPopup") == null, "关闭配方页后弹窗应退出"):
		return
	if not _expect(app.run.state.battle.hand == ["token_gel", "token_gel"] and app.run.state.battle.exiled.is_empty(), "只读配方页不得改动手牌或放逐区"):
		return
	app.run.state.battle.hand = ["slime", "baby"]
	app.run.state.battle.hand_inherited = [false, false]
	var old_slime_materials := FusionPopup._available_materials(app)
	if not _expect(old_slime_materials.contains("蓝史莱姆") and old_slime_materials.contains("小史莱姆"), "材料预览应识别旧版史莱姆与小史莱姆"):
		return
	app.run.state.battle.hand = ["gel_dart", "token_gel"]
	app.run.state.battle.hand_inherited = [false, false]
	app.run.state.battle.enemy[0] = app.run.unit("zombie", false)
	app.run.state.battle.energy = 2
	app.render()
	await _settle()
	var gel_toggle := app.find_child("UseGelToggle", true, false) as CheckButton
	if not _expect(gel_toggle != null, "可强化法术与凝胶同时在手时应显示强化选项"):
		return
	await _mouse_click(gel_toggle.get_global_rect().get_center())
	if not _expect(app.use_gel and gel_toggle.button_pressed, "真实GUI点击应勾选强化并设置 use_gel"):
		return
	var hand := app.find_child("HandCards", true, false) as HBoxContainer
	await _touch_tap(hand.get_child(0).get_global_rect().get_center())
	if not _expect(app.selected == 0, "真实触屏点击应选中凝胶飞刀"):
		return
	await _touch_tap(app.enemy_slots[0].get_global_rect().get_center())
	if not _expect(app.run.state.battle.enemy[0] == null and app.run.state.battle.exiled.has("token_gel"), "真实触屏选牌并选敌方目标后应强化出牌并消耗凝胶"):
		return
	if not _expect(app.run.state.battle.energy == 2 and not app.use_gel, "强化出牌只消耗卡牌费用并在成功后重置选项"):
		return
	var layout_cases := [
		{"size": Vector2i(720, 1280), "scale": 1.0},
		{"size": Vector2i(720, 1610), "scale": 1.0},
		{"size": Vector2i(720, 1280), "scale": 1.25}
	]
	for layout_case in layout_cases:
		for cap in [2, 4, 6]:
			var layout_ok: bool = await _check_layout_case(layout_case.size, float(layout_case.scale), cap)
			if not layout_ok:
				return
	print("FUSION POPUP UI PASS: 7-recipe read-only pager, available materials, and non-mutating close.")
	app.queue_free()
	await process_frame
	_remove_qa_files()
	quit(0)

func _expect(condition: bool, description: String) -> bool:
	if condition:
		return true
	push_error("FUSION POPUP UI FAIL: " + description)
	_remove_qa_files()
	quit(1)
	return false

func _remove_qa_files() -> void:
	for path in [QA_SAVE, QA_SAVE + ".profile"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK: push_error("Could not remove isolated test file: %s" % path)

func _settle() -> void:
	for _i in range(3):
		await process_frame

func _mouse_click(point: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	down.global_position = point
	root.push_input(down, true)
	await process_frame
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)
	await process_frame
	await _settle()

func _touch_tap(point: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = point
	root.push_input(up, true)
	await process_frame
	await process_frame

func _check_layout_case(viewport_size: Vector2i, text_scale: float, energy_cap: int) -> bool:
	root.size = viewport_size
	root.content_scale_size = viewport_size
	app.profile.data.settings.text_scale = text_scale
	app.build_theme()
	app.run.new_run(8029 + viewport_size.y + int(text_scale * 100))
	if not _expect(app.run.start_battle(), "尺寸测试战斗应启动"):
		return false
	var battle: Dictionary = app.run.state.battle
	battle.turn = energy_cap - 1
	battle.energy_cap = energy_cap
	battle.energy = energy_cap
	app.run.state.battle.hand = ["gel_dart"]
	app.run.state.battle.hand_inherited = [false]
	app.page = "game"
	app.use_gel = false
	app.last_energy = -1
	app.last_energy_turn = -1
	app.render()
	_apply_layout_margins(viewport_size, text_scale)
	await _settle()
	var scene := app.find_child("BattleScene", true, false) as VBoxContainer
	if not _expect(scene != null, "战斗页应存在"):
		return false
	if not _expect(battle.turn == energy_cap - 1 and battle.energy == energy_cap and int(battle.energy_cap) == energy_cap, "回合与行动值应匹配测试上限 %d" % energy_cap):
		return false
	var header_without_toggle: float = (app.find_child("HandHeader", true, false) as HBoxContainer).get_combined_minimum_size().y
	var actions_without_toggle: float = (app.find_child("BattleActions", true, false) as HBoxContainer).get_combined_minimum_size().y
	app.run.state.battle.hand = ["gel_dart", "token_gel"]
	app.run.state.battle.hand_inherited = [false, false]
	if viewport_size == Vector2i(720, 1280) and is_equal_approx(text_scale, 1.25):
		battle.boss = true
		battle.boss_id = "ravager"
		battle.hazard = 0
		battle.board[0] = app.run.unit("slime")
		battle.enemy[0] = app.run.unit("zombie", false)
		battle.hand = ["gel_dart", "token_gel", "statigel_armor", "token_slimelet", "life_jelly"]
		battle.hand_inherited = [false, false, false, false, false]
	app.render()
	_apply_layout_margins(viewport_size, text_scale)
	await _settle()
	var toggle := app.find_child("UseGelToggle", true, false) as CheckButton
	var actions := app.find_child("BattleActions", true, false) as HBoxContainer
	if not _expect(toggle != null and actions != null, "%s / 字号 %s 应显示凝胶选项和战斗操作栏" % [viewport_size, text_scale]):
		return false
	var header_with_toggle: float = (app.find_child("HandHeader", true, false) as HBoxContainer).get_combined_minimum_size().y
	var actions_with_toggle: float = actions.get_combined_minimum_size().y
	print("LAYOUT ", viewport_size, " scale=", text_scale, " cap=", energy_cap, " hand-header=", header_without_toggle, "/", header_with_toggle)
	if not _expect(absf(header_with_toggle - header_without_toggle) <= 1.0 and absf(actions_with_toggle - actions_without_toggle) <= 1.0, "%s / 字号 %s / 上限 %d 凝胶开关不应增加标题或操作栏高度" % [viewport_size, text_scale, energy_cap]):
		return false
	var body_rect: Rect2 = app.body_scroll.get_global_rect()
	var actions_rect: Rect2 = actions.get_global_rect()
	if not _expect(actions.get_combined_minimum_size().x <= body_rect.size.x + 1.0 and actions_rect.end.x <= body_rect.end.x + 1.0, "%s / 字号 %s / 上限 %d 行动栏及融合按钮不得横向溢出" % [viewport_size, text_scale, energy_cap]):
		return false
	var previous_end := actions_rect.position.x
	for child in actions.get_children():
		var child_rect := (child as Control).get_global_rect()
		if not _expect(child_rect.position.x >= previous_end - 1.0 and child_rect.end.x <= actions_rect.end.x + 1.0, "%s / 字号 %s / 上限 %d 行动栏各列不得重叠或溢出" % [viewport_size, text_scale, energy_cap]):
			return false
		previous_end = child_rect.end.x
	if not _expect(app.body_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and app.root_box.size.y <= app.body_scroll.size.y + 1.0, "%s / 字号 %s / 上限 %d 战斗页必须固定一屏" % [viewport_size, text_scale, energy_cap]):
		return false
	if viewport_size == Vector2i(720, 1280) and is_equal_approx(text_scale, 1.25):
		var hand_scroll := app.find_child("HandScroll", true, false) as ScrollContainer
		var body_bottom := body_rect.end.y
		if not _expect(hand_scroll != null and hand_scroll.get_global_rect().end.y <= body_bottom + 1.0, "大字、安全边距、首领长预告与五张真实测试手牌的手牌区必须完整落在可见区域内"):
			return false
		var cards := app.find_child("HandCards", true, false) as HBoxContainer
		if not _expect(cards != null and cards.get_child_count() == 5, "真实布局夹具应包含五张卡牌"):
			return false
		for card in cards.get_children():
			if not _expect((card as Control).get_global_rect().end.y <= body_bottom + 1.0, "大字安全边距下每张手牌底端必须在可见区域内"):
				return false
		var margin := app.body_scroll.get_parent() as MarginContainer
		var safe_bottom := app.size.y - float(margin.get_theme_constant("margin_bottom"))
		if not _expect(body_bottom <= safe_bottom + 1.0, "手牌可见区域必须位于底部安全边距之上"):
			return false
	return true

func _apply_layout_margins(viewport_size: Vector2i, text_scale: float) -> void:
	var margin := app.body_scroll.get_parent() as MarginContainer
	var margin_top := 80 if text_scale > 1.0 else 64 if viewport_size.y > 1280 else 16
	var margin_bottom := 48 if text_scale > 1.0 else 32 if viewport_size.y > 1280 else 16
	margin.add_theme_constant_override("margin_top", margin_top)
	margin.add_theme_constant_override("margin_bottom", margin_bottom)
