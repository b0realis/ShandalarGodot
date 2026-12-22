class_name PastGamesScreen
extends Control
## [QoL] Read-only MPN history. Neither this view nor its graphical player
## runs recorded commands. The table is assembled solely from recorded values.
##
## ONE VIEWER (campaign 2026-12-17, the owner's pick): the recordings listed
## on the left, the game-like player itself on the right ([MpnPlayer],
## [member MpnPlayer.embedded]); Watch duel takes it full screen. The list
## gathers the games of a match under one row ("Alice vs Bob · match 2–1",
## [method MpnMatch.group]); chosen, the row's buttons are Watch match and
## Export match…, and the player has a button a game. A match file (a
## `.zip`, [method MpnMatch.read_bundle]) opens as a match too.

var document := {}
## The record shown and its folded state: the player's ([method _follow]).
var cursor := 0
var current_path := ""
var archive_directory := "" # test seam; empty uses GamePaths
var overlay := false
var _paths: Array[String] = []
## The match files kept in the folder ([method MpnArchive.bundles]).
var _bundles: Array[String] = []
var _games: ItemList
var _title: Label
var _notice: Label
var _export: Button
var _watch: Button
var _moves: Button
var _delete: Button
var _delete_all: Button
var _open_file: Button
var _move_list: Control
## The full-screen player (Watch duel / Watch match).
var _player: MpnPlayer
## The player on the right of the list.
var _embedded: MpnPlayer
var _library: VBoxContainer
var _state := {}
## Record index -> the folded public state there, taken as the record is
## opened (hunt 2026-10-21): a seek folds from the nearest one.
## Never edited in place: rows are shared, a state is replaced whole.
var _checkpoints := {}
## Handle -> the last public name it had: a `leave` or `die` names the
## handle the card had where it left (MPN 0.2 §4), gone from the state by
## then — the record's own history names it.
var _names := {}
## The list's rows, one a line: `{"kind": "game", "path", "entry", "at"}`
## (a recording; `entry` its match's [method MpnMatch.group] entry, {} for
## a lone game), `{"kind": "match", "entry"}`, `{"kind": "bundle", "path"}`.
var _rows: Array[Dictionary] = []
## The match the game shown belongs to: `{"players", "score", "games"
## ([member MpnPlayer.match_games]), "paths", "bundle"}`; {} for a lone game.
var _match: Dictionary = {}
## The match's own row (or a match file) is chosen: Watch and Export act
## on the whole match, Delete on all its games.
var _whole_match := false

## THE VIEWER'S BOUNDS (MPN bug pass 2026-12-04). A record is someone
## else's file: two objects with 8,192-letter names and a hundred attacks
## of 4,096 handles each — a 2 MB file — made 13 GB of event labels, and
## the newest file opened by itself. Every name is cut to [constant
## NAME_CHARS] (63 and "…"), every list to [constant LIST_NAMES] names and
## ", … +N"; a line of the log to [constant ROW_CHARS], the Situation Bar's
## words to [constant DETAIL_CHARS]; Info's headers to [constant
## VALUE_CHARS] each and [constant INFO_LINES] lines in all.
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
## Rows held by all checkpoints together; past it they are thinned.
const CHECKPOINT_ROWS := 262144
## The indent of a match's games under its row.
const GAME_INDENT := "     "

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
	# One row where it fits, as it was; on an upright canvas (over a player's
	# page) the buttons wrap to a second (bug campaign 2026-12-22: from Watch
	# duel on they stood past the screen's edge, Back among them, and a
	# finger had no way out; the table was as wide as the row and cut too).
	var bar := HFlowContainer.new()
	bar.name = "Bar"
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
	_player_filter = OptionButton.new()
	_player_filter.name = "PlayerFilter"
	_player_filter.tooltip_text = "Everyone's games, or one player's."
	_player_filter.item_selected.connect(func(at: int) -> void: show_player(String(_player_filter.get_item_metadata(at))))
	library.add_child(_player_filter)
	_games = ItemList.new()
	_games.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games.custom_minimum_size.x = 230
	_games.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	_embedded = MpnPlayer.new()
	_embedded.embedded = true
	_embedded.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_embedded)
	_embedded.keys_held = func() -> bool:
		return is_instance_valid(_move_list) or UiChrome.open_popup(self) != null
	_embedded.moved.connect(_follow)
	_embedded.game_opened.connect(_follow_game)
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


