class_name DeckBuilderScreen
extends Control
## THE DECK BUILDER — `@SHELLSCREEN_TOOLS` (`Program/UIStrings.txt:13`):
## *"&Deck Builder:Build or Modify decks."*
##
## The 1997 Deck Builder was a separate module (`Program/Deckdll.dll`), so
## unlike the duel there is no C source to read. What survives is the
## ART (imported by tools/import_original.py), the STRING TABLES and the
## MANUAL's chapter 10, "Building Your Decks" — and between them they
## specify the screen completely. s30's `game/screens/edit_deck.go` is the
## structural reference: its collection/deck split, its count badges, its
## filter toggles and its deck statistics are all ported here.
##
## WHERE THE STRINGS COME FROM, corrected by the audit pass (2026-08-31):
## every deck-builder tag this screen quotes lives in **Menus.txt**, not
## in `UIStrings.txt`, and the genuine 1997 copy is
## `s30/assets/text/Menus.txt` — `shandalar-src/Program/Menus.txt` is
## Manalink-updated (it renames Gold to Multicolored, rewrites `@ABILITY`
## into modern keywords and deletes `@ARTISTNAMES`). The two exceptions
## are `@SHELLSCREEN_TOOLS` and `@GAUNTLETERRORS`, which really are in
## `UIStrings.txt`. `Program/Text.res` is Manalink-modified too and is not
## a 1997 witness for any of this.
##
## THE REGIONS, in the manual's own words and its figure's callouts:
##
##   Deck Header  "At the top left corner of the screen is the Deck Header
##                box… the title of your deck is displayed."
##   Showcase     "Off to the left — the giant card — is the Showcase.
##                Whatever card the mouse cursor is hovering over is
##                displayed here."
##   Deck         "The largest area of the screen contains the deck you're
##                working on. Cards are represented in miniature."
##   Filters      "Between the Inventory and Deck areas are four sets of
##                Filter buttons."
##   Inventory    "Along the bottom of the screen, in the Inventory area,
##                is every card you can put into a deck — every Magic: The
##                Gathering card included in the game!"
##
## Every component here is one the project already had: [MiniCard] draws
## every small card, [CardPreview] is the Showcase, [OriginalDialog]
## supplies the 1997 buttons, labels and modal chrome, and [CardArea] is
## the shared surface the Deck and the Inventory both are.
##
## WHAT WE DELIBERATELY DID NOT PORT FROM s30: its card COLLECTION and its
## gold economy (`Drop to Sell`, `SalePrice`) — those belong to the
## adventure layer, which does not exist yet, and the standalone Deck
## Builder never had them either: *"there are few restrictions on the
## contents of your dueling deck. Any deck you can dream up, you can build
## and play."* Our Inventory is the whole implemented pool.
##
## THE INVENTORY THEREFORE DOES NOT DEPEND ON THE DECK, and the audit pass
## made the screen act like it: [method refresh] redraws the deck, and
## [method _refresh_inventory] walks the 800-card pool only when
## [member DeckFilter.revision] has moved. Putting a card in the deck used
## to re-filter and re-sort the whole pool and rebuild the page — 30 ms a
## click.
##
## ------------------------------------------------------------------------
## THE SCREENSHOT PASS (2026-08-31) restyled every region of this screen to
## the owner's own 1997 screenshot of the in-Shandalar Deck screen. What
## the screenshot changed, region by region:
##
##   ground        the whole screen is `deck_tile_slate` (Dektile4's navy
##                 weave), not the olive Dektile1 s30 tiles. The olive tile
##                 stays imported: it is the ground the WARM row of
##                 `deck_slot_plaques` belongs on, and the two pair up.
##   Deck area     a QUILT — every slot carries a carved 1997 mana
##                 watermark (CardArea.slot_plaques)
##   command bar   moved from the top of the screen to the BOTTOM of the
##                 deck area, where the screenshot puts it, and cut to the
##                 five buttons that fit there
##   Filters       ONE row of medallions, not four labelled columns
##   Inventory     ONE row of cards at 1:1, not two rows of miniatures
##
## WHAT THE SCREENSHOT COULD NOT SETTLE, and how it was resolved: the 1997
## bar is `Stats (60 cards) | Deck1 | Deck2 | * Deck3 * | Done` and this
## screen has thirteen commands. Rather than drop nine of them or bolt a
## modern toolbar on, the bar keeps its five 1997 buttons and the rest go
## behind `Deck` — the era's own right-click mini-menu, which the deck
## surface has always offered and which `@FILTERS` proves the original
## itself could show or hide ("Main menu buttons On/Off").
##
## ------------------------------------------------------------------------
## THE SECOND AUDIT PASS (2026-08-31) drove the restyled screen end to end.
## What it found, all of it pinned by a test that failed first
## (tests/ui/test_deck_builder.gd, "SECOND AUDIT PASS"):
##
##   `@SAVE`'s YES DID NOT SAVE, and could write the wrong deck to disk.
##     `Save deck` is not one step — it can stop to ask `@DECKEXISTS` or
##     to send the player to `Deck Info` for a name — and
##     [method _confirm_discard] called it, got nothing back and threw the
##     deck away immediately. It now takes a continuation and runs it only
##     once the file is written ([method _save_deck]).
##   DIALOGS STACKED AND WERE NOT MODAL. Five openers had no one-at-a-time
##     guard, and [OriginalDialog] draws no blocker of its own, so a click
##     that missed the panel landed on the cards underneath. Every dialog
##     now goes up through [method _show_dialog].
##   `Exit deck builder` THREW AWAY THE OTHER SLOTS. Three decks are held
##     and every prompt looked only at the one on the surface
##     ([method _confirm_discard_all]).
##   A REFUSED CHANGE ATE THE UNDO STEP ([method _remember]).
##
## and it recovered TWO 1997 COMMANDS from the deck-builder tags BESIDE
## `@DECKSURFACE_STANDALONE` — `Extra Cards` (`@EXTRACARDSDIALOG`) and
## `Move by color out of deck` (`@DECKSURFACE_ADVENTURE` + `@GROUPMOVE`).
## See [constant MENU_COMMANDS].
##
## [QoL] MARKS EVERY DIVERGENCE FROM 1997 in this file, per the project's
## standing convention. The list, with the reasoning at each site: the deck
## SLOTS' in-memory switching and `Copy deck to`, UNDO and REDO, ADD BASIC
## LANDS, the extended STATS graphs, the two EXPORT formats, deck NOTES, the
## Inventory's already-placed badge and its card's own mini-menu (see
## [method _open_card_menu]), `Filters` (`@LONGLIST`'s Select All /
## Clear All on a strip the original gave no such button), the CLICKABLE
## legality line, the keyboard shortcuts, and — since the proxy pass
## (2026-09-01) — `Import deck` and `Add proxy card`.
##
## ------------------------------------------------------------------------
## THE PROXY PASS (2026-09-01). A deck can now name a card this game does
## not implement and still be read, built, saved and LOOKED AT: the name
## becomes a [ProxyCard], drawn as a card-sized piece of plain paper
## ([ProxyFace]) with the word `proxy` where its rules text goes. Two new
## mini-menu entries reach it — `Import deck` (a file, or a pasted
## decklist) and `Add proxy card` (the deliberate stand-in) — and they end
## in the same [method DeckModel.add_proxy] as each other.
##
## SUCH A DECK CANNOT BE DUELLED WITH, and this screen says so before
## anything else it might say: [method _refresh_legality] leads with
## [method DeckModel.proxy_problem], naming every card that has to be
## replaced. The refusal that MATTERS is not here, though — it is at the
## duel's own doors (`game/setup_screen.gd`, `DeckLab/simulate.gd`), and
## [ProxyCard]'s class doc lists all of them.

## `@DECKSURFACE_STANDALONE` (`s30/assets/text/Menus.txt:169`) — the deck
## surface's mini-menu, verbatim minus its Windows accelerator markers and
## minus the one entry that is application chrome rather than a setting
## (`Minimize`). `Clear deck` swaps to `Restore deck` once something has
## been cleared, exactly as `@DECKCLEAR_RESTORE` provides for.
##
## **`Music` AND `Sound Effects` ARE BACK** (2026-09-02). They were dropped
## here as "application chrome" along with `Minimize`, which was wrong:
## `Minimize` is a window command, but these two are the 1997 game's ONLY
## audio settings and this menu is the ONLY place it put them — there is no
## options screen anywhere in the original, and the deck builder persists
## them by name (`cfg_write_int(global_cfg_music ? 1 : 0, "Music")`,
## `shandalar-src/src/deck/deckdll.cpp:1296`). They tick like the checked
## menu items they are (`CHECKMENU_IF(popup, RES_MAINMENU_MUSIC,
## global_cfg_music)`, `deckdll.cpp:6085`) and they write the same two
## [Settings] keys the `[QoL]` Options screen shows — one value, one
## storage, two views.
##
## `Stats` is the one entry NOT from that tag: the original reached the
## statistics window from a button under the deck area (*"Clicking on the
## leftmost button gives you a rundown of quite a few useful statistics
## about the deck you're working with"*), and named it `@STATSDIALOG` —
## "Stats". We put it in the same row as the rest.
## [constant EXTRA_COMMANDS] are [QoL] and are marked as such in the
## mini-menu itself, so a player can see at a glance which entries the 1997
## program had and which it did not.
const COMMANDS: Array[String] = [
	"New deck", "Load deck", "Save deck", "Consolidate duplicate cards",
	"Clear deck", "Sort deck", "Stats", "Music", "Sound Effects",
	"Exit deck builder",
]

## The two entries above that are SETTINGS rather than commands: they show
## their state and toggle it, the way `CHECKMENU_IF` marked them in 1997.
const CHECKED_COMMANDS := {
	"Music": "music_enabled",
	"Sound Effects": "sound_enabled",
}
## TWO MORE 1997 COMMANDS, from the deck-builder tags NEXT TO
## `@DECKSURFACE_STANDALONE` rather than inside it — which is why they are
## a list of their own and not an edit to the verbatim one above. The
## second audit pass (2026-08-31) found both by reading the whole
## deck-builder run of `s30/assets/text/Menus.txt` instead of only the one
## tag, and neither is a [QoL] invention:
##
## - `Extra Cards` — `@EXTRACARDSDIALOG` (Menus.txt:36-40) is a DIALOG with
##   an action: *"Extra Cards / There are too many of the following Cards
##   in your deck. / Remove Extra Cards / Edit Deck"*. The screen already
##   said the sentence on its legality line and then left the player to
##   find and cut every stack by hand; the 1997 dialog cuts them.
## - `Move by color out of deck` — `@DECKSURFACE_ADVENTURE` (:194-197) with
##   `@GROUPMOVE`'s own picker (:25-32, *"Select Which Color(s) to Move"*,
##   Black / Blue / Green / Red / White / Artifact). Out transfers exactly,
##   and recolouring a deck is the gesture it exists for.
## - `Move by color into deck` — the pair's first line (the owner,
##   2026-10-28: *"Move by color INTO deck"*). 1997 offered it where the
##   Inventory is a COLLECTION (the adventure: every copy of the colour not
##   in the deck goes in, `move_colors_fromto_global_deck`), and so does
##   this builder under any pool — the hero's cards, a sealed deal, a
##   draft, AutoDeck's pool. Over the whole library, where a colour is two
##   hundred names, it takes [QoL] what the Inventory SHOWS: one copy of
##   each card of the colour the deck does not hold yet — "put what I am
##   looking at in the deck" — and the dialog says so ([method
##   _group_move_scope]). The colour's basic land comes in with it only in
##   the adventure ([method _group_move_brings_lands]).
const MENU_COMMANDS: Array[String] = [
	"Extra Cards", "Move by color into deck", "Move by color out of deck",
]
## [QoL] The commands this screen adds. They share the mini-menu with
## [constant COMMANDS] and are listed after it.
##
## `Filters` opens `@LONGLIST`'s own `Select All` / `Clear All`
## ([constant FilterBar.ALL_MENU]) — 1997 WORDS for a control the 1997
## filter strip did not have, which is a divergence and marked like one.
## It is on the strip too, on a right-click over any medallion that has no
## sub-menu of its own; it is here as well because a command a player
## cannot find is a command they do not have.
## `Import deck` and `Add proxy card` are the proxy pass's two entries
## (2026-09-01) and both are `[QoL]` on the same evidence: `grep -a` over
## `Program/UIStrings.txt`, `Program/Text.res`, `Program/prompts*.txt` and
## the genuine 1997 `s30/assets/text/Menus.txt` finds neither "import" nor
## "paste" nor "proxy" anywhere. The original moved decks by copying
## `.dck` files in DOS — which is exactly why `@DECKLOADERROR` and
## `@DECKEXISTS` are about file names — and its Inventory was the cards
## the game HAS, so it had nothing to stand in for a card it did not.
const EXTRA_COMMANDS: Array[String] = [
	"Undo", "Redo", "Big cards", DRAG_COMMAND, "Filters", "Add basic land", "Add proxy card", "Copy deck to",
	"Deck notes", "Sideboard", "Import deck", "Export deck", "Booster Draft",
]
## [QoL] AUTODECK (2026-09-18), the mini-menu's FIRST line and
## the one lettered in [constant UiChrome.CHOSEN] gold — the owner asked
## for *"a top menu entry ... emphasized color in the menu"*. It opens
## [AutoDeckWindow]; the deck it builds arrives by [method
## _take_auto_deck] and its pool sits under the pool medallion
## ([member _pool_button]). Not in [constant EXTRA_COMMANDS] because it
## is not one line among the rest: it has its own place and its own
## colour, and [DraftBuilder] leaves it out altogether — a draft builds
## from the dealt cards by hand, that being the game.
const AI_COMMAND := "AutoDeck"

## [QoL] The heading over the format analysis, in the three places that
## report it: the legality line, the Stats window and the save dialog. Ours
## — the 1997 program had no equivalent, since it classified a deck and
## printed the answer rather than saying what was wrong with it.
const FORMAT_WARNING := "%d card%s break%s the tournament rules (four copies, the restricted list, the banned list):"

## [QoL] The `[Settings]` key the bar's `Rarity` switch keeps its state
## under, so the marks a player asked for are there next time. Off by
## default: the 1997 screen lettered nothing on a card.
const RARITY_SETTING := "deck_rarity_marks"
## [QoL] Whether the mini cards wear their mana cost — see [member CardArea.show_cost].
const COST_SETTING := "deck_cost_marks"
## On until the player says otherwise (the owner, 2026-12-28, GitHub issue
## #32): since it stands at the bottom left it covers no art.
const COST_AT_FIRST := true
## [QoL] A TAP ONLY SHOWS A CARD, A DRAG MOVES IT (GitHub issue #32: "too
## easy to accidentally add or remove cards … all it takes is one tap"; the
## owner, 2026-12-28). Until the player says otherwise in the Deck menu, so
## for a finger ([constant TouchControls.SYNTH_DEVICE]) and not for a mouse,
## on one machine that has both too; the player's word is for every pointer.
## See [method _only_looks].
const DRAG_COMMAND := "Drag to move cards"
const DRAG_SETTING := "deck_drag_moves"
## [QoL] The order the deck is shown in, one of [constant DeckModel.ORDERS]
## (issue #32), and the Inventory's, one of [constant FilterBar.SORT_ID].
const DECK_ORDER_SETTING := "deck_order"
const LIST_ORDER_SETTING := "deck_builder_sort"
## [QoL] The filters as they were left ([method DeckFilter.remembered]).
const FILTER_SETTING := "deck_builder_filter"
## The deck's orders as its window lists them, and as the menu's line and
## the message say them.
const ORDER_WORDS := {
	DeckModel.ORDER_TYPE: ["Type, then cost", "by type"],
	DeckModel.ORDER_COST: ["Casting cost", "by cost"],
	DeckModel.ORDER_COLOR: ["Color", "by color"],
	DeckModel.ORDER_NAME: ["Name", "by name"],
	DeckModel.ORDER_ADDED: ["As added", "as added"],
}
## Said as a builder opens with filters left on.
const FILTERS_KEPT := "Your last filters are still on"
## [QoL] Duel-sized Showcase, on by default; a saved classic choice still wins.
const BIG_CARDS_SETTING := "deck_big_cards"
## [QoL] The Sealed Deck window's four numbers, remembered between visits
## the way the two switches above are — see [member sealed].
const SEALED_SETTINGS := {
	"boosters": "sealed_boosters", "starters": "sealed_starters",
	"free_lands": "sealed_free_lands", "extras": "sealed_extras",
}
## Whether `Done` in the sealed window clears the deck first, remembered.
const SEALED_FRESH_SETTING := "sealed_fresh_deck"
## [QoL] The Sealed Deck window's card pool — the sets its packs are
## dealt from, remembered the way the four numbers are (2026-09-25, the
## owner: *"Sealed deck tournament simulation needs a card pool selection
## similar as AutoDeck. (So tournaments for a specific set can be
## simulated)"*). Absent, every set in play — the whole library, which
## is what the window dealt from before it had a pool of its own.
const SEALED_SETS_SETTING := "sealed_sets"
## [QoL] The Extras window's switches — the 1997 originals, Pack 1 and
## each expansion pack — remembered between visits and across restarts
## the way the marks above are (2026-09-17 playtest: *"if user selects
## only 1997, then in next opening of the deck builder only 1997 should
## be selected"*). One dictionary, `{"original": bool, "pack1": bool,
## "sets": {code: bool}}` — see [method _extras_state].
const EXTRAS_SETTING := "deck_builder_extras"
## The Extras window's height at most, and its parts ([method _extras_height]).
const EXTRAS_H := 720.0
const EXTRAS_CHROME := 155.0
const EXTRAS_ROW := 78.0

const MARGIN := 8.0
const HEADER_H := 50.0
const LEFT_W := 252.0
## The well's lettering ([method _well_label], [method _say]): the dark
## inset under the Showcase takes pale text, and its warning is a light
## warm red rather than the deep red that read on the old pale face.
const WELL_INK := Color(0.96, 0.96, 0.93)
const WELL_WARNING := Color8(244, 150, 128)
const SHOWCASE_SCALE := 0.80
## The Inventory: ONE row of cards plus its scroll bar, which is what the
## 1997 screenshot shows and roughly a fifth of its screen. Every card on
## this screen is [constant MiniCard.SIZE] — the deck area's 0.85 came out
## in the third audit pass (see [CardArea]'s header), so there is no scale
## constant here any more.
const INVENTORY_H := MiniCard.SIZE.y + CardArea.BAR_THICKNESS + 12.0
## The command bar along the bottom of the deck area.
const COMMAND_BAR_H := 26.0
## [QoL] THE SIDEBOARD STRIP — one row of cards with its scroll bar,
## carved out of the bottom of the deck area and named on its own bar row
## ([member CardArea.title]), so naming it costs no card height at all.
##
## WHAT IT COSTS, stated rather than hidden, in the same voice the deck
## area's own 1:1 decision is stated in ([CardArea]): at 1280x800 the deck
## area drops from 7x5 = 35 slots to 7x4 = 28. A forty-card deck is a
## dozen distinct cards and still fits on one page; a two-hundred-unique
## deck is eight pages instead of six. The alternative was a MODE — one
## surface showing either pile — and a mode is exactly the thing the
## owner's first rule forbids: *"a card in the sideboard must never be
## confusable at a glance with a card in the main deck."*
const SIDEBOARD_H := MiniCard.SIZE.y + CardArea.BAR_THICKNESS + 4.0
## `@DECKNUMBERS` — how many deck slots the 1997 bar carries.
const SLOTS := 3

var deck := DeckModel.new()
var filter := DeckFilter.new()

## How many times the whole pool has been walked. The Inventory costs a
## filter + a sort over 800 cards, so this is the number a performance
## test watches (tests/ui/test_deck_builder.gd).
var filter_passes := 0

var _pool: Array[CardData] = []
## `Restore deck` — *"brings back the last deck you cleared."* Null until
## something has been cleared.
var _cleared: DeckModel = null
## `Sort deck` — the order the Deck area and the sideboard show their cards
## in, remembered ([constant DECK_ORDER_SETTING]).
var deck_order := DeckModel.ORDER_TYPE
## Has this deck changed since it was last saved or loaded? `@SAVE` —
## "Do you wish to save %s?" — is only asked when it has.
var _dirty := false
## The [member DeckFilter.revision] the Inventory currently shows.
var _drawn_revision := -1

## [QoL] THE THREE DECK SLOTS the 1997 command bar carries
## (`@DECKNUMBERS`, and `Dekbtn1-3` is their art). In Shandalar they are
## the three decks the adventure lets you carry; here they are three
## WORKING decks you can flip between without a save-and-load round trip,
## which is the gesture a builder repeats most while trying a variant. The
## slots live for the session only — `Save deck` is still what writes a
## file, and switching a MODIFIED slot away asks `@SAVE` first, exactly as
## every other way of leaving a deck does.
var _slots: Array[DeckModel] = []
var _slot_dirty: Array[bool] = []
var _slot := 0
var _slot_buttons: Array[Button] = []

## [QoL] UNDO AND REDO over the deck's contents, a history deep. The
## screen's most destructive gesture is a right-click, which takes a whole
## column out at once — twenty-nine Black Lotus in one click, with nothing
## but a status line to say so — and Undo began as one step for exactly
## that: "put that back", a second Undo putting it back again. The owner
## ruled the written proposal for more (2026-10-28: *"Redo + deeper
## undo"*): `Add basic land`, `Remove Extra Cards` and the two colour moves
## are each a large change, and two mistakes in a row could not both be
## taken back. Now every change is a step, [constant UNDO_DEPTH] of them
## kept, newest last; Undo walks back through them and Redo forward again
## (Ctrl+Z, and Ctrl+Y or Ctrl+Shift+Z), and a new change after an Undo
## drops the steps Redo would have walked, as everywhere else. Each step is
## the whole deck as it was ([method DeckModel.duplicate_model], at most
## 200 names in either pile), so a hundred of them are a few hundred
## kilobytes at worst. `Clear deck`, a load, a new deck, an import, a fresh
## sealed deal and a slot switch still start the history afresh: `Restore
## deck` is the clear's own undo, and a step must never reach past it.
## `Restore deck` is itself a step ([method _restore_deck]), so Undo after
## it puts back the deck it replaced and never an older one.
const UNDO_DEPTH := 100
## `{deck: DeckModel, what: String}` — the deck before each change and the
## change's own words, oldest first; and what Undo took back, newest last.
var _undo_steps: Array[Dictionary] = []
var _redo_steps: Array[Dictionary] = []
## The deck Undo would put back, null for none. Setting it to null forgets
## the whole history, both ways — what the commands that replace the deck
## do.
var _undo: DeckModel:
	get:
		return null if _undo_steps.is_empty() else _undo_steps[-1]["deck"] as DeckModel
	set(value):
		_undo_steps.clear()
		_redo_steps.clear()
		if value != null:
			_undo_steps.append({"deck": value, "what": ""})
## The words of the change Undo would take back ("" for none).
var _undo_label: String:
	get:
		return "" if _undo_steps.is_empty() else String(_undo_steps[-1]["what"])

var _showcase: CardPreview
var _fullscreen_card: FullscreenCard
var _variant_button: Button
const VARIANT_BUTTON_SIZE := 32.0
var _printing_count := 0
var _drawn_printings: Dictionary = {}
var _big_cards := true
## [QoL] The Showcase's proxy face — the enlarged [ProxyFace], stacked in
## the same slot as [member _showcase] and shown instead of it.
var _proxy_showcase: ProxyFace
var _deck_area: CardArea
## [QoL] The third card surface — see [constant SIDEBOARD_H].
var _sideboard_area: CardArea
var _inventory: CardArea
var _header_slab: Button
var _header_label: Label
var _command_row: HBoxContainer
## The bar's `Stats (N cards)` button. Held rather than looked up by name:
## [method refresh] runs on every card click and did a scene-tree search
## for it every time.
var _stats_button: Button
## [QoL] The bar's `Rarity` switch — see [member CardArea.show_rarity].
var _rarity_button: Button
## [QoL] The bar's `Cost` switch — see [member CardArea.show_cost].
var _cost_button: Button
## [QoL] The dice medallion at the bar's left end — see [member sealed].
var _dice_button: Button
## [QoL] THE POOL MEDALLION, beside the dice (2026-09-18): the card pool
## AutoDeck last built from, so the player can go on building
## from it by hand. Down and lit while that pool is the one in force
## ([member sealed] is [member _auto_pool]); up, a click puts it in force
## again, or opens the builder when there is no pool yet. See [method
## _on_pool_pressed].
var _pool_button: Button
var _auto_pool: SealedPool = null
## [QoL] THE SEALED DECK POOL IN FORCE, or null while the Inventory is the
## whole library. While it is set the Inventory offers only what the
## packs dealt ([method _refresh_inventory]), a card leaves it as its
## last copy goes into the deck, and every door into the deck refuses a
## copy the pool did not deal ([method _sealed_refusal]). The dice
## medallion stays down for as long as it is set. See [SealedPool] for
## the packs and [method _open_sealed_window] for the door.
var sealed: SealedPool = null
var _left_column: VBoxContainer
var _left_scroll: ScrollContainer
var _well: PanelContainer
var _stats_label: Label
## A flat 1997 choice line, not a Label — it is clickable ([QoL], see
## [method _open_the_complaint]).
var _legality_label: Button
var _count_label: Label
var _status_label: Label
var _clear_button: Button
var _filter_bar: FilterBar
## [QoL] This screen's own sound and its own bed — see [DeckAudio] for the
## five 1997 slots and for which switch wins.
var _audio: DeckAudio
var _music: MusicPlayer
## The Q/Esc menu ([method _open_deck_menu]) while it is up.
var _menu: OriginalDialog = null
var _pack_requirement_notice: Control = null
## The Extras switches as last written to [constant EXTRAS_SETTING], so a
## refresh that moved none of them writes nothing — see [method _remember_extras].
var _saved_extras: Dictionary = {}
var _bar_ground: Control
var _side_ground: Control
var _status_timer := 0.0
## True while THIS builder turned `auto_accept_quit` off and so answers
## the window's close request itself ([method _enter_tree]).
var _holds_window_close := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_big_cards = bool(Settings.get_value(BIG_CARDS_SETTING, true))
	deck_order = String(Settings.get_value(DECK_ORDER_SETTING, DeckModel.ORDER_TYPE))
	if not DeckModel.ORDERS.has(deck_order):
		deck_order = DeckModel.ORDER_TYPE
	CardRegistry.ensure_loaded()
	for card_name in CardRegistry.all_names():
		_pool.append(CardRegistry.get_card(card_name))
	_restore_extras()
	_restore_filter()
	for _i in SLOTS:
		_slots.append(DeckModel.new())
		_slot_dirty.append(false)
	deck = _slots[0]
	# BEFORE ANY REGION THAT MAKES A NOISE — the Filter strip takes a
	# reference to it as it is built.
	_audio = DeckAudio.new()
	add_child(_audio)
	_build_grounds()
	_build_header()
	_build_showcase()
	_build_deck_area()
	_build_sideboard_area()
	_build_command_bar()
	_build_filters()
	_build_inventory()
	for area: CardArea in [_deck_area, _sideboard_area, _inventory]:
		area.only_looks = _only_looks
		area.card_looked.connect(_on_card_looked)
	_apply_rarity_marks(bool(Settings.get_value(RARITY_SETTING, false)))
	_apply_cost_marks(bool(Settings.get_value(COST_SETTING, COST_AT_FIRST)))
	_layout()
	_before_first_fill()
	refresh()
	_refresh_inventory()
	# (Where the typed name is looked for is no filter of its own.)
	if _saved_filter.size() > int(_saved_filter.has("search_rules")):
		_say(FILTERS_KEPT)
	_start_music()
	CardPacks.changed.connect(_on_card_packs_changed)
	CardPacks.rescanned.connect(_on_card_packs_changed.bind("", false))
	set_process(true)


## THE SEAM BEFORE THE FIRST FILL (adventure campaign fix pass 2026-10-23,
## h5-10). Called once by [method _ready], with every region built and
## laid out, just before the first [method refresh] and
## [method _refresh_inventory] draw the deck and the Inventory. The
## ordinary builder opens on an empty deck over the whole library and has
## nothing to do here.
##
## A builder that opens on decks and cards of its own ([AdventureBuilder])
## puts them in place HERE, not after `super._ready()`. Done after, the
## first fill had already filtered and sorted the whole library and drawn
## its first page — 20 ms an opening over the 897 cards of 1997, 120 ms
## with every card pack on, plus the art of nine cards nobody would see on
## the session's first opening — only for the builder to throw that page
## away for its own cards. Done here, each surface is filled once, from
## what the builder really opens on.
func _before_first_fill() -> void:
	pass


## THE DECK BUILDER HAS MUSIC, AND IT IS ONE BED, LOOPING.
## `init_sounds_and_music` (`shandalar-src/src/deck/deckdll.cpp:2040-2056`)
## opens the deck builder by loading one track —
##
##     sprintf(path, "Sound\\LocMus%d.wav", RANDRANGE(1, 19));
##     sound_init(path, 1);          // slot 1, and set_sound_loop(1, 1)
##
## — and loops it (`sound_init` calls `SND_SetSndMarker(num, 1)` at
## `:2029`). `RANDRANGE` is inclusive at both ends (`:746`), so the range
## is LocMus1..LocMus19; LocMus0 belongs to the adventure's own preload
## list, which is why the manifest stops at 19.
##
## **WHAT CHANGED ON 2026-09-04, and why the random pick went.** The
## owner's playtest: *"Deck builder: only the first song you now use
## should loop over."* This screen used to draw one of the nineteen at
## random and hand it to [method MusicPlayer.play_key], which under the
## default `shuffle` choice then played that bed and twenty-six others
## after it. Two things were wrong with that at once — the bed was a
## different tune every time the screen opened, and it did not stay.
##
## So the bed is [method MusicLibrary.single_for]'s: the FIRST of the
## nineteen the player actually has, in the library's own order, looped
## for as long as the screen is up. "First" is the library's order and not
## the shuffle's, because a shuffle's first track names nothing you can
## come back to. A player who picked one track under Options -> Music
## still gets that track — the choice is honoured, and it is the only
## thing that can displace the default bed.
##
## Silent for a player who has not imported the original's `Sound/` folder
## — [MusicPlayer] treats a missing id as silence — and silent headless.
func _start_music() -> void:
	# The shell's bed stops at this door: this screen has a bed of its own
	# and starts it against silence (`game/shell_music.gd`).
	ShellMusic.stop()
	_music = MusicPlayer.new()
	add_child(_music)
	_apply_music_switch()


## Start or stop the bed to match the two switches ([DeckAudio.music_on]).
## Called on every change of either, so unticking the box stops the tune
## that is playing behind the menu rather than at the next screen.
func _apply_music_switch() -> void:
	if _music == null:
		return
	if not DeckAudio.music_on():
		_music.stop_music()
		return
	_music.play_one(MusicLibrary.single_for(MusicLibrary.deck_builder_beds()))


## Every region is positioned from the CURRENT size, so the screen follows
## the window instead of freezing at whatever size it first saw. Laid out
## from the bottom up, because the Inventory's height is fixed and
## everything above it takes what is left — which is also why the Filter
## bar's real minimum height is measured rather than assumed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _inventory != null:
		_layout()
	# --- campaign 2026-10 fix-persist (w7-7) ---
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and _holds_window_close and is_inside_tree():
		_on_window_close_request()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
		_claim_window_close(is_visible_in_tree())


## [method refresh] tells [CardPacks] the deck on the surface, for the
## Card Packs page's "the current deck requires Pack 3" warning — and
## nothing ever told it the builder had gone, so Options went on warning
## about a deck nobody had open (2026-10-03).
func _exit_tree() -> void:
	var none: Array[String] = []
	CardPacks.set_current_deck_names(none)
	# --- campaign 2026-10 fix-persist (w7-7) ---
	_claim_window_close(false)


# --- campaign 2026-10 fix-persist (w7-7): the window's close button ---
## THE WINDOW'S CLOSE BUTTON IS AN `Exit game` (whole-game campaign
## 2026-10, w7-7). `Exit game` and `Return to main menu` walk every slot
## with unsaved work through `@SAVE` ([method _confirm_discard_all]), but
## `auto_accept_quit` was on, so the title-bar X, Alt+F4 or Cmd+Q ended
## the process with up to three unsaved decks and no question. While the
## builder is the screen on show it takes the request — the way
## [DraftSession] does — UNLESS the policy was already off when it came
## in: then whoever turned it off (the draft session around a
## [DraftBuilder]) answers the close itself, and this builder neither asks
## nor hands the policy back. Hidden behind another screen (`Booster
## Draft` hides it under [DraftSetup]) it lets the request go, so that
## screen and the draft session it starts keep the close they had: a
## question asked on a hidden builder would hold the window shut with
## nothing to answer.
func _enter_tree() -> void:
	_claim_window_close(is_visible_in_tree())


func _claim_window_close(claim: bool) -> void:
	if claim and not _holds_window_close and get_tree().auto_accept_quit:
		get_tree().auto_accept_quit = false
		_holds_window_close = true
	elif not claim and _holds_window_close:
		_holds_window_close = false
		get_tree().auto_accept_quit = true


## Nothing unsaved: the window goes at once, whatever is open. Unsaved
## work: the same walk `Exit game` takes, and `Cancel` keeps the window. A
## request that arrives while a window is already up (a question, Stats,
## a card viewer) cannot start the walk — one dialog at a time — so it
## says so on the status line rather than vanishing.
func _on_window_close_request() -> void:
	var unsaved := _unsaved_slots()
	if unsaved.is_empty():
		_end_process()
		return
	if _dialog_busy():
		_say("%d deck%s not saved — close the open window first, then close again." % [
			unsaved.size(), " is" if unsaved.size() == 1 else "s are"], true)
		return
	_confirm_discard_all(_end_process)


## Ends the process; a seam so a test can count the close instead.
func _end_process() -> void:
	get_tree().quit()
# --- end campaign fix-persist (w7-7) ---


## The 1997 order, read off the screenshot from the bottom up: the
## Inventory band, the Filter strip above it, then the command bar that
## closes the deck area, then the deck area itself — with the Deck Header,
## the Showcase and the status bar stacked down the left.
func _layout() -> void:
	_set_bars()
	var inv := _inventory_rect()
	_inventory.position = inv.position
	_inventory.size = inv.size
	_bar_ground.position = inv.grow(4.0).position
	_bar_ground.size = inv.grow(4.0).size

	_filter_bar.position = Vector2(MARGIN, inv.position.y - _filter_height() - 5.0)
	_filter_bar.size = Vector2(maxf(0.0, size.x - 2 * MARGIN), _filter_height())

	var deck_rect := _deck_rect()
	_deck_area.position = deck_rect.position
	_deck_area.size = deck_rect.size

	# The sideboard strip closes the deck area's bottom edge, on the
	# Inventory's own teal field rather than the deck's navy quilt — the
	# second of the three cues that say which pile a card is in. Its field
	# has the DECK AREA'S OWN LEFT AND RIGHT EDGES: the quilt above it is
	# laid from the area's edge ([method CardArea._lead]), and two panels
	# stacked on one column read as one column only if their edges agree.
	# (It grows only up and down, a margin for the strip's cards; grown
	# sideways as well it stood three pixels proud of the quilt.)
	var side_rect := _sideboard_rect()
	_sideboard_area.position = side_rect.position
	_sideboard_area.size = side_rect.size
	_side_ground.position = Vector2(side_rect.position.x, side_rect.position.y - 3.0)
	_side_ground.size = Vector2(side_rect.size.x, side_rect.size.y + 6.0)

	# The command bar closes the deck area along its bottom edge — which is
	# now the SIDEBOARD STRIP's bottom edge, not the deck's. Taking it from
	# `deck_rect` put the bar straight through the middle of the strip and
	# hid every `SB` tag behind it; a screenshot caught it and no test
	# could have, which is why this pass took one.
	var bar_left := MARGIN if _bar_under_card() else side_rect.position.x
	_command_row.position = Vector2(bar_left,
		side_rect.position.y + side_rect.size.y + 3.0)
	_command_row.size = Vector2(side_rect.end.x - bar_left, COMMAND_BAR_H)
	# [QoL] The dice medallion: the row's left end, on the row's own centre
	# line, and the row starts after it — see [method _build_command_bar].
	# A HIDDEN MEDALLION TAKES NO ROOM (the smoothness campaign of
	# 2026-12-07): the adventure's builder hides both, and the row stood 68
	# px right of its strip for them — with a town's Sell on it, Done ran
	# past the window's edge at 1280 x 800 and read "Don".
	if _dice_button != null and _dice_button.visible:
		var dice := float(FilterBar.DICE_SIZE)
		_dice_button.position = Vector2(_command_row.position.x,
			_command_row.position.y - (dice - COMMAND_BAR_H) / 2.0)
		_dice_button.size = Vector2(dice, dice)
		_command_row.position.x += dice + 4.0
		_command_row.size.x = maxf(0.0, _command_row.size.x - dice - 4.0)
	# [QoL] The pool medallion, right of the dice, the same way.
	if _pool_button != null and _pool_button.visible:
		var disc := float(FilterBar.DICE_SIZE)
		_pool_button.position = Vector2(_command_row.position.x,
			_command_row.position.y - (disc - COMMAND_BAR_H) / 2.0)
		_pool_button.size = Vector2(disc, disc)
		_command_row.position.x += disc + 4.0
		_command_row.size.x = maxf(0.0, _command_row.size.x - disc - 4.0)

	_header_slab.position = Vector2(MARGIN, MARGIN)
	# AS WIDE AS THE CARD UNDER IT, not the column. The slab took the
	# column's 252 and the Showcase is 240 (a card at [constant
	# SHOWCASE_SCALE]), so the title stood twelve pixels proud of the
	# picture it names — the owner's own crop of 2026-09-06 shows the
	# marble's right edge past the card's. The two are one stack now.
	var card_scale := _showcase_scale()
	_header_slab.size = Vector2(CardPreview.SIZE.x * card_scale, HEADER_H)

	_showcase.position = Vector2(MARGIN, MARGIN + HEADER_H + 6.0)
	_showcase.scale = Vector2.ONE * card_scale
	_proxy_showcase.position = _showcase.position
	_proxy_showcase.scale = _showcase.scale
	# Float over the information area's upper-right, just below the card.
	# No reserved row or gutter: every pre-existing region keeps its layout.
	_variant_button.position = _showcase.position + Vector2(
		CardPreview.SIZE.x * card_scale - VARIANT_BUTTON_SIZE,
		CardPreview.SIZE.y * card_scale + 6.0)
	_variant_button.size = Vector2.ONE * VARIANT_BUTTON_SIZE
	_left_scroll.position = Vector2(MARGIN,
		_showcase.position.y + CardPreview.SIZE.y * card_scale + 6.0)
	_left_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if _big_cards \
		else ScrollContainer.SCROLL_MODE_DISABLED
	_left_scroll.size = Vector2(_left_width(),
		maxf(0.0, _column_foot() - _left_scroll.position.y))
	# Reserve the scrollbar's width in big mode even while it is hidden,
	# so a complaint appearing does not rewrap the whole column.
	var text_width := _left_width()
	if _big_cards:
		text_width -= _left_scroll.get_v_scroll_bar().get_combined_minimum_size().x
	for control in [_left_column, _stats_label, _legality_label, _well]:
		control.custom_minimum_size.x = text_width
	_count_label.custom_minimum_size.x = text_width - 16.0
	_status_label.custom_minimum_size.x = text_width - 16.0
	_left_column.size = Vector2(text_width, 0.0)
	_fit_the_well()


