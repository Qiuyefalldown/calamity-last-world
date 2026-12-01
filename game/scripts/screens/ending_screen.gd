extends RefCounted
## Terminal expedition presentation. Counters come from recorded events, never UI visits.
const Records=preload("res://scripts/expedition_records.gd")
const Archive=preload("res://scripts/screens/archive_screen.gd")
const INTRO_SECONDS=0.85

static func render(app) -> void:
 var state: Dictionary=app.run.state
 if state.ending!="烛火熄灭":
  app.heading("终幕 · "+state.ending)
  app.root_box.add_child(app.label_text("你击败了 %d 位 Boss，留下 %d 处住所，收集 %d 份证据。\n\n信任 %d · 支配 %d" % [state.defeated.size(),state.homes,state.evidence,state.mercy,state.power],28))
  _actions(app,app.root_box)
  return
 app.heading("烛火熄灭","这次远征停在了这里。留下的名字，会被下一位旅人记住。")
 var stage=Control.new()
 stage.name="DeathSummaryStage"
 stage.clip_contents=true
 stage.size_flags_vertical=Control.SIZE_EXPAND_FILL
 app.root_box.add_child(stage)
 var content=VBoxContainer.new()
 content.name="DeathSummary"
 content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 content.offset_left=8;content.offset_right=-8
 content.offset_top=18;content.offset_bottom=-8
 content.add_theme_constant_override("separation",14)
 stage.add_child(content)
 var record=Records.make_record(state,"death")
 var grid=GridContainer.new()
 grid.columns=2
 grid.add_theme_constant_override("h_separation",12)
 grid.add_theme_constant_override("v_separation",12)
 content.add_child(grid)
 _metric(app,grid,"走过的节点",str(record.steps)+" 步")
 _metric(app,grid,"获得卡牌",str(record.acquired)+" 张")
 _metric(app,grid,"移出牌组",str(record.discarded)+" 张")
 _metric(app,grid,"击败首领",str(state.defeated.size())+" 位")
 _metric(app,grid,"强化次数",str(_sum(record.card_counts.upgraded))+" 次")
 _metric(app,grid,"远征用时",Archive.duration(record.valid_seconds))
 content.add_child(app.label_text("最常上场 · "+Archive.card_name(record.most_played_card),25,app.GOLD))
 content.add_child(app.label_text("强化最多 · "+Archive.card_name(record.most_upgraded_card),25,app.GOLD))
 content.add_child(app.label_text("获得数包含初始牌组；战斗弃牌不算移出。旧存档的历史数据从更新后开始补记。",20,Color("9eafc5")))
 var spacer=Control.new()
 spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
 content.add_child(spacer)
 _actions(app,content)
 var run_id=str(state.get("run_id",""))
 var first_view=app.ending_intro_run_id!=run_id
 app.ending_intro_run_id=run_id
 if first_view and not app.profile.data.settings.reduced_motion:
  content.modulate.a=0.0
  app.get_tree().process_frame.connect(func():_start_intro(content),CONNECT_ONE_SHOT)

static func _metric(app, parent: GridContainer, title: String, value: String) -> void:
 var tile=PanelContainer.new()
 tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 var style=app.pixel_style(Color("19263e"),Color("67576b"))
 style.set_content_margin_all(14)
 tile.add_theme_stylebox_override("panel",style)
 var column=VBoxContainer.new()
 column.add_child(app.label_text(title,20,Color("a7b6ca")))
 column.add_child(app.label_text(value,28,app.GOLD))
 tile.add_child(column)
 parent.add_child(tile)

static func _sum(counts: Dictionary) -> int:
 var total=0
 for count in counts.values():total+=int(count)
 return total

static func _actions(app, parent: VBoxContainer) -> void:
 parent.add_child(app.button("再次坐下 · 新的远征",app.confirm_new))
 parent.add_child(app.button("回到菜单",func():app.page="menu";app.render()))

static func _start_intro(content: Control) -> void:
 if not is_instance_valid(content) or not content.is_inside_tree():return
 var resting_position=content.position
 content.position+=Vector2(0,content.get_parent().size.y)
 var tween=content.create_tween().set_parallel(true)
 tween.tween_property(content,"position",resting_position,INTRO_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
 tween.tween_property(content,"modulate:a",1.0,INTRO_SECONDS*0.75)
