class_name LevelDB
extends RefCounted
## levels/levels.json の読み込み。ステージの追加は JSON に 1 項目足すだけ。

const PATH := "res://levels/levels.json"

static var _entries: Array = []


static func entries() -> Array:
	if _entries.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f == null:
			push_error("levels.json が開けません")
			return []
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_entries = parsed.get("levels", [])
	return _entries


static func count() -> int:
	return entries().size()


static func entry(i: int) -> Dictionary:
	return entries()[i]


static func level(i: int) -> DoorLogic.Level:
	return DoorLogic.parse(entry(i))


static func title(i: int) -> String:
	var e := entry(i)
	return String(e.get("name_" + Save.lang(), e.get("name_ja", "")))


static func hint(i: int) -> String:
	var e := entry(i)
	return String(e.get("hint_" + Save.lang(), e.get("hint_ja", "")))
