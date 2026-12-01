extends RefCounted
## Local expedition journal, including the current expedition and completed runs.
const Catalog=preload("res://scripts/catalog.gd")
const Records=preload("res://scripts/expedition_records.gd")
const RESULTS={"victory":"通关","death":"死亡","left":"离席","abandoned":"重新开始","active":"进行中"}

static func render(app) -> void:
 var counts={"victory":0,"death":0,"left":0,"abandoned":0}
 for record in app.profile.data.runs:counts[record.result]+=1
 app.heading("远征档案","通关 %d · 死亡 %d · 离席 %d · 重开 %d" % [counts.victory,counts.death,counts.left,counts.abandoned])
 app.root_box.add_child(app.button("返回菜单",func():app.page="menu";app.render()))
 app.root_box.add_child(app.label_text("本机离线记录；旧版远征仅能从本次更新后开始统计。获得数包含初始牌组；丢弃指移出牌组，不含战斗弃牌。",21,Color("a5b5c9")))
 if app.has_save and app.run.state.phase!="ending":
  _record(app,Records.make_record(app.run.state,"active"))
 var runs: Array=app.profile.data.runs
 if runs.is_empty():app.root_box.add_child(app.label_text("还没有已结束的远征。",24))
 for index in range(runs.size()-1,-1,-1):_record(app,runs[index])

static func _record(app, record: Dictionary) -> void:
 var panel=PanelContainer.new()
 panel.add_theme_stylebox_override("panel",app.pixel_style(Color("182741"),Color("627797")))
 app.root_box.add_child(panel)
 var content=VBoxContainer.new()
 content.add_theme_constant_override("separation",10)
 panel.add_child(content)
 content.add_child(app.label_text("%s · %s" % [RESULTS.get(record.result,record.result),duration(record.valid_seconds)],28,app.GOLD))
 var local_started=int(record.started_at)+int(Time.get_time_zone_from_system().bias)*60
 content.add_child(app.label_text(Time.get_datetime_string_from_unix_time(local_started).replace("T"," ")+" · 前进 %d 步 · 击败 %d 位 Boss" % [record.steps,record.defeated_bosses.size()],20,Color("a5b5c9")))
 if record.ending!="":content.add_child(app.label_text(record.ending,24))
 content.add_child(app.label_text("上场最多：%s\n强化最多：%s\n获得 %d 张 · 移出 %d 张\n普通战 %d 场 · Boss 战 %d 场 · 到访 %d 幕" % [card_name(record.most_played_card),card_name(record.most_upgraded_card),record.acquired,record.discarded,record.normal_battles,record.boss_battles,record.stages.size()],23))
 content.add_child(app.button("查看本局各卡数据",func():_details(app,record)))

static func _details(app, record: Dictionary) -> void:
 var lines: Array[String]=[]
 for id in Catalog.CARDS:
  var counts=record.card_counts
  var used=int(counts.played.get(id,0))
  var upgraded=int(counts.upgraded.get(id,0))
  var acquired=int(counts.acquired.get(id,0))
  var discarded=int(counts.discarded.get(id,0))
  if used+upgraded+acquired+discarded==0:continue
  lines.append("%s：上场 %d · 强化 %d · 获得 %d · 移出 %d" % [card_name(id),used,upgraded,acquired,discarded])
 app.show_info("本局卡牌记录","\n".join(lines))

static func card_name(id: String) -> String:
 return "暂无" if id=="" else str(Catalog.CARDS.get(id,{}).get("name",id))

static func duration(seconds: int) -> String:
 return "%d 时 %02d 分 %02d 秒" % [seconds/3600,(seconds%3600)/60,seconds%60]
