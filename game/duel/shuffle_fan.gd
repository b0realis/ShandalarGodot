class_name ShuffleFan
extends Control
## THE OPENING SHUFFLE, SEEN — `[QoL]` after `[1997]`, behind [method
## DuelOptions.shuffle_animation] (on unless switched off since 2026-12-08,
## the owner's "should be default on"; opt-in at first, the owner, 2026-12-05:
## *"The original had a deck mix animation with a card mixing sound at the
## beginning of match. Maybe we can try to implement it (as a tween or
## code-made animation) with og sound. And keep it as a pure opt-in option
## with setting in options."*).
##
## WHAT 1997 DID (rlerrr's matching decompilation, the duel's library
## window, `wndproc_MAGICGAME_LibraryClass` on its shuffle message —
## described here, never copied): `Shuffle.wav`, then a ROW OF CARD BACKS
## laid out of the library to the right, each 15% of a card further on —
## as many as a third of the library's cards, at least five and at most a
## hundred (a fifth, at least four, on a machine Windows called slow), each
## the size of the pile's top card — and then taken back from the right
## end, one by one. It had no timer: it ran as fast as Windows drew the
## windows. Ours: the same row out of every library at once, laid out and
## gathered on a clock of about the sound's length (`Shuffle.wav`, 0.9 s),
## each card sliding from the pile to its place and back; over the table,
## answering only a press, which ends it ([method hurry]), and gone when
## it is done ([signal finished]).

## The row is laid out and gathered back; this node frees itself.
signal finished
## A press ended the row early ([method hurry]); its sound may stop with it.
signal hurried

## Each card this much of a card's width right of the one before [1997].
const STEP := 0.15
## The most cards a row holds [1997].
const MOST := 100
## The row is laid out over this long, the last card leaving the pile at
## its end; it rests [constant HOLD]; then it is gathered back, the
## rightmost card first, over [constant GATHER]. Each card's own move
## between the pile and its place takes [constant SLIDE].
const DEAL := 0.42
const HOLD := 0.08
const GATHER := 0.36
const SLIDE := 0.09
## Behind the coin toss (250) and the splash (260), over the table.
const LAYER := 240

## The rows: one per pile, each `{origin: Vector2, width: float, cards:
## Array[Control]}`, the cards in order from the pile out.
var _rows: Array[Dictionary] = []
var _clock := 0.0
var _done := false


## How many card backs a library of [param cards] lays out [1997]: all of
## a small one, a third of a larger one but never fewer than five, never
## more than [constant MOST].
static func cards_for(cards: int) -> int:
	var count := clampi(cards, 0, MOST)
	if count > 5:
		count = maxi(count / 3, 5)
	return count


## The seconds from the first card out to the last back on its pile: the
## last card's move out, the rest, the gathering, the first card's move
## back ([method _returns]).
static func length() -> float:
	return DEAL + SLIDE + HOLD + GATHER + SLIDE


