class_name ManaLines
extends RefCounted
## THE MANA SYMBOLS IN A LINE GODOT DRAWS: a menu's rows, a button, a label
## (GitHub issue #48, its second report, 2027-01-01: *"they're still plain
## text in the context menus"*). [ManaText] sets a card's rules with the 1997
## symbols in them, and the hints and the Situation Bar borrow it; a
## [PopupMenu], a [Button] and a [Label] shape their own words, so a Winding
## Canyons' menu read "{2}, {T}: You may cast…".
##
## The way of the hints ([method UiChrome.fit_label]): THE WORDS STAY, for the
## tests, the pad and a screen reader that read them back; their ink is made
## clear, and the line is set again over them by [method ManaText.build], in
## the colour Godot would have used. A symbol is narrower than its braces, so
## a line never needs more room than its control already has.
##
## **Unskinned, or with no symbol in its words, a control is left alone**: the
## braces, as everywhere ([ManaText]).
##
## A MANA ABILITY'S ROW SHOWS ITS MANA TOO (the owner's review of the same
## day): `{T}: Add 1 Red`, as [method ManaAbility._to_string] words it, is
## drawn as the tap, "Add", a red drop and "Red" ([method shown]).
##
## Static, and no state but what a control carries in its meta.

## The inks a control's words are drawn in, by what it is.
const BUTTON_INKS := [&"font_color", &"font_hover_color", &"font_pressed_color",
	&"font_hover_pressed_color", &"font_focus_color", &"font_disabled_color"]
const LABEL_INKS := [&"font_color", &"font_shadow_color", &"font_outline_color"]
const MENU_INKS := [&"font_color", &"font_hover_color", &"font_disabled_color",
	&"font_separator_color"]
## Where a control keeps its own inks while they are made clear.
const INKS := &"mana_lines_inks"
## The padding a longer drawn line widens its menu by, and where what was
## there before it is kept.
const END := &"item_end_padding"
const PAD := &"mana_lines_pad"


## Whether [param text] has a symbol the installed pictures can draw.
static func holds(text: String) -> bool:
	if not text.contains("{"):
		return false
	for run in ManaText.runs(text):
		if run[0] == "s" and ManaIcons.symbol("1" if run[1] == ManaText.COLORLESS else String(run[1])) != null:
			return true
	return false


## [param control], a [Button] or a [Label], with the symbols of its words
## drawn; handed back, so a maker can return it. Its words may change after:
## they are read at each drawing.
static func wear(control: Control) -> Control:
	if control == null or control.has_meta(INKS) or not holds(String(control.get(&"text"))):
		return control
	_clear(control, BUTTON_INKS if control is Button else LABEL_INKS)
	control.draw.connect(_draw_control.bind(control))
	control.theme_changed.connect(_inks_changed.bind(control))
	return control


## A maker's own ink given to a control already worn: kept for the symbols'
## line, and the letters under it stay clear.
static func _inks_changed(control: Control) -> void:
	var inks: Dictionary = control.get_meta(INKS, {})
	for ink in inks:
		if ink is StringName and control.get_theme_color(ink).a > 0.0:
			inks[ink] = control.get_theme_color(ink)
			inks[String(ink) + "/own"] = true
			control.add_theme_color_override(ink, Color.TRANSPARENT)


## [param menu] with the symbols of its rows drawn: asked each time it opens,
## for a menu is filled anew each time.
static func wear_menu(menu: PopupMenu) -> void:
	if menu == null or menu.about_to_popup.is_connected(_menu_opens):
		return
	menu.about_to_popup.connect(_menu_opens.bind(menu))
	var rows := rows_of(menu)
	if rows != null:
		rows.draw.connect(_draw_menu.bind(menu, rows))


