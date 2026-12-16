class_name DuelTryMenu
extends RefCounted
## THE TRY OUT MENU (`[QoL]`, ours; the owner's pick of 2026-12-15: a listed
## feature, scope "also free play against the computer"). One more line at
## the foot of the Territory menu — `Try out: your side` on your ground,
## `Try out: <name>'s side` on the other — that opens onto ten entries, each
## acting on the side whose territory was right-clicked: put a named card
## into play or into the hand, draw, set life, add mana, untap everything,
## show the opponent's hand, and end the duel won, lost or tied.
##
## `[1997]` THE DUEL PROGRAM HAD THIS AS A DEVELOPERS' MENU IT KEPT LOCKED:
## with its cheats on, the Territory menu grew `Put a specific card IN PLAY
## (your/oppon's territory)`, `Put a specific card into your/oppon's HAND`,
## `DRAW a card into your/oppon's hand`, a life prompt, `Win`, `Tie (draw)`,
## `Show opponent's hand` — each with a your/opponent pair of keys — and the
## card windows were titled `Pick a card to put into play` / `Pick a card to
## put into hand`. Those words are kept where ours say the same thing
## ([constant PICK_PLAY], [constant PICK_HAND], `Win`, `Tie (draw)`, `Show
## opponent's hand`). Ours hangs ONE line on the menu, which is 25 lines
## tall already, and lets the territory clicked say whose side it is.
##
## WHERE ([method table_refusal]): ALWAYS in a Test hands duel — a test keeps
## no record and stakes nothing. In a FREE-PLAY duel of one person against
## the computer (the Magic Battle screen's `Free play`, the duel being the
## session itself) only while `Try out menu` is ticked behind the Duel Screen
## Options button ([method DuelScreenOptions.try_out_menu], off by default).
## NEVER at an SGManalink table, host's or guest's (the referee's game, and
## nothing here goes over the wire); never at a hotseat, a demo or a replay
## (not one person against the computer); never in a duel something holds —
## a match (a `Best of: 1` too: it is recorded as a match), a Gauntlet run,
## an adventure duel — nor an Ironman duel; never on a sub-battle's table or
## the table under it.
##
## WHAT AN ENTRY DOES is the engine's ([method MtgGame.try_out_refusal] and
## the `try_out_*` doors): this screen-side half waits for the computer's
## thinking to end ([method DuelScreen.settle_thought]), calls the door, says
## a refusal on the bar, and after the first door that acted MARKS THE DUEL
## ([method _mark]): the plaque [constant MARK] on the table, and the duel's
## game record (MPN) closed and removed — no `Export MPN` at its end, nothing
## in Past Games. `Show opponent's hand` is this screen's own (display only:
## what the computer may read does not change, rule 8) and is a use too.
## Every use writes a `Try out:` line in the duel log.

## The Territory menu's id for the line, and the first of the entries' ids
## on its submenu — above the Territory menu's own.
const LINE_ID := 899
const BASE := 900
## The plaque on the table once an entry has been used in this duel.
const MARK := "Try out used. This duel is not recorded."
## The line, on the person's own territory and on the other.
const HEAD_OWN := "Try out: your side"
const HEAD_OTHER := "Try out: %s's side"
## The card windows' titles — 1997's own (the developers' menu's prompts) —
## and the life window's words.
const PICK_PLAY := "Pick a card to put into play"
const PICK_HAND := "Pick a card to put into hand"
const LIFE_TITLE := "Set life"
const LIFE_WORDS := "Set %s's life to:"
## Under the list of the `into play` window: why a row is greyed.
const PICK_PLAY_NOTE := "A greyed card is an Aura or chooses as it enters: put it into the hand and cast it."

enum Entry { PLAY, HAND, DRAW, LIFE, MANA, UNTAP, SHOW_HAND, WIN, LOSE, TIE }

## The entries in menu order. `rule` puts a rule above the line.
const ENTRIES: Array[Dictionary] = [
	{"entry": Entry.PLAY, "label": "Put a card into play..."},
	{"entry": Entry.HAND, "label": "Put a card into the hand..."},
	{"entry": Entry.DRAW, "label": "Draw a card"},
	{"entry": Entry.LIFE, "label": "Set life..."},
	{"entry": Entry.MANA, "label": "Add mana"},
	{"entry": Entry.UNTAP, "label": "Untap everything"},
	{"entry": Entry.SHOW_HAND, "label": "Show opponent's hand", "rule": true},
	{"entry": Entry.WIN, "label": "Win", "rule": true},
	{"entry": Entry.LOSE, "label": "Lose"},
	{"entry": Entry.TIE, "label": "Tie (draw)"},
]

