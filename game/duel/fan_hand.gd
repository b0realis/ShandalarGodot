class_name FanHand
extends Control
## The 1997 fanned hand: cards overlap in an arc, tilting outward from the
## center, and rise on hover. A plain Control (NOT a Container — containers
## reset child rotation, the tapped-card lesson) that lays out its
## MiniCard children whenever [method relayout] is called.
##
## A ROW SHOWS SEVEN CARDS AT MOST and the fan is only as wide as its row,
## centred under its home; a grip at its top left moves the whole fan
## (hfan round 3, 2026-12-19: see "THE COMPACT, MOVABLE FAN" below). A hand
## bigger than a row goes on in a second row behind — both rows sliding as
## one past two rows' worth — or, on the upright table always and sideways
## when `Big hand:` says `Sliding row`, stays ONE row that slides (campaign
## 2026-12-18, hfan; the owner's pick "B one sliding row"): see "THE
## SLIDING ROW" below. A controller walks it card by card, the view
## following, and picks it up by its grip (campaign 2026-12-20, fpad): see
## "THE PAD'S WAY".

## THE CARD SIZE IS NOT THE FAN'S TO CHOOSE. This constant used to read
## `Vector2(96, 120)` — TALLER than wide, where [constant MiniCard.SIZE] is
## `132 x 106`, WIDER than tall — and `relayout` forced it onto every card
## it dealt. That is the same defect `graveyard_view.gd` carried with its
## own `Vector2(96, 134)`: a mini card anchors its name band, its mana
## stripes, its badges, its damage marker and its P/T as FRACTIONS of its
## own face, so squashing the widget into another aspect puts every one of
## them somewhere else. The fan was the hand the owner was looking at when
## they said the hand cards and the table cards were different dimensions.
##
## The name is kept (callers and `tests/ui/test_fan_hand.gd` measure by
## it) but it is now an ALIAS, not a number: there is one card size.
const CARD_SIZE := MiniCard.SIZE
const MAX_TILT_DEGREES := 9.0
const ARC_DROP := 14.0
const HOVER_RAISE := 22.0

## The tightest overlap a card may be dealt at and still READ. Measured,
## not guessed: at 39px of exposure a card shows about five characters of
## its name ("Savan|White|Serra|Crusad") and the row is a smear; 56 leaves
## the name legible. It is an ABSOLUTE figure and so it survived the card
## growing from 96 to 132 wide — the exposed strip is name, the name font
## is one fixed size ([constant MiniCard.NAME_FONT_SIZE]), and the name
## starts 6px inside the card whatever the card's width. Once one row
## cannot hold the hand at this spacing (or holds seven, [constant
## ROW_MOST]) the overflow goes to a SECOND ROW BEHIND the first — the
## owner's call: the fan may be truncated, but a big hand grows backwards
## rather than squeezing — or the row slides.
const MIN_SPACING := 56.0

## The LOOSEST a small hand is dealt at: three quarters of a card, so even
## a two-card hand still reads as a fan of overlapping cards rather than a
## gapped row. (It was a bare `72.0` while a card was 96 wide — the same
## three quarters, written as a number that then went stale.)
const MAX_SPACING := MiniCard.SIZE.x * 0.75

## How far the back row sits above the front one, so its card tops peek
## out behind — a whole title bar's worth ([constant MiniCard.SIZE]'s band
## runs to y 18) plus room to read it. Also how much taller the whole fan
## gets when it opens.
const BACK_ROW_RISE := 32.0

## What ONE row of the fan costs in height, and every term is derived:
## the top margin, the deepest the arc drops a card ([constant ARC_DROP]
## at the ends), the card itself, and the bleed the ±9° tilt sweeps below
## the pivot (`SIZE.x / 2 * sin 9°` ≈ 10). Nothing here is a measured
## constant that can go stale when the card changes size.
const ONE_ROW_HEIGHT := 8.0 + ARC_DROP + MiniCard.SIZE.y + 12.0

## Z-range base for the FRONT row. The back row uses 0..n and the front
## 100..100+n, so the two never interleave. Both stay POSITIVE on
## purpose: a Control's z_index is relative to its parent, so a negative
## value puts the card behind the parent's siblings — the first attempt
## used -100 and the back row vanished behind the table itself.
const FRONT_Z := 100

## THE FAN ON FULL SCREEN SHOWS SEVEN CARDS A ROW AT MOST (the owner,
## 2026-12-19: "The fan on full screen should have 7 cards max!" — and,
## asked where, "Everywhere - the goal is to make the fan more compact and
## not take the whole screen width"). Fewer where seven would not read
## ([method row_capacity]: six on the 150% upright canvas).
const ROW_MOST := 7


func _init() -> void:
	set_meta(&"pad_wheel", true)    # the pad's right stick is its wheel ([PadScroll])
	custom_minimum_size = Vector2(0, ONE_ROW_HEIGHT)
	clip_contents = false
	# A moved fan is drawn at a place on the canvas, so it follows its home
	# row as the table lays that out ([method _apply_place]).
	set_notify_transform(true)
	# The pad layer asks the fan where its D-pad goes ("THE PAD'S WAY").
	add_to_group(PAD_GUIDE_GROUP)


## How many cards one row can hold at [param width] before the overlap
## gets tighter than MIN_SPACING.
static func row_capacity(width: float) -> int:
	var usable := width - CARD_SIZE.x - 20.0
	if usable <= 0.0:
		return 1
	return maxi(1, int(usable / MIN_SPACING) + 1)


## How many cards a row of this fan shows: seven, or as many as read.
func row_most() -> int:
	return clampi(row_capacity(size.x), 1, ROW_MOST)


## How many rows the fan deals now (1 or 2).
func rows() -> int:
	return _rows


func relayout() -> void:
	var cards := get_children()
	var n := cards.size()
	# A CARD KEPT OVER A REDRAW STAYS RAISED (review 2026-11-21): the duel
	# keeps an unchanged card's widget, so the one under the pointer hears
	# no second `mouse_entered` to lift it again. [method _settle] forgets
	# the card before it asks for this, so a pointer that left still drops.
	var lifted := _raised
	_raised = null   # every card is about to be put back on the arc
	_load_place()
	# Split into rows: one while the hand fits a row (seven at most), two
	# when it does not — unless the row slides (upright, or `Sliding row`).
	# The BACK row takes the first (older) cards and is drawn behind, so the
	# cards you drew most recently are the ones fully in front. Past two
	# rows' worth, both rows slide as one.
	var cap := row_most()
	var two := n > cap and not slides()
	_rows = 2 if two else 1
	_content_h = ONE_ROW_HEIGHT + (BACK_ROW_RISE if two else 0.0)
	if size.x > 0.0 and n > (cap if slides() else 2 * cap):
		_slide_layout(cards, two)
	else:
		_leave_slide(cards)
		var back_count := (n / 2 + n % 2) if two else 0     # the larger half goes behind
		# With two rows the fan is BACK_ROW_RISE taller, so the front row
		# moves down by exactly that much and stays where a one-row fan
		# sits; the back row occupies the new space above it.
		var front_top := 8.0 + (BACK_ROW_RISE if two else 0.0)
		var back := _lay_row(cards.slice(0, back_count), 8.0, true)
		var front := _lay_row(cards.slice(back_count), front_top, false)
		var left := minf(back.x, front.x)
		var right := maxf(back.y, front.y)
		if n == 0:
			left = size.x / 2.0
			right = left
		# The fan as drawn: its rows and the sweep of their tilt.
		_home_box = Rect2(left - TILT_SWING, 0.0, right - left + 2.0 * TILT_SWING, _content_h)
		_row_left = left
	_place_grip(n)
	_apply_place(cards)
	if lifted != null and is_instance_valid(lifted) and lifted.get_parent() == self \
			and lifted.visible and not lifted.is_queued_for_deletion():
		_raise(lifted)


## Deal one row of the fan at [param top]; its left and right ends (x).
## [param behind] drops it below the front row's whole z-range so the rows
## never interleave.
func _lay_row(cards: Array, top: float, behind: bool) -> Vector2:
	var n := cards.size()
	if n == 0:
		return Vector2(INF, -INF)
	# Overlapping spread, centered; never wider than the row itself.
	var spacing: float = minf(MAX_SPACING,
		(size.x - CARD_SIZE.x - 20.0) / maxf(n - 1, 1))
	var total: float = spacing * (n - 1) + CARD_SIZE.x
	var start_x: float = (size.x - total) / 2.0
	for i in n:
		var card: Control = cards[i]
		var t := 0.5 if n == 1 else float(i) / (n - 1)
		card.size = CARD_SIZE
		card.pivot_offset = Vector2(CARD_SIZE.x / 2.0, CARD_SIZE.y)
		card.rotation_degrees = lerpf(-MAX_TILT_DEGREES, MAX_TILT_DEGREES, t)
		card.position = Vector2(start_x + i * spacing,
			top + ARC_DROP * 4.0 * (t - 0.5) * (t - 0.5))
		card.z_index = (_back_z() + i) if behind else FRONT_Z + i
		_wire(card)
	return Vector2(start_x, start_x + total)


