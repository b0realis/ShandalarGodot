class_name QuestCardReel
extends PanelContainer
## THE RANDOM QUEST SPELL'S REEL [ours; the owner, 2026-12-04: *"With on -
## the pick button is replaced by random spell selection button and then
## with some nice small random art the random Card is selected :)"*]. With
## the Campaign Settings' Random quest spell ([member
## AdventurePlayer.random_quest_spell]) the card quest's town draws the card
## and gives it before this is made ([method
## WorldScreen.give_random_quest_card]); the reel only shows it: the hero's
## cards that fit ([member names]) flick past in a small card frame, slower
## and slower, and stop on the card drawn ([member drawn]), lit — about
## 1.5 s ([method length]) — then [signal finished]. One card alone
## flicks between its back and its face.
##
## ANY PRESS SKIPS IT — a click anywhere, a key, a pad's button: the reel
## ends at once and keeps the press (nothing under it hears it; a double
## click's second press, the one that chose it, skips nothing). The card is
## the same whether it ran out or was skipped: it was given before. It
## plays only as the transitions do ([method wanted]: the Options'
## "Transitions", never headless); without it the town simply says what
## was given. The order of the flicks is for the eye alone, never drawn on
## the adventure's dice.

## The reel has stopped (run out or skipped), once.
signal finished

## The card frame's size, of [constant CardPreview.SIZE] (150 × 214 at the
## panel's own size).
const CARD_SCALE := 0.5
## The flicks: this many cards shown, the drawn one last; the first stays
## [constant FASTEST] seconds, each after it a little longer (quadratic) up
## to [constant SLOWEST] for the one before the drawn card, which stays
## [constant HOLD] seconds, lit.
const FLICKS := 12
const FASTEST := 0.04
const SLOWEST := 0.22
const HOLD := 0.4
const TITLE := "A random spell"

## The names of the hero's cards that fit, as the picker would list them.
var names: Array[String] = []
## The card drawn and given.
var drawn := ""
## The panel's size (the big panel's [constant WorldHud.BIG]).
var k := 1.0
## The card names shown, in order, the drawn one last; "" its back.
var shown: Array[String] = []
## When each of [member shown] comes up, from the reel's start, and when the
## reel ends.
var _starts: Array[float] = []
var _end := 0.0
var _clock := 0.0
var _at := -1
var _done := false
var _card: CardPreview
var _rim: Panel
var _caption: Label


## Whether a reel plays: as the transitions do ([method TileReveal.wanted]:
## the Options' switch, never headless, [member TileReveal.forced] for the
## tests).
static func wanted() -> bool:
	return TileReveal.wanted()


## When each of [param count] flicks comes up, from the reel's start, and
## last when the reel ends: each stays [constant FASTEST] seconds and
## longer by the square of how far along it is, to [constant SLOWEST] for
## the one before the last; the last stays [constant HOLD].
static func timeline(count: int) -> Array[float]:
	var out: Array[float] = []
	var at := 0.0
	for i in count - 1:
		out.append(at)
		var share := float(i) / float(maxi(count - 2, 1))
		at += FASTEST + (SLOWEST - FASTEST) * share * share
	out.append(at)
	out.append(at + HOLD)
	return out


## The whole reel run out, in seconds: about 1.5.
static func length() -> float:
	return timeline(FLICKS)[FLICKS]


## THE FLICKS for [param fit] (the names that fit) ending on [param card]:
## the names round and round in a shuffled order that comes to [param
## card] last — never the same card twice running —, or, with one name,
## its back and its face by turns. [param rng] only shuffles.
static func flicks(fit: Array[String], card: String, rng: RandomNumberGenerator) -> Array[String]:
	var order: Array[String] = []
	for name_fit in fit:
		if name_fit != "" and not order.has(name_fit):
			order.append(name_fit)
	if not order.has(card):
		order.append(card)
	var out: Array[String] = []
	if order.size() == 1:
		for i in FLICKS:
			out.append(card if (FLICKS - 1 - i) % 2 == 0 else "")
		return out
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap
	var last := order.find(card)
	var first := posmod(last - (FLICKS - 1), order.size())
	for i in FLICKS:
		out.append(order[(first + i) % order.size()])
	return out


func _ready() -> void:
	name = "QuestCardReel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PaneStyle.glass(12.0))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(6 * k))
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var heading := QuestCardPane._words(TITLE, int(18 * k), PaneStyle.GOLD)
	heading.name = "QuestReelTitle"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var holder := Control.new()
	holder.name = "QuestReelFrame"
	holder.custom_minimum_size = CardPreview.SIZE * CARD_SCALE * k
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = CardPreview.new()
	_card.name = "QuestReelCard"
	_card.docked = true
	_card.scale = Vector2.ONE * CARD_SCALE * k
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_card)
	_rim = Panel.new()
	_rim.name = "QuestReelRim"
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = PaneStyle.GOLD
	rim.set_border_width_all(3)
	rim.set_corner_radius_all(8)
	rim.set_expand_margin_all(3)
	_rim.add_theme_stylebox_override("panel", rim)
	_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim.visible = false
	holder.add_child(_rim)
	column.add_child(holder)
	_caption = QuestCardPane._words("", int(15 * k), PaneStyle.INK)
	_caption.name = "QuestReelName"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.custom_minimum_size = Vector2(CardPreview.SIZE.x * CARD_SCALE * k, 0)
	_caption.clip_text = true
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_caption)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	shown = flicks(names, drawn, rng)
	_starts = timeline(shown.size())
	_end = _starts.pop_back()
	# The pictures decoded ahead, off the thread that draws.
	var faces: Array[String] = []
	for card_name in shown:
		if card_name != "" and not faces.has(card_name):
			faces.append(card_name)
	CardArtWarmer.warm(self, faces, true)
	_show(0)


func _process(delta: float) -> void:
	if _done:
		return
	_clock += delta
	if _clock >= _end:
		_stop()
		return
	var at := _at
	while at + 1 < _starts.size() and _starts[at + 1] <= _clock:
		at += 1
	if at != _at:
		_show(at)


## Flick [param at] of [member shown] up: the card (its back for ""), its
## name under it; the drawn card, the last, lit.
func _show(at: int) -> void:
	_at = at
	var card_name := shown[at]
	if card_name == "" or not PaneStyle.show_card(_card, card_name):
		_card.show_back()
	_caption.text = card_name
	var last := at == shown.size() - 1
	_rim.visible = last
	_caption.add_theme_color_override("font_color", PaneStyle.GOLD if last else PaneStyle.INK)


## The card the reel shows now ("" its back).
func showing() -> String:
	return shown[_at] if _at >= 0 and _at < shown.size() else ""


## Whether the reel has stopped.
func stopped() -> bool:
	return _done


## SKIP: the drawn card shown and the reel over, at once.
func skip() -> void:
	_stop()


func _stop() -> void:
	if _done:
		return
	_done = true
	if not shown.is_empty():
		_show(shown.size() - 1)
	finished.emit()


func _input(event: InputEvent) -> void:
	if _done or not is_visible_in_tree():
		return
	if _skips(event):
		get_viewport().set_input_as_handled()
		skip()


## Whether [param event] is a press that skips the reel: a mouse button's
## (not a double click's second, the press that chose the reel), a key's
## (not a held key's repeat), a pad's button, a touch.
static func _skips(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		return click.pressed and not click.double_click
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false