## The `Add mana` submenu, in the mana register's order.
const MANA: Array = [
	["White", Mtg.ManaColor.W], ["Blue", Mtg.ManaColor.U], ["Black", Mtg.ManaColor.B],
	["Red", Mtg.ManaColor.R], ["Green", Mtg.ManaColor.G], ["Colorless", Mtg.ManaColor.C],
]

const SUBMENU := "TryOutMenu"
const SUBMENU_MANA := "TryOutMana"
const WINDOW := "TryOutWindow"
## How many rows a card window lists at once (the Test hands picker's
## number): more is a list nobody reads; the search line narrows it.
const PICKER_ROWS := 400
## Where a card window keeps each name as its search compares it (the
## smoothness campaign of 2026-12-16, sduel-4): name -> its fold
## ([method CardRegistry.name_key]), made the first time the window looks
## at the name, kept while the window is open.
const FOLDED_META := &"folded_names"

## The duel screen this block belongs to ([method DuelScreen.try_out]).
## Untyped: the screen's script names this one.
var _duel
## Has an entry been used in this duel?
var used := false


func _init(duel) -> void:
	_duel = duel


# ------------------------------------------------------------- where, when --

## Why this TABLE never has the block; "" when it does. See the class note.
func table_refusal() -> String:
	if _duel == null or _duel.game == null or _duel.config == null:
		return "no duel"
	if _duel._network_opponent():
		return "a network table"
	if _duel.subgame != null or Subgame.holding(_duel.game) != null:
		return "a sub-battle"
	if _duel.config.is_test():
		return ""
	if Ironman.duel_held:
		return "an Ironman duel"
	var people := 0
	for pid in _duel.game.players.size():
		if _duel._is_human(pid):
			people += 1
	if people != 1 or _duel.game.players.size() != 2:
		return "not one person against the computer"
	if not _duel.is_inside_tree() or _duel.get_tree().current_scene != _duel \
			or _duel.leave_title != "" or _duel.config.record_match != "":
		return "a duel something holds"
	if not DuelScreenOptions.try_out_menu():
		return "switched off"
	return ""


## Has the duel begun (the coin and the opening hands are behind it) and
## not ended?
func running() -> bool:
	if _duel == null or _duel.game == null:
		return false
	var game: MtgGame = _duel.game
	return not _duel._toss_active and game.turn_number >= 1 and not game.mulligan_open \
		and not game.game_over


## Is the block on this table's Territory menu now?
func offered() -> bool:
	return table_refusal() == "" and running()


# ---------------------------------------------------------------- the menu --

## Hang the line on [param menu], the Territory menu being built for the
## territory of seat [param pid]. Nothing unless [method offered].
func add_entries(menu: PopupMenu, pid: int) -> void:
	if not offered():
		return
	var sub := menu.get_node_or_null(SUBMENU) as PopupMenu
	if sub == null:
		sub = _styled(menu)
		sub.name = SUBMENU
		sub.id_pressed.connect(_on_entry_pressed)
		menu.add_child(sub)
	sub.clear()
	for row in ENTRIES:
		var entry := int(row["entry"])
		var id := BASE + entry
		if bool(row.get("rule", false)):
			sub.add_separator()
		match entry:
			Entry.MANA:
				sub.add_submenu_node_item(String(row["label"]), _mana_menu(sub, menu), id)
			Entry.SHOW_HAND:
				sub.add_check_item(String(row["label"]), id)
				sub.set_item_checked(sub.get_item_index(id), _hand_shown())
			_:
				sub.add_item(String(row["label"]), id)
	menu.add_separator()
	menu.add_submenu_node_item(_head(pid), sub, LINE_ID)


## The line's words for the territory of seat [param pid].
func _head(pid: int) -> String:
	if _duel._is_human(pid) and pid == int(_duel._viewing_seat()):
		return HEAD_OWN
	return HEAD_OTHER % String(_duel.game.players[pid].player_name)


## A menu wearing [param like]'s stone, ink and letters.
static func _styled(like: PopupMenu) -> PopupMenu:
	var sub := PopupMenu.new()
	sub.add_theme_stylebox_override("panel", like.get_theme_stylebox("panel"))
	sub.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	sub.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	sub.add_theme_font_size_override("font_size", 14)
	if like.has_theme_font_override("font"):
		sub.add_theme_font_override("font", like.get_theme_font("font"))
	return sub


