class_name MpnPlayer
extends Control
## [QoL] Recorded observations in the duel's own graphics. This clock moves
## through records, never through a Magic engine. No game actions are replayed.
##
## THE PLAYER LIKE THE GAME (campaign 2026-12-17, the owner's picks): the
## table is the duel's ([MpnDuelTable]): hand windows, the Situation Bar,
## the Showcase, the Combat window, what happened shown on the table, the
## log window one click away. The speed is a box of six (.25× to 8×), −
## and + step it, and it is remembered ([constant SPEED_SETTING], the
## replay's own key); "By event" (on) lets a cast or combat damage stand
## longer than a tap. A WHOLE MATCH: [member match_games] puts a button a
## game in the toolbar and a card between two games ("Game 1 to Alice ·
## 1–0"), and Play runs on into the next game. Inside Past Games the player
## is [member embedded]: no History, Info or Export of its own.

signal closed(index: int)
## The record shown is now [param index] (a step, a seek, Play).
signal moved(index: int)
## Game [param index] of [member match_games] opened in the player.
signal game_opened(index: int)
var document := {}
var cursor := -1
var current_path := ""
## The record's own bytes and name when it came out of a match file:
## Export saves them ([method _export_record]).
var current_bytes := PackedByteArray()
var current_name := ""
var _state := {}
var _turns: Array[int] = []
## Record index -> folded state and handle -> last name, as [method
## PastGamesScreen.fold_document] gives them; never edited in place.
var _checkpoints := {}
var _names := {}
var _table: MpnDuelTable
var _stage: Control
var _play: Button
var _slider: HSlider
var _caption: Label
var _position: Label
var _timer: Timer
var _changing := false

## The speeds offered; one step at 1× stands [constant BEAT] seconds.
const SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
const BEAT := 0.7
## The replay's own speed memory: a key of its own, nothing of the duel's.
const SPEED_SETTING := "mpn_replay_speed"
var speed := 1.0
## "By event": a cast or combat damage stands longer than a tap.
var paced := true
var _speed_box: OptionButton
var _pace_button: Button
var _playing := false
## Inside Past Games: no History, Info or Export (the screen has its own).
var embedded := false
## `func() -> bool`: true while something over the player holds the keys
## (Past Games' move list or a question over it): no step moves under it.
var keys_held := Callable()
var _info_button: Button
var _export_button: Button
var _history_button: Button
## A WHOLE MATCH: its games in play order, each `{"title", "after"}` and
## either `"path"` (a recording) or `"document"`, `"bytes"` and `"name"`
## (a game out of a match file); [member match_index] the one shown.
var match_games: Array[Dictionary] = []
var match_index := -1
var _match_row: HBoxContainer
var _between: Control
var _between_words: Label
## The record the log window has told last, and its last line.
var _log_through := -1
var _log_last := ""
## The most lines the log window is filled with at once.
const LOG_LINES := 200

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var stage := Control.new()
	_stage = stage
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	layout.add_child(stage)
	_table = MpnDuelTable.new()
	stage.add_child(_table)
	_table.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_table.visible = false
	_table.log_toggled.connect(set_log)
	stage.resized.connect(_fit_table)
	_fit_table.call_deferred()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	var footer := UiChrome.panel_around(body, 8)
	layout.add_child(footer)
	# The Situation Bar carries the words while the table is shown; this
	# line says only what stands in the table's place (nothing open yet, a
	# refusal, a file that cannot be read).
	_caption = UiChrome.body_label("Choose an MPN recording.", 17)
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_caption)
	_slider = HSlider.new()
	_slider.step = 1
	_slider.value_changed.connect(func(value: float) -> void:
		if not _changing:
			stop()
			seek(int(value)))
	body.add_child(_slider)
	# One row where it fits; narrower (an upright canvas, a long match's
	# games) it wraps ([PastGamesScreen]'s bar does too).
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 6)
	controls.add_theme_constant_override("v_separation", 4)
	body.add_child(controls)
	controls.add_child(_button("|<", func() -> void: step_to(0), "First observation"))
	controls.add_child(_button("< Turn", func() -> void: jump_turn(-1), "Previous recorded turn"))
	controls.add_child(_button("<", func() -> void: step_to(cursor - 1), "Previous observation · Left"))
	_play = _button("Play", toggle_play, "Play / pause · Space")
	controls.add_child(_play)
	controls.add_child(_button(">", func() -> void: step_to(cursor + 1), "Next observation · Right"))
	controls.add_child(_button("Turn >", func() -> void: jump_turn(1), "Next recorded turn"))
	controls.add_child(_button(">|", func() -> void: step_to(_count() - 1), "Last observation"))
	# THE SPEED (the owner, 2026-12-17: "Play speed should also be able to
	# be controlled!").
	_speed_box = OptionButton.new()
	for value in SPEEDS: _speed_box.add_item(speed_text(value))
	_speed_box.tooltip_text = "Playback speed · − slower, + faster"
	_speed_box.item_selected.connect(func(index: int) -> void: set_speed(SPEEDS[index]))
	controls.add_child(_speed_box)
	_pace_button = OriginalDialog.button("By event", Vector2(46, 30))
	_pace_button.toggle_mode = true
	_pace_button.set_pressed_no_signal(paced)
	_pace_button.tooltip_text = "Paced by event: a cast or combat damage stays on the table longer than a tap"
	_pace_button.toggled.connect(func(on: bool) -> void: paced = on)
	controls.add_child(_pace_button)
	_match_row = HBoxContainer.new()
	_match_row.add_theme_constant_override("separation", 2)
	_match_row.hide()
	controls.add_child(_match_row)
	_position = UiChrome.body_label("", 14)
	_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_position.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	controls.add_child(_position)
	_info_button = _button("Info", _info, "Recording information and playback limits")
	controls.add_child(_info_button)
	_export_button = _button("Export", _export_record, "Save a copy of this MPN")
	controls.add_child(_export_button)
	_history_button = _button("History", close_player, "Back to Past Games · Esc")
	controls.add_child(_history_button)
	for button in [_info_button, _export_button, _history_button]: button.visible = not embedded
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = BEAT
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_build_between()
	var kept: Variant = Settings.get_value(SPEED_SETTING, 1.0)
	set_speed(float(kept) if kept is float or kept is int else 1.0, false)

