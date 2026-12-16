class_name CoinFlipShow
extends Control
## A CARD'S COIN FLIP, SHOWN ON THE TABLE — `[1997]` in what it is, ours
## in its coin; the duel-screen campaign of 2026-12-15.
##
## WHAT THE 1997 GAME DID, read from the install's own `Magic.exe` and its
## text tables (nothing here is copied from them):
##  - every card's flip went through the SAME window as the opening toss
##    (dialog template 240: two centred lines and the movie, no buttons),
##    and its top line was the CARD'S NAME — the card routines pass the
##    card's displayed name as the window's title;
##  - they pass 1 as the routine's last argument, so the window came up
##    whatever `Show coin flip animations` said: the switch took away the
##    movie, never the window (as [CoinToss] records for the opening);
##  - the window stayed until a key or a click, fifteen seconds at most;
##  - flips by one seat or the other were titled `Your flip` and `Opponent
##    flip` (`@PANDORAS_BOX`, `@MANACLASH`);
##  - before the flip the player CALLED it (`Call the coin flip:` /
##    `Heads.` / `Tails.`, `@BOTTLE_SULEIMAN`). NOT OURS, on the owner's
##    word: no card of ours has the player call, so Heads is simply the
##    flip won — Mana Clash's own words make heads the good face.
##
## OURS, behind a switch that is `Log only` unless chosen (the Duel Screen
## Options window, [DuelScreenOptions]):
##  - `Window (1997)`: the window, standing in the territory of the seat
##    whose flip opens the run. The card's name, whose flip it is, the
##    coin turning and landing on the WINNER'S deck color (the opening
##    toss strikes its coin the same way), `@DIALOG_COINFLIP`'s caption
##    and the verdict. A RUN of flips (Mana Clash) stays in one window:
##    later flips turn faster and a tally grows at its foot. ONE PRESS —
##    any key, mouse button or pad button — ends the turning and stands
##    every result of the run; a second closes the window; left alone it
##    closes [constant LAST_HOLD] seconds after the last coin lands. The
##    duel waits under it ([method holds_duel]), and until each coin has
##    landed the table keeps the picture and the sounds of the moment
##    before it ([method holds_table], [DuelTableNotices]);
##  - `Short notice`: a small coin and one line a flip on a strip over the
##    Situation Bar; no input, nothing held.
## With `Show coin flip animations` off the window opens with each coin
## already down — 1997's own rule for the switch. The 1997 MOVIE is the
## opening toss's alone: four seconds a flip is no way to show a run.
##
## NOTHING HERE IS RANDOM AND NOTHING DECIDES ANYTHING: the engine flipped
## already ([method MtgGame.flip_coin], on `MtgGame.rng`); this reports.
## THE CLOCK IS ITS OWN ([method advance]): frame time, never the wall's,
## and every picture of the turning coin is a function of that clock, so
## a test steps it and the Pause window can hold it ([member paused]).

## Whose flip it is (`@PANDORAS_BOX` 0; 1997's `Opponent flip` names the
## seat here, which serves a hotseat table too), and the verdicts — the
## log's own words.
const YOUR_FLIP := "Your flip"
const THEIR_FLIP := "%s's flip"
const YOU_WIN := "You win the flip"
const YOU_LOSE := "You lose the flip"
const THEY_WIN := "%s wins the flip"
const THEY_LOSE := "%s loses the flip"

const STYLE_KEY := "duel_card_coin_flips"
const STYLE_OFF := "off"
const STYLE_WINDOW := "window"
const STYLE_NOTICE := "notice"
const STYLES: Array[String] = [STYLE_OFF, STYLE_WINDOW, STYLE_NOTICE]
## The switch's words (Duel Screen Options).
const LABEL := "Coin flips from cards"
const STYLE_LABELS: Array[String] = ["Log only", "Window (1997)", "Short notice"]
const TIP := "When a card flips a coin: 1997's window in the flipping player's territory (a press ends the turning, a second closes it), a short line over the Situation Bar, or only the log's line. \"Show coin flip animations\" off shows the window with the coin already down."

