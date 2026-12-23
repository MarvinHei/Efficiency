class_name Mesher
## Baut aus Chunk-Daten ein Mesh (nur sichtbare Flächen, mit Ambient Occlusion in den Vertexfarben).
## Läuft in Worker-Threads.

const FACE_N: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
const FACE_V := [
	[Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1), Vector3(0, 0, 0)],
	[Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1), Vector3(0, 0, 1)],
	[Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)],
]
const FACE_SHADE := [0.84, 0.84, 1.0, 0.55, 0.7, 0.7]
const FACE_DIR := [1, 3, -1, -1, 2, 0]
const UVB := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
const BELT_H := 0.25

static var ao_off: Array = _mk_ao()


static func _mk_ao() -> Array:
	var res := []
	for f in 6:
		var n: Vector3i = FACE_N[f]
		var fl := []
		for v in 4:
			var c: Vector3 = FACE_V[f][v]
			var o: Array[Vector3i] = []
			for a in 3:
				if n[a] == 0:
					var t := Vector3i.ZERO
					t[a] = 1 if c[a] > 0.5 else -1
					o.append(t)
			fl.append([n + o[0], n + o[1], n + o[0] + o[1]])
		res.append(fl)
	return res


static func _s(nb: Array, x: int, y: int, z: int) -> int:
	if y < 0:
		return 13
	if y >= 64:
		return 0
	var a: PackedByteArray = nb[((z + 16) >> 4) * 3 + ((x + 16) >> 4)]
	return a[(y << 8) | ((z & 15) << 4) | (x & 15)]


static func _cell_col(id: int, wx: int, y: int, wz: int) -> Color:
	var c: Color = Defs.blend_col[id]
	var t := 0.9 + 0.02 * (((wx * 73) ^ (y * 151) ^ (wz * 283)) & 7) + 0.05 * sin(wx * 0.11 + wz * 0.07)
	return Color(c.r * t, c.g * t, c.b * t)


