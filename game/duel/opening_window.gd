class_name OpeningWindow
extends Control
## THE 1997 OPENING WINDOW — one panel, on the classical line-art ground,
## carrying everything `@DIALOG_MULLIGAN` (`Program/UIStrings.txt:499`)
## lists: who takes the first turn, what the opponent just did about their
## hand, BOTH ANTES as full cards, and the two buttons `Take mulligan` /
## `Start the duel` (docs/duel-todo.md §6.2, §6.19).
##
## THE COMPOSITION is the owner's 1997 screenshot, region for region:
##
##     ┌──────────────────────────────────────────────────────────┐
##     │ You will take the first turn   Cromer has no land and    │
##     │                                chose to take a mulligan  │
##     │   Your ante:      Cromer ante:                           │
##     │ ┌───────────┐   ┌───────────┐          ┌─────────┐       │
##     │ │  Animate  │   │  Mountain │    the   │Your hand│  the  │
##     │ │   Dead    │   │           │   left   │ (7)     │ right │
##     │ │           │   │           │  figure  │ Forest  │ figure│
##     │ │           │   │           │          │ Bears   │       │
##     │ └───────────┘   └───────────┘          └─────────┘       │
##     │            [ Take mulligan ]  [ Start the duel ]         │
##     └──────────────────────────────────────────────────────────┘
##
## The hand is the owner's addition (2026-09-08), and it is the seat's OWN
## hand window — a pinned [StackHand] — standing in the picture's slack
## between the two standing women: see [constant HAND_GAP]. `[QoL]`.
##
## ONE WINDOW, not two — and that is OURS, `[QoL]`. 1997 had two: DIALOG
## resource 244 (`@DIALOG_PLAYORDRAW`, `Play first` / `Draw first`, no OK)
## on `Winbk_Startduel2.pic`, then resource 227 (`@DIALOG_MULLIGAN`, both
## antes, `Mulligan`, `Start the duel` as IDOK) on the ground below. We
## compose a single window that opens after the coin toss and asks each
## question in its own button row while the antes stay on screen the whole
## time — which is what makes the ante *visible before the first card is
## played*, §6.19's whole point, from the first frame rather than from the
## second window. Because they are up all along, choosing the order ends
## the opening (docs/duel-todo.md §6.2, "THE COMPOSITION CLAIM ABOVE IS
## WRONG"); `Start the duel` is still the row for every other ending.
##
## THE GROUND is `Winbk_Startduel.pic` (imported as `versus_background`,
## 659x394) — the four classical mourning figures. It is a PICTURE, so its
## middle stretches rather than tiles, and the window is sized to the
## picture's OWN ASPECT (1.672) so that stretch is uniform and the figures
## are never squashed. See [constant SIZE].
##
## THE CARDS ARE NEVER RESCALED (the one-card-size rule, design doc
## fortieth pass): each ante is a full [CardPreview] at its own
## `CardPreview.SIZE`, and the panel is sized around them.

## The ground's native pixels, measured on `assets/original/versus_background.png`:
## 659x394, with a 3px dithered highlight along top+left and 3px of shadow
## along bottom+right (hence OriginalDialog.PANELS' patch margin of 4).
const GROUND := Vector2(659.0, 394.0)

## The head band: two lines of 15px type, so the window never changes
## height when the opponent's status line arrives or wraps.
const HEAD_HEIGHT := 44.0
## The `Your ante:` / `%s ante:` caption above each card.
const CAPTION_HEIGHT := 20.0
## Between the caption and its card, and between the two cards.
const CAPTION_GAP := 4.0
const CARD_GAP := 28.0
## OriginalDialog.create's own column: 16px margin all round, 10px between
## body and button row. The button row is a 26px button plus its 6px
## content margins.
const COLUMN_MARGIN := 16.0
const COLUMN_SEPARATION := 10.0
const BODY_SEPARATION := 8.0
## THE BUTTON AT ITS OWN NATIVE SIZE. `Winbk_Startduelbutton*.pic` is
## 131x36 — the era's only generic button art and therefore the era's
## button size (OriginalDialog's header measures it). A dialog button
## defaults to 96x26 and `Take mulligan` then crowds its own bevel; this
## window is the one place that art is at home, so it uses the full plate.
const BUTTON_SIZE := Vector2(131.0, 36.0)
const BUTTON_ROW_HEIGHT := 38.0

