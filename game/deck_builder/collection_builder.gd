class_name CollectionBuilder
extends DeckBuilderScreen
## [QoL] THE DECK BUILDER ON A PLAYER'S COLLECTION (Arcane Ink, the owner,
## 2026-12-20: *"has deckbuilder tailored to his profile collection when he
## is in his profile. Otherwise he can play whatever."* and *"Owned cards is
## just a little bonus/like medal wall ;) this should be explained"*). The
## ordinary builder over the cards a player has discovered with Arcane Ink,
## opened from the player's "Collection" button ([method open_collection]):
##  - the Inventory is the collection ([method ArcaneInk.owned_counts]) less
##    the copies the deck and its sideboard hold, named "Your collection" on
##    its bar row — the sealed pool's machinery ([SealedPool], [member
##    DeckBuilderScreen.sealed]), as [AdventureBuilder] uses it for the
##    hero's cards, so every door into the deck refuses a copy past what the
##    player owns ([method _sealed_refusal]);
##  - BASIC LANDS ARE FREE AND UNLIMITED (the lead's ruling, 2026-12-20: a
##    deck needs them and a reveal never gives one): the five, and the
##    Snow-Covered five while their pack is on ([constant FREE_LANDS]),
##    always in the Inventory, wearing no count and never counted as the
##    player's cards;
##  - the deck is saved to the SHARED decks folder like any deck (the
##    owner's decision 4: one deck pool, free for all; the collection never
##    limits play), and a deck loaded with cards beyond the collection is
##    kept whole and said so ([constant BEYOND]);
##  - the well says what the collection is ([constant WELL_LINE], the whole
##    of it [constant ABOUT] on its tip and the title slab's), and the title
##    slab whose it is ([constant OWNER_LINE]);
##  - THE CARDS NEW TO THE COLLECTION since it was last opened (the owner,
##    2026-12-22: "New cards marked in the Collection"; [method
##    ArcaneInk.fresh_of]) wear the reveal's red "New" seal, stand first in
##    the Inventory and are counted in the well as it opens ([constant
##    FRESH_LINE]); this visit is the one that shows them ([method
##    ArcaneInk.seen]);
##  - cards of a card pack not installed now stay in the collection by name
##    (`missing`): a line beside the Stats counts them and opens their list
##    ([method open_missing]), as the Deck menu does; they cannot be added;
##  - no door to a card the player does not own: no sealed dice, AutoDeck
##    pool, AutoDeck, Booster Draft, proxies or import ([constant LEFT_OUT]);
##  - Extras is a filter of the collection: every source on at each visit,
##    only the sets its cards were first printed in, never written over the
##    ordinary builder's switches (as in [AdventureBuilder]).
## With player profiles off, or for a guest, the mode is not offered
## ([method offered]). Done, as in the ordinary builder, goes back to the title.

