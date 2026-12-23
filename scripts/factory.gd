class_name Factory
extends Node3D
## Simuliert alle Fabrikblöcke und zeichnet Items auf Bändern (ein MultiMesh für alles).

const BELT_SPEED := 2.5  # Felder pro Sekunde
const MINER_TIME := 1.5
const OUT_CAP := 20
const CHEST_CAP := 400
const MAX_VIS := 1500
const ITEM_Y := 0.4

var game
var machines := {}  # Vector3i (Anker) -> Machine
var parts := {}  # Vector3i (weitere Zellen großer Gebäude) -> Anker
var mm: MultiMesh
var _t := 0.0


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.28
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	box.material = mat
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = MAX_VIS
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.custom_aabb = AABB(Vector3(-1e5, -100, -1e5), Vector3(2e5, 400, 2e5))
	add_child(mmi)


func add_machine(type: int, pos: Vector3i, dir: int) -> Machine:
	var m := Machine.new()
	m.type = type
	m.pos = pos
	m.dir = dir
	machines[pos] = m
	_register(m)
	if type == Defs.MINER:
		refresh_miner(m)
	refresh_belts(pos)
	return m


func _register(m: Machine) -> void:
	if Defs.big[m.type] == 1:
		for c in Defs.cells(m.type, m.pos):
			if c != m.pos:
				parts[c] = m.pos


## Maschine an dieser Zelle (auch wenn es nur ein Gebäudeteil ist).
func at(cell: Vector3i) -> Machine:
	var m: Machine = machines.get(cell)
	if m == null and parts.has(cell):
		m = machines.get(parts[cell])
	return m


## Entfernt die Maschine und gibt ihren Inhalt als {Item: Anzahl} zurück.
func remove_machine(pos: Vector3i) -> Dictionary:
	var m: Machine = machines.get(pos)
	if m == null:
		return {}
	machines.erase(pos)
	if Defs.big[m.type] == 1:
		for c in Defs.cells(m.type, pos):
			parts.erase(c)
	refresh_belts(pos)
	return contents(m, true)


func contents(m: Machine, clear: bool) -> Dictionary:
	var c := {}
	for k in m.inp:
		c[k] = c.get(k, 0) + m.inp[k]
	for k in m.store:
		c[k] = c.get(k, 0) + m.store[k]
	if m.out_n > 0:
		c[m.out_item] = c.get(m.out_item, 0) + m.out_n
	if m.item != 0:
		c[m.item] = c.get(m.item, 0) + 1
	if clear:
		m.inp.clear()
		m.store.clear()
		m.out_n = 0
		m.item = 0
	return c


## Ein Bohrer fördert, was unter seiner Grundfläche als Quelle liegt.
func refresh_miner(m: Machine) -> void:
	m.ore = 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var below: int = game.world.get_block(m.pos.x + dx, m.pos.y - 1, m.pos.z + dz)
			if Defs.MINEABLE.has(below):
				m.ore = Defs.MINEABLE[below]
				if dx == 0 and dz == 0:
					return


func on_block_changed(_p: Vector3i) -> void:
	pass


# ---------- Förderbänder: Nachbarn, Kurven, Split/Merge ----------

## Zelle, in die diese Maschine in Richtung d ausgibt.
func out_cell(m: Machine, d: int) -> Vector3i:
	return m.pos + Defs.DIRV[d] * (2 if Defs.big[m.type] == 1 else 1)


## Liefert die Maschine `src` in die Spalte von `cell` (eine Stufe hoch/runter zählt mit)?
func _feeds(src: Machine, cell: Vector3i) -> bool:
	if src.type == Defs.HUB:
		return false
	var dirs: Array = [src.dir]
	if src.type == Defs.BELT and src.mode == Defs.BELT_SPLIT:
		dirs = [src.dir, (src.dir + 1) & 3, (src.dir + 3) & 3]
	for d: int in dirs:
		var o := out_cell(src, d)
		if o.x == cell.x and o.z == cell.z and absi(o.y - cell.y) <= 1:
			return true
	return false


func _feeder(b: Machine, side: int) -> Machine:
	var c: Vector3i = b.pos + Defs.DIRV[side]
	for dy in [0, 1, -1]:
		var m := at(c + Vector3i(0, dy, 0))
		if m != null and m != b and _feeds(m, b.pos):
			return m
	return null