## Once a card: a kept card comes through here on every redraw, and a
## bound callable is not the bare one `is_connected` would ask for. The
## press, the drag and the wheel go to [method _on_card_input], which does
## nothing unless the row slides.
func _wire(card: Control) -> void:
	if card is BaseButton and not card.has_meta(&"fan_wired"):
		card.set_meta(&"fan_wired", true)
		card.mouse_entered.connect(_raise.bind(card))
		card.mouse_exited.connect(_settle.bind(card))
		card.gui_input.connect(_on_card_input.bind(card))


## The one card currently lifted by the pointer, or null. See [method _raise].
var _raised: Control = null


## Lift the card under the pointer clear of its neighbours.
##
## Two defects were fixed here together, both of them only visible with a
## hand big enough to fan:
##
##   1. **The card crept.** `mouse_entered` can fire more than once
##      without an intervening `mouse_exited` — `relayout` moves cards
##      about UNDER the pointer, and every move re-enters the one it lands
##      on — and each fire subtracted another [constant HOVER_RAISE]. The
##      raised card is remembered so a card can only be up once.
##   2. **Hovering a front card pushed it BACK.** The lift set `z_index =
##      100`, which is exactly [constant FRONT_Z], i.e. the z of the
##      LEFTMOST front card — so hovering any card but that one moved it
##      UNDER its right-hand neighbours instead of over them. The raised
##      card now goes above the whole front row.
func _raise(card: Control) -> void:
	if _raised == card or not is_instance_valid(card):
		return
	_raised = card
	card.position.y -= HOVER_RAISE
	# A sliding row keeps its cards under the tabs ([constant SLIDE_RAISED_Z]).
	card.z_index = SLIDE_RAISED_Z if _sliding else FRONT_Z + get_child_count() + 1


func _settle(_card: Control) -> void:
	_raised = null
	relayout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		relayout()
	elif what == NOTIFICATION_TRANSFORM_CHANGED:
		_follow_home()     # the floor moved under the fan: back over its home row
		if _free_at != null and not _following:
			# A moved fan stays where it was put while its home row moves.
			_following = true
			relayout()
			_following = false
	elif what == NOTIFICATION_ENTER_TREE:
		# On its floor again, or taken off it (the upright table): the home
		# row is there only while the fan stands over it.
		_sync_home()
		_follow_home()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_home()       # a hidden fan gives its row back, as it always did
	elif what == NOTIFICATION_EXIT_TREE:
		_pad_put_down()


# ======================================================= THE SLIDING ROW ==
#
# The owner, 2026-12-18, on a 720x1280 phone: "What if there are many more
# cards in hand? Maybe left and right arrows to cycle?" — then, shown the
# three ways side by side (hfan), "B one sliding row", knowing it also
# changes the hands of 9 to 16 cards that two rows held legibly; and, for
# the sideways table, "A Duel Screen Options choice", `Big hand:` `Two
# rows` (the default) / `Sliding row`. `[QoL]`: the 1997 duel had no fan to
# port (its hand is the window, [StackHand]).
#
# Once the hand no longer fits a row ([method row_most]: seven at most),
# the fan is one row that slides — with `Two rows`, past two rows' worth,
# both rows slide as one. Its window shows a row's worth at the spacing a
# row of that many gets (never below [constant MIN_SPACING], never above
# [constant MAX_SPACING]), and it slides:
#
#  * under a finger or a held mouse button: a press on a card or on the
#    fan that travels more than [constant SLIDE_SLOP] sideways slides the
#    row with it and the card's own press is called off, so a drag never
#    plays a card; a press that stays inside the slop is a tap, as ever
#    (the Showcase raised by a touch is the hover's, untouched); let go, it
#    glides to the nearest whole card;
#  * by the wheel over the fan — and so by a pad's right stick, which
#    [PadControls] turns into the wheel — a card a notch: up (or left)
#    toward the hand's first card, down (or right) toward its newest, as
#    the 1997 window's ▲ / ▼ go ([StackHand]);
#  * by a tab at each end ([member _ends], an INTERNAL child, so neither
#    the duel's [method DuelScreen._lay_slots] nor [method relayout] takes
#    it for a card), hugging the row: a press glides the row most of its
#    width that way; a tab dims at its end, and GLOWS while a card you can
#    play now lies that way (the castable yellow of the names,
#    [method MiniCard.name_color]). The 1997 window's arrows keep their own
#    meaning — lit while more cards lie that way (the owner, "Keep them
#    different"). A card slides under a tab but never out past it;
#  * with a slim bar under the row: where the view stands in the hand.
#
# At rest the row ends with the hand's newest card drawn whole; a card more
# (a draw) brings it back to rest, a card played leaves the view where it
# is — the view is kept as a distance back from the newest card, the 1997
# window's own rule ([method StackHand._windowed]). A hand that fits a row
# is the fan as it was. Nothing here reaches the engine or the wire: a LAN
# seat and an open hotseat's fan slide on their own screen.

## The Duel Screen Options row (sideways; upright the fan always slides).
const BIG_HAND_KEY := "duel_big_hand"
const TWO_ROWS := 0
const SLIDING_ROW := 1
const BIG_HAND_DEFAULT := TWO_ROWS
const BIG_HAND_LABEL := "Big hand"
const BIG_HAND_WORDS: Array[String] = ["Two rows", "Sliding row"]
const BIG_HAND_TIP := "With the hand shown as a fan of cards, a row holds up to seven cards. A bigger hand goes on in a second row behind it (both rows slide past fourteen), or stays one row that you slide with a finger, the mouse wheel or the arrows at its ends. On the upright table the fan always slides."

## A press must travel this far sideways to slide the row; less is a tap.
## Under the touch layer's own slop ([constant TouchGestures.SLOP]), so a
## finger's drag always arrives as one.
const SLIDE_SLOP := 8.0
## A tab's width, and how far the fan may reach past its home row's edge
## (the upright table's 10-unit margin to the screen's edge).
const ARROW_W := 32.0
const ARROW_OUT := 10.0
## How far an end card's top corner swings out at the 9 degree tilt
## (`CARD_SIZE.y * sin 9°`), so the end card's name clears a tab.
const TILT_SWING := 17.0
## Between the window's edge and its tab: the swing and a hair.
const TAB_GAP := 2.0 + TILT_SWING
## The z of a sliding row's cards: the back row under [constant FRONT_Z],
## the front row a little over it (ties fall to the tree's order, which is
## the hand's), a raised card over both, and the tabs and the grip over all
## — and every one of them under the upright table's bars laid flat over
## the Situation Bar ([constant UprightTable.STRIP_Z], 120).
const SLIDE_FRONT_SPAN := 9
const SLIDE_RAISED_Z := FRONT_Z + 12
const ENDS_Z := FRONT_Z + 15
## The slim bar under the row, and how far above the fan's foot it lies.
const BAR_SIZE := Vector2(180.0, 6.0)
const BAR_LIFT := 14.0
## A tab's press, and a drag let go, glide the row this long.
const GLIDE_SECONDS := 0.16
## The tabs' hints (the 1997 window's arrows say `Scroll up` / `Scroll down`).
const HINT_BACK := "Scroll left"
const HINT_ON := "Scroll right"

## The upright table sets this: there the fan always slides, its grip is a
## finger large, and it remembers its own place ([constant POS_KEY_UPRIGHT]).
var upright := false:
	set(value):
		if upright == value:
			return
		upright = value
		_back = 0.0
		_sync_home()
		relayout()
		_follow_home()

## How far the view stands back from rest (the newest card whole at the
## row's right end), in units; and the most it can.
var _back := 0.0
var _room := 0.0
## Laid out as a sliding row now; its window (home units), its spacing and
## the cards a row of it shows.
var _sliding := false
var _window := Vector2.ZERO
var _spacing := MIN_SPACING
var _shown := 1
var _rows := 1
var _content_h := ONE_ROW_HEIGHT
## How many cards the last layout dealt: one more is a card drawn.
var _laid_count := -1
## A castable card lies off the view to the left / to the right.
var _lit: Array[bool] = [false, false]
var _ends: SlideEnds = null
var _glide: Tween = null
var _glide_to_back := 0.0
## The press being followed: where it began (fan units), the view then,
## the card it began on, and whether it has become a slide.
var _pressing := false
var _dragging := false
var _press_x := 0.0
var _press_back := 0.0
var _press_card: BaseButton = null


