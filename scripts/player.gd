class_name Player
extends Node3D
## Spieler: Touch-Steuerung (Joystick links, Umsehen/Tippen/Halten rechts, Bauen per Wischen aus der Leiste),
## eigene Voxel-Kollision, Abbau mit Strahl, Rissen und Funken.

const HALF_W := 0.3
const HEIGHT := 1.8
const EYE := 1.62
const SPEED := 4.8
const GRAVITY := 17.0
const JUMP_V := 7.4
const REACH := 7.0
const REACH_BUILD := 11.0
const JOY_R := 70.0
const HOLD_TIME := 0.25
const DRAG_PX := 14.0
const LOOK_SENS := 0.0045
const PAINT_DWELL := 0.3
const TICK_TIME := 0.17
const CRACK_STAGES := 5

var game
var world: World
var cam: Camera3D
var active := false
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := -0.25
var on_ground := false

# Touch-Zustand
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var look_id := -1
var look_state := 0  # 0 keiner, 1 unentschieden, 2 umsehen, 3 abbauen
var look_start := Vector2.ZERO
var look_pos := Vector2.ZERO
var look_time := 0.0
var jump_id := -1
var mine_target := Vector3i.ZERO
var mine_has := false
var mine_prog := 0.0

# Bauen per Wischen aus der Leiste
var place_id := -1
var place_slot := 0
var place_item := 0
var place_active := false
var place_start := Vector2.ZERO
var place_pos := Vector2.ZERO
var place_painting := false
var _place_still := 0.0
var _place_rest := Vector2.ZERO
var _paint_last := Vector3i.ZERO
var _paint_dir := 0
var _place_target := {}

var _sel: MeshInstance3D
var _sel_mat: StandardMaterial3D
var _cracks: Array[ImageTexture] = []
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _sparks: CPUParticles3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _nose: MeshInstance3D
var _tick_t := 0.0
var _pulse := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 75.0
	cam.near = 0.08
	add_child(cam)
	cam.make_current()
	_make_cracks()
	_sel = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_sel_mat = StandardMaterial3D.new()
	_sel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sel_mat.albedo_texture = _cracks[0]
	_sel_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sel_mat.uv1_scale = Vector3(3, 2, 1)
	box.material = _sel_mat
	_sel.mesh = box
	_sel.top_level = true
	_sel.visible = false
	add_child(_sel)
	# Abbaustrahl
	_beam = MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1, 1, 1)
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.85)
	bb.material = _beam_mat
	_beam.mesh = bb
	_beam.top_level = true
	_beam.visible = false
	add_child(_beam)
	_sparks = CPUParticles3D.new()
	_sparks.top_level = true
	_sparks.emitting = false
	_sparks.amount = 18
	_sparks.lifetime = 0.4
	_sparks.direction = Vector3.UP
	_sparks.spread = 65.0
	_sparks.gravity = Vector3(0, -12, 0)
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 4.0
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.2
	var pm := BoxMesh.new()
	pm.size = Vector3.ONE * 0.07
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	pm.material = pmat
	_sparks.mesh = pm
	add_child(_sparks)
	# Bauvorschau
	_ghost = MeshInstance3D.new()
	var gb := BoxMesh.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gb.material = _ghost_mat
	_ghost.mesh = gb
	_ghost.top_level = true
	_ghost.visible = false
	add_child(_ghost)
	_nose = MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.4, 0.12, 0.7)
	var nm := StandardMaterial3D.new()
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nm.albedo_color = Color(1.0, 0.92, 0.55)
	nb.material = nm
	_nose.mesh = nb
	_ghost.add_child(_nose)


