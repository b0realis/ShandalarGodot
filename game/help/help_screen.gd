class_name HelpScreen
extends Control
## THE HELP SCREEN — the paged reference the main menu's **Help** button
## opens, sitting directly above Exit.
##
## WHY IT EXISTS. The 1997 game shipped two things we do not: a printed
## manual, and a context-sensitive **Dueling Help** you reached by
## right-clicking any part of the table (manual p.14/112 —
## `docs/glossary-1997.md` §1 lists it under "we have none"). A player who
## has never seen Magic before has, in our build, nowhere to learn what a
## tapped land is or what the spiral over a creature means. This screen is
## the first half of that gap: a linear, readable primer plus a complete
## ICON REFERENCE, turned page by page.
##
## WHAT IS ON A PAGE is not decided here — [HelpPages] owns every word and
## every icon, as pure data, so the content can be tested without a scene
## and so this file stays a renderer. Every claim on those pages is
## sourced; see that file's header for the citation rules.
##
## THE CHROME is the menu's own ([UiChrome]): the original sandstone panel,
## its stone buttons, and the white-with-a-drop-shadow text treatment the
## owner asked for on menu grounds. Nothing new is invented here. The
## ground is `Menubak.pic`, the original's own menu backdrop — imported
## since the first skin pass and, until now, never used.
##
## TURNING PAGES: the ◀ / ▶ buttons, Left/Right, PageUp/PageDown, and
## Home/End — and a controller's D-pad left/right while the pad pointer
## is off. Paging is clamped at both ends (the buttons grey out there);
## Escape (or pad B) returns to the menu. The keys are read in [method
## _input] and marked handled, so a focused button's own arrow-key focus
## navigation can never eat a page turn.
##
## THE MUSIC is the shell's own bed, carried on rather than restarted —
## see `game/shell_music.gd`.
##
## SEARCH AND LINKS [QoL] (the owner, 2026-12-09: *"Update the Help pages:
## also has no search or links between pages. Implement."*). The search
## line in the header (Ctrl+F or /) lists the pages that say every word
## typed, best first, each with a line of its words; Enter opens the first,
## the Down arrow walks the list, Escape clears it. In the text, a page's
## title, a "see <heading>" and the game's terms ([constant
## HelpPages.LINK_PHRASES]) link to their page — to the heading itself
## when it is one — the first mention on a page only; and every page ends
## with "See also", buttons to the pages it links to, for the keys and a
## controller.

## THE PAGE IS SAND, SO THE WORDS ARE DARK. Every emphasised word here —
## section headings, an icon's name, the letter standing in for a missing
## symbol — used to be warm gold, which is the voice for text on a DARK
## ground. This page is the original's parchment, and the 2026-09-03
## playtest of the first exported build could not read any of it (the same
## report that moved [UiChrome] to dark ink). One accent now, and it is
## the shared [constant UiChrome.ACCENT] — the owner's own pick, dark
## purple — so every emphasised word in the game is one colour.
const ACCENT := UiChrome.ACCENT

## THE TYPE SCALE. Every size on the page in one place, a step up from
## what it was: the body face is a thin serif (MPlantin when this was set,
## our Spectral for every player since 2026-10-15) and the page is a
## mottled stone ground, so what reads at 16pt in a browser does not read
## here —
## the 2026-09-03 playtest asked for "a bit bigger to be more readable".
## The steps stay in proportion, because a heading that no longer leads
## its paragraph is a different bug from a small one.
const BODY_SIZE := 18
const HEADING_SIZE := 22
const NAME_SIZE := 18


## Displayed size of an icon that carries no size hint of its own.
const ICON_SIZE := 34.0

## Room the icon column takes on an icon row, whatever the icon's size —
## so every name in a list starts at the same x.
const ICON_COLUMN := 76.0

## THE READING WIDTH. The panel fills the window so the page furniture
## does not jump about between pages, but a line of prose set across
## 1160px is a line nobody finishes: the eye loses the return sweep. The
## body is therefore centred inside the panel and capped here, which is
## the single measurement that made the first screenshot pass readable.
const MAX_TEXT_WIDTH := 980.0

var _page := 0
var _pages: Array = []

