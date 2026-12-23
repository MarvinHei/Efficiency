class_name Defs
## Zentrale Spieldaten: Blöcke, Items, Rezepte, Meilensteine.

const CS := 16
const CH := 64

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const LOG := 5
const LEAVES := 6
const PLANKS := 7
const IRON_ORE := 8
const COPPER_ORE := 9
const COAL_ORE := 10
const GLASS := 11
const CONCRETE := 12
const BEDROCK := 13
const RUST := 14
const ICE := 15
const OBSIDIAN := 16
const MAGMA := 17
const AMETHYST := 18
const MOSS := 19
# Fabrikblöcke (>= 20), Maschinen mit Bedienfeld (>= 21)
const BELT := 20
const MINER := 21
const SMELTER := 22
const CONSTRUCTOR := 23
const ASSEMBLER := 24
const CHEST := 25
const HUB := 26
const SPLITTER := 27
const PART := 29  # unsichtbarer Platzhalter: weitere Zellen eines 3x3x3-Gebäudes
const ROCKET := 28  # wird nicht als Block gesetzt: das Aufstellen startet den Abflug
# Reine Items (nicht platzierbar, >= 40). Die Item-ID ist zugleich die Atlas-Kachel.
const IRON_INGOT := 40
const COPPER_INGOT := 41
const COAL := 42
const IRON_PLATE := 43
const IRON_ROD := 44
const WIRE := 45
const CIRCUIT := 46
const STEEL := 47
const FRAME := 48
const MOTOR := 49
const ROCKET_PART := 50
const RAW_IRON := 51
const RAW_COPPER := 52

## So viele Raketenmodule kostet die Rakete.
const ROCKET_NEED := 20

# Richtungen: 0 Nord (-Z), 1 Ost (+X), 2 Süd (+Z), 3 West (-X)
const DIRV: Array[Vector3i] = [Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0)]

# Atlas-Kacheln
const T_GRASS_TOP := 0
const T_GRASS_SIDE := 1
const T_DIRT := 2
const T_STONE := 3
const T_SAND := 4
const T_LOG_SIDE := 5
const T_LOG_TOP := 6
const T_LEAVES := 7
const T_PLANKS := 8
const T_IRON_ORE := 9
const T_COPPER_ORE := 10
const T_COAL_ORE := 11
const T_GLASS := 12
const T_CONCRETE := 13
const T_BEDROCK := 14
const T_BELT_TOP := 15
const T_BELT_SIDE := 16
const T_MACHINE := 17  # je Maschine 3 Kacheln: Seite, Front, Oben
const T_WHITE := 38
const T_ROCKET := 39
const T_BELT_L := 55  # Kurve: Zulauf von links
const T_BELT_R := 56
const T_BELT_SPLIT := 57
const T_BELT_MERGE := 58
const T_PLAIN := 152  # je Maschine eine schlichte Wandplatte
# Förderband-Modi
const BELT_NORMAL := 0
const BELT_SPLIT := 1
const BELT_MERGE := 2
# Nur als Variantenkacheln vorhanden (VAR_BASE + Kachel * 4 + Variante)
const X_RUST := 15
const X_ICE := 16
const X_OBSIDIAN := 17
const X_MAGMA := 18
const X_AME_SIDE := 19
const X_AME_TOP := 20
const X_MOSS := 21
const VAR_BASE := 64  # je Geländekachel 4 Varianten: VAR_BASE + Kachel * 4 + Variante
const ICON_BASE := 200  # eingefärbte Symbole für Blöcke mit Farbübergang

const NAMES := {
	GRASS: "Mondstaub", DIRT: "Regolith", STONE: "Basalt", SAND: "Quarzsand", LOG: "Kristall", LEAVES: "Leuchtkristall",
	PLANKS: "Verbundplatte", IRON_ORE: "Eisenquelle", COPPER_ORE: "Kupferquelle", COAL_ORE: "Kohlenstoffquelle",
	RAW_IRON: "Eisenerz", RAW_COPPER: "Kupfererz", PART: "Gebäude",
	GLASS: "Glas", CONCRETE: "Beton", BEDROCK: "Urgestein",
	RUST: "Rostsand", ICE: "Eis", OBSIDIAN: "Obsidian", MAGMA: "Magmagestein", AMETHYST: "Amethyst", MOSS: "Leuchtmoos",
	ROCKET: "Rakete", ROCKET_PART: "Raketenmodul",
	BELT: "Förderband", MINER: "Bohrer", SMELTER: "Schmelzofen", CONSTRUCTOR: "Konstruktor",
	ASSEMBLER: "Montageanlage", CHEST: "Lagercontainer", HUB: "Zentrale", SPLITTER: "Verteiler",
	IRON_INGOT: "Eisenbarren", COPPER_INGOT: "Kupferbarren", COAL: "Kohlenstoff",
	IRON_PLATE: "Eisenplatte", IRON_ROD: "Eisenstange", WIRE: "Draht", CIRCUIT: "Schaltkreis",
	STEEL: "Stahlbarren", FRAME: "Rahmen", MOTOR: "Motor",
}