## The `Add mana` submenu, made once and kept under [param parent].
func _mana_menu(parent: PopupMenu, like: PopupMenu) -> PopupMenu:
	var sub := parent.get_node_or_null(SUBMENU_MANA) as PopupMenu
	if sub != null:
		return sub
	sub = _styled(like)
	sub.name = SUBMENU_MANA
	for i in MANA.size():
		sub.add_item(String(MANA[i][0]), i)
	sub.id_pressed.connect(mana_chosen)
	parent.add_child(sub)
	return sub


func _on_entry_pressed(id: int) -> void:
	chosen(id, int(_duel._territory_menu_pid))


## The entry [param id] chosen for the side of seat [param pid].
func chosen(id: int, pid: int) -> void:
	if not offered() or pid < 0 or pid >= _duel.game.players.size():
		return
	var game: MtgGame = _duel.game
	match id - BASE:
		Entry.PLAY: open_picker(pid, true)
		Entry.HAND: open_picker(pid, false)
		Entry.DRAW: act(game.try_out_draw.bind(pid))
		Entry.LIFE: open_life(pid)
		Entry.UNTAP: act(game.try_out_untap_all.bind(pid))
		Entry.SHOW_HAND: show_hand(not _hand_shown())
		# Win, Lose and Tie are the person's, whichever territory was clicked.
		Entry.WIN: act(game.try_out_end.bind(_person()))
		Entry.LOSE: act(game.try_out_end.bind(game.opponent_of(_person())))
		Entry.TIE: act(game.try_out_end.bind(-1))


## A color of the `Add mana` submenu ([constant MANA]'s index) chosen for
## the territory the menu was opened on.
func mana_chosen(index: int) -> void:
	var pid := int(_duel._territory_menu_pid)
	if not offered() or index < 0 or index >= MANA.size() \
			or pid < 0 or pid >= _duel.game.players.size():
		return
	act(_duel.game.try_out_add_mana.bind(pid, int(MANA[index][1])))


## The seat `Win` wins for: the person at the table.
func _person() -> int:
	return int(_duel._viewing_seat())


# ----------------------------------------------------------------- the acts --

## CALL A DOOR ([param door]: one of the game's `try_out_*`, bound): after the
## computer's thinking has ended — a door never runs beside a search — and
## only on a table that has the block. A refusal is said on the bar and is
## not a use; a door that acted marks the duel. True when it acted.
func act(door: Callable) -> bool:
	if table_refusal() != "":
		return false
	if _duel.thinking():
		_duel.settle_thought()
	var refused := String(door.call())
	if refused != "":
		_duel._report(refused)
		return false
	_mark()
	_duel._refresh()
	return true


func _hand_shown() -> bool:
	return not _duel.hidden_hands.has(1 - _person())


## `Show opponent's hand`: the other hand lies open on this table, or is
## hidden again. Display only.
func show_hand(on: bool) -> void:
	if not offered():
		return
	var other := 1 - _person()
	if on:
		_duel.hidden_hands.erase(other)
	elif not _duel.hidden_hands.has(other):
		_duel.hidden_hands.append(other)
	_duel.game.log_line("Try out: %s's hand is %s." % [_duel.game.players[other].player_name,
		"shown" if on else "hidden again"])
	_mark()
	_duel._refresh()


## THE FIRST USE MARKS THE DUEL: its game record is closed and removed, and
## the table wears [constant MARK] from then on.
func _mark() -> void:
	if not used:
		used = true
		_drop_record()
	_wear_mark()


## Close the duel's game record (MPN) and remove its file: a duel that was
## tampered with is not a game to replay or to export. (A Test hands duel
## never had one.) The file is the archive's own, so it is removed from the
## folder it was written in.
func _drop_record() -> void:
	var archive: MpnArchive = _duel._public_archive
	if archive == null:
		return
	var path := archive.path
	archive.close()
	_duel._public_archive = null
	if path != "":
		MpnArchive.delete(path, path.get_base_dir())


## The plaque — in the top half's top-left corner, where the opponent's rows
## seldom reach, over the placed cards and under every window, never in the
## way of a click; a row below the place another plaque of the table takes.
func _wear_mark() -> void:
	if _duel._half_rows[1] == null:
		return
	var parent := (_duel._half_rows[1] as Node).get_parent() as Control
	if parent == null or parent.has_node("TryOutMark"):
		return
	var plaque := PanelContainer.new()
	plaque.name = "TryOutMark"
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.05, 0.04, 0.03, 0.85)
	backing.set_corner_radius_all(2)
	backing.content_margin_left = 6
	backing.content_margin_right = 6
	backing.content_margin_top = 1
	backing.content_margin_bottom = 1
	plaque.add_theme_stylebox_override("panel", backing)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	plaque.position = Vector2(6, 24)
	plaque.z_index = int(_duel.FREE_LAYER_Z) + 1
	var line := Label.new()
	line.name = "TryOutMarkLine"
	line.text = MARK
	line.add_theme_font_size_override("font_size", 13)
	line.add_theme_color_override("font_color", Color("efb66b"))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(line)
	parent.add_child(plaque)


