class_name World
extends Node2D
## The whole simulation: player, the wisp swarm (flocking boids), lancers,
## wardens, sparks and waves. step(dt, input) is pure game logic so it can be
## driven by a human, by the autopilot, or thousands of times a second by the
## headless playtest runner. Drawing lives at the bottom of the file.

signal killed(pos: Vector2, kind: int, points: int)
signal player_hit(pos: Vector2, shield: int)
signal picked(pos: Vector2, mult: float)
signal dashed(pos: Vector2, dir: Vector2)
signal flared(pos: Vector2)
signal wave_started(n: int)
signal wave_cleared(n: int, seconds: float)
signal died(summary: Dictionary)

const ARENA := Vector2(1280, 720)
const WISP := 0
const LANCER := 1
const WARDEN := 2
const POINTS := {WISP: 10, LANCER: 60, WARDEN: 200}

# --- tuning -------------------------------------------------------------------
const P_ACCEL := 2600.0
const P_MAX := 430.0
const P_DRAG := 5.5
const P_RADIUS := 11.0
const DASH_SPEED := 1250.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 0.6
const DASH_GRACE := 0.08
const HIT_INVULN := 1.8
const W_RADIUS := 7.0
const NEIGHBOUR_R := 54.0
const SEPARATION_R := 22.0
const SPARK_MAGNET := 150.0
const SPARK_LIFE := 9.0
const FLARE_RADIUS := 430.0
const MAX_WISPS := 1500

var rng := RandomNumberGenerator.new()
var grid := SpatialHash.new(48.0)
var director: Director
var telemetry: Telemetry
var time := 0.0
var alive := false

# player
var p_pos := ARENA / 2
var p_vel := Vector2.ZERO
var p_dir := Vector2.RIGHT
var dash_t := 0.0
var dash_cd := 0.0
var invuln := 0.0
var shield := 3
var flare := 0.0
var score := 0
var mult := 1.0
var peak_mult := 1.0

# wisps (struct-of-arrays: cheap to iterate, cheap to upload to the GPU)
var w_pos := PackedVector2Array()
var w_vel := PackedVector2Array()
var w_age := PackedFloat32Array()

# lancers and wardens: few of them, richer behaviour
var heavies: Array[Dictionary] = []

# sparks
var s_pos := PackedVector2Array()
var s_vel := PackedVector2Array()
var s_age := PackedFloat32Array()

var _ambient_spark := 2.0
var _next_wave_in := 0.0
var _between_waves := false
var stats := {"checks": 0, "naive_checks": 0}


func reset(seed_value: int = 0) -> void:
	rng.seed = seed_value if seed_value != 0 else randi()
	director = Director.new(rng)
	telemetry = Telemetry.new(ARENA)
	time = 0.0
	alive = true
	p_pos = ARENA / 2
	p_vel = Vector2.ZERO
	dash_t = 0.0
	dash_cd = 0.0
	invuln = 1.0
	shield = 3
	flare = 0.0
	score = 0
	mult = 1.0
	peak_mult = 1.0
	w_pos.clear(); w_vel.clear(); w_age.clear()
	s_pos.clear(); s_vel.clear(); s_age.clear()
	heavies.clear()
	_between_waves = true
	_next_wave_in = 1.2


func enemy_count() -> int:
	return w_pos.size() + heavies.size()


# ------------------------------------------------------------------ main step

func step(dt: float, input: Dictionary) -> void:
	if not alive:
		return
	time += dt
	telemetry.time = time
	_step_waves(dt)
	_step_player(dt, input)
	_step_wisps(dt)
	_step_heavies(dt)
	_step_sparks(dt)
	_collide()
	if input.get("flare", false) and flare >= 100.0:
		_do_flare()
	queue_redraw()


func _step_waves(dt: float) -> void:
	if _between_waves:
		_next_wave_in -= dt
		if _next_wave_in <= 0.0:
			_between_waves = false
			director.start_wave()
			wave_started.emit(director.wave)
		return
	for kind in director.tick(dt, enemy_count()):
		spawn(kind)
	if director.wave_done(enemy_count()):
		telemetry.record_wave(director.wave, director.wave_time)
		wave_cleared.emit(director.wave, director.wave_time)
		_between_waves = true
		_next_wave_in = 2.6
		flare = minf(flare + 15.0, 100.0)