## THE WINDOW'S SIZE, derived — nothing here is a taste decision.
##
## HEIGHT is what the content costs, and the content is dominated by a
## full-size card that may not shrink:
##   16 margin + 44 head + 8 + (20 caption + 4 + 428 card) + 10 + 38 button
##   + 16 margin = 584.
## WIDTH is then whatever keeps the ground's aspect (584 * 659/394 = 977),
## which is comfortably more than the 660 the two cards and their margins
## actually need, and the picture scales uniformly (1.48x) instead of being
## stretched into a different shape.
##
## WHERE THE SLACK GOES — all of it to the RIGHT. The two cards are packed
## against the left margin rather than centred, because the ground is not
## a symmetrical picture: `Winbk_Startduel.pic`'s upper-left quadrant is
## bare speckle, and its subject — the two standing mourning women, the
## best-drawn things in the file — is in the right third. Centring split
## the 317px of slack into two 152px slivers and buried both women behind
## the ante cards; packing left spends the whole 317 on the one side that
## has something to show, and covers only the empty corner. The reclining
## figure at bottom-left goes under the cards either way (she is 193-534
## and a centred left card already started at 320). The slack is where
## the hand now stands, between the two women ([constant HAND_GAP]).
##
## 977x584 fits inside BOTH supported window sizes with room to spare:
## centred on 1280x800 it leaves 151px each side and 108 above and below;
## on 1280x720, the same 151 and 68. Pinned by
## tests/ui/test_opening_hand.gd.
const SIZE := Vector2(
	roundf((COLUMN_MARGIN * 2.0 + HEAD_HEIGHT + BODY_SEPARATION
		+ CAPTION_HEIGHT + CAPTION_GAP + CardPreview.SIZE.y
		+ COLUMN_SEPARATION + BUTTON_ROW_HEIGHT) * GROUND.x / GROUND.y),
	COLUMN_MARGIN * 2.0 + HEAD_HEIGHT + BODY_SEPARATION
		+ CAPTION_HEIGHT + CAPTION_GAP + CardPreview.SIZE.y
		+ COLUMN_SEPARATION + BUTTON_ROW_HEIGHT)

## WHERE IT SITS: the CENTRE of the screen, where every other
## OriginalDialog goes — `create`'s own anchor, untouched. The owner,
## 2026-09-08: *"it would be beautiful if this window would be at the
## center … (no the window is somwtimes at the top of the screen, no!)"*.
## For one build it hung from the top edge (a `TOP_MARGIN` of 8) so the
## duel screen's own hand windows could be seen beside it; the hand is
## INSIDE the window now ([method show_hand]) and nothing outside it needs
## seeing, so it is centred like the rest. 977x584 centred on 1280x800
## stands at (151, 108); on 1280x720 at (151, 68). `[QoL]`.
##
## WHERE THE HAND STANDS — in the slack, BETWEEN THE TWO STANDING WOMEN.
## The owner, the same day: *"card stack for mulligan decision would be
## centered on the right besides ante cards between the standing ladies"*.
## Measured on the ground: at the stack's height (native rows 113-283) the
## left figure's ink ends at x 449 and the right one's begins at x 583, so
## the gap between them is native x 450-582 — 133px, which is 197px at the
## window's 1.48x, and a [StackHand] is 154 wide. The stack's centre is the
## gap's centre, scaled to the window; its vertical centre is the ante
## column's (caption top to card foot, [constant HAND_CENTRE]), so it
## stands level with the cards it is decided beside whatever its height —
## seven cards, or the five a second redraw leaves.
const HAND_GAP := Vector2(450.0, 583.0)
const HAND_CENTRE := Vector2(
	(HAND_GAP.x + HAND_GAP.y) / 2.0 * SIZE.x / GROUND.x,
	COLUMN_MARGIN + HEAD_HEIGHT + BODY_SEPARATION
		+ (CAPTION_HEIGHT + CAPTION_GAP + CardPreview.SIZE.y) / 2.0)

## Which button ended the wait.
enum Answer { PLAY_FIRST, DRAW_FIRST, TAKE_MULLIGAN, START }

## Emitted every time a button is pressed, with an [enum Answer].
signal answered(answer: int)

