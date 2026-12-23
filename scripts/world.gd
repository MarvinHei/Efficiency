class_name World
extends Node3D
## Verwaltet Chunks: Laden/Erzeugen/Vernetzen in Worker-Threads, Blockzugriff, Raycast, Änderungen.

signal block_changed(pos: Vector3i)

class Chunk:
	var blocks: PackedByteArray
	var meta := {}  # Index -> Richtung (nur Fabrikblöcke)
	var mi: MeshInstance3D
	var dirty := true
	var meshing := false

const MAX_GEN_JOBS := 4
const MAX_MESH_JOBS := 3

var gen: WorldGen
var chunks := {}  # Vector2i -> Chunk
var edits := {}  # Vector2i -> {Index: id | dir << 8}
var radius := 6
var center := Vector2i.ZERO
var meshed_count := 0
var mat_opaque: StandardMaterial3D
var mat_cutout: StandardMaterial3D
var _gen_pending := {}
var _mesh_jobs := 0
var _order: Array[Vector2i] = []
var _unload_t := 0.0


func setup(seed: int, r: int) -> void:
	gen = WorldGen.new(seed)
	radius = r
	var rr := r + 1
	for z in range(-rr, rr + 1):
		for x in range(-rr, rr + 1):
			_order.append(Vector2i(x, z))
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	mat_opaque = _mk_mat(false)
	mat_cutout = _mk_mat(true)


func _mk_mat(cutout: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = Atlas.texture
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	if cutout:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	return m


func initial_target() -> int:
	return (2 * mini(radius, 3) + 1) * (2 * mini(radius, 3) + 1)


func initial_done() -> bool:
	var r := mini(radius, 3)
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			var c: Chunk = chunks.get(center + Vector2i(x, z))
			if c == null or c.mi == null:
				return false
	return true


func _process(delta: float) -> void:
	if gen == null:
		return
	var budget_gen := MAX_GEN_JOBS - _gen_pending.size()
	var budget_mesh := MAX_MESH_JOBS - _mesh_jobs
	for o in _order:
		if budget_gen <= 0 and budget_mesh <= 0:
			break
		var k := center + o
		var c: Chunk = chunks.get(k)
		if c == null:
			if budget_gen > 0 and not _gen_pending.has(k):
				_gen_pending[k] = true
				budget_gen -= 1
				WorkerThreadPool.add_task(_gen_task.bind(k))
			continue
		if budget_mesh > 0 and c.dirty and not c.meshing and maxi(absi(o.x), absi(o.y)) <= radius:
			var nb := _neighbors(k)
			if nb.is_empty():
				continue
			c.dirty = false
			c.meshing = true
			_mesh_jobs += 1
			budget_mesh -= 1
			WorkerThreadPool.add_task(_mesh_task.bind(k, nb, c.meta.duplicate()))
	_unload_t += delta
	if _unload_t > 1.0:
		_unload_t = 0.0
		for k: Vector2i in chunks.keys():
			var d: Vector2i = k - center
			if maxi(absi(d.x), absi(d.y)) > radius + 3:
				var c: Chunk = chunks[k]
				if c.meshing:
					continue
				if c.mi != null:
					c.mi.queue_free()
					meshed_count -= 1
				chunks.erase(k)


func _neighbors(k: Vector2i) -> Array:
	var nb := []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var c: Chunk = chunks.get(k + Vector2i(dx, dz))
			if c == null:
				return []
			nb.append(c.blocks)
	return nb


func _gen_task(k: Vector2i) -> void:
	var b := gen.generate(k.x, k.y)
	_gen_done.call_deferred(k, b)


func _gen_done(k: Vector2i, b: PackedByteArray) -> void:
	_gen_pending.erase(k)
	var c := Chunk.new()
	c.blocks = b
	var e: Dictionary = edits.get(k, {})
	for idx: int in e:
		var v: int = e[idx]
		b[idx] = v & 255
		if (v & 255) >= 20:
			c.meta[idx] = v >> 8
	chunks[k] = c


func _mesh_task(k: Vector2i, nb: Array, meta: Dictionary) -> void:
	var res := Mesher.build(nb, meta, k.x * 16, k.y * 16)
	_mesh_done.call_deferred(k, res)


func _mesh_done(k: Vector2i, res: Array) -> void:
	_mesh_jobs -= 1
	var c: Chunk = chunks.get(k)
	if c == null:
		return
	c.meshing = false
	var mesh := ArrayMesh.new()
	for i in 2:
		if res[i] != null:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, res[i])
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat_opaque if i == 0 else mat_cutout)
	if c.mi == null:
		c.mi = MeshInstance3D.new()
		c.mi.position = Vector3(k.x * 16, 0, k.y * 16)
		add_child(c.mi)
		meshed_count += 1
	c.mi.mesh = mesh