func _step_player(dt: float, input: Dictionary) -> void:
	var move: Vector2 = input.get("move", Vector2.ZERO)
	if move.length() > 1.0:
		move = move.normalized()
	dash_cd = maxf(dash_cd - dt, 0.0)
	invuln = maxf(invuln - dt, 0.0)
	if move != Vector2.ZERO:
		p_dir = move.normalized()
	if input.get("dash", false) and dash_cd <= 0.0:
		dash_t = DASH_TIME
		dash_cd = DASH_COOLDOWN
		var d: Vector2 = input.get("dash_dir", Vector2.ZERO)
		if d != Vector2.ZERO:
			p_dir = d.normalized()
		p_vel = p_dir * DASH_SPEED
		dashed.emit(p_pos, p_dir)
	if dash_t > 0.0:
		dash_t -= dt
		if dash_t <= 0.0:
			dash_t = -0.0001  # enters the short grace window
			p_vel = p_dir * P_MAX
	else:
		if dash_t < 0.0:
			dash_t -= dt
			if dash_t <= -DASH_GRACE:
				dash_t = 0.0
		p_vel += move * P_ACCEL * dt
		p_vel -= p_vel * minf(P_DRAG * dt, 1.0)
		if p_vel.length() > P_MAX:
			p_vel = p_vel.normalized() * P_MAX
	p_pos += p_vel * dt
	var margin := Vector2(P_RADIUS, P_RADIUS)
	var clamped := p_pos.clamp(margin, ARENA - margin)
	if clamped.x != p_pos.x:
		p_vel.x *= -0.4
	if clamped.y != p_pos.y:
		p_vel.y *= -0.4
	p_pos = clamped


func dashing() -> bool:
	return dash_t != 0.0


## Classic boids (separation, alignment, cohesion) plus a pull toward the
## player and a push off the walls. Neighbours come from the spatial hash.
func _step_wisps(dt: float) -> void:
	var n := w_pos.size()
	grid.clear()
	for i in n:
		grid.insert(i, w_pos[i])
	var max_speed := 135.0 + director.wave * 6.0
	var new_vel := PackedVector2Array()
	new_vel.resize(n)
	for i in n:
		var pos := w_pos[i]
		var sep := Vector2.ZERO
		var ali := Vector2.ZERO
		var coh := Vector2.ZERO
		var count := 0
		for j in grid.query(pos, NEIGHBOUR_R):
			if j == i:
				continue
			var off := pos - w_pos[j]
			var d2 := off.length_squared()
			if d2 > NEIGHBOUR_R * NEIGHBOUR_R or d2 < 0.0001:
				continue
			if d2 < SEPARATION_R * SEPARATION_R:
				sep += off / d2 * SEPARATION_R
			ali += w_vel[j]
			coh += w_pos[j]
			count += 1
		var acc := Vector2.ZERO
		if count > 0:
			acc += sep * 260.0
			acc += (ali / count - w_vel[i]) * 0.9
			acc += (coh / count - pos) * 1.1
		var to_player := p_pos - pos
		var dist := to_player.length()
		if dist > 1.0:
			acc += to_player / dist * 360.0
		acc += _wall_push(pos) * 900.0
		var v := w_vel[i] + acc * dt
		var s := v.length()
		if s > max_speed:
			v = v / s * max_speed
		new_vel[i] = v
	stats["checks"] = grid.checks
	stats["naive_checks"] = n * n
	w_vel = new_vel
	for i in n:
		w_pos[i] += w_vel[i] * dt
		w_age[i] += dt


func _wall_push(pos: Vector2) -> Vector2:
	var push := Vector2.ZERO
	var m := 50.0
	if pos.x < m: push.x += (m - pos.x) / m
	if pos.x > ARENA.x - m: push.x -= (pos.x - (ARENA.x - m)) / m
	if pos.y < m: push.y += (m - pos.y) / m
	if pos.y > ARENA.y - m: push.y -= (pos.y - (ARENA.y - m)) / m
	return push


