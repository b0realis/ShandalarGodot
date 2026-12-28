class_name PaneStyle
extends RefCounted
## THE LOOK OF THE ADVENTURE'S PANES — the rounded dark glass, the gold
## rim, the 1997 lettering and the quiet buttons the owner chose for every
## pane over the world (2026-10-23: *"popup or hover panes with rounded
## corners"*). One place for it, so a town's pane, the card shop, the card
## trader, the World Magic seller, the city list and the rest look alike
## and change together.
##
## Each maker takes [param k], the size factor of the big buttons for a
## finger ([constant WorldHud.BIG], 1 otherwise).

const GOLD := Color8(232, 190, 110)
const INK := Color8(236, 222, 196)
const DIM := Color8(160, 146, 128)
const FAINT := Color8(120, 108, 96)
const LIT := Color8(255, 236, 170)
const EDGE := Color8(20, 10, 8)
## The dedicated quickslot and its brief save confirmation.
const QUICK_BLUE := Color8(125, 195, 255)
## A card's rarity as its set symbol wears it (the owner, 2026-10-23: *"the
## gold writing on black buttons should turn black on white, black on
## silver, black on gold or black on purple … depending on the card symbol
## and rarity of the card"*): common white, uncommon silver, rare gold,
## special purple — by [method CardShop.shop_rarity] (1–4).
const RARITY_COLORS := {1: Color8(240, 236, 228), 2: Color8(190, 196, 206),
	3: Color8(226, 182, 74), 4: Color8(156, 102, 204)}
## The ink on a lit rarity chip.
const ON_RARITY := Color8(12, 8, 6)
## The glass of a pane, and of a well inside one.
const GLASS := Color(0.05, 0.03, 0.03, 0.94)
const WELL := Color(0, 0, 0, 0.4)


## The pane's own face: dark glass, a thin gold rim, round corners.
static func glass(margin := 14.0, corner := 10) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = GLASS
	face.border_color = Color(GOLD, 0.6)
	face.set_border_width_all(1)
	face.set_corner_radius_all(corner)
	face.set_content_margin_all(margin)
	return face


## A darker well inside a pane (a list, a stage), its rim fainter.
static func well(margin := 6.0) -> StyleBoxFlat:
	var face := StyleBoxFlat.new()
	face.bg_color = WELL
	face.border_color = Color(GOLD, 0.35)
	face.set_border_width_all(1)
	face.set_corner_radius_all(6)
	face.set_content_margin_all(margin)
	return face