## nb: 9 Block-Arrays (Index (dz+1)*3 + (dx+1)), meta: Index -> Richtung für Fabrikblöcke,
## ox/oz: Weltkoordinaten der Chunk-Ecke (für nahtlose Farbvariation über Chunk-Grenzen).
## Ergebnis: [Arrays für deckende Flächen | null, Arrays für Flächen mit Ausschnitt | null]
static func build(nb: Array, meta: Dictionary, ox: int, oz: int) -> Array:
	var opq: PackedByteArray = Defs.opaque
	var tnt: PackedByteArray = Defs.tinted
	var bl: PackedByteArray = Defs.blend
	var tiles: Array = Defs.tiles
	var c: PackedByteArray = nb[4]
	# Tiefste nicht deckende Zelle je Spalte (18x18 inkl. Rand) – darunter ist alles verdeckt.
	var la := PackedInt32Array()
	la.resize(324)
	for pz in 18:
		for px in 18:
			var x := px - 1
			var z := pz - 1
			var a: PackedByteArray = nb[((z + 16) >> 4) * 3 + ((x + 16) >> 4)]
			var b := ((z & 15) << 4) | (x & 15)
			var y := 0
			while y < 64 and opq[a[(y << 8) | b]] == 1:
				y += 1
			la[pz * 18 + px] = y

	var vo := PackedVector3Array()
	var co := PackedColorArray()
	var uo := PackedVector2Array()
	var io := PackedInt32Array()
	var vc := PackedVector3Array()
	var cc := PackedColorArray()
	var uc := PackedVector2Array()
	var ic := PackedInt32Array()
	var aos := PackedInt32Array([0, 0, 0, 0])

	for z in 16:
		for x in 16:
			var li := (z + 1) * 18 + x + 1
			var y0: int = mini(la[li] - 1, mini(mini(la[li - 1], la[li + 1]), mini(la[li - 18], la[li + 18])))
			if y0 < 0:
				y0 = 0
			var b := (z << 4) | x
			var top := 63
			while top >= 0 and c[(top << 8) | b] == 0:
				top -= 1
			var wx := ox + x
			var wz := oz + z
			for y in range(y0, top + 1):
				var i := (y << 8) | b
				var id := c[i]
				if id == 0:
					continue
				if id == Defs.PART:
					continue
				var dir := 0
				var mbits := 0
				if id >= 20:
					mbits = meta.get(i, 0)
					dir = mbits & 3
				if id == Defs.BELT:
					_belt(vo, co, uo, io, x, y, z, dir, (mbits >> 2) & 3, (mbits >> 4) & 3)
					continue
				if Defs.big[id] == 1:
					_building(vo, co, uo, io, x, y, z, id, dir)
					continue
				var cut := id == Defs.GLASS
				var tv := vc if cut else vo
				var tc := cc if cut else co
				var tu := uc if cut else uo
				var ti := ic if cut else io
				var tl: Array = tiles[id]
				var p := Vector3(x, y, z)
				var is_tint := tnt[id] == 1
				var hv := ((wx * 73856093) ^ (y * 19349663) ^ (wz * 83492791)) & 0x7fffffff
				hv = ((hv ^ (hv >> 13)) * 1274126177) & 0x7fffffff
				var own := Color.WHITE
				if is_tint:
					own = _cell_col(id, wx, y, wz)
				for f in 6:
					var n: Vector3i = FACE_N[f]
					var ny := y + n.y
					if ny < 0:
						continue
					var nid := _s(nb, x + n.x, ny, z + n.z)
					if opq[nid] == 1 or (cut and nid == id):
						continue
					var tile: int
					if f == 2:
						tile = tl[0]
					elif f == 3:
						tile = tl[2]
					elif id >= 21 and FACE_DIR[f] == dir:
						tile = tl[3]
					else:
						tile = tl[1]
					var rot := dir if (f == 2 and id >= 20) else 0
					if id < 20:
						tile = Defs.VAR_BASE + tile * 4 + ((hv >> (f * 2)) & 3)
						if is_tint and f == 2:
							rot = (hv >> 14) & 3
					var u0 := float(tile & 15)
					var v0 := float(tile >> 4)
					var sh: float = FACE_SHADE[f]
					var base := tv.size()
					var fv: Array = FACE_V[f]
					var fo: Array = ao_off[f]
					for v in 4:
						var o: Array = fo[v]
						var o1: Vector3i = o[0]
						var o2: Vector3i = o[1]
						var o3: Vector3i = o[2]
						var s1 := opq[_s(nb, x + o1.x, y + o1.y, z + o1.z)]
						var s2 := opq[_s(nb, x + o2.x, y + o2.y, z + o2.z)]
						var s3 := 1
						if s1 == 0 or s2 == 0:
							s3 = opq[_s(nb, x + o3.x, y + o3.y, z + o3.z)]
						var ao := 3 - s1 - s2 - s3
						if s1 == 1 and s2 == 1:
							ao = 0
						aos[v] = ao
						var br := sh * (0.52 + 0.16 * ao)
						var q: Vector3 = fv[v]
						tv.append(p + q)
						if is_tint:
							# Mischfarbe aller Blöcke, die sich diesen Eckpunkt in der Flächenebene teilen
							var cs := own
							var cn := 1.0
							if s1 == 0:
								var i1 := _s(nb, x + o1.x - n.x, y + o1.y - n.y, z + o1.z - n.z)
								if bl[i1] == 1:
									cs += _cell_col(i1, wx + o1.x - n.x, y + o1.y - n.y, wz + o1.z - n.z)
									cn += 1.0
							if s2 == 0:
								var i2 := _s(nb, x + o2.x - n.x, y + o2.y - n.y, z + o2.z - n.z)
								if bl[i2] == 1:
									cs += _cell_col(i2, wx + o2.x - n.x, y + o2.y - n.y, wz + o2.z - n.z)
									cn += 1.0
							if s3 == 0:
								var i3 := _s(nb, x + o3.x - n.x, y + o3.y - n.y, z + o3.z - n.z)
								if bl[i3] == 1:
									cs += _cell_col(i3, wx + o3.x - n.x, y + o3.y - n.y, wz + o3.z - n.z)
									cn += 1.0
							var k := br / cn
							tc.append(Color(cs.r * k, cs.g * k, cs.b * k))
						else:
							tc.append(Color(br, br, br))
						var uvb: Vector2 = UVB[(v - rot) & 3]
						tu.append(Vector2((u0 + 0.02 + uvb.x * 0.96) * 0.0625, (v0 + 0.02 + uvb.y * 0.96) * 0.0625))
					if aos[0] + aos[2] >= aos[1] + aos[3]:
						ti.append(base)
						ti.append(base + 1)
						ti.append(base + 2)
						ti.append(base)
						ti.append(base + 2)
						ti.append(base + 3)
					else:
						ti.append(base + 1)
						ti.append(base + 2)
						ti.append(base + 3)
						ti.append(base + 1)
						ti.append(base + 3)
						ti.append(base)
				# Erzbrocken, die aus freiliegenden Vorkommen herausragen
				if id >= Defs.IRON_ORE and id <= Defs.COAL_ORE and y < 63 and c[((y + 1) << 8) | b] == 0:
					var oc: Color = Defs.COLORS[id].lightened(0.12)
					for k in 3:
						var hk := ((hv ^ (k * 40503)) * 1274126177) & 0x7fffffff
						var hw := 0.08 + 0.025 * ((hk >> 6) & 3)
						var hh := 0.1 + 0.07 * ((hk >> 8) & 3)
						var cx := 0.2 + 0.6 * ((hk >> 10) & 15) / 15.0
						var cz := 0.2 + 0.6 * ((hk >> 14) & 15) / 15.0
						_cuboid(vo, co, uo, io, p + Vector3(cx - hw, 1.0, cz - hw), Vector3(hw * 2.0, hh, hw * 2.0), oc)
				# Kleinteile auf dem Boden: Steinchen, Eissplitter, leuchtende Moostriebe
				elif is_tint and id != Defs.BEDROCK and y < 63 and c[((y + 1) << 8) | b] == 0:
					var chance := 3 if id == Defs.MOSS else 9
					if (hv >> 18) % chance == 0:
						var dc := Color(own.r * 0.72, own.g * 0.72, own.b * 0.72)
						if id == Defs.MOSS:
							dc = Color(0.45, 1.0, 0.8)
						elif id == Defs.ICE:
							dc = Color(0.88, 0.97, 1.0)
						for k in 1 + ((hv >> 22) & 1):
							var hk := ((hv ^ (k * 40503 + 77)) * 1274126177) & 0x7fffffff
							var hw := 0.05 + 0.03 * ((hk >> 6) & 3)
							var hh := 0.06 + 0.04 * ((hk >> 8) & 3)
							if id == Defs.MOSS or id == Defs.ICE:
								hw = 0.04
								hh = 0.14 + 0.09 * ((hk >> 8) & 3)
							var cx := 0.15 + 0.7 * ((hk >> 10) & 15) / 15.0
							var cz := 0.15 + 0.7 * ((hk >> 14) & 15) / 15.0
							_cuboid(vo, co, uo, io, p + Vector3(cx - hw, 1.0, cz - hw), Vector3(hw * 2.0, hh, hw * 2.0), dc)
	return [_pack(vo, co, uo, io), _pack(vc, cc, uc, ic)]


