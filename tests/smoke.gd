extends Node
## 通しテスト: タイトル → へや開始 → 扉を押す → アンドゥ → クリア → 次のへや。
## 実際のメインシーンを公開メソッド経由で操作する。
##   godot --headless --path . res://tests/smoke.tscn

var _fails := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		printerr("FAIL: ", what)
	else:
		print("ok: ", what)


func _ready() -> void:
	Save.disabled = true
	Save.data["cleared"] = {}
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	check(main.screen == 0, "boots to the title screen")
	main.start_level(0)
	await get_tree().process_frame
	check(main.screen == 2 and main.lv != null, "room 1 starts")
	var e := LevelDB.entry(0)
	var sol := String(e["solution"])
	# 最初に扉を押す手まで進める
	var first_push := -1
	var pos: int = main.lv.start
	var arms: PackedByteArray = main.lv.initial_arms()
	for i in sol.length():
		var st := DoorLogic.step(main.lv, pos, arms, DoorLogic.DIR_CHARS.find(sol[i]))
		pos = st.pos
		arms = st.arms
		if st.door >= 0:
			first_push = i
			break
	check(first_push >= 0, "room 1 solution pushes a door")
	for i in first_push + 1:
		main.request_move(DoorLogic.DIR_CHARS.find(sol[i]))
		await get_tree().create_timer(0.25).timeout
	check(main.melody.size() == 1 and main.moves == first_push + 1, "door pushed, one note recorded")
	check(main.arms != main.lv.initial_arms(), "the leaf moved")
	main.undo()
	await get_tree().create_timer(0.2).timeout
	check(main.melody.size() == 0 and main.arms == main.lv.initial_arms() and main.moves == first_push, "undo restores player, door and melody")
	main.restart()
	check(main.moves == 0 and main.pos == main.lv.start and main.history.is_empty(), "restart returns to the initial state")
	for i in sol.length():
		main.request_move(DoorLogic.DIR_CHARS.find(sol[i]))
		await get_tree().create_timer(0.25).timeout
	check(main.won, "playing the solution wins")
	check(Save.is_cleared(String(e["id"])), "clear is recorded")
	await get_tree().create_timer(1.0).timeout
	check(main.clear_ui.visible, "clear panel is shown")
	main.undo()
	check(not main.won and not main.clear_ui.visible, "undo works even after clearing")
	main.request_move(DoorLogic.DIR_CHARS.find(sol[sol.length() - 1]))
	await get_tree().create_timer(0.3).timeout
	check(main.won, "wins again")
	if LevelDB.count() > 1:
		main.next_level()
		await get_tree().process_frame
		check(main.idx == 1 and not main.won and main.moves == 0, "next room starts fresh")
	main.open_select()
	await get_tree().process_frame
	check(main.screen == 1, "room list opens")
	# 陶器の音がすべて合成され、無音でないこと
	var waited := 0.0
	while not Sfx.all_ready() and waited < 30.0:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	check(Sfx.all_ready(), "all porcelain tones are synthesized")
	var peaks_ok := true
	for i in Sfx.NOTE_COUNT:
		var data: PackedByteArray = Sfx._notes[i].data
		var peak := 0
		for k in range(0, mini(data.size(), 16000), 2):
			peak = maxi(peak, absi(data.decode_s16(k)))
		if peak < 4000 or peak >= 32767:
			peaks_ok = false
	check(peaks_ok, "every tone is audible and unclipped")
	check(Sfx.note_freq(5) > Sfx.note_freq(4) and is_equal_approx(Sfx.note_freq(5), Sfx.note_freq(0) * 2.0), "pitches rise along the pentatonic scale")
	if "--dump-audio" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tmp/audio"))
		Sfx._notes[0].save_to_wav("res://tmp/audio/note0.wav")
		Sfx._notes[7].save_to_wav("res://tmp/audio/note7.wav")
		Sfx._tok.save_to_wav("res://tmp/audio/tok.wav")
	print("smoke: %d failures" % _fails)
	main.queue_free()
	await get_tree().create_timer(2.5).timeout   # 再生中の旋律コルーチンを終わらせてから閉じる
	get_tree().quit(1 if _fails > 0 else 0)
