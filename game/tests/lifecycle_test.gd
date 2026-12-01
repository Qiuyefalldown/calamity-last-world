extends SceneTree

const Run=preload("res://scripts/run.gd")
var failures=0
var checks=0

func check(value: bool, text: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(text)

func _initialize() -> void:
 call_deferred("exercise")

func exercise() -> void:
 var app=load("res://main.tscn").instantiate()
 app.save_path="user://lifecycle_fixture.json"
 root.add_child(app)
 await process_frame
 app.run.new_run(20261028)
 app.run.start_battle()
 app.run.state.hp=15
 app.run.state.battle.ward=3
 app.audio.set_paused(false)
 app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
 var restored=Run.new()
 check(restored.load_from(app.save_path),"Application pause creates a recoverable battle checkpoint")
 check(restored.state.hp==15 and restored.state.battle.ward==3,"Pause checkpoint preserves gameplay state")
 check(app.audio.paused,"Music pauses when the application enters background")
 app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
 app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
 check(not app.audio.paused,"Duplicate pause notifications do not overwrite the original playback state")
 app.audio.set_paused(true)
 app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
 app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
 check(app.audio.paused,"Manual music pause remains paused after resuming")
 app.profile.data.settings.music=0.0
 app.profile.data.settings.sfx=0.0
 app.audio.configure(app.profile.data.settings,app.profile.data.music)
 check(app.audio.music.volume_linear==0 and app.audio.effects.volume_linear==0,"Mute means zero output amplitude")
 app.page="gallery"
 app.return_page="game"
 app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
 check(app.page=="game" and app.run.state.hp==15,"Android back returns to the game without losing the battle")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(app.save_path))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(app.profile.path))
 app.queue_free()
 await process_frame
 await create_timer(0.12).timeout
 print("LIFECYCLE TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)
