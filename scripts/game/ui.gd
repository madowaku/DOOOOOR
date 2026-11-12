class_name UI
extends RefCounted
## コードで描く UI 部品。画像素材なし。


static func font_of(ci: Control) -> Font:
	return ci.get_theme_default_font()


static func make_label(text: String, size: int, color: Color = Pal.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 押せる部品の共通動作。
class Pressable extends Control:
	signal pressed
	var down := false
	var enabled := true
	var press_k := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		if not enabled:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				down = true
				_animate(1.0)
			elif down:
				down = false
				_animate(0.0)
				if Rect2(Vector2.ZERO, size).grow(12).has_point(event.position):
					pressed.emit()
			accept_event()

	func _animate(to: float) -> void:
		var t := create_tween()
		t.tween_method(_set_press, press_k, to, 0.08)

	func _set_press(v: float) -> void:
		press_k = v
		queue_redraw()


## 白磁の丸ボタン + 線画アイコン。
class RoundButton extends Pressable:
	var kind := "undo"
	var caption := ""
	var muted := false

	func _init(k: String, diameter: float = 96.0, cap: String = "") -> void:
		super()
		kind = k
		caption = cap
		custom_minimum_size = Vector2(diameter, diameter)
		size = custom_minimum_size

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5 * (1.0 - 0.06 * press_k)
		var alpha := 1.0 if enabled else 0.35
		Pal.disc(self, c + Vector2(0, r * 0.10), r, Color(Pal.SHADOW, Pal.SHADOW.a * alpha))
		Pal.disc(self, c, r, Pal.PORCELAIN.lerp(Pal.MIST, press_k))
		draw_arc(c, r - 1.5, 0, TAU, 48, Color(Pal.INDIGO, alpha), 3.0, true)
		draw_arc(c, r - 8.0, 0, TAU, 48, Color(Pal.WASH, alpha), 1.5, true)
		var col := Color(Pal.INDIGO, alpha)
		var u := r / 48.0
		var w := 4.5 * u
		match kind:
			"undo":
				draw_arc(c + Vector2(2, 3) * u, 17 * u, -PI * 0.95, PI * 0.55, 28, col, w, true)
				var tip := c + Vector2(2, 3) * u + Vector2(cos(-PI * 0.95), sin(-PI * 0.95)) * 17 * u
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, -2) * u, tip + Vector2(6, -10) * u, tip + Vector2(5, 8) * u]), col)
			"reset":
				draw_arc(c, 17 * u, -PI * 0.35, PI * 1.25, 30, col, w, true)
				var tip2 := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * 17 * u
				draw_colored_polygon(PackedVector2Array([tip2 + Vector2(-11, -5) * u, tip2 + Vector2(5, -9) * u, tip2 + Vector2(1, 8) * u]), col)
				Pal.disc(self, c, 3.5 * u, col)
			"menu":
				for iy in 3:
					for ix in 3:
						Pal.disc(self, c + Vector2(ix - 1, iy - 1) * 12 * u, 3.6 * u, col)
			"back":
				draw_polyline(PackedVector2Array([c + Vector2(7, -15) * u, c + Vector2(-9, 0) * u, c + Vector2(7, 15) * u]), col, w, true)
			"note":
				draw_colored_polygon(Pal.ellipse(c + Vector2(-6, 13) * u, 9 * u, 6.5 * u, 20), col)
				draw_line(c + Vector2(2, 13) * u, c + Vector2(2, -17) * u, col, w * 0.8, true)
				draw_polyline(PackedVector2Array([c + Vector2(2, -17) * u, c + Vector2(13, -11) * u, c + Vector2(14, -2) * u]), col, w * 0.8, true)
			"sound":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-17, -6) * u, c + Vector2(-9, -6) * u, c + Vector2(1, -15) * u, c + Vector2(1, 15) * u, c + Vector2(-9, 6) * u, c + Vector2(-17, 6) * u]), col)
				if muted:
					draw_line(c + Vector2(8, -8) * u, c + Vector2(20, 8) * u, col, w * 0.8, true)
					draw_line(c + Vector2(20, -8) * u, c + Vector2(8, 8) * u, col, w * 0.8, true)
				else:
					draw_arc(c + Vector2(2, 0) * u, 9 * u, -PI * 0.3, PI * 0.3, 10, col, w * 0.7, true)
					draw_arc(c + Vector2(2, 0) * u, 17 * u, -PI * 0.3, PI * 0.3, 14, col, w * 0.7, true)
		if caption != "":
			var f := UI.font_of(self)
			var fs := 22
			var tw := f.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(c.x - tw * 0.5, size.y + 30), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Pal.INK_SOFT, alpha))


