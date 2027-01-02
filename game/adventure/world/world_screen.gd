class_name WorldScreen
extends Control
## THE WORLD OF SHANDALAR, on the whole screen — a new adventure's world
## ([WorldGenerator]) drawn as the 1997 game drew it ([WorldView]), without
## the frame the original looked at it through (the owner, 2026-10-22:
## *"we will omit the original border around the world screen and try to
## render it full screen"*).
##
## WHAT IT DOES TODAY: it shows the adventure ([AdventurePlayer]) from where
## the hero stands, and the hero WALKS: a click on the map is where to go,
## the way there is found and walked at the 1997 pace ([HeroWalk]), the
## world's clock ticking every 60 ms as the original's did, the land the
## hero passes explored. The pointer is a small walking man, an open door
## over a site, the place's name by it. The arrows walk the hero a tile at
## a time while held, no way found, as 1997's keys did — two for a
## diagonal, Home, PgUp, PgDn, End and the keypad too ([method
## _press_walk]); W A S D, a drag or the pointer resting at the screen's
## edge look around ([method _look_at_edges]), a walk begun glides the view
## back to the hero ([method glide_home]), the wheel zooms, Space
## stops the walk and glides back to the hero, a right click opens the
## options, Escape or Q asks "Ready to Quit?" ([method ask_quit]; the keys
## in full at [method _unhandled_input]).
## A pinch zooms and a touchpad's two-finger slide looks, and a finger
## does what the mouse does ([TouchControls]).
## The floating panel ([WorldHud]) shows what the hero carries; its World
## Magics are cast with a click or 1–5 ([WorldMagic]); its options save,
## load (over the world), return to the title and exit the game. A small
## map, the quest pane and the clues float in panes the player may move;
## guide arrows point to the places that call the hero ([WorldGuides]).
## A click's way is drawn on the land, coloured by the food ([WorldPath]),
## and the pointer resting on a tile shows the way there faintly.
## A place walked to opens its pane ([VisitPane]) — a town's card shop, its
## trade, its wise man and its quest ([WiseManPane]), its deck builder, and
## the World Magic seller as it is left ([WorldMagicPane]) — and a lair
## walked onto opens its own ([LairPane], [WorldLairs]). F3 lists the towns
## visited ([CityListPane]); M is the map, the journal walked on it
## ([WorldMap]); Ctrl+S writes a separate Quickslot; Save opens [SaveSlotsPane].
## THE CREATURES roam the land round the hero and come for them
## ([WorldCreatures], part B): one that reaches the hero is MET ([method
## meet_creature]) — the game saved with it still there, its meeting's pane
## over the world ([WorldEncounters]), the slot spent once it is over.
## THE SIEGES ([Sieges], part B): the siege clock's step as the hero walks
## begins a wizard's siege or resolves it; its NEWS FLASH ([NewsFlashPane])
## stops the walk and holds the tick — the hero's step taken, the
## creatures' not yet, as 1997 showed it inside the step — until it is
## read ([method show_news]). The besieger met and beaten lifts the siege,
## met and not beaten lets the town fall at once ([method
## _after_siege_meeting]). THE END ([AdventureEndScreen]): the Spell of
## Dominion cast, or no card left to stake at a meeting or a ruled town —
## nothing saved from that moment, the end's words, then the title ([method
## show_end]; the saves as they were, so Resume takes the adventure up from
## before the fall, as 1997's did).
## A town's creature quest done there opens its reward, a card of the
## town's wares picked free ([CardTradePane], [constant CardTrade.REWARD]).
##
## A PANE HOLDS THE SCREEN (the lead's rulings of 2026-10-23, after 1997's
## modal town menu): while a place's pane, one over it, the deck builder or
## the saved adventures are up ([method modal]), the world's clock waits,
## the panel shows what the hero carries but does nothing ([method
## WorldHud.rest]), and a clear shield under the panes takes every click
## meant for the panel or the world — for a moment after the last pane
## closes too, so the second click of a double click on its Done walks no
## one. The map is a whole screen of its own, as 1997's was: while it is
## up only its keys, Escape and Ctrl+S act ([method _map_key]).
## INSIDE A TOWN, AS 1997 (ledger adventure-032; the owner, 2026-10-28:
## *"Inside a town: as 1997 — the map (M/F2), the hero (F5) and Save
## (Ctrl+S) open over the town's pane and come back to it"*): 1997's town
## let the frame's icons open the map and the stats (`OpenTownWorldMap`,
## `OpenTownAdventureStats`, visitLocation.c 1038–1079) and its right-click
## menu the save list too (2031–2111), and came back to the town after each,
## its picture zoomed in again. While a
## village's, a town's or a city's own pane is on top ([method
## town_on_top]) M or F2 opens the map — the town steps aside, hidden, and
## the map is the world's own, its keys, City Info and Ctrl+S with it —, F5
## the hero's pane over the town. Ctrl+S now quicksaves without a picker; the town
## still and deaf under them; closed, the town is back as it was, the same
## pane ([method _town_back]). Every other key of the world stays held
## there, and the panel's own buttons rest as under any pane ([method
## _town_key]) — but its Map and Hero buttons, which open the map and the
## hero's pane over the town as M and F5 do (issue #26, [method
## _shield_hole]) [ours: the keys, 1997's icons and
## menu being the panel's buttons here; the town stays in view under the
## hero's pane and the slots, so only the map's return zooms it in again].
## THE CASTLES' AND THE DUNGEONS' DOORS ([DungeonDoors], 2026-10-27): a
## dungeon the hero knows of is drawn on the world and the small map; its
## pane's "Enter the dungeon", like a castle's "Yes, enter the castle.",
## goes in ([method _enter_board]) — the adventure saved at the door, the
## journal, the attempt counted, the roaming slots 0–4 emptied —, the
## board over the world while the hero is inside ([DungeonPane], part C:
## [method on_board], nothing saved), and out again ([method _board_done]):
## a dungeon moved, a castle left unbeaten on Wizard retaliated for, the
## game saved, the news — and after the fifth wizard's castle, the finale
## ([method AdventureFinale.after_fifth_wizard]).
## THE FINALE ([AdventureFinale], part C): the fifth wizard's fall hands
## the world to it — Arzakon's question, the battle's way in, the battle,
## the end or the win —, which holds the world while it lasts ([method
## hold_for_duel]). ARZAKON'S PORTAL stands on the world from "Return to
## Shandalar first" ([member WorldView.portal]); walked onto, its own pane
## asks ([method AdventureFinale.at_portal]; petrified after the win, the
## monument's), and the pointer names it ([method place_at]). An adventure
## TAKEN UP AGAIN at its end, at Arzakon's door or at his question opens
## there, not on the world ([method AdventureFinale.after_load], from
## [method _ready]): "One life" and the battle begun or lost — the
## quest-failed end; a failed adventure — its end; at the door — the way
## to the battle again.

const LOOK_SPEED := 600.0   # screen pixels a second, at zoom 1
const ZOOM_STEP := 1.25
## THE ZOOM EASED [QoL] (the smoothness pass, 0.50.66; the owner,
## 2026-10-29: *"silky butter smooth"*): a wheel's notch, + and − set where
## the zoom goes ([method zoom_step]) and every frame it moves there by
## 1 − e^(−[constant ZOOM_EASE]·delta) of the way left, evenly to the eye
## (in log space), taking the goal once within [constant ZOOM_NEAR] of it —
## a notch most of the way in a sixth of a second, all of it in a quarter,
## at any frame rate. A pinch and [method set_zoom] are at once.
const ZOOM_EASE := 18.0
const ZOOM_NEAR := 0.002
## A press that moves no further than this is a click, not a drag.
const CLICK_SLOP := 6.0
## Screen pixels a touchpad's two-finger slide looks for each unit of it.
const PAN_STEP := 24.0
## THE EDGE OF THE SCREEN LOOKS [QoL] ([method _look_at_edges]): the band
## along the screen's edges, in pixels, and how long the pointer rests in
## it before the view moves, so a pointer only passing through never looks.
const EDGE_BAND := 8.0
const EDGE_REST := 0.2
## THE WAY BACK TO THE HERO [QoL] ([method glide_home]): how long the view
## glides back, and from how many screens away at most; from further it
## leaps to that far first, the land between never drawn.
const HOME_SECONDS := 0.45
const HOME_SCREENS := 1.0
## The device ids a finger's and a controller's pointer events carry
## ([method _edge_seen]): not a mouse.
const _TOUCH_LAYER := preload("res://game/input/touch_controls.gd")
const _PAD_LAYER := preload("res://game/input/pad_controls.gd")
## At most this many ticks in one frame, after a long one.
const MOST_TICKS := 20
## How long the shield stays after the last pane closes [ours]: the longest
## double click the desktops allow by default (Windows' 500 ms), so its
## second click, landing where the pane's Done was, never walks the hero.
const AFTER_PANE_MS := 500
## How long after the world opens its deck's pictures start decoding in
## the background ([method _warm_the_builder]): past the first frames, and
## the arrival's own work.
const WARM_AFTER := 1.0
## How long after the world opens the panes' pictures are made in the
## background ([method _warm_the_panes]): after the deck's begin, and the
## world's own sheets and tunes ([method WorldSoundscape.warm_arrival]).
const WARM_PANES_AFTER := 2.0
## The pictures the hero's pane (F5), its Wizards tab (F6) and the map (M)
## draw as they are, warmed for them ([method _warm_the_panes]): the hero's
## frame, the creatures' faces, the World Magics' and the amulets' sheets,
## the map's ground and tiles, the hall's floor; and the hall's sound.
const PANE_PICTURES: Array[String] = ["world_frame", "creature_thumbs", "world_magics", "world_amulets",
	"map_ground", "world_map_tiles", "wizards_ground"]
const PANE_SOUNDS: Array[String] = ["sfx_wizards"]
## Said beside the panel when the adventure could not be written (the
## robustness pass, 2026-10-23: a whole adventure was played and lost on
## exit with no word of it).
const UNSAVED := "The adventure could not be saved."
## The castle or dungeon the hero is inside (`{kind, slot}`, [method
## _enter_board]): an Ironman room duel keeps it, to take the hero out of
## it when the duel left unfinished is settled ([IronmanDuels]).
var board_place := {}
## IRONMAN'S WORDS ([Ironman]).
const IRONMAN_ONE_SAVE := "Ironman: this adventure keeps one save, written as you go."
const IRONMAN_SAVED := "Saved (Ironman: the one save)."
const IRONMAN_NO_LOAD := "Ironman: no quickload. The adventure goes on from where it is."
## Ctrl+L's words ([method quick_load]): the Quickslot taken up, none saved
## yet, or one that cannot be read.
const QUICKLOADED := "QUICKLOADED Adventurer!"
const NO_QUICKSLOT := "No Quickslot yet: Ctrl+S saves one."
const QUICKSLOT_UNREAD := "The Quickslot could not be read."
## A pane's closing signal is heard once, after the frame's input: a second
## Leave or Escape in the same frame finds nothing left to close, and no
## pane is freed under its own click.
const CLOSING := CONNECT_DEFERRED | CONNECT_ONE_SHOT
## A card quest's town: the choice that opens the hero's pick of the card
## to give ([method open_quest_card]).
const QUEST_CARD_ACTION := "quest_card"
const QUEST_CARD_CHOICE := "Give a card for the quest"
## The same choice with the Campaign Settings' Random quest spell (the
## owner, 2026-12-04): it gives a card drawn at random ([method
## give_random_quest_card]) — the same place among the choices, the same
## letter.
const QUEST_RANDOM_CHOICE := "Give a random spell"
## The places whose entering pushes the creatures back (1997's sites, flag
## 0x10: a village, a town, a city, a castle, as a wizard holds them or
## not; a dungeon never). [ours] And an optional land's ports and castle as
## its towns and castles — the mainland's anchorage, its several-voyage
## form, the island's harbor and its castle (the owner's ruling of
## 2026-11-03, h1-Q1): a roamer of the island's strength stood at the
## harbor's door met the hero the moment its pane closed. Every land's
## markers are `region_port` and `region_castle` ([DataRegion]; adventure
## plugins, 2026-11-10); a sites plugin's place is `site` ([DataSites], API 2).
const PUSHING_PLACES := ["village", "town", "city", "ruled", "castle", "fallen",
	"region_port", "expansion_port", "region_castle", "site"]
## THE WALKING KEYS (the owner's ruling of 2026-10-29), each with its way
## on the screen (x right, y down): 1997's arrows, Home, PgUp, PgDn and
## End, which set its heading (adventure_input.c 328–353: Up 2, PgUp 3,
## Right 4, PgDn 5, Down 6, End 7, Left 8, Home 1 — the world's ways as the
## screen draws them: up is the world's north-east). 1997 read the keys'
## scan codes (`QueueKeyInputFromMessage`, sidlib's lib.c 185–249), so the
## keypad's 7 8 9 4 6 1 2 3 were the same keys whatever NumLock said — its
## NumLock test reads `GetAsyncKeyState`, a key held, not the lock — and
## they walk here too, under either of Godot's names; the keypad's 5 was no
## key at all (virtual_key_char_map_init.inc, scan code 0x4C), and no digit
## of the keypad cast a World Magic: its digits came only with Shift, kept
## apart from the top row's (`PopNormalizedQueuedKeyInput`,
## adventure_input.c 1300–1373).
const WALK_KEYS := {
	KEY_UP: Vector2i(0, -1), KEY_KP_8: Vector2i(0, -1),
	KEY_PAGEUP: Vector2i(1, -1), KEY_KP_9: Vector2i(1, -1),
	KEY_RIGHT: Vector2i(1, 0), KEY_KP_6: Vector2i(1, 0),
	KEY_PAGEDOWN: Vector2i(1, 1), KEY_KP_3: Vector2i(1, 1),
	KEY_DOWN: Vector2i(0, 1), KEY_KP_2: Vector2i(0, 1),
	KEY_END: Vector2i(-1, 1), KEY_KP_1: Vector2i(-1, 1),
	KEY_LEFT: Vector2i(-1, 0), KEY_KP_4: Vector2i(-1, 0),
	KEY_HOME: Vector2i(-1, -1), KEY_KP_7: Vector2i(-1, -1)}
## The screen's eight ways as the world's (1–8, [constant
## ShandalarWorld.DX]): 1997's heading for each key above — and for two
## arrows held, the key between them (Up and Right walk as PgUp does).
const SCREEN_WAYS := {
	Vector2i(0, -1): 2, Vector2i(1, -1): 3, Vector2i(1, 0): 4, Vector2i(1, 1): 5,
	Vector2i(0, 1): 6, Vector2i(-1, 1): 7, Vector2i(-1, 0): 8, Vector2i(-1, -1): 1}
## The places whose tune comes to full voice as they are entered: a
## village, a town, a city — and a castle, standing or beaten [1997: every
## site's arrival set the place's channel to full, adventure_input.c 703–722
## and 835–840, a castle's own tune too].
const SWELLING_PLACES := ["village", "town", "city", "castle", "fallen"]

## The adventure: the hero and their world. Set before the screen enters
## the tree; when it is not, one is begun from [member record] and
## [member world] (without a save).
var player: AdventurePlayer
## The record a new adventure began from ([method AdventureSetup.resolve]),
## and its world.
var record: Dictionary = {}
var world: ShandalarWorld
## The hero's walk ([HeroWalk]).
var walk: HeroWalk

## A few lines greeting the hero on arrival ([method EmbarkScreen.summary]),
## shown for [constant ARRIVAL_SECONDS].
var arrival := ""
const ARRIVAL_SECONDS := 8.0

var view: WorldView
## The arrows to the places that call the hero ([WorldGuides]).
var guides: WorldGuides
## The click's way drawn on the land, and the hover preview ([WorldPath]).
var paths: WorldPath
var _map: WorldMap
## The floating icons ([WorldHud]): the purse, the amulets, the World
## Magics and the round buttons.
var hud: WorldHud
## The clear sheet over the world, the map and the panel, under every pane
## ([method _sync_rest]); and until when it stays after the last pane
## closed (`Time.get_ticks_msec`).
var _shield: Control
var _shield_until := 0
var _arrival: Label
## The arrival's fade; and whether the panel's own pane put it away ([method
## _arrival_under_panes]).
var _arrival_fade: Tween
var _arrival_away := false
var _dragging := false
## W and D pressed while the hero's pane was open: the pane's, not looked
## with until let go ([method _look_with_keys]).
var _pane_letters: Array[int] = []
## THE WALKING KEYS PRESSED on the world and still held, the newest last
## ([method _press_walk]): only a press the free world heard walks — a key
## held as a pane opens is forgotten ([method _disarm_keys]), so held on as
## it closes it walks no one until pressed again.
var _walk_keys: Array[int] = []
var _pressed_at := Vector2.ZERO
var _dragged := false
## A walking key pressed while the button was down: the view went back to
## the hero, so the press let go clicks no tile it was not aimed at.
var _press_spent := false
## THE CREATURE THE HERO GOES FOR (its slot; -1 for none): a click on it
## ([method engage]) walks to it, the way found again as it moves, until
## they meet ([method WorldCreatures.bumps]) or another walk is chosen.
var _chase := -1
## Where the eased zoom goes ([method zoom_step]); 0 when it stands.
var _zoom_goal := 0.0
var _leaving := false
var _tick_left := 0.0
var _pointer := -1
## The view the place under the pointer was last looked for in: camera and
## zoom ([method _point_again]).
var _pointed := Vector3.INF
## Where the pointer was last seen, on this screen ([method _input]): the
## mouse's, a pad's or a finger's events alike; INF before the first.
var _pointer_seen := Vector2.INF
## THE EDGE ([method _look_at_edges]): how long the pointer has rested in
## the band; whether the last pointer seen was a real mouse that moved
## since the last walk began (a finger's tap or a controller's pointer
## leaves the pointer where it was, and so does a click that walks);
## whether the pointer is out of the window, and the window out of focus.
var _edge_rest := 0.0
var _edge_mouse := false
var _edge_out := false
var _edge_unfocused := false
## THE WAY BACK ([method glide_home]): where the glide set out from (INF
## while there is none), how far along it is (0 to 1), and the camera it
## set last: anything else moving the view (a look, an arrival, a
## meeting, a leap) ends it.
var _home_from := Vector2.INF
var _home_t := 0.0
var _home_at := Vector2.INF
## The saved adventures, open over the world from the options.
var _load_screen: LoadAdventureScreen
## The deck builder, open over the world ([AdventureBuilder]); and whether
## a town's Edit deck/Sell cards opened it, so Done comes back to the town.
var _builder: AdventureBuilder
var _deck_from_town := false
## The world's sounds ([WorldSoundscape]).
var soundscape: WorldSoundscape
## The place visited, its pane over the world ([VisitPane], a lair's
## [LairPane]), its tile, its card shop ([CardShopPane]) and the card trader
## ([CardTradePane]: a town's trade, the Nomad's Bazaar, the Diamond Mine).
var _visit: VisitPane
var _visit_tile := Vector2i(-1, -1)
## The place stood on opened again, not walked into ([method walk_to_tile]).
var _again := false
## THE PLACE ARRIVED AT, while the hero still stands on its tile (the entry
## latch, [method walk_to_tile]): set by an arrival ([method visit]),
## forgotten the moment the hero stands anywhere else ([method _process]) or
## the town is freed. (−1, −1) for none. Kept on the adventure as it changes
## ([member AdventurePlayer.entered_tile]), so it is saved, and taken back
## from it as an adventure is shown ([method show_player]): a Resume, a
## Load or the window closed inside a town made the next click on it a new
## arrival — a second "Visited", the quest offer drawn again on the dice
## the save had moved on (the bug campaign c12, h1-1, h1-2).
var _entered_tile := Vector2i(-1, -1):
	set(tile):
		_entered_tile = tile
		if player != null:
			player.entered_tile = tile
var _shop: CardShopPane
var _trade: CardTradePane
## A list of cards over a pane — a creature's deck, the copy's pick
## ([CardListPane]) — and the World Magic seller as a town is left
## ([WorldMagicPane]).
var _card_list: CardListPane
## The card a card quest asks for, chosen by the hero over the town's pane
## ([QuestCardPane], [method open_quest_card]).
var _quest_card: QuestCardPane
## The card drawn at random shown as it is given ([QuestCardReel], [method
## give_random_quest_card]).
var _quest_reel: QuestCardReel
var _magic_seller: WorldMagicPane
var _city_list: CityListPane
## The dungeon and castle clues (F4), over the world ([CluesPane]).
var _clues: CluesPane
var _save_slots: SaveSlotsPane
var _quick_notice: Label
var _quick_notice_timer: Timer
## The question asked when the adventure could not be saved as the hero
## leaves the world ([UnsavedAsk]), and "Ready to Quit?" ([QuitAsk]).
var _unsaved: UnsavedAsk
var _quit_ask: QuitAsk
## A CASTLE'S OR A DUNGEON'S BOARD over the world (part C's; [method
## _enter_board]) while the hero is inside — it holds the world, and no
## save is made while it is up, as 1997 saved nothing on the board.
var _board: Control
## The duel's full-screen card reader, for a card right-clicked in a pane
## ([method read_card]).
var reader: FullscreenCard
## A creature's meeting, its pane over the world ([method meet_creature]);
## whether the tick that met it waits for its end (the clock moves on as the
## meeting ends, as 1997's did after its modal meeting); whether a duel's
## screen covers the world ([method hold_for_duel]).
var _meeting: Control
var _tick_held := false
var _duel_held := false
## The news flash shown ([NewsFlashPane]), the news still to show after it,
## and whether the step that brought the news reached the walk's place (the
## place is visited once the news is read).
var _news: NewsFlashPane
var _news_queue: Array[Dictionary] = []
var _news_reached := false
## The adventure's end shown ([AdventureEndScreen]); and whether it is lost
## — from the moment it is, nothing is saved and the world never runs again.
var _end: AdventureEndScreen
var _lost := false
## Whether the world leaves for the title once no pane holds it ([method
## leave_after_panes]).
var _leave_after := false
## INSIDE A TOWN ([method town_on_top]): what was opened over the town's
## pane from inside it — `map` (the town hidden under the map), `hero` (the
## hero's pane over it) — or ""; and where the town's pane stood among the
## screen's children before it stepped aside.
var _town_aside := ""
var _aside_at := -1