const PANEL := Vector2(400, 300)
const COIN := 92.0
## The coin's place in the window (its top), and how far it rises.
const REST_Y := 94.0
const RISE := 22.0
## The strip's coin, and its line's letters.
const STRIP_COIN := 30.0
## Seconds: the first flip of a run turns and holds longer than the rest.
const FIRST_SPIN := 0.8
const FIRST_HOLD := 0.6
const NEXT_SPIN := 0.4
const NEXT_HOLD := 0.3
## With `Show coin flip animations` off: no turning, each flip this long.
const STILL_HOLD := 0.35
## The strip: each flip's line this long.
const NOTICE_STEP := 0.7
const LAST_HOLD := 1.0
const FADE := 0.2
const HALF_TURNS := 5
## The coin edge-on, at its thinnest.
const EDGE_ON := 0.06
## A card's name longer than this is a garbled one (a LAN peer's): cut.
const NAME_LIMIT := 64
## A tally of more faces than this a seat shows its last ones after "…".
const TALLY_FACES := 12
const DOUBLED_MS := ManaBurnWindow.DOUBLED_MS

enum Phase { IDLE, TURNING, HOLDING, LAST, FADING, GONE }

## Flip [param index] of the run has landed: what it decided may be seen
## and heard.
signal flip_landed(index: int)
## Every flip told so far has landed: the table may be drawn.
signal run_landed
## The window is closing: the duel goes on.
signal finished

var config: DuelConfig
## The seat the screen serves ("You"), and whether both seats are people
## at this screen (then nobody is "You").
var viewer := 0
var both_human := false
var style := STYLE_WINDOW
## No turning: `Show coin flip animations` is off.
var still := false
## Asked every frame and at every press: true while a window of the
## screen's own stands over this one (the Pause window, a Quit question) —
## the clock stands and the presses are not this window's.
var paused := Callable()
## The flips of the run, in order: `{player, won, source}`.
var flips: Array = []
## How many of them have landed.
var landed := 0
var phase: int = Phase.IDLE

var _clock := 0.0
var _span := 0.0
var _panel: Control
var _title: Label
var _who: Label
var _caption: Label
var _verdict: Label
var _tally: Label
var _coin: Control
var _faces: Array[Control] = []
var _coin_seat := -1
var _last_press_ms := -1000000
## The frame the window opened in: a press the fence plays again after a
## decision that ended then was made before it ([method ThinkGate.replays_before]).
var _opened_frame := -1


static func stored_style() -> String:
	var stored: Variant = Settings.get_value(STYLE_KEY, STYLE_OFF)
	return String(stored) if stored is String and STYLES.has(stored) else STYLE_OFF


static func set_stored_style(value: String) -> void:
	Settings.set_value(STYLE_KEY, value if STYLES.has(value) else STYLE_OFF)


## Build the window with its middle at [param center], drawn at [param
## window_scale] — or, for the notice, the strip with its top-left corner
## at [param center] — before the first flip is told.
func open(center: Vector2, window_scale := 1.0) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if style == STYLE_WINDOW:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_opened_frame = Engine.get_process_frames()
		_build_window()
		_panel.pivot_offset = PANEL * 0.5
		_panel.scale = Vector2(window_scale, window_scale)
		_panel.position = (center - PANEL * 0.5).round()
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_build_strip()
		_panel.scale = Vector2(window_scale, window_scale)
		_panel.position = center.round()


## One more flip of the run: `{player, won, source}`. Refused (false) once
## the window is closing — a later flip is a new window's.
func add_flip(flip: Dictionary) -> bool:
	if phase == Phase.FADING or phase == Phase.GONE:
		return false
	# What is told may be another computer's: a seat past the last is the
	# last, an answer that is no yes is a no, a name is cut.
	var seat: Variant = flip.get("player", 0)
	var won: Variant = flip.get("won", false)
	flips.append({"player": clampi(int(seat), 0, 1) if (seat is int or seat is float) else 0,
		"won": won is bool and won,
		"source": str(flip.get("source", "")).left(NAME_LIMIT)})
	if phase == Phase.IDLE or phase == Phase.LAST:
		_begin_next()
	return true