## Form eines Bands aus seinen Zuläufen bestimmen und, falls geändert, neu zeichnen lassen.
func _reshape(b: Machine) -> void:
	var back := _feeder(b, (b.dir + 2) & 3) != null
	var left := _feeder(b, (b.dir + 3) & 3) != null
	var right := _feeder(b, (b.dir + 1) & 3) != null
	var sh := 0
	if not back and left != right:
		sh = 1 if left else 2
	b.shape = sh
	var bits := b.dir | (sh << 2) | (b.mode << 4)
	if game.world.get_meta_bits(b.pos) != bits:
		game.world.set_block(b.pos, Defs.BELT, bits)


## Bänder an und um diese Zelle an ihre Nachbarn anpassen.
func refresh_belts(pos: Vector3i) -> void:
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if absi(dx) + absi(dz) > 3:
				continue
			for dy in range(-1, 2):
				var m: Machine = machines.get(pos + Vector3i(dx, dy, dz))
				if m != null and m.type == Defs.BELT:
					_reshape(m)


func set_belt_mode(m: Machine, mode: int) -> void:
	m.mode = mode
	m.rr = 0
	refresh_belts(m.pos)
	_reshape(m)


func turn_belt(m: Machine) -> void:
	m.dir = (m.dir + 1) & 3
	refresh_belts(m.pos)
	_reshape(m)


func recipes_for(type: int) -> Array[int]:
	var r: Array[int] = []
	for i in Defs.RECIPES.size():
		if Defs.RECIPES[i]["m"] == type:
			r.append(i)
	return r


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_t += dt
	for m: Machine in machines.values():
		match m.type:
			Defs.BELT:
				if m.item != 0:
					if m.item_p < 1.0:
						m.item_p = minf(1.0, m.item_p + dt * BELT_SPEED)
					elif m.mode == Defs.BELT_SPLIT:
						for k in 3:
							var slot := (m.rr + k) % 3
							var sd: int = (m.dir + [0, 1, 3][slot]) & 3
							if _push(m, sd, m.item):
								m.item = 0
								m.rr = (slot + 1) % 3
								m.out_d = sd
								break
					elif _push(m, m.dir, m.item):
						m.item = 0
			Defs.SPLITTER:
				if m.item != 0:
					if m.item_p < 1.0:
						m.item_p = minf(1.0, m.item_p + dt * BELT_SPEED)
					else:
						for k in 3:
							var slot := (m.rr + k) % 3
							var d: int = (m.dir + [0, 1, 3][slot]) & 3
							if _push(m, d, m.item):
								m.item = 0
								m.rr = (slot + 1) % 3
								break
			Defs.MINER:
				if m.ore != 0 and m.out_n < OUT_CAP:
					m.prog += dt
					m.working = true
					if m.prog >= MINER_TIME:
						m.prog = 0.0
						m.out_item = m.ore
						m.out_n += 1
				else:
					m.working = false
				_try_output(m, dt)
			Defs.SMELTER, Defs.CONSTRUCTOR, Defs.ASSEMBLER:
				if m.recipe >= 0:
					var r: Dictionary = Defs.RECIPES[m.recipe]
					if not m.working:
						if (m.out_n == 0 or m.out_item == r["out"]) and m.out_n + r["n"] <= OUT_CAP and _has_inputs(m, r):
							for k in r["in"]:
								m.inp[k] -= r["in"][k]
							m.working = true
							m.prog = 0.0
					if m.working:
						m.prog += dt
						if m.prog >= r["t"]:
							m.working = false
							m.prog = 0.0
							m.out_item = r["out"]
							m.out_n += r["n"]
				_try_output(m, dt)
			Defs.CHEST:
				m.cd -= dt
				if m.cd <= 0.0 and not m.store.is_empty():
					var it: int = m.store.keys()[0]
					if _push(m, m.dir, it):
						m.store[it] -= 1
						if m.store[it] <= 0:
							m.store.erase(it)
						m.cd = 0.4
	_render()


func _has_inputs(m: Machine, r: Dictionary) -> bool:
	for k in r["in"]:
		if m.inp.get(k, 0) < r["in"][k]:
			return false
	return true


func _try_output(m: Machine, dt: float) -> void:
	m.cd -= dt
	if m.out_n > 0 and m.cd <= 0.0:
		if _push(m, m.dir, m.out_item):
			m.out_n -= 1
			m.cd = 0.4