## The piles to lay rows out of: for each library, the global rectangle
## of its TOP card back (the last [TextureRect] of [param stacks]' entry —
## the duel's library stacks draw their front sheet last) and the number
## of cards in it, `{rect: Rect2, count: int}`. A library with no cards or
## no drawn sheet lays nothing.
static func piles_of(stacks: Array, counts: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in mini(stacks.size(), counts.size()):
		var stack := stacks[i] as Control
		var count := int(counts[i])
		if stack == null or not is_instance_valid(stack) or count <= 0:
			continue
		var front: TextureRect = null
		for child in stack.get_children():
			if child is TextureRect and (child as TextureRect).visible:
				front = child
		if front == null:
			continue
		var rect := front.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		out.append({"rect": rect, "count": count})
	return out


## Lay the rows out of [param piles] ([method piles_of]) in [param back],
## the card back the table wears (null: a plain dark card). Returns when
## the rows are gathered ([signal finished]); the node frees itself then.
## Nothing to lay out finishes at once.
func run(piles: Array[Dictionary], back: Texture2D) -> void:
	build(piles, back)
	if _rows.is_empty():
		_finish()
		return
	await finished


## The cards of every row, made and hidden on their piles. [method run]
## calls it; a test may, then drive the clock with [method advance].
func build(piles: Array[Dictionary], back: Texture2D) -> void:
	name = "ShuffleFan"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = LAYER
	for pile in piles:
		var rect: Rect2 = pile["rect"]
		var count := cards_for(int(pile["count"]))
		var cards: Array[Control] = []
		for i in count:
			var card := _card(back, rect.size)
			card.visible = false
			add_child(card)
			card.global_position = rect.position
			cards.append(card)
		if not cards.is_empty():
			_rows.append({"origin": rect.position, "width": rect.size.x, "cards": cards})
	set_process(not _rows.is_empty())


func _process(delta: float) -> void:
	advance(delta)


# --- smoothness campaign 2026-12-07, duel 5: the row can be hurried ---
## ONE PRESS ENDS THE ROW (the toss's "one press, one part", [method
## CoinToss.hurry]). The row was the only wait of the opening that no press
## shortened: Space, Return, a click or a tap during it were lost, and its
## 1.04 s stood between the splash and the coin in every duel. A press now
## gathers every card at once — on the next frame, so the press is spent
## here and never reaches the coin that follows ([signal finished]) — and
## the coin still plays. Untouched, the row is what it was. Never while
## the row is held (the Pause window or a held duel's question: this node
## disabled, [method DuelScreen._hold_opening]). The duel screen sends its
## confirm keys here; a click or a touch arrives by [method _input]. True
## when the press ended the row.
func hurry() -> bool:
	if _done or _clock >= length() or _rows.is_empty() \
			or not is_inside_tree() or not can_process():
		return false
	_clock = length()
	hurried.emit()
	return true


## A click or a tap anywhere ends the row ([method hurry]); the click goes
## on to whatever it was on, as one does during the coin's spin.
func _input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed \
		and event.button_index == MOUSE_BUTTON_LEFT
	var tap: bool = event is InputEventScreenTouch and event.pressed
	if click or tap:
		hurry()
# --- end smoothness campaign 2026-12-07, duel 5 ---


## Move the clock on by [param seconds] and place every card for it.
func advance(seconds: float) -> void:
	if _done:
		return
	_clock += maxf(seconds, 0.0)
	for row in _rows:
		var cards: Array = row["cards"]
		var count := cards.size()
		for i in count:
			var card: Control = cards[i]
			var out := clampf((_clock - _leaves(i, count)) / SLIDE, 0.0, 1.0)
			var back_in := clampf((_clock - _returns(i, count)) / SLIDE, 0.0, 1.0)
			var reach := _ease(out) * (1.0 - _ease(back_in))
			card.visible = out > 0.0 and back_in < 1.0
			card.global_position = Vector2(row["origin"]) \
				+ Vector2(STEP * float(row["width"]) * float(i) * reach, 0.0)
	if _clock >= length():
		_finish()


## Whether the rows are all gathered.
func is_done() -> bool:
	return _done


## The cards of row [param row] (tests).
func row_cards(row: int) -> Array:
	return _rows[row]["cards"] if row < _rows.size() else []


## When card [param i] of [param count] leaves the pile: the row is laid
## out from the pile outward, the last card at [constant DEAL].
static func _leaves(i: int, count: int) -> float:
	return DEAL * float(i) / float(maxi(count - 1, 1))


## When it starts back: the rightmost card first, the first card last.
static func _returns(i: int, count: int) -> float:
	return DEAL + SLIDE + HOLD + GATHER * float(count - 1 - i) / float(maxi(count - 1, 1))


static func _ease(t: float) -> float:
	return 1.0 - (1.0 - t) * (1.0 - t)


func _card(back: Texture2D, card_size: Vector2) -> Control:
	if back != null:
		var picture := TextureRect.new()
		picture.texture = back
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_SCALE
		picture.size = card_size
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return picture
	var plain := ColorRect.new()
	plain.color = Color(0.16, 0.10, 0.22)
	plain.size = card_size
	plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return plain


func _finish() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	finished.emit()
	queue_free()
