class_name Hud
extends Control
## Score, multiplier, wave banner, flare meter, title and game-over screens,
## plus two developer overlays: F3 performance and H hit heatmap.

var title_font: Font
var body_font: Font
var world: World
var state := "title"
var best := 0
var last_summary := {}
var show_perf := false
var show_heat := false
var muted := false
var calm := false  # everything slower, for anyone who wants more time to react
var fps_hist: Array[float] = []
var step_ms := 0.0

var _banner := ""
var _banner_sub := ""
var _banner_t := 0.0
var _score_shown := 0.0
var _mult_pulse := 0.0
var _flare_ready_t := 0.0
var _time := 0.0
var _go_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func banner(text: String, sub: String = "") -> void:
	_banner = text
	_banner_sub = sub
	_banner_t = 2.2


func pulse_mult() -> void:
	_mult_pulse = 1.0


func set_state(s: String) -> void:
	state = s
	_go_t = 0.0


func tick(dt: float) -> void:
	_time += dt
	_banner_t = maxf(_banner_t - dt, 0.0)
	_mult_pulse = maxf(_mult_pulse - dt * 3.0, 0.0)
	_go_t += dt
	if world:
		_score_shown = lerpf(_score_shown, world.score, minf(dt * 12.0, 1.0))
		if absf(_score_shown - world.score) < 1.0:
			_score_shown = world.score
	fps_hist.append(Engine.get_frames_per_second())
	if fps_hist.size() > 120:
		fps_hist.pop_front()
	queue_redraw()


