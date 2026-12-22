class_name WorldGen
## Erzeugt Chunk-Daten deterministisch aus dem Seed. Läuft in Worker-Threads.
## Landschaft: Staubebenen, Quarzdünen, Rost-Tafelberge, Eisfelder und Vulkanland,
## dazu Gebirge, Schluchten mit gefrorenen Flüssen, Krater, Seen und Felsformationen.

const BASE_H := 26
const SEA := 21
const ORES := [Defs.IRON_ORE, Defs.COPPER_ORE, Defs.COAL_ORE]
# Garantierte Vorkommen nahe dem Startpunkt: [x, z, Block]
const SPAWN_DEPOSITS := [[10, 6, Defs.IRON_ORE], [-9, 9, Defs.COPPER_ORE], [5, -12, Defs.COAL_ORE]]
const DEPOSIT_CELL := 24

const B_PLAINS := 0
const B_SAND := 1
const B_RUST := 2
const B_ICE := 3
const B_VOLCANO := 4

var seed: int
var n_h: FastNoiseLite
var n_m: FastNoiseLite
var n_b: FastNoiseLite
var n_t: FastNoiseLite
var n_r: FastNoiseLite
var n_mesa: FastNoiseLite
var n_can: FastNoiseLite
var n_det: FastNoiseLite
var n_ore: Array[FastNoiseLite] = []


func _noise(s: int, freq: float, octaves: int = 1) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = octaves
	n.frequency = freq
	return n


func _init(s: int) -> void:
	seed = s
	n_h = _noise(s, 0.008, 4)
	n_m = _noise(s + 11, 0.004)
	n_b = _noise(s + 23, 0.006)
	n_t = _noise(s + 37, 0.005)
	n_r = _noise(s + 41, 0.022)
	n_mesa = _noise(s + 53, 0.014)
	n_can = _noise(s + 67, 0.007)
	n_det = _noise(s + 79, 0.05)
	for k in 3:
		n_ore.append(_noise(s + 101 + k * 17, 0.03))


static func hash2(x: int, z: int, s: int) -> int:
	var h := (x * 374761393 + z * 668265263 + s * 144665) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return h ^ (h >> 16)


## Wie stark die Sonderlandschaften wirken (0 am Startpunkt, 1 weiter draußen).
func _far(wx: int, wz: int) -> float:
	return clampf((sqrt(float(wx * wx + wz * wz)) - 22.0) / 34.0, 0.0, 1.0)


func biome_at(wx: int, wz: int) -> int:
	var k := _far(wx, wz)
	var j := ((hash2(wx, wz, seed + 5) & 15) / 15.0 - 0.5) * 0.07
	var t := n_t.get_noise_2d(wx, wz) * k + j
	var u := n_b.get_noise_2d(wx, wz) * k + j
	if t > 0.3:
		return B_VOLCANO
	if t < -0.3:
		return B_ICE
	if u > 0.28:
		return B_RUST
	if u < -0.3:
		return B_SAND
	return B_PLAINS


func height_f(wx: int, wz: int) -> float:
	var k := _far(wx, wz)
	var t := n_t.get_noise_2d(wx, wz) * k
	var u := n_b.get_noise_2d(wx, wz) * k
	var wv := smoothstep(0.2, 0.42, t)
	var wi := smoothstep(0.2, 0.42, -t)
	var wr := smoothstep(0.18, 0.38, u) * (1.0 - wv) * (1.0 - wi)
	var ws := smoothstep(0.2, 0.4, -u) * (1.0 - wv) * (1.0 - wi)
	var base := n_h.get_noise_2d(wx, wz) * 10.0
	var ridge := 1.0 - absf(n_r.get_noise_2d(wx, wz))
	var m := maxf(0.0, n_m.get_noise_2d(wx, wz) - 0.15)
	var h := BASE_H + base + m * m * 115.0 * (0.55 + 0.45 * ridge * ridge)
	# Rost-Tafelberge: steile Stufen, flache Hochebenen
	if wr > 0.0:
		var plateau := clampf((n_mesa.get_noise_2d(wx, wz) - 0.05) * 9.0, 0.0, 1.0) * 8.0 \
			+ clampf((n_mesa.get_noise_2d(wx, wz) - 0.4) * 9.0, 0.0, 1.0) * 5.0
		h += wr * plateau
		h = lerpf(h, roundf(h / 3.0) * 3.0, wr * 0.7)
	# Quarzdünen
	if ws > 0.0:
		var dune := 1.0 - absf(n_det.get_noise_2d(wx * 0.6, wz * 1.4))
		h += ws * dune * dune * 3.5
	# Eisfelder: flach und tief gelegen, mit zugefrorenen Seen
	if wi > 0.0:
		h = lerpf(h, BASE_H - 5.0 + base * 0.45, wi * 0.75)
	# Vulkanland: zerklüftet, mit Magmabecken
	if wv > 0.0:
		h += wv * ridge * ridge * 5.0
		var basin := smoothstep(0.25, 0.55, n_mesa.get_noise_2d(wx + 900, wz - 900))
		h = lerpf(h, SEA - 5.0, wv * basin * 0.9)
	# Schluchten
	var c := absf(n_can.get_noise_2d(wx, wz))
	if c < 0.07:
		h -= pow(1.0 - c / 0.07, 0.8) * 8.0 * k * (1.0 - m * 2.0)
	var d := sqrt(float(wx * wx + wz * wz))
	h = lerpf(BASE_H, h, clampf((d - 14.0) / 26.0, 0.0, 1.0))
	return h + crater_at(wx, wz)