## THE ADVENTURE NOT SAVED: asked before the hero leaves the world when its
## save could not be written — Stay, or Leave without saving; Escape stays.
class UnsavedAsk extends PanelContainer:
	## [param leave] true for Leave without saving, false for Stay.
	signal answered(leave: bool)

	## The words over the choices.
	var words := ""
	## The size factor (the panel's big buttons, [constant WorldHud.BIG]).
	var k := 1.0
	var _choices: HBoxContainer

	func _ready() -> void:
		name = "UnsavedAsk"
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_stylebox_override("panel", PaneStyle.glass(16.0))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", int(10 * k))
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(column)
		column.add_child(PaneStyle.title("Not saved", int(24 * k)))
		column.add_child(PaneStyle.wrapped(words, int(16 * k), 400.0 * k))
		var choices := HBoxContainer.new()
		_choices = choices
		choices.alignment = BoxContainer.ALIGNMENT_CENTER
		choices.add_theme_constant_override("separation", int(10 * k))
		choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stay := PaneStyle.button("Stay", "Stay", k)
		stay.pressed.connect(func() -> void: answered.emit(false))
		choices.add_child(stay)
		var go := PaneStyle.button("Leave without saving", "LeaveUnsaved", k)
		go.pressed.connect(func() -> void: answered.emit(true))
		choices.add_child(go)
		column.add_child(choices)

	func _input(event: InputEvent) -> void:
		VisitPane.drop_letter(_choices, event)

	func _unhandled_input(input: InputEvent) -> void:
		if input.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			answered.emit(false)
		elif VisitPane.letter_choice(self, _choices, input):
			# A choice by its first letter (S, L), Enter takes it (C-5).
			get_viewport().set_input_as_handled()


## READY TO QUIT? — 1997's `@SHUTDOWN` ("Ready to Quit?\n No.\n Yes.\n",
## adventure_input.c 311–324), asked when Escape or Q finds nothing open:
## "No." stays, "Yes." leaves; Escape, or N, stays and Y leaves — the
## choices answer to their first letter, as 1997's text menus' did
## (`RunTextMenuAt`, adventure_ui.c 436–461, moved to the choice; ours
## takes it, the owner's ruling C-5). [ours, the owner (2026-10-27): "upon
## esc key not just question to quit but also offer save/load in the same
## popup!"] Under the question Save (S) and Load (L), as 1997's right-click
## "Will you ..." menu held them beside Quit.
class QuitAsk extends PanelContainer:
	## [param leave] true for "Yes.", false for "No.".
	signal answered(leave: bool)
	## Save or Load chosen instead: [param what] "save" or "load".
	signal chose(what: String)

	## `@SHUTDOWN`'s question.
	const WORDS := "Ready to Quit?"

	## The size factor (the panel's big buttons, [constant WorldHud.BIG]).
	var k := 1.0

	func _ready() -> void:
		name = "QuitAsk"
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_stylebox_override("panel", PaneStyle.glass(16.0))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", int(12 * k))
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(column)
		var title := PaneStyle.title(WORDS, int(24 * k))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		var choices := HBoxContainer.new()
		choices.alignment = BoxContainer.ALIGNMENT_CENTER
		choices.add_theme_constant_override("separation", int(10 * k))
		choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stay := PaneStyle.button("No.", "QuitNo", k)
		stay.pressed.connect(func() -> void: answered.emit(false))
		choices.add_child(stay)
		var go := PaneStyle.button("Yes.", "QuitYes", k)
		go.pressed.connect(func() -> void: answered.emit(true))
		choices.add_child(go)
		column.add_child(choices)
		var line := HSeparator.new()
		line.add_theme_stylebox_override("separator", _rule())
		column.add_child(line)
		var saves := HBoxContainer.new()
		saves.name = "QuitSaves"
		saves.alignment = BoxContainer.ALIGNMENT_CENTER
		saves.add_theme_constant_override("separation", int(10 * k))
		saves.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var save := PaneStyle.button("Save", "QuitSave", k)
		save.pressed.connect(func() -> void: chose.emit("save"))
		saves.add_child(save)
		var load_one := PaneStyle.button("Load", "QuitLoad", k)
		load_one.pressed.connect(func() -> void: chose.emit("load"))
		saves.add_child(load_one)
		column.add_child(saves)

	## A thin gold line between the question and the saves.
	static func _rule() -> StyleBoxLine:
		var rule := StyleBoxLine.new()
		rule.color = Color(PaneStyle.GOLD, 0.35)
		rule.thickness = 1
		return rule

	func _unhandled_input(input: InputEvent) -> void:
		if input.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			answered.emit(false)
			return
		var key := input as InputEventKey
		if key == null or not key.pressed or key.echo or key.ctrl_pressed:
			return
		if key.keycode == KEY_N or key.keycode == KEY_Y:
			get_viewport().set_input_as_handled()
			answered.emit(key.keycode == KEY_Y)
		elif key.keycode == KEY_S or key.keycode == KEY_L:
			get_viewport().set_input_as_handled()
			chose.emit("save" if key.keycode == KEY_S else "load")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_refit_trade)
	if world == null and not record.is_empty():
		world = AdventureSetup.make_world(record)
	view = WorldView.new()
	view.name = "View"
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	# Over the land and its figures, under the guide arrows and the panel.
	paths = WorldPath.new()
	paths.name = "Paths"
	paths.view = view
	paths.wanted = WorldHud.path_arrows_wanted()
	paths.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paths)
	guides = WorldGuides.new()
	guides.name = "Guides"
	guides.view = view
	guides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(guides)
	_map = WorldMap.new()
	_map.name = "Map"
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.visible = false
	_map.closed.connect(func() -> void:
		if _map.visible:
			toggle_map())
	_map.city_info_pressed.connect(func() -> void:
		var list := show_city_list()
		if list != null:
			list.done.connect(func() -> void: _map.show_mode(WorldMap.Mode.MAIN)))
	add_child(_map)
	_make_hud()
	_make_shield()
	reader = FullscreenCard.new()
	reader.name = "CardReader"
	add_child(reader)
	_arrival = Label.new()
	_arrival.name = "Arrival"
	_arrival.text = arrival
	_arrival.visible = arrival != ""
	_arrival.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrival.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_arrival.position.y = 200
	_arrival.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_arrival.add_theme_font_size_override("font_size", 18)
	_arrival.add_theme_color_override("font_color", Color8(232, 190, 110))
	_arrival.add_theme_color_override("font_outline_color", Color8(30, 8, 6))
	_arrival.add_theme_constant_override("outline_size", 4)
	_arrival.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arrival)
	# Under the panel (part C stage C3, h4-2): the hero's pane (F5), the
	# keys, the quest pane and the small map, opened in its first seconds,
	# cover the words instead of lying under them.
	move_child(_arrival, hud.get_index())
	if arrival != "" and is_inside_tree():
		_arrival_fade = create_tween()
		_arrival_fade.tween_interval(ARRIVAL_SECONDS)
		_arrival_fade.tween_property(_arrival, "modulate:a", 0.0, 1.5)
	if player == null and world != null:
		player = AdventurePlayer.begin(record, world)
	if player != null:
		show_player(player)
		# Part C: an adventure taken up again at its end, at Arzakon's door
		# or at his question opens there ([method AdventureFinale.after_load]);
		# else a new adventure's world comes into view block by block, as
		# 1997's did ([RevealDissolve]).
		# IRONMAN: a duel left unfinished is settled as lost first
		# ([IronmanDuels]) — it may end the adventure.
		Ironman.duel_held = false
		if is_inside_tree():
			IronmanDuels.settle(self, player)
		# An Ironman win taken up again — its question, pick or a castle's
		# picks reopened ([method reopen_meeting], [method reopen_castle_win])
		# — comes before the finale: the fifth wizard's picks end in it.
		var finale_took := is_inside_tree() and not _lost and not meeting() and not on_board() \
				and AdventureFinale.after_load(self, player)
		if not finale_took and player.monster_timer == 0 and is_inside_tree():
			_reveal(null)
	if is_inside_tree():
		var packs := get_node_or_null(^"/root/CardPacks")
		if packs != null:
			packs.connect(&"changed", _expansion_packs_changed)
			packs.connect(&"rescanned", _expansion_packs_changed)
		get_tree().create_timer(WARM_AFTER).timeout.connect(_warm_the_builder)
		get_tree().create_timer(WARM_AFTER).timeout.connect(_warm_the_duels)
		get_tree().create_timer(WARM_PANES_AFTER).timeout.connect(_warm_the_panes)


## Rebuild cached places after a pack toggle or removal on Rescan. Keep saved
## maps intact; only the mainland's optional entry disappears.
func _expansion_packs_changed(_id: String = "", _enabled := false) -> void:
	if player == null or world == null:
		return
	AdventureExpansions.initialize(player)
	world.appearance_revision += 1
	world.appearance_changed.emit()
	if AdventureRegions.mainland(player) and _alive(_visit) \
			and (_visit.place.get("departure", false) or (_visit.place.has("expansion") and not AdventureExpansions.enabled(_visit.place["expansion"]))):
		_visit.queue_free()
		_visit = null
		_visit_tile = Vector2i(-1, -1)
		_sync_rest()
	hud.hide_place()
	_pointed = Vector3.INF
	_point_again()


## THE ARRIVAL'S WORDS PUT AWAY as the panel opens a pane of its own over
## them — the hero's (F5, F6), the keys, the options — in their first
## seconds (part C stage C3, h4-2): under the panel's glass they still
## showed through. Gone in a quarter of a second, for good.
func _arrival_under_panes() -> void:
	if _arrival_away or _arrival == null or not _arrival.visible or hud == null:
		return
	if not (hud.hero_shown() or hud.help_shown() or hud.options_shown()):
		return
	_arrival_away = true
	if _arrival_fade != null and _arrival_fade.is_valid():
		_arrival_fade.kill()
	_arrival_fade = create_tween()
	_arrival_fade.tween_property(_arrival, "modulate:a", 0.0, 0.25)


## THE DECK BUILDER'S PICTURES WARMED [QoL] (the owner, 2026-10-23: the
## first F1 of a session, "can we do something in the background before
## user even comes to f1 - in parallel?"). A second after the world opens,
## the hero's cards — the deck in use first — are decoded on a worker
## thread ([CardArtWarmer]), so the first spellbook or Edit deck of a
## session opens as quickly as the later ones.
func _warm_the_builder() -> void:
	if not is_inside_tree() or player == null:
		return
	CardArtWarmer.warm(self, _cards_to_warm())


## THE DUELS' PICTURES WARMED [QoL] (the smoothness pass, 0.50.66): a
## second after the world opens, every adventure duel's table — a meeting's,
## a lair's, a ruled town's, a dungeon room's, the finale's — is decoded and
## made in the background ([method WorldDuels.warm_for]), so the first duel
## opens as quickly as the later ones.
func _warm_the_duels() -> void:
	if is_inside_tree() and player != null:
		WorldDuels.warm_for(self, player)


## THE PANES' PICTURES WARMED [QoL] (the smoothness pass, 0.50.66): two
## seconds after the world opens, what the first hero's pane (F5), Wizards
## tab (F6) and map (M) of a session would read and make on the thread that
## draws — 38, 48 and 11 ms with the 1997 skin, 61, 129 and 31 with the 2x
## skin — is decoded and made on worker threads instead: the pictures they
## draw as they are ([constant PANE_PICTURES], [SkinWarmer]) and the ones
## they make of the skin's ([PaneWarmer]: the hall's bled pictures for the
## wizards as they stand now, the castles' trims, the map's cuts). Their
## memory, held from then even if no pane opens: about 12 MB of textures
## with the 1997 skin (the plain pictures 8.8 MB, the hero's frame 3.1 of
## it; the hall's 3.1), about 48 MB with the 2x skin — what the first
## openings would hold anyway.
func _warm_the_panes() -> void:
	if not is_inside_tree() or player == null:
		return
	SkinWarmer.warm(self, PANE_PICTURES, PANE_SOUNDS)
	var trims: Array[Array] = []
	for ref in HeroStats.castle_frames():
		trims.append([ref[0], ref[1], view.art.frame_rect(String(ref[0]), int(ref[1]))])
	var sprites: Array[Array] = []
	for place in WorldMap.sprite_places():
		sprites.append(["map_buttons", place])
	PaneWarmer.warm(self, WizardsPicture.pictures_for(WorldStatus.wizard_rows(player)), trims, sprites)


## The hero's cards as the builder first shows them: the deck in use, then
## the others by name, the order of the cards along its bottom (the bug
## pass after the campaign, r1-2: in the order they were won, a long
## adventure warmed cards the first page never shows).
func _cards_to_warm() -> Array[String]:
	var in_use: Array[String] = []
	var others: Array[String] = []
	# The names listed looked up, not searched for (smoothadv 3: 20-30 ms
	# with 3,000 names in an Array's walk).
	var listed := {}
	for entry in player.cards:
		var card_name := String(entry.get("card", ""))
		if (entry.get("decks", []) as Array).has(player.current_deck):
			in_use.append(card_name)
		elif not listed.has(card_name):
			listed[card_name] = true
			others.append(card_name)
	others.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	in_use.append_array(others)
	return in_use


## The floating panel ([WorldHud]) and what its parts do. Each part's
## handler refuses while a pane holds the screen (ruling A).
func _make_hud() -> void:
	hud = WorldHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.map_pressed.connect(_map_button)
	hud.city_list_pressed.connect(func() -> void: show_city_list())
	hud.journal_map_pressed.connect(walk_journal)
	# The task the guides point at, written by the worker (smoothadv 4: a
	# whole save on the click, 5-20 ms with a big bag).
	hud.task_selected.connect(func() -> void:
		_show_hero()
		autosave_later())
	hud.hero_pressed.connect(_hero_button)
	hud.deck_pressed.connect(func() -> void: open_spellbook())
	hud.save_pressed.connect(save_now)
	hud.load_pressed.connect(open_load)
	hud.exit_pressed.connect(exit_game)
	hud.menu_pressed.connect(return_to_menu)
	hud.clues_pressed.connect(show_clues)
	hud.cast_pressed.connect(func(key: int) -> void: cast(key))
	hud.walk_requested.connect(func(tile: Vector2i) -> void: walk_to_tile(tile))
	hud.hovered.connect(func() -> void:
		_wear(WorldCursors.Kind.ARROW)
		hud.hide_place()
		paths.hover(Vector2i(-1, -1)))
	hud.paths_switched.connect(func() -> void: paths.wanted = WorldHud.path_arrows_wanted())
	hud.big_switched.connect(rebuild_hud, CONNECT_DEFERRED)
	hud.names_switched.connect(func() -> void:
		if player != null:
			_show_hero())


## THE SHIELD (ruling A): a clear sheet over the world, the map and the
## panel — just above the panel, so under every pane and the card reader —
## that takes each click and hover meant for what
## lies beneath while it is up ([method _sync_rest]). Under it the pointer
## is the gold arrow. Inside a town the panel's Map and Hero buttons show
## through it ([method _shield_hole]).
func _make_shield() -> void:
	var shield := PaneShield.new()
	shield.hole = _shield_hole
	_shield = shield
	_shield.name = "PaneShield"
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_shield.visible = false
	_shield.mouse_entered.connect(func() -> void: _wear(WorldCursors.Kind.ARROW))
	add_child(_shield)


## THE SHIELD'S HOLE: [member hole] says, for a point of the shield's own,
## whether the pointer there goes through to what lies under it.
class PaneShield extends Control:
	var hole: Callable

	func _has_point(point: Vector2) -> bool:
		return not (hole.is_valid() and bool(hole.call(point)))


## THE MAP AND HERO BUTTONS INSIDE A TOWN (issue #26, "Cannot view map
## from town", 2026-12-08: *"When I'm in town, clicking on the world map on
## the top bar does nothing"*; the Hero button too, the owner's yes the same
## day): while a town's own pane is on top ([method town_on_top]) the shield
## lets the panel's Map or Hero button, under [param point], take its click
## ([method _map_button], [method _hero_button]) — the rest of the panel
## still rests under the shield. [1997] The town's frame icons opened the
## map and the stats over it too (`OpenTownWorldMap`,
## `OpenTownAdventureStats`, visitLocation.c 1038–1079).
## AND THE ROW'S TWO RED ARROWS (issue #32, a fold phone, 2026-12-28: *"When
## in a town, the panel … becomes unresponsive"*): with Big buttons on a
## near-square screen the row is wider than the panel, Map and Hero lie past
## its right end, and the arrows that bring them in were under the shield —
## nothing on the panel answered. They only scroll the row ([method
## WorldHud.arrow_at]).
func _shield_hole(point: Vector2) -> bool:
	if hud == null or not town_on_top():
		return false
	var at := _shield.get_global_transform() * point
	if hud.arrow_at(at):
		return true
	for key in ["Map", "Hero"]:
		var button := hud.buttons.get(key) as Control
		if button != null and button.is_visible_in_tree() and button.get_global_rect().has_point(at) \
				and hud.row_scroll().get_global_rect().has_point(at):
			return true
	return false


## A TOWN'S PANE BESIDE THE PANEL, NEVER OVER IT, with Big buttons (issue
## #32): on a 1280 × 800 screen the pane stood 768 high over the panel's
## middle, and the Map button — scrolled in by the row's arrow — lay under
## it. Its picture gives way ([member VisitPane.clear]) and the pane stands
## in the middle of what the panel leaves. At the usual size the panel's
## buttons are all right of the pane, and it stands as it did.
func _panel_room(pane: VisitPane) -> float:
	if not hud.big or not String(pane.place.get("kind", "")) in VisitPane.KINDS:
		return 0.0
	return maxf(0.0, hud.bar_height() - VisitPane.ROOM_MARGIN / 2.0)


func _stand_clear(pane: VisitPane) -> void:
	if pane.clear <= 0.0 or size.y <= 0.0:
		return
	var middle := 0.5 + (-0.5 if hud.bar_at_bottom else 0.5) * pane.clear / size.y
	pane.set_anchor(SIDE_TOP, middle, true)
	pane.set_anchor(SIDE_BOTTOM, middle, true)


## THE PANEL'S MAP BUTTON (the frame's scroll): the map — over a town's own
## pane as M does there ([method map_in_town]), its click heard as the
## panel's buttons click on the world; else [method toggle_map], which a
## pane holding the screen refuses (ruling A).
func _map_button() -> void:
	if town_on_top():
		WorldSoundscape.play_from(self, "sfx_click")
		map_in_town()
		return
	toggle_map()


## THE PANEL'S HERO BUTTON (the frame's faces): the hero's pane — over a
## town's own pane as F5 does there ([method hero_in_town]), and again with
## it open there it closes, the town back as F5 brings it; else [method
## toggle_hero], which a pane holding the screen refuses (ruling A).
func _hero_button() -> void:
	if town_on_top():
		WorldSoundscape.play_from(self, "sfx_click")
		hero_in_town()
		return
	if _town_aside == "hero":
		hud.close_panels()
		_town_back()
		return
	toggle_hero()


## THE PANEL MADE AGAIN, at the size the options now ask (big buttons),
## where the old one stood among the screen's layers.
func rebuild_hud() -> void:
	var at := hud.get_index()
	var old := hud
	old.name = "OldHud"
	_make_hud()
	move_child(hud, at)
	old.queue_free()
	if player != null:
		hud.show_player(player)
		_show_hero()
	_sync_rest()


## Show [param adventure]: its world, the hero where they stand.
func show_player(adventure: AdventurePlayer) -> void:
	# Another adventure shown (a load): the one before is written first.
	AdventurePlayer.finish_saves()
	player = adventure
	AdventureExpansions.initialize(player)
	world = player.world
	# The entry latch as the adventure kept it (c12, h1-1): only for the tile
	# the hero stands on.
	_entered_tile = player.entered_tile if player.entered_tile == player.tile() else Vector2i(-1, -1)
	walk = HeroWalk.new(player)
	paths.walk = walk
	view.world = world
	view.hero_walker = player.walker
	view.hero_sheet = HeroColors.dressed(view.art, player.walker, player.figure_colors)
	world.explore_around(player.tile())
	_map.world = world
	if soundscape == null:
		soundscape = WorldSoundscape.new()
		add_child(soundscape)
	soundscape.player = player
	hud.show_player(player)
	_show_hero()
	view.camera = view.hero
	view.queue_redraw()
	# The land's own world track, or the title's tune again on the mainland.
	WorldDuels.region_music(self)
	_warm_the_plugins()
	_say_mainland_note()


## THE PLUGINS' PICTURES WARMED (the review of 2026-11-21): the land the
## hero walks, when it is a plugin's, and every sites plugin switched on in
## this campaign — their panes' pictures and their markers decoded on a
## worker thread ([method AdventurePlugins.warm]) rather than as the first
## pane opens or the first marker is drawn. A land the hero has not sailed
## to is not warmed: its harbor's one small sprite is read as it is drawn.
func _warm_the_plugins() -> void:
	if player == null or world == null:
		return
	var ids: Array[String] = AdventureSites.on_ids(player)
	var land := AdventureRegions.id(world)
	if land != AdventureRegions.MAINLAND and not land in ids:
		ids.append(land)
	for id in ids:
		AdventurePlugins.warm(id)


## [QoL] Whether this launch has said [method AdventureExpansions.mainland_note]
## yet: once a launch, not once a campaign — a later launch with the plugin
## still missing needs the words as much (the owner's ruling of 2026-11-03).
static var mainland_note_said := false

## WHY A TICKED LAND'S SHIPS DO NOT SAIL, said once a launch on the mainland
## (the owner's ruling of 2026-11-03, for the retired flag; the lead's of
## 2026-11-10 for plugins): its plugin missing or refused, or a card pack it
## needs off — its anchorage is gone, and nothing said why. Under the
## arrival's words while they show (a save taken up again), else as a
## notice (a hero sailed home).
func _say_mainland_note() -> void:
	if mainland_note_said or player == null or hud == null:
		return
	var note := AdventureExpansions.mainland_note(player)
	if note == "":
		return
	mainland_note_said = true
	if _arrival != null and _arrival.visible and _arrival.text != "" and _arrival.modulate.a > 0.0:
		_arrival.text += "\n" + note
	else:
		hud.say(note)