func _step_heavies(dt: float) -> void:
	for h in heavies:
		h["t"] += dt
		h["flash"] = maxf(h.get("flash", 0.0) - dt, 0.0)
		if h["kind"] == LANCER:
			_step_lancer(h, dt)
		else:
			var to_p: Vector2 = p_pos - h["pos"]
			h["vel"] = h["vel"].lerp(to_p.normalized() * (55.0 + director.wave * 3.0), minf(dt * 2.0, 1.0))
			h["pos"] += h["vel"] * dt
			h["spin"] += dt * 1.4


## Lancers drift, then lock on (telegraphed by a line), then charge in a
## straight line. Reading the telegraph is the skill they test.
func _step_lancer(h: Dictionary, dt: float) -> void:
	match h["state"]:
		"drift":
			var target: Vector2 = p_pos + Vector2.from_angle(h["orbit"]) * 260.0
			h["orbit"] += dt * 0.7
			h["vel"] = h["vel"].lerp((target - h["pos"]).limit_length(180.0), minf(dt * 3.0, 1.0))
			h["pos"] += h["vel"] * dt
			if h["t"] > 2.2:
				h["state"] = "aim"
				h["t"] = 0.0
		"aim":
			h["dir"] = (p_pos - h["pos"]).normalized()
			h["vel"] *= 0.9
			h["pos"] += h["vel"] * dt
			if h["t"] > 0.75:
				h["state"] = "charge"
				h["t"] = 0.0
		"charge":
			h["pos"] += h["dir"] * 980.0 * dt
			if h["t"] > 0.55 or not Rect2(Vector2.ZERO, ARENA).grow(-10).has_point(h["pos"]):
				h["state"] = "drift"
				h["t"] = 0.0
				h["vel"] = Vector2.ZERO
	h["pos"] = h["pos"].clamp(Vector2(12, 12), ARENA - Vector2(12, 12))


func _step_sparks(dt: float) -> void:
	_ambient_spark -= dt
	if _ambient_spark <= 0.0:
		_ambient_spark = 2.2
		_add_spark(Vector2(rng.randf_range(80, ARENA.x - 80), rng.randf_range(80, ARENA.y - 80)), Vector2.ZERO)
	var i := 0
	while i < s_pos.size():
		s_age[i] += dt
		var to_p := p_pos - s_pos[i]
		var d := to_p.length()
		if d < SPARK_MAGNET:
			s_vel[i] = s_vel[i].lerp(to_p.normalized() * (520.0 - d * 2.0), minf(dt * 8.0, 1.0))
		else:
			s_vel[i] *= 1.0 - minf(dt * 2.0, 1.0)
		s_pos[i] += s_vel[i] * dt
		if d < P_RADIUS + 12.0:
			_collect(i)
			continue
		if s_age[i] > SPARK_LIFE:
			_remove_spark(i)
			continue
		i += 1


func _collect(i: int) -> void:
	score += int(5 * mult)
	mult = minf(mult + 0.1, 8.0)
	peak_mult = maxf(peak_mult, mult)
	flare = minf(flare + 4.0, 100.0)
	picked.emit(s_pos[i], mult)
	_remove_spark(i)


func _remove_spark(i: int) -> void:
	var last := s_pos.size() - 1
	s_pos[i] = s_pos[last]; s_vel[i] = s_vel[last]; s_age[i] = s_age[last]
	s_pos.resize(last); s_vel.resize(last); s_age.resize(last)


func _add_spark(pos: Vector2, vel: Vector2) -> void:
	if s_pos.size() > 120:
		return
	s_pos.append(pos); s_vel.append(vel); s_age.append(0.0)


# ------------------------------------------------------------------ collisions

func _collide() -> void:
	var dash := dashing()
	var reach := P_RADIUS + W_RADIUS + (18.0 if dash else 0.0)
	var dead := PackedInt32Array()
	for j in grid.query(p_pos, reach + 8.0):
		if j >= w_pos.size():
			continue
		if w_pos[j].distance_to(p_pos) < reach:
			if dash:
				dead.append(j)
			elif w_age[j] > 0.9:  # newly spawned wisps fade in harmlessly
				_hurt(WISP)
				break
	_kill_wisps(dead)
	for h in heavies.duplicate():
		var r: float = 16.0 if h["kind"] == LANCER else 34.0
		if h["pos"].distance_to(p_pos) < r + P_RADIUS + (10.0 if dash else 0.0):
			if dash and h.get("flash", 0.0) <= 0.0:
				_damage_heavy(h, 1)
			elif not dash:
				_hurt(h["kind"])


