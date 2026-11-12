extends Control
## 画面遷移とプレイ進行。ルール判定はすべて DoorLogic.step() に委ねる。

enum Screen { TITLE, SELECT, PLAY }

const COL_W := 720.0
const SWIPE_STEP := 54.0
const TAP_SLOP := 22.0
const RHYTHM: Array[int] = [1, 1, 2, 2, 3, 3, 4]   # 押す前に歩いた歩数 → 拍の長さ
const BEAT := 0.17

var screen: int = Screen.TITLE

# ── プレイ状態 ──
var idx := 0
var lv: DoorLogic.Level
var pos := 0
var arms := PackedByteArray()
var history: Array = []        # [{pos, arms, mel, since}]
var melody: Array = []         # [{note, gap, door}]
var steps_since_push := 0
var moves := 0
var won := false

var _queue: Array[int] = []
var _busy := 0.0
var _melody_token := 0
var _press_pos := Vector2.ZERO
var _pressing := false
var _swiped := false
var _undo_hold := 0.0

# ── ノード ──
var backdrop: UI.Backdrop
var board: Board
var play_ui: Control
var title_ui: Control
var select_ui: Control
var clear_ui: Control

var btn_menu: UI.RoundButton
var btn_sound: UI.RoundButton
var btn_undo: UI.RoundButton
var btn_reset: UI.RoundButton
var lbl_num: Label
var lbl_title: Label
var lbl_hint: Label
var lbl_moves: Label
var strip: UI.MelodyStrip

var logo: UI.Logo
var lbl_sub: Label
var mascot: UI.Mascot
var btn_start: UI.PillButton
var btn_rooms: UI.PillButton
var btn_lang: UI.PillButton
var btn_tsound: UI.RoundButton

var btn_back: UI.RoundButton
var lbl_sel_title: Label
var lbl_sel_count: Label
var plates: Array[UI.PlateButton] = []
var chapter_labels: Array[Label] = []

var lbl_clear: Label
var lbl_clear_info: Label
var btn_listen: UI.RoundButton
var btn_retry: UI.PillButton
var btn_next: UI.PillButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop = UI.Backdrop.new()
	add_child(backdrop)
	board = Board.new()
	add_child(board)
	_build_play_ui()
	_build_clear_ui()
	_build_select_ui()
	_build_title_ui()
	resized.connect(_layout)
	idx = clampi(int(Save.data.get("last", 0)), 0, maxi(0, LevelDB.count() - 1))
	_layout()
	_show_screen(Screen.TITLE, true)
	_title_intro()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots"):
			var shots := Node.new()
			shots.set_script(load("res://scripts/dev/shots.gd"))
			add_child(shots)
			break


# ───────────────────────── 構築 ─────────────────────────

