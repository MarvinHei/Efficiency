class_name Cutscene
extends Node3D
## Abflug-Sequenz in der Außenansicht: Astronaut geht zur Rakete, steigt ein, Start, Abspann.
## Alles (Modelle, Partikel, Geräusche) entsteht per Code. Die Hintergrundmusik schweigt.

const T_WALK := 1.4
const T_CLIMB := 6.0
const T_ENTER := 8.4
const T_DOOR := 9.0
const T_BEEP := 9.9
const T_IGNITE := 12.9
const T_LIFT := 14.2
const T_CREDITS := 20.5
const T_BUTTON := 25.0
const ACCENT := Color(0.96, 0.65, 0.14)
const HATCH_Y := 1.35

var game
var t := 0.0
var done := false

var _base := Vector3.ZERO
var _start := Vector3.ZERO
var _dir := Vector3(0, 0, 1)
var _side := Vector3(1, 0, 0)
var _cam: Camera3D
var _rocket: Node3D
var _door: Node3D
var _flame: Node3D
var _fire: CPUParticles3D
var _smoke: CPUParticles3D
var _astro: Node3D
var _limbs: Array[Node3D] = []
var _astro_y := 0.0
var _ui: CanvasLayer
var _shade: ColorRect
var _lines: Array[Control] = []
var _button: Button
var _snd := {}
var _fired := {}
var _step_t := 0.0
var _look := Vector3.ZERO
var _rise := 0.0


func begin(base: Vector3, from: Vector3) -> void:
	_base = base
	var d := Vector3(from.x - base.x, 0, from.z - base.z)
	if d.length() > 0.5:
		_dir = d.normalized()
	_side = Vector3(_dir.z, 0, -_dir.x)
	var dist := clampf(d.length(), 6.5, 9.0)
	_start = base + _dir * dist
	_start.y = _ground(_start)
	_astro_y = _start.y
	_build_rocket()
	_build_astronaut()
	_build_fx()
	_build_audio()
	_build_ui()
	_cam = Camera3D.new()
	_cam.fov = 68.0
	_cam.near = 0.1
	_cam.far = 900.0
	add_child(_cam)
	_look = _base + Vector3.UP * 3.0
	_update(0.0)
	_cam.make_current()


func _ground(p: Vector3) -> float:
	return game.world.top_y(floori(p.x), floori(p.z)) + 1.0


# ---------- Modelle ----------