static func big_hand() -> int:
	var raw: Variant = Settings.get_value(BIG_HAND_KEY, BIG_HAND_DEFAULT)
	return SLIDING_ROW if (raw is int or raw is float) and int(raw) == SLIDING_ROW else TWO_ROWS


static func set_big_hand(value: int) -> void:
	Settings.set_value(BIG_HAND_KEY, SLIDING_ROW if value == SLIDING_ROW else TWO_ROWS)


## Whether a hand past a row slides here (upright, or chosen).
func slides() -> bool:
	return upright or big_hand() == SLIDING_ROW


## Laid out as a sliding row now.
func sliding() -> bool:
	return _sliding


## How far the view stands back from rest, and the most it can.
func slide_back() -> float:
	return _back


func slide_room() -> float:
	return _room


## The gap between two cards of the sliding row.
func slide_spacing() -> float:
	return _spacing


## The row's window: where its cards stand clear of the tabs (home units,
## before a move: [method shift]).
func window_x() -> Vector2:
	return _window if _sliding else Vector2(0.0, size.x)


## A tab's step: the cards the window shows, less one, so the card at the
## far edge stays in view.
func slide_step() -> float:
	return float(maxi(1, _shown - 1)) * _spacing


## Slide the view [param units] back toward the hand's first card (less
## than 0: toward its newest), never past either end; [param glide] eases it.
func slide_by(units: float, glide := false) -> void:
	var from := _glide_to_back if _glide != null and _glide.is_valid() else _back
	_slide_to(from + units, glide)


func _slide_to(back: float, glide: bool) -> void:
	var target := clampf(back, 0.0, _room)
	if glide and is_inside_tree():
		_kill_glide()
		_glide_to_back = target
		_glide = create_tween()
		_glide.tween_method(_set_back, _back, target, GLIDE_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		return
	_kill_glide()
	_set_back(target)


## The tab toward the first card (-1) or the newest (1), or null.
func tab(dir: int) -> Button:
	if _ends == null:
		return null
	return _ends.tabs[0 if dir < 0 else 1]


## Whether that tab glows: a card you can play now lies off the view that way.
func tab_lit(dir: int) -> bool:
	return _sliding and _lit[0 if dir < 0 else 1]


## The slim bar's rect as drawn (canvas units), or an empty rect.
func bar_rect() -> Rect2:
	if _ends == null or not _ends.is_visible_in_tree():
		return Rect2()
	return _ends.get_global_transform() * _ends.bar


func _set_back(value: float) -> void:
	_back = clampf(value, 0.0, _room)
	if _sliding:
		relayout()


func _kill_glide() -> void:
	if _glide != null and _glide.is_valid():
		_glide.kill()
	_glide = null


## Lay the cards out as a sliding row — two rows sliding as one with
## [param two] (the section's doc).
func _slide_layout(cards: Array, two: bool) -> void:
	var n := cards.size()
	if n > _laid_count:
		_back = 0.0      # a card drawn: back to rest, to show it
		_kill_glide()
	_laid_count = n
	_sliding = true
	# The window: a row's worth of cards at the spacing that row gets, with
	# a tab hugging each end, centred under the fan's home.
	var room_w := size.x + 2.0 * ARROW_OUT - 2.0 * (ARROW_W + TAB_GAP)
	_shown = clampi(int((room_w - CARD_SIZE.x) / MIN_SPACING) + 1, 1, row_most())
	_spacing = MIN_SPACING if _shown <= 1 \
		else minf(MAX_SPACING, (room_w - CARD_SIZE.x) / (_shown - 1))
	var win := _spacing * (_shown - 1) + CARD_SIZE.x
	var x0 := (size.x - win) / 2.0
	var x1 := x0 + win
	_window = Vector2(x0, x1)
	var split := (n / 2 + n % 2) if two else 0
	var lines: Array = [cards.slice(0, split), cards.slice(split)] if two else [cards]
	var longest := 0.0
	for line: Array in lines:
		longest = maxf(longest, _spacing * (line.size() - 1) + CARD_SIZE.x)
	_room = maxf(longest - win, 0.0)
	_back = clampf(_back, 0.0, _room)
	var outer_left := x0 - TAB_GAP - ARROW_W
	var outer_right := x1 + TAB_GAP + ARROW_W
	var lit_left := false
	var lit_right := false
	for li in lines.size():
		var line: Array = lines[li]
		var behind := two and li == 0
		var top := 8.0 + (BACK_ROW_RISE if two and not behind else 0.0)
		var k := line.size()
		# At rest every row ends with its newest card at the window's edge.
		var start := x1 - (_spacing * (k - 1) + CARD_SIZE.x) + _back
		for i in k:
			var card: Control = line[i]
			var x := start + i * _spacing
			var strip := CARD_SIZE.x if i == k - 1 else _spacing
			# A card slides under a tab but is never drawn out past it, so
			# no click, hover or pad hop can find it there.
			var seen := x >= outer_left - 0.5 and x + CARD_SIZE.x <= outer_right + 0.5
			card.visible = seen
			if seen:
				card.remove_meta(&"fan_slid_off")
			else:
				card.set_meta(&"fan_slid_off", true)
			var t := clampf((x + CARD_SIZE.x / 2.0 - x0) / maxf(win, 1.0), 0.0, 1.0)
			card.size = CARD_SIZE
			card.pivot_offset = Vector2(CARD_SIZE.x / 2.0, CARD_SIZE.y)
			card.rotation_degrees = lerpf(-MAX_TILT_DEGREES, MAX_TILT_DEGREES, t)
			card.position = Vector2(x, top + ARC_DROP * 4.0 * (t - 0.5) * (t - 0.5))
			card.z_index = (_back_z() + mini(i, FRONT_Z - 40)) if behind \
				else FRONT_Z + mini(i, SLIDE_FRONT_SPAN)
			_wire(card)
			var reads := x >= x0 - 6.0 and x + strip <= x1 + 6.0
			if not reads and card is MiniCard and (card as MiniCard).castable:
				if x < x0:
					lit_left = true
				else:
					lit_right = true
	_lit = [lit_left, lit_right]
	_home_box = Rect2(outer_left, 0.0, outer_right - outer_left, _content_h)
	_dress_ends(win)


## Back to the rows that do not slide: every card the slide hid shows
## again, the tabs go, and the view's distance from rest is forgotten.
func _leave_slide(cards: Array) -> void:
	_laid_count = cards.size()
	if not _sliding and _ends == null:
		return
	_sliding = false
	_back = 0.0
	_room = 0.0
	_kill_glide()
	_end_press()
	for c in cards:
		if (c as Node).has_meta(&"fan_slid_off"):
			(c as Control).visible = true
			(c as Node).remove_meta(&"fan_slid_off")
	if _ends != null:
		_ends.visible = false


## Put the tabs and the bar round the row (home units; [method
## _apply_place] carries them with a moved fan).
func _dress_ends(win: float) -> void:
	if _ends == null:
		_ends = SlideEnds.new(self)
		add_child(_ends, false, Node.INTERNAL_MODE_BACK)
	_ends.visible = true
	_ends.position = Vector2(_home_box.position.x, 0.0)
	_ends.size = Vector2(_home_box.size.x, _content_h)
	# The grip stands on the left tab's head ([method _place_grip]); the
	# right tab keeps the same height, so the two read as a pair.
	var tab_top := _grip_size().y - _grip_lift() + 4.0
	var tall := _content_h - tab_top - 3.0
	var back_tab := _ends.tabs[0]
	var on_tab := _ends.tabs[1]
	back_tab.position = Vector2(0.0, tab_top)
	back_tab.size = Vector2(ARROW_W, tall)
	on_tab.position = Vector2(_ends.size.x - ARROW_W, tab_top)
	on_tab.size = Vector2(ARROW_W, tall)
	back_tab.disabled = _back >= _room - 0.5
	on_tab.disabled = _back <= 0.5
	back_tab.lit = _lit[0]
	on_tab.lit = _lit[1]
	var bar_w := minf(BAR_SIZE.x, win * 0.5)
	var mid := (_window.x + _window.y) / 2.0 - _home_box.position.x
	_ends.bar = Rect2(Vector2(mid - bar_w / 2.0, _content_h - BAR_LIFT), Vector2(bar_w, BAR_SIZE.y))
	var longest := _room + win
	_ends.part = clampf(win / maxf(longest, 1.0), 0.0, 1.0)
	_ends.at = 1.0 - (_back / _room if _room > 0.0 else 0.0)
	_ends.queue_redraw()
	back_tab.queue_redraw()
	on_tab.queue_redraw()


func _on_tab(dir: int) -> void:
	slide_by(-float(dir) * slide_step(), true)


# ----------------------------------------------------- the finger and wheel --

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouse):
		return
	if _slide_input(event, null, (event as InputEventMouse).position.x):
		accept_event()


