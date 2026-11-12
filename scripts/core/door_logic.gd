class_name DoorLogic
extends RefCounted
## DOOOOOR の唯一の遷移関数。
## ゲーム本体・ソルバー・テスト・ステージ検証はすべてここの step() だけを使う。
##
## 座標系: セル (x, y) は 0..w-1 / 0..h-1、頂点 (x, y) は 0..w / 0..h、y は下向き。
## 向き: 0=東 1=南 2=西 3=北。+1 回転は画面上の時計回り。
##
## 扉: 蝶番(頂点)から arm 方向へ length マス分の辺を塞ぐ一枚板。
##   押すと、押した向きへ 90 度回る（板の先端が押した向きへ逃げる）。
##   spin = +1 / -1 の扉は絵付け面が片側だけで、その回転方向にしか押せない。
##   spin = 0 は両面絵付けで、どちらからでも押せる。
##   回転先の辺と、回転で掃く範囲の辺に壁か別の扉があれば動かない。
##   長い扉の板は、別の扉の蝶番の柱をまたげない。

const DX: Array[int] = [1, 0, -1, 0]
const DY: Array[int] = [0, 1, 0, -1]
const DIR_CHARS := "ESWN"

enum { OK, WALL, PLAIN_FACE, JAMMED }


class Door:
	var hx: int
	var hy: int
	var arm: int
	var length: int = 1
	var spin: int = 0
	var note: int = 0


class Level:
	var w: int
	var h: int
	var n_h: int
	var n_e: int
	var wall: PackedByteArray
	var walk: PackedByteArray
	var start: int = -1
	var exit: int = -1
	var doors: Array[Door] = []

	func h_edge(x: int, y: int) -> int:
		if x < 0 or x >= w or y < 0 or y > h:
			return -1
		return y * w + x

	func v_edge(x: int, y: int) -> int:
		if x < 0 or x > w or y < 0 or y >= h:
			return -1
		return n_h + y * (w + 1) + x

	## 頂点 (px, py) から d 方向へ伸びる長さ 1 の辺。
	func vertex_edge(px: int, py: int, d: int) -> int:
		match d:
			0: return h_edge(px, py)
			2: return h_edge(px - 1, py)
			1: return v_edge(px, py)
			_: return v_edge(px, py - 1)

	## セル pos から m 方向へ出るときにまたぐ辺。
	func cross_edge(pos: int, m: int) -> int:
		var x := pos % w
		@warning_ignore("integer_division")
		var y := pos / w
		match m:
			0: return v_edge(x + 1, y)
			2: return v_edge(x, y)
			1: return h_edge(x, y + 1)
			_: return h_edge(x, y)

	## 辺の両端の頂点 [x0, y0, x1, y1]。
	func edge_ends(e: int) -> PackedInt32Array:
		if e < n_h:
			@warning_ignore("integer_division")
			var y := e / w
			return PackedInt32Array([e % w, y, e % w + 1, y])
		var k := e - n_h
		@warning_ignore("integer_division")
		var vy := k / (w + 1)
		return PackedInt32Array([k % (w + 1), vy, k % (w + 1), vy + 1])

	func is_walkable(x: int, y: int) -> bool:
		return x >= 0 and x < w and y >= 0 and y < h and walk[y * w + x] == 1

	func initial_arms() -> PackedByteArray:
		var arms := PackedByteArray()
		arms.resize(doors.size())
		for i in doors.size():
			arms[i] = doors[i].arm
		return arms


class Step:
	var result: int = WALL
	var pos: int = -1
	var arms: PackedByteArray
	var door: int = -1      ## 動いた（または動かせなかった）扉
	var rot: int = 0        ## +1 時計回り / -1 反時計回り
	var from_arm: int = -1
	var segment: int = 0    ## 蝶番から何マス目を押したか
	var blocker: int = -1   ## JAMMED のとき、回転を妨げた辺（盤外なら -1）

	func moved() -> bool:
		return result == OK


## ASCII マップ + 扉リスト（辞書）から Level を作る。
## map: 奇数行・奇数列がセル（' ' 床, 'S' 開始, 'E' 出口, '#' 空隙）、
##      偶数行の奇数列は横壁 '-'、奇数行の偶数列は縦壁 '|'。
## doors: [{ "h":[x,y], "arm":"S", "len":1, "face":"W"|"E"|"N"|"S"|"both", "note":0 }]
static func parse(data: Dictionary) -> Level:
	var rows: Array = data["map"]
	var lv := Level.new()
	@warning_ignore("integer_division")
	lv.h = (rows.size() - 1) / 2
	@warning_ignore("integer_division")
	lv.w = (String(rows[0]).length() - 1) / 2
	lv.n_h = lv.w * (lv.h + 1)
	lv.n_e = lv.n_h + (lv.w + 1) * lv.h
	lv.wall.resize(lv.n_e)
	lv.walk.resize(lv.w * lv.h)
	for y in lv.h:
		for x in lv.w:
			var c := _ch(rows, 2 * y + 1, 2 * x + 1)
			lv.walk[y * lv.w + x] = 0 if c == "#" else 1
			if c == "S":
				lv.start = y * lv.w + x
			elif c == "E":
				lv.exit = y * lv.w + x
	for y in lv.h + 1:
		for x in lv.w:
			if _ch(rows, 2 * y, 2 * x + 1) != " " or not lv.is_walkable(x, y - 1) or not lv.is_walkable(x, y):
				lv.wall[lv.h_edge(x, y)] = 1
	for y in lv.h:
		for x in lv.w + 1:
			if _ch(rows, 2 * y + 1, 2 * x) != " " or not lv.is_walkable(x - 1, y) or not lv.is_walkable(x, y):
				lv.wall[lv.v_edge(x, y)] = 1
	var idx := 0
	for d: Dictionary in data.get("doors", []):
		var door := Door.new()
		door.hx = int(d["h"][0])
		door.hy = int(d["h"][1])
		door.arm = DIR_CHARS.find(String(d["arm"]))
		door.length = int(d.get("len", 1))
		var face := String(d.get("face", "both"))
		if face == "both":
			door.spin = 0
		else:
			# 絵付け面が face を向く = face の反対向きへ押せる
			var push_dir := (DIR_CHARS.find(face) + 2) % 4
			door.spin = 1 if (push_dir - door.arm + 4) % 4 == 1 else -1
		door.note = int(d.get("note", idx))
		lv.doors.append(door)
		idx += 1
	return lv


