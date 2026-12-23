class_name CollectionSets
extends Control
## [QoL] THE COLLECTION BY SET (Arcane Ink; the owner, 2026-12-22:
## "Collection progress, such as "897 of N different", perhaps per set"),
## over the Inkwells ([InkwellsWindow]): a line for every installed set, the
## 1997 sets first and the card packs' after them in the packs' order
## ([method in_order]) — its symbol, its name, a bar and "123 of 302" — counted
## by [method ArcaneInk.progress]: each card once, in the set it was first
## printed in, so the lines add up to the whole. A set found whole wears the
## gold bar. A reward record like the collection itself: it asks for
## nothing. Done, Escape or a pad's B closes it; Up and Down turn the list
## while Done holds the ring.

signal closed

const TITLE := "Collection by set"
const ABOUT := "Each card counts once, in the set it was first printed in."
const PLACE := "%d of %d"
const ALL := "All %d"
const WHOLE := "%s in all"
const DONE := "Done"
const WIDTH := 640.0
const MARGIN := 12.0
const ROW := 34.0
const ICON := 24.0
const NAME_WIDTH := 190.0
const COUNT_WIDTH := 110.0
## The room between the counts and the list's scroll bar.
const BAR_ROOM := 12.0

var player_id := ""
var _scroll: ScrollContainer
var _panel: PanelContainer
var _done: Button
var _lines: Array[Label] = []
var _names: Array[Label] = []
var _rows: VBoxContainer


static func open(host: Node, profile_id: String) -> CollectionSets:
	var window := CollectionSets.new()
	window.player_id = profile_id
	host.add_child(window)
	return window


func _ready() -> void:
	name = "CollectionSets"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var heading := InkDrawing.words(TITLE, 26, ProfileLook.ink(), true)
	heading.name = "Heading"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ProfileLook.heading(heading)
	column.add_child(heading)
	var progress := ArcaneInk.progress(player_id)
	column.add_child(_line("Whole", WHOLE % (PLACE % [int(progress["found"]), int(progress["whole"])]), 19, ProfileLook.ink()))
	column.add_child(_line("About", ABOUT, 14, ProfileLook.quiet()))
	column.add_child(ProfileLook.rule())
	_scroll = ScrollContainer.new()
	_scroll.name = "Sets"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 0)
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", int(BAR_ROOM))
	room.add_child(_rows)
	_scroll.add_child(room)
	for one in in_order(progress["sets"]): _rows.add_child(_row(one))
	_done = ProfileLook.button(DONE, Vector2(160, InkwellsWindow.BUTTON), 18, true)
	_done.name = "Done"
	_done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_done.pressed.connect(close)
	_done.gui_input.connect(_turn_list)
	column.add_child(_done)
	_panel = ProfileLook.panel_around(column, 18.0)
	_panel.name = "Panel"
	add_child(_panel)
	_fit()
	resized.connect(_fit)
	# Once more when the lines are shaped and placed.
	get_tree().process_frame.connect(_fit, CONNECT_ONE_SHOT)
	var ring: Array[Control] = [_done]
	InkDrawing.fence(ring)
	_done.grab_focus()


## [param sets] ([method ArcaneInk.progress]'s) as the game lists its sets:
## the 1997 ones ([constant CardRegistry.SET_ORDER]), then the packs' as the
## Set Filter names them ([constant DeckFilter.SET_LABELS]), then any other.
static func in_order(sets: Array) -> Array:
	var order: Array = CardRegistry.SET_ORDER.duplicate()
	for code in DeckFilter.SET_LABELS:
		if not order.has(code): order.append(code)
	var out := sets.duplicate()
	var place := func(one: Dictionary) -> int:
		var at := order.find(String(one["code"]))
		return at if at >= 0 else order.size()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var one: int = place.call(a)
		var other: int = place.call(b)
		return one < other if one != other else String(a["code"]) < String(b["code"]))
	return out


func _line(line_name: String, text: String, size_px: int, color: Color) -> Label:
	var label := InkDrawing.words(text, size_px, color)
	label.name = line_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines.append(label)
	return label