var _dialog: OriginalDialog = null
var _lead: Label = null
var _status: Label = null
var _captions: Array[Label] = []
var _cards: Array[CardPreview] = []
var _ante_row: HBoxContainer
var _buttons: Array[Button] = []
## The deciding seat's hand window and the cards it was last shown — see
## [method show_hand]; null until a seat has a hand to show.
var _hand: StackHand = null
var _hand_shown: Array = []
var _hand_pid := -1
var _hand_revealed := false
## THE EXAMINE POPUP for a card in that hand: the original's centred one
## (an undocked [CardPreview] parks itself in the middle of the screen and
## clears the moment the pointer leaves), NOT the sidebar's docked
## showcase — the centred window covers the showcase's right half, and a
## card sent there would be read in two pieces. Centred, it rests on the
## opponent's ante for as long as the pointer rests on a hand card; the
## pointer is on the stack, which it never covers.
var _examine: CardPreview = null
## What each slot is currently showing, or null for a card back.
var _shown: Array = [null, null]
var _pressed := -1

## Bumped by every [method set_status] — the caller uses it to tell "the
## opponent has done something since your last press" from "nothing has
## happened", which decides whether the window owes you a last look.
var status_serial := 0


func _init() -> void:
	name = "OpeningWindow"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog = OriginalDialog.create("", SIZE, "versus_background")
	add_child(_dialog)
	_examine = CardPreview.new()
	# Over the dialog (200), the antes in it (200 + 0) and the hand window
	# (200 + 60): the popup is the last thing drawn.
	_examine.z_index = 270
	add_child(_examine)

	# --- the head band: who leads (left), what they just did (right) ---
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = HEAD_HEIGHT
	head.add_theme_constant_override("separation", 24)
	_lead = OriginalDialog.ink_label("", 16)
	_lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lead.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	head.add_child(_lead)
	_status = OriginalDialog.ink_label("", 16)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	head.add_child(_status)
	_dialog.body().add_child(head)

	# --- the two antes, side by side, each a full card ---
	# PACKED LEFT, not centred: see [constant SIZE]'s note on the ground.
	var antes := HBoxContainer.new()
	_ante_row = antes
	antes.alignment = BoxContainer.ALIGNMENT_BEGIN
	antes.add_theme_constant_override("separation", int(CARD_GAP))
	antes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for _seat in 2:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", int(CAPTION_GAP))
		var caption := OriginalDialog.ink_label("", 15)
		caption.custom_minimum_size = Vector2(CardPreview.SIZE.x, CAPTION_HEIGHT)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		_captions.append(caption)
		var card := CardPreview.new()
		# Docked: the preview must sit where this layout puts it and stay
		# there — an undocked one re-centres itself on the viewport every
		# time it is filled.
		card.docked = true
		# PART OF THE PANEL, not a popup: a CardPreview is born at z 200
		# (the examine popup's height) and, as a child of a dialog that is
		# itself at 200, an ante left there stood at 400 and drew OVER
		# the hand's own examine popup — the card the player was reading
		# came up behind the opponent's ante. Checked by looking.
		card.z_index = 0
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		column.add_child(card)
		_cards.append(card)
		antes.add_child(column)
	_dialog.body().add_child(antes)


## A match without stakes can use this space for public match information.
## Keep the original ground, hand position and answer row unchanged.
func replace_antes(content: Control) -> void:
	for child in _ante_row.get_children(): child.hide()
	_ante_row.add_child(content)
	_replaced = content
	_replaced_width = content.custom_minimum_size.x
	if _upright:
		fit_shape()
		# Once more when the page is filled in (it is built after it takes
		# the antes' place): only then is its width known (hupright-7).
		fit_shape.call_deferred()


## Fill the two ante slots from [param viewer]'s point of view — the seat
## sitting at this screen, whose pile is the one that says `Your`.
## `@DIALOG_MULLIGAN` entries 3-4 (identical to `@DIALOG_VIEWANTES`,
## `UIStrings.txt:588`) are the only two captions the original has.
##
## An empty ante (a duel not played for ante) shows the card BACK and no
## caption, so the window still reads as the original's window.
func show_antes(game: MtgGame, viewer: int, private := false) -> void:
	for seat in 2:
		var pid := viewer if seat == 0 else game.opponent_of(viewer)
		var pile: Array[CardInstance] = game.players[pid].ante
		var caption: Label = _captions[seat]
		var card: CardPreview = _cards[seat]
		if pile.is_empty():
			caption.text = ""
			_shown[seat] = null
			card.show_back()
			continue
		caption.text = OpeningHand.MULLIGAN["your_ante"] if pid == viewer \
			else OpeningHand.MULLIGAN["their_ante"] % game.players[pid].player_name
		if private:
			caption.text = "%s ante:" % DuelConfig.seat_label(pid)
		# The stake is one card in every duel we deal; a bigger stake shows
		# its top card here and the rest through `View both antes`.
		_shown[seat] = pile[0]
		card.show_card(pile[0])


