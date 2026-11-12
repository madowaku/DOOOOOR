class_name Board
extends Node2D
## 盤面の描画とアニメーション。ルールは一切持たず、DoorLogic の結果を見せるだけ。

const STEP_TIME := 0.13
const SWING_TIME := 0.26

var lv: DoorLogic.Level
var cs := 100.0
var origin := Vector2.ZERO
var reduced_motion := false

# 見た目の状態（論理状態へ向かって補間される）
var p_cell := Vector2.ZERO      # プレイヤー位置（セル単位、中心）
var p_hop := 0.0
var p_face := 1.0
var p_nudge := Vector2.ZERO
var d_ang := PackedFloat32Array()
var d_flash := PackedFloat32Array()
var d_wiggle := PackedFloat32Array()
var hints: Array = []           # [{door, from, to}] いま押せる扉の回り先
var win_glow := 0.0

var _t_cell := Vector2.ZERO
var _t_ang := PackedFloat32Array()
var _tweens: Array[Tween] = []
var _rings: Array = []
var _edge_flash: Array = []     # [{a, b, age}] 回転を妨げた辺
var _time := 0.0


func setup(level: DoorLogic.Level, area: Rect2) -> void:
	lv = level
	cs = minf(area.size.x / (lv.w + 0.5), area.size.y / (lv.h + 0.5))
	cs = minf(cs, 150.0)
	origin = area.position + (area.size - Vector2(lv.w, lv.h) * cs) * 0.5
	d_ang.resize(lv.doors.size())
	d_flash.resize(lv.doors.size())
	d_wiggle.resize(lv.doors.size())
	_t_ang.resize(lv.doors.size())
	d_flash.fill(0.0)
	d_wiggle.fill(0.0)
	_rings.clear()
	_edge_flash.clear()
	hints = []
	win_glow = 0.0
	sync(lv.start, lv.initial_arms())