## The world's own adventure, begun from [param shown] (the screen's
## [member record]); for a world shown without a save.
func show_world(shown: ShandalarWorld) -> void:
	show_player(AdventurePlayer.begin(record, shown))


## The hero as they now stand shown: the view, the small map, the guides,
## the panel — [param ticked] when the world's clock moved them, which is
## all that changed (the panel need not walk the bag again: [method
## WorldHud.refresh]).
func _show_hero(ticked := false) -> void:
	_hover_ticks = _hover_ticks + 1 if ticked else HOVER_TICKS
	if _hover_ticks >= HOVER_TICKS or player.tile() != _hover_hero:
		# The place under the pointer is asked for anew ([method _place_hovered]).
		_hover_ticks = 0
		_hover_hero = player.tile()
		_hover_stamp += 1
	view.hero = Vector2(player.position)
	view.lairs = WorldLairs.seen(player)
	var known := WorldClues.on_world(world)
	view.dungeons = known
	# Arzakon's portal, open or petrified (part C, 2026-10-28) [ours].
	view.portal = {} if not AdventureRegions.mainland(player) else player.portal
	view.creatures = WorldCreatures.seen(player)
	# The creatures' names over them, with the options' switch on (the
	# owner's ruling of 2026-10-28 on the unused 1997 features, §5).
	view.creature_names = WorldCreatures.map_names(player) if WorldHud.creature_names_wanted() else {}
	view.hero_facing = player.facing
	view.hero_step = player.step
	_map.hero_tile = player.tile()
	_map.player = player
	var calling := WorldStatus.targets(player)
	# One look for the small map, not one for each thing it shows (the
	# smoothness pass, 0.50.66).
	hud.minimap.show_hero(world, Vector2(player.position), calling, known)
	var guided: Array[Dictionary] = []
	# The goals are discovered and archived even with the Tasks tab closed
	# and the guides off; with them on, the guides' own look does it ([method
	# AdventureTasks.guide]) — one look a tick, not three.
	if WorldHud.guides_wanted():
		guided = AdventureTasks.guide(player, calling)
	else:
		AdventureTasks.rows(player)
	guides.targets = guided
	guides.bar_at_bottom = hud.bar_at_bottom
	var covered: Array[Rect2] = []
	for pane in [hud.minimap, hud.quest_pane()]:
		if pane != null and (pane as Control).visible:
			covered.append((pane as Control).get_global_rect())
	guides.avoid = covered
	guides.visible = not guides.targets.is_empty()
	hud.refresh(ticked)


# ------------------------------------------------------- the panes' hold --

## Whether a pane holds the screen (ruling A): a place's pane or one over
## it ([method visiting]), the deck builder, the saved adventures, a
## creature's meeting and its duel, a news flash, a castle's or a dungeon's
## board — and, for good, the adventure lost ([method show_end]).
func modal() -> bool:
	return visiting() or building() or loading() or meeting() or _duel_held or news_shown() or on_board() \
		or _lost


## Whether the world waits: a pane holds the screen, or the map is up
## (ruling B), or a town stepped aside for what was opened over it.
func _world_waits() -> bool:
	return modal() or _map.visible or _town_aside != ""


## THE PANEL AND THE SHIELD AS THE PANES STAND: the panel rests while a pane
## holds the screen ([method WorldHud.rest]); the shield is up as long, and
## [constant AFTER_PANE_MS] after the last one closed — but under the hero's
## pane opened inside a town, and not for the town stepping aside. A town
## whose map or hero's pane has closed is back ([method _town_back]). Run
## before every input event ([method _input]), every frame, and as a pane
## opens or closes — so a click never meets the panel or the world in
## between.
func _sync_rest() -> void:
	if hud == null or _shield == null:
		return
	var noted := ""
	var staked := false
	if player != null and player.deck_note != "":
		# What [DeckRescue] did to the deck in use, said once.
		noted = player.deck_note
		player.deck_note = ""
	if _stakes_due and player != null and not modal():
		# The handicaps' last stakes ([method _stake_words]), looked at as
		# the world comes back and once as it opens.
		_stakes_due = false
		var stakes := _stake_words()
		staked = stakes != ""
		noted = ("%s %s" % [noted, stakes]).strip_edges()
	if staked:
		# After what was said in the same moment, never in its place
		# (smoothadv 2: Ironman's loss line on load, the deck's count).
		hud.say_after(noted)
	elif noted != "":
		hud.say(noted)
	if (_town_aside == "hero" and not hud.hero_shown()) or (_town_aside == "map" and not _map.visible):
		# What was opened over the town closed, however it was closed.
		_town_back()
		return
	var held := modal()
	if hud.resting and not held and _town_aside == "":
		_shield_until = Time.get_ticks_msec() + AFTER_PANE_MS
		_stakes_due = true
	hud.rest(held)
	# The hero's pane over a town takes its clicks: the shield down, the
	# town still and deaf under it ([method hero_in_town]).
	var up := (held and _town_aside != "hero") or Time.get_ticks_msec() < _shield_until
	if _shield.visible != up:
		_shield.visible = up


## A PANE NOW HOLDS THE SCREEN: the gold arrow worn, no drag left armed, and
## the panel at rest — its panes closed, its tips and the place's name gone
## — under the shield.
func _hold() -> void:
	_wear(WorldCursors.Kind.ARROW)
	_dragging = false
	_sync_rest()


## Every input event is met by the panes' hold as it now stands, before any
## control hears it; inside a town its keys are taken first ([method
## _town_key]); a W or D pressed while the hero's pane is open is the
## pane's until it is let go ([method _look_with_keys]); a pointer's event
## says where the pointer is ([member _pointer_seen]).
func _input(event: InputEvent) -> void:
	if _debug_port_pressed(event):
		get_viewport().set_input_as_handled()
		return
	_sync_rest()
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and _pad_in_pane(pad):
		# A controller's button over a town or a pane ([method _pad_in_pane]).
		get_viewport().set_input_as_handled()
		return
	var mouse := event as InputEventMouse
	if mouse != null:
		_pointer_seen = (make_input_local(mouse) as InputEventMouse).position
		_edge_seen(mouse)
		if _beside_the_hero(mouse):
			get_viewport().set_input_as_handled()
			return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and _town_key(key):
		# Inside a town: its keys before the town's pane hears them.
		get_viewport().set_input_as_handled()
		return
	if key != null and key.pressed and not key.echo and hud != null and hud.hero_shown() \
			and key.keycode in [KEY_W, KEY_D] and not key.keycode in _pane_letters:
		_pane_letters.append(key.keycode)


## A CLICK BESIDE THE HERO'S PANE OPENED OVER A TOWN closes it, the town
## back (issue #32: on the world a click beside it closes it too, [method
## _gui_input]; a finger has no F5 nor Escape). [param mouse] pressed on the
## town's pane or the world's ground; the panel, the pane itself and
## whatever else is open take their own. True when it was taken.
func _beside_the_hero(mouse: InputEventMouse) -> bool:
	var button := mouse as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT \
			or _town_aside != "hero" or not _alive(_visit):
		return false
	var under := get_viewport().gui_get_hovered_control()
	if under == null or not (under == self or under == view or under == _visit or _visit.is_ancestor_of(under)):
		return false
	hud.close_panels()
	_town_back()
	return true


# ------------------------------------------------------------ the saves --

## SAVE (the options' Save): Quickslot and the ten named slots over the world
## ([SaveSlotsPane]); a slot clicked and named is saved into. Not while a
## pane holds the screen (ruling A).
func save_now() -> SaveSlotsPane:
	if _alive(_save_slots):
		return _save_slots
	if player == null or modal():
		return null
	return _open_slots()


## Quickslot and the ten named slots opened over what is on the screen.
func _open_slots() -> SaveSlotsPane:
	# The slots are read as they stand: every save handed over is written.
	AdventurePlayer.finish_saves()
	var slots := SaveSlotsPane.new()
	slots.player = player
	slots.k = WorldHud.BIG if hud.big else 1.0
	_save_slots = slots
	add_child(slots)
	PaneStyle.centre(slots)
	slots.saved.connect(func(_path: String) -> void: hud.say("Saved."))
	slots.done.connect(_close_pane.bind(slots), CLOSING)
	_hold()
	return slots


## The adventure saved into slot [param slot] (1–10) by [param slot_name]:
## the path written, or "".
func save_into_slot(slot: int, slot_name: String) -> String:
	if Ironman.on(player):
		hud.say(IRONMAN_ONE_SAVE)
		return ""
	var path := SaveSlots.save_into(player, slot, slot_name) if player != null else ""
	hud.say("Saved." if path != "" else UNSAVED)
	return path


## Ctrl+S saves immediately to its own file on the road, map or town pane.
## Encounters, duels and other modal choices cannot be saved midway.
func quick_save() -> String:
	if player == null or player.adventure_id == "" or _lost or _leaving \
			or (modal() and not town_on_top()):
		return ""
	# IRONMAN: Ctrl+S writes the one save there is, the running one.
	if Ironman.on(player):
		var written := _write_autosave()
		_show_quicksave_notice(written != "", IRONMAN_SAVED if written != "" else UNSAVED)
		return written
	var path := _write_quicksave()
	_show_quicksave_notice(path != "")
	return path


func _write_quicksave() -> String:
	return SaveSlots.save_quick(player)


## [QoL] CTRL+L TAKES THE QUICKSLOT UP AT ONCE (a play-tester's report and
## the owner, 2026-11-05: *"ctrl-l should load from quicksave slot!"*),
## wherever Ctrl+S may save it: the road, the map, a town's own pane. The
## adventure as its last Ctrl+S left it replaces this one, as an
## emulator's quickload: what was done since is gone, and the autosave and
## the named slots stay as they are. With no Quickslot yet, or one that
## cannot be read, the notice says so and the hero stays where they are.
## L alone still opens the saved adventures ([method open_load]). True
## when the Quickslot's world is put up.
func quick_load() -> bool:
	if player == null or player.adventure_id == "" or _lost or _leaving \
			or (modal() and not town_on_top()):
		return false
	if Ironman.on(player):
		_show_quicksave_notice(false, IRONMAN_NO_LOAD)
		return false
	AdventurePlayer.finish_saves()
	var slot := SaveSlots.quickslot_of(player.adventure_id)
	if bool(slot["empty"]) or bool(slot["damaged"]):
		_show_quicksave_notice(false, NO_QUICKSLOT if bool(slot["empty"]) else QUICKSLOT_UNREAD)
		return false
	var refusal: Array[String] = []
	var screen := LoadAdventureScreen.open_save(String(slot["path"]), refusal)
	if screen == null:
		_show_quicksave_notice(false, refusal[0] if not refusal.is_empty() else QUICKSLOT_UNREAD)
		return false
	screen.ready.connect(func() -> void: screen._show_quicksave_notice(true, QUICKLOADED), CONNECT_ONE_SHOT)
	_leaving = true
	var tree := get_tree()
	tree.root.add_child(screen)
	if tree.current_scene == self:
		tree.current_scene = screen
	queue_free()
	return true


## A noninteractive popup over the map or town as well as the world HUD.
## Restarting its timer gives each new save two full seconds of confirmation.
## [param words] other than the save's own: Ctrl+L's ([method quick_load]).
func _show_quicksave_notice(success: bool, words := "") -> void:
	if _quick_notice == null:
		var layer := CanvasLayer.new()
		layer.name = "QuickSaveFeedback"
		layer.layer = 10
		add_child(layer)
		_quick_notice = PaneStyle.label("", 18, PaneStyle.QUICK_BLUE)
		_quick_notice.name = "QuickSaveNotice"
		_quick_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_quick_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layer.add_child(_quick_notice)
		# Wrapping is measured after the width is assigned. Shrink again when
		# that measurement arrives, rather than keeping the initial tall box.
		_quick_notice.minimum_size_changed.connect(_fit_quicksave_notice)
		_quick_notice_timer = Timer.new()
		_quick_notice_timer.one_shot = true
		_quick_notice_timer.ignore_time_scale = true
		_quick_notice_timer.timeout.connect(_quick_notice.hide)
		layer.add_child(_quick_notice_timer)
		get_viewport().size_changed.connect(_fit_quicksave_notice)
	var color := PaneStyle.QUICK_BLUE if success else PaneStyle.GOLD
	var face := PaneStyle.glass(10.0, 8)
	face.border_color = color
	face.bg_color = Color(0.025, 0.075, 0.15, 0.96) if success else PaneStyle.GLASS
	_quick_notice.add_theme_stylebox_override("normal", face)
	_quick_notice.add_theme_color_override("font_color", color)
	if words == "":
		words = "QUICKSAVED Adventurer!" if success else UNSAVED
	_quick_notice.text = words
	_quick_notice.show()
	_fit_quicksave_notice()
	_quick_notice_timer.start(2.0 if success else WorldHud.NOTICE_SECONDS)


func _fit_quicksave_notice() -> void:
	var area := get_viewport_rect().size
	_quick_notice.size = Vector2(minf(440.0, maxf(1.0, area.x - 24.0)), 0.0)
	_quick_notice.position = Vector2((area.x - _quick_notice.size.x) / 2.0, 72.0)


## THE AUTOSAVE as the hero leaves a place or the world (Exit game, Return
## to main menu, the window closed; 1997 wrote its slot 3 so): the path
## written, or "" — "" too for an adventure that is not saved (no id), and
## for one lost ([method show_end]: the saves stay as they were). A save
## that could not be written is said beside the panel.
func autosave() -> String:
	if player == null or player.adventure_id == "" or _lost:
		return ""
	var path := _write_autosave()
	if path == "":
		hud.say(UNSAVED)
	return path


## THE AUTOSAVE OF THE WORLD'S OWN MOMENTS, OFF THE FRAME — a meeting
## begun and ended, a lair entered and left, a place left, a board entered
## (the review of 2026-11-21: each froze the frame its pane opened or
## closed in). The adventure as it stands now is what is written ([method
## AdventurePlayer.save_later]), the same file and `.bak` as [method
## autosave]'s; a save that could not be written is said beside the panel
## when the worker has found it so. The saves keep their order, and all of
## them are written before any save is read, listed or written at once,
## before the world is left and before the game ends ([method
## AdventurePlayer.finish_saves]). Where no worker writes (headless, a
## browser) this is [method autosave].
func autosave_later() -> void:
	if player == null or player.adventure_id == "" or _lost:
		return
	if not AdventurePlayer.saves_off_frame():
		autosave()
		return
	player.autosave_later(func(path: String) -> void:
		if path == "" and hud != null and is_inside_tree():
			hud.say(UNSAVED))


## The autosave written ([method AdventurePlayer.autosave]); a seam, so a
## test can make it fail.
func _write_autosave() -> String:
	return player.autosave()


## LOAD (the options): the saved adventures over the world, which waits
## under them; Back comes back to it, Continue takes the one chosen up
## instead. Not while a pane holds the screen (ruling A).
func open_load() -> LoadAdventureScreen:
	if loading():
		return _load_screen
	if modal():
		return null
	# The saves are listed as they stand: every one handed over is written.
	AdventurePlayer.finish_saves()
	# IRONMAN: the running save written too, so another adventure taken up
	# from the list leaves this one as it stands — its only save. Off the
	# frame (smoothadv 1: 22-59 ms on the click with a big hero): the worker
	# writes it, and the Load screen lists the saves once it is written
	# ([method LoadAdventureScreen.refresh]); whatever reads a save or the
	# Hall meanwhile waits for it ([method AdventurePlayer.finish_saves]).
	if Ironman.on(player) and not _lost and not _leaving:
		# Not written, said as every world save says it — over the Load
		# screen, where it is seen (the robustness campaign of 2026-12-07,
		# R6: a failure was only a line in the log).
		player.autosave_later(func(path: String) -> void:
			if path == "" and is_inside_tree():
				_show_quicksave_notice(false, UNSAVED))
	_wear(-1)
	_dragging = false
	_load_screen = load("res://game/adventure/load_adventure_screen.tscn").instantiate()
	add_child(_load_screen)
	_cover_world(true)
	_load_screen.tree_exited.connect(func() -> void:
		if is_inside_tree():
			_cover_world(false)
			_sync_rest())
	_sync_rest()
	return _load_screen


## A screen over the whole world (the deck builder, the saves): the panel,
## its panes and the arrows rest under it, drawing nothing. Gone, they come
## back as the map allows: under the map they stay hidden (ruling B).
func _cover_world(covered: bool) -> void:
	hud.visible = not covered and not _map.visible
	guides.visible = not covered and not _map.visible and not guides.targets.is_empty()
	view.visible = not covered


func loading() -> bool:
	return _alive(_load_screen)


# --------------------------------------------------- leaving the world --

## EXIT GAME (the options): the adventure saved as it stands, then the
## game ends — as `Exit game` ends it from a duel. Not while a pane holds
## the screen (ruling A).
func exit_game() -> void:
	if modal():
		return
	_save_and_end()


## The adventure saved, then the game ended (the options' Exit game, the
## deck builder's own).
func _save_and_end() -> void:
	_saved_or_ask(_end_process)


## RETURN TO MAIN MENU (the options): the adventure saved as it stands,
## then the title screen. Not while a pane holds the screen (ruling A).
func return_to_menu() -> void:
	if modal():
		return
	leave()


## Ends the process; a seam so a test can count the exit instead.
func _end_process() -> void:
	AdventurePlayer.finish_saves()
	get_tree().quit()


## LEAVE THE WORLD for the title (Escape, Return to main menu): saved
## first, as Exit game does.
func leave() -> void:
	if _leaving:
		return
	_saved_or_ask(_go_to_title)


## THE WORLD LEFT WITHOUT A SAVE, for the title: a duel's "Return to main
## menu" ([WorldDuels], the owner's ruling 4) and the adventure's end
## ([method show_end]).
func leave_unsaved() -> void:
	_go_to_title()


## THE WORLD LEFT ONCE ITS PANES ARE DONE (a held duel's "Return to main
## menu" taken after the duel was over, [WorldDuels]): what the duel
## brought is shown first — its spoils, the town freed, a lair's end — then
## the adventure is saved and left for the title ([method leave]), as the
## world's own Return to main menu leaves; an adventure lost meanwhile ends
## at its own end screen instead.
func leave_after_panes() -> void:
	_leave_after = true


## Whether the world will leave once its panes are done ([method
## leave_after_panes]): a castle's or a dungeon's board reads it after its
## room duel, to end the visit rather than walk on (part C stage C3, h1-2).
func leaving_after_panes() -> bool:
	return _leave_after


## THE PENDING LEAVE CANCELLED ([method leave_after_panes]): the hero walks
## on after all — the won final battle's "Return to Shandalar" at the Hall
## (part C stage C3, h3-1).
func stay_after_panes() -> void:
	_leave_after = false


## The title screen, the world left as it is; a seam, so a test can count
## the leaving instead.
func _go_to_title() -> void:
	_leaving = true
	AdventurePlayer.finish_saves()
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://game/main.tscn")


## THE ADVENTURE SAVED BEFORE THE HERO LEAVES THE WORLD by [param go]: gone
## at once when it was written (or is not one that is saved); when it could
## not be, the player is told and asked first [ours] — Stay keeps them in
## the world, Leave without saving goes all the same ([UnsavedAsk]).
func _saved_or_ask(go: Callable) -> void:
	if player == null or player.adventure_id == "" or autosave() != "":
		go.call()
		return
	if _alive(_unsaved):
		return
	_unsaved = UnsavedAsk.new()
	_unsaved.words = UNSAVED + " Leave all the same, and lose what was done since it was last saved?"
	_unsaved.k = WorldHud.BIG if hud.big else 1.0
	add_child(_unsaved)
	PaneStyle.centre(_unsaved)
	var asked := _unsaved
	asked.answered.connect(func(leave_anyway: bool) -> void:
		if _alive(asked):
			asked.queue_free()
		_sync_rest()
		if leave_anyway:
			go.call(), CLOSING)
	_hold()


## The window's close button on the world: the adventure is saved before
## the game ends (the deck builder, open, answers it itself); a save that
## could not be written is said, for as long as the window stays.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# A computer deciding on its own thread in a duel over the world is
		# waited for, so what is closed out reads a still game ([ThinkGate]).
		ThinkGate.settle()
	# The edge looks only with the pointer in the window that has the focus
	# ([method _look_at_edges]).
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			_edge_out = true
		NOTIFICATION_WM_MOUSE_ENTER:
			_edge_out = false
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_edge_unfocused = true
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_edge_unfocused = false
	# Mid-meeting the save made as it began stands (the owner's ruling 4: as
	# 1997, quitting meets the creature again, nothing lost or won); so it
	# does mid-reward (a quest's card not yet picked: the quest is reported
	# again, as quitting 1997's browser left it), and a lost adventure saves
	# nothing ([method show_end]). Under a news flash too (the playtest of
	# part B, H2-4): the tick it holds is half taken — the hero's step, not
	# the creatures' — and a save then lost the news and skipped the rest of
	# the tick; the last save stands, and its dice bring the news again.
	# On a castle's or a dungeon's board neither: 1997 saved nothing there;
	# the last save stands, from before the hero went in.
	# A creature's duel that is over is no longer "mid-meeting": its result
	# stands, and is saved with the meeting's end ([method _close_out_meeting]).
	var closed := what == NOTIFICATION_WM_CLOSE_REQUEST and player != null \
			and (_close_out_meeting() or _close_out_lair() or _close_out_board())
	# Any duel held over the world that is already over — a plugin's, the
	# final battle on its End of Duel window, whatever the places above do
	# not close — is finished then: its result stands, saved as it is
	# applied (the final battle's own save; under Ironman [method
	# Ironman.end_duel]). After the places' own close-outs, which finish
	# theirs their own way (a dungeon's room keeps its visit only when its
	# close-out finishes it). As the app is paused too: the system may end
	# it there. The bug passes of 2026-12-06: Ironman's first, then every
	# adventure's — a won One-life battle closed there was settled as lost
	# on the next load.
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED] and player != null \
			and not _leaving:
		_finish_held_duels()
	if closed:
		# Saved as the meeting, the lair or the visit ended — and once more
		# as the window's close saves a world at rest, when it now is.
		if not _leaving and not building() and not meeting() and not _duel_held and not _lost \
				and not rewarding() and not news_shown() and not on_board():
			autosave()
		AdventurePlayer.finish_saves()
		return
	# THE APP PAUSED (a phone's Home, a headset taken off — 0.70.11
	# campaign, robust2 R2-5): there is no window to close there, and the
	# system may end a paused app with no further word, so a world at rest
	# is saved as the window's close saves it; nothing is closed out and
	# the game goes on when it comes back.
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED] and player != null \
			and not _leaving and not building() \
			and not meeting() and not _duel_held and not _lost and not rewarding() and not news_shown() \
			and not on_board():
		autosave()
		AdventurePlayer.finish_saves()