static func _light(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("f0e7d6"))
	var font := GameSkin.font("font_body")
	if font != null: label.add_theme_font_override("font", font)
	return label

## THE NEWEST RECORDING, OPEN (smoothness campaign 2026-12-01): the
## game's own recordings are dated and listed first, newest first, an
## imported or self-named file after them ([method MpnArchive.files]) —
## the newest opened and its row lit, the ring on Play. With none (or one
## that cannot be read, said on the notice) the ring is on `Open MPN…`,
## never left on a control under the viewer. True when a recording opened.
func open_newest() -> bool:
	if not _paths.is_empty():
		var row := _row_of(_paths[0])
		_choose_game(row)
		if current_path == _paths[0]:
			_games.select(row)
			_games.ensure_current_is_visible()
			return true
	# A question asked meanwhile ([method ask_repair]) keeps the ring.
	if UiChrome.open_popup(self) == null:
		_open_file.grab_focus()
	return false

func _fit() -> void:
	_library.visible = size.x >= 1000
	_notice.visible = size.y >= 700

func _button(text: String, action: Callable) -> Button:
	var button := UiChrome.menu_button(text, Vector2(50, 36), 17)
	button.pressed.connect(action)
	return button

## THE LIST, A MATCH A ROW (campaign 2026-12-17): the recordings gathered
## by their `Match` header ([method MpnMatch.group], from each file's first
## and last lines): a match's row over a row a game, a lone game on a row
## of its own, then the match files kept in the folder.
func refresh() -> void:
	_paths = MpnArchive.files(archive_directory)
	_bundles = MpnArchive.bundles(archive_directory)
	_filter_by_player()
	_games.clear()
	_rows.clear()
	for entry in MpnMatch.group(_paths):
		var paths: Array = entry["paths"]
		if String(entry["match"]) != "" and paths.size() > 1:
			_add_row({"kind": "match", "entry": entry}, match_words(entry))
			for i in paths.size():
				_add_row({"kind": "game", "path": String(paths[i]), "entry": entry, "at": i},
					GAME_INDENT + game_words(entry, i))
		else:
			_add_row({"kind": "game", "path": String(paths[0]), "entry": {}, "at": 0}, lone_words(entry))
	for path in _bundles:
		_add_row({"kind": "bundle", "path": path}, "Match file · %s" % clip_name(path.get_file()))
	if _rows.is_empty():
		_games.add_item("No games recorded yet")
		_games.set_item_disabled(0, true)
	_delete_all.disabled = _rows.is_empty() or player_filter != ""
	_light_current_row()

func _add_row(row: Dictionary, words: String) -> void:
	_rows.append(row)
	_games.add_item(words)

## "Alice vs Bob · match 2–1" (", 1 drawn" when a game was).
static func match_words(entry: Dictionary) -> String:
	var players: Array = entry["players"]
	var score: Array = entry["score"]
	var said := "%s vs %s · match %d–%d" % [clip_name(players[0]), clip_name(players[1]), int(score[0]), int(score[1])]
	return said + (", %d drawn" % int(score[2]) if int(score[2]) > 0 else "")

## "Game 2 · Bob won" — the winner by the names that game was recorded
## under; "a draw", or "no result" for a game that was stopped.
static func game_words(entry: Dictionary, at: int) -> String:
	var games: Array = entry["games"]
	var number := int(games[at]) if int(games[at]) > 0 else at + 1
	return "Game %d · %s" % [number, _outcome(entry, at)]

static func _outcome(entry: Dictionary, at: int) -> String:
	var result := String((entry["results"] as Array)[at])
	if result == "1/2-1/2": return "a draw"
	if result != "1-0" and result != "0-1": return "no result"
	return "%s won" % _winner(entry, at)