## A card's own press, motion and wheel (it takes them before the fan).
func _on_card_input(event: InputEvent, card: Control) -> void:
	if not _sliding or not (event is InputEventMouse):
		return
	var at := card.get_transform() * (event as InputEventMouse).position
	if _slide_input(event, card, at.x):
		accept_event()


## The wheel slides at once, a card a notch; a left press is followed
## ([method _input]) and goes on to the card, so a tap stays a tap. True:
## taken here.
func _slide_input(event: InputEvent, card: Control, at_x: float) -> bool:
	if not _sliding or not (event is InputEventMouseButton):
		return false
	var mb := event as InputEventMouseButton
	var notch := _spacing * (mb.factor if mb.factor > 0.0 else 1.0)
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
			if mb.pressed:
				slide_by(notch)
			return true
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
			if mb.pressed:
				slide_by(-notch)
			return true
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_kill_glide()
				_pressing = true
				_dragging = false
				_press_x = at_x - _shift.x
				_press_back = _back
				_press_card = card as BaseButton
				set_process_input(true)
	return false


## Follow a press past the slop: the row slides with it, and the card it
## began on lets its press go (a drag never plays a card).
func _input(event: InputEvent) -> void:
	# The pad carrying the fan reads its own buttons first ("THE PAD'S WAY").
	if _pad_owed(event):
		get_viewport().set_input_as_handled()
		_pad_listen()
		return
	if _pad_carrying:
		_pad_carry_input(event)
		return
	if not _pressing:
		_pad_listen()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (event as InputEventMouseButton).pressed:
		_end_press()
		return
	if not (event is InputEventMouseMotion):
		return
	if ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_end_press()   # the release went elsewhere
		return
	if not is_inside_tree() or not _sliding:
		_end_press()
		return
	var dx := (make_input_local(event) as InputEventMouseMotion).position.x - _shift.x - _press_x
	if not _dragging and absf(dx) > SLIDE_SLOP:
		_dragging = true
		_call_off_press()
	if _dragging:
		_set_back(_press_back + dx)


## The card the press began on forgets it, so its release presses nothing.
## (Disabling a [BaseButton] clears its press — `set_disabled` — and it is
## enabled again at once; nothing is drawn in between.)
func _call_off_press() -> void:
	var b := _press_card
	if b != null and is_instance_valid(b) and not b.disabled:
		b.disabled = true
		b.disabled = false


## The press is over; a slide let go glides to the nearest whole card, so
## the row's ends meet the window's again.
func _end_press() -> void:
	var slid := _dragging
	_pressing = false
	_dragging = false
	_press_card = null
	_pad_listen()
	if slid and _sliding and _spacing > 0.0:
		_slide_to(roundf(_back / _spacing) * _spacing, true)


# ================================================ THE COMPACT, MOVABLE FAN ==
#
# hfan round 3 (the owner, 2026-12-19): "The fan on full screen should have
# 7 cards max! And the whole fan should be movable." — seven at most
# "Everywhere - the goal is to make the fan more compact and not take the
# whole screen width", movable by "Drag a grip, both tables". `[QoL]`.
#
# The fan as drawn is its rows (or its window and tabs), no wider: centred
# under its home row, which the table still lays out ([member _home_box]).
# A GRIP at its top left ([member _grip], an internal child like the tabs —
# on the left tab's head while the row slides) drags the whole fan anywhere
# on its table: a press that travels past [constant SLIDE_SLOP] moves it,
# kept on the canvas and on the table ([method _place_room]: upright the
# whole canvas; sideways the whole board, both halves and across the seam —
# the owner, 2026-12-22, asked whether the sideways fan may float over the
# opponent's half as it can upright: "Yes"; see "THE FAN OVER ITS TABLE") and
# clear of what lies over the table and takes the mouse ([member keep_clear]:
# the Situation Bar); let go, the place is remembered — apart sideways
# ([constant POS_KEY]) and upright ([constant POS_KEY_UPRIGHT]), as the hand
# windows remember theirs. A moved fan gives its home row back to the table
# (its height goes to 0) and floats over the table, its back row lifted
# over the table's own rows ([constant MOVED_BACK_Z]); a double-click (a
# double tap) on the grip puts it home. The place is a point on the canvas:
# the fan is clamped onto it again whenever the table changes (Arrange, the
# device turned), and that clamp is never written back. A press on the grip
# is no press on a card: dragging it plays nothing.

## Where a moved fan is remembered: its top-left on the canvas (a Vector2),
## absent at home.
const POS_KEY := "fan_pos"
const POS_KEY_UPRIGHT := "fan_pos_upright"
## The grip: the rect a press takes, and the pill drawn at its foot.
## Upright it is a finger large and reaches up over the fan's top edge.
const GRIP := Vector2(32.0, 24.0)
const GRIP_UPRIGHT := Vector2(48.0, 40.0)
const GRIP_LIFT_UPRIGHT := 14.0
const GRIP_PILL := Vector2(28.0, 16.0)
const GRIP_PILL_UPRIGHT := Vector2(36.0, 20.0)
const GRIP_Z := FRONT_Z + 16
## A moved fan's back row stands over the table's rows and free cards
## ([constant DuelScreen.FREE_LAYER_Z]).
const MOVED_BACK_Z := 30
const HINT_GRIP := "Drag to move your hand. Double-click puts it back."

## The fan as drawn at home (fan units): rows, tilt, tabs and grip.
var _home_box := Rect2()
## The left end of the rows that do not slide (fan units).
var _row_left := 0.0
## Where a moved fan's top-left stands on the canvas, or null at home; the
## key it was read from; and the offset that carries the cards there.
var _free_at: Variant = null
var _place_key := ""
var _shift := Vector2.ZERO
var _following := false
var _grip: FanGrip = null
## The grip's press: held, moving, where it began, and the fan's top-left then.
var _grip_held := false
var _grip_moving := false
var _grip_from := Vector2.ZERO
var _grip_top_left := Vector2.ZERO


## The settings key of this table's place for the fan.
func pos_key() -> String:
	return POS_KEY_UPRIGHT if upright else POS_KEY


## Whether the fan stands somewhere other than home.
func moved() -> bool:
	return _free_at is Vector2


## The offset a move carries the cards by (fan units).
func shift() -> Vector2:
	return _shift


## The fan as drawn — rows, tabs, bar and grip — in canvas units.
func content_rect() -> Rect2:
	var origin := get_global_transform_with_canvas().origin if is_inside_tree() else Vector2.ZERO
	return Rect2(origin + _home_box.position + _shift, _home_box.size)


## The grip, or null before the fan has dealt a card.
func grip() -> Control:
	return _grip


## Put the fan home and forget its place on this table.
func go_home() -> void:
	Settings.clear_value(pos_key())
	_free_at = null
	_grip_held = false
	_grip_moving = false
	_pad_carrying = false      # home is no place to carry it to
	_pad_listen()
	if _grip != null:
		_grip.queue_redraw()
	relayout()


func _grip_size() -> Vector2:
	return GRIP_UPRIGHT if upright else GRIP


func _grip_lift() -> float:
	return GRIP_LIFT_UPRIGHT if upright else 0.0


func _back_z() -> int:
	return MOVED_BACK_Z if moved() else 0


## This table's place, read once a key (the device turned reads the other).
func _load_place() -> void:
	var key := pos_key()
	if key == _place_key:
		return
	_place_key = key
	var at: Variant = Settings.get_value(key, null)
	# A place that is no point (a hand-edited settings file) is no place: home.
	_free_at = at if at is Vector2 and (at as Vector2).is_finite() else null


## The grip at the fan's top left: over the left end of its rows, where the
## arc and the tilt leave the corner bare, or on the left tab's head.
func _place_grip(n: int) -> void:
	if n == 0:
		if _grip != null:
			_grip.visible = false
			# The grip went with the hand's last card: no release will reach
			# it, so its hold ends here (bduel-4).
			_grip_let_go(false)
		return
	if _grip == null:
		_grip = FanGrip.new(self)
		add_child(_grip, false, Node.INTERNAL_MODE_BACK)
	_grip.visible = true
	var g := _grip_size()
	var left := _home_box.position.x if _sliding else _row_left - TILT_SWING
	_grip.size = g
	_grip.position = Vector2(left, -_grip_lift())
	_grip.pill = GRIP_PILL_UPRIGHT if upright else GRIP_PILL
	_grip.queue_redraw()
	# The fan as drawn takes the grip in (upright it reaches over the top).
	var box := _home_box.merge(Rect2(_grip.position, g))
	_home_box = box


