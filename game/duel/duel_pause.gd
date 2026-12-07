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
## wells and five buttons in the band below them. It shows the two seats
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

## The five entries, in [enum Action] order.
const ENTRIES: Array[String] = [
	"Return to game",
	"Concede duel",
	"Exit duel",
	"Return to main menu",
	"Exit game",
]

## THE SAME WINDOW OVER A TEST (Magic Battle's `Test hands`, 2026-10-19):
## a test is not conceded, it is tried again or taken back to the bench, so
## Concede's place holds `Restart test` — the same position, the same seed,
## at once — and `Exit duel` goes back to the Test hands screen with the
## position as it was, which is what "exit to the duel's config" means for
## a test. Same five places, same rects; [constant TEST_ACTIONS] is what
## each one answers.
const TEST_ENTRIES: Array[String] = [
	"Return to game",
	"Restart test",
	"Edit test",
	"Return to main menu",
	"Exit game",
]
const TEST_ACTIONS: Array[int] = [Action.RESUME, Action.RESTART_TEST,
	Action.EXIT_DUEL, Action.MAIN_MENU, Action.QUIT]

## The labels this window was built with ([constant ENTRIES], or
## [constant TEST_ENTRIES] over a test) and the action each answers.
var _labels: Array[String] = ENTRIES
var _actions: Array[int] = [Action.RESUME, Action.CONCEDE, Action.EXIT_DUEL,
	Action.MAIN_MENU, Action.QUIT]

## Where each entry sits on the 500x400 board, in the art's own
## coordinates. The wells end at y=251 and the seat names run to y=285, so
## the buttons have the band 290..394 to live in — WHICH A COLUMN OF FIVE
## DOES NOT FIT: five 30px rows plus gaps is 166px and there are 104.
## Measured on the screenshot, not on arithmetic alone. So: the safe entry
## alone on its own row, then two rows of two, widest label first.
const BUTTON_RECTS: Array[Rect2] = [
	Rect2(150, 291, 200, 30),
	Rect2(60, 325, 180, 30),
	Rect2(260, 325, 180, 30),
	Rect2(60, 359, 180, 30),
	Rect2(260, 359, 180, 30),
]

## An entry was pressed; the payload is an [enum Action]. The window does
## none of it itself — conceding, leaving and quitting are the screen's to
## do, which is also what lets a test read the choice without changing
## scene or killing the process.
signal chosen(action: int)

## The marble board the entries stand on ([method VersusPanel.build_panel]).
var _board: Control = null


func build(config: DuelConfig) -> void:
	# No deck lines: the *"playing with <deck>"* band is where the buttons
	# go, and five of them need all of it.
	var board := build_panel(config, TITLE, false)
	_board = board
	if config != null and config.is_test():
		_labels = TEST_ENTRIES
		_actions = TEST_ACTIONS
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
		if i == Action.RESUME:
			first = button
	_fence(buttons)
	# THE REFLEX PRESS IS THE HARMLESS ONE. `Return to game` holds focus,
	# so a player who opens this and hits Return goes back to the duel
	# rather than out of it. Focus is tree-wide, so this only works with
	# the window already added — the caller adds first, exactly as
	# [DuelIntro]'s `Go!` needs.
	if first != null and is_inside_tree():
		first.grab_focus()


## Each entry's neighbours on the board, by place in [constant
## BUTTON_RECTS]: above, below, and beside it (the one on its row, or
## itself alone on the top row) — wrapping at the edges ([method _fence]).
const FOCUS_UP: Array[int] = [3, 0, 0, 1, 2]
const FOCUS_DOWN: Array[int] = [1, 3, 4, 0, 0]
const FOCUS_ACROSS: Array[int] = [0, 2, 1, 4, 3]


## THE KEYS STAY IN THE WINDOW (smoothness campaign 2026-12-07, duel 3).
## Godot hands the focus to the nearest control in an arrow's direction,
## wherever it is, so Down past the last row or Up from `Return to game`
## walked the focus ring out onto the table under the dim — the life
## total, the Situation Bar's Done, the cards (Tab walked those). Each
## entry now names its neighbours: the arrows move round the board and
## wrap at its edges, and Tab and Shift+Tab go round the five in order.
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
	_board.pivot_offset = SPLASH * 0.5
	_board.scale = Vector2(value, value)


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
