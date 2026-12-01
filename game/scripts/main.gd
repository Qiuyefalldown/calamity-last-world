extends Control

const ContentMods=preload("res://scripts/content_mods.gd")
const CardPacks=preload("res://scripts/card_packs.gd")
const Biomes=preload("res://scripts/biome_themes.gd")
const PackScreen=preload("res://scripts/screens/pack_screen.gd")
const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const CardRelations = preload("res://scripts/card_relations.gd")
const CardDefinition = preload("res://scripts/card_data.gd")
const CardScene = preload("res://scenes/card.tscn")
const Profile = preload("res://scripts/profile.gd")
const Art = preload("res://scripts/card_art.gd")
const CardDetailPopup=preload("res://scripts/screens/card_detail_popup.gd")
const Backdrop=preload("res://scripts/table_backdrop.gd")
const UiSkin=preload("res://scripts/ui_skin.gd")
const UiMotion=preload("res://scripts/ui_motion.gd")
const CombatPlayback=preload("res://scripts/combat_playback.gd")
const Fx = preload("res://scripts/fx_layer.gd")
const Audio = preload("res://scripts/audio_manager.gd")
const Cabin = preload("res://scripts/cabin.gd")
const RouteMap=preload("res://scripts/route_map.gd")
const CampScreen=preload("res://scripts/screens/camp_screen.gd")
const RouteScreen=preload("res://scripts/screens/route_screen.gd")
const ForgeScreen=preload("res://scripts/screens/forge_screen.gd")
const RoomScreen=preload("res://scripts/screens/room_screen.gd")
const LabScreen=preload("res://scripts/screens/lab_screen.gd")
const BattleSlot=preload("res://scripts/screens/battle_slot.gd")
const BattleScreen=preload("res://scripts/screens/battle_screen.gd")
const FusionChoicePopup=preload("res://scripts/screens/fusion_choice_popup.gd")
const EndingScreen=preload("res://scripts/screens/ending_screen.gd")
const DeckScreen=preload("res://scripts/screens/deck_screen.gd")
const ArchiveScreen=preload("res://scripts/screens/archive_screen.gd")
const LegacyScreen=preload("res://scripts/screens/legacy_screen.gd")
const StarterScreen=preload("res://scripts/screens/starter_screen.gd")
const StarterDecks=preload("res://scripts/starter_decks.gd")
const GalleryPackScreen=preload("res://scripts/screens/gallery_pack_screen.gd")
const ChangelogScreen=preload("res://scripts/screens/changelog_screen.gd")
const ElementalRules=preload("res://scripts/elemental_rules.gd")
const InheritanceEligibility=preload("res://scripts/inheritance_eligibility.gd")
const MarketScreen=preload("res://scripts/screens/market_screen.gd")
const StellarAltarScreen=preload("res://scripts/screens/stellar_altar_screen.gd")
const DevilContractScreen=preload("res://scripts/screens/devil_contract_screen.gd")
const Records=preload("res://scripts/expedition_records.gd")
const SAVE = "user://last_world_v1.json"
var save_path = SAVE
const GOLD = Color("d7b97d")
const INK = Color("e6dfce")
var run = Run.new()
var selected = -1
var use_gel = false
var mode = "play"
var page = "menu"
var root_box: VBoxContainer
var body_scroll: ScrollContainer
var message = ""
var has_save = false
var profile = Profile.new()
var mod_report: Dictionary={}
var motion: Control
var fx: Control
var audio: Node
var gallery_filter = "全部"
var gallery_package_id = ""
var tarot_gallery_tab = "cards"
var tarot_selected_id = "tarot_fool"
var tarot_gallery_flipped = false
var gallery_query = ""
var enemy_slots = []
var ally_slots = []
var hand_scroll = 0
var return_page = "menu"
var animating = false
var combat_playback: Control
var selected_origin = Vector2.ZERO
var app_backgrounded=false
var resume_music_paused=false
var music_directory="user://music"
var forge_target="blue_slime"
var forge_detail_open=false
var forge_page=0
var pending_inheritance: Array=[]
var pending_inheritance_source: Dictionary={}
var starter_id="classic"
var legacy_page=0
var shop_tab="cards"
var pack_page=0
var pack_revealed_id=""
var ending_intro_run_id=""
var gameplay_frame: Control
var facility_tab="forge"
var facility_return_page="game"
var deck_page=0
var shop_removing_cards=false
var shop_remove_page=0
var battle_gestures: Node
var battle_vitals: Control
var _layout_pending=false
var gesture_mouse_block_until=0
var last_energy=-1
var last_energy_turn=-1

func _ready() -> void:
 if save_path != SAVE:
  profile.path = save_path + ".profile"
  music_directory=save_path+".music"
 mod_report=ContentMods.load_enabled()
 profile.load_profile()
 audio = Audio.new()
 audio.silent=save_path!=SAVE or "--smoke" in OS.get_cmdline_user_args()
 add_child(audio)
 audio.configure(profile.data.settings,profile.data.music)
 fx = Fx.new()
 fx.z_index = 100
 add_child(fx)
 fx.shake_offset_changed.connect(_apply_damage_offset)
 motion=UiMotion.new()
 fx.add_child(motion)
 motion.configure(profile.data.settings.reduced_motion,mod_report.motion)
 build_theme()
 has_save = run.load_from(save_path)
 if not has_save: run.new_run()
 else:persist_progress()
 resized.connect(_schedule_layout)
 render()
 if "--smoke" in OS.get_cmdline_user_args():
  run.new_run(20261028)
  run.start_battle()
  page = "game"
  render()
  await get_tree().process_frame
  await get_tree().process_frame
  get_viewport().get_texture().get_image().save_png("user://smoke.png")
  print("SCREENSHOT: ", ProjectSettings.globalize_path("user://smoke.png"))
  get_tree().quit()