func _fit_table() -> void:
	if _stage.size.x <= 0 or _stage.size.y <= 0: return
	# The original duel furniture has a fixed card/panel minimum height.
	# Fit the whole table above the toolbar, never clip the lower life panel
	# or battlefield. No live-duel dimensions or user settings are changed.
	var factor := minf(1.0, minf(_stage.size.x / 1280.0, _stage.size.y / 800.0))
	_table.scale = Vector2.ONE * factor
	_table.size = _stage.size / factor
	if _between != null and _between.visible: _center_between()

func _button(label: String, action: Callable, hint: String) -> Button:
	var button := OriginalDialog.button(label, Vector2(46, 30))
	button.tooltip_text = hint
	button.pressed.connect(action)
	return button

## Plain crisp words in the body face and ink, no seat behind them.
static func _plain(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	var font := GameSkin.font("font_body")
	if font != null: label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", UiChrome.INK)
	return label

## A recording's date and time: its file is named for them in UTC
## (`YYYYMMDDTHHMMSSZ-…`), and they are shown on the player's own clock
## ([LocalClock]; the owner, 2026-12-22), "2026-12-16 20:52:11" an hour
## east — as written when the name is no time that exists; another file's
## name.
static func listed_name(path: String) -> String:
	var filename := path.get_file()
	if filename.length() >= 16 and filename[8] == "T" and filename[15] == "Z":
		var utc := "%s-%s-%sT%s:%s:%sZ" % [filename.substr(0, 4), filename.substr(4, 2), filename.substr(6, 2), filename.substr(9, 2), filename.substr(11, 2), filename.substr(13, 2)]
		return LocalClock.local(utc).trim_suffix("Z").replace("T", " ")
	return filename

## "2×", ".5×", ".25×".
static func speed_text(value: float) -> String:
	if value >= 1.0: return "%d×" % int(value)
	return ("%s×" % str(value)).trim_prefix("0")

## The speed nearest [param value] of [constant SPEEDS]; remembered when
## [param keep] ([constant SPEED_SETTING]).
func set_speed(value: float, keep := true) -> void:
	var at := 0
	for i in SPEEDS.size():
		if absf(SPEEDS[i] - value) < absf(SPEEDS[at] - value): at = i
	speed = SPEEDS[at]
	_speed_box.select(at)
	_table.cues.seconds = BEAT / speed
	if keep and Settings.get_value(SPEED_SETTING, 1.0) != speed: Settings.set_value(SPEED_SETTING, speed)

func change_speed(steps: int) -> void:
	set_speed(SPEEDS[clampi(SPEEDS.find(speed) + steps, 0, SPEEDS.size() - 1)])

## How long the step at [param index] stands: one beat at the speed, and
## by event, longer for what changes the game, shorter for a tap.
func step_seconds(index: int) -> float:
	var weight := 1.0
	if paced and index >= 0 and index < _count():
		var record: Dictionary = document.records[index]
		match record.kind:
			"cast", "activate", "attack", "result": weight = 1.8
			"damage", "die", "block", "land", "regenerate": weight = 1.4
			"tap", "untap", "mana", "draw": weight = 0.45
			"state": weight = 0.8 if record.data.has("step") else 0.35
	return BEAT / speed * weight

func open_record(path: String, index := 0) -> bool:
	var parsed := MpnArchive.read(path)
	if parsed.error != "":
		stop()
		_caption.text = parsed.error
		return false
	open_document(parsed, path, index)
	return true

## [param history] is the record's fold when the caller has it already
## ([method PastGamesScreen.fold_document]: its checkpoints and names);
## otherwise the record is folded here, once.
func open_document(parsed: Dictionary, path := "", index := 0, history := {}) -> void:
	stop()
	hide_between()
	document = parsed
	current_path = path
	current_bytes = PackedByteArray()
	current_name = ""
	cursor = -1
	_state = {}
	_turns.assign([0])
	var turn := -1
	for i in _count():
		var record: Dictionary = document.records[i]
		if record.kind == "state" and record.data.has("turn"):
			if i > 0 and int(record.data.turn) != turn: _turns.append(i)
			turn = int(record.data.turn)
	if not history.get("checkpoints") is Dictionary or not history.get("names") is Dictionary:
		history = PastGamesScreen.fold_document(document.records)
	_checkpoints = history.checkpoints
	_names = history.names
	_changing = true
	_slider.max_value = maxi(0, _count() - 1)
	_changing = false
	seek(index)

## Nothing open: the table put away, [param words] in its place.
func close_document(words := "Choose an MPN recording.") -> void:
	stop()
	hide_between()
	set_log(false)
	document = {}
	current_path = ""
	cursor = -1
	_state = {}
	match_games.clear()
	match_index = -1
	_dress_match_row()
	_table.visible = false
	_caption.visible = true
	_caption.text = words
	_position.text = ""

func seek(index: int) -> void:
	if document.is_empty(): return
	index = clampi(index, 0, _count() - 1)
	var before := _state
	var one_on := index == cursor + 1 and not before.is_empty()
	if one_on: _table.cues.remember()
	else: _table.cues.forget()
	# A step folds the one record; End or any other seek folds from the
	# nearest checkpoint, or from the state shown when that is nearer — it
	# folded from record 1 when no checkpoint had been passed yet (MPN bug
	# pass 2026-12-04). Nothing is edited in place.
	_state = PastGamesScreen.fold_to(document.records, _checkpoints, _state, cursor, index)
	cursor = index
	hide_between()
	_table.dismiss_inspection()
	var refusal := MpnProjection.refusal(_state)
	_table.visible = refusal == ""
	_caption.visible = refusal != ""
	var record: Dictionary = document.records[cursor]
	if refusal == "":
		_table.present(_state, document.headers)
		_table.say(bar_words(record, _state, document.headers, document.finished, _names))
		_table.showcase(_actor(cursor))
		_follow_log(one_on)
		if one_on:
			_table.cues.seconds = step_seconds(cursor)
			_table.cues.show_record(document.records, cursor, before, _state, document.headers)
	else: stop()
	var caption := PastGamesScreen.event_label(record, _state, document.headers, document.finished, _names)
	_caption.text = caption.replace("\n", " ") if refusal == "" else refusal
	_caption.tooltip_text = caption
	_position.text = "%d/%d · Turn %d · %s" % [cursor + 1, _count(), int(_state.turn), PastGamesScreen.clip_name(_state.step).replace("_", " ")]
	_position.tooltip_text = "Read-only public history. Unrecorded information is omitted."
	_changing = true
	_slider.value = cursor
	_changing = false
	if cursor == _count() - 1 and not (_playing and _next_game_waits()): stop()
	moved.emit(cursor)

func step_to(index: int) -> void:
	stop()
	seek(index)

func jump_turn(direction: int) -> void:
	stop()
	if direction > 0:
		for index in _turns:
			if index > cursor:
				seek(index)
				return
		seek(_count() - 1)
	else:
		for i in range(_turns.size() - 1, -1, -1):
			if _turns[i] < cursor:
				seek(_turns[i])
				return
		seek(0)

func toggle_play() -> void:
	if document.is_empty(): return
	if _playing:
		stop()
		return
	if cursor == _count() - 1: seek(0)
	_play.text = "Pause"
	_playing = true
	_timer.start(step_seconds(cursor))

func stop() -> void:
	_playing = false
	if _timer != null: _timer.stop()
	if _play != null: _play.text = "Play"

func _tick() -> void:
	if not _playing: return
	if _table.inspection_open():
		_timer.start(0.2)
		return
	# A MATCH PLAYS ON: the card between two games, then the next game.
	if _between.visible and _next_game_waits():
		open_match_game(match_index + 1)
		_play.text = "Pause"
		_playing = true
		_timer.start(step_seconds(cursor))
		return
	if cursor + 1 < _count():
		seek(cursor + 1)
		if _playing: _timer.start(step_seconds(cursor))
	elif _next_game_waits():
		show_between(String(match_games[match_index].get("after", "")))
		_timer.start(BEAT * 4.0 / speed)
	else: stop()

func _next_game_waits() -> bool:
	return match_index >= 0 and match_index + 1 < match_games.size()

func _count() -> int:
	return document.get("records", []).size()

## A record's handles in a caption (" [o12]"), built as the script loads
## and only read after.
static var _unmarked := RegEx.create_from_string(" \\[[^\\]\\n]*\\]")

## The Situation Bar's words for a record: the step in the duel's own
## phase names ([method DuelScreen._fe_phase_name]) and whose turn it is;
## an event in the record's own words, without the record's handles.
static func bar_words(record: Dictionary, state: Dictionary, headers: Dictionary, finished: bool, names: Dictionary, chars := PastGamesScreen.DETAIL_CHARS) -> String:
	if record.kind == "state":
		var step: int = Mtg.Step.get(String(state.get("step", "main1")).to_upper(), Mtg.Step.MAIN1)
		var seat := "P%d" % (int(state.get("active", 0)) + 1)
		return "%s: %s" % [PastGamesScreen.clip_name(headers.get("Player." + seat, seat)), DuelScreen._fe_phase_name(step)]
	var words := PastGamesScreen.event_label(record, state, headers, finished, names, chars)
	return _unmarked.sub(words, "", true).replace("\n", " ")

## The card that acted last, at or before [param index] in the same turn:
## for the Showcase. A card no longer in the state is drawn from the last
## record that showed it, never from a later one.
func _actor(index: int) -> CardInstance:
	for i in range(index, maxi(-1, index - 64), -1):
		var record: Dictionary = document.records[i]
		if record.kind == "state" and record.data.has("turn") and i < index: return null
		var data: Dictionary = record.data
		var handle: Variant = null
		match record.kind:
			"cast", "land", "activate", "enter", "die", "leave", "regenerate", "discard": handle = data.get("object")
			"attack": handle = data.objects[0] if data.get("objects") is Array and not data.objects.is_empty() else null
			"block": handle = data.get("blocker")
			"damage": handle = data.get("source")
		if not handle is String or handle == "" or handle in ["P1", "P2"]: continue
		if _state.get("objects", {}).has(handle):
			return _table.projection.find_instance(_table.projection.local_id(handle))
		for j in range(i, maxi(-1, i - 64), -1):
			var earlier: Dictionary = document.records[j]
			if earlier.kind != "state": continue
			for row in earlier.data.get("objects", []):
				if row is Dictionary and row.get("id") == handle: return _table.display_card(row)
		return null
	return null

# --- THE LOG WINDOW (the duel's own: its Log button, or L) ---

## The log window opened (filled with the record's words up to the step
## shown) or closed.
func set_log(on: bool) -> void:
	if on and not document.is_empty() and _table.visible: _fill_log()
	else:
		_table.close_log()
		_log_through = -1

func toggle_log() -> void:
	set_log(not _table.duel_log_is_open())

## One step on, one line more; any other move fills the window anew.
func _follow_log(one_on: bool) -> void:
	if not _table.duel_log_is_open():
		_log_through = -1
		return
	if not one_on or _log_through != cursor - 1:
		_fill_log()
		return
	var line := log_line(cursor)
	if line != "" and line != _log_last:
		_table.append_log(line)
		_log_last = line
	_log_through = cursor

func _fill_log() -> void:
	var lines := PackedStringArray()
	var first := maxi(0, cursor - LOG_LINES + 1)
	# The seat whose turn it was at the first line: the last record before
	# it that says so.
	var active := int(_state.get("active", 0))
	for i in range(first - 1, -1, -1):
		var said: Variant = document.records[i].data.get("active") if document.records[i].kind == "state" else null
		if said is float or said is int:
			active = int(said)
			break
	for i in range(first, cursor + 1):
		var record: Dictionary = document.records[i]
		if record.kind == "state" and (record.data.get("active") is float or record.data.get("active") is int):
			active = int(record.data.active)
		var line := log_line(i, active)
		if line != "" and (lines.is_empty() or lines[-1] != line): lines.append(line)
	_table.open_log(lines)
	_log_last = lines[-1] if not lines.is_empty() else ""
	_log_through = cursor

## The log's line for the record at [param index]: its words, a row's
## length at most; "" for a table update that is not a new step. A step's
## line names its own step, and the seat whose turn it was ([param
## active]; the state shown's when -1).
func log_line(index: int, active := -1) -> String:
	var record: Dictionary = document.records[index]
	if record.kind == "state":
		if not record.data.has("step"): return ""
		var then := {"step": record.data.step, "active": active if active >= 0 else _state.get("active", 0)}
		return bar_words(record, then, document.headers, document.finished, _names, PastGamesScreen.ROW_CHARS)
	return bar_words(record, _state, document.headers, document.finished, _names, PastGamesScreen.ROW_CHARS)

# --- A WHOLE MATCH ---

func _build_between() -> void:
	_between_words = _plain("", 30)
	_between_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var column := VBoxContainer.new()
	column.add_child(_between_words)
	_between = UiChrome.panel_around(column, 26)
	_between.z_index = 95
	_between.hide()
	_stage.add_child(_between)

## The card between two games of a match ("Game 1 to Alice · 1–0").
func show_between(text: String) -> void:
	_between_words.text = text
	_between.show()
	_center_between()

## Over the upper territory, clear of the Situation Bar at the seam.
func _center_between() -> void:
	_between.reset_size()
	_between.position = Vector2((_stage.size.x - _between.size.x) * 0.5, _stage.size.y * 0.28 - _between.size.y * 0.5).round()

func hide_between() -> void:
	if _between != null: _between.hide()

## The games of a match, one button each in the toolbar; [param at] the
## one to show.
func set_match(games: Array[Dictionary], at := 0) -> void:
	match_games = games
	match_index = clampi(at, 0, games.size() - 1) if not games.is_empty() else -1
	_dress_match_row()

func _dress_match_row() -> void:
	for child in _match_row.get_children():
		_match_row.remove_child(child)
		child.queue_free()
	_match_row.visible = match_games.size() > 1
	if match_games.size() < 2: return
	_match_row.add_child(_plain("Game", 15))
	for i in match_games.size():
		var pick := OriginalDialog.button(str(i + 1), Vector2(30, 30))
		pick.toggle_mode = true
		pick.set_pressed_no_signal(i == match_index)
		pick.tooltip_text = String(match_games[i].get("title", ""))
		pick.pressed.connect(open_match_game.bind(i))
		_match_row.add_child(pick)

func open_match_game(i: int) -> void:
	if i < 0 or i >= match_games.size(): return
	var entry := match_games[i]
	var opened := false
	if entry.get("document") is Dictionary:
		open_document(entry.document, String(entry.get("path", "")), 0)
		current_bytes = entry.get("bytes", PackedByteArray())
		current_name = String(entry.get("name", ""))
		opened = true
	else: opened = open_record(String(entry.get("path", "")))
	if opened: match_index = i
	_dress_match_row()
	if opened: game_opened.emit(i)

## Info's own words, above the record's headers. A pile lies in its recorded
## order since MPN 0.3 ([method MpnProjection._order_pile]); it said "Pile
## and hand order are not reconstructed." (campaign 2026-12-22b, bmpn-3).
const INFO_WORDS: Array[String] = [
	"Recorded public observations, not a running duel. Hidden cards remain hidden.",
	"Unrecorded combat choices, shields, effects and timing are omitted. Recorded attackers and blockers stand in the Combat window; arrows show recorded blocks and targets.",
	"Artwork and printed mana costs use your installed card catalogue when available. Recorded state and text take precedence. Hand order is not reconstructed."]

func _info() -> void:
	stop()
	var lines := PackedStringArray(INFO_WORDS)
	# The headers one paragraph under these, in the lines left ([method
	# PastGamesScreen.header_words]): each was a paragraph of its own and
	# an ordinary record's ran off the screen (MPN bug pass 2026-12-04).
	if not document.is_empty():
		lines.append(PastGamesScreen.header_words(document,
			PastGamesScreen.INFO_LINES - PastGamesScreen.info_lines("\n\n".join(lines)) - 1))
	UiChrome.explain_popup(self, "Recorded duel", "\n\n".join(lines), PastGamesScreen.INFO_WIDTH)

func _export_record() -> void:
	stop()
	if not current_bytes.is_empty(): MpnFiles.export_bytes(self, current_bytes, current_name)
	elif current_path != "": MpnFiles.export_bytes(self, FileAccess.get_file_as_bytes(current_path), current_path.get_file())

## The ring on Play (bug campaign 2026-12-02): opened with nothing focused,
## a pad's D-pad and A had nothing to move or press. [param hidden] keeps
## it unseen until a key or the pad moves it, as after a mouse click.
func take_ring(hidden := false) -> void:
	if _play != null and _play.is_visible_in_tree():
		_play.grab_focus(hidden)

func close_player() -> void:
	if embedded: return
	stop()
	closed.emit(cursor)
	queue_free()

## A controller's B is this viewer's Escape (campaign 2026-11-26): the card
## looked at put away, else the viewer closed. ESCAPE ITSELF TOO (smoothness
## campaign 2026-12-01): a key reaches every _unhandled_input before any
## _unhandled_key_input, and Options under the viewer took Escape to the
## title; a popup over the viewer (Info) is closed first. Inside Past
## Games, the screen answers it.
func _unhandled_input(event: InputEvent) -> void:
	if embedded or not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	var popup := UiChrome.open_popup(self)
	if popup != null:
		UiChrome.dismiss_popup(popup)
	elif _table.inspection_open():
		_table.dismiss_inspection()
	else:
		close_player()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo: return
	if keys_held.is_valid() and bool(keys_held.call()): return
	if Controls.button_takes(get_viewport(), event): return   # Play holds the keys from the start
	if _table.inspection_open():
		if event.keycode == KEY_ESCAPE and not embedded: _table.dismiss_inspection()
		else: return
	elif event.is_action_pressed("duel_log"):
		toggle_log()
	else:
		match event.keycode:
			KEY_LEFT: step_to(cursor - 1)
			KEY_RIGHT: step_to(cursor + 1)
			KEY_HOME: step_to(0)
			KEY_END: step_to(_count() - 1)
			KEY_SPACE: toggle_play()
			KEY_MINUS, KEY_KP_SUBTRACT: change_speed(-1)
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: change_speed(1)
			KEY_ESCAPE:
				if embedded: return
				close_player()
			_: return
	get_viewport().set_input_as_handled()
