class_name ProfileRecordScreen
extends Control
## [QoL] ONE PLAYER'S RECORD AND GAMES (the owner, 2026-12-18: "each player
## can have a database of his own MPN games and can look up in the history
## what he played and how he played versus who"), opened from the Players
## window ([PlayersWindow]). Past Games' own look (its ground, its
## lettering): on the left the player's games — the recordings still in the
## folder, newest first, a click opening one in Past Games, which then
## shows that player's games ([method PastGamesScreen.show_player]); on the
## right the record ([DuelRecordView]) with Clear record, asked first.
##
## THE BUG-FIX CAMPAIGN OF 2026-12-18 (fprof): Past Games is loaded when it
## is opened, never named here — the title compiles this page through the
## Players window, and the viewer would compile the duel screen with it
## (hwhole-1). On an upright canvas ([method UprightMode.is_upright_canvas])
## the page is one column that scrolls — the games over the record, its
## tables one under another — its buttons a finger tall; sideways it is as
## it was (hprof-2). A record file that did not read is said under the
## name ([method DuelRecordBook.notice], hprof-12).

const GAMES_SHOWN := 200
## Past Games' script, loaded when it opens ([method open_past_games]).
const PAST_GAMES := "res://game/records/past_games.gd"
## Upright: finger buttons and rows, and the games' list's height.
const UPRIGHT_BUTTON := 48.0
const UPRIGHT_GAMES_HEIGHT := 220.0
const UPRIGHT_GAMES_FONT := 18
const UPRIGHT_GAMES_GAP := 16

var player_id := ""
var _view: DuelRecordView
var _games: ItemList
var _right: VBoxContainer
## The games listed, a recording's path a row.
var _paths: Array[String] = []
## Test seam: the recordings folder ("" the game's own).
var archive_directory := ""
## Whether the page is laid out upright now, and what it was built in.
var _upright := false
var _page: MarginContainer


static func open(host: Node, id: String, directory := "") -> ProfileRecordScreen:
	var screen := ProfileRecordScreen.new()
	screen.player_id = id
	screen.archive_directory = directory
	host.add_child(screen)
	return screen


func _ready() -> void:
	name = "PlayerRecordScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	_build()
	resized.connect(_turned)


## The canvas turned (the window was resized): built again for it.
func _turned() -> void:
	if UprightMode.is_upright_canvas(get_window()) == _upright: return
	_page.queue_free()
	remove_child(_page)
	_view = null
	_build()


## The page over its ground: sideways the games beside the record, upright
## one column.
func _build() -> void:
	_upright = UprightMode.is_upright_canvas(get_window())
	var tall := UPRIGHT_BUTTON if _upright else 36.0
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)
	_page = margin
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var player := PlayerProfiles.by_id(player_id)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	layout.add_child(bar)
	var emblem := ProfileEmblem.make(String(player.get("emblem", "")), 30.0)
	bar.add_child(emblem)
	var heading := DuelRecordView._label(String(player.get("name", "")), 30, DuelRecordView.LIGHT)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.clip_text = true
	bar.add_child(heading)
	var past := UiChrome.menu_button("Past Games", Vector2(50, tall), 17)
	past.name = "PastGames"
	past.tooltip_text = "Past Games, showing this player's games."
	past.pressed.connect(func() -> void: open_past_games())
	bar.add_child(past)
	var back := UiChrome.menu_button("Back", Vector2(50, tall), 17)
	back.name = "Back"
	back.pressed.connect(queue_free)
	bar.add_child(back)
	var said := DuelRecordBook.notice()
	if said != "":
		var line := DuelRecordView._label(said, 15, DuelRecordView.GOLD)
		line.name = "RecordNote"
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 200
		layout.add_child(line)
	var body: Container
	if _upright:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(scroll)
		body = VBoxContainer.new()
		body.add_theme_constant_override("separation", 14)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(body)
	else:
		body = HSplitContainer.new()
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(body)
	var library := VBoxContainer.new()
	if not _upright: library.custom_minimum_size.x = 300
	body.add_child(library)
	library.add_child(DuelRecordView._label("Games", 19, DuelRecordView.LIGHT))
	_games = ItemList.new()
	_games.name = "Games"
	_games.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _upright:
		_games.custom_minimum_size.y = UPRIGHT_GAMES_HEIGHT
		_games.add_theme_font_size_override("font_size", UPRIGHT_GAMES_FONT)
		_games.add_theme_constant_override("v_separation", UPRIGHT_GAMES_GAP)
	_games.item_selected.connect(func(at: int) -> void: open_game(at))
	library.add_child(_games)
	var note := DuelRecordView._label("A click opens the game in Past Games. Games whose recordings were removed are not listed; they still count.", 14, DuelRecordView.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 200 if _upright else 280
	library.add_child(note)
	_right = VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_right)
	refresh()
	back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel", false, true): return
	for child in get_children():
		if DuelRecordBook.is_a(child, PAST_GAMES): return
	get_viewport().set_input_as_handled()
	var popup := UiChrome.open_popup(self)
	if popup != null: UiChrome.dismiss_popup(popup)
	else: queue_free()


