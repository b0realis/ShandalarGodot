class_name PastGamesScreen
extends Control
## [QoL] Read-only MPN history. Neither this view nor its graphical player
## runs recorded commands. The table is assembled solely from recorded values.

var document := {}
var cursor := 0
var current_path := ""
var archive_directory := "" # test seam; empty uses GamePaths
var overlay := false
var _paths: Array[String] = []
var _games: ItemList
var _events: ItemList
var _title: Label
var _notice: Label
var _position: Label
var _details: Label
var _table: VBoxContainer
var _slider: HSlider
var _play: Button
var _timer: Timer
var _export: Button
var _watch: Button
var _moves: Button
var _delete: Button
var _delete_all: Button
var _open_file: Button
var _move_list: Control
var _player: MpnPlayer
var _library: VBoxContainer
var _detail_scroll: ScrollContainer
var _changing := false
var _state := {}
## Record index -> the folded public state there, taken while the event
## list is labelled (hunt 2026-10-21): a seek folds from the nearest one.
## Never edited in place: rows are shared, a state is replaced whole.
var _checkpoints := {}
## Handle -> the last public name it had: a `leave` or `die` names the
## handle the card had where it left (MPN 0.2 §4), gone from the state by
## then — the record's own history names it.
var _names := {}

## THE VIEWER'S BOUNDS (MPN bug pass 2026-12-04). A record is someone
## else's file: two objects with 8,192-letter names and a hundred attacks
## of 4,096 handles each — a 2 MB file — made 13 GB of event labels, and
## the newest file opened by itself. Every name is cut to [constant
## NAME_CHARS] (63 and "…"), every list to [constant LIST_NAMES] names and
## ", … +N"; a row of the event list to [constant ROW_CHARS], the details
## to [constant DETAIL_CHARS]; Info's headers to [constant VALUE_CHARS]
## each and [constant INFO_LINES] lines in all; the table to [constant
## TILES] cards a side, the rest counted.
const NAME_CHARS := 64
const LIST_NAMES := 32
const ROW_CHARS := 160
const DETAIL_CHARS := 600
const VALUE_CHARS := 400
## Info's popups: wide, as the Options' list of folders is, for the
## headers' values; [constant INFO_LINES] lines of their 15-point text
## fit the smallest screen, 800 high ([method info_lines] counts them).
const INFO_WIDTH := 760.0
const INFO_LINES := 30
const TILES := MpnProjection.MAX_VISIBLE / 2
## Rows held by all checkpoints together; past it they are thinned.
const CHECKPOINT_ROWS := 262144

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ground := ColorRect.new()
	ground.color = Color("191b20")
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	var art := GameSkin.texture("title_background")
	if art != null:
		var texture := TextureRect.new()
		texture.texture = art
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		texture.modulate = Color(0.3, 0.3, 0.3)
		texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(texture)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var bar := HBoxContainer.new()
	layout.add_child(bar)
	var heading := _light("Past Games", 30)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(heading)
	bar.add_child(_button("Refresh", refresh))
	bar.add_child(_button("Info", _show_info))
	_open_file = _button("Open MPN…", _open_picker)
	bar.add_child(_open_file)
	_export = _button("Export…", _export_picker)
	_export.disabled = true
	bar.add_child(_export)
	_watch = _button("Watch duel", watch_duel)
	_watch.disabled = true
	bar.add_child(_watch)
	_moves = _button("Move list", show_move_list)
	_moves.disabled = true
	bar.add_child(_moves)
	_delete = _button("Delete", ask_delete)
	_delete.name = "DeleteRecording"
	_delete.disabled = true
	bar.add_child(_delete)
	_delete_all = _button("Delete all", ask_delete_all)
	_delete_all.name = "DeleteAllRecordings"
	bar.add_child(_delete_all)
	bar.add_child(_button("Back", func() -> void:
		if overlay: queue_free()
		else: get_tree().change_scene_to_file("res://game/main.tscn")))
	layout.add_child(_light("Public history · Hidden cards stay hidden · MPN prototype", 16))
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(split)
	var library := VBoxContainer.new()
	_library = library
	library.custom_minimum_size.x = 230
	split.add_child(library)
	library.add_child(_light("Your recordings", 19))
	_games = ItemList.new()
	_games.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games.custom_minimum_size.x = 230
	_games.item_selected.connect(_choose_game)
	library.add_child(_games)
	var folder := _light("Local duels are kept here. Both LAN players can export the same public MPN from the result screen.\nOpen a saved file to view it.\n" + kept_words(), 15)
	folder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	library.add_child(folder)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	_title = _light("Choose a recording", 23)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_title)
	_notice = _light("No recorded game selected. Older diagnostic logs cannot be reconstructed as MPN.", 15)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_notice)
	var controls := HBoxContainer.new()
	right.add_child(controls)
	controls.add_child(_button("|<", func() -> void: seek(0)))
	controls.add_child(_button("<", func() -> void: seek(cursor - 1)))
	_play = _button("Play", _toggle_play)
	controls.add_child(_play)
	controls.add_child(_button(">", func() -> void: seek(cursor + 1)))
	controls.add_child(_button(">|", func() -> void: seek(_record_count() - 1)))
	_position = _light("0 / 0", 16)
	_position.clip_text = true
	_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_position.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	controls.add_child(_position)
	_slider = HSlider.new()
	_slider.step = 1
	_slider.value_changed.connect(func(value: float) -> void:
		if not _changing: seek(int(value)))
	right.add_child(_slider)
	_table = VBoxContainer.new()
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table.add_theme_constant_override("separation", 10)
	right.add_child(_table)
	_details = _light("Select a public card to read its recorded details.", 15)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.custom_minimum_size.y = 44
	var detail_scroll := ScrollContainer.new()
	_detail_scroll = detail_scroll
	detail_scroll.custom_minimum_size.y = 64
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(_details)
	right.add_child(detail_scroll)
	_events = ItemList.new()
	_events.custom_minimum_size.y = 130
	_events.item_selected.connect(seek)
	right.add_child(_events)
	_timer = Timer.new()
	_timer.wait_time = 0.7
	_timer.timeout.connect(func() -> void:
		if cursor + 1 >= _record_count(): _stop()
		else: seek(cursor + 1))
	add_child(_timer)
	refresh()
	resized.connect(_fit)
	_fit.call_deferred()
	# THE RING GOES BACK TO THE OPENER (smoothness campaign 2026-12-01):
	# over Options, the button that opened the viewer has it again when the
	# viewer goes — as every popup gives it back ([method
	# UiChrome.action_popup]) — and is not left on nothing.
	if overlay:
		var opener := get_viewport().gui_get_focus_owner()
		if opener != null and not is_ancestor_of(opener):
			tree_exited.connect(_give_ring_back.bind(get_viewport(), weakref(opener),
				not opener.has_focus(true)))