func build_theme() -> void:
 var skin = Theme.new()
 skin.default_font_size = int(25*profile.data.settings.text_scale)
 var font_path = "res://assets/fonts/NotoSansSC.ttf"
 if ResourceLoader.exists(font_path):
  var font = FontVariation.new()
  font.base_font = load(font_path)
  font.variation_opentype = {0x77676874:600}
  font.variation_embolden = 0.45
  skin.default_font = font
  ThemeDB.fallback_font = skin.default_font
 skin.set_color("font_color", "Label", INK)
 for status in ["normal","hover","pressed","disabled","focus"]:
  var style = StyleBoxFlat.new()
  style.bg_color = Color("233659") if status != "pressed" else Color("3a5280")
  if status == "disabled": style.bg_color = Color("172139")
  style.border_color = Color("7b8db7") if status != "focus" else GOLD
  style.set_border_width_all(2)
  style.set_corner_radius_all(2)
  style.content_margin_left = 14
  style.content_margin_right = 14
  style.content_margin_top = 10
  style.content_margin_bottom = 10
  skin.set_stylebox(status, "Button", style)
 skin.set_color("font_color", "Button", INK)
 skin.set_color("font_disabled_color", "Button", Color("5d6b73"))
 skin.set_constant("outline_size","Label",2)
 skin.set_color("font_outline_color","Label",Color("10172b"))
 theme = skin

func label_text(text: String, font_size: int = 25, tint: Color = INK) -> Label:
 var label = Label.new()
 label.text = text
 label.add_theme_font_size_override("font_size", int(font_size*profile.data.settings.text_scale))
 label.add_theme_color_override("font_color", tint)
 label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 return label

func heading(text: String, subtitle: String = "") -> void:
 root_box.add_child(label_text(text, 32 if is_play_screen() else 35, GOLD))
 if subtitle != "": root_box.add_child(label_text(subtitle, 21 if is_play_screen() else 22, Color("9babae")))

func button(text: String, action: Callable, disabled: bool = false) -> Button:
 var result = Button.new()
 result.text = text
 result.custom_minimum_size.y = 76 if is_play_screen() else 88
 result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 result.disabled = disabled
 if is_instance_valid(motion):motion.bind_button(result)
 result.pressed.connect(action)
 result.pressed.connect(func(): audio.click())
 return result

func is_play_screen() -> bool:
 return page in ["game","map","forge","room","lab","deck","inherit","starter","shop","monument","stellar_altar","devil_contract","pack"]

func _schedule_layout() -> void:
 if not is_node_ready() or _layout_pending:return
 _layout_pending=true
 call_deferred("_rebuild_layout")

func _rebuild_layout() -> void:
 _layout_pending=false
 if is_inside_tree():render()

func show_info(title: String, text: String) -> void:
 # Bounded custom content avoids native dialog label overflow on narrow phones.
 var popup=PopupPanel.new()
 popup.name="InformationPopup"
 popup.add_theme_stylebox_override("panel",pixel_style(Color("16233d"),GOLD))
 add_child(popup)
 var frame=Control.new()
 var dimensions=Vector2(minf(620,size.x-64),minf(840,size.y-100))
 frame.custom_minimum_size=dimensions
 popup.add_child(frame)
 var content=VBoxContainer.new()
 content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 content.offset_left=20;content.offset_right=-20
 content.offset_top=20;content.offset_bottom=-20
 frame.add_child(content)
 content.add_child(label_text(title,29,GOLD))
 var scroll=ScrollContainer.new()
 scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
 content.add_child(scroll)
 var text_label=label_text(text,24)
 text_label.custom_minimum_size.x=dimensions.x-60
 scroll.add_child(text_label)
 content.add_child(button("知道了",popup.queue_free))
 popup.popup_centered(Vector2i(dimensions))

func row() -> HBoxContainer:
 var result = HBoxContainer.new()
 result.add_theme_constant_override("separation", 10)
 root_box.add_child(result)
 return result