static func _menu_opens(menu: PopupMenu) -> void:
	var any := false
	for i in menu.item_count:
		any = any or holds(shown(menu.get_item_text(i)))
	if any and not menu.has_meta(INKS):
		_clear(menu, MENU_INKS)
	elif not any and menu.has_meta(INKS):
		_give_back(menu)
	# Three drops are wider than the "3" they stand for: a drawn line longer
	# than the menu's own widest gets its room as padding at the rows' end.
	# The upright table pads its menus there too: its own comes back after.
	if menu.has_meta(PAD):
		var pad: Dictionary = menu.get_meta(PAD)
		menu.remove_meta(PAD)
		if menu.get_theme_constant(END) == int(pad["ours"]):
			menu.remove_theme_constant_override(END)
			if pad["own"]:
				menu.add_theme_constant_override(END, int(pad["was"]))
	var more := _room_for(menu) - int(menu.get_contents_minimum_size().x) if any else 0
	if more > 0:
		var was := menu.get_theme_constant(END)
		menu.set_meta(PAD, {"own": menu.has_theme_constant_override(END), "was": was, "ours": was + more})
		menu.add_theme_constant_override(END, was + more)


## Where a mana ability's words turn to what it makes.
const ADDS := ": Add "
## The most drops in a row for one color; more keep their number.
const MOST_DROPS := 10

## [param text] as its row is drawn: what a mana ability makes ("1 Red, 2
## Green", at the end of [method ManaAbility._to_string]'s words) with a drop
## for each mana before its color's name, a colorless amount as the one
## numeral of 1997 ([ManaText]). The costs before it, and any other ability's
## words, stay as they are; so does a mana no picture is there for.
static func shown(text: String) -> String:
	var from := text.rfind(ADDS)
	if from < 0:
		return text
	var out := PackedStringArray()
	for part in text.substr(from + ADDS.length()).split(", "):
		var count := part.get_slice(" ", 0)
		var color: Variant = Mtg.COLOR_NAMES.find_key(part.substr(count.length() + 1))
		if not count.is_valid_int() or color == null:
			return text
		var drops := count
		var letter := String(ManaIcons.LETTER.get(color, ManaText.COLORLESS))
		if int(count) >= 1 and int(count) <= MOST_DROPS \
				and ManaIcons.symbol(count if letter == ManaText.COLORLESS else letter) != null:
			drops = ("{%s}" % letter).repeat(int(count))
		out.append("%s %s" % [drops, Mtg.COLOR_NAMES[color]])
	return text.left(from) + ADDS + ", ".join(out)


## Row [param i] of [param menu] as it is drawn ([method ManaText.build]).
static func row(menu: PopupMenu, i: int) -> Dictionary:
	return ManaText.build(shown(menu.get_item_text(i)), menu.get_theme_font(&"font"),
		menu.get_theme_font_size(&"font_size"), -1.0, 0)


## The width [param menu] needs for its drawn rows.
static func _room_for(menu: PopupMenu) -> int:
	var found := measure(menu)
	var most := 0.0
	for i in menu.item_count:
		if not menu.is_item_separator(i):
			most = maxf(most, float(found["at"][i].x) + (row(menu, i)["para"] as TextParagraph).get_size().x)
	var box := menu.get_theme_stylebox(&"panel")
	return ceili(most + menu.get_theme_constant(&"item_end_padding") + (box.get_minimum_size().x if box != null else 0.0))


static func _clear(node: Node, names: Array) -> void:
	var inks := {}
	for ink: StringName in names:
		inks[ink] = node.call(&"get_theme_color", ink)
		inks[String(ink) + "/own"] = node.call(&"has_theme_color_override", ink)
	node.set_meta(INKS, inks)
	for ink: StringName in names:
		node.call(&"add_theme_color_override", ink, Color.TRANSPARENT)


static func _give_back(node: Node) -> void:
	var inks: Dictionary = node.get_meta(INKS)
	node.remove_meta(INKS)
	for ink in inks:
		if not ink is StringName:
			continue
		if inks[String(ink) + "/own"]:
			node.call(&"add_theme_color_override", ink, inks[ink])
		else:
			node.call(&"remove_theme_color_override", ink)


# ------------------------------------------------------ a button, a label --