## THE HAND THE SEAT IS DECIDING ABOUT — the seat's own hand window
## ([StackHand], pinned so it neither drags nor writes `hand_stack_pos`),
## standing between the two figures at [constant HAND_CENTRE]. Called for
## the seat the window says `Your` to, and AGAIN AFTER EVERY REDRAW,
## because the stack is a picture of the hand and the hand has changed;
## a hotseat calls it when the window turns round. [param color_name] is
## the deck's colour, as the duel's own window wears it ("" keeps the
## last, or the plain frame). Nothing in it answers a click — the opening
## asks with its buttons — but a hovered card shows in the examine popup.
func show_hand(game: MtgGame, pid: int, color_name := "", private := false) -> void:
	if _hand == null:
		_hand = HotseatHand.new() if private else StackHand.new()
		_hand.pinned = true
		_hand.preview = _examine
		if _hand is HotseatHand:
			_hand.visibility_toggled.connect(_toggle_private_hand)
		_dialog.add_child(_hand)
	if pid != _hand_pid:
		_hand_revealed = false
		_examine.show_back()
		_examine.visible = false
	_hand_pid = pid
	if color_name != "":
		_hand.set_deck_color(color_name)
	_hand_shown = game.players[pid].hand.duplicate()
	_render_hand()


func _render_hand() -> void:
	if _hand is HotseatHand:
		_hand.seat = _hand_pid
		_hand.present(_hand_shown, true, _hand_revealed, _examine,
			func(_inst: CardInstance): pass,
			func(_inst: CardInstance): return MiniCard.Highlight.NONE)
		_place_hand()
		return
	_hand.populate(_hand_shown, false,
		func(_inst: CardInstance) -> void: pass,
		func(_inst: CardInstance) -> int: return MiniCard.Highlight.NONE)
	# Re-centred on every call: the stack is as tall as its cards.
	_place_hand()


func _toggle_private_hand() -> void:
	_hand_revealed = not _hand_revealed
	if not _hand_revealed:
		_examine.show_back()
		_examine.visible = false
	_render_hand()


func conceal_hand() -> void:
	_hand_revealed = false
	_examine.show_back()
	_examine.visible = false
	if _hand != null:
		_render_hand()


## `@DIALOG_MULLIGAN` entries 1-2 — the window's first line.
func set_lead(text: String) -> void:
	_lead.text = text


## The opponent's latest word (entries 5-10), in the head band's right half.
func set_status(text: String) -> void:
	_status.text = text
	status_serial += 1


## Put a fresh button row up and wait for a press, returning the [enum
## Answer] that was pressed. Each entry of [param answers] is
## `{"answer": <Answer>, "label": <1997 string>, "disabled": <bool>}` — a
## button the player may not use is DISABLED rather than removed, because
## the original's window always shows both of its buttons.
func ask(answers: Array) -> int:
	set_answers(answers)
	# THE KEYS ANSWER TOO (hunt of 2026-10-21). The splash's `Go!` held the
	# focus and went with the splash, and nothing here took it, so Return
	# and Space answered no question and a player at a keyboard had to
	# reach for the mouse. The last button holds it — `Play first`, `Start
	# the duel`: what the computer would choose — as the online window's
	# `Continue` does.
	focus_answer()
	while _pressed < 0 and is_inside_tree():
		await get_tree().process_frame
	return _pressed