func render() -> void:
 _cancel_combat_playback()
 battle_vitals=null
 if is_instance_valid(fx):fx.clear_feedback()
 if is_instance_valid(battle_gestures):
  battle_gestures.prepare_for_render()
  if page!="game" or run.state.phase!="battle":
   battle_gestures.cancel_current()
   battle_gestures.get_parent().remove_child(battle_gestures)
   battle_gestures.queue_free()
   battle_gestures=null
 for node in get_children():
  if node == fx or node == audio: continue
  remove_child(node)
  node.queue_free()
 var backdrop = Backdrop.new()
 backdrop.theme_definition=Biomes.for_location(run.state,page)
 if page=="pack" and not run.pending_card_pack().is_empty():
  var pack_config=CardPacks.catalog(run.pending_card_pack().pack_id)
  backdrop.theme_definition=Biomes.get_theme(pack_config.get("biome",Biomes.for_stage(run.state.stage).get("id","grassland")))
  backdrop.theme_definition["region_mode"]="battle"
 UiSkin.apply_palette(theme,backdrop.theme_definition,profile.data.settings.high_contrast)
 backdrop.region_mode=backdrop.theme_definition.get("region_mode","camp")
 motion.accent=Color(str(backdrop.theme_definition.get("palette",{}).get("accent","d7b97d")))
 backdrop.high_contrast=profile.data.settings.high_contrast
 backdrop.hardmode=run.state.get("flags",{}).get("hardmode",false)
 backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
 add_child(backdrop)
 move_child(backdrop,0)
 var margin = MarginContainer.new()
 gameplay_frame=margin
 margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for edge in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_" + edge, 16)
 if OS.has_feature("android"):
  var safe=DisplayServer.get_display_safe_area()
  var window_size=DisplayServer.window_get_size()
  if window_size.x>0 and window_size.y>0 and safe.has_area():
   var pixels_to_ui=size/Vector2(window_size)
   margin.add_theme_constant_override("margin_top",maxi(16,ceili(safe.position.y*pixels_to_ui.y)))
   margin.add_theme_constant_override("margin_bottom",maxi(16,ceili(maxi(0,window_size.y-safe.end.y)*pixels_to_ui.y)))
 add_child(margin)
 body_scroll = ScrollContainer.new()
 body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
 body_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED if is_play_screen() else ScrollContainer.SCROLL_MODE_AUTO
 body_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 body_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
 margin.add_child(body_scroll)
 root_box = VBoxContainer.new()
 root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 if is_play_screen():root_box.size_flags_vertical=Control.SIZE_EXPAND_FILL
 root_box.add_theme_constant_override("separation", 10 if is_play_screen() else 14)
 body_scroll.add_child(root_box)
 match page:
  "menu": render_menu()
  "rules": render_rules()
  "deck": render_deck()
  "gallery": render_gallery()
  "changelog": ChangelogScreen.render(self)
  "settings": render_settings()
  "music": render_music()
  "archive":ArchiveScreen.render(self)
  "inherit":LegacyScreen.render(self)
  "starter":StarterScreen.render(self)
  "shop":MarketScreen.render_shop(self)
  "monument":MarketScreen.render_monument(self)
  "stellar_altar":StellarAltarScreen.render(self)
  "devil_contract":DevilContractScreen.render(self)
  "pack":PackScreen.render(self)
  "map":render_route()
  "forge":render_forge()
  "room":render_room()
  "lab":render_lab()
  _: render_game()
 fx.reduced = profile.data.settings.reduced_motion
 motion.configure(profile.data.settings.reduced_motion)
 var page_key=page+":"+str(run.state.get("phase",""))+":"+str(run.state.get("stage",0))
 motion.enter_page(root_box,page_key)
 if page=="menu":_mount_changelog_entry()
 var track = "ambient"
 if page == "game" and run.state.phase == "battle": track = run.state.battle.boss_id if run.state.battle.boss else "battle"
 audio.play_scene(track)

func render_menu() -> void:
 root_box.add_child(label_text("CALAMITY / LAST WORLD", 20, Color("829298")))
 heading("灾厄\n最后一张世界", "一张牌，是战利品，也可能是一个名字。")
 var art = Cabin.new()
 art.reduced=profile.data.settings.reduced_motion
 root_box.add_child(art)
 root_box.add_child(label_text("木屋里的人替你拉开椅子。\n「这一次，你打算带谁离开？」", 29))
 if has_save:
  root_box.add_child(button("继续 · " + str(mini(run.state.stage + 1,8)) + " / 8", continue_game))
 root_box.add_child(button("开始新的远征", confirm_new if has_save else new_game))
 var navigation = row()
 navigation.add_child(button("卡牌展览馆", func(): return_page="menu"; page="gallery"; render()))
 navigation.add_child(button("设置", func(): return_page="menu"; page="settings"; render()))
 root_box.add_child(button("远征档案",func():page="archive";render()))
 root_box.add_child(button("规则与操作", func(): return_page="menu"; page = "rules"; render()))
 root_box.add_child(label_text("开发试玩版 · 安卓竖屏 · 自动保存\n非官方同人项目 · 卡牌规则为原创改编。", 20, Color("859297")))

func _mount_changelog_entry() -> void:
 var entry := Button.new()
 entry.name = "ChangelogEntry"
 entry.text = "i"
 entry.tooltip_text = "更新日志"
 entry.custom_minimum_size = Vector2(52, 52)
 entry.size = Vector2(52, 52)
 entry.position = Vector2(
  gameplay_frame.get_theme_constant("margin_left"),
  size.y - gameplay_frame.get_theme_constant("margin_bottom") - 52
 )
 entry.z_index = 200
 entry.add_theme_font_size_override("font_size", 26)
 var entry_states={
  "normal":Color("263640"),
  "hover":Color("34464d"),
  "pressed":Color("19263e"),
  "disabled":Color("232d34"),
  "focus":Color("263640"),
 }
 for state in entry_states:
  var style=pixel_style(entry_states[state],GOLD)
  style.set_content_margin_all(4)
  entry.add_theme_stylebox_override(state,style)
 entry.pressed.connect(func(): return_page="menu"; page="changelog"; render())
 entry.pressed.connect(func(): audio.click())
 add_child(entry)

func confirm_new() -> void:
 var dialog = ConfirmationDialog.new()
 dialog.title = "重新开始"
 dialog.dialog_text = "这会替换当前远征存档。已进行的远征无法恢复。"
 dialog.ok_button_text = "开始新远征"
 dialog.cancel_button_text = "返回"
 dialog.confirmed.connect(new_game)
 add_child(dialog)
 dialog.popup_centered(Vector2i(560, 240))

func continue_game() -> void:
 page="game"
 if run.state.phase=="camp":
  if not run.pending_card_pack().is_empty():page="pack";render();return
  var destination=run.route_destination()
  if destination in ["forge","lab","monument","stellar_altar","devil_contract","shop"]:
   page=destination
   if destination in ["forge","lab","stellar_altar","devil_contract"]:facility_return_page="map"
 render()

