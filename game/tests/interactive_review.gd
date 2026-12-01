extends SceneTree

## Starts the real game UI against a dedicated QA save and leaves it open for
## manual inspection. Optional --fresh deletes only this script's save/profile.
const QA_SAVE := "user://qa_interactive_run.json"

func _initialize() -> void:
	call_deferred("_start_review")

func _start_review() -> void:
	if "--fresh" in OS.get_cmdline_user_args():
		_remove_qa_file(QA_SAVE)
		_remove_qa_file(QA_SAVE + ".profile")

	var app = load("res://main.tscn").instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await process_frame
	app.page = "game"
	app.render()
	print("INTERACTIVE REVIEW: isolated save at ", ProjectSettings.globalize_path(QA_SAVE))
	print("Close the game window to end this review. The normal player save is untouched.")

func _remove_qa_file(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(absolute)
		if err != OK:
			push_error("Could not remove isolated QA file: %s (error %d)" % [path, err])