## The viewer has gone: the ring back on [param opener], unless something
## has taken it since or the opener has gone too.
static func _give_ring_back(viewport: Viewport, opener: WeakRef, hidden: bool) -> void:
	if not is_instance_valid(viewport) or viewport.gui_get_focus_owner() != null:
		return
	var control := opener.get_ref() as Control
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree() \
			or control.focus_mode == Control.FOCUS_NONE:
		return
	control.grab_focus(hidden)


## THE NEWEST RECORDING, OPEN (smoothness campaign 2026-12-01): the list's
## top row — the game's own recordings are dated and listed first, newest
## first, an imported or self-named file after them ([method
## MpnArchive.files]) — opened and selected, the ring on Play. With none
## (or one that cannot be read, said on the notice) the ring is on `Open
## MPN…`, never left on a control under the viewer. True when a recording
## opened.
func open_newest() -> bool:
	if not _paths.is_empty() and open_record(_paths[0]):
		_games.select(0)
		_games.ensure_current_is_visible()
		return true
	_open_file.grab_focus()
	return false

func _fit() -> void:
	_library.visible = size.x >= 1000
	var compact := size.y < 700
	_notice.visible = not compact
	_events.custom_minimum_size.y = 70 if compact else 130
	_detail_scroll.custom_minimum_size.y = 30 if compact else 64

static func _light(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("f0e7d6"))
	var font := GameSkin.font("font_body")
	if font != null: label.add_theme_font_override("font", font)
	return label

func _button(text: String, action: Callable) -> Button:
	var button := UiChrome.menu_button(text, Vector2(50, 36), 17)
	button.pressed.connect(action)
	return button

func refresh() -> void:
	_paths = MpnArchive.files(archive_directory)
	_games.clear()
	for path in _paths:
		# Listing does not parse entire matches or expose local paths in a
		# shared screenshot. Players' names appear after a record is opened.
		var filename := path.get_file()
		var label := filename
		if filename.length() >= 16 and filename[8] == "T" and filename[15] == "Z":
			label = "%s-%s-%s %s:%s:%s" % [filename.substr(0, 4), filename.substr(4, 2), filename.substr(6, 2), filename.substr(9, 2), filename.substr(11, 2), filename.substr(13, 2)]
		_games.add_item(label)
	if _paths.is_empty(): _games.add_item("No games recorded yet")
	if _paths.is_empty(): _games.set_item_disabled(0, true)
	_delete_all.disabled = _paths.is_empty()
	_delete.disabled = not _paths.has(current_path)
	if _paths.has(current_path): _games.select(_paths.find(current_path))

## What the screen says of the folder's bound ([constant
## MpnArchive.KEEP_RECORDS], [constant MpnArchive.KEEP_BYTES]).
static func kept_words() -> String:
	return "The newest %d recordings are kept, up to %d MB; older ones are removed as new duels are recorded." \
		% [MpnArchive.KEEP_RECORDS, MpnArchive.KEEP_BYTES >> 20]

