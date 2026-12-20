class_name SetupScreen
extends Control
## The battle-setup screen: everything about the duel is decided HERE,
## then "Go" starts it (or "Back" returns to the title) — the flow the
## original's start-duel dialog served, dressed in its own backdrop
## (Winbk_Startduel) and stone panels.
##
## Choices: battle mode (hotseat / vs AI / AI-vs-AI demo), per-seat deck
## (every deck in decks/ that loads strictly, or `<random deck>`), name,
## starting life, AI difficulty for AI seats, and the demo's watchable
## pace. Everything lands in one DuelConfig handed to the duel screen.
##
## DETERMINISM. "Go" resolves the duel's RNG seed FIRST and puts it in the
## config, then makes every random choice this screen owns off an RNG
## seeded from it. So a seed does not merely replay the shuffles — it
## replays which decks `<random deck>` chose as well, and a duel is
## reproducible from its logged seed alone.
##
## WHAT YOU PLAYED LAST IS WHAT YOU OPEN ON. `[QoL]`: every choice on
## this screen except the seed is written down when `Go!` starts a duel
## and read back the next time the screen opens — see
## [method _remember_choices] for which, and why the seed is left out.
##
## THIS SCREEN IS A DOOR INTO A DUEL, which means it is one of the places
## the [ProxyCard] boundary is held. A deck holding proxies is LISTED here
## (marked, and with the names on its tooltip) but refused twice over:
## once live, on the note under the picker, and again on `Go!` before any
## config is handed over. `<random deck>` never draws one. See
## [method _scan_decks] for the two lists that make that true.

enum BattleMode { HOTSEAT, VS_AI, DEMO }

var _mode := BattleMode.VS_AI
var _mode_buttons: Array[Button] = []
## What an unnamed AI seat is called. The owner's pick, and it does the
## job the old "AI <skill>" label did badly: a name that cannot lie about
## which pilot the duel will actually get, because it does not claim a
## skill at all. Two of them, because AI Demo seats both sides — and the
## second is the sequel, not the same machine twice.
const AI_NAMES := ["HAL 9000", "HAL 9001"]

## The settings panel's MINIMUM width — the content usually asks for more
## and gets it ([method _fit_panel]) — and the breathing room around it.
## The margin is the Options screen's number: the two screens are the same
## shape of thing and a player moves between them.
const PANEL_WIDTH := 760.0
const PANEL_MARGIN := 12.0

var _panel: Control
var _panel_content: Control

var _deck_options: Array[OptionButton] = []
var _name_edits: Array[LineEdit] = []
## The player button beside each name field (campaign 2026-12-18, oprof:
## [ProfileSeatButton]); the field itself stays in [member _name_edits].
var _profile_buttons: Array[ProfileSeatButton] = []
var _life_spins: Array[SpinBox] = []
var _difficulty_options: Array[OptionButton] = []
var _unfair_checks: Array[CheckBox] = []
var _challenge_groups: Array[VBoxContainer] = []
var _challenge_notes: Array[Label] = []
## Retained separately while the picker displays the locked Wizard level.
var _fair_skills: Array[int] = [3, 3]
## Their labels, kept so they can be hidden with them.
var _difficulty_labels: Array[Label] = []
## The chosen-portrait row under each duelist face.
var _portrait_rects: Array[TextureRect] = []
## Each seat's dice ([method randomize_seat]).
var _dice_buttons: Array[Button] = []
const DICE_TIP := "Roll this seat: a deck, a name and a look at random"
var _portrait_captions: Array[Label] = []
var _portrait_arrows: Array = []
## `Back` / `Go!`, pinned under the scroller rather than in it.
var _action_row: Control
## The `Test hands` button, last in the scroller ([method _build_test_hands_row]).
var _test_hands_button: Button
var _pace_slider: HSlider
var _pace_row: HBoxContainer
## `&Ante` — the original's match parameter, ticked by default.
var _ante_check: CheckBox
## `&Free play` / `&Best of:` — the radio pair that decides whether this
## is one duel or a match, and the length when it is one ([MatchState]).
var _free_play: CheckBox
var _best_of_check: CheckBox
var _best_of_option: OptionButton
## `Side&board between duels` — the other match parameter.
var _sideboard_check: CheckBox
## `Opponent:` — the five formats, the radio group at the top of the
## original's screen ([DeckFormat]).
var _format_option: OptionButton
## [QoL] The duel's SEED, typed. Ours — the original had no such field.
var _seed_edit: LineEdit
## The line under the picker: what this format allows, and whether the
## chosen decks pass it.
var _format_note: Label
## Every deck the pickers list, playable or not (see [method _scan_decks]).
var _deck_paths: Array[String] = []
## The subset `<random deck>` may draw from: the decks that load STRICTLY,
## i.e. the ones this screen would not refuse. A seed that could hand a
## seat a deck holding [ProxyCard]s would be a seed that cannot start a
## duel, which is not a choice worth offering.
var _playable_paths: Array[String] = []
## Deck path -> the proxy names it holds, for every listed deck that holds
## any. Worked out once in [method _scan_decks]; the picker's row text and
## its tooltip both read it, and so does the note.
var _proxy_paths: Dictionary = {}
## Deck path -> the colours its cards are ([method DeckStore.colors_of]),
## for every listed deck. The picker rows wear them as pips.
var _deck_masks: Dictionary = {}
## Deck path -> the pack ids its `# requires-pack:` lines declare that are
## not enabled. The Deck Builder acts on that line (it offers to enable
## the pack); this screen threw it away, so a Pack 3 deck with the pack
## off was listed as a proxy deck and refused with a list of cards to
## replace — the wrong remedy for a deck that only needs its pack on.
## Such a deck is listed, marked, kept out of `<random deck>` and refused
## with the pack's name.
var _pack_paths: Dictionary = {}
## Deck path -> the `name:` its file declares, for the picker's row text.
## A file name is all the 1997 list could show (an eight-character DOS
## name); ours carry a title, and `Kzzy'n - The Dragon Lord` reads better
## than `Kzzy N The Dragon Lord`. A file with no title is labelled by its
## file name, as before.
var _deck_titles: Dictionary = {}
## THE TWO LISTS GROUPED UNDER THEIR HEADINGS ([method DeckGroups.grouped]),
## worked out ONCE in [method _scan_decks] and walked by both pickers.
## [method DeckGroups.of] opens the deck file to read its `# group:`
## line, and the picker used to ask it per heading: for every heading,
## every playable deck, for each of two seats — some seven thousand
## reads of three hundred files, 230 of the 400 ms between the press on
## Magic Battle and the screen on the desk (2026-10-01, "a bit
## sluggish"), and the better part of a second on a handheld, where a
## read out of the package is dearer. Grouped here from the one read
## [method _scan_decks] makes of each file, and the seats share the answer.
var _grouped_paths: Dictionary = {}
var _grouped_playable: Dictionary = {}
# --- campaign 2026-10-12 f-deck: the random rows follow the chosen format ---
## Deck path -> `[cards, sideboard]` for every playable deck, from the one
## parse [method _scan_decks] makes of it, so the chosen format can be
## asked of every deck without reading a file again.
var _playable_lists: Dictionary = {}
## Deck path -> its heading, from the same scan.
var _scan_groups: Dictionary = {}
## Format -> the playable decks it accepts ([method _format_playable]),
## worked out the first time that format is chosen.
var _legal_by_format: Dictionary = {}
## `Go!` has been pressed and the duel built. `queue_free()` defers, so a
## second press in the same frame (a double-click, a held Return) used to
## build a second duel under `root` and orphan the first, still running
## (2026-09-02). Once this is set the screen is on its way out and
## presses do nothing.
var _leaving := false
## THE DUELIST'S FACE, per seat — the same 1997 portrait the duel's life
## register flips over to (see [DuelistFace]), shown here because the deck
## you pick IS the duelist you will be.
var _face_rects: Array[TextureRect] = []
var _face_captions: Array[Label] = []
## Deck path -> its dominant colour key, worked out once. Re-deriving it
## on every click of the picker would re-read and re-validate the file.
var _deck_colors: Dictionary = {}

## [QoL] `Your territory background` — the original's own two lists, in a
## place the original never put them. See [method _build_territory_row].
var _territory_color: OptionButton
var _territory_type: OptionButton
var _territory_preview: Control
## Both seats' rows, by seat — seat 2's is shown at a hotseat table only
## (the owner, 2026-11-18); the three above are seat 1's.
var _territory_rows: Array[Control] = []
var _territory_captions: Array[Label] = []
var _territory_colors: Array[OptionButton] = []
var _territory_types: Array[OptionButton] = []
var _territory_previews: Array[Control] = []

const DIFFICULTIES := ["Apprentice", "Magician", "Sorcerer", "Wizard"]

## What the four levels mean, for the picker's tooltip — the same
## [AiProfile] presets the Deck Lab's `--profile-a/--profile-b` name, so a
## player and a tester read one description. Kept next to DIFFICULTIES
## because the order is the order.
const DIFFICULTY_TOOLTIP := \
	"Four fair difficulty levels. None sees your hidden hand or future draws. " \
	+ "Stronger levels study more possibilities; lower ones make more deliberate mistakes.\n" \
	+ "Apprentice: fumbles a third of its plays, never holds instants " \
	+ "open (sorcery-speed Magic), never sideboards.\n" \
	+ "Magician: holds instants and mana for them; counters only the " \
	+ "biggest threats; may sideboard 2 cards.\n" \
	+ "Sorcerer: few mistakes; reads your crack-back before it attacks; " \
	+ "plays engines, pays sacrifices, casts spells with a moment, counts " \
	+ "cards and paces its draws; may sideboard 3 cards.\n" \
	+ "Wizard: no deliberate mistakes, the deepest analysis; may " \
	+ "sideboard 4 cards.\n" \
	+ "Unfair is a separate opt-in Wizard challenge that sees your current hand."

## `<random deck>` — the original's own entry, verbatim, and its own place:
## first in the deck list, above the decks themselves
## (`Program/Text.res:2866`, `@SHELLPAGE_MULTIDUEL`, whose `&Your deck:`
## label is the list this sits in). Picking it hands the choice to the
## duel's seed instead of to the player.
const RANDOM_DECK := "<random deck>"

## `<random from …>` — the same choice, POOLED. The 2026-09-05 playtest
## asked for it in one sentence: *"I want to play against AI random decks
## but only from the 1997 original game, nothing else."*
##
## THE POOL IS THE GROUP, and it needed no new control because the list is
## already partitioned by provenance ([method DeckGroups.grouped]): the row
## goes under the heading it draws from, so the pool is named where the
## player is already looking when they want it. Every group gets one, so
## "only Coyote Tex" and "only my own" are the same feature rather than
## eleven decisions.
##
## It rides in the row's METADATA, which is why no index moves: `""` is
## "any deck", a path is "that deck", and this prefix plus a group name is
## "any deck filed there". [method _row_of_deck] skips all three kinds of
## non-deck row.
const GROUP_RANDOM := "group:"
## [QoL] The size of one colour pip on a deck row — the Deck Builder's
## `LOAD_PIP`, so the two lists wear the same pips.
const DECK_PIP := 14

## The duelist portrait's own size — the 120x88 the original drew
## `Life_<colour>pict.pic` at, and the size of the life register it is the
## other side of. Shown at 1:1, never stretched.
const FACE_SIZE := Vector2(120, 88)
## The chosen portrait under it. THE SAME WIDTH as the duelist frame, so
## the seat row — which is what sets this screen's width
## ([method _fit_panel]) — does not grow when a player installs art; the
## height is that width at the original sheet's own 137x169 aspect, so a
## 1997 face fills the box exactly and anything else is fitted into it.
const PORTRAIT_SIZE := Vector2(120, 148)
## Where a seat's chosen portrait is remembered, by ID.
const PORTRAIT_KEY := PortraitLibrary.SEAT_KEY
## Where the rest of the screen is remembered ([method _remember_choices]):
## one [Settings] key per control, under this prefix — `battle_mode`,
## `battle_deck_0`, ... — so they read as one family in the file and
## [method forget_choices] can drop them as one.
const REMEMBER_PREFIX := "battle_"
## The whole family, seat-numbered where a control is per seat. The one
## list that [method _remember_choices], [method _restore_choices] and
## [method forget_choices] all agree on.
const REMEMBERED_KEYS: Array[String] = [
	"mode", "format", "ante", "best_of", "sideboard", "demo_pace",
	"deck_0", "deck_1", "name_0", "name_1", "life_0", "life_1",
	"skill_0", "skill_1", "unfair_0", "unfair_1"]
## What the caption says when the player has no portrait art at all.
const NO_PORTRAITS := "(no portraits)"

## The territory preview beside the two lists: 160 wide at the BOARD
## HALF's own aspect (914x400 = 2.285, measured on the live duel screen at
## 1280x800), so 160 / 2.285 = 70 tall. Anything else would frame a `Line
## drawing` differently here than in the duel.
const TERRITORY_PREVIEW := Vector2(160, 70)
## The line beneath a territory row's caption: what the background is.
const PLAY_MAT := "(play-mat)"


func _ready() -> void:
	_scan_decks()
	_build_ui()
	# The remembered choices go on BEFORE the faces and the note are
	# worked out, because both read the pickers; and the mode is applied
	# inside, since a stored name only makes sense once the seats know
	# whose they are.
	_restore_choices()
	for pid in 2:
		_update_face(pid)
	_update_territory_preview()
	_refresh_format_note()
	# THE SHELL'S BED CARRIES INTO THIS ROOM. Magic Battle is the title
	# screen's own next room — you reach it by pressing a button on the
	# shell and you go back with `Back` — so falling silent on the way in
	# made the menu music read as a title-screen jingle rather than as the
	# front of the game (2026-09-05 playtest: *"the magic battle GUI menu
	# should have also the same music as main menu"*). Since 2026-09-07 the
	# bed is the `ShellMusic` autoload's, so it does not even restart at
	# the door: a room that follows a room is a room in which the music
	# never stopped. `Go!` stops it (`_start_battle`), Back does not.
	# Reached through the tree and not by name: `DeckLab/simulate.gd` and
	# every other `-s` script that reads `SetupScreen.random_deck_path`
	# compiles this file BEFORE the autoloads register, and a bare
	# `ShellMusic` there was a compile error on the first pass (Godot
	# retried and ran, but every Lab log opened with it).
	_shell_music_call(&"play")
	# THE DUEL MADE READY WHILE IT IS SET UP (the smoothness pass, 0.50.66):
	# its pictures, sounds and stones off the thread that draws, so `Go!`
	# opens it without the first duel's freeze ([DuelWarmup]; nothing
	# headless) — in the colours of the decks picked now, and again as a
	# pick brings colours not warmed yet ([method _warm_duel]).
	_warm_duel()
	# HELD UPRIGHT, THE SCREEN LAYS ITSELF OUT FOR A THUMB ([method
	# _claim_upright]); sideways, or with the switch off, nothing moves.
	_claim_upright()
	get_window().size_changed.connect(_claim_upright)
	# THE KEYBOARD AND THE D-PAD START ON THE MODE ROW (2026-09-27, the
	# Steam Deck release): the chosen mode holds the focus, so the first
	# arrow moves from something and Enter presses something, as on the
	# shell (`main.gd`). The scroller follows the focus down the list.
	for button in _mode_buttons:
		if button.button_pressed:
			button.grab_focus()
			return
	if not _mode_buttons.is_empty():
		_mode_buttons[0].grab_focus()