## What the collection is, whole: on the title slab's tooltip and the
## well's while it rests on [constant WELL_LINE].
const ABOUT := "Your collection is a reward record, like a wall of medals: build from it if you like — every deck stays playable. Basic lands are free."
## The same in the well's one line (at 1280 × 800 the well under the large
## Showcase shows one line of message), said on opening and kept between
## messages ([method _resting_line]).
const WELL_LINE := "A wall of medals. Basic lands are free."
## Said on opening a collection with no card yet (one line of the well too).
const EMPTY := "No cards yet: duels earn ink for the Inkwells."
## Said on opening a collection with cards new to it (one line of the well).
const FRESH_LINE := "%d new cards since your last visit: they come first."
const FRESH_ONE := "1 new card since your last visit: it comes first."
## The seal on a new card's corner, its radius.
const FRESH_SEAL := 15.0
## Under the deck's name on the title slab: whose collection this is.
const OWNER_LINE := "%s's collection"
const OWNER_GUEST := "Your collection"
## The Inventory's name on its bar row ([member CardArea.title]).
const INVENTORY_TITLE := "Your collection"
## A command that would bring in a card the player does not own.
const NOT_HERE := "Here you build from your collection."
const LEFT_OUT: Array[String] = [AI_COMMAND, "Add proxy card", "Import deck", "Booster Draft"]
## The refusals of a copy past the collection ([method _sealed_refusal]).
const NO_COPY := "Your collection has no %s"
const ONE_COPY := "Your collection holds only one %s"
const COPIES := "Your collection holds only %d %s"
const NOT_INSTALLED := "%s: its card pack is not installed"
## A deck loaded with copies beyond the collection ([method beyond]); one
## copy is said as one (the bug campaign of 2026-12-22, bink-6).
const BEYOND := "%s loaded: %d of its cards are not in your collection. It stays playable."
const BEYOND_ONE := "%s loaded: 1 of its cards is not in your collection. It stays playable."
## The cards of a pack not installed: the line beside the Stats, its
## tooltip, the Deck menu's entry and their window.
const MISSING_LINE := "%d not installed…"
const MISSING_TIP := "%d card%s of your collection in card packs not installed: see which"
const MISSING_COMMAND := "Cards not installed"
const MISSING_TITLE := "Not installed"
const MISSING_SAID := "These cards are in your collection, but their card packs are not installed. Install the packs again to build with them."
## The window's list: a line's height, and the lines shown before it scrolls.
const MISSING_ROW := 28.0
const MISSING_ROWS := 10
## The longest name read from the collection: no card's comes near it.
const NAME_MOST := 200
## The basic lands a deck here takes freely, those the card registry holds
## ([member free_lands]), and the copies of each the pool offers: more than any
## deck may hold ([constant DeckModel.MAX_TOTAL] in each pile).
const FREE_LANDS: Array[String] = ["Plains", "Island", "Swamp", "Mountain", "Forest",
	"Snow-Covered Plains", "Snow-Covered Island", "Snow-Covered Swamp", "Snow-Covered Mountain",
	"Snow-Covered Forest"]
const FREE_COPIES := 2 * DeckModel.MAX_TOTAL

## The player whose collection this is ([method PlayerProfiles.by_id]).
var profile_id := ""
## Where the collection comes from: a Callable returning `{"owned": {name:
## copies}, "missing": {name: copies}}`; unset, Arcane Ink's own file
## ([method read_collection]). Read as the builder opens and when a card
## pack is switched on or off.
var source := Callable()
## The player's cards the game knows now, and those it does not (a pack
## not installed), `{name: copies}` each ([method _read]).
var owned: Dictionary = {}
var missing: Dictionary = {}
## The free basic lands the game holds now, `{name: true}` ([method _read]).
var free_lands: Dictionary = {}
## The cards new to the collection as it opened, `{name: true}`.
var fresh: Dictionary = {}
var _owner: Label
var _who := ""
var _missing_button: Button


# ------------------------------------------------------------ the door --

## Whether the collection mode is offered for [param id]: a player of this
## computer, never the guest (""), and only while player profiles are on —
## [method ArcaneInk.offered], which the Players window asks without
## compiling this builder (hink-2).
static func offered(id: String) -> bool:
	return ArcaneInk.offered(id)


## THE OPTIONS SWITCH, "Player profiles" ([method PlayerProfiles.enabled]).
static func profiles_on() -> bool:
	return PlayerProfiles.enabled()


## A builder on [param id]'s collection, not yet in the tree; null when the
## mode is not offered ([method offered]).
static func make(id: String) -> CollectionBuilder:
	if not offered(id):
		return null
	var builder := CollectionBuilder.new()
	builder.name = "CollectionBuilder"
	builder.profile_id = id
	return builder


## THE PLAYER'S "Collection" BUTTON: the Deck Builder on [param id]'s
## collection in place of the screen on show, as every room of the title
## opens (Done goes back to the title). The builder, or null — and nothing
## changes — when the mode is not offered: profiles off, a guest, a player
## not there ([method offered]).
static func open_collection(id: String) -> CollectionBuilder:
	var builder := make(id)
	if builder == null:
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.change_scene_to_node(builder) != OK:
		builder.free()
		return null
	return builder