# ------------------------------------------------------- a place visited --

## A PLACE VISITED: the pane of what stands at [param tile] — a town, a
## castle, a lair, a dungeon whose clues are known — over the world, which
## waits under it ([VisitPane]); null when nothing there is visited.
## [param write] false comes back to a town after one of its services:
## nothing of the arrival is written again.
func visit(tile: Vector2i, write := true) -> VisitPane:
	if visiting() or _town_aside != "":
		return _visit
	if FinalBattle.portal_at(player, tile):
		# ARZAKON'S PORTAL (part C) [ours]: its own pane over the world — the
		# question, or the monument's words after the win; its way in is the
		# finale's ([method AdventureFinale.at_portal]).
		_visit = AdventureFinale.at_portal(self, player)
		_visit_tile = Vector2i(-1, -1)
		if _visit != null:
			_hold()
		return _visit
	var town := VisitPane.site_slot(world, tile)
	var arrived := {}
	# A new arrival, not the place stood on opened again (the entry latch).
	var fresh := write and not _again
	if fresh and town >= 0 and int(world.sites[town]["type"]) >= ShandalarWorld.VILLAGE \
			and int(world.sites[town]["type"]) < ShandalarWorld.CASTLE and not TownStatus.ruled(world, town):
		arrived = _arrive_in_town(town)
	var place := VisitPane.describe(player, tile)
	# A lair is entered by walking onto it ([method enter_lair]).
	if place.is_empty() or String(place["kind"]) == "lair":
		return null
	if fresh and String(place["kind"]) in PUSHING_PLACES:
		# The creatures near the hero fall back as they enter
		# (adventure_input.c 838–883).
		WorldCreatures.push_back(player)
	# A card quest's town [ours]: the card is the hero's to choose
	# ([method open_quest_card]) — or, with Random quest spell, to give
	# drawn at random ([method give_random_quest_card]) — among the town's
	# choices as long as the quest runs and the hero holds such a card.
	var card_town := town >= 0 and String(place["kind"]) in VisitPane.KINDS and Quests.card_wanted_at(player, town)
	var card_held := card_town and Quests.card_for_quest(player) >= 0
	if card_held:
		var actions: Array = place["actions"]
		actions.insert(maxi(actions.size() - 1, 0), [QUEST_CARD_ACTION,
			QUEST_RANDOM_CHOICE if player.random_quest_spell else QUEST_CARD_CHOICE, true])
	_visit = VisitPane.new()
	_visit.player = player
	_visit.place = place
	_visit.again = not fresh
	if fresh:
		_entered_tile = tile
	_visit.k = WorldHud.BIG if hud.big else 1.0
	_visit.clear = _panel_room(_visit)
	add_child(_visit)
	_visit.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stand_clear(_visit)
	_visit.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_visit.grow_vertical = Control.GROW_DIRECTION_BOTH
	_visit.left.connect(_left_place, CLOSING)
	_visit.card_read.connect(read_card)
	_visit.deck_wanted.connect(show_creature_deck)
	_visit.save_wanted.connect(save_in_town)
	_visit_tile = tile
	_hold()
	if write and String(place["kind"]) in SWELLING_PLACES:
		soundscape.swell()
	if String(place["kind"]) in ["castle", "fallen"]:
		# The castles the hero has stood before, for the city list (F3)
		# [ours: 1997 never marked a castle visited — its castle branches of
		# `VisitTownSlot` return before the town's mark (visitLocation.c
		# 4399, 4425; 4596) — so its list's castle rows were never reached;
		# the owner's ruling H5 of 2026-10-27].
		TownStatus.put(world, int(place["slot"]), TownStatus.VISITED)
	if not arrived.is_empty():
		# The quest done here: the keeper's words over the town, the quest
		# pane at once without it.
		_visit.say(Array(arrived["lines"]))
		play_sound(String(arrived["sound"]))
		hud.refresh()
		if arrived.has("pick"):
			# A creature's quest done at a town or a city: its card picked
			# over the town's pane, free, one to be taken.
			open_trade(CardTrade.REWARD, town, {"trade": int(arrived["pick"]),
				"words": " ".join(Array(arrived["lines"]))})
	if card_held and player.random_quest_spell:
		# Random quest spell: the choice draws and gives; nothing is
		# drawn on arriving — the keeper only asks.
		var choice := _visit.find_child("Choice_" + QUEST_CARD_ACTION, true, false) as Button
		if choice != null:
			choice.pressed.connect(give_random_quest_card.bind(town))
		if fresh:
			_visit.say([Quests.ASK_WORDS % Quests.spell_name(int(player.quest.get("color", 1)), town)])
	elif card_held:
		var choice := _visit.find_child("Choice_" + QUEST_CARD_ACTION, true, false) as Button
		if choice != null:
			choice.pressed.connect(open_quest_card.bind(town))
		if fresh:
			# Arrived with a card that fits: which one, asked at once — on the
			# next frame ([method _quest_card_next]), the town's pane unseen.
			_visit.visible = false
			get_tree().process_frame.connect(_quest_card_next.bind(town, _visit), CONNECT_ONE_SHOT)
	elif card_town and fresh:
		# Arrived with none: why nothing comes of it.
		_visit.say([Quests.NO_CARD_WORDS % Quests.spell_name(int(player.quest.get("color", 1)), town)])
	return _visit


## [QoL] THE QUEST'S CARD ASKED ON THE FRAME AFTER THE TOWN'S ARRIVAL
## (smoothness campaign of 2026-12-16, sadv-4): the town's arrival (its
## first visit's draws), its pane and the quest's pane — which walks the
## whole bag and makes a row for each card that fits — were built in one
## frame, 36 ms and about 60 on a first visit with a 3,000-card bag. The
## town's pane [param town_pane] waits unseen meanwhile; still the town of
## [param slot], the quest's pane opens over it ([method open_quest_card]),
## else (nothing to ask now) the town shows.
func _quest_card_next(slot: int, town_pane: Variant) -> void:
	if not _alive(town_pane) or town_pane != _visit or _alive(_quest_card) or not is_inside_tree():
		return
	open_quest_card(slot)
	if not _alive(_quest_card):
		_visit.visible = true


## THE CARD A CARD QUEST ASKS FOR, at its town [param slot] [ours; a
## player's report and the owner, 2026-11-26]: the hero's cards that fit,
## over the town's pane ([QuestCardPane]). One given, the quest is done as
## 1997 did it ([method Quests.complete_at] with its name: the amulet, the
## link, the keeper's words over the town, the journal's line); "Not now"
## gives none — the town again, the quest under way, its choice still
## there. Null when no card quest wants a card here or the hero holds none.
func open_quest_card(slot: int) -> QuestCardPane:
	if _alive(_quest_card):
		return _quest_card
	if player == null or not Quests.card_wanted_at(player, slot) or Quests.card_for_quest(player) < 0:
		return null
	_quest_card = QuestCardPane.new()
	_quest_card.player = player
	_quest_card.k = WorldHud.BIG if hud.big else 1.0
	if _alive(_visit):
		_visit.visible = false
	add_child(_quest_card)
	PaneStyle.centre(_quest_card)
	_quest_card.card_read.connect(read_card)
	_quest_card.done.connect(_close_quest_card.bind(slot, ""), CLOSING)
	_quest_card.given.connect(func(card_name: String) -> void: _close_quest_card(slot, card_name), CLOSING)
	_hold()
	return _quest_card


## The quest's card chosen ([param card_name]; "" for "Not now"): the pane
## gone, the town's again — with the keeper's words and without the quest's
## choice when the card was given.
func _close_quest_card(slot: int, card_name: String) -> void:
	if _alive(_quest_card):
		_quest_card.queue_free()
	_quest_card = null
	var arrived := Quests.complete_at(player, slot, card_name) if card_name != "" else {}
	if arrived.is_empty():
		if _alive(_visit):
			_visit.visible = true
			if card_name == "" and _visit is VisitPane and Quests.card_wanted_at(player, slot):
				_visit.say([Quests.NOT_GIVEN_WORDS % Quests.spell_name(int(player.quest.get("color", 1)), slot)])
		_sync_rest()
		return
	_quest_card_given(slot)
	_show_quest_done(arrived)


## A RANDOM QUEST SPELL GIVEN at the card quest's town [param slot] [ours;
## the owner, 2026-12-04: *"With on - the pick button is replaced by random
## spell selection button and then with some nice small random art the
## random Card is selected :)"*]: the card drawn on the adventure's dice
## ([method Quests.draw_card_for_quest]) and given at once, as the picker
## gives one ([method Quests.complete_at] with its name: the copy no deck
## holds first, the amulet, the link) — before anything is shown, so no
## press, no skip and no save in between can change which card goes. Then
## the reel shows it ([QuestCardReel], about 1.5 s, any press skips it;
## none with the transitions off or headless) and the town comes back with
## the keeper's words, as after the picker. The reel, or null when none
## plays or nothing could be given.
func give_random_quest_card(slot: int) -> QuestCardReel:
	if _alive(_quest_reel):
		return _quest_reel
	if player == null or _alive(_quest_card) or not Quests.card_wanted_at(player, slot):
		return null
	var fit: Array[String] = []
	for row in Quests.cards_for_quest(player):
		fit.append(String(row["name"]))
	var card_name := Quests.draw_card_for_quest(player)
	var arrived := Quests.complete_at(player, slot, card_name) if card_name != "" else {}
	if arrived.is_empty():
		return null
	_quest_card_given(slot)
	if not QuestCardReel.wanted():
		_show_quest_done(arrived)
		return null
	_quest_reel = QuestCardReel.new()
	_quest_reel.names = fit
	_quest_reel.drawn = card_name
	_quest_reel.k = WorldHud.BIG if hud.big else 1.0
	add_child(_quest_reel)
	PaneStyle.centre(_quest_reel)
	_quest_reel.finished.connect(_close_quest_reel.bind(arrived), CLOSING)
	_hold()
	return _quest_reel


## The reel over ([param arrived]: what the quest's completion said): gone,
## and the town as after the picker.
func _close_quest_reel(arrived: Dictionary) -> void:
	if _alive(_quest_reel):
		_quest_reel.queue_free()
	_quest_reel = null
	_show_quest_done(arrived)


## A card quest's card given at town [param slot] (the picker's or the
## dice's): the journal's line and a deck left without its last spell
## rescued.
func _quest_card_given(slot: int) -> void:
	player.log_event("quest", "Completed quest at %s" % WorldNames.site_name(world, slot), {"done": true})
	# A deck the card was the last spell of: a playable one in use, said
	# on the panel ([DeckRescue], [method _sync_rest]).
	DeckRescue.rescue(player)


## The town after a card quest's card was given: its pane anew with the
## keeper's words ([param arrived]), the sound, the panel.
func _show_quest_done(arrived: Dictionary) -> void:
	# The town's pane anew: its choices as they now stand.
	if _alive(_visit):
		_visit.queue_free()
	_visit = null
	var pane := visit(_visit_tile, false) if _visit_tile.x >= 0 else null
	if pane != null:
		pane.say(Array(arrived["lines"]))
	play_sound(String(arrived.get("sound", "")))
	hud.refresh()
	_sync_rest()


## THE HERO ARRIVES IN TOWN [param slot] (`VisitTownSlot`, and
## `RunTownServicesMenu` before its menu): the quest whose destination it is
## completed, the journal ("Completed quest at %s" or "Visited %s"), the
## town marked visited (the city list, F3); then what the town is this
## visit — the colour it favours, a new quest when it is not the last town
## visited, its cards, the seller's hint. What the quest's completion said,
## `{lines, sound}`, or `{}`.
func _arrive_in_town(slot: int) -> Dictionary:
	# A card quest's card is the hero's to choose ([method open_quest_card]):
	# nothing is taken on arriving.
	var arrived := {} if Quests.card_wanted_at(player, slot) else Quests.complete_at(player, slot)
	var name := WorldNames.site_name(world, slot)
	if arrived.is_empty():
		player.log_event("visit", "Visited %s" % name)
	else:
		player.log_event("quest", "Completed quest at %s" % name, {"done": true})
	TownStatus.put(world, slot, TownStatus.VISITED)
	CardTrade.arrive(player, slot)
	# The five communities have their own petitions; other island
	# settlements offer the same local errands as mainland settlements.
	if player.last_town != slot and AdventureExpansions.ordinary_quests(player, slot):
		Quests.arrive(player, slot)
	CardShop.offers(player, slot)
	CardHints.arrive(player, slot)
	# The shop's cards decoded while the town's pane is read (0.70.11
	# campaign, smooth2 #6: the shop's first opening read each new card's
	# picture on the thread that draws, 35-50 ms for its five).
	if is_inside_tree():
		CardArtWarmer.warm(self, shop_cards_to_warm(slot), true)
	return arrived


## The cards town [param slot]'s shop has drawn, for [CardArtWarmer] — read
## off the shop's record, never drawn here ([method CardShop.offers] rolls
## the adventure's dice).
func shop_cards_to_warm(slot: int) -> Array[String]:
	var names: Array[String] = []
	var shop: Variant = player.shops.get(str(slot)) if player != null else null
	if shop is Dictionary and (shop as Dictionary).get("cards") is Array:
		for card: Variant in (shop as Dictionary)["cards"]:
			if card is String and card != "" and not names.has(card):
				names.append(card)
	return names


## Whether a place's pane, or a pane over the world (the shop, the trade, a
## list of cards, the seller, the city list, the saves, the question of a
## save not written, "Ready to Quit?"), is up. A town's pane hidden under
## the map opened from inside it is not: the map holds the world then, as
## on the world ([method map_in_town]).
func visiting() -> bool:
	return (_alive(_visit) and _town_aside != "map") or shopping() or trading() or _alive(_card_list) \
		or _alive(_quest_card) or _alive(_quest_reel) \
		or _alive(_magic_seller) or _alive(_city_list) or _alive(_save_slots) or _alive(_unsaved) \
		or _alive(_quit_ask) or _alive(_clues)


## Whether [param node] stands on the screen still: there, and not on its
## way out. Untyped, so a pane already freed may be asked about.
static func _alive(node: Variant) -> bool:
	return is_instance_valid(node) and not (node as Node).is_queued_for_deletion()


## [param pane] closed (its Done, Escape): freed — once — and the world
## again, or the town it was opened over.
func _close_pane(pane: Variant) -> void:
	if _alive(pane):
		(pane as Node).queue_free()
	# A town under the slots saved into from inside it, awake again.
	if _alive(_visit) and _town_aside == "":
		_visit.process_mode = Node.PROCESS_MODE_INHERIT
	_show_hero()
	_sync_rest()


## AN OPTIONAL LAND'S PLACE, [param place] described by its content (a
## harbor's voyage, a petition, a reward, a battle's result), in the
## town's pane over the world. Built here, not in the model-side expansion
## directory, which only asks for it ([method AdventureExpansions.show_place];
## 0.60.13 bug campaign, h5-1).
func open_place(place: Dictionary) -> VisitPane:
	_visit = VisitPane.new()
	_visit.player = player
	_visit.place = place
	_visit.k = WorldHud.BIG if hud.big else 1.0
	_visit.clear = _panel_room(_visit)
	add_child(_visit)
	_visit.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_visit.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_visit.grow_vertical = Control.GROW_DIRECTION_BOTH
	_visit.left.connect(_left_place, CLOSING)
	_visit.save_wanted.connect(save_in_town)
	_hold()
	return _visit


## THE TOWN'S PANE CLOSED, [param then] what the hero chose ([signal
## VisitPane.left]): a service of the town over the world — the deck
## builder, the shop, the trade, the wise man —, a ruled town's duel, a
## castle or a dungeon entered (`enter`, [method _enter_board]), or the
## place left.
func _left_place(then: String) -> void:
	var place: Dictionary = _visit.place if _alive(_visit) else {}
	if _alive(_visit):
		_visit.queue_free()
	_visit = null
	# Nothing stands aside for a pane that is gone.
	_town_aside = ""
	_aside_at = -1
	_show_hero()
	if AdventureExpansions.act(self, then, place):
		return
	if not place.is_empty():
		var slot := int(place["slot"])
		match then:
			"deck":
				_open_town_deck(place)
			"shop":
				open_shop(slot)
			"trade":
				_open_town_trade(slot)
			"quest", "wiseman":
				open_wise_man(slot, "quest" if then == "quest" else "talk")
			"duel":
				_open_ruled_duel(place)
			"enter":
				_enter_board(place)
			_:
				_leave_site(place)
	_sync_rest()


# ------------------------------------------------------ inside a town --

## WHETHER A TOWN'S OWN PANE IS ON TOP (see the class doc): a village's, a
## town's or a city's — not a ruled town's, a castle's, a lair's or a
## dungeon's —, shown, with nothing over it and nothing else holding the
## screen; M, F2 and F5 open over it and Ctrl+S quicksaves ([method _town_key]).
func town_on_top() -> bool:
	if not _alive(_visit) or not _visit.visible or _town_aside != "" or _map.visible or _leaving:
		return false
	if _visit.get(&"leaving") == true:
		# Its choice is made: it is freed after the frame ([method _left_place]).
		return false
	if not String(_visit.place.get("kind", "")) in VisitPane.KINDS:
		return false
	if shopping() or trading() or _alive(_card_list) or _alive(_quest_card) or _alive(_quest_reel) or _alive(_magic_seller) or _alive(_city_list) \
			or _alive(_save_slots) or _alive(_unsaved) or _alive(_quit_ask) or _alive(_clues):
		return false
	if building() or loading() or meeting() or _duel_held or news_shown() or on_board() or _lost:
		return false
	return VisitPane.on_top(_visit)


## A KEY INSIDE A TOWN ([param key], pressed): with the town's own pane on
## top M or F2 opens the map, F5 the hero's pane, each over
## it; with the hero's pane over the town F5, Escape or Q close it (its own
## W, J and D are its own, [method HeroStats.key]). True when it was taken;
## Ctrl+S quicksaves in place. Any other key goes on — to the town's pane,
## whose letters answer its choices, or to the world, which holds it.
func _town_key(key: InputEventKey) -> bool:
	var action := Controls.world_action(key)
	if _town_aside == "hero":
		if (key.keycode == KEY_F5 and not Controls.world_key_retired(key)) or action == "world_hero" \
				or key.keycode == KEY_Q or key.is_action_pressed("ui_cancel"):
			hud.close_panels()
			_town_back()
			return true
		return false
	if not town_on_top():
		return false
	# The world map's actions as the player bound them ([constant
	# Controls.WORLD_ACTIONS]); a key taken off one answers no more.
	match action:
		"world_quicksave":
			quick_save()
			return true
		"world_map":
			map_in_town()
			return true
		"world_hero":
			hero_in_town()
			return true
	if Controls.world_key_retired(key):
		return false
	if key.keycode == KEY_S and key.ctrl_pressed:
		quick_save()
		return true
	if key.keycode == KEY_L and key.ctrl_pressed:
		quick_load()
		return true
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return false
	match key.keycode:
		KEY_M, KEY_F2:
			map_in_town()
		KEY_F5:
			hero_in_town()
		_:
			return false
	return true


## THE MAP FROM INSIDE A TOWN (M, F2): the town steps aside — hidden, still,
## not left — and the map is up as on the world (ruling B: its keys, City
## Info, Ctrl+S); closed, the town again ([method toggle_map]).
func map_in_town() -> void:
	if not town_on_top():
		return
	_set_aside("map")
	toggle_map()
	_sync_rest()


## THE HERO FROM INSIDE A TOWN (F5): the hero's pane on its Hero tab over
## the town, which stays in view, still and deaf, under the panel; the
## panel's other parts rest, the world waits; F5, Escape, Q or the pane's
## D close it, and the town is back ([method _town_back]).
func hero_in_town() -> void:
	if not town_on_top():
		return
	_set_aside("hero")
	hud.hero_over_town()
	_hold()


## MANUAL SAVE FROM INSIDE A TOWN (the pane's Save, [signal
## VisitPane.save_wanted]): the slots over the town's pane,
## the town still and deaf under them; their Done or Escape, the town
## again ([method _close_pane]). The slots, or null.
func save_in_town() -> SaveSlotsPane:
	if player == null or not town_on_top():
		return null
	_visit.process_mode = Node.PROCESS_MODE_DISABLED
	return _open_slots()


## The town's pane steps aside for [param what] (`map`, `hero`): still and
## deaf; hidden under the map, laid under the panel for the hero's pane.
## The caller opens what goes over it, then holds the screen anew.
func _set_aside(what: String) -> void:
	_town_aside = what
	_aside_at = _visit.get_index()
	_visit.process_mode = Node.PROCESS_MODE_DISABLED
	if what == "map":
		_visit.visible = false
	else:
		move_child(_visit, hud.get_index())


## THE TOWN BACK, as it was, once what was opened over it has closed: the
## same pane, shown where it stood, awake; the panel at rest under it. Back
## from the map its picture zooms in again, as 1997's did after its screens
## ([method VisitPane.come_back]).
func _town_back() -> void:
	var was := _town_aside
	_town_aside = ""
	if _alive(_visit):
		if _visit.get_index() != _aside_at and _aside_at >= 0:
			move_child(_visit, mini(_aside_at, get_child_count() - 1))
		_visit.visible = true
		_visit.process_mode = Node.PROCESS_MODE_INHERIT
		if was == "map":
			_visit.come_back()
	_aside_at = -1
	_hold()