func cell_vec(pos: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(pos % lv.w, pos / lv.w)


func cell_center(pos: int) -> Vector2:
	return origin + (cell_vec(pos) + Vector2(0.5, 0.5)) * cs


func vertex(x: int, y: int) -> Vector2:
	return origin + Vector2(x, y) * cs


## 画面座標 → セル番号（盤外や空隙は -1）
func cell_at(point: Vector2) -> int:
	if lv == null:
		return -1
	var c := ((point - origin) / cs).floor()
	if not lv.is_walkable(int(c.x), int(c.y)):
		return -1
	return int(c.y) * lv.w + int(c.x)


func finish() -> void:
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	p_cell = _t_cell
	p_hop = 0.0
	p_nudge = Vector2.ZERO
	for i in d_ang.size():
		d_ang[i] = _t_ang[i]
		d_wiggle[i] = 0.0


func sync(pos: int, arms: PackedByteArray) -> void:
	_t_cell = cell_vec(pos)
	for i in arms.size():
		_t_ang[i] = arms[i] * PI / 2
	finish()
	queue_redraw()


func _new_tween() -> Tween:
	var t := create_tween()
	_tweens.append(t)
	return t


## 1 歩ぶんの成功アニメーション。
func animate_step(st: DoorLogic.Step, m: int) -> void:
	finish()
	_t_cell = cell_vec(st.pos)
	if m == 0:
		p_face = 1.0
	elif m == 2:
		p_face = -1.0
	var dur := STEP_TIME * (0.6 if reduced_motion else 1.0)
	var t := _new_tween()
	t.set_parallel(true)
	t.tween_property(self, "p_cell", _t_cell, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if not reduced_motion:
		t.tween_property(self, "p_hop", 1.0, dur).from(0.0)
	t.chain().tween_property(self, "p_hop", 0.0, 0.0)
	if st.door >= 0:
		var i := st.door
		var from := d_ang[i]
		var to := from + st.rot * PI / 2
		_t_ang[i] = to
		var dt := _new_tween()
		if reduced_motion:
			dt.tween_method(_set_ang.bind(i), from, to, 0.08)
		else:
			dt.tween_method(_set_ang.bind(i), from, to, SWING_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		dt.tween_callback(_normalize_ang.bind(i))
		var d := lv.doors[i]
		add_ring(vertex(d.hx, d.hy), cs * 0.12, cs * (0.55 + 0.3 * d.length), Pal.GOLD, 0.5)


func animate_undo(pos: int, arms: PackedByteArray) -> void:
	finish()
	_t_cell = cell_vec(pos)
	var t := _new_tween()
	t.tween_property(self, "p_cell", _t_cell, 0.09).set_trans(Tween.TRANS_SINE)
	for i in arms.size():
		var target := arms[i] * PI / 2
		var diff := wrapf(target - d_ang[i], -PI, PI)
		if absf(diff) > 0.01:
			_t_ang[i] = target
			var dt := _new_tween()
			dt.tween_method(_set_ang.bind(i), d_ang[i], d_ang[i] + diff, 0.12).set_trans(Tween.TRANS_SINE)
			dt.tween_callback(_normalize_ang.bind(i))


## 動けなかったときの手応え。
func bump(st: DoorLogic.Step, m: int) -> void:
	finish()
	if m == 0:
		p_face = 1.0
	elif m == 2:
		p_face = -1.0
	var dir := Vector2(DoorLogic.DX[m], DoorLogic.DY[m])
	var t := _new_tween()
	t.tween_property(self, "p_nudge", dir * 0.10, 0.05)
	t.tween_property(self, "p_nudge", Vector2.ZERO, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if st.door >= 0:
		var i := st.door
		var amp := 0.07 * st.rot if st.result == DoorLogic.JAMMED else 0.025 * st.rot
		var dt := _new_tween()
		dt.tween_method(_set_wiggle.bind(i), 0.0, amp, 0.05)
		dt.tween_method(_set_wiggle.bind(i), amp, 0.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if st.result == DoorLogic.JAMMED and st.blocker >= 0:
			# 何に当たって回らないのかを一瞬だけ見せる
			var ends := lv.edge_ends(st.blocker)
			_edge_flash.append({"a": vertex(ends[0], ends[1]), "b": vertex(ends[2], ends[3]), "age": 0.0})


func _set_ang(v: float, i: int) -> void:
	d_ang[i] = v


func _set_wiggle(v: float, i: int) -> void:
	d_wiggle[i] = v


func _normalize_ang(i: int) -> void:
	d_ang[i] = wrapf(d_ang[i], 0.0, TAU)
	_t_ang[i] = d_ang[i]


func flash_door(i: int) -> void:
	if i < 0 or i >= d_flash.size():
		return
	d_flash[i] = 1.0
	var d := lv.doors[i]
	add_ring(vertex(d.hx, d.hy), cs * 0.12, cs * 0.75, Pal.GOLD, 0.6)


func add_ring(pos: Vector2, r0: float, r1: float, color: Color, dur: float) -> void:
	_rings.append({"pos": pos, "r0": r0, "r1": r1, "color": color, "dur": dur, "age": 0.0})


func _process(delta: float) -> void:
	if lv == null or not is_visible_in_tree():
		return
	_time += delta
	for i in d_flash.size():
		d_flash[i] = maxf(0.0, d_flash[i] - delta * 2.2)
	for r: Dictionary in _rings:
		r["age"] += delta
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["age"] < r["dur"])
	for f: Dictionary in _edge_flash:
		f["age"] += delta
	_edge_flash = _edge_flash.filter(func(f: Dictionary) -> bool: return f["age"] < 0.55)
	queue_redraw()


# ───────────────────────── 描画 ─────────────────────────

func _draw() -> void:
	if lv == null:
		return
	_draw_floor()
	_draw_exit()
	_draw_hints()
	_draw_walls()
	_draw_doors()
	for f: Dictionary in _edge_flash:
		var fk: float = 1.0 - f["age"] / 0.55
		draw_line(f["a"], f["b"], Color(Pal.GOLD, 0.85 * fk), cs * (0.13 + 0.10 * fk), true)
	_draw_player()
	for r: Dictionary in _rings:
		var k: float = r["age"] / r["dur"]
		var col: Color = r["color"]
		col.a = (1.0 - k) * 0.7
		draw_arc(r["pos"], lerpf(r["r0"], r["r1"], ease(k, 0.4)), 0, TAU, 48, col, maxf(1.5, cs * 0.025 * (1.0 - k)), true)


func _draw_floor() -> void:
	var drop := Vector2(0, cs * 0.09)
	for y in lv.h:
		for x in lv.w:
			if lv.is_walkable(x, y):
				draw_rect(Rect2(vertex(x, y) + drop, Vector2(cs, cs)), Pal.SHADOW)
	for y in lv.h:
		for x in lv.w:
			if not lv.is_walkable(x, y):
				continue
			var p := vertex(x, y)
			draw_rect(Rect2(p, Vector2(cs, cs)), Pal.GROUT)
			var inset := cs * 0.018
			var col := Pal.PORCELAIN if (x + y) % 2 == 0 else Pal.PORCELAIN_2
			Pal.fill_rrect(self, Rect2(p + Vector2(inset, inset), Vector2(cs - inset * 2, cs - inset * 2)), cs * 0.05, col)


func _draw_exit() -> void:
	var c := cell_center(lv.exit)
	var pulse := 0.5 + 0.5 * sin(_time * 2.2)
	var r := cs * 0.33
	Pal.disc(self, c, r * (1.18 + 0.05 * pulse + 0.14 * win_glow), Color(Pal.GOLD, 0.16 + 0.10 * pulse + 0.2 * win_glow))
	Pal.disc(self, c, r, Pal.PORCELAIN)
	# 皿の見込みに波紋（千鳥の帰る水辺）
	for k in 3:
		var rr := r * (0.30 + 0.24 * k) + sin(_time * 1.6 - k * 0.9) * r * 0.03
		draw_arc(c, rr, 0, TAU, 40, Color(Pal.COBALT, 0.85 - 0.22 * k), cs * 0.022, true)
	Pal.disc(self, c, r * 0.10, Pal.INDIGO)
	draw_arc(c, r, 0, TAU, 48, Pal.INDIGO, cs * 0.035, true)
	draw_arc(c, r * 1.13, 0, TAU, 48, Color(Pal.GOLD, 0.75), cs * 0.018, true)


func _draw_hints() -> void:
	for hnt: Dictionary in hints:
		var d := lv.doors[hnt["door"]]
		var hp := vertex(d.hx, d.hy)
		var a0: float = hnt["from"] * PI / 2
		var a1: float = a0 + hnt["rot"] * PI / 2
		var rad := d.length * cs * 0.92
		var n := 9 * d.length
		for k in range(1, n):
			var a := lerpf(a0, a1, float(k) / n)
			Pal.disc(self, hp + Vector2(cos(a), sin(a)) * rad, cs * 0.014, Color(Pal.COBALT, 0.42))


func _wall_segments() -> Array:
	var segs := []
	for y in lv.h + 1:
		for x in lv.w:
			if lv.wall[lv.h_edge(x, y)] == 1 and (lv.is_walkable(x, y - 1) or lv.is_walkable(x, y)):
				segs.append([vertex(x, y), vertex(x + 1, y)])
	for y in lv.h:
		for x in lv.w + 1:
			if lv.wall[lv.v_edge(x, y)] == 1 and (lv.is_walkable(x - 1, y) or lv.is_walkable(x, y)):
				segs.append([vertex(x, y), vertex(x, y + 1)])
	return segs


func _draw_walls() -> void:
	var segs := _wall_segments()
	var w := cs * 0.115
	var drop := Vector2(0, cs * 0.045)
	for s in segs:
		draw_line(s[0] + drop, s[1] + drop, Pal.SHADOW, w, true)
	for s in segs:
		draw_line(s[0], s[1], Pal.INDIGO, w, true)
		Pal.disc(self, s[0], w * 0.5, Pal.INDIGO)
		Pal.disc(self, s[1], w * 0.5, Pal.INDIGO)
	# 釉薬の艶
	for s in segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var off := Vector2(-w * 0.2, -w * 0.2)
		draw_line(a.lerp(b, 0.08) + off, a.lerp(b, 0.92) + off, Color(1, 1, 1, 0.16), w * 0.16, true)


func _draw_doors() -> void:
	var drop := Vector2(0, cs * 0.07)
	for i in lv.doors.size():
		var d := lv.doors[i]
		draw_set_transform(vertex(d.hx, d.hy) + drop, d_ang[i] + d_wiggle[i], Vector2.ONE)
		Pal.fill_rrect(self, _leaf_rect(d), cs * 0.07, Pal.SHADOW)
	for i in lv.doors.size():
		_draw_leaf(i)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in lv.doors.size():
		var d := lv.doors[i]
		var hp := vertex(d.hx, d.hy)
		var r := cs * 0.105
		Pal.disc(self, hp + Vector2(0, cs * 0.03), r, Pal.SHADOW)
		Pal.disc(self, hp, r, Pal.PORCELAIN)
		draw_arc(hp, r, 0, TAU, 32, Pal.INDIGO, cs * 0.032, true)
		Pal.disc(self, hp, r * (0.42 + 0.25 * d_flash[i]), Pal.GOLD)
		if d_flash[i] > 0.0:
			Pal.disc(self, hp, r * (1.6 + d_flash[i]), Color(Pal.GOLD, 0.25 * d_flash[i]))


func _leaf_rect(d: DoorLogic.Door) -> Rect2:
	var t := cs * 0.24
	var x0 := cs * 0.03
	var x1 := d.length * cs - cs * 0.085
	return Rect2(x0, -t * 0.5, x1 - x0, t)


func _draw_leaf(i: int) -> void:
	var d := lv.doors[i]
	draw_set_transform(vertex(d.hx, d.hy), d_ang[i] + d_wiggle[i], Vector2.ONE)
	var r := _leaf_rect(d)
	var rad := cs * 0.07
	var glow := d_flash[i]
	Pal.fill_rrect(self, r, rad, Pal.PORCELAIN.lerp(Pal.GOLD, glow * 0.35))
	var paint := Pal.DOOR_BLUE.lerp(Pal.GOLD, glow * 0.5)
	# 絵付け面: spin=+1 は局所 +y へ押せる → 絵付けは -y 側。spin=-1 は逆。両面は全面。
	var bands: Array[Rect2] = []
	if d.spin == 0:
		bands.append(r)
	elif d.spin == 1:
		bands.append(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.56)))
	else:
		bands.append(Rect2(r.position + Vector2(0, r.size.y * 0.44), Vector2(r.size.x, r.size.y * 0.56)))
	for b in bands:
		Pal.fill_rrect(self, b, rad, paint)
	# 絵付けの文様（白抜きの連珠）
	var n := maxi(3, int(round(r.size.x / (cs * 0.17))))
	if d.spin == 0:
		for k in n:
			var px := r.position.x + r.size.x * (k + 0.5) / n
			Pal.disc(self, Vector2(px, 0), cs * 0.030, Pal.PORCELAIN)
		draw_line(Vector2(r.position.x + rad, -r.size.y * 0.30), Vector2(r.end.x - rad, -r.size.y * 0.30), Color(Pal.WASH, 0.9), cs * 0.012, true)
		draw_line(Vector2(r.position.x + rad, r.size.y * 0.30), Vector2(r.end.x - rad, r.size.y * 0.30), Color(Pal.WASH, 0.9), cs * 0.012, true)
	else:
		var side := -1.0 if d.spin == 1 else 1.0
		var yy := side * r.size.y * 0.24
		for k in n:
			var px := r.position.x + r.size.x * (k + 0.5) / n
			Pal.disc(self, Vector2(px, yy), cs * 0.022, Pal.PORCELAIN)
	Pal.stroke(self, Pal.rrect(r, rad), Pal.INDIGO_DEEP.lerp(Pal.GOLD, glow * 0.5), maxf(1.5, cs * 0.018))


func _draw_player() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var base := origin + (p_cell + Vector2(0.5, 0.5) + p_nudge) * cs
	var hop := sin(p_hop * PI)
	var u := cs
	draw_colored_polygon(Pal.ellipse(base + Vector2(0, u * 0.20), u * (0.20 - 0.04 * hop), u * 0.06, 24), Color(Pal.SHADOW, 0.22))
	var bob := sin(_time * 2.6) * 0.012 * (0.0 if reduced_motion else 1.0)
	var c := base + Vector2(0, -u * (0.02 + 0.13 * hop + bob))
	draw_set_transform(c, 0.0, Vector2(p_face * (1.0 - 0.06 * hop), 1.0 + 0.08 * hop))
	Pal.chidori(self, u)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