func new_game() -> void:
 if has_save:
  if InheritanceEligibility.eligible_state(run.state):
   pending_inheritance_source=run.state.duplicate(true)
   pending_inheritance=run.Inheritance.snapshot(pending_inheritance_source)
  else:
   pending_inheritance_source={}
   pending_inheritance=[]
 else:
  pending_inheritance_source=profile.inheritance_source()
  pending_inheritance=pending_inheritance_source.get("inheritance", []).duplicate(true) if not pending_inheritance_source.is_empty() else []
 legacy_page=0
 starter_id="classic"
 page="starter"
 render()

func choose_starter(id: String) -> bool:
 if not StarterDecks.has_deck(id):
  return false
 starter_id = id
 if not pending_inheritance.is_empty():
  page = "inherit"
  render()
  return true
 return start_new_run("")

func start_new_run(inherited_id: String, selected_starter_id: String = "") -> bool:
 var selected_id: String = starter_id if selected_starter_id.is_empty() else selected_starter_id
 if not StarterDecks.has_deck(selected_id):
  return false
 if not inherited_id.is_empty():
  var inheritance_available := false
  for option in pending_inheritance:
   if str(option.get("id", "")) == inherited_id:
    inheritance_available = true
    break
  if not inheritance_available:
   return false
 var candidate = Run.new()
 if not candidate.new_run(0, selected_id):
  return false
 if not inherited_id.is_empty() and not candidate.inherit_card(pending_inheritance, inherited_id, pending_inheritance_source):
  return false
 if has_save:
  profile.record_run(run.state)
  profile.archive_run(run.state,run.state.phase!="ending")
  profile.save()
 run = candidate
 shop_removing_cards=false
 shop_remove_page=0
 pending_inheritance=[]
 pending_inheritance_source={}
 starter_id=selected_id
 message=""
 page = "game"
 selected = -1
 changed()
 return true

func _process(delta: float) -> void:
 if not has_save or app_backgrounded or run.state.get("phase","")=="ending":return
 if page in ["game","map","forge","lab","room","deck","shop","monument","stellar_altar","devil_contract","pack"]:
  Records.add_seconds(run.state,minf(delta,1.0))

func open_monument(id: String, map_event: bool) -> void:
 MarketScreen.begin_monument(self,id,map_event)

func changed() -> void:
 persist_progress()
 selected=-1
 render()

func render_game() -> void:
 var s=run.state
 var navigation=row()
 for item in [["规则","rules"],["牌组","deck"],["菜单","menu"]]:
  var nav=button(item[0],func():return_page="game";page=item[1];render())
  nav.custom_minimum_size.y=60
  navigation.add_child(nav)
 if s.phase!="battle":
  last_energy=-1
  last_energy_turn=-1
  hand_scroll=0
  root_box.add_child(label_text("生命 %d/%d   矿石 %d   住处 %d   证据 %d/3" % [s.hp,s.max_hp,s.ore,s.homes,s.evidence],22))
  if message!="":root_box.add_child(label_text(message,22,Color("edc696")))
 match s.phase:
  "camp":render_camp()
  "battle":render_battle()
  "boss_reward":render_reward()
  "card_reward":render_card_reward()
  "ending":render_ending()

func render_camp() -> void:
 CampScreen.render(self)
func confirm_leave() -> void:
 var dialog = ConfirmationDialog.new()
 dialog.title = "旅人离席"
 dialog.dialog_text = "现在离开将结束本次远征，仍在牌中的同伴不会被解救。"
 dialog.ok_button_text = "离开木屋"
 dialog.cancel_button_text = "继续远征"
 dialog.confirmed.connect(func(): run.camp_action("leave"); changed())
 add_child(dialog)
 dialog.popup_centered(Vector2i(560, 240))

func render_route() -> void:
 RouteScreen.render(self)
func render_forge() -> void:
 ForgeScreen.render(self)
func render_room() -> void:
 RoomScreen.render(self)
func render_lab() -> void:
 LabScreen.render(self)
func confirm_experiment() -> void:
 LabScreen.confirm_experiment(self)
func render_battle() -> void:
 BattleScreen.render(self)

func open_fusion_choices(lane: int) -> void:
 if page!="game" or run.state.phase!="battle" or lane<0 or lane>=run.battle_lane_count(): return
 var snapshot: Dictionary=run.fusion_lane_snapshot(lane)
 if bool(snapshot.get("choice_required",false)):
  FusionChoicePopup.show_popup(self,lane,snapshot.get("candidates",[]))

func slot_button(data, lane: int, enemy: bool) -> Button:
 var stack_snapshot: Dictionary = run.fusion_lane_snapshot(lane) if not enemy else {}
 return BattleSlot.create(self,data,lane,enemy,{},stack_snapshot)