## THE LARGE CARD'S SIZE: the duel's own ("Big cards", the default), the
## classic 0.8 where the player chose it, or — Card view: Dynamic ([CardView],
## issue #32) — as large as the column can hold with its lines under it and
## the command bar still whole.
func _showcase_scale() -> float:
	if not _big_cards:
		return SHOWCASE_SCALE
	if not CardView.dynamic() or _filter_bar == null or _stats_label == null:
		return 1.0
	return maxf(_card_fit(false), _card_fit(true))


## Dynamic: does the command bar run under the card, the screen's whole
## width, instead of beside it? Where that lets the card grow — the
## adventure's bar in a town, Sell on it, leaves none to spare beside it.
func _bar_under_card() -> bool:
	return _big_cards and CardView.dynamic() and _stats_label != null \
		and _card_fit(true) > _card_fit(false)


## The card's size with the command bar beside it, or [param under] it.
func _card_fit(under: bool) -> float:
	var foot := _inventory_rect().position.y - _filter_height() - 5.0
	var wide := size.x - 2.0 * MARGIN - 10.0 - (LEFT_W - CardPreview.SIZE.x * SHOWCASE_SCALE)
	if under:
		foot -= COMMAND_BAR_H + 8.0
		wide -= size.x * 0.5   # the deck keeps half the screen
	else:
		wide -= _command_row.get_combined_minimum_size().x
		for disc: Control in [_dice_button, _pool_button]:
			if disc != null and disc.visible:
				wide -= float(FilterBar.DICE_SIZE) + 4.0
	return CardView.grown(1.0, Vector2(wide, foot - 5.0 - (MARGIN + HEADER_H + 6.0) - 6.0
		- _column_fullest() - _status_label.get_line_height() * 2))


func _left_width() -> float:
	return LEFT_W + CardPreview.SIZE.x * (_showcase_scale() - SHOWCASE_SCALE)


## [QoL] Owner request, 2026-09-13. The pre-change regression kept the
## preview at 0.8, the deck at x=270 and never saved the menu choice.
## A layout change only: leave filters, selection, deck slots and Undo alone.
func _toggle_big_cards() -> void:
	_big_cards = not _big_cards
	Settings.set_value(BIG_CARDS_SETTING, _big_cards)
	_left_scroll.scroll_vertical = 0
	_layout()


## THE WELL YIELDS ITS SECOND LINE BEFORE THE COLUMN OVERRUNS THE STRIP.
## The column under the Showcase is the Stats (up to three lines), the
## complaint (clipped to three) and the well; at the shipping 800 the
## well holds the count line and two lines of message, at 720 it cannot,
## and a message with no room is cut at the baseline — which is what the
## 42px floor did at EVERY height (2026-09-06). Decided on the column at
## its FULLEST rather than on the text of the moment, so the well does
## not grow and shrink as the complaint comes and goes.
func _fit_the_well() -> void:
	if _status_label == null or _filter_bar == null:
		return
	var room := _column_foot() - _left_scroll.position.y
	var line := _status_label.get_line_height()
	var lines := 2 if _column_fullest() + line * 2 <= room else 1
	_status_label.max_lines_visible = lines
	_status_label.custom_minimum_size.y = line * lines


## Where the left column ends: over the Filter strip, or over the command
## bar where that runs under the card.
func _column_foot() -> float:
	return (_command_row.position.y - 8.0 if _bar_under_card() else _filter_bar.position.y - 5.0)


## The lines under the Showcase at their most, the well's message apart.
func _column_fullest() -> float:
	var complaint: float = _legality_label.get_theme_font("font").get_height(
		_legality_label.get_theme_font_size("font_size"))
	return _stats_label.get_line_height() * 3 + complaint * 3 \
		+ _left_column.get_theme_constant("separation") * 2 \
		+ _count_label.custom_minimum_size.y + 12.0


func _filter_height() -> float:
	return maxf(_filter_bar.get_combined_minimum_size().y, FilterBar.ICON_SIZE.y)


## The deck area runs from the top of the screen to the SIDEBOARD strip,
## and from the right edge of the left column to the right margin.
func _deck_rect() -> Rect2:
	var top := MARGIN
	var left := MARGIN + _left_width() + 10.0
	var bottom := _sideboard_rect().position.y - 6.0
	return Rect2(left, top, maxf(0.0, size.x - left - MARGIN),
		maxf(0.0, bottom - top))


## [QoL] The sideboard strip: the deck area's width, one card tall, sitting
## directly above the command bar.
## THE SIDEBOARD SHARES THE DECK'S EDGES, and derives nothing.
##
## An earlier pass put a fourteen-pixel inset here because the deck's
## CARDS appear to start that far right of the deck's GROUND. They do —
## and it is not a constant: `CardArea` CENTRES its block of columns in
## whatever width it is given (`card_area.gd`, `inset := (inner - block)
## / 2`), so the margin is a function of the resolution. Fourteen was
## measured at 1280x800 and is wrong at every other size, which is what a
## 4K television showed (2026-09-06).
##
## So nothing is derived from it. The two GROUNDS take the same left and
## the same width, each area centres its own cards inside its own ground,
## and the seam is straight at any resolution because the two rects are
## the same expression.


func _sideboard_rect() -> Rect2:
	var left := MARGIN + _left_width() + 10.0
	var bottom := _filter_bar.position.y - COMMAND_BAR_H - 8.0
	# The adventure's strip of words in its place has no bar to grow for.
	var tall := SIDEBOARD_H + (_bar_growth() if _sideboard_area.visible else 0.0)
	return Rect2(left, maxf(MARGIN, bottom - tall),
		maxf(0.0, size.x - left - MARGIN), tall)


func _inventory_rect() -> Rect2:
	var tall := INVENTORY_H + _bar_growth()
	return Rect2(MARGIN, size.y - tall - MARGIN,
		maxf(0.0, size.x - 2 * MARGIN), tall)


## THE SCROLL BARS FOR A FINGER ([member CardArea.bar_thickness], issue
## #32): where the game's touch layer is on, every surface's bar is thick
## enough for a fingertip and the Inventory's lies over its cards, away from
## the screen's bottom edge and the phone's own bar there. Under a mouse the
## screen is as it was. Read as the screen is laid out.
func _set_bars() -> void:
	var touch := TouchControls.is_active()
	for area: CardArea in [_deck_area, _sideboard_area, _inventory]:
		area.bar_thickness = CardArea.TOUCH_BAR_THICKNESS if touch else CardArea.BAR_THICKNESS
	_inventory.bar_on_top = touch


## What a finger's scroll bar adds to a strip's height.
func _bar_growth() -> float:
	return CardArea.TOUCH_BAR_THICKNESS - CardArea.BAR_THICKNESS if TouchControls.is_active() else 0.0


# ------------------------------------------------------------ the grounds --

## The screen's own tiled grounds, all 1997. The whole screen is
## `Dektile4`'s navy weave — the screenshot's ground everywhere outside the
## Inventory, including behind the Deck Header and the Showcase — and the
## Deck area's edge is its QUILT's edge ([method CardArea._draw] lays the
## carvings to the area's own bounds). Dekbar1, the dithered teal field, is
## the Inventory's own ground and always was.
##
## (There used to be a second copy of the weave under the deck area, grown
## three pixels past it "so the area reads as a panel with an edge". A
## 32x32 tile laid from a second origin repeats on a different phase from
## the one under it, so the edge it drew was a SEAM — a hard vertical
## line three pixels off the quilt, in the owner's photo of 2026-09-06 —
## and the quilt now reaches the edge on its own.)
##
## (s30 tiles the OLIVE `Dektile1` over its whole edit-deck screen. The
## screenshot is of the real program and it is navy, so navy wins; the
## olive tile stays imported because it is the ground the warm row of
## `deck_slot_plaques` was carved for.)
func _build_grounds() -> void:
	_ground("deck_tile_slate", Color(0.11, 0.13, 0.17), true)
	_bar_ground = _ground("deck_bar_ground", Color(0.16, 0.32, 0.36), false)
	# The sideboard strip wears Dekbar1 — the INVENTORY's teal field, not
	# the deck's navy weave — because a pile that is not the deck should
	# not be standing on the deck's ground.
	_side_ground = _ground("deck_bar_ground", Color(0.16, 0.32, 0.36), false)


func _ground(key: String, fallback: Color, full_rect: bool) -> Control:
	var art := GameSkin.texture(key)
	var node: Control
	if art != null:
		var tile := TextureRect.new()
		tile.texture = art
		# A TILE TILES; A PANEL STRETCHES, and the two are told apart by
		# size rather than by name. `deck_tile_slate` is 32x32 — a scrap
		# of weave meant to repeat, and stretching it to 1150 would be a
		# smear. `Dekbar1` is 1006x198 — a whole painted panel, and TILING
		# it repeats at 1006, which is invisible at the 1280 the screen was
		# built against (the strip is 1002 wide there, just under one tile)
		# and shows as a seam on anything wider. Measured on a 2560-wide
		# window, 2026-09-06: a column-to-column jump of 7.2 exactly at the
		# repeat, against 1.4 typical.
		tile.stretch_mode = TextureRect.STRETCH_TILE if art.get_width() <= 128 \
			else TextureRect.STRETCH_SCALE
		# A TextureRect's MINIMUM SIZE IS ITS TEXTURE unless it is told
		# otherwise, so `_layout`'s `.size = ...` is a request the node can
		# refuse. `Dekbar1` is 1006x198 and the sideboard's strip is 994
		# wide, so that ground came out twelve pixels too wide and hung
		# past the screen's right edge — the deck's own ground never showed
		# it because `deck_tile_slate` is 32x32 and no layout is smaller
		# than that. Found 2026-09-05 by measuring the two grounds against
		# each other after they stopped agreeing on their right edge.
		tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node = tile
	else:
		var flat := ColorRect.new()
		flat.color = fallback
		node = flat
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if full_rect:
		node.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(node)
	return node


# ------------------------------------------------------- the Deck Header --

## The Deck Header on `Dektit1` — the original's veined marble title slab.
## Clicking it opens the Deck Info dialog, which is the 1997 gesture
## (*"Right-click on the box when you want to change that"*); we accept
## either button, since a left click on a title box is what a player
## reaches for today.
func _build_header() -> void:
	_header_slab = Button.new()
	_header_slab.flat = true
	var art := GameSkin.texture("deck_title_slab")
	if art != null:
		var patch := NinePatchRect.new()
		patch.texture = art
		patch.patch_margin_left = 6
		patch.patch_margin_right = 6
		patch.patch_margin_top = 6
		patch.patch_margin_bottom = 6
		patch.set_anchors_preset(Control.PRESET_FULL_RECT)
		patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_slab.add_child(patch)
	else:
		_header_slab.add_theme_stylebox_override("normal",
			OriginalDialog.panel_style("panel_dark_stone", 4.0))
	_header_label = OriginalDialog.label(deck.deck_name, 18, true)
	_header_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A LONG NAME IS TRIMMED, NOT LET OUT OF THE SLAB. Deck names run to
	# 71 characters in the shipped lists ("Råde — Worlds 1996
	# (Erhnamgeddon)"), and the marble title slab is a fixed width: a name
	# that does not fit used to run past both its ends. `..._FORCE` is the
	# variant that actually draws the ellipsis — plain TRIM drops the dots
	# (a lesson from the setup screen's deck picker).
	_header_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	_header_label.clip_text = true
	_header_slab.add_child(_header_label)
	# ...AND THE WHOLE NAME IS ONE HOVER AWAY. A trimmed name the player
	# cannot read in full is worse than a name that overflows, so the slab
	# carries it as a tooltip — at the pointer, in Godot's own tooltip
	# font, which is larger than the 18px the slab letters it in.
	_header_slab.tooltip_text = "%s\n\nDeck Info — name this deck" % deck.deck_name
	_header_slab.pressed.connect(_open_deck_info)
	add_child(_header_slab)


## THE COMMAND BAR along the bottom of the deck area, on the 1997
## screenshot's own five buttons:
##
##   `Stats (60 cards)` | `Deck1` | `Deck2` | `* Deck3 *` | `Done`
##
## with one substitution. The screenshot's bar has no room for thirteen
## commands, and the original did not need it to: `@DECKSURFACE_STANDALONE`
## lived on a right-click mini-menu over the deck surface, which this
## screen still offers. So the bar keeps `Stats`, the three deck slots and
## `Done`, and gains a `Deck` button that opens that same mini-menu —
## the era's own idiom rather than a second row of buttons or nine
## deletions. `@FILTERS`' "Main menu buttons On/Off" is the 1997 evidence
## that the original itself treated this bar as optional chrome over a
## menu that was always there.
##
## `Stats` carries its own count the way the screenshot letters it, and
## the active slot is starred — `* Deck3 *` — which is how the screenshot
## marks it.
func _build_command_bar() -> void:
	_command_row = HBoxContainer.new()
	_command_row.add_theme_constant_override("separation", 4)

	# [QoL] THE DICE, left of Stats — the owner's ask, 2026-09-07: *"one
	# medallion to the left of the stats button: one with playing dice on
	# it"*. A medallion and not a bar button, dressed by the filter strip's
	# own hand ([method FilterBar.dress_medallion]) in the strip's own
	# polarity: DOWN and lit while a sealed pool is in force, up and sunken
	# while the Inventory is the whole library. Up, a click opens the
	# Sealed Deck window; down, a click puts the library back. It stands
	# beside the row rather than in it, four pixels taller than the bar
	# ([constant FilterBar.DICE_SIZE]), placed by [method _layout].
	_dice_button = Button.new()
	_dice_button.name = "DiceButton"
	_dice_button.toggle_mode = true
	_dice_button.focus_mode = Control.FOCUS_ALL
	_dice_button.tooltip_text = "Sealed Deck — open packs and build from what they deal"
	FilterBar.dress_medallion(_dice_button, FilterBar.DICE_CELL, "Sealed",
		Vector2(FilterBar.DICE_SIZE, FilterBar.DICE_SIZE))
	_dice_button.pressed.connect(_on_dice_pressed)
	add_child(_dice_button)

	# [QoL] The pool medallion (2026-09-18) — AutoDeck's card
	# pool, beside the dice and dressed by the same hand: DOWN while that
	# pool is in force, up while it is not. See [member _pool_button].
	_pool_button = Button.new()
	_pool_button.name = "PoolButton"
	_pool_button.toggle_mode = true
	_pool_button.focus_mode = Control.FOCUS_ALL
	_pool_button.tooltip_text = "Card pool — the cards AutoDeck built from, in the Inventory"
	FilterBar.dress_medallion(_pool_button, FilterBar.POOL_CELL, "Pool",
		Vector2(FilterBar.DICE_SIZE, FilterBar.DICE_SIZE))
	_pool_button.pressed.connect(_on_pool_pressed)
	add_child(_pool_button)

	# THE ROW GIVES THE POOL MEDALLION ITS 34 PX (2026-09-18): Extras and
	# Rarity 72 -> 68, Deck and Load 72 -> 64 (Cost's width, four letters
	# each), Done 140 -> 130, so the row's minimum is exactly what it was
	# before the disc and Done keeps the spare width rather than losing it.
	# The first cut (Deck and Load alone) fit on a desk with the skin and
	# stood six pixels past the edge on the skinless runner, whose fallback
	# font is the wider — the gate on GitHub caught it.
	var extras := OriginalDialog.button("Extras", Vector2(68, COMMAND_BAR_H))
	extras.name = "ExtrasButton"
	extras.tooltip_text = "Live set filters for enabled expansion packs"
	extras.pressed.connect(_open_extra_sets)
	_command_row.add_child(extras)

	_stats_button = OriginalDialog.button("", Vector2(128, COMMAND_BAR_H))
	_stats_button.pressed.connect(_run_command.bind("Stats"))
	_stats_button.name = "StatsButton"
	_command_row.add_child(_stats_button)

	# [QoL] RARITY, between Stats and the mini-menu — the owner's ask,
	# 2026-09-06: *"make stats button narrower and add in-between new
	# rarity button"*. A SWITCH, not a command: it stays down while the
	# marks are up, the way the Stats tabs do, and it is the one button
	# on this bar that remembers its state ([constant RARITY_SETTING]).
	_rarity_button = OriginalDialog.button("Rarity", Vector2(68, COMMAND_BAR_H))
	_rarity_button.name = "RarityButton"
	_rarity_button.toggle_mode = true
	_rarity_button.tooltip_text = "Letter every card with its rarity — " \
		+ "C common, U uncommon, R rare, L legendary"
	_rarity_button.set_pressed_no_signal(bool(Settings.get_value(RARITY_SETTING, false)))
	_rarity_button.toggled.connect(_set_rarity_marks)
	_command_row.add_child(_rarity_button)

	# [QoL] COST, its twin — the owner's ask, 2026-09-06: *"mana cost icons
	# overlay … centered in the center of minicard on the touch of a button
	# named 'cost'"*. Same kind of switch, same memory.
	_cost_button = OriginalDialog.button("Cost", Vector2(64, COMMAND_BAR_H))
	_cost_button.name = "CostButton"
	_cost_button.toggle_mode = true
	_cost_button.tooltip_text = "Show every card's mana cost on its face"
	_cost_button.set_pressed_no_signal(bool(Settings.get_value(COST_SETTING, COST_AT_FIRST)))
	_cost_button.toggled.connect(_set_cost_marks)
	_command_row.add_child(_cost_button)

	var menu := OriginalDialog.button("Deck", Vector2(64, COMMAND_BAR_H))
	menu.tooltip_text = "@DECKSURFACE_STANDALONE — the deck surface's mini-menu"
	menu.pressed.connect(_open_mini_menu)
	_command_row.add_child(menu)

	# [QoL] A DOOR TO THE DECKS, ON THE BAR. The owner's playtest,
	# 2026-09-04: *"A button to load existing decks from our collection, or
	# any other from the disk for that matter."* `&Load deck` has always
	# been on the mini-menu and on Ctrl+O, which is two places a player who
	# has never opened the mini-menu will not look. The dialog it opens is
	# the one that was already there — the 318 shipped and saved decks
	# under [constant DeckGroups.ORDER]'s headings — and it now carries the
	# other half of the ask as well ([method _open_deck_file_browser]).
	var load_button := OriginalDialog.button("Load", Vector2(64, COMMAND_BAR_H))
	load_button.name = "LoadButton"
	load_button.tooltip_text = "@LOADDECKDIALOG — a deck of ours, or any file on disk"
	load_button.pressed.connect(_run_command.bind("Load deck"))
	_command_row.add_child(load_button)

	for i in SLOTS:
		var slot := _deck_slot_button(i)
		_command_row.add_child(slot)
		_slot_buttons.append(slot)

	# `@DIALOGBUTTONS`' third word, and the screenshot's last button.
	# Stats stays compact; the primary exit action takes the spare width.
	var done := OriginalDialog.button("Done", Vector2(130, COMMAND_BAR_H))
	done.name = "DoneButton"
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_emerald_done(done)
	done.pressed.connect(_run_command.bind("Exit deck builder"))
	_command_row.add_child(done)
	add_child(_command_row)

	# The mini-menu is where `Clear deck` lives now, so the button whose
	# label flips to `Restore deck` is a plain hidden Button that the
	# mini-menu reads its text off — the same contract the tests use.
	_clear_button = Button.new()
	_clear_button.text = "Clear deck"
	_clear_button.visible = false
	_clear_button.pressed.connect(_run_command.bind("Clear deck"))
	add_child(_clear_button)


## Tint only this button's faces, preserving the original stone texture,
## bevel, keyboard focus ring and distinct hover/pressed states.
static func _style_emerald_done(button: Button) -> void:
	var colors := {"normal": Color("32c987"), "hover": Color("43e2a0"),
		"pressed": Color("249965"), "hover_pressed": Color("2bae77"),
		"disabled": Color("5b8070")}
	for state in colors:
		var box := button.get_theme_stylebox(state).duplicate() as StyleBox
		if box is StyleBoxTexture:
			box.modulate_color = colors[state]
		elif box is StyleBoxFlat:
			box.bg_color = (colors[state] as Color).darkened(0.30)
		button.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color",
		"font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("effff6"))
	button.add_theme_color_override("font_disabled_color", Color("afc4b9"))
	button.add_theme_color_override("font_shadow_color", Color("082c20"))
	button.add_theme_constant_override("shadow_offset_x", 1)
	button.add_theme_constant_override("shadow_offset_y", 1)


func _open_extra_sets() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Extras", Vector2(460, _extras_height()))
	dialog.name = "ExtraSetsDialog"
	dialog.set_meta("extra_sets", true)
	var scroll := ScrollContainer.new()
	scroll.name = "ExtraSetsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := VBoxContainer.new()
	dialog.body().add_child(_extra_bulk_row(body))
	dialog.body().add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 12)
	_extra_source_row(body, "Original", "1997", true, filter.original_cards_on,
		func(on: bool) -> void: filter.original_cards_on = on,
		"The 897 original cards. Off hides their original printings;\nPack 1 reprints can still show the same names. Decks stay unchanged.")
	_extra_source_row(body, "Pack1", "tDotP Pack 1", CardRegistry.optional_pack_enabled(),
		filter.completion_pack_on, func(on: bool) -> void: filter.completion_pack_on = on,
		"Complete the original sets: four new names and 369 reprint entries.\nThese switches filter the browser, not your saved deck or installed packs.")
	_extra_source_row(body, "Pack2", "Fallen E. Pack 2", CardRegistry.extra_set_order().has("fem"),
		filter.set_on("fem"), func(on: bool) -> void:
			if filter.set_on("fem") != on:
				filter.toggle_set("fem"),
		"Fallen Empires: 102 unique cards.\nOther set, colour, type and search filters still apply.")
	_extra_source_row(body, "Pack3", "Ice Age Pack 3", CardRegistry.extra_set_order().has("ice"),
		filter.set_on("ice"), func(on: bool) -> void:
			if filter.set_on("ice") != on:
				filter.toggle_set("ice"),
		"Ice Age: 373 names — 346 new cards and 27 reprints.\nSelecting only Ice Age uses its artwork; decks remain name-based.")
	_extra_source_row(body, "Pack4", "Homelands Pack 4", CardRegistry.extra_set_order().has("hml"),
		filter.set_on("hml"), func(on: bool) -> void:
			if filter.set_on("hml") != on:
				filter.toggle_set("hml"),
		"Homelands: 115 distinct cards across 140 printings.\nOther set, colour, type and search filters still apply.")
	_extra_source_row(body, "Pack5", "Alliances Pack 5", CardRegistry.extra_set_order().has("all"),
		filter.set_on("all"), func(on: bool) -> void:
			if filter.set_on("all") != on:
				filter.toggle_set("all"),
		"Alliances: 144 distinct cards across 199 printings.\nOther set, colour, type and search filters still apply.")
	_extra_source_row(body, "Pack6", "Portal Pack 6", CardRegistry.extra_set_order().has("por"),
		filter.set_on("por"), func(on: bool) -> void:
			if filter.set_on("por") != on:
				filter.toggle_set("por"),
		"Portal (1997): 200 distinct cards, with original artwork and current rules.\nTurn off the other sets to explore this beginner-friendly pool.")
	_extra_source_row(body, "SecondAge", "Second Age Pack 6", CardRegistry.extra_set_order().has("p02"),
		filter.set_on("p02"), func(on: bool) -> void:
			if filter.set_on("p02") != on:
				filter.toggle_set("p02"),
		"Portal Second Age (1998): 155 distinct cards and 165 printings.\nA second beginner set within Pack 6, with its own artwork and filters.")
	_extra_source_row(body, "Pack7", "Fifth Ed. Pack 7", CardRegistry.extra_set_order().has("5ed"),
		filter.set_on("5ed"), func(on: bool) -> void:
			if filter.set_on("5ed") != on:
				filter.toggle_set("5ed"),
		"Fifth Edition (1997): 434 distinct cards across 449 printings, all reprints.\nFour illustrations for each basic land; other filters still apply.")
	_extra_source_row(body, "Pack8", "Mirage Pack 8", CardRegistry.extra_set_order().has("mir"),
		filter.set_on("mir"), func(on: bool) -> void:
			if filter.set_on("mir") != on:
				filter.toggle_set("mir"),
		"Mirage (1996): 335 distinct cards across 350 printings.\nFour illustrations for each basic land; other filters still apply.")
	_extra_source_row(body, "Visions", "Visions Pack 8", CardRegistry.extra_set_order().has("vis"),
		filter.set_on("vis"), func(on: bool) -> void:
			if filter.set_on("vis") != on:
				filter.toggle_set("vis"),
		"Visions (1997): 167 distinct cards, the Mirage block's second set.\nIts own artwork and switch within Pack 8; other filters still apply.")
	_extra_source_row(body, "Weatherlight", "Weatherlight Pack 8", CardRegistry.extra_set_order().has("wth"),
		filter.set_on("wth"), func(on: bool) -> void:
			if filter.set_on("wth") != on:
				filter.toggle_set("wth"),
		"Weatherlight (1997): 167 distinct cards, the Mirage block's third set.\nIts own artwork and switch within Pack 8; other filters still apply.")
	_extra_source_row(body, "Pack9", "Tempest Pack 9", CardRegistry.extra_set_order().has("tmp"),
		filter.set_on("tmp"), func(on: bool) -> void:
			if filter.set_on("tmp") != on:
				filter.toggle_set("tmp"),
		"Tempest (1997): 335 distinct cards across 350 printings.\nFour illustrations for each basic land; other filters still apply.")
	_extra_source_row(body, "Stronghold", "Stronghold Pack 9", CardRegistry.extra_set_order().has("sth"),
		filter.set_on("sth"), func(on: bool) -> void:
			if filter.set_on("sth") != on:
				filter.toggle_set("sth"),
		"Stronghold (1998): 143 distinct cards, the Tempest block's second set.\nIts own artwork and switch within Pack 9; other filters still apply.")
	_extra_source_row(body, "Exodus", "Exodus Pack 9", CardRegistry.extra_set_order().has("exo"),
		filter.set_on("exo"), func(on: bool) -> void:
			if filter.set_on("exo") != on:
				filter.toggle_set("exo"),
		"Exodus (1998): 143 distinct cards, the Tempest block's third set.\nIts own artwork and switch within Pack 9; other filters still apply.")
	_extra_source_row(body, "Pack10", "Urza's Saga Pack 10", CardRegistry.extra_set_order().has("usg"),
		filter.set_on("usg"), func(on: bool) -> void:
			if filter.set_on("usg") != on:
				filter.toggle_set("usg"),
		"Urza's Saga (1998): 335 distinct cards across 350 printings.\nFour illustrations for each basic land; other filters still apply.")
	_extra_source_row(body, "Legacy", "Urza's Legacy Pack 10", CardRegistry.extra_set_order().has("ulg"),
		filter.set_on("ulg"), func(on: bool) -> void:
			if filter.set_on("ulg") != on:
				filter.toggle_set("ulg"),
		"Urza's Legacy (1999): 143 distinct cards, the Urza block's second set.\nIts own artwork and switch within Pack 10; other filters still apply.")
	_extra_source_row(body, "Destiny", "Urza's Destiny Pack 10", CardRegistry.extra_set_order().has("uds"),
		filter.set_on("uds"), func(on: bool) -> void:
			if filter.set_on("uds") != on:
				filter.toggle_set("uds"),
		"Urza's Destiny (1999): 143 distinct cards, the Urza block's third set.\nIts own artwork and switch within Pack 10; other filters still apply.")
	# The cards players made, only while there are some ([CommunityCards]).
	if CardRegistry.extra_set_order().has(CommunityCard.SET_CODE):
		_extra_source_row(body, "Community", "Community cards", true,
			filter.set_on(CommunityCard.SET_CODE), func(on: bool) -> void:
				if filter.set_on(CommunityCard.SET_CODE) != on:
					filter.toggle_set(CommunityCard.SET_CODE),
			"Cards made by players and shared as zips in the community_cards folder.\nOther set, color, type and search filters still apply.")
	dialog.add_button("Close").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## [QoL] TWO ONE-PRESS BUTTONS over the switches (owner 2026-11-18), kept
## in view above the scrolling rows: `1997` shows the original cards alone
## (every pack off), `All` turns every source on — or, when every one is on
## already, all of them off. Neither moves Community cards: those start
## off and only their own switch turns them on ([method _restore_extras]).
func _extra_bulk_row(rows: VBoxContainer) -> HBoxContainer:
	var bulk := HBoxContainer.new()
	bulk.name = "ExtraBulkRow"
	bulk.alignment = BoxContainer.ALIGNMENT_CENTER
	bulk.add_theme_constant_override("separation", 14)
	var only_1997 := OriginalDialog.button("1997", Vector2(96, 30))
	only_1997.name = "ExtraOnly1997"
	only_1997.tooltip_text = "Only the original 1997 cards: every pack switched off.\n" \
		+ "Community cards keep their own switch."
	only_1997.pressed.connect(func() -> void: _bulk_extras(true, false, rows))
	bulk.add_child(only_1997)
	var every := OriginalDialog.button("All", Vector2(96, 30))
	every.name = "ExtraAll"
	every.tooltip_text = "Every source on; when all are on already, all off.\n" \
		+ "Community cards keep their own switch."
	every.pressed.connect(func() -> void:
		var on := not _bulk_all_on()
		_bulk_extras(on, on, rows))
	bulk.add_child(every)
	return bulk


## The expansions the bulk buttons move: every one on offer but the
## community cards.
func _bulk_codes() -> Array[String]:
	var out: Array[String] = []
	for code in CardRegistry.extra_set_order():
		if code != CommunityCard.SET_CODE:
			out.append(code)
	return out


## Whether every source the bulk buttons move is on (Pack 1 counts only
## while it is enabled — its row is greyed out otherwise).
func _bulk_all_on() -> bool:
	if not filter.original_cards_on:
		return false
	if CardRegistry.optional_pack_enabled() and not filter.completion_pack_on:
		return false
	for code in _bulk_codes():
		if not filter.set_on(code):
			return false
	return true


## The 1997 cards to [param original], Pack 1 and every expansion but the
## community cards to [param packs]; the rows below show it at once.
func _bulk_extras(original: bool, packs: bool, rows: VBoxContainer) -> void:
	filter.original_cards_on = original
	if CardRegistry.optional_pack_enabled():
		filter.completion_pack_on = packs
	for code in _bulk_codes():
		if filter.set_on(code) != packs:
			filter.toggle_set(code)
	_sync_extra_rows(rows)
	_refresh_inventory()


## [QoL] ONE SOURCE ALONE (a player's report, 2026-11-19: *"show like ONLY
## homelands or only Fallen Empires"*): each row's `Only` turns row
## [param id] on and every other source off — the 1997 cards, Pack 1, every
## expansion and the community cards; the rows show it at once. The
## colour, type and search filters stay as they are.
func _only_extra_source(id: String, rows: VBoxContainer) -> void:
	var code := String(FilterBar.SOURCE_KEYS.get(id, ""))
	filter.original_cards_on = id == "Original"
	if CardRegistry.optional_pack_enabled():
		filter.completion_pack_on = id == "Pack1"
	for each in CardRegistry.extra_set_order():
		if filter.set_on(each) != (each == code):
			filter.toggle_set(each)
	_sync_extra_rows(rows)
	_refresh_inventory()


## The Extras rows' medallions lit as [member filter] now stands.
func _sync_extra_rows(rows: VBoxContainer) -> void:
	for row in rows.get_children():
		var id := String(row.name).trim_prefix("ExtraSourceRow_")
		var on_button := row.find_child("Extra%sOn" % id, true, false) as Button
		var off_button := row.find_child("Extra%sOff" % id, true, false) as Button
		if on_button == null or off_button == null:
			continue
		var lit := not on_button.disabled and _extra_source_on(id)
		on_button.set_pressed_no_signal(lit)
		off_button.set_pressed_no_signal(not lit)


## Whether the Extras row [param id] is on right now.
func _extra_source_on(id: String) -> bool:
	match id:
		"Original":
			return filter.original_cards_on
		"Pack1":
			return filter.completion_pack_on
	return filter.set_on(String(FilterBar.SOURCE_KEYS.get(id, "")))


## Matching radio pairs: one lit medallion per source, and its `Only`
## ([method _only_extra_source]). Here every row shows, even without its
## ZIP, so the layout does not jump between profiles; the adventure's
## builder offers only the sets the hero's cards were first printed in
## ([method _offers_source]).
func _extra_source_row(body: VBoxContainer, id: String, title: String,
		available: bool, on: bool, pick: Callable, cue: String) -> void:
	if not _offers_source(id):
		return
	var row := HBoxContainer.new()
	row.name = "ExtraSourceRow_" + id
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	# 10, not 14, since `Only` joined the row: the longest title, the two
	# medallions and `Only` still fit the narrowest panel (390 px).
	row.add_theme_constant_override("separation", 10)
	var label := OriginalDialog.label(title, 17)
	label.custom_minimum_size.x = 170
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for state in [true, false]:
		var choice := VBoxContainer.new()
		choice.add_theme_constant_override("separation", 2)
		var button := Button.new()
		button.name = "Extra" + id + ("On" if state else "Off")
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(state == (available and on))
		button.disabled = state and not available
		button.tooltip_text = ("On" if state else "Off") + " — " + title + "\n" \
			+ (cue if available else "Enable this locally built pack in Options > Card Packs first.")
		FilterBar.dress_source_medallion(button, id)
		button.pressed.connect(func() -> void:
			# Explicit assignment also makes an already-selected click harmless.
			if not available:
				return
			pick.call(state)
			for peer in group.get_buttons():
				peer.set_pressed_no_signal(peer == button)
			_refresh_inventory())
		choice.add_child(button)
		var caption := OriginalDialog.label("On" if state else "Off", 14)
		caption.name = "Caption"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		choice.add_child(caption)
		row.add_child(choice)
	var only := OriginalDialog.button("Only", Vector2(50, 30))
	only.name = "Extra%sOnly" % id
	only.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	only.disabled = not available
	only.tooltip_text = "Only %s: every other source off.\nOther set, color, type and search filters still apply." % title
	only.pressed.connect(func() -> void:
		if available:
			_only_extra_source(id, body))
	row.add_child(only)
	body.add_child(row)


## Whether the Extras window offers the row [param id]: here every one.
func _offers_source(_id: String) -> bool:
	return true


## The Extras window's height: [constant EXTRAS_H], or less when it offers
## few rows (the adventure's, [method _offers_source]) — no empty slab
## under three. [constant EXTRAS_CHROME] is the title, the `1997`/`All`
## row and Close, with a few pixels to spare; [constant EXTRAS_ROW] a row
## (its medallions and captions, 66) and the gap under it (12).
func _extras_height() -> float:
	var rows := 0
	for id in FilterBar.SOURCE_KEYS:
		if _offers_source(String(id)):
			rows += 1
	return minf(EXTRAS_H, EXTRAS_CHROME + rows * EXTRAS_ROW - 12.0)


## The Extras switches as one dictionary — see [constant EXTRAS_SETTING].
## Only the expansion codes on offer right now are written: a pack that is
## off in Options has no switch to remember, and its cards come back on,
## as [method _on_card_packs_changed] promises, when it is enabled again.
##
## COMMUNITY CARDS ARE REMEMBERED APART, under `community`, and only
## while there are some (owner 2026-11-18: off unless the player switches
## them on): a `sets` entry for them, which every save wrote while they
## started on, is not read.
func _extras_state() -> Dictionary:
	var sets := {}
	var state := {"original": filter.original_cards_on,
		"pack1": filter.completion_pack_on, "sets": sets}
	for code in CardRegistry.extra_set_order():
		if code == CommunityCard.SET_CODE:
			state["community"] = filter.set_on(code)
		else:
			sets[code] = filter.set_on(code)
	return state


## Put the remembered Extras switches back on [member filter], before the
## strip and the Inventory are built from it. Nothing saved, or a value
## of the wrong shape, leaves the opening state alone — everything on.
##
## EACH SWITCH THROUGH [method Settings.coerce] (review 2026-10-21, ui-4):
## `bool("yes")` is a script error in this engine, so a hand-edited
## `"original": "yes"` stopped this before [member _saved_extras] was set,
## and the next refresh wrote the all-on state over the player's file. A
## word reads as meant (yes/no/on/off/true/false/1/0) and anything else as
## on, the opening state.
func _restore_extras() -> void:
	# Community cards start off, whether or not any are in the pool yet:
	# a set that turns up later keeps the switch it already has
	# ([method _on_card_packs_changed]).
	filter.sets[CommunityCard.SET_CODE] = false
	var saved: Variant = Settings.get_value(EXTRAS_SETTING, {})
	if saved is Dictionary and not saved.is_empty():
		filter.original_cards_on = Settings.coerce(saved.get("original", true), true)
		filter.completion_pack_on = Settings.coerce(saved.get("pack1", true), true)
		var sets: Variant = saved.get("sets", {})
		if sets is Dictionary:
			for code in CardRegistry.extra_set_order():
				if code != CommunityCard.SET_CODE and sets.has(code) \
						and filter.set_on(code) != Settings.coerce(sets[code], true):
					filter.toggle_set(code)
		filter.sets[CommunityCard.SET_CODE] = Settings.coerce(saved.get("community", false), false)
	_saved_extras = _extras_state()


## Write the Extras switches out when a refresh finds them moved — by the
## Extras window, by `Select All`, by a pack turned on — and only then, so
## a type-ahead keystroke costs no write. Every path that moves them bumps
## [member DeckFilter.revision], which is what brings the refresh here.
func _remember_extras() -> void:
	var state := _extras_state()
	if state == _saved_extras:
		return
	_saved_extras = state
	Settings.set_value(EXTRAS_SETTING, state)


