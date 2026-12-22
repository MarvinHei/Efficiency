class_name WorldGen
## Erzeugt Chunk-Daten deterministisch aus dem Seed. Läuft in Worker-Threads.

const BASE_H := 26
const ORES := [Defs.IRON_ORE, Defs.COPPER_ORE, Defs.COAL_ORE]
# Garantierte Vorkommen nahe dem Startpunkt: [x, z, Block]
const SPAWN_DEPOSITS := [[10, 6, Defs.IRON_ORE], [-9, 9, Defs.COPPER_ORE], [5, -12, Defs.COAL_ORE]]

var seed: int
var n_h := FastNoiseLite.new()
var n_m := FastNoiseLite.new()
var n_b := FastNoiseLite.new()
var n_ore: Array[FastNoiseLite] = []


func _init(s: int) -> void:
	seed = s
	n_h.seed = s
	n_h.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_h.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_h.fractal_octaves = 3
	n_h.frequency = 0.008
	n_m.seed = s + 11
	n_m.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_m.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_m.frequency = 0.004
	n_b.seed = s + 23
	n_b.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n_b.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_b.frequency = 0.01
	for k in 3:
		var n := FastNoiseLite.new()
		n.seed = s + 101 + k * 17
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.frequency = 0.03
		n_ore.append(n)


static func hash2(x: int, z: int, s: int) -> int:
	var h := (x * 374761393 + z * 668265263 + s * 144665) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return h ^ (h >> 16)


func height_at(wx: int, wz: int) -> int:
	var m := maxf(0.0, n_m.get_noise_2d(wx, wz) - 0.2)
	var h := BASE_H + n_h.get_noise_2d(wx, wz) * 8.0 + m * m * 110.0
	var d := sqrt(float(wx * wx + wz * wz))
	h = lerpf(BASE_H, h, clampf((d - 14.0) / 26.0, 0.0, 1.0))
	h += crater_at(wx, wz)
	return clampi(int(round(h)), 4, Defs.CH - 12)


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


func deposit_at(wx: int, wz: int) -> int:
	for d in SPAWN_DEPOSITS:
		var dx: int = wx - d[0]
		var dz: int = wz - d[1]
		if dx * dx + dz * dz <= 7 + (hash2(wx, wz, seed) & 3):
			return d[2]
	if wx * wx + wz * wz < 400:
		return 0
	for k in 3:
		if n_ore[k].get_noise_2d(wx, wz) > 0.62:
			return ORES[k]
	return 0


func generate(cx: int, cz: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(Defs.CS * Defs.CS * Defs.CH)
	for z in 16:
		for x in 16:
			var wx := cx * 16 + x
			var wz := cz * 16 + z
			var h := height_at(wx, wz)
			var surf := Defs.GRASS
			var sub := Defs.DIRT
			if h > 43:
				surf = Defs.STONE
				sub = Defs.STONE
			elif n_b.get_noise_2d(wx, wz) > 0.35:
				surf = Defs.SAND
				sub = Defs.SAND
			var ore := deposit_at(wx, wz)
			var deep := 0
			for k in 3:
				if n_ore[k].get_noise_2d(wx + 500, wz - 500) > 0.3:
					deep = ORES[k]
					break
			var col := (z << 4) | x
			b[col] = Defs.BEDROCK
			for y in range(1, h + 1):
				var id := Defs.STONE
				if y > h - 4:
					id = ore if ore != 0 else (surf if y == h else sub)
				elif deep != 0 and y >= 6 and y <= 13:
					id = deep
				b[(y << 8) | col] = id
			# Kristallformationen (vollständig innerhalb des Chunks)
			if surf == Defs.GRASS and ore == 0 and x >= 2 and x <= 13 and z >= 2 and z <= 13 and h < 46:
				var hh := hash2(wx, wz, seed + 7)
				if hh % 150 == 0 and wx * wx + wz * wz > 100:
					var th := 3 + ((hh >> 8) & 3)
					for dy in th:
						b[((h + 1 + dy) << 8) | col] = Defs.LOG
					b[((h + 1 + th) << 8) | col] = Defs.LEAVES
					for k in 4:
						if (hh >> (12 + k)) & 1 == 1:
							var o: Vector3i = Defs.DIRV[k]
							var sh := 1 + ((hh >> (16 + k)) & 1)
							var sc := ((z + o.z) << 4) | (x + o.x)
							for dy in sh:
								if b[((h + 1 + dy) << 8) | sc] == 0:
									b[((h + 1 + dy) << 8) | sc] = Defs.LOG
							if b[((h + 1 + sh) << 8) | sc] == 0:
								b[((h + 1 + sh) << 8) | sc] = Defs.LEAVES
	return b