static func _ch(rows: Array, r: int, c: int) -> String:
	if r < 0 or r >= rows.size():
		return " "
	var s := String(rows[r])
	if c < 0 or c >= s.length():
		return " "
	return s[c]


## 扉 d が arm の向きにあるとき塞いでいる辺。
static func leaf_edges(lv: Level, d: Door, arm: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in d.length:
		out.append(lv.vertex_edge(d.hx + DX[arm] * k, d.hy + DY[arm] * k, arm))
	return out


## 辺 → 扉番号（なければ -1）。配置が不正（壁や別の扉と重なる）なら空配列。
static func occupancy(lv: Level, arms: PackedByteArray) -> PackedInt32Array:
	var occ := PackedInt32Array()
	occ.resize(lv.n_e)
	occ.fill(-1)
	for i in lv.doors.size():
		if _crosses_post(lv, i, arms[i]):
			return PackedInt32Array()
		for e in leaf_edges(lv, lv.doors[i], arms[i]):
			if e < 0 or lv.wall[e] == 1 or occ[e] >= 0:
				return PackedInt32Array()
			occ[e] = i
	return occ


## 長い扉 i が arm の向きにあるとき、板の中ほどが別の扉の蝶番の柱に重なるか。
static func _crosses_post(lv: Level, i: int, arm: int) -> bool:
	var d := lv.doors[i]
	if d.length < 2:
		return false
	var mx := d.hx + DX[arm]
	var my := d.hy + DY[arm]
	for j in lv.doors.size():
		if j != i and lv.doors[j].hx == mx and lv.doors[j].hy == my:
			return true
	return false


## 扉が from_arm から to_arm へ回るときに空いていなければならない辺
## （回転先の辺 + 途中で掃く範囲の辺）。
static func sweep_edges(lv: Level, d: Door, from_arm: int, to_arm: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in d.length:
		out.append(lv.vertex_edge(d.hx + DX[to_arm] * k, d.hy + DY[to_arm] * k, to_arm))
	if d.length == 2:
		var ax := d.hx + DX[from_arm]
		var ay := d.hy + DY[from_arm]
		var mx := d.hx + DX[to_arm]
		var my := d.hy + DY[to_arm]
		var cx := ax + DX[to_arm]
		var cy := ay + DY[to_arm]
		out.append(lv.vertex_edge(ax, ay, to_arm))
		out.append(lv.vertex_edge(mx, my, from_arm))
		out.append(lv.vertex_edge(cx, cy, to_arm))
		out.append(lv.vertex_edge(cx, cy, from_arm))
	return out


## 唯一の遷移関数。pos のセルから m 方向へ 1 歩進もうとした結果を返す。
## occ は occupancy(lv, arms) の結果を使い回すための省略可能な引数。
static func step(lv: Level, pos: int, arms: PackedByteArray, m: int, occ: PackedInt32Array = PackedInt32Array()) -> Step:
	var st := Step.new()
	st.arms = arms
	var e := lv.cross_edge(pos, m)
	if e < 0 or lv.wall[e] == 1:
		st.result = WALL
		return st
	if occ.is_empty():
		occ = occupancy(lv, arms)
	if occ.is_empty():
		return st   # 不正な扉配置からは動けない
	var target := pos + DX[m] + DY[m] * lv.w
	var di := occ[e]
	if di < 0:
		st.result = OK
		st.pos = target
		return st
	var d := lv.doors[di]
	var a := arms[di]
	var rot := (m - a + 4) % 4
	st.door = di
	st.from_arm = a
	st.rot = 1 if rot == 1 else -1
	for k in d.length:
		if lv.vertex_edge(d.hx + DX[a] * k, d.hy + DY[a] * k, a) == e:
			st.segment = k
	if d.spin != 0 and d.spin != st.rot:
		st.result = PLAIN_FACE
		return st
	if _crosses_post(lv, di, m):
		st.result = JAMMED
		return st
	for c in sweep_edges(lv, d, a, m):
		if c < 0 or lv.wall[c] == 1 or (occ[c] >= 0 and occ[c] != di):
			st.result = JAMMED
			st.blocker = c
			return st
	var na := arms.duplicate()
	na[di] = m
	st.result = OK
	st.pos = target
	st.arms = na
	return st


static func is_win(lv: Level, pos: int) -> bool:
	return pos == lv.exit