## Shared button row for asynchronous network openings.
func set_answers(answers: Array) -> void:
	_pressed = -1
	# Network snapshots can update only readiness while this exact question
	# remains open. Keep its buttons (and focus) instead of recreating the row.
	var same := _buttons.size() == answers.size()
	if same:
		for i in answers.size():
			if _buttons[i].text != answers[i].label or _buttons[i].get_meta("answer", -1) != answers[i].answer:
				same = false
				break
	if same:
		for i in answers.size(): _buttons[i].disabled = bool(answers[i].get("disabled", false))
		return
	# Un-parent BEFORE queueing: a queue_free'd child is still in the tree
	# for the rest of the frame, so the old row would lay out beside the
	# new one for a frame (the same trap CardPreview documents).
	for btn in _buttons:
		btn.get_parent().remove_child(btn)
		btn.queue_free()
	_buttons.clear()
	for entry in answers:
		var answer: int = entry["answer"]
		var btn := _dialog.add_button(entry["label"])
		btn.custom_minimum_size = _button_size(_row_count(answers.size()))
		btn.disabled = bool(entry.get("disabled", false))
		btn.set_meta("answer", answer)
		btn.pressed.connect(func() -> void:
			_pressed = answer
			answered.emit(answer))
		_buttons.append(btn)
	# THE KEYS STAY ON THE ROW (robustness campaign 2026-12-07, RD-3): the
	# arrows and Tab go round its buttons and nowhere else, as on the held
	# duel's question. Down from `Play first` went to the life total, where
	# the table refuses every press, and the window — which has no clock —
	# waited on a Return that answered nothing.
	_fence_row()


# --- your deck (GitHub issue #59, 2027-01-01) ---
## `Your deck` [ours], first on the button row for as long as the window is
## up, whatever it asks: no answer, it opens the list of the deck this seat
## plays and the question waits ([signal deck_asked], [DuelDeckList]).
const YOUR_DECK := "Your deck"
signal deck_asked

var _deck_button: Button = null


## Put `Your deck` on the row (once), or take it off ([param on] false: a
## deck this seat may not look at, a hotseat's other seat without one).
func offer_deck(on := true) -> void:
	if on == (_deck_button != null):
		return
	if on:
		_deck_button = _dialog.add_button(YOUR_DECK)
		_deck_button.name = "YourDeck"
		_deck_button.tooltip_text = "the cards of the deck you play in this duel"
		_deck_button.pressed.connect(func() -> void: deck_asked.emit())
		_deck_button.get_parent().move_child(_deck_button, 0)
	else:
		_deck_button.get_parent().remove_child(_deck_button)
		_deck_button.queue_free()
		_deck_button = null
	_size_row()
	_fence_row()


## Test seam: the `Your deck` button, or null.
func deck_button() -> Button:
	return _deck_button


## The buttons on the row: [param answers] and `Your deck`.
func _row_count(answers: int) -> int:
	return answers + (1 if _deck_button != null else 0)


func _size_row() -> void:
	var row: Array[Button] = _buttons.duplicate()
	if _deck_button != null:
		row.push_front(_deck_button)
	for btn in row:
		btn.custom_minimum_size = _button_size(row.size())


func _fence_row() -> void:
	var row: Array[Button] = _buttons.duplicate()
	if _deck_button != null:
		row.push_front(_deck_button)
	DuelScreen._fence_buttons(row)
# --- end your deck ---


## Give the keys to the button answering [param prefer] (an entry's
## `answer`) — or, when it is not up or is disabled, to the last one that
## can be pressed, as [method ask] does. False when none can, or the window
## is not in the tree (robustness campaign 2026-12-07, RD-1: a LAN table's
## row is filled through [method set_answers], never [method ask]).
func focus_answer(prefer := -1) -> bool:
	if not is_inside_tree():
		return false
	for btn in _buttons:
		if int(btn.get_meta("answer", -1)) == prefer and not btn.disabled:
			btn.grab_focus()
			PadFocus.opened(self)
			return true
	for i in range(_buttons.size() - 1, -1, -1):
		if not _buttons[i].disabled:
			_buttons[i].grab_focus()
			PadFocus.opened(self)
			return true
	return false


## The window is done; fade it away rather than snapping it off.
func close() -> void:
	if not is_inside_tree():
		queue_free()
		return
	var fade := create_tween()
	fade.tween_property(self, "modulate:a", 0.0, 0.2)
	await fade.finished
	queue_free()


## Test seam: where the panel stands inside this full-rect control —
## centred, whatever the screen's size.
func panel_rect() -> Rect2:
	return Rect2(_dialog.position, _dialog.size)


## Test seam: where the hand window stands, in the PANEL's coordinates
## (add [method panel_rect]'s position for the screen's); empty until
## [method show_hand] has been called.
func hand_rect() -> Rect2:
	if _hand == null:
		return Rect2()
	return Rect2(_hand.position, _hand.size)


