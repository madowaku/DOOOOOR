extends Node
## 進行状況と設定の保存（autoload: Save）。

const PATH := "user://dooooor_save.json"

var data := {
	"cleared": {},   # level id -> { "moves": int, "melody": [[note, gap], ...] }
	"sound": true,
	"lang": "",
	"last": 0,
}
var disabled := false  # テスト/スクリーンショット時は書き込まない


func _ready() -> void:
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				for k: String in parsed:
					data[k] = parsed[k]
	if String(data["lang"]) == "":
		data["lang"] = "ja" if OS.get_locale_language() == "ja" else "en"


func write() -> void:
	if disabled:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func is_cleared(id: String) -> bool:
	return data["cleared"].has(id)


func cleared_count() -> int:
	return data["cleared"].size()


func best_moves(id: String) -> int:
	if not is_cleared(id):
		return -1
	return int(data["cleared"][id].get("moves", -1))


func melody_of(id: String) -> Array:
	if not is_cleared(id):
		return []
	return data["cleared"][id].get("melody", [])


## クリアを記録する。自己ベスト更新なら true。
func record_clear(id: String, moves: int, melody: Array) -> bool:
	var prev := best_moves(id)
	var better := prev < 0 or moves < prev
	var entry := {"moves": moves if better else prev, "melody": melody}
	data["cleared"][id] = entry
	write()
	return better


func lang() -> String:
	return String(data["lang"])


func set_lang(l: String) -> void:
	data["lang"] = l
	write()


func sound_on() -> bool:
	return bool(data["sound"])


func set_sound(on: bool) -> void:
	data["sound"] = on
	write()
