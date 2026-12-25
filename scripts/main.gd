extends Node2D
## Wires the game together: scene layers, input, game states, juice
## (particles, shake, hit-stop, flashes), audio and the command-line modes:
##   -- --autoplay            the bot plays a full run (used for the demo video)
##   -- --playtest=N [--out=DIR] [--seed=S] [--skill=K] [--reaction=MS] [--pace=P]
##                             headless balance playtest: N bot runs, JSON report

const ARENA := World.ARENA

var world: World
var hud: Hud
var sfx: Sfx
var bot := Autopilot.new(7, 0.9)
var state := "title"
var autoplay := false
var args := {}

var _cam: Camera2D
var _sky: ShaderMaterial
var _post: ShaderMaterial
var _glow_tex: Texture2D
var _glow: Node2D
var _mm_glow: MultiMesh
var _mm_core: MultiMesh
var _trail: Line2D
var _particles: Array[CPUParticles2D] = []
var _next_particle := 0
var _rings: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _shake := 0.0
var _hitstop := 0.0
var _aberration := 0.0
var _flash := Color(1, 1, 1, 0)
var _sky_energy := 1.0
var _title_font: Font
var _body_font: Font
const CALM_PACE := 0.5  ## how fast everything goes in calm mode; docs/reflexes.html shows what it does for a slower player
var _was_dash := false
var _mouse_held := false
var _demo_t := 0.0
var _over_t := 0.0
var _perf_shown_at := -1.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_setup_input()
	world = World.new()
	if args.has("playtest"):
		add_child(world)
		_run_playtests()
		return
	_build_scene()
	autoplay = args.has("autoplay")
	_load_best()
	if autoplay:
		_start_run(int(args.get("seed", "3")))
	else:
		world.reset(11)
		world.telemetry.player_label = "attract"


# ------------------------------------------------------------------ setup

