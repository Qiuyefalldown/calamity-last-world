extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const Gestures = preload("res://scripts/battle_gestures.gd")
const Art = preload("res://scripts/card_art.gd")
const FusionPopup = preload("res://scripts/screens/fusion_popup.gd")
const FusionChoicePopup = preload("res://scripts/screens/fusion_choice_popup.gd")
const BattleVitals = preload("res://scripts/battle_vitals.gd")
const DevilContract = preload("res://scripts/devil_contract.gd")
const DifficultyRules = preload("res://scripts/difficulty_rules.gd")
const GOLD = Color("d7b97d")

static func render(app) -> void:
	var b = app.run.state.battle
	var scene := VBoxContainer.new()
	scene.name = "BattleScene"
	scene.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene.add_theme_constant_override("separation", 5)
	app.root_box.add_child(scene)
	scene.add_child(app.label_text("第 %d 回合 · %s" % [b.turn, Catalog.BOSSES[app.run.state.stage].name if b.boss else "夜间遭遇"], 22, GOLD))
	if DevilContract.active(app.run.state):
		scene.add_child(app.label_text(DevilContract.restriction_label(app.run.state), 15, Color("e7a59a")))
	var lane_count: int = app.run.battle_lane_count()
	var field_width: float = app.body_scroll.size.x
	if field_width<=0.0:field_width=maxf(0.0,app.size.x-32.0)
	var slot_gap:=5.0
	var slot_width=maxf(1.0,(field_width-slot_gap*float(lane_count-1))/float(lane_count))
	var slot_height=minf(230.0,slot_width*282.0/200.0)
	var reinforcements: Array=app.run.enemy_reinforcements()
	var pending_count := reinforcements.filter(func(unit): return unit != null).size()
	var preview_text := "敌方增援预告 · 待上场 %d 张" % pending_count if pending_count > 0 else "敌方增援预告 · 本次增援空档"
	var preview_title: Label=app.label_text(preview_text,16,Color("9eafc7"))
	preview_title.name="EnemyQueueTitle"
	scene.add_child(preview_title)
	var queue_row:=HBoxContainer.new()
	queue_row.name="EnemyQueueRow"
	queue_row.add_theme_constant_override("separation",int(slot_gap))
	queue_row.custom_minimum_size.y=96.0*app.profile.data.settings.text_scale
	for lane in range(lane_count):
		var queued=reinforcements[lane]
		var occupied=b.enemy[lane]!=null
		queue_row.add_child(_reinforcement_preview(app,queued,occupied))
	scene.add_child(queue_row)
	var enemy_row := HBoxContainer.new()
	enemy_row.name = "EnemyFieldRow"
	enemy_row.add_theme_constant_override("separation", int(slot_gap))
	enemy_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene.add_child(enemy_row)
	app.enemy_slots.clear()
	app.ally_slots.clear()
	var lane_slot_controls: Array[Control]=[]
	for lane in range(lane_count):
		var slot = app.slot_button(b.enemy[lane], lane, true)
		slot.custom_minimum_size.y = slot_height
		slot.custom_maximum_size.y = slot_height
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		enemy_row.add_child(slot)
		app.enemy_slots.append(slot)
		lane_slot_controls.append(slot)
	var divider: Label = app.label_text("敌 方   ↓ 对位攻击 ↓   我 方", 17, Color("829298"))
	divider.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scene.add_child(divider)
	var boss_panel=PanelContainer.new()
	boss_panel.add_theme_stylebox_override("panel",app.pixel_style(Color("252138") if b.boss else Color("182640"),Color("d1a957") if b.boss else Color("536986")))
	var boss_info=VBoxContainer.new()
	boss_info.add_theme_constant_override("separation",2)
	boss_panel.add_child(boss_info)
	var vitals := BattleVitals.new()
	app.set("battle_vitals", vitals)
	boss_info.add_child(vitals)
	vitals.setup(app, app.run.state.hp, app.run.state.max_hp, b.enemy_hp, b.enemy_max_hp)
	if b.get("ward",0)>0:
		var ward: Label=app.label_text("守护 %d" % b.ward,18,Color("a1cbea"))
		ward.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		boss_info.add_child(ward)
	var owner_status_text := _owner_status_text(b)
	var linked_boss: bool = int(b.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE
	var warning_text: String = "击伤 Boss 卡才能削减敌方生命" if linked_boss else "对位攻击 · 敌方先展示单位，结束回合后双方交战"
	if not owner_status_text.is_empty():
		warning_text = owner_status_text + "  ·  " + warning_text
	var warning: Label=app.label_text(warning_text,20,Color("a7bfdc"))
	warning.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	warning.autowrap_mode = TextServer.AUTOWRAP_OFF
	warning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	warning.tooltip_text = owner_status_text
	warning.custom_minimum_size.y=32
	boss_info.add_child(warning)
	scene.add_child(boss_panel)
	var choice_snapshots: Array = []
	var has_fusion_choice := false
	for lane in range(lane_count):
		var snapshot: Dictionary = app.run.fusion_lane_snapshot(lane)
		choice_snapshots.append(snapshot)
		if bool(snapshot.get("choice_required",false)): has_fusion_choice = true
	var choice_row: HBoxContainer = null
	if has_fusion_choice:
		choice_row = HBoxContainer.new()
		choice_row.name = "FusionChoiceLaneRow"
		choice_row.add_theme_constant_override("separation",int(slot_gap))
		for lane in range(lane_count):
			var snapshot: Dictionary = choice_snapshots[lane]
			if bool(snapshot.get("choice_required",false)):
				var target_lane := lane
				var candidate_list: Array = snapshot.get("candidates",[]).duplicate(true)
				var choose_button: Button = app.button("选择融合结果",func(): FusionChoicePopup.show_popup(app,target_lane,candidate_list))
				choose_button.name = "FusionChoiceLane_%d" % lane
				choose_button.custom_minimum_size.y = 54
				choose_button.add_theme_font_size_override("font_size",16)
				choice_row.add_child(choose_button)
			else:
				var spacer := Control.new()
				spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				choice_row.add_child(spacer)
		scene.add_child(choice_row)
	var ally_row := HBoxContainer.new()
	ally_row.name = "AllyFieldRow"
	ally_row.add_theme_constant_override("separation", 5)
	ally_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene.add_child(ally_row)
	for lane in range(lane_count):
		var slot = app.slot_button(b.board[lane], lane, false)
		slot.custom_minimum_size.y = slot_height
		slot.custom_maximum_size.y = slot_height
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ally_row.add_child(slot)
		app.ally_slots.append(slot)
		lane_slot_controls.append(slot)
	var actions := HBoxContainer.new()
	actions.name = "BattleActions"
	actions.add_theme_constant_override("separation", 7)
	scene.add_child(actions)
	var energy := VBoxContainer.new()
	energy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energy.add_child(app.label_text("行动点", 17, Color("b7c7df")))
	var energy_cap: int = int(b.get("energy_cap", b.energy))
	var energy_number: Label = app.label_text("%d / %d" % [b.energy, energy_cap], 22, Color("f2d38c"))
	energy_number.name = "EnergyValue"
	energy_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	energy.add_child(energy_number)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 2)
	var pip_count := mini(energy_cap, 10)
	var filled_pips := roundi(float(b.energy) * float(pip_count) / float(maxi(1, energy_cap)))
	for point in range(pip_count):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(5, 8)
		pip.color = Color("e4bd75") if point < filled_pips else Color("26334b")
		pips.add_child(pip)
	energy.add_child(pips)
	if app.last_energy >= 0 and app.last_energy_turn == b.turn and app.last_energy != b.energy:
		var energy_delta: int = app.last_energy - b.energy
		var feedback := "+%d 刷新" % (b.energy - app.last_energy) if energy_delta < 0 else "消耗 %d" % energy_delta
		energy.add_child(app.label_text(feedback, 15, Color("edc696")))
	elif app.last_energy >= 0 and app.last_energy_turn == b.turn - 1 and app.last_energy != b.energy:
		energy.add_child(app.label_text("回合刷新 +%d" % (b.energy - app.last_energy), 15, Color("edc696")))
	var energy_panel := PanelContainer.new()
	energy_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energy_panel.custom_minimum_size.x = 88
	energy_panel.add_theme_stylebox_override("panel", app.pixel_style(Color("182640"), Color("b18c56")))
	energy_panel.add_child(energy)
	actions.add_child(energy_panel)
	var rage = app.button("怒气 %d/6" % b.rage, func():
		if app.run.activate_meter("rage"):
			app.present_battle_action()
	, b.rage < 6)
	var adrenaline = app.button("肾上腺素 %d/3" % b.adrenaline, func():
		if app.run.activate_meter("adrenaline"):
			app.present_battle_action()
	, b.adrenaline < 3)
	if b.can_spare:
		adrenaline.queue_free()
		adrenaline=app.button("接受停战",func():_end_turn(app,true))
	var contract_blocks_capture: bool = DevilContract.is_capture_blocked(app.run.state)
	var capture = app.button("本区禁收编" if contract_blocks_capture else "收编 · 2" if not b.captured else "已收编", func(): app.mode="capture";app.selected=-1;app.message="点选可收编的敌方单位（剩余生命不超过一半）。";app.render(), b.captured or contract_blocks_capture)
	for button in [rage, adrenaline, capture]: button.custom_minimum_size.y = 66; button.add_theme_font_size_override("font_size", 16); actions.add_child(button)
	var fusion = app.button("配方", func(): FusionPopup.show_popup(app))
	fusion.name = "FusionButton"
	fusion.custom_minimum_size = Vector2(76, 66)
	fusion.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fusion.add_theme_font_size_override("font_size", 16)
	actions.add_child(fusion)
	var end_text = "继续攻击" if b.can_spare else "结束回合"
	var end_turn = app.button(end_text, func(): _end_turn(app, false))
	end_turn.custom_minimum_size.y = 66
	end_turn.add_theme_font_size_override("font_size", 20)
	actions.add_child(end_turn)
	var hand_header := HBoxContainer.new()
	hand_header.name = "HandHeader"
	var overlay_count := 0
	var stacks: Variant = b.get("fusion_stacks", [])
	if stacks is Array:
		for stack in stacks:
			if stack is Array: overlay_count += stack.size()
	var hand_title: Label = app.label_text("手牌 %d/8 · 预留 %d" % [b.hand.size(), overlay_count], 18, Color("9babae"))
	hand_title.tooltip_text = "手牌可左右滑动，上拖打出；临时叠放占用回手位置。"
	hand_header.add_child(hand_title)
	var has_optional_gel := false
	for index in range(b.hand.size()):
		if app.run.can_consume_gel(index):
			has_optional_gel = true
			break
	if has_optional_gel:
		var gel_toggle := CheckButton.new()
		gel_toggle.name = "UseGelToggle"
		gel_toggle.text = "消耗凝胶强化"
		gel_toggle.button_pressed = app.use_gel
		gel_toggle.add_theme_font_size_override("font_size", 12)
		for status in ["normal", "hover", "pressed", "disabled", "focus"]:
			var toggle_style := StyleBoxFlat.new()
			toggle_style.bg_color = Color("25364d") if status != "pressed" else Color("385373")
			toggle_style.border_color = Color("6b94b0") if status != "disabled" else Color("445063")
			toggle_style.set_border_width_all(1)
			toggle_style.set_corner_radius_all(2)
			toggle_style.content_margin_left = 5
			toggle_style.content_margin_right = 5
			toggle_style.content_margin_top = 1
			toggle_style.content_margin_bottom = 1
			gel_toggle.add_theme_stylebox_override(status, toggle_style)
		gel_toggle.toggled.connect(func(pressed: bool): app.use_gel = pressed)
		hand_header.add_child(gel_toggle)
	else:
		app.use_gel = false
	scene.add_child(hand_header)
	var hand_scroll := ScrollContainer.new()
	hand_scroll.name = "HandScroll"
	hand_scroll.custom_minimum_size.y = 238
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scene.add_child(hand_scroll)
	var hand := HBoxContainer.new()
	hand.name = "HandCards"
	hand.add_theme_constant_override("separation", 12)
	hand_scroll.add_child(hand)
	var gestures = app.battle_gestures
	if gestures == null:
		gestures = app.fx.get_node_or_null("BattleGestures")
	if gestures == null:
		gestures = Gestures.new()
		gestures.name = "BattleGestures"
		app.fx.add_child(gestures)
	app.battle_gestures = gestures
	gestures.setup(app, app.profile.data.settings.reduced_motion)
	for lane in range(lane_count):
		gestures.attach(app.enemy_slots[lane], "enemy", lane)
		var stack_snapshot: Dictionary = app.run.fusion_lane_snapshot(lane)
		var overlays: Array = stack_snapshot.get("overlays", [])
		if b.board[lane] != null and overlays.is_empty(): gestures.attach(app.ally_slots[lane], "unit", lane, b.board[lane].id)
		else: gestures.attach(app.ally_slots[lane], "ally", lane)
		for overlay_index in range(overlays.size()):
			var overlay_control := app.ally_slots[lane].find_child("FusionOverlay_%d" % overlay_index, true, false) as Control
			if overlay_control != null: gestures.attach(overlay_control, "overlay", overlay_index, str(overlays[overlay_index].get("id", "")))
	for i in range(b.hand.size()):
		var id: String = b.hand[i]
		var d = app.run.hand_card_definition(i)
		var card = app.make_card(id, Vector2(154, 216), false, d)
		card.highlighted = app.selected == i
		card.custom_minimum_size = Vector2(154, 216)
		card.size = Vector2(154, 216)
		hand.add_child(card)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		gestures.attach(card, "card", i, id)
	if b.hand.is_empty():
		hand.add_child(app.label_text("暂无手牌", 22, Color("829298")))
	if app.message != "":
		var note = app.label_text(app.message, 17, Color("edc696"))
		scene.add_child(note)
	var refit_field := func() -> void:
		_fit_field_height(app,scene,enemy_row,ally_row,lane_slot_controls,slot_height)
	scene.resized.connect(func(): refit_field.call_deferred())
	scene.minimum_size_changed.connect(func(): refit_field.call_deferred())
	refit_field.call()
	hand_scroll.get_h_scroll_bar().value_changed.connect(func(value):app.hand_scroll=int(value))
	hand_scroll.set_deferred("scroll_horizontal",app.hand_scroll)
	app.last_energy = b.energy
	app.last_energy_turn = b.turn