func height_at(wx: int, wz: int) -> int:
	return clampi(int(round(height_f(wx, wz))), 4, Defs.CH - 12)


## Einschlagkrater: je 40er-Zelle höchstens einer (Mulde mit Randwall).
func crater_at(wx: int, wz: int) -> float:
	var gx := floori(wx / 40.0)
	var gz := floori(wz / 40.0)
	var hh := hash2(gx, gz, seed + 31)
	if hh % 5 > 2 or (absi(gx * 40 + 20) < 60 and absi(gz * 40 + 20) < 60):
		return 0.0
	var r := 6.0 + ((hh >> 4) % 8)
	var cx := gx * 40 + 16 + ((hh >> 8) % 9)
	var cz := gz * 40 + 16 + ((hh >> 12) % 9)
	var d := sqrt(float((wx - cx) * (wx - cx) + (wz - cz) * (wz - cz)))
	if d < r:
		return -r * 0.4 * (1.0 - (d / r) * (d / r)) + 1.0 * (d / r)
	if d < r + 3.0:
		return 1.0 * (1.0 - (d - r) / 3.0)
	return 0.0


## Kleine Erzquellen: drei feste am Startpunkt, sonst höchstens eine je 24er-Zelle.
func deposit_at(wx: int, wz: int) -> int:
	var jit := hash2(wx, wz, seed) & 1
	for d in SPAWN_DEPOSITS:
		var dx: int = wx - d[0]
		var dz: int = wz - d[1]
		if dx * dx + dz * dz <= 2 + jit:
			return d[2]
	if wx * wx + wz * wz < 900:
		return 0
	var gx := floori(wx / float(DEPOSIT_CELL))
	var gz := floori(wz / float(DEPOSIT_CELL))
	var hh := hash2(gx, gz, seed + 77)
	if hh % 5 > 1:
		return 0
	var cx := gx * DEPOSIT_CELL + 4 + ((hh >> 4) % 16)
	var cz := gz * DEPOSIT_CELL + 4 + ((hh >> 9) % 16)
	var ddx := wx - cx
	var ddz := wz - cz
	if ddx * ddx + ddz * ddz <= 2 + ((hh >> 14) % 3) + jit:
		return ORES[(hh >> 18) % 3]
	return 0


static func _put(b: PackedByteArray, x: int, y: int, z: int, id: int) -> void:
	if x < 0 or x > 15 or z < 0 or z > 15 or y < 1 or y > 62:
		return
	var i := (y << 8) | (z << 4) | x
	if b[i] == 0:
		b[i] = id


static func _column(b: PackedByteArray, x: int, y0: int, z: int, n: int, id: int) -> void:
	for dy in n:
		_put(b, x, y0 + dy, z, id)