## A RULED TOWN'S CREATURE DUELED ([RuledTowns]): the town's duel over the
## world, held as a meeting is ([method meeting]); done — freed or not —
## the hero is back on the map, as 1997 returned there with no services;
## with no card left to stake ([constant WorldEncounters.GAME_OVER]), the
## adventure's end instead, nothing saved ([method show_end]).
func _open_ruled_duel(place: Dictionary) -> void:
	var pane := _open_ruled_pane(int(place["slot"]))
	if pane == null:
		_leave_site(place)
		return
	_meeting = pane
	# The town's tune rests under its duel and its pictures, as under a
	# meeting's [ours: 1997 slip — its ruled town ran the duel with the
	# town's tune still on (`RunDuelEngine` stops the duel's channel, not
	# the place's), two tunes over each other; the playtest of part B, H2-2].
	soundscape.rest(true)
	pane.connect(&"finished", func(result: int) -> void:
		_meeting = null
		if result == RuledTownPane.NOT_DEALT:
			# IRONMAN'S MARK NOT WRITTEN: no duel dealt — the town's pane
			# again, as it was, and the words under its choices (the
			# robustness campaign of 2026-12-07, R1).
			soundscape.rest(false)
			var again := visit(Quests.site_tile(world, int(place["slot"])), false)
			if again != null:
				again.offer(again.place.get("actions", []), UNSAVED)
			else:
				_leave_site(place)
		elif result == WorldEncounters.GAME_OVER:
			show_end(Array(CreatureMeeting.NO_ANTE))
		else:
			if result == WorldEncounters.WON:
				# Freed: the town is a town again, and a click on it now
				# arrives in it (its quest, its shop) — no longer the ruled
				# town the hero arrived at (the entry latch).
				_entered_tile = Vector2i(-1, -1)
			soundscape.rest(false)
			_leave_site(place)
		_sync_rest(), CONNECT_ONE_SHOT)
	_hold()


## The ruled town's duel for site [param slot] ([method RuledTowns.open]);
## a seam, so a test can stand its own pane in.
func _open_ruled_pane(slot: int) -> Control:
	return RuledTowns.open(self, slot)


# ------------------------------------------- the castles' and dungeons' doors --

## A CASTLE OR A DUNGEON ENTERED — [param place] the castle's pane ("Yes,
## enter the castle.") or the dungeon's ("Enter the dungeon"): THE
## ADVENTURE SAVED AT THE DOOR [ours, the owner's D2 of 2026-10-27:
## "Autosave at the door — saved as the hero enters; quitting inside puts
## the hero back at the door, the dungeon unchanged, a new maze next time";
## 1997 saved nothing before its board], the place's tune at rest (1997's
## `sound_stop(0x10)` before the castle's board, visitLocation.c 4390
## [ours: 1997 slip D-s2 — a dungeon's walk-in left the place's tune
## playing under the board's]); the world side of going in ([method
## DungeonDoors.enter]: the journal, the attempt, roaming slots 0–4
## emptied); then the board over the world ([method _open_board]), which
## holds it ([method on_board]) until its `finished(result)` ([method
## _board_done]). With no board ([method _board_ready] false) the place is
## only left.
func _enter_board(place: Dictionary) -> void:
	board_place = place.duplicate(true)
	var index := -1
	match String(place.get("kind", "")):
		"castle":
			index = DungeonDoors.castle_of(world, int(place.get("slot", -1)))
		"dungeon":
			index = int(place.get("slot", -1))
	if index < 0 or not _board_ready():
		_leave_site(place)
		return
	if walk != null:
		walk.stop()
	autosave_later()
	soundscape.rest(true)
	var setup := DungeonDoors.enter(player, index)
	var board := _open_board(setup)
	if board == null:
		# No board after all: out at once, as by the board's own door.
		_board_done({}, place, index)
		return
	_board = board
	_board_left = _board_done.bind(place, index)
	board.connect(&"finished", _board_left, CLOSING)
	_hold()


## THE BOARD LEFT with [param result] ([method DungeonBoard.close]'s
## `{beaten, booted, game_over, …}`, the pane's; `{}` out by its door) for
## [param place], castle or dungeon [param index]: the world side of coming
## out ([method DungeonDoors.leave]: a dungeon moved, the gifts kept, a
## castle left unbeaten on Wizard retaliated for), the place's tune again,
## then the place left as any is — the game saved, the clock on to the
## next 32 ([method _leave_site]; 1997 saved after a castle, [ours: after a
## dungeon too — 1997 saved nothing until the next town or a quit; the
## owner's ruling D-3 of 2026-10-27]) — and the retaliation's news after
## that save, as 1997 showed it before saving the same state. `game_over`
## in the result — no card left to stake in a room's duel — is the
## adventure's end instead, nothing saved ([method show_end]). `all_five`
## — the fifth castle's wizard beaten (his win already written by [method
## CastleWin.beat] before this save) — hands the world to the finale,
## after the save ([method AdventureFinale.after_fifth_wizard]); not when
## the world is leaving for the title ([method leaving_after_panes]).
func _board_done(result: Dictionary, place: Dictionary, index: int) -> void:
	if _alive(_board):
		_board.queue_free()
	_board = null
	if bool(result.get("game_over", false)):
		show_end(Array(CreatureMeeting.NO_ANTE))
		_sync_rest()
		return
	var news := DungeonDoors.leave(player, index, result)
	soundscape.rest(false)
	_leave_site(place)
	if not news.is_empty():
		show_news(news)
	_show_hero()
	view.queue_redraw()
	_sync_rest()
	if bool(result.get("all_five", false)):
		if _leave_after:
			# The fifth wizard's duel left by "Return to main menu" once it was
			# over (part C stage C3, h1-2): his win shown and saved, the title
			# ([method _process]) — taken up again, the adventure opens at
			# Arzakon's question ([method AdventureFinale.after_load]).
			return
		_after_fifth_wizard()


## THE FIFTH WIZARD FALLEN: the finale over the world ([AdventureFinale]); a
## seam, so a test can count the hand-off instead.
func _after_fifth_wizard() -> void:
	AdventureFinale.after_fifth_wizard(self, player)


## Whether a castle's or a dungeon's board holds the world.
func on_board() -> bool:
	return _alive(_board)


## Whether the board exists ([constant DungeonDoors.BOARD_READY]); a seam,
## so a test can close the doors.
func _board_ready() -> bool:
	return DungeonDoors.BOARD_READY


## THE BOARD for [param setup] ([method DungeonDoors.enter]: `{index,
## castle, color, tries}`), over the world: [DungeonPane] on a board drawn
## anew ([method DungeonBoard.enter] — a new maze every entry, the lead's
## D3), with `finished(result: Dictionary)`; null when no board could be
## made. A seam, so a test can stand its own board in.
func _open_board(setup: Dictionary) -> Control:
	var board := DungeonBoard.enter(player, setup, _board_seed())
	if board == null:
		return null
	var pane := DungeonPane.new()
	pane.player = player
	pane.screen = self
	pane.board = board
	pane.k = WorldHud.BIG if hud.big else 1.0
	add_child(pane)
	PaneStyle.centre(pane)
	pane.card_read.connect(read_card)
	return pane


## The board's dice's seed: −1, the clock's (a new maze every entry); a
## seam, so a test can ask for a maze it knows.
func _board_seed() -> int:
	return -1


## EDIT DECK/SELL CARDS: the town's deck builder, which buys cards too; its
## Done comes back to the town, as 1997's `OpenTownDeckBuilder` returned to
## the town's menu — and with no cards yet, the town at once.
func _open_town_deck(place: Dictionary) -> void:
	var town := int(place["slot"]) if String(place.get("kind", "")) in VisitPane.KINDS else -1
	if show_deck(town) != null:
		_deck_from_town = true
	else:
		_back_to_town()


## THE TOWN'S TRADE ([CardTrade]) at site [param slot]; nothing on offer
## after all, the town again.
func _open_town_trade(slot: int) -> void:
	var offer := CardTrade.town_offer(player, slot)
	if offer.is_empty():
		_back_to_town()
	else:
		open_trade(CardTrade.TOWN, slot, offer)


## BACK IN THE TOWN after one of its services (the shop, the trade, the wise
## man, the deck builder): its pane again, nothing of the arrival written
## twice — no new quest, trade colour or journal line — as 1997's
## `RunTownServicesMenu` looped back to its menu.
func _back_to_town() -> void:
	if _visit_tile.x >= 0:
		visit(_visit_tile, false)


## THE HERO LEAVES A PLACE (after 1.3's `VisitTownSlot`): a town is the last
## one visited; leaving a town or city brings the World Magic seller's offer
## ([WorldMagicShop]); then the game is saved and the clock goes on to the
## next 32 ticks, as 1997 did on leaving any place.
func _leave_site(place: Dictionary) -> void:
	_visit_tile = Vector2i(-1, -1)
	var slot := int(place.get("slot", -1))
	if String(place.get("kind", "")) in VisitPane.KINDS:
		player.last_town = slot
		var offer := WorldMagicShop.offer(player, slot)
		if not offer.is_empty():
			open_magic_seller(offer)
			return
	_after_leaving()


func _after_leaving() -> void:
	player.monster_timer |= 0x1F
	autosave_later()
	_show_hero()


## THE WORLD MAGIC SELLER over the world ([WorldMagicPane]) for
## [param offer]; closed, the hero is on their way.
func open_magic_seller(offer: Dictionary) -> WorldMagicPane:
	var seller := WorldMagicPane.new()
	seller.player = player
	seller.offer = offer
	seller.k = WorldHud.BIG if hud.big else 1.0
	_magic_seller = seller
	add_child(seller)
	PaneStyle.centre(seller)
	seller.done.connect(_left_magic_seller.bind(seller), CLOSING)
	_hold()
	return seller


func _left_magic_seller(seller: Variant) -> void:
	if _alive(seller):
		(seller as Node).queue_free()
	hud.refresh()
	_after_leaving()
	_sync_rest()


## THE WISE MAN of town [param slot] ([WiseManPane]): [param mode] `talk`
## for his words, `quest` for the town's quest; left, the town again.
func open_wise_man(slot: int, mode: String) -> WiseManPane:
	var pane := WiseManPane.new()
	pane.player = player
	pane.mode = mode
	pane.place = WiseManPane.place_of(player, slot)
	pane.k = WorldHud.BIG if hud.big else 1.0
	_visit = pane
	add_child(pane)
	PaneStyle.centre(pane)
	pane.left.connect(_left_wise_man.bind(pane, slot), CLOSING)
	pane.deck_wanted.connect(show_creature_deck)
	pane.card_read.connect(read_card)
	pane.copying.connect(func(color: int) -> void:
		var list := open_card_list("Pick a spell",
			"A copy of it for three %s amulets." % WiseMan.COLOR_WORDS[clampi(color, 1, 5) - 1],
			_copyable(CardListPane.counted(player.cards.map(func(c: Dictionary) -> String: return String(c["card"])))), true, true)
		list.picked.connect(func(card_name: String) -> void:
			_close_card_list()
			pane.copied(card_name)))
	_hold()
	return pane


## The hero's cards [param counted] the wise man may copy: under the Classic
## MTG rules none the hero holds every copy of they allow ([method
## CardShop.classic_rule]).
func _copyable(counted: Dictionary) -> Dictionary:
	var rule := CardShop.classic_rule(player)
	if rule.is_empty():
		return counted
	var out := {}
	for card_name in counted:
		if CardShop.classic_allows(rule, String(card_name)):
			out[card_name] = counted[card_name]
	return out


## THE WISE MAN LEFT ([param pane], of town [param slot]): the town has
## heard its wise man this visit — 1997 set `g_last_town_services_town_index`
## at the end of `VisitTownWiseman` for his talk and the town's quest alike
## (visitLocation.c ~996), so the next "Speak to Wise Man" here is no fresh
## talk with a gift — and the town's pane again.
func _left_wise_man(_then: String, pane: Variant, slot: int) -> void:
	var taken: Variant = (pane as Node).get(&"accepted") if is_instance_valid(pane) else ""
	var accepted := String(taken) if taken is String else ""
	if _alive(pane):
		(pane as Node).queue_free()
	if _visit == pane:
		_visit = null
	player.last_town = slot
	hud.refresh()
	_show_hero()
	_back_to_town()
	if accepted != "" and _alive(_visit) and _visit != pane:
		# The quest taken: its deadline under the town's words ([member
		# WiseManPane.accepted]), as a quest's reward is said there.
		var lines: Array = Array(_visit.place.get("lines", []))
		lines.append(accepted)
		_visit.say(lines)
	_sync_rest()


## A CREATURE'S DECK SEEN ([CreatureBook] row [param index]) — a wise man's
## gift or the Guardian's Ghost: its cards listed over the pane, which goes
## on once it is closed.
func show_creature_deck(index: int) -> CardListPane:
	var deck := CreatureBook.deck(index)
	var cards := CardListPane.counted(deck.cards if deck != null else [])
	var list := open_card_list("The deck of %s" % CreatureBook.called(index), "Opponent library", cards, false)
	var under := _visit
	list.done.connect(func() -> void:
		if _alive(under) and under.has_method("deck_seen"):
			under.call("deck_seen"), CLOSING)
	return list


## A LIST OF CARDS over the pane under it ([CardListPane]): [param cards]
## by name with their counts; [param picking] for a pick. Closed, the pane
## under it is shown again. [param own]: the cards are the hero's own, the
## decks' chips with them.
func open_card_list(title: String, subtitle: String, cards: Dictionary, picking: bool, own := false) -> CardListPane:
	_close_card_list()
	_card_list = CardListPane.new()
	_card_list.title = title
	_card_list.subtitle = subtitle
	_card_list.cards = cards
	_card_list.picking = picking
	_card_list.k = WorldHud.BIG if hud.big else 1.0
	if own:
		_card_list.own_cards(player)
	if _alive(_visit):
		_visit.visible = false
	add_child(_card_list)
	PaneStyle.centre(_card_list)
	_card_list.card_read.connect(read_card)
	_card_list.done.connect(_close_card_list, CLOSING)
	_hold()
	return _card_list


func _close_card_list() -> void:
	if _alive(_card_list):
		_card_list.queue_free()
	_card_list = null
	if _alive(_visit):
		_visit.visible = true
	_sync_rest()


## A ONE-SHOT SOUND by its skin key ("" none) ([method WorldSoundscape.play]).
func play_sound(key: String) -> void:
	if soundscape != null:
		soundscape.play(key)


## THE TOWN'S CARD SHOP over the world ([CardShopPane]); Done goes back to
## the town's pane.
func open_shop(slot: int) -> CardShopPane:
	if shopping():
		return _shop
	_shop = CardShopPane.new()
	_shop.player = player
	_shop.slot = slot
	_shop.k = WorldHud.BIG if hud.big else 1.0
	add_child(_shop)
	_shop.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_shop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_shop.grow_vertical = Control.GROW_DIRECTION_BOTH
	_shop.done.connect(_left_shop, CLOSING)
	_shop.card_read.connect(read_card)
	_hold()
	return _shop


func shopping() -> bool:
	return _alive(_shop)


func _left_shop() -> void:
	if shopping():
		_shop.queue_free()
	_shop = null
	_show_hero()
	_back_to_town()
	_sync_rest()


## THE CARD TRADER over the world ([CardTradePane]): [param way] a town's
## trade at site [param slot] ([param offer] its [method
## CardTrade.town_offer]), a creature quest's reward there ([constant
## CardTrade.REWARD]: [param offer] `{trade, words}` — a card of the town's
## wares, free, one to be taken), or a lair's — the pane of the place waits
## under it.
func open_trade(way: String, slot := -1, offer := {}) -> CardTradePane:
	if trading():
		return _trade
	_trade = CardTradePane.new()
	_trade.player = player
	_trade.way = way
	_trade.slot = slot
	_trade.k = WorldHud.BIG if hud.big else 1.0
	match way:
		CardTrade.TOWN:
			_trade.trade = int(offer.get("trade", 0))
			_trade.color = String(offer.get("color", ""))
			_trade.who = "%s trades %s for %s amulets." % [WorldNames.site_name(world, slot),
				CardTrade.wares(_trade.trade), _trade.color]
		CardTrade.REWARD:
			_trade.trade = int(offer.get("trade", 0))
			_trade.who = String(offer.get("words", ""))
		CardTrade.BAZAAR:
			_trade.who = "The Nomad's Bazaar: any card, for gold."
		_:
			_trade.who = "The Diamond Mine: any card, for amulets of any color."
	if _alive(_visit):
		_visit.visible = false
	_trade.room = _trade_room()
	add_child(_trade)
	_seat_trade()
	# Its parts settle over a frame or two as it is laid out: seated again,
	# or a pane made smaller would keep the larger size.
	_trade.minimum_size_changed.connect(_seat_trade)
	_trade.done.connect(_left_trade, CLOSING)
	_trade.card_read.connect(read_card)
	_hold()
	return _trade


## THE TRADER FILLS WHAT THE PANEL LEAVES OF THE SCREEN ([method
## CardTradePane.fit]; issue #32) and stands in its middle, the panel in
## sight; the window changed, it is fitted again.
const TRADE_EDGE := 14.0


func _trade_room() -> Vector2:
	return size - Vector2(2.0 * TRADE_EDGE, 2.0 * TRADE_EDGE + hud.bar_height())


func _seat_trade() -> void:
	if not trading():
		return
	PaneStyle.centre(_trade)
	var middle := 0.5 + (-0.5 if hud.bar_at_bottom else 0.5) * hud.bar_height() / maxf(size.y, 1.0)
	_trade.set_anchor(SIDE_TOP, middle, true)
	_trade.set_anchor(SIDE_BOTTOM, middle, true)


func _refit_trade() -> void:
	if not trading():
		return
	_trade.room = _trade_room()
	_trade.fit()
	_seat_trade()


## A CARD READ FULL SCREEN (a right click on it in a pane; the options
## switch it, [method WorldHud.reader_wanted]): true when it opened.
func read_card(card_name: String) -> bool:
	if not WorldHud.reader_wanted() or not CardRegistry.has_card(card_name):
		return false
	return reader.open_instance(CardInstance.new(CardRegistry.get_card(card_name), -1, 0))


func trading() -> bool:
	return _alive(_trade)


## Whether a creature quest's reward is being picked ([constant
## CardTrade.REWARD]).
func rewarding() -> bool:
	return trading() and _trade.way == CardTrade.REWARD


func _left_trade() -> void:
	var way := _trade.way if trading() else ""
	var slot := _trade.slot if trading() else -1
	var said := _trade.said if trading() else ""
	var taken := _trade.taken if trading() else false
	if trading():
		_trade.queue_free()
	_trade = null
	_show_hero()
	if way == CardTrade.TOWN:
		# The town's trade is done for a while, a card traded or not.
		CardTrade.traded(player, slot)
		_back_to_town()
	elif _alive(_visit):
		_visit.visible = true
		if _visit is LairPane:
			(_visit as LairPane).traded(taken, said)
		elif way == CardTrade.REWARD and said != "":
			# The quest's reward taken: what came of it, under the keeper's
			# words.
			var lines: Array = Array(_visit.place.get("lines", []))
			lines.append(said)
			_visit.say(lines)
	_sync_rest()


## A LAIR ENTERED: the lair in roaming slot [param slot] ([WorldLairs]) —
## what it holds drawn ([LairEvent]), and the lair SPENT AT ONCE: gone from
## the map and counted explored before the game is saved, as 1997 saved it
## on entering (the lead's ruling C, 2026-10-23: no save may hold a lair the
## hero is inside, so a window closed mid-riddle forfeits the card still
## waiting, as quitting 1997 mid-event lost it). Its pane over the world
## ([LairPane]), the nearby place's tune silent under it (1997's
## `StopWorldLocationMusic`); null when the slot holds no lair.
func enter_lair(slot: int) -> LairPane:
	if modal():
		return null
	var held := WorldLairs.held_in(player, slot)
	if String(held.get("kind", "")) != "lair":
		return null
	walk.stop()
	var event := LairEvent.begin(player, held)
	WorldLairs.explored(player, slot)
	autosave_later()
	soundscape.rest(true)
	var pane := LairPane.new()
	pane.player = player
	pane.event = event
	pane.place = LairPane.place_of(event)
	pane.k = WorldHud.BIG if hud.big else 1.0
	_visit = pane
	_visit_tile = Vector2i(-1, -1)
	add_child(pane)
	pane.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pane.grow_vertical = Control.GROW_DIRECTION_BOTH
	_lair_done = _left_lair.bind(slot)
	pane.left.connect(_lair_done, CLOSING)
	pane.trading.connect(func(way: String) -> void: open_trade(way))
	pane.card_read.connect(read_card)
	pane.deck_wanted.connect(show_creature_deck)
	_hold()
	return pane


## THE LAIR LEFT ([param _slot] its roaming slot, spent as it was entered):
## the world again, the nearby place's tune heard again, the game saved
## with what the lair gave.
func _left_lair(_then: String, _slot: int) -> void:
	if _alive(_visit):
		_visit.queue_free()
	_visit = null
	soundscape.rest(false)
	autosave_later()
	_show_hero()
	view.queue_redraw()
	_sync_rest()


## A CREATURE MET: the creature in roaming slot [param slot] ([WorldCreatures])
## reached the hero — the walk stopped, the nearby place's tune resting, THE
## GAME SAVED WITH THE CREATURE STILL THERE (the owner's ruling 4, as 1997
## saved before every meeting: quitting mid-meeting or mid-duel meets it
## again, nothing lost or won), then its meeting over the world
## ([WorldEncounters]), which holds the world while it lasts. Its end spends
## the slot ([method _after_meeting]); null when no meeting could be held —
## the slot is spent at once, as met with no duel.
func meet_creature(slot: int) -> Control:
	if modal() or player == null:
		return null
	if not WorldCreatures.is_creature(WorldLairs.held_in(player, slot)):
		return null
	walk.stop()
	_chase = -1
	soundscape.rest(true)
	autosave_later()
	var pane := _open_meeting(slot)
	if pane == null:
		_after_meeting(WorldCreatures.NO_DUEL, slot)
		return null
	_meeting = pane
	_meeting_done = _after_meeting.bind(slot)
	_meeting_slot = slot
	pane.connect(&"finished", _meeting_done, CLOSING)
	_hold()
	return pane


