class_name Loc
extends RefCounted
## 最小限の日英テキスト。

const TEXT := {
	"room_n": {"ja": "%sの間", "en": "Room %s"},
	"subtitle": {"ja": "ドアドアめぐり", "en": "a porcelain door puzzle"},
	"start": {"ja": "はじめる", "en": "Play"},
	"continue": {"ja": "つづきから", "en": "Continue"},
	"stages": {"ja": "へや一覧", "en": "Rooms"},
	"select_title": {"ja": "へや一覧", "en": "Rooms"},
	"cleared_of": {"ja": "%d / %d 開通", "en": "%d / %d cleared"},
	"moves": {"ja": "%d 歩", "en": "%d steps"},
	"best": {"ja": "最短 %d 歩", "en": "shortest: %d"},
	"your_best": {"ja": "自己ベスト %d 歩", "en": "your best: %d"},
	"clear": {"ja": "開通", "en": "Through!"},
	"clear_shortest": {"ja": "最短の道すじ", "en": "Shortest path"},
	"next": {"ja": "つぎのへや", "en": "Next room"},
	"retry": {"ja": "もういちど", "en": "Replay"},
	"listen": {"ja": "旋律を聴く", "en": "Hear it again"},
	"all_clear": {"ja": "すべてのへやを巡りました", "en": "You toured every room"},
	"to_rooms": {"ja": "へや一覧へ", "en": "Rooms"},
	"undo": {"ja": "もどす", "en": "Undo"},
	"reset": {"ja": "はじめから", "en": "Restart"},
	"chapter_1": {"ja": "片面の扉", "en": "One painted face"},
	"chapter_2": {"ja": "両面の扉", "en": "Two painted faces"},
	"chapter_3": {"ja": "長い扉", "en": "Long doors"},
	"chapter_4": {"ja": "めぐり", "en": "The tour"},
	"melody_empty": {"ja": "扉を押すと音が鳴り、道すじが旋律になります", "en": "Each door sings. Your route becomes a melody."},
}

const KANJI := ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]


static func t(key: String) -> String:
	var e: Dictionary = TEXT.get(key, {})
	return String(e.get(Save.lang(), e.get("en", key)))


## 1..99 → 漢数字（ja）/ 算用数字（en）
static func num(n: int) -> String:
	if Save.lang() != "ja":
		return str(n)
	if n <= 10:
		return KANJI[n]
	@warning_ignore("integer_division")
	var tens := n / 10
	var ones := n % 10
	var s := ""
	if tens > 1:
		s += KANJI[tens]
	s += "十"
	if ones > 0:
		s += KANJI[ones]
	return s