const COLORS := {
	GRASS: Color(0.66, 0.62, 0.76), DIRT: Color(0.42, 0.38, 0.52), STONE: Color(0.32, 0.36, 0.48),
	SAND: Color(0.8, 0.92, 0.96), LOG: Color(0.22, 0.78, 0.86), LEAVES: Color(1.0, 0.5, 0.9),
	PLANKS: Color(0.8, 0.83, 0.88), IRON_ORE: Color(0.92, 0.4, 0.32), COPPER_ORE: Color(0.98, 0.68, 0.2),
	COAL_ORE: Color(0.08, 0.08, 0.12), GLASS: Color(0.75, 0.9, 0.95), CONCRETE: Color(0.84, 0.85, 0.86),
	BEDROCK: Color(0.13, 0.11, 0.2),
	RUST: Color(0.74, 0.4, 0.3), ICE: Color(0.72, 0.9, 1.0), OBSIDIAN: Color(0.17, 0.14, 0.24),
	MAGMA: Color(1.0, 0.5, 0.12), AMETHYST: Color(0.66, 0.4, 0.95), MOSS: Color(0.25, 0.74, 0.62),
	RAW_IRON: Color(0.86, 0.42, 0.34), RAW_COPPER: Color(0.95, 0.66, 0.24),
	ROCKET: Color(0.92, 0.93, 0.96), ROCKET_PART: Color(0.9, 0.9, 0.95),
	BELT: Color(0.25, 0.26, 0.3), MINER: Color(0.85, 0.62, 0.15), SMELTER: Color(0.6, 0.27, 0.2),
	CONSTRUCTOR: Color(0.3, 0.45, 0.68), ASSEMBLER: Color(0.48, 0.36, 0.68), CHEST: Color(0.62, 0.66, 0.72),
	HUB: Color(0.2, 0.58, 0.78), SPLITTER: Color(0.33, 0.6, 0.42),
	IRON_INGOT: Color(0.78, 0.78, 0.8), COPPER_INGOT: Color(0.9, 0.52, 0.25), COAL: Color(0.13, 0.13, 0.15),
	IRON_PLATE: Color(0.66, 0.68, 0.72), IRON_ROD: Color(0.6, 0.62, 0.66), WIRE: Color(0.95, 0.6, 0.2),
	CIRCUIT: Color(0.2, 0.62, 0.3), STEEL: Color(0.45, 0.52, 0.62), FRAME: Color(0.4, 0.44, 0.5),
	MOTOR: Color(0.3, 0.4, 0.75),
}

# Abbauzeit von Hand in Sekunden (< 0: unzerstörbar)
const HARDNESS := {
	GRASS: 0.45, DIRT: 0.45, STONE: 1.0, SAND: 0.35, LOG: 0.8, LEAVES: 0.5, PLANKS: 0.6,
	IRON_ORE: -1.0, COPPER_ORE: -1.0, COAL_ORE: -1.0, GLASS: 0.3, CONCRETE: 1.2, BEDROCK: -1.0,
	RUST: 0.4, ICE: 0.6, OBSIDIAN: 1.4, MAGMA: 1.2, AMETHYST: 0.8, MOSS: 0.45,
	BELT: 0.25, MINER: 0.5, SMELTER: 0.5, CONSTRUCTOR: 0.5, ASSEMBLER: 0.5, CHEST: 0.5, HUB: -1.0, SPLITTER: 0.4,
}

# Was man beim Abbau von Hand erhält (Standard: der Block selbst)
const DROPS := {BEDROCK: 0}

