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
var _sfx: Array[AudioStreamPlayer] = []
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
	_particles.amount = 14
	_particles.lifetime = 0.5
	_particles.explosiveness = 1.0
	_particles.direction = Vector3.UP
	_particles.spread = 80.0
	_particles.initial_velocity_min = 1.5
	_particles.initial_velocity_max = 3.5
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


func _setup_audio() -> void:
	for kind in 3:
		var rate := 22050
		var dur: float = [0.09, 0.16, 0.12][kind]
		var n := int(rate * dur)
		var data := PackedByteArray()
		data.resize(n * 2)
		for i in n:
			var t := float(i) / rate
			var env := pow(1.0 - float(i) / n, 2.0)
			var s := 0.0
			match kind:
				0: s = sin(TAU * 170.0 * t * (1.0 - t * 3.0))
				1: s = randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 90.0 * t) * 0.4
				2: s = sin(TAU * (620.0 + 2600.0 * t) * t) * 0.6
			data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 11000.0))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = rate
		w.data = data
		var p := AudioStreamPlayer.new()
		p.stream = w
		p.volume_db = -6.0
		add_child(p)
		_sfx.append(p)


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
	_sfx[i].play()


func _new_game() -> void:
	seed = 12345 if _test else int(Time.get_unix_time_from_system()) % 1000000
	inv = Defs.STARTER_KIT.duplicate()
	hotbar.fill(0)
	var i := 0
	for id in [Defs.BELT, Defs.MINER, Defs.SMELTER, Defs.CHEST, Defs.HUB]:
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
				hud.toast("Willkommen auf dem Mond! Setze einen Bohrer auf eine Erzquelle und verbinde ihn per Förderband mit dem Schmelzofen. Fertige Teile lieferst du in der Zentrale ab.", 8.0)
			if OS.get_cmdline_user_args().has("--touchtest"):
				_touchtest()
			elif _test:
				_selftest_build()
		return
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

func use_at(hit: Dictionary) -> void:
	var p: Vector3i = hit["pos"]
	var id := world.get_blockv(p)
	if id >= Defs.MINER:
		var m: Machine = factory.machines.get(p)
		if m != null:
			player.release_touches()
			hud.open_machine(m)
		return
	var item: int = hotbar[sel]
	if item == 0 or count(item) <= 0:
		return
	var n: Vector3i = hit["normal"]
	if n == Vector3i.ZERO:
		return
	var t := p + n
	if t.y < 1 or t.y >= Defs.CH - 1 or world.get_blockv(t) != 0:
		return
	if item == Defs.ROCKET:
		for dy in range(1, 12):
			if t.y + dy < Defs.CH and world.get_block(t.x, t.y + dy, t.z) != 0:
				hud.toast("Die Rakete braucht freien Himmel über sich.", 3.0)
				return
		take_item(item, 1)
		start_launch(t)
		return
	if item != Defs.BELT and player.intersects_block(t):
		return
	var dir := player.build_dir() if item >= 20 else 0
	if not world.set_block(t, item, dir):
		return
	if item >= 20:
		factory.add_machine(item, t, dir)
	take_item(item, 1)
	sfx(0)


