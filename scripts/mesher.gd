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


## nb: 9 Block-Arrays (Index (dz+1)*3 + (dx+1)), meta: Index -> Richtung für Fabrikblöcke.
## Ergebnis: [Arrays für deckende Flächen | null, Arrays für Flächen mit Ausschnitt | null]
static func build(nb: Array, meta: Dictionary) -> Array:
	var opq: PackedByteArray = Defs.opaque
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
			for y in range(y0, top + 1):
				var i := (y << 8) | b
				var id := c[i]
				if id == 0:
					continue
				var dir := 0
				if id >= 20:
					dir = meta.get(i, 0)
				if id == Defs.BELT:
					_belt(vo, co, uo, io, x, y, z, dir)
					continue
				var cut := id == Defs.GLASS
				var tv := vc if cut else vo
				var tc := cc if cut else co
				var tu := uc if cut else uo
				var ti := ic if cut else io
				var tl: Array = tiles[id]
				var p := Vector3(x, y, z)
				# leichte Farbabweichung je Block statt Texturrauschen
				var tint := 1.0
				if id < 20:
					tint = 0.955 + 0.013 * (((x * 73) ^ (y * 151) ^ (z * 283)) & 7)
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
					var u0 := float(tile & 7)
					var v0 := float(tile >> 3)
					var sh: float = FACE_SHADE[f] * tint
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
						var ao := 0
						if s1 == 0 or s2 == 0:
							ao = 3 - s1 - s2 - opq[_s(nb, x + o3.x, y + o3.y, z + o3.z)]
						aos[v] = ao
						var br := sh * (0.52 + 0.16 * ao)
						var q: Vector3 = fv[v]
						tv.append(p + q)
						tc.append(Color(br, br, br))
						var uvb: Vector2 = UVB[(v - rot) & 3]
						tu.append(Vector2((u0 + 0.02 + uvb.x * 0.96) * 0.125, (v0 + 0.02 + uvb.y * 0.96) * 0.125))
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
	return [_pack(vo, co, uo, io), _pack(vc, cc, uc, ic)]


static func _belt(tv: PackedVector3Array, tc: PackedColorArray, tu: PackedVector2Array, ti: PackedInt32Array,
		x: int, y: int, z: int, dir: int) -> void:
	var p := Vector3(x, y, z)
	for f in [2, 0, 1, 4, 5]:
		var fv: Array = FACE_V[f]
		var tile: int = Defs.T_BELT_TOP if f == 2 else Defs.T_BELT_SIDE
		var rot: int = dir if f == 2 else 0
		var sh: float = FACE_SHADE[f]
		var u0 := float(tile & 7)
		var v0 := float(tile >> 3)
		var base := tv.size()
		for v in 4:
			var q: Vector3 = fv[v]
			var uvb: Vector2 = UVB[(v - rot) & 3]
			if f != 2:
				uvb = Vector2(uvb.x, 0.75 + uvb.y * 0.25)
			tv.append(p + Vector3(q.x, q.y * BELT_H, q.z))
			tc.append(Color(sh, sh, sh))
			tu.append(Vector2((u0 + 0.02 + uvb.x * 0.96) * 0.125, (v0 + 0.02 + uvb.y * 0.96) * 0.125))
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
