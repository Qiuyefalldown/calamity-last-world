extends Node

var music: AudioStreamPlayer
var effects: AudioStreamPlayer
var settings = {}
var tracks = {}
var current = ""
var paused = false
var fade: Tween
var silent=false

const BUILTIN_TRACKS={"ambient":"res://assets/music/ambient.mp3","battle":"res://assets/music/battle.mp3","desert":"res://assets/music/desert.mp3","slimegod":"res://assets/music/slimegod.mp3","ravager":"res://assets/music/ravager.mp3","polter":"res://assets/music/polter.mp3","dog":"res://assets/music/dog.mp3","calamitas":"res://assets/music/calamitas.mp3"}

const TRACKS = {
 "ambient":{"name":"木屋 / 展览馆","suggested":"The Tale of a Cruel World","artist":"DM DOKURO"},
 "battle":{"name":"普通远征","suggested":"sanctuary","artist":"DM DOKURO"},
 "desert":{"name":"荒漠灾虫","suggested":"Guardian of the Former Seas","artist":"DM DOKURO"},
 "slimegod":{"name":"史莱姆之神","suggested":"Return to Slime","artist":"DM DOKURO / SixteenInMono"},
 "wall":{"name":"血肉墙","suggested":"自行选择原曲","artist":""},
 "ravager":{"name":"毁灭魔像","suggested":"Open Frenzy","artist":"DM DOKURO"},
 "polter":{"name":"噬魂幽花","suggested":"Feral Amalgamation","artist":"DM DOKURO"},
 "dog":{"name":"神明吞噬者","suggested":"Universal Collapse","artist":"DM DOKURO"},
 "exo":{"name":"星流巨械","suggested":"自行选择星流巨械原曲","artist":""},
 "calamitas":{"name":"至尊灾厄","suggested":"Stained, Brutal Calamity","artist":"DM DOKURO"}
}

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 music = AudioStreamPlayer.new()
 effects = AudioStreamPlayer.new()
 add_child(music)
 add_child(effects)
 music.finished.connect(func():
  if not paused and music.stream != null: music.play())

func configure(preferences: Dictionary, music_paths: Dictionary) -> void:
 settings = preferences
 tracks = BUILTIN_TRACKS.duplicate()
 for key in music_paths:
  if music_paths[key] is String:tracks[key]=music_paths[key]
 if music != null:
  if fade!=null:fade.kill();fade=null
  music.volume_linear = 0 if silent else clampf(settings.get("music",0.45),0,1)
  effects.volume_linear = 0 if silent else clampf(settings.get("sfx",0.65),0,1)

func play_scene(key: String) -> void:
 if silent:return
 if music == null: return
 var fallback="battle" if TRACKS.has(key) and not key in ["ambient","battle"] and tracks.has("battle") else "ambient"
 var actual = key if tracks.has(key) else fallback
 if not tracks.has(actual):
  current = ""
  music.stop()
  return
 if current == actual: return
 var path = tracks[actual]
 var stream=load_audio(path)
 if stream == null: return
 if fade != null: fade.kill()
 current = actual
 music.stream = stream
 music.volume_linear = 0
 music.play()
 music.stream_paused = paused
 fade = create_tween()
 fade.tween_property(music,"volume_linear",clampf(settings.get("music",0.45),0,1),0.5)

func set_paused(value: bool) -> void:
 paused = value
 music.stream_paused = value

static func load_audio(path: String) -> AudioStream:
 if path.begins_with("res://"):
  if ResourceLoader.exists(path):
   var stream=load(path)
   return stream if stream is AudioStream else null
  return null
 if not FileAccess.file_exists(path):return null
 match path.get_extension().to_lower():
  "ogg":return AudioStreamOggVorbis.load_from_file(path)
  "mp3":return AudioStreamMP3.load_from_file(path)
  "wav":return AudioStreamWAV.load_from_file(path)
 return null

func _exit_tree() -> void:
 if fade!=null:fade.kill()
 if music!=null:music.stop();music.stream=null
 if effects!=null:effects.stop();effects.stream=null

func click(kind: String = "tap") -> void:
 if silent or effects == null or settings.get("sfx",0.65) <= 0: return
 var rate = 22050
 var count = 1800 if kind == "tap" else 4400
 var frequency = {"tap":660.0,"play":880.0,"capture":1046.0,"hit":180.0,"heal":783.0}.get(kind,440.0)
 var bytes = PackedByteArray()
 bytes.resize(count*2)
 for i in range(count):
  var envelope = pow(1.0-float(i)/count,2)
  var wave = 1.0 if sin(TAU*frequency*i/rate) >= 0 else -1.0
  bytes.encode_s16(i*2,int(wave*envelope*2300))
 var sound = AudioStreamWAV.new()
 sound.format = AudioStreamWAV.FORMAT_16_BITS
 sound.mix_rate = rate
 sound.data = bytes
 effects.stream = sound
 effects.play()
