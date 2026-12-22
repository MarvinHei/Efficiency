class_name Atlas
## Erzeugt den Textur-Atlas (8x8 Kacheln à 32 px) vollständig per Code – keine externen Grafikdateien.
## Stil: glatte, flächige Kacheln mit klarer Kante und geometrischen Details (kein Pixelrauschen).

const TS := 32
const N := 8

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


static func _terrain() -> void:
	var dust: Color = Defs.COLORS[Defs.GRASS]
	var rego: Color = Defs.COLORS[Defs.DIRT]
	var rock: Color = Defs.COLORS[Defs.STONE]
	# Mondstaub mit kleinen Einschlagkratern
	var t := Defs.T_GRASS_TOP
	_tile(t, dust, 0.0, 0.06)
	for d in [[11.0, 12.0, 4.5], [23.0, 23.0, 2.5]]:
		_disc(t, d[0], d[1], d[2], dust.darkened(0.18))
		_disc(t, d[0] + 0.7, d[1] + 0.7, d[2] - 1.0, dust.darkened(0.06))
	# Regolith: Gesteinsschichten, an der Oberfläche mit Staubkante
	_strata(Defs.T_DIRT, rego)
	_strata(Defs.T_GRASS_SIDE, rego)
	_box(Defs.T_GRASS_SIDE, 0, 0, 32, 4, dust)
	_box(Defs.T_GRASS_SIDE, 0, 4, 32, 1, dust.darkened(0.3))
	_stone(Defs.T_STONE, rock)
	# Quarzsand mit Glitzern
	var sand: Color = Defs.COLORS[Defs.SAND]
	_tile(Defs.T_SAND, sand, 0.03, 0.08)
	for d in [[8, 9], [21, 13], [14, 23], [25, 25]]:
		_gem(Defs.T_SAND, d[0], d[1], 2, Color.WHITE)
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
	# Erze: Kristalle im Basalt
	for o in [[Defs.T_IRON_ORE, Defs.IRON_ORE], [Defs.T_COPPER_ORE, Defs.COPPER_ORE], [Defs.T_COAL_ORE, Defs.COAL_ORE]]:
		_stone(o[0], rock)
		var oc: Color = Defs.COLORS[o[1]]
		for g in [[9, 10, 5], [22, 15, 6], [12, 23, 4]]:
			if o[1] == Defs.COAL_ORE:
				_gem(o[0], g[0], g[1], g[2] + 1, rock.lightened(0.35))
			_gem(o[0], g[0], g[1], g[2], oc)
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
	# Urgestein
	var bed: Color = Defs.COLORS[Defs.BEDROCK]
	_tile(Defs.T_BEDROCK, bed, 0.0, 0.3)
	_gem(Defs.T_BEDROCK, 11, 12, 6, bed.lightened(0.1))
	_gem(Defs.T_BEDROCK, 22, 21, 5, bed.lightened(0.1))


static func _strata(t: int, c: Color) -> void:
	_tile(t, c)
	for y0 in [11, 21]:
		for x in range(2, 30):
			var y: int = y0 + int(round(sin(x * 0.35 + y0) * 1.6))
			_p(t, x, y, c.darkened(0.16))
			_p(t, x, y + 1, c.lightened(0.08))


static func _stone(t: int, c: Color) -> void:
	_tile(t, c, 0.04, 0.1)
	for y in range(2, 30):
		for x in range(2, 30):
			if x + y < 24:
				_p(t, x, y, c.lightened(0.07))
			elif x + y == 24:
				_p(t, x, y, c.lightened(0.16))
			elif x - y > 12:
				_p(t, x, y, c.darkened(0.06))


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