## Riss-Texturen in fünf Stufen (durchsichtig, kachelbar je Blockfläche).
func _make_cracks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var segs: Array = []
	for arm in 7:
		var p := Vector2(16, 16) + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		var ang := arm * TAU / 7.0 + rng.randf_range(-0.3, 0.3)
		for k in 6:
			var q := p + Vector2.from_angle(ang) * rng.randf_range(2.5, 4.5)
			segs.append([p, q, k])
			p = q
			ang += rng.randf_range(-0.7, 0.7)
	for stage in CRACK_STAGES:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0.04 + 0.05 * stage))
		for sg in segs:
			if sg[2] > stage + 1:
				continue
			var a: Vector2 = sg[0]
			var b: Vector2 = sg[1]
			for i in 12:
				var w := a.lerp(b, i / 11.0)
				var x := clampi(int(w.x), 0, 31)
				var y := clampi(int(w.y), 0, 31)
				img.set_pixel(x, y, Color(0.03, 0.02, 0.05, 0.9))
				if sg[2] < stage and x < 31:
					img.set_pixel(x + 1, y, Color(0.03, 0.02, 0.05, 0.7))
				if y > 0 and img.get_pixel(x, y - 1).a < 0.5:
					img.set_pixel(x, y - 1, Color(1, 1, 1, 0.22))
		_cracks.append(ImageTexture.create_from_image(img))


func _input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_touch_down(e.index, e.position)
		else:
			_touch_up(e.index)
	elif e is InputEventScreenDrag:
		_touch_drag(e.index, e.position, e.relative)
	elif e is InputEventKey and e.pressed and not e.echo and not game.hud.modal_open():
		if e.keycode >= KEY_1 and e.keycode <= KEY_7:
			game.select_slot(e.keycode - KEY_1)
		elif e.keycode == KEY_R:
			game.rotate_build()
		elif e.keycode == KEY_E:
			game.hud.open_menu()


func _touch_down(idx: int, pos: Vector2) -> void:
	if game.hud.modal_open():
		return
	var b: String = game.hud.hit_button(pos)
	if b != "":
		if b == "jump":
			jump_id = idx
		elif b == "rot":
			game.rotate_build()
		elif b == "menu":
			release_touches()
			game.hud.open_menu()
		elif b.begins_with("slot") and place_id < 0:
			place_id = idx
			place_slot = int(b.substr(4))
			place_item = game.hotbar[place_slot]
			place_active = false
			place_painting = false
			place_start = pos
			place_pos = pos
			_place_target = {}
		return
	var s := get_viewport().get_visible_rect().size
	if pos.x < s.x * 0.38 and pos.y > s.y * 0.3 and joy_id < 0:
		joy_id = idx
		joy_origin = pos
		joy_vec = Vector2.ZERO
	elif look_id < 0:
		look_id = idx
		look_state = 1
		look_start = pos
		look_pos = pos
		look_time = 0.0


func _touch_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if idx == place_id:
		place_pos = pos
		if not place_active and pos.distance_to(place_start) > DRAG_PX and place_item != 0 and game.count(place_item) > 0:
			place_active = true
			_place_rest = pos
			_place_still = 0.0
	elif idx == joy_id:
		joy_vec = ((pos - joy_origin) / JOY_R).limit_length(1.0)
	elif idx == look_id:
		look_pos = pos
		if look_state == 1 and pos.distance_to(look_start) > DRAG_PX:
			look_state = 2
		if look_state == 2:
			yaw -= rel.x * LOOK_SENS
			pitch = clampf(pitch - rel.y * LOOK_SENS, -1.5, 1.5)


func _touch_up(idx: int) -> void:
	if idx == place_id:
		if not place_active:
			game.select_slot(place_slot)
		elif not place_painting and game.hud.hit_button(place_pos) == "":
			_update_place_target()
			if not _place_target.is_empty() and _place_target["ok"]:
				game.place_item(place_item, _place_target["cell"], build_dir())
			elif not _place_target.is_empty():
				game.hud.toast("Hier ist kein Platz dafür.", 1.6)
		_end_place()
	elif idx == joy_id:
		joy_id = -1
		joy_vec = Vector2.ZERO
	elif idx == look_id:
		if look_state == 1 and not game.hud.modal_open():
			var hit := ray_at(look_pos)
			if not hit.is_empty():
				game.use_at(hit)
		look_id = -1
		look_state = 0
		_stop_mining()
	elif idx == jump_id:
		jump_id = -1