static func _draw_control(control: Control) -> void:
	var inks: Dictionary = control.get_meta(INKS, {})
	if inks.is_empty():
		return
	var room := Rect2(Vector2.ZERO, control.size)
	var ink: Color = inks[&"font_color"]
	var side := 0
	var down := 0.5
	var wrap := false
	if control is Button:
		var button := control as Button
		var state := &"normal"
		match button.get_draw_mode():
			BaseButton.DRAW_PRESSED:
				state = &"pressed"
				ink = inks[&"font_pressed_color"]
			BaseButton.DRAW_HOVER:
				state = &"hover"
				ink = inks[&"font_hover_color"]
			BaseButton.DRAW_HOVER_PRESSED:
				state = &"hover_pressed"
				ink = inks[&"font_hover_pressed_color"] if inks["font_hover_pressed_color/own"] \
					else inks[&"font_pressed_color"]
			BaseButton.DRAW_DISABLED:
				state = &"disabled"
				ink = inks[&"font_disabled_color"]
			_:
				if button.has_focus():
					ink = inks[&"font_focus_color"]
		var box := button.get_theme_stylebox(state)
		if box != null:
			room = room.grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
				-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))
		side = button.alignment
		wrap = button.autowrap_mode != TextServer.AUTOWRAP_OFF
	else:
		var label := control as Label
		var box := label.get_theme_stylebox(&"normal")
		if box != null:
			room = room.grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
				-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))
		side = label.horizontal_alignment
		down = [0.0, 0.5, 1.0, 0.0][label.vertical_alignment]
		wrap = label.autowrap_mode != TextServer.AUTOWRAP_OFF
	var font := control.get_theme_font(&"font")
	var size := control.get_theme_font_size(&"font_size")
	var built := ManaText.build(String(control.get(&"text")), font, size,
		maxf(room.size.x, 1.0) if wrap else -1.0, control.get_theme_constant(&"line_spacing"))
	var para: TextParagraph = built["para"]
	var at := room.position + Vector2(0, maxf(0.0, floorf((room.size.y - para.get_size().y) * down)))
	if control is Label:
		var shadow: Color = inks[&"font_shadow_color"]
		if shadow.a > 0.0:
			_draw_words(control, built, at + Vector2(control.get_theme_constant(&"shadow_offset_x"),
				control.get_theme_constant(&"shadow_offset_y")), room.size.x, side, font, size, shadow, false)
		var outline := control.get_theme_constant(&"outline_size")
		if outline > 0:
			_draw_words(control, built, at, room.size.x, side, font, size,
				inks[&"font_outline_color"], false, outline)
	_draw_words(control, built, at, room.size.x, side, font, size, ink, true)


## The lines of [param built] ([method ManaText.build]) on [param canvas],
## from [param at]; the symbols with them, or only the letters' shadow or
## [param outline].
static func _draw_words(canvas: CanvasItem, built: Dictionary, at: Vector2, width: float, side: int,
		font: Font, size: int, ink: Color, symbols: bool, outline := 0) -> void:
	var para: TextParagraph = built["para"]
	var icons: Dictionary = built["icons"]
	var metrics := ManaText.symbol_metrics(font, size)
	var ci := canvas.get_canvas_item()
	var y := 0.0
	for i in para.get_line_count():
		var long := para.get_line_width(i)
		var start := at + Vector2(0, y)
		if side == HORIZONTAL_ALIGNMENT_CENTER:
			start.x += floorf((width - long) / 2.0)
		elif side == HORIZONTAL_ALIGNMENT_RIGHT:
			start.x += width - long
		if outline > 0:
			para.draw_line_outline(ci, start, i, outline, ink)
		else:
			para.draw_line(ci, start, i, ink)
		if symbols:
			for key in para.get_line_objects(i):
				var run: Array = icons.get(key, [])
				# Paragraph-relative, its line's own y in it ([method ManaText._draw]).
				var rect := para.get_line_object_rect(i, key)
				for n in run.size():
					canvas.draw_texture_rect(run[n], Rect2(Vector2(start.x, at.y) + rect.position
						+ Vector2(n * float(metrics[1]) + (float(metrics[1]) - float(metrics[0])) / 2.0, 0.0),
						Vector2(metrics[0], metrics[0])), false)
		y += para.get_line_size(i).y + para.line_spacing


