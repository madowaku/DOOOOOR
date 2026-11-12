class_name Pal
extends RefCounted
## 染付（白磁 × 呉須の藍）のパレットと描画の小道具。

const PAPER := Color("f4f1ea")        # 背景の生成り
const PORCELAIN := Color("fcfbf7")    # 白磁
const PORCELAIN_2 := Color("f3f0e8")  # 白磁（市松の片方）
const GROUT := Color("d9dde8")        # 目地
const INDIGO := Color("1f3a7a")       # 呉須の濃
const INDIGO_DEEP := Color("152a5c")
const COBALT := Color("3d5fa8")       # 呉須の中
const DOOR_BLUE := Color("2c58bd")    # 扉の絵付け（壁より明るい瑠璃）
const WASH := Color("b9c7e3")         # 薄だみ
const MIST := Color("dde4f2")
const GOLD := Color("c9a14a")         # 金継ぎ
const INK := Color("22305a")          # 文字
const INK_SOFT := Color("6b7799")
const SHADOW := Color(0.10, 0.16, 0.36, 0.16)


static func ellipse(center: Vector2, rx: float, ry: float, n: int = 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## 角丸長方形の頂点。
static func rrect(r: Rect2, radius: float, seg: int = 6) -> PackedVector2Array:
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[r.position + Vector2(r.size.x - rad, rad), -PI / 2],
		[r.position + Vector2(r.size.x - rad, r.size.y - rad), 0.0],
		[r.position + Vector2(rad, r.size.y - rad), PI / 2],
		[r.position + Vector2(rad, rad), PI],
	]
	for c in corners:
		for i in seg + 1:
			var a: float = c[1] + (PI / 2) * i / seg
			pts.append(c[0] + Vector2(cos(a), sin(a)) * rad)
	return pts


static func fill(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	ci.draw_colored_polygon(pts, color)


static func stroke(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, color, width, true)


static func fill_rrect(ci: CanvasItem, r: Rect2, radius: float, color: Color) -> void:
	ci.draw_colored_polygon(rrect(r, radius), color)


## 青海波。rect を覆うように同心円弧のうろこを並べる。
static func seigaiha(ci: CanvasItem, rect: Rect2, unit: float, color: Color, width: float) -> void:
	var row := 0
	var y := rect.position.y
	while y < rect.end.y + unit:
		var x := rect.position.x - (unit if row % 2 == 1 else 0.0)
		while x < rect.end.x + unit:
			for k in 3:
				ci.draw_arc(Vector2(x, y), unit * (1.0 - k * 0.3), PI, TAU, 18, color, width, true)
			x += unit * 2.0
		y += unit * 0.5
		row += 1


## アンチエイリアスつきの塗り円。
static func disc(ci: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	ci.draw_circle(pos, radius, color, true, -1.0, true)


## 千鳥（染付の定番文様）。原点中心・右向き、u = 1 マスの大きさ。
## 呼び出し側が draw_set_transform で位置と向きを決める。
static func chidori(ci: CanvasItem, u: float) -> void:
	var body := PackedVector2Array()
	for k in 36:
		var a := TAU * k / 36
		var rx := 0.235 + 0.035 * cos(a)   # 前がふっくら
		body.append(Vector2(cos(a) * rx * u, sin(a) * 0.185 * u))
	var tail := PackedVector2Array([Vector2(-0.17, -0.05) * u, Vector2(-0.33, -0.13) * u, Vector2(-0.30, 0.00) * u, Vector2(-0.17, 0.06) * u])
	fill(ci, tail, INDIGO)
	stroke(ci, tail, INDIGO, 1.0)
	fill(ci, body, PORCELAIN)
	stroke(ci, body, INDIGO, maxf(2.0, u * 0.028))
	var wing := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20
		wing.append(Vector2(-0.055 + cos(a) * 0.115, 0.02 + sin(a) * 0.075 - 0.03 * cos(a)) * u)
	fill(ci, wing, INDIGO)
	stroke(ci, wing, INDIGO, 1.0)
	ci.draw_arc(Vector2(-0.055, 0.02) * u, u * 0.055, PI * 0.15, PI * 0.85, 10, Color(WASH, 0.9), maxf(1.0, u * 0.012), true)
	var beak := PackedVector2Array([Vector2(0.255, -0.045) * u, Vector2(0.345, -0.012) * u, Vector2(0.255, 0.018) * u])
	fill(ci, beak, GOLD)
	stroke(ci, beak, GOLD, 1.0)
	disc(ci, Vector2(0.15, -0.062) * u, u * 0.024, INDIGO_DEEP)