func _end_place() -> void:
	place_id = -1
	place_active = false
	place_painting = false
	_place_target = {}
	_ghost.visible = false


func release_touches() -> void:
	joy_id = -1
	joy_vec = Vector2.ZERO
	look_id = -1
	look_state = 0
	jump_id = -1
	_end_place()
	_stop_mining()


func _stop_mining() -> void:
	mine_has = false
	mine_prog = 0.0
	_sel.visible = false
	_beam.visible = false
	_sparks.emitting = false
	game.loop_sound("laser", false)


func ghost_visible() -> bool:
	return _ghost.visible


func beam_visible() -> bool:
	return _beam.visible


func cracks_visible() -> bool:
	return _sel.visible


func ray_at(screen_pos: Vector2, reach: float = REACH, skip_belts: bool = false) -> Dictionary:
	return world.raycast(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos), reach, skip_belts)


## Baurichtung: Blickrichtung des Spielers plus Drehversatz.
func build_dir() -> int:
	var f := -cam.global_basis.z
	var d: int
	if absf(f.x) > absf(f.z):
		d = 1 if f.x > 0 else 3
	else:
		d = 2 if f.z > 0 else 0
	return (d + game.rot) & 3


func intersects_block(b: Vector3i) -> bool:
	return position.x + HALF_W > b.x and position.x - HALF_W < b.x + 1 \
		and position.z + HALF_W > b.z and position.z - HALF_W < b.z + 1 \
		and position.y + HEIGHT > b.y and position.y < b.y + 1


func _process(delta: float) -> void:
	rotation.y = yaw
	cam.rotation.x = pitch
	if not active:
		return
	var dt := minf(delta, 0.05)
	if game.hud.modal_open():
		release_touches()
	# Halten -> Abbauen
	if look_state == 1:
		look_time += dt
		if look_time >= HOLD_TIME:
			look_state = 3
	if look_state == 3:
		_mine(dt)
	if place_id >= 0 and place_active:
		_place(dt)
	_move(dt)
	world.center = Vector2i(floori(position.x) >> 4, floori(position.z) >> 4)


# ---------- Bauen per Wischen ----------

func _update_place_target() -> void:
	_place_target = game.place_target(place_item, ray_at(place_pos, REACH_BUILD, true))


func _place(dt: float) -> void:
	if game.hud.hit_button(place_pos) != "":
		_place_target = {}
		_ghost.visible = false
		return
	_update_place_target()
	if _place_target.is_empty():
		_ghost.visible = false
		return
	var cell: Vector3i = _place_target["cell"]
	var ok: bool = _place_target["ok"]
	# Förderbänder: kurz stillhalten, dann weiterwischen legt eine ganze Strecke
	if place_item == Defs.BELT:
		if place_pos.distance_to(_place_rest) > 9.0:
			_place_rest = place_pos
			_place_still = 0.0
		else:
			_place_still += dt
		if not place_painting and _place_still >= PAINT_DWELL and ok:
			place_painting = true
			_paint_dir = build_dir()
			if game.place_item(Defs.BELT, cell, _paint_dir):
				_paint_last = cell
				Input.vibrate_handheld(12)
			return
		if place_painting and ok and cell != _paint_last:
			var d := cell - _paint_last
			if absi(d.x) + absi(d.z) == 1 and absi(d.y) <= 1:
				_paint_dir = Defs.DIRV.find(Vector3i(d.x, 0, d.z))
				var prev: Machine = game.factory.machines.get(_paint_last)
				if prev != null and prev.type == Defs.BELT and prev.dir != _paint_dir:
					prev.dir = _paint_dir
					game.factory.refresh_belts(prev.pos)
			if game.place_item(Defs.BELT, cell, _paint_dir):
				_paint_last = cell
			return
		if place_painting:
			_ghost.visible = false
			return
	_show_ghost(cell, ok)