# ----------------------------------------------------------------- a menu --

## The control inside [param menu] its rows are drawn on, null if this Godot
## keeps it elsewhere: the menu then reads as it always did.
static func rows_of(menu: PopupMenu) -> Control:
	for child in menu.find_children("*", "ScrollContainer", true, false) + _inside(menu):
		if child is ScrollContainer:
			for inner in child.get_children(true):
				if inner is Control and not inner is ScrollBar and not inner is PanelContainer:
					return inner as Control
	return null


static func _inside(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children(true):
		if child is PopupMenu:
			continue
		out.append(child)
		out.append_array(_inside(child))
	return out


## Where each row's words begin and how tall the row is, as Godot's own
## `PopupMenu::_draw_items` counts them (4.7): `{"at": [Vector2], "tall":
## [float], "whole": float}`, `whole` the height the rows ask for together.
static func measure(menu: PopupMenu) -> Dictionary:
	var gap := menu.get_theme_constant(&"v_separation")
	var across := menu.get_theme_constant(&"h_separation")
	var font := menu.get_theme_font(&"font")
	var line := font.get_height(menu.get_theme_font_size(&"font_size"))
	var checks := Vector2.ZERO
	for picture in [&"checked", &"unchecked", &"checked_disabled", &"unchecked_disabled",
			&"radio_checked", &"radio_unchecked", &"radio_checked_disabled", &"radio_unchecked_disabled"]:
		var tex := menu.get_theme_icon(picture)
		if tex != null:
			checks = checks.max(tex.get_size())
	var icon_wide := 0.0
	var has_check := false
	for i in menu.item_count:
		if menu.is_item_separator(i):
			continue
		if menu.get_item_icon(i) != null:
			icon_wide = maxf(icon_wide, menu.get_item_icon(i).get_width())
		has_check = has_check or menu.is_item_checkable(i)
	var before := float(menu.get_theme_constant(&"item_start_padding"))
	if icon_wide > 0.0:
		before += icon_wide + across
	if has_check:
		before += checks.x + across
	var at: Array = []
	var tall: Array = []
	var y := 0.0
	for i in menu.item_count:
		y += float(gap) if i > 0 else gap / 2.0
		var words := menu.get_item_text(i) != ""
		var high := line if words or not menu.is_item_separator(i) else 0.0
		if menu.get_item_icon(i) != null:
			high = maxf(high, menu.get_item_icon(i).get_height())
		if menu.is_item_separator(i):
			high = maxf(high, menu.get_theme_stylebox(&"separator").get_minimum_size().y)
			if words:
				for cut in [&"labeled_separator_left", &"labeled_separator_right"]:
					high = maxf(high, menu.get_theme_stylebox(cut).get_minimum_size().y)
		elif menu.is_item_checkable(i):
			high = maxf(high, checks.y)
		at.append(Vector2(before + menu.get_item_indent(i) * menu.get_theme_constant(&"indent"),
			y + floorf((high - line) / 2.0)))
		tall.append(high)
		y += high
	return {"at": at, "tall": tall, "whole": y + gap / 2.0}


static func _draw_menu(menu: PopupMenu, rows: Control) -> void:
	var inks: Dictionary = menu.get_meta(INKS, {})
	if inks.is_empty():
		return
	var font := menu.get_theme_font(&"font")
	var size := menu.get_theme_font_size(&"font_size")
	var found := measure(menu)
	for i in menu.item_count:
		if menu.get_item_text(i) == "":
			continue
		var ink: Color = inks[&"font_color"]
		var side := HORIZONTAL_ALIGNMENT_LEFT
		var at: Vector2 = found["at"][i]
		var width := rows.size.x
		if menu.is_item_separator(i):
			ink = inks[&"font_separator_color"]
			side = HORIZONTAL_ALIGNMENT_CENTER
			at.x = 0.0
		elif menu.is_item_disabled(i):
			ink = inks[&"font_disabled_color"]
		elif i == menu.get_focused_item():
			ink = inks[&"font_hover_color"]
		_draw_words(rows, row(menu, i), at, width, side, font, size, ink, true)