static func _end_turn(app, spare: bool) -> void:
	if spare:
		if app.run.spare_final(): app.changed()
	else: app.finish_turn()

static func _owner_status_text(battle: Dictionary) -> String:
	var owners: Variant = battle.get("owner_statuses", {})
	if not owners is Dictionary:
		return ""
	var parts := PackedStringArray()
	for side in ["board", "enemy"]:
		var statuses: Variant = owners.get(side, {})
		if not statuses is Dictionary:
			continue
		for key in ["sulfur_burn", "weak_hex"]:
			if not statuses.has(key):
				continue
			var status_value: Variant = statuses[key]
			if not status_value is Dictionary:
				continue
			var owner_name := "玩家" if side == "board" else "敌方"
			var status_name := "硫火 -1/回合" if key == "sulfur_burn" else "巫咒 -2/回合"
			parts.append("%s：%s" % [owner_name, status_name])
	return "；".join(parts)

static func _reinforcement_preview(app,queued: Variant,occupied: bool) -> Control:
	var panel=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var active=queued is Dictionary and not queued.is_empty()
	var background=Color("253047") if active and occupied else Color("1a2b38") if active else Color("111a29")
	var border=Color("c1945d") if active and occupied else Color("78aeb0") if active else Color("3a4658")
	panel.add_theme_stylebox_override("panel",app.pixel_style(background,border))
	var content=VBoxContainer.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation",1)
	panel.add_child(content)
	var status_text="待命" if active and occupied else "下回合" if active else "暂无"
	var status=app.label_text(status_text,14,Color("e2bc7b") if active else Color("8090a3"))
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(status)
	var portrait=TextureRect.new()
	portrait.custom_minimum_size=Vector2(0,30)
	portrait.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical=Control.SIZE_EXPAND_FILL
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if active:portrait.texture=Art.texture(str(queued.get("id","")))
	content.add_child(portrait)
	var details=""
	if active:details="%s\n%d攻 · %d血" % [str(queued.get("name","敌人")),int(queued.get("atk",0)),int(queued.get("hp",0))]
	else:details="暂无来敌"
	var label=app.label_text(details,13,Color("c2ccda") if active else Color("748295"))
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode=TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(label)
	return panel

static func _fit_field_height(app,scene: Control,enemy_row: Control,ally_row: Control,slots: Array,preferred: float) -> void:
	var viewport_height := 0.0
	var margin := app.body_scroll.get_parent() as MarginContainer
	if margin != null:
		viewport_height = app.size.y - float(margin.get_theme_constant("margin_top")) - float(margin.get_theme_constant("margin_bottom"))
	if viewport_height<=0.0:viewport_height=maxf(0.0,app.size.y-32.0)
	var scene_min=scene.get_combined_minimum_size().y
	var rows_min=enemy_row.get_combined_minimum_size().y+ally_row.get_combined_minimum_size().y
	var other_page_min=maxf(0.0,app.root_box.get_combined_minimum_size().y-scene_min)
	var other_scene_min=maxf(0.0,scene_min-rows_min)
	var fit_height=(viewport_height-other_page_min-other_scene_min)*0.5
	var target=clampf(fit_height,150.0,preferred)
	for slot in slots:
		if absf(slot.custom_minimum_size.y-target)<0.5:continue
		slot.custom_minimum_size.y=target
		slot.custom_maximum_size.y=target