func _show_ghost(cell: Vector3i, ok: bool) -> void:
	var size := Vector3.ONE
	var center := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	if Defs.big[place_item] == 1:
		size = Vector3(3, 3, 3)
		center = Vector3(cell) + Vector3(0.5, 1.5, 0.5)
	elif place_item == Defs.BELT:
		size = Vector3(1, 0.25, 1)
		center = Vector3(cell) + Vector3(0.5, 0.125, 0.5)
	elif place_item == Defs.ROCKET:
		size = Vector3(2.2, 8, 2.2)
		center = Vector3(cell) + Vector3(0.5, 4.0, 0.5)
	(_ghost.mesh as BoxMesh).size = size * 1.01
	_ghost_mat.albedo_color = Color(0.35, 1.0, 0.55, 0.28) if ok else Color(1.0, 0.3, 0.25, 0.3)
	_ghost.global_position = center
	_ghost.visible = true
	_nose.visible = place_item >= 20 and place_item != Defs.ROCKET and place_item != Defs.CHEST
	if _nose.visible:
		var d: Vector3 = Vector3(Defs.DIRV[build_dir()])
		_nose.position = d * (size.x * 0.5 + 0.2) + Vector3(0, -size.y * 0.5 + 0.2, 0)
		_nose.rotation.y = atan2(d.x, d.z)


# ---------- Abbauen ----------

func _mine(dt: float) -> void:
	var hit := ray_at(look_pos)
	if hit.is_empty():
		_stop_mining()
		return
	var p: Vector3i = hit["pos"]
	var root: Array = game.block_root(p)
	var anchor: Vector3i = root[0]
	var id: int = root[1]
	if not mine_has or anchor != mine_target:
		mine_target = anchor
		mine_has = true
		mine_prog = 0.0
		_tick_t = 0.0
	var hard: float = game.hardness_at(p)
	var big: bool = Defs.big[id] == 1
	var center := Vector3(anchor) + (Vector3(0.5, 1.5, 0.5) if big else Vector3(0.5, 0.5, 0.5))
	if id == Defs.BELT:
		center.y = anchor.y + 0.13
	if hard < 0.0:
		# unzerstörbar (Erzquelle, Zentrale, Urgestein): kein Strahl, nur dumpfer Schlag
		_sel.visible = false
		_beam.visible = false
		_sparks.emitting = false
		game.loop_sound("laser", false)
		_tick_t -= dt
		if _tick_t <= 0.0:
			_tick_t = 0.5
			game.play("tick3", 0.55)
			if Defs.MINEABLE.has(id):
				game.hud.toast("Erzquellen lassen sich nicht abbauen – setze einen Bohrer darauf.", 2.5)
		return
	mine_prog += dt / hard
	# Risse wachsen in Stufen, jeder Schlag lässt sie kurz aufzucken
	_pulse = maxf(0.0, _pulse - dt * 7.0)
	_tick_t -= dt
	if _tick_t <= 0.0:
		_tick_t = TICK_TIME
		_pulse = 1.0
		game.play("tick%d" % game.material_of(id), 0.85 + 0.5 * mine_prog + randf_range(-0.04, 0.04))
	var ext := Vector3(3, 3, 3) if big else (Vector3(1, 0.26, 1) if id == Defs.BELT else Vector3.ONE)
	_sel.visible = true
	_sel.global_position = center
	_sel.scale = ext * (1.012 + 0.035 * _pulse)
	_sel_mat.albedo_texture = _cracks[clampi(int(mine_prog * CRACK_STAGES), 0, CRACK_STAGES - 1)]
	_sel_mat.uv1_scale = Vector3(9, 6, 1) if big else Vector3(3, 2, 1)
	# Strahl von unten rechts zum Auftreffpunkt
	var o := cam.project_ray_origin(look_pos)
	var dirv := cam.project_ray_normal(look_pos)
	var n := Vector3(hit["normal"])
	var target := Vector3(p) + Vector3(0.5, 0.5, 0.5) + n * 0.5
	if n != Vector3.ZERO and absf(dirv.dot(n)) > 0.001:
		target = o + dirv * ((target - o).dot(n) / dirv.dot(n))
	var from := cam.global_transform * Vector3(0.32, -0.28, -0.55)
	var w := 0.022 + 0.016 * _pulse + 0.008 * sin(Time.get_ticks_msec() * 0.05)
	_beam.visible = true
	_beam.global_transform = Transform3D(Basis.looking_at(target - from, Vector3.UP), (from + target) * 0.5)
	_beam.scale = Vector3(w, w, from.distance_to(target))
	_beam_mat.albedo_color = Color(1.0, 0.62 + 0.3 * _pulse, 0.18 + 0.4 * _pulse, 0.85)
	_sparks.global_position = target + n * 0.05
	_sparks.direction = n if n != Vector3.ZERO else Vector3.UP
	_sparks.color = (Defs.COLORS.get(id, Color.GRAY) as Color).lightened(0.35)
	_sparks.emitting = true
	game.loop_sound("laser", true)
	if mine_prog >= 1.0:
		game.break_block(p)
		mine_has = false
		mine_prog = 0.0
		_sel.visible = false


