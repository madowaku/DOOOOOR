extends Node
## 陶器の音（autoload: Sfx）。すべて起動時にコードで合成する。素材ファイルなし。
##
## 音階は D の陽音階（D E G A B）。どの順に鳴らしても濁らないので、
## プレイヤーの解法がそのまま旋律になる。

const RATE := 32000
const SCALE_SEMITONES: Array[int] = [0, 2, 5, 7, 9]   # D E G A B
const BASE_FREQ := 293.665                             # D4
const NOTE_COUNT := 11                                 # D4 .. D6

var _notes: Array[AudioStreamWAV] = []
var _tok: AudioStreamWAV
var _tick: AudioStreamWAV
var _bowl: AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _ready_count := 0
var _mutex := Mutex.new()
var _group := -1
var _abort := false
var _todo: Array[int] = []


func _ready() -> void:
	_notes.resize(NOTE_COUNT)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# 合成は裏で行い、できた音から鳴らせるようにする
	if OS.has_feature("threads"):
		_group = WorkerThreadPool.add_group_task(_bake, NOTE_COUNT + 1)
	else:
		# スレッドなしの Web 版: 1 フレームに 1 音ずつ焼く（よく使う中音域から）
		for i: int in [4, 5, 7, 3, 6, 8, 9, 2, NOTE_COUNT, 0, 1, 10]:
			_todo.append(i)


func _process(_delta: float) -> void:
	if _todo.is_empty():
		set_process(false)
		return
	_bake(_todo.pop_front())


func _exit_tree() -> void:
	# 合成中に終了しても、スレッドが解放済みのノードに触れないよう待つ
	_abort = true
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1


func _bake(i: int) -> void:
	if i < NOTE_COUNT:
		_bake_note(i)
	else:
		_bake_misc()


static func note_freq(i: int) -> float:
	@warning_ignore("integer_division")
	var octave := i / 5
	var semis := SCALE_SEMITONES[i % 5] + 12 * octave
	return BASE_FREQ * pow(2.0, semis / 12.0)


func _bake_note(i: int) -> void:
	var s := _porcelain(note_freq(i), 1.1, 1.0)
	_mutex.lock()
	_notes[i] = s
	_ready_count += 1
	_mutex.unlock()


func _bake_misc() -> void:
	var tok := _thud(190.0, 0.12)
	var tick := _porcelain(1480.0, 0.07, 0.25)
	var bowl := _porcelain(BASE_FREQ * 0.5, 2.4, 2.2)
	_mutex.lock()
	_tok = tok
	_tick = tick
	_bowl = bowl
	_mutex.unlock()


## 磁器を弾いた音: 非整数倍音 + ごく短い打撃ノイズ。
func _porcelain(freq: float, dur: float, sustain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var ratios: Array[float] = [1.0, 1.004, 2.76, 5.40, 8.93]
	var amps: Array[float] = [1.0, 0.35, 0.42, 0.20, 0.08]
	var decays: Array[float] = [0.30, 0.34, 0.12, 0.06, 0.03]
	var scale_t := sustain * pow(440.0 / freq, 0.45)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq * 10.0)
	var steps: Array[float] = []
	var ks: Array[float] = []
	var total := 0.0
	for p in ratios.size():
		var f := freq * ratios[p]
		if f > RATE * 0.45:
			amps[p] = 0.0
		steps.append(TAU * f / RATE)
		ks.append(1.0 / (decays[p] * scale_t * RATE))
		total += amps[p]
	for i in n:
		if _abort:
			break
		var v := 0.0
		for p in ratios.size():
			if amps[p] > 0.0:
				v += amps[p] * exp(-i * ks[p]) * sin(steps[p] * i)
		v /= total
		if i < 160:
			v += rng.randf_range(-0.5, 0.5) * (1.0 - i / 160.0) * 0.35   # 打撃の「カッ」
			v *= minf(1.0, i / 24.0)
		var tail := n - i
		if tail < 400:
			v *= tail / 400.0
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	return _wav(data)


## 押せなかったときの鈍い音。
func _thud(freq: float, dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 38.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12)
		var v := (sin(TAU * freq * t * (1.0 - t * 1.5)) * 0.8 + lp * 0.5) * env
		v *= minf(1.0, i / 16.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 20000.0))
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func all_ready() -> bool:
	return _ready_count >= NOTE_COUNT and _tok != null


func _play(stream: AudioStreamWAV, volume_db: float, pitch: float = 1.0) -> void:
	if stream == null or not Save.sound_on():
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func note(i: int, volume_db: float = -5.0) -> void:
	_play(_notes[clampi(i, 0, NOTE_COUNT - 1)], volume_db)


func tok() -> void:
	_play(_tok, -7.0, randf_range(0.94, 1.06))


func tick() -> void:
	_play(_tick, -24.0, randf_range(0.9, 1.12))


func bowl(volume_db: float = -8.0) -> void:
	_play(_bowl, volume_db)