# Worauf ein Bohrer arbeiten kann -> gefördertes Item
const MINEABLE := {IRON_ORE: RAW_IRON, COPPER_ORE: RAW_COPPER, COAL_ORE: COAL}

const RECIPES := [
	{"m": SMELTER, "in": {RAW_IRON: 1}, "out": IRON_INGOT, "n": 1, "t": 2.0},
	{"m": SMELTER, "in": {RAW_COPPER: 1}, "out": COPPER_INGOT, "n": 1, "t": 2.0},
	{"m": SMELTER, "in": {SAND: 1}, "out": GLASS, "n": 1, "t": 2.0},
	{"m": CONSTRUCTOR, "in": {IRON_INGOT: 3}, "out": IRON_PLATE, "n": 2, "t": 3.0},
	{"m": CONSTRUCTOR, "in": {IRON_INGOT: 1}, "out": IRON_ROD, "n": 1, "t": 2.0},
	{"m": CONSTRUCTOR, "in": {COPPER_INGOT: 1}, "out": WIRE, "n": 2, "t": 2.0},
	{"m": CONSTRUCTOR, "in": {STONE: 2}, "out": CONCRETE, "n": 1, "t": 2.0},
	{"m": CONSTRUCTOR, "in": {LOG: 1}, "out": PLANKS, "n": 4, "t": 2.0},
	{"m": ASSEMBLER, "in": {IRON_PLATE: 2, WIRE: 4}, "out": CIRCUIT, "n": 1, "t": 4.0},
	{"m": ASSEMBLER, "in": {IRON_INGOT: 2, COAL: 1}, "out": STEEL, "n": 2, "t": 4.0},
	{"m": ASSEMBLER, "in": {STEEL: 2, IRON_ROD: 2}, "out": FRAME, "n": 1, "t": 5.0},
	{"m": ASSEMBLER, "in": {FRAME: 1, CIRCUIT: 2}, "out": MOTOR, "n": 1, "t": 6.0},
	{"m": ASSEMBLER, "in": {MOTOR: 1, STEEL: 2}, "out": ROCKET_PART, "n": 1, "t": 8.0},
]

# Herstellung von Hand im Menü. "tier": nötige Anzahl abgeschlossener Meilensteine.
const CRAFTS := [
	{"out": BELT, "n": 2, "cost": {IRON_INGOT: 1}, "tier": 0},
	{"out": MINER, "n": 1, "cost": {IRON_INGOT: 5, STONE: 5}, "tier": 0},
	{"out": SMELTER, "n": 1, "cost": {STONE: 10}, "tier": 0},
	{"out": PLANKS, "n": 4, "cost": {LOG: 1}, "tier": 0},
	{"out": CHEST, "n": 1, "cost": {PLANKS: 8}, "tier": 0},
	{"out": CONSTRUCTOR, "n": 1, "cost": {IRON_INGOT: 10, COPPER_INGOT: 5}, "tier": 1},
	{"out": ASSEMBLER, "n": 1, "cost": {IRON_PLATE: 10, WIRE: 10}, "tier": 2},
	{"out": ROCKET, "n": 1, "cost": {ROCKET_PART: ROCKET_NEED}, "tier": 4},
]

const MILESTONES := [
	{"name": "Erste Schmelze", "need": {IRON_INGOT: 10}, "reward": "Konstruktor freigeschaltet"},
	{"name": "Grundbauteile", "need": {IRON_PLATE: 20, WIRE: 20}, "reward": "Montageanlage freigeschaltet"},
	{"name": "Elektronik", "need": {CIRCUIT: 15, CONCRETE: 20}, "reward": "Stahl, Rahmen und Motoren warten"},
	{"name": "Schwerindustrie", "need": {STEEL: 20, FRAME: 10, MOTOR: 5}, "reward": "Raketenbau freigeschaltet"},
]

const STARTER_KIT := {MINER: 2, SMELTER: 1, BELT: 40, CHEST: 1}