## [Ours] AN IRONMAN WIN TAKEN UP AGAIN ([method IronmanDuels._finish]; the
## owner, 2026-12-06: "Ironman - yes reopen fix!"): the meeting's pane at
## its win's pages, the question or the pick still to answer ([method
## WorldEncounters.reopen]); its end is the meeting's ([method
## _after_meeting]: the slot spent, the game saved). False when nothing
## waits after all — the caller finishes the win as it stands.
func reopen_meeting(record: Dictionary) -> bool:
	if player == null or meeting():
		return false
	var pane := WorldEncounters.reopen(self, record)
	if pane == null:
		return false
	var slot := int(record.get("slot", -1))
	if walk != null:
		walk.stop()
	soundscape.rest(true)
	_meeting = pane
	_meeting_done = _after_meeting.bind(slot)
	_meeting_slot = slot
	pane.connect(&"finished", _meeting_done, CLOSING)
	_hold()
	return true


## [Ours] A CASTLE'S WIZARD BEATEN UNDER IRONMAN, TAKEN UP AGAIN ([method
## IronmanDuels._finish]: his win applied, [param record] [method
## CastleWin.beat]'s): his three picks offered over the world ([CastleWinPane]),
## which holds it as his board did; done, out of the castle as the board's
## end goes ([method _board_done] with [param result], [param place] and
## [param index]) — the fifth wizard's finale after it. Before, the picks were
## lost: the save holds the win, and the picks came after it. Nothing is
## saved while they are open, so a game ended again offers them again.
func reopen_castle_win(record: Dictionary, result: Dictionary, place: Dictionary, index: int) -> bool:
	if player == null or record.is_empty() or bool(record.get("already", false)) or on_board():
		return false
	if walk != null:
		walk.stop()
	soundscape.rest(true)
	var pane := CastleWinPane.make(player, record)
	pane.k = WorldHud.BIG if hud.big else 1.0
	add_child(pane)
	PaneStyle.centre(pane)
	pane.card_read.connect(read_card)
	var done := result.duplicate(true)
	done["castle_win"] = record
	done["all_five"] = bool(record.get("all_five", false))
	_board = pane
	pane.finished.connect(func(picked: Array[String]) -> void:
		done["picked"] = picked
		_board_done(done, place, index), CLOSING)
	_hold()
	return true


## The meeting's pane for slot [param slot] ([method WorldEncounters.open]);
## a seam, so a test can stand its own pane in.
func _open_meeting(slot: int) -> Control:
	return WorldEncounters.open(self, slot)


## What hears the meeting's `finished`, and its creature's slot ([method
## meet_creature]) — for [method _close_out_meeting].
var _meeting_done := Callable()
var _meeting_slot := -1


## THE WINDOW CLOSED OVER A CREATURE'S DUEL THAT IS OVER — its End of Duel
## window up, or its result's pages after (the review of 2026-11-21: the
## process ended with nothing saved, so a lost duel — its card lost — was
## undone by the reload). As a duel's "Return to main menu" once it is over
## ([method WorldDuels._to_menu]): its result stands. The duel is finished
## and settled now ([method WorldDuels.finish_over]), the meeting closed
## out ([method EncounterPane.close_out]) and the world saved as the
## meeting's end saves it ([method _after_meeting]) — all before this
## returns, the process ending after it. A duel still played saves nothing
## (ruling 4), nor does a win whose spoils wait for a choice: saved between
## the win and its end it could be won again. True when it was closed out.
func _close_out_meeting() -> bool:
	if not meeting() or not _meeting.has_method(&"close_out") or _lost or _leaving:
		return false
	var host: Variant = _meeting.call(&"duel_host") if _meeting.has_method(&"duel_host") else null
	if host is WorldDuels:
		(host as WorldDuels).finish_over()
	if not meeting():
		return false
	# Its end is heard here and now, not after the frame — there is none.
	# A ruled town's pane ([method _open_ruled_duel]) is heard as it ends,
	# by its own listener: the town left, the world saved.
	var pane := _meeting
	var heard := _meeting_done.is_valid() and pane.is_connected(&"finished", _meeting_done)
	if heard:
		pane.disconnect(&"finished", _meeting_done)
	if not bool(pane.call(&"close_out")):
		if heard:
			pane.connect(&"finished", _meeting_done, CLOSING)
		return false
	if heard:
		_after_meeting(int(pane.get(&"result")), _meeting_slot)
	return true


## What hears a lair's `left` and a board's `finished` after the frame
## ([method enter_lair], [method _enter_board]) — heard at once by [method
## _close_out_lair] and [method _close_out_board].
var _lair_done := Callable()
var _board_left := Callable()


## THE WINDOW CLOSED OVER A LAIR'S DUEL THAT IS OVER (or its cards' page
## after): settled, the lair left and the world saved, now ([method
## LairPane.close_out]). True when it was.
## Every duel held over the world whose game is over finished ([method
## WorldDuels.finish_over]): its result applied by its holder.
func _finish_held_duels() -> void:
	for held in find_children("*", "WorldDuels", true, false):
		(held as WorldDuels).finish_over()


func _close_out_lair() -> bool:
	if not _alive(_visit) or not _visit is LairPane or _lost or _leaving:
		return false
	var pane := _visit as LairPane
	var heard := _lair_done.is_valid() and pane.left.is_connected(_lair_done)
	if heard:
		pane.left.disconnect(_lair_done)
	var host := pane.duel_host()
	if host != null:
		host.finish_over()
	# A duel lost leaves the lair as it is settled; a win's page is closed.
	if not pane.close_out() and not (pane.done() and not pane.duel_spoils.is_empty()):
		if heard and not pane.done():
			pane.left.connect(_lair_done, CLOSING)
		return false
	# Heard now — also when the lair's `left` was given this very frame and
	# waits for its end.
	if _visit == pane and _lair_done.is_valid():
		_lair_done.call("")
	return true


## THE WINDOW CLOSED OVER A ROOM'S DUEL THAT IS OVER, in a castle or a
## dungeon: its result stands, the visit ended as by the exit and the world
## saved on the way out, now ([method DungeonPane.close_out], which says
## when — and why not for a wizard beaten). True when it was.
func _close_out_board() -> bool:
	if not on_board() or not _board.has_method(&"close_out") or _lost or _leaving:
		return false
	var pane := _board
	var heard := _board_left.is_valid() and pane.is_connected(&"finished", _board_left)
	if heard:
		pane.disconnect(&"finished", _board_left)
	if not bool(pane.call(&"close_out")):
		if heard:
			pane.connect(&"finished", _board_left, CLOSING)
		return false
	if heard:
		var result: Variant = pane.get(&"result")
		_board_left.call(result if result is Dictionary else {})
	return true


## Whether a creature's meeting holds the world.
func meeting() -> bool:
	return _alive(_meeting)


## THE MEETING OVER with [param result] ([constant WorldCreatures.WON],
## LOST, DRAWN or NO_DUEL) for the creature of slot [param slot]: the slot
## spent — stamped, emptied, the clock on to the next 32 ([method
## WorldCreatures.met]) —, the tick that met it ended, the besieger's end
## handed on ([method _after_siege_meeting]), the place's tune again and
## the game saved, as 1997 saved after. [constant WorldEncounters.GAME_OVER]
## — no card left to stake — is the adventure's end instead: nothing spent,
## nothing saved ([method show_end]).
func _after_meeting(result: int, slot: int) -> void:
	if _alive(_meeting):
		_meeting.queue_free()
	_meeting = null
	if result == WorldEncounters.GAME_OVER:
		_tick_held = false
		show_end(Array(CreatureMeeting.NO_ANTE))
		_sync_rest()
		return
	var outcome := WorldCreatures.met(player, slot, result)
	if _tick_held:
		_tick_held = false
		walk.end_tick()
	if String(outcome["siege"]) != "":
		_after_siege_meeting(outcome)
	soundscape.rest(false)
	autosave_later()
	_show_hero()
	view.queue_redraw()
	_sync_rest()


## THE BESIEGER'S MEETING OVER ([method WorldCreatures.met]'s [param
## outcome]: `siege` "lifted" on a win, "falls" otherwise, with its
## `creature`, `color` and `town`; the slot already spent) — THE SIEGES'
## HOOK (world_lair_monster_slots.c 941–950): a win lifts the siege, "Saved
## %s" in the journal ([method Sieges.lifted]); a loss, a draw or no duel
## lets the town fall at once ([method Sieges.resolve]), its news shown —
## and the end after it, when the Spell of Dominion is cast.
func _after_siege_meeting(outcome: Dictionary) -> void:
	match String(outcome.get("siege", "")):
		"lifted":
			# The town saved may forgive a failed quest (issue #66): said.
			var forgiven := Sieges.lifted(player, outcome)
			if forgiven != "":
				hud.say_after(forgiven)
		"falls":
			var news := Sieges.resolve(player, outcome)
			if not news.is_empty():
				show_news(news)


## A DUEL'S SCREEN OVER THE WORLD ([param on]; the meeting's duel host calls
## it as the duel opens and closes): the world, the panel and the arrows
## hidden under it and the world held; gone, they come back.
func hold_for_duel(on: bool) -> void:
	_duel_held = on
	if on:
		_wear(-1)
		_dragging = false
		hud.hide_place()
	_cover_world(on)
	_sync_rest()


## THE CITY LIST (F3, the options, the map's City Info): every town and
## city the hero has visited ([CityListPane]) over the world; closed, the
## world again. Not while a pane holds the screen (ruling A).
func show_city_list() -> CityListPane:
	if modal():
		return null
	var list := CityListPane.new()
	list.player = player
	list.k = WorldHud.BIG if hud.big else 1.0
	_city_list = list
	add_child(list)
	PaneStyle.centre(list)
	list.done.connect(_close_pane.bind(list), CLOSING)
	_hold()
	return list


func city_list_shown() -> bool:
	return _alive(_city_list)


# ----------------------------------------------------- the panel's parts --

## THE CLUES (the frame's gate, F4): what the hero has learned of the
## castles and the dungeons, in their rich pane over the world ([CluesPane]:
## 1997's icons, the treasure cards, the creatures' faces, "Show on map" —
## the owner's c4-3); F4 again, Done or Escape on its list close it. Not
## while the world waits.
func show_clues() -> CluesPane:
	if _alive(_clues):
		_clues.close()
		return null
	if _world_waits() or player == null:
		return null
	var pane := CluesPane.make(player)
	pane.k = WorldHud.BIG if hud.big else 1.0
	_clues = pane
	add_child(pane)
	PaneStyle.centre(pane)
	pane.done.connect(_close_pane.bind(pane), CLOSING)
	pane.card_read.connect(read_card)
	_hold()
	return pane


## Whether the clues' pane is up ([method show_clues]).
func clues_shown() -> bool:
	return _alive(_clues)


## THE HERO (the frame's faces, F5): the journal and the stats. Not while
## the world waits.
func toggle_hero() -> void:
	if _world_waits():
		return
	hud.toggle_hero()


## THE KEYS (?, H). Not while the world waits.
func toggle_help() -> void:
	if _world_waits():
		return
	hud.toggle_help()


## THE SPELLBOOK (the frame's book, F1): the deck builder that only looks,
## as 1997's did outdoors ([method show_deck]). Not while the world waits.
func open_spellbook() -> AdventureBuilder:
	if _world_waits():
		return null
	return show_deck(-1, true)


## CAST the World Magic of key [param key] (1–5, or a click on its icon)
## ([WorldMagic]): the hero set down elsewhere when it moves them, its
## words beside the panel. What [method WorldMagic.cast] answered; `{}`
## while the world waits (a pane holds the screen, or the map is up).
func cast(key: int) -> Dictionary:
	if player == null or _world_waits():
		return {}
	# Leap of Fate and Sword of Resistance show the new place block by
	# block over the old ([RevealDissolve]) — the screen read back only for
	# a cast that will move the hero.
	var before := _picture_for_reveal() if _cast_moves(key) and TileReveal.wanted() else null
	var result := WorldMagic.cast(player, key)
	if result["moved"]:
		walk.stop()
		world.explore_around(player.tile())
		view.camera = Vector2(player.position)
		_reveal(before)
	_show_hero()
	view.queue_redraw()
	if result["deck"]:
		var builder := show_deck()
		if builder != null:
			builder._say(String(result["said"]))
	elif String(result["said"]) != "":
		hud.say(result["said"])
	return result


## THE HERO CARRIED TO [param tile] (a place's `teleport`, adventure plugin
## API 3; [code]site_journey.gd[/code], which chose a free tile of the
## hero's own landmass): set down there as a cast sets them down
## ([method cast]) — the walk stopped, the keys let go, the entry latch and
## the step cleared, the land around seen, the view on the hero.
func carry_hero_to(tile: Vector2i) -> void:
	if player == null or not world.is_land(tile.x, tile.y):
		return
	_disarm_keys()
	walk.stop()
	player.position = tile * 32 + Vector2i(16, 16)
	player.entered_tile = Vector2i(-1, -1)
	player.step = 0
	world.explore_around(tile)
	view.camera = Vector2(player.position)
	_show_hero()
	view.queue_redraw()


## Whether casting key [param key] will set the hero down elsewhere, by
## [WorldMagic]'s own rules: Leap of Fate whenever it can be cast, Sword of
## Resistance when a town is besieged.
func _cast_moves(key: int) -> bool:
	if not WorldMagic.ready_to_cast(player, key):
		return false
	return key == 2 or (key == 5 and not WorldMagic.siege_creature(player).is_empty())


## The screen as it stands, for the reveal ([method RevealDissolve.picture_of]);
## a seam, so a test can count the pictures taken.
func _picture_for_reveal() -> Texture2D:
	return RevealDissolve.picture_of(self)


## The world view shown block by block over [param before] (black for
## null), the panel live above it.
func _reveal(before: Texture2D) -> void:
	var cover := RevealDissolve.over(self, before)
	move_child(cover, view.get_index() + 1)


## The builder's line after [DeckRescue]'s own, when it comes up again.
const DECK_RESCUED := "Done keeps it."

## THE DECK (the frame's spellbook, F1, and Conjurer's Will): the
## adventure's deck builder over the world, which waits under it
## ([AdventureBuilder]); Done writes the decks back to the hero. As in 1997
## the spellbook only looks ([param looking]); a town's Edit deck/Sell
## cards ([param sell_site]) and Conjurer's Will change the decks. Null,
## and said so, with no cards yet.
func show_deck(sell_site := -1, looking := false) -> AdventureBuilder:
	if building():
		return _builder
	if player.cards.is_empty():
		hud.say("No cards yet.")
		return null
	_wear(-1)
	_dragging = false
	_cover_world(true)
	_builder = AdventureBuilder.new()
	_builder.name = "DeckBuilder"
	_builder.player = player
	_builder.sell_site = sell_site
	_builder.looking = looking
	_builder.closed.connect(_deck_closed, CONNECT_ONE_SHOT)
	_builder.exit_requested.connect(_save_and_end)
	add_child(_builder)
	soundscape.rest(true)
	WorldDuels.region_music_off(self)
	_sync_rest()
	return _builder


func building() -> bool:
	return _alive(_builder)


## THE HANDICAPS' LAST STAKES (the owner, 2026-12-07: "Make the ante
## warning B !"; [method DeckRescue.stake_warning]): whether the world is to
## look again — as it comes back from any pane (a duel, a shop, a trade, the
## builder) and once as it opens. The count is said when it changes; with
## no stake left it is said every time.
var _stakes_due := true
## The warning last said ("" for none since).
var _stakes_said := ""


## The words to say now about the stakes the handicaps leave, or "".
func _stake_words() -> String:
	var warn := DeckRescue.stake_warning(player)
	if warn == "":
		_stakes_said = ""
		return ""
	if warn == _stakes_said and warn != DeckRescue.STAKES_NONE:
		return ""
	_stakes_said = warn
	return warn


## The builder is done: the world again, its music, the deck's count — and
## the town again when the town's Edit deck/Sell cards opened it.
func _deck_closed() -> void:
	var edited := building() and not _builder.looking
	var site := _builder.sell_site if building() else -1
	if building():
		_builder.queue_free()
	_builder = null
	# Left on a deck with no card to stake while the hero owns one
	# (0.70.11 campaign, bugs3 #1): a playable deck is the deck in use
	# ([DeckRescue]) and the builder is up again, saying so — Done once
	# more keeps it, or the decks are changed first.
	if edited and DeckRescue.needed(player):
		var said := DeckRescue.rescue(player)
		player.deck_note = ""
		var again := show_deck(site)
		if again != null:
			again._say("%s %s" % [said, DECK_RESCUED], true)
			_sync_rest()
			return
		hud.say(said)
	_cover_world(false)
	WorldDuels.world_music(self)
	soundscape.rest(false)
	_show_hero()
	hud.say("Deck %d: %d cards" % [player.current_deck + 1, hud.cards_in_deck()])
	if _deck_from_town:
		_deck_from_town = false
		_back_to_town()
	_sync_rest()


# ------------------------------------------------------------- the walk --

## Walk to [param tile] (the way is found); true when there is a way. The
## place the hero stands on is visited again. Not while a pane holds the
## screen (ruling A: the small map's click under a pane walks no one).
func walk_to_tile(tile: Vector2i) -> bool:
	if walk == null or modal() or _town_aside != "":
		return false
	_chase = -1
	if tile == player.tile() and not walk.is_walking():
		# THE ENTRY LATCH [ours] (the bug pass of part B): the place the hero
		# arrived at and still stands on opens again — our QoL; 1997 entered a
		# place only as the hero stepped onto it — but not as a new arrival: no
		# creature is pushed back again, the town's arrival is not run again, a
		# ruled town keeps the creature it drew. A place the hero stands on
		# but never arrived at (a walk stopped on it by a meeting or the news,
		# a teleport onto it, a town just freed) is arrived at now.
		_again = tile == _entered_tile
		var pane := visit(tile)
		_again = false
		return pane != null
	var going := walk.walk_to(tile)
	if going:
		glide_home()
		# THE LAST INPUT WINS [ours] (a play-tester's report, 2026-11-05): a
		# key still held as the click walks walks no one until pressed
		# again, and is no half of the next key's diagonal.
		_disarm_keys()
	return going


## [QoL] GO FOR THE CREATURE in slot [param slot] (0.60.18; the owner,
## 2026-11-05: *"Can we actively engage the creature if clicking with the
## mouse in it or walking straight into it?"*): one the hero sees, walked
## to as a click walks, the way found again each tick it has moved ([method
## _follow_chase]); within [constant WorldCreatures.BUMP] of it they meet.
## True when the hero sets out.
func engage(slot: int) -> bool:
	if walk == null or modal() or _town_aside != "":
		return false
	var held := WorldLairs.held_in(player, slot)
	if not WorldCreatures.is_creature(held) or not _sees(slot):
		return false
	if not walk.walk_to(Vector2i(int(held["x"]) / 32, int(held["y"]) / 32)):
		return false
	_chase = slot
	glide_home()
	_disarm_keys()
	return true


## Whether the hero sees the creature in slot [param slot] ([method
## WorldCreatures.seen]).
func _sees(slot: int) -> bool:
	for creature in WorldCreatures.seen(player):
		if int(creature["slot"]) == slot:
			return true
	return false


## THE CHASE GOES ON (each tick, before the hero's step): the way found
## again to the tile the creature stands on when it is not the walk's; the
## chase given up when the creature is gone or out of sight, the hero
## walking on to where it was last seen.
func _follow_chase() -> void:
	if _chase < 0:
		return
	var held := WorldLairs.held_in(player, _chase)
	if not WorldCreatures.is_creature(held) or not _sees(_chase) or walk.by_keys:
		_chase = -1
		return
	var tile := Vector2i(int(held["x"]) / 32, int(held["y"]) / 32)
	if not walk.is_walking() or walk.destination != tile:
		walk.walk_to(tile)


## The world's clock run for [param seconds]: a tick every
## [constant HeroWalk.TICK] in 1997's order (shandalar.c 625–655) — the
## hero's step and the land they pass explored, the footsteps, the place
## walked to visited (1997 entered a town within the step), the roaming
## slots ([WorldCreatures]: refilled, walked, met, crying), then the clock
## on ([method HeroWalk.end_tick]). A lair reached is entered, a creature
## met: the tick stops there. A siege's news brought by the step
## ([method HeroWalk.take_news]) stops it before the creatures: the rest
## of the tick waits for the news to be read ([method show_news]).
func advance(seconds: float) -> void:
	if walk == null:
		return
	_tick_left += seconds
	var ticks := 0
	# The view on the hero follows the walk; looked away, it glides back
	# ([method glide_home]) — a controller's walk, a look while walking.
	var follow := view.camera == view.hero
	while _tick_left >= HeroWalk.TICK and ticks < MOST_TICKS:
		_tick_left -= HeroWalk.TICK
		ticks += 1
		_follow_chase()
		var walking := walk.is_walking()
		if walk.step():
			world.explore_around(player.tile())
			Quests.note_heading(player)
		soundscape.tick(walk)
		if walking and follow:
			view.camera = Vector2(player.position)
		elif walking and not _homing():
			glide_home()
		# The keys' walk arrives at every place it steps onto, as 1997's did
		# (adventure_input.c 835–846); a click's at the place walked to.
		var reached := walking and ((walk.by_keys and walk.at_middle)
			or not walk.is_walking() and player.tile() == walk.destination and _chase < 0)
		var news := walk.take_news()
		if not news.is_empty():
			# 1997 showed the news inside the hero's step, the creatures
			# not yet moved: the tick waits for it.
			_tick_held = true
			show_news(news, reached)
			break
		if _rest_of_tick(reached):
			break
	if ticks == MOST_TICKS:
		_tick_left = 0.0
	if ticks > 0:
		# The creatures moved under a still pointer: the sword follows them.
		_point_again(true)
		# Not while the tick waits for the news: the place that step reached
		# is entered first ([method _after_news]) — a letter delivered on its
		# last day, not failed for the news read before it (the bug pass of
		# part B, q3-3; 1997 entered the town inside the step).
		if not _tick_held:
			_check_quest()
		_show_hero(true)
		view.queue_redraw()
		if _map.visible:
			_map.queue_redraw()


