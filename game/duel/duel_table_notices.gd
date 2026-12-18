class_name DuelTableNotices
extends Node
## WHAT THE DUEL SCREEN SHOWS OF A MANA BURN AND OF A CARD'S COIN FLIP, and
## the Situation Bar put away under a centre window — the duel-screen
## campaign of 2026-12-15. A child of the [DuelScreen], kept in a file of
## its own so that screen carries only the lines that reach it.
##
## THE MANA BURN! WINDOW ([ManaBurnWindow]). A burn the engine announces
## ([constant Mtg.EventType.MANA_BURN]) opens it as the player's switch
## says — off unless chosen. Both seats burn on one boundary, so the
## burns of one frame are one opening: a window in each burned seat's
## territory, or one strip with both lines. The 1997 window holds the duel
## ([method holds_duel]: the computer waits, no order runs, the press is
## the window's). A burn that ENDED the duel is told on the strip, which
## holds nothing, whatever the switch says.
##
## A CARD'S COIN ([CoinFlipShow]). The engine flips and acts on the flip
## in one call ([method MtgGame.flip_coin]), so by the time the window is
## up the damage is done and its sound is on its way. For the coin to
## tell the result FIRST, everything the screen is told after a flip is
## kept until that flip's coin has landed:
##  - the table's redraw ([method holds_table], asked by
##    `DuelScreen._refresh`): the board, the life registers and the chain
##    stay as they were until the LAST told flip has landed;
##  - the events after it — the sounds, a drawn card's Showcase — and the
##    duel's end ([method take_event], [method hold_call]): each is
##    released, in order, as the flip before it lands, so in a run (Mana
##    Clash) each tails is heard as its own coin comes down.
## The duel log is not held: it is the record, written as the engine
## speaks. The short notice holds nothing at all.
##
## A LAN TABLE. A seat's screen there is drawn from the referee's view,
## which carries a burn and a flip as two event kinds (`burn`: seat,
## amount; `coin`: seat, won, card — [SgDuelPresentation]). The view calls
## [method note_burn] and [method note_flip] with what it was sent and
## stamps each arrival with the referee's serial ([member stamp]), because
## a view's events and its sounds arrive in two passes and only the
## serials say which sound follows which flip.
##
## THE SITUATION BAR UNDER A CENTRE WINDOW. The X window stood on the bar
## with the bar's `Done` sticking out beside it, and the "You select"
## windows (a mode, a card's question, the library's list) hid it whole.
## Each of those windows says what is asked and has its own buttons, so
## while one stands on the bar's seat the bar is put away, and it is back
## when the window goes (the owner's pick, 2026-12-15). Looked at once a
## frame — four references — which spares every opening and closing site
## of those windows a hook. An open pile keeps its own rule (issue #20).
## 1997's rule was another one, for another layout: its bar hung under
## the Spell Chain window, or under the Attack window's sword-and-shield
## strip, and sat on the seam otherwise; ours stays on the seam and the
## chain steps round it.

## The window stands this far inside its territory's edges at the least.
const TERRITORY_MARGIN := 4.0
## A strip stands this far over the Situation Bar.
const STRIP_GAP := 4.0
## Over the table and its windows, under the Pause window (270).
const Z := 240
## The strip told over a finished duel: under the End of Duel window (200).
const Z_UNDER_VERDICT := 150

## The duel screen (a [DuelScreen]; untyped, so this file names no screen
## and a tool that loads it pulls none in).
var screen = null
var burn_window: ManaBurnWindow = null
var coin_show: CoinFlipShow = null
## The order the next arrival takes instead of its own count: the
## referee's serial, set by a LAN view while it presents one thing, and
## -1 again after it.
var stamp := -1

var _order := 0
## This frame's burns, waiting for one opening: `{seat, amount}` each.
var _burns: Array = []
var _burn_queued := false
## What is kept until a coin lands: `{order, call}` each, in arrival order.
var _held: Array = []
## The order each flip of the window's run took.
var _flip_orders: Array[int] = []
var _releasing := false
var _bar_away := false