## Does the window hold the duel? From its first flip until it closes;
## the notice never does.
func holds_duel() -> bool:
	return style == STYLE_WINDOW and phase != Phase.FADING and phase != Phase.GONE \
		and not flips.is_empty()


## Does the table keep the moment before the flip? While a told flip has
## yet to land; the notice holds nothing.
func holds_table() -> bool:
	return holds_duel() and landed < flips.size()


func _process(delta: float) -> void:
	if paused.is_valid() and paused.call():
		return
	advance(delta)


## Move the show's clock on by [param seconds].
func advance(seconds: float) -> void:
	# A long step may cross several flips: each takes its own share.
	var guard := 0
	while seconds > 0.0 and phase != Phase.GONE and phase != Phase.IDLE and guard < 4096:
		guard += 1
		var room := maxf(_span - _clock, 0.0)
		var step := minf(seconds, room)
		_clock += step
		seconds -= step
		match phase:
			Phase.TURNING:
				_draw_turn(_clock / _span if _span > 0.0 else 1.0)
				if _clock >= _span:
					_land()
			Phase.HOLDING:
				if _clock >= _span:
					_begin_next()
			Phase.LAST:
				if _clock >= _span:
					_close()
			Phase.FADING:
				modulate.a = clampf(1.0 - _clock / FADE, 0.0, 1.0)
				if _clock >= _span:
					phase = Phase.GONE
					queue_free()


## Any key, mouse button, pad button or touch under the window is the
## window's alone ([method press]).
func _input(event: InputEvent) -> void:
	if ManaBurnWindow.touch_layer_owns(self, event):
		return   # the layer's own click on the lift is the press (rduel-1)
	if style != STYLE_WINDOW or phase == Phase.FADING or phase == Phase.GONE \
			or flips.is_empty() or not ManaBurnWindow.is_press(event):
		return
	if paused.is_valid() and paused.call():
		return   # the Pause window is over it: the press is that window's
	if ThinkGate.replays_before(_opened_frame):
		return   # made while the computer thought, before this window was there
	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	if now - _last_press_ms <= DOUBLED_MS:
		return
	_last_press_ms = now
	press()


## ONE PRESS: the turning ends and every flip of the run stands in the
## tally, the last one on the coin. A press with nothing left to turn
## closes the window.
func press() -> void:
	if style != STYLE_WINDOW or phase == Phase.FADING or phase == Phase.GONE:
		return
	if landed >= flips.size():
		if phase == Phase.LAST or phase == Phase.HOLDING:
			_close()
		return
	if phase == Phase.TURNING:
		_land()
	while landed < flips.size():
		_show_flip(landed)
		_land()
	_enter(Phase.LAST, LAST_HOLD)


# ------------------------------------------------------------ the phases --

func _enter(next: int, span: float) -> void:
	phase = next
	_clock = 0.0
	_span = span


## The next flip told and not yet shown begins — or, none left, the last
## hold.
func _begin_next() -> void:
	if landed >= flips.size():
		# The last flip has had the moment that just ended.
		_enter(Phase.LAST, maxf(LAST_HOLD - _span, 0.05))
		return
	_show_flip(landed)
	if style != STYLE_WINDOW or still:
		_land()
		return
	_enter(Phase.TURNING, FIRST_SPIN if landed == 0 else NEXT_SPIN)
	_draw_turn(0.0)


## Flip [param index] takes the window: its card, whose flip it is, its
## coin; the result's lines stay empty until it lands.
func _show_flip(index: int) -> void:
	var flip: Dictionary = flips[index]
	_title.text = str(flip.source)
	_title.visible = _title.text != ""
	_who.text = who_line(int(flip.player))
	_dress_coin(int(flip.player))
	if style == STYLE_WINDOW:
		_caption.text = ""
		_verdict.text = ""


