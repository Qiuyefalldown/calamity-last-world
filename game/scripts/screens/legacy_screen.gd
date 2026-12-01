extends RefCounted
## Choose before replacing the old run, so backing out never loses a save.
const Catalog=preload("res://scripts/catalog.gd")
const PagedGrid=preload("res://scripts/screens/paged_card_grid.gd")

static func render(app) -> void:
 app.heading("上一局的余烬","选一张卡加入新远征；肉前攻血减半，击败血肉墙后恢复完整。")
 app.root_box.add_child(app.label_text("来源：上一场已完成结局。进行中的远征或普通退出不会提供继承卡。",18,Color("9babae")))
 app.root_box.add_child(app.label_text("保留这张牌已有的强化和 Boss 形态；法术保留原效果。仅所选的一个副本继承。",21))
 var navigation=app.row()
 navigation.add_child(app.button("返回菜单",func():app.page="menu";app.render()))
 navigation.add_child(app.button("不继承 · 开始",func():app.start_new_run("")))
 var options: Array=app.pending_inheritance
 var make_item=func(index: int,dimensions: Vector2)->Control:
  var option: Dictionary=options[index]
  var item=VBoxContainer.new()
  item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  var center=CenterContainer.new()
  var definition=Catalog.card(option.id)
  definition.atk=option.attack
  definition.hp=option.health
  center.add_child(app.make_card(option.id,dimensions,false,definition))
  item.add_child(center)
  var choose=app.button("携带这张",func():app.start_new_run(option.id))
  choose.custom_minimum_size.y=44*app.profile.data.settings.text_scale
  choose.add_theme_font_size_override("font_size",20)
  item.add_child(choose)
  return item
 PagedGrid.mount(app,options,app.legacy_page,func(value):app.legacy_page=value,make_item)