## [param id]'s collection from Arcane Ink: `{"owned": ArcaneInk.owned_counts,
## "missing": {name: copies}}`, the missing ones by name from [method
## ArcaneInk.of] (owned names not in the installed pool now).
static func read_collection(id: String) -> Dictionary:
	var lost := {}
	var snapshot: Dictionary = ArcaneInk.of(id)
	var collection: Variant = snapshot.get("collection", {})
	var names: Variant = snapshot.get("missing", [])
	if names is Array:
		for card_name in names:
			lost[String(card_name)] = (collection as Dictionary).get(card_name, 1) if collection is Dictionary else 1
	return {"owned": ArcaneInk.owned_counts(id), "missing": lost}


# ------------------------------------------------------- the opening --

func _ready() -> void:
	# Made in code, not from the builder's full-rect .tscn: offsets too, or
	# the surface stays 0 × 0.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	super._ready()
	if owned.is_empty() and missing.is_empty(): _say(EMPTY)
	elif fresh.is_empty(): _say(WELL_LINE)
	else: _say(FRESH_ONE if fresh.size() == 1 else FRESH_LINE % fresh.size())


## THE COLLECTION GOES IN BEFORE THE FIRST FILL ([method
## DeckBuilderScreen._before_first_fill]): the Inventory is walked once, over
## the player's cards.
func _before_first_fill() -> void:
	_read()
	_read_fresh()
	var pool := SealedPool.new()
	pool.counts = _pool_counts()
	_put_pool_in_force(pool)
	# The badge is the copies in hand, as under any pool — none on a free land.
	_inventory.count_source = _copies_in_hand
	_inventory.title = INVENTORY_TITLE
	if not fresh.is_empty():
		_inventory.mark_for = func(card_name: String) -> bool: return fresh.has(card_name)
		_inventory.mark_make = func() -> Control: return InkDrawing.NewSeal.new(FRESH_SEAL)
	_dice_button.hide()
	_pool_button.hide()
	_build_owner_line()
	_build_missing_line()
	# Laid out again with the dice and the pool hidden: the row takes their
	# room ([method DeckBuilderScreen._layout]).
	_layout()


## [member owned] and [member missing] from [member source] (else Arcane
## Ink). A name the card registry does not hold now is missing, whichever
## list it came in; a count that is not a whole number above 0 is dropped
## (the file is the player's, and untrusted), and so is a name longer than
## any card's ([constant NAME_MOST]).
func _read() -> void:
	var read: Variant = source.call() if source.is_valid() else read_collection(profile_id)
	var all := {}
	if read is Dictionary:
		# The owned list last: its count wins a name in both.
		for part: Variant in [(read as Dictionary).get("missing", {}), (read as Dictionary).get("owned", {})]:
			if not part is Dictionary:
				continue
			for card_name: Variant in part:
				var copies: Variant = (part as Dictionary)[card_name]
				var named := String(card_name)
				if (copies is int or copies is float) and int(copies) > 0 and named != "" \
						and named.length() <= NAME_MOST:
					all[String(card_name)] = int(copies)
	owned = {}
	missing = {}
	for card_name: String in all:
		if CardRegistry.has_card(card_name):
			owned[card_name] = all[card_name]
		else:
			missing[card_name] = all[card_name]
	free_lands = {}
	for land in FREE_LANDS:
		if CardRegistry.has_card(land) and DeckFormat.is_basic(land):
			free_lands[land] = true


