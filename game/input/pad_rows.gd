class_name PadRows
extends RefCounted
## THE ROWS A D-PAD WALKS inside one control: an [ItemList]'s, a [Tree]'s, a
## [TabBar]'s tabs. `[QoL]`, campaign 2026-12-26 (a player: the controller
## *"sometimes fails to recognize where the pointer is, leading to soft locks
## needing to use analog stick"*).
##
## The pad layer's hop ([PadControls]) knows controls, and a list is one
## control: hopped onto as a whole its rows were the stick's alone, and most
## lists were no target at all. So the layer asks here. [method nearest] is
## the row in sight a hop lands on as it arrives; [method beside] is the next
## row that way, scrolled into sight; an empty rect says "none", and the hop
## goes on past the list. Everything is in the control's own coordinates,
## and nothing is chosen: the pointer stands on a row, A clicks it, as a
## mouse would.
##
## Static, and no state.

## The pointer stands this far inside a row at least, so it is on no other.
const INSET := 2.0


## Whether [param control] has rows to walk.
static func has_rows(control: Control) -> bool:
	if control is ItemList:
		return (control as ItemList).item_count > 0
	if control is Tree:
		return _first_leaf(control as Tree) != null
	if control is TabBar:
		return (control as TabBar).tab_count > 0
	return false


## The row in sight nearest to [param from]; an empty rect for none.
static func nearest(control: Control, from: Vector2) -> Rect2:
	var inside := Rect2(Vector2.ZERO, control.size)
	var at := from.clamp(Vector2(INSET, INSET), (control.size - Vector2(INSET, INSET)).max(Vector2(INSET, INSET)))
	if control is ItemList:
		var list := control as ItemList
		var index := list.get_item_at_position(at, false)
		return _item_rect(list, index).intersection(inside) if index >= 0 else Rect2()
	if control is Tree:
		var tree := control as Tree
		var best := Rect2()
		var best_off := INF
		var item := _first_leaf(tree)
		while item != null:
			var row := tree.get_item_area_rect(item).intersection(inside)
			if row.has_area():
				var off := absf(row.get_center().y - at.y)
				if off < best_off:
					best = row
					best_off = off
				elif best.has_area():
					break           # the rows stand in order: past the nearest
			elif best.has_area():
				break
			item = item.get_next_visible(false)
		return best
	if control is TabBar:
		var bar := control as TabBar
		var best := Rect2()
		for i in bar.tab_count:
			var tab := _tab_rect(bar, i).intersection(inside)
			if tab.has_area() and (not best.has_area()
					or absf(tab.get_center().x - at.x) < absf(best.get_center().x - at.x)):
				best = tab
		return best
	return Rect2()


## The row beside the one at [param at] the way of [param dir], scrolled into
## sight; an empty rect at the control's edge that way, or with no row there.
static func beside(control: Control, at: Vector2, dir: Vector2) -> Rect2:
	var inside := Rect2(Vector2.ZERO, control.size)
	if control is ItemList:
		var list := control as ItemList
		var from := list.get_item_at_position(at, true)
		if from < 0:
			return Rect2()
		var next := item_beside(list, from, dir)
		if next < 0:
			return Rect2()
		show_item(list, next)
		return _item_rect(list, next).intersection(inside)
	if control is Tree:
		var tree := control as Tree
		var item := tree.get_item_at_position(at)
		if item == null or dir.y == 0.0:
			return Rect2()
		var next := item.get_next_visible(false) if dir.y > 0.0 else item.get_prev_visible(false)
		if next == null or (tree.hide_root and next == tree.get_root()):
			return Rect2()
		var row := tree.get_item_area_rect(next)
		if row.position.y < 0.0 or row.end.y > tree.size.y:
			# The bar moves at once, the rows only as the table is drawn.
			var was := tree.get_scroll()
			tree.scroll_to_item(next)
			row.position -= tree.get_scroll() - was
		return row.intersection(inside)
	if control is TabBar:
		var bar := control as TabBar
		var from := bar.get_tab_idx_at_point(at)
		if from < 0 or dir.x == 0.0:
			return Rect2()
		var step := 1 if dir.x > 0.0 else -1
		var next := from + step
		while next >= 0 and next < bar.tab_count and (bar.is_tab_disabled(next) or bar.is_tab_hidden(next)):
			next += step
		if next < 0 or next >= bar.tab_count:
			return Rect2()
		bar.ensure_tab_visible(next)
		return _tab_rect(bar, next).intersection(inside)
	return Rect2()


## The row of [param list] beside row [param from] the way of [param dir]
## (its columns as drawn), -1 at the list's edge.
static func item_beside(list: ItemList, from: int, dir: Vector2) -> int:
	var count := list.item_count
	var most := list.max_columns if list.max_columns > 0 else count
	var columns := 1
	var top := list.get_item_rect(0).position.y
	while columns < count and columns < most and is_equal_approx(list.get_item_rect(columns).position.y, top):
		columns += 1
	if dir.x > 0.0:
		return from + 1 if from % columns < columns - 1 and from + 1 < count else -1
	if dir.x < 0.0:
		return from - 1 if from % columns > 0 else -1
	if dir.y > 0.0:
		return from + columns if from + columns < count else -1
	if dir.y < 0.0:
		return from - columns if from - columns >= 0 else -1
	return -1


## Row [param index] of [param list] scrolled into sight, no further than it
## takes.
static func show_item(list: ItemList, index: int) -> void:
	var bar := list.get_v_scroll_bar()
	if bar == null:
		return
	var row := list.get_item_rect(index)
	var panel := list.get_theme_stylebox("panel")
	var top := panel.get_margin(SIDE_TOP) if panel != null else 0.0
	var bottom := list.size.y - (panel.get_margin(SIDE_BOTTOM) if panel != null else 0.0)
	if row.position.y - bar.value < top:
		bar.value = row.position.y - top
	elif row.end.y - bar.value > bottom:
		bar.value = row.end.y - bottom


## An item's rect as the list stands scrolled ([method ItemList.get_item_rect]
## leaves the scroll out).
static func _item_rect(list: ItemList, index: int) -> Rect2:
	var row := list.get_item_rect(index)
	var bar := list.get_v_scroll_bar()
	if bar != null:
		row.position.y -= bar.value
	return row


static func _tab_rect(bar: TabBar, index: int) -> Rect2:
	if bar.is_tab_disabled(index) or bar.is_tab_hidden(index):
		return Rect2()
	return bar.get_tab_rect(index)


static func _first_leaf(tree: Tree) -> TreeItem:
	var root := tree.get_root()
	if root == null:
		return null
	return root.get_next_visible(false) if tree.hide_root else root
