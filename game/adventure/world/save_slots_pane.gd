class_name SaveSlotsPane
extends PanelContainer
## SAVE THE ADVENTURE (the options' Save; the owner, 2026-10-23:
## *"Add 10 named slots"*) — 1997's save list (`RunLoadSaveMenu` in save
## mode): ten rows, each a slot's name or "(Empty)"; a click on one lets its
## name be typed (the old name in it, nothing for an empty one), Enter
## saves into it, Escape puts the name back — and Escape again, or Done,
## closes the list. A separate blue Quickslot row comes first.
## [QoL, issue #27: *"the only way to actually save is to hit <enter>"*: a
## Save beside the name box saves as Enter does (Tab goes between them),
## and Done saves a name typed and not yet saved before it closes.]
## In the panes' glass ([PaneStyle]).
## [Ours: any letters and marks (1997 took letters, digits and spaces), at
## most [constant LONGEST] of them; a blank name becomes the day and the
## place ("Day 12 near Kraag Temple"); the list says where it was saved and
## shows when each slot was.]
## [Ours, part C: THE HALL OF FAME — the owner, 2026-10-27: *"Only hall of
## fame button should be inside save/load as not to clutter the main
## menu!"* — "Hall of Fame" beside Done opens it over the world
## ([HallOfFamePane]), the slots stepping aside meanwhile; its Done or
## Escape closes it, the slots as they were.]

signal done
## Saved into a slot: the file written.
signal saved(path: String)

const LONGEST := 40

var player: AdventurePlayer
var k := 1.0
## The slot whose name is being typed, 0 for none.
var editing := 0
## Quickslot and the ten named slots as last read ([method SaveSlots.slots_of]): picking a
## slot to name it remakes the rows from these, reading no file
## (campaign of 2026-10-23: every pick read every save in the folder).
var _slots: Array[Dictionary] = []
var _rows: VBoxContainer
var _note: Label
var _edit: LineEdit
## The name box's words as it opened, and whether keys have typed in it
## since: Done saves only a name typed ([method typed]).
var _opened_with := ""
var _typed := false
var _hall: HallOfFamePane
var _hall_button: Button


func _ready() -> void:
	name = "SaveSlots"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PaneStyle.glass())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(560, 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	# IRONMAN ([Ironman]): one save, written as the adventure goes — no
	# slots to name; the pane says so and keeps its door to the Hall.
	var ironman := Ironman.on(player)
	column.add_child(PaneStyle.title("Ironman" if ironman else "Save the adventure", 24))
	var words := PaneStyle.label(IRONMAN_WORDS if ironman
		else "Ctrl+S replaces only Quickslot. Name a slot below to keep a save.", 15, PaneStyle.DIM)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = 540
	column.add_child(words)
	_rows = VBoxContainer.new()
	_rows.name = "Slots"
	_rows.add_theme_constant_override("separation", 4)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_rows)
	_note = PaneStyle.label("", 15, PaneStyle.GOLD)
	_note.name = "Note"
	column.add_child(_note)
	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(12 * k))
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hall := PaneStyle.button("Hall of Fame", "SaveHall", k)
	_hall_button = hall
	hall.pressed.connect(func() -> void: open_hall())
	buttons.add_child(hall)
	var close := PaneStyle.button("Done", "SaveDone", k)
	close.pressed.connect(func() -> void: close_list())
	buttons.add_child(close)
	column.add_child(buttons)
	refresh()


## What the pane says of an Ironman adventure, in place of its slots.
const IRONMAN_WORDS := "This adventure is Ironman: it keeps one save, written as you go, and no other. A duel you leave or close the game in is lost, and if the adventure is lost its save is deleted and your hero joins the Hall of Fame's fallen."


## Quickslot and the ten named rows as the files now stand.
func refresh() -> void:
	if Ironman.on(player):
		return
	_slots = SaveSlots.slots_of(player.adventure_id)
	_slots.push_front(SaveSlots.quickslot_of(player.adventure_id))
	_show_rows()


## The rows remade from the slots as last read.
func _show_rows() -> void:
	PaneStyle.drop_children(_rows)
	_edit = null
	for entry in _slots:
		_rows.add_child(_row(entry))