## WHERE A MOVED FAN MAY STAND (canvas units; campaign 2026-12-22, bduel-2
## and ffloat): on the canvas, on its table, and inside every control above
## it that cuts off what lies outside it — a fan is drawn, and takes the
## mouse, only there. Upright the table holds the fan itself and nothing cuts
## it off: the whole canvas, as it was. Sideways the fan stands on a floor
## laid over the board ([method stand_over]) and no half cuts it off: the
## whole board, both halves, and never the sidebar or the Phase Bar beside
## it, which it would lie over.
func _place_room() -> Rect2:
	var canvas := get_viewport_rect()
	var room := canvas
	var cut := false
	var node := get_parent()
	while node != null:
		var above := node as Control
		if above != null and above.clip_contents:
			room = room.intersection(above.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, above.size))
			cut = true
		node = node.get_parent()
	if _floor != null and get_parent() == _floor:
		var table := _floor.get_parent() as Control
		if table != null:
			room = room.intersection(table.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, table.size))
			cut = true
	if not cut:
		return canvas
	if not room.has_area():
		return canvas      # nothing of it shows anywhere: the table is not laid out yet
	return room


## What the fan keeps clear of now (canvas units), or an empty rect.
func _kept_clear() -> Rect2:
	if upright or not keep_clear.is_valid():
		return Rect2()
	var rect: Variant = keep_clear.call()
	return rect if rect is Rect2 else Rect2()


## WHERE THE FAN STANDS FOR A WISH (canvas units): the place nearest [param
## wish] where the whole fan — rows, tabs and grip — is inside [param room]
## and clear of what it keeps clear of ([member keep_clear], the Situation
## Bar): under the bar the grip would not take the mouse, and a card drawn
## over the bar's Done would pass the turn at a click meant for the card. Out
## from under the bar the nearest of the four ways that keeps the whole fan
## in the room — the way a pad's step is headed first ([member _heading]), so
## a step carries the fan over the bar rather than back against it; with no
## way that fits, under the bar's foot as far as the room goes, as it was.
func _stand_in(room: Rect2, wish: Vector2) -> Vector2:
	var box := _home_box.size
	var far := Vector2(maxf(room.position.x, room.end.x - box.x), maxf(room.position.y, room.end.y - box.y))
	var at := Vector2(clampf(wish.x, room.position.x, far.x), clampf(wish.y, room.position.y, far.y))
	var bar := _kept_clear()
	if not bar.has_area() or not Rect2(at, box).intersects(bar):
		return at
	var ways: Array[Vector2] = [Vector2(at.x, bar.end.y), Vector2(at.x, bar.position.y - box.y),
		Vector2(bar.end.x, at.y), Vector2(bar.position.x - box.x, at.y)]
	var best := Vector2(at.x, clampf(bar.end.y, room.position.y, far.y))
	var best_far := INF
	for way in ways:
		if way.x < room.position.x - 0.01 or way.y < room.position.y - 0.01 \
				or way.x > far.x + 0.01 or way.y > far.y + 0.01:
			continue       # not the whole fan in the room that way
		var away := way.distance_to(at)
		if _heading != Vector2.ZERO and (way - at).dot(_heading) > 0.0:
			away -= 1.0e6      # the way it is headed
		if away < best_far:
			best = way
			best_far = away
	return best


## Carry the fan to its place on the canvas, kept where its table shows it
## ([method _place_room], [method _stand_in]), or leave it home; and give
## the home row back to the table while it is away.
func _apply_place(cards: Array) -> void:
	_shift = Vector2.ZERO
	if _free_at is Vector2 and is_inside_tree():
		var origin := get_global_transform_with_canvas().origin
		var want := _stand_in(_place_room(), _free_at)
		_shift = want - (origin + _home_box.position)
	var wanted := 0.0 if moved() else _content_h
	if not is_equal_approx(custom_minimum_size.y, wanted):
		custom_minimum_size.y = wanted   # re-entrant resize is idempotent
	_sync_home()
	if _shift == Vector2.ZERO:
		return
	for c in cards:
		(c as Control).position += _shift
	if _ends != null and _ends.visible:
		_ends.position += _shift
	if _grip != null and _grip.visible:
		_grip.position += _shift


# ================================================= THE FAN OVER ITS TABLE ==
#
# The owner, 2026-12-22, asked "The sideways fan now stays on your own half
# of the table, which fixes the vanishing bug. Should it be allowed to float
# over the opponent's half as well, as it can upright?": "Yes" (campaign
# 2026-12-22, ffloat). `[QoL]`.
#
# Sideways each half of the board cuts off what lies outside it, and the fan
# was a row of your half's column: over the seam it was cut, and gone
# (bduel-2). A control cannot be drawn outside a parent that clips, and one
# that changes parent while its grip is held loses the press, so the fan no
# longer lives in the half at all ([method stand_over]):
#
#  * its HOME ROW ([member _home], a bare row) stands in the column where the
#    fan stood: as high as the fan asks ([member Control.custom_minimum_size]
#    — its rows at home, nothing while it is away, so the table has the row
#    back), shown while the fan is ([method _sync_home]);
#  * the fan itself stands on a FLOOR ([member _floor]) that is the table's
#    last piece and takes no room in it, exactly over its home row ([method
#    _follow_home], whenever that row is laid out or moves): at home it is
#    drawn, stacked and found by the mouse where it always was. Being the
#    table's last piece it lies over the table's cards in both halves, and
#    under everything built after the table: the windows, the Spell Chain,
#    the Situation Bar, menus and dialogs, as before. ONE THING CAME BEFORE
#    THE FAN'S ROW AND NOW COMES AFTER IT: the cards of your half that you
#    moved by hand (its free layer, built after its rows). The fan's cards
#    are drawn over such a card ([constant FRONT_Z]) and now take the mouse
#    there too — until now the card underneath took the click meant for the
#    hand card drawn over it; the fan's BARE ROW beside its cards, which
#    draws nothing, still yields to a moved card lying on it ([method
#    _has_point]), so a card parked at the foot of your half is clicked as
#    ever;
#  * moved, it may stand anywhere on the table ([method _place_room]) but
#    under the Situation Bar ([member keep_clear], [method _stand_in]).
#
# The upright table takes the fan off its floor and holds it itself, as it
# took it out of the column; the home row is hidden meanwhile, so that
# column is laid out as it was with no fan in it.

## The row that keeps the fan's home in its table's column, and the floor
## the fan stands on over the table; null for a fan its own parent lays out.
var _home: HomeRow = null
var _floor: Control = null
## WHAT A MOVED FAN KEEPS CLEAR OF: a callable that gives one rect in canvas
## units (an empty one for nothing) — what lies over the table there and
## takes the mouse over whatever is under it. The duel screen gives the
## Situation Bar on its seat ([method DuelScreen._fan_keeps_clear]).
var keep_clear := Callable()
## The way a pad's step is headed while it is laid out ([method _stand_in]).
var _heading := Vector2.ZERO


## SEAT THE FAN OVER ITS TABLE: its home row in [param column] (the column
## of rows of your half), the fan itself on a floor added to [param table]
## (the board: a box of both halves, in which a floor with no height takes
## no room). Once, as the duel screen is built.
func stand_over(column: Node, table: Node) -> void:
	if _home != null or get_parent() != null:
		return
	_home = HomeRow.new(self)
	column.add_child(_home)
	_floor = Control.new()
	_floor.name = "FanFloor"
	_floor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table.add_child(_floor)
	_floor.add_child(self)


## The fan's home row in its table's column, or null.
func home_row() -> Control:
	return _home


## THE FAN'S BARE ROW YIELDS TO A CARD OF ITS HALF LYING ON IT. The row
## beside the fan's cards is the fan's own (its menu, its wheel), but it
## draws nothing: a card you moved by hand to the foot of your half shows
## there, and it is the one a click there means — as it was while the fan
## was a row of the half and the half's moved cards came after it.
func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	return not _over_home(get_global_transform() * point)


## Whether something its half lays over the fan's home row takes the mouse
## at [param at] (global): what comes after that row in the tree, inside the
## half that cuts off its own contents.
func _over_home(at: Vector2) -> bool:
	if _home == null or get_parent() != _floor or not is_instance_valid(_home) or not _home.is_inside_tree():
		return false
	var node: Node = _home
	while node.get_parent() != null:
		var parent := node.get_parent()
		for i in range(node.get_index() + 1, parent.get_child_count()):
			if _takes_mouse(parent.get_child(i), at):
				return true
		if parent is Control and (parent as Control).clip_contents:
			break
		node = parent
	return false