## The seat colours [method _warm_duel] has asked [DuelWarmup] for.
var _warmed: Dictionary = {}


## The duel warmed in the colours the two pickers hold: a deck's own colour
## (cached by [method _update_face]), and for a random row — a deck drawn
## at `Go!` — all five in full ([constant DuelWarmup.ANY_COLOR]; the owner,
## 2026-10-29: "Magic Battle warms all five colors only when a random deck
## is picked"; the first random duel read the colour it drew as it opened,
## ~100 ms with the 2x skin). Only what no earlier call asked for: a pick
## that brings nothing new starts nothing (null, as where none runs).
func _warm_duel() -> DuelWarmup:
	var colors: Array[String] = []
	var fresh := false
	for pid in 2:
		var meta: Variant = _deck_options[pid].get_selected_metadata()
		var path := str(meta) if meta != null else ""
		var color := DuelWarmup.ANY_COLOR if path == "" or path.begins_with(GROUP_RANDOM) \
			else _color_of(path)
		colors.append(color)
		if not _warmed.has(color) and not _warmed.has(DuelWarmup.ANY_COLOR):
			fresh = true
	if not fresh:
		return null
	for color in colors:
		_warmed[color] = true
	return DuelWarmup.warm(self, colors)


## The `ShellMusic` autoload, `play` or `stop`, looked up in the tree so
## this script compiles without it (see `_ready`); a headless run that has
## no autoloads — a `-s` script — simply has no music to start or stop.
func _shell_music_call(method: StringName) -> void:
	var music := get_node_or_null(^"/root/ShellMusic")
	if music != null:
		music.call(method)


## The `CardPacks` autoload, looked up in the tree for the reason
## `ShellMusic` is: a bare `CardPacks` in this file was the compile
## error every `deck_lab.sh` log opened with from the day the packs
## arrived until 2026-09-25 (Godot retried and ran, so nobody read it).
## `null` only where the autoload is not running at all.
func _card_packs() -> Node:
	return get_node_or_null(^"/root/CardPacks")


## Which of [param ids] the CardPacks autoload has NOT enabled — none
## when it is not running, so a deck is never refused for a pack this
## process cannot see. [param names] are the deck's cards: a declared pack
## whose cards another enabled pack provides is not a wall ([method
## CardPacks.effective_requirements], bug pass 2026-10-03).
func _missing_packs(ids: Array[String], names: Array[String] = []) -> Array[String]:
	var packs := _card_packs()
	if packs == null:
		return []
	return packs.missing_requirements(packs.effective_requirements(ids, names))


## The pack's label for a note or a refusal; the bare id without the
## autoload.
func _pack_label(id: String) -> String:
	var packs := _card_packs()
	return String(packs.label_for(id)) if packs != null else id


## Every deck this screen LISTS, from both deck directories — the ones the
## project ships and the ones the Deck Builder saves. DeckStore.all_deck_paths
## is the single list, so a deck saved in the builder is a deck that turns
## up here.
##
## TWO KINDS OF DECK GO IN, and [member _playable_paths] is the difference:
##
##  * a deck that loads STRICTLY is playable, and only those may be drawn
##    by `<random deck>` — the seed must never hand a seat a deck the
##    screen is then going to refuse;
##  * a deck that loads only LENIENTLY, i.e. one holding [ProxyCard]s, is
##    listed anyway, marked, and refused with its reasons the moment it is
##    selected ([method _refresh_format_note]) and again on `Go!`. It is
##    listed rather than hidden because a deck the player built and saved
##    that silently vanished from this list would be a mystery, and the
##    thing they need is the NAMES of the cards to replace.
##
## A file that will not parse at all is in neither list, as before.
##
## ONE READ PER DECK, ONE PARSE, A SECOND PARSE ONLY WHERE IT DIFFERS
## (2026-10-01, "a bit sluggish"). The file is read once and serves its
## cards ([method DeckList.from_text]) and its heading ([method
## DeckGroups.of_text]) both; it used to be opened for the strict load,
## for the lenient load, and for its heading again and again. A strict
## and a lenient parse walk the same lines and part only at a name the
## registry does not know — strict records an error and drops the card,
## lenient keeps it and notes a proxy — so a deck whose lenient parse
## noted NO proxy would parse identically under strict, and the lenient
## result stands in for both; only a deck with a proxy is parsed twice.
## WHAT THE LAST SCAN READ, KEPT BETWEEN VISITS: path -> [the file's
## text, its heading, its lenient list, its strict list (the same object
## when there was no proxy), its color mask]. Magic Battle opens from the
## title and again after every duel, and parsing all 330 shipped decks
## took 65-70 ms of each opening; the files are still READ every time (5
## ms) and a file is parsed again only when its text differs — so a deck
## saved a moment ago is seen whatever the clock or its size says. The
## lists are the registry's answer too (which names are cards), so the
## table is let go when the pool changes. Names and numbers only, never a
## [CardData]. The kept lists are read, never changed.
static var _scan_kept: Dictionary = {}
static var _scan_registry := -1
static var _scan_pool := -1


