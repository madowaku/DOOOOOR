extends Node
## DoorLogic / DoorSolver の単体テスト。
##   godot --headless --path . res://tests/run_tests.tscn

var _fails := 0
var _count := 0


func check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fails += 1
		printerr("FAIL: ", what)


func _lv(map: Array, doors: Array) -> DoorLogic.Level:
	return DoorLogic.parse({"map": map, "doors": doors})


func _ready() -> void:
	_test_walk_and_walls()
	_test_painted_and_plain_face()
	_test_ratchet_full_turn()
	_test_two_faced_door()
	_test_jam_by_wall_and_door()
	_test_long_door()
	_test_purity()
	_test_solver()
	_test_shipped_levels()
	print("%d checks, %d failures" % [_count, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


const OPEN3 := [
	"+-+-+-+",
	"|     |",
	"+ + + +",
	"|S    |",
	"+ + + +",
	"|    E|",
	"+-+-+-+"]


func _test_walk_and_walls() -> void:
	var lv := _lv(OPEN3, [])
	check(lv.w == 3 and lv.h == 3, "size parsed")
	check(lv.start == 3 and lv.exit == 8, "start/exit parsed")
	var a := lv.initial_arms()
	check(DoorLogic.step(lv, 3, a, 2).result == DoorLogic.WALL, "outer wall blocks")
	var st := DoorLogic.step(lv, 3, a, 0)
	check(st.moved() and st.pos == 4 and st.door == -1, "free walk east")
	var lv2 := _lv(["+-+-+", "|S|E|", "+-+-+"], [])
	check(DoorLogic.step(lv2, 0, lv2.initial_arms(), 0).result == DoorLogic.WALL, "inner wall blocks")
	var lv3 := _lv(["+-+-+-+", "|S # E|", "+-+-+-+"], [])
	check(DoorLogic.step(lv3, 0, lv3.initial_arms(), 0).result == DoorLogic.WALL, "void cell is not walkable")


func _test_painted_and_plain_face() -> void:
	# 蝶番 (1,1)、板は北向き = セル(0,0)と(1,0)の間。絵付け面は西。
	var lv := _lv(OPEN3, [{"h": [1, 1], "arm": "N", "face": "W"}])
	var a := lv.initial_arms()
	var st := DoorLogic.step(lv, 0, a, 0)
	check(st.moved() and st.pos == 1 and st.door == 0, "painted face can be pushed")
	check(st.arms[0] == 0 and st.rot == 1, "leaf swings toward the push (N -> E, clockwise)")
	check(a[0] == 3, "input arms are not mutated")
	# 反対側（東）からは無地の面
	var back := DoorLogic.step(lv, 1, a, 2)
	check(back.result == DoorLogic.PLAIN_FACE and back.door == 0, "plain face cannot be pushed")
	# 回ったあと、板はセル(1,0)と(1,1)の間を塞ぐ。絵付け面は北（掃いたセル）を向く
	check(DoorLogic.step(lv, 4, st.arms, 3).result == DoorLogic.PLAIN_FACE, "after the swing the plain face blocks from the south")
	check(DoorLogic.step(lv, 1, st.arms, 2).moved(), "the old doorway is now open")


func _test_ratchet_full_turn() -> void:
	var lv := _lv(OPEN3, [{"h": [1, 1], "arm": "N", "face": "W"}])
	var pos := 0
	var arms := lv.initial_arms()
	for m: int in [0, 1, 2, 3]:
		var st := DoorLogic.step(lv, pos, arms, m)
		check(st.moved() and st.door == 0, "ratchet push %d" % m)
		pos = st.pos
		arms = st.arms
	check(pos == 0 and arms[0] == 3, "four pushes bring player and leaf back")


func _test_two_faced_door() -> void:
	var lv := _lv(OPEN3, [{"h": [1, 1], "arm": "N", "face": "both"}])
	var a := lv.initial_arms()
	var e := DoorLogic.step(lv, 0, a, 0)
	check(e.moved() and e.arms[0] == 0 and e.rot == 1, "two-faced: push east swings clockwise")
	var w := DoorLogic.step(lv, 1, a, 2)
	check(w.moved() and w.arms[0] == 2 and w.rot == -1, "two-faced: push west swings counter-clockwise")
	# 押し戻し: 東へ押したあと、南側（セル(1,1)）から北へ押すと元に戻る
	var back := DoorLogic.step(lv, 4, e.arms, 3)
	check(back.moved() and back.arms[0] == 3, "two-faced: pushing back restores the leaf")


func _test_jam_by_wall_and_door() -> void:
	# 回転先に壁
	var lv := _lv([
		"+-+-+",
		"|S  |",
		"+ +-+",
		"|  E|",
		"+-+-+"], [{"h": [1, 1], "arm": "N", "face": "W"}])
	var jam := DoorLogic.step(lv, 0, lv.initial_arms(), 0)
	check(jam.result == DoorLogic.JAMMED, "swing into a wall is jammed")
	check(jam.blocker == lv.h_edge(1, 1) and lv.edge_ends(jam.blocker) == PackedInt32Array([1, 1, 2, 1]), "the blocking edge is reported")
	# 回転先に別の扉
	var lv2 := _lv(OPEN3, [
		{"h": [1, 1], "arm": "N", "face": "W"},
		{"h": [2, 1], "arm": "W", "face": "N"}])
	var a2 := lv2.initial_arms()
	check(not DoorLogic.occupancy(lv2, a2).is_empty(), "two doors on different edges are valid")
	check(DoorLogic.step(lv2, 0, a2, 0).result == DoorLogic.JAMMED, "swing into another leaf is jammed")
	# 邪魔な扉を先に動かせば回る
	var clear := DoorLogic.step(lv2, 1, a2, 1)
	check(clear.moved() and clear.door == 1, "the blocking door can be moved first")
	check(DoorLogic.step(lv2, 0, clear.arms, 0).moved(), "then the first door swings")
	# 同じ辺に 2 枚は不正な初期配置
	var bad := _lv(OPEN3, [
		{"h": [1, 1], "arm": "E", "face": "N"},
		{"h": [2, 1], "arm": "W", "face": "N"}])
	check(DoorLogic.occupancy(bad, bad.initial_arms()).is_empty(), "overlapping leaves are rejected")
	check(not DoorSolver.solve(bad).valid, "solver reports invalid placement")


const OPEN4 := [
	"+-+-+-+-+",
	"|S      |",
	"+ + + + +",
	"|       |",
	"+ + + + +",
	"|       |",
	"+ + + + +",
	"|      E|",
	"+-+-+-+-+"]


func _test_long_door() -> void:
	# 蝶番 (1,2)、長さ 2 で東向き = セル(1,1)|(1,2) と (2,1)|(2,2) の間。
	var door := {"h": [1, 2], "arm": "E", "len": 2, "face": "both"}
	var lv := _lv(OPEN4, [door])
	var a := lv.initial_arms()
	check(DoorLogic.leaf_edges(lv, lv.doors[0], 0).size() == 2, "long leaf covers two edges")
	var near := DoorLogic.step(lv, 5, a, 1)
	check(near.moved() and near.segment == 0 and near.arms[0] == 1, "long door pushed at the hinge segment")
	var far := DoorLogic.step(lv, 6, a, 1)
	check(far.moved() and far.segment == 1 and far.pos == 10, "long door pushed at the far segment")
	# 掃く範囲の内側に壁があると回らない（軌道の途中も判定）
	var blocked_map := OPEN4.duplicate()
	blocked_map[5] = "|   |   |"   # セル(1,2)と(2,2)の間に壁
	var lv2 := _lv(blocked_map, [door])
	check(DoorLogic.step(lv2, 5, lv2.initial_arms(), 1).result == DoorLogic.JAMMED, "wall inside the swept quarter jams a long door")
	# 掃く範囲の外周（半径 2 の外）の壁は関係ない
	var outer_map := OPEN4.duplicate()
	outer_map[7] = "|     | |"   # セル(2,3)と(3,3)の間
	var lv3 := _lv(outer_map, [door])
	check(DoorLogic.step(lv3, 5, lv3.initial_arms(), 1).moved(), "wall outside the sweep does not matter")
	# 掃く範囲にある別の扉
	var lv4 := _lv(OPEN4, [door, {"h": [2, 3], "arm": "W", "face": "both"}])
	check(DoorLogic.step(lv4, 5, lv4.initial_arms(), 1).result == DoorLogic.JAMMED, "another leaf inside the sweep jams a long door")
	# 板が別の扉の蝶番の柱をまたぐ向きには回れない
	var post := _lv(OPEN4, [door, {"h": [1, 3], "arm": "W", "face": "both"}])
	check(not DoorLogic.occupancy(post, post.initial_arms()).is_empty(), "a hinge post beside a long door is a legal start")
	var jam_post := DoorLogic.step(post, 5, post.initial_arms(), 1)
	check(jam_post.result == DoorLogic.JAMMED and jam_post.blocker == -1, "a long leaf cannot come to rest across another hinge post")
	var across := _lv(OPEN4, [door, {"h": [2, 2], "arm": "N", "face": "both"}])
	check(DoorLogic.occupancy(across, across.initial_arms()).is_empty(), "a long leaf lying across a hinge post is an illegal start")
	# 盤の端にはみ出す回転は不可
	var edge := _lv(OPEN4, [{"h": [1, 3], "arm": "E", "len": 2, "face": "both"}])
	check(DoorLogic.step(edge, 9, edge.initial_arms(), 1).result == DoorLogic.JAMMED, "long door cannot swing out of the board")


func _test_purity() -> void:
	var lv := _lv(OPEN3, [{"h": [1, 1], "arm": "N", "face": "both"}])
	var a := lv.initial_arms()
	var s1 := DoorLogic.step(lv, 0, a, 0)
	var s2 := DoorLogic.step(lv, 0, a, 0)
	check(s1.pos == s2.pos and s1.arms == s2.arms and a[0] == 3, "step is pure and repeatable")
	var s3 := DoorLogic.step(lv, s1.pos, s1.arms, 2)
	check(s3.moved() and s3.pos == 0 and s3.arms == s1.arms, "walking back does not disturb the leaf")


func _test_solver() -> void:
	var lv := _lv([
		"+-+-+-+",
		"|S    |",
		"+-+ + +",
		"|#|  E|",
		"+-+-+-+"], [{"h": [1, 1], "arm": "N", "face": "W"}])
	var rep := DoorSolver.solve(lv)
	check(rep.valid and rep.solvable, "simple level is solvable")
	check(rep.path.length() == 3, "shortest path found (got %s)" % rep.path)
	check(rep.pushes == [0], "push order recorded")
	check(DoorSolver.replay(lv, rep.path)["ok"], "witness replays through the same step()")
	check(not DoorSolver.replay(lv, "E")["ok"], "incomplete path is not a win")
	var closed := _lv(["+-+-+", "|S|E|", "+-+-+"], [])
	check(not DoorSolver.solve(closed).solvable, "walled-off exit is unsolvable")
	var open := _lv(["+-+-+", "|S  |", "+ + +", "|  E|", "+-+-+"], [])
	check(DoorSolver.solve(open).path.length() == 2, "open room: two steps")


func _test_shipped_levels() -> void:
	var ids := {}
	for i in LevelDB.count():
		var e := LevelDB.entry(i)
		var lv := DoorLogic.parse(e)
		var label := "room %d" % (i + 1)
		check(not ids.has(e["id"]), label + ": unique id")
		ids[e["id"]] = true
		check(lv.start >= 0 and lv.exit >= 0, label + ": has start and exit")
		check(not DoorLogic.occupancy(lv, lv.initial_arms()).is_empty() or lv.doors.is_empty(), label + ": legal initial doors")
		for d in lv.doors:
			check(d.note >= 0 and d.note < 11, label + ": note in range")
		var sol := String(e.get("solution", ""))
		var rr := DoorSolver.replay(lv, sol)
		check(rr["ok"], label + ": stored solution reaches the exit")
		check(sol.length() == int(e.get("par", -1)), label + ": par matches stored solution")
		check(String(e.get("name_ja", "")) != "" and String(e.get("name_en", "")) != "", label + ": has names")