func _text(pos: Vector2, s: String, size: int, col: Color, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f := font if font else body_font
	draw_string(f, pos + Vector2(0, 2), s, align, width, size, Color(0, 0, 0, col.a * 0.55))
	draw_string(f, pos, s, align, width, size, col)


func _glow_text(pos: Vector2, s: String, size: int, col: Color, glow: Color, width := 1280.0) -> void:
	for k in 6:
		var o := Vector2.from_angle(TAU * k / 6.0) * 3.0
		draw_string(title_font, pos + o, s, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(glow, glow.a * 0.25))
	draw_string(title_font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, width, size, col)


func _draw() -> void:
	if world == null:
		return
	if show_heat:
		_draw_heatmap()
	match state:
		"title":
			_draw_title()
		"playing", "paused":
			_draw_play()
			if state == "paused":
				draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, 0.45))
				_glow_text(Vector2(0, 340), "PAUSED", 56, Color.WHITE, Color(0.4, 1, 0.8))
				_text(Vector2(0, 390), "Esc to resume  ·  C calm mode %s  ·  M mute  ·  H heatmap  ·  F3 performance" % ("on" if calm else "off"), 18, Color(0.8, 0.9, 1, 0.8), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
		"over":
			_draw_play()
			_draw_over()
	if show_perf:
		_draw_perf()


func _draw_play() -> void:
	# score + multiplier
	_text(Vector2(32, 54), "%d" % int(_score_shown), 40, Color(0.95, 1, 1), title_font)
	var m := world.mult
	var mcol := Color(0.5, 1, 0.85).lerp(Color(1, 0.8, 0.35), clampf((m - 1.0) / 4.0, 0, 1))
	_text(Vector2(34, 86), "x%.1f" % m, int(22 + _mult_pulse * 8), mcol, title_font)
	# wave
	if world.director and world.director.wave > 0:
		_text(Vector2(0, 46), "WAVE %d" % world.director.wave, 22, Color(0.8, 0.9, 1, 0.85), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	if calm:
		_text(Vector2(0, 68), "calm", 16, Color(1, 0.85, 0.45, 0.85), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	# shield pips
	for k in 4:
		var c := Vector2(1150 + k * 26, 40)
		var on := k <= world.shield
		draw_circle(c, 8, Color(0.4, 1, 0.85, 0.9) if on else Color(1, 1, 1, 0.12))
		if on:
			draw_arc(c, 11, 0, TAU, 20, Color(0.4, 1, 0.85, 0.35), 2.0, true)
	# flare meter
	var r := Rect2(1050, 62, 200, 10)
	draw_rect(r, Color(1, 1, 1, 0.1))
	var fill := r
	fill.size.x *= world.flare / 100.0
	var ready := world.flare >= 100.0
	var fcol := Color(1, 0.85, 0.4) if ready else Color(0.55, 0.85, 1)
	if ready:
		fcol.a = 0.7 + 0.3 * sin(_time * 10.0)
	draw_rect(fill, fcol)
	_text(Vector2(1050, 92), "FLARE READY · E" if ready else "FLARE", 14, fcol, title_font)
	# banner
	if _banner_t > 0.0:
		var a := clampf(_banner_t / 0.4, 0, 1) * clampf((2.2 - _banner_t) / 0.25, 0, 1)
		var rise := (1.0 - a) * 12.0
		_glow_text(Vector2(0, 330 - rise), _banner, 64, Color(1, 1, 1, a), Color(0.4, 1, 0.75, a))
		if _banner_sub != "":
			_text(Vector2(0, 372 - rise), _banner_sub, 20, Color(0.75, 0.95, 1, a * 0.9), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)


func _draw_title() -> void:
	var a := 0.85 + 0.15 * sin(_time * 1.5)
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.02, 0.05, 0.35))
	_glow_text(Vector2(0, 250), "AURORA DRIFT", 92, Color(0.92, 1.0, 0.98), Color(0.3, 1.0, 0.7, a))
	_text(Vector2(0, 300), "Ride the northern lights. Outfly the swarm.", 24, Color(0.8, 0.95, 1, 0.9), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	var blink := 0.8 + 0.2 * sin(_time * 4.0)
	_text(Vector2(0, 420), "CLICK OR PRESS SPACE TO FLY", 24, Color(1, 0.85, 0.45, blink), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	var controls := [["WASD / ARROWS / HOLD MOUSE", "steer"], ["SPACE / RIGHT CLICK", "dash: you're unstoppable mid-dash"], ["E", "flare: clears the sky when charged"]]
	for i in controls.size():
		var y := 500 + i * 30
		_text(Vector2(200, y), controls[i][0], 16, Color(0.55, 1, 0.85), title_font, HORIZONTAL_ALIGNMENT_RIGHT, 400)
		_text(Vector2(620, y), controls[i][1], 18, Color(0.85, 0.92, 1, 0.85))
	_text(Vector2(0, 606), "C   calm mode, everything slower: %s" % ("ON" if calm else "off"), 18, Color(1, 0.85, 0.45) if calm else Color(0.85, 0.92, 1, 0.85), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	if best > 0:
		_text(Vector2(0, 640), "BEST  %d" % best, 18, Color(1, 0.85, 0.45, 0.8), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	_text(Vector2(0, 700), "The ship behind this text is flown by the game's own autopilot.", 14, Color(1, 1, 1, 0.35), body_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)


func _draw_over() -> void:
	var a := clampf(_go_t / 0.6, 0, 1)
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.01, 0.04, 0.6 * a))
	var panel := Rect2(330, 140, 620, 440)
	draw_rect(panel, Color(0.04, 0.06, 0.12, 0.85 * a))
	draw_rect(panel, Color(0.4, 1, 0.8, 0.35 * a), false, 1.5)
	_glow_text(Vector2(0, 210), "THE LIGHTS FADE", 46, Color(1, 1, 1, a), Color(1, 0.4, 0.6, a))
	var s: Dictionary = last_summary
	if s.is_empty():
		return
	_text(Vector2(0, 268), "%d" % s["score"], 54, Color(1, 0.88, 0.5, a), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	var newbest: bool = s["score"] >= best and s["score"] > 0
	_text(Vector2(0, 298), "NEW BEST" if newbest else "best %d" % best, 16, Color(0.5, 1, 0.8, a), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)
	_text(Vector2(370, 340), "PLAYTEST REPORT", 15, Color(0.55, 1, 0.85, a), title_font)
	var lines := [
		["Wave reached", str(s["wave_reached"])],
		["Time alive", "%.0f s" % s["seconds"]],
		["Hits taken", str(s["hits_taken"])],
		["Most dangerous", s["deadliest"]],
		["Where you got hit most", s["hit_hotspot"]],
		["Kills", "%d wisps · %d lancers · %d wardens" % [s["kills"]["wisps"], s["kills"]["lancers"], s["kills"]["wardens"]]],
		["Peak multiplier", "x%.1f" % world.peak_mult],
	]
	for i in lines.size():
		var y := 372 + i * 26
		_text(Vector2(370, y), lines[i][0], 16, Color(0.7, 0.8, 0.95, a * 0.85))
		_text(Vector2(620, y), lines[i][1], 16, Color(1, 1, 1, a))
	var blink := 0.55 + 0.45 * sin(_time * 4.0)
	_text(Vector2(0, 560), "CLICK OR PRESS R TO FLY AGAIN  ·  H SHOWS THE HIT HEATMAP", 15, Color(1, 0.85, 0.45, a * blink), title_font, HORIZONTAL_ALIGNMENT_CENTER, 1280)


func _draw_heatmap() -> void:
	var t := world.telemetry
	if t == null:
		return
	var maxv := 1
	for v in t.hit_grid:
		maxv = maxi(maxv, v)
	var cw := 1280.0 / Telemetry.GRID.x
	var ch := 720.0 / Telemetry.GRID.y
	for y in Telemetry.GRID.y:
		for x in Telemetry.GRID.x:
			var v := t.hit_grid[y * Telemetry.GRID.x + x]
			if v > 0:
				var k := float(v) / maxv
				draw_rect(Rect2(x * cw, y * ch, cw, ch), Color(1, 0.25 + 0.5 * (1 - k), 0.3, 0.15 + 0.45 * k))
	_text(Vector2(20, 700), "HIT HEATMAP (this run): where the player took damage · H to hide", 14, Color(1, 0.6, 0.6, 0.9))


func _draw_perf() -> void:
	var r := Rect2(20, 120, 360, 216)
	draw_rect(r, Color(0, 0, 0, 0.6))
	draw_rect(r, Color(0.4, 1, 0.8, 0.3), false, 1.0)
	var naive: int = world.stats["naive_checks"]
	var checks: int = world.stats["checks"]
	var saved := 0.0 if naive == 0 else 100.0 * (1.0 - float(checks) / naive)
	var lines := [
		("FPS            recording (fixed 30)" if Engine.get_write_movie_path() != "" else "FPS            %d" % Engine.get_frames_per_second()),
		"sim step       %.2f ms (incl. autopilot)" % step_ms,
		"wisps          %d" % world.w_pos.size(),
		"heavies        %d" % world.heavies.size(),
		"sparks         %d" % world.s_pos.size(),
		"pair checks    %d  (naive %d)" % [checks, naive],
		"spatial hash   %d cells · %.0f%% fewer checks" % [world.grid.cell_count(), saved],
		"director       intensity %.2f" % (world.director.intensity if world.director else 1.0),
	]
	for i in lines.size():
		draw_string(body_font, Vector2(32, 144 + i * 20), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 1, 0.85))
	# frame-time sparkline
	var base := Vector2(32, 322)
	for i in range(1, fps_hist.size()):
		var y0 := clampf(fps_hist[i - 1], 0, 120) / 120.0 * 20.0
		var y1 := clampf(fps_hist[i], 0, 120) / 120.0 * 20.0
		draw_line(base + Vector2((i - 1) * 2.5, -y0), base + Vector2(i * 2.5, -y1), Color(0.4, 1, 0.8, 0.8), 1.0)