var _title_label: Label = null
var _counter_label: Label = null
var _body: VBoxContainer = null
var _gutter: MarginContainer = null
var _scroll: ScrollContainer = null
var _prev_button: Button = null
var _next_button: Button = null
var _contents_button: Button = null
## SEARCH AND LINKS (the class doc): the search line; the index, made at
## the first search; whether the list of results is what shows; the
## phrases that link ([method HelpPages.link_targets]); the places the page
## shown links to already, and in which order (the "See also" row).
var _search: LineEdit = null
var _index: Array = []
var _results_shown := false
var _links: Array = []
## The same links split for speed ([method _split_links]): those that link
## where their phrase stands (each with its phrase in small letters), and
## those after "see ", by the name that follows.
var _plain_links: Array = []
var _see_links := {}
var _linked := {}
var _see_also: Array = []


func _ready() -> void:
	set_process(false)   # only while a page is still being built ([method _process])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_pages = HelpPages.pages()
	# A room of the shell, so the shell's bed plays on through it — the
	# `ShellMusic` autoload's, left where it is if it is already up
	# (2026-09-07 playtest: *"Help and options in main menu should have
	# same music as main menu"*).
	ShellMusic.play()

	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# `Menubak.pic` — the shell's own backdrop, dimmed so white body text
	# reads over it (the Options screen dims the title art the same way).
	var art_texture := GameSkin.texture("menu_background")
	if art_texture == null:
		art_texture = GameSkin.texture("title_background")
	if art_texture != null:
		var art := TextureRect.new()
		art.texture = art_texture
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.modulate = Color(0.42, 0.42, 0.42)
		add_child(art)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)

	# ------------------------------------------------------------ header --
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_title_label = UiChrome.body_label("", 26)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var title_font := GameSkin.font("font_title")
	if title_font != null:
		_title_label.add_theme_font_override("font", title_font)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)
	_search = LineEdit.new()
	_search.name = "HelpSearch"
	_search.placeholder_text = "Search the Help"
	_search.clear_button_enabled = true
	_search.max_length = 200   # bounded as the game's other search boxes (robustness campaign 2026-12-16)
	_search.custom_minimum_size = Vector2(260, 0)
	_search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search.add_theme_font_size_override("font_size", 16)
	var search_font := GameSkin.font("font_body")
	if search_font != null:
		_search.add_theme_font_override("font", search_font)
	_search.tooltip_text = "Type a word to find the pages that say it; Enter opens the first (Ctrl+F)"
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(_on_search_submitted)
	_search.focus_entered.connect(func() -> void: _results_back(_search.text))
	header.add_child(_search)
	_counter_label = UiChrome.body_label("", 15)
	_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_counter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_counter_label)
	column.add_child(header)

	# -------------------------------------------------------------- body --
	# Horizontal scrolling is DISABLED so the inner column is handed the
	# viewport's width — which is what lets every body label word-wrap.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The gutters that hold the body to MAX_TEXT_WIDTH are recomputed from
	# the live width, so the cap survives a resize instead of being baked
	# in at one window size.
	_gutter = MarginContainer.new()
	_gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gutter.add_child(_body)
	_scroll.add_child(_gutter)
	_scroll.resized.connect(_apply_gutters)
	column.add_child(_scroll)

	# ------------------------------------------------------------ footer --
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_prev_button = UiChrome.menu_button("◀  Back", Vector2(180, 40))
	_prev_button.tooltip_text = "Previous page (Left arrow, Page Up)"
	_prev_button.pressed.connect(func() -> void: go_to(_page - 1))
	footer.add_child(_prev_button)
	_contents_button = UiChrome.menu_button("Contents", Vector2(130, 40))
	_contents_button.tooltip_text = "Help index (Home)"
	_contents_button.pressed.connect(func() -> void: go_to(0))
	footer.add_child(_contents_button)
	var close := UiChrome.menu_button("Close", Vector2(150, 40))
	close.tooltip_text = "Back to the main menu (Esc)"
	close.pressed.connect(_close)
	footer.add_child(close)
	_next_button = UiChrome.menu_button("Next  ▶", Vector2(180, 40))
	_next_button.tooltip_text = "Next page (Right arrow, Page Down)"
	_next_button.pressed.connect(func() -> void: go_to(_page + 1))
	footer.add_child(_next_button)
	column.add_child(footer)

	# The panel FOLLOWS THE WINDOW rather than sitting at one size: the
	# margins are what change when the window does, so the screen is whole
	# at 1280x720 as well as 1280x800.
	var panel := UiChrome.panel_around(column, 18.0)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 40
	panel.offset_right = -40
	panel.offset_top = 24
	panel.offset_bottom = -24
	add_child(panel)

	_links = HelpPages.link_targets(_pages)
	_split_links()
	_apply_gutters()
	go_to(0)


