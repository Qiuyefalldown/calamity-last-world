extends SceneTree

const FxLayer=preload("res://scripts/fx_layer.gd")
var failures=0
var checks=0
var offsets: Array=[]

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(detail)

func wait_seconds(seconds: float) -> void:
	await create_timer(seconds).timeout

func exercise() -> void:
	var fx=FxLayer.new()
	root.add_child(fx)
	await process_frame
	fx.shake_offset_changed.connect(func(offset: Vector2): offsets.append(offset))

	fx.player_hurt()
	check(fx.hurt_tint_remaining==FxLayer.HURT_TINT_DURATION,"A hit starts the edge tint timer")
	check(fx.hurt_tint_strength>0.09 and fx.hurt_tint_strength<=0.14,"The first hit uses a restrained edge tint")
	check(fx.shake_remaining==FxLayer.SHAKE_DURATION,"A hit starts a short shake")
	check(fx.shake_offset.length()>=2.0 and fx.shake_offset.length()<=3.0,"Shake begins within the 2–3 logical pixel range")
	var first_tint=fx.hurt_tint_strength
	await wait_seconds(0.06)
	check(fx.hurt_tint_remaining<FxLayer.HURT_TINT_DURATION and fx.hurt_tint_remaining>0.0,"The tint begins fading immediately")
	check(not offsets.is_empty() and offsets[0].length()>=2.0 and offsets[0].length()<=3.0,"The shake signal publishes its initial canvas offset")

	fx.player_hurt(8)
	check(fx.hurt_tint_remaining==FxLayer.HURT_TINT_DURATION,"Repeated hits safely restart the tint timer")
	check(fx.hurt_tint_strength<=0.14,"Repeated hits never exceed the tint alpha cap")
	check(fx.shake_remaining==FxLayer.SHAKE_DURATION and is_equal_approx(fx.shake_strength,3.0),"Repeated heavy hits restart at the capped shake strength")
	await wait_seconds(0.23)
	check(fx.shake_remaining==0.0 and fx.shake_offset==Vector2.ZERO,"Shake returns to zero after its short duration")
	check(fx.hurt_tint_remaining>0.0 and fx.hurt_tint_remaining<FxLayer.HURT_TINT_DURATION,"The tint outlasts the shake and continues fading")
	await wait_seconds(0.12)
	check(fx.hurt_tint_remaining==0.0 and fx.hurt_tint_strength==0.0,"The edge tint fully clears on its own")
	check(first_tint>0.0,"The original hit intensity is retained for the fade")

	fx.player_hurt(2)
	var tint_before_reduction=fx.hurt_tint_remaining
	fx.reduced=true
	check(fx.shake_remaining==0.0 and fx.shake_offset==Vector2.ZERO,"Enabling reduced motion clears active shake")
	check(fx.hurt_tint_remaining==tint_before_reduction and fx.hurt_tint_remaining>0.0,"Reduced motion keeps the edge tint")
	fx.player_hurt(4)
	check(fx.hurt_tint_remaining==FxLayer.HURT_TINT_DURATION,"Reduced motion still starts the tint")
	check(fx.shake_remaining==0.0 and fx.shake_offset==Vector2.ZERO,"Reduced motion never starts a shake")
	await wait_seconds(0.1)
	check(fx.hurt_tint_remaining<FxLayer.HURT_TINT_DURATION and fx.hurt_tint_remaining>0.0,"Reduced motion tint fades over time")

	fx.clear_feedback()
	check(fx.hurt_tint_remaining==0.0 and fx.hurt_tint_strength==0.0,"Page cleanup clears the tint")
	check(fx.shake_remaining==0.0 and fx.shake_offset==Vector2.ZERO,"Page cleanup restores the zero shake offset")
	check(not offsets.is_empty() and offsets.back()==Vector2.ZERO,"Cleanup emits a zero offset for the canvas")

	fx.queue_free()
	await process_frame
	print("HURT FEEDBACK TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