## THE TICK'S SECOND HALF, after the hero's step: the place walked to
## visited ([param reached] the step reached it) — [QoL: only the place
## walked to; 1997 entered every town stepped on, and a way found for the
## hero would wander into towns not chosen; the keys' walk enters every
## place it steps onto, as 1997's did, and stops there (its heading
## dropped, adventure_input.c 846)], the creatures resting that
## tick [ours: 1997 walked them after the town, already pushed back] — or
## the roaming slots ([WorldCreatures]: refilled, walked, met, crying); a
## lair reached entered, a creature met; then the clock on. True when the
## clock's run stops here (a place opened, a lair, a meeting).
func _rest_of_tick(reached: bool) -> bool:
	var opened := reached and visit(player.tile()) != null
	if opened and walk.by_keys:
		# The keys' next tile is not walked on to once the place is left.
		walk.stop()
	var slots := {} if opened else WorldCreatures.tick(player, _chase)
	_cry(slots.get("cries", []))
	var met := int(slots.get("met", -1))
	if met >= 0:
		view.camera = Vector2(player.position)
		if String(slots["kind"]) == "lair":
			enter_lair(met)
		else:
			# The clock moves on as the meeting ends ([method
			# _after_meeting]): 1997's meeting held the tick, its stamp is
			# this tick's.
			_tick_held = true
			meet_creature(met)
			if _tick_held and not meeting():
				_tick_held = false
				walk.end_tick()
			return true
	walk.end_tick()
	return opened or met >= 0


# ---------------------------------------------------------- the sieges --

## THE NEWS FLASH ([NewsFlashPane]) of [param news] ([method
## Sieges.on_step], [method Sieges.resolve]), one pane after another over
## the world, which waits under them; the walk stopped [QoL]. News that ends
## the adventure (the Spell of Dominion) loses it at once — nothing is saved
## from then — and its end follows the news ([method show_end]). Read, the
## held tick goes on ([param reached]: the step had reached the walk's
## place, visited then). The pane shown, or null.
func show_news(news: Array, reached := false) -> NewsFlashPane:
	if walk != null:
		walk.stop()
	for one in news:
		_news_queue.append(one)
	_news_reached = _news_reached or reached
	if Sieges.ends(news):
		_lost = true
		# Ironman falls as Dominion is cast, not when its news is read: a
		# window closed over the news must not leave the save standing.
		Ironman.fall(player, "dominion")
	return _next_news()


## Whether a news flash holds the screen.
func news_shown() -> bool:
	return _alive(_news)


## The next news shown; none left, the end when the adventure is lost, else
## the tick that waited goes on.
func _next_news() -> NewsFlashPane:
	if news_shown():
		return _news
	while not _news_queue.is_empty():
		var one: Dictionary = _news_queue.pop_front()
		if String(one.get("kind", "")) == "dominion":
			_news_queue.clear()
			show_end(Array(one.get("lines", [])), "dominion")
			return null
		var pane := NewsFlashPane.new()
		pane.player = player
		pane.news = one
		pane.k = WorldHud.BIG if hud.big else 1.0
		_news = pane
		add_child(pane)
		pane.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
		pane.grow_vertical = Control.GROW_DIRECTION_BOTH
		pane.left.connect(_news_read.bind(pane), CLOSING)
		_hold()
		return pane
	_after_news()
	return null


## A news flash read ([param pane]): the next, or the world again.
func _news_read(_then: String, pane: Variant) -> void:
	if _alive(pane):
		(pane as Node).queue_free()
	if _news == pane:
		_news = null
	_next_news()
	_sync_rest()


## Every news read: the tick that waited for it goes on — the place walked
## to visited, the creatures' turn, the clock on — and the world again.
func _after_news() -> void:
	var reached := _news_reached
	_news_reached = false
	if _tick_held and not _lost:
		_tick_held = false
		_rest_of_tick(reached)
		_check_quest()
	_show_hero()
	view.queue_redraw()
	_sync_rest()


## The quest's deadline looked at ([method WorldStatus.check_quest]): a
## quest run out of time failed, and said beside the panel.
##
## AND SAID IN TIME (GitHub issue #66): once when the way back is about as
## long as the time left, once as the last day begins ([method
## WorldStatus.quest_haste]) — and what a failed quest costs, said as it
## fails: 1997's rule is for good, ours until the hero frees the town.
func _check_quest() -> void:
	var giver := int(player.quest.get("giver", -1))
	var lost := WorldStatus.check_quest(player)
	if lost != "":
		hud.say("%s\n%s%s" % [lost, QUEST_LOST, "\n" + QUEST_LOST_TOWN if Quests.may_forgive(player, giver) else ""])
		return
	var haste := WorldStatus.quest_haste(player)
	if haste == 0:
		return
	var which := [player.quest.get("giver", -1), player.quest.get("deadline", 0)]
	if which != _hastened:
		_hastened = which
		_haste_said = 0
	if haste > _haste_said:
		_haste_said = haste
		hud.say_after(WorldStatus.haste_words(player))


const QUEST_LOST := "Their wise man turns you away from now on. You can still buy and sell cards there."
## And the way back, for a town or a city ([method Quests.forgive]).
const QUEST_LOST_TOWN := "Free them from a siege or a wizard, and they will forgive you."
## The quest last hurried about (its giver and deadline), and how far.
var _hastened: Array = []
var _haste_said := 0


## THE ADVENTURE'S END ([AdventureEndScreen]) with [param lines], the
## 1997 words: the adventure lost — no save from now on, the world never
## runs again —, the end over everything; read, the title, the saves as
## they were ([method leave_unsaved]).
func show_end(lines: Array, cause := "no ante") -> AdventureEndScreen:
	_lost = true
	# IRONMAN: the adventure lost is the hero fallen — the save deleted, the
	# Hall's fallen list told ([method Ironman.fall]; once, whoever calls).
	Ironman.fall(player, cause)
	if walk != null:
		walk.stop()
	if _alive(_end):
		return _end
	_end = AdventureEndScreen.new()
	_end.lines = lines
	add_child(_end)
	_end.closed.connect(leave_unsaved, CLOSING)
	if soundscape != null:
		soundscape.rest(true)
	_hold()
	return _end


## Whether the adventure's end is shown.
func ended() -> bool:
	return _alive(_end)


## Whether the adventure is lost ([method show_end]).
func lost() -> bool:
	return _lost


## The creatures that may cry this tick ([method WorldCreatures.tick]'s
## `cries`): each heard, maybe, from where it stands on the screen
## ([method WorldSoundscape.cry], on its own dice).
func _cry(cries: Array) -> void:
	for one in cries:
		var at := view.drawn_at(Vector2(int(one["x"]), int(one["y"])))
		soundscape.cry(int(one["creature"]), int(one["distance"]), at)


## The tile under [param point] on the view.
func tile_at(point: Vector2) -> Vector2i:
	# Where the land is DRAWN under the point, the glide included.
	var at := view.unproject_drawn(point)
	return Vector2i(floori(at.x / 32.0), floori(at.y / 32.0))


## The place the hero can see and visit at [param tile] ([method
## VisitPane.describe]), or `{}`: on land seen, or a known dungeon drawn on
## land not yet seen [QoL: it is drawn there (the owner's ruling A-1 of
## 2026-10-27, [method WorldClues.on_world]), so the pointer names it too];
## Arzakon's portal wherever it stands ([method AdventureFinale.place_at]).
func place_at(tile: Vector2i) -> Dictionary:
	if player == null or world == null:
		return {}
	# Arzakon's portal, drawn on land not yet seen too (part C).
	var portal := AdventureFinale.place_at(player, tile)
	if not portal.is_empty():
		return portal
	if not world.is_explored(tile.x, tile.y) and DungeonDoors.at(world, tile) < 0:
		return {}
	return VisitPane.describe(player, tile)


## THE PLACE UNDER THE POINTER, KEPT WHILE THE POINTER STAYS ON ITS TILE
## ([method place_at], for [method _hover_world]; the review of 2026-11-21:
## every motion of the mouse, and every frame of a walk under a still
## pointer, described the place whole — a town's pane with its prices and
## trades, a sites plugin's with its pictures and choices — to read its
## name). Asked anew for another tile, when the hero is shown anew for
## anything but the clock's tick ([method _show_hero]: a pane closed, a
## load, a World Magic), when the hero stands on another tile (the lairs
## seen are the ones beside them), and every [constant HOVER_TICKS] ticks
## all the same — so what a tick changed under a resting pointer is named
## within half a second.
func _place_hovered(tile: Vector2i) -> Dictionary:
	if tile != _hover_tile or _hover_stamp != _hover_read or player != _hover_player:
		_hover_tile = tile
		_hover_read = _hover_stamp
		_hover_player = player
		_hover_place = place_at(tile)
		hover_reads += 1
	return _hover_place


## How many ticks of the clock a place under a resting pointer is kept.
const HOVER_TICKS := 8
var _hover_tile := Vector2i(-2, -2)
var _hover_place := {}
var _hover_player: AdventurePlayer
var _hover_stamp := 0
var _hover_read := -1
var _hover_ticks := 0
var _hover_hero := Vector2i(-2, -2)
## How often the place under the pointer was described (the tests).
var hover_reads := 0


## The pointer over [param tile]: the place there ([constant
## WorldCursors.FOR_PLACE]), the walking man elsewhere.
func pointer_for(tile: Vector2i) -> WorldCursors.Kind:
	var place := place_at(tile)
	if place.is_empty():
		return WorldCursors.Kind.WALK
	return WorldCursors.FOR_PLACE.get(String(place["kind"]), WorldCursors.Kind.WALK)


func _wear(kind: int) -> void:
	if kind == _pointer:
		return
	_pointer = kind
	if kind < 0:
		WorldCursors.take_off()
	else:
		WorldCursors.wear(kind)


func _exit_tree() -> void:
	_wear(-1)
	# No save is left to a worker by a world that is gone.
	AdventurePlayer.finish_saves()


## THE PLACE UNDER THE POINTER at [param point]: its pointer worn, its kind
## and name floating by it — none while a drag looks around.
func _hover_world(point: Vector2) -> void:
	var tile := tile_at(point)
	# The hover preview's tile ([WorldPath]): none while a drag looks round.
	paths.hover(Vector2i(-1, -1) if _dragged else tile)
	var place := _place_hovered(tile)
	if not _dragged and not view.creature_under(point).is_empty():
		# A creature the hero sees: the sword, and a click goes for it.
		_wear(WorldCursors.Kind.CREATURE)
		hud.hide_place()
		return
	_wear(WorldCursors.FOR_PLACE.get(String(place.get("kind", "")), WorldCursors.Kind.WALK))
	if place.is_empty() or _dragged:
		hud.hide_place()
	else:
		hud.show_place(String(place["name"]), String(place["subtitle"]), point)


## THE POINTER LOOKED AT AGAIN when the land moved under it — a walk, a
## look, a zoom, a leap: the place now under a still pointer named and its
## pointer worn, as a motion would, while the pointer rests on the world.
## The pointer is where its last event put it ([member _pointer_seen]), not
## the system's mouse (the 0.50.66 bug campaign, h2-4): a pad's or a
## finger's pointer moves no mouse ([TouchControls], "NO OS POINTER
## MOVES"), and the preview, the place's name and the pointer worn
## followed the hidden mouse whenever the view moved.
func _point_again(creatures_moved := false) -> void:
	if _world_waits():
		return
	var looked := Vector3(view.camera.x, view.camera.y, view.zoom)
	if looked == _pointed and not creatures_moved:
		return
	_pointed = looked
	var under := get_viewport().gui_get_hovered_control()
	if under == view or under == self:
		_hover_world(_pointer_seen if _pointer_seen.is_finite() else get_local_mouse_position())


## Look by [param pixels] on the screen.
func look(pixels: Vector2) -> void:
	var p := pixels / view.zoom
	view.camera += Vector2(p.x / 4.0 - p.y / 2.0, p.x / 4.0 + p.y / 2.0)
	var limit := float(ShandalarWorld.TILES * 32)
	view.camera = view.camera.clamp(Vector2(-256, -256), Vector2(limit + 256, limit + 256))
	view.queue_redraw()


## The zoom set at once (a pinch, a test); an eased zoom under way is
## given up.
func set_zoom(value: float) -> void:
	_zoom_goal = 0.0
	view.zoom_goal = 0.0
	view.zoom = clampf(value, WorldView.ZOOM_MIN, WorldView.ZOOM_MAX)
	view.queue_redraw()


## THE ZOOM EASED one notch — [param out] or in, [constant ZOOM_STEP] —
## from where it is going ([constant ZOOM_EASE]), so three quick notches go
## as far as three slow ones, each to the zoom the jump went to. The view
## draws the land for the further out of the zoom and its goal ([member
## WorldView.zoom_goal]): one drawing covers the whole ease out, as many as
## the jump made.
func zoom_step(out: bool) -> void:
	var from := zoom_goal()
	var goal := clampf(from / ZOOM_STEP if out else from * ZOOM_STEP, WorldView.ZOOM_MIN, WorldView.ZOOM_MAX)
	if goal == view.zoom:
		set_zoom(goal)
		return
	_zoom_goal = goal
	view.zoom_goal = goal


## Where the zoom stands once the eased zoom is done.
func zoom_goal() -> float:
	return _zoom_goal if _zoom_goal > 0.0 else view.zoom


## Whether an eased zoom is under way.
func zooming() -> bool:
	return _zoom_goal > 0.0


## The eased zoom's frame: [param delta] seconds of the way.
func _ease_zoom(delta: float) -> void:
	if _zoom_goal <= 0.0:
		return
	var now := exp(lerpf(log(view.zoom), log(_zoom_goal), 1.0 - exp(-ZOOM_EASE * delta)))
	if absf(now / _zoom_goal - 1.0) <= ZOOM_NEAR:
		now = _zoom_goal
		_zoom_goal = 0.0
		view.zoom_goal = 0.0
	view.zoom = now


## The view on the hero at once (a test, a fresh start); [method
## glide_home] glides there.
func back_to_hero() -> void:
	_home_from = Vector2.INF
	view.camera = view.hero
	view.queue_redraw()


## [QoL] THE WAY BACK TO THE HERO (the owner, 2026-12-09: *"If we are
## scrolled far and user/player start moving the hero either by mouse
## click or arrow buttons the view should smoothly return to hero no?"*):
## a walk begun — a click, a creature gone for, the walking keys, a
## controller's — with the view looked away glides it back over
## [constant HOME_SECONDS], easing in on the hero as they walk, then it
## follows them as before; Space glides back too. From more than
## [constant HOME_SCREENS] screens away it leaps to a screen away first.
## Looking again (W A S D, a drag, the edge) takes the view over; an
## arrival, a meeting or a leap puts it on the hero at once, as before.
## It was a jump before.
func glide_home() -> void:
	_edge_mouse = false
	_edge_rest = 0.0
	if view.camera == view.hero:
		_home_from = Vector2.INF
		return
	if _homing():
		return
	var from := view.camera
	var off := (view.drawn_at(from) - view.drawn_at(view.hero)).length()
	var far := maxf(view.size.x, view.size.y) * HOME_SCREENS
	if off > far:
		from = view.hero + (from - view.hero) * (far / off)
	_home_from = from
	_home_t = 0.0
	_home_at = from
	view.camera = from
	view.queue_redraw()


## Whether the view is gliding back to the hero.
func _homing() -> bool:
	return _home_from.is_finite()


## The glide's frame: [param delta] seconds of the way, eased out (fast
## first, slow onto the hero); given up when something else moved the view.
func _glide_home(delta: float) -> void:
	if not _homing():
		return
	if view.camera != _home_at:
		_home_from = Vector2.INF
		return
	_home_t = minf(1.0, _home_t + delta / HOME_SECONDS)
	if _home_t >= 1.0:
		_home_from = Vector2.INF
		view.camera = view.hero
	else:
		var eased := 1.0 - pow(1.0 - _home_t, 3.0)
		view.camera = _home_from.lerp(view.shown_hero(), eased)
		_home_at = view.camera
	view.queue_redraw()


## The glide ended on the hero at once (a pane over the world).
func _end_glide() -> void:
	if _homing():
		back_to_hero()


## THE JOURNAL WALKED ON THE MAP ([method WorldMap.walk_journal]). Not while
## a pane holds the screen — but from the hero's pane opened inside a town,
## on the map over the town.
func walk_journal() -> void:
	if _town_aside == "hero":
		# The hero's pane over a town: its journal on the map over the town.
		hud.close_panels()
		_town_back()
		map_in_town()
		if _map.visible:
			_map.walk_journal()
		return
	if modal():
		return
	hud.close_panels()
	if not _map.visible:
		toggle_map()
	_map.walk_journal()


## THE MAP (the frame's scroll, M, F2) opened or closed. Not while a pane
## holds the screen (ruling A) — but inside a town ([method map_in_town]),
## whose pane comes back as the map closes.
func toggle_map() -> void:
	if modal():
		return
	_map.visible = not _map.visible
	# The map is a whole screen, as 1997's was: the panel and its panes
	# rest under it.
	hud.visible = not _map.visible
	if _map.visible and _map.mode == WorldMap.Mode.JOURNAL:
		_map.show_mode(WorldMap.Mode.MAIN)
	_dragging = false
	hud.hide_place()
	guides.visible = not _map.visible and not guides.targets.is_empty()
	_arrival.visible = not _map.visible and arrival != ""
	if _map.visible:
		_wear(-1)
	_map.queue_redraw()
	if not _map.visible and _town_aside == "map":
		# Opened from inside a town: the town again.
		_town_back()


func _process(delta: float) -> void:
	_sync_rest()
	if world == null:
		return
	_ease_zoom(delta)
	_arrival_under_panes()
	if _leave_after and not modal() and _town_aside == "":
		# A held duel's Return to main menu taken once it was over ([method
		# leave_after_panes]): what it brought seen, saved and left.
		_leave_after = false
		if not _lost:
			leave()
		return
	if _entered_tile.x >= 0 and player != null and player.tile() != _entered_tile:
		_entered_tile = Vector2i(-1, -1)
	if _map.visible or modal():
		_disarm_keys()
		_end_glide()
		_edge_rest = 0.0
		# The world waits under it; what a pane changes — food bought, a card
		# sold, an amulet paid, a meeting's tribute, a link lost to the news —
		# shows on the panel at once (the playtest of part B, P4-5: under a
		# meeting it lagged until the meeting was over). Not under a duel's
		# screen, which hides the panel.
		if (visiting() or meeting() or news_shown()) and not _duel_held:
			hud.refresh_numbers()
		# The hero stands where the last tick left them, not a step short.
		view.frame(1.0, delta * WorldHud.pace())
		paths.frame(true)
		return
	if walk != null:
		walk.keyed = _keyed_way()
	advance(delta * WorldHud.pace())
	# A walk's last step opened a place's pane this tick: the world waits
	# from now, as above, and the pointer is not read again under the pane
	# (the bug pass after the campaign, r3-1: the place's name and its
	# pointer came back beside the pane).
	if _world_waits():
		view.frame(1.0, delta * WorldHud.pace())
		paths.frame(true)
		return
	# THE GLIDE [QoL]: the clock ticks every [constant HeroWalk.TICK], the
	# hero and the view slide between its ticks ([method WorldView.frame]).
	_glide_home(delta)
	view.frame(_tick_left / HeroWalk.TICK, delta * WorldHud.pace())
	_look_with_keys(delta)
	_look_at_edges(delta)
	_point_again()
	# The path arrows last, with the view where this frame draws it.
	paths.frame(false)


## W A S D look around [QoL] — the arrows walk, as 1997's did ([method
## _press_walk]; the owner's ruling of 2026-10-29: *"Scrolling the view
## would move to W A S D only, plus the mouse drag"*); Ctrl+S saves, so
## with Ctrl held they never look down. While the hero's pane is open W
## and D are the pane's — W the Wizards, D closes it (J the Journal), as
## 1997's stats screen took them (adventureStats.c 136–138; the owner's
## ruling C-3) — so they look no more until it closes, nor while the key
## that closed it is still held ([member _pane_letters]); A and S still do.
func _look_with_keys(delta: float) -> void:
	for code in _pane_letters.duplicate():
		if not Input.is_key_pressed(code):
			_pane_letters.erase(code)
	if Input.is_key_pressed(KEY_CTRL):
		return
	var pane := hud.hero_shown()
	var w := Input.is_key_pressed(KEY_W) and not pane and not KEY_W in _pane_letters
	var d := Input.is_key_pressed(KEY_D) and not pane and not KEY_D in _pane_letters
	var direction := Vector2.ZERO
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1
	if d:
		direction.x += 1
	if w:
		direction.y -= 1
	if Input.is_key_pressed(KEY_S):
		direction.y += 1
	if direction != Vector2.ZERO:
		look(direction.normalized() * LOOK_SPEED * delta)


## [QoL] THE EDGE OF THE SCREEN LOOKS (the owner, 2026-12-09: *"if user
## goes to the very edge of the map with the cursor the overworld should
## scroll in that direction"*, then *"Yes do it and as a setting"*): the
## pointer resting [constant EDGE_REST] seconds in the screen's outer
## [constant EDGE_BAND] pixels looks that way at the keys' speed
## ([constant LOOK_SPEED]), a corner both ways. Only a real mouse that
## moved since the last walk began (a finger's tap or a controller's
## pointer leaves the pointer where it was; so does the click that sent
## the hero), in the window that has the focus, over the land itself (not
## a pane, the panel or the small map at the edge), while the hero stands
## (a walk's view follows them), nothing is dragged and no pane or the
## options are open. The options' "Edge scrolling" switches it ([method
## WorldHud.edge_scroll_wanted]), on until switched off.
func _look_at_edges(delta: float) -> void:
	var way := edge_way(_pointer_seen, size) if _edge_may() else Vector2.ZERO
	if way == Vector2.ZERO:
		_edge_rest = 0.0
		return
	_edge_rest += delta
	if _edge_rest >= EDGE_REST:
		look(way.normalized() * LOOK_SPEED * delta)


## The way the edge under [param at] looks on a screen of [param screen]:
## -1, 0 or 1 across and down; nothing off the screen.
static func edge_way(at: Vector2, screen: Vector2) -> Vector2:
	var way := Vector2.ZERO
	if not at.is_finite() or not Rect2(Vector2.ZERO, screen).has_point(at):
		return way
	if at.x < EDGE_BAND:
		way.x = -1.0
	elif at.x >= screen.x - EDGE_BAND:
		way.x = 1.0
	if at.y < EDGE_BAND:
		way.y = -1.0
	elif at.y >= screen.y - EDGE_BAND:
		way.y = 1.0
	return way