func choose_lane(lane: int, enemy: bool) -> bool:
 if animating or page!="game" or run.state.phase!="battle" or lane<0 or lane>=run.battle_lane_count():return false
 message=""
 if mode=="capture" and enemy:
  var point=enemy_slots[lane].get_global_rect().get_center()
  if not run.capture(lane):
   message="无法收编：检查目标生命、行动点和本场次数。"
   render()
   return false
  fx.burst(point,Color("9aefb3"),"capture")
  audio.click("capture")
  changed()
  return true
 if mode=="play" and selected>=0 and selected<run.state.battle.hand.size():
  var id=run.state.battle.hand[selected]
  var expected_enemy=Catalog.target_side(id)=="enemy"
  if enemy and not expected_enemy:
   show_card_details(data_at(lane,true).id) if data_at(lane,true)!=null else null
   return false
  if enemy!=expected_enemy:
   message="请选择敌方目标。" if expected_enemy else "请选择我方位置。"
   render()
   return false
  var point=(enemy_slots if enemy else ally_slots)[lane].get_global_rect().get_center()
  if not run.play(selected,lane,use_gel):
   var definition=run.hand_card_definition(selected)
   if run.state.hp<=definition.get("life_cost",0):message="这张战利品牌需要支付 2 生命，当前至少需要 3 生命。"
   elif id=="elemental_heart" and not ElementalRules.can_cast_heart(run):message="元灵之心需要手牌至少腾出六格。"
   elif run.state.battle.energy<definition.cost:message="行动不足：需要 %d，当前只有 %d。" % [definition.cost,run.state.battle.energy]
   elif id=="life_jelly" and not run.state.battle.hand.has("token_gel"):message="生命凝胶需要额外消耗 1 张凝胶；当前手牌没有可用凝胶。"
   elif id=="battery" and run.state.battle.get("battery_used",false):message="本场已经使用过钨钢电池。"
   elif Catalog.target_side(id)=="empty":message="该位置已有单位，请选择我方空位。"
   elif Catalog.target_side(id)=="ally":message="请选择一个我方单位返回手牌。"
   else:message="请选择一个有效目标。"
   render()
   return false
  fx.cast(selected_origin,point,Catalog.CARDS[id].get("effect",""),Color(Catalog.CARDS[id].color))
  selected=-1
  use_gel=false
  audio.click("play")
  present_battle_action()
  return true
 if data_at(lane,enemy)!=null:show_card_details(data_at(lane,enemy).id)
 return false

func data_at(lane: int, enemy: bool):
 return run.state.battle.enemy[lane] if enemy else run.state.battle.board[lane]

func render_reward() -> void:
 var id = run.state.battle.boss_id
 var d = Catalog.card(id)
 heading("胜利 · 一个新的名字", d.name + " 已解锁并进入 Boss 专属卡池。")
 root_box.add_child(label_text("%d 费 · %d 攻 / %d 血\n%s" % [d.cost,d.atk,d.hp,d.text],29))
 root_box.add_child(label_text("契约形态费用 -1、攻击 -1，适合灵活调度；战利品形态攻击 +1，召唤额外支付 2 生命，且不能因此死亡。原有能力都保留。",26))
 var previews=row()
 for form in ["contract","trophy"]:
  var definition=run.card_definition(id,form)
  var column=VBoxContainer.new()
  column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  var portrait=CenterContainer.new()
  portrait.add_child(make_card(id,Vector2(180,254),false,definition))
  column.add_child(portrait)
  column.add_child(label_text(definition.form,24,GOLD))
  previews.add_child(column)
 if run.state.deck.has(id):
  root_box.add_child(label_text("牌组已持有这位 Boss：领取奖励会更新现有卡牌的形态。",24,GOLD))
 root_box.add_child(button("建立契约 · 获得卡牌，恢复 4 生命", func():MarketScreen.begin_reward(self,true)))
 root_box.add_child(button("铸成战利品 · 获得卡牌，额外 3 矿", func():MarketScreen.begin_reward(self,false)))

func render_ending() -> void:
 EndingScreen.render(self)

func render_deck() -> void:
 DeckScreen.render(self)

func render_rules() -> void:
 heading("木屋里的规则", "所有收编条件公开；满足条件后必定成功。")
 root_box.add_child(button("返回", func(): page=return_page; render()))
 var rules = [
  "远征起始生命为 20，普通战斗敌方生命为 25。战场采用四列对位，点选手牌后点我方空位召唤。结束回合后我方先攻击，敌方后攻击。普通战中空列会直接伤及敌方生命。",
  "首回合行动上限为 2；之后每回合上限 +1 并补满。友方蓄能等效果仍可提高行动上限。起手抽 4 张，之后每回合抽 1 张；手牌上限 8。弃牌耗尽后重新洗入。",
  "收编：花费 2 行动，选择剩余生命不超过最大生命一半的敌方单位，每场一次。收编的牌在下一场加入牌组，不会立刻回手。",
  "每回合可以免费交换两个我方位置一次，包括空位。敌方增援会逐列预告。Boss 实体卡与敌方生命条共享该卡基础生命的两倍，只有伤害 Boss 卡才会削减生命条。",
  "玩家每受到 1 点伤害积累 1 点怒气，6 点可发动扫场。Boss 战每个无伤回合积累 1 点肾上腺素，3 点可换取行动资源和抽牌，受伤清空。",
	"Boss 卡池：只包含本次远征已击败的 Boss，首胜后立即选择契约或战利品并获卡。永久牌组没有数量上限；Boss 卡同名不重复。",
  "Boss 形态：契约费用 -1、攻击 -1；战利品攻击 +1，召唤额外支付 2 生命且不能因此死亡。生命支付不算受伤，不触发怒气或打断无伤积累。",
  "远征：普通战可获得材料和收编对象；Boss 战推进八幕故事。战斗从第 10 回合开始出现递增侵蚀，防止无限拖延。",
	"史莱姆融合：把材料拖到我方场上的单位上临时叠放；手牌材料按自身费用支付。配方齐全时产物直接留在该列，不另收费。逐张拖回手牌可取消并返还本次已付行动点；结束回合未齐的材料自动回手，不返行动点。叠放材料会预留回手位，暂存期间不攻击。融合产物衍生物离场后若返回手牌会消失，不会加入永久牌组。",
  "凝胶：凝胶可作为融合材料，或强化指定法术；生命凝胶必须消耗 1 张凝胶恢复 3 点生命。",
  "建屋、调查日志、契约、战利品及终局停战会影响结局。最后一位 Boss 剩余生命不超过 10 时，会出现一次停战选择，继续攻击可能错过它。",
  "自动保存：每次有效操作后保存，可从菜单继续。本版本离线运行，无需账号。开发阶段请保留旧存档备份。"
 ]
 for text in rules: root_box.add_child(label_text(text+"\n",26))

