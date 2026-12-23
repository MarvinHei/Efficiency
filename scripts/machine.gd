class_name Machine
extends RefCounted
## Zustand eines Fabrikblocks (Förderband, Bohrer, Maschine, Kiste, Zentrale, Verteiler).

var type := 0
var pos := Vector3i.ZERO
var dir := 0
var recipe := -1
var inp := {}  # Item -> Anzahl (Eingangspuffer)
var out_item := 0
var out_n := 0
var prog := 0.0
var working := false
var cd := 0.0
# Band / Verteiler: ein Item unterwegs
var item := 0
var item_p := 0.0
var item_from := Vector3.ZERO
var rr := 0
var out_d := 0  # Split: zuletzt bediente Richtung (nur für die Anzeige)
var mode := 0  # Förderband: 0 normal, 1 Split, 2 Merge
var shape := 0  # Förderband: 0 gerade, 1 Zulauf von links, 2 von rechts
var ore := 0  # Bohrer: gefördertes Item
var store := {}  # Kiste


func to_dict() -> Dictionary:
	var d := {"t": type, "p": [pos.x, pos.y, pos.z], "d": dir}
	if recipe >= 0:
		d["r"] = recipe
	if not inp.is_empty():
		d["inp"] = _sd(inp)
	if out_n > 0:
		d["oi"] = out_item
		d["on"] = out_n
	if item != 0:
		d["it"] = item
	if ore != 0:
		d["ore"] = ore
	if mode != 0:
		d["mo"] = mode
	if shape != 0:
		d["sh"] = shape
	if not store.is_empty():
		d["st"] = _sd(store)
	return d


static func from_dict(d: Dictionary) -> Machine:
	var m := Machine.new()
	m.type = int(d["t"])
	m.pos = Vector3i(int(d["p"][0]), int(d["p"][1]), int(d["p"][2]))
	m.dir = int(d["d"])
	m.recipe = int(d.get("r", -1))
	m.inp = _ld(d.get("inp", {}))
	m.out_item = int(d.get("oi", 0))
	m.out_n = int(d.get("on", 0))
	m.item = int(d.get("it", 0))
	m.item_p = 1.0
	m.item_from = Vector3(m.pos) + Vector3(0.5, 0.4, 0.5)
	m.ore = int(d.get("ore", 0))
	m.mode = int(d.get("mo", 0))
	m.shape = int(d.get("sh", 0))
	m.store = _ld(d.get("st", {}))
	return m


static func _sd(d: Dictionary) -> Dictionary:
	var o := {}
	for k in d:
		o[str(k)] = d[k]
	return o


static func _ld(d: Dictionary) -> Dictionary:
	var o := {}
	for k in d:
		o[int(k)] = int(d[k])
	return o
