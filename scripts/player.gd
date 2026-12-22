class_name Player
extends Node3D
## Spieler: Touch-Steuerung (Joystick links, Umsehen/Tippen/Halten rechts), eigene Voxel-Kollision.

const HALF_W := 0.3
const HEIGHT := 1.8
const EYE := 1.62
const SPEED := 4.8
const GRAVITY := 24.0
const JUMP_V := 8.2
const REACH := 7.0
const JOY_R := 70.0
const HOLD_TIME := 0.25
const DRAG_PX := 14.0
const LOOK_SENS := 0.0045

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

var _sel: MeshInstance3D
var _sel_mat: StandardMaterial3D


func _ready() -> void:
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 75.0
	cam.near = 0.08
	add_child(cam)
	cam.make_current()
	_sel = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.006
	_sel_mat = StandardMaterial3D.new()
	_sel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sel_mat.albedo_color = Color(0, 0, 0, 0.2)
	box.material = _sel_mat
	_sel.mesh = box
	_sel.top_level = true
	_sel.visible = false
	add_child(_sel)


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
		elif b.begins_with("slot"):
			game.select_slot(int(b.substr(4)))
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
	if idx == joy_id:
		joy_vec = ((pos - joy_origin) / JOY_R).limit_length(1.0)
	elif idx == look_id:
		look_pos = pos
		if look_state == 1 and pos.distance_to(look_start) > DRAG_PX:
			look_state = 2
		if look_state == 2:
			yaw -= rel.x * LOOK_SENS
			pitch = clampf(pitch - rel.y * LOOK_SENS, -1.5, 1.5)


func _touch_up(idx: int) -> void:
	if idx == joy_id:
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


func release_touches() -> void:
	joy_id = -1
	joy_vec = Vector2.ZERO
	look_id = -1
	look_state = 0
	jump_id = -1
	_stop_mining()


func _stop_mining() -> void:
	mine_has = false
	mine_prog = 0.0
	_sel.visible = false


func ray_at(screen_pos: Vector2) -> Dictionary:
	return world.raycast(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos), REACH)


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
	_move(dt)
	world.center = Vector2i(floori(position.x) >> 4, floori(position.z) >> 4)


func _mine(dt: float) -> void:
	var hit := ray_at(look_pos)
	if hit.is_empty():
		_stop_mining()
		return
	var p: Vector3i = hit["pos"]
	if not mine_has or p != mine_target:
		mine_target = p
		mine_has = true
		mine_prog = 0.0
	var hard: float = Defs.HARDNESS.get(world.get_blockv(p), 1.0)
	_sel.visible = true
	_sel.global_position = Vector3(p) + Vector3(0.5, 0.5, 0.5)
	_sel_mat.albedo_color = Color(0, 0, 0, 0.15 + 0.45 * mine_prog)
	if hard < 0.0:
		return
	mine_prog += dt / hard
	if mine_prog >= 1.0:
		game.break_block(p)
		mine_has = false
		mine_prog = 0.0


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
