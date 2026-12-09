class_name Sfx
extends Node
## Every sound in the game is synthesised at startup into AudioStreamWAV
## buffers: no audio files to license, and it works the same on web.

const RATE := 22050

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var muted := false


func _ready() -> void:
	_sounds["pick"] = _tone([880.0, 1320.0], 0.09, "sine", 0.28)
	_sounds["pick_hi"] = _tone([1320.0, 1760.0], 0.09, "sine", 0.28)
	_sounds["kill"] = _noise_drop(0.16, 900.0, 0.35)
	_sounds["big_kill"] = _noise_drop(0.5, 300.0, 0.6)
	_sounds["dash"] = _whoosh(0.22, 0.4)
	_sounds["hit"] = _tone([180.0, 70.0], 0.32, "square", 0.45)
	_sounds["flare"] = _chord([220.0, 277.2, 329.6, 440.0], 1.4, 0.4)
	_sounds["wave"] = _arp([523.3, 659.3, 784.0, 1046.5], 0.11, 0.3)
	_sounds["die"] = _tone([300.0, 40.0], 1.2, "saw", 0.5)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.stream = _pad()
	_music.volume_db = -12.0
	add_child(_music)


func play(name: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if muted or not _sounds.has(name):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[name]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func start_music() -> void:
	if not _music.playing and not muted:
		_music.play()


func set_muted(m: bool) -> void:
	muted = m
	if m:
		_music.stop()
	else:
		start_music()


# ---------------------------------------------------------------- synthesis

func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = samples.size()
	return s


func _osc(kind: String, phase: float) -> float:
	match kind:
		"square": return 1.0 if fposmod(phase, 1.0) < 0.5 else -1.0
		"saw": return fposmod(phase, 1.0) * 2.0 - 1.0
		_: return sin(phase * TAU)


## Pitch glides from freqs[0] to freqs[1] with a fast attack and decay.
func _tone(freqs: Array, dur: float, kind: String, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var f: float = lerpf(freqs[0], freqs[1], t)
		phase += f / RATE
		var env := minf(t * 40.0, 1.0) * pow(1.0 - t, 2.0)
		out[i] = _osc(kind, phase) * env * vol
	return _wav(out)


func _noise_drop(dur: float, cutoff: float, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var a := clampf(cutoff * (1.0 - t) / RATE * TAU, 0.0, 1.0)
		lp += (rng.randf_range(-1, 1) - lp) * a
		phase += lerpf(220.0, 50.0, t) / RATE
		out[i] = (lp * 2.2 + sin(phase * TAU) * 0.6) * pow(1.0 - t, 3.0) * vol
	return _wav(out)


func _whoosh(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var a := lerpf(0.05, 0.6, sin(t * PI))
		lp += (rng.randf_range(-1, 1) - lp) * a
		out[i] = lp * sin(t * PI) * vol * 2.0
	return _wav(out)


func _chord(freqs: Array, dur: float, vol: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / n
		var v := 0.0
		for f in freqs:
			v += sin(TAU * f * (1.0 + t * 0.5) * float(i) / RATE)
		out[i] = v / freqs.size() * minf(t * 30.0, 1.0) * pow(1.0 - t, 1.5) * vol
	return _wav(out)


func _arp(freqs: Array, step: float, vol: float) -> AudioStreamWAV:
	var per := int(step * RATE)
	var out := PackedFloat32Array()
	out.resize(per * freqs.size() + per * 3)
	for k in freqs.size():
		for i in per * 4:
			var idx := k * per + i
			if idx >= out.size():
				break
			var t := float(i) / (per * 4)
			out[idx] += sin(TAU * freqs[k] * float(i) / RATE) * pow(1.0 - t, 2.0) * vol * 0.5
	return _wav(out)


## A slow, detuned ambient pad that loops seamlessly (whole cycles only).
func _pad() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [110.0, 164.81, 220.0, 277.18, 329.63]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in notes.size():
			var f: float = round(notes[k] * dur) / dur  # snap so every partial completes whole cycles
			var f2: float = round(notes[k] * 1.004 * dur) / dur
			var swell := 0.5 + 0.5 * sin(TAU * t / dur * (k % 2 + 1) + k)
			v += (sin(TAU * f * t) + sin(TAU * f2 * t)) * swell
		out[i] = v / (notes.size() * 2.0) * 0.5
	return _wav(out, true)