# -------------------------------------------------------------- the windows --

## Is one of the block's windows (a card window, the life window) up? The
## duel waits under it ([method DuelScreen._modal_open]; the computer's next
## act, [method DuelScreen._cast_window_open]).
func window_open() -> bool:
	return _window() != null


func _window() -> Control:
	if _duel == null or not is_instance_valid(_duel):
		return null
	var open := (_duel as Node).get_node_or_null(WINDOW) as Control
	return open if open != null and not open.is_queued_for_deletion() else null


## Put the block's window away. True when one was up (Escape's rung).
##
## THE KEY THAT CLOSED IT IS THE WINDOW'S, NOT THE TABLE'S. Enter on a row, in
## the search line or in the life field puts the card or sets the life and
## closes the window from inside that key's own handling — and with the
## window taken out of the tree there, the control could no longer take the
## key, which then reached the table as Done and passed the player's
## priority (found in the campaign's own picture, 2026-12-15b). So the
## event is marked handled here, and the window stays in the tree, hidden
## and under another name, until the frame ends.
func close_window() -> bool:
	var open := _window()
	if open == null:
		return false
	if (_duel as Node).is_inside_tree():
		(_duel as Node).get_viewport().set_input_as_handled()
	open.name = WINDOW + "Closed"
	open.hide()
	open.queue_free()
	# THE DUEL GOES ON (the bug campaign of 2026-12-16, hduel-2): the
	# computer waited under the window ([method DuelScreen._cast_window_open]),
	# and the redraw at the end of the frame arms its next act — after a
	# Cancel too, which redraws nothing of its own.
	if _duel.has_method(&"_resume_after_question"):
		_duel._resume_after_question()
	return true


## Escape in [param control] — a text field or the list, which would take
## the key for themselves — closes the window, as Cancel does. (With the
## keys on a button, the duel screen's own Escape ladder closes it.)
func _escape_closes(control: Control) -> void:
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"ui_cancel"):
			control.accept_event()
			close_window())


## THE CARD WINDOW for the side of seat [param pid]: a search line, the list
## of every card the switched-on packs hold ([method CardRegistry.all_names];
## for play, permanents only, and what cannot simply arrive greyed), the
## large card of the row chosen, `Put` and `Cancel`. The Test hands picker's
## window and keys: typing narrows the list at once, Down walks from the
## search line into the list, Enter (or a double click) puts the row and
## closes, Escape closes.
func open_picker(pid: int, into_play: bool) -> void:
	close_window()
	CardRegistry.ensure_loaded()
	var game: MtgGame = _duel.game
	var dialog := OriginalDialog.create("", Vector2(700, 560))
	dialog.name = WINDOW
	var head := OriginalDialog.wrapped("%s: %s" % [PICK_PLAY if into_play else PICK_HAND,
		String(game.players[pid].player_name)], 18, true)
	head.name = "TryOutTitle"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog.body().add_child(head)
	var search := LineEdit.new()
	search.name = "TryOutSearch"
	search.placeholder_text = "Search by name"
	dialog.body().add_child(search)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := ItemList.new()
	list.name = "TryOutList"
	list.custom_minimum_size = Vector2(380, 330)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(list)
	var holder := Control.new()
	holder.custom_minimum_size = CardPreview.SIZE * 0.8
	row.add_child(holder)
	var preview := CardPreview.new()
	preview.docked = true
	preview.scale = Vector2(0.8, 0.8)
	holder.add_child(preview)
	dialog.body().add_child(row)
	if into_play:
		dialog.body().add_child(OriginalDialog.wrapped(PICK_PLAY_NOTE, 13))
	var show_row := func(index: int) -> void:
		var meta: Variant = list.get_item_metadata(index) if index >= 0 and index < list.item_count else null
		if meta != null:
			preview.show_card(CardInstance.new(CardRegistry.get_card(String(meta)), -1, pid))
	# EACH NAME FOLDED ONCE A WINDOW (the smoothness campaign of 2026-12-16,
	# sduel-4), as the Test hands picker folds its own: every key folded
	# the whole pool again, 11-26 ms a key with the ten packs on.
	var names := CardRegistry.all_names()
	var folded := {}
	dialog.set_meta(FOLDED_META, folded)
	var fill := func() -> void:
		list.clear()
		var wanted := CardRegistry.name_key(search.text)
		for value in names:
			var card_name := String(value)
			if wanted != "" and not _folded(folded, card_name).contains(wanted):
				continue
			if into_play and not CardRegistry.get_card(card_name).is_permanent_type():
				continue
			if list.item_count >= PICKER_ROWS:
				list.add_item("… more: type more of the name")
				list.set_item_disabled(list.item_count - 1, true)
				list.set_item_selectable(list.item_count - 1, false)
				break
			list.add_item(card_name)
			var at := list.item_count - 1
			list.set_item_metadata(at, card_name)
			if into_play:
				var why := game.try_out_play_refusal(card_name)
				if why != "":
					list.set_item_disabled(at, true)
					list.set_item_tooltip(at, RefusalText.said(why))
		if list.item_count > 0 and list.is_item_selectable(0):
			list.select(0)
			show_row.call(0)
	var put := func() -> void:
		var picked := list.get_selected_items()
		if picked.is_empty() or list.get_item_metadata(picked[0]) == null \
				or list.is_item_disabled(picked[0]):
			return
		var card_name := String(list.get_item_metadata(picked[0]))
		close_window()
		if into_play:
			act(game.try_out_put_into_play.bind(pid, card_name))
		else:
			act(game.try_out_put_into_hand.bind(pid, card_name))
	search.text_changed.connect(func(_text: String) -> void: fill.call())
	search.text_submitted.connect(func(_text: String) -> void: put.call())
	# Down from the search line walks into the list (the keys and the pad).
	search.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed(&"ui_down") and list.item_count > 0:
			list.grab_focus()
			if list.get_selected_items().is_empty() and list.is_item_selectable(0):
				list.select(0)
				show_row.call(0)
			if search.is_inside_tree():
				search.get_viewport().set_input_as_handled())
	list.item_selected.connect(show_row)
	list.item_activated.connect(func(_index: int) -> void: put.call())
	_escape_closes(search)
	_escape_closes(list)
	var ok := dialog.add_button("Put")
	ok.name = "TryOutPut"
	ok.pressed.connect(put)
	var cancel := dialog.add_button("Cancel")
	cancel.pressed.connect(close_window)
	(_duel as Node).add_child(dialog)
	fill.call()
	search.grab_focus()


