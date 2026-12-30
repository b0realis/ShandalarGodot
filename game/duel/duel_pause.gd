class_name DuelPause
extends VersusPanel
## THE PAUSE WINDOW — `Q` or `Esc` during a duel.
##
## The owner's playtest, 2026-09-03: *"When a player types Q or ESC keys
## during a duel, a menu should pop up with buttons: concede the duel (you
## lost), exit duel (return to duel config), return to main menu, exit
## game"*, then *"And another button: return to game. Pressing Q or ESC
## again would close the menu. The menu should be named Pause on top!"* —
## and *"This Q or ESC button menu should reuse the brown portraits window
## with buttons on the bottom."*
##
## So it is [VersusPanel]'s marble board with a title in the band above the
## wells and three buttons in the band below them (five until the owner's
## two rulings of 2026-12-08: see [constant ENTRIES]). It shows the two seats
## because that is the window the owner pointed at, and because a menu that
## can end the duel should say whose duel it is ending.
##
## `[QoL]`, and squarely so. The 1997 duel has no pause and no menu on any
## key: `Duel.hlp`'s topic **Territory** puts leaving behind **Concede**
## (*"You must confirm this decision"*) and **Minimize**, and `Esc` in the
## original is *"just like Cancel"* — which is why Esc keeps that job here
## whenever there is anything to cancel and only opens this window when
## there is not. Recorded in `docs/ROADMAP.md`.
##
## **PAUSE IS A PROMISE ABOUT TIME, not a label.** While this is up the
## duel behind it stands still: [DuelScreen] counts it as a modal, so the
## automatic pass cannot fire and no card, phase icon or territory answers
## a click, and [method DuelScreen._maybe_schedule_ai] neither arms the AI's
## pacing timer nor lets an already-armed one act. Unlike [DuelIntro], this
## window carries NO timer of its own — a menu that dismisses itself while
## you are reading it is worse than no menu.

## What the window was answered with. `RESUME` first, because it is the
## harmless one and it is what the focused button does.
enum Action { RESUME, CONCEDE, EXIT_DUEL, MAIN_MENU, QUIT, RESTART_TEST }

## The title, in the owner's own word, in the 59px band above the wells.
const TITLE := "Pause"

## EACH ACTION'S LABEL, by [enum Action] (`RESTART_TEST`'s is a test's,
## [constant TEST_ENTRIES]). The window shows THREE of them.
##
## THREE EVERYWHERE (the owner, twice on 2026-12-08). First, on a photo of
## this window: *"we have redundant buttons no?"* Five entries had two that
## did the same thing in most duels: in a Gauntlet `Exit duel` and `Return
## to main menu` asked the same question and went to the same place, and in
## an adventure `Exit duel` was `Concede` under another name. The owner's
## pick B left four, one leave named for where it goes. Then, the same day:
## *"I still think we dont need immediate exit game button. 3 is enough?
## Continue playing, concede duel (that means acknowledge loss) and quit to
## menu (main or specific)."* `Exit game` ended the program at once from the
## middle of a duel, and nothing needs it there: the game window's own
## close, the main menu's `Exit` and the other screens' menus already close
## the game. So every duel shows the same three places — `Return to game`,
## `Concede duel` and ONE LEAVE NAMED FOR WHERE IT GOES:
##  - Magic Battle's duels and matches: `Quit to battle menu`, the
##    `EXIT_DUEL` road (a match asks first);
##  - a Gauntlet's, an adventure's and a LAN table's: `Quit to main menu`,
##    the `MAIN_MENU` road (its holder's question, Ironman's among them).
## Both leaves say `Quit to`, in the owner's words, so the way out no longer
## reads like `Return to game`, the way back in. The holder says which
## ([member DuelScreen.pause_leave]); `Quit to battle menu` is the default,
## the duel that is the session. Magic Battle has no main-menu leave: the
## main menu is one click from Magic Battle.
##
## [enum Action] keeps its values, so `EXIT_DUEL` is the action of `Quit to
## battle menu` and of a test's `Quit and edit`. NO BUTTON SENDS `QUIT` since
## 2026-12-08, but it keeps its label and its road: `Exit game` titles the
## quit question the game window's close asks during an Ironman duel
## ([method DuelScreen._ask_to_leave]), and [method
## DuelScreen._on_pause_chosen] still answers `QUIT` for a caller that
## sends it.
const ENTRIES: Array[String] = [
	"Return to game",
	"Concede duel",
	"Quit to battle menu",
	"Quit to main menu",
	"Exit game",
]