func generate(cx: int, cz: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(Defs.CS * Defs.CS * Defs.CH)
	var hs := PackedInt32Array()
	hs.resize(256)
	var deco: Array = []  # [x, z, h, biome, hash]
	for z in 16:
		for x in 16:
			var wx := cx * 16 + x
			var wz := cz * 16 + z
			var h := height_at(wx, wz)
			var bio := biome_at(wx, wz)
			var hh := hash2(wx, wz, seed + 7)
			var surf := Defs.GRASS
			var sub := Defs.DIRT
			var depth := 4
			match bio:
				B_SAND:
					surf = Defs.SAND
					sub = Defs.SAND
				B_RUST:
					surf = Defs.RUST
					sub = Defs.RUST
					depth = 9
				B_ICE:
					surf = Defs.ICE
					sub = Defs.ICE
					depth = 2
				B_VOLCANO:
					surf = Defs.OBSIDIAN
					sub = Defs.OBSIDIAN
					depth = 3
					if absf(n_det.get_noise_2d(wx, wz)) < 0.045:
						surf = Defs.MAGMA
				_:
					if n_det.get_noise_2d(wx + 300, wz + 300) > 0.42 and wx * wx + wz * wz > 64:
						surf = Defs.MOSS
			if h > 47:
				surf = Defs.ICE
				sub = Defs.STONE
				depth = 4
			elif h > 42:
				surf = Defs.STONE
				sub = Defs.STONE
			var lake := h < SEA
			var ore := 0 if lake else deposit_at(wx, wz)
			var deep := 0
			for k in 3:
				if n_ore[k].get_noise_2d(wx + 500, wz - 500) > 0.5:
					deep = ORES[k]
					break
			var col := (z << 4) | x
			b[col] = Defs.BEDROCK
			for y in range(1, h + 1):
				var id := Defs.STONE
				if ore != 0 and y > h - 3:
					id = ore
				elif y > h - depth:
					id = surf if y == h else sub
					if bio == B_RUST and y != h and y % 4 == 0 and h <= 42:
						id = Defs.DIRT
				elif deep != 0 and y >= 6 and y <= 11:
					id = deep
				b[(y << 8) | col] = id
			if lake:
				var fill := Defs.MAGMA if bio == B_VOLCANO else Defs.ICE
				for y in range(h + 1, SEA + 1):
					b[(y << 8) | col] = fill
				hs[col] = SEA
			else:
				hs[col] = h
				if ore == 0 and h <= 44 and x >= 2 and x <= 13 and z >= 2 and z <= 13 and wx * wx + wz * wz > 100 \
						and surf != Defs.MAGMA:
					deco.append([x, z, h, bio, hh])
	for e in deco:
		_decorate(b, e[0], e[1], e[2], e[3], e[4])
	return b


## Felsen, Kristalle, Eisnadeln, Basaltsäulen … (bleiben vollständig im Chunk)
func _decorate(b: PackedByteArray, x: int, z: int, h: int, bio: int, hh: int) -> void:
	var y := h + 1
	match bio:
		B_PLAINS:
			if hh % 150 == 0:
				_spire(b, x, y, z, hh, Defs.LOG, Defs.LEAVES)
			elif hh % 190 == 1:
				# Findling
				_put(b, x, y, z, Defs.STONE)
				_put(b, x + 1, y, z, Defs.STONE)
				_put(b, x, y, z + 1, Defs.STONE)
				if (hh >> 9) & 1 == 1:
					_put(b, x + 1, y, z + 1, Defs.STONE)
					_put(b, x, y + 1, z, Defs.STONE)
			elif hh % 90 == 2 and b[(h << 8) | (z << 4) | x] == Defs.MOSS:
				_put(b, x, y, z, Defs.LEAVES)
		B_SAND:
			if hh % 240 == 0:
				_column(b, x, y, z, 1 + ((hh >> 8) & 1), Defs.LOG)
				_put(b, x + 1, y, z, Defs.LOG)
			elif hh % 260 == 1:
				_spire(b, x, y, z, hh, Defs.AMETHYST, Defs.AMETHYST)
		B_RUST:
			if hh % 170 == 0:
				# Pilzfelsen: schmaler Schaft, breite Kappe
				var th := 2 + ((hh >> 8) & 1)
				_column(b, x, y, z, th, Defs.DIRT)
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						_put(b, x + dx, y + th, z + dz, Defs.RUST)
			elif hh % 210 == 1:
				_put(b, x, y, z, Defs.STONE)
				_put(b, x + 1, y, z, Defs.STONE)
		B_ICE:
			if hh % 55 == 0:
				# Eisnadeln
				_column(b, x, y, z, 2 + ((hh >> 8) & 3), Defs.ICE)
				if (hh >> 11) & 1 == 1:
					_column(b, x + 1, y, z, 1 + ((hh >> 12) & 1), Defs.ICE)
				if (hh >> 14) & 1 == 1:
					_column(b, x, y, z - 1, 1, Defs.ICE)
			elif hh % 200 == 1:
				_spire(b, x, y, z, hh, Defs.AMETHYST, Defs.LEAVES)
		B_VOLCANO:
			if hh % 75 == 0:
				# Basaltsäulen
				for k in 4:
					var n := 1 + ((hh >> (8 + k * 3)) & 3) + (2 if k == 0 else 0)
					_column(b, x + (k & 1), y, z + (k >> 1), n, Defs.STONE if (hh >> (20 + k)) & 1 == 1 else Defs.OBSIDIAN)


func _spire(b: PackedByteArray, x: int, y: int, z: int, hh: int, body: int, tip: int) -> void:
	var th := 3 + ((hh >> 8) & 3)
	_column(b, x, y, z, th, body)
	_put(b, x, y + th, z, tip)
	for k in 4:
		if (hh >> (12 + k)) & 1 == 1:
			var o: Vector3i = Defs.DIRV[k]
			var sh := 1 + ((hh >> (16 + k)) & 1)
			_column(b, x + o.x, y, z + o.z, sh, body)
			_put(b, x + o.x, y + sh, z + o.z, tip)