## The winner of game [param at] by name, from that recording's headers.
static func _winner(entry: Dictionary, at: int) -> String:
	var names: Array = MpnMatch.peek(String((entry["paths"] as Array)[at]))["players"]
	return clip_name(names[0 if String((entry["results"] as Array)[at]) == "1-0" else 1])

## A lone game: "Alice vs Bob · 12-16 19:52:10" (the date and time its
## file is named for; the file's name when it is not a dated one).
static func lone_words(entry: Dictionary) -> String:
	var path := String((entry["paths"] as Array)[0])
	var when: String = MpnPlayer.listed_name(path)
	if when != path.get_file(): when = when.substr(5)
	var players: Array = entry["players"]
	if String(players[0]) == "" and String(players[1]) == "": return MpnPlayer.listed_name(path)
	return "%s vs %s · %s" % [clip_name(players[0]), clip_name(players[1]), when]

## The games of a match as the player takes them ([member
## MpnPlayer.match_games]): a title each and the card after it, "Game 1
## to Alice · 1–0", the score running in the order of the match's names.
static func match_games(entry: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var players: Array = entry["players"]
	var score := [0, 0]
	var paths: Array = entry["paths"]
	for at in paths.size():
		var number := int((entry["games"] as Array)[at])
		if number <= 0: number = at + 1
		out.append({"path": String(paths[at]), "title": "Game %d" % number,
			"after": _after_words(number, _outcome(entry, at), _winner(entry, at) if _outcome(entry, at).ends_with(" won") else "", players, score)})
	return out

## The card after a game: "Game 1 to Alice · 1–0", "Game 2: a draw · 1–0",
## "Game 3: no result · 1–1". [param score] is counted on as it is read.
static func _after_words(number: int, outcome: String, winner: String, players: Array, score: Array) -> String:
	if winner != "":
		var seat := 1 if winner == clip_name(players[1]) and winner != clip_name(players[0]) else 0
		score[seat] += 1
		return "Game %d to %s · %d–%d" % [number, winner, score[0], score[1]]
	return "Game %d: %s · %d–%d" % [number, outcome, score[0], score[1]]

## The row lit: the match's own row while the whole match is chosen, else
## the recording shown, or none (one opened from elsewhere).
func _light_current_row() -> void:
	var at := -1
	for i in _rows.size():
		var row := _rows[i]
		if _whole_match and row["kind"] == "match" and _same_match(row["entry"]): at = i
		elif _whole_match and row["kind"] == "bundle" and row["path"] == _match.get("bundle", ""): at = i
		elif not _whole_match and row["kind"] == "game" and row["path"] == current_path: at = i
		if at >= 0: break
	if at >= 0: _games.select(at)
	else: _games.deselect_all()
	_delete.disabled = _deletable().is_empty()

func _same_match(entry: Dictionary) -> bool:
	var mine: Array = _match.get("paths", [])
	var theirs: Array = entry["paths"]
	return not mine.is_empty() and mine.size() == theirs.size() and String(mine[0]) == String(theirs[0])

## A record's result ("1-0", "0-1", "1/2-1/2"), "" when it has none.
static func _result_in(parsed: Dictionary) -> String:
	var records: Array = parsed.get("records", [])
	for i in range(records.size() - 1, maxi(-1, records.size() - 8), -1):
		if records[i].kind == "result": return String(records[i].data.get("result", ""))
	return ""

## How the list names the recording at [param path]: its row's words, a
## game of a match with the match's players before them.
func _row_words(path: String) -> String:
	var at := _row_of(path)
	if at < 0: return MpnPlayer.listed_name(path)
	var entry: Dictionary = _rows[at]["entry"]
	if entry.is_empty(): return _games.get_item_text(at)
	var players: Array = entry["players"]
	return "%s vs %s · %s" % [clip_name(players[0]), clip_name(players[1]), game_words(entry, int(_rows[at]["at"]))]

## The list row of the recording at [param path], or -1.
func _row_of(path: String) -> int:
	for i in _rows.size():
		if _rows[i]["kind"] == "game" and _rows[i]["path"] == path: return i
	return -1

## A row clicked opens its recording, its match or its match file. ONE THAT
## CANNOT BE OPENED (MPN bug pass 2026-12-04) left its row lit over the
## recording still shown, and Delete, Watch, Move list and Export all acted
## on that other recording: the row of the one shown is lit again.
func _choose_game(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	var row := _rows[index]
	match row["kind"]:
		"bundle": open_bundle(String(row["path"]))
		"match":
			var entry: Dictionary = row["entry"]
			if open_record(String((entry["paths"] as Array)[0])): _show_match(entry, 0, true)
		_:
			var entry: Dictionary = row["entry"]
			if open_record(String(row["path"])) and not entry.is_empty(): _show_match(entry, int(row["at"]), false)
	_light_current_row()

## The game shown is game [param at] of [param entry]'s match; [param
## whole]: the match's own row was chosen.
func _show_match(entry: Dictionary, at: int, whole: bool) -> void:
	_match = {"players": entry["players"], "score": entry["score"], "games": match_games(entry),
		"paths": (entry["paths"] as Array).duplicate(), "bundle": ""}
	_whole_match = whole
	_embedded.set_match(_match["games"], at)
	_dress()

## The title and the buttons for what is shown.
func _dress() -> void:
	_watch.text = "Watch match" if _whole_match else "Watch duel"
	_export.text = "Export match…" if _whole_match else "Export…"
	if document.is_empty(): return
	var headers: Dictionary = document.headers
	if _whole_match:
		var players: Array = _match["players"]
		var score: Array = _match["score"]
		_title.text = "%s  vs  %s  ·  match %d–%d" % [clip_name(players[0]), clip_name(players[1]), int(score[0]), int(score[1])]
	else:
		_title.text = "%s  vs  %s" % [clip_name(headers["Player.P1"]), clip_name(headers["Player.P2"])]
	_notice.text = "%s · %s\nPublic observations, not a complete rules replay. %s" % [clip_name(started_words(headers.Started)),
		clip_name(_text_or(headers.get("RulesProfile"), "Rules not specified")),
		"Finished." if document.finished else "Incomplete / stopped: no final result recorded."]

## When the recording shown began, on the player's own clock as its row in
## the list says it ("2026-12-16 20:52:11"; bug campaign 2026-12-22: the
## line over the table still said the file's UTC time); what is no whole UTC
## time, as written.
static func started_words(started: Variant) -> String:
	var said := str(started)
	return LocalClock.local(said).replace("T", " ") if LocalClock.is_utc(said) else said


## What Delete would remove: the recording shown, every recording of the
## match chosen, or the match file chosen; [] for a file opened from
## elsewhere.
func _deletable() -> Array[String]:
	var out: Array[String] = []
	if _whole_match and String(_match.get("bundle", "")) != "":
		if _bundles.has(String(_match["bundle"])): out.append(String(_match["bundle"]))
	elif _whole_match:
		for path in _match.get("paths", []):
			if _paths.has(String(path)): out.append(String(path))
	elif _paths.has(current_path): out.append(current_path)
	return out

## What the screen says of the folder's bound ([constant
## MpnArchive.KEEP_RECORDS], [constant MpnArchive.KEEP_BYTES]).
static func kept_words() -> String:
	return "The newest %d recordings are kept, up to %d MB; older ones are removed as new duels are recorded." \
		% [MpnArchive.KEEP_RECORDS, MpnArchive.KEEP_BYTES >> 20]

## DELETE (campaign of 2026-11-26): what is chosen, asked first — the
## recording shown, a match's recordings, or a match file; only of the
## list — a file opened from elsewhere (Open MPN…) is not this screen's to
## remove. Cancel holds the focus when the question opens.
func ask_delete() -> Control:
	var going := _deletable()
	if going.is_empty(): return null
	_embedded.stop()
	var title := "Delete this recording?"
	var words := "%s will be removed from your recordings. This cannot be undone." % _row_words(going[0])
	if _whole_match and String(_match.get("bundle", "")) != "":
		title = "Delete this match file?"
		words = "%s will be removed from your recordings. This cannot be undone." % clip_name(going[0].get_file())
	elif _whole_match:
		title = "Delete this match?"
		words = "Its %d recordings will be removed from your recordings. This cannot be undone." % going.size()
	return UiChrome.action_popup(self, title, words, [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Delete", "name": "Delete", "callable": delete_current}])

func ask_delete_all() -> Control:
	if _paths.is_empty() and _bundles.is_empty(): return null
	_embedded.stop()
	return UiChrome.action_popup(self, "Delete all recordings?", delete_all_words(_paths.size(), _bundles.size()), [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Delete all", "name": "DeleteAll", "callable": delete_all}])

## Delete all's question: the recordings and the match files it removes.
static func delete_all_words(recordings: int, bundles: int) -> String:
	var files := "%d match file%s" % [bundles, "" if bundles == 1 else "s"]
	if bundles == 0:
		return "All %d of your recordings will be removed. This cannot be undone." % recordings if recordings != 1 \
			else "Your one recording will be removed. This cannot be undone."
	if recordings == 0:
		return "Your %s will be removed. This cannot be undone." % files
	if recordings == 1:
		return "Your one recording and your %s will be removed. This cannot be undone." % files
	return "All %d of your recordings and your %s will be removed. This cannot be undone." % [recordings, files]

func delete_current() -> bool:
	var going := _deletable()
	var removed := 0
	for path in going:
		if MpnArchive.delete(path, _folder()): removed += 1
	if going.is_empty() or removed < going.size():
		_notice.text = "The recording could not be deleted."
		refresh()
		return false
	_closed_record("The recording was deleted." if going.size() == 1 and not going[0].ends_with(".zip") \
		else "The match was deleted." if going.size() > 1 else "The match file was deleted.")
	return true

func delete_all() -> int:
	var recordings := MpnArchive.files(archive_directory).size()
	var bundles := MpnArchive.bundles(archive_directory).size()
	var removed := MpnArchive.delete_all(_folder())
	var left_recordings := MpnArchive.files(archive_directory).size()
	var left_bundles := MpnArchive.bundles(archive_directory).size()
	var gone := recordings - left_recordings
	var gone_bundles := bundles - left_bundles
	var words := "%d recording%s deleted." % [gone, "" if gone == 1 else "s"]
	if gone_bundles > 0:
		words = "%d recording%s and %d match file%s deleted." % [gone, "" if gone == 1 else "s", gone_bundles, "" if gone_bundles == 1 else "s"]
	var left := left_recordings + left_bundles
	if left > 0: words += " %d could not be deleted." % left
	if not document.is_empty() and not FileAccess.file_exists(current_path): _closed_record(words)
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
	_embedded.close_document()
	document = {}
	current_path = ""
	cursor = 0
	# New empty values, never clear(): a watched duel may share them.
	_state = {}
	_checkpoints = {}
	_names = {}
	_match = {}
	_whole_match = false
	_export.disabled = true
	_watch.disabled = true
	_moves.disabled = true
	_dress()
	_title.text = "Choose a recording"
	_notice.text = words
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
	if _games.is_visible_in_tree() and not _rows.is_empty(): _games.grab_focus()
	else:
		for child in _delete.get_parent().get_children():
			if child is Button and not (child as Button).disabled:
				(child as Button).grab_focus()
				break

## A recording, or a match file ([method open_bundle]), opened on the
## player; true when it could be read. A recording opened from here on is
## a game of its own until [method _show_match] says otherwise.
## [param read]: what Open MPN…'s check already read of the file ([method
## MpnFiles.examine]) — opened as it is, so a large file is not read and
## parsed again on this frame (the bug-fix campaign 2026-12-18: 2.1 s for
## a 17.8 MB record); empty, the file is read here.
func open_record(path: String, read: Dictionary = {}) -> bool:
	if MpnMatch.is_bundle(path) or path.get_extension().to_lower() == "zip":
		return open_bundle(path, read)
	var parsed := read if read.has("records") else MpnArchive.read(path)
	if String(parsed.get("error", "")) != "":
		_notice.text = String(parsed.error)
		ask_repair(path)
		return false
	_match = {}
	_whole_match = false
	_embedded.set_match([], 0)
	_open_document(parsed, path)
	_embedded.open_document(document, path, 0, {"checkpoints": _checkpoints, "names": _names})
	_embedded.take_ring()
	return true

## A RECORDING CUT OFF (campaign 2026-12-18, builder-067; the owner: "do:
## … a repair tool for a recording cut off by a crash"). One of the list's
## own recordings that does not open only because its last line is
## unfinished — the game stopped while writing it — is said as such, and
## Repair is asked, Cancel first, as Delete asks ([method
## MpnArchive.repair]: every whole line kept, the end marked, the cut file
## kept beside it). A recording damaged elsewhere, and a file opened from
## elsewhere, keep the reader's own words. The question, or null.
func ask_repair(path: String) -> Control:
	if not _paths.has(path) or not is_inside_tree():
		return null
	var told := MpnArchive.diagnose(path)
	if String(told.get("error", "")) != "":
		return null
	_notice.text = "This recording was cut off in the middle of its last line, as when the game stops while writing it."
	_embedded.stop()
	return UiChrome.action_popup(self, "Repair this recording?",
		"%s ends in the middle of a line, as when the game stops while writing it. Repair keeps its %d whole events, marks where it was cut off and keeps the cut file beside it."
			% [_row_words(path), int(told.kept_events)], [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Repair", "name": "Repair", "callable": repair_recording.bind(path)}])


## REPAIR, asked ([method ask_repair]): the recording at [param path]
## repaired in its place, then opened there and its row lit.
func repair_recording(path: String) -> bool:
	var done := MpnArchive.repair(path, _folder())
	if String(done.error) != "":
		_notice.text = "The recording could not be repaired. " + String(done.error)
		return false
	refresh()
	var row := _row_of(path)
	if row >= 0:
		_choose_game(row)
	else:
		open_record(path)
	_notice.text = "The recording was repaired: its %d whole events were kept and the unfinished last line was left out. The cut file is kept beside it." % int(done.kept_events)
	return true


func _open_document(parsed: Dictionary, path: String) -> void:
	close_move_list()
	document = parsed
	current_path = path
	_export.disabled = false
	_watch.disabled = false
	_moves.disabled = false
	# The record folded once ([method fold_document]), for its checkpoints
	# and the names its handles had.
	var read := fold_document(document.records)
	_checkpoints = read.checkpoints
	_names = read.names
	_state = {}
	cursor = 0
	_dress()
	_light_current_row()

## A MATCH FILE OPENED (campaign 2026-12-17): read whole as the untrusted
## file it is ([method MpnMatch.read_bundle]; nothing of it is written
## anywhere), its games on the player as a match, the first shown. A file
## that is not one is said on the notice, and the game shown stays.
## [param given]: the match file as Open MPN…'s check already read it.
func open_bundle(path: String, given: Dictionary = {}) -> bool:
	var read := given if given.has("games") else MpnMatch.read_bundle(path)
	if String(read["error"]) != "":
		_notice.text = String(read["error"])
		return false
	var games: Array[Dictionary] = []
	var first: Dictionary = (read["games"] as Array)[0]["parsed"]
	var players := [clip_name(first.headers.get("Player.P1", "")), clip_name(first.headers.get("Player.P2", ""))]
	var score := [0, 0]
	var draws := 0
	for game: Dictionary in read["games"]:
		var parsed: Dictionary = game["parsed"]
		var number := MpnMatch.game_number(String(game["name"]))
		var result := _result_in(parsed)
		var winner := ""
		var outcome := "a draw" if result == "1/2-1/2" else "no result"
		if result == "1-0" or result == "0-1":
			winner = clip_name(parsed.headers.get("Player.P1" if result == "1-0" else "Player.P2", ""))
			outcome = "%s won" % winner
		elif result == "1/2-1/2": draws += 1
		games.append({"document": parsed, "bytes": game["bytes"], "name": String(game["name"]),
			"path": "", "title": "Game %d" % number, "after": _after_words(number, outcome, winner, players, score)})
	_open_document(first, path)
	_match = {"players": players, "score": [score[0], score[1], draws], "games": games, "paths": [], "bundle": path}
	_whole_match = true
	_embedded.set_match(games, 0)
	_embedded.open_match_game(0)
	_dress()
	_light_current_row()
	_embedded.take_ring()
	return true

## The player moved: the screen's record is where it is.
func _follow(index: int) -> void:
	cursor = index
	_state = _embedded._state

## Another game of the match opened in the player (its own button).
func _follow_game(_at: int) -> void:
	document = _embedded.document
	_checkpoints = _embedded._checkpoints
	_names = _embedded._names
	if String(_match.get("bundle", "")) == "": current_path = _embedded.current_path
	cursor = _embedded.cursor
	_state = _embedded._state
	_dress()
	_light_current_row()

func _show_info() -> void:
	if document.is_empty(): return
	UiChrome.explain_popup(self, "Game information", header_words(document), INFO_WIDTH)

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
		"life":
			# MPN 0.3: life gained, lost or paid other than by damage or
			# mana burn; an unknown cause is told by the change's sign.
			var change: Variant = data.get("change")
			var moved: bool = change is float or change is int
			var verb := "gains" if moved and change > 0 else "loses"
			if verb == "loses" and data.get("cause") is String and data.cause == "payment": verb = "pays"
			return "%s %s %s life" % [player, verb, _number_text(absf(change) if moved else null)]
		"attack":
			var attackers: Variant = data.get("objects")
			# Room left for the count: ", … +4096".
			return "%s attacks: %s" % [player, _object_list(attackers if attackers is Array else [], state, headers, names, chars - player.length() - 24)]
		"regenerate": return "%s regenerates" % subject
		"damage":
			# A source the record could not name (a spell gone from the chain
			# as its damage landed) is left out: "Bob: 3 damage".
			var hit := "%s: %s damage" % [_object_label(data.get("target", ""), state, headers, names), _number_text(data.get("amount"))]
			var source: Variant = data.get("source", "")
			return hit if source is String and source == "" else "%s → %s" % [_object_label(source, state, headers, names), hit]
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

## INFO, BOUNDED (MPN bug pass 2026-12-04): every header's whole JSON went
## into one wrapped label — up to some 31 MB of headers, a popup taller
## than any screen. The record's own Notation first (MPN/0.1 to 0.3), then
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
		var line := "%s: %s" % [clip_name(key), clip_text(_header_value(headers[key]), VALUE_CHARS)]
		var cost := info_lines(line)
		# The last line kept for the count when more follow.
		if used + cost > lines - (1 if rest > 1 else 0): break
		out.append(line)
		used += cost
		rest -= 1
	if rest > 0: out.append("… +%d more" % rest)
	return "\n".join(out)

## A header's value as its JSON, a whole number written whole: JSON's
## numbers are read as floats, and Info said "Game: 1.0" (mpn-7,
## campaign 2026-12-17).
static func _header_value(value: Variant) -> String:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e15:
		return str(int(value))
	return JSON.stringify(value)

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

## The record at [param index] on the player (and so here, [method _follow]).
func seek(index: int) -> void:
	if document.is_empty(): return
	_embedded.seek(index)

func _record_count() -> int:
	return document.get("records", []).size()

func _open_picker() -> void:
	_embedded.stop()
	# The list read again first: a file brought in on the web is a copy in
	# the folder, listed and lit like the others.
	# What the check read is opened, never read again ([method open_record]).
	var opened := func(path: String, read: Dictionary) -> bool:
		refresh()
		return open_record(path, read)
	MpnFiles.choose(self, opened, true)

## Export… a recording; Export match… the match chosen as one file — a
## match file chosen is saved as it is.
func _export_picker() -> void:
	if document.is_empty(): return
	_embedded.stop()
	if _whole_match and String(_match.get("bundle", "")) != "":
		var bundle := String(_match["bundle"])
		MpnFiles.export_bytes(self, FileAccess.get_file_as_bytes(bundle), bundle.get_file())
	elif _whole_match:
		var paths: Array[String] = []
		paths.assign(_match["paths"])
		MpnFiles.export_match(self, paths)
	else: MpnFiles.export_bytes(self, FileAccess.get_file_as_bytes(current_path), current_path.get_file())

## WATCH DUEL / WATCH MATCH: the player full screen, at the game and the
## record shown; back here at the game and the record it left.
## THE RING GOES WITH THE DUEL AND COMES BACK (bug campaign 2026-12-02):
## the full-screen player's Play has it while watching — shown as Watch's
## was, hidden after a click — and Watch has it again after.
func watch_duel() -> void:
	if document.is_empty() or is_instance_valid(_player): return
	_embedded.stop()
	var holder := get_viewport().gui_get_focus_owner()
	var hidden := holder == null or not holder.has_focus(true)
	_player = MpnPlayer.new()
	get_parent().add_child(_player)
	if not _match.is_empty():
		_player.set_match(_match["games"], _embedded.match_index)
	_player.open_document(document, _embedded.current_path, _embedded.cursor, {"checkpoints": _checkpoints, "names": _names})
	_player.current_bytes = _embedded.current_bytes
	_player.current_name = _embedded.current_name
	_player.closed.connect(func(index: int) -> void:
		var now := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		var ring_hidden := now == null or not now.has_focus(true)
		show()
		if is_instance_valid(_player) and _player.match_index != _embedded.match_index and _player.match_index >= 0:
			_embedded.open_match_game(_player.match_index)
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
	_embedded.stop()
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
	# back: the move list closed, else the popup over the viewer, else the
	# card or pile looked at on the player, else Back.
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
		elif _embedded._table.inspection_open():
			_embedded._table.dismiss_inspection()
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

## Left, Right, Home, End, Space, − and + are the player's ([method
## MpnPlayer._unhandled_key_input]); here only the move list's Escape.
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_move_list): return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_move_list()
		get_viewport().set_input_as_handled()


# --- campaign 2026-12-18 (oprof): one player's games ---
## THE PLAYERS' FILTER at the head of the list: "Everyone", or one player
## ([PlayerProfiles]) — then only the recordings on that player's list of
## games ([method DuelRecordBook.game_names]) are listed, and no match file.
## Hidden while there is no player. Delete all waits for "Everyone" (it
## removes every recording, not only those shown).
var player_filter := ""
var _player_filter: OptionButton
const EVERYONE := "Everyone"


## Show only the games of player [param id] ("" everyone), [param path]
## opened when it is one of them, else the newest.
func show_player(id: String, path := "") -> void:
	player_filter = id if not PlayerProfiles.by_id(id).is_empty() else ""
	refresh()
	open_row(path)


## The recording at [param path] opened when it is listed, else — with none
## of the list open — the newest.
func open_row(path := "") -> void:
	var row := _row_of(path) if path != "" else -1
	if row >= 0:
		_choose_game(row)
	elif not _paths.has(current_path):
		open_newest()


func _filter_by_player() -> void:
	if _player_filter == null: return
	# The players switched off (campaign 2026-12-20, iprof): no filter,
	# everyone's games, as before them.
	if not PlayerProfiles.enabled():
		player_filter = ""
		_player_filter.visible = false
		return
	if PlayerProfiles.by_id(player_filter).is_empty(): player_filter = ""
	_player_filter.clear()
	_player_filter.add_item(EVERYONE)
	_player_filter.set_item_metadata(0, "")
	for player in PlayerProfiles.all():
		_player_filter.add_icon_item(ProfileEmblem.icon_of(player), String(player["name"]))
		_player_filter.set_item_metadata(_player_filter.item_count - 1, String(player["id"]))
		if String(player["id"]) == player_filter: _player_filter.select(_player_filter.item_count - 1)
	if player_filter == "": _player_filter.select(0)
	_player_filter.visible = _player_filter.item_count > 1
	if player_filter == "": return
	var mine := DuelRecordBook.game_names(player_filter)
	var kept: Array[String] = []
	for path in _paths:
		if mine.has(path.get_file()): kept.append(path)
	_paths = kept
	_bundles = [] as Array[String]
# --- end campaign 2026-12-18 (oprof) ---
