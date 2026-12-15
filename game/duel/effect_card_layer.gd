class_name EffectCardLayer
extends Control
## THE EFFECT CARDS WITH NO PERMANENT UNDER THEM — a delayed trigger
## waiting for the end of the turn (Rukh Egg's bird). `Show invisible
## effects`, campaign 2026-12-15; see [EffectCards].
##
## In 1997 such an effect card lay in its controller's territory like any
## small card. [1997] This layer floats over the table, as
## [DamageMarkerLayer] does, and stands each seat's in a row at the top of
## that seat's territory: one card in from the left edge, which is the
## Spell Chain's lane ([member DuelScreen._chain_box]), and under the
## Situation Bar where the bar lies over the row.
##
## It owns no game state and writes none. Shaped after [DamageMarkerLayer]:
## the screen hands it state once per refresh and it follows the territory
## rect every frame, because containers settle after a rebuild returns.

## Clear air between two cards of a row, and off the territory's top.
const GAP := 6.0
const TOP := 8.0
## The row starts this far in from the territory's left edge: past the
## Spell Chain's lane, a card wide.
const LANE := MiniCard.SIZE.x + 16.0

## pid -> the Control whose rect is that seat's territory. Set by the
## screen.
var halves: Array = [null, null]
## Builds one effect card: `func(card: Dictionary, pid: int) -> Control`.
var make_card: Callable = Callable()
## The Situation Bar, which lies over the top of the lower territory: a
## row that would start under it starts below it instead.
var bar: Control = null

var _rows: Array = [[], []]   # pid -> [Control] in order
## What the rows were built from, so a redraw that changes nothing keeps
## its cards (and the pointer on one keeps its hover).
var _built: Array = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


## Rebuild from [param game]: nothing at all unless effect cards are shown.
func rebuild(game: MtgGame) -> void:
	var wanted: Array = [[], []]
	if game != null and EffectCards.shown() and make_card.is_valid():
		for pid in 2:
			wanted[pid] = EffectCards.cards(game.effect_notes_loose(pid))
	if wanted == _built and not _built.is_empty():
		lay_out()
		return
	_clear()
	_built = wanted
	for pid in 2:
		for card in wanted[pid]:
			var widget: Control = make_card.call(card, pid)
			if widget != null:
				add_child(widget)
				(_rows[pid] as Array).append(widget)
	var any := not (_rows[0] as Array).is_empty() or not (_rows[1] as Array).is_empty()
	if any:
		lay_out()
	set_process(any)


## The effect cards standing for [param pid], in order.
func cards_of(pid: int) -> Array:
	return (_rows[pid] as Array).duplicate()


func _process(_delta: float) -> void:
	lay_out()


func lay_out() -> void:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	for pid in 2:
		var half: Variant = halves[pid]
		if not (is_instance_valid(half) and half is Control):
			continue
		var rect := _on_screen(half as Control)
		var at := rect.position + Vector2(LANE, TOP)
		if is_instance_valid(bar) and bar.is_visible_in_tree():
			var over := _on_screen(bar)
			if over.intersects(Rect2(at, MiniCard.SIZE)):
				at.y = over.end.y + GAP
		for i in (_rows[pid] as Array).size():
			var widget: Control = _rows[pid][i]
			widget.size = MiniCard.SIZE
			widget.position = to_local * (at + Vector2(i * (MiniCard.SIZE.x + GAP), 0.0))


## Where [param control] is drawn — through its scale too (the Situation
## Bar wears the UI scale), which `get_global_rect` leaves out.
static func _on_screen(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


func _clear() -> void:
	_rows = [[], []]
	_built = []
	for child in get_children():
		remove_child(child)
		child.queue_free()