func _scan_decks() -> void:
	# The pool is in before the first parse, as the strict load that
	# used to come first saw to; the lenient parse asks the registry too.
	CardRegistry.ensure_loaded()
	var groups := {}
	if _scan_registry != CardRegistry.revision or _scan_pool != CardRegistry.size():
		_scan_kept.clear()
		_scan_registry = CardRegistry.revision
		_scan_pool = CardRegistry.size()
	var kept_now := {}
	for path in DeckStore.all_deck_paths():
		var text := DeckStore.read_text(path)
		# A FILE READ THE SAME AS LAST TIME IS NOT PARSED AGAIN (campaign
		# 2026-11-26, smooth1 #7): see [member _scan_kept].
		var kept: Array = _scan_kept.get(path, [])
		if kept.is_empty() or String(kept[0]) != text:
			var parsed := DeckList.from_text(text, path, false)
			kept = [text, DeckGroups.of_text(path, text), parsed,
				parsed if parsed.proxies.is_empty() else DeckList.from_text(text, path, true),
				DeckStore.colors_of(parsed)]
		kept_now[path] = kept
		groups[path] = kept[1]
		# THE DECLARED PACK COMES FIRST. With its pack off such a deck may
		# still load strictly (the pack only reprints its cards) or only
		# leniently (the pack is where its cards live); either way the
		# remedy is the pack, so the row says so and nothing else.
		var lenient: DeckList = kept[2]
		var deck: DeckList = kept[3]
		# [QoL] THE PIPS ARE THE LENIENT LOAD'S: a card that is not in the
		# registry has no colour to count either way, so the three rows
		# below agree, and a deck listed for its proxies still shows the
		# colours of the cards it does hold.
		_deck_masks[path] = kept[4]
		var deck_names: Array[String] = []
		deck_names.assign(lenient.cards + lenient.sideboard)
		var missing := _missing_packs(lenient.required_packs, deck_names)
		if not missing.is_empty() and lenient.errors.is_empty() \
				and lenient.cards.size() >= DeckModel.CASUAL_MIN_CARDS:
			_deck_paths.append(path)
			_pack_paths[path] = missing
			_deck_titles[path] = lenient.deck_name
			continue
		if deck.errors.is_empty() and deck.cards.size() >= DeckModel.CASUAL_MIN_CARDS:
			_deck_paths.append(path)
			_playable_paths.append(path)
			_deck_titles[path] = deck.deck_name
			# Kept for the format the player picks ([method _format_playable]).
			_playable_lists[path] = [deck.cards, deck.sideboard]
			continue
		if lenient.errors.is_empty() and not lenient.proxies.is_empty() \
				and lenient.cards.size() >= DeckModel.CASUAL_MIN_CARDS:
			_deck_paths.append(path)
			_proxy_paths[path] = lenient.proxies
			_deck_titles[path] = lenient.deck_name
	# Only the files still there are kept.
	_scan_kept = kept_now
	_deck_paths.sort()
	_playable_paths.sort()
	_scan_groups = groups
	_grouped_paths = DeckGroups.grouped(_deck_paths, groups)
	_grouped_playable = DeckGroups.grouped(_playable_paths, groups)


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var backdrop := GameSkin.texture("versus_background")
	if backdrop != null:
		var bg := TextureRect.new()
		bg.texture = backdrop
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
	else:
		var flat := ColorRect.new()
		flat.color = Color(0.09, 0.08, 0.07)
		flat.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(flat)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	# THE PANEL SCROLLS, and it is ANCHORED rather than centred on its own
	# size — the same fix the Options screen already carries, for the same
	# reason. A panel sized by its content and centred cannot be smaller
	# than that content, so a window shorter or narrower than the settings
	# loses BOTH ends of them: the 2026-09-03 playtest saw exactly that
	# ("the gui window of the magic battle settings clips out of the
	# screen"). Anchored to a fixed width and the window's full height
	# minus a margin, the panel is as big as it can be and never bigger,
	# and anything that does not fit scrolls instead of being cut off.
	var scroll := ScrollContainer.new()
	# AUTO, not DISABLED: a window too narrow for the seat boxes must
	# scroll sideways rather than cut them off, which is the whole point.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# GO! IS NOT PART OF THE SCROLL. The settings are a list that grows;
	# the two buttons that leave this screen are not, and when they rode
	# at the bottom of the list they were the first thing a short window
	# cut off — the 2026-09-03 playtest photographed `Back` and `Go!` with
	# their bottom bevel sliced away, and one more row of settings would
	# have hidden them entirely. They sit under the scroller now, inside
	# the panel, always whole and always reachable.
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 10)
	inside.add_child(scroll)
	inside.add_child(_build_action_row())
	var panel := UiChrome.panel_around(inside, 16.0)
	# CENTRED, and capped by the window. Anchored to the middle of the
	# screen on both axes; [method _fit_panel] then gives it the height its
	# settings actually need, or the height there is room for, whichever is
	# smaller — so it is a centred window on a big screen (the owner's ask,
	# 2026-09-03) and a full-height scroller on a small one, and it can
	# never hang off an edge again.
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	# GROW BOTH WAYS. Should anything still ask for more room than
	# [method _fit_panel] gave it, the extra has to come off both sides or
	# the panel walks off centre — which is exactly what happened when the
	# width was a constant.
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -PANEL_WIDTH * 0.5
	panel.offset_right = PANEL_WIDTH * 0.5
	add_child(panel)
	_panel = panel
	_panel_content = content
	# Both the window and the settings themselves can change height (Best
	# of, the format note), so re-fit on either.
	resized.connect(_fit_panel)
	content.minimum_size_changed.connect(_fit_panel)
	_fit_panel()

	var title := UiChrome.body_label("Magic Battle", 26)
	var title_font := GameSkin.font("font_title")
	if title_font != null:
		title.add_theme_font_override("font", title_font)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	# --- battle mode ---
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for pair in [["Hotseat", BattleMode.HOTSEAT], ["Duel the AI", BattleMode.VS_AI],
			["AI Demo", BattleMode.DEMO]]:
		var button := Button.new()
		button.text = pair[0]
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(150, 36)
		# The chosen mode wears gold (2026-09-17 playtest: "sometimes
		# hard to see which button is selected").
		UiChrome.gold_when_chosen(button)
		button.pressed.connect(_apply_mode.bind(pair[1]))
		mode_row.add_child(button)
		_mode_buttons.append(button)
	content.add_child(mode_row)

	# --- per-seat configuration ---
	var seats := HBoxContainer.new()
	seats.add_theme_constant_override("separation", 14)
	for pid in 2:
		var seat_row := HBoxContainer.new()
		seat_row.add_theme_constant_override("separation", 10)
		seat_row.add_child(_build_face(pid))
		var seat_box := VBoxContainer.new()
		seat_box.add_theme_constant_override("separation", 6)
		seat_box.custom_minimum_size.x = 300
		seat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat_row.add_child(seat_box)
		_seat_boxes.append(seat_box)
		# THE SEAT'S DICE (the owner, 2026-11-07: "a small randomize button
		# … at the top where most common changes are … the player and
		# opponent should have separate randomize buttons"), beside the
		# seat's heading: [method randomize_seat].
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 6)
		var seat_label := UiChrome.body_label("— Seat %d —" % (pid + 1), 16)
		seat_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.add_child(seat_label)
		var dice := UiChrome.menu_button("", Vector2(30, 30))
		dice.name = "Dice%d" % (pid + 1)
		dice.tooltip_text = DICE_TIP
		DiceIcon.on(dice)
		dice.pressed.connect(randomize_seat.bind(pid))
		heading.add_child(dice)
		_dice_buttons.append(dice)
		seat_box.add_child(heading)

		# `&Your deck:` (`Program/Text.res:2865`) — worded "Deck:" here
		# because this screen sets BOTH seats and "your" would be a lie on
		# one of them.
		seat_box.add_child(UiChrome.body_label("Deck:"))
		var deck_option := OptionButton.new()
		# A LIST IS NOT A LABEL. Godot sizes an OptionButton to its widest
		# ROW (`fit_to_longest_item`, on by default), which was harmless
		# while this picker held five starter decks and became a layout
		# bug the moment the 2026-09-02 port put 318 in it: the longest
		# name is 71 characters, and that one row pushed the seat column,
		# the panel and the whole screen past both edges of the window
		# (2026-09-03 playtest — the left-hand labels were cut off). The
		# full name still reads in the POPUP, which is where a list of 318
		# is read anyway.
		deck_option.fit_to_longest_item = false
		deck_option.clip_text = true
		deck_option.custom_minimum_size.x = 300
		_fill_deck_options(deck_option)
		# BOTH SEATS OPEN ON A RANDOM 1997 DECK. The screen used to open
		# on the first two decks in the list, which is alphabetical and so
		# always the same two — a Magic Battle you could start twice and
		# get the identical duel. The owner asked for the game's own decks
		# instead (2026-09-06), and the pooled draw built for exactly this
		# is already in the list: `<random from 1997 originals>` picks one
		# of the fifty-five decks the 1997 game shipped, and only those.
		#
		# Falls back to a real deck if that row is absent — a player whose
		# `decks/` folder has been emptied of the originals should still
		# get a working picker rather than an empty one.
		var opened := _row_of_group(deck_option, DeckGroups.ORIGINALS)
		deck_option.select(opened if opened >= 0
			else _row_of_deck(deck_option, pid))
		deck_option.item_selected.connect(func(_i: int) -> void: _on_deck_chosen(pid))
		seat_box.add_child(deck_option)
		_deck_options.append(deck_option)

		seat_box.add_child(UiChrome.body_label("Name:"))
		var name_edit := LineEdit.new()
		name_edit.text = "Player %d" % (pid + 1)
		name_edit.max_length = SEAT_NAME_MAX
		# THE PLAYER BESIDE THE NAME (campaign 2026-12-18, oprof): the field
		# in one row with its player button, a note under both — while the
		# players are switched on ([method PlayerProfiles.enabled]; campaign
		# 2026-12-20, iprof). Off, the field alone, as before them.
		if PlayerProfiles.enabled():
			var name_row := ProfileSeatButton.row_for(name_edit, "Seat %d" % (pid + 1), pid,
				func() -> String: return _default_name(pid, _mode))
			seat_box.add_child(name_row)
			_profile_buttons.append(name_row.get_meta(&"profile_button"))
		else:
			seat_box.add_child(name_edit)
		_name_edits.append(name_edit)

		seat_box.add_child(UiChrome.body_label("Starting life:"))
		var life_spin := SpinBox.new()
		life_spin.min_value = 1
		life_spin.max_value = 400
		life_spin.value = 20
		seat_box.add_child(life_spin)
		_life_spins.append(life_spin)

		# The LABEL is kept, not just added: it has to disappear with the
		# picker it names. A human seat hid the picker and left "AI
		# difficulty:" standing over the gap where it had been (visible in
		# the 2026-09-03 playtest shots of Seat 1).
		var difficulty_label := UiChrome.body_label("AI difficulty:")
		seat_box.add_child(difficulty_label)
		_difficulty_labels.append(difficulty_label)
		var difficulty := OptionButton.new()
		for name in DIFFICULTIES:
			difficulty.add_item(name)
		difficulty.tooltip_text = DIFFICULTY_TOOLTIP
		difficulty.add_theme_color_override("font_disabled_color", UiChrome.INK)
		difficulty.select(3)   # Wizard
		# THE SEAT NAME FOLLOWS THE DIFFICULTY. Nothing was connected here,
		# so the name froze at whatever skill was current when the mode was
		# applied — and `_start_battle` copies that text straight into
		# `DuelConfig.player_names`, while the field is `editable = false`
		# for an AI seat. Choosing Apprentice therefore gave an Apprentice
		# pilot labelled "AI Wizard" for the whole duel, uncorrectably.
		difficulty.item_selected.connect(_on_difficulty_changed)
		seat_box.add_child(difficulty)
		_difficulty_options.append(difficulty)
		var challenge := VBoxContainer.new()
		challenge.add_theme_constant_override("separation", 3)
		challenge.add_child(HSeparator.new())
		challenge.add_child(UiChrome.body_label("Challenge modifier", 13))
		var unfair := CheckBox.new()
		unfair.text = "Unfair challenge"
		unfair.tooltip_text = UnfairPlayer.DESCRIPTION
		unfair.add_theme_font_size_override("font_size", 13)
		UiChrome.shadowed_button(unfair)
		unfair.toggled.connect(_on_unfair_toggled.bind(pid))
		challenge.add_child(unfair)
		_unfair_checks.append(unfair)
		var note := UiChrome.body_label("", 13)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.tooltip_text = UnfairPlayer.DESCRIPTION
		note.add_theme_color_override("font_color", UiChrome.ACCENT)
		challenge.add_child(note)
		_challenge_notes.append(note)
		seat_box.add_child(challenge)
		_challenge_groups.append(challenge)

		seats.add_child(UiChrome.panel_around(seat_row, 10.0))
	content.add_child(seats)
	if _profile_buttons.size() == 2:
		_profile_buttons[0].partner = _profile_buttons[1]
		_profile_buttons[1].partner = _profile_buttons[0]
	_seats_row = seats
	content.add_child(_build_territory_row(0))
	content.add_child(_build_territory_row(1))
	for colors in _territory_colors:
		_hold_list_width(colors)

	# `Opponent:` (`Program/Text.res:2854`) — the original's own label over
	# the five FORMAT radio buttons, which are the first thing its screen
	# asks. It reads oddly out of the multiplayer context it was written
	# for (there it meant "what your opponent may bring"), so the row is
	# labelled with what it actually sets and the 1997 word is kept in
	# this comment rather than put on a control it would confuse.
	var format_row := HBoxContainer.new()
	format_row.add_theme_constant_override("separation", 8)
	format_row.add_child(UiChrome.body_label("Deck format:"))
	_format_option = OptionButton.new()
	for i in DeckFormat.ORDER.size():
		var format: String = DeckFormat.ORDER[i]
		_format_option.add_item(format)
		# The Options screen's own habit: the one-line answer rides as a
		# tooltip so it is available without leaving the screen, and the
		# `?` beside it opens the full explanation.
		_format_option.set_item_tooltip(i, DeckFormat.SUMMARY[format])
	# Unrestricted first, as the original lists it, and it is also the only
	# choice that can never refuse a deck — so the default refuses nothing.
	_format_option.select(0)
	_format_option.item_selected.connect(func(_i: int) -> void: _on_format_changed())
	format_row.add_child(_format_option)
	var explain := UiChrome.menu_button("?", Vector2(34, 30))
	explain.pressed.connect(_explain_formats)
	format_row.add_child(explain)
	_format_explain = explain
	content.add_child(format_row)
	_format_note = UiChrome.body_label("", 13)
	_format_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_format_note.custom_minimum_size.x = 660
	content.add_child(_format_note)

	# `Match parameters` (`Program/Text.res:2860`) — the original's own
	# heading for this group, and the group is its own three: `&Ante`,
	# `&Best of:` and `Side&board between duels`. (Its fourth entry,
	# `Duel &Options...`, is our Options screen and lives on the main menu.)
	content.add_child(UiChrome.body_label("Match parameters", 16))

	# --- the match parameters: `&Ante` (Program/Text.res:2861,
	# @SHELLPAGE_SINGLEDUEL) — the original's own checkbox, and the manual's
	# (p.138): *"ANTE is a checkbox that determines whether you play each
	# duel for an ante card."* ON by default, because Shandalar itself
	# always plays for keeps (p.165) and §6.19 wants the stake visible from
	# the opening window onward.
	_ante_check = CheckBox.new()
	_ante_check.text = "Ante"
	_ante_check.tooltip_text = \
		"Each player stakes one card from their deck; the winner keeps both."
	_ante_check.button_pressed = true
	UiChrome.shadowed_button(_ante_check)
	content.add_child(_ante_check)

	# `&Free play` (`Text.res:2869`) or `&Best of:` (`:2862`) — one radio
	# group in the original (`MULTIDUELPAGE` in `Program/Magic.exe`:
	# `Free Play` carries WS_GROUP and `Best of:` continues it), so one
	# ButtonGroup here. Free play is the default, which is what keeps
	# "Go!" the single duel it has always been.
	var match_row := HBoxContainer.new()
	match_row.add_theme_constant_override("separation", 10)
	var group := ButtonGroup.new()
	_free_play = CheckBox.new()
	_free_play.text = "Free play"
	_free_play.tooltip_text = "One duel. No match record is kept."
	_free_play.button_group = group
	_free_play.button_pressed = true
	UiChrome.shadowed_button(_free_play)
	match_row.add_child(_free_play)
	_best_of_check = CheckBox.new()
	_best_of_check.text = "Best of:"
	_best_of_check.tooltip_text = \
		"Play duels until one side has won more than half of them."
	_best_of_check.button_group = group
	UiChrome.shadowed_button(_best_of_check)
	match_row.add_child(_best_of_check)
	_best_of_option = OptionButton.new()
	for length in MatchState.LENGTHS:
		_best_of_option.add_item(str(length))
	# THREE, not the first entry. [constant MatchState.LENGTHS] gained a
	# 1 when `Best of &One` landed (docs/duel-todo.md §6.21), and a list
	# that opens on it would make `&Best of:` mean "one duel with a
	# record" by default — where the length this screen has always meant,
	# and the one the original's record sentence narrates first, is three.
	_best_of_option.select(maxi(MatchState.LENGTHS.find(3), 0))
	match_row.add_child(_best_of_option)
	content.add_child(match_row)

	# `Side&board between duels` (`Text.res:2863`). Meaningless in free
	# play — there is no "between duels" — so it follows the radio.
	_sideboard_check = CheckBox.new()
	_sideboard_check.text = "Sideboard between duels"
	_sideboard_check.tooltip_text = \
		"Between the duels of a match, swap cards with your sideboard. " \
		+ "AI seats sideboard too, on what they saw you play — as many " \
		+ "cards as their difficulty allows (the Apprentice never does). " \
		+ "Off: nobody swaps. The Deck Lab's --sideboard on|off is the " \
		+ "same switch."
	UiChrome.shadowed_button(_sideboard_check)
	content.add_child(_sideboard_check)
	for button in [_free_play, _best_of_check]:
		button.toggled.connect(func(_on: bool) -> void: _apply_match_mode())
	_apply_match_mode()
	# `Resume match`, with the match parameters, when a match is saved (P4).
	var resume_row := _build_resume_row()
	if resume_row != null:
		content.add_child(resume_row)

	# --- [QoL] THE SEED ---------------------------------------------------
	# NOT a 1997 control: the original had nothing like it, and this is
	# marked as ours rather than dressed up as theirs. It exists because
	# every duel already runs on a seed and already LOGS it
	# (`DuelScreen._new_game`), so the one thing missing between a bug
	# report and a reproduction was a box to type the number back into.
	# Blank means "roll a fresh one", which is what it has always done.
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	seed_row.add_child(UiChrome.body_label("Seed:"))
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "random"
	_seed_edit.custom_minimum_size.x = 180
	_seed_edit.tooltip_text = "Leave blank for a fresh duel. Type the " \
		+ "seed from a duel's log to replay it exactly — the same " \
		+ "shuffles, the same coin toss, and the same <random deck>."
	seed_row.add_child(_seed_edit)
	content.add_child(seed_row)

	# --- demo pace ---
	_pace_row = HBoxContainer.new()
	_pace_row.add_child(UiChrome.body_label("Demo pace (seconds/action):"))
	_pace_slider = HSlider.new()
	_pace_slider.min_value = 0.2
	_pace_slider.max_value = 2.0
	_pace_slider.step = 0.1
	_pace_slider.value = 0.8
	_pace_slider.custom_minimum_size.x = 220
	_pace_row.add_child(_pace_slider)
	content.add_child(_pace_row)

	content.add_child(_build_test_hands_row())

	# (`Back` and `Go!` are built by _build_action_row and live OUTSIDE
	#  the scroller — see the panel above.)


## [QoL] `Your territory background` ON THE PRE-DUEL SCREEN.
##
## NOT a 1997 control in this place. The setting itself is entirely the
## original's — `@DIALOG_DUELOPTIONS`'s own two lists, its own labels, its
## own two registry values — but the original put it in the Duel Options
## panel and NOWHERE ELSE; its start-duel screen has no such box. Offering
## it here is ours, and it is marked rather than dressed up, because the
## table you will be looking at for the next twenty minutes is chosen in
## the same breath as the deck and the face, and having to start the duel
## to reach it is a modern annoyance the 90s did not know it had.
##
## A seat's deck picker moved (by hand or by its dice): its face, the
## warm-up, the territory preview (`Deck color` follows seat 1's deck) and
## the format note follow it.
func _on_deck_chosen(pid: int) -> void:
	_update_face(pid)
	_warm_duel()
	_update_territory_preview()
	_refresh_format_note()


