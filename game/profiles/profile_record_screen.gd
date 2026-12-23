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
## The look's ground in from the canvas's edges, and the page's words in
## from them ([ProfileLook]); upright closer, for the room.
const GROUND_INSET := 14.0
const UPRIGHT_GROUND_INSET := 6.0
const PAGE_MARGIN := 30
const UPRIGHT_PAGE_MARGIN := 18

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
## ARCANE INK ON THE PAGE (campaign 2026-12-20, iui): the five inks, the
## collection's size as a wall of medals, the gifts of the time away (claimed
## as the page opens, [method ArcaneInk.welcome_back]) and Inkwells… — while
## the players are switched on.
var _inks: Control
var _gift_words := ""
const INKWELLS := "Inkwells…"
const EARNED := "Ink earned in duels: %d in all (%s)."
## The page's head and the name on it, no wider than the page ([method
## _fit_heading]).
var _bar: HBoxContainer
var _name_label: Label
## What held the ring as something opened over the page — the control, its
## name (the page may be built again meanwhile) and whether the mouse had
## given it ([method _ring_home]).
var _ring_was: WeakRef = null
var _ring_name := ""
var _ring_hidden := false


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
	# The players' look (flook): the page on the 1997 field, or the book.
	add_child(ProfileLook.ground(GROUND_INSET, UPRIGHT_GROUND_INSET))
	if PlayerProfiles.enabled():
		_gift_words = InkwellsWindow.gift_words(ArcaneInk.welcome_back(player_id))
	_build()
	resized.connect(_turned)
	# The ring comes home when what stands over the page closes (bui-2).
	child_entered_tree.connect(_note_ring)
	child_exiting_tree.connect(_ring_home_later)
	# Past Games compiled behind the page, before it is asked for: in the
	# first seconds after the start it brings the duel's own screens with it.
	ScreenWarmup.request([PAST_GAMES] as Array[String])


## The canvas turned (the window was resized): built again for it — AT ITS
## OWN PLACE among the children (bug campaign 2026-12-22, bui-3): added last,
## it lay over the Inkwells, Past Games or a question open over the page,
## which were still drawn on top (their z) while every tap went to the page
## under them. A resize that does not turn it fits the name again.
func _turned() -> void:
	if UprightMode.is_upright_canvas(get_window()) == _upright:
		_fit_heading()
		return
	var at := _page.get_index()
	_page.queue_free()
	remove_child(_page)
	_view = null
	_build()
	move_child(_page, at)
	_page.visible = not _under_past_games()


## Whether something stands over the page: the Inkwells, Past Games, a question.
func _covered() -> bool:
	for child in get_children():
		if child.is_queued_for_deletion(): continue
		if child is InkwellsWindow or DuelRecordBook.is_a(child, PAST_GAMES) or child.is_in_group(UiChrome.POPUP_GROUP):
			return true
	return false


## THE RING COMES HOME (bug campaign 2026-12-22, bui-2): the Inkwells, Past
## Games and Clear record's question closed with the keyboard ring inside
## them (Clear record's own button goes with the old record), and the page
## had none. What holds the ring on the page is written down as one of them
## opens; when nothing stands over the page any more and the ring is
## nobody's, it goes back there — by its name when the page was built again
## meanwhile — else to Back; hidden when the mouse had given it.
func _note_ring(_child: Node) -> void:
	var ring := get_viewport().gui_get_focus_owner()
	if ring == null or _page == null or not is_instance_valid(_page) or not _page.is_ancestor_of(ring): return
	_ring_was = weakref(ring)
	_ring_name = String(ring.name)
	_ring_hidden = not ring.has_focus(true)


## Past Games has gone from over the page ([method open_past_games] hid it):
## shown again before the ring is given back.
func _ring_home_later(child: Node) -> void:
	if is_queued_for_deletion(): return
	if DuelRecordBook.is_a(child, PAST_GAMES) and not _under_past_games(child): _page.show()
	_ring_home.call_deferred()


## Whether Past Games stands over the page ([param leaving] aside).
func _under_past_games(leaving: Node = null) -> bool:
	for child in get_children():
		if child != leaving and not child.is_queued_for_deletion() and DuelRecordBook.is_a(child, PAST_GAMES): return true
	return false


func _ring_home() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _covered(): return
	if get_viewport().gui_get_focus_owner() != null or _page == null or not is_instance_valid(_page): return
	var home := (_ring_was.get_ref() as Control) if _ring_was != null else null
	if home == null or not home.is_inside_tree() or not _page.is_ancestor_of(home):
		home = _page.find_child(_ring_name, true, false) as Control if _ring_name != "" and not _ring_name.begins_with("@") else null
	if home == null or not home.is_visible_in_tree() or home.focus_mode == Control.FOCUS_NONE \
			or (home is BaseButton and (home as BaseButton).disabled):
		home = _page.find_child("Back", true, false) as Control
	if home != null: home.grab_focus(_ring_hidden)


