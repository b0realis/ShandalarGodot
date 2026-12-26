extends Node
## THE PAD LAYER — autoload `PadControls`: the one place a controller is
## turned into the mouse the 1997 screens were written for.
##
## `[QoL]`, the twin of [TouchControls] (2026-09-27, the Steam Deck
## release: *"pad navigable duel"*). The original knew a keyboard and a
## two-button mouse; a pad's buttons reached the duel on 2026-09-18 as
## actions ([Controls]) with the ruling that a pad has no pointer and
## the table is played with a mouse, a finger, or a Steam Deck's
## trackpad. That left a Deck in its GAMEPAD layout — and any pad on a
## desk — unable to pick a card, and it left the shell, the Options and
## the setup screens as mouse-only rooms. So this layer types the mouse
## for the pad, the way the touch layer types it for the finger, and
## every screen keeps its mouse handler: the context menus, the card
## drag, the hover preview, the double-click auto-cast, the sliders,
## the scrollers.
##
## WHAT THE PAD DOES while the layer is active and awake:
##
##   - the LEFT STICK moves a pointer of this layer's own, drawn as an
##     arrow above everything ([constant LAYER]); the OS pointer is
##     hidden meanwhile so there is one arrow on the screen, not two;
##   - the D-PAD hops the pointer to the nearest card or button in
##     that direction ([method _hop]) — the way a console menu walks,
##     but over the whole table, the hand and the Situation Bar alike.
##     It lands on the part of the target that is SEEN ([method _aim],
##     2026-09-28): a hand card under the next in the stack shows only
##     its band, and the band is where the pointer goes — so UP and
##     DOWN walk the stack one card at a time and LEFT and RIGHT leave
##     it, the piles in the Situation Bar are targets too, and *"left
##     does not work"* is no longer a thing the second playtest sees;
##   - [constant CLICK_BUTTON] (A) is the left mouse button — pressed
##     while it is held, so a stick under a held A is a drag, and a
##     second press within [constant DOUBLE_CLICK_MS] is the double-click
##     that auto-casts a hand card;
##   - [constant MENU_BUTTON] (LB) is the right mouse button — the
##     1997 mini-menus on a card, the territory, the life box;
##   - the TRIGGERS are the two mouse buttons again, RT the left and LT
##     the right ([constant TRIGGERS], 2026-09-28) — a trigger pulled
##     past [constant TRIGGER_PULL] is the button down, let out under
##     [constant TRIGGER_LET] it is up, and the band between the two
##     keeps a finger resting on the edge from clicking twice. For the
##     Steam Deck whose right trackpad is the mouse: the trackpad puts
##     the pointer on a card and the trigger under the same hand clicks
##     it, the way the Deck's own desktop works;
##   - the RIGHT STICK is the wheel, [constant WHEEL_RATE] notches a
##     second at full tilt, for the Options panel, the log and the deck
##     builder's grid.
##
## While a mini-menu (a [PopupMenu] — an embedded window) is open, the
## engine forwards the pad to it before this layer sees anything: its
## D-pad walks the entries and A picks one, the way every console menu
## does; the pointer waits. That includes the RELEASE of the very press
## that opened it (2026-09-29): an [OptionButton] opens its menu on the
## press, so an A on the Magic Battle deck list hands the menu the pad
## while A is still down, and the A up never reaches this layer. The
## layer lets that button go itself when its press opened a focused
## window ([method _window_took_press]) — otherwise the next A would be
## read as a second pad's copy of a press still down and be dropped.
##
## ONE PRESS IS ONE PRESS (2026-09-28, the second Steam Deck playtest:
## *"when i click on the graveyard it just flashes"*). Steam Input can
## send a game two copies of one gesture — the first playtest's layout
## sent Escape beside pad B, and a layout that sends a mouse click
## beside A, or a second pad beside the first, opens a pile with one
## copy and closes it with the other. So a real mouse press of a button
## within [constant DOUBLED_MS] of this layer's own press of it is eaten
## (and its release with it), this layer's press within that of a real
## one is skipped, and a pad button already down is not pressed again
## by another device ([member _pad_down]).
##
## A MOUSE'S CLICK WITHOUT ITS MOTION IS THE ARROW'S (2026-12-23, the
## shared Steam Deck layout, `packaging/handhelds/`): there R2 and L2 are
## real mouse clicks, for the trackpad that points and to drag with. The
## stick or the D-pad has the pointer, the mouse has not moved since - and
## its click used to land where the trackpad was left, under a hidden OS
## pointer. The player sees one arrow, so the click is on it
## ([method _arrow_press]).
##
## THE D-PAD WALKS WHERE A SCREEN WALKS (campaign 2026-11-26, a player:
## *"All the controller configuration options seem to be related to the
## actual games of Magic, not moving around the Shandalar world map"*; the
## owner: *"lets implement full controller support"*). On the adventure's
## free world, and on a dungeon's board while the hero is free to step, a
## hop to the nearest button is not what a D-pad is for: there it TYPES THE
## ARROW KEYS — down while the button is held, up when it is let go — so
## the hero walks by the keys' own code (`WorldScreen._press_walk`,
## `DungeonPane._held_way`): held is step by step, two directions a
## diagonal, let go stops, the same pace, food and clocks; no second
## walker exists. ONE PREDICATE decides, [method dpad_walks]: a screen
## that walks joins [constant WALK_GROUP] and answers `pad_dpad_walks()`
## — true only while nothing that takes buttons is open on it. As soon as
## a pane, a menu or a question is up the D-pad hops again; a direction
## held across that change is let go as a key whenever the pad lets it go
## ([member _dpad_keys]), so no arrow key is ever left down. The left
## stick stays the pointer and A the click (a click on the land walks
## there, the way found).
##
## A CONTROL THAT KNOWS ITS OWN WAY GUIDES THE HOP (campaign 2026-12-20,
## fpad; the owner: *"The gamepad's D-pad doesn't step onto the fan's ‹ ›
## tabs or its grip"*). The nearest-ahead hop cannot read the fan of cards
## ([FanHand]): its sliding row's cards overlap so tightly that the hop
## skipped two at a time, its two rows were crossed at random, and its tabs
## and grip are INTERNAL children, which a walk of the tree's children
## never meets. So a control may stand in [constant GUIDE_GROUP] — the
## Help's pattern for the shoulders, a group and a method — and answer two
## questions: [constant STOPS_METHOD], the internal controls that are hop
## targets too ([method _targets]); and [constant GUIDE_METHOD], given what
## is under the pointer and the way, the control the hop goes to — or the
## guide itself, and the plain hop leaves it, or null, and the hop is the
## plain one ([method _guided]). The fan answers only for its own pieces;
## every other screen hops as it did.
##
## A HOP ALWAYS FINDS WHAT CAN BE SEEN (campaign 2026-12-26; a player: the
## controller *"sometimes fails to recognize where the pointer is, leading to
## soft locks needing to use analog stick"*). Five ways the D-pad could go
## dead until the stick moved the pointer, all closed:
##   - only the six nearest targets were tried, so a window over a full table
##     used them up on the covered cards under it: now every one ahead is,
##     the near cone first and then the wide one ([method _hop]);
##   - a TOOLTIP is a window to the engine and never times out: resting on a
##     button half a second laid one over its neighbour, which the hop then
##     read as covered ([method _clear_tips]);
##   - a mouse event that moved nothing took the pointer back to where the
##     mouse lay ([constant MOUSE_SLOP]);
##   - text fields, lists, tables, tabs and scrolling texts were no targets
##     at all ([method _listens]; their rows are walked by [PadRows]);
##   - on nothing, with nothing ahead, a press did nothing: now it goes to
##     the nearest target, whichever way that is. From ON a target it still
##     stays, for there the player sees where they are.
## And a window that opens takes the pointer to the button it gives the
## focus, when the pointer rests on nothing ([method _follow]); a direction
## HELD hops on ([constant REPEAT_AFTER]).
##
## Every other button passes through untouched to the duel's own
## actions: B cancels, X is Done, Y the bar's second button (Skip or
## Cancel), L3 the hand, Start the pause menu, Back the log, and RB — [Controls] `duel_space`, "the one button" — presses
## whatever the Situation Bar's only button is, which is how a turn is
## advanced with the pad (*"one button dedicated to advance game
## stage"*). A is no longer that button by default: on a pad A is the
## click, on the keyboard Space still is the one button.
##
## WHY THE ENGINE'S OWN FOCUS WALK IS NOT USED for the table. Godot's
## `ui_left/right/up/down` already move a focus ring between [Button]s
## on a D-pad, and every [MiniCard] IS a Button. But a focus is a
## keyboard thing: a focused card answers Space and Enter with a press
## ([BaseButton] and `ui_accept`), which takes the Spacebar rule off the
## table for as long as the ring sits on a card, and a ring has no
## right button, no drag and no wheel. A pointer has all of them and
## costs the keyboard nothing. The focus walk is still what the pad
## drives when this layer is OFF, and what the arrows drive always —
## the shell, the Options, the setup screen and the gauntlet's startup
## window give their first button the focus for exactly that.
##
## WHEN IT IS ACTIVE — one stored value, `pad_pointer`, three states,
## on the Options screen's `Display:` rows and in [Settings]:
##
##   - `auto` (the default): active while a controller is connected
##     ([method Input.get_connected_joypads]), and re-read whenever one
##     arrives or leaves. A desk with no pad never turns it on; a Steam
##     Deck in a keyboard-and-mouse layout shows the game no pad and
##     never turns it on either — Steam Input is the pointer there;
##   - `on`: active regardless;
##   - `off`: never — the pad's buttons still reach the duel's actions,
##     and its D-pad the engine's focus walk.
##
## ACTIVE IS NOT AWAKE. An active layer draws nothing and hides nothing
## until the pad is touched: the first stick, D-pad, trigger, A or LB
## wakes it, the arrow appears where the mouse was if the mouse moved
## since the pad last had the pointer — a Deck's trackpad put it on a
## card, and the trigger must click THAT card — or else where the focus
## is (the shell's first button), or else where the mouse last was; and
## the OS pointer goes. A real mouse motion puts it back to sleep at
## once — the arrow goes, the OS pointer returns — so a desk with an idle
## pad beside the mouse sees nothing of this layer, and a Deck that
## swaps between trackpad and stick has one pointer at a time.
##
## INERT MEANS INERT. Not active: no input processed, no frame, no
## state. Mouse and keyboard play is the stream it was before this file
## existed, and the keyboard is never touched even when active.
##
## WHY EVERYTHING IS PUSHED FROM `_process` AND NOT FROM `_input`: the
## reason [TouchControls] gives. The pad event is recorded at `_input`
## and marked handled — so the engine's `ui_accept` never presses a
## focused button under a pad A, and its focus walk never runs under a
## D-pad while a pointer is what the D-pad moves — and the mouse events
## are pushed at the top of the next `_process`, one frame later.
## Stick and wheel are integrated there from the last axis values seen.