static func _takes_mouse(node: Node, at: Vector2) -> bool:
	var item := node as CanvasItem
	if item == null or not item.visible:
		return false
	for child in node.get_children():
		if _takes_mouse(child, at):
			return true
	var control := node as Control
	return control != null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE \
		and Rect2(Vector2.ZERO, control.size).has_point(control.get_global_transform().affine_inverse() * at)


## What the fan keeps clear of changed (the Situation Bar's sentence grew):
## a moved fan takes its stand again. Never written back.
func stand_again() -> void:
	if moved() and is_inside_tree():
		relayout()


## The home row is there while the fan stands over it — on its floor, shown,
## not upright — and as high as the fan asks.
func _sync_home() -> void:
	if _home == null or not is_instance_valid(_home):
		return
	var there := visible and not upright and get_parent() == _floor
	if _home.visible != there:
		_home.visible = there
	if not is_equal_approx(_home.custom_minimum_size.y, custom_minimum_size.y):
		_home.custom_minimum_size.y = custom_minimum_size.y


## Stand exactly over the home row: the rect its column gave it.
func _follow_home() -> void:
	if _home == null or _floor == null or get_parent() != _floor or not is_inside_tree() \
			or not is_instance_valid(_home) or not _home.is_inside_tree():
		return
	var at := (_floor.get_global_transform().affine_inverse() * _home.get_global_transform()).origin
	if position != at:
		position = at
	if size != _home.size:
		size = _home.size


## The grip's press, drag and double-click. True: taken.
func _grip_input(event: InputEvent) -> bool:
	if _grip == null:
		return false
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var at := _grip.get_global_transform_with_canvas() * mb.position
		if mb.pressed:
			if mb.double_click:
				go_home()
				return true
			_grip_held = true
			_grip_moving = false
			_grip_from = at
			_grip_top_left = content_rect().position
			# The pad's own press: held still, it goes home; tapped, it
			# picks the fan up ("THE PAD'S WAY").
			_grip_pad_press = mb.device == PAD_DEVICE
			if _grip_pad_press:
				_pad_hold_start()
		else:
			if _grip_moving:
				_free_at = content_rect().position   # kept on the canvas
				Settings.set_value(pos_key(), _free_at)
			elif _grip_held and _grip_pad_press:
				_pad_pick_up(at)
			_grip_held = false
			_grip_moving = false
			_grip_pad_press = false
		return true
	if event is InputEventMouseMotion and _grip_held:
		# A hold whose release went elsewhere ends at the first motion with
		# no button down (bduel-4): the pointer passing over the grip drags
		# nothing. The pad's own press is the pad layer's to end: its
		# pointer's motions say nothing of A.
		if not _grip_pad_press and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_grip_let_go(true)
			return false
		var at := _grip.get_global_transform_with_canvas() * (event as InputEventMouseMotion).position
		var moved_by := at - _grip_from
		if not _grip_moving and moved_by.length() > SLIDE_SLOP:
			_grip_moving = true
		if _grip_moving:
			_free_at = _grip_top_left + moved_by
			relayout()
		return true
	return false


## The grip's hold is over with no release (campaign 2026-12-22, bduel-4):
## the grip went with the hand's last card, or the button was let go
## elsewhere. A drag under way is kept as a release keeps it — the place as
## it stands on the canvas with [param settled] (the fan is laid out), as
## the drag left it without (called from inside a layout).
func _grip_let_go(settled: bool) -> void:
	if not _grip_held:
		return
	if _grip_moving and moved():
		if settled:
			_free_at = content_rect().position
		Settings.set_value(pos_key(), _free_at)
	_grip_held = false
	_grip_moving = false
	_grip_pad_press = false
	if _grip != null:
		_grip.queue_redraw()


# ========================================================= THE PAD'S WAY ==
#
# The owner, 2026-12-20, on "The gamepad's D-pad doesn't step onto the fan's
# ‹ › tabs or its grip. The right stick and the pointer do work.": "ok?
# Anything better to do?" — the lead: the fan fully playable with a pad, in
# the pad scheme's own way (campaign 2026-12-20, fpad). `[QoL]`.
#
# The pad layer ([PadControls]) types the mouse for the pad: the D-pad hops
# its pointer to the nearest button that way, A is the left button. Over the
# fan the plain hop lost its way — the overlapping cards of a sliding row
# were skipped two at a time, two rows were crossed at random, and the tabs
# and the grip (internal children) were never found. So the fan stands in
# the layer's group of guides ([constant PAD_GUIDE_GROUP]) and answers two
# questions, the way the Help answers its own for the shoulders:
#
#  * [method pad_stops] — its grip and tabs, hop targets like any button
#    (a dim tab is none, as a disabled button is none);
#  * [method pad_guide] — where a hop from one of its pieces goes:
#    - Left and Right walk the cards in the hand's order; two rows read like
#      lines of text, the back row (the older cards) first, and Up and Down
#      cross to the nearest card in view of the other row and back again;
#    - past the last card in view stands the tab, which is what the screen
#      shows next that way: a stop of its own, and A on it slides the row as
#      a click does; one press more slides the row as the tab does and lands
#      on the first card it brought into view. So the focus carries the
#      view — the tabs are never needed, one press a page — and a card the
#      walk lands on always stands whole (a card out of view the walk
#      reaches another way, by wrapping to the other row, slides in whole);
#    - before the hand's first card stands the grip, and from the grip the
#      walk goes on to the live left tab or the first card in view; past the
#      newest card the hop leaves the fan (the fan answers with itself: the
#      plain hop, none of its pieces a target);
#    - a hand in one row that does not slide is walked by the plain hop as
#      it always was; only its two ends are the fan's (the grip).
#   A slide under the walk is instant, as a wheel notch is: the pointer
#   lands where the card stands.
#
# THE GRIP AND THE PAD. A on the grip is a click on it: held with the stick
# moving it is the drag it always was; TAPPED it picks the fan up (the grip
# lights): the D-pad then moves the fan a step a press ([constant
# PAD_STEP]) with the pointer on the grip, the left stick carries it under
# the pointer, and A or B puts it down where it stands, remembered as a
# drag's place is (any other of the duel's buttons puts it down too, and
# goes on to its own work: the duel moving on may open a window, and the
# D-pad is that window's again). A HELD STILL on the grip ([constant PAD_HOLD_SECONDS])
# puts the fan home, and so do two quick As — the double-click the pad
# already types, the grip's own home gesture. A long A and not X: X is the
# duel's Done, and the pad scheme leaves every button but A, LB, the D-pad,
# the sticks and the triggers to the duel; a long press is the A button's
# own, unclaimed by the scheme, and works on both tables alike.
# While the fan is carried nothing reaches a card: the pad's A, B and
# D-pad are read here before the pad layer hears them (a screen's own
# reading, as the card reader's is) and its left button (RT) is taken
# before the cards see it; B is no Cancel then. A mouse or a finger on the
# grip is the drag and the double-click as before: only the pad's own press
# (device [constant PAD_DEVICE]) picks up or holds. Nothing reaches the
# engine or the wire; a LAN seat and a hotseat's fan are the same.

## By the pad layer's own words ([PadControls]): a hop target whatever it is
## (`TARGET_META`), the group of the controls that guide a hop, its two
## questions, the device of the layer's own mouse, and its click (A).
const PAD_TARGET := "pad_target"
const PAD_GUIDE_GROUP := "pad_hop_guides"
const PAD_GUIDE_METHOD := "pad_guide"
const PAD_STOPS_METHOD := "pad_stops"
const PAD_DEVICE := 4097
const PAD_CLICK := JOY_BUTTON_A
## The pad's double-click, in milliseconds (`PadControls.DOUBLE_CLICK_MS`).
const PAD_DOUBLE_MS := 300
## A D-pad press moves a carried fan this far: a third of a card's width,
## fine enough to set it by a pile, the stick for the long way.
const PAD_STEP := 44.0
## A held still on the grip this long puts the fan home.
const PAD_HOLD_SECONDS := 0.7
const PAD_DPAD := {
	JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
}

## The row the walk last stood on (0 the back row, or the only one; -1 none
## yet: the front row), so a tab knows which row it slides into.
var _pad_line := -1
## The fan is carried by the pad; when it was picked up; where on the grip
## the pointer held it; the pad's grip press (held, its hold's token).
var _pad_carrying := false
var _pad_carry_ms := 0
var _pad_carry_moved := false
var _pad_grab := Vector2.ZERO
var _grip_pad_press := false
var _grip_hold_token := 0
## The releases owed to a press the carry took: pad buttons by index, and
## the pad layer's left button.
var _pad_eat := {}
var _pad_eat_click := false