## Kleiner einfarbiger Quader (Deckel und vier Seiten).
static func _cuboid(tv: PackedVector3Array, tc: PackedColorArray, tu: PackedVector2Array, ti: PackedInt32Array,
		origin: Vector3, size: Vector3, col: Color) -> void:
	var uv := Vector2((Defs.T_WHITE & 15) + 0.5, (Defs.T_WHITE >> 4) + 0.5) * 0.0625
	for f in [2, 0, 1, 4, 5]:
		var fv: Array = FACE_V[f]
		var sh: float = FACE_SHADE[f]
		var base := tv.size()
		for v in 4:
			var q: Vector3 = fv[v]
			tv.append(origin + q * size)
			tc.append(Color(col.r * sh, col.g * sh, col.b * sh))
			tu.append(uv)
		ti.append(base)
		ti.append(base + 1)
		ti.append(base + 2)
		ti.append(base)
		ti.append(base + 2)
		ti.append(base + 3)


## Eine Blockfläche mit Kachel (für Gebäude, ohne Ambient Occlusion).
static func _quad(tv: PackedVector3Array, tc: PackedColorArray, tu: PackedVector2Array, ti: PackedInt32Array,
		p: Vector3, f: int, tile: int, rot: int, br: float) -> void:
	var fv: Array = FACE_V[f]
	var u0 := float(tile & 15)
	var v0 := float(tile >> 4)
	var base := tv.size()
	for v in 4:
		var q: Vector3 = fv[v]
		var uvb: Vector2 = UVB[(v - rot) & 3]
		tv.append(p + q)
		tc.append(Color(br, br, br))
		tu.append(Vector2((u0 + 0.02 + uvb.x * 0.96) * 0.0625, (v0 + 0.02 + uvb.y * 0.96) * 0.0625))
	ti.append(base)
	ti.append(base + 1)
	ti.append(base + 2)
	ti.append(base)
	ti.append(base + 2)
	ti.append(base + 3)