# [oben, seite, unten, front] je Block-ID
static var tiles: Array = _mk_tiles()
static var opaque: PackedByteArray = _mk_flags([AIR, GLASS, BELT, PART, MINER, SMELTER, CONSTRUCTOR, ASSEMBLER, CHEST, HUB])
# Gebäude mit 3x3x3 Zellen (Anker = unten in der Mitte)
static var big: PackedByteArray = _mk_set([MINER, SMELTER, CONSTRUCTOR, ASSEMBLER, CHEST, HUB])
static var solid: PackedByteArray = _mk_flags([AIR, BELT])
# Blöcke, deren Farbe über die Eckpunkte in die Nachbarn übergeht
static var tinted: PackedByteArray = _mk_set([GRASS, DIRT, STONE, SAND, BEDROCK, RUST, ICE, OBSIDIAN, MOSS])
# Blöcke, die zur Mischfarbe an gemeinsamen Eckpunkten beitragen (Erze zählen als Basalt)
static var blend: PackedByteArray = _mk_set([GRASS, DIRT, STONE, SAND, BEDROCK, RUST, ICE, OBSIDIAN, MOSS, IRON_ORE, COPPER_ORE, COAL_ORE])
static var blend_col: Array[Color] = _mk_blend_col()


static func _mk_tiles() -> Array:
	var t := []
	for i in 32:
		t.append([T_STONE, T_STONE, T_STONE, T_STONE])
	t[GRASS] = [T_GRASS_TOP, T_GRASS_TOP, T_GRASS_TOP, T_GRASS_TOP]
	for p in [[DIRT, T_DIRT], [STONE, T_STONE], [SAND, T_SAND], [LEAVES, T_LEAVES], [PLANKS, T_PLANKS],
			[IRON_ORE, T_IRON_ORE], [COPPER_ORE, T_COPPER_ORE], [COAL_ORE, T_COAL_ORE], [GLASS, T_GLASS],
			[CONCRETE, T_CONCRETE], [BEDROCK, T_BEDROCK],
			[RUST, X_RUST], [ICE, X_ICE], [OBSIDIAN, X_OBSIDIAN], [MAGMA, X_MAGMA], [MOSS, X_MOSS]]:
		t[p[0]] = [p[1], p[1], p[1], p[1]]
	t[LOG] = [T_LOG_TOP, T_LOG_SIDE, T_LOG_TOP, T_LOG_SIDE]
	t[AMETHYST] = [X_AME_TOP, X_AME_SIDE, X_AME_TOP, X_AME_SIDE]
	t[BELT] = [T_BELT_TOP, T_BELT_SIDE, T_BELT_SIDE, T_BELT_SIDE]
	for k in 7:
		var b := T_MACHINE + k * 3
		t[MINER + k] = [b + 2, b, b, b + 1]
	return t


static func _mk_flags(off: Array) -> PackedByteArray:
	var f := PackedByteArray()
	f.resize(256)
	f.fill(1)
	for id in off:
		f[id] = 0
	return f


static func _mk_set(on: Array) -> PackedByteArray:
	var f := PackedByteArray()
	f.resize(256)
	for id in on:
		f[id] = 1
	return f


static func _mk_blend_col() -> Array[Color]:
	var a: Array[Color] = []
	for id in 32:
		var c: Color = COLORS.get(id, COLORS[STONE])
		if id == IRON_ORE or id == COPPER_ORE or id == COAL_ORE:
			c = COLORS[STONE]
		a.append(Color(minf(c.r / 0.88, 1.0), minf(c.g / 0.88, 1.0), minf(c.b / 0.88, 1.0)))
	return a


## Alle Zellen, die ein Block oder Gebäude mit Anker `a` belegt.
static func cells(id: int, a: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = [a]
	if id < 256 and big[id] == 1:
		for dy in 3:
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					if dx != 0 or dy != 0 or dz != 0:
						out.append(a + Vector3i(dx, dy, dz))
	return out


static func item_name(id: int) -> String:
	return NAMES.get(id, "?")


static func icon_tile(id: int) -> int:
	if id >= 40:
		return id
	if tinted[id] == 1:
		return ICON_BASE + id
	if id == BELT:
		return T_BELT_TOP
	if id == ROCKET:
		return T_ROCKET
	if id < 20:
		return VAR_BASE + tiles[id][1] * 4
	return tiles[id][1]


static func recipe_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	for k in r["in"]:
		parts.append("%d× %s" % [r["in"][k], item_name(k)])
	return "%s  →  %d× %s  (%ds)" % [" + ".join(parts), r["n"], item_name(r["out"]), int(r["t"])]


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d× %s" % [cost[k], item_name(k)])
	return ", ".join(parts)
