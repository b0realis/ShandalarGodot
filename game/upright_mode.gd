class_name UprightMode
extends RefCounted
## THE UPRIGHT TABLE (the owner, 2026-12-18: layout "B — the thumb table",
## and "Title, Magic Battle, duel": the title menu, Magic Battle, the duel
## with its windows and the End of Duel window lay themselves out upright
## when the screen is upright; every other screen stays sideways).
##
## A Duel Screen Options row, off by default — the game as it was:
## `Upright table:` `Off` / `When the screen is upright`. The design notes
## are `docs/duel-todo.md` §6.3c.
##
## The game is one 1280x800 landscape design stretched to the window
## (`canvas_items`, `expand`). An upright-capable screen CLAIMS the window
## in its `_ready` and whenever the window changes size: while the switch
## is on and the window is clearly taller than wide ([constant RATIO]), the
## window's canvas becomes an upright one ([method canvas_for]: 125% on a
## 16:9 phone, 150% on a taller one, measured against a 720-pixel-wide
## phone), and the screen lays its own pieces out upright. It RELEASES the
## window as it leaves the tree; the canvas goes back to 1280x800 a moment
## later unless the next screen claims it first or already holds it
## ([method held_by_other]), so going from the duel to End of Duel to the
## title never flickers. On a phone or tablet build the
## system is asked to follow the sensor while an upright-capable screen
## shows with the switch on, and to hold the device sideways otherwise
## (`window/handheld/orientation=4`, SCREEN_SENSOR_LANDSCAPE, as the
## project sets it); an installed web app is asked the same of its browser
## ([method web_orientation_script]).
##
## The API below is what every upright screen calls; keep its names and
## signatures.

const KEY := "upright_table"
const OFF := 0
const WHEN_UPRIGHT := 1
const DEFAULT := OFF
const LABEL := "Upright table"
const WORDS: Array[String] = ["Off", "When the screen is upright"]
const TIP := "On a phone or tablet held upright, the title menu, Magic Battle and the duel lay themselves out upright, with Done and Cancel under your thumb. Everything else stays sideways."

## How much taller than wide a window must be to count as upright.
const RATIO := 1.3
## From this height-to-width ratio on (a phone taller than 16:9) the
## upright table is drawn at 150%; below it at 125%.
const TALL_RATIO := 2.0
const SCALE := 1.25
const TALL_SCALE := 1.5
## The width an upright canvas is measured against: a 720-pixel phone.
const REFERENCE_WIDTH := 720.0
## The project's landscape design (`display/window/size/viewport_*`).
const LANDSCAPE := Vector2i(1280, 800)
## How long a released window waits for the next screen's claim before it
## goes back to the landscape design.
const RELEASE_WAIT := 0.15

## Counts claims and releases, so a release that a newer claim overtook
## does nothing when its wait ends.
static var _turn := 0
## What the system was last asked: to follow the sensor (true) or to hold
## the device sideways. Kept on every platform (only a phone or tablet
## build, and an installed web app, is really asked), so a test can read
## what a phone would have been told.
static var sensor_follows := false
## The web page asked the browser to follow the sensor and has not let go
## yet ([method web_orientation_script]).
static var _web_locked := false

## The methods an upright-capable screen connects to its window's
## `size_changed` to claim it again ([method held_by_other]).
const CLAIMERS: Array[StringName] = [&"_claim_upright", &"_check_upright"]


# ------------------------------------------------------------ the switch --

static func mode() -> int:
	return clampi(int(Settings.get_value(KEY, DEFAULT)), OFF, WHEN_UPRIGHT)


static func set_mode(value: int) -> void:
	Settings.set_value(KEY, clampi(value, OFF, WHEN_UPRIGHT))


# ------------------------------------------------------- pure arithmetic --

## Whether a window of this size is clearly upright.
static func is_upright_size(size: Vector2i) -> bool:
	return size.x > 0 and size.y > 0 and float(size.y) >= float(size.x) * RATIO


## Whether an upright-capable screen in a window of this size lays itself
## out upright now: the switch is on and the window is upright.
static func wanted(size: Vector2i) -> bool:
	return mode() == WHEN_UPRIGHT and is_upright_size(size)


## The upright table's size: 125% on a 16:9 phone, 150% on a taller one.
static func scale_for(size: Vector2i) -> float:
	if size.x <= 0 or size.y <= 0:
		return SCALE
	return TALL_SCALE if float(size.y) / float(size.x) >= TALL_RATIO else SCALE


## The upright canvas, in design units, for a window of this size:
## 720x1280 -> 576x1024 (125%), 720x1560 -> 480x1040 (150%).
static func canvas_for(size: Vector2i) -> Vector2i:
	var w := REFERENCE_WIDTH / scale_for(size)
	if size.x <= 0 or size.y <= 0:
		return Vector2i(roundi(w), roundi(w * 16.0 / 9.0))
	return Vector2i(roundi(w), roundi(w * float(size.y) / float(size.x)))


# ------------------------------------------------- claiming the window --

## Called by an upright-capable screen in its `_ready` and on its window's
## `size_changed`. Sets the window's canvas and returns whether the screen
## is to lay itself out upright now.
static func claim(window: Window) -> bool:
	_turn += 1
	if window == null:
		return false
	_follow_sensor(mode() == WHEN_UPRIGHT)
	if wanted(window.size):
		window.content_scale_size = canvas_for(window.size)
		return true
	window.content_scale_size = LANDSCAPE
	return false


