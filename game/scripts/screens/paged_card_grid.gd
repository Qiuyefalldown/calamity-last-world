class_name PagedCardGrid
extends VBoxContainer
## Shared fixed-screen pagination. The card area cannot enlarge the pinned footer.
## Page capacity comes from allocated space and a themed sample cell's real minimum size.

const CARD_ASPECT=282.0/200.0
var app
var items: Array=[]
var page=0
var capacity=0
var anchor_index=-1
var initial_page=0
var initializing=true
var stable_frames=0
var observed_size=Vector2(-1,-1)
var page_setter: Callable
var item_builder: Callable
var horizontal_gap=12
var vertical_gap=12
var area: Control
var grid: GridContainer
var previous_button: Button
var next_button: Button
var counter: Label
var dimensions=Vector2.ZERO
var refresh_pending=false
var last_area_size=Vector2.ZERO
var last_text_scale=-1.0

static func mount(owner,values: Array,initial_page: int,set_page: Callable,build_item: Callable,h_gap: int=12,v_gap: int=12) -> void:
 var layout=PagedCardGrid.new()
 layout.app=owner
 layout.items=values
 layout.page=maxi(0,initial_page)
 layout.initial_page=layout.page
 layout.page_setter=set_page
 layout.item_builder=build_item
 layout.horizontal_gap=h_gap
 layout.vertical_gap=v_gap
 layout.name="PagedCards"
 layout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 layout.size_flags_vertical=Control.SIZE_EXPAND_FILL
 owner.root_box.add_child(layout)

func _ready() -> void:
 add_theme_constant_override("separation",10)
 area=Control.new()
 area.name="PagedCardViewport"
 area.size_flags_vertical=Control.SIZE_EXPAND_FILL
 area.clip_contents=true
 add_child(area)
 grid=GridContainer.new()
 grid.name="DeckGrid" if app.page=="deck" else "PagedCardItems"
 grid.add_theme_constant_override("h_separation",horizontal_gap)
 grid.add_theme_constant_override("v_separation",vertical_gap)
 grid.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
 area.add_child(grid)
 var footer=HBoxContainer.new()
 footer.name="PagedCardFooter"
 footer.add_theme_constant_override("separation",10)
 add_child(footer)
 previous_button=app.button("上一页",func():_set_page(page-1),true)
 counter=app.label_text("1 / 1",22,app.GOLD)
 counter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 next_button=app.button("下一页",func():_set_page(page+1),true)
 footer.add_child(previous_button)
 footer.add_child(counter)
 footer.add_child(next_button)
 area.resized.connect(_queue_refresh)
 theme_changed.connect(_queue_refresh)
 _queue_refresh()

func _queue_refresh() -> void:
 if refresh_pending:return
 refresh_pending=true
 call_deferred("_refresh")

func _process(_delta: float) -> void:
 if not initializing or capacity==0:return
 # Container sizes are provisional during mounting. Retain the requested page
 # until geometry settles, rather than anchoring to a temporary one-row grid.
 stable_frames=stable_frames+1 if area.size.is_equal_approx(observed_size) and not refresh_pending else 0
 observed_size=area.size
 if stable_frames>=2:
  initializing=false
  anchor_index=page*capacity
  set_process(false)

func _refresh() -> void:
 refresh_pending=false
 if not is_instance_valid(area) or not is_inside_tree():return
 var available=area.size
 if available.x<=0 or available.y<=0:return
 var text_scale=float(app.profile.data.settings.text_scale)
 if available.is_equal_approx(last_area_size) and is_equal_approx(text_scale,last_text_scale):return
 var desired_width=190.0
 var preferred=Vector2(desired_width,desired_width*CARD_ASPECT)
 var overhead=_measure_overhead(preferred)
 var columns=clampi(floori((available.x+horizontal_gap)/(desired_width*text_scale+overhead.x+horizontal_gap)),1,3)
 var width=minf(desired_width,(available.x-horizontal_gap*(columns-1))/columns-overhead.x)
 width=maxf(1.0,width)
 var height=width*CARD_ASPECT
 var rows=maxi(1,floori((available.y+vertical_gap)/(height+overhead.y+vertical_gap)))
 # On very short views, shrink the card while retaining its aspect ratio.
 if height+overhead.y>available.y:
  height=maxf(1.0,available.y-overhead.y)
  width=height/CARD_ASPECT
 var next_capacity=columns*rows
 page=initial_page if initializing else floori(float(anchor_index)/next_capacity)
 capacity=next_capacity
 dimensions=Vector2(width,height)
 grid.columns=columns
 last_area_size=available
 last_text_scale=text_scale
 page=clampi(page,0,_page_count()-1)
 _rebuild_items()

func _measure_overhead(card_size: Vector2) -> Vector2:
 if items.is_empty():return Vector2.ZERO
 var sample: Control=item_builder.call(0,card_size)
 sample.visible=false
 area.add_child(sample)
 var overhead=sample.get_combined_minimum_size()-card_size
 area.remove_child(sample)
 sample.queue_free()
 return Vector2(maxf(0.0,overhead.x),maxf(0.0,overhead.y))

func _page_count() -> int:
 return maxi(1,ceili(float(items.size())/maxi(1,capacity)))

func _set_page(value: int) -> void:
 var next_page=clampi(value,0,_page_count()-1)
 if next_page==page:return
 page=next_page
 initializing=false
 set_process(false)
 anchor_index=page*capacity
 _rebuild_items()
 if is_instance_valid(app.motion):app.motion.fade_content(grid)

func _rebuild_items() -> void:
 for child in grid.get_children():
  grid.remove_child(child)
  child.queue_free()
 for index in range(page*capacity,mini(items.size(),(page+1)*capacity)):
  grid.add_child(item_builder.call(index,dimensions))
 page_setter.call(page)
 counter.text="%d / %d" % [page+1,_page_count()]
 previous_button.disabled=page<=0
 next_button.disabled=page>=_page_count()-1
