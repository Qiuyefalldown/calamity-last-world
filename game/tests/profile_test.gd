extends SceneTree

const Profile = preload("res://scripts/profile.gd")
const FIXTURE := "user://qa_profile_sanitize.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _run() -> void:
	_remove(FIXTURE)
	_remove(FIXTURE + ".tmp")
	var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1,
		"owned": ["slime", "slime", "unknown", 7, {"id":"zombie"}],
		"seen": ["zombie", "zombie", true, "not-a-card"],
		"bosses": ["desert", "desert", "slime", "fake-boss"],
		"endings": ["未被写完的世界", "未知结局", 5, "未被写完的世界"],
		"settings": {
			"music": true,
			"sfx": -2.0,
			"text_scale": 50,
			"reduced_motion": 1,
			"high_contrast": true,
			"haptics": false
		},
		"music": {
			"ambient": "user://imported/ambient.ogg",
			"battle": 42,
			"not-a-track": "user://ignored.ogg"
		}
	}))
	file.close()

	var profile = Profile.new()
	profile.path = FIXTURE
	profile.load_profile()
	_check(profile.data.owned.count("slime") == 1 and not profile.data.owned.has("unknown"), "Owned cards are valid and deduplicated")
	_check(profile.data.seen.count("zombie") == 1 and not profile.data.seen.has("not-a-card"), "Seen cards are valid and deduplicated")
	_check(profile.data.bosses == ["desert"], "Boss collection keeps only unique Boss cards")
	_check(profile.data.endings == ["未被写完的世界"], "Ending history keeps known unique strings")
	_check(is_equal_approx(profile.data.settings.music, 0.45), "Boolean music volume falls back to its default")
	_check(profile.data.settings.sfx == 0.0, "SFX volume clamps to the allowed lower bound")
	_check(profile.data.settings.text_scale == 1.25, "Text scale clamps to the allowed upper bound")
	_check(profile.data.settings.reduced_motion == false and profile.data.settings.high_contrast == true and profile.data.settings.haptics == false, "Settings switches accept booleans only")
	_check(profile.data.music == {"ambient":"user://imported/ambient.ogg"}, "Music keeps only known keys with string paths")

	_remove(FIXTURE)
	file = FileAccess.open(FIXTURE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":1,"settings":{"music":[],"sfx":{"value":0.2},"text_scale":{"value":1.1},"reduced_motion":[false]}}))
	file.close()
	var damaged = Profile.new()
	damaged.path = FIXTURE
	damaged.load_profile()
	_check(damaged.data.settings.music == 0.45 and damaged.data.settings.sfx == 0.65 and damaged.data.settings.text_scale == 1.0, "Array and object values fall back to safe setting defaults")
	_check(damaged.data.settings.reduced_motion == false, "Non-boolean switch values fall back to their defaults")

	_remove(FIXTURE)
	profile.data.settings.music = 0.3
	profile.data.settings.sfx = 0.8
	profile.data.settings.text_scale = 0.95
	profile.data.settings.reduced_motion = true
	profile.data.music["battle"] = "user://music/normal-import.mp3"
	profile.discover("desert", true)
	profile.data.endings.append("旅人离席")
	_check(profile.save(), "Sanitized profile saves normally")
	var restored = Profile.new()
	restored.path = FIXTURE
	restored.load_profile()
	_check(is_equal_approx(restored.data.settings.music, 0.3) and is_equal_approx(restored.data.settings.sfx, 0.8), "Volume settings survive save and reload")
	_check(restored.data.settings.text_scale == 0.95 and restored.data.settings.reduced_motion, "Text scale and switches survive save and reload")
	_check(restored.data.music.get("battle", "") == "user://music/normal-import.mp3", "An imported local music path survives save and reload")
	_check(restored.data.bosses == ["desert"] and restored.data.endings == ["未被写完的世界", "旅人离席"], "Collections survive save and reload")

	_remove(FIXTURE)
	_remove(FIXTURE + ".tmp")
	print("PROFILE TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