func pixel_style(fill: Color, border: Color) -> StyleBoxFlat:
 var style=StyleBoxFlat.new()
 style.bg_color=fill
 style.border_color=border
 style.set_border_width_all(2)
 style.set_corner_radius_all(2)
 return style

func finish_turn() -> void:
 if animating or page!="game" or run.state.phase!="battle": return
 animating=true
 var playback: Control
 if not profile.data.settings.reduced_motion:
  playback=CombatPlayback.new()
  fx.add_child(playback)
  playback.configure(self,ally_slots,enemy_slots)
  combat_playback=playback
  playback.impact.connect(_combat_impact)
  playback.owner_hit.connect(_combat_owner_hit)
 if not run.end_turn():
  _cancel_combat_playback()
  animating=false
  return
 persist_progress()
 var shown_damage=0
 if is_instance_valid(playback):
  fx.mouse_filter=Control.MOUSE_FILTER_STOP
  var sequence=run.attack_sequence()
  for event in sequence:shown_damage+=int(event.player_damage)
  playback.start(sequence)
  if not playback.completed:await playback.finished
  if combat_playback!=playback:
   playback.queue_free()
   return
  combat_playback=null
  playback.queue_free()
 animating=false
 fx.mouse_filter=Control.MOUSE_FILTER_IGNORE
 changed()
 var remaining_damage=maxi(0,run.last_player_damage-shown_damage)
 if remaining_damage>0:
  audio.click("hit")
  _player_hit_feedback(remaining_damage)

func present_battle_action() -> bool:
 var sequence: Array = run.action_sequence()
 if sequence.is_empty():
  changed()
  return false
 persist_progress()
 if profile.data.settings.reduced_motion:
  var damage := 0
  for event in sequence: damage += int(event.get("player_damage", 0))
  changed()
  if damage > 0: _combat_owner_hit(damage)
  return false
 var playback: Control = CombatPlayback.new()
 fx.add_child(playback)
 playback.configure(self,ally_slots,enemy_slots)
 playback.impact.connect(_combat_impact)
 playback.owner_hit.connect(_combat_owner_hit)
 combat_playback=playback
 animating=true
 fx.mouse_filter=Control.MOUSE_FILTER_STOP
 playback.finished.connect(func(): call_deferred("_finish_action_playback",playback))
 playback.start(sequence)
 return true

func _finish_action_playback(playback: Control) -> void:
 if combat_playback != playback:
  if is_instance_valid(playback):playback.queue_free()
  return
 combat_playback=null
 animating=false
 fx.mouse_filter=Control.MOUSE_FILTER_IGNORE
 playback.queue_free()
 changed()

func _combat_impact(event: Dictionary, point: Vector2) -> void:
 fx.burst(point,Color(event.source_unit.color),"hit")
 audio.click("hit")
 _player_hit_feedback(int(event.player_damage))

func _combat_owner_hit(amount: int) -> void:
 audio.click("hit")
 _player_hit_feedback(amount)

func _player_hit_feedback(amount: int) -> void:
 if amount<=0:return
 fx.player_hurt(amount)
 if profile.data.settings.haptics and OS.has_feature("android"):Input.vibrate_handheld(35)

func _cancel_combat_playback() -> void:
 if not is_instance_valid(combat_playback):return
 var active=combat_playback
 combat_playback=null
 animating=false
 fx.mouse_filter=Control.MOUSE_FILTER_IGNORE
 active.cancel()

func _apply_damage_offset(offset: Vector2) -> void:
 if is_instance_valid(gameplay_frame) and page=="game":gameplay_frame.position=offset

func make_card(id: String, dimensions: Vector2 = Vector2(200,282), locked: bool = false, definition: Dictionary = {}) -> Control:
 var view=CardScene.instantiate()
 var data=CardDefinition.new()
 data.definition=Catalog.card(id) if definition.is_empty() else definition
 data.card_scene=CardScene
 view.set_card_data(data)
 view.set_auto_position_enabled(false)
 view.custom_minimum_size=dimensions
 view.size=dimensions
 view.locked=locked
 view.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
 return view

func render_gallery() -> void:
 profile.record_run(run.state)
 if gallery_filter=="卡牌包" and not gallery_package_id.is_empty():
  GalleryPackScreen.render_package(self,gallery_package_id)
  return
 var collectible_total = 0
 var collectible_owned = 0
 for id in Catalog.CARDS:
  if not Catalog.is_collectible(id): continue
  collectible_total += 1
  if profile.data.owned.has(id): collectible_owned += 1
 heading("卡牌展览馆", "可收集卡牌 %d / %d  ·  已击败 Boss %d / 8" % [collectible_owned,collectible_total,profile.data.bosses.size()])
 root_box.add_child(label_text("图鉴记录跨远征保留。继承卡单独携带；Boss 卡池仍只记录本局击败的首领。",22,Color("9fafd0")))
 root_box.add_child(button("返回",func(): page=return_page;render()))
 var filters=row()
 for item in _gallery_filters():
   filters.add_child(button(item+(" ●" if gallery_filter==item else ""),func():
    gallery_filter=item
    if item!="卡牌包":
     gallery_package_id=""
    render()))
 if gallery_filter=="卡牌包":
  GalleryPackScreen.render_directory(self)
  return
 var search=LineEdit.new()
 search.placeholder_text="搜索卡名或能力，例如：毒、收编、护甲"
 search.text=gallery_query
 search.custom_minimum_size.y=88
 root_box.add_child(search)
 var grid=GridContainer.new()
 grid.columns=3
 grid.add_theme_constant_override("h_separation",12)
 grid.add_theme_constant_override("v_separation",20)
 root_box.add_child(grid)
 search.text_changed.connect(func(value):gallery_query=value;fill_gallery(grid))
 fill_gallery(grid)
 heading("结局陈列架", "已发现 %d 种结局" % profile.data.endings.size())
 if profile.data.endings.is_empty(): root_box.add_child(label_text("这里还没有远征留下的纪念。",23))
 for title in profile.data.endings: root_box.add_child(label_text("◆  "+title,25,GOLD))