## Centre the body inside the panel and hold it to [constant
## MAX_TEXT_WIDTH]. Called on every resize of the scrolling viewport.
func _apply_gutters() -> void:
	if _gutter == null or _scroll == null:
		return
	var slack: float = maxf(0.0, _scroll.size.x - MAX_TEXT_WIDTH)
	var side := int(slack * 0.5)
	_gutter.add_theme_constant_override("margin_left", side)
	_gutter.add_theme_constant_override("margin_right", side)


# --------------------------------------------------------------- paging --

## How many pages the reference has.
func page_count() -> int:
	return _pages.size()


## Which page is showing.
func current_page() -> int:
	return _page


## Show page [param index], CLAMPED — paging can never run off either end,
## by button, by key, or by a caller's arithmetic.
func go_to(index: int) -> void:
	if _pages.is_empty():
		return
	_page = clampi(index, 0, _pages.size() - 1)
	_results_shown = false
	_rebuild()


func _close() -> void:
	get_tree().change_scene_to_file("res://game/main.tscn")


## THE KEYS AND THE PAD (bug campaign 2026-10-12). The keyboard's keys by
## keycode, as always; and a controller's D-pad left and right and its B
## (`ui_left`, `ui_right`, `ui_cancel`) turn the pages and close the
## screen too — except the D-pad while the pad pointer is on, which is the
## pointer's to hop with ([method PadControls.owns]). The press is marked
## handled BEFORE it is acted on: Close changes the scene, and a screen
## out of the tree has no viewport to mark it on (it was a SCRIPT ERROR on
## every Escape).
func _input(event: InputEvent) -> void:
	if _search_key(event):
		return
	var command := _command_for(event)
	if command.is_empty():
		return
	get_viewport().set_input_as_handled()
	match command:
		"back":
			go_to(_page - 1)
		"next":
			go_to(_page + 1)
		"first":
			go_to(0)
		"last":
			go_to(_pages.size() - 1)
		"close":
			_close()


## The Help is a screen of pages: the pad's LB is its "page before", no
## right click ([constant PadControls.PAGE_GROUP]).
func pad_shoulders_page() -> bool:
	return is_visible_in_tree()


func _enter_tree() -> void:
	add_to_group("pad_shoulder_pagers")


func _command_for(event: InputEvent) -> String:
	if event is InputEventKey:
		if not event.pressed:
			return ""
		match (event as InputEventKey).keycode:
			KEY_LEFT, KEY_PAGEUP:
				return "back"
			KEY_RIGHT, KEY_PAGEDOWN:
				return "next"
			KEY_HOME:
				return "first"
			KEY_END:
				return "last"
			KEY_ESCAPE:
				return "close"
		return ""
	if not (event is InputEventJoypadButton) or not event.pressed:
		return ""
	# The shoulders turn the pages (campaign 2026-11-26): LB back, RB on —
	# with the pad pointer on too, which leaves LB to a screen of pages
	# ([method pad_shoulders_page]).
	match (event as InputEventJoypadButton).button_index:
		JOY_BUTTON_LEFT_SHOULDER:
			return "back"
		JOY_BUTTON_RIGHT_SHOULDER:
			return "next"
	var pad := get_node_or_null(^"/root/PadControls")
	if pad != null and pad.owns(event):
		return ""
	if event.is_action_pressed("ui_cancel"):
		return "close"
	if event.is_action_pressed("ui_left"):
		return "back"
	if event.is_action_pressed("ui_right"):
		return "next"
	return ""


# -------------------------------------------------------------- drawing --

func _rebuild() -> void:
	_unveil()
	var had := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var hidden := had != null and not had.has_focus(true)
	var page: Dictionary = _pages[_page]
	_linked = {}
	_see_also = []
	_title_label.text = String(page.get("title", ""))
	_counter_label.text = "Page %d of %d" % [_page + 1, _pages.size()]
	_prev_button.disabled = _page == 0
	_contents_button.disabled = _page == 0
	_next_button.disabled = _page == _pages.size() - 1
	# remove_child BEFORE queue_free: a queued node is still a child until
	# the end of the frame, so freeing without detaching left the VBox
	# holding the old page AND the new one, laid out at double height —
	# and the `scroll_vertical = 0` below was applied against that. Same
	# idiom as every other rebuild in the duel (MiniCard._rebuild_badges,
	# CardPile.populate, GraveyardView).
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_waiting = _units_of(page)
	if _page > 0:
		_waiting.append({"kind": SEE_ALSO})
	_build_some()
	# The Contents' first topic is where the ring starts: it is built now.
	while _page == 0 and not _waiting.is_empty() \
			and _body.find_child("HelpTopic*", true, false) == null:
		_add_block(_waiting.pop_front())
	set_process(not _waiting.is_empty())
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_keep_the_ring(hidden)


