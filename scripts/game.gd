extends Node3D
## Wurzel des Spiels: Spielzustand (Inventar, Leiste, Meilensteine), Bauen/Abbauen, Speichern/Laden.

signal changed
signal goal_changed

const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.cfg"
const MUSIC_PATH := "res://music/efficiency.ogg"
const HOTBAR_N := 7
## Sternenhimmel mit Gasriese – rein prozedural, ohne Texturen.
const SKY_SHADER := """
shader_type sky;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 top = vec3(0.012, 0.016, 0.05);
	vec3 hor = vec3(0.2, 0.13, 0.34);
	vec3 col = mix(hor, top, pow(clamp(h, 0.0, 1.0), 0.4));
	if (h < 0.0) {
		col = mix(hor, vec3(0.04, 0.03, 0.09), clamp(-h * 3.0, 0.0, 1.0));
	}
	// Sterne
	// Sterne: Punkte in einem 3D-Raster, das die Himmelskugel schneidet (keine Verzerrung am Zenit)
	vec3 sp = d * 70.0;
	vec3 g3 = floor(sp);
	vec2 g = g3.xy + g3.z * vec2(17.0, 59.0);
	vec3 off = vec3(hash(g + 1.3), hash(g + 2.7), hash(g + 4.1)) - 0.5;
	float star = step(0.78, hash(g)) * smoothstep(0.2, 0.0, length(fract(sp) - 0.5 + off * 0.5));
	col += star * (0.4 + 0.6 * hash(g + 5.1)) * smoothstep(0.02, 0.3, h) * vec3(0.9, 0.95, 1.0);
	// Gasriese
	vec3 pd = normalize(vec3(-0.5, 0.42, -0.76));
	vec3 right = normalize(cross(pd, vec3(0.0, 1.0, 0.0)));
	vec3 upv = cross(right, pd);
	float pr = 0.2;
	vec2 pp = vec2(dot(d, right), dot(d, upv)) / pr;
	float rr = dot(pp, pp);
	if (dot(d, pd) > 0.0 && rr < 1.0) {
		vec3 n = vec3(pp, sqrt(1.0 - rr));
		float lit = max(dot(n, normalize(vec3(-0.55, 0.45, 0.7))), 0.0);
		float bands = 0.5 + 0.5 * sin(pp.y * 11.0 + sin(pp.x * 3.0) * 0.8);
		vec3 pc = mix(vec3(0.85, 0.48, 0.3), vec3(0.98, 0.82, 0.6), bands);
		col = pc * (0.06 + lit) ;
	} else if (dot(d, pd) > 0.0) {
		col += vec3(0.5, 0.35, 0.6) * smoothstep(1.5, 1.0, sqrt(rr)) * 0.25;
	}
	COLOR = col;
}
"""

var world: World
var factory: Factory
var player: Player
var hud: Hud

var seed := 0
var inv := {}  # Item -> Anzahl
var hotbar: Array[int] = []
var sel := 0
var rot := 0
var tier := 0
var delivered := {}
var ready_to_play := false
var launched := false
var cutscene: Cutscene

var _save_t := 0.0
var _saved_player: Array = []
var _test := false
var _test_t := 0.0
var _test_shot := ""
var _view_at := false
var _test_y := 0
var _snd := {}  # Name -> AudioStreamPlayer
var _hint_shown := false
var _pops: Array = []  # [MeshInstance3D, Alter]
var _particles: CPUParticles3D
var _music: AudioStreamPlayer
var music_on := true


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_test = args.has("--selftest") or args.has("--touchtest") or args.has("--cutscene") or args.has("--goaltest")
	for a in args:
		if a.begins_with("--shot="):
			_test_shot = a.substr(7)
	Atlas.build()
	hotbar.resize(HOTBAR_N)
	hotbar.fill(0)
	_setup_environment()
	_setup_audio()
	_setup_music()

	world = World.new()
	add_child(world)
	factory = Factory.new()
	factory.game = self
	add_child(factory)
	player = Player.new()
	player.game = self
	player.world = world
	add_child(player)
	hud = Hud.new()
	hud.game = self
	add_child(hud)

	var data := {} if _test else _read_save()
	if data.is_empty():
		_new_game()
	else:
		_apply_save(data)
	for a in args:
		if a.begins_with("--at="):
			var xz := a.substr(5).split(",")
			player.position = Vector3(float(xz[0]) + 0.5, Defs.CH, float(xz[1]) + 0.5)
			_view_at = true
	var mobile := OS.has_feature("mobile")
	var r := 5 if mobile else 7
	world.setup(seed, r)
	world.block_changed.connect(factory.on_block_changed)
	player.cam.far = r * 16 + 48.0
	var env: Environment = $Env.environment
	env.fog_depth_begin = r * 16 * 0.55
	env.fog_depth_end = r * 16 - 6.0
	world.center = Vector2i(floori(player.position.x) >> 4, floori(player.position.z) >> 4)
	changed.emit()
	goal_changed.emit()