func fill_gallery(grid: GridContainer) -> void:
 for child in grid.get_children(): grid.remove_child(child);child.queue_free()
 var count=0
 for id in Catalog.CARDS:
  if Catalog.is_legacy_alias(id) or CardRelations.is_grouped_derivative(id): continue
  var d=Catalog.card(id)
  var owned=profile.data.owned.has(id)
  if gallery_filter=="已收集" and not owned: continue
  if gallery_filter=="Boss" and not d.get("boss",false): continue
  if gallery_filter=="法术" and Catalog.family(id)!="法术": continue
  if gallery_query!="" and not (d.name+d.text+CardTraits.display(d)).contains(gallery_query): continue
  var locked=Catalog.requires_boss_defeat(id) and not profile.data.bosses.has(id)
  var item=VBoxContainer.new()
  var view=make_card(id,Vector2(206,290),locked)
  item.add_child(view)
  var tap={"down":false,"point":Vector2.ZERO,"scroll":0}
  view.gui_input.connect(func(event):
   if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
    if event.pressed:
     tap.down=true
     tap.point=view.get_global_mouse_position()
     tap.scroll=body_scroll.scroll_vertical
    else:
     var open_card=tap.down and tap.point.distance_to(view.get_global_mouse_position())<18 and abs(body_scroll.scroll_vertical-tap.scroll)<12
     tap.down=false
     if open_card:show_card_details(id,locked))
  var badge=label_text("已击败" if d.get("boss",false) and not locked else "未击败" if locked else "已收集" if owned else "未收集",20,Color("a9c69a") if owned else Color("9da9c1"))
  badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  item.add_child(badge)
  grid.add_child(item)
  count+=1
 if count==0: grid.add_child(label_text("没有符合筛选条件的卡牌。",25))

func _gallery_filters() -> Array[String]:
  var result: Array[String] = ["全部", "已收集", "Boss", "法术", "卡牌包"]
  if not gallery_filter in result:
   gallery_filter = "全部"
  return result

func show_card_details(id: String, locked: bool = false, preview_form: String = "") -> void:
 CardDetailPopup.show_card(self,id,locked,preview_form)

func render_card_reward() -> void:
 heading("远征发现", "选择一张卡牌加入牌组；或收起材料，获得 1 矿石。")
 for id in run.state.rewards:
  var d=Catalog.card(id)
  var panel=HBoxContainer.new()
  panel.add_theme_constant_override("separation",20)
  panel.add_child(make_card(id,Vector2(155,219)))
  var description=VBoxContainer.new()
  description.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  description.add_child(label_text(d.name,28,GOLD))
  description.add_child(label_text(d.text,24))
  description.add_child(button("带走这张牌",func():run.claim_card(id);changed()))
  panel.add_child(description)
  root_box.add_child(panel)
 root_box.add_child(button("收起材料 · +1 矿石",func():run.claim_card();changed()))

func setting_toggle(title: String, key: String) -> void:
 var toggle=CheckButton.new()
 toggle.text=title
 toggle.button_pressed=profile.data.settings[key]
 toggle.custom_minimum_size.y=88
 toggle.toggled.connect(func(value):profile.data.settings[key]=value;profile.save();audio.configure(profile.data.settings,profile.data.music);fx.reduced=profile.data.settings.reduced_motion;motion.configure(profile.data.settings.reduced_motion))
 root_box.add_child(toggle)

func setting_slider(title: String, key: String, minimum: float, maximum: float, step: float) -> void:
 var caption=label_text(title+"  "+str(roundi(profile.data.settings[key]*100))+"%",25)
 root_box.add_child(caption)
 var slider=HSlider.new()
 slider.min_value=minimum;slider.max_value=maximum;slider.step=step
 slider.value=profile.data.settings[key]
 slider.custom_minimum_size.y=80
 slider.value_changed.connect(func(value):
  profile.data.settings[key]=value
  caption.text=title+"  "+str(roundi(value*100))+"%"
  profile.save()
  audio.configure(profile.data.settings,profile.data.music))
 root_box.add_child(slider)

func render_settings() -> void:
 heading("设置", "设置与图鉴独立保存，开始新远征不会清空。")
 root_box.add_child(button("保存并返回",func():build_theme();page=return_page;render()))
 heading("声音")
 setting_slider("音乐音量","music",0,1,0.05)
 setting_slider("音效音量","sfx",0,1,0.05)
 root_box.add_child(button("试听界面音效",func():audio.click("capture")))
 root_box.add_child(button("灾厄原曲 · 音乐管理",func():page="music";render()))
 heading("显示与操作")
 setting_slider("界面字号（返回后应用）","text_scale",0.9,1.25,0.05)
 setting_toggle("减少动态效果","reduced_motion")
 setting_toggle("高对比背景（返回后应用）","high_contrast")
 setting_toggle("受击震动（安卓）","haptics")
 root_box.add_child(button("恢复默认设置",func():profile.data.settings=Profile.new().data.settings.duplicate();profile.save();audio.configure(profile.data.settings,profile.data.music);build_theme();render()))
 heading("内容 Mod")
 root_box.add_child(label_text("已加载 %d 个内容包" % mod_report.get("loaded",[]).size(),23))
 root_box.add_child(button("Mod 配置说明",func():show_info("内容 Mod","可扩展主题、阶段主题、卡包内容和界面动画参数。配置放在 game/mods/<名称>/mod.json 或 user://mods/<名称>/mod.json，重启后加载。完整示例见项目 docs/内容Mod接口.md。")))
 if not mod_report.get("errors",[]).is_empty():root_box.add_child(label_text("\n".join(mod_report.errors),20,Color("e3b5a0")))
 heading("关于")
 var game_version := str(ProjectSettings.get_setting("application/config/version", ""))
 root_box.add_child(label_text("灾厄：最后一张世界\n非官方同人卡牌游戏 · 开发版本 %s\n参考 Wiki 的原作精灵风格；卡牌效果为原创改编。" % game_version,24))
 root_box.add_child(button("查看美术与音乐来源",func():OS.shell_open("https://calamitymod.wiki.gg/")))