## 3x3x3-Gebäude: zwei getäfelte Geschosse, darauf je nach Typ ein eigener Aufbau.
static func _building(tv: PackedVector3Array, tc: PackedColorArray, tu: PackedVector2Array, ti: PackedInt32Array,
		x: int, y: int, z: int, id: int, dir: int) -> void:
	var k := id - Defs.MINER
	var plain := Defs.T_PLAIN + k
	var mt := Defs.T_MACHINE + k * 3
	for dy in 2:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var p := Vector3(x + dx, y + dy, z + dz)
				for f in [0, 1, 4, 5]:
					var n: Vector3i = FACE_N[f]
					if (n.x != 0 and dx != n.x) or (n.z != 0 and dz != n.z):
						continue
					var mid := (dz == 0) if n.x != 0 else (dx == 0)
					var tile := plain
					if mid and dy == 0 and FACE_DIR[f] == dir:
						tile = mt + 1
					elif mid and dy == 1:
						tile = mt
					_quad(tv, tc, tu, ti, p, f, tile, 0, FACE_SHADE[f] * (0.9 if dy == 0 else 1.0))
				if dy == 1:
					var center := dx == 0 and dz == 0
					_quad(tv, tc, tu, ti, p, 2, mt + 2 if center else plain, dir if center else 0, 0.86)
	var o := Vector3(x - 1, y + 2, z - 1)
	var c: Color = Defs.COLORS[id]
	var dark := Color(0.2, 0.21, 0.26)
	match id:
		Defs.MINER:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.3, 0, 0.3), Vector3(2.4, 0.22, 2.4), dark)
			for cx in [0.35, 2.35]:
				for cz in [0.35, 2.35]:
					_cuboid(tv, tc, tu, ti, o + Vector3(cx, 0.22, cz), Vector3(0.3, 0.6, 0.3), dark.lightened(0.15))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.3, 0.82, 0.3), Vector3(2.4, 0.16, 2.4), c.lightened(0.1))
			_cuboid(tv, tc, tu, ti, o + Vector3(1.1, 0.22, 1.1), Vector3(0.8, 0.6, 0.8), Color(0.55, 0.57, 0.62))
		Defs.SMELTER:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.25, 0, 0.25), Vector3(2.5, 0.25, 2.5), dark)
			_cuboid(tv, tc, tu, ti, o + Vector3(0.55, 0.25, 0.55), Vector3(1.1, 0.75, 1.1), c.darkened(0.25))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.75, 0.97, 0.75), Vector3(0.7, 0.03, 0.7), Color(1.0, 0.62, 0.15))
			_cuboid(tv, tc, tu, ti, o + Vector3(1.9, 0.25, 1.75), Vector3(0.5, 0.45, 0.5), c.lightened(0.15))
		Defs.CONSTRUCTOR:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.35, 0, 0.35), Vector3(2.3, 0.5, 2.3), c.lightened(0.18))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.95, 0.5, 0.95), Vector3(1.1, 0.4, 1.1), dark)
			_cuboid(tv, tc, tu, ti, o + Vector3(0.55, 0.5, 0.55), Vector3(0.25, 0.22, 0.25), Color(0.96, 0.65, 0.14))
		Defs.ASSEMBLER:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.3, 0, 0.3), Vector3(2.4, 0.38, 2.4), c.lightened(0.2))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.5, 0.38, 0.5), Vector3(0.7, 0.5, 0.7), dark)
			_cuboid(tv, tc, tu, ti, o + Vector3(1.8, 0.38, 1.8), Vector3(0.7, 0.5, 0.7), dark)
			_cuboid(tv, tc, tu, ti, o + Vector3(1.45, 0.38, 1.45), Vector3(0.1, 0.62, 0.1), Color(0.95, 0.96, 1.0))
		Defs.CHEST:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.0, 0, 0.0), Vector3(3.0, 0.55, 3.0), c.darkened(0.12))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.2, 0.55, 0.2), Vector3(2.6, 0.2, 2.6), c.lightened(0.15))
			_cuboid(tv, tc, tu, ti, o + Vector3(1.1, 0.75, 1.3), Vector3(0.8, 0.14, 0.4), Color(0.25, 0.8, 0.95))
		Defs.HUB:
			_cuboid(tv, tc, tu, ti, o + Vector3(0.3, 0, 0.3), Vector3(2.4, 0.32, 2.4), Color(0.9, 0.92, 0.96))
			_cuboid(tv, tc, tu, ti, o + Vector3(0.9, 0.32, 0.9), Vector3(1.2, 0.42, 1.2), c)
			_cuboid(tv, tc, tu, ti, o + Vector3(1.32, 0.74, 1.32), Vector3(0.36, 0.26, 0.36), Color(0.96, 0.65, 0.14))