func _move(dt: float) -> void:
	if not world.is_loaded(floori(position.x), floori(position.z)):
		return
	var inp := joy_vec
	if Input.is_key_pressed(KEY_W):
		inp.y -= 1.0
	if Input.is_key_pressed(KEY_S):
		inp.y += 1.0
	if Input.is_key_pressed(KEY_A):
		inp.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		inp.x += 1.0
	inp = inp.limit_length(1.0)
	var wish := (Vector3(inp.x, 0, inp.y) * SPEED).rotated(Vector3.UP, yaw)
	var acc := 14.0 if on_ground else 5.0
	vel.x = move_toward(vel.x, wish.x, acc * SPEED * dt)
	vel.z = move_toward(vel.z, wish.z, acc * SPEED * dt)
	vel.y = maxf(vel.y - GRAVITY * dt, -40.0)
	var want_jump := jump_id >= 0 or Input.is_key_pressed(KEY_SPACE)
	if want_jump and on_ground:
		vel.y = JUMP_V
		on_ground = false

	var blocked := false
	# X
	var nx := position.x + vel.x * dt
	if _collides(Vector3(nx, position.y, position.z)):
		if vel.x > 0:
			nx = floorf(nx + HALF_W) - HALF_W - 0.001
		else:
			nx = floorf(nx - HALF_W) + 1.0 + HALF_W + 0.001
		if _collides(Vector3(nx, position.y, position.z)):
			nx = position.x
		vel.x = 0.0
		blocked = true
	position.x = nx
	# Z
	var nz := position.z + vel.z * dt
	if _collides(Vector3(position.x, position.y, nz)):
		if vel.z > 0:
			nz = floorf(nz + HALF_W) - HALF_W - 0.001
		else:
			nz = floorf(nz - HALF_W) + 1.0 + HALF_W + 0.001
		if _collides(Vector3(position.x, position.y, nz)):
			nz = position.z
		vel.z = 0.0
		blocked = true
	position.z = nz
	# Y
	var ny := position.y + vel.y * dt
	var was_ground := on_ground
	on_ground = false
	if _collides(Vector3(position.x, ny, position.z)):
		if vel.y <= 0:
			ny = floorf(ny) + 1.0
			on_ground = true
		else:
			ny = floorf(ny + HEIGHT) - HEIGHT - 0.001
		if _collides(Vector3(position.x, ny, position.z)):
			ny = position.y
		vel.y = 0.0
	position.y = ny
	# Auto-Sprung an einer Stufe
	if blocked and was_ground and on_ground and wish.length() > 0.5:
		vel.y = JUMP_V
		on_ground = false
	if position.y < -20.0:
		position.y = world.top_y(floori(position.x), floori(position.z)) + 2.0
		vel = Vector3.ZERO


func _collides(p: Vector3) -> bool:
	var sol: PackedByteArray = Defs.solid
	for y in range(floori(p.y), floori(p.y + HEIGHT - 0.01) + 1):
		for z in range(floori(p.z - HALF_W), floori(p.z + HALF_W) + 1):
			for x in range(floori(p.x - HALF_W), floori(p.x + HALF_W) + 1):
				if sol[world.get_block(x, y, z)] == 1:
					return true
	return false