## The cards new to the collection: those Arcane Ink keeps as new, a free
## land aside, that the game knows now — a card of a pack not installed is
## new when the pack is back. Seen from here on ([method ArcaneInk.seen]).
func _read_fresh() -> void:
	if source.is_valid(): return
	var shown: Array = []
	for card_name: String in ArcaneInk.fresh_of(profile_id):
		if owned.has(card_name): shown.append(card_name)
	for card_name in shown:
		if not free_lands.has(card_name): fresh[card_name] = true
	ArcaneInk.seen(profile_id, shown)


## The new cards first, each half in the sort's own order.
func _arranged(entries: Array) -> Array:
	if fresh.is_empty(): return entries
	var first: Array = []
	var rest: Array = []
	for entry in entries: (first if fresh.has((entry[0] as CardData).card_name) else rest).append(entry)
	first.append_array(rest)
	return first


## The pool in force: the owned cards, and every free land many times over.
func _pool_counts() -> Dictionary:
	var counts := owned.duplicate()
	for land in free_lands:
		counts[land] = FREE_COPIES
	return counts


## The Inventory's badge: the copies in hand, none on a free land.
func _copies_in_hand(card_name: String) -> int:
	if sealed == null or free_lands.has(card_name):
		return 0
	return sealed.copies_of(card_name) - deck.copies_of(card_name)


## The count line's and the corner's copies: the player's own cards in hand,
## the free lands left out.
func _copies_listed() -> int:
	var copies := 0
	for entry in _inventory._visible_entries():
		if not free_lands.has((entry[0] as CardData).card_name):
			copies += int(entry[1])
	return copies


## A pack switched on or off: the collection read again — a card of the
## pack is in the Inventory or listed apart — before the screen's own
## refresh.
func _on_card_packs_changed(id: String, enabled: bool) -> void:
	_read()
	if sealed != null:
		sealed.counts = _pool_counts()
	_show_missing()
	super._on_card_packs_changed(id, enabled)


# ---------------------------------------------- the title slab, the well --

## The player's name under the deck's on the title slab, in words.
func _build_owner_line() -> void:
	_who = String(PlayerProfiles.by_id(profile_id).get("name", ""))
	_header_label.anchor_bottom = 0.62
	_header_label.offset_bottom = 0
	_header_label.add_theme_font_size_override("font_size", 16)
	_owner = OriginalDialog.label("", 14, true)
	_owner.name = "CollectionOwner"
	_owner.anchor_top = 0.56
	_owner.anchor_right = 1.0
	_owner.anchor_bottom = 1.0
	_owner.offset_bottom = -3
	_owner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_owner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_owner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	_owner.clip_text = true
	_owner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_slab.add_child(_owner)


## "Alice's collection" (the player's name from [PlayerProfiles], read as
## the builder opens: every card click refreshes the slab).
func owner_text() -> String:
	return OWNER_LINE % _who if _who != "" else OWNER_GUEST


func refresh() -> void:
	super.refresh()
	if _owner != null:
		_owner.text = owner_text()
		_header_slab.tooltip_text = "%s\n%s\n\n%s\n\nDeck Info — name this deck" % [deck.deck_name,
			owner_text(), ABOUT]


## The well's line once a message has had its few seconds: what the
## collection is.
func _resting_line() -> String:
	return WELL_LINE


## The well's tooltip: the whole of [constant ABOUT] while the well rests
## on [constant WELL_LINE], none under any other message.
func _say(text: String, warning := false) -> void:
	super._say(text, warning)
	_tip_the_well()


func _process(delta: float) -> void:
	super._process(delta)
	_tip_the_well()


func _tip_the_well() -> void:
	if _status_label == null:
		return
	var resting := _status_label.text == WELL_LINE
	if resting == (_status_label.tooltip_text != ""):
		return
	_status_label.tooltip_text = ABOUT if resting else ""
	_status_label.mouse_filter = Control.MOUSE_FILTER_PASS if resting else Control.MOUSE_FILTER_IGNORE


## What the Inventory's copies are called ([method _update_count_line]).
func _pool_caption() -> String:
	return "of your cards to add"


# ------------------------------------------------------ the copy rule --

