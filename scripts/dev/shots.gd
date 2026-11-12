extends Node
## 開発用: 実際に動いているゲームからスクリーンショットを撮る。
##   godot --path . --resolution 720x1280 -- --shots=docs/screenshots [--levels=0,7,15]
## セーブデータには触れない。

var main: Control
var out_dir := "docs/screenshots"
var level_list: Array[int] = [0]


func _ready() -> void:
	main = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out_dir = a.substr(8)
		elif a.begins_with("--levels="):
			level_list.clear()
			for s in a.substr(9).split(","):
				level_list.append(int(s))
	Save.disabled = true
	Save.data["cleared"] = {}
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_dir))
	img.save_png("res://%s/%s.png" % [out_dir, name])
	print("shot: ", name, " ", img.get_size())


func _run() -> void:
	var tag := "" if get_viewport().get_visible_rect().size.x < 1000 else "_wide"
	await _wait(1.9)
	await _snap("title" + tag)
	for li in level_list:
		var e := LevelDB.entry(li)
		var sol := String(e.get("solution", ""))
		main.start_level(li)
		await _wait(0.5)
		await _snap("room%02d_start%s" % [li + 1, tag])
		@warning_ignore("integer_division")
		var half := sol.length() * 3 / 5
		for i in sol.length():
			main.request_move(DoorLogic.DIR_CHARS.find(sol[i]))
			await _wait(0.22)
			if i + 1 == half:
				await _wait(0.25)
				await _snap("room%02d_mid%s" % [li + 1, tag])
		await _wait(1.6)
		await _snap("room%02d_clear%s" % [li + 1, tag])
	main.open_select()
	await _wait(0.5)
	await _snap("rooms" + tag)
	get_tree().quit()