## THE SEAT'S DICE (the owner, 2026-11-07): one seat's choices drawn at
## random, the other seat's left alone — a deck from the picker's own rows
## that the chosen format allows (never a `<random …>` row, never one the
## card packs refuse), a name as the Embark screen's dice make one
## ([method AdventureSetup.random_name]), and its own face from the
## library. Seat 1's dice also roll YOUR territory background: its colour
## `Deck color`, so it matches the deck drawn, in one of that colour's
## three arts; against the computer the opponent's half always follows its
## own deck (`Duel.hlp`, the reason it has no picker there), and at a
## hotseat table seat 2's dice roll seat 2's own row the same way (the
## owner, 2026-11-18). Silent, as the Embark screen's Randomize
## is (the owner's ruling of 2026-11-05). [param rng] is for tests.
func randomize_seat(pid: int, rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var option := _deck_options[pid]
	var legal := {}
	for path in _format_playable():
		legal[path] = true
	var rows: Array[int] = []
	for i in option.item_count:
		if option.is_item_separator(i) or option.is_item_disabled(i):
			continue
		if legal.has(str(option.get_item_metadata(i))):
			rows.append(i)
	if not rows.is_empty():
		option.select(rows[rng.randi_range(0, rows.size() - 1)])
	_name_edits[pid].text = AdventureSetup.random_name(rng)
	var faces := PortraitLibrary.all()
	if not faces.is_empty():
		Settings.set_value(PORTRAIT_KEY % pid, String(faces[rng.randi_range(0, faces.size() - 1)]["id"]))
		_update_portrait(pid)
	if pid < _territory_colors.size() and (pid == 0 or _mode == BattleMode.HOTSEAT):
		DuelOptions.set_seat_territory_color(pid, DuelOptions.DECK_COLOR)
		_territory_colors[pid].select(maxi(0, DuelOptions.TERRITORY_COLORS.find(DuelOptions.DECK_COLOR)))
		var style := rng.randi_range(0, DuelOptions.TERRITORY_TYPES.size() - 1)
		DuelOptions.set_seat_territory_type(pid, String(DuelOptions.TERRITORY_TYPES[style]["label"]))
		_territory_types[pid].select(style)
	_on_deck_chosen(pid)


## ONE SETTING, NOT TWO. Both lists write [DuelOptions]'s own accessors,
## which write the same two [Settings] keys the Duel Options panel writes
## (`PlayerTerritoryColor` and `PlayerTerritoryType`), so this control and
## that one are two views of one value and cannot disagree. Change it
## here, open the panel mid-duel, and the panel opens on what was chosen.
##
## A SECOND ROW FOR SEAT 2, AT A HOTSEAT TABLE ONLY (the owner,
## 2026-11-18: "Magic battle hotseat should have your territory setting for
## seat 1 and seat 2!"). Against the computer `Your territory background`
## is possessive and singular, and `Duel.hlp`, **Dueling Options**, is
## explicit about the other half: *"You cannot do anything to change the
## background in your opponent's territory; it matches the predominant
## color in her deck."* At a hotseat table both halves are a player's, so
## each chooses its own: seat 1's row is the one above, captioned `Seat 1
## …` there, and seat 2's writes keys of its own ([method
## DuelOptions.seat_territory_color]). [method _apply_mode] shows it.
func _build_territory_row(seat := 0) -> Control:
	var row := HBoxContainer.new()
	row.name = "TerritoryRow%d" % (seat + 1)
	row.add_theme_constant_override("separation", 8)
	# The caption, and beneath it what the background is (the owner,
	# 2026-12-09: *"lets write beneath - "(play-mat)""*).
	var caption_box := VBoxContainer.new()
	caption_box.name = "TerritoryCaption%d" % (seat + 1)
	caption_box.add_theme_constant_override("separation", 0)
	caption_box.alignment = BoxContainer.ALIGNMENT_CENTER
	var caption := UiChrome.body_label(_territory_caption(seat))
	caption_box.add_child(caption)
	var mat := UiChrome.body_label(PLAY_MAT)
	mat.name = "PlayMat%d" % (seat + 1)
	mat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_box.add_child(mat)
	row.add_child(caption_box)
	var colors := OptionButton.new()
	colors.name = "TerritoryColor%d" % (seat + 1)
	for name in DuelOptions.TERRITORY_COLORS:
		colors.add_item(name)
	colors.select(maxi(0,
		DuelOptions.TERRITORY_COLORS.find(DuelOptions.seat_territory_color(seat))))
	colors.tooltip_text = ("The predominant color of YOUR half of the table. "
		+ "Against the computer, its half always follows its own deck.") if seat == 0 \
		else "The predominant color of seat 2's half of the table."
	colors.item_selected.connect(func(index: int) -> void:
		DuelOptions.set_seat_territory_color(seat, DuelOptions.TERRITORY_COLORS[index])
		_update_territory_preview())
	row.add_child(colors)
	var styles := OptionButton.new()
	styles.name = "TerritoryType%d" % (seat + 1)
	for entry in DuelOptions.TERRITORY_TYPES:
		styles.add_item(String(entry["label"]))
	styles.select(maxi(0, _type_index(seat)))
	styles.tooltip_text = "Which of the three background arts that color wears."
	styles.item_selected.connect(func(index: int) -> void:
		DuelOptions.set_seat_territory_type(seat,
			String(DuelOptions.TERRITORY_TYPES[index]["label"]))
		_update_territory_preview())
	row.add_child(styles)
	# THE PREVIEW, at the board half's own proportions (914x400 at
	# 1280x800, i.e. 2.285) so a `Line drawing` is cropped here exactly as
	# it will be cropped there — a preview that lied about the framing
	# would be worse than none.
	var preview := Control.new()
	preview.custom_minimum_size = TERRITORY_PREVIEW
	preview.clip_contents = true
	row.add_child(UiChrome.panel_around(preview, 3.0))
	_territory_rows.append(row)
	_territory_captions.append(caption)
	_territory_colors.append(colors)
	_territory_types.append(styles)
	_territory_previews.append(preview)
	if seat == 0:
		_territory_color = colors
		_territory_type = styles
		_territory_preview = preview
	_update_territory_preview()
	return row


## What a seat's territory row is called: `Your territory background`
## against the computer, `Seat N territory background` at a hotseat table.
func _territory_caption(seat: int) -> String:
	if _mode == BattleMode.HOTSEAT:
		return "Seat %d territory background:" % (seat + 1)
	return DuelOptions.TERRITORY_LABEL + ":"


## Which style seat [param seat]'s row has selected, by index into
## [constant DuelOptions.TERRITORY_TYPES].
func _type_index(seat := 0) -> int:
	var chosen := DuelOptions.seat_territory_type(seat)
	for i in DuelOptions.TERRITORY_TYPES.size():
		if DuelOptions.TERRITORY_TYPES[i]["label"] == chosen:
			return i
	return 1


## Repaint each row's preview from its two pickers. `Deck color` resolves
## against that seat's own deck: seat 1's row is the half a human sits
## behind in every mode but the demo (`DuelScreen._human_seat` picks the
## first human seat, and seat 2 is the AI's), and seat 2's row is shown
## only at a hotseat table, where seat 2 is a player too.
func _update_territory_preview() -> void:
	for seat in _territory_previews.size():
		var preview: Control = _territory_previews[seat]
		for child in preview.get_children():
			preview.remove_child(child)
			child.queue_free()
		var meta: Variant = _deck_options[seat].get_selected_metadata()
		var deck_color := "white"
		# A pooled row (`group:…`) is not a deck file yet — read as one it
		# was a file that does not load, so always "white" (bug pass
		# 2026-10-03). Like `<random deck>`, it keeps the default.
		if meta != null and str(meta) != "" and not str(meta).begins_with(GROUP_RANDOM):
			deck_color = _color_of(str(meta))
		var ground := DuelOptions.ground_for(seat, 0, deck_color, {}, seat == 1)
		preview.add_child(TerritoryGround.node(String(ground["color"]),
			String(ground["type"])))
		_name_the_deck_color(seat, deck_color)


## SAY WHAT `Deck color` RESOLVES TO. It is the shipped default and it
## already does the thing — your half of the table takes your deck's
## dominant color, the same rule that picks the duelist portrait above it
## — but the entry read `Deck color` whatever deck was chosen, so a player
## could not see that it was already answered (asked 2026-09-03: "can the
## territory background be pre-filled by a dominant colour?"). It now
## reads `Deck color (red)` and follows the picker.
##
## ONLY THE TEXT CHANGES. The value behind the row is still `Deck color`
## ([constant DuelOptions.DECK_COLOR]) — the handler maps by INDEX — so
## what lands in the settings file is unchanged and a saved preference
## still means "follow my deck", not "red, that once".
func _name_the_deck_color(seat: int, deck_color: String) -> void:
	if seat >= _territory_colors.size():
		return
	var colors: OptionButton = _territory_colors[seat]
	var row := DuelOptions.TERRITORY_COLORS.find(DuelOptions.DECK_COLOR)
	if row < 0 or row >= colors.item_count:
		return
	colors.set_item_text(row, _deck_color_words(deck_color))


## `Deck color (red)`: the row [method _name_the_deck_color] writes.
static func _deck_color_words(deck_color: String) -> String:
	return "%s (%s)" % [DuelOptions.DECK_COLOR, deck_color]


## THE COLOR LIST HOLDS ONE WIDTH (campaign 2026-12-21, fdice: the owner,
## "When random button is pressed in magic battle the whole menu resizes").
## Its `Deck color (…)` row names the deck's color ([method
## _name_the_deck_color]), and a list sized by its longest row grew and
## shrank with it — `Deck color (red)` 162 px, `Deck color (green)` 180 —
## moving the art list and the preview beside it on every roll of the dice.
## It is as wide as the widest words it can ever show, measured in its own
## font (the skin's, or none), so no deck moves it. Asked once the list is
## on the screen; the upright layout gives it a width of its own
## ([method _seat_upright]) and hands this one back sideways.
func _hold_list_width(option: OptionButton) -> void:
	if not is_instance_valid(option) or not option.is_inside_tree():
		return
	var words: Array[String] = []
	for i in option.item_count:
		words.append(option.get_item_text(i))
	for color in DuelOptions.TERRITORY_COLORS:
		if color != DuelOptions.DECK_COLOR:
			words.append(_deck_color_words(color.to_lower()))
	var shown := option.text
	var clipped := option.clip_text
	option.fit_to_longest_item = false
	option.clip_text = false
	var widest := 0.0
	for text in words:
		option.text = text
		widest = maxf(widest, option.get_minimum_size().x)
	option.text = shown
	option.clip_text = clipped
	option.custom_minimum_size.x = ceilf(widest)


## THE DUELIST'S FACE for one seat: the 1997 portrait
## (`Life_<colour>pict.pic`, imported as `duelist_face_<colour>`) at its
## own 120x88 — the size the original drew it, and the size the duel's
## life register flips over to. Never scaled: this is the same picture in
## both places or it is not the same picture.
##
## The face follows the DECK, because the deck is what decides which
## duelist you are — [method DuelConfig.dominant_color] is the same rule
## that colours the seat's half of the table, its life register and its
## graveyard plate, so the portrait here is a promise the duel keeps.
func _build_face(pid: int) -> Control:
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", 4)
	var face := TextureRect.new()
	face.custom_minimum_size = FACE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	# THE FACE COLUMN HAS ONE WIDTH (campaign 2026-12-21, fdice: the owner,
	# "When random button is pressed in magic battle the whole menu resizes").
	# The seat rows set the panel's width ([method _fit_panel]), so nothing in
	# this column may take its width from what it shows: the box is the face's
	# own 120x88 whatever picture is in it, and the caption under it is cut
	# with an ellipsis rather than widened — `<random from 1997 originals>`
	# made the column 172 wide, `Blue duelist` 128, and each seat's first dice
	# took 44 px off the panel.
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.add_child(UiChrome.panel_around(face, 4.0))
	_face_rects.resize(2)
	_face_rects[pid] = face
	var caption := UiChrome.body_label("", 13)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.custom_minimum_size.x = FACE_SIZE.x
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.mouse_filter = Control.MOUSE_FILTER_PASS   # its tooltip, the whole caption
	frame.add_child(caption)
	_face_captions.resize(2)
	_face_captions[pid] = caption
	frame.add_child(_build_portrait_chooser(pid))
	return frame


## THE SEAT'S OWN FACE, under the duelist's. The duelist above is DERIVED
## — the original picks it from the deck's dominant colour and so do we —
## and this one is CHOSEN. Nothing reads it in a duel yet; it is the
## avatar the adventure will want (M5), and it exists now so the choice
## can be made and remembered.
##
## Two arrows and a name, in the width the duelist frame already occupies
## — the seat boxes set this screen's width (see [method _fit_panel]) and
## a chooser that widened them would push the whole panel around again.
## The two buttons that leave this screen, pinned under the scroller.
func _build_action_row() -> Control:
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var back := UiChrome.menu_button("Back", Vector2(180, 42))
	back.pressed.connect(_go_back)
	buttons.add_child(back)
	var go := UiChrome.menu_button("Go!", Vector2(180, 42))
	go.pressed.connect(_start_battle)
	buttons.add_child(go)
	_action_row = buttons
	return buttons


func _build_portrait_chooser(pid: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var art := TextureRect.new()
	art.custom_minimum_size = PORTRAIT_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# IGNORE_SIZE or the TextureRect takes its minimum from whatever
	# picture it is holding, and the seat column — and with it the whole
	# panel — changes width depending on what art the player installed.
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.tooltip_text = "Your own portrait. Drop image files into %s" \
		% PortraitLibrary.ensure_folder()
	box.add_child(UiChrome.panel_around(art, 4.0))
	_portrait_rects.resize(2)
	_portrait_rects[pid] = art

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var back := UiChrome.menu_button("◀", Vector2(22, 22), 13)
	back.pressed.connect(_cycle_portrait.bind(pid, -1))
	row.add_child(back)
	var caption := UiChrome.body_label("", 12)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.clip_text = true
	row.add_child(caption)
	var forward := UiChrome.menu_button("▶", Vector2(22, 22), 13)
	forward.pressed.connect(_cycle_portrait.bind(pid, 1))
	row.add_child(forward)
	box.add_child(row)
	_portrait_captions.resize(2)
	_portrait_captions[pid] = caption
	_portrait_arrows.resize(2)
	_portrait_arrows[pid] = [back, forward]
	_update_portrait(pid)
	return box


## Step to the next portrait, wrapping. The CHOICE IS STORED BY ID, never
## by index, so a portrait dropped into the folder later cannot silently
## change which face a seat wears.
func _cycle_portrait(pid: int, step: int) -> void:
	var faces := PortraitLibrary.all()
	if faces.is_empty():
		return
	# FROM THE FACE ON SHOW ([method _chosen_portrait]), not from face 0:
	# a seat that had chosen nothing showed its own default and its first
	# press stepped from the first face — seat 2 "moved" onto the face it
	# was already wearing (bug pass 2026-10-03).
	var index := 0
	var current := String(_chosen_portrait(pid)["id"])
	for i in faces.size():
		if faces[i]["id"] == current:
			index = i
			break
	index = wrapi(index + step, 0, faces.size())
	Settings.set_value(PORTRAIT_KEY % pid, String(faces[index]["id"]))
	_update_portrait(pid)


## Show whatever the seat is set to — and, when there is nothing to show,
## say where portraits go instead of leaving an empty frame to puzzle over.
func _update_portrait(pid: int) -> void:
	if _portrait_rects.size() != 2 or _portrait_rects[pid] == null:
		return
	var faces := PortraitLibrary.all()
	var live := not faces.is_empty()
	for arrow in _portrait_arrows[pid]:
		(arrow as Button).disabled = not live
	if not live:
		_portrait_rects[pid].texture = null
		_portrait_captions[pid].text = NO_PORTRAITS
		return
	var chosen := _chosen_portrait(pid)
	_portrait_rects[pid].texture = PortraitLibrary.texture(String(chosen["id"]))
	_portrait_captions[pid].text = String(chosen["name"])
	_portrait_captions[pid].tooltip_text = String(chosen["name"])


## THE FACE A SEAT WEARS — the one resolver the chooser shows, the arrows
## step from and `Go!` hands the duel ([method _build_config]). The stored
## id when it names a portrait there is; otherwise the seat's own default,
## the library's face for that seat. Until the bug pass of 2026-10-03 the
## chooser showed that default while the duel was handed "" and wore the
## deck-colour duelist instead. `{}` when there is no portrait art at all.
## The rule itself is [method PortraitLibrary.chosen_for] since the
## campaign of 2026-10-12, so the Gauntlet hands its duels the same face.
func _chosen_portrait(pid: int) -> Dictionary:
	return PortraitLibrary.chosen_for(pid)


## Repoint one seat's portrait at whatever its picker now names. On
## `<random deck>` the frame goes EMPTY and says so: the seed has not been
## rolled yet, so there is no honest face to show — inventing one would
## promise a duelist the duel need not produce.
func _update_face(pid: int) -> void:
	if _face_rects.size() != 2 or _face_rects[pid] == null:
		return
	var meta: Variant = _deck_options[pid].get_selected_metadata()
	var path := str(meta) if meta != null else ""
	if path == "":
		_face_rects[pid].texture = null
		_face_captions[pid].text = RANDOM_DECK
	# `<random from …>` is the same promise not yet kept: the seed draws
	# its deck at `Go!`. Its metadata is `group:…`, which this read as a
	# deck path — no file, no cards, a "White duelist" on every pooled
	# seat (bug pass 2026-10-03). Empty, and named by its own row.
	elif path.begins_with(GROUP_RANDOM):
		_face_rects[pid].texture = null
		_face_captions[pid].text = _deck_options[pid].get_item_text(
			_deck_options[pid].selected)
	else:
		var color := _color_of(path)
		_face_rects[pid].texture = DuelistFace.portrait(color)
		_face_captions[pid].text = "%s duelist" % color.capitalize()
	# A caption cut to the face's width reads whole on its tooltip.
	_face_captions[pid].tooltip_text = _face_captions[pid].text


## A deck's dominant colour, cached — the picker can be clicked freely
## without re-reading and re-validating a file each time.
func _color_of(path: String) -> String:
	if not _deck_colors.has(path):
		_deck_colors[path] = DuelConfig.dominant_color(
			DeckList.load_file(path, true).cards)
	return _deck_colors[path]


## Fill one seat's deck picker: `<random deck>` first, then every deck
## found. Each row carries its deck PATH as item metadata (empty string
## for the random row), so choosing a deck never depends on a list index —
## which is what lets rows be added above and between the decks.
## Give the settings panel the size it needs, or the size the window has,
## whichever is smaller — on BOTH axes, and centred on both. See the panel
## in [method _ready].
##
## WIDTH IS NOT A CONSTANT, and assuming it was is what put the panel off
## centre. [constant PANEL_WIDTH] was set as the panel's width, but a
## Control can never be narrower than its own content: the two seat boxes,
## their duelist faces and the margins between them ask for about a
## thousand pixels, so Godot grew the panel past 760 — and it grew it to
## the RIGHT, because that is what a control does when it has room on one
## side only. The screen looked shoved against the right edge with the
## backdrop showing on the left (the 2026-09-03 playtest saw it straight
## away). PANEL_WIDTH is a FLOOR now, the content sets the real width, and
## the window caps it.
func _fit_panel() -> void:
	if _panel == null or _panel_content == null:
		return
	# The panel's own content margin (16) on each side, plus whatever the
	# settings ask for.
	var wanted := _panel_content.get_combined_minimum_size() + Vector2(32.0, 32.0)
	# The action row is inside the panel but outside the scroller, so its
	# height is the panel's too — forgetting it is what cut `Go!` in half.
	if _action_row != null:
		wanted.y += _action_row.get_combined_minimum_size().y + 10.0
	var room := size - Vector2(2.0 * PANEL_MARGIN, 2.0 * PANEL_MARGIN)
	# THE SCROLLBAR TAKES ITS WIDTH FROM THE PAGE (2026-10-21). Settings
	# taller than the room grow a vertical bar, and the bar's 8 px came
	# out of the scroller's width: the page was 8 px wider than what
	# showed, at the shipped 1280x800 too, so focusing a row that spans it
	# slid the whole page sideways — its left edge cut, and no sideways
	# bar to slide it back. Room for the bar when there will be one.
	if wanted.y > room.y:
		var scroll := _panel_content.get_parent() as ScrollContainer
		if scroll != null:
			wanted.x += scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var width: float = clampf(wanted.x, minf(PANEL_WIDTH, room.x), room.x)
	var height: float = minf(wanted.y, room.y)
	_panel.offset_left = -width * 0.5
	_panel.offset_right = width * 0.5
	_panel.offset_top = -height * 0.5
	_panel.offset_bottom = height * 0.5


func _fill_deck_options(option: OptionButton) -> void:
	option.add_item(RANDOM_DECK)
	option.set_item_metadata(option.item_count - 1, "")
	option.set_item_tooltip(option.item_count - 1,
		"Let the duel's seed choose this seat's deck.")
	# GROUPED BY PROVENANCE ([DeckGroups]): a labelled separator per
	# heading, and headings with no decks are simply absent. `<random
	# deck>` stays ABOVE every heading, because it is not a deck and
	# belongs to no group — it is the choice not to choose.
	var by_group := _grouped_paths
	for group in by_group:
		option.add_separator(group)
		# ONE POOLED RANDOM PER HEADING — but only where it is a real
		# choice. A group holding a single PLAYABLE deck would offer a
		# draw with one ball in the bag; a group holding none could not
		# draw at all, and `_deck_path_for` would fall back to the whole
		# pool, quietly handing the player the opposite of what the row
		# promised. Two is the smallest number that makes the row honest.
		# Playable UNDER THE CHOSEN FORMAT (campaign 2026-10-12): a row
		# drawing from decks the format then refuses is the same broken
		# promise as a row with no deck in it.
		var drawable: Array = _grouped_format_playable().get(group, [])
		if drawable.size() >= 2:
			option.add_item("<random from %s>" % group)
			option.set_item_metadata(option.item_count - 1,
				GROUP_RANDOM + String(group))
			option.set_item_tooltip(option.item_count - 1,
				_pool_tooltip(String(group), drawable.size()))
		for path in by_group[group]:
			var label := _deck_label(path)
			# A DECK THAT CANNOT BE PLAYED SAYS SO ON ITS OWN ROW, in its
			# own group rather than exiled to a heading of its own: it is
			# still the player's deck and still belongs where they filed
			# it. The refusal itself, with the names, is one selection
			# away on the note under the picker.
			var proxies: Array = _proxy_paths.get(path, [])
			var packs: Array = _pack_paths.get(path, [])
			if not packs.is_empty():
				label += "  (needs %s)" % _pack_label(String(packs[0]))
			elif not proxies.is_empty():
				label += "  (%d proxy)" % proxies.size()
			# [QoL] COLOUR PIPS BEFORE THE TITLE, as the Deck Builder's Load
			# window wears them (2026-09-17 playtest — "similarly as in Deck
			# builder"): three hundred titles do not say what they cast, and
			# a player looking for the red-green deck reads five pips faster
			# than any word. The random rows above wear none — they are not
			# decks. Godot sets every row's text past the widest icon, so
			# the titles line up whether a row has pips or not.
			var pips := ManaIcons.color_strip(int(_deck_masks.get(path, 0)), DECK_PIP)
			if pips == null:
				option.add_item(label)
			else:
				option.add_icon_item(pips, label)
			option.set_item_metadata(option.item_count - 1, path)
			if not packs.is_empty():
				option.set_item_tooltip(option.item_count - 1,
					_pack_refusal(path))
			elif not proxies.is_empty():
				option.set_item_tooltip(option.item_count - 1,
					ProxyCard.refusal(proxies))


## WHAT A DECK IS CALLED — on its picker row, under the portrait on the
## start-of-duel splash, and on the deck line of the duel's sidebar: the
## file's own `name:` line, or its stem capitalised for an untitled file
## (which [method DeckList.load_file] loads under the bare stem). ONE rule
## for all three places, so the name the duel repeats is the name the row
## showed. [param title] is the loaded deck's own name when the caller
## holds the load; otherwise the scan's title for the path.
func _deck_label(path: String, title := "") -> String:
	var label := title.strip_edges()
	if label == "":
		label = str(_deck_titles.get(path, "")).strip_edges()
	if label == "" or label == path.get_file().get_basename():
		label = path.get_file().get_basename().capitalize()
	return label


## Why a deck under [member _pack_paths] cannot be played, in the Deck
## Builder's own words for the same line: the pack it declares, and where
## it is turned on. One sentence for the row's tooltip, the note under the
## picker and the refusal on `Go!`.
##
## A PACK THAT IS NOT HERE AT ALL IS NOT "DISABLED" (campaign 2026-10-12):
## a deck copied to a handheld without its pack's zip was sent to Options
## to enable a pack the Card Packs page greys out as not available. Such a
## pack gets the Deck Builder's sentence for the same case instead — the
## exact file, and where to put it.
func _pack_refusal(path: String) -> String:
	var packs := _card_packs()
	var labels := PackedStringArray()
	var off := PackedStringArray()
	var absent := PackedStringArray()
	for pack_id in _pack_paths.get(path, []):
		var id := String(pack_id)
		labels.append(_pack_label(id))
		if packs != null and not packs.has_pack(id):
			absent.append(String(packs.file_name_for(id)))
		else:
			off.append(_pack_label(id))
	if absent.is_empty():
		var noun := "pack" if labels.size() == 1 else "packs"
		return "This deck requires %s, which is disabled. Enable the %s under Options, Card packs, and come back." \
			% [", ".join(labels), noun]
	var text := "This deck requires %s." % ", ".join(labels)
	if not off.is_empty():
		text += " %s %s disabled: enable %s under Options, Card packs." % [
			", ".join(off), "is" if off.size() == 1 else "are",
			"it" if off.size() == 1 else "them"]
	if absent.size() == 1:
		text += " The exact %s file is not available; place a locally built copy" % absent[0]
	else:
		text += " The exact %s files are not available; place locally built copies" % ", ".join(absent)
	return text + " in the Card Packs folder and Rescan from Options."


## The row of the pooled `<random from …>` entry for [param group], or -1.
## Kept beside [method _row_of_deck] because both answer "which row does
## this screen open on", and both must skip what is not a deck.
static func _row_of_group(option: OptionButton, group: String) -> int:
	for i in option.item_count:
		if str(option.get_item_metadata(i)) == GROUP_RANDOM + group:
			return i
	return -1


## The row index of the [param nth] deck in a picker (0-based), skipping
## `<random deck>` and every group heading. Falls back to the last deck,
## and to `<random deck>` when there are no decks at all.
static func _row_of_deck(option: OptionButton, nth: int) -> int:
	var seen := -1
	var last := 0
	for i in option.item_count:
		var meta := str(option.get_item_metadata(i))
		if option.is_item_separator(i) or meta == "" \
				or meta.begins_with(GROUP_RANDOM):
			continue
		last = i
		seen += 1
		if seen == nth:
			return i
	return last


## The deck file a seat will play. `<random deck>` resolves HERE, off
## [param picker], so the choice is part of the seeded duel rather than a
## coin flip outside it.
func _deck_path_for(pid: int, picker: RandomNumberGenerator) -> String:
	var meta: Variant = _deck_options[pid].get_selected_metadata()
	var chosen := str(meta) if meta != null else ""
	# THE BAG IS THE CHOSEN FORMAT'S (campaign 2026-10-12): both random
	# rows drew from every playable deck, and `Go!` then refused the one
	# a seed drew under any format but Unrestricted — 42 seeds in 80, 20
	# in 20 for the 1997 originals under Highlander.
	var playable := _format_playable()
	if chosen.begins_with(GROUP_RANDOM):
		# POOLED RANDOM. Drawn from the same RNG as the unpooled one and
		# in the same place, so a seed still reproduces the whole duel —
		# only the bag it draws from is narrower.
		var pool: Array[String] = []
		pool.assign(_grouped_format_playable().get(
			chosen.substr(GROUP_RANDOM.length()), []))
		if not pool.is_empty():
			return random_deck_path(pool, picker)
		# A pool that has emptied since the list was built (a deck deleted
		# under us) draws from everything rather than handing the seat no
		# deck at all — the same fallback `<random deck>` already makes.
		return random_deck_path(playable, picker)
	if chosen != "":
		return chosen
	# `<random deck>` draws from the PLAYABLE decks only — see
	# [member _playable_paths].
	return random_deck_path(playable, picker)


## One deck path out of [param paths], drawn from [param rng]. Static and
## RNG-injected on purpose: the pick is then a pure function of the seed,
## which is the only way `<random deck>` and "replay this duel from its
## logged seed" can both be true (pinned by tests/ui/test_setup_screen.gd).
## Those of [param paths] filed under [param group]. Static and pure for
## the same reason [method random_deck_path] is: the pooled draw has to be
## a function of the seed and nothing else, so the two halves of it are
## both testable without a screen.
static func paths_in_group(paths: Array[String], group: String) -> Array[String]:
	var out: Array[String] = []
	for path in paths:
		if DeckGroups.of(path) == group:
			out.append(path)
	return out


static func random_deck_path(paths: Array[String], rng: RandomNumberGenerator) -> String:
	if paths.is_empty():
		return ""
	return paths[rng.randi() % paths.size()]


## The seed this duel will run on — one number that fixes the deck picks,
## the shuffles, the coin toss and every random choice in the duel.
## Whatever the player typed, or a fresh roll when they typed nothing (or
## typed something that is not a number, which is the same request).
##
## Never 0, and never negative: `DuelConfig.rng_seed` reads 0 as "roll
## one", and a negative seed would round-trip through the duel's own log
## line as a number the field then refuses. A typed 0 therefore becomes 1
## — the nearest seed that means what the player asked for.
func _resolve_seed() -> int:
	if _seed_edit != null:
		var typed := _seed_edit.text.strip_edges()
		if typed.is_valid_int():
			var value := absi(typed.to_int())
			return value if value != 0 else 1
	return randi() | 1


## The chosen format.
func deck_format() -> String:
	# The pickers are filled before the format row is built, and it opens
	# on Unrestricted.
	if _format_option == null:
		return DeckFormat.UNRESTRICTED
	return DeckFormat.ORDER[_format_option.selected]


# --- campaign 2026-10-12 f-deck: the random rows follow the chosen format ---

## The playable decks [param format] accepts ([method DeckFormat.legal],
## sideboard included) — the chosen format's when none is named. The bag
## `<random deck>` and every `<random from …>` row draw from, so a seed
## can never hand a seat a deck `Go!` is then going to refuse. Worked out
## once per format from the scan's own lists; no file is read here.
func _format_playable(format := "") -> Array[String]:
	if format == "":
		format = deck_format()
	if format == DeckFormat.UNRESTRICTED:
		return _playable_paths
	if not _legal_by_format.has(format):
		var out: Array[String] = []
		for path in _playable_paths:
			var lists: Array = _playable_lists.get(path, [[], []])
			if DeckFormat.legal(lists[0], format, lists[1]) == "":
				out.append(path)
		_legal_by_format[format] = {"paths": out,
			"grouped": DeckGroups.grouped(out, _scan_groups)}
	return _legal_by_format[format]["paths"]


## [method _format_playable] under its headings, for the pooled rows.
func _grouped_format_playable() -> Dictionary:
	if deck_format() == DeckFormat.UNRESTRICTED:
		return _grouped_playable
	_format_playable()
	return _legal_by_format[deck_format()]["grouped"]


## The pooled row's tooltip: how many decks it draws from, and under the
## format when that format narrows the bag.
func _pool_tooltip(group: String, count: int) -> String:
	if deck_format() == DeckFormat.UNRESTRICTED:
		return "Let the duel's seed choose one of the %d playable decks " % count \
			+ "under %s, and nothing else." % group
	return "Let the duel's seed choose one of the %d decks under %s " % [count, group] \
		+ "that %s allows, and nothing else." % deck_format()


## The popup this screen has up, if any ([method _explain]).
var _open_popup: Control = null


## Every explanation and refusal this screen raises, through one door so
## Escape knows what is up ([method _unhandled_input]).
func _explain(title: String, body: String, width := 470.0) -> Control:
	_open_popup = UiChrome.explain_popup(self, title, body, width)
	if _upright:
		fit_popup(_open_popup, size.x - 24.0)
	return _open_popup


## `Back`: the title screen, whose bed this screen shares.
func _go_back() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file("res://game/main.tscn")


## ESCAPE IS `BACK` HERE TOO (campaign 2026-10-12) — the Quest's back
## gesture and a handheld's Start arrive as Escape ([Lifecycle]), and on
## this screen they did nothing. A popup that is up is closed first, as
## its OK would close it; an open picker list has already taken the key.
func _unhandled_input(event: InputEvent) -> void:
	if _leaving or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_open_popup) and not _open_popup.is_queued_for_deletion():
		_open_popup.queue_free()
		_open_popup = null
		return
	_go_back()


## The longest seat name the Name field takes — the tournament panel's
## own cap, so a name reads whole in the duel's log and on its panels.
const SEAT_NAME_MAX := 32


## THE NAME A SEAT TAKES INTO THE DUEL (campaign 2026-10-12): the field's
## text, trimmed and capped, or the seat's own default when the field was
## emptied — a blank name reached the duel as " casts …" and "'s turn".
## A remembered name from an older build is capped the same way.
func _seat_name(pid: int) -> String:
	var typed := MtgGame.clean_seat_name(_name_edits[pid].text).strip_edges()   # no control characters (rengine-4)
	if typed == "":
		return _default_name(pid, _mode)
	return typed.left(SEAT_NAME_MAX).strip_edges()


## Why a random row has nothing to draw under the chosen format — the
## note under the picker says it before `Go!` does.
func _no_legal_deck() -> String:
	return "No deck in the list meets %s." % deck_format()


## A NEW FORMAT RE-DEALS THE POOLED ROWS: a `<random from …>` row is
## offered only where two decks under its heading meet the format, as it
## is offered only where two are playable at all. A seat on a row the new
## format takes away falls back to `<random deck>`, which then draws from
## every deck the format accepts. Nothing is rebuilt when the rows are the
## same ones; their tooltips are brought up to date.
func _on_format_changed() -> void:
	var wanted: Array[String] = []
	for group in _grouped_paths:
		if (_grouped_format_playable().get(group, []) as Array).size() >= 2:
			wanted.append(GROUP_RANDOM + String(group))
	for pid in _deck_options.size():
		var option: OptionButton = _deck_options[pid]
		var shown: Array[String] = []
		for i in option.item_count:
			var meta := str(option.get_item_metadata(i))
			if not option.is_item_separator(i) and meta.begins_with(GROUP_RANDOM):
				shown.append(meta)
		if shown == wanted:
			for i in option.item_count:
				var meta := str(option.get_item_metadata(i))
				if not option.is_item_separator(i) and meta.begins_with(GROUP_RANDOM):
					var group := meta.substr(GROUP_RANDOM.length())
					option.set_item_tooltip(i, _pool_tooltip(group,
						(_grouped_format_playable().get(group, []) as Array).size()))
			continue
		var selected_meta: Variant = option.get_selected_metadata()
		var keep := str(selected_meta) if selected_meta != null else ""
		option.clear()
		_fill_deck_options(option)
		var row := _row_of_metadata(option, keep)
		option.select(row if row >= 0 else 0)
		_update_face(pid)
	_update_territory_preview()
	_refresh_format_note()


## The note under the picker: the format's one line, plus — if a chosen
## deck does not meet it — the refusal, HERE rather than on "Go!", so a
## player finds out while they can still change the deck.
##
## PROXIES ARE CHECKED FIRST AND INSTEAD (proxy pass, 2026-09-01). A deck
## holding a [ProxyCard] cannot be played at all, so saying anything about
## which FORMAT it fits would be answering a question that no longer
## arises; the note names the cards to replace and stops there.
##
## The load is LENIENT here, which it has to be: a strict load of a proxy
## deck reports errors and hands back only the names it recognised, so the
## format check would be vetting a deck with holes in it and the proxies
## themselves would be invisible.
func _refresh_format_note() -> void:
	if _format_note == null:
		return
	var format := deck_format()
	var text: String = DeckFormat.SUMMARY[format]
	for pid in 2:
		var meta: Variant = _deck_options[pid].get_selected_metadata()
		var path := str(meta) if meta != null else ""
		if path == "" or path.begins_with(GROUP_RANDOM):
			# `<random deck>` / `<random from …>`: no deck to check until
			# "Go!" — but a bag the format has emptied is said now.
			if _format_playable().is_empty():
				text += "\n Seat %d — %s" % [pid + 1, _no_legal_deck()]
			continue
		if _pack_paths.has(path):
			text += "\n Seat %d — %s" % [pid + 1, _pack_refusal(path)]
			continue
		var listed := DeckList.load_file(path, false)
		var size_warning := DeckModel.size_advice(listed.cards.size())
		if not size_warning.is_empty(): text += "\n Seat %d — %s" % [pid + 1, size_warning]
		var proxied := ProxyCard.refusal_for(listed.cards, listed.sideboard)
		if proxied != "":
			text += "\n Seat %d — %s" % [pid + 1, proxied]
			continue
		# The SIDEBOARD is checked with the maindeck: those cards come
		# into the deck between the duels of a match, so a format that
		# ignored them would be vetting a deck nobody plays
		# (docs/ROADMAP.md, third audit pass).
		var refusal := DeckFormat.legal(listed.cards, format, listed.sideboard)
		if refusal != "":
			text += "\n Seat %d — %s" % [pid + 1, refusal]
	_format_note.text = text


## The full explanation, on the era's stone panel — the same `?` the
## Options screen puts beside each rules fork.
func _explain_formats() -> void:
	var lines := PackedStringArray()
	for format in DeckFormat.ORDER:
		lines.append("%s\n%s" % [format, DeckFormat.SUMMARY[format]])
	lines.append("Copy limits count the main deck and sideboard together. "
		+ "Basic lands are exempt. See Help for the restricted and banned card lists.")
	_explain("Deck format", "\n\n".join(lines), 560.0)


## Grey what free play cannot use: the length, and the sideboard step
## that only exists between two duels. Greyed rather than hidden, on the
## same precedent every 1997 menu in this project follows.
func _apply_match_mode() -> void:
	var matched: bool = _best_of_check.button_pressed
	_best_of_option.disabled = not matched
	_sideboard_check.disabled = not matched


## The chosen `&Best of:` length, or [constant MatchState.FREE_PLAY].
func best_of() -> int:
	if not _best_of_check.button_pressed:
		return MatchState.FREE_PLAY
	return MatchState.LENGTHS[_best_of_option.selected]


## A new AI skill re-applies the current mode, which is what re-fits the
## seat's controls (see the connection in `_ready`). It no longer touches
## the NAME — see [constant AI_NAMES].
func _on_difficulty_changed(_index: int) -> void:
	_apply_mode(_mode)


## The name a seat opens with: its HAL when the AI has it, `Player N`
## when a person does. AI seats take the HALs IN SEAT ORDER, so a demo
## reads 9000 against 9001 and a single AI opponent is always 9000.
func _default_name(pid: int, mode: int) -> String:
	if not _seat_is_ai(pid, mode):
		return "Player %d" % (pid + 1)
	var nth := 0
	for other in pid:
		if _seat_is_ai(other, mode):
			nth += 1
	return AI_NAMES[mini(nth, AI_NAMES.size() - 1)]


## Who holds a seat in [param mode]: the AI in every seat of a demo, and
## in the second seat against the AI.
static func _seat_is_ai(pid: int, mode: int) -> bool:
	return mode == BattleMode.DEMO \
		or (mode == BattleMode.VS_AI and pid == 1)


## THE NAME A PERSON GOES BY AT THE FIRST SEAT, for the modes that seat
## one without asking: the name typed for it here, as this screen
## remembers it, else the name this screen gives a person there —
## "Player 1", as Test hands does ([DuelConfig]). The Gauntlet takes it,
## as it takes the portrait chosen here ([method
## PortraitLibrary.chosen_for]) (0.50.66 bug campaign, a leftover): it
## used to seat you as "You", which no other mode does, and every line the
## engine writes in the third person read "You wins!", "You gains 3 life".
static func your_name() -> String:
	var typed := MtgGame.clean_seat_name(str(_remembered("name_0", ""))).strip_edges().left(SEAT_NAME_MAX).strip_edges()
	if typed == "" or _is_auto_name(typed):
		return "Player 1"
	return typed


## Is [param text] a name this screen wrote, rather than one the player
## typed? Only an auto-name may be replaced when the seat changes hands;
## anything else is the player's and is left exactly as it is.
static func _is_auto_name(text: String) -> bool:
	if text in AI_NAMES:
		return true
	for pid in 2:
		if text == "Player %d" % (pid + 1):
			return true
	# The names this screen used to write, so an old habit does not
	# strand a seat called "AI Wizard" that nobody can explain.
	for skill in DIFFICULTIES:
		if text == "AI %s" % skill:
			return true
	return false


func _on_unfair_toggled(on: bool, pid: int) -> void:
	if on:
		_fair_skills[pid] = _difficulty_options[pid].selected
	_difficulty_options[pid].select(3 if on else _fair_skills[pid])
	_apply_mode(_mode)


func _apply_mode(mode: int) -> void:
	_mode = mode
	for i in _mode_buttons.size():
		_mode_buttons[i].button_pressed = i == mode
	# Which seats are AI decides which controls matter.
	for pid in 2:
		var seat_is_ai := _seat_is_ai(pid, mode)
		_difficulty_options[pid].visible = seat_is_ai
		_difficulty_labels[pid].visible = seat_is_ai
		_unfair_checks[pid].visible = seat_is_ai
		_challenge_groups[pid].visible = seat_is_ai
		_difficulty_options[pid].disabled = _unfair_checks[pid].button_pressed
		_challenge_notes[pid].text = ("Opponent sees my hand." if mode == BattleMode.VS_AI
			else "Sees the other player's hand.") + "\nWizard strategy · Unrated"
		# AN AI SEAT IS NAMED BY THE PLAYER TOO (the owner's ask,
		# 2026-09-03). The field used to be locked for an AI and written
		# over with its skill; both are gone. What replaces the skill
		# label is a DEFAULT, and only a default gets overwritten — type
		# your own and the screen leaves it alone through every mode
		# change.
		_name_edits[pid].editable = true
		if _is_auto_name(_name_edits[pid].text):
			_name_edits[pid].text = _default_name(pid, mode)
		if pid < _profile_buttons.size(): _profile_buttons[pid].seat_is_person(not seat_is_ai)   # oprof: a computer's seat has no player
	_pace_row.visible = mode == BattleMode.DEMO
	# SEAT 2'S OWN TERRITORY ROW, at a hotseat table only (the owner,
	# 2026-11-18): see [method _build_territory_row].
	for seat in _territory_captions.size():
		_territory_captions[seat].text = _territory_caption(seat)
	if _territory_rows.size() > 1:
		_territory_rows[1].visible = mode == BattleMode.HOTSEAT


## `[QoL]` WHAT YOU PLAYED LAST IS WHAT YOU OPEN ON. The owner, 2026-09-07:
## *"all selections you make should keep as default on your next run."*
## The Options screen already kept every one of its rows; THIS screen
## forgot everything the moment a duel started, so a player who always
## duels the Wizard with the same deck at best of three re-made those
## choices every run.
##
## WRITTEN AT `Go!` AND NOWHERE ELSE — one write, one gesture, once every
## gate in [method _start_battle] has passed. (`Test hands` is the same
## gesture through the same gates, and writes the same: see [method
## _open_test_hands].) Not on every click, and not
## on the way out: a scripted tour that opens this screen and pokes at
## its pickers (`tools/screenshot_tour.gd`) must not rewrite the player's
## file, and a choice the player made and then walked away from with
## `Back` was not a choice they played. The 1997 deck builder remembered
## the player's name the same way, by key, in its ini
## (`config_get_str(MAX_NAMELEN, "Name", "User", ...)`,
## `shandalar-src/src/deck/deckdll.cpp:1273`); the rest of this list is
## ours.
##
## NOT THE SEED. A seed is one duel's identity, typed to replay that duel
## and that duel only; remembered, it would deal the same opening hands
## every run until the player noticed and blanked it. It opens empty,
## which means "roll a fresh one", as it always has.
##
## The deck is stored as the row's METADATA — `""` for `<random deck>`,
## `group:1997 originals` for a pooled draw, a path for a deck — so a
## deck that has been deleted, or a group that has emptied, simply fails
## to match a row on the way back and the screen opens on its default.
func _remember_choices() -> void:
	var values := {
		"mode": _mode,
		"format": deck_format(),
		"ante": _ante_check.button_pressed,
		"best_of": best_of(),
		"sideboard": _sideboard_check.button_pressed,
		"demo_pace": _pace_slider.value,
	}
	for pid in 2:
		var meta: Variant = _deck_options[pid].get_selected_metadata()
		values["deck_%d" % pid] = str(meta) if meta != null else ""
		values["name_%d" % pid] = _name_edits[pid].text
		values["life_%d" % pid] = int(_life_spins[pid].value)
		values["skill_%d" % pid] = _fair_skills[pid] if _unfair_checks[pid].button_pressed \
			else _difficulty_options[pid].selected
		values["unfair_%d" % pid] = _unfair_checks[pid].button_pressed
	# In memory per key and ONE write for the gesture — the Options
	# screen's rule for its sliders and its rules preset.
	for key in REMEMBERED_KEYS:
		Settings.set_value(REMEMBER_PREFIX + key, values[key], false)
	Settings.flush()


## The other half of [method _remember_choices]: put back what was
## written, control by control, and fall back to the control's own
## default wherever the stored value no longer fits — a deck row that is
## gone, a format the list does not carry, a skill out of range. Every
## read is guarded by [method Settings.has_value] so a file with none of
## these keys (a first run, or after [method forget_choices]) opens the
## screen exactly as it opened before any of this existed.
func _restore_choices() -> void:
	var mode := int(_remembered("mode", BattleMode.VS_AI))
	if mode < BattleMode.HOTSEAT or mode > BattleMode.DEMO:
		mode = BattleMode.VS_AI
	_apply_mode(mode)
	# THE FORMAT BEFORE THE DECKS (campaign 2026-10-12): it decides which
	# pooled rows the pickers carry, so a remembered `<random from …>`
	# row is looked for among the rows of the format it was played under.
	var format := DeckFormat.ORDER.find(str(_remembered("format", "")))
	if format >= 0 and format != _format_option.selected:
		_format_option.select(format)
		_on_format_changed()
	for pid in 2:
		var key := "deck_%d" % pid
		if Settings.has_value(REMEMBER_PREFIX + key):
			var row := _row_of_metadata(_deck_options[pid],
				str(_remembered(key, "")))
			if row >= 0:
				_deck_options[pid].select(row)
		# After `_apply_mode`, which writes the seat's default name; a
		# stored name is the player's, whether typed or the default they
		# played under, and it stands.
		var name_text := MtgGame.clean_seat_name(str(_remembered("name_%d" % pid, ""))).strip_edges()
		if name_text != "":
			_name_edits[pid].text = name_text
		# A SpinBox clamps for us; the difficulty list does not.
		_life_spins[pid].value = int(_remembered("life_%d" % pid,
			int(_life_spins[pid].value)))
		var skill := int(_remembered("skill_%d" % pid,
			_difficulty_options[pid].selected))
		if skill >= 0 and skill < DIFFICULTIES.size():
			_fair_skills[pid] = skill
		_unfair_checks[pid].set_pressed_no_signal(bool(_remembered("unfair_%d" % pid, false)))
		_difficulty_options[pid].select(3 if _unfair_checks[pid].button_pressed else _fair_skills[pid])
	_ante_check.button_pressed = bool(_remembered("ante",
		_ante_check.button_pressed))
	var length := MatchState.LENGTHS.find(int(_remembered("best_of",
		MatchState.FREE_PLAY)))
	if length >= 0:
		_best_of_check.button_pressed = true
		_best_of_option.select(length)
	else:
		_free_play.button_pressed = true
	_sideboard_check.button_pressed = bool(_remembered("sideboard",
		_sideboard_check.button_pressed))
	_pace_slider.value = float(_remembered("demo_pace", _pace_slider.value))
	_apply_mode(mode)
	_apply_match_mode()
	if not _profile_buttons.is_empty():
		_profile_buttons[0].prefill_active()   # oprof: the player playing now sits in Seat 1


## A DECK JUST BUILT OPENS MAGIC BATTLE (smoothness campaign 2026-12-01):
## the Deck Builder calls this when it writes [param path], and the deck is
## remembered as seat 1's, as a `Go!` with it would have — so "build a deck
## and play it" finds it chosen instead of last of some 350 rows (the
## player's own group is listed last). [param playable] false (too few
## cards to be listed here at all) leaves the last deck played remembered.
## The only key written: the rest of the screen stays as it was played.
static func remember_built_deck(path: String, playable: bool) -> void:
	if playable and path != "":
		Settings.set_value(REMEMBER_PREFIX + "deck_0", path)


## One remembered value, or [param fallback] when it was never written.
static func _remembered(key: String, fallback: Variant) -> Variant:
	return Settings.get_value(REMEMBER_PREFIX + key, fallback)


## Drop every remembered choice, so the screen opens on its shipped
## defaults again. Tests call this to leave no trace; nothing on the
## screen does yet.
static func forget_choices() -> void:
	for key in REMEMBERED_KEYS:
		Settings.clear_value(REMEMBER_PREFIX + key)


## The row whose metadata is exactly [param meta] — `""` is `<random
## deck>`, a `group:` string a pooled draw, a path a deck — or -1. Kept
## beside [method _row_of_group] and [method _row_of_deck], the other two
## answers to "which row does this screen open on".
static func _row_of_metadata(option: OptionButton, meta: String) -> int:
	for i in option.item_count:
		if option.is_item_separator(i):
			continue
		if str(option.get_item_metadata(i)) == meta:
			return i
	return -1


## `Test hands` — the button's word, the owner's own ("test hand(s)
## button"), and what it does in one line for its tooltip.
const TEST_HANDS := "Test hands"
const TEST_HANDS_TOOLTIP := "Set up both hands, the cards on the table and in the graveyards, and whose turn it is, then start straight in that turn: no coin toss, no mulligan. For trying a combo."
## What the button is for, written beside it.
const TEST_HANDS_PURPOSE := "For testing a specific hand or card combo: set up both hands and the table, then start straight in that turn."


## `Test hands` AT THE BOTTOM OF THE SETTINGS, its purpose beside it
## (2026-10-19). It first sat between `Back` and `Go!`; the owner: *"test
## hands button is a bit niche and not often clicked! Should we move it to
## the botom of menu under all ante settings - we can also write there to
## the right the purpose!"*. So the pinned row is the two ways out again,
## and this is the last row of the scroller, under the match parameters.
func _build_test_hands_row() -> Control:
	var row := HBoxContainer.new()
	row.name = "TestHandsRow"
	row.add_theme_constant_override("separation", 12)
	var test := UiChrome.menu_button(TEST_HANDS, Vector2(160, 38), 20)
	test.name = "TestHands"
	test.tooltip_text = TEST_HANDS_TOOLTIP
	test.pressed.connect(_open_test_hands)
	row.add_child(test)
	_test_hands_button = test
	var purpose := UiChrome.body_label(TEST_HANDS_PURPOSE, 14)
	purpose.name = "TestHandsPurpose"
	purpose.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	purpose.custom_minimum_size.x = 600
	purpose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	purpose.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(purpose)
	return row

## The Test hands screen is up: this screen handed it the tree. Emitted
## once, with the screen, for a host that is not the scene tree (a test).
signal test_hands_opened(bench: Control)


# --- the polish pass c18, P4: Resume match ---
## `Resume match` [ours] — 1997's `&Load saved game...` door, without the
## file box: a best-of match from here is saved after every duel (the
## owner, 2026-10-28: *"Saving: between duels (Gauntlet runs and matches
## save after each duel and resume); no mid-duel save"*), and this takes
## it up again at the window it was saved behind ([MatchSaves],
## [member MatchScreen.resume_from]).
const RESUME_MATCH := "Resume match"
const RESUME_MATCH_TOOLTIP := "Take up the saved match where it stopped: after its last duel, with its record, its decks as they stood and the same players. Starting a new match replaces it once that match has been saved."
## The `Resume match` button, null when no match is saved.
var _resume_button: Button = null
## A saved match is up: this screen handed it the tree. Emitted once, with
## the screen, for a host that is not the scene tree (a test).
signal match_resumed(screen: Control)


## THE SAVED MATCH'S ROW, under `Sideboard between duels`: `Resume match`
## and what it would take up — the original's record sentence, the next
## duel, the two seats — or, when a card of it is not in the pool now (a
## pack switched off), the button greyed and the reason in its place
## ([method MatchSaves.cards_refusal]). A saved file that could not be read
## is set aside the moment this screen finds it and the row says so, once,
## with no button. Null when nothing is saved.
func _build_resume_row() -> Control:
	var found := MatchSaves.read_match()
	if int(found["status"]) == MatchSaves.NONE:
		return null
	var row := HBoxContainer.new()
	row.name = "ResumeMatchRow"
	row.add_theme_constant_override("separation", 12)
	var text := ""
	if int(found["status"]) == MatchSaves.SET_ASIDE:
		text = MatchSaves.set_aside_note(String(found["aside"]), "match")
	else:
		var taken: Dictionary = found["match"]
		var resume := UiChrome.menu_button(RESUME_MATCH, Vector2(160, 38), 20)
		resume.name = "ResumeMatch"
		resume.tooltip_text = RESUME_MATCH_TOOLTIP
		resume.pressed.connect(_resume_match.bind(taken))
		row.add_child(resume)
		_resume_button = resume
		var refusal := MatchSaves.cards_refusal(MatchSaves.match_card_names(taken), "This match")
		resume.disabled = refusal != ""
		text = refusal if refusal != "" else "\n".join(PackedStringArray(found["summary"]))
	var about := UiChrome.body_label(text, 14)
	about.name = "ResumeMatchAbout"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x = 600
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(about)
	return row


## `Resume match`: the saved match [param taken] up, as `Go!` puts a new
## one up ([method _start_battle]) — the shell's tune stopped, this screen
## handing over the tree (or, held by a test, its parent).
func _resume_match(taken: Dictionary) -> void:
	if _leaving:
		return
	_shell_music_call(&"stop")
	var run: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	run.resume_from = taken
	run.keeps_save = true
	_leaving = true
	var tree := get_tree()
	if tree.current_scene == self:
		tree.root.add_child(run)
		tree.current_scene = run
	else:
		get_parent().add_child(run)
	match_resumed.emit(run)
	queue_free()
# --- end P4 ---


## `Test hands` (2026-10-19). The owner: *"design a tool to start a duel
## with two predefined hands besides decks so a player can instantly test
## a combo. Maybe add to the bottom of the duel menu - test hand(s) button
## ? - where you select the cards (from selected decks) in hand for you
## and opponent (it can be random hand), select cards on table (tapped or
## not for each) and then selects whose turn it is and upon "go test"
## button you are instant in the turn"*.
##
## THIS SCREEN STILL CHOOSES THE DUEL: the mode (who pilots each seat),
## the decks, the names, the AI difficulty, the starting life and the
## format are all read from here, through [method _build_config] — so a
## deck this screen would refuse on `Go!` (proxies, a pack that is off, a
## file that will not read, a format it fails) is refused here too, with
## the same sentence, and `<random deck>` is resolved by the seed before
## the Test hands screen ever lists its cards. What the Test hands screen
## adds is the position ([DuelPosition]); the duel is still these seats'.
##
## REMEMBERED LIKE `Go!` ([method _remember_choices]): every gate has
## passed, and the Test hands screen's `Back` reopens this one — which
## must open on the decks the test was made with, not the ones before.
##
## Loaded by path and untyped, like [method DuelScreen.edit_test]: the two
## screens lead to each other, and the Deck Lab's `-s` scripts compile
## this file (CONTRIBUTING, the autoload gotcha).
func _open_test_hands() -> void:
	if _leaving:
		return
	var config := _build_config()
	if config == null:
		return          # refused, and the refusal is on screen
	_remember_choices()
	_go_sideways_now()
	var bench = load("res://game/test_hands_screen.tscn").instantiate()
	bench.config = config
	_leaving = true
	var tree := get_tree()
	if tree.current_scene == self:
		tree.root.add_child(bench)
		tree.current_scene = bench
	else:
		get_parent().add_child(bench)
	test_hands_opened.emit(bench)
	queue_free()


func _start_battle() -> void:
	if _leaving:
		return
	var config := _build_config()
	if config == null:
		return          # refused, and the refusal is on screen
	# EVERY GATE IS BEHIND US: this duel is starting, so this is the set of
	# choices worth opening on next time. A refused deck is not remembered
	# — the refusal is on screen and the player is about to change it.
	_remember_choices()
	# The shell's tune stops HERE and not in `_exit_tree`, because `Back`
	# leaves this screen too and the title screen it returns to is the
	# same room, musically. The duel starts against silence, as it did.
	_shell_music_call(&"stop")
	var tree := get_tree()
	# FREE PLAY GOES STRAIGHT TO THE DUEL, exactly as it always has — one
	# screen, one duel, nothing between this and it. A match needs
	# something to own the sequence and the record, so it gets
	# [MatchScreen], which builds the same duel screen once per duel.
	var screen: Control
	if config.best_of == MatchState.FREE_PLAY:
		var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
		duel.config = config
		screen = duel
	else:
		screen = _match_for(config)
	_leaving = true
	tree.root.add_child(screen)
	tree.current_scene = screen
	queue_free()


## The match `Go!` puts up for a best-of [param config] — its own function
## so a test can read what it keeps without the tree being handed over.
func _match_for(config: DuelConfig) -> MatchScreen:
	var run: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	run.config = config
	# A MATCH FROM HERE IS SAVED BETWEEN DUELS (the polish pass c18, P4):
	# `Resume match` below takes it up again. NOT AN AI DEMO (the bug
	# campaign of 0.50.65, k4-5): two computer seats are a show to watch,
	# and its first duel replaced the player's own saved match.
	run.keeps_save = _mode != BattleMode.DEMO
	return run


## The duel every choice on this screen adds up to, or null when a seat's
## deck is refused — the refusal is raised here, on the screen, so `Go!`
## has nothing to add. Its own function so the config can be READ without
## a duel starting: the deck a seat named, the deck `<random deck>` drew
## and the name the duel will repeat for it are all decided in here.
func _build_config() -> DuelConfig:
	# ONE PLAYER, ONE SEAT (campaign 2026-12-18, oprof): the same player in
	# both seats of a hotseat duel is refused before anything is dealt.
	var twice := ProfileSeatButton.same_player_refusal([_name_edits[0].text, _name_edits[1].text],
		[not _seat_is_ai(0, _mode), not _seat_is_ai(1, _mode)])
	if twice != "":
		_explain("Seat 2 cannot play as this player", twice)
		return null
	var config := DuelConfig.new()
	config.hotseat_privacy = _mode == BattleMode.HOTSEAT
	# The seed is settled BEFORE anything random happens, and travels with
	# the duel — see the class doc. `<random deck>` reads from `picker`,
	# a stream of its own seeded from the same number, so it never
	# perturbs the duel's shuffles while still replaying with them.
	config.rng_seed = _resolve_seed()
	var picker := RandomNumberGenerator.new()
	picker.seed = config.rng_seed
	# THE PATHS ARE RESOLVED FIRST, in seat order, so `<random deck>` draws
	# from `picker` in exactly the order it always did — the seed still
	# replays which decks were chosen — and so that the proxy gate below
	# has both decks to look at before anything else happens.
	var paths: Array[String] = []
	for pid in 2:
		paths.append(_deck_path_for(pid, picker))
	# A RANDOM ROW WITH AN EMPTY BAG says so in a sentence, rather than as
	# the parser's "cannot open ''" below (campaign 2026-10-12): the
	# chosen format accepts none of the decks in the list.
	for pid in 2:
		if paths[pid] == "" and _format_playable().is_empty() \
				and not _playable_paths.is_empty():
			_explain(
				"Seat %d cannot play this deck" % (pid + 1), _no_legal_deck())
			return null
	# A DECK HOLDING PROXIES STOPS HERE, NAMING THEM. This is the door the
	# whole [ProxyCard] boundary exists to hold: a proxy has no rules
	# behind it, so one that reached [MtgGame] would be a card that cannot
	# resolve — `MtgGame._build_library` would push_error and skip it, and
	# the seat would be dealt a library quietly short of cards.
	#
	# LENIENT on purpose, and BEFORE the format check: a strict load hides
	# the very names this refusal has to print.
	for pid in 2:
		# The declared pack before the proxies: with the pack off, the
		# proxies ARE the pack's cards, and naming them would send the
		# player to the Deck Builder to replace cards that only need
		# their pack enabled.
		if _pack_paths.has(paths[pid]):
			_explain(
				"Seat %d cannot play this deck" % (pid + 1), _pack_refusal(paths[pid]))
			return null
		var listed := DeckList.load_file(paths[pid], false)
		var proxied := ProxyCard.refusal_for(listed.cards, listed.sideboard)
		if proxied != "":
			_explain(
				"Seat %d cannot play this deck" % (pid + 1), proxied)
			return null
	for pid in 2:
		var deck := DeckList.load_file(paths[pid], true)
		# A FILE THE PARSER COULD NOT READ STOPS HERE TOO. `deck.errors`
		# was collected and then never looked at, so a deck deleted
		# between `_scan_decks()` and this button — or `<random deck>`
		# with an empty playable pool, which resolves to the path "" —
		# handed the seat `cards == []` and started the duel anyway. The
		# proxy gate above cannot catch that one (there are no names to
		# call proxies) and neither can the format check below (no format
		# has a minimum deck size), so an empty library reached MtgGame.
		if not deck.errors.is_empty():
			_explain(
				"Seat %d cannot play this deck" % (pid + 1),
				"\n".join(PackedStringArray(deck.errors)))
			return null
		# Recheck at launch: a file may have changed after scanning it.
		if deck.cards.size() < DeckModel.CASUAL_MIN_CARDS:
			_explain("Seat %d cannot play this deck" % (pid + 1), DeckModel.TOO_FEW_CARDS)
			return null
		config.decks[pid] = deck.cards
		config.printings[pid] = deck.printings.duplicate()
		# The `SB:` cards the file has always carried. Nothing read them
		# until `Side&board between duels` existed (docs/ROADMAP.md).
		config.sideboards[pid] = deck.sideboard
		config.player_names[pid] = _seat_name(pid)
		# What the pre-duel splash says under each portrait and the duel's
		# sidebar repeats under the piles. THE DECK'S name, by the row's
		# own rule — not the row's text, which for `<random deck>` and
		# `<random from …>` is the choice not to choose, and was what the
		# splash printed until the 2026-09-08 playtest saw it: *"it
		# writes random deck and not the actually randomly chosen deck"*.
		config.deck_names[pid] = _deck_label(paths[pid], deck.deck_name)
		config.portraits[pid] = String(_chosen_portrait(pid).get("id", ""))
		config.lives[pid] = int(_life_spins[pid].value)
		config.panel_colors[pid] = DuelConfig.dominant_color(deck.cards)
		var seat_is_ai: bool = (_mode == BattleMode.DEMO) \
			or (_mode == BattleMode.VS_AI and pid == 1)
		if seat_is_ai:
			config.pilots[pid] = [AiProfile.apprentice(), AiProfile.magician(),
				AiProfile.sorcerer(), AiProfile.wizard()][_difficulty_options[pid].selected]
			config.unfair[pid] = _unfair_checks[pid].button_pressed
			if config.unfair[pid]: config.pilots[pid] = AiProfile.wizard()
	config.pace = _pace_slider.value if _mode == BattleMode.DEMO else Settings.ai_pace()
	config.ante = 1 if _ante_check.button_pressed else 0
	config.deck_format = deck_format()
	# A DECK THAT DOES NOT MEET THE FORMAT STOPS HERE, naming the card.
	# Checked after the decks are resolved, because `<random deck>` has no
	# deck to check until now.
	for pid in 2:
		var refusal := DeckFormat.legal(config.decks[pid], config.deck_format,
			config.sideboards[pid])
		if refusal != "":
			_explain("Seat %d cannot play this deck" % (pid + 1),
				refusal)
			return null
	config.best_of = best_of()
	config.sideboard_between_duels = _sideboard_check.button_pressed \
		and config.best_of != MatchState.FREE_PLAY
	return config


# --- campaign 2026-12-18 oshell: Magic Battle upright ---
## MAGIC BATTLE HELD UPRIGHT (the owner, 2026-12-18: layout "B, the thumb
## table", for the title menu, Magic Battle and the duel; [UprightMode],
## `docs/duel-todo.md` §6.3c). With the switch on and the window clearly
## taller than wide, the screen claims an upright canvas and lays the same
## settings out in one column for a finger: the panel fills the canvas,
## the two seats stand one above the other, each territory row takes two
## lines (its caption beside its preview, its two lists beneath), every
## list, field and box is a finger tall, the lists open with rows to match,
## and `Back` and `Go!` lie side by side, large, at the foot where the thumb
## rests. Nothing is dropped or folded away: it is the screen sideways,
## re-seated. Sideways, or with the switch off, nothing here runs: every
## value changed is written down first ([member _upright_kept]), every node
## moved goes back to its place ([member _upright_moves]) and the
## containers made for the upright column are dropped.
##
## Leaving for a screen with no upright layout of its own (Test hands)
## lets the canvas go at once ([method _go_sideways_now]), so that screen's
## first frame is drawn sideways; `Back` to the title, `Go!` into the duel
## or a match and `Resume match` hand the canvas over to a screen that
## claims it again.

## A field's or a list's height upright, and a box's.
const UPRIGHT_FIELD := 44.0
const UPRIGHT_BOX := 40.0
## `Back` and `Go!` upright: layout B's Done, about 6.8 mm under a thumb.
const UPRIGHT_ACTION := 52.0
const UPRIGHT_ACTION_FONT := 26
## The rows of an open list upright: letters and the air between them.
const UPRIGHT_LIST_FONT := 20
const UPRIGHT_LIST_GAP := 16
## A popup's buttons upright.
const UPRIGHT_POPUP_BUTTON := 48.0

var _seats_row: HBoxContainer
var _seat_boxes: Array[VBoxContainer] = []
var _format_explain: Button
## Whether the screen is laid out upright now.
var _upright := false
## Leaving for a screen with no upright layout: the canvas is let go.
var _sideways_held := false
## `[object, property, value sideways]`, in the order they were changed.
var _upright_kept: Array = []
## `[node, parent sideways, index there]`, in the order they were moved.
var _upright_moves: Array = []
## The containers the upright column made, dropped as it turns sideways.
var _upright_made: Array[Node] = []
## The open lists' windows the upright rows were given to: `[popup, it
## had a font size of its own, it had a row gap of its own, its largest
## size sideways]`.
var _upright_lists: Array = []


## The window asks again: on the switch and the window's shape.
func _claim_upright() -> void:
	if _sideways_held or _leaving or not is_inside_tree() or is_queued_for_deletion():
		return
	_set_upright(UprightMode.claim(get_window()))


func _set_upright(on: bool) -> void:
	if on != _upright:
		_upright = on
		var focused := get_viewport().gui_get_focus_owner()
		if on:
			_seat_upright()
		else:
			_seat_sideways()
		# A control moved between containers lets the ring go: it comes back.
		if focused != null and is_instance_valid(focused) and focused.is_inside_tree() \
				and get_viewport().gui_get_focus_owner() == null:
			focused.grab_focus()
	if on:
		_size_lists()
	_fit_popups()


## Write down [param property] of [param object] as it is sideways, then
## give it [param value].
func _keep(object: Object, property: StringName, value: Variant) -> void:
	_upright_kept.append([object, property, object.get(property)])
	object.set(property, value)


## [param node] into [param parent] at [param at] (the end for -1), its
## place sideways written down.
func _move(node: Node, parent: Node, at := -1) -> void:
	_upright_moves.append([node, node.get_parent(), node.get_index()])
	node.get_parent().remove_child(node)
	parent.add_child(node)
	if at >= 0:
		parent.move_child(node, at)


## A container for the upright column only, dropped as it turns sideways.
func _made(container: BoxContainer, separation: int) -> BoxContainer:
	container.add_theme_constant_override("separation", separation)
	_upright_made.append(container)
	return container


## A control a finger tall: [param height] at least, its width as it was
## unless [param width] says otherwise.
func _finger(control: Control, height: float, width := -1.0) -> void:
	var was := control.custom_minimum_size
	_keep(control, &"custom_minimum_size",
		Vector2(was.x if width < 0.0 else width, maxf(was.y, height)))


func _seat_upright() -> void:
	_upright_kept.clear()
	_upright_moves.clear()
	_upright_made.clear()
	# THE MODES: three buttons sharing the width.
	for button in _mode_buttons:
		_keep(button, &"custom_minimum_size", Vector2(0.0, UPRIGHT_ACTION - 4.0))
		_keep(button, &"size_flags_horizontal", Control.SIZE_EXPAND_FILL)
	# THE SEATS, one above the other.
	var stacked: VBoxContainer = _made(VBoxContainer.new(), 10)
	stacked.name = "UprightSeats"
	_panel_content.add_child(stacked)
	_panel_content.move_child(stacked, _seats_row.get_index())
	for seat in _seats_row.get_children():
		_move(seat, stacked)
	_keep(_seats_row, &"visible", false)
	for box in _seat_boxes:
		_keep(box, &"custom_minimum_size", Vector2.ZERO)
	for option in _deck_options:
		_finger(option, UPRIGHT_FIELD, 0.0)
	var fields: Array = []
	fields.append_array(_name_edits)
	fields.append_array(_life_spins)
	fields.append_array(_difficulty_options)
	for field in fields:
		_finger(field, UPRIGHT_FIELD)
	# The life's arrows a finger wide.
	for spin in _life_spins:
		_keep(spin, &"theme_override_constants/buttons_width", int(UPRIGHT_FIELD))
	for dice in _dice_buttons:
		_finger(dice, UPRIGHT_FIELD, UPRIGHT_FIELD)
	for check in _unfair_checks:
		_finger(check, UPRIGHT_BOX)
	# THE PORTRAIT'S NAME over its two arrows, which grow to a finger.
	for pid in _portrait_captions.size():
		var caption: Label = _portrait_captions[pid]
		var row := caption.get_parent() as HBoxContainer
		if row == null:
			continue
		_move(caption, row.get_parent(), row.get_index())
		_keep(row, &"alignment", BoxContainer.ALIGNMENT_CENTER)
		_keep(row, &"theme_override_constants/separation", 12)
		for arrow in _portrait_arrows[pid]:
			_finger(arrow, UPRIGHT_BOX, UPRIGHT_BOX)
	# EACH TERRITORY ROW ON TWO LINES: its caption beside its preview, its
	# two lists beneath them. Inside the row, so a hotseat table still
	# shows or hides seat 2's row as one ([method _apply_mode]).
	for row in _territory_rows:
		var parts := row.get_children()
		if parts.size() != 4:
			continue
		var lines: VBoxContainer = _made(VBoxContainer.new(), 6)
		lines.name = "UprightLines"
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top: HBoxContainer = _made(HBoxContainer.new(), 8)
		var lists: HBoxContainer = _made(HBoxContainer.new(), 8)
		lines.add_child(top)
		lines.add_child(lists)
		row.add_child(lines)
		_move(parts[0], top)
		_keep(parts[0], &"size_flags_horizontal", Control.SIZE_EXPAND_FILL)
		_move(parts[3], top)
		for list in [parts[1], parts[2]]:
			_move(list, lists)
			_keep(list, &"size_flags_horizontal", Control.SIZE_EXPAND_FILL)
			_keep(list, &"clip_text", true)
			_finger(list, UPRIGHT_FIELD, 0.0)
	# THE FORMAT, THE MATCH, THE SEED, THE REST.
	_finger(_format_option, UPRIGHT_FIELD)
	_finger(_format_explain, UPRIGHT_FIELD, UPRIGHT_FIELD)
	_keep(_format_note, &"custom_minimum_size", Vector2.ZERO)
	for check in [_ante_check, _free_play, _best_of_check, _sideboard_check]:
		_finger(check, UPRIGHT_BOX)
	_finger(_best_of_option, UPRIGHT_FIELD)
	_finger(_seed_edit, UPRIGHT_FIELD)
	_finger(_pace_slider, UPRIGHT_FIELD, 150.0)
	if _resume_button != null:
		_finger(_resume_button, UPRIGHT_FIELD)
	for name in ["ResumeMatchAbout", "TestHandsPurpose"]:
		var about := find_child(name, true, false) as Control
		if about != null:
			_keep(about, &"custom_minimum_size", Vector2.ZERO)
	_finger(_test_hands_button, UPRIGHT_FIELD)
	# `BACK` AND `GO!`, side by side across the foot.
	_keep(_action_row, &"theme_override_constants/separation", 12)
	for button in _action_row.get_children():
		_keep(button, &"custom_minimum_size", Vector2(0.0, UPRIGHT_ACTION))
		_keep(button, &"size_flags_horizontal", Control.SIZE_EXPAND_FILL)
		_keep(button, &"theme_override_font_sizes/font_size", UPRIGHT_ACTION_FONT)
	# ANYTHING ELSE A FINGER WORKS ON a finger tall, a button as wide: a
	# control another part of the game puts beside a seat's name comes
	# along with its row (the seats move whole, and the rows of the name,
	# the life and the lists are never taken apart) and is sized here like
	# the rest.
	for node in _panel.find_children("*", "Control", true, false):
		var control := node as Control
		if not (control is BaseButton or control is LineEdit or control is SpinBox or control is Slider) \
				or (control is LineEdit and control.get_parent() is SpinBox):
			continue
		var least := control.get_combined_minimum_size()
		var narrow := control is BaseButton and least.x < UPRIGHT_BOX
		if least.y >= UPRIGHT_BOX and not narrow:
			continue
		var was := control.custom_minimum_size
		_keep(control, &"custom_minimum_size", Vector2(maxf(was.x, UPRIGHT_BOX) if narrow else was.x,
			maxf(was.y, UPRIGHT_BOX)))
	# THE LISTS OPEN WITH ROWS A FINGER TALL.
	_upright_lists.clear()
	for option in find_children("*", "OptionButton", true, false):
		var popup := (option as OptionButton).get_popup()
		_upright_lists.append([popup, popup.has_theme_font_size_override("font_size"),
			popup.has_theme_constant_override("v_separation"), popup.max_size])
		popup.add_theme_font_size_override("font_size", UPRIGHT_LIST_FONT)
		popup.add_theme_constant_override("v_separation", UPRIGHT_LIST_GAP)
	_fit_panel()


## Back to the screen as it was built: every moved node to its place, every
## written-down value put back, the upright containers gone.
func _seat_sideways() -> void:
	for i in range(_upright_moves.size() - 1, -1, -1):
		var move: Array = _upright_moves[i]
		var node: Node = move[0]
		node.get_parent().remove_child(node)
		(move[1] as Node).add_child(node)
		(move[1] as Node).move_child(node, int(move[2]))
	_upright_moves.clear()
	for i in range(_upright_kept.size() - 1, -1, -1):
		var kept: Array = _upright_kept[i]
		(kept[0] as Object).set(kept[1], kept[2])
	_upright_kept.clear()
	for container in _upright_made:
		if is_instance_valid(container):
			container.get_parent().remove_child(container)
			container.free()
	_upright_made.clear()
	for entry in _upright_lists:
		var popup := entry[0] as Window
		if not is_instance_valid(popup):
			continue
		if not entry[1]:
			popup.remove_theme_font_size_override("font_size")
		if not entry[2]:
			popup.remove_theme_constant_override("v_separation")
		popup.max_size = entry[3]
	_upright_lists.clear()
	_fit_panel()


## An open list no larger than the canvas: a deck's name longer than the
## width is cut at the edge, as the closed list cuts it.
func _size_lists() -> void:
	var most := Vector2i(maxi(int(size.x) - 16, 1), maxi(int(size.y) - 16, 1))
	for entry in _upright_lists:
		if is_instance_valid(entry[0]):
			(entry[0] as Window).max_size = most


## Leaving for a screen with no upright layout: the canvas is let go now,
## so that screen is built and drawn sideways from its first frame.
func _go_sideways_now() -> void:
	if not _upright:
		return
	_sideways_held = true
	var window := get_window()
	UprightMode.release(window)
	UprightMode.release(window, true)   # sideways at once: the next screen has no upright layout


## Leaving the tree: the canvas is let go ([method UprightMode.release]).
func _exit_tree() -> void:
	var window := get_window()
	if window != null and window.size_changed.is_connected(_claim_upright):
		window.size_changed.disconnect(_claim_upright)
	UprightMode.release(window)


## The popup open as the screen turns: fitted upright, as it was made
## sideways ([method fit_popup]).
func _fit_popups() -> void:
	if is_instance_valid(_open_popup) and not _open_popup.is_queued_for_deletion():
		fit_popup(_open_popup, size.x - 24.0 if _upright else -1.0)


## [param veil], a [UiChrome] popup, fitted to [param width] (its own
## width when that is less) with its buttons a finger tall, or as it was
## made with a negative width. What it was made at is kept on its panel.
## (The title has the same: `MainScreen.fit_popup`, not named here, so
## this file still compiles without the autoloads the title names.)
static func fit_popup(veil: Control, width: float) -> void:
	for panel in veil.get_children():
		if not panel is PanelContainer:
			continue
		var box := panel as PanelContainer
		if not box.has_meta(&"made_width"):
			if width < 0.0:
				return
			box.set_meta(&"made_width", box.custom_minimum_size.x)
		var made := float(box.get_meta(&"made_width"))
		var fitted := made if width < 0.0 else minf(made, width)
		box.custom_minimum_size.x = fitted
		for label in box.find_children("*", "Label", true, false):
			if (label as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
				(label as Label).custom_minimum_size.x = fitted - 60.0
		for button in box.find_children("*", "Button", true, false):
			if not button.has_meta(&"made_height"):
				button.set_meta(&"made_height", (button as Control).custom_minimum_size.y)
			var made_height := float(button.get_meta(&"made_height"))
			(button as Control).custom_minimum_size.y = made_height if width < 0.0 \
				else maxf(made_height, UPRIGHT_POPUP_BUTTON)
		box.size = Vector2.ZERO
		box.position = ((veil.size - box.size) * 0.5).round()
# --- end campaign 2026-12-18 oshell ---
