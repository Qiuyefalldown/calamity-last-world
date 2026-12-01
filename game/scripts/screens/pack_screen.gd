extends RefCounted
const Catalog=preload("res://scripts/catalog.gd")
const Packs=preload("res://scripts/card_packs.gd")
const Biomes=preload("res://scripts/biome_themes.gd")
const TearView=preload("res://scripts/pack_tear_view.gd")
const RevealView=preload("res://scripts/rarity_reveal.gd")
const PagedGrid=preload("res://scripts/screens/paged_card_grid.gd")
const Market=preload("res://scripts/screens/market_screen.gd")
const RARITY_NAMES={"boss":"Boss","spell":"法术","rare":"稀有","common":"普通"}

static func render(app) -> void:
 var pending: Dictionary=app.run.pending_card_pack()
 if pending.is_empty():
  app.heading("没有待拆封的补给")
  app.root_box.add_child(app.button("返回商店",func():app.page="shop";app.render()))
  return
 var definition=Packs.catalog(pending.pack_id)
 var key="%s:%s" % [app.run.state.run_id,int(pending.opening_index)]
 app.heading(definition.get("name","主题补给"),"%s · %d 张候选中选择 1 张加入本局" % [definition.get("region","远征"),pending.candidates.size()])
 var navigation=app.row()
 navigation.add_child(app.button("返回商店",func():app.page="shop";app.render()))
 navigation.add_child(app.button("放弃选牌",func():_confirm_skip(app)))
 if app.pack_revealed_id!=key:
  app.root_box.add_child(app.label_text("按住封口，向左或向右撕开；也可以点击下方按钮。",21,Color("b9c8d4")))
  var tear=TearView.new()
  tear.name="PackTear"
  tear.pack_id=str(pending.pack_id)
  tear.title_text=definition.get("name","主题补给")
  tear.accent=Color(str(Biomes.for_stage(app.run.state.stage).get("palette",{}).get("accent","d7b97d")))
  tear.reduced=app.profile.data.settings.reduced_motion
  tear.size_flags_vertical=Control.SIZE_EXPAND_FILL
  app.root_box.add_child(tear)
  tear.opened.connect(func():
   app.pack_revealed_id=key
   app.audio.click("capture")
   app.render())
  app.root_box.add_child(app.button("撕开封口",tear.tear_open))
  return
 app.root_box.add_child(app.label_text("金光 · Boss　紫光 · 法术　蓝光 · 稀有　白光 · 普通\n点按卡面可查看效果与札记。",19,Color("bdc9d8")))
 var candidates: Array=pending.candidates
 var make_item=func(index: int,dimensions: Vector2)->Control:
  var id: String=candidates[index]
  var rarity=Catalog.rarity(id)
  var item=VBoxContainer.new()
  item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  var center=CenterContainer.new()
  var reveal=RevealView.new()
  reveal.name="PackReveal%d" % index
  reveal.setup(app.make_card(id,dimensions,false,app.run.card_definition(id)),dimensions,rarity,index*0.14,app.profile.data.settings.reduced_motion)
  reveal.mouse_filter=Control.MOUSE_FILTER_STOP
  reveal.gui_input.connect(func(event):
   if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:app.show_card_details(id))
  center.add_child(reveal)
  item.add_child(center)
  var caption=app.label_text(RARITY_NAMES.get(rarity,"普通"),20,RevealView.color_for(rarity))
  caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  item.add_child(caption)
  var choose=app.button("带走这张",func():Market.begin_pack_choice(app,index),not app.profile.data.settings.reduced_motion)
  choose.custom_minimum_size.y=44*app.profile.data.settings.text_scale
  choose.add_theme_font_size_override("font_size",20)
  reveal.revealed.connect(func():choose.disabled=false)
  item.add_child(choose)
  return item
 PagedGrid.mount(app,candidates,app.pack_page,func(value):app.pack_page=value,make_item)

static func _confirm_skip(app) -> void:
 var dialog=ConfirmationDialog.new()
 dialog.title="放弃本次选牌？"
 dialog.dialog_text="这包候选牌会被放下，已支付的矿石不会返还。"
 dialog.dialog_autowrap=true
 dialog.ok_button_text="放下卡牌"
 dialog.cancel_button_text="继续挑选"
 dialog.confirmed.connect(func():
  if app.run.skip_pack():app.page="shop";app.changed()
  dialog.queue_free())
 dialog.canceled.connect(dialog.queue_free)
 app.add_child(dialog)
 dialog.popup_centered(Vector2i(mini(560,int(app.size.x)-64),240))