## The flip showing lands: the coin on its face, the words, the tally.
func _land() -> void:
	var index := landed
	var flip: Dictionary = flips[index]
	var won := bool(flip.won)
	_faces[0].visible = won
	_faces[1].visible = not won
	_coin.scale = Vector2.ONE
	if style == STYLE_WINDOW:
		_coin.position.y = REST_Y
		_caption.text = result_line(won)
		_verdict.text = verdict_line(int(flip.player), won)
		_tally.text = tally_line(index + 1) if index > 0 else ""
	else:
		_verdict.text = "%s — %s" % [face_word(won), verdict_line(int(flip.player), won)]
	landed = index + 1
	flip_landed.emit(index)
	if landed >= flips.size():
		run_landed.emit()
	# A coin that came down without turning (the notice; animations off) is
	# shown its own moment even when it is the last one told so far: the
	# flips of one resolution are told one after another in a single call,
	# and each must be seen before the next takes the window.
	if style != STYLE_WINDOW:
		_enter(Phase.HOLDING, NOTICE_STEP)
	elif still:
		_enter(Phase.HOLDING, STILL_HOLD)
	elif landed >= flips.size():
		_enter(Phase.LAST, LAST_HOLD)
	else:
		_enter(Phase.HOLDING, FIRST_HOLD if index == 0 else NEXT_HOLD)


func _close() -> void:
	_enter(Phase.FADING, FADE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()


# -------------------------------------------------------------- the words --

## `@DIALOG_COINFLIP`'s caption, the opening toss's own two
## ([constant CoinToss.RESULT_LINES]): Heads is the flip won.
static func result_line(won: bool) -> String:
	return CoinToss.RESULT_LINES[CoinToss.HEADS if won else CoinToss.TAILS]


static func face_word(won: bool) -> String:
	return "Heads" if won else "Tails"


func _is_you(pid: int) -> bool:
	return pid == viewer and not both_human


func who_line(pid: int) -> String:
	return YOUR_FLIP if _is_you(pid) else THEIR_FLIP % _seat_name(pid)


func verdict_line(pid: int, won: bool) -> String:
	if _is_you(pid):
		return YOU_WIN if won else YOU_LOSE
	return (THEY_WIN if won else THEY_LOSE) % _seat_name(pid)


func _seat_name(pid: int) -> String:
	return config.seat_name(pid) if config != null else "Player %d" % (pid + 1)


## The run's first [param count] flips, a row a seat in the order they
## first flipped: "You: T H T    Wizard: T T H". A long row keeps its last
## [constant TALLY_FACES] faces after "…".
func tally_line(count: int) -> String:
	var seats: Array[int] = []
	var rows := {}
	for i in mini(count, flips.size()):
		var pid := int(flips[i].player)
		if not rows.has(pid):
			rows[pid] = []
			seats.append(pid)
		(rows[pid] as Array).append("H" if bool(flips[i].won) else "T")
	var parts: Array[String] = []
	for pid in seats:
		var faces: Array = rows[pid]
		var text := " ".join(PackedStringArray(faces))
		if faces.size() > TALLY_FACES:
			text = "… " + " ".join(PackedStringArray(faces.slice(faces.size() - TALLY_FACES)))
		parts.append("%s: %s" % ["You" if _is_you(pid) else _seat_name(pid), text])
	return "    ".join(PackedStringArray(parts))


# ------------------------------------------------------------- the window --

func _build_window() -> void:
	_panel = Control.new()
	_panel.name = "CoinFlipWindow"
	_panel.size = PANEL
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ground := OriginalDialog.frame("panel_stone")
	if ground != null:
		_panel.add_child(ground)
	else:
		var flat := Panel.new()
		flat.add_theme_stylebox_override("panel", OriginalDialog.panel_style("panel_stone", 0.0))
		flat.set_anchors_preset(Control.PRESET_FULL_RECT)
		flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(flat)
	add_child(_panel)
	_title = _line("Card", 20, 14, 44)
	_who = _line("Who", 16, 44, 70)
	_coin = Control.new()
	_coin.name = "Coin"
	_coin.size = Vector2(COIN, COIN)
	_coin.position = Vector2((PANEL.x - COIN) * 0.5, REST_Y)
	_coin.pivot_offset = _coin.size / 2.0
	_coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_coin)
	_caption = _line("Result", 18, 196, 222)
	_verdict = _line("Verdict", 18, 222, 250)
	_tally = _line("Tally", 15, 264, 288)