# --- campaign 2026-11-26: a long page is built over a few frames ---
#
# A page was built whole inside the press that turned to it, and a long
# paragraph costs 3 to 10 ms to letter: 16 of the 76 pages took more than
# 33 ms with their frame and "The Deck Builder" 107 ms (measured on the
# fast desk), a visible hitch on every turn of a long page. Now the top of
# the page — what the window shows — is built in the press, up to
# [constant SLICE_MS], and the rest follows from [method _process] a slice
# a frame, top to bottom, under a page the player is already reading.
#
# WITH A DISPLAY ONLY ([member slices]), as the duel's other moving parts
# are: a run without one builds the whole page at once, so a test reads
# all of a page the moment it turns to it.

## How long one slice of a page may build, in milliseconds.
const SLICE_MS := 6.0
## Is a long page built over several frames?
var slices := DisplayServer.get_name() != "headless"
## The parts of the page shown that are still to be built, in order.
var _waiting: Array = []


## [param page]'s blocks as the parts one slice may stop between: each
## block, with a block of icon rows or of card examples a part a row.
func _units_of(page: Dictionary) -> Array:
	var units: Array = []
	for block: Dictionary in page.get("blocks", []):
		var rows_key := ""
		match String(block.get("kind", "")):
			HelpPages.ICONS: rows_key = "entries"
			HelpPages.CARDS: rows_key = "examples"
		var rows: Array = block.get(rows_key, []) if rows_key != "" else []
		if rows.size() < 2:
			units.append(block)
			continue
		for row in rows:
			var unit := block.duplicate()
			unit[rows_key] = [row]
			units.append(unit)
	return units


## Build the next parts of the page: all of them, or with [member slices]
## as many as [constant SLICE_MS] allow — one at least.
func _build_some() -> void:
	var started := Time.get_ticks_usec()
	while not _waiting.is_empty():
		_add_block(_waiting.pop_front())
		if slices and float(Time.get_ticks_usec() - started) / 1000.0 >= SLICE_MS:
			break


func _process(_delta: float) -> void:
	_build_some()
	if _waiting.is_empty():
		set_process(false)


## Is the page shown built to its end?
func page_built() -> bool:
	return _waiting.is_empty()
# --- end campaign 2026-11-26 ---


## THE RING STAYS ON THE SCREEN (bug campaign 2026-10-12). The keyboard
## and a D-pad with the pad pointer off start on the contents' first
## topic, the way the Options rows start on their first; and a topic
## pressed leaves with its page, so the ring goes to `Next` (`Contents`
## on the last page) instead of to nothing — where the arrows and Enter
## would have nothing to move from. A focus the mouse gave stays hidden.
func _keep_the_ring(hidden: bool) -> void:
	if not is_inside_tree():
		return
	var holder := get_viewport().gui_get_focus_owner()
	if holder != null and is_ancestor_of(holder):
		return
	var topic := _body.find_child("HelpTopic*", true, false) as Button
	var target: Button = topic if _page == 0 and topic != null \
		else (_next_button if not _next_button.disabled else _contents_button)
	target.grab_focus(hidden)


func _add_block(block: Dictionary) -> void:
	match String(block.get("kind", "")):
		HelpPages.HEADING:
			# The era's display face, in the same warm gold an icon's name
			# wears, so a section title and a named thing read as the same
			# rank of heading rather than two competing ones.
			var heading := UiChrome.body_label(String(block.get("text", "")), HEADING_SIZE)
			heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			heading.size.x = _born_width()
			var font := GameSkin.font("font_title")
			if font != null:
				heading.add_theme_font_override("font", font)
			heading.add_theme_color_override("font_color", ACCENT)
			_body.add_child(heading)
		HelpPages.TEXT:
			_body.add_child(_paragraph(String(block.get("text", "")), BODY_SIZE))
		HelpPages.QUOTE:
			_body.add_child(_quote(block))
		HelpPages.ICONS:
			for entry in block.get("entries", []):
				_body.add_child(_icon_row(entry))
		HelpPages.CARDS:
			for example in block.get("examples", []):
				_body.add_child(_card_example(example, String(block.get("printing", ""))))
		HelpPages.LINKS:
			_body.add_child(_contents_links(block.get("entries", [])))
		SEE_ALSO:
			var row := _see_also_row()
			if row != null:
				_body.add_child(row)


