extends SceneTree

const Audio=preload("res://scripts/audio_manager.gd")

func _initialize() -> void:
 var failures=0
 var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://assets/music/sources.json"))
 for key in Audio.BUILTIN_TRACKS:
  var path=Audio.BUILTIN_TRACKS[key]
  var stream=Audio.load_audio(path)
  if stream==null:
   failures+=1
   push_error("Cannot decode supplied track: "+key)
   continue
  var length=stream.get_length()
  if length<30 or length>1200:
   failures+=1
   push_error("Unexpected supplied track duration: "+key)
  var bytes=FileAccess.get_file_as_bytes(path)
  var hash=HashingContext.new()
  hash.start(HashingContext.HASH_SHA256)
  hash.update(bytes)
  if hash.finish().hex_encode()!=manifest.tracks[key].sha256:
   failures+=1
   push_error("Supplied track bytes changed: "+key)
  print("MUSIC ASSET: %s | %d:%02d | %s" % [key,int(length)/60,int(length)%60,path])
 print("MUSIC ASSET TESTS: 8 supplied original tracks, %d failures" % failures)
 quit(1 if failures else 0)