## Test seam: the cards the hand window shows, top to bottom.
func hand_names() -> PackedStringArray:
	var out := PackedStringArray()
	for inst in _hand_shown:
		out.append((inst as CardInstance).data.card_name)
	return out


## Test seam: the hand window itself, for what it is pinned to.
func hand_window() -> StackHand:
	return _hand


## Test seam: the two ante captions, viewer's slot first.
func caption_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for caption in _captions:
		out.append(caption.text)
	return out


## Test seam: the card in each ante slot, "" for a card back.
func card_names() -> PackedStringArray:
	var out := PackedStringArray()
	for inst in _shown:
		out.append("" if inst == null else (inst as CardInstance).data.card_name)
	return out


## Test seam: the head band's two halves.
func lead_text() -> String:
	return _lead.text


func status_text() -> String:
	return _status.text


## Test seam: the live button labels, in order.
func button_labels() -> PackedStringArray:
	var out := PackedStringArray()
	for btn in _buttons:
		out.append(btn.text)
	return out


## Test seam: press the button carrying [param label]. Returns false when
## no such button is up.
func press(label: String) -> bool:
	for btn in _buttons:
		if btn.text == label and not btn.disabled:
			btn.pressed.emit()
			return true
	return false


# --- the upright table (campaign 2026-12-18, oport) ---
## UPRIGHT ([UprightTable], layout B): the window is as wide as the upright
## canvas less a margin, the two cards stand side by side at the size that
## width allows (five sixths of full size on a 16:9 phone, two thirds on a
## taller one — larger on the screen than a desk's full size), the hand
## window under them, and the answers along the foot a finger tall. Turned
## sideways again it is the window it always was.
const UPRIGHT_MARGIN := 8.0
const UPRIGHT_BUTTON_H := 44.0

var _upright := false
## The cards' holders while upright: a card drawn smaller keeps a box of
## the size it is drawn at.
var _card_holders: Array[Control] = []
## The rows the hand window takes under the cards while upright.
var _hand_room: Control = null
## A page that stands in the antes' place ([method replace_antes]) and the
## width it asked for.
var _replaced: Control = null
var _replaced_width := 0.0
## The cards' scale while upright.
var _card_scale := 1.0


func _ready() -> void:
	get_viewport().size_changed.connect(fit_shape)
	fit_shape()


## Is the window laid out for the upright table?
func is_upright() -> bool:
	return _upright


## Lay the window out for the canvas it stands on: upright while the
## window's canvas is the upright table's ([UprightMode]), as ever when not.
func fit_shape() -> void:
	if not is_inside_tree():
		return
	if UprightMode.is_upright_canvas(get_window()):
		_lay_upright(get_viewport_rect().size)
	elif _upright:
		_lay_sideways()


func _button_size(count: int) -> Vector2:
	if not _upright:
		return BUTTON_SIZE
	var inner := _dialog.size.x - 2.0 * OriginalDialog.MARGIN
	var gap := 12.0 * maxf(count - 1, 0)
	return Vector2(minf(BUTTON_SIZE.x, floorf((inner - gap) / maxf(count, 1))), UPRIGHT_BUTTON_H)


## The head's height: its own, or a folded lead's or status's.
func _head_height() -> float:
	var head_h := HEAD_HEIGHT
	for words in [_lead, _status]:
		var label := words as Label
		# Only a line laid out at its width knows its height.
		if label.size.x >= 100.0:
			head_h = maxf(head_h, minf(label.get_combined_minimum_size().y, 2.0 * HEAD_HEIGHT))
	return head_h


## The height the antes' row takes upright: a caption and a card, or the
## page that stands in their place.
func _ante_height() -> float:
	var ante_h := CAPTION_HEIGHT + CAPTION_GAP + CardPreview.SIZE.y * _card_scale
	if _replaced != null:
		ante_h = maxf(ante_h, _replaced.get_combined_minimum_size().y)
	return ante_h