## Lettering: the 1997 title face from 15 points up, a shadow beneath.
static func label(text: String, size: int, color := INK) -> Label:
	var line := Label.new()
	line.text = text
	var face := GameSkin.font("font_title")
	if face != null and size >= 15:
		line.add_theme_font_override("font", face)
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", color)
	line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	line.add_theme_constant_override("shadow_offset_x", 1)
	line.add_theme_constant_override("shadow_offset_y", 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## A pane's title: gold, outlined.
static func title(text: String, size := 26) -> Label:
	var line := label(text, size, GOLD)
	line.add_theme_color_override("font_outline_color", EDGE)
	line.add_theme_constant_override("outline_size", 4)
	return line


## A label that wraps at [param width] (a wrapping label has no width of its
## own: without one it breaks at every word).
static func wrapped(text: String, size: int, width: float, color := INK) -> Label:
	var line := label(text, size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(width, 0)
	return line


## A choice: the title face on dark glass, lit gold under the pointer,
## named [param button_name]; [param size] its letters' size before [param k].
static func button(words: String, button_name: String, k := 1.0, size := 16) -> Button:
	var choice := Button.new()
	if button_name != "":
		choice.name = button_name
	choice.text = words
	choice.focus_mode = Control.FOCUS_NONE
	var face := GameSkin.font("font_title")
	if face != null:
		choice.add_theme_font_override("font", face)
	choice.add_theme_font_size_override("font_size", int(size * k))
	choice.add_theme_color_override("font_color", INK)
	choice.add_theme_color_override("font_hover_color", LIT)
	choice.add_theme_color_override("font_pressed_color", LIT)
	choice.add_theme_color_override("font_hover_pressed_color", LIT)
	choice.add_theme_color_override("font_disabled_color", Color(DIM, 0.6))
	var rest := StyleBoxFlat.new()
	rest.bg_color = Color(0, 0, 0, 0.35)
	rest.border_color = Color(GOLD, 0.45)
	rest.set_border_width_all(1)
	rest.set_corner_radius_all(6)
	rest.content_margin_left = 12 * k
	rest.content_margin_right = 12 * k
	rest.content_margin_top = 4 * k
	rest.content_margin_bottom = 4 * k
	var lit := rest.duplicate() as StyleBoxFlat
	lit.bg_color = Color(GOLD, 0.22)
	var on := rest.duplicate() as StyleBoxFlat
	on.bg_color = Color(GOLD, 0.32)
	on.border_color = Color(GOLD, 0.9)
	var off := rest.duplicate() as StyleBoxFlat
	off.border_color = Color(GOLD, 0.15)
	choice.add_theme_stylebox_override("normal", rest)
	choice.add_theme_stylebox_override("hover", lit)
	choice.add_theme_stylebox_override("pressed", on)
	choice.add_theme_stylebox_override("hover_pressed", on)
	choice.add_theme_stylebox_override("disabled", off)
	choice.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return choice


## A PRICE OR NAME CHIP for a card of [param rarity] (1–4): at rest gold
## letters on dark glass; [param lit] (under the pointer, or chosen) black
## letters on the rarity's colour ([constant RARITY_COLORS]), the rim
## thicker when [param chosen].
static func dress_chip(chip: Label, rarity: int, lit: bool, chosen := false) -> void:
	var face := StyleBoxFlat.new()
	face.set_corner_radius_all(6)
	face.content_margin_left = 6
	face.content_margin_right = 6
	face.set_border_width_all(2 if chosen else 1)
	if lit:
		var hue: Color = RARITY_COLORS.get(clampi(rarity, 1, 4), RARITY_COLORS[1])
		face.bg_color = hue
		face.border_color = hue.lightened(0.35) if chosen else hue.darkened(0.25)
		chip.add_theme_color_override("font_color", ON_RARITY)
		chip.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	else:
		face.bg_color = Color(0.05, 0.03, 0.03, 0.85)
		face.border_color = Color(GOLD, 0.35)
		chip.add_theme_color_override("font_color", GOLD)
		chip.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	chip.add_theme_stylebox_override("normal", face)


## A NODE TAKEN AWAY SAFELY: out of its parent at once (no longer laid
## out, clicked or counted), freed at the end of the frame. Never freed on
## the spot: the node may be the one whose click or signal is being handled
## — Godot refuses that in a debug build ("Object is locked and can't be
## freed", and what called it stops halfway) and frees it under its own
## feet in a release build. Every pane that remakes its parts goes through
## this.
static func drop(node: Node) -> void:
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()


## Every child of [param parent] taken away safely ([method drop]).
static func drop_children(parent: Node) -> void:
	for child in parent.get_children():
		drop(child)


## [param fresh] in [param old]'s place among its siblings, [param old]
## taken away safely ([method drop]).
static func swap(old: Node, fresh: Node) -> void:
	var parent := old.get_parent()
	var at := old.get_index()
	drop(old)
	parent.add_child(fresh)
	parent.move_child(fresh, at)


## CARD [param card_name] SHOWN LARGE in [param preview], unless it is the
## card already there: a card drawn costs a few milliseconds, and the
## pointer asks for one at every move. False for a name the card pool does
## not know (nothing shown).
static func show_card(preview: CardPreview, card_name: String) -> bool:
	if not CardRegistry.has_card(card_name):
		return false
	if preview._shown == null or preview._shown.data.card_name != card_name:
		preview.show_card(CardInstance.new(CardRegistry.get_card(card_name), -1, 0))
	return true


## EVERY PART OF [param root] GROWN [param by] times the size it was made at
## (kept on each part, so growing again starts from there): its letters, its
## least size, the room between and inside, a list's columns. Letters are
## set at their new size, never stretched: they stay sharp.
const _MADE := "made_at"
const _GAPS: Array[String] = ["separation", "h_separation", "v_separation"]
const _MARGINS: Array[int] = [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]


static func grow(root: Control, by: float) -> void:
	if not root.has_meta(_MADE):
		var gaps := {}
		for gap in _GAPS:
			if root.has_theme_constant_override(gap):
				gaps[gap] = root.get_theme_constant(gap)
		var boxes := {}
		if root is Button:
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				var box := root.get_theme_stylebox(state)
				if root.has_theme_stylebox_override(state) and not boxes.has(box):
					boxes[box] = _MARGINS.map(func(side: int) -> float: return box.get_content_margin(side))
		root.set_meta(_MADE, {
			"least": root.custom_minimum_size,
			"points": root.get_theme_font_size("font_size") if root.has_theme_font_size_override("font_size") else 0,
			"gaps": gaps, "boxes": boxes,
			"column": (root as ItemList).fixed_column_width if root is ItemList else 0})
	var made: Dictionary = root.get_meta(_MADE)
	root.custom_minimum_size = (made["least"] as Vector2) * by
	if int(made["points"]) > 0:
		root.add_theme_font_size_override("font_size", int(int(made["points"]) * by))
		# A label keeps its old measure until it is next drawn: asked for now.
		root.update_minimum_size()
	for gap: String in made["gaps"]:
		root.add_theme_constant_override(gap, int(int(made["gaps"][gap]) * by))
	for box: StyleBox in made["boxes"]:
		for side in _MARGINS:
			box.set_content_margin(side, float(made["boxes"][box][side]) * by)
	if root is ItemList:
		(root as ItemList).fixed_column_width = int(int(made["column"]) * by)
	for part in root.get_children():
		if part is Control:
			grow(part, by)


## A pane centred on its parent, growing both ways from the middle.
static func centre(pane: Control) -> void:
	pane.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.grow_vertical = Control.GROW_DIRECTION_BOTH


## A right press — the gesture that reads a card full screen (a finger's
## hold on a touch screen).
static func right_click(input: InputEvent) -> bool:
	var click := input as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT


# ------------------------------------------- a list the pad and keys walk --

## [QoL] A LIST OF CARDS THE KEYS AND A CONTROLLER WALK (smoothness campaign
## of 2026-12-01, sa-2: a trader's list, a pick, a creature's deck and the
## castle's picks answered only the mouse — no key chose a row, and the
## pad's hop reached none). [param list] takes the keys — the arrows walk
## its rows and choose them, as a click does —, it is a target of the pad's
## hop ([constant PAD_TARGET]), and it carries the mark the pad's pointer
## is put on, row by row ([method pad_walk_list]). Its look is as it was:
## the row chosen and the cursor drawn as without the keys.
const PAD_TARGET := "pad_target"
const PAD_ROW := "PadRow"


static func walkable(list: ItemList) -> void:
	list.focus_mode = Control.FOCUS_ALL
	list.set_meta(PAD_TARGET, true)
	list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	list.add_theme_stylebox_override("selected_focus", list.get_theme_stylebox("selected"))
	list.add_theme_stylebox_override("cursor", list.get_theme_stylebox("cursor_unfocused"))
	var mark := Control.new()
	mark.name = PAD_ROW
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.focus_mode = Control.FOCUS_NONE
	mark.size = Vector2.ZERO
	list.add_child(mark)


## THE PAD'S POINTER WALKED ONE ROW OF [param list] the way of [param dir]
## (the D-pad's), from the row under it: the list scrolled to the row and
## the pointer put on it by [param layer] (the pad layer), so the card shows
## large as under the mouse and A chooses it. False — the hop goes on — when
## the pointer is not on the list, or at its edge that way.
static func pad_walk_list(list: ItemList, dir: Vector2, layer: Node) -> bool:
	if list == null or not list.is_visible_in_tree() or list.item_count == 0 or layer == null \
			or not layer.call("is_on", list):
		return false
	var at: Vector2 = list.get_global_transform_with_canvas().affine_inverse() * (layer.call("pointer") as Vector2)
	var from := list.get_item_at_position(at, true)
	var next := -1
	if from < 0:
		var picked := list.get_selected_items()
		next = picked[0] if not picked.is_empty() else 0
	else:
		next = row_beside(list, from, dir)
	if next < 0:
		return false
	var mark := row_mark(list, next)
	return mark != null and layer.call("point_at", mark) == true


## The row of [param list] beside row [param from] the way of [param dir]
## (its columns as drawn), -1 at the list's edge.
static func row_beside(list: ItemList, from: int, dir: Vector2) -> int:
	return PadRows.item_beside(list, from, dir)


## Row [param index] of [param list] scrolled into sight, and its mark
## ([method walkable]) laid over it: the place the pad's pointer goes; null
## for a list without the mark or a row it does not have.
static func row_mark(list: ItemList, index: int) -> Control:
	var mark := list.get_node_or_null(PAD_ROW) as Control
	if mark == null or index < 0 or index >= list.item_count:
		return null
	var row := list.get_item_rect(index)
	PadRows.show_item(list, index)
	var bar := list.get_v_scroll_bar()
	var scrolled := bar.value if bar != null else 0.0
	# A little inside the row, so the pointer is on no other.
	mark.position = row.position - Vector2(0, scrolled) + Vector2(2, 2)
	mark.size = Vector2(minf(row.size.x, 200.0), maxf(row.size.y - 4.0, 1.0))
	return mark


## The keys given to [param control] as its pane opens, where it stands
## shown (a pane not yet on the screen, or a page turned, takes none).
static func take_keys(control: Control) -> void:
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree() \
			and not control.is_queued_for_deletion():
		control.grab_focus()


## The row the list's keys stand on: the row chosen, else the first; -1 for
## an empty list.
static func key_row(list: ItemList) -> int:
	if list == null or list.item_count == 0:
		return -1
	var picked := list.get_selected_items()
	return picked[0] if not picked.is_empty() else 0


## Whether [param event] is a key that types a name (a letter, a digit, a
## mark — not Space, which answers the list): the name box takes it.
static func types_a_name(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.ctrl_pressed and not key.alt_pressed \
		and not key.meta_pressed and key.unicode > 32