## The [Settings] key and its three values.
const KEY := "pad_pointer"
const AUTO := "auto"
const ON := "on"
const OFF := "off"

## The `device` stamped on every event this layer pushes — like
## [constant TouchControls.SYNTH_DEVICE], neither the engine's emulation
## (-1) nor a real pointer's small id, and not the touch layer's either.
const SYNTH_DEVICE := 4097
## The left mouse button on the pad, and the right.
const CLICK_BUTTON := JOY_BUTTON_A
const MENU_BUTTON := JOY_BUTTON_LEFT_SHOULDER
## The triggers as the same two buttons: RT the left, LT the right.
const TRIGGERS := {
	JOY_AXIS_TRIGGER_RIGHT: MOUSE_BUTTON_LEFT, JOY_AXIS_TRIGGER_LEFT: MOUSE_BUTTON_RIGHT,
}
## A trigger is down once pulled this far, and up again only under this.
const TRIGGER_PULL := 0.5
const TRIGGER_LET := 0.3
## A stick this far from centre is resting.
const DEADZONE := 0.25
## Pointer speed at full tilt, pixels a second, over a squared curve so
## the first quarter of the travel is fine work.
const SPEED := 1100.0
## Wheel notches a second at full tilt of the right stick.
const WHEEL_RATE := 12.0
## A second A within this many milliseconds and pixels is a double-click.
const DOUBLE_CLICK_MS := 300
const DOUBLE_CLICK_SLOP := 12.0
## A real mouse press of a button this close to this layer's own press
## of it is Steam's copy of the same gesture (the duel's own rule for
## its actions, [constant DuelScreen.DOUBLED_MS]).
const DOUBLED_MS := 100
## A control that is a hop target whatever it is — the graveyard and
## exile plates, [TextureRect]s with a click of their own.
const TARGET_META := "pad_target"
## The value of that mark on a rail between two parts of a screen: the
## Phase Bar's cells and the Combat Bar's, a hop's stop on the way in from
## the window's edge (Right from the sidebar) and passed over on the way out
## (Left from the table is the sidebar, not one cell of sixteen beside every
## card), unless nothing else lies that way.
const EDGE := "edge"
## A D-pad hop: how far sideways a target may sit before the cone
## widens with distance.
const SNAP_CONE := 160.0
## A direction held hops again after this many seconds, and then this often.
const REPEAT_AFTER := 0.4
const REPEAT_EVERY := 0.11
## The mouse takes the pointer back once it is this far from where it lay
## when the pad took it: a system repeats a mouse's place without a move
## (a window opened under it), and a desk or a thumb at rest trembles.
const MOUSE_SLOP := 3.0
## The wheel notches one D-pad press turns a page of words by.
const READ_NOTCHES := 3
## The canvas layer the arrow is drawn on: above the fullscreen card
## reader (100), the skin's drop veil (128) and the engine's own windows,
## which it draws on 1024 (its SUBWINDOW_CANVAS_LAYER): at 900 the arrow went
## behind a file box, a mini-menu and every tooltip (campaign 2026-12-26).
const LAYER := 1100
## The four D-pad buttons and the way each hops.
const HOPS := {
	JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
}

## The group of the screens that walk a hero by the arrow keys, and the
## method each answers ([method dpad_walks]).
const WALK_GROUP := "pad_dpad_walkers"
const WALK_METHOD := "pad_dpad_walks"
## The arrow key each D-pad button types while a screen walks.
const WALK_KEYS := {
	JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
}

## The group of the screens that turn pages with the shoulder buttons
## (the Help), and the method each answers ([method shoulders_page]):
## there LB is no right click — nothing on a page has one — but "the page
## before", as RB is "the next".
const PAGE_GROUP := "pad_shoulder_pagers"
const PAGE_METHOD := "pad_shoulders_page"

## The group of the controls that guide a D-pad hop over themselves (the fan
## of cards), and the two methods each answers: its internal hop targets
## (`pad_stops() -> Array[Control]`), and where a hop goes from what is under
## the pointer (`pad_guide(here: Control, dir: Vector2) -> Control`: itself
## for "off me", null for "not mine"). See the class doc and [method _guided].
const GUIDE_GROUP := "pad_hop_guides"
const GUIDE_METHOD := "pad_guide"
const STOPS_METHOD := "pad_stops"

## Every event this layer pushes, in order — for tests and for anyone
## curious. Ours only.
signal synthesized(event: InputEvent)