func _mat(col: Color, lit: bool = true, metal: float = 0.1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.55
	m.metallic = metal
	m.disable_fog = true
	if not lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.set("material", mat)
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(top: float, bottom: float, h: float, seg: int = 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _build_rocket() -> void:
	_rocket = Node3D.new()
	_rocket.position = _base
	_rocket.rotation.y = atan2(_dir.x, _dir.z)
	add_child(_rocket)
	var white := _mat(Color(0.93, 0.94, 0.97))
	var red := _mat(Color(0.9, 0.3, 0.2))
	var dark := _mat(Color(0.16, 0.17, 0.21), true, 0.5)
	var orange := _mat(ACCENT)
	_part(_rocket, _cyl(0.4, 0.68, 0.75), dark, Vector3(0, 0.55, 0))
	_part(_rocket, _cyl(0.9, 0.78, 0.5), white, Vector3(0, 1.15, 0))
	_part(_rocket, _cyl(0.9, 0.9, 4.2), white, Vector3(0, 3.5, 0))
	_part(_rocket, _cyl(0.93, 0.93, 0.28), orange, Vector3(0, 1.62, 0))
	_part(_rocket, _cyl(0.93, 0.93, 0.28), orange, Vector3(0, 5.3, 0))
	_part(_rocket, _cyl(0.0, 0.9, 2.3), red, Vector3(0, 6.75, 0))
	_part(_rocket, _cyl(0.03, 0.03, 0.9, 6), dark, Vector3(0, 8.2, 0))
	# Leitwerke (zugleich Standbeine), diagonal, damit die Luke frei bleibt
	for k in 4:
		var piv := Node3D.new()
		piv.rotation.y = PI * 0.25 + k * PI * 0.5
		_rocket.add_child(piv)
		_part(piv, _box(Vector3(0.14, 1.5, 0.9)), red, Vector3(0, 1.2, 1.2))
		var foot := _part(piv, _box(Vector3(0.14, 1.3, 0.5)), red, Vector3(0, 0.55, 1.6))
		foot.rotation.x = -0.35
	# Fenster
	var win := SphereMesh.new()
	win.radius = 0.34
	win.height = 0.68
	_part(_rocket, win, _mat(Color(0.3, 0.75, 0.95), true, 0.6), Vector3(0, 4.3, 0.68))
	var ring := _cyl(0.42, 0.42, 0.1)
	var rm := _part(_rocket, ring, dark, Vector3(0, 4.3, 0.86))
	rm.rotation.x = PI * 0.5
	# Luke: dunkle Öffnung, davor die Tür (fährt zum Schließen davor)
	_part(_rocket, _box(Vector3(0.74, 1.3, 0.1)), _mat(Color(0.03, 0.03, 0.05), false), Vector3(0, HATCH_Y + 0.65, 0.87))
	_door = Node3D.new()
	_door.position = Vector3(0.39, HATCH_Y + 0.65, 0.9)
	_door.rotation.y = 1.9
	_rocket.add_child(_door)
	_part(_door, _box(Vector3(0.78, 1.34, 0.07)), _mat(Color(0.78, 0.8, 0.85)), Vector3(-0.39, 0, 0))
	# Leiter
	for sx in [-0.26, 0.26]:
		_part(_rocket, _box(Vector3(0.05, HATCH_Y, 0.05)), dark, Vector3(sx, HATCH_Y * 0.5, 1.0))
	for i in 5:
		_part(_rocket, _box(Vector3(0.52, 0.05, 0.05)), dark, Vector3(0, 0.2 + i * 0.27, 1.0))
	# Triebwerksflamme
	_flame = Node3D.new()
	_flame.position = Vector3(0, 0.2, 0)
	_flame.visible = false
	_rocket.add_child(_flame)
	var fm := _mat(Color(1.0, 0.55, 0.12, 0.85), false)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_part(_flame, _cyl(0.55, 0.0, 3.4, 12), fm, Vector3(0, -1.7, 0))
	_part(_flame, _cyl(0.3, 0.0, 2.0, 10), _mat(Color(1.0, 0.95, 0.7), false), Vector3(0, -1.0, 0))


func _limb(parent: Node3D, pivot: Vector3, size: Vector3, mat: Material) -> Node3D:
	var p := Node3D.new()
	p.position = pivot
	parent.add_child(p)
	_part(p, _box(size), mat, Vector3(0, -size.y * 0.5, 0))
	_limbs.append(p)
	return p


func _build_astronaut() -> void:
	_astro = Node3D.new()
	_astro.position = _start
	add_child(_astro)
	var suit := _mat(Color(0.92, 0.93, 0.95))
	var grey := _mat(Color(0.45, 0.48, 0.55))
	# Reihenfolge der Glieder: Bein L, Bein R, Arm L, Arm R
	_limb(_astro, Vector3(-0.15, 0.8, 0), Vector3(0.24, 0.8, 0.28), suit)
	_limb(_astro, Vector3(0.15, 0.8, 0), Vector3(0.24, 0.8, 0.28), suit)
	_limb(_astro, Vector3(-0.39, 1.42, 0), Vector3(0.18, 0.64, 0.22), suit)
	_limb(_astro, Vector3(0.39, 1.42, 0), Vector3(0.18, 0.64, 0.22), suit)
	_part(_astro, _box(Vector3(0.58, 0.66, 0.36)), suit, Vector3(0, 1.12, 0))
	_part(_astro, _box(Vector3(0.6, 0.1, 0.38)), _mat(ACCENT), Vector3(0, 0.84, 0))
	_part(_astro, _box(Vector3(0.44, 0.56, 0.2)), grey, Vector3(0, 1.16, -0.27))
	var helm := SphereMesh.new()
	helm.radius = 0.28
	helm.height = 0.56
	_part(_astro, helm, suit, Vector3(0, 1.7, 0))
	var visor := SphereMesh.new()
	visor.radius = 0.21
	visor.height = 0.42
	_part(_astro, visor, _mat(Color(0.95, 0.6, 0.15), true, 0.8), Vector3(0, 1.7, 0.12))


func _build_fx() -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.disable_fog = true
	sm.material = pm
	# Abgasstrahl (bleibt als Spur in der Welt stehen)
	_fire = CPUParticles3D.new()
	_fire.mesh = sm
	_fire.emitting = false
	_fire.local_coords = false
	_fire.amount = 110
	_fire.lifetime = 1.5
	_fire.direction = Vector3.DOWN
	_fire.spread = 9.0
	_fire.gravity = Vector3.ZERO
	_fire.initial_velocity_min = 6.0
	_fire.initial_velocity_max = 11.0
	_fire.scale_amount_min = 0.5
	_fire.scale_amount_max = 1.1
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(1, 2.2))
	_fire.scale_amount_curve = sc
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 0.97, 0.7, 1), Color(1, 0.62, 0.15, 0.95), Color(0.75, 0.72, 0.8, 0.5), Color(0.6, 0.6, 0.7, 0)])
	_fire.color_ramp = g
	_fire.position = Vector3(0, 0.2, 0)
	_rocket.add_child(_fire)
	# Staubwolke am Boden
	_smoke = CPUParticles3D.new()
	_smoke.mesh = sm
	_smoke.emitting = false
	_smoke.amount = 140
	_smoke.lifetime = 3.2
	_smoke.direction = Vector3(1, 0, 0)
	_smoke.spread = 180.0
	_smoke.flatness = 0.92
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.initial_velocity_min = 2.5
	_smoke.initial_velocity_max = 6.5
	_smoke.damping_min = 1.2
	_smoke.damping_max = 2.0
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.5
	var g2 := Gradient.new()
	g2.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g2.colors = PackedColorArray([Color(1, 0.8, 0.5, 0.6), Color(0.8, 0.77, 0.88, 0.4), Color(0.7, 0.68, 0.8, 0)])
	_smoke.color_ramp = g2
	_smoke.position = _base + Vector3(0, 0.4, 0)
	add_child(_smoke)