## DELETE (campaign of 2026-11-26): the open recording, asked first; only
## one of the list — a file opened from elsewhere (Open MPN…) is not this
## screen's to remove. Cancel holds the focus when the question opens.
func ask_delete() -> Control:
	if not _paths.has(current_path): return null
	_stop()
	return UiChrome.action_popup(self, "Delete this recording?",
		"%s will be removed from your recordings. This cannot be undone." % _games.get_item_text(_paths.find(current_path)), [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Delete", "name": "Delete", "callable": delete_current}])

func ask_delete_all() -> Control:
	if _paths.is_empty(): return null
	_stop()
	return UiChrome.action_popup(self, "Delete all recordings?",
		"All %d of your recordings will be removed. This cannot be undone." % _paths.size() if _paths.size() != 1 \
			else "Your one recording will be removed. This cannot be undone.", [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Delete all", "name": "DeleteAll", "callable": delete_all}])

func delete_current() -> bool:
	if not _paths.has(current_path) or not MpnArchive.delete(current_path, _folder()):
		_notice.text = "The recording could not be deleted."
		return false
	_closed_record("The recording was deleted.")
	return true

func delete_all() -> int:
	var removed := MpnArchive.delete_all(_folder())
	var left := MpnArchive.files(archive_directory).size()
	var words := "%d recording%s deleted." % [removed, "" if removed == 1 else "s"]
	if left > 0: words += " %d could not be deleted." % left
	if _paths.has(current_path) and not FileAccess.file_exists(current_path): _closed_record(words)
	else:
		_notice.text = words
		refresh()
	return removed

func _folder() -> String:
	return GamePaths.records_folder() if archive_directory == "" else archive_directory

## The open recording is gone: the screen back to "Choose a recording",
## the list read again, the focus on a button that is still live.
func _closed_record(words: String) -> void:
	close_move_list()
	document = {}
	current_path = ""
	cursor = 0
	# New empty values, never clear(): a watched duel may share them.
	_state = {}
	_checkpoints = {}
	_names = {}
	_events.clear()
	_export.disabled = true
	_watch.disabled = true
	_moves.disabled = true
	_title.text = "Choose a recording"
	_notice.text = words
	_position.text = "0 / 0"
	_details.text = "Select a public card to read its recorded details."
	_changing = true
	_slider.max_value = 0
	_slider.value = 0
	_changing = false
	_draw_table()
	refresh()
	_focus_after_delete()

func _focus_after_delete() -> void:
	# Two frames on: the question has gone by then and handed the focus back
	# to the button that asked, which may be dark now.
	for frame in 2:
		if not is_inside_tree(): return
		await get_tree().process_frame
	if not is_inside_tree() or UiChrome.open_popup(self) != null: return
	var owner_now := get_viewport().gui_get_focus_owner()
	if owner_now != null and owner_now.is_visible_in_tree() and not (owner_now is Button and (owner_now as Button).disabled): return
	if _games.is_visible_in_tree() and not _paths.is_empty(): _games.grab_focus()
	else:
		for child in _delete.get_parent().get_children():
			if child is Button and not (child as Button).disabled:
				(child as Button).grab_focus()
				break

## A row clicked opens its recording. ONE THAT CANNOT BE OPENED (MPN bug
## pass 2026-12-04) left its row lit over the recording still shown, and
## Delete — its question naming the shown one's date — Watch duel, Move
## list and Export all acted on that other recording: the row of the one
## shown is lit again.
func _choose_game(index: int) -> void:
	if index >= 0 and index < _paths.size() and not open_record(_paths[index]):
		_light_current_row()

## The list's lit row is the recording shown, or none (one opened from
## elsewhere, or nothing open).
func _light_current_row() -> void:
	if _paths.has(current_path): _games.select(_paths.find(current_path))
	else: _games.deselect_all()

func open_record(path: String) -> bool:
	_stop()
	var parsed := MpnArchive.read(path)
	if String(parsed.get("error", "")) != "":
		_notice.text = String(parsed.error)
		return false
	document = parsed
	current_path = path
	_export.disabled = false
	_watch.disabled = false
	_moves.disabled = false
	_delete.disabled = not _paths.has(path)
	_light_current_row()
	var headers: Dictionary = document.headers
	_title.text = "%s  vs  %s" % [clip_name(headers["Player.P1"]), clip_name(headers["Player.P2"])]
	_notice.text = "%s · %s\nPublic observations, not a complete rules replay. %s" % [clip_name(headers.Started),
		clip_name(_text_or(headers.get("RulesProfile"), "Rules not specified")),
		"Finished." if document.finished else "Incomplete / stopped: no final result recorded."]
	_events.clear()
	# The record folded once ([method fold_document]), each row labelled
	# as it is reached, never longer than [constant ROW_CHARS].
	var records: Array = document.records
	var finished: bool = document.finished
	var events := _events
	var read := fold_document(records, func(i: int, state: Dictionary, names: Dictionary) -> void:
		events.add_item("%d  %s" % [i + 1, event_label(records[i], state, headers, finished, names, ROW_CHARS)]))
	_checkpoints = read.checkpoints
	_names = read.names
	_changing = true
	_slider.max_value = maxi(0, _record_count() - 1)
	_changing = false
	_state = {}
	cursor = -1
	seek(0)
	_play.grab_focus()
	return true

## THE RECORD FOLDED ONCE, IN PLACE (MPN bug pass 2026-12-04). Opening
## folded every record with [method MpnCodec.apply_patch], a new state each
## time — one copy of the whole table a record — and the player's End
## folded from record 1 again. Here one working state takes each patch in
## place (its rows are the record's own, never edited); a checkpoint is a
## shallow copy of it. About 64 checkpoints whatever the length, never
## closer than 256 records, and no more than [constant CHECKPOINT_ROWS]
## rows held by all of them: past that they thin out, every other one
## going. [param each], when given, is called as
## [code]each(index, state, names)[/code] after each record: read the
## working state there, never keep it. Returns
## [code]{"checkpoints": {index: state}, "names": {handle: name}}[/code].
static func fold_document(records: Array, each := Callable()) -> Dictionary:
	var work := {"objects": {}}
	var names := {}
	var checkpoints := {}
	var every := maxi(256, records.size() / 64)
	var held := 0
	for i in records.size():
		var record: Dictionary = records[i]
		if record.kind == "state": _patch_in_place(work, record.data, names)
		if i % every == 0:
			var rows: int = work.objects.size()
			while held + rows > CHECKPOINT_ROWS and every < records.size():
				every *= 2
				for at: int in checkpoints.keys():
					if at % every != 0:
						held -= checkpoints[at].objects.size()
						checkpoints.erase(at)
			if i % every == 0 and held + rows <= CHECKPOINT_ROWS:
				var kept := work.duplicate()
				kept.objects = (work.objects as Dictionary).duplicate()
				checkpoints[i] = kept
				held += rows
		if each.is_valid(): each.call(i, work, names)
	return {"checkpoints": checkpoints, "names": names}

## The state at [param index]: folded from the nearest of the checkpoint
## at or before it and [param state] (the one shown, at [param at]) — a
## step, a seek or End never folds from record 1 when either is nearer.
## Neither is changed; the answer may be one of them.
static func fold_to(records: Array, checkpoints: Dictionary, state: Dictionary, at: int, index: int) -> Dictionary:
	var start := -1
	var from := {}
	for mark: int in checkpoints:
		if mark <= index and mark > start: start = mark
	if start >= 0: from = checkpoints[start]
	if at >= 0 and at <= index and at >= start and not state.is_empty():
		start = at
		from = state
	var work := {}
	for i in range(start + 1, index + 1):
		if records[i].kind != "state": continue
		if work.is_empty():
			work = from.duplicate()
			work.objects = (from.get("objects", {}) as Dictionary).duplicate()
		_patch_in_place(work, records[i].data)
	return from if work.is_empty() else work

## [method MpnCodec.fold_patch]'s fold, in [param work] itself: the
## sections replaced whole, the rows put in and taken out by handle. The
## record's own rows and values are kept, not copied — nothing here or in
## the views edits a row — so a record's table is held once, not twice.
static func _patch_in_place(work: Dictionary, patch: Dictionary, names := {}) -> void:
	var objects: Dictionary = work.objects
	for key in patch:
		if key != "objects" and key != "removed": work[key] = patch[key]
	for id in patch.get("removed", []): objects.erase(id)
	for card in patch.get("objects", []):
		objects[card.id] = card
		names[card.id] = card.name

## [param text] no longer than [constant NAME_CHARS]: 63 and "…".
static func clip_name(text: Variant) -> String:
	return clip_text(text, NAME_CHARS)

static func clip_text(text: Variant, chars: int) -> String:
	var said: String = text if text is String else str(text)
	return said if said.length() <= chars else said.left(chars - 1) + "…"

## [param shown] joined; when [param total] is more, ", … +N" for the rest.
static func clip_list(shown: Array[String], total: int) -> String:
	var said := ", ".join(shown)
	return said if total <= shown.size() else said + ", … +%d" % (total - shown.size())

## The objects [param ids] names: at most [constant LIST_NAMES] looked up,
## fewer once [param chars] are said.
static func _object_list(ids: Array, state: Dictionary, headers: Dictionary, names: Dictionary, chars: int) -> String:
	var shown: Array[String] = []
	var said := 0
	for id in ids:
		if shown.size() >= LIST_NAMES: break
		var label := _object_label(id, state, headers, names)
		if not shown.is_empty() and said + label.length() + 2 > chars: break
		shown.append(label)
		said += label.length() + 2
	return clip_list(shown, ids.size())

static func event_label(record: Dictionary, state := {}, headers := {}, finished := false, names := {}, chars := DETAIL_CHARS) -> String:
	return clip_text(_event_words(record, state, headers, finished, names, chars), chars)

static func _event_words(record: Dictionary, state: Dictionary, headers: Dictionary, finished: bool, names: Dictionary, chars: int) -> String:
	var data: Dictionary = record.data
	if record.kind == "state":
		if data.has("step"): return "Turn %s · %s" % [_number_text(state.get("turn", data.get("turn", 0))), clip_name(String(data.step).left(NAME_CHARS).replace("_", " ").capitalize())]
		return "Public table updated"
	var seat: Variant = data.get("player", "")
	var player := clip_name(headers.get("Player." + seat, seat)) if seat in ["P1", "P2"] else "Unknown player"
	var subject := _object_label(data.get("object", ""), state, headers, names)
	match record.kind:
		"draw": return "%s draws %s card(s)" % [player, _number_text(data.get("count", 1))]
		"land": return "%s plays %s" % [player, subject]
		"cast": return "%s casts %s" % [player, subject]
		"activate": return "%s activates %s" % [player, subject]
		"discard": return "%s discards %s" % [player, subject]
		"enter": return "%s enters the battlefield" % subject
		"leave": return "%s leaves the battlefield" % subject
		"die": return "%s dies" % subject
		"tap": return "%s taps" % subject
		"untap": return "%s untaps" % subject
		"mana": return "%s produces mana" % subject
		"mana_burn": return "%s loses %s life to mana burn" % [player, _number_text(data.get("amount"))]
		"attack":
			var attackers: Variant = data.get("objects")
			# Room left for the count: ", … +4096".
			return "%s attacks: %s" % [player, _object_list(attackers if attackers is Array else [], state, headers, names, chars - player.length() - 24)]
		"regenerate": return "%s regenerates" % subject
		"damage": return "%s → %s: %s damage" % [_object_label(data.get("source", ""), state, headers, names), _object_label(data.get("target", ""), state, headers, names), _number_text(data.get("amount"))]
		"block": return "%s blocks %s" % [_object_label(data.get("blocker", ""), state, headers, names), _object_label(data.get("attacker", ""), state, headers, names)]
		"reveal":
			var cards: Variant = data.get("cards", [])
			var shown: Array[String] = []
			if cards is Array:
				for card in cards.slice(0, LIST_NAMES): shown.append(clip_name(card) if card is String else "?")
			return "Public reveal: " + clip_list(shown, cards.size() if cards is Array else 0)
		"result": return "Game result: " + clip_name(data.get("result", ""))
		"close": return "Recording closed — final result recorded" if finished else "Recording stopped — no final result"
		"comment": return clip_text(data.get("text", ""), chars)
	return clip_text(MpnCodec.summary(record), chars)

static func _number_text(value: Variant) -> String:
	return str(int(value)) if value is int or value is float else "?"

static func _text_or(value: Variant, fallback: String) -> String:
	return value if value is String else fallback

## An object's words: its name and handle from the state shown, else
## the name its handle last had ([member _names]); a seat's player.
static func _object_label(id: Variant, state: Dictionary, headers: Dictionary, names := {}) -> String:
	if not id is String: return "Unidentified public source"
	if id in ["P1", "P2"]: return clip_name(headers.get("Player." + id, id))
	if id == "": return "Unidentified public source"
	var row: Variant = state.get("objects", {}).get(id)
	var title: Variant = row.get("name", "Object") if row is Dictionary else names.get(id, "Object")
	return "%s [%s]" % [clip_name(title), clip_name(id)]

func _show_info() -> void:
	if document.is_empty(): return
	UiChrome.explain_popup(self, "Game information", header_words(document), INFO_WIDTH)

## INFO, BOUNDED (MPN bug pass 2026-12-04): every header's whole JSON went
## into one wrapped label — up to some 31 MB of headers, a popup taller
## than any screen. The record's own Notation first (MPN/0.1 or 0.2), then
## each header, its value cut to [constant VALUE_CHARS], while they fit
## [param lines] lines ([method info_lines]); the rest counted.
static func header_words(parsed: Dictionary, lines := INFO_LINES) -> String:
	var headers: Dictionary = parsed.get("headers", {})
	var version: Variant = parsed.get("version", headers.get("Notation"))
	var out := PackedStringArray(["Notation: " + clip_name(version if version is String else "not given")])
	var used := 1
	var rest := headers.size() - (1 if headers.has("Notation") else 0)
	for key in headers:
		if key == "Notation": continue
		var line := "%s: %s" % [clip_name(key), clip_text(JSON.stringify(headers[key]), VALUE_CHARS)]
		var cost := info_lines(line)
		# The last line kept for the count when more follow.
		if used + cost > lines - (1 if rest > 1 else 0): break
		out.append(line)
		used += cost
		rest -= 1
	if rest > 0: out.append("… +%d more" % rest)
	return "\n".join(out)

## The lines [param text] takes in an Info popup: broken as its label
## breaks them, in the body face, a little narrower than the popup's text.
static func info_lines(text: String) -> int:
	var font := GameSkin.font("font_body")
	if font == null: font = ThemeDB.fallback_font
	var count := 0
	for part in text.split("\n"):
		var paragraph := TextParagraph.new()
		paragraph.width = INFO_WIDTH - 60.0
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.add_string(part, font, 15)
		count += maxi(1, paragraph.get_line_count())
	return count

func seek(index: int) -> void:
	if document.is_empty(): return
	index = clampi(index, 0, _record_count() - 1)
	# A step folds the one record; any other seek folds from the nearest
	# checkpoint at or before it, or from the state shown when that is
	# nearer ([method fold_to]). It folded from the initial observation, and
	# a 20,000-record history took 1-2 s for each step of a drag of the seek
	# bar (hunt 2026-10-21). No simulated actions or card catalogue needed.
	_state = fold_to(document.records, _checkpoints, _state, cursor, index)
	cursor = index
	_changing = true
	_slider.value = cursor
	_changing = false
	_events.select(cursor)
	_events.ensure_current_is_visible()
	_position.text = "%d / %d · Turn %d · %s" % [cursor + 1, _record_count(), int(_state.get("turn", 0)), clip_name(_state.get("step", "pregame")).replace("_", " ")]
	_draw_table()
	_details.text = event_label(document.records[cursor], _state, document.headers, document.finished, _names)

## THE TABLE, BOUNDED (MPN bug pass 2026-12-04): a button a card for every
## object, with no cap, where the graphical player refuses past [constant
## MpnProjection.MAX_VISIBLE]. At most [constant TILES] cards a side are
## drawn and the rest counted under them; two looks a draw, not one a card.
func _draw_table() -> void:
	for child in _table.get_children():
		_table.remove_child(child)
		child.queue_free()
	if not _state.has("players"): return
	var stack: Array = _state.get("stack", [])
	if not stack.is_empty():
		var names: Array[String] = []
		var below := maxi(0, stack.size() - LIST_NAMES)
		if below > 0: names.append("… +%d below" % below)
		for item in stack.slice(below):
			var targets: Variant = item.targets
			names.append(clip_name(item.name) + " " + clip_name(JSON.stringify(targets.slice(0, 4)) + (" +%d" % (targets.size() - 4) if targets.size() > 4 else "")))
		var chain := _light("Spell Chain (bottom → top)\n" + "\n".join(names), 16)
		chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_table.add_child(chain)
	var combat: Dictionary = _state.get("combat", {})
	var attacking := {}
	for id in combat.get("attackers", []): attacking[id] = true
	var blocking := {}
	for pair in combat.get("blocks", []):
		if not blocking.has(pair[0]): blocking[pair[0]] = []
		blocking[pair[0]].append(pair[1])
	var sides: Array = [[], []]
	var counted := [0, 0]
	for id in _state.objects:
		var card: Dictionary = _state.objects[id]
		var side := int(card.controller if card.zone in ["battlefield", "phased_out", "stack"] else card.owner)
		if side != 0 and side != 1: continue
		counted[side] += 1
		if sides[side].size() < TILES: sides[side].append(card)
	var compact := size.y < 700
	for pid in [1, 0]:
		var group := VBoxContainer.new()
		var panel := UiChrome.panel_around(group, 10)
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_table.add_child(panel)
		var player: Dictionary = _state.players[pid]
		var name_value: String = document.headers["Player.P%d" % (pid + 1)]
		var title := UiChrome.body_label("%s  ·  %d life%s" % [clip_name(name_value), int(player.life), "  ·  Active" if int(_state.get("active", -1)) == pid else ""], 21)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		group.add_child(title)
		var mana: Array[String] = []
		for color in ["W", "U", "B", "R", "G", "C"]:
			var count := int(player.mana.get(color, 0))
			if count > 0: mana.append("%s %d" % [color, count])
		var info := UiChrome.body_label("Hand: %d cards (hidden unless revealed)   ·   Library: %d   ·   Poison: %d   ·   Mana: %s" % [int(player.hand), int(player.library), int(player.get("poison", 0)), "empty" if mana.is_empty() else " · ".join(mana)], 15)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		group.add_child(info)
		var cards_scroll := ScrollContainer.new()
		cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		group.add_child(cards_scroll)
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		cards_scroll.add_child(flow)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("323b46") if pid == 0 else Color("493829")
		style.set_border_width_all(2)
		style.border_color = Color("c8b78e")
		style.set_corner_radius_all(5)
		style.content_margin_left = 8
		style.content_margin_right = 8
		for card: Dictionary in sides[pid]:
			var id: String = card.id
			var tile := Button.new()
			tile.custom_minimum_size = Vector2(140 if compact else 150, 60 if compact else 82)
			tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var stats := "  %d/%d" % [int(card.power), int(card.toughness)] if card.creature else ""
			var fighting := " · attacking" if attacking.has(id) else ""
			if blocking.has(id):
				var blocked: Array = blocking[id]
				var shown: Array[String] = []
				for attacker in blocked.slice(0, LIST_NAMES): shown.append(String(attacker))
				fighting += " · blocking " + clip_list(shown, blocked.size())
			tile.text = "%s%s\n%s · %s%s%s" % [clip_name(card.name), stats, id, card.zone,
				" · tapped" if card.tapped else "", " · %d damage" % int(card.damage) if card.damage else ""]
			tile.text += fighting
			tile.tooltip_text = tile.text
			if compact:
				tile.text = "%s%s\n%s%s%s" % [clip_name(card.name), stats, id,
					" · tapped" if card.tapped else "", " · %d dmg" % int(card.damage) if card.damage else ""]
				tile.text += " · attacking" if attacking.has(id) else " · blocking" if blocking.has(id) else ""
			tile.add_theme_font_size_override("font_size", 13 if compact else 15)
			tile.add_theme_stylebox_override("normal", style)
			# The row itself: rows are replaced whole, never edited.
			tile.pressed.connect(_show_card.bind(card))
			flow.add_child(tile)
		if counted[pid] > sides[pid].size():
			var more := UiChrome.body_label("… +%d more public cards, too many to draw here." % (counted[pid] - sides[pid].size()), 15)
			more.name = "MoreCards"
			group.add_child(more)
		if flow.get_child_count() == 0: group.add_child(UiChrome.body_label("No public cards in this observation.", 16))

func _show_card(card: Dictionary) -> void:
	_details.text = "%s [%s] · %s%s · %d damage · %s\n%s" % [clip_name(card.name), card.id, card.zone,
		" · tapped" if card.tapped else "", int(card.damage), clip_name(_text_or(card.get("printing"), "")),
		clip_text(_text_or(card.get("rules_text"), "Identity is not public." if card.face_down else "Rules text not recorded."), DETAIL_CHARS * 2)]
	if not card.counters.is_empty(): _details.text += "\nCounters: " + clip_text(JSON.stringify(card.counters), VALUE_CHARS)

func _record_count() -> int:
	return document.get("records", []).size()

func _toggle_play() -> void:
	if document.is_empty(): return
	if not _timer.is_stopped():
		_stop()
		return
	if cursor == _record_count() - 1: seek(0)
	_play.text = "Pause"
	_timer.start()

func _stop() -> void:
	if _timer != null: _timer.stop()
	if _play != null: _play.text = "Play"

func _open_picker() -> void:
	_stop()
	# The list read again first: a file brought in on the web is a copy in
	# the folder, listed and lit like the others.
	MpnFiles.choose(self, func(path: String) -> bool:
		refresh()
		return open_record(path))

func _export_picker() -> void:
	if document.is_empty(): return
	_stop()
	MpnFiles.export_bytes(self, FileAccess.get_file_as_bytes(current_path), current_path.get_file())

## THE RING GOES WITH THE DUEL AND COMES BACK (bug campaign 2026-12-02):
## hiding this screen took the ring off Watch duel and the player took
## none, so a pad's D-pad and A did nothing while watching, and nothing
## again back here. The player's Play has it while watching — shown as
## Watch's was, hidden after a click — and Watch duel has it again after.
func watch_duel() -> void:
	if document.is_empty() or is_instance_valid(_player): return
	_stop()
	var holder := get_viewport().gui_get_focus_owner()
	var hidden := holder == null or not holder.has_focus(true)
	_player = MpnPlayer.new()
	get_parent().add_child(_player)
	_player.open_document(document, current_path, cursor, {"checkpoints": _checkpoints, "names": _names})
	_player.closed.connect(func(index: int) -> void:
		var now := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		var ring_hidden := now == null or not now.has_focus(true)
		show()
		seek(index)
		_player = null
		if _watch.is_visible_in_tree():
			_watch.grab_focus(ring_hidden))
	hide()
	_player.take_ring(hidden)

## THE MOVE LIST (the owner, 2026-10-24: "try to make it human readable and
## lapidary!"): the open record read as a person reads a game ([MpnMoveList])
## — each turn under its player, one action a line under its phase — over
## this screen, in a table so the phases line up in any font. Copy puts its
## text on the clipboard; Save text… writes it (the record stays MPN).
func show_move_list() -> Control:
	if document.is_empty():
		return null
	_stop()
	close_move_list()
	# Read once, kept: Copy and Save text give the game shown, whatever the
	# screen under the list does meanwhile.
	var said := MpnMoveList.text(document)
	var read := MpnMoveList.read_game(document)
	var veil := ColorRect.new()
	veil.name = "MoveList"
	veil.color = Color(0, 0, 0, 0.65)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	_move_list = veil
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1e2128")
	style.border_color = Color("5a5f6b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP]:
		panel.set_offset(side, 40)
	for side in [SIDE_RIGHT, SIDE_BOTTOM]:
		panel.set_offset(side, -40)
	veil.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	column.add_child(_light("Move list", 26))
	var body := RichTextLabel.new()
	body.name = "MoveListText"
	body.bbcode_enabled = true
	body.selection_enabled = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 17)
	body.add_theme_font_size_override("bold_font_size", 17)
	body.text = move_list_bbcode(read)
	column.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var name_text := current_path.get_file().get_basename() + ".txt" if current_path != "" else "game.txt"
	var copy := _button("Copy", func() -> void: DisplayServer.clipboard_set(said))
	var save := _button("Save text…", func() -> void: MpnFiles.export_text(self, said, name_text))
	var close := _button("Close", close_move_list)
	var buttons: Array[Control] = [copy, save, close]
	for button in buttons:
		row.add_child(button)
	# THE FOCUS STAYS ON THE LIST: its three buttons in a ring, the text
	# above them — never a control under the veil, whose keys would change
	# the record behind it.
	body.focus_mode = Control.FOCUS_ALL
	for i in buttons.size():
		var here := buttons[i]
		var left := buttons[(i + buttons.size() - 1) % buttons.size()]
		var right := buttons[(i + 1) % buttons.size()]
		here.focus_neighbor_left = here.get_path_to(left)
		here.focus_neighbor_right = here.get_path_to(right)
		here.focus_previous = here.get_path_to(left)
		here.focus_next = here.get_path_to(right)
		here.focus_neighbor_top = here.get_path_to(body)
		here.focus_neighbor_bottom = here.get_path_to(here)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT]:
		body.set_focus_neighbor(side, body.get_path_to(body))
	body.focus_neighbor_bottom = body.get_path_to(close)
	body.focus_next = body.get_path_to(copy)
	body.focus_previous = body.get_path_to(close)
	close.grab_focus()
	return veil


func close_move_list() -> void:
	if is_instance_valid(_move_list):
		_move_list.queue_free()
		if is_instance_valid(_moves) and _moves.is_visible_in_tree():
			_moves.grab_focus()
	_move_list = null


func _unhandled_input(event: InputEvent) -> void:
	# ESCAPE FROM ANY DEVICE, HERE (smoothness campaign 2026-12-01): a key
	# reaches every node's _unhandled_input before any _unhandled_key_input,
	# so Options under the viewer read Escape first and went to the title,
	# the viewer with it. Escape, a pad's B, a headset's or a handheld's
	# back: the move list closed, else the popup over the viewer, else Back.
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	if is_instance_valid(_move_list):
		close_move_list()
		get_viewport().set_input_as_handled()
	else:
		get_viewport().set_input_as_handled()
		var popup := UiChrome.open_popup(self)
		if popup != null:
			if popup.has_meta(&"cancel_button"):
				UiChrome.dismiss_popup(popup)
			else:
				popup.queue_free()
		elif overlay:
			queue_free()
		else:
			get_tree().change_scene_to_file("res://game/main.tscn")


## [param read] ([method MpnMoveList.read_game]) as the view's text: the tags,
## the symbols, then one table — the turn or the phase on the left, its
## player or the action on the right — then the result.
static func move_list_bbcode(read: Dictionary) -> String:
	var out := PackedStringArray()
	for tag_line in read.get("tags", []):
		out.append("[color=#9aa0aa]%s[/color]  %s\n" % [_bb(tag_line[0]), _bb(tag_line[1])])
	out.append("\n[b]Symbols[/b]\n[table=2]")
	for entry in MpnMoveList.LEGEND:
		out.append("[cell padding=0,0,24,0][color=#c8b273]%s[/color][/cell][cell][color=#9aa0aa]%s[/color][/cell]"
			% [_bb(entry[0]), _bb(entry[1])])
	out.append("[/table]\n[color=#9aa0aa]%s[/color]\n\n[table=2]" % _bb(MpnMoveList.NOT_TOLD))
	for turn in read.get("turns", []):
		out.append("[cell padding=0,8,24,0][b]%s[/b][/cell][cell padding=0,8,0,0][b]%s[/b][/cell]"
			% [_bb(turn["label"]), _bb(turn["player"])])
		var lines: Array = turn["lines"]
		if lines.is_empty():
			out.append("[cell][/cell][cell]—[/cell]")
		for line in lines:
			out.append("[cell padding=0,0,24,0][color=#9aa0aa]%s[/color][/cell][cell]%s[/cell]"
				% [_bb(line[0]), _bb(line[1])])
	out.append("[/table]\n\n[b]%s[/b]" % _bb(read.get("result", "")))
	return "".join(out)


## [param text] with its brackets kept out of the markup.
static func _bb(text: Variant) -> String:
	return String(text).replace("[", "[lb]")


func _exit_tree() -> void:
	if is_instance_valid(_player): _player.queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if is_instance_valid(_move_list):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			close_move_list()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT: seek(cursor - 1)
			KEY_RIGHT: seek(cursor + 1)
			KEY_HOME: seek(0)
			KEY_END: seek(_record_count() - 1)
			KEY_SPACE: _toggle_play()
			_: return
		get_viewport().set_input_as_handled()