## Whether the pad carries the fan now (A tapped on the grip).
func pad_carrying() -> bool:
	return _pad_carrying


## The pad layer's first question: the fan's own hop targets.
func pad_stops() -> Array[Control]:
	var out: Array[Control] = []
	if _grip != null and _grip.visible:
		out.append(_grip)
	if _ends != null and _ends.visible:
		for t in _ends.tabs:
			out.append(t)
	return out


## The pad layer's second question: where a D-pad hop from [param here]
## goes ([param dir] one of the four ways) — a card, a tab or the grip,
## the row slid already so it stands whole; the fan itself for "off the
## fan" (the plain hop, past every piece of it); or null: not the fan's to
## say (the plain hop as ever).
func pad_guide(here: Control, dir: Vector2) -> Control:
	if here == null or _pad_carrying or not is_visible_in_tree() or get_child_count() == 0:
		return null
	var d := Vector2i(roundi(dir.x), roundi(dir.y))
	var stop: Control = null
	if _grip != null and _grip.visible and (here == _grip or _grip.is_ancestor_of(here)):
		stop = _pad_from_grip(d)
	elif _ends != null and _ends.visible and (here == _ends.tabs[0] or _ends.tabs[0].is_ancestor_of(here)):
		stop = _pad_from_tab(-1, d)
	elif _ends != null and _ends.visible and (here == _ends.tabs[1] or _ends.tabs[1].is_ancestor_of(here)):
		stop = _pad_from_tab(1, d)
	else:
		var cards := get_children()
		var node: Node = here
		while node != null and node.get_parent() != self:
			node = node.get_parent()
		if node == null or not cards.has(node):
			return null
		stop = _pad_from_card(node as Control, d)
	# The card the pointer leaves goes back on the arc first: raised, it
	# covers most of its neighbour's strip, and the pointer is aimed at what
	# the eye sees of the card it goes to.
	if stop != null and stop != self and _raised != null:
		_raised = null
		relayout()
	return stop


## The hand as the rows deal it: the back row's cards, then the front's.
func _pad_lines() -> Array:
	var cards := get_children()
	if _rows == 2:
		var split := cards.size() / 2 + cards.size() % 2
		return [cards.slice(0, split), cards.slice(split)]
	return [cards]


## A card the eye can take whole: drawn, and inside the window of a sliding row.
func _pad_whole(card: Control) -> bool:
	if card == null or not card.visible:
		return false
	if not _sliding:
		return true
	var x := card.position.x - _shift.x
	return x >= _window.x - 0.5 and x + CARD_SIZE.x <= _window.y + 0.5


func _pad_from_card(card: Control, d: Vector2i) -> Control:
	var lines := _pad_lines()
	var li := -1
	var i := -1
	for k in lines.size():
		i = (lines[k] as Array).find(card)
		if i >= 0:
			li = k
			break
	if li < 0:
		return null
	var line: Array = lines[li]
	if d.y != 0:
		var other := li + d.y
		if _rows != 2 or other < 0 or other >= lines.size():
			return null      # one row: the plain hop, as ever
		var across := _pad_across(lines, li, i, other, d.y < 0)
		if across != null:
			_pad_line = other
		return across
	var j := i + d.x
	if j >= 0 and j < line.size():
		if _rows == 1 and not _sliding:
			return null      # a plain row between its ends: the plain hop, as ever
		var next: Control = line[j]
		_pad_line = li
		if _pad_whole(next):
			return next
		var t := tab(d.x)
		if t != null and t.is_visible_in_tree() and not t.disabled:
			return t     # past the last card in view, the tab
		_pad_show(next)
		return next
	if d.x > 0:
		if li + 1 >= lines.size():
			return self      # past the newest card: off the fan
		var first: Control = (lines[li + 1] as Array)[0]
		_pad_line = li + 1
		_pad_show(first)
		return first
	if li > 0:
		var last: Control = (lines[li - 1] as Array).back()
		_pad_line = li - 1
		_pad_show(last)
		return last
	return _grip if _grip != null and _grip.visible else null


## The card in view of row [param other] nearest above or below card [param
## i] of row [param from]: the middles of what each shows compared, a tie
## going right on the way up and left on the way down, so Up then Down comes
## back to the card it left.
func _pad_across(lines: Array, from: int, i: int, other: int, up: bool) -> Control:
	var mid := _pad_strip_mid(lines[from], i)
	var best: Control = null
	var best_d := INF
	var line: Array = lines[other]
	for k in line.size():
		var c: Control = line[k]
		if not _pad_whole(c):
			continue
		var gap := absf(_pad_strip_mid(line, k) - mid)
		if gap < best_d - 0.01 or (up and absf(gap - best_d) <= 0.01):
			best = c
			best_d = gap
	return best


## The middle of what card [param k] of [param line] shows (its strip up to
## the next card; the last card whole), in fan units.
func _pad_strip_mid(line: Array, k: int) -> float:
	var x := (line[k] as Control).position.x
	var w := CARD_SIZE.x if k == line.size() - 1 else (line[k + 1] as Control).position.x - x
	return x + w / 2.0


## From a tab ([param t_dir] -1 the left, 1 the right): inward the card in
## view nearest it, outward a slide as the tab's and the first card it
## brought into view; up from the left tab the grip on its head.
func _pad_from_tab(t_dir: int, d: Vector2i) -> Control:
	var lines := _pad_lines()
	var li := _pad_line if _pad_line >= 0 and _pad_line < lines.size() else lines.size() - 1
	var line: Array = lines[li]
	if d.y != 0:
		return _grip if t_dir < 0 and d.y < 0 and _grip != null and _grip.visible else null
	if d.x == -t_dir:
		return _pad_edge(line, t_dir)
	var t := tab(t_dir)
	if t == null or t.disabled:
		# A dim tab at its end: the grip beyond the left one, off the fan
		# beyond the right one.
		return _grip if t_dir < 0 and _grip != null and _grip.visible else self
	_pad_settle()
	var edge := _pad_edge(line, t_dir)
	if edge == null:
		return null
	var k := line.find(edge)
	slide_by(-float(t_dir) * slide_step())
	var j := k + t_dir
	if j < 0 or j >= line.size():
		return edge
	var next: Control = line[j]
	_pad_show(next)
	_pad_line = li
	return next


## The grip's way on: the live left tab, or the first card in view.
func _pad_from_grip(d: Vector2i) -> Control:
	if d.x <= 0 and d.y <= 0:
		return null
	var t := tab(-1)
	if t != null and t.is_visible_in_tree() and not t.disabled:
		return t
	_pad_line = 0
	return _pad_edge(_pad_lines()[0], -1)


## The card in view at [param line]'s end toward the tab [param t_dir].
func _pad_edge(line: Array, t_dir: int) -> Control:
	var best: Control = null
	for c: Control in line:
		if _pad_whole(c):
			if t_dir < 0:
				return c
			best = c
	return best


## Slide the row, at once, just so far that [param card] stands whole.
func _pad_show(card: Control) -> void:
	if not _sliding:
		return
	_pad_settle()
	var x := card.position.x - _shift.x
	var back := _back
	if x < _window.x:
		back += _window.x - x
	elif x + CARD_SIZE.x > _window.y:
		back -= x + CARD_SIZE.x - _window.y
	if not is_equal_approx(back, _back):
		_slide_to(back, false)


## A glide under way ends where it was going, so the walk reads the row as
## it will stand.
func _pad_settle() -> void:
	if _glide != null and _glide.is_valid():
		_slide_to(_glide_to_back, false)


# ---------------------------------------------------- the pad on the grip --

## The pad's press on the grip: held still long enough, it puts the fan home.
func _pad_hold_start() -> void:
	_grip_hold_token += 1
	if is_inside_tree():
		get_tree().create_timer(PAD_HOLD_SECONDS).timeout.connect(
			_pad_hold_done.bind(_grip_hold_token))


func _pad_hold_done(token: int) -> void:
	if token == _grip_hold_token and _grip_held and _grip_pad_press and not _grip_moving:
		go_home()


## A tapped on the grip: the fan is the pad's to carry. [param at] is where
## the pointer held the grip (canvas units).
func _pad_pick_up(at: Vector2) -> void:
	_pad_carrying = true
	_pad_carry_ms = Time.get_ticks_msec()
	_pad_carry_moved = false
	_pad_grab = at - _pad_grip_centre()
	_pad_listen()
	if _grip != null:
		_grip.queue_redraw()


## A or B: the fan stands where it is, remembered as a drag's place is.
func _pad_put_down() -> void:
	if not _pad_carrying:
		return
	_pad_carrying = false
	if moved():
		Settings.set_value(pos_key(), _free_at)
	_pad_listen()
	if _grip != null:
		_grip.queue_redraw()