func _row(entry: Dictionary) -> Control:
	var slot := int(entry["slot"])
	var row := HBoxContainer.new()
	row.name = "Slot_%d" % slot
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var quick := slot == SaveSlots.QUICK_SLOT
	var number := PaneStyle.label("" if quick else str(slot), 16, PaneStyle.GOLD)
	number.custom_minimum_size = Vector2(26, 0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	if slot == editing:
		_edit = LineEdit.new()
		_edit.name = "SlotName"
		_edit.max_length = LONGEST
		_edit.text = "" if bool(entry["empty"]) or bool(entry.get("damaged", false)) else String(entry["name"])
		_edit.placeholder_text = SaveSlots.default_name(player)
		_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit.text_submitted.connect(func(text: String) -> void: save_into(slot, text))
		_opened_with = _edit.text
		_typed = false
		_edit.text_changed.connect(func(_text: String) -> void: _typed = true)
		row.add_child(_edit)
		row.add_child(_save_button(_edit))
		_focus_later(_edit)
	else:
		var words := "Quickslot · Ctrl+S" if quick else String(entry["name"])
		if quick and (bool(entry["empty"]) or bool(entry.get("damaged", false))):
			words += " · " + String(entry["name"])
		var pick := PaneStyle.button(words, "Pick_%d" % slot, k, 15)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if quick:
			pick.add_theme_color_override("font_color", PaneStyle.QUICK_BLUE)
			pick.tooltip_text = "Replace Quickslot. Autosave and the ten named slots stay unchanged."
			pick.pressed.connect(func() -> void: save_into(SaveSlots.QUICK_SLOT, ""))
		elif bool(entry["empty"]) or bool(entry.get("damaged", false)):
			pick.add_theme_color_override("font_color", PaneStyle.DIM)
		if not quick:
			pick.pressed.connect(edit.bind(slot))
		row.add_child(pick)
	# On the player's clock (the file keeps UTC).
	var stamp := PaneStyle.label(AdventurePlayer.local_time(String(entry.get("saved", ""))), 13, PaneStyle.DIM)
	stamp.custom_minimum_size = Vector2(130, 0)
	row.add_child(stamp)
	return row


## SAVE BESIDE THE NAME BOX [param box] (issue #27): Enter's save, for the
## mouse and the pad's pointer; Tab and Shift+Tab go between the two, and
## Enter or Space on it saves.
func _save_button(box: LineEdit) -> Button:
	var save := PaneStyle.button("Save", "SaveName", k, 15)
	save.tooltip_text = "Save into this slot. Enter does the same."
	save.pressed.connect(func() -> void: save_typed())
	save.focus_mode = Control.FOCUS_ALL
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = PaneStyle.GOLD
	rim.set_border_width_all(VisitPane.LETTER_RIM)
	rim.set_corner_radius_all(6)
	save.add_theme_stylebox_override("focus", rim)
	save.add_theme_color_override("font_focus_color", PaneStyle.LIT)
	# The keys go round the box and its Save, never out of the list.
	var to_box := NodePath("../" + String(box.name))
	var to_save := NodePath("../" + String(save.name))
	box.focus_next = to_save
	box.focus_previous = to_save
	save.focus_next = to_box
	save.focus_previous = to_box
	save.focus_neighbor_left = to_box
	save.focus_neighbor_right = NodePath(".")
	save.focus_neighbor_top = NodePath(".")
	save.focus_neighbor_bottom = NodePath(".")
	return save


## The name box [param box] takes the keys once the frame is done, the
## caret at its end — unless a second pick in the same frame has made the
## rows again and dropped it (the bug pass after the campaign, r3-3: an
## `ERROR` for a box no longer in the tree).
func _focus_later(box: LineEdit) -> void:
	(func() -> void:
		if is_instance_valid(box) and box.is_inside_tree():
			box.grab_focus()
			box.set_caret_column(box.text.length())).call_deferred()


## Type a name for slot [param slot].
func edit(slot: int) -> void:
	editing = slot
	_note.text = ""
	_show_rows()


## SAVE into slot [param slot] by [param slot_name] ([method
## SaveSlots.save_into]).
func save_into(slot: int, slot_name: String) -> String:
	var path := SaveSlots.save_into(player, slot, slot_name)
	var typing := _typing_kept(slot, slot_name) if path == "" else {}
	editing = 0 if typing.is_empty() else slot
	refresh()
	_note.text = "The adventure could not be saved."
	if path != "":
		_note.text = "Saved to Quickslot." if slot == SaveSlots.QUICK_SLOT \
			else "Saved to slot %d: %s." % [slot, player.slot_name]
		saved.emit(path)
	_type_again(typing)
	return path


## A SAVE THAT FAILED KEEPS THE NAME TYPED (robustness campaign 2026-12-16,
## rsave's note): the list stays open saying so, and the name box with it,
## the name in it and the keys, for Enter, its Save or Done to try again —
## the box closed and the name was gone. What [param slot]'s box held as
## [param slot_name] failed to save; empty when no name was being typed
## there (Quickslot's row).
func _typing_kept(slot: int, slot_name: String) -> Dictionary:
	if editing != slot or slot == 0 or _edit == null:
		return {}
	return {"text": slot_name, "opened": _opened_with, "typed": _typed}


## The box [method refresh] made again for the slot still being named
## (the keys back in it, [method _row]), given back what [method
## _typing_kept] kept.
func _type_again(typing: Dictionary) -> void:
	if typing.is_empty() or _edit == null or not is_instance_valid(_edit):
		return
	_edit.text = String(typing["text"])
	_opened_with = String(typing["opened"])
	_typed = bool(typing["typed"])


## SAVE THE NAME BEING TYPED, as Enter in its box does (its Save, issue
## #27): the path written, or "" — also when no name is being typed.
func save_typed() -> String:
	if editing == 0 or _edit == null:
		return ""
	return save_into(editing, _edit.text)


## Whether a name is being typed into a slot and not yet saved: its box
## there, not blank, typed into or changed from the name it opened with. A
## slot only picked is not (Done never saves over a slot unasked).
func typed() -> bool:
	return editing != 0 and _edit != null and _edit.text.strip_edges() != "" \
		and (_typed or _edit.text != _opened_with)


## DONE (issue #27): a name typed and not yet saved is saved first, as
## Enter would; then the list closes — unless that save failed, the list
## staying open with its note saying so. Escape keeps its own way
## ([method _unhandled_input]).
func close_list() -> void:
	if typed() and save_typed() == "":
		return
	done.emit()


func note() -> String:
	return _note.text


## THE HALL OF FAME over the world, beside these slots ([HallOfFamePane]):
## the pane, or the one already open; null while the slots are not in a
## screen. A name being typed stays as it is, box, words and all, and
## takes the keys back as the Hall goes: Done and Enter save it after (the
## bug campaign of 2026-12-16, hadv-4 — the Hall dropped it, and Done then
## had nothing to save, issue #27's rule broken).
func open_hall() -> HallOfFamePane:
	if hall_shown():
		return _hall
	var host := get_parent()
	if host == null:
		return null
	_hall = HallOfFamePane.open(host, k)
	# Its keys its own, the focus back on the Hall button as it goes
	# (smoothshell F6).
	_hall.fence_keys(_hall_button)
	# The slots step aside while the Hall is up, and come back with it gone.
	visible = false
	_hall.chosen.connect(func(_what: String) -> void:
		if is_instance_valid(_hall):
			_hall.queue_free()
		visible = true
		if editing != 0 and is_instance_valid(_edit):
			_focus_later(_edit), CONNECT_DEFERRED)
	return _hall


## Whether the Hall of Fame is open beside the slots.
func hall_shown() -> bool:
	return is_instance_valid(_hall) and not _hall.is_queued_for_deletion()


func _exit_tree() -> void:
	# Leaving with the slots (their Done, the world gone) takes the Hall too.
	if is_instance_valid(_hall):
		_hall.queue_free()


func _unhandled_input(input: InputEvent) -> void:
	if hall_shown():
		# The Hall over the slots hears its own keys (its Escape is Done).
		return
	if input.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if editing != 0:
			editing = 0
			_show_rows()
		else:
			done.emit()


func _input(input: InputEvent) -> void:
	# Escape inside the name being typed puts the old name back (the line
	# edit would otherwise keep it).
	if not hall_shown() and editing != 0 and _edit != null and _edit.has_focus() and input.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		editing = 0
		_show_rows()
