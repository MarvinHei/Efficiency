class_name Atlas
## Erzeugt den Textur-Atlas (16x16 Kacheln à 32 px) vollständig per Code – keine externen Grafikdateien.
## Stil: glatte, flächige Kacheln mit klarer Kante und geometrischen Details (kein Pixelrauschen).

const TS := 32
const N := 16

static var image: Image
static var texture: ImageTexture
static var _icons := {}


static func build() -> void:
	image = Image.create(TS * N, TS * N, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	_terrain()
	_belt()
	var cols := [Defs.MINER, Defs.SMELTER, Defs.CONSTRUCTOR, Defs.ASSEMBLER, Defs.CHEST, Defs.HUB, Defs.SPLITTER]
	for k in 7:
		_machine(Defs.T_MACHINE + k * 3, Defs.COLORS[cols[k]], k)
		# schlichte Wandplatte für die großen Gebäude
		var pt: int = Defs.T_PLAIN + k
		var pc: Color = Defs.COLORS[cols[k]]
		_tile(pt, pc, 0.07, 0.26)
		_box(pt, 2, 15, 28, 1, pc.darkened(0.16))
		_box(pt, 2, 16, 28, 1, pc.lightened(0.1))
		for q in [[4, 4], [27, 4], [4, 27], [27, 27]]:
			_disc(pt, q[0], q[1], 1.3, pc.darkened(0.4))
	_belt_variants()
	_items()
	texture = ImageTexture.create_from_image(image)


static func icon(id: int) -> AtlasTexture:
	if _icons.has(id):
		return _icons[id]
	var t := Defs.icon_tile(id)
	var a := AtlasTexture.new()
	a.atlas = texture
	a.region = Rect2((t % N) * TS, (t / N) * TS, TS, TS)
	_icons[id] = a
	return a


# ---------- Zeichenhilfen (32er-Raster) ----------

static func _p(t: int, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= TS or y >= TS:
		return
	image.set_pixel((t % N) * TS + x, (t / N) * TS + y, c)


static func _box(t: int, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			_p(t, x, y, c)


## Glatte Kachel: leichter Verlauf, dunkle Außenkante, helle Innenkante.
static func _tile(t: int, c: Color, grad: float = 0.06, border: float = 0.09) -> void:
	for y in TS:
		for x in TS:
			var k := 1.0 + grad * (0.5 - y / 31.0) * 2.0
			var col := Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0))
			var e := mini(mini(x, 31 - x), mini(y, 31 - y))
			if e == 0:
				col = col.darkened(border)
			elif e == 1:
				col = col.lightened(border * 0.6)
			_p(t, x, y, col)


static func _disc(t: int, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(int(cy - r) - 1, int(cy + r) + 2):
		for x in range(int(cx - r) - 1, int(cx + r) + 2):
			if Vector2(x - cx, y - cy).length() <= r:
				_p(t, x, y, c)


## Raute mit heller oberer Hälfte (Kristall).
static func _gem(t: int, cx: int, cy: int, r: int, c: Color) -> void:
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if absi(x - cx) + absi(y - cy) <= r:
				_p(t, x, y, c.lightened(0.25) if (x - cx) + (y - cy) < 0 else c)


# ---------- Altes 16er-Raster (für Maschinen und Items, je Punkt 2x2 Pixel) ----------

static func _px(t: int, x: int, y: int, c: Color) -> void:
	_box(t, x * 2, y * 2, 2, 2, c)


static func _rect(t: int, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	_box(t, x0 * 2, y0 * 2, w * 2, h * 2, c)


static func _hash(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 144665) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n & 0xffff) / 65535.0


## Weiches Rauschen (0..1)
static func _vn(x: float, y: float, s: int) -> float:
	var xi := floori(x)
	var yi := floori(y)
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_hash(xi, yi, s), _hash(xi + 1, yi, s), fx)
	var b := lerpf(_hash(xi, yi + 1, s), _hash(xi + 1, yi + 1, s), fx)
	return lerpf(a, b, fy)


## Graustufen-Detail für Geländeblöcke. Die Farbe kommt im Spiel aus den Eckpunkten,
## dadurch gehen benachbarte Blöcke weich ineinander über. Zum Kachelrand hin läuft das
## Muster aus, damit alle Varianten nahtlos aneinander passen.
## kind: 0 Mondstaub, 1 Regolith, 2 Basalt, 3 Quarzsand, 4 Urgestein, 5 Eis, 6 Obsidian, 7 Rostsand, 8 Leuchtmoos
static func _gray(kind: int, x: int, y: int, s: int) -> float:
	var edge := minf(1.0, mini(mini(x, 31 - x), mini(y, 31 - y)) / 5.0)
	var n := _vn(x / 9.0, y / 9.0, s) * 0.6 + _vn(x / 3.5, y / 3.5, s + 9) * 0.4
	var amp: float = [0.2, 0.14, 0.18, 0.08, 0.3, 0.07, 0.1, 0.16, 0.22][kind]
	var v := 0.86 + (n - 0.5) * amp * edge
	match kind:
		0:
			if s % 2 == 1:
				var c := Vector2(10 + (s * 7) % 12, 10 + (s * 5) % 12)
				var r := 3.5 + (s % 3)
				var d := Vector2(x, y).distance_to(c)
				if d < r:
					v -= 0.1 * (1.0 - d / r) + 0.03
				elif d < r + 1.5:
					v += 0.07
		1:
			for y0 in [10, 21]:
				var dir := 1.0 if (s + y0) % 2 == 0 else -1.0
				var dy: float = y - (y0 + sin(x / 31.0 * PI) * (2.0 + (s % 3)) * dir)
				if absf(dy) < 0.8:
					v -= 0.09
				elif dy >= 0.8 and dy < 1.8:
					v += 0.04
		2:
			if absf(_vn(x / 7.0, y / 7.0, s + 40) - 0.5) < 0.03:
				v -= 0.17 * edge
			else:
				v += (0.045 if _vn(x / 12.0, y / 12.0, s + 77) > 0.5 else -0.03) * edge
		3:
			v += sin((y + sin(x * 0.3 + s) * 2.0) * 0.9) * 0.025 * edge
			if _hash(x, y, s + 5) > 0.985:
				v = 1.0
		5:
			# feine helle Risse und ein Glanzstreifen
			if absf(_vn(x / 8.0, y / 8.0, s + 60) - 0.5) < 0.022:
				v += 0.14 * edge
			v += clampf(1.0 - absf((x + y) - 26.0 - (s % 4) * 5.0) / 3.0, 0.0, 1.0) * 0.07 * edge
		6:
			# glasige Bruchkanten
			var q := _vn(x / 10.0, y / 10.0, s + 90)
			v += (0.1 if fmod(q * 5.0, 1.0) < 0.12 else -0.02) * edge
			if absf(_vn(x / 6.0, y / 6.0, s + 91) - 0.5) < 0.02:
				v -= 0.2 * edge
		7:
			v += sin((y + sin(x * 0.22 + s) * 3.0) * 0.7) * 0.05 * edge
			if _hash(x / 2, y / 2, s + 5) > 0.95:
				v -= 0.12 * edge
		8:
			var cell := _hash(x / 3, y / 3, s + 8)
			if cell > 0.72:
				v += 0.14 * edge
			elif cell < 0.2:
				v -= 0.1 * edge
	return clampf(v, 0.0, 1.0)


static func _copy(src: int, dst: int) -> void:
	for y in TS:
		for x in TS:
			_p(dst, x, y, image.get_pixel((src % N) * TS + x, (src / N) * TS + y))


## Erz: Basalt mit unregelmäßigen Adern und Knollen, je Variante anders.
static func _ore(t: int, id: int, s: int) -> void:
	var rock: Color = Defs.COLORS[Defs.STONE]
	var oc: Color = Defs.COLORS[id]
	for y in TS:
		for x in TS:
			var g := _gray(2, x, y, s) / 0.88
			var col := Color(rock.r * g, rock.g * g, rock.b * g)
			var edge := minf(1.0, mini(mini(x, 31 - x), mini(y, 31 - y)) / 6.0)
			var m := (_vn(x / 5.0, y / 5.0, s + 200) * 0.75 + _vn(x / 2.2, y / 2.2, s + 300) * 0.25) * edge
			if m > 0.57:
				var k := clampf((m - 0.57) / 0.2, 0.0, 1.0)
				if id == Defs.COAL_ORE:
					col = Color(0.04, 0.04, 0.07).lerp(Color(0.6, 0.5, 0.9), pow(k, 3.0))
				else:
					col = oc.darkened(0.3).lerp(oc.lightened(0.4), k)
					if id == Defs.COPPER_ORE and _hash(x / 2, y / 2, s + 3) > 0.86:
						col = Color(0.25, 0.85, 0.7)
			elif m > 0.53:
				col = rock.lightened(0.35) if id == Defs.COAL_ORE else rock.darkened(0.5)
			_p(t, x, y, col)


static func _terrain() -> void:
	_box(Defs.T_WHITE, 0, 0, 32, 32, Color.WHITE)
	# Gelände mit Farbübergang: je 4 Graustufen-Varianten plus ein eingefärbtes Symbol
	var kinds := [[Defs.T_GRASS_TOP, Defs.GRASS, 0], [Defs.T_DIRT, Defs.DIRT, 1], [Defs.T_STONE, Defs.STONE, 2],
		[Defs.T_SAND, Defs.SAND, 3], [Defs.T_BEDROCK, Defs.BEDROCK, 4], [Defs.X_ICE, Defs.ICE, 5],
		[Defs.X_OBSIDIAN, Defs.OBSIDIAN, 6], [Defs.X_RUST, Defs.RUST, 7], [Defs.X_MOSS, Defs.MOSS, 8]]
	for e in kinds:
		var base: Color = Defs.blend_col[e[1]]
		for v in 4:
			var t: int = Defs.VAR_BASE + e[0] * 4 + v
			for y in TS:
				for x in TS:
					var g := _gray(e[2], x, y, e[0] * 10 + v)
					_p(t, x, y, Color(g, g, g))
		var it: int = Defs.ICON_BASE + e[1]
		for y in TS:
			for x in TS:
				var g := _gray(e[2], x, y, e[0] * 10 + 1)
				if mini(mini(x, 31 - x), mini(y, 31 - y)) == 0:
					g *= 0.75
				_p(it, x, y, Color(base.r * g, base.g * g, base.b * g))
	# Erze
	for o in [[Defs.T_IRON_ORE, Defs.IRON_ORE], [Defs.T_COPPER_ORE, Defs.COPPER_ORE], [Defs.T_COAL_ORE, Defs.COAL_ORE]]:
		_ore(o[0], o[1], o[0] * 10)
		for v in 4:
			_ore(Defs.VAR_BASE + o[0] * 4 + v, o[1], o[0] * 10 + v)
	# Kristall: senkrechte Facetten
	var cry: Color = Defs.COLORS[Defs.LOG]
	_tile(Defs.T_LOG_SIDE, cry, 0.3, 0.22)
	_box(Defs.T_LOG_SIDE, 6, 2, 4, 28, cry.lightened(0.4))
	_box(Defs.T_LOG_SIDE, 17, 2, 3, 28, cry.lightened(0.2))
	_box(Defs.T_LOG_SIDE, 24, 2, 4, 28, cry.darkened(0.18))
	_tile(Defs.T_LOG_TOP, cry.lightened(0.25), 0.0, 0.25)
	_gem(Defs.T_LOG_TOP, 16, 16, 10, cry.lightened(0.5))
	_gem(Defs.T_LOG_TOP, 16, 16, 4, Color.WHITE)
	# Leuchtkristall
	var glow: Color = Defs.COLORS[Defs.LEAVES]
	_tile(Defs.T_LEAVES, glow, 0.1, 0.12)
	_gem(Defs.T_LEAVES, 16, 16, 11, glow.lightened(0.4))
	_gem(Defs.T_LEAVES, 16, 16, 5, Color.WHITE)
	# Verbundplatte
	var panel: Color = Defs.COLORS[Defs.PLANKS]
	_tile(Defs.T_PLANKS, panel, 0.04, 0.2)
	_box(Defs.T_PLANKS, 15, 2, 2, 28, panel.darkened(0.16))
	_box(Defs.T_PLANKS, 4, 25, 8, 2, Color(0.96, 0.65, 0.14))
	for d in [[5, 5], [26, 5], [26, 26]]:
		_disc(Defs.T_PLANKS, d[0], d[1], 1.3, panel.darkened(0.35))
	# Glas
	var gl := Color(0.82, 0.94, 0.98)
	for i in TS:
		for k in 2:
			_p(Defs.T_GLASS, i, k, gl)
			_p(Defs.T_GLASS, i, 31 - k, gl)
			_p(Defs.T_GLASS, k, i, gl)
			_p(Defs.T_GLASS, 31 - k, i, gl)
	for i in 7:
		_p(Defs.T_GLASS, 6 + i, 12 - i, Color.WHITE)
		_p(Defs.T_GLASS, 7 + i, 12 - i, Color.WHITE)
	# Beton
	var con: Color = Defs.COLORS[Defs.CONCRETE]
	_tile(Defs.T_CONCRETE, con, 0.03, 0.16)
	for d in [[5, 5], [26, 5], [5, 26], [26, 26]]:
		_disc(Defs.T_CONCRETE, d[0], d[1], 1.2, con.darkened(0.25))
	# Magmagestein: dunkle Kruste mit glühenden Adern, je Variante anders
	for v in 4:
		var mt: int = Defs.VAR_BASE + Defs.X_MAGMA * 4 + v
		for y in TS:
			for x in TS:
				var edge := minf(1.0, mini(mini(x, 31 - x), mini(y, 31 - y)) / 4.0)
				var m := absf(_vn(x / 7.0, y / 7.0, 700 + v) * 0.7 + _vn(x / 3.0, y / 3.0, 720 + v) * 0.3 - 0.5)
				var crust := Color(0.2, 0.13, 0.15) * (0.9 + 0.3 * _vn(x / 4.0, y / 4.0, 740 + v))
				var heat := clampf(1.0 - m / (0.035 + 0.05 * (1.0 - edge)), 0.0, 1.0)
				var col := crust.lerp(Color(1.0, 0.42, 0.08), clampf(heat * 1.6, 0.0, 1.0)).lerp(Color(1.0, 0.92, 0.5), heat * heat * 0.8)
				col.a = 1.0
				_p(mt, x, y, col)
	# Amethyst
	var ame: Color = Defs.COLORS[Defs.AMETHYST]
	var a_side: int = Defs.VAR_BASE + Defs.X_AME_SIDE * 4
	var a_top: int = Defs.VAR_BASE + Defs.X_AME_TOP * 4
	_tile(a_side, ame, 0.3, 0.22)
	_box(a_side, 5, 2, 3, 28, ame.lightened(0.45))
	_box(a_side, 13, 2, 5, 28, ame.lightened(0.18))
	_box(a_side, 23, 2, 4, 28, ame.darkened(0.2))
	_tile(a_top, ame.lightened(0.2), 0.0, 0.25)
	_gem(a_top, 16, 16, 10, ame.lightened(0.45))
	_gem(a_top, 16, 16, 4, Color.WHITE)
	for v in range(1, 4):
		_copy(a_side, a_side + v)
		_copy(a_top, a_top + v)
	# Gebaute Blöcke haben keine Varianten: Grundkachel in alle vier Plätze kopieren
	for t in [Defs.T_LOG_SIDE, Defs.T_LOG_TOP, Defs.T_LEAVES, Defs.T_PLANKS, Defs.T_GLASS, Defs.T_CONCRETE]:
		for v in 4:
			_copy(t, Defs.VAR_BASE + t * 4 + v)


static func _belt() -> void:
	var t := Defs.T_BELT_TOP
	_box(t, 0, 0, 32, 32, Color(0.16, 0.17, 0.2))
	for y in range(0, 32, 8):
		_box(t, 4, y, 24, 1, Color(0.12, 0.13, 0.15))
	for y in 16:
		for x in [0, 1, 14, 15]:
			_px(t, x, y, Color(0.55, 0.58, 0.63) if (x == 0 or x == 15) else Color(0.38, 0.4, 0.45))
	for y0 in [2, 9]:
		for k in 4:
			var c := Color(0.97, 0.72, 0.15)
			_px(t, 7 - k, y0 + k, c)
			_px(t, 8 + k, y0 + k, c)
			_px(t, 7 - k, y0 + k + 1, c.darkened(0.25))
			_px(t, 8 + k, y0 + k + 1, c.darkened(0.25))
	t = Defs.T_BELT_SIDE
	_box(t, 0, 0, 32, 32, Color(0.3, 0.32, 0.36))
	_rect(t, 0, 12, 16, 1, Color(0.58, 0.6, 0.64))
	_rect(t, 0, 15, 16, 1, Color(0.16, 0.16, 0.18))


## Pfeilspitze im 16er-Raster. d: 0 hoch, 1 rechts, 2 runter, 3 links
static func _chev(t: int, cx: int, cy: int, d: int, c: Color) -> void:
	for k in 3:
		match d:
			0:
				_px(t, cx - 1 - k, cy + k, c)
				_px(t, cx + k, cy + k, c)
			1:
				_px(t, cx - k, cy - 1 - k, c)
				_px(t, cx - k, cy + k, c)
			2:
				_px(t, cx - 1 - k, cy - k, c)
				_px(t, cx + k, cy - k, c)
			3:
				_px(t, cx + k, cy - 1 - k, c)
				_px(t, cx + k, cy + k, c)


## Bandoberseiten für Kurven, Split und Merge (Laufrichtung = Kachel-Oberkante).
static func _belt_variants() -> void:
	var bg := Color(0.16, 0.17, 0.2)
	var rail := Color(0.55, 0.58, 0.63)
	var ar := Color(0.97, 0.72, 0.15)
	# Kurve: Zulauf von links, Ablauf nach oben; die Außenkante (rechts, unten) trägt die Schiene
	var t: int = Defs.T_BELT_L
	_box(t, 0, 0, 32, 32, bg)
	_rect(t, 15, 0, 1, 16, rail)
	_rect(t, 0, 15, 16, 1, rail)
	_rect(t, 0, 0, 1, 2, rail)
	# gebogener Pfeil: von der linken Kante zur Mitte, dann nach oben
	_rect(t, 0, 7, 9, 2, ar.darkened(0.15))
	_rect(t, 7, 4, 2, 5, ar)
	_rect(t, 5, 3, 6, 1, ar)
	_rect(t, 6, 2, 4, 1, ar)
	_rect(t, 7, 1, 2, 1, ar)
	t = Defs.T_BELT_R
	for y in TS:
		for x in TS:
			_p(t, x, y, image.get_pixel((Defs.T_BELT_L % N) * TS + 31 - x, (Defs.T_BELT_L / N) * TS + y))
	# Split: von unten nach oben, links und rechts
	t = Defs.T_BELT_SPLIT
	_box(t, 0, 0, 32, 32, bg)
	for q in [[0, 0], [15, 0], [0, 15], [15, 15]]:
		_px(t, q[0], q[1], rail)
	_rect(t, 6, 6, 4, 4, Color(0.25, 0.8, 0.95))
	_chev(t, 8, 1, 0, ar)
	_chev(t, 13, 8, 1, ar)
	_chev(t, 2, 8, 3, ar)
	_chev(t, 8, 12, 0, ar.darkened(0.3))
	# Merge: von unten, links und rechts zur Mitte, Ablauf nach oben
	t = Defs.T_BELT_MERGE
	_box(t, 0, 0, 32, 32, bg)
	for q in [[0, 0], [15, 0], [0, 15], [15, 15]]:
		_px(t, q[0], q[1], rail)
	_rect(t, 6, 6, 4, 4, Color(0.55, 0.9, 0.4))
	_chev(t, 8, 1, 0, ar)
	_chev(t, 3, 8, 1, ar.darkened(0.3))
	_chev(t, 12, 8, 3, ar.darkened(0.3))
	_chev(t, 8, 12, 0, ar.darkened(0.3))


static func _machine(t0: int, col: Color, kind: int) -> void:
	for part in 3:
		var t := t0 + part
		var base := col.lightened(0.08) if part == 2 else col
		_tile(t, base, 0.08, 0.3)
		for p in [[4, 4], [27, 4], [4, 27], [27, 27]]:
			_disc(t, p[0], p[1], 1.3, base.darkened(0.4))
	# Seite
	var s := t0
	_rect(s, 3, 5, 10, 6, col.darkened(0.22))
	match kind:
		0:  # Bohrer: Warnstreifen
			for y in range(22, 28):
				for x in range(2, 30):
					_p(s, x, y, Color(0.1, 0.1, 0.1) if ((x + y) / 4) % 2 == 0 else Color(0.98, 0.8, 0.1))
		1:  # Schmelzofen: Glut
			for x in range(4, 12, 2):
				_rect(s, x, 6, 1, 4, Color(1.0, 0.55, 0.1))
				_px(s, x, 7, Color(1.0, 0.85, 0.3))
		2:  # Konstruktor: Lüftungsschlitze
			for y in [6, 8]:
				_rect(s, 4, y, 8, 1, Color(0.1, 0.14, 0.2))
		3:  # Montageanlage: Anzeige
			_rect(s, 4, 6, 8, 4, Color(0.08, 0.1, 0.14))
			_rect(s, 5, 7, 2, 2, Color(0.3, 0.9, 0.5))
			_rect(s, 8, 7, 3, 1, Color(0.95, 0.75, 0.2))
		4:  # Kiste: Beschläge
			_rect(s, 0, 7, 16, 2, Color(0.25, 0.27, 0.32))
			_rect(s, 6, 6, 4, 4, Color(0.25, 0.8, 0.95))
		5:  # Zentrale: Emblem
			_disc(s, 15.5, 15.5, 7.0, Color(0.95, 0.97, 1.0))
			_gem(s, 16, 16, 4, Color(0.96, 0.65, 0.14))
		6:  # Verteiler
			_rect(s, 6, 6, 4, 4, Color(0.1, 0.12, 0.12))
	# Front (Ausgang)
	var f := t0 + 1
	_rect(f, 3, 4, 10, 9, Color(0.96, 0.72, 0.14))
	_rect(f, 4, 5, 8, 7, Color(0.06, 0.06, 0.08))
	for k in 3:
		_px(f, 7 - k, 7 + k, Color(0.96, 0.72, 0.14))
		_px(f, 8 + k, 7 + k, Color(0.96, 0.72, 0.14))
	# Oben (Richtungspfeil)
	var o := t0 + 2
	var ac := Color(1.0, 0.92, 0.55)
	_rect(o, 7, 4, 2, 9, ac)
	for k in 4:
		_rect(o, 7 - k, 3 + k, 2 + k * 2, 1, ac)


static func _ingot(t: int, c: Color) -> void:
	for y in range(5, 12):
		var ins := 2 if y < 7 else (1 if y < 9 else 0)
		for x in range(2 + ins, 14 - ins):
			var cc := c
			if y < 7:
				cc = c.lightened(0.3)
			elif y == 11:
				cc = c.darkened(0.35)
			elif x == 13 - ins:
				cc = c.darkened(0.2)
			_px(t, x, y, cc)


static func _items() -> void:
	_ingot(Defs.IRON_INGOT, Defs.COLORS[Defs.IRON_INGOT])
	_ingot(Defs.COPPER_INGOT, Defs.COLORS[Defs.COPPER_INGOT])
	_ingot(Defs.STEEL, Defs.COLORS[Defs.STEEL])
	# Kohle
	var t: int = Defs.COAL
	var c: Color = Defs.COLORS[Defs.COAL]
	_gem(t, 13, 17, 9, c.lightened(0.12))
	_gem(t, 20, 14, 7, c.lightened(0.05))
	# Platte
	t = Defs.IRON_PLATE
	c = Defs.COLORS[Defs.IRON_PLATE]
	_rect(t, 2, 4, 12, 9, c)
	_rect(t, 2, 4, 12, 1, c.lightened(0.35))
	_rect(t, 2, 12, 12, 1, c.darkened(0.35))
	for p in [[3, 6], [12, 6], [3, 10], [12, 10]]:
		_px(t, p[0], p[1], c.darkened(0.4))
	# Stange
	t = Defs.IRON_ROD
	c = Defs.COLORS[Defs.IRON_ROD]
	for i in 10:
		_px(t, 3 + i, 12 - i, c.lightened(0.3))
		_px(t, 4 + i, 12 - i, c)
		_px(t, 4 + i, 13 - i, c.darkened(0.3))
	# Draht
	t = Defs.WIRE
	c = Defs.COLORS[Defs.WIRE]
	for x in range(4, 28):
		var y := 14 + int(round(6.0 * sin(x * 0.65)))
		_box(t, x, y, 1, 2, c.lightened(0.2))
		_box(t, x, y + 2, 1, 2, c)
		_box(t, x, y + 4, 1, 1, c.darkened(0.3))
	# Schaltkreis
	t = Defs.CIRCUIT
	c = Defs.COLORS[Defs.CIRCUIT]
	_rect(t, 2, 3, 12, 10, c)
	_rect(t, 2, 12, 12, 1, c.darkened(0.35))
	_rect(t, 6, 6, 4, 4, Color(0.1, 0.1, 0.12))
	for p in [[3, 5], [4, 5], [5, 7], [10, 8], [11, 8], [12, 10], [8, 4], [8, 10], [8, 11]]:
		_px(t, p[0], p[1], Color(0.95, 0.8, 0.3))
	# Rahmen
	t = Defs.FRAME
	c = Defs.COLORS[Defs.FRAME]
	_rect(t, 2, 2, 12, 12, c)
	_rect(t, 4, 4, 8, 8, Color(0, 0, 0, 0))
	for i in range(4, 12):
		_px(t, i, i, c.lightened(0.2))
		_px(t, 15 - i, i, c.darkened(0.2))
	_rect(t, 2, 2, 12, 1, c.lightened(0.3))
	# Motor
	t = Defs.MOTOR
	c = Defs.COLORS[Defs.MOTOR]
	_rect(t, 2, 5, 10, 7, c)
	_rect(t, 2, 5, 10, 1, c.lightened(0.3))
	for x in [4, 6, 8, 10]:
		_rect(t, x, 6, 1, 5, c.darkened(0.3))
	_rect(t, 12, 7, 3, 2, Color(0.75, 0.75, 0.78))
	_rect(t, 3, 12, 8, 1, Color(0.2, 0.2, 0.24))
	# Raketenmodul: Rumpfsegment mit Fenster
	t = Defs.ROCKET_PART
	c = Defs.COLORS[Defs.ROCKET_PART]
	_rect(t, 3, 3, 10, 10, c)
	_rect(t, 3, 3, 2, 10, c.lightened(0.4))
	_rect(t, 11, 3, 2, 10, c.darkened(0.25))
	_rect(t, 3, 3, 10, 1, Color(0.96, 0.65, 0.14))
	_rect(t, 3, 12, 10, 1, Color(0.96, 0.65, 0.14))
	_disc(t, 15.5, 15.5, 5.0, Color(0.15, 0.2, 0.3))
	_disc(t, 15.5, 15.5, 3.5, Color(0.35, 0.8, 0.95))
	# Roherze: Gesteinsbrocken mit farbigen Einschlüssen
	for e in [[Defs.RAW_IRON, 1], [Defs.RAW_COPPER, 2]]:
		t = e[0]
		c = Defs.COLORS[t]
		var rock := Color(0.36, 0.4, 0.52)
		_disc(t, 14.0, 17.0, 9.5, rock.darkened(0.25))
		_disc(t, 13.5, 16.0, 8.5, rock)
		_disc(t, 21.0, 12.0, 5.5, rock.lightened(0.1))
		for q in [[10, 14, 2.6], [17, 20, 2.2], [21, 11, 2.4], [13, 21, 1.6], [16, 12, 1.5]]:
			_disc(t, q[0] + e[1], q[1], q[2], c)
			_disc(t, q[0] + e[1] - 0.6, q[1] - 0.6, q[2] * 0.45, c.lightened(0.45))
	# Rakete (Symbol)
	t = Defs.T_ROCKET
	var rc := Color(0.92, 0.93, 0.96)
	for y in range(1, 12):
		var w := 1 if y < 2 else (2 if y < 4 else 3)
		_rect(t, 8 - w, y, w * 2, 1, Color(0.9, 0.3, 0.2) if y < 4 else rc)
		_px(t, 8 + w - 1, y, (Color(0.9, 0.3, 0.2) if y < 4 else rc).darkened(0.25))
	_rect(t, 7, 5, 2, 2, Color(0.35, 0.8, 0.95))
	for k in 3:
		_rect(t, 4 - k + 1, 9 + k, 1, 3, Color(0.9, 0.3, 0.2))
		_rect(t, 10 + k, 9 + k, 1, 3, Color(0.9, 0.3, 0.2))
	_rect(t, 7, 12, 2, 1, Color(0.3, 0.3, 0.35))
	_rect(t, 7, 13, 2, 2, Color(1.0, 0.7, 0.15))
	_px(t, 7, 15, Color(1.0, 0.9, 0.4))