func _row(one: Dictionary) -> Control:
	var code := String(one["code"])
	var row := HBoxContainer.new()
	row.name = "Set_" + code
	row.custom_minimum_size.y = ROW
	row.add_theme_constant_override("separation", 10)
	var mark: Control
	var art := GameSkin.set_icon(code)
	if art != null:
		var icon := TextureRect.new()
		icon.texture = art
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark = icon
	else:
		var letters := InkDrawing.words(GameSkin.set_label(code) + GameSkin.set_label_suffix(code), 13, ProfileLook.quiet())
		letters.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark = letters
	mark.name = "Symbol"
	mark.custom_minimum_size = Vector2(ICON + 8.0, ICON)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	var said := InkDrawing.words(String(DeckFilter.SET_LABELS.get(code, code.to_upper())), 17, ProfileLook.ink())
	said.name = "Name"
	said.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	said.clip_text = true
	said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(said)
	_names.append(said)
	var found := int(one["found"])
	var whole := int(one["whole"])
	var bar := Bar.new()
	bar.name = "Bar"
	bar.part = float(found) / maxf(1.0, whole)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	var count := InkDrawing.words(ALL % whole if found >= whole else PLACE % [found, whole], 16,
		ProfileLook.title_ink() if found >= whole else ProfileLook.ink())
	count.name = "Count"
	count.custom_minimum_size.x = COUNT_WIDTH
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(count)
	return row


## Sideways [constant WIDTH] wide, upright no wider than the canvas; the list
## as tall as its lines while the window fits the screen, else it scrolls.
func _fit() -> void:
	var view := get_viewport_rect().size
	var upright := UprightMode.is_upright_canvas(get_window())
	var wide := minf(WIDTH, view.x - 2.0 * MARGIN)
	for label in _lines:
		label.custom_minimum_size.x = wide - 36.0
		label.size.x = wide - 36.0   # a wrapped line is measured at the width it has
	for label in _names: label.custom_minimum_size.x = minf(NAME_WIDTH, (wide - 36.0) * 0.36)
	_done.custom_minimum_size.y = InkwellsWindow.FINGER if upright else InkwellsWindow.BUTTON
	_panel.custom_minimum_size.x = wide
	_scroll.custom_minimum_size.y = 0.0
	var others := _panel.get_combined_minimum_size().y
	var room := view.y - 2.0 * maxf(MARGIN, ProfileLook.binding() + 4.0) - others
	_scroll.custom_minimum_size.y = clampf(_rows.get_combined_minimum_size().y, ROW, maxf(ROW, floorf(room)))
	_panel.reset_size()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _turn_list(event: InputEvent) -> void:
	var by := 0.0
	if event.is_action_pressed("ui_up", true, true): by = -ROW
	elif event.is_action_pressed("ui_down", true, true): by = ROW
	elif event.is_action_pressed("ui_page_up", true, true): by = -_scroll.size.y
	elif event.is_action_pressed("ui_page_down", true, true): by = _scroll.size.y
	else: return
	_scroll.scroll_vertical += int(by)
	_done.accept_event()


func close() -> void:
	if is_queued_for_deletion(): return
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel", false, true): return
	get_viewport().set_input_as_handled()
	close()


## A set's bar: a dark groove, filled as far as the set is found; gold when
## it is whole.
class Bar extends Control:
	var part := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.x = 60.0

	func _draw() -> void:
		var groove := Rect2(0, roundf(size.y * 0.5) - 6.0, size.x, 12.0)
		draw_rect(groove, Color(0, 0, 0, 0.55))
		var filled := Rect2(groove.position + Vector2(2, 2), Vector2(roundf((groove.size.x - 4.0) * clampf(part, 0.0, 1.0)), 8.0))
		if part > 0.0: filled.size.x = maxf(2.0, filled.size.x)
		var tone := ProfileLook.BRASS_LIGHT if part >= 1.0 else ProfileLook.BRASS
		draw_rect(filled, tone)
		draw_rect(Rect2(filled.position + Vector2(0, 5), Vector2(filled.size.x, 3)), tone.darkened(0.25))
		draw_rect(groove, Color(ProfileLook.GOLD, 0.35), false, 1.0)