## THE SAME WINDOW OVER A TEST (Magic Battle's `Test hands`, 2026-10-19):
## a test is not conceded, it is tried again or taken back to the bench, so
## Concede's place holds `Restart test` — the same position, the same seed,
## at once — and the leave's place holds `Quit and edit`, back to the Test
## hands screen with the position as it was: the test's leave, named for
## what it does — it quits the test and opens the bench to edit it (the
## owner, 2026-12-08: *"In test hands modify edit test to Quit and edit"*;
## it read `Edit test`, and its `Return to main menu` and `Exit game` went
## that day, as the duel's did). Same three places, same rects; [constant
## TEST_ACTIONS] is what each one answers.
const TEST_ENTRIES: Array[String] = [
	"Return to game",
	"Restart test",
	"Quit and edit",
]
const TEST_ACTIONS: Array[int] = [Action.RESUME, Action.RESTART_TEST,
	Action.EXIT_DUEL]

## The labels this window was built with (three of [constant ENTRIES], or
## [constant TEST_ENTRIES] over a test) and the action each answers.
var _labels: Array[String] = entries_for(Action.EXIT_DUEL)
var _actions: Array[int] = actions_for(Action.EXIT_DUEL)

## Where each entry sits on the 500x400 board, in the art's own
## coordinates. The wells end at y=251 and the seat names run to y=285, so
## the buttons have the band 290..395 to live in — WHICH A COLUMN OF THREE
## DOES NOT FIT: without the skin three 35px buttons are the whole 105px,
## with no gap between them. Measured on the screenshot, not on arithmetic
## alone. So the owner's mockup less its bottom row: the safe entry alone
## on top, centered, and `Concede duel` beside the leave under it, both rows
## pulled down to stand in the middle of the band.
##
## MEASURED, with the 1997 skin and without (2026-12-08): the widest leave,
## `Quit to battle menu`, needs 128px at the skin's 14px title face and
## 165px at the default 16px face a plain package wears (`Quit to main
## menu` is shorter), a sub-battle's `Concede sub-battle` 120 and 162. The
## middle row is 190 wide. Without the skin a stone button is 35px tall
## (30 with it), so the rows stand 45px apart and never touch.
const BUTTON_RECTS: Array[Rect2] = [
	Rect2(150, 300, 200, 30),
	Rect2(50, 345, 190, 30),
	Rect2(260, 345, 190, 30),
]

## An entry was pressed; the payload is an [enum Action]. The window does
## none of it itself — conceding, leaving and quitting are the screen's to
## do, which is also what lets a test read the choice without changing
## scene or killing the process.
signal chosen(action: int)

## The marble board the entries stand on ([method VersusPanel.build_panel]).
var _board: Control = null


## Build the board for [param config]; [param leave] is the duel's one way
## out ([member DuelScreen.pause_leave]): `EXIT_DUEL` (`Quit to battle
## menu`) or `MAIN_MENU` (`Quit to main menu`). A test always leaves by
## `Quit and edit`.
func build(config: DuelConfig, leave: int = Action.EXIT_DUEL) -> void:
	# No deck lines: the *"playing with <deck>"* band is where the buttons
	# go, and their two rows stand in it.
	var board := build_panel(config, TITLE, false)
	_board = board
	if config != null and config.is_test():
		_labels = TEST_ENTRIES
		_actions = TEST_ACTIONS
	else:
		_labels = entries_for(leave)
		_actions = actions_for(leave)
	var first: Button = null
	var buttons: Array[Button] = []
	for i in _labels.size():
		var rect: Rect2 = BUTTON_RECTS[i]
		var button := UiChrome.menu_button(_labels[i], rect.size, 14)
		button.position = rect.position
		button.size = rect.size
		button.pressed.connect(_press.bind(i))
		board.add_child(button)
		buttons.append(button)
		if _actions[i] == Action.RESUME:
			first = button
	_fence(buttons)
	# THE REFLEX PRESS IS THE HARMLESS ONE. `Return to game` holds focus,
	# so a player who opens this and hits Return goes back to the duel
	# rather than out of it. Focus is tree-wide, so this only works with
	# the window already added — the caller adds first, exactly as
	# [DuelIntro]'s `Go!` needs.
	if first != null and is_inside_tree():
		first.grab_focus()
	PadFocus.opened(self)