## 文字入りの角丸ボタン。primary は藍地に白。
class PillButton extends Pressable:
	var text := ""
	var primary := false
	var font_size := 34

	func _init(t: String, is_primary: bool = false, sz: Vector2 = Vector2(360, 88)) -> void:
		super()
		text = t
		primary = is_primary
		custom_minimum_size = sz
		size = sz

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size).grow(-3.0 * press_k)
		var rad := r.size.y * 0.5
		Pal.fill_rrect(self, Rect2(r.position + Vector2(0, 6), r.size), rad, Pal.SHADOW)
		var bg := Pal.INDIGO if primary else Pal.PORCELAIN
		Pal.fill_rrect(self, r, rad, bg.lerp(Pal.COBALT if primary else Pal.MIST, press_k))
		Pal.stroke(self, Pal.rrect(r, rad, 10), Pal.INDIGO, 3.0)
		var inner := r.grow(-7.0)
		Pal.stroke(self, Pal.rrect(inner, inner.size.y * 0.5, 10), Color(Pal.WASH, 0.9 if not primary else 0.45), 1.5)
		var f := UI.font_of(self)
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var col := Pal.PORCELAIN if primary else Pal.INDIGO
		draw_string(f, Vector2((size.x - tw) * 0.5, size.y * 0.5 + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


## へや一覧の小皿。
class PlateButton extends Pressable:
	var label := ""
	var cleared := false
	var perfect := false
	var locked := false

	func _init(diameter: float = 124.0) -> void:
		super()
		custom_minimum_size = Vector2(diameter, diameter)
		size = custom_minimum_size

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5 * (1.0 - 0.05 * press_k)
		var a := 0.38 if locked else 1.0
		Pal.disc(self, c + Vector2(0, r * 0.09), r, Color(Pal.SHADOW, Pal.SHADOW.a * a))
		Pal.disc(self, c, r, Pal.PORCELAIN.lerp(Pal.MIST, press_k))
		if cleared:
			# 絵付けの済んだ皿: 縁に藍の帯と連珠
			draw_arc(c, r * 0.86, 0, TAU, 64, Pal.INDIGO, r * 0.25, true)
			for k in 16:
				var ang := TAU * k / 16
				Pal.disc(self, c + Vector2(cos(ang), sin(ang)) * r * 0.86, r * 0.045, Pal.PORCELAIN)
			draw_arc(c, r * 0.70, 0, TAU, 48, Pal.WASH, 1.5, true)
			if perfect:
				Pal.disc(self, c + Vector2(0, r * 0.44), r * 0.075, Pal.GOLD)
		else:
			draw_arc(c, r - 1.5, 0, TAU, 64, Color(Pal.INDIGO, a), 3.0, true)
			draw_arc(c, r * 0.80, 0, TAU, 48, Color(Pal.WASH, a), 1.5, true)
		var f := UI.font_of(self)
		var fs := int(r * (0.50 if label.length() >= 3 else 0.62 if label.length() == 2 else 0.74))
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(c.x - tw * 0.5, c.y + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Pal.INDIGO, a))


## 旋律の短冊。押した扉の音を、高さ順の点で並べる。
class MelodyStrip extends Control:
	var melody: Array = []     # [{note, gap, door}]
	var highlight := -1
	var pop := 1.0
	var placeholder := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_melody(m: Array, animate_last: bool = false) -> void:
		melody = m
		if animate_last:
			pop = 0.0
			var t := create_tween()
			t.tween_method(_set_pop, 0.0, 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		queue_redraw()

	func _set_pop(v: float) -> void:
		pop = v
		queue_redraw()

	func set_highlight(i: int) -> void:
		highlight = i
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pad := 34.0
		Pal.fill_rrect(self, Rect2(0, 0, w, h), 18, Color(Pal.PORCELAIN, 0.75))
		Pal.stroke(self, Pal.rrect(Rect2(0, 0, w, h), 18, 8), Color(Pal.WASH, 0.9), 1.5)
		for k in 3:
			var ly := h * (0.28 + 0.22 * k)
			draw_line(Vector2(pad * 0.6, ly), Vector2(w - pad * 0.6, ly), Color(Pal.WASH, 0.55), 1.0)
		if melody.is_empty():
			if placeholder != "":
				var f := UI.font_of(self)
				var fs := 21
				var tw := f.get_string_size(placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if tw > w - 30:
					fs = int(fs * (w - 30) / tw)
					tw = f.get_string_size(placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(f, Vector2((w - tw) * 0.5, h * 0.5 + fs * 0.36), placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Pal.INK_SOFT)
			return
		# 歩数の間（gap）が音の間隔になる
		var xs: Array[float] = []
		var x := 0.0
		for i in melody.size():
			if i > 0:
				x += 1.0 + 0.45 * minf(float(melody[i]["gap"]), 4.0)
			xs.append(x)
		var span := maxf(x, 1.0)
		var unit := minf(46.0, (w - pad * 2) / span)
		var total := span * unit
		var x0 := (w - total) * 0.5 if melody.size() > 1 else w * 0.5
		var prev := Vector2.ZERO
		for i in melody.size():
			var n: int = melody[i]["note"]
			var p := Vector2(x0 + xs[i] * unit, lerpf(h - 22.0, 22.0, n / 10.0))
			if i > 0:
				draw_line(prev, p, Color(Pal.COBALT, 0.35), 2.0, true)
			prev = p
		for i in melody.size():
			var n2: int = melody[i]["note"]
			var p2 := Vector2(x0 + xs[i] * unit, lerpf(h - 22.0, 22.0, n2 / 10.0))
			var rr := minf(11.0, unit * 0.42)
			if i == melody.size() - 1:
				rr *= pop
			if i == highlight:
				Pal.disc(self, p2, rr * 2.1, Color(Pal.GOLD, 0.35))
				Pal.disc(self, p2, rr * 1.2, Pal.GOLD)
			else:
				Pal.disc(self, p2, rr, Pal.INDIGO)
				Pal.disc(self, p2, rr * 0.38, Pal.PORCELAIN)


## 題字: D + 蝶番つきの O が五つ + R。
class Logo extends Control:
	var swing: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]   # 各 O の扉の回転量（0..）
	var flash: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		for i in 5:
			flash[i] = maxf(0.0, flash[i] - delta * 1.8)
		queue_redraw()

	func _draw() -> void:
		var f := UI.font_of(self)
		var w := size.x
		var unit := w / 7.6
		var cy := size.y * 0.5
		var fs := int(unit * 1.42)
		var dw := f.get_string_size("D", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var rw := f.get_string_size("R", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(unit * 0.72 - dw * 0.5, cy + fs * 0.345), "D", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Pal.INDIGO)
		draw_string(f, Vector2(w - unit * 0.72 - rw * 0.5, cy + fs * 0.345), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Pal.INDIGO)
		for i in 5:
			var c := Vector2(unit * (1.8 + i), cy)
			var r := unit * 0.40
			Pal.disc(self, c + Vector2(0, r * 0.1), r * 1.08, Pal.SHADOW)
			Pal.disc(self, c, r * 1.08, Pal.PORCELAIN)
			draw_arc(c, r, 0, TAU, 56, Pal.INDIGO, unit * 0.115, true)
			draw_arc(c, r * 0.66, 0, TAU, 40, Color(Pal.WASH, 0.9), 1.5, true)
			# 輪の中の小さな扉。蝶番は中心、板は半径方向。
			var ang := (i + swing[i]) * PI / 2 - PI / 2
			var dir := Vector2(cos(ang), sin(ang))
			var nrm := Vector2(-dir.y, dir.x)
			var a := c + dir * r * 0.10
			var b := c + dir * r * 0.60
			var t := r * 0.17
			draw_line(a, b, Pal.PORCELAIN, t, true)
			draw_line(a - nrm * t * 0.25, b - nrm * t * 0.25, Pal.INDIGO.lerp(Pal.GOLD, flash[i]), t * 0.5, true)
			Pal.disc(self, c, r * 0.14, Pal.PORCELAIN)
			draw_arc(c, r * 0.14, 0, TAU, 20, Pal.INDIGO, 2.5, true)
			Pal.disc(self, c, r * (0.065 + 0.05 * flash[i]), Pal.GOLD)


## タイトルの千鳥。ぴょこぴょこ跳ねる。
class Mascot extends Control:
	var t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var u := size.y * 1.25
		var c := size * 0.5
		var hop := absf(sin(t * 2.4))
		hop = hop * hop
		# 波紋
		for k in 3:
			var ph := fmod(t * 0.45 + k / 3.0, 1.0)
			draw_arc(c + Vector2(0, u * 0.22), u * (0.25 + 0.55 * ph), PI * 1.08, PI * 1.92, 28, Color(Pal.COBALT, 0.4 * (1.0 - ph)), 2.0, true)
		draw_colored_polygon(Pal.ellipse(c + Vector2(0, u * 0.22), u * (0.20 - 0.05 * hop), u * 0.05, 24), Color(Pal.SHADOW, 0.2))
		draw_set_transform(c + Vector2(0, -u * 0.12 * hop), 0.0, Vector2(1.0 - 0.05 * hop, 1.0 + 0.06 * hop))
		Pal.chidori(self, u)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 背景: 生成りの紙 + うっすら青海波。
class Backdrop extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Pal.PAPER)
		Pal.seigaiha(self, Rect2(0, size.y - 190, size.x, 190), 46.0, Color(Pal.COBALT, 0.085), 2.0)
		Pal.seigaiha(self, Rect2(0, -46, size.x, 92), 46.0, Color(Pal.COBALT, 0.05), 2.0)