## shape: 0 gerade, 1 Zulauf von links, 2 von rechts; mode: 0 normal, 1 Split, 2 Merge
static func _belt(tv: PackedVector3Array, tc: PackedColorArray, tu: PackedVector2Array, ti: PackedInt32Array,
		x: int, y: int, z: int, dir: int, shape: int, mode: int) -> void:
	var p := Vector3(x, y, z)
	var top: int = Defs.T_BELT_TOP
	if mode == Defs.BELT_SPLIT:
		top = Defs.T_BELT_SPLIT
	elif mode == Defs.BELT_MERGE:
		top = Defs.T_BELT_MERGE
	elif shape == 1:
		top = Defs.T_BELT_L
	elif shape == 2:
		top = Defs.T_BELT_R
	for f in [2, 0, 1, 4, 5]:
		var fv: Array = FACE_V[f]
		var tile: int = top if f == 2 else Defs.T_BELT_SIDE
		var rot: int = dir if f == 2 else 0
		var sh: float = FACE_SHADE[f]
		var u0 := float(tile & 15)
		var v0 := float(tile >> 4)
		var base := tv.size()
		for v in 4:
			var q: Vector3 = fv[v]
			var uvb: Vector2 = UVB[(v - rot) & 3]
			if f != 2:
				uvb = Vector2(uvb.x, 0.75 + uvb.y * 0.25)
			tv.append(p + Vector3(q.x, q.y * BELT_H, q.z))
			tc.append(Color(sh, sh, sh))
			tu.append(Vector2((u0 + 0.02 + uvb.x * 0.96) * 0.0625, (v0 + 0.02 + uvb.y * 0.96) * 0.0625))
		ti.append(base)
		ti.append(base + 1)
		ti.append(base + 2)
		ti.append(base)
		ti.append(base + 2)
		ti.append(base + 3)


static func _pack(v: PackedVector3Array, c: PackedColorArray, u: PackedVector2Array, i: PackedInt32Array) -> Variant:
	if v.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_INDEX] = i
	return a