## [QoL] THE FILTERS AND THE SORT AS THE PLAYER LEFT THEM (issue #32),
## written when a refresh finds them moved, as the Extras are. The
## Inventory's order is one word for every builder; the filters are kept
## under [method _filter_memory], where a builder keeps any.
var _saved_filter := {}
## Off in the test suite, where a filter one test left would narrow the
## next one's builder; the memory's own tests switch it on.
static var remembers_filters := true


## The setting this builder's filters are kept under, `""` for none: one
## that opens on cards just dealt or just won shows them all.
func _filter_memory() -> String:
	return FILTER_SETTING


func _restore_filter() -> void:
	if not remembers_filters:
		return
	var order := int(Settings.get_value(LIST_ORDER_SETTING, DeckFilter.Sort.NAME))
	if FilterBar.SORT_ID.has(order):
		filter.sort_mode = order
	if _filter_memory() != "":
		filter.take_remembered(Settings.get_value(_filter_memory(), {}))
		_saved_filter = filter.remembered()


func _remember_filter() -> void:
	if not remembers_filters:
		return
	if filter.sort_mode != int(Settings.get_value(LIST_ORDER_SETTING, DeckFilter.Sort.NAME)):
		Settings.set_value(LIST_ORDER_SETTING, filter.sort_mode)
	if _filter_memory() == "":
		return
	var now := filter.remembered()
	if now == _saved_filter:
		return
	_saved_filter = now
	Settings.set_value(_filter_memory(), now)


func _on_card_packs_changed(_id: String, _enabled: bool) -> void:
	var shown_name := ""
	if _proxy_showcase.visible:
		shown_name = _proxy_showcase.proxy_name
	elif _showcase._shown != null:
		shown_name = _showcase._shown.data.card_name
	_pool.clear()
	for name in CardRegistry.all_names():
		_pool.append(CardRegistry.get_card(name))
	for code in CardRegistry.active_set_order():
		if not filter.sets.has(code):
			filter.sets[code] = true
	_drawn_revision = -1
	_refresh_inventory()
	# A registry change also changes whether saved names are playable.
	# Rebind both piles and the preview, without editing the name-based deck.
	_side_signature = "-"
	refresh()
	if shown_name != "":
		_show_in_showcase(CardRegistry.get_card(shown_name)
			if CardRegistry.has_card(shown_name) else ProxyCard.data_for(shown_name))


## [QoL] One deck-slot button. LETTERED, not glyphed: `Dekbtn1-3` is the
## 1997 art for a deck-slot button (78x23 of stone carrying a fan-of-cards
## glyph and the numeral) but the screenshot's bar does not use it — its
## three slots are plain lettered buttons reading `Deck1`, `Deck2` and
## `* Deck3 *`, and the star on the active one is the whole state cue. So
## these are `OriginalDialog.button`s and the art stays surveyed rather
## than imported (tools/import_original.py records where it went).
func _deck_slot_button(index: int) -> Button:
	var button := OriginalDialog.button(_slot_label(index),
		Vector2(76, COMMAND_BAR_H))
	button.tooltip_text = "deck slot %d — three decks in hand at once" \
		% (index + 1)
	button.pressed.connect(_switch_slot.bind(index))
	return button


## `Deck1` normally, `* Deck1 *` for the slot in the deck area — the
## screenshot's own marking.
func _slot_label(index: int) -> String:
	return "* Deck%d *" % (index + 1) if index == _slot else "Deck%d" % (index + 1)


# ---------------------------------------------------------- the Showcase --

func _build_showcase() -> void:
	_showcase = CardPreview.new()
	_showcase.docked = true
	_showcase.scale = Vector2(SHOWCASE_SCALE, SHOWCASE_SCALE)
	# THE EXPAND TOGGLE REACHES THIS SHOWCASE TOO. It did not until
	# 2026-09-05: the duel screen restored `ExpandTextBoxOnBigCard` onto
	# its own preview and this one had no reader at all, so a long card
	# clipped here with nothing the player could do about it — which is
	# where the playtest saw it, since this is the Showcase you sit in
	# front of while building. Same widget, same setting, same answer.
	_showcase.set_text_expanded(CardPreview.expand_wanted())
	_showcase.show_back()
	add_child(_showcase)
	_fullscreen_card = FullscreenCard.new()
	add_child(_fullscreen_card)
	_fullscreen_card.watch(_showcase, func() -> bool:
		return not _dialog_busy() and not is_menu_open())
	# [QoL] THE SHOWCASE'S OTHER FACE. *"Whatever card the mouse cursor is
	# hovering over is displayed here"* — and a PROXY is one of the things
	# the cursor can be over, so it needs an enlarged form too. It is a
	# second widget rather than a mode of [CardPreview] because a proxy is
	# not a [CardInstance] and `CardPreview.show_card` takes one (and
	# because `game/duel/` is not this screen's to change).
	#
	# Same slot and scale: the two are stacked and
	# exactly one is visible, so the pointer crossing from a card to a
	# proxy swaps the picture without moving it.
	_proxy_showcase = ProxyFace.new("", true)
	_proxy_showcase.scale = Vector2(SHOWCASE_SCALE, SHOWCASE_SCALE)
	_proxy_showcase.disabled = true
	_proxy_showcase.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_proxy_showcase.focus_mode = Control.FOCUS_NONE
	_proxy_showcase.visible = false
	add_child(_proxy_showcase)

	_variant_button = Button.new()
	_variant_button.name = "CardVariant"
	_variant_button.z_index = 1
	_variant_button.focus_mode = Control.FOCUS_ALL
	_variant_button.custom_minimum_size = Vector2.ONE * VARIANT_BUTTON_SIZE
	_variant_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_variant_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_variant_button.tooltip_text = "Card variant — select a card to choose its artwork"
	var lit := GameSkin.our_art("card_variant_on")
	var dim := GameSkin.our_art("card_variant_off")
	_variant_button.add_theme_stylebox_override("normal", FilterBar._box_for(lit))
	_variant_button.add_theme_stylebox_override("hover", FilterBar._box_for(lit, 1.18))
	for state in ["pressed", "hover_pressed", "disabled"]:
		_variant_button.add_theme_stylebox_override(state, FilterBar._box_for(dim))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = OriginalDialog.HIGHLIGHT
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(int(VARIANT_BUTTON_SIZE / 2))
	_variant_button.add_theme_stylebox_override("focus", focus)
	_variant_button.disabled = true
	_variant_button.pressed.connect(_open_variant_dialog)
	add_child(_variant_button)
	_left_column = VBoxContainer.new()
	_left_column.custom_minimum_size.x = LEFT_W
	_left_column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left_column.add_theme_constant_override("separation", 2)
	_stats_label = OriginalDialog.label("", 12)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.custom_minimum_size.x = LEFT_W
	_left_column.add_child(_stats_label)
	# The legality line has to stay INSIDE the strip between the Showcase
	# and the Filter bar, so it is clipped to three lines with the whole
	# text on its cue card. `Stats` shows it in full.
	#
	# [QoL] IT IS A BUTTON, not a label: it is the only place the screen
	# ever complains, and until this pass the complaint was inert text.
	# Clicking it opens whichever dialog answers it — `Extra Cards` when
	# the deck is over the Shandalar duplicate allowance (that dialog can
	# fix it in one press), `Stats` otherwise, where the whole problem list
	# is written out rather than clipped to three lines. It still LOOKS
	# like the line it was: flat, left-aligned, wrapped, no bevel.
	_legality_label = OriginalDialog.choice_line("")
	_legality_label.add_theme_font_size_override("font_size", 11)
	_legality_label.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_legality_label.custom_minimum_size.x = LEFT_W
	_legality_label.pressed.connect(_open_the_complaint)
	_left_column.add_child(_legality_label)

	# THE NARROW BAR UNDER THE SHOWCASE. The screenshot has one — a thin
	# ruled strip, empty in that capture — and it is the natural home for
	# the two lines the Inventory's own header used to carry: how long the
	# filtered list is, and the screen's last word to the player.
	# Grey, not the Situation Bar's red-brown Telluser stone: the
	# screenshot's bar is the same pale speckle as the command buttons, and
	# `bar_style` put a salmon slab down the left of the first capture.
	_well = PanelContainer.new()
	var bar := _well
	# A WELL, NOT A BUTTON. This strip carries the game's line TO the
	# player — how long the filtered list is, and the screen's last word —
	# and it wore `button_normal`, the original's raised button face. Two
	# things followed from that, both reported on 2026-09-05: tiled across
	# a strip four times the 131px source the centre repeated and the
	# seams read as *"two buttons under with text over"*, and even seamless
	# a RAISED BEVEL READS AS CLICKABLE. It is not clickable, and a control
	# that does nothing when pressed is worse than a plain panel.
	#
	# So it is inset instead: raised means press me, sunken means read me,
	# which is the same distinction the era drew when it carved the
	# end-of-duel window IN rather than raising it
	# ([constant OriginalDialog.PANELS] `panel_end_duel`). Flat colour
	# rather than art, because there is no 1997 sprite for "a well" and
	# inventing one out of a button's pixels is how this started.
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.06, 0.07, 0.10, 0.55)
	bar_style.border_color = Color(0.62, 0.66, 0.72, 0.45)
	bar_style.set_border_width_all(1)
	bar_style.set_corner_radius_all(2)
	bar_style.set_content_margin_all(6.0)
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.custom_minimum_size = Vector2(LEFT_W, 42)
	# THE HEIGHT IS THE LINES', NOT A NUMBER'S. A Label that wraps AND
	# trims reports a minimum height of one pixel (it can always show
	# less), so this floor of 42 was the well's whole height: six pixels
	# of margin twice, the count line, and about ten pixels left for a
	# status line allowed two — which cut every message off at the
	# baseline (caught by screenshotting it, 2026-09-06). Each line now
	# asks for its own height below, and the well is as tall as they are.
	# EXACTLY [constant LEFT_W], not "at least". `custom_minimum_size` is a
	# floor and a VBox child fills the column, so this strip stretched to
	# 268 and its right edge crossed x=267 — where the deck area's ground
	# above and the sideboard's ground below both begin. The overlap was
	# reported as the sideboard being too far left (2026-09-05); it is not,
	# the two grounds share that edge exactly. It was this well overrunning
	# them, so the well is pinned instead of the layout being moved.
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	# PALE ON THE WELL, AND NO OUTLINE. [method OriginalDialog.ink_label]
	# is dark ink under a 4px pale outline — right for the sandstone it
	# was written for, and wrong the moment this strip became a dark inset
	# (2026-09-05): the outline reads as a border around every glyph and
	# the owner reported the line "hardly readable with its border". The
	# ground changed, so the lettering changes with it, which is the same
	# rule [UiChrome] settled for the sand panels in the other direction.
	_count_label = _well_label(15, true)
	# THE TEXT MUST NOT SET THE WIDTH. A Label's minimum size is its whole
	# string, and a PanelContainer is at least its content — so the count
	# line, once it grew to 15px bold, pushed this strip from 252 to 268
	# and over the x=267 edge the deck and sideboard grounds share. Capped
	# here and allowed to wrap, so the panel's width is the LAYOUT's
	# decision and the line's length is not.
	_count_label.custom_minimum_size.x = LEFT_W - 16
	_count_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_count_label.max_lines_visible = 1
	_count_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_count_label.custom_minimum_size.y = _count_label.get_line_height()
	lines.add_child(_count_label)
	_status_label = _well_label(13, false)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size.x = LEFT_W - 16
	_status_label.max_lines_visible = 2
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Two lines when the column has the room, one when it does not —
	# [method _fit_the_well] decides at every layout.
	_status_label.custom_minimum_size.y = _status_label.get_line_height() * 2
	lines.add_child(_status_label)
	bar.add_child(lines)
	_left_column.add_child(bar)
	# The full-sized card leaves less vertical room. Scroll just the
	# information underneath it, never the card or the bottom Inventory.
	_left_scroll = ScrollContainer.new()
	_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_scroll.follow_focus = true
	_left_scroll.add_child(_left_column)
	add_child(_left_scroll)
	# Last sibling for pointer hit-testing as well as drawing: the scroll
	# container underneath must not swallow clicks on the floating button.
	_variant_button.move_to_front()


# --------------------------------------------------------- the Deck area --

func _build_deck_area() -> void:
	_deck_area = CardArea.new(true)
	_deck_area.source_name = "deck"
	_deck_area.art_set_for = _preferred_printing
	# The quilt: every slot, filled or empty, carries a carved 1997 mana
	# watermark. It is what makes this area read as a deck's worth of
	# places rather than a blue field with some cards on it.
	_deck_area.slot_plaques = true
	# [QoL] The owner, 2026-11-10: *"purple arrows at the right indicating
	# that the deck is larger than window"* — players missed the bottom
	# rows of large decks. An up arrow while cards are hidden above, a
	# down arrow while cards are hidden below, on the right edge beside
	# the bar; the area scrolls smoothly by the pixel, so a row cut by the
	# bottom edge says the same thing ([CardArea]'s header).
	_deck_area.more_arrows = true
	_deck_area.card_activated.connect(_remove_one)
	_deck_area.card_bulk.connect(_on_deck_card_bulk)
	_deck_area.card_shifted.connect(_move_to_sideboard)
	_deck_area.card_hovered.connect(_show_in_showcase)
	_deck_area.card_dropped.connect(_dropped_on_deck)
	add_child(_deck_area)

	# The 1997 gesture: *"You can also right-click anywhere in this area to
	# open a mini-menu."* Right-clicking the SURFACE (not a card) opens the
	# deck-surface mini-menu; a card's own right-click is taken by its
	# widget, which accepts the event, so the two never fire together.
	_deck_area.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_RIGHT:
			_open_mini_menu())


# ---------------------------------------------------- [QoL] the sideboard --

## THE SIDEBOARD STRIP. The 1997 Deck Builder had no such surface — the
## word does not occur in `shandalar-src/src/deck/deckdll.cpp` and the
## `.dck` file's `.v<Colour>` sections are the adventure AI's swaps, not a
## tournament sideboard — so every part of this is [QoL] and marked so.
## It exists because `Side&board between duels` (`Program/Text.res:2863`)
## now PLAYS the `SB:` lines between the duels of a best-of-N match, and
## the ROADMAP's own objection to building it (*"the screen would have
## been editing a field nothing reads"*) died with that.
##
## THREE CUES SAY WHICH PILE A CARD IS IN, because one is not enough on a
## screen that shows two decks' worth of cards at once:
##
##   the GRID   a strip of its own, below the deck, on the Inventory's
##              teal field instead of the deck's navy quilt
##   the COUNT  its own heading — `Sideboard (15)` — on its own bar row,
##              and a `Sideboard: 15` line in the left column beside the
##              deck's own numbers
##   the CARD   an `SB` plate on the top-left corner of every tile
##              ([member CardArea.corner_tag]), the opposite corner from
##              the count disc so the two can never be confused
##
## THE GESTURES, all four of them the same in both directions:
##   click        take one copy OUT of the sideboard (the deck area's own
##                click, on the other pile)
##   right-click  take the whole stack out
##   SHIFT-click  send one copy to the other pile — Inventory to
##                sideboard, deck to sideboard, sideboard to deck
##   drag         the manual's own gesture, between any two surfaces
func _build_sideboard_area() -> void:
	_sideboard_area = CardArea.new(false)
	_sideboard_area.source_name = "sideboard"
	_sideboard_area.art_set_for = _preferred_printing
	_sideboard_area.corner_tag = "SB"
	_sideboard_area.card_activated.connect(_remove_one_side)
	_sideboard_area.card_bulk.connect(_on_side_card_bulk)
	_sideboard_area.card_shifted.connect(_move_to_deck)
	_sideboard_area.card_hovered.connect(_show_in_showcase)
	_sideboard_area.card_dropped.connect(_dropped_on_sideboard)
	add_child(_sideboard_area)
	# The strip's own right-click on EMPTY felt opens the same mini-menu
	# the deck surface does, so the gesture means one thing on this screen.
	_sideboard_area.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_RIGHT:
			_open_mini_menu())


# --------------------------------------------------------- the Filter bar --

func _build_filters() -> void:
	_filter_bar = FilterBar.new(filter)
	# *"A quick stone grinding sound when pressing the stone filter
	# buttons"* — the strip plays it itself, on the press, because the
	# `changed` signal it emits afterwards is also emitted by the sort menu
	# and by `Select All`, which are not stone buttons.
	_filter_bar.sound = _audio
	_filter_bar.changed.connect(_refresh_inventory)
	_filter_bar.menu_requested.connect(_open_filter_menu)
	_filter_bar.expand_toggled.connect(func(on: bool) -> void:
		_showcase.set_text_expanded(on))
	_filter_bar.search_field.text_submitted.connect(_add_first_match)
	add_child(_filter_bar)


# ---------------------------------------------------------- the Inventory --

## ONE ROW OF CARDS AT 1:1 on Dekbar1's teal field, with the scroll bar
## along the bottom — the screenshot's Inventory exactly. The type-ahead
## and the sort that used to head this area now ride on the Filter strip
## (FilterBar._search_group), which is what freed the height for the cards
## to be full size.
##
## THE TRADE THIS MAKES, stated rather than hidden: one row of cards shows
## nine at a time where two rows of miniatures showed twenty, so a raw walk
## of the whole pool is a longer walk. The filters, the sort,
## the type-ahead and PageUp/PageDown are what the 1997 screen expected you
## to reach for instead, and [member _count_label] now says where in the
## list you are ([QoL]) so the walk is at least legible.
func _build_inventory() -> void:
	_inventory = CardArea.new(false)
	_inventory.source_name = "inventory"
	# [QoL] *"Add arrows to the left and right of cards to help scroll,
	# beside the scrollbar at the bottom."* (owner's playtest, 2026-09-04)
	# On the INVENTORY and not on the deck: this is the row the owner
	# pointed at, it is the row that is eighty-eight pages long, and the
	# deck area is scrolled by a bar down its own side where an arrow
	# column would have to stand.
	_inventory.scroll_arrows = true
	# [QoL] The badge on an Inventory card is how many copies are ALREADY
	# placed — the question a builder asks on every single card, and the
	# one that used to need a scan of the deck area to answer. It is read
	# per visible cell, so it costs ten dictionary lookups per deck change
	# and never re-walks the pool. BOTH PILES (the owner, 2026-10-28: "the
	# badge counts both piles"): a card 0-in-deck and 4-in-sideboard used to
	# badge nothing while the copy rules counted four of it — the number is
	# the copies the deck and its sideboard hold together, the count every
	# copy rule here reads ([method DeckModel.copies_of]).
	_inventory.badge_min = 1
	_inventory.count_source = _placed_copies
	_inventory.art_set_for = _preferred_printing
	_inventory.card_activated.connect(_add_one)
	# A right-click is the card's own mini-menu ([method _open_card_menu]);
	# it was the whole playset at once, which is that menu's `Add 4` now.
	_inventory.card_bulk.connect(_open_card_menu)
	_inventory.card_shifted.connect(_add_one_side)
	_inventory.card_hovered.connect(_show_in_showcase)
	_inventory.card_dropped.connect(_dropped_on_inventory)
	_inventory.scrolled.connect(_update_count_line)
	add_child(_inventory)


# ------------------------------------------------------------- behaviour --

## *"Whatever card the mouse cursor is hovering over is displayed here."*
## A PROXY goes in the other face ([member _proxy_showcase]) — it has no
## [CardInstance] to hand [method CardPreview.show_card], and it would be
## drawn in a coloured frame if it had.
func _show_in_showcase(data: CardData) -> void:
	_variant_button.visible = not ProxyCard.is_proxy_data(data)
	if ProxyCard.is_proxy_data(data):
		_proxy_showcase.set_proxy_name(data.card_name)
		_proxy_showcase.visible = true
		_showcase.visible = false
		return
	_proxy_showcase.visible = false
	_showcase.show_card(CardInstance.new(data, -1, 0),
		_preferred_printing(data))
	var choices := CardPrintings.choices(data.card_name)
	_variant_button.disabled = choices.size() < 2 and not deck.printings.has(data.card_name)
	var selected := CardPrintings.resolve(data.card_name, _preferred_printing(data))
	var current := CardPrintings.label(selected) if not selected.is_empty() else "Automatic artwork"
	_variant_button.tooltip_text = "Card variant — %d printings\n%s" % [choices.size(), current]


func _preferred_printing(data: CardData) -> String:
	return deck.printings.get(data.card_name, filter.preferred_printing(data))


func _open_variant_dialog() -> void:
	if _dialog_busy() or _showcase._shown == null: return
	var data := _showcase._shown.data
	_show_dialog(CardVariantDialog.create(data.card_name, _preferred_printing(data),
		func(id: String) -> void: _choose_printing(data.card_name, id)))


func _choose_printing(card_name: String, id: String) -> void:
	if not id.is_empty() and CardPrintings.resolve(card_name, id).is_empty(): return
	if deck.printings.get(card_name, "") == id: return
	var before := deck.duplicate_model()
	if id.is_empty(): deck.printings.erase(card_name)
	else: deck.printings[card_name] = id
	_remember(before, "Change artwork for " + card_name)
	_dirty = true
	refresh()
	_say("Artwork selected for " + card_name)


func _add_one(card_name: String) -> bool:
	var before := deck.duplicate_model()
	var refusal := _sealed_refusal(card_name)
	if refusal == "":
		refusal = deck.add(card_name)
	if refusal != "":
		_say(refusal, true)
		return false
	_remember(before, "Add %s" % card_name)
	_dirty = true
	# `Draw.wav`, the 1997 deck surface's own slot 2 — see [DeckAudio].
	_audio.play(DeckAudio.CUE_ADD)
	refresh()
	return true


## [QoL] ENTER IN THE TYPE-AHEAD ADDS THE FIRST CARD LEFT. Ctrl+F,
## "bolt", Enter — a card into the deck without the hand leaving the
## keyboard (the owner's ask, 2026-09-06: *"do 'enter to add'"*). The
## field keeps its text and the keyboard, so four Enters are four Bolts
## and Esc hands the keyboard back ([method _on_escape]). What is added
## is the first card the Inventory SHOWS — the type-ahead narrowed by
## every other filter on the strip, in the sort the player chose — so
## what you see first is what you get. This is Enter IN THE BOX; Enter
## anywhere else is the keyboard cursor's ([method CardArea.handle_key],
## routed by [method _input] since 2026-09-08).
func _add_first_match(_typed: String) -> void:
	var first := _inventory.first_entry()
	if first == null:
		_say("Nothing in the Inventory matches \"%s\"" % filter.text, true)
		return
	if _add_one(first.card_name):
		_say("Added %s (%d in deck)" % [first.card_name,
			deck.count_of(first.card_name)])


## The whole playset at once (right-click in the Inventory) — the
## builder's own convenience, since the 1997 screen dragged copies one at
## a time out of a collection that limited them and ours does not. It
## reports what it ACTUALLY added, which it did not before: a full deck
## refused every copy and the screen still said "Added 4".
func _add_playset(card_name: String) -> void:
	var before := deck.duplicate_model()
	var added := 0
	var refusal := ""
	for _i in 4:
		refusal = _sealed_refusal(card_name)
		if refusal == "":
			refusal = deck.add(card_name)
		if refusal != "":
			break
		added += 1
	if added == 0:
		# The refusal from the attempt that FAILED. It used to call add()
		# again purely to fetch the message, which is a mutating call in an
		# error path — harmless only because every refusal here is stable.
		_say(refusal, true)
		return
	_remember(before, "Add %d %s" % [added, card_name])
	_dirty = true
	refresh()
	_say("Added %d %s" % [added, card_name])