func _contents_links(entries: Array) -> Control:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	grid.resized.connect(func() -> void: grid.columns = 2 if grid.size.x >= 720 else 1)
	for entry in entries:
		var index := int(entry.page)
		var button := UiChrome.menu_button(String(entry.title), Vector2(0, 44))
		button.name = "HelpTopic%d" % index
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size.x = _born_width() * 0.5
		button.clip_text = true
		button.add_theme_font_size_override("font_size", BODY_SIZE)
		button.tooltip_text = "Page %d · %s" % [index + 1, entry.title]
		button.pressed.connect(go_to.bind(index))
		grid.add_child(button)
	return grid


## A wrapping body paragraph. `custom_minimum_size.x = 0` plus EXPAND_FILL
## is what makes a Label inside a scrolling column wrap to the column. One
## that names another page ([method _link_spans]) is a [RichTextLabel]
## whose words link there ([method _linked_paragraph]).
func _paragraph(text: String, size: int, linked := true) -> Control:
	if linked:
		var spans := _link_spans(text)
		if not spans.is_empty():
			return _linked_paragraph(text, size, spans)
	var label := UiChrome.body_label(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size.x = _born_width()
	return label


## THE WIDTH A WRAPPING LABEL IS BORN WITH (campaign 2026-11-26). A new
## label is nothing wide until its container places it, and one that wraps
## is measured the moment it enters the tree — at that width, a line a
## word: a 1,500-letter paragraph cost 11 ms to add and as much again when
## the container gave it its real width (measured; 1 ms and nothing with
## this). So it is born as wide as the column it is going into; the
## container still decides, and a narrower place only wraps it again.
func _born_width() -> float:
	var wide := _body.size.x if _body != null else 0.0
	return wide if wide > 100.0 else MAX_TEXT_WIDTH


## A readable rule callout. Source metadata stays in HelpPages, never in
## the player-facing view (2026-09-13 playtest).
func _quote(block: Dictionary) -> Control:
	var panel := _example_panel()
	panel.add_child(_paragraph(String(block.get("text", "")), BODY_SIZE))
	return panel


func _example_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.30, 0.20, 0.12, 0.08)
	style.border_color = Color(0.30, 0.18, 0.35, 0.35)
	style.border_width_left = 3
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	return panel


## Use the same small-card renderer as the duel. The example is an
## isolated display instance, never a permanent in the player's game.
func _card_example(example: Array, printing := "") -> Control:
	var panel := _example_panel()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	panel.add_child(row)
	# Optional pack examples remain readable when their pack is disabled.
	var card_name := String(example[0])
	var data := CardRegistry.get_card(card_name) if CardRegistry.has_card(card_name) else null
	if data != null:
		var sample := CardInstance.new(data, -1, 0)
		if not printing.is_empty(): sample.set_meta(CardPrintings.META, printing)
		var card := MiniCard.new(sample)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(card)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 8)
	var title := _paragraph(String(example[1]), HEADING_SIZE, false)
	title.add_theme_color_override("font_color", ACCENT)
	words.add_child(title)
	words.add_child(_paragraph(String(example[2]), BODY_SIZE))
	row.add_child(words)
	return panel


## Between two pictures of a FAMILY entry — see [method _icon_row].
const ICON_STRIP_GAP := 4


