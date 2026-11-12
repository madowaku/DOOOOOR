extends Node
## 全ステージの自動検証。ゲームと同じ DoorLogic.step() で状態探索する。
##   godot --headless --path . res://tools/validate.tscn            … 検証してレポートを書く
##   godot --headless --path . res://tools/validate.tscn -- --update … par と solution を levels.json に書き戻す

const REPORT_PATH := "res://docs/validation/report.json"


func _ready() -> void:
	var update := "--update" in OS.get_cmdline_user_args()
	var entries := LevelDB.entries()
	var report := []
	var failures := 0
	print("room  size  doors  par  pushes  states  dead%  result")
	for i in entries.size():
		var e: Dictionary = entries[i]
		var lv := DoorLogic.parse(e)
		var rep := DoorSolver.solve(lv)
		var problems: Array[String] = []
		if not rep.valid:
			problems.append(rep.error)
		elif not rep.solvable:
			problems.append("unsolvable")
		else:
			if update:
				e["par"] = rep.path.length()
				e["solution"] = rep.path
			if int(e.get("par", -1)) != rep.path.length():
				problems.append("par %s != optimal %d" % [e.get("par", "?"), rep.path.length()])
			var witness := String(e.get("solution", ""))
			var rr := DoorSolver.replay(lv, witness)
			if not rr["ok"]:
				problems.append("stored solution does not reach the exit")
			elif witness.length() != rep.path.length():
				problems.append("stored solution is not optimal")
		var used := {}
		for d in rep.pushes:
			used[d] = true
		var row := {
			"index": i + 1,
			"id": e.get("id", ""),
			"name": e.get("name_ja", ""),
			"size": "%dx%d" % [lv.w, lv.h],
			"doors": lv.doors.size(),
			"doors_used_in_shortest": used.size(),
			"par_moves": rep.path.length(),
			"pushes": rep.pushes.size(),
			"push_order": rep.pushes,
			"reachable_states": rep.states,
			"dead_states": rep.dead_states,
			"solution": rep.path,
			"ok": problems.is_empty(),
			"problems": problems,
		}
		report.append(row)
		if not problems.is_empty():
			failures += 1
		print("%3d  %s  %4d  %4d  %5d  %7d  %4d   %s" % [
			i + 1, row["size"], lv.doors.size(), rep.path.length(), rep.pushes.size(), rep.states,
			int(round(100.0 * rep.dead_states / maxi(1, rep.states))),
			"OK" if problems.is_empty() else "FAIL: " + ", ".join(problems)])
	var out := {"engine": Engine.get_version_info()["string"], "levels": report, "failures": failures}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/validation"))
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  ", false))
	f.close()
	if update:
		var lf := FileAccess.open(LevelDB.PATH, FileAccess.WRITE)
		lf.store_string(_format_levels(entries))
		lf.close()
		print("levels.json updated")
	print("%d rooms, %d failures" % [entries.size(), failures])
	get_tree().quit(1 if failures > 0 else 0)


## 手で編集しやすい形（マップは 1 行 1 文字列）で書き出す。
## JSON の数値は float で読まれるので、整数は整数に戻して書く。
func _norm(v: Variant) -> Variant:
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		var out := []
		for x: Variant in v:
			out.append(_norm(x))
		return out
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[k] = _norm(v[k])
		return d
	return v


func _format_levels(raw: Array) -> String:
	var entries: Array = _norm(raw)
	var parts: Array[String] = []
	for e: Dictionary in entries:
		var lines: Array[String] = []
		for k: String in e:
			if k == "map":
				var rows: Array[String] = []
				for r: String in e[k]:
					rows.append("      " + JSON.stringify(r))
				lines.append("    \"map\": [\n" + ",\n".join(rows) + "\n    ]")
			elif k == "doors":
				var ds: Array[String] = []
				for d: Dictionary in e[k]:
					ds.append("      " + JSON.stringify(d, "", false))
				lines.append("    \"doors\": [\n" + ",\n".join(ds) + "\n    ]")
			else:
				lines.append("    %s: %s" % [JSON.stringify(k), JSON.stringify(e[k])])
		parts.append("  {\n" + ",\n".join(lines) + "\n  }")
	return "{\"levels\": [\n" + ",\n".join(parts) + "\n]}\n"
