class_name Hud
extends CanvasLayer
## Oberfläche: Leiste, Touch-Buttons, Ziel-Anzeige, Menü (Inventar/Herstellen/Ziele/Welt), Maschinen-Dialog.

const ACCENT := Color(0.96, 0.65, 0.14)
const PANEL_BG := Color(0.08, 0.1, 0.13, 0.9)
const SLOT := 68.0
const GAP := 6.0
const TABS := ["Inventar", "Herstellen", "Ziele", "Welt"]


class Overlay extends Control:
	var hud: Hud

	func _draw() -> void:
		var g = hud.game
		if not g.ready_to_play or hud.modal_open():
			return
		var p: Player = g.player
		# Springen
		_circle(hud.c_jump, hud.R_JUMP, p.jump_id >= 0)
		var c := hud.c_jump
		draw_polyline(PackedVector2Array([c + Vector2(-18, 8), c + Vector2(0, -12), c + Vector2(18, 8)]), Color.WHITE, 6.0, true)
		# Drehen: Pfeil zeigt die Ausgaberichtung relativ zur Blickrichtung
		_circle(hud.c_rot, hud.R_ROT, false)
		var a: float = g.rot * PI * 0.5
		var tip := hud.c_rot + Vector2(0, -20).rotated(a)
		var tail := hud.c_rot + Vector2(0, 18).rotated(a)
		draw_line(tail, tip, ACCENT, 6.0, true)
		draw_colored_polygon(PackedVector2Array([
			hud.c_rot + Vector2(0, -28).rotated(a), hud.c_rot + Vector2(-13, -8).rotated(a), hud.c_rot + Vector2(13, -8).rotated(a)]), ACCENT)
		# Menü
		var r: Rect2 = hud.r_menu
		draw_style_box(hud.sb_slot, r)
		for i in 3:
			draw_rect(Rect2(r.position + Vector2(18, 20 + i * 12), Vector2(r.size.x - 36, 5)), Color.WHITE)
		# Joystick
		if p.joy_id >= 0:
			draw_circle(p.joy_origin, Player.JOY_R, Color(1, 1, 1, 0.1))
			draw_arc(p.joy_origin, Player.JOY_R, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0, true)
			draw_circle(p.joy_origin + p.joy_vec * Player.JOY_R, 30, Color(1, 1, 1, 0.4))
		# Gezogenes Bauteil unter dem Finger
		if p.place_id >= 0 and p.place_active and not p.place_painting:
			var ir := Rect2(p.place_pos + Vector2(-30, -78), Vector2(60, 60))
			draw_circle(ir.get_center(), 40, Color(0.08, 0.1, 0.13, 0.55))
			draw_texture_rect(Atlas.icon(p.place_item), ir, false)
		# Abbau-Fortschritt
		if p.look_state == 3 and p.mine_has:
			draw_arc(p.look_pos, 46, 0, TAU, 40, Color(0, 0, 0, 0.35), 9.0, true)
			draw_arc(p.look_pos, 46, -PI / 2, -PI / 2 + TAU * p.mine_prog, 40, ACCENT, 7.0, true)

	func _circle(c: Vector2, r: float, down: bool) -> void:
		draw_circle(c, r, Color(0.08, 0.1, 0.13, 0.75 if down else 0.5))
		draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.5), 2.5, true)


const R_JUMP := 50.0
const R_ROT := 40.0

var game
var root: Control
var overlay: Overlay
var slots: Array[Panel] = []
var c_jump := Vector2.ZERO
var c_rot := Vector2.ZERO
var r_menu := Rect2()
var sb_slot: StyleBoxFlat
var sb_slot_sel: StyleBoxFlat

var goal_panel: PanelContainer
var goal_label: Label
var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween

var modal: ColorRect
var modal_title: Label
var modal_tabs: HBoxContainer
var modal_scroll: ScrollContainer
var modal_body: VBoxContainer
var cur_tab := 0
var cur_machine: Machine
var _refresh_t := 0.0
var _rebuild_pending := false
var _confirm_new := false