func _lay_upright(canvas: Vector2) -> void:
	_upright = true
	var w := minf(canvas.x - 2.0 * UPRIGHT_MARGIN, SIZE.x)
	var inner := w - 2.0 * OriginalDialog.MARGIN
	_card_scale = clampf((inner - CARD_GAP) / (2.0 * CardPreview.SIZE.x), 0.3, 1.0)
	for i in _cards.size():
		var card := _cards[i]
		var holder: Control = _card_holders[i] if i < _card_holders.size() else null
		if holder == null:
			holder = Control.new()
			holder.name = "CardHolder%d" % i
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var column := card.get_parent()
			column.add_child(holder)
			column.move_child(holder, card.get_index())
			column.remove_child(card)
			holder.add_child(card)
			_card_holders.append(holder)
		holder.custom_minimum_size = CardPreview.SIZE * _card_scale
		card.position = Vector2.ZERO
		card.scale = Vector2(_card_scale, _card_scale)
		_captions[i].custom_minimum_size.x = CardPreview.SIZE.x * _card_scale
	if _replaced != null:
		_replaced.custom_minimum_size.x = inner
		_fold_grids(inner)
	_ante_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _hand_room == null:
		_hand_room = Control.new()
		_hand_room.name = "HandRoom"
		_hand_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dialog.body().add_child(_hand_room)
	var hand_h := _hand.size.y if _hand != null else 0.0
	_hand_room.custom_minimum_size.y = hand_h
	var h := 2.0 * OriginalDialog.MARGIN + _head_height() + 2.0 * BODY_SEPARATION + _ante_height() \
		+ hand_h + COLUMN_SEPARATION + UPRIGHT_BUTTON_H + 12.0
	h = minf(h, canvas.y - 2.0 * UPRIGHT_MARGIN)
	_dialog.size = Vector2(w, h)
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_size_row()
	_place_hand()


## A PAGE IN THE ANTES' PLACE NO WIDER THAN THE WINDOW UPRIGHT (the bug
## campaign of 2026-12-18, hupright-7): a LAN seat's match panel sets its
## rules two to a row, unwrapped, and on a tall phone's 480-unit canvas
## that ran past the window's right edge. Upright, while the page is wider
## than [param inner], each grid in it stands in one column; sideways it
## has its columns back ([method _lay_sideways]).
const SIDEWAYS_COLUMNS := &"sideways_columns"


func _fold_grids(inner: float) -> void:
	for node in _replaced.find_children("*", "GridContainer", true, false):
		var grid := node as GridContainer
		if grid.columns <= 1 or _replaced.get_combined_minimum_size().x <= inner + 0.5:
			continue
		grid.set_meta(SIDEWAYS_COLUMNS, grid.columns)
		grid.columns = 1


func _lay_sideways() -> void:
	_upright = false
	_card_scale = 1.0
	for i in _card_holders.size():
		var holder := _card_holders[i]
		var card := _cards[i]
		var column := holder.get_parent()
		holder.remove_child(card)
		column.add_child(card)
		column.move_child(card, holder.get_index())
		column.remove_child(holder)
		holder.queue_free()
		card.scale = Vector2.ONE
		_captions[i].custom_minimum_size.x = CardPreview.SIZE.x
	_card_holders.clear()
	if _replaced != null:
		_replaced.custom_minimum_size.x = _replaced_width
		for node in _replaced.find_children("*", "GridContainer", true, false):
			if node.has_meta(SIDEWAYS_COLUMNS):
				(node as GridContainer).columns = int(node.get_meta(SIDEWAYS_COLUMNS))
				node.remove_meta(SIDEWAYS_COLUMNS)
	_ante_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _hand_room != null:
		_hand_room.get_parent().remove_child(_hand_room)
		_hand_room.queue_free()
		_hand_room = null
	_dialog.size = SIZE
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_size_row()
	_place_hand()


## The hand window: between the two figures sideways ([constant
## HAND_CENTRE]), under the two cards upright.
func _place_hand() -> void:
	if _hand == null:
		return
	if not _upright:
		_hand.position = (HAND_CENTRE - _hand.size / 2.0).round()
		return
	# Where the body puts the room under the cards: the column's margin, the
	# head (taller when a long lead folds), the antes, a gap after each.
	var top := OriginalDialog.MARGIN + _head_height() + 2.0 * BODY_SEPARATION + _ante_height()
	_hand.position = Vector2(roundf((_dialog.size.x - _hand.size.x) * 0.5), roundf(top))
	if _hand_room != null and not is_equal_approx(_hand_room.custom_minimum_size.y, _hand.size.y):
		fit_shape.call_deferred()
# --- end the upright table ---