func render_music() -> void:
 heading("灾厄原曲", "选择对应场景的本地音乐文件，支持 OGG、MP3、WAV。")
 if message!="":root_box.add_child(label_text(message,23,Color("edc696")))
 root_box.add_child(button("返回设置",func():page="settings";render()))
 root_box.add_child(button("打开灾厄官方音乐页",func():OS.shell_open("https://calamitymod.com/music.html")))
 root_box.add_child(label_text("原曲归各自作曲者所有。这里播放你导入的本地曲目，曲目不会随存档上传。",22,Color("a7b6d0")))
 root_box.add_child(button("暂停 / 继续音乐",func():audio.set_paused(not audio.paused)))
 for key in Audio.TRACKS:
  var track=Audio.TRACKS[key]
  root_box.add_child(label_text(track.name+"\n"+track.suggested+(" · "+track.artist if track.artist!="" else ""),24,GOLD))
  if profile.data.music.has(key): root_box.add_child(label_text("自选曲目："+str(profile.data.music[key]).get_file(),20))
  elif Audio.BUILTIN_TRACKS.has(key):root_box.add_child(label_text("已内置原曲 · 可离线播放",21,Color("a5c9a6")))
  else:root_box.add_child(label_text("尚无独立曲目，战斗时沿用探索音乐。",21))
  var controls=row()
  controls.add_child(button("选择原曲",func():choose_music_file(key)))
  controls.add_child(button("试听",func():audio.current="";audio.play_scene(key),not audio.tracks.has(key)))
  controls.add_child(button("恢复内置",func():profile.data.music.erase(key);profile.save();audio.current="";audio.configure(profile.data.settings,profile.data.music);render(),not profile.data.music.has(key)))

func choose_music_file(key: String) -> void:
 var dialog=FileDialog.new()
 dialog.title="选择本地音乐"
 dialog.access=FileDialog.ACCESS_FILESYSTEM
 dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
 dialog.filters=PackedStringArray(["*.ogg,*.mp3,*.wav ; 音频文件"])
 dialog.use_native_dialog=true
 dialog.file_selected.connect(func(path):
  import_music(key,path)
  dialog.queue_free()
  render())
 add_child(dialog)
 dialog.popup_centered_ratio(0.85)

func import_music(key: String, path: String) -> bool:
 if not Audio.TRACKS.has(key):return false
 var extension=path.get_extension().to_lower()
 if not extension in ["ogg","mp3","wav"]:
  message="请选择 OGG、MP3 或 WAV 音频。"
  return false
 if Audio.load_audio(path)==null:
  message="无法解码该音频，请选择有效的 OGG、MP3 或 WAV 文件。"
  return false
 var bytes=FileAccess.get_file_as_bytes(path)
 if bytes.is_empty():message="无法读取该音乐文件。";return false
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(music_directory))
 var destination=music_directory+"/"+key+"."+extension
 var temporary=destination+".tmp"
 var file=FileAccess.open(temporary,FileAccess.WRITE)
 if file==null:message="无法保存该音乐文件。";return false
 file.store_buffer(bytes);file.flush();file.close()
 if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(destination))!=OK:
  message="无法完成音乐导入，请稍后重试。"
  return false
 profile.data.music[key]=destination
 if not profile.save():message="音乐已复制，但设置保存失败，请稍后重试。";return false
 audio.configure(profile.data.settings,profile.data.music)
 audio.current=""
 message="已为「%s」导入原曲。" % Audio.TRACKS[key].name
 return true

func persist_progress() -> bool:
 if run.state.is_empty():return false
 has_save=run.save_to(save_path)
 profile.record_run(run.state)
 var profile_saved=profile.save()
 if not has_save or not profile_saved:message="保存未完成，请保留游戏并稍后重试。"
 return has_save and profile_saved

func _notification(what: int) -> void:
 if not is_node_ready():return
 if what==NOTIFICATION_APPLICATION_PAUSED:
  if app_backgrounded:return
  if is_instance_valid(battle_gestures):battle_gestures.cancel_current()
  app_backgrounded=true
  resume_music_paused=audio.paused
  audio.set_paused(true)
  persist_progress()
 elif what==NOTIFICATION_APPLICATION_RESUMED:
  if not app_backgrounded:return
  app_backgrounded=false
  audio.set_paused(resume_music_paused)
 elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
  persist_progress()
  match page:
   "music":page="settings"
   "forge","lab","stellar_altar","devil_contract":
    page=facility_return_page
    facility_return_page="game"
   "map","room":page="game"
   "pack":page="shop"
   "shop":
    if not run.pending_card_pack().is_empty():page="pack"
    else:run.clear_route_destination();page="game"
   "monument":
    run.clear_route_destination()
    page="game"
   "archive","inherit":page="menu"
   "gallery","settings","rules","changelog":page=return_page
   _:page="menu"
  render()







