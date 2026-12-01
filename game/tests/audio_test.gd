extends SceneTree

const Audio=preload("res://scripts/audio_manager.gd")
var failures=0
var checks=0

func check(value: bool, description: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(description)

func _initialize() -> void:
 call_deferred("exercise")

func exercise() -> void:
 # A short test fixture, not an alternative soundtrack and not game content.
 var fixture=AudioStreamWAV.new()
 fixture.format=AudioStreamWAV.FORMAT_16_BITS
 fixture.mix_rate=22050
 var bytes=PackedByteArray()
 bytes.resize(4410*2)
 for i in range(4410):bytes.encode_s16(i*2,int(sin(i*TAU*440/22050)*1000))
 fixture.data=bytes
 var path="user://audio_test_tone.wav"
 check(fixture.save_to_wav(path)==OK,"Audio fixture can be written")
 check(Audio.load_audio(path)!=null,"Local WAV decoder accepts a real audio file")
 var player=Audio.new()
 root.add_child(player)
 var settings={"music":0.5,"sfx":0.0}
 player.configure(settings,{"ambient":path,"desert":path})
 player.play_scene("ambient")
 check(player.current=="ambient" and player.music.stream!=null,"Ambient scene loads the selected soundtrack")
 player.play_scene("desert")
 check(player.current=="desert","Boss context selects its own soundtrack")
 settings.music=0.0
 player.configure(settings,{"ambient":path})
 await create_timer(0.65).timeout
 check(player.music.volume_linear==0,"An in-flight fade cannot override the user's mute setting")
 player.play_scene("missing_context")
 check(player.current=="ambient","Unassigned scenes fall back to an imported ambient track")
 player.set_paused(true)
 check(player.music.stream_paused,"Manual pause reaches the actual audio player")
 player.set_paused(false)
 check(not player.music.stream_paused,"Resume reaches the actual audio player")
 var app=load("res://main.tscn").instantiate()
 app.save_path="user://audio_import_fixture.json"
 root.add_child(app)
 check(app.import_music("ambient",path),"Music import copies a valid decoded file into private game storage")
 var stored=app.profile.data.music.ambient
 check(stored.begins_with(app.save_path+".music/"),"Test imports are isolated from the user's real music directory")
 check(FileAccess.get_file_as_bytes(stored)==bytes_with_header(path),"Import preserves the complete original audio bytes")
 check(not app.import_music("ambient","user://not_an_audio.txt"),"Invalid extension does not replace the chosen music")
 check(app.profile.data.music.ambient==stored,"Failed import preserves the previously selected track")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(stored))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(app.profile.path))
 app.audio.set_paused(true)
 app.audio.music.stop()
 app.audio.music.stream=null
 player.set_paused(true)
 player.music.stop()
 player.music.stream=null
 await create_timer(0.3).timeout
 app.queue_free()
 player.queue_free()
 await process_frame
 await create_timer(0.12).timeout
 DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
 print("AUDIO TESTS: %d checks, %d failures" % [checks,failures])
 call_deferred("quit",1 if failures else 0)

func bytes_with_header(path: String) -> PackedByteArray:
 return FileAccess.get_file_as_bytes(path)
