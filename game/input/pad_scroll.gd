class_name PadScroll
extends RefCounted
## WHAT SCROLLS, for the pad layer ([PadControls]). `[QoL]`, campaign
## 2026-12-30 (a player: *"improve the behavior of scrolling bars with a
## controller"*).
##
## The right stick used to type wheel notches at the pointer: nothing moved
## unless the pointer lay on the list, a slider under it took them instead,
## and the list jumped an eighth of a page at a time. [method area] finds the
## scrolling area the stick means — the one under the pointer, else the
## window's own — and [method by] turns its bar pixel by pixel. What turns by
## the wheel alone (the fan of cards, the Deck Builder's shelves, the map)
## keeps its notches.
##
## Static, and no state.

## What turns by the wheel itself, or has no one list to turn (the duel's
## table), says so with this: from there the stick is the wheel, as ever.
const OWN := &"pad_wheel"

## An area of the whole screen's is only meant from outside it when it is
## this much of the screen: a small list beside a table is not.
const MAIN_AREA := 0.2


## The bar of [param control] along [param axis] (0 across, 1 up and down),
## null where it has none or nothing to turn.
static func bar(control: Control, axis: int) -> ScrollBar:
	var out: ScrollBar = null
	if control is ScrollContainer:
		var box := control as ScrollContainer
		out = box.get_v_scroll_bar() if axis == 1 else box.get_h_scroll_bar()
		if (box.vertical_scroll_mode if axis == 1 else box.horizontal_scroll_mode) \
				== ScrollContainer.SCROLL_MODE_DISABLED:
			return null
	elif axis == 1 and control is RichTextLabel:
		out = (control as RichTextLabel).get_v_scroll_bar() if (control as RichTextLabel).scroll_active else null
	elif axis == 1 and control is ItemList:
		out = (control as ItemList).get_v_scroll_bar()
	elif axis == 1 and control is TextEdit:
		out = (control as TextEdit).get_v_scroll_bar()
	elif control is Tree:
		# Its bars are its own children, and it has no word for them.
		for child in control.get_children(true):
			if child is VScrollBar and axis == 1 or child is HScrollBar and axis == 0:
				out = child as ScrollBar
	return out if out != null and out.max_value - out.min_value > out.page + 0.5 else null


## How far [param bar] can still turn that way ([param way] -1 or 1).
static func room(bar_: ScrollBar, way: float) -> float:
	if bar_ == null:
		return 0.0
	return bar_.value - bar_.min_value if way < 0.0 else bar_.max_value - bar_.page - bar_.value


## The area the stick turns with the pointer on [param here]: the nearest
## around it with room that way, else the nearest that turns at all; with none
## around it, the largest in its own window. Null: nothing here scrolls so.
static func area(here: Control, axis: int, way: float) -> Control:
	var spent: Control = null
	var node: Node = here
	while node != null and not (node is Window):
		if node is Control and bar(node as Control, axis) != null:
			if room(bar(node as Control, axis), way) > 0.0:
				return node as Control
			if spent == null:
				spent = node as Control
		node = node.get_parent()
	if spent != null or here == null:
		return spent
	var screen := here.get_viewport().get_visible_rect().size
	node = here
	while node != null and not (node is Window):
		if node.has_meta(OWN):
			return null
		var ground := node as Control
		if ground != null and ground.mouse_filter == Control.MOUSE_FILTER_STOP or node.get_parent() is Window:
			var found := _largest(node, axis)
			if found != null:
				var whole := ground == null or ground.size.x * ground.size.y >= 0.9 * screen.x * screen.y
				if not whole or found.size.x * found.size.y >= MAIN_AREA * screen.x * screen.y:
					return found
			if ground != null and ground.size.x >= screen.x and ground.size.y >= screen.y:
				return null
		node = node.get_parent()
	return null


static func _largest(node: Node, axis: int) -> Control:
	var best: Control = null
	if node is CanvasItem and not (node as CanvasItem).visible or node is Window:
		return null
	if node is Control and bar(node as Control, axis) != null:
		return node as Control
	for child in node.get_children():
		var found := _largest(child, axis)
		if found != null and (best == null or found.size.x * found.size.y > best.size.x * best.size.y):
			best = found
	return best


## [param control] turned by [param pixels] along [param axis]; what is less
## than a pixel is handed back for the next time.
static func by(control: Control, axis: int, pixels: float) -> float:
	var turned := bar(control, axis)
	if turned == null:
		return 0.0
	var whole := float(int(pixels))
	if whole != 0.0:
		turned.value += whole
	return pixels - whole


## [param line], somewhere inside [param box], brought into sight whole and a
## little more, at once: the container lays its content out by itself only
## with the next frame.
static func show_line(box: ScrollContainer, line: Control) -> void:
	var at := box.get_global_transform().affine_inverse() * (line.get_global_transform() * Rect2(Vector2.ZERO, line.size))
	var margin := minf(16.0, maxf(0.0, (box.size.y - at.size.y) / 2.0))
	var down := bar(box, 1)
	if down != null:
		if at.position.y < margin:
			down.value += at.position.y - margin
		elif at.end.y > box.size.y - margin:
			down.value += at.end.y - box.size.y + margin
	var across := bar(box, 0)
	if across != null:
		if at.position.x < 0.0:
			across.value += at.position.x
		elif at.end.x > box.size.x:
			across.value += at.end.x - box.size.x
	settle(box)


## The content where the bars say it is, now.
static func settle(box: ScrollContainer) -> void:
	box.notification(Container.NOTIFICATION_SORT_CHILDREN)