func is_loaded(x: int, z: int) -> bool:
	return chunks.has(Vector2i(x >> 4, z >> 4))


func get_block(x: int, y: int, z: int) -> int:
	if y < 0:
		return Defs.BEDROCK
	if y >= Defs.CH:
		return 0
	var c: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if c == null:
		return 0
	return c.blocks[(y << 8) | ((z & 15) << 4) | (x & 15)]


func get_blockv(p: Vector3i) -> int:
	return get_block(p.x, p.y, p.z)


## Zusatzdaten eines Fabrikblocks (Richtung, bei Bändern auch Form und Modus).
func get_meta_bits(p: Vector3i) -> int:
	var c: Chunk = chunks.get(Vector2i(p.x >> 4, p.z >> 4))
	if c == null:
		return 0
	return c.meta.get((p.y << 8) | ((p.z & 15) << 4) | (p.x & 15), 0)


func top_y(x: int, z: int) -> int:
	for y in range(Defs.CH - 1, -1, -1):
		if Defs.solid[get_block(x, y, z)] == 1:
			return y
	return 0


func set_block(p: Vector3i, id: int, dir: int = 0) -> bool:
	if p.y < 0 or p.y >= Defs.CH:
		return false
	var k := Vector2i(p.x >> 4, p.z >> 4)
	var c: Chunk = chunks.get(k)
	if c == null:
		return false
	var lx := p.x & 15
	var lz := p.z & 15
	var idx := (p.y << 8) | (lz << 4) | lx
	c.blocks[idx] = id
	if id >= 20:
		c.meta[idx] = dir
	else:
		c.meta.erase(idx)
	if not edits.has(k):
		edits[k] = {}
	edits[k][idx] = id | (dir << 8)
	c.dirty = true
	var ox := -1 if lx == 0 else (1 if lx == 15 else 0)
	var oz := -1 if lz == 0 else (1 if lz == 15 else 0)
	for d: Vector2i in [Vector2i(ox, 0), Vector2i(0, oz), Vector2i(ox, oz)]:
		if d != Vector2i.ZERO:
			var n: Chunk = chunks.get(k + d)
			if n != null:
				n.dirty = true
	block_changed.emit(p)
	return true


## Voxel-Raycast (DDA). Ergebnis: {} oder {"pos": Vector3i, "normal": Vector3i}
func raycast(origin: Vector3, dir: Vector3, max_dist: float, skip_belts: bool = false) -> Dictionary:
	var p := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := Vector3i(1 if dir.x > 0 else -1, 1 if dir.y > 0 else -1, 1 if dir.z > 0 else -1)
	var t_max := Vector3.ZERO
	var t_delta := Vector3.ZERO
	for a in 3:
		if absf(dir[a]) < 1e-6:
			t_max[a] = 1e30
			t_delta[a] = 1e30
		else:
			var edge := float(p[a] + (1 if dir[a] > 0 else 0))
			t_max[a] = (edge - origin[a]) / dir[a]
			t_delta[a] = absf(1.0 / dir[a])
	var normal := Vector3i.ZERO
	var t := 0.0
	while t <= max_dist:
		var id := get_block(p.x, p.y, p.z)
		if id != 0 and not (skip_belts and id == Defs.BELT):
			return {"pos": p, "normal": normal}
		var a := 0
		if t_max.y < t_max.x and t_max.y <= t_max.z:
			a = 1
		elif t_max.z < t_max.x and t_max.z < t_max.y:
			a = 2
		t = t_max[a]
		t_max[a] += t_delta[a]
		p[a] += step[a]
		normal = Vector3i.ZERO
		normal[a] = -step[a]
	return {}


func edits_to_json() -> Dictionary:
	var out := {}
	for k: Vector2i in edits:
		var d := {}
		for idx: int in edits[k]:
			d[str(idx)] = edits[k][idx]
		out["%d,%d" % [k.x, k.y]] = d
	return out


func edits_from_json(data: Dictionary) -> void:
	edits.clear()
	for ks: String in data:
		var parts := ks.split(",")
		var d := {}
		for idx: String in data[ks]:
			d[int(idx)] = int(data[ks][idx])
		edits[Vector2i(int(parts[0]), int(parts[1]))] = d
