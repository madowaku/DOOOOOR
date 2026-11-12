class_name DoorSolver
extends RefCounted
## 状態探索（幅優先）によるステージ検証。遷移は DoorLogic.step() だけを使う。


class Report:
	var valid: bool = false        ## 初期配置が物理的に正しいか
	var solvable: bool = false
	var states: int = 0            ## 到達可能な状態数
	var dead_states: int = 0       ## 出口へ戻れない状態数（詰み。アンドゥで復帰）
	var path: String = ""          ## 最短手順（E/S/W/N）
	var pushes: Array[int] = []    ## 最短手順で押した扉の順番
	var error: String = ""


static func _encode(lv: DoorLogic.Level, pos: int, arms: PackedByteArray) -> int:
	var cfg := 0
	for i in range(arms.size() - 1, -1, -1):
		cfg = cfg * 4 + arms[i]
	return cfg * (lv.w * lv.h) + pos


static func _decode_arms(lv: DoorLogic.Level, key: int) -> PackedByteArray:
	@warning_ignore("integer_division")
	var cfg := key / (lv.w * lv.h)
	var arms := PackedByteArray()
	arms.resize(lv.doors.size())
	for i in lv.doors.size():
		arms[i] = cfg % 4
		@warning_ignore("integer_division")
		cfg = cfg / 4
	return arms


static func solve(lv: DoorLogic.Level, analyze_dead: bool = true) -> Report:
	var rep := Report.new()
	if lv.start < 0 or lv.exit < 0:
		rep.error = "start/exit missing"
		return rep
	var arms0 := lv.initial_arms()
	if DoorLogic.occupancy(lv, arms0).is_empty() and lv.n_e > 0:
		rep.error = "initial door placement overlaps a wall or another door"
		return rep
	rep.valid = true
	var cells := lv.w * lv.h
	var root := _encode(lv, lv.start, arms0)
	var came := {root: -1}          # key -> parent_key * 4 + move
	var queue := PackedInt64Array([root])
	var occ_cache := {}
	var preds := {}                 # key -> PackedInt64Array（詰み解析用）
	var goals := PackedInt64Array()
	var head := 0
	while head < queue.size():
		var key := queue[head]
		head += 1
		var pos := key % cells
		if pos == lv.exit:
			goals.append(key)
			continue
		@warning_ignore("integer_division")
		var cfg := key / cells
		var arms := _decode_arms(lv, key)
		var occ: PackedInt32Array
		if occ_cache.has(cfg):
			occ = occ_cache[cfg]
		else:
			occ = DoorLogic.occupancy(lv, arms)
			occ_cache[cfg] = occ
		for m in 4:
			var st := DoorLogic.step(lv, pos, arms, m, occ)
			if not st.moved():
				continue
			var nk := _encode(lv, st.pos, st.arms)
			if analyze_dead:
				if preds.has(nk):
					preds[nk].append(key)
				else:
					preds[nk] = PackedInt64Array([key])
			if came.has(nk):
				continue
			came[nk] = key * 4 + m
			queue.append(nk)
	rep.states = came.size()
	if goals.is_empty():
		return rep
	rep.solvable = true
	# 最短手順の復元（BFS なので最初に見つかった出口が最短）
	var k := goals[0]
	var moves: Array[int] = []
	while came[k] != -1:
		var v: int = came[k]
		moves.append(v % 4)
		@warning_ignore("integer_division")
		k = v / 4
	moves.reverse()
	var pos2 := lv.start
	var arms2 := arms0
	for m in moves:
		rep.path += DoorLogic.DIR_CHARS[m]
		var st2 := DoorLogic.step(lv, pos2, arms2, m)
		if st2.door >= 0:
			rep.pushes.append(st2.door)
		pos2 = st2.pos
		arms2 = st2.arms
	if analyze_dead:
		var alive := {}
		var stack := goals.duplicate()
		for g in goals:
			alive[g] = true
		while not stack.is_empty():
			var cur := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			if preds.has(cur):
				for p in preds[cur]:
					if not alive.has(p):
						alive[p] = true
						stack.append(p)
		rep.dead_states = rep.states - alive.size()
	return rep


## 手順文字列を実行し、出口に着いたかを返す（ウォークスルーの再生検証）。
static func replay(lv: DoorLogic.Level, path: String) -> Dictionary:
	var pos := lv.start
	var arms := lv.initial_arms()
	var pushes: Array[int] = []
	for i in path.length():
		var m := DoorLogic.DIR_CHARS.find(path[i])
		var st := DoorLogic.step(lv, pos, arms, m)
		if not st.moved():
			return {"ok": false, "at": i, "pushes": pushes}
		if st.door >= 0:
			pushes.append(st.door)
		pos = st.pos
		arms = st.arms
	return {"ok": DoorLogic.is_win(lv, pos), "at": path.length(), "pushes": pushes}