## [param card_name] as the card window's search compares it, folded once
## and kept in [param folded] ([constant FOLDED_META]).
static func _folded(folded: Dictionary, card_name: String) -> String:
	var key: Variant = folded.get(card_name)
	if key == null:
		key = CardRegistry.name_key(card_name)
		folded[card_name] = key
	return String(key)


## THE LIFE WINDOW for seat [param pid]: the number it is now, 1 to
## [constant MtgGame.TRY_OUT_LIFE_MAX]; `OK` (or Enter) sets it, `Cancel`
## (or Escape) does not.
func open_life(pid: int) -> void:
	close_window()
	var game: MtgGame = _duel.game
	var player: MtgPlayer = game.players[pid]
	var dialog := OriginalDialog.create(LIFE_TITLE, Vector2(360, 180))
	dialog.name = WINDOW
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var words := OriginalDialog.label(LIFE_WORDS % player.player_name, 15)
	words.name = "TryOutLifeWords"
	row.add_child(words)
	var spin := OriginalDialog.field(84.0)
	spin.name = "TryOutLife"
	spin.min_value = 1
	spin.max_value = MtgGame.TRY_OUT_LIFE_MAX
	spin.value = clampi(player.life, 1, MtgGame.TRY_OUT_LIFE_MAX)
	row.add_child(spin)
	dialog.body().add_child(row)
	# A number TYPED and not yet entered is read from the field; one set by
	# the arrows is the spin's own (the field keeps the old text while it is
	# being edited, and reading it then would undo the arrows).
	var typed := [false]
	spin.get_line_edit().text_changed.connect(func(_text: String) -> void: typed[0] = true)
	spin.value_changed.connect(func(_value: float) -> void: typed[0] = false)
	var set_it := func() -> void:
		if typed[0]:
			spin.apply()
		var life := int(spin.value)
		close_window()
		act(game.try_out_set_life.bind(pid, life))
	var ok := dialog.add_button("OK")
	ok.pressed.connect(set_it)
	spin.get_line_edit().text_submitted.connect(func(_text: String) -> void: set_it.call())
	_escape_closes(spin.get_line_edit())
	var cancel := dialog.add_button("Cancel")
	cancel.pressed.connect(close_window)
	(_duel as Node).add_child(dialog)
	spin.get_line_edit().grab_focus()
	spin.get_line_edit().select_all()