var _active := false
var _awake := false
## Where the pointer is, in the viewport's own coordinates.
var _pointer := Vector2.ZERO
## The last value seen on each of the four stick axes: the strongest of
## every pad's ([member _tilts]).
var _axes: Array[float] = [0.0, 0.0, 0.0, 0.0]
## The last value of every stick and trigger, by device and then by axis. Two
## devices can tell of one stick — Steam's virtual pad beside the real one —
## and the one at rest must not let go what the other holds.
var _tilts := {}
## Pad events recorded at `_input`, spent at `_process` (see the doc).
var _queue: Array[Dictionary] = []
## A synthesized press is outstanding.
var _left_held := false
var _right_held := false
## Which triggers are pulled, by axis.
var _trigger_down := {JOY_AXIS_TRIGGER_RIGHT: false, JOY_AXIS_TRIGGER_LEFT: false}
## The pad buttons of ours that are down, by button index — over every
## device, so a second pad reporting the same press is not a second press.
var _pad_down := {}
## Which device pressed each of those, by button index — what [method
## _stale_press] asks [Input] about.
var _pad_device := {}
## When this layer last pressed each mouse button, and when a real mouse
## last did; and whether the real release of a button is owed to an
## eaten real press.
var _synth_ms := {MOUSE_BUTTON_LEFT: -1000000, MOUSE_BUTTON_RIGHT: -1000000}
var _real_ms := {MOUSE_BUTTON_LEFT: -1000000, MOUSE_BUTTON_RIGHT: -1000000}
var _eat_release := {MOUSE_BUTTON_LEFT: false, MOUSE_BUTTON_RIGHT: false}
## The mouse moved since the pad last had the pointer: the next wake
## is where the mouse is, not where the focus is.
var _mouse_fresh := false
## Where the real mouse last was ([constant Vector2.INF]: not seen yet), and
## the real releases owed to presses clicked on the arrow instead.
var _mouse_at := Vector2.INF
var _arrow_release := {MOUSE_BUTTON_LEFT: false, MOUSE_BUTTON_RIGHT: false}
var _last_click_ms := -1000000
var _last_click_pos := Vector2.ZERO
## Fraction of a wheel notch the right stick has earned.
var _wheel_accum := 0.0
## The arrow keys this layer holds down for the D-pad, by pad button
## ([method dpad_walks]): each is let go when its button is, whatever is on
## the screen by then.
var _dpad_keys := {}
## The direction held, by its pad button (-1: none), and the seconds until it
## hops again ([constant REPEAT_AFTER]).
var _hop_button := -1
var _hop_wait := 0.0
## The control the focus went to while the pad had the pointer, not looked at
## yet ([method _follow]).
var _focused: WeakRef = null
## The windows' watch ([method _watch_windows]) and whether the last frame
## read the pad itself ([method _poll]).
var _watch: Timer = null
var _guest: Guest = null
var _polled := false
var _layer: CanvasLayer = null
var _arrow: Arrow = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	add_child(_layer)
	_arrow = Arrow.new()
	_arrow.visible = false
	_layer.add_child(_arrow)
	set_process_input(false)
	set_process(false)
	Input.joy_connection_changed.connect(_on_pads_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	# B closes the engine's own windows as Escape does (campaign 2026-12-26):
	# their action knew only the key, so B did nothing in a file box. With the
	# pointer off too.
	var close := InputEventJoypadButton.new()
	close.device = -1
	close.button_index = JOY_BUTTON_B
	if not InputMap.action_has_event(&"ui_close_dialog", close):
		InputMap.action_add_event(&"ui_close_dialog", close)
	apply_settings()


# ------------------------------------------------------------ the switch --

## What the file asks for: `auto`, `on` or `off`.
static func wanted() -> String:
	return Settings.pad_pointer()


## The stored setting, resolved against the hardware.
static func should_be_active() -> bool:
	match wanted():
		ON:
			return true
		OFF:
			return false
		_:
			return not Input.get_connected_joypads().is_empty()


## Put the stored setting into effect. Idempotent, and silent
## everywhere — a headless run with no pad resolves `auto` to off.
func apply_settings() -> void:
	set_active(should_be_active())


## The Options row's own setter: store, then apply — the file and the
## layer cannot disagree.
func choose(mode: String) -> void:
	Settings.set_value(KEY, mode)
	apply_settings()


func is_active() -> bool:
	return _active


## Awake: the arrow is on the screen and the pad owns the pointer.
func is_awake() -> bool:
	return _awake


## Whether [param event] is this layer's to spend: the layer is active
## and the event is one of the buttons it types the mouse with (A, LB, the
## D-pad), a stick or a trigger. A screen that reads the pad itself — the
## card reader, the Help screen's page turns, the Options screen's `Press
## the controller button` — leaves these alone, so the pointer still moves
## and clicks over it and no press or release is lost to it (bug campaign
## 2026-10-12).
func owns(event: InputEvent) -> bool:
	if not _active:
		return false
	if event is InputEventJoypadButton:
		var button := (event as InputEventJoypadButton).button_index
		if button == MENU_BUTTON and shoulders_page():
			return false
		return button == CLICK_BUTTON or button == MENU_BUTTON or HOPS.has(button)
	if event is InputEventJoypadMotion:
		var axis := (event as InputEventJoypadMotion).axis
		return TRIGGERS.has(axis) or (axis >= JOY_AXIS_LEFT_X and axis <= JOY_AXIS_RIGHT_Y)
	return false


## Where the layer's pointer is.
func pointer() -> Vector2:
	return _pointer


func set_active(on: bool) -> void:
	if on == _active:
		return
	if not on:
		_let_go()
		_sleep()
		_queue.clear()
		_tilts.clear()
		_axes = [0.0, 0.0, 0.0, 0.0]
		_wheel_accum = 0.0
		for axis in _trigger_down:
			_trigger_down[axis] = false
		_pad_down.clear()
		_hop_button = -1
		_focused = null
	for button in _eat_release:
		_eat_release[button] = false
		_arrow_release[button] = false
		_synth_ms[button] = -1000000
		_real_ms[button] = -1000000
	_mouse_fresh = false
	_active = on
	set_process_input(on)
	set_process(false)          # on demand: `_take` starts it
	_watch_windows(on)
	# The board of keys watches the focus for the pad ([method _offer_keys]).
	var board := get_node_or_null(^"/root/ScreenKeyboard")
	if board != null and board.has_method(&"apply_settings"):
		board.apply_settings()


func _on_pads_changed(device: int, connected: bool) -> void:
	# Named in the log, for a playtest report: which pad Steam Input
	# shows the game says which of its layouts is in force. On stderr
	# (0.60.13 bug campaign, h4-4): this autoload runs in every tool too,
	# and a tool's stdout is its report — the MCP server reads it as one
	# JSON object, which this line after it broke on every Steam Deck.
	printerr("pad %d %s: %s" % [device, "connected" if connected else "gone",
		Input.get_joy_name(device) if connected else "-"])
	# A PAD GONE mid-press owes no release — but only one that went (hunt
	# of 2026-10-21): this ran on a pad ARRIVING too (a second pad, Steam
	# Input making its virtual one), and a held A's release was then read
	# as "a release owed nothing", so the left button stayed down.
	if not connected:
		_pad_down.clear()
		_forget_the_pad()
	apply_settings()


## A PAD THAT LEAVES SENDS NOTHING MORE (bug campaign 2026-10-12): no
## axis back to rest, no button up — the engine only says it is gone. A
## layer that stays active (`on`, or a second pad still there) would drive
## the pointer for ever on the last tilt and hold a left button down. So
## what the pad was doing is let go of here: the buttons it held (the
## screen under them is told), the sticks, the triggers, the wheel's
## fraction and anything not yet spent.
func _forget_the_pad() -> void:
	_queue.clear()
	_hop_button = -1
	_tilts.clear()
	_let_go()
	_axes = [0.0, 0.0, 0.0, 0.0]
	_wheel_accum = 0.0
	for axis in _trigger_down:
		_trigger_down[axis] = false
	_pad_device.clear()


## ANOTHER PROGRAM TOOK THE SCREEN (a Deck's overlay, Alt+Tab) with a stick
## tilted or a button held: what comes next may never reach the game, so
## nothing stays held (campaign 2026-12-26), as when a pad leaves.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _active:
		_pad_down.clear()
		_forget_the_pad()


# ---------------------------------------------------------------- input --

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		if event.device == SYNTH_DEVICE:
			return
		if event is InputEventMouseButton and _doubled_real(event as InputEventMouseButton):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and _arrow_press(event as InputEventMouseButton):
			_take()
			return
		if event is InputEventMouseMotion and _awake and _mouse_still(event as InputEventMouseMotion):
			_queue.append({"kind": "rest"})
			_take()
			return
		# A real pointer moved or clicked: it is the pointer now, and
		# the next wake starts where it left it.
		_pointer = event.position
		_mouse_at = event.position
		_mouse_fresh = true
		_sleep()
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		var ours := jb.button_index == CLICK_BUTTON or jb.button_index == MENU_BUTTON \
			or HOPS.has(jb.button_index)
		if not ours:
			return              # the duel's own buttons: not ours to touch
		if jb.button_index == MENU_BUTTON and not _pad_down.get(MENU_BUTTON, false) and shoulders_page():
			return              # a screen of pages: LB turns one back there
		if jb.pressed == _pad_down.get(jb.button_index, false):
			if not (jb.pressed and _stale_press(jb)):
				_take()         # a second pad's copy of a press, or a release owed nothing
				return
			# A press this layer still holds although the pad let it go —
			# its release went to someone else. Let go of it, then press.
			_pad_down[jb.button_index] = false
			_queue_release(jb.button_index)
		_pad_down[jb.button_index] = jb.pressed
		_pad_device[jb.button_index] = jb.device
		if jb.button_index == CLICK_BUTTON:
			_queue.append({"kind": "click", "button": MOUSE_BUTTON_LEFT, "pressed": jb.pressed})
		elif jb.button_index == MENU_BUTTON:
			_queue.append({"kind": "click", "button": MOUSE_BUTTON_RIGHT, "pressed": jb.pressed})
		elif _dpad_keys.has(jb.button_index):
			if not jb.pressed:
				# The arrow it typed, let go — whatever opened meanwhile.
				_queue.append({"kind": "key", "code": _dpad_keys[jb.button_index], "pressed": false})
				_dpad_keys.erase(jb.button_index)
		elif jb.pressed and dpad_walks():
			_dpad_keys[jb.button_index] = WALK_KEYS[jb.button_index]
			_queue.append({"kind": "key", "code": WALK_KEYS[jb.button_index], "pressed": true})
		elif jb.pressed:
			_queue.append({"kind": "hop", "dir": HOPS[jb.button_index]})
			_hop_button = jb.button_index
			_hop_wait = REPEAT_AFTER
		if not jb.pressed and jb.button_index == _hop_button:
			_hop_button = -1
		_take()
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if TRIGGERS.has(jm.axis):
			_trigger(jm.axis, _strongest(jm))
		elif jm.axis >= JOY_AXIS_LEFT_X and jm.axis <= JOY_AXIS_RIGHT_Y:
			_axes[jm.axis] = _strongest(jm)
			_take()


## [param jm] noted for its own device, and its axis as the pads hold it
## together: the furthest from rest ([member _tilts]).
func _strongest(jm: InputEventJoypadMotion) -> float:
	var own: Dictionary = _tilts.get_or_add(jm.device, {})
	own[jm.axis] = jm.axis_value
	var held := 0.0
	for device: int in _tilts:
		var value: float = (_tilts[device] as Dictionary).get(jm.axis, 0.0)
		if absf(value) > absf(held):
			held = value
	return held


## A trigger crossing [constant TRIGGER_PULL] on the way in is a mouse
## button going down, crossing [constant TRIGGER_LET] on the way out is
## it coming up; the rest of its travel is nothing, and stays nobody's.
func _trigger(axis: int, value: float, taken := true) -> void:
	var was: bool = _trigger_down[axis]
	var now := value > TRIGGER_LET if was else value >= TRIGGER_PULL
	if now == was:
		return
	_trigger_down[axis] = now
	_queue.append({"kind": "click", "button": TRIGGERS[axis], "pressed": now})
	if taken:
		_take()


## THE BACKSTOP FOR A RELEASE THIS LAYER NEVER SAW (bug campaign
## 2026-10-12). A screen that reads the pad before the autoloads do — the
## card reader did, eating A's release — leaves [member _pad_down] saying
## "down" after the pad let go, and the next press would be dropped as a
## second pad's copy. [Input] saw the release whoever ate it: a press is
## stale when it comes from the very pad that pressed it (no pad presses
## twice without letting go), or when that pad no longer holds it.
func _stale_press(jb: InputEventJoypadButton) -> bool:
	var device: int = _pad_device.get(jb.button_index, jb.device)
	return device == jb.device or not Input.is_joy_button_pressed(device, jb.button_index)


## The release a stale press is owed, queued ahead of the new press.
func _queue_release(button: int) -> void:
	if button == CLICK_BUTTON:
		_queue.append({"kind": "click", "button": MOUSE_BUTTON_LEFT, "pressed": false})
	elif button == MENU_BUTTON:
		_queue.append({"kind": "click", "button": MOUSE_BUTTON_RIGHT, "pressed": false})


## A real mouse button: Steam's copy of a press this layer made within
## [constant DOUBLED_MS] — eaten, and the release that answers it owed
## the same; else a real press of its own, remembered so this layer's
## copy of THAT can be skipped ([method _spend]).
func _doubled_real(mb: InputEventMouseButton) -> bool:
	if not _eat_release.has(mb.button_index):
		return false
	if mb.pressed:
		if Time.get_ticks_msec() - _synth_ms[mb.button_index] <= DOUBLED_MS:
			_synth_ms[mb.button_index] = -1000000     # one copy per press
			_eat_release[mb.button_index] = true
			return true
		_real_ms[mb.button_index] = Time.get_ticks_msec()
		return false
	if _eat_release[mb.button_index]:
		_eat_release[mb.button_index] = false
		return true
	return false


## A real click while the pad has the pointer, from a mouse that has not
## moved since (the class doc): queued as a click on the arrow, and its
## release with it. Not one that already is on the arrow, nor one from
## elsewhere - a finger's tap points for itself. [method _doubled_real] has
## noted the press, so the pad's own copy of it is still skipped.
func _arrow_press(mb: InputEventMouseButton) -> bool:
	if not _arrow_release.has(mb.button_index) or mb.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if mb.pressed:
		if not _awake or mb.position.distance_to(_mouse_at) > MOUSE_SLOP or mb.position.distance_to(_pointer) <= 1.0:
			return false
		_arrow_release[mb.button_index] = true
	elif _arrow_release[mb.button_index]:
		_arrow_release[mb.button_index] = false
	else:
		return false
	_queue.append({"kind": "click", "button": mb.button_index, "pressed": mb.pressed, "mouse": true})
	return true


## A mouse's event that moved nothing while the pad has the pointer: the
## system telling its place again. [member _mouse_at] stays as it was, so a
## slow move adds up and is one after [constant MOUSE_SLOP]. A finger (the
## engine's mouse from touch) always means its place.
func _mouse_still(motion: InputEventMouseMotion) -> bool:
	return motion.device != InputEvent.DEVICE_ID_EMULATION and _mouse_at.is_finite() \
		and motion.position.distance_to(_mouse_at) <= MOUSE_SLOP


## Ours now: handled, and spent next frame.
func _take() -> void:
	get_viewport().set_input_as_handled()
	set_process(true)


func _process(delta: float) -> void:
	flush(delta)


## Spend everything recorded since the last frame, then the sticks.
## Tests call this to skip the frame's wait; the game never needs to.
func flush(delta := 1.0 / 60.0) -> void:
	# A window of the engine's own has the pad: read the sticks and the
	# triggers off the pad itself ([method _poll]) — and once more as it
	# closes, for the stick's way back to rest went to the window too.
	var window := _focused_window() if _active else null
	var fenced := _fenced()
	if (window != null or _polled) and not fenced:
		_polled = window != null
		_poll()
		_visit(window)
	var pending := _queue
	_queue = []
	for intent in pending:
		_spend(intent)
	if not fenced:
		_repeat(delta)
		_stick(delta)
		_wheel_stick(delta)
		_follow()
	if _queue.is_empty() and _sticks_rest() and window == null and _hop_button < 0 and _focused == null:
		set_process(false)


## A DIRECTION HELD HOPS ON, as in every console's menu: a long list is one
## press. Not once a mini-menu has the pad (its release goes
## there), nor where the D-pad walks the hero, nor when the pad says it is up
## already.
func _repeat(delta: float) -> void:
	if _hop_button < 0:
		return
	if not Input.is_joy_button_pressed(_pad_device.get(_hop_button, 0), _hop_button as JoyButton) \
			or _menu_has_pad() or dpad_walks():
		_hop_button = -1
		return
	_hop_wait -= delta
	if _hop_wait <= 0.0:
		_hop_wait = REPEAT_EVERY
		_hop(HOPS[_hop_button])


## THE POINTER STANDS STILL WHILE THE COMPUTER THINKS (the robustness
## campaign of 2026-12-16, rthreads-2). The fence over the input ([ThinkGate],
## the root's child `ThinkFence`) keeps the sticks' moves, so the tilt read
## before it stayed in [member _axes]: the pointer went on sliding after
## the stick was let go, A then clicked where it had slid to, and the right
## stick's wheel turned on. While a fence stands the sticks and the pad's
## own reading are left alone; its replay brings [member _axes] up to date.
## Found through the tree by name: this autoload names no duel class.
func _fenced() -> bool:
	return is_inside_tree() and get_tree().root.get_node_or_null(^"ThinkFence") != null


func _spend(intent: Dictionary) -> void:
	match String(intent["kind"]):
		"key":
			_key(intent["code"], intent["pressed"])
		"point":
			var target: Variant = intent["target"]
			if is_instance_valid(target) and (target as Control).is_visible_in_tree():
				_wake()
				_hover(_aim(target as Control))
		"hop":
			_wake()
			_hop(intent["dir"])
		"rest":
			# The engine read the still mouse's place before this layer did.
			if _awake:
				_hover(_pointer)
		"click":
			var button: int = intent["button"]
			var pressed: bool = intent["pressed"]
			if pressed:
				var now := Time.get_ticks_msec()
				if not intent.get("mouse", false) and now - _real_ms[button] <= DOUBLED_MS:
					_real_ms[button] = -1000000        # one copy per press
					return      # the mouse's copy of this press clicked already
				if not intent.get("mouse", false):
					_synth_ms[button] = now
				_wake()
				var double := false
				if button == MOUSE_BUTTON_LEFT:
					double = now - _last_click_ms <= DOUBLE_CLICK_MS \
						and _pointer.distance_to(_last_click_pos) <= DOUBLE_CLICK_SLOP
					# A third press is a fresh first, not another double.
					_last_click_ms = -1000000 if double else now
					_last_click_pos = _pointer
					_left_held = true
				else:
					_right_held = true
				var open := _open_windows()
				_button(button, true, _pointer, double)
				if _window_took_press(open):
					_hand_over(button)
					_show_arrow()
				if button == MOUSE_BUTTON_LEFT:
					_offer_keys()
			elif button == MOUSE_BUTTON_LEFT and _left_held:
				_left_held = false
				_button(button, false, _pointer, false)
			elif button == MOUSE_BUTTON_RIGHT and _right_held:
				_right_held = false
				_button(button, false, _pointer, false)


## The left stick: the pointer moves at [constant SPEED] times the
## square of the tilt beyond the deadzone, clamped to the window.
func _stick(delta: float) -> void:
	var tilt := Vector2(_axes[JOY_AXIS_LEFT_X], _axes[JOY_AXIS_LEFT_Y])
	var amount := tilt.length()
	if amount < DEADZONE:
		return
	_wake()
	var eased := (amount - DEADZONE) / (1.0 - DEADZONE)
	var step := tilt.normalized() * eased * eased * SPEED * delta
	var view := get_viewport().get_visible_rect()
	var next := (_pointer + step).clamp(view.position, view.end)
	if next != _pointer:
		_motion(next, next - _pointer)


## The right stick, up and down: the wheel, at the pointer.
func _wheel_stick(delta: float) -> void:
	var tilt: float = _axes[JOY_AXIS_RIGHT_Y]
	if absf(tilt) < DEADZONE:
		_wheel_accum = 0.0
		return
	_wake()
	var eased := (absf(tilt) - DEADZONE) / (1.0 - DEADZONE)
	_wheel_accum += eased * WHEEL_RATE * delta
	var notch := MOUSE_BUTTON_WHEEL_DOWN if tilt > 0.0 else MOUSE_BUTTON_WHEEL_UP
	while _wheel_accum >= 1.0:
		_wheel_accum -= 1.0
		_wheel(notch, _pointer)


func _sticks_rest() -> bool:
	for value in _axes:
		if absf(value) >= DEADZONE:
			return false
	return true


# ------------------------------------------------------- awake / asleep --

## The pad has the pointer: the arrow goes where the mouse left it if
## the mouse moved since the pad last had it, else where the focus is,
## else where the mouse last was; and the OS pointer is hidden.
func _wake() -> void:
	if _awake:
		return
	_awake = true
	var view := get_viewport().get_visible_rect()
	var owner := get_viewport().gui_get_focus_owner()
	if _mouse_fresh and view.has_point(_pointer):
		pass                    # `_input` kept it where the mouse went
	elif owner != null and owner.is_visible_in_tree():
		_pointer = _on_screen(owner).get_center()
	else:
		var mouse := get_viewport().get_mouse_position()
		_pointer = mouse if view.has_point(mouse) else view.get_center()
	_mouse_fresh = false
	if not _mouse_at.is_finite() and DisplayServer.get_name() != "headless":
		_mouse_at = get_viewport().get_mouse_position()   # never moved yet: where the system has it
	_pointer = _pointer.clamp(view.position, view.end)
	_show_arrow()
	_arrow.tip = _pointer
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_hover(_pointer)


## The mouse has the pointer again.
func _sleep() -> void:
	if not _awake:
		return
	_awake = false
	_arrow.visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The arrow is up while the pad has the pointer, but not over a mini-menu:
## there the D-pad walks the lit row, and an arrow at rest on another would
## be a second mark.
func _show_arrow() -> void:
	_arrow.visible = _awake and not _menu_has_pad()


## Release whatever is held, so a screen never keeps a phantom press.
func _let_go() -> void:
	for button in _dpad_keys.keys():
		_key(_dpad_keys[button], false)
	_dpad_keys.clear()
	if _left_held:
		_left_held = false
		_button(MOUSE_BUTTON_LEFT, false, _pointer, false)
	if _right_held:
		_right_held = false
		_button(MOUSE_BUTTON_RIGHT, false, _pointer, false)


# ------------------------------------------------------------- the hop --

## A D-pad press: the pointer moves to the nearest card or button in
## [param dir]. Nearest is measured from the pointer to the target's
## aim — the centre of what is seen of it, [method _aim] — how far along
## the direction, weighted by how far across it — inside a cone that
## starts [constant SNAP_CONE] wide and opens at 45 degrees; with
## nothing to be had in it, a cone twice as wide, so the hand's far corner
## is still "down" from the Situation Bar but what sits beside the pointer
## is never "ahead". What is under the pointer already is no target: a
## hop moves. Each candidate is tried in turn and kept only if it is
## what is really drawn at its aim (a window over the table), read from
## the viewport's own answer to "what is hovered" — the touch layer's
## rule. With nothing reachable that way the pointer stays where it was;
## a pointer on no target at all goes to the nearest there is.
func _hop(dir: Vector2) -> void:
	_clear_tips()
	_hover(_pointer)            # what is under it as the screen stands now
	var from := _pointer
	var here := _hovered()
	# On a text that scrolls, up and down turn it first ([method
	# _reading]); at its end the hop goes on.
	var page := _reading(here)
	if page != null and dir.y != 0.0:
		var bar := _bar_of(page)
		var room := bar.value > bar.min_value if dir.y < 0.0 else bar.value < bar.max_value - bar.page
		if room:
			for i in READ_NOTCHES:
				_wheel(MOUSE_BUTTON_WHEEL_UP if dir.y < 0.0 else MOUSE_BUTTON_WHEEL_DOWN, _pointer)
			return
	# In a list, the row beside: the list's own way ([constant WALK_LIST]),
	# or the plain one ([PadRows]); at its edge the hop goes on.
	if _walk_list(here, dir):
		return
	# A control that knows its own way says where the hop goes (the fan of
	# cards; [constant GUIDE_GROUP]) — kept, as a plain hop's is, only when
	# it is what is really drawn there. Answered with the guide itself, the
	# hop leaves it: the plain hop, none of its pieces a target.
	var guided := _guided(here, dir)
	var past: Control = null
	if guided != null and guided.is_ancestor_of(here):
		past = guided
	elif guided != null:
		if _land(guided, from):
			return
		_hover(from)
	var in_cone: Array = []
	var ahead: Array = []
	var edges: Array = []
	var others: Array = []
	var standing := false
	var on_edge := here != null and _is_edge(here)
	var stage := _stage()
	for target in _targets(stage, _frame_of(stage)):
		if target == here or (here != null and target.is_ancestor_of(here)):
			standing = true
			continue
		if past != null and (target == past or past.is_ancestor_of(target)):
			continue
		var offset := _spot(target, from) - from
		others.append([offset.length(), target])
		var along := offset.dot(dir)
		if along < 1.0:
			continue
		var across := absf(offset.cross(dir))
		if across > 2.0 * along + SNAP_CONE:
			continue
		var entry := [along + 2.0 * across, target]
		if not on_edge and _is_edge(target) and not _inward(target, dir):
			edges.append(entry)
		elif across <= along + SNAP_CONE:
			in_cone.append(entry)
		else:
			ahead.append(entry)
	for ranked: Array in [in_cone, ahead, edges, [] if standing else others]:
		ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for entry: Array in ranked:
			if _land(entry[1], from):
				return
	_hover(from)


static func _is_edge(control: Control) -> bool:
	return control.has_meta(TARGET_META) and str(control.get_meta(TARGET_META)) == EDGE


## Whether [param dir] goes from the window's edge by [param control] towards
## its middle ([constant EDGE]).
func _inward(control: Control, dir: Vector2) -> bool:
	return (get_viewport().get_visible_rect().get_center() - _on_screen(control).get_center()).x * dir.x > 0.0


## The pointer put on [param target] as a hop from [param from] puts it
## there; whether that is what the screen shows at that place.
func _land(target: Control, from: Vector2) -> bool:
	_hover(_spot(target, from))
	return _is_under(target)


## Where a hop from [param from] lands on [param target]: the row nearest to
## it in a list ([PadRows]), else [method _aim].
func _spot(target: Control, from: Vector2) -> Vector2:
	if PadRows.has_rows(target):
		var placed := _placed(target)
		var row := PadRows.nearest(target, placed.affine_inverse() * from)
		if row.has_area():
			return placed * row.get_center()
	return _aim(target)


## The method of a list that walks its own rows for the pad (the
## adventure's lists of cards, whose row shows its card large):
## `pad_walk(dir: Vector2, layer: Node) -> bool`, false at its edge.
const WALK_LIST := "pad_walk"

## One row on in the list under the pointer ([param here]), its own way or
## the plain one; false: no list there, or its edge.
func _walk_list(here: Control, dir: Vector2) -> bool:
	var node: Node = here
	while node != null and not (node is Window):
		if node.has_method(WALK_LIST):
			if node.call(WALK_LIST, dir, self) == true:
				return true
			break
		node = node.get_parent()
	if here == null or not PadRows.has_rows(here):
		return false
	var placed := _placed(here)
	var row := PadRows.beside(here, placed.affine_inverse() * _pointer, dir)
	if not row.has_area():
		return false
	var was := _pointer
	_hover(placed * row.get_center())
	if _is_under(here):
		return true
	_hover(was)
	return false


## A TOOLTIP IS NO WINDOW TO A HOP: the engine draws one as an embedded
## window that takes no focus, keeps it up for as long as the pointer rests,
## and answers "nothing" for whatever lies under it. Put away before a hop
## looks round; the engine shows the next one as ever.
func _clear_tips() -> void:
	for window: Window in get_tree().root.get_embedded_subwindows():
		if window.visible and UiChrome.is_tip(window):
			window.hide()


## Every control a hop could land on ([method _listens]): a visible, enabled
## button, slider, field or list, or a control marked [constant TARGET_META]
## (the graveyard and exile plates), inside [param clip] — the window, cut down
## by every clipping ancestor on the way, so a line scrolled out of a
## [ScrollContainer] is no target (a window cut to the Deck's screen
## scrolls its body, [method OriginalDialog.keep_on_screen]). An
## embedded [Window] — a mini-menu, a file picker — is not walked: while
## one is open and focused the engine hands it the pad's D-pad and A
## before this layer sees them (`ui_up`, `ui_accept` — the menu walks
## itself), and its controls sit in its own coordinates, not the table's.
func _targets(node: Node, clip: Rect2) -> Array[Control]:
	var out: Array[Control] = []
	if node is CanvasItem and not (node as CanvasItem).visible:
		return out
	if node is Window and node != _stage():
		return out
	if node is Control:
		var control := node as Control
		if control.clip_contents:
			clip = clip.intersection(_on_screen(control))
			if not clip.has_area():
				return out
		if _listens(control) and control.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and control.is_visible_in_tree() and clip.intersects(_on_screen(control)):
			out.append(control)
	# A guide's internal controls (the fan's grip and tabs), which the walk
	# of the children below never meets.
	if node.is_in_group(GUIDE_GROUP) and node.has_method(STOPS_METHOD):
		for stop: Variant in node.call(STOPS_METHOD):
			if not is_instance_valid(stop) or not (stop is Control):
				continue
			var inner := stop as Control
			if _listens(inner) and inner.mouse_filter != Control.MOUSE_FILTER_IGNORE \
					and inner.is_visible_in_tree() and clip.intersects(_on_screen(inner)):
				out.append(inner)
	if node is TabContainer:    # its bar is an internal child too
		out.append_array(_targets((node as TabContainer).get_tab_bar(), clip))
	# A file box holds all it shows as internal children of the window.
	for child in node.get_children(node is Window):
		out.append_array(_targets(child, clip))
	return out


## Whether [param control] is a place to hop to: marked so, or of a kind the
## player clicks (a button, a slider, a number, a text field, a list, a
## table, tabs), or a text that scrolls ([method _is_reading]).
static func _listens(control: Control) -> bool:
	if control.has_meta(TARGET_META):
		return true
	if control is BaseButton:
		return not (control as BaseButton).disabled
	if control is Slider:
		return (control as Slider).editable
	if control is SpinBox:
		return (control as SpinBox).editable
	if control is LineEdit:
		return (control as LineEdit).editable
	if control is TextEdit:
		return (control as TextEdit).editable or _is_reading(control)
	if control is ItemList or control is Tree or control is TabBar:
		return PadRows.has_rows(control)
	return _is_reading(control)


## A PAGE OF WORDS THAT SCROLLS (campaign 2026-11-26: a window's summary,
## a "?" popup's text): a [ScrollContainer] taller inside than out with
## nothing in it a hop could land on, or a text that scrolls itself (the
## duel log's, a note's). It is a hop's target itself, so the
## D-pad can reach it, and with the pointer on it up and down scroll it
## ([method _hop]) as the right stick does.
static func _is_reading(control: Control) -> bool:
	var bar := _bar_of(control)
	if bar == null or bar.max_value - bar.min_value <= bar.page + 1.0:
		return false
	return not (control is ScrollContainer) or not _holds_a_target(control)


## The upright scroll bar of a control that scrolls words, or null.
static func _bar_of(control: Control) -> VScrollBar:
	if control is ScrollContainer:
		return (control as ScrollContainer).get_v_scroll_bar()
	if control is RichTextLabel:
		return (control as RichTextLabel).get_v_scroll_bar() if (control as RichTextLabel).scroll_active else null
	if control is TextEdit:
		return (control as TextEdit).get_v_scroll_bar()
	return null


static func _holds_a_target(node: Node) -> bool:
	for child in node.get_children():
		if child is ScrollBar:
			continue
		if child is Control and _bar_of(child as Control) == null and (child as Control).visible \
				and _listens(child as Control):
			return true
		if _holds_a_target(child):
			return true
	return false


## The page of words [param here] is on or in ([method _is_reading]), or null.
static func _reading(here: Control) -> Control:
	var node: Node = here
	while node != null:
		if node is Control and _is_reading(node as Control):
			return node as Control
		node = node.get_parent()
	return null


## Where [param control] is drawn, in the viewport's own coordinates —
## through its [CanvasLayer]'s transform too, which `get_global_rect`
## leaves out (the test runner's scaled panel is where that shows).
static func _on_screen(control: Control) -> Rect2:
	return _placed(control) * Rect2(Vector2.ZERO, control.size)


## The way from [param control]'s own coordinates to the pointer's: a window
## inside the game (a file box) counts its controls from its own corner.
static func _placed(control: Control) -> Transform2D:
	var placed := control.get_global_transform_with_canvas()
	var window := control.get_window()
	return placed.translated(Vector2(window.position)) if window != null and window.is_embedded() else placed


## What [param stage] shows of the screen, in the pointer's coordinates.
static func _frame_of(stage: Window) -> Rect2:
	return Rect2(stage.position, stage.size) if stage.is_embedded() else stage.get_visible_rect()


## Where the pad is played: a window of the engine's that has the focus
## ([method _focused_window]), else the game's own.
func _stage() -> Window:
	var window := _focused_window()
	return window if window != null else get_tree().root


## What the pointer is on, there.
func _hovered() -> Control:
	return _stage().gui_get_hovered_control()


## Where a hop lands on [param target]: the centre of what is SEEN of it
## — its rect on screen, cut to its clipping ancestors, then cut by every
## sibling drawn over it (a higher `z_index`, or the same and later in
## the tree) that takes the mouse. A hand card under the next in the
## stack ([CardPile], 17 px steps) shows only its top band, and its
## centre is under the next card: aimed there the hop is told "the next
## card" and fails, which is what the second playtest reported as *"left
## does not work"*. Of the four strips an overlapping sibling leaves the
## largest is kept; a target covered whole keeps its plain centre and is
## refused at [method _is_under] as before.
func _aim(target: Control) -> Vector2:
	var whole := _on_screen(target)
	var seen := whole.intersection(_clip_of(target))
	var parent := target.get_parent()
	if parent != null:
		# An internal child (a guide's stop, [constant STOPS_METHOD]) is
		# measured among the internal children too: `get_index()` refuses one.
		var siblings := parent.get_children()
		var inner := not siblings.has(target)
		if inner:
			siblings = parent.get_children(true)
		var index := target.get_index(inner)
		for sibling in siblings:
			if sibling == target or not (sibling is Control):
				continue
			var over := sibling as Control
			if not over.is_visible_in_tree() or over.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				continue
			if over.z_index < target.z_index \
					or (over.z_index == target.z_index and over.get_index(inner) < index):
				continue
			seen = _uncovered(seen, _on_screen(over))
			if not seen.has_area():
				break
	return seen.get_center() if seen.has_area() else whole.get_center()


## The window, cut down by every clipping ancestor of [param control] —
## what [method _targets] computes on its way down, for one control.
static func _clip_of(control: Control) -> Rect2:
	var window := control.get_window()
	var clip := _frame_of(window) if window != null and window.is_embedded() \
		else control.get_viewport().get_visible_rect()
	var node := control.get_parent()
	while node != null and not (node is Window):
		if node is Control and (node as Control).clip_contents:
			clip = clip.intersection(_on_screen(node as Control))
		node = node.get_parent()
	return clip


## What [param rect] still shows beside [param cover]: the largest of the
## strips above, below, left and right of the cover; an empty rect when
## the cover takes everything.
static func _uncovered(rect: Rect2, cover: Rect2) -> Rect2:
	if not rect.intersects(cover):
		return rect
	var strips := [
		Rect2(rect.position, Vector2(rect.size.x, cover.position.y - rect.position.y)),
		Rect2(Vector2(rect.position.x, cover.end.y), Vector2(rect.size.x, rect.end.y - cover.end.y)),
		Rect2(rect.position, Vector2(cover.position.x - rect.position.x, rect.size.y)),
		Rect2(Vector2(cover.end.x, rect.position.y), Vector2(rect.end.x - cover.end.x, rect.size.y)),
	]
	var best := Rect2()
	for strip in strips:
		if strip.size.x > 0.0 and strip.size.y > 0.0 and strip.get_area() > best.get_area():
			best = strip
	return best


## Where a guide sends a hop from [param here] that way ([constant
## GUIDE_GROUP]), or null: no guide claims it, and the hop is the plain one.
## A guide may slide itself first (the fan brings a card into view), so the
## answer is aimed at as it stands after the question. A guide that answers
## with itself (an ancestor of [param here]) sends the hop off it: the plain
## hop, none of its pieces a target ([method _hop]).
func _guided(here: Control, dir: Vector2) -> Control:
	if here == null or not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group(GUIDE_GROUP):
		if not node.has_method(GUIDE_METHOD):
			continue
		var stop: Variant = node.call(GUIDE_METHOD, here, dir)
		if is_instance_valid(stop) and stop is Control and (stop as Control).is_visible_in_tree():
			return stop as Control
	return null


## Whether [param target] is what the viewport says is under the pointer
## — itself, or a child of its own that draws over it.
func _is_under(target: Control) -> bool:
	var under := _hovered()
	return under == target or (under != null and target.is_ancestor_of(under))


# ----------------------------------------- a window that opens under it --

func _on_focus_changed(control: Control) -> void:
	if not _awake or not _listens(control) or control is LineEdit or control is TextEdit:
		return
	_focused = weakref(control)
	set_process(true)


## THE POINTER GOES WHERE A NEW WINDOW POINTS (campaign 2026-12-26). A
## screen or a question that opens rings its first button; the arrow stayed
## where the last press was, often over nothing, so A did nothing and the
## player looked for the pointer with the stick. When the focus goes to a
## button or a list while the pad has the pointer and the pointer is on no
## target, it goes there. Never off a target, never under a moving stick or a
## held button, and never inside a double-click of the last press: a second
## quick A is for what the first one pressed, not for the answer that came
## up under it.
func _follow() -> void:
	if _focused == null:
		return
	var target := _focused.get_ref() as Control
	if not _awake or target == null or not target.is_visible_in_tree() \
			or not (target.has_focus() or target.get_window().is_embedded()) or not _listens(target) \
			or not _sticks_rest() or _menu_has_pad() or target.get_window() != _stage():
		_focused = null
		return
	if _left_held or _right_held or Time.get_ticks_msec() - _last_click_ms <= DOUBLE_CLICK_MS:
		return                  # not yet
	_focused = null
	var from := _pointer
	_hover(from)
	var node: Node = _hovered()
	while node != null and not (node is Window):
		if node is Control and _listens(node as Control):
			return
		node = node.get_parent()
	if not _land(target, from):
		_hover(from)


# ------------------------------------------------- the D-pad that walks --

## THE ONE RULE for the D-pad (see the class doc): true while a screen on
## the stage says the D-pad is its own now — the adventure's free world, a
## dungeon's board with the hero free to step — and the D-pad types the
## arrow keys; false everywhere else, and it hops the pointer. A screen
## says so by standing in [constant WALK_GROUP] and answering true from
## [constant WALK_METHOD].
func dpad_walks() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group(WALK_GROUP):
		if node.has_method(WALK_METHOD) and node.call(WALK_METHOD) == true:
			return true
	return false


## A CLICK ON A TEXT FIELD BRINGS THE BOARD OF KEYS (campaign 2026-11-26):
## a controller has no keys, so where the system has no on-screen keyboard
## of its own and the player left the board on `auto`, the field the pad
## just clicked gets it ([method ScreenKeyboard.pad_wants]). The mouse's
## click never does.
func _offer_keys() -> void:
	var board := get_node_or_null(^"/root/ScreenKeyboard")
	if board == null or not board.is_active() or not board.pad_wants():
		return
	var field := get_viewport().gui_get_focus_owner()
	if (field is LineEdit or field is TextEdit) and _is_under(field):
		board.show_for(field)


# ------------------------------------------- a window of the engine's --

## THE POINTER INSIDE A FILE BOX (campaign 2026-11-26, and whole since
## 2026-12-26). An embedded window that holds the focus — the engine's own
## file box, opened inside the game for a controller ([method
## Controls.system_file_box]), or a popup of the game's own that is no menu
## (the Embark's colors) — is handed every pad event before this layer hears
## one. Left at that its D-pad walked the engine's focus: inside a file box
## it stood in the list for good (the list keeps all four ways), so `Open`
## and `Cancel` were the stick's alone, and a popup with no focus in it was
## deaf to everything but B. So while such a window is up the layer sends a
## [Guest] into it, which hears the pad first and hands on what is this
## layer's: the pointer, the hop from row to row and button to button, A the
## click, the triggers and the wheel are inside it what they are everywhere
## ([method _stage]). B closes it ([method _ready]). Until the guest stands,
## and should an event pass it by, the sticks and triggers are read off the
## pad itself ([method _poll]). A mini-menu (a [PopupMenu]) is left alone, as
## ever: it walks itself.
func _focused_window() -> Window:
	for window: Window in get_tree().root.get_embedded_subwindows():
		if window.visible and window.has_focus() and not (window is PopupMenu):
			return window
	return null


## Hears the pad inside a window of the engine's, for this layer.
class Guest extends Node:
	var layer: Node = null

	func _init() -> void:
		name = "PadGuest"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		if layer != null and layer.owns(event):
			layer._input(event)
			get_viewport().set_input_as_handled()


## The guest sent into [param window] ([method _focused_window]), once.
func _visit(window: Window) -> void:
	if window == null or not _awake or (is_instance_valid(_guest) and _guest.get_parent() == window):
		return
	if is_instance_valid(_guest):
		_guest.queue_free()
	_guest = Guest.new()
	_guest.layer = self
	window.add_child(_guest, false, Node.INTERNAL_MODE_FRONT)
	# The pointer starts inside: where the window has its focus, else on its
	# first place to press.
	var first := window.gui_get_focus_owner()
	if first == null or not _listens(first):
		var places := _targets(window, _frame_of(window))
		first = places[0] if not places.is_empty() else null
	if first != null:
		_focused = weakref(first)


## Whether a mini-menu holds the focus: the pad's buttons go there.
func _menu_has_pad() -> bool:
	for window: Window in get_tree().root.get_embedded_subwindows():
		if window is PopupMenu and window.visible and window.has_focus():
			return true
	return false


## The sticks and the triggers as the pads hold them now, the strongest
## of every pad's.
func _poll() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads = [0]
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y,
			JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var held := 0.0
		for pad in pads:
			var value := Input.get_joy_axis(pad, axis)
			if absf(value) > absf(held):
				held = value
		if TRIGGERS.has(axis):
			_trigger(axis, held, false)
		else:
			_axes[axis] = held


## Five times a second while the layer is on: has a window of the engine's
## taken the pad? Then the frames run ([method flush]) until it closes.
func _watch_windows(on: bool) -> void:
	if _watch == null:
		_watch = Timer.new()
		_watch.wait_time = 0.2
		_watch.timeout.connect(func() -> void:
			_show_arrow()
			if _focused_window() != null:
				set_process(true))
		add_child(_watch)
	if on:
		_watch.start()
	else:
		_watch.stop()
		_polled = false


## Whether a screen on the stage turns its pages with LB and RB now
## ([constant PAGE_GROUP]): LB is that screen's, not the right button.
func shoulders_page() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group(PAGE_GROUP):
		if node.has_method(PAGE_METHOD) and node.call(PAGE_METHOD) == true:
			return true
	return false


## An arrow key [param code] down or up, through the engine's own door
## ([method Input.parse_input_event]): [method Input.is_key_pressed] says
## so while it is held, which is what the walkers read every frame.
func _key(code: int, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code as Key
	key.physical_keycode = code as Key
	key.pressed = pressed
	Input.parse_input_event(key)
	synthesized.emit(key)


# ------------------------------------------------ asked for by a screen --

## The pointer put on [param target], seen part and all, as a hop puts it
## there — a screen's own shortcut to a choice (the world's `First
## choice`). Nothing while the layer is off; true when it will be done.
func point_at(target: Control) -> bool:
	if not _active or target == null or not target.is_visible_in_tree():
		return false
	_queue.append({"kind": "point", "target": target})
	set_process(true)
	return true


## A click of [param button] (left or right) where the pointer is, press
## and release — a screen's own shortcut (the world's `First choice` taken,
## R3 reading the card under the pointer). Nothing while the layer is off
## or asleep; true when it will be done.
func tap(button := MOUSE_BUTTON_LEFT) -> bool:
	if not _active or not _awake or not _eat_release.has(button):
		return false
	_queue.append({"kind": "click", "button": button, "pressed": true})
	_queue.append({"kind": "click", "button": button, "pressed": false})
	set_process(true)
	return true


## Whether the pointer rests on [param target] (or a part of it) now.
func is_on(target: Control) -> bool:
	return _awake and target != null and _is_under(target)


# ------------------------------------------------------ event synthesis --

func _push(event: InputEvent) -> void:
	event.device = SYNTH_DEVICE
	get_tree().root.push_input(event, true)
	synthesized.emit(event)


## The embedded windows open right now — menus, dialogs, floating panels.
func _open_windows() -> Array:
	return get_tree().root.get_embedded_subwindows()


## Whether the press just pushed opened an embedded window that holds
## the focus now: the engine hands it the pad, release and all (see the
## class doc). [param open_before] is [method _open_windows] read before
## the press. The same reading as [TouchControls]' for the same reason.
func _window_took_press(open_before: Array) -> bool:
	for window in get_tree().root.get_embedded_subwindows():
		if window.has_focus() and not open_before.has(window):
			return true
	return false


## A mouse button whose press opened a window that took the pad: the
## pad's own release will go there too, so the button is up as far as
## this layer is concerned — its next press is a fresh first, not a copy.
func _hand_over(button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_left_held = false
		_pad_down[CLICK_BUTTON] = false
	else:
		_right_held = false
		_pad_down[MENU_BUTTON] = false


## Where the pointer "is": a plain motion, which is what docks the card
## preview (`mouse_entered`) and what the hover-based lookups read.
func _hover(pos: Vector2) -> void:
	_motion(pos, pos - _pointer)


func _motion(pos: Vector2, relative: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	mm.relative = relative
	mm.button_mask = _mask()
	_pointer = pos
	_arrow.tip = pos
	_push(mm)
	_one_mark()


## ONE MARK ON THE SCREEN (campaign 2026-12-26). A screen rings its first
## button for the keyboard; with the arrow gone on to another button two were
## marked, and A pressed the one that was not ringed. The ring is not drawn
## while the arrow stands elsewhere: the button keeps the focus, and the
## first key that walks it brings the ring back (the engine's own rule for a
## click).
func _one_mark() -> void:
	if not _awake:
		return
	var ringed := get_viewport().gui_get_focus_owner() as BaseButton
	if ringed != null and ringed.has_focus(true) and not _is_under(ringed):
		ringed.grab_focus(true)


func _mask() -> int:
	var mask := 0
	if _left_held:
		mask |= MOUSE_BUTTON_MASK_LEFT
	if _right_held:
		mask |= MOUSE_BUTTON_MASK_RIGHT
	return mask


func _button(index: int, pressed: bool, pos: Vector2, double: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = index
	mb.pressed = pressed
	mb.double_click = double
	mb.position = pos
	mb.global_position = pos
	mb.button_mask = _mask()
	_pointer = pos
	_push(mb)


## One wheel notch: a press of the wheel "button" and its release, the
## pair a real wheel sends.
func _wheel(button: int, pos: Vector2) -> void:
	for pressed in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = button
		mb.pressed = pressed
		mb.factor = 1.0
		mb.position = pos
		mb.global_position = pos
		_push(mb)


# -------------------------------------------------------------- the arrow --

## The pointer's arrow: a white cursor with a black edge, a little
## larger than a desktop's for a 7-inch screen, drawn with its tip at
## [member tip]. Takes no mouse and no focus.
class Arrow extends Control:
	const SHAPE: PackedVector2Array = [
		Vector2(0, 0), Vector2(0, 17), Vector2(4.5, 13), Vector2(8, 20.5),
		Vector2(11, 19), Vector2(7.5, 11.5), Vector2(13, 11.5),
	]
	const SCALE := 1.5

	var tip := Vector2.ZERO:
		set(value):
			tip = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var points := PackedVector2Array()
		for point in SHAPE:
			points.append(tip + point * SCALE)
		draw_colored_polygon(points, Color.WHITE)
		var edge := points.duplicate()
		edge.append(points[0])
		draw_polyline(edge, Color.BLACK, 1.5, true)