# ---------------------------------------------------------------- the holds --

## Is the duel held by a window here — the 1997 Mana Burn! window, or a
## card's coin window? The computer waits and no order runs under it.
func holds_duel() -> bool:
	if burn_window != null and is_instance_valid(burn_window) and burn_window.is_holding():
		return true
	return coin_show != null and is_instance_valid(coin_show) and coin_show.holds_duel()


## Does the table keep the picture it had — a told flip's coin has not
## landed yet?
func holds_table() -> bool:
	return coin_show != null and is_instance_valid(coin_show) and coin_show.holds_table()


## AN EVENT THE ENGINE ANNOUNCED, before the screen acts on it. True when
## it is taken: a coin flip (the window's; nothing else on the screen
## reads one), or anything told while a coin has yet to land — kept, and
## given back through [param replay] when the coin before it lands.
func take_event(event: GameEvent, replay: Callable) -> bool:
	if event.type == Mtg.EventType.COIN_FLIPPED:
		note_flip(int(event.data.get("player", 0)), bool(event.data.get("won", false)),
			str(event.data.get("source", "")))
		return true
	if hold_call(replay):
		return true
	if event.type == Mtg.EventType.MANA_BURN:
		note_burn(int(event.data.get("player", -1)), int(event.data.get("amount", 0)))
	return false


## Keep [param call] until the coin before it has landed. False — the
## caller goes on at once — when no coin is in the air, when the call is
## itself one being given back, and when it belongs before the first
## flip still to land (a LAN view's earlier sound).
func hold_call(call: Callable) -> bool:
	if _releasing or not holds_table():
		return false
	var order := _next_order()
	var pending := coin_show.landed
	if pending < _flip_orders.size() and order < _flip_orders[pending]:
		return false
	_held.append({"order": order, "call": call})
	return true


## The order an arrival takes: the stamp it was given, or — unstamped —
## one later than everything told so far (a LAN view's own calls, such as
## the duel's end, come after all it was sent).
func _next_order() -> int:
	if stamp >= 0:
		_order = maxi(_order, stamp)
		return stamp
	_order += 1
	return _order


## Give back, in order, everything kept that came before [param limit].
func _release(limit: int) -> void:
	if _held.is_empty():
		return
	var due: Array = []
	var keep: Array = []
	for item: Dictionary in _held:
		if int(item.order) < limit:
			due.append(item)
		else:
			keep.append(item)
	_held = keep
	_releasing = true
	for item: Dictionary in due:
		var call: Callable = item.call
		if call.is_valid():
			call.call()
	_releasing = false


## A window here has gone: the duel goes on (one redraw at the end of the
## frame arms the computer's dwell and the standing orders again).
func _resume() -> void:
	if screen != null and is_instance_valid(screen) and screen.is_inside_tree():
		screen._resume_after_question()


func _is_you(seat: int) -> bool:
	return screen._is_human(seat) and not (screen._is_human(0) and screen._is_human(1))


## Is one of the screen's own windows up over a window here — the Pause
## window, a `Quit ...?` or the Concede question? (At a LAN table a burn or
## a flip can arrive under one.) Then the keys are that window's and the
## clocks here stand until it has gone.
func _paused() -> bool:
	if screen == null or not is_instance_valid(screen):
		return false
	if screen.is_paused() or screen.leave_question_open():
		return true
	var concede: Variant = screen._concede_dialog
	return concede != null and is_instance_valid(concede) and not concede.is_queued_for_deletion()


# ------------------------------------------------------- where things stand --

## WHERE A WINDOW MAY STAND IN [param seat]'s TERRITORY: its half of the
## board less the rows the Situation Bar lies on, so no window here covers
## the bar at any UI scale. The seat the screen is drawn for sits below.
func territory_room(seat: int) -> Rect2:
	var board: Rect2 = screen._board_area()
	var seam := board.position.y + board.size.y * 0.5
	var bar_top := seam
	var bar_bottom := seam
	var bar: Control = screen._situation_bar
	# Upright the bar is at the foot, under the hand, not on the seam
	# ([UprightTable], campaign 2026-12-18): each territory is whole.
	if bar != null and not screen.upright_on():
		bar_top = minf(seam, bar.global_position.y)
		bar_bottom = maxf(seam, bar.global_position.y + bar.size.y * bar.scale.y)
	if seat == int(screen._human_seat()):
		return Rect2(board.position.x, bar_bottom, board.size.x, maxf(board.end.y - bar_bottom, 1.0))
	return Rect2(board.position.x, board.position.y, board.size.x, maxf(bar_top - board.position.y, 1.0))