## ONE ENTRY AND ITS EXPLANATION: the real texture on the left at a
## readable size, the original's name for it and what it means on the
## right. Without the 1997 skin the texture is absent and the entry's own
## short ALT string stands in, so the reference still reads.
##
## An entry may carry SEVERAL pictures ([method HelpPages._icon_family]:
## the five Mana Battery stones, which differ only in color) and they are
## laid out as one strip in the picture column, which grows to hold them.
## That is why a family entry belongs in an icons block of its own — a
## block that mixed one-picture and five-picture rows would step its
## names in and out.
func _icon_row(entry: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var slot := CenterContainer.new()
	slot.custom_minimum_size = Vector2(ICON_COLUMN, 0)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", ICON_STRIP_GAP)
	var wide: float = float(entry.get("size", ICON_SIZE))
	for spec in HelpPages.icon_specs(entry):
		var texture := HelpPages.icon_texture(spec)
		if texture == null:
			continue
		var icon := TextureRect.new()
		icon.texture = texture
		var aspect := float(texture.get_width()) / maxf(1.0, float(texture.get_height()))
		icon.custom_minimum_size = Vector2(wide, wide / maxf(0.05, aspect))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# The 1997 art is small pixel art shown BIGGER here; nearest keeps
		# a 17px stripe or a 22px badge crisp instead of smearing it.
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		strip.add_child(icon)
	if strip.get_child_count() > 0:
		slot.add_child(strip)
	else:
		# A code-drawn entry has no picture at all, so the strip is never
		# parented and would be an orphan at exit — the suite fails on
		# those (CONTRIBUTING, the leaked-ObjectDB line).
		strip.free()
		var alt := UiChrome.body_label(String(entry.get("alt", "?")), NAME_SIZE + 2)
		alt.add_theme_color_override("font_color", ACCENT)
		slot.add_child(alt)
	row.add_child(slot)

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := UiChrome.body_label(String(entry.get("name", "")), NAME_SIZE)
	name_label.add_theme_color_override("font_color", ACCENT)
	text_box.add_child(name_label)
	text_box.add_child(_paragraph(String(entry.get("text", "")), BODY_SIZE - 1))
	row.add_child(text_box)
	return row


# --------------------------------------------------- search and links --
# (2026-12-09; the class doc.)

## The last part of every page but the Contents: its "See also" row.
const SEE_ALSO := "see_also"
## At most this many results are listed.
const MOST_RESULTS := 40


## The search line's keys, before the pages' own: while it is typed in,
## the arrows and Home/End are its, Escape clears it (or leaves it when it
## is empty), Down walks into the results; Ctrl+F or / goes to it. True
## when the key was the search's.
func _search_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if _search == null or key == null or not key.pressed:
		return false
	if _search.has_focus():
		match key.keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				if _search.text.is_empty():
					_search.release_focus()
				else:
					_search.text = ""
					_on_search_changed("")
			KEY_DOWN:
				var first := _body.find_child("HelpResult*", true, false) as Button
				if _results_shown and first != null:
					get_viewport().set_input_as_handled()
					first.grab_focus()
				elif _results_back(_search.text):
					get_viewport().set_input_as_handled()
		return true
	# Ctrl+F on every system, as every other Ctrl shortcut of the game (the
	# Deck Builder's own Ctrl+F); Cmd+F too, a Mac's habit. The command key
	# alone was Cmd on a Mac (bug campaign 2026-12-16, hshell-3).
	if (key.keycode == KEY_F and (key.ctrl_pressed or key.meta_pressed)) or key.keycode == KEY_SLASH:
		get_viewport().set_input_as_handled()
		_search.grab_focus()
		return true
	return false


func _on_search_changed(text: String) -> void:
	if text.strip_edges().is_empty():
		if _results_shown:
			go_to(_page)
		return
	show_results(text)


## Enter: the first result opens.
func _on_search_submitted(text: String) -> void:
	if _results_back(text):
		return
	var found := search(text)
	if not found.is_empty():
		_open_result(int(found[0]["page"]))


## The pages that say [param query], best first ([method HelpPages.search]).
func search(query: String) -> Array:
	if _index.is_empty():
		_index = _kept_index(_pages)
	return HelpPages.search(_index, query)


## THE INDEX IS MADE ONCE A START (smoothness campaign 2026-12-16,
## sshell-3): the first letter typed at every opening made it again, 18 ms
## more on that key. It is kept with the pages it was made from, and made
## again only when they read differently (a key moved under Options, a
## pack switched on).
static var _index_pages: Array = []
static var _index_kept: Array = []


static func _kept_index(pages: Array) -> Array:
	if _index_kept.is_empty() or _index_pages != pages:
		_index_kept = HelpPages.search_index(pages)
		_index_pages = pages
	return _index_kept


## The results of [param query] in place of the page: a button a page, with
## a line of its words under it.
func show_results(query: String) -> void:
	var found := search(query)
	_results_shown = true
	_results_query = query
	_unveil()
	_waiting = []
	set_process(false)
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_title_label.text = "Search the Help"
	_counter_label.text = "No page found" if found.is_empty() \
		else ("1 page found" if found.size() == 1 else "%d pages found" % found.size())
	_prev_button.disabled = true
	_next_button.disabled = true
	_contents_button.disabled = false
	if found.is_empty():
		_body.add_child(_paragraph("No page says “%s”. Try fewer words, or the start of a word."
			% query.strip_edges(), BODY_SIZE, false))
	for i in mini(found.size(), MOST_RESULTS):
		var result: Dictionary = found[i]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var button := UiChrome.menu_button(String(result["title"]), Vector2(0, 40))
		button.name = "HelpResult%d" % int(result["page"])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", BODY_SIZE)
		button.tooltip_text = "Page %d" % (int(result["page"]) + 1)
		button.pressed.connect(_open_result.bind(int(result["page"])))
		box.add_child(button)
		box.add_child(_paragraph(String(result["line"]), BODY_SIZE - 2, false))
		_body.add_child(box)
	if _scroll != null:
		_scroll.scroll_vertical = 0


## A result chosen: its page, the search's words kept in the line.
func _open_result(page: int) -> void:
	go_to(page)
	_keep_the_ring(true)


## Whether the results of a search are what shows.
func results_shown() -> bool:
	return _results_shown


## THE RESULTS COME BACK (smoothness campaign 2026-12-16, sshell-7): once
## a result was opened, its list could not be had again — Enter in the line
## opened the first result, Down and a click into the line did nothing, and
## only changing the words brought it back. Now, while the line holds a
## search whose list a page has replaced, Enter, Down and a click into the
## line show the list again (true); Enter on the list shown still opens the
## first.
func _results_back(text: String) -> bool:
	if _results_shown or text.strip_edges().is_empty() or text != _results_query:
		return false
	show_results(text)
	return true


## The search the last list of results was made for ([method show_results]).
var _results_query := ""


## [member _links] split: a phrase that links after "see " is looked up
## by the words that follow each "see " a paragraph holds, rather than
## sought in every paragraph (five hundred names, most of them headings:
## the pages built five times slower, measured).
func _split_links() -> void:
	_plain_links = []
	_see_links = {}
	for link: Dictionary in _links:
		var phrase := String(link["phrase"])
		if int(link["at"]) > 0:
			_see_links[phrase.substr(int(link["at"]))] = link
		else:
			var plain := link.duplicate()
			plain["low"] = phrase.to_lower()
			_plain_links.append(plain)


## The places [param text] names that the page shown links to nowhere yet:
## `[from, to, link]`, in order, never overlapping, the page itself never.
## A "see <name>" first, then the phrases, longest first.
func _link_spans(text: String) -> Array:
	var spans: Array = []
	if _page == 0 or _results_shown:
		return spans
	for opening: String in ["see ", "See "]:
		var from := text.find(opening)
		while from >= 0:
			var start := from + opening.length()
			var words := text.substr(start, 120).split(" ")
			var name := ""
			for count in mini(words.size(), 9):
				name = String(words[count]) if count == 0 else name + " " + String(words[count])
				var bare := name.rstrip(".,;:)!?")
				if _see_links.has(bare):
					_take_span(spans, start, start + bare.length(), _see_links[bare])
			from = text.find(opening, start)
	var low := text.to_lower()
	for link: Dictionary in _plain_links:
		if not low.contains(String(link["low"])):
			continue
		var at := HelpPages.find_phrase(text, String(link["phrase"]))
		if at >= 0:
			_take_span(spans, at, at + String(link["phrase"]).length(), link)
	spans.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return spans


## Span [param from]–[param to] linking [param link], unless its place is
## the page shown, is linked already, or the span overlaps one taken; the
## longest "see" name wins over a shorter one at the same place.
func _take_span(spans: Array, from: int, to: int, link: Dictionary) -> void:
	var page := int(link["page"])
	var place := "%d|%s" % [page, String(link["anchor"])]
	if page == _page or _linked.has(place):
		return
	for i in spans.size():
		var span: Array = spans[i]
		if from < int(span[1]) and to > int(span[0]):
			if from == int(span[0]) and to > int(span[1]):
				# A longer name after the same "see ": it is the one meant.
				var shorter: Dictionary = span[2]
				_linked.erase("%d|%s" % [int(shorter["page"]), String(shorter["anchor"])])
				spans[i] = [from, to, link]
				_linked[place] = true
				_note_see_also(link)
			return
	spans.append([from, to, link])
	_linked[place] = true
	_note_see_also(link)


func _note_see_also(link: Dictionary) -> void:
	for other: Dictionary in _see_also:
		if int(other["page"]) == int(link["page"]):
			return
	_see_also.append(link)


## A paragraph whose [param spans] link: the body's face, size and ink, the
## links in the accent, underlined.
func _linked_paragraph(text: String, size: int, spans: Array) -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.name = "HelpLinked"
	rich.bbcode_enabled = true
	rich.fit_content = true
	rich.scroll_active = false
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich.mouse_filter = Control.MOUSE_FILTER_PASS
	rich.size.x = _born_width()
	var font := GameSkin.font("font_body")
	if font != null:
		rich.add_theme_font_override("normal_font", font)
	rich.add_theme_font_size_override("normal_font_size", size)
	rich.add_theme_color_override("default_color", UiChrome.INK)
	rich.add_theme_color_override("font_shadow_color", UiChrome.SEAT)
	rich.add_theme_constant_override("shadow_offset_x", 2)
	rich.add_theme_constant_override("shadow_offset_y", 2)
	rich.add_theme_constant_override("shadow_outline_size", 1)
	var bb := ""
	var at := 0
	for span: Array in spans:
		var link: Dictionary = span[2]
		bb += _escape(text.substr(at, int(span[0]) - at))
		bb += "[color=#%s][url=%d|%s]%s[/url][/color]" % [ACCENT.to_html(false), int(link["page"]),
			String(link["anchor"]), _escape(text.substr(int(span[0]), int(span[1]) - int(span[0])))]
		at = int(span[1])
	bb += _escape(text.substr(at))
	rich.text = bb
	rich.meta_clicked.connect(_follow_link)
	return rich


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


## A link followed: its page, and the heading it names scrolled to.
func _follow_link(meta: Variant) -> void:
	var parts := String(meta).split("|")
	follow(int(parts[0]), parts[1] if parts.size() > 1 else "")


## Page [param page], at its heading [param anchor] when one is named.
func follow(page: int, anchor := "") -> void:
	go_to(page)
	if anchor.is_empty():
		return
	while not _waiting.is_empty():
		_add_block(_waiting.pop_front())
	set_process(false)
	var heading := _heading_label(anchor)
	if heading == null or _scroll == null or not is_inside_tree():
		return
	var veil := _veil(heading)
	await get_tree().process_frame
	await get_tree().process_frame
	if veil != _veils:
		return
	if is_instance_valid(heading) and heading.is_inside_tree():
		_scroll.scroll_vertical = int(heading.global_position.y - _body.global_position.y)
	_unveil()


## THE PAGE APPEARS AT ITS HEADING (smoothness campaign 2026-12-16,
## sshell-5): the heading's place is known once the page is laid out, two
## frames on, and until then a link to a heading showed the top of its
## page, then jumped. A page that will scroll to [param heading] stays
## unseen until it is there; one that shows it without scrolling (the
## heading at its top, or the page no taller than the window) shows at
## once, as before. Any other page shown meanwhile lifts the veil ([method
## _rebuild], [method show_results]). Returns this follow's number: only
## the latest one scrolls and lifts it.
func _veil(heading: Control) -> int:
	_veils += 1
	if _will_scroll_to(heading):
		_body.modulate.a = 0.0
	return _veils


## Will the page shown scroll to [param heading]? Judged on the heights
## its parts ask for (they are born as wide as the column), before the
## page is laid out.
func _will_scroll_to(heading: Control) -> bool:
	var gap := float(_body.get_theme_constant("separation"))
	var above := 0.0
	for child in _body.get_children():
		if child == heading:
			break
		above += (child as Control).get_combined_minimum_size().y + gap
	return above > 1.0 and _body.get_combined_minimum_size().y > _scroll.size.y


func _unveil() -> void:
	if _body != null:
		_body.modulate.a = 1.0


## How many veils [method follow] has put on the page.
var _veils := 0


## The heading on the page shown that reads [param text].
func _heading_label(text: String) -> Label:
	for child in _body.get_children():
		if child is Label and (child as Label).text == text:
			return child as Label
	return null


## THE "SEE ALSO" ROW: a button for each page the page shown links to, in
## the order their links stand; nothing when it links nowhere.
func _see_also_row() -> Control:
	if _see_also.is_empty():
		return null
	var row := HFlowContainer.new()
	row.name = "HelpSeeAlso"
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	var caption := UiChrome.body_label("See also:", BODY_SIZE)
	caption.add_theme_color_override("font_color", ACCENT)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	for link: Dictionary in _see_also:
		var page := int(link["page"])
		var button := UiChrome.menu_button(String(_pages[page].get("title", "")), Vector2(0, 38))
		button.name = "HelpSeeAlso%d" % page
		button.add_theme_font_size_override("font_size", BODY_SIZE - 2)
		button.pressed.connect(follow.bind(page, String(link["anchor"])))
		row.add_child(button)
	return row