## Called by an upright-capable screen as it leaves the tree. The window
## goes back to the landscape design after [constant RELEASE_WAIT] unless
## another screen claims it first — or at once with [param at_once], for a
## screen that leaves for a screen with no upright layout (which would
## otherwise draw its first moments on the upright canvas).
##
## A RELEASE A NEWER CLAIM OVERTOOK DOES NOTHING (the bug campaign of
## 2026-12-18, hupright-2): most hand-overs add the next screen before the
## old one leaves the tree — Magic Battle's `Go!` and `Resume match`, a
## match's next duel, `Restart test`, a LAN seat's next game — so the next
## screen's claim comes BEFORE the old screen's release, and the turn count
## alone let the wait end in a reset: the canvas went sideways under an
## upright duel and back, and a phone was told to hold itself sideways. The
## wait now also asks whether another screen holds the window upright
## ([method held_by_other]); if one does, nothing changes. Either way round
## the sensor is set before the canvas, so a screen that claims again on
## the canvas's change has the last word.
static func release(window: Window, at_once := false) -> void:
	_turn += 1
	if window == null or not window.is_inside_tree():
		return
	if at_once:
		_follow_sensor(false)
		window.content_scale_size = LANDSCAPE
		return
	_let_go_after(window, RELEASE_WAIT)


## [method release] at once, for a screen that lets the window go from its
## own `_exit_tree` for a screen with no upright layout (the duel, the bug
## campaign of 2026-12-18, hupright-8): the canvas goes sideways as soon as
## the screen is out of the tree — in the same frame, before anything is
## drawn — and not inside its exit, where its own pieces, already out of
## the tree, would still hear the window change size. Nothing if a newer
## claim or another screen holding the window ([method held_by_other])
## came first.
static func release_when_gone(window: Window) -> void:
	_turn += 1
	if window == null or not window.is_inside_tree():
		return
	_let_go_after(window, 0.0)


## The window goes back to the landscape design after [param wait] (the
## frame's timers, for 0), unless a newer claim or a screen holding the
## window came first. The sensor first, so a screen that claims again on
## the canvas's change has the last word.
static func _let_go_after(window: Window, wait: float) -> void:
	var turn := _turn
	window.get_tree().create_timer(wait).timeout.connect(
		func() -> void:
			if turn != UprightMode._turn or not is_instance_valid(window) \
					or UprightMode.held_by_other(window):
				return
			UprightMode._follow_sensor(false)
			window.content_scale_size = LANDSCAPE)


## Whether the window is drawn on an upright canvas now.
static func is_upright_canvas(window: Window) -> bool:
	return window != null and window.content_scale_size.y > window.content_scale_size.x


## Whether an upright-capable screen other than [param leaving] holds the
## window upright now: one that claims it again on its `size_changed`
## ([constant CLAIMERS]), in the tree and not leaving it, and laid out
## upright. A screen says so through `holds_upright()` where it has one
## ([method DuelScreen.holds_upright]); the title, Magic Battle and a
## match are read by their `_upright` flag, and a Gauntlet round's match
## (`reports_to_owner`) follows its duel and holds nothing of its own.
## Duck-typed, so this file names no screen class.
static func held_by_other(window: Window, leaving: Object = null) -> bool:
	if window == null or not is_instance_valid(window):
		return false
	for link: Dictionary in window.size_changed.get_connections():
		var callable: Callable = link.get("callable", Callable())
		# A screen connects its own method; a lambda or the engine's own
		# link is no claim (and is not asked its name).
		if not callable.is_standard() or not CLAIMERS.has(callable.get_method()):
			continue
		var who: Object = callable.get_object()
		if who == null or who == leaving or not is_instance_valid(who) or not (who is Node):
			continue
		var node := who as Node
		if node.is_inside_tree() and not node.is_queued_for_deletion() and _holds(node):
			return true
	return false


static func _holds(node: Node) -> bool:
	if node.has_method(&"holds_upright"):
		return bool(node.call(&"holds_upright"))
	if node.get(&"reports_to_owner") == true:
		return false
	var upright: Variant = node.get(&"_upright")
	return upright is bool and upright


static func _follow_sensor(follow: bool) -> void:
	sensor_follows = follow
	if OS.has_feature("web"):
		var script := web_orientation_script(follow, _web_locked)
		if script != "":
			_web_locked = follow
			JavaScriptBridge.eval(script, true)
		return
	if not OS.has_feature("mobile"):
		return
	DisplayServer.screen_set_orientation(
		DisplayServer.SCREEN_SENSOR if follow else DisplayServer.SCREEN_SENSOR_LANDSCAPE)


## THE INSTALLED WEB APP (the bug campaign of 2026-12-18, hupright-4): its
## manifest holds it sideways (`"orientation": "landscape"`,
## `tools/package_web_offline.py`), which the switch could never undo; a
## browser tab locks nothing. While the switch is on and an upright screen
## shows, the page asks the browser to follow the sensor
## (`screen.orientation.lock("any")`); afterwards it lets go
## (`unlock()`), which puts an installed app back on its manifest's
## sideways and leaves a tab as free as it was. With the switch off — and
## until it has once been on — the page asks nothing, so the game is as it
## was. A browser that refuses (a tab that is not full screen, a browser
## without the call) is answered by nothing. The script to run, or "" for
## nothing; pure.
static func web_orientation_script(follow: bool, locked: bool) -> String:
	if follow:
		return "try { const o = screen.orientation; if (o && o.lock) o.lock('any').catch(() => {}); } catch (e) {}"
	if locked:
		return "try { const o = screen.orientation; if (o && o.unlock) o.unlock(); } catch (e) {}"
	return ""
