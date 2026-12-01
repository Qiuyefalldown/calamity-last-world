extends RefCounted
const Catalog=preload("res://scripts/catalog.gd")
const PagedGrid=preload("res://scripts/screens/paged_card_grid.gd")
const ShopShelf=preload("res://scripts/screens/shop_shelf_view.gd")
static func render_shop(app) -> void:
 if app.shop_removing_cards:
  _render_remove_cards(app)
  return
 var pending: Dictionary=app.run.pending_card_pack()
 app.heading("商人的货架","矿石 %d · 卡牌与本地补给 · 离店后收摊" % app.run.state.ore)
 if app.message!="":app.root_box.add_child(app.label_text(app.message,18,app.GOLD))
 var actions=app.row()
 var refreshed: bool=bool(app.run.state.get("shop_refresh_used", false))
 var refresh_label: String="刷新货架 · 3矿\n本店已用" if refreshed else "刷新货架 · 3矿\n本店限一次"
 var refresh_button: Button=app.button(refresh_label,func():
  if app.run.refresh_shop():
   app.message="全部商品已刷新。"
   app.changed()
  else:
   app.message="刷新失败：检查矿石、待选卡包和本店次数。"
   app.render()
 ,not app.run.can_refresh_shop())
 refresh_button.name="ShopRefreshStock"
 refresh_button.add_theme_font_size_override("font_size", int(16 * app.profile.data.settings.text_scale))
 refresh_button.custom_minimum_size.y=54 * app.profile.data.settings.text_scale
 actions.add_child(refresh_button)
 var remove_entry: Button=app.button("移除卡牌 · 3矿\n至少保留 8 张",func():app.shop_removing_cards=true;app.shop_remove_page=0;app.render(),not app.run.can_shop_remove_card(0) or not pending.is_empty())
 remove_entry.name="ShopRemoveCards"
 remove_entry.add_theme_font_size_override("font_size", int(16 * app.profile.data.settings.text_scale))
 remove_entry.custom_minimum_size.y=54 * app.profile.data.settings.text_scale
 actions.add_child(remove_entry)
 var definitions: Array=[]
 for package_id in app.run.state.get("shop_pack_offers", []):
  for definition in app.run.pack_catalog():
   if str(definition.get("id", ""))==str(package_id):
    definitions.append(definition)
    break
 var shelf=ShopShelf.new()
 shelf.name="ShopShelfView"
 shelf.configure(app,app.run.state.shop_offers,definitions,not pending.is_empty())
 shelf.leave_requested.connect(func():
  app.shop_removing_cards=false
  app.run.clear_route_destination()
  app.page="game"
  app.changed())
 shelf.continue_requested.connect(func():app.page="pack";app.render())
 shelf.card_requested.connect(func(index: int,id: String):_buy_shop_card(app,index,id))
 shelf.pack_requested.connect(func(id: String):_buy_shop_pack(app,id))
 shelf.details_requested.connect(func(id: String):app.show_card_details(id))
 app.root_box.add_child(shelf)

static func _render_remove_cards(app) -> void:
 var cards: Array=app.run.state.deck
 app.heading("商店牌组整理","移除一张卡消耗 3 矿石 · 至少保留 8 张 · 当前 %d 矿" % app.run.state.ore)
 var return_button: Button=app.button("返回商人货架",func():app.shop_removing_cards=false;app.render())
 return_button.name="ShopRemoveBack"
 app.root_box.add_child(return_button)
 var make_item=func(index: int,dimensions: Vector2)->Control:
  var id: String=cards[index]
  var item=VBoxContainer.new()
  item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  var portrait=CenterContainer.new()
  portrait.add_child(app.make_card(id,dimensions,false,app.run.deck_card_definition(index)))
  item.add_child(portrait)
  var remove=app.button("移除 · 3 矿",func():
   if app.run.shop_remove_card(index):
    app.message="已清除一张牌。"
    if cards.size()<=8: app.shop_removing_cards=false
    app.changed()
   else:
    app.message="需要 3 矿石，且牌组至少保留 8 张。"
    app.render()
  ,not app.run.can_shop_remove_card(index))
  remove.name="ShopRemoveCard%d" % index
  remove.custom_minimum_size.y=44*app.profile.data.settings.text_scale
  remove.add_theme_font_size_override("font_size",20)
  item.add_child(remove)
  return item
 PagedGrid.mount(app,cards,app.shop_remove_page,func(value):app.shop_remove_page=value,make_item)

static func _buy_shop_card(app, index: int, id: String) -> void:
 if app.run.buy_shop_card(index):
  app.message="已购入「%s」。" % Catalog.CARDS[id].name
  app.changed()
 else:
  app.message="矿石不足，或商店已离开。"
  app.render()

static func _buy_shop_pack(app, id: String) -> void:
 if app.run.buy_card_pack(id):
  app.pack_revealed_id=""
  app.pack_page=0
  app.page="pack"
  app.message=""
  app.changed()
 else:
  app.message="当前无法购入，请检查矿石和本幕购买记录。"
  app.render()

static func render_monument(app) -> void:
 app.heading("荒野中的 Boss 纪念碑","本次事件可兑换一张已击败的 Boss · 2 矿")
 app.root_box.add_child(app.button("继续前行",func():app.run.clear_route_destination();app.page="map";app.changed()))
 if app.run.state.monument_event_used:
  app.root_box.add_child(app.label_text("此处的余烬已经熄灭。",25,app.GOLD))
  return
 var pool: Array=app.run.boss_pool()
 if pool.is_empty():app.root_box.add_child(app.label_text("尚未击败 Boss，纪念碑没有可以回应的名字。",25))
 for id in pool:
  app.root_box.add_child(app.button(Catalog.CARDS[id].name+" · 2 矿",func():app.open_monument(id,true),app.run.state.deck.has(id) or app.run.state.ore<2))

static func begin_reward(app, contract: bool) -> void:
 complete(app,{"kind":"reward","contract":contract,"return":"game"},-1)

static func begin_monument(app, id: String, map_event: bool) -> void:
 complete(app,{"kind":"monument","id":id,"map":map_event,"return":"monument" if map_event else "game"},-1)

static func begin_pack_choice(app, index: int) -> void:
 var pending: Dictionary=app.run.pending_card_pack()
 if index<0 or index>=pending.get("candidates",[]).size():return
 complete(app,{"kind":"pack","choice":index,"return":"pack"},-1)

static func complete(app, transaction: Dictionary, replacement_index: int = -1) -> void:
 var success=false
 if transaction.get("kind","")=="pack":success=app.run.claim_pack_card(transaction.choice,replacement_index)
 elif transaction.get("kind","")=="reward":success=app.run.claim_boss(transaction.contract,replacement_index)
 elif transaction.get("kind","")=="monument":
  success=app.run.buy_monument_boss_card(transaction.id,replacement_index) if transaction.map else app.run.equip_boss(transaction.id,replacement_index)
 if success:
  app.page="shop" if transaction.get("kind","")=="pack" else transaction.get("return","game")
  app.message=""
  app.changed()
 else:
  app.message="兑换未完成，请检查矿石、牌组和当前事件。"
  app.page=transaction.get("return","game")
  app.render()