## THE NAME NO WIDER THAN THE PAGE (bug campaign 2026-12-22, bui-4): on the
## scroll the name was never cut ([method ProfileLook.heading] undid the
## ellipsis), so "Maximilian the Great" on a 480 canvas made the whole page
## 565 wide — Past Games cut, Back off the screen. The name takes what the
## head's other things leave and is cut with an ellipsis past that; a name
## that fits is whole, the scroll hugging it.
func _fit_heading() -> void:
	if _bar == null or _name_label == null or not is_instance_valid(_bar) or not is_instance_valid(_name_label): return
	var wide := size.x if size.x > 0.0 else get_viewport_rect().size.x
	var room := wide - 2.0 * (UPRIGHT_PAGE_MARGIN if _upright else PAGE_MARGIN)
	var shown := 0
	for child in _bar.get_children():
		var control := child as Control
		if control == null or not control.visible: continue
		shown += 1
		if control != _name_label: room -= control.get_combined_minimum_size().x
	room -= 10.0 * maxi(0, shown - 1)
	ProfileLook.cap_heading(_name_label, maxf(120.0, floorf(room)))


## The page over its ground: sideways the games beside the record, upright
## one column.
func _build() -> void:
	_upright = UprightMode.is_upright_canvas(get_window())
	var tall := UPRIGHT_BUTTON if _upright else 36.0
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, UPRIGHT_PAGE_MARGIN if _upright else PAGE_MARGIN)
	add_child(margin)
	_page = margin
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)
	var player := PlayerProfiles.by_id(player_id)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	layout.add_child(bar)
	_bar = bar
	# The chronicler at the page's head, sideways (the 1997 pieces).
	var chronicler := ProfileLook.chronicler() if not _upright else null
	if chronicler != null: bar.add_child(chronicler)
	var emblem := ProfileEmblem.of(player, 30.0)
	emblem.figure = ProfileLook.figure_ink()
	bar.add_child(emblem)
	var heading := DuelRecordView._label(String(player.get("name", "")), 30, DuelRecordView.LIGHT)
	heading.name = "PlayerName"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.clip_text = true
	ProfileLook.heading(heading, 200.0)
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(heading)
	_name_label = heading
	if ProfileLook.pieces():
		# The scroll hugs the name; the room after it.
		var room := Control.new()
		room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(room)
	var past := ProfileLook.button("Past Games", Vector2(50, tall), 17)
	past.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	past.name = "PastGames"
	past.tooltip_text = "Past Games, showing this player's games."
	past.pressed.connect(func() -> void: open_past_games())
	bar.add_child(past)
	var back := ProfileLook.button("Back", Vector2(50, tall), 17, true)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.name = "Back"
	back.pressed.connect(queue_free)
	bar.add_child(back)
	var said := DuelRecordBook.notice()
	if said != "":
		var line := DuelRecordView._label(said, 15, ProfileLook.accent())
		line.name = "RecordNote"
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = 200
		layout.add_child(line)
	if PlayerProfiles.enabled():
		_inks = _ink_row(tall)
		layout.add_child(_inks)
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
	var games_heading := DuelRecordView._label("Games", 19, ProfileLook.title_ink())
	var face := ProfileLook.hand_face()
	if face != null: games_heading.add_theme_font_override("font", face)
	library.add_child(games_heading)
	_games = ItemList.new()
	_games.name = "Games"
	_games.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _upright:
		_games.custom_minimum_size.y = UPRIGHT_GAMES_HEIGHT
		_games.add_theme_font_size_override("font_size", UPRIGHT_GAMES_FONT)
		_games.add_theme_constant_override("v_separation", UPRIGHT_GAMES_GAP)
	# A click (or a tap) opens a game, and Enter on the chosen row; the arrow
	# keys only choose (bug campaign 2026-12-22, bui-8: `item_selected`, which
	# the arrows fire, opened a game at every step down the list).
	_games.item_clicked.connect(func(at: int, _where: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT: open_game(at))
	_games.item_activated.connect(func(at: int) -> void: open_game(at))
	ProfileLook.dress_list(_games)
	library.add_child(_games)
	var note := DuelRecordView._label("A click opens the game in Past Games. Games whose recordings were removed are not listed; they still count.", 14, ProfileLook.quiet())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 200 if _upright else 280
	library.add_child(note)
	_right = VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_right)
	refresh()
	_fit_heading()
	# The ring is Back's — unless something stands over the page (it was
	# built again under the Inkwells, bui-3): the ring stays theirs.
	if not _covered(): back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel", false, true): return
	for child in get_children():
		if DuelRecordBook.is_a(child, PAST_GAMES) or child is InkwellsWindow: return
	get_viewport().set_input_as_handled()
	var popup := UiChrome.open_popup(self)
	if popup != null: UiChrome.dismiss_popup(popup)
	else: queue_free()