## The three actions of a duel whose one way out is [param leave] — anything
## but `MAIN_MENU` is Magic Battle's `EXIT_DUEL` — in [constant
## BUTTON_RECTS] order. No `QUIT` since 2026-12-08 ([constant ENTRIES]).
static func actions_for(leave: int) -> Array[int]:
	var out_door: int = Action.MAIN_MENU if leave == Action.MAIN_MENU else Action.EXIT_DUEL
	var out: Array[int] = [Action.RESUME, Action.CONCEDE, out_door]
	return out


## The three labels of [method actions_for] — what the window shows.
static func entries_for(leave: int) -> Array[String]:
	var out: Array[String] = []
	for action in actions_for(leave):
		out.append(ENTRIES[action])
	return out


## Each entry's neighbours on the board, by place in [constant
## BUTTON_RECTS]: above, below, and beside it (the one on its row, or
## itself alone on the top row) — wrapping at the edges ([method _fence]).
## With two rows, Up and Down both cross to the other one: from the lone top
## entry to the middle row's left, `Concede duel`, the first in reading
## order, and from either of the middle row back to the top.
const FOCUS_UP: Array[int] = [1, 0, 0]
const FOCUS_DOWN: Array[int] = [1, 0, 0]
const FOCUS_ACROSS: Array[int] = [0, 2, 1]


## THE KEYS STAY IN THE WINDOW (smoothness campaign 2026-12-07, duel 3).
## Godot hands the focus to the nearest control in an arrow's direction,
## wherever it is, so Down past the last row or Up from `Return to game`
## walked the focus ring out onto the table under the dim — the life
## total, the Situation Bar's Done, the cards (Tab walked those). Each
## entry now names its neighbours: the arrows move round the board and
## wrap at its edges, and Tab and Shift+Tab go round the three in order.
## [param buttons] in [constant BUTTON_RECTS] order.
static func _fence(buttons: Array[Button]) -> void:
	var count := buttons.size()
	if count != FOCUS_UP.size():
		return
	for i in count:
		var here := buttons[i]
		here.focus_neighbor_top = here.get_path_to(buttons[FOCUS_UP[i]])
		here.focus_neighbor_bottom = here.get_path_to(buttons[FOCUS_DOWN[i]])
		here.focus_neighbor_left = here.get_path_to(buttons[FOCUS_ACROSS[i]])
		here.focus_neighbor_right = here.get_path_to(buttons[FOCUS_ACROSS[i]])
		here.focus_next = here.get_path_to(buttons[(i + 1) % count])
		here.focus_previous = here.get_path_to(buttons[(i - 1 + count) % count])


## THE DUEL'S UI SCALE, handed in by the screen ([method
## DuelScreen._apply_ui_scale]) — the board grown about its centre, where
## it stands, so the dim still covers the whole table (0.50.65 bug
## campaign, k3-3: the Pause window stayed at 100% under a 150% Situation
## Bar). 500x400 at 150% is 750x600, inside the 800 logical rows every
## supported screen has. The switch itself lives only behind the duel
## screen's own options button, never here.
func set_ui_scale(value: float) -> void:
	if _board == null:
		return
	_board_scale = value
	_board.pivot_offset = SPLASH * 0.5
	_board.scale = Vector2(value, value)
	fit_board()   # never wider than an upright canvas (campaign 2026-12-18)


## The entry in place [param index] was pressed: its action, by the table
## this window was built with.
func _press(index: int) -> void:
	chosen.emit(_actions[index])


## For tests and the screenshot tour: the button labels, in order.
func button_labels() -> PackedStringArray:
	var out := PackedStringArray()
	for entry in _labels:
		out.append(entry)
	return out


## Press one entry by its label. Returns false when this window has no such
## button, so a caller can tell a miss from a no-op.
func press(label: String) -> bool:
	var index := _labels.find(label)
	if index < 0:
		return false
	_press(index)
	return true