## Whether [method _input] has anything to follow: a slide's press, a carry,
## or a release owed to a press the carry took.
func _pad_listen() -> void:
	set_process_input(_pressing or _pad_carrying or not _pad_eat.is_empty() or _pad_eat_click)


func _pad_grip_centre() -> Vector2:
	return _grip.get_global_transform_with_canvas() * (_grip.size / 2.0) if _grip != null else Vector2.ZERO


## The release of a press the carry took: eaten as its press was. True: taken.
func _pad_owed(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and not (event as InputEventJoypadButton).pressed \
			and _pad_eat.has((event as InputEventJoypadButton).button_index):
		_pad_eat.erase((event as InputEventJoypadButton).button_index)
		return true
	if _pad_eat_click and event is InputEventMouseButton and event.device == PAD_DEVICE \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
			and not (event as InputEventMouseButton).pressed:
		_pad_eat_click = false
		return true
	return false


## While the fan is carried: the D-pad steps it, the pad's pointer carries
## it, A, B (Cancel) and the pad's left button put it down and reach nothing
## else. Any other button of the pad (X Done, Y, RB the one button, Start,
## Back, LB) puts it down and goes on to do its own work — the duel moving
## on may open a window, and the D-pad is that window's again; a real mouse
## or a finger takes over and puts it down.
func _pad_carry_input(event: InputEvent) -> void:
	if _grip == null or not _grip.is_visible_in_tree():
		_pad_put_down()
		return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if PAD_DPAD.has(jb.button_index):
			if jb.pressed:
				_pad_step(PAD_DPAD[jb.button_index])
			get_viewport().set_input_as_handled()
		elif jb.pressed and (jb.button_index == PAD_CLICK or Controls.pressed(jb, "duel_cancel")):
			_pad_eat[jb.button_index] = true
			get_viewport().set_input_as_handled()
			if jb.button_index == PAD_CLICK and not _pad_carry_moved \
					and Time.get_ticks_msec() - _pad_carry_ms <= PAD_DOUBLE_MS:
				go_home()        # the second A of a double-click
			else:
				_pad_put_down()
		elif jb.pressed:
			_pad_put_down()
	elif event is InputEventKey:
		if Controls.pressed(event, "duel_cancel"):
			get_viewport().set_input_as_handled()
			_pad_put_down()
	elif event is InputEventMouseMotion:
		if event.device == PAD_DEVICE:
			_pad_follow((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var index := (event as InputEventMouseButton).button_index
		if event.device != PAD_DEVICE:
			_pad_put_down()      # the mouse or a finger again: theirs
		elif index == MOUSE_BUTTON_LEFT:
			_pad_eat_click = true
			get_viewport().set_input_as_handled()
			_pad_put_down()
		elif index == MOUSE_BUTTON_RIGHT:
			_pad_put_down()      # LT, the right button: its own work
	_pad_listen()


## A D-pad press while carried: the fan a step that way, kept on the canvas,
## and the pad's pointer back on the grip.
func _pad_step(dir: Vector2) -> void:
	_free_at = content_rect().position + dir * PAD_STEP
	_heading = dir       # over what it keeps clear of, not back against it
	relayout()
	_heading = Vector2.ZERO
	_free_at = content_rect().position
	_pad_carry_moved = true
	_pad_grab = Vector2.ZERO
	var pad := get_node_or_null(^"/root/PadControls")
	if pad != null and pad.has_method(&"point_at"):
		pad.call(&"point_at", _grip)


## The pad's pointer moved while carried: the grip goes with it, the fan
## kept on the canvas.
func _pad_follow(pos: Vector2) -> void:
	var by := pos - _pad_grab - _pad_grip_centre()
	if by.length_squared() < 0.0001:
		return
	_free_at = content_rect().position + by
	relayout()
	_free_at = content_rect().position
	_pad_carry_moved = true


## THE FAN'S HOME ROW — the row of its table's column the fan stands over
## ("THE FAN OVER ITS TABLE"): it holds the home's height and width there
## and tells the fan whenever its column lays it out or it moves.
class HomeRow:
	extends Control

	var fan: FanHand = null

	func _init(owner_fan: FanHand) -> void:
		fan = owner_fan
		name = "FanHome"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = owner_fan.custom_minimum_size
		set_notify_transform(true)
		item_rect_changed.connect(_tell)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED or what == NOTIFICATION_ENTER_TREE \
				or what == NOTIFICATION_VISIBILITY_CHANGED:
			_tell()

	func _tell() -> void:
		if fan != null and is_instance_valid(fan):
			fan._follow_home()


## THE TABS AND THE BAR — an internal child of the fan, drawn over its
## cards. Each tab a flat button drawn here: dark stone, a chevron, dim at
## its end, a yellow glow while a card you can play now lies that way.
class SlideEnds:
	extends Control

	var tabs: Array[SlideTab] = []
	## The slim bar (this control's units), the share of the row in view
	## and where the view stands (0 the first card, 1 the newest).
	var bar := Rect2()
	var part := 1.0
	var at := 1.0

	func _init(fan: FanHand) -> void:
		name = "SlideEnds"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = FanHand.ENDS_Z
		for dir in [-1, 1]:
			var t := SlideTab.new()
			t.dir = dir
			t.name = "SlideBack" if dir < 0 else "SlideOn"
			t.tooltip_text = FanHand.HINT_BACK if dir < 0 else FanHand.HINT_ON
			t.pressed.connect(fan._on_tab.bind(dir))
			add_child(t)
			tabs.append(t)

	func _draw() -> void:
		if not bar.has_area():
			return
		draw_rect(bar, Color(0.05, 0.04, 0.03, 0.6))
		var w := maxf(bar.size.x * part, 14.0)
		draw_rect(Rect2(bar.position + Vector2((bar.size.x - w) * at, 0.0), Vector2(w, bar.size.y)),
			Color(0.95, 0.92, 0.82, 0.9))


class SlideTab:
	extends Button

	var dir := -1
	var lit := false

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.11, 0.09, 0.07, 0.92)
		box.set_corner_radius_all(7)
		box.anti_aliasing = true
		var live := not disabled
		if lit:
			box.border_color = Color(1.0, 0.90, 0.30)
			box.set_border_width_all(2)
			box.shadow_color = Color(1.0, 0.82, 0.2, 0.55)
			box.shadow_size = 8
		else:
			var hover := live and is_hovered()
			box.border_color = Color(0.78, 0.68, 0.5) if hover \
				else Color(0.62, 0.53, 0.38, 0.95 if live else 0.45)
			box.set_border_width_all(1)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		var c := size / 2.0
		var d := float(dir)
		var ink := Color(1.0, 0.90, 0.30) if lit else Color(0.95, 0.92, 0.82, 1.0 if live else 0.3)
		draw_polyline(PackedVector2Array([c + Vector2(-d * 5.0, -14.0), c + Vector2(d * 6.0, 0.0),
			c + Vector2(-d * 5.0, 14.0)]), ink, 4.0, true)


## THE GRIP — an internal child of the fan: a small stone pill with three
## grip lines, at the foot of the rect a press takes.
class FanGrip:
	extends Control

	var fan: FanHand = null
	var pill := FanHand.GRIP_PILL

	func _init(owner_fan: FanHand) -> void:
		fan = owner_fan
		name = "FanGrip"
		z_index = FanHand.GRIP_Z
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE
		tooltip_text = FanHand.HINT_GRIP
		# A hop target of the pad's D-pad, as the graveyard plates are.
		set_meta(FanHand.PAD_TARGET, true)

	func _gui_input(event: InputEvent) -> void:
		if fan != null and fan._grip_input(event):
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2((size.x - pill.x) / 2.0, size.y - pill.y - 4.0), pill)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.11, 0.09, 0.07, 0.92)
		box.set_corner_radius_all(6)
		box.anti_aliasing = true
		if fan != null and fan._pad_carrying:
			# Carried by the pad: lit as a tab that glows.
			box.border_color = Color(1.0, 0.90, 0.30)
			box.set_border_width_all(2)
		else:
			box.border_color = Color(0.78, 0.68, 0.5) if fan != null and fan._grip_held \
				else Color(0.62, 0.53, 0.38, 0.95)
			box.set_border_width_all(1)
		draw_style_box(box, r)
		var ink := Color(0.95, 0.92, 0.82)
		var inset := r.size.x * 0.25
		for i in 3:
			var y := r.position.y + r.size.y * (0.3 + 0.2 * i)
			draw_line(Vector2(r.position.x + inset, y), Vector2(r.end.x - inset, y), ink, 2.0, true)
