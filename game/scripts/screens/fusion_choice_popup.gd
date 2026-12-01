extends RefCounted

const Gestures = preload("res://scripts/battle_gestures.gd")

static func show_popup(app, lane: int, candidates: Array) -> void:
	if candidates.size() < 2: return
	var existing: Node = app.get_node_or_null("FusionChoicePopup")
	if existing != null: existing.queue_free()
	var popup := Control.new()
	popup.name = "FusionChoicePopup"
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.z_index = 100
	app.add_child(popup)
	var viewport_width: float = app.get_viewport_rect().size.x
	var popup_width: int = mini(720,maxi(300,int(viewport_width)-24))
	var shade := ColorRect.new()
	shade.name = "FusionChoiceShade"
	shade.color = Color(0.02,0.035,0.07,0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.add_child(shade)
	var center := CenterContainer.new()
	center.name = "FusionChoiceCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "FusionChoicePanel"
	panel.custom_minimum_size = Vector2(popup_width,368)
	panel.add_theme_stylebox_override("panel",app.pixel_style(Color("16233d"),app.GOLD))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,12)
	panel.add_child(margin)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation",8)
	margin.add_child(shell)
	var title: Label = app.label_text("选择融合结果",25,app.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shell.add_child(title)
	var hint: Label = app.label_text("左右滑动浏览候选卡面 · 点选一张确认；返回会保留材料。",16,Color("b7c7df"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.name = "FusionChoiceScroll"
	scroll.custom_minimum_size = Vector2(maxi(260,popup_width-24),204)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.clip_contents = true
	shell.add_child(scroll)
	var row := HBoxContainer.new()
	row.name = "FusionChoiceCards"
	row.add_theme_constant_override("separation",8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(row)
	var gesture = Gestures.new()
	gesture.name = "FusionChoiceGestures"
	popup.add_child(gesture)
	gesture.setup(app,app.profile.data.settings.reduced_motion)
	for index in range(candidates.size()):
		var id := str(candidates[index].get("id", ""))
		var face: Control = app.make_card(id,Vector2(134,190),false,app.run.card_definition(id))
		face.name = "FusionChoice_%d" % index
		face.custom_minimum_size = Vector2(134,190)
		face.size = Vector2(134,190)
		face.mouse_filter = Control.MOUSE_FILTER_STOP
		for child in face.get_children():
			child.propagate_call("set_mouse_filter",[Control.MOUSE_FILTER_IGNORE])
		gesture.attach(face,"fusion_candidate",lane,id)
		row.add_child(face)
	var return_button: Button = app.button("返回材料",popup.queue_free)
	return_button.name = "FusionChoiceReturn"
	return_button.custom_minimum_size.y = 48
	shell.add_child(return_button)