## The middle of that room: where a window of [param seat]'s stands.
func territory_center(seat: int) -> Vector2:
	return territory_room(seat).get_center()


## The scale a window [param height] rows tall is drawn at in the
## territories of [param seats]: the duel screen's UI scale, and never
## more than the smallest of those rooms holds.
func window_scale(height: float, seats: Array) -> float:
	var grow: float = DuelScreenOptions.ui_scale()
	for seat: int in seats:
		var room := territory_room(seat).size.y - 2.0 * TERRITORY_MARGIN
		grow = minf(grow, room / maxf(height, 1.0))
	return clampf(grow, 0.5, 4.0)


## Where a strip [param height] rows tall stands: over the Situation
## Bar's seat, at the bar's own scale.
func strip_corner(height: float) -> Vector2:
	var bar: Control = screen._situation_bar
	if bar == null:
		return Vector2(372, 340)
	return Vector2(bar.global_position.x, bar.global_position.y - height * bar.scale.y - STRIP_GAP)


func _bar_scale() -> float:
	var bar: Control = screen._situation_bar
	return bar.scale.x if bar != null else 1.0


# ----------------------------------------------------------- the Mana Burn --

## A burn: [param seat] (as this screen numbers its seats) lost [param
## amount] life to unspent mana. Shown as the switch says, with the other
## burns of the same frame.
func note_burn(seat: int, amount: int) -> void:
	if ManaBurnWindow.style() == ManaBurnWindow.STYLE_OFF or amount <= 0 \
			or seat < 0 or seat > 1 or screen == null:
		return
	for burn: Dictionary in _burns:
		if int(burn.seat) == seat:
			burn.amount = int(burn.amount) + amount
			return
	_burns.append({"seat": seat, "amount": amount})
	if not _burn_queued:
		_burn_queued = true
		_open_burn.call_deferred()


func _open_burn() -> void:
	_burn_queued = false
	var burns := _burns.duplicate()
	_burns.clear()
	if burns.is_empty() or screen == null or not is_instance_valid(screen) \
			or not is_inside_tree():
		return
	var lines: Array = []
	var centers: Array = []
	var seats: Array = []
	for burn: Dictionary in burns:
		var seat := int(burn.seat)
		lines.append(ManaBurnWindow.line_for(_is_you(seat), screen.config.seat_name(seat),
			int(burn.amount)))
		centers.append(territory_center(seat))
		seats.append(seat)
	if burn_window != null and is_instance_valid(burn_window):
		burn_window.queue_free()
	var over: bool = screen.game != null and screen.game.game_over
	burn_window = ManaBurnWindow.new()
	burn_window.paused = _paused
	burn_window.z_index = Z_UNDER_VERDICT if over else Z
	screen.add_child(burn_window)
	if ManaBurnWindow.style() == ManaBurnWindow.STYLE_WINDOW and not over:
		var grow := window_scale(ManaBurnWindow.PICTURE.y * ManaBurnWindow.WINDOW_SCALE + 2.0, seats)
		burn_window.open_window(lines, centers, ManaBurnWindow.WINDOW_SCALE * grow)
		burn_window.closed.connect(_resume)
	else:
		burn_window.open_notice(lines, strip_corner(ManaBurnWindow.STRIP_HEIGHT), _bar_scale())


# ------------------------------------------------------------ a card's coin --