func _setup_input() -> void:
	var bind := {
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
		"dash": [KEY_SPACE, KEY_SHIFT], "flare": [KEY_E, KEY_Q], "pause": [KEY_ESCAPE, KEY_P],
		"heat": [KEY_H], "perf": [KEY_F3], "mute": [KEY_M], "restart": [KEY_R], "calm": [KEY_C],
	}
	for action in bind:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bind[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	var pad := {"dash": JOY_BUTTON_A, "flare": JOY_BUTTON_Y, "pause": JOY_BUTTON_START}
	for action in pad:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pad[action]
		InputMap.action_add_event(action, ev)
	var axes := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axes[action][0]
		ev.axis_value = axes[action][1]
		InputMap.action_add_event(action, ev)


func _make_glow_texture(size: int = 64) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / (size / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.6 + 0.4 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _build_scene() -> void:
	_title_font = load("res://assets/fonts/Orbitron.ttf")
	_body_font = load("res://assets/fonts/Exo2.ttf")
	_glow_tex = _make_glow_texture()

	var sky_layer := CanvasLayer.new()
	sky_layer.layer = -10
	add_child(sky_layer)
	# The sky shader is the most expensive thing on screen and changes slowly,
	# so it renders into a half-resolution viewport that is scaled up.
	var sky_vp := SubViewport.new()
	sky_vp.size = Vector2i(ARENA / 2)
	sky_vp.disable_3d = true
	sky_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sky := ColorRect.new()
	sky.size = ARENA / 2
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://shaders/sky.gdshader")
	sky.material = _sky
	sky_vp.add_child(sky)
	sky_layer.add_child(sky_vp)
	var sky_view := TextureRect.new()
	sky_view.texture = sky_vp.get_texture()
	sky_view.size = ARENA
	sky_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky_view.stretch_mode = TextureRect.STRETCH_SCALE
	sky_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_layer.add_child(sky_view)

	_cam = Camera2D.new()
	_cam.position = ARENA / 2
	add_child(_cam)

	_glow = Node2D.new()
	_glow.material = _additive()
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

	_trail = Line2D.new()
	_trail.width = 14.0
	_trail.material = _additive()
	var tg := Gradient.new()
	tg.set_color(0, Color(0.2, 0.9, 1.0, 0.0))
	tg.set_color(1, Color(0.7, 1.0, 0.95, 0.85))
	_trail.gradient = tg
	var wc := Curve.new()
	wc.add_point(Vector2(0, 0))
	wc.add_point(Vector2(1, 1))
	_trail.width_curve = wc
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(_trail)

	_mm_glow = _make_multimesh(add_child_mmi(true))
	_mm_core = _make_multimesh(add_child_mmi(false))

	for i in 28:
		var p := CPUParticles2D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 26
		p.lifetime = 0.7
		p.spread = 180.0
		p.gravity = Vector2.ZERO
		p.initial_velocity_min = 60.0
		p.initial_velocity_max = 340.0
		p.damping_min = 280.0
		p.damping_max = 420.0
		p.scale_amount_min = 0.12
		p.scale_amount_max = 0.3
		p.texture = _glow_tex
		p.material = _additive()
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = g
		add_child(p)
		_particles.append(p)

	add_child(world)
	world.font = _body_font
	world.killed.connect(_on_killed)
	world.player_hit.connect(_on_hit)
	world.picked.connect(_on_picked)
	world.dashed.connect(_on_dashed)
	world.flared.connect(_on_flared)
	world.wave_started.connect(_on_wave_started)
	world.wave_cleared.connect(_on_wave_cleared)
	world.died.connect(_on_died)

	var popups := Node2D.new()
	popups.draw.connect(func(): _draw_popups(popups))
	popups.set_meta("is_popups", true)
	add_child(popups)
	popups.name = "Popups"

	var post_layer := CanvasLayer.new()
	post_layer.layer = 5
	add_child(post_layer)
	var post := ColorRect.new()
	post.size = ARENA
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/post.gdshader")
	post.material = _post
	post_layer.add_child(post)

	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	hud = Hud.new()
	hud.title_font = _title_font
	hud.body_font = _body_font
	hud.world = world
	hud_layer.add_child(hud)

	sfx = Sfx.new()
	add_child(sfx)


func add_child_mmi(glow: bool) -> MultiMeshInstance2D:
	var mmi := MultiMeshInstance2D.new()
	mmi.texture = _glow_tex
	if glow:
		mmi.material = _additive()
	add_child(mmi)
	return mmi


func _make_multimesh(mmi: MultiMeshInstance2D) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	mm.mesh = quad
	mm.instance_count = World.MAX_WISPS
	mm.visible_instance_count = 0
	mmi.multimesh = mm
	return mm


# ------------------------------------------------------------------ states

func _start_run(seed_value: int = 0) -> void:
	world.reset(seed_value)
	if autoplay:
		bot = Autopilot.new(seed_value, 1.0)
	world.telemetry.player_label = "autopilot" if autoplay else "human"
	state = "playing"
	hud.set_state("playing")
	_trail.clear_points()
	sfx.start_music()


func _load_best() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://save.cfg") == OK:
		hud.best = cf.get_value("score", "best", 0)


func _save_best(score: int) -> void:
	if score > hud.best:
		hud.best = score
		var cf := ConfigFile.new()
		cf.set_value("score", "best", score)
		cf.save("user://save.cfg")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_held = event.pressed
		if event.pressed and state in ["title", "over"] and event.button_index == MOUSE_BUTTON_LEFT and (state == "title" or hud._go_t > 0.8):
			_start_run()
			_mouse_held = false
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("dash") and state == "title":
		_start_run()
		return
	if event.is_action_pressed("restart") and state == "over":
		_start_run()
	if event.is_action_pressed("pause") and state in ["playing", "paused"]:
		state = "paused" if state == "playing" else "playing"
		hud.set_state(state)
	if event.is_action_pressed("heat"):
		hud.show_heat = not hud.show_heat
	if event.is_action_pressed("perf"):
		hud.show_perf = not hud.show_perf
	if event.is_action_pressed("calm") and state in ["title", "paused", "over"]:
		hud.calm = not hud.calm
	if event.is_action_pressed("mute"):
		sfx.set_muted(not sfx.muted)


func _human_input() -> Dictionary:
	var move := Input.get_vector("left", "right", "up", "down")
	var mouse := get_global_mouse_position()
	if _mouse_held and move == Vector2.ZERO:
		var to := mouse - world.p_pos
		move = to.normalized() * clampf(to.length() / 80.0, 0.0, 1.0)
	var input := {"move": move, "dash": Input.is_action_just_pressed("dash"), "flare": Input.is_action_just_pressed("flare")}
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		if not _was_dash:
			input["dash"] = true
			input["dash_dir"] = (mouse - world.p_pos).normalized()
		_was_dash = true
	else:
		_was_dash = false
	return input


func _process(delta: float) -> void:
	if args.has("playtest"):
		return
	var dt := minf(delta, 1.0 / 30.0)
	if args.has("demo"):
		_drive_demo(delta)
	if hud.calm and state == "playing":
		dt *= CALM_PACE
	if _hitstop > 0.0:
		_hitstop -= delta
		dt *= 0.05
	match state:
		"title":
			world.step(dt, bot.decide(world))
			if not world.alive:
				world.reset(randi())
		"playing":
			var t0 := Time.get_ticks_usec()
			world.step(dt, bot.decide(world) if autoplay else _human_input())
			hud.step_ms = lerpf(hud.step_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.1)
	_update_visuals(delta, dt)
	hud.tick(delta)


## Scripted showcase for the README recording: title screen, then the
## autopilot flies a seeded run, with the dev overlays shown along the way.
func _drive_demo(delta: float) -> void:
	_demo_t += delta
	if state == "title" and _demo_t > 4.0:
		autoplay = true
		_start_run(int(args.get("seed", "3")))
	if state == "playing":
		if _perf_shown_at < 0.0 and world.w_pos.size() > 70:
			_perf_shown_at = world.time
		hud.show_perf = _perf_shown_at >= 0.0 and world.time - _perf_shown_at < 7.0
	if state == "over":
		_over_t += delta
		hud.show_heat = _over_t > 3.0
		if _over_t > 7.0:
			get_tree().quit()


# ------------------------------------------------------------------ juice

func _burst(pos: Vector2, color: Color, amount: int = 26, speed: float = 1.0, scale: float = 1.0) -> void:
	var p := _particles[_next_particle]
	_next_particle = (_next_particle + 1) % _particles.size()
	p.position = pos
	p.amount = amount
	p.color = color
	p.initial_velocity_max = 340.0 * speed
	p.scale_amount_max = 0.3 * scale
	p.restart()


func _ring(pos: Vector2, max_r: float, color: Color, dur: float = 0.45, width: float = 3.0) -> void:
	_rings.append({"pos": pos, "max": max_r, "c": color, "t": 0.0, "d": dur, "w": width})


func _popup(pos: Vector2, text: String, color: Color) -> void:
	_popups.append({"pos": pos, "text": text, "c": color, "t": 0.0})
	if _popups.size() > 40:
		_popups.pop_front()


func _on_killed(pos: Vector2, kind: int, points: int) -> void:
	match kind:
		World.WISP:
			_burst(pos, Color(0.75, 0.45, 1.0), 14, 0.7, 0.7)
			sfx.play("kill", randf_range(0.9, 1.3), -6.0)
			_shake = maxf(_shake, 0.12)
		World.LANCER:
			_burst(pos, Color(1.0, 0.4, 0.45), 30, 1.2)
			_ring(pos, 90, Color(1, 0.45, 0.5))
			_popup(pos, "+%d" % points, Color(1, 0.6, 0.6))
			sfx.play("big_kill", 1.3, -3.0)
			_shake = maxf(_shake, 0.35)
		World.WARDEN:
			_burst(pos, Color(0.6, 0.5, 1.0), 60, 1.6, 1.4)
			_ring(pos, 200, Color(0.65, 0.55, 1.0), 0.7, 5.0)
			_popup(pos, "+%d" % points, Color(0.8, 0.75, 1))
			sfx.play("big_kill", 0.8)
			_shake = 0.7
			_hitstop = 0.06
			_aberration = 1.0


func _on_hit(pos: Vector2, shield: int) -> void:
	_burst(pos, Color(1, 0.3, 0.35), 40, 1.3, 1.2)
	_ring(pos, 160, Color(1, 0.3, 0.4), 0.5, 4.0)
	sfx.play("hit")
	_shake = 0.9
	_hitstop = 0.09
	_aberration = 1.6
	_flash = Color(1, 0.15, 0.25, 0.35)
	_popup(pos + Vector2(0, -30), "SHIELD DOWN" if shield >= 0 else "", Color(1, 0.5, 0.55))


func _on_picked(pos: Vector2, mult: float) -> void:
	_burst(pos, Color(1, 0.85, 0.4), 8, 0.5, 0.6)
	sfx.play("pick_hi" if int(mult * 10) % 10 == 0 else "pick", 1.0 + (mult - 1.0) * 0.04, -8.0)
	if int(round(mult * 10)) % 10 == 0:
		hud.pulse_mult()
		_popup(pos, "x%.0f" % mult, Color(1, 0.85, 0.4))


func _on_dashed(pos: Vector2, _dir: Vector2) -> void:
	sfx.play("dash", randf_range(0.95, 1.1), -4.0)
	_ring(pos, 40, Color(0.5, 1, 0.95, 0.8), 0.25, 2.0)


func _on_flared(pos: Vector2) -> void:
	sfx.play("flare")
	_ring(pos, World.FLARE_RADIUS, Color(1, 0.9, 0.55), 0.8, 8.0)
	_ring(pos, World.FLARE_RADIUS * 0.7, Color(0.5, 1, 0.8), 0.65, 4.0)
	_flash = Color(1, 0.95, 0.75, 0.55)
	_shake = 1.0
	_aberration = 2.0
	_sky_energy = 2.0


func _on_wave_started(n: int) -> void:
	if state == "title":
		return
	hud.banner("WAVE %d" % n, ["The swarm gathers", "Lancers lock on: watch for the red line", "Faster now", "Wardens arrive: three dashes to break one"][clampi(n - 1, 0, 3)] if n <= 4 else "")
	sfx.play("wave")


func _on_wave_cleared(n: int, seconds: float) -> void:
	if state == "title":
		return
	hud.banner("SKY CLEAR", "wave %d in %.1f s · flare +15" % [n, seconds])
	_sky_energy = 1.6


func _on_died(summary: Dictionary) -> void:
	_burst(world.p_pos, Color(0.6, 1, 0.95), 80, 2.0, 1.6)
	_ring(world.p_pos, 300, Color(0.6, 1, 0.95), 1.0, 6.0)
	if state == "title":
		return
	sfx.play("die")
	_hitstop = 0.25
	_flash = Color(1, 1, 1, 0.6)
	hud.last_summary = summary
	if not hud.calm:  # a best score is one flown at full speed
		_save_best(summary["score"])
	world.telemetry.save(summary["score"], summary["wave_reached"])
	state = "over"
	hud.set_state("over")


func _update_visuals(real_dt: float, dt: float) -> void:
	# wisps -> multimesh
	var n := world.w_pos.size()
	_mm_glow.visible_instance_count = n
	_mm_core.visible_instance_count = n
	for i in n:
		var v := world.w_vel[i]
		var ang := v.angle()
		var stretch := 1.0 + clampf(v.length() / 250.0, 0.0, 0.9)
		var fade := clampf(world.w_age[i] / 0.9, 0.0, 1.0)
		_mm_glow.set_instance_transform_2d(i, Transform2D(ang, Vector2(48.0 * stretch, 32.0), 0.0, world.w_pos[i]))
		_mm_glow.set_instance_color(i, Color(0.7, 0.3, 1.0, 0.85 * fade))
		_mm_core.set_instance_transform_2d(i, Transform2D(ang, Vector2(12.0 * stretch, 8.0), 0.0, world.w_pos[i]))
		_mm_core.set_instance_color(i, Color(1.0, 0.75, 1.0, 0.95 * fade))
	# trail
	if world.alive:
		_trail.add_point(world.p_pos)
		while _trail.get_point_count() > (26 if world.dashing() else 18):
			_trail.remove_point(0)
	elif _trail.get_point_count() > 0:
		_trail.remove_point(0)
	_trail.default_color = Color.WHITE
	# rings & popups
	for r in _rings:
		r["t"] += dt
	_rings = _rings.filter(func(r): return r["t"] < r["d"])
	for p in _popups:
		p["t"] += real_dt
	_popups = _popups.filter(func(p): return p["t"] < 0.9)
	_glow.queue_redraw()
	get_node("Popups").queue_redraw()
	# camera shake & post
	_shake = maxf(_shake - real_dt * 2.2, 0.0)
	var s := _shake * _shake * 16.0
	_cam.offset = Vector2(randf_range(-s, s), randf_range(-s, s))
	_aberration = lerpf(_aberration, 0.0, minf(real_dt * 5.0, 1.0))
	_flash.a = maxf(_flash.a - real_dt * 1.6, 0.0)
	_sky_energy = lerpf(_sky_energy, 0.8 + world.flare / 100.0 * 0.6, minf(real_dt * 1.5, 1.0))
	_post.set_shader_parameter("aberration", _aberration + (0.25 if world.dashing() else 0.0))
	_post.set_shader_parameter("flash_color", _flash)
	_sky.set_shader_parameter("energy", _sky_energy)


func _draw_glow() -> void:
	var t := _glow_tex
	if world.alive:
		var c := Color(0.3, 1.0, 0.85, 0.75 if not world.dashing() else 1.0)
		_glow.draw_texture_rect(t, Rect2(world.p_pos - Vector2(46, 46), Vector2(92, 92)), false, c)
	for i in world.s_pos.size():
		_glow.draw_texture_rect(t, Rect2(world.s_pos[i] - Vector2(16, 16), Vector2(32, 32)), false, Color(1, 0.75, 0.3, 0.7))
	for h in world.heavies:
		var big: bool = h["kind"] == World.WARDEN
		var sz := 130.0 if big else 70.0
		var col := Color(0.5, 0.4, 1.0, 0.6) if big else Color(1.0, 0.3, 0.4, 0.6)
		_glow.draw_texture_rect(t, Rect2(h["pos"] - Vector2(sz, sz) / 2, Vector2(sz, sz)), false, col)
	for r in _rings:
		var k: float = r["t"] / r["d"]
		var ease := 1.0 - pow(1.0 - k, 3.0)
		var c: Color = r["c"]
		_glow.draw_arc(r["pos"], r["max"] * ease, 0, TAU, 64, Color(c, (1.0 - k) * c.a), r["w"] * (1.0 - k) + 1.0, true)


func _draw_popups(node: Node2D) -> void:
	for p in _popups:
		var k: float = p["t"] / 0.9
		var c: Color = p["c"]
		node.draw_string(_title_font, p["pos"] + Vector2(-40, -k * 40.0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 80, 18, Color(c, 1.0 - k * k))


# ------------------------------------------------------------------ playtests

## Headless balance check: the autopilot plays N seeded runs at a fixed 60 Hz
## step; per-run telemetry and an aggregate report are written to --out.
func _run_playtests() -> void:
	var n := int(args.get("playtest", "10"))
	var out: String = args.get("out", "user://playtests")
	var seed0 := int(args.get("seed", "1"))
	var skill := float(args.get("skill", "1.0"))
	var late := Autopilot.frames_late(float(args.get("reaction", "0")))
	var pace := float(args.get("pace", "1.0"))
	var max_seconds := float(args.get("max_seconds", "600"))
	DirAccess.make_dir_recursive_absolute(out)
	var runs: Array[Dictionary] = []
	var t0 := Time.get_ticks_msec()
	for r in n:
		var pilot := Autopilot.new(seed0 + r * 101, skill)
		pilot.late = late
		world.reset(seed0 + r)
		world.telemetry.player_label = "autopilot skill %.2f" % skill
		var frames := 0
		var peak_wisps := 0
		while world.alive and world.time < max_seconds:
			world.step(pace / 60.0, pilot.react(world))
			peak_wisps = maxi(peak_wisps, world.w_pos.size())
			frames += 1
		var s := world.telemetry.summary(world.score, world.director.wave)
		s["seed"] = seed0 + r
		s["peak_wisps"] = peak_wisps
		s["survived_cap"] = world.alive
		s["played_seconds"] = snappedf(frames / 60.0, 0.1)
		world.telemetry.save(world.score, world.director.wave, out)
		runs.append(s)
		print("run %d  seed %d  wave %d  score %d  %.0fs  hits %d  deadliest %s" % [r + 1, s["seed"], s["wave_reached"], s["score"], s["seconds"], s["hits_taken"], s["deadliest"]])
	var report := _aggregate(runs)
	report["sim_ms"] = Time.get_ticks_msec() - t0
	var f := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("REPORT ", JSON.stringify(report))
	get_tree().quit(0)


func _aggregate(runs: Array[Dictionary]) -> Dictionary:
	var waves: Array = runs.map(func(s): return s["wave_reached"])
	var scores: Array = runs.map(func(s): return s["score"])
	var secs: Array = runs.map(func(s): return s["seconds"])
	waves.sort(); scores.sort(); secs.sort()
	var deadliest := {}
	var hotspots := {}
	for s in runs:
		deadliest[s["deadliest"]] = deadliest.get(s["deadliest"], 0) + 1
		hotspots[s["hit_hotspot"]] = hotspots.get(s["hit_hotspot"], 0) + 1
	var mid := runs.size() / 2
	return {
		"runs": runs.size(),
		"median_wave": waves[mid],
		"median_score": scores[mid],
		"median_seconds": secs[mid],
		"min_wave": waves[0],
		"max_wave": waves[-1],
		"deadliest_counts": deadliest,
		"hotspot_counts": hotspots,
		"per_run": runs,
	}