func _remove_one(card_name: String) -> void:
	var before := deck.duplicate_model()
	var refusal := deck.remove(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Remove %s" % card_name)
	_dirty = true
	# `Discard.wav`, the 1997 deck surface's own slot 3.
	_audio.play(DeckAudio.CUE_REMOVE)
	refresh()


## The whole column at once (right-click in the Deck area). It says how
## many it took, because taking twenty copies out in one click with no
## word about it is not something a player can undo.
func _remove_all(card_name: String) -> void:
	var before := deck.duplicate_model()
	var had := deck.count_of(card_name)
	var refusal := deck.remove_all(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Remove all %s" % card_name)
	_dirty = true
	_audio.play(DeckAudio.CUE_REMOVE)
	refresh()
	_say("Removed %d %s" % [had, card_name])


# ------------------------------------------------ [QoL] the sideboard --
# One handler per gesture, each one MUTATION + UNDO STEP + refresh, in the
# same shape as the deck's own handlers above — so a sideboard change is
# undoable exactly like a deck change ([method DeckModel.duplicate_model]
# copies both piles, which is why Undo can put either back).

## SHIFT-click in the Inventory: a copy straight into the sideboard,
## without a detour through the deck.
func _add_one_side(card_name: String) -> void:
	var before := deck.duplicate_model()
	var refusal := _sealed_refusal(card_name)
	if refusal == "":
		refusal = deck.add_side(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Add %s to the sideboard" % card_name)
	_dirty = true
	refresh()
	_say("%s to the sideboard (%d)" % [card_name, deck.side_total()])


func _remove_one_side(card_name: String) -> void:
	var before := deck.duplicate_model()
	var refusal := deck.remove_side(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Remove %s from the sideboard" % card_name)
	_dirty = true
	refresh()


func _remove_all_side(card_name: String) -> void:
	var before := deck.duplicate_model()
	var had := deck.side_count_of(card_name)
	var refusal := deck.remove_all_side(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Remove all %s from the sideboard" % card_name)
	_dirty = true
	refresh()
	_say("Removed %d %s from the sideboard" % [had, card_name])


## Deck -> sideboard, one copy. The refusal is the DECK's own
## ("There is no X in this deck"), so a shift-click on a card that is not
## there says the true thing rather than a sideboard error.
func _move_to_sideboard(card_name: String) -> void:
	var before := deck.duplicate_model()
	var refusal := deck.to_sideboard(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Move %s to the sideboard" % card_name)
	_dirty = true
	refresh()
	_say("%s to the sideboard (%d)" % [card_name, deck.side_total()])


## Sideboard -> deck, one copy. [method DeckModel.to_deck] puts nothing
## back when the DECK refuses (a deck already at the 1997 500-card
## ceiling), so a refused move loses no card.
func _move_to_deck(card_name: String) -> void:
	var before := deck.duplicate_model()
	var refusal := deck.to_deck(card_name)
	if refusal != "":
		_say(refusal, true)
		return
	_remember(before, "Move %s into the deck" % card_name)
	_dirty = true
	refresh()
	# "TO THE", NOT AN ARROW. `MPlantin`, the body face then, had no
	# U+2192 and the well drew the move as "Circle of Protection: Red
	# sideboard (18)" — a gap where the direction was (caught by
	# screenshotting it, 2026-09-06). Spectral has the arrow; the words
	# stayed.
	_say("%s to the deck (%d)" % [card_name, deck.total()])


# THE DROP ROUTING. Every surface accepts a drop from every OTHER surface
# ([method CardArea._can_drop_data]), and with three of them the source
# decides what the drop MEANS: dragging a card out of the deck onto the
# sideboard moves it, dragging it onto the Inventory throws it away.

func _dropped_on_deck(card_name: String, from: String) -> void:
	if from == "sideboard":
		_move_to_deck(card_name)
	else:
		_add_one(card_name)


func _dropped_on_sideboard(card_name: String, from: String) -> void:
	if from == "deck":
		_move_to_sideboard(card_name)
	else:
		_add_one_side(card_name)


func _dropped_on_inventory(card_name: String, from: String) -> void:
	if from == "sideboard":
		_remove_one_side(card_name)
	else:
		_remove_one(card_name)


## The Inventory badge's number: the copies of [param card_name] the deck
## and its sideboard hold together.
func _placed_copies(card_name: String) -> int:
	return deck.copies_of(card_name)


# ------------------------------- [QoL] the Inventory card's mini-menu --

## The card menu's lines, the owner's own words (2026-10-28: *"add 1 / add
## 4, view large"*) and the proposal's two that take a card back.
const CARD_ADD_ONE := "Add 1"
const CARD_ADD_FOUR := "Add 4"
const CARD_TAKE_ONE := "Take 1 out"
const CARD_TAKE_ALL := "Take all out"
const CARD_VIEW := "View large"


## [QoL] A RIGHT-CLICK ON AN INVENTORY CARD OPENS ITS OWN MINI-MENU (the
## owner, 2026-10-28, ruling the second audit pass's written proposal:
## *"right-click menu on an Inventory card"*). The right-click was an
## unlabelled "add four", and the commonest correction on this screen —
## taking back a card just added — meant finding it in a deck area that
## pages. The menu says what each gesture does: `Add 1`, `Add 4` (the old
## right-click), `Take 1 out` and `Take all out` while the deck holds the
## card, and `View large`, the full-screen reader on it. It is
## `docs/glossary-1997.md`'s "mini-menu", the era's word for a right-click
## menu, and the 1997 adventure builder had one on the same row — its
## "Sell Card for %d" ([AdventureBuilder] adds it in a town). The card
## stands in the Showcase while its menu is up, so the menu is about the
## card the player can see.
func _open_card_menu(card_name: String) -> void:
	if _dialog_busy() or not CardRegistry.has_card(card_name):
		return
	_show_in_showcase(CardRegistry.get_card(card_name))
	var entries := _card_menu_entries(card_name)
	var dialog := OriginalDialog.create(card_name,
		Vector2(340, 104.0 + 32.0 * entries.size()))
	dialog.set_meta("card_menu", card_name)
	for entry in entries:
		var run: Callable = entry[1]
		var line := _menu_line(String(entry[0]))
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			run.call())
		dialog.body().add_child(line)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## `[words, Callable]` for each line of [param card_name]'s menu, in
## order. A builder that sells or only looks says so here
## ([AdventureBuilder]).
func _card_menu_entries(card_name: String) -> Array:
	var entries: Array = [
		[CARD_ADD_ONE, func() -> void:
			if _add_one(card_name):
				_say("Added %s (%d in deck)" % [card_name, deck.count_of(card_name)])],
		[CARD_ADD_FOUR, _add_playset.bind(card_name)],
	]
	if deck.count_of(card_name) > 0:
		entries.append([CARD_TAKE_ONE, func() -> void:
			_remove_one(card_name)
			_say("%s out (%d in deck)" % [card_name, deck.count_of(card_name)])])
		entries.append([CARD_TAKE_ALL, _remove_all.bind(card_name)])
	entries.append([CARD_VIEW, _view_large.bind(card_name)])
	return entries


## `View large`: [param card_name] in the Showcase and the full-screen
## reader on it — the R key's reader, with the chosen artwork.
func _view_large(card_name: String) -> void:
	if not CardRegistry.has_card(card_name):
		return
	_show_in_showcase(CardRegistry.get_card(card_name))
	if _fullscreen_card != null:
		_fullscreen_card.open_card(true)


## Redraw everything that depends on the DECK. The Inventory is not on
## that list — it shows the whole pool through the filter and changes only
## when the filter does.
func refresh() -> void:
	var current_names := deck.names()
	current_names.append_array(deck.side_names())
	CardPacks.set_current_deck_names(current_names)
	_header_label.text = deck.deck_name
	if _header_slab != null:
		_header_slab.tooltip_text = "%s\n\nDeck Info — name this deck" % deck.deck_name
	# ONE WALK for the four numbers this method letters, not five
	# ([method DeckModel.headline_counts] — third audit pass, 2026-09-01).
	var tally := deck.headline_counts()
	# The command bar letters its own count, as the screenshot does.
	if _stats_button != null:
		_stats_button.text = "Stats (%d cards)" % int(tally["total"])
	for i in _slot_buttons.size():
		_slot_buttons[i].text = _slot_label(i)
	# [QoL] the Inventory's badges follow the deck — page-sized work only.
	if _inventory != null:
		_inventory.refresh_counts()
	# [QoL] ...except under a sealed pool, where the Inventory IS a function
	# of the deck — copies in hand are copies not yet placed — so it is
	# redrawn, scroll kept. The pool is a hundred cards, not nine hundred.
	if sealed != null and _inventory != null:
		_drawn_revision = -1
		_refresh_inventory(true)
	_deck_area.set_entries(_entries_for(DeckModel.names_in(deck.counts, deck_order), deck.counts))
	_refresh_sideboard_area()
	if _drawn_printings != deck.printings:
		_drawn_printings = deck.printings.duplicate()
		_inventory.refresh_art()
		_sideboard_area.refresh_art()
		if _showcase._shown != null and not _proxy_showcase.visible:
			_show_in_showcase(_showcase._shown.data)
	# `Stats (%d cards)` (`@STATS`) is the original's own heading for these
	# numbers; the second line is s30's land/creature/spell split
	# (drawDeckStats).
	_stats_label.text = "Stats (%d cards)\nLand: %d   Creatures: %d   Spells: %d" % [
		int(tally["total"]), int(tally["land"]), int(tally["creature"]),
		int(tally["spell"])]
	# [QoL] The sideboard's own count, on the line that already carries the
	# deck's — the first of the three cues that say which pile is which.
	if deck.side_total() > 0:
		_stats_label.text += "\nSideboard: %d" % deck.side_total()
	_refresh_legality()


## [QoL] The sideboard strip's entries and its heading. Always drawn, even
## empty: a surface a player is expected to DRAG onto has to be there
## before there is anything in it.
## ...and only when it has MOVED. [method refresh] runs on every card
## click and the sideboard is the pile that changes least, so the strip
## keeps a signature of what it is showing and rebuilds its page only when
## that changes. Without the guard, adding a Mountain to the deck sorted
## and rebound the sideboard's widgets too.
var _side_signature := "-"

func _refresh_sideboard_area() -> void:
	if _sideboard_area == null:
		return
	var side_total := deck.side_total()
	var signature := "%s %d/%d" % [deck_order, side_total, deck.sideboard.size()]
	for card_name in deck.sideboard:
		signature += "|%s%d" % [card_name, int(deck.sideboard[card_name])]
	if signature == _side_signature:
		return
	_side_signature = signature
	_sideboard_area.set_entries(_entries_for(DeckModel.names_in(deck.sideboard, deck_order), deck.sideboard))
	_sideboard_area.title = "Sideboard (%d)" % side_total


## ONE PILE AS `[[CardData, count], ...]` — what [method CardArea.set_entries]
## takes, in [param order].
##
## A PROXY GETS A [CardData] TOO, from [method ProxyCard.data_for], which
## builds one and never registers it. That is what lets a proxy travel
## through the surfaces on exactly the same rails as a card — the entry
## list, the cell, the badge, the drag payload, the Showcase — while the
## face that draws it is a [ProxyFace] and not a [MiniCard]. It also means
## a card the registry somehow cannot produce is DRAWN AS A PROXY rather
## than silently dropped, which is what the old loop did: it skipped every
## name `CardRegistry.get_card` returned null for, so a proxy in the deck
## was a card the player could not see and could not remove.
func _entries_for(order: Array, pile: Dictionary) -> Array:
	var entries: Array = []
	entries.resize(order.size())
	for i in order.size():
		var card_name := String(order[i])
		var data: CardData = CardRegistry.get_card(card_name) \
			if CardRegistry.has_card(card_name) else ProxyCard.data_for(card_name)
		entries[i] = [data, int(pile.get(card_name, 0))]
	return entries


## The one line on which the screen complains. `problems()` is the DUEL's
## own two refusals in the string table's words; the duplicate advice is
## SHANDALAR's and is never a refusal.
##
## The whole text goes on the cue card and into whichever dialog the line
## opens; the line itself is CLIPPED here rather than by
## `max_lines_visible`, because it is a Button now ([QoL], see
## `_build_showcase`) and a wrapping Button grows its container instead of
## trimming — which would push the left column into the Filter strip.
const LEGALITY_CHARS := 118

## What the line last said, so a card click that does not change the
## complaint does not repaint it. Five theme overrides and two string
## builds were a fifth of the cost of every click, and the line changes
## perhaps four times in a whole session (third audit pass, 2026-09-01).
var _legality_said := ""
var _legality_color := Color(0, 0, 0, 0)

func _refresh_legality() -> void:
	var problems := deck.problems()
	var color := OriginalDialog.HIGHLIGHT
	var full := "This deck can be used in the duel."
	# [QoL] THE PROXIES COME FIRST, ahead of the two 1997 refusals, because
	# they are the only complaint on this line that no amount of adding or
	# cutting cards can answer: a deck of forty proxies is the right SIZE
	# and still cannot be duelled with. It is deliberately not one of
	# [method DeckModel.problems] — see [method DeckModel.proxy_problem]
	# for why our sentence stays out of a list of 1997 quotations.
	var proxied := deck.proxy_problem()
	if proxied != "":
		full = proxied
		color = Color8(232, 176, 96)
	elif not problems.is_empty():
		full = " ".join(problems)
		color = Color8(232, 176, 96)
	else:
		var advice := deck.over_duplicate_limit(_with_tome(), _copy_rule())
		if not advice.is_empty():
			full = "There are too many of the following Cards in your deck: " \
				+ ", ".join(advice)
			color = OriginalDialog.CHOICE
		else:
			# [QoL] THE TOURNAMENT RULES, when nothing more urgent is
			# wrong. They sit BELOW Shandalar's duplicate allowance because
			# the two overlap on copies and Shandalar's is usually the
			# TIGHTER of the two (three copies in a 40-59 card deck against
			# the DCI's four), so where both fire the Shandalar line is the
			# more useful sentence. What this adds that nothing else on
			# this screen says is the RESTRICTED and BANNED half.
			#
			# Asked only HERE, in the branch that can use the answer: this
			# method runs on every card click.
			var offences := _format_offences()
			if not offences.is_empty():
				full = _format_warning(offences.size()) \
					+ " " + " ".join(offences)
				color = OriginalDialog.CHOICE
	# [QoL] THE SIDEBOARD SIZE RULE, stated in the one place this screen
	# states its main-deck rule. It rides after whatever else the line
	# says, because it is the least of the three and never a refusal — see
	# [method DeckModel.sideboard_advice] for why fifteen is fifteen.
	var size_warning := _size_advice(deck.total())
	if not size_warning.is_empty():
		full = size_warning if full == "This deck can be used in the duel." else full + "  " + size_warning
		if problems.is_empty(): color = OriginalDialog.CHOICE
	var side := deck.sideboard_advice()
	if not side.is_empty():
		full += "  " + " ".join(side)
		if problems.is_empty():
			color = OriginalDialog.CHOICE
	if full == _legality_said and color == _legality_color:
		return
	_legality_said = full
	_legality_color = color
	_legality_label.text = full if full.length() <= LEGALITY_CHARS \
		else full.substr(0, LEGALITY_CHARS - 1).strip_edges() + "…"
	_legality_label.tooltip_text = full
	for state in ["font_color", "font_hover_color", "font_focus_color",
			"font_pressed_color"]:
		_legality_label.add_theme_color_override(state, color)
	_legality_label.add_theme_color_override("font_hover_color",
		color.lightened(0.35))


## [QoL] Clicking the complaint opens whatever answers it: `Extra Cards`
## when Shandalar would call some stack too big — that dialog cuts them —
## and `Stats` otherwise, which writes the whole problem list out instead
## of clipping it to the strip.
func _open_the_complaint() -> void:
	if deck.problems().is_empty() and not deck.over_duplicate_limit(_with_tome(), _copy_rule()).is_empty():
		_open_extra_cards()
		return
	_open_stats()


## Re-run the filter over the pool — but only when the filter has actually
## moved. A new list starts at its first card, which is the one place
## s30 resets its carousel too (`edit_deck.go:391-396`).
func _refresh_inventory(keep_scroll := false) -> void:
	if filter.revision == _drawn_revision:
		return
	_drawn_revision = filter.revision
	_remember_extras()
	_remember_filter()
	filter_passes += 1
	var entries: Array = []
	if sealed == null:
		var shown := filter.apply(_pool)
		entries.resize(shown.size())
		for i in shown.size():
			entries[i] = [shown[i], 1]
	else:
		# [QoL] THE POOL, LESS WHAT IS PLACED. What the packs dealt, through
		# the same filters and sort, each card with the copies still in
		# hand — the deck and the sideboard both count as placed
		# ([method DeckModel.copies_of]) — and a card whose last copy is
		# placed is not listed at all. That is the 1997 collection's own
		# idiom (manual ch.10: a card dragged into the deck leaves the
		# inventory), which the whole-library Inventory has no use for
		# and this one is built on.
		for data in filter.apply(_sealed_library()):
			var left: int = sealed.copies_of(data.card_name) - deck.copies_of(data.card_name)
			if left > 0:
				entries.append([data, left])
	_printing_count = _count_printings(entries) if sealed == null else 0
	_inventory.set_entries(_arranged(entries))
	if not keep_scroll:
		_inventory.reset_scroll()
	_update_count_line()
	_filter_bar.refresh()


## THE PRINTINGS ON THE LIST, for the count line's `N cards / M printings`:
## each listed card counts its printings in a set the filter shows, and
## never less than one — so a card printed once counts one whatever the
## filter says, and only the cards with several printings are asked about
## the filter at all.
##
## Each card's count is kept ([member _printing_counts]) while the sets
## shown and the pool stay as they are: with every pack on the whole list
## asked 3,684 cards on every letter typed (9-15 ms; campaign 2026-11-26).
func _count_printings(entries: Array) -> int:
	var stamp := [CardRegistry.revision, filter.sets, filter.completion_pack_on,
		filter.original_cards_on].hash()
	if stamp != _printing_counts_stamp:
		_printing_counts_stamp = stamp
		_printing_counts.clear()
	var total := 0
	for entry in entries:
		var card_name: String = (entry[0] as CardData).card_name
		var kept: int = _printing_counts.get(card_name, 0)
		if kept == 0:
			kept = 1
			var sets := _printing_sets_of(card_name)
			if sets.size() > 1:
				var count := 0
				for code in sets:
					if filter.set_on(code) and CardRegistry.card_in_set(card_name, code,
							filter.completion_pack_on, filter.original_cards_on):
						count += 1
				kept = maxi(1, count)
			_printing_counts[card_name] = kept
		total += kept
	return total


## card name -> its printings in the sets shown, for [method
## _count_printings]; let go when the sets shown or the pool change.
var _printing_counts: Dictionary = {}
var _printing_counts_stamp := -1


## EVERY CARD'S PRINTINGS, KEPT BY NAME FOR ONE REGISTRY LOAD (adventure
## campaign fix pass 2026-10-23, h5-10): `name -> PackedStringArray` of the
## set of each of [method CardPrintings.choices]' rows, in its order. Asking
## the card packs afresh for all 3,093 names with every pack on cost 30 ms
## on every Inventory fill — each opening of the builder, each filter
## click — for an answer that only a registry reload can change: the
## catalogue of printings is rebuilt in exactly one place
## (`CardPacks._configure_registry`, on a pack switched on or off or a
## rescan), and that reloads the registry, which moves
## [member CardRegistry.revision]. So the table is kept across builders
## and let go when the revision moves. By NAME, never a [CardData] — the
## exit-time rule [method CardRegistry.unload] states for every static.
static var _printing_sets: Dictionary = {}
## The [member CardRegistry.revision] [member _printing_sets] answers for.
static var _printing_sets_revision := -1


static func _printing_sets_of(card_name: String) -> PackedStringArray:
	if _printing_sets_revision != CardRegistry.revision:
		_printing_sets.clear()
		_printing_sets_revision = CardRegistry.revision
	if not _printing_sets.has(card_name):
		var sets := PackedStringArray()
		for printing in CardPrintings.choices(card_name):
			sets.append(String(printing.set))
		_printing_sets[card_name] = sets
	return _printing_sets[card_name]


## `X cards are in the list` is the 1997 cue card. The range after it is
## [QoL]: one row of nine cards is eighty-eight pages of the whole pool,
## and a player walking it deserves to know where they are.
##
## [QoL] AND THE SAME COUNT AGAIN IN THE INVENTORY'S OWN BOTTOM-RIGHT
## CORNER ([member CardArea.tally]), which is the 2026-09-03 playtest's
## ask: *"The number of cards in the bottom row should be displayed in the
## bottom right — if you filter you immediately see this number get
## smaller and see the effect of the filter!"* The line above says the
## same thing in the 1997 sentence, but it stands in the LEFT COLUMN,
## three regions away from the row it counts, so the filter's effect had
## to be looked up rather than seen. The corner is where the eye already
## is when it is on the cards.
##
## WHAT IT COUNTS, and it is not the obvious thing: [b]every card the
## filter leaves standing[/b] — the whole list — and not the nine on the
## page. The number is there to be watched while the filters and the
## type-ahead move, and a page-sized number would sit at "9 cards" from
## Abu Ja'far to Zombie Master and report nothing. `entry_count()` is the
## filtered list's length; where in it the player is standing is the
## `(first-last)` range on the line above, which is a different question.
func _update_count_line() -> void:
	var total := _inventory.entry_count()
	var first: int = mini(_inventory.offset() + 1, total)
	var last: int = mini(_inventory.offset() + _inventory.page_size(), total)
	# SHORT ENOUGH TO SURVIVE THE COLUMN. The 1997 cue-card phrasing
	# ("X cards are in the list", `Cuecards.txt`) is 38 characters with the
	# range on it, and at the 15px bold the owner asked for that needs
	# ~256px in a 236px column — so it ellipsised away the very range it
	# was there to show (caught by screenshotting it, 2026-09-05). The
	# echo of the era's voice is worth less than the number, so the number
	# stays and the sentence goes: both figures fit at full size.
	_count_label.text = "%d cards" % total
	if sealed != null:
		# [QoL] Under a sealed pool the number is COPIES IN HAND, not names
		# — the question the pool poses — and the line says whose they are.
		total = _copies_listed()
		_count_label.text = "%d %s" % [total, _pool_caption()]
	if _inventory.entry_count() > _inventory.page_size():
		_count_label.text += " — showing %d-%d" % [first, last]
	_inventory.tally = "%d card%s" % [total, "" if total == 1 else "s"]
	if sealed == null and _printing_count > total:
		_count_label.text = "%d cards / %d printings" % [total, _printing_count]
		_count_label.tooltip_text = "Showing %d-%d. Use Card variant to choose a printing." % [first, last]
	else:
		_count_label.tooltip_text = ""


## A line ON THE DARK WELL: white, no outline, and emboldened when it is
## the count — the owner asked for *"white text, larger and bold on that
## inset"*. The body face is our Spectral and we ship its Regular cut
## only, so the weight is synthesised ([method GameSkin.emboldened]) the
## way [method UiChrome.menu_button] does for the shell buttons; there is
## no bold companion to ask for.
func _well_label(size: int, heavy: bool) -> Label:
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", WELL_INK)
	# A one-pixel dark seat, not a four-pixel ring: enough to hold the
	# letters off a busy ground, invisible as an edge.
	lab.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 1)
	lab.add_theme_constant_override("outline_size", 0)
	var body: Font = GameSkin.font("font_body")
	if body != null:
		if heavy:
			lab.add_theme_font_override("font", GameSkin.emboldened(body, 0.05))
		else:
			lab.add_theme_font_override("font", body)
	return lab


## A line in the era's voice, cleared after a few seconds — the duel
## screen's warningMsg treatment, on the builder's own header.
func _say(text: String, warning := false) -> void:
	_status_label.text = text.replace("\n", "  ")
	# PALE ON THE WELL. This line was lettered in dark ink, the way the
	# original letters its light-faced buttons, from when the strip WAS a
	# light face; the strip became a dark inset on 2026-09-05 and the
	# owner asked for white on it, which [method _well_label] gave the
	# count line — but every message written here put the ink back, so
	# "Added 4 Lightning Bolt" was near-black on near-black (caught by
	# screenshotting it, 2026-09-06). The voice is the well's own pale
	# now, and a warning is a light warm red that reads on the dark ground
	# rather than the deep red that read on the pale one.
	_status_label.add_theme_color_override("font_color",
		WELL_WARNING if warning else WELL_INK)
	_status_timer = 4.0


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			_status_label.text = _resting_line()
			_status_label.add_theme_color_override("font_color", WELL_INK)


## The well's line once a message has had its few seconds: nothing here; a
## builder with something to keep saying ([AdventureBuilder] looking only)
## names it.
func _resting_line() -> String:
	return ""


# -------------------------------------------------------- the mini-menu --

func _run_command(label: String) -> void:
	# `Button.wav`, the 1997 deck surface's own slot 4 — every command
	# arrives here, from the bar and from both menus, so this is the one
	# place a button cue belongs.
	_audio.play(DeckAudio.CUE_BUTTON)
	match label:
		"New deck": _new_deck()
		"Load deck": _open_load_dialog()
		"Save deck": _save_deck()
		"Consolidate duplicate cards": _toggle_consolidate()
		"Clear deck": _clear_deck()
		"Restore deck": _restore_deck()
		"Sort deck": _open_deck_order()
		"Stats": _open_stats()
		"Music", "Sound Effects": _toggle_sound_setting(label)
		"Exit deck builder": _exit()
		"Extra Cards": _open_extra_cards()
		"Move by color into deck": _open_group_move(true)
		"Move by color out of deck": _open_group_move(false)
		"Filters": _filter_bar.open_all_menu()
		"Undo": _undo_last()
		"Redo": _redo_last()
		"Big cards": _toggle_big_cards()
		DRAG_COMMAND: _toggle_drag_moves()
		"Add basic land": _open_land_dialog()
		"Add proxy card": _open_proxy_dialog()
		"Copy deck to": _open_copy_dialog()
		"Deck notes": _open_notes_dialog()
		"Sideboard": _open_sideboard_dialog()
		"Import deck": _open_import_dialog()
		"Export deck": _open_export_dialog()
		"Booster Draft": DraftSetup.open_on(self)
		AI_COMMAND: AutoDeckWindow.open_on(self)


# ------------------------------------------------- [QoL] the deck slots --

## Put the deck in this slot on the surface. Nothing is saved and nothing
## is prompted for: the deck you leave stays in its slot, in memory, ready
## to come back to — that is what makes this cheaper than save-and-load and
## therefore worth having. `Save deck` still writes the file.
##
## NEVER UNDER A DIALOG (2026-10-03). The scrim stops the mouse and not the
## keyboard, so a slot button that still held focus answered Space under an
## open `@SAVE` — and the prompt's "No" then discarded the deck that had
## just been switched ONTO the surface, which nobody had asked about. The
## exit walk ([method _confirm_discard_all]) switches only between
## questions, after the last one was dismissed.
func _switch_slot(index: int) -> void:
	if index == _slot or index >= _slots.size() or _dialog_busy():
		return
	_slots[_slot] = deck
	_slot_dirty[_slot] = _dirty
	_slot = index
	deck = _slots[index]
	_dirty = _slot_dirty[index]
	_side_signature = "-"
	# The undo and the cleared deck belong to the deck that was on the
	# surface, not to this one.
	_cleared = null
	_undo = null
	_clear_button.text = "Clear deck"
	refresh()
	_say("Deck%d — %s" % [index + 1, deck.deck_name])


## Point the surface at a different model, keeping the slot in step. Every
## command that REPLACES the deck (New, Load, Restore) goes through this,
## or the slot would still hold the model the screen has stopped showing.
func _set_deck(model: DeckModel) -> void:
	deck = model
	_slots[_slot] = model
	# The strip's cheap-redraw guard compares CONTENTS, and two different
	# decks can hold the same sideboard, so nothing here needs forcing —
	# but a slot switch DOES need it, because `_sideboard_area` may be
	# showing a pile the new model happens to match by signature only
	# after the entries were built from the old one. Cheapest correct
	# answer: forget what the strip is showing whenever the model changes.
	_side_signature = "-"


## [QoL] `Copy deck to…` — FORK the deck on the surface into another slot.
##
## The slots were shipped for *"trying a variant"* and only half did it:
## you could hold three decks at once but not start the second one from
## the first, so a variant meant building forty cards again or a save, a
## load and a rename. One copy, and Deck2 is the deck you were just
## looking at, with `(copy)` on its title so `Save deck` cannot overwrite
## the original by accident.
func _open_copy_dialog() -> void:
	if _dialog_busy():
		return
	if deck.total() + deck.side_total() == 0:
		_say("There is nothing to copy", true)
		return
	var dialog := OriginalDialog.create("Copy deck to", Vector2(400, 260))
	dialog.body().add_child(OriginalDialog.label(
		"Put a copy of %s in which deck?" % deck.deck_name, 14))
	for i in SLOTS:
		if i == _slot:
			continue
		var target := i
		# `@DECKNUMBERS`' own names for the slots.
		var line := _menu_line("Deck%d%s" % [i + 1,
			"" if _slots[i].total() == 0 else "  (holds %d cards)" % _slots[i].total()])
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			_confirm_copy_over(target))
		dialog.body().add_child(line)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## ASK BEFORE THE COPY LANDS ON UNSAVED WORK (2026-10-03). The copy
## replaced whatever the target slot held, and a slot holding changes that
## were never saved went without a word — the one loss the slots' own exit
## walk ([method _confirm_discard_all]) exists to prevent. An empty slot,
## or one whose deck is saved on disk, is copied over as before.
func _confirm_copy_over(index: int) -> void:
	var target: DeckModel = _slots[index]
	if not _slot_dirty[index] or target.total() + target.side_total() == 0:
		_copy_deck_to(index)
		return
	var dialog := _deck_save_question(
		"Deck%d holds %s, which has not been saved. Replace it with a copy of %s?"
		% [index + 1, target.deck_name, deck.deck_name])
	dialog.add_button("Yes").pressed.connect(func() -> void:
		dialog.dismiss()
		_copy_deck_to(index))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


func _copy_deck_to(index: int) -> void:
	var copy := deck.duplicate_model()
	copy.deck_name = "%s (copy)" % deck.deck_name
	_slots[index] = copy
	_slot_dirty[index] = true
	_remember_file(index, "", "")
	refresh()
	_say("Copied to Deck%d as %s" % [index + 1, copy.deck_name])


# ------------------------------------------------------ [QoL] the undo --

## Keep [param before] — the deck as it was — as the step [param what]
## can be undone to. Taken by every mutation, and KEPT ONLY WHEN THE
## MUTATION SUCCEEDED: the second audit pass (2026-08-31) found that a
## refused change (a fifth copy in a full deck, a Remove with nothing to
## remove) snapshotted the deck anyway and so quietly ate the step the
## player actually wanted back. A new step ends whatever Redo held.
func _remember(before: DeckModel, what: String) -> void:
	_undo_steps.append({"deck": before, "what": what})
	if _undo_steps.size() > UNDO_DEPTH:
		_undo_steps.pop_front()
	_redo_steps.clear()


## `Undo` — put back what the last change took away; the deck it leaves
## is Redo's next step.
func _undo_last() -> void:
	if _undo_steps.is_empty():
		_say("There is nothing to undo", true)
		return
	var step: Dictionary = _undo_steps.pop_back()
	_redo_steps.append({"deck": deck.duplicate_model(), "what": step["what"]})
	_put_step(step["deck"] as DeckModel)
	var undone := String(step["what"])
	_say("Undone: %s" % undone if undone != "" else "Undone")


## `Redo` — the change Undo took back, made again; the deck it leaves is
## Undo's next step once more.
func _redo_last() -> void:
	if _redo_steps.is_empty():
		_say("There is nothing to redo", true)
		return
	var step: Dictionary = _redo_steps.pop_back()
	_undo_steps.append({"deck": deck.duplicate_model(), "what": step["what"]})
	_put_step(step["deck"] as DeckModel)
	var redone := String(step["what"])
	_say("Redone: %s" % redone if redone != "" else "Redone")


## One step of the history onto the surface.
func _put_step(model: DeckModel) -> void:
	_set_deck(model)
	_dirty = true
	# `deck_order` is NOT touched: `Sort deck` is the DISPLAY's order and undo
	# is about the deck's contents. Resetting it threw the area back into
	# insertion order on every undo and made `Sort deck` a click you had to
	# repeat (third audit pass, 2026-09-01).
	refresh()


## Every deck the history holds, both ways — what a change to the cards
## themselves (the adventure's Sell) must reach as well as the surface.
func _history_models() -> Array[DeckModel]:
	var out: Array[DeckModel] = []
	for step in _undo_steps + _redo_steps:
		out.append(step["deck"] as DeckModel)
	return out


## FORGET EVERY STEP THAT NO LONGER CHANGES ANYTHING (the 0.50.65 bug
## campaign, k2-3), after a change to the history's decks themselves (the
## adventure's Sell trims them all): "Add Mahamoti Djinn" undone and the
## Djinn then sold left a Redo that put back the very deck on the surface
## and still said "Redone: Add Mahamoti Djinn". An Undo step's change runs
## from its deck to the next step's (the surface's, for the newest); a Redo
## step's from the step after it (the surface's, for the next one) to its
## own. A step whose two ends are the same deck goes, words and all; the
## steps either side then meet on that same deck, so the history still
## walks one change at a time.
func _drop_idle_steps() -> void:
	var back: Array[Dictionary] = []
	for k in _undo_steps.size():
		var after: DeckModel = deck if k == _undo_steps.size() - 1 \
			else _undo_steps[k + 1]["deck"] as DeckModel
		if not (_undo_steps[k]["deck"] as DeckModel).same_as(after):
			back.append(_undo_steps[k])
	var ahead: Array[Dictionary] = []
	for k in _redo_steps.size():
		var before: DeckModel = deck if k == _redo_steps.size() - 1 \
			else _redo_steps[k + 1]["deck"] as DeckModel
		if not (_redo_steps[k]["deck"] as DeckModel).same_as(before):
			ahead.append(_redo_steps[k])
	_undo_steps = back
	_redo_steps = ahead


## [QoL] What the mini-menu writes on the `Undo` line — the change that
## will come back, not just the word. `_undo_label` was recorded by every
## mutation and then read by nothing at all until this pass.
func _undo_menu_label() -> String:
	return "Undo" if _undo_label == "" else "Undo %s" % _undo_label


## The `Redo` line, the same way: the change it would make again.
func _redo_menu_label() -> String:
	if _redo_steps.is_empty():
		return "Redo"
	var what := String(_redo_steps[-1]["what"])
	return "Redo" if what == "" else "Redo %s" % what


# ------------------------------------------- [QoL] add basic land --

## `Add basic land` — the pool's most repeated action, and the one the
## screen made most expensive. A 40-card deck wants seventeen or so basic
## lands; every one of them was a separate click on the Inventory, after
## a filter or a search to find the land in the first place. This asks for
## a colour and a number once.
##
## It is not 1997, but it is not foreign to it either: Shandalar itself
## adds basic lands to an under-sized deck (manual ch.10 — *"the Shandalar
## Dueling Commission temporarily adds random basic lands"*), and the
## duplicate rule the same chapter states exempts basics precisely because
## a deck is expected to be full of them.
const BASIC_LANDS: Array = [
	["Plains", Mtg.ManaColor.W], ["Island", Mtg.ManaColor.U],
	["Swamp", Mtg.ManaColor.B], ["Mountain", Mtg.ManaColor.R],
	["Forest", Mtg.ManaColor.G],
]


func _open_land_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Add basic land", Vector2(400, 320))
	dialog.body().add_child(OriginalDialog.label(
		"How many, and of which land?", 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(OriginalDialog.label("Number", 14))
	# `OriginalDialog.field` — the era's sunken box. A bare SpinBox put a
	# modern widget in the middle of a 1997 dialog.
	var spin := OriginalDialog.field(80.0)
	spin.min_value = 1
	spin.max_value = 40
	spin.value = 4
	row.add_child(spin)
	dialog.body().add_child(row)
	for entry in BASIC_LANDS:
		var card_name := String(entry[0])
		if not CardRegistry.has_card(card_name):
			continue
		var line := _menu_line(card_name)
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			_add_basic_land(card_name, int(spin.value)))
		dialog.body().add_child(line)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


func _add_basic_land(card_name: String, wanted: int) -> void:
	var before := deck.duplicate_model()
	var added := 0
	var refusal := ""
	for _i in wanted:
		refusal = _sealed_refusal(card_name)
		if refusal == "":
			refusal = deck.add(card_name)
		if refusal != "":
			break
		added += 1
	if added == 0:
		_say(refusal, true)
		return
	_remember(before, "Add %d %s" % [added, card_name])
	_dirty = true
	refresh()
	_say("Added %d %s" % [added, card_name])


# ------------------------------------------------ [QoL] the sealed deck --
# THE PACK-OPENING HALF OF THE 1997 SEALED DECK SCREEN. The shell offered
# it — `@SHELLSCREEN_DUEL`: *"Sealed Deck: Compete in the most popular form
# of Magic Tournament."* — and the string table roughed the whole screen
# in (`@SHELLPAGE_SEALEDDECK`, `@SEALEDDECK_FOILPACKSCREEN`, see
# [SealedPool]) without a line of code behind it. This is the owner's
# brief of 2026-09-07 built on those strings: a dice medallion on the
# command bar, a window that deals packs, and an Inventory that then
# offers only what was dealt. The tournament ladder is not here.

## The window's title, in the owner's words; the 1997 foil-pack screen's
## was "Sealed Deck Tournament Information".
const SEALED_TITLE := "Sealed Deck Tournament Simulation"
## Its one subtitle, the owner's brief, with the deck floor the 1997
## strings state (`@SHELLPAGE_SEALEDDECK`: *"Minimum deck size: 40
## cards"*) — the 1998 strategy guide put the format in a sentence too
## (*"You take a Sealed Deck and a booster, and are supposed to make a
## forty card deck out of it."*, p.75), which is quoted in [SealedPool]
## and not lettered here: one subtitle, the owner's.
const SEALED_BRIEF := "Make the most of the random selection, and make yourself a deck of at least %d cards."
## The four numbers the window asks for: label, [SealedPool] property,
## the caption that says what one of them holds, and the spinner's
## ceiling. The captions are the owner's pack shapes verbatim.
const SEALED_ROWS: Array = [
	["Booster packs", "boosters",
		"15 cards — 1 rare, 3 uncommons, 1 land, 10 commons",
		SealedPool.MOST_PACKS],
	["Starter packs", "starters",
		"the tournament pack: 60 cards — 3 rares, 9 uncommons, 26 commons, 22 lands",
		SealedPool.MOST_PACKS],
	["Free lands, of each type", "free_lands",
		"Plains, Island, Swamp, Mountain and Forest",
		SealedPool.MOST_FREE_LANDS],
	["Random cards", "extras",
		"any card in the library, whatever its rarity",
		SealedPool.MOST_EXTRAS],
]
## `@SEALEDDECK_FOILPACKSCREEN`'s own two headings and
## `@SHELLPAGE_SEALEDDECK`'s count line.
const SEALED_PACKS_HEAD := "Your Starters and Boosters"
const SEALED_CARDS_HEAD := "Cards In Pack"
const SEALED_COUNT_LINE := "Each player gets %d cards"
## The letters the card lines wear: the slot's initial, a dot for a land,
## and L for a legend in the rare slot. The slots deal by PRINTED rarity
## ([SealedPool]'s sheets), so the rare slot deals rares, a rare legend
## among them, and a legend printed uncommon comes in an uncommon slot
## and wears U ([method _sealed_letter_key]).
const SEALED_SLOT_LETTERS := {"legendary": "L", "rare": "R", "uncommon": "U",
	"common": "C", "land": "•"}
## Under the brief, the line that asks whether to start from nothing.
const SEALED_FRESH_LINE := "Start from an empty deck (Restore deck brings this one back)"
## The card pool's heading, its two 1997 list-window buttons
## (`@LONGLIST`: "Select All" / "Clear All"), and the pool line's word
## for no set ticked — the dice stay grey until one is.
const SEALED_POOL_HEAD := "Card pool — the packs are dealt from these sets"
const SEALED_ALL_SETS := "Select All"
const SEALED_NO_SETS := "Clear All"
const SEALED_EMPTY_POOL := "Tick a set to deal from."
## The right-hand list before the first throw.
const SEALED_EMPTY_HINT := "Open the packs to see what you are dealt."


## The medallion's click: up, it opens the window and stays up — it goes
## down only once a pool is in force; down, it puts the library back.
func _on_dice_pressed() -> void:
	if sealed != null:
		_leave_sealed()
		return
	_dice_button.set_pressed_no_signal(false)
	_open_sealed_window()


## [QoL] The pool medallion's click: with the builder's pool in force it
## puts the library back; with another pool or none in force it puts the
## builder's pool in force; with no pool built yet it opens the builder
## and stays up.
func _on_pool_pressed() -> void:
	if _auto_pool == null:
		_pool_button.set_pressed_no_signal(false)
		AutoDeckWindow.open_on(self)
		return
	if sealed == _auto_pool:
		_leave_sealed()
		return
	_enter_sealed(_auto_pool)


## [QoL] AUTODECK'S DELIVERY ([AutoDeckWindow]): the deck
## [param auto] builds goes on the surface as one undoable step, and its
## pool goes under the pool medallion and into force, so the Inventory
## shows what the deck was built from less what it took — the player
## modifies from there, saves or plays. Nothing asks about the deck that
## was on the surface: `Undo` puts it back, which is cheaper than a
## question.
func _take_auto_deck(auto: AutoDeck) -> void:
	var before := deck.duplicate_model()
	var built := auto.build()
	_set_deck(built)
	_remember_file(_slot, "", "")
	_remember(before, AI_COMMAND)
	_cleared = null
	_dirty = true
	_clear_button.text = "Clear deck"
	refresh()
	_auto_pool = auto.to_sealed_pool()
	_enter_sealed(_auto_pool)
	_say("%s — %d cards built from %s" % [built.deck_name, built.total(), auto.pool_label])


## Why the pool refuses [param card_name] into the deck or the sideboard,
## or "" — the one gate every door into the deck passes through
## ([method _add_one], [method _add_playset], [method _add_one_side],
## [method _add_basic_land], and the drops that route to them). Copies
## are counted across both piles ([method DeckModel.copies_of]), as the
## model counts them. `Load deck`, `Import deck` and a proxy are not
## policed: a pool is a promise the player made, and the 1997 screen
## offered `Load tournament...` beside it.
func _sealed_refusal(card_name: String) -> String:
	if sealed == null:
		return ""
	var held := sealed.copies_of(card_name)
	if held == 0:
		return "Your sealed pool has no %s" % card_name
	if deck.copies_of(card_name) >= held:
		if held == 1:
			return "Your sealed pool holds only one %s" % card_name
		return "Your sealed pool holds only %d %s" % [held, card_name]
	return ""


## The dealt cards as [CardData], for the filter to walk.
##
## THE QUIET FETCH, and the reason is a card pack. A pool dealt with Pack 3
## on holds names the registry drops the moment that pack goes off, and
## [signal CardPacks.changed] refreshes this Inventory while they are still
## in [member sealed]. [method CardRegistry.get_card] is the LOUD fetch —
## it pushes `CardRegistry: unknown card 'X'` per name, so one toggle
## printed one error per dealt pack card (reproduced 2026-09-17,
## `tests/ui/test_draft_pack_fingerprints_2026_09_17.gd`). The shelf simply
## has fewer cards on it until the pack returns.
##
## THE SAME ARRAY WHILE THE NAMES STAND (the smoothness campaign of
## 2026-12-07, smoothshell F2): [method DeckFilter.apply] keeps its sort for
## the same Array only, and under a pool every add, remove, sale and letter
## typed redraws the Inventory ([method refresh]) — a new Array each time
## sorted a hero's 3,000 cards again, 32-40 ms each. It is kept while the
## pool and the registry load are the same and the pool holds no name the
## Array was not built with; a name come (a pick, a deal) builds it anew. A
## name gone (the adventure's sale of the last copy) leaves the Array as it
## is: its card stays in it with no copy, and every reader asks the copies
## ([method SealedPool.copies_of]) — the Inventory lists only cards with a
## copy in hand. Callers only read it.
var _sealed_cards: Array = []
var _sealed_cards_pool: SealedPool = null
var _sealed_cards_names: Dictionary = {}
var _sealed_cards_registry := -1


func _sealed_library() -> Array:
	if is_same(sealed, _sealed_cards_pool) and _sealed_cards_registry == CardRegistry.revision \
			and _sealed_names_kept():
		return _sealed_cards
	var out: Array = []
	for card_name in sealed.names():
		if CardRegistry.has_card(card_name):
			out.append(CardRegistry.get_card(card_name))
	_sealed_cards = out
	_sealed_cards_pool = sealed
	_sealed_cards_names.clear()
	for card_name in sealed.counts:
		_sealed_cards_names[card_name] = true
	_sealed_cards_registry = CardRegistry.revision
	return out


## Whether every name [member sealed] holds was there when [member
## _sealed_cards] was built.
func _sealed_names_kept() -> bool:
	if sealed.counts.size() > _sealed_cards_names.size():
		return false
	for card_name in sealed.counts:
		if not _sealed_cards_names.has(card_name):
			return false
	return true


## Copies on the Inventory's list, all entries together.
func _copies_listed() -> int:
	return _inventory.copies_shown()


## Put [param pool] in force: the medallion goes down, the Inventory
## becomes the pool less what is placed, and its badge — copies placed
## (deck and sideboard) on the whole library, the question there — becomes
## the entry's own count, copies IN HAND, from the second copy on, the
## manual's *"tiny number on the single representative card"*.
func _enter_sealed(pool: SealedPool, fresh := false) -> void:
	_put_pool_in_force(pool)
	if fresh and deck.total() + deck.side_total() > 0:
		# `Clear deck`'s own route, so `Restore deck` can undo it — and,
		# like it, no older `Undo` step that would jump past the clear.
		_cleared = deck.duplicate_model()
		deck.clear()
		_undo = null
		_clear_button.text = "Restore deck"
		refresh()
	_drawn_revision = -1
	_refresh_inventory()
	_say(("Card pool — %s" if pool == _auto_pool else "Sealed Deck — %s") % pool.summary())


## The Inventory's entries in the order they are laid out: the sort's. A
## builder with a reason of its own puts some first ([CollectionBuilder]).
func _arranged(entries: Array) -> Array:
	return entries


## [param pool] in force WITHOUT DRAWING IT: [member sealed], the
## medallions and the Inventory's badge. [method _enter_sealed] draws the
## Inventory straight after; a builder that opens on a pool of its own
## calls this alone from [method _before_first_fill], and the first fill
## draws it — once, where calling [method _enter_sealed] there walked the
## pool a second time for the same page.
func _put_pool_in_force(pool: SealedPool) -> void:
	sealed = pool
	# One medallion down at a time: the dice for a dealt pool, the pool
	# disc for AutoDeck's.
	_dice_button.set_pressed_no_signal(pool != _auto_pool)
	if _pool_button != null:
		_pool_button.set_pressed_no_signal(pool == _auto_pool)
	_inventory.count_source = Callable()
	_inventory.badge_min = 2


## The whole library back, the badge back to copies placed. The deck
## built from the pool stays as it is.
func _leave_sealed() -> void:
	sealed = null
	_dice_button.set_pressed_no_signal(false)
	if _pool_button != null:
		_pool_button.set_pressed_no_signal(false)
	_inventory.badge_min = 1
	_inventory.count_source = _placed_copies
	_drawn_revision = -1
	_refresh_inventory()
	_say("The whole library is back in the Inventory")


## Deal a pool from the four numbers in [param settings] (the
## [SealedPool] property names) and the cards of [param sets],
## remembering both; [param roll] is the seed, 0 for a fresh one. No
## sets at all: the whole library, the window's deal before it had a
## pool of its own (2026-09-25) — nothing is remembered for it.
func _deal_sealed(settings: Dictionary, roll := 0, sets: Array = []) -> SealedPool:
	var pool := SealedPool.new()
	for key in settings:
		pool.set(key, int(settings[key]))
		Settings.set_value(String(SEALED_SETTINGS[key]), int(settings[key]))
	if not sets.is_empty():
		Settings.set_value(SEALED_SETS_SETTING, sets.duplicate())
	var seed_used := roll
	while seed_used == 0:
		seed_used = randi()
	pool.deal(_pool if sets.is_empty() else _sealed_source(sets), seed_used)
	return pool


## The sets the Sealed Deck window deals from: the remembered choice
## trimmed to the sets in play, or every set in play when nothing was
## remembered. A remembered choice none of whose sets is in play — an
## expansion pack turned off since — leaves the window with nothing
## ticked and says so, rather than dealing from a library the player
## did not ask for.
func _sealed_sets() -> Array[String]:
	var active := CardRegistry.active_set_order()
	if not Settings.has_value(SEALED_SETS_SETTING):
		return active
	var out: Array[String] = []
	var saved: Variant = Settings.get_value(SEALED_SETS_SETTING, [])
	if saved is Array or saved is PackedStringArray:
		for value in saved:
			# A set code is text (review 2026-10-21, ui-4): `String(4)` is
			# a script error that stopped the Sealed Deck window reading
			# its sets. [method Settings.coerce] reads anything else as "",
			# which no set is.
			var code := String(Settings.coerce(value, ""))
			if active.has(code) and not out.has(code):
				out.append(code)
	return out


## The cards of [param sets] as the Inventory would list them — the
## Extras window's two switches honoured through [method
## CardRegistry.card_in_set], the way [method AutoDeck.pool_from_sets]
## honours them — and the five basic lands whatever the sets: a
## booster's land slot is a basic, whichever set printed it, and the
## registry files each basic under Unlimited alone, which dealt a
## Fourth Edition pool with no land at all. The library a sealed deal
## draws its sheets from.
func _sealed_source(sets: Array) -> Array:
	var out: Array = []
	for data in _pool:
		if SealedPool.LAND_NAMES.has(data.card_name):
			out.append(data)
			continue
		for code in sets:
			if CardRegistry.card_in_set(data.card_name, String(code),
					filter.completion_pack_on, filter.original_cards_on):
				out.append(data)
				break
	return out


## [param sets] named for the pool line, the AutoDeck window's way:
## "Every set" for all of them, up to three names, "N sets" beyond.
static func _sealed_pool_name(sets: Array) -> String:
	var active := CardRegistry.active_set_order()
	var names: PackedStringArray = []
	for code in active:
		if sets.has(code):
			names.append(String(DeckFilter.SET_LABELS.get(code, String(code).to_upper())))
	if names.is_empty():
		return "No set"
	if names.size() == active.size():
		return "Every set"
	if names.size() > 3:
		return "%d sets" % names.size()
	return ", ".join(names)


## THE WINDOW. The title and the brief, the card pool — the sets in
## play as a grid of ticks, the AutoDeck window's own, with what the
## ticked ones put on the sheets under it (2026-09-25) — the four
## numbers with what each one holds and `Each player gets N cards`
## under them, then the dice — every press of them a fresh deal — and,
## once there is a deal, the foil-pack screen's two lists: the packs
## down the left, the selected pack's cards down the right lettered by
## slot, with a hover on a card putting it in the Showcase, which the
## window leaves uncovered. `Done` puts the pool in force; `Cancel` and
## Escape leave the library as it was. The medallion is up throughout,
## and goes down with Done.
func _open_sealed_window() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create(SEALED_TITLE, SEALED_WINDOW_SIZE)
	dialog.set_meta("sealed_window", true)
	var body := dialog.body()
	body.add_theme_constant_override("separation", 6)
	body.add_child(OriginalDialog.label(SEALED_BRIEF % DeckModel.MIN_CARDS, 14, true))
	var fresh := {"on": bool(Settings.get_value(SEALED_FRESH_SETTING, true))}
	var fresh_line := _menu_line(_check_text(fresh["on"], SEALED_FRESH_LINE))
	fresh_line.name = "FreshLine"
	fresh_line.custom_minimum_size.x = 0
	fresh_line.pressed.connect(func() -> void:
		fresh["on"] = not fresh["on"]
		fresh_line.text = _check_text(fresh["on"], SEALED_FRESH_LINE)
		Settings.set_value(SEALED_FRESH_SETTING, fresh["on"]))
	body.add_child(fresh_line)
	body.add_child(HSeparator.new())

	# The dice first, though they sit under the numbers: the pool's line
	# greys them while no set is ticked.
	var throw := OriginalDialog.button("Open the packs",
		Vector2(196, FilterBar.DICE_SIZE + 8))
	throw.name = "DealButton"

	# The card pool: the sets in play as a grid of ticks, and under it
	# what the ticked ones put on the four sheets — a starter wants three
	# rares it has not dealt already, and a small set says so here.
	body.add_child(OriginalDialog.label(SEALED_POOL_HEAD, 14, true))
	var chosen := {"sets": _sealed_sets()}
	var set_grid := GridContainer.new()
	set_grid.name = "SetGrid"
	set_grid.columns = 4
	set_grid.add_theme_constant_override("h_separation", 6)
	set_grid.add_theme_constant_override("v_separation", 0)
	var set_lines := {}
	var pool_line := OriginalDialog.label("", 12)
	pool_line.name = "PoolLine"
	pool_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pool_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var repool := func() -> void:
		for code in set_lines:
			set_lines[code].text = _check_text(chosen["sets"].has(code),
				String(DeckFilter.SET_LABELS.get(code, String(code).to_upper())))
		throw.disabled = chosen["sets"].is_empty()
		if chosen["sets"].is_empty():
			pool_line.text = SEALED_EMPTY_POOL
			return
		var sheet := SealedPool.sheets(_sealed_source(chosen["sets"]))
		var spells: int = sheet["rare"].size() + sheet["uncommon"].size() + sheet["common"].size()
		pool_line.text = "%s — %d cards: %d rare, %d uncommon, %d common, %d land" % [
			_sealed_pool_name(chosen["sets"]), spells + sheet["land"].size(),
			sheet["rare"].size(), sheet["uncommon"].size(), sheet["common"].size(),
			sheet["land"].size()]
	for code in CardRegistry.active_set_order():
		var set_code := String(code)
		var line := _menu_line("")
		line.name = "Set_" + set_code
		line.custom_minimum_size = Vector2(150, 22)
		line.add_theme_font_size_override("font_size", 13)
		line.pressed.connect(func() -> void:
			var sets: Array[String] = chosen["sets"].duplicate()
			if sets.has(set_code):
				sets.erase(set_code)
			else:
				sets.append(set_code)
			chosen["sets"] = sets
			repool.call())
		set_lines[set_code] = line
		set_grid.add_child(line)
	body.add_child(set_grid)
	var pool_row := HBoxContainer.new()
	pool_row.add_theme_constant_override("separation", 8)
	var all_sets := OriginalDialog.button(SEALED_ALL_SETS, Vector2(92, 24))
	all_sets.name = "AllSetsButton"
	all_sets.pressed.connect(func() -> void:
		chosen["sets"] = CardRegistry.active_set_order()
		repool.call())
	pool_row.add_child(all_sets)
	var no_sets := OriginalDialog.button(SEALED_NO_SETS, Vector2(92, 24))
	no_sets.name = "NoSetsButton"
	no_sets.pressed.connect(func() -> void:
		var none: Array[String] = []
		chosen["sets"] = none
		repool.call())
	pool_row.add_child(no_sets)
	pool_row.add_child(pool_line)
	body.add_child(pool_row)
	repool.call()
	body.add_child(HSeparator.new())

	# The four numbers, each with what one of them holds beside it.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	var spins := {}
	var count_line := OriginalDialog.label("", 14, true)
	count_line.name = "CountLine"
	var recount := func(_value: float = 0.0) -> void:
		var pool := SealedPool.new()
		for key in spins:
			pool.set(key, int(spins[key].value))
		count_line.text = SEALED_COUNT_LINE % pool.card_total()
	for row in SEALED_ROWS:
		var key := String(row[1])
		grid.add_child(OriginalDialog.label(String(row[0]), 14))
		var spin := OriginalDialog.field(72.0)
		spin.name = key.capitalize().replace(" ", "") + "Field"
		spin.min_value = 0
		spin.max_value = int(row[3])
		spin.value = int(Settings.get_value(String(SEALED_SETTINGS[key]),
			SealedPool.new().get(key)))
		spin.value_changed.connect(recount)
		spins[key] = spin
		grid.add_child(spin)
		grid.add_child(OriginalDialog.label(String(row[2]), 12))
	body.add_child(grid)
	body.add_child(count_line)
	recount.call()
	body.add_child(HSeparator.new())

	# The dice, and the tally of the last throw beside them.
	var throw_row := HBoxContainer.new()
	throw_row.add_theme_constant_override("separation", 12)
	# The medallion itself, at its own size, on the button that throws.
	var dice_art := FilterBar.sheet_cell("filter_icons", FilterBar.DICE_CELL[0],
		FilterBar.DICE_CELL[1])
	if dice_art != null:
		throw.icon = dice_art
		throw.add_theme_constant_override("h_separation", 10)
	throw_row.add_child(throw)
	var tally := OriginalDialog.label("", 13)
	tally.name = "PoolTally"
	tally.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	throw_row.add_child(tally)
	body.add_child(throw_row)

	# `@SEALEDDECK_FOILPACKSCREEN`: the packs, and the selected pack's cards.
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 14)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var packs_column := VBoxContainer.new()
	packs_column.name = "Packs"
	packs_column.add_theme_constant_override("separation", 4)
	packs_column.custom_minimum_size.x = TAB_SIZE.x
	packs_column.add_child(OriginalDialog.label(SEALED_PACKS_HEAD, 13, true))
	var packs_scroll := ScrollContainer.new()
	packs_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	packs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var packs_list := VBoxContainer.new()
	packs_list.name = "PackList"
	packs_list.add_theme_constant_override("separation", 2)
	packs_scroll.add_child(packs_list)
	packs_column.add_child(packs_scroll)
	split.add_child(packs_column)
	split.add_child(VSeparator.new())
	var cards_column := VBoxContainer.new()
	cards_column.name = "Cards"
	cards_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_column.add_theme_constant_override("separation", 4)
	cards_column.add_child(OriginalDialog.label(SEALED_CARDS_HEAD, 13, true))
	var cards_scroll := ScrollContainer.new()
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cards_list := GridContainer.new()
	cards_list.name = "PackCards"
	cards_list.columns = LIST_COLUMNS
	cards_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_list.add_theme_constant_override("v_separation", 0)
	cards_list.add_theme_constant_override("h_separation", 12)
	cards_scroll.add_child(cards_list)
	cards_column.add_child(cards_scroll)
	split.add_child(cards_column)
	body.add_child(split)

	cards_list.add_child(OriginalDialog.label(SEALED_EMPTY_HINT, 13))

	var view := {"pool": null}
	var done := dialog.add_button("Done")
	done.disabled = true
	done.pressed.connect(func() -> void:
		var pool: SealedPool = view["pool"]
		dialog.dismiss()
		if pool != null:
			_enter_sealed(pool, fresh["on"]))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)

	throw.pressed.connect(func() -> void:
		var settings := {}
		for key in spins:
			settings[key] = int(spins[key].value)
		var pool := _deal_sealed(settings, 0, chosen["sets"])
		view["pool"] = pool
		tally.text = pool.summary()
		done.disabled = pool.total() == 0
		_fill_pack_list(packs_list, cards_list, pool)
		_audio.play(DeckAudio.CUE_ADD))
	_show_dialog(dialog)


## The packs down [param packs_list] as a row of toggles, the first one
## down, and its cards in [param cards_list].
func _fill_pack_list(packs_list: VBoxContainer, cards_list: GridContainer,
		pool: SealedPool) -> void:
	for old in packs_list.get_children():
		packs_list.remove_child(old)
		old.queue_free()
	var buttons: Array[Button] = []
	for i in pool.packs.size():
		var pack: Dictionary = pool.packs[i]
		var button := OriginalDialog.button("%s  (%d)" % [String(pack["title"]),
			(pack["cards"] as Array).size()], Vector2(TAB_SIZE.x, 26))
		button.name = "PackButton"
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		buttons.append(button)
		button.pressed.connect(func() -> void:
			for other in buttons:
				other.set_pressed_no_signal(other == button)
			_fill_pack_cards(cards_list, pack))
		packs_list.add_child(button)
	if buttons.is_empty():
		_fill_pack_cards(cards_list, {"title": "", "cards": []})
		return
	buttons[0].button_pressed = true
	_fill_pack_cards(cards_list, pool.packs[0])


## The [constant SEALED_SLOT_LETTERS] key for [param card_name]: its
## slot, except that a legend says so.
func _sealed_letter_key(card_name: String) -> String:
	var slot := SealedPool.slot_of(card_name)
	if slot == "rare":
		var data := CardRegistry.get_card(card_name)
		if data != null and DeckStats.rarity_tier(data) == "legendary":
			return "legendary"
	return slot


## One pack's cards, lettered by slot, a hover putting the card in the
## Showcase.
func _fill_pack_cards(cards_list: GridContainer, pack: Dictionary) -> void:
	for old in cards_list.get_children():
		cards_list.remove_child(old)
		old.queue_free()
	var cards: Array = pack["cards"]
	for card_name in cards:
		var letter := String(SEALED_SLOT_LETTERS.get(_sealed_letter_key(card_name), " "))
		var line := OriginalDialog.choice_line("%s   %s" % [letter, card_name])
		line.custom_minimum_size = Vector2(200, 22)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.mouse_entered.connect(func() -> void:
			var data := CardRegistry.get_card(card_name)
			if data != null:
				_show_in_showcase(data))
		cards_list.add_child(line)
	if cards.is_empty():
		cards_list.add_child(OriginalDialog.label("(nothing dealt)", 14))


# ------------------------------------------ the two recovered 1997 commands --

## `@EXTRACARDSDIALOG` (`s30/assets/text/Menus.txt:36-40`), all four of its
## lines: *"Extra Cards"*, *"There are too many of the following Cards in
## your deck."*, and its two buttons — *"Remove Extra Cards"* and *"Edit
## Deck"*.
##
## This is the one mistake the screen could REPORT and not repair. The
## legality line has always said the sentence; the 1997 dialog is what
## acts on it, and cutting eleven stacks back to the Shandalar allowance by
## hand — find the card, right-click it out, put the allowance back — is
## the most tedious thing this screen can ask of a player. It is one undo
## step, like every other bulk change here.
##
## The limit is SHANDALAR's, scaled by deck size (DeckModel.DUPLICATE_TABLE),
## so this is advice the player asked for and never a refusal: the Deck
## Builder itself allows any number. The adventure's builder judges by the
## 1997 deck builder's own rule ([method _copy_rule]) and asks as it is left
## ([AdventureBuilder]): [param then] runs once the extras are removed.
func _open_extra_cards(then := Callable()) -> void:
	if _dialog_busy():
		return
	var over := deck.over_duplicate_limit(_with_tome(), _copy_rule())
	var dialog := OriginalDialog.create("Extra Cards",
		Vector2(520, 200.0 + 24.0 * mini(over.size(), 8)))
	if over.is_empty():
		dialog.body().add_child(OriginalDialog.label(
			"No card is over the Shandalar limit for a deck this size.", 14))
		dialog.add_button("OK").pressed.connect(dialog.dismiss)
		_show_dialog(dialog)
		return
	dialog.body().add_child(OriginalDialog.label(
		"There are too many of the following Cards in your deck.", 14))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, mini(over.size(), 8) * 24)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line in over:
		column.add_child(OriginalDialog.label(line, 13))
	scroll.add_child(column)
	dialog.body().add_child(scroll)
	dialog.add_button("Remove Extra Cards").pressed.connect(func() -> void:
		dialog.dismiss()
		_trim_duplicates()
		if then.is_valid():
			then.call())
	dialog.add_button("Edit Deck").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


func _trim_duplicates() -> void:
	var before := deck.duplicate_model()
	var removed := deck.trim_duplicates(_with_tome(), _copy_rule())
	if removed == 0:
		_say("There are no extra cards", true)
		return
	_remember(before, "Remove Extra Cards")
	_dirty = true
	refresh()
	_say("Removed %d extra card%s" % [removed, "" if removed == 1 else "s"])


## `Move by color &into deck` and `Move by color o&ut of deck`
## (`@DECKSURFACE_ADVENTURE`, Menus.txt:196-197) through `@GROUPMOVE`'s own
## picker (:25-32) — *"Select Which Color(s) to Move"*, and its six entries
## in its own order: Black, Blue, Green, Red, White, Artifact. They tick
## INDEPENDENTLY, because "move black and blue out" is one gesture in the
## original and two here otherwise. Which cards a colour moves — its basic
## land with it — is [method DeckModel.moves_with_colors].
##
## Recolouring a deck is what this is for, and doing it by hand means
## finding every card of a colour in a deck area that pages. `Artifact` is
## `@GROUPMOVE`'s own sixth entry and means the colourless cards.
const GROUP_MOVE: Array = [
	["Black", Mtg.ManaColor.B], ["Blue", Mtg.ManaColor.U],
	["Green", Mtg.ManaColor.G], ["Red", Mtg.ManaColor.R],
	["White", Mtg.ManaColor.W], ["Artifact", 0],
]


## The picker for one direction, [param into] the deck or out of it. A
## colour with nothing to move is greyed, as 1997 greyed it
## (`check_colors_inout_edited_deck` lit only the colours the deck — or,
## moving in, the cards outside it — held). Moving in, a line under the
## heading says what goes in ([method _group_move_scope]).
func _open_group_move(into := false) -> void:
	if _dialog_busy():
		return
	var picked := {}
	var scope := _group_move_scope() if into else ""
	var dialog := OriginalDialog.create("", Vector2(420, 400.0 + (44.0 if into else 0.0)))
	dialog.set_meta("group_move", "into" if into else "out")
	dialog.body().add_child(OriginalDialog.label(
		"Select Which Color(s) to Move", 15))
	if into:
		var said := OriginalDialog.wrapped(scope, 12)
		said.custom_minimum_size.x = 360
		dialog.body().add_child(said)
	var names := _group_move_names(into)
	for entry in GROUP_MOVE:
		var color := int(entry[1])
		var label := String(entry[0])
		var line := _menu_line("[  ] " + label)
		line.disabled = not _any_moves(names, color)
		line.pressed.connect(func() -> void:
			picked[color] = not bool(picked.get(color, false))
			line.text = ("[x] " if picked[color] else "[  ] ") + label)
		dialog.body().add_child(line)
	dialog.add_button("OK").pressed.connect(func() -> void:
		dialog.dismiss()
		var colors: Array = []
		for color in picked:
			if picked[color]:
				colors.append(color)
		if into:
			_move_in_by_color(colors)
		else:
			_move_out_by_color(colors))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## Whether any of [param names] moves with [param color].
static func _any_moves(names: Array, color: int) -> bool:
	for card_name in names:
		if DeckModel.moves_with_colors(String(card_name), [color]):
			return true
	return false


## The names a move could take: the deck's own going out; coming in, the
## cards [method _group_move_candidates] would offer for any colour.
func _group_move_names(into: bool) -> Array:
	if not into:
		return deck.counts.keys()
	var out: Array = []
	for entry in _group_move_candidates([]):
		out.append(entry[0])
	return out


## What `Move by color into deck` puts in, in words: under a pool (the
## hero's cards, a sealed deal, a draft, AutoDeck's pool) every copy of the
## colours not placed yet, as 1997's adventure moved every copy outside the
## deck; over the whole library [QoL] one copy of each card of the colours
## the Inventory shows and the deck lacks. The basic lands of the colours
## come too only where they are cards someone owns ([method
## _group_move_brings_lands]).
func _group_move_scope() -> String:
	if _group_move_brings_lands():
		return "Every copy of these colors not yet in the deck goes in, their basic lands too."
	if sealed != null:
		return "Every copy of these colors left in the pool goes in, basic lands aside."
	return "One copy of each card of these colors the Inventory shows and the deck lacks goes in, basic lands aside."


## Whether `Move by color into deck` brings each colour's basic land with
## it, as 1997 did (its `move_colors_fromto_global_deck`). Only where the
## lands are a collection's own cards ([AdventureBuilder]: the hero's):
## the library holds every land without end, and a sealed deal, a draft or
## AutoDeck's pool hands out its free lands thirty or sixty of each —
## `Add basic land` is the door for those. Going OUT, a colour's land
## always goes with it.
func _group_move_brings_lands() -> bool:
	return false


## `[name, copies]` that `Move by color into deck` would put in for
## [param colors] (every colour for an empty list): under a pool each card
## with copies left — whatever the filters show, as 1997 moved from the
## whole collection; over the whole library each card the Inventory lists
## that neither pile holds yet, one copy.
func _group_move_candidates(colors: Array) -> Array:
	var wanted: Array = colors if not colors.is_empty() \
		else GROUP_MOVE.map(func(entry: Array) -> int: return int(entry[1]))
	var lands := _group_move_brings_lands()
	var out: Array = []
	var shown: Array = _sealed_library() if sealed != null else filter.apply(_pool)
	for data in shown:
		var card_name: String = (data as CardData).card_name
		if not lands and DeckFormat.is_basic(card_name):
			continue
		var left: int = sealed.copies_of(card_name) - deck.copies_of(card_name) \
			if sealed != null else 1 - mini(deck.copies_of(card_name), 1)
		if left > 0 and DeckModel.moves_with_colors(card_name, wanted):
			out.append([card_name, left])
	return out


## `Move by color into deck` for [param colors]: what [method
## _group_move_candidates] offers goes in, one undo step, until the deck is
## full (the duel's 200 names / 500 cards — said, and what fitted stays).
func _move_in_by_color(colors: Array) -> void:
	if colors.is_empty():
		_say("No colors were selected", true)
		return
	var before := deck.duplicate_model()
	var moved := 0
	var refusal := ""
	for entry in _group_move_candidates(colors):
		var card_name := String(entry[0])
		for _i in int(entry[1]):
			refusal = _sealed_refusal(card_name)
			if refusal == "":
				refusal = deck.add(card_name)
			if refusal != "":
				break
			moved += 1
		if refusal == DeckModel.TOO_MANY_CARDS:
			break
	if moved == 0:
		_say(refusal if refusal != "" else "There are no such cards to move into the deck", true)
		return
	_remember(before, "Move by color into deck")
	_dirty = true
	_audio.play(DeckAudio.CUE_ADD)
	refresh()
	var note := " — it holds no more" if refusal == DeckModel.TOO_MANY_CARDS else _move_in_note()
	_say("Moved %d card%s into the deck%s" % [moved, "" if moved == 1 else "s", note], note != "")


## What else `Move by color into deck` says after its count when the deck
## did not fill up: nothing here; the adventure's builder names the
## handicaps that kept copies out ([AdventureBuilder]).
func _move_in_note() -> String:
	return ""


func _move_out_by_color(colors: Array) -> void:
	if colors.is_empty():
		_say("No colors were selected", true)
		return
	var before := deck.duplicate_model()
	var removed := deck.remove_by_color(colors)
	if removed == 0:
		_say("There are no such cards in this deck", true)
		return
	_remember(before, "Move by color out of deck")
	_dirty = true
	refresh()
	_say("Moved %d card%s out of the deck" % [removed, "" if removed == 1 else "s"])


# ------------------------------------------------ [QoL] notes and export --

## `Deck notes` — the free text saved with the deck (DeckModel.notes). The
## 1997 `@TITLEDIALOG` collected a Comments field beside the Title, so the
## idea is the era's; the file format that carries it is ours, and it
## carries it as `# note:` comment lines so that a deck with notes still
## loads everywhere a deck without them did.
func _open_notes_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Deck notes", Vector2(520, 400))
	dialog.body().add_child(OriginalDialog.label(
		"Why these cards, what it fears, what to swap:", 14))
	var edit := TextEdit.new()
	edit.text = TextGuard.clean_lines(deck.notes)
	edit.custom_minimum_size = Vector2(460, 220)
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.add_theme_stylebox_override("normal",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	edit.add_theme_stylebox_override("focus",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	edit.add_theme_color_override("font_color", OriginalDialog.CHOICE_LIT)
	dialog.body().add_child(edit)
	dialog.add_button("OK").pressed.connect(func() -> void:
		# As typed, the first line's indent too (gap review 2026-11-10,
		# r6-1): a whole-text `strip_edges()` took it — and so counted OK on
		# unchanged notes that open on an indented list as an edit.
		var typed := DeckModel.notes_as_typed(edit.text)
		if typed != deck.notes:
			# An undo step of its own: without one, `Undo` jumped past the
			# note to the edit before it (2026-10-03).
			_remember(deck.duplicate_model(), "Deck notes")
			deck.notes = typed
			_dirty = true
		dialog.dismiss()
		_say("Deck notes kept — they save with the deck"))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	edit.grab_focus()


## [QoL] `Sideboard` — the strip's own menu. It exists for two reasons and
## the first is DISCOVERABILITY: shift-click is not a 1997 gesture and a
## gesture a player cannot find is a gesture they do not have, so the one
## place this screen lists its commands says what the strip is and how to
## fill it. The second is the two bulk moves, which are fifteen clicks
## each by hand and one undo step here.
##
## The size rule is stated HERE as well as on the legality line, in the
## same words and with the same disclaimer — [constant
## DeckModel.SIDEBOARD_SIZE] is modern Magic's number, not the 1997
## game's, and this screen never pretends otherwise.
func _open_sideboard_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Sideboard", Vector2(540, 340))
	var count := OriginalDialog.label(
		"%d cards in the sideboard." % deck.side_total(), 15)
	dialog.body().add_child(count)
	var how := OriginalDialog.label(
		"Shift-click a card to send one copy across — from the Inventory or"
		+ " the deck into the sideboard, from the sideboard into the deck."
		+ " Dragging between the three areas does the same.", 13)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 480
	dialog.body().add_child(how)
	var rule := OriginalDialog.label(
		"Fifteen cards is the usual size. That number is modern Magic's"
		+ " convention, not a 1997 rule — the original's Deck Builder had"
		+ " no sideboard at all — so it is advice here and never a refusal.",
		12)
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.custom_minimum_size.x = 480
	dialog.body().add_child(rule)
	var into_deck := _menu_line("Move the whole sideboard into the deck")
	into_deck.pressed.connect(func() -> void:
		dialog.dismiss()
		_sideboard_bulk(true))
	dialog.body().add_child(into_deck)
	var empty := _menu_line("Empty the sideboard")
	empty.pressed.connect(func() -> void:
		dialog.dismiss()
		_sideboard_bulk(false))
	dialog.body().add_child(empty)
	dialog.add_button("Done").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## Both bulk moves, in one undo step. [param into_deck] false empties the
## pile instead of moving it across.
func _sideboard_bulk(into_deck: bool) -> void:
	if deck.side_total() == 0:
		_say("The sideboard is empty", true)
		return
	var before := deck.duplicate_model()
	var moved := 0
	var refusal := ""
	for card_name in deck.side_names():
		for _i in deck.side_count_of(card_name):
			refusal = deck.to_deck(card_name) if into_deck \
				else deck.remove_side(card_name)
			if refusal != "":
				break
			moved += 1
		if refusal != "":
			break
	if moved == 0:
		_say(refusal, true)
		return
	_remember(before, "Move the sideboard into the deck" if into_deck
		else "Empty the sideboard")
	_dirty = true
	refresh()
	_say("%d card%s %s" % [moved, "" if moved == 1 else "s",
		"moved into the deck" if into_deck else "taken out of the sideboard"])
	if refusal != "":
		_say(refusal, true)


## `Export deck` — the formats a deck is worth sending somewhere else in
## (DeckStore.EXPORT_FORMATS says which and why), offered through the same
## mini-menu shape every other list on this screen uses; and first, the list
## on the clipboard, as Import deck takes one pasted (GitHub issue #45). The
## adventure's builder has it too ([AdventureBuilder]).
func _open_export_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Export deck", Vector2(560, 320))
	var copy := _menu_line(COPY_AS_TEXT)
	copy.pressed.connect(func() -> void:
		dialog.dismiss()
		_copy_deck_text())
	dialog.body().add_child(copy)
	var where := OriginalDialog.label("Or save %s as a file in %s:" % [deck.deck_name,
		ProjectSettings.globalize_path(DeckStore.EXPORT_DIR)], 14)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where.custom_minimum_size.x = 500
	dialog.body().add_child(where)
	for entry in DeckStore.EXPORT_FORMATS:
		var line := _menu_line(String(entry[0]))
		var extension := String(entry[1])
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			_export_deck(extension))
		dialog.body().add_child(line)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


const COPY_AS_TEXT := "Copy as text — to paste on a deck site or in a chat"
const COPIED := "%s is on the clipboard: %d cards as text."


## The deck's list on the clipboard.
func _copy_deck_text() -> void:
	var cards := deck.total() + deck.side_total()
	if cards == 0:
		_say("There is nothing to export.", true)
		return
	DisplayServer.clipboard_set(deck.to_plain_text())
	_say(COPIED % [deck.deck_name, cards])


func _export_deck(extension: String) -> void:
	var written: Array = []
	var refusal := DeckStore.export_deck(deck, extension, written)
	if refusal != "":
		_say(refusal, true)
		return
	var said := DeckStore.EXPORTED % String(written[0]).get_file()
	# A MicroProse .dck leaves out the cards the original game has no number
	# for, and says how many (the bug campaign c12, F7).
	if extension == ".dck":
		var left_out := deck.dck_left_out_note(DeckStore.dck_ids())
		if left_out != "":
			said += " " + left_out
	_say(said)


# ------------------------------------------------------- [QoL] import --
# `Import deck` is the other end of the `Export deck` road: a deck from
# ANYWHERE, in any of the three formats [DeckList] reads, with every name
# this game does not implement becoming a PROXY instead of an error.
#
# BOTH DOORS ARE OFFERED, and the reason is that a decklist travels two
# genuinely different ways:
#
#   From a file…      the deck the player POINTS AT — a `.dck` out of a
#                     real 1997 install's Decks folder, a `.dec` another
#                     program exported, a `.deck` a friend sent. It is the
#                     only door that reaches a path outside this game's
#                     two deck directories, and routing by EXTENSION is
#                     free there, which is how `.dck` finds the MicroProse
#                     parser without anyone being asked which format they
#                     have.
#   Paste a decklist… how a decklist actually moves TODAY: out of a forum
#                     post, a Discord message, or another site's export
#                     box, as text with no file anywhere in the story.
#                     There is no extension to route on, so the format is
#                     SNIFFED ([method DeckStore.looks_like_dck]).
#
# Neither is a superset of the other, both are two dozen lines, and both
# end in the same [method _take_import] — one code path from the fold
# onwards, exactly like the two ways of getting a proxy.

## `FileDialog` is Godot's, not the era's, and this is the one place this
## screen shows a control it did not draw. The alternative was to build a
## 1997-styled directory browser, which is a filesystem widget's worth of
## work to reach a file the player already knows the path of — and the
## paste box beside it is the door most players will actually use.
## ASKS FIRST, like `Load deck`. An import REPLACES the deck on the
## surface ([method _take_import]) and this door walked straight into that
## — `@SAVE` never came up, so an hour's unsaved building was gone the
## moment a file was picked. `Load deck` has asked since the second audit
## pass and *"From disk…"* inherits it by going through the load dialog;
## this was the one door left, noted in `docs/ROADMAP.md` ("Left open by
## this pass") and fixed here because the same pass owns every other door
## that can lose a deck.
func _open_import_dialog() -> void:
	_confirm_discard(_show_import_dialog)


func _show_import_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Import deck", Vector2(520, 300))
	var how := OriginalDialog.label(
		"Import a .txt, .deck, .dec or .dck file. An unavailable card becomes a"
		+ " proxy: you can see the deck and build with it, but not duel"
		+ " with it. For plain text, a blank line after the main deck starts"
		+ " the sideboard. Explicit SB: markers take precedence.", 13)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 460
	dialog.body().add_child(how)
	var from_file := _menu_line("From a file…")
	from_file.pressed.connect(func() -> void:
		dialog.dismiss()
		_open_import_file_browser())
	dialog.body().add_child(from_file)
	var paste := _menu_line("Paste a decklist…")
	paste.pressed.connect(func() -> void:
		dialog.dismiss()
		_open_paste_dialog())
	dialog.body().add_child(paste)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## The file half. `ACCESS_FILESYSTEM` because the whole point is a file
## OUTSIDE `res://decks` and `user://decks` — `Load deck` already lists
## those two.
func _open_import_file_browser() -> void:
	_open_deck_file_browser("Import deck", _import_file)


## THE ONE FILE BROWSER, for both doors that reach outside this game's own
## two deck folders: `Import deck`'s *"From a file…"* and `Load Deck`'s
## *"From disk…"*. They differ only in what they do with the path, so they
## differ only in [param then].
##
## `FileDialog` is Godot's, not the era's, and this is the one place this
## screen shows a control it did not draw. The alternative was to build a
## 1997-styled directory browser, which is a filesystem widget's worth of
## work to reach a file the player already knows the path of.
func _open_deck_file_browser(title: String, then: Callable) -> void:
	var picker := FileDialog.new()
	picker.name = "DeckFileBrowser"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.title = title
	picker.use_native_dialog = false
	for entry in DeckStore.IMPORT_FILTERS:
		picker.add_filter(String(entry).split(" ; ")[0],
			String(entry).split(" ; ")[1])
	picker.size = Vector2i(640, 460)
	# Modal like every other dialog on this screen — [method _dialog_busy]
	# only sees [OriginalDialog]s, and this is the one control that is not
	# one, so it enforces its own.
	picker.exclusive = true
	picker.file_selected.connect(func(path: String) -> void:
		then.call(path)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered()


func _import_file(path: String) -> void:
	var report: Array = []
	var imported := DeckStore.import_file(path, report)
	if imported == null:
		_refuse_file(path, report)
		return
	# A deck file's own `name:` header wins, and a file that has none is
	# named after itself — the same fallback [method DeckList.load_file]
	# already applies, which is why nothing is done here for it.
	_take_import(imported, report)


## The paste half — a text box in the era's own chrome, the same shape
## `Deck notes` uses. `Import` reads whatever is in it.
func _open_paste_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Paste a decklist", Vector2(560, 460))
	var how := OriginalDialog.label(
		"Use lines like 4 Lightning Bolt. A blank line after the main deck"
		+ " starts the sideboard. If any SB: markers are present, only marked"
		+ " lines are sideboard. Use name: for a title. The 1997 .dck format"
		+ " is read too.", 13)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 500
	dialog.body().add_child(how)
	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(500, 260)
	edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	edit.add_theme_stylebox_override("normal",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	edit.add_theme_stylebox_override("focus",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	edit.add_theme_color_override("font_color", OriginalDialog.CHOICE_LIT)
	dialog.body().add_child(edit)
	dialog.add_button("Import").pressed.connect(func() -> void:
		dialog.dismiss()
		_import_pasted(edit.text))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	edit.grab_focus()


func _import_pasted(text: String) -> void:
	if text.strip_edges() == "":
		_say("There is nothing to import", true)
		return
	var report: Array = []
	var imported := DeckStore.import_text(text, DeckModel.DEFAULT_NAME, report)
	if imported == null:
		_say(String(report[0]) if not report.is_empty()
			else DeckStore.PASTE_ERROR, true)
		return
	_take_import(imported, report)


## PUT AN IMPORTED DECK ON THE SURFACE. Shared by both doors, and it is
## the same landing [method _load_deck] makes: the slot follows the model
## ([method _set_deck]), the undo and the cleared deck belong to the deck
## that has just left, and nothing is written to disk — an import is a
## deck on the surface until `Save deck` says otherwise, which is what
## keeps `user://decks` the player's own and not a scrapbook of every file
## they have looked at.
##
## `_dirty` is TRUE, unlike a load: an imported deck has no file of ours
## behind it, so leaving without saving really would lose it, and `@SAVE`
## must ask.
func _take_import(model: DeckModel, report: Array) -> void:
	_set_deck(model)
	_remember_file(_slot, "", "")    # an import saves under its title
	_cleared = null
	_undo = null
	_dirty = true
	_clear_button.text = "Clear deck"
	refresh()
	var line := "%s imported (%d cards)" % [deck.deck_name, deck.total()]
	if report.is_empty():
		_say(line)
	else:
		_say("%s — %s" % [line, String(report[0])], true)


# -------------------------------------------- [QoL] the deliberate proxy --

## `Add proxy card` — a stand-in for a card the player MEANS to have,
## typed rather than imported. The same object either way: this is
## [method DeckModel.add_proxy], and so is the importer's fold
## ([method DeckStore._fold]) — one dictionary entry, one count, one code
## path, which is the whole reason a proxy is defined as *a name the
## registry does not know* rather than as a flag somebody has to set.
##
## It REFUSES A NAME THE POOL ALREADY HAS, and that refusal is the point:
## if the card is implemented there is nothing to stand in for, and adding
## the real card is both what the player wants and one click away in the
## Inventory. Saying so is more useful than silently adding it.
func _open_proxy_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Add proxy card", Vector2(480, 340))
	var how := OriginalDialog.label(
		"A proxy is a stand-in for an unavailable card — its name on"
		+ " plain card stock, with 'proxy' where"
		+ " the rules text goes. A deck holding one can be built, saved and"
		+ " looked at, but not duelled with.", 13)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 420
	dialog.body().add_child(how)
	dialog.body().add_child(OriginalDialog.label("Card name", 14))
	var edit := LineEdit.new()
	edit.custom_minimum_size = Vector2(420, 28)
	edit.placeholder_text = "Shivan Dragon"
	dialog.body().add_child(edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(OriginalDialog.label("Number", 14))
	var spin := OriginalDialog.field(80.0)
	spin.min_value = 1
	spin.max_value = 40
	spin.value = 1
	row.add_child(spin)
	dialog.body().add_child(row)
	dialog.add_button("OK").pressed.connect(func() -> void:
		dialog.dismiss()
		_add_proxy(edit.text.strip_edges(), int(spin.value)))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	edit.grab_focus()


## [param wanted] copies of one proxy, in ONE undo step — the shape every
## bulk change on this screen has ([method _add_basic_land] is the model).
func _add_proxy(card_name: String, wanted: int) -> void:
	if card_name == "":
		_say("A proxy needs a name", true)
		return
	if CardRegistry.has_card(card_name):
		_say("%s is in the card pool — add the card itself" % card_name, true)
		return
	var before := deck.duplicate_model()
	var added := 0
	var refusal := ""
	for _i in wanted:
		refusal = deck.add_proxy(card_name)
		if refusal != "":
			break
		added += 1
	if added == 0:
		_say(refusal, true)
		return
	_remember(before, "Add %d %s (proxy)" % [added, card_name])
	_dirty = true
	refresh()
	_say("Added %d %s — %s" % [added, card_name, ProxyCard.RULES_TEXT])


## Every dialog currently on the screen, front-most last.
func open_dialogs() -> Array[OriginalDialog]:
	var out: Array[OriginalDialog] = []
	for child in get_children():
		if child is OriginalDialog and not child.is_queued_for_deletion():
			out.append(child)
	return out


## Is a dialog already up? Every opener asks first — a 1997 dialog is
## modal, and two of them on screen at once is not a state the original
## could reach. Some openers checked and some did not, so a second click
## on `Stats`, on the Deck Header or on `Load deck` stacked a second copy.
func _dialog_busy() -> bool:
	return not open_dialogs().is_empty() or _notice_open() \
		or (_fullscreen_card != null and _fullscreen_card.is_open())


## The pack-requirement question is a [method UiChrome.action_popup] veil,
## not an [OriginalDialog], so [method open_dialogs] never saw it and the
## screen's own key handler went on running underneath: Enter added the
## Inventory's first card to the very deck the question was about
## ([method _input]), and the popup's focused button never fired.
func _notice_open() -> bool:
	return is_instance_valid(_pack_requirement_notice) \
		and not _pack_requirement_notice.is_queued_for_deletion()


## PUT A DIALOG UP, MODALLY. [OriginalDialog] is a panel and nothing more —
## it draws no blocker — so before this every click that MISSED the panel
## went straight through to whatever was under it: with the Stats window
## open you could still right-click a column out of the deck, and with the
## save prompt up you could still edit the deck it was asking about. The
## scrim is a full-screen [Control] that swallows those clicks, added just
## under the dialog and freed with it.
##
## It is not a dim overlay: the 1997 dialogs do not darken the screen
## behind them, and a Control with no drawing of its own is invisible.
## [param blocker_z] is the scrim's layer, one under the dialog's own. It
## is a parameter for exactly one caller: the Q/Esc menu opens OVER
## whatever was already on screen ([method _open_deck_menu]), so its
## blocker has to sit over that dialog and not under it.
func _show_dialog(dialog: OriginalDialog, blocker_z := 199) -> void:
	var scrim := Control.new()
	scrim.name = "DialogScrim"
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.z_index = blocker_z
	add_child(scrim)
	add_child(dialog)
	dialog.tree_exited.connect(func() -> void:
		if is_instance_valid(scrim):
			scrim.queue_free())
	# THE KEYBOARD COMES OFF THE SCREEN BEHIND (2026-10-03). The scrim
	# swallows clicks, not keys: a command-bar button that kept the focus
	# answered Space under the dialog — on a slot button that switched
	# decks under an open `@SAVE`, and its "No" then discarded the wrong
	# deck. The focus is RELEASED, not handed to the dialog's first button:
	# nothing fences Godot's arrow-key focus search inside the window, so
	# from a foot button an arrow walked straight back out onto the
	# Inventory and Enter there added a card under the open dialog (pinned
	# by `test_an_open_dialog_keeps_the_keyboard`). A caller with a field
	# or a line to type in still takes the focus from here.
	var held := get_viewport().gui_get_focus_owner()
	if held != null and not dialog.is_ancestor_of(held):
		held.release_focus()


## The same commands as a right-click mini-menu on the deck surface —
## `docs/glossary-1997.md` fixes "mini-menu" as the original's word for
## a right-click context menu. One at a time: a mini-menu is modal in
## spirit, and rapid right-clicks used to stack them.
func _open_mini_menu() -> void:
	if _dialog_busy():
		return
	# `panel_dark_stone`, not the knot: a list of choices in CHOICE colour
	# reads as grey on grey over the knot pattern, which a screenshot pass
	# caught. The knot stays where it belongs, on the duel's card popup.
	# The height follows the list rather than being a number: the menu grew
	# from twelve entries to fourteen and a fixed 430 put `Export deck`
	# under the Cancel button.
	# 24 for the line, 8 for the VBox's separation, and 72 for the margins,
	# the Cancel button and the gap above it — measured, because a fixed
	# 430 put the last two entries under the button when the menu grew.
	var labels := _command_labels()
	# Keep a growing command list on the viewport. The draft entry pushed
	# the old 8px-gap menu four pixels beyond each edge at 1280×800, and
	# Redo and Move by color into deck (2026-10-28) took it to 26 lines,
	# which a 4px gap put past the window's own margin and behind a scroll
	# (measured at 1280×800): the gap is what the margin leaves over per
	# line, between 1 (the 27 lines of 0.80.4) and 8.
	var room := size.y - 2.0 * OriginalDialog.SCREEN_MARGIN - 72.0
	var gap := clampf(floorf(room / labels.size()) - 24.0, 1.0, 8.0)
	var dialog := OriginalDialog.create("",
		Vector2(380, 72.0 + (24.0 + gap) * labels.size()))
	dialog.body().add_theme_constant_override("separation", int(gap))
	for label in labels:
		var line := _menu_line(_menu_text(label))
		if label == AI_COMMAND:
			# The one emphasised line — see [constant AI_COMMAND].
			line.add_theme_color_override("font_color", UiChrome.CHOSEN)
		elif label == "Undo" or label == "Redo":
			# ONE ROW EACH (the 0.50.65 bug campaign, k2-2). These two carry
			# the change's own words, which a card's name can make longer
			# than the line: "Redo Remove all Circle of Protection:
			# Artifacts from the sideboard" folded onto a second row, and
			# the gap above, worked out for one row a line, then pushed
			# Cancel off the stone (at 1280 × 800 and at 800 × 600). The
			# line ends in "…" instead, the whole words on its tooltip.
			line.autowrap_mode = TextServer.AUTOWRAP_OFF
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if line.text != label:
				line.tooltip_text = line.text
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			_run_command(label))
		dialog.body().add_child(line)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## A filter button's own mini-menu (see [signal FilterBar.menu_requested]),
## with the string table's entries and, when the filter compares against a
## number, the number too. A menu of CHECKS (`relabel` present) stays open
## while its lines are ticked, the Inventory re-listing under it, and
## closes on `Done`; the filter window's request is a different window
## ([method _open_filter_window]).
func _open_filter_menu(request: Dictionary) -> void:
	if _dialog_busy():
		return
	if bool(request.get("window", false)):
		_open_filter_window(request)
		return
	var lines: Array = request["lines"]
	var relabel: Callable = request.get("relabel", Callable())
	var enabled: Callable = request.get("enabled", Callable())
	var extra := 1 if enabled.is_valid() else 0
	var dialog := OriginalDialog.create(String(request["title"]),
		Vector2(400, 130.0 + 26.0 * (lines.size() + extra)))
	dialog.set_meta("filter_menu", true)
	if enabled.is_valid():
		# The 1997 window's master switch, at the head of its own list —
		# `@LONGLIST`'s first line, "Enable Filter".
		var master := _menu_line(_check_text(enabled.call(), "Enable Filter"))
		master.pressed.connect(func() -> void:
			request["set_enabled"].call(not enabled.call())
			master.text = _check_text(enabled.call(), "Enable Filter"))
		dialog.body().add_child(master)
		dialog.body().add_child(HSeparator.new())
	var amount: Callable = request.get("amount", Callable())
	# A MENU THAT CARRIES A NUMBER STAYS OPEN, like a menu of checks
	# (2026-09-11). It used to close on the pick, taking the `Number` field
	# with it: choosing `Equal to` dismissed the dialog before the number
	# beneath it could be touched, so setting "cost = 3" meant right-
	# clicking the medallion twice and the field looked like decoration.
	# 1997 asks for both halves in ONE gesture too — `GLE_FILTER`
	# (`deckdll.cpp:7600`) pops `show_dialog_filter_gle` from the menu item
	# itself and only then writes the mode — which is what the number on
	# this menu is for, and what its own `Done` button already implied.
	var stays_open := relabel.is_valid() or amount.is_valid()
	var rows: Array[Button] = []
	for i in lines.size():
		var line := _menu_line(String(lines[i]))
		rows.append(line)
		line.pressed.connect(func() -> void:
			if not stays_open:
				dialog.dismiss()
			request["pick"].call(i)
			if relabel.is_valid():
				var now: Array = relabel.call()
				for j in mini(now.size(), rows.size()):
					rows[j].text = String(now[j]))
		dialog.body().add_child(line)
	if amount.is_valid():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(OriginalDialog.label("Number", 14))
		var spin := OriginalDialog.field(80.0)
		spin.min_value = 0
		spin.max_value = 20
		spin.value = amount.call()
		spin.value_changed.connect(func(value: float) -> void:
			request["set_amount"].call(int(value)))
		row.add_child(spin)
		dialog.body().add_child(row)
	if stays_open:
		# `Done`, not `Cancel` (`@DIALOGBUTTONS` has all three): the pick
		# and the number are applied as they are made — the Inventory
		# re-lists under the dialog — so a button promising to undo them
		# would be lying.
		dialog.add_button("Done").pressed.connect(dialog.dismiss)
	else:
		dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	# GROW TO WHAT IS IN IT (owner 2026-11-18). The height above counts the
	# lines only, not the `Number` row under them, so Casting Cost, Power
	# and Toughness hung their `Done` off the bottom of the stone — more so
	# under a bigger UI. The window grows to its column, never shrinks.
	dialog.fit_height()


## `[x] Elf` / `[  ] Elf` — the checked-line convention this screen's own
## mini-menu uses.
static func _check_text(on: bool, text: String) -> String:
	return ("[x] " if on else "[  ] ") + text


## THE FILTER WINDOW — the 1997 LIST WINDOW, `@LONGLIST` (Menus.txt:19-23):
## "Enable Filter" at the head, a long list of checks, "Select All" /
## "Clear All", OK and Cancel. Manalink's `dlgproc_FilterSubtype` is the
## shape: the enable box acts at once, the list is multi-select, OK keeps
## what is ticked and Cancel puts the old selection back. The original
## opened one such window per filter; ours is ONE window with the five
## lists as PAGES down its left edge, each tab wearing the medallion the
## 1997 strip gave that filter, because the strip has no room for three
## more medallions and the owner asked for *"the same button that opens
## a popup filtering window with all possible new filtering options"*.
## The pages come from [method FilterBar.window_pages]. Three things
## are ours:
##
## - [QoL] A FINDER over the long lists, like the Load dialog's: a hundred
##   and twenty-three creature types is fifteen pages of the wheel, and
##   typing "el" leaves Elf, Elemental and Elephant.
## - THE INVENTORY FOLLOWS EVERY TICK. The original re-listed on OK; here
##   the filter is edited live so the window answers "what would this
##   show?" as it is used. Cancel is still honest because it restores the
##   snapshot the window opened on — all five pages of it.
##   AND SINCE 2026-09-11 IT FOLLOWS THE FIRST TICK TOO: unticking a check
##   on a page whose list is dead without its `Enable Filter` switches that
##   filter on ([method DeckFilter.tick_ability], where the 1997 medallion
##   it replaces is written down), the head line above the list re-letters
##   to say so, and the well says it once ([constant ENABLED_HINT]).
## - The creature list narrows its two scopes live (2026-09-13 playtest).
const LIST_HINT := "Only selected creature types are shown; choose either or both creature groups"
## Said when a tick in a list switches that page's own `Enable Filter` on
## — see [method DeckFilter.tick_ability], which is where the 1997
## medallion this replaces is written down.
const ENABLED_HINT := "%s filter is on — untick Enable Filter to see the whole pool again"
const WINDOW_SIZE := Vector2(720, 560)
## The Sealed Deck window's: the card pool's grid of ticks and its line
## under the brief took the height (2026-09-25); the width is the other
## windows', so the Showcase stays uncovered at 1280×800.
const SEALED_WINDOW_SIZE := Vector2(720, 700)
const TAB_SIZE := Vector2(170, 32)
const LIST_COLUMNS := 2
const LIST_COLUMNS_FROM := 16

var _window_page := ""


func _open_filter_window(request: Dictionary) -> void:
	var pages: Array = request["pages"]
	var kept: Dictionary = request["snapshot"].call()
	var dialog := OriginalDialog.create("Filters", WINDOW_SIZE)
	dialog.set_meta("filter_window", true)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 14)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialog.body().add_child(split)
	var tabs := VBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 4)
	split.add_child(tabs)
	split.add_child(VSeparator.new())
	var sheet := VBoxContainer.new()
	sheet.name = "Page"
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_theme_constant_override("separation", 6)
	split.add_child(sheet)

	# What `Select All` / `Clear All` act on: the page in view.
	var view := {"rows": [], "page": {}}
	var wanted := String(request.get("page", ""))
	if wanted == "":
		wanted = _window_page if _window_page != "" else String(pages[0]["key"])
	var tab_buttons: Array[Button] = []
	for page in pages:
		var tab := OriginalDialog.button(String(page["title"]), TAB_SIZE)
		tab.name = String(page["key"]).capitalize() + "Tab"
		tab.toggle_mode = true
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if page["icon"] != null:
			tab.icon = page["icon"]
			tab.add_theme_constant_override("icon_max_width", 22)
			tab.add_theme_constant_override("h_separation", 8)
		tab_buttons.append(tab)
		tab.pressed.connect(func() -> void:
			for other in tab_buttons:
				other.set_pressed_no_signal(other == tab)
			_fill_filter_page(sheet, page, view))
		tabs.add_child(tab)
	for i in pages.size():
		if String(pages[i]["key"]) == wanted:
			tab_buttons[i].button_pressed = true
			_fill_filter_page(sheet, pages[i], view)

	# `Select All` / `Clear All` act on the rows in view, so a finder that
	# has narrowed the list to the Elves makes "all the Elves" one click.
	# THE WHOLE LIST IS ONE TICK (2026-09-11): `tick_many` re-lists the
	# Inventory once instead of once per row — see [method FilterBar._page].
	for pair in [["Select All", true], ["Clear All", false]]:
		dialog.add_button(String(pair[0])).pressed.connect(func() -> void:
			var page: Dictionary = view["page"]
			var on := bool(pair[1])
			var keys: Array = []
			for row in view["rows"]:
				if row["line"].visible and page["ticked"].call(row["key"]) != on:
					keys.append(row["key"])
					row["line"].text = _check_text(on, String(row["label"]))
			if keys.is_empty():
				return
			var was_on := _page_enabled(view)
			page["tick_many"].call(keys, on)
			_relabel_heads(view)
			if not was_on and _page_enabled(view):
				_say(ENABLED_HINT % String(page["title"])))
	dialog.add_button("OK").pressed.connect(dialog.dismiss)
	var cancel := func() -> void:
		request["restore"].call(kept)
		dialog.dismiss()
	dialog.add_button("Cancel").pressed.connect(cancel)
	# *"Esc is just like clicking the Cancel button"* — and this Cancel
	# puts the snapshot back. Escape only dismissed the window, keeping
	# every live edit as if OK had been pressed (2026-10-03); see
	# [method _on_escape].
	dialog.set_meta(ESCAPE_META, cancel)
	_show_dialog(dialog)


## One page of the filter window into [param sheet]: the check lines
## above the list, the finder when the list is long, then the list.
func _fill_filter_page(sheet: VBoxContainer, page: Dictionary, view: Dictionary) -> void:
	for old in sheet.get_children():
		sheet.remove_child(old)
		old.queue_free()
	_window_page = String(page["key"])
	view["page"] = page
	view["rows"] = []
	view["heads"] = []

	for head in page["heads"]:
		if head.is_empty():
			sheet.add_child(HSeparator.new())
			continue
		var line := _menu_line(_check_text(head["get"].call(), String(head["text"])))
		view["heads"].append({"line": line, "head": head})
		line.pressed.connect(func() -> void:
			var on: bool = not head["get"].call()
			head["set"].call(on)
			line.text = _check_text(on, String(head["text"]))
			if on and String(page["key"]) == "creatures" and String(head["text"]) == "Enable Filter":
				_say(LIST_HINT))
		sheet.add_child(line)
	if not page["heads"].is_empty():
		sheet.add_child(HSeparator.new())

	var entries: Array = page["entries"]
	var labels: Array = page["labels"]
	var ticked: Callable = page["ticked"]
	var finder: LineEdit = null
	if bool(page["finder"]):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		finder = OriginalDialog.text_field("find", Vector2(200, 26), true)
		finder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(finder)
		row.add_child(OriginalDialog.label("%d listed" % entries.size(), 13))
		sheet.add_child(row)

	var scroll := ScrollContainer.new()
	scroll.name = "List"
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The two long lists run in two columns — half the wheel-pages — the
	# short ones in one, as `@LONGLIST` drew them.
	var column := GridContainer.new()
	column.columns = LIST_COLUMNS if entries.size() > LIST_COLUMNS_FROM else 1
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("v_separation", 0)
	column.add_theme_constant_override("h_separation", 12)
	scroll.add_child(column)
	sheet.add_child(scroll)

	var rows: Array = []    # {line, key, label, needle}
	for i in entries.size():
		var key: Variant = entries[i]
		var label := String(labels[i])
		var line := _menu_line(_check_text(ticked.call(key), label))
		line.custom_minimum_size.x = 200
		line.pressed.connect(func() -> void:
			var was_on: bool = _page_enabled(view)
			page["tick"].call(key, not ticked.call(key))
			line.text = _check_text(ticked.call(key), label)
			# Unticking a check puts its page's filter in force
			# ([method DeckFilter.tick_ability]), so the `Enable Filter`
			# line above has to say so — and the well says it once, the
			# way [constant LIST_HINT] does for the creature list.
			_relabel_heads(view)
			if not was_on and _page_enabled(view):
				_say(ENABLED_HINT % String(page["title"])))
		column.add_child(line)
		rows.append({"line": line, "key": key, "label": label, "needle": label.to_lower()})
	if entries.is_empty():
		column.add_child(OriginalDialog.label("(nothing to list)", 14))
	view["rows"] = rows

	if finder != null:
		finder.text_changed.connect(func(typed: String) -> void:
			var needle := typed.strip_edges().to_lower()
			for row in rows:
				row["line"].visible = needle == "" or String(row["needle"]).contains(needle))
		# Deferred: the first page is filled before the window is shown.
		finder.call_deferred("grab_focus")


## Re-read every check line ABOVE a page's list. They are latched at draw
## time, and since 2026-09-11 a tick in the list can move one of them
## (`Enable Filter`), so a page whose heads were never re-read would show
## `[  ] Enable Filter` over a filter that is in force.
func _relabel_heads(view: Dictionary) -> void:
	for row in view.get("heads", []):
		var head: Dictionary = row["head"]
		row["line"].text = _check_text(head["get"].call(), String(head["text"]))


## Is the page in view narrowing the Inventory through its own `Enable
## Filter`? Read off the head lines rather than named per page, so a sixth
## page would need nothing here.
func _page_enabled(view: Dictionary) -> bool:
	for row in view.get("heads", []):
		if String(row["head"]["text"]) == "Enable Filter":
			return bool(row["head"]["get"].call())
	return false


## A clickable list line for the mini-menu and the Load Deck list. The
## explicit minimum size matters: OriginalDialog.choice_line word-wraps,
## and a wrapping Button whose width nothing constrains reports a minimum
## size of zero — which is how the Load Deck list first shipped empty.
func _menu_line(text: String) -> Button:
	var line := OriginalDialog.choice_line(text)
	line.custom_minimum_size = Vector2(280, 24)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


## The mini-menu's lines: AutoDeck at the top ([constant
## AI_COMMAND]), then `@DECKSURFACE_STANDALONE`, the two 1997 commands
## from the tags beside it ([constant MENU_COMMANDS]), then this screen's
## own additions marked `[QoL]` so the three are never confused.
func _command_labels() -> Array[String]:
	var out: Array[String] = [AI_COMMAND]
	for label in COMMANDS:
		out.append("Restore deck" if label == "Clear deck" and _cleared != null else label)
	out.append_array(MENU_COMMANDS)
	out.append_array(EXTRA_COMMANDS)
	return out


## What the mini-menu writes on a line — the extras carry their marker in
## the menu itself, never in the command name the tests and `_run_command`
## use. `Undo` and `Redo` also carry WHAT they would change ([QoL]).
func _menu_text(label: String) -> String:
	if CHECKED_COMMANDS.has(label):
		# A checked menu item, in the convention this screen already uses
		# for `Move by color out of deck`'s colour list.
		return "%s %s" % [
			"[x]" if Settings.get_value(CHECKED_COMMANDS[label], true) else "[  ]",
			label]
	var text := _undo_menu_label() if label == "Undo" \
		else _redo_menu_label() if label == "Redo" else label
	if label == "Big cards":
		text = "%s %s" % ["[x]" if _big_cards else "[  ]", label]
	elif label == DRAG_COMMAND:
		text = "%s %s" % ["[x]" if drag_moves() else "[  ]", label]
	elif label == "Sort deck":
		text = "%s (%s)" % [label, ORDER_WORDS[deck_order][1]]
	return text


## `&Music` / `Sound &Effects`. The 1997 home for these two switches, and
## the same [Settings] keys the Options screen shows — never a copy of
## them. Applying to the buses immediately is what makes turning the music
## off here silence the tune that is playing behind this menu.
func _toggle_sound_setting(label: String) -> void:
	var key: String = CHECKED_COMMANDS[label]
	Settings.set_value(key, not bool(Settings.get_value(key, true)))
	GameAudio.apply_settings()
	# ...and the GLOBAL music switch decides this screen's bed too (see
	# [DeckAudio] for the precedence), so turning it back on has to start
	# a tune that was never begun rather than only unmute the bus.
	_apply_music_switch()


## `@SAVE` — *"Do you wish to save %s?"* The manual asks it in exactly the
## place this does: *"If you've created another deck since clearing the
## one you're trying to restore, you're prompted to save the current deck
## before the cleared one is restored."* An untouched deck is thrown away
## without a word.
##
## `Yes` RUNS [param then] ONLY ONCE THE FILE IS WRITTEN, which is the
## second audit pass's correction (2026-08-31) and it was a data-loss bug.
## `Save deck` is not one step: it can stop to ask `@DECKEXISTS` — *"%s
## already exists. Do you wish to over write?"* — or to send the player to
## `Deck Info` for a name. The old code called it and then discarded the
## deck immediately, so the answer "yes, save it" meant the save never
## happened, and confirming the overwrite afterwards wrote whatever deck
## had replaced it. Now a save that does not complete leaves everything
## exactly where it was.
func _confirm_discard(then: Callable) -> void:
	# ONE AT A TIME, like every other opener. This was the one that had no
	# such guard, and the third audit pass (2026-09-01) found it stacking:
	# `Load deck`, `New deck` and `Done` all come through here, and while
	# the prompt is up the scrim under it stops the MOUSE but not the
	# KEYBOARD — a command-bar button that still holds focus answers the
	# space bar and puts a second `@SAVE` on top of the first, each one
	# holding its own continuation.
	if _dialog_busy():
		return
	# `deck.total()` was the whole test until the sideboard existed. A deck
	# that is fifteen sideboard cards and nothing else is still work, and
	# throwing it away without asking would be the same data loss this
	# method exists to prevent.
	if not _dirty or deck.total() + deck.side_total() == 0:
		then.call()
		return
	var dialog := _deck_save_question(DeckStore.SAVE_QUESTION % deck.deck_name)
	dialog.add_button("Yes").pressed.connect(func() -> void:
		dialog.dismiss()
		_save_deck(then))
	dialog.add_button("No").pressed.connect(func() -> void:
		dialog.dismiss()
		then.call())
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## Which deck SLOTS hold work that has been changed and not saved — the
## one on the surface included. [QoL], and the answer to a [QoL] hole: the
## slots let a player keep three decks in hand, and `Exit deck builder`
## then threw two of them away without a word, because every prompt on
## this screen only ever looked at the deck it could see.
func _unsaved_slots() -> Array[int]:
	var out: Array[int] = []
	for i in _slots.size():
		var model: DeckModel = deck if i == _slot else _slots[i]
		var touched: bool = _dirty if i == _slot else _slot_dirty[i]
		if touched and model.total() + model.side_total() > 0:
			out.append(i)
	return out


## Ask about EVERY slot that has unsaved work, one after another, bringing
## each one onto the surface first so the question is about a deck the
## player can see. [param then] runs when none is left; `Cancel` at any
## point abandons the whole thing and leaves the builder open.
##
## [param answered] is the slots already settled on this walk — saved or
## waved off — so none is asked about twice. It used to be done by
## clearing each slot's dirty flag as it was answered, and that outlived a
## `Cancel` further on: "No" to Deck1, then "Cancel" to Deck2, left the
## builder open with Deck1 marked SAVED, and the next exit dropped it
## without a word (2026-10-03). A waved-off slot stays unsaved work until
## the walk actually finishes and the builder goes.
func _confirm_discard_all(then: Callable, answered: Array[int] = []) -> void:
	# One walk at a time, never under another dialog — the walk switches
	# slots, and a switch under an open prompt is the bug [method
	# _switch_slot] refuses.
	if _dialog_busy():
		return
	var pending: Array[int] = []
	for index in _unsaved_slots():
		if not answered.has(index):
			pending.append(index)
	if pending.is_empty():
		then.call()
		return
	var index: int = pending[0]
	if index != _slot:
		_switch_slot(index)
	_confirm_discard(func() -> void:
		var settled: Array[int] = answered.duplicate()
		settled.append(index)
		_confirm_discard_all(then, settled))


func _new_deck() -> void:
	_confirm_discard(func() -> void:
		_set_deck(DeckModel.new())
		_remember_file(_slot, "", "")
		_dirty = false
		_undo = null
		# The cleared deck belonged to the deck that was on the surface —
		# the same reasoning `Load deck` and the slot switch already
		# applied, and the third audit pass (2026-09-01) found this one
		# missing: the mini-menu went on offering `Restore deck` after
		# `New deck`, and pressing it threw the new deck away for one
		# cleared before it existed.
		_cleared = null
		_clear_button.text = "Clear deck"
		refresh()
		_say("New Deck"))


## `C&lear deck` / `&Restore deck` (`@DECKCLEAR_RESTORE`). No save prompt:
## a cleared deck is not a lost deck — that is what Restore is for.
func _clear_deck() -> void:
	if _cleared != null:
		_restore_deck()
		return
	# BOTH PILES, because [method DeckModel.clear] wipes both. A deck that
	# is fifteen sideboard cards and nothing else is still work — the
	# same test [method _confirm_discard] and [method _open_copy_dialog]
	# already make — and refusing on the main deck alone left those cards
	# with no way back out of this command and `Restore deck` unreachable.
	if deck.total() + deck.side_total() == 0:
		_say("There is nothing to clear", true)
		return
	_cleared = deck.duplicate_model()
	deck.clear()
	# `Restore deck` IS this command's undo. The step `Undo` held was taken
	# before the clear, so pressing it jumped PAST the clear and brought
	# back the deck as it was one edit earlier — "Undo Add Giant Growth"
	# returned the deck without its Giant Growth (2026-10-03).
	_undo = null
	_clear_button.text = "Restore deck"
	refresh()
	_say("Deck cleared")


## RESTORE IS A STEP OF ITS OWN (the 0.50.65 bug campaign, k2-1). The clear
## started the history afresh, but the steps made AFTER it — "Add Giant
## Growth" onto the emptied deck — stayed on top of the deck Restore brought
## back, so Undo put back the empty deck before them and threw the restored
## one away (and Redo, likewise, a deck from before the Restore). Now Undo
## puts back the deck as it was just before Restore, and Redo starts empty.
## A fresh sealed deal clears through the same `Restore deck`, so it is
## covered here too.
func _restore_deck() -> void:
	if _cleared == null:
		return
	var before := deck.duplicate_model()
	_set_deck(_cleared)
	_cleared = null
	_remember(before, "Restore deck")
	_dirty = true
	_clear_button.text = "Clear deck"
	refresh()
	_say("Deck restored")


## `S&ort deck` — *"rearranges the cards in order by color, putting like
## cards together. Lands are always at the beginning."* That order is one of
## the five on offer since 0.80.4 (issue #32: "more sort options for our
## deck"); the deck opens by type and then cost, and the choice is kept.
func _open_deck_order() -> void:
	var lines: Array[String] = []
	for order in DeckModel.ORDERS:
		lines.append(("• " if order == deck_order else "    ") + String(ORDER_WORDS[order][0]))
	_open_filter_menu({
		"title": "Sort deck",
		"lines": lines,
		"pick": func(index: int) -> void: set_deck_order(DeckModel.ORDERS[index]),
	})


func set_deck_order(order: String) -> void:
	deck_order = order
	Settings.set_value(DECK_ORDER_SETTING, order)
	refresh()
	_say("Deck sorted %s" % ORDER_WORDS[order][1] if order != DeckModel.ORDER_ADDED \
		else "Deck shown as added")


## Is a drag what moves a card here, a click or a tap only showing it?
## What the menu's line shows: the player's word, or what a finger gets.
func drag_moves() -> bool:
	if Settings.has_value(DRAG_SETTING):
		return bool(Settings.get_value(DRAG_SETTING, false))
	return TouchControls.is_active()


func _toggle_drag_moves() -> void:
	var on := not drag_moves()
	Settings.set_value(DRAG_SETTING, on)
	_say("Drag a card to move it; a click only shows it" if on \
		else "A click moves a card")


## [member CardArea.only_looks] of every surface: whether THIS click or tap
## only shows the card. A mouse beside a touch screen still moves cards
## with a click until the player has chosen.
func _only_looks(event: InputEvent) -> bool:
	if Settings.has_value(DRAG_SETTING):
		return bool(Settings.get_value(DRAG_SETTING, false))
	return event.device == TouchControls.SYNTH_DEVICE


## A tap that only looked says how the card moves.
func _on_card_looked(card_name: String) -> void:
	_say("%s — drag it to move it" % card_name)


## The right-click, or a finger's hold, on a card of the deck: the whole
## stack out, as ever — but where a drag is what moves cards, the card's
## own menu, which says what it does ([method _open_card_menu]).
func _on_deck_card_bulk(card_name: String) -> void:
	if drag_moves():
		_open_card_menu(card_name)
	else:
		_remove_all(card_name)


## The same on the sideboard: there, the card full size.
func _on_side_card_bulk(card_name: String) -> void:
	if drag_moves():
		_view_large(card_name)
	else:
		_remove_all_side(card_name)


## `&Consolidate duplicate cards` — *"toggles whether multiple copies of
## the same card are displayed separately or grouped together."*
func _toggle_consolidate() -> void:
	_deck_area.consolidated = not _deck_area.consolidated
	# The SIDEBOARD follows it. It is one command about how duplicates are
	# DISPLAYED, and a screen that grouped one pile and split the other
	# would be answering the question twice.
	_sideboard_area.consolidated = _deck_area.consolidated
	refresh()
	_say("Duplicate cards %s" % ("grouped" if _deck_area.consolidated else "shown separately"))


## The [constant FORMAT_WARNING] heading, with its grammar: one card
## BREAKS the rules, two cards BREAK them.
func _format_warning(count: int) -> String:
	return FORMAT_WARNING % [count, "" if count == 1 else "s", "s" if count == 1 else ""]


## [QoL] The bar's `Rarity` switch: every card on all three surfaces
## wears its letter, or none does, and the choice is kept.
func _set_rarity_marks(on: bool) -> void:
	Settings.set_value(RARITY_SETTING, on)
	_apply_rarity_marks(on)
	if _rarity_button != null and _rarity_button.button_pressed != on:
		_rarity_button.set_pressed_no_signal(on)
	_say("Rarity marks %s" % ("on: C common, U uncommon, R rare, L legendary"
		if on else "off"))


func _apply_rarity_marks(on: bool) -> void:
	for area in [_deck_area, _sideboard_area, _inventory]:
		if area != null:
			(area as CardArea).show_rarity = on


## [QoL] The bar's `Cost` switch — the same three surfaces, the same memory.
func _set_cost_marks(on: bool) -> void:
	Settings.set_value(COST_SETTING, on)
	_apply_cost_marks(on)
	if _cost_button != null and _cost_button.button_pressed != on:
		_cost_button.set_pressed_no_signal(on)
	_say("Cost overlays %s" % ("on" if on else "off"))


func _apply_cost_marks(on: bool) -> void:
	for area in [_deck_area, _sideboard_area, _inventory]:
		if area != null:
			(area as CardArea).show_cost = on


## `E&xit deck builder`. Asks about EVERY slot with unsaved work, not just
## the one on the surface — see [method _unsaved_slots].
func _exit() -> void:
	_confirm_discard_all(func() -> void:
		get_tree().change_scene_to_file("res://game/main.tscn"))


# ------------------------------------------------------------- dialogs --

## A save prompt has a fixed stone frame, but player-chosen names have no
## layout limit. Wrap even unbroken filenames and scroll unusually long
## messages inside the body, leaving the action buttons visible below it.
func _deck_save_question(message: String, height := 180.0) -> OriginalDialog:
	var dialog := OriginalDialog.create("", Vector2(430, height))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	dialog.body().add_child(scroll)
	var text := OriginalDialog.label(message, 15)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(text)
	return dialog


## `@TITLEDIALOG` (`Menus.txt:47`) — "Deck Info" / "Title". The original's
## dialog also collects Description, Name, E-Mail, Date, Face, Comments
## and Version. Ours asks for the Title here and keeps `Comments` as its
## own `Deck notes` command ([QoL]), because a notes field wants a text
## box and this dialog wants to stay the size the header slab implies.
## [param then] runs only if the dialog really NAMED the deck, which is
## what makes `Save deck` on an untitled deck a command that finishes: it
## sends the player here for a name and the save waits on that name rather
## than being dropped (third audit pass, 2026-09-01 — before it, `@SAVE`'s
## "Yes" on a `New Deck` said "You must name your deck before saving", took
## the name, and then did nothing at all).
## [param reason] is a paragraph shown ABOVE the field when the dialog was
## opened by a refusal rather than by the player — the provenance guard's
## own words ([method DeckStore.shipped_reason]). [param suggested]
## pre-fills the field with a name that will actually work, so the answer
## to *"you must save your version under a new name"* is one keystroke and
## not a puzzle.
func _open_deck_info(then := Callable(), reason := "",
		suggested := "") -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Deck Info",
		Vector2(460, 190.0 if reason == "" else 330.0))
	if reason != "":
		var why := OriginalDialog.label(reason, 13)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size.x = 400
		dialog.body().add_child(why)
	dialog.body().add_child(OriginalDialog.label("Title", 14))
	# The era's sunken stone, not a bare Godot field — the same box the
	# Filter strip's type-ahead wears.
	var edit := OriginalDialog.text_field()
	edit.max_length = DeckModel.TITLE_MAX
	# A deck file is anyone's: a name crowded with emoji would stop the
	# engine's text box (TextGuard).
	edit.text = TextGuard.clean(suggested if suggested != "" else deck.deck_name)
	dialog.body().add_child(edit)
	dialog.add_button("OK").pressed.connect(func() -> void:
		var wanted := edit.text.strip_edges()
		var named := false
		if wanted == "":
			_say(DeckModel.NAME_YOUR_DECK, true)
		elif wanted != deck.deck_name:
			# A rename is an undo step too — see the notes' OK above.
			_remember(deck.duplicate_model(), "Rename")
			deck.deck_name = wanted
			_dirty = true
			named = true
		dialog.dismiss()
		refresh()
		if named and then.is_valid():
			then.call())
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	edit.grab_focus()
	edit.select_all()


## `@LOADDECKDIALOG` (`Menus.txt:35`) — "Load Deck" / "Player deck:". The
## list is every deck file the project ships plus everything the player
## has saved. Each of the player's own carries a `Delete` — ours, not
## 1997's, where deck files were managed in DOS; a deck the game ships
## refuses, because *"If you load and change one of the creature decks
## used in the full game, you must save your version of the deck under a
## new name."*
func _open_load_dialog() -> void:
	_confirm_discard(_show_load_dialog)


func _show_load_dialog() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create(_load_title(), Vector2(560, 470))
	# [QoL] A FINDER ABOVE THE LIST. Three hundred and eighteen decks and
	# eight rows in view is forty pages of the wheel; the Inventory's
	# type-ahead is the answer there and it is the answer here. Type, and
	# the list keeps only the decks whose title or file name contains
	# what you typed; Enter loads the first one left.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(OriginalDialog.label("Player deck:", 14))
	var finder := OriginalDialog.text_field("find a deck", Vector2(200, 26), true)
	finder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(finder)
	dialog.body().add_child(head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, 270)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	dialog.body().add_child(scroll)
	var paths := DeckStore.all_deck_paths()
	if paths.is_empty():
		column.add_child(OriginalDialog.label("(no deck files)", 14))
	# [QoL] Under a heading per provenance group ([DeckGroups.ORDER]), the
	# same headings the battle setup screen's picker uses — the list grew
	# from five files to nearly two hundred with the 2026-09-02 port of the
	# 1997 deck groups (`docs/decks-1997.md`), and a flat list of that
	# many was no longer a list a player could find a deck in.
	#
	# YOUR OWN DECKS FIRST. ORDER puts `User-created` last, which is right
	# for a picker that tells the game's story top to bottom and wrong for
	# this one: the deck a player comes here for is nearly always the one
	# they saved, and it was the one at the very bottom.
	var grouped := DeckGroups.grouped(paths)
	var groups: Array = grouped.keys()
	if grouped.has(DeckGroups.USER):
		groups.erase(DeckGroups.USER)
		groups.push_front(DeckGroups.USER)
	# heading Label -> its rows, each `{line, key}`; what the finder walks.
	var sections: Array = []
	for group in groups:
		var heading := OriginalDialog.label(group, 14, true)
		column.add_child(heading)
		sections.append({"heading": heading,
			"rows": _fill_load_rows(column, dialog, grouped[group])})
	finder.text_changed.connect(func(typed: String) -> void:
		_sift_load_rows(sections, typed))
	finder.text_submitted.connect(func(_typed: String) -> void:
		for section in sections:
			for row in section["rows"]:
				if row["line"].visible:
					dialog.dismiss()
					_load_deck(row["path"])
					return)
	# [QoL] THE OTHER HALF OF THE OWNER'S ASK — *"or any other from the
	# disk for that matter"* (2026-09-04). The list above is the decks this
	# game knows; this is every other file on the machine, in any of the
	# three formats [DeckList] reads. It is a button on THIS dialog rather
	# than a fourteenth entry on the mini-menu because "load a deck" is one
	# intention with two places to look, and a player who opened this list
	# and did not find their deck is exactly the player who wants it.
	dialog.add_button("From disk…").pressed.connect(func() -> void:
		dialog.dismiss()
		_open_deck_file_browser(_load_title(), _load_from_disk))
	_add_load_doors(dialog)
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	finder.grab_focus()


## The list's title, and its doors beside From disk…: none more here; the
## adventure's builder loads a template ([AdventureBuilder]).
func _load_title() -> String:
	return "Load Deck"


func _add_load_doors(_dialog: OriginalDialog) -> void:
	pass


## Keep only the Load Deck rows whose title or file name contains
## [param typed] (any case), and the headings that still have a row.
func _sift_load_rows(sections: Array, typed: String) -> void:
	var needle := typed.strip_edges().to_lower()
	for section in sections:
		var any := false
		for row in section["rows"]:
			var shown: bool = needle == "" or String(row["key"]).contains(needle)
			row["line"].visible = shown
			any = any or shown
		section["heading"].visible = any


## A DECK FILE FROM ANYWHERE ON THE MACHINE, read the lenient way — the
## same fold `Import deck` uses ([method DeckStore.import_file]), so a
## `.dck` out of a real 1997 install opens here, and a name this game does
## not implement becomes a [ProxyCard] instead of an error.
##
## IT LANDS LIKE AN IMPORT AND NOT LIKE A LOAD, and that is deliberate:
## there is no file of OURS behind it, so `@SAVE` has to ask before the
## deck can be thrown away ([method _take_import]).
func _load_from_disk(path: String) -> void:
	var report: Array = []
	var loaded := DeckStore.import_file(path, report)
	if loaded == null:
		_refuse_file(path, report)
		return
	# A FILE WITH NO CARDS IN IT IS A REFUSAL, not a load. The text parser
	# is lenient by design — a file of comments, or an empty one, is not an
	# ERROR to it — but putting that on the surface would silently replace
	# the deck the player was looking at with nothing at all, which is the
	# one outcome this door must not have. (`Import deck`'s paste box
	# already refuses empty text in the same voice.)
	if loaded.total() + loaded.sideboard.size() == 0:
		_refuse_file(path, [DeckStore.LOAD_ERROR % path.get_file(),
			"There are no cards in it."])
		return
	_take_import(loaded, report)


## SAY WHY, IN A WINDOW. *"Refuse nothing silently — a file that will not
## parse must say why."* The status line under the Showcase is four
## seconds long and three regions away from the file dialog the player was
## just looking at, so a refusal goes in a dialog and carries the parser's
## own reasons under `@DECKLOADERROR`'s sentence, not just the sentence.
func _refuse_file(path: String, report: Array) -> void:
	_say(String(report[0]) if not report.is_empty()
		else DeckStore.LOAD_ERROR % path.get_file(), true)
	if _dialog_busy():
		return
	var lines: Array = report if not report.is_empty() \
		else [DeckStore.LOAD_ERROR % path.get_file()]
	var dialog := OriginalDialog.create(_load_title(),
		Vector2(520, 130.0 + 26.0 * mini(lines.size() + 1, 8)))
	for line in lines:
		var item := OriginalDialog.label(String(line), 13)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.custom_minimum_size.x = 460
		dialog.body().add_child(item)
	var where := OriginalDialog.label(path, 11)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where.custom_minimum_size.x = 460
	dialog.body().add_child(where)
	dialog.add_button("OK").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## One clickable line per deck of one group of the Load Deck list, plus a
## `Delete` for each of the player's own. Returns the rows as
## `{line, key, path}` — the row control, the lower-cased text the finder
## matches against, and the file.
func _fill_load_rows(column: VBoxContainer, dialog: OriginalDialog,
		paths: Array) -> Array:
	var rows: Array = []
	for path in paths:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		var list := DeckList.load_file(path, false, true)
		# [QoL] COLOUR PIPS before the title — the 1997 symbols, one per
		# colour the deck plays, in WUBRG order. Titles like "Dracur" and
		# "Sultan of Sand" do not say what they cast; the pips do, and a
		# player scanning for the red-green deck reads them faster than
		# any word.
		row.add_child(_load_pips(DeckStore.colors_of(list)))
		# [QoL] The deck's OWN title and size, not just its file name. The
		# 1997 list showed eight-character DOS names because that was all a
		# `.dck` had; ours carry a title inside, and a player with a dozen
		# decks should not have to load one to find out which it is.
		var line := _menu_line(DeckStore.describe_list(list, path))
		line.pressed.connect(func() -> void:
			dialog.dismiss()
			_load_deck(path))
		row.add_child(line)
		if DeckStore.is_user_deck(path):
			# `OriginalDialog.button`, not `bar_button`: the bar button is
			# the Situation Bar's red-brown Telluser stone and it put a
			# salmon slab on a dark-stone dialog with its letters lost in it.
			var drop := OriginalDialog.button("Delete", Vector2(70, 24))
			drop.size_flags_horizontal = Control.SIZE_SHRINK_END
			var title := list.deck_name
			drop.pressed.connect(func() -> void:
				dialog.dismiss()
				_confirm_delete(path, title))
			row.add_child(drop)
		column.add_child(row)
		rows.append({"line": row,
			"key": ("%s %s" % [list.deck_name, path.get_file()]).to_lower(),
			"path": path})
	return rows


## ASK BEFORE A FILE GOES (2026-10-03). `Delete` removed the player's deck
## on one click — a slip of the pointer from the title beside it was enough
## — and there is no undo for a file. Either answer goes back to the list.
## A deck on any slot that was saved under that file is unsaved work once
## the file is gone ([method _mark_unsaved_after_delete]).
func _confirm_delete(path: String, title: String) -> void:
	var shown := title if title.strip_edges() != "" else path.get_file()
	var dialog := _deck_save_question("Delete %s? This cannot be undone." % shown)
	dialog.add_button("Delete").pressed.connect(func() -> void:
		dialog.dismiss()
		var refusal := DeckStore.delete_deck(path)
		if refusal != "":
			_say(refusal, true)
			_show_load_dialog()
			return
		_say("%s deleted" % path.get_file())
		# The list can replace the deck on the surface, so when THAT deck
		# has just lost its file the list is reached through `@SAVE`, the
		# way `Load deck` itself reaches it ([method _open_load_dialog]).
		if _mark_unsaved_after_delete(path, title):
			_open_load_dialog()
		else:
			_show_load_dialog())
	dialog.add_button("Cancel").pressed.connect(func() -> void:
		dialog.dismiss()
		_show_load_dialog())
	_show_dialog(dialog)


## The deck on the surface — or in another slot — whose file was just
## deleted is no longer saved anywhere: it was "clean" because the file
## held it, and `Exit deck builder` dropped it without asking. A slot
## counts when its deck saves to [param path] ([method DeckStore.path_for])
## or carries the deleted file's [param title]; marking one too many only
## costs a question at the exit. True when the deck ON THE SURFACE was one.
func _mark_unsaved_after_delete(path: String, title: String) -> bool:
	var surface := false
	var gone := ProjectSettings.globalize_path(path).simplify_path()
	for i in _slots.size():
		var model: DeckModel = deck if i == _slot else _slots[i]
		if model.total() + model.side_total() == 0:
			continue
		var saves_there := ProjectSettings.globalize_path(
			DeckStore.path_for(model.deck_name)).simplify_path() == gone
		# The file the slot was loaded from counts too, and is forgotten.
		var loaded := String(_slot_files.get(i, ""))
		if loaded != "" and ProjectSettings.globalize_path(loaded).simplify_path() == gone:
			saves_there = true
			_remember_file(i, "", "")
		if saves_there or (title != "" and model.deck_name == title):
			if i == _slot:
				_dirty = true
				surface = true
			_slot_dirty[i] = true
	return surface


## The pip strip for one Load Deck row: the 1997 mana symbols for every
## colour in [param mask], or their letters when the skin is absent. A
## fixed width either way, so the titles line up down the list.
const LOAD_PIP := 14
const LOAD_PIP_LETTER := {Mtg.ManaColor.W: "W", Mtg.ManaColor.U: "U",
	Mtg.ManaColor.B: "B", Mtg.ManaColor.R: "R", Mtg.ManaColor.G: "G"}


func _load_pips(mask: int) -> Control:
	var cost := ""
	var letters := ""
	for color in Mtg.WUBRG:
		if mask & color:
			cost += "{%s}" % LOAD_PIP_LETTER[color]
			letters += LOAD_PIP_LETTER[color]
	var strip: Control = ManaIcons.cost_row(cost, LOAD_PIP)
	if strip == null:
		var text := OriginalDialog.label(letters, 12)
		text.add_theme_color_override("font_color", OriginalDialog.CHOICE)
		strip = text
	strip.custom_minimum_size.x = (LOAD_PIP + 1) * 5
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return strip


func _load_deck(path: String) -> void:
	var report: Array = []
	var loaded := DeckStore.load_deck(path, report)
	if loaded == null:
		_say(String(report[0]) if not report.is_empty() else DeckStore.LOAD_ERROR, true)
		return
	var missing := CardPacks.missing_requirements(loaded.required_pack_ids())
	if not missing.is_empty():
		_offer_required_pack(path, loaded, report, missing[0])
		return
	_finish_load(loaded, report, path)


## A Pack 1 deck never silently becomes a proxy deck. The player may enable
## its declared dependency and reload, deliberately inspect it without the
## pack, or cancel without changing the current deck.
func _offer_required_pack(path: String, loaded: DeckModel, report: Array,
		pack_id: String) -> void:
	if _notice_open():
		return
	var available := CardPacks.has_pack(pack_id)
	var refusal := CardPacks.change_refusal()
	var pack_label := CardPacks.label_for(pack_id)
	var body := "%s requires %s, which is disabled." % [loaded.deck_name, pack_label]
	if not available:
		body += (" The exact %s file is not available; place a locally built " \
			+ "copy in the Card Packs folder and Rescan from Options.") % \
			CardPacks.file_name_for(pack_id)
	else:
		body += " Enable it now and reload this deck?"
	if not refusal.is_empty(): body += "\n\n" + refusal
	_pack_requirement_notice = UiChrome.action_popup(self,
		"This deck requires " + pack_label, body, [
			{"label": "Enable " + pack_label, "name": "Enable" + pack_label.replace(" ", ""),
				"disabled": not available or not refusal.is_empty(),
				"callable": _enable_pack_and_reload.bind(pack_id, path)},
			{"label": "Load as proxies", "name": "LoadAsProxies",
				"callable": _finish_load.bind(loaded, report, path)},
			{"label": "Cancel", "name": "Cancel"},
		], 600.0)
	var notice := _pack_requirement_notice
	# Identity-checked: a notice that has already handed the slot on must
	# not clear the reference to the one that replaced it.
	notice.tree_exited.connect(func() -> void:
		if _pack_requirement_notice == notice:
			_pack_requirement_notice = null)


## A drafted deck routinely names two packs. The popup that called this is
## freed only after this returns, so the slot is handed over HERE — without
## it the second requirement's question was suppressed and the deck was
## never loaded, with nothing on screen to say why.
func _enable_pack_and_reload(pack_id: String, path: String) -> void:
	if CardPacks.set_enabled(pack_id, true):
		var stale := _pack_requirement_notice
		_pack_requirement_notice = null
		if is_instance_valid(stale) and not stale.is_queued_for_deletion():
			stale.queue_free()
		_load_deck(path)
	elif not CardPacks.change_refusal().is_empty():
		_say(CardPacks.change_refusal(), true)


func _finish_load(loaded: DeckModel, report: Array, path := "") -> void:
	_set_deck(loaded)
	# The file it came from is where `Save deck` writes it back.
	_remember_file(_slot, path, loaded.deck_name)
	_cleared = null
	_undo = null
	_dirty = false
	_clear_button.text = "Clear deck"
	refresh()
	if report.is_empty():
		_say("%s loaded (%d cards)" % [deck.deck_name, deck.total()])
	else:
		_say("%s loaded (%d cards) — %s" % [
			deck.deck_name, deck.total(), String(report[0])], true)


## `&Save deck`, with the original's own three messages: `@NAMEYOURDECK`,
## `@DECKEXISTS` and `@SAVED`.
##
## [param then] runs ONLY IF THE FILE IS ACTUALLY WRITTEN. A save can stop
## twice on the way — for a name and for `@DECKEXISTS` — and every caller
## that goes on to throw the deck away has to wait for both. See
## [method _confirm_discard], where not waiting was a data-loss bug.
func _save_deck(then := Callable()) -> void:
	if deck.deck_name.strip_edges() == "" or deck.deck_name == DeckModel.DEFAULT_NAME:
		_say(DeckModel.NAME_YOUR_DECK, true)
		# ...and go on with the save once it HAS a name. Cancel, or an OK
		# that renamed nothing, leaves everything exactly where it was.
		_open_deck_info(func() -> void: _save_deck(then))
		return
	# PROVENANCE, BEFORE ANYTHING IS WRITTEN. *"Default decks of the game
	# should not be overwritable by the deck builder!"* (owner,
	# 2026-09-04), which is the 1997 manual's own rule at p.148. A save
	# under a shipped deck's name becomes a SAVE-AS rather than a refusal
	# — see [method _save_under_a_new_name] and the provenance block in
	# [DeckStore].
	if DeckStore.is_shipped_name(deck.deck_name):
		_save_under_a_new_name(then)
		return
	if FileAccess.file_exists(_save_path()):
		var file := _save_path().get_file()
		var dialog := _deck_save_question(DeckStore.DECK_EXISTS % file, 170.0)
		dialog.add_button("OK").pressed.connect(func() -> void:
			dialog.dismiss()
			_write_deck(then))
		dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
		_show_dialog(dialog)
		return
	_write_deck(then)


# --- campaign 2026-10-12 f-deck: Save writes the file that was loaded ---

## Slot -> the player's own deck file its deck was loaded from or last
## saved to ("" for none), and the title the deck had at that moment.
var _slot_files: Dictionary = {}
var _slot_file_titles: Dictionary = {}


## Remember (or, with "", forget) the file slot [param slot]'s deck lives
## in. Only one of the player's own files is remembered: a shipped deck is
## never written ([method DeckStore.is_user_deck]).
func _remember_file(slot: int, path: String, title: String) -> void:
	if path == "" or not DeckStore.is_user_deck(path):
		_slot_files.erase(slot)
		_slot_file_titles.erase(slot)
		return
	_slot_files[slot] = path
	_slot_file_titles[slot] = title


## WHERE `Save deck` WRITES THE DECK ON THE SURFACE (campaign 2026-10-12):
## back into the file it was loaded from, while it still has the title it
## was loaded under. Save wrote [method DeckStore.path_for] of the title
## and nothing else, so any deck whose file is not named after its title —
## every Booster Draft deck (`draft-<stamp>-<hex>.deck`), a hand-copied
## file, an older stem — got a second file of the same title on its first
## save, and the file the player opened never changed. A NEW title is a
## save-as, as before: the file that title names.
func _save_path() -> String:
	var path := String(_slot_files.get(_slot, ""))
	if path != "" and String(_slot_file_titles.get(_slot, "")) == deck.deck_name \
			and DeckStore.is_user_deck(path):
		return path
	return DeckStore.path_for(deck.deck_name)


## A SAVE THAT WOULD TAKE A SHIPPED DECK'S NAME, TURNED INTO A SAVE-AS.
##
## *"Saving one has to become a save-as under a new name, with the
## manual's own reason said plainly — not a silent failure and not a
## cryptic refusal."* So all three happen: the status line carries the
## one-line refusal, `Deck Info` opens carrying the manual's sentence and
## the page it is on, and the field is already holding a name that works
## ([method DeckStore.suggest_name]).
##
## It then runs the SAME [method _save_deck] again rather than writing
## directly, which is what keeps `@DECKEXISTS` in front of the new name
## too — *"My Cleric"* may already be one of the player's own decks, and
## that is a different question with a different 1997 answer.
##
## An OK that changes nothing does not save ([method _open_deck_info] only
## calls [param then] when the deck was really renamed), so the one thing
## this cannot do is write the shipped name anyway.
func _save_under_a_new_name(then := Callable()) -> void:
	var name_now := deck.deck_name
	_say(DeckStore.shipped_name_refusal(name_now), true)
	_open_deck_info(func() -> void: _save_deck(then),
		DeckStore.shipped_reason(name_now),
		DeckStore.suggest_name(name_now))


func _write_deck(then := Callable()) -> void:
	var path := _save_path()
	var refusal := DeckStore.save(deck, path)
	if refusal != "":
		_say(refusal, true)
		return
	_dirty = false
	_slot_dirty[_slot] = false
	_remember_file(_slot, path, deck.deck_name)
	SetupScreen.remember_built_deck(path, deck.is_legal())
	_say(DeckStore.saved_message(deck, path))
	if then.is_valid():
		then.call()
	_warn_about_legality()


## [QoL] `@SAVED`, AND THEN WHAT IS WRONG WITH WHAT WAS JUST SAVED — every
## card over the four-of limit, every restricted card past its one copy,
## every banned card, each named ([method DeckModel.format_offences]).
##
## **IT WARNS, IT NEVER REFUSES**, and the ORDER is what guarantees that:
## the file is already on disk before this dialog exists. There is no
## branch here that can stop a save, no `Cancel` to press by accident, and
## no way for a future edit to turn one into a gate. A deck under
## construction is illegal most of the time and a builder that would not
## save half-built work would be broken — the same reasoning
## [method DeckModel.sideboard_advice] is written under, and Shandalar's
## own duplicate allowance before it.
##
## WHY AT SAVE. The legality line has said this in passing for a while, but
## the line is three clipped lines beside a 900-card Inventory and a player
## deep in building does not read it. Save is the moment of consequence —
## the deck has just become a file that the battle-setup screen will offer
## and that the `--format` flag will judge — so it is the one moment worth
## interrupting for. It is also the moment the 1997 program interrupts:
## `@SAVE`, `@DECKEXISTS` and `@DECKSAVEERROR` are all save-time dialogs.
##
## Nothing is shown for a clean deck, which is the common case, so an
## ordinary save is silent apart from `@SAVED` on the status line.
func _warn_about_legality() -> void:
	var offences := deck.format_offences()
	if offences.is_empty() or _dialog_busy():
		return
	# 26 a line (a wrapped one costs its second line out of the slack),
	# plus 150 for the title bar, the two-line footer, the button and the
	# margins — measured off a screenshot rather than guessed, the way the
	# mini-menu's height was. Capped so a deck with thirty offences gets a
	# dialog that still fits the screen; the Stats window lists them all.
	var dialog := OriginalDialog.create("Deck legality",
		Vector2(560, 150.0 + 26.0 * mini(offences.size() + 2, 10)))
	var head := OriginalDialog.label(_format_warning(offences.size()), 14)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size.x = 500
	dialog.body().add_child(head)
	for line in offences:
		var item := OriginalDialog.label(line, 13)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.custom_minimum_size.x = 500
		dialog.body().add_child(item)
	var tail := OriginalDialog.label(_legality_tail(), 12)
	tail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tail.custom_minimum_size.x = 500
	dialog.body().add_child(tail)
	# ONE button, and it says OK rather than asking anything: there is no
	# question here to answer. `@EXTRACARDSDIALOG` is the 1997 dialog of
	# this shape and it offers `Remove Extra Cards` — deliberately not
	# copied, because cutting a fifth Lightning Bolt is a choice about
	# which card to keep and the dialog cannot make it.
	dialog.add_button("OK").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


# --- campaign 2026-10-12 f-deck: the legality window names the formats ---

## The legality window's last line: WHICH formats the battle-setup screen
## will refuse this deck under, asked of [method DeckFormat.legal] itself.
## It used to say "Unrestricted ... any of the other four formats" for
## every deck, and Highlander — which ignores the banned list — accepts a
## singleton deck whose one offence is a banned card.
func _legality_tail() -> String:
	var cards := deck.to_card_list()
	var side := deck.to_side_list()
	var fits := PackedStringArray()
	var refuses := PackedStringArray()
	for format in DeckFormat.ORDER:
		if DeckFormat.legal(cards, format, side) == "":
			fits.append(format)
		else:
			refuses.append(format)
	var text := "The deck is saved either way — this is the deck builder, not a tournament. "
	if fits.size() == 1 and fits[0] == DeckFormat.UNRESTRICTED:
		return text + "It is Unrestricted, and the battle-setup screen will refuse it" \
			+ " under any of the other %s formats." % _count_word(refuses.size())
	return text + "It is legal under %s; the battle-setup screen will refuse it under %s." \
		% [_and_list(fits), _and_list(refuses)]


static func _and_list(items: PackedStringArray) -> String:
	if items.size() <= 1:
		return "".join(items)
	return ", ".join(items.slice(0, items.size() - 1)) + " and " + items[items.size() - 1]


static func _count_word(n: int) -> String:
	return ["no", "one", "two", "three", "four"][n] if n >= 0 and n <= 4 else str(n)


## `Stats (%d cards)` (`@STATS`) — the original's own statistics window.
## `@STATSSCREEN` gives its rows and columns: a Card Type x colour matrix
## with a Total column, a Mana Sources row and a Non-Creature row, plus
## the mana curve s30 draws (`drawDeckStats`).
func _open_stats() -> void:
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create("Stats (%d cards)" % deck.total(),
		Vector2(620, 660))
	# [QoL] PAGES. The 1997 window is one screen of numbers and it answers
	# "what is in here". The owner asked for the other questions —
	# *"chance predictions on one/two/three/four/five/six lands in hand,
	# any specific anti-colour cards, speed"* (2026-09-05) — and they do
	# not fit on that screen, nor should they crowd it: a player opening
	# Stats to check a card count should not have to scroll past a
	# probability table to find it. So the era's page stays FIRST and
	# unchanged, and the new ones sit behind named buttons beside it.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	dialog.body().add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 490)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	dialog.body().add_child(scroll)
	_stats_pages = page
	# A fresh deal each time the window opens: the deck may have changed
	# since the last one, and a sample from the old deck would lie.
	_sample = null
	_trials = {}
	for i in STATS_PAGES.size():
		# 88 wide: six of them and five gaps fill the 560 the scroller has,
		# and `Matchups` still sits inside its bevel at that width.
		var tab := OriginalDialog.button(String(STATS_PAGES[i]), Vector2(88, 24))
		tab.toggle_mode = true
		tab.button_pressed = i == 0
		tab.pressed.connect(_show_stats_page.bind(i, tabs))
		tabs.add_child(tab)
	_stats_page_deck(page)
	dialog.add_button("OK").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)



## [QoL] PAGE ONE: the era's own window, unchanged. Extracted from
## [method _open_stats] when the pages went in (2026-09-05) and not
## otherwise touched — this is the screen a 1997 player would recognise
## and it stays first and complete.
func _stats_page_deck(page: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = DeckModel.STAT_COLUMNS.size() + 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_child(OriginalDialog.label("Card Type", 13, true))
	for column in DeckModel.STAT_COLUMNS:
		grid.add_child(_stat_head(String(column[0])))
	grid.add_child(_stat_head("Total"))
	# ONE walk of the deck for all thirty-six cells, not thirty-six walks
	# ([method DeckModel.type_color_matrix] — third audit pass).
	var matrix := deck.type_color_matrix()
	for r in DeckModel.STAT_ROWS.size():
		grid.add_child(OriginalDialog.label(String(DeckModel.STAT_ROWS[r][0]), 13))
		var total := 0
		var line: Array = matrix[r]
		for c in DeckModel.STAT_COLUMNS.size():
			total += int(line[c])
			grid.add_child(_stat_cell(int(line[c])))
		grid.add_child(_stat_cell(total))
	# `Mana Sources` and `Non-Creature`, the two rows that are not types.
	grid.add_child(OriginalDialog.label("Mana Sources", 13))
	var sources := deck.mana_sources()
	var source_total := 0
	for column in DeckModel.STAT_COLUMNS:
		var count := int(sources.get(int(column[1]), 0))
		source_total += count
		grid.add_child(_stat_cell(count))
	grid.add_child(_stat_cell(source_total))
	page.add_child(grid)

	page.add_child(OriginalDialog.label(
		"Non-Creature: %d       Total: %d" % [deck.non_creature_count(), deck.total()], 13))

	# THE DECK TYPE — the one thing the 1997 Stats window showed that this
	# one did not. MicroProse's own ManaLink 1.3 readme (Readme13.txt:
	# 142-144): *"The Deck Builder displays your deck name and deck type
	# (Unrestricted, Wild, Restricted, Tournament or Highlander) in the
	# title bar when you click the Stats button."* Our title bar already
	# carries `Stats (%d cards)`, which is `@STATSDIALOG`'s own wording and
	# is what the owner's screenshot letters on the command-bar button, so
	# the answer goes in the window instead of displacing it. It counts the
	# SIDEBOARD with the deck, because [method DeckFormat.legal] does and a
	# type the setup screen then refuses would be worse than no type.
	page.add_child(OriginalDialog.label("Deck type: %s"
		% deck.deck_type(), 13, true))
	# [QoL] ...AND WHAT KEEPS IT OUT OF THE STRICTER FOUR: every card over
	# the four-of limit, every restricted card past its one copy, every
	# banned card ([method DeckModel.format_offences]). The `Deck type:`
	# line above has said which format a deck IS since the second pass; it
	# has never said WHY, and "Unrestricted" is the catch-all a deck lands
	# in when it has broken something, so the one word most in need of an
	# explanation was the one with none.
	var offences := _format_offences()
	if not offences.is_empty():
		var head := OriginalDialog.label(_format_warning(offences.size()), 13)
		head.add_theme_color_override("font_color", Color8(232, 176, 96))
		page.add_child(head)
		for line in offences:
			var item := OriginalDialog.label("   " + line, 12)
			item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			item.custom_minimum_size.x = 500
			item.add_theme_color_override("font_color", Color8(232, 176, 96))
			page.add_child(item)

	# [QoL] THE SIDEBOARD, listed. The strip shows it as cards; this is the
	# written list, beside the numbers it belongs with.
	if deck.side_total() > 0:
		page.add_child(OriginalDialog.label(
			"Sideboard (%d)" % deck.side_total(), 13, true))
		var side_lines := PackedStringArray()
		for card_name in deck.side_names():
			side_lines.append("%d %s" % [deck.side_count_of(card_name), card_name])
		var listed := OriginalDialog.label("   ".join(side_lines), 12)
		listed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		listed.custom_minimum_size.x = 500
		page.add_child(listed)

	# [QoL] THE GRAPHS. The 1997 window is a matrix of numbers, and a
	# matrix says what is in the deck without saying whether the deck will
	# work. These four are the questions a builder actually asks of a
	# finished list, in the order they ask them: can I cast it (the curve
	# and the average), is the mana right (colours against mana sources),
	# what is it made of (types), and is there enough land.
	page.add_child(OriginalDialog.label("Casting costs", 13, true))
	page.add_child(_curve_row())
	page.add_child(OriginalDialog.label(
		"Average casting cost %.2f  (spells only — a land has no cost)"
		% deck.average_cost(), 12))

	page.add_child(OriginalDialog.label("Colors", 13, true))
	var colors := deck.color_counts()
	var sources_by_color := deck.mana_sources()
	var colours_drawn := 0
	for column in DeckModel.STAT_COLUMNS:
		var color := int(column[1])
		if color == 0:
			continue
		var cards := int(colors.get(color, 0))
		var sources_of := int(sources_by_color.get(color, 0))
		# Only the colours the deck touches. A mono-white deck used to
		# show four empty tracks reading `0  0 mana sources` above the
		# one bar that mattered (checked by looking, 2026-09-06); the
		# matrix above already says which colours are absent.
		if cards == 0 and sources_of == 0:
			continue
		colours_drawn += 1
		page.add_child(_bar_row(String(column[0]), cards, deck.total(),
			MANA_BAR.get(color, Color.GRAY),
			"%d mana source%s" % [sources_of, "" if sources_of == 1 else "s"]))
	if colours_drawn == 0:
		page.add_child(OriginalDialog.label(
			"   None — every card here is colourless.", 12))

	page.add_child(OriginalDialog.label("Card types", 13, true))
	var types := deck.type_counts()
	for row in DeckModel.STAT_ROWS:
		page.add_child(_bar_row(String(row[0]), int(types.get(int(row[1]), 0)),
			deck.total(), Color8(150, 158, 186)))

	page.add_child(OriginalDialog.label("Land", 13, true))
	page.add_child(_bar_row("Land", deck.land_count(), deck.total(),
		Color8(146, 171, 176),
		"%.0f%% of the deck" % (deck.land_ratio() * 100.0)))
	page.add_child(_bar_row("Spells", deck.total() - deck.land_count(),
		deck.total(), Color8(180, 180, 220)))

	# [QoL] RARITY, because in Shandalar a rare is something you have to go
	# and win rather than something you buy. A deck leaning on four of them
	# is a deck you may not be able to build yet, and that is a fact about
	# the deck worth knowing beside what it is made of. The same four tiers
	# the bar's `Rarity` switch letters the cards with, in the same
	# colours, counted the same way ([method DeckStats.rarity_tiers]). It
	# lived on the Speed page from 2026-09-05 to 2026-09-06, where it was
	# the one thing that had nothing to do with speed.
	var tiers := DeckStats.rarity_tiers(deck)
	if not tiers.is_empty():
		page.add_child(OriginalDialog.label("Rarity", 13, true))
		for tier in DeckStats.RARITY_TIERS:
			var n := int(tiers.get(tier, 0))
			if n > 0:
				page.add_child(_bar_row(tier.capitalize(), n, deck.total(),
					_rarity_bar_color(tier)))
		var unplaced := int(tiers.get("unknown", 0))
		if unplaced > 0:
			page.add_child(_bar_row("Unplaced", unplaced, deck.total(),
				Color8(150, 158, 186), "proxies, or printed outside the 1997 sets"))

	# The complaints, in the order the legality line states them — the
	# proxies first, because the strip clips its own text to three lines
	# and this window is where the whole list is meant to be readable.
	var complaints: Array[String] = []
	if deck.proxy_problem() != "":
		complaints.append(deck.proxy_problem())
	complaints.append_array(deck.problems())
	if not _size_advice(deck.total()).is_empty():
		complaints.append(_size_advice(deck.total()))
	complaints.append_array(deck.sideboard_advice())
	for problem in complaints:
		var warn := OriginalDialog.label(problem, 13)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size.x = 500
		warn.add_theme_color_override("font_color", Color8(232, 176, 96))
		page.add_child(warn)

## [QoL] The pages the Stats window carries. The first is the era's own
## and is built by [method _open_stats] itself; the rest are this
## project's, and every number on them comes from [DeckStats], which is
## pure and tested so the window stays a view.
const STATS_PAGES: Array[String] = ["Deck", "Draws", "Mana", "Speed", "Matchups", "Hand"]

## The Stats window's page holder, while it is open.
var _stats_pages: VBoxContainer = null

## The Hand page's deal, kept across page swaps so a player can look at
## the Mana page and come back to the same seven. Dealt on the page's
## first showing; dropped when the window opens again.
var _sample: SampleHand = null

## What a thousand opening hands held ([method SampleHand.trials]), while
## the Hand page shows it in place of the cards; {} for the hand itself.
var _trials: Dictionary = {}


## Swap to page [param index], and let the tab row show which one it is.
func _show_stats_page(index: int, tabs: HBoxContainer) -> void:
	if _stats_pages == null or not is_instance_valid(_stats_pages):
		return
	for i in tabs.get_child_count():
		var tab := tabs.get_child(i) as Button
		if tab != null:
			tab.set_pressed_no_signal(i == index)
	# remove_child BEFORE queue_free: a queued node is still a child until
	# the end of the frame, so freeing without detaching left the holder
	# carrying the OLD page above the new one — the scroller then opened on
	# the page the player had just left. Same idiom as
	# [method HelpScreen._rebuild] and [method _fill_filter_page].
	for child in _stats_pages.get_children():
		_stats_pages.remove_child(child)
		child.queue_free()
	match index:
		0: _stats_page_deck(_stats_pages)
		1: _stats_page_draws(_stats_pages)
		2: _stats_page_mana(_stats_pages)
		3: _stats_page_speed(_stats_pages)
		4: _stats_page_matchups(_stats_pages)
		5: _stats_page_hand(_stats_pages)


## A heading inside a page.
func _stats_head(text: String) -> Label:
	var head := OriginalDialog.label(text, 14, true)
	head.add_theme_color_override("font_color", OriginalDialog.HIGHLIGHT)
	return head


## One `label   value` line, which is most of what these pages are. TWO
## COLUMNS, not a label pushed to the far edge: the first cut let the
## label expand and the value landed 500 px away, flush right against
## the window, and a reader had to trace a line across blank stone to
## pair "by turn 3" with its 97.5% (checked by looking, 2026-09-06). Now
## the label owns a fixed column and the value sits beside it, digits
## right-aligned in their own narrow column so a stack of numbers lines
## up; a longer value (`71.1% on the play,  73.2% on the draw`) simply
## runs on from the same left edge.
const STATS_LABEL_W := 250
const STATS_VALUE_W := 64

func _stats_line(text: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var left := OriginalDialog.label(text, 13)
	left.custom_minimum_size.x = STATS_LABEL_W
	row.add_child(left)
	var right := OriginalDialog.label(value, 13, true)
	right.custom_minimum_size.x = STATS_VALUE_W
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(right)
	return row


## A percentage, written the way a player reads one.
static func _pct(p: float) -> String:
	return "%.1f%%" % (p * 100.0)



## [QoL] PAGE TWO: the opening hand, exactly.
##
## *"Chance predictions on the one/two/three/four/five/six lands in
## hand"* — the owner's own list, and the reason this page leads with the
## whole row rather than a summary. Every figure is a hypergeometric
## computed in [DeckStats], not a simulation: two builds differing by one
## Forest must differ in the second decimal because the DECK differs, not
## because the dice did.
func _stats_page_draws(page: VBoxContainer) -> void:
	if deck.total() == 0:
		page.add_child(OriginalDialog.label("Add some cards first.", 13))
		return
	page.add_child(_stats_head("Lands in your opening seven"))
	var odds := DeckStats.land_odds(deck)
	for k in odds.size():
		var row := _bar_row("%d land%s" % [k, "" if k == 1 else "s"],
			int(round(odds[k] * 1000.0)), 1000,
			Color8(196, 176, 120) if k >= 2 and k <= 5 else Color8(150, 120, 110),
			_pct(odds[k]), false)
		page.add_child(row)
	page.add_child(_stats_line("Keepable (2-5 lands)",
		_pct(DeckStats.keepable(deck))))
	# The two ways a hand fails, named rather than left as arithmetic.
	page.add_child(_stats_line("   too few (0-1)",
		_pct(odds[0] + odds[1])))
	var flooded := 0.0
	for k in range(6, odds.size()):
		flooded += odds[k]
	page.add_child(_stats_line("   too many (6-7)", _pct(flooded)))

	page.add_child(_stats_head("Making every land drop"))
	page.add_child(OriginalDialog.label(
		"The chance you have seen enough land by that turn.", 12))
	for turn in range(1, DeckStats.HORIZON + 1):
		page.add_child(_stats_line("   by turn %d" % turn,
			"%s on the play,  %s on the draw" % [
				_pct(DeckStats.land_drop_odds(deck, turn, true)),
				_pct(DeckStats.land_drop_odds(deck, turn, false))]))


## [QoL] PAGE THREE: whether the mana can actually cast the deck.
##
## Colour counts say what is in the deck; PIPS say what it asks for, and
## the two come apart badly in a deck whose splash is double-costed. The
## page is the four questions a mana base exists to answer, in the order a
## builder asks them — what does it want, is each colour covered, is there
## enough land at all, and what is still stuck — and every figure on it
## comes out of [ManaAnalysis], which states its model rather than leaving
## the reader to guess at it.
func _stats_page_mana(page: VBoxContainer) -> void:
	if deck.total() == 0:
		page.add_child(OriginalDialog.label("Add some cards first.", 13))
		return
	var rows := ManaAnalysis.color_requirements(deck)
	var by_color := {}
	for row in rows:
		by_color[int(row["color"])] = row

	page.add_child(_stats_head("What the deck asks for, and what it has"))
	page.add_child(OriginalDialog.label(
		"Pips are mana SYMBOLS in costs: {B}{B} asks twice.", 12))
	for column in DeckModel.STAT_COLUMNS:
		var row: Dictionary = by_color.get(int(column[1]), {})
		if row.is_empty():
			continue
		var pip := int(row["pips"])
		var src := int(row["sources"])
		page.add_child(_stats_line("   %s" % String(column[0]),
			"%d pip%s from %d source%s" % [pip, "" if pip == 1 else "s",
				src, "" if src == 1 else "s"]))
	var demand := ManaAnalysis.mana_demand(deck)
	page.add_child(_stats_line("   generic and colourless",
		"%d of %d symbols — %s" % [int(demand["generic"]),
			int(demand["total"]), _pct(float(demand["share"]))]))

	page.add_child(_stats_head("Sources needed to cast on curve"))
	page.add_child(OriginalDialog.label(
		"The hardest ask each colour makes, at 90%, on the play.", 12))
	var asked := false
	for column in DeckModel.STAT_COLUMNS:
		var row: Dictionary = by_color.get(int(column[1]), {})
		if row.is_empty() or int(row["need_pips"]) == 0:
			continue
		asked = true
		page.add_child(_stats_line("   %s  %s by turn %d" % [
			String(column[0]), _pip_text(int(column[1]), int(row["need_pips"])),
			int(row["need_turn"])], _source_verdict(row)))
	if not asked:
		page.add_child(OriginalDialog.label(
			"   Nothing coloured — any land in the deck casts it.", 12))

	var advice := ManaAnalysis.land_advice(deck)
	var accelerants := int(advice["accelerants"])
	page.add_child(_stats_head("Land count"))
	page.add_child(_stats_line("   in the deck", "%d" % int(advice["lands"])))
	page.add_child(_stats_line("   the curve wants",
		"%.1f" % float(advice["want"])))
	page.add_child(OriginalDialog.label(
		"   From %.2f average cost and %d cheap accelerant%s." % [
			float(advice["average_cost"]), accelerants,
			"" if accelerants == 1 else "s"], 12))

	var casts := ManaAnalysis.castability(deck)
	page.add_child(_stats_head("Casting on curve"))
	page.add_child(OriginalDialog.label(
		"The chance a card's colours are in hand on its own turn.", 12))
	page.add_child(_stats_line("   the whole deck",
		_pct(ManaAnalysis.average_castability(casts))))
	var stuck := ManaAnalysis.worst_casts(casts)
	if stuck.is_empty():
		page.add_child(OriginalDialog.label(
			"   Nothing under 95% — the colours are there.", 12))
	for row in stuck:
		page.add_child(_stats_line("      %s" % String(row["card"]),
			"%s by turn %d" % [_pct(float(row["odds"])), int(row["turn"])]))


## `{B}{B}` — one colour's ask written the way a card writes it.
func _pip_text(color: int, pips: int) -> String:
	var letter := "C"
	match color:
		Mtg.ManaColor.W: letter = "W"
		Mtg.ManaColor.U: letter = "U"
		Mtg.ManaColor.B: letter = "B"
		Mtg.ManaColor.R: letter = "R"
		Mtg.ManaColor.G: letter = "G"
	return ("{%s}" % letter).repeat(maxi(pips, 1))


## `13 of 18 — short 5`: what the deck has against what that ask wants.
## The shortfall is spelled out rather than left as a subtraction, because
## it is the number the builder is about to act on.
func _source_verdict(row: Dictionary) -> String:
	var missing := int(row["short"])
	if missing <= 0:
		return "%d of %d — enough" % [int(row["sources"]), int(row["need"])]
	return "%d of %d — short %d" % [int(row["sources"]), int(row["need"]),
		missing]


## [QoL] PAGE FOUR: how fast the deck actually does something.
##
## Creature cost and spell cost are reported APART — they answer "when
## does the board start" and "when can I answer something", and an
## average over both hides both.
func _stats_page_speed(page: VBoxContainer) -> void:
	if deck.total() == 0:
		page.add_child(OriginalDialog.label("Add some cards first.", 13))
		return
	var s := DeckStats.speed(deck)
	page.add_child(_stats_head("Cost"))
	page.add_child(_stats_line("   average creature", "%.2f" % float(s["creature_cost"])))
	page.add_child(_stats_line("   average other spell", "%.2f" % float(s["spell_cost"])))
	page.add_child(_stats_line("   cheapest creature", "%d" % int(s["cheapest_creature"])))
	page.add_child(_stats_line("   average power", "%.2f" % float(s["average_power"])))

	page.add_child(_stats_head("A creature in hand you can cast"))
	for turn in range(1, DeckStats.HORIZON + 1):
		page.add_child(_stats_line("   by turn %d" % turn,
			_pct(DeckStats.creature_by_turn(deck, turn))))

	var evasive := DeckStats.evasion(deck)
	page.add_child(_stats_head("Creatures a blocker struggles with"))
	if evasive.is_empty():
		page.add_child(OriginalDialog.label(
			"   None — this deck attacks into whatever is there.", 12))
	else:
		for key in evasive:
			page.add_child(_stats_line("   %s" % _evasion_name(key),
				"%d" % int(evasive[key])))


## The player's word for each way past a blocker.
func _evasion_name(key: Variant) -> String:
	if key is String:
		return "landwalk" if key == "landwalk" else "cannot be blocked"
	match int(key):
		Mtg.Keyword.FLYING: return "flying"
		Mtg.Keyword.TRAMPLE: return "trample"
		Mtg.Keyword.FEAR: return "fear"
		Mtg.Keyword.SHADOW: return "shadow"
	return "evasion"


## [QoL] PAGE FIVE: which colours this deck is built to punish.
##
## THE 1997 POOL IS FULL OF COLOUR HATE and the opponents in this game
## have known colours, so "what does this beat" is a real build question
## rather than a curiosity. Read off the oracle text — including the
## cards that name a BASIC LAND rather than a colour, which is how the
## era usually wrote it (Karma says Swamps, not black).
func _stats_page_matchups(page: VBoxContainer) -> void:
	if deck.total() == 0:
		page.add_child(OriginalDialog.label("Add some cards first.", 13))
		return
	var hate := DeckStats.color_hate(deck)
	page.add_child(_stats_head("Cards that name a colour"))
	if hate.is_empty():
		page.add_child(OriginalDialog.label(
			"   None. This deck plays the same against every colour.", 12))
	else:
		# Which colours the deck cares about at all, first — that is the
		# one-line answer, and the list underneath is the evidence.
		var by_color := {}
		for row in hate:
			for color in (row["colors"] as Array):
				by_color[int(color)] = int(by_color.get(int(color), 0)) + int(row["count"])
		var summary := PackedStringArray()
		for column in DeckModel.STAT_COLUMNS:
			var n := int(by_color.get(int(column[1]), 0))
			if n > 0:
				summary.append("%s %d" % [String(column[0]), n])
		page.add_child(_stats_line("   colours named", "   ".join(summary)))
		for row in hate:
			page.add_child(_stats_line("      %d %s" % [int(row["count"]),
				String(row["card"])], _colour_names(row["colors"] as Array)))

	# [QoL] THE OTHER EDGE OF THE SAME BLADE: the cards that name a colour
	# as the one they CANNOT touch. Terror and Paralyze read "nonblack";
	# against the black opponent the setup screen just showed you, they
	# are dead draws, and that is the matchup fact a builder most wants
	# before the duel rather than during it.
	var blunted := DeckStats.color_blind_spots(deck)
	if not blunted.is_empty():
		page.add_child(_stats_head("Blunted against"))
		page.add_child(OriginalDialog.label(
			"   These cannot touch a card of the colour they name.", 12))
		for row in blunted:
			page.add_child(_stats_line("      %d %s" % [int(row["count"]),
				String(row["card"])], _colour_names(row["colors"] as Array)))

	var ante := DeckStats.ante_cards(deck)
	if not ante.is_empty():
		page.add_child(_stats_head("Played for the ante"))
		page.add_child(OriginalDialog.label(
			"   Duels here are played for a card; these change what a loss costs.", 12))
		for row in ante:
			page.add_child(_stats_line("      %d %s" % [int(row["count"]),
				String(row["card"])], ""))


## The column headings' words for a list of `Mtg.ManaColor`s —
## `[B, R]` → `Black   Red`.
func _colour_names(colors: Array) -> String:
	var names := PackedStringArray()
	for column in DeckModel.STAT_COLUMNS:
		if colors.has(int(column[1])):
			names.append(String(column[0]))
	return "   ".join(names)


## The bar colour for a rarity tier: the BRIGHT half of the mark's pair
## in [constant CardArea.RARITY_MARKS], because the track is dark stone
## and the common mark's plate is darker still.
static func _rarity_bar_color(tier: String) -> Color:
	var mark: Array = CardArea.RARITY_MARKS.get(tier, [])
	if mark.size() < 3:
		return Color8(150, 158, 186)
	var plate: Color = mark[1]
	var ink: Color = mark[2]
	return plate if plate.get_luminance() >= ink.get_luminance() else ink


## [QoL] The mana palette the bars are drawn in — the duel's own colours
## (game/duel/mana_icons.gd draws the same five), so a graph on this screen
## and a symbol on a card agree about what blue looks like.
const MANA_BAR := {
	Mtg.ManaColor.W: Color8(232, 226, 196),
	Mtg.ManaColor.U: Color8(110, 158, 214),
	Mtg.ManaColor.B: Color8(126, 118, 128),
	Mtg.ManaColor.R: Color8(206, 102, 80),
	Mtg.ManaColor.G: Color8(120, 168, 116),
}


## [QoL] PAGE SIX: a sample hand — the goldfish.
##
## The five pages before this one are arithmetic; this one is a DEAL.
## Seven off the top of a shuffled copy of the deck, drawn as the small
## cards the deck surface uses, with the duel's own mulligan (one card
## fewer each time, the owner's rule of 2026-09-08) and a card a turn
## after that. The rules and the dice are [SampleHand]'s, which is pure
## and tested; this is the picture. Hover a card and the Showcase shows
## it large, as everywhere else in the builder.
##
## THREE BUTTONS AND A LINE. `New hand` deals again from turn one;
## `Mulligan to N` says on its face what it costs, and goes grey when
## there is nothing left to throw back; `Next turn` draws one. The line
## above the cards is what the opening window would announce — the
## turn, the count, the lands — and it names a no-land or all-land hand
## the way the 1997 rule did, as advice: the button is never forced.
func _stats_page_hand(page: VBoxContainer) -> void:
	if deck.total() == 0:
		page.add_child(OriginalDialog.label("Add some cards first.", 13))
		return
	if _sample == null:
		_sample = SampleHand.new(deck)
		_sample.new_hand()
	var sample := _sample
	var lands := sample.lands_in_hand()
	# The one hand's lines belong to the one hand: while the thousand are
	# on the page its cards are not, and neither is what is said of them.
	var counted := not _trials.is_empty()
	if not counted:
		page.add_child(_stats_head("Turn %d%s" % [sample.turn,
			"" if sample.mulligans == 0 else "  —  after %d mulligan%s" % [
				sample.mulligans, "" if sample.mulligans == 1 else "s"]]))
		page.add_child(OriginalDialog.label(
			"%d card%s in hand, %d land%s;  %d in the library." % [
				sample.hand.size(), "" if sample.hand.size() == 1 else "s",
				lands, "" if lands == 1 else "s", sample.library_size()], 12))
	if not counted and sample.is_mulligan_hand():
		var advice := OriginalDialog.label(
			("No land in hand" if lands == 0 else "Nothing but land in hand")
			+ " — the hand the 1997 rule offered a mulligan for.", 12)
		advice.add_theme_color_override("font_color", Color8(232, 176, 96))
		page.add_child(advice)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	var fresh := OriginalDialog.button("New hand", Vector2(96, 24))
	fresh.pressed.connect(func() -> void:
		_trials = {}
		sample.new_hand()
		_refill_hand_page())
	buttons.add_child(fresh)
	var again := OriginalDialog.button("Mulligan to %d" % sample.next_hand_size(),
		Vector2(112, 24))
	again.disabled = not sample.may_mulligan()
	again.pressed.connect(func() -> void:
		_trials = {}
		sample.mulligan()
		_refill_hand_page())
	buttons.add_child(again)
	var draw := OriginalDialog.button("Next turn", Vector2(96, 24))
	draw.disabled = sample.library_size() == 0
	draw.pressed.connect(func() -> void:
		_trials = {}
		sample.next_turn()
		_refill_hand_page())
	buttons.add_child(draw)
	# A THOUSAND OPENING HANDS, dealt and counted: what one hand cannot say.
	var many := OriginalDialog.button("%d hands" % TRIAL_RUNS, Vector2(104, 24))
	many.name = "StatsThousandHands"
	many.tooltip_text = "Deal %d opening hands of seven and count what they held." % TRIAL_RUNS
	many.pressed.connect(func() -> void:
		_trials = SampleHand.trials(deck, TRIAL_RUNS)
		_refill_hand_page())
	buttons.add_child(many)
	page.add_child(buttons)
	if not _trials.is_empty():
		_stats_trials(page, _trials)
		return
	# The cards, four to a row: 4 x 132 and three 8 px gaps is 552 of the
	# scroller's 560. A CardArea would bring paging, badges and a drag
	# payload the page has no use for; the faces are dressed the way its
	# `_dress_face` dresses them, so a proxy is the same plain paper here.
	var fan := HFlowContainer.new()
	fan.add_theme_constant_override("h_separation", 8)
	fan.add_theme_constant_override("v_separation", 8)
	for card_name in sample.hand:
		fan.add_child(_hand_card(String(card_name)))
	page.add_child(fan)
	if sample.hand.is_empty():
		page.add_child(OriginalDialog.label(
			"An empty hand — the seventh mulligan draws nothing.", 12))


## How many opening hands the Hand page's count deals.
const TRIAL_RUNS := 1000
const TRIAL_COLOR_WORDS := {Mtg.ManaColor.W: "white", Mtg.ManaColor.U: "blue", Mtg.ManaColor.B: "black",
	Mtg.ManaColor.R: "red", Mtg.ManaColor.G: "green"}


## WHAT A THOUSAND OPENING HANDS HELD ([param t], [method
## SampleHand.trials]), under the Hand page's buttons in place of the
## cards: the lands as bars, the hands that fail, which lands came, the
## colors the hand's mana made, what there was to play, the spells seen
## most. Dealt, not computed: press again and the last digit moves.
func _stats_trials(page: VBoxContainer, t: Dictionary) -> void:
	var runs := int(t["runs"])
	var share := func(n: int) -> String: return "%d  (%s)" % [n, _pct(float(n) / runs)]
	page.add_child(_stats_head("%d opening hands of %d, dealt and counted" % [runs, int(t["hand"])]))
	var lands: Array = t["lands"]
	for k in lands.size():
		page.add_child(_bar_row("%d land%s" % [k, "" if k == 1 else "s"], int(lands[k]), runs,
			Color8(196, 176, 120) if k >= 2 and k <= 5 else Color8(150, 120, 110),
			"%d  (%s)" % [int(lands[k]), _pct(float(lands[k]) / runs)], false))
	page.add_child(_stats_line("Lands in a hand, on average", "%.2f" % float(t["average_lands"])))
	page.add_child(_stats_line("Keepable (2-5 lands)", share.call(int(t["keepable"]))))
	page.add_child(_stats_line("   no land at all", share.call(int(t["no_land"]))))
	page.add_child(_stats_line("   nothing but land", share.call(int(t["all_land"]))))
	var names: Array = t["land_names"]
	if not names.is_empty():
		page.add_child(_stats_head("Which lands came"))
		page.add_child(OriginalDialog.label("Hands that held at least one, and how many a hand that had it held.", 12))
		for row: Dictionary in names.slice(0, 10):
			page.add_child(_stats_line("   " + String(row["name"]), "%s,  %.2f each" % [share.call(int(row["hands"])),
				float(row["copies"]) / maxi(int(row["hands"]), 1)]))
		if names.size() > 10:
			page.add_child(OriginalDialog.label("   and %d more." % (names.size() - 10), 12))
	var colors: Array = t["colors"]
	if not colors.is_empty():
		page.add_child(_stats_head("The mana the hand could make"))
		for row: Dictionary in colors:
			page.add_child(_stats_line("   a source of %s" % String(TRIAL_COLOR_WORDS.get(int(row["color"]), "?")),
				share.call(int(row["hands"]))))
		if colors.size() > 1:
			page.add_child(_stats_line("   every color your spells ask for", share.call(int(t["every_color"]))))
	page.add_child(_stats_head("Something to play"))
	page.add_child(OriginalDialog.label("By the number of lands in the hand; colors are counted above.", 12))
	page.add_child(_stats_line("   a play on turn one", share.call(int(t["turn_one"]))))
	page.add_child(_stats_line("   a play by turn two", share.call(int(t["turn_two"]))))
	page.add_child(_stats_line("   a spell its own lands pay for", share.call(int(t["castable"]))))
	page.add_child(_stats_line("   a creature in hand", share.call(int(t["creature"]))))
	page.add_child(_stats_line("Mana value of a spell held, on average", "%.2f" % float(t["average_cost"])))
	var seen: Array = t["seen"]
	if not seen.is_empty():
		page.add_child(_stats_head("The spells seen most"))
		for row: Dictionary in seen.slice(0, 6):
			page.add_child(_stats_line("   " + String(row["name"]), share.call(int(row["hands"]))))


## The Hand page again, after a button: the page holder is emptied and
## rebuilt from [member _sample], which the button already moved.
func _refill_hand_page() -> void:
	if _stats_pages == null or not is_instance_valid(_stats_pages):
		return
	for child in _stats_pages.get_children():
		_stats_pages.remove_child(child)
		child.queue_free()
	_stats_page_hand(_stats_pages)


## One card of the sample hand: a holder of [constant MiniCard.SIZE]
## carrying a [MiniCard] — or a [ProxyFace] for a name the registry does
## not have — dressed as [method CardArea._dress_face] dresses a cell.
## The holder takes the pointer, so hovering shows the card in the
## Showcase and the tooltip carries its text.
func _hand_card(card_name: String) -> Control:
	var data: CardData = CardRegistry.get_card(card_name) \
		if CardRegistry.has_card(card_name) else ProxyCard.data_for(card_name)
	var holder := Control.new()
	holder.custom_minimum_size = MiniCard.SIZE
	holder.size = MiniCard.SIZE
	var face: Control
	if ProxyCard.is_proxy_data(data):
		face = ProxyFace.new(data.card_name)
		holder.tooltip_text = (face as ProxyFace).tooltip_text
	else:
		var card := MiniCard.new(CardInstance.new(data, -1, 0))
		card.art_override = CardPacks.art_texture(data.card_name,
			filter.preferred_printing(data))
		card.refresh()
		face = card
		holder.tooltip_text = "%s\n%s%s" % [data.card_name, data.oracle_text, CommunityCards.tooltip_extra(data)]
	face.size = MiniCard.SIZE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.focus_mode = Control.FOCUS_NONE
	(face as Button).disabled = true
	holder.add_child(face)
	holder.mouse_entered.connect(_show_in_showcase.bind(data))
	return holder


## [QoL] ONE HORIZONTAL BAR: a name, a sunken 1997 track, the bar itself,
## and the number. The track is `OriginalDialog.ruled_style` INVERTED —
## the era's own sunken rule, the same one the search box wears — so a
## graph on this screen is built out of the same furniture as everything
## else and not out of a charting widget.
## [param show_value] draws the raw count beside the bar. The counting
## graphs want it; the PROBABILITY graphs do not, because their "value" is
## a per-mille integer that exists only to size the bar and printing it
## next to the percentage gives the reader two numbers for one fact
## (13 and 1.3%, which invites the question of what 13 counts).
func _bar_row(name: String, value: int, total: int, color: Color,
		note := "", show_value := true) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var caption := OriginalDialog.label(name, 12)
	caption.custom_minimum_size.x = 96
	row.add_child(caption)
	var track := PanelContainer.new()
	track.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 2.0))
	track.custom_minimum_size = Vector2(240, 16)
	var fill := ColorRect.new()
	fill.color = color
	fill.custom_minimum_size = Vector2(
		maxf(0.0, 232.0 * value / maxi(total, 1)), 10)
	fill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	track.add_child(fill)
	row.add_child(track)
	if show_value:
		var number := OriginalDialog.label(str(value), 12)
		number.custom_minimum_size.x = 34
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(number)
	if note != "":
		row.add_child(OriginalDialog.label(note, 11))
	return row


func _stat_head(text: String) -> Label:
	var label := OriginalDialog.label(text, 13, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = 58
	return label


func _stat_cell(count: int) -> Label:
	var label := OriginalDialog.label(str(count) if count > 0 else "·", 13)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = 58
	return label


## s30's mana-curve histogram, eight buckets, 0 through 7+.
func _curve_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var curve := deck.mana_curve()
	var peak := 1
	for count in curve:
		peak = maxi(peak, count)
	for i in curve.size():
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_END
		var number := OriginalDialog.label(str(curve[i]), 11)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(number)
		var bar := ColorRect.new()
		bar.color = Color8(180, 180, 220)
		bar.custom_minimum_size = Vector2(22, maxf(2.0, 46.0 * curve[i] / peak))
		column.add_child(bar)
		var tick := OriginalDialog.label("7+" if i == 7 else str(i), 11)
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(tick)
		row.add_child(column)
	return row


# ------------------------------------------- [QoL] the Q/Esc menu --
#
# The owner's playtest, 2026-09-04: *"Upon press of Q or Esc you should be
# presented with a blue slab styled menu with: return to main menu, save
# current deck, open existing deck, exit game"*, and then *"Deck builder
# menu on Q or Esc should turn off if you press Q or Esc again. The menu
# should contain also deck builder SFX and music checkboxes, as a user may
# be annoyed by SFX or music while deck building."*
#
# `[QoL]`, and squarely so: the 1997 Deck Builder has no such window on
# any key. What it has is the deck surface's own right-click mini-menu
# (`@DECKSURFACE_STANDALONE`), which this screen still offers and which
# still holds every 1997 command — this window is a SHORT LIST of the four
# ways out plus the two switches, on a key, for a player whose hands are
# on the keyboard.
#
# IT IS THE DUEL'S PAUSE WINDOW'S SHAPE, deliberately ([DuelPause] on
# [VersusPanel]): a modal slab, the harmless entry first and focused, the
# two keys toggling it, and Esc keeping its 1997 cancel duty ahead of it.
# The GROUND it wears is [constant MENU_PANEL] — see there for the day the
# knot went.
#
# THE KEY CONTRACT, and Esc keeps its own job first. *"Esc is just like
# Cancel"* (manual p.116):
#
#   1. the menu is OPEN               -> Esc (or Q) closes it;
#   2. a dialog or the type-ahead is  -> Esc cancels that ([method
#      pending                           _on_escape]);
#   3. nothing pending                -> Esc opens the menu.
#
# `Q` carries no duty on this screen at all, so it toggles unconditionally
# — including over an open dialog, which is why the window and its blocker
# are given a layer of their own ([method _show_dialog]'s `blocker_z`) and
# why closing it puts the player back where they were.

## The title on the slab. The screen's own name, because this window is
## the screen's menu and the player may have arrived on it by accident.
const MENU_TITLE := "Deck Builder"
## The harmless entry, first and focused — a reflex Return goes back to
## the cards rather than out of the builder ([DuelPause]'s own rule).
const MENU_BACK := "Return to deck builder"
## The owner's four, with [constant MENU_BACK] in front of them.
const MENU_ENTRIES: Array[String] = [
	MENU_BACK,
	"Save current deck",
	"Open existing deck",
	"Return to main menu",
	"Exit game",
]
## The two checkboxes, and the [Settings] key each one writes. NAMED FOR
## THIS SCREEN — they are not the mini-menu's `Music` / `Sound Effects`,
## which are the game-wide 1997 switches ([constant CHECKED_COMMANDS]);
## these silence the Deck Builder and nothing else. See [DeckAudio] for
## which of the two wins when they disagree.
const MENU_SWITCHES := {
	"Deck builder music": DeckAudio.MUSIC_SETTING,
	"Deck builder sound effects": DeckAudio.SFX_SETTING,
}
## Measured off the screenshot, not guessed, the way the mini-menu's height
## is: the heading and the seven lines occupy 240px between the top of the
## title and the bottom of the last box (measured at 1280x800 with the
## original font), plus 10 for the column's separation above the (empty)
## button row and 32 for the margins — 282, in 300. A literal rather than
## arithmetic over the two lists above, because a GDScript `const` may not
## call `size()`; the test that counts the lines against the panel is what
## keeps it honest.
const MENU_SIZE := Vector2(420, 340)

## One entry's box, and one switch's. Both are SHRINK_CENTER inside the
## body, which is what "centered in the GUI window" means for a column
## whose entries are no longer full-width text.
const SLAB_ENTRY := Vector2(268, 30)
## A switch is sized by its CONTENTS, not by the entry width: a tick box
## pinned to the left of a 268-wide control with its label centred reads
## as two unrelated things. Only the height is fixed.
const SLAB_SWITCH := Vector2(0, 26)

## THE GROUND, AND THE DAY THE KNOT WENT.
##
## This window shipped on `panel_knot` — *"a blue slab styled menu"*,
## `Winbk_Changetext.pic`, which the owner named. The agent that built it
## had already found the era's tan list colour illegible on that ground
## and answered by changing the INK: pale letters under a hard dark
## outline. The owner drove it the next day and still could not read it:
## *"Deck builder — window upon Q or Esc key-press: texture makes the text
## unreadable. Change to sand from the main menu!"* (2026-09-04).
##
## SO THE GROUND WAS WRONG, NOT THE INK, and no lettering was going to
## rescue it. A knot is a PATTERN — light and dark inside a single glyph —
## which is the same finding that kept the mini-menu off this ground
## ([method _open_mini_menu]) and which the outline was papering over.
##
## `panel_stone` is the original's `Winbk_Options` sandstone: the face the
## main menu, the Options screen, the Help screen and [method
## UiChrome.explain_popup] all wear, 183/255 mean luminance (PIL,
## 2026-09-03). Its lettering rule is the one this project settled the day
## before this window was built — [constant UiChrome.INK] on the light
## face, [constant UiChrome.ACCENT] for emphasis — and the PALE voice went
## with the pattern, because a pale letter on sandstone is the exact bug
## the first exported build was playtested for (*"all white text is
## unreadable on sand-colored menu boxes"*, `UiChrome`'s class doc).
const MENU_PANEL := "panel_stone"


## A MENU LINE ON SANDSTONE: [constant UiChrome.INK] on its pale seat,
## which is what every other line of text on this ground in the game
## wears, turning [constant UiChrome.ACCENT] under the pointer and under
## the keyboard.
##
## The dark-purple hover is the era's own gesture in this project's
## sandstone voice: the 1997 list lightens its tan line under the pointer
## ([constant OriginalDialog.CHOICE_LIT]), which is a move you can only
## make on a DARK ground. On a light one the line has to go the other way,
## and ACCENT is the colour this project already reserves for "the word a
## sentence turns on".
## THE INK RULE, applied to whatever widget the line is. Split out of
## `_slab_line` when the entries stopped being text (2026-09-04): the
## colours are the panel's, so an entry, a switch and the heading cannot
## drift apart no matter which Control draws them.
func _dress_slab(line: Button) -> Button:
	UiChrome.shadowed_button(line)
	line.add_theme_color_override("font_color", UiChrome.INK)
	for state in ["font_hover_color", "font_focus_color",
			"font_pressed_color", "font_hover_pressed_color"]:
		line.add_theme_color_override(state, UiChrome.ACCENT)
	line.add_theme_font_size_override("font_size", 15)
	line.add_theme_stylebox_override("focus", OriginalDialog.focus_ring())
	line.custom_minimum_size = SLAB_ENTRY
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return line


## AN ENTRY IS A BUTTON NOW, in the era's own dialog button art
## (`button_normal/pressed/disabled`, the face every 1997 dialog wears —
## [method OriginalDialog.button]) rather than a line of text that
## happened to be clickable. The owner drove the text version and said
## so: *"only clickable text — make that GUI composed of buttons and of
## switches, more beautiful and centered in the GUI window"* (2026-09-04).
##
## The art is a COOL GREY (mean 166,172,176, measured) on a WARM sandstone
## panel (183), which is why a button reads as a button here without a
## border being invented for it: the two grounds differ in hue, not just
## in value, so the shape survives a player who cannot tell them apart by
## brightness.
func _slab_button(text: String) -> Button:
	return _dress_slab(OriginalDialog.button(text, SLAB_ENTRY))


## A SWITCH IS A TICK BOX, drawn by [method UiChrome.check_icon] because
## the era shipped no checkbox sprite. It is a real [CheckBox], so its
## state lives in `button_pressed` where a screen reader, a test and the
## eye all find the same answer — the `[x]`/`[  ]` text prefix it wore
## until today was a state that only the string knew.
func _slab_switch(label: String) -> CheckBox:
	var box := CheckBox.new()
	box.text = label
	box.button_pressed = bool(Settings.get_value(
		String(MENU_SWITCHES[label]), true))
	box.add_theme_icon_override("checked", UiChrome.check_icon(true))
	box.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	# The engine theme paints its own hover/pressed plate behind a
	# CheckBox; on sandstone that is a grey smear, and the tick box is
	# the only thing that should be saying "state".
	for state in ["normal", "hover", "pressed", "focus"]:
		box.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_dress_slab(box)
	box.custom_minimum_size = SLAB_SWITCH
	box.add_theme_constant_override("h_separation", 10)
	box.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# PRESSED IS NOT EMPHASIS ON A TOGGLE. `_dress_slab` gives every slab
	# line [constant UiChrome.ACCENT] while it is held, which is right for
	# a button that springs back — but a CheckBox is "pressed" for as long
	# as it is TICKED, so the accent became the resting colour of both
	# labels and only the tick was left saying anything.
	box.add_theme_color_override("font_pressed_color", UiChrome.INK)
	box.add_theme_color_override("font_hover_pressed_color", UiChrome.ACCENT)
	return box


## THE SKINLESS GROUND HAS TO BE SANDSTONE TOO. [method
## OriginalDialog.create] falls back to its OWN flat box when the art is
## absent, and that box is near-black (`panel_style`) — right for the dark
## grounds it was written for, and it would put this window's dark ink on
## a dark face for every player who has imported no original art.
##
## [UiChrome] settled that on 2026-09-03 by making its own skinless panel
## sandstone as well, so ONE ink colour serves both grounds and neither
## can drift ([method UiChrome.flat_panel], pinned by
## `tests/ui/test_ui_chrome_contrast.gd`). This borrows that box for the
## one window on this screen that is lettered in ink.
func _seat_on_sandstone(dialog: OriginalDialog) -> void:
	if GameSkin.texture(MENU_PANEL) != null:
		return
	for child in dialog.get_children():
		if child is Panel:
			(child as Panel).add_theme_stylebox_override("panel",
				UiChrome.flat_panel(0.0))


## The window's own name, in the sandstone voice.
##
## It goes in the BODY rather than through [method OriginalDialog.create]'s
## title, because that one letters itself in the pale-on-dark voice
## ([method OriginalDialog.label]) that this window has just stopped
## wearing. [constant UiChrome.ACCENT] rather than [constant UiChrome.INK]
## for the same reason [method UiChrome.explain_popup] gives its heading
## the title font: it is the one emphasised line on the panel.
func _menu_heading() -> Label:
	var heading := UiChrome.body_label(MENU_TITLE, 18)
	var title_font := GameSkin.font("font_title")
	if title_font != null:
		heading.add_theme_font_override("font", title_font)
	heading.add_theme_color_override("font_color", UiChrome.ACCENT)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return heading


## The hairline between the commands and the switches, in the panel's own
## ink at a quarter strength — a rule, not a border.
func _slab_rule() -> Control:
	var rule := Panel.new()
	rule.custom_minimum_size = Vector2(SLAB_ENTRY.x, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiChrome.INK, 0.28)
	rule.add_theme_stylebox_override("panel", box)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


## Is the Q/Esc menu up? Public — it is what "this screen is standing
## still" means, and the tests read it.
func is_menu_open() -> bool:
	return _menu != null and is_instance_valid(_menu) \
		and not _menu.is_queued_for_deletion()


## Q, and Esc with nothing to cancel.
func _toggle_deck_menu() -> void:
	if is_menu_open():
		_close_deck_menu()
	else:
		_open_deck_menu()


func _open_deck_menu() -> void:
	if is_menu_open():
		return
	var dialog := OriginalDialog.create("", MENU_SIZE, MENU_PANEL)
	_seat_on_sandstone(dialog)
	# OVER WHATEVER WAS ALREADY THERE. `Q` is unconditional, so this window
	# can open on top of a dialog; 210/209 puts both it and its blocker
	# above [method _show_dialog]'s usual 200/199, and closing it hands the
	# dialog underneath back intact.
	dialog.z_index = 210
	dialog.body().add_child(_menu_heading())
	var first: Button = null
	for label in _menu_entries():
		var line := _slab_button(label)
		line.pressed.connect(_run_menu_entry.bind(label))
		dialog.body().add_child(line)
		if first == null:
			first = line
	# A rule between the commands and the settings: the five DO something
	# and close the window, the two only remember a preference.
	dialog.body().add_child(_slab_rule())
	# THE TWO SWITCHES ARE ONE BLOCK, centred together rather than each on
	# its own. Centred separately they shrink to their own labels, so the
	# shorter one's tick box sits 30px right of the longer one's and the
	# pair reads as two accidents instead of a column.
	var switches := VBoxContainer.new()
	switches.add_theme_constant_override("separation", 8)
	switches.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dialog.body().add_child(switches)
	for label in MENU_SWITCHES:
		var box := _slab_switch(String(label))
		box.size_flags_horizontal = Control.SIZE_FILL
		box.pressed.connect(func() -> void:
			_toggle_deck_switch(String(label), box))
		switches.add_child(box)
	_menu = dialog
	_show_dialog(dialog, 209)
	# Focus is tree-wide, so it can only be taken once the window is in —
	# the same order [DuelPause] needs for its own `Return to game`.
	if first != null:
		first.grab_focus()


## The menu's entries ([constant MENU_ENTRIES]); the adventure's builder
## words its own ([AdventureBuilder]).
func _menu_entries() -> Array[String]:
	return MENU_ENTRIES


## Whether Tome of Enlightenment eases the duplicate limit: never here, the
## adventure's builder when the hero owns it ([AdventureBuilder]).
func _with_tome() -> bool:
	return false


## The copy rule this screen judges by ([constant DeckModel.MANUAL] here;
## the 1997 adventure deck builder's own in [AdventureBuilder]).
func _copy_rule() -> String:
	return DeckModel.MANUAL


## The tournament rules' complaints for the legality line, and its word on
## a small deck — neither of which the adventure's decks answer to
## ([AdventureBuilder]).
func _format_offences() -> Array[String]:
	return deck.format_offences()


func _size_advice(count: int) -> String:
	return DeckModel.size_advice(count)


## What the Inventory's copies are called under a pool: the dealt pool's
## here, the hero's own cards in the adventure ([AdventureBuilder]).
func _pool_caption() -> String:
	return "pool cards"


func _close_deck_menu() -> void:
	if is_menu_open():
		_menu.dismiss()
	_menu = null


## One entry. The window comes down FIRST in every case — the commands
## behind these labels open dialogs of their own, and [method
## _dialog_busy] would refuse them under an open menu.
func _run_menu_entry(label: String) -> void:
	_close_deck_menu()
	match label:
		MENU_BACK:
			pass
		"Save current deck":
			_run_command("Save deck")
		"Open existing deck":
			_run_command("Load deck")
		"Return to main menu":
			# `Exit deck builder` — which asks about EVERY slot that holds
			# unsaved work before it changes scene ([method
			# _confirm_discard_all]). The way out must not be the one way
			# out that loses a deck.
			_run_command("Exit deck builder")
		"Exit game":
			_quit_game()


## `Exit game`, and it asks first. The same walk `Return to main menu`
## takes: every slot with unsaved work is brought onto the surface and
## offered `@SAVE` before the process ends. Quitting is the one action
## with no undo at all, so it is the last one that should be allowed to
## drop work silently.
func _quit_game() -> void:
	_audio.play(DeckAudio.CUE_BUTTON)
	_confirm_discard_all(_end_process)




## Flip one of the two switches, and MAKE IT TRUE AT ONCE: the bed stops
## on the line the box is unticked, and the next filter press is silent.
## A setting that took effect at the next screen would be no answer at all
## to *"a user may be annoyed by SFX or music while deck building"*.
func _toggle_deck_switch(label: String, line: Button) -> void:
	var key := String(MENU_SWITCHES[label])
	var on := not bool(Settings.get_value(key, true))
	if key == DeckAudio.MUSIC_SETTING:
		DeckAudio.set_music(on)
		_apply_music_switch()
	else:
		DeckAudio.set_sfx(on)
	line.button_pressed = on
	# The tick is audible when it turns sound ON and silent when it turns
	# it off, which is the cue the box is asking for.
	_audio.play(DeckAudio.CUE_BUTTON)


# ------------------------------------------------------------ keyboard --

## *"Esc is just like clicking the Cancel button"* (manual p.116). With a
## dialog on screen the Cancel button is the DIALOG's, so Escape dismisses
## it; with nothing to cancel it opens the Q/Esc menu (see that section
## above for the whole ladder). It used to leave the screen out from under
## an open dialog.
## [QoL] THE SHORTCUTS. Nothing here is 1997 — the original was a mouse
## program — but every one of them is a command a builder runs dozens of
## times a session, and none of them takes a key the screen already uses.
## They stand down while a dialog is open, because a dialog owns the
## keyboard.
## Redo answers Ctrl+Y and, as most programs also take it, Ctrl+Shift+Z
## ([method _unhandled_key_input] reads the Shift before this table).
const SHORTCUTS := {
	KEY_S: "Save deck", KEY_O: "Load deck", KEY_N: "New deck",
	KEY_Z: "Undo", KEY_Y: "Redo", KEY_L: "Add basic land", KEY_E: "Export deck",
}


## The meta a dialog carries when its Cancel does more than close it
## (the Filters window's restore): the Callable Escape runs instead of a
## bare dismiss ([method _on_escape]).
const ESCAPE_META := "escape_runs"


func _unhandled_key_input(event: InputEvent) -> void:
	if _fullscreen_card != null and _fullscreen_card.is_open():
		_fullscreen_card._input(event)
		return
	# NOT AN AUTO-REPEAT. A held Q would otherwise toggle the menu sixty
	# times a second, and a held Ctrl+S would save that often.
	if not (event is InputEventKey and event.pressed) or event.is_echo():
		return
	if event.keycode == KEY_ESCAPE:
		_on_escape()
		accept_event()
		return
	# --- campaign 2026-10-12 f-shell: the handheld's menu key (b1-8) ---
	# ArkOS's Select types F10 ([constant Controls.MENU_KEY]), a key no
	# text field types: it opens this menu the way Q does, and reaches
	# here even with the search box still holding the keyboard.
	if Controls.is_menu_key(event):
		_toggle_deck_menu()
		accept_event()
		return
	# --- end campaign 2026-10-12 f-shell ---
	if event.keycode == KEY_Q and not event.ctrl_pressed \
			and not event.alt_pressed and not event.meta_pressed:
		# Q CARRIES NO OTHER DUTY ON THIS SCREEN, so unlike Esc it toggles
		# whatever else is going on. It never reaches here while a text
		# field has the keyboard — a focused [LineEdit] eats the key — so
		# typing `q` into the type-ahead cannot open a menu.
		_toggle_deck_menu()
		accept_event()
		return
	if _dialog_busy():
		return
	if _read_card(event):
		return
	if event.ctrl_pressed and event.shift_pressed and event.keycode == KEY_Z:
		_run_command("Redo")
		accept_event()
	elif event.ctrl_pressed and SHORTCUTS.has(event.keycode):
		_run_command(String(SHORTCUTS[event.keycode]))
		accept_event()
	elif event.ctrl_pressed and event.keycode == KEY_F:
		# The type-ahead is the fastest way through 800 cards; this is the
		# key every program in the world puts it on.
		_filter_bar.search_field.grab_focus()
		_filter_bar.search_field.select_all()
		accept_event()


## The `duel_read` keystroke (R / R3; 2026-10-02, the R36 Ultra tester:
## *"an easy way to bring a card up full-size when you need to read
## it"*) opens the reader on the showcase, behind the reader's own gate
## (no dialog, no menu); the reader closes on the same key. Pad buttons
## reach this screen only here — the pad pointer autoload clicks for A.
func _read_card(event: InputEvent) -> bool:
	if not Controls.pressed(event, "duel_read") or _fullscreen_card == null \
			or not _fullscreen_card.open_card(true):
		return false
	accept_event()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton and event.pressed):
		return
	if _fullscreen_card != null and _fullscreen_card.is_open():
		_fullscreen_card._input(event)
	elif event.is_action_pressed("ui_cancel"):
		# A CONTROLLER'S B IS ESCAPE HERE TOO (campaign 2026-11-26): the menu,
		# a dialog, the search box, then the menu itself ([method _on_escape]).
		_on_escape()
		accept_event()
	elif Controls.pressed(event, "duel_pause"):
		# Start opens and closes the menu, as Q does.
		_toggle_deck_menu()
		accept_event()
	elif not _dialog_busy():
		_read_card(event)


## [QoL] THE CARDS OWN THE ARROWS AND ENTER. The owner, 2026-09-08: *"In
## the deck builder, left and right arrow should select cards in the
## below strip and scroll to new cards left and right. Enter button should
## add a card to the deck. (We had this enter to add but it is not working
## now?)"* — and it was not: Enter added a card only while the type-ahead
## box held the keyboard ([method _add_first_match]), and the first click
## on a card, a stone or the sort button took the keyboard away from the
## box. From a stone, Godot then spent the arrows on hopping the focus
## from button to button and Enter on pressing the stone again — nothing
## a builder ever asked of either key.
##
## Owner's playtest #7, 2026-09-13: Left/Right should ALWAYS select the
## bottom strip, even after adding without clicking back into it. Repro:
## search "lightning", Enter, Right left the strip cursor at -1; with
## the Deck focused, Right moved the Deck cursor instead of the strip.
## Left/Right now take the Inventory's keyboard from any builder control.
## Follow-up, 2026-09-13: Enter ADDS the selected Inventory card, Backspace
## REMOVES one copy from the main deck if present. Repro before this change:
## Enter, Enter, Backspace left two Abu Ja'far in the deck; Enter with the
## Deck focused removed its card. Plain Enter/keypad Enter now also return
## to the Inventory. Backspace needs a visible selection and never chooses
## an implicit first card; auto-repeat and an absent copy are quiet no-ops.
## Text fields keep text deletion and Enter-to-submit (search adds its first
## match), while Up/Down and Shift+Enter retain their surface-specific roles.
## Dialogs, the Q/Esc menu and Ctrl/Alt/Meta chords keep ALL their keys.
## With a button or nothing focused, all card keys go to the Inventory.
## `_input` rather than [method _unhandled_key_input] because the focus
## hop happens between the two and would eat the arrow first.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	var backspace := key.keycode == KEY_BACKSPACE and not key.ctrl_pressed \
		and not key.alt_pressed and not key.meta_pressed
	if not CardArea.owns_key(key) and not backspace:
		return
	if _dialog_busy() or is_menu_open():
		return
	var owner := get_viewport().gui_get_focus_owner()
	var horizontal := key.keycode == KEY_LEFT or key.keycode == KEY_RIGHT
	if not horizontal and (owner is LineEdit or owner is TextEdit):
		return
	if owner != null and not is_ancestor_of(owner):
		return
	if backspace:
		get_viewport().set_input_as_handled()
		if key.is_echo() or not _inventory._on_page(_inventory.cursor_index()):
			return
		var selected := _inventory.cursor_entry()
		if selected == null or deck.count_of(selected.card_name) == 0:
			return
		_inventory.grab_focus()
		_remove_one(selected.card_name)
		return
	var adding := key.keycode in [KEY_ENTER, KEY_KP_ENTER] and not key.shift_pressed
	if owner is CardArea and not horizontal and not adding:
		return
	_inventory.grab_focus()
	_inventory.handle_key(key)
	get_viewport().set_input_as_handled()


## `Esc` in order of what is in the way: the Q/Esc menu first, then an
## open dialog, then a type-ahead that is holding the keyboard, and only
## then the menu itself.
##
## [QoL] THE MIDDLE STEP. The box is on Ctrl+F and a player who has typed
## into it and changed their mind reaches for Escape — which used to walk
## straight past the box and start leaving the Deck Builder, save prompt
## and all. One Escape now empties the box and gives the keyboard back;
## a second leaves, exactly as before.
func _on_escape() -> void:
	if _fullscreen_card != null and _fullscreen_card.is_open():
		_fullscreen_card.dismiss()
		return
	# 1. THE MENU OWNS THE KEY WHILE IT IS UP — *"Deck builder menu on Q or
	#    Esc should turn off if you press Q or Esc again."*
	if is_menu_open():
		_close_deck_menu()
		return
	var dialogs := open_dialogs()
	if not dialogs.is_empty():
		var front := dialogs[-1]
		if front.has_meta(ESCAPE_META):
			(front.get_meta(ESCAPE_META) as Callable).call()
		else:
			front.dismiss()
		return
	var box := _filter_bar.search_field
	if box != null and (box.has_focus() or filter.text != ""):
		var had_text := filter.text != ""
		filter.text = ""
		box.text = ""
		box.release_focus()
		_refresh_inventory()
		if had_text:
			_say("Type-ahead cleared")
		return
	# 4. NOTHING PENDING — the menu, not the door. Escape used to start
	#    leaving the Deck Builder outright (save prompt and all); it now
	#    offers the four ways out instead, which is the owner's ask and is
	#    also the safer key.
	_open_deck_menu()