func _line(node_name: String, font_size: int, top: float, bottom: float) -> Label:
	var lab := OriginalDialog.ink_label("", font_size)
	lab.name = node_name
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.clip_text = true
	lab.set_anchors_preset(Control.PRESET_TOP_WIDE)
	lab.offset_left = 16
	lab.offset_right = -16
	lab.offset_top = top
	lab.offset_bottom = bottom
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(lab)
	return lab


# -------------------------------------------------------------- the strip --

func _build_strip() -> void:
	var strip := PanelContainer.new()
	strip.name = "CoinFlipNotice"
	strip.add_theme_stylebox_override("panel", OriginalDialog.bar_style(6.0))
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = strip
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	_coin = Control.new()
	_coin.name = "Coin"
	_coin.custom_minimum_size = Vector2(STRIP_COIN, STRIP_COIN)
	_coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_coin)
	_title = OriginalDialog.label("", 16)
	_title.name = "Card"
	row.add_child(_title)
	_who = OriginalDialog.label("", 16)
	_who.name = "Who"
	_who.visible = false
	row.add_child(_who)
	_verdict = OriginalDialog.label("", 16)
	_verdict.name = "Verdict"
	row.add_child(_verdict)


# --------------------------------------------------------------- the coin --

## The coin of [param pid]'s flip: its heads the flipping seat's deck
## color, its tails the other seat's (silver when both wear one color),
## as the opening toss strikes them.
func _dress_coin(pid: int) -> void:
	if pid == _coin_seat:
		return
	_coin_seat = pid
	for face in _faces:
		_coin.remove_child(face)
		face.queue_free()
	_faces.clear()
	for seat: int in [pid, 1 - pid]:
		var color := String(config.panel_colors[seat]) if config != null else "white"
		var face := CoinToss.build_face(color)
		face.set_anchors_preset(Control.PRESET_FULL_RECT)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.visible = false
		_coin.add_child(face)
		_faces.append(face)
	if config == null or config.panel_colors[0] == config.panel_colors[1]:
		_faces[1].modulate = CoinToss.COIN_REVERSE_TINT
	if style != STYLE_WINDOW:
		# The strip's coin is small: a thin rim, the symbol nearly to it.
		for face in _faces:
			var box := face.get_theme_stylebox("panel") as StyleBoxFlat
			if box != null:
				box.set_corner_radius_all(int(STRIP_COIN * 0.5))
				box.set_border_width_all(2)
				box.shadow_size = 0
			for mark in face.get_children():
				if mark is Control:
					(mark as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,
						Control.PRESET_MODE_MINSIZE, 5)
	_faces[0].visible = true


## Which face is up [param progress] (0 to 1) through a turn that ends on
## [param won]: 0 the flipper's (heads), 1 the other. The coin swaps face
## at the middle of each of its [constant HALF_TURNS] half-turns.
static func face_at(progress: float, won: bool) -> int:
	var swaps := clampi(int(floor(clampf(progress, 0.0, 1.0) * HALF_TURNS + 0.5)), 0, HALF_TURNS)
	var last := 0 if won else 1
	return last if (HALF_TURNS - swaps) % 2 == 0 else 1 - last


## How flat the coin is drawn at [param progress]: 1 face-on, [constant
## EDGE_ON] at the middle of a half-turn.
static func squash_at(progress: float) -> float:
	var turn := clampf(progress, 0.0, 1.0) * HALF_TURNS
	return maxf(EDGE_ON, absf(cos(PI * turn)))


## How far above its rest the coin is at [param progress].
static func rise_at(progress: float) -> float:
	return RISE * sin(PI * clampf(progress, 0.0, 1.0))


func _draw_turn(progress: float) -> void:
	var won := bool(flips[landed].won)
	var up := face_at(progress, won)
	_faces[up].visible = true
	_faces[1 - up].visible = false
	_coin.scale = Vector2(1.0, squash_at(progress))
	_coin.position.y = REST_Y - rise_at(progress)