## The games and the record again, from the files.
func refresh() -> void:
	var book := DuelRecordBook.book_of(player_id)
	_games.clear()
	_paths.clear()
	var folder := GamePaths.records_folder() if archive_directory == "" else archive_directory
	for row in book["games"]:
		if _paths.size() >= GAMES_SHOWN: break
		var rec := String(row["rec"])
		var path := folder.path_join(rec)
		if rec == "" or rec != rec.get_file() or not FileAccess.file_exists(path): continue
		_paths.append(path)
		_games.add_item(game_words(row))
		_games.set_item_tooltip(_games.item_count - 1, game_tooltip(row))
	if _paths.is_empty():
		_games.add_item("No recorded games yet")
		_games.set_item_disabled(0, true)
	if _view != null:
		_right.remove_child(_view)
		_view.queue_free()
	_view = DuelRecordView.new()
	_view.book = book
	_view.narrow = _upright
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.clear_asked.connect(ask_clear)
	_right.add_child(_view)


## "Won · HAL 9000 · Dec 17".
static func game_words(row: Dictionary) -> String:
	var result := String(row["result"]).capitalize() if String(row["result"]) != "left" else "Left"
	var when := DuelRecordBook.date_words(String(row["at"]))
	when = when.left(3) + " " + when.split(" ")[1].trim_suffix(",") if when != "" else ""
	return " · ".join(PackedStringArray([result, String(row["them"]), when].filter(func(s: String) -> bool: return s != "")))


## The tooltip: the opponent, the deck, the kind, the day.
static func game_tooltip(row: Dictionary) -> String:
	var lines := ["%s against %s" % [String(row["result"]).capitalize() if String(row["result"]) != "left"
		else "Left unfinished", String(row["them"])]]
	if String(row["level"]) != "": lines[0] += " (%s)" % String(row["level"])
	if String(row["deck"]) != "": lines.append("Deck: %s" % String(row["deck"]))
	lines.append(DuelRecordBook.kind_words(String(row["kind"])))
	var when := DuelRecordBook.date_words(String(row["at"]))
	if when != "": lines.append(when)
	return "\n".join(PackedStringArray(lines))


## Game [param at] of the list, opened in Past Games.
func open_game(at: int) -> Control:
	if at < 0 or at >= _paths.size(): return null
	return open_past_games(_paths[at])


## Past Games over this page, showing this player's games ([param path]
## opened, else the newest): loaded now ([constant PAST_GAMES]).
func open_past_games(path := "") -> Control:
	var viewer: Control = (load(PAST_GAMES) as GDScript).new()
	viewer.set("overlay", true)
	viewer.set("archive_directory", archive_directory)
	add_child(viewer)
	viewer.call("show_player", player_id, path)
	viewer.tree_exited.connect(func() -> void:
		if is_inside_tree():
			_games.deselect_all()
			refresh())
	return viewer


## Clear record, asked first.
func ask_clear() -> Control:
	var player := PlayerProfiles.by_id(player_id)
	var total := DuelRecordBook.total_of(player_id)
	return PlayersWindow.fit_popup(UiChrome.action_popup(self, "Clear %s's record?" % String(player.get("name", "")),
		clear_words(DuelRecordBook.finished(total), int(total[DuelRecordBook.LEFT])), [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Clear record", "name": "ClearRecord", "callable": func() -> void:
			DuelRecordBook.clear(player_id)
			refresh()}], PlayersWindow.popup_width(self)), self)


static func clear_words(duels: int, left: int) -> String:
	var counted := "%d duel%s" % [duels, "" if duels == 1 else "s"]
	if left > 0: counted += " and %d left unfinished" % left
	return "Every count starts again from nothing: %s. The list of games and the recordings in Past Games are kept. This cannot be undone." % counted