func _edge_may() -> bool:
	if not _edge_mouse or _edge_out or _edge_unfocused or _dragging or _homing():
		return false
	if not WorldHud.edge_scroll_wanted() or hud.options_shown():
		return false
	if walk != null and walk.is_walking():
		return false
	var under := get_viewport().gui_get_hovered_control()
	return under == view or under == self


## A pointer's event, for the edge: a real mouse's motion arms it; a
## finger's events and a controller's pointer disarm it.
func _edge_seen(mouse: InputEventMouse) -> void:
	if mouse.device in [InputEvent.DEVICE_ID_EMULATION, _TOUCH_LAYER.SYNTH_DEVICE,
			_PAD_LAYER.SYNTH_DEVICE]:
		_edge_mouse = false
	elif mouse is InputEventMouseMotion:
		_edge_mouse = true


func _gui_input(event: InputEvent) -> void:
	if _map.visible or modal():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_dragging = true
				_dragged = false
				_press_spent = false
				_pressed_at = button.position
			else:
				_dragging = false
				# A press let go where it was made is a click: walk there —
				# unless it closes the options, the hero's pane or the keys,
				# as a click outside a menu does (issue #32: a tap beside the
				# hero's pane set the hero walking under it, out of sight).
				if not _dragged and not _press_spent and not hud.close_panels():
					var creature := view.creature_under(button.position)
					if creature.is_empty() or not engage(int(creature["slot"])):
						walk_to_tile(tile_at(button.position))
				_press_spent = false
		elif button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
			# THE RIGHT CLICK: the options at the pointer — 1997's right
			# button on the world opened its "Will you ..." menu (`@STARTUP`
			# 1: Save, Load, Quit, the deck, the map, the city list, the
			# clues, the stats, the wizards; adventure_input.c 31–94), whose
			# entries the options hold (the owner's ruling C-4). Again closes.
			_dragging = false
			hud.hide_place()
			hud.toggle_options_at(button.position)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_step(false)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_step(true)
	elif event is InputEventMagnifyGesture:
		# A pinch on a touchpad or a touchscreen zooms.
		set_zoom(view.zoom * (event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		# Two fingers sliding on a touchpad look around.
		look((event as InputEventPanGesture).delta * PAN_STEP)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging and motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			_dragging = false
		if _dragging:
			if not _dragged and motion.position.distance_to(_pressed_at) > CLICK_SLOP:
				_dragged = true
			if _dragged:
				look(-motion.relative)
		# The pointer moved: the hover preview may show again ([member
		# WorldPath.quiet]).
		paths.quiet = false
		_hover_world(motion.position)


## The world's keys ([constant WorldHud.KEYS] says them): the arrows, Home,
## PgUp, PgDn, End and the keypad walk ([method _press_walk]), M or F2 the
## map, F1 the deck, F3 the cities, F4 the clues, F5 the hero, F6 the
## wizards, the top row's 1–5 a World Magic, N the small map, H the keys, L
## the saved adventures, Ctrl+S quicksaves and Ctrl+L quickloads ([method
## quick_load]), Space stops the walk and comes
## back to the hero, + and − zoom; Escape or Q closes what is open, else
## asks "Ready to Quit?". A pane that holds the screen hears its own keys
## (ruling A) — but a town's own pane lets M, F2, F5 and Ctrl+S open over
## it ([method _town_key], taken before this); the map takes its own
## ([method _map_key], ruling B). For a
## moment after the last pane closed ([constant AFTER_PANE_MS], the
## shield's) the world hears none of them: the playtest of part B (H2-1,
## P1-1) — Escape reads a news flash and goes on at every spoils' picture,
## so one press too many saved and left for the title unasked, and a digit
## cast a World Magic. A walking key pressed anew goes through it (the
## 0.50.66 bug campaign, h2-2: one pressed in that half second and held
## walked no one until pressed again): it neither closes nor casts, and a
## key held through the close sends only its repeats, which still walk no
## one ([method _disarm_keys]). Under the map its keys act as ever (none
## leaves).
func _unhandled_input(event: InputEvent) -> void:
	if _leaving or modal():
		return
	if not _map.visible and Time.get_ticks_msec() < _shield_until and not _fresh_walk_key(event):
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _map.visible:
			toggle_map()
		else:
			_close_or_ask()
		return
	# The world map's actions ([constant Controls.WORLD_ACTIONS]): a key or
	# a controller's button each, as the player bound them.
	var action := Controls.world_action(event)
	if event is InputEventJoypadButton:
		if _map.visible:
			# Over the map its own button closes it and the Quickslot saves.
			if action == "world_map":
				toggle_map()
			elif action == "world_quicksave":
				quick_save()
			else:
				return
		elif not _world_act(action):
			return
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _map.visible:
		if action == "world_map" and key.keycode != KEY_M:
			# The map's key given another key closes it as M did.
			toggle_map()
			get_viewport().set_input_as_handled()
		elif not Controls.world_key_retired(key):
			_map_key(key)
		return
	if WALK_KEYS.has(key.keycode):
		if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
			return
		get_viewport().set_input_as_handled()
		_press_walk(key.keycode)
		return
	if _world_act(action):
		get_viewport().set_input_as_handled()
		return
	if Controls.world_key_retired(key):
		# A key the player took off its action answers no more.
		return
	match key.keycode:
		KEY_M, KEY_F2:
			toggle_map()
		KEY_F1:
			open_spellbook()
		KEY_F3:
			show_city_list()
		KEY_F4:
			show_clues()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if key.ctrl_pressed or key.alt_pressed or key.meta_pressed: return
			# The top row's digits only: the keypad's walk ([constant
			# WALK_KEYS]), as 1997's did.
			cast(key.keycode - KEY_0)
		KEY_N:
			hud.show_minimap(not hud.minimap_shown())
		KEY_F5:
			toggle_hero()
		KEY_F6:
			toggle_wizards()
		KEY_H:
			toggle_help()
		KEY_L:
			if key.ctrl_pressed:
				quick_load()
			else:
				open_load()
		KEY_Q:
			_close_or_ask()
		KEY_S:
			if key.ctrl_pressed:
				quick_save()
			else:
				return
		KEY_SPACE:
			stop_and_back()
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			zoom_step(false)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom_step(true)
		_:
			return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------ the controller --

## The group the pad layer asks about the D-pad ([constant
## PadControls.WALK_GROUP]) — said here by its word so the world needs no
## autoload to be read.
const PAD_WALK_GROUP := "pad_dpad_walkers"
## The board's steps on which its direction keys walk ([DungeonPane]).
const BOARD_WALK_STEPS: Array[String] = ["idle", "walking"]


func _enter_tree() -> void:
	add_to_group(PAD_WALK_GROUP)
	set_meta(&"pad_wheel", true)    # the pad's right stick is its wheel ([PadScroll])
	if not child_entered_tree.is_connected(_pad_pane_opened):
		child_entered_tree.connect(_pad_pane_opened)


## A pane opened over the world: a controller's pointer goes to its first
## choice ([PadFocus]), once the pane has its place.
func _pad_pane_opened(node: Node) -> void:
	if node is Control and (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
		_pad_pane_ready.call_deferred(weakref(node))


func _pad_pane_ready(pane: WeakRef) -> void:
	var top := pane.get_ref() as Control
	if top == null or not is_inside_tree() or _top_pane() != top:
		return
	var first := _first_choice()    # as X's, where its choices are there already
	if first != null:
		top.set_meta(PadFocus.FIRST, first)
	PadFocus.opened(top)


## The pad layer (the `PadControls` autoload), or null.
func _pad_layer() -> Node:
	return get_node_or_null(^"/root/PadControls") if is_inside_tree() else null


## THE D-PAD IS THE WORLD'S NOW (campaign 2026-11-26; the one rule the pad
## layer asks, [method PadControls.dpad_walks]): true on the FREE world —
## no pane, question, map, options, hero's pane, keys' help, card reader,
## popup or text field has the buttons — and on a dungeon's or a castle's
## board while the hero is free to step. There the D-pad types the arrow
## keys, so the hero walks as the keys walk them ([method _press_walk],
## [method DungeonPane._held_way]); everywhere else it hops the pointer
## from button to button.
func pad_dpad_walks() -> bool:
	if not is_inside_tree() or not is_visible_in_tree() or _leaving or _lost \
			or player == null or walk == null or hud == null:
		return false
	var held := get_viewport().gui_get_focus_owner()
	if held is LineEdit or held is TextEdit:
		return false
	if UiChrome.window_open(get_viewport()):
		return false
	if reader != null and reader.is_open():
		return false
	if on_board():
		return _board.visible and VisitPane.on_top(_board) and _board.get(&"_done") != true \
			and str(_board.get(&"step")) in BOARD_WALK_STEPS
	if _world_waits():
		return false
	return not (hud.options_shown() or hud.hero_shown() or hud.help_shown())


## One of the world map's actions done on the free world ([constant
## Controls.WORLD_ACTIONS]): the map, the hero's pane, the walk stopped,
## the options, the Quickslot. False for none of them (`First choice` is a
## pane's, [method _pad_in_pane]).
func _world_act(action: String) -> bool:
	match action:
		"world_map":
			toggle_map()
		"world_hero":
			toggle_hero()
		"world_stop":
			stop_and_back()
		"world_menu":
			hud.hide_place()
			hud.toggle_options()
		"world_quicksave":
			quick_save()
		_:
			return false
	return true


## A CONTROLLER'S BUTTON [param pad] (pressed) WHILE A PANE HOLDS THE SCREEN
## — heard before the pane ([method _input]), as a town's keys are ([method
## _town_key]). Over a town's own pane the map's and the hero's buttons
## open over it and the Quickslot saves; the hero's pane over a town closes
## on its own button or on cancel (B). In any pane `First choice` ([method
## _pad_confirm]) and the card reader's button (R3: the card under the
## pointer, as a right click reads it). Not in the deck builder, a duel or
## the reader, which hear their own. True when it was taken.
func _pad_in_pane(pad: InputEventJoypadButton) -> bool:
	if _leaving or hud == null:
		return false
	var action := Controls.world_action(pad)
	if _town_aside == "hero":
		if action == "world_hero" or pad.is_action_pressed("ui_cancel"):
			hud.close_panels()
			_town_back()
			return true
		return false
	if town_on_top():
		match action:
			"world_map":
				map_in_town()
				return true
			"world_hero":
				hero_in_town()
				return true
			"world_quicksave":
				quick_save()
				return true
	if building() or _duel_held or not modal() or (reader != null and reader.is_open()):
		return false
	if action == "world_confirm":
		return _pad_confirm()
	if action == "" and Controls.pressed(pad, "duel_read"):
		var layer := _pad_layer()
		return layer != null and layer.tap(MOUSE_BUTTON_RIGHT)
	return false


## FIRST CHOICE (X): in a text field of a pane, its Enter (a save's name
## taken as it stands — a pad types none); else the pad's pointer put on
## the first choice of the pane on top ([method _first_choice]), and with
## the pointer already there, that choice taken. Only with the pad pointer
## on. True when something was done.
func _pad_confirm() -> bool:
	var layer := _pad_layer()
	if layer == null or not layer.is_active():
		return false
	var held := get_viewport().gui_get_focus_owner() as LineEdit
	if held != null and is_ancestor_of(held):
		held.text_submitted.emit(held.text)
		return true
	var first := _pad_first(layer)
	if first == null:
		return false
	if layer.is_on(first):
		return layer.tap()
	return layer.point_at(first)


## X's choice on the pane on top: the pane's own where it has one (`pad_first`:
## a list's row, the shop's first card, then Choose, Yes or Buy — never the
## Never mind or the Done a pick would be given up by, [QoL] sa-2), else
## [method _first_choice].
func _pad_first(layer: Node) -> Control:
	var pane := _top_pane()
	if pane != null and pane.has_method("pad_first"):
		var own: Variant = pane.call("pad_first", layer)
		if own is Control and is_instance_valid(own) and (own as Control).is_visible_in_tree():
			return own as Control
	return _first_choice()


## The pane on top of the world: its last shown child that stops the
## pointer, the world's own parts aside; null on the free world.
func _top_pane() -> Control:
	var own: Array = [_shield, hud, view, _map, reader, paths, guides, _arrival]
	for i in range(get_child_count() - 1, -1, -1):
		var pane := get_child(i) as Control
		if pane == null or not pane.visible or pane.is_queued_for_deletion() \
				or pane.mouse_filter != Control.MOUSE_FILTER_STOP or own.has(pane):
			continue
		return pane
	return null


## The first choice of the pane on top: the first button of its choices'
## row where it has one, else its first button; null for none.
func _first_choice() -> BaseButton:
	var pane := _top_pane()
	if pane == null:
		return null
	var choices: Variant = pane.get(&"_choices")
	if is_instance_valid(choices) and choices is Control and (choices as Control).is_visible_in_tree():
		var chosen := _first_button(choices as Node)
		if chosen != null:
			return chosen
	return _first_button(pane)


static func _first_button(node: Node) -> BaseButton:
	var button := node as BaseButton
	if button != null and button.is_visible_in_tree() and not button.disabled:
		return button
	for child in node.get_children():
		var found := _first_button(child)
		if found != null:
			return found
	return null


## Whether [param event] is a walking key pressed anew ([constant
## WALK_KEYS]): not a repeat of one held.
static func _fresh_walk_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and WALK_KEYS.has(key.keycode)


## A WALKING KEY [param code] PRESSED on the free world (the owner's ruling
## of 2026-10-29: *"The arrow keys (and the keypad's 8 directions, two
## arrows for a diagonal) would walk the hero step by step while held, no
## pathfinding; clicks keep walking with pathfinding"*): the hero walks a
## tile at a time the way of the keys held ([constant WALK_KEYS], two
## arrows a diagonal), a click's way given up ([method HeroWalk.key_toward]),
## at the 1997 pace through the world's own tick ([method advance]: the
## food, the clocks, the creatures, every place stepped onto arrived at);
## let go, the hero stops on the middle of the tile under way. The view
## goes back to the hero, as a click's walk takes it. With the options
## open the press closes them and walks no one, as a click on the land
## does.
func _press_walk(code: int) -> void:
	if walk == null or player == null or hud.close_options():
		return
	# The keys pressed before it, still held, and it.
	for held in _walk_keys.duplicate():
		if held == code or not Input.is_key_pressed(held):
			_walk_keys.erase(held)
	_walk_keys.append(code)
	_chase = -1
	walk.key_toward(_way_of(_walk_keys))
	paths.quiet = true
	if _dragging:
		_press_spent = true
	glide_home()
	_show_hero()


## THE WAY THE WALKING KEYS HELD POINT (1–8; 0 for none), every frame the
## world runs ([method _process]): the keys let go are forgotten; none with
## Ctrl held (Ctrl+S saves) or while the options are open (a key held as
## they open is forgotten, as under a pane).
func _keyed_way() -> int:
	for code in _walk_keys.duplicate():
		if not Input.is_key_pressed(code):
			_walk_keys.erase(code)
	if hud.options_shown():
		_walk_keys.clear()
	if _walk_keys.is_empty() or Input.is_key_pressed(KEY_CTRL):
		return 0
	return _way_of(_walk_keys)


## The world's way (1–8) of the walking keys [param codes] together — two
## against each other cancel, 0.
static func _way_of(codes: Array[int]) -> int:
	var on_screen := Vector2i.ZERO
	for code in codes:
		on_screen += WALK_KEYS.get(code, Vector2i.ZERO) as Vector2i
	return int(SCREEN_WAYS.get(on_screen.sign(), 0))


## THE WALKING KEYS FORGOTTEN while the world waits (a pane, the map): the
## keys' walk under way ends on its tile's middle once the world runs
## again, and a key still held walks no one until it is pressed again (as
## [member _pane_letters] wait to be let go).
func _disarm_keys() -> void:
	_walk_keys.clear()
	if walk != null:
		walk.keyed = 0


## ESCAPE OR Q: what the panel has open closed (its panes, the options, the
## keys), else "Ready to Quit?" ([method ask_quit]).
func _close_or_ask() -> void:
	if not hud.close_panels():
		ask_quit()


## READY TO QUIT? (Escape or Q with nothing open; 1997's `@SHUTDOWN`,
## adventure_input.c 311–324 — the owner's ruling C-1 of 2026-10-27):
## "Yes." saves and leaves for the title ([method leave]); "No." or Escape
## stays — a walk under way goes on, as 1997's way held through its
## question; Save and Load put the question away and open the ten slots
## ([method save_now]) or the saved adventures ([method open_load]) [ours]. [ours: 1997 wrote its slot 3 after the question whatever the
## answer; here staying saves nothing — the save made as the hero left the
## last place stands.] The world waits while it is asked. Not while a pane
## holds the screen. The question shown, or null.
func ask_quit() -> QuitAsk:
	if _alive(_quit_ask):
		return _quit_ask
	if player == null or modal():
		return null
	var asked := QuitAsk.new()
	asked.k = WorldHud.BIG if hud.big else 1.0
	_quit_ask = asked
	add_child(asked)
	PaneStyle.centre(asked)
	asked.answered.connect(func(leave_now: bool) -> void:
		if _alive(asked):
			asked.queue_free()
		_sync_rest()
		if leave_now:
			leave(), CLOSING)
	asked.chose.connect(func(what: String) -> void:
		if _alive(asked):
			asked.queue_free()
		_sync_rest()
		if what == "save":
			save_now()
		else:
			open_load(), CLOSING)
	_hold()
	return asked


## Whether "Ready to Quit?" is asked.
func quit_asked() -> bool:
	return _alive(_quit_ask)


## THE WIZARDS (F6, the options' "Wizards (F6)"): the hero's pane on its
## Wizards tab ([method WorldHud.toggle_wizards]) — 1997's F6 opened the
## wizards' window (`ShowStatsWindow(0, −1)`, adventure_input.c 373–396).
## Not while the world waits.
func toggle_wizards() -> void:
	if _world_waits():
		return
	hud.toggle_wizards()


## SPACE: the walk stopped — 1997's Space set the way to none and the hero
## stood (adventure_input.c 328–353) — and the camera back on the hero, as
## Space brought it back before [1997 + ours].
func stop_and_back() -> void:
	_chase = -1
	if walk != null and (walk.is_walking() or walk.by_keys):
		# The keys' walk too: a key still held walks again once pressed
		# again, and is no half of the next key's diagonal.
		walk.stop()
		_disarm_keys()
		_show_hero()
	glide_home()


## THE KEYS WHILE THE MAP IS UP (ruling B: the map is a whole screen, as
## 1997's was): its own ([method WorldMap.key] — its maps, City Info, Done)
## and Ctrl+S and Ctrl+L act; no other key reaches the world under it.
func _map_key(key: InputEventKey) -> void:
	if key.ctrl_pressed and key.keycode in [KEY_S, KEY_L]:
		if key.keycode == KEY_S:
			quick_save()
		else:
			quick_load()
		get_viewport().set_input_as_handled()
	elif _map.key(key.keycode):
		get_viewport().set_input_as_handled()


## Opt-in developer launcher only; the normal exported debug template is not
## permission to teleport. This flag lives for the process and is never saved.
static var debug_campaign := false

static func _debug_port_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return (key != null and key.pressed and not key.echo and key.ctrl_pressed and key.shift_pressed
		and not key.alt_pressed and not key.meta_pressed
		and (key.keycode in [KEY_2, KEY_KP_2] or key.physical_keycode == KEY_2))

## The land the tester's teleport goes to for [param hero] (adventure
## plugins, 2026-11-10): the first plugin the campaign ticked that is
## installed and valid; "" for none.
static func debug_port_land(hero: AdventurePlayer) -> String:
	if hero == null:
		return ""
	for row: Variant in hero.adventures:
		if row is Dictionary and AdventureExpansions.known(String(row.get("id", ""))):
			return String(row["id"])
	return ""


## What stops the tester's teleport for [param hero], "" when nothing does:
## the tester's own line, never the island's words (0.60.13 bug campaign,
## h4-3) — no plugin ticked, its card pack not the campaign's, or not
## enabled.
static func debug_port_refusal(hero: AdventurePlayer) -> String:
	var land := debug_port_land(hero)
	if land == "":
		return "Debug: tick an adventure plugin when embarking first."
	for pack in AdventureExpansions.pack_ids(land):
		if not AdventurePacks.selected(hero, pack):
			return "Debug: select %s when embarking first." % AdventurePacks.title(pack)
	if not AdventureExpansions.enabled(land):
		return "Debug: enable %s in Options first." % " and ".join(AdventureExpansions.pack_ids(land).map(AdventurePacks.title))
	return ""


func _debug_port_pressed(event: InputEvent) -> bool:
	if not debug_campaign or Ironman.on(player) or not _debug_port_key(event): return false
	if player == null or hud == null: return true
	if _leaving or modal():
		hud.say("Debug: close the current encounter or window before teleporting.")
		return true
	var refusal := debug_port_refusal(player)
	if refusal != "":
		hud.say(refusal)
		return true
	if not AdventureRegions.mainland(player):
		if not AdventureRegions.travel(player, AdventureRegions.MAINLAND):
			hud.say("Debug: no mainland return map is available.")
			return true
	AdventureExpansions.initialize(player)
	var land := debug_port_land(player)
	var point: Array = player.world.expansion.get("entries", {}).get(land, [])
	if point.size() != 2:
		hud.say("Debug: no harbor for %s was found on this map." % AdventureExpansions.label(land, player))
		return true
	var port := Vector2i(point[0], point[1])
	var landing := port
	for delta in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
		var tile: Vector2i = port + delta
		if (player.world.is_land(tile.x, tile.y) and player.world.tile_flags(tile.x, tile.y) & ShandalarWorld.SITE == 0
				and AdventureExpansions.marker(player.world, tile) == ""):
			landing = tile
			break
	_disarm_keys()
	walk.stop()
	player.position = landing * 32 + Vector2i(16, 16)
	player.entered_tile = Vector2i(-1, -1)
	player.step = 0
	if _map.visible: toggle_map()
	hud.close_panels()
	show_player(player)
	player.world.explore_around(port)
	player.tracked_task = "mainland/voyage:" + land if not player.regions.has(land) else ""
	player.log_event("debug", "Teleported near the departure harbor for %s." % AdventureExpansions.label(land, player))
	_show_hero()
	view.camera = view.hero
	view.queue_redraw()
	hud.say("Debug: the harbor for %s is nearby — visit it to sail." % AdventureExpansions.label(land, player))
	return true