# ---------- Geräusche ----------

func _wave(rate: int, dur: float, f: Callable, loop: bool = false) -> AudioStreamWAV:
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(f.call(float(i) / rate, float(i) / n), -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = int(rate * 2.0)
		w.loop_end = n
	return w


func _player(key: String, stream: AudioStream, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	_snd[key] = p


func _build_audio() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var f_step := func(ts: float, k: float) -> float:
		return (rng.randf_range(-1.0, 1.0) * 0.5 + sin(TAU * 70.0 * ts) * 0.7) * pow(1.0 - k, 2.5)
	var f_clunk := func(ts: float, k: float) -> float:
		var body := sin(TAU * 96.0 * ts) * 0.7 + sin(TAU * 340.0 * ts) * 0.25 * pow(1.0 - k, 6.0)
		return (body + rng.randf_range(-1.0, 1.0) * 0.4 * pow(1.0 - k, 10.0)) * pow(1.0 - k, 2.0)
	var f_beep := func(ts: float, k: float) -> float:
		return sin(TAU * 880.0 * ts) * 0.6 * minf(1.0, minf(k * 30.0, (1.0 - k) * 12.0))
	var f_go := func(ts: float, k: float) -> float:
		return sin(TAU * 1320.0 * ts) * 0.6 * minf(1.0, minf(k * 40.0, (1.0 - k) * 5.0))
	# Triebwerk: tiefes Grollen aus gefiltertem Rauschen, als Schleife
	var st := [0.0, 0.0]
	var f_rumble := func(ts: float, _k: float) -> float:
		var wn := rng.randf_range(-1.0, 1.0)
		st[0] = st[0] * 0.985 + wn * 0.11
		st[1] = st[1] * 0.8 + wn * 0.2
		var rise := minf(1.0, ts / 1.4)
		return (st[0] * 1.5 + st[1] * 0.22 + sin(TAU * 41.0 * ts) * 0.12) * rise * rise
	_player("step", _wave(22050, 0.09, f_step), -9.0)
	_player("clunk", _wave(22050, 0.35, f_clunk), -3.0)
	_player("beep", _wave(22050, 0.2, f_beep), -10.0)
	_player("go", _wave(22050, 0.7, f_go), -10.0)
	_player("rumble", _wave(11025, 8.0, f_rumble, true), -4.0)


func _play(key: String, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = _snd[key]
	p.pitch_scale = pitch
	p.play()


func _once(key: String, at: float) -> bool:
	if t >= at and not _fired.has(key):
		_fired[key] = true
		return true
	return false


# ---------- Abspann ----------

func _credit(vb: VBoxContainer, text: String, size: int, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 6)
	l.modulate.a = 0.0
	vb.add_child(l)
	_lines.append(l)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	_shade = ColorRect.new()
	_shade.color = Color(0.01, 0.01, 0.04, 0.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_shade)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.theme = game.hud.root.theme
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(vb)
	_credit(vb, "EFFICIENCY", 84, ACCENT)
	_credit(vb, "Thanks for Playing the Demo", 44, Color.WHITE)
	_credit(vb, " ", 12, Color.WHITE)
	_credit(vb, "Deine Fabrik hat dich zu den Sternen gebracht.", 24, Color(1, 1, 1, 0.8))
	_credit(vb, "Soundtrack: „Efficiency“", 22, Color(1, 1, 1, 0.65))
	_credit(vb, "Erstellt mit der Godot Engine", 22, Color(1, 1, 1, 0.65))
	_credit(vb, " ", 12, Color.WHITE)
	_button = Button.new()
	_button.text = "Weiterspielen"
	_button.custom_minimum_size = Vector2(260, 60)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.modulate.a = 0.0
	_button.disabled = true
	_button.pressed.connect(_finish)
	vb.add_child(_button)


func _finish() -> void:
	if done:
		return
	done = true
	game.end_launch()
	queue_free()


# ---------- Ablauf ----------

func _process(delta: float) -> void:
	if done:
		return
	var dt := minf(delta, 0.1)
	t += dt
	_update(dt)


func _update(dt: float) -> void:
	_animate_astronaut(dt)
	_animate_rocket(dt)
	_animate_camera(dt)
	_animate_credits()


func _animate_astronaut(dt: float) -> void:
	if t >= T_DOOR:
		_astro.visible = false
		return
	var door := _base + _dir * 1.32
	var swing := 0.0
	if t < T_WALK:
		_astro.position = _start
		_face(-_dir)
	elif t < T_CLIMB:
		var k := (t - T_WALK) / (T_CLIMB - T_WALK)
		k = k * k * (3.0 - 2.0 * k)
		var p := _start.lerp(door, k)
		_astro_y = lerpf(_astro_y, _ground(p) if k < 0.93 else _base.y, minf(1.0, dt * 9.0))
		p.y = _astro_y
		_astro.position = p
		_face(-_dir)
		swing = sin((t - T_WALK) * 8.5) * 0.62 * minf(1.0, minf(k * 12.0, (1.0 - k) * 10.0) + 0.15)
		_step_t -= dt
		if _step_t <= 0.0 and k < 0.97:
			_step_t = 0.37
			_play("step", randf_range(0.85, 1.15))
		_limbs[0].rotation.x = swing
		_limbs[1].rotation.x = -swing
		_limbs[2].rotation.x = -swing * 0.8
		_limbs[3].rotation.x = swing * 0.8
	elif t < T_ENTER:
		# Leiter hinauf: Arme greifen abwechselnd nach oben
		var k := (t - T_CLIMB) / (T_ENTER - T_CLIMB)
		_astro.position = Vector3(door.x, _base.y + k * HATCH_Y, door.z)
		_face(-_dir)
		swing = sin((t - T_CLIMB) * 7.0)
		_limbs[0].rotation.x = -0.5 - swing * 0.4
		_limbs[1].rotation.x = -0.5 + swing * 0.4
		_limbs[2].rotation.x = -2.5 + swing * 0.45
		_limbs[3].rotation.x = -2.5 - swing * 0.45
		_step_t -= dt
		if _step_t <= 0.0:
			_step_t = 0.45
			_play("step", 1.5)
	else:
		# durch die Luke ins Innere
		var k := (t - T_ENTER) / (T_DOOR - T_ENTER)
		_astro.position = Vector3(door.x, _base.y + HATCH_Y, door.z).lerp(_base + Vector3(0, HATCH_Y, 0), k)
		_astro.scale = Vector3.ONE * (1.0 - 0.35 * k)
		for l in _limbs:
			l.rotation.x = lerpf(l.rotation.x, 0.0, minf(1.0, dt * 8.0))


func _face(v: Vector3) -> void:
	_astro.rotation.y = atan2(v.x, v.z)


func _animate_rocket(dt: float) -> void:
	# Aufbau: die Rakete fährt aus dem Boden hoch
	if t < 1.0:
		var k := t / 1.0
		k = 1.0 - pow(1.0 - k, 3.0)
		_rocket.scale = Vector3(1.0, maxf(0.02, k), 1.0)
	else:
		_rocket.scale = Vector3.ONE
	if _once("thud", 0.75):
		_play("clunk", 0.6)
	# Tür
	var dk := clampf((t - T_DOOR) / 0.6, 0.0, 1.0)
	_door.rotation.y = 1.9 * (1.0 - dk) * (1.0 - dk)
	if _once("door", T_DOOR + 0.55):
		_play("clunk", 1.0)
	for i in 3:
		if _once("beep%d" % i, T_BEEP + i):
			_play("beep")
	if _once("rumble", T_IGNITE - 0.5):
		_play("rumble")
	if _once("go", T_IGNITE):
		_play("go")
		_flame.visible = true
		_fire.emitting = true
		_smoke.emitting = true
	if t >= T_IGNITE:
		var f := 0.85 + 0.25 * sin(t * 47.0) + 0.1 * sin(t * 91.0)
		var grow := clampf((t - T_IGNITE) / 1.2, 0.2, 1.0)
		_flame.scale = Vector3(0.9 + 0.1 * f, f * grow * (1.0 + minf(_rise * 0.02, 0.6)), 0.9 + 0.1 * f)
	if t >= T_LIFT:
		var s := t - T_LIFT
		_rise = 0.9 * s * s + 0.16 * s * s * s
		_rocket.position = _base + Vector3(0, _rise, 0)
		_rocket.rotation.z = sin(s * 0.7) * 0.012
		if _rise > 14.0:
			_smoke.emitting = false
	elif t >= T_IGNITE:
		_rocket.position = _base + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.02
	# Triebwerk wird mit der Entfernung leiser
	var rp: AudioStreamPlayer = _snd["rumble"]
	if rp.playing:
		rp.volume_db = -4.0 - clampf(_rise / 16.0, 0.0, 26.0) - clampf((t - T_CREDITS - 2.0) * 4.0, 0.0, 40.0)
		if t > T_CREDITS + 9.0:
			rp.stop()


func _animate_camera(dt: float) -> void:
	var pos: Vector3
	var target: Vector3
	var fov := 68.0
	var snap := false
	if t < T_CLIMB:
		# Verfolgerkamera schräg hinter dem Astronauten
		var a := _astro.position
		pos = a + _dir * 3.6 + _side * 1.7 + Vector3(0, 2.4, 0)
		target = (a + Vector3(0, 1.5, 0)).lerp(_base + Vector3(0, 3.6, 0), 0.55)
		snap = t < 0.05
	elif t < T_BEEP - 0.2:
		var k := (t - T_CLIMB) / (T_BEEP - 0.2 - T_CLIMB)
		pos = _base + _side * (5.2 - k * 0.8) + _dir * 4.2 + Vector3(0, 1.7, 0)
		target = _base + _dir * 0.9 + Vector3(0, 1.9, 0)
		snap = _once("cut1", T_CLIMB)
		fov = 60.0
	elif t < T_LIFT:
		# Froschperspektive beim Countdown
		pos = _base - _side * 5.5 + _dir * 5.0
		pos.y = _ground(pos) + 0.7
		target = _base + Vector3(0, 4.6, 0)
		snap = _once("cut2", T_BEEP - 0.2)
		fov = 72.0
	else:
		# Totale: die Kamera bleibt am Boden und schaut der Rakete nach
		pos = _base + _side * 10.0 + _dir * 13.0
		pos.y = _ground(pos) + 1.6
		target = _rocket.position + Vector3(0, 3.5, 0)
		snap = _once("cut3", T_LIFT)
		fov = lerpf(70.0, 50.0, clampf((t - T_LIFT) / 6.0, 0.0, 1.0))
	pos.y = maxf(pos.y, _ground(pos) + 0.5)
	if snap:
		_look = target
	else:
		_look = _look.lerp(target, minf(1.0, dt * 5.0))
	var shake := 0.0
	if t >= T_IGNITE:
		shake = 0.07 * clampf(1.0 - _rise / 60.0, 0.0, 1.0)
	_cam.fov = fov
	_cam.position = pos + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
	_cam.look_at(_look, Vector3.UP)


func _animate_credits() -> void:
	if t < T_CREDITS:
		return
	var s := t - T_CREDITS
	_shade.color.a = clampf(s / 2.5, 0.0, 1.0) * 0.6
	for i in _lines.size():
		_lines[i].modulate.a = clampf((s - 0.8 - i * 0.45) / 1.0, 0.0, 1.0)
	if t >= T_BUTTON:
		_button.disabled = false
		_button.modulate.a = clampf((t - T_BUTTON) / 0.8, 0.0, 1.0)