func _hurt(by_kind: int) -> void:
	if invuln > 0.0 or not alive:
		return
	telemetry.record_hit(p_pos, director.wave, by_kind)
	director.note_hit()
	invuln = HIT_INVULN
	mult = 1.0
	shield -= 1
	player_hit.emit(p_pos, shield)
	# knock everything nearby back so a hit isn't an instant chain of hits
	for i in w_pos.size():
		var off := w_pos[i] - p_pos
		if off.length() < 160.0:
			w_vel[i] = off.normalized() * 420.0
	if shield < 0:
		alive = false
		var summary := telemetry.summary(score, director.wave)
		died.emit(summary)


func _kill_wisps(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	var sorted := Array(ids)
	sorted.sort()
	sorted.reverse()
	for j in sorted:
		var pos := w_pos[j]
		var pts := int(POINTS[WISP] * mult)
		score += pts
		flare = minf(flare + 0.6, 100.0)
		telemetry.record_kill(pos, director.wave, WISP)
		director.note_kill()
		killed.emit(pos, WISP, pts)
		if rng.randf() < 0.28:
			_add_spark(pos, Vector2.from_angle(rng.randf() * TAU) * 120.0)
		var last := w_pos.size() - 1
		w_pos[j] = w_pos[last]; w_vel[j] = w_vel[last]; w_age[j] = w_age[last]
		w_pos.resize(last); w_vel.resize(last); w_age.resize(last)


func _damage_heavy(h: Dictionary, amount: int) -> void:
	h["hp"] -= amount
	h["flash"] = 0.25
	h["vel"] = (h["pos"] - p_pos).normalized() * 300.0
	if h["hp"] > 0:
		return
	heavies.erase(h)
	var kind: int = h["kind"]
	var pts := int(POINTS[kind] * mult)
	score += pts
	flare = minf(flare + (6.0 if kind == LANCER else 14.0), 100.0)
	telemetry.record_kill(h["pos"], director.wave, kind)
	director.note_kill()
	killed.emit(h["pos"], kind, pts)
	for k in (3 if kind == LANCER else 8):
		_add_spark(h["pos"], Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(80, 260))
	if kind == WARDEN:  # wardens burst into a ring of wisps
		for k in 6:
			var a := TAU * k / 6.0
			_add_wisp(h["pos"] + Vector2.from_angle(a) * 40.0, Vector2.from_angle(a) * 200.0)


func _do_flare() -> void:
	flare = 0.0
	flared.emit(p_pos)
	var dead := PackedInt32Array()
	for i in w_pos.size():
		if w_pos[i].distance_to(p_pos) < FLARE_RADIUS:
			dead.append(i)
	_kill_wisps(dead)
	for h in heavies.duplicate():
		if h["pos"].distance_to(p_pos) < FLARE_RADIUS:
			_damage_heavy(h, 2)
	invuln = maxf(invuln, 0.6)


# ------------------------------------------------------------------ spawning

func spawn(kind: int) -> void:
	var pos := _spawn_point()
	match kind:
		WISP:
			_add_wisp(pos, (p_pos - pos).normalized() * 60.0)
		LANCER:
			heavies.append({"kind": LANCER, "pos": pos, "vel": Vector2.ZERO, "hp": 1, "state": "drift", "t": rng.randf() * 1.0,
				"dir": Vector2.RIGHT, "orbit": rng.randf() * TAU, "flash": 0.0})
		WARDEN:
			heavies.append({"kind": WARDEN, "pos": pos, "vel": Vector2.ZERO, "hp": 3, "t": 0.0, "spin": 0.0, "flash": 0.0})


func _add_wisp(pos: Vector2, vel: Vector2) -> void:
	if w_pos.size() >= MAX_WISPS:
		return
	w_pos.append(pos); w_vel.append(vel); w_age.append(0.0)


## Spawn just inside an edge, on the side away from the player.
func _spawn_point() -> Vector2:
	for attempt in 8:
		var side := rng.randi() % 4
		var p := Vector2.ZERO
		match side:
			0: p = Vector2(rng.randf_range(20, ARENA.x - 20), 24)
			1: p = Vector2(rng.randf_range(20, ARENA.x - 20), ARENA.y - 24)
			2: p = Vector2(24, rng.randf_range(20, ARENA.y - 20))
			_: p = Vector2(ARENA.x - 24, rng.randf_range(20, ARENA.y - 20))
		if p.distance_to(p_pos) > 400.0:
			return p
	return ARENA - p_pos


# ------------------------------------------------------------------ drawing
# Wisps are drawn by a MultiMesh (see Swarm view in main.gd); here we draw
# the few bespoke things on top.

var font: Font


func _draw() -> void:
	if font == null:
		return
	# sparks
	for i in s_pos.size():
		var fade := clampf((SPARK_LIFE - s_age[i]) / 2.0, 0.0, 1.0)
		var tw := 0.75 + 0.25 * sin(time * 9.0 + i)
		var c := Color(1.0, 0.82, 0.38, fade)
		draw_circle(s_pos[i], 3.2 * tw, c)
		draw_line(s_pos[i] - Vector2(7 * tw, 0), s_pos[i] + Vector2(7 * tw, 0), Color(c, fade * 0.6), 1.2)
		draw_line(s_pos[i] - Vector2(0, 7 * tw), s_pos[i] + Vector2(0, 7 * tw), Color(c, fade * 0.6), 1.2)
	# heavies
	for h in heavies:
		var hit_flash: float = h.get("flash", 0.0) * 4.0
		if h["kind"] == LANCER:
			var pos: Vector2 = h["pos"]
			var dir: Vector2 = h["dir"] if h["state"] != "drift" else h["vel"].normalized()
			if dir == Vector2.ZERO:
				dir = Vector2.RIGHT
			if h["state"] == "aim":
				var k: float = h["t"] / 0.75
				var col := Color(1.0, 0.25, 0.35, 0.25 + 0.5 * k)
				draw_line(pos, pos + dir * 980.0 * 0.55, col, 1.0 + 3.0 * k)
				draw_arc(pos, 26.0 - 10.0 * k, 0, TAU, 24, col, 2.0)
			var pts := PackedVector2Array([pos + dir * 22, pos + dir.orthogonal() * 9 - dir * 10, pos - dir * 4, pos - dir.orthogonal() * 9 - dir * 10])
			draw_colored_polygon(pts, Color(1.0, 0.35 + hit_flash, 0.42 + hit_flash))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 0.8, 0.85), 1.5, true)
		else:
			var pos: Vector2 = h["pos"]
			var pulse := 1.0 + 0.06 * sin(h["t"] * 5.0)
			var col := Color(0.55 + hit_flash, 0.45 + hit_flash, 1.0)
			for k in 3:
				var a: float = h["spin"] + TAU * k / 3.0
				draw_arc(pos, 34.0 * pulse, a, a + 1.4, 16, col, 3.0, true)
			for k in h["hp"]:
				var a: float = -h["spin"] * 1.7 + TAU * k / 3.0
				draw_circle(pos + Vector2.from_angle(a) * 18.0, 4.0, Color(0.85, 0.8, 1.0))
			draw_circle(pos, 9.0 * pulse, Color(0.15, 0.1, 0.35))
			draw_arc(pos, 9.0 * pulse, 0, TAU, 20, col, 2.0, true)
	# player
	if alive:
		var blink := invuln > 0.0 and int(time * 20.0) % 2 == 0 and not dashing()
		if not blink:
			var ang := p_dir.angle()
			var body := PackedVector2Array([Vector2(16, 0), Vector2(-9, 9), Vector2(-4, 0), Vector2(-9, -9)])
			var xf := Transform2D(ang, p_pos)
			draw_colored_polygon(xf * body, Color(0.9, 1.0, 1.0))
			draw_circle(p_pos, 4.0, Color(0.4, 1.0, 0.9))
		# shield pips orbit the ship
		for k in maxi(shield, 0):
			var a := time * 2.4 + TAU * k / 3.0
			draw_circle(p_pos + Vector2.from_angle(a) * 22.0, 2.2, Color(0.5, 1.0, 0.85, 0.9))
		if dash_cd > 0.0:
			draw_arc(p_pos, 28.0, -PI / 2, -PI / 2 + TAU * (1.0 - dash_cd / DASH_COOLDOWN), 32, Color(0.6, 1.0, 0.95, 0.35), 2.0, true)