var loading: ColorRect
var loading_bar: ProgressBar


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)

	sb_slot = _sb(Color(0.08, 0.1, 0.13, 0.7), 10, Color(1, 1, 1, 0.25), 2)
	sb_slot_sel = _sb(Color(0.16, 0.14, 0.08, 0.85), 10, ACCENT, 4)

	overlay = Overlay.new()
	overlay.hud = self
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)

	for i in game.HOTBAR_N:
		var s := Panel.new()
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.size = Vector2(SLOT, SLOT)
		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.position = Vector2(12, 8)
		icon.size = Vector2(44, 44)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(icon)
		var cnt := Label.new()
		cnt.name = "Count"
		cnt.add_theme_font_size_override("font_size", 17)
		cnt.add_theme_color_override("font_outline_color", Color.BLACK)
		cnt.add_theme_constant_override("outline_size", 5)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt.position = Vector2(0, 42)
		cnt.size = Vector2(SLOT - 6, 24)
		cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(cnt)
		root.add_child(s)
		slots.append(s)

	goal_panel = PanelContainer.new()
	goal_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_panel.position = Vector2(16, 16)
	goal_panel.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.1, 0.13, 0.7), 12, Color(1, 1, 1, 0.1), 1, 12))
	goal_label = Label.new()
	goal_label.add_theme_font_size_override("font_size", 18)
	goal_panel.add_child(goal_label)
	root.add_child(goal_panel)

	toast_panel = PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.1, 0.13, 0.88), 12, ACCENT, 2, 14))
	toast_label = Label.new()
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size = Vector2(520, 0)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)
	toast_panel.visible = false
	root.add_child(toast_panel)

	_build_modal()
	_build_loading()

	game.changed.connect(_on_changed)
	game.goal_changed.connect(_update_goal)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _sb(bg: Color, radius: int, border: Color, bw: int, margin: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_content_margin_all(margin)
	s.anti_aliasing = true
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_stylebox("panel", "PanelContainer", _sb(PANEL_BG, 16, Color(1, 1, 1, 0.1), 2, 18))
	t.set_stylebox("normal", "Button", _sb(Color(0.18, 0.21, 0.26), 10, Color(1, 1, 1, 0.12), 1, 10))
	t.set_stylebox("hover", "Button", _sb(Color(0.22, 0.25, 0.31), 10, Color(1, 1, 1, 0.2), 1, 10))
	t.set_stylebox("pressed", "Button", _sb(Color(0.5, 0.34, 0.08), 10, ACCENT, 2, 10))
	t.set_stylebox("disabled", "Button", _sb(Color(0.13, 0.14, 0.17), 10, Color(1, 1, 1, 0.05), 1, 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	t.set_stylebox("background", "ProgressBar", _sb(Color(0.15, 0.17, 0.2), 6, Color(0, 0, 0, 0), 0))
	t.set_stylebox("fill", "ProgressBar", _sb(ACCENT, 6, Color(0, 0, 0, 0), 0))
	return t


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	var n: int = game.HOTBAR_N
	var w := n * SLOT + (n - 1) * GAP
	var x0 := (s.x - w - SLOT - 12) * 0.5
	var y := s.y - SLOT - 14
	for i in n:
		slots[i].position = Vector2(x0 + i * (SLOT + GAP), y)
	r_menu = Rect2(x0 + w + 12, y, SLOT, SLOT)
	c_jump = Vector2(s.x - 100, s.y - 105)
	c_rot = Vector2(s.x - 100, s.y - 225)
	toast_panel.reset_size()
	toast_panel.position = Vector2((s.x - toast_panel.size.x) * 0.5, 70)


## Welcher Spiel-Button liegt an dieser Stelle? ("" = keiner)
func hit_button(pos: Vector2) -> String:
	if pos.distance_to(c_jump) <= R_JUMP + 8:
		return "jump"
	if pos.distance_to(c_rot) <= R_ROT + 8:
		return "rot"
	if r_menu.grow(4).has_point(pos):
		return "menu"
	for i in slots.size():
		if Rect2(slots[i].position, slots[i].size).grow(3).has_point(pos):
			return "slot%d" % i
	return ""


func modal_open() -> bool:
	return modal.visible or loading.visible


func _process(delta: float) -> void:
	overlay.queue_redraw()
	if not modal.visible:
		return
	# Neu aufbauen nur, wenn gerade kein Finger auf dem Bildschirm liegt – sonst gingen Tipps verloren.
	_refresh_t += delta / maxf(Engine.time_scale, 0.01)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	if cur_machine != null:
		if game.factory.machines.get(cur_machine.pos) != cur_machine:
			close_modal()
		elif _refresh_t > 0.4 or _rebuild_pending:
			_rebuild()
	elif _rebuild_pending and _refresh_t > 0.15:
		_rebuild()


func _on_changed() -> void:
	for i in slots.size():
		var id: int = game.hotbar[i]
		var icon: TextureRect = slots[i].get_node("Icon")
		var cnt: Label = slots[i].get_node("Count")
		icon.texture = Atlas.icon(id) if id != 0 else null
		cnt.text = str(game.count(id)) if id != 0 else ""
		slots[i].add_theme_stylebox_override("panel", sb_slot_sel if i == game.sel else sb_slot)
	_rebuild_pending = true
	_update_goal()


func _update_goal() -> void:
	_rebuild_pending = true
	if game.launched:
		goal_label.text = "Demo geschafft!\nBaue frei weiter."
	elif game.tier >= Defs.MILESTONES.size():
		if game.count(Defs.ROCKET) > 0:
			goal_label.text = "Endziel: Rakete\nWähle die Rakete in der Leiste\nund stelle sie im Freien auf."
		else:
			goal_label.text = "Endziel: Rakete bauen\nRaketenmodul  %d / %d\nDann im Menü unter „Herstellen“." % [
				game.count(Defs.ROCKET_PART), Defs.ROCKET_NEED]
	else:
		var ms: Dictionary = Defs.MILESTONES[game.tier]
		var t := "Ziel %d: %s" % [game.tier + 1, ms["name"]]
		for k in ms["need"]:
			t += "\n%s  %d / %d" % [Defs.item_name(k), game.delivered.get(k, 0), ms["need"][k]]
		if game.deliverable() > 0:
			t += "\nTeile im Inventar: Menü → Ziele"
		goal_label.text = t
	goal_panel.reset_size()


## Abgebautes fliegt als Symbol in die Leiste; das Feld federt kurz.
func fly_item(id: int, from: Vector2) -> void:
	var slot: int = game.hotbar.find(id)
	var target: Vector2 = r_menu.get_center() if slot < 0 else slots[slot].position + slots[slot].size * 0.5
	var t := TextureRect.new()
	t.texture = Atlas.icon(id)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size = Vector2(54, 54)
	t.pivot_offset = t.size * 0.5
	t.position = from - t.size * 0.5
	root.add_child(t)
	var tw := create_tween()
	tw.tween_property(t, "position", t.position + Vector2(0, -46), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(t, "position", target - t.size * 0.5, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(t, "scale", Vector2.ONE * 0.55, 0.3)
	tw.tween_callback(t.queue_free)
	if slot >= 0:
		var sp: Panel = slots[slot]
		sp.pivot_offset = sp.size * 0.5
		tw.tween_property(sp, "scale", Vector2.ONE * 1.18, 0.07)
		tw.tween_property(sp, "scale", Vector2.ONE, 0.12)


func toast(text: String, secs: float = 3.0) -> void:
	toast_label.text = text
	toast_panel.visible = true
	toast_panel.modulate.a = 1.0
	_layout.call_deferred()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(secs)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(func() -> void: toast_panel.visible = false)


# ---------- Ladebildschirm ----------

func _build_loading() -> void:
	loading = ColorRect.new()
	loading.color = Color(0.07, 0.09, 0.12)
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	cc.add_child(vb)
	var title := Label.new()
	title.text = "EFFICIENCY"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.text = "Welt wird erzeugt …"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	loading_bar = ProgressBar.new()
	loading_bar.custom_minimum_size = Vector2(420, 14)
	loading_bar.show_percentage = false
	loading_bar.max_value = 1.0
	vb.add_child(loading_bar)
	root.add_child(loading)


func set_loading(p: float) -> void:
	if p < 0.0:
		loading.visible = false
	else:
		loading_bar.value = p


# ---------- Dialoge ----------

func _build_modal() -> void:
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.45)
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.visible = false
	root.add_child(modal)
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + side, 150)
	for side in ["top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 40)
	modal.add_child(mc)
	var pc := PanelContainer.new()
	mc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size", 26)
	modal_title.add_theme_color_override("font_color", ACCENT)
	head.add_child(modal_title)
	modal_tabs = HBoxContainer.new()
	modal_tabs.add_theme_constant_override("separation", 6)
	modal_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(modal_tabs)
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(130, 52)
		b.pressed.connect(_set_tab.bind(i))
		modal_tabs.add_child(b)
	var close := Button.new()
	close.text = "Schließen"
	close.custom_minimum_size = Vector2(130, 52)
	close.pressed.connect(close_modal)
	head.add_child(close)
	modal_scroll = ScrollContainer.new()
	modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(modal_scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 10)
	modal_scroll.add_child(modal_body)


func open_menu(tab: int = -1) -> void:
	cur_machine = null
	if tab >= 0:
		cur_tab = tab
	_confirm_new = false
	modal_title.text = ""
	modal_title.visible = false
	modal_tabs.modulate.a = 1.0
	for b: Button in modal_tabs.get_children():
		b.visible = true
	modal.visible = true
	_rebuild()


func open_machine(m: Machine) -> void:
	cur_machine = m
	modal_title.text = Defs.item_name(m.type)
	modal_title.visible = true
	for b: Button in modal_tabs.get_children():
		b.visible = false
	modal.visible = true
	_refresh_t = 0.0
	_rebuild()


func close_modal() -> void:
	modal.visible = false
	cur_machine = null


func _set_tab(i: int) -> void:
	cur_tab = i
	_confirm_new = false
	_rebuild()


func _rebuild() -> void:
	_rebuild_pending = false
	_refresh_t = 0.0
	if not modal.visible:
		return
	var scroll := modal_scroll.scroll_vertical
	for c in modal_body.get_children():
		modal_body.remove_child(c)
		c.queue_free()
	if cur_machine != null:
		_build_machine(cur_machine)
	else:
		for i in TABS.size():
			(modal_tabs.get_child(i) as Button).set_pressed_no_signal(i == cur_tab)
		match cur_tab:
			0: _build_inventory()
			1: _build_craft()
			2: _build_goals()
			3: _build_world()
	modal_scroll.set_deferred("scroll_vertical", scroll)


func _label(text: String, size: int = 20, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_child(l)
	return l


func _icon(id: int, px: float = 44.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Atlas.icon(id)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Zeile: Icon, Text, optionaler Button rechts.
func _row(id: int, text: String, btn_text: String = "", cb: Callable = Callable(), enabled: bool = true) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	if id != 0:
		h.add_child(_icon(id))
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	if btn_text != "":
		var b := Button.new()
		b.text = btn_text
		b.custom_minimum_size = Vector2(200, 54)
		b.disabled = not enabled
		b.pressed.connect(cb)
		h.add_child(b)
	modal_body.add_child(h)
	return h


func _build_inventory() -> void:
	_label("Tippe auf einen Block oder ein Gebäude, um es in das gewählte Feld der Leiste zu legen. Von dort wischst du es zum Bauen auf die Fläche.", 17, Color(1, 1, 1, 0.6))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_child(grid)
	var ids: Array = game.inv.keys()
	ids.sort()
	for id: int in ids:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = id >= 40
		b.pressed.connect(game.assign_slot.bind(id))
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 10
		h.offset_right = -10
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(_icon(id, 40))
		var l := Label.new()
		l.text = "%s  ×%d" % [Defs.item_name(id), game.inv[id]]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
		if game.hotbar.has(id):
			var dot := ColorRect.new()
			dot.color = ACCENT
			dot.custom_minimum_size = Vector2(8, 8)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(dot)
		b.add_child(h)
		grid.add_child(b)
	if ids.is_empty():
		_label("Dein Inventar ist leer. Halte einen Block gedrückt, um ihn abzubauen.")


func _build_craft() -> void:
	_label("Stelle Gebäude aus Rohstoffen her. Neue Gebäude schaltest du über Meilensteine frei.", 17, Color(1, 1, 1, 0.6))
	for i in Defs.CRAFTS.size():
		var c: Dictionary = Defs.CRAFTS[i]
		var locked: bool = game.tier < c["tier"]
		var text := "%d× %s\n%s" % [c["n"], Defs.item_name(c["out"]), Defs.cost_text(c["cost"])]
		var btn := "Herstellen"
		if locked:
			btn = "Ab Ziel %d" % c["tier"]
			text = "%s\nGesperrt – schließe Ziel %d ab" % [Defs.item_name(c["out"]), c["tier"]]
		_row(c["out"], text, btn, game.craft.bind(i), game.can_craft(i))


func _build_goals() -> void:
	for i in Defs.MILESTONES.size():
		var ms: Dictionary = Defs.MILESTONES[i]
		var state := "erledigt" if i < game.tier else ("aktiv" if i == game.tier else "offen")
		_label("Ziel %d: %s  (%s)" % [i + 1, ms["name"], state], 22, ACCENT if i == game.tier else Color.WHITE)
		for k in ms["need"]:
			var have: int = ms["need"][k] if i < game.tier else (game.delivered.get(k, 0) if i == game.tier else 0)
			_row(k, "%s  %d / %d" % [Defs.item_name(k), have, ms["need"][k]])
		if i == game.tier:
			var n: int = game.deliverable()
			_row(0, "Belohnung: " + ms["reward"], "Abliefern (%d)" % n if n > 0 else "Abliefern", game.deliver_from_inventory, n > 0)
		else:
			_label("Belohnung: " + ms["reward"], 17, Color(1, 1, 1, 0.6))
	var fin: bool = game.tier >= Defs.MILESTONES.size()
	_label("Endziel: Rakete  (%s)" % ("erledigt" if game.launched else ("aktiv" if fin else "offen")), 22, ACCENT if fin and not game.launched else Color.WHITE)
	_row(Defs.ROCKET_PART, "%s  %d / %d" % [Defs.item_name(Defs.ROCKET_PART), mini(game.count(Defs.ROCKET_PART), Defs.ROCKET_NEED) if fin else 0, Defs.ROCKET_NEED])
	_label("Stelle Raketenmodule in der Montageanlage her (Motor + Stahl), baue daraus unter „Herstellen“ die Rakete und stelle sie auf.", 17, Color(1, 1, 1, 0.6))
	_label("So lieferst du ab: Teile aus den Maschinen nehmen und hier auf „Abliefern“ tippen – oder ein Förderband in die Zentrale führen. Die Zentrale legt alles, was gerade nicht gebraucht wird, in dein Inventar.", 17, Color(1, 1, 1, 0.6))


func _build_world() -> void:
	_label("Welt-Seed: %d" % game.seed)
	_label("Der Spielstand wird automatisch gespeichert.", 17, Color(1, 1, 1, 0.6))
	_label("Steuerung: links ziehen = laufen, rechts ziehen = umsehen, halten = abbauen, tippen = Maschine oder Förderband öffnen.", 17, Color(1, 1, 1, 0.6))
	_label("Bauen: Bauteil aus der Leiste auf die Fläche wischen und loslassen. Förderbänder: am Startpunkt kurz stillhalten, dann weiterwischen – so entsteht eine ganze Strecke samt Kurven. Der Pfeil-Button dreht die Ausgaberichtung.", 17, Color(1, 1, 1, 0.6))
	if game.has_music():
		_row(0, "Musik: Efficiency", "Musik aus" if game.music_on else "Musik an", func() -> void: game.set_music(not game.music_on))
	if _confirm_new:
		_row(0, "Wirklich neu beginnen? Die aktuelle Welt wird gelöscht und kann nicht wiederhergestellt werden.",
			"Ja, löschen", game.new_world)
	else:
		_row(0, "Neue Welt beginnen", "Neue Welt …", func() -> void:
			_confirm_new = true
			_rebuild.call_deferred())


func _build_machine(m: Machine) -> void:
	var f: Factory = game.factory
	match m.type:
		Defs.BELT:
			_label("Betriebsart", 17, Color(1, 1, 1, 0.6))
			var modes := [["Normal", "Befördert geradeaus. Kurven entstehen von selbst, wenn das Band seitlich gespeist wird."],
				["Split", "Verteilt abwechselnd nach vorne, links und rechts."],
				["Merge", "Nimmt Bänder von hinten und von beiden Seiten auf."]]
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			modal_body.add_child(hb)
			for i in 3:
				var b := Button.new()
				b.toggle_mode = true
				b.button_pressed = m.mode == i
				b.text = modes[i][0]
				b.custom_minimum_size = Vector2(0, 62)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(func() -> void:
					f.set_belt_mode(m, i)
					game.sfx(2)
					_rebuild.call_deferred())
				hb.add_child(b)
			_label(modes[m.mode][1])
			_row(0, "Laufrichtung: %s" % ["Norden", "Osten", "Süden", "Westen"][m.dir], "Drehen", func() -> void:
				f.turn_belt(m)
				game.sfx(2)
				_rebuild.call_deferred())
			_label("Halte das Band gedrückt, um es abzubauen.", 16, Color(1, 1, 1, 0.5))
			return
		Defs.MINER:
			if m.ore == 0:
				_label("Hier gibt es nichts zu fördern. Der Bohrer muss auf einer Erzquelle stehen (Eisen, Kupfer oder Kohlenstoff).", 20, Color(1, 0.6, 0.5))
			else:
				_row(m.ore, "Fördert %s (1 Stück alle %.1f s)" % [Defs.item_name(m.ore), Factory.MINER_TIME])
			_out_row(m)
		Defs.SMELTER, Defs.CONSTRUCTOR, Defs.ASSEMBLER:
			_label("Rezept", 17, Color(1, 1, 1, 0.6))
			for i in f.recipes_for(m.type):
				var r: Dictionary = Defs.RECIPES[i]
				var b := Button.new()
				b.toggle_mode = true
				b.button_pressed = i == m.recipe
				b.text = Defs.recipe_text(r)
				b.icon = Atlas.icon(r["out"])
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 36)
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.custom_minimum_size = Vector2(0, 54)
				b.pressed.connect(func() -> void:
					f.set_recipe(m, i)
					_rebuild.call_deferred())
				modal_body.add_child(b)
			if m.recipe >= 0:
				var r: Dictionary = Defs.RECIPES[m.recipe]
				var first := true
				for k in r["in"]:
					_row(k, "Eingang: %s  %d / %d" % [Defs.item_name(k), m.inp.get(k, 0), r["in"][k] * 3],
						"Einlegen" if first else "", f.insert_from_inventory.bind(m), true)
					first = false
				var pb := ProgressBar.new()
				pb.custom_minimum_size = Vector2(0, 14)
				pb.show_percentage = false
				pb.max_value = r["t"]
				pb.value = m.prog if m.working else 0.0
				modal_body.add_child(pb)
				_out_row(m)
			else:
				_label("Wähle ein Rezept – oder schicke einfach Material per Förderband hinein.")
		Defs.CHEST:
			if m.store.is_empty():
				_label("Der Container ist leer. Führe ein Förderband hinein, um Teile zu sammeln. Liegt ein Band am Ausgang, gibt er sie dort wieder ab.")
			for k in m.store:
				_row(k, "%s  ×%d" % [Defs.item_name(k), m.store[k]])
			_row(0, "", "Alles nehmen", f.take_all.bind(m), not m.store.is_empty())
		Defs.HUB:
			if game.tier >= Defs.MILESTONES.size():
				_label("Alle Meilensteine geschafft. Was jetzt per Förderband hier ankommt, landet in deinem Inventar – ideal, um Raketenmodule zu sammeln (%d / %d)." % [game.count(Defs.ROCKET_PART), Defs.ROCKET_NEED])
			else:
				var ms: Dictionary = Defs.MILESTONES[game.tier]
				_label("Ziel %d: %s" % [game.tier + 1, ms["name"]], 22)
				for k in ms["need"]:
					_row(k, "%s  %d / %d   (im Inventar: %d)" % [Defs.item_name(k), game.delivered.get(k, 0), ms["need"][k], game.count(k)])
				_row(0, "Belohnung: " + ms["reward"], "Abliefern", game.deliver_from_inventory, game.deliverable() > 0)
		Defs.SPLITTER:
			_label("Verteilt ankommende Items abwechselnd nach vorne, links und rechts.")
	if m.type == Defs.HUB:
		_label("Die Zentrale steht fest und nimmt Förderbänder von allen Seiten an.", 16, Color(1, 1, 1, 0.5))
	else:
		_label("Halte das Gebäude gedrückt, um es abzubauen. Der Ausgang liegt unten in der Mitte der markierten Seite, Eingänge sind alle übrigen Seiten.", 16, Color(1, 1, 1, 0.5))


func _out_row(m: Machine) -> void:
	var f: Factory = game.factory
	if m.out_n > 0:
		_row(m.out_item, "Ausgang: %s  ×%d" % [Defs.item_name(m.out_item), m.out_n], "Entnehmen", f.take_all.bind(m))
	else:
		_row(0, "Ausgang: leer", "Entnehmen", f.take_all.bind(m), false)