## A flip: [param seat] (as this screen numbers its seats) flipped for
## [param card] and [param won] or lost. Shown as the switch says; a flip
## told while a window is up joins its run.
func note_flip(seat: int, won: bool, card: String) -> void:
	var how := CoinFlipShow.stored_style()
	if how == CoinFlipShow.STYLE_OFF or seat < 0 or seat > 1 or screen == null \
			or not is_inside_tree():
		return
	var flip := {"player": seat, "won": won, "source": card}
	if coin_show != null and is_instance_valid(coin_show) and coin_show.style == how \
			and coin_show.phase != CoinFlipShow.Phase.FADING \
			and coin_show.phase != CoinFlipShow.Phase.GONE:
		_flip_orders.append(_next_order())
		coin_show.add_flip(flip)
		return
	# A new window: nothing of an earlier one is still kept.
	_release(_NEVER)
	_flip_orders.clear()
	coin_show = CoinFlipShow.new()
	coin_show.config = screen.config
	coin_show.viewer = screen._human_seat()
	coin_show.both_human = screen._is_human(0) and screen._is_human(1)
	coin_show.style = how
	coin_show.still = CoinToss.current_style() == DuelOptions.COIN_INSTANT
	coin_show.paused = _paused
	coin_show.z_index = Z
	screen.add_child(coin_show)
	if how == CoinFlipShow.STYLE_WINDOW:
		coin_show.open(territory_center(seat), window_scale(CoinFlipShow.PANEL.y, [seat]))
		coin_show.flip_landed.connect(_on_flip_landed)
		coin_show.run_landed.connect(_on_run_landed)
		coin_show.finished.connect(_resume)
	else:
		coin_show.open(strip_corner(CoinFlipShow.STRIP_COIN + 12.0), _bar_scale())
	_flip_orders.append(_next_order())
	coin_show.add_flip(flip)


## Later than every order there is.
const _NEVER := 0x7fffffffffffffff


## Flip [param index] of the run has landed: what the screen was told
## between it and the next flip is given back, in order.
func _on_flip_landed(index: int) -> void:
	_release(_flip_orders[index + 1] if index + 1 < _flip_orders.size() else _NEVER)


## The last told flip has landed: everything kept is given back and the
## table is drawn as the engine now stands, under the window's last hold.
## Drawn at the end of the frame, never from here: a coin that comes down
## without turning lands inside the engine's own call, and a redraw there
## would run the standing orders in the middle of a resolution.
func _on_run_landed() -> void:
	_release(_NEVER)
	_resume()


# ---------------------------------------------- the bar under a centre window --

func _process(_delta: float) -> void:
	if screen == null or not is_instance_valid(screen):
		return
	var bar: Control = screen._situation_bar
	if bar == null:
		return
	var away := window_on_bar()
	if away == _bar_away:
		return
	_bar_away = away
	bar.visible = not away


## Is the bar put away now (a test asks)?
func bar_is_away() -> bool:
	return _bar_away


## Does a centre window — the X window, a "You select" window, the
## library's list — stand on the Situation Bar's seat? Never while a pile
## is open: the bar and the pile follow issue #20's rule then.
func window_on_bar() -> bool:
	if screen.graveyard_is_open():
		return false
	var bar: Control = screen._situation_bar
	var seat := Rect2(bar.global_position, bar.size * bar.scale)
	for window: Control in _centre_windows():
		var across := window.get_global_transform()
		if Rect2(across.origin, window.size * across.get_scale()).intersects(seat):
			return true
	return false


## The centre windows that are up: the X window, the mode window, the
## library's list, and a card's question (the window on its scrim).
func _centre_windows() -> Array[Control]:
	var out: Array[Control] = []
	for held: Variant in [screen._x_dialog, screen._mode_overlay, screen._search_dialog]:
		if _stands(held):
			out.append(held)
	var scrim: Variant = screen._choice_overlay
	if _stands(scrim):
		for child in (scrim as Control).get_children():
			if child is OriginalDialog and _stands(child):
				out.append(child)
	return out


static func _stands(window: Variant) -> bool:
	return window != null and is_instance_valid(window) and window is Control \
		and (window as Control).is_visible_in_tree() \
		and not (window as Control).is_queued_for_deletion()