## Übergibt ein Item an die Zelle vor der Maschine (auch eine Stufe höher oder tiefer).
func _push(m: Machine, d: int, item: int) -> bool:
	var front := out_cell(m, d)
	for dy in [0, 1, -1]:
		var t := at(front + Vector3i(0, dy, 0))
		if t == null or t == m:
			continue
		if t.type == Defs.BELT or t.type == Defs.SPLITTER:
			if t.dir == ((d + 2) & 3):
				continue  # frontal gegeneinander
			# Band auf Band: nur über den Zulauf des Zielbands – außer es steht auf „Merge“
			if m.type == Defs.BELT and t.mode != Defs.BELT_MERGE:
				var want: int = [(t.dir + 2) & 3, (t.dir + 3) & 3, (t.dir + 1) & 3][t.shape]
				if d != ((want + 2) & 3):
					continue
		if accept(t, item, Vector3(front - Defs.DIRV[d]) + Vector3(0.5, ITEM_Y, 0.5)):
			return true
	return false


func accept(t: Machine, item: int, from: Vector3) -> bool:
	match t.type:
		Defs.BELT, Defs.SPLITTER:
			if t.item != 0:
				return false
			t.item = item
			t.item_p = 0.0
			t.item_from = from
			return true
		Defs.SMELTER, Defs.CONSTRUCTOR, Defs.ASSEMBLER:
			if t.recipe < 0:
				for i in recipes_for(t.type):
					if Defs.RECIPES[i]["in"].has(item):
						t.recipe = i
						break
				if t.recipe < 0:
					return false
			var r: Dictionary = Defs.RECIPES[t.recipe]
			if not r["in"].has(item):
				return false
			var have: int = t.inp.get(item, 0)
			if have >= r["in"][item] * 3:
				return false
			t.inp[item] = have + 1
			return true
		Defs.CHEST:
			var total := 0
			for k in t.store:
				total += t.store[k]
			if total >= CHEST_CAP:
				return false
			t.store[item] = t.store.get(item, 0) + 1
			return true
		Defs.HUB:
			return game.hub_deliver(item)
	return false


func set_recipe(m: Machine, i: int) -> void:
	if m.recipe == i:
		return
	var c := contents(m, true)
	for k in c:
		game.add_item(k, c[k])
	m.recipe = i
	m.working = false
	m.prog = 0.0


func insert_from_inventory(m: Machine) -> void:
	if m.recipe < 0:
		return
	var r: Dictionary = Defs.RECIPES[m.recipe]
	for k in r["in"]:
		var room: int = r["in"][k] * 3 - m.inp.get(k, 0)
		var n: int = mini(room, game.count(k))
		if n > 0 and game.take_item(k, n):
			m.inp[k] = m.inp.get(k, 0) + n


func take_all(m: Machine) -> void:
	if m.out_n > 0:
		game.add_item(m.out_item, m.out_n)
		m.out_n = 0
	for k in m.store:
		game.add_item(k, m.store[k])
	m.store.clear()


func _render() -> void:
	var n := 0
	var pp: Vector3 = game.player.position
	for m: Machine in machines.values():
		if n >= MAX_VIS:
			break
		var c := Vector3(m.pos) + Vector3(0.5, ITEM_Y, 0.5)
		if absf(c.x - pp.x) > 56.0 or absf(c.z - pp.z) > 56.0:
			continue
		if m.type == Defs.BELT or m.type == Defs.SPLITTER:
			if m.item == 0:
				continue
			var edge := (m.item_from + c) * 0.5
			var p: Vector3
			if m.item_p < 0.5:
				p = edge.lerp(c, m.item_p * 2.0)
			else:
				p = c.lerp(c + Vector3(Defs.DIRV[m.out_d if m.mode == Defs.BELT_SPLIT else m.dir]) * 0.5, (m.item_p - 0.5) * 2.0)
			mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, p))
			mm.set_instance_color(n, Defs.COLORS[m.item])
			n += 1
		else:
			# Schwebende Anzeige: was die Maschine herstellt (dreht sich, wenn sie arbeitet)
			var show := 0
			if m.type == Defs.MINER:
				show = m.ore
			elif m.recipe >= 0:
				show = Defs.RECIPES[m.recipe]["out"]
			if show == 0:
				continue
			var ang := _t * 2.5 if m.working else 0.6
			var bob := sin(_t * 3.0 + m.pos.x) * 0.08 if m.working else 0.0
			var b := Basis(Vector3.UP, ang).scaled(Vector3.ONE * 1.7)
			mm.set_instance_transform(n, Transform3D(b, Vector3(m.pos) + Vector3(0.5, 3.6 + bob, 0.5)))
			mm.set_instance_color(n, Defs.COLORS[show])
			n += 1
	mm.visible_instance_count = n


func to_json() -> Array:
	var a := []
	for m: Machine in machines.values():
		a.append(m.to_dict())
	return a


func from_json(a: Array) -> void:
	machines.clear()
	parts.clear()
	for d in a:
		var m := Machine.from_dict(d)
		machines[m.pos] = m
		_register(m)