## The inks as small wells with their numbers, Inkwells…, the collection's
## line and the gifts of the time away.
func _ink_row(tall: float) -> Control:
	var column := VBoxContainer.new()
	column.name = "Inks"
	column.add_theme_constant_override("separation", 6)
	# Upright one row too: small wells, the button beside them.
	var small := _upright
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10 if small else 14)
	row.add_theme_constant_override("v_separation", 6)
	column.add_child(row)
	var data := ArcaneInk.of(player_id)
	for color in ArcaneInk.COLORS:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 4)
		var well := InkDrawing.Well.new(color, 0.0)
		well.name = "PageWell_" + color
		well.custom_minimum_size = Vector2(22, 28) if small else Vector2(34, 40)
		well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(well)
		var count := DuelRecordView._label("0", 20 if small else 22, ProfileLook.ink(), true)
		count.name = "PageCount_" + color
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.tooltip_text = "%s ink" % String(InkDrawing.WORDS[color]).capitalize()
		count.mouse_filter = Control.MOUSE_FILTER_PASS
		pair.add_child(count)
		row.add_child(pair)
	var open := ProfileLook.button(INKWELLS, Vector2(110 if small else 150, tall), 16 if small else 17)
	open.name = "PageInkwells"
	open.pressed.connect(func() -> void: open_inkwells())
	row.add_child(open)
	var earned := DuelRecordView._label("", 14 if small else 15, ProfileLook.ink())
	earned.name = "EarnedLine"
	earned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	earned.custom_minimum_size.x = 200
	earned.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip, upright
	column.add_child(earned)
	var line := DuelRecordView._label("", 14 if small else 15, ProfileLook.ink())
	line.name = "CollectionLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 200
	column.add_child(line)
	var gift := DuelRecordView._label(_gift_words, 15, ProfileLook.gift_ink())
	gift.name = "Gift"
	gift.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gift.custom_minimum_size.x = 200
	gift.visible = _gift_words != ""
	column.add_child(gift)
	_show_inks(column, data)
	return column


func _show_inks(row: Control, data: Dictionary) -> void:
	var ink: Dictionary = data["ink"]
	var deepest := 75
	for color in ArcaneInk.COLORS: deepest = maxi(deepest, int(ink[color]))
	for color in ArcaneInk.COLORS:
		var well := row.find_child("PageWell_" + color, true, false) as InkDrawing.Well
		well.level = clampf(float(ink[color]) / float(deepest), 0.04 if int(ink[color]) > 0 else 0.0, 1.0)
		well.queue_redraw()
		(row.find_child("PageCount_" + color, true, false) as Label).text = str(int(ink[color]))
	(row.find_child("CollectionLine", true, false) as Label).text = InkwellsWindow.collection_words(data, ArcaneInk.progress(player_id))
	var earned := row.find_child("EarnedLine", true, false) as Label
	var by_color := earned_words(ArcaneInk.earned_of(player_id))
	earned.text = by_color.get_slice(" (", 0) + "." if _upright and by_color != "" else by_color
	earned.tooltip_text = by_color if _upright else ""
	earned.visible = by_color != ""


## THE INK A PLAYER'S DUELS EARNED IN ALL (the owner, 2026-12-22; [method
## ArcaneInk.earned_of]): "Ink earned in duels: 412 in all (120 white, 292
## red)." — "" before the first. Upright the sum alone, the colors its tip.
static func earned_words(earned: Dictionary) -> String:
	var whole := 0
	var parts := PackedStringArray()
	for color in ArcaneInk.COLORS:
		var ink := int(earned.get(color, 0))
		if ink <= 0: continue
		whole += ink
		parts.append("%d %s" % [ink, String(InkDrawing.WORDS[color])])
	return "" if whole == 0 else EARNED % [whole, ", ".join(parts)]


## Inkwells… over the page; the inks read again as it closes.
func open_inkwells() -> InkwellsWindow:
	var window := InkwellsWindow.open(self, player_id)
	if window != null:
		window.tree_exited.connect(func() -> void:
			if is_inside_tree() and _inks != null and is_instance_valid(_inks):
				_show_inks(_inks, ArcaneInk.of(player_id)))
	return window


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
	ProfileLook.dress_record(_view)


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
## opened, else the newest): loaded now ([constant PAST_GAMES]). It is told
## whose games to list before it stands, so its list is made once (smoothness
## campaign 2026-12-22: everyone's was made first and thrown away). The page
## under it is put away, as Options puts its rows away (bug campaign
## 2026-12-22): the arrows and Tab walked out of the viewer onto it.
func open_past_games(path := "") -> Control:
	var viewer: Control = (load(PAST_GAMES) as GDScript).new()
	viewer.set("overlay", true)
	viewer.set("archive_directory", archive_directory)
	viewer.set("player_filter", player_id)
	add_child(viewer)
	viewer.call("open_row", path)
	_page.hide()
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
