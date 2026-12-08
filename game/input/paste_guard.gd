extends Node
## THE PASTE GUARD — autoload `PasteGuard`: no paste of many emoji between
## letters reaches the engine's text boxes.
##
## The robustness campaign of 2026-12-07 (found by the Embark's fixer):
## Godot 4.7.2 stops the whole game when a [LineEdit] or a [TextEdit]
## holds many emoji between letters — a chat line pasted into a deck's
## name, a search box, a deck's notes. [TextGuard] holds the rule and the
## measures.
##
## HOW. Every [LineEdit] and [TextEdit] that enters the tree, wherever it
## is (a screen, a window, a [SpinBox]'s own box, the engine's file box),
## is watched: its [signal Control.gui_input] is met before the box's own
## input, and its right-click menu's Paste before the box's own. A paste —
## Ctrl+V or Shift+Insert (`ui_paste`), a middle-click (the primary
## selection, Linux), the menu's Paste — that would leave the box (a
## TextEdit: one of its lines) holding more than
## [constant TextGuard.EMOJI_MOST] emoji goes in with its emoji left out,
## where the box would have put it, and the box says `text_changed` as it
## would have. Every other paste is the box's own, untouched. A typed
## emoji — an emoji picker, a phone keyboard's clipboard, which arrive as
## keys — is dropped once the box (the line) holds
## [constant TextGuard.EMOJI_MOST]. A box that checks its own pastes
## ([constant TextGuard.OWN_PASTE]) is left to its check.
##
## Text a screen sets in a box from outside data goes through
## [method TextGuard.clean] (a [TextEdit]'s: [method TextGuard.clean_lines])
## at the screen.

## Tests: what a paste reads in place of the system's clipboard (a
## Callable answering a String); unset, the clipboard.
var clipboard_reader := Callable()
## Tests: what a middle-click reads in place of the primary selection.
var primary_reader := Callable()


func _enter_tree() -> void:
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_watch_all(get_tree().root)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _watch_all(node: Node) -> void:
	_on_node_added(node)
	for child in node.get_children(true):
		_watch_all(child)


func _on_node_added(node: Node) -> void:
	if node is LineEdit or node is TextEdit:
		var watch := _on_box_input.bind(node)
		if not (node as Control).gui_input.is_connected(watch):
			(node as Control).gui_input.connect(watch)


## The box's input, met before the box's own (a [Control] emits
## `gui_input` first): a paste that would leave too many emoji is taken
## here, and the event accepted.
func _on_box_input(event: InputEvent, box: Control) -> void:
	if not bool(box.get("editable")) or box.has_meta(TextGuard.OWN_PASTE) \
			or box.get_viewport() == null or box.get_viewport().is_input_handled():
		return
	var key := event as InputEventKey
	if key != null:
		if key.pressed:
			_on_key(key, box)
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT and bool(box.get("context_menu_enabled")):
		_watch_menu(box)
	elif click.button_index == MOUSE_BUTTON_MIDDLE and bool(box.get("middle_mouse_paste_enabled")) \
			and not bool(box.call("has_ime_text")) and _has_primary():
		var selection := _primary()
		var at := Vector2i(-1, -1)
		if box is TextEdit:
			at = (box as TextEdit).get_line_column_at_pos(Vector2i(click.position))
		if _would_crash(box, selection, false, at.y):
			# As the box's own: the selection dropped, the text in (a
			# TextEdit's where it was clicked), the focus taken.
			box.accept_event()
			if box is TextEdit:
				var text_box := box as TextEdit
				text_box.deselect()
				if text_box.get_caret_count() == 1 and at.y >= 0:
					text_box.set_caret_line(at.y)
					text_box.set_caret_column(at.x)
			else:
				(box as LineEdit).deselect()
			_put(box, selection)
			box.grab_focus()


func _on_key(key: InputEventKey, box: Control) -> void:
	if bool(box.get("context_menu_enabled")) and key.is_action("ui_menu", true):
		_watch_menu(box)
		return
	# A box not editing takes no paste and no letter.
	if box.has_method("is_editing") and not bool(box.call("is_editing")):
		return
	if bool(box.get("shortcut_keys_enabled")) and key.is_action("ui_paste", true):
		if _has_clipboard():
			var clip := _clipboard()
			if _would_crash(box, clip, true):
				box.accept_event()
				_put(box, clip)
		return
	if not TextGuard.is_emoji(key.unicode):
		return
	var held: int = _crowded(box as TextEdit) if box is TextEdit \
		else TextGuard.emoji_count(_kept(box as LineEdit), TextGuard.EMOJI_MOST)
	if held >= TextGuard.EMOJI_MOST:
		box.accept_event()