func _setup_environment() -> void:
	var env := Environment.new()
	var horizon := Color(0.2, 0.13, 0.34)
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.95)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = horizon
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.name = "Env"
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	add_child(sun)
	_particles = CPUParticles3D.new()
	_particles.emitting = false
	_particles.one_shot = true
	_particles.amount = 26
	_particles.lifetime = 0.6
	_particles.gravity = Vector3(0, -14.0, 0)
	_particles.scale_amount_min = 0.5
	_particles.scale_amount_max = 1.4
	_particles.explosiveness = 1.0
	_particles.direction = Vector3.UP
	_particles.spread = 80.0
	_particles.initial_velocity_min = 2.0
	_particles.initial_velocity_max = 5.0
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3.ONE * 0.35
	var pm := BoxMesh.new()
	pm.size = Vector3.ONE * 0.12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	pm.material = mat
	_particles.mesh = pm
	add_child(_particles)


func _wave(dur: float, f: Callable, loop: bool = false) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(f.call(float(i) / rate, float(i) / n), -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


func _add_sound(key: String, stream: AudioStream, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	p.max_polyphony = 3
	add_child(p)
	_snd[key] = p


## Alle Geräusche entstehen per Code. Abbau: je Material eigener Schlag- und Bruchklang.
func _setup_audio() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lp: Array[float] = [0.0]
	var f_place := func(t: float, k: float) -> float:
		return sin(TAU * (190.0 - 110.0 * k) * t) * pow(1.0 - k, 2.0) + rng.randf_range(-1.0, 1.0) * 0.25 * pow(1.0 - k, 12.0)
	var f_ui := func(t: float, k: float) -> float:
		return sin(TAU * (620.0 + 2600.0 * t) * t) * 0.5 * pow(1.0 - k, 2.0)
	# Schläge
	var f_tick_rock := func(t: float, k: float) -> float:
		lp[0] = lp[0] * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45
		return (lp[0] * 0.9 * pow(1.0 - k, 5.0) + sin(TAU * 260.0 * t) * 0.6 * pow(1.0 - k, 3.0))
	var f_tick_soft := func(_t: float, k: float) -> float:
		lp[0] = lp[0] * 0.86 + rng.randf_range(-1.0, 1.0) * 0.14
		return lp[0] * 2.2 * sin(PI * minf(1.0, k * 1.6)) * pow(1.0 - k, 1.5)
	var f_tick_crystal := func(t: float, k: float) -> float:
		return (sin(TAU * 1568.0 * t) * 0.5 + sin(TAU * 2349.0 * t) * 0.3 + sin(TAU * 3136.0 * t) * 0.15) * pow(1.0 - k, 2.5)
	var f_tick_metal := func(t: float, k: float) -> float:
		return (sin(TAU * 410.0 * t) * 0.5 + sin(TAU * 873.0 * t) * 0.35 + rng.randf_range(-1.0, 1.0) * 0.2 * pow(1.0 - k, 9.0)) * pow(1.0 - k, 3.0)
	# Brüche
	var f_break_rock := func(t: float, k: float) -> float:
		lp[0] = lp[0] * 0.7 + rng.randf_range(-1.0, 1.0) * 0.3
		var thump := sin(TAU * (130.0 - 75.0 * k) * t) * pow(1.0 - k, 2.2)
		var grains := lp[0] * (0.9 * pow(1.0 - k, 2.0)) * (0.55 + 0.45 * signf(sin(t * 190.0)))
		return thump * 0.9 + grains * 0.9
	var f_break_soft := func(t: float, k: float) -> float:
		lp[0] = lp[0] * 0.9 + rng.randf_range(-1.0, 1.0) * 0.1
		return lp[0] * 3.4 * sin(PI * pow(k, 0.45)) * (1.0 - k) + sin(TAU * (95.0 - 40.0 * k) * t) * 0.5 * pow(1.0 - k, 3.0)
	var f_break_crystal := func(t: float, k: float) -> float:
		var v := 0.0
		var freqs := [1319.0, 1760.0, 2217.0, 2637.0, 3520.0]
		for i in 5:
			var t0: float = i * 0.035
			if t > t0:
				v += sin(TAU * freqs[i] * (t - t0)) * exp(-(t - t0) * 11.0) * 0.26
		return v + rng.randf_range(-1.0, 1.0) * 0.3 * pow(1.0 - k, 14.0)
	var f_break_metal := func(t: float, k: float) -> float:
		return (sin(TAU * (160.0 - 60.0 * k) * t) * 0.7 + sin(TAU * 523.0 * t) * 0.25 + sin(TAU * 784.0 * t) * 0.15) * pow(1.0 - k, 2.5) \
			+ rng.randf_range(-1.0, 1.0) * 0.35 * pow(1.0 - k, 10.0)
	var f_pickup := func(t: float, k: float) -> float:
		var fr := 784.0 if k < 0.45 else 1175.0
		return (sin(TAU * fr * t) * 0.45 + sin(TAU * fr * 2.0 * t) * 0.12) * minf(1.0, k * 40.0) * pow(1.0 - k, 1.6)
	var f_laser := func(t: float, _k: float) -> float:
		return (fmod(t * 110.0, 1.0) - 0.5) * 0.35 + sin(TAU * 220.0 * t) * 0.25 + sin(TAU * 663.0 * t) * 0.08 * (0.6 + 0.4 * sin(TAU * 14.0 * t))
	_add_sound("place", _wave(0.13, f_place), -5.0)
	_add_sound("ui", _wave(0.12, f_ui), -9.0)
	_add_sound("tick0", _wave(0.07, f_tick_rock), -9.0)
	_add_sound("tick1", _wave(0.08, f_tick_soft), -8.0)
	_add_sound("tick2", _wave(0.11, f_tick_crystal), -13.0)
	_add_sound("tick3", _wave(0.07, f_tick_metal), -11.0)
	_add_sound("break0", _wave(0.3, f_break_rock), -3.0)
	_add_sound("break1", _wave(0.26, f_break_soft), -3.0)
	_add_sound("break2", _wave(0.5, f_break_crystal), -7.0)
	_add_sound("break3", _wave(0.3, f_break_metal), -5.0)
	_add_sound("pickup", _wave(0.16, f_pickup), -11.0)
	_add_sound("laser", _wave(0.5, f_laser, true), -24.0)


func _setup_music() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		music_on = cfg.get_value("audio", "music", true)
	if not ResourceLoader.exists(MUSIC_PATH):
		return
	var stream = load(MUSIC_PATH)
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.volume_db = -9.0
	add_child(_music)
	if music_on:
		_music.play()


func has_music() -> bool:
	return _music != null


func set_music(on: bool) -> void:
	music_on = on
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", on)
	cfg.save(SETTINGS_PATH)
	if _music != null:
		if on and not _music.playing:
			_music.play()
		elif not on:
			_music.stop()
	changed.emit()


func sfx(i: int) -> void:
	play(["place", "break0", "ui"][i])


func play(key: String, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = _snd[key]
	p.pitch_scale = pitch
	p.play()


func loop_sound(key: String, on: bool) -> void:
	var p: AudioStreamPlayer = _snd[key]
	if on and not p.playing:
		p.play()
	elif not on and p.playing:
		p.stop()


## Klangfamilie eines Blocks: 0 Gestein, 1 weich, 2 Kristall/Eis/Glas, 3 Metall
func material_of(id: int) -> int:
	if id >= 20:
		return 3
	if id in [Defs.LOG, Defs.LEAVES, Defs.AMETHYST, Defs.ICE, Defs.GLASS]:
		return 2
	if id in [Defs.GRASS, Defs.DIRT, Defs.SAND, Defs.RUST, Defs.MOSS]:
		return 1
	return 0


func _new_game() -> void:
	seed = 12345 if _test else int(Time.get_unix_time_from_system()) % 1000000
	inv = Defs.STARTER_KIT.duplicate()
	hotbar.fill(0)
	var i := 0
	for id in [Defs.BELT, Defs.MINER, Defs.SMELTER, Defs.CHEST]:
		hotbar[i] = id
		i += 1
	sel = 0
	tier = 0
	delivered = {}
	player.position = Vector3(0.5, Defs.CH, 0.5)
	player.yaw = -2.2
	_saved_player = []


func new_world() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	_test = true  # nicht mehr speichern
	get_tree().reload_current_scene()


func _process(delta: float) -> void:
	if not ready_to_play:
		hud.set_loading(float(world.meshed_count) / world.initial_target())
		if OS.get_cmdline_user_args().has("--cutscene"):
			OS.delay_msec(25)  # Filmaufnahme: den Lade-Threads Zeit geben
		if world.initial_done():
			ready_to_play = true
			if _saved_player.is_empty():
				player.position.y = world.top_y(floori(player.position.x), floori(player.position.z)) + 1.0
				if not _view_at:
					spawn_building(Defs.HUB, Vector3i(-4, world.top_y(-4, -5) + 1, -5), 2)
			player.active = true
			hud.set_loading(-1.0)
			if _view_at:
				# Entwickleransicht: schwebender Blick über die Landschaft
				player.active = false
				player.position.y += 14.0
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--look="):
						player.yaw = float(a.substr(7))
				player.pitch = -0.38
				_test_t = 9.0
				return
			if OS.get_cmdline_user_args().has("--cutscene"):
				_cutscene_demo()
				return
			if OS.get_cmdline_user_args().has("--goaltest"):
				_goaltest()
				return
			if tier == 0 and delivered.is_empty():
				hud.toast("Willkommen auf dem Mond! Wische Gebäude aus der Leiste auf den Boden: einen Bohrer auf eine Erzquelle, dann Förderbänder zum Schmelzofen. Fertige Teile gehen in die Zentrale.", 9.0)
			if OS.get_cmdline_user_args().has("--touchtest"):
				_touchtest()
			elif _test:
				_selftest_build()
		return
	for i in range(_pops.size() - 1, -1, -1):
		var e: Array = _pops[i]
		e[1] += delta
		var k: float = e[1] / 0.16
		if k >= 1.0:
			e[0].queue_free()
			_pops.remove_at(i)
		else:
			e[0].scale = Vector3.ONE * (1.0 + 0.12 * sin(k * PI)) * (1.0 - k * k)
	_save_t += delta
	if _save_t > 20.0:
		save()
	if _test:
		_test_t += delta
		var args := OS.get_cmdline_user_args()
		if args.has("--cutscene"):
			if cutscene != null and cutscene.t > 28.5:
				get_tree().quit()
		elif _view_at:
			if _test_t > 14.0:
				_test_t = -1e9
				get_viewport().get_texture().get_image().save_png(_test_shot)
				get_tree().quit()
		elif _test_t > 14.0 and not args.has("--touchtest") and not args.has("--goaltest"):
			_selftest_finish()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		if ready_to_play:
			save()


# ---------- Inventar ----------

func count(id: int) -> int:
	return inv.get(id, 0)


func add_item(id: int, n: int) -> void:
	if id == 0 or n <= 0:
		return
	inv[id] = inv.get(id, 0) + n
	if id < 40 and not hotbar.has(id):
		var free := hotbar.find(0)
		if free >= 0:
			hotbar[free] = id
	changed.emit()


func take_item(id: int, n: int) -> bool:
	if count(id) < n:
		return false
	inv[id] -= n
	if inv[id] <= 0:
		inv.erase(id)
		var s := hotbar.find(id)
		if s >= 0:
			hotbar[s] = 0
	changed.emit()
	return true


func select_slot(i: int) -> void:
	sel = clampi(i, 0, HOTBAR_N - 1)
	changed.emit()


func assign_slot(id: int) -> void:
	var old := hotbar.find(id)
	if old >= 0:
		hotbar[old] = hotbar[sel]
	hotbar[sel] = id
	changed.emit()


func rotate_build() -> void:
	rot = (rot + 1) & 3
	sfx(2)


func can_craft(i: int) -> bool:
	var c: Dictionary = Defs.CRAFTS[i]
	if tier < c["tier"]:
		return false
	for k in c["cost"]:
		if count(k) < c["cost"][k]:
			return false
	return true


func craft(i: int) -> void:
	if not can_craft(i):
		return
	var c: Dictionary = Defs.CRAFTS[i]
	for k in c["cost"]:
		take_item(k, c["cost"][k])
	add_item(c["out"], c["n"])
	sfx(2)


# ---------- Meilensteine ----------

## Die Zentrale nimmt alles an: Was das aktuelle Ziel braucht, zählt für den Meilenstein,
## alles andere landet im Inventar (so staut sich kein Förderband).
func hub_deliver(item: int) -> bool:
	if tier < Defs.MILESTONES.size():
		var need: Dictionary = Defs.MILESTONES[tier]["need"]
		if need.has(item) and delivered.get(item, 0) < need[item]:
			delivered[item] = delivered.get(item, 0) + 1
			_check_milestone()
			return true
	add_item(item, 1)
	return true


func _check_milestone() -> void:
	var ms: Dictionary = Defs.MILESTONES[tier]
	for k in ms["need"]:
		if delivered.get(k, 0) < ms["need"][k]:
			goal_changed.emit()
			return
	tier += 1
	delivered = {}
	var extra := ""
	if tier >= Defs.MILESTONES.size():
		extra = " Endziel: Stelle %d Raketenmodule her und baue die Rakete." % Defs.ROCKET_NEED
	hud.toast("Meilenstein „%s“ geschafft! %s.%s" % [ms["name"], ms["reward"], extra], 7.0)
	sfx(2)
	goal_changed.emit()
	changed.emit()
	save()


## Was vom aktuellen Ziel liegt gerade im Inventar und könnte abgeliefert werden?
func deliverable() -> int:
	if tier >= Defs.MILESTONES.size():
		return 0
	var need: Dictionary = Defs.MILESTONES[tier]["need"]
	var n := 0
	for k in need:
		n += mini(count(k), need[k] - delivered.get(k, 0))
	return n


func deliver_from_inventory() -> void:
	if tier >= Defs.MILESTONES.size():
		return
	var need: Dictionary = Defs.MILESTONES[tier]["need"]
	var moved := 0
	for k in need:
		var n: int = mini(count(k), need[k] - delivered.get(k, 0))
		if n > 0 and take_item(k, n):
			delivered[k] = delivered.get(k, 0) + n
			moved += n
	if moved == 0:
		hud.toast("Dir fehlen noch Teile für dieses Ziel – stelle sie her und nimm sie aus den Maschinen.", 4.0)
		return
	_check_milestone()


# ---------- Bauen / Abbauen ----------

## Tippen: Maschine oder Förderband öffnen. Gebaut wird per Wischen aus der Leiste.
func use_at(hit: Dictionary) -> void:
	var m := factory.at(hit["pos"])
	if m != null:
		player.release_touches()
		hud.open_machine(m)
	elif not _hint_shown:
		_hint_shown = true
		hud.toast("Zum Bauen: Gebäude oder Block aus der Leiste auf die Fläche wischen. Halten = abbauen.", 4.0)


## Wohin käme `item`, wenn man auf diese Stelle zielt? {} oder {"cell": Anker, "ok": bool}
func place_target(item: int, hit: Dictionary) -> Dictionary:
	if hit.is_empty() or item == 0:
		return {}
	var n: Vector3i = hit["normal"]
	if n == Vector3i.ZERO:
		return {}
	var p: Vector3i = hit["pos"]
	var big: bool = Defs.big[item] == 1
	var cell := p + n
	if big and n.y == 0:
		cell = p + n * 2
	elif big and n.y < 0:
		cell = p + n * 3
	var ok := count(item) > 0
	for c in Defs.cells(item, cell):
		if c.y < 1 or c.y >= Defs.CH - 1 or world.get_blockv(c) != 0 or not world.is_loaded(c.x, c.z):
			ok = false
			break
		if item != Defs.BELT and player.intersects_block(c):
			ok = false
			break
	if ok and item == Defs.ROCKET:
		for dy in range(1, 12):
			if cell.y + dy < Defs.CH and world.get_block(cell.x, cell.y + dy, cell.z) != 0:
				ok = false
	return {"cell": cell, "ok": ok}


func place_item(item: int, cell: Vector3i, dir: int) -> bool:
	if count(item) <= 0:
		return false
	if item == Defs.ROCKET:
		take_item(item, 1)
		start_launch(cell)
		return true
	var d := dir if item >= 20 else 0
	_set_cells(item, cell, d)
	if item >= 20:
		factory.add_machine(item, cell, d)
	take_item(item, 1)
	play("place", randf_range(0.92, 1.08) * (0.75 if Defs.big[item] == 1 else 1.0))
	return true


func _set_cells(id: int, cell: Vector3i, d: int) -> void:
	for c in Defs.cells(id, cell):
		world.set_block(c, id if c == cell else Defs.PART, d)


## Gebäude ohne Inventar aufstellen (Zentrale beim Weltstart, Tests).
func spawn_building(id: int, cell: Vector3i, dir: int) -> Machine:
	_set_cells(id, cell, dir)
	return factory.add_machine(id, cell, dir)


## Anker und Block-ID dessen, was an dieser Zelle steht (Gebäudeteile zeigen auf ihr Gebäude).
func block_root(p: Vector3i) -> Array:
	var m := factory.at(p)
	if m != null:
		return [m.pos, m.type]
	return [p, world.get_blockv(p)]


func hardness_at(p: Vector3i) -> float:
	var id: int = block_root(p)[1]
	var h: float = Defs.HARDNESS.get(id, 1.0)
	return h * 2.4 if h > 0.0 and Defs.big[id] == 1 else h


func break_block(p: Vector3i) -> void:
	var root := block_root(p)
	var anchor: Vector3i = root[0]
	var id: int = root[1]
	if id == 0 or id == Defs.PART or Defs.HARDNESS.get(id, 1.0) < 0.0:
		return
	var big: bool = Defs.big[id] == 1
	for c in Defs.cells(id, anchor):
		world.set_block(c, 0)
	if id >= 20:
		var c := factory.remove_machine(anchor)
		for k in c:
			add_item(k, c[k])
	var drop: int = Defs.DROPS.get(id, id)
	add_item(drop, 1)
	var center := Vector3(anchor) + (Vector3(0.5, 1.5, 0.5) if big else Vector3(0.5, 0.5, 0.5))
	var col: Color = Defs.COLORS.get(id, Color.GRAY)
	_particles.position = center
	_particles.color = col
	_particles.emission_box_extents = Vector3.ONE * (1.3 if big else 0.4)
	_particles.restart()
	# kurzes Aufplustern und Zusammenfallen an der Stelle des Blocks
	var pop := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * (3.0 if big else 1.0) * 0.98
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.25)
	bm.material = mat
	pop.mesh = bm
	pop.position = center
	add_child(pop)
	_pops.append([pop, 0.0])
	play("break%d" % material_of(id), randf_range(0.9, 1.12))
	if drop != 0:
		get_tree().create_timer(0.13).timeout.connect(play.bind("pickup", randf_range(0.96, 1.06)))
		hud.fly_item(drop, player.cam.unproject_position(center))
	Input.vibrate_handheld(18)


# ---------- Raketenstart ----------

func start_launch(cell: Vector3i) -> void:
	launched = true
	save()
	player.release_touches()
	player.active = false
	hud.close_modal()
	hud.visible = false
	if _music != null:
		_music.stop()
	cutscene = Cutscene.new()
	cutscene.game = self
	add_child(cutscene)
	cutscene.begin(Vector3(cell.x + 0.5, cell.y, cell.z + 0.5), player.position)


func end_launch() -> void:
	cutscene = null
	player.cam.make_current()
	player.active = true
	hud.visible = true
	if _music != null and music_on:
		_music.play()
	goal_changed.emit()
	hud.toast("Demo geschafft! Du kannst frei weiterbauen.", 6.0)


func _cutscene_demo() -> void:
	player.yaw = 2.4
	player.pitch = -0.1
	await get_tree().create_timer(1.5).timeout
	var cell := Vector3i(5, world.top_y(5, -6) + 1, -6)
	start_launch(cell)


# ---------- Speichern ----------

func save() -> void:
	_save_t = 0.0
	if _test:
		return
	var sinv := {}
	for k in inv:
		sinv[str(k)] = inv[k]
	var sdel := {}
	for k in delivered:
		sdel[str(k)] = delivered[k]
	var data := {
		"v": 3, "seed": seed, "launched": launched,
		"player": [player.position.x, player.position.y, player.position.z, player.yaw, player.pitch],
		"inv": sinv, "hotbar": hotbar, "sel": sel, "tier": tier, "delivered": sdel,
		"edits": world.edits_to_json(), "machines": factory.to_json(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if parsed is Dictionary and parsed.get("v", 0) == 3:
		return parsed
	return {}


func _apply_save(d: Dictionary) -> void:
	seed = int(d["seed"])
	inv = {}
	for k in d["inv"]:
		inv[int(k)] = int(d["inv"][k])
	for i in HOTBAR_N:
		hotbar[i] = int(d["hotbar"][i])
	sel = int(d["sel"])
	tier = int(d["tier"])
	launched = bool(d.get("launched", false))
	delivered = {}
	for k in d["delivered"]:
		delivered[int(k)] = int(d["delivered"][k])
	_saved_player = d["player"]
	player.position = Vector3(_saved_player[0], _saved_player[1], _saved_player[2])
	player.yaw = _saved_player[3]
	player.pitch = _saved_player[4]
	world.edits_from_json(d["edits"])
	factory.from_json(d["machines"])


# ---------- Selbsttest (nur mit "-- --selftest") ----------

func _selftest_build() -> void:
	# Bohrer (auf der Eisenquelle) -> Bänder -> Schmelzofen -> Split-Band -> Lager / Kurve -> Zentrale
	var y := world.top_y(10, 6) + 1
	_test_y = y
	spawn_building(Defs.MINER, Vector3i(10, y, 6), 3)
	for x in [8, 7, 6]:
		_test_belt(Vector3i(x, y, 6), 3)
	spawn_building(Defs.SMELTER, Vector3i(4, y, 6), 3)
	var sp := _test_belt(Vector3i(2, y, 6), 3)
	factory.set_belt_mode(sp, Defs.BELT_SPLIT)
	_test_belt(Vector3i(1, y, 6), 3)
	world.set_block(Vector3i(0, y, 6), Defs.CHEST, 3)
	factory.add_machine(Defs.CHEST, Vector3i(0, y, 6), 3)
	# Abzweig nach Norden mit einer Kurve nach Westen in eine zweite Zentrale
	_test_belt(Vector3i(2, y, 5), 0)
	_test_belt(Vector3i(2, y, 4), 3)
	_test_belt(Vector3i(1, y, 4), 3)
	spawn_building(Defs.HUB, Vector3i(-1, y, 4), 0)
	world.set_block(Vector3i(7, y, 9), Defs.GLASS, 0)
	world.set_block(Vector3i(7, y + 1, 9), Defs.PLANKS, 0)
	player.active = false
	player.position = Vector3(4.5, y + 8.0, 15.0)
	player.yaw = 0.0
	player.pitch = -0.75
	if OS.get_cmdline_user_args().has("--top"):
		var mg := _test_belt(Vector3i(3, y, 9), 3)
		factory.set_belt_mode(mg, Defs.BELT_MERGE)
		_test_belt(Vector3i(4, y, 9), 3)
		_test_belt(Vector3i(3, y, 10), 0)
		_test_belt(Vector3i(2, y, 9), 3)
		_test_belt(Vector3i(1, y, 9), 0)
		player.position = Vector3(2.5, y + 5.0, 7.5)
		player.pitch = -1.5
	if OS.get_cmdline_user_args().has("--sky"):
		player.yaw = 0.58
		player.pitch = 0.3
	Engine.time_scale = 3.0


func _test_belt(p: Vector3i, d: int) -> Machine:
	world.set_block(p, Defs.BELT, d)
	return factory.add_machine(Defs.BELT, p, d)


func _selftest_finish() -> void:
	_test_t = -1e9
	var y := _test_y
	var chest: Machine = factory.machines.get(Vector3i(0, y, 6))
	var miner: Machine = factory.machines.get(Vector3i(10, y, 6))
	var shapes := []
	for q in [Vector3i(7, y, 6), Vector3i(2, y, 6), Vector3i(2, y, 4), Vector3i(1, y, 4)]:
		var bm: Machine = factory.machines.get(q)
		shapes.append([bm.shape, bm.mode])
	print("SELFTEST miner ore=", miner.ore, " belts [shape,mode]=", shapes, " parts=", factory.parts.size(), " inv=", inv)
	print("SELFTEST chest=", chest.store if chest != null else "MISSING", " delivered=", delivered, " tier=", tier,
		" fps=", Engine.get_frames_per_second(), " chunks=", world.meshed_count)
	var hit := player.ray_at(get_viewport().get_visible_rect().size * 0.5)
	print("SELFTEST centerhit=", hit)
	print("SELFTEST music=", has_music(), " playing=", _music.playing if _music != null else false, " length=", _music.stream.get_length() if _music != null else 0.0, " pos=", _music.get_playback_position() if _music != null else 0.0)
	if _test_shot != "":
		if _test_shot.ends_with("menu.png"):
			hud.open_menu()
		elif _test_shot.ends_with("machine.png"):
			hud.open_machine(factory.machines.get(Vector3i(2, y, 6)))
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(_test_shot)
	get_tree().quit()


func _touch(idx: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)


func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)


func _swipe(idx: int, from: Vector2, to: Vector2, hold: float = 0.0) -> void:
	_touch(idx, from, true)
	var prev := from
	for i in range(1, 9):
		var q := from.lerp(to, i / 8.0)
		_drag(idx, q, q - prev)
		prev = q
		await get_tree().create_timer(0.03).timeout
	if hold > 0.0:
		await get_tree().create_timer(hold).timeout


func _touchtest() -> void:
	var s := get_viewport().get_visible_rect().size
	player.position = Vector3(0.5, world.top_y(0, 0) + 1.0, 0.5)
	player.yaw = 0.0
	player.pitch = -0.6
	await get_tree().create_timer(0.5).timeout
	var c := s * Vector2(0.6, 0.5)
	var slot0: Vector2 = hud.slots[0].position + hud.slots[0].size * 0.5
	var slot1: Vector2 = hud.slots[1].position + hud.slots[1].size * 0.5
	# Tippen baut nicht mehr
	var before := count(Defs.BELT)
	await _tap(c)
	print("TOUCH tap places nothing: belts ", before, "->", count(Defs.BELT))
	# Wischen aus der Leiste setzt ein Band
	await _swipe(0, slot0, c)
	print("TOUCH swipe ghost=", player.ghost_visible())
	_touch(0, c, false)
	await get_tree().create_timer(0.3).timeout
	var hit := player.ray_at(c)
	print("TOUCH swipe place: belts ", before, "->", count(Defs.BELT), " block=", world.get_blockv(hit["pos"]), " machines=", factory.machines.size())
	# Band antippen -> Dialog mit Split/Merge
	await _tap(c)
	var bs := _find_button(hud.modal_body, "Split")
	print("TOUCH belt dialog open=", hud.modal.visible, " split button=", bs != null)
	if bs != null:
		await _tap(bs.get_global_rect().get_center())
		print("TOUCH belt mode=", factory.at(hit["pos"]).mode)
	hud.close_modal()
	await get_tree().create_timer(0.2).timeout
	# Halten baut ab (mit Fortschritt, Strahl und Rissen)
	_touch(0, c, true)
	await get_tree().create_timer(0.3).timeout
	print("TOUCH mining fx: beam=", player.beam_visible(), " cracks=", player.cracks_visible())
	await get_tree().create_timer(0.7).timeout
	_touch(0, c, false)
	print("TOUCH mine: belts=", count(Defs.BELT), " machines=", factory.machines.size())
	if _test_shot.ends_with("mine.png"):
		var gp := s * Vector2(0.5, 0.42)
		_touch(0, gp, true)
		await get_tree().create_timer(0.62).timeout
		get_viewport().get_texture().get_image().save_png(_test_shot)
		_touch(0, gp, false)
		await _swipe(0, slot1, s * Vector2(0.7, 0.45))
		await get_tree().create_timer(0.2).timeout
		get_viewport().get_texture().get_image().save_png(_test_shot.replace("mine.png", "ghost.png"))
		_touch(0, s * Vector2(0.7, 0.45), false)
		get_tree().quit()
		return
	# Bänder ziehen: kurz halten, dann weiterwischen -> Linie mit Kurve
	before = count(Defs.BELT)
	var a := s * Vector2(0.45, 0.62)
	await _swipe(0, slot0, a, 0.5)
	var prev := a
	for q in [s * Vector2(0.45, 0.45), s * Vector2(0.62, 0.45)]:
		for i in range(1, 13):
			var w := prev.lerp(q, i / 12.0)
			_drag(0, w, Vector2.ZERO)
			await get_tree().create_timer(0.04).timeout
		prev = q
	_touch(0, prev, false)
	await get_tree().create_timer(0.2).timeout
	var curved := 0
	for m: Machine in factory.machines.values():
		if m.type == Defs.BELT and m.shape != 0:
			curved += 1
	for m: Machine in factory.machines.values():
		if m.type == Defs.BELT:
			print("TOUCH   belt ", m.pos, " dir=", m.dir, " shape=", m.shape)
	print("TOUCH   end target=", place_target(Defs.BELT, player.ray_at(prev, Player.REACH_BUILD, true)), " ", player.ray_at(prev, Player.REACH_BUILD, true))
	print("TOUCH paint: belts ", before, "->", count(Defs.BELT), " curved=", curved)
	_touch(0, c, true)
	await get_tree().create_timer(1.2).timeout
	_touch(0, c, false)
	print("TOUCH mine ground: inv=", inv)
	# Großes Gebäude wischen
	var mb := count(Defs.MINER)
	await _swipe(0, slot1, s * Vector2(0.75, 0.6))
	_touch(0, s * Vector2(0.75, 0.6), false)
	await get_tree().create_timer(0.3).timeout
	print("TOUCH building target=", place_target(Defs.MINER, player.ray_at(s * Vector2(0.75, 0.6), Player.REACH_BUILD, true)))
	print("TOUCH building: miners ", mb, "->", count(Defs.MINER), " parts=", factory.parts.size())
	if _test_shot != "":
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(_test_shot)
	var j := s * Vector2(0.15, 0.7)
	var p0 := player.position
	_touch(1, j, true)
	_drag(1, j + Vector2(0, -70), Vector2(0, -70))
	await get_tree().create_timer(1.0).timeout
	_touch(1, j + Vector2(0, -70), false)
	print("TOUCH move: ", p0, " -> ", player.position)
	var y0 := player.yaw
	_touch(2, c, true)
	_drag(2, c + Vector2(100, 0), Vector2(100, 0))
	_touch(2, c + Vector2(100, 0), false)
	await get_tree().create_timer(0.1).timeout
	print("TOUCH look: yaw ", y0, " -> ", player.yaw)
	_touch(0, hud.c_jump, true)
	await get_tree().create_timer(0.25).timeout
	print("TOUCH jump: y=", player.position.y, " vel=", player.vel.y)
	_touch(0, hud.c_jump, false)
	_touch(0, hud.r_menu.get_center(), true)
	_touch(0, hud.r_menu.get_center(), false)
	await get_tree().create_timer(0.2).timeout
	print("TOUCH menu open=", hud.modal.visible)
	get_tree().quit()


func _find_button(n: Node, prefix: String) -> Button:
	for c in n.get_children():
		if c is Button and c.text.begins_with(prefix):
			return c
		var r := _find_button(c, prefix)
		if r != null:
			return r
	return null


func _tap(pos: Vector2) -> void:
	_touch(0, pos, true)
	await get_tree().create_timer(0.08).timeout
	_touch(0, pos, false)
	await get_tree().create_timer(0.5).timeout


## Meilensteine über echte Touch-Eingaben: Menü → Ziele → Abliefern, danach Zentrale antippen → Abliefern.
func _goaltest() -> void:
	await get_tree().create_timer(0.5).timeout
	add_item(Defs.IRON_INGOT, 12)
	await _tap(hud.r_menu.get_center())
	var tab := _find_button(hud.modal_tabs, "Ziele")
	await _tap(tab.get_global_rect().get_center())
	#print("GOAL dbg modal=", hud.modal.visible, " tab=", hud.cur_tab, " tabrect=", tab.get_global_rect(), " pending=", hud._rebuild_pending, " mouse=", Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), " kids=", hud.modal_body.get_child_count())
	var b := _find_button(hud.modal_body, "Abliefern")
	print("GOAL button=", b.text if b != null else "MISSING", " disabled=", b.disabled if b != null else true)
	await _tap(b.get_global_rect().get_center())
	print("GOAL after menu deliver: tier=", tier, " ingots=", count(Defs.IRON_INGOT))
	hud.close_modal()
	# Ziel 2 über die Zentrale
	var hub := factory.at(Vector3i(-4, world.top_y(-4, -5), -5))
	print("GOAL hub prebuilt=", hub != null and hub.type == Defs.HUB)
	add_item(Defs.IRON_PLATE, 20)
	add_item(Defs.WIRE, 25)
	hud.open_machine(hub)
	await get_tree().create_timer(0.6).timeout
	b = _find_button(hud.modal_body, "Abliefern")
	await _tap(b.get_global_rect().get_center())
	print("GOAL after hub deliver: tier=", tier, " wire=", count(Defs.WIRE), " plate=", count(Defs.IRON_PLATE))
	# Zentrale nimmt per Band auch Fremdteile an (landen im Inventar)
	print("GOAL hub accepts foreign item=", factory.accept(hub, Defs.COAL, Vector3.ZERO), " coal=", count(Defs.COAL))
	hud.close_modal()
	# Endziel: Rakete herstellen
	tier = Defs.MILESTONES.size()
	add_item(Defs.ROCKET_PART, Defs.ROCKET_NEED)
	goal_changed.emit()
	var ci := 0
	for i in Defs.CRAFTS.size():
		if Defs.CRAFTS[i]["out"] == Defs.ROCKET:
			ci = i
	print("GOAL can craft rocket=", can_craft(ci), " goal='", hud.goal_label.text.replace("\n", " | "), "'")
	craft(ci)
	print("GOAL rocket=", count(Defs.ROCKET), " hotbar=", hotbar, " goal='", hud.goal_label.text.replace("\n", " | "), "'")
	# Rakete per Tipp aufstellen
	player.yaw = 0.0
	player.pitch = -0.5
	await get_tree().create_timer(0.3).timeout
	var rs: Panel = hud.slots[hotbar.find(Defs.ROCKET)]
	var rp := get_viewport().get_visible_rect().size * Vector2(0.6, 0.5)
	await _swipe(0, rs.position + rs.size * 0.5, rp)
	_touch(0, rp, false)
	await get_tree().create_timer(0.3).timeout
	print("GOAL cutscene started=", cutscene != null, " hud hidden=", not hud.visible, " rocket left=", count(Defs.ROCKET), " music playing=", _music.playing if _music != null else false)
	get_tree().quit()