func break_block(p: Vector3i) -> void:
	var id := world.get_blockv(p)
	if id == 0 or Defs.HARDNESS.get(id, 1.0) < 0.0:
		return
	world.set_block(p, 0)
	if id >= 20:
		var c := factory.remove_machine(p)
		for k in c:
			add_item(k, c[k])
	var drop: int = Defs.DROPS.get(id, id)
	add_item(drop, 1)
	_particles.position = Vector3(p) + Vector3(0.5, 0.5, 0.5)
	_particles.color = Defs.COLORS.get(id, Color.GRAY)
	_particles.restart()
	sfx(1)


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
	var cell := Vector3i(-4, world.top_y(-4, -6) + 1, -6)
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
		"v": 2, "seed": seed, "launched": launched,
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
	if parsed is Dictionary and parsed.get("v", 0) == 2:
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
	var y := world.top_y(10, 6) + 1
	var line := [[Defs.MINER, 10], [Defs.BELT, 11], [Defs.BELT, 12], [Defs.SMELTER, 13], [Defs.BELT, 14],
		[Defs.SPLITTER, 15], [Defs.BELT, 16], [Defs.CHEST, 17]]
	for e in line:
		var p := Vector3i(e[1], y, 6)
		world.set_block(p, e[0], 1)
		factory.add_machine(e[0], p, 1)
	world.set_block(Vector3i(15, y, 7), Defs.BELT, 2)
	factory.add_machine(Defs.BELT, Vector3i(15, y, 7), 2)
	world.set_block(Vector3i(15, y, 8), Defs.HUB, 2)
	factory.add_machine(Defs.HUB, Vector3i(15, y, 8), 2)
	world.set_block(Vector3i(12, y, 9), Defs.GLASS, 0)
	world.set_block(Vector3i(12, y + 1, 9), Defs.PLANKS, 0)
	player.position = Vector3(12.5, y + 3.0, 1.0)
	player.yaw = 3.0
	player.pitch = -0.4
	if OS.get_cmdline_user_args().has("--sky"):
		player.yaw = 0.58
		player.pitch = 0.3
	Engine.time_scale = 3.0


func _selftest_finish() -> void:
	_test_t = -1e9
	var y := world.top_y(17, 6)
	var chest: Machine = factory.machines.get(Vector3i(17, y, 6))
	print("SELFTEST chest=", chest.store if chest != null else "MISSING", " delivered=", delivered, " tier=", tier,
		" fps=", Engine.get_frames_per_second(), " chunks=", world.meshed_count)
	var hit := player.ray_at(get_viewport().get_visible_rect().size * 0.5)
	print("SELFTEST centerhit=", hit)
	print("SELFTEST music=", has_music(), " playing=", _music.playing if _music != null else false, " length=", _music.stream.get_length() if _music != null else 0.0, " pos=", _music.get_playback_position() if _music != null else 0.0)
	if _test_shot != "":
		if _test_shot.ends_with("menu.png"):
			hud.open_menu()
		elif _test_shot.ends_with("machine.png"):
			hud.open_machine(factory.machines.get(Vector3i(13, y, 6)))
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


func _touchtest() -> void:
	var s := get_viewport().get_visible_rect().size
	player.position = Vector3(0.5, world.top_y(0, 0) + 1.0, 0.5)
	player.yaw = 0.0
	player.pitch = -0.6
	await get_tree().create_timer(0.5).timeout
	var c := s * Vector2(0.6, 0.5)
	var before := count(Defs.BELT)
	_touch(0, c, true)
	await get_tree().create_timer(0.05).timeout
	_touch(0, c, false)
	await get_tree().create_timer(0.3).timeout
	var hit := player.ray_at(c)
	print("TOUCH place: belts ", before, "->", count(Defs.BELT), " block=", world.get_blockv(hit["pos"]), " machines=", factory.machines.size())
	_touch(0, c, true)
	await get_tree().create_timer(1.0).timeout
	_touch(0, c, false)
	print("TOUCH mine: belts=", count(Defs.BELT), " machines=", factory.machines.size())
	_touch(0, c, true)
	await get_tree().create_timer(1.2).timeout
	_touch(0, c, false)
	print("TOUCH mine ground: inv=", inv)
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
	print("TOUCH look: yaw ", y0, " -> ", player.yaw, " belts=", count(Defs.BELT))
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
	var y := world.top_y(2, -3) + 1
	world.set_block(Vector3i(2, y, -3), Defs.HUB, 0)
	var hub := factory.add_machine(Defs.HUB, Vector3i(2, y, -3), 0)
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
	select_slot(hotbar.find(Defs.ROCKET))
	player.yaw = 0.0
	player.pitch = -0.5
	await get_tree().create_timer(0.3).timeout
	await _tap(get_viewport().get_visible_rect().size * Vector2(0.6, 0.5))
	print("GOAL cutscene started=", cutscene != null, " hud hidden=", not hud.visible, " rocket left=", count(Defs.ROCKET), " music playing=", _music.playing if _music != null else false)
	get_tree().quit()