## The box's right-click menu (made now if it is not yet: the box makes it
## on its first right-click or Menu key, just after this): its Paste comes
## here first ([method _on_menu]). The box's own link to the menu is taken
## off only when it is found as the engine makes it, so a menu is never
## answered twice.
func _watch_menu(box: Control) -> void:
	var menu: PopupMenu = box.call("get_menu")
	var ours := _on_menu.bind(box)
	if menu == null or menu.id_pressed.is_connected(ours):
		return
	var own: Array[Callable] = []
	for link in menu.id_pressed.get_connections():
		var callable: Callable = link["callable"]
		if callable.get_object() == box and String(callable.get_method()).ends_with("menu_option"):
			own.append(callable)
	if own.size() != 1:
		return
	menu.id_pressed.disconnect(own[0])
	menu.id_pressed.connect(ours)


## The menu's item [param id]: a Paste that would leave too many emoji
## taken here; every other item, and every other Paste, the box's own.
func _on_menu(id: int, box: Control) -> void:
	if not is_instance_valid(box):
		return
	var paste: int = TextEdit.MENU_PASTE if box is TextEdit else LineEdit.MENU_PASTE
	if id == paste and bool(box.get("editable")) and not box.has_meta(TextGuard.OWN_PASTE) \
			and _has_clipboard():
		var clip := _clipboard()
		if _would_crash(box, clip, true):
			_put(box, clip)
			return
	box.call("menu_option", id)


## True when [param clip] pasted in [param box] would leave it holding
## more than [constant TextGuard.EMOJI_MOST] emoji. A [LineEdit]: its text
## without its selection (a key or menu paste replaces it, [param
## replaces]; a middle-click drops it) and as much of the paste as its
## [member LineEdit.max_length] lets in. A [TextEdit] lays out each line
## apart: a line of the paste with every emoji of the line it lands on
## (the caret's, or [param at_line] clicked).
func _would_crash(box: Control, clip: String, replaces: bool, at_line := -1) -> bool:
	if box is TextEdit:
		return clip != "" and TextGuard.too_many_in_a_line(clip, _crowded(box as TextEdit, at_line))
	var line := box as LineEdit
	var incoming := clip.strip_escapes()
	var kept := _kept(line) if replaces else line.text
	if line.max_length > 0:
		incoming = incoming.left(maxi(0, line.max_length - kept.length()))
	if incoming == "":
		return false
	return TextGuard.too_many(kept + incoming)


## The most emoji on a line a paste or a key lands on in [param box]: the
## line [param at_line], or each caret's.
func _crowded(box: TextEdit, at_line := -1) -> int:
	if at_line >= 0:
		return TextGuard.emoji_count(box.get_line(at_line), TextGuard.EMOJI_MOST)
	var most := 0
	for caret in box.get_caret_count():
		most = maxi(most, TextGuard.emoji_count(box.get_line(box.get_caret_line(caret)), TextGuard.EMOJI_MOST))
	return most


## [param clip] put in [param box] as the box's own paste puts it — the
## selection replaced, at the caret (a [LineEdit]'s without control
## characters and cut to its room) — with its emoji left out, and
## `text_changed` after, as the box's own says it.
func _put(box: Control, clip: String) -> void:
	if box is TextEdit:
		# A TextEdit replaces the selection and says `text_changed` itself.
		var text_box := box as TextEdit
		var words := TextGuard.without_emoji(clip)
		text_box.begin_complex_operation()
		if words == "":
			text_box.delete_selection()
		else:
			text_box.insert_text_at_caret(words)
		text_box.end_complex_operation()
		return
	var line := box as LineEdit
	var before := line.text
	if line.has_selection():
		var from := line.get_selection_from_column()
		line.delete_text(from, line.get_selection_to_column())
		line.deselect()
		line.caret_column = from
	var cleaned := TextGuard.without_emoji(clip.strip_escapes())
	if cleaned != "":
		line.insert_text_at_caret(cleaned)
	if line.text != before:
		_changed.call_deferred(line.get_instance_id())


## The box's `text_changed`, a moment after the paste — unless the box is
## gone by then.
func _changed(box_id: int) -> void:
	var box := instance_from_id(box_id) as LineEdit
	if box != null:
		box.text_changed.emit(box.text)


## [param box]'s text without its selection.
func _kept(box: LineEdit) -> String:
	if not box.has_selection():
		return box.text
	return box.text.left(box.get_selection_from_column()) + box.text.substr(box.get_selection_to_column())


func _has_clipboard() -> bool:
	return clipboard_reader.is_valid() or DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)


func _has_primary() -> bool:
	return primary_reader.is_valid() or DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD_PRIMARY)


func _clipboard() -> String:
	return String(clipboard_reader.call()) if clipboard_reader.is_valid() else DisplayServer.clipboard_get()


func _primary() -> String:
	return String(primary_reader.call()) if primary_reader.is_valid() else DisplayServer.clipboard_get_primary()
