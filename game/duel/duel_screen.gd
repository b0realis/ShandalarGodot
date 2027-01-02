class_name DuelScreen
extends Control
## The duel screen — M2's deliverable. Layout, interaction model, platform
## and faithfulness decisions are all documented in
## docs/duel-screen-design.md; this file implements them.
##
## Contract with the engine (the most important rule here): this screen
## talks to MtgGame EXCLUSIVELY through its public API and signals, and
## shows every refusal string verbatim in the prompt bar. It never reaches
## into engine internals — which is exactly what lets the future AI (M4)
## replace one seat without any UI rework.
##
## Hotseat launched from battle setup is private pass-and-play: fixed
## bottom/top seats, masked hands and explicit Show/Hide at each handoff.
## Bare scene configs remain open two-human development fixtures.

## DISCARD is the original's own named phase (`@PROMPT_DISCARD`, "Paused:
## Discard phase") and DAMAGE its `%s: Assign damage to blockers, %d points
## left` loop — both are moments the engine now HOLDS open for the player
## instead of answering for them (docs/duel-todo.md §1.1, §1.4).
##
## PAYING is the 1997 casting flow's missing half, added 2026-09-03 on the
## owner's playtest: *"If you click on a spell you should be able to tap
## lands also AFTER, to cast it — not just before, to the mana pool where a
## spell picks mana up."* `Duel.hlp`, topic **Hands**, states the order
## outright — *"Click on any highlighted card in your hand to begin casting
## that spell… ONCE YOU'VE SELECTED A SPELL TO CAST, you must draw enough
## mana — from your mana pool, land in play, or other mana-producing cards
## — to power the spell"* — and topic **Spells** repeats it: *"Click on it
## to cast it. You're prompted to provide mana to pay the casting cost. At
## this point, you can draw from your mana pool, directly from land, or
## from any other source you have."* So the cast is HELD OPEN while the
## player taps, exactly as the declarations and the discard are, instead of
## being refused for mana it was never given a chance to find.
## The Situation Bar wears the original's own word for that moment
## ([constant GRAB_MANA_PROMPT]).
enum Mode { NORMAL, TARGETING, ATTACKERS, BLOCKERS, DISCARD, DAMAGE, PAYING }

## `@PROMPT_GRABMANA` entry 1, `shandalar-src/Program/UIStrings.txt:1090` —
## `Tap %s`, where the %s is the MANA STILL OWED, not the card. The
## original builds the whole line before every tap (`magic.exe`
## `format_mana_payment_prompt`, 0x0043479e, in the decompilation): the
## action in hand — `@PROMPT_ACTION`'s `CASTING` or `ACTIVATING` with the
## card's name, `"%s: %s"` (`format_stack_action_text`) — then `, ` and
## this line around the cost left to pay, so the bar counts down as lands
## are tapped. Until 0.60.19 the screen put the card's name in the %s, and
## a play-tester read "Tap Timetwister" as an order to click the spell
## (2026-11-07). [method _paying_prompt] builds the whole line.
const GRAB_MANA_PROMPT := "Tap %s"
## `@PROMPT_ACTION` entries 1-2 (`UIStrings.txt`), with the card's name.
const CASTING_ACTION := "CASTING: %s"
const ACTIVATING_ACTION := "ACTIVATING: %s"
## The engine's whole-declaration checks (no class_name): block and attack
## requirements ([method _must_block_now], [method _attack_companions]).
const DECLARATION := preload("res://engine/core/combat_declaration.gd")

## Everything the battle-setup screen decided: seats, decks, lives, pace.
## Null when the scene runs standalone (F6/dev) — a hotseat default fills
## in. AI seats' hands hide per config.hidden_seats(); AI moves run on the
## config's pacing timer (s30's pacing-delay idea — instant AI turns read
## as nothing-happened; the AI-vs-AI demo slows it further).
var config: DuelConfig = null

var game: MtgGame
## SHAHRAZAD'S SUB-BATTLE ([SubgameTable], which holds all of it). On a
## screen that PLAYS one: the sub-battle it is seated at and the screen
## whose game is held on it. On a screen whose game is HELD on one: that
## sub-battle's table, a second DuelScreen over this one, and afterwards
## the message that says who lost it.
var subgame: Subgame = null
var _subgame_owner: DuelScreen = null
var _subgame_table: DuelScreen = null
var _subgame_notice: Control = null
## THE UPRIGHT TABLE (campaign 2026-12-18; [UprightTable], [UprightMode]):
## the seat that lays this screen out upright, made the first time it is
## wanted; [member _upright_armed] while the screen follows the window.
var _upright: UprightTable = null
var _upright_armed := false
## The places of the cards moved by hand in the OTHER orientation, kept
## apart ([method _swap_placements]).
var _placements_aside: Dictionary = {}
var mode: int = Mode.NORMAL
var hidden_hands: Array[int] = []
## Private hotseat state is local to this duel, never a saved reveal.
var _hotseat_key: Array = []
var _hotseat_seat := -1
var _hotseat_revealed := false
## [QoL] The turn player drives hotseat until Opponent requests a response.
## This is a pass-priority shortcut, never a change to the engine's timing.
var _hotseat_response_seat := -1
var _hotseat_response_turn: Array = []
var _hotseat_passing := false

## THE STOPS the player has marked on the two bars — *"a lasting
## instruction"* (manual p.117), loaded from and saved to `Settings`, so it
## survives the duel exactly as the original's `PhaseStoppers` did. Shared
## with [PhaseBar] and [CombatBar], which only read it.
var stops: PhaseStops = PhaseStops.load_saved()
var _ais: Dictionary = {}   # pid -> AiPlayer
var _ai_pending := false
var _target_cursor: ImageTexture = null

# --- 1997 presentation: coin toss, sounds, music ---
var _toss_active := false
## The pre-duel splash while it is up ([method _run_intro]).
var _intro_overlay: Control
## The Q/Esc **Pause** window while it is up ([DuelPause]).
var _pause_menu: DuelPause = null
var _toss_overlay: Control = null
## The opening shuffle's row while it runs ([method _run_shuffle_fan]):
## the Pause window holds it as it holds the toss ([method _hold_opening]).
var _fan_overlay: Control = null
## The duel's whole sound layer — the cue map, the voice pool and the one
## tune (see [DuelAudio]). Volume and mute live on the [GameAudio] buses,
## not on this node, so the Options sliders reach a duel already in
## progress.
var _audio: DuelAudio = null
# THE PHASE MACHINE IS SILENT. The owner, 2026-09-03: *"The changing
# phases or combat phases have no sound by themselves. Card action and
# other actions that happen in phases have sound effects."* This file used
# to play `sfx_end_turn` off `game.turn_number` moving, from inside
# [method _refresh] — the coarsest phase boundary there is, and the only
# sound here that was not an action. It is gone, and no phase or step
# boundary may grow one: every cue this screen still plays belongs to
# something a player or a card DID (the shuffle that opens the duel, the
# coin toss, a discard, a button, the duel's verdict), and the rest of the
# cue table lives in [DuelAudio], driven by engine EVENTS.

# --- TARGETING state: the pending action collecting its targets ---
var _pending_card: CardInstance = null       # spell being cast (or ability source)
var _pending_ability_index := -1             # -1 = casting; >=0 = activating
var _pending_specs: Array[TargetSpec] = []
## One entry per targeting effect: {spec, min, max, divided}. max -1 means
## "any number"; divided > 0 means the amount is split across the group.
var _pending_slots: Array = []
var _pending_groups: Array = []      # parallel: the refs chosen per slot
var _pending_slot := 0
## Slots [method _advance_pending] filled BY ITSELF — the lone counter
## target (§3.3), the single damage marker — rather than by a click. Escape
## takes back the player's picks only (see [method _clear_picked_targets]).
var _auto_slots := PackedInt32Array()
var _pending_targets: Array = []
var _pending_x := 0
var _pending_pid := 0
var _pending_mode := 0                       # modal spells: chosen mode index

## HumanAgent per human seat — the pre-selection mailbox for mid-resolution
## choices (library searches). pid -> HumanAgent.
var _humans: Dictionary = {}

# --- combat declaration state ---
var _selected_attackers: Array[int] = []
## THE BANDS PENCILLED IN WITH THE ATTACKERS (CR 702.22c): arrays of
## attacker ids, every member also in [member _selected_attackers], handed
## to [method MtgGame.declare_attackers] as its `band_list` when Done
## declares. Formed by the band question — see [method _toggle_attacker].
var _selected_bands: Array = []
## The attacker the Situation Bar is asking "Band with which attacker?"
## about, or -1 while no band question is open.
var _band_candidate := -1
## blocker id -> the attacker ids it is set to block. AN ARRAY PER
## BLOCKER since one-to-many blocks landed (CR 509.1b): almost every entry
## is one long, and [method MtgGame.declare_blockers] takes both shapes,
## but the screen has to be able to build the second block for a
## Two-Headed Giant of Foriys or a creature under Blaze of Glory.
var _block_map: Dictionary = {}
var _selected_blocker := -1

# --- the discard phase (§1.1) and the damage division (§1.4) ---
## Cards picked for the cleanup discard, by instance id.
var _discard_picks: Array[int] = []
## The damage division being dialled in: instance id (or
## MtgGame.DAMAGE_TO_PLAYER) -> points assigned so far.
var _damage_picks: Dictionary = {}

# --- UI nodes (built in _build_ui) ---
var _prompt_label: Label
var _prompt_symbols: ManaText
## The Situation Bar itself (the "main message window" of the owner's
## playtests): the one panel the graveyard view is kept UNDER — drawn
## under it by z, picked after it by tree order ([method _open_graveyard]).
var _situation_bar: PanelContainer = null
## The Mana Burn! window, a card's coin flip, and the bar put away under a
## centre window ([DuelTableNotices], campaign 2026-12-15).
var _table_notices: DuelTableNotices = null
var _life_buttons: Array[Button] = []
var _poison_labels: Array[Label] = []   # venom-green clock on the life panel
## One poison counter per counter on the life register, under its number
## ([PoisonCounters], our own picture on 1997's grid; the polish pass).
var _poison_marks: Array[PoisonCounters] = []
var _pass_button: Button
## The Situation Bar's OTHER button. `@BUTTONLABELS` (UIStrings.txt:178) is
## `Cancel` / `Done` and the bar carries *"a Done button, a Cancel button,
## or both, depending on the situation"* — so this one comes and goes with
## [method _can_cancel] (§6.11).
var _cancel_button: Button = null
## THE SKIP (2026-09-08, [QoL]). The bar's third button, up only at the
## beginning of your own combat with nothing on the chain ([method
## _skip_offer_applies]), while Done wears the word `Begin`.
var _skip_button: Button = null
var _hand_rows: Array[Control] = []   # [seat 1 hand (top), seat 0 hand (bottom)]
## The 1997 potential draws' rows in the hand windows (RulesOptions
## .potential_draws, [method _hand_shown]).
var _potential_draws := PotentialDrawCards.new()
var _field_rows: Dictionary = {}             # [pid][row] -> SqueezeRow
# Every centre popup is an OriginalDialog (game/duel/original_dialog.gd)
# built when it is needed and freed when it is answered — the 1997
# dialogs are drawn INSIDE the dueling table, never in an OS window, so
# none of these is a Godot Window subclass any more.
var _x_dialog: OriginalDialog
var _x_spin: SpinBox
var _ability_menu: PopupMenu
var _phase_menu: PopupMenu = null       # the @MENU_PHASEBAR mini-menu
var _territory_menu: PopupMenu = null   # the @MENU_TERRITORY mini-menu (§6.3)
var _try_out: DuelTryMenu = null        # its `Try out` block ([method try_out], 2026-12-15b)
## The other `@MENU_*` mini-menus (§6.12, see [CardMenu]). One PopupMenu
## each rather than one shared: they carry different tables and different
## handlers, and a shared menu would have to be re-dressed on every open.
var _card_menu: PopupMenu = null        # @MENU_SMALLCARD
var _library_menu: PopupMenu = null     # @MENU_LIBRARY
var _hand_menu: PopupMenu = null        # @MENU_HAND
var _mana_menu: PopupMenu = null        # @MENU_MANAPOOL
var _full_card_menu: PopupMenu = null   # @MENU_FULLCARD
var _attack_menu: PopupMenu = null      # @MENU_ATTACK / @MENU_MINIMIZEDATTACK
var _grave_menu: PopupMenu = null       # @MENU_GRAVEYARD (f-minihelp, 2026-10-13)
var _chain_menu: PopupMenu = null       # @MENU_SPELLCHAIN (f-minihelp, 2026-10-13)
## The duel's mini help while one is up ([DuelMiniHelp], f-minihelp).
var _mini_help: DuelMiniHelp = null
## Which card the open `@MENU_SMALLCARD` belongs to.
var _card_menu_inst: CardInstance = null
## `Concede` → `Yes, I'm sure` (§6.3).
var _concede_dialog: OriginalDialog = null
## The held duel's `Quit ...?` question while it is up (review 2026-10-21,
## ui-1; [member leave_question]).
var _leave_dialog: OriginalDialog = null
## THE LIFE REGISTER'S OWN mini-menu — `@MENU_LIFE` / `@MENU_FACE`, the
## pair whose only difference is `Flip over to face` / `Flip back to
## lifepoints` (§6.5, and [DuelistFace] for the whole specification).
var _life_menu: PopupMenu = null
## Which registers the player has TURNED OVER by hand. The automatic flip
## (a spell that can target a player) is not stored: it is asked of the
## pending cast every refresh, so it flips back on its own the moment the
## targeting ends — `Duel.hlp`, topic "Duelist's Face".
var _face_flipped: Array[bool] = [false, false]
var _search_dialog: OriginalDialog            # library picker (tutors)
var _search_list: ItemList
## The picker's large card, left ([method _open_search_dialog]).
var _search_face: CardPreview = null
var _over_dialog: OriginalDialog = null       # the duel's last word
## True from the moment the duel ends until the End of Duel window has
## been dismissed — the window itself only exists after the death
## countdown, and [method result_dialog_open] must not say "nothing to
## wait for" in between (2026-09-02).
var _result_pending := false
var _options_dialog: OriginalDialog = null    # `Duel Options...` (§6.4)
## The duel screen's own options (the polish pass, 2026-10-28): the
## reserve strip's fourth button and the one window it opens.
var _screen_options_button: Button = null
var _screen_options_dialog: OriginalDialog = null
var _duel_log: DuelLog = null                # the log window, `L` [QoL]
var _log_file: DuelLogFile = null            # the running `duel_log.txt` [QoL]
## The targets and X of a cast's or an activation's log line, by the line's
## index in [member MtgGame.log_lines] — read off the chain object the
## moment the line lands ([method _note_log_details]; polish pass
## 2026-10-28). Shown while [method DuelScreenOptions.log_targets] is on.
var _log_details: Dictionary = {}
var _public_archive: MpnArchive = null      # public-only, permanent MPN record
var _log_button: Button = null                # its switch on the reserve strip
## THE LOOK (2026-10-03): the window naming the cards an effect showed
## the viewer (Glasses of Urza, Rag Man, Nebuchadnezzar...), whether a
## seat-private one is in it, and the looks a private hotseat holds until
## their seat is at the screen — see [method _on_information_revealed].
var _reveal_window: OriginalDialog = null
var _reveal_private := false
var _reveals_waiting: Array[Dictionary] = []
var _card_preview: CardPreview = null        # shared enlarged-card popup
var _fullscreen_card: FullscreenCard = null
var _phase_bar: PhaseBar = null
## The COMBAT BAR, which REPLACES the Phase Bar for the length of an attack
## (manual p.117, Duel.hlp topic "Combat Bar" — see combat_bar.gd). It
## shares the Phase Bar's column: both live in _bar_holder and only one of
## them is ever visible.
var _bar_holder: Control = null
var _combat_bar: CombatBar = null
## The WINDOW ICON in the Phase Bar's centre band — `Winbk_Attackmin`, the
## dagger that restores a minimised Combat window (manual p.126). That blank
## band in the middle of the strip is what it has always been for.
var _window_icon: TextureButton = null
## The COMBAT WINDOW (combat_window.gd) and its minimised state.
var _combat_window: CombatWindow = null
var _combat_minimized := false
# ------------------------------------------------ THE ZONE COLUMN'S INK --
#
# EVERY PILE CARRIES ITS OWN COUNT, in its own bottom-right corner, in the
# life numeral's yellow over a hard black outline. The owner's ask
# (2026-09-03), from a photograph of the column: *"What is this small
# number right of the exile stack? Move this number to the bottom right of
# the relevant stack and colour it some contrasting colour so it can be
# read."*
#
# THE NUMBER IN THE PHOTOGRAPH WAS THE GRAVEYARD'S. `_grave_labels` was
# built as a bare Label appended to the piles row AFTER the exile plate —
# a leftover from when one label read "Deck N / Grave N" for both piles —
# so it floated in the black gap in the default theme's WHITE, while the
# library's and the exile's counts sat on their own art in yellow. That is
# exactly why it read as a stray digit belonging to nothing. It now rides
# the grave plate like the other two, and the gap it vacated is where the
# seat's portrait goes ([method _seat_portrait_block]).
#
# THE COLOUR IS THE ONE ALREADY HERE, and deliberately not a new one: the
# life numeral, the library count and the exile count are all
# Color(0.95, 0.85, 0.20). What the counts lacked was not hue but a FLOOR
# — the library's count had no outline at all and sat on a busy card back.
# A 4px black outline (which the exile count already carried, and which
# [MiniCard] uses to letter a card's name over its art) is what makes one
# yellow work on every ground the column can show: a card scan, a card
# back, the five painted plates, and the black sidebar behind them.
const PILE_COUNT_INK := Color(0.95, 0.85, 0.20)
const PILE_COUNT_OUTLINE := Color(0, 0, 0)
const PILE_COUNT_FONT_SIZE := 13
const PILE_COUNT_OUTLINE_SIZE := 4
# ----------------------------------------------- THE ROW'S ARITHMETIC --
#
# FOUR COLUMNS AND THREE EVEN GAPS, inside a width that is not negotiable.
# The sidebar is CardPreview.SIZE.x = 300 so the examined card fills it
# 1:1; the mana panel takes 128*0.85 = 109 of that and the panel row's own
# separation 6, which leaves this block exactly 185. The owner's ask
# (2026-09-03) is that the four columns read as one row — near-equal, with
# near-equal gaps — EXCEPT the deck, which is bigger on purpose:
#
#     50  +5+  40  +5+  40  +5+  40   =  185
#     deck     grave    exile    face
#
# The three plates and the portrait are the 1997 grave plate's own 40px;
# the deck is 50 because a STACK needs room for its edges (see
# [constant LIBRARY_STEPS]), and its heights match to within a pixel:
# 61 for the stack, 60 for the two plates.
const PILES_SEPARATION := 5

# ----------------------------------------------- THE LIBRARY'S THICKNESS --
#
# `Duel.hlp`, topic **Library**: *"The number of cards left in your library
# is represented — INEXACTLY, as in real life. If you must know, you can
# right-click on a library to find out the exact number of cards left in
# it."* The pile's THICKNESS was the original's readout, and the exact
# number lived behind `@MENU_LIBRARY`'s `Count library cards`. So the
# stack is drawn as a stack whose depth tracks what is left, and the
# yellow count on its top card is the exact answer the original kept in a
# menu — the owner's *"the stack of deck is bigger and should show
# stack"*, which is the faithful reading as well as the asked-for one.
#
# STEPPED, NOT PER-CARD: one card back per threshold crossed, so a
# 60-card library opens at the full six sheets, a 40-card one at five, and
# an EMPTY library draws nothing at all — which is the state
# `Duel.hlp` warns about (*"that player cannot draw and will likely lose
# during his or her next draw phase"*). Six steps, because six is what
# fits: the stack's box is one card back plus five 2px edges.
const LIBRARY_STEPS: Array[int] = [1, 4, 10, 20, 32, 45]
## One card back, and how far the next edge behind it peeks out.
const DECK_SHEET := Vector2(40, 56)
const DECK_STEP := Vector2(2, 1)
## The stack's box — DECK_SHEET + DECK_STEP * (LIBRARY_STEPS.size() - 1),
## written out because a const cannot be derived from another one's size.
## `test_zone_column.gd` pins the two to each other.
const DECK_STACK := Vector2(50, 61)
## The seat portrait's box, right of the exile plate — the piles' own 40px
## width, so the four columns read as one row, and the height a 137x169
## portrait draws into it.
const SEAT_PORTRAIT := Vector2(40, 50)
const SEAT_NAME_FONT_SIZE := 10
const SEAT_NAME_HEIGHT := 13
# ----------------------------------------------------- THE DECK'S NAME --
#
# The owner (2026-09-08, with a photo of the 1997 column): *"just below
# the card stack should be the deck name in light brown small letter: if
# the name is longer than the black space available shorten it with … at
# the end. The same for bottom player: deck name just above the stack -
# but do not interfere with QoL icons below the large card!"*
#
# One line of tan on the black, the full width of the piles block (the
# 185 that ends at the mana panel), flush with the deck stack's own left
# edge: under the piles for the opponent, over them for the player. It
# rides the SLACK each seat's block already has — the mana panel beside
# the piles is 160 tall, life + piles + gaps are 149 — so the block does
# not grow by a pixel and the QoL reserve between the examined card and
# the player's block keeps every one of its 40. (Adding the line as a
# row of its own grew each block by 9 and left the reserve 22 for its
# 34px of buttons; measured 2026-09-08.) Empty when nobody named the
# deck (a scene run, a test): the label is then hidden, not blank.
# [QoL]: the 1997 column had no such line; docs/ROADMAP.md carries the row.
const DECK_NAME_INK := Color(0.80, 0.66, 0.46)
const DECK_NAME_FONT_SIZE := 11
## The line's box: an 11px face's line height. The slack it rides is
## 11 tall, so the box overhangs it by 5 on the side AWAY from the piles
## — into the sidebar's own 4px gap, where there is nothing to cover,
## and the glyphs themselves stay well inside.
const DECK_NAME_HEIGHT := 16
#
# 1997 PRINTED NO COUNTS AT ALL, and that is a divergence this screen
# already carried before today. `Duel.hlp`, topic **Library**: *"The number
# of cards left in your library is represented — inexactly, as in real
# life. If you must know, you can right-click on a library to find out the
# exact number of cards left in it."* The pile's THICKNESS was the readout
# and `@MENU_LIBRARY`'s `Count library cards` was the exact answer (which
# `_on_pile_input` still gives). So the owner's QoL ask refines a [QoL]
# deviation rather than opening one; docs/ROADMAP.md carries the row.

var _grave_labels: Array[Label] = []   # per-seat graveyard count, ON the plate
var _mana_labels: Array = []           # pid -> {ManaColor: count Label}
var _lib_labels: Array[Label] = []     # per-seat library count on the deck stack
## The library's own box, and how many card backs are drawn in it right
## now (-1 = never dressed). See [method _dress_deck_stack].
var _deck_stacks: Array[Control] = []
var _deck_sheets: Array[int] = []
var _grave_icons: Array[TextureRect] = []   # per-seat graveyard face
## The EXILE pile, right of the graveyard: the same plate treatment for
## "out of play" (manual p.118). The 1997 table had no such pile — the
## zone was reached through `@MENU_GRAVEYARD`'s second entry — so both the
## pile and its empty plate (ExilePlate) are a deliberate divergence.
var _exile_icons: Array[TextureRect] = []   # per-seat exile face
var _exile_labels: Array[Label] = []        # per-seat exile count
## THE SEAT'S OWN FACE, in the black gap right of the exile plate, with
## its name bound to the portrait's width — the owner's ask of
## 2026-09-03. See [method _seat_portrait_block] for the whole record.
var _seat_portraits: Array[TextureRect] = []
var _protection_badges: Array[PlayerProtectionBadge] = []
var _seat_name_labels: Array[Label] = []
## The deck's name under (opponent) / over (player) the piles — the
## owner's ask of 2026-09-08. See [constant DECK_NAME_INK].
var _deck_name_labels: Array[Label] = []
## The pile the open graveyard view was opened from, -1 while it is shut
## (docs/duel-todo.md §1.2). Clicking the same pile again closes it, which
## is s30's handleGraveyardClick and needs this to know which "same".
var _grave_view: GraveyardView = null
var _grave_open_pile := -1
## The 2px yellow ring s30 puts round a pile holding a legal target while
## the duel is targeting (`duel.go:3699-3712`) — otherwise nothing on
## screen says the answer is inside a graveyard.
var _grave_rings: Array[Panel] = []
## HOW FAR EACH ATTACHED CARD PEEKS OUT FROM BEHIND ITS HOST — right and
## up, one step per aura. See [method _make_widget]; the derivation is in
## `docs/duel-screen-design.md`, forty-first pass.
##
## The Y is s30's own step carried onto our card: `duel.go:3223` draws an
## aura at `pos.Y - (j+1)*14` on an 83px-tall field card, and 14 × 106/83
## = 17.9. It lands on 18 a second way, which is why it is right: a
## [MiniCard]'s title bar runs from y=2 to y=18 ([method
## MiniCard._build_face]), so an 18px reveal shows the attachment's WHOLE
## name band and nothing of the art below it.
##
## The X is the 1997 screenshot's, which s30 has no equivalent for — s30
## stacks its auras dead vertically, and the original does not: it slides
## each one right as well, so the card behind is seen "on the right and
## top". Measured off the owner's Urza's Avenger reference, the yellow
## "Ability Effect" card is revealed 43px to the right of a 948px-wide
## host, i.e. 4.5% of the card's width = 5.9px on ours.
const AURA_PEEK := Vector2(6, 18)

## A CARD IS OPAQUE, AND CHILD ORDER IS THE WHOLE OF THE STACKING inside
## a fan, a pile, a row and the free layer. There used to be a `HOST_Z`
## (3) here: a card's name, its (T) and its highlight ring carried z 2
## inside the card, so an attachment that had something to offer —
## Instill Energy, ringed yellow for "you may untap" — painted its whole
## ring OVER its host's face (the owner's Llanowar Elves, 2026-09-07), and
## the host was lifted one above the tallest thing a card gave its own
## children. That was the same defect one level up: z is relative but
## SORTED GLOBALLY, so a card underneath at 3 — or its name at 2 — stood
## above the face of the plain card the player had just put on top of it
## (the owner's playtest, 2026-09-27). Now nothing inside a [MiniCard]
## carries a z (`MiniCard._build_face`), a host is last in its wrap and
## covers its attachments by that alone, and the card touched last in the
## free layer ([method _rebuild_placed]) covers every pixel of the one it
## lies on. `tests/ui/test_card_over_card_2026_09_27.gd` pins it.

## THE BOARD'S Z LADDER, from the table up. A half's rows stand on steps —
## LANDS at 0, OTHER one step up, CREATURES two — because the column they
## sit in lets an overflowing row slide UNDER the next ([SqueezeColumn]),
## and under means DRAWN under: a row's cards carry z of their own (a
## pile's fifth card is at 4), so one step has to clear the tallest thing
## a row draws, or a land's name band would show through the creature
## lying over it. The free layer, where the cards the player moved by hand
## live, is one step above the last row. Everything that floats starts
## above the free layer's tallest card: the Combat window (30), the target
## arrows (35), the damage markers (40), the death mark (45), the log
## (50), the hand window (60, [constant LIFT_Z]), the spell flight (70,
## [constant DRAG_Z]), the chain (80), the Situation Bar (90). A lifted or
## dragged card is given its z against THIS ladder — see [method _z_under].
const ROW_Z_STEP := 7
const FREE_LAYER_Z := ROW_Z_STEP * 3
var _chain_box: ChainColumn = null   # the original's floating spell chain (c12 h4-2)
## THE SPELL CHAIN'S TITLE BAND, over the column (the polish pass,
## 2026-10-28): `Spell Chain (N)` and the corner gadget that minimizes the
## chain to this band alone — [method _set_chain_minimized].
var _chain_head: PanelContainer = null
var _chain_head_label: Label = null
var _chain_gadget: Button = null
var _chain_minimized := false
var _mode_overlay: Control = null      # modal-choice dialog (Winbk_Bigcard)
var _preview_dock: Control = null      # sidebar slot for the big card
var _qol_reserve: Control = null       # black strip under it, for future QoL
## ARRANGE CARDS (§2.3): the reserve's first tenant and the flags it sets.
## Off, that seat's zones render in the engine's own play order; on,
## through [BoardOrder]. See [method _display_order] for why that is the
## whole of the toggle's restore semantics.
##
## PER SEAT, because the 1997 command is: it *"straightens up the cards in
## play in the territory where you right-clicked"*, and `@MENU_TERRITORY`
## ships `Arrange your cards` and `Arrange opponent's cards` as two
## separate entries (§6.3). The sidebar toggle is the owner's own control
## and works the whole table at once — it is the door that says "sort the
## table"; the menu entries are the doors that say "sort this one".
var _arrange_button: ArrangeButton
## The Showcase's `Expand` toggle — see where it is built.
var _expand_button: ExpandButton = null
var _arranged: Array[bool] = [false, false]
## `Don't auto tap this card` — `@MENU_SMALLCARD` entry 4
## (`shandalar-src/Program/UIStrings.txt:941`), live since the auto-cast
## landed (2026-09-03). `Duel.hlp`, topic **Territory**: *"**Don't Auto
## Tap** marks a land to be ignored — not tapped for mana — when you
## auto-cast any spell or effect. The only way to tap a locked land is
## manually, by clicking on it."* A SET of instance ids, `{id: true}`,
## handed to [ManaPlanner] and to [method MtgGame.could_afford]; per duel,
## like the placements, because the mark is about a card on this table.
##
## The decompilation confirms it is one of the auto-tapper's own flags:
## `AUTOTAP_NO_DONT_AUTO_TAP` in the call at `Magic.exe:0x42e26b`
## (`shandalar-src/src/patches/patch_autotap_artifacts_and_creatures.pl`),
## whose second half exists purely to widen the mark from lands to every
## mana source — so ours applies to every mana source too.
var _no_auto_tap: Dictionary = {}
## THE MARKS ON THE TABLE (the owner, 2026-11-11): the reserve strip's
## switch ([NoAutoTapMark.button]) and whether it shows them — a marked
## card of a seat at the screen then wears [NoAutoTapMark] at its middle
## right ([member MiniCard.no_auto_tap]) and stands out of its pile.
var _no_auto_tap_button: Button = null
var _show_no_auto_tap := false
## `Choose the mana for its payments` — ours (the owner, 2026-11-30: *"For
## Mana Vault the player should be able to right-click on the card and
## select automatic/manual payment"*). A SET of instance ids — each held
## with the card's [member CardInstance.layer_timestamp] when it was marked
## (`true` where a caller marks by hand) — kept the way [member
## _no_auto_tap] is: per duel, set and cleared from the
## card's right-click menu ([constant CARD_MENU_CHOOSE_MANA]), shown by the
## reserve strip's marks switch. A marked card's payments asked as it
## resolves — Mana Vault's {4}, an echo, a Nether Void's {3} — are tapped
## card by card at the paying seat's word instead of by the planner
## (engine: `PlayerCommand.pay_by_hand`); unmarked, they pay automatically
## as they always have. The seats at the screen are handed a copy whenever
## it changes ([method _sync_mana_marks], [member HumanAgent.mana_marks]):
## the engine reads it there, inside the resolution. A mark lives as long
## as its card stays on the battlefield ([method _drop_departed_mana_marks],
## CR 400.7). AT A NETWORK TABLE (protocol 33) the referee keeps the seat's
## marks: the menu sends the seat's `mana_mark` op and this copy is the
## referee's, read from each view ([method SgDuelView._toggle_choose_mana]).
var _choose_mana: Dictionary = {}

# ------------------------------------- MOVING A CARD BY HAND (§2.3b) --
#
# THE OWNER'S PLAYTEST, 2026-09-03: *"Summoned mini cards on the table
# should be freely movable on the table as per player choice — selected one
# over the others."*
#
# IT IS THE TABLE THE 1997 GAME HAD. `Duel.hlp`, topic **Territory**, only
# makes sense of a board whose cards are where the player put them:
# *"**Arrange Cards** STRAIGHTENS UP the cards in play in the territory
# where you right-clicked. This has no effect on the duel, it just makes
# things neater."* Nothing needs straightening unless it can be crooked.
# The same topic's *"This has no effect on the duel"* is the licence for
# this whole feature to be a pure view: not one engine call happens here.
#
# WHAT A PLACEMENT IS: the widget's top-left inside its own board HALF, so
# it survives a window resize as an absolute pixel offset would not, and it
# is stored per INSTANCE id rather than per slot, so nothing drifts when a
# neighbour dies. Per DUEL — cleared in [method _new_game] — because a
# placement is about this table.
#
# DRAW ORDER IS INSERTION ORDER: [method _place_card] re-inserts the id it
# moves, and [method _rebuild_placed] adds the widgets in the dictionary's
# order, so the card you last touched is added last and therefore drawn
# over its neighbours. That is the owner's *"selected one over the others"*,
# and while the drag is actually in progress the card also rides
# [constant DRAG_Z].
#
# A DRAG IS NOT A CLICK. `Duel.hlp` gives the left button on a card its own
# job — *"you can simply click on the card to activate that primary
# function"* — so a gesture that MOVED must not also tap the land it moved.
# [method _on_card_look] swallows the release once the pointer has passed
# [constant DRAG_SLOP], which is the same press-that-never-became-a-drag
# rule the hand window's title bar already uses (StackHand, §3.6).
## Instance id -> top-left inside that seat's board half. Insertion-ordered.
var _placements: Dictionary = {}
## The absolute layer each half draws its placed cards in, over the rows.
var _free_layers: Array = [null, null]
## The meta each placed widget carries: the instance id it was drawn for.
const PLACED_ID := &"placed_id"
## How far the pointer must travel before a press becomes a drag.
const DRAG_SLOP := 5.0
## z_index of the card being dragged: over its neighbours and over a
## right-held card ([constant LIFT_Z]), under the floating windows.
const DRAG_Z := 70
## The widget being dragged (its outermost laid-out node), and the state
## the gesture needs. Null when nothing is being dragged.
var _drag_root: Control = null
## The z_index it rested at — a pile's holders are stepped — and goes back to.
var _drag_rest_z := 0
var _drag_inst: CardInstance = null
var _drag_from := Vector2.ZERO
var _drag_origin := Vector2.ZERO
var _dragging := false
# WHERE THE POINTER IS COMES FROM THE EVENT, not from
# `get_global_mouse_position()` (2026-09-07). The two are the same number
# under a mouse — the pointer is where its last event said — but the
# viewport answers that call with the OS pointer, and a FINGER on the
# touch layer (game/input/touch_controls.gd) moves no OS pointer: on
# a desktop touchscreen the drag read a delta of zero and the card never
# moved (measured under Xvfb). Every pointer read on this screen takes
# its position from the event in hand; the one that has no event, the
# ability menu opened from a card's `pressed`, takes the click that fired
# it, which [method _on_card_look] saw a moment earlier.
## The last mouse-button event a card's handler saw, and the frame it
## came in — the `pressed` it fires is the same event's, on the same frame.
var _click_at := Vector2.ZERO
var _click_frame := -1
## Blocker/stack/targeting ARROWS over the board (see target_arrows.gd).
var _arrows: TargetArrows = null
## THE DAMAGE MARKERS (§6.20b, §6.8) — the yellow "cards" the 1997 game
## put beside whatever damage was about to hit, and the only way to say
## WHICH packet a Circle of Protection is answering when several wait.
## Populated only while a damage-prevention window holds packets.
var _damage_markers: DamageMarkerLayer = null
## THE SPELL-CAST ANIMATION (§2.4) — the card flying from the hand to the
## Spell Chain and on to wherever it lands (see spell_flight.gd, which
## also carries the evidence that this is [s30] and not [1997]).
var _flight: SpellFlight = null
## The row column ([SqueezeColumn]) of each board half, pid-indexed. Each
## half keeps its FULL width: the floating hand window is chrome the player
## parks where they like and the board never rearranges itself around it
## (§2.3b, §3.6).
var _half_rows: Array = [null, null]
## Board inset: cards never sit flush against a half's edges.
const BOARD_INSET := 8.0
## The same inset TOP AND BOTTOM. It was two `6` literals in the layout
## before the placement boundary needed to name it (§2.3b).
const BOARD_INSET_V := 6.0
## The 1997 line for picking a DAMAGE MARKER, verbatim —
## `@CIRCLE_OF_PROTECTION`, `shandalar-src/Program/prompts.txt:185`. The
## original calls the marker a *card*, which is the third source (with
## manual p.119's *"a yellow 'card'"* and `Duel.hlp`'s *"a card, a damage
## marker, or whatever"*) saying the same thing about what it is.
const DAMAGE_TARGET_PROMPT := "Select damage card."


## Done click: in declare modes it CONFIRMS the declaration (the original
## has no separate Confirm button); otherwise it passes priority.
func _on_done() -> void:
	if _toss_active:
		return   # the table is not in play yet (see _run_coin_toss)
	if _question_holds_duel():
		return   # the duel stands still while it asks (smoothness 2026-12-07, duel 3)
	if question_folded():
		_fold_question(false)   # the bar's button is `Answer` (issue #67)
		return
	if mode == Mode.TARGETING:
		_finish_target_slot()   # "that's all the targets I want"
	elif mode == Mode.ATTACKERS or mode == Mode.BLOCKERS:
		_on_confirm()
	elif mode == Mode.DISCARD:
		_confirm_discard()
	elif mode == Mode.DAMAGE:
		_confirm_damage()
	else:
		_on_pass()

## THE DUEL'S RESULT, REPORTED BACK. A seat id, or -1 for a draw —
## exactly what [signal MtgGame.game_ended] carries. Emitted once, when
## the duel ends, so that whatever OWNS this screen can keep a record
## across duels; [MatchScreen] is the one thing that does. Nothing else in
## this file knows a match exists, which is the point: a duel is a duel.
signal duel_finished(winner_id: int)

## THE LAST WORD IS SAID. Emitted once, when the End of Duel window has
## been dismissed — the moment [method result_dialog_open] turns false.
## [MatchScreen] listens to this as well as polling, so its own window
## follows the duel's whatever became of the frame loop that was polling
## (the 2026-09-07 playtest, *"stuck on playfield"*; see [method
## _on_game_over]).
signal result_closed

# --- review 2026-10-21 ui-1: a duel somebody else holds ---
## A DUEL INSIDE A LONGER RUN ASKS BEFORE IT LETS THE PLAYER GO. The
## splash's `Reconfigure duel` and Pause → `Exit duel` went straight to the
## battle-setup screen whoever held the duel: in a Gauntlet one click on
## the five-second splash ended a run of up to twenty opponents without a
## word and opened Magic Battle, a screen the player never came from, and
## in a best-of match it dropped the record. "" is a duel that IS the
## session — Magic Battle's free play — and both doors still go straight
## back, as they always have (a test's leave is its `Quit and edit`).
## The screen that holds this duel sets these before it enters the tree
## ([MatchScreen], and through it [GauntletScreen]): both doors then ask
## [member leave_question] under [member leave_title], in the Concede
## question's own window and words (`Yes, I'm sure` / `Cancel`), and a yes
## is [signal leave_confirmed]. Where it goes is the holder's to say; this
## screen never changes scene under a holder.
var leave_question := ""
var leave_title := ""
## The splash's left button under a holder; "" keeps `Reconfigure duel`.
var leave_label := ""
## Above the splash (260) and the coin (250), under the Pause window (270),
## which can open over the question and keeps the keys while it is up.
const LEAVE_Z := 265
## The player said yes to [member leave_question].
signal leave_confirmed
## Pause → `Quit to main menu` under a holder asks too — the owner,
## 2026-10-21, on whether it should: *"Yes."* — in these words, and its yes
## is [signal menu_confirmed]: the holder ends what it holds and goes to
## the title. "" keeps that door going straight to the title, as in a duel
## that is the session.
var menu_question := ""
## The quit door asks this in the same window when the holder gives it
## (campaign 2026-12-07: an Ironman duel under way, [method
## _quit_asks_first]); "" asks [member menu_question] there instead. The
## game window's close opens that door; no Pause button does since
## 2026-12-08 ([constant DuelPause.ENTRIES]).
var quit_question := ""
signal menu_confirmed
## Which door the open question is for: Pause → `Quit to main menu`
## (true) or `Quit to battle menu` and the splash's button (false).
var _leave_to_menu := false
## The open question is the quit door's, under Ironman (campaign
## 2026-12-07, ironman 2; [method _quit_asks_first]): a yes quits.
var _leave_to_quit := false
# --- end review 2026-10-21 ui-1 ---

# --- campaign 2026-12-08 (fpause): the Pause window's one way out ---
## WHERE THE PAUSE WINDOW'S ONE LEAVE GOES (the owner, 2026-12-08;
## [constant DuelPause.ENTRIES]). `DuelPause.Action.EXIT_DUEL`, the default,
## is `Quit to battle menu`: the battle-setup screen, or a match's question
## first ([member leave_question]) — a duel of Magic Battle's, the session
## itself. `DuelPause.Action.MAIN_MENU` is `Quit to main menu`, its road
## and [member menu_question] as before: set before the duel enters the tree
## by a holder whose player came from the title — the Gauntlet (through
## [member MatchScreen.pause_leave]), every adventure duel ([WorldDuels]), a
## LAN table ([SgDuelView]). A sub-battle's table takes its main table's; a
## test leaves by `Quit and edit` whatever this says. Both roads' handlers stay
## ([method _on_pause_chosen]), and the splash's left button still asks
## [member leave_question].
var pause_leave: int = DuelPause.Action.EXIT_DUEL
# --- end campaign 2026-12-08 (fpause) ---

# --- part B (W2, 2026-10-23): a duel held over another screen ---
## THE HOLDER TAKES THE DUEL AWAY NOW. Emitted once, when the duel's last
## word is said — the End of Duel window dismissed (right after
## [signal result_closed]), or at once headless, where no window opens and
## [signal result_closed] never comes — with the duel's [DuelReport]. The
## holder `queue_free`s this screen (never `free()` from inside the
## signal) and settles what the report says. One signal for both, so an
## adventure that hosts a duel needs no headless branch of its own.
##
## THE HOSTING CONTRACT (the adventure's world, `world_duels.gd`):
## [codeblock]
## var duel := DuelScreen.held(config, "Duel", "Flee from the duel? ...",
##         "Quit the adventure? ...", "Flee")
## duel.duel_closed.connect(_after_duel)       # report → spoils; queue_free
## duel.leave_confirmed.connect(_fled)         # the splash's button: Yes
## duel.menu_confirmed.connect(_to_title)      # Pause → Quit to main menu: Yes
## holder.add_child(duel)                      # _ready deals the duel
## [/codeblock]
## [signal duel_finished] still comes first (the verdict, before the End of
## Duel window) for a holder that wants it, and [method report] can be read
## from then on. A yes to either question leaves the duel UNFINISHED: this
## screen changes no scene under a holder, and the holder drops it.
## Pause → `Quit` quits the program as in every duel.
signal duel_closed(report: DuelReport)
## [signal duel_closed] has been emitted (it is emitted once).
var _closed_reported := false


## A DuelScreen for a holder: the duel screen's scene with [param config],
## its two doors asking [param leave_question] / [param menu_question]
## under [param leave_title] (`""` keeps a door going straight out, as in a
## duel that is the session — see [member leave_question]), and the
## splash's left button named [param leave_label] (`""` keeps `Reconfigure
## duel`). Not yet in the tree: connect its signals, then `add_child` it.
static func held(duel_config: DuelConfig, title: String, leave: String,
		menu: String, button := "") -> DuelScreen:
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	duel.config = duel_config
	duel.leave_title = title
	duel.leave_question = leave
	duel.menu_question = menu
	duel.leave_label = button
	return duel


## THE DUEL'S [DuelReport] as it stands — final from [signal duel_finished]
## on: the result from seat 0's side, the lives, the ante by owner, every
## change of owner. Nothing in this screen settles the ante (§7); the
## holder does, from this.
func report() -> DuelReport:
	return DuelReport.of(game, config)


## Emit [signal duel_closed], once.
func _report_closed() -> void:
	if _closed_reported:
		return
	_closed_reported = true
	duel_closed.emit(report())
# --- end part B (W2) ---

## Battlefield display rows, in the order the OWNER'S REFERENCE SCREENSHOT
## was measured to have them (the thirteenth pass of
## `docs/duel-screen-design.md`): lands, then the other permanents, then
## creatures — **top-down in BOTH halves, which means the board is not
## mirrored**. The opponent's creatures therefore end up at the battle
## line and the player's at the screen's bottom edge.
##
## This comment used to read *"creatures nearest the battle line, lands
## furthest"*, which is true of the opponent's half and false of the
## player's, and was the only thing in the tree claiming the board was
## mirrored (s30 does mirror it — `duel.go:1372-1436`). `docs/duel-todo.md`
## §4.2 records the evidence search that settled it: `Duel.hlp`'s
## **Territory** topic fixes which half is whose and says nothing about
## rows, the Manalink source has no territory layout in it at all, and the
## screenshot measurement is the only figure anyone has. Do not re-mirror
## this on s30's authority; it would be replacing evidence with a
## reference.
enum Row { LANDS, OTHER, CREATURES }


## THE CONTROLLER'S QUESTIONS ([PadTable], by [PadControls]' own words): the
## last one it was told, and the kind it is in the middle of.
var pad_asked_last := ""
var pad_family := ""


func pad_question() -> String:
	return PadTable.question(self)


func pad_only() -> bool:
	return PadTable.only(self)


func pad_ask(control: Control) -> int:
	return PadTable.ask(self, control)


func pad_order(answers: Array, from: Vector2) -> Array:
	return PadTable.order(self, answers, from)


## A local duel, a networked seat's table ([SgDuelView], which starts its own
## way) and a recorded one: each answers the controller ([PadTable]).
func _init() -> void:
	add_to_group(&"pad_askers")
	set_meta(&"pad_wheel", true)    # no one list to turn from anywhere ([PadScroll])


func _ready() -> void:
	set_process_input(false)   # only while the dying total counts ([method _input])
	if config == null:
		config = DuelConfig.hotseat_default()
	_build_ui()
	_fit_card_view()
	resized.connect(_fit_card_view)
	_new_game()
	# After the deal, when the seats are known ([method _debug_win_seat]).
	_build_debug_win_line()
	_sync_window_close()   # smoothness 2026-12-07, duel 6
	_arm_upright()   # campaign 2026-12-18: the upright table


# ================================================================ game glue --

## THE DUEL'S CARD ART DECODED BEFORE IT IS DEALT (review 2026-11-21). A
## card's picture was decoded on the drawing thread the first time the
## card showed — the opening hand's seven in one frame, then each new card
## as it was drawn or cast — except in the adventure, whose world warms
## its deck ([CardArtWarmer]). Now every duel hands both decks to the same
## warmer as it sets up, and the worker decodes them under the toss and
## the opening hand. Nothing waits for it: a picture it has not reached is
## decoded when asked, as before. Not headless, nor without threads
## ([method SkinWarmer.runs_here]).
func _warm_table_art() -> void:
	if game == null or not SkinWarmer.runs_here():
		return
	CardArtWarmer.warm(self, table_art_names(game, _human_seat()))


## The card names [method _warm_table_art] warms, each once and at most
## [constant CardArtWarmer.MOST]: [param first_seat]'s hand, the other
## hand, then both libraries a card each in turn — what shows first comes
## first, and a deck of many names does not crowd the other out.
static func table_art_names(for_game: MtgGame, first_seat: int) -> Array[String]:
	var out: Array[String] = []
	var seen := {}
	var seats: Array[int] = [0, 1]
	if first_seat == 1:
		seats = [1, 0]
	var piles: Array = []
	for pid in seats:
		piles.append(for_game.players[pid].hand)
	for pid in seats:
		piles.append(for_game.players[pid].library)
	var add := func(inst: CardInstance) -> void:
		var card_name := MiniCard.art_name(inst)
		if card_name != "" and not seen.has(card_name) and out.size() < CardArtWarmer.MOST:
			seen[card_name] = true
			out.append(card_name)
	for inst in piles[0]: add.call(inst)
	for inst in piles[1]: add.call(inst)
	for i in maxi(piles[2].size(), piles[3].size()):
		if i < piles[2].size(): add.call(piles[2][i])
		if i < piles[3].size(): add.call(piles[3][i])
	return out


func _new_game() -> void:
	GameAudio.apply_settings()
	# THE DECK IS SHUFFLED, AND THE ORIGINAL SAYS SO. `shuffle_for_exe`
	# (`shandalar-src/src/functions/functions.c:9121-9127`) plays
	# WAV_SHUFFLE and then runs the exe's own shuffle animation, every
	# time a library is shuffled — and the first one is the duel's own
	# opening. `Shuffle.wav` had been imported and never played.
	# WITH THE SHUFFLE SHOWN (Options, off unless chosen; [ShuffleFan]) the
	# sound waits for the row of card backs: the splash hides the table
	# until `Go!`, so both come after it ([method _run_shuffle_fan]). A
	# TEST (Test hands) has no opening and so no row: it begins with the
	# sound either way (campaign 2026-12-07, duel F3 — it began silent).
	if subgame != null or config.is_test() or not shuffle_fan_wanted():
		_play_sfx("sfx_shuffle")
	if subgame != null:
		SubgameTable.seat(self)   # a sub-battle's table: its game is dealt already
		return
	game = MtgGame.new()
	Subgame.host(game)   # this screen can show a sub-battle (Shahrazad)
	_log_details.clear()
	game.log_appended.connect(_on_log_line)
	game.state_changed.connect(_on_engine_state_changed)
	game.game_ended.connect(_on_game_over)
	game.event_occurred.connect(_on_game_event)
	game.information_revealed.connect(_on_information_revealed)
	_reveals_waiting.clear()
	# Every duel runs on a KNOWN seed, logged on the first line, so a
	# player's bug report can be replayed exactly (DuelConfig.rng_seed).
	# Without one the shuffles were unreproducible (2026-09 audit).
	var duel_seed := config.rng_seed
	if duel_seed == 0:
		duel_seed = randi() | 1     # never 0: that means "roll one"
	# THE RUNNING FILE opens its banner BEFORE setup, so the engine's
	# own first line ("Game set up: ...") is the first line under it.
	# NOT FOR A TEST (Test hands, 2026-10-19): a position tried twenty
	# times would be twenty games in the player's running log, between
	# the duels they actually played. The log window (`L`) still holds a
	# test's whole log, and its Save keeps one on request.
	_log_file = null
	if not config.is_test():
		_log_file = DuelLogFile.new()
		_log_file.begin(PackedStringArray([config.seat_name(0),
			config.seat_name(1)]), duel_seed)
	# The libraries on the seed, the printings, THE ANTE (§6.19, and the
	# adventure's named stakes), the opening's arrangements and the RULES
	# FORKS — in the order this screen always had them, now in the one
	# function the headless duel shares (part B, W2; [DuelOpening]).
	DuelOpening.prepare(game, config, duel_seed)
	# A placement and a `Don't auto tap` mark are both about THIS table
	# (§2.3b, `@MENU_SMALLCARD`): a new duel starts with neither.
	_placements.clear()
	_placements_aside.clear()   # campaign 2026-12-18: the upright places too
	_no_auto_tap.clear()
	_choose_mana.clear()
	_takeback = ManaTakeback.new()   # 2026-12-15: a new duel has no tap to take back
	_chain_held.clear()   # campaign 2026-12-02, duel F1
	_humans.clear()
	for pid in 2:
		if config.is_ai(pid):
			var ai := config.create_ai(pid)
			_ais[pid] = ai
			game.set_agent(pid, ai)
		else:
			# Human seats get the pre-selection agent so tutors ask the
			# player, not a heuristic (see HumanAgent's header).
			var human := HumanAgent.new()
			_humans[pid] = human
			game.set_agent(pid, human)
	_restore_arranged()   # whose half is whose is known now (issue #37)
	_arm_payments_by_hand()
	# THE PRE-FLIGHT (§1.3): with a human at the table the engine stops a
	# resolution to ASK rather than answering on their behalf. Off without
	# one — an AI-only duel has nobody to ask and nothing to wait for.
	game.interactive_choices = not _humans.is_empty()
	_hotseat_key = []
	_hotseat_seat = -1
	_hotseat_revealed = false
	_hotseat_response_seat = -1
	_hotseat_response_turn = []
	_hotseat_passing = false
	hidden_hands.assign([0, 1] if config.private_hotseat() else config.hidden_seats())
	if config.is_test() and config.open_hands:
		hidden_hands.clear()   # `Show both hands` (DuelConfig.open_hands)
	_reset_pacing()
	_warm_table_art()
	if config.is_test():
		_begin_test()
		return
	if MpnArchive.allowed():
		_public_archive = MpnArchive.new()
		_public_archive.failed.connect(_on_record_failed)
		# The players' own names: a private hotseat's seats read "(below)".
		var metadata := MpnArchive.metadata(game, "local", config.record_match, config.record_game,
			config.player_names)
		metadata.Format = config.deck_format
		if config.record_started != "": metadata.MatchStarted = config.record_started
		_public_archive.start(game, metadata)
	# The coin toss (the original's Toss.wav moment): who plays first.
	# Rolled on game.rng, not the global RNG, so a seeded game replays
	# its opening exactly — the leader is part of the game's stream. A
	# duel whose first player is forced (`DuelConfig.first_player`, part
	# B) tosses nothing: the seat starts.
	var winner := DuelOpening.first_seat(game, config)
	# THE OPENING HAND (docs/duel-todo.md §1.5, §6.2). Both hands are dealt
	# FIRST, then the toss winner says play or draw, then the mulligans are
	# offered — `Duel.hlp`'s own order, and why the deal is now split from
	# starting turn 1.
	game.deal_opening_hands(7)
	_set_prompt("")
	_play_music()
	if DisplayServer.get_name() == "headless":
		# Tests/CI: no animation and no dialogs — the duel just begins,
		# exactly as it did before the opening sequence existed.
		game.start_duel(DuelOpening.first_without_windows(game, config, winner))
	else:
		# HOW the toss is presented is [CoinToss]'s question, and the
		# player's — three modes behind one `ShowCoinFlips` value (§6.4).
		# WHO won is settled above and never reconsidered.
		_run_coin_toss(winner)
	_refresh()


## A TEST BEGINS IN ITS TURN (Magic Battle's `Test hands`, 2026-10-19).
## The owner: *"upon "go test" button you are instant in the turn"*. So no
## splash, no coin toss, no opening hand and no mulligan: the engine builds
## the table the position describes and enters the chosen step of the
## chosen player's turn
## ([method MtgGame.begin_from_position]); the AI's clock starts with the
## first refresh, as it does when an opening hand is settled. (No ante
## either — [method DuelConfig.for_test] never stakes one.) A refusal —
## the screen that built the position has already asked every one of them
## — is said on the bar, and the Pause window's `Quit and edit` leads back.
func _begin_test() -> void:
	_set_prompt("")
	_play_music()
	var refused := game.begin_from_position(config.position)
	_refresh()
	if refused != "":
		_report(refused)


## Strict on purpose: a seat that does not exist (`-1`, the engine's "no
## winner" / "no assigner") is NOT human, or a drawn duel would greet the
## player with the win sting and an unanswered damage request would open
## the assignment mode for nobody (2026-09-02).
func _is_human(pid: int) -> bool:
	return pid >= 0 and not _ais.has(pid)


## The log accumulates in `game.log_lines` whatever happens here; this
## keeps the [DuelLog] window current while one is open and writes every
## line to the running file ([DuelLogFile], `duel_log.txt` beside the
## game). The table itself shows no pane (complete-reimplementation
## rule: the original had none) — the viewer is a window on `L`, § THE
## DUEL LOG below.
func _on_log_line(line: String, meta: Dictionary) -> void:
	var index := game.log_lines.size() - 1 if game != null else -1
	# Raised on the computer's own thread: drawn on the main one once its
	# decision is over, at the index the line had ([ThinkGate]).
	if ThinkGate.hold(_log_line_at.bind(index, line, meta)):
		return
	_log_line_at(index, line, meta)


## The log's line [param line], number [param index], written and shown.
func _log_line_at(index: int, line: String, meta: Dictionary) -> void:
	_note_log_details(index, line, meta)
	var shown := _log_shown(index, line, meta)
	if _log_file != null:
		_log_file.write(shown[0], shown[1])
	if _duel_log != null and is_instance_valid(_duel_log):
		_duel_log.append_line(shown[0], shown[1])
	# THE LOOP LIMIT (2026-10-19, [constant MtgGame.LOOP_LIMIT]): the
	# owner's message, held on the Situation Bar as a refusal is — "You"
	# to the player whose loop it was.
	if String(meta.get("kind", "")) == "loop_limit" and game != null:
		var seat := int(meta.get("pid", -1))
		var seat_name := game.players[seat].player_name if seat >= 0 and seat < game.players.size() else ""
		_report(loop_limit_message(seat_name, _is_human(seat) and seat == _viewing_seat()))


## THE LOOP LIMIT's message (2026-10-19). The owner: *"You created and
## infinity loop - stopping at 1000 steps"* — spelled out, to the player at
## this screen; the seat's name for the computer or the other hot-seat
## player.
static func loop_limit_message(seat_name: String, yours: bool) -> String:
	return "%s created an infinite loop — stopping at %d steps." % [
		"You" if yours else seat_name, MtgGame.LOOP_LIMIT]


## THE PRIVATE LINE (2026-10-03). Some engine lines are one seat's secret
## — what a Demonic Tutor found, the cards Sylvan Library let its
## controller see — and both the log window and `duel_log.txt` printed
## every line verbatim, so the AI's find was on the player's screen and in
## the player's file. The engine marks such a line in its meta:
## `private_to`, the seat it belongs to, and `public`, the sentence
## everybody else may read ("... searches their library and finds a
## card"). This returns `[line, meta]` as the local viewer may read them:
## unchanged for a line with no `private_to` or one whose seat
## [method _sees_private_log] says is the viewer's, the public sentence
## otherwise. Both readers go through here — the running file and the
## window (line by line, and its refill in [method _open_duel_log]).
func _log_for_viewer(line: String, meta: Dictionary) -> Array:
	if not meta.has("private_to") or _sees_private_log(int(meta["private_to"])):
		return [line, meta]
	var shown := meta.duplicate()
	# The window inks the first mention of `card` in the text; a redacted
	# line has nothing of the secret card's to mention.
	shown["card"] = ""
	shown["colors"] = 0
	return [String(meta.get("public", "(hidden)")), shown]


# --- the polish pass 2026-10-28 (P3): targets and X in the log ---
## A CAST'S OR AN ACTIVATION'S TARGETS AND X, kept by the line's index the
## moment it lands. The engine logs a cast as the last thing
## [method MtgGame.cast_spell] does and an activation the moment it is on
## the stack, so the chain object the sentence was written for is the TOP
## of the chain then — the one whose own description IS the sentence
## (checked, never assumed: a line that does not match notes nothing).
## Kept whatever the switch says, so turning it on mid-duel names the
## lines already written too.
func _note_log_details(index: int, line: String, meta: Dictionary) -> void:
	if index < 0 or game == null or game.stack.is_empty():
		return
	var kind := String(meta.get("kind", ""))
	if kind != "cast" and kind != "activate":
		return
	var top: Variant = game.stack.back()
	if not (top is StackItem) or (top as StackItem).description != line:
		return
	var said := DuelLogText.details(game, top)
	if not said.is_empty():
		_log_details[index] = said


## [method _log_for_viewer], then the targets and X when the switch is on
## — never on a line the viewer reads redacted (its public sentence names
## no card, and its targets would).
func _log_shown(index: int, line: String, meta: Dictionary) -> Array:
	var shown := _log_for_viewer(line, meta)
	if DuelScreenOptions.log_targets() and _log_details.has(index) \
			and not meta.has("private_to"):
		shown[0] = DuelLogText.with_details(String(shown[0]), String(_log_details[index]))
	return shown


## What the chain shows for [param item] on its band and its card: the
## object's own description, and its targets and X as the log names them
## — a trigger's description carries its targets already.
func _chain_words(item: StackItem) -> String:
	if not DuelScreenOptions.log_targets() or item.kind == Mtg.StackKind.TRIGGER:
		return item.description
	return DuelLogText.with_details(item.description, DuelLogText.details(game, item))
# --- end the polish pass (P3): targets and X ---


## May the local viewer read [param seat]'s private log lines? The same
## reading as the hands: a seat whose hand this table hides (the AI's,
## against the computer) keeps its secrets too, and a spectator — the AI
## Demo, both hands open — reads both. A PRIVATE HOTSEAT reads neither:
## one window and one file serve both players there, and either may be the
## one looking.
func _sees_private_log(seat: int) -> bool:
	if config.private_hotseat():
		return false
	if seat not in [0, 1]:
		# Both seats' secrets in one line (MtgGame.FACE_DOWN_NOBODY, a
		# line naming each side's face-down creature): whole only where
		# every hand is open — the AI Demo (2026-10-03).
		return hidden_hands.is_empty()
	return not hidden_hands.has(seat)


## THE DUEL'S LAST WORD. `@DIALOG_SHANDALARENDDUEL` (UIStrings.txt:514)
## is three lines and no more — "%s won", "You won!", "The duel is a
## draw" — and the original announces them in the End of Duel window,
## whose ground (Winbk_Endduel, blue and gold rings) is the only one in
## the set with a SUNKEN bevel: the duel's verdict is carved in, not
## raised. The Situation Bar carries the same words behind it.
func _on_game_over(winner_id: int) -> void:
	if ThinkGate.hold(_on_game_over.bind(winner_id)):
		return
	# A flip that ended the duel: the verdict waits for its coin to land.
	if _table_notices != null and _table_notices.hold_call(_on_game_over.bind(winner_id)):
		return
	# The window's close is the game's own again (smoothness 2026-12-07,
	# duel 6): a duel over is finished and saved by the close, as before.
	_claim_window_close(false)
	# f-minihelp: the duel's end is what the player sees next — a mini help
	# still up (the other seat conceded at an SGManalink table) closes.
	if mini_help_open():
		_mini_help.dismiss()
	# A held duel's `Quit ...?` is a question about a duel still running:
	# the verdict answers it (review 2026-10-21, ui-1).
	_cancel_leave()
	# AND SO IS EVERYTHING ELSE IN HAND WHEN THE DUEL ENDED (hunt of
	# 2026-10-21). A question held for this seat (Pause → Concede under
	# it) stayed up and live — drawn over the End of Duel window, its keys
	# taking Return and Esc from it, a click on a line resolving the held
	# spell on a finished duel; an aim in progress kept its crosshair over
	# the verdict; the Concede question waited for a Yes the engine refuses.
	_close_choice_overlay()
	if mode != Mode.NORMAL or _pending_card != null:
		_clear_pending()
	_cancel_concede()
	# A Try out window too (the bug campaign of 2026-12-16, hduel-2): it
	# stood under the End of Duel window, its `Put` refused on a duel over.
	if _try_out != null:
		_try_out.close_window()
	if subgame != null:
		# A SUB-BATTLE'S END IS NO DUEL'S END: no verdict window, no sting,
		# no duel_finished — the main table comes back ([SubgameTable]).
		SubgameTable.ended(self, winner_id)
		return
	# `@DIALOG_SHANDALARENDDUEL` has THREE lines, and the third one is the
	# draw — which this used to fall through to `game.players[-1]` and
	# announce as a win for seat 2 (found 2026-09-01 while building the
	# match record, which counts draws and so had to be told about them).
	var verdict := "The duel is a draw"
	if winner_id >= 0:
		verdict = "You won!" if _is_human(winner_id) \
			else "%s won" % game.players[winner_id].player_name
		if config.private_hotseat():
			verdict = "%s won!" % DuelConfig.seat_label(winner_id)
	# THE OWNER HEARS OF IT NOW, but the duel keeps its last word: the
	# window below is built only after the countdown, and [MatchScreen]
	# reads [method result_dialog_open] the moment this signal lands.
	# Emitting with nothing yet pending let the match's window open over
	# a verdict that had not appeared, and its OK free this screen while
	# `_on_game_over` still sat on the countdown timer (2026-09-02).
	_result_pending = true
	# The players' records (2026-12-18): each seat linked to a player
	# counts this verdict from its own side ([DuelRecordBook]).
	DuelRecordBook.duel_ended(self, winner_id)
	duel_finished.emit(winner_id)
	_set_prompt(verdict)
	_pass_button.disabled = true
	if _audio != null:
		_audio.stop_music()
	# The original has exactly two stings here — Shell_WinDuel.wav and
	# Shell_LoseDuel.wav (`windows.c:1229-1230`) — and no third for the
	# draw, so a draw ends in silence rather than in either. Both stings
	# are addressed to the PLAYER — "you won", "you lost" — so a duel with
	# no human seat (the title screen's demo, `DuelConfig.demo_default`)
	# has nobody to congratulate or console and used to play the LOSE
	# sting whichever AI won (2026-09-06).
	if winner_id >= 0 and (_is_human(winner_id) or _is_human(1 - winner_id)):
		_play_sfx("sfx_win" if _is_human(winner_id) else "sfx_lose")
	if DisplayServer.get_name() == "headless":
		_result_pending = false
		_report_closed()   # part B: no window to wait on, the holder may go
		return          # tests/CI: the prompt line is the whole result
	# THE DYING TOTAL COUNTS DOWN (§2.7), and the End of Duel window waits
	# for it. Nothing else about the verdict is deferred — the bar already
	# says who won, the music has stopped, Done is dead.
	await _run_death_countdown()
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_show_result_window(verdict)


## THE END OF DUEL WINDOW, and the one way out of a finished duel. The
## 2026-09-07 playtest: *"when you win a match and after win window, the
## music stops and you are stuck on playfield"* — a table with the verdict
## on the bar, Done dead, the music gone, and no window to answer. No
## scripted route reproduced it (free play, a match, the gauntlet, real
## clicks, AI-vs-AI endings), so the tail of [method _on_game_over] was
## hardened instead, at every joint that could have failed:
##   * the countdown waits on the tree's clock, not a node-bound tween
##     ([method _run_death_countdown]);
##   * the window gets its OK and goes into the tree BEFORE the lines are
##     written into it, so a line that fails (a name, a next draw) cannot
##     take the button with it;
##   * [method result_dialog_open] does not count a window that was freed
##     under it, and [signal result_closed] tells the owner outright;
##   * Return, Space and Esc answer the window ([method _answer_result]),
##     so the way out never depends on one button taking one click.
func _show_result_window(verdict: String) -> void:
	if _over_dialog != null and is_instance_valid(_over_dialog):
		_over_dialog.queue_free()
	_over_dialog = OriginalDialog.create(verdict, Vector2(272, 300),
		"panel_end_duel")
	# "OK" is one of the three buttons the 1997 game owns (@DIALOGBUTTONS).
	# A TEST'S END offers the try again beside it (Test hands, 2026-10-19):
	# the combo went off or it did not, and the next thing a tester does is
	# run it once more — OK goes back to the Test hands screen.
	var export_button: Button
	if config.is_test():
		_over_dialog.add_button(RESTART_TEST).pressed.connect(restart_test)
	elif mpn_available():
		# One footer: matching buttons, export left and confirmation right.
		# The expanding gap keeps the two actions clearly separated.
		export_button = OriginalDialog.button("Export MPN")
		export_button.name = "ExportMPN"
		export_button.focus_mode = Control.FOCUS_ALL
		export_button.tooltip_text = "Save this duel's public game record (.mpn)."
		export_button.pressed.connect(export_mpn)
		_over_dialog._buttons.add_child(export_button)
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_over_dialog._buttons.add_child(gap)
	var ok_button := _over_dialog.add_button("OK")
	ok_button.pressed.connect(_on_game_over_dismissed)
	add_child(_over_dialog)
	# Measured in the tree, in the font the window wears there: measured
	# before, "Export MPN" came out 100 wide and grew to 104 beside a
	# 100-wide OK where the fallback font is not the theme's (CI, 0.50.44).
	if export_button != null:
		var button_size := export_button.get_combined_minimum_size().max(ok_button.get_combined_minimum_size())
		export_button.custom_minimum_size = button_size
		ok_button.custom_minimum_size = button_size
	if not config.is_test(): ok_button.grab_focus()
	# EVERY LINE FOLDS AT THE WINDOW'S EDGE and the window grows to hold
	# the rows. A gauntlet opponent is named after its deck, and a deck
	# title can run to seventy characters; the 2026-09-27 playtest: *"in
	# the gauntlet with long named decks the text can overflow the you won
	# window"* — the name, its life and its next draw all walked out of a
	# 272px window that could not fold a line.
	_over_dialog.body().add_child(OriginalDialog.wrapped(
		"%s  %d life" % [game.players[0].player_name, game.players[0].life], 14))
	_over_dialog.body().add_child(OriginalDialog.wrapped(
		"%s  %d life" % [game.players[1].player_name, game.players[1].life], 14))
	for row in next_draw_rows():   # 2026-12-18 D4: the next draws as pictures
		_over_dialog.body().add_child(row)
	for line in ink_award_lines():   # Arcane Ink (campaign 2026-12-20, iui)
		_over_dialog.body().add_child(OriginalDialog.wrapped(line, 14))
	_over_dialog.fit_height()


## [QoL] ARCANE INK'S LINE ON THE END OF DUEL WINDOW (campaign 2026-12-20,
## iui): for each person's seat that is a player, the ink THIS duel earned
## them ([method ArcaneInk.last_award]) — "Alice: +6 red ink, +4 green ink",
## "(you have played this matchup a lot)" after an award the matchup's
## repetition cut down, "Alice: a concession earns no ink". Said only for a
## duel this screen counted ([constant DuelRecordBook.COUNTED_META]) and
## only for the award of this very duel: its time is the time of the
## player's newest duel in the record book, that row this duel's recording.
## After an award, what the player's wells pay for by now ([method
## ArcaneInk.affords]): "Alice has enough ink for a booster."
## Nothing with the players switched off, for a guest, in the adventure or
## at a LAN table (neither earns).
func ink_award_lines() -> Array[String]:
	var out: Array[String] = []
	if config == null or not has_meta(DuelRecordBook.COUNTED_META) or not PlayerProfiles.enabled(): return out
	var rec := _public_archive.path.get_file() if _public_archive != null else ""
	for pid in 2:
		if config.is_ai(pid): continue
		var player := PlayerProfiles.by_name(String(config.player_names[pid]))
		if player.is_empty(): continue
		var id := String(player["id"])
		var last: Array = DuelRecordBook.book_of(id).get("last", [])
		if last.is_empty() or not last[0] is Dictionary: continue
		var newest: Dictionary = last[0]
		if rec != "" and String(newest.get("rec", "")) != rec: continue
		var award := ArcaneInk.last_award(id)
		if String(award["at"]) == "" or String(award["at"]) != String(newest.get("at", "")): continue
		var who := String(player["name"])
		if String(award["reason"]) == "conceded":
			out.append("%s: a concession earns no ink" % who)
			continue
		if String(award["reason"]) != "": continue
		var parts := PackedStringArray()
		for color in ArcaneInk.COLORS:
			var amount := int((award["ink"] as Dictionary).get(color, 0))
			if amount > 0: parts.append("+%d %s ink" % [amount, String(PlayerProfiles.EMBLEM_WORDS[color])])
		if parts.is_empty(): continue
		var said := "%s: %s" % [who, ", ".join(parts)]
		if bool(award["declined"]): said += " (you have played this matchup a lot)"
		out.append(said)
		# What the wells pay for now (the owner, 2026-12-22).
		match ArcaneInk.affords(id):
			ArcaneInk.AFFORDS_BOOSTER: out.append("%s has enough ink for a booster." % who)
			ArcaneInk.AFFORDS_CARD: out.append("%s has enough ink to reveal a card." % who)
	return out


func mpn_available() -> bool:
	return _public_archive != null and FileAccess.file_exists(_public_archive.path)


func export_mpn() -> void:
	if mpn_available():
		MpnFiles.export_bytes(self, FileAccess.get_file_as_bytes(_public_archive.path), _public_archive.path.get_file())


## How long the losing numeral takes to fall, and how long it is held at
## the final number before the End of Duel window opens. Both are s30's
## (`duel.go:65-66`: `lossLifeAnimationDuration = 900ms`,
## `lossLifeHoldDuration = 500ms`), which refuses to leave the duel until
## the count is finished (`duel.go:1227-1229`).
const LOSS_COUNT_SECONDS := 0.9
const LOSS_HOLD_SECONDS := 0.5

## Life as of the last repaint, per seat — see the note in [method _refresh].
var _last_life: Array[int] = [0, 0]

## Seats whose numeral is mid-count, mapped to the value being shown.
## Absent = show the engine's number.
var _life_countdown: Dictionary = {}


## The number on a life register: the engine's, or the falling one while a
## death is being counted out (§2.7).
func _shown_life(pid: int) -> int:
	if _life_countdown.has(pid):
		return int(roundf(_life_countdown[pid]))
	return game.players[pid].life


## Count the dead player's total down from where it was to where it ended,
## then hold. Returns at once when nobody died of damage — a duel lost to
## an empty library or to poison has no number to fall, and s30 gates the
## same way (`startLossAnimationFromMessage` only starts a counter for a
## seat whose life is at or below zero).
##
## `start` is idempotent in s30 and so is this: a seat already counting is
## left alone, which matters because game_ended can arrive while an earlier
## repaint is still in flight.
func _run_death_countdown() -> void:
	var dying: Array[int] = []
	for pid in 2:
		if game.players[pid].life <= 0 and _last_life[pid] > game.players[pid].life \
				and not _life_countdown.has(pid) and not _lich_register_up(pid):
			dying.append(pid)   # a Lich Register shows no life total to fall
	if dying.is_empty():
		return
	var tween := create_tween().set_parallel(true)
	for pid in dying:
		_life_countdown[pid] = float(_last_life[pid])
		tween.tween_method(_set_counted_life.bind(pid),
			float(_last_life[pid]), float(game.players[pid].life),
			LOSS_COUNT_SECONDS)
	# THE WAIT IS THE TREE'S CLOCK, NOT THE TWEEN'S. A tween made by
	# `create_tween` is bound to this node and runs only while the node
	# does — and a tween that never runs out never emits `finished`,
	# which would hold this await, and the End of Duel window behind it,
	# for ever (see [method _show_result_window]). A SceneTreeTimer
	# counts whatever this node is doing, paused included; the tween is
	# the picture, the timer is the wait.
	#
	# A PRESS ENDS IT (campaign 2026-11-26): the count and its hold kept
	# the End of Duel window back 1.4 s after every duel lost to damage,
	# and no key or click did anything until then. So the wait is the
	# wall clock read once a frame — the tree's own signal, which a held
	# node does not stop either — and a click, a touch or one of the
	# window's keys ends it at once ([method _input], [method _answer_result]).
	var tree := get_tree()
	var until := Time.get_ticks_msec() + int((LOSS_COUNT_SECONDS + LOSS_HOLD_SECONDS) * 1000.0)
	_death_count_hurried = false
	_death_counting = true
	set_process_input(true)
	while Time.get_ticks_msec() < until and not _death_count_hurried:
		await tree.process_frame
		if not is_instance_valid(self):
			return
	_death_counting = false
	set_process_input(false)
	if tween.is_valid():
		tween.kill()
	_life_countdown.clear()


## Is the dying total counting down now, and has a press ended it?
var _death_counting := false
var _death_count_hurried := false


## A click or a touch while the dying total counts ends the count. Asked
## for only during the count ([method _run_death_countdown]).
func _input(event: InputEvent) -> void:
	if not _death_counting:
		return
	if _finger_during_count(event):
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventScreenTouch and event.pressed):
		_death_count_hurried = true


## ONE TAP, ONE THING (the robustness campaign of 2026-12-16, rduel-3).
## With the touch layer active ([TouchControls]) a finger is the layer's,
## which clicks on the lift: a tap that hurried the count clicked again on
## the lift, by then on the End of Duel window opened under the finger — its
## OK pressed before the verdict was read. So the raw touch that hurries the
## count is taken here (the layer starts no tap and clicks nothing), and
## Godot's mouse copy of it is left to the layer. True when [param event]
## was a finger's, dealt with.
func _finger_during_count(event: InputEvent) -> bool:
	if not ManaBurnWindow.touch_layer_owns(self, event):
		return false
	if event is InputEventScreenTouch and event.pressed:
		_death_count_hurried = true
		get_viewport().set_input_as_handled()
	return true


## One frame of the count. Writes the numeral directly rather than calling
## [method _refresh]: this fires every frame for 900ms and a full rebuild
## of both boards per frame is not what the animation is for.
func _set_counted_life(value: float, pid: int) -> void:
	_life_countdown[pid] = value
	if _life_buttons.size() == 2 and _life_buttons[pid] != null \
			and not _face_shown(pid):
		_life_buttons[pid].text = str(int(roundf(value)))


## THE CARDS NOBODY GOT TO DRAW — `@DIALOG_ENDDUEL` (`UIStrings.txt:527`),
## two strings and no more: `%s next draw:` and `Your next draw:`.
##
## `Duel.hlp`, **Dueling Options**, on the switch that governs them:
## *"**See Next Draws** has no effect during the duel. Rather, this
## controls whether, at the end of a duel, you get to see the next cards
## you and your opponent would have drawn. Toggle this option off if you
## don't want to see the next cards."*
##
## `Your next draw:` for a seat the player is sitting in, `%s next draw:`
## for the other, filled with that seat's name — the same you/them split
## `@DIALOG_VIEWANTES` and `@CUECARD_OTHER` use. A seat whose library is
## empty has no next draw and gets no line: it drew itself to death and
## the End of Duel window has just said so.
##
## One entry per seat, and THE CARD IS ON ITS OWN ROW under its caption:
## the original's two strings are captions over a picture of the card,
## and `Your next draw:  The Tabernacle at Pendrell Vale` is wider than
## the window the picture sat in (2026-09-27).
func next_draw_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if not DuelOptions.toggle("SeeNextDrawsAtEndOfDuel"):
		return lines
	for pid in 2:
		var library: Array = game.players[pid].library
		if library.is_empty():
			continue
		# Two seats at the one screen are both "you" (hunt of 2026-10-21):
		# the hotseat window read "Your next draw:" twice over two cards.
		var head := "Your next draw:" if _is_human(pid) and not _is_human(1 - pid) \
			else "%s next draw:" % _seat_word(pid)
		lines.append("%s\n%s" % [head, library[-1].data.card_name])
	return lines


## THE NEXT DRAWS AS PICTURES (campaign 2026-12-18, oduel D4; the owner's
## pick, "A small cards"). 1997's window drew each seat's next draw as a
## card under its caption (magic.exe `post_duel_draws_dialog_proc`,
## 0x0049d9b4: `DrawFullCard` into one rectangle a seat; pointing at a card
## showed it in the Showcase). Here they are the table's own small card
## ([MiniCard] at [constant NEXT_DRAW_SCALE]) side by side under the
## captions [method next_draw_lines] words — the player's first, the cards
## along one bottom line whatever a caption folds to. The captions are
## 1997's: `%s next draw:` takes the name as it is, no possessive (the
## program fills it from `copy_opponent_name_prefix`, 0x00449bef, which
## adds nothing). Pointing at a card shows it in the Showcase; a card no
## seat may see (a LAN seat's library is face-down stand-ins) shows its
## back and stays face down. One row, [constant NEXT_DRAWS_NAME]; none
## while the switch is off or both libraries are empty.
const NEXT_DRAWS_NAME := "NextDraws"
const NEXT_DRAW_SCALE := 0.85


func next_draw_rows() -> Array[Control]:
	var out: Array[Control] = []
	var lines := next_draw_lines()
	if lines.is_empty():
		return out
	var row := HBoxContainer.new()
	row.name = NEXT_DRAWS_NAME
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var at := 0
	for pid in 2:
		var library: Array = game.players[pid].library
		if library.is_empty() or at >= lines.size():
			continue
		var inst: CardInstance = library[-1]
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_END
		column.add_theme_constant_override("separation", 4)
		var caption := OriginalDialog.wrapped(lines[at].get_slice("\n", 0), 14)
		caption.custom_minimum_size.x = MiniCard.SIZE.x * NEXT_DRAW_SCALE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		var holder := Control.new()
		holder.custom_minimum_size = MiniCard.SIZE * NEXT_DRAW_SCALE
		holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var card := MiniCard.new(inst, game)
		card.face_down = inst.face_down
		card.scale = Vector2.ONE * NEXT_DRAW_SCALE
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_entered.connect(func() -> void:
			if _card_preview == null:
				return
			if card.face_down:
				_card_preview.hover_back(inst)
			else:
				_card_preview.hover_card(inst))
		card.mouse_exited.connect(func() -> void:
			if _card_preview != null:
				_card_preview.hover_ended())
		holder.add_child(card)
		column.add_child(holder)
		row.add_child(column)
		at += 1
	out.append(row)
	return out


## Is the End of Duel window still up? Read by [MatchScreen], which must
## let the duel have its last word before the match's own window opens.
func result_dialog_open() -> bool:
	return _result_pending \
		or (_over_dialog != null and is_instance_valid(_over_dialog))


## Is the End of Duel window itself up (not merely pending)?
func result_window_up() -> bool:
	return _over_dialog != null and is_instance_valid(_over_dialog) \
		and not _over_dialog.is_queued_for_deletion()


## Return, Space and Esc under the End of Duel window: its OK. `Duel.hlp`
## on the Situation Bar — *"if there is only one button, pressing this is
## the same as clicking that button"* — and the window has one.
func _answer_result() -> void:
	if result_window_up():
		_on_game_over_dismissed()
	elif _death_counting:
		_death_count_hurried = true   # the count ends and the window comes


## Do Return, Space and Esc (the pad's A and B) go to the End of Duel
## window's OK ([method _answer_result])? Not while a question stands over
## it (robustness campaign 2026-12-07, RD-5): Pause → `Return to main menu`
## or `Exit duel` asks over the verdict, and Esc — that question's Cancel
## everywhere else — pressed the OK beneath it, the duel taken away with
## the question still drawn. The question answers its own keys then.
func _verdict_answers() -> bool:
	return (result_window_up() or _death_counting) and not _question_holds_duel()


func _on_game_over_dismissed() -> void:
	if _over_dialog != null and is_instance_valid(_over_dialog):
		_over_dialog.dismiss()
	_over_dialog = null
	_result_pending = false
	result_closed.emit()
	_report_closed()   # part B: the holder's cue to take the duel away
	# FREE PLAY ENDS AT THE TITLE. The setup screen hands the tree straight
	# to this scene for a free-play duel, and until 2026-09-02 nothing
	# ever handed it back: OK dismissed the window and left a dead table
	# whose only exit was Exit. A duel an OWNER holds — [MatchScreen], the
	# soak, a test — is not the scene, and is the owner's to drop
	# (MatchScreen._leave does the same for the match).
	if config.is_test():
		# A TEST ENDS AT ITS BENCH, not at the title: the position is the
		# thing being worked on (Test hands, 2026-10-19).
		edit_test()
		return
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://game/main.tscn")


# ------------------------------------------------- 1997 sound & coin toss --

## Play one 1997 cue by manifest key ([DuelAudio.play] does the work).
## A key with no imported sample behind it is silence, not an error.
func _play_sfx(key: String) -> void:
	if _audio != null:
		_audio.play(key)


## Stop the sound [param key] where it plays (a row of the shuffle hurried).
func _stop_sfx(key: String) -> void:
	if _audio != null:
		_audio.stop(key)


## The duel's tune. The original has exactly ONE — `Dueltune.wav`, which
## `Shandalar.exe`'s resource list names as `x:sound\dueltune.wav` beside
## the twenty `LocMus` location tracks the ADVENTURE and the deck builder
## use (`src/deck/deckdll.cpp:2047`). A duel has one bed and it loops.
func _play_music() -> void:
	# Whatever route led to this table, the shell's bed stops at it —
	# `Go!` already stopped it, the Gauntlet's own bed did; this catches
	# the rest (`game/shell_music.gd`). FOUND THROUGH THE TREE, not
	# named: a `-s` tool that depends on this script (the soak) is
	# compiled before the autoload globals exist, and `ShellMusic.stop()`
	# here was "Identifier not found" for the whole chain — the soak
	# never started a duel (2026-09-07; CONTRIBUTING, gotchas).
	var shell := get_node_or_null(^"/root/ShellMusic")
	if shell != null:
		shell.stop()
	if _audio != null:
		_audio.play_music("music_duel")


# ------------------------------------------------------------------ sound --
#
# THE CUE TABLE LIVES IN `duel_audio.gd`. It moved out of this file on
# 2026-09-02 with the rest of the sound layer, because the map from a
# GameEvent to a 1997 WAV is a pure function that deserves testing without
# a screen, and because the voice pool it feeds is a mechanism with rules
# of its own. [DuelAudio]'s class doc carries the whole provenance —
# `defs.h:2179`, the call sites, and the three timing corrections.
#
# What stays here is the one event whose consequence is not a sound: a
# draw also fills the Showcase.


## Engine events → the original's sound vocabulary ([DuelAudio.cue_for]),
## plus the Showcase's own rule about a drawn card.
func _on_game_event(event: GameEvent) -> void:
	if ThinkGate.hold(_on_game_event.bind(event)):
		return
	# A card's coin, a mana burn — and anything told while a coin has yet
	# to land, which waits for it ([method DuelTableNotices.take_event]).
	if _table_notices != null and _table_notices.take_event(event, _on_game_event.bind(event)):
		return
	if _audio != null:
		_audio.on_event(event)
	if event.type != Mtg.EventType.CARD_DRAWN:
		return
	# THE SHOWCASE FILLS ITSELF ON A DRAW (§2.14). `Duel.hlp`, topic
	# **Showcase**: *"Whenever the mouse cursor pauses long enough over a
	# card in play, in a visible hand, or even in a graveyard, that card is
	# displayed here. Cards drawn into your hand are displayed when you
	# draw them."* The second sentence is a rule of its own — the only time
	# the original fills the Showcase without being asked — and it is the
	# 1997 answer to the same question §2.14 asks of s30.
	# Only for a seat we can see the hand of; the opponent's draw would
	# otherwise flash their card at us.
	# `turn_number` gates the OPENING DEAL out: it is 0 until start_duel,
	# so the seven (and every mulligan redraw, which also happens before
	# turn 1) leave the Showcase on its card back. Seven cards cannot be
	# shown one at a time anyway, and the opening window is over them while
	# they are dealt.
	# Visibility, not pilot type: only an explicitly revealed hotseat
	# hand may preview its draw. New-turn draws stay masked until reveal.
	var drawn = event.data.get("instance")
	var drawer := int(event.data["player"])
	if drawn != null and game.turn_number >= 1 \
			and _may_see_hand(drawer) \
			and _card_preview != null:
		_card_preview.show_card(drawn)


## THE OPENING TOSS. [CoinToss] owns the whole presentation — the 1997
## movie, our recreation, or the instant result — and its class doc
## carries the provenance (the 1997 coin was a pre-rendered AVI, which is
## why no coin art exists to import). What stays here is the only part
## the duel screen cares about: the toss BLOCKS the AI scheduler until it
## and the opening hand are over.
##
## Deliberately not awaited by `_new_game`: this is the duel's opening
## cut and the screen keeps building behind it.
func _run_coin_toss(first: int) -> void:
	if DisplayServer.get_name() == "headless":
		return   # tests/CI: no animation delay, the game just begins
	_toss_active = true
	# THE SPLASH COMES FIRST — who is playing whom, with what — exactly
	# where the 1997 game puts it, between "Go" and the coin. It blocks
	# under the same `_toss_active` flag as the toss, so nothing on the
	# table answers while it is up.
	await _run_intro()
	if not is_inside_tree():
		return           # `Reconfigure duel` took us back to the setup
	await _await_unpaused()   # c12 h4-8: no coin under the Pause window
	if not is_inside_tree():
		return
	# THE SHUFFLE, SEEN (Options, off unless chosen): the libraries lay
	# their rows of card backs out and gather them, with the sound, on
	# the table the splash has just uncovered — then the coin.
	await _shuffle_before_toss()
	if not is_inside_tree():
		return
	# NO COIN WHEN THE START IS FORCED (part B, W2; `DuelConfig.first_player`):
	# 1997 tossed only for a random start (`run_duel_coin_flip_dialogs`), so
	# a creature's First Strike or the adventurer's first-move gift goes
	# straight from the splash to the opening window.
	if config.first_player not in [0, 1]:
		_play_sfx("sfx_toss")
		var toss := CoinToss.new()
		toss.z_index = 250
		if _audio != null:
			toss.video_skipped.connect(_audio.stop.bind("sfx_toss"))
		add_child(toss)
		_toss_overlay = toss
		await toss.run(config, first, _is_human(first), _human_seat())
		if is_instance_valid(toss):
			toss.queue_free()
		_toss_overlay = null
	# LEFT ON THE WAY (hunt of 2026-10-21): Pause → `Exit duel` or `Return
	# to main menu` over the toss or the opening window changes the scene,
	# which takes this screen out of the tree at once and frees it at the
	# frame's end. The opening went on to start the duel, and the refresh
	# below asked a tree that was no longer there for the AI's timer.
	if not is_inside_tree():
		return
	await _await_unpaused()   # c12 h4-8: nor the opening window
	if not is_inside_tree():
		return
	# THE OPENING HAND (§1.5): play or draw, then the mulligans, and only
	# then turn 1. The AI scheduler stays blocked until it is over.
	await _run_opening_hand(first)
	if not is_inside_tree():
		return
	_toss_active = false
	_refresh()   # releases the AI scheduler


## Whether the opening shuffle is shown ([ShuffleFan]): the player's
## choice ([method DuelOptions.shuffle_animation]), and a window to show it
## in — never headless, where the opening runs without its pictures.
func shuffle_fan_wanted() -> bool:
	return DuelOptions.shuffle_animation() and DisplayServer.get_name() != "headless"


## THE OPENING SHUFFLE, SEEN ([ShuffleFan]): `Shuffle.wav` and a row of
## card backs out of each library and back, about a second, over the
## table, which takes no input (the toss's `_toss_active` holds it); a
## press ends the row, and its sound (duel 5, [method ShuffleFan.hurry]).
## A library not drawn yet lays nothing; the sound plays all the same.
func _run_shuffle_fan() -> void:
	_play_sfx("sfx_shuffle")
	if game == null or _deck_stacks.size() != 2:
		return
	var counts: Array = []
	for pid in 2:
		counts.append(game.players[pid].library.size() if pid < game.players.size() else 0)
	var piles := ShuffleFan.piles_of(_deck_stacks, counts)
	if piles.is_empty():
		return
	var fan := ShuffleFan.new()
	# A press ends the row, and its sound with it, as the coin's does
	# (smoothness 2026-12-07, duel 5).
	fan.hurried.connect(_stop_sfx.bind("sfx_shuffle"))
	add_child(fan)
	# Held by the Pause window like the toss (campaign 2026-12-07, duel F1);
	# from its first frame when the window is up already.
	_fan_overlay = fan
	if is_paused():
		fan.process_mode = Node.PROCESS_MODE_DISABLED
	await fan.run(piles, GameSkin.texture("card_back"))
	_fan_overlay = null


## THE SHUFFLE, SEEN, BEFORE THE COIN ([method _run_shuffle_fan]; Options,
## off unless chosen; never for a sub-battle), and then the coin waits for a
## Pause window opened over the row: the row ran out under the window and
## the toss played behind it — the c12 h4-8 bug again (campaign 2026-12-07,
## duel F1). Returns at once when the row is not wanted. A LAN table's
## opening runs it too ([SgDuelView]).
func _shuffle_before_toss() -> void:
	if not shuffle_fan_wanted() or subgame != null:
		return
	await _run_shuffle_fan()
	if not is_inside_tree():
		return
	await _await_unpaused()


## THE PRE-DUEL SPLASH. Returns when the player has seen it: `Go!`, five
## seconds, or `Reconfigure duel`, which leaves for the setup screen and
## never comes back (the caller checks `is_inside_tree`).
##
## A HELD DUEL'S SPLASH (review 2026-10-21, ui-1; [member leave_question])
## names its left button by the holder's word and only ASKS: the five
## seconds stop — the player has touched it — and the splash waits for
## `Go!` under the question; a `Cancel` leaves it waiting, a yes is the
## holder's ([signal leave_confirmed]), which takes this screen away.
func _run_intro() -> void:
	var intro := DuelIntro.new()
	intro.z_index = 260
	# IN THE TREE FIRST, then built: `build` grabs focus for `Go!`, and a
	# node outside the tree cannot take focus — every soak duel printed
	# `Condition "!is_inside_tree()" is true` until this order was fixed.
	add_child(intro)
	if leave_label != "":
		intro.build(config, leave_label)
	else:
		intro.build(config)
	_intro_overlay = intro
	var leaving := [false]
	if leave_question != "":
		intro.reconfigure_pressed.connect(func() -> void:
			intro.set_process(false)
			_ask_to_leave())
		await intro.go_pressed
		_cancel_leave()    # `Go!` with the question still up answers it no
	else:
		intro.reconfigure_pressed.connect(func() -> void:
			leaving[0] = true)
		await _first_of(intro.go_pressed, intro.reconfigure_pressed)
	if is_instance_valid(intro):
		intro.queue_free()
	_intro_overlay = null
	if leaving[0]:
		get_tree().change_scene_to_file("res://game/setup_screen.tscn")


## Whichever of the two signals fires first.
func _first_of(a: Signal, b: Signal) -> void:
	var done := [false]
	var finish := func() -> void: done[0] = true
	a.connect(finish, CONNECT_ONE_SHOT)
	b.connect(finish, CONNECT_ONE_SHOT)
	# Out of the tree there is no frame to wait on (Pause → `Exit duel`
	# over the splash; hunt of 2026-10-21): the wait ends with the screen.
	while not done[0] and is_inside_tree():
		await get_tree().process_frame


## Play-or-draw and the mulligans, in the original's own words — see
## OpeningHand, which owns every string and the order of events.
##
## THE SCREEN'S OWN HAND WINDOWS ARE OUT OF SIGHT for the duration. The
## opening window is centred and carries the deciding seat's hand itself
## (`OpeningWindow.show_hand`); the fan below it, or the stack-style
## window peeking out beside it from its remembered corner, would show
## the same seven cards a second time. For one build they were LIFTED
## over it instead (`OPENING_HAND_Z`, 210), when the window hung from the
## top edge to leave them room — gone with the owner's ruling of
## 2026-09-08 that the window sits at the centre with the hand inside it.
## Hidden as `visible`, not faded: an invisible fan would still answer
## the pointer with a preview. `[QoL]`.
func _run_opening_hand(winner: int) -> void:
	var opening := OpeningHand.new()
	DuelOpening.configure(opening, config)   # part B: a forced start, 1997's coin
	opening.announced.connect(_set_prompt)
	opening.deck_readable = _deck_readable   # issue #59
	opening.deck_asked.connect(_open_deck)
	add_child(opening)
	var hidden: Array[Control] = []
	for pid in 2:
		if not _is_human(pid):
			continue
		var row: Control = _hand_rows[1 - pid]
		if row != null and row.visible:
			hidden.append(row)
			row.visible = false
	await opening.run(game, winner, _is_human, config.panel_colors, config.private_hotseat())
	for row in hidden:
		if is_instance_valid(row):
			row.visible = true
	opening.queue_free()


## Show an engine result: refusals verbatim (they FLASH for a moment,
## s30's warningMsg, then the status message returns), success clears.
##
## THE REFUSAL IS RED (§3.10). s30 paints `warningMsg` in
## `RGBA{255,100,100}` and every other bar state white
## (`duel.go:3145-3168`); ours wrote the refusal in the bar's own pale
## stone, so "not enough mana for Lightning Bolt" and "Main phase (before
## combat): cast spells" arrived in the same voice and the player had to
## READ the bar to notice they had been refused. Rules refusals are the
## one thing on this bar that is not a running commentary.
##
## AND IT EXPIRES ON ITS OWN. [member _flash_until_ms] only ever gated
## the status line inside [method _refresh], so a refusal sat on the bar
## until something else happened to call it — press an illegal card with
## nothing else going on and the red line was permanent. The timer below
## calls the repaint itself when the flash runs out.
func _report(err: String) -> void:
	if err == "":
		_flash_until_ms = 0
		_clear_warning_ink()
		return
	# A refusal a person reads begins with a capital ([RefusalText]); the
	# engine's own string is left as it travels everywhere else.
	_write_prompt(_hotseat_prompt(RefusalText.said(err)))
	_prompt_label.add_theme_color_override("font_color", WARNING)
	_prompt_label.add_theme_color_override("font_outline_color", WARNING_OUTLINE)
	_prompt_label.add_theme_constant_override("outline_size", WARNING_OUTLINE_SIZE)
	_flash_until_ms = Time.get_ticks_msec() + FLASH_MS
	if _flash_timer != null:
		_flash_timer.start(FLASH_MS / 1000.0)


func _set_prompt(text: String) -> void:
	_clear_warning_ink()
	_write_prompt(_hotseat_prompt(text), true)


## [QoL] Keep the Situation Bar's readable text, but draw the remaining
## cost with the same symbols as the card. Local and LAN payments both
## come through here. A notice or refusal temporarily takes the bar back.
func _write_prompt(text: String, allow_symbols := false) -> void:
	_prompt_label.text = text
	var draw_cost := allow_symbols and text.contains("{") and GameSkin.texture("mana_symbols") != null
	if not draw_cost and (_prompt_symbols == null or not _prompt_symbols.visible):
		return
	if _prompt_symbols == null:
		_prompt_symbols = ManaText.new()
		_prompt_symbols.name = &"Symbols"
		_prompt_symbols.anchor_right = 1.0
		_prompt_symbols.anchor_top = 0.5
		_prompt_symbols.anchor_bottom = 0.5
		_prompt_symbols.add_theme_font_override("font", _prompt_label.get_theme_font("font"))
		_prompt_symbols.add_theme_font_size_override("font_size", _prompt_label.get_theme_font_size("font_size"))
		_prompt_symbols.add_theme_color_override("font_color", OriginalDialog.HIGHLIGHT)
		_prompt_symbols.add_theme_constant_override("line_spacing", _prompt_label.get_theme_constant("line_spacing"))
		_prompt_symbols.shadow_color = OriginalDialog.INK
		_prompt_label.add_child(_prompt_symbols)
	_prompt_symbols.visible = draw_cost
	_prompt_label.self_modulate = Color.TRANSPARENT if draw_cost else Color.WHITE
	_prompt_label.clip_text = draw_cost
	if draw_cost:
		_prompt_symbols.text = text
	else:
		_prompt_label.custom_minimum_size.y = 0.0
	_fit_prompt()


## THE GAME RECORD'S FAILURE, SAID ON THE MAIN THREAD (the robustness
## campaign of 2026-12-16, rthreads-3 / rsave-1). The record is written
## where the game's signals are raised — on the computer's own thread while
## it decides ([ThinkGate]) — and so its failure was said there, the bar's
## label, ink and timer touched off the main thread. It is kept for the main
## thread as the screen's other handlers are. A failure as the screen
## closes (the record's last line, [method _exit_tree]) is said to nobody:
## the bar has already left the tree.
func _on_record_failed(message: String) -> void:
	if ThinkGate.hold(_on_record_failed.bind(message)):
		return
	if not is_inside_tree() or _prompt_label == null or not _prompt_label.is_inside_tree():
		return
	_report(message)


# --- campaign 2026-10-12 f-duel: the bar's notes (b6-9) ---
## A NOTE THE PLAYER ASKED FOR — "Sound muted", where a screenshot or a
## saved log went, a library's count — HELD on the Situation Bar like a
## refusal ([method _report]: the same [constant FLASH_MS], the same timer
## handing the bar back), but not in its red. Written with
## [method _set_prompt] they were gone at the next redraw, which in NORMAL
## mode puts the status line straight back — within a frame on the
## opponent's turn.
##
## IN THE NOTICE'S OWN INK ([constant NOTICE], the follow-up round of
## 2026-12-15): the bar's third voice. Everything the screen says for a
## moment that is NOT a refusal comes through here — a switch the player
## flipped (`Arrange your cards: on`, a Stop set, the Don't auto tap and
## mana marks), a thing the duel announces (`Paused: Draw phase`, an extra
## turn, `No creature can block.`), a mana tap taken back. Most of them
## used to go through [method _report] and wore the refusal's red and
## white border, so being told "on" read like being told "no".
func _note(text: String) -> void:
	_write_prompt(_hotseat_prompt(text))
	_clear_warning_ink()
	_prompt_label.add_theme_color_override("font_color", NOTICE)
	_flash_until_ms = Time.get_ticks_msec() + FLASH_MS
	if _flash_timer != null:
		_flash_timer.start(FLASH_MS / 1000.0)


## The screenshot key's work: write [param shot] to [param path] and say
## where it went — or, in the refusal's red, that it was NOT saved and why
## (campaign 2026-10-12, r3-9). The bar used to name the file whether or
## not the write had worked.
func _save_screenshot(shot: Image, path: String) -> void:
	var err := ERR_INVALID_DATA
	if shot != null and not shot.is_empty():
		err = shot.save_png(path)
	if err != OK:
		_report("Screenshot could not be saved (%s)." % (error_string(err)
			if shot != null and not shot.is_empty() else "the screen could not be read"))
		return
	_note("Screenshot: %s" % ProjectSettings.globalize_path(path))
# --- end campaign 2026-10-12 f-duel (b6-9) ---


## [QoL] Name the player answering, not necessarily the player whose turn
## it is. Never replace an action/phase instruction with a privacy tutorial.
func _hotseat_prompt(text: String) -> String:
	if text == "" or config == null or not config.private_hotseat() \
			or game == null or game.game_over or _toss_active or game.turn_number == 0:
		return text
	return "%s — %s" % [DuelConfig.seat_label(_private_decision_seat()), text]


func _status_message() -> String:
	return _hotseat_prompt(_phase_status_message() + _special_action_note())


## Put the bar back in its own voice after a red refusal or a notice
## ([method _note]). Cheap enough to call unconditionally — Godot's theme
## overrides are a dictionary write.
func _clear_warning_ink() -> void:
	_prompt_label.add_theme_color_override("font_color",
		OriginalDialog.HIGHLIGHT)
	_prompt_label.remove_theme_constant_override("outline_size")


## The flash ran out with nothing else having moved: hand the bar back.
func _on_flash_expired() -> void:
	_flash_until_ms = 0
	_clear_warning_ink()
	# WHILE A SPELL WAITS FOR ITS MANA the bar's own line is its bill, which
	# only a move of the pool writes: a note or a refusal said over it (a
	# tap taken back, a source refused) gives it back now (the bug campaign
	# of 2026-12-16, hduel). Not while the computer thinks: the bill reads
	# the game.
	if mode == Mode.PAYING and _pending_card != null and game != null and not _thinking \
			and not _await_priority:
		_set_prompt(_paying_prompt(_pending_targets))
	_refresh()


## The colour of a refused action on the Situation Bar — s30's
## `color.RGBA{255, 100, 100, 255}` (`duel.go:3151`), the only red the
## bar ever wears (a notice has an ink of its own: [constant NOTICE]).
const WARNING := Color8(255, 100, 100)

## THE RED IS OUTLINED IN WHITE (2026-10-19). On the bar's pink stone the
## red letters sank into the ground — the loop limit's message was hard to
## read; the owner: *"can we make it white border around red? To emphasize
## text a bit more?"*. Every red line on the bar wears it, and
## [method _clear_warning_ink] takes it off with the red. Width 3 of the
## 0/2/3/4/6 tried in the running duel: the red still leads, 4 and up
## turn the letters white-edged blobs at 16px.
const WARNING_OUTLINE := Color.WHITE
const WARNING_OUTLINE_SIZE := 3

## The colour of a NOTICE on the Situation Bar ([method _note]): 1997's
## pale yellow — palette entry 154, (249, 239, 144), the ink its own
## `Mana Burn!` window writes its two lines in ([constant
## ManaBurnWindow.INK]) — with the bar's ordinary one-pixel dark edge and
## no border. Warm against the standing sentence's cool pale grey, so a
## notice is seen to be one; nowhere near the refusal's red.
const NOTICE := Color8(249, 239, 144)

## How long a refusal holds the bar before the status line takes it back.
## Ours, not s30's: s30 redraws every frame and clears `warningMsg` on the
## next action instead, which a retained-mode UI cannot copy.
const FLASH_MS := 2500

## Milliseconds until a flashed refusal stops overriding the status line.
var _flash_until_ms := 0
## One-shot, armed by [method _report]: repaints the bar when a flash ends
## even if nothing else in the duel moved.
var _flash_timer: Timer = null


## Which of the 8 phase-strip icons a step lights — s30's phaseIndex
## order exactly: Cleanup (the original's "Discard Phase") is slot 6,
## End of Turn is slot 7; every combat step shares the combat icon.
static func _phase_icon_slot(step: int) -> int:
	match step:
		Mtg.Step.UNTAP: return 0
		Mtg.Step.UPKEEP: return 1
		Mtg.Step.DRAW: return 2
		Mtg.Step.MAIN1: return 3
		Mtg.Step.MAIN2: return 5
		Mtg.Step.CLEANUP: return 6
		Mtg.Step.END: return 7
		_: return 4   # every combat step lights the combat icon


## What the 1997 Situation Bar names each phase when it fills the
## "Fast Effects?...%s" blank — `@PROMPT_CHECKFEPHASE`,
## shandalar-src/Program/UIStrings.txt:1024, verbatim and in its own
## capitalisation. The original has a real Discard phase where we run
## CLEANUP, and no End step at all (docs/glossary-1997.md §3), so both
## of ours answer with its "Discard Phase".
##
## THE COMBAT STEPS THAT TABLE HAS NO NAME FOR (2026-09-08) used to fall
## through to "Main Phase", which is a wrong answer in a window the
## duel now holds open (see [method _instant_window_reason]). They take
## the sibling table's words instead — `@PROMPT_SPECIALFEPHASE`,
## UIStrings.txt:1039, the names the original fills the SAME blank with
## for its trigger windows: `Damage Dealing` (:1043, and `Duel.hlp`'s
## own name for the three damage icons of the Combat Bar), `End of
## Combat` (:1055).
##
## THE BEGINNING OF COMBAT is a step the original never stopped in —
## its combat opened on the attackers' choice — so no table names it,
## and the trigger-window name it borrowed at first, `Choose Attackers`
## (:1052), read as an instruction one step early. The owner, from a
## playtest (2026-09-08): *"when combat phase start first announcement
## is choose attackers (but you cannot as it is combat phase
## announcement). Then only you click next: new announcement: combat
## phase: choose attackers. So the first message should be modified to
## only announcement: 'Begin combat'."* — so it says that, in the
## capitalisation of its table neighbours (`Begin Upkeep`, :1047).
## [QoL]
static func _fe_phase_name(step: int) -> String:
	match step:
		Mtg.Step.UPKEEP: return "Upkeep Phase"
		Mtg.Step.DRAW: return "Draw Phase"
		Mtg.Step.MAIN1, Mtg.Step.MAIN2: return "Main Phase"
		Mtg.Step.COMBAT_BEGIN: return "Begin Combat"
		Mtg.Step.DECLARE_ATTACKERS: return "Assign Attackers"
		Mtg.Step.DECLARE_BLOCKERS: return "Assign Blockers"
		Mtg.Step.FIRST_STRIKE_DAMAGE, Mtg.Step.COMBAT_DAMAGE:
			return "Damage Dealing"
		Mtg.Step.COMBAT_END: return "End of Combat"
		Mtg.Step.END, Mtg.Step.CLEANUP: return "Discard Phase"
		_: return "Main Phase"


## What the 1997 Situation Bar fills the "Fast Effects?...%s" blank with
## when the player whose turn it is has DECLARED THE END of the phase and
## the other player may answer (manual p.105: *"Any such response cancels
## the end of the phase"*) — `@PROMPT_TURNSEQUENCE`,
## shandalar-src/Program/promptsX2.txt:1 (the genuine 1997 copy is
## s30/assets/text/Promptsx2.txt), verbatim and lower-case as there. Its
## first entry, `Pay for blocker`, is the tax question's (§6.17). The
## original's one main-phase routine served both main phases
## (`PHASE_MAIN1`, `PHASE_MAIN2`, src/defs.h), so both end on `end main`;
## our END step is its discard phase's window, before the discard
## (`Duel.hlp`, Discard Phase: *"only before you discard, not after"*).
## "" where the table has no end caption: the upkeep (its one window is
## `Upkeep Phase`, src/functions/engine.c:371), combat, and a cleanup
## window, which comes after the discard. docs/duel-todo.md §6.7, §6.20h.
static func _fe_end_of_phase_name(step: int) -> String:
	match step:
		Mtg.Step.DRAW: return "end draw"
		Mtg.Step.MAIN1, Mtg.Step.MAIN2: return "end main"
		Mtg.Step.END: return "end discard"
	return ""


## The Situation Bar's line, in the ORIGINAL's own words. Every string
## below is quoted from the 1997 table, shandalar-src/Program/
## UIStrings.txt (see docs/glossary-1997.md); earlier passes paraphrased
## s30's statusMessage, which is how we ended up asking about attackers
## in the fast-effects form — a question the 1997 game never asks.
##   @PROMPT_FASTEFFECTS:1018   Fast Effects?...%s
##   @PROMPT_CHECKFEPHASE:1024  the %s: phase names, "Cast %s", ...
##   @PROMPT_MAIN:1063          the four main-phase lines and the two
##                              combat ones, full stops included
##   @PROMPT_STILLTHINKING:954  Still thinking...
##   @DIALOG_SHANDALARENDDUEL:514  %s won / You won! / a draw
func _phase_status_message() -> String:
	if game.game_over:
		if subgame != null:
			return SubgameTable.verdict(self, game.winner)   # a sub-battle's table
		if game.winner < 0:
			return "The duel is a draw"
		if config.private_hotseat():
			return "%s won!" % DuelConfig.seat_label(game.winner)
		if _is_human(game.winner):
			return "You won!"
		return "%s won" % game.players[game.winner].player_name
	# THE SEAT THE BAR SPEAKS TO: whenever both seats are human — a private
	# hotseat AND an open table (a Test hands duel with two humans) — the
	# deciding seat, [method _viewing_seat]'s one read (the bug campaign
	# c12, h4-4). This line kept seat 0 at an open table until the polish
	# pass of 2026-10-28 (ledger duel-090): seat 1's own main phase read as
	# seat 0's opponent's.
	var human := _viewing_seat() if _is_human(0) and _is_human(1) \
		else (0 if _is_human(0) else 1)
	var my_turn := game.active_player == human
	var step := game.current_step()
	# A resolution held open for a question (§1.3): the overlay carries the
	# question itself, so the bar names the CARD that is asking — the same
	# "Process %s" the chain window and the fast-effects line use for a
	# trigger (`@PROMPT_CHECKFEPHASE` entry 4).
	if game.awaiting_choice != null:
		var asking: PlayerChoice = game.awaiting_choice
		# A pre-cast picker may name a still-private source. Keep a useful
		# instruction while its hand is hidden, without disclosing that card.
		if config.private_hotseat() and not _hotseat_revealed:
			return "Make your choice."
		if asking.asker_name() != "":
			return "Process %s" % asking.asker_name()
		return "Paused"
	# THE DAMAGE-PREVENTION WINDOW (§6.8). `Damage prevention` and `Use
	# Regeneration Effects` are entries 0 and 11 of the SAME
	# `@PROMPT_CHECKFEPHASE` table the phase names come from, so they fill
	# the fast-effects blank exactly the way a phase name does.
	if game.awaiting_damage_prevention or game.awaiting_regeneration:
		var window: Dictionary = game.damage_prevention_request()
		var what := String(window.get("prompt", "Damage prevention"))
		if game.priority_player == human:
			return "Fast Effects?..." + what
		return what
	# THE TWO DECLARATIONS, before any question about fast effects: while
	# a lineup is owed the step is not a window yet, and the original's
	# line for it is an instruction — `@PROMPT_MAIN` entries 5 and 8,
	# UIStrings.txt:1063, full stops included. (What stood here borrowed
	# the "?..." form, which belongs to @PROMPT_FASTEFFECTS and to nothing
	# else, and so invented a question the game never asks —
	# docs/glossary-1997.md.) The declaration modes write these lines
	# themselves; this is the same answer for anyone asking the bar
	# directly, and it used to be unreachable behind the frame below.
	if game.awaiting_attackers and _is_human(game.active_player):
		return "Combat phase: Choose attackers."
	if game.awaiting_blockers and _is_human(game.block_chooser()):
		return "Combat phase: Choose blockers."
	# [QoL] A spell being shown is not an invisible computer decision.
	# Name its public action and target during the reading dwell, before
	# the computer passes and an unanswerable spell resolves automatically.
	# A LAN table's bot seat counts too: it runs on the host, so this
	# screen has no `_ais` of its own there (0.60.13 bug campaign, h4-1).
	if _humans.size() == 1 and not _is_human(game.priority_player) \
			and not game.stack.is_empty():
		var item: StackItem = game.stack.back()
		if _computer_seat(item.controller) and item.card != null:
			var action := _opponent_action_line(item)
			if not _may_show_face(item.card):
				action = "%s: a face-down creature" % game.players[item.controller].player_name
			if item.kind != Mtg.StackKind.TRIGGER:
				action = DuelLogText.with_details(action, DuelLogText.details(game, item))
			return action
	# THE FAMOUS QUESTION. The player holds priority at instant speed — a
	# spell waits on the chain, it is not their own quiet main phase, or
	# their own combat is in one of the moments the Combat Bar draws a
	# fast-effects icon for (2026-09-08, [method _instant_window_reason]:
	# `Assign Attackers` / `Assign Blockers` are that table's names for
	# exactly those, on either player's turn).
	# The blank after the ellipsis is what is BEING RESPONDED TO: the
	# original names the spell on the chain ("Cast %s") in preference to
	# the phase, which is why its bar reads like a running commentary.
	if game.priority_player == human \
			and (not game.stack.is_empty() or not my_turn
				or _instant_window_reason() != ""):
		var subject := _fe_phase_name(step)
		# THE END OF THE PHASE (manual p.105, §6.20h): the other player
		# holds priority on an empty chain only once the player whose turn
		# it is has passed (CR 117.4) — the announcement of the end of the
		# phase, which the original names from `@PROMPT_TURNSEQUENCE`.
		if not my_turn and game.stack.is_empty() and _fe_end_of_phase_name(step) != "":
			subject = _fe_end_of_phase_name(step)
		# WHICH OF THE THREE FRAMES (§6.7). `@PROMPT_FASTEFFECTS`
		# (UIStrings.txt:1018) has three, and `src/functions/events.c:396-399`
		# picks between them off the legal-response type mask:
		# `Interrupts?...` when only TYPE_INTERRUPT may answer,
		# `Fast Effects?...` when TYPE_INSTANT may, `Triggered effects?...`
		# in the trigger window. We have no interrupt/instant split, so it
		# reduces to TWO: a trigger on top of the chain is the trigger
		# window, and everything else is fast effects.
		var frame := "Fast Effects?..."
		if not game.stack.is_empty():
			var top = game.stack.back()
			# "Cast %s" / "Activate %s" / "Process %s" are entries 2-4 of
			# @PROMPT_CHECKFEPHASE — the original's three words for the
			# three kinds of chain object, and the same split the chain
			# window's own captions use (_rebuild_stack).
			var verb := "Cast"
			match top.kind:
				Mtg.StackKind.ABILITY: verb = "Activate"
				Mtg.StackKind.TRIGGER:
					verb = "Process"
					frame = "Triggered effects?..."
			subject = "%s %s" % [verb, top.card.data.card_name]
			if top.controller != human:
				subject = DuelLogText.with_details(subject, DuelLogText.details(game, top))
		return frame + subject
	# THE BEGINNING OF YOUR OWN COMBAT, nothing on the chain: the owner's
	# question (2026-09-08, [constant SKIP_OFFER]), in the owner's words;
	# the two buttons beside it are the answers.
	if _skip_offer_applies():
		return SKIP_OFFER
	# Our own turn, nothing waiting: the original spells out what the
	# phase allows, and drops ", play land" once the land drop is spent.
	if my_turn and game.priority_player == human:
		var when := "before combat" if step == Mtg.Step.MAIN1 else "after combat"
		match step:
			Mtg.Step.MAIN1, Mtg.Step.MAIN2:
				if not game.land_drop_available(human):
					return "Main phase (%s): cast spells" % when
				return "Main phase (%s): cast spells, play land" % when
	# Nobody is waiting on us: the referee is working.
	if not _is_human(game.priority_player):
		return "Still thinking..."
	return _fe_phase_name(step)


# ============================================================= interactions --

func _on_card_clicked(inst: CardInstance) -> void:
	_click_shows(inst)   # the bug campaign of 2026-12-16, hduel-4
	if game.game_over or _toss_active or _question_holds_duel():   # smoothness 2026-12-07, duel 3
		return
	if question_folded():
		return   # shown, and that is all (issue #67)
	# A 1997 potential draw is no card of the game: its click draws one.
	if PotentialDrawCards.is_potential_draw(inst):
		_on_potential_draw_clicked(inst)
		return
	if inst.zone == Mtg.Zone.HAND and not _may_see_hand(inst.controller_id):
		return
	# A PHASED-OUT PERMANENT IS ON THE TABLE TO BE READ, NOT USED (Pack 8,
	# [method _table_cards]): it is no target, no attacker, no blocker and
	# no mana source (CR 702.26b), in every mode. The click says so —
	# with when it comes back — instead of being refused deeper down in
	# words about targets or abilities that would only puzzle.
	if inst.zone == Mtg.Zone.BATTLEFIELD and inst.phased_out:
		# FACE DOWN, IT STAYS A SECRET (hunt of 2026-10-21): this branch
		# comes before every other, so a click on a phased-out Illusionary
		# Mask creature filled the Showcase with the card and named it on
		# the bar — what the hover, the card menu and the piles all keep.
		# Its controller may look at it (gap review 2026-11-10, CR 708.5 —
		# [method _controller_may_look]).
		var shown := _may_show_face(inst)
		if _card_preview != null:
			if not shown:
				_card_preview.show_back()
			else:
				_card_preview.show_card(inst)
		_report("%s is phased out. %s." % [
			MtgGame.FACE_DOWN_NAME.left(1).to_upper() + MtgGame.FACE_DOWN_NAME.substr(1) \
				if not shown else inst.data.card_name,
			MiniCard.phase_note(game, inst)])
		return
	match mode:
		Mode.TARGETING:
			_try_take_target(TargetRef.card(inst))
		Mode.ATTACKERS:
			_toggle_attacker(_combat_body(inst))
		Mode.BLOCKERS:
			_pick_block(_combat_body(inst))
		Mode.DISCARD:
			_toggle_discard(inst)
		Mode.DAMAGE:
			_assign_one_point(_combat_body(inst).id)
		Mode.PAYING:
			# *"Once a land is in play, you can tap it for mana at any
			# time. Simply place the mouse pointer over the land you want
			# to tap and click"* (`Duel.hlp`, topic **Using Land**) — and
			# that is the whole of this mode. Only MANA comes out of a
			# permanent here: activating something else would swap the
			# pending cast out from under itself, which is the same trap
			# `_modal_open()` closed for the X dialog (2026-09-02).
			if _modal_open() or (inst.controller_id != _pending_pid and not game.may_tap_foreign_land(_pending_pid, inst)):
				return
			if inst.zone == Mtg.Zone.BATTLEFIELD or _hand_mana(inst):
				_tap_for_payment(inst)
		Mode.NORMAL:
			# A CENTRE POPUP OWNS THE TABLE, not only the keyboard: the X
			# question, the tutor picker, the mode menu and the graveyard
			# view answer with their own buttons ([method _done_applies]
			# says the same of Done). The board underneath used to stay
			# live — a second cast started under the X dialog swapped
			# the pending state out from under it, and the dialog's OK
			# then read a card that was no longer there (2026-09-02).
			if _modal_open():
				return
			# AI cards are not the human's to operate — but for a land they
			# may tap, and for an ability its card hands to any player or to
			# its controller's opponents (campaign w5-7: Ifh-Bíff Efreet,
			# Land's Edge, Mercenaries, Clergy of the Holy Nimbus).
			#
			# AT A PRIVATE HOTSEAT BOTH SEATS ARE HUMAN (gap review
			# 2026-11-10, r3-1), so "is its controller human?" let the seat
			# deciding tap the OTHER seat's lands — the mana floated in that
			# seat's pool and burned it a life at the step's end under the
			# 1997 rules — and start its abilities, paid by their controller.
			# There a card answers the seat at the screen only when it is
			# that seat's own, or under the same two allowances.
			if config.private_hotseat():
				var actor := _table_actor()
				if inst.controller_id != actor and not game.may_tap_foreign_land(actor, inst) \
						and not (inst.zone == Mtg.Zone.BATTLEFIELD and _offers_foreign_ability(actor, inst)):
					return
			elif not _is_human(inst.controller_id) and not (_is_human(game.priority_player) and game.may_tap_foreign_land(game.priority_player, inst)) \
					and not (inst.zone == Mtg.Zone.BATTLEFIELD and _offers_foreign_ability(_foreign_actor(), inst)):
				return
			# Shift+click chooses the mana, whatever the Options switch
			# says (issue #24): read for the cast or the menu this click
			# opens, and for nothing after it.
			_by_hand_click = Input.is_key_pressed(KEY_SHIFT)
			if inst.zone == Mtg.Zone.HAND:
				_click_hand_card(inst)
			elif inst.zone == Mtg.Zone.BATTLEFIELD:
				_click_permanent(inst)
			_by_hand_click = false
	_flush_refresh()   # a land played, a mana tapped: drawn before the click returns (r1-1)


## A CLICK ON AN ACTIVATED ABILITY SITTING ON THE CHAIN. While targeting,
## it names the ACTIVATION (`TargetRef.ability`) — which is what
## `TargetSpec.Kind.ABILITY` wants and what a card ref can never be —
## and outside targeting it behaves like a click on the source permanent,
## because that is what the entry is showing.
##
## A TRIGGERED ability on the chain (Pack 9) is wired here too: while the
## slot being picked takes "target spell or ability"
## (TargetSpec.Kind.SPELL_OR_ABILITY — Silver Wyvern), it names the
## TRIGGER the same way ([method _chain_names_ability]); for any other
## slot it names its source card, as a click on it always did.
func _on_chain_ability_clicked(item: StackItem) -> void:
	if game == null or game.game_over:
		return
	if mode == Mode.TARGETING and _chain_names_ability(item):
		_try_take_target(TargetRef.ability(item))
		return
	_on_card_clicked(item.card)


## Does a click on chain entry [param item] name the ABILITY rather than
## its source card? Always for an activated ability (CR 113.7a, Rust's
## "target activated ability"); for a TRIGGER while the open slot takes a
## spell or an ability (Pack 9 E7 — a trigger is an ability there, while
## `Kind.ABILITY` stays activated-only); never for a spell.
func _chain_names_ability(item: StackItem) -> bool:
	if item == null or item.kind == Mtg.StackKind.SPELL:
		return false
	if item.kind == Mtg.StackKind.ABILITY:
		return true
	return _picking_spell_or_ability()


## Is the slot being picked a "target spell or ability" one?
func _picking_spell_or_ability() -> bool:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return false
	var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
	return spec != null and spec.kind == TargetSpec.Kind.SPELL_OR_ABILITY


## [method _target_state_for] for a chain ability: the already-chosen
## stamp, keyed on the STACK ITEM's id rather than an instance id.
func _ability_target_state(item: StackItem) -> int:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return -1
	for chosen in _pending_groups[_pending_slot]:
		if chosen.is_ability and chosen.ability_id == item.id:
			return MiniCard.State.TARGET_AGAIN
	return -1


## [method _highlight_for]'s TARGETING branch for a chain ability. Without
## it the entry is legal to click and shows no sign of it, which is the
## same gap by a different route.
func _ability_highlight(item: StackItem) -> int:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return MiniCard.Highlight.NONE
	for chosen in _pending_groups[_pending_slot]:
		if chosen.is_ability and chosen.ability_id == item.id:
			return MiniCard.Highlight.TARGET_CHOSEN
	var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
	if _aim_legal(spec, TargetRef.ability(item)):
		return MiniCard.Highlight.TARGET_LEGAL
	return MiniCard.Highlight.NONE


func _on_life_clicked(pid: int) -> void:
	if question_folded():
		return
	if mode == Mode.TARGETING:
		_try_take_target(TargetRef.player(pid))
	elif mode == Mode.DAMAGE and pid == _damage_player_seat():
		# Trample's spill: the life register IS the player-target click
		# (`@MENU_LIFE` = "Target %s" / "Target yourself"). The register is
		# the DEFENDING player's whoever divides — the attacker as a rule,
		# the defender under Defensive Formation or a banding block (CR
		# 702.22j), who then clicks their own. "The register that is not
		# mine" took the defender's point on the attacker's register
		# (0.60.19 bug pass, h8-2).
		_assign_one_point(MtgGame.DAMAGE_TO_PLAYER)


## The seat [constant MtgGame.DAMAGE_TO_PLAYER] stands for in the division
## under way: the defending player (CR 506.2, 702.19b), as the engine's
## request records it. A LAN view's request carries no `defender`; at a
## two-seat table it is the seat whose turn it is not. -1 with no division.
func _damage_player_seat() -> int:
	var request := game.damage_assignment_request()
	if request.is_empty():
		return -1
	return int(request.get("defender", game.opponent_of(game.active_player)))


# ------------------------------------------ THE DUELIST'S FACE (§6.5) --
#
# The life register has two sides and the original turns it over three
# ways: by hand from its own mini-menu, automatically when a spell could
# take a player as a target, and automatically BACK when that targeting is
# over. [DuelistFace] carries the `Duel.hlp` topic that specifies all
# three, and the two string tables (`@MENU_LIFE` / `@MENU_FACE`) whose
# only difference is the verb.

## Which register art each panel is currently wearing: -1 not dressed yet,
## 0 the register's wallpaper, 1 the face, 2 the Lich picture
## ([LichRegister]). Kept so the styleboxes are
## rebuilt on a FLIP rather than on every refresh — this runs twice per
## redraw and the panel is otherwise unchanged for whole turns at a time.
var _face_dressed: Array[int] = [-1, -1]
## Which register the open mini-menu belongs to (-1 = closed).
var _life_menu_pid := -1


## Is [param pid]'s register showing the face right now? The player's own
## flip, OR the automatic one: *"there is a spell or effect being cast
## that could target a player"*. The automatic half is recomputed rather
## than stored, which is exactly what makes *"when faces are no longer
## needed, they flip back to show the Life Registers automatically"* true
## without anything having to notice that the cast ended.
func _face_shown(pid: int) -> bool:
	return _face_flipped[pid] or _player_is_targetable(pid)


## Could the pending cast legally take [param pid] as a target right now?
## Asked of the very same [TargetSpec] the click would be checked against,
## so the face can never invite a click that `_try_take_target` refuses.
func _player_is_targetable(pid: int) -> bool:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return false
	var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
	return _aim_legal(spec, TargetRef.player(pid))


## A panel can only be turned over if there is a face to turn it to — the
## 1997 skin's `duelist_face_<colour>`. Without it the menu entry is
## GREYED rather than missing, on §6.1's precedent for the Help entries.
func _can_flip(pid: int) -> bool:
	return DuelistFace.portrait(config.panel_colors[pid]) != null


## Put the right ground on [param pid]'s register. Cheap to call: it
## returns immediately unless the side actually changed.
func _dress_life_panel(pid: int, face_up: bool) -> void:
	var want := 1 if face_up else 0
	if not face_up and _lich_register_up(pid):
		want = 2   # the Lich Register ([LichRegister])
	if _face_dressed[pid] == want:
		return
	var life: Button = _life_buttons[pid]
	if life == null:
		return
	var color: String = config.panel_colors[pid]
	var art := DuelistFace.portrait(color) if face_up else DuelistFace.register(color)
	if want == 2:
		art = LichRegister.picture()
	if art == null:
		# No 1997 skin: the flat button stays, and _can_flip has already
		# made sure nothing offered to turn it over. A skin with the Lich
		# picture and not this side's (a skin may hold any part of the
		# set) must not leave the Lich picture on a register that is one no
		# longer.
		if _face_dressed[pid] == 2:
			for state in ["normal", "hover", "pressed", "focus"]:
				life.remove_theme_stylebox_override(state)
		_face_dressed[pid] = want
		return
	var box := StyleBoxTexture.new()
	box.texture = art
	box.set_content_margin_all(6)
	# The picture meets the panel's shape halfway ([method
	# DuelistFace.shown_region]); [method _fit_life_panel] follows the
	# panel's size from here on.
	box.region_rect = DuelistFace.shown_region(art.get_size(), life.size)
	life.add_theme_stylebox_override("normal", box)
	var hover: StyleBoxTexture = box.duplicate()
	hover.modulate_color = Color(1.15, 1.15, 1.15)
	life.add_theme_stylebox_override("hover", hover)
	life.add_theme_stylebox_override("pressed", hover)
	life.add_theme_stylebox_override("focus", hover)
	_face_dressed[pid] = want


## Fits [param pid]'s register picture to the panel's new size (THE
## PICTURE KEEPS ITS SHAPE, [DuelistFace]).
func _fit_life_panel(pid: int) -> void:
	var life: Button = _life_buttons[pid]
	if life == null:
		return
	for state in ["normal", "hover", "pressed", "focus"]:
		if not life.has_theme_stylebox_override(state):
			continue
		var box := life.get_theme_stylebox(state) as StyleBoxTexture
		if box != null and box.texture != null:
			box.region_rect = DuelistFace.shown_region(box.texture.get_size(), life.size)


# ------------------------------------------ THE LICH REGISTER (§6.5) --
#
# `Duel.hlp`, topic Lich Register: a player with Lich in play gets the Lich
# picture in place of the life register's wallpaper, and on it the number
# of cards they have in play ([LichRegister] has the sources and the
# owner's pick of 2026-12-15).

## Is [param pid]'s register the Lich Register right now? Only with a skin
## that has the Lich picture: without it the register stays the life
## register it was, number and all.
func _lich_register_up(pid: int) -> bool:
	return game != null and LichRegister.is_liched(game, pid) \
		and LichRegister.picture() != null


## What the register's number side reads: the life total, or under the
## Lich Register the cards in play.
func _register_text(pid: int) -> String:
	if _lich_register_up(pid):
		return str(_cards_in_play(pid))
	return str(_shown_life(pid))


## The Lich Register's number for [param pid] ([method LichRegister.
## cards_in_play]). A LAN table's screen is told it by the referee instead
## ([SgDuelView]): a seat's view does not say which permanents are tokens.
func _cards_in_play(pid: int) -> int:
	return LichRegister.cards_in_play(game, pid)


# ------------------------- THE REGISTERS' CUE CARDS (§6.15, [RegisterCues]) --

## The name that fills a cue card's `%s` for [param pid]'s register or
## pool, or "" for the viewer's own ("Your ..."). The rule
## [method _grave_tooltip] follows: the other duelist's name wears its
## possessive, and at a private hotseat table both are named.
func _cue_whose(pid: int) -> String:
	if pid == _human_seat() and not config.private_hotseat():
		return ""
	return config.seat_name(pid) + "'s"


## `@CUECARD_LIFE` for [param pid]'s register, or "" with `Show cue cards`
## off. Under a Lich two lines of our own follow 1997's: the cards in play
## — what the Lich Register counts — and, for a player who took the Lich
## from another and so never paid its price, the life total the register
## no longer shows (it matters again the moment the Lich is bounced).
func _life_cue(pid: int) -> String:
	if game == null or not DuelOptions.toggle("ShowCueCards"):
		return ""
	var liched := LichRegister.is_liched(game, pid)
	var line := RegisterCues.life(_cue_whose(pid), game.players[pid].poison > 0, liched,
		config.private_hotseat())
	if liched:
		line += "\n" + RegisterCues.CARDS_IN_PLAY % _cards_in_play(pid)
		if game.players[pid].life > 0:
			line += "\n" + RegisterCues.LIFE_UNDER_A_LICH % game.players[pid].life
	return line


## `@CUECARD_MANAPOOL` for the row of [param pid]'s pool under [param at]
## (the panel's own coordinates), or "" with `Show cue cards` off.
func _pool_cue_at(at: Vector2, pid: int) -> String:
	if game == null or not DuelOptions.toggle("ShowCueCards"):
		return ""
	var row := clampi(int((at.y - POOL_ROW_TOP) / POOL_ROW_STEP), 0, POOL_ROWS.size() - 1)
	return RegisterCues.pool(_cue_whose(pid), POOL_ROWS[row])


func _on_life_input(event: InputEvent, pid: int) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_life_menu(pid, mb.global_position)


## `@MENU_LIFE` / `@MENU_FACE` — four entries, in the table's own order,
## with the third one reading whichever way the panel is facing. The two
## `Target` entries do exactly what a click on the exposed face does
## (*"simply click on the appropriate exposed face"*), so they are live on
## the same condition and route through the same handler; `Help...` opens
## the life register's mini help (2026-10-13, [DuelMiniHelp]).
func _open_life_menu(pid: int, at: Vector2) -> void:
	if question_folded():
		return
	if _life_menu == null:
		return
	_life_menu_pid = pid
	var mine := _viewing_seat()   # c12 h4-4: either human's
	var theirs := 1 - mine
	_life_menu.clear()
	var labels := DuelistFace.menu_labels(_face_shown(pid),
		config.seat_name(theirs))
	for i in labels.size():
		_life_menu.add_item(labels[i], i)
	var live := [_player_is_targetable(theirs), _player_is_targetable(mine),
		_can_flip(pid), true]   # f-minihelp: Help... is the mini help
	for i in live.size():
		_life_menu.set_item_disabled(_life_menu.get_item_index(i), not live[i])
	_life_menu.reset_size()
	_life_menu.position = Vector2i(at) + Vector2i(6, 0)
	_life_menu.set_meta(MINI_HELP_AT, at)   # f-minihelp
	_life_menu.popup()


func _on_life_menu_chosen(id: int) -> void:
	if _life_menu_pid < 0:
		return
	var mine := _viewing_seat()   # c12 h4-4: either human's
	match id:
		0: _on_life_clicked(1 - mine)
		1: _on_life_clicked(mine)
		DuelistFace.FLIP:
			_face_flipped[_life_menu_pid] = not _face_flipped[_life_menu_pid]
			_refresh()
		3: _open_mini_help(HelpPages.MINI_LIFE, _menu_anchor(_life_menu))   # f-minihelp


# ------------------------------------------------- the discard phase (§1.1) --
#
# `@PROMPT_DISCARDACARD` (Program/UIStrings.txt:1106) opens with
# `Select card to discard.`, and `@PROMPT_DISCARD` (:1074) names the pause
# itself: `Paused: Discard phase`. The engine holds the cleanup step open
# (MtgGame.awaiting_discard) and this is where the player answers it.

func _toggle_discard(inst: CardInstance) -> void:
	if inst.zone != Mtg.Zone.HAND or inst.owner_id != game.active_player:
		return
	if _discard_picks.has(inst.id):
		_discard_picks.erase(inst.id)
	elif _discard_picks.size() < game.discard_count:
		_discard_picks.append(inst.id)
	else:
		# Picking one more than the phase wants replaces the oldest, so a
		# misclick never dead-ends the only screen with no Cancel.
		_discard_picks.pop_front()
		_discard_picks.append(inst.id)
	_set_prompt(_discard_prompt())
	_refresh()


func _discard_prompt() -> String:
	var left := game.discard_count - _discard_picks.size()
	if left <= 0:
		return "Select card to discard. (Done)"
	return "Select card to discard. (%d of %d)" % [
		_discard_picks.size(), game.discard_count]


func _confirm_discard() -> void:
	var cards: Array = []
	for id in _discard_picks:
		var inst := game.find_instance(id)
		if inst != null:
			cards.append(inst)
	var err := game.discard_to_hand_size(game.active_player, cards)
	if err == "":
		_discard_picks = []
		mode = Mode.NORMAL
		# WAV_DISCARD sounds from the engine's CARD_DISCARDED event now
		# ([DuelAudio.cue_for]) — for this discard and for every forced
		# one, which used to be mute. Nothing to play by hand here.
	_report(err)
	_refresh()


# --------------------------------------------- the damage division (§1.4) --
#
# `@PROMPT_RESOLVECOMBAT` (Program/UIStrings.txt:999) is a click loop with
# a live counter: `%s: Assign damage to blockers, %d points left`, and
# `%s: Assign trample damage to blockers, %d points left` once trample is
# in play. One click is one point, and the division submits itself the
# moment the last point is spent.

## Which ids may legally take the next point, given what is dialled in so
## far. Mirrors MtgGame's own validation so a click is never a submission
## the engine will refuse: under modern rules (CR 510.1c) the next point
## belongs to the first blocker in the assignment order still short of
## lethal; once they all have lethal any of them may take the excess, and
## trample may spill to the player. RulesOptions.free_damage_assignment —
## the 1997 ruleset, which had no order at all — opens all of them at once.
func _damage_candidates() -> Array[int]:
	var request := game.damage_assignment_request()
	var out: Array[int] = []
	if request.is_empty():
		return out
	var special: String = request.get("special", "")
	if special == "redirect" or (special == "bypass" and int(request.get("normal_assigner", request.assigner)) != int(request.assigner)):
		for id in request.targets: out.append(int(id))
		out.append(MtgGame.DAMAGE_TO_PLAYER)
		return out
	var assigned: Dictionary = request["assigned"]
	var all_lethal := true
	var first_short := -1
	for id in request["targets"]:
		var inst := game.find_instance(int(id))
		if inst == null:
			continue
		var need := game.lethal_remaining(inst, assigned) \
			- int(_damage_picks.get(int(id), 0))
		if need > 0:
			all_lethal = false
			if first_short < 0:
				first_short = int(id)
	if game.rules.free_damage_assignment or bool(request.get("free_order", false)) or all_lethal:
		for id in request["targets"]:
			out.append(int(id))
	elif first_short >= 0:
		out.append(first_short)
	if all_lethal and bool(request["trample"]):
		out.append(MtgGame.DAMAGE_TO_PLAYER)
	if special == "bypass" and _damage_picks.is_empty() and not out.has(MtgGame.DAMAGE_TO_PLAYER):
		out.append(MtgGame.DAMAGE_TO_PLAYER)
	return out


func _points_left() -> int:
	var request := game.damage_assignment_request()
	if request.is_empty():
		return 0
	var spent := 0
	for key in _damage_picks:
		spent += int(_damage_picks[key])
	return int(request["amount"]) - spent


## How many points the player has put on the permanent [param id] in the
## division under way — the combat one ([member _damage_picks], while
## the engine is waiting for an assignment) or the current DIVIDED slot
## of the spell being cast (a Pyrotechnics' `Select (2nd of 4)`, whose
## shares live on the slot's [TargetRef]s). Zero outside either. Every
## small card is handed this on the rebuild that follows each click
## ([method _make_card] → [member MiniCard.pending_damage]), and the
## combat preview includes submitted groups in the engine's read-only
## request until the whole wave is dealt. A spell preview clears when
## its divided slot advances. [QoL], 2026-09-08, revised 2026-09-13.
func _pending_damage_for(id: int) -> int:
	if game != null and game.awaiting_damage_assignment:
		# Keep earlier groups visible until the whole wave is dealt.
		# Playtest 2026-09-13: submitting one group used to erase its marks.
		var assigned: Dictionary = game.damage_assignment_request().get("assigned", {})
		return int(assigned.get(id, 0)) + int(_damage_picks.get(id, 0))
	if _pending_card != null and _pending_slot < _pending_slots.size() \
			and _pending_slot < _pending_groups.size():
		if int(_pending_slots[_pending_slot]["divided"]) > 0:
			for ref in _pending_groups[_pending_slot]:
				if not ref.is_player and not ref.is_damage \
						and ref.instance_id == id:
					return maxi(int(ref.amount), 1)
	return 0


func _assign_one_point(id: int) -> void:
	var request := game.damage_assignment_request()
	if request.is_empty() or _points_left() <= 0:
		return
	if not _damage_candidates().has(id):
		# The original's own refusal vocabulary (`@PROMPT_ILLEGALTARGET`).
		_set_prompt("Illegal target (wrong attack group)")
		return
	var whole: bool = request.get("special", "") == "redirect" \
		or (request.get("special", "") == "bypass" and (id == MtgGame.DAMAGE_TO_PLAYER \
		or int(request.get("normal_assigner", request.assigner)) != int(request.assigner)))
	_damage_picks[id] = int(request.amount) if whole else int(_damage_picks.get(id, 0)) + 1
	if not whole: _carry_trample_over(request)
	if _points_left() <= 0 or _damage_candidates().is_empty():
		_confirm_damage()
		return
	_set_prompt(_damage_prompt())
	_refresh()


## Once every blocker has lethal, the rest of the attacking player's own
## trample damage goes to the defending player by itself, as the engine does
## where it asks nothing ([method MtgGame._trample_carries_over]). Only a
## creature that may also deal its damage as though it weren't blocked (Lone
## Wolf given trample) still comes here with damage to spare.
func _carry_trample_over(request: Dictionary) -> void:
	if not bool(request["trample"]) or bool(request.get("free_order", false)) \
			or int(request.get("normal_assigner", request.assigner)) != int(request.assigner):
		return
	var assigned: Dictionary = request["assigned"]
	for id in request["targets"]:
		var inst := game.find_instance(int(id))
		if inst != null and game.lethal_remaining(inst, assigned) > int(_damage_picks.get(int(id), 0)):
			return
	var left := _points_left()
	if left > 0:
		_damage_picks[MtgGame.DAMAGE_TO_PLAYER] = left


## `@PROMPT_RESOLVECOMBAT` entries 1 and 2, verbatim.
func _damage_prompt() -> String:
	var request := game.damage_assignment_request()
	if request.is_empty():
		return ""
	var source: CardInstance = request["source"]
	if request.get("special", "") == "redirect":
		return "%s: choose the opponent or one of their creatures for all %d damage" % [source.data.card_name, int(request.amount)]
	if request.get("special", "") == "bypass":
		if request.targets.is_empty():
			return "%s: click the opponent for all %d damage, or Done to deal none" % [source.data.card_name, int(request.amount)]
		return "%s: click the opponent to deal all %d damage, or assign to blockers" % [source.data.card_name, int(request.amount)]
	# `@PROMPT_RESOLVECOMBAT` entry 7 is the banding pass: a blocker's
	# damage divided among the band it blocked, by the attacking player.
	var verb := "Assign trample damage to blockers" if bool(request["trample"]) \
		else ("Assign damage to blockers" if game.combat.attackers.has(source.id) \
		else "Assign damage to attackers")
	return "%s: %s, %d points left" % [
		source.data.card_name, verb, _points_left()]


func _confirm_damage() -> void:
	var request := game.damage_assignment_request()
	if request.is_empty():
		return
	var err := game.assign_combat_damage(int(request["assigner"]),
		_damage_picks.duplicate())
	if err == "":
		_damage_picks = {}
		mode = Mode.NORMAL
	else:
		_damage_picks = {}
		_report(err)
	_refresh()


# ------------------------------------------------ the graveyard (§1.2) --
#
# `@MENU_GRAVEYARD` (Program/UIStrings.txt:901) — "View the graveyard /
# View exiled cards / View both antes" — is the original's own answer to
# "how do I reach a card in a pile", and GraveyardView is all three views.
# The engine has had four graveyard target kinds and five cards that use
# them since well before this; they were uncastable purely because nothing
# on this screen could be clicked.

## Click a pile: open it, or close it if it is the one already open
## (s30 `duel.go:3715-3733`). An empty pile does nothing.
func _on_grave_pile_clicked(pid: int) -> void:
	if _grave_open_pile == pid:
		_close_graveyard()
		return
	if game.players[pid].graveyard.is_empty() \
			and game.players[pid].exile.is_empty() \
			and game.players[pid].ante.is_empty():
		return
	_open_graveyard(pid)


func _open_graveyard(pid: int) -> void:
	if _grave_view == null:
		_grave_view = GraveyardView.new()
		_grave_view.face_shown = _may_show_face
		_grave_view.card_picked.connect(_on_graveyard_card)
		_grave_view.dismissed.connect(_close_graveyard)
		add_child(_grave_view)
		get_viewport().size_changed.connect(_refit_graveyard_soon)   # r2-8
	# The pile's cards fill the SAME docked big card as the hand and the
	# battlefield ([QoL], the owner's "only big preview and mini cards").
	_grave_view.preview = _card_preview
	# A pile always OPENS on its first shelf of five (or, while targeting,
	# on the one holding the first legal card) — never where the player
	# left it several casts ago.
	_grave_view.reset_paging()
	_grave_open_pile = pid
	_grave_view.visible = true
	_grave_view.opened()
	# OVER EVERY WINDOW (the third Steam Deck playtest, 2026-09-28). The
	# view's z ([constant GraveyardView.Z]) settles the DRAWING; a click
	# goes to the LAST sibling under the pointer, whatever its z, so the
	# tree order is settled here every time the view opens: the view after
	# everything that came before (the log window is made on demand and
	# would otherwise be picked through the dim). Whether the Situation
	# Bar is over it (choosing a target) or under it (looking) is
	# [method _layer_graveyard]'s, run by the repopulate below (issue #20).
	move_child(_grave_view, -1)
	# A bar button clicked earlier keeps the keyboard focus, and Space or
	# Return would press it under the pile — its Done passes (issue #20:
	# the pile takes every action until its own Done).
	_free_keys_from_table(_grave_view)
	PadFocus.opened(_grave_view)
	# The docked big card rests under every window (2026-09-28) — under
	# the view's dim too, which would darken the very card the pile
	# fills. Over the dim while the view is up, back when it goes.
	if _card_preview != null:
		_card_preview.z_index = _grave_view.z_index + 1
	_repopulate_graveyard()


func _close_graveyard() -> void:
	_grave_open_pile = -1
	if _grave_view != null:
		_grave_view.visible = false
	if _card_preview != null:
		_card_preview.z_index = _card_preview.rest_z()
	_layer_graveyard()   # the bar back over everything, on its seat


## WHO IS OVER WHOM: THE SITUATION BAR OR AN OPEN PILE (GitHub issue #20,
## 2026-12-03). Run at every open, close and repopulate — so at every
## refresh, since the duel can start or stop TARGETING under an open pile.
##
## LOOKING (any mode but TARGETING): the pile lies over the bar as over
## every other window, drawn and picked alike — the bar's z under
## [constant GraveyardView.Z], the bar before the view in the tree — so
## its Done, which passes, is not there to hit through the dim. The
## player's words: *"the graveyard should capture all actions until Done
## is pressed, and then the fast effects dialog should be accessible
## again."* The keys were the pile's already ([method _modal_open]).
## AIMING: the bar over the pile, as the 2026-09-28 Steam Deck playtest
## ruled (*"visible and stays on top, but below main message window"*):
## its Cancel is the way out of the cast and its sentence says what the
## pile is asked for. It stands on the row the view keeps free over its
## Done ([method GraveyardView.bar_slot]) rather than across the middle
## shelf. CLOSED: the bar over everything again, on [constant BAR_SEAT].
func _layer_graveyard() -> void:
	if _situation_bar == null:
		return
	var open := _grave_view != null and graveyard_is_open()
	var aiming := open and mode == Mode.TARGETING
	if open and not aiming:
		_situation_bar.z_index = GraveyardView.Z - 1
		if _situation_bar.get_index() > _grave_view.get_index():
			move_child(_situation_bar, _grave_view.get_index())
	else:
		_situation_bar.z_index = BAR_Z
		if aiming and _situation_bar.get_index() < _grave_view.get_index():
			move_child(_situation_bar, -1)
	if _grave_view != null:
		_grave_view.bar_room = _bar_drawn_height() if aiming else 0.0
	_seat_situation_bar(_grave_view.bar_slot() if aiming else Vector2.INF)


## The bar's height as drawn: laid out, or asked for by a sentence that has
## just changed, at the UI scale.
func _bar_drawn_height() -> float:
	var h := maxf(_situation_bar.size.y, _situation_bar.get_combined_minimum_size().y)
	return h * _situation_bar.scale.y


## Stand the bar with its top-left corner at [param at] (GLOBAL), or back
## on its seat ([constant BAR_SEAT]) for `Vector2.INF`. Only the offsets
## move — the anchors stay on the seam, so [method _fit_duel_log] and a
## resize read it as before — and only when the place changes, so the
## refresh that runs this costs nothing.
func _seat_situation_bar(at := Vector2.INF) -> void:
	if upright_on():
		return   # upright, the bar has its own seat ([UprightTable])
	var left := bar_seat().x
	var top := BAR_SEAT.y
	if at != Vector2.INF:
		var local := at - global_position
		left = local.x
		top = local.y - size.y * _situation_bar.anchor_top
	if is_equal_approx(_situation_bar.offset_left, left) \
			and is_equal_approx(_situation_bar.offset_top, top):
		return
	_situation_bar.offset_left = left
	_situation_bar.offset_top = top
	_fit_prompt()   # the sentence's room runs from where the bar now starts


## Is the graveyard overlay showing? (Escape peels it first, and the
## screenshot tour asks.)
func graveyard_is_open() -> bool:
	return _grave_open_pile >= 0


# --- campaign 2026-10-12 f-duel: the view re-fits a resized window (r2-8) ---
## The window changed size under an open graveyard view: lay its shelves
## and its Done button out again over the board as it now is — on the next
## frame, once the board's own containers have taken the new size. Until
## this the view kept the old size's layout, Done below the new bottom
## edge (an 800x1280 view turned to 1280x800 put it at y = 2004).
func _refit_graveyard_soon() -> void:
	if not is_inside_tree() or not graveyard_is_open():
		return
	if not get_tree().process_frame.is_connected(_repopulate_graveyard):
		get_tree().process_frame.connect(_repopulate_graveyard, CONNECT_ONE_SHOT)
# --- end campaign 2026-10-12 f-duel (r2-8) ---


func _repopulate_graveyard() -> void:
	if _grave_view == null or not _grave_view.visible:
		return
	var legal := Callable()
	if mode == Mode.TARGETING and _pending_slot < _pending_slots.size():
		var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
		legal = func(inst: CardInstance) -> bool:
			return _aim_legal(spec, TargetRef.card(inst))
	# The dim covers the screen (s30) but the SHELVES lay out over the
	# BOARD only: the sidebar holds the big card they fill, and a pile
	# sitting on top of it would hide the very thing hovering is for.
	_grave_view.board_area = _board_area()
	# Over or under the bar, and the bar's row kept free when it is over
	# (issue #20) — before the shelves are laid out round that row.
	_layer_graveyard()
	# The seat at the screen, at an open hotseat too (the bug campaign c12,
	# h4-4). What it may READ face down is [method _looking_seat]'s (h4-6):
	# nobody's before Show hand at a private hotseat, so the view shows
	# every face-down card's back until the hand is shown.
	var seat := _viewing_seat()
	# OUTSIDE targeting, the cards the seat may PLAY from these piles wear
	# the "you may act on this" ring (Pack 8: Bösium Strip's top card, a
	# Three Wishes card; and the Bottle and Bazaar plays before them).
	var playable := Callable()
	if mode == Mode.NORMAL and _pending_card == null:
		playable = func(inst: CardInstance) -> bool:
			if game.priority_player != seat:
				return false
			# Pack 10 E5: a graveyard LAND under Yawgmoth's Will too
			# ([method MtgGame.can_play_from_zone]).
			if not (game.can_play_from_exile(seat, inst)
					or game.can_cast_from_graveyard(seat, inst)
					or game.can_play_from_zone(seat, inst)):
				return false
			return _pile_card_playable(seat, inst)
	_grave_view.populate(game, seat, legal, playable, _looking_seat())


## THE SAME PROMISE THE HAND'S YELLOW MAKES ([method _highlight_for]) for a
## card [param seat] may play from a pile: a LAND only while a land could be
## played at all ([method _land_drop_open]), a spell only when the step
## admits it (a sorcery on top of the graveyard waits for your main phase)
## AND the seat could pay for it ([method _payable_now]).
##
## WITHOUT THE LAND AND MANA HALVES (H8-6, 2026-10-04) an exiled Three
## Wishes Forest wore the ring on the opponent's turn and the click was
## refused — the ring is the promise that clicking it starts the play. At
## an SGManalink table the projection is not the referee's game, so the
## ring keeps its timing-only reading there.
func _pile_card_playable(seat: int, inst: CardInstance) -> bool:
	if _network_opponent():
		return inst.is_land() or game.cast_timing_refusal(seat, inst) == ""
	if inst.is_land():
		return _land_drop_open(seat)
	return game.cast_timing_refusal(seat, inst) == "" and _payable_now(seat, inst) \
		and _has_something_to_aim_at(inst)


## Could [param pid] play a land right now — the land drop, mirroring
## [method MtgGame.play_land]'s conditions (CR 305.1, CR 505.6b): their
## own main phase, an empty stack, a drop unspent. Priority is the caller's.
func _land_drop_open(pid: int) -> bool:
	return pid == game.active_player \
		and Mtg.is_main_step(game.current_step()) \
		and game.stack.is_empty() \
		and game.land_drop_available(pid)


## A card in the open view was clicked. While targeting it is a target
## (s30 `handleGraveyardTargetClick`, `duel.go:2305-2328`: a valid card
## submits and closes, an invalid one is refused); otherwise it is just
## something to look at, which is the original's Showcase.
func _on_graveyard_card(inst: CardInstance) -> void:
	_click_shows(inst)   # the bug campaign of 2026-12-16, hduel-4
	# A card exiled FACE DOWN is a card back to everyone but the one seat a
	# rule lets look at it (Three Wishes: "You may look at those cards for
	# as long as they remain exiled" — `CardInstance.exile_visible_to`,
	# CR 406.3). The view already draws it face up for that seat
	# (GraveyardView._may_look); the click used to show the back to the
	# viewer as well, and never reached the play below.
	# ...and not before Show hand at a private hotseat either (the bug
	# campaign c12, h4-6): [method _may_show_face].
	if not _may_show_face(inst):
		if _card_preview != null: _card_preview.show_back()
		return
	if mode != Mode.TARGETING:
		if _card_preview != null:
			_card_preview.show_card(inst)
		# ONLY A QUIET TABLE STARTS SOMETHING FROM A PILE (2026-10-03). The
		# view opens in any mode, and both doors below write `_pending_*`
		# — so a click here while a cast waited for its mana (PAYING), or
		# during a declaration, the discard or the damage division, threw
		# away the cast in progress for a second one. Anywhere but a quiet
		# NORMAL table the click only shows the card.
		if mode != Mode.NORMAL or _pending_card != null:
			return
		var seat := _viewing_seat()
		if game.can_play_from_exile(seat, inst) and game.priority_player == seat:
			_close_graveyard()
			_click_hand_card(inst)
			return
		# CASTING FROM THE GRAVEYARD (Bösium Strip, Pack 8): "Until end of
		# turn, you may cast instant and sorcery spells from the top of
		# your graveyard" — the engine's own permission
		# ([method MtgGame.can_cast_from_graveyard]) decides which card,
		# and the cast is the hand's own chain from there (timing, mode,
		# targets, mana: the printed ones, CR 601.3). Pack 10 E5: a LAND
		# under Yawgmoth's Will ("you may play lands ... from your
		# graveyard") is played from here the same way, as the land drop
		# ([method MtgGame.can_play_from_zone]; the hand click routes a land
		# to MtgGame.play_land).
		if (game.can_cast_from_graveyard(seat, inst) or game.can_play_from_zone(seat, inst)) \
				and game.priority_player == seat:
			_close_graveyard()
			_click_hand_card(inst)
			return
		if inst.zone == Mtg.Zone.GRAVEYARD and inst.owner_id == seat and game.priority_player == inst.owner_id:
			for ability in inst.cur_activated_abilities:
				if ability.activation_zone == Mtg.Zone.GRAVEYARD:
					_close_graveyard()
					_open_ability_menu(inst)
					break
		return
	var before := _pending_slot
	var had := _pending_card
	_try_take_target(TargetRef.card(inst))
	# The pick landed and the cast either finished or moved to a slot that
	# no pile can answer: get out of the player's way, exactly as s30 does.
	if _pending_card == null or _pending_slot != before:
		_close_graveyard()
	elif had != null:
		_repopulate_graveyard()


func _click_hand_card(inst: CardInstance) -> void:
	var pid := inst.exile_playable_by if inst.zone == Mtg.Zone.EXILE else inst.owner_id
	# A CARD WITH AN ABILITY THAT WORKS FROM THE HAND (cycling, Pack 10 E2 —
	# CR 702.29a) asks which: Play or Cast, or the ability. A cycling LAND
	# too, which is otherwise played at once.
	if inst.zone == Mtg.Zone.HAND and not _hand_ability_indices(inst).is_empty() \
			and _offers_hand_abilities():
		_open_hand_action_menu(inst)
		return
	if inst.is_land():
		_report(game.play_land(pid, inst))
		_flush_refresh()   # r1-1: the land on the table before the click returns
		return
	# A CARD THAT CAN ALSO BE DISCARDED AS A SPECIAL ACTION (Circling
	# Vultures, Pack 8) asks which, the way a permanent with two abilities
	# does ([method _open_hand_action_menu]).
	if inst.zone == Mtg.Zone.HAND and inst.data.discard_special_action:
		_open_hand_action_menu(inst)
		return
	_start_cast(inst)


## The cast chain proper, from a card the player has chosen to CAST —
## [method _click_hand_card] past its land and special-action doors, and
## the double-click's own entry ([method _auto_cast]).
func _start_cast(inst: CardInstance) -> void:
	var pid := inst.exile_playable_by if inst.zone == Mtg.Zone.EXILE else inst.owner_id
	# A CAST THE STEP FORBIDS IS REFUSED BEFORE IT COSTS ANYTHING —
	# `[QoL]`, 2026-09-09. The owner's playtest of 2026-09-08: *"If you
	# are in draw phase and you double click on creature - you are warned
	# you cannot cast but lands still tap and mana is lost !!! Lands should
	# not automatically tap upon double click in draw phase - QoL."*
	#
	# A card that needs NO choice was always safe here: it went straight to
	# the engine, came back refused, and nothing had been tapped for it. A
	# card that stops for a choice FIRST did not — every Aura, every
	# targeted sorcery and every X spell that then takes aim, 112 of them
	# in the pool — because the chain parked in [constant Mode.TARGETING]
	# without ever reaching the engine, and the double-click's
	# [method _auto_tap_for_pending] then paid, in full, for a cast the
	# engine was always going to refuse. The lands tapped, the refusal
	# arrived only once the player had aimed, and the stranded pool burned
	# a life at the step change under the 1997 ruleset
	# (RulesOptions.mana_burn).
	#
	# So the engine is asked for the refusals no choice and no payment can
	# fix — the step, whose turn it is, the hand lock, the ban, the card's
	# own "Cast this spell only ..." rider ([method
	# MtgGame.cast_timing_refusal]) — before the chain starts at all. That
	# puts every card in the hand on the plain creature's footing: one
	# sentence on the bar, no crosshair, no window, nothing tapped.
	#
	# TWO REFUSALS ARE DELIBERATELY LEFT TO THE END OF THE CHAIN, because
	# both can still come good while the player is holding the card. THE
	# MANA: a spell the seat cannot afford walks the whole chain and is
	# refused by the engine at the end of it, because the player may yet
	# make the mana ([method _pending_is_reachable] is the mode that waits
	# for them). And PRIORITY, which the query does not answer at all: it
	# crosses the table between one paced beat and the next, and a player
	# who reaches for a card while the other seat is still finishing has
	# always been allowed to start aiming and land the cast when it
	# arrives.
	var when_why := game.cast_timing_refusal(pid, inst)
	if when_why != "":
		_report(when_why)
		return
	# ...AND SO IS A SPELL WITH NOTHING TO AIM AT (campaign w5-5): a
	# Counterspell over an empty chain, a Terror with no creature, an Aura
	# with nothing to enchant. TargetPlan refuses it whatever is paid, and
	# the double-click used to tap the lands for it first. The test is the
	# castable light's ([method _has_something_to_aim_at]), so a card that
	# is not lit for want of a target says why instead of opening a
	# crosshair with nothing under it.
	if not _has_something_to_aim_at(inst):
		_report(NO_TARGET_PROMPT % inst.data.card_name)
		return
	_pending_card = inst
	_pending_ability_index = -1
	_pending_pid = pid
	_pending_targets = []
	_pending_x = 0
	_pending_mode = 0
	_by_hand = _wants_mana_by_hand()   # issue #24
	# Choice chain: mode (modal) → library pick (tutor) → X → targets.
	# THE ROWS ARE THE ENGINE'S (Pack 9): a modal spell's modes and its
	# alternative and BUYBACK rows, and the rows a permanent GRANTS it —
	# Dream Halls' discard, Aluren's free cast ([method MtgGame.payment_rows]).
	# More than one is a question, even on a card that has no modes.
	if game.payment_rows(pid, inst).size() > 1:
		_open_mode_menu(inst)
		return
	_pending_specs = _specs_for_cast(inst, 0)
	_build_target_slots(inst.data, 0)
	_continue_cast_chain()


## THE HAND CARD'S OWN SMALL MENU (Pack 8): "Cast" or "Discard" for a
## card the rules let you discard as a SPECIAL ACTION — Circling Vultures'
## "You may discard this card any time you could cast an instant" (CR
## 116.2, [method MtgGame.discard_as_special_action]). The discard uses no
## stack, cannot be answered, and leaves the player holding priority
## (CR 116.3) — so it is offered beside the cast at the pointer, the way
## a permanent's two abilities are, with the cast greyed when the step
## forbids it (a creature outside your main phase) and the discard when
## the seat does not hold priority. The engine stays the referee on the
## rest and its refusal is shown verbatim.
##
## Pack 10 E2: the same menu offers a card's ABILITIES THAT WORK FROM THE
## HAND — "Cycling {2}" (CR 702.29a) — beside "Cast" (or "Play" for a
## cycling land), each greyed with the engine's own announce-time reason
## ([method MtgGame.ability_announce_refusal]). Unlike the special discard,
## an activation uses the chain like any other ability.
const HAND_ACTION_CAST := 0
const HAND_ACTION_DISCARD := 1
## Pack 10 E2: the id of the hand ability at live index i is this plus i.
const HAND_ACTION_ABILITY_BASE := 10
## Why the special-action discard waits while the card's OWN cast is
## pending (H8-3): the cast is still pointing at it.
const VULTURES_CASTING := "%s is being cast: cancel the cast first."
## Pack 10 E2: why a hand ability waits while something else is pending.
const HAND_ABILITY_BUSY := "Finish or cancel what you are doing first."
var _hand_action_menu: PopupMenu = null
var _hand_action_inst: CardInstance = null


## Pack 10 E2: the live indices of [param inst]'s activated abilities that
## work from the HAND (cycling) — [] for a card that is not in a hand.
static func _hand_ability_indices(inst: CardInstance) -> Array[int]:
	var out: Array[int] = []
	if inst == null or inst.zone != Mtg.Zone.HAND:
		return out
	for i in inst.cur_activated_abilities.size():
		if inst.cur_activated_abilities[i].activation_zone == Mtg.Zone.HAND:
			out.append(i)
	return out


## Pack 10 E2: does THIS screen start hand abilities itself? The local
## table does. The networked screen ([SgDuelView]) announces every action
## to its referee and has its own door for them, so it offers none until it
## overrides [method _start_hand_ability] and this.
func _offers_hand_abilities() -> bool:
	return not _network_opponent()


## Pack 10 E2: a hand ability as the menus name it — "Cycling {2}", the
## words before the reminder text; any other hand ability by its full text.
static func hand_ability_label(ability: ActivatedAbility) -> String:
	var words := ability.text
	if ability.is_cycling and words.contains(" ("):
		words = words.left(words.find(" ("))
	return words if words != "" else "Activate from hand"


## Pack 10 E2: why the menus grey hand ability [param index] of
## [param inst] — the engine's announce-time refusal, priority, or a cast or
## activation already pending — or "" when it may be started.
func _hand_ability_refusal(inst: CardInstance, index: int) -> String:
	if _pending_card != null:
		return VULTURES_CASTING % inst.data.card_name if _pending_card == inst \
			else HAND_ABILITY_BUSY
	if game.priority_player != inst.owner_id:
		return "you don't have priority"
	return game.ability_announce_refusal(inst.owner_id, inst, index)


func _open_hand_action_menu(inst: CardInstance) -> void:
	if _hand_action_menu == null:
		return
	_hand_action_inst = inst
	_hand_action_menu.clear()
	_hand_action_menu.set_meta("by_hand", _by_hand_click)   # issue #24: the click's Shift
	var card_name := inst.data.card_name
	if inst.is_land():
		# Pack 10 E2: a cycling LAND is played as the turn's land (a special
		# action, CR 305.1) or cycled — never both, and cycling spends no
		# land drop. Greyed when the drop is not open; the engine still
		# referees the play and its refusal is shown verbatim.
		_hand_action_menu.add_item("Play %s" % card_name, HAND_ACTION_CAST)
		var pid := inst.owner_id
		var play_why := ""
		if pid != game.active_player or not Mtg.is_main_step(game.current_step()) \
				or not game.stack.is_empty():
			play_why = "lands can only be played in your main phase with an empty stack"
		elif not game.land_drop_available(pid):
			play_why = "you already played a land this turn"
		var play_at := _hand_action_menu.get_item_index(HAND_ACTION_CAST)
		_hand_action_menu.set_item_disabled(play_at, play_why != "")
		if play_why != "":
			_hand_action_menu.set_item_tooltip(play_at, RefusalText.said(play_why))
	else:
		_hand_action_menu.add_item("Cast %s" % card_name, HAND_ACTION_CAST)
		var cast_why := game.cast_timing_refusal(inst.owner_id, inst)
		_hand_action_menu.set_item_disabled(
			_hand_action_menu.get_item_index(HAND_ACTION_CAST), cast_why != "")
		if cast_why != "":
			_hand_action_menu.set_item_tooltip(
				_hand_action_menu.get_item_index(HAND_ACTION_CAST), cast_why)
	if inst.data.discard_special_action:
		_hand_action_menu.add_item("Discard %s (special action)" % card_name,
			HAND_ACTION_DISCARD)
		var at := _hand_action_menu.get_item_index(HAND_ACTION_DISCARD)
		_hand_action_menu.set_item_disabled(at, game.priority_player != inst.owner_id \
			or _pending_card == inst)
		_hand_action_menu.set_item_tooltip(at, VULTURES_CASTING % card_name \
			if _pending_card == inst else
			"Any time you could cast an instant. It uses no stack, nobody can "
			+ "respond to it, and you keep priority.")
	var offered: Array[int] = []
	if _offers_hand_abilities():
		offered = _hand_ability_indices(inst)
	for index in offered:
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		_hand_action_menu.add_item(hand_ability_label(ability), HAND_ACTION_ABILITY_BASE + index)
		var ability_at := _hand_action_menu.get_item_index(HAND_ACTION_ABILITY_BASE + index)
		var why := _hand_ability_refusal(inst, index)
		_hand_action_menu.set_item_disabled(ability_at, why != "")
		_hand_action_menu.set_item_tooltip(ability_at, RefusalText.said(why) if why != "" else ability.text)
	_popup_menu_at(_hand_action_menu, _pointer())


func _on_hand_action_chosen(id: int) -> void:
	var inst := _hand_action_inst
	_hand_action_inst = null
	if inst == null or inst.zone != Mtg.Zone.HAND or game == null:
		return   # the hand changed under the open menu
	match id:
		HAND_ACTION_CAST:
			if inst.is_land():
				# Pack 10 E2: a cycling land's Play line — the plain click's play.
				if mode == Mode.NORMAL and _pending_card == null and not _modal_open():
					_report(game.play_land(inst.owner_id, inst))
					_flush_refresh()
			elif mode == Mode.NORMAL and _pending_card == null and not _modal_open():
				_by_hand_click = bool(_hand_action_menu.get_meta("by_hand", false))
				_start_cast(inst)
				_by_hand_click = false
		HAND_ACTION_DISCARD:
			if _pending_card == inst:
				_report(VULTURES_CASTING % inst.data.card_name)
				return
			_report(game.discard_as_special_action(inst.owner_id, inst))
			_refresh()
		_:
			if id >= HAND_ACTION_ABILITY_BASE:
				_by_hand_click = bool(_hand_action_menu.get_meta("by_hand", false))
				_start_hand_ability(inst, id - HAND_ACTION_ABILITY_BASE)
				_by_hand_click = false


## Pack 10 E2 — START A HAND ABILITY (cycling): the pending chain an
## ability chosen from a permanent's menu starts ([method _on_ability_chosen]),
## with the OWNER as the payer — targets, X, then the engine's
## [method MtgGame.activate_ability], which pays the mana (or waits in
## [constant Mode.PAYING] for it) and discards the card as part of the cost.
## Only on a quiet table: anything already pending is left alone and said.
func _start_hand_ability(inst: CardInstance, index: int) -> void:
	if inst == null or inst.zone != Mtg.Zone.HAND \
			or index < 0 or index >= inst.cur_activated_abilities.size():
		return
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if ability.activation_zone != Mtg.Zone.HAND:
		return
	if mode != Mode.NORMAL or _modal_open() or _pending_card != null:
		_report(VULTURES_CASTING % inst.data.card_name if _pending_card == inst \
			else HAND_ABILITY_BUSY)
		return
	if not _effects_aimable(ability.effects, inst, ability.cost.has_x):
		_report(NO_TARGET_PROMPT % inst.data.card_name)
		return
	_pending_card = inst
	_pending_ability_index = index
	_pending_pid = inst.owner_id
	_by_hand = _wants_mana_by_hand()   # issue #24
	_pending_specs = ability.target_specs()
	_build_ability_slots(ability)
	_pending_targets = []
	_pending_x = 0
	if ability.cost.has_x:
		_open_x_dialog()
	else:
		_advance_pending()


## The steps of the cast chain AFTER any mode is known.
func _continue_cast_chain() -> void:
	var search := _search_effect_of(_pending_card.data, _pending_mode)
	if search != null and _humans.has(_pending_pid) \
			and not _humans[_pending_pid].has_preselection():
		_open_search_dialog(search)
		return
	if _pending_wants_x():
		_open_x_dialog()
	else:
		_advance_pending()


## Does the pending cast ask its X? A printed {X} (or a repeated
## additional cost) does — unless the chosen row is an ALTERNATIVE cost
## with no {X} in it (Dream Halls' discard, Aluren's free cast, a pitch):
## "If an alternative cost is being paid that doesn't include X, X is 0"
## (CR 107.3b), and the engine refuses any other X there.
func _pending_wants_x() -> bool:
	var data := _pending_card.data
	if data.repeated_additional_cost != "":
		return true
	if not data.cost.has_x:
		return false
	var row := game.payment_option_for(_pending_pid, data, _pending_mode, _pending_card)
	var row_cost: Variant = row.get("cost")
	return not (MtgGame.is_alternative_payment(row) and row_cost is ManaCost
		and not (row_cost as ManaCost).has_x)


## The human seat a click on the OPPONENT'S permanent acts for: the seat
## answering at a private hotseat, else the human seat holding priority,
## else the seat the screen is drawn for (a player may reach for a card
## while the other seat finishes its beat, as with their own).
func _foreign_actor() -> int:
	if config.private_hotseat():
		return _private_decision_seat()
	if _is_human(game.priority_player):
		return game.priority_player
	return _human_seat()


## THE SEAT A CLICK ON THE TABLE ACTS FOR outside a cast's payment (gap
## review 2026-11-10, r3-1): at a private hotseat the seat deciding at the
## screen ([method _private_decision_seat]) — whoever the engine's priority
## happens to sit with between two beats — and elsewhere the seat holding
## priority, as it always was. What a land lent by Piracy is tapped for,
## and whose ability menu is a seat's own.
func _table_actor() -> int:
	if config != null and config.private_hotseat():
		return _private_decision_seat()
	return game.priority_player


## Does [param inst] — a permanent [param seat] does not control — carry an
## activated ability its card lets [param seat] activate ([method
## _may_activate]: "any player may activate this ability", "only your
## opponents may")? What opens its menu to that seat (campaign w5-7).
func _offers_foreign_ability(seat: int, inst: CardInstance) -> bool:
	if seat < 0 or not _is_human(seat) or inst.controller_id == seat:
		return false
	for ability in inst.cur_activated_abilities:
		if _may_activate(seat, inst, ability):
			return true
	return false


func _click_permanent(inst: CardInstance) -> void:
	if _takeback_click(inst.controller_id, inst):   # 2026-12-15: a tap taken back
		return
	if game.may_tap_foreign_land(_table_actor(), inst):
		_open_ability_menu(inst, true)
		return
	var mana_count := inst.cur_mana_abilities.size()
	var ability_count := inst.cur_activated_abilities.size()
	if mana_count == 1 and ability_count == 0 and _colors_to_ask(inst.controller_id, inst, 0).is_empty():
		_report(_tap_noted(inst.controller_id, inst))
		_flush_refresh()   # r1-1
	elif mana_count + ability_count > 0:
		_open_ability_menu(inst)
	# Permanents with nothing to activate: click is a no-op (hover shows
	# the card's oracle text via tooltip).


## A click on a permanent while a cast is waiting for its mana
## ([constant Mode.PAYING]): MANA ONLY. One mana ability taps straight
## away; several tap for the colour the bill needs when that is clear
## ([method _payment_pick], GitHub issue #7) and otherwise open the same
## menu the normal click does, with the activated abilities left out of it.
## THE ANNOUNCEMENT BRACKET (campaign w7-5, CR 601.2g-h, 603.3): the
## pending cast or activation is ANNOUNCED and its mana is now being paid,
## so what that mana triggers — City of Brass's damage, Manabarbs, Kudzu,
## Psychic Venom — waits ([method MtgGame.begin_announcement]) and goes on
## the stack ABOVE the object once it is cast. Opened before every tap
## made for the pending object (the double-click's plan, a land clicked in
## [constant Mode.PAYING], a mana ability chosen from the menu there) and
## closed by the cast itself, or by [method _clear_pending] for an
## abandoned one. Not at an SGManalink table: there the referee pays.
## A refusal (no priority yet, a question open) leaves the taps as they
## always were.
func _open_payment_bracket() -> void:
	if _pending_card == null or _network_opponent():
		return
	game.begin_announcement(_pending_pid)


func _tap_for_payment(inst: CardInstance) -> void:
	if _takeback_click(_pending_pid, inst, true):   # 2026-12-15: a tap taken back
		return
	var mana_count := inst.cur_mana_abilities.size()
	if mana_count == 0:
		return
	if mana_count == 1:
		if _pending_mana_conflicts(inst, 0):
			return
		# A COLOUR-CHOICE source (Fellwar Stone, Reflecting Pool) makes the
		# colour the bill still needs, unless the player marked it `Don't
		# auto tap this card` (the owner, 2026-11-11); -1 lets it ask.
		var chosen := -1
		if inst.cur_mana_abilities[0].color_options.is_valid():
			var color_pick := _payment_pick(inst)
			if not color_pick.is_empty():
				chosen = int(color_pick[2])
			elif not _colors_to_ask(_pending_pid, inst, 0).is_empty():
				_open_ability_menu(inst, true)   # a line for each color (issue #69)
				return
		_open_payment_bracket()
		_report(_tap_noted(_pending_pid, inst, 0, chosen))
		_flush_refresh()   # r1-1: the waiting cast retried before the click returns
		return
	var pick := _payment_pick(inst)
	if not pick.is_empty():
		_open_payment_bracket()
		_report(_tap_noted(_pending_pid, inst, int(pick[1]),
			int(pick[2]) if ManaPlanner.source_chooses_color(pick) else -1))
		_flush_refresh()
		return
	_open_ability_menu(inst, true)
	# Permanents with nothing to activate: click is a no-op (hover shows
	# the card's oracle text via tooltip).


# --- 2026-12-15 (campaign 1215, U1): TAKING A MANA TAP BACK ---------------
# `[QoL]`, Options' `Take back mana` (off; the owner: "put on/off switch in
# options at the bottom"). 1997 had no undo: a land tapped by a slip kept
# its mana until the phase ended and burned, and a canceled spell kept the
# mana tapped for it (`Duel.hlp`, Fizzle: "any mana in your mana pool is
# still there … it will cause mana burn"). With the switch on:
#  - a click on a land you tapped untaps it and takes its mana back
#    ([method _takeback_click]) — the press that tapped it, so the keys and
#    a pad reach it as they reach the tap;
#  - Cancel gives back the lands tapped for the spell or ability it
#    cancels ([method _takeback_for_canceled]).
# Only for a tap that did nothing but add mana, while that mana is still in
# the pool and nothing else has happened: [ManaTakeback] decides, and its
# three refusals are said in red on the bar. A person's own taps at this
# table only (the computer never takes a tap back; each hotseat seat its
# own). NOT AT AN SGMANALINK TABLE: the referee taps there and the wire
# has no word for a take-back, so host and guest play as with the switch
# off ([method _network_opponent]).

## This table's plain taps.
var _takeback := ManaTakeback.new()
## The cast the taps below were made for (its card's id), and those taps.
var _takeback_cast := -1
var _takeback_for_cast: Array[int] = []

## The bar's word when Cancel gave a canceled cast's taps back.
const TAKEBACK_CANCELED := "Canceled. The mana you tapped for it is taken back."


## Is the take-back on at this table: Options' switch, and a local table?
func _takeback_on() -> bool:
	return game != null and not _network_opponent() and Settings.take_back_mana()


## Has [param pid] taps it could still take back (GitHub issue #55)?
func _taps_to_take_back(pid: int) -> bool:
	return _takeback_on() and not _takeback.offers(game, pid).is_empty()


## [method MtgGame.tap_for_mana] for a click of this screen — noted by
## [ManaTakeback] when the take-back is on, the engine's own call when not.
func _tap_noted(pid: int, inst: CardInstance, index := 0, chosen := -1) -> String:
	var owed := _float_mana_cost(pid, inst, index)   # issue #52
	if owed != "" or game.awaiting_choice != null:
		return owed
	# MANA DRAWN BY HAND ENDS A STANDING ORDER (issue #55): the order was to
	# walk on while nothing was wanted, and it walked on over the mana.
	if _pending_card == null and _advance_mode != Advance.NONE and not _advancing:
		_cancel_advance()
	if not _takeback_on():
		return game.tap_for_mana(pid, inst, index, chosen)
	return _note_tap(pid, inst, index, game.tap_for_mana.bind(pid, inst, index, chosen))


## [param tap_call] (the engine's tap of [param inst]'s mana ability
## [param index] for [param pid], bound) through [ManaTakeback], and the tap
## kept with the waiting cast's, for Cancel. The take-back must be on.
func _note_tap(pid: int, inst: CardInstance, index: int, tap_call: Callable) -> String:
	var why := _takeback.tap(game, pid, inst, index, tap_call)
	if why == "" and _pending_card != null:
		if _takeback_cast != _pending_card.id:
			_takeback_cast = _pending_card.id
			_takeback_for_cast.clear()
		_takeback_for_cast.append(inst.id)
	return why


## A click on a tapped source [param pid] tapped for mana: it goes back, or
## the bar says why it stays. False when the click is not a take-back's —
## the switch is off, the card is untapped, its tap was never this seat's
## to take back, or (outside a cast's payment, [param paying]) the card has
## an ability of its own it could use now, whose menu the click opens as
## always — with the take-back as its last line (Mishra's Factory, [method
## _offer_takeback_line]) — and the click goes on as it always did.
##
## COULD USE NOW, not "has one" (GitHub issue #55): a tapped Yavimaya
## Hollow, whose other ability wants {T} as well, opened a menu of two dead
## lines and could not be taken back at all.
func _takeback_click(pid: int, inst: CardInstance, paying := false) -> bool:
	if not _takeback_on() or not inst.tapped or inst.zone != Mtg.Zone.BATTLEFIELD \
			or (not paying and _ability_usable_now(pid, inst)):
		return false
	return _take_tap_back(pid, inst)


## Could [param pid] use one of [param inst]'s own abilities right now?
func _ability_usable_now(pid: int, inst: CardInstance) -> bool:
	for index in inst.cur_activated_abilities.size():
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		if _may_activate(pid, inst, ability) and _ability_open(pid, inst, ability) \
				and _activation_refusal_now(pid, inst, index) == "":
			return true
	return false


## The ability menu's own line for a tap that can go back, and its id —
## past any card's abilities.
const TAKEBACK_LINE := "Take back its mana"
const TAKEBACK_LINE_ID := 1000


func _offer_takeback_line(pid: int, inst: CardInstance) -> void:
	if _takeback_on() and inst.tapped and _takeback.offers(game, pid).has(inst.id):
		_ability_menu.add_item(TAKEBACK_LINE, TAKEBACK_LINE_ID)


## [param inst]'s noted tap goes back, or the bar says why not. False when
## it has none.
func _take_tap_back(pid: int, inst: CardInstance) -> bool:
	if _takeback.stands(game, pid, inst):
		_report(ManaTakeback.NOT_PLAIN % inst.data.card_name)
		return true
	if not _takeback.sources(pid).has(inst.id):
		return false
	var why := _takeback.take_back(game, pid, inst)
	# SAID AFTER THE REDRAW (the bug campaign of 2026-12-16, hduel): while a
	# spell waits for its mana the redraw retries it and writes the bill
	# over the bar, so the line spoken first was never seen. The bill comes
	# back when the line's time is up ([method _on_flash_expired]).
	_flush_refresh()
	if why != "":
		_report(why)
	else:
		_note(ManaTakeback.TAKEN % inst.data.card_name)
	return true


## CANCEL GIVES A CAST'S TAPS BACK: the sources tapped for the canceled
## cast of card [param card_id] that can still go back are untapped, newest
## first, and the bar says so. Taps made before the cast began stay (a
## click takes each back).
func _takeback_for_canceled(pid: int, card_id: int) -> void:
	if not _takeback_on() or card_id < 0 or card_id != _takeback_cast:
		return
	var back := 0
	var offered := _takeback.offers(game, pid)
	for i in range(_takeback_for_cast.size() - 1, -1, -1):
		var inst := game.find_instance(_takeback_for_cast[i])
		if inst != null and offered.has(inst.id) and _takeback.take_back(game, pid, inst) == "":
			back += 1
	_takeback_cast = -1
	_takeback_for_cast.clear()
	if back > 0:
		_note(TAKEBACK_CANCELED)
# --- end 2026-12-15 (campaign 1215, U1) ---


## Move the pending cast/activation forward: collect the next target, or
## submit to the engine when everything is gathered.
## Targeting walks one SLOT per targeting effect. A slot wants between
## min and max targets (max -1 = any number, X-based counts resolved from
## the chosen X), so "Tap X target creatures", "one or more target
## creatures" and "N damage divided among any number of targets" all fit
## the same loop. Done/Confirm closes a variable slot once its minimum is
## met; a fixed slot closes itself.
func _advance_pending() -> void:
	while _pending_slot < _pending_slots.size():
		# A count another target sets is read now, with the earlier
		# slots' targets in hand (Pack 9 — Reap).
		_recount_slot(_pending_slot)
		var slot: Dictionary = _pending_slots[_pending_slot]
		var picked: int = _pending_groups[_pending_slot].size()
		var want_max: int = slot["max"]
		# THE DIVIDED SLOT COUNTS POINTS, NOT TARGETS (§6.14) — see
		# [method _divided_prompt]. It closes when the last point is
		# spent, exactly as the combat division does.
		var total: int = slot["divided"]
		if total > 0:
			if _points_dialled(_pending_slot) >= total:
				_pending_slot += 1
				continue
			mode = Mode.TARGETING
			_set_target_cursor(true)
			_set_prompt(_divided_prompt(slot, _pending_slot))
			_refresh()
			return
		if want_max >= 0 and picked >= want_max:
			_pending_slot += 1
			continue
		# THE LONE COUNTER-TARGET (§3.3). Countering the opponent's only
		# spell needs no aim; take it and move on.
		var lone := _lone_counter_target(slot)
		if lone != null:
			_pending_groups[_pending_slot].append(lone)
			_auto_slots.append(_pending_slot)
			continue
		# THE DAMAGE MARKER (§6.8, §6.20b). A Circle of Protection's target
		# is one waiting DAMAGE PACKET, and since the marker widget landed
		# the player clicks it exactly as they click a card
		# ([DamageMarkerLayer]). Two cases still short-circuit:
		#
		#  * ONE legal packet — §3.3's own gesture. There is nothing to
		#    decide, and the original's help says the same of the whole
		#    family of lone targets.
		#  * NONE — which is every duel played under the modern default,
		#    where no window ever holds a packet. The OPTIONAL slot goes
		#    untaken and the Circle puts up the colour shield it always
		#    did; a slot that REQUIRES one is cancelled rather than
		#    stranding the player in front of an empty table.
		#
		# Two or more falls through to the targeting loop below, which is
		# where the markers are lit and waiting.
		var damage_spec: TargetSpec = slot["spec"]
		if damage_spec.kind == TargetSpec.Kind.DAMAGE:
			var markers := _aim_targets(damage_spec)
			if markers.size() == 1:
				_pending_groups[_pending_slot].append(markers[0])
				_auto_slots.append(_pending_slot)
				continue
			if markers.is_empty():
				if int(slot["min"]) > 0:
					_on_cancel()
					return
				_pending_slot += 1
				continue
		mode = Mode.TARGETING
		_set_target_cursor(true)   # the original's targeting cursor
		var spec: TargetSpec = slot["spec"]
		# The 1997 targeting line is one sentence and no more —
		# "Select target creature." is the whole of most entries in
		# prompts.txt / promptsX2.txt. When several picks are wanted the
		# original counts them in brackets: @PROMPT_GRABMANA
		# (UIStrings.txt:1090) is "%s(%d so far)" and
		# "%s(%d so far, max %d)". Same two forms here.
		var how := "Select %s." % spec.description
		if spec.kind == TargetSpec.Kind.DAMAGE:
			# The original has its OWN sentence for this one click, and it
			# calls the marker a card: `@CIRCLE_OF_PROTECTION`,
			# `Program/prompts.txt:185` — `Select damage card.` It replaces
			# the generic form because the generic form would read "Select
			# target damage from a green source.", which is the
			# REQUIREMENT, and §6.10's rule is that the prompt says what to
			# do while the brackets say what is wrong.
			how = DAMAGE_TARGET_PROMPT
		elif want_max < 0:
			how = "Select %s. (%d so far)" % [spec.description, picked]
		elif want_max > 1:
			how = "Select %s. (%d so far, max %d)" % [
				spec.description, picked, want_max]
		_set_prompt(how)
		_refresh()
		return
	_set_target_cursor(false)
	_pending_targets = _flatten_pending_targets()
	# All targets chosen — submit, or hold the cast open for its mana.
	_submit_pending()
	_refresh()


## Hand the finished cast or activation to the engine.
##
## THE ONE REFUSAL THAT IS NOT A MISTAKE is "not enough mana"
## ([method MtgGame.is_unpaid_refusal]). In 1997 the payment comes AFTER
## the click — *"Once you've selected a spell to cast, you must draw enough
## mana… to power the spell"* (`Duel.hlp`, topic **Hands**) — so an unpaid
## cast is a cast in progress and the screen goes to [constant Mode.PAYING]
## and waits for the player to tap, instead of throwing the whole cast away
## with a red line. Every OTHER refusal is a real refusal and is reported
## as it always was.
##
## Does NOT refresh: the two callers own that (one is inside a refresh
## already).
##
## NOT RE-ENTRANT, and it has to say so ([member _submitting]): the engine
## emits `state_changed` from INSIDE cast_spell, [method _refresh] answers
## it with [method _retry_payment], and while the cast is in
## [constant Mode.PAYING] that found the pool moved and submitted the SAME
## cast a second time — from inside the first, with the card already on
## the chain. The engine refused the echo, the refusal cleared the pending
## cast as a real refusal does, and the tutor pick parked for the
## resolution went with it: an Untamed Wilds paid for one land at a time
## asked for its land all over again when it resolved (playtest,
## 2026-09-06). A Wilds paid from a full pool never entered the mode and
## never showed it, which is why the Demonic Tutor test of 2026-09-02
## stayed green.
func _submit_pending() -> void:
	if _pending_card == null or _submitting:
		return
	# A FINISHED CAST WAITS FOR PRIORITY (campaign w5-6). [method
	# _start_cast] lets a player start aiming while the other seat is still
	# finishing its beat; the last target click used to submit at once, the
	# engine refused it ("you don't have priority"), the refusal dropped the
	# cast — and the mana the double-click had already tapped floated, to
	# burn under the 1997 rules. The cast is held instead and handed to the
	# engine the moment priority arrives ([method _release_held_cast]).
	if game.priority_player != _pending_pid:
		_await_priority = true
		_set_target_cursor(false)
		_set_prompt(PRIORITY_WAIT_PROMPT % _pending_card.data.card_name)
		return
	# The double-click's taps, deferred until now ([method _auto_cast]):
	# they tap and submit in one go.
	if _auto_tap_deferred:
		_auto_tap_deferred = false
		_auto_tap_for_pending()
		return
	_submitting = true
	_ask_the_pool()
	# CHOSEN BY HAND (issue #24): the engine sees only the mana given to
	# the cast — the rest of the pool waits set aside ([method
	# _set_mana_aside]).
	if _paying_by_hand():
		_set_mana_aside()
	var err: String
	if _pending_ability_index < 0:
		err = game.cast_spell(_pending_pid, _pending_card, _pending_targets,
			_pending_x, _pending_mode)
	else:
		err = game.activate_ability(_pending_pid, _pending_card,
			_pending_ability_index, _pending_targets, _pending_x)
	_submitting = false
	if MtgGame.is_unpaid_refusal(err) and _pending_is_reachable():
		mode = Mode.PAYING
		_set_target_cursor(false)
		_paying_pool = _payment_pool_state()
		_set_prompt(_paying_prompt(_pending_targets))
		return
	# A cast that WENT THROUGH keeps its tutor pick: the search happens
	# when the spell resolves, priority rounds from now, and the pick is
	# parked for exactly that (HumanAgent.preselect). Clearing it here
	# made Demonic Tutor ask twice (2026-09-02). A refused one drops it.
	_clear_pending(err == "")
	_report(err)


## The Situation Bar's line while a cast waits for its mana (see
## [constant GRAB_MANA_PROMPT]): `CASTING: Timetwister, Tap {2}{U}` — the
## engine's own bill for the pending spell or ability, less what is
## already floating, as 1997 recomputed it before each tap. Plain mana
## that matches a coloured pip pays it; what is left over pays the
## generic part. Restricted mana is not counted (the bar may ask for a
## little more than the engine will take, never less). [param targets] are
## the cast's chosen targets: what a target adds (Pack 8 — a spell aimed
## at a Kaervek's Torch costs {2} more) is in the bill and said, so the
## extra land is not a mystery.
##
## A SHARE ONLY CERTAIN COLOURS MAY PAY (Soul Burn's "spend only black
## and/or red mana on X", Primitive Justice's red or green a target —
## [member ManaCost.restricted_x_amount]) is in the number too (2026-12-15):
## it is neither a pip nor generic, the sum left it out, and a Soul Burn
## for X = 4 read `Tap {2}{B}` with seven mana owed. Floating mana of the
## share's own colours pays it first; the rest of what floats only the
## generic part.
##
## AND THE BAR NAMES THE SHARE'S COLORS (the owner, 2026-12-16: "implement
## it"). `Tap {6}{B}` did not say that four of the six must be black or
## red: `Tap {6}{B} ({4} of it black or red)` does ([constant SHARE_NOTE],
## [method share_colors]). The colors are the ones that may pay the share
## here: its own, and the mana its payer may spend as though it were one of
## them ([method ManaPool.share_colors]: white under Sunglasses of Urza or
## Celestial Dawn, and under Celestial Dawn not black or red), so the note
## and the pool agree. Floating mana of those
## colors pays it first. Under a North Star charge, whose any mana pays a
## share that is part of the mana cost, no color is named. A LAN seat's
## table does not carry its seat's spending effects, so there the note
## names the card's own colors.
func _paying_prompt(targets: Array) -> String:
	var card_name := _pending_card.data.card_name
	var bill: Dictionary
	var fee := 0
	if _pending_ability_index >= 0:
		if _pending_ability_index >= _pending_card.cur_activated_abilities.size():
			return ACTIVATING_ACTION % card_name
		bill = game.ability_payment(_pending_pid, _pending_card, _pending_ability_index,
			_pending_x)
	else:
		bill = game.spell_payment(_pending_pid, _pending_card.data, _pending_x,
			maxi(targets.size(), 1), _pending_card, _pending_mode, targets)
		fee = game.targets_surcharge(targets, _pending_card)
	var player: MtgPlayer = game.players[_pending_pid]
	var pool: ManaPool = player.mana_pool
	var cost: ManaCost = bill["cost"]
	# A North Star charge pays a share of the mana cost with any mana.
	var wild := _pending_ability_index < 0 and player.any_color_spells > 0 \
		and not cost.restricted_x_additional
	# Under a charge the sum counts as it did (floating mana of the share's
	# own colors pays it first), and the note names no color.
	var share_mask := cost.restricted_x_mask if wild else share_colors(cost, player)
	var pips := ""
	var spare := 0
	var share_spare := 0
	for pair in ManaCost._PIPS:
		var need := int(cost.colored.get(pair[0], 0))
		var have := pool.amount_of(pair[0])
		pips += ("{%s}" % pair[1]).repeat(maxi(need - have, 0))
		spare += maxi(have - need, 0)
		if (int(pair[0]) & share_mask) != 0:
			share_spare += maxi(have - need, 0)
	var share_due := cost.restricted_x_due(int(bill["extra"]))
	var share := maxi(share_due - share_spare, 0)
	var generic := maxi(maxi(cost.generic + int(bill["extra"]), 0) - (spare - (share_due - share)), 0) + share
	var owed := ("{%d}" % generic if generic > 0 else "") + pips
	var action := (ACTIVATING_ACTION if _pending_ability_index >= 0 else CASTING_ACTION) % card_name
	var ask := "%s, %s" % [action, GRAB_MANA_PROMPT % (owed if owed != "" else "{0}")]
	var notes: Array[String] = []
	if share > 0 and not wild and share_mask != 0:
		notes.append(SHARE_NOTE % [share, color_list(share_mask)])
	if fee > 0:
		notes.append(TARGET_FEE_NOTE % fee)
	if _pool_asked:
		notes.append(POOL_ASKS_NOTE)
	if not notes.is_empty():
		ask += " (%s)" % ", ".join(notes)
	return ask


## The bar's note on a share only certain colors may pay ([method
## _paying_prompt]): `{4} of it black or red`.
const SHARE_NOTE := "{%d} of it %s"
## The bar's note on what a target adds (Pack 8, Kaervek's Torch).
const TARGET_FEE_NOTE := "{%d} more for its target"


## The colors that may pay [param cost]'s share only certain colors may
## pay, for [param player], as a Mtg.ManaColor mask ([method
## ManaPool.share_colors]): the share's own, and the colors the player may
## spend as though they were one of them. 0 when the cost has no such share.
static func share_colors(cost: ManaCost, player: MtgPlayer) -> int:
	if cost.restricted_x_amount <= 0:
		return 0
	return player.mana_pool.share_colors(cost.restricted_x_mask, player.mana_substitutions)


## [param mask]'s colors in WUBRG order, in words: `black or red`,
## `white, black or red`.
static func color_list(mask: int) -> String:
	var words: Array[String] = []
	for color in Mtg.WUBRG:
		if (mask & color) != 0:
			words.append(String(Mtg.COLOR_NAMES[color]).to_lower())
	if (mask & Mtg.ManaColor.C) != 0:
		words.append("colorless")
	if words.size() <= 1:
		return "".join(words)
	return "%s or %s" % [", ".join(words.slice(0, words.size() - 1)), words.back()]


## [method _submit_pending] is on the engine's side of the door right now
## — see its re-entrancy note.
var _submitting := false


## A finished cast held until its seat has priority (campaign w5-6) — see
## [method _submit_pending] — and the double-click's taps, deferred to the
## same moment ([method _auto_cast]).
var _await_priority := false
var _auto_tap_deferred := false

## The bar's line while a finished cast waits for priority.
const PRIORITY_WAIT_PROMPT := "%s is ready: it is cast when you get priority."


## Priority has come to the seat a held cast belongs to: hand it to the
## engine. Called from [method _refresh], which every pass reaches through
## `state_changed`, whichever seat or driver passed.
func _release_held_cast() -> void:
	if not _await_priority or _pending_card == null or _submitting:
		return
	if game.priority_player != _pending_pid or game.awaiting_choice != null:
		return
	_await_priority = false
	_submit_pending()


## COULD THE PENDING ACTION STILL BE PAID FOR, from everything this seat
## has untapped? [constant Mode.PAYING] is only ever entered while the
## answer is yes.
##
## THE RULE THIS ENFORCES: the screen may never park on a prompt whose only
## way forward is Cancel. A spell the player simply cannot afford is
## refused with the engine's own sentence exactly as it was before the mode
## existed — *"not enough mana for Grizzly Bears ({1}{G})"* — and the cast
## is dropped. (Found by `duel_soak.sh`, which fuzzes the human seat and
## deliberately clicks an unaffordable card one try in ten: without this
## guard the fuzzer sat in the mode until the 240s stall detector fired.)
##
## [member _no_auto_tap] is deliberately NOT applied: a locked land is
## still a land the player may click. *"The only way to tap a locked land
## is manually, by clicking on it"* (`Duel.hlp`, topic **Territory**).
func _pending_is_reachable() -> bool:
	if _pending_card == null:
		return false
	var payment := _pending_payment()
	if payment.is_empty():
		return false
	if ManaPlanner.cost_is_free(payment["cost"]) and int(payment["extra"]) == 0:
		return false     # free and still refused: not a mana problem
	# CHANNEL'S LIFE IS MANA THE CAST MAY WAIT FOR (H1-F1, 2026-10-04): one
	# {C} per life point, paid from the territory menu while the cast waits
	# ([method _special_actions]) — the Channel-Fireball play. Reachability
	# only: no auto-tap ever pays life.
	# An {X} action's sources as its window counted them ([method
	# _pending_x_sources]): the X it offered waits for its mana.
	var src := _pending_x_sources()
	if not _network_opponent() and game.players[_pending_pid].life_for_mana:
		for unit in mini(game.players[_pending_pid].life, 40):
			src.append([null, unit, Mtg.ManaColor.C, 1, false, "", 0, 0])
	# The mana set aside is the player's to give (issue #24): in reach.
	src.append_array(_aside_rows())
	return not ManaPlanner.plan_from(src, payment["cost"],
		int(payment["extra"]), payment["usage"]).is_empty()


## The engine's bill for the pending cast or activation — `{cost, extra,
## usage}` as [method MtgGame.spell_payment] gives it — or `{}` when the
## pending ability is gone from its card.
func _pending_payment() -> Dictionary:
	if _pending_card == null:
		return {}
	if _pending_ability_index < 0:
		# The chosen targets ride along: a spell aimed at a Kaervek's Torch
		# costs {2} more (Pack 8, [method MtgGame.targets_surcharge]), and
		# both the mana the cast waits for and the double-click's taps
		# have to include it.
		var targets := _flatten_pending_targets()
		return game.spell_payment(_pending_pid, _pending_card.data,
			_pending_x, maxi(targets.size(), 1), _pending_card, _pending_mode, targets)
	if _pending_ability_index < _pending_card.cur_activated_abilities.size():
		return game.ability_payment(_pending_pid, _pending_card,
			_pending_ability_index, _pending_x)
	return {}


## THE COLOUR THE BILL NEEDS (GitHub issue #7, 2026-11-07 — *"it makes me
## choose. I think it should automatically select what I need"*): the row
## of [method ManaPlanner.sources] a [constant Mode.PAYING] click on
## [param inst] taps without its menu, or `[]` to open the menu as before.
## The planner decides ([method ManaPlanner.payment_pick]); this hands it
## the clicked source's rows in menu order and every other source the
## payment may use. Only a source whose every mana ability the planner
## lists can answer: one it does not model, or one the cast reserves (an
## Outpost paying for its own Soldier), is the menu's to explain. A seat
## under a spending rule (Celestial Dawn) keeps the menu too.
func _payment_pick(inst: CardInstance) -> Array:
	var pool: ManaPool = game.players[_pending_pid].mana_pool
	if pool.spend_as_any != 0 or pool.colorless_only != 0:
		return []
	var payment := _pending_payment()
	if payment.is_empty():
		return []
	var options: Array = []
	var others: Array = []
	for row in _pending_payment_sources():
		if row[0] == inst:
			options.append(row)
		else:
			others.append(row)
	var listed: Dictionary = {}
	for row in options:
		listed[int(row[1])] = true
	if listed.size() != inst.cur_mana_abilities.size():
		return []
	options.sort_custom(func(a: Array, b: Array) -> bool:
		return int(a[1]) < int(b[1]) if int(a[1]) != int(b[1]) \
			else Mtg.WUBRG.find(int(a[2])) < Mtg.WUBRG.find(int(b[2])))
	var abilities: Array = []
	for row in options:
		abilities.append(game.mana_ability_for(_pending_pid, inst, int(row[1])))
	return ManaPlanner.payment_pick(options, others, payment["cost"],
		int(payment["extra"]), payment["usage"], abilities, _no_auto_tap.has(inst.id))


## A pending activation still needs its source when its costs are paid.
## In particular, Outpost cannot tap for {W} AND tap to make a Soldier.
## Non-tapping mana on that same permanent remains legal; do not exclude
## the entire card. Planning, payment clicks, and menu cues share this guard.
func _pending_mana_conflicts(inst: CardInstance, mana_index: int) -> bool:
	if inst != _pending_card or _pending_ability_index < 0 \
			or _pending_ability_index >= inst.cur_activated_abilities.size():
		return false
	var activation: ActivatedAbility = inst.cur_activated_abilities[_pending_ability_index]
	var mana: ManaAbility = inst.cur_mana_abilities[mana_index]
	return (activation.tap_cost and mana.taps_source) or mana.sacrifice_source or mana.exile_source


## The sources the pending cast may be paid from, minus [param excluded]
## and minus whatever the cast itself needs untapped. One list for the
## window, the yellow name and the double-click: since 2026-11-11 a Fellwar
## Stone the gesture may touch makes the colour its plan priced (the owner:
## *"Yes make them auto select"*), so the gesture no longer sees it as
## generic-only; a Stone marked `Don't auto tap this card` is out of the
## gesture's list altogether and asks when tapped by hand.
func _pending_payment_sources(excluded: Dictionary = {}) -> Array:
	var sources := ManaPlanner.sources(game, _pending_pid, excluded)
	return sources.filter(func(row: Array) -> bool:
		return row[0] == null or not _pending_mana_conflicts(row[0], int(row[1])))


## [method _pending_payment_sources] as the payment of an {X} action plans
## over them (campaign 2026-12-15, X1): a charged counter source — a mana
## battery — priced with its counters ([method MtgGame.priced_rows]), the
## list the X window's `(max: %d)` was counted over ([method _x_budget]),
## so an X the window offered can wait for its mana and the double-click
## can tap for it. An action with no X in its cost: the list as it is, the
## game as it was — the owner's pick was the X window only.
func _pending_x_sources(excluded: Dictionary = {}) -> Array:
	var rows := _pending_payment_sources(excluded)
	return game.priced_rows(_pending_pid, rows) if _pending_has_x() else rows


## Does the pending action carry an X the window asks for — a spell's
## ([method _pending_wants_x]) or an activated ability's {X}?
func _pending_has_x() -> bool:
	if _pending_card == null:
		return false
	if _pending_ability_index >= 0:
		return _pending_ability_index < _pending_card.cur_activated_abilities.size() \
			and _pending_card.cur_activated_abilities[_pending_ability_index].cost.has_x
	return _pending_wants_x()


## CAN [param inst] GIVE MANA RIGHT NOW to the payment under way — what its
## yellow frame in [constant Mode.PAYING] promises? One of its mana
## abilities, free of the pending action ([method _pending_mana_conflicts]),
## that the ENGINE would take ([method _mana_ready]).
##
## THE FRAME USED TO KEEP RULES OF ITS OWN (GitHub issues #51, #52): every
## creature that came in this turn was dark, so the Birds of Paradise under
## a Fervor — the card the player was looking for — did not light, though a
## click tapped it; and an Apprentice Wizard with no {U} anywhere was lit,
## though a click was refused. Asked of the engine the frame and the click
## cannot disagree: haste, a tapped card, a Null Rod, "once each turn" and a
## mana ability that costs mana are all its answer. A networked seat reads
## the referee's options instead (SgDuelView).
func _has_payment_mana(inst: CardInstance) -> bool:
	for index in inst.cur_mana_abilities.size():
		if not _pending_mana_conflicts(inst, index) and _mana_ready(_pending_pid, inst, index):
			return true
	return false


## Would the engine take a tap of [param inst]'s mana ability [param index]
## by [param pid] now — and could its own mana cost, if it has one, be paid
## (floating, or from what a plan could still tap: [method
## _mana_cost_plan])? Kept for the redraw.
func _mana_ready(pid: int, inst: CardInstance, index: int) -> bool:
	var key := [&"mana", pid, inst, index]
	if _verdicts_live and _verdicts.has(key):
		verdict_hits += 1
		return _verdicts[key]
	var ready := game.mana_ability_refusal(pid, inst, index) == "" \
		and (_mana_cost_floats(pid, inst, index) or not _mana_cost_plan(pid, inst, index).is_empty())
	if _verdicts_live:
		_verdicts[key] = ready
	return ready


## Is the mana [param inst]'s mana ability [param index] costs ({U} for an
## Apprentice Wizard) in [param pid]'s pool already — or is there none to
## pay?
func _mana_cost_floats(pid: int, inst: CardInstance, index: int) -> bool:
	var ability := game.mana_ability_for(pid, inst, index)
	return ability.cost == null or game.players[pid].mana_pool.can_pay(ability.cost, 0,
		game.ability_mana_usage_keys(inst))


## The taps that would float the mana [param inst]'s mana ability [param
## index] costs, cheapest first, or `[]` when nothing can — never the card
## itself, never one marked `Don't auto tap this card`.
func _mana_cost_plan(pid: int, inst: CardInstance, index: int) -> Array:
	var ability := game.mana_ability_for(pid, inst, index)
	if ability.cost == null:
		return []
	var spared := _no_auto_tap.duplicate()
	spared[inst.id] = true
	return ManaPlanner.plan(game, pid, ability.cost, 0, game.ability_mana_usage_keys(inst), spared)


## What the bar says to a click on a mana ability whose own mana the player
## pays by hand (Options' `Choose mana by hand`).
const MANA_COSTS_MANA := "%s needs %s first: tap a source for it."


## A MANA ABILITY'S OWN COST IS PAID BY THE CLICK (GitHub issue #52). An
## Apprentice Wizard ("{U}, {T}: Add {C}{C}{C}") clicked beside two open
## Islands said `Not enough floating mana ({U})`: the engine takes such a
## cost from the pool alone, and the player had to know to tap an Island
## first. The click now does — the cheapest source that pays, as the
## auto-tap does for everything else. "" when the mana floats (or none is
## owed), else why the card cannot be used: with `Choose mana by hand` on
## the Island is the player's to pick, and the bar says so.
func _float_mana_cost(pid: int, inst: CardInstance, index: int) -> String:
	if index < 0 or index >= inst.cur_mana_abilities.size() \
			or game.mana_ability_refusal(pid, inst, index) != "" \
			or _mana_cost_floats(pid, inst, index):
		return ""   # nothing owed, or the engine's own refusal to say
	var ability := game.mana_ability_for(pid, inst, index)
	var tap_plan := _mana_cost_plan(pid, inst, index)
	if tap_plan.is_empty():
		return ""   # the engine's own words
	if _wants_mana_by_hand(_by_hand_click):
		return MANA_COSTS_MANA % [inst.data.card_name, ability.cost.text]
	_run_plan_noted(pid, tap_plan, ability.cost, 0, game.ability_mana_usage_keys(inst), Callable())
	return ""


## The floating composition the held-open cast was last priced against.
## Converters can change colors/restrictions without changing the total.
var _paying_pool: Array = []

## The double-click is waiting on a mana question (Fellwar Stone's colour)
## before it can finish — see [method _auto_tap_for_pending] — and the
## pool as it stood when the question was put, so [method _resume_auto_tap]
## can tell an answer (the pool grew) from a cancel (it did not).
var _auto_resume := false
var _auto_hold_pool: Array = []


## The question the double-click ran into is gone: finish what it started.
## An ANSWER left the Stone's mana floating, and the gesture plans again
## from there (the floating mana is a free source, the Stone is tapped and
## out of the list) and submits the cast; a CANCEL left the pool as it
## was, so the plan is short by that pip and the cast is submitted as it
## stands — the engine's unpaid refusal parks it in
## [constant Mode.PAYING] for the player to finish by hand.
func _resume_auto_tap() -> void:
	if not _auto_resume or game.awaiting_choice != null:
		return
	_auto_resume = false
	if _pending_card == null:
		return
	if _payment_pool_state() != _auto_hold_pool:
		_auto_tap_for_pending()
	else:
		_submit_pending()


func _payment_pool_state() -> Array:
	var pool := game.players[_pending_pid].mana_pool
	return [pool._mana.duplicate(), pool._restricted.duplicate(true)]


# ---------------------------------- CHOOSING THE MANA BY HAND (issue #24) --
#
# GITHUB ISSUE #24, 2026-12-08: *"If I cast the Dark Ritual first, the game
# uses all 3 BBB to cast the specter. In the original game this is issue is
# possible to avoid because you can double-click any spell or ability to
# auto-tap ... or single-click to allow for manual mana selection."* Here a
# single click has always let floating mana pay first ([method
# _submit_pending] hands the engine the whole pool, and [method
# ManaPool.pay] spends the generic from the colour there is most of), so
# the Ritual's {B}{B}{B} all went into a {1}{B}{B} Specter.
#
# THE OWNER'S PICK: an Options switch, `Choose mana by hand`, OFF by
# default ([method Settings.choose_mana_by_hand]); off, nothing here
# changes. On — or for one cast, Shift+click on a spell or an ability,
# whatever the switch says — a single click begins a cast that PICKS ITS
# MANA ([member _by_hand]): it waits in [constant Mode.PAYING] even when
# the pool could pay, with all the floating mana SET ASIDE in the pool
# ([method ManaPool.set_aside_all]), where no payment reaches it. What
# the player gives the cast pays: a land or any source tapped (its mana
# goes into the pool as ever, where the cast now sees it), and the pool's
# colours one at a time — a click on a colour's row of the mana panel,
# or `Spend 1 mana: <colour>` on its menu (`@MENU_MANAPOOL`; `Duel.hlp`,
# **Mana Pool**: *"click on the area next to the appropriate color button
# … to apply that mana one at a time. To use all of a particular color,
# double-click in the area representing that color."*). Before each try,
# mana the bill cannot use goes back aside ([method
# ManaPool.set_aside_excess]), so the pool panel — which shows only the
# mana set aside while such a cast waits — never hides mana the cast did
# not take. A double-click on the card gives everything back and pays
# automatically as it always has ([method _auto_cast]); Escape drops the
# cast and gives everything back, tapped mana floating as ever. A held
# cost question (a creature to sacrifice) keeps the mana aside until it
# is answered, so the replayed cast still pays from what was given.
# At an SGManalink table the referee sets the mana aside instead (protocol
# 34): SgDuelView overrides this block's helpers.

## The pending cast picks its mana by hand (see above).
var _by_hand := false
## The click being handled held Shift: read by the cast or menu it opens.
var _by_hand_click := false
## The seat whose pool has mana set aside by this screen, or -1.
var _mana_aside_pid := -1
## A cost question of a cast paid by hand holds its mana aside until it is
## answered (see above).
var _aside_waits_question := false
## What the waiting cast had been given at the last try, by color: what the
## pool holds beyond it, a tap has made since ([method ManaPool.hold_spare]).
var _given := {}

## The mana panel's six rows, top to bottom ([method _mana_column]) — also
## the order of `@MENU_MANAPOOL`'s first six spends.
const POOL_ROWS: Array[int] = [Mtg.ManaColor.B, Mtg.ManaColor.U, Mtg.ManaColor.G,
	Mtg.ManaColor.R, Mtg.ManaColor.W, Mtg.ManaColor.C]
## One row of the mana panel, in its pixels ([method _mana_column]'s 30.5
## at its 0.85 scale), and where the first row begins.
const POOL_ROW_STEP := 30.5 * 0.85
const POOL_ROW_TOP := 2.0
## `@MENU_MANAPOOL`'s seventh spend: the artifact mana.
const POOL_MENU_ARTIFACT := 6
## THE POOL ASKS BY ITSELF when it leaves a choice (GitHub issue #64,
## 2027-01-01: a Forest and a Mountain tapped, the green meant for a
## Candelabra's {1}, and the red spent): more mana than the bill, and two
## colors or more that could pay its generic part ([method
## ManaPool.choice_left]). Then a single click waits as 1997's did, the switch
## off too: what there is no choice about is given at once, as `charge_mana`
## gave it, and the player gives the rest. A pool spent whole, one color, a
## double-click: paid by itself as ever.
var _pool_asked := false
## The pending cast pays by itself: the double-click's word.
var _pays_by_itself := false
## The bar's note while the pool asks ([method _paying_prompt]).
const POOL_ASKS_NOTE := "click a color in your mana pool"


## The choice the pool leaves the pending cast ([method
## ManaPool.choice_left]), {} when it is not asked. Not under a substitution
## or a North Star charge, which decide what pays.
func _pool_choice() -> Dictionary:
	if _by_hand or _pays_by_itself or _pending_card == null:
		return {}
	var player: MtgPlayer = game.players[_pending_pid]
	if not player.mana_substitutions.is_empty() or player.any_color_spells > 0:
		return {}
	var payment := _pending_payment()
	return {} if payment.is_empty() else player.mana_pool.choice_left(payment["cost"],
		int(payment["extra"]), payment["usage"])


## Begin paying by hand where the pool leaves a choice, its own part given.
func _ask_the_pool() -> void:
	var choice := _pool_choice()
	if choice.is_empty():
		return
	_by_hand = true
	_pool_asked = true
	_set_mana_aside()
	var pool: ManaPool = game.players[_pending_pid].mana_pool
	var usage: Array = _pending_payment()["usage"]
	for color: int in choice["own"]:
		for unit in int(choice["own"][color]):
			pool.take_back(color, usage)
	_given = pool.open_mana()


## The frames around the mana panel's rows, lit yellow on the colors a click
## gives while a cast waits for them ([method _picks_from_pool]): what a card
## that can pay wears, and a stop for the controller ([PadTable]).
var _pool_frames: Array[Panel] = []


func _pool_frame(pid: int, color: int, at: Rect2) -> Panel:
	var frame := Panel.new()
	frame.name = "PoolFrame"
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.set_border_width_all(MiniCard.HIGHLIGHT_WIDTH[MiniCard.Highlight.OPTIONAL])
	line.border_color = MiniCard.HIGHLIGHT_COLORS[MiniCard.Highlight.OPTIONAL]
	frame.add_theme_stylebox_override("panel", line)
	frame.position = at.position
	frame.size = at.size
	frame.mouse_filter = Control.MOUSE_FILTER_PASS   # the click is the panel's
	frame.set_meta(&"pad_target", true)   # PadControls.TARGET_META
	frame.set_meta(&"pool", [pid, color])
	frame.hide()
	_pool_frames.append(frame)
	return frame


func _light_pool_frames() -> void:
	for i in range(_pool_frames.size() - 1, -1, -1):
		if not is_instance_valid(_pool_frames[i]):
			_pool_frames.remove_at(i)
			continue
		var row: Array = _pool_frames[i].get_meta(&"pool")
		_pool_frames[i].visible = _picks_from_pool(row[0]) \
			and game.players[row[0]].mana_pool.aside_of(row[1]) > 0


## The mana panel's hover line while a cast waits for mana chosen by hand.
const POOL_PICK_TOOLTIP := "Click a color to pay with one of its mana; double-click to pay with all of it."


## Does a cast begun now pick its mana by hand? The Options switch, or
## Shift held on the click ([param shift] for one a menu recorded). An
## SGManalink table reads it in SgDuelView (protocol 34).
func _wants_mana_by_hand(shift := false) -> bool:
	if _network_opponent():
		return false
	return shift or _by_hand_click or Input.is_key_pressed(KEY_SHIFT) \
		or Settings.choose_mana_by_hand()


## Is the pending cast paid by hand right now?
func _paying_by_hand() -> bool:
	return _by_hand and _pending_card != null and not _network_opponent()


## Give the engine only the mana given to the cast: the first time, set
## the whole pool aside; after that, set aside again whatever the bill
## cannot use. A seat whose mana pays by substitution (Sunglasses of Urza,
## North Star) keeps what it gave: the substitution decides what pays.
func _set_mana_aside() -> void:
	var player: MtgPlayer = game.players[_pending_pid]
	if _mana_aside_pid != _pending_pid:
		_return_mana_aside()
		player.mana_pool.set_aside_all()
		_mana_aside_pid = _pending_pid
		_given = {}
		return
	if not player.mana_substitutions.is_empty() or player.any_color_spells > 0:
		return
	var payment := _pending_payment()
	if not payment.is_empty():
		if player.mana_pool.hold_spare(_given, payment["cost"], payment["usage"]):
			_pool_asked = true      # the bar says to click a color
		player.mana_pool.set_aside_excess(payment["cost"], int(payment["extra"]),
			payment["usage"])
		_given = player.mana_pool.open_mana()


## Give back everything this screen set aside.
func _return_mana_aside() -> void:
	if _mana_aside_pid >= 0 and game != null and _mana_aside_pid < game.players.size():
		game.players[_mana_aside_pid].mana_pool.return_aside()
	_mana_aside_pid = -1
	_aside_waits_question = false


## The mana set aside, as floating planner rows: what [method
## _pending_is_reachable] counts as in reach. None while nothing is aside.
func _aside_rows() -> Array:
	var rows: Array = []
	if _mana_aside_pid < 0 or _mana_aside_pid != _pending_pid:
		return rows
	var buckets := game.players[_mana_aside_pid].mana_pool.aside_buckets()
	for home in buckets:
		for color in buckets[home]:
			for unit in int(buckets[home][color]):
				rows.append([null, ASIDE_UNIT_BASE + rows.size(), int(color), 1, 0,
					String(home), 0, 0])
	return rows


## Where [method _aside_rows]' unit numbers start, clear of the pool's own.
const ASIDE_UNIT_BASE := 200000


## May [param pid]'s mana panel give mana to the waiting cast now?
func _picks_from_pool(pid: int) -> bool:
	return mode == Mode.PAYING and _paying_by_hand() and pid == _pending_pid \
		and _mana_aside_pid == pid and game.awaiting_choice == null and not _modal_open()


## Give the waiting cast one mana of [param color] from the pool — with
## [param every], all of it the cast can use — and try the cast again.
func _give_floating(color: int, every := false) -> void:
	if not _picks_from_pool(_pending_pid):
		return
	var payment := _pending_payment()
	if payment.is_empty():
		return
	var pool: ManaPool = game.players[_pending_pid].mana_pool
	var given := false
	for unit in pool.aside_of(color):
		if not pool.take_back(color, payment["usage"]):
			break
		given = true
		if not every:
			break
	if given:
		_given = pool.open_mana()      # a click says what pays
		_retry_payment()
		_refresh()


## `Spend 1 mana: artifact`: one mana restricted to artifact spells.
func _give_artifact_mana() -> void:
	if not _picks_from_pool(_pending_pid):
		return
	var artifact: Dictionary = game.players[_pending_pid].mana_pool.aside_buckets() \
		.get("artifact", {})
	for color in artifact:
		if int(artifact[color]) > 0:
			_give_floating(int(color))
			return


# ------------------------------------------- THE AUTO-CAST (§6.20c) --
#
# THE OWNER'S PLAYTEST, 2026-09-03: *"If you double-click a spell with a
# yellow name that can be cast, suitable lands should auto-tap and the card
# is cast quickly."*
#
# IT IS 1997's OWN GESTURE, named twice in the shipped help file.
# `Duel.hlp`, topic **Hands**: *"if you are not in one of those situations
# and don't care to manage your mana, you can AUTO-CAST a spell by
# DOUBLE-CLICKING on it. This is a convenient shortcut, but keep in mind
# that you momentarily give up control over which of your mana is used…
# If you double-click to auto-cast an X spell, ALL of the mana you have
# available in your pool and from land sources will be put into that
# spell."* Topic **Spells** says it again and adds the order of operations:
# *"Alternatively, you can double-click on a card in your hand to auto-cast
# it. The casting cost is taken from your available MANA SOURCES
# automatically… If the spell is a targeted one, you need to choose a
# target."* So the auto-cast automates the MANA and only the mana — the
# targets are still the player's, and so is a modal spell's mode.
#
# The Tier 2 decompilation names the routine it called and its default
# flags: `try_to_pay_for_mana_by_autotapping(player, &amt, &v46,
# AUTOTAP_NO_CREATURES|AUTOTAP_NO_ARTIFACTS|AUTOTAP_NO_DONT_AUTO_TAP|
# AUTOTAP_NO_NONBASIC_LANDS, v47)` at `Magic.exe:0x42e26b`, replaced by
# `shandalar-src/src/patches/patch_autotap_artifacts_and_creatures.pl`,
# which introduces itself as *"the logic for human left-double-click mana
# autotapping"*. Ours plans over every source [ManaPlanner] can pay for —
# Manalink's widened set rather than 1997's basics-only one, which is the
# same choice the AI seat already made — minus the one exclusion the 1997
# player controls, [member _no_auto_tap].


## Auto-cast [param inst] — the second click of a left double-click on a
## card in hand.
func _auto_cast(inst: CardInstance) -> void:
	if game == null or game.game_over or _toss_active or _question_holds_duel():   # duel 3
		return
	# A potential draw's double-click is its single click, already taken.
	if PotentialDrawCards.is_potential_draw(inst):
		return
	if inst.zone != Mtg.Zone.HAND or not _is_human(inst.owner_id):
		return
	if not _may_see_hand(inst.owner_id):
		return
	if inst.is_land():
		# *"If you have a land in your hand, click on it to put it into
		# play. You can also double-click, but the effect is the same."*
		return
	if _pending_card != inst:
		# The first click did not leave this card pending — it was refused,
		# or it is already on the chain, or a popup swallowed it. Start the
		# cast now rather than second-guessing which.
		if mode != Mode.NORMAL or _modal_open() or _pending_card != null:
			return
		# The gesture is a CAST, so a card with a second hand action
		# (Circling Vultures) goes straight to the cast chain.
		_start_cast(inst)
		if _pending_card != inst:
			return
	# THE GESTURE PAYS AUTOMATICALLY, under `Choose mana by hand` too (issue
	# #24): what was set aside comes back, and the pool pays first as ever.
	_pays_by_itself = true
	_pool_asked = false
	if _by_hand:
		_by_hand = false
		_return_mana_aside()
	# THE X QUESTION IS ANSWERED BY THE GESTURE: "all of the mana you have
	# available in your pool and from land sources". The dialog's own spin
	# is filled to that number and confirmed, so the per-target arithmetic,
	# the target count and the slot rebuild all still run through
	# [method _on_x_confirmed] and cannot drift from the typed answer.
	if _x_dialog != null and _x_spin != null:
		# A double click may spend available mana, never all of a player's
		# life. Fire Covenant always keeps its explicit payment question.
		if _pending_ability_index < 0 and _pending_card.data.additional_life_is_x: return
		# ...nor a count of the player's permanents or cards (Infernal
		# Harvest's Swamps): an object-counted X is always asked — and so is
		# a printed {X} that counts cards as well (campaign w5-11: Abandon
		# Hope's "discard X cards").
		if not _object_x_groups().is_empty() or _object_x_cap() >= 0: return
		var budget := _auto_x_budget()
		_x_spin.max_value = maxi(budget, int(_x_spin.max_value))
		_x_spin.value = budget
		_on_x_confirmed()
	if _pending_card != inst:
		return          # the X answer finished or abandoned the cast
	if _modal_open():
		return          # a mode or a tutor pick is the player's to make
	# NOTHING TO AIM AT, NOTHING TAPPED (campaign w5-5). The X the gesture
	# chose can leave the slot empty — a Detonate for all the mana there is
	# facing no artifact of that mana value — and the lands used to be
	# tapped first and the cast found unaimable after: mana that burns
	# under the 1997 rules. The cast stays open for Cancel or another X.
	if not _open_slot_aimable():
		_set_prompt(NO_TARGET_PROMPT % inst.data.card_name)
		_refresh()
		return
	# NOT WITHOUT PRIORITY (campaign w5-6). A player may reach for a card
	# while the other seat finishes its beat ([method _start_cast]); the
	# gesture's taps wait until priority is theirs ([method
	# _release_held_cast]), so a cast the opponent's answer makes illegal
	# leaves no mana floating to burn.
	if game.priority_player != _pending_pid:
		_auto_tap_deferred = true
		_refresh()
		return
	_auto_tap_for_pending()
	_refresh()


## The bar's line for a cast with nothing to aim at (campaign w5-5).
const NO_TARGET_PROMPT := "%s has no legal target."
## The ability menu's hover line on an ability greyed for the same reason
## (campaign 2026-10-12, r1-3).
const NO_TARGET_TOOLTIP := "That ability has no legal target."


## Has the targeting slot now open anything to take — or does it want
## nothing (an optional slot, or no slot open)? Asked at the pending X with
## the earlier slots' picks in hand ([method _aim_targets]).
func _open_slot_aimable() -> bool:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return true
	var slot: Dictionary = _pending_slots[_pending_slot]
	if int(slot["min"]) <= 0 and int(slot["divided"]) <= 0:
		return true
	var earlier: Array = []
	for index in _pending_slot:
		earlier.append_array(_pending_groups[index])
	return not _aim_targets(slot["spec"], earlier).is_empty()


## The mana of the largest X the pending cast could pay, the gesture's
## own answer to the X question: *"ALL of the mana you have available in
## your pool and from land sources"* (`Duel.hlp`, topic **Hands**). The
## auto-tapper leaves a LOCKED land alone, so this asks the shared budget
## with [member _no_auto_tap] taken out — the one way it differs from the
## bound [method _open_x_dialog] prints, which the player answers by hand.
func _auto_x_budget() -> int:
	var cost: ManaCost = _pending_card.data.cost
	if _pending_ability_index >= 0:
		cost = _pending_card.cur_activated_abilities[_pending_ability_index].cost
	var budget := _x_budget(_no_auto_tap)
	if _pending_ability_index < 0 and _pending_card.data.repeated_additional_cost != "":
		# The spin counts PAYMENTS for this card, as the window's does.
		return _repeat_budget(budget, _no_auto_tap)
	# "ALL of the mana you have" buys no more X than there are targets for
	# (H8-7, the window's own bound — [method _x_target_ceiling]).
	var x_targets := _x_target_ceiling()
	var per_target := _pending_card.data.extra_cost_per_target \
		if _pending_ability_index < 0 else 0
	if x_targets >= 0 and per_target <= 0:
		budget = mini(budget, x_targets * maxi(cost.x_count, 1))
	return budget


## THE ONE X BUDGET, shared by the window and the double-click so the two
## can never disagree about what a point of X costs: the largest X whose
## bill [member _pending_pid] can pay from the mana floating and every
## untapped source a tap can be planned for — minus [param excluded] — in
## the window's units: X times the {X} symbols printed (`per_x`), the mana
## X itself takes.
##
## THE ENGINE WORKS IT OUT ([method MtgGame.max_x], campaign 2026-12-15,
## docs/duel-todo.md §2.5): the bound this screen searched for itself was
## one of two — the LAN referee kept another — and the two were apart from
## each other and from the cast. One function answers both windows now, so
## `(max: %d)` is what [method MtgGame.cast_spell] then takes: a charged
## mana battery counts its counters, a bill that comes to nothing is paid
## (Shifting Wall under a Helm of Awakening read `(max: 0)` here), and
## Soul Burn's black-or-red X is not offered where the pool will not pay it.
##
## It still plans the whole cost at each candidate, rather than counting
## sources, because the coloured pips compete with X for the same lands:
## six Mountains pay Disintegrate's {R} out of one of them and leave five
## for X. The bill is the engine's ([method MtgGame.spell_payment] for the
## CHOSEN payment row, [method MtgGame.ability_payment] for an ability), so
## a buyback row's {3} and Heartstone's floored reduction are in it (Pack 9
## bug pass), and there is no ceiling but the mana (a player's report,
## 2026-11-30).
func _x_budget(excluded: Dictionary) -> int:
	var per_x := 1
	if _pending_ability_index >= 0:
		if _pending_ability_index >= _pending_card.cur_activated_abilities.size():
			return 0   # the ability went while the question was up
		per_x = maxi(_pending_card.cur_activated_abilities[_pending_ability_index].cost.x_count, 1)
	else:
		per_x = maxi(_pending_card.data.cost.x_count, 1)
	return game.max_x(_pending_pid, _pending_card, _pending_ability_index,
		_pending_mode, excluded, _pending_payment_sources(excluded)) * per_x


## The X of a REPEATED additional cost (Taste of Paradise's *"pay an
## additional {1}{G} any number of times"*) counts PAYMENTS, not mana, so
## the generic [param budget] is only a ceiling on it: count up the
## payments the same sources (minus [param excluded]) still plan for,
## each priced by the engine's own bill ([method MtgGame.spell_payment]).
## Shared by the window and the double-click for [method _x_budget]'s
## reason — before it was, the gesture handed the spin the raw generic
## budget, and seven Forests bought "3 additional payments" of a ten-mana
## bill the auto-tapper could not meet.
func _repeat_budget(budget: int, excluded: Dictionary) -> int:
	var src := _pending_x_sources(excluded)
	var repeat_count := 0
	while repeat_count <= budget:
		var payment := game.spell_payment(_pending_pid, _pending_card.data,
			repeat_count + 1, 1, _pending_card, _pending_mode)
		if ManaPlanner.plan_from(src, payment.cost, payment.extra, payment.usage).is_empty():
			break
		repeat_count += 1
	return repeat_count


## Tap what the pending cast costs and submit it. The plan is built against
## the payment the ENGINE will demand ([method MtgGame.spell_payment] /
## [method MtgGame.ability_payment]), so it cannot ask for the wrong
## colours or the wrong total.
##
## A plan that comes up short leaves the cast in [constant Mode.PAYING]
## with whatever it did produce floating, and the player finishes it by
## hand — which is the same place a single click leaves them, so the
## gesture can never cost them the cast.
##
## A SOURCE THAT ASKS holds the gesture, not the cast (2026-09-17). Since
## 2026-11-11 the plan tells a Fellwar Stone the colour it priced, so the
## Stone's *"What kind of mana?"* no longer reaches the gesture; any tap
## that still asks a question holds it the same way: the engine holds the
## duel open for the answer, and the cast is neither submitted (the engine
## would refuse it — *"waiting for a choice"* — and the refusal dropped
## it, leaving the mana already made to burn) nor abandoned: it waits in
## [member _auto_resume] and [method _refresh] picks it up once the
## question is gone, tapping the rest or, after a cancel, leaving the
## player in [constant Mode.PAYING] as a short plan does.
func _auto_tap_for_pending() -> void:
	if _pending_card == null:
		return
	var payment: Dictionary
	if _pending_ability_index < 0:
		# The chosen targets ride along: a spell aimed at a Kaervek's Torch
		# costs {2} more (Pack 8, [method MtgGame.targets_surcharge]), and
		# both the mana the cast waits for and the double-click's taps
		# have to include it.
		payment = game.spell_payment(_pending_pid, _pending_card.data,
			_pending_x, maxi(_flatten_pending_targets().size(), 1), _pending_card, _pending_mode,
			_flatten_pending_targets())
	else:
		payment = game.ability_payment(_pending_pid, _pending_card,
			_pending_ability_index, _pending_x)
	var rows := ManaPlanner.spare_the_hand(game, _pending_pid,
		_pending_x_sources(_no_auto_tap), _pending_card)
	var tap_plan := ManaPlanner.plan_from(rows,
		payment["cost"], int(payment["extra"]), payment["usage"])
	if _pending_has_x():
		# A charged battery the X was counted with (campaign 2026-12-15, X1)
		# spends the fewest counters that pay, unasked — as the engine's own
		# payments spend it ([method MtgGame.counted_plan]).
		tap_plan = game.counted_plan(_pending_pid, tap_plan, rows,
			payment["cost"], int(payment["extra"]), payment["usage"])
	_open_payment_bracket()   # campaign w7-5: the taps' triggers wait for the cast
	if not _run_plan_noted(_pending_pid, tap_plan,
			payment["cost"], int(payment["extra"]), payment["usage"],
			(func(card: CardInstance) -> bool: return _pending_card != card).bind(_pending_card)):
		_auto_resume = true
		_auto_hold_pool = _payment_pool_state()
		return
	# Targets still to pick? Then the mana is all this gesture owed and the
	# targeting loop takes over ("If the spell is a targeted one, you need
	# to choose a target"). Otherwise finish the cast.
	if mode == Mode.PAYING or _pending_slot >= _pending_slots.size():
		_submit_pending()


## THE DOUBLE-CLICK'S TAPS ARE NOTED AS A CLICK'S ARE (the bug campaign of
## 2026-12-16, hduel-1). [method ManaPlanner.run_plan] for the gesture
## ([method _auto_tap_for_pending], the one place it taps — its deferred and
## resumed taps come through it too): the same loop, step for step, but with
## Options' `Take back mana` on each step's tap goes through [method
## _note_tap], so Cancel gives the canceled spell's lands back and a click
## takes one back, as for the lands a player clicks. A tap that did more
## than add mana (a battery's counters, City of Brass) stands, as a click's
## does. With the switch off it is the planner's own loop, untouched.
func _run_plan_noted(pid: int, tap_plan: Array, bill: ManaCost, extra: int,
		usage_keys: Array, settled: Callable) -> bool:
	if not _takeback_on():
		return ManaPlanner.run_plan(game, pid, tap_plan, bill, extra, usage_keys, settled)
	for step in tap_plan:
		if bill != null and ManaPlanner.pool_covers(game, pid, bill, extra, usage_keys):
			return true
		if settled.is_valid() and bool(settled.call()):
			return true
		if step[0] != null:
			_note_tap(pid, step[0], int(step[1]), ManaPlanner.run_step.bind(game, pid, step))
			if game.awaiting_choice != null:
				return false
	return true


## The pool moved while a cast is waiting on it: try the cast again. Called
## from [method _refresh], which is where every mana source's `tap_for_mana`
## lands (through `state_changed`), so it does not matter WHICH door the
## mana came through — a land click, the ability menu, a mana ability with
## a colour choice.
func _retry_payment() -> void:
	if mode != Mode.PAYING or _pending_card == null:
		return
	# NOT UNDER A HELD QUESTION (campaign 2026-10-12, r1-1). A mana source
	# that asks (Fellwar Stone's "What kind of mana?") holds the duel open;
	# a cast submitted under it is refused — "waiting for a choice" — and
	# that refusal, not being an unpaid one, DROPPED the cast with the mana
	# already made floating. The answer moves the pool and the next redraw
	# retries; a double-click waiting on it resumes in [method
	# _resume_auto_tap]. (While every announcement redrew at once the
	# intermediate redraws happened to step around this; one redraw per
	# frame does not, and neither did private hotseat.)
	if game.awaiting_choice != null or _auto_resume:
		return
	var now := _payment_pool_state()
	if now == _paying_pool:
		return
	_paying_pool = now
	_submit_pending()


## The ONE spell a counter can only be aimed at, or null (§3.3).
##
## s30's `autoCounterTarget` (`duel.go:2006-2041`, pinned by
## `duel_counter_target_test.go`): *"the single valid target for a spell
## that targets a spell on the stack (e.g. Counterspell) when the opponent
## has exactly one such spell there. This spares the player from manually
## picking the only sensible target when countering a lone opposing
## spell."* With two or more, targeting opens normally.
##
## THREE CONDITIONS, all s30's, and each one is load-bearing:
##  1. the slot's kind is [constant TargetSpec.Kind.SPELL] — s30 gates on
##     `*mage.SpellOnStackTarget` and nothing else. It is NOT generalised
##     to "any slot with one legal target": a Terror aimed at the board's
##     only creature would then fire without the player ever seeing the
##     targeting cursor, and there is no undo after a cast. The chain is
##     the one zone where the target is already named on screen, in its own
##     window, which is why it is safe to skip the aiming step there.
##  2. the slot wants exactly one — a divided or any-number slot has a
##     count to choose even with one candidate.
##  3. the OPPONENT controls exactly one legal chain object. s30 skips
##     everything else (`item.Controller != oppName` is a `continue`), so
##     your OWN spells are neither counted nor eligible: countering your
##     own is legal — Counterspell says "target spell", not "target spell
##     an opponent controls" — but it is never what "the only sensible
##     target" means, and a shortcut that guessed it would be countering
##     the player's own play for them.
##
## [constant TargetSpec.Kind.SPELL_OR_PERMANENT] — the Laces — is left out
## for the same reason as (1): its candidates are mostly on the
## battlefield, so "the only one" is not a chain object at all.
func _lone_counter_target(slot: Dictionary) -> TargetRef:
	var spec: TargetSpec = slot["spec"]
	if spec.kind != TargetSpec.Kind.SPELL:
		return null
	if int(slot["min"]) != 1 or int(slot["max"]) != 1:
		return null
	if int(slot["divided"]) > 0:
		return null
	var foe := game.opponent_of(_pending_pid)
	var only: TargetRef = null
	for item in game.stack:
		if item.controller != foe:
			continue
		var ref := TargetRef.card(item.card)
		if not _aim_legal(spec, ref):
			continue
		if only != null:
			return null   # two or more: the player chooses
		only = ref
	return only


# THE AIM AT THE X BEING PAID (campaign w5-2). "Target artifact with mana
# value X" (Detonate), "target spell with mana value X" (Spell Blast),
# Gorilla Shaman's and Kaervek's Purge's: the X is part of the targeting
# restriction (CR 115.4, 601.2c), and the engine's filters read it through
# [method MtgGame.casting_x] — which the picker never fed, so every target
# was judged at X = 0 and a Detonate for 2 could not be aimed at a
# two-drop. Every legality the targeting loop asks goes through these
# three, with the pending action's own X proposed for the length of the
# question ([method MtgGame.target_legal_at] and its twins).

## Is [param ref] legal for [param spec] at the pending action's X?
func _aim_legal(spec: TargetSpec, ref: TargetRef, earlier: Array = []) -> bool:
	return game.target_legal_at(spec, ref, _pending_card, _pending_x, earlier)


## Every legal target of [param spec] at the pending action's X.
func _aim_targets(spec: TargetSpec, earlier: Array = []) -> Array[TargetRef]:
	return game.legal_targets_at(spec, _pending_card, _pending_x, earlier)


## Why [param ref] is not legal for [param spec] at the pending X, or "".
func _aim_refusal(spec: TargetSpec, ref: TargetRef, earlier: Array = []) -> String:
	return game.target_refusal_at(spec, ref, _pending_card, _pending_x, earlier)


func _try_take_target(ref: TargetRef) -> void:
	if _pending_slot >= _pending_slots.size():
		return
	var slot: Dictionary = _pending_slots[_pending_slot]
	var spec: TargetSpec = slot["spec"]
	var earlier: Array = []
	for index in _pending_slot: earlier.append_array(_pending_groups[index])
	if spec.compare_within_group: earlier.append_array(_pending_groups[_pending_slot])
	var why := _aim_refusal(spec, ref, earlier)
	if why != "":
		# @PROMPT_ILLEGALTARGET, UIStrings.txt:1145 — "Illegal target."
		# and "Illegal target (%s)." with the reason in the brackets, and
		# the reason is one of `@PROMPT_ILLEGALTARGETWHY`'s 29 words
		# ([constant TargetSpec.WHY], §6.10). It used to be the spec's own
		# DESCRIPTION, i.e. the requirement — but the requirement is the
		# sentence the player is already reading in the prompt above
		# ("Select target creature."), so repeating it told them nothing.
		# The original puts what is WRONG in the brackets instead.
		_set_prompt("Illegal target (%s)." % why)
		return
	# ALREADY PICKED → TAKE IT BACK (§3.1, s30 `selectTarget`
	# `duel.go:2248-2266`, pinned by its `duel_targeting_test.go:20-91`).
	# This used to refuse the click with @CUECARD_SMALLCARD entry 7's "Is a
	# target, can't target again", which is the right SENTENCE — it is the
	# cue card the original prints under a card that is already a target —
	# but the wrong ACTION: it made a misclick cost the whole cast, on a
	# screen that until now had no Cancel button to recover with either.
	# The cue card belongs on the card (§6.15); the click belongs to the
	# player.
	#
	# s30's other branch — "at a maximum of one, a new click REPLACES the
	# previous choice" — has no counterpart here and needs none:
	# [method _advance_pending] closes a slot the instant its maximum is
	# met, so a one-target slot is never still open to re-click. Replacing
	# only ever mattered because s30 holds every selection open until Done.
	var group: Array = _pending_groups[_pending_slot]
	# A DIVIDED SLOT: one click is one POINT (§6.14). Clicking the same
	# creature twice gives it two damage rather than taking the choice
	# back — `@PYROTECHNICS` is a `Select (2nd of 4)` loop, and the
	# original's loops have no deselect in them (the combat division,
	# §1.4, is the same gesture). Cancel is the way out of a misclick.
	var divided: int = int(slot["divided"])
	if divided > 0:
		for chosen in group:
			# TargetRef.same_object covers the whole union (players, cards
			# and damage packets) — comparing instance_id by hand made two
			# different packets look identical (§6.8).
			if chosen.same_object(ref):
				chosen.amount += 1
				_advance_pending()
				return
		ref.amount = 1
		group.append(ref)
		_advance_pending()
		return
	for i in group.size():
		var chosen2: TargetRef = group[i]
		if chosen2.same_object(ref):
			group.remove_at(i)
			_advance_pending()   # re-prompts with the lower count
			return
	group.append(ref)
	_advance_pending()


## Close a variable-count slot once its minimum is satisfied (the Done
## button doubles as "that's all my targets").
func _finish_target_slot() -> void:
	if _pending_slot >= _pending_slots.size():
		return
	var slot: Dictionary = _pending_slots[_pending_slot]
	# A division has no Done: it submits itself when the last point lands
	# (§6.14), so the button can only say what is still owed.
	var total: int = slot["divided"]
	if total > 0 and _points_dialled(_pending_slot) < total:
		_set_prompt(_divided_prompt(slot, _pending_slot))
		return
	if _pending_groups[_pending_slot].size() < int(slot["min"]):
		_set_prompt("%s needs at least %d target(s)" % [
			_pending_card.data.card_name, slot["min"]])
		return
	_pending_slot += 1
	_advance_pending()


## Flatten the slot groups into the flat ref list the engine takes.
##
## A DIVIDED slot's shares are already on the refs: the player dialled
## them one click at a time through [method _divided_prompt]. This used to
## spread the total as evenly as it would go, and carried a shortcut
## marker saying so; the marker and its `docs/ROADMAP.md` row are both
## gone, and what lifted them was finding the original's own dial —
## `@PYROTECHNICS` (`Program/prompts.txt:698`), §6.14.
func _flatten_pending_targets() -> Array:
	var out: Array = []
	for group in _pending_groups:
		out.append_array(group)
	return out


## How many points of a divided slot's total are dialled in so far.
func _points_dialled(index: int) -> int:
	var spent := 0
	for ref in _pending_groups[index]:
		spent += maxi(ref.amount, 1)
	return spent


## THE DIVIDED-DAMAGE DIAL — `@PYROTECHNICS` (`Program/prompts.txt:698`),
## four entries and every one of them a whole prompt:
##
##     Select (1st of 4) target creature or player.
##     Select (2nd of 4) target creature or player.
##     Select (3rd of 4) target creature or player.
##     Select (4th of 4) target creature or player.
##
## **This is what `docs/duel-todo.md` §6.14 was looking for**, and it is
## not a dialog: *"N damage divided as you choose"* is a CLICK LOOP, one
## click per point, the same gesture as `@PROMPT_RESOLVECOMBAT`'s
## `%d points left` (§1.4). The table hardcodes four because Pyrotechnics
## divides exactly four; the form generalises to any total.
##
## The ordinal is the original's own: literal `1st` / `2nd` / `3rd` / `4th`
## in the string table, so the numbers are spelled the English way rather
## than as `(1 of 4)`.
func _divided_prompt(slot: Dictionary, index: int) -> String:
	var spec: TargetSpec = slot["spec"]
	var total: int = slot["divided"]
	return "Select (%s of %d) %s." % [
		_ordinal(_points_dialled(index) + 1), total, spec.description]


## `1st`, `2nd`, `3rd`, `4th`… — the suffixes `@PYROTECHNICS` writes out.
static func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


## [param cast] says the pending spell was SUBMITTED and accepted: its
## tutor pick, if any, stays parked for the resolution that will ask for
## it. Every other way out of the chain abandons the cast and the pick.
func _clear_pending(cast := false) -> void:
	# An announcement abandoned with its mana half paid closes its bracket:
	# what that mana triggered goes on the stack now (campaign w7-5). A
	# cast that went through has closed it already — a no-op then. Closed
	# LAST, once nothing is pending: the engine refreshes the table from
	# inside, and a refresh that still saw the cast would retry it.
	var bracket_pid := _pending_pid if _pending_card != null and not _network_opponent() else -1
	mode = Mode.NORMAL
	_close_mode_overlay()
	# ...AND THE CAST'S OTHER TWO WINDOWS (gap review 2026-11-10, r3-3): the
	# X question and the tutor picker ask about the cast this drops, and
	# the duel's verdict ([method _on_game_over]) left both standing over
	# the End of Duel window.
	if _x_dialog != null:
		if is_instance_valid(_x_dialog):
			_x_dialog.dismiss()
		_x_dialog = null
	_close_search_dialog()
	_pending_card = null
	_pending_specs = []
	_pending_slots = []
	_pending_groups = []
	_pending_slot = 0
	_auto_slots = PackedInt32Array()
	_pending_targets = []
	_pending_mode = 0
	_pending_target_count = -1
	_paying_pool = []
	_auto_resume = false
	_await_priority = false
	_auto_tap_deferred = false
	# Mana set aside for a cast paid by hand comes back (issue #24) — once
	# its cost question is answered, if the cast is held on one.
	_by_hand = false
	_pool_asked = false
	_pays_by_itself = false
	if _mana_aside_pid >= 0:
		if cast and game.awaiting_choice != null:
			_aside_waits_question = true
		else:
			_return_mana_aside()
	# A parked-but-uncast tutor pick must not leak into the next search.
	if not cast and _humans.has(_pending_pid):
		_humans[_pending_pid].preselect("")
	_set_target_cursor(false)
	if bracket_pid >= 0:
		game.end_announcement(bracket_pid)


## `Input.set_custom_mouse_cursor` is PROCESS-GLOBAL: begin targeting,
## right-click away, Concede → Yes, and the crosshair used to outlive the
## freed screen for the rest of the session (2026-09-02). The screen puts
## the system cursor back on its way out, whichever way it leaves.
func _exit_tree() -> void:
	if _thinking:
		# Gone before its decision ended: the decision is waited for, and
		# what it raised is not drawn by a screen out of the tree.
		_end_thought(false)
	# A duel left before its verdict is "left unfinished" in the players'
	# records, never a loss ([DuelRecordBook]) — read only once the
	# computer's thought has ended, so the game is not read under it.
	DuelRecordBook.duel_left(self)
	_claim_window_close(false)   # smoothness 2026-12-07, duel 6: as it was found
	_disarm_upright(true)   # campaign 2026-12-18: the window goes back sideways
	Subgame.drop(game)   # a sub-battle left unfinished goes with the screen
	if _public_archive != null:
		_public_archive.close()
		_public_archive = null
	if _target_cursor_active:
		_set_target_cursor(false)


## Whether the crosshair is the pointer right now — kept so the teardown
## above never touches a cursor some other screen owns.
var _target_cursor_active := false


## Swap in the original 1997 targeting cursor (first 61x61 frame of
## Target.pic) while picking targets; restore the system cursor after.
## AT ITS ONE, NORMAL SIZE (the owner, 2026-11-10: "the target icon … is
## too large (2x approx)", "remove high res switch, use normal size"): the
## 1997 frame's own 61 pixels, worn by the 2x skin too — the system draws a
## cursor in screen pixels, so a 2x picture would be twice the size
## (GameSkin, THE 2x PICTURES). Its colours stay 1997's: Options' `Cursor
## color` is the adventure's pointers' alone.
func _set_target_cursor(active: bool) -> void:
	_target_cursor_active = active
	if not active:
		Input.set_custom_mouse_cursor(null)
		return
	if _target_cursor == null:
		var sheet := GameSkin.texture("target_cursor")
		if sheet == null:
			return
		var cell := Rect2i(0, 0, sheet.get_height(), sheet.get_height())
		_target_cursor = ImageTexture.create_from_image(GameSkin.original(sheet).get_region(cell))
	Input.set_custom_mouse_cursor(_target_cursor, Input.CURSOR_ARROW,
		_target_cursor.get_size() / 2.0)


## Targets for casting: aura target or the spell effects' specs — mirrors
## MtgGame._spell_target_specs (kept in sync; the engine re-validates
## everything anyway, this only drives the picker UI).
func _specs_for_cast(inst: CardInstance, chosen_mode: int) -> Array[TargetSpec]:
	if inst.data.is_aura():
		var out: Array[TargetSpec] = [inst.data.aura_target]
		return out
	var effects: Array = _row_effects(inst, chosen_mode)
	var specs: Array[TargetSpec] = []
	for e in effects:
		if e.target_spec != null and e.target_spec.is_supplied_by_caster():
			specs.append(e.target_spec)
	return specs


## THE EFFECTS ROW [param chosen_mode] OF [param inst] CASTS (Pack 9): a
## mode's own, a printed row's (a buyback row shares its spell's), or —
## for a row a permanent GRANTS (Dream Halls, Aluren), which comes after
## the printed ones — the printed row it is built on
## ([method MtgGame.payment_rows]'s `effects`).
func _row_effects(inst: CardInstance, chosen_mode: int) -> Array:
	var data := inst.data
	if data.is_modal() and chosen_mode >= 0 and chosen_mode < data.modes.size():
		return data.modes[chosen_mode]["effects"]
	if game != null and chosen_mode >= maxi(data.modes.size(), 1):
		var payer := _pending_pid if _pending_card == inst else inst.controller_id
		var rows := game.payment_rows(payer, inst)
		if chosen_mode < rows.size():
			return Dictionary(rows[chosen_mode]).get("effects", data.spell_effects)
	return data.modes[0]["effects"] if data.is_modal() else data.spell_effects


## [method _row_effects] for a definition: the pending card's rows when
## [param data] is the card being cast, else the definition's own.
func _cast_effects(data: CardData, chosen_mode: int) -> Array:
	if _pending_card != null and _pending_card.data == data:
		return _row_effects(_pending_card, chosen_mode)
	if data.is_modal() and chosen_mode >= 0 and chosen_mode < data.modes.size():
		return data.modes[chosen_mode]["effects"]
	return data.modes[0]["effects"] if data.is_modal() else data.spell_effects


## Build one targeting SLOT per targeting effect of the pending cast,
## reading each effect's own count vocabulary (EffectBase.target_range,
## divided_amount) so "X target creatures" / "one or more" / "divided
## among any number" all drive the same picking loop. Auras keep their
## single enchant target.
func _build_target_slots(data: CardData, chosen_mode: int) -> void:
	_pending_slots = []
	_pending_groups = []
	_pending_slot = 0
	_auto_slots = PackedInt32Array()
	if data.is_aura():
		_pending_slots.append({"spec": data.aura_target, "min": 1, "max": 1,
			"divided": 0})
		_pending_groups.append([])
		return
	var effects: Array = _cast_effects(data, chosen_mode)
	var counted := false
	for e in effects:
		# A target the CASTER does not name — an opponent's choice
		# (Preacher, Arena, Nova Pentacle) or the game's roll (Orcish
		# Catapult, Goblin Polka Band, Faerie Dragon) — is the engine's to
		# fill (CR 601.2c, [method TargetSpec.is_supplied_by_caster]), and
		# it takes no ref for it: asking the player for one built a cast the
		# engine refused, "takes N target(s), got M" (campaign w5-1).
		if e.target_spec == null or not e.target_spec.is_supplied_by_caster():
			continue
		var span: Vector2i = e.target_range(_pending_x)
		# `# Targets:` (§6.14): when the X dialog asked how many, the
		# answer IS the count — the surcharge for those targets is
		# already inside the X the player just dialled, so a different
		# number here would not be the cast they paid for. Only the first
		# variable-count slot takes it; no card in the pool has two.
		if not counted and _pending_target_count > 0 and span.y < 0:
			span = Vector2i(_pending_target_count, _pending_target_count)
			counted = true
		# `effect` rides along for a count ANOTHER target sets (Pack 9 —
		# Reap): [method _recount_slot] asks it again once the earlier
		# slots are chosen.
		_pending_slots.append({
			"spec": e.target_spec, "min": span.x, "max": span.y,
			"divided": e.divided_amount_at(game, _pending_card, _pending_x), "effect": e,
		})
		_pending_groups.append([])


## Slots for an ACTIVATED ability, same vocabulary as a spell's.
## [param x_value] feeds X-based counts (the Candelabra's "Untap X target
## lands"); it is 0 on the first build and the real X once the dialog has
## answered, which is why _on_x_confirmed rebuilds.
func _build_ability_slots(ability: ActivatedAbility, x_value := 0) -> void:
	_pending_slots = []
	_pending_groups = []
	_pending_slot = 0
	for e in ability.effects:
		# The caster's targets only — see [method _build_target_slots]
		# (Cuombajj Witches' second target is the opponent's choice).
		if e.target_spec == null or not e.target_spec.is_supplied_by_caster():
			continue
		var span: Vector2i = e.target_range(x_value)
		_pending_slots.append({
			"spec": e.target_spec, "min": span.x, "max": span.y,
			# Pack 10 E7: the source's own total (Serra's Hymn's verses).
			"divided": e.divided_amount_at(game, _pending_card, x_value), "effect": e,
		})
		_pending_groups.append([])


## A TARGET COUNT ANOTHER TARGET SETS (Pack 9 — Reap's "up to X target
## cards from your graveyard, where X is the number of black permanents
## target opponent controls", CR 601.2c): slot [param index]'s min and max
## asked again of [method EffectBase.target_range_at] with the targets the
## slots before it hold, as the engine's TargetPlan reads them. Called as
## the picking reaches the slot, so the count is the chosen opponent's.
## Every other slot is left exactly as it was built.
func _recount_slot(index: int) -> void:
	if index < 0 or index >= _pending_slots.size():
		return
	var earlier: Array = []
	for i in index:
		earlier.append_array(_pending_groups[i])
	var span := _counted_range(_pending_slots[index], earlier)
	if span.x < 0:
		return
	_pending_slots[index]["min"] = span.x
	_pending_slots[index]["max"] = span.y


## [param slot]'s range given the [param earlier] targets, or (-1, -1)
## when its count is not another target's (the slot keeps its own). A
## networked seat reads the referee's table instead (SgDuelView).
func _counted_range(slot: Dictionary, earlier: Array) -> Vector2i:
	var effect: Variant = slot.get("effect")
	if not effect is EffectBase or not (effect as EffectBase).target_count_fn.is_valid():
		return Vector2i(-1, -1)
	return (effect as EffectBase).target_range_at(game, _pending_card, _pending_x, earlier)


## The SearchLibraryEffect a cast would run (null when none) — the UI opens
## the library picker before such casts (see HumanAgent).
func _search_effect_of(data: CardData, chosen_mode: int) -> SearchLibraryEffect:
	var effects: Array = _cast_effects(data, chosen_mode)
	for e in effects:
		if e is SearchLibraryEffect:
			return e
	return null


# ---------------------------------------------------- modal & tutor popups --

## The modal-choice dialog exactly as the reference's Primal Clay screen:
## the ENLARGED CARD on the left, the modes as clickable lines on the
## original Winbk_Bigcard dark panel — now framed and lettered by
## OriginalDialog, so it wears the same bevel, the same rules and the
## same voice as every other popup in the duel.
##
## The header is the 1997 one: `@PROMPT_NEWFULLCARD` (UIStrings.txt:1114)
## is "%s selects:" — the original announces WHO is choosing, then lists
## the choices (Primal Clay's own lines are "Creature type? / 1/6 Wall. /
## 2/2 Creature with flying. / 3/3 Creature.", prompts.txt:670).
func _open_mode_menu(inst: CardInstance) -> void:
	_close_mode_overlay()
	var dialog := OriginalDialog.create("", Vector2(552, 402),
		"big_card_panel")
	_mode_overlay = dialog
	# The enlarged card, left — inside the panel's own bevel, and DOCKED: it
	# lives in the window, as the question's does. Until 2027-01-02 it stood at
	# the examine popup's height, over the Pause window in front of this one.
	var face := CardPreview.new()
	face.docked = true
	face.scale = Vector2(0.9, 0.9)
	face.position = Vector2(18, 12)
	face.show_card(inst)
	dialog.add_child(face)
	# The choice lines, right.
	var lines := dialog.side_column(40, 8)
	var ask := OriginalDialog.label("You select:" if _is_human(inst.controller_id)
		else "%s selects:" % game.players[inst.controller_id].player_name,
		16, true)
	lines.add_child(ask)
	var name_line := OriginalDialog.label(inst.data.card_name, 14)
	name_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(name_line)
	# THE ENGINE'S ROWS (Pack 9, [method MtgGame.payment_rows]): every
	# mode and printed payment row, then the rows a permanent grants
	# (Dream Halls, Aluren, named after it), each in words a player reads
	# ([method payment_row_label] — a buyback row says so first). A row
	# refused for something mana cannot fix — the life, the card to
	# discard, the land to sacrifice — is GREYED with the engine's reason
	# ([method MtgGame.payment_row_refusal]); one short of mana stays
	# open, because the chain waits for the mana as it always has.
	# So is a row the engine refuses to ANNOUNCE now (Pack 9 bug pass,
	# [method MtgGame.spell_announce_refusal]): at instant speed under
	# Aluren only its row gives a small creature flash, and the printed
	# row is refused — "You can't choose to cast a creature as though it
	# had flash via Aluren and still pay the mana cost" (2004-10-04
	# ruling) — as the network client greys it (SgDuelActions.open_modes).
	var payer := _pending_pid if _pending_card == inst else inst.controller_id
	var rows := game.payment_rows(payer, inst)
	var walk: Array = []
	var list := OriginalDialog.side_list(lines, true)
	list.add_theme_constant_override("separation", 8)
	for i in rows.size():
		var opt := OriginalDialog.choice_line(payment_row_label(rows[i]))
		walk.append(opt)
		var why := game.payment_row_refusal(payer, inst, i)
		if why == "" or MtgGame.is_unpaid_refusal(why):
			var announce := game.spell_announce_refusal(payer, inst, 0, i)
			if announce != "": why = announce
		# ...and a row with nothing to aim at (campaign w5-5): Active
		# Volcano's "destroy target blue permanent" with no blue permanent.
		if (why == "" or MtgGame.is_unpaid_refusal(why)) and not inst.data.is_aura() \
				and not _effects_aimable(_row_effects(inst, i), inst):
			why = "no legal target"
		if why != "" and not MtgGame.is_unpaid_refusal(why):
			opt.disabled = true
			opt.tooltip_text = RefusalText.said(why)
		opt.pressed.connect(_on_mode_chosen.bind(i))
		list.add_child(opt)
	# Cancel goes in the LIST COLUMN, not the dialog's foot: the enlarged
	# card fills the bottom-left of this window, and a centred foot row
	# would be drawn behind it.
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	lines.add_child(gap)
	var back := OriginalDialog.button("Cancel", Vector2(96, 26))
	# SHRINK_BEGIN or the column stretches the button to its full width,
	# which no 1997 dialog does.
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_on_mode_canceled)
	lines.add_child(back)
	walk.append(back)
	add_child(dialog)
	# The arrows walk the open rows and Cancel ([method _walk_selection]).
	OriginalDialog.walk_lines(dialog, walk)
	_free_keys_from_table(dialog)


## A PAYMENT ROW IN A PLAYER'S WORDS (Pack 9). The engine's label as it
## is — "Pay {R}", Fireblast's "Sacrifice two Mountains", a granted row's
## "Discard a card that shares a color with it (Dream Halls)" — except a
## BUYBACK row (CR 702.27a), which leads with the word and says what it
## adds and what it buys: "Buyback: Pay {1}{U}{U} plus {3} (returns to
## your hand)", "Buyback: Pay {1}{G}, Sacrifice a land (returns to your
## hand)". Shared with SGManalink's row labels (SgDuelActions.options).
static func payment_row_label(row: Dictionary) -> String:
	var label := String(row.get("label", ""))
	var pay: Dictionary = row.get("payment", {})
	# Said once: a networked seat's rows arrive already worded.
	if not bool(pay.get("buyback", false)) or label.begins_with("Buyback: "):
		return label
	var text := String(pay.get("buyback_text", ""))
	var base := label.replace(" with buyback (%s)" % text, "")
	var added := (" plus %s" % text) if text.begins_with("{") else (", %s" % text)
	return "Buyback: %s%s (returns to your hand)" % [base, added]


func _on_mode_canceled() -> void:
	_close_mode_overlay()
	_on_cancel()


func _close_mode_overlay() -> void:
	if _mode_overlay != null:
		_mode_overlay.hide()
		_mode_overlay.queue_free()
		_mode_overlay = null


func _on_mode_chosen(id: int) -> void:
	_close_mode_overlay()
	if _pending_card == null:
		return
	_pending_mode = id
	_pending_specs = _specs_for_cast(_pending_card, id)
	_build_target_slots(_pending_card.data, id)
	_continue_cast_chain()


## The LIBRARY PICKER (tutors). The original asks for one in three words —
## "Select target card." is the whole of `@DEMONIC_TUTOR` and `@REGROWTH`
## in prompts.txt:246,742 — so the dialog says that, names the card that
## is asking above it, and offers `@DIALOGBUTTONS`' OK and Cancel.
## Winbk_Changetext's blue knotwork is the original's ground for a dialog
## that asks the player to pick from a LIST, which is exactly this one.
##
## THE LARGE CARD, LEFT (the owner, 2026-11-20: *"When casting vampiric
## tutor. The selection menu should show the cards you are hovering over
## in big card on the left!"*). The question window has shown the card
## behind a name since 2026-11-07 ([method _preview_choice_line]); this
## picker opens before the cast and was the one list without it. The card
## shows the tutor first, then the name under the pointer, the selected
## name when the pointer leaves the list, and the row the arrows reach.
## The knotwork is tiled, so the window only grows wider to hold it.
const SEARCH_SIZE := Vector2(640, 452)


func _open_search_dialog(search: SearchLibraryEffect) -> void:
	if _search_dialog != null:
		_search_dialog.queue_free()
	_search_dialog = OriginalDialog.create(
		_pending_card.data.card_name, SEARCH_SIZE, "panel_knot")
	# DOCKED, as the question window's: it lives in the window.
	_search_face = CardPreview.new()
	_search_face.docked = true
	_search_face.scale = Vector2(0.9, 0.9)
	var card_size := CardPreview.SIZE * _search_face.scale
	_search_face.position = Vector2(OriginalDialog.MARGIN + 2,
		(SEARCH_SIZE.y - card_size.y) / 2.0)
	_search_dialog.add_child(_search_face)
	_search_dialog.leave_left(_search_face.position.x + card_size.x + 14)
	_preview_choice_line(_search_face, _pending_card)
	_search_dialog.body().add_child(
		OriginalDialog.label("Select target card.", 15))
	# The effect's own English narrows the ask ("a basic land card") — but
	# only when it says more than the line above already does.
	if search.description != "" and search.description != "a card":
		var hint := OriginalDialog.label(search.description, 13)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_search_dialog.body().add_child(hint)
	_search_list = ItemList.new()
	_search_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_search_list.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 4.0))
	_search_list.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_search_list.add_theme_color_override("font_selected_color",
		OriginalDialog.CHOICE_LIT)
	# ONE ROW PER NAME, SORTED BY NAME — NEVER IN LIBRARY ORDER (H2-S1,
	# 2026-10-04; CONTRIBUTING.md rule 8). This picker opens BEFORE the
	# cast and its Cancel abandons the cast without the search's shuffle,
	# so a list in library order (first copy of each name first) let a
	# player read their library's secret order for free and then draw
	# into it. The engine's own search shuffles after; the order a name
	# is listed in must say nothing until then — the rule SGManalink's
	# hidden-zone questions already follow (`SgDuelActions._choice_entries`,
	# "sorted by name (never library order)").
	# Each name's card for the large card is the copy with the LOWEST ID —
	# never the first in library order, which would say which printing
	# lies higher when two of a name wear different art.
	var names: Array[String] = []
	var faces := {}
	for inst in game.players[_pending_pid].library:
		if search.filter.is_valid() and not search.filter.call(inst):
			continue
		var card_name := inst.data.card_name
		if not names.has(card_name):
			names.append(card_name)
		if not faces.has(card_name) or inst.id < (faces[card_name] as CardInstance).id:
			faces[card_name] = inst
	names.sort()
	for card_name in names:
		var row := _search_list.add_item(card_name)
		_search_list.set_item_metadata(row, faces[card_name])
	_search_list.gui_input.connect(_on_search_list_input)
	_search_list.mouse_exited.connect(_show_search_pick)
	_search_list.item_selected.connect(_show_search_pick.unbind(1))
	# Enter on the walked row, or a double click, is the OK.
	_search_list.item_activated.connect(_on_search_activated.unbind(1))
	_search_dialog.body().add_child(_search_list)
	var ok := _search_dialog.add_button("OK")
	ok.pressed.connect(_on_search_confirmed)
	var cancel := _search_dialog.add_button("Cancel")
	cancel.pressed.connect(_on_search_canceled)
	add_child(_search_dialog)
	OriginalDialog.walk_lines(_search_dialog, [_search_list, ok, cancel])
	_free_keys_from_table(_search_dialog)


## Enter on the picker's walked row (or a double click on one) is its OK.
## An [ItemList] does not mark the Enter it activates on as spent, and the
## key went on to the table as Done: the pick was made and the cast passed
## at once.
func _on_search_activated() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	_on_search_confirmed()


## The pointer over the picker's list: the name under it, big; between
## names (the list's foot), what [method _show_search_pick] shows.
func _on_search_list_input(event: InputEvent) -> void:
	if _search_list == null:
		return
	if search_list_deselects(_search_list, event):
		_search_list.deselect_all()
		_search_list.accept_event()
		_show_search_pick()
		return
	if not event is InputEventMouseMotion:
		return
	var row := _search_list.get_item_at_position((event as InputEventMouseMotion).position, true)
	if row < 0:
		_show_search_pick()
	else:
		_preview_choice_line(_search_face, _search_list.get_item_metadata(row))


## NOTHING CHOSEN STAYS POSSIBLE (review 2026-11-21). OK with no row
## selected is the search's "fail to find" ([method _on_search_confirmed]),
## and the first arrow selects a row ([method OriginalDialog.start_walk]) a
## single-select list never lets go of — a keyboard or pad player could no
## longer decline. So the selected row is let go by a second press on it:
## the select key (Space, the pad's own) with the keys in the list, or one
## plain click on the row. A double click still is the OK. True when
## [param event] is that press.
static func search_list_deselects(list: ItemList, event: InputEvent) -> bool:
	if list == null or list.get_selected_items().is_empty():
		return false
	if event.is_action_pressed(&"ui_select", false, true):
		return true
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.double_click \
			or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	return list.get_item_at_position(click.position, true) == list.get_selected_items()[0]


## The picker's large card at rest: the selected name's card, or the
## tutor's own when nothing is selected.
func _show_search_pick() -> void:
	if _search_list == null or not is_instance_valid(_search_list):
		return
	var picked := _search_list.get_selected_items()
	_preview_choice_line(_search_face,
		_search_list.get_item_metadata(picked[0]) if not picked.is_empty() else _pending_card)


func _close_search_dialog() -> void:
	_search_face = null
	if _search_dialog != null:
		if is_instance_valid(_search_dialog):
			_search_dialog.dismiss()
		_search_dialog = null


func _on_search_canceled() -> void:
	_close_search_dialog()
	_on_cancel()


func _on_search_confirmed() -> void:
	# ONE CONFIRM A WINDOW (review 2026-11-21): the list lives to the end
	# of the frame its window closed in, so a second OK in that frame (a
	# double click's activation and the button, Enter held) read it again
	# and parked a second answer on the cast that had gone on.
	if _search_dialog == null or _search_list == null \
			or not is_instance_valid(_search_list):
		return
	var picked := _search_list.get_selected_items()
	var chosen := "" if picked.is_empty() \
		else _search_list.get_item_text(picked[0])
	_close_search_dialog()
	if _pending_card == null:
		return
	# No selection = deliberate "fail to find" — legal for searches — and
	# PARKED as one (campaign w5-3): parking nothing read as "not asked
	# yet" in [method _continue_cast_chain], which opened the picker again,
	# so a tutor with nothing to find (Nature's Lore, no Forest left) could
	# only be cancelled.
	if _humans.has(_pending_pid):
		if chosen != "":
			_humans[_pending_pid].preselect(chosen)
		else:
			_humans[_pending_pid].decline_search()
	_continue_cast_chain()


# ----------------------------------------------------------------- combat --

## THE CREATURE A COMBAT CLICK MEANS — an attached card's HOST, and
## anything else unchanged.
##
## An attachment is drawn as a WHOLE CARD behind its host, 6px right and
## [constant AURA_PEEK].y ABOVE it ([method _make_widget]), so what stands
## proud of an enchanted creature's top edge is the aura's own title bar —
## a live [MiniCard] button, and part of the picture the player reads as
## ONE creature. That is what the original and s30 both draw and it is the
## right picture; what was wrong is where the click went.
##
## THE PLAYTEST DEFECT OF 2026-09-06. *"I had Hurloon Minotaur with The
## Brute enchantment on it. I attacked ... my damage did not go through."*
## The click landed on the band, [method _toggle_attacker] opened with
## `not inst.is_creature()` and returned WITHOUT A WORD, Done declared no
## attackers, and the engine skipped the rest of the combat (there is
## nothing to block). Same shape as the block that was never declared
## (`tests/ui/test_block_declaration_2026_09_04.gd`): a swallowed click in
## a declaration.
##
## ONLY THE THREE COMBAT GESTURES — choose attackers, choose blockers,
## divide damage — where an Aura is never a legal object and the stack of
## cards is one body. Outside them the aura is its own card: Disenchant
## targets it, and The Brute's own `{R}{R}{R}` regeneration is activated
## by clicking exactly this band.
func _combat_body(inst: CardInstance) -> CardInstance:
	if inst == null or inst.attached_to == -1:
		return inst
	var host := game.find_instance(inst.attached_to)
	if host == null or host.zone != Mtg.Zone.BATTLEFIELD:
		return inst
	return host


## THE BAND QUESTION (2026-09-18). The engine has taken attack bands since
## banding landed — [method MtgGame.declare_attackers] validates a
## `band_list`, the AI declares one, the SGManalink wire carries one — and
## this screen never sent one: Done declared [member _selected_attackers]
## alone, so a Benalish Hero and anything beside it always attacked as
## two. The owner's playtest: *"When i declare 2 attackers during combat
## (for example "benalish hero" - i should be able to form a band)."*
##
## THE 1997 GESTURE, `Duel.hlp` topic **Combat**: *"If you select a
## banding creature for the attack, you can choose to have it band with
## another attacker, rather than attacking on its own. You're prompted to
## decide this. If you wish to band the creature with another, click on
## the attacker with which the creature you're ordering around is to
## band. Otherwise, click the Done button. (To skip the option and have
## the creature not band, you can also double-click.)"* The prompt is
## `@PROMPT_BANDWITHWHOM` (UIStrings.txt:1031): `Band with which
## attacker?` / `Illegal band.` / `That isn't an attacker.`
##
## Ours asks the question whenever the creature just added COULD legally
## band with an attacker already in the lineup ([method _band_partners]) —
## which is the original's "banding creature" case and one more: a plain
## creature added after a bander, since a band may carry one creature
## without banding (CR 702.22c) and the original only offered it when the
## bander was clicked second. The answer is a click on the attacker to
## band with (its whole band, if it has one), a click on the creature
## itself to attack alone (the manual's double-click), or Done — which
## answers "alone" AND declares, because Done is what the manual names
## for "otherwise" and the lineup on screen is exactly what goes in.
## While the question stands the attackers it may band with wear the
## yellow "click one of these" ring and the bar keeps the question up
## after every refusal, so a player who clicked something else is never
## left without the sentence that says what to click.
func _toggle_attacker(inst: CardInstance) -> void:
	if _band_candidate != -1:
		_answer_band_question(inst)
		return
	if inst.controller_id != game.active_player or not inst.is_creature():
		# A CLICK THAT CAN DECLARE NOTHING SAYS SO, when it was on one of
		# YOUR OWN permanents — silence is what let the defect above look
		# like a finished attack. The opponent's half stays quiet: reading
		# their board is not a mistake.
		if inst.controller_id == game.active_player \
				and inst.zone == Mtg.Zone.BATTLEFIELD:
			_set_prompt("Illegal attacker. %s" % RefusalText.said(_attack_refusal(inst)))
		return
	if _selected_attackers.has(inst.id):
		# Taking an attacker back. The 1997 game did NOT allow this
		# (manual p.86) — it is a rules fork, revocable by default and
		# switchable in Options (RulesOptions.attackers_revocable).
		# ...until Done's declaration was refused (flan L1, [method _attackers_final]).
		if _attackers_final():
			_set_prompt("%s is already attacking — attackers are final."
				% inst.data.card_name)
			return
		_selected_attackers.erase(inst.id)
		_unband(inst.id)
	else:
		var why := _attack_refusal(inst)
		if why != "":
			# @PROMPT_MAIN entry 6, UIStrings.txt:1063 — the original says
			# "Illegal attacker." and stops; we keep the engine's reason
			# after it, because our refusals are the player's only clue.
			_set_prompt("Illegal attacker. %s" % RefusalText.said(why))
			return
		_selected_attackers.append(inst.id)
		if not _band_partners(inst.id).is_empty():
			# @PROMPT_BANDWITHWHOM entry 1 — see the block above.
			_band_candidate = inst.id
			_set_prompt(BAND_QUESTION)
	_refresh()


## THE ATTACK-ALL KEY (the polish pass, 2026-10-28; the owner's
## accessibility set — `docs/duel-screen-design.md`'s wishlist line
## *"Space=pass, A=attack-all"*). While attackers are being chosen, every
## creature of the attacking seat that [method _attack_refusal] lets
## attack joins the lineup, as a click on each would — but alone, never
## banded (a band is still a click on two), and nothing is DECLARED: Done
## sends the attack, so a second look and a click to take one back stay
## the player's. The 1997 game had no such key [QoL].
##
## UNDER THE 1997 RULE THERE IS NO SECOND LOOK (0.50.65 bug campaign,
## k3-2): with `attackers_revocable` off a creature in the lineup is in it
## for good ([method _toggle_attacker] refuses to take it back), so one
## stray press was an all-out attack. There the first press only asks, on
## the bar ([method attack_all_question]), and a second press in the same
## declaration commits; every door out of the declaration
## ([method _clear_attack_lineup]) forgets the first. Under modern timing
## it stays one press.
func _attack_with_everything() -> void:
	if not DuelScreenOptions.attack_all_key() or game == null \
			or mode != Mode.ATTACKERS or not game.awaiting_attackers \
			or _modal_open() or _dialogs_open():
		return
	var joining: Array[int] = []
	for inst in game.players[game.active_player].battlefield:
		if not inst.is_creature() or _selected_attackers.has(inst.id):
			continue
		if _attack_refusal(inst) == "":
			joining.append(inst.id)
	if joining.is_empty():
		return   # nobody would join: nothing to ask, nothing to do
	var are_final := _attackers_final()   # flan L1: not over a refused lineup
	if are_final and not _attack_all_asked:
		_attack_all_asked = true
		_set_prompt(attack_all_question())
		return
	_attack_all_asked = false
	if _band_candidate != -1:
		_close_band_question()
	_selected_attackers.append_array(joining)
	if are_final:
		_set_prompt(CHOOSE_ATTACKERS)   # the question is answered
	_refresh()


## Has the attack-all key asked its question in this declaration (k3-2)?
var _attack_all_asked := false


## The bar's question under the 1997 rule, naming the key as bound.
static func attack_all_question() -> String:
	return "Press %s again to attack with every creature — attackers are final." \
		% Controls.text(DuelScreenOptions.ATTACK_ALL_ACTION)


## `@PROMPT_BANDWITHWHOM` entry 1, UIStrings.txt:1031, verbatim.
const BAND_QUESTION := "Band with which attacker?"
## @PROMPT_MAIN entry 5 — the standing instruction the question returns to.
const CHOOSE_ATTACKERS := "Combat phase: Choose attackers."


## The click that answers [constant BAND_QUESTION] — see [method
## _toggle_attacker]. A refusal keeps the question on the bar behind it.
func _answer_band_question(inst: CardInstance) -> void:
	var candidate := game.find_instance(_band_candidate)
	if candidate == null or not _selected_attackers.has(_band_candidate):
		_close_band_question()
		_refresh()
		return
	if inst.id == _band_candidate:
		# The manual's double-click: the creature attacks on its own.
		_close_band_question()
		_refresh()
		return
	if not _selected_attackers.has(inst.id):
		# @PROMPT_BANDWITHWHOM entry 3, then the two ways to answer.
		_set_prompt("That isn't an attacker. %s Click an attacker to band with, or click %s again to attack alone." % [
			BAND_QUESTION, candidate.data.card_name])
		return
	var band: Array = _pencilled_band_of(inst.id).duplicate()
	band.append(_band_candidate)
	var why := _band_refusal(band)
	if why != "":
		# @PROMPT_BANDWITHWHOM entry 2, with the engine's reason after it
		# ("Illegal attacker." gets the same treatment).
		_set_prompt("Illegal band. %s. %s" % [RefusalText.said(why), BAND_QUESTION])
		return
	_selected_bands = _selected_bands.filter(
		func(other: Array) -> bool: return not other.has(inst.id))
	_selected_bands.append(band)
	_close_band_question()
	_refresh()


func _close_band_question() -> void:
	_band_candidate = -1
	_set_prompt(CHOOSE_ATTACKERS)


## The attackers already in the lineup that [param attacker_id] could
## legally band with — each one's whole pencilled band plus this creature,
## judged by [method _band_refusal]. Empty means no band question.
func _band_partners(attacker_id: int) -> Array:
	var partners: Array = []
	for other in _selected_attackers:
		if other == attacker_id:
			continue
		var band: Array = _pencilled_band_of(other).duplicate()
		if band.has(attacker_id):
			continue
		band.append(attacker_id)
		if _band_refusal(band) == "":
			partners.append(other)
	return partners


## The pencilled band [param attacker_id] is in, or `[attacker_id]` alone.
func _pencilled_band_of(attacker_id: int) -> Array:
	for band in _selected_bands:
		if band.has(attacker_id):
			return band
	return [attacker_id]


## Take a creature out of every pencilled band; a band left with one
## member is no band ([method CombatState.remove_from_bands]' shape).
func _unband(attacker_id: int) -> void:
	for i in range(_selected_bands.size() - 1, -1, -1):
		var band: Array = _selected_bands[i]
		band.erase(attacker_id)
		if band.size() < 2:
			_selected_bands.remove_at(i)


## Why [param band] is not a legal attack band, or "" — the engine's own
## judge ([method CombatState.band_illegality]), asked of the ids as the
## declaration will name them.
func _band_refusal(band: Array) -> String:
	return CombatState.band_illegality(game, band)


## Attackers, bands and the open band question, all forgotten at once —
## every door out of the attack declaration goes through here.
func _clear_attack_lineup() -> void:
	_selected_attackers = []
	_selected_bands = []
	_band_candidate = -1
	_attack_all_asked = false   # the attack-all key's question (k3-2)
	_attack_refused = false   # flan L1: the next lineup was never refused


## The bands the Combat window frames: the engine's own once declared
## (ours, the AI's, or the host's over SGManalink) plus whatever is
## pencilled in and not yet submitted. The two never overlap in time.
func _combat_bands() -> Array:
	var bands: Array = []
	for band in game.combat.bands:
		bands.append(Array(band))
	if mode == Mode.ATTACKERS:
		for band in _selected_bands:
			bands.append(Array(band))
	return bands


## THE BLOCK GESTURE: click your creature to pick it up, click an attacker
## to set it against that one. Unchanged for the ordinary creature, which
## may block exactly one attacker and is therefore put down again the
## moment it is assigned.
##
## WHAT ONE-TO-MANY BLOCKS ADDED (CR 509.1b, 2026-09-02): a creature an
## effect lets block more than one — Two-Headed Giant of Foriys, anything
## under Blaze of Glory — STAYS in the hand after an assignment, so the
## next attacker clicked is its second block and no re-pick is needed.
## Clicking the creature you are holding puts it down and takes back every
## block it had, which is the same take-back gesture as before and the only
## way to undo a multi-block.
##
## THE HALF-MADE BLOCK (the playtest defect of 2026-09-04 — see
## docs/ROADMAP.md, "THE BLOCK THAT WAS NEVER DECLARED"). A creature that
## has been PICKED UP but never pointed at an attacker stands in the
## Combat window's shield lane ([method _combat_lineup]) looking exactly
## like a blocker, and this method used to lift ANY creature there and say
## nothing about it — no "which attacker?", no word when the next click
## missed. So a gesture that ended one click early read on screen as a
## completed block, and Done then declared no blockers at all. The three
## sentences the original speaks here are `@PROMPT_DEFENDWHOM`
## (`Program/UIStrings.txt:993`) — *"Block which attacker?"*, *"Illegal
## block."*, *"That isn't an attacker."* — and all three are now said.
func _pick_block(inst: CardInstance) -> void:
	var defender := game.opponent_of(game.active_player)
	if inst.controller_id == defender and inst.is_creature():
		if _selected_blocker == inst.id or _blocks_left_for(inst) <= 0:
			# Holding it already, or it is full: the click means "put it
			# back", blocks and all.
			_block_map.erase(inst.id)
			_selected_blocker = -1
			# @PROMPT_MAIN entry 8: back to the standing question — with
			# what the blocks still pencilled in owe (H8-8, 2026-10-04: the
			# note went with the take-back although Heat Wave still charged
			# for the rest).
			_set_prompt("Combat phase: Choose blockers." + _block_cost_note())
		else:
			# A CREATURE THAT CAN BLOCK NOTHING IS NOT LIFTED. It would
			# otherwise leave its territory for the shield lane and stand
			# there as a blocker that every attacker click refuses — which
			# is what a tapped Giant Spider did. The rule is the engine's
			# own (CombatState.block_illegality); only the moment it is
			# asked is new. Nothing already pencilled in is touched, so
			# the take-back gesture above is still reachable for a
			# multi-blocker that has run out of legal targets.
			if not _block_map.has(inst.id):
				var cannot := _cannot_block_anything(inst)
				if cannot != "":
					_set_prompt("Illegal block. %s" % RefusalText.said(cannot))
					return
			_selected_blocker = inst.id
			# @PROMPT_DEFENDWHOM entry 1 / @PROMPT_CHOOSEBLOCKERS entry 2,
			# UIStrings.txt:995 and :1142 — the question the original asks
			# from the moment a blocker is in hand until it is aimed.
			_set_prompt("Block which attacker?" + _block_cost_note())
		_refresh()
	elif _selected_blocker != -1:
		if not game.combat.attackers.has(inst.id):
			# @PROMPT_DEFENDWHOM entry 3, UIStrings.txt:997 — verbatim.
			_set_prompt("That isn't an attacker.")
			return
		var blocker := game.find_instance(_selected_blocker)
		if blocker == null or blocker.zone != Mtg.Zone.BATTLEFIELD:
			# The creature in hand left the battlefield between the two
			# clicks (a trigger, a sacrifice): there is nothing to point.
			_block_map.erase(_selected_blocker)
			_selected_blocker = -1
			_set_prompt("Combat phase: Choose blockers." + _block_cost_note())
			_refresh()
			return
		var against: Array = (_block_map.get(_selected_blocker, []) as Array)
		if against.has(inst.id):
			return   # already set against that attacker
		if _blocks_left_for(blocker) <= 0:
			_set_prompt("Illegal block. %s can block only %d attacker(s)"
				% [blocker.data.card_name, game.blocks_allowed(blocker)])
			return
		var why := _block_refusal(blocker, inst, defender)
		if why != "":
			# @PROMPT_DEFENDWHOM / @PROMPT_CHOOSEBLOCKERS, UIStrings.txt:993
			# and :1139 — "Illegal block.", plus the engine's reason.
			_set_prompt("Illegal block. %s" % RefusalText.said(why))
			return
		against = against.duplicate()
		against.append(inst.id)
		# A LIFE TAX ON BLOCKING (Heat Wave, Pack 8 — CR 509.1d): the whole
		# declaration's life is locked in and paid with it, and a player may
		# pay life only while their total is at least the payment (CR
		# 119.4). A block that would take the total past what the player
		# has is refused HERE, in the engine's own words, rather than at
		# Done after the lineup is built.
		var tentative := _block_map.duplicate()
		tentative[_selected_blocker] = against
		var owed := _block_life_fee(tentative)
		if owed > 0 and game.players[defender].life < owed:
			_set_prompt("Illegal block. Not enough life for all blocking costs (%d life)" % owed)
			return
		_block_map[_selected_blocker] = against
		# Keep holding it while it can still take another (the whole point
		# of the two cards); put it down when it is full.
		if _blocks_left_for(blocker) <= 0:
			_selected_blocker = -1
			_set_prompt("Combat phase: Choose blockers." + _block_cost_note())
		elif owed > 0:
			_set_prompt("Block which attacker?" + _block_cost_note())
		_refresh()
	# An attacker clicked with NOTHING in hand needs no sentence of its own:
	# the bar is already standing on @PROMPT_MAIN entry 8, "Combat phase:
	# Choose blockers.", which is the instruction — and writing it again
	# here would rub out a refusal the previous click had just put up.


## The LIFE the pencilled blocks [param blocks] (blocker id -> attacker ids)
## owe — `CombatDeclaration.block_life_fee`, the sum `declare_blockers`
## charges.
func _block_life_fee(blocks: Dictionary) -> int:
	return int(load("res://engine/core/combat_declaration.gd").block_life_fee(game, blocks))


## " (Blocking costs N life.)" while the lineup owes life, else "" — said
## after the prompt so the bar keeps the 1997 sentence it stands on.
func _block_cost_note() -> String:
	var owed := _block_life_fee(_block_map)
	return ("" if owed <= 0 else " (Blocking costs %d life.)" % owed) \
		+ _block_need_note()   # pblock B1: and what a short block still needs


## Why [param blocker] can block NONE of the declared attackers, or "" when
## it can block at least one it is not already set against. The reason is
## the first attacker's, which for the case that matters — a tapped
## creature — is the same for all of them ("tapped creatures can't block").
## THE EMPTY BLOCK DECLARES ITSELF (campaign w5-9, [QoL]) — the defending
## twin of the owner's Stop-off combat skip ([constant SKIP_OFFER], *"it
## just skips if no creatures are on your board"*) and of the 2026-09-03
## rule, *"if nothing happens on a phase... it should go automatically EVEN
## FOR ME"*. True when the declaration owed here has exactly one legal
## answer, NO BLOCKERS: not one creature of the defending player's could
## block any attacker ([method _cannot_block_anything], the engine's own
## legality — so a creature that must block if able, a Lure, a paid block
## all still ask), and the player has not put a Stop on the Combat Bar's
## blockers icon (a Stop means "it cannot pass automatically"). Never at a
## hotseat (no seat is "the opponent", as for the automatic pass) or an
## SGManalink table (the referee's declaration, not this projection's).
## Before, every AI attack into a board that could not block cost a Done.
func _nothing_can_block() -> bool:
	if game == null or game.game_over or _toss_active or _network_opponent():
		return false
	if _ais.is_empty():
		return false
	var here := _phase_key()
	if stops != null and stops.is_marked(here[0], here[1], here[2]):
		return false
	var defender := game.opponent_of(game.active_player)
	for inst in game.players[defender].battlefield:
		if inst.is_creature() and _cannot_block_anything(inst) == "":
			return false
	return true


## Declare no blockers for the player and say so for a moment; false
## (nothing declared) when the engine refuses, and the declaration is then
## the player's as it always was. Under the standing orders' re-entrancy
## guard, as every pass made on the player's behalf is.
func _declare_no_blockers() -> bool:
	_drop_cast_for_declaration()
	_advancing = true
	# The engine refreshes the table from INSIDE the declaration (its
	# recalculation emits `state_changed` while it is still waiting on the
	# blockers): that refresh must neither declare again nor put the table
	# in BLOCKERS mode under a declaration already being made.
	_declaring_no_blockers = true
	var refused := game.declare_blockers(game.block_chooser(), {})
	_declaring_no_blockers = false
	_advancing = false
	if refused != "":
		return false
	_note(NO_BLOCKERS_NOTE)   # a notice, not a refusal
	return true


## [method _declare_no_blockers] is inside the engine's declaration.
var _declaring_no_blockers := false

## The bar's moment when the empty block declared itself.
const NO_BLOCKERS_NOTE := "No creature can block."


# --- the smoothness campaign of 2026-12-16 (sduel-5): the empty attack declares itself ---
## THE EMPTY ATTACK DECLARES ITSELF ([QoL]) — the attacking twin of w5-9
## ([method _nothing_can_block]). The default Stop on your own combat asks
## [constant SKIP_OFFER], and Begin with no creature that could attack
## (none yet, only summoning-sick ones, Walls, all tapped, a Festival) went
## on to `Combat phase: Choose attackers.` and waited for a Done over an
## empty lineup: a press with no decision on every such turn. True when the
## lineup owed has exactly one legal answer, NO ATTACKERS: nothing of the
## active player's could be declared ([method _has_a_legal_attacker], the
## engine's own legality — a creature that must attack is a legal one, and
## is still asked for), and no Stop is on the Combat Bar's attackers icon (a
## Stop means "it cannot pass automatically"). At a local table, a hotseat
## and a LAN seat alike (the lead's ruling, 2026-12-16): at a LAN seat the
## referee's legal attackers decide ([method _attack_refusal]), the
## declaration is sent once, and a refusal hands the lineup to the player.
func _nothing_can_attack() -> bool:
	if game == null or game.game_over or _toss_active or _waiting_for_action():
		return false
	if _no_attackers_declared:
		return false   # declared once: a refusal is the player's to answer
	if _advance_mode == Advance.SKIP_COMBAT:
		return false   # the Skip's walk declares its own empty attack, saying nothing
	var here := _phase_key()
	if stops != null and stops.is_marked(here[0], here[1], here[2]):
		return false
	return not _has_a_legal_attacker(game.active_player)


## Declare no attackers for the player and say so for a moment; false
## (nothing declared) when the engine refuses, and the lineup is then the
## player's as it always was. Under the standing orders' re-entrancy guard,
## as [method _declare_no_blockers] is: the engine's own redraws from inside
## the declaration neither declare again nor enter the lineup's mode.
func _declare_no_attackers() -> bool:
	_drop_cast_for_declaration()
	var was_advancing := _advancing
	_advancing = true
	_declaring_no_attackers = true
	var refused := game.declare_attackers(game.active_player, [])
	_declaring_no_attackers = false
	_advancing = was_advancing
	if refused != "":
		return false
	_no_attackers_declared = true
	_clear_attack_lineup()
	_note(NO_ATTACKERS_NOTE)   # a notice, not a refusal
	return true


## Has the empty attack been sent for the player, and does a LAN seat still
## wait for its referee's answer? The table stays as it is meanwhile — not
## in the lineup's mode, which asked for nothing.
func _no_attackers_sent() -> bool:
	return _no_attackers_declared and _waiting_for_action()


## [method _declare_no_attackers] is inside the engine's declaration.
var _declaring_no_attackers := false
## The empty attack was declared for the player while this lineup is owed
## (spent once the engine no longer waits for attackers).
var _no_attackers_declared := false

## The bar's moment when the empty attack declared itself.
const NO_ATTACKERS_NOTE := "No creature can attack."
# --- end the smoothness campaign of 2026-12-16 (sduel-5) ---


func _cannot_block_anything(blocker: CardInstance) -> String:
	var defender := game.opponent_of(game.active_player)
	var first := ""
	var already: Array = (_block_map.get(blocker.id, []) as Array)
	for attacker_id in game.combat.attackers:
		if already.has(int(attacker_id)):
			continue
		var attacker := game.find_instance(int(attacker_id))
		if attacker == null:
			continue
		var why := _block_refusal(blocker, attacker, defender)
		if why == "":
			return ""
		if first == "":
			first = why
	return first


## How many MORE attackers [param blocker] may be set against, given what
## the screen has already pencilled in. The rule itself is
## [method MtgGame.blocks_allowed] — this is only the subtraction.
func _blocks_left_for(blocker: CardInstance) -> int:
	if blocker == null:
		return 0
	var allowed := game.blocks_allowed(blocker)
	var taken: int = (_block_map.get(blocker.id, []) as Array).size()
	if allowed < 0:
		return 99      # "any number"
	return allowed - taken


# --- campaign 2026-12-15 pblock B1: the block check before Done ---
## THE BLOCK IS CHECKED BEFORE IT IS SENT ([QoL]; the 1997 pool has no such
## card, so the original has no mark or word for it). An attacker that
## "can't be blocked except by two or more creatures" (Goblin War Drums and
## kin, [member CardInstance.cur_min_blockers]) with one blocker on it was
## refused only by the engine, after Done. Now the screen says it while the
## lineup is made: a count plate on every such attacker ([BlockNeedMarks]:
## `needs 2`, then `1 of 2`), the manual's "you must" frame on one that is
## short ([method _highlight_for]), the count on the Situation Bar
## ([method _block_need_note]) — and Done over a lineup the engine would
## refuse WHOLE answers with its reason and sends nothing
## ([method _block_check_stops_done]): the short block, and with it Okk's
## and Mogg Flunkies' rules, "can't be blocked by more than one creature",
## Caverns of Despair, Lure and a blocker under orders, which were all told
## only by the refusal. The lineup stays, as it does for a blocker left in
## hand.
var _block_need_marks: BlockNeedMarks = null


## The rows of [method CombatDeclaration.block_needs] for the pencilled
## lineup — `[attacker id, blockers on it, blockers it needs]`; empty
## outside the seat's own block declaration.
func _block_needs() -> Array:
	if game == null or mode != Mode.BLOCKERS or not game.awaiting_blockers:
		return []
	return DECLARATION.block_needs(game, _block_map)


## The first row of [method _block_needs] with a blocker on it and too few,
## or `[]`.
func _short_block() -> Array:
	for row: Array in _block_needs():
		if int(row[1]) > 0 and int(row[1]) < int(row[2]):
			return row
	return []


func _is_short_of_blockers(attacker_id: int) -> bool:
	for row: Array in _block_needs():
		if int(row[0]) == attacker_id:
			return int(row[1]) > 0 and int(row[1]) < int(row[2])
	return false


## " <Attacker> needs N blockers (M so far)." after the bar's standing
## sentence while a pencilled block is short, else "" — the count in
## `@PROMPT_GRABMANA`'s own form (`%s(%d so far)`). A face-down attacker is
## not named (CR 708.2).
func _block_need_note() -> String:
	var row := _short_block()
	if row.is_empty():
		return ""
	var attacker := game.find_instance(int(row[0]))
	return " %s needs %d blockers (%d so far)." % [
		"A face-down creature" if attacker == null or attacker.face_down
			else attacker.data.card_name, int(row[2]), int(row[1])]


## Done over a lineup that would be refused whole: say why, behind the
## original's `Illegal block.` (`@PROMPT_DEFENDWHOM` entry 2), and keep the
## lineup. True when Done must not send.
func _block_check_stops_done() -> bool:
	var why := _whole_block_refusal()
	if why == "":
		return false
	_report("Illegal block. %s." % RefusalText.said(why))
	return true


## The engine's verdict on the whole pencilled lineup
## ([method CombatDeclaration.whole_block_refusal]). A networked seat has
## no engine: it answers the short block from the count it is sent, and
## the referee asks the same question of the rest (SgDuelView).
func _whole_block_refusal() -> String:
	return DECLARATION.whole_block_refusal(game, game.block_chooser(), _block_map)


## Is "" from a declaration only "sent", with the answer still to come? A
## networked seat's (SgDuelView): its pencilled blocks — and its pencilled
## attackers (flan L1) — then stay until the referee's next view takes the
## declaration or refuses it; cleared on "sent", a refused lineup was gone
## before the refusal was read.
func _declaration_awaits_answer() -> bool:
	return false


## IS THE DECLARATION JUST MADE HELD ON A QUESTION (GitHub issue #53)? "Pay
## for attacker?" and its kin stop the engine inside the declaration, which
## then answers "" with nothing declared yet. That was taken for a finished
## one: the lineup was cleared under the question, the next redraw opened a
## fresh one — the engine still waited for attackers — and once the answer
## had declared the attack the table stood in that empty lineup for good:
## Done said "Not the time to declare attackers". So the lineup stays as
## the player made it while the question is up, and [method _refresh] puts
## it away when the engine has the declaration.
func _declaration_held() -> bool:
	return game.awaiting_choice != null


## The count plates over the attackers that need more than one blocker
## ([BlockNeedMarks]); the layer is built the first time one is needed.
func _update_block_need_marks() -> void:
	var rows := _block_needs()
	if _block_need_marks == null:
		if rows.is_empty():
			return
		_block_need_marks = BlockNeedMarks.new()
		_block_need_marks.board_root = self
		_block_need_marks.z_index = 36   # over the arrows (35), under the chain (80)
		add_child(_block_need_marks)
	_block_need_marks.show_needs(rows)
# --- end campaign 2026-12-15 pblock B1 ---


# --- campaign 2026-12-15b flan L1: a refused attack declared nothing ---
## A REFUSED ATTACK DECLARED NOTHING (the owner, 2026-12-15: "A refused
## attack still empties a LAN seat's attack lineup. - fix"). The engine
## judges some things only on the WHOLE declaration ([method
## MtgGame.declare_attackers]): the attacker cap (Caverns of Despair), a
## cost that cannot be paid, a band, a companion or must-attack rule. A
## click checks only the creature ([method _attack_refusal]). So Done can
## be refused over a lineup every click of which was taken — and under the
## 1997 answer of [member RulesOptions.attackers_revocable] (manual p.86: a
## named attacker is final) that lineup could never be changed again: no
## attacker came back, Cancel was not offered, every Done was refused
## anew. The 1997 game judged each click alone and never met the case.
##
## Ours: a declaration the engine refused declared nothing (CR 508.1 with
## CR 728.1), so nothing in it is final. From the refusal until the lineup
## is declared or cleared ([method _clear_attack_lineup]) an attacker can
## be taken back and Cancel clears the lineup, under every rules preset;
## the bar says the refusal and, where attackers were final a moment ago,
## that they may now be taken back. A lineup that was never refused is as
## final as before. The same at a networked seat, where the refusal is the
## referee's ([method SgDuelView.show_notice]) and the lineup stays until
## it is answered ([method _declaration_awaits_answer]).
var _attack_refused := false

## The bar's second sentence after a refused attack under the 1997 answer.
const ATTACKERS_MAY_COME_BACK := "Attackers may be taken back."


## Is a named attacker final right now — the 1997 answer, and no refusal
## of this lineup yet?
func _attackers_final() -> bool:
	return not game.rules.attackers_revocable and not _attack_refused


## Done's attack declaration was refused with [param why]: the lineup is
## mendable from now on, and these are the bar's words for it — the
## refusal as it is, and under the 1997 answer [constant
## ATTACKERS_MAY_COME_BACK] after it. An EMPTY lineup refused (a creature
## must attack) held nothing to mend: the attackers named after it are as
## final as any.
func _attack_refused_words(why: String) -> String:
	if _selected_attackers.is_empty():
		return why
	_attack_refused = true
	if game.rules.attackers_revocable:
		return why
	return "%s. %s" % [why.trim_suffix("."), ATTACKERS_MAY_COME_BACK]
# --- end campaign 2026-12-15b flan L1 ---


func _on_confirm() -> void:
	match mode:
		Mode.ATTACKERS:
			# An open band question is answered "alone" by Done — the
			# manual's "Otherwise, click the Done button" — and the
			# lineup goes in as the window shows it.
			_band_candidate = -1
			_arm_tax_payment(game.active_player)
			var err := game.declare_attackers(game.active_player,
				_selected_attackers, _selected_bands)
			if err == "" and not _declaration_awaits_answer() \
					and not _declaration_held():   # flan L1, issue #53
				_clear_attack_lineup()
				mode = Mode.NORMAL
			elif err != "":
				err = _attack_refused_words(err)   # flan L1: mendable now
			_report(err)
		Mode.BLOCKERS:
			# A BLOCKER STILL IN HAND IS AN UNANSWERED QUESTION, and Done
			# must not answer it by throwing the creature away. It is
			# standing in the Combat window's shield lane
			# ([method _combat_lineup]) and the bar is asking "Block which
			# attacker?"; declaring here would submit a block the player
			# can see and the engine never got — the 2026-09-04 playtest
			# defect, where a Giant Spider stood opposite a Mahamoti Djinn
			# and the Djinn arrived unblocked. So the first Done puts the
			# creature DOWN (keeping every block already made) and says
			# so, and the second declares. One extra click, and never a
			# lost block; refusing outright instead would wedge a
			# multi-blocker that has no second attacker to take.
			if _selected_blocker != -1:
				var held := game.find_instance(_selected_blocker)
				_selected_blocker = -1
				_refresh()
				_report("%s is not blocking. Press Done again to declare." % (
					held.data.card_name if held != null else "That creature"))
				return
			if _block_check_stops_done():   # pblock B1: told before it is sent
				return
			_arm_tax_payment(game.block_chooser())
			var err := game.declare_blockers(
				game.block_chooser(), _block_map)
			if err == "" and not _declaration_awaits_answer() \
					and not _declaration_held():   # pblock B1, issue #53
				_block_map = {}
				_selected_blocker = -1
				mode = Mode.NORMAL
			_report(err)
	_refresh()


## "PAY FOR ATTACKER" / "PAY FOR BLOCKER" BY HAND (campaign 2026-12-09 r,
## fask R4): the seat declaring names the mana of the attack or block taxes
## it agrees to pay when `Choose mana by hand` is on or Shift is held on
## Done ([method _wants_mana_by_hand]) — told to its agent
## ([member HumanAgent.mana_by_hand]) before the engine asks.
func _arm_tax_payment(pid: int) -> void:
	var human: Variant = _humans.get(pid)
	if human is HumanAgent:
		(human as HumanAgent).mana_by_hand = _wants_mana_by_hand()


## `Choose mana by hand` FOR A RESOLUTION'S PAYMENTS (campaign 2026-12-10,
## fpay P1(a)): every seat at this screen is told the Options switch as it
## sits down ([member HumanAgent.payments_by_hand]) — the switch alone, not
## Shift, which belongs to a click — and the engine then has it name the
## mana of every payment a resolution asks of it. A network table keeps it
## off: the referee decides there, and the wire does not carry the switch.
func _arm_payments_by_hand() -> void:
	var on := not _network_opponent() and Settings.choose_mana_by_hand()
	for pid in _humans:
		var human: Variant = _humans[pid]
		if human is HumanAgent:
			(human as HumanAgent).payments_by_hand = on


func _on_cancel() -> void:
	# A pending cast that has not reached its targets yet — the mode
	# menu, the tutor picker or the X question is still on screen — is
	# still a pending cast, and backing out of any of those must drop it.
	# It used to survive, because this only cleared in TARGETING and none
	# of those three rungs has entered TARGETING yet: `_pending_card`,
	# `_pending_pid` and a parked tutor pre-selection all leaked into
	# whatever the player did next. Found while building §6.14.
	if mode == Mode.NORMAL and _pending_card != null:
		_clear_pending()
		_set_prompt("")
		_refresh()
		return
	match mode:
		Mode.TARGETING, Mode.PAYING:
			# *"Cancel is a convenient way to cancel a spell or effect"*
			# (`Duel.hlp`, topic **Territory**). Mana already drawn STAYS
			# in the pool — the original's does too, and it empties at the
			# end of the step (CR 500.4) with a burn if the ruleset has
			# one.
			# ...unless Options' `Take back mana` is on (2026-12-15): then
			# the lands tapped for the canceled cast go back with it.
			var canceled_pid := _pending_pid
			var canceled_card := _pending_card.id if _pending_card != null else -1
			_clear_pending()
			_set_prompt("")
			_takeback_for_canceled(canceled_pid, canceled_card)
		Mode.ATTACKERS:
			# NOT UNDER THE 1997 ANSWER. `attackers_revocable = false`
			# (manual p.86) makes a named attacker final, and clearing the
			# whole selection is a bigger take-back than the single one
			# [method _toggle_attacker] already refuses — so Escape used to
			# walk straight through the fork that method guards (found by
			# the fifth-edition audit, 2026-09-02). [method _can_cancel]
			# now keeps the key and the Situation Bar's button off it; this
			# is the guard for every OTHER door into this method.
			# A refused lineup is no longer final (flan L1).
			if not _attackers_final():
				_clear_attack_lineup()
		Mode.BLOCKERS:
			# Blockers are not forked: manual p.86 is about the ATTACK
			# declaration, and a half-made block is still cancellable under
			# either ruleset.
			_block_map = {}
			_selected_blocker = -1
	_refresh()


# ------------------------------------------- THE CANCEL LADDER (§3.2, §6.11) --
#
# `Duel.hlp`, **Situation Bar**: *"At the rightmost end of this bar is a
# **Done** button, a **Cancel** button, or both, depending on the
# situation. Clicking either is the same as selecting the option of the
# same name from the mini-menu. You can also use the keyboard in place of
# the buttons on the Situation Bar: [Esc] is just like Cancel · Return has
# the same effect as Done · Spacebar: if there is only one button, pressing
# this is the same as clicking that button."*
#
# The Manalink source states the same contract as a bit spec: `allow_cancel`
# (`shandalar-src/src/defs.h:2390`) is two bits — 0 no buttons, 1 Cancel, 2
# Done, 3 both. WHICH BUTTONS APPEAR IS A PROPERTY OF THE PROMPT.
#
# `Duel.hlp`, **Territory**, says what Cancel is FOR: *"**Cancel** is a
# convenient way to cancel a spell or effect. You can sometimes use the
# Cancel button on the Situation Bar for the same effect."* — so the key,
# the bar button and the (not yet built) territory menu entry are three
# doors onto one action, which is why they all come through here.


## Is a centre popup or the graveyard view holding the screen? Those own
## the keyboard while they are up: their own OK/Cancel answer them, and the
## bar's keys must not reach past them into the duel (Return used to
## fast-forward several priority windows with the X question still open).
func _modal_open() -> bool:
	for badge in _protection_badges:
		if badge != null and badge.details_open(): return true
	return graveyard_is_open() or _window_over_table()


## ...a centre popup alone: a pile opened to aim at one of its cards is part
## of the table for the controller ([PadTable]).
func _window_over_table() -> bool:
	return _mode_overlay != null \
		or _search_dialog != null or _x_dialog != null \
		or _choice_overlay != null or is_paused() or _fullscreen_card_open() \
		or mini_help_open() \
		or try_out_window_open()   # f-minihelp: the duel waits under the mini help; 2026-12-15b: and a Try out window


func _fullscreen_card_open() -> bool:
	return _fullscreen_card != null and _fullscreen_card.is_open()


## Is there anything to cancel? Drives BOTH the Escape key and whether the
## Situation Bar shows its Cancel button, so the two can never disagree —
## which is the whole of *"Esc is just like Cancel"*.
##
## s30's `canCancel` (`duel.go:1352-1354`) is the graveyard view, the two
## choosers and targeting. Ours adds the declarations, because ours are
## revocable up to Done (`RulesOptions.attackers_revocable`) and a half-made
## declaration is exactly the *"situation"* the help file makes the button
## conditional on.
func _can_cancel() -> bool:
	# The one popup with NO way out: a question the engine has stopped a
	# resolution for must be ANSWERED (§1.3). `@PROMPT_PAYUPKEEP` has two
	# entries and neither of them is Cancel; the original's upkeep prompt
	# offers "Don't pay Upkeep.", not an escape. A COST question is the
	# exception — nothing has been paid yet, so the action it belongs to
	# can be withdrawn (see _choice_withdrawable).
	if _choice_overlay != null:
		return _choice_withdrawable()
	# The Pause window is not a rung of the cancel ladder: Esc closes it
	# ([method _unhandled_key_input]) but the bar must not grow a Cancel
	# button behind the scrim, and Space must stay dead under it. It IS a
	# modal for every other purpose, which is why this reads it out again
	# rather than leaving it out of [method _modal_open].
	if is_paused() or mini_help_open():   # f-minihelp: the same for the mini help
		return false
	if _modal_open():
		return true
	if mode == Mode.TARGETING or mode == Mode.PAYING:
		return true
	# A pending cast on a NORMAL table is something to cancel too, and
	# [method _on_cancel]'s first branch drops exactly that case — the
	# ladder only has to be able to reach it. Whatever leaves one behind
	# (the forced declarations above were the known way, 2026-10-03), Esc
	# and the bar's Cancel take it back instead of opening the Pause
	# window over it.
	if mode == Mode.NORMAL and _pending_card != null:
		return true
	if mode == Mode.ATTACKERS:
		# ...and only while they can be TAKEN BACK. The sentence above
		# already made that the reason ("because ours are revocable up to
		# Done"); until the fifth-edition audit (2026-09-02) the code did
		# not read the flag it names, so under the 1997 answer the bar
		# offered a Cancel button that un-declared every attacker at once.
		# ...or after Done's declaration was refused (flan L1).
		return not _attackers_final() \
			and not _selected_attackers.is_empty()
	if mode == Mode.BLOCKERS:
		return not _block_map.is_empty() or _selected_blocker != -1
	return false


## How much the Situation Bar's Done button brightens when it is the thing
## to click. s30 draws a 2px yellow stroke around the button instead
## (`duel.go:3122-3138`, gated on `humanHasPriority`); we lighten the
## button's own 1997 stone rather than ring it, because the bar button is
## a nine-patch of `Statbutt` art and a stroke over it reads as a second
## border on a control that already has one.
const DONE_LIT := Color(1.25, 1.25, 1.1)


## Is Done the thing to click right now? (§3.7)
##
## The COMPANION of [method _can_cancel], and written the same way for the
## same reason: `Duel.hlp`, topic **Situation Bar**, makes both buttons
## conditional in one sentence — *"At the rightmost end of this bar is a
## **Done** button, a **Cancel** button, or both, depending on the
## situation."* Manalink states it as a bit spec (`allow_cancel`,
## `shandalar-src/src/defs.h:2390`: 0 none, 1 Cancel, 2 Done, 3 both), so
## the two predicates here ARE those two bits.
##
## We keep Done on the bar at all times and light it instead of showing and
## hiding it, because the button is also the duel's only Pass control and a
## control that vanishes is worse to aim at than one that dims. The CUE is
## therefore what changes, which is s30's answer too: it outlines Done
## whenever `humanHasPriority()` — *any* option at all — rather than only
## during the declarations, which is all we lit before this item.
##
## The four cases, in the order [method _on_done] handles them:
##  - TARGETING: only for a slot Done can actually CLOSE, i.e. a variable
##    slot (`max` -1 or above its `min`) whose minimum is already met. On a
##    fixed one-target slot Done has nothing to do and stays dark — the old
##    code excluded targeting wholesale for exactly that reason, and this
##    keeps the honest half of it.
##  - the declarations, the discard and the damage division: always, they
##    exist to be confirmed.
##  - NORMAL: whenever the human holds priority.
## A modal that owns the keyboard (the X question, the tutor picker, the
## mode menu, the graveyard view, the held-open choice) answers with its
## OWN buttons, so Done applies to none of them.
func _done_applies() -> bool:
	if game == null or game.game_over:
		return false
	if _modal_open():
		return question_folded()
	match mode:
		Mode.TARGETING:
			if _pending_slot >= _pending_slots.size():
				return false
			var slot: Dictionary = _pending_slots[_pending_slot]
			var want_max: int = slot["max"]
			var want_min: int = slot["min"]
			# A DIVIDED slot is a click loop that submits itself on the
			# last point (§6.14, `@PYROTECHNICS`), so Done is never the
			# way out of one and must not offer to be.
			if int(slot["divided"]) > 0:
				return false
			if want_max >= 0 and want_max <= want_min:
				return false   # a fixed slot closes itself
			return _pending_groups[_pending_slot].size() >= want_min
		Mode.ATTACKERS, Mode.BLOCKERS, Mode.DISCARD, Mode.DAMAGE:
			return true
		Mode.PAYING:
			# The bar shows Cancel here and nothing else: the only way on
			# is mana, and the only way out is dropping the cast. Passing
			# priority with a half-built cast hanging is exactly what the
			# 2026-09-02 guard closed for the X dialog.
			return false
	return _is_human(game.priority_player)


## Escape: PEEL EXACTLY ONE LAYER, never the whole cast (§3.2).
##
## s30's `handleEscape` (`duel.go:1329-1350`) in its own order — graveyard
## view, ability chooser, X chooser, *clear the chosen targets only*, then
## leave targeting — with our two extra popups slotted in where they sit in
## the cast chain (`_click_hand_card`: mode → library pick → X → targets),
## so Escape unwinds that chain in the reverse of the order it was built.
##
## The ability menu needs no rung: it is a real [PopupMenu] and Godot
## closes it on Escape before this handler ever runs.
##
## With nothing open, Escape does NOTHING — it never leaves the duel. The
## original has no "quit" on that key either; leaving is Concede
## (`docs/duel-todo.md` §6.3), and it asks first.
func _on_escape() -> void:
	for badge in _protection_badges:
		if badge != null and badge.details_open():
			badge.close_details()
			return
	# THE TWO BARE DIALOGS FIRST, because they are the last thing opened
	# and stand over everything else: `Give up this duel?` ([method
	# _ask_to_concede]) and `Duel Options...`. Neither had a rung here,
	# and [method _unhandled_key_input] routes Escape into this ladder the
	# moment [method _dialogs_open] is true — so Escape over the concede
	# question left the question standing and peeled a layer of the duel
	# UNDERNEATH it instead, un-declaring the attackers the player had
	# lined up while they were looking at a different window. Both carry a
	# Cancel/OK of their own, which is what *"Esc is just like Cancel"*
	# means here.
	# The held duel's question first (review 2026-10-21 ui-1: the same
	# rung): it is the higher of the two ([constant LEAVE_Z] over the
	# Concede question's 200), and the window's close asks it OVER an open
	# Concede question — Esc closed the Concede question beneath, and the
	# keys then went back to its Cancel, already gone (robustness campaign
	# 2026-12-07, RD-5).
	if leave_question_open():
		_cancel_leave()
		return
	if _concede_dialog != null and is_instance_valid(_concede_dialog):
		_concede_dialog.dismiss()
		return
	if _options_dialog != null and is_instance_valid(_options_dialog):
		_options_dialog.dismiss()
		return
	# The duel screen's own options, the same rung (the polish pass).
	if _screen_options_dialog != null and is_instance_valid(_screen_options_dialog):
		_screen_options_dialog.dismiss()
		return
	# The look's window is a bare dialog too, with one button: OK.
	if reveal_window_open():
		_close_reveal_window()
		return
	# The Try out windows: Esc is their Cancel (2026-12-15b) — under the bare
	# windows above, which open over them (Pause › Concede duel, the strip's
	# options button; the robustness campaign of 2026-12-16, rduel-2).
	if _try_out != null and _try_out.close_window():
		return
	if _choice_overlay != null:
		if _choice_withdrawable():
			_withdraw_choice()
		return   # otherwise answer it (see _can_cancel)
	if graveyard_is_open():
		_close_graveyard()
		return
	if _mode_overlay != null:
		_on_mode_canceled()
		return
	if _search_dialog != null:
		_on_search_canceled()
		return
	if _x_dialog != null:
		_on_x_canceled()
		return
	# The rung that was missing: with targets already picked, Escape drops
	# THE PICKS and leaves you aiming. Only the next press abandons the
	# spell. Ours used to throw away the whole pending cast on the first
	# press, which is what made a mis-aimed Fireball unrecoverable.
	if mode == Mode.TARGETING and _clear_picked_targets():
		return
	_on_cancel()


## Drop every target picked for the pending cast and go back to the first
## slot. Returns false when there was nothing picked, so [method _on_escape]
## falls through to the next rung.
func _clear_picked_targets() -> bool:
	# Only the PLAYER'S picks count: a slot the chain filled by itself
	# (the lone counter target, the single damage marker) is filled again
	# the moment _advance_pending re-runs, so counting it here made this
	# rung true forever and Escape could never reach _on_cancel for a
	# spell whose first slot auto-fills (2026-09-02).
	var had_any := false
	for i in _pending_groups.size():
		if not _pending_groups[i].is_empty() and not _auto_slots.has(i):
			had_any = true
	if not had_any:
		return false
	for group in _pending_groups:
		group.clear()
	_auto_slots = PackedInt32Array()
	_pending_slot = 0
	_advance_pending()   # re-prompts from the top of the chain
	return true


## Which AI seat (if any) is the game waiting on right now? -1 = none.
func _ai_seat_to_act() -> int:
	if _ais.is_empty() or game.game_over:
		return -1
	# The turn machine is HELD OPEN for a decision that is not an AI's to
	# make (§1.1, §1.4): every engine action is refused until it arrives, so
	# scheduling the AI here would only spin its pacing timer.
	if game.awaiting_discard or game.awaiting_damage_assignment \
			or game.awaiting_choice != null:
		return -1
	var deciding: int
	if game.awaiting_attackers:
		deciding = game.active_player
	elif game.awaiting_blockers:
		deciding = game.block_chooser()
	else:
		deciding = game.priority_player
	return deciding if _ais.has(deciding) else -1


# --------------------------------------------- PER-EVENT DWELL (§2.6) --
#
# s30 gives every game MESSAGE a minimum time on screen before the next one
# is allowed to replace it (`duel.go:497-514`, `555-574`, and the diff
# detectors at `:576-611`), because a run of AI actions at one flat delay
# reads as a flicker rather than as a turn:
#
#     phaseDisplayDelay = 100ms   // normally
#     enemyPhaseDelay   = 300ms   // the active player is not you
#     lifeChangeDelay   = 600ms   // either life changed, any permanent's
#                                 // marked damage changed, or a new log
#                                 // line matches " deals " + " damage to "
#
# WE HAVE NO MESSAGE QUEUE, so the thing that waits is the one wait we
# already had: the AI's own pacing timer. [member DuelConfig.pace] keeps
# meaning exactly what it meant — the ordinary gap between AI actions —
# and it maps onto s30's MIDDLE tier, because an AI action is by
# definition the opponent acting. The other two are its multiples, in
# s30's own ratios (100/300 and 600/300).
#
# WHAT THIS DOES NOT DO: add a single wait a headless run did not have.
# The only timer in this file is still the one below; everything else here
# is arithmetic over state the screen already reads.
const DWELL_QUIET := 1.0 / 3.0    ## s30 100ms — the active player is YOU
const DWELL_ENEMY := 1.0          ## s30 300ms — the opponent's turn
const DWELL_EVENT := 2.0          ## s30 600ms — life or damage moved

## [QoL] A newly revealed computer spell/ability stays on the table long
## enough to read, even if the human cannot respond. Uses the existing
## pacing timer; quiet steps, demos, hotseat and zero-pace tools are unchanged.
const OPPONENT_ACTION_SECONDS := 2.0
var _pace_chain_ids: Dictionary = {}
var _pace_action_until := 0

## The board figures the last AI action left behind — s30's `prev.State`,
## which is what its detectors diff against.
var _pace_life: Array[int] = [0, 0]
var _pace_damage: Dictionary = {}


## How long the state now on screen should stand, as a multiple of
## [member DuelConfig.pace]. Pure, so the three tiers can be pinned
## without running a duel.
##
## [param active_is_yours] is s30's `cur.State.ActivePlayer ==
## cur.State.You.Name`. A DEMO has no "you", so every turn is somebody
## else's and every gap is the enemy tier — which is exactly the 0.8s
## `DuelConfig.demo_default` has always meant.
static func dwell_multiplier(active_is_yours: bool, stirred: bool) -> float:
	if stirred:
		return DWELL_EVENT
	return DWELL_QUIET if active_is_yours else DWELL_ENEMY


## Did life or marked damage move since the last AI action? s30's
## `phaseDelay` asks three questions — either life total, any permanent's
## marked damage, and a log line reading "X deals N damage to Y" — and the
## third is a consequence of the first two, so two diffs answer all three.
## Re-snapshots as it goes, which is what makes it the "since last time".
func _board_stirred() -> bool:
	var life: Array[int] = [game.players[0].life, game.players[1].life]
	var marked: Dictionary = {}
	for pid in 2:
		for inst in game.players[pid].battlefield:
			marked[inst.id] = inst.damage
	var stirred := life != _pace_life
	if not stirred:
		# Per PERMANENT, not a total: one creature healing while another
		# takes a wound is two events, and a sum would cancel them out.
		# s30 builds the same id→damage map (`permanentDamageByID`), and
		# like s30 a permanent that has LEFT the battlefield is not a
		# change — it is gone, and its death had its own dwell.
		for id in marked:
			if _pace_damage.has(id) and int(_pace_damage[id]) != int(marked[id]):
				stirred = true
				break
	_pace_life = life
	_pace_damage = marked
	return stirred


## Reset the dwell's memory to the board as it stands — called once the
## duel is set up, so the first AI action is not spuriously "eventful".
func _reset_pacing() -> void:
	_pace_life = [game.players[0].life, game.players[1].life]
	_pace_damage = {}
	_pace_chain_ids.clear()
	_pace_action_until = 0


## The remaining reading time, keyed by stack OBJECT, not source card:
## two activations of the same permanent are two separate visible actions.
## Redraws and stale timers cannot restart or bypass the same item's pause.
func _opponent_action_wait(now_ms := -1) -> float:
	if game == null or game.game_over or config.pace <= 0.0 \
			or _humans.size() != 1 or _ais.is_empty():
		_pace_chain_ids.clear()
		_pace_action_until = 0
		return 0.0
	if now_ms < 0:
		now_ms = Time.get_ticks_msec()
	var fresh := _note_opponent_chain()
	if _pace_chain_ids.is_empty():
		_pace_action_until = 0
	elif fresh:
		_pace_action_until = now_ms + int(OPPONENT_ACTION_SECONDS * 1000.0)
	return maxf(0.0, float(_pace_action_until - now_ms) / 1000.0)


## The computer's objects now on the chain, remembered in
## [member _pace_chain_ids]; true when one of them is new since the last
## look, and a new one goes to the docked Showcase. Split out of [method
## _opponent_action_wait] for a LAN view, which shows a bot's new spell the
## same way while the host keeps its reading pause ([SgLocalServer]; 0.60.13
## bug campaign, h4-1).
func _note_opponent_chain() -> bool:
	var live := {}
	var fresh := false
	for item in game.stack:
		if not _computer_seat(item.controller) or item.card == null:
			continue
		var key := _chain_key(item)
		live[key] = true
		fresh = fresh or not _pace_chain_ids.has(key)
	_pace_chain_ids = live
	if fresh:
		var top: StackItem = game.stack.back()
		# The docked Showcase may otherwise keep a card hovered last turn.
		# Floating previews remain pointer-controlled, and private faces stay hidden.
		if _card_preview != null and _card_preview.docked and mode == Mode.NORMAL \
				and _pending_card == null and top.card != null and _may_show_face(top.card):
			_show_top_of_chain()
	return fresh


## Whether seat [param pid] is a computer player whose actions get the
## reading pause and the bar's notice: one of this screen's own `_ais`.
## A LAN view answers for the host's bot seats (h4-1).
func _computer_seat(pid: int) -> bool:
	return _ais.has(pid)


## What [method _note_opponent_chain] remembers a chain object by: the
## object itself — two activations of one card are two actions. A LAN view
## rebuilds its objects from every table it receives, so it keys them by
## the referee's handle instead (h4-1).
func _chain_key(item: StackItem) -> int:
	return item.get_instance_id()


## The bar's sentence for a computer's chain object — the engine's own
## ("Wizard casts Swords to Plowshares"). A LAN view is sent the object's
## kind and card, not that sentence, and says it in the same form (h4-1).
func _opponent_action_line(item: StackItem) -> String:
	return item.description


func _maybe_schedule_ai() -> void:
	# PAUSE MEANS PAUSE (see [DuelPause]): no new dwell is armed while the
	# window is up, and [method _ai_step] refuses an already-armed one, so
	# a player who walks away does not come back to three lost turns.
	if _ai_pending or _thinking or _toss_active or is_paused() or _fullscreen_card_open() \
			or mini_help_open() or _ai_seat_to_act() == -1 \
			or _question_holds_duel() or _cast_window_open() \
			or not is_inside_tree():   # f-minihelp; c12 h4-1; gap review r3 Q2; a screen on its way out ([method _refresh])
		return
	_ai_pending = true
	var mine := _humans.has(game.active_player)
	var wait: float = config.pace \
		* dwell_multiplier(mine, _board_stirred())
	# THE THINKING IS PART OF THE DWELL (review 2026-11-21): see
	# [method dwell_after_thinking]. Only the dwell armed by the decision's
	# own redraw — this frame's or the next — counts it; one armed later
	# (the player acted in between) is a fresh wait.
	if Engine.get_process_frames() - _ai_thought_frame <= 1:
		wait = dwell_after_thinking(wait, _ai_thought_seconds)
	_ai_thought_seconds = 0.0
	_arm_ai_timer(maxf(wait, _opponent_action_wait()), wait)


## THE COMPUTER WAITS FOR A CAST'S OWN QUESTION (gap review 2026-11-10;
## the owner's default): while a human seat's X question, tutor picker or
## mode menu is open, as it waits under the Pause window, the mini help and
## the card reader. A player may reach for an instant while the computer
## still holds priority ([method _start_cast]), and the computer's dwell
## ran on under the window — a Titania's Song could resolve under an
## ability's X question ([method _on_x_confirmed]). Each window's own OK
## and Cancel redraw, and the redraw arms a fresh dwell.
## ...AND UNDER A TRY OUT WINDOW (the bug campaign of 2026-12-16, hduel-2;
## [DuelTryMenu]): the card windows and the life window. The duel waits under
## them, as their class says; the computer played on there — it passed, cast
## and attacked, and asked the player to block under the window. Their
## Cancel and their use redraw ([method DuelTryMenu.close_window]).
func _cast_window_open() -> bool:
	return _x_dialog != null or _search_dialog != null or _mode_overlay != null \
		or try_out_window_open()


# --- campaign 2026-12-01 (smoothness): the reading pause, exact and hurried ---
## The one timer the computer's next act waits on, while it runs; how long
## of it was the pace's own dwell; and when it was armed.
var _ai_timer: SceneTreeTimer = null
var _ai_timer_dwell := 0.0
var _ai_timer_from := 0


## Arm the computer's next act [param wait] seconds from now — THE ONE PLACE
## ITS TIMER IS MADE ([method _maybe_schedule_ai], and [method _ai_step]'s
## wait for what is left of a reading pause). [param dwell] is the part of
## the wait that is the pace's own, kept for [method _hurry_opponent_action].
func _arm_ai_timer(wait: float, dwell: float) -> void:
	_ai_pending = true
	_ai_timer_dwell = minf(dwell, wait)
	_ai_timer_from = Time.get_ticks_msec()
	_ai_timer = get_tree().create_timer(wait)
	_ai_timer.timeout.connect(_ai_step, CONNECT_ONE_SHOT)


## THE READING PAUSE CAN BE HURRIED (campaign 2026-12-01, smoothness): the
## bar's two keys — Space and Return, the pad's buttons for them — end the
## [constant OPPONENT_ACTION_SECONDS] a computer's new spell or ability
## stands on the chain, as they end the coin toss and the dying count. The
## computer then acts once its ordinary dwell is over, and nothing else
## changes: the player's own window to answer comes after that act, as
## before. True when a pause was running and is now cut short.
func _hurry_opponent_action() -> bool:
	if not _ai_pending or _ai_timer == null or mode != Mode.NORMAL \
			or _pending_card != null or _modal_open():
		return false
	var now := Time.get_ticks_msec()
	if _pace_action_until <= now:
		return false
	_pace_action_until = 0
	var dwell_left := maxf(0.0, _ai_timer_dwell - float(now - _ai_timer_from) / 1000.0)
	_ai_timer.time_left = minf(_ai_timer.time_left, dwell_left)
	return true
# --- end campaign 2026-12-01 ---


func _ai_step() -> void:
	_ai_pending = false
	if _thinking:
		return
	# The dwell this timer belongs to was armed before the Pause window
	# opened. Drop it on the floor: [method _close_pause] refreshes, and
	# that arms a fresh one.
	#
	# THE SAME FOR THE TOSS (2026-10-03): `_new_game` deals the opening
	# hands before [method _run_coin_toss] raises `_toss_active`, and the
	# deal's own refresh arms a dwell — which in AI Demo mode then fired
	# under the splash and the coin and had a seat act on a duel that had
	# not begun (turn 0, the mulligans still open). The toss's last line
	# refreshes, and that arms a fresh one.
	# ...AND THE SAME UNDER THE CONCEDE AND LEAVE QUESTIONS (the bug
	# campaign c12, h4-1): [method _close_pause] armed this dwell on its
	# way to opening one, and it played a turn under it.
	if is_paused() or _fullscreen_card_open() or _toss_active or mini_help_open() \
			or _question_holds_duel() or _cast_window_open():   # f-minihelp; c12 h4-1; gap review r3 Q2
		return
	var pid := _ai_seat_to_act()
	if pid != -1:
		# A short dwell may already have been armed when this spell appeared.
		# Let the same scheduler finish its reading time before any next act.
		# ONLY WHAT IS LEFT OF IT (campaign 2026-12-01, smoothness): the
		# timer counts whole frames and can fire a frame early, and a fresh
		# full dwell on top made 6 of 7 two-second pauses 2.35 s.
		var reading := _opponent_action_wait()
		if reading > 0.0:
			if not is_inside_tree():
				return
			_arm_ai_timer(reading, 0.0)
			return
		# ON A THREAD OF ITS OWN where it may be ([ThinkGate]): the screen
		# goes on drawing, and [method _await_thought] takes the rest of
		# this step once the decision is over.
		if _thinks_on_thread():
			_think_on_thread(pid)
			return
		# The opt-in timing log ([PerfLog]): the decision runs on the
		# thread that draws the screen, so its length is a frozen screen.
		var perf_start := PerfLog.now()
		var thought_from := Time.get_ticks_usec()
		_ais[pid].act(game)
		PerfLog.span("computer decision", perf_start)
		_ai_thought_seconds = float(Time.get_ticks_usec() - thought_from) / 1000000.0
		_ai_thought_frame = Engine.get_process_frames()
		# A LONG DECISION AND ITS REDRAW ARE TWO FRAMES, NOT ONE (review
		# 2026-11-21, [method redraws_next_frame]).
		if split_slow_decisions and is_inside_tree() \
				and redraws_next_frame(_ai_thought_seconds):
			_state_dirty = true
			_redraw_next_frame = true
			if not get_tree().process_frame.is_connected(_redraw_after_decision):
				get_tree().process_frame.connect(_redraw_after_decision, CONNECT_ONE_SHOT)
			return
	_refresh()   # draws what act() did (once — r1-1) and reschedules


# --- 2026-12-09: the computer thinks on a thread of its own ([ThinkGate]) ---

## May the computer's decisions run on a thread of their own at this table?
## On a display only, as [member split_slow_decisions] (the tests and the
## tools read the table right after the step they drove); a test of the
## thread itself switches it on.
var think_on_thread := DisplayServer.get_name() != "headless"
## A decision is running on its own thread: the game is its until it ends
## ([ThinkGate]); the fence over the input; when the decision began.
var _thinking := false
var _think_fence: ThinkGate.Fence = null
var _think_from := 0
var _think_perf := 0


## Does this step's decision run on a thread of its own? The machine may
## ([method ThinkGate.available]), this table is a local one ([method
## _thinks_here]), and nothing is open over the table that hears the
## pointer itself — a menu, a window, a question.
func _thinks_on_thread() -> bool:
	if not think_on_thread or not _thinks_here() or ThinkGate.busy() or not ThinkGate.available():
		return false
	if _modal_open() or not is_inside_tree():
		return false
	return not UiChrome.window_open(get_tree().root)


## A local table thinks on a thread; a LAN table's view ([SgDuelView]) and a
## replay's table say no.
func _thinks_here() -> bool:
	return true


## Seat [param pid]'s decision on a thread of its own: the input fenced, the
## decision started, [method _await_thought] asked each frame. Where no
## thread can be had, the decision runs here, as it always did.
func _think_on_thread(pid: int) -> void:
	var ai: AiPlayer = _ais[pid]
	var duel := game
	_thinking = true
	_think_from = Time.get_ticks_usec()
	_think_perf = PerfLog.now()
	_think_fence = ThinkGate.Fence.new()
	get_tree().root.add_child(_think_fence)
	ThinkGate.thinking_for(self)
	if not ThinkGate.run(func() -> void: ai.act(duel)):
		_end_thought(false)
		ai.act(duel)
		PerfLog.span("computer decision", _think_perf)
		_after_decision(_think_from)
		return
	get_tree().process_frame.connect(_await_thought)


## Each frame while the computer thinks: once its decision is over, the
## game's signals it raised are handled, the input held is played again,
## and the step goes on as after a decision made here.
func _await_thought() -> void:
	if not ThinkGate.done():
		return
	_end_thought(true)
	PerfLog.span("computer decision", _think_perf)
	if is_inside_tree():
		_after_decision(_think_from)


## The decision's thread taken back, its signals handled ([param handle]
## false: forgotten) and the fence lifted.
func _end_thought(handle: bool) -> void:
	if get_tree() != null and get_tree().process_frame.is_connected(_await_thought):
		get_tree().process_frame.disconnect(_await_thought)
	ThinkGate.join()
	_thinking = false
	if handle:
		ThinkGate.flush()
	else:
		ThinkGate.drop()
	if _think_fence != null:
		_think_fence.release(handle)
		_think_fence = null
	ThinkGate.thinking_for(null)


## The rest of a decision's step: how long it took (the dwell after it is
## shortened by as much, [method dwell_after_thinking]) and the redraw.
## A decision made on its own thread froze nothing, so its redraw is drawn
## at once.
func _after_decision(thought_from: int) -> void:
	_ai_thought_seconds = float(Time.get_ticks_usec() - thought_from) / 1000000.0
	_ai_thought_frame = Engine.get_process_frames()
	_refresh()


## Is the computer thinking on its own thread right now?
func thinking() -> bool:
	return _thinking


## The decision running waited for now and its signals handled; the redraw
## comes as after any decision ([method ThinkGate.settle]).
func settle_thought() -> void:
	if _thinking:
		_end_thought(true)
		_state_dirty = true
# --- end 2026-12-09 ---


## How long the computer's last decision took, and the frame it ended in
## ([method _ai_step]; spent by [method _maybe_schedule_ai]).
var _ai_thought_seconds := 0.0
var _ai_thought_frame := -1000
## The redraw of a slow decision is asked for at the next frame's start.
var _redraw_next_frame := false
## Is a slow decision's redraw put off to the next frame? Not headless
## (the tests and the tools, which read the table right after the step
## they drove); a test of the rule itself switches it on.
var split_slow_decisions := DisplayServer.get_name() != "headless"
## A decision this long has used up its frame — the timing log's own
## measure of a slow one, twice a 60 Hz screen's period ([PerfLog]).
const SLOW_DECISION_SECONDS := 1.0 / 30.0


## [param wait] seconds of dwell after a decision that took [param thought]
## seconds: the player has already waited that long with the old table on
## screen, so the dwell is what is left of it and never less than nothing.
## A flat dwell on top of the thinking made the computer's turn uneven —
## quick passes at one beat, a searched attack at that beat plus the
## search.
static func dwell_after_thinking(wait: float, thought: float) -> float:
	return maxf(0.0, wait - maxf(0.0, thought))


## Does a decision of [param thought] seconds leave its redraw to the next
## frame? The decision runs on the thread that draws, and the redraw that
## followed it in the same frame made the frozen frame longer by its own
## length; a decision that has already used up a frame hands the redraw to
## the next one. A quick one is drawn at once, as before.
static func redraws_next_frame(thought: float) -> bool:
	return thought >= SLOW_DECISION_SECONDS


func _redraw_after_decision() -> void:
	if not _redraw_next_frame:
		return   # something drew it meanwhile ([method _refresh])
	_redraw_next_frame = false
	_refresh()


func _on_pass() -> void:
	# NOT UNDER A CENTRE POPUP (2026-10-03). Return and Space already
	# refused to reach past the X question, the tutor picker, the mode
	# menu, the graveyard view and the held-open choice ([method
	# _on_control]); the Situation Bar's Done button — which none of them
	# covers, and which [method _done_applies] already leaves dark under
	# them — still passed priority with the half-built cast hanging under
	# the window. The popup's own buttons answer it. TARGETING never comes
	# here: Done closes a target slot there ([method _on_done]), the reason
	# the bar stays clickable over the graveyard view.
	if _modal_open():
		return
	# NOR UNDER THE QUESTION whether to give the duel up (smoothness campaign
	# 2026-12-07, duel 3): the duel stands still while it asks ([method
	# _question_holds_duel]), but a Done reached under it — the keys walked
	# out of the question onto the bar, or a click — passed priority, and
	# the computer played on from the pass once the question closed.
	if _question_holds_duel():
		return
	if mode == Mode.NORMAL and _is_human(game.priority_player):
		if config.private_hotseat():
			if not _hotseat_can_interject():
				return
			# Done ends a voluntary response; the turn player may answer it.
			_hotseat_response_seat = -1
			_hotseat_response_turn = []
		# A mid-resolution question no longer needs catching here: the ENGINE
		# holds the resolution open (MtgGame.awaiting_choice) whatever drove
		# the pass, so the overlay comes up from _refresh instead (§1.3).
		_report(game.pass_priority(game.priority_player))
		_refresh()


# ============================ THE CHOICE OVERLAY — every question (§1.3) --
#
# The engine is synchronous: when Junún Efreet's upkeep trigger resolves it
# asks "Pay {B}{B} to keep Junún Efreet?" and needs the answer inside that
# call, so no dialog can open in the middle of it. The engine's answer is a
# PRE-FLIGHT (MtgGame._preflight): it resolves the item once over a
# GameSnapshot to find out what it asks, rewinds, and HOLDS the resolution
# open on MtgGame.awaiting_choice. This is where that question is answered.
#
# One overlay serves all four kinds, which is s30's design
# (`duel.go:2596-2762` — handleChoiceRequest / initChoiceUI /
# respondToChoice / drawChoiceUI): dim the board, put the REASON at the top,
# show the reason's CARD, and list the options as `"%d. %s"` lines answerable
# by the number keys 1-9. Ours wears the 1997 window that already asks this
# kind of question — the Primal Clay modal screen, enlarged card left and
# choice lines right (`prompts.txt:670`) — because the original had no
# generic chooser of its own and that is the closest thing it had.
#
# The WORDS are the original's, per kind:
# - YES_NO   `Yes` / `No` (`@CYCLONE`, promptsX1.txt:88-90), except an upkeep
#            cost, which has its own pair (`@PROMPT_PAYUPKEEP`).
# - COLOR    `Select a color.` (`@ALCHORS_TOMB`, promptsX2.txt:11) over
#            `White` / `Blue` / `Black` / `Red` / `Green` (UIStrings.txt:610).
# - CARD     the candidates by name, and `Cancel.` (prompts.txt:949) only
#            where declining is legal — a search may fail to find.
# - DISCARD  `Select card to discard.` (`@PROMPT_DISCARDACARD` entry 1,
#            UIStrings.txt:1106), one click per card until the count is met.

var _choice_overlay: Control = null
## DISCARD questions take several clicks: the option INDICES picked so far.
## Indices, not names, because a hand can hold two Grizzly Bears and picking
## the same LINE twice must not read as picking two different cards.
var _choice_picks := PackedInt32Array()


## The two buttons a yes/no card question wears. `Yes` / `No` are the
## original's general pair (`@CYCLONE`, promptsX1.txt:88-90), but an
## UPKEEP COST has its own words — `@PROMPT_PAYUPKEEP`
## (Program/UIStrings.txt:1129) is `Pay Upkeep costs.` / `Don't pay
## Upkeep.` — and naming the action beats a bare Yes on the one question
## the player meets every single turn.
##
## What makes a question an upkeep cost: it begins with "Pay" (how all 50
## of the "you may pay" triggers phrase themselves) AND it is asked in the
## upkeep step, or names the upkeep outright. [param step] is the
## PlayerChoice's own — 33 of the 47 in-resolution questions are asked by an
## UPKEEP_START trigger, and the step is what tells "Pay {B}{B} to keep
## Junún Efreet?" from Urza's Chalice's "Pay {1} to gain 1 life?", which
## wears no cost of upkeep and keeps the general pair.
##
## Attack and block costs have their own strings again (`Pay for attacker` /
## `Pay for blocker`) and are asked in the combat steps, so they are not
## swallowed here — they are a separate item (§6.17).
##
## [param by_hand] ([member PlayerChoice.by_hand], GitHub issue #32) adds the
## third line, LAST: 1 and 2 keep the meaning the hand knows, and an older
## LAN guest's do too.
static func yes_no_labels(prompt: String, step := -1, by_hand := false) -> Array:
	var labels: Array = ["Yes", "No"]
	var upkeep := prompt.begins_with("Pay") and (step == Mtg.Step.UPKEEP
			or prompt.to_lower().contains("upkeep"))
	if upkeep:
		labels = ["Pay Upkeep costs.", "Don't pay Upkeep."]
	if by_hand:
		labels.append(PAY_BY_HAND_UPKEEP if upkeep else PAY_BY_HAND)
	return labels


## `[QoL]` "Yes, and I choose the mana" ([constant PlayerChoice.YES_BY_HAND]).
const PAY_BY_HAND := "Yes, choose the mana"
const PAY_BY_HAND_UPKEEP := "Pay, and choose the mana."


## The colours a COLOR question offers, in the original's own order and
## spelling — `@DIALOG_DUELOPTIONS`' territory list, UIStrings.txt:610-614.
const COLOR_CHOICES := [
	Mtg.ManaColor.W, Mtg.ManaColor.U, Mtg.ManaColor.B,
	Mtg.ManaColor.R, Mtg.ManaColor.G,
]

## "THE COLOR OR COLORS OF YOUR CHOICE" (Dream Coat, Prismatic Lace,
## Shyft; hunt of 2026-10-21). A colour question whose [member
## PlayerChoice.count] is above 1 may be answered with several colours:
## each line ticks or unticks one, the discard window's way, and this last
## line answers with every colour ticked — a colour MASK, which
## [method MtgGame.set_color] takes and [method HumanAgent.answer_color]
## passes on as it is. A question for one colour is answered by its click.
const COLORS_DONE := "Done."


## May [param choice] be answered with several colours ([constant
## COLORS_DONE])?
static func choice_takes_colors(choice: PlayerChoice) -> bool:
	return choice.kind == PlayerChoice.Kind.COLOR and choice.count > 1


## The colours [param choice] actually offers, in the order the lines list
## them. Every question asked inside a resolution offers all five; a mana
## source's does not — Fellwar Stone offers only what the opponent's lands
## could make, and a line the engine would then have to substitute away is
## worse than no line at all.
static func choice_colors(choice: PlayerChoice) -> Array:
	return COLOR_CHOICES if choice.colors.is_empty() else Array(choice.colors)


## The option LABELS [param choice] wears, in order. Static and pure so the
## wording can be pinned without a screen (tests/ui/test_duel_prompts.gd).
## [param decline] words an optional CARD question's last line, the legal
## "choose nothing" — `Cancel.` unless the screen knows better ([method
## _decline_label]: a land's entry payment, where declining COSTS the land).
static func choice_options(choice: PlayerChoice, decline := "Cancel.") -> Array:
	match choice.kind:
		PlayerChoice.Kind.YES_NO:
			return yes_no_labels(choice.prompt, choice.step, choice.by_hand)
		PlayerChoice.Kind.COLOR:
			var colors: Array = []
			for flag in choice_colors(choice):
				colors.append(Mtg.COLOR_NAMES[flag])
			if choice_takes_colors(choice):
				colors.append(COLORS_DONE)
			return colors
		PlayerChoice.Kind.CARD:
			var names: Array = []
			for line in choice_card_lines(choice):
				names.append(line["label"])
			if offers_keep_order(choice):
				names.append(KEEP_ORDER_LINE)
			if choice.optional:
				# prompts.txt:949 — fail to find; a question that words its
				# own way out (a payment's "Tap the rest for me") says it.
				names.append(choice.decline_label if choice.decline_label != "" else decline)
			return names
		PlayerChoice.Kind.DISCARD:
			var hand: Array = []
			for inst in choice.candidates:
				hand.append((inst as CardInstance).data.card_name)
			return hand
		PlayerChoice.Kind.OPTION:
			# The caller already wrote the labels and reads the INDEX back,
			# so nothing here needs to know what an option means — but for
			# a target's candidates, whose bare names are told apart here.
			return _target_lines(choice)
	return []


## An OPTION question's lines. Where they stand for cards ([member
## PlayerChoice.option_cards]: "target creature or player") each bare name is
## given the card's words, [method choice_card_lines]' own; any other label is
## the caller's, as it is.
static func _target_lines(choice: PlayerChoice) -> Array:
	var lines: Array = Array(choice.options)
	if choice.option_cards.size() != lines.size():
		return lines
	var namesakes := {}
	var seats := {}
	for card: CardInstance in choice.option_cards:
		if card != null and card.zone == Mtg.Zone.BATTLEFIELD:
			var shown := _candidate_name(card, choice.pid)
			namesakes[shown] = int(namesakes.get(shown, 0)) + 1
			seats[card.controller_id] = true
	for i in lines.size():
		var card := choice.option_cards[i]
		if card != null and card.zone == Mtg.Zone.BATTLEFIELD \
				and String(lines[i]) == (MtgGame.FACE_DOWN_NAME if card.face_down else card.data.card_name):
			lines[i] = _permanent_line(card, choice.pid, namesakes, seats.size() > 1)
	return lines


## A PERMANENT'S LINE in a question ([member PlayerChoice.pid]'s eyes): its
## name, its ID tag among namesakes, and what tells it from the rest ([method
## permanent_note]).
static func _permanent_line(card: CardInstance, pid: int, namesakes: Dictionary, both_sides: bool) -> String:
	var shown := _candidate_name(card, pid)
	var among := int(namesakes.get(shown, 0)) > 1
	return shown + (" #%d" % card.id if card.face_down or among else "") \
		+ permanent_note(card, ("yours" if card.controller_id == pid else "theirs") if both_sides else "",
			among and card.tapped)


## " (2/2, 1 damage, yours, tapped)" — WHAT IS SEEN OF A PERMANENT ON THE
## TABLE, which the question's window lies over (GitHub issue #67: two
## creatures of one name, and how much would kill which): a creature's power
## and toughness as they stand and the damage on it, the card a changed land is
## ("Forest (was Island)", issue #76), [param whose] where both sides are
## listed, and that it is tapped. "" for nothing to say. Of a
## face-down creature no numbers: nothing here may hint at the card.
static func permanent_note(card: CardInstance, whose := "", tapped := false) -> String:
	var parts: PackedStringArray = []
	if card.zone == Mtg.Zone.BATTLEFIELD and card.is_creature() and not card.face_down:
		parts.append("%d/%d" % [card.cur_power, card.cur_toughness])
		if card.damage > 0:
			parts.append("%d damage" % card.damage)
	if not card.face_down and card.table_name() != card.data.card_name:
		parts.append("was " + card.data.card_name)
	if whose != "":
		parts.append(whose)
	if tapped:
		parts.append("tapped")
	return " (%s)" % ", ".join(parts) if not parts.is_empty() else ""


## THE ONE-CLICK END OF AN "IN ANY ORDER" SEQUENCE (Pack 8 — Teferi's
## Puzzle Box, which asks once per card in the hand, every draw step):
## the line that answers this pick with the first card listed and every
## later pick of the same sequence the same way, i.e. the rest go in the
## order they are listed. Offered on a question that says it is one pick
## of such a sequence ([member PlayerChoice.in_order], [method
## DecisionAgent.choose_card_in_order]) with more than one card left;
## any order is legal and the cards go where nobody can see them, so it
## takes nothing from the player but clicks.
const KEEP_ORDER_LINE := "Done — keep this order."


static func offers_keep_order(choice: PlayerChoice) -> bool:
	return choice.kind == PlayerChoice.Kind.CARD and choice.in_order \
		and choice_card_lines(choice).size() > 1


## A CARD question's lines, `{label, answer}` each, in order — the labels
## are what [method choice_options] lists and the answers what
## [method _on_choice_option] hands to MtgGame.answer_choice, built
## together so the two cannot drift.
##
## A library search lists a NAME once and answers by name (a shuffle between
## the question and the answer can replace the instances; see
## HumanAgent.answer_card). Hand choices list every physical copy, labelled
## "copy 1 of 2" when names repeat, and answer by instance id. The question
## remembers newly drawn hand candidates even after preflight rewinds them
## into the library, so Sylvan Library still shows both Forests.
## A PERMANENT is also individual:
## two Grizzly Bears on the battlefield are two objects, one of them
## pumped or blocking, and "Select creature to sacrifice." (Ashnod's
## Altar) must be able to name either — so those are listed one line per
## object, told apart by the number the card's own ID tag shows (Ctrl+T),
## and answered by INSTANCE ID (2026-09-02).
##
## A FACE-DOWN PERMANENT (gap review 2026-11-10, r3-2) is listed by
## [method _candidate_name]: another seat's as [constant FACE_DOWN_LINE] —
## a Clone's question named the computer's Illusionary Mask creature, and a
## face-up namesake beside it grew an ID tag that gave it away too, so
## namesakes are counted by the words SHOWN — and the chooser's own by its
## name (CR 708.5). Either is told apart by its ID tag, the one thing that
## tells face-down permanents apart on the table (CR 708.6).
##
## A GRAVEYARD CARD is public and its own object (rules campaign
## 2026-12-09): Necromancy's "target creature card from a graveyard" listed
## a Grizzly Bears in each graveyard once, by name, and the answer took
## whichever came first. Each is its own line, answered by instance id, and
## namesakes are told apart by [DuelScreen.GraveyardLines] — the same
## words at an SGManalink table (SgDuelActions).
##
## AND A TAPPED NAMESAKE SAYS SO ([constant TAPPED_NOTE], GitHub issue #53):
## the Islands a Leviathan eats are best the ones already used, and the tag
## alone told them apart without saying which those were. A creature says its
## power and toughness too, and whose it is where both sides are listed
## ([method permanent_note], issue #67).
const TAPPED_NOTE := " (tapped)"

static func choice_card_lines(choice: PlayerChoice) -> Array:
	var lines: Array = []
	var seen := {}
	var namesakes := {}
	var copies_seen := {}
	var graves := GraveyardLines.new(choice)
	for inst in choice.candidates:
		var card_name := _candidate_name(inst, choice.pid)
		namesakes[card_name] = int(namesakes.get(card_name, 0)) + 1
	# "Keep which Tolarian Academy?" (the modern legend rule) lists copies
	# of one name: each line says tapped or untapped, its counters and
	# what is attached to it ([method LegendRule.state_note]).
	var legend_question := LegendRule.is_question(choice)
	var seats := {}
	for card: CardInstance in choice.candidates:
		if card.zone == Mtg.Zone.BATTLEFIELD:
			seats[card.controller_id] = true
	for inst in choice.candidates:
		var card: CardInstance = inst
		var card_name := _candidate_name(card, choice.pid)
		if card.zone == Mtg.Zone.BATTLEFIELD:
			var label := card_name + " #%d" % card.id + LegendRule.state_note(card) if legend_question \
				else _permanent_line(card, choice.pid, namesakes, seats.size() > 1)
			lines.append({"label": label, "answer": card.id})
			continue
		if choice.is_hand_candidate(card):
			copies_seen[card_name] = int(copies_seen.get(card_name, 0)) + 1
			var label := card_name
			if int(namesakes[card_name]) > 1:
				label += " (copy %d of %d)" % [copies_seen[card_name], namesakes[card_name]]
			lines.append({"label": label, "answer": card.id})
			continue
		if card.zone == Mtg.Zone.GRAVEYARD:
			lines.append({"label": graves.label(card), "answer": card.id})
			continue
		if seen.has(card_name):
			continue
		seen[card_name] = true
		lines.append({"label": card_name, "answer": card_name})
	return lines


## THE WORDS OF A GRAVEYARD CARD'S LINE in a card question (rules campaign
## 2026-12-09), for the local screen and an SGManalink table alike: its name
## alone when no other candidate shares it; otherwise the pile it lies in,
## as the graveyard view titles the piles ("your graveyard", the
## opponent's), and — two of a name in one pile — its copy, as the hand's
## copies are numbered: "Grizzly Bears (your graveyard, copy 1 of 2)".
## Built once per question over its candidates.
class GraveyardLines extends RefCounted:
	var _pid := -1
	var _namesakes := {}
	var _in_pile := {}
	var _seen := {}

	func _init(choice: PlayerChoice) -> void:
		_pid = choice.pid
		for card: CardInstance in choice.candidates:
			if card.zone != Mtg.Zone.GRAVEYARD:
				continue
			var card_name := card.data.card_name
			_namesakes[card_name] = int(_namesakes.get(card_name, 0)) + 1
			var pile := "%s|%d" % [card_name, card.owner_id]
			_in_pile[pile] = int(_in_pile.get(pile, 0)) + 1

	func label(card: CardInstance) -> String:
		var card_name := card.data.card_name
		if int(_namesakes.get(card_name, 0)) <= 1:
			return card_name
		var where := "your graveyard" if card.owner_id == _pid else "opponent's graveyard"
		var pile := "%s|%d" % [card_name, card.owner_id]
		var copies := int(_in_pile.get(pile, 1))
		if copies <= 1:
			return "%s (%s)" % [card_name, where]
		_seen[pile] = int(_seen.get(pile, 0)) + 1
		return "%s (%s, copy %d of %d)" % [card_name, where, int(_seen[pile]), copies]


## A face-down battlefield candidate another seat controls: the SGManalink
## table's own words for it (`SgDuelActions.target_label`).
const FACE_DOWN_LINE := "Face-down creature"
## The chooser's own face-down permanent: its name, and that it is face
## down — a copy of it copies a nameless 2/2 (CR 708.2), not the card.
const FACE_DOWN_OWN_LINE := "%s (face down)"


## The words a CARD question lists [param card] by for the seat
## [param chooser] (gap review 2026-11-10, r3-2): what the table calls it
## ([method CardInstance.table_name]: a land changed to a Forest is listed as
## the Forest it is asked for as), but for a face-down permanent — which only
## its controller may look at (CR 708.5).
static func _candidate_name(card: CardInstance, chooser: int) -> String:
	if not card.face_down or card.zone != Mtg.Zone.BATTLEFIELD:
		return card.table_name()
	if card.controller_id == chooser:
		return FACE_DOWN_OWN_LINE % card.data.card_name
	return FACE_DOWN_LINE


## The line above the options: the question in the caller's own words, or
## the original's for a discard, which has no prompt of its own.
static func choice_question(choice: PlayerChoice) -> String:
	if choice.kind == PlayerChoice.Kind.COLOR and not choice.is_cost:
		return "Select a color."
	# A COST's colour question is asked as a MANA SOURCE is tapped, and the
	# original gives that its own line rather than the generic one:
	# `@MULTIMANA` (Text.res:2057-2059) is `%s: What kind of mana?`, spelled
	# out for this pool's one such card by `@FELLWAR_STONE`
	# (prompts.txt:372-374) as `Fellwar Stone: What kind of mana?`. The
	# engine writes it (PlayerChoice.mana_color_prompt), so it arrives here
	# as the choice's own prompt.
	return choice.prompt + (" " + choice.note if choice.note != "" else "")


## Is the overlay showing a question that is not answered by ONE click?
## Only DISCARD, which takes [member PlayerChoice.count] of them.
static func choice_is_multi(choice: PlayerChoice) -> bool:
	return choice.kind == PlayerChoice.Kind.DISCARD and choice.count > 1


# --- campaign 2026-10-12 f-duel: number questions (b6-1) ---
#
# A NUMBER QUESTION READS AS ITS NUMBERS. "Choose a number" is one OPTION
# question whose answers are the numbers themselves
# ([method DecisionAgent.choose_number]: Land Tax's "up to 3", Power Leak,
# Mind Bomb, Shapeshifter, Tetravus...), and the trigger's "How many
# targets?" lists "0 targets", "1 target", "2 targets". Drawn with s30's
# line numbers they read "1. 0", "2. 1", "3. 2", "4. 3", and the 3 key —
# which answers the third LINE — fetched two lands for Land Tax. Read off
# the labels rather than a flag on the question, so an SGManalink table,
# whose questions arrive as labels only, reads them the same way.

## The whole number a choice line starts with — "3", "2 targets" — or -1.
static func _line_number(label: String) -> int:
	var head := label.get_slice(" ", 0)
	if head.is_empty() or not head.is_valid_int() or not head.lstrip("0123456789").is_empty():
		return -1
	return head.to_int()


## Does [param choice] read as numbers: an OPTION question each of whose
## lines starts with its own whole number, no two the same?
static func choice_reads_as_numbers(choice: PlayerChoice) -> bool:
	if choice == null or choice.kind != PlayerChoice.Kind.OPTION or choice.options.is_empty():
		return false
	var seen := {}
	for label in choice.options:
		var n := _line_number(String(label))
		if n < 0 or seen.has(n):
			return false
		seen[n] = true
	return true


## The line the number key [param digit] (1 to 9) answers: on a number
## question the line that says that number (-1 when none does), on any
## other the [param digit]-th line.
static func choice_line_for_digit(choice: PlayerChoice, digit: int) -> int:
	if not choice_reads_as_numbers(choice):
		return digit - 1
	for i in choice.options.size():
		if _line_number(String(choice.options[i])) == digit:
			return i
	return -1
# --- end campaign 2026-10-12 f-duel (b6-1) ---


## Open the overlay for whatever the engine is holding open. Idempotent —
## _refresh calls it on every state change.
func _open_choice_overlay() -> void:
	# Never over a finished duel ([method _on_game_over]): a question the
	# engine still holds then is about a duel nobody plays on.
	if _choice_overlay != null or game.awaiting_choice == null or game.game_over:
		return
	if config.private_hotseat() and not _hotseat_revealed:
		return
	var choice: PlayerChoice = game.awaiting_choice
	if not _humans.has(choice.pid) or DisplayServer.get_name() == "headless":
		return
	_choice_picks = PackedInt32Array()
	_choice_walking = false
	_choice_focus = -1
	_build_choice_overlay(choice)


func _build_choice_overlay(choice: PlayerChoice) -> void:
	_choice_folded = false
	# repository check 2026-10-13 fx-code (c1-1): a question for this seat
	# closes the mini help ([method _settle_question]).
	var help_gave_way := mini_help_open()
	if help_gave_way:
		_mini_help.dismiss()
	# s30's `vector.FillRect(..., color.RGBA{0,0,0,160})`: the board stays
	# readable behind the question but stops competing with it.
	var scrim := ColorRect.new()
	scrim.color = Color8(0, 0, 0, 160)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.z_index = 190
	add_child(scrim)
	_choice_overlay = scrim
	_keep_windows_over(scrim)   # issue #54

	var dialog := OriginalDialog.create("", Vector2(552, 402), "big_card_panel")
	# THE SCRIM CARRIES THE QUESTION'S Z (hunt of 2026-10-21). A z is
	# relative to the parent's, so the dialog's own 200 put the question
	# at 390: drawn over the Pause window (270), the leave question and the
	# End of Duel window, while those — later in the tree — took the
	# clicks. The player saw the question and clicked its lines; the hidden
	# Pause window's buttons under them answered (Exit game among them).
	dialog.z_index = 0
	dialog.set_meta(PadFocus.SAME, choice.get_instance_id())   # redrawn at each tick
	if upright_on():
		# Upright, scaled to the canvas BEFORE it enters: entering, a window
		# wider than the screen is cut to it ([method OriginalDialog.keep_on_screen])
		# and its lines, set for its own width, would run out of it.
		_scale_dialog(dialog)
	scrim.add_child(dialog)
	# THE UI SCALE REACHES IT TOO (0.50.65 bug campaign, k3-3): it stands on
	# its scrim, not on this screen, so [method _on_child_entered_for_scale]
	# never saw it and the question stayed at 100% under a 150% bar.
	_scale_dialog(dialog)
	# The REASON'S CARD, left — s30 draws `req.Reason`'s image and so do we.
	# It is also where a CARD LINE shows its card while the pointer (or the
	# pad's focus) is on it ([method _preview_choice_line]).
	var asking := _choice_source_card(choice)
	var face: CardPreview = null
	if asking != null or choice_lists_cards(choice):
		face = CardPreview.new()
		# DOCKED: it lives in the window. An undocked card parks itself in
		# the middle of the screen whenever it shows a card (the examine
		# popup), which would put it over the choice lines on every hover.
		face.docked = true
		face.scale = Vector2(0.9, 0.9)
		face.position = Vector2(18, 12)
		dialog.add_child(face)
		face.mouse_filter = Control.MOUSE_FILTER_STOP
		face.gui_input.connect(_on_choice_card_input.bind(face))
		scrim.set_meta(CHOICE_FACE_META, face)
		_preview_choice_line(face, asking)
	var lines := dialog.side_column(26, 6)
	# `@PROMPT_NEWFULLCARD` (UIStrings.txt:1114) is "%s selects:" — the
	# original announces WHO is choosing before it lists the choices.
	lines.add_child(OriginalDialog.label("You select:", 16, true))
	if choice.asker_name() != "":
		var reason := OriginalDialog.label(choice.asker_name(), 14)
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(reason)
	var question := OriginalDialog.label(choice_question(choice), 14)
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question.add_theme_color_override("font_color", OriginalDialog.HIGHLIGHT)
	# The options scroll: a library search can offer thirty names where an
	# upkeep cost offers two, and the window is one size.
	var column := OriginalDialog.side_list(lines)
	var scroll := column.get_parent() as ScrollContainer
	if OriginalDialog.side_words_scroll(question):
		column.add_child(question)      # it would leave the answers no room
	else:
		lines.add_child(question)
		lines.move_child(question, scroll.get_index())
	var labels := choice_options(choice, _decline_label(choice))
	# A rule-authorized look can precede the question (for example Visions).
	# Keep that information in the same scrollable area as the answers.
	for info in choice.information:
		if int(info.get("viewer", -2)) not in [-1, choice.pid]: continue
		var revealed := OriginalDialog.label(String(info.title) + "\n" + "\n".join(info.cards), 14)
		revealed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(revealed)
	var walk: Array = []
	var searchable := choice_searchable(choice)
	# A long list's first lines now, the rest over the next frames (sduel-1).
	var made := _choice_lines_at_open(searchable, labels.size())
	for i in made:
		var line := _make_choice_line(choice, labels, i, face, asking, searchable)
		column.add_child(line)
		walk.append(line)
	var search: LineEdit = null
	if searchable:
		search = LineEdit.new()
		search.name = "ChoiceSearch"
		search.placeholder_text = "Search by name"
		# A paste is held to the longest name the game knows (the robustness
		# campaign of 2026-12-16, rshell-1), as the barred cards' box is.
		search.max_length = Handicaps.NAME_MOST
		search.custom_minimum_size = Vector2(235, 0)
		lines.add_child(search)
		lines.move_child(search, scroll.get_index())
		walk.push_front(search)
	if choice.is_cost and not choice.adverse:
		# A COST question can be backed out of — nothing is paid until the
		# whole cost is known (CR 601.2h; MtgGame.cancel_choice). "Cancel"
		# is one of the three 1997 buttons (@DIALOGBUTTONS), and the scrim
		# otherwise leaves no way even to the territory menu: one click on
		# Ashnod's Altar used to mean a sacrifice or a concede.
		var back := OriginalDialog.button("Cancel")
		back.pressed.connect(_withdraw_choice)
		back.gui_input.connect(_note_choice_pointer)
		lines.add_child(back)
		walk.append(back)
	_add_fold_gadget(dialog)
	if searchable:
		OriginalDialog.relink_lines(dialog, walk)   # sduel-1: later, only what moved
	else:
		OriginalDialog.walk_lines(dialog, walk)
	_free_keys_from_table(dialog)
	if search != null:
		var keys: Array[String] = []
		for i in made:   # sduel-1: the rest come with their lines
			keys.append(CardRegistry.name_key(String(labels[i])))
		# One walk for the search line's two handlers and the lines to come.
		var shared := walk.duplicate()
		search.text_changed.connect(_filter_choice_lines.bind(dialog, scroll, shared, keys))
		search.text_submitted.connect(_answer_choice_search.bind(shared))
		if made < labels.size():
			_grow_choice_lines_later(scrim, dialog, column, choice, labels, made, face, asking,
				shared, keys, 1 if choice.is_cost and not choice.adverse else 0)
		# Typing begins at once (the list is too long to walk).
		search.grab_focus.call_deferred()
	# A WINDOW REDRAWN UNDER THE ARROWS keeps them on the same line: a
	# discard's tick or a colour's redraws the whole window.
	if _choice_walking and _choice_focus >= 0 and _choice_focus < walk.size() \
			and walk[_choice_focus] is Control and (walk[_choice_focus] as Control).is_visible_in_tree():
		(walk[_choice_focus] as Control).grab_focus()
	_add_private_hide_action(scrim)
	# THE KEYS AND THE CONTROLLER ARE THE TOP WINDOW'S TOO (issue #54): the
	# question just took both from the revealed cards still lying over it.
	if reveal_window_open():
		_reveal_window.focus_first_button.call_deferred()
		PadFocus.opened(_reveal_window, true)
	if help_gave_way:   # repository check 2026-10-13 fx-code (c1-1)
		_settle_question(scrim)


## THE CARD A LINE NAMES, BIG (the owner, 2026-11-07, on Bazaar of
## Baghdad's discard: "a large card should show cards you hover over in the
## list … sometimes you don't remember a card by name"). The window's large
## card shows [param inst] — the hovered line's card, or the question's own
## card again when the pointer leaves — face down when this seat may not
## see its face ([method _may_show_face]), and nothing when there is none.
func _preview_choice_line(face: CardPreview, inst: CardInstance) -> void:
	if not is_instance_valid(face):
		return
	face.visible = inst != null
	if inst == null:
		return
	if _may_show_face(inst):
		face.show_card(inst)
	else:
		face.show_back()


## Where the question's window keeps its large card.
const CHOICE_FACE_META := &"choice_face"


## THE QUESTION'S CARD, FULL SIZE (GitHub issue #33: with the question up
## no card could be read). A click or a tap on the window's large card, or
## the read key, opens the reader the showcase opens on a click; closing it
## is back at the question. False when there is no card, or its face is not
## this seat's to see.
func _read_choice_card() -> bool:
	if _choice_overlay == null or not _choice_overlay.has_meta(CHOICE_FACE_META) \
			or _fullscreen_card == null or is_paused() or _window_above_selection():
		return false
	var face: Variant = _choice_overlay.get_meta(CHOICE_FACE_META)
	if not is_instance_valid(face) or not (face as CardPreview).visible:
		return false
	return _fullscreen_card.open_instance((face as CardPreview)._shown)


func _on_choice_card_input(event: InputEvent, face: CardPreview) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and Settings.fullscreen_cards() \
			and _read_choice_card():
		face.accept_event()


# --- 2026-12-09: a long list takes a search line ---
## A LONG LIST TAKES A SEARCH LINE (2026-12-09, `[QoL]`). Ring of Ma'rûf's
## pick of any card of the 1997 game lists some nine hundred names; the
## 1997 picker had its own filters, and ours has a line to type in:
## typing keeps the lines whose names hold what is typed (case, accents,
## spaces and signs aside — [method CardRegistry.name_key]), and Enter
## answers the first line left. One pick, never a question that ticks
## several lines: its redraw would lose what was typed.
const CHOICE_SEARCH_FROM := 40


static func choice_searchable(choice: PlayerChoice) -> bool:
	return choice.kind in [PlayerChoice.Kind.OPTION, PlayerChoice.Kind.CARD] \
		and choice.count <= 1 and choice_options(choice).size() > CHOICE_SEARCH_FROM


## Does the line [param key] ([method CardRegistry.name_key] of its label)
## answer to what was [param typed]? Everything does to nothing typed.
static func choice_line_matches(key: String, typed: String) -> bool:
	var want := CardRegistry.name_key(typed)
	return want == "" or key.contains(want)


## The search line's filter: only the lines that match stay, the arrows
## walk only those, and the list goes back to its top.
func _filter_choice_lines(typed: String, dialog: Control, scroll: ScrollContainer,
		walk: Array, keys: Array[String]) -> void:
	var shown: Array = []
	# Folded ONCE a change, not once a line (the robustness campaign of
	# 2026-12-16, rshell-1): a pasted deck list froze every key for seconds.
	# The test is [method choice_line_matches]' own.
	var want := CardRegistry.name_key(typed)
	_note_choice_want(dialog, want)   # sduel-1: the lines to come come in filtered
	for line in walk:
		if not is_instance_valid(line):
			continue
		if (line as Control).has_meta(CHOICE_INDEX_META):
			var index := int((line as Control).get_meta(CHOICE_INDEX_META))
			(line as Control).visible = index < keys.size() \
				and (want == "" or keys[index].contains(want))
		if (line as Control).visible:
			shown.append(line)
	OriginalDialog.relink_lines(dialog, shown)   # sduel-1: only the lines whose neighbours moved
	scroll.scroll_vertical = 0


## A long list's line shows its card when first pointed at, and keeps it
## ([constant CHOICE_CARD_META]): nine hundred cards made up front held the
## window back a fifth of a second.
func _preview_choice_index(face: CardPreview, line: Control, choice: PlayerChoice,
		index: int) -> void:
	if not line.has_meta(CHOICE_CARD_META):
		var shown := choice_line_card(choice, index)
		if shown == null:
			return
		line.set_meta(CHOICE_CARD_META, shown)
	_preview_choice_line(face, line.get_meta(CHOICE_CARD_META))


## Enter in the search line answers the first line still shown — once
## something is typed, so an Enter held over from the last question
## answers nothing.
func _answer_choice_search(typed: String, walk: Array) -> void:
	if CardRegistry.name_key(typed) == "":
		return
	_finish_choice_lines()   # sduel-1: the first match may be a line still to come
	for line in walk:
		if is_instance_valid(line) and (line as Control).visible \
				and (line as Control).has_meta(CHOICE_INDEX_META):
			_on_choice_option(int((line as Control).get_meta(CHOICE_INDEX_META)))
			return
# --- end 2026-12-09 ---


# --- the smoothness campaign of 2026-12-16 (sduel-1): a long list comes in over frames ---
## A LONG LIST COMES IN OVER FRAMES. Ring of Ma'rûf's pick lists every card
## of the 1997 game, some nine hundred lines, and the window built them all
## in the frame it opened: 105 ms, then a 30 ms frame to lay them out (half
## a second on a Quest). A list that takes the search line ([method
## choice_searchable]) now opens with this many lines — more than the
## window shows, and every line a number key answers —
const CHOICE_LINES_AT_ONCE := 40
## — and the rest follow over the next frames, this many microseconds of
## them a frame, and never fewer than [constant CHOICE_LINES_LEAST] lines a
## frame (a slow machine gets there too). The same words, the same order,
## the same answers once they are in; what is typed before then filters the
## lines still to come, and Enter answers the first line that matches,
## made or not ([method _finish_choice_lines]). A long list's window is
## taken down over frames the same way ([method _take_down_later]).
const CHOICE_LINES_USEC := 4000
const CHOICE_LINES_LEAST := 8
## Where a long list's window keeps the column its lines stand in.
const CHOICE_COLUMN_META := &"choice_column"
## The long list still coming in — its window and what its lines are made
## of — or empty.
var _choice_rest: Dictionary = {}
## Long lists' windows that were closed and are being taken down.
var _choice_takedowns: Array = []


## Is a long list's window still taking its lines in?
func choice_lines_coming() -> bool:
	return not _choice_rest.is_empty()


## How many of a question's [param count] lines its window makes in the
## frame it opens: all of a short list's, and of a window redrawn under the
## arrows (which hands the keys back to a line); the first
## [constant CHOICE_LINES_AT_ONCE] of a long one.
func _choice_lines_at_open(searchable: bool, count: int) -> int:
	if not searchable or (_choice_walking and _choice_focus >= 0) or not is_inside_tree():
		return count
	return mini(count, CHOICE_LINES_AT_ONCE)


## The [param i]-th line of [param choice]'s window: its words, its index,
## and what a press, the keys and the pointer do on it.
func _make_choice_line(choice: PlayerChoice, labels: Array, i: int, face: CardPreview,
		asking: CardInstance, searchable: bool) -> Button:
	# s30's `fmt.Sprintf("%d. %s", i+1, opt.Label)` and its number keys
	# — except on a NUMBER question, whose lines are their own numbers
	# and whose digit k answers k (campaign 2026-10-12, b6-1).
	var text: String = "%d. %s" % [i + 1, labels[i]] if i < 9 \
			and not choice_reads_as_numbers(choice) \
		else String(labels[i])
	if _choice_picks.has(i):
		text += "  *"
	var line := OriginalDialog.choice_line(text)
	line.set_meta(CHOICE_INDEX_META, i)
	line.pressed.connect(_on_choice_option.bind(i))
	line.focus_entered.connect(_note_choice_focus.bind(i))
	line.gui_input.connect(_note_choice_pointer)
	if face != null and searchable and choice.kind == PlayerChoice.Kind.OPTION:
		# A long list's card is made when its line is first pointed at.
		line.mouse_entered.connect(_preview_choice_index.bind(face, line, choice, i))
		line.focus_entered.connect(_preview_choice_index.bind(face, line, choice, i))
	else:
		var shown := choice_line_card(choice, i)
		if face != null and shown != null:
			line.set_meta(CHOICE_CARD_META, shown)
			line.mouse_entered.connect(_preview_choice_line.bind(face, shown))
			line.focus_entered.connect(_preview_choice_line.bind(face, shown))
	if face != null:
		# The pointer leaving goes back to the line the arrows hold, or
		# else to the question's own card.
		line.mouse_exited.connect(_preview_choice_rest.bind(face, asking))
	return line


## The lines of a long list after the first [param made]: the frames that
## follow make them ([method _grow_choice_lines]) into [param column], and
## into [param walk] — the search line's handlers' own — before its last
## [param tail] entries (a Cancel button).
func _grow_choice_lines_later(scrim: Control, dialog: Control, column: Control,
		choice: PlayerChoice, labels: Array, made: int, face: CardPreview,
		asking: CardInstance, walk: Array, keys: Array[String], tail: int) -> void:
	_stop_choice_lines()
	_choice_rest = {"scrim": scrim, "dialog": dialog, "column": column, "choice": choice,
		"labels": labels, "next": made, "face": face, "asking": asking, "walk": walk,
		"keys": keys, "tail": tail, "want": ""}
	scrim.set_meta(CHOICE_COLUMN_META, column)
	if not get_tree().process_frame.is_connected(_grow_choice_lines):
		get_tree().process_frame.connect(_grow_choice_lines)


## One frame's lines of the long list coming in — [param budget_usec] of
## them, all of them when negative — each shown or not as the search line
## reads now, and the arrows' walk linked again where it moved. The last
## line in lets go.
func _grow_choice_lines(budget_usec := CHOICE_LINES_USEC) -> void:
	var rest := _choice_rest
	if rest.is_empty():
		_stop_choice_lines()
		return
	var scrim: Variant = rest.get("scrim")
	if not is_instance_valid(scrim) or scrim != _choice_overlay:
		_stop_choice_lines()   # the window closed, or another took its place
		return
	if _thinking and budget_usec >= 0:
		return   # a line may read the game, which is the computer's decision's now
	var started := Time.get_ticks_usec()
	var choice: PlayerChoice = rest.choice
	var labels: Array = rest.labels
	var column: Control = rest.column
	var walk: Array = rest.walk
	var keys: Array[String] = rest.keys
	var want := String(rest.want)
	var at := walk.size() - int(rest.tail)
	var made := int(rest.next)
	var count := 0
	while made < labels.size() and (budget_usec < 0 or count < CHOICE_LINES_LEAST
			or Time.get_ticks_usec() - started < budget_usec):
		var line := _make_choice_line(choice, labels, made, rest.face, rest.asking, true)
		keys.append(CardRegistry.name_key(String(labels[made])))
		line.visible = want == "" or keys[made].contains(want)
		column.add_child(line)
		walk.insert(at, line)
		at += 1
		made += 1
		count += 1
	rest.next = made
	var shown: Array = []
	for line in walk:
		if is_instance_valid(line) and (line as Control).visible:
			shown.append(line)
	OriginalDialog.relink_lines(rest.dialog, shown)
	if made >= labels.size():
		_stop_choice_lines()


## Every line of the long list still to come, now.
func _finish_choice_lines() -> void:
	if not _choice_rest.is_empty():
		_grow_choice_lines(-1)


## The long list's lines stop coming (all in, or its window gone).
func _stop_choice_lines() -> void:
	_choice_rest = {}
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_grow_choice_lines):
		tree.process_frame.disconnect(_grow_choice_lines)


## What the search line of [param dialog] now reads ([method
## CardRegistry.name_key]): the lines still to come come in filtered by it.
func _note_choice_want(dialog: Control, want: String) -> void:
	if not _choice_rest.is_empty() and _choice_rest.get("dialog") == dialog:
		_choice_rest["want"] = want


## A long list's window, closed, is taken down over frames: out of sight
## at once, its lines freed a few milliseconds' worth a frame, then the
## window. False for any other window ([method _close_choice_overlay] frees
## it at once, as before).
func _take_down_later(scrim: Control) -> bool:
	if not scrim.has_meta(CHOICE_COLUMN_META) or not is_inside_tree():
		return false
	if not _choice_rest.is_empty() and _choice_rest.get("scrim") == scrim:
		_stop_choice_lines()
	_choice_takedowns.append(scrim)
	if not get_tree().process_frame.is_connected(_take_down_choice_lines):
		get_tree().process_frame.connect(_take_down_choice_lines)
	return true


func _take_down_choice_lines() -> void:
	var started := Time.get_ticks_usec()
	while not _choice_takedowns.is_empty():
		var scrim: Variant = _choice_takedowns[0]
		if is_instance_valid(scrim):
			var column: Variant = (scrim as Node).get_meta(CHOICE_COLUMN_META, null)
			while is_instance_valid(column) and (column as Node).get_child_count() > 0:
				if Time.get_ticks_usec() - started >= CHOICE_LINES_USEC:
					return
				var line := (column as Node).get_child(-1)
				(column as Node).remove_child(line)
				line.free()
			(scrim as Node).queue_free()
		_choice_takedowns.pop_front()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_take_down_choice_lines):
		tree.process_frame.disconnect(_take_down_choice_lines)
# --- end the smoothness campaign of 2026-12-16 (sduel-1) ---


# --- 2026-11-20: the arrows walk every selection window ---
## Where a question's line keeps the card it names ([method choice_line_card]).
const CHOICE_CARD_META := &"choice_card"
## Where a question's line keeps its index among the lines.
const CHOICE_INDEX_META := &"choice_index"

## The held question's line the keys are on ([method _note_choice_focus]),
## -1 for none; with [member _choice_walking], what a redraw of the window
## gives the keys back to.
var _choice_focus := -1
## Has the player walked the held question's lines with the arrows? Only
## then does a redraw hand the keys back — a line a CLICK focused (every
## button takes the focus on a click) must not answer a later Space.
var _choice_walking := false


func _note_choice_focus(index: int) -> void:
	_choice_focus = index


## THE PLAYER WENT BACK TO THE MOUSE (review 2026-11-21): a press on a
## line ends the arrows' walk, so the redraw that follows does not hand
## the keys to the clicked line and a later Space does not answer it. The
## next arrow starts a walk again ([method _walk_selection]).
func _note_choice_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_choice_walking = false
		_choice_focus = -1


## The question window's large card when the pointer leaves a line: the
## card of the line the arrows hold, or else [param asking]'s.
func _preview_choice_rest(face: CardPreview, asking: CardInstance) -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if held != null and _choice_overlay != null and _choice_overlay.is_ancestor_of(held) \
			and held.has_meta(CHOICE_CARD_META):
		_preview_choice_line(face, held.get_meta(CHOICE_CARD_META))
	else:
		_preview_choice_line(face, asking)


## THE SELECTION WINDOW THE ARROWS WALK, the topmost of: the held
## question, the tutor picker, the mode menu. Null when none is up.
func _selection_window() -> Control:
	if _choice_overlay != null and is_instance_valid(_choice_overlay):
		for child in _choice_overlay.get_children():
			if child.has_meta(OriginalDialog.WALK_META):
				return child
	if _search_dialog != null and is_instance_valid(_search_dialog):
		return _search_dialog
	if _mode_overlay != null and is_instance_valid(_mode_overlay):
		return _mode_overlay
	return null


## UP OR DOWN WITH A SELECTION WINDOW UP (the owner, 2026-11-20: *"you
## should be able to go through the menu with up and down arrow. This
## holds true for all selection menus in magic battles"*). The first press
## gives the window's first line the keys (Down) or its last (Up); from
## there the engine's own focus walk steps the lines
## ([method OriginalDialog.walk_lines]), the large card follows the line,
## and Enter answers it. The keyboard's arrows always; a pad's D-pad when
## the pad pointer is off (with it on, the D-pad hops the pointer over
## the same lines, [PadControls]). True when the press was spent here.
func _walk_selection(event: InputEvent) -> bool:
	var down := event.is_action_pressed(&"ui_down", false, true)
	if not down and not event.is_action_pressed(&"ui_up", false, true):
		return false
	# NOT UNDER A WINDOW ABOVE IT (review 2026-11-21): the arrows are that
	# window's, and Down then Enter answered the question lying under it.
	if _window_above_selection() or question_folded():
		return false
	var window := _selection_window()
	if window == null or not OriginalDialog.start_walk(window, down):
		return false
	if _choice_overlay != null and _choice_overlay.is_ancestor_of(window):
		_choice_walking = true
	return true


## Is a window standing ABOVE the selection windows (review 2026-11-21) —
## the rungs [method _on_escape] tests before the held question's: the
## concede and leave questions, Duel Options, the screen's own options, a
## reveal window? Then the arrows and the number keys are that window's,
## never the question's under it.
func _window_above_selection() -> bool:
	if _question_holds_duel() or reveal_window_open():
		return true
	for dialog in [_options_dialog, _screen_options_dialog]:
		if dialog != null and is_instance_valid(dialog) \
				and not dialog.is_queued_for_deletion():
			return true
	return false


## A SELECTION WINDOW TAKES THE KEYS FROM THE TABLE. A card or a bar
## button keeps the keyboard focus after a click (every [BaseButton]
## takes it), and then the engine walks the TABLE on an arrow before the
## duel sees it, and Space or Enter presses that card under the window.
## So the focus is let go when [param window] opens — unless it is in a
## window above the table (the Pause window, the reader, the mini help,
## another dialog) or in a text field.
func _free_keys_from_table(window: Control) -> void:
	if not is_inside_tree():
		return
	var held := get_viewport().gui_get_focus_owner()
	if held == null or window.is_ancestor_of(held) or held is LineEdit or held is TextEdit:
		return
	if is_paused() or mini_help_open() or _fullscreen_card_open():
		return
	var up := held.get_parent()
	while up != null and up != self:
		if up is OriginalDialog or up is Window:
			return
		up = up.get_parent()
	held.release_focus()
# --- end 2026-11-20 ---


## Does [param choice] list cards by name (a search, a pick, a discard, a
## named card)? Then its window has a large card to show them in.
static func choice_lists_cards(choice: PlayerChoice) -> bool:
	for i in choice_options(choice).size():
		if choice_line_card(choice, i) != null:
			return true
	return false


## The card the [param index]-th line of [param choice] names, or null: a
## CARD line's candidate (by id, or the first of its name for a grouped
## library line), a DISCARD line's hand card, an OPTION that is a card's
## name (Petra Sphinx's "name a card") as a fresh look at the card. The
## lines are [method choice_options]'s, in its order.
static func choice_line_card(choice: PlayerChoice, index: int) -> CardInstance:
	if index < 0:
		return null
	match choice.kind:
		PlayerChoice.Kind.CARD:
			var lines := choice_card_lines(choice)
			if index >= lines.size():
				return null
			var answer: Variant = lines[index]["answer"]
			for inst in choice.candidates:
				if (answer is int and inst.id == int(answer)) \
						or (answer is String and inst.data.card_name == String(answer)):
					return inst
		PlayerChoice.Kind.DISCARD:
			if index < choice.candidates.size():
				return choice.candidates[index]
		PlayerChoice.Kind.OPTION:
			if index < choice.option_cards.size() and choice.option_cards[index] != null:
				return choice.option_cards[index]
			if index < choice.options.size() and CardRegistry.has_card(choice.options[index]):
				return CardInstance.new(CardRegistry.get_card(choice.options[index]), -1, choice.pid)
	return null


# --- repo check 2026-10-13 fx-code: the question that closes the mini help ---
## How long a question that closed the mini help ignores the pointer.
const QUESTION_SETTLE_MS := 400


## A QUESTION FOR THIS SEAT CLOSES THE MINI HELP (finding c1-1). At an
## SGManalink table the duel goes on under the help, and a question can
## arrive while it is open. The help is a hover help and the table is
## waiting on this seat's answer, so the help gives way and the question is
## in front at once, rather than waiting half-hidden behind the panel. The
## player's pointer may already be on its way to the panel's Close, and the
## question's lines may lie under it, so for [constant QUESTION_SETTLE_MS] a
## clear cover over [param scrim] takes every click: a click aimed at Close
## answers nothing, and the next one does.
func _settle_question(scrim: Control) -> void:
	var cover := Control.new()
	cover.name = "Settle"
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.add_child(cover)
	get_tree().create_timer(QUESTION_SETTLE_MS / 1000.0).timeout.connect(cover.queue_free)
# --- end repo check 2026-10-13 fx-code ---


# --- GitHub issue #67: the question put aside to look at the table ---
## THE QUESTION FOLDED AWAY. Its window lies over the cards it asks about, and
## the table under it was dimmed and dead: no hand to read, no pile to open, no
## card to look at (issues #65 and #67: *"a bit like we can temporarly hide the
## battle window"*). The arrow in the window's corner — the Combat window's and
## the Spell Chain's own ▼ — puts window and dim away. THE TABLE IS THEN THERE
## TO BE READ, NOT PLAYED: the question is still owed ([member _choice_overlay]
## stands, so [method _modal_open] holds every door it held), a click on a card
## only shows it, no menu opens, and the Situation Bar says what is asked
## beside one button, [constant ANSWER_WORD], that brings the window back as it
## was. Space, Return and Esc are that button. A new question comes unfolded.
var _choice_folded := false
## What the bar said before, in a mode that wrote it (attackers being chosen).
var _bar_before_fold := ""
const ANSWER_WORD := "Answer"


## Is a question of this seat's put aside to look at the table?
func question_folded() -> bool:
	return _choice_folded and _choice_overlay != null


func _add_fold_gadget(dialog: OriginalDialog) -> void:
	var gadget := OriginalDialog.bar_button(CombatWindow.MINIMIZE_GLYPH, Vector2(28.0, 22.0))
	gadget.name = "FoldQuestion"
	gadget.tooltip_text = "Minimize: look at the table before you answer"
	gadget.focus_mode = Control.FOCUS_NONE
	gadget.position = Vector2(dialog.size.x - 28.0 - 10.0, 10.0)
	gadget.pressed.connect(_fold_question.bind(true))
	dialog.add_child(gadget)


func _fold_question(on: bool) -> void:
	if _choice_overlay == null or _choice_folded == on:
		return
	_play_sfx("sfx_button")
	_choice_folded = on
	var scrim := _choice_overlay as ColorRect
	scrim.color.a8 = 0 if on else 160
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
	for child in scrim.get_children():
		if child is Control:
			(child as Control).visible = not on
	if on:
		_bar_before_fold = _prompt_label.text if mode != Mode.NORMAL or _pending_card != null else ""
	else:
		_unfold_bar(true)
	_refresh()
	if not on:
		PadFocus.opened(_selection_window())


## The bar's own words again, once the question is back or answered.
func _unfold_bar(was_folded := _choice_folded) -> void:
	_choice_folded = false
	if was_folded and _bar_before_fold != "":
		_write_prompt(_bar_before_fold, true)
	_bar_before_fold = ""


func _folded_words() -> String:
	var choice: PlayerChoice = game.awaiting_choice
	var who := choice.asker_name()
	var asked := choice_question(choice)
	return asked if who == "" or asked.contains(who) else "%s: %s" % [who, asked]
# --- end issue #67 ---


## Keep Hide reachable without letting mouse input through a modal scrim.
func _add_private_hide_action(scrim: Control) -> void:
	if not config.private_hotseat():
		return
	# GUI hit testing follows tree order, not a hand button's z-index.
	var hand := _hand_rows[1 - _hotseat_seat] as HotseatHand
	var hide_hand := UiChrome.menu_button("Hide hand", hand.toggle_button.size, 14)
	hide_hand.focus_mode = Control.FOCUS_NONE
	hide_hand.name = "HidePrivateHand"
	scrim.add_child(hide_hand)
	hide_hand.global_position = hand.toggle_button.global_position
	hide_hand.pressed.connect(_toggle_hotseat_hand.bind(_hotseat_seat))


## The card the question came from, so the overlay can show its face: the
## card whose replacement asks ([member PlayerChoice.asker] — Island
## Sanctuary in the draw step, GitHub issue #33), else the one
## [member PlayerChoice.source] names.
func _choice_source_card(choice: PlayerChoice) -> CardInstance:
	if choice.asker != null:
		return choice.asker
	if choice.source == "":
		return null
	if not game.stack.is_empty():
		var top: StackItem = game.stack.back()
		if top.card != null and top.card.data.card_name == choice.source:
			return top.card
	for inst in game.all_battlefield():
		if inst.data.card_name == choice.source:
			return inst
	# A CAST's additional cost (Metamorphosis, Sacrifice) is paid while the
	# spell is still IN HAND — the question is put before it reaches the
	# stack (CR 601.2h), so the face to show is the one the player is
	# holding (docs/duel-todo.md §1.3).
	if choice.is_cost and choice.pid >= 0 and choice.pid < game.players.size():
		for inst in game.players[choice.pid].hand:
			if inst.data.card_name == choice.source:
				return inst
	return null


## THE LAST LINE OF A LAND'S ENTRY PAYMENT (Mirage bug pass, 2026-10-04).
## Lotus Vale, Scorched Ruins and the Alliances entry lands hold the land
## drop on a CARD question that is a cost and optional ([method
## MtgGame.play_land]): declining is the Oracle's *"If you don't, put it
## into its owner's graveyard"* — the land is lost AND the drop spent —
## while the overlay's Cancel button WITHDRAWS the play (the land back in
## hand, the drop unspent, [method _withdraw_choice]). Worded `Cancel.`
## like every other optional pick, the decline sat beside the button that
## withdraws, and one misclick cost the land. It says what it does instead.
## The question names the land ([member PlayerChoice.source]); the land is
## the one in the seat's hand, or the exiled card it may play (Three
## Wishes) — a card question that is a cost and optional is asked by
## nothing else. Any other question whose declining COSTS something says what
## ([method PlayerChoice.way_out]).
func _decline_label(choice: PlayerChoice) -> String:
	if choice.kind != PlayerChoice.Kind.CARD or not choice.is_cost \
			or not choice.optional or choice.source == "" \
			or choice.pid < 0 or choice.pid >= game.players.size():
		return choice.way_out() if choice.way_out() != "" else "Cancel."
	var places: Array = game.players[choice.pid].hand.duplicate()
	for p in game.players:
		for inst in p.exile:
			if game.can_play_from_exile(choice.pid, inst):
				places.append(inst)
	for inst: CardInstance in places:
		if inst.data.card_name == choice.source and inst.is_land():
			return "Put %s into its owner's graveyard." % choice.source
	return "Cancel."


func _close_choice_overlay() -> void:
	_unfold_bar()
	if _choice_overlay != null:
		_choice_overlay.hide()
		if not _take_down_later(_choice_overlay):   # sduel-1: a long list over frames
			_choice_overlay.queue_free()
		_choice_overlay = null


## One option clicked (or its number key pressed).
func _on_choice_option(index: int) -> void:
	if game.awaiting_choice == null or game.game_over:
		return
	var choice: PlayerChoice = game.awaiting_choice
	var labels := choice_options(choice)
	if index < 0 or index >= labels.size():
		return
	match choice.kind:
		PlayerChoice.Kind.YES_NO:
			_answer_choice(PlayerChoice.YES_BY_HAND if index == 2 else index == 0)
		PlayerChoice.Kind.OPTION:
			_answer_choice(index)   # the answer IS the index
		PlayerChoice.Kind.COLOR:
			if not choice_takes_colors(choice):
				_answer_choice(choice_colors(choice)[index])
			elif index < labels.size() - 1:
				# A colour line ticks or unticks ([constant COLORS_DONE]).
				if _choice_picks.has(index):
					_choice_picks.remove_at(_choice_picks.find(index))
				elif _choice_picks.size() < choice.count:
					_choice_picks.append(index)
				_close_choice_overlay()
				_build_choice_overlay(choice)
			elif not _choice_picks.is_empty():
				var mask := 0
				var flags := choice_colors(choice)
				for i in _choice_picks:
					mask |= int(flags[i])
				_answer_choice(mask)
		PlayerChoice.Kind.CARD:
			var lines := choice_card_lines(choice)
			# The trailing `Cancel.` is the legal "fail to find".
			if choice.optional and index == labels.size() - 1:
				_answer_choice("")
			elif offers_keep_order(choice) and index == lines.size():
				# `Done — keep this order.`: this pick is the first card
				# listed, and the seat answers the rest of the sequence the
				# same way (HumanAgent.keep_order_for).
				if _humans.has(choice.pid) \
						and _humans[choice.pid].has_method("keep_order_for"):
					_humans[choice.pid].keep_order_for(choice.source)
				_answer_choice(lines[0]["answer"])
			else:
				_answer_choice(lines[index]["answer"])
		PlayerChoice.Kind.DISCARD:
			if _choice_picks.has(index):
				_choice_picks.remove_at(_choice_picks.find(index))
			else:
				_choice_picks.append(index)
			if _choice_picks.size() >= mini(choice.count, labels.size()):
				var picks: Array = []
				for i in _choice_picks:
					picks.append(String(labels[i]))
				_answer_choice(picks)
			else:
				# More to pick: redraw with the ticks in place. A second
				# click on a picked line takes it back — the discard phase's
				# own rule (§1.1), and this dialog has no Cancel either.
				_close_choice_overlay()
				_build_choice_overlay(choice)


func _answer_choice(value: Variant) -> void:
	var choice := game.awaiting_choice
	_close_choice_overlay()
	_choice_picks = PackedInt32Array()
	_note_looks_read(choice)
	var err := game.answer_choice(value)
	if game.awaiting_choice == null:
		_looks_read.clear()
	if err != "" and mode == Mode.ATTACKERS and game.awaiting_attackers:
		err = _attack_refused_words(err)   # issue #53: refused by its answer, mendable
	_report(err)
	_refresh()


## Can the held question be WITHDRAWN rather than answered? Only a cost
## question of the player's own — a cast's, an activation's, a mana
## ability's — and never one put to the opponent (an adverse target,
## Arena's or Preacher's). The engine's gate is MtgGame.cancel_choice;
## this is its mirror, so the overlay offers Cancel exactly where the
## engine will honour it, and Escape and the bar's Cancel agree with both.
func _choice_withdrawable() -> bool:
	var choice: PlayerChoice = game.awaiting_choice
	return choice != null and choice.is_cost and not choice.adverse


## Withdraw the held cost question: the action is retracted unpaid, the
## overlay closes, and the table is exactly as it was before the click.
func _withdraw_choice() -> void:
	_close_choice_overlay()
	_choice_picks = PackedInt32Array()
	_report(game.cancel_choice())
	_refresh()


# =========================== STOPS, RUN TO, and Done as a standing order --
#
# Three 1997 behaviours, one driver. All quotes are the manual's, verbatim.
#
# RUN TO (p.116): *"You can move forward ('run') to any phase by clicking on
# the icon for that phase… This instructs the computer — acting as referee —
# that you do not intend to do anything until the phase you clicked on. The
# duel blithely skips through all the intervening phases, then stops."*
# THREE exceptions, and they are exhaustive:
#   1. *"If there are any required actions to perform during a specific
#      phase (dealing with upkeep effects, for example), movement through
#      the phases will stop at that phase until you do what is necessary."*
#   2. *"If your opponent does something that requires or permits a response
#      (casts a spell, uses a fast effect, declares an attack, or whatever),
#      movement through phases stops so that you have a chance to respond."*
#   3. *"If you have placed a Stop on a phase, progress pauses at that
#      phase."*
# and then: *"When the duel pauses to take care of something like this, your
# original 'destination' phase is forgotten."* — [member _run_to] is
# cleared on ANY of the three, which is the difference between a run and a
# modern auto-pass.
#
# DONE (p.112, docs/duel-todo.md §6.20a) is a run with NO destination:
# *"it tells the 'referee' that you do not intend any action until (1) you
# reach a phase that has a Stop on it, (2) an action or decision is
# required…, or (3) you are able to use a fast effect. (Note that 'able to'
# means that you have a fast effect handy and you have the mana available to
# use that effect.)"* Note the two lists DIFFER, deliberately: Done stops
# for an affordable fast effect and does not list the opponent's actions;
# Run to stops for the opponent's actions and does not weigh affordability.
# Both are honoured as written — with one reading added (issue #19,
# 2026-12-02): an opponent's new chain item that the player COULD answer
# (untapped sources, a target) is "able to use a fast effect" in the
# manual's own sense, so Done and Go to stop for it as well; the floating
# pool still decides everywhere else.
#
# A STOP (p.117) *"does not end until you tell it to manually; it cannot
# pass automatically"* — so a Stop halts progress on the phases you ENTER,
# never on the one you are standing in when you give the order. Giving the
# order IS telling it manually. [member _advance_from] is what remembers
# where the order was given, and it is the whole of that rule.
#
# The driver runs from [method _refresh], not in one blocking loop, because
# an AI seat's moves arrive on its own pacing timer: a run that reaches the
# opponent's priority simply waits, and the next `state_changed` resumes it.

## What the standing order is, if any. [constant Advance.NEXT_PHASE] is
## the territory menu's `Go to: next phase` (§6.3) — *"ends the current
## phase and moves you on to the next one"* (`Duel.hlp`, **Territory**) —
## which is a run with the shortest possible destination: the first phase
## key that is not this one. [constant Advance.SKIP_COMBAT] is the Skip
## button's order (2026-09-08, [QoL]): a run to the second main phase
## that declares no attackers on the way, takes the opponent's replies at
## once and ignores the Stops of the phase it was told to leave out —
## see [constant SKIP_OFFER].
enum Advance { NONE, RUN_TO, DONE, NEXT_PHASE, SKIP_COMBAT }

var _advance_mode := Advance.NONE
## Destination of a RUN_TO, as `[half, bar, slot]`; empty for DONE.
var _run_to: Array = []
## The phase key the order was given in, and whether the duel has left it
## yet. A Stop on the phase you gave the order in has already done its job —
## giving the order IS telling it manually — so it must not re-trap the run
## (see the block comment above). Once the duel has moved, every Stop counts
## again, including a second visit to that same phase next turn.
var _advance_from: Array = []
var _advance_moved := false
## The last [method _advance_stop_reason] was a Done or Go to stopping for
## an opponent's chain item the player could answer (issue #19): such a
## stop leaves no [member _rested_at] behind.
var _answer_stop := false
## THE ORDER NOBODY GAVE (the bug campaign c12, h4-3): the Stop-off skip
## [method _drive_advance] arms by itself ([method _auto_skip_applies]).
## It walks like the Skip button's order, but where it comes to rest is
## no phase the player named, so it leaves no [member _rested_at] behind:
## the second main phase it arrives in, unstopped, passes itself as any
## unstopped phase does. It used to wait there for a click every turn the
## player had only Walls (or nothing able to attack).
var _advance_automatic := false
## Stack items already on the chain when the order was given: only something
## NEW from the opponent is *"something that requires or permits a
## response"*.
## ...AND THAT THE PLAYER HAS HELD PRIORITY OVER (campaign 2026-12-02, duel
## F1): an order given while the other seat holds priority — Return or the
## pad's X pressed to cut the computer's reading pause short, a Run to
## clicked then, a LAN guest's Return under the host's spell — has not seen
## the spell that seat has just cast ([method _chain_seen_by]).
var _advance_seen: Array = []
## WHOSE ORDER IT IS (campaign 2026-12-02, duel F5): the seat [method
## _viewing_seat] named when it was given, or -1. [member _advance_seen] is
## that seat's alone: at an open hotseat the other human, once priority is
## theirs, has seen none of the chain ([method _advance_stop_reason]).
var _advance_seat := -1
## The chain each human seat last held priority over, noted on every redraw
## ([method _note_chain_held]): seat -> its StackItems.
var _chain_held := {}
## Re-entrancy guard: every pass_priority emits `state_changed`, which calls
## [method _refresh], which calls the driver again.
var _advancing := false
## WHERE A STANDING ORDER CAME TO REST, as a [method _phase_key] — the one
## phase the automatic pass ([method _auto_pass_applies]) may not touch.
## *"The duel blithely skips through all the intervening phases, then
## stops"* (manual p.116): a destination you named is a phase you are
## standing in on purpose, so arriving is not a window to pass for you.
## Dropped the moment the duel is anywhere else.
var _rested_at: Array = []


## Where the duel is on the two bars right now, as `[half, bar, slot]` —
## the key Stops, run destinations and the `_advance_from` rule all use.
##
## THE BEGINNING OF COMBAT KEYS TO THE PHASE BAR'S COMBAT ICON, slot 4
## (2026-09-08) — the bar that is actually on screen there ([method
## CombatBar.shows_attack]), and the icon the middle of the owner's three
## default dots sits on ([constant PhaseStops.DEFAULT_SLOTS]). Until then
## every combat step went to the Combat Bar and that dot marked a phase
## nothing consulted (the duel paused at combat anyway, on the
## declaration as a required action). The owner's Skip needs the pause
## one step EARLIER, before any lineup is asked for — *"Otherwise red dot
## is always on here by default"* — so the dot now holds exactly the
## moment it is drawn on. It is also where the manual puts it (p.190,
## of the combat icon: *"when you click on [it], you are only announcing
## your intention to attack. The attack doesn't actually start
## immediately"*). The steps from the declaration on stay the
## Combat Bar's, on-screen or not (with no attack the Phase Bar carries
## them under the same icon, but a second key there would stop the same
## dot twice — `docs/ROADMAP.md`, "THE COMBAT DOT").
func _phase_key() -> Array:
	var step: int = game.current_step()
	var half := PhaseStops.half_for_seat(game.active_player, _human_seat())
	if CombatBar.covers_step(step) and step != Mtg.Step.COMBAT_BEGIN:
		return [half, PhaseStops.Bar.COMBAT,
			CombatBar.slot_for_step(step, game.awaiting_attackers,
				game.awaiting_blockers)]
	return [half, PhaseStops.Bar.PHASE, _phase_icon_slot(step)]


## THE SPELLS [param pid] COULD CAST RIGHT NOW ALTHOUGH A SORCERY COULD
## NOT BE (Pack 8, 2026-10-03) — every card the engine says the seat may
## cast from where it lies ([method MtgGame.playable_cards]: the hand, an
## exiled card it may play, the top of a graveyard under Bösium Strip)
## whose timing is an INSTANT's: an instant, a creature with FLASH (King
## Cheetah), a Mirage flash-rider card (Armor of Thorns: "you may cast
## this spell as though it had flash"), or a card a seat permission covers
## (Winding Canyons) — [method MtgGame.casts_at_instant_speed], the
## engine's own question, so the stops, the windows and the highlight
## cannot disagree with what `cast_spell` accepts.
##
## UNTIL PACK 8 the three "has a fast effect" predicates asked
## `is_type(INSTANT)` of the hand alone. Every spell in the pool that could
## be cast at instant speed WAS an instant, so the question was the same;
## a flash creature made it a different one, and the automatic pass walked
## the player straight past the window their King Cheetah was for.
func _fast_spells(pid: int) -> Array:
	var out: Array = []
	for inst in game.playable_cards(pid):
		if game.casts_at_instant_speed(pid, inst):
			out.append(inst)
	return out


## COULD [param pid] PAY FOR [param inst] RIGHT NOW, by ANY of its payment
## rows — the printed mana from what is floating or untapped
## ([method MtgGame.could_afford], the card passed so a Kaervek's Torch's
## targeting surcharge is priced), or an ALTERNATIVE row
## ([method _alternative_row_payable]: Fireblast's two Mountains, Spinning
## Darkness's black cards, Force of Will's blue card and life). The
## castable highlight and the response test ([method _could_respond]) ask
## this; the floating-pool test of the standing orders
## ([method _has_affordable_fast_effect]) deliberately does not — a free
## row would otherwise hold every window of the duel for a player who has
## not prepared anything.
func _payable_now(pid: int, inst: CardInstance) -> bool:
	var key := [&"pay", pid, inst]
	if _verdicts_live and _verdicts.has(key):
		verdict_hits += 1
		return _verdicts[key]
	var payable := _payable_now_fresh(pid, inst)
	if _verdicts_live:
		_verdicts[key] = payable
	return payable


## [method _payable_now], asked of the engine (what a kept verdict equals).
## [param marks]: the sources the mana may not come from — the player's
## `Don't auto tap` marks unless the caller says otherwise
## ([method _payable_by_hand] passes none).
func _payable_now_fresh(pid: int, inst: CardInstance, marks: Variant = null) -> bool:
	var left_out: Dictionary = _no_auto_tap if marks == null else marks
	return (game.could_afford(pid, inst.data, left_out, inst)
			and _printed_object_costs_payable(pid, inst)
			and _printed_row_announceable(pid, inst)) \
		or _alternative_row_payable(pid, inst, left_out)


## COULD [param pid] PAY FOR [param inst] BY HAND — [method _payable_now]
## with the `Don't auto tap` marks NOT applied (issue #19, 2026-12-02). The
## response test ([method _could_respond]) asks this: a marked land is
## still a land the player may click (*"The only way to tap a locked land
## is manually, by clicking on it"*, `Duel.hlp`, topic **Territory**), and
## a click on the card waits for exactly that ([method
## _pending_is_reachable]). A player who marked two Islands to keep them
## for Mana Drain was walked past every spell the computer cast. The
## castable highlight and the auto-cast keep the marks.
func _payable_by_hand(pid: int, inst: CardInstance) -> bool:
	if _no_auto_tap.is_empty():
		return _payable_now(pid, inst)
	var key := [&"pay_by_hand", pid, inst]
	if _verdicts_live and _verdicts.has(key):
		verdict_hits += 1
		return _verdicts[key]
	var payable := _payable_now_fresh(pid, inst, {})
	if _verdicts_live:
		_verdicts[key] = payable
	return payable


# --- review 2026-11-21: one verdict per card and ability a redraw ---
#
# A redraw asks the engine, for every card in hand, whether its mana could
# be planned ([method _payable_now] → [method MtgGame.could_afford] →
# [ManaPlanner], which lists every mana source afresh each time), and for
# every ability on the table whether it could be activated ([method
# MtgGame.activation_refusal], the same planning) — and then the automatic
# pass at the redraw's end ([method _could_respond]) asked all of it again.
# The answers are kept for the length of ONE redraw: from the point
# [method _refresh] starts drawing the table to the end of the standing
# orders it drives. Dropped whenever the engine announces a change
# ([method _on_engine_state_changed]) and at the redraw's end, so nothing
# outside a redraw — a click, a test's direct question — ever reads a kept
# answer.
var _verdicts: Dictionary = {}
var _verdicts_live := false
## Kept verdicts served so far — a plain counter for the tests.
var verdict_hits := 0


func _begin_verdicts() -> void:
	_verdicts.clear()
	_verdicts_live = true


func _end_verdicts() -> void:
	_verdicts.clear()
	_verdicts_live = false


## "" when [param pid] could activate [param inst]'s ability [param index]
## now — [method MtgGame.activation_refusal] with its defaults, kept for
## the redraw.
func _activation_refusal_now(pid: int, inst: CardInstance, index: int) -> String:
	var key := [&"act", pid, inst, index]
	if _verdicts_live and _verdicts.has(key):
		verdict_hits += 1
		return _verdicts[key]
	var refusal := game.activation_refusal(pid, inst, index)
	if _verdicts_live:
		_verdicts[key] = refusal
	return refusal
# --- end review 2026-11-21 ---


## Would the engine ANNOUNCE [param inst] for [param pid] through one of its
## PRINTED rows — a mode of a modal spell, or the card's own cost with or
## without buyback — for everything but the targets and the mana
## ([method MtgGame.spell_announce_refusal]: the clock, the 1997 damage
## window's whitelist, the row's life and object costs, and the older
## "sacrifice a Goblin" additional cost the object groups do not carry)?
##
## WITHOUT IT (campaign w5-10, w5-8) a Goblin Grenade with no Goblin was
## lit yellow and held the opponent's end step as a "response", and a
## Lightning Bolt in hand held the damage-prevention window, where the
## engine takes nothing but prevention and regeneration.
func _printed_row_announceable(pid: int, inst: CardInstance) -> bool:
	var data := inst.data
	for mode in maxi(data.modes.size(), 1):
		if data.is_modal() and MtgGame.is_alternative_payment(
				Dictionary(data.modes[mode]).get("payment", {})):
			continue   # an alternative row is [method _alternative_row_payable]'s
		if game.spell_announce_refusal(pid, inst, 0, mode) == "":
			return true
	return false


## Can [param pid] pay the PRINTED row's OBJECT costs right now — *"As an
## additional cost to cast this spell, sacrifice a creature"* (Wicked
## Reward, Tendrils of Despair; CR 601.2b/601.2h)? The engine's own count
## ([method MtgGame.spell_object_costs] through
## `AdditionalObjectCosts.refusal`, X = 0 — an object-counted X may be 0),
## the question [method _alternative_row_payable] already asked of every
## alternative row and SGManalink's `SgPayment.affordable` asks of all.
##
## WITHOUT IT (H8-2, 2026-10-04) the mana alone decided: a Wicked Reward
## with no creature of the player's own to sacrifice was lit yellow, and
## held the opponent's end step open as a "response" the engine refuses.
func _printed_object_costs_payable(pid: int, inst: CardInstance) -> bool:
	var groups: Array = game.spell_object_costs(inst.data, 0, pid, inst)
	return groups.is_empty() or OC.refusal(game, pid, groups, inst, 0) == ""


## Is one of [param inst]'s ALTERNATIVE payment rows ([method
## CardData.with_alternative_cost], [method CardData.with_pitch_cost])
## payable now? Every part of the row is asked of the engine's own
## pricing: its life (CR 119.4 — not more than the total), a card to pitch
## ([method MtgGame.pitch_candidates]), its object costs with the spell's
## additional ones ([method MtgGame.spell_object_costs] through
## `AdditionalObjectCosts.refusal`), and its mana with every surcharge
## ([method MtgGame.spell_payment] for that row, plus the Torch floor)
## from the sources the planner can still tap.
##
## THE ROWS ARE THE ENGINE'S since Pack 9 ([method MtgGame.payment_rows]):
## a BUYBACK row, and the rows a permanent GRANTS (Dream Halls' discard,
## Aluren's free cast) as well as the card's own. Every part mana cannot
## fix is the engine's own refusal ([method MtgGame.payment_row_refusal]);
## the mana is planned here as before, so a land marked `Don't auto tap`
## is still left out of the promise.
func _alternative_row_payable(pid: int, inst: CardInstance,
		marks: Variant = null) -> bool:
	var left_out: Dictionary = _no_auto_tap if marks == null else marks
	var data := inst.data
	var rows := game.payment_rows(pid, inst)
	for mode in rows.size():
		var row: Dictionary = Dictionary(rows[mode]).get("payment", {})
		if row.is_empty():
			continue
		# The row's announcement first (campaign w5-8): a Fireblast's two
		# Mountains are no response in the damage-prevention window.
		if game.spell_announce_refusal(pid, inst, 0, mode) != "":
			continue
		var why := game.payment_row_refusal(pid, inst, mode, false)
		if why == "":
			return true
		if not MtgGame.is_unpaid_refusal(why):
			continue
		var payment := game.spell_payment(pid, data, 0, 1, inst, mode)
		var extra := int(payment["extra"]) + game.targeting_surcharge_floor(pid, data, inst,
			int(Dictionary(rows[mode]).get("effects_mode", mode)))
		if ManaPlanner.cost_is_free(payment["cost"]) and extra <= 0:
			return true
		if not ManaPlanner.plan(game, pid, payment["cost"], extra, payment["usage"],
				left_out).is_empty():
			return true
	return false


## Does the human seat hold a fast effect it *"has the mana available to
## use"* (manual p.112)? Instants in hand and non-mana activated abilities
## on your permanents, priced through the engine's own payability check so
## the answer can never disagree with what casting would accept.
##
## SIMPLIFIED, and since 2026-09-03 DELIBERATELY so: [method
## MtgGame.can_afford] prices against FLOATING mana, not against lands you
## could still tap. The potential-mana query the old note said was missing
## now exists ([method MtgGame.could_afford], and the castable highlight
## uses it) — this predicate is left on the floating pool on purpose.
##
## The original auto-tapped, so its *"mana available"* meant untapped
## sources, and pointing this at `could_afford` would be the stricter,
## more faithful reading. It would also stop BOTH the Done order and the
## opponent's-turn auto-pass at every phase in which the player merely
## HOLDS an instant with a land untapped — which is the clicking the
## owner's 2026-09-03 playtest was about. As it stands the duel stops here
## only when the player has actually floated mana for a response, i.e.
## when they have visibly prepared one. `docs/ROADMAP.md` carries the row
## and what it would take to switch.
func _has_affordable_fast_effect(pid: int) -> bool:
	if not _is_human(pid):
		return false
	for inst in _fast_spells(pid):
		# The card itself rides along (Pack 8): a Kaervek's Torch on the
		# chain makes a spell that targets it cost {2} more, and only the
		# card's own target specs say whether it must
		# ([method MtgGame.targeting_surcharge_floor]).
		# ...and its "as an additional cost" objects (H8-2): floating
		# {B}{B} is no prepared Wicked Reward with nothing to sacrifice.
		# ...and (campaign w5-5/w5-8) what the engine refuses before any
		# mana: the damage window, the "sacrifice a Goblin" of the printed
		# row, a target to aim at.
		if game.can_afford(pid, inst.data, inst) \
				and _printed_object_costs_payable(pid, inst) \
				and _printed_row_announceable(pid, inst) \
				and _has_something_to_aim_at(inst):
			return true
	# `cur_activated_abilities` never holds mana abilities — those are their
	# own list (`cur_mana_abilities`), which is right: "Drawing mana from a
	# mana source is neither a spell nor an effect" (manual p.95), so it is
	# not a fast effect either.
	#
	# THE FLOATING POOL FOR ABILITIES TOO (campaign w5-4). The ability half
	# priced through `can_afford_cost`, whose plan taps untapped lands — so
	# a Shivan Dragon beside one open Mountain, an untapped Prodigal
	# Sorcerer or a Mogg Fanatic (no mana at all) stopped every step of
	# both turns, and Return (Done) was refused on the spot, silently. The
	# documented rule above is the FLOATING pool, and an ability whose
	# cost holds no mana is nothing the player has prepared: it is a
	# response ([method _could_respond]) wherever a window is for one, and
	# not a reason to hold a quiet step.
	#
	# ONE EXCEPTION, the owner's (2026-09-25, Nettling Imp: *"plays like
	# instant on the opponent turns only"*): a free ability whose PRINTED
	# TIMING RIDER confines it to a moment ([method _has_timing_rider] —
	# the Imp's "during an opponent's turn, before attackers are
	# declared") is held for in that moment, which is all the rider leaves
	# it; the automatic pass would otherwise walk the player past the
	# Imp's whole window on every turn it has one.
	for pair in _abilities_open_to(pid):
		var inst: CardInstance = pair[0]
		var index: int = pair[1]
		if _ability_costs_no_mana(pid, inst, index) \
				and not _has_timing_rider(inst.cur_activated_abilities[index]):
			continue
		# ...nor one that is free only because its {X} is 0 (issue #56): a
		# Crimson Hellkite stopped every step of both turns, mana or none. Its
		# X = 1 must float like any other cost here.
		if game.activation_refusal(pid, inst, index, {}, true) == "" \
				and not game.activation_idle(pid, inst, index, true):
			return true
	# Pack 10 E2 — AN ABILITY THAT WORKS FROM THE HAND (cycling) is a fast
	# effect too, held for on the same terms: its cost floated, never a
	# free one ([method _hand_abilities_of]).
	for pair in _hand_abilities_of(pid):
		if not _ability_costs_no_mana(pid, pair[0], pair[1]) \
				and game.activation_refusal(pid, pair[0], pair[1], {}, true) == "":
			return true
	return false


## Pack 10 E2: every `[hand card, ability index]` of [param pid]'s own hand
## whose ability works from the HAND (cycling — only the card's owner
## activates it, CR 702.29a). [method MtgGame.activation_refusal] is the
## verdict on each, as for a permanent's ([method _abilities_open_to]).
func _hand_abilities_of(pid: int) -> Array:
	var out: Array = []
	for inst in game.players[pid].hand:
		for index in _hand_ability_indices(inst):
			out.append([inst, index])
	return out


## Every `[permanent, ability index]` [param pid] may activate by the
## card's WHO rule — the abilities of their own permanents, and on anyone's
## an "any player may activate this ability" (Ifh-Bíff Efreet, Land's
## Edge, Mercenaries) or an "only your opponents may" (Clergy of the Holy
## Nimbus) one — whose source is untapped where it must be and whose
## printed timing admits the moment ([method _ability_open]). The cheap
## sieve; [method MtgGame.activation_refusal] is the verdict (campaign w5-7).
func _abilities_open_to(pid: int) -> Array:
	var out: Array = []
	for inst in game.all_battlefield():
		for index in inst.cur_activated_abilities.size():
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			if _may_activate(pid, inst, ability) and _ability_open(pid, inst, ability):
				out.append([inst, index])
	return out


## May [param pid] activate [param ability] of [param inst] at all — the
## card's WHO rule, as [method MtgGame.ability_announce_refusal] reads it:
## any player, only the owner, only an opponent, else the controller.
static func _may_activate(pid: int, inst: CardInstance, ability: ActivatedAbility) -> bool:
	if ability.any_player_may_activate:
		return true
	if ability.only_owner_may_activate:
		return inst.owner_id == pid
	if ability.only_opponents_may_activate:
		return inst.controller_id != pid
	return inst.controller_id == pid


## Does [param ability] carry a printed TIMING rider — "activate only
## during combat", "only during the <step>", "only before the <step>",
## "only during your turn / an opponent's turn", or a card's own condition
## (Nettling Imp's "before attackers are declared")? What
## [method MtgGame.ability_timing_refusal] reads.
static func _has_timing_rider(ability: ActivatedAbility) -> bool:
	return ability.only_during_combat or ability.only_during_step >= 0 \
		or ability.only_before_step >= 0 or ability.turn_restriction != 0 \
		or ability.activation_condition.is_valid()


# --- GitHub issue #56: the one step a card can be used in ---
## HAS [param pid] SOMETHING ONLY THIS STEP ADMITS — an ability whose
## printed rider confines it to the step the duel stands in (Rock Hydra's
## "{R}{R}{R}: … Activate only during your upkeep", Well of Knowledge in the
## draw step, a Hammer of Bogardan in the graveyard), or a spell waited for
## in it ([member CardData.hold_step]: Festival) — that they could pay for
## and that would do something?
##
## WEIGHED BY POTENTIAL MANA, unlike [method _has_affordable_fast_effect]:
## the floating-pool rule there is for effects that can wait for a better
## moment, and these have none. A Rock Hydra beside three Mountains was
## walked past its upkeep every turn: the player had to know to put a Stop
## there. The free ones (Nettling Imp, 2026-09-25) were held already. The
## step alone counts, never "only during your turn": that would hold every
## step of it.
##
## AND ONLY FOR SOMETHING: a Colossus of Sardia already untapped, a
## Clockwork Beast still wound, an X with no mana for X = 1 hold nothing
## ([method _would_do_nothing]).
func _has_one_step_effect(pid: int) -> bool:
	if not _is_human(pid) or not game.stack.is_empty():
		return false
	var step := game.current_step()
	for inst in _fast_spells(pid):
		if inst.data.hold_step == step and _payable_by_hand(pid, inst) \
				and _printed_row_announceable(pid, inst) and _has_something_to_aim_at(inst):
			return true
	var open := _abilities_open_to(pid)
	for inst in game.players[pid].graveyard:
		for index in inst.cur_activated_abilities.size():
			if inst.cur_activated_abilities[index].activation_zone == Mtg.Zone.GRAVEYARD:
				open.append([inst, index])
	for pair in open:
		if pair[0].cur_activated_abilities[pair[1]].only_during_step == step \
				and _activation_refusal_now(pid, pair[0], pair[1]) == "" \
				and not _would_do_nothing(pid, pair[0], pair[1]):
			return true
	return false


## Would activating [param inst]'s ability [param index] change nothing
## ([method MtgGame.activation_idle])? Kept for the redraw.
func _would_do_nothing(pid: int, inst: CardInstance, index: int) -> bool:
	var key := [&"idle", pid, inst, index]
	if _verdicts_live and _verdicts.has(key):
		verdict_hits += 1
		return _verdicts[key]
	var idle := game.activation_idle(pid, inst, index)
	if _verdicts_live:
		_verdicts[key] = idle
	return idle
# --- end GitHub issue #56 ---


## Does [param inst]'s ability [param index] cost [param pid] no mana at
## its least X (Prodigal Sorcerer's {T}, Mogg Fanatic's sacrifice)?
func _ability_costs_no_mana(pid: int, inst: CardInstance, index: int) -> bool:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	var payment := game.ability_payment(pid, inst, index, maxi(0, ability.min_x))
	return ManaPlanner.cost_is_free(payment["cost"]) and int(payment["extra"]) <= 0


## Is this ability of [param inst] one its controller could pay for with
## something other than mana — i.e. is the permanent UNTAPPED if the cost
## says {T}, and past summoning sickness if it is a creature (CR 602.5g)?
## The same two lines the actionable-permanent cue draws
## ([method _can_act_on]), split out so the three "has a fast effect"
## predicates cannot drift from it.
##
## WITHOUT THIS (found 2026-09-08, writing the instant windows) an
## attacker with a {T} ability held every window of its own combat open
## — attacking taps it, and `can_afford_cost` prices a tapped {T} at
## nothing at all — and a summoning-sick Prodigal Sorcerer stopped the
## duel in every step of both turns.
static func _ability_usable(inst: CardInstance, ability: ActivatedAbility) -> bool:
	if not ability.tap_cost:
		return true
	if inst.tapped:
		return false
	return not (inst.is_creature() and inst.summoning_sick
		and not inst.has_keyword(Mtg.Keyword.HASTE))


## [method _ability_usable] AND the ability's printed timing riders, the
## engine's own reading of them ([method MtgGame.ability_timing_refusal]).
##
## WITHOUT THIS (the owner, 2026-09-25: Nettling Imp *"plays like
## instant on the opponent turns only"*) an untapped Imp — a free {T},
## payable in every step — held every priority window of BOTH turns
## open, and lit the cue on its own turn, although its only moment is an
## opponent's turn before attackers are declared; a Jade Statue did the
## same outside combat, an Illusionary Mask on the opponent's turn. The
## ability was refused on the click, with the engine's own words; the
## stop before the click was the wrong one.
func _ability_open(pid: int, inst: CardInstance, ability: ActivatedAbility) -> bool:
	return _ability_usable(inst, ability) \
		and game.ability_timing_refusal(pid, inst, ability) == ""


## Has this instant in [param pid]'s hand anything to be cast AT? A spell
## whose every targeting effect demands at least one target, and one of
## them has no legal target on the board or the chain, cannot be cast at
## all (`TargetPlan` refuses it), so it is not a response — a Counterspell
## over an empty chain, a Giant Growth with no creature in play.
##
## THE LICENCE is `Duel.hlp`, topic **Hands**: a card is *"useable"* when
## *"all the necessary conditions are met"*, and a target is one. It is
## asked only of instants the mana could already reach, so the walk over
## the board is rare and short. A MODAL spell has something to aim at when
## ANY of its modes does (campaign w5-5: a Blue Elemental Blast with no red
## spell and no red permanent is not useable, Healing Salve always is) —
## the mode is the player's choice, and each mode's targets are its own.
## Optional and "X target" slots (`target_min` 0, `target_count_is_x`) are
## left alone: they can always be cast with what exists.
func _has_something_to_aim_at(inst: CardInstance) -> bool:
	if inst.data.is_modal():
		for chosen in inst.data.modes:
			if _effects_aimable(Dictionary(chosen).get("effects", []), inst):
				return true
		return false
	# An AURA's one target is what it will enchant (CR 303.4a) — a Mirage
	# flash-rider Aura (Armor of Thorns) with no creature on the table has
	# nothing to be cast at, and has no spell effects for the walk below.
	if inst.data.is_aura():
		return inst.data.aura_target == null \
			or _spec_reachable(inst.data.aura_target, inst)
	return _effects_aimable(inst.data.spell_effects, inst)


## Has every targeting effect of [param effects] that demands a target one
## [param inst] could reach ([method _spec_reachable])? [param x_cost]: the
## cost being paid has an {X} of its own (an activated ability's — the
## card's printed cost answers for a spell), so a target judged at that X
## is tried at every X it could be paid for.
func _effects_aimable(effects: Array, inst: CardInstance, x_cost := false) -> bool:
	var bound := false
	for effect in effects:
		var spec: TargetSpec = effect.target_spec
		if spec == null or effect.target_min <= 0 or effect.target_count_is_x:
			continue
		# A ROLLED division of X (Orcish Catapult) rolls nothing at X = 0
		# and is cast with no target at all (the engine's own reading,
		# `_random_targets_refusal`).
		if spec.chosen_at_random and effect.divided_uses_x:
			continue
		# As many distinct targets as the effect demands (Death's Duet's
		# "two target creature cards", CR 601.2c).
		if not _spec_reachable(spec, inst, effect.target_min, x_cost):
			return false
		if spec.sibling_filter.is_valid() or spec.compare_within_group:
			bound = true
	# campaign 2026-10-12 f-duel (r1-2): a slot bound to its siblings needs
	# a whole legal GROUP, not just enough candidates one by one.
	if bound and not _groups_reachable(effects, inst, x_cost):
		return false
	return true


# --- campaign 2026-10-12 f-duel: a whole legal group (r1-2) ---
#
# A SLOT BOUND TO ITS SIBLINGS ([member TargetSpec.sibling_filter], and
# [member TargetSpec.compare_within_group] for refs in one slot) is legal
# only beside the others: Cannibalize's "two target creatures controlled by
# the same player", Gauntlets of Chaos's "a permanent an opponent controls
# that shares one of those types with it". Counting candidates one slot at
# a time lit Cannibalize with one creature a side — there were two
# creatures, but no PAIR — and the cast opened a target slot whose second
# pick could only ever be refused. The light now looks for one complete
# choice the way the engine's plan will judge it (TargetPlan._validate:
# each group with the earlier groups' refs in hand, distinct objects in a
# group), at the X values [method _spec_reachable] would try.

## How many candidate picks the search may try before it gives up and
## calls the card aimable — optimistic, as the light always was: the click
## and the engine still refuse a choice that is not legal. No board in
## this pool comes near it (a pair over 30 creatures is under 900 picks).
const GROUP_SEARCH_BUDGET := 3000


## Is there one complete legal choice of targets for [param effects]?
func _groups_reachable(effects: Array, inst: CardInstance, x_cost := false) -> bool:
	var slots: Array = []
	for effect in effects:
		var spec: TargetSpec = effect.target_spec
		if spec == null or effect.target_min <= 0 or effect.target_count_is_x:
			continue
		# Not the activator's to choose: an opponent's or the game's roll.
		if spec.chosen_at_random or spec.chosen_by_opponent:
			continue
		slots.append([spec, int(effect.target_min)])
	if slots.is_empty():
		return true
	var tries: Array[int] = [0]
	if inst.data.cost.has_x or x_cost:
		tries.assign(range(0, X_TARGET_PROBE + 1))
	for x in tries:
		var budget: Array[int] = [GROUP_SEARCH_BUDGET]
		if _fill_slots(slots, 0, [], [], inst, x, budget) or budget[0] <= 0:
			return true
	return false


## Depth-first: fill slot [param k]'s group one pick at a time, every pick
## judged with the earlier slots' refs (and, for a slot that compares within
## itself, the group's own) in hand.
func _fill_slots(slots: Array, k: int, earlier: Array, group: Array,
		inst: CardInstance, x: int, budget: Array[int]) -> bool:
	if k >= slots.size():
		return true
	var spec: TargetSpec = slots[k][0]
	if group.size() >= int(slots[k][1]):
		var next: Array = earlier.duplicate()
		next.append_array(group)
		return _fill_slots(slots, k + 1, next, [], inst, x, budget)
	var seen: Array = earlier.duplicate()
	if spec.compare_within_group:
		seen.append_array(group)
	for ref in game.legal_targets_at(spec, inst, x, seen):
		budget[0] -= 1
		if budget[0] <= 0:
			return false
		var taken := false
		for chosen in group:
			if (chosen as TargetRef).same_object(ref):
				taken = true
				break
		if taken:
			continue
		var more: Array = group.duplicate()
		more.append(ref)
		if _fill_slots(slots, k, earlier, more, inst, x, budget):
			return true
	return false
# --- end campaign 2026-10-12 f-duel (r1-2) ---


## The X values an aim at a "mana value X" target is tried at before the
## light gives up on it — no board in this pool holds a permanent or a
## spell of mana value above this.
const X_TARGET_PROBE := 16


## Has [param spec] a legal target for [param inst] at SOME X the card could
## be cast for? At X = 0 first ([method MtgGame.legal_targets_at] — never the
## X a previous cast left stamped on the card); a card with {X} in its cost
## whose filter reads that X (Detonate's "artifact with mana value X",
## Spell Blast's "spell with mana value X") is tried at each X up to
## [constant X_TARGET_PROBE], so a Detonate facing only a two-drop is still
## lit (campaign w5-2). Optimistic about the mana on purpose: that is
## [method _payable_now]'s question, not this one's.
func _spec_reachable(spec: TargetSpec, inst: CardInstance, need := 1, x_cost := false) -> bool:
	need = maxi(need, 1)
	if game.legal_targets_at(spec, inst, 0).size() >= need:
		return true
	if not inst.data.cost.has_x and not x_cost:
		return false
	for x in range(1, X_TARGET_PROBE + 1):
		if game.legal_targets_at(spec, inst, x).size() >= need:
			return true
	return false


## HAS [param pid] A RESPONSE AT ALL — an instant in hand or an activated
## ability whose cost the untapped sources could still reach? This is
## [method _has_affordable_fast_effect]'s question asked of POTENTIAL mana
## ([method MtgGame.could_afford], the same query the castable highlight
## uses) rather than of the floating pool, so it is true wherever a play
## is possible and false only when there is genuinely nothing to make.
##
## IT EXISTS FOR ONE CLAUSE. `Duel.hlp`, topic **Phase Bar**: *"if your
## opponent does something that requires or permits a response… movement
## through phases stops so that you have a chance to respond."* A chain
## item PERMITS a response only if the player has one; with an empty hand
## and tapped-out lands the sentence's own condition is not met, and the
## automatic pass used to stop there anyway — one click per spell the
## opponent cast, every turn, which is the second half of the owner's
## 2026-09-04 report (`docs/ROADMAP.md`, "THE OPPONENT'S TURN").
##
## NOT the floating-pool test, deliberately: passing a window in which the
## player could still tap a land and answer would take a play away from
## them, and no saving of clicks is worth that.
##
## SINCE 2026-09-08 IT ANSWERS FOR THE INSTANT WINDOWS TOO ([method
## _instant_window_reason]), where the chain is empty — so the instant
## half now also asks whether the spell has anything to be cast at
## ([method _has_something_to_aim_at]), and the ability half whether the
## permanent is untapped when its cost says {T} and its printed timing
## riders admit the moment ([method _ability_open]).
## Neither narrows a real response: a spell with no legal target is
## refused by the engine, and a tapped {T} is not "handy".
func _could_respond(pid: int) -> bool:
	if not _is_human(pid):
		return false
	# By hand (issue #19): a land marked `Don't auto tap` still answers.
	for inst in _fast_spells(pid):
		if _payable_by_hand(pid, inst) and _has_something_to_aim_at(inst):
			return true
	# THE ENGINE'S OWN VERDICT (campaign w5-10, w5-7): [method
	# MtgGame.activation_refusal] prices the mana the way an instant's is
	# priced — floating first, then the sources a plan could still tap —
	# AND every cost that is not mana (a Goblin Bombardment with no creature
	# to sacrifice, a counter to remove, an untapped Coral Reef's Island to
	# tap), a target to aim at, the damage window's whitelist and WHO may
	# activate it: an "any player may" ability on the opponent's permanent
	# is a response of this seat's, an opponents-only one on its own is not.
	for pair in _abilities_open_to(pid):
		if _activation_refusal_now(pid, pair[0], pair[1]) == "" \
				and not _would_do_nothing(pid, pair[0], pair[1]):   # issue #56
			return true
	# Pack 10 E2 — AN ABILITY THAT WORKS FROM THE HAND (cycling, CR 702.29a)
	# is a response like any other, priced the same way: the opponent's end
	# step is cycling's own moment, and the automatic pass walked a player
	# holding only a cycling card straight past it.
	for pair in _hand_abilities_of(pid):
		if _activation_refusal_now(pid, pair[0], pair[1]) == "":
			return true
	# A PAYMENT ON THE SEAT IS A RESPONSE TOO (H1-F1, 2026-10-04): Sabertooth
	# Cobra's ransom, due before the seat's next upkeep — the opponent's end
	# step is the last window for it, and the automatic pass walked the
	# player straight past it — and Guardian Angel's paid point of
	# prevention ([method _special_actions]). Priced like an ability: the
	# untapped sources could still reach it. Channel is mana, not a response.
	#
	# A licid's end and a Curse's ignore (Pack 9) are no deadline: they are
	# a response only while something waits on the chain — ending a licid
	# before the spell aimed at its creature resolves — and only when the
	# engine would take them now; an empty chain's windows are not held
	# for them (the Stops are).
	for entry in _special_actions(pid):
		if String(entry["kind"]) == "channel":
			continue
		if String(entry["kind"]) == "prevention" and game.awaiting_regeneration:
			continue
		# The damage window takes a point of prevention and nothing else.
		if (game.awaiting_damage_prevention or game.awaiting_regeneration) \
				and String(entry["kind"]) != "prevention":
			continue
		if ENGINE_SPECIAL_KINDS.has(String(entry["kind"])):
			if not game.stack.is_empty() and _special_action_refusal(pid, entry) == "":
				return true
			continue
		if game.can_afford_cost(pid, entry["cost"]):
			return true
	return false


## THE INSTANT WINDOWS (2026-09-08, [QoL]). Why a quiet duel — nothing on the
## chain, nothing the engine is holding open — is still standing in a
## moment a fast effect is FOR, or "" when it is not. The owner's
## playtest, 2026-09-08: *"i have an instant like 'lightning bolt'. I
## cannot cast it during (my/opponent) battle turns."*
##
## THE ENGINE WAS NEVER THE PROBLEM: it opens a priority round after
## every declaration and every damage step, for both seats (CR 117.3b
## and the rulebook's own words for it, *"the game automatically gives
## you priority at the end of every single phase and step"*), and the
## AI seat answers in every one of them (`AiPlayer.act` ->
## `_respond_action`: the combat responders, the end-of-turn Bolt). What
## ate the human's windows was the automatic pass of 2026-09-03: on the
## Combat Bar nothing is marked by default, so the two fast-effects
## icons and the damage steps passed themselves — and the opponent's end
## step with them — unless mana had already been floated.
##
## THESE ARE THE 1997 GAME'S OWN WINDOWS, drawn as icons. `Duel.hlp`,
## topic **Combat Bar**: *"the sword with rays — Fast Effects"* follows
## Declare Attackers and *"the shield with rays — Fast Effects (2)"*
## follows Declare Blockers, on either player's turn, and
## `@PROMPT_CHECKFEPHASE` names them (`Assign Attackers`, `Assign
## Blockers`) in the same table as the phases the fast-effects question
## is asked in. The opponent's end step is the manual's *"Discard
## Phase"* window — the last call for a held instant before your untap,
## and the moment the AI's own `_end_of_their_turn` fires. First-strike
## damage is a window of its own (CR 510.5): the moment between the
## first blow and the second.
##
## AND ONLY WHEN THE PLAYER CAN USE ONE. The caller pairs this with
## [method _could_respond], so the window holds when an instant or an
## ability is payable and castable, and passes itself when there is
## nothing to cast — the owner's 2026-09-03 rule (*"if nothing happens
## on a phase... it should go automatically EVEN FOR ME"*) kept whole.
## What is NOT here, on purpose: your own end step (a Bolt there is a
## Bolt in Main 2), the beginning of combat and the end of combat (a Stop
## covers each), the normal-damage step (the damage window of §6.8
## already holds it when a prevention effect is in hand).
func _instant_window_reason() -> String:
	if game.awaiting_attackers or game.awaiting_blockers:
		return ""      # a declaration is owed: not a window yet
	match game.current_step():
		Mtg.Step.DECLARE_ATTACKERS:
			# No attack declared: the engine skips straight to the end of
			# combat, and there is nothing in this step to respond to.
			if not game.combat.attackers.is_empty():
				return "attackers are declared"
		Mtg.Step.DECLARE_BLOCKERS:
			return "blockers are declared"
		Mtg.Step.FIRST_STRIKE_DAMAGE:
			# Not where the 1997 combat timing is switched on: no window
			# follows the damage there (RulesOptions.no_window_after_combat_damage).
			if not game.rules.no_window_after_combat_damage:
				return "first-strike damage has been dealt"
		Mtg.Step.END:
			# THE SEAT THE SCREEN SERVES (gap review 2026-11-10, r3-4):
			# [method _human_seat] is seat 0 at every table of two humans,
			# so seat 1's own end step read as its opponent's. The Situation
			# Bar asks [method _viewing_seat] there, and so does this.
			if game.active_player != _viewing_seat():
				return "their turn is ending"
	return ""


## THE MANUAL'S FIRST EXCEPTION, on its own — *"If there are any required
## actions to perform during a specific phase (dealing with upkeep
## effects, for example), movement through the phases will stop at that
## phase until you do what is necessary"* (`Duel.hlp`, topic **Phase
## Bar**). Every moment the engine HOLDS the turn machine open, plus an
## action of the player's own already in progress. "" when it is holding
## nothing.
##
## Split out so the standing orders ([method _advance_stop_reason]) and
## the opponent's-turn auto-pass ([method _auto_pass_applies]) read ONE
## list and can never drift apart.
func _required_action_reason() -> String:
	if game.awaiting_attackers:
		return "attackers must be declared"
	if game.awaiting_blockers:
		return "blockers must be declared"
	if game.awaiting_discard:
		return "the discard phase is waiting"
	if game.awaiting_damage_assignment:
		return "combat damage must be divided"
	# THE DAMAGE-PREVENTION WINDOW (§6.8). A run must not blow through it —
	# it is the one moment a Circle of Protection can be used at all. The
	# original made leaving it a deliberate click of its own
	# (`@PROMPT_ENDHEALING` = `end damage prevention`), and here that click
	# is the Done button's single pass.
	#
	# ...FOR A PLAYER WHO HOLDS SOMETHING FOR IT (campaign w5-8). The window
	# opens on every damage event under the 1997 rules, whoever holds what,
	# and with nothing of the player's own it could take — no prevention or
	# regeneration effect they could pay for and aim, no paid point of
	# prevention ([method _could_respond], whose every half the window's
	# whitelist now narrows) — it is a click with no decision in it, and it
	# is passed like any other quiet window. The test reads only the
	# player's own hand and board: what the computer holds never decides it.
	if (game.awaiting_damage_prevention or game.awaiting_regeneration) \
			and _window_holds_for(game.priority_player):
		return "damage prevention is waiting"
	if mode != Mode.NORMAL:
		return "an action is in progress"
	# The upkeep cost the manual names outright: a question the engine has
	# stopped a resolution for, which §1.3 puts to the player rather than
	# guessing. This is the manual's "an action or decision is required".
	if game.awaiting_choice != null:
		return "a choice is waiting"
	return ""


## Does the open damage-prevention or regeneration window hold [param pid]
## — a human seat with something of its own it could use in it ([method
## _could_respond], every half of which hears the window's whitelist)?
## At an SGManalink table the window always holds: the projection's
## response flag is the referee's reading of the whole moment, not of the
## window's whitelist (campaign w5-8).
func _window_holds_for(pid: int) -> bool:
	if _network_opponent():
		return true
	return _is_human(pid) and _could_respond(pid)


## Why the duel must not advance one more time, or "" to keep going. The
## three run-to exceptions plus the arrival check, in the manual's order.
func _advance_stop_reason() -> String:
	_answer_stop = false
	if game == null or game.game_over:
		return "the duel is over"
	if config.private_hotseat() and not _hotseat_revealed:
		return "the other player must reveal their hand"
	var viewer := _viewing_seat()   # c12 h4-4: either human's
	# (1) "any required actions to perform during a specific phase… until
	# you do what is necessary" — every moment the engine HOLDS open.
	var held := _required_action_reason()
	if held != "":
		return held
	# (3) "If you have placed a Stop on a phase, progress pauses at that
	# phase" — but not on the phase the order was given in.
	# ...nor for a Skip, whose every Stop on the way lies inside the phase
	# it was told to leave out ([constant SKIP_OFFER]).
	var here := _phase_key()
	if _advance_moved and _advance_mode != Advance.SKIP_COMBAT \
			and stops != null and stops.is_marked(here[0], here[1], here[2]):
		return "Stop"
	# (2) the opponent did something. A run-to exception (the Skip is a
	# run): any new item of theirs on the chain halts a run.
	if not game.stack.is_empty():
		var top: StackItem = game.stack.back()
		# What the order's own seat saw; the other human at an open
		# hotseat has seen nothing yet (campaign 2026-12-02, duel F5).
		var seen: Array = _advance_seen \
			if _advance_seat < 0 or viewer == _advance_seat else []
		if top.controller != viewer and not seen.has(top):
			if _advance_mode == Advance.RUN_TO or _advance_mode == Advance.SKIP_COMBAT:
				return "%s is on the chain" % top.description
			# ...AND FOR DONE AND GO TO WHEN IT CAN BE ANSWERED (issue #19,
			# 2026-12-02). Done's own list weighs the FLOATING pool (its
			# third condition, below), so a Done pressed to end the turn
			# walked through every spell the computer cast on its own:
			# Mana Drain in hand with two Islands open was never offered,
			# while the same spell with no order standing held the window
			# ([method _auto_pass_applies], clause (b)). The automatic
			# pass's own test, so an order and no order stop for the same
			# spells — and only when something in hand or on the table
			# could answer it: a quiet step still passes itself.
			if _could_respond(viewer):
				_answer_stop = true
				return "%s is on the chain" % top.description
	# (2) again, read as the manual lists it — *"declares an attack, or
	# whatever"* — for an order that TRAVELLED into one of the instant
	# windows with a response in hand (2026-09-08). Not the window the
	# order was given in: a Done or a Run to pressed in a window IS the
	# pass out of it. The same test the automatic pass makes, so an order
	# and no order come to rest in the same places.
	if _advance_moved:
		var window := _instant_window_reason()
		if window != "" and _could_respond(viewer):
			return window
	# Done's third condition, which run-to does not share — and, like the
	# two above, not in the phase the order was given in (campaign
	# 2026-12-02, duel F6): Return with mana floating and an instant it
	# pays for was refused on the spot and did nothing at all, where the
	# Done button and Space pass.
	if _advance_mode == Advance.DONE and _advance_moved \
			and _has_affordable_fast_effect(viewer):
		return "a fast effect is available"
	# ...nor what this step alone admits (issue #56): Done ended the
	# computer's turn by walking into, and out of, the player's own upkeep.
	# A Run to and a Go to were told where to go and keep going.
	if _advance_mode == Advance.DONE and _advance_moved and _has_one_step_effect(viewer):
		return "an ability can be used only now"
	return ""


## What the Situation Bar says when a run or a Done order comes to rest —
## `@PROMPT_STOPANYWAY`, `shandalar-src/Program/UIStrings.txt:1078`, nine
## entries, verbatim but for the trailing space each carries in the table.
## The name is the original's own: it is the "you asked to stop anyway"
## line, and `Paused: Discard phase` (entry 6) is the one the discard
## phase already uses through `@PROMPT_DISCARD`.
##
## The bare `Paused` covers what the table has no entry for — the combat
## sub-phases before damage, which the Combat Bar names instead.
static func paused_message(step: int) -> String:
	match step:
		Mtg.Step.UNTAP: return "Paused: Untap phase"
		Mtg.Step.UPKEEP: return "Paused: Upkeep phase"
		Mtg.Step.DRAW: return "Paused: Draw phase"
		Mtg.Step.MAIN1, Mtg.Step.MAIN2: return "Paused: Main phase"
		Mtg.Step.END, Mtg.Step.CLEANUP: return "Paused: Discard phase"
		Mtg.Step.FIRST_STRIKE_DAMAGE:
			return "Paused: First strike damage resolution"
		Mtg.Step.COMBAT_DAMAGE: return "Paused: Combat damage resolution"
	return "Paused"


## Order a run to one icon — the manual's *"click on the icon for that
## phase"*. [param bar] is a [enum PhaseStops.Bar].
func _order_run_to(half: int, bar: int, slot: int) -> void:
	if mode != Mode.NORMAL or game.game_over or _toss_active or _modal_open() \
			or _question_holds_duel():   # smoothness 2026-12-07, duel 3
		return
	_run_to = [half, bar, slot]
	_begin_advance(Advance.RUN_TO)


## Order the manual's Done: a standing instruction with no destination.
func _order_done_advance() -> void:
	_run_to = []
	_begin_advance(Advance.DONE)


## Order the territory menu's `Go to: next phase` — *"ends the current
## phase and moves you on to the next one"*. The coarsest of the three
## verbs the original gives the player and the one we had no equivalent
## for: our Done button passes priority exactly once, Run to aims at a
## named destination, and this simply leaves the phase it is standing in.
func _order_next_phase() -> void:
	if mode != Mode.NORMAL or game.game_over or _toss_active or _modal_open() \
			or _question_holds_duel():   # smoothness 2026-12-07, duel 3
		return
	_run_to = []
	_begin_advance(Advance.NEXT_PHASE)


## THE SKIP (2026-09-08, [QoL]). The owner, from a playtest of
## v0.19.0-dev: *"before phases of combat even start you might want to
## skip it entirely - so when we arrive at the icon of combat phase the
## announcement should say: Begin Combat or skip? And you should have
## two buttons: begin (takes you into declare attackers and combat
## stages), if you click "skip", you just go into main phase 2
## post-combat without even seeing the combat phases icons.. If you dont
## have red dot on combat (it just skips if no creatures are on your
## board). Otherwise red dot is always on here by default."*
##
## WHAT IT IS: a standing order ([constant Advance.SKIP_COMBAT]) whose
## destination is the second main phase — a Run to, with three
## differences. (1) It DECLARES NO ATTACKERS when the lineup is asked
## for, where a Run to must stop (an owed declaration is a required
## action). (2) The opponent's replies are taken AT ONCE ([method
## _drive_advance]) instead of on the AI seat's dwell, so the whole of
## combat is walked inside one frame and no combat-step icon is ever
## drawn — the owner's *"without even seeing"*. (3) The Stops on the way
## are not consulted: a Stop inside the phase you have just asked to
## leave out is the question you have just answered. Everything else a
## run stops for still stops it — a required action, a duel that ended,
## the opponent putting something on the chain (manual p.116's *"requires
## or permits a response"*, read as a Run to reads it: you see what they
## did, whether or not you can answer it). Nothing on the chain is
## skipped either: the original had no beginning-of-combat step, ours
## does (Battering Ram, Johan), and a trigger of yours standing there is
## resolved first — the offer waits for an empty chain.
##
## WHEN THE OFFER STANDS ([method _skip_offer_applies]): your own turn,
## the beginning of combat, priority yours, nothing on the chain, no
## question held open, the table in NORMAL mode. Whether the duel WAITS
## there is the Stop's business, not the offer's: the beginning of combat
## is keyed to the Phase Bar's combat icon ([method _phase_key],
## 2026-09-08 — before this ruling that dot held nothing), and the dot
## there is one of the three defaults ([method PhaseStops.default_masks])
## — *"red dot is always on here by default"*. A Run to that came to
## rest here is offered the same two buttons; so is a Done order the
## Stop halted (its "Paused" flash, then the question).
##
## WITH THE STOP OFF ([method _auto_skip_applies]): the phase would pass
## itself ([method _auto_pass_applies]); if besides that NOTHING OF YOURS
## COULD ATTACK, the whole combat goes the same way instead of stopping
## one step later to ask for a lineup nobody is in — the owner's *"it
## just skips if no creatures are on your board"*, read as "no creature
## that could attack": a board of Walls, of tapped or summoning-sick
## creatures, or one under a Festival, has nothing to send either, and
## asking would be the click with no decision that the 2026-09-03 rule
## removed. With something able to attack, an unstopped combat runs as
## before — to the lineup.
##
## NOT A 1997 FEATURE: the original's combat opened on the attackers'
## choice, and no `UIStrings.txt` prompt offers to skip it. The line is
## the owner's. [QoL]
const SKIP_OFFER := "Begin Combat or skip?"


## Is the Situation Bar asking the owner's question right now?
func _skip_offer_applies() -> bool:
	if game == null or game.game_over or _toss_active:
		return false
	if mode != Mode.NORMAL or _modal_open() or _pending_card != null:
		return false
	if game.current_step() != Mtg.Step.COMBAT_BEGIN:
		return false
	if not _is_human(game.active_player) \
			or game.priority_player != game.active_player:
		return false
	if not game.stack.is_empty() or game.awaiting_choice != null:
		return false
	return true


## Could anything of [param pid]'s be declared as an attacker right now?
## The engine's own legality test, creature by creature, and its
## turn-wide ban (Festival) first.
func _has_a_legal_attacker(pid: int) -> bool:
	if game.no_attacks_this_turn:
		return false
	for inst in game.players[pid].battlefield:
		if _attack_refusal(inst) == "":
			return true
	return false


## The Stop-off case: the beginning of combat would pass itself, and
## nothing could attack — so the whole combat goes, in one frame.
func _auto_skip_applies() -> bool:
	return _skip_offer_applies() and _auto_pass_applies() \
		and not _has_a_legal_attacker(game.active_player)


## The Skip button: the order described at [constant SKIP_OFFER].
func _order_skip_combat() -> void:
	if not _skip_offer_applies() or _question_holds_duel():   # duel 3
		return
	_begin_advance(Advance.SKIP_COMBAT)


func _begin_advance(kind: int) -> void:
	_arm_advance(kind)
	_drive_advance()
	_refresh()


## The order's bookkeeping alone — split from [method _begin_advance] so
## [method _drive_advance] can arm the Stop-off skip from inside itself
## and walk it in the same call, rather than re-enter through a refresh.
func _arm_advance(kind: int) -> void:
	_advance_mode = kind
	_advance_from = _phase_key()
	_advance_moved = false
	_advance_automatic = false   # c12 h4-3: the caller says when it is
	_advance_seat = _viewing_seat()   # campaign 2026-12-02, duel F5
	_advance_seen = _chain_seen_by(_advance_seat)   # ...and F1
	if kind == Advance.SKIP_COMBAT:
		# The destination is the second main phase's icon on your half.
		_run_to = [PhaseStops.half_for_seat(game.active_player, _human_seat()),
			PhaseStops.Bar.PHASE, _phase_icon_slot(Mtg.Step.MAIN2)]


## Forget the order. *"your original 'destination' phase is forgotten"*
## (manual p.116).
func _cancel_advance() -> void:
	_advance_mode = Advance.NONE
	_run_to = []
	_advance_from = []
	_advance_moved = false
	_advance_automatic = false   # c12 h4-3
	_advance_seen = []
	_advance_seat = -1


# --- campaign 2026-12-02, duel F1: only a chain held priority over is seen ---
## Note the chain a human seat holds priority over right now ([method
## _refresh], before the driver reads it).
func _note_chain_held() -> void:
	if game != null and _is_human(game.priority_player):
		_chain_held[game.priority_player] = game.stack.duplicate()


## What of the chain [param seat] has held priority over: all of it while
## the priority is its own, otherwise what was on it when the seat last held
## it. The rest is NEW to that seat, whoever cast it while it waited.
func _chain_seen_by(seat: int) -> Array:
	if game.priority_player == seat:
		return game.stack.duplicate()
	var held: Array = _chain_held.get(seat, [])
	return game.stack.filter(func(item: StackItem) -> bool: return held.has(item))
# --- end campaign 2026-12-02 ---


# ----------------------------- AN UNSTOPPED PHASE RUNS ITSELF (§6.20a) --
#
# THE OWNER'S PLAYTEST, 2026-09-03, in two instalments. First:
# *"I should not be clicking through AI opponent phases, they should go
# automatically — as it is opponent playing (in a human pace of course)."*
# Then, once that had landed: *"My main phase precombat, combat and main
# phase post-combat should be selected to stop (red dot) by default. If
# nothing happens on a phase (no card needs it) and I DON'T have it
# selected for stoppage by red dot — then it should go automatically EVEN
# FOR ME."*
#
# THE RULE BELOW IS SEAT-AGNOSTIC, AND MICROPROSE SAY SO IN SO MANY WORDS.
# `Readme.txt` (14 January 1998, MicroProse's own; `shandalar-xp/MagicTG/`
# and byte-for-byte the same file in `s30/assets/text/`), under **Dueling
# Table**, lines 70-80 — and note that every example in it is a card of
# YOUR OWN, on YOUR OWN turn:
#
#   *"If you do not put a Stop (the red marker) on a phase, play will
#   BYPASS THAT PHASE without bothering to ask you if you want to use
#   optional effects (a Brass Man's untap or Land Tax, for example). This
#   is a handy way to prevent the duel from bogging down, but if you are
#   not careful, you could accidentally miss an opportunity. Thus, if you
#   plan to use an optional effect (especially during the upkeep phase),
#   make sure to Run To … or put a Stop on the phase you have in mind."*
#
# ...and its FAQ (`:645-659`) states the safety rule with equal force:
#
#   *"You must put a Stop marker on your upkeep phase for the program to
#   stop there. OTHERWISE, THE GAME WILL ONLY STOP AT YOUR UPKEEP PHASE
#   FOR MANDATORY EFFECTS (such as a creature getting a counter for
#   Unstable Mutation or taking damage for Cursed Land)."*
#
# Those two sentences are this whole feature: an unstopped phase of YOUR
# OWN is bypassed, and what still stops it is a MANDATORY effect. The
# safety list below is our "mandatory", and it is checked before any Stop
# is consulted. What keeps your own turn comfortable rather than merely
# correct is [method PhaseStops.default_masks] — the main-phase Stops a
# fresh profile starts with, which the original had too.
#
# ONE READING WE DID NOT TAKE. The same FAQ answer adds that a Stop means
# *"the program will stop there IF YOU HAVE A VALID ACTION"* — i.e. a
# marked phase with nothing to do in it might still pass. `Duel.hlp`,
# topic **Stop**, is flatly unconditional (*"that phase does not end until
# you tell it to manually; it cannot pass automatically"*), it is the more
# specific source, and a Stop that sometimes ignores you is worse than one
# that always waits. Recorded in `docs/ROADMAP.md` rather than built.
#
# WHAT WAS WRONG, exactly. [method _drive_advance] returns on its first
# line unless a STANDING ORDER is in force, and the only three things that
# arm one are the player's own Done (`_order_done_advance`), a Run to
# (`_order_run_to`) and the territory menu's Go to (`_order_next_phase`).
# Nothing arms one by itself. So every priority window the human held —
# one per step, thirteen steps a turn on BOTH turns — sat there waiting
# for a click that carried no decision at all.
#
# THIS IS THE 1997 ANSWER, not a modern auto-pass. `Duel.hlp`, topic
# **Stop**, defines a Stop by what it takes away: *"that phase does not end
# until you tell it to manually; IT CANNOT PASS AUTOMATICALLY."* A phase
# with no Stop on it therefore CAN pass automatically, and that sentence is
# the only place any 1997 source says what the duel does when nobody is
# holding it.
#
# WHERE IT STOPS is the union of the two lists the sources give, because
# they overlap and neither contradicts the other:
#
#  * `Duel.hlp`, topic **Phase Bar**, written about *"movement through the
#    phases"* rather than about any one order — (a) *"if there are any
#    REQUIRED ACTIONS to perform during a specific phase… movement through
#    the phases will stop at that phase until you do what is necessary"*,
#    (b) *"if your opponent DOES SOMETHING THAT REQUIRES OR PERMITS A
#    RESPONSE (casts a spell, uses a fast effect, declares an attack, or
#    whatever), movement through phases stops so that you have a chance to
#    respond"*, (c) *"if you have placed a STOP on a phase, progress pauses
#    at that phase."*
#  * manual p.112's third Done condition — *"you are able to use a FAST
#    EFFECT. (Note that 'able to' means that you have a fast effect handy
#    and you have the mana available to use that effect.)"* — which is also
#    the owner's own *"priority with something castable"*.
#
# It carries [method _has_affordable_fast_effect]'s documented SIMPLIFIED
# pricing with it: that predicate asks the FLOATING pool, so in practice
# the duel stops here only when the player has actually floated mana for a
# response. That is the under-report already on `docs/ROADMAP.md`, and it
# is what makes this feel like the owner asked rather than like a brake.
#
# ...EXCEPT IN THE INSTANT WINDOWS (2026-09-08, [method
# _instant_window_reason]). The owner's next playtest found the cost of
# that under-report: *"i have an instant like 'lightning bolt'. I cannot
# cast it during (my/opponent) battle turns."* Nothing on the Combat Bar
# is marked by default, so the fast-effects window after each declaration
# — the original's own "sword with rays" and "shield with rays" — passed
# itself unless mana was already floating, and so did the opponent's end
# step. In those windows, and only there, the test is [method
# _could_respond]'s POTENTIAL mana (with a target to aim at), the same
# test (b) makes for a chain item: a Bolt in hand and a Mountain untapped
# holds the window; an empty hand lets it go. Everywhere else the floating
# pool still decides, and the 2026-09-03 quiet turn is untouched.
#
# NEVER IN A HOTSEAT DUEL, where both seats are somebody's and there is no
# "opponent" for the screen to run on anyone's behalf.
#
# AND NEVER IN THE PHASE A STANDING ORDER CAME TO REST IN ([member
# _rested_at]). *"The duel blithely skips through all the intervening
# phases, THEN STOPS"* (manual p.116) — naming a destination is telling
# the duel manually where you want to be, so arriving there is not a
# window to pass for you. Without this the second half of the feature
# eats the first: a `Run to` would arrive and, the same frame, walk on.
# The mark is dropped the moment the duel leaves that phase.
#
# THE PACE IS THE AI'S OWN, and NO NEW TIMER IS ADDED. The active player
# takes priority first in every step (CR 117.3a), and on your own turn the
# pass hands priority to the AI seat, whose reply rides [method
# _maybe_schedule_ai] and its dwell. Either way the duel cannot walk a
# whole turn inside one frame: one `DuelConfig.pace` gap per step.
#
# ONE EXCEPTION TO THE PACE, and it is the owner's (2026-09-08): an
# unstopped combat of your own with nothing able to attack is not passed
# a step at a time but left out whole, inside one frame, the way the Skip
# button leaves it out — [method _auto_skip_applies], [constant
# SKIP_OFFER]. *"If you dont have red dot on combat (it just skips if no
# creatures are on your board)."*


## May the human's priority be passed for them right now? See the block
## comment above; every clause there is one line here.
func _auto_pass_applies() -> bool:
	if game == null or game.game_over or _toss_active:
		return false
	if _ais.is_empty() and not _network_opponent():
		return false              # hotseat: no seat is "the opponent"
	if _modal_open() or _pending_card != null:
		return false
	if not _is_human(game.priority_player):
		return false              # nothing of ours to pass
	# (a) a required action, and (implicitly) any mode but NORMAL. THIS IS
	# THE SAFETY RULE, and it comes first on purpose: a phase the ENGINE
	# is holding open for this seat is never passed for them, marked or
	# not, on anybody's turn. Auto-passing a window the game is waiting in
	# is a hang, which is what `duel_soak.sh` exists to catch.
	if _required_action_reason() != "":
		return false
	# (b) "your opponent does something that requires or permits a
	# response" — something on the chain is that something, and this is
	# the whole of the protection against being rushed past a play. It
	# reads PERMITS literally ([method _could_respond]): a chain item you
	# have nothing to answer with permits nothing, and stopping for it
	# cost the owner one click per spell the opponent cast (2026-09-04).
	# The test is potential mana, not floating mana, so a window you could
	# still tap a land into always waits.
	if not game.stack.is_empty() and _could_respond(_human_seat()):
		return false
	# (b) once more, for the windows the chain is EMPTY in — after an
	# attack is declared, after blocks, after first-strike damage, at the
	# end of the opponent's turn ([method _instant_window_reason],
	# 2026-09-08). The same "permits" reading: the window holds when the
	# player has a fast effect they could pay for and aim, and passes
	# itself when they have none. This is what lets a Bolt be cast in
	# combat at all.
	if _instant_window_reason() != "" and _could_respond(_human_seat()):
		return false
	# (c) "if you have placed a Stop on a phase, progress pauses at that
	# phase". Unconditional here, where a standing order excuses the phase
	# the order was given in: an automatic pass is exactly the thing a
	# Stop says "cannot pass automatically". On your own turn the three
	# defaults (PhaseStops.default_masks()) are what this catches.
	#
	# ...EXCEPT WHILE YOUR OWN SPELL OR ABILITY IS ON TOP OF THE CHAIN
	# (campaign 2026-12-01, smoothness): passing so that it resolves does
	# not leave the phase — the duel comes back to it with the chain empty,
	# where the Stop (and the rest mark below) holds as before — and (b)
	# above has already held the window for a player who could answer it.
	# Every creature cast in a stopped main phase cost one more Done.
	var here := _phase_key()
	var own_on_top := not game.stack.is_empty() \
		and (game.stack.back() as StackItem).controller == _human_seat()
	if not own_on_top and stops != null and stops.is_marked(here[0], here[1], here[2]):
		return false
	# ...and the phase a Run to / Go to / Done order stopped in, which the
	# player named and is therefore standing in on purpose.
	if not own_on_top and here == _rested_at:
		return false
	# manual p.112's third condition, the owner's "something castable".
	if _has_affordable_fast_effect(_human_seat()):
		return false
	# ...and what can be used in this step alone (issue #56).
	if _has_one_step_effect(_human_seat()):
		return false
	# A tap the player may still take back (issue #55): mana floats, and
	# passing would end the step and burn it before they could.
	if _taps_to_take_back(_human_seat()):
		return false
	return true


## Pass ONE priority window for the human. Returns true when it did. The
## pass is drawn at once, under [member _advancing] like the standing
## orders' steps, so the redraw does not drive on: one window per
## refresh is the whole pacing model — the next one needs a new state
## change, which on either turn means the AI seat has moved. (Until the
## 2026-10-12 campaign the engine's own announcements re-entered
## [method _refresh] from inside `pass_priority`; they now ask for one
## redraw at the end of the frame, which this one makes unnecessary.)
##
## ...EXCEPT AT THE TURN'S DOOR (2026-10-17). The owner on 0.50.31: *"why
## does my gameplay stop at my upkeep phase at the beginning even if I
## dont have the red dot on that phase? Please check and fix!"* The pass
## that closes the opponent's end step carries the duel through the
## cleanup and the untap into the human's OWN upkeep, where the human,
## now the active player, holds priority again — two of the human's
## windows back to back, with no move of the computer's between them to
## redraw and resume. The redraw above runs under [member _advancing], so
## its drive returned at once; the end-of-frame redraw the computer's move
## had asked for found the table already drawn; and the unmarked upkeep
## waited for a click at the start of every turn whose end step the
## computer had closed (`tests/ui/test_upkeep_after_their_turn_2026_10_17.gd`).
## So when the pass leaves the human holding priority, the drive is asked
## for once more at the end of the frame — one window at a time still, and
## a Stop, a required action or a response still holds it.
func _auto_pass_priority() -> bool:
	if _advancing or not _auto_pass_applies():
		return false
	_advancing = true
	var refused := game.pass_priority(game.priority_player)
	_refresh()
	_advancing = false
	if refused == "" and not game.game_over and _is_human(game.priority_player):
		_drive_advance.call_deferred()
	return refused == ""


# --- the smoothness campaign of 2026-12-16 (sduel-3): one redraw a frame ---
## THE PLAYER'S AUTOMATIC PASS IS THE NEXT FRAME'S. Each step of the
## computer's turn was drawn twice in one frame: its move, and at once —
## from inside that redraw ([method _drive_advance]) — the player's
## automatic pass and a whole second redraw. The first table never reached
## the screen, and those frames were the worst of every duel (32-55 ms on a
## wide board, three times that on a handheld). Now the pass a redraw finds
## is taken at the start of the next frame: the same pass, the same engine
## calls in the same order, one redraw a frame. Dropped when anything has
## drawn the duel meanwhile, or changed it — that redraw decides afresh.
## The frame it waits is taken off the computer's next dwell, as its
## thinking is ([method dwell_after_thinking]), so the turn keeps its pace.
## On a display only, as [member split_slow_decisions] (the tests and the
## tools read the table right after the step they drove); a test of the
## rule switches it on.
var split_auto_pass := DisplayServer.get_name() != "headless"
## The redraw count when the pass was put off (-1: none waits); when; does
## the computer's thinking still count toward the dwell its redraw arms?
var _auto_pass_at := -1
var _auto_pass_from := 0
var _auto_pass_counts_thought := false
## The pass put off is being taken: it is not put off again.
var _taking_auto_pass := false


## Is the automatic pass put off at this table? A local table with one
## person against the computer: a hotseat, a LAN seat ([SgDuelView] passes
## through its host) and a replay pass as they always did.
func _puts_off_auto_pass() -> bool:
	return split_auto_pass and not _taking_auto_pass and _thinks_here() \
		and _humans.size() == 1 and not _ais.is_empty() and is_inside_tree()


## The automatic pass [method _drive_advance] found, put off to the start of
## the next frame. True when it is this call's to take care of (put off, or
## nothing to pass now); false when the pass is to be taken here and now.
func _put_off_auto_pass() -> bool:
	if not _puts_off_auto_pass():
		return false
	if _advancing or not _auto_pass_applies():
		return true   # nothing to pass: what [method _auto_pass_priority] finds
	_auto_pass_at = refresh_count
	_auto_pass_from = Time.get_ticks_usec()
	_auto_pass_counts_thought = Engine.get_process_frames() - _ai_thought_frame <= 1
	if not get_tree().process_frame.is_connected(_take_auto_pass):
		get_tree().process_frame.connect(_take_auto_pass, CONNECT_ONE_SHOT)
	return true


## The next frame: the pass put off, unless the duel was drawn or changed
## since (that redraw decided), the duel is held (a coin in the air) or the
## screen is gone.
func _take_auto_pass() -> void:
	var due := _auto_pass_at
	_auto_pass_at = -1
	if due < 0 or due != refresh_count or _state_dirty or game == null or not is_inside_tree():
		return
	if _table_notices != null and _table_notices.holds_table():
		return
	if _auto_pass_counts_thought:
		_ai_thought_seconds += float(Time.get_ticks_usec() - _auto_pass_from) / 1000000.0
		_ai_thought_frame = Engine.get_process_frames()
	_taking_auto_pass = true
	_drive_advance()
	_taking_auto_pass = false
# --- end the smoothness campaign of 2026-12-16 (sduel-3) ---


## Take the duel as far as the standing order allows. Called from
## [method _refresh], so an AI seat's pacing timer resumes it for free.
func _drive_advance() -> void:
	# f-minihelp: a standing order holds under the mini help; closing it
	# redraws, and the redraw comes back here. So does the automatic pass
	# under the Concede and leave questions (the bug campaign c12, h4-1).
	if _advancing or game == null or _thinking or mini_help_open() or _question_holds_duel():
		return
	if config.private_hotseat() and not _hotseat_revealed:
		# An order given with the hands folded is not kept for the moment
		# the hand is shown (campaign 2026-12-02, duel F4): that Show hand
		# walked out of the phase the player opened it to play in.
		if _advance_mode != Advance.NONE:
			_cancel_advance()
		return
	# The rest mark belongs to ONE phase; the moment the duel is anywhere
	# else it has been left manually and is spent.
	if not _rested_at.is_empty() and _phase_key() != _rested_at:
		_rested_at = []
	if _advance_mode == Advance.NONE:
		# No order standing: an unstopped phase still runs itself, on
		# either seat's turn (see the block comment above)...
		if _auto_skip_applies():
			# ...and an unstopped combat with nothing to send is left out
			# whole (2026-09-08, [constant SKIP_OFFER]): the Skip button's
			# own order, armed here and walked below in this same call.
			_arm_advance(Advance.SKIP_COMBAT)
			_advance_automatic = true   # nobody's order (c12 h4-3)
		else:
			if not _put_off_auto_pass():   # sduel-3: the next frame's, on a display
				_auto_pass_priority()
			return
	_advancing = true
	# 200 is a safety net, not a design: every real run ends on an arrival
	# or one of the three exceptions long before this.
	for _i in 200:
		if _waiting_for_action():
			break
		if not _advance_moved and _phase_key() != _advance_from:
			_advance_moved = true
		if (_advance_mode == Advance.RUN_TO or _advance_mode == Advance.SKIP_COMBAT) \
				and _advance_moved and _phase_key() == _run_to:
			# ...unless nobody gave the order (the bug campaign c12,
			# h4-3): the skip this drive armed by itself arrives in a
			# phase nobody named, which passes itself if nothing stops
			# it — asked for once more at the end of the frame, the way
			# a pass that leaves the human holding priority asks
			# ([method _auto_pass_priority]).
			var automatic := _advance_automatic
			if not automatic:
				_rested_at = _phase_key()
			_cancel_advance()      # arrived: "then stops"
			if automatic and not game.game_over:
				_drive_advance.call_deferred()
			break
		# `Go to: next phase` has arrived the moment the phase changed —
		# it is a run whose destination is "not here" (§6.3).
		if _advance_mode == Advance.NEXT_PHASE and _advance_moved:
			_rested_at = _phase_key()
			_cancel_advance()
			break
		# THE SKIP'S LINEUP IS "NONE" (2026-09-08, [constant SKIP_OFFER]),
		# given before the stop reasons are read — to any other order an
		# owed declaration is a required action. The refresh the step's
		# entry ran has already put the table in ATTACKERS mode; the
		# declaration takes it back out, as Done's confirm would.
		if _advance_mode == Advance.SKIP_COMBAT and game.awaiting_attackers \
				and _is_human(game.active_player):
			var refused := game.declare_attackers(game.active_player, [])
			if refused != "":
				# A creature that must attack if able (Nettling Imp): the
				# engine's own words, and the lineup is yours to make.
				_report(refused)
				_cancel_advance()
				break
			_clear_attack_lineup()
			mode = Mode.NORMAL
			_refresh()   # every mode since 2026-10-12 (r1-1): one redraw per step
			continue
		var reason := _advance_stop_reason()
		if reason != "":
			# The order is spent HERE, and the automatic pass must not
			# pick the duel up again in the same phase (see [member
			# _rested_at]). Only when the order actually TRAVELLED: an
			# order refused on the spot took the player nowhere, so
			# there is no arrival to respect and the phase goes back to
			# passing itself once whatever refused it is gone.
			# Nor when nobody gave it (c12 h4-3): the automatic pass
			# reads that phase as it reads any other.
			# Nor for a Done or Go to that stopped for something to answer
			# (issue #19): once the chain is empty the phase runs itself
			# again, as it does when no order stood.
			if _advance_moved and not _advance_automatic and not _answer_stop:
				_rested_at = _phase_key()
			# The original has its own word for a run that halted, and it
			# is not "stopped": @PROMPT_STOPANYWAY (UIStrings.txt:1078).
			# Only said when the duel actually moved — a refused order is
			# not a pause — and never over a prompt the phase itself owns
			# (the discard and damage loops write their own).
			# _note, not _set_prompt: in NORMAL mode _refresh writes the
			# running status line straight over anything _set_prompt left,
			# and this is a MOMENT rather than a state — it should flash
			# and hand the Situation Bar back. (A notice, in the notice's
			# ink: until the follow-up round of 2026-12-15 it wore the
			# refusal's red.)
			# Nor for a stop for something to answer (campaign 2026-12-02,
			# duel F2): the duel has paused nowhere new, and the flash hid
			# the line the computer's reading pause is for — its spell and
			# its target.
			if _advance_moved and mode == Mode.NORMAL and not game.game_over \
					and not _answer_stop:
				_note(paused_message(game.current_step()))
			_cancel_advance()
			break
		if not _is_human(game.priority_player):
			# THE SKIP TAKES THE OPPONENT'S REPLY AT ONCE (2026-09-08,
			# [constant SKIP_OFFER]): the AI seat's dwell is the pace of a
			# turn worth watching, and this is the one walk the owner asked
			# to see nothing of. What it did is read on the next lap — a
			# spell it cast is "something on the chain" and halts the order.
			if _advance_mode == Advance.SKIP_COMBAT \
					and _ais.has(game.priority_player) \
					and _ais[game.priority_player].act(game) != "":
				_refresh()       # its reply drawn before the next lap reads it (r1-1)
				continue
			break                   # the AI's timer takes it from here
		if game.pass_priority(game.priority_player) != "":
			_cancel_advance()
			break
		_refresh()   # every mode since 2026-10-12 (r1-1): one redraw per step
	_advancing = false


## Enter / the old Fast-forward: the manual's **Done**, which p.116 binds to
## Return. Kept under its old name because it is still "take the duel as far
## as it will go"; what changed is that it now honours Stops and stops for a
## fast effect you can afford (docs/duel-todo.md §6.20a).
func _on_pass_turn() -> void:
	if mode != Mode.NORMAL or _toss_active:
		return
	# ...and with the hands folded (campaign 2026-12-02, duel F4), Return
	# is the Done button's one pass, as it is for a respondent: an order
	# cannot run under a folded hand.
	if config.private_hotseat() and (_hotseat_response_seat >= 0 or not _hotseat_revealed):
		_on_pass()
		return
	_order_done_advance()


# ------------------------------------------------------------- popups (X) --

## How many targets the X dialog was told to take (-1 = it did not ask).
## `# Targets:` is the second half of `@DIALOG_FIREBALL` and it decides
## the target slot's count, so it has to survive from the dialog to
## [method _build_target_slots].
var _pending_target_count := -1


## Ask for X on whatever is pending — a spell's own cost, or the cost of
## the activated ability being paid for (Voodoo Doll's {X}{X}, the
## Candelabra's {X}). The window is [FireballDialog], which carries
## `@DIALOG_FIREBALL`'s seven strings and the arithmetic behind them.
##
## The bound is what this seat can ACTUALLY pay, so the dialog can never
## set up a guaranteed refusal. Four things earlier versions got wrong:
##   * **IT IS POTENTIAL MANA, NOT THE FLOATING POOL** — the 2026-09-06
##     playtest: *"Disintegrate makes a dialog and asks for generic mana
##     to put into the spell. However it does not let me tap the lands to
##     put into the spell, or select any mana at the dialog!"* Both halves
##     of that sentence were one bug. Payment comes AFTER the choice in
##     1997 (*"Once you've selected a spell to cast, you must draw enough
##     mana… to power the spell"*, `Duel.hlp`, topic **Hands**), so at the
##     moment this question is asked the pool is EMPTY and the lands are
##     still untapped; a bound read off the pool was therefore 0, the
##     field was 0..0 with nothing to select, and the window is modal
##     ([method _modal_open]) so the lands could not be tapped either.
##     Every {X} spell and every {X} ability in the pool was uncastable by
##     hand — OK paid X = 0 and Disintegrate dealt nothing. The bound is
##     the one the double-click already used: *"ALL of the mana you have
##     available in your pool AND FROM LAND SOURCES"* (`Duel.hlp`, topics
##     **Hands** and **Spells**), which is [method _x_budget].
##   * {X}{X} costs (Part Water, Voodoo Doll) charge x_count mana per
##     point of X — the engine multiplies internally (mtg_game.gd:620,
##     762), so the payable bound must multiply too, or the dialog offers
##     double the X the player can afford.
##   * an ability's X is paid in COLOURED mana when x_color is set
##     (no card in the pool sets one today), which the generic bound can't
##     model — those fall back to the engine's own refusal.
##   * **THE PER-TARGET SURCHARGE (§6.14).** Fireball costs *"{1} more to
##     cast for each target beyond the first"*, and X used to be asked
##     BEFORE targets and priced without them: the dialog offered the
##     whole pool as X, the player then picked a second target, and the
##     cast was refused because the surcharge had nowhere to come from.
##     `@DIALOG_FIREBALL` asks for both in one window precisely so the
##     budget adds up, which is what the extra five strings are for.
func _open_x_dialog() -> void:
	var cost: ManaCost = _pending_card.data.cost
	var label := _pending_card.data.card_name
	var per_target := 0
	if _pending_ability_index >= 0:
		var ability: ActivatedAbility = \
			_pending_card.cur_activated_abilities[_pending_ability_index]
		cost = ability.cost
		label = "%s — %s" % [label, ability.text]
	else:
		per_target = _pending_card.data.extra_cost_per_target
	var per_x: int = maxi(cost.x_count, 1)
	# The BUDGET is in mana, which is what entry 1 asks for: the mana of
	# the largest X this seat can cover on top of the chosen row's bill (or
	# the ability's), from the pool AND from every source it can still
	# tap ([method _x_budget], the engine's own pricing). [member _no_auto_tap]
	# is deliberately NOT excluded, for [method _pending_is_reachable]'s
	# reason — *"the only way to tap a locked land is manually, by clicking
	# on it"* — and this window is answered by hand.
	var budget := _x_budget({})
	if _pending_ability_index < 0 and _pending_card.data.repeated_additional_cost != "":
		budget = _repeat_budget(budget, {})
		label += " — number of additional " + _pending_card.data.repeated_additional_cost + " payments"
	var life_x := _pending_ability_index < 0 and _pending_card.data.additional_life_is_x
	if life_x: budget = maxi(0, game.players[_pending_pid].life)
	# X COUNTS OBJECTS, NOT MANA (Pack 8 — Infernal Harvest's "return X
	# Swamps", Haunting Misery's "exile X creature cards", Firestorm's
	# "discard X cards"): no {X} is printed, X costs no mana at all, and the
	# bound is how many of those objects the seat could pay with
	# (`AdditionalObjectCosts.max_x`, the engine's own count).
	var object_x := _object_x_groups()
	var ask := "Life to pay (X):" if life_x else FireballDialog.ASK_MANA
	if not object_x.is_empty():
		budget = maxi(0, OC.max_x(game, _pending_pid, object_x, _pending_card))
		ask = object_x_prompt(object_x)
	if per_target <= 0:
		# A plain {X} spell: only entries 1 and 2, and the field steps by
		# x_count so every value on it buys a whole point of X.
		budget -= budget % per_x
	# "X TARGETS" ARE BOUNDED BY WHAT EXISTS (H8-7, 2026-10-04 — CR 601.2c:
	# a spell or ability that needs X targets cannot be cast or activated
	# for more than it can find). Firestorm's "discard X cards ... each of
	# X targets" offered every card in hand; Word of Binding's "tap X target
	# creatures" every mana — and the screen then sat on "Select any target
	# (2 so far, max 4)" with nothing left to pick.
	var x_targets := _x_target_ceiling()
	var repeats := _pending_ability_index < 0 \
		and _pending_card.data.repeated_additional_cost != ""
	if x_targets >= 0:
		if life_x or not object_x.is_empty():
			budget = mini(budget, x_targets)          # the field IS X
		elif per_target <= 0 and not repeats:
			budget = mini(budget, x_targets * per_x)  # the field is X's mana
	# A PRINTED {X} THAT ALSO COUNTS OBJECTS (campaign w5-11): Abandon Hope's
	# "As an additional cost to cast this spell, discard X cards", Aether
	# Tide's X creature cards, Scorched Earth's X land cards. The mana bought
	# 34 points of X over a hand of one; the cards decide as much as the mana.
	var object_cap := _object_x_cap()
	if object_cap >= 0 and per_target <= 0 and not repeats and not life_x:
		budget = mini(budget, object_cap * per_x)
	_pending_target_count = -1
	if _x_dialog != null:
		_x_dialog.queue_free()
	_x_dialog = FireballDialog.window(label, budget, per_target,
		_legal_target_ceiling(), per_x, ask)
	_x_spin = _x_dialog.get_meta("mana")
	if life_x or not object_x.is_empty(): _x_spin.value = 0
	_x_dialog.add_button("OK").pressed.connect(_on_x_confirmed)
	_x_dialog.add_button("Cancel").pressed.connect(_on_x_canceled)
	add_child(_x_dialog)
	# Its OK holds the keys (campaign 2026-12-02, duel F7): the table's
	# Return leaves a centre popup to "the dialog's own OK", which had no
	# focus, so a keyboard could not confirm X at all.
	_x_dialog.focus_first_button()


const OC := preload("res://engine/additional_object_costs.gd")


## The pending action's object-cost groups whose count IS X (Pack 8,
## `AdditionalObjectCosts.times_x`), when X counts objects rather than
## mana — the spell prints no {X}. Empty otherwise. A payment row's own
## groups (an alternative cost, CR 118.9) are included for the chosen row.
func _object_x_groups() -> Array:
	var found := _pending_object_groups()
	if found.is_empty() or int(found[0]) > 0 or not OC.uses_x(found[1]):
		return []
	return found[1]


## `[printed x_count, object-cost groups]` of the pending action — the
## ability's, or the spell's with its chosen row's — or `[]` when there is
## no pending action (or its ability has gone).
func _pending_object_groups() -> Array:
	if _pending_card == null:
		return []
	var groups: Array = []
	var printed: ManaCost
	if _pending_ability_index >= 0:
		if _pending_ability_index >= _pending_card.cur_activated_abilities.size():
			return []
		var ability: ActivatedAbility = _pending_card.cur_activated_abilities[_pending_ability_index]
		printed = ability.cost
		groups.append_array(ability.object_costs)
	else:
		printed = _pending_card.data.cost
		groups.append_array(_pending_card.data.object_costs)
		# The ROW's own groups — a buyback's, a granted row's (Pack 9).
		groups.append_array(game.payment_option_for(_pending_pid, _pending_card.data,
			_pending_mode, _pending_card).get("object_costs", []))
	return [printed.x_count, groups]


## The most X a PRINTED {X} may be announced for when the action's object
## costs count X as well (campaign w5-11 — Abandon Hope's "discard X
## cards"): the engine's own count of what the seat could pay with
## (`AdditionalObjectCosts.max_x`). -1 when no object cost counts X, or
## when no {X} is printed — then X counts objects only, and
## [method _object_x_groups] is the window's whole question.
func _object_x_cap() -> int:
	var found := _pending_object_groups()
	if found.is_empty() or int(found[0]) <= 0 or not OC.uses_x(found[1]):
		return -1
	return maxi(0, OC.max_x(game, _pending_pid, found[1], _pending_card))


## The X window's question for an object-counted X: "X — Return a Swamp
## you control for each:" — the cost's own words, so the player knows what
## each point will take.
static func object_x_prompt(groups: Array) -> String:
	for group in groups:
		if not bool(group.get("count_is_x", false)):
			continue
		var verb := String(group.get("operation", "pay")).capitalize()
		return "X — %s %s for each:" % [verb, String(group.get("desc", "object"))]
	return "X:"


## How many legal targets the pending spell's first variable-count slot
## can actually see — the `(max %d)` beside `# Targets:`. *"Any number of
## targets"* is bounded by what exists (CR 601.2c), and offering a count
## the board cannot fill would be the same guaranteed refusal the mana
## bound exists to prevent.
func _legal_target_ceiling() -> int:
	for slot in _pending_slots:
		if int(slot["max"]) < 0:
			var spec: TargetSpec = slot["spec"]
			return maxi(spec.legal_targets(game, _pending_card).size(), 1)
	return 1


## The most X the pending action's "X target …" slots can be filled for —
## the fewest legal targets any of them can see (each wants X distinct
## ones, CR 601.2c) — or -1 when no slot's count is X (H8-7).
func _x_target_ceiling() -> int:
	if _pending_card == null:
		return -1
	var effects: Array = []
	if _pending_ability_index >= 0:
		if _pending_ability_index >= _pending_card.cur_activated_abilities.size():
			return -1
		effects = _pending_card.cur_activated_abilities[_pending_ability_index].effects
	elif not _pending_card.data.is_aura():
		effects = _row_effects(_pending_card, _pending_mode)
	var ceiling := -1
	for e in effects:
		# A rolled "X random targets" (Orcish Catapult) is bounded by the
		# engine's roll, not by the caster (campaign w5-1).
		if e.target_spec == null or not e.target_count_is_x \
				or not e.target_spec.is_supplied_by_caster():
			continue
		var found: int = e.target_spec.legal_targets(game, _pending_card).size()
		ceiling = found if ceiling < 0 else mini(ceiling, found)
	return ceiling


## Backing out of the X question cancels the whole cast, exactly as the
## dialog's own Cancel did when it was an AcceptDialog.
func _on_x_canceled() -> void:
	if _x_dialog != null:
		_x_dialog.dismiss()
		_x_dialog = null
	_on_cancel()


func _on_x_confirmed() -> void:
	if _pending_card == null:
		# The cast this window asked about is gone (the same guard
		# _on_mode_chosen and _on_search_confirmed carry).
		_on_x_canceled()
		return
	var per_x: int = maxi(_pending_card.data.cost.x_count, 1)
	if _pending_ability_index >= 0:
		# THE ABILITY CAN GO WHILE THE WINDOW IS UP. An AI seat's dwell
		# ran on under this dialog until the gap review of 2026-11-10
		# ([method _cast_window_open] holds it now), and the duel still
		# runs on under it at an SGManalink table, so a Titania's Song
		# resolving here empties `cur_activated_abilities` and the index
		# the menu handed us is past its end — which read as an
		# out-of-bounds error instead of a refusal. There is nothing left
		# to activate, so the activation
		# goes the same silent way the vanished card above does; the engine
		# answers the same question with "no such ability".
		if _pending_ability_index >= _pending_card.cur_activated_abilities.size():
			_on_x_canceled()
			return
		per_x = maxi(_pending_card.cur_activated_abilities[
			_pending_ability_index].cost.x_count, 1)
	var mana := int(_x_spin.value)
	var per_target := 0 if _pending_ability_index >= 0 \
		else _pending_card.data.extra_cost_per_target
	if _x_dialog != null and _x_dialog.has_meta("targets"):
		_pending_target_count = int(_x_dialog.get_meta("targets").value)
	# `X cost:` — the generic that is left once the additional targets are
	# paid for, divided by the number of printed `{X}` symbols.
	var seen := FireballDialog.plan(mana, mana,
		maxi(_pending_target_count, 1), per_target, per_x)
	_pending_x = int(seen["x"])
	if _x_dialog != null:
		_x_dialog.dismiss()
		_x_dialog = null
	# Target COUNTS can depend on X ("Untap X target lands", "N damage
	# divided among any number of targets"), and the slots were built
	# before X was known — rebuild them now that it is.
	if _pending_ability_index >= 0:
		_build_ability_slots(
			_pending_card.cur_activated_abilities[_pending_ability_index],
			_pending_x)
	else:
		_build_target_slots(_pending_card.data, _pending_mode)
	_advance_pending()


## The menu lists the permanent's LIVE abilities, not its printed ones:
## the engine indexes cur_mana_abilities / cur_activated_abilities, so
## reading the printed lists both offered abilities a silenced or retyped
## permanent no longer has (a Strip Mine under Blood Moon taps for {R}
## and has lost its sacrifice ability) and shifted the indices out from
## under the engine. Found by the 2026-09 audit.
## [param mana_only] lists the mana abilities and nothing else — what
## [constant Mode.PAYING] wants, where anything but mana would replace the
## cast the player is in the middle of paying for.
func _open_ability_menu(inst: CardInstance, mana_only := false) -> void:
	_ability_menu.clear()
	var actor := _pending_pid if mode == Mode.PAYING else _table_actor()
	var borrowed := inst.controller_id != actor and game.may_tap_foreign_land(actor, inst)
	if borrowed: mana_only = true
	# THE OTHER SEAT'S PERMANENT (campaign w5-7) offers only what its card
	# hands this seat — "any player may activate", "only your opponents
	# may"; its mana is its controller's. And on a seat's own permanent an
	# ability only its opponents may use is greyed, not offered. At a
	# private hotseat the other seat is human too (gap review 2026-11-10,
	# r3-1): its permanent is just as foreign to the seat at the screen.
	var foreign := not borrowed and mode != Mode.PAYING and (not _is_human(inst.controller_id)
		or (config.private_hotseat() and inst.controller_id != actor))
	var who := _foreign_actor() if foreign else inst.controller_id
	var id := 0
	for ability in inst.cur_mana_abilities:
		var made := game.mana_ability_for(actor, inst, id)
		var colors := _colors_to_ask(actor, inst, id)
		for color in (colors if not colors.is_empty() else [0]):
			_ability_menu.add_item(str(made) if color == 0 else str(made.forcing_color(color)),
				id if color == 0 else COLOR_LINE_ID + id * COLOR_LINE_STEP + color)
			_ability_menu.set_item_disabled(-1, inst.zone != ability.activation_zone or foreign
				or (borrowed and not game.may_tap_foreign_land(actor, inst, id))
				or (mode == Mode.PAYING and _pending_mana_conflicts(inst, id)))
		id += 1
	var above := _ability_menu.item_count - id   # the lines the colors added
	if not mana_only:
		for ability in inst.cur_activated_abilities:
			_ability_menu.add_item(ability.text, id)
			var may := _may_activate(who, inst, ability)
			# campaign 2026-10-12 f-duel (r1-3): an ability with nothing to
			# aim at cannot be activated (CR 602.2b, 601.2c) — greyed, as a
			# spell with no target is not lit.
			var aimable := _effects_aimable(ability.effects, inst, ability.cost.has_x)
			_ability_menu.set_item_disabled(above + id, inst.zone != ability.activation_zone or not may
				or not aimable)
			if not may:
				_ability_menu.set_item_tooltip(above + id, "Only your opponents may activate this ability."
					if ability.only_opponents_may_activate else "That ability is not yours to activate.")
			elif not aimable:
				_ability_menu.set_item_tooltip(above + id, NO_TARGET_TOOLTIP)
			for effect in ability.effects:
				if effect.is_regeneration:
					_ability_menu.set_item_tooltip(above + id,
						"Use during the regeneration window, when this creature is dying."
						if game.rules.damage_prevention_window else
						"Activate before lethal damage or destruction. In combat, use the fast-effects window after blockers are declared.")
					break
			id += 1
	if not foreign and not borrowed:
		_offer_takeback_line(inst.controller_id, inst)   # issue #55
	_ability_menu.set_meta("mana_only", mana_only)
	_ability_menu.set_meta("foreign", foreign)
	_ability_menu.set_meta("actor", actor if borrowed or mode == Mode.PAYING else inst.controller_id)
	_ability_menu.set_meta("instance_id", inst.id)
	_ability_menu.set_meta("by_hand", _by_hand_click)   # issue #24: the click's Shift
	_ability_menu.position = Vector2i(_pointer())
	_ability_menu.popup()


## ONE LINE A COLOR (GitHub issue #69): a source whose color is chosen as it
## is tapped (Fellwar Stone, Reflecting Pool) opened a question window, where a
## Taiga or Birds of Paradise offers its colors on this menu. It is the same
## choice, so it is offered the same way. The ids of those lines are past any
## card's abilities and [constant TAKEBACK_LINE_ID]: the ability's index and
## the color in one number.
const COLOR_LINE_ID := 10000
const COLOR_LINE_STEP := 1000


## The colors [param inst]'s mana ability [param index] would ask [param pid]
## to choose from right now; [] when it makes what it makes (one color on
## offer, or an ability with no such choice) or is tapped already.
func _colors_to_ask(pid: int, inst: CardInstance, index: int) -> Array[int]:
	var out: Array[int] = []
	var ability := game.mana_ability_for(pid, inst, index)
	if ability.color_options.is_valid() and not (inst.tapped and ability.taps_source):
		for color in ability.color_options.call(game, inst):
			out.append(int(color))
	if out.size() < 2:
		out.clear()
	return out


## Where the pointer is, for a handler that has no event of its own: the
## click that fired it if one did this frame, else the viewport's answer.
func _pointer() -> Vector2:
	if _click_frame == Engine.get_process_frames():
		return _click_at
	return get_global_mouse_position()


func _on_ability_chosen(id: int) -> void:
	var inst := game.find_instance(_ability_menu.get_meta("instance_id"))
	if inst == null:
		return
	if id == TAKEBACK_LINE_ID:
		_take_tap_back(inst.controller_id, inst)   # issue #55
		return
	var mana_count := inst.cur_mana_abilities.size()
	var chosen := -1
	if id >= COLOR_LINE_ID:   # a color of a source that asks for one (issue #69)
		chosen = (id - COLOR_LINE_ID) % COLOR_LINE_STEP
		id = (id - COLOR_LINE_ID) / COLOR_LINE_STEP
		if id >= mana_count:
			return   # the board changed under the open menu
	if id < mana_count:
		if mode == Mode.PAYING and _pending_mana_conflicts(inst, id):
			return
		if bool(_ability_menu.get_meta("foreign", false)):
			return   # the other seat's mana is its controller's (campaign w5-7)
		if mode == Mode.PAYING:
			_open_payment_bracket()   # campaign w7-5
		_report(_tap_noted(int(_ability_menu.get_meta("actor", inst.controller_id)), inst, id, chosen))
		_flush_refresh()   # r1-1: the mana drawn (and a waiting cast retried) now
		return
	if bool(_ability_menu.get_meta("mana_only", false)):
		return   # the menu offered nothing else; the board changed under it
	var ability_index := id - mana_count
	if ability_index >= inst.cur_activated_abilities.size():
		return   # the board changed under the open menu
	var ability: ActivatedAbility = inst.cur_activated_abilities[ability_index]
	# NOR ONE THE MENU GREYED AS NOT THIS SEAT'S (gap review 2026-11-10,
	# r3-1): the same question [method _open_ability_menu] asked of it.
	var who := _foreign_actor() if bool(_ability_menu.get_meta("foreign", false)) \
		else inst.controller_id
	if not _may_activate(who, inst, ability):
		return
	# campaign 2026-10-12 f-duel (r1-3): chosen although greyed (a menu the
	# board changed under, a pad, a script) — refused with the reason
	# before anything is pending or paid, the way a spell is.
	if not _effects_aimable(ability.effects, inst, ability.cost.has_x):
		_report(NO_TARGET_PROMPT % inst.data.card_name)
		return
	# WHO PAYS an "any player may" ability: the seat at the screen, either
	# human's at a hotseat (the bug campaign c12, h4-4) — read BEFORE the
	# activation is pending, because a pending card is what [method
	# _private_decision_seat] answers first, and it would answer with the
	# card's controller (the enemy's Mercenaries paid for by the enemy).
	var payer := _viewing_seat()
	_pending_card = inst
	_pending_ability_index = ability_index
	_pending_pid = inst.owner_id if inst.zone == Mtg.Zone.GRAVEYARD else inst.controller_id
	if ability.any_player_may_activate or ability.only_opponents_may_activate:
		_pending_pid = payer
	elif ability.only_owner_may_activate: _pending_pid = inst.owner_id
	_by_hand = _wants_mana_by_hand(bool(_ability_menu.get_meta("by_hand", false)))   # issue #24
	_pending_specs = ability.target_specs()
	_build_ability_slots(ability)
	_pending_targets = []
	_pending_x = 0
	# An ability's X needs asking for exactly like a spell's — without
	# this the player silently paid X=0 and Voodoo Doll fired for free
	# (found by the 2026-09 audit).
	if ability.cost.has_x:
		_open_x_dialog()
	else:
		_advance_pending()


# ================================================================== refresh --

## Rebuild the whole board from engine state. Full rebuild is deliberate:
## at duel scale (tens of cards) it is instant, and it can never drift out
## of sync with the engine — the classic immediate-mode trade documented in
## the design doc.
## The turn this screen last drew, and whose it was — the pair that says
## whether an EXTRA TURN just happened. See [method _watch_for_extra_turn].
var _drawn_turn := -1
var _drawn_active := -1


## SAY WHEN A TURN REPEATS, because the game already knows and the player
## cannot tell.
##
## Time Walk and Time Vault are both in this pool and both implemented, so
## an opponent taking a second turn in a row is CORRECT — and it reads
## exactly like a bug from the other side of the table: the AI attacks,
## the turn appears to end, and it attacks again (reported 2026-09-05,
## "like a new immediate turn"). The engine writes "%s takes an extra
## turn!" to its log and this screen has no log pane, so the one sentence
## that would have explained it went nowhere.
##
## DETECTED STRUCTURALLY rather than by matching that sentence: the same
## player active on two consecutive turn numbers IS an extra turn, however
## it was granted, so a card added later is covered without anyone
## remembering to.
func _watch_for_extra_turn() -> void:
	if game.turn_number != _drawn_turn:
		if _drawn_turn > 0 and game.active_player == _drawn_active:
			_note("%s takes an extra turn!"
				% game.players[game.active_player].player_name)
		_drawn_turn = game.turn_number
		_drawn_active = game.active_player


# --- campaign 2026-10-12 f-duel: one redraw per frame (r1-1) ---
#
# ONE REDRAW PER FRAME, IN EVERY MODE. The engine announces `state_changed`
# from dozens of places, and one action can announce it dozens of times —
# an AI paying a big X one land at a time announces every tap. Outside
# private hotseat this screen used to rebuild the whole board on EVERY
# announcement, inside the one frame: 51 full rebuilds for one Fireball
# paid with 24 Mountains, a multi-second freeze, and every replaced
# generation of widgets alive until the frame ended (+430 MB on the r1
# hunter's replay — out-of-memory territory on a 1 GB handheld). And
# because [method _refresh] ends by driving the standing orders, the
# automatic pass could fire from INSIDE an engine resolution that had
# announced itself halfway.
#
# Private hotseat already drew this way; now every mode does. An
# announcement marks the table stale and asks for ONE redraw at the end
# of the frame. The screen's own handlers (a click, a key, the AI's timer)
# still redraw at once after the call they made, and that redraw clears
# the mark, so the frame's deferred one is skipped when nothing moved
# since. Engine drivers that are not the screen — a network view arriving,
# a test's direct call — are drawn by the end of the frame.

## Full redraws so far — a plain counter, for the tests and the timing
## probes (one AI action should cost one or two).
var refresh_count := 0
## An engine announcement this screen has not drawn yet.
var _state_dirty := false
## The end-of-frame redraw is already asked for.
var _refresh_pending := false


func _on_engine_state_changed() -> void:
	if ThinkGate.hold(_on_engine_state_changed):
		return
	_verdicts.clear()   # the engine moved: every kept verdict is stale
	# Some effects emit state halfway through resolving (draws, payments,
	# recalculation). A shortcut must not pass priority from that signal.
	if _hotseat_passing:
		return
	_state_dirty = true
	if _refresh_pending:
		return
	_refresh_pending = true
	_refresh_after_engine.call_deferred()


func _refresh_after_engine() -> void:
	_refresh_pending = false
	if _thinking:
		_state_dirty = true
		return
	# A slow decision's redraw waits for the next frame ([method _ai_step]).
	if _state_dirty and not _redraw_next_frame:
		_refresh()


## Draw NOW whatever the engine announced since the last redraw: the end
## of a click the screen handled itself, so the player sees the answer
## before the handler returns. A no-op when the handler already redrew.
func _flush_refresh() -> void:
	if _state_dirty:
		_refresh()
# --- end campaign 2026-10-12 f-duel (r1-1) ---


## A DECLARATION THE ENGINE NOW DEMANDS OUTRANKS A CAST LEFT HANGING
## (2026-10-03). A player may start a cast while the other seat still
## holds priority ([method _click_hand_card] lets them aim during the
## other seat's beat), and an AI's dwell runs on under the X question —
## so the engine can begin waiting on THIS seat's attackers, blockers,
## discard or damage division with a cast still pending here. No seat
## has priority inside a declaration, so the cast could never be
## submitted; [method _refresh] used to switch the mode over it all the
## same, and once the declaration was made the table stood in NORMAL
## with a ghost cast — the crosshair still up, the automatic pass and the
## double-click auto-cast dead (both refuse while `_pending_card` is
## set), Cancel hidden and Escape opening the Pause window. Called just
## before each forced mode: the cast's windows close and the cast goes,
## exactly as Cancel would take it (mana already drawn stays in the pool),
## and a graveyard view open for its target goes with it — the
## declaration needs the table.
func _drop_cast_for_declaration() -> void:
	if _x_dialog != null:
		_x_dialog.dismiss()
		_x_dialog = null
	_close_search_dialog()
	if _pending_card != null:
		_clear_pending()
		if graveyard_is_open():
			_close_graveyard()


func _refresh() -> void:
	# OUT OF THE TREE, NOTHING TO DRAW AND NO CLOCK (hunt of 2026-10-21): a
	# scene change takes this screen out at once and frees it at the end
	# of the frame, and a refresh deferred to that frame's end (the Done
	# driver's, the AI's last act) ran in between — its widgets asked for
	# a viewport they no longer had and the AI's dwell for a missing tree.
	if game == null or _hotseat_passing or not is_inside_tree():
		return
	# The computer is thinking on its own thread: the game is its until the
	# decision is over, and the redraw after it draws this one too.
	if _thinking:
		_state_dirty = true
		return
	# A card's coin has yet to land: the table keeps the moment before the
	# flip, and is drawn when it has ([method DuelTableNotices.holds_table]).
	if _table_notices != null and _table_notices.holds_table():
		_state_dirty = true
		return
	# campaign 2026-10-12 f-duel (r1-1): this redraw reads the engine as it
	# stands now, so an end-of-frame redraw already asked for is not needed
	# unless something announces itself after this line.
	_state_dirty = false
	_redraw_next_frame = false
	refresh_count += 1
	var perf_start := PerfLog.now()
	_settle_hotseat_priority()
	_sync_hotseat()
	_effect_cards_on = EffectCards.shown()   # `Show invisible effects`, read once a redraw
	_sync_window_close()   # smoothness 2026-12-07, duel 6
	_note_chain_held()   # campaign 2026-12-02, duel F1
	_show_waiting_reveals()
	_drop_departed_mana_marks()
	if _spectator_hands():
		# [QoL] Both demo hands stay open. Following priority made them
		# alternately fold and unfold on every pass, obscuring the game.
		hidden_hands.clear()
	_watch_for_extra_turn()
	# THE CHOICE OVERLAY (§1.3): the engine holds a resolution open the
	# moment it finds a question this seat has not answered, and it can do
	# that from ANY driver — a pass, a Done order, the AI's own turn — so
	# the overlay is raised here rather than at any one call site.
	if Subgame.holding(game) != null:
		SubgameTable.open(self)   # held on a sub-battle: its table, not a question
	elif game.awaiting_choice != null:
		_open_choice_overlay()
	else:
		_close_choice_overlay()
	# Auto-enter combat modes when the engine is waiting on a HUMAN
	# declaration (the AI's own declarations run through its timer).
	if not game.awaiting_attackers:
		_no_attackers_declared = false   # sduel-5: the lineup it was for is answered
	if game.awaiting_attackers and mode != Mode.ATTACKERS \
			and _is_human(game.active_player) and (_declaring_no_attackers \
				or _no_attackers_sent() or (_nothing_can_attack() and _declare_no_attackers())):
		pass   # declared for the player: nothing could attack (sduel-5)
	elif game.awaiting_attackers and mode != Mode.ATTACKERS \
			and _is_human(game.active_player):
		_drop_cast_for_declaration()
		mode = Mode.ATTACKERS
		_clear_attack_lineup()
		# The 1997 line, verbatim — @PROMPT_MAIN entry 5, UIStrings.txt:1063,
		# full stop included. What stood here was ours, and it borrowed the
		# "?..." form: that form belongs to @PROMPT_FASTEFFECTS and to
		# nothing else, so using it here invented a question the game never
		# asks (docs/glossary-1997.md).
		_set_prompt("Combat phase: Choose attackers.")
	elif game.awaiting_blockers and mode != Mode.BLOCKERS \
			and _is_human(game.block_chooser()) and (_declaring_no_blockers \
				or (_nothing_can_block() and _declare_no_blockers())):
		pass   # declared for the player: nothing could block (campaign w5-9)
	elif game.awaiting_blockers and mode != Mode.BLOCKERS \
			and _is_human(game.block_chooser()):
		_drop_cast_for_declaration()
		mode = Mode.BLOCKERS
		_block_map = {}
		_selected_blocker = -1
		# @PROMPT_MAIN entry 8.
		_set_prompt("Combat phase: Choose blockers.")
	# ...and DROP a declaration the engine has stopped waiting for (§3.5,
	# s30 duel.go:1629-1656, which clears pendingAttackers the moment the
	# declare-attackers step ends and pendingBlockers/selectedBlocker when
	# the blockers prompt ends). We used to clear only on confirm or cancel,
	# so a step advanced by anything else left stale selections on screen —
	# and now they would put phantom creatures in the Combat window as well
	# as phantom arrows on the board.
	#
	# THE ENGINE'S WAIT DECIDES, NOT THE STEP (issue #53): a declaration its
	# own question completed leaves the duel in the same step, waiting for
	# nothing — and a lineup still up there could be neither declared nor
	# left. A mode that asks for what the engine no longer waits for goes.
	elif mode == Mode.ATTACKERS and (not game.awaiting_attackers \
			or game.current_step() != Mtg.Step.DECLARE_ATTACKERS):
		_clear_attack_lineup()
		mode = Mode.NORMAL
	elif mode == Mode.BLOCKERS and (not game.awaiting_blockers \
			or game.current_step() != Mtg.Step.DECLARE_BLOCKERS):
		_block_map = {}
		_selected_blocker = -1
		mode = Mode.NORMAL
	# THE DISCARD PHASE (§1.1) and THE DAMAGE DIVISION (§1.4): two more
	# moments the engine now HOLDS OPEN for the player instead of answering
	# for them, entered and left the same way the declarations are.
	elif game.awaiting_discard and mode != Mode.DISCARD \
			and _is_human(game.active_player):
		_drop_cast_for_declaration()
		mode = Mode.DISCARD
		_discard_picks = []
		_set_prompt(_discard_prompt())
	elif game.awaiting_damage_assignment and mode != Mode.DAMAGE \
			and _is_human(int(game.damage_assignment_request().get("assigner", -1))):
		_drop_cast_for_declaration()
		mode = Mode.DAMAGE
		_damage_picks = {}
		_set_prompt(_damage_prompt())
	elif mode == Mode.DISCARD and not game.awaiting_discard:
		_discard_picks = []
		mode = Mode.NORMAL
	elif mode == Mode.DAMAGE and not game.awaiting_damage_assignment:
		_damage_picks = {}
		mode = Mode.NORMAL
	# A double-click held by a mana question finishes once it is answered
	# — see [method _resume_auto_tap] — and a cast HELD OPEN for its mana
	# (Mode.PAYING) is re-offered the moment the pool moves — see
	# [method _retry_payment].
	if _aside_waits_question and game.awaiting_choice == null:
		_return_mana_aside()   # issue #24: the held cast's question is answered
	_resume_auto_tap()
	_retry_payment()
	_release_held_cast()
	_maybe_schedule_ai()
	_begin_verdicts()   # one verdict per card and ability from here on

	for pid in 2:
		# THE TWO FACES OF ONE PANEL (§6.5). Face up, the register shows
		# the duelist and no number — *"click on the face instead of a
		# card"* — and the flip back happens on its own the moment nothing
		# can target a player any more.
		if _protection_badges.size() == 2 and _protection_badges[pid] != null:
			_protection_badges[pid].present(game.players[pid].player_name, game.player_damage_effects(pid))
		var face_up := _face_shown(pid)
		_dress_life_panel(pid, face_up)
		# The original's huge life NUMERAL (s30 drawLife: 64px text) —
		# through _shown_life, which lets the dying total COUNT DOWN
		# instead of jumping (§2.7).
		_life_buttons[pid].text = "" if face_up else _register_text(pid)
		_life_buttons[pid].tooltip_text = _life_cue(pid)
		# The life this refresh painted, remembered so the death animation
		# knows where to count DOWN FROM. It is one refresh behind the
		# engine by construction: MtgGame deals the lethal damage, then
		# emits game_ended, and only then emits state_changed — so when
		# _on_game_over runs, this still holds the life the player had
		# before the blow, which is exactly s30's `prev.State`.
		if not _life_countdown.has(pid):
			_last_life[pid] = game.players[pid].life
		# The poison clock, shown only once a counter lands (CR 704.5c).
		if _poison_labels.size() == 2 and _poison_labels[pid] != null:
			var venom: int = game.players[pid].poison
			_poison_labels[pid].visible = venom > 0
			_poison_labels[pid].text = "%d/10" % venom
			if _poison_marks.size() == 2 and _poison_marks[pid] != null:
				_poison_marks[pid].count = venom
		if _lib_labels.size() == 2 and _lib_labels[pid] != null:
			var left_in_library: int = game.players[pid].library.size()
			_lib_labels[pid].text = str(left_in_library)
			# ...and the pile gets THINNER as it empties, which is the
			# readout `Duel.hlp` says the original relied on.
			_dress_deck_stack(pid, left_in_library)
		if _grave_labels.size() == 2 and _grave_labels[pid] != null:
			var pile := game.players[pid].graveyard
			# Quiet while the pile is empty, exactly as the exile count
			# beside it is: a "0" written across the red skull plate is
			# noise, and the empty plate already says "empty".
			_grave_labels[pid].text = "" if pile.is_empty() \
				else "%d" % pile.size()
			if _grave_icons.size() == 2 and _grave_icons[pid] != null:
				var top_face: Texture2D = null
				if not pile.is_empty():
					var top: CardInstance = pile[-1]
					top_face = GameSkin.card_scan(top.data.card_name)
					if top_face == null:
						top_face = GameSkin.card_art(top.data.card_name)
				if top_face == null:
					top_face = GameSkin.texture(
						"grave_panel_" + config.panel_colors[pid])
				_grave_icons[pid].texture = top_face
				# The names ride the PLATE's tooltip now, the way the exile
				# plate's do: the count is a MOUSE_FILTER_IGNORE child of
				# the plate, so a tooltip on it could never be reached.
				_grave_icons[pid].tooltip_text = _grave_tooltip(pid)
		# THE EXILE PILE, right of the graveyard and read exactly the same
		# way: its top card when it holds one, its own empty plate when it
		# does not.
		if _exile_icons.size() == 2 and _exile_icons[pid] != null:
			var gone := game.players[pid].exile
			var exile_face: Texture2D = null
			if not gone.is_empty():
				var top_gone: CardInstance = gone[-1]
				# A card exiled FACE DOWN (Knowledge Vault) shows nothing:
				# nobody may look at it, so the pile keeps its plate.
				if _may_show_face(top_gone):   # c12 h4-6: and only after Show hand
					exile_face = GameSkin.card_scan(top_gone.data.card_name)
					if exile_face == null:
						exile_face = GameSkin.card_art(top_gone.data.card_name)
			if exile_face == null:
				exile_face = ExilePlate.plate(config.panel_colors[pid])
			_exile_icons[pid].texture = exile_face
			_exile_icons[pid].tooltip_text = _exile_tooltip(pid)
			if _exile_labels.size() == 2 and _exile_labels[pid] != null:
				# An empty pile — which most duels' is — stays quiet.
				_exile_labels[pid].text = "" if gone.is_empty() \
					else "%d" % gone.size()
		# §1.2: ring a pile that holds a legal target for the pending cast.
		if _grave_rings.size() == 2 and _grave_rings[pid] != null:
			_grave_rings[pid].visible = _pile_holds_a_target(pid)
		# Mana pool counts beside the painted symbols (s30 drawManaPool).
		# total_of, NOT amount_of: the latter counts only UNRESTRICTED
		# mana, so tapping Mishra's Workshop floated three colourless and
		# the panel still read all zeroes (2026-09 audit).
		if _mana_labels.size() == 2 and _mana_labels[pid] is Dictionary:
			var pool: ManaPool = game.players[pid].mana_pool
			# While a cast paid by hand waits (issue #24), the panel shows
			# the mana not yet given to it, and says it can be clicked.
			var picking := _picks_from_pool(pid)
			for color in _mana_labels[pid]:
				_mana_labels[pid][color].text = str(pool.aside_of(color) if picking
					else pool.total_of(color))
			var rows: Dictionary = _mana_labels[pid]
			if not rows.is_empty():
				((rows.values()[0] as Label).get_parent() as Control).tooltip_text = \
					POOL_PICK_TOOLTIP if picking else ""
		_light_pool_frames()
	if _phase_bar != null:
		# "First and foremost, the current phase is always highlighted"
		# (manual p.116) — the highlight is the ONLY current-phase cue; the
		# red dots belong to the Stops.
		_phase_bar.set_state(
			PhaseStops.half_for_seat(game.active_player, _human_seat()),
			_phase_icon_slot(game.current_step()))
		_phase_bar.refresh_stops()
	# The status line owns the message bar whenever no interaction or
	# flashed refusal claims it (s30's statusMessage/warningMsg split).
	if mode == Mode.NORMAL and _pending_card == null \
			and Time.get_ticks_msec() >= _flash_until_ms:
		_write_prompt(_status_message())
		_clear_warning_ink()
	if question_folded() and game.awaiting_choice != null:
		_write_prompt(_folded_words(), true)
	# Done doubles as the declaration Confirm (the original has no
	# separate buttons); light it up when it's the thing to click (§3.7).
	_pass_button.modulate = DONE_LIT if _done_applies() else Color.WHITE
	# ...and Cancel appears beside it only when there is something to
	# cancel — *"a Done button, a Cancel button, or both, depending on the
	# situation"* (§6.11).
	if _cancel_button != null:
		_cancel_button.visible = _can_cancel()
		_cancel_button.tooltip_text = "Cancel" + Controls.hint("duel_cancel") \
			+ Controls.pad_hint("duel_second")
	# ...and at the beginning of your own combat Done says `Begin` and
	# Skip stands beside it (2026-09-08, [constant SKIP_OFFER]).
	var offer := _skip_offer_applies()
	var folded := question_folded()   # issue #67
	_pass_button.text = ANSWER_WORD if folded else ("Begin" if offer else "Done")
	_pass_button.tooltip_text = ("Back to the question" if folded \
		else ("Begin combat" if offer else "Pass priority")) \
		+ Controls.hint("duel_space") + Controls.pad_hint("duel_done")
	if _skip_button != null:
		_skip_button.visible = offer
		_skip_button.tooltip_text = "Skip combat: straight to the second main phase" \
			+ Controls.hint("duel_second") + Controls.pad_hint("duel_second")
	# The table-wide toggle reads back the per-territory flags the menu
	# entries set. no_signal, or setting it here would re-enter the handler
	# that set the flags in the first place.
	if _arrange_button != null:
		_arrange_button.set_arranged(_arranged[0] and _arranged[1])

	# THE SPELL FLIGHT (§2.4) reads the chain BEFORE the rebuild, for two
	# reasons: its source rect is where the card was drawn LAST frame, and
	# the widgets built below have to know which cards are in the air so
	# they can leave them out (s30's `spellIsAnimating`).
	if _flight != null:
		_flight.note(game)
	# The Combat Bar and the Combat window resolve FIRST: the window takes
	# the creatures in combat out of their territories, so the board rebuild
	# below has to know what it is holding.
	_update_combat()
	_rebuild_stack()
	for pid in 2:
		_rebuild_field(pid)
	_rebuild_hand(1, _hand_rows[0])
	_rebuild_hand(0, _hand_rows[1])
	_update_arrows()
	_update_block_need_marks()   # pblock B1
	_update_damage_markers()
	_update_effect_cards()
	_repopulate_graveyard()
	if _upright != null:
		_upright.refreshed()   # campaign 2026-12-18: the upright table's own
	PerfLog.span("screen refresh", perf_start)
	# LAST: a standing Run to / Done order takes the duel as far as it can.
	# Here rather than in a blocking loop of its own, so that a run waiting
	# on an AI seat resumes the moment its pacing timer moves the game.
	_drive_advance()
	_end_verdicts()
	PadTable.tell(self)


## Where a spell that left the chain WITHOUT becoming a permanent went:
## its owner's graveyard pile (§2.4). s30 falls back the same way
## (`spellAnimationDestination` — the battlefield slot if there is one,
## otherwise the graveyard rect).
func _graveyard_rect(pid: int) -> Rect2:
	if _grave_icons.size() != 2 or _grave_icons[pid] == null:
		return Rect2()
	return TargetArrows.anchor_rect(_grave_icons[pid])


## Does [param pid]'s graveyard, exile or ante hold anything the pending
## cast could legally take? What rings the pile, and the only cue the
## player gets that the answer is not on the battlefield (§1.2).
func _pile_holds_a_target(pid: int) -> bool:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return false
	var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
	for zone in [game.players[pid].graveyard, game.players[pid].exile,
			game.players[pid].ante]:
		for inst in zone:
			if _aim_legal(spec, TargetRef.card(inst)):
				return true
	return false


## The exile pile's hover text: the zone's own 1997 name and what is in it.
## A face-down card (Knowledge Vault) is listed but never named — nobody
## may look at it.
##
## IN THE TABLE'S WORDS (campaign 2026-12-18, oduel D3): `out-of-play
## cards` under the 1997 rules preset, `exiled cards (out of play)` under
## the modern ones ([method ExilePlate.hover]) — and the stand-in plate
## without the skin is named to match as the hover text is written.
func _exile_tooltip(pid: int) -> String:
	var whose := config.seat_name(pid) + "'s" if config.private_hotseat() \
		else ("Your" if pid == _human_seat() else config.seat_name(pid) + "'s")
	if _exile_icons.size() == 2:
		ExilePlate.name_bare_plate(_exile_icons[pid], game)
	var names := PackedStringArray()
	for card in game.players[pid].exile:
		# c12 h4-6: [method _may_show_face], so not before Show hand.
		names.append(card.data.card_name if _may_show_face(card) else "(face down)")
	return ExilePlate.hover(game, whose, names)


## The graveyard plate's tooltip — the twin of [method _exile_tooltip].
## The card names used to hang on the count Label instead, and a Label is
## MOUSE_FILTER_IGNORE by default, so nothing could ever reach them.
func _grave_tooltip(pid: int) -> String:
	var whose := config.seat_name(pid) + "'s" if config.private_hotseat() \
		else ("Your" if pid == _human_seat() else config.seat_name(pid) + "'s")
	var pile := game.players[pid].graveyard
	if pile.is_empty():
		return "%s graveyard — empty" % whose
	var names := PackedStringArray()
	for dead in pile:
		names.append(dead.data.card_name)
	return "%s graveyard\n%s" % [whose, "\n".join(names)]


# =================================================== the combat furniture --

## Forced decisions belong to their rule-defined seat. Otherwise private
## hotseat follows the turn player (or an explicit interjection). Otherwise
## this is the rules decision/priority seat, not a spectator visibility gate.
func _private_decision_seat() -> int:
	if game.awaiting_choice != null:
		return game.awaiting_choice.pid
	if game.awaiting_damage_assignment:
		return int(game.damage_assignment_request().get("assigner", game.active_player))
	if game.awaiting_discard or game.awaiting_attackers:
		return game.active_player
	if game.awaiting_blockers:
		return game.block_chooser()
	if _pending_card != null:
		return _pending_pid
	if config.private_hotseat():
		if _hotseat_response_turn == [game.turn_number, game.active_player] \
				and _hotseat_response_seat >= 0:
			return _hotseat_response_seat
		return game.active_player
	return game.priority_player


func _hotseat_required_decision() -> bool:
	return game.awaiting_choice != null or game.awaiting_attackers \
		or game.awaiting_blockers or game.awaiting_discard or game.awaiting_damage_assignment


## Routine opponent passes are agreed shortcuts in this local mode. Never
## inspect either hand to decide whether to pass, answer mandatory choices,
## or change priority directly. The current player still clicks Done; a
## verbal response must use Opponent BEFORE that click resolves/advances.
func _settle_hotseat_priority() -> void:
	if not config.private_hotseat() or _toss_active or game.turn_number == 0:
		return
	if _hotseat_response_turn != [game.turn_number, game.active_player]:
		_hotseat_response_seat = -1
		_hotseat_response_turn = []
	_hotseat_passing = true
	# Normally one pass. Recheck after resolution: it may owe a choice,
	# start a new turn, or end the game. Nested state signals never draw
	# the transient priority recipient and never recurse into this driver.
	for _i in 8:
		if game.game_over or _hotseat_required_decision() or _pending_card != null:
			break
		if game.priority_player == _private_decision_seat():
			break
		if game.pass_priority(game.priority_player) != "":
			break
	_hotseat_passing = false


func _hotseat_can_interject() -> bool:
	return config.private_hotseat() and not _toss_active and not game.game_over \
		and game.turn_number > 0 and mode == Mode.NORMAL and _pending_card == null \
		and not _modal_open() and not _hotseat_required_decision()


func _request_hotseat_opponent(pid: int) -> void:
	if not _hotseat_can_interject() or pid != _hotseat_seat:
		return
	_cancel_advance()
	_rested_at = _phase_key()
	if pid != game.active_player:
		_on_pass()
		return
	_hotseat_response_seat = game.opponent_of(pid)
	_hotseat_response_turn = [game.turn_number, game.active_player]
	_refresh()


func _spectator_hands() -> bool:
	return config.is_ai(0) and config.is_ai(1)


func _private_view_key() -> Array:
	return [_private_decision_seat(), game.turn_number, game.active_player]


func _may_see_hand(pid: int) -> bool:
	if game != null and game.players[pid].hand_revealed: return true
	if not config.private_hotseat():
		return not hidden_hands.has(pid)
	return _hotseat_revealed and pid == _hotseat_seat and _hotseat_key == _private_view_key()


func _conceal_private_views() -> void:
	if _card_preview != null:
		_card_preview.show_back()
	# A seat's own look goes when its hand does (the public ones may stay,
	# but they share the window, so it goes whole).
	if _reveal_private:
		_close_reveal_window()
	_close_choice_overlay()
	for popup in [_card_menu, _ability_menu, _library_menu]:
		if popup != null:
			popup.hide()
	_drop_lifted_card()


func _sync_hotseat() -> void:
	if not config.private_hotseat():
		return
	var key := _private_view_key()
	if key != _hotseat_key:
		_hotseat_key = key
		_hotseat_seat = int(key[0])
		_hotseat_revealed = false
		_cancel_advance()
		_conceal_private_views()
	hidden_hands.assign([1 - _hotseat_seat] if _hotseat_revealed else [0, 1])


func _toggle_hotseat_hand(pid: int) -> void:
	if not config.private_hotseat() or _toss_active or game.game_over:
		return
	_sync_hotseat()
	if pid != _hotseat_seat:
		return
	_hotseat_revealed = not _hotseat_revealed
	if not _hotseat_revealed:
		# Unannounced cast pickers can expose hand cards too. Close those
		# without spending anything; an engine-owned choice remains pending.
		if _pending_card != null and game.awaiting_choice == null:
			if _search_dialog != null:
				_search_dialog.hide()
			_close_search_dialog()
			if _x_dialog != null:
				_x_dialog.hide()
				_x_dialog.dismiss()
				_x_dialog = null
			_clear_pending()
		_conceal_private_views()
	_refresh()


## The other seat's window in ordinary play (against the computer, or a
## remote player): the player's own StackHand wearing the opponent's word
## and colour, bar-only while the hand is hidden, at its own saved corner.
func _make_opponent_hand() -> StackHand:
	var hand := StackHand.new()
	hand.title_word = OPPONENT_HAND_WORD
	hand.settings_key = "opp_hand_stack_pos"
	hand.bar_only_when_hidden = true
	hand.position = Settings.opp_hand_stack_pos()
	hand.set_deck_color(config.panel_colors[1])
	return hand


func _make_hotseat_hand(pid: int) -> HotseatHand:
	var hand := HotseatHand.new()
	hand.seat = pid
	hand.pinned = false
	hand.spectator = _spectator_hands()
	hand.set_deck_color(config.panel_colors[pid])
	hand.size_flags_horizontal = Control.SIZE_SHRINK_END
	hand.visibility_toggled.connect(_toggle_hotseat_hand.bind(pid))
	hand.opponent_requested.connect(_request_hotseat_opponent.bind(pid))
	return hand


## Reference seat for player-relative UI. With no human (a demo), keep
## seat 0: the battlefield and sidebar put that seat at the bottom.
## Falling through to seat 1 reversed the phase strip and combat lanes.
## This is a viewing perspective, not control permission; use _is_human
## when deciding whether the spectator may take an action.
func _human_seat() -> int:
	return 1 if not _is_human(0) and _is_human(1) else 0


## THE SEAT THE SCREEN IS SERVING — not the perspective it draws from.
## [method _human_seat] is a viewing perspective and is ALWAYS seat 0 at a
## private hotseat, so anything a rule shows to ONE player, or lets ONE
## player act on, has to ask this instead: a face-down exiled card only
## its exiler may look at (Gustha's Scepter), a graveyard ability only its
## owner may activate (Ashen Ghoul), a card exile gave one player leave to
## play (Ice Cauldron). Reading `_human_seat()` there named the top seat's
## secret to the bottom seat and refused the top seat its own ability.
##
## WHENEVER BOTH SEATS ARE HUMAN, not only at a private hotseat (the bug
## campaign c12, h4-4): a Test hands duel with two humans is an OPEN
## hotseat ([method DuelConfig.for_test] never makes a private one), and
## there every `private_hotseat() ? decision seat : human seat` read seat
## 1 as seat 0 — on seat 1's turn the trample spill went to seat 1's own
## life, the life menu's two `Target` entries swapped, and Done, the
## graveyard view and an "any player may" ability all served seat 0. This
## is the one read all of them make now. Against the computer, at an
## SGManalink table and in a demo it is [method _human_seat] as before.
func _viewing_seat() -> int:
	if game != null and config != null and _is_human(0) and _is_human(1):
		return _private_decision_seat()
	return _human_seat()


## The board's rectangle — both halves together. The Combat window is laid
## out inside it so it never rides over the sidebar or the Phase Bar.
func _board_area() -> Rect2:
	var area := Rect2()
	for pid in 2:
		var rows: Control = _half_rows[pid]
		if rows == null or rows.get_parent() == null:
			continue
		var half: Rect2 = (rows.get_parent() as Control).get_global_rect()
		if half.size.x <= 0.0 or half.size.y <= 0.0:
			continue        # not laid out yet (boot, or a hidden screen)
		area = half if area.size == Vector2.ZERO else area.merge(half)
	if area.size == Vector2.ZERO:
		area = get_global_rect()
	return area


## THE LINEUP the Combat window holds: `[attacker_ids, blocker_ids]`.
##
## Attackers are the engine's own declarations plus whatever the player has
## added and not yet submitted; blockers likewise, plus the one creature
## picked but not yet pointed at an attacker (it is already out of the
## territory and waiting — "To make one of your creatures a blocker, click
## on it", manual p.127). Both lists follow their controller's battlefield
## order, so a lineup never reshuffles itself as it grows.
func _combat_lineup() -> Array:
	var attacker_ids: Array = []
	var blocker_ids: Array = []
	if game == null or not CombatBar.covers_step(game.current_step()):
		return [attacker_ids, blocker_ids]
	var attacking := game.active_player
	var defending := game.opponent_of(attacking)
	for inst in game.players[attacking].battlefield:
		if game.combat.attackers.has(inst.id) \
				or (mode == Mode.ATTACKERS and _selected_attackers.has(inst.id)):
			attacker_ids.append(inst.id)
	for inst in game.players[defending].battlefield:
		if game.combat.blocks.has(inst.id) or _block_map.has(inst.id) \
				or inst.id == _selected_blocker:
			blocker_ids.append(inst.id)
	return [attacker_ids, blocker_ids]


## Card ids the Combat window is currently showing — `_rebuild_field` skips
## these, because in the original a creature in combat is IN THE WINDOW and
## not also in its territory (see combat_window.gd). Empty while the window
## is closed or minimised.
var _windowed_ids: Dictionary = {}


## Swap the Phase Bar for the Combat Bar, and open, fill, or close the
## Combat window. Runs BEFORE the board rebuild so `_windowed_ids` is
## already right when `_rebuild_field` asks.
func _update_combat() -> void:
	var step: int = game.current_step()
	var in_combat := CombatBar.covers_step(step)
	# THE BAR FOLLOWS THE ATTACK, NOT THE PHASE (the owner's playtest,
	# 2026-09-03: *"If no attackers are declared the combat subphases
	# should not show"*). `Duel.hlp`, topic **Combat Bar**: it *"appears
	# during an ATTACK"* — see [method CombatBar.shows_attack], which is
	# the whole of the evidence. With no attack the Phase Bar stays up and
	# its combat icon carries the phase, exactly as it does for every other
	# phase the duel walks through without stopping.
	var attacking := CombatBar.shows_attack(step, game.awaiting_attackers,
		game.combat.attackers.size())
	if not in_combat:
		# A fresh attack always opens its window (manual p.126).
		_combat_minimized = false
	if _combat_bar != null and _phase_bar != null:
		# "the Combat Bar takes the place of the Phase Bar" — one column,
		# one bar visible at a time.
		_combat_bar.visible = attacking
		_phase_bar.visible = not attacking
		if attacking:
			# The sheet's BLUE half is the player's own attack and the GOLD
			# half the opponent's — the Phase Bar's colour convention, one
			# seat per column instead of one seat per half. The Stops it
			# draws are the ATTACKING seat's half, because these are that
			# seat's sub-phases.
			_combat_bar.set_state(game.active_player == _human_seat(),
				CombatBar.slot_for_step(step, game.awaiting_attackers,
					game.awaiting_blockers),
				PhaseStops.half_for_seat(game.active_player, _human_seat()))
	var lineup := _combat_lineup()
	# "As soon as you add the first creature to the attack, the Combat
	# window opens" — an attack with no attacker yet has no window.
	var open: bool = in_combat and not lineup[0].is_empty()
	var showing := open and not _combat_minimized
	_windowed_ids = {}
	if _combat_window != null:
		if showing:
			for id in lineup[0]:
				_windowed_ids[id] = true
			for id in lineup[1]:
				_windowed_ids[id] = true
			_combat_window.fit(_board_area())
			_combat_window.present(game, lineup[0], lineup[1],
				game.active_player, _human_seat(), _combat_bands())
		# Keep the window's own flag in step with ours FIRST — leaving it
		# stuck true after combat ended would make the next attack's
		# minimise button a no-op (its setter short-circuits on no change).
		_combat_window.minimized = _combat_minimized
		_combat_window.visible = showing
	if _window_icon != null and _bar_holder != null:
		_window_icon.visible = open and _combat_minimized
		if upright_on():
			return   # upright it stands on the Situation Bar ([UprightTable])
		# The strip's blank centre band: Winbk_Phase runs the opponent's
		# eight icons from y=2 and the player's from y=431 of 760.
		var scale_y: float = _bar_holder.size.y / CombatBar.SHEET_SIZE.y
		_window_icon.size = Vector2(39.0, 70.0)
		_window_icon.position = Vector2((_bar_holder.size.x - 39.0) * 0.5,
			380.0 * scale_y - 35.0)


## The window icon in the Phase Bar's centre band: `Restore`
## (`@MENU_MINIMIZEDATTACK`, UIStrings.txt:848).
func _on_window_icon_pressed() -> void:
	_combat_minimized = false
	if _combat_window != null:
		_combat_window.minimized = false
	_play_sfx("sfx_button")
	_refresh()


func _on_combat_minimized(is_minimized: bool) -> void:
	_combat_minimized = is_minimized
	_play_sfx("sfx_button")
	_refresh()


## A click on a Combat Bar icon. Two manual sentences meet here and they
## agree: p.126, *"Satisfied with the attack line-up? Use the Done option on
## the mini-menu, the Done button on the Situation Bar, or click a sub-phase
## on the Combat Bar"*, and `Duel.hlp`'s *"[the Combat Bar] functions in
## exactly the same way as the larger bar"* — on the larger bar a click is a
## **Run to**. With a declaration pending, running on IS submitting it; with
## none, the click is a plain run to that sub-phase.
func _on_combat_bar_slot(slot: int) -> void:
	if mode == Mode.ATTACKERS or mode == Mode.BLOCKERS:
		_on_done()
		return
	_order_run_to(PhaseStops.half_for_seat(game.active_player, _human_seat()),
		PhaseStops.Bar.COMBAT, slot)


## A click on a Phase Bar icon: *"You can move forward ('run') to any phase
## by clicking on the icon for that phase"* (manual p.116).
func _on_phase_bar_slot(half: int, slot: int) -> void:
	_order_run_to(half, PhaseStops.Bar.PHASE, slot)


func _on_phase_bar_context(half: int, slot: int, at: Vector2) -> void:
	_open_phase_menu(half, PhaseStops.Bar.PHASE, slot, at)


func _on_combat_bar_context(slot: int, at: Vector2) -> void:
	_open_phase_menu(
		PhaseStops.half_for_seat(game.active_player, _human_seat()),
		PhaseStops.Bar.COMBAT, slot, at)


# ------------------------------------------------- the @MENU_PHASEBAR menu --

## Which icon the open mini-menu belongs to, as `[half, bar, slot]`.
var _phase_menu_target: Array = []

## Item ids, in the table's own order (see [constant PhaseStops.MENU_ENTRIES]).
enum PhaseMenu { RUN_TO, MARK, HELP_PHASE, HELP }


## The mini-menu a right-click on a phase icon opens — the manual's own
## word for a context menu (p.110) — carrying `@MENU_PHASEBAR`'s four
## entries verbatim (`shandalar-src/Program/UIStrings.txt:947`).
##
## TWO DIVERGENCES, both recorded in docs/duel-todo.md §6.1:
##   * the 1997 table ships no "unmark" string, so **Mark this phase to
##     always stop** is a CHECK item that toggles — the tick is the only
##     thing added, and it is how the player takes a Stop off again;
##   * both `Help` entries open the duel's MINI HELP (2026-10-13; they
##     were greyed until then, §6.20l): `Help for this phase...` the
##     icon's own explanation from the Help, `Help...` the bar's
##     ([method _on_phase_menu_chosen]). The full Help screen is the main
##     menu's and closes to the title, so a duel cannot open it.
func _open_phase_menu(half: int, bar: int, slot: int, at: Vector2) -> void:
	if question_folded():
		return
	if _phase_menu == null:
		return
	_phase_menu_target = [half, bar, slot]
	_phase_menu.clear()
	_phase_menu.add_item(PhaseStops.MENU_RUN_TO, PhaseMenu.RUN_TO)
	_phase_menu.add_check_item(PhaseStops.MENU_MARK, PhaseMenu.MARK)
	_phase_menu.set_item_checked(
		_phase_menu.get_item_index(PhaseMenu.MARK),
		stops != null and stops.is_marked(half, bar, slot))
	_phase_menu.add_item(PhaseStops.MENU_HELP_PHASE, PhaseMenu.HELP_PHASE)
	_phase_menu.add_item(PhaseStops.MENU_HELP, PhaseMenu.HELP)
	_phase_menu.reset_size()
	_phase_menu.position = Vector2i(at) + Vector2i(6, 0)
	_phase_menu.set_meta(MINI_HELP_AT, at)   # f-minihelp
	_phase_menu.popup()


func _on_phase_menu_chosen(id: int) -> void:
	if _phase_menu_target.size() != 3:
		return
	var half: int = _phase_menu_target[0]
	var bar: int = _phase_menu_target[1]
	var slot: int = _phase_menu_target[2]
	match id:
		PhaseMenu.RUN_TO:
			_order_run_to(half, bar, slot)
		PhaseMenu.MARK:
			var now := stops.toggle(half, bar, slot)
			stops.save()
			# A Stop set on the phase we are standing in takes hold at once:
			# "that phase does not end until you tell it to manually."
			if now:
				_cancel_advance()
			# Flashed over the Situation Bar (see the note in
			# _drive_advance): the confirmation is a moment, not a state.
			# No 1997 string exists for it — the original's own feedback is
			# the marker appearing on the bar, which ours does too.
			_note("%s: %s" % [
				_phase_menu_label(half, bar, slot),
				"Stop set" if now else "Stop removed"])
			_refresh()
		# --- 2026-10-13 f-minihelp: the two Help entries ---
		PhaseMenu.HELP_PHASE:
			_show_mini_help(MINI_HELP_PHASE, HelpPages.mini_phase(bar, slot,
				half == PhaseStops.Half.YOURS, _phase_menu_label(half, bar, slot)),
				_menu_anchor(_phase_menu))
		PhaseMenu.HELP:
			_open_mini_help(HelpPages.MINI_COMBAT_BAR if bar == PhaseStops.Bar.COMBAT
				else HelpPages.MINI_PHASE_BAR, _menu_anchor(_phase_menu))


## The name of one icon, for the message bar — its 1997 cue card.
func _phase_menu_label(half: int, bar: int, slot: int) -> String:
	if bar == PhaseStops.Bar.COMBAT:
		return CombatBar.TOOLTIPS[clampi(slot, 0, CombatBar.TOOLTIPS.size() - 1)]
	return PhaseBar.cue_card(half, slot,
		config.seat_name(1 - _human_seat()))


# ------------------------------------------------ the @MENU_TERRITORY menu --

## Which territory the open menu belongs to (-1 = closed).
var _territory_menu_pid := -1

## Item ids: the fourteen `Go to:` entries keep their index in
## [constant TerritoryMenu.GO_TO]; the rest follow above [constant REST_BASE]
## so the two blocks can never collide.
const REST_BASE := 100


func _on_territory_input(event: InputEvent, pid: int) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	# Not under a centre popup (the X dialog has no scrim, and `Go to:`
	# used to pass priority with a half-built cast hanging), and not
	# under the coin toss, where Concede ended a duel that had not begun.
	if _toss_active or _modal_open() or _question_holds_duel():   # duel 3
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_territory_menu(pid, mb.global_position)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		_territory_left_press(mb, pid)   # pblock B2: DblClk arranges


## `Duel.hlp`, topic **Territory**: *"When you right-click on either
## territory, a mini-menu pops open."* Either — the opponent's half opens
## the same menu, which is why `Arrange opponent's cards` exists at all.
func _open_territory_menu(pid: int, at: Vector2) -> void:
	if _territory_menu == null:
		return
	_territory_menu_pid = pid
	_territory_menu.clear()
	_add_bar_entries(_territory_menu)   # pblock B2: Done / Cancel
	# THE SEAT'S OWN PAYMENTS head the menu when it has any (H1-F1, [method
	# _special_actions]) — the one door to them that every one shares.
	_territory_specials = _special_actions(_special_seat())
	_add_special_items(_territory_menu, _territory_specials, SPECIAL_BASE, _special_seat())
	if not _territory_specials.is_empty():
		_territory_menu.add_separator()
	for i in TerritoryMenu.GO_TO.size():
		_territory_menu.add_item(TerritoryMenu.GO_TO[i]["label"], i)
	_territory_menu.add_separator()
	for i in TerritoryMenu.REST.size():
		var entry: Dictionary = TerritoryMenu.REST[i]
		var id := REST_BASE + i
		# The two Arrange entries are CHECK items for the same reason the
		# Stops' Mark is one: the 1997 table ships no "unarrange" string, so
		# the tick is the only thing added and it is how the command is
		# taken off again (§6.1's precedent). The three display toggles are
		# check items because they ARE toggles.
		if i < 2:
			_territory_menu.add_check_item(TerritoryMenu.rest_label(entry), id)
			_territory_menu.set_item_checked(
				_territory_menu.get_item_index(id),
				_arranged[_menu_seat() if i == 0 else 1 - _menu_seat()])
			if i == _arrange_entry_of_clicked_half():
				_wear_dblclk(_territory_menu, id)   # pblock B2
		elif entry.has("toggle"):
			_territory_menu.add_check_item(TerritoryMenu.rest_label(entry), id)
			_territory_menu.set_item_checked(
				_territory_menu.get_item_index(id),
				DuelOptions.toggle(String(entry["toggle"])))
			# The accelerator the table writes after its tab, for the live
			# toggles only (§6.3a) — `Ctrl+I` stays quiet while its command
			# stays dark.
			_territory_menu.set_item_accelerator(
				_territory_menu.get_item_index(id),
				DuelOptions.menu_toggle_accelerator(String(entry["toggle"])))
		else:
			_territory_menu.add_item(TerritoryMenu.rest_label(entry), id)
		if not TerritoryMenu.rest_is_live(entry):
			_territory_menu.set_item_disabled(
				_territory_menu.get_item_index(id), true)
	try_out().add_entries(_territory_menu, pid)   # 2026-12-15b: the `Try out` line, where it is offered
	_territory_menu.reset_size()
	_territory_menu.position = Vector2i(at) + Vector2i(6, 0)
	_territory_menu.set_meta(MINI_HELP_AT, at)   # f-minihelp
	_territory_menu.popup()


## WHOSE menu is it? "My cards", and the Concede that follows, belong to
## the seat whose territory was right-clicked — when a human sits there.
## At a hotseat both do, and [method _human_seat] (seat 0 whenever seat 0
## is human) made every Concede seat 0's and every "Arrange my cards" seat
## 0's, whichever half the second player had clicked (2026-09-02). Against
## the AI, its territory's menu still speaks for the human.
func _menu_seat() -> int:
	if _is_human(_territory_menu_pid):
		return _territory_menu_pid
	# WITH NO TERRITORY BEHIND IT the answer is the seat the screen is
	# SERVING, not the perspective it draws from: the Pause window's own
	# Concede clears `_territory_menu_pid` ([method _on_pause_chosen])
	# because it belongs to no half of the table, and [method _human_seat]
	# is ALWAYS seat 0 at a private hotseat — so Player 2 pressing
	# Q → Concede duel → Yes, I'm sure gave up PLAYER 1's seat and won the
	# duel by conceding. [method _viewing_seat] is the read the 2026-09-16
	# hunt added for exactly this. It is [method _human_seat] again against
	# the computer and at an SGManalink table; at an OPEN hotseat it is the
	# seat deciding too (the bug campaign c12, h4-4).
	return _viewing_seat()


## WHOSE CONCEDE IS IT (campaign 2026-10-12 f-duel, b6-8)? At a PRIVATE
## hotseat, always the player at the screen ([method _viewing_seat]): the
## territory menu opens on either half, and its Concede used to give up
## the half that was right-clicked — Player 2, deciding, right-clicked
## Player 1's half, said "Yes, I'm sure", and Player 1 lost. The clicked
## half still owns that menu's Arrange entries. At an open hotseat both
## hands are on the table and the clicked half says who is giving up, as
## it always has ([method _menu_seat]).
func _concede_seat() -> int:
	if config != null and config.private_hotseat():
		return _viewing_seat()
	return _menu_seat()


func _on_territory_menu_chosen(id: int) -> void:
	if _bar_entry_chosen(id):   # pblock B2
		return
	if id >= SPECIAL_BASE:
		var at := id - SPECIAL_BASE
		if at < _territory_specials.size():
			_take_special_action(_special_seat(), _territory_specials[at])
		return
	if id < REST_BASE:
		_order_go_to(id)
		return
	var index := id - REST_BASE
	var entry: Dictionary = TerritoryMenu.REST[index] if index >= 0 \
		and index < TerritoryMenu.REST.size() else {}
	if entry.has("toggle"):
		_flip_display_toggle(String(entry["toggle"]))
		return
	match index:
		0: _arrange_seat(_menu_seat(), not _arranged[_menu_seat()])
		1: _arrange_seat(1 - _menu_seat(), not _arranged[1 - _menu_seat()])
		2: _open_duel_options()
		6: _minimize_window()
		7: _open_mini_help(HelpPages.MINI_TERRITORY, _menu_anchor(_territory_menu))   # f-minihelp
		8: _ask_to_concede()


# --- campaign 2026-12-15 pblock B2: Done / Cancel on the Territory menu, DblClk ---
## THE TERRITORY MENU'S `Done` AND `Cancel`, AND THE DOUBLE-CLICK THAT
## ARRANGES ([1997]). `Duel.hlp`, topic **Territory**, lists both among the
## mini-menu's options (*"Cancel is a convenient way to cancel a spell or
## effect. You can sometimes use the Cancel button on the Situation Bar for
## the same effect."*), and topic **Situation Bar** says the buttons are the
## same commands (*"Clicking either is the same as selecting the option of
## the same name from the mini-menu"*). They are not in `@MENU_TERRITORY`
## because the 1997 executable takes their words from the bar's own table,
## `@BUTTONLABELS` (`Cancel`, `Done`), and puts them at the HEAD of the
## menu, `Done` first, each only while the bar offers that button (its
## territory window builds the menu anew on every open; [TerritoryMenu]
## has the reading). So do ours: [method _done_applies] and
## [method _can_cancel] are the bar's two bits, the entries wear the bar's
## own words (`Begin` at the beginning of combat) and go through the bar's
## own two doors, so a menu entry and its button can never disagree. Our
## Done button is the single pass (§6.20a), and so is the entry; Return
## keeps the manual's standing Done.
##
## The original's double-click on a territory sent the menu's own Arrange
## command for the territory under the pointer: [method
## _territory_left_press].
const BAR_DONE_ID := 150
const BAR_CANCEL_ID := 151
## The last plain left press on a territory's empty ground: seat and time.
var _territory_press_pid := -1
var _territory_press_ms := 0
const TERRITORY_DOUBLE_MS := 500


func _add_bar_entries(menu: PopupMenu) -> void:
	if _done_applies() and not _pass_button.disabled:
		menu.add_item(_pass_button.text, BAR_DONE_ID)
	if _cancel_button != null and _can_cancel():
		menu.add_item(_cancel_button.text, BAR_CANCEL_ID)


## The bar's own two commands, through the bar's own doors.
func _bar_entry_chosen(id: int) -> bool:
	if id == BAR_DONE_ID:
		_on_done()
		return true
	if id == BAR_CANCEL_ID:
		_on_escape()
		return true
	return false


## Which of the two Arrange entries (0 yours, 1 the opponent's) arranges
## the territory the open menu was called on.
func _arrange_entry_of_clicked_half() -> int:
	return 0 if _territory_menu_pid == _menu_seat() else 1


## `DblClk` after entry [param id], where the 1997 table writes it after a
## tab — on the Arrange line of the territory the menu was called on, the
## one a double-click there arranges. A PopupMenu sets only KEYS in its
## accelerator column and gives no row's place to draw in, so the word is
## spaced out until it ends where the menu's longest plain line ends
## (measured with the menu's own face): one column left of the `Ctrl+`
## keys, and the menu no wider for it.
func _wear_dblclk(menu: PopupMenu, id: int) -> void:
	var at := menu.get_item_index(id)
	var font := menu.get_theme_font("font")
	var size := menu.get_theme_font_size("font_size")
	var label := menu.get_item_text(at)
	var widest := 0.0
	for spec in DuelOptions.MENU_TOGGLES:
		widest = maxf(widest, font.get_string_size(String(spec["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var text := label + "  " + TerritoryMenu.DOUBLE_CLICK
	for n in range(3, 80):
		var longer := label + " ".repeat(n) + TerritoryMenu.DOUBLE_CLICK
		if font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > widest:
			break
		text = longer
	menu.set_item_text(at, text)


## A left press on a territory's empty ground. The second of two, both on
## the same territory's ground within [constant TERRITORY_DOUBLE_MS],
## arranges it (or lets it go again): `Duel.hlp`, **Territory**, *"(You can
## also double-click on a territory to do this.)"* BOTH presses must land
## on the ground: the engine calls a press "double" by time and distance
## alone, whichever control took the first, and a land tapped a moment ago
## may have moved from under the pointer. A touch's double tap and the
## pad pointer's double press come as the same event (TouchControls,
## PadControls).
func _territory_left_press(mb: InputEventMouseButton, pid: int) -> void:
	var now := Time.get_ticks_msec()
	var doubled := mb.double_click and _territory_press_pid == pid \
		and now - _territory_press_ms <= TERRITORY_DOUBLE_MS
	_territory_press_pid = -1 if doubled else pid
	_territory_press_ms = now
	if doubled:
		_arrange_seat(pid, not _arranged[pid])
# --- end campaign 2026-12-15 pblock B2 ---


# ------------------------------------------- THE SEAT'S SPECIAL ACTIONS --
#
# THREE PAYMENTS THAT BELONG TO NO PERMANENT'S ABILITY (Mirage bug pass,
# 2026-10-04 — H1-F1). Sabertooth Cobra's and Nafs Asp's *"... unless they
# pay {2} before that step"* ransom ([method MtgGame.settle_delayed_trigger],
# any time the bitten seat holds priority, CR 117.1), Channel's *"any time
# you could activate a mana ability, you may pay 1 life. If you do, add
# {C}"* ([method MtgGame.pay_life_for_mana], CR 605.3a) and Guardian
# Angel's *"you may pay {1} any time you could cast an instant. If you do,
# prevent the next 1 damage"* ([method MtgGame.pay_for_prevention],
# CR 117.1a). The engine has had all three as actions on the GAME since
# 2026-09; nothing a local player could click called them — only the AI,
# the SGManalink referee's "Special actions" window
# ([method SgDuelActions.special_entries], whose list and words these
# follow) and the tests. A human at a local table paid every Cobra bite
# twice, opened Channel into nothing and could not buy the Angel's points.
#
# They live where `Duel.hlp` says a seat's own commands are — *"When you
# right-click on either territory, a mini-menu pops open"* — at the HEAD of
# the payer's territory menu, and on the mini-menu of the card concerned
# too (the Cobra whose bite is owed, the creature the Angel shields). A
# payment the seat cannot make right now is GREYED with the engine's
# reason, the Territory rule (*"one or more of these options is
# available"*). The ransom is a deadline the opponent set, so it also
# holds the windows a response does ([method _could_respond]) and names
# itself on the Situation Bar ([method _special_action_note]).
#
# At an SGManalink table ([method _network_opponent]) the same menus list
# the referee's rows (campaign w7-3), and taking one is a message to it —
# nothing here acts on the projection (see below).
#
# PACK 9 ADDS TWO THAT BELONG TO A PERMANENT (CR 116.2c-d), read off the
# engine's own list ([method MtgGame.special_actions]) and taken through
# its one door ([method MtgGame.take_special_action]), greyed with its
# own reason ([method MtgGame.special_action_refusal]): a licid's "You may
# pay {R} to end this effect" (`licid_end`), on the territory menu and on
# the licid's own card menu; and Volrath's Curse's "sacrifice a permanent
# … to ignore this effect until end of turn" (`ignore_effect`), on the
# cursed creature's menu and the Curse's — the sacrifice itself is an
# ordinary held cost question, answered in the choice window and
# withdrawn by its Cancel. These two DO appear at an SGManalink table:
# there the projection lists the referee's rows and taking one is a
# message to it (SgDuelProjection.take_special_action), never an act on
# the projection.
const ENGINE_SPECIAL_KINDS := ["licid_end", "ignore_effect"]

## Territory-menu ids for the special actions — above every other block.
const SPECIAL_BASE := 200
## Card-menu ids for the special actions of the card the menu is on.
const CARD_MENU_SPECIAL_BASE := 200

## The entries the open territory menu / card menu listed, by position.
var _territory_specials: Array = []
var _card_specials: Array = []


## Whose payments a menu opened now offers: the menu's seat ([method
## _menu_seat]) when a human sits there — and, at a private hotseat, only
## the seat answering at the screen. -1 when none.
func _special_seat() -> int:
	var seat := _menu_seat()
	if seat < 0 or not _is_human(seat):
		return -1
	if config.private_hotseat() and seat != _private_decision_seat():
		return -1
	return seat


## Every special action [param pid] holds, whether or not it can be taken
## right now: `{kind, label, card?, id?, target?, cost?}` — `settle` (a
## delayed trigger to pay off), `prevention` (one more point on a target),
## `channel`. Two Angels on one target are one entry: each point costs {1}
## either way ([method MtgGame.grant_paid_prevention]).
func _special_actions(pid: int) -> Array:
	var out: Array = []
	if game == null or game.game_over \
			or pid < 0 or pid >= game.players.size() or not _is_human(pid):
		return out
	# AT AN SGMANALINK TABLE EVERY ROW THE REFEREE LISTS (campaign w7-3):
	# the projection holds no delayed trigger, paid prevention or Channel of
	# its own, so the referee's list ([method SgDuelProjection
	# .special_actions] — a ransom, a point of prevention, Channel, a
	# licid's end, a curse's ignore, by the `special` op's index) is the
	# whole list. Keeping only the Pack 9 kinds left the Sabertooth Cobra's
	# ransom off the territory menu, the Cobra's own menu and the bar.
	if _network_opponent():
		var listed: Array = []
		for row: Dictionary in game.special_actions(pid):
			# A ransom's words arrive as its menu line, "Pay {2}: <what is
			# owed>"; the bar names what is owed ([method _special_action_note]).
			var label := String(row.get("label", ""))
			if String(row.get("kind", "")) == "settle" and label.begins_with("Pay ") \
					and label.contains(": "):
				row["desc"] = label.substr(label.find(": ") + 2)
			listed.append(row)
		return listed
	for entry in game.settleable_delayed_triggers(pid):
		var cost: ManaCost = entry["settle_cost"]
		out.append({"kind": "settle", "id": int(entry["id"]), "cost": cost,
			"card": entry.get("source"), "desc": String(entry["desc"]),
			"label": "Pay %s: %s" % [str(cost), String(entry["desc"])]})
	var seen: Array = []
	for entry in game.players[pid].paid_prevention:
		var target: TargetRef = entry["target"]
		var twice := false
		for other: TargetRef in seen:
			twice = twice or other.same_object(target)
		if twice:
			continue
		seen.append(target)
		var whom := ("you" if target.player_id == pid else game.players[target.player_id].player_name) \
			if target.is_player else game.target_label(target)
		out.append({"kind": "prevention", "target": target, "cost": ManaCost.parse("{1}"),
			"card": null if target.is_player else game.find_instance(target.instance_id),
			"label": "Pay {1}: prevent 1 damage to %s" % whom})
	if game.players[pid].life_for_mana:
		out.append({"kind": "channel", "card": null,
			"label": "Channel: pay 1 life for one colorless mana"})
	out.append_array(_engine_special_actions(pid))
	return out


## The Pack 9 rows of [method MtgGame.special_actions] for [param pid] —
## [constant ENGINE_SPECIAL_KINDS], as the engine words and identifies
## them (`kind`, `id`, `label`, `cost`, `card`, ...).
func _engine_special_actions(pid: int) -> Array:
	var out: Array = []
	for row: Dictionary in game.special_actions(pid):
		if ENGINE_SPECIAL_KINDS.has(String(row.get("kind", ""))):
			out.append(row)
	return out


## Why [param entry] cannot be taken by [param pid] right now, in the
## engine's words, or "". Asked for the grey, and again before the click
## taps anything — the engine stays the referee on the rest.
func _special_action_refusal(pid: int, entry: Dictionary) -> String:
	if game.game_over:
		return "the game is over"
	if game.awaiting_choice != null:
		return "waiting for a choice to be made"
	# The referee listed only what it would take now; the projection says
	# whether this seat may send it (campaign w7-3).
	if _network_opponent():
		return game.special_action_refusal(pid, entry)
	match String(entry.get("kind", "")):
		"channel":
			# CR 119.4: not more life than the total (paying down to 0 is
			# the Channel-Fireball story, and allowed).
			if game.players[pid].life < 1:
				return "not enough life to pay 1"
			return ""
		"settle", "prevention":
			if game.priority_player != pid:
				return "you don't have priority"
			if game.awaiting_attackers or game.awaiting_blockers \
					or game.awaiting_discard or game.awaiting_damage_assignment:
				return "a declaration is waiting"
			if String(entry["kind"]) == "prevention" and game.awaiting_regeneration:
				return "only regeneration effects may be used now"
			if not _special_cost_reachable(pid, entry["cost"]):
				return "not enough mana to pay %s" % str(entry["cost"])
		"licid_end", "ignore_effect":
			# The engine's own "why not now" (priority, the 1997 window, the
			# mana, a body to sacrifice) — and, at a local table, the mana
			# the auto-tapper may use ([member _no_auto_tap] left alone).
			var why := game.special_action_refusal(pid, entry)
			if why == "" and not _network_opponent() \
					and not ManaPlanner.cost_is_free(entry["cost"]) \
					and not _special_cost_reachable(pid, entry["cost"]):
				why = "not enough mana to pay %s" % str(entry["cost"])
			return why
	return ""


## Floating mana or the sources the auto-tapper may use ([member
## _no_auto_tap] left alone, as every auto-tap here does) cover [param cost].
func _special_cost_reachable(pid: int, cost: ManaCost) -> bool:
	var p: MtgPlayer = game.players[pid]
	if p.mana_pool.can_pay(cost, 0, [], p.mana_substitutions):
		return true
	return not ManaPlanner.plan(game, pid, cost, 0, [], _no_auto_tap).is_empty()


## Take [param entry] for [param pid]. The menu may be stale, so the entry
## is found again in the live list; the mana is tapped first by the shared
## planner (the engine's prevention spends only the pool, and a locked land
## must stay untapped), then the engine's own action is called and its
## refusal, if any, shown verbatim.
func _take_special_action(pid: int, entry: Dictionary) -> void:
	var live: Dictionary = {}
	for now: Dictionary in _special_actions(pid):
		if String(now["kind"]) != String(entry.get("kind", "")):
			continue
		# A networked row is the referee's list entry, known by its place
		# in that list (campaign w7-3) — it carries no target of its own.
		if _network_opponent():
			if int(now.get("id", -1)) == int(entry.get("id", -2)): live = now
			continue
		match String(now["kind"]):
			"settle", "ignore_effect":
				if int(now["id"]) == int(entry["id"]): live = now
			# A licid lists one row per end cost (rules campaign
			# 2026-12-09): the row clicked is the one of its cost.
			"licid_end":
				if int(now["id"]) == int(entry["id"]) \
						and str(now.get("cost")) == str(entry.get("cost")): live = now
			"prevention":
				if (now["target"] as TargetRef).same_object(entry["target"]): live = now
			_:
				live = now
	if live.is_empty():
		_report("That special action is no longer available.")
		_refresh()
		return
	var why := _special_action_refusal(pid, live)
	var kind := String(live["kind"])
	# ONE ACTION, NOT A RUN: every tap emits `state_changed`, and the
	# refresh it calls may pass priority for the player ([method
	# _auto_pass_priority]) — between the lands tapped here and the payment
	# they are for, which then finds the seat without priority (both the
	# ransom and the point of prevention need it) and leaves the mana to
	# burn; before the engine took the ransom out of its queue first
	# (2026-10-04) the turn moved on and the Cobra's upkeep fired out from
	# under the payment. The standing orders' re-entrancy guard holds the
	# automatic pass until the action is done; the refresh after it decides
	# what comes next.
	_advancing = true
	# At an SGManalink table nothing is tapped here: the referee pays a
	# licid's end itself, and this screen's game is only its projection.
	if why == "" and kind != "channel" and not _network_opponent() \
			and not ManaPlanner.cost_is_free(live["cost"]) \
			and not ManaPlanner.plan_and_pay(game, pid, live["cost"], 0, [], _no_auto_tap):
		why = "not enough mana to pay %s" % str(live["cost"])
	if why == "" and _network_opponent():
		# Every kind is a MESSAGE to the referee there, by its list index
		# (SgDuelProjection.take_special_action — campaign w7-3).
		why = game.take_special_action(pid, live)
	elif why == "":
		match kind:
			"channel": why = game.pay_life_for_mana(pid)
			"settle": why = game.settle_delayed_trigger(pid, int(live["id"]))
			"prevention": why = game.pay_for_prevention(pid, live["target"])
			# The engine's door (Pack 9): a licid's end is paid from the
			# pool just tapped; an ignore holds its sacrifice question.
			"licid_end", "ignore_effect": why = game.take_special_action(pid, live)
	_advancing = false
	_report(why)
	_refresh()


## List [param entries] — [param seat]'s — in [param menu] from id
## [param base], each greyed with its refusal as the tooltip when it cannot
## be taken now.
func _add_special_items(menu: PopupMenu, entries: Array, base: int, seat: int) -> void:
	for i in entries.size():
		var entry: Dictionary = entries[i]
		menu.add_item(String(entry["label"]), base + i)
		var why := _special_action_refusal(seat, entry)
		var at := menu.get_item_index(base + i)
		menu.set_item_disabled(at, why != "")
		menu.set_item_tooltip(at, RefusalText.said(why))


## The seat whose payments a CARD's mini-menu offers — the payer, never the
## card's owner: the seat answering at a private hotseat, else the human
## seat holding priority (either player at an open hotseat), else the seat
## the screen is drawn for.
func _special_card_seat() -> int:
	var seat := _viewing_seat()
	if config.private_hotseat():
		seat = _private_decision_seat()
	elif _is_human(game.priority_player):
		seat = game.priority_player
	return seat if _is_human(seat) else -1


## The special actions of [param inst]'s card — the ransom its bite left,
## the point of prevention on it, a licid's end on the licid (Pack 9) —
## and VOLRATH'S CURSE'S IGNORE on the creature it curses as well as on
## the Curse: the creature is what its controller is looking at when it
## cannot attack.
func _special_actions_on(inst: CardInstance) -> Array:
	var out: Array = []
	if inst == null:
		return out
	for entry in _special_actions(_special_card_seat()):
		var card: Variant = entry.get("card")
		if card == inst:
			out.append(entry)
		elif String(entry.get("kind", "")) == "ignore_effect" and card is CardInstance \
				and (card as CardInstance).attached_to == inst.id and inst.id >= 0:
			out.append(entry)
	return out


## THE RANSOM ON THE SITUATION BAR. While the seat answering here holds
## priority with a ransom it could pay, the bar's line says what is owed
## and where to pay it — the deadline is the opponent's, and a payment
## nobody sees is a payment nobody makes. "" otherwise.
func _special_action_note() -> String:
	if game == null or game.game_over or game.awaiting_choice != null:
		return ""
	var seat := game.priority_player
	if not _is_human(seat) or (config.private_hotseat() and seat != _private_decision_seat()):
		return ""
	var owed: Array[String] = []
	for entry in _special_actions(seat):
		if String(entry["kind"]) == "settle" and _special_action_refusal(seat, entry) == "":
			owed.append(String(entry["desc"]))
	if owed.is_empty():
		return ""
	return " — %s (right-click your territory to pay)" % "; ".join(owed)


## One of the three display toggles ([constant DuelOptions.MENU_TOGGLES]),
## flipped and applied. They are settings, so they persist the way every
## other duel switch does — *"These settings are retained for future
## duels"* (`Duel.hlp`, **Dueling Options**) — and the whole table is
## repainted, because that is where both of them are drawn.
func _flip_display_toggle(key: String) -> void:
	DuelOptions.set_toggle(key, not DuelOptions.toggle(key))
	_refresh()


## `Ctrl+T` / `Ctrl+I` / `Ctrl+U` — the accelerators `@MENU_TERRITORY`
## entries 18-20 write after their tab (`UIStrings.txt:927-929`; the same
## three on `@MENU_SMALLCARD`). ONE ROUTE with the menus, so the two can
## never disagree: [method _flip_display_toggle], which reads and writes
## the one setting both menus draw their check marks from. A dark command
## stays dark from the keyboard too — the menu's own grey is the message,
## so this says nothing (§6.3a) — and the keys fire only while the TABLE
## is what the player is looking at: not under a modal popup, and not
## under one of the duel's own windows either.
func _accelerate_toggle(key: String) -> void:
	if _modal_open() or _dialogs_open():
		return
	if not DuelOptions.menu_toggle_live(key):
		return
	_flip_display_toggle(key)


## Is one of the duel's own [OriginalDialog] windows up — the concede
## question, Duel Options, the End of Duel window? Deliberately NOT folded
## into [method _modal_open]: these windows are not part of the cast chain,
## so they are no rung of the cancel ladder and no reason for the bar to
## show Cancel. The display accelerators ask this (§6.3a), and so do Return
## and Space — under those windows *"the dialog's own OK answers it"*, and
## until 2026-09-02 a Return under the concede question fell through to a
## standing Done order instead, because no dialog button holds focus.
func _dialogs_open() -> bool:
	for child in get_children():
		if child is OriginalDialog and not child.is_queued_for_deletion():
			return true
	return false


## `Minimize` — `@MENU_TERRITORY` entry 21. `Duel.hlp`, **Territory**:
## *"shrinks the **Magic: The Gathering** window so that you can
## temporarily pursue other Windows functions."* It is the OS window, not
## anything on the table, which is why it does nothing headless.
func _minimize_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


# ------------------------------------------------------- THE DUEL LOG (L) --
#
# `[QoL]`. The engine's own audit trail ([member MtgGame.log_lines]), in a
# window the player can open, read, drag, copy and save — see [DuelLog]
# for what it is and why. Three doors onto one window: the `L` key, the
# reserve strip's page button ([member _log_button]) and the window's own
# `×`; the button's pressed state follows the window whichever door was
# used, so it never lies about what is open.
#
# NOT A MODAL. The duel runs on under it — the AI's clock, the automatic
# pass, every click on the table — and [method _modal_open] and
# [method _dialogs_open] both leave it out, so Space, Return and Esc keep
# their jobs with it open. It is the [CombatWindow]'s standing, not the
# Pause window's.

## Is the log window up?
func duel_log_is_open() -> bool:
	return _duel_log != null and is_instance_valid(_duel_log)


func _toggle_duel_log() -> void:
	if duel_log_is_open():
		_close_duel_log()
	else:
		_open_duel_log()


func _open_duel_log() -> void:
	if duel_log_is_open() or game == null:
		return
	var window := DuelLog.new()
	window.closed.connect(_on_duel_log_closed)
	window.notice.connect(_note)        # held on the bar (b6-9)
	window.failed.connect(_report)      # in red when a save did not happen (r3-9)
	add_child(window)
	# Where the screen puts it when the player never moved it: the upper
	# right of the table, clear of the hand along the bottom and of the
	# sidebar and Phase Bar on the left, over the far corner of the
	# opponent's territory. The clamp needs a viewport, so after add.
	var room := get_viewport_rect().size
	var ui_scale := DuelScreenOptions.ui_scale()
	if upright_on():
		# Upright: its own place ([UprightTable]), over the opponent's
		# territory, at the width the canvas has.
		ui_scale = minf(ui_scale, (room.x - 16.0) / DuelLog.SIZE.x)
		window.pos_key = UprightTable._upright_key(DuelLog.POS_SETTING)
	window.set_ui_scale(ui_scale)   # the polish pass: the UI scale
	if upright_on():
		window.place(Vector2(roundf((room.x - DuelLog.SIZE.x * ui_scale) * 0.5), UprightTable.STRIP + 8.0))
	else:
		window.place(Vector2(room.x - DuelLog.SIZE.x * ui_scale - 12.0, 8.0))
	window.set_names(PackedStringArray([game.players[0].player_name,
		game.players[1].player_name]))
	# THE REFILL READS THE LOG THE SAME WAY the line-by-line follow does
	# ([method _log_for_viewer]): a private line stays redacted however
	# late the window is opened.
	var lines := PackedStringArray()
	var metas: Array[Dictionary] = []
	for i in game.log_lines.size():
		var meta: Dictionary = game.log_meta[i] if i < game.log_meta.size() else {}
		var shown := _log_shown(i, game.log_lines[i], meta)
		lines.append(shown[0])
		metas.append(shown[1])
	window.fill(lines, metas)
	_duel_log = window
	_fit_duel_log()   # gap review 2026-11-10, r3-5: clear of the Situation Bar
	if _log_button != null:
		_log_button.set_pressed_no_signal(true)


func _close_duel_log() -> void:
	if duel_log_is_open():
		_duel_log.dismiss()   # -> _on_duel_log_closed, once


## How far above the Situation Bar's top edge the log stops (r3-5).
const DUEL_LOG_BAR_GAP := 6.0


## THE LOG STOPS ABOVE THE SITUATION BAR (gap review 2026-11-10, r3-5;
## [method DuelLog.keep_above]): opened, at a new UI scale and on a new
## screen size. The bar's top edge is where its anchor puts it — the
## seam, less its own offset — and stays there at every scale, the bar
## growing down from it ([method _pivot_situation_bar]); read from the
## anchor, not the laid-out rect, so a resize is right in the same frame.
func _fit_duel_log() -> void:
	if not duel_log_is_open() or _situation_bar == null:
		return
	# Its SEAT, not where it stands now: over a pile opened for a target
	# the bar stands at the board's foot for a while (issue #20).
	var bar_top := size.y * _situation_bar.anchor_top + BAR_SEAT.y
	if upright_on():
		bar_top = _upright.room_above_bar()   # upright the bar is at the foot
	_duel_log.keep_above(bar_top - DUEL_LOG_BAR_GAP)


## The window is going — by its own `×`, by `L`, by the strip button or
## by [method _close_duel_log]; all four end here, once.
func _on_duel_log_closed() -> void:
	_duel_log = null
	if _log_button != null:
		_log_button.set_pressed_no_signal(false)


## The reserve strip's page button, pressed or released.
func _on_log_button_toggled(on: bool) -> void:
	if on:
		_open_duel_log()
	else:
		_close_duel_log()


# ------------------------------------------------------- THE LOOK (2026-10-03) --
#
# "Look at target player's hand" (Glasses of Urza), "reveals their hand"
# (Inquisition, Amnesia, Rag Man), "reveal the top cards" (Nebuchadnezzar):
# the engine says what an effect showed, and to whom, on
# [signal MtgGame.information_revealed] — `viewer` is the seat that may
# look, or -1 for everybody. Only SGManalink listened (its `Revealed
# information` window); on the local table a look showed nothing at all.
# Here it opens the same kind of window, `Revealed information`, the look's
# title over the cards' names — and only for a viewer this table may show
# that seat's secrets to: everyone for -1, the player's own seat against
# the computer, both seats to an AI Demo spectator (both hands are open),
# and at a PRIVATE HOTSEAT the seat whose hand is shown right now. A look
# for a hotseat seat that is not at the screen waits for it
# ([member _reveals_waiting]), and goes when that hand is hidden again.
#
# NOT A MODAL, like the concede question: the duel runs on under it, its
# OK or Esc puts it away (Return and Space wait for it, as under every bare
# dialog — [method _dialogs_open]), and a second look while it is up joins
# it rather than stacking a second window.

func _on_information_revealed(viewer: int, title: String, names: Array) -> void:
	if ThinkGate.hold(_on_information_revealed.bind(viewer, title, names)):
		return
	if _may_see_information(viewer):
		_show_reveal(viewer, title, names)
	elif viewer >= 0 and config.private_hotseat():
		_reveals_waiting.append({"viewer": viewer, "title": title,
			"names": names.duplicate()})


# --- the bug campaign c12, h4-6: a secret waits for Show hand ---
## THE SEAT WHOSE SECRETS THE SCREEN MAY SHOW RIGHT NOW: [method
## _viewing_seat] once that seat may look ([method _may_see_information]),
## else -1 — nobody. At a private hotseat the screen serves a seat from the
## moment the decision is that seat's, but nobody is known to be sitting
## at it until its player presses Show hand; a card exiled face down for
## that seat (Gustha's Scepter, the Scroll Rack and Three Wishes shape)
## was named in the exile plate's tooltip, worn on its face, drawn face up
## in the graveyard view and enlarged by a click while the other player
## could still be looking.
func _looking_seat() -> int:
	var seat := _viewing_seat()
	return seat if _may_see_information(seat) else -1


## May the screen show [param inst]'s face? A card face down only to the
## seat a rule lets look at it ([member CardInstance.exile_visible_to],
## CR 406.3), and only while that seat is the one looking ([method
## _looking_seat]) — never to nobody, whose -1 is also the card's own
## "nobody may look" (Knowledge Vault).
func _may_show_face(inst: CardInstance) -> bool:
	if not inst.face_down:
		return true
	if inst.zone == Mtg.Zone.BATTLEFIELD:
		return _controller_may_look(inst)
	if inst.zone != Mtg.Zone.EXILE or inst.exile_visible_to < 0:
		return false
	# An OPEN table of two humans (no hotseat privacy): both people are at
	# the screen, so a card either human seat may look at shows, whichever
	# seat is deciding (the bug campaign c12: the deciding seat is the coin
	# toss's, and a Gustha's Scepter card stayed shut when it was the other).
	if config != null and not config.private_hotseat() and game != null \
			and _is_human(inst.exile_visible_to):
		return true
	var seat := _looking_seat()
	return seat >= 0 and inst.exile_visible_to == seat
# --- end the bug campaign c12, h4-6 ---


## THE CONTROLLER'S LOOK (gap review 2026-11-10; the owner's default):
## *"You may look at face-down spells you control on the stack and
## face-down permanents you control at any time"* (CR 708.5). So the
## Showcase and the question's big card show a face-down permanent's face
## to its controller — never to another seat, and at a private hotseat
## only while that seat is the one looking ([method _looking_seat]). At an
## OPEN table of two humans no seat is ever known to be the one looking —
## both people share the screen, whoever decides — so nothing shows there,
## as before. The table keeps the card back for everyone
## ([method _make_card]). An SGManalink seat answers for itself
## ([method SgDuelView._controller_may_look]): the referee names a
## face-down permanent only in its controller's own view (protocol 39).
func _controller_may_look(inst: CardInstance) -> bool:
	var seat := inst.controller_id
	if game == null or config == null or _network_opponent() or not _is_human(seat):
		return false
	if not config.private_hotseat() and _is_human(0) and _is_human(1):
		return false
	return _looking_seat() == seat


## Is [param viewer]'s look the local viewer's to read right now?
func _may_see_information(viewer: int) -> bool:
	if viewer < 0:
		return true
	if config.private_hotseat():
		# [method _may_see_hand] without its revealed-hand shortcut: a hand
		# a rule turned face up says nothing about what else its seat saw.
		return _hotseat_revealed and viewer == _hotseat_seat \
			and _hotseat_key == _private_view_key()
	return not hidden_hands.has(viewer)


## The hotseat's held looks whose seat is at the screen now.
func _show_waiting_reveals() -> void:
	if _reveals_waiting.is_empty():
		return
	var still: Array[Dictionary] = []
	for look in _reveals_waiting:
		if _may_see_information(int(look["viewer"])):
			_show_reveal(int(look["viewer"]), String(look["title"]), look["names"])
		else:
			still.append(look)
	_reveals_waiting = still


func reveal_window_open() -> bool:
	return _reveal_window != null and is_instance_valid(_reveal_window) \
		and not _reveal_window.is_queued_for_deletion()


# --- GitHub issue #54: a look and a question at once ---
## THE WINDOWS DRAWN OVER A NEW QUESTION STAY OVER IT FOR THE POINTER TOO. A
## click is found by tree order, whatever the z ([method _keep_pause_on_top]
## is the same lesson): `Revealed information` (z 200) was up when the next
## card's question (190) arrived, so it was drawn over the question while
## the question's dim took every click — its OK could not be pressed, and
## the keys, which go by what is on top, answered neither. So every window
## of this screen drawn over [param scrim] goes over it in the tree, in the
## order they are drawn.
func _keep_windows_over(scrim: Control) -> void:
	var over: Array = []
	for child in get_children():
		var window := child as Control
		if window != null and window != scrim and window.z_index > scrim.z_index \
				and window.get_index() < scrim.get_index() and not window.is_queued_for_deletion():
			over.append(window)
	# A stable sort by hand: two windows of one z keep their order.
	for i in range(1, over.size()):
		var k := i
		while k > 0 and over[k - 1].z_index > over[k].z_index:
			var lower: Control = over[k]
			over[k] = over[k - 1]
			over[k - 1] = lower
			k -= 1
	for window: Control in over:
		move_child(window, -1)


## A LOOK THE QUESTION ALREADY SHOWED IS NOT SHOWN AGAIN. A card that looks
## and then asks (Mirri's Guile, Visions) puts the cards it saw into the
## question's own window ([member PlayerChoice.information]), and the engine
## announces the look when the answered card resolves — after the answer. So
## the player arranged three cards and was then shown the three cards as
## they had lain before. The looks the seat read in the questions of the
## resolution under way: [title, names], dropped when it is over.
var _looks_read: Array = []


func _note_looks_read(choice: PlayerChoice) -> void:
	if choice == null:
		return
	for info: Dictionary in choice.information:
		var look := [String(info.get("title", "")), Array(info.get("cards", []))]
		if int(info.get("viewer", -2)) in [-1, choice.pid] and not _looks_read.has(look):
			_looks_read.append(look)
# --- end GitHub issue #54 ---


func _show_reveal(viewer: int, title: String, names: Array) -> void:
	if _looks_read.has([title, Array(names)]):
		return   # read in the question just answered (issue #54)
	if not reveal_window_open():
		_reveal_window = OriginalDialog.create("Revealed information",
			Vector2(440, 200))
		_reveal_window.add_button("OK").pressed.connect(_close_reveal_window)
		add_child(_reveal_window)
		_reveal_window.focus_first_button()   # campaign 2026-12-02, duel F7
		_reveal_private = false
	var body := _reveal_window.body()
	body.add_child(OriginalDialog.wrapped(title, 15, true))
	var cards := PackedStringArray()
	for card_name in names:
		cards.append(String(card_name))
	var line := OriginalDialog.wrapped(", ".join(cards) if not cards.is_empty()
		else "(no cards)", 14)
	line.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	body.add_child(line)
	_reveal_window.fit_height()
	if viewer >= 0:
		_reveal_private = true


func _close_reveal_window() -> void:
	if reveal_window_open():
		_reveal_window.dismiss()
	_reveal_window = null
	_reveal_private = false
	# ...and on to the question it lay over (issue #54).
	if _choice_overlay != null and is_instance_valid(_choice_overlay):
		var question := _selection_window()
		if question != null:
			PadFocus.opened(question)


# ------------------------------------------------ THE PAUSE WINDOW (Q/Esc) --
#
# The owner's playtest, 2026-09-03: *"When a player types Q or ESC keys
# during a duel, a menu should pop up with buttons: concede the duel (you
# lost), exit duel (return to duel config), return to main menu, exit
# game"*, and then *"And another button: return to game. Pressing Q or ESC
# again would close the menu. The menu should be named Pause on top!"*
#
# `[QoL]` — the 1997 duel has no pause and no menu on any key (see
# [DuelPause] and `docs/ROADMAP.md`). The window itself is [DuelPause],
# which wears [VersusPanel]'s marble; what is here is the actions and the
# key contract. Since the owner's rulings of 2026-12-08 the window shows
# three entries, Return to game, Concede duel and its one leave named for
# where it goes ([member pause_leave]); no button quits the game.
#
# THE KEY CONTRACT, and Esc keeps its 1997 job first. *"Esc is just like
# Cancel"*, and the 2026-09-02 cancel ladder (`tests/ui/test_cancel_contract.gd`)
# depends on it, so the precedence is:
#
#   1. the Pause window is OPEN      -> Esc (or Q) closes it;
#   2. there is something to cancel  -> Esc cancels it ([method _on_escape]);
#   3. nothing pending               -> Esc opens the Pause window.
#
# `Q` carries no 1997 duty at all, so it opens and closes unconditionally.
# Under the splash, the coin toss and the opening hand the table refuses
# every other key ([method _on_control], since 2026-09-02), but both of
# these keep their Pause duty there (Q since 2026-10-12, b6-2; Esc, with
# nothing to cancel, since the smoothness campaign of 2026-12-07, duel 4).

## Is the Pause window up? Public, because it is what "the duel is standing
## still" MEANS: [method _modal_open] counts it, so the automatic pass, the
## card clicks, the territory menus, the order buttons and Return/Space all
## stop with it, and [method _maybe_schedule_ai] stops the AI's clock.
func is_paused() -> bool:
	return _pause_menu != null and is_instance_valid(_pause_menu)


## Q, and Esc with nothing to cancel: open the window, or close the one
## that is open.
func _toggle_pause() -> void:
	if is_paused():
		_close_pause()
	else:
		_open_pause()


func _open_pause() -> void:
	# Over the coin toss too since 2026-10-12 (b6-2): Exit and Main menu
	# were unreachable through the whole opening hand.
	if is_paused() or game == null:
		return
	_pause_focus = _focus_now()   # smoothness 2026-12-07, duel 4
	var menu := DuelPause.new()
	menu.z_index = 270          # over the splash's 260 and the toss's 250
	# IN THE TREE FIRST, then built — `build` grabs focus for `Return to
	# game`, and a node outside the tree cannot take focus. The same order
	# [method _run_intro] needs, and for the same reason.
	add_child(menu)
	menu.build(config, pause_leave)   # fpause 2026-12-08: the one leave
	if subgame != null:
		SubgameTable.dress_pause(menu)   # Concede concedes the sub-battle only
	# The UI scale reaches the Pause window too (0.50.65 bug campaign, k3-3).
	menu.set_ui_scale(DuelScreenOptions.ui_scale())
	menu.chosen.connect(_on_pause_chosen)
	_pause_menu = menu
	_hold_opening(true)   # the bug campaign c12, h4-8
	# repository check 2026-10-13 fx-code: it stays on top while it is open.
	if not child_order_changed.is_connected(_keep_pause_on_top):
		child_order_changed.connect(_keep_pause_on_top)
	_refresh()


func _close_pause() -> void:
	if child_order_changed.is_connected(_keep_pause_on_top):   # fx-code
		child_order_changed.disconnect(_keep_pause_on_top)
	var closing: Node = _pause_menu if is_instance_valid(_pause_menu) else null
	if _pause_menu != null and is_instance_valid(_pause_menu):
		_pause_menu.queue_free()
	# Cleared BEFORE the refresh, and before the free actually happens:
	# `queue_free` is deferred, so [method is_paused] has to stop being
	# true on this line or the refresh below would run as if still paused
	# and leave every clock stopped.
	_pause_menu = null
	_hold_opening(false)   # the bug campaign c12, h4-8
	_refresh()
	_give_focus_back(_pause_focus, closing)   # smoothness 2026-12-07, duel 4
	_pause_focus = []


# --- smoothness campaign 2026-12-07, duel 4: the keys come back ---
## WHAT HELD THE KEYS BEFORE THE WINDOW OPENED, and gets them back as it
## closes. The Pause window takes the focus for `Return to game` and the
## held duel's question for `Cancel`; closed, they gave it back to nothing,
## so over the splash or the opening window Return and Space pressed no
## `Go!`, no `Play first` — the player had to click, or wait out the
## splash's five seconds. `[control, hidden]` (the ring hidden when the
## mouse gave it, and so given back), or empty.
var _pause_focus: Array = []
var _leave_focus: Array = []


## The control holding the keys now, as [member _pause_focus] keeps it.
func _focus_now() -> Array:
	if not is_inside_tree():
		return []
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null:
		return []
	return [weakref(owner), not owner.has_focus(true)]


## Give the keys back to [param was] ([method _focus_now]) as [param
## closing] goes — unless something outside it has taken them since, or the
## old holder is gone, hidden or no longer takes the focus.
func _give_focus_back(was: Array, closing: Node) -> void:
	if was.size() != 2 or not is_inside_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and not (is_instance_valid(closing) and closing.is_ancestor_of(owner)):
		return
	var control := (was[0] as WeakRef).get_ref() as Control
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree() \
			or control.is_queued_for_deletion() or control.focus_mode == Control.FOCUS_NONE \
			or (is_instance_valid(closing) and closing.is_ancestor_of(control)):
		return
	control.grab_focus(bool(was[1]))


## THE KEYS STAY IN THE QUESTION (duel 3): its buttons point at each other
## — the arrows and Tab go from one to the other and nowhere else — as the
## choice lines' do ([method OriginalDialog.walk_lines]). Left from `Yes,
## I'm sure` went to the Situation Bar's Done, and Return there passed
## priority while the player was being asked whether to quit.
static func _fence_buttons(ring: Array) -> void:
	var count := ring.size()
	for i in count:
		var here: Control = ring[i]
		var left: Control = ring[(i - 1 + count) % count]
		var right: Control = ring[(i + 1) % count]
		here.focus_neighbor_left = here.get_path_to(left)
		here.focus_neighbor_right = here.get_path_to(right)
		here.focus_neighbor_top = here.get_path_to(here)
		here.focus_neighbor_bottom = here.get_path_to(here)
		here.focus_previous = here.get_path_to(left)
		here.focus_next = here.get_path_to(right)
# --- end smoothness campaign 2026-12-07, duel 4 ---


# --- the bug campaign c12, h4-8: Pause holds the splash and the coin ---
## Was the splash's countdown running when the Pause window opened? Only
## then does closing it start the countdown again: one the held duel's
## question stopped ([method _ask_to_leave]) stays stopped.
var _intro_counting := false


## PAUSE HOLDS THE OPENING TOO. The splash's five seconds ran on under the
## Pause window, and at zero its `Go!` tossed the coin under it: paused
## with 4.1 s left, six seconds later the splash was gone and the toss was
## playing behind the window (the bug campaign c12, h4-8). The countdown
## stops while the window is up — as it does under the held duel's
## question — and the toss stands still with it: its spin and its fade are
## tweens on its own nodes, which do not run while the toss is disabled.
## Neither the coin nor the opening window starts while the window is up
## ([method _await_unpaused]). [method _close_pause] lets them all go on.
func _hold_opening(hold: bool) -> void:
	# A HELD DUEL'S QUESTION HOLDS IT TOO (smoothness campaign 2026-12-07,
	# duel 2): Pause → `Exit game` (or `Return to main menu`, `Exit duel`)
	# closes the window to ask, and the row, the coin and the opening window
	# went on under the question — the opening window came up beneath it and
	# took the focus, so a reflex Return meant for `Cancel` chose `Play
	# first`, and a click on the question during the movie skipped the
	# movie. The opening goes on only when neither is up.
	if not hold and (is_paused() or leave_question_open()):
		return
	if _intro_overlay != null and is_instance_valid(_intro_overlay):
		if hold:
			_intro_counting = _intro_overlay.is_processing()
			_intro_overlay.set_process(false)
		elif _intro_counting:
			_intro_overlay.set_process(true)
	if not hold:
		_intro_counting = false
	if _toss_overlay != null and is_instance_valid(_toss_overlay):
		_toss_overlay.process_mode = Node.PROCESS_MODE_DISABLED if hold \
			else Node.PROCESS_MODE_INHERIT
	# The shuffle's row stands still too (campaign 2026-12-07, duel F1).
	if _fan_overlay != null and is_instance_valid(_fan_overlay):
		_fan_overlay.process_mode = Node.PROCESS_MODE_DISABLED if hold \
			else Node.PROCESS_MODE_INHERIT


## Wait out an open Pause window, or a held duel's question (duel 2 above),
## or the screen leaving the tree, before the opening's next stage begins.
func _await_unpaused() -> void:
	while (is_paused() or leave_question_open()) and is_inside_tree():
		await get_tree().process_frame
# --- end the bug campaign c12, h4-8 ---


# --- repo check 2026-10-13 fx-code: the Pause window stays on top ---
## THE PAUSE WINDOW STAYS ON TOP WHILE IT IS OPEN. At an SGManalink table
## the duel goes on under it, and a question for this seat, revealed cards
## or the End of Duel window can be added to the screen while it is up.
## A click is found by tree order, whatever the z, so the newcomer took the
## clicks the Pause window was drawn over: its dim swallowed "Return to
## game", and a click on the Pause window over an answer line answered the
## question. So a window that arrives while the Pause window is open, and
## is drawn under it, goes under it in the tree as well; the question waits
## behind it, dimmed, until the pause closes. One drawn over it (a higher
## z) keeps its place over it. The keys were already the Pause window's
## ([method _on_control]).
var _ordering_pause := false


func _keep_pause_on_top() -> void:
	if _ordering_pause or not is_paused() or _pause_menu.is_queued_for_deletion():
		return
	_ordering_pause = true
	var at := _pause_menu.get_index()
	var i := at + 1
	while i < get_child_count():
		var later := get_child(i) as CanvasItem
		if later != null and later.z_index <= _pause_menu.z_index:
			move_child(later, at)   # just under the Pause window
			at += 1
		i += 1
	_ordering_pause = false
# --- end repo check 2026-10-13 fx-code ---


## The bar's word when the pause menu's Concede is pressed before the duel
## has begun (campaign 2026-10-12, b6-2).
const TOSS_CONCEDE_NOTE := "The duel has not begun yet: there is nothing to concede."


func _on_pause_chosen(action: int) -> void:
	match action:
		DuelPause.Action.RESUME:
			_close_pause()
		DuelPause.Action.CONCEDE:
			# Never without the question. Losing a duel to a mis-key is the
			# worst thing this window can do, and the original already has
			# the confirmation for it — `@MENU_TERRITORY` entry 25, the
			# same `Yes, I'm sure` the territory menu's own Concede opens
			# ([method _ask_to_concede]). One window, not a second copy.
			_close_pause()
			# The pause menu opens over the coin toss and the opening hand
			# (campaign 2026-10-12, b6-2), but a duel that has not begun is
			# not conceded — the 2026-09-02 rule; Exit and Main menu leave.
			if _toss_active:
				_report(TOSS_CONCEDE_NOTE)
				return
			_territory_menu_pid = -1     # this concede is the HUMAN's
			_ask_to_concede()
		DuelPause.Action.RESTART_TEST:
			_close_pause()
			restart_test()
		DuelPause.Action.EXIT_DUEL:
			_close_pause()
			# A test's "duel config" is its Test hands screen, the
			# position as it was (DuelPause.TEST_ENTRIES: `Quit and edit`).
			if config.is_test():
				edit_test()
				return
			# A held duel asks, and its holder says where a yes goes
			# (review 2026-10-21, ui-1; [member leave_question]).
			if leave_question != "":
				_ask_to_leave()
				return
			get_tree().change_scene_to_file("res://game/setup_screen.tscn")
		DuelPause.Action.MAIN_MENU:
			_close_pause()
			# A held duel asks here too (the owner, 2026-10-21; [member
			# menu_question]), and its holder ends the run or the match.
			if menu_question != "":
				_ask_to_leave(true)
				return
			get_tree().change_scene_to_file("res://game/main.tscn")
		DuelPause.Action.QUIT:
			# NO PAUSE BUTTON SENDS THIS since 2026-12-08 (the owner: three
			# entries, [constant DuelPause.ENTRIES]); kept for a caller that
			# still sends it. UNDER IRONMAN A DUEL STILL BEING PLAYED ASKS
			# FIRST (campaign 2026-12-07, ironman 2): quit, it is left
			# unfinished, and the adventure settles it as lost when it is
			# taken up again — one click lost it. The holder's main-menu
			# question, in its window; a yes quits as below.
			if _quit_asks_first():
				_close_pause()
				_ask_to_leave(true, true)
				return
			_quit_game()


## Whether the quit door — the game window's close ([method
## _on_window_close_request]), or `QUIT` sent to [method _on_pause_chosen]
## — asks [member menu_question] first: an Ironman duel under way ([member
## Ironman.duel_held]), not over yet, whose holder asks (campaign
## 2026-12-07, ironman 2). Anything else quits at once.
func _quit_asks_first() -> bool:
	# A SUB-BATTLE'S TABLE ASKS WHILE THE DUEL UNDER IT IS PLAYED (robustness
	# campaign 2026-12-07, RD-4): decided, it stands [constant
	# SubgameTable.END_SECONDS] with its own game over, and `Exit game`
	# there quit at once — the Ironman duel left unfinished.
	var duel := game
	if _subgame_owner != null and is_instance_valid(_subgame_owner) and _subgame_owner.game != null:
		duel = _subgame_owner.game
	return Ironman.duel_held and menu_question != "" and duel != null and not duel.game_over


## The quit door's yes (`QUIT`, which no Pause button sends since
## 2026-12-08): the window's close (the bug pass of 2026-12-06) — every
## holder hears it first: an adventure's duel already over is finished and
## its result saved, as the window's X does — then the program ends. The
## close it sends is not asked about again (duel 6 below).
func _quit_game() -> void:
	_let_window_close()
	_send_close_down(get_tree().root)
	_end_process()


## THE CLOSE HANDED DOWN UNLOCKED, as the window's own X hands it (robustness
## campaign 2026-12-07, robduel's closing note): [param node], then each of
## its children in turn. [method Node.propagate_notification] holds each node
## locked while its children hear it, so a holder that shows something as
## it hears the close (the adventure's close-outs: the news, the end) failed
## with "Parent node is busy setting up children". The same nodes hear it;
## a child freed by an earlier one's handler is passed over.
static func _send_close_down(node: Node) -> void:
	node.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	for child in node.get_children(true):
		if is_instance_valid(child) and child.get_parent() == node:
			_send_close_down(child)


## Ends the process; a seam, so a test can count the quit instead.
func _end_process() -> void:
	get_tree().quit()


# --- smoothness campaign 2026-12-07, duel 6: the window's close asks too ---
## THE WINDOW'S CLOSE DURING AN IRONMAN DUEL STILL BEING PLAYED ASKS what
## Pause → `Exit game` asked until that button went on 2026-12-08 ([method
## _quit_asks_first]; the question keeps its title). The title bar's X,
## Alt+F4 or Cmd+Q quit at once, and the next load settled the duel as
## lost — the one click the 2026-12-07 fix took away from the Pause window.
## On a desktop only: while such a duel is played this screen turns the
## tree's `auto_accept_quit` off and answers the close itself with the same
## question in the same window; a yes quits as before. On the duel's end,
## or with the screen gone, the policy is handed back exactly as it was
## found — and never taken when it was already off (the deck builder and
## the draft session hold it so). Android's back and home and a killed
## process are as they were; nothing changes outside a held Ironman duel.
## True while THIS screen holds the window's close.
var _holds_window_close := false


## Take the window's close ([param claim]) or hand it back.
func _claim_window_close(claim: bool) -> void:
	if claim and not _holds_window_close and is_inside_tree() and get_tree().auto_accept_quit:
		get_tree().auto_accept_quit = false
		_holds_window_close = true
	elif not claim and _holds_window_close:
		_holds_window_close = false
		if is_inside_tree():
			get_tree().auto_accept_quit = true


## Hold the window's close exactly while it should ask: an Ironman duel
## played at a desktop's main table ([method _quit_asks_first]).
func _sync_window_close() -> void:
	_claim_window_close(_quit_asks_first() and subgame == null and OS.has_feature("pc"))


## Let the window go: this table's hold and its main table's.
func _let_window_close() -> void:
	_claim_window_close(false)
	if _subgame_owner != null and is_instance_valid(_subgame_owner):
		_subgame_owner._claim_window_close(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _thinking:
		# The window is closing: the decision is waited for first, so what
		# closes the duel reads a game no thread is moving ([ThinkGate]).
		_end_thought(true)
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _holds_window_close:
		_on_window_close_request()


## The close asked, under the title `Exit game` ([method _ask_to_leave]) —
## over a sub-battle by its table, which has the keys. A duel no longer asking (over since the hold
## was taken) lets the window go, as before.
func _on_window_close_request() -> void:
	if not _quit_asks_first() or not is_inside_tree():
		_let_window_close()
		_end_process()
		return
	var asker: DuelScreen = SubgameTable.table_of(self)
	if asker == null:
		asker = self
	if asker.is_paused():
		asker._close_pause()
	asker._ask_to_leave(true, true)
# --- end smoothness campaign 2026-12-07, duel 6 ---


# --- Test hands (2026-10-19): the test's two ways on ---

## The words on the test's own buttons: the Pause window's, the End of
## Duel window's and the strip's.
const RESTART_TEST := "Restart test"
## The strip's caption over a test — the table says what it is.
const TEST_CAPTION := "Test hands"

## A handover is under way: the next screen is built, this one is going.
## A second press in the same frame (a double click on `Restart test`)
## must not build a second one — the setup screen's `_leaving` rule.
var _handing_over := false

## The screen that took over from this one, the moment it is in the tree.
## Emitted either way; it matters to a host that is not the scene tree (a
## test), which owns the new screen from then on — the scene tree's own
## current scene is simply swapped.
signal handed_over(next: Control)


## `Restart test`: THE SAME TEST AGAIN, at once — a new duel screen with
## this one's config, so the same position on the same seed: the same
## random cards, the same library under them, the same coin flips. A
## different shuffle is one `Quit and edit` and `Go test!` away, which rolls a
## fresh seed. Nothing for a duel that is not a test.
func restart_test() -> void:
	if not config.is_test():
		return
	if _subgame_owner != null:
		_subgame_owner.restart_test()   # the test is the main table's
		return
	var again: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	again.config = config
	_hand_over_to(again)


## `Quit and edit` (the Pause window over a test), and the end of a test:
## back to the Test hands screen with
## this test's decks, seats and position ([member DuelConfig.position]).
## Loaded by path and untyped: the Test hands screen loads this one, and a
## typed name here would make the two scripts each other's dependency.
func edit_test() -> void:
	if not config.is_test():
		return
	if _subgame_owner != null:
		_subgame_owner.edit_test()   # the test is the main table's
		return
	var bench = load("res://game/test_hands_screen.tscn").instantiate()
	bench.config = config
	_hand_over_to(bench)


## Swap [param next] in for this screen: the scene tree's current scene
## when this is it (the setup screen's own `_start_battle` move), else
## [param next] goes beside this screen under its host, which hears of it
## through [signal handed_over].
func _hand_over_to(next: Control) -> void:
	if _handing_over or not is_inside_tree():
		next.free()
		return
	_handing_over = true
	if not (next is DuelScreen):
		_disarm_upright()   # upright: sideways now, so [param next] is built sideways (hupright-8)
	if _over_dialog != null and is_instance_valid(_over_dialog):
		_over_dialog.queue_free()
	_over_dialog = null
	_result_pending = false
	var tree := get_tree()
	if tree.current_scene == self:
		tree.root.add_child(next)
		tree.current_scene = next
	else:
		get_parent().add_child(next)
	handed_over.emit(next)
	queue_free()


## The strip's test controls under the large card: the `Restart test`
## button (which says this table is a test), at the strip's LEFT
## — Arrange, Expand, the log and the duel screen options run across its
## right. Built only over a test.
##
## ONE ROW, ACROSS THE STRIP (2026-10-19, the verification screenshots):
## stacked, the caption over the button, the button's lower half covered
## the player's deck name at the top of the block below — the strip has
## width to spare and no height, as Expand found before it. And the
## button is the era's stone button with its dark ink, the Done beside the
## Situation Bar's (the owner's *"the correct button"*, 2026-09-03): on
## the bar's pink stone its pale letters could hardly be read.
##
## THE CAPTION GAVE WAY (the polish pass, 2026-10-28): the strip's fourth
## button — the duel screen's own options, the owner's *"dedicated button
## under a large card"* — needs the room the `Test hands` caption stood
## in, and the strip has no second row. `Restart test` says what the table
## is on its own face; the caption's sentence leads its tooltip.
func _build_test_strip() -> void:
	var row := HBoxContainer.new()
	row.name = "TestStrip"
	row.add_theme_constant_override("separation", 4)
	row.set_anchors_preset(Control.PRESET_TOP_LEFT)
	row.offset_left = 4.0
	row.offset_top = 4.0
	# At the strip's LEFT LABEL SIZE ([constant STRIP_LABEL_FONT]): since
	# 2026-11-11 five buttons share the row, and at 14px it ran under the
	# fifth.
	var again := OriginalDialog.button(RESTART_TEST, Vector2(0, ArrangeButton.FACE.y))
	again.add_theme_font_size_override("font_size", STRIP_LABEL_FONT)
	again.name = "RestartTest"
	again.focus_mode = Control.FOCUS_NONE
	again.tooltip_text = "%s: this duel is a test — it began from the position on the Test hands screen, and nothing about it is recorded. %s: the same test again from its start, the same position and the same shuffle." % [TEST_CAPTION, RESTART_TEST]
	again.pressed.connect(restart_test)
	row.add_child(again)
	_qol_reserve.add_child(row)
# --- end Test hands ---


## `Concede` → `Yes, I'm sure` — `@MENU_TERRITORY` entries 24 and 25.
## *"You must confirm this decision."*
func _ask_to_concede() -> void:
	if _concede_dialog != null and is_instance_valid(_concede_dialog):
		return
	# Not under a sub-battle's table or its message (hunt of 2026-12-01,
	# duelui F1): the question would stand unseen under it, take its
	# clicks, and concede the duel the sub-battle is played inside.
	if SubgameTable.covers(self):
		return
	_concede_dialog = TerritoryMenu.concede_window(_concede_words())
	if subgame != null:
		SubgameTable.dress_concede(_concede_dialog)
	var yes := _concede_dialog.add_button(TerritoryMenu.CONCEDE_CONFIRM)
	yes.pressed.connect(_confirm_concede)
	var cancel := _concede_dialog.add_button("Cancel")
	cancel.pressed.connect(_cancel_concede)
	_fence_buttons([yes, cancel])   # smoothness 2026-12-07, duel 3
	_concede_dialog.closed.connect(func() -> void:
		_concede_dialog = null
		_resume_after_question())   # the bug campaign c12, h4-1
	add_child(_concede_dialog)
	# Cancel holds the focus, as on the leave question: the reflex Return
	# is the harmless answer (campaign 2026-12-02, duel F7).
	if is_inside_tree():
		cancel.grab_focus()


## WHAT CONCEDING COSTS, IN THE HOLDER'S WORDS (the bug campaign of
## 2026-12-16, hadv-2), or "" for the Concede question's own line. A holder
## whose question is titled `Concede` ([constant TerritoryMenu.CONCEDE_TITLE]
## — every adventure duel's, [WorldDuels]) says with it what a concession
## costs there: "your ante is lost", "you stake nothing", and for the Final
## Battle under One life "the adventure ends for good". The opening splash
## asked it; since the Pause window's `Exit duel` went (2026-12-08) nothing
## asked it once the duel had begun. Its yes stays this question's — the
## engine's concession, the End of Duel window, the same loss. A match's and
## a Gauntlet's question is about leaving the match or the run, not this
## duel, and a sub-battle's Concede gives up the sub-battle alone
## ([method SubgameTable.dress_concede]): those keep the line.
func _concede_words() -> String:
	if subgame != null or leave_question == "" or leave_title != TerritoryMenu.CONCEDE_TITLE:
		return ""
	return leave_question


## campaign 2026-10-12 f-duel (r2-6): a second press of Cancel in the same
## frame (a double click, a doubled tap) finds the question already closed.
func _cancel_concede() -> void:
	if _concede_dialog != null and is_instance_valid(_concede_dialog):
		_concede_dialog.dismiss()


func _confirm_concede() -> void:
	var seat := _concede_seat()
	if _concede_dialog != null and is_instance_valid(_concede_dialog):
		_concede_dialog.dismiss()
	_report(game.concede(seat))
	_refresh()


# --- review 2026-10-21 ui-1: leaving a held duel asks first ---
## The question a held duel's two doors open ([member leave_question]):
## the Concede question's own window — the dark stone, one line, `Yes, I'm
## sure` and `Cancel` — under the holder's title. `Cancel` holds the focus,
## so the reflex Return is the harmless answer, as on the Pause window.
## [param to_menu] asks [member menu_question] for Pause → `Quit to main
## menu` instead; a question already up for the other door gives way to it.
## [param to_quit] (with [param to_menu]): the quit door under Ironman — the
## game window's close, or `QUIT`, which no Pause button sends since
## 2026-12-08 ([method _quit_asks_first]) — the same question, and a yes
## quits.
func _ask_to_leave(to_menu := false, to_quit := false) -> void:
	if leave_question_open():
		if _leave_to_menu == to_menu and _leave_to_quit == to_quit:
			return
		_cancel_leave()
	_leave_to_menu = to_menu
	_leave_to_quit = to_quit
	# THE SPLASH'S FIVE SECONDS STOP whichever door asked (hunt of
	# 2026-10-21): only the splash's own button stopped them, so Pause →
	# `Exit duel` or `Return to main menu` over the splash asked, and at
	# zero its `Go!` answered the question no and tossed the coin.
	if _intro_overlay != null and is_instance_valid(_intro_overlay):
		_intro_overlay.set_process(false)
	_leave_focus = _focus_now()   # smoothness 2026-12-07, duel 4
	# THE QUIT DOOR'S OWN TITLE (smoothness 2026-12-07, duel 2): the Pause
	# window's word for it, not the holder's `Concede` over "Quit the game?".
	# `Exit game` stays in [constant DuelPause.ENTRIES] for this title, its
	# button gone since 2026-12-08.
	var title: String = DuelPause.ENTRIES[DuelPause.Action.QUIT] if to_quit else leave_title
	var dialog := OriginalDialog.create(title, Vector2(400, 180),
		"panel_dark_stone")
	dialog.z_index = LEAVE_Z
	var words := menu_question if to_menu else leave_question
	if to_quit and quit_question != "":
		words = quit_question
	var ask := OriginalDialog.label(words, 15)
	ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.body().add_child(ask)
	var yes := dialog.add_button(TerritoryMenu.CONCEDE_CONFIRM)
	yes.pressed.connect(_confirm_leave)
	var cancel := dialog.add_button("Cancel")
	cancel.pressed.connect(_cancel_leave)
	_fence_buttons([yes, cancel])   # duel 3: the keys stay in the question
	dialog.closed.connect(func() -> void:
		_leave_dialog = null
		_resume_after_question())   # the bug campaign c12, h4-1
	_leave_dialog = dialog
	add_child(dialog)
	# The opening stands still while it asks (duel 2, [method _hold_opening]),
	# and the splash's countdown it stopped above stays stopped after it.
	_hold_opening(true)
	_intro_counting = false
	if is_inside_tree():
		cancel.grab_focus()


## Is the held duel's question up (and not on its way out)?
func leave_question_open() -> bool:
	return _leave_dialog != null and is_instance_valid(_leave_dialog) \
		and not _leave_dialog.is_queued_for_deletion()


# --- the bug campaign c12, h4-1: the duel stands still while it asks ---
## IS THE PLAYER BEING ASKED whether to give the duel up — the Concede
## question, or a held duel's `Quit ...?`? Then the duel stands still.
## Neither is a centre popup of the cast chain, so neither is in [method
## _modal_open] (no rung of the cancel ladder, no Cancel on the bar), and
## the Pause window that opens both closes first — so the computer's
## dwell, armed by the pause's own closing refresh, fired under the
## question and played on: a turn went by (the log 6 → 11 lines, turn
## 1 → 2) in the two seconds the player spent reading it. [method
## _maybe_schedule_ai], [method _ai_step] and the standing orders and the
## automatic pass ([method _drive_advance]) all ask this now.
func _question_holds_duel() -> bool:
	if leave_question_open():
		return true
	if _table_notices != null and _table_notices.holds_duel():
		return true   # the 1997 Mana Burn! window, a card's coin window (campaign 2026-12-15)
	return _concede_dialog != null and is_instance_valid(_concede_dialog) \
		and not _concede_dialog.is_queued_for_deletion()


## The question went — Cancel, Esc, a yes, or the duel's end answering
## it: the duel goes on from where it stood. One redraw at the end of the
## frame arms the computer's dwell and the standing orders again; at the
## end of the frame, not at once, because the duel's end closes both
## questions from inside the engine's own announcement ([method
## _on_game_over]).
func _resume_after_question() -> void:
	_state_dirty = true
	if _refresh_pending:
		return
	_refresh_pending = true
	_refresh_after_engine.call_deferred()
# --- end the bug campaign c12, h4-1 ---


## `Cancel`, Esc, or the duel moving on under it: the question goes, and
## the player is where they were. A second press in the same frame finds it
## already gone (the Concede question's r2-6 rule).
func _cancel_leave() -> void:
	var closing: Node = _leave_dialog if is_instance_valid(_leave_dialog) else null
	if _leave_dialog != null and is_instance_valid(_leave_dialog):
		_leave_dialog.dismiss()
	_leave_dialog = null
	# The opening goes on unless the Pause window holds it (duel 2), and the
	# keys go back to what had them (duel 4).
	_hold_opening(false)
	_give_focus_back(_leave_focus, closing)
	_leave_focus = []


## `Yes, I'm sure`: the holder's to act on.
func _confirm_leave() -> void:
	if not leave_question_open():
		return
	_cancel_leave()
	if _leave_to_quit:
		_quit_game()   # campaign 2026-12-07, ironman 2
	elif _leave_to_menu:
		menu_confirmed.emit()
	else:
		leave_confirmed.emit()
# --- end review 2026-10-21 ui-1 ---


# --------------------------------------- the rest of the mini-menus (§6.12) --
#
# The tables and the evidence are in [CardMenu]; what is here is the
# wiring. Every one of them obeys `Duel.hlp`'s **Territory** rule —
# *"Depending on the situation, one or more of these options is
# available"* — by GREYING what we cannot offer rather than dropping it,
# so each menu reads as complete and the missing features read as missing.
# Every `Help...` is live since 2026-10-13 and opens the duel's mini help
# for the menu's subject ([method _open_mini_help]).

## Build one mini-menu in the duel's own stone and voice.
func _dress_menu(handler: Callable, menu_font: Font) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.id_pressed.connect(handler)
	menu.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	menu.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	menu.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	if menu_font != null:
		menu.add_theme_font_override("font", menu_font)
	menu.add_theme_font_size_override("font_size", 14)
	add_child(menu)
	ManaLines.wear_menu(menu)
	return menu


func _popup_menu_at(menu: PopupMenu, at: Vector2) -> void:
	if question_folded():
		return   # read, not played (issue #67)
	menu.reset_size()
	menu.position = Vector2i(at) + Vector2i(6, 0)
	menu.set_meta(MINI_HELP_AT, at)   # f-minihelp: where its Help... opens
	menu.popup()


## `@MENU_SMALLCARD` — a right-click on a card, the gesture `Duel.hlp`
## names in the same breath as the lift: *"Right-clicking on a card also
## opens a mini-menu"*, and *"You can also right-click and HOLD to bring a
## card in your hand to the front for as long as you hold the mouse
## button."* Both live on the same button, and the HOLD is what tells them
## apart — see [method _on_card_look].
## `Don't auto tap this card` is entry 4 of `@MENU_SMALLCARD`.
const CARD_MENU_NO_AUTO_TAP := 3
## `Original type` is entry 1 (the bug campaign c12, h4-7).
const CARD_MENU_ORIGINAL_TYPE := 0
const CARD_MENU_HAND_MANA := 100
## Circling Vultures' special action, on the card's own mini-menu too.
const CARD_MENU_DISCARD_SPECIAL := 101
## `Choose the mana for its payments` ([member _choose_mana]) — ours, after
## the 1997 table, on a card whose text asks for a mana payment.
const CARD_MENU_CHOOSE_MANA := 102
const CHOOSE_MANA_ENTRY := "Choose the mana for its payments"
## Pack 10 E2: a hand ability (cycling) on the card's own mini-menu — the
## id of live index i is this plus i (below [constant CARD_MENU_SPECIAL_BASE]).
const CARD_MENU_HAND_ABILITY_BASE := 120

func _hand_mana(inst: CardInstance) -> bool:
	if inst.zone != Mtg.Zone.HAND: return false
	for ability in inst.cur_mana_abilities:
		if ability.activation_zone == Mtg.Zone.HAND: return true
	return false


func _open_card_menu(inst: CardInstance, at: Vector2) -> void:
	if PotentialDrawCards.is_potential_draw(inst):
		return   # no card of the game: nothing in the menu is about it
	_card_menu_inst = inst
	CardMenu.build(_card_menu, CardMenu.SMALL_CARD)
	if _hand_mana(inst) and _is_human(inst.owner_id):
		_card_menu.add_separator()
		_card_menu.add_item("Activate mana ability from hand…", CARD_MENU_HAND_MANA)
	if inst.zone == Mtg.Zone.HAND and inst.data.discard_special_action \
			and _is_human(inst.owner_id) and _may_see_hand(inst.owner_id):
		_card_menu.add_separator()
		_card_menu.add_item("Discard %s (special action)" % inst.data.card_name,
			CARD_MENU_DISCARD_SPECIAL)
		# NOT WHILE ITS OWN CAST WAITS (H8-3, 2026-10-04): the discard took
		# the card out from under the pending cast, which stayed in PAYING
		# on a card in the graveyard — and a land tapped for it floated.
		var casting := _pending_card == inst
		_card_menu.set_item_disabled(_card_menu.get_item_index(CARD_MENU_DISCARD_SPECIAL),
			game.priority_player != inst.owner_id or casting)
		if casting:
			_card_menu.set_item_tooltip(_card_menu.get_item_index(CARD_MENU_DISCARD_SPECIAL),
				VULTURES_CASTING % inst.data.card_name)
	# Pack 10 E2: its abilities that work from the hand (cycling), as the
	# click's own menu offers them ([method _open_hand_action_menu]).
	var hand_abilities := _hand_ability_indices(inst)
	if not hand_abilities.is_empty() and _is_human(inst.owner_id) \
			and _may_see_hand(inst.owner_id) and _offers_hand_abilities():
		_card_menu.add_separator()
		for index in hand_abilities:
			var ability: ActivatedAbility = inst.cur_activated_abilities[index]
			_card_menu.add_item(hand_ability_label(ability), CARD_MENU_HAND_ABILITY_BASE + index)
			var ability_at := _card_menu.get_item_index(CARD_MENU_HAND_ABILITY_BASE + index)
			var why := _hand_ability_refusal(inst, index)
			_card_menu.set_item_disabled(ability_at, why != "")
			_card_menu.set_item_tooltip(ability_at, RefusalText.said(why) if why != "" else ability.text)
	# `Choose the mana for its payments` ([member _choose_mana]): on a card
	# whose own text asks for mana as it resolves — yours or an opponent's
	# (a Nether Void's toll is asked by the Void).
	if asks_for_mana(inst) and not _humans.is_empty():
		_card_menu.add_separator()
		_card_menu.add_check_item(CHOOSE_MANA_ENTRY, CARD_MENU_CHOOSE_MANA)
		var at_choose := _card_menu.get_item_index(CARD_MENU_CHOOSE_MANA)
		_card_menu.set_item_checked(at_choose, _choose_mana.has(inst.id))
	# The payments that belong to THIS card (H1-F1): the ransom its bite
	# left, a point of prevention bought for it.
	_card_specials = _special_actions_on(inst)
	if not _card_specials.is_empty():
		_card_menu.add_separator()
		_add_special_items(_card_menu, _card_specials, CARD_MENU_SPECIAL_BASE,
			_special_card_seat())
	# The mark is a property of THIS card, so its tick and its greying are
	# settled here: only a permanent that makes mana has anything to lock.
	var at_lock := _card_menu.get_item_index(CARD_MENU_NO_AUTO_TAP)
	if at_lock >= 0:
		var lockable := inst.zone == Mtg.Zone.BATTLEFIELD \
			and _is_human(inst.controller_id) \
			and not inst.cur_mana_abilities.is_empty()
		_card_menu.set_item_disabled(at_lock, not lockable)
		_card_menu.set_item_checked(at_lock, _no_auto_tap.has(inst.id))
	# `Original type` HAS SOMETHING TO SHOW ONLY ON A COPY (the bug campaign
	# c12, h4-7): anywhere else the card is what is printed on it, which is
	# what the Showcase already shows. Greyed, not dropped, as every entry
	# this table cannot offer is.
	var at_original := _card_menu.get_item_index(CARD_MENU_ORIGINAL_TYPE)
	if at_original >= 0:
		var copy := _shows_a_copy(inst)
		_card_menu.set_item_disabled(at_original, not copy)
		_card_menu.set_item_tooltip(at_original, "" if copy else ORIGINAL_TYPE_NOT_A_COPY)
	_popup_menu_at(_card_menu, at)


## Does [param inst]'s text ask for a MANA payment — "you may pay {4}",
## "unless that player pays {3}", echo, cumulative upkeep — so that
## `Choose the mana for its payments` has something to mean? A face-up
## permanent only: the menu offers the mark where it can be set before the
## payment comes. The test is [method HumanAgent.asks_for_mana], which the
## LAN referee asks too.
static func asks_for_mana(inst: CardInstance) -> bool:
	return HumanAgent.asks_for_mana(inst)


## Tick or untick `Choose the mana for its payments` on [param inst] and
## hand the seats at the screen the new marks. (A network table sends the
## seat's op instead — [method SgDuelView._toggle_choose_mana].)
func _toggle_choose_mana(inst: CardInstance) -> void:
	if not asks_for_mana(inst):
		return
	if _choose_mana.has(inst.id):
		_choose_mana.erase(inst.id)
		_note("%s: pays its costs automatically" % inst.data.card_name)
	else:
		_choose_mana[inst.id] = inst.layer_timestamp
		_note("%s: %s" % [CHOOSE_MANA_ENTRY, inst.data.card_name])
	_sync_mana_marks()
	_refresh()


## Hand every seat at the screen a copy of [member _choose_mana].
func _sync_mana_marks() -> void:
	for pid in _humans:
		var human: Variant = _humans[pid]
		if human != null and human.has_method("set_mana_marks"):
			human.set_mana_marks(_choose_mana)


## A MARK LIVES AS LONG AS ITS CARD (CR 400.7): a marked card that left the
## battlefield — or came back, stamped afresh — is unmarked, and the seats
## are handed the rest, as the LAN referee does (SgPracticeMatch
## ._settle_mana_marks). Never while a question holds a resolution open:
## its pre-flight replays read the seats' copies as they were.
func _drop_departed_mana_marks() -> void:
	if _choose_mana.is_empty() or game.awaiting_choice != null:
		return
	var dropped := false
	for id: Variant in _choose_mana.keys():
		var inst := game.find_instance(int(id))
		var stamp: Variant = _choose_mana[id]
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD \
				or (stamp is int and int(stamp) != inst.layer_timestamp):
			_choose_mana.erase(id)
			dropped = true
	if dropped:
		_sync_mana_marks()


# --- the bug campaign c12, h4-7: Original type ---
## Why `Original type` is greyed on a card that is no copy.
const ORIGINAL_TYPE_NOT_A_COPY := "Not a copy: the Showcase already shows this card as printed."


## Is [param inst] wearing another card's definition — a Clone, a Copy
## Artifact, a Vesuvan Doppelganger, a licid turned Aura — with its own
## printed card under it? A face-down card shows its back whatever it is.
func _shows_a_copy(inst: CardInstance) -> bool:
	return inst != null and not inst.face_down and inst.printed_data != null \
		and inst.data != inst.printed_data
# --- end the bug campaign c12, h4-7 ---


func _on_card_menu_chosen(id: int) -> void:
	if id == CardMenu.help_id(CardMenu.SMALL_CARD):   # f-minihelp
		_open_mini_help(HelpPages.MINI_CARD, _menu_anchor(_card_menu))
		return
	if id == CARD_MENU_HAND_MANA and _card_menu_inst != null and _hand_mana(_card_menu_inst):
		_open_ability_menu(_card_menu_inst, true)
		return
	if id == CARD_MENU_CHOOSE_MANA and _card_menu_inst != null:
		_toggle_choose_mana(_card_menu_inst)
		return
	if id == CARD_MENU_DISCARD_SPECIAL and _card_menu_inst != null \
			and _card_menu_inst.zone == Mtg.Zone.HAND:
		if _pending_card == _card_menu_inst:
			_report(VULTURES_CASTING % _card_menu_inst.data.card_name)
			return
		_report(game.discard_as_special_action(_card_menu_inst.owner_id, _card_menu_inst))
		_refresh()
		return
	if id >= CARD_MENU_HAND_ABILITY_BASE and id < CARD_MENU_SPECIAL_BASE:
		# Pack 10 E2: a hand ability chosen from the card's mini-menu.
		if _card_menu_inst != null and _card_menu_inst.zone == Mtg.Zone.HAND:
			_start_hand_ability(_card_menu_inst, id - CARD_MENU_HAND_ABILITY_BASE)
		return
	if id >= CARD_MENU_SPECIAL_BASE:
		var at := id - CARD_MENU_SPECIAL_BASE
		if at < _card_specials.size():
			_take_special_action(_special_card_seat(), _card_specials[at])
		return
	if _card_menu_inst == null or id < 0 or id >= CardMenu.SMALL_CARD.size():
		return
	var row: Dictionary = CardMenu.SMALL_CARD[id]
	if row.has("toggle"):
		_flip_display_toggle(String(row["toggle"]))
		return
	match id:
		# `Original type` and `Show full card` are the same view for a card
		# that is no copy, and that is the ORIGINAL's doing, not a
		# shortcut: *"the Showcase always displays the original card,
		# except for the text"* (`Duel.hlp`, **Showcase**), so the
		# Showcase IS the original type. §2.12's stamp reads the entry the
		# same way. ON A COPY they part (the bug campaign c12, h4-7): the
		# Showcase shows the card it copies, and `Original type` — *"what
		# this card was when it was cast, before any spells and effects
		# changed it"* — the card itself, a Clone as a Clone.
		0, 1:
			if _card_preview != null:
				# A CARD THAT IS FACE DOWN IN THE GAME IS FACE DOWN HERE
				# TOO. The hover and the right-hold both refuse to enlarge
				# one ([method _on_card_look]) and so does the graveyard
				# view ([method _on_graveyard_card]); this entry was the
				# door left open, and it named an Illusionary Mask creature
				# to whoever right-clicked it — the exact information the
				# card exists to hide (`docs/card-states.md` §5.1).
				# ...BUT TO ITS CONTROLLER (gap review 2026-11-10, CR 708.5).
				if not _may_show_face(_card_menu_inst):
					_card_preview.show_back()
				else:
					_card_preview.show_card(_card_menu_inst, "",
						id == CARD_MENU_ORIGINAL_TYPE)   # c12 h4-7
		CARD_MENU_NO_AUTO_TAP:
			# *"marks a land to be ignored — not tapped for mana — when you
			# auto-cast any spell or effect. The only way to tap a locked
			# land is manually, by clicking on it"* (`Duel.hlp`, topic
			# **Territory**). Toggles, for the same reason the Stops'
			# `Mark` does: the 1997 table ships no un-mark string.
			if _no_auto_tap.has(_card_menu_inst.id):
				_no_auto_tap.erase(_card_menu_inst.id)
				_note("%s: auto tap on" % _card_menu_inst.data.card_name)
			else:
				_no_auto_tap[_card_menu_inst.id] = true
				_note("Don't auto tap this card: %s"
					% _card_menu_inst.data.card_name)
			_refresh()


## A right-click on a deck stack opens `@MENU_LIBRARY`; a left click
## falls through to whatever the stack already did (nothing) — unless the
## seat at the screen may PLAY the top card of its own library (Pack 10
## E5, Temporal Aperture: "for as long as that card remains on top of your
## library, play with the top card of your library revealed and you may
## play that card without paying its mana cost"). Then the click shows the
## revealed card and starts its play, the hand's own chain: a land is
## played as the land drop, a spell asks its payment row ("Without paying
## its mana cost") first ([method MtgGame.can_play_from_zone] decides —
## never a hidden card: the permission names the revealed one).
func _on_pile_input(event: InputEvent, pid: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_library_menu(pid, mb.global_position)
	elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_click_library_top(pid)


## Pack 10 E5 — the left click on [param pid]'s library pile: play its
## top card when the seat at the screen may ([method _on_pile_input]).
## Only a quiet table starts something from a pile (the graveyard's rule,
## [method _on_graveyard_card]); anything else does nothing.
func _click_library_top(pid: int) -> void:
	var seat := _viewing_seat()
	if pid != seat or game.players[pid].library.is_empty():
		return
	var top: CardInstance = game.players[pid].library.back()
	if not game.can_play_from_zone(seat, top):
		return
	if _card_preview != null:
		_card_preview.show_card(top)
	if mode != Mode.NORMAL or _pending_card != null or game.priority_player != seat:
		return
	_click_hand_card(top)


## A right-click anywhere in the mana column opens `@MENU_MANAPOOL`. While
## a cast paid by hand waits (issue #24), a left click on a colour's row of
## [param pid]'s column gives the cast one mana of it, a double-click all
## of it the cast can use ([method _give_floating]).
func _on_mana_input(event: InputEvent, pid := -1) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_mana_menu.set_meta("pid", pid)
		_open_mana_menu(mb.global_position)
	elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and pid >= 0 \
			and _picks_from_pool(pid):
		var row := clampi(int((mb.position.y - POOL_ROW_TOP) / POOL_ROW_STEP), 0,
			POOL_ROWS.size() - 1)
		_give_floating(POOL_ROWS[row], mb.double_click)


## A right-click on the Showcase opens `@MENU_FULLCARD` — *"Right-click on
## the text area, then click on the Expand toggle."*
func _on_showcase_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_full_card_menu(mb.global_position)


## A right-click on the Attack window opens `@MENU_ATTACK`.
func _on_attack_window_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_attack_menu(mb.global_position)


## `@MENU_LIBRARY` — a right-click on a deck stack. *"The number of cards
## left in your library is represented inexactly, as in real life. If you
## must know, you can right-click on a library to find out the exact
## number of cards left in it."*
func _open_library_menu(pid: int, at: Vector2) -> void:
	_library_menu.set_meta("pid", pid)
	CardMenu.build(_library_menu, CardMenu.LIBRARY)
	if pid == _viewing_seat() and _deck_readable(pid):
		# Above `Help...`, which closes every one of these menus.
		_library_menu.remove_item(_library_menu.item_count - 1)
		_library_menu.add_item(YOUR_DECK, YOUR_DECK_ID)
		_library_menu.add_item(CardMenu.HELP, CardMenu.help_id(CardMenu.LIBRARY))
	_popup_menu_at(_library_menu, at)


# --- your deck (GitHub issue #59, 2027-01-01) ---
## `Your deck...` [ours], in your own library's menu above `Help...`: the list
## of the deck this seat plays ([DuelDeckList]), as it was when the duel
## began. On no other library, and not for a deck played unseen
## ([member DuelConfig.decks_unseen]).
const YOUR_DECK := "Your deck..."
const YOUR_DECK_ID := 100


## May the player at seat [param pid] look through the deck it plays?
func _deck_readable(pid: int) -> bool:
	return config != null and _is_human(pid) and pid < config.decks.size() \
		and not (config.decks[pid] as Array).is_empty() and not config.decks_unseen[pid]


## The list of seat [param pid]'s deck, over the table. It is a mini help to
## everything that asks ([method mini_help_open]): the table waits under it,
## the keys are its own, and a question closes it.
func _open_deck(pid: int) -> void:
	if not _deck_readable(pid):
		return
	if mini_help_open():
		_mini_help.dismiss()
	var panel := DuelDeckList.new()
	_mini_help = panel
	panel.closed.connect(_on_mini_help_closed.bind(panel))
	var called := config.deck_names[pid] if pid < config.deck_names.size() else ""
	var worn: Variant = config.printings[pid] if pid < config.printings.size() else {}
	panel.open_deck(self, "Your deck" if called == "" else "Your deck: %s" % called,
		config.decks[pid], worn if worn is Dictionary else {})
# --- end your deck ---


func _on_library_menu_chosen(id: int) -> void:
	if id == CardMenu.help_id(CardMenu.LIBRARY):   # f-minihelp
		_open_mini_help(HelpPages.MINI_LIBRARY, _menu_anchor(_library_menu))
		return
	if id == YOUR_DECK_ID:
		_open_deck(int(_library_menu.get_meta("pid", _human_seat())))
		return
	if id != 0:
		return
	var pid := int(_library_menu.get_meta("pid", _human_seat()))
	# `@CUECARD_OTHER` (`UIStrings.txt:673`) is where the two libraries get
	# their names: `Your library` and `%s library`.
	# NOT "Your" AT A PRIVATE HOTSEAT (hunt of 2026-10-21), where
	# [method _human_seat] is seat 0 whoever holds the screen: Player 2
	# was told Player 1's library was theirs. The graveyard plate's rule.
	var whose := "Your library" if pid == _human_seat() and not config.private_hotseat() \
		else "%s library" % _seat_word(pid)
	_note("%s: %d cards" % [whose, game.players[pid].library.size()])   # held (b6-9)


## A seat by name where "you" will not do: its seat label at a private
## hotseat (the End of Duel verdict's), its player's name anywhere else.
func _seat_word(pid: int) -> String:
	if config != null and config.private_hotseat():
		return DuelConfig.seat_label(pid)
	return game.players[pid].player_name


## A right-click on a hand WINDOW (not on a card in it — a card has its
## own menu) opens `@MENU_HAND`.
func _on_hand_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_hand_menu(mb.global_position)


## `@MENU_HAND` and `@MENU_MANAPOOL` — both complete. Until 2026-10-13
## both were entirely greyed, answering the gesture rather than swallowing
## it; now each one's `Help...` opens its mini help, and the pool's seven
## spends stay grey ([constant CardMenu.MANA_POOL] says why).
func _open_hand_menu(at: Vector2) -> void:
	CardMenu.build(_hand_menu, CardMenu.HAND)
	_popup_menu_at(_hand_menu, at)


func _open_mana_menu(at: Vector2) -> void:
	CardMenu.build(_mana_menu, CardMenu.MANA_POOL)
	# THE SPENDS COME ALIVE while a cast paid by hand waits (issue #24):
	# each colour the pool holds aside for it, and the artifact mana.
	var pid := int(_mana_menu.get_meta("pid", _pending_pid))
	_mana_menu.set_meta("pid", -1)
	if _picks_from_pool(pid):
		var pool: ManaPool = game.players[pid].mana_pool
		for row in POOL_ROWS.size():
			_mana_menu.set_item_disabled(_mana_menu.get_item_index(row),
				pool.aside_of(POOL_ROWS[row]) == 0)
		var artifact: Dictionary = pool.aside_buckets().get("artifact", {})
		var held := 0
		for color in artifact:
			held += int(artifact[color])
		_mana_menu.set_item_disabled(_mana_menu.get_item_index(POOL_MENU_ARTIFACT), held == 0)
	_popup_menu_at(_mana_menu, at)


# --- 2026-10-13 f-minihelp: the hand's and the pool's Help... ---
func _on_hand_menu_chosen(id: int) -> void:
	if id == CardMenu.help_id(CardMenu.HAND):
		_open_mini_help(HelpPages.MINI_HAND, _menu_anchor(_hand_menu))


func _on_mana_menu_chosen(id: int) -> void:
	if id == CardMenu.help_id(CardMenu.MANA_POOL):
		_open_mini_help(HelpPages.MINI_MANA_POOL, _menu_anchor(_mana_menu))
	elif id >= 0 and id < POOL_ROWS.size():
		_give_floating(POOL_ROWS[id])   # issue #24: `Spend 1 mana: <colour>`
	elif id == POOL_MENU_ARTIFACT:
		_give_artifact_mana()
# --- end f-minihelp ---


## `@MENU_FULLCARD` — the SHOWCASE's own menu, and its one live entry is
## the `Expand` toggle the help file describes.
## The visible Expand toggle. Writes through [method CardPreview.set_expand]
## like the menu entry does, and re-applies to the Showcase at once.
func _on_expand_toggled(on: bool) -> void:
	CardPreview.set_expand(on)
	if _card_preview != null:
		_card_preview.set_text_expanded(on)


func _open_full_card_menu(at: Vector2) -> void:
	CardMenu.build(_full_card_menu, CardMenu.FULL_CARD)
	var at_index := _full_card_menu.get_item_index(0)
	_full_card_menu.set_item_as_checkable(at_index, true)
	_full_card_menu.set_item_checked(at_index,
		CardPreview.expand_wanted())
	# `Help for this card...` needs a card to be about (f-minihelp): greyed
	# while the Showcase shows none, or shows a card face down.
	_full_card_menu.set_item_disabled(_full_card_menu.get_item_index(
		CardMenu.index_of(CardMenu.FULL_CARD, CardMenu.HELP_CARD)),
		_showcased_card() == null)
	_popup_menu_at(_full_card_menu, at)


func _on_full_card_menu_chosen(id: int) -> void:
	# --- 2026-10-13 f-minihelp: the Showcase's two Help entries ---
	if id == CardMenu.help_id(CardMenu.FULL_CARD):
		_open_mini_help(HelpPages.MINI_SHOWCASE, _beside_showcase(_menu_anchor(_full_card_menu)))
		return
	if id == CardMenu.index_of(CardMenu.FULL_CARD, CardMenu.HELP_CARD):
		_open_card_help(_beside_showcase(_menu_anchor(_full_card_menu)))
		return
	# --- end f-minihelp ---
	if id == 0 and _expand_button != null:
		# The menu and the button are two doors onto one setting, so each
		# has to show what the other did.
		_expand_button.set_expanded(not CardPreview.expand_wanted())
	if id != 0:
		return
	var on := not CardPreview.expand_wanted()
	CardPreview.set_expand(on)
	if _card_preview != null:
		_card_preview.set_text_expanded(on)


## `@MENU_ATTACK` / `@MENU_MINIMIZEDATTACK` — the Attack window's own
## menu, and the menu of the icon it shrinks to. One entry each, and both
## actions already existed.
func _open_attack_menu(at: Vector2) -> void:
	CardMenu.build(_attack_menu,
		CardMenu.MINIMIZED_ATTACK if _combat_minimized else CardMenu.ATTACK)
	_popup_menu_at(_attack_menu, at)


func _on_attack_menu_chosen(id: int) -> void:
	if id == 0:
		_on_combat_minimized(not _combat_minimized)
	elif id == CardMenu.help_id(CardMenu.ATTACK):   # f-minihelp
		_open_mini_help(HelpPages.MINI_COMBAT_WINDOW, _menu_anchor(_attack_menu))


# --- 2026-10-13 f-minihelp: the duel's mini help ---
#
# THE OWNER'S RULING (2026-10-13): *"Maybe here we only keep focused mini
# help hover over and leave the main help as is reachable from the main
# menu."* The Help screen closes to the title, so a duel cannot open it;
# every duel menu's `Help...` opens a small panel over the table instead,
# beside where the menu stood, with the short help for exactly that menu's
# subject ([DuelMiniHelp]; the words are [method HelpPages.mini]'s).
#
# THE DUEL WAITS while it is up, the way it waits under the Pause window
# and the card reader: [method _modal_open] counts it (no automatic pass,
# no card clicks, no Return or Space), [method _maybe_schedule_ai] arms no
# dwell and [method _ai_step] drops one already armed, and [method
# _drive_advance] holds a standing Run to / Done order. Closing it redraws,
# which arms a fresh dwell and resumes the order — the duel goes on exactly
# as it stood. Under it the Situation Bar grows no Cancel ([method
# _can_cancel]), and the keys reach the panel alone ([method _on_control]):
# Escape and the pad's B close it, the pause key closes it and opens the
# Pause window. At an SGManalink table it is the screen's alone: nothing is
# sent and the other seat waits for nothing. The duel there goes on under
# it, so a question for this seat closes it ([method _settle_question]) and
# any other window that arrives goes under it
# ([method DuelMiniHelp._on_host_children_changed]; repository check
# 2026-10-13).

## The meta each mini-menu carries: where it was opened, for the panel.
const MINI_HELP_AT := &"mini_help_at"
## The two subjects that are not a menu's own: one phase icon's help, and
## the card in the Showcase.
const MINI_HELP_PHASE := "phase"
const MINI_HELP_CARD := "card_help"


## Is the mini help up? Public, like [method is_paused]: the duel is
## standing still while it is.
func mini_help_open() -> bool:
	return _mini_help != null and is_instance_valid(_mini_help) and _mini_help.is_open()


## Open the mini help for one of [constant HelpPages.MINI_SUBJECTS] beside
## [param at].
func _open_mini_help(subject: String, at: Vector2) -> void:
	_show_mini_help(subject, HelpPages.mini(subject), at)


func _show_mini_help(subject: String, words: Dictionary, at: Vector2) -> void:
	if words.is_empty() or game == null:
		return
	if mini_help_open():
		_mini_help.dismiss()
	var panel := DuelMiniHelp.new()
	_mini_help = panel
	panel.closed.connect(_on_mini_help_closed.bind(panel))
	panel.open_on(self, subject, words, at)


func _on_mini_help_closed(panel: DuelMiniHelp) -> void:
	if _mini_help == panel:
		_mini_help = null
	# Redrawn on the next frame, once the panel's own input has finished:
	# that redraw arms the computer's dwell and resumes a standing order.
	_refresh.call_deferred()


## Where [param menu] was opened (its [constant MINI_HELP_AT]); the
## pointer when it does not say.
func _menu_anchor(menu: PopupMenu) -> Vector2:
	if menu != null and menu.has_meta(MINI_HELP_AT):
		return menu.get_meta(MINI_HELP_AT)
	return get_global_mouse_position()


## The card the Showcase shows face up, or null.
func _showcased_card() -> CardInstance:
	if _card_preview == null:
		return null
	var inst: CardInstance = _card_preview._shown
	return inst if inst != null and not inst.face_down else null


## The Showcase's helps open at its right edge rather than over it, so the
## card they are about stays in view beside them.
func _beside_showcase(at: Vector2) -> Vector2:
	if _card_preview == null or not _card_preview.is_inside_tree():
		return at
	return Vector2(maxf(at.x, _card_preview.get_global_rect().end.x), at.y)


## `Help for this card...`: what the Help says about the Showcase's card.
func _open_card_help(at: Vector2) -> void:
	var inst := _showcased_card()
	if inst == null:
		return
	_show_mini_help(MINI_HELP_CARD, HelpPages.mini_card(inst.data.card_name,
		inst.data.oracle_text, (inst.data.supertypes & Mtg.Supertype.BASIC) != 0), at)


## `@MENU_GRAVEYARD` on a graveyard or exile plate: the three views, each
## the one overlay ([GraveyardView]) and greyed while its own pile is
## empty, and `Help...`.
func _open_graveyard_menu(pid: int, at: Vector2) -> void:
	if _grave_menu == null or game == null:
		return
	_grave_menu.set_meta("pid", pid)
	CardMenu.build(_grave_menu, CardMenu.graveyard_table(game))   # 2026-12-18 D3: by the rules
	var players: Array = game.players
	var live := [not players[pid].graveyard.is_empty(), not players[pid].exile.is_empty(),
		not (players[0].ante.is_empty() and players[1].ante.is_empty())]
	for i in live.size():
		_grave_menu.set_item_disabled(_grave_menu.get_item_index(i), not live[i])
	_popup_menu_at(_grave_menu, at)


func _on_graveyard_menu_chosen(id: int) -> void:
	if id == CardMenu.help_id(CardMenu.GRAVEYARD):
		_open_mini_help(HelpPages.MINI_GRAVEYARD, _menu_anchor(_grave_menu))
		return
	if id < 0 or id > 2:
		return
	var pid := int(_grave_menu.get_meta("pid", _human_seat()))
	if _grave_open_pile != pid:
		_open_graveyard(pid)


## A right-click on a graveyard or exile plate. The left click keeps what
## it did ([method _on_grave_pile_clicked]).
func _on_grave_plate_input(event: InputEvent, pid: int) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_on_grave_pile_clicked(pid)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_graveyard_menu(pid, mb.global_position)


## `@MENU_SPELLCHAIN` on a right-click of the tan band over a card on the
## chain or of the chain's title band — `Minimize` / `Help...` — and its
## twin `@MENU_MINIMIZEDSPELLCHAIN`, `Restore` / `Help...`, on the band
## while the chain is minimized (the polish pass: both live).
func _open_chain_menu(at: Vector2) -> void:
	if _chain_menu == null:
		return
	CardMenu.build(_chain_menu, CardMenu.MINIMIZED_SPELL_CHAIN
		if _chain_minimized else CardMenu.SPELL_CHAIN)
	_popup_menu_at(_chain_menu, at)


func _on_chain_menu_chosen(id: int) -> void:
	if id == 0:
		_set_chain_minimized(not _chain_minimized)
	elif id == CardMenu.help_id(CardMenu.SPELL_CHAIN):
		_open_mini_help(HelpPages.MINI_SPELL_CHAIN, _menu_anchor(_chain_menu))


# --- the polish pass 2026-10-28 (P3): the Spell Chain minimizes ---
## `@WINDOWTITLES[2]`, the chain window's own title.
const CHAIN_TITLE := "Spell Chain"
## `Minimized spell chain` (`UIStrings.txt:670`) — the cue the 1997 tab
## carried; ours says it over the band while the chain is minimized.
const CHAIN_MINIMIZED_CUE := "Minimized spell chain"
## The title band's height; it stands over the column's top (y 150), so
## a short chain's first card stays where it always stood.
const CHAIN_HEAD_H := 22.0


## Is the chain minimized? (The band stays; the cards go.)
func chain_minimized() -> bool:
	return _chain_minimized


## Minimized AND hidden: a spell being AIMED shows the chain whatever the
## band says, because a counterspell's target is a card on it.
func _chain_folded() -> bool:
	return _chain_minimized and mode != Mode.TARGETING


## MINIMIZE / RESTORE — manual p.122: *"you can minimize the Spell Chain
## window by clicking in its upper right corner. To restore the minimized
## window, click on the window icon"*. The corner is the band's gadget,
## and the icon is the band itself: the Phase Bar's one centre band is
## the Combat window's ([member _window_icon]), so the chain's tab stands
## where the chain does [ours]. A fresh chain opens again
## ([method _rebuild_stack]), as a fresh attack opens its window.
func _set_chain_minimized(on: bool) -> void:
	if _chain_minimized == on:
		return
	_chain_minimized = on
	_play_sfx("sfx_button")
	if game != null:
		_refresh()   # the column, the band and the arrows they spring from


## The band's words, for the tests and the eye.
func _chain_head_text() -> String:
	return _chain_head_label.text if _chain_head_label != null else ""


## The band: one card wide (it grows for its words), the Situation Bar's
## stone, the count of the chain and of any objects slid under it, and
## the gadget at the right.
func _build_chain_head() -> void:
	_chain_head = PanelContainer.new()
	_chain_head.name = "SpellChainHead"
	_chain_head.add_theme_stylebox_override("panel", OriginalDialog.bar_style(2.0))
	# Its FOOT is pinned 2 px over the column's top, and it grows upward
	# and rightward for its words.
	_chain_head.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_chain_head.offset_left = _chain_box.offset_left
	_chain_head.offset_bottom = _chain_box.offset_top - 2.0
	_chain_head.offset_top = _chain_head.offset_bottom - CHAIN_HEAD_H
	_chain_head.offset_right = _chain_head.offset_left + MiniCard.SIZE.x
	_chain_head.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_chain_head.custom_minimum_size = Vector2(MiniCard.SIZE.x, CHAIN_HEAD_H)
	_chain_head.z_index = _chain_box.z_index
	_chain_head.mouse_filter = Control.MOUSE_FILTER_STOP
	_chain_head.visible = false
	_chain_head.gui_input.connect(_on_chain_head_input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_chain_head.add_child(row)
	_chain_head_label = OriginalDialog.label(CHAIN_TITLE, 12, true)
	_chain_head_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chain_head_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chain_head_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_chain_head_label)
	# The Combat window's own gadget, the same glyphs (`@MENU_ATTACK`'s
	# Minimize is ▼ there).
	# Lettered while the band is up ([method _dress_chain_head]; the
	# smoothness pass, 0.50.66): `▼` asks the system for a font, 3 ms.
	_chain_gadget = OriginalDialog.bar_button("", Vector2(20.0, 16.0))
	_chain_gadget.focus_mode = Control.FOCUS_NONE
	_chain_gadget.pressed.connect(func() -> void:
		_set_chain_minimized(not _chain_minimized))
	row.add_child(_chain_gadget)
	add_child(_chain_head)
	# The pile carries it over its first entry, wherever it hangs (issue #23).
	_chain_box.head = _chain_head
	_chain_box.under_band_changed.connect(func(_count: int) -> void:
		_dress_chain_head())
	if _arrows != null:
		_arrows.chain_anchor = _chain_head
		# A covered entry's arrow starts at its name bar (issue #23).
		_arrows.chain_column = _chain_box


func _dress_chain_head() -> void:
	if _chain_head == null:
		return
	var count := game.stack.size() if game != null else 0
	_chain_head.visible = count > 0
	var folded := _chain_folded()
	var words := "%s (%d)" % [CHAIN_TITLE, count]
	var buried := _chain_box.under_band if not folded else 0
	if buried > 0:
		words += " · %d not shown" % buried
	_chain_head_label.text = words
	if count > 0:
		_chain_gadget.text = "▲" if _chain_minimized else "▼"
	_chain_gadget.tooltip_text = "Restore" if _chain_minimized else "Minimize"
	_chain_head.tooltip_text = CHAIN_MINIMIZED_CUE if folded else ""


## A left click on the minimized band restores it (the window icon's
## job); a right click opens the chain's menu either way.
func _on_chain_head_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and _chain_minimized:
		_set_chain_minimized(false)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_chain_menu(mb.global_position)
# --- end the polish pass (P3): the Spell Chain minimizes ---


func _on_chain_band_input(event: InputEvent, band: Control) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		band.accept_event()
		_open_chain_menu(mb.global_position)
# --- end 2026-10-13 f-minihelp ---


## `Duel Options...`, entry 17 of `@MENU_TERRITORY` (§6.4). Everything in
## the panel writes its setting the moment it is touched, so closing it is
## the only thing this has to react to — and what it reacts WITH is a full
## redress: the territory ground, the small cards' badges and P/T, and the
## cue-card tooltips are all rebuilt from the new values.
func _open_duel_options() -> void:
	if _options_dialog != null and is_instance_valid(_options_dialog):
		return
	_options_dialog = DuelOptions.window()
	_options_dialog.closed.connect(_on_duel_options_closed)
	add_child(_options_dialog)


func _on_duel_options_closed() -> void:
	_options_dialog = null
	# The territory ground is built once, in _build_ui, so a colour or
	# style change has to be painted onto the live halves.
	for pid in 2:
		_redress_territory(pid)
	_refresh()


# --- the polish pass 2026-10-28 (P3): the duel screen's own options ---
## The reserve strip's fourth button: ONE window, and a second press while
## it is up opens nothing.
func _open_screen_options() -> void:
	if _screen_options_dialog != null and is_instance_valid(_screen_options_dialog):
		return
	_screen_options_dialog = DuelScreenOptions.window(_screen_options_door)
	_screen_options_dialog.closed.connect(_on_screen_options_closed)
	add_child(_screen_options_dialog)


## The window's foot: the 1997 `Duel Options...` — this one closes first,
## so one window stands at a time.
func _screen_options_door() -> void:
	if _screen_options_dialog != null and is_instance_valid(_screen_options_dialog):
		_screen_options_dialog.dismiss()
	_open_duel_options()


## Everything in the window writes as it is touched; closing it redresses
## what reads it: the chrome's scale, the small cards' stripes, the log's
## lines (an open log window is refilled, so the switch reaches the lines
## already written) and the chain's words.
func _on_screen_options_closed() -> void:
	_screen_options_dialog = null
	_check_upright()   # `Upright table:` (campaign 2026-12-18)
	_apply_ui_scale()
	if _card_preview != null:   # `Showcase on hover:`
		_card_preview.hover_pause_ms = DuelScreenOptions.hover_pause_ms()
	if duel_log_is_open():
		_close_duel_log()
		_open_duel_log()
	if game != null:
		_refresh()


## THE UI SCALE ([constant DuelScreenOptions.UI_SCALE_KEY]) on the duel's
## CHROME — the Situation Bar, the mini-menus' letters, the dialogs (the
## question on its scrim among them), the Pause window, the duel log and
## the mini help ([method DuelMiniHelp._build]) — and not on
## the table: one card size is the 1997 rule (`set_smallcard_size`), and a
## whole-window zoom has no room on the 800 logical rows the duel is laid
## out on. Each piece grows about its own anchor: the bar from its top
## left corner at the seam (h4-3), a dialog about its centre, the log from
## its corner.
## The coin toss and the opening hand's window keep their size, and the
## switch's words say so (0.50.65 bug campaign, k3-3): [OpeningWindow] is
## built around two full-size cards that never rescale, and at 150% it
## would be wider than the screen.
func _apply_ui_scale() -> void:
	var s := DuelScreenOptions.ui_scale()
	if _situation_bar != null:
		# Upright the whole table is drawn at 125-150% and the bar spans the
		# canvas: it keeps its own size there ([UprightTable]).
		var bar_scale := 1.0 if upright_on() else s
		_situation_bar.scale = Vector2(bar_scale, bar_scale)
		_pivot_situation_bar()
	for child in get_children():
		if child is PopupMenu:
			(child as PopupMenu).add_theme_font_size_override("font_size", roundi(MENU_FONT_SIZE * s))
		elif child is OriginalDialog:
			_scale_dialog(child)
		elif child is DuelLog:
			(child as DuelLog).set_ui_scale(s)
			_fit_duel_log()   # r3-5
		elif child is DuelPause:
			(child as DuelPause).set_ui_scale(s)   # k3-3
	# The question's dialog stands on its scrim (k3-3).
	if _choice_overlay != null and is_instance_valid(_choice_overlay):
		for child in _choice_overlay.get_children():
			if child is OriginalDialog:
				_scale_dialog(child)
	_fit_prompt()   # the bar's sentence at its new size (k3-4)
	if _chain_box != null:
		_chain_box.queue_sort()
	_keep_lands_under_the_bar()   # the land row under the bar's foot (2026-12-15)


## The mini-menus' letter size at 100% — `_dress_menu`'s and the four
## long-lived menus' own.
const MENU_FONT_SIZE := 14


## The bar grows from its left end and DOWN FROM ITS TOP EDGE, which stays
## where it stands at 100% (0.50.66 bug campaign, h4-3). It grew about its
## middle row until then, and at 150% climbed 9 rows over the opponent's
## hand window, whose default corner hangs its title bar just above the
## seam: "Opponent (n)" and its ↑ were half hidden at 1280x800 under an
## ordinary prompt. Downward the bar lies over the player's half, as at
## 100%: only a sentence long enough to reach the player's own window
## (x 1120 at its home, the screen's right edge) meets its title bar, which the middle
## pivot covered nearly as far.
func _pivot_situation_bar() -> void:
	if _situation_bar != null:
		_situation_bar.pivot_offset = Vector2.ZERO


func _on_child_entered_for_scale(node: Node) -> void:
	if node is OriginalDialog:
		_scale_dialog(node)


## A dialog grows about its centre (it stands centred), and keeps the
## pivot there as it grows to its lines ([method OriginalDialog.fit_height]);
## [method OriginalDialog.keep_on_screen] measures it as drawn.
func _scale_dialog(dialog: Control) -> void:
	var s := DuelScreenOptions.ui_scale()
	if upright_on():
		s = _upright.dialog_scale(dialog, s)   # upright: never wider than the canvas
	dialog.scale = Vector2(s, s)
	dialog.pivot_offset = dialog.size * 0.5
	if not dialog.has_meta(&"ui_scale_pivot"):
		dialog.set_meta(&"ui_scale_pivot", true)
		dialog.resized.connect(func() -> void: dialog.pivot_offset = dialog.size * 0.5)
	if dialog.is_inside_tree() and dialog.has_method("keep_on_screen"):
		dialog.keep_on_screen()
# --- end the polish pass (P3): the duel screen's own options ---


# --- 0.50.65 bug campaign, k3-4: the bar's sentence on the screen ---
## THE BAR'S SENTENCE STAYS ON THE SCREEN (0.50.65 bug campaign, k3-4). The
## bar grows to the right for its words, and at 150% a long refusal ("Illegal
## blocker. can't block creatures whose power is at least this creature's
## toughness") drew it out to x 1398 on a 1280 screen, its last word cut
## off. The sentence keeps its row while it fits between the buttons and
## the screen's right edge (less [constant BAR_RIGHT_MARGIN]), as drawn —
## the bar's scale included — and folds onto a second row when it does
## not; a line that fits is laid out exactly as before. Run whenever the
## bar's row asks for a new size (a new sentence, Cancel or Skip coming or
## going), on a new scale and on a new screen size.
func _fit_prompt() -> void:
	if _prompt_label == null or _situation_bar == null or size.x <= 0.0:
		return
	var upright := upright_on()
	var s := maxf(_situation_bar.scale.x, 0.01)
	var room := size.x - 2.0 if upright else (size.x - _situation_bar.position.x - BAR_RIGHT_MARGIN) / s
	var cap := maxf(80.0 if upright else PROMPT_MIN_WIDTH, room - _bar_chrome_width())
	if _prompt_symbols != null and _prompt_symbols.visible:
		# Measure the same grouped symbols we draw. A long cost can move
		# to the next line without splitting its adjacent mana symbols.
		var limit := floorf(cap)
		var shaped := ManaText.build(_prompt_symbols.text, _prompt_symbols.get_theme_font("font"),
			_prompt_symbols.get_theme_font_size("font_size"), limit,
			_prompt_symbols.get_theme_constant("line_spacing"))
		var para: TextParagraph = shaped["para"]
		var width := limit if upright or para.get_line_count() > 1 else clampf(
			ceilf(para.get_size().x), PROMPT_MIN_WIDTH, limit)
		var height := ceilf(para.get_size().y)
		_prompt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_prompt_label.custom_minimum_size = Vector2(width, height)
		_prompt_symbols.offset_top = -ceilf(height / 2.0)
		_prompt_symbols.offset_bottom = floorf(height / 2.0)
		return
	if upright:
		# Upright the sentence fills the bar between its phase icon and its
		# buttons, and folds onto the bar's second row when it is long.
		_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_prompt_label.custom_minimum_size.x = floorf(cap)
		return
	var font := _prompt_label.get_theme_font("font")
	if font == null:
		return
	var natural := font.get_multiline_string_size(_prompt_label.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		_prompt_label.get_theme_font_size("font_size")).x
	natural += 2.0 * _prompt_label.get_theme_constant("outline_size")
	var box := _prompt_label.get_theme_stylebox("normal")
	if box != null:
		natural += box.get_minimum_size().x
	if natural <= cap:
		_prompt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_prompt_label.custom_minimum_size.x = PROMPT_MIN_WIDTH
	else:
		_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_prompt_label.custom_minimum_size.x = floorf(cap)


## The sentence's least room on the bar — its width since the bar was built.
const PROMPT_MIN_WIDTH := 340.0
## The bar's own seat: x from the screen's left, y from the seam (its
## anchor, the screen's middle row). It leaves it only to stand over a pile
## opened for a target ([method _layer_graveyard], issue #20).
const BAR_SEAT := Vector2(372, -18)


## [constant BAR_SEAT] beside the column as wide as it is now (Card view:
## Dynamic, [method _fit_card_view]).
func bar_seat() -> Vector2:
	var wider := (_card_preview.scale.x - 1.0) * CardPreview.SIZE.x \
		if _card_preview != null and not upright_on() else 0.0
	return BAR_SEAT + Vector2(wider, 0)
## The bar over every window of the duel; under an open pile only while
## that pile is being looked at ([constant GraveyardView.Z], issue #20).
const BAR_Z := 90
## How near the screen's right edge the bar may come (k3-4).
const BAR_RIGHT_MARGIN := 8.0


## What the bar spends besides its sentence, in its own units: the stone's
## margins, and each button showing with the row's gap after it.
func _bar_chrome_width() -> float:
	var width := 0.0
	var stone := _situation_bar.get_theme_stylebox("panel")
	if stone != null:
		width += stone.get_minimum_size().x
	var row := _prompt_label.get_parent() as BoxContainer
	if row == null:
		return width
	var gap := row.get_theme_constant("separation")
	for child in row.get_children():
		if child == _prompt_label or not (child is Control) or not (child as Control).visible:
			continue
		width += (child as Control).get_combined_minimum_size().x + gap
	return width
# --- end 0.50.65 bug campaign, k3-4 ---


## THE GROUND NODE for one half — `Your territory background` (§6.4).
##
## The PLAYER's half answers to the two lists in the Duel Options panel
## (and to the same pair on the battle-setup screen, which writes the same
## two settings); the opponent's never does — `Duel.hlp`, **Dueling
## Options**: *"You cannot do anything to change the background in your
## opponent's territory; it matches the predominant color in her deck."*
##
## [TerritoryGround] decides how the chosen style is drawn — a framed
## pattern nine-patches, a wallpaper of mana symbols tiles, a line drawing
## covers — and paints one itself when the 1997 art is absent, so this
## always gets a node back.
##
## A SEAT THE CALLER DRESSED wears its own ([member DuelConfig.territories],
## the bug campaign c12): the adventure's duels put the hero's playmat on
## seat 0, and the Duel Options answer only for what an entry leaves out
## ([method DuelOptions.ground_for]).
func _ground_node(pid: int) -> Control:
	var choice := _ground_choice(pid)
	var ground := TerritoryGround.node(String(choice["color"]),
		String(choice["type"]))
	ground.modulate = GROUND_DIM
	return ground


## The `{color, type}` seat [param pid]'s half wears (the bug campaign
## c12: [member DuelConfig.territories]). At a hotseat table each seat
## wears its own choice (the owner, 2026-11-18).
func _ground_choice(pid: int) -> Dictionary:
	var entry: Variant = config.territories[pid] \
		if pid < config.territories.size() else {}
	return DuelOptions.ground_for(pid, _human_seat(), config.panel_colors[pid],
		entry if entry is Dictionary else {}, config.hotseat_privacy)


## Repaint one half's ground from the current Duel Options (§6.4). The
## node is REPLACED rather than repointed: the three styles are drawn by
## different kinds of Control (a nine-patch, a tiled rect, a covering
## rect), so changing the style changes the node.
func _redress_territory(pid: int) -> void:
	var rows: Control = _half_rows[pid]
	if rows == null:
		return
	var holder: Control = rows.get_parent()
	if holder == null:
		return
	# Only the ground goes: the free layer beside it holds the cards the
	# player has moved by hand, and a change of wallpaper is no reason to
	# lose them (it used to take the layer with it, 2026-09-07).
	for child in holder.get_children():
		if child != rows and child != _free_layers[pid]:
			holder.remove_child(child)
			child.queue_free()
	var ground := _ground_node(pid)
	holder.add_child(ground)
	holder.move_child(ground, 0)


## One `Go to:` entry. Thirteen of them are the SAME destinations **Run
## to** already reaches from the bars, resolved through the same driver —
## the menu is the reading route to them, not a second mechanism. The
## fourteenth, `Go to: next phase`, is the original's other verb: *"ends
## the current phase and moves you on to the next one."*
func _order_go_to(index: int) -> void:
	if index < 0 or index >= TerritoryMenu.GO_TO.size():
		return
	var entry: Dictionary = TerritoryMenu.GO_TO[index]
	if int(entry["where"]) == TerritoryMenu.Where.NEXT_PHASE:
		_order_next_phase()
		return
	var here: int = _phase_key()[0]
	_order_run_to(TerritoryMenu.half_for(entry, here),
		int(entry["bar"]), int(entry["slot"]))


## Feed the arrow layer, LAST — every card widget it anchors on was just
## rebuilt above, so the arrows must be worked out after the rebuild, not
## before it (target_arrows.gd resolves the actual pixels at draw time).
func _update_arrows() -> void:
	if _arrows == null:
		return
	var picked: Array = []
	var aiming: CardInstance = null
	if mode == Mode.TARGETING:
		aiming = _pending_card
		for group in _pending_groups:
			picked.append_array(group)
	_arrows.rebuild(game, _block_map, aiming, picked)


## THE DAMAGE MARKERS (§6.20b). One yellow card per packet waiting in an
## open prevention window, anchored on whatever the damage is aimed at.
##
## The layer is told which packets the pending cast MAY take and which it
## already HAS, so a marker wears the same frame a card would in the same
## situation — [constant MiniCard.Highlight.TARGET_LEGAL] while it is a
## legal choice, TARGET_CHOSEN once picked. Both lists are empty unless a
## [constant TargetSpec.Kind.DAMAGE] slot is actually open, which is what
## keeps the markers quiet the rest of the time: they are still on the
## table (the player has to see what is coming), just not lit.
func _update_damage_markers() -> void:
	if _damage_markers == null:
		return
	var legal: Array = []
	var chosen: Array = []
	var slot := _damage_slot()
	if not slot.is_empty():
		var spec: TargetSpec = slot["spec"]
		for ref in _aim_targets(spec):
			legal.append(ref.packet_id)
		for ref in _pending_groups[_pending_slot]:
			if ref.is_damage:
				chosen.append(ref.packet_id)
	_damage_markers.rebuild(game, not slot.is_empty(), legal, chosen)


## The open targeting slot, when it is one that wants DAMAGE — otherwise
## an empty dictionary. Both the marker highlighting and the 1997 prompt
## ask the same question, so they ask it in one place.
func _damage_slot() -> Dictionary:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return {}
	var slot: Dictionary = _pending_slots[_pending_slot]
	if slot["spec"].kind != TargetSpec.Kind.DAMAGE:
		return {}
	return slot


## A damage marker was clicked — the 1997 gesture `Duel.hlp` describes
## three times over (*"click on any valid target — a card, a damage
## marker, or whatever"*). It goes down exactly the path a card click
## does; only the ref's arm differs.
func _on_damage_marker_clicked(packet: DamagePacket) -> void:
	if game == null or game.game_over:
		return
	if mode != Mode.TARGETING:
		return
	_try_take_target(TargetRef.damage(packet))


## The 1997 words for a chain object, from the tags the original captions
## its chain objects with — and NOT from `Legacy.csv`'s per-card
## `Effect Title` column, which is where the reference screenshot's
## *"Ability Effect"* actually comes from (row `0539,"Urza's Avenger"`;
## `windows.c:1533` reads `effect_title_text` for csvid 903 effect cards).
## We carry no effect-card table, so the generic captions are the ones we
## can say truthfully:
##
##     @PROMPT_CAST1  Program/UIStrings.txt:1118  %s casts...
##                                                %s casts...\nX is %d.
##     @PROMPT_TAP1                        :1123  %s activates...
##     @PROMPT_PROC1                       :1134  %s processes...
##
## The `%s` is the PLAYER: `src/functions/events.c:563` loads
## `PROMPT_PROC1` and fills it with `opponent_name`. Each tag's SECOND
## line is the X variant — the original puts an X spell's chosen value on
## the chain object itself, which is why our own `x_value` rides here.
func _chain_caption(item: StackItem) -> String:
	var who: String = game.players[item.controller].player_name
	var line := "%s casts..." % who
	match item.kind:
		Mtg.StackKind.ABILITY:
			line = "%s activates..." % who
		Mtg.StackKind.TRIGGER:
			line = "%s processes..." % who
	if item.x_value > 0:
		line += "\nX is %d." % item.x_value
	return line


# --- the bug campaign c12, h4-2: the Spell Chain fits the screen ---
## THE SPELL CHAIN'S COLUMN. It was a plain [VBoxContainer] at a fixed
## (362, 150), and a VBox only grows: six objects on the chain (X spells
## and Bolts in turn) ended at 310, 442, 608, 740, 906 and 1038 on a screen
## 800 tall — the fifth showed its caption, the sixth nothing, and the
## Situation Bar (z 90, at the seam) sat over the second one's card. So it
## became a column that lays its entries out itself, the way
## [SqueezeColumn] lays out a territory's rows, and keeps them off [member
## keep_clear], the Situation Bar.
##
## A PILE (issue #23, 2026-12-08, the owner's pick D). The column then
## stood its entries 6 px apart while they fit and around the Situation
## Bar, and a player pumping a creature got whole cards down the board's
## left edge, the last over the very creature being pumped: *"When using
## abilities like pumping a creature, it makes for a huge mess of ability
## boxes. Make them stack with a small title bar that is visible for
## each."* So every entry but the LAST, the top of the chain, the object
## that resolves next, slides under the next one and shows its card's name
## bar alone, as a card in a land pile does ([constant NAME_BAR] =
## [constant CardPile.OVERLAP]); its tan band goes while it is covered
## (its words stay its tooltip). The top of the chain keeps its band and
## shows whole, so ONE object stands exactly as it always did. The pile
## hangs from the column's top (y 150) while it ends above the Situation
## Bar; a taller one RISES instead of crossing it, the title band
## ([member head]) with it, as far as the screen's top; past that the
## OLDEST go under the title band, which counts them (the polish pass's
## overflow, kept). The pointer on a covered name bar LIFTS that entry
## whole over the ones after it ([method lift_at]) — its card, never a
## band, so the name bar stays under the pointer and a click still names
## the entry. An arrow from a covered entry starts at its name bar
## ([method strip_of], [member TargetArrows.chain_column]). A run of the
## same activation is one entry ([method DuelScreen._dress_chain_runs]).
## **[QoL]** — the 1997 chain was a window of its own (`Winbk_Spellchain`),
## a different shape from ours.
##
## The column itself takes no pointer (MOUSE_FILTER_IGNORE): it runs the
## height of the screen, and its empty part is the board's.
class ChainColumn:
	extends Container

	## The gap kept between the pile and the Situation Bar.
	const SEPARATION := 6.0
	## What a covered entry shows of its card: the name bar, as a covered
	## card in a land pile shows it.
	const NAME_BAR := CardPile.OVERLAP
	## The gap the column leaves at the screen's foot.
	const FOOT := 4.0
	## Marks an entry's tan band ([method DuelScreen._make_chain_entry]).
	const BAND := &"chain_band"
	## A covered card's name bar as a hop target of the pad's D-pad
	## ([method _mark_name_bar]).
	const NAME_BAR_TARGET := &"ChainNameBar"

	## The Control whose band the entries keep off — the Situation Bar.
	var keep_clear: Control = null
	## The chain's title band ([member DuelScreen._chain_head]): it stands
	## 2 px over the pile's first entry, wherever the pile hangs.
	var head: Control = null
	## The covered entry the pointer lifts whole, or null.
	var lifted: Control = null
	## Each covered entry's name bar as last laid out, column-local.
	var _strips := {}
	## Was [member lifted] lifted by the keys' focus rather than the pointer?
	var _lifted_by_focus := false

	## THE OVERFLOW (the polish pass, 2026-10-28). A chain longer than the
	## column can pile — a loop, a storm of triggers — hides its OLDEST under
	## the title band ([member DuelScreen._chain_head]), which counts them,
	## until there is room for them again; never the top of the chain. The
	## meta marks an entry this column hid, so a hide is never mistaken for
	## the screen's own.
	const UNDER := &"chain_under_band"
	## How many of the oldest are under the band now.
	var under_band := 0
	## Said when [member under_band] changes — the band counts them.
	signal under_band_changed(count: int)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			_lay_out()

	## The pointer lifts the covered entry whose name bar it is on. The
	## column takes no pointer itself, so it reads the motion as it passes.
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseMotion and is_visible_in_tree() and not _strips.is_empty():
			lift_at((make_input_local(event) as InputEventMouseMotion).position)

	## The keys lift a covered entry too: the focus ring on a covered card
	## (Tab, or the D-pad with the pad pointer off) shows it whole.
	func _enter_tree() -> void:
		var viewport := get_viewport()
		if viewport != null and not viewport.gui_focus_changed.is_connected(_on_focus_changed):
			viewport.gui_focus_changed.connect(_on_focus_changed)

	func _exit_tree() -> void:
		var viewport := get_viewport()
		if viewport != null and viewport.gui_focus_changed.is_connected(_on_focus_changed):
			viewport.gui_focus_changed.disconnect(_on_focus_changed)

	func _on_focus_changed(control: Control) -> void:
		var hit: Control = null
		for entry in _strips:
			if is_instance_valid(entry) and control != null and (entry as Node).is_ancestor_of(control):
				hit = entry
				break
		if hit != null:
			_lift(hit)
			_lifted_by_focus = true
		elif _lifted_by_focus:
			_lift(null)

	## One entry wide, and NO taller than nothing — a column that reported
	## its entries' height as its minimum would be given it.
	func _get_minimum_size() -> Vector2:
		var want := Vector2.ZERO
		for child in _entries():
			want.x = maxf(want.x, child.get_combined_minimum_size().x)
		return want

	## Every entry the column lays out: the visible ones and the ones IT
	## put under the band ([constant UNDER]) — those come back the moment
	## there is room again. (One the screen hid — an older object of a run
	## — is not laid out.)
	func _entries() -> Array[Control]:
		var out: Array[Control] = []
		for child in get_children():
			if child is Control and not child.top_level \
					and (child.visible or child.has_meta(UNDER)):
				out.append(child)
		return out

	## The stretch of the column's own height, top and bottom, that
	## [member keep_clear] covers, with a gap either side; an empty
	## stretch when it covers none of it.
	func clear_band() -> Vector2:
		if keep_clear == null or not is_instance_valid(keep_clear) \
				or not keep_clear.is_visible_in_tree() \
				or keep_clear.get_parent() != get_parent():
			return Vector2.ZERO
		# AS DRAWN, scale and all — the UI scale sets the bar's (the polish
		# pass); [method Control.get_rect] is the unscaled box.
		var bar := Rect2(keep_clear.position + keep_clear.pivot_offset
			* (Vector2.ONE - keep_clear.scale), keep_clear.size * keep_clear.scale)
		if bar.position.x >= position.x + size.x or bar.end.x <= position.x:
			return Vector2.ZERO
		return Vector2(bar.position.y - position.y - SEPARATION,
			bar.end.y - position.y + SEPARATION)

	## [param entry]'s tan band, or null.
	static func band_of(entry: Control) -> Control:
		if entry.get_child_count() > 1 and entry.get_child(0).has_meta(BAND):
			return entry.get_child(0) as Control
		return null

	## [param entry]'s card, or the room a hacked spell's card stands in.
	static func body_of(entry: Control) -> Control:
		if entry.get_child_count() == 0:
			return null
		return entry.get_child(entry.get_child_count() - 1) as Control

	## How much of [param entry] shows once the next one lies over it: its
	## card's name bar, and over the card whatever stands above it under
	## the band — a hacked spell's fan of text-change ghosts.
	static func covered_strip(entry: Control) -> float:
		var body := body_of(entry)
		if body == null:
			return NAME_BAR
		return maxf(NAME_BAR, body.get_combined_minimum_size().y - MiniCard.SIZE.y + NAME_BAR)

	## THE PILE'S ARITHMETIC. [param heights]: the entries' heights, oldest
	## first, as they stand (the last whole, the others covered);
	## [param strips]: what each covered one shows. The pile hangs from 0
	## while it ends at or above [param foot]; a taller one rises, no higher
	## than [param top_limit] (negative: over the column's top); past that
	## the oldest go under the title band. Returns Vector2(how many go
	## under, where the first one shown starts).
	static func pile(heights: Array[float], strips: Array[float], foot: float,
			top_limit: float) -> Vector2:
		var n := heights.size()
		if n == 0:
			return Vector2.ZERO
		var tall := heights[n - 1]
		for i in n - 1:
			tall += strips[i]
		var buried := 0
		while buried < n - 1 and tall > foot - top_limit:
			tall -= strips[buried]
			buried += 1
		var top := 0.0
		if tall > foot:
			top = maxf(top_limit, foot - tall)
		return Vector2(buried, top)

	func _lay_out() -> void:
		var entries := _entries()
		_strips.clear()
		if entries.is_empty():
			_lift(null)
			_set_under_band(0)
			return
		var n := entries.size()
		var heights: Array[float] = []
		var strips: Array[float] = []
		for i in n:
			var whole := i == n - 1
			var band := band_of(entries[i])
			if band != null and band.visible != whole:
				band.visible = whole
			var body := body_of(entries[i])
			var h := body.get_combined_minimum_size().y if body != null else 0.0
			if whole and band != null:
				h += band.get_combined_minimum_size().y
			heights.append(h)
			strips.append(covered_strip(entries[i]))
		var clear := clear_band()
		var foot := clear.x if clear.y > clear.x else size.y
		var head_h := head.get_combined_minimum_size().y if head != null else 0.0
		var placed := pile(heights, strips, foot, -position.y + head_h + 2.0)
		var buried := int(placed.x)
		for i in n:
			var under_band_now := i < buried
			if under_band_now:
				entries[i].set_meta(UNDER, true)
			elif entries[i].has_meta(UNDER):
				entries[i].remove_meta(UNDER)
			if entries[i].visible == under_band_now:
				entries[i].visible = not under_band_now
		_set_under_band(buried)
		var y := placed.y
		for i in range(buried, n):
			fit_child_in_rect(entries[i], Rect2(0.0, y, size.x, heights[i]))
			_mark_name_bar(entries[i], i < n - 1)
			if i < n - 1:
				_strips[entries[i]] = Rect2(0.0, y, size.x, strips[i])
				y += strips[i]
		if not _strips.has(lifted):
			_lift(null)
		for entry in entries:
			entry.z_index = 1 if entry == lifted else 0
		_link_focus(entries.slice(buried))
		if head != null:
			head.offset_bottom = position.y + placed.y - 2.0
			head.offset_top = head.offset_bottom - head.custom_minimum_size.y

	## THE KEYS WALK THE PILE one entry at a time, as the pad's pointer
	## does: up and down from a card on the chain go to the entry before
	## and after it. The engine's own search by rectangles, among cards
	## lying over one another, went from the top of the chain straight to
	## the oldest (the focus ring with the pad pointer off, the arrow keys).
	static func _link_focus(shown: Array[Control]) -> void:
		var cards: Array[Control] = []
		for entry in shown:
			var body := body_of(entry)
			var card: Control = body if body is MiniCard else null
			if body != null and card == null:
				var inner := body.find_children("*", "MiniCard", true, false)
				if not inner.is_empty():
					card = inner.back() as Control
			cards.append(card)
		for i in cards.size():
			var card := cards[i]
			if card == null:
				continue
			card.focus_neighbor_top = card.get_path_to(cards[i - 1]) \
				if i > 0 and cards[i - 1] != null else NodePath()
			card.focus_neighbor_bottom = card.get_path_to(cards[i + 1]) \
				if i + 1 < cards.size() and cards[i + 1] != null else NodePath()

	## A COVERED CARD'S NAME BAR IS A HOP TARGET of the pad's D-pad (by the
	## literal of `PadControls.TARGET_META`: the tools parse this screen
	## before the autoloads are named). The hop aims at the middle of what
	## is SEEN of a target, cut by its own siblings only, and a covered
	## card's middle lies under the entries over it, so the D-pad never
	## reached it. The bar passes the pointer on to the card
	## ([constant Control.MOUSE_FILTER_PASS]): the click, the hover and
	## the tooltip are the card's. Only on a plain card — a hacked spell's
	## fan is left as it was.
	static func _mark_name_bar(entry: Control, covered: bool) -> void:
		var card := body_of(entry)
		if not (card is MiniCard):
			return
		var bar := card.get_node_or_null(NodePath(String(NAME_BAR_TARGET))) as Control
		if bar == null:
			if not covered:
				return
			bar = Control.new()
			bar.name = String(NAME_BAR_TARGET)
			bar.mouse_filter = Control.MOUSE_FILTER_PASS
			bar.focus_mode = Control.FOCUS_NONE
			bar.set_meta("pad_target", true)
			bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
			bar.offset_bottom = NAME_BAR
			card.add_child(bar)
		if bar.visible != covered:
			bar.visible = covered

	## Lift the covered entry whose name bar is under [param at]
	## (column-local) whole over the ones after it, and drop any other;
	## none when [param at] is on no covered name bar. Returns the entry.
	func lift_at(at: Vector2) -> Control:
		var hit: Control = null
		for entry in _strips:
			if is_instance_valid(entry) and (_strips[entry] as Rect2).has_point(at):
				hit = entry
				break
		_lift(hit)
		_lifted_by_focus = false
		return hit

	func _lift(entry: Control) -> void:
		if entry == lifted:
			return
		if lifted != null and is_instance_valid(lifted):
			lifted.z_index = 0
		lifted = entry
		if entry != null:
			entry.z_index = 1

	## The name bar of the covered entry that holds [param node], on the
	## screen; an empty rect when [param node] is in no covered entry (the
	## top of the chain shows whole and is anchored as any card is).
	func strip_of(node: Node) -> Rect2:
		for entry in _strips:
			if is_instance_valid(entry) and (entry == node or (entry as Node).is_ancestor_of(node)):
				var r: Rect2 = _strips[entry]
				var to_screen := get_global_transform()
				return Rect2(to_screen * r.position, r.size * to_screen.get_scale())
		return Rect2()

	func _set_under_band(count: int) -> void:
		if count == under_band:
			return
		under_band = count
		under_band_changed.emit(count)
# --- end the bug campaign c12, h4-2 ---


func _rebuild_stack() -> void:
	# THE SPELL CHAIN — waiting spells and abilities as SMALL CARDS
	# floating at the board's left (`@WINDOWTITLES[2]` = `Spell Chain`;
	# s30: Winbk_Spellchain).
	#
	# A CHAIN OBJECT IS A CARD LIKE EVERY OTHER CARD. The original has one
	# card size and one card widget for the whole duel:
	# `set_smallcard_size(mainwindow_width)` (`windows.c:1088`) writes a
	# single global `smallcard_width`/`smallcard_height`, and every chain
	# object goes through `DrawSmallCard` + `DrawSmallCardTitle` — the
	# same pair the battlefield uses. So this is a [MiniCard] at
	# [constant MiniCard.SIZE], unscaled, like the table, the hand, the
	# piles and the graveyard shelves (tests/ui/test_card_dimensions.gd).
	# It is also why the NAME is no longer written into the caption: the
	# small card titles itself, exactly as `DrawSmallCardTitle` does.
	#
	# AN ENTRY THAT STANDS IS KEPT (campaign 2026-11-26), as the table's
	# slots are: every redraw freed each entry and built it again — a
	# band, its style, a wrapped label and a whole card, about 1 ms an
	# object, so ten spells on the chain cost every redraw 9 ms.
	if is_inside_tree():
		var held := get_viewport().gui_get_focus_owner()
		if held != null and _chain_box.is_ancestor_of(held):
			held.release_focus()
	var standing := {}
	for child in _chain_box.get_children():
		if _keeps_table_widgets() and child.has_meta(CHAIN_ENTRY) \
				and not child.is_queued_for_deletion() \
				and not standing.has(child.get_meta(CHAIN_ENTRY)):
			standing[child.get_meta(CHAIN_ENTRY)] = child
		else:
			_chain_box.remove_child(child)
			child.queue_free()
	var chain_root: Control = _chain_box
	if _chain_box.get_parent() is PanelContainer:
		chain_root = _chain_box.get_parent()
	# A FRESH CHAIN OPENS (the polish pass): an emptied chain ends the
	# minimized state, as a fresh attack opens the Combat window.
	if game.stack.is_empty():
		_chain_minimized = false
	chain_root.visible = not game.stack.is_empty() and not _chain_folded()
	_dress_chain_head()
	var at := 0
	for item in game.stack:
		var key := _chain_entry_key(item)
		var entry: Control = standing.get(key) if not key.is_empty() else null
		if entry != null:
			standing.erase(key)
			_redress_chain_entry(entry, item)
			chain_entries_kept += 1
		else:
			entry = _make_chain_entry(item)
			if not key.is_empty():
				entry.set_meta(CHAIN_ENTRY, key)
			_chain_box.add_child(entry)
			chain_entries_built += 1
		if entry.get_index() != at:
			_chain_box.move_child(entry, at)
		at += 1
	for key in standing:
		_chain_box.remove_child(standing[key])
		(standing[key] as Node).queue_free()
	_dress_chain_runs()
	_chain_box.queue_sort()


# --- issue #23 (2026-12-08): a run of one activation is one entry ---
## The "×N" a run's entry wears on its card's name bar.
const CHAIN_RUN_CHIP := &"ChainRunChip"


## IDENTICAL ACTIVATIONS IN A ROW ARE ONE ENTRY (issue #23, the owner's
## pick D). A creature pumped six times put six whole cards on the chain.
## Now a run of the same activation — the same ability of the same card,
## by the same player, aimed alike, with the same X and mode — stands as
## its NEWEST object's entry, marked "×N" on the card's name bar
## ([method _chain_run_chip]). The older twins keep their entries, hidden
## by the screen (so the kept-entry machinery goes on as before, and the
## title band still counts every object), and the mark counts down as the
## run resolves. A click on the run names its newest — the one that
## resolves first; the others are its twins. Spells and triggers are
## never one entry.
func _dress_chain_runs() -> void:
	var entries := _chain_box.get_children()
	var count := mini(entries.size(), game.stack.size())
	var i := 0
	while i < count:
		var j := i
		while j + 1 < count and _same_chain_run(game.stack[j], game.stack[j + 1]):
			j += 1
		for k in range(i, j + 1):
			var entry := entries[k] as Control
			var shown := k == j
			_chain_run_chip(entry, j - i + 1 if shown else 1)
			if not shown:
				# An older twin, hidden by the SCREEN: the column neither
				# lays it out nor brings it back from under the band.
				if entry.has_meta(ChainColumn.UNDER):
					entry.remove_meta(ChainColumn.UNDER)
				entry.visible = false
			elif not entry.visible and not entry.has_meta(ChainColumn.UNDER):
				entry.visible = true   # a twin that is now its run's newest
		i = j + 1


## Is [param b] the activation [param a] once more (see [method
## _dress_chain_runs])?
func _same_chain_run(a: StackItem, b: StackItem) -> bool:
	if a.kind != Mtg.StackKind.ABILITY or b.kind != Mtg.StackKind.ABILITY:
		return false
	if a.card == null or a.card != b.card or a.controller != b.controller \
			or a.x_value != b.x_value or a.mode != b.mode \
			or a.description != b.description \
			or a.targets.size() != b.targets.size():
		return false
	for t in a.targets.size():
		if not a.targets[t].same_object(b.targets[t]) \
				or a.targets[t].amount != b.targets[t].amount:
			return false
	return true


## The run's mark on [param entry]'s card: "×[param count]" at the right
## end of its name bar, where a covered entry still shows it; none for one
## object. The band's own tan and ink, as plain as the band.
func _chain_run_chip(entry: Control, count: int) -> void:
	var card := entry.get_child(entry.get_child_count() - 1) as Control
	if card == null:
		return
	var chip := card.get_node_or_null(NodePath(String(CHAIN_RUN_CHIP))) as PanelContainer
	if count <= 1:
		if chip != null:
			card.remove_child(chip)
			chip.queue_free()
		return
	if chip == null:
		chip = PanelContainer.new()
		chip.name = String(CHAIN_RUN_CHIP)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.80, 0.72, 0.52)
		style.border_color = Color(0.42, 0.32, 0.18)
		style.set_border_width_all(1)
		style.content_margin_left = 3
		style.content_margin_right = 3
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		chip.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(0.16, 0.11, 0.06))
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(label)
		chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		chip.offset_left = -4.0
		chip.offset_right = -4.0
		chip.offset_top = 3.0
		chip.offset_bottom = 17.0
		card.add_child(chip)
	(chip.get_child(0) as Label).text = "×%d" % count
# --- end issue #23 ---


## Where a chain entry keeps its name ([method _chain_entry_key]).
const CHAIN_ENTRY := &"chain_entry"
## Chain entries built and kept so far — plain counters for the tests.
var chain_entries_built := 0
var chain_entries_kept := 0


## The name of [param item]'s entry: the object, its card and what decides
## the entry's shape. Empty for an entry that is always built anew — a
## spell with a text change fanned behind it stands in a wrap of its own.
func _chain_entry_key(item: StackItem) -> Array:
	if item.card == null:
		return []
	if item.kind == Mtg.StackKind.SPELL and not _text_change_ghost_data(item.card).is_empty():
		return []
	return [item, item.card, item.kind, item.card.data, _chain_names_ability(item)]


## A kept entry reads its object afresh: the band's words, and on the card
## what [method _make_card] sets on a chain object's new one — KEEP THE TWO
## IN STEP.
func _redress_chain_entry(entry: Control, item: StackItem) -> void:
	var caption_box := entry.get_child(0) as Control
	var w := entry.get_child(1) as MiniCard
	var words := _chain_words(item)
	(caption_box.get_child(0) as Label).text = _chain_caption(item)
	caption_box.tooltip_text = words
	entry.tooltip_text = words
	var inst := item.card
	var as_ability := _chain_names_ability(item)
	w.face_down = inst.face_down
	w.no_auto_tap = false
	w.chooses_mana = false
	w.pending_damage = _pending_damage_for(inst.id)
	w.set_target_state(_ability_target_state(item) if as_ability \
		else _target_state_for(inst))
	w.refresh()
	if _flight != null and _flight.is_flying(inst.id):
		w.modulate.a = 0.0
	var highlight: int = _ability_highlight(item) if as_ability \
		else _highlight_for(inst)
	w.castable = highlight == MiniCard.Highlight.CASTABLE
	w.set_highlight(highlight)
	w.tooltip_text = "%s\n%s" % [words, w.tooltip_text]


## One chain object's entry: its band and its card.
func _make_chain_entry(item: StackItem) -> Control:
	var entry := VBoxContainer.new()
	entry.add_theme_constant_override("separation", 0)
	# The TAN band over the card — the reference's gold `Ability
	# Effect` strip, which in the original is an effect card's own
	# title bar peeking above the card it belongs to.
	var caption_box := PanelContainer.new()
	var caption_style := StyleBoxFlat.new()
	caption_style.bg_color = Color(0.80, 0.72, 0.52)
	caption_style.border_color = Color(0.42, 0.32, 0.18)
	caption_style.set_border_width_all(1)
	caption_style.set_content_margin_all(3)
	caption_box.add_theme_stylebox_override("panel", caption_style)
	# The column hides it while the entry lies covered in the pile (issue
	# #23, [constant ChainColumn.BAND]); its words stay the tooltip.
	caption_box.set_meta(ChainColumn.BAND, true)
	var caption := Label.new()
	caption.text = _chain_caption(item)
	# Wrapped and pinned to the card's width so a long player name
	# widens the BAND's line count, never the strip: the entry is one
	# card wide, and the card is the thing that sets the width.
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.x = MiniCard.SIZE.x - 8
	caption.add_theme_font_size_override("font_size", 10)
	caption.add_theme_color_override("font_color", Color(0.16, 0.11, 0.06))
	caption_box.add_child(caption)
	# `@MENU_SPELLCHAIN` on the band (f-minihelp, 2026-10-13); the card
	# under it keeps its own menu. STOP so the press ends here, and the
	# band carries the entry's tooltip itself for the same reason.
	caption_box.mouse_filter = Control.MOUSE_FILTER_STOP
	var words := _chain_words(item)
	caption_box.tooltip_text = words
	caption_box.gui_input.connect(_on_chain_band_input.bind(caption_box))
	entry.add_child(caption_box)
	# The card itself — fully wired by _make_card: clickable (which is
	# how a counterspell TAKES a chain object as its target, through
	# `_on_card_clicked` → `_try_take_target`), hover-docked in the
	# Showcase, highlighted and cued like any other card.
	var w: Control
	var changes: Array[CardData] = []
	if item.kind == Mtg.StackKind.SPELL:
		changes = _text_change_ghost_data(item.card)
	if not changes.is_empty():
		w = _make_widget(item.card, item)
		# Unlike battlefield rows, the chain has a caption immediately
		# above each spell. Reserve the fan's height below that caption.
		var room := MarginContainer.new()
		room.add_theme_constant_override("margin_top", int(AURA_PEEK.y * changes.size()))
		room.add_child(w)
		entry.add_child(room)
	else:
		w = _make_card(item.card, item)
		entry.add_child(w)
	# The chain object's description (its TARGETS) on top of the card's
	# own tooltip. A `Button` stops Godot's tooltip walk at itself, so
	# the entry's copy below would never be reached over the card.
	w.tooltip_text = "%s\n%s" % [words, w.tooltip_text]
	entry.tooltip_text = words
	return entry


## Cards per battlefield pile — the original groups lands and other
## permanents into strip-stack windows of about this many (reference:
## "Black Vise / Library of Leng / Howling Mine / Ivory Tower").
const PILE_SIZE := 5


func _rebuild_field(pid: int) -> void:
	# A rebuild frees every widget on the board, including one the player
	# is holding to the front with the right button (§2.15) — the release
	# would arrive at a dead object, so let go of it here.
	_drop_lifted_card()
	# ...and one being DRAGGED (§2.3b): its placement is committed where it
	# stands rather than lost, so a state change mid-drag cannot swallow it.
	_commit_drag(false)
	var by_row := {Row.LANDS: [], Row.OTHER: [], Row.CREATURES: []}
	for inst in _table_cards(pid):
		# Attached auras don't get their own slot — they render as bands
		# stacked over their host (s30: attachedPerms, -14px per aura).
		if inst.attached_to != -1:
			continue
		# A creature in combat has LEFT its territory for the Combat window
		# (combat_window.gd). Minimising the window sends the lineup back to
		# the board — [QoL]: the original leaves it hidden inside the icon,
		# but a lineup nobody can see is not a lineup, and minimising exists
		# precisely to look at the board underneath.
		if _windowed_ids.has(inst.id):
			continue
		# A card the player has MOVED lives in the free layer instead
		# (§2.3b) — the rows must not lay it out as well.
		if _placements.has(inst.id):
			continue
		if inst.is_creature():
			by_row[Row.CREATURES].append(inst)
		elif inst.is_land():
			by_row[Row.LANDS].append(inst)
		else:
			by_row[Row.OTHER].append(inst)
	# A hack fan can sit on a land in the very first row. Its title bands
	# overflow upward, so reserve headroom inside this territory's clip.
	# Inset the whole column equally: neighbors keep their shared baseline,
	# creatures keep their bottom alignment, and manually placed cards do
	# not move (their own clamp already accounts for the full fan).
	var headroom := 0.0
	for cards_in_row in by_row.values():
		for inst in cards_in_row:
			if not _text_change_ghost_data(inst).is_empty():
				headroom = maxf(headroom, AURA_PEEK.y * _fan_steps(inst))
	# ...AND SO CAN A REAL AURA'S (hunt of 2026-10-21): Wild Growth or
	# Psychic Venom on a land lost 12 of its band's 18 px to the clip, in
	# either half, and the Aura's name with them. The first row holding
	# anything is the one at the top edge; the creatures' row below the
	# spacer overflows into empty board and needs nothing.
	for row in [Row.LANDS, Row.OTHER]:
		if (by_row[row] as Array).is_empty():
			continue
		for inst in by_row[row]:
			headroom = maxf(headroom, AURA_PEEK.y * _fan_steps(inst))
		break
	_half_rows[pid].offset_top = BOARD_INSET_V + headroom
	for row in by_row:
		var container: Container = _field_rows[pid][row]
		# THE ROW'S SLOTS, kept where they stand unchanged (review
		# 2026-11-21, [method _lay_slots]): each is a card of its own or a
		# pile, named here and built only when the row has none like it.
		var slots: Array = []
		if row == Row.CREATURES:
			# Creatures stay individual mini-cards — combat must read.
			for inst in _display_order(pid, by_row[row], row):
				slots.append([inst])
			_lay_slots(container, slots)
			continue
		# Lands and other permanents group into the original's piles. The
		# arrange runs BEFORE the slicing, or the piles would re-shuffle
		# their membership every time a land taps.
		#
		# ...EXCEPT AN ENCHANTED ONE, which keeps a slot of its own — see
		# [method _flush_pile] for the report that put this here — AND ONE
		# CARRYING COUNTERS (2026-09-08): the counter stones ride just
		# under the title bar ([method MiniCard._rebuild_counter_chips]),
		# which is the strip a covered card in a pile does NOT show
		# ([constant CardPile.OVERLAP] leaves only the bar), and a Time
		# Vault's turn counter or an Armageddon Clock's doom count is the
		# one thing about that card the player must be able to read. Same
		# remedy as the aura's: a slot of its own.
		var waiting: Array = []
		for inst in _display_order(pid, by_row[row], row):
			# ...AND A PHASED-OUT ONE (Pack 8): its "Phased out" letters sit
			# across the ART, which a covered card in a pile does not show,
			# and when it comes back is in its tooltip, which a pile row
			# does not carry. A slot of its own, for the same reason.
			# ...AND ONE WEARING THE DON'T AUTO TAP MARK while the marks are
			# shown (2026-11-11): the mark rides at the card's middle
			# right, which a covered card does not show either.
			if _fan_steps(inst) > 0 or _carries_counters(inst) or inst.phased_out \
					or _shows_no_auto_tap(inst) or _shows_choose_mana(inst):
				if not waiting.is_empty():
					slots.append(waiting)
				waiting = []
				slots.append([inst])
				continue
			waiting.append(inst)
			if waiting.size() == PILE_SIZE:
				slots.append(waiting)
				waiting = []
		if not waiting.is_empty():
			slots.append(waiting)
		_lay_slots(container, slots)
	_rebuild_placed(pid)


# --- review 2026-11-21: the table kept between redraws ---
#
# Every redraw freed every widget on the table and built each again — a
# [MiniCard] is some twenty nodes — whatever had moved: about nine hundred
# nodes for thirty permanents and two hands, on every click, every action
# of the computer and every step of a standing order, and the card under
# the pointer lost its hover and its tooltip each time.
#
# A ROW IS NOW A LIST OF SLOTS, each one card (with whatever it wears) or
# one pile, and each slot is NAMED by what decides its shape
# ([method _slot_key]): the card objects themselves, whether the card is
# turned, the Auras and reminders fanned behind it. A redraw keeps the
# slot whose name still stands and has every card in it read itself
# afresh — [method MiniCard.refresh], the one door a face is drawn
# through, and [method _redress_card], what [method _make_card] sets on a
# new one — so a kept card shows what a rebuilt one would. A slot whose
# name moved (a land tapped, an Aura attached, a card arrived or left) is
# built anew, as every slot was before.
#
# THIS SCREEN'S OWN TABLE, AND A SCREEN BUILT ON IT THAT SAYS SO
# ([method _keeps_table_widgets]). The LAN view and the replay table do
# since the campaign of 2026-11-26: each sees to it that a card is the same
# object from one table to the next, and the replay table, which dresses
# its cards its own way, has its own [method _redress_card].

## Where a slot keeps its name ([method _slot_key]).
const SLOT_KEY := &"table_slot"
## Off: every redraw rebuilds the whole table (the tests' control arm).
var keep_table_widgets := true
## Slots built and slots kept so far — plain counters for the tests.
var slots_built := 0
var slots_kept := 0


func _keeps_table_widgets() -> bool:
	return keep_table_widgets \
		and (get_script() as Script).resource_path == "res://game/duel/duel_screen.gd"


## The name of the slot [param cards] make: one card and what it wears
## ([method _make_widget]), or a pile ([method _flush_pile] — its own rows'
## shapes are the pile's to compare, [method CardPile.redress]).
func _slot_key(cards: Array) -> Array:
	if cards.size() != 1:
		return [&"pile", cards.duplicate()]
	var inst: CardInstance = cards[0]
	var on_table := inst.zone == Mtg.Zone.BATTLEFIELD
	var attached: Array = []
	for id in inst.attachments:
		var aura := game.find_instance(id)
		if aura != null:
			attached.append(aura)
	# Phased out or in is a card built anew: its ghost's mark is made only
	# for a card that phased (tests/ui/test_pack_8_phasing_board.gd).
	# NOT WHETHER IT IS TURNED (campaign 2026-12-01, smoothness): a card
	# that taps or untaps keeps its widget and turns where it stands
	# ([method _turn_slot]).
	return [&"card", inst, inst.zone, inst.phased_out,
		_shield_ghost_data(inst) if on_table else null,
		_chosen_ghost_data(inst) if on_table else null,
		_fan_reminders(inst), attached]


## Lay [param slots] — each the cards of one slot — into [param container]
## in order: a slot it already holds under the same name is kept and read
## afresh, any other is built ([method _flush_pile]), and what is left over
## is freed. [param places] gives each slot's position in a layer that does
## not lay its children out itself (the free layer). Returns the slots'
## widgets in order.
func _lay_slots(container: Control, slots: Array, places: Array = []) -> Array[Control]:
	# The keys leave a widget the redraw may free, as they always did (a
	# kept card that held them would answer the next Space as a press).
	if is_inside_tree():
		var held := get_viewport().gui_get_focus_owner()
		if held != null and container.is_ancestor_of(held):
			held.release_focus()
	var standing := {}
	for child in container.get_children():
		if _keeps_table_widgets() and child.has_meta(SLOT_KEY) \
				and not child.is_queued_for_deletion():
			var named: Array = child.get_meta(SLOT_KEY)
			if not standing.has(named):
				standing[named] = []
			(standing[named] as Array).append(child)
		else:
			container.remove_child(child)
			child.queue_free()
	var laid: Array[Control] = []
	for cards in slots:
		var key := _slot_key(cards)
		var node: Control = null
		var kept: Array = standing.get(key, [])
		while node == null and not kept.is_empty():
			var candidate: Control = kept.pop_front()
			var turned := _turn_slot(container, candidate, cards)
			if turned != null and _redress_slot(turned):
				node = turned
				slots_kept += 1
			else:
				var gone: Control = turned if turned != null else candidate
				container.remove_child(gone)
				gone.queue_free()
		if node == null:
			var before := container.get_child_count()
			if container is Container:
				_flush_pile(container, cards)
			else:
				# A layer that is no container holds lone cards only.
				container.add_child(_make_widget(cards[0]))
			if container.get_child_count() == before:
				continue
			node = container.get_child(container.get_child_count() - 1)
			node.set_meta(SLOT_KEY, key)
			if cards.size() == 1:
				node.set_meta(SLOT_TURNED, _turned_on_table(cards[0]))
			slots_built += 1
		laid.append(node)
	for named in standing:
		for child in standing[named]:
			container.remove_child(child)
			child.queue_free()
	for at in laid.size():
		if laid[at].get_index() != at:
			container.move_child(laid[at], at)
		if at < places.size():
			laid[at].position = places[at]
	if container is Container:
		(container as Container).queue_sort()
	return laid


## Every card in the kept slot [param node] reads itself afresh. False
## when the slot no longer stands for its cards (a pile whose rows changed
## shape) and has to be built anew.
func _redress_slot(node: Control) -> bool:
	if node is CardPile:
		# A row that tapped or untapped turns where it stands (campaign
		# 2026-12-01, smoothness; [method CardPile.redress]).
		return (node as CardPile).redress(true)
	_redress_cards_in(node)
	return true


# --- campaign 2026-12-01 (smoothness): a tap turns the kept card ---
#
# A TAP OR AN UNTAP BUILT THE CARD AGAIN. The slot's name held whether its
# card was turned, so every card that tapped lost its widget and a land
# pile all its rows: the untap step at 60 permanents was a 26-31 ms frame
# of building, an attack or a seat tapping out 22-25 ms. A lone card now
# keeps its [MiniCard] and is moved into, or out of, the plain holder a
# turned card stands in ([method MiniCard.turn_holder], exactly what
# [method _make_widget] builds), and a pile turns its rows in place
# ([method CardPile.redress]). A card wearing a fan of Auras or reminders
# is built anew as before: its fan is laid from the turned or flat host.

## Whether a single card's slot was built turned ([method _turn_slot]).
const SLOT_TURNED := &"table_slot_turned"


## The kept slot [param node] of [param cards], in the shape the card has
## now: the same node when nothing turned, the card in a turn holder (or
## out of one) at the same place when it tapped (or untapped), and null
## when the slot has to be built anew.
func _turn_slot(container: Control, node: Control, cards: Array) -> Control:
	if cards.size() != 1 or node is CardPile:
		return node
	var inst: CardInstance = cards[0]
	var turned := _turned_on_table(inst)
	var w: MiniCard = node as MiniCard
	var held := w == null and not (node is MiniCard) and node.get_child_count() == 1 \
		and node.get_child(0) is MiniCard \
		and node.custom_minimum_size == MiniCard.TURN_HOLDER_SIZE
	if held:
		w = node.get_child(0) as MiniCard
	if w == null:
		# A card wearing a fan: its fan is laid from the host's shape.
		return node if bool(node.get_meta(SLOT_TURNED, turned)) == turned else null
	if held == turned:
		return node
	var at := node.get_index()
	var key: Variant = node.get_meta(SLOT_KEY)
	var placed: Variant = node.get_meta(PLACED_ID) if node.has_meta(PLACED_ID) else null
	w.face_down = inst.face_down
	var result: Control
	if turned:
		container.remove_child(w)
		for meta in [SLOT_KEY, SLOT_TURNED, PLACED_ID]:
			if w.has_meta(meta):
				w.remove_meta(meta)
		result = MiniCard.turn_holder(w)
	else:
		node.remove_child(w)
		container.remove_child(node)
		node.queue_free()
		# What a flat card fresh from [method _make_card] has.
		w.rotation_degrees = 0.0
		w.pivot_offset = Vector2.ZERO
		w.position = Vector2.ZERO
		w.size = MiniCard.SIZE
		w.drop_untap_arrow()
		result = w
	container.add_child(result)
	container.move_child(result, at)
	result.set_meta(SLOT_KEY, key)
	result.set_meta(SLOT_TURNED, turned)
	if placed != null:
		result.set_meta(PLACED_ID, placed)
	# The turn begins now (or, untapped, is forgotten), as a new card's
	# own [method MiniCard._ready] would have it.
	w.tap_turn()
	return result
# --- end campaign 2026-12-01 ---


func _redress_cards_in(node: Node) -> void:
	if node is MiniCard:
		var w := node as MiniCard
		# A reminder card (the shield, a chosen type, a text change) is a
		# card of nothing on the table: it stands as built.
		if not w.has_meta(GHOST_META) and w.instance != null:
			_redress_card(w, w.instance)
		return
	for child in node.get_children():
		_redress_cards_in(child)


## Marks a reminder card ([method _ghost_card]).
const GHOST_META := &"ghost_card"


## What [method _make_card] sets on a new table card, set again on a kept
## one — KEEP THE TWO IN STEP — and the face read afresh.
func _redress_card(w: MiniCard, inst: CardInstance) -> void:
	w.face_down = inst.face_down
	w.no_auto_tap = _shows_no_auto_tap(inst)
	w.chooses_mana = _shows_choose_mana(inst)
	w.pending_damage = _pending_damage_for(inst.id)
	w.set_target_state(_target_state_for(inst))
	w.refresh()
	if _flight != null and _flight.is_flying(inst.id):
		w.modulate.a = 0.0
	var highlight := _highlight_for(inst)
	w.castable = highlight == MiniCard.Highlight.CASTABLE
	w.set_highlight(highlight)
# --- end review 2026-11-21 ---


## EVERY CARD LYING ON [param pid]'s SIDE OF THE TABLE: the permanents
## that exist (`MtgPlayer.battlefield`) and, after them, the ones PHASED
## OUT under that seat's control (`MtgPlayer.phased_out`, Pack 8).
##
## A phased-out permanent is treated as though it does not exist
## (CR 702.26b) — which is why the engine lifts it out of the battlefield
## array every rule reads — but it never left the table: it lies there
## face up, public to both seats, and comes back at its controller's next
## untap step. Until 2026-10-03 the board drew only the first list, so a
## Merfolk Raiders that phased out simply VANISHED and reappeared a turn
## later, and nothing on screen said it would. The second list is drawn
## ghosted with the 1997 `Phased` cue (MiniCard.State.PHASED); nothing
## about it is clickable ([method _on_card_clicked]), lightable
## ([method _highlight_for]) or targetable — the engine refuses all three
## anyway. Its Auras ride on it exactly as on any host, because they
## phased out with it (702.26g) and keep `attached_to`.
func _table_cards(pid: int) -> Array:
	var out: Array = game.players[pid].battlefield.duplicate()
	out.append_array(game.players[pid].phased_out)
	return out


## WHY AN ENCHANTED PERMANENT IS NEVER FOLDED INTO A PILE — the playtest
## defect of 2026-09-06, second half.
##
## *"Opponent casts Psychic Venom on MY land — it went directly to the
## graveyard. The card should be present as an aura behind my land on my
## playfield."*
##
## The engine had it right all along: the Aura resolved, entered attached
## (CR 303.4a), stayed on the battlefield under its caster's control, and
## stung the LAND's controller on every tap. What the player saw was a
## board with no Psychic Venom anywhere on it — so the only reading left
## was that the card had gone to a graveyard.
##
## An attachment is drawn as a whole card peeking out from behind its host
## ([method _make_widget], [constant AURA_PEEK]), and [method
## _rebuild_field] skips every attached card because the HOST's widget is
## what draws it. That is the whole of the picture, and it is only true of
## a host that gets a widget from [method _make_widget]. Lands and the
## other permanents group into the original's strip PILES the moment
## there are two of them, and [method CardPile.populate] builds its own
## rows out of bare [MiniCard]s — no fan, no aura, nothing. So the aura on
## a lone land was drawn and the aura on one of TWO lands vanished, which
## is every land a real duel ever has.
##
## It is not only the land cycle: `Row.OTHER` piles the same way, so an
## artifact wearing Artifact Ward or Curse Artifact disappeared just as
## completely. Creatures were never affected — that row never piles,
## "because combat must read", which is why the enchanted CREATURE the
## same playtest reported was a different bug entirely (see
## [method _combat_body]).
##
## THE FIX IS THE SLOT, NOT THE PILE. Teaching [CardPile] to draw a fan
## would put an 18px band into the one place on the table where cards
## deliberately overlap to their title bars — the band would land on the
## row in front of it and read as neither card's. A permanent that is
## wearing something is a STACK of cards already, so it comes out of the
## pile and stands on its own, exactly as a creature does; the piles close
## up around it and the rest of the row is unchanged.
func _flush_pile(container: Container, cards: Array) -> void:
	if cards.is_empty():
		return
	if cards.size() == 1:
		container.add_child(_make_widget(cards[0]))
		return
	var pile := CardPile.new()
	pile.preview = _card_preview
	pile.game = game     # the faces' Winter Orb and `Is a target` (hunt of 2026-10-21)
	pile.framed = true   # the original's tan window border
	# A permanent in a pile carries the same "you may act on this" ring an
	# unpiled one does — and while a cast waits for its mana that ring IS
	# the prompt, on cards that are nearly always piled (see
	# CardPile.glow_actionable).
	pile.glow_actionable = true
	pile.populate(cards, false, _on_card_clicked, _highlight_for)
	_arm_pile_drag(pile)
	# The row sizes by minimum size; the pile computed its own.
	container.add_child(pile)


## THE CARDS THE PLAYER HAS MOVED (§2.3b), drawn absolutely over the rows
## in the order they were last touched — so the one just moved is on top.
## Placements of cards that have left the battlefield are dropped here,
## which is the only pruning the dictionary needs.
func _rebuild_placed(pid: int) -> void:
	var layer: Control = _free_layers[pid]
	if layer == null:
		return
	var slots: Array = []
	var places: Array = []
	var live: Dictionary = {}
	for inst in _table_cards(pid):
		live[inst.id] = inst
	for id in _placements.keys():
		var inst: CardInstance = live.get(id)
		if inst == null:
			if game.find_instance(id) == null \
					or game.find_instance(id).zone != Mtg.Zone.BATTLEFIELD:
				_placements.erase(id)   # it left the table; so does its seat
			continue
		if inst.attached_to != -1 or _windowed_ids.has(id):
			continue
		# DRAWN INSIDE, KEPT AS PUT (2026-10-18). A card that turned, an
		# aura that attached, a half that shrank or a placement written
		# before the first layout pass all reach the boundary here, and the
		# card is drawn wholly on the table in the shape it has NOW. The
		# clamp is not written back: it used to be, and that made every
		# turn a move — parked flush with the bottom, a card was lifted
		# 30px when it tapped and stayed there when it untapped.
		slots.append([inst])
		places.append(_clamp_in_half(pid, _placements[id], inst))
	# Kept where it stands unchanged, as the rows' are ([method _lay_slots]).
	var laid := _lay_slots(layer, slots, places)
	for at in laid.size():
		laid[at].set_meta(PLACED_ID, (slots[at][0] as CardInstance).id)


## The opponent's hand window title. `@WINDOWTITLES` (`UIStrings.txt:155`)
## gives it the single word **`Opponent`** — s30's `Opp Hand` is s30's, and
## `docs/duel-todo.md` §9.1 has listed ours as wrong since the thirty-fourth
## pass. The count in brackets is [QoL], in the same form the player's own
## `Your hand (N)` uses, and it is the whole reason manual p.114 gives for
## showing this bar: *"to keep you aware of how many cards are in that
## hand."* The ▲ / ▼ are NOT in the text — they are painted into the
## `hand_panel_<colour>` sheet itself. StackHand adds the count.
const OPPONENT_HAND_WORD := "Opponent"


func _rebuild_hand(pid: int, container: Control) -> void:
	var hidden := hidden_hands.has(pid) and not game.players[pid].hand_revealed
	if container is HotseatHand:
		container.can_interject = _hotseat_can_interject()
		var open_stack := _spectator_hands() or pid == _hotseat_seat
		container.present(_hand_shown(pid), open_stack,
			_may_see_hand(pid), _card_preview, _on_card_clicked, _highlight_for)
		_arm_hand_auto_cast(container)
		return
	if container is StackHand:
		container.populate(_hand_shown(pid), hidden,
			_on_card_clicked, _highlight_for)
		_arm_hand_auto_cast(container)
		return
	# The fan: the player's own hand, never hidden — a hidden hand is
	# always a StackHand above (the opponent's bar-only window, or a
	# hotseat seat looking away).
	# Kept where it stands unchanged, as the table's are ([method _lay_slots]).
	var slots: Array = []
	for inst in _hand_shown(pid):
		slots.append([inst])
	_lay_slots(container, slots)
	if container is FanHand:
		container.relayout()


# ----------------------------- THE DOUBLE-CLICK IN THE HAND (§6.20c) --
#
# The owner's playtest, 2026-09-04: *"I cannot double-click a castable
# card and lands do not automatically auto-tap."*
#
# THE AUTO-CAST WAS BUILT AND IT WAS UNREACHABLE. [method _auto_cast] is
# called from exactly one place — [method _on_card_look], which
# [method _make_card] connects to a [MiniCard]'s own `gui_input`. That
# covers the battlefield and the FAN hand, both of which are rows of
# MiniCards. It does not cover the STACK hand, which is the original's
# window, the default (`Settings.hand_style`) and the one the owner
# plays with: a [StackHand] is a [CardPile], and a pile draws each card
# as a `MOUSE_FILTER_IGNORE` picture inside a holder `Button` carrying
# `pressed` and NOTHING ELSE. Nothing in that chain ever looks at
# `double_click`, so the gesture could not fire however hard it was
# clicked. Measured under Xvfb with real press/release/press/release
# before this fix: the row's `pressed` fired twice, `_pending_card` was
# the spell, `mode` was PAYING — and `tapped=0`, `stack=0`. The first
# click worked; the second was an ordinary click for the second time.
#
# (The yellow name was never the problem: the same probe read
# `could_afford=true` and `Highlight.CASTABLE` on the same card.)
#
# ARMED FROM HERE, like the pile drag beside it, because `card_pile.gd`
# belongs to another pass today. It hangs on the pile's
# `child_entered_tree` rather than on a sweep after `populate`, and that
# is load-bearing rather than tidy: the FIRST click rebuilds the board,
# which frees the very holder the second click is about to land on, and
# `StackHand._set_collapsed` re-populates without going through
# [method _rebuild_hand] at all. A row armed as it enters the tree is
# armed whoever built it and however often.


## Give every row of the player's hand window the double-click (§6.20c).
func _arm_hand_auto_cast(hand: Control) -> void:
	var pile: CardPile = null
	for child in hand.get_children():
		if child is CardPile:
			pile = child
			break
	if pile == null:
		return
	if pile.child_entered_tree.is_connected(_arm_hand_row):
		return          # every row since is armed as it arrives
	pile.child_entered_tree.connect(_arm_hand_row)
	for holder in pile.get_children():
		_arm_hand_row(holder)


## One row of that window. A face-down row (the opponent's hand) holds a
## `ColorRect` and no [MiniCard], so it names no card and is left alone.
func _arm_hand_row(node: Node) -> void:
	if not (node is Button):
		return
	for face in node.get_children():
		if face is MiniCard and (face as MiniCard).instance != null:
			(node as Button).gui_input.connect(
				_on_hand_card_input.bind((face as MiniCard).instance))
			return


## A press on a card in the hand window. ONLY the double-click: the row's
## own `pressed` still performs the single click exactly as it did, so the
## 1997 *"click on it to cast it. You're prompted to provide mana"* path is
## untouched and this adds the *"alternatively, you can double-click"* one
## beside it (`Duel.hlp`, topic **Spells**).
##
## THE SECOND PRESS IS SWALLOWED. `accept_event()` inside a `gui_input`
## handler stops `BaseButton` seeing the press at all, so its release
## emits no `pressed` and the auto-cast is not followed by a stray single
## click on the same card. The FIRST press is untouched, which is what
## keeps a click a click — and what lets a double-click form at all.
func _on_hand_card_input(event: InputEvent, inst: CardInstance) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed \
			or not mb.double_click:
		return
	accept_event()
	_auto_cast(inst)


# ------------------------------------------------------ ARRANGE CARDS (§2.3) --
#
# THE TOGGLE'S RESTORE SEMANTICS, which are the whole of its design.
#
# Nothing is snapshotted, because nothing needs to be: the engine's own
# zone arrays ARE the unarranged order, and they are never touched. An
# arrange is a VIEW — `BoardOrder` hands back a sorted copy and the
# rebuild iterates that instead. Untoggling therefore restores the exact
# order the table was in before, for free and forever, with no snapshot to
# go stale.
#
# That also answers the only hard question in the item — what happens to a
# card that arrives while the table is arranged. It takes its arranged
# place immediately (it is simply another card in the sorted copy), and
# when the toggle goes off it appears where the ENGINE put it, which for a
# freshly drawn or freshly played card is the end of its zone. A snapshot
# design would have had to invent an answer here; this one inherits the
# right answer from the engine.
#
# It is also the reason the arrange can never desynchronise a click from
# its card: every MiniCard binds its own CardInstance
# (`w.pressed.connect(_on_card_clicked.bind(inst))`), so there is no index
# to drift. s30 has to keep drawing and hit-testing in the same order for
# exactly this reason; we have nothing to keep in step.

## One battlefield row, in the order it should be drawn. Unarranged, the
## engine's own play order; arranged, [BoardOrder]'s. Other permanents are
## never sorted — the reference leaves that row in play order too, and it
## is the row where the player's own grouping carries meaning.
func _display_order(pid: int, cards: Array, row: int) -> Array:
	if not _arranged[pid]:
		return cards
	match row:
		Row.CREATURES: return BoardOrder.creatures(cards)
		Row.LANDS: return BoardOrder.lands(cards)
	return cards


## What [param pid]'s hand window lists: the hand ([method _hand_order]),
## then the seat's 1997 POTENTIAL DRAWS (RulesOptions.potential_draws) —
## each a card titled `Draw a card` wearing the card back, as the manual
## puts it in the hand (p.130), taken with a click
## ([method _on_potential_draw_clicked]). They are no cards of the game:
## nothing but the hand windows sees them.
func _hand_shown(pid: int) -> Array:
	var shown: Array = []
	shown.append_array(_hand_order(pid))
	shown.append_array(_potential_draws.rows(game, pid))
	return shown


## A click on a potential draw in a hand window: its seat draws one card
## now, a fast effect ([method MtgGame.draw_potential]; `Duel.hlp`, topic
## **Draw Phase**: *"Clicking on this to draw the card is considered a fast
## effect"*). Only for a seat at this screen whose hand it may see, and
## only with nothing else under way; the engine's refusal is said like any
## other. A replacement's question (Island Sanctuary) comes up as the
## engine holds the draw on it.
func _on_potential_draw_clicked(inst: CardInstance) -> void:
	var pid := inst.owner_id
	if mode != Mode.NORMAL or _modal_open() or _pending_card != null:
		return
	if not _is_human(pid) or not _may_see_hand(pid):
		return
	_report(game.draw_potential(pid))
	_refresh()


## [param pid]'s hand, in the order it should be drawn.
##
## The 1997 hand window has no arrange of its own — it only scrolls
## (`Duel.hlp`, topic **Hands**) — so this half of the toggle is `[s30]`
## riding a `[1997]` control. The owner asked for both: *"sort the hand
## and the battlefield"*.
func _hand_order(pid: int) -> Array:
	var cards: Array = game.players[pid].hand
	return BoardOrder.hand(cards) if _arranged[pid] else cards


## The sidebar toggle: the whole table at once, which is the control the
## owner specified. No engine call — *"This has no effect on the duel, it
## just makes things neater"* (`Duel.hlp`, topic **Territory**).
## The words the bar flashes when the marks are shown and no card on the
## table wears one — the moment a player is most likely asking where the
## mark comes from.
const NO_AUTO_TAP_NONE := "No card on your table is marked. To mark one, right-click it and choose Don't auto tap this card."


## The reserve strip's switch (the owner, 2026-11-11): show or hide the
## `Don't auto tap this card` marks. [NoAutoTapMark.button] has already
## kept the choice.
func _on_no_auto_tap_toggled(pressed: bool) -> void:
	_show_no_auto_tap = pressed
	var any := false
	for pid in 2:
		for inst in _table_cards(pid):
			if _shows_no_auto_tap(inst) or _shows_choose_mana(inst):
				any = true
	if pressed and not any:
		_note(NO_AUTO_TAP_NONE)
	else:
		_note("Don't auto tap marks: %s" % ("on" if pressed else "off"))
	_refresh()


## Does [param inst] wear the `Don't auto tap this card` mark on the table
## now? While the strip shows the marks: a marked permanent, face up, that
## a seat at the screen controls — the seat that may mark it at all
## ([method _open_card_menu]'s rule).
func _shows_no_auto_tap(inst: CardInstance) -> bool:
	return _show_no_auto_tap and _no_auto_tap.has(inst.id) \
		and inst.zone == Mtg.Zone.BATTLEFIELD and not inst.face_down \
		and _is_human(inst.controller_id)


## Does [param inst] wear the `Choose the mana for its payments` mark on the
## table now? While the strip shows the marks: a marked permanent, face up,
## whoever controls it (a seat at the screen may mark an opponent's Nether
## Void — [method _open_card_menu]).
func _shows_choose_mana(inst: CardInstance) -> bool:
	return _show_no_auto_tap and _choose_mana.has(inst.id) \
		and inst.zone == Mtg.Zone.BATTLEFIELD and not inst.face_down


## THE ARRANGEMENT IS THE PLAYER'S, NOT THE DUEL'S (GitHub issue #37): a
## duel begins with each half as the player last left it. By half, not by
## seat — "yours" is [method _human_seat]'s, so it is asked once the seats
## are known: a local duel's after its computer players are seated, a LAN
## table's as it is built.
func _restore_arranged() -> void:
	var mine := _human_seat()
	_arranged[mine] = ArrangeButton.kept(true)
	_arranged[1 - mine] = ArrangeButton.kept(false)


func _on_arrange_toggled(pressed: bool) -> void:
	for pid in 2:
		_arranged[pid] = pressed
		ArrangeButton.keep(pid == _human_seat(), pressed)
		if pressed:
			_clear_placements(pid)
	# The 1997 table ships no confirmation string for it — its own feedback
	# was the cards moving, which ours do too. Flashed the way a Stop's is
	# (see _on_phase_menu_chosen): a moment, not a state.
	_note("Arrange your cards: %s" % ("on" if pressed else "off"))
	_refresh()


## One territory, from `@MENU_TERRITORY`'s own two entries (§6.3). The
## sidebar toggle then shows pressed only while BOTH halves are arranged,
## which is the only honest thing a table-wide control can say.
func _arrange_seat(pid: int, on: bool) -> void:
	_arranged[pid] = on
	ArrangeButton.keep(pid == _human_seat(), on)
	if on:
		_clear_placements(pid)
	_note("%s: %s" % [
		"Arrange your cards" if pid == _human_seat()
			else "Arrange opponent's cards",
		"on" if on else "off"])
	_refresh()


## ARRANGE UNDOES A MOVE, because that is what the command IS: *"Arrange
## Cards STRAIGHTENS UP the cards in play in the territory where you
## right-clicked"* (`Duel.hlp`, topic **Territory**). A card the player
## dropped where they liked goes back into its row, and the toggle's
## restore semantics are untouched — the rows were never the thing that
## changed (see [method _display_order]).
func _clear_placements(pid: int) -> void:
	for inst in _table_cards(pid):
		_placements.erase(inst.id)


## Whether [param inst] has any counter on it at all — the pile rule's
## question (see [method _rebuild_field]). A kind left at zero in the
## dictionary is not a counter.
func _carries_counters(inst: CardInstance) -> bool:
	for kind in inst.counters:
		if int(inst.counters[kind]) > 0:
			return true
	return false


## ONE small card, fully wired: highlighted, cued, clickable, and hooked
## to the sidebar's enlarged view. Split out of [method _make_widget] in
## the forty-first pass because an ATTACHED card is a card too — it gets
## exactly this treatment, and the aura band it replaced had to re-hand-
## wire a `Button` to keep even half of it.
## [param chain_item] is set only for the entry the CHAIN draws for that
## stack object. It matters for exactly one kind: an ACTIVATED ABILITY on
## the chain is a different object from the permanent that made it
## (CR 113.7a), the permanent has its own widget on the battlefield, and
## `TargetSpec.Kind.ABILITY` — Rust, Ayesha Tanaka — refuses a card ref
## outright. Until 2026-09-02 the picker had no case for the kind at all,
## so the AI could play those two cards and a human could not.
func _make_card(inst: CardInstance, chain_item: StackItem = null) -> MiniCard:
	# The small card answers most of `@CUECARD_SMALLCARD` off the instance,
	# but "Is a target" is a question about the STACK — hand it the game.
	# It goes in through the CONSTRUCTOR: assigning `w.game` afterwards
	# tripped the setter's refresh and re-derived the whole face a second
	# time, on every card of every rebuild (see MiniCard._init).
	var w := MiniCard.new(inst, game)
	# **A CARD THAT IS FACE DOWN IN THE GAME IS FACE DOWN ON THE TABLE.**
	# `MtgGame.put_from_hand_face_down` (Illusionary Mask) sets
	# [member CardInstance.face_down]; until 2026-09-04 nothing carried it
	# onto the widget, so a masked creature was drawn with its name, its
	# art, its oracle tooltip and its printed mana stripes on show — the
	# exact information the card exists to hide (`docs/card-states.md`
	# §5.1). The exile plate and the game log already got this right; the
	# table did not.
	#
	# TO EVERY SEAT, the controller's included. `engine/` has no per-seat
	# visibility model to ask (no `may_look_at`, and `CardInstance`'s flag
	# blanks the card's characteristics for everybody — CR 708.2), so this
	# takes the only reading that cannot leak. See [member
	# MiniCard.face_down] for what changes the day the engine can answer.
	# (The table only: the Showcase and a question show the card to its
	# controller — CR 708.5, gap review 2026-11-10, [method
	# _controller_may_look] — since one seat at a time is known to be
	# looking there, and the table is drawn for both.)
	w.face_down = inst.face_down
	# The `Don't auto tap this card` mark, while the strip shows the marks.
	w.no_auto_tap = chain_item == null and _shows_no_auto_tap(inst)
	w.chooses_mana = chain_item == null and _shows_choose_mana(inst)
	# The points of a division dialled onto this card so far — see
	# [member MiniCard.pending_damage] and [method _pending_damage_for].
	w.pending_damage = _pending_damage_for(inst.id)
	# A card the flight layer is carrying is not drawn where it is going
	# until it gets there — s30's `spellIsAnimating` skip (§2.4). It keeps
	# its slot, so nothing on the board shuffles under the animation.
	if _flight != null and _flight.is_flying(inst.id):
		w.modulate.a = 0.0
	var as_ability := chain_item != null and _chain_names_ability(chain_item)
	w.set_target_state(_ability_target_state(chain_item) if as_ability \
		else _target_state_for(inst))
	# A click shows the card a hover is waiting on, first and at every table
	# — a LAN seat's view takes a permanent's click without this screen's
	# handler (the bug campaign of 2026-12-16, hduel-4; [method _click_shows]).
	w.pressed.connect(_click_shows.bind(inst))
	if chain_item != null and chain_item.kind != Mtg.StackKind.SPELL:
		# An activated OR TRIGGERED ability's entry (Pack 9: a trigger is
		# a "spell or ability" target — Silver Wyvern); the click decides
		# what it names ([method _chain_names_ability]).
		w.pressed.connect(_on_chain_ability_clicked.bind(chain_item))
		# THE ARROW LAYER anchors an ability TARGET (Rust, Ayesha Tanaka,
		# a Wyvern's retarget of a trigger) on this widget, not on the
		# source card's own — see TargetArrows._collect.
		w.set_meta("chain_ability_id", chain_item.id)
	else:
		w.pressed.connect(_on_card_clicked.bind(inst))
	# Hovering ANY visible card docks its enlarged view in the sidebar
	# (the original's examine behavior; the last card persists).
	w.mouse_entered.connect(func() -> void:
		if _card_preview != null and _widget_shows_face(w, inst):
			_card_preview.hover_card(inst))   # waits where the player chose a hover pause
	w.mouse_exited.connect(func() -> void:
		if _card_preview == null:
			return
		_card_preview.hover_ended()   # a hover still waiting is dropped
		if not _card_preview.docked:
			_card_preview.visible = false
			return
		# TOP-OF-CHAIN FALLBACK (§2.14). s30's hover chain ends with the
		# top stack item (`updateHoverPreview`, `duel.go:1930-1953`), so
		# *"the card currently resolving is always the one in the
		# magnifier"*. The docked Showcase otherwise keeps the last card
		# hovered, which is the owner's rule and still holds whenever the
		# chain is empty — this only takes over while something is
		# actually waiting to resolve, which is the moment the player most
		# needs to read it.
		_show_top_of_chain())
	# ONE call to the highlight, not two, and BOTH halves of it are used:
	# the frame ([method MiniCard.set_highlight]) and the yellow NAME
	# ([member MiniCard.castable]).
	#
	# **THE YELLOW NAME USED TO EXIST ONLY IN A PILE.** `castable` was
	# assigned in exactly one place in the whole codebase — `card_pile.gd`
	# — so a hand drawn as a FAN never yellowed a card however castable it
	# was, and which hand style the player had chosen in Options silently
	# changed what the game told them (`docs/card-states.md` §5.5). It is
	# the same yellow that now also promises the double-click auto-cast
	# will work (§6.20c), so a fan player was being denied the promise as
	# well as the cue. Same predicate as the pile's, from the same call.
	var highlight: int = _ability_highlight(chain_item) if as_ability \
		else _highlight_for(inst)
	w.castable = highlight == MiniCard.Highlight.CASTABLE
	w.set_highlight(highlight)
	# §2.15 — the two 1997 "just look at it" gestures, neither of which
	# performs the card's action. See [method _on_card_look].
	w.gui_input.connect(_on_card_look.bind(w, inst))
	return w


## A CLICK SHOWS THE CARD AT ONCE, whatever the hover pause (the bug campaign
## of 2026-12-16, hduel-4): Duel Screen Options' `Showcase on hover:` hint
## and the Help say *"A click, a right-click look and the keys show a card at
## once either way"*, and a click showed nothing — the hover's wait ran on.
## A click on [param inst] while a hover waits on it ends the wait and shows
## what the hover was waiting to show ([method CardPreview.hover_clicked]:
## the card, or a back the viewer may not see past). A table card's press,
## a hand window's row and a pile's card come here; with no pause nothing
## waits and nothing changes.
func _click_shows(inst: CardInstance) -> void:
	if _card_preview != null and inst != null:
		_card_preview.hover_clicked(inst)


## May a hover or a right-press on [param w] put [param inst] in the
## Showcase? A widget drawn face up, always; one drawn as a card back,
## only when it is a back because the card is FACE DOWN IN THE GAME and
## its controller is the one looking (gap review 2026-11-10, CR 708.5 —
## [method _controller_may_look]). A hidden hand's card is a back on the
## widget alone ([member MiniCard.face_down], set by the hand rebuild) and
## stays one.
func _widget_shows_face(w: MiniCard, inst: CardInstance) -> bool:
	if not w.face_down:
		return true
	return inst.face_down and _may_show_face(inst)


## Put the top of the spell chain in the Showcase, if anything is on it
## (§2.14). No-op with an empty chain: the docked Showcase then keeps
## whatever it was last shown, which is the behaviour the owner asked for.
func _show_top_of_chain() -> void:
	if _card_preview == null or game == null or game.stack.is_empty():
		return
	_card_preview.show_card(game.stack.back().card)


## RIGHT-BUTTON GESTURES ON A CARD (§2.15) — *look*, never *act*.
##
## The item was filed as [s30] off `duel.go:1909-1928` (`handleRightClick`
## loads the preview for whatever is under the cursor). It is [1997]:
## `Duel.hlp` names both gestures, and `@MENU_SMALLCARD`
## (`Program/UIStrings.txt:936`) carries one of them as a printed
## accelerator on the card mini-menu's second entry —
## `Show full card\tR DblClk`.
##
##  - **Right-double-click** = Show full card. `Duel.hlp`, topic
##    **Territory**: *"**Show full card** displays the card in the
##    Showcase. (When you're using the Advanced Layout, this opens a
##    temporary Showcase in which to display the card. You can also
##    double-right-click to perform the same function.)"*
##  - **Right-press and HOLD** = bring the card to the front for as long
##    as the button is down. Stated twice, under **Hands** and again under
##    **Territory**: *"You can also right-click and hold to bring a card
##    in your hand to the front for as long as you hold the mouse
##    button."* In a stacked hand the cards overlap to their name bands,
##    so "to the front" is literal — the held card lifts clear of the two
##    beside it. We raise it and dock it in the Showcase at the same time,
##    because our Showcase is permanent where the original's Advanced
##    Layout conjures one.
##
## A single right-click is NOT handled here: it belongs to the card's
## mini-menu (`@MENU_SMALLCARD`, §6.12), which is the entry point BOTH of
## these gestures are shortcuts past.
func _on_card_look(event: InputEvent, w: MiniCard, inst: CardInstance) -> void:
	# THE LEFT BUTTON'S DRAG (§2.3b). Motion only ever reaches here while
	# this widget holds the mouse, which is exactly the span of a drag.
	if event is InputEventMouseMotion and _drag_inst == inst:
		_drag_motion((event as InputEventMouseMotion).global_position)
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	_click_at = mb.global_position
	_click_frame = Engine.get_process_frames()
	# THE LEFT BUTTON'S SECOND CLICK — the 1997 auto-cast (§6.20c). The
	# widget is a Button, so its own `pressed` has already fired for the
	# FIRST click of the pair and the cast has begun; this picks it up
	# where it stands. Win32 orders the messages the same way
	# (WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK), so the original's
	# first click began the cast too — which is exactly why `Duel.hlp`
	# describes the double-click as taking over the MANA and nothing else.
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			if mb.double_click:
				accept_event()
				_cancel_drag()
				_auto_cast(inst)
				return
			_begin_drag(w, inst, mb.global_position)
			return
		# THE RELEASE. A press that never travelled [constant DRAG_SLOP] is
		# a CLICK and is left alone — the Button's own `pressed` fires and
		# the card does its primary function. One that did travel is a
		# MOVE, and swallowing the release here is what stops it also
		# tapping the land or taking it as a target.
		var moved := _dragging
		_commit_drag()
		if moved:
			accept_event()
		return
	if mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	if mb.pressed:
		if _widget_shows_face(w, inst) and _card_preview != null:
			_card_preview.show_card(inst)
		# The lift, held only while the button is. z_index, not a reparent:
		# the card stays exactly where the row put it and simply stops
		# being overlapped. It is put back where it RESTED, which is 0 —
		# a card carries no z of its own on the table, its holder does.
		_lifted_rest_z = w.z_index
		w.z_index = LIFT_Z - _z_under(w)
		_lifted_card = w
		_right_press_ms = Time.get_ticks_msec()
	else:
		_drop_lifted_card()
		# THE SAME BUTTON CARRIES TWO GESTURES, and `Duel.hlp` names them
		# one after the other: *"Right-clicking on a card also opens a
		# mini-menu"* and *"You can also right-click and HOLD to bring a
		# card in your hand to the front for as long as you hold the mouse
		# button."* Holding is what tells them apart, so a right-click
		# that was let go quickly is the MENU and a longer one was the
		# look (§2.15, §6.12).
		if Time.get_ticks_msec() - _right_press_ms < HOLD_MS:
			_open_card_menu(inst, mb.global_position)


## z_index a right-held card lifts to — above its neighbours in the row and
## below the floating windows (the chain sits at 80, the Situation Bar 90).
const LIFT_Z := 60


## The z the board has already put under [param node]: its row's step
## ([constant ROW_Z_STEP]), a pile holder's own step, the free layer's.
## A lifted or dragged card is given its z against the SCREEN's ladder —
## under the floating windows, whichever row it came from — and z is
## relative, so what its ancestors add is taken off first.
func _z_under(node: Control) -> int:
	var total := 0
	var n := node.get_parent()
	while n != null and n != self:
		if n is CanvasItem:
			total += (n as CanvasItem).z_index
		n = n.get_parent()
	return total

## How long the right button has to be down for the gesture to count as a
## HOLD rather than a click (§6.12). Windows' own press-and-hold threshold
## is a shade under half a second; a quarter is enough here, because the
## thing a short click does — open a menu — is undone by pressing Escape
## and the thing a long one does is undone by letting go.
const HOLD_MS := 250

## When the right button went down on a card.
var _right_press_ms := 0

## The card currently held to the front by the right button, if any.
var _lifted_card: MiniCard = null

## The z_index it rested at before the lift, and goes back to.
var _lifted_rest_z := 0


## Put a right-held card back down. Called on release and defensively from
## [method _rebuild_field], because a rebuild frees the widget the release
## would otherwise have arrived at.
func _drop_lifted_card() -> void:
	if _lifted_card != null and is_instance_valid(_lifted_card):
		_lifted_card.z_index = _lifted_rest_z
	_lifted_card = null


# ---------------------------------------- MOVING A CARD BY HAND (§2.3b) --
# See the block comment beside [member _placements] for the whole feature.


## The outermost node the LAYOUT positions for [param w] — a tapped card
## sits inside its rotation holder and an enchanted one inside its aura
## wrap ([method _make_widget]), and it is that outer node a placement
## records and a drag moves, never the card inside it.
## GIVE EVERY ROW OF A BATTLEFIELD PILE THE DRAG GESTURE (§2.3b, added
## 2026-09-03). A [CardPile] draws each card as a `MOUSE_FILTER_IGNORE`
## picture inside a holder `Button` that carries `pressed` and nothing
## else, so the press that arms a drag reached nothing that knew how to
## start one — and lands, artifacts and enchantments group into a pile the
## moment there are two of them, which is why the owner's report was the
## flat *"Card on board still cannot be dragged across the board"* rather
## than "only creatures move".
##
## CONNECTED FROM HERE rather than from `CardPile.populate`, because that
## file belongs to another pass today. The walk is the pile's own drawing
## order and nothing more: one `Button` per row, one [MiniCard] inside it
## naming the card. When the pile grows a hook of its own this collapses
## into passing a callable to `populate`.
func _arm_pile_drag(pile: CardPile) -> void:
	for holder in pile.get_children():
		if not (holder is Button):
			continue
		for face in holder.get_children():
			if face is MiniCard:
				holder.gui_input.connect(_on_piled_card_input.bind(
					holder, (face as MiniCard).instance))
				break


## A PRESS ON A CARD INSIDE A PILE (§2.3b). Only the drag: the pile's
## holder is a `Button` and its own `pressed` signal still does the card's
## primary function, exactly as it always did — this adds the gesture that
## was missing and takes nothing away.
##
## Two things differ from [method _on_card_look] and both are the pile's
## doing. The node that moves is the ROW HOLDER, not a [MiniCard] (the
## MiniCard inside it is `MOUSE_FILTER_IGNORE` and is only a picture); and
## a covered row is CLIPPED to its title bar, so the clip comes off the
## moment the gesture becomes a real drag and the whole card slides out of
## the stack under the pointer.
func _on_piled_card_input(event: InputEvent, holder: Control,
		inst: CardInstance) -> void:
	if event is InputEventMouseMotion and _drag_inst == inst:
		# There used to be a second difference from `_on_card_look`, and
		# the pile removed it: a covered row was CLIPPED to its title bar,
		# so the clip came off the moment the gesture became a real drag
		# and the whole card slid out of the stack under the pointer. A
		# battlefield pile row is a WHOLE card now, occluded by the row in
		# front of it rather than cropped (`CardPile.populate`,
		# 2026-09-04), so there is no clip left to take off — the card was
		# already whole before the drag began.
		_drag_motion((event as InputEventMouseMotion).global_position)
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	_click_at = mb.global_position
	_click_frame = Engine.get_process_frames()
	if mb.pressed:
		if mb.double_click:
			# The pile's own double-click is the 1997 auto-cast, and the
			# holder's `pressed` has already begun it — do not also start
			# dragging the card out from under it.
			_cancel_drag()
			return
		_begin_drag_node(holder, inst, mb.global_position)
		return
	# The release. A press that never travelled [constant DRAG_SLOP] is a
	# CLICK and is left for the holder's own `pressed`; one that did travel
	# is a MOVE, and swallowing it here is what stops the same gesture also
	# tapping the land it just carried across the table.
	var moved := _dragging
	_commit_drag()
	if moved:
		accept_event()


## The node a drag of [param w] carries: the child of the row or the free
## layer that [param w] sits in — the card itself, its tap holder, or its
## Aura fan's wrap. NULL for a card that is not on the table at all (hunt
## of 2026-10-21): an ability's card on the chain stands for its source
## permanent, a card in the Combat window for its creature, and handing
## back [param w] there let a 5 px slip of a click on one write a table
## placement for that permanent — the Sorcerer whose ping was being
## clicked jumped to where the chain card was let go.
func _layout_root(w: Control) -> Control:
	var node: Control = w
	while node.get_parent() is Control:
		var parent: Control = node.get_parent()
		if parent is SqueezeRow or _free_layers.has(parent):
			return node
		node = parent
	return null


## Which board half [param inst] is drawn in, or -1.
func _half_of(inst: CardInstance) -> int:
	if inst.zone != Mtg.Zone.BATTLEFIELD:
		return -1
	for pid in 2:
		if game.players[pid].battlefield.has(inst) \
				or game.players[pid].phased_out.has(inst):
			return pid
	return -1


## Arm the gesture. Nothing moves and nothing is claimed yet: until the
## pointer travels [constant DRAG_SLOP] this is still an ordinary click.
## [param at] is where the press landed, from the press's own event.
func _begin_drag(w: MiniCard, inst: CardInstance, at: Vector2) -> void:
	# AN ATTACHMENT MOVES ITS HOST (hunt of 2026-10-21). An Aura's band is
	# drawn in its host's fan, so the root is the host's wrap and the host
	# is what the player carries — but the drop was written for the Aura,
	# which the free layer never draws, and the stack snapped back.
	var host := inst
	for _guard in 8:
		if game == null or host.attached_to == -1:
			break
		var under: CardInstance = game.find_instance(host.attached_to)
		if under == null:
			break
		host = under
	_begin_drag_node(_layout_root(w), host, at)


## The same gesture, armed on a node the caller has already chosen. A card
## inside a [CardPile] cannot use [method _layout_root]: its holder's
## parent chain runs through the PILE, so the walk would hand back the
## whole pile and the player would drag five cards at once.
func _begin_drag_node(root: Control, inst: CardInstance, at: Vector2) -> void:
	_cancel_drag()
	if game == null or root == null or _half_of(inst) == -1:
		return
	_drag_inst = inst
	_drag_root = root
	_drag_rest_z = root.z_index
	_drag_from = at
	_drag_origin = root.global_position
	_dragging = false


## The pointer moved with the button down, to [param at] (the motion
## event's own global position).
func _drag_motion(at: Vector2) -> void:
	if _drag_root == null or not is_instance_valid(_drag_root):
		_cancel_drag()
		return
	var delta := at - _drag_from
	if not _dragging:
		if delta.length() < DRAG_SLOP:
			return
		_dragging = true
		_drag_root.z_index = DRAG_Z - _z_under(_drag_root)
	# THE BOUNDARY IS VISIBLE, not a snap-back on release: the card stops
	# dead at the edge of its own territory and the pointer runs on
	# without it (§2.3b). Clamping only on drop let the player carry a
	# card right off the table, see it vanish under the half's
	# `clip_contents`, and only learn where it really went when they let
	# go — the owner's *"the mini-cards can be moved out of the playfield
	# and hide"*. The offset is measured from [member _drag_from] rather
	# than accumulated, so a pointer that leaves and comes back picks the
	# card up again exactly where it left it.
	var want := _drag_origin + delta
	var pid := _half_of(_drag_inst)
	var layer: Control = _free_layers[pid] if pid != -1 else null
	if layer != null:
		want = layer.global_position + _clamp_in_half(pid,
			want - layer.global_position, _drag_inst)
	_drag_root.global_position = want


## Finish the gesture: a drag that happened is written into
## [member _placements] and the board is rebuilt around it. A press that
## never became a drag simply forgets itself.
## [param refresh] is off for the call inside [method _rebuild_field],
## which is already rebuilding.
func _commit_drag(refresh := true) -> void:
	if _drag_root == null or _drag_inst == null or not _dragging \
			or not is_instance_valid(_drag_root):
		_cancel_drag()
		return
	var inst := _drag_inst
	var pid := _half_of(inst)
	var where := _drag_root.global_position
	_cancel_drag()
	if pid != -1:
		_place_card(pid, inst, where)
	if refresh:
		_refresh()


## Record where [param inst] now sits, in its own half's coordinates and
## clamped inside [method _placement_bounds] so a card can never be
## dropped where it cannot be seen.
## Re-inserting the id is what puts the moved card ON TOP of the others.
func _place_card(pid: int, inst: CardInstance, at_global: Vector2) -> void:
	var layer: Control = _free_layers[pid]
	if layer == null:
		return
	var local := _clamp_in_half(pid, at_global - layer.global_position, inst)
	_placements.erase(inst.id)
	_placements[inst.id] = local


# ------------------------------------- THE PLAYFIELD BOUNDARY (§2.3b) --
#
# The owner's playtest, 2026-09-04: *"The mini-cards can be moved out of
# the playfield and hide — make the playfield boundary for mini cards so
# they cannot possibly be moved and hidden out of the playfield!"*
#
# WHOLLY INSIDE, NOT A CORNER INSIDE. The first pass clamped the widget's
# TOP-LEFT against `layer.size - span`, which is right only while `span`
# is right, and `span` was read off the node being dragged
# (`max(node.size, MiniCard.SIZE)`). Three things that node does not know
# then walked cards off the table:
#
#   1. A CARD THAT TAPS LATER. `MiniCard.turn_holder` is
#      [constant MiniCard.TURN_HOLDER_SIZE] = 114x140 against a card's
#      132x106: a card parked flush with the bottom of its half untapped
#      grew 34px DOWNWARD the moment it tapped, straight through the
#      half's `clip_contents`. The first answer reserved the UNION of the
#      two footprints whether or not the card was tapped, and that is
#      what held an upright card 34px off the bottom of the table (EDGE
#      TO EDGE, below). The turn is answered where the card is DRAWN
#      instead ([method _rebuild_placed]): it is shown wholly inside the
#      half in the shape it has now, and the placement keeps what the
#      player put down — so a card parked flush with the bottom is lifted
#      while it is turned and lands flush again when it untaps, rather
#      than creeping upward one tap at a time.
#   2. AN ENCHANTED CARD. The aura fan is drawn at `-AURA_PEEK.y` per
#      attachment ABOVE the host's own box (see [method _make_widget],
#      which says why it overflows rather than reserves), so a host at
#      the top edge had its auras cut off. That overflow is part of the
#      footprint here, which is why a span is a [Rect2] with an origin
#      and not just a size.
#   3. THE SEAT. `_half_of` already sends every drop back to its owner's
#      half, and that is deliberate rather than incidental: a card in the
#      other territory would say something false about who controls it.
#
# WHAT THE BOUNDS ARE, AND WHY. The visible table, not merely the half:
#
#   * THE WHOLE HALF, EDGE TO EDGE. The owner, 2026-10-18: *"I should be
#     able to put them so their bottom edge of the mini card touches the
#     bottom of playmat. And same for all edges and same for top
#     playmat!"* Until then the bound was the half inset as its rows are
#     ([constant BOARD_INSET] / [constant BOARD_INSET_V]) and the span the
#     union in 1. above, which together held an upright card 8px off the
#     sides, 6px off the top and 40px off the bottom. The ROWS keep their
#     inset — that is the layout's margin — but a card the player moves
#     goes where they put it, and the span is the CARD THEY SEE: not the
#     turn holder's 4px of slack, and not a shape it may take later. A
#     card flush with the seam is still plainly in its own half: each
#     half is its own ground and clips its own cards, so none can lean
#     across.
#
# ...AND NOTHING SUBTRACTED FOR CHROME — not even the floating hand
# window, which for one day it was. The owner settled it on 2026-09-04:
# *"Yes, the hand stack can be present anywhere — only cast mini-cards
# are bound to the playfield."* The window is opaque and taller than a
# card, so it CAN cover one; that is not the same as losing one. The
# player owns both objects, and one more drag of either uncovers the
# card. What it cost to pretend otherwise is in [method
# _reclamp_placements].
#
# The rest of the chrome needs no bound and it is worth writing down why,
# because "clamp to the visible area" could otherwise eat the table:
#
#   * The zone column, the seat portraits and the phase/combat bar are
#     SIBLINGS of the board in the root `HBoxContainer` — they are beside
#     the halves, never over them, so there is nothing to subtract.
#   * The Situation Bar floats over the seam but is ~36px tall against a
#     106px card; it cannot hide one, and shrinking both halves by a
#     whole card to clear a bar the cards read fine under would cost the
#     board its two best rows.
#   * The FAN hand stands on a floor over the whole board (campaign
#     2026-12-22, ffloat: [method FanHand.stand_over]), over its home row at
#     the foot of your half or wherever its grip was let go. Its cards are
#     drawn over a card dropped under them ([constant FanHand.FRONT_Z]) and
#     take the mouse there; what shows of the dropped card beside them is
#     the card's, and one more drag of the fan — or `Arrange my cards` —
#     uncovers the rest. (While the fan was a row INSIDE the half the free
#     layer came after it in the tree: the dropped card was drawn under the
#     fan's cards all the same, and took the clicks meant for them.)


## The rectangle a placed card must lie WHOLLY inside, in [param pid]'s
## free-layer coordinates: the whole half, edge to edge. Empty when the
## half has not been laid out yet, which is the caller's signal to leave
## the placement alone.
func _placement_bounds(pid: int) -> Rect2:
	var layer: Control = _free_layers[pid]
	if layer == null or layer.size.x <= 0.0 or layer.size.y <= 0.0:
		return Rect2()
	return Rect2(Vector2.ZERO, layer.size)


## The box the cards the player SEES for [param inst] fill, in the shape
## it has right now, RELATIVE to the top-left a placement records — see
## the block comment above for what it has to cover. `position` is the
## turned card's corner inside its holder's slack, raised by the upward
## overflow of an aura fan.
func _placement_span(inst: CardInstance) -> Rect2:
	# Upright, the widget IS the card. Turned, it is the holder
	# (`MiniCard.turn_holder`) with the card centred in 4px of slack, and
	# only the card has to stay on the table.
	var seen := MiniCard.SIZE
	var corner := Vector2.ZERO
	if _turned_on_table(inst):
		seen = Vector2(MiniCard.SIZE.y, MiniCard.SIZE.x)
		corner = (MiniCard.TURN_HOLDER_SIZE - seen) / 2.0
	var auras := _fan_steps(inst)
	if auras == 0:
		return Rect2(corner, seen)
	# The fan: a whole card wide, one step to the RIGHT per attachment off
	# the host's own corner (`_make_widget`), and AURA_PEEK.y per step
	# ABOVE the host's box, which is the part that falls outside it.
	var up := AURA_PEEK.y * float(auras)
	return Rect2(corner - Vector2(0.0, up), Vector2(
		maxf(seen.x, MiniCard.SIZE.x + AURA_PEEK.x * float(auras)),
		seen.y + up))


## Is [param inst] drawn TURNED — [method MiniCard.wants_rotation]'s test,
## read off the instance because the span is wanted before any widget
## exists.
func _turned_on_table(inst: CardInstance) -> bool:
	return inst != null and inst.zone == Mtg.Zone.BATTLEFIELD and inst.tapped


## [param local] pulled back until the whole of [param inst]'s widget sits
## inside [method _placement_bounds]. A half too small to hold a card pins
## it to the top-left corner rather than inventing room.
func _clamp_in_half(pid: int, local: Vector2, inst: CardInstance) -> Vector2:
	var bounds := _placement_bounds(pid)
	if bounds.size == Vector2.ZERO:
		return local
	var span := _placement_span(inst)
	var lo := bounds.position - span.position
	var hi := bounds.end - span.size - span.position
	return Vector2(
		clampf(local.x, lo.x, maxf(lo.x, hi.x)),
		clampf(local.y, lo.y, maxf(lo.y, hi.y)))


## RE-CLAMP EVERY PLACED CARD the board already draws, and rebuild the
## halves whose cards actually moved.
##
## A placement lives for the whole duel and is stored in HALF coordinates,
## so it survives a resize as an absolute offset would not — but surviving
## is not the same as still fitting. Under this project's `canvas_items` /
## `expand` stretch a 1920x1080 window is a 1422x800 CANVAS and a 1280x800
## one is 1280x800, so parking a card at the right edge of the first and
## reopening in the second leaves it 142px out in the dark behind the
## half's `clip_contents` (measured). A RESIZE IS THE ONLY CALLER, wired
## from each half's own `resized` ([method _board_half]).
##
## THE CLAMP IS DRAWN, NOT WRITTEN (2026-10-18). [method _rebuild_placed]
## draws each card inside the half it has now, so all a resize needs is a
## redraw of the halves whose cards it moved — and the placement keeps
## what the player put down, so a card parked at the right edge of a wide
## window is back at that edge when the window grows again.
##
## AND IT IS THE ONLY ONE IT MAY EVER HAVE. For one day the floating hand
## window called this too: the playfield boundary subtracted the window's
## band, and the window drove it through `item_rect_changed` — a signal a
## Control emits when it MOVES, not merely when it resizes. So every drag
## of the hand window redrew the boundary and shoved the placements that
## fell outside the new one, which is the owner's *"When I move my hand
## stack, also other cards move on the table. They shouldn't."* Measured
## under Xvfb with a real press-move-release on the window's grip: ONE
## 480px drag fired this twelve times and moved two of three placed cards,
## collapsing both onto the same x.
##
## The maths was right and the behaviour was still wrong, which is the
## lesson worth keeping. A PLACEMENT IS A STATEMENT OF INTENT. A re-clamp
## is a rescue for a card that would otherwise be off-screen and
## unreachable — never a tidy-up, and never something a piece of chrome
## the player is free to move gets to trigger.
func _reclamp_placements() -> void:
	if game == null:
		return
	if _dragging:
		# A card in the player's hand right now is clamped by
		# [method _drag_motion] on every move and again by
		# [method _place_card] when it lands. Rebuilding the layer here
		# would free the widget under the pointer mid-gesture, which is the
		# same hazard [method _rebuild_field] answers with its
		# `_commit_drag(false)`.
		return
	# DEFERRED: this arrives from a `resized` notification, and freeing and
	# rebuilding the layer's children in the middle of a layout pass is how
	# a duel screen gets a "Condition ... is true" at teardown.
	_redraw_moved_placements.call_deferred()


## Rebuild each free layer holding a card that is no longer drawn where
## [method _clamp_in_half] now puts it. Measured after the layout pass,
## so the half's new size is the one compared against.
func _redraw_moved_placements() -> void:
	if game == null or _dragging or _thinking:
		return
	for pid in 2:
		var layer: Control = _free_layers[pid]
		if layer == null:
			continue
		for w in layer.get_children():
			var id: int = w.get_meta(PLACED_ID, -1)
			var inst: CardInstance = game.find_instance(id) \
				if _placements.has(id) else null
			if inst != null and not (w as Control).position.is_equal_approx(
					_clamp_in_half(pid, _placements[id], inst)):
				_rebuild_placed(pid)
				break


## Forget a gesture in progress, putting a lifted widget back down.
func _cancel_drag() -> void:
	if _drag_root != null and is_instance_valid(_drag_root):
		_drag_root.z_index = _drag_rest_z
	_drag_root = null
	_drag_inst = null
	_dragging = false


## How many cards stand behind [param inst] in its fan: its attachments,
## the chosen-type ghost when it made a choice and the shield ghost when
## it wears one, plus its persistent text changes — the number both the
## widget ([method _make_widget]) and
## the free layer's footprint ([method _placement_span]) count by.
func _fan_steps(inst: CardInstance) -> int:
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return 0
	return inst.attachments.size() \
		+ (1 if _chosen_ghost_data(inst) != null else 0) \
		+ (1 if _shield_ghost_data(inst) != null else 0) \
		+ _fan_reminders(inst).size()


## The current text-changing effects, including Pack 3's Circle rewrite. UI
## reminders derived from the recorded rules state (or the online public
## snapshot), not extra permanents, attachments or legal targets.
##
## EACH NAMES THE CARD THAT MADE IT AND SAYS HOW LONG IT LASTS (campaign
## 2026-12-18, oduel D1): the engine keeps both beside the change ([method
## MtgGame.text_change_notes]) — Whim of Volrath's change ends at end of
## turn, and Mind Bend's is Mind Bend's. This table names a change only
## where nothing else does: a Balduvian Shaman's Circle (one card makes
## it), a change made outside any resolution, a LAN view that does not
## carry the source. Every text-changing card of the pool: Magical Hack,
## Sleight of Mind, Quarum Trench Gnomes, Balduvian Shaman (Pack 3), Mind
## Bend (Pack 8), Whim of Volrath (Pack 9, until end of turn).
const TEXT_CHANGE_SOURCES := {
	"land_type": "Magical Hack",
	"color_word": "Sleight of Mind",
	"mana_color": "Quarum Trench Gnomes",
	"circle_color": "Balduvian Shaman",
}
var _text_change_ghosts: Dictionary = {}


func _text_change_ghost_data(inst: CardInstance) -> Array[CardData]:
	var out: Array[CardData] = []
	if inst == null or inst.face_down or inst.zone not in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.STACK]:
		return out
	# A LAN guest's card carries the host's changes in its view
	# (`sg_text_effects`, [SgCardPresentation]); a local one asks the engine.
	var changes: Array = []
	if inst.has_meta("sg_text_effects"):
		changes = (inst.get_meta("sg_text_effects") as Array).duplicate()
	elif game != null:
		changes = game.text_change_notes(inst)
	else:
		changes = inst.text_changes.duplicate()
	# Pack 3's limited Circle rewrite keeps its chosen color in public
	# memory rather than text_changes. Read it, without loading pack scripts.
	if inst.memory.has("shaman_circle_color"):
		changes.append({"kind": "circle_color", "to": inst.memory.shaman_circle_color})
	for change in changes:
		var kind := String(change.get("kind", ""))
		var source_name := String(change.get("source", ""))
		if source_name == "":
			source_name = String(TEXT_CHANGE_SOURCES.get(kind, "Text change"))
		var lasts := "Lasts until end of turn." if bool(change.get("until_eot", false)) \
			else "Lasts until the affected object leaves play."
		var key := JSON.stringify([inst.data.card_name, change])
		if not _text_change_ghosts.has(key):
			var from_word := str(change.get("from", "")).capitalize()
			var to_word := str(change.get("to", "")).capitalize()
			if kind in ["color_word", "mana_color", "circle_color"]:
				from_word = Mtg.COLOR_NAMES.get(change.get("from"), from_word)
				to_word = Mtg.COLOR_NAMES.get(change.get("to"), to_word)
			var scope := "Land types / landwalk"
			if kind == "color_word":
				scope = "Color words / protection"
			elif kind == "mana_color":
				scope = "Mana production"
			elif kind != "land_type":
				scope = "Text"
			# Words rather than a Unicode arrow: imported 1997 fonts need
			# not carry that glyph, and the change must remain readable.
			var explanation := "%s: %s becomes %s." % [scope, from_word, to_word]
			if kind == "circle_color":
				explanation = "Circle protection: %s.\nCumulative upkeep {1}." % to_word
			var source := CardRegistry.get_card(source_name) if CardRegistry.has_card(source_name) else null
			var data := source.shallow_copy() if source != null \
				else CardData.new(source_name, "", Mtg.CardType.ENCHANTMENT)
			data.oracle("Effect reminder on %s.\n%s\n" % [inst.data.card_name, explanation]
				+ "Applied in order with the other text changes. %s\n" % lasts
				+ "Visual reminder only — not a permanent, Aura, or legal target.")
			_text_change_ghosts[key] = data
		out.append(_text_change_ghosts[key])
	return out


# --- `Show invisible effects` (Ctrl+I): the 1997 effect cards ----------
# (campaign 2026-12-15; [EffectCards], [EffectNotes], [EffectCardLayer])
#
# With the switch on, each lasting effect on a permanent is a yellow card
# behind it in its fan — the outermost reminders there, outside the text
# changes — and a delayed trigger with no permanent under it stands in its
# seat's territory. With it off (the default) none of this runs and the
# table is what it was before effect cards were built.

## The effect cards' definitions, by [method EffectCards.key_of], so a
## redraw hands the same object back and a kept slot stays kept.
var _effect_ghosts: Dictionary = {}
var _effect_layer: EffectCardLayer = null
## The switch as the redraw in progress read it ([method _refresh]): the
## fan asks several times a card, and with the switch off each must cost a
## test and nothing more.
var _effect_cards_on := false
## The reserve strip's sixth button ([method EffectCards.button]).
var _effect_cards_button: Button = null


func _effect_data(card: Dictionary) -> CardData:
	var key := EffectCards.key_of(card)
	if not _effect_ghosts.has(key):
		_effect_ghosts[key] = EffectCards.build_data(card)
	return _effect_ghosts[key]


## The effect cards standing behind [param inst], innermost first; none
## while the switch is off.
func _effect_ghost_data(inst: CardInstance) -> Array[CardData]:
	var out: Array[CardData] = []
	if not _effect_cards_on or game == null:
		return out
	if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
		return out
	for card in EffectCards.cards(game.effect_notes_on(inst)):
		out.append(_effect_data(card))
	return out


## The reminder cards of [param inst]'s fan that are no attachment and no
## shield: its text changes, then its effect cards outside them.
func _fan_reminders(inst: CardInstance) -> Array[CardData]:
	var out := _text_change_ghost_data(inst)
	out.append_array(_effect_ghost_data(inst))
	return out


## The node name of reminder [param at] of [param reminders]: a text
## change's as it always was, an effect card's counted among its own.
func _reminder_name(reminders: Array[CardData], at: int) -> String:
	if not EffectCards.is_effect(reminders[at]):
		return "TextChangeGhost%d" % at
	var first := at
	while first > 0 and EffectCards.is_effect(reminders[first - 1]):
		first -= 1
	return EffectCards.FAN_NAME % (at - first)


## One effect card with no permanent under it, for [EffectCardLayer].
func _effect_loose_card(card: Dictionary, pid: int) -> Control:
	var data := _effect_data(card)
	return _ghost_card(data, CardInstance.new(data, -1, pid), EffectCards.LOOSE_NAME)


## AN EFFECT CARD IS READ, NEVER PLAYED — and it must be readable without
## a mouse. So, unlike the other reminders: the pad's D-pad hops onto what
## is seen of it (`PadControls.TARGET_META`, by its literal as elsewhere in
## this file), the keys can stand on it, and standing on it shows it on the
## large card as resting the pointer on it does.
func _dress_effect_card(ghost: MiniCard, ghost_inst: CardInstance) -> void:
	ghost.art_override = EffectCards.art_for(EffectCards.source_of(ghost_inst.data))
	ghost.refresh()
	# The face read afresh is an enabled one ([method MiniCard.refresh]):
	# an effect card never presses.
	ghost.disabled = true
	ghost.set_meta("pad_target", true)
	ghost.focus_mode = Control.FOCUS_ALL
	ghost.focus_entered.connect(func() -> void:
		if _card_preview != null:
			_card_preview.show_card(ghost_inst))


## THE KEYS WALK UP INTO THE FAN: from [param host] Up stands on its
## innermost effect card, Up again on the next, Down comes back. The
## cards lie under their host, so the engine's own nearest-neighbor walk
## would not find them.
func _link_effect_cards(host: MiniCard, wrap: Control) -> void:
	var below: Control = host
	var at := 0
	while true:
		var card := wrap.get_node_or_null(EffectCards.FAN_NAME % at) as Control
		if card == null:
			break
		below.focus_neighbor_top = below.get_path_to(card)
		card.focus_neighbor_bottom = card.get_path_to(below)
		below = card
		at += 1


func _update_effect_cards() -> void:
	if _effect_cards_button != null \
			and _effect_cards_button.button_pressed != EffectCards.shown():
		_effect_cards_button.set_pressed_no_signal(EffectCards.shown())
	if _effect_layer == null:
		return
	_effect_layer.halves = [
		_half_rows[0].get_parent() if _half_rows[0] != null else null,
		_half_rows[1].get_parent() if _half_rows[1] != null else null]
	_effect_layer.bar = _situation_bar
	_effect_layer.rebuild(game)


## The strip's button was pressed: it wrote the switch itself.
func _on_effect_cards_toggled(_pressed: bool) -> void:
	_refresh()
# --- end effect cards ---


## The ghost cards built for the choices on the table, by chooser and
## choice ("Aswan Jaguar|elf"), so a redraw hands the same definition
## back and the sidebar's preview cache keeps its art.
var _chosen_ghosts: Dictionary = {}


## The card to draw behind [param inst] for the creature type it chose,
## or null: [member CardData.chosen_type_key] names where the choice is
## kept. An absent memory key means the trigger has not resolved yet;
## an empty value means it resolved with no creature type available and
## gets a "No creatures" reminder. Read only the recorded result, never
## inspect the opponent's library from the presentation layer.
##
## The ghost is an AURA IN THE CHOOSER'S COLOUR titled with the type —
## "Elf", "Enchantment — Aura" — which is what the owner asked to see
## and what the fan already knows how to draw; its text says who chose.
func _chosen_ghost_data(inst: CardInstance) -> CardData:
	if inst == null or inst.data.chosen_type_key == "":
		return null
	if not inst.memory.has(inst.data.chosen_type_key):
		return null
	var chosen := String(inst.memory[inst.data.chosen_type_key])
	var key := "%s|%s" % [inst.data.card_name, chosen]
	if not _chosen_ghosts.has(key):
		var title := chosen.capitalize()
		var explanation := "%s chose this creature type as it came into play." \
			% inst.data.card_name
		if chosen == "":
			title = "No creatures"
			explanation = "%s found no creature types in the opponent's library. " \
				% inst.data.card_name + "No creature type was chosen."
		_chosen_ghosts[key] = CardData.new(title, "",
				Mtg.CardType.ENCHANTMENT) \
			.with_subtypes(["aura"]) \
			.with_colors(inst.data.color_mask()) \
			.oracle(explanation)
	return _chosen_ghosts[key]


## THE CHOSEN-TYPE GHOST — the creature type an Aswan Jaguar rolled as it
## came into play, drawn behind it like an aura for as long as it stands.
## `[QoL]`, 2026-09-08: *"When "aswan jaguar" comes into play, it chooses
## a random creature type from opponent deck. The chosen creature type
## name should be present as a back mini card like aura - with creature
## type as it name on the aura card top, so player quickly knows which
## type was randomly chosen!"* A card built for the purpose
## ([method _chosen_ghost_data]), with no instance behind it, no id and
## nothing to click, its title band the one word that matters; hovering
## it docks it in the sidebar, where the text says whose choice it is.
## Drawn for EITHER seat's Jaguar: the opponent's chose from YOUR deck,
## and which of your creatures it hunts is the thing you most want to
## know.
func _chosen_ghost(inst: CardInstance) -> MiniCard:
	return _ghost_card(_chosen_ghost_data(inst), inst, "ChosenGhost")


## The card to draw behind [param inst] for the shield it carries, or
## null: the definition that filled its prevention pool while the pool
## still holds — and not the creature's own (a Rock Hydra's `{R}`, a
## Rasputin's dream), which the words on its face already say.
func _shield_ghost_data(inst: CardInstance) -> CardData:
	if inst.prevention <= 0 or inst.prevention_source == null:
		return null
	if inst.prevention_source == inst.data:
		return null
	return inst.prevention_source


## A SHIELD GHOST — the Healing Salve that was cast on this creature,
## drawn behind it like an aura for the turn its shield lasts. `[QoL]`,
## 2026-09-07: *"Cast Healing Salve on a creature should be like an aura
## (mini card behind a creature), just last only one turn. To know that
## that creature has healing salve on it. (Now it goes to graveyard.)"*
## The Salve IS in the graveyard, and stays there: this is a card built
## from the definition the engine remembered ([member
## CardInstance.prevention_source]), with no instance behind it, no id
## and nothing to click — it stands in the fan for the eye, and hovering
## its title band docks it in the sidebar like any card. The amount is
## on the CREATURE's face ([method MiniCard._refresh_shield]), where it
## can be seen.
func _shield_ghost(inst: CardInstance) -> MiniCard:
	return _ghost_card(_shield_ghost_data(inst), inst, "ShieldGhost")


## A GHOST CARD for [param inst]'s fan: [param data] drawn as a whole
## card with no instance behind it (id -1, the host's controller), named
## [param node_name] so the tests and the eye can tell a shield from a
## choice. Null for null data.
func _ghost_card(data: CardData, inst: CardInstance, node_name: String) -> MiniCard:
	if data == null:
		return null
	var ghost_inst := CardInstance.new(data, -1, inst.controller_id)
	var ghost := MiniCard.new(ghost_inst)
	ghost.name = node_name
	ghost.size = MiniCard.SIZE
	ghost.focus_mode = Control.FOCUS_NONE
	# A Button that never presses, like the deck builder's faces: the
	# board under the fan is what a click there means.
	ghost.disabled = true
	ghost.set_meta(GHOST_META, true)
	if EffectCards.is_effect(data):
		_dress_effect_card(ghost, ghost_inst)
	ghost.mouse_filter = Control.MOUSE_FILTER_PASS
	ghost.mouse_entered.connect(func() -> void:
		if _card_preview != null:
			_card_preview.hover_card(ghost_inst))   # a hover like any card's: it waits where a pause is chosen
	ghost.mouse_exited.connect(func() -> void:
		if _card_preview != null:
			_card_preview.hover_ended())
	return ghost


func _make_widget(inst: CardInstance, chain_item: StackItem = null) -> Control:
	var w := _make_card(inst, chain_item)
	if chain_item != null:
		w.tooltip_text = "%s\n%s" % [chain_item.description, w.tooltip_text]
	var result: Control = w
	if w.wants_rotation():
		# 1997 tapped rotation: the card keeps its exact dimensions and
		# simply turns 90°. A Container zeroes a child's rotation on every
		# sort (`fit_child_in_rect`), so the card turns INSIDE a plain
		# holder sized to the footprint the turn sweeps out. THE ANGLE,
		# the timing, the resume across rebuilds and the tween all belong
		# to the card — it is the thing that knows it is tapped. See
		# `MiniCard.turn_holder` and `MiniCard.tap_turn`, which the card
		# calls for itself when it reaches the tree.
		result = MiniCard.turn_holder(w)
	# EVERY ATTACHED CARD IS A WHOLE CARD BEHIND ITS HOST, offset right and
	# up by [constant AURA_PEEK] per attachment, so its title bar and its
	# right edge show and the host overlaps the rest. TWO CARDS STACKED —
	# which is what the original draws and what s30 draws.
	#
	# THIS USED TO BE A 16px `Button` GLUED ON TOP OF THE CARD, wearing a
	# StyleBoxFlat in the aura's darkened frame colour, and it read as a
	# grey label attached to a card rather than as a second card: the
	# owner's Savannah Lions shot, "Artifact Ward" in a flat band with a
	# hard seam under it. The comment here even claimed s30's -14px offset
	# while doing something else entirely. s30's real path
	# (`duel.go:3223-3242`) blits the aura's FULL card art at `fieldCardW`
	# behind the host and only falls back to a 14px name strip when the art
	# is missing — we had shipped the fallback as the design.
	#
	# Reading the peek: the attachment nearest the host is `attachments[0]`
	# and sits ONE step out, so a fresh aura lands on the outside of the
	# fan and nothing already on the card moves. s30 orders them the same
	# way (`slices.Backward`: last drawn first, `attachments[0]` last and
	# therefore on top of its neighbours).
	#
	# THE SHIELD GHOST stands at the OUTSIDE of the fan — the Healing Salve
	# behind whatever auras the creature wears — because it is the newest
	# and the briefest thing there: it goes at cleanup, and nothing already
	# on the card moves when it does. See _shield_ghost.
	#
	# THE CHOSEN-TYPE GHOST stands NEAREST the host, one step out, for the
	# opposite reason: the Jaguar's choice is made as it comes into play
	# and lasts as long as it does, so it is the oldest thing in the fan,
	# and an aura cast on the Jaguar later lands outside it, moving
	# nothing. See _chosen_ghost.
	var ghost := _shield_ghost(inst) if inst.zone == Mtg.Zone.BATTLEFIELD \
		else null
	var chosen := _chosen_ghost(inst) if inst.zone == Mtg.Zone.BATTLEFIELD \
		else null
	var changes := _fan_reminders(inst)
	if (not inst.attachments.is_empty() or ghost != null or chosen != null or not changes.is_empty()) \
			and inst.zone in [Mtg.Zone.BATTLEFIELD, Mtg.Zone.STACK]:
		var attached: Array[CardInstance] = []
		for id in inst.attachments:
			var aura := game.find_instance(id)
			if aura != null:
				attached.append(aura)
		if attached.is_empty() and ghost == null and chosen == null and changes.is_empty():
			return result
		var inner := 1 if chosen != null else 0
		var steps := float(attached.size() + inner + changes.size() + (1 if ghost != null else 0))
		var wrap := Control.new()
		# A TAPPED host is already inside its rotation holder, which is
		# WIDER and TALLER than a card and holds the turning card centred
		# in it — so the fan is anchored to the card's own visible corner,
		# not the holder's, and a tapped host's auras still sit one clean
		# band above the picture rather than 17px of empty holder above it.
		var base_size: Vector2 = result.custom_minimum_size if result != w \
			else MiniCard.SIZE
		var seen := Vector2(MiniCard.SIZE.y, MiniCard.SIZE.x) if result != w \
			else MiniCard.SIZE
		var corner := (base_size - seen) / 2.0
		# THE FAN RESERVES WIDTH BUT NOT HEIGHT, and that asymmetry is the
		# whole reason the row still reads:
		#
		#   * WIDTH is reserved, because the card to the right is at the
		#     same height and would be overlapped by the fan otherwise.
		#   * HEIGHT is NOT, because reserving it makes the line taller and
		#     `SHRINK_CENTER` then re-centres everything in it — which
		#     drops the enchanted host half the fan's height BELOW its
		#     neighbours (measured: 27px with three auras) and jolts the
		#     whole row upward the moment an aura resolves. The fan simply
		#     OVERFLOWS upward instead, which is what s30 does — its field
		#     cards sit on a fixed grid (`getFieldCardPos`) and the aura is
		#     drawn at `pos.Y - 14` over whatever is up there. Both creature
		#     rows are the LAST row of their board half, under an expanding
		#     spacer, so the overflow lands in empty board and inside the
		#     half's own `clip_contents`.
		#
		# So the host keeps EXACTLY the footprint it would have with no
		# aura at all: same row centre line, no jump when one attaches, and
		# a tap still pivots in place.
		# The width reserved is the FURTHEST ATTACHMENT's right edge, and an
		# attachment is a whole card wide (132) even behind a host that is
		# turned and therefore only 106 wide — measure the card, not the
		# host, or a tapped enchanted creature overhangs its neighbour.
		wrap.custom_minimum_size = Vector2(
			maxf(base_size.x, corner.x + MiniCard.SIZE.x + AURA_PEEK.x * steps),
			base_size.y)
		# Shrink, like the card itself (MiniCard._init) — the row holds
		# things taller than a card (a tapped card's holder, a five-card
		# pile) and the host must not be stretched by them.
		wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# The wrap reserves a strip to the right of the host that only the
		# fan's thin edges occupy, so it must not swallow clicks meant for
		# the board behind it.
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Furthest-out first: later children draw over earlier ones, so the
		# host — added last — overlaps every card behind it.
		if ghost != null:
			ghost.position = corner + Vector2(AURA_PEEK.x * steps, -AURA_PEEK.y * steps)
			wrap.add_child(ghost)
		# Persistent hacks sit outside the real attachments, oldest nearest
		# the host; the short-lived shield remains the outermost reminder.
		for j in range(changes.size() - 1, -1, -1):
			var out := float(inner + attached.size() + j + 1)
			var reminder := _ghost_card(changes[j], inst, _reminder_name(changes, j))
			reminder.position = corner + Vector2(AURA_PEEK.x * out, -AURA_PEEK.y * out)
			wrap.add_child(reminder)
		for j in range(attached.size() - 1, -1, -1):
			var out := float(j + 1 + inner)
			var back := _make_card(attached[j])
			# NOT SHRUNK, NOT SCALED: an attachment is a card, so it is
			# `MiniCard.SIZE` like every other card on the table and is
			# merely mostly hidden (tests/ui/test_card_dimensions.gd).
			back.size = MiniCard.SIZE
			back.position = corner \
				+ Vector2(AURA_PEEK.x * out, -AURA_PEEK.y * out)
			wrap.add_child(back)
		if chosen != null:
			chosen.position = corner + Vector2(AURA_PEEK.x, -AURA_PEEK.y)
			wrap.add_child(chosen)
		if result == w:
			w.size = MiniCard.SIZE
		wrap.add_child(result)
		_link_effect_cards(w, wrap)   # the keys walk up into the fan
		# ...and that is the whole of it: nothing inside a card carries a
		# z (`MiniCard._build_face`), so the host, added last, covers its
		# attachments' rings and names by child order alone — and a card
		# placed over the fan later covers the host the same way.
		return wrap
	return result


## Which of the small card's TARGETING states is this card in? The two
## states in `@CUECARD_SMALLCARD` that are about the PROMPT IN PROGRESS
## rather than about the card — "Can't target this" and "Is a target,
## can't target again" — and they can only be answered here, because
## `_pending_slots` / `_pending_groups` live in this screen.
func _target_state_for(inst: CardInstance) -> int:
	if mode != Mode.TARGETING or _pending_slot >= _pending_slots.size():
		return -1
	# A phased-out card is not "something you can't target" — it is not
	# there at all (CR 702.26b); the ghost already says so, a slash would
	# only be noise ([method _table_cards]).
	if inst.phased_out:
		return -1
	for chosen in _pending_groups[_pending_slot]:
		if not chosen.is_player and chosen.instance_id == inst.id:
			return MiniCard.State.TARGET_AGAIN
	# Only cards that could plausibly be aimed at get the refusal stamp —
	# stamping every land and every card in hand would be noise, not news.
	if inst.zone != Mtg.Zone.BATTLEFIELD:
		return -1
	var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
	if _aim_legal(spec, TargetRef.card(inst)):
		return -1
	return MiniCard.State.CANT_TARGET


## What state should this card's frame show right now?
##
## The COLOUR CODE is the manual's (p.128 — *"Mandatory effects are
## highlighted in orange, while optional effects are in yellow"*) and the
## COVERAGE is s30's (`duel.go:3302-3377`, nine border states). Where the
## two disagree they are reconciled in `MiniCard.Highlight`'s own comment:
## s30's orange means "there is something you can do here", the manual's
## means "you must", and the manual wins on meaning.
func _highlight_for(inst: CardInstance) -> int:
	# A 1997 potential draw lights (its name yellow in the hand window)
	# while its seat at this screen may take it now.
	if PotentialDrawCards.is_potential_draw(inst):
		return MiniCard.Highlight.OPTIONAL if mode == Mode.NORMAL and _is_human(inst.owner_id) \
			and game.potential_draw_refusal(inst.owner_id) == "" else MiniCard.Highlight.NONE
	# Nothing can be done to or with a phased-out permanent, in any mode
	# ([method _table_cards]).
	if inst.zone == Mtg.Zone.BATTLEFIELD and inst.phased_out:
		return MiniCard.Highlight.NONE
	match mode:
		Mode.TARGETING:
			# Highlight against the CURRENT slot's spec (the targeting
			# flow is slot-based since variable/divided targets landed).
			if _pending_slot < _pending_slots.size():
				var spec: TargetSpec = _pending_slots[_pending_slot]["spec"]
				for chosen in _pending_groups[_pending_slot]:
					if not chosen.is_player and chosen.instance_id == inst.id:
						return MiniCard.Highlight.TARGET_CHOSEN
				if _aim_legal(spec, TargetRef.card(inst)):
					return MiniCard.Highlight.TARGET_LEGAL
		Mode.ATTACKERS:
			if _band_candidate != -1 and inst.id != _band_candidate \
					and _band_partners(_band_candidate).has(inst.id):
				# "Band with which attacker?" — one of these.
				return MiniCard.Highlight.TARGET_LEGAL
			if _selected_attackers.has(inst.id):
				return MiniCard.Highlight.COMMITTED
			if _band_candidate != -1:
				# While the band question is up only its answers light:
				# the partners (yellow) and the attackers already chosen
				# (green). The rest of the table waits for the answer.
				return MiniCard.Highlight.NONE
			if inst.controller_id == game.active_player \
					and inst.is_creature() \
					and _attack_refusal(inst) == "":
				# ORANGE for a creature that MUST attack (manual p.128:
				# forced attackers are "highlighted, and you must add them
				# to the Combat window"). Juggernaut's printed keyword and
				# the one-turn compulsion both count.
				if inst.must_attack_this_turn \
						or inst.has_keyword(Mtg.Keyword.MUST_ATTACK):
					return MiniCard.Highlight.MANDATORY
				# ...and a creature the pencilled attack DRAGS IN (Pack 9 —
				# Magnetic Web's "if a creature with a magnet counter on it
				# attacks, all creatures with magnet counters on them attack
				# if able", CR 508.1d): orange while the plan sets it off.
				if _attack_companions().has(inst.id):
					return MiniCard.Highlight.MANDATORY
				return MiniCard.Highlight.OPTIONAL
		Mode.BLOCKERS:
			if _block_map.has(inst.id) or inst.id == _selected_blocker:
				return MiniCard.Highlight.COMMITTED
			if game.combat.attackers.has(inst.id):
				# An attacker that MUST be blocked (Lure) is the defender's
				# mandatory case.
				if inst.cur_must_be_blocked:
					return MiniCard.Highlight.MANDATORY
				# ...and one still short of the blockers it needs (pblock B1).
				if _is_short_of_blockers(inst.id):
					return MiniCard.Highlight.MANDATORY
				return MiniCard.Highlight.TARGET_LEGAL
			# A BLOCKER UNDER ORDERS (Pack 9 — Watchdog's and Invasion
			# Plans' "blocks each combat if able", Provoke's "blocks this
			# turn if able", CR 509.1c): orange while it has an attacker it
			# could block legally and for nothing — the manual's colour for
			# "you must" (p.128), the same the Lure's attacker wears.
			if _must_block_now(inst):
				return MiniCard.Highlight.MANDATORY
		Mode.DISCARD:
			if _discard_picks.has(inst.id):
				return MiniCard.Highlight.COMMITTED
			if inst.zone == Mtg.Zone.HAND and inst.owner_id == game.active_player:
				return MiniCard.Highlight.TARGET_LEGAL
		Mode.DAMAGE:
			if int(_damage_picks.get(inst.id, 0)) > 0:
				return MiniCard.Highlight.COMMITTED
			if _damage_candidates().has(inst.id):
				return MiniCard.Highlight.TARGET_LEGAL
		Mode.PAYING:
			# The mana the cast is waiting for is on these cards, and the
			# manual gives every "you may act on this" cue one word and one
			# colour (p.115/p.120/p.126) — so the sources light exactly as
			# an eligible attacker or a legal target does. A source marked
			# `Don't auto tap this card` still lights: *"the only way to
			# tap a locked land is manually, by clicking on it"*, and this
			# IS clicking on it.
			if inst.zone == Mtg.Zone.BATTLEFIELD \
					and inst.controller_id == _pending_pid \
					and _has_payment_mana(inst):
				return MiniCard.Highlight.OPTIONAL
		Mode.NORMAL:
			# Hand hint: yellow = the pool could pay for it right now.
			# A hint only — the engine remains the referee on timing etc.
			# PRIORITY is part of the hint: both play_land and cast_spell
			# refuse without it, so highlighting a card the player cannot
			# act on would be a lie (found in the 2026-08 code review).
			if inst.zone == Mtg.Zone.BATTLEFIELD:
				# THE CUE WE LACKED ENTIRELY: an ACTIONABLE PERMANENT.
				# s30 paints it (`duel.go:3302-3377`, block 2b) and the
				# 1998 guide's routine — "go from left to right and
				# evaluate each card on the board" (p.106) — needs it.
				return MiniCard.Highlight.OPTIONAL if _can_act_on(inst) \
					else MiniCard.Highlight.NONE
			if inst.zone != Mtg.Zone.HAND or game.priority_player != inst.owner_id:
				return MiniCard.Highlight.NONE
			if inst.is_land():
				# The land drop, mirroring MtgGame.play_land's conditions
				# (CR 305.1): your main phase, empty stack, drop unspent.
				if _land_drop_open(inst.owner_id):
					return MiniCard.Highlight.CASTABLE
			# could_afford, not can_afford: the engine's own answer folds
			# in cost modifiers (Gloom's tax, the Mana Matrix's discount),
			# restricted mana (Mishra's Workshop) and colour
			# substitutions, so the hint — and the yellow name riding on
			# it — cannot drift from what cast_spell accepts (2026-09
			# audit) — and since 2026-09-03 it prices against the mana the
			# seat could still TAP rather than only what is floating.
			#
			# That is what the word meant in 1997. `Duel.hlp`, topic
			# **Hands**: *"you must have enough MANA AVAILABLE… When all
			# the necessary conditions are met, a card in your hand is
			# useable, and therefore will be highlighted as such."* In a
			# game that auto-tapped for you, "available" is your untapped
			# lands. It is also what makes the owner's two asks of
			# 2026-09-03 coherent: the yellow name is the promise that
			# clicking it (Mode.PAYING) or double-clicking it (the
			# auto-cast) will work.
			#
			# ...AND THE CLOCK (Pack 8, 2026-10-03): the yellow name is
			# that promise only when the step admits the cast — the
			# engine's own [method MtgGame.cast_timing_refusal], which is
			# what the click asks first. Until flash every card a seat
			# held priority with was either an instant or plainly not
			# castable outside its main phase; a King Cheetah, an Armor
			# of Thorns or a creature under Winding Canyons is yellow in
			# the opponent's combat and the Grizzly Bears beside it is not.
			#
			# ...AND SOMETHING TO AIM AT (campaign w5-5). `Duel.hlp`'s *"all
			# the necessary conditions"* include a target: a Counterspell
			# over an empty chain, a Terror with no creature, an Aura with
			# nothing to enchant was lit, and its double-click tapped the
			# lands before finding nothing to aim at — mana that burns under
			# the 1997 rules. The same test the response windows make.
			elif game.cast_timing_refusal(inst.owner_id, inst) == "" \
					and _payable_now(inst.owner_id, inst) \
					and _has_something_to_aim_at(inst):
				return MiniCard.Highlight.OPTIONAL
	return MiniCard.Highlight.NONE


## THE CREATURES THE PENCILLED ATTACK DRAGS IN (Pack 9, CR 508.1d): the
## ids a predicate requirement adds to [member _selected_attackers] — the
## engine's own fixpoint, [method CombatDeclaration.predicate_companions]
## (Magnetic Web: one magnet creature attacking obliges every able other).
## Empty with no such requirement on the table. A networked seat reads the
## referee's rows instead (SgDuelView).
func _attack_companions() -> Array:
	if game == null or not game.awaiting_attackers or _selected_attackers.is_empty():
		return []
	return DECLARATION.predicate_companions(game, game.active_player, _selected_attackers)


## Is [param inst] a creature under a BLOCK REQUIREMENT
## ([method CombatDeclaration.must_block]: Watchdog, Invasion Plans,
## Provoke) that the declaration still owes a block — untapped, not
## pencilled in, and with an attacker it could block legally and without
## paying (CR 509.1c-d, [method CombatDeclaration.forced_block_targets],
## the engine's own test of the blocks pencilled so far)? A networked
## seat reads the referee's flags and block matrix (SgDuelView).
func _must_block_now(inst: CardInstance) -> bool:
	if game == null or inst == null or inst.zone != Mtg.Zone.BATTLEFIELD \
			or not inst.is_creature() or inst.tapped or inst.phased_out \
			or inst.controller_id == game.active_player or _block_map.has(inst.id):
		return false
	if not DECLARATION.must_block(inst):
		return false
	var pencilled := {}
	for id in _block_map:
		var against: Variant = _block_map[id]
		pencilled[id] = against if against is Array else [against]
	return not DECLARATION.forced_block_targets(game, inst.controller_id, inst,
		pencilled).is_empty()


## Has this permanent an ACTIVATED ability its controller could use right
## now? The "this has something you can do" cue.
##
## Deliberately narrower than s30's, which counts anything actionable:
## MANA abilities are excluded, because every untapped land has one and
## lighting the whole mana base up turns the cue into wallpaper — but for
## one that COSTS mana on a card that is no land (Apprentice Wizard, a
## Celestial Prism; issue #52). Ask the engine what a cost costs; never
## re-derive it here.
##
## THE ENGINE'S WHOLE VERDICT since the campaign (w5-10, w5-7):
## [method MtgGame.activation_refusal] — the mana from what is floating or
## untapped as before, and every cost that is not mana (Goblin Bombardment
## with no creature, Hand of Justice with no white creature to tap, a
## counter cost with no counter), a target to aim at, and WHO may activate
## it. So the seat holding priority sees an "any player may activate"
## ability on the OPPONENT'S permanent lit (Ifh-Bíff Efreet, Land's Edge,
## Clergy of the Holy Nimbus — those a human seat may reach), and its own
## Clergy, whose ability only an opponent may use, dark.
func _can_act_on(inst: CardInstance) -> bool:
	var seat := game.priority_player
	if seat < 0 or (inst.controller_id != seat and not _is_human(seat)):
		return false
	for index in inst.cur_activated_abilities.size():
		var ability: ActivatedAbility = inst.cur_activated_abilities[index]
		if not _may_activate(seat, inst, ability) or not _ability_open(seat, inst, ability):
			continue
		if _activation_refusal_now(seat, inst, index) == "":
			return true
	# ...AND A MANA ABILITY THAT COSTS MANA (GitHub issue #52: an Apprentice
	# Wizard beside two open Islands stayed dark): what it asks is a
	# decision like any other ability's, and one only now and then. A LAND's
	# is left out with the rest of the mana base.
	if inst.controller_id == seat and not inst.is_land():
		for index in inst.cur_mana_abilities.size():
			if inst.cur_mana_abilities[index].cost != null and _mana_ready(seat, inst, index):
				return true
	return false


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## Presentation adapters can wait for an acknowledgement and use the referee's
## legal candidates without replacing any of the card or combat gestures.
func _waiting_for_action() -> bool:
	return false


func _network_opponent() -> bool:
	return false


func _attack_refusal(inst: CardInstance) -> String:
	return CombatState.attack_illegality(game, inst, game.opponent_of(game.active_player))


func _block_refusal(blocker: CardInstance, attacker: CardInstance, defender: int) -> String:
	# The blocking-cost check (Hipparion's {1}, Awesome Presence's {3})
	# plans mana the way the seat at the screen can see it (rule 8): the
	# defender's own hand when the defender is deciding, which is every
	# legitimate call here — the viewer argument keeps this door on the
	# same convention as the network presentation and the AI tactics.
	return CombatState.block_illegality(game, blocker, attacker, defender, true, _viewing_seat())


## THE RESERVE STRIP'S ROW (2026-11-11, when the fifth button came): the
## [param k]-th button from the right, [constant STRIP_GAP] apart and
## [constant STRIP_GAP] from the column's inner edge, riding 4px under the
## large card. Five 38px faces left the strip's left end
## ([constant STRIP_LEFT_ROOM]) to a test duel's `Restart test` and a LAN
## table's connection badge, both at [constant STRIP_LABEL_FONT].
##
## SIX SHARE THE ROW (2026-12-15, when the sixth came — the effect cards'
## button): six 38px faces 4px apart reach 252px in from the right, which a
## strip with nothing at its left end holds as it is. Beside a left tenant
## ([method _strip_is_shared]) they would leave it 44px, so there the six
## close up into the very width the five had: [constant STRIP_TIGHT_FACE]
## wide and [constant STRIP_TIGHT_GAP] apart, the stone's side margins
## taken in to [constant STRIP_TIGHT_MARGIN] so a 24px glyph still stands
## whole on a 33px face (with the skin and without it).
const STRIP_GAP := 4.0
const STRIP_LEFT_ROOM := 82.0
const STRIP_LABEL_FONT := 12
const STRIP_TIGHT_FACE := 33.0
const STRIP_TIGHT_GAP := 2.0
const STRIP_TIGHT_MARGIN := 4.0
## The stone faces [method _tighten_strip_button] takes in.
const STRIP_BOXES: Array[StringName] = [&"normal", &"hover", &"pressed",
	&"hover_pressed", &"disabled"]


## Does something stand at the strip's left end — a test duel's `Restart
## test` here, a LAN table's connection badge in [SgDuelView]?
func _strip_is_shared() -> bool:
	return config != null and config.is_test()


## The pitch of the strip's buttons: `[face width, gap]`.
func _strip_pitch() -> Vector2:
	if _strip_is_shared():
		return Vector2(STRIP_TIGHT_FACE, STRIP_TIGHT_GAP)
	return Vector2(ArrangeButton.FACE.x, STRIP_GAP)


func _place_on_strip(btn: Control, k: int) -> void:
	var pitch := _strip_pitch()
	if _strip_is_shared():
		_tighten_strip_button(btn)
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -(pitch.x + pitch.y) * k
	btn.offset_right = btn.offset_left + pitch.x
	btn.offset_top = 4.0
	btn.offset_bottom = 4.0 + ArrangeButton.FACE.y
	_qol_reserve.add_child(btn)


## A strip button made [constant STRIP_TIGHT_FACE] wide: its own copies of
## the stone faces, the side margins taken in, so its glyph is not what
## keeps it wide.
func _tighten_strip_button(btn: Control) -> void:
	btn.custom_minimum_size.x = STRIP_TIGHT_FACE
	if not (btn is Button):
		return
	for state in STRIP_BOXES:
		var box := btn.get_theme_stylebox(state)
		if box == null:
			continue
		var narrow: StyleBox = box.duplicate()
		narrow.content_margin_left = STRIP_TIGHT_MARGIN
		narrow.content_margin_right = STRIP_TIGHT_MARGIN
		btn.add_theme_stylebox_override(state, narrow)


# ================================================================= UI build --
# The whole layout in code — see design doc §3 for the diagram this follows
# and §2 for why (skinnable later without scene surgery).

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# The original's ground is pure BLACK; every pane floats on top of it.
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# (Each board half tiles its OWN seat's terrain pattern — see
	# _board_half; no whole-screen backdrop needed.)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# ------------------------------------------------------------- sidebar --
	# The original's left column: BLACK ground, two floating pane blocks —
	# opponent's (life numeral at the top corner) and the player's
	# (life at the bottom corner) — and nothing else. No buttons, no
	# log, no turn text (complete reimplementation; QoL returns later).
	# Width measured off the owner's screenshots: the left column is 23.4%
	# of the screen — exactly CardPreview.SIZE.x, so the big card fills it
	# at 1:1 (its height then lands on the reference's 52% too).
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = CardPreview.SIZE.x
	sidebar.add_theme_constant_override("separation", 4)
	root.add_child(sidebar)

	sidebar.add_child(_player_panel(1, true))
	# The LARGE examined card lives HERE — the left bar, directly under
	# the opponent's block (the owner's screenshots: Island/Urza's
	# Avenger enlarged in the column). Docked: it persists after hover.
	# It rides as HIGH as the column allows, on the owner's instruction:
	# an earlier pass held it 40px lower to match the reference's y
	# 0.258, but ALL slack now belongs to the reserve below it.
	_preview_dock = Control.new()
	_preview_dock.custom_minimum_size = CardPreview.SIZE
	sidebar.add_child(_preview_dock)
	# Every spare pixel of the column collects HERE, between the card and
	# the player's block — the black strip reserved for the QoL controls
	# (fast-forward, cancel, log, settings) when they land.
	_qol_reserve = Control.new()
	_qol_reserve.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(_qol_reserve)
	# ARRANGE CARDS, the reserve's first tenant — the owner's placement:
	# *"this should have its own new icon under the large card on the
	# right"*. Right-aligned against the column's inner edge and hard up
	# under the card, so the rest of the strip stays free for the controls
	# that follow it.
	_restore_arranged()
	_arrange_button = ArrangeButton.create(_on_arrange_toggled)
	_place_on_strip(_arrange_button, 1)
	# EXPAND, GIVEN THE SAME DOOR. The toggle is the original's own
	# (`@MENU_FULLCARD` entry 1) but its only door was a right-click on the
	# Showcase's text area — a gesture nobody finds, which is why the
	# 2026-09-05 playtest reported long text clipping rather than a toggle
	# being off. The Deck Builder got a visible one beside its Sort button
	# the same day; this is that button, in the duel, under the large card
	# where the owner asked for it. Same key, same behaviour: two doors
	# onto one setting, never two features.
	_expand_button = ExpandButton.create(_on_expand_toggled)
	# BESIDE ARRANGE, NOT UNDER IT. Stacked, the second button landed at
	# y=634 with the mana pool's panel starting at ~640, so it was buried
	# (caught by screenshotting it, 2026-09-05). The reserve is a thin
	# strip between the card and the player's block; it has width to spare
	# and no height, so the QoL controls run ACROSS it.
	_place_on_strip(_expand_button, 2)
	# THE LOG, the strip's third tenant, running across it like the two
	# before it (§ THE DUEL LOG): the window's switch, beside Expand.
	_log_button = DuelLog.button(_on_log_button_toggled)
	_place_on_strip(_log_button, 3)
	# THE DUEL SCREEN'S OWN OPTIONS, the fourth tenant (the polish pass,
	# 2026-10-28). The owner: *"All new duel screen options should be only
	# accessible via a dedicated button under a large card in the duel
	# screen."* One button, one window ([DuelScreenOptions]), and no other
	# door anywhere.
	_screen_options_button = DuelScreenOptions.button(_open_screen_options)
	_place_on_strip(_screen_options_button, 4)
	# THE DON'T AUTO TAP MARKS, the fifth tenant (the owner, 2026-11-11):
	# *"Under big cards lets have another button to show or hide don't
	# autotap cards."* Pressed, every card a seat at the screen has marked
	# `Don't auto tap this card` wears the struck-through tap arrow
	# ([NoAutoTapMark]); the switch is kept between duels.
	_show_no_auto_tap = NoAutoTapMark.shown()
	_no_auto_tap_button = NoAutoTapMark.button(_on_no_auto_tap_toggled)
	_place_on_strip(_no_auto_tap_button, 5)
	# THE EFFECT CARDS, the sixth tenant (the owner, 2026-12-15): *"For the
	# effect cards lets also have a button for them in the layout under the
	# big card."* One state with `Show invisible effects` on the menus and
	# Ctrl+I ([EffectCards]); pressed while the effect cards are shown.
	_effect_cards_button = EffectCards.button(_on_effect_cards_toggled)
	_place_on_strip(_effect_cards_button, 6)
	# A TEST says so, and offers its restart, at the strip's left.
	if config != null and config.is_test():
		_build_test_strip()
	# Last child of the column, so the player's life numeral finishes
	# flush with the bottom edge of the screen.
	sidebar.add_child(_player_panel(0, false))

	# ---------------------------------------------------------- main board --
	# The playfield splits EXACTLY in half (the reference), each half
	# tiled with its seat's terrain pattern; the compact Done/message
	# popup floats at the seam.
	var board := VBoxContainer.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.add_theme_constant_override("separation", 0)
	root.add_child(board)

	var top_half := _board_half(1)
	board.add_child(top_half[0])
	var top_rows: SqueezeColumn = top_half[1]

	# Opponent rows read top-down: lands, other, creatures (creatures
	# nearest the battle line — design doc §3).
	# Piles size to content and hug the RIGHT; the creatures row is pushed
	# to the BOTTOM of the half by an expanding spacer — measured off the
	# owner's screenshot, where each player's creatures hug the far edge
	# of their own half (the opponent's just above the seam).
	#
	# [SqueezeRow], not [HFlowContainer]: a territory row is a reading
	# order and wrapping destroys it (§2.13). An overflowing row now
	# shrinks its pitch and the cards slide under one another, which is
	# what s30 does and what the original's own **Arrange Cards** verb
	# presupposes. And the rows sit in a [SqueezeColumn], not a VBox, for
	# the same reason turned on its side: three rows taller than the half
	# slide under one another instead of running out through the seam.
	# Each row stands one [constant ROW_Z_STEP] above the one before it,
	# so sliding under is drawing under.
	_field_rows[1] = {}
	for row in [Row.LANDS, Row.OTHER]:
		var c := SqueezeRow.new()
		c.align = SqueezeRow.Align.END
		c.z_index = row * ROW_Z_STEP
		top_rows.add_child(c)
		_field_rows[1][row] = c
	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_rows.add_child(top_spacer)
	var opp_creatures := SqueezeRow.new()
	opp_creatures.z_index = Row.CREATURES * ROW_Z_STEP
	top_rows.add_child(opp_creatures)
	_field_rows[1][Row.CREATURES] = opp_creatures
	top_rows.squeezed = [_field_rows[1][Row.LANDS], _field_rows[1][Row.OTHER],
		opp_creatures]

	# THE OPPONENT'S HAND WINDOW — the same StackHand as the player's own,
	# FLOATING over the board and dragged by its bar exactly as the
	# player's is, with a corner of its own in Settings
	# ("opp_hand_stack_pos"). While their hand is hidden it is the window's
	# TITLE BAR ONLY (manual p.114: *"Only the title bar of your opponent's
	# hand is visible; this is to keep you aware of how many cards are in
	# that hand."*); a revealed hand lists its cards under the bar the way
	# the player's own does.
	#
	# It used to be a static plate hung in a row of the opponent's half —
	# bottom-right, level with their creature row — and NAILED there:
	# *"the enemy hand stack should be movable also (in player vs ai or ai
	# vs ai) so it does not occlude anything"* (the owner, 2026-09-27). Its
	# default corner is where that row put it, so nothing moves until it
	# is dragged; and the half keeps the row's height for its cards. A
	# hotseat or a demo builds the two-seat window instead, which floats
	# and drags already.
	var seat_stacks := config.private_hotseat() or _spectator_hands()
	var opp_hand: StackHand = _make_hotseat_hand(1) if seat_stacks \
		else _make_opponent_hand()
	add_child(opp_hand)   # child of the SCREEN, not the board: it floats
	_hand_rows.append(opp_hand)

	# NO message row in the board — the halves meet directly; the
	# Done/message box floats as a POPUP over the seam (built after the
	# board so it draws on top; see below).

	var bottom_half := _board_half(0)
	board.add_child(bottom_half[0])
	var bottom_rows: SqueezeColumn = bottom_half[1]

	# BOTH halves read the same top-down order — measured off the owner's
	# screenshot: the player's artifact/land piles sit just BELOW the seam
	# (y 290-350 of 563) and their creatures LOWER (y 450-520). The board
	# is not mirrored; non-creatures lead, creatures follow.
	_field_rows[0] = {}
	for row in [Row.LANDS, Row.OTHER]:
		# Right-hugging piles, across the half's FULL width. They used to
		# squeeze for the floating hand window; they no longer do, because
		# the window moves and a row that yields to it slides every pile in
		# it every time the player drags it (§2.3b, §3.6).
		var c := SqueezeRow.new()
		c.align = SqueezeRow.Align.END
		c.z_index = row * ROW_Z_STEP
		bottom_rows.add_child(c)
		_field_rows[0][row] = c
	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_rows.add_child(bottom_spacer)
	var my_creatures := SqueezeRow.new()
	my_creatures.z_index = Row.CREATURES * ROW_Z_STEP
	bottom_rows.add_child(my_creatures)
	_field_rows[0][Row.CREATURES] = my_creatures
	bottom_rows.squeezed = [_field_rows[0][Row.LANDS], _field_rows[0][Row.OTHER],
		my_creatures]

	# The player's own hand: the fan (our default) or the ORIGINAL's
	# draggable stacked list window ("Hand display" in Options). The stack
	# floats over the board — the board keeps the reclaimed vertical space.
	if seat_stacks:
		var hand := _make_hotseat_hand(0)
		add_child(hand)
		_hand_rows.append(hand)
	elif Settings.hand_style() == "stack":
		var stack := StackHand.new()
		stack.position = Settings.hand_stack_pos()
		stack.set_deck_color(config.panel_colors[0])
		add_child(stack)   # child of the SCREEN, not the board: it floats
		# AND IT FLOATS FREELY: nothing on the board listens to it. It used
		# to drive the board's layout through `item_rect_changed`, which a
		# Control emits when it MOVES as well as when it resizes — see
		# `_reclamp_placements` for the regression that caused. (Where it
		# stands as the duel OPENS decides where the pile rows end, once:
		# [method _seat_hand_windows].)
		_hand_rows.append(stack)
	else:
		# THE FAN STANDS OVER THE WHOLE BOARD (campaign 2026-12-22, ffloat; the
		# owner: it may float over the opponent's half as it can upright). Its
		# home is still the last row of your half's column — a bare row there
		# keeps its height and width — and the fan itself stands on a floor
		# that is the board's last piece, exactly over that row: no half cuts
		# it off, so dragged by its grip it goes anywhere on the board
		# ([method FanHand.stand_over]), clear of the Situation Bar.
		var my_hand := FanHand.new()
		my_hand.stand_over(bottom_rows, board)
		my_hand.keep_clear = _fan_keeps_clear
		_hand_rows.append(my_hand)
	_arm_rows_beside_hands()   # the rows beside the hand windows, decided as the duel opens
	# Nothing re-lists a hand window while the computer thinks (the bug
	# campaign of 2026-12-16, hduel-3; [member StackHand.blocked]).
	for row in _hand_rows:
		if row is StackHand:
			(row as StackHand).blocked = thinking

	# The ORIGINAL's vertical phase bar (Winbk_Phase) between sidebar and
	# board — "the central control for the progress of the duel" (manual
	# p.116) — with the current phase highlighted, a red dot on every phase
	# the player has marked with a Stop, and both of its clicks live.
	# Skipped cleanly without the skin.
	var bar_texture := GameSkin.texture("phase_bar")
	if bar_texture != null:
		var bar_holder := Control.new()
		bar_holder.custom_minimum_size.x = 50
		root.add_child(bar_holder)
		_bar_holder = bar_holder
		# The original puts the phase strip BETWEEN sidebar and board
		# (s30: phaseX=250, board at 293) — not at the right edge.
		root.move_child(bar_holder, 1)
		# THE PHASE BAR — sixteen live icons, each with its 1997 cue card,
		# a left-click that RUNS to it and a right-click that opens the
		# @MENU_PHASEBAR mini-menu (game/duel/phase_bar.gd).
		_phase_bar = PhaseBar.new()
		_phase_bar.stops = stops
		_phase_bar.opponent_name = config.seat_name(1 - _human_seat())
		_phase_bar.slot_pressed.connect(_on_phase_bar_slot)
		_phase_bar.slot_context.connect(_on_phase_bar_context)
		bar_holder.add_child(_phase_bar)

		# THE COMBAT BAR, in the same column and hidden until an attack —
		# "the Combat Bar takes the place of the Phase Bar" (manual p.125).
		_combat_bar = CombatBar.new()
		_combat_bar.visible = false
		_combat_bar.stops = stops
		_combat_bar.slot_pressed.connect(_on_combat_bar_slot)
		_combat_bar.slot_context.connect(_on_combat_bar_context)
		bar_holder.add_child(_combat_bar)

		# THE WINDOW ICON, in the strip's blank CENTRE BAND. Winbk_Phase
		# runs the opponent's eight icons from y=2 and the player's from
		# y=431 of 760, so 330..431 is bare stone — the band the manual
		# means by "the window icon in the center area of the Phase Bar".
		# Winbk_Attackmin is 39x70 against a 41px column: it was drawn to
		# sit here.
		var min_icon := GameSkin.texture("attack_min")
		if min_icon != null:
			_window_icon = TextureButton.new()
			_window_icon.texture_normal = min_icon
			_window_icon.ignore_texture_size = true
			_window_icon.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			_window_icon.visible = false
			_window_icon.tooltip_text = "Minimized attack window"
			_window_icon.pressed.connect(_on_window_icon_pressed)
			bar_holder.add_child(_window_icon)

	# --------------------------------------------------- the combat window --
	# Opens as soon as the first creature joins the attack (manual p.126).
	# Added BEFORE the arrow layer so the red blocker→attacker arrows draw
	# over it — they run between its two lanes.
	_combat_window = CombatWindow.new()
	_combat_window.card_builder = _make_widget
	_combat_window.visible = false
	_combat_window.minimize_toggled.connect(_on_combat_minimized)
	# `@MENU_ATTACK` / `@MENU_MINIMIZEDATTACK` (§6.12).
	_combat_window.gui_input.connect(_on_attack_window_input)
	add_child(_combat_window)
	move_child(_combat_window, root.get_index() + 1)
	# Where the player last dragged it, if they ever did — after the add,
	# because clamping needs the viewport, and only then.
	_combat_window.restore_position()

	# ----------------------------------------------------------- arrows --
	# Blocker and spell-target arrows (s30 duel.go:3449-3554). s30's Draw()
	# puts them after drawBattlefield and BEFORE drawHandPanel, so they ride
	# over the board but under the hand window — move_child reproduces that
	# order here. The layer resolves its own positions from the MiniCard
	# widgets; the screen only feeds it state (see _update_arrows).
	# Sits directly ABOVE the Combat window, so the blocker arrows drawn
	# between its two lanes are not buried by the window's own ground.
	_arrows = TargetArrows.new()
	_arrows.board_root = self
	_arrows.player_anchors = _life_buttons
	_arrows.hand_anchors = [_hand_rows[1], _hand_rows[0]]
	# Above the Combat window (z 30) and its cards, below the hand window
	# (z 60): the red blocker→attacker arrows run BETWEEN the window's two
	# lanes, so they must not be buried by the window's own ground. (The
	# ladder: [constant ROW_Z_STEP].)
	_arrows.z_index = 35
	add_child(_arrows)
	move_child(_arrows, _combat_window.get_index() + 1)

	# --------------------------------------------------- the damage markers --
	# Manual p.119: *"a damage marker — a yellow 'card' on or near the
	# target of that damage"*. Above the arrows, because a marker is a
	# clickable object and an arrow drawn across it would look like part of
	# it; below the hand window (z 60) and the spell flight (z 70), which
	# are both in front of everything the table draws.
	_damage_markers = DamageMarkerLayer.new()
	_damage_markers.board_root = self
	_damage_markers.player_anchors = _life_buttons
	_damage_markers.marker_clicked.connect(_on_damage_marker_clicked)
	_damage_markers.z_index = 40
	add_child(_damage_markers)
	move_child(_damage_markers, _arrows.get_index() + 1)

	# THE EFFECT CARDS WITH NO PERMANENT UNDER THEM (`Show invisible
	# effects`), in their seat's territory: over the rows' cards, under the
	# Combat window (z 30) and the arrows.
	_effect_layer = EffectCardLayer.new()
	_effect_layer.make_card = _effect_loose_card
	_effect_layer.z_index = FREE_LAYER_Z
	add_child(_effect_layer)
	move_child(_effect_layer, _arrows.get_index())

	# THE SPELL FLIGHT (§2.4), above everything the board draws — a card
	# in the air is in front of the table it is crossing, including the
	# hand window it just left (z 60).
	_flight = SpellFlight.new()
	_flight.blocked = thinking   # hduel-3: no flight is built while the computer thinks
	_flight.board_root = self
	_flight.fallback = _graveyard_rect
	_flight.landed.connect(func(_id: int) -> void: _refresh())
	_flight.z_index = 70
	add_child(_flight)

	# ----------------------------------------------------------- popups --
	# The X question and the library picker build themselves on demand
	# (_open_x_dialog / _open_search_dialog) as OriginalDialogs. Only the
	# ability menu is long-lived, because it is the one popup that opens
	# AT THE POINTER rather than at the centre of the table — the
	# original's "mini-menu" (manual p.116).
	_ability_menu = PopupMenu.new()
	_ability_menu.id_pressed.connect(_on_ability_chosen)
	# Dressed in the same stone and the same voice as the dialogs.
	_ability_menu.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	_ability_menu.add_theme_color_override("font_color",
		OriginalDialog.CHOICE)
	_ability_menu.add_theme_color_override("font_hover_color",
		OriginalDialog.CHOICE_LIT)
	var menu_font := GameSkin.font("font_body")
	if menu_font != null:
		_ability_menu.add_theme_font_override("font", menu_font)
	_ability_menu.add_theme_font_size_override("font_size", 14)
	add_child(_ability_menu)
	ManaLines.wear_menu(_ability_menu)   # its rows draw the symbols (issue #48)

	# THE PHASE BAR'S OWN mini-menu (`@MENU_PHASEBAR`), in the same stone:
	# Run to / Mark / the two Help entries. Rebuilt on every open because
	# the Mark entry's tick depends on the icon it was opened over.
	_phase_menu = PopupMenu.new()
	_phase_menu.id_pressed.connect(_on_phase_menu_chosen)
	_phase_menu.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	_phase_menu.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_phase_menu.add_theme_color_override("font_hover_color",
		OriginalDialog.CHOICE_LIT)
	if menu_font != null:
		_phase_menu.add_theme_font_override("font", menu_font)
	_phase_menu.add_theme_font_size_override("font_size", 14)
	add_child(_phase_menu)

	# The floating spell chain (original: framed cards at the board's
	# left edge while spells wait — see _rebuild_stack).
	# The chain items float DIRECTLY on the battlefield (the reference has
	# no panel behind them — each item carries its own tan caption box),
	# just inside the board's left edge, above the seam.
	# A COLUMN DOWN TO THE SCREEN'S FOOT, no further (the bug campaign c12,
	# h4-2): [ChainColumn] slides the entries under one another once they
	# do not fit, and keeps them off the Situation Bar (given it below).
	_chain_box = ChainColumn.new()
	_chain_box.anchor_left = 0.0
	_chain_box.anchor_right = 0.0
	_chain_box.anchor_top = 0.0
	_chain_box.anchor_bottom = 1.0
	_chain_box.offset_left = CardPreview.SIZE.x + 62
	_chain_box.offset_right = _chain_box.offset_left + MiniCard.SIZE.x
	_chain_box.offset_top = 150
	_chain_box.offset_bottom = -ChainColumn.FOOT
	_chain_box.z_index = 80
	add_child(_chain_box)
	_build_chain_head()


	# THE SITUATION BAR (the original's own name for it — manual p.118,
	# docs/glossary-1997.md §1): Done + the Winbk_Telluser stone, floating
	# over the board seam at its left, reading
	# "Done | Fast Effects?...Discard Phase".
	# ONE RULED BOX, with the buttons INSIDE it at the left end. The
	# owner's playtest of 2026-09-03, over his own photograph of the 1997
	# bar: *"In the central message I am missing the lighter border, and
	# the correct button, and the blue-like text like in the photo."*
	#
	# What was here: Done and Cancel floating to the LEFT of a separate
	# ruled panel, so the border ran round the sentence only and the
	# buttons sat on bare board. The photograph has one box — stone,
	# ruled all the way round, with the button inside its left end and the
	# sentence beside it. `Duel.hlp`, topic **Situation Bar**, agrees:
	# *"AT THE RIGHTMOST END OF THIS BAR is a Done button, a Cancel
	# button, or both"* — the buttons are AT AN END OF THE BAR, i.e.
	# inside it. (Ours are at the left end, because the sentence grows to
	# the right and a control that moves is one you cannot aim at.)
	var msg_panel := PanelContainer.new()
	msg_panel.anchor_left = 0.0
	msg_panel.anchor_top = 0.5
	msg_panel.anchor_right = 0.0
	msg_panel.anchor_bottom = 0.5
	# Measured: the reference puts Done at x 0.31 of the screen — INSIDE
	# the board, just right of the phase strip (ours sat on top of it).
	msg_panel.offset_left = BAR_SEAT.x
	msg_panel.offset_top = BAR_SEAT.y
	msg_panel.z_index = BAR_Z
	# The bar's stone is RULED — Winbk_Telluser carries no frame of its
	# own (`OriginalDialog.PANELS`, "the ONE ground with no bevel of its
	# own"), so the era's own rule is painted onto the tile: 2px of pale
	# (207,209,209) along the top and left, 2px of slate along the bottom
	# and right, measured off `Winbk_Startduelbutton`
	# (`OriginalDialog._rule`). The stone between the rules tiles at its
	# native grain instead of being stretched to fit.
	msg_panel.add_theme_stylebox_override("panel", OriginalDialog.bar_style(5.0))
	var msg_row := HBoxContainer.new()
	msg_row.add_theme_constant_override("separation", 8)
	msg_panel.add_child(msg_row)
	_pass_button = _make_done_button()
	msg_row.add_child(_pass_button)
	# THE MISSING CANCEL (§6.11). `@DIALOGBUTTONS` (UIStrings.txt:172) and
	# `@BUTTONLABELS` (:178) both spell it `Cancel`, and `Duel.hlp` puts it
	# on this bar beside Done — *"a Done button, a Cancel button, or both,
	# depending on the situation"* — in that order. It appears only when
	# there is something to cancel (_can_cancel, applied in _refresh), which
	# is the help file's *"depending on the situation"* and the Manalink
	# `allow_cancel` bit spec's whole point. Until now the targeting prompt
	# said "(Cancel to abort)" and offered no control to click.
	_cancel_button = OriginalDialog.button("Cancel", Vector2(64, 26))
	_cancel_button.pressed.connect(_on_escape)
	_cancel_button.visible = false
	msg_row.add_child(_cancel_button)
	# THE SKIP (2026-09-08, [QoL]). The owner: *"you should have two
	# buttons: begin (takes you into declare attackers and combat
	# stages), if you click "skip", you just go into main phase 2
	# post-combat without even seeing the combat phases icons"*. Done is
	# the first of the two — it wears the word `Begin` while the offer
	# stands (_refresh) — and this is the second: the same art at the
	# same size, up only then. See [constant SKIP_OFFER].
	_skip_button = OriginalDialog.button("Skip", Vector2(64, 26))
	_skip_button.pressed.connect(_order_skip_combat)
	_skip_button.visible = false
	msg_row.add_child(_skip_button)
	# LARGE, PALE, with the hard one-pixel dark shadow and NOTHING ELSE —
	# the photograph's "Main phase (before combat): cast spells" in its
	# blue-grey. It used to carry `bold`, which weights the letters with a
	# hairline outline IN THEIR OWN COLOUR: at 16px that doubles the
	# coverage of every stroke and the pale blue-grey reads as flat white,
	# which is exactly the voice the owner said was wrong. The colour was
	# already right; the outline was hiding it.
	_prompt_label = OriginalDialog.label("", 16)
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.custom_minimum_size.x = PROMPT_MIN_WIDTH
	msg_row.add_child(_prompt_label)
	add_child(msg_panel)
	_situation_bar = msg_panel
	_table_notices = DuelTableNotices.new()   # campaign 2026-12-15: burns, coins, the bar under a window
	_table_notices.screen = self
	add_child(_table_notices)
	# ...and never past the screen's edge (0.50.65 bug campaign, k3-4).
	msg_row.minimum_size_changed.connect(_fit_prompt)
	resized.connect(_fit_prompt)
	resized.connect(_fit_duel_log)   # gap review 2026-11-10, r3-5
	# The chain's entries keep off the bar, wherever its sentence takes it
	# (the bug campaign c12, h4-2).
	_chain_box.keep_clear = msg_panel
	msg_panel.item_rect_changed.connect(_chain_box.queue_sort)
	msg_panel.visibility_changed.connect(_chain_box.queue_sort)
	# A refusal is red and TEMPORARY (§3.10): this one-shot puts the bar
	# back in its own voice when the flash runs out, so the red line is not
	# left standing by a duel in which nothing else happens to move.
	_flash_timer = Timer.new()
	_flash_timer.one_shot = true
	_flash_timer.timeout.connect(_on_flash_expired)
	add_child(_flash_timer)

	# The enlarged card, DOCKED large in the sidebar middle (the owner's
	# screenshots) — every hover renders here and the last card PERSISTS.
	_card_preview = CardPreview.new()
	_card_preview.docked = true
	_card_preview.hover_pause_ms = DuelScreenOptions.hover_pause_ms()   # `Showcase on hover:`
	_card_preview.blocked = thinking   # hduel-3: its wait shows nothing while the computer thinks
	_preview_dock.add_child(_card_preview)
	# Nothing examined yet: the slot holds a face-down card back rather
	# than a black hole (the owner's note) — the first hover replaces it.
	_card_preview.show_back()
	# `@MENU_FULLCARD` (§6.12) and the `Expand` toggle it carries, restored
	# from the setting the 1997 executable calls `ExpandTextBoxOnBigCard`.
	_card_preview.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_preview.gui_input.connect(_on_showcase_input)
	_card_preview.set_text_expanded(
		CardPreview.expand_wanted())
	_fullscreen_card = FullscreenCard.new()
	_fullscreen_card.pause_passes = true   # the pause key reaches the pause menu (b6-2)
	add_child(_fullscreen_card)
	_fullscreen_card.watch(_card_preview, func() -> bool:
		return not _toss_active and not _modal_open() and not _dialogs_open() \
			and not result_window_up())
	# Local AI/automatic passing wait while reading. Online play inherits
	# only the viewing/input guard; its remote referee keeps running.
	_fullscreen_card.closed.connect(func() -> void: _refresh.call_deferred())
	for row in _hand_rows:
		if row is StackHand:
			row.preview = _card_preview
	# `@MENU_HAND` (§6.12) on both hand windows. The 1997 table has one
	# entry and it is `Help...`, so the whole menu is grey — it is here so
	# the gesture answers rather than falling through to the territory
	# underneath, which would open a menu about the wrong thing.
	for row in _hand_rows:
		if row != null:
			row.gui_input.connect(_on_hand_input)

	# THE TERRITORY MENU (`@MENU_TERRITORY`, §6.3), in the same stone as the
	# other two. Rebuilt on every open because which entries are live
	# depends on the seat the right-click landed in — *"Depending on the
	# situation, one or more of these options is available."*
	_territory_menu = PopupMenu.new()
	_territory_menu.id_pressed.connect(_on_territory_menu_chosen)
	_territory_menu.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	_territory_menu.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_territory_menu.add_theme_color_override("font_hover_color",
		OriginalDialog.CHOICE_LIT)
	if menu_font != null:
		_territory_menu.add_theme_font_override("font", menu_font)
	_territory_menu.add_theme_font_size_override("font_size", 14)
	add_child(_territory_menu)

	# The rest of the `@MENU_*` family (§6.12, [CardMenu]) — same stone,
	# same voice, one menu per table.
	_card_menu = _dress_menu(_on_card_menu_chosen, menu_font)
	_library_menu = _dress_menu(_on_library_menu_chosen, menu_font)
	_hand_menu = _dress_menu(_on_hand_menu_chosen, menu_font)   # f-minihelp
	_mana_menu = _dress_menu(_on_mana_menu_chosen, menu_font)   # f-minihelp
	_full_card_menu = _dress_menu(_on_full_card_menu_chosen, menu_font)
	_attack_menu = _dress_menu(_on_attack_menu_chosen, menu_font)
	_hand_action_menu = _dress_menu(_on_hand_action_chosen, menu_font)
	_grave_menu = _dress_menu(_on_graveyard_menu_chosen, menu_font)   # f-minihelp
	_chain_menu = _dress_menu(_on_chain_menu_chosen, menu_font)   # f-minihelp

	# THE LIFE REGISTER'S mini-menu (`@MENU_LIFE` / `@MENU_FACE`, §6.5),
	# same stone again. Rebuilt on every open because its third entry is
	# whichever way the panel is facing at that moment.
	_life_menu = PopupMenu.new()
	_life_menu.id_pressed.connect(_on_life_menu_chosen)
	_life_menu.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	_life_menu.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_life_menu.add_theme_color_override("font_hover_color",
		OriginalDialog.CHOICE_LIT)
	if menu_font != null:
		_life_menu.add_theme_font_override("font", menu_font)
	_life_menu.add_theme_font_size_override("font_size", 14)
	add_child(_life_menu)
	# A right-click anywhere in a territory that is not on a card opens it.
	# The row containers PASS so the empty air between piles falls through
	# to the half's own VBox, which is the control that spans the territory;
	# a MiniCard is MOUSE_FILTER_STOP and keeps its own right-clicks, which
	# is right — a card has its own mini-menu (`@MENU_SMALLCARD`, §6.12).
	for pid in 2:
		for row in _field_rows[pid]:
			_field_rows[pid][row].mouse_filter = Control.MOUSE_FILTER_PASS
		var rows: Control = _half_rows[pid]
		if rows != null:
			rows.mouse_filter = Control.MOUSE_FILTER_STOP
			rows.gui_input.connect(_on_territory_input.bind(pid))

	# ONE NODE FOR THE WHOLE SOUND LAYER (§3.8, 2026-09-02). This used to
	# be two bare `AudioStreamPlayer`s with `Settings` volumes copied onto
	# them: one voice for every effect in the duel, so a tap during a
	# damage sound cut it off, and a volume that could not be changed
	# without restarting the duel. [DuelAudio] pools its voices and
	# [GameAudio] owns the volume, on a bus.
	_audio = DuelAudio.new()
	add_child(_audio)

	# THE UI SCALE (the polish pass): the chrome built above wears it, and
	# every dialog opened from here on as it arrives.
	child_entered_tree.connect(_on_child_entered_for_scale)
	_situation_bar.resized.connect(_pivot_situation_bar)
	_situation_bar.resized.connect(_fan_stands_again)   # a moved fan keeps clear of the bar
	_apply_ui_scale()

	# (The body face — our Spectral for every player since 2026-10-15,
	# in place of MPlantin, the card face of the era — is applied by
	# OriginalDialog.label, the one place the bar's voice and every
	# dialog's reading surface are defined.)




## How far down the territory ground is taken so the cards on it read.
## The 1997 art is a full-strength picture and our cards are drawn with
## more contrast than the original's, so the table is dimmed rather than
## the cards brightened.
const GROUND_DIM := Color(0.55, 0.55, 0.55)


## One half of the playfield: the seat's territory ground with the row
## column on top. Both halves get equal stretch, so the board splits
## EXACTLY in half at the message seam (the reference layout).
func _board_half(pid: int) -> Array:
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_stretch_ratio = 1.0
	holder.clip_contents = true
	holder.add_child(_ground_node(pid))
	# Inset the rows so cards never sit flush against the half's edges
	# (the reference leaves a clear margin all round).
	# A [SqueezeColumn], not a VBox: the half is a fixed height and a VBox
	# whose rows want more simply GROWS past it, straight through the
	# `clip_contents` above (the owner's cards *"outside the playfield"*,
	# 2026-09-07). The column slides the rows under one another instead.
	var rows := SqueezeColumn.new()
	rows.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows.offset_left = BOARD_INSET
	rows.offset_right = -BOARD_INSET
	rows.offset_top = BOARD_INSET_V
	rows.offset_bottom = -BOARD_INSET_V
	holder.add_child(rows)
	_half_rows[pid] = rows
	# THE FREE LAYER, over the rows: the cards the player has moved by hand
	# (§2.3b). Mouse-transparent itself — only its children take clicks —
	# and the WHOLE half, not inset like the rows: a card the player moves
	# may touch the table's edge (`_placement_bounds`). One row step above
	# the creatures, so a placed card lies over every row's cards.
	var free := Control.new()
	free.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	free.mouse_filter = Control.MOUSE_FILTER_IGNORE
	free.z_index = FREE_LAYER_Z
	holder.add_child(free)
	_free_layers[pid] = free
	# The half only knows its own rect after the first layout pass, and the
	# reservation is measured against that rect — so recompute whenever it
	# changes (boot, window resize, stretch mode).
	# A HALF THAT CHANGES SIZE MOVES THE BOUNDARY (§2.3b). A placement is
	# kept for the whole duel in this half's own coordinates, so a card
	# parked at the right edge of a 1920-wide window is 320px outside a
	# 1280-wide one — and `clip_contents` above means outside is INVISIBLE.
	# THE HALF'S OWN RECT IS THE ONLY THING THAT MAY FIRE THIS: a re-clamp
	# is a correction for a card that would otherwise be off-screen, never
	# a tidy-up, so nothing else gets to move a placement (§2.3b).
	holder.resized.connect(_reclamp_placements)
	# ...and the hand windows are seated, and the rows beside them decided,
	# against the half's real rectangle ([method _seat_hand_windows]).
	holder.resized.connect(_seat_hand_windows)
	return [holder, rows]


# --- the hand window's home, and the rows beside it (2026-12-15) ---
## Clear columns between the hand window at its home and the screen's
## right edge, and between a territory's last pile and the window.
const HAND_HOME_GAP := 6.0
## How far under the seam the home's title bar stands.
const HAND_HOME_DROP := 12.0
## A hand window whose right side is within this of the screen's right
## edge stands "against the edge".
const HAND_EDGE_REACH := 16.0

## Per half ([pid]): how far before the screen's right edge its land and
## artifact rows end. -1 until the board has a rectangle; 0 the rows run
## to the half's own end, more the band a hand window took.
var _rows_band: Array[float] = [-1.0, -1.0]
## The bands are DECIDED: set on the first frame after the screen was
## built ([method _decide_rows_beside_hands]). Until then every pass of
## the opening layout measures again (the first passes see rectangles that
## are not final yet); after it nothing changes them for the duel.
var _rows_decided := false


## WHERE THE PLAYER'S HAND WINDOW STANDS UNTIL IT IS DRAGGED: against the
## right edge of the screen, its title bar just under the seam (the
## owner's pick of 2026-12-15, "rows end beside the hand, always"). Until
## then it opened at (1062, 412) on 1280 x 800 — near s30's 860, 430 on
## 1024 x 768 — where it lay over more than half of the land column, and
## hid the land a click had just tapped. 1997 opened its own at 80% across
## and 60% down (`Magic.exe` 0x494B73) and never remembered a move; ours
## keeps a dragged place ([method StackHand._remember_position]).
func hand_home() -> Vector2:
	if upright_on() and _half_rows[0] != null:
		# Upright: against the right edge, its title bar just under the
		# seam, which is the top of your territory ([UprightTable]).
		var mine := (_half_rows[0] as Control).get_parent() as Control
		var screen_w := size.x if size.x > 0.0 else get_viewport_rect().size.x
		return Vector2(maxf(screen_w - StackHand.WIDTH - HAND_HOME_GAP, 0.0),
			mine.position.y + HAND_HOME_DROP)
	return hand_home_on(size if size.x > 0.0 else get_viewport_rect().size)


## [method hand_home] on a screen of [param screen] logical pixels: (1120,
## 412) on 1280 x 800. Pure.
static func hand_home_on(screen: Vector2) -> Vector2:
	return Vector2(maxf(screen.x - StackHand.WIDTH - HAND_HOME_GAP, 0.0),
		roundf(screen.y * 0.5) + HAND_HOME_DROP)


## SEAT THE HAND WINDOWS AND END THE PILE ROWS BESIDE THEM. Run when a
## half of the board is given its rectangle: as the duel opens, and when
## the screen changes size. Never by a window's move.
##
## The player's own window, never dragged (nothing stored under its key),
## stands at [method hand_home]; a dragged one stays where it was left.
##
## THE RULE FOR THE ROWS, decided once per half as the duel opens (on the
## first frame after the screen is built, [member _rows_decided]): where a
## hand window then stands against the screen's right edge over a
## territory, that territory's land and artifact rows end at the window's
## left side ([member SqueezeRow.end_before]) instead of running under it;
## anywhere else the rows run to the half's own end, as they did before.
## So the home window (and a hotseat seat's, which the screen stands at
## the right edge too) has the piles beside it; a window the player keeps
## in the middle of the table has not.
##
## DRAGGING THE WINDOW DURING A DUEL MOVES NO CARD (the ruling of
## 2026-09-04: *"When I move my hand stack, also other cards move on the
## table. They shouldn't."*). The band is kept for the whole duel wherever
## the window goes, measured from the screen's right edge; the next duel
## decides afresh from where the window then stands. The area a moved card
## may be dropped in ([method _placement_bounds]) is not narrowed.
func _seat_hand_windows() -> void:
	if size.x <= 0.0 or _hand_rows.size() < 2:
		return
	var own := _hand_rows[1] as StackHand
	if own != null and not (own is HotseatHand) and not own.pinned \
			and not Settings.has_value(own.settings_key):
		own.position = hand_home()
	var right := get_global_rect().end.x
	for pid in 2:
		if not _field_rows.has(pid) or _half_rows[pid] == null:
			continue
		if not _rows_decided or _rows_band[pid] < 0.0:
			_rows_band[pid] = _band_beside_hand(pid, right)
		var before := right - _rows_band[pid] if _rows_band[pid] > 0.0 else INF
		for row_id in [Row.LANDS, Row.OTHER]:
			var row := _field_rows[pid].get(row_id) as SqueezeRow
			if row != null:
				row.end_before = before
	_keep_lands_under_the_bar()


## The Situation Bar's height with one line of words at 100%: its Done
## button (or the line of words, if taller) inside the bar's own frame.
## Measured, not a number: 42 with the 1997 skin, 45 without it (a
## skinless button is three rows taller).
func _bar_line_height() -> float:
	if _situation_bar == null or _pass_button == null:
		return 0.0
	var inner := _pass_button.get_combined_minimum_size().y
	if _prompt_label != null:
		inner = maxf(inner, float(_prompt_label.get_line_height()))
	var frame := _situation_bar.get_theme_stylebox("panel")
	return inner + (frame.get_minimum_size().y if frame != null else 0.0)


## THE PLAYER'S LAND PILES START UNDER THE SITUATION BAR'S FOOT. The bar
## sits on the seam and its foot lies over the top of the half below: 24
## rows at 100%, and — it grows down from its top edge ([method
## _pivot_situation_bar]) — 45 at 150%, across two thirds of the board.
## The land row begins 6 rows under the seam, so a full pile's first name
## band (two bands at 150%) lay under the bar wherever its sentence
## reached the pile; a land whose band is hidden cannot be clicked. While
## the piles stood under the hand window at the far edge the bar seldom
## reached one; beside the window ([method _seat_hand_windows]) it does —
## at a hotseat table, whose sentence names the seat, in every duel. So
## the land row's piles keep clear of the bar's one-line foot
## ([member SqueezeRow.top_inset], from [method _bar_line_height]): 20
## rows at 100% and 41 at 150% with the 1997 skin. Only a
## pile tall enough to reach the row's top moves; a short one, centred in
## the row, is under the foot already.
## Set as the duel opens and when the scale is changed in Duel Screen
## Options — never by the bar's sentence, which changes all the time.
func _keep_lands_under_the_bar() -> void:
	if not _field_rows.has(0) or size.y <= 0.0:
		return
	var row := _field_rows[0].get(Row.LANDS) as SqueezeRow
	if row == null:
		return
	var s := DuelScreenOptions.ui_scale()
	var inset := 0.0
	if _situation_bar != null and not upright_on():   # upright the bar is at the foot
		var foot := _situation_bar.global_position.y + _bar_line_height() * s
		inset = maxf(roundf(foot + 2.0 - row.global_position.y), 0.0)
	row.top_inset = inset
	_fan_stands_again()   # the bar's foot is where a moved fan may begin under it


## WHAT A MOVED FAN KEEPS CLEAR OF (campaign 2026-12-22, ffloat): the
## Situation Bar, in canvas units. The fan may stand anywhere on the board,
## but the bar is built after the board and takes the mouse over whatever is
## under it: a grip under it could not be taken again, and a click on a card
## drawn over its Done would pass. So the whole fan stays clear of the bar
## ([method FanHand._stand_in]) — the bar ON ITS SEAT ([constant BAR_SEAT];
## it leaves it only to stand over a pile opened for a target, when the pile
## covers the table anyway), as wide as its sentence makes it now, from its
## top edge down to the foot the land row keeps clear of ([method
## _keep_lands_under_the_bar]: one line of words; a longer sentence lies
## over the fan's top as it did while the fan stayed on your half). Upright
## the bar is at the screen's foot and the fan goes anywhere, as it did.
func _fan_keeps_clear() -> Rect2:
	if _situation_bar == null or upright_on() or size.y <= 0.0:
		return Rect2()
	var to_canvas := get_global_transform_with_canvas()
	var at := to_canvas * Vector2(bar_seat().x, size.y * _situation_bar.anchor_top + BAR_SEAT.y)
	var s := _situation_bar.scale
	var wide := maxf(_situation_bar.size.x, _situation_bar.get_combined_minimum_size().x) * s.x
	var foot := at.y + _bar_line_height() * s.y + 2.0
	var lands := _field_rows[0].get(Row.LANDS) as SqueezeRow if _field_rows.has(0) else null
	if lands != null and lands.top_inset > 0.0 and lands.is_visible_in_tree():
		foot = lands.get_global_transform_with_canvas().origin.y + lands.top_inset
	return Rect2(at, Vector2(wide, maxf(foot - at.y, 0.0)))


## The bar changed (a longer sentence, another scale): a moved fan takes its
## stand again, clear of it. Drawn, never written to its remembered place.
func _fan_stands_again() -> void:
	if _hand_rows.size() > 1 and _hand_rows[1] is FanHand:
		(_hand_rows[1] as FanHand).stand_again()


## The duel has opened and the table has been laid out: measure once
## more and keep the answer for the duel. Armed by [method _build_ui].
func _decide_rows_beside_hands() -> void:
	_seat_hand_windows()
	_rows_decided = true


func _arm_rows_beside_hands() -> void:
	if is_inside_tree():
		get_tree().process_frame.connect(_decide_rows_beside_hands, CONNECT_ONE_SHOT)
	else:
		tree_entered.connect(_arm_rows_beside_hands, CONNECT_ONE_SHOT)


## The band half [param pid]'s rows leave free for the hand window that
## stands over it against the screen's right edge ([param right], a
## global x): from the window's left side, less a gap, to that edge. 0
## when no window stands so.
func _band_beside_hand(pid: int, right: float) -> float:
	var half := (_half_rows[pid] as Control).get_parent() as Control
	if half == null or half.size.y <= 0.0:
		return 0.0
	for window in _hand_rows:
		var stack := window as StackHand
		if stack == null or stack.pinned:
			continue
		var wide := StackHand.WIDTH
		if stack is HotseatHand:
			# A seat's window is placed by its first clamp: place it now.
			(stack as HotseatHand)._clamp_on_screen()
			wide = (stack as HotseatHand)._full_width()
		var box := Rect2(stack.global_position,
			Vector2(wide, maxf(stack.size.y, StackHand.TITLE_HEIGHT)))
		if box.end.x >= right - HAND_EDGE_REACH and box.intersects(half.get_global_rect()):
			return right - (box.position.x - HAND_HOME_GAP)
	return 0.0
# --- end the hand window's home (2026-12-15) ---


## `[QoL]` THE LARGE CARD AND ITS COLUMN ([CardView], issue #32). At one
## size the column is 300 wide and the card fills it at 1:1, as the
## reference has it. Dynamic, the card takes the height the column has to
## spare above your block — the strip of buttons under it keeps its own —
## and the column widens with it, at most [constant CardView.DUEL_SHARE] of
## the screen, the table beside it narrower by as much.
func _fit_card_view() -> void:
	if _preview_dock == null or upright_on() or not CardView.dynamic():
		return
	var column := _preview_dock.get_parent() as Control
	if column == null:
		return
	var others := column.get_combined_minimum_size().y - _preview_dock.custom_minimum_size.y
	_size_card_view(CardView.grown(1.0, Vector2(size.x * CardView.DUEL_SHARE,
		size.y - others - ArrangeButton.FACE.y - 8.0)))


func _size_card_view(factor: float) -> void:
	if _preview_dock == null or _card_preview == null \
			or is_equal_approx(_card_preview.scale.x, factor):
		return
	_card_preview.scale = Vector2(factor, factor)
	_preview_dock.custom_minimum_size = CardPreview.SIZE * factor
	var column := _preview_dock.get_parent() as Control
	if column != null:
		column.custom_minimum_size.x = CardPreview.SIZE.x * factor
	if _chain_box != null:
		_chain_box.offset_left = CardPreview.SIZE.x * factor + 62
		_chain_box.offset_right = _chain_box.offset_left + MiniCard.SIZE.x
	if _situation_bar != null:
		_layer_graveyard()   # the bar to its seat, or over an open pile
	_fan_stands_again()


## One player's sidebar block, per the reference: the huge life numeral
## at the panel's EXTREME corner (a Button — it IS the "any target"
## click target), the deck/graveyard piles toward the middle, the
## mana-pool column beside. [param life_first] mirrors the block
## (opponent: life on top; player: life at the bottom corner).
func _player_panel(pid: int, life_first := true) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var life := Button.new()
	life.custom_minimum_size = Vector2(96, 76)
	life.add_theme_font_size_override("font_size", 44)
	life.add_theme_color_override("font_color", Color(0.95, 0.85, 0.20))
	life.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.35))
	life.pressed.connect(_on_life_clicked.bind(pid))
	# `Duel.hlp`, topic Duelist's Face: the panel is turned over from its
	# own mini-menu, which a right-click opens (§6.5).
	life.gui_input.connect(_on_life_input.bind(pid))
	_life_buttons.resize(2)
	_life_buttons[pid] = life
	life.resized.connect(_fit_life_panel.bind(pid))
	_dress_life_panel(pid, false)
	# The pile-side space belongs to the deck name. A challenge identifies
	# its own pilot in the life panel instead, without adding a sidebar row.
	var unfair := config.is_ai(pid) and config.unfair[pid]
	if unfair:
		var badge := PanelContainer.new()
		badge.name = "UnfairNotice"
		badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -60
		badge.offset_top = -22
		badge.offset_right = -4
		badge.offset_bottom = -4
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		badge.tooltip_text = "Unfair — this opponent sees the other player's current hand.\n" \
			+ UnfairPlayer.DESCRIPTION
		var backing := StyleBoxFlat.new()
		backing.bg_color = Color(0.05, 0.04, 0.03, 0.9)
		backing.set_corner_radius_all(2)
		backing.content_margin_left = 4
		backing.content_margin_right = 4
		badge.add_theme_stylebox_override("panel", backing)
		var caption := Label.new()
		caption.text = "Unfair"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 12)
		caption.add_theme_color_override("font_color", Color("efb66b"))
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(caption)
		life.add_child(badge)

	# POISON: ten counters lose the game (CR 704.5c), and the duel had no
	# clock for it at all — a game lost to Marsh Viper simply ended
	# (2026-09 audit). Rides the life panel's bottom corner, in venom
	# green, and stays hidden while the count is zero.
	var poison := Label.new()
	poison.add_theme_font_size_override("font_size", 15)
	poison.add_theme_color_override("font_color", Color(0.42, 0.85, 0.30))
	poison.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	poison.add_theme_constant_override("shadow_offset_x", 1)
	poison.add_theme_constant_override("shadow_offset_y", 1)
	poison.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	poison.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	poison.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poison.set_anchors_preset(Control.PRESET_FULL_RECT)
	poison.offset_right = -5
	poison.offset_bottom = -3
	if unfair:
		# Keep both statuses readable, including when the face is flipped.
		poison.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		poison.anchor_right = 0.5
		poison.offset_left = 5
	poison.visible = false
	life.add_child(poison)
	_poison_labels.resize(2)
	_poison_labels[pid] = poison
	# THE COUNTERS THEMSELVES (the polish pass, 2026-10-28): 1997 painted
	# one `Poison.pic` per counter on the life window before the number;
	# ours is P5's own drawing on the same grid ([PoisonCounters]). The
	# register's FIRST child, so the clock and every badge stand over it.
	var marks := PoisonCounters.new()
	life.add_child(marks)
	life.move_child(marks, 0)
	_poison_marks.resize(2)
	_poison_marks[pid] = marks

	# Library as a PHYSICAL stack of card backs with the count on its top
	# card, beside the graveyard panel (the original's [deck] [graveyard]
	# pair). The stack itself is drawn by [method _dress_deck_stack] and
	# REDRAWN as the library empties; see [constant LIBRARY_STEPS].
	var piles_row := HBoxContainer.new()
	piles_row.add_theme_constant_override("separation", PILES_SEPARATION)
	var deck_stack := Control.new()
	deck_stack.custom_minimum_size = DECK_STACK
	# SHRINK_CENTER, not the container's default FILL: the row is as tall
	# as the portrait block beside it, and a pile stretched to that height
	# draws its art letterboxed inside a taller box — which would leave
	# every count floating BELOW the plate it counts.
	deck_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_deck_stacks.resize(2)
	_deck_stacks[pid] = deck_stack
	_deck_sheets.resize(2)
	_deck_sheets[pid] = -1
	# The TOP card back never moves — the stack grows and shrinks BEHIND
	# it, up and to the left — so the count can simply take the box's own
	# bottom-right corner and be right at every thickness.
	_lib_labels.resize(2)
	_lib_labels[pid] = _pile_count_label(deck_stack)
	# `@MENU_LIBRARY` (§6.12): *"you can right-click on a library to find
	# out the exact number of cards left in it."*
	deck_stack.mouse_filter = Control.MOUSE_FILTER_STOP
	deck_stack.gui_input.connect(
		func(event: InputEvent) -> void: _on_pile_input(event, pid))
	piles_row.add_child(deck_stack)
	# The graveyard shows its TOP CARD when it has one, and the original's
	# empty-grave art otherwise (the reference: a card face in a full
	# graveyard, the red skull plate in an empty one).
	#
	# THE PLATE IS BUILT WITH OR WITHOUT THE SKIN (2026-10-03). It used to
	# be built only inside `if grave_texture != null:` — and with it the
	# one click that opens the graveyard view — so a table drawn without
	# the imported 1997 art (every fresh clone, every CI runner) had a bare
	# count at the end of the row and nothing to click: Raise Dead aimed
	# at nothing, graveyard abilities and play-from-exile were out of
	# reach and the exile count was never drawn. Without the art the plate
	# is a flat stand-in ([method _bare_plate]) under the same node, so
	# every reader below finds the same control either way — and the node
	# always joins the row, so it is never the exit-time orphan a
	# TextureRect made outside the row once was.
	_grave_icons.resize(2)
	var grave_texture := GameSkin.texture("grave_panel_" + config.panel_colors[pid])
	var grave_icon := TextureRect.new()
	_grave_icons[pid] = grave_icon
	grave_icon.texture = grave_texture
	if grave_texture == null:
		grave_icon.add_child(_bare_plate("Grave"))
	grave_icon.custom_minimum_size = Vector2(40, 60)
	grave_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grave_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grave_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	# THE PILE IS A CONTROL, not decoration (docs/duel-todo.md §1.2):
	# `@MENU_GRAVEYARD` is the original's own right-click menu on it,
	# and until this line the four graveyard target kinds had nothing
	# clickable to point at. s30's handleGraveyardClick: a non-empty
	# pile opens the view, the same pile again closes it.
	grave_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	# A hop target for the pad's D-pad (`PadControls.TARGET_META`, by
	# its literal: the tools parse this screen before the autoloads
	# are named) — a TextureRect is no button, and the second Steam
	# Deck playtest reached the piles only with the trackpad.
	grave_icon.set_meta("pad_target", true)
	grave_icon.tooltip_text = "Your graveyard" if pid == _human_seat() and not config.private_hotseat() \
		else "%s graveyard" % config.seat_name(pid)
	# The left click opens the pile; the right one `@MENU_GRAVEYARD`
	# (f-minihelp, 2026-10-13 — until then a right click here did nothing).
	grave_icon.gui_input.connect(_on_grave_plate_input.bind(pid))
	var ring := Panel.new()
	var ring_box := StyleBoxFlat.new()
	ring_box.bg_color = Color(0, 0, 0, 0)
	ring_box.set_border_width_all(2)
	ring_box.border_color = MiniCard.HIGHLIGHT_COLORS[MiniCard.Highlight.TARGET]
	ring.add_theme_stylebox_override("panel", ring_box)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	grave_icon.add_child(ring)
	_grave_rings.resize(2)
	_grave_rings[pid] = ring
	# THE GRAVEYARD'S COUNT, on the graveyard — see the record beside
	# [constant PILE_COUNT_INK]. Until 2026-09-03 this number was a
	# loose Label at the END of the row, so it stood in the black gap
	# to the right of the EXILE plate and read as a stray digit.
	_grave_labels.resize(2)
	_grave_labels[pid] = _pile_count_label(grave_icon)
	piles_row.add_child(grave_icon)
	# THE EXILE PILE, immediately RIGHT of the graveyard (the owner's
	# ask): the same 40x60 plate, the same click, the same viewer. The
	# two appear and disappear TOGETHER as art — ExilePlate paints one
	# only when the grave plate it borrows its palette from exists —
	# but both are always there as controls, the bare stand-in under
	# each when the skin is absent.
	var exile_icon := TextureRect.new()
	_exile_icons.resize(2)
	_exile_icons[pid] = exile_icon
	exile_icon.texture = ExilePlate.plate(config.panel_colors[pid]) \
		if grave_texture != null else null
	if exile_icon.texture == null:
		exile_icon.add_child(_bare_plate(String(ExilePlate.words(game)["bare"])))
	exile_icon.custom_minimum_size = Vector2(40, 60)
	exile_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	exile_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	exile_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	exile_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	exile_icon.set_meta("pad_target", true)
	exile_icon.tooltip_text = String(ExilePlate.words(game)["plate"])
	# `@MENU_GRAVEYARD`'s three views live in ONE overlay, so this plate
	# opens the very viewer the graveyard does — the exile section is
	# already in it — rather than a second one of its own.
	exile_icon.gui_input.connect(_on_grave_plate_input.bind(pid))
	# The count rides ON the plate (the row has no width to spare beside
	# the mana column) and is blank while the pile is empty.
	_exile_labels.resize(2)
	_exile_labels[pid] = _pile_count_label(exile_icon)
	piles_row.add_child(exile_icon)
	# THE SEAT'S PORTRAIT, in the space the stray count used to occupy.
	piles_row.add_child(_seat_portrait_block(pid, not life_first))

	# Mirrored blocks: the life numeral hugs the screen corner (opponent:
	# top; player: bottom), the deck/grave piles sit toward the middle.
	# The block stands as tall as the mana column beside it, which is
	# taller than life+piles, so the slack is parked on the MIDDLE side.
	# Without it the player's numeral floated short of the screen's
	# bottom edge and the piles sat too high (the owner caught the gap).
	var slack := Control.new()
	slack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# THE DECK'S NAME rides the slack, hugging the piles' middle side —
	# under them for the opponent, over them for the player. See
	# [constant DECK_NAME_INK] for the owner's words and the arithmetic.
	slack.add_child(_deck_name_label(pid, life_first))
	if life_first:
		left.add_child(life)
		left.add_child(piles_row)
		left.add_child(slack)
	else:
		left.add_child(slack)
		left.add_child(piles_row)
		left.add_child(life)

	row.add_child(left)
	row.add_child(_mana_column(pid))
	return row


## THE DECK'S NAME, one small tan line on the black beside the piles —
## the owner's ask of 2026-09-08 ([constant DECK_NAME_INK] has the words).
## Anchored inside the seat's slack: to its top when the piles are above
## ([param below_piles], the opponent), to its bottom when they are below
## (the player), the slack's whole width either way. Trimmed with the
## dots when it outruns the block, like the seat's name beside its
## portrait, and never wider than the block: a Label's minimum width is
## its whole string, and "Kiska-Ra - White Dragon" untrimmed would push
## the mana panel off the sidebar. Hidden when the deck has no name (a
## scene run, a test).
func _deck_name_label(pid: int, below_piles: bool) -> Label:
	var deck_name := String(config.deck_names[pid]) if config != null else ""
	var label := Label.new()
	label.text = deck_name
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 0.0 if below_piles else 1.0
	label.anchor_bottom = label.anchor_top
	label.offset_left = 0.0
	label.offset_right = 0.0
	label.offset_top = 0.0 if below_piles else -DECK_NAME_HEIGHT
	label.offset_bottom = DECK_NAME_HEIGHT if below_piles else 0.0
	label.grow_vertical = Control.GROW_DIRECTION_END if below_piles else Control.GROW_DIRECTION_BEGIN
	label.add_theme_font_size_override("font_size", DECK_NAME_FONT_SIZE)
	label.add_theme_color_override("font_color", DECK_NAME_INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# ..._FORCE, for the same reason as the seat's name: the plain
	# behaviour drops the dots at this size and a cut name reads whole.
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	label.clip_text = true
	# PASS, not IGNORE: the whole name is in the tooltip, which needs the
	# mouse to reach the label; there is nothing under it to click.
	label.tooltip_text = deck_name
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.visible = deck_name != ""
	_deck_name_labels.resize(2)
	_deck_name_labels[pid] = label
	return label


## The stand-in plate's stone and its edge-and-word ink — dark like the
## black the piles sit on, edged in the tan of the deck names.
const BARE_PLATE_FILL := Color(0.14, 0.12, 0.11)
const BARE_PLATE_INK := Color(0.55, 0.48, 0.36)


## THE PLATE WITHOUT THE ART (2026-10-03): a flat stand-in for a grave or
## exile plate on a table drawn without the imported 1997 skin, so the
## pile is still a thing to see and to click (see the plates' record in
## the piles row). It draws BEHIND the TextureRect it is put under
## (`show_behind_parent`), so a top card's face — when the card art is
## there — covers it exactly as it covers the 1997 plate, and [param word]
## names the pile while it shows no face. It takes no input: the plate
## above it does.
func _bare_plate(word: String) -> Panel:
	var plate := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = BARE_PLATE_FILL
	box.set_border_width_all(1)
	box.border_color = BARE_PLATE_INK
	plate.add_theme_stylebox_override("panel", box)
	plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.show_behind_parent = true
	var caption := Label.new()
	caption.text = word
	caption.add_theme_font_size_override("font_size", 10)
	caption.add_theme_color_override("font_color", BARE_PLATE_INK)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	caption.offset_top = 4
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(caption)
	return plate


## ONE PILE'S COUNT, in the bottom-right corner of the art it belongs to.
## [param host] is that art — the top card back, the grave plate, the
## exile plate — and the label anchors to its whole rect so the corner
## stays the corner however the row is stretched. Every pile has a host
## now, skin or no skin ([method _bare_plate]); a null [param host]
## still returns the label unparented for the caller to place.
##
## The voice is [constant PILE_COUNT_INK] over a hard black outline; see
## the record beside that constant for why yellow and why an outline.
func _pile_count_label(host: Control) -> Label:
	var count := Label.new()
	count.add_theme_font_size_override("font_size", PILE_COUNT_FONT_SIZE)
	count.add_theme_color_override("font_color", PILE_COUNT_INK)
	# OUTLINED, not shadowed: the number sits on whatever card art the
	# pile's top card happens to have, and a 1px shadow vanished on a
	# pale one (Healing Salve).
	count.add_theme_color_override("font_outline_color", PILE_COUNT_OUTLINE)
	count.add_theme_constant_override("outline_size", PILE_COUNT_OUTLINE_SIZE)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if host != null:
		count.set_anchors_preset(Control.PRESET_FULL_RECT)
		count.offset_right = -2
		count.offset_bottom = -1
		host.add_child(count)
	return count


## HOW MANY CARD BACKS A LIBRARY OF [param cards] IS DRAWN AS — one per
## threshold in [constant LIBRARY_STEPS] that the count has reached, so
## nought to six. Static, and the whole rule: "how thick is the deck at N
## cards" is exactly the kind of number that drifts, so it lives in one
## place and `tests/ui/test_zone_column.gd` pins every step of it.
static func library_thickness(cards: int) -> int:
	var sheets := 0
	for step in LIBRARY_STEPS:
		if cards >= step:
			sheets += 1
	return sheets


## Redraw one seat's library as a stack of that thickness. Cheap by
## construction: it returns at once unless the count has crossed a step,
## which happens six times in a duel, and the TOP card back stays put —
## the stack grows and shrinks behind it, up and to the left — so the
## count label riding the box's corner never has to move.
func _dress_deck_stack(pid: int, cards: int) -> void:
	if _deck_stacks.size() != 2 or _deck_stacks[pid] == null:
		return
	var want := library_thickness(cards)
	if _deck_sheets[pid] == want:
		return
	_deck_sheets[pid] = want
	var stack: Control = _deck_stacks[pid]
	for child in stack.get_children():
		if child is TextureRect:
			stack.remove_child(child)
			child.queue_free()
	var back := GameSkin.texture("card_back")
	# The FRONT sheet is always the last step's slot, whatever the depth.
	var first: int = LIBRARY_STEPS.size() - want
	for j in want:
		var sheet := TextureRect.new()
		if back != null:
			sheet.texture = back
		sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sheet.stretch_mode = TextureRect.STRETCH_SCALE
		sheet.size = DECK_SHEET
		sheet.position = DECK_STEP * (first + j)
		# The whole stack answers to ONE click target, the box below it
		# (`@MENU_LIBRARY`), so the sheets take no input of their own.
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if back == null:
			var filler := ColorRect.new()
			filler.color = Color(0.16, 0.10, 0.22)
			filler.set_anchors_preset(Control.PRESET_FULL_RECT)
			sheet.add_child(filler)
		stack.add_child(sheet)
	# ...and the count stays on top of what was just drawn.
	if _lib_labels.size() == 2 and _lib_labels[pid] != null:
		stack.move_child(_lib_labels[pid], -1)


## THE SEAT'S OWN FACE AND NAME, the fourth column of the piles row.
##
## The owner's ask, 2026-09-03: *"There is space right of the exile stack!
## Put there the player's chosen portrait, and his name above it. Same for
## the opponent — name BELOW the portrait, to be symmetric."* That space
## is the black gap the graveyard's stray count used to stand in, so
## moving the counts onto their piles and putting the face here are one
## move, not two. [param name_above] is the player's half of the mirror
## (the bottom panel, whose life numeral is last); the opponent's block is
## flipped so the two names sit closest to the screen's own edges.
##
## THE PORTRAIT IS THE ONE THE SEAT CHOSE on the battle-setup screen
## (`DuelConfig.portraits` -> [PortraitLibrary]), resolved through
## [method DuelIntro.portrait_for] rather than by a second resolver of our
## own, so the duel and the pre-duel splash can never disagree — and so a
## seat that chose nothing falls back to its DUELIST face exactly as the
## splash does. Nothing in a duel read that choice before today.
##
## WHY IT IS SMALL, and why the name has to be trimmed. The row has 185
## to give and the three piles and their gaps spend 50+5+40+5+40+5 = 145
## of it (the arithmetic is written out beside [constant
## PILES_SEPARATION]), so the portrait takes the plates' own 40 — which is
## also what makes the four columns read as one row. A Label's minimum
## width is its WHOLE string, so a long name in that column would push the
## mana panel off the screen; hence the ellipsis, which is [MiniCard]'s
## own treatment for a card name that outruns its band, and a tooltip
## carrying the name in full.
func _seat_portrait_block(pid: int, name_above: bool) -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 1)
	block.custom_minimum_size.x = SEAT_PORTRAIT.x
	block.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var seat_name := config.seat_name(pid) if config != null else ""
	var name_label := Label.new()
	name_label.text = seat_name
	name_label.add_theme_font_size_override("font_size", SEAT_NAME_FONT_SIZE)
	name_label.add_theme_color_override("font_color", PILE_COUNT_INK)
	name_label.add_theme_color_override("font_outline_color", PILE_COUNT_OUTLINE)
	name_label.add_theme_constant_override("outline_size", PILE_COUNT_OUTLINE_SIZE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# BOUND TO THE PORTRAIT'S WIDTH. Trimming is what turns a Label's
	# minimum width off — without it "Wolfgang Amadeus Mozart" would make
	# this column 110px wide and push the mana panel off the screen.
	#
	# ..._FORCE, NOT the plain `OVERRUN_TRIM_ELLIPSIS`. Measured under
	# Xvfb at this exact size (40px box, 10px text): the plain behaviour
	# trims to "Wolfgan" and DROPS the ellipsis, so the name silently
	# looks like a short name. Only the FORCE variant reserves room for
	# the dots and renders "Wolfg…", which is what the owner asked for.
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(SEAT_PORTRAIT.x, SEAT_NAME_HEIGHT)
	name_label.tooltip_text = seat_name
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seat_name_labels.resize(2)
	_seat_name_labels[pid] = name_label

	var face := TextureRect.new()
	face.texture = DuelIntro.portrait_for(config, pid) if config != null else null
	face.custom_minimum_size = SEAT_PORTRAIT
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# COVERED, not CENTERED: the chosen portraits are 137x169 (0.81) and
	# the box is 0.80, so the crop is a pixel — but the DUELIST fallback is
	# a 120x88 landscape plate, and letterboxed into 40 wide it shrank to a
	# 29px smear. Covered, both fill the box at their own aspect.
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# The 1997 faces are 137x169 pixel art; smoothing them at this size
	# turns them to mush (the same call DuelIntro makes for its wells).
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if face.texture == null:
		# No skin AND no chosen portrait: the clean skin's frame, so the
		# block reads as an empty portrait rather than as a hole. Exactly
		# what DuelIntro does for an unskinned well.
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", UiChrome.stone_panel(0.0))
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(frame)
	_seat_portraits.resize(2)
	_seat_portraits[pid] = face
	var protection := PlayerProtectionBadge.new()
	protection.name = "PlayerProtection"
	protection.popup_host = self
	# A corner badge does not widen the tightly packed portrait/pile row.
	protection.position = Vector2(SEAT_PORTRAIT.x - 32, SEAT_PORTRAIT.y - 20)
	face.add_child(protection)
	_protection_badges.resize(2)
	_protection_badges[pid] = protection

	if name_above:
		block.add_child(name_label)
		block.add_child(face)
	else:
		block.add_child(face)
		block.add_child(name_label)
	if config != null and config.private_hotseat():
		# The 40px portrait caption trims long names. Keep the side suffix
		# visible on its own line too, rather than hiding it in an ellipsis.
		var side := Label.new()
		side.name = "SeatSide"
		side.text = "(below)" if pid == 0 else "(above)"
		side.add_theme_font_size_override("font_size", 9)
		side.add_theme_color_override("font_color", PILE_COUNT_INK)
		side.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.add_child(side)
		block.move_child(side, name_label.get_index() + 1)
	return block


## The mana pool as the original's Winbk_Manapool panel: six painted
## symbols (B U G R W X, 30px rows — s30's drawManaPool order) with the
## live counts beside them. Letter rows when the skin is absent.
func _mana_column(pid: int) -> Control:
	var holder := ManaPoolCue.new()
	# `@CUECARD_MANAPOOL`: a hover hint per row ([ManaPoolCue]).
	holder.cue = _pool_cue_at.bind(pid)
	# `@MENU_MANAPOOL` (§6.12) — complete; its seven spends are greyed
	# except while a cast paid by hand waits for its mana (issue #24,
	# [method _open_mana_menu]), when a left click on a row spends too.
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.gui_input.connect(_on_mana_input.bind(pid))
	# The reference fits [life|pool] + big card + [life|pool] into a 563-tall
	# screen; ours is 800 tall but proportionally taller-carded, so the pool
	# scales to whatever is left beside the 428px card: (800-428)/2 per
	# block, minus margins.
	var pool_scale := 0.85
	holder.custom_minimum_size = Vector2(128, 188) * pool_scale
	var tex := GameSkin.texture("mana_pool_panel")
	if tex != null:
		var bg := TextureRect.new()
		bg.texture = tex
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(bg)
	var order: Array = [Mtg.ManaColor.B, Mtg.ManaColor.U, Mtg.ManaColor.G,
		Mtg.ManaColor.R, Mtg.ManaColor.W, Mtg.ManaColor.C]
	var letters := {Mtg.ManaColor.B: "B", Mtg.ManaColor.U: "U", Mtg.ManaColor.G: "G",
		Mtg.ManaColor.R: "R", Mtg.ManaColor.W: "W", Mtg.ManaColor.C: "C"}
	_mana_labels.resize(2)
	_mana_labels[pid] = {}
	for i in order.size():
		var count := Label.new()
		count.text = "0"
		count.add_theme_font_size_override("font_size", 18)
		count.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
		count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		count.add_theme_constant_override("shadow_offset_x", 1)
		count.add_theme_constant_override("shadow_offset_y", 1)
		count.position = Vector2(46 * pool_scale, 2 + i * 30.5 * pool_scale)
		holder.add_child(count)
		if tex == null:
			var letter := Label.new()
			letter.text = letters[order[i]] + ":"
			letter.add_theme_font_size_override("font_size", 12)
			letter.position = Vector2(8, count.position.y)
			holder.add_child(letter)
		_mana_labels[pid][order[i]] = count
		holder.add_child(_pool_frame(pid, order[i], Rect2(1, POOL_ROW_TOP + i * POOL_ROW_STEP - 1,
			128 * pool_scale - 2, POOL_ROW_STEP)))
	return holder


## The Situation Bar's Done button — `@DIALOGBUTTONS` names exactly three
## buttons in the whole 1997 game ("OK", "Cancel", "Done"), and this is
## the one the duel wears.
##
## It used to blit Statbutt cells 11-13, which s30 uses for it. That sheet
## is the ADVENTURE's button strip — its neighbours are "WIZ STATS" and
## "JOURNAL" — and its DONE is a flat grey 48x22 tile that had to be
## stretched to 64x24 and could not carry a bevel at that size. The
## owner's reference photo shows the seam button BEVELLED, light on its
## top-left and dark on its bottom-right, with a pale label: that is the
## era's generic three-state button art, which is what OriginalDialog
## builds. Same word, same place, the original's own frame.
func _make_done_button() -> Button:
	# The reference's Done is ~37px of a 750-wide screen — 64 at our 1280.
	#
	# THE ERA'S RAISED BUTTON, and this is the second reading of that
	# photograph. The first (2026-08-31) took the button's face for a
	# LIGHTENED PATCH OF THE BAR'S OWN STONE, on the grounds that the shot
	# looked tan; `OriginalDialog.bar_button_texture` still carries that
	# derivation and `ArrangeButton` still wears it. The owner's playtest
	# of 2026-09-03 — *"the correct button"* — settles it the other way:
	# the Situation Bar's Done is `Winbk_Startduelbutton`, the one piece
	# of generic button art the 1997 game ships, double-ruled and lettered
	# in dark ink on its light face. A phone photograph of a CRT is not a
	# colour reference; the art is.
	var done := OriginalDialog.button("Done", Vector2(64, 26))
	done.tooltip_text = "Pass priority" + Controls.hint("duel_space")
	done.pressed.connect(_on_done)
	return done


## Fold the player's hand window away, or unfold it (§3.6). A no-op with
## the FAN hand, which is laid out inside the board and covers nothing —
## the "Hand display" option picks between the two (`game/settings.gd`).
func _toggle_hand() -> void:
	if config.private_hotseat():
		_toggle_hotseat_hand(_hotseat_seat)
		return
	if _hand_rows.size() > 1 and _hand_rows[1] is StackHand:
		_hand_rows[1].toggle_collapsed()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not _button_takes(event):
		_on_control(event)


## Space or Return is the button's that holds the keys, not the table's
## ([method Controls.button_takes], issue #79) — a button or a card of the
## table, never one of a window that is open over it: that window's own OK
## answers it, as before. A question put aside is the table's again.
func _button_takes(event: InputEvent) -> bool:
	if not question_folded() and (_modal_open() or _dialogs_open() or _verdict_answers() or _toss_active):
		return false
	return Controls.button_takes(get_viewport(), event)


## Whether [param event] is the second half of a doubled keystroke
## ([constant DOUBLED_MS]); records it as the last one when it is not.
func _is_doubled(event: InputEvent) -> bool:
	var action := ""
	for row in Controls.ACTIONS:
		if Controls.pressed(event, String(row["name"])):
			action = String(row["name"])
			break
	if action == "":
		return false
	var now := Time.get_ticks_msec()
	var key := event is InputEventKey
	if action == String(_last_stroke["action"]) \
			and (key != bool(_last_stroke["key"]) or event.device != int(_last_stroke["device"])) \
			and now - int(_last_stroke["ms"]) <= DOUBLED_MS:
		return true
	_last_stroke = {"action": action, "key": key, "device": event.device, "ms": now}
	return false


## THE CONTROLLER reaches the same table as the keyboard: a pad button
## is not a key, so it comes by `_unhandled_input`, and only a press of
## one is a keystroke — the mouse, the motion and the releases pass.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		_on_control(event)


## A DOUBLED KEYSTROKE IS ONE. A Steam Input button with two outputs —
## a pad B AND an Escape key on the one button, which docs/handhelds.md
## warns against — reaches the table twice, a frame apart, and the
## Pause window the first press opens the second press closes: the
## 2026-09-28 Deck report, *"the menu sometimes flashes quickly on and
## off upon B button press"*. So the same action again within this
## many milliseconds, from a DIFFERENT source — a key after a pad
## button, another pad — is the same press and is dropped; the same
## key twice is the player's own double tap and stands.
const DOUBLED_MS := 100
## The last keystroke that reached the table: its action, whether it
## was a key, its device, and when.
var _last_stroke := {"action": "", "key": false, "device": 0, "ms": -1000000}


## ONE KEYSTROKE — a key or a pad button — against the duel's ACTIONS
## (`project.godot [input]`, [Controls]; 2026-09-18). The keys used to
## be a `match` on keycodes here; they are the same keys, now the
## defaults of actions the player can rebind on the Options screen and
## press from a controller. [method Controls.pressed] matches exactly —
## the action's modifiers and no others — so `Show ID tags` on Ctrl+T
## leaves a bare T free, as the 1997 accelerator did (§6.3a).
func _on_control(event: InputEvent) -> void:
	# The tester's debug key, before anything else holds the keys (below).
	if _debug_win_pressed(event):
		return
	if _is_doubled(event):
		return
	# Under a sub-battle's table, or its result, the keys are not this
	# table's ([SubgameTable]).
	if SubgameTable.takes_key(self, event):
		return
	# --- 2026-10-13 f-minihelp: the mini help owns the keys while it is up ---
	# Escape, the pad's B and the accept keys close it; the pause key closes
	# it and goes on to the Pause window; nothing else reaches the duel.
	if mini_help_open():
		_mini_help.answer(event)
		if mini_help_open() or not Controls.pressed(event, "duel_pause"):
			return
	# --- end f-minihelp ---
	if _fullscreen_card_open():
		_fullscreen_card._input(event)
		# ...except the pause key, which closed the reader and goes on to
		# the pause menu (campaign 2026-10-12, b6-2).
		if _fullscreen_card_open() or not Controls.pressed(event, "duel_pause"):
			return
	# Inspection owns the keyboard/controller, never the duel beneath it.
	for badge in _protection_badges:
		if badge != null and badge.details_open():
			if Controls.pressed(event, "duel_cancel"): badge.close_details()
			return
	# NOTHING UNDER THE COIN TOSS. The toss and the opening hand play
	# over a table the engine has not started (turn 0): a Return here
	# used to leave a standing Done order that auto-passed the first
	# main phase, and a Space walked turn 0's steps (2026-09-02).
	# The PAUSE KEY alone still answers (campaign 2026-10-12, b6-2): the
	# pause menu's Exit and Main menu are reachable over the toss and the
	# opening hand too — its Concede is not ([method _on_pause_chosen]) —
	# and the same key, or Esc, closes it again.
	if _toss_active:
		# ...and Esc is the held duel's question's Cancel over the splash
		# (review 2026-10-21, ui-1), as it is over the table.
		if leave_question_open() and not is_paused() \
				and Controls.pressed(event, "duel_cancel"):
			_cancel_leave()
			return
		# ...and Esc (the pad's B) with nothing to cancel opens the Pause
		# window here as over the table (smoothness 2026-12-07, duel 4): it
		# did nothing for the whole opening, up to ~12 s.
		if Controls.pressed(event, "duel_pause") or Controls.pressed(event, "duel_cancel"):
			_toggle_pause()
		# THE TOSS CAN BE HURRIED (campaign 2026-11-26): the bar's two
		# confirm keys end the movie or the spin, and again the verdict
		# ([method CoinToss.hurry]) — and the shuffle's row before it
		# (duel 5, [method ShuffleFan.hurry]). Nothing else of the table
		# answers.
		elif not is_paused() and not leave_question_open() \
				and (Controls.pressed(event, "duel_space") or Controls.pressed(event, "duel_done")):
			if _toss_overlay is CoinToss and is_instance_valid(_toss_overlay):
				(_toss_overlay as CoinToss).hurry()
			elif is_instance_valid(_fan_overlay) and _fan_overlay is ShuffleFan:
				(_fan_overlay as ShuffleFan).hurry()
		return
	# THE PAUSE WINDOW owns both its keys while it is up, and nothing
	# else reaches the table under it (§ the Pause block above).
	if is_paused():
		if Controls.pressed(event, "duel_cancel") or Controls.pressed(event, "duel_pause"):
			_close_pause()
		return
	# READ THE CARD (2026-10-02, the R36 Ultra tester: *"an easy way to
	# bring a card up full-size when you need to read it"*): the key opens
	# the reader on the sidebar's card — the reader a click on it opens,
	# behind the same gate — and the reader closes on the same key.
	if Controls.pressed(event, "duel_read") and _fullscreen_card != null \
			and (_fullscreen_card.open_card(true) or _read_choice_card()):
		return
	# The arrows walk a selection window (2026-11-20, [method _walk_selection]).
	if _walk_selection(event):
		return
	# s30's choice overlay answers to the NUMBER KEYS (`duel.go:2643-2649`
	# — `ebiten.Key1 + ebiten.Key(i)` for the first nine options), and so
	# does ours; while it is up they mean nothing else (§1.3) — except
	# Esc, which withdraws a COST question and nothing else
	# ([method _on_escape]), and the PAUSE key, which opens the pause menu
	# "whatever else is going on" (its Controls row; campaign 2026-10-12,
	# b6-2): Q, ArkOS Select and the pad's Start reached nothing under a
	# held question, so Exit and Concede waited on the answer.
	if question_folded():
		# Put aside to look at the table (issue #67): every key that would
		# answer, or take the action back, brings the question back instead.
		if Controls.pressed(event, "duel_pause"):
			_toggle_pause()
		elif Controls.pressed(event, "duel_space") or Controls.pressed(event, "duel_done") \
				or Controls.pressed(event, "duel_cancel") or Controls.pressed(event, "duel_second"):
			_fold_question(false)
		return
	if _choice_overlay != null:
		var choice := Controls.choice_index(event)
		# A digit under a window above the question is not its answer
		# (review 2026-11-21, [method _window_above_selection]).
		if choice >= 0 and _window_above_selection():
			return
		if choice >= 0:
			# A NUMBER question's digit k answers the line that says k
			# (b6-1); any other question's, the k-th line.
			if game != null and game.awaiting_choice != null:
				choice = choice_line_for_digit(game.awaiting_choice, choice + 1)
			if choice >= 0:
				_on_choice_option(choice)
		elif Controls.pressed(event, "duel_pause"):
			_toggle_pause()
		elif Controls.pressed(event, "duel_cancel") or Controls.pressed(event, "duel_second"):
			_on_escape()
		return
	if Controls.pressed(event, "duel_space"):
		# THE SPACEBAR RULE, verbatim (`Duel.hlp`, Situation Bar):
		# *"if there is only one button, pressing this is the same
		# as clicking that button."* Done is always on the bar, so
		# Space is Done — right up until Cancel joins it, at which
		# point the bar has two buttons and the key is ambiguous.
		# The original says so; Return and Esc still name one each.
		# Under the End of Duel window the one button is its OK — unless a
		# question stands over it ([method _verdict_answers]).
		if _verdict_answers():
			_answer_result()
		elif not _can_cancel() and not _dialogs_open():
			# The computer's reading pause is hurried (campaign 2026-12-01);
			# Done itself is dark then, so the press does nothing else.
			_hurry_opponent_action()
			_on_done()
	elif Controls.pressed(event, "duel_done"):
		# Manual p.116: "Return has the same effect as clicking the
		# Done button", and Done (p.112) is the STANDING instruction
		# — run on until a Stop, a required decision, or a fast
		# effect you can afford (docs/duel-todo.md §6.20a). It used
		# to be a blind 60-pass fast-forward that burned every
		# priority window on the way.
		#
		# In every mode BUT normal, Done means what the button
		# means: confirm the declaration, finish the discard or the
		# damage division, or close a variable target slot. Return
		# used to dead-end in all four of those (_on_pass_turn
		# returns at once unless the mode is NORMAL), so the one
		# keystroke the manual names could not answer the prompts
		# that most need answering.
		if _verdict_answers():
			_answer_result()
		elif _modal_open() or _dialogs_open():
			pass          # the dialog's own OK answers it
		elif mode == Mode.NORMAL:
			_hurry_opponent_action()   # campaign 2026-12-01, as Space does
			# The order has not seen the spell being read, so it still
			# stops for it (campaign 2026-12-02, duel F1: _chain_seen_by).
			# A damage-prevention or regeneration window that waits for the
			# player refuses every order, and leaving it is the Done
			# button's single pass (@PROMPT_ENDHEALING): given there, this
			# is that pass. It did nothing (2026-12-24).
			if (game.awaiting_damage_prevention or game.awaiting_regeneration) \
					and _is_human(game.priority_player) and _window_holds_for(game.priority_player):
				_on_done()
			else:
				_on_pass_turn()
		else:
			_on_done()
	elif Controls.pressed(event, "duel_cancel"):
		# *"Esc is just like Cancel"* — one door, and it peels
		# exactly one layer per press (§3.2). ONLY when there is
		# something to peel: with nothing pending the same key
		# opens the Pause window, and a player mid-cast who
		# presses it wants their cast back, not a quit dialog.
		# [method _can_cancel] is the same predicate the Situation
		# Bar's Cancel button uses, so the key and the button can
		# never disagree about whether there is anything to undo.
		if _verdict_answers():
			_answer_result()
		elif _can_cancel() or _dialogs_open():
			_on_escape()
		else:
			_toggle_pause()
	elif Controls.pressed(event, "duel_second"):
		_press_second_button()
	elif Controls.pressed(event, "duel_pause"):
		# The Pause window's own key, and it carries no 1997 duty
		# of any kind — so unlike Esc it opens the window whatever
		# else is going on, and closes it again.
		_toggle_pause()
	elif Controls.pressed(event, "duel_hand"):
		# s30's one-key hand fold (`duel.go:1172-1174`). §3.6: the
		# control exists so the hand stops covering your own
		# attackers, which is a thing you need MID-DECLARATION,
		# with the pointer already busy on the board — so it has
		# to be reachable without aiming at a 22px title bar.
		_toggle_hand()
	elif Controls.pressed(event, "duel_log"):
		# The Duel Log window (§ THE DUEL LOG). `[QoL]`, and on a
		# bare key for the reason `H` and `M` are: it carries no
		# 1997 duty and the 1997 menus are not ours to grow.
		# NOT under the choice overlay (returned above), where the
		# keys are the answers; anywhere else, because a log is
		# something you want to read exactly when a question is
		# up.
		_toggle_duel_log()
	elif Controls.pressed(event, "duel_mute"):
		# A SESSION HUSH, not a preference: `M` silences both
		# buses and writes nothing to `user://settings.cfg`
		# ([GameAudio.set_hushed]). Muting to take a phone call
		# must not still be muted next week.
		GameAudio.set_hushed(not GameAudio.is_hushed())
		_note("Sound %s" %
			("muted" if GameAudio.is_hushed() else "on"))
	elif Controls.pressed(event, "duel_id_tags"):
		# `Show ID tags\tCtrl+T` (§6.3a). Ctrl is load-bearing: a
		# bare T stays free, which the exact match keeps.
		_accelerate_toggle("ShowIDTagsOnCards")
	elif Controls.pressed(event, "duel_invisible"):
		# `Show invisible effects\tCtrl+I` — the effect cards
		# ([EffectCards]), through the same gate the menu obeys.
		_accelerate_toggle("ShowInvisibleEffectCards")
	elif Controls.pressed(event, "duel_sickness"):
		# `Show all cards' summoning sickness\tCtrl+U`.
		_accelerate_toggle("ShowAllCardsSummonSickness")
	elif Controls.pressed(event, "duel_screenshot"):
		_save_screenshot(get_viewport().get_texture().get_image(),
			"user://screenshot_%d.png" % Time.get_ticks_msec())
	elif Controls.pressed(event, DuelScreenOptions.ATTACK_ALL_ACTION):
		# The duel screen options' key (the polish pass) — A unless moved
		# in that window, which is also where it is switched off.
		_attack_with_everything()


## THE SECOND BUTTON (2026-12-24, [QoL]; the owner, for the Steam Deck: "X
## button that is always pass priority in duel (or done) regardless of mouse
## position and Y that is the second button in priority (like skip battle in
## combat phase)"). Presses what stands beside Done on the Situation Bar,
## through that button's own door: Skip while the bar asks [constant
## SKIP_OFFER], Cancel while there is something to cancel. With Done alone on
## the bar it does nothing — unlike Cancel's own key, which then opens the
## Pause window — so it can be pressed without looking.
func _press_second_button() -> void:
	if _verdict_answers():
		return
	if _skip_offer_applies() and not _dialogs_open():
		_order_skip_combat()
	elif _can_cancel():
		_on_escape()


# --- a tester's tool: the debug win (main.gd's DEBUG_WIN_FLAG) ---
## THE DEBUG WIN, for walking a campaign quickly: with the game started as
## `-- --debug-win` ([constant MainScreen.DEBUG_WIN_FLAG], read once at
## start by [method MainScreen.read_debug_win]), Ctrl+Shift+W wins the
## duel at once for its one human seat. Never saved, never on the Options
## screen, not an action (not rebindable); false — the flag absent — and
## nothing here does anything, the line below included.
static var debug_win := false
## The loss's reason, the duel log's note ("… loses: debug win. … wins!").
const DEBUG_WIN_REASON := "debug win"
## The line on the table while the key is live.
const DEBUG_WIN_LINE := "Debug: Ctrl+Shift+W wins this duel"
## The bar's word for the key before the duel has begun (the toss, the
## opening hand): nothing to win yet, as nothing to concede.
const DEBUG_WIN_EARLY := "Debug: the duel has not begun yet."


## The one human seat the debug key wins for, or -1 when it is refused: the
## flag off; an SGManalink table ([method _network_opponent]: the host's
## game, not this computer's); no human seat (a demo, the MPN replay); two
## (a hotseat, open or private: no single human to win for); a main table
## held on a sub-battle (hunt of 2026-12-01, shell F3: the key won the
## sub-battle on its table AND ended the held duel under it — the
## sub-battle's own table takes the key and wins only the sub-battle).
func _debug_win_seat() -> int:
	if not debug_win or Ironman.duel_held or game == null or config == null or _network_opponent():
		return -1
	if Subgame.holding(game) != null:
		return -1
	var seat := -1
	for pid in game.players.size():
		if _is_human(pid):
			if seat >= 0:
				return -1
			seat = pid
	return seat


## Ctrl+Shift+W exactly — not with Alt or Meta — by the key's letter, as
## [Controls] reads its keys.
static func _is_debug_win_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	var code := key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	return code == KEY_W and key.ctrl_pressed and key.shift_pressed \
		and not key.alt_pressed and not key.meta_pressed


## THE KEY PRESSED: the other seat loses through the engine's own loss path
## ([method MtgGame.lose_game]), so the verdict, the End of Duel window, the
## record and everything a holder does after a won duel (stakes and spoils,
## a room, a castle, the final battle, a Gauntlet round, a match's next
## duel) run as after a real win. Over the Pause window, which closes, and
## the card reader; not before the duel has begun. True when the key was
## taken; refused, it is any other key, as without the flag.
func _debug_win_pressed(event: InputEvent) -> bool:
	if not debug_win or Ironman.duel_held or not _is_debug_win_key(event):
		return false
	var seat := _debug_win_seat()
	if seat < 0 or game.game_over:
		return false
	# Taken: no table under this one hears it too (shell F3).
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	if _toss_active:
		_report(DEBUG_WIN_EARLY)
		return true
	if is_paused():
		_close_pause()
	if _fullscreen_card_open():
		_fullscreen_card.dismiss()
	game.lose_game(game.opponent_of(seat), DEBUG_WIN_REASON)
	_refresh()
	return true


## The table says the key is live ([constant DEBUG_WIN_LINE]) — only where
## [method _debug_win_seat] would let it act, so a real duel never shows it.
## A small plaque in the top half's top-left corner, where the opponent's
## rows (which hug the right) seldom reach; over the placed cards, under
## the arrows and every window, and never in the way of a click. The strip
## under the large card has no room left for a line.
func _build_debug_win_line() -> void:
	if _debug_win_seat() < 0 or _half_rows[1] == null:
		return
	var plaque := PanelContainer.new()
	plaque.name = "DebugWin"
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
	plaque.position = Vector2(6, 4)
	plaque.z_index = FREE_LAYER_Z + 1
	var line := Label.new()
	line.name = "DebugWinLine"
	line.text = DEBUG_WIN_LINE
	line.add_theme_font_size_override("font_size", 13)
	line.add_theme_color_override("font_color", Color("efb66b"))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(line)
	(_half_rows[1].get_parent() as Control).add_child(plaque)
# --- end the debug win ---


# --- campaign 2026-12-15b: the Try out block ---
## THE TERRITORY MENU'S `Try out` BLOCK ([DuelTryMenu]): where it is offered,
## its line and submenu, its two windows, the mark a use leaves. Made the
## first time it is asked for; one per duel screen, so one per duel.
func try_out() -> DuelTryMenu:
	if _try_out == null:
		_try_out = DuelTryMenu.new(self)
	return _try_out


## Is a Try out window (a card window, the life window) up?
func try_out_window_open() -> bool:
	return _try_out != null and _try_out.window_open()
# --- end the Try out block ---


# --- campaign 2026-12-18 (oport): the upright table ---
## THE UPRIGHT TABLE ([UprightTable], [UprightMode]; the owner's layout B,
## "the thumb table"). The screen CLAIMS the window as it opens and
## whenever the window changes size: while `Upright table:` is on and the
## window is clearly taller than wide, the window's canvas becomes an
## upright one and [UprightTable] takes this screen's pieces and lays them
## out upright; turned sideways again, every piece goes back where it came
## from. It RELEASES the window as it leaves. A sub-battle's table
## (Shahrazad) follows the canvas its main table claimed. Off — the
## default — nothing here is made and the duel is the game as it was.
func _arm_upright() -> void:
	if _upright_armed or not is_inside_tree():
		return
	_upright_armed = true
	var window := get_window()
	if window != null and not window.size_changed.is_connected(_check_upright):
		window.size_changed.connect(_check_upright)
	_check_upright()


## [param leaving]: called from [method _exit_tree], the screen's pieces
## already out of the tree.
func _disarm_upright(leaving := false) -> void:
	if not _upright_armed:
		return
	_upright_armed = false
	var window := get_window()
	if window != null and window.size_changed.is_connected(_check_upright):
		window.size_changed.disconnect(_check_upright)
	if subgame == null:
		if not _leaves_for_a_sideways_screen(window):
			UprightMode.release(window)
		elif not leaving:
			UprightMode.release(window, true)
		elif is_queued_for_deletion():
			# Freed with this screen: its pieces, out of the tree already,
			# no longer hear the window change size.
			_deafen_pieces(window)
			UprightMode.release(window, true)
		else:
			UprightMode.release_when_gone(window)
	elif _subgame_owner != null and is_instance_valid(_subgame_owner):
		_subgame_owner._check_upright.call_deferred()


## LEAVING FOR A SCREEN WITH NO UPRIGHT LAYOUT the canvas goes sideways at
## once (the bug campaign of 2026-12-18, hupright-8), as the title and
## Magic Battle let it go: the world screen an adventure duel was played
## over, the Test hands screen of `Quit and edit`, the lobby a LAN duel
## ends in, any holder that is not an upright screen. Otherwise the next
## screen was built and drawn on the upright canvas for its first moments.
## NOT at once while another screen holds the window upright (the next
## duel of a match or of `Restart test`, a LAN seat's next game, the match
## around this duel: [method UprightMode.held_by_other]), nor when this
## duel is the scene the tree is swapping (End of Duel to the title,
## `Exit` to Magic Battle — both upright screens, whose claim follows;
## a scene handed over to a screen of ours, [method _hand_over_to], says
## where it goes). The canvas not upright (the switch off), nothing changes.
func _leaves_for_a_sideways_screen(window: Window) -> bool:
	if window == null or not UprightMode.is_upright_canvas(window):
		return false
	if not _handing_over and is_inside_tree() and get_tree().current_scene == self:
		return false
	return not UprightMode.held_by_other(window, self)


## This screen's own pieces stop listening to [param window]'s size:
## only those already out of the tree with it, as it is freed.
func _deafen_pieces(window: Window) -> void:
	for link: Dictionary in window.size_changed.get_connections():
		var callable: Callable = link.get("callable", Callable())
		var piece := callable.get_object() as Node
		if piece != null and is_ancestor_of(piece) and not piece.is_inside_tree():
			window.size_changed.disconnect(callable)


## Whether this table holds the window upright now ([method
## UprightMode.held_by_other]): a main table, following the window, laid
## out upright. A sub-battle's table follows its main table's claim.
func holds_upright() -> bool:
	return _upright_armed and subgame == null and upright_on() and is_inside_tree() \
		and not is_queued_for_deletion()


## A FINISHED DUEL UNDER A SIDEWAYS SCREEN'S WINDOW lets the window go and
## lays its table out sideways again: a Gauntlet round's duel under the
## round window (campaign 2026-12-18, oshell: the duel is upright wherever
## it is played, the Gauntlet's own screen stays sideways). It claims no
## more; the owner sets the canvas.
func let_go_upright() -> void:
	_disarm_upright()
	_set_upright(false)


## Claim the window and lay the table out for its shape. Also after the
## switch was changed in Duel Screen Options.
func _check_upright() -> void:
	if not _upright_armed or not is_inside_tree() or _upright_checking:
		return
	# The claim sets the window's canvas, and the window says at once that
	# its size changed: that echo is this same check, not a new one.
	_upright_checking = true
	var want := false
	if subgame == null:
		want = UprightMode.claim(get_window())
	else:
		want = UprightMode.is_upright_canvas(get_window())
	_set_upright(want)
	_upright_checking = false


var _upright_checking := false


func _set_upright(on: bool) -> void:
	if on == upright_on():
		if on:
			_upright.layout()
		return
	if on:
		if _upright == null:
			_upright = UprightTable.new()
			_upright.screen = self
			add_child(_upright)
			var root := _upright.landscape_root()
			move_child(_upright, root.get_index() + 1 if root != null else 1)
		_size_card_view(1.0)   # the upright table sizes the card itself
		_upright.engage()
	elif _upright != null:
		_upright.disengage()
		_fit_card_view()


## Is the table laid out upright now?
func upright_on() -> bool:
	return _upright != null and _upright.active


## The cards moved by hand keep two sets of places, one upright and one
## sideways: turning the screen swaps them, and the table is rebuilt from
## the set of the new shape. A card that has since left the table loses
## its place in both.
func _swap_placements() -> void:
	var aside := _placements_aside
	_placements_aside = _placements
	_placements = aside
	if game == null:
		return
	for id in _placements.keys():
		var inst := game.find_instance(int(id))
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
			_placements.erase(id)
	# (The table is redrawn from the new set by the refresh that follows a
	# turn, [method UprightTable._after_turn].)
# --- end the upright table ---