func _full(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _build_play_ui() -> void:
	play_ui = _full(Control.new())
	btn_menu = UI.RoundButton.new("menu", 84)
	btn_menu.pressed.connect(func() -> void: open_select())
	play_ui.add_child(btn_menu)
	btn_sound = UI.RoundButton.new("sound", 84)
	btn_sound.pressed.connect(toggle_sound)
	play_ui.add_child(btn_sound)
	lbl_num = UI.make_label("", 28, Pal.INK_SOFT)
	play_ui.add_child(lbl_num)
	lbl_title = UI.make_label("", 40)
	play_ui.add_child(lbl_title)
	lbl_hint = UI.make_label("", 25, Pal.INK_SOFT)
	lbl_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_ui.add_child(lbl_hint)
	strip = UI.MelodyStrip.new()
	play_ui.add_child(strip)
	btn_undo = UI.RoundButton.new("undo", 104)
	btn_undo.pressed.connect(undo)
	play_ui.add_child(btn_undo)
	btn_reset = UI.RoundButton.new("reset", 104)
	btn_reset.pressed.connect(restart)
	play_ui.add_child(btn_reset)
	lbl_moves = UI.make_label("", 30, Pal.INK_SOFT)
	play_ui.add_child(lbl_moves)


func _build_clear_ui() -> void:
	clear_ui = _full(Control.new())
	clear_ui.visible = false
	lbl_clear = UI.make_label("", 46, Pal.INDIGO)
	clear_ui.add_child(lbl_clear)
	lbl_clear_info = UI.make_label("", 26, Pal.INK_SOFT)
	clear_ui.add_child(lbl_clear_info)
	btn_listen = UI.RoundButton.new("note", 76)
	btn_listen.pressed.connect(func() -> void: _play_melody(melody, true))
	clear_ui.add_child(btn_listen)
	btn_retry = UI.PillButton.new("", false, Vector2(210, 76))
	btn_retry.font_size = 28
	btn_retry.pressed.connect(restart)
	clear_ui.add_child(btn_retry)
	btn_next = UI.PillButton.new("", true, Vector2(280, 76))
	btn_next.font_size = 30
	btn_next.pressed.connect(next_level)
	clear_ui.add_child(btn_next)
	clear_ui.draw.connect(_draw_clear_panel)


func _build_select_ui() -> void:
	select_ui = _full(Control.new())
	btn_back = UI.RoundButton.new("back", 84)
	btn_back.pressed.connect(func() -> void: _show_screen(Screen.TITLE))
	select_ui.add_child(btn_back)
	lbl_sel_title = UI.make_label("", 44)
	select_ui.add_child(lbl_sel_title)
	lbl_sel_count = UI.make_label("", 26, Pal.INK_SOFT)
	select_ui.add_child(lbl_sel_count)
	for i in LevelDB.count():
		var p := UI.PlateButton.new(108)
		p.pressed.connect(start_level.bind(i))
		select_ui.add_child(p)
		plates.append(p)
	for c in 4:
		var l := UI.make_label("", 24, Pal.INK_SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		select_ui.add_child(l)
		chapter_labels.append(l)


func _build_title_ui() -> void:
	title_ui = _full(Control.new())
	logo = UI.Logo.new()
	title_ui.add_child(logo)
	lbl_sub = UI.make_label("", 36, Pal.INDIGO)
	title_ui.add_child(lbl_sub)
	mascot = UI.Mascot.new()
	title_ui.add_child(mascot)
	btn_start = UI.PillButton.new("", true, Vector2(380, 96))
	btn_start.font_size = 38
	btn_start.pressed.connect(func() -> void: start_level(_resume_index()))
	title_ui.add_child(btn_start)
	btn_rooms = UI.PillButton.new("", false, Vector2(380, 84))
	btn_rooms.pressed.connect(open_select)
	title_ui.add_child(btn_rooms)
	btn_lang = UI.PillButton.new("", false, Vector2(150, 60))
	btn_lang.font_size = 24
	btn_lang.pressed.connect(toggle_lang)
	title_ui.add_child(btn_lang)
	btn_tsound = UI.RoundButton.new("sound", 64)
	btn_tsound.pressed.connect(toggle_sound)
	title_ui.add_child(btn_tsound)


# ───────────────────────── レイアウト ─────────────────────────

func _layout() -> void:
	var s := size
	var cx := s.x * 0.5
	var x0 := cx - COL_W * 0.5
	for c: Control in [backdrop, play_ui, clear_ui, select_ui, title_ui]:
		c.position = Vector2.ZERO
		c.size = s
	# プレイ画面
	btn_menu.position = Vector2(x0 + 26, 34)
	btn_sound.position = Vector2(x0 + COL_W - 26 - 84, 34)
	lbl_num.position = Vector2(x0 + 120, 28)
	lbl_num.size = Vector2(COL_W - 240, 40)
	lbl_title.position = Vector2(x0 + 120, 64)
	lbl_title.size = Vector2(COL_W - 240, 60)
	lbl_hint.position = Vector2(x0 + 40, s.y - 452)
	lbl_hint.size = Vector2(COL_W - 80, 84)
	strip.position = Vector2(x0 + 50, s.y - 356)
	strip.size = Vector2(COL_W - 100, 100)
	btn_undo.position = Vector2(cx - 170 - 52, s.y - 222)
	btn_reset.position = Vector2(cx + 170 - 52, s.y - 222)
	lbl_moves.position = Vector2(cx - 110, s.y - 200)
	lbl_moves.size = Vector2(220, 60)
	# クリアパネル
	var py := s.y - 236
	lbl_clear.position = Vector2(x0 + 40, py + 12)
	lbl_clear.size = Vector2(COL_W - 80, 60)
	lbl_clear_info.position = Vector2(x0 + 40, py + 70)
	lbl_clear_info.size = Vector2(COL_W - 80, 40)
	btn_listen.position = Vector2(x0 + 58, py + 124)
	btn_retry.position = Vector2(x0 + 152, py + 124)
	btn_next.position = Vector2(x0 + 380, py + 124)
	# へや一覧
	btn_back.position = Vector2(x0 + 26, 34)
	lbl_sel_title.position = Vector2(x0 + 120, 34)
	lbl_sel_title.size = Vector2(COL_W - 240, 60)
	lbl_sel_count.position = Vector2(x0 + 120, 92)
	lbl_sel_count.size = Vector2(COL_W - 240, 36)
	var rows := ceili(plates.size() / 5.0)
	var row_h := minf(206.0, (s.y - 190.0) / maxf(1.0, rows))
	for i in plates.size():
		@warning_ignore("integer_division")
		var row := i / 5
		var col := i % 5
		plates[i].position = Vector2(cx - 2 * 132 - 54 + col * 132, 196 + row * row_h + 40)
	for c in chapter_labels.size():
		chapter_labels[c].position = Vector2(cx - 2 * 132 - 54, 196 + c * row_h - 2)
		chapter_labels[c].size = Vector2(500, 36)
		chapter_labels[c].visible = c < rows
	# タイトル
	var top := s.y * 0.19
	logo.position = Vector2(x0 + 14, top)
	logo.size = Vector2(COL_W - 28, 190)
	lbl_sub.position = Vector2(x0, top + 196)
	lbl_sub.size = Vector2(COL_W, 56)
	var by := maxf(s.y * 0.60, top + 430)
	mascot.size = Vector2(240, clampf(by - (top + 270) - 36, 70, 120))
	mascot.position = Vector2(cx - 120, (top + 262 + by) * 0.5 - mascot.size.y * 0.5)
	btn_start.position = Vector2(cx - 190, by)
	btn_rooms.position = Vector2(cx - 190, by + 124)
	btn_lang.position = Vector2(cx - 150 - 20, s.y - 150)
	btn_tsound.position = Vector2(cx + 40, s.y - 152)
	if lv != null:
		board.setup(lv, _board_area())
		board.sync(pos, arms)
		_update_hints()
	_refresh_texts()
	clear_ui.queue_redraw()


func _board_area() -> Rect2:
	var x0 := size.x * 0.5 - COL_W * 0.5
	return Rect2(x0 + 24, 150, COL_W - 48, size.y - 150 - 462)


func _draw_clear_panel() -> void:
	var x0 := size.x * 0.5 - COL_W * 0.5
	var r := Rect2(x0 + 26, size.y - 236, COL_W - 52, 216)
	Pal.fill_rrect(clear_ui, Rect2(r.position + Vector2(0, 8), r.size), 30, Pal.SHADOW)
	Pal.fill_rrect(clear_ui, r, 30, Pal.PORCELAIN)
	Pal.stroke(clear_ui, Pal.rrect(r, 30, 10), Pal.INDIGO, 3.0)
	var inner := r.grow(-8)
	Pal.stroke(clear_ui, Pal.rrect(inner, 23, 10), Pal.WASH, 1.5)


func _refresh_texts() -> void:
	var n := LevelDB.count()
	lbl_sub.text = Loc.t("subtitle")
	btn_start.text = Loc.t("continue") if Save.cleared_count() > 0 else Loc.t("start")
	btn_rooms.text = Loc.t("stages")
	btn_lang.text = "English" if Save.lang() == "ja" else "日本語"
	btn_tsound.muted = not Save.sound_on()
	btn_sound.muted = not Save.sound_on()
	lbl_sel_title.text = Loc.t("select_title")
	lbl_sel_count.text = Loc.t("cleared_of") % [Save.cleared_count(), n]
	for i in plates.size():
		var e := LevelDB.entry(i)
		var id := String(e["id"])
		plates[i].label = Loc.num(i + 1)
		plates[i].cleared = Save.is_cleared(id)
		plates[i].perfect = Save.best_moves(id) == int(e.get("par", -2))
		plates[i].locked = not is_unlocked(i)
		plates[i].enabled = not plates[i].locked
		plates[i].queue_redraw()
	for c in chapter_labels.size():
		chapter_labels[c].text = Loc.t("chapter_%d" % (c + 1))
	btn_undo.caption = Loc.t("undo")
	btn_reset.caption = Loc.t("reset")
	strip.placeholder = Loc.t("melody_empty")
	btn_retry.text = Loc.t("retry")
	if n > 0 and lv != null:
		lbl_num.text = Loc.t("room_n") % Loc.num(idx + 1)
		lbl_title.text = LevelDB.title(idx)
		lbl_hint.text = LevelDB.hint(idx)
		lbl_moves.text = Loc.t("moves") % moves
		btn_next.text = Loc.t("next") if idx + 1 < n else Loc.t("to_rooms")
	for c: CanvasItem in [btn_start, btn_rooms, btn_lang, btn_tsound, btn_sound, btn_undo, btn_reset, btn_retry, btn_next, strip]:
		c.queue_redraw()


func is_unlocked(i: int) -> bool:
	# 3 つ先まで開ける。詰まっても別のへやに進める。
	var cleared_before := 0
	for k in i:
		if Save.is_cleared(String(LevelDB.entry(k)["id"])):
			cleared_before += 1
	return i - cleared_before < 3


func _resume_index() -> int:
	for i in LevelDB.count():
		if not Save.is_cleared(String(LevelDB.entry(i)["id"])):
			return i
	return clampi(int(Save.data.get("last", 0)), 0, LevelDB.count() - 1)


# ───────────────────────── 画面遷移 ─────────────────────────

func _show_screen(s: int, instant: bool = false) -> void:
	screen = s
	_melody_token += 1
	_queue.clear()
	var targets := {
		title_ui: s == Screen.TITLE,
		select_ui: s == Screen.SELECT,
		play_ui: s == Screen.PLAY,
		board: s == Screen.PLAY,
	}
	for node: CanvasItem in targets:
		var on: bool = targets[node]
		if on:
			node.visible = true
			if instant:
				node.modulate.a = 1.0
			else:
				node.modulate.a = 0.0
				create_tween().tween_property(node, "modulate:a", 1.0, 0.22)
		else:
			node.visible = false
	if s != Screen.PLAY:
		clear_ui.visible = false
	_refresh_texts()


func open_select() -> void:
	_show_screen(Screen.SELECT)


func _title_intro() -> void:
	# 題字の五つの O が順に回って、音階をひとつずつ鳴らす
	var token := _melody_token
	await get_tree().create_timer(0.5).timeout
	for i in 5:
		if token != _melody_token or screen != Screen.TITLE:
			return
		var t := create_tween()
		t.tween_method(_set_logo_swing.bind(i), logo.swing[i], logo.swing[i] + 1.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		logo.flash[i] = 1.0
		Sfx.note(i + 2, -9.0)
		await get_tree().create_timer(0.19).timeout


func _set_logo_swing(v: float, i: int) -> void:
	logo.swing[i] = v


func toggle_sound() -> void:
	Save.set_sound(not Save.sound_on())
	_refresh_texts()
	if Save.sound_on():
		Sfx.note(4, -8.0)


func toggle_lang() -> void:
	Save.set_lang("en" if Save.lang() == "ja" else "ja")
	_refresh_texts()


# ───────────────────────── プレイ ─────────────────────────

func start_level(i: int) -> void:
	if LevelDB.count() == 0:
		return
	idx = clampi(i, 0, LevelDB.count() - 1)
	Save.data["last"] = idx
	Save.write()
	lv = LevelDB.level(idx)
	board.reduced_motion = false
	board.setup(lv, _board_area())
	_reset_state()
	_show_screen(Screen.PLAY)


func _reset_state() -> void:
	_melody_token += 1
	pos = lv.start
	arms = lv.initial_arms()
	history.clear()
	melody = []
	steps_since_push = 0
	moves = 0
	won = false
	_queue.clear()
	_busy = 0.0
	clear_ui.visible = false
	btn_undo.visible = true
	btn_reset.visible = true
	lbl_moves.visible = true
	board.win_glow = 0.0
	board.sync(pos, arms)
	strip.set_highlight(-1)
	strip.set_melody(melody)
	_update_hints()
	_refresh_texts()


func restart() -> void:
	if lv == null:
		return
	if not history.is_empty() or won:
		Sfx.tick()
	_reset_state()


func next_level() -> void:
	if idx + 1 < LevelDB.count():
		start_level(idx + 1)
	else:
		open_select()


func request_move(m: int) -> void:
	if screen != Screen.PLAY or won:
		return
	if _queue.size() < 2:
		_queue.append(m)


func _process(delta: float) -> void:
	_busy = maxf(0.0, _busy - delta)
	if screen != Screen.PLAY:
		return
	if _busy <= 0.0 and not _queue.is_empty() and not won:
		_do_move(_queue.pop_front())
	# もどすボタン長押しで連続アンドゥ
	if btn_undo.down:
		_undo_hold += delta
		if _undo_hold > 0.45:
			_undo_hold -= 0.11
			undo()
	else:
		_undo_hold = 0.0


func _do_move(m: int) -> void:
	var st := DoorLogic.step(lv, pos, arms, m)
	if not st.moved():
		board.bump(st, m)
		Sfx.tok()
		_queue.clear()
		_busy = 0.12
		return
	history.append({"pos": pos, "arms": arms, "mel": melody.size(), "since": steps_since_push})
	pos = st.pos
	arms = st.arms
	moves += 1
	board.animate_step(st, m)
	if st.door >= 0:
		var note := lv.doors[st.door].note
		melody.append({"note": note, "gap": steps_since_push, "door": st.door})
		steps_since_push = 0
		Sfx.note(note)
		strip.set_melody(melody, true)
		_busy = Board.STEP_TIME + 0.05
	else:
		steps_since_push += 1
		Sfx.tick()
		_busy = Board.STEP_TIME * 0.85
	lbl_moves.text = Loc.t("moves") % moves
	_update_hints()
	if DoorLogic.is_win(lv, pos):
		_win()


func undo() -> void:
	if screen != Screen.PLAY or history.is_empty():
		return
	if won:
		# クリア後でも一手戻して別の道すじを探せる
		won = false
		_melody_token += 1
		clear_ui.visible = false
		btn_undo.visible = true
		btn_reset.visible = true
		lbl_moves.visible = true
		board.win_glow = 0.0
		strip.set_highlight(-1)
	var h: Dictionary = history.pop_back()
	pos = h["pos"]
	arms = h["arms"]
	melody.resize(h["mel"])   # アンドゥした操作は旋律からも消える
	steps_since_push = h["since"]
	moves -= 1
	_queue.clear()
	board.animate_undo(pos, arms)
	strip.set_melody(melody)
	lbl_moves.text = Loc.t("moves") % moves
	Sfx.tick()
	_update_hints()


func _update_hints() -> void:
	var hints := []
	if lv != null and not won:
		for m in 4:
			var st := DoorLogic.step(lv, pos, arms, m)
			if st.moved() and st.door >= 0:
				hints.append({"door": st.door, "from": st.from_arm, "rot": st.rot})
	board.hints = hints


func _win() -> void:
	won = true
	_queue.clear()
	board.hints = []
	var e := LevelDB.entry(idx)
	var id := String(e["id"])
	var saved: Array = []
	for n: Dictionary in melody:
		saved.append([n["note"], n["gap"]])
	Save.record_clear(id, moves, saved)
	var par := int(e.get("par", -1))
	lbl_clear.text = Loc.t("clear")
	var info := Loc.t("moves") % moves
	if par > 0:
		info += "  ·  " + (Loc.t("clear_shortest") if moves <= par else Loc.t("best") % par)
	lbl_clear_info.text = info
	_refresh_texts()
	create_tween().tween_property(board, "win_glow", 1.0, 0.5)
	board.add_ring(board.cell_center(pos), board.cs * 0.2, board.cs * 1.4, Pal.GOLD, 0.9)
	var token := _melody_token
	await get_tree().create_timer(0.45).timeout
	if token != _melody_token:
		return
	btn_undo.visible = false
	btn_reset.visible = false
	lbl_moves.visible = false
	clear_ui.visible = true
	clear_ui.modulate.a = 0.0
	create_tween().tween_property(clear_ui, "modulate:a", 1.0, 0.25)
	_play_melody(melody, false)


## 解法の旋律を再生する。扉の順番が音の並び、歩いた歩数が間になる。
func _play_melody(mel: Array, restart_token: bool) -> void:
	if restart_token:
		_melody_token += 1
	var token := _melody_token
	for i in mel.size():
		var n: Dictionary = mel[i]
		if i > 0:
			var beats: int = RHYTHM[mini(int(n["gap"]), RHYTHM.size() - 1)]
			await get_tree().create_timer(BEAT * beats).timeout
			if token != _melody_token:
				return
		Sfx.note(n["note"], -4.0)
		board.flash_door(n["door"])
		strip.set_highlight(i)
	await get_tree().create_timer(BEAT * 3).timeout
	if token != _melody_token:
		return
	strip.set_highlight(-1)
	# 結びの和音: 主音 + 五度 + 「出口に着いたときの扉の配置」で決まる一音
	var sum := 0
	for a in arms:
		sum += a
	Sfx.bowl(-9.0)
	Sfx.note(0, -10.0)
	Sfx.note(3, -12.0)
	Sfx.note(5 + sum % 5, -10.0)


# ───────────────────────── 入力 ─────────────────────────

func _gui_input(event: InputEvent) -> void:
	if screen != Screen.PLAY:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = true
			_swiped = false
			_press_pos = event.position
		elif _pressing:
			_pressing = false
			if not _swiped and event.position.distance_to(_press_pos) <= TAP_SLOP:
				_tap(event.position)
	elif event is InputEventMouseMotion and _pressing:
		var d: Vector2 = event.position - _press_pos
		if d.length() >= SWIPE_STEP:
			_swiped = true
			_press_pos = event.position
			request_move(_dominant_dir(d))


static func _dominant_dir(d: Vector2) -> int:
	if absf(d.x) > absf(d.y):
		return 0 if d.x > 0 else 2
	return 1 if d.y > 0 else 3


func _tap(p: Vector2) -> void:
	if won:
		return
	var cell := board.cell_at(p)
	if cell == pos:
		return
	if cell >= 0:
		var path := _walk_path(cell)
		if not path.is_empty():
			_queue.assign(path)
			return
	var d := p - board.cell_center(pos)
	_queue.clear()
	request_move(_dominant_dir(d))


## 扉を押さずに歩いて行ける道（なければ空）。タップ移動用。
func _walk_path(target: int) -> Array[int]:
	var occ := DoorLogic.occupancy(lv, arms)
	var came := {pos: -1}
	var frontier: Array[int] = [pos]
	var head := 0
	while head < frontier.size():
		var cur := frontier[head]
		head += 1
		if cur == target:
			break
		for m in 4:
			var st := DoorLogic.step(lv, cur, arms, m, occ)
			if st.moved() and st.door < 0 and not came.has(st.pos):
				came[st.pos] = cur * 4 + m
				frontier.append(st.pos)
	var out: Array[int] = []
	if not came.has(target):
		return out
	var k := target
	while came[k] != -1:
		var v: int = came[k]
		out.append(v % 4)
		@warning_ignore("integer_division")
		k = v / 4
	out.reverse()
	return out


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var key: int = event.keycode
	match screen:
		Screen.TITLE:
			if not event.echo and key in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
				start_level(_resume_index())
		Screen.SELECT:
			if not event.echo and key in [KEY_ESCAPE, KEY_BACKSPACE]:
				_show_screen(Screen.TITLE)
		Screen.PLAY:
			match key:
				KEY_RIGHT, KEY_D: request_move(0)
				KEY_DOWN, KEY_S: request_move(1)
				KEY_LEFT, KEY_A: request_move(2)
				KEY_UP, KEY_W: request_move(3)
				KEY_Z, KEY_U, KEY_BACKSPACE: undo()
				KEY_R:
					if not event.echo:
						restart()
				KEY_ESCAPE:
					if not event.echo:
						open_select()
				KEY_ENTER, KEY_SPACE, KEY_N, KEY_KP_ENTER:
					if won and not event.echo:
						next_level()
				KEY_M:
					if not event.echo:
						toggle_sound()