## The one gate every door into the deck passes ([method
## DeckBuilderScreen._sealed_refusal]), in the collection's words; a card of
## a pack not installed is never added; a free land always is.
func _sealed_refusal(card_name: String) -> String:
	if sealed == null or free_lands.has(card_name):
		return ""
	if missing.has(card_name):
		return NOT_INSTALLED % card_name
	var held := sealed.copies_of(card_name)
	if held == 0:
		return NO_COPY % card_name
	if deck.copies_of(card_name) >= held:
		return ONE_COPY % card_name if held == 1 else COPIES % [held, card_name]
	return ""


## The collection stays in force: the dice are not here.
func _leave_sealed() -> void:
	pass


## The copies of the deck on show (and its sideboard) beyond the collection
## — a deck loaded or put back by Undo; 0 for a deck built here.
func beyond() -> int:
	var over := 0
	var seen := {}
	for card_name in deck.names() + deck.side_names():
		if seen.has(card_name):
			continue
		seen[card_name] = true
		if not free_lands.has(card_name):
			over += maxi(0, deck.copies_of(card_name) - int(owned.get(card_name, 0)))
	return over


## A deck loaded whole, as the ordinary builder loads it — the collection
## never limits play — and the copies beyond the collection said.
func _finish_load(loaded: DeckModel, report: Array, path := "") -> void:
	super._finish_load(loaded, report, path)
	var over := beyond()
	if over > 0 and report.is_empty():
		_say(BEYOND_ONE % deck.deck_name if over == 1 else BEYOND % [deck.deck_name, over])


func _command_labels() -> Array[String]:
	var out: Array[String] = []
	for label in super._command_labels():
		if not LEFT_OUT.has(label):
			out.append(label)
	if not missing.is_empty():
		out.append(MISSING_COMMAND)
	return out


func _run_command(label: String) -> void:
	if LEFT_OUT.has(label):
		_say(NOT_HERE, true)
		return
	if label == MISSING_COMMAND:
		_audio.play(DeckAudio.CUE_BUTTON)
		open_missing()
		return
	super._run_command(label)


# ------------------------------------- Extras, a filter of the collection --

## Every source on at each visit: the ordinary builder's switches ("1997"
## off) would hide the player's own cards with nothing said.
func _restore_extras() -> void:
	_saved_extras = _extras_state()


## ...and what Extras does here stays here.
func _remember_extras() -> void:
	pass


## ...and the filters start open: the whole collection is on show.
func _filter_memory() -> String:
	return ""


## The Extras rows of the sets the collection's cards were first printed in.
func _offers_source(id: String) -> bool:
	var set_source := String(FilterBar.SOURCE_KEYS.get(id, ""))
	for card_name in owned:
		if DeckFilter.first_printed_in(String(card_name), set_source):
			return true
	return false


# ----------------------------------------------- the cards not installed --

## THE LINE THAT COUNTS THE CARDS OF PACKS NOT INSTALLED and opens their
## list ([method open_missing]); hidden while there are none. It FLOATS
## over the information column's first line, right of the Stats' heading
## and left of the Card variant button, as that button floats (the column
## under the large Showcase has no line to spare at 1280 × 800: a line of
## its own pushed the well's message out of sight), and wears the
## complaint line's clickable tan.
func _build_missing_line() -> void:
	_missing_button = OriginalDialog.choice_line("")
	_missing_button.name = "NotInstalled"
	_missing_button.add_theme_font_size_override("font_size", MISSING_FONT)
	_missing_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_missing_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	_missing_button.clip_text = true
	_missing_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_missing_button.focus_mode = Control.FOCUS_ALL
	_missing_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_missing_button.pressed.connect(open_missing)
	add_child(_missing_button)
	# Over the column for the pointer, as the variant button is — and before
	# any window: one opened later comes after both, and over them.
	_variant_button.move_to_front()
	_show_missing()


