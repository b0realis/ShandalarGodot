class_name ThinkGate
extends RefCounted
## [QoL] THE COMPUTER THINKS ON A THREAD OF ITS OWN (the owner, 2026-12-09:
## *"Check if we can move the AI thinking to another thread - if available
## of-course - autodetect. -this would make everything smoother!"*).
##
## The computer's decision ([method AiPlayer.act]) ran on the thread that
## draws the screen, so every moment of it was a frozen screen: a spell
## half-flown, a death mark stopped, the window deaf to the system. On a
## machine with a second core and a build with threads ([method
## available]) the duel screen runs it on a thread of its own ([method
## DuelScreen._think_on_thread]) and the screen goes on drawing.
##
## THE GAME HAS ONE OWNER AT A TIME. A decision both thinks and acts: it
## casts, pays, attacks and passes on the live game, and its search tries
## moves on that game and takes them back. So while it runs, nothing on the
## main thread may read the game:
##  - THE INPUT IS FENCED ([Fence], the root's last child, which hears every
##    event first): held and played again once the decision is over, as
##    the system held it while the screen was frozen;
##  - THE SCREEN'S OWN ENTRIES WAIT: its redraw, its drive, the computer's
##    next dwell ([member DuelScreen._thinking]);
##  - THE GAME'S SIGNALS, raised on the decision's thread, are not handled
##    there: the handlers that draw ([method hold]) are kept here, in order,
##    and run on the main thread when the decision is over ([method flush])
##    — before the redraw, as they ran before it when the decision ran on
##    the main thread. The handlers that only keep a record (the game's
##    recording, the computer's memory) run where the signal is raised, as
##    they do in the Deck Lab, whose games all run on threads.
## Only a local table thinks through this gate. A LAN host's computer seats
## think on threads of their own, one a table, by this gate's switch
## ([method available]; [member SgLocalServer.bot_threads], the owner,
## 2026-12-16: "implement it"): the host serves the seats the views taken
## before each decision and holds their commands until it has landed. A
## replay has no computer.

## The Options switch ([method available]); on unless switched off.
const SETTING := "ai_thread"

## Guards [member _held]: the decision's thread adds, the main thread takes.
static var _mutex := Mutex.new()
## The handlers kept for the main thread, in the order their signals came.
static var _held: Array[Callable] = []
## The decision's thread while one runs (one at a time), and the screen it
## decides for ([method settle]).
static var _thread: Thread = null
static var _screen: WeakRef = null
## The frame a fence last played presses again in, and the last frame that
## replay may still arrive in ([method replays_before]); -1 before any.
## Written and read on the main thread only.
static var _replay_from := -1
static var _replay_until := -1

## How many frames a replay takes to arrive whole: the kept events are
## parsed again at the next frame's start, and the pad and touch layers
## make their clicks of them in that frame's process.
const REPLAY_FRAMES := 2


## Is this the main thread?
static func on_main() -> bool:
	return OS.get_thread_caller_id() == OS.get_main_thread_id()


## Keep [param call] for the main thread when this is not it. True when it
## was kept: the handler returns, and runs again from [method flush].
static func hold(call: Callable) -> bool:
	if on_main():
		return false
	_mutex.lock()
	_held.append(call)
	_mutex.unlock()
	return true


## Run the kept handlers, in order, on the main thread.
static func flush() -> void:
	_mutex.lock()
	var calls := _held.duplicate()
	_held.clear()
	_mutex.unlock()
	for call: Callable in calls:
		if call.is_valid():
			call.call()


## Forget the kept handlers (a screen gone before its decision ended).
static func drop() -> void:
	_mutex.lock()
	_held.clear()
	_mutex.unlock()


## May the computer think on a thread of its own here? Not switched off in
## the Options, a build with threads, and two cores at least: on one core a
## second thread only takes turns with the first.
static func available() -> bool:
	if not bool(Settings.get_value(SETTING, true)):
		return false
	if OS.has_feature("nothreads"):
		return false
	return OS.get_processor_count() >= 2


## Start [param work] on the decision's thread. False when it could not be
## (one is running, or the system refused a thread): think here instead.
static func run(work: Callable) -> bool:
	if _thread != null:
		return false
	var thread := Thread.new()
	if thread.start(work) != OK:
		return false
	_thread = thread
	return true


## The screen whose decision runs ([method settle]).
static func thinking_for(screen: Object) -> void:
	_screen = weakref(screen) if screen != null else null


## A decision running is waited for and handed back to its screen, at once:
## for whatever must read the game now (the window closing, [WorldScreen]).
static func settle() -> void:
	if _thread == null:
		return
	var screen: Object = _screen.get_ref() if _screen != null else null
	if screen != null and screen.has_method("settle_thought"):
		screen.call("settle_thought")
	else:
		join()
		flush()


## A PRESS MADE WHILE THE COMPUTER THOUGHT IS NOT A LATER WINDOW'S (the
## robustness campaign of 2026-12-16, rduel's note). The fence plays its
## presses again only after the decision's own signals were handled — and
## those may have opened a window that takes the next press for itself (the
## 1997 Mana Burn! window, a card's coin window). Such a press was made
## before the window was there and is not its own. True while a replay is
## arriving and the window asking opened in [param opened_frame] — in the
## frame the decision ended or after it, so not seen when the press was
## made.
static func replays_before(opened_frame: int) -> bool:
	return opened_frame >= _replay_from and Engine.get_process_frames() <= _replay_until


## A fence has just played presses again ([method Fence.release]).
static func note_replay() -> void:
	_replay_from = Engine.get_process_frames()
	_replay_until = _replay_from + REPLAY_FRAMES


## Is a decision's thread started and not yet taken back?
static func busy() -> bool:
	return _thread != null


## Has the decision's thread finished (or is there none)?
static func done() -> bool:
	return _thread == null or not _thread.is_alive()


## Wait for the decision's thread and take it back (at once when it has
## finished). Safe with none.
static func join() -> void:
	if _thread == null:
		return
	_thread.wait_to_finish()
	_thread = null


## THE FENCE: the root's last child while a decision runs, so it hears every
## input event before any other node and before the controls; it keeps them
## and plays them again once the decision is over ([method release]). Of
## the pointer's moves only the last is kept, for where it rests.
class Fence extends Node:
	var _kept: Array[InputEvent] = []
	var _last_move: InputEvent = null

	func _init() -> void:
		name = "ThinkFence"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		get_viewport().set_input_as_handled()
		if event is InputEventMouseMotion:
			_last_move = event
		else:
			_kept.append(event)

	## Leave, and play the kept events again (or not, [param replay] false).
	func release(replay := true) -> void:
		if is_inside_tree():
			get_parent().remove_child(self)
		if replay:
			# Copies (the robustness campaign of 2026-12-16, rthreads-4):
			# Input has parsed these very objects, maybe in this frame, and
			# Godot calls a second parse of one object in one frame unsafe.
			if _last_move != null:
				Input.parse_input_event(_last_move.duplicate() as InputEvent)
			var pressed := false
			for event in _kept:
				Input.parse_input_event(event.duplicate() as InputEvent)
				pressed = pressed or event.is_pressed()
			if pressed:
				ThinkGate.note_replay()
		_kept.clear()
		_last_move = null
		queue_free()
