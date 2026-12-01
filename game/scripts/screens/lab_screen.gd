extends RefCounted
const Catalog=preload("res://scripts/catalog.gd")

static func confirm_experiment(app) -> void:
 if app.run.state.experiment<2:
  if app.run.upgrade_experiment():app.message="协议已接入。";app.changed()
  return
 var dialog=ConfirmationDialog.new()
 dialog.name="FinalProtocolConfirmation"
 dialog.title="接入最终协议"
 dialog.dialog_text="第三级从第二回合起，能量上限每回合额外 +1，并使本次通关进入《无瑕的实验》。这个选择不能撤回。"
 dialog.dialog_autowrap=true
 dialog.ok_button_text="接受协议"
 dialog.cancel_button_text="保持现状"
 dialog.confirmed.connect(func():
  if app.run.upgrade_experiment():app.message="最终协议已接入。";app.changed()
  dialog.queue_free())
 dialog.canceled.connect(dialog.queue_free)
 dialog.close_requested.connect(dialog.queue_free)
 app.add_child(dialog)
 var viewport_size: Vector2=app.get_viewport_rect().size
 var popup_size=Vector2i(mini(560, maxi(1, int(viewport_size.x)-32)), mini(260, maxi(1, int(viewport_size.y)-32)))
 dialog.popup_centered(popup_size)


static func render(app) -> void:
 var s=app.run.state
 app.heading("实验终端", "协议 %d / 3 · 零件 %d" % [s.experiment,s.materials.scrap])
 var navigation=app.row()
 var return_label="返回地图" if app.facility_return_page=="map" else "返回营地"
 navigation.add_child(app.button(return_label,func():_return(app)))
 navigation.add_child(app.button("协议说明",func():app.show_info("实验协议","一级：每场起手多抽 1 张。二级：每场初始守护 +3。三级：从第二回合起，能量上限每回合额外 +1，并锁定《无瑕的实验》结局。")))
 if app.message!="":app.root_box.add_child(app.label_text(app.message,20,app.GOLD))
 app.root_box.add_child(app.label_text("I 起手抽牌 +1    II 初始守护 +3    III 从第二回合起，能量上限每回合额外 +1",22,Color("aec4d4")))
 if s.experiment>=2 and s.experiment<3:app.root_box.add_child(app.label_text("最终协议会锁定《无瑕的实验》结局，无法撤回。",20,Color("e5b296")))
 if not s.flags.get("lab_discovered",false):app.root_box.add_child(app.label_text("未发现终端记录 · 前往地图调查遗迹",20))
 elif s.stage<3:app.root_box.add_child(app.label_text("击败血肉墙后可接入协议",20))
 var price=app.run.experiment_price()
 app.root_box.add_child(app.button("接入下一级 · %d 矿与 1 零件" % price,app.confirm_experiment,s.experiment>=3 or s.stage<3 or not s.flags.get("lab_discovered",false) or s.ore<price or s.materials.scrap<1))
 app.root_box.add_child(app.button("读取日志",func():app.message=app.run.inspect_room("terminal");app.changed()))

static func _return(app) -> void:
 app.page=app.facility_return_page
 app.facility_return_page="game"
 app.run.clear_route_destination()
 app.message=""
 app.render()