## The line's letters, and the room the Stats' heading keeps on its left
## ("Stats (100 cards)" at the column's 12 px).
const MISSING_FONT := 12
const MISSING_AFTER_STATS := 100.0


func _show_missing() -> void:
	if _missing_button == null:
		return
	var total := 0
	for card_name in missing:
		total += int(missing[card_name])
	_missing_button.text = MISSING_LINE % total
	_missing_button.tooltip_text = MISSING_TIP % [total, "" if total == 1 else "s"]
	_missing_button.visible = total > 0


## The line ([method _build_missing_line]); null before the builder opens.
func missing_line() -> Button:
	return _missing_button


func _layout() -> void:
	super._layout()
	if _missing_button == null:
		return
	var left := _left_scroll.position.x + MISSING_AFTER_STATS
	var right := _variant_button.position.x - 4.0
	var tall := maxf(_missing_button.get_combined_minimum_size().y, 18.0)
	_missing_button.position = Vector2(left, _left_scroll.position.y - 2.0)
	_missing_button.size = Vector2(maxf(0.0, right - left), tall)


## THE LIST OF THE CARDS NOT INSTALLED, by name in order, each with its
## copies: they stay in the collection and come back with their pack. OK
## holds the keys (Up and Down scroll the list); Escape and a pad's B close
## it as every window here closes ([method DeckBuilderScreen._on_escape]).
func open_missing() -> void:
	if missing.is_empty() or _dialog_busy():
		return
	var names: Array = missing.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String(a).naturalnocasecmp_to(String(b)) < 0)
	var rows := mini(names.size(), MISSING_ROWS)
	var dialog := OriginalDialog.create(MISSING_TITLE, Vector2(540, 170.0 + MISSING_ROW * rows))
	dialog.name = "NotInstalledBox"
	var said := OriginalDialog.label(MISSING_SAID, 14)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 480
	dialog.body().add_child(said)
	var scroll := ScrollContainer.new()
	scroll.name = "MissingList"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(480, MISSING_ROW * rows)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A row each name, no gap: the list is as tall as its rows, and a bar
	# shows only past [constant MISSING_ROWS].
	column.add_theme_constant_override("separation", 0)
	for card_name in names:
		var copies := int(missing[card_name])
		# A name no card has came from the file: shown as the file has it,
		# less a crowd of emoji the text box could not lay out ([TextGuard]).
		var shown := TextGuard.clean(String(card_name))
		var line := OriginalDialog.label(shown if copies == 1 else "%d × %s" % [copies, shown], 14)
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.custom_minimum_size = Vector2(460, MISSING_ROW)
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		column.add_child(line)
	scroll.add_child(column)
	dialog.body().add_child(scroll)
	var ok := dialog.add_button("OK")
	ok.name = "MissingOK"
	ok.pressed.connect(dialog.dismiss)
	# The one button keeps the keys: no arrow walks out of the window onto
	# the cards under it ([method DeckBuilderScreen._show_dialog]); Up and
	# Down, and the page keys, turn the list instead.
	var here := ok.get_path_to(ok)
	ok.focus_neighbor_left = here
	ok.focus_neighbor_right = here
	ok.focus_neighbor_top = here
	ok.focus_neighbor_bottom = here
	ok.focus_next = here
	ok.focus_previous = here
	ok.gui_input.connect(func(event: InputEvent) -> void:
		var step := 0
		if event.is_action_pressed("ui_up", true):
			step = -1
		elif event.is_action_pressed("ui_down", true):
			step = 1
		elif event.is_action_pressed("ui_page_up", true):
			step = -rows
		elif event.is_action_pressed("ui_page_down", true):
			step = rows
		if step != 0:
			scroll.scroll_vertical += int(step * MISSING_ROW)
			ok.accept_event())
	var held := get_viewport().gui_get_focus_owner()
	var hidden := held == null or not held.has_focus(true)
	_show_dialog(dialog)
	ok.grab_focus(hidden)
