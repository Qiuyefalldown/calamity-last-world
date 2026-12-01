extends SceneTree

const Catalog=preload("res://scripts/catalog.gd")
const Lore=preload("res://scripts/card_lore.gd")
var failures=0
var checks=0

func _initialize() -> void:
 call_deferred("exercise")

func check(value: bool, detail: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(detail)

func find_label(panel: Node, text: String) -> Label:
 for node in panel.find_children("*","Label",true,false):
  if node.text==text:return node
 return null

func exercise() -> void:
 var app=load("res://main.tscn").instantiate()
 app.save_path="user://lore_gallery_fixture.json"
 root.add_child(app)
 await process_frame
 app.page="gallery"
 app.profile.data.settings.text_scale=1.25
 app.build_theme()
 app.render()
 var before=app.run.state.duplicate(true)
 var titles=[]
 for id in Catalog.CARDS:
  if Catalog.is_legacy_alias(id): continue
  var entry=Lore.get_entry(id)
  var is_temporary_alias: bool = bool(Catalog.CARDS[id].get("temporary", false))
  if is_temporary_alias:
   var source_id: String = str(Catalog.CARDS[id].get("source_id", ""))
   check(not Catalog.is_collectible(id) and Catalog.is_collectible(source_id),id+" retains its temporary source relationship")
  check(Lore.ENTRIES.has(id) and entry.title is String and not entry.title.strip_edges().is_empty(),id+" has its own lore title")
  check(not titles.has(entry.title),id+" has a unique vignette")
  titles.append(entry.title)
  check(entry.body is String and entry.body.strip_edges().length()>=24,id+" has a substantive description")
  app.show_card_details(id)
  for _frame in range(3):await process_frame
  var panel=app.get_node("CardDetails")
  check(panel.find_child("CardDetailTabs",true,false)==null,id+" detail has no separate story page")
  var scroll=panel.find_child("CardDetailScroll",true,false) as ScrollContainer
  var return_button=panel.find_child("CardDetailReturn",true,false) as Button
  var effect=find_label(panel,Catalog.CARDS[id].text)
  var story_title=find_label(panel,"余烬札记 · "+entry.title)
  var story=find_label(panel,entry.body)
  check(scroll!=null and effect!=null and story_title!=null and story!=null,id+" effects and story appear in the same detail")
  if scroll!=null and effect!=null and story_title!=null and story!=null:
   check(scroll.is_ancestor_of(effect) and scroll.is_ancestor_of(story_title) and scroll.is_ancestor_of(story),id+" effects and story share one scrollable page")
   check(effect.get_index()<story_title.get_index() and story_title.get_index()<story.get_index(),id+" story follows the effect text")
  check(return_button!=null and not scroll.is_ancestor_of(return_button),id+" return stays outside the scrolling content")
  if return_button!=null:check(return_button.visible and return_button.size.y>=64,id+" return button stays visible below the scrolling content")
  check(panel.size.x<=app.size.x and panel.size.y<=app.size.y,id+" detail fits the viewport at large text")
  panel.queue_free()
  await process_frame
 check(app.run.state==before,"Reading all stories does not alter the expedition")
 app.show_card_details("calamitas",true)
 await process_frame
 var locked_panel=app.get_node("CardDetails")
 check(find_label(locked_panel,Lore.get_entry("calamitas").body)==null,"Locked Bosses do not reveal their story")
 app.queue_free()
 await process_frame
 print("GALLERY LORE TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)
