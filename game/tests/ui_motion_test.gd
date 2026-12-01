extends SceneTree
const Motion=preload("res://scripts/ui_motion.gd")
var checks=0
var failures=0
func _initialize() -> void:call_deferred("exercise")
func check(value: bool,detail: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(detail)
func exercise() -> void:
 var motion=Motion.new()
 root.add_child(motion)
 var button=Button.new()
 button.position=Vector2(40,40);button.size=Vector2(200,80);button.text="测试"
 root.add_child(button)
 motion.bind_button(button)
 await process_frame
 var event=InputEventMouseButton.new()
 event.button_index=MOUSE_BUTTON_LEFT;event.pressed=true;event.position=Vector2(140,80)
 root.push_input(event,true)
 await create_timer(0.08).timeout
 check(button.scale.x<1.0,"Pointer press visibly compresses a button")
 event=InputEventMouseButton.new()
 event.button_index=MOUSE_BUTTON_LEFT;event.pressed=false;event.position=Vector2(140,80)
 root.push_input(event,true)
 await create_timer(0.20).timeout
 check(button.scale.is_equal_approx(Vector2.ONE),"Released buttons return to their resting scale")
 check(not motion.ripples.is_empty(),"A completed button click has a short visual response")
 await create_timer(0.12).timeout
 check(motion.ripples.is_empty(),"Click marks clean themselves up")
 var content=Control.new();root.add_child(content)
 motion.enter_page(content,"first")
 check(content.modulate.a<1.0,"Page entry starts a fade")
 await create_timer(0.05).timeout
 var alpha=content.modulate.a
 motion.enter_page(content,"first")
 check(content.modulate.a>=alpha,"Redrawing the same page does not restart its fade")
 await create_timer(0.25).timeout
 check(is_equal_approx(content.modulate.a,1.0),"Page entry reaches full opacity")
 motion.configure(true)
 motion.enter_page(content,"second")
 check(is_equal_approx(content.modulate.a,1.0),"Reduced motion changes pages immediately")
 button.button_down.emit();button.button_up.emit()
 check(button.scale==Vector2.ONE,"Reduced motion retains stable button geometry")
 button.queue_free();content.queue_free();motion.queue_free()
 await process_frame
 print("UI MOTION TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)
