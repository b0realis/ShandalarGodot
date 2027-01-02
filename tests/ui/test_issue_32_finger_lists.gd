extends GutTest
## GitHub issue #32, its second report (31 December 2026, a player on a fold
## phone): a list's scroll bar "is very difficult to get a hold of for
## touchscreen", and "any sort of slide or flick over cards … also grabs the
## card". A slide scrolls every list now, a flick runs on, a finger beside a
## thin bar has it, and the Deck Builder's cards scroll their own way: pulled
## across, or held first, a card is dragged as ever ([TouchControls]).

var _xform: Transform2D
var _stage: CanvasLayer
var _ground: Control
var layer: Node
var _was := false
var _buttons: Array = []


func before_each() -> void:
	layer = get_tree().root.get_node("TouchControls")
	_xform = get_tree().root.get_final_transform()
	_was = layer.is_active()
	layer.set_active(true)
	_buttons.clear()
	layer.synthesized.connect(_on_made)
	_stage = CanvasLayer.new()
	_stage.layer = 200      # above the test runner's own panel
	add_child_autofree(_stage)
	_ground = Control.new()
	_ground.size = Vector2(1280, 800)
	_stage.add_child(_ground)


func after_each() -> void:
	layer.synthesized.disconnect(_on_made)
	layer.set_active(false)
	layer.set_active(_was)
	await get_tree().process_frame


func _on_made(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_buttons.append([event.button_index, event.pressed])


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _finger(at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = _xform * at
	touch.pressed = pressed
	Input.parse_input_event(touch)
	await _settle()


func _move(at: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.position = _xform * at
	drag.relative = Vector2.ONE
	Input.parse_input_event(drag)
	await _settle()


## A slow slide, held still at its end so that no flick runs on.
func _slide(from: Vector2, to: Vector2) -> void:
	await _finger(from, true)
	await _move(from.lerp(to, 0.5))
	await _move(to)
	await wait_seconds(0.12)
	await _finger(to, false)


## Every kind of list the game has, with far more in it than it shows.
func _list_of(kind: String) -> Control:
	var list: Control
	match kind:
		"ItemList":
			list = ItemList.new()
			for i in 80: (list as ItemList).add_item("Card %d" % i)
		"Tree":
			list = Tree.new()
			var root := (list as Tree).create_item()
			for i in 80: (list as Tree).create_item(root).set_text(0, "Row %d" % i)
		"RichTextLabel":
			list = RichTextLabel.new()
			(list as RichTextLabel).text = "line\n".repeat(80)
		"TextEdit":
			list = TextEdit.new()
			(list as TextEdit).text = "line\n".repeat(80)
	list.position = Vector2(200, 100)
	list.size = Vector2(300, 400)
	_ground.add_child(list)
	return list


func test_a_slide_scrolls_every_kind_of_list() -> void:
	for kind in ["ItemList", "Tree", "RichTextLabel", "TextEdit"]:
		_buttons.clear()
		var list := _list_of(kind)
		await _settle()
		var bar := PadScroll.bar(list, 1)
		assert_not_null(bar, kind)
		await _slide(Vector2(300, 400), Vector2(300, 250))
		var moved := bar.value * ((list as TextEdit).get_line_height() if list is TextEdit else 1)
		assert_almost_eq(moved, 150.0, 30.0, "%s: the rows went with the finger" % kind)
		assert_eq(_buttons, [], "%s: and nothing was pressed" % kind)
		await _slide(Vector2(300, 200), Vector2(300, 400))
		assert_almost_eq(bar.value, 0.0, 0.01, "%s: and back to its top" % kind)
		list.free()


func test_a_tap_on_a_list_still_picks() -> void:
	var list := _list_of("ItemList") as ItemList
	await _settle()
	await _finger(Vector2(260, 130), true)
	await _finger(Vector2(260, 130), false)
	assert_eq(list.get_selected_items().size(), 1)


func test_a_flick_runs_on_and_a_touch_stops_it() -> void:
	var list := _list_of("ItemList") as ItemList
	await _settle()
	var bar := list.get_v_scroll_bar()
	await _finger(Vector2(300, 450), true)
	await _move(Vector2(300, 400))
	await _move(Vector2(300, 340))
	await _finger(Vector2(300, 340), false)
	var at_lift := bar.value
	layer.run_on(50.0)
	assert_gt(bar.value, at_lift, "it runs on")
	await _finger(Vector2(300, 300), true)
	var stopped := bar.value
	layer.run_on(50.0)
	assert_eq(bar.value, stopped, "a finger stops it")
	await _finger(Vector2(300, 300), false)
	assert_eq(list.get_selected_items().size(), 0, "and that touch picked nothing")
	await _finger(Vector2(300, 300), true)
	await _finger(Vector2(300, 300), false)
	assert_eq(list.get_selected_items().size(), 1, "the next one does")


func test_a_run_ends_by_itself_and_at_the_lists_end() -> void:
	var list := _list_of("ItemList") as ItemList
	await _settle()
	await _finger(Vector2(300, 450), true)
	await _move(Vector2(300, 380))
	await _finger(Vector2(300, 380), false)
	for i in 200: layer.run_on(16.0)
	assert_eq(layer._run, Vector2.ZERO, "it dies away")
	var bar := list.get_v_scroll_bar()
	bar.value = bar.max_value
	await _finger(Vector2(300, 450), true)
	await _move(Vector2(300, 380))
	await _finger(Vector2(300, 380), false)
	layer.run_on(16.0)
	assert_eq(layer._run, Vector2.ZERO, "nowhere to run to")


func test_a_finger_beside_a_thin_bar_has_it() -> void:
	var list := _list_of("ItemList") as ItemList
	await _settle()
	var bar := list.get_v_scroll_bar()
	var thumb := bar.get_global_rect()
	assert_lt(thumb.size.x, TouchControls.BAR_WIDE_ENOUGH)
	var from := Vector2(thumb.position.x - 10.0, 130)
	await _slide(from, from + Vector2(0, 100))
	var all := bar.max_value - bar.page
	var track := thumb.size.y * (1.0 - bar.page / bar.max_value)
	assert_almost_eq(bar.value, 100.0 * all / track, 6.0, "the thumb went as far as the finger")
	assert_eq(_buttons, [], "nothing was pressed")
	# On the bar itself too.
	from = Vector2(thumb.get_center().x, 300)
	await _slide(from, from - Vector2(0, 300))
	assert_almost_eq(bar.value, 0.0, 0.01)


# --------------------------------------------------- the Deck Builder's cards --

func _deck_builder() -> DeckBuilderScreen:
	var screen: DeckBuilderScreen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
	_ground.add_child(screen)
	await wait_process_frames(3)
	return screen


func test_a_slide_along_the_inventory_scrolls_and_a_pull_across_takes_the_card() -> void:
	var screen := await _deck_builder()
	var area := screen._inventory
	var at: Vector2 = area._cells[5].get_global_rect().get_center()
	assert_eq(area.finger_axis(), 0)
	await _finger(at, true)
	await _move(at - Vector2(60, 5))
	await _move(at - Vector2(300, 8))
	assert_false(get_viewport().gui_is_dragging(), "no card came along")
	assert_gt(area.offset(), 0, "the cards slid")
	await wait_seconds(0.12)
	await _finger(at - Vector2(300, 8), false)
	assert_eq(_buttons, [])
	assert_eq(screen.deck.total(), 0)
	await _finger(at, true)
	await _move(at - Vector2(4, 40))
	await _move(at - Vector2(8, 200))
	assert_true(get_viewport().gui_is_dragging(), "pulled up, the card comes")
	var deck_at := screen._deck_area.get_global_rect().get_center()
	await _move(deck_at)
	await _finger(deck_at, false)
	assert_eq(screen.deck.total(), 1, "and is dropped into the deck")


func test_the_decks_cards_slide_up_and_down_and_a_card_held_first_is_taken() -> void:
	var screen := await _deck_builder()
	var area := screen._deck_area
	var some: Array = []
	for card_name in CardRegistry.all_names():
		if some.size() == 90: break
		some.append(card_name)
	for card_name in some: screen.deck.add(card_name)
	screen.refresh()
	await _settle()
	assert_eq(area.finger_axis(), 1, "more cards than the area shows")
	var at := area._grid.get_global_rect().get_center()
	await _slide(at, at - Vector2(0, 120))
	assert_almost_eq(area._scroll_px, 120.0, 1.0, "by the pixel, with the finger")
	assert_eq(_buttons, [])
	await _finger(at, true)
	await wait_seconds(0.55)
	await _move(at + Vector2(0, 40))
	await _move(at + Vector2(0, 90))
	assert_true(get_viewport().gui_is_dragging(), "held, then pulled down: the card comes")
	assert_almost_eq(area._scroll_px, 120.0, 1.0, "and the deck stays")
	await _finger(at, false)


func test_a_deck_that_all_shows_drags_as_ever() -> void:
	var screen := await _deck_builder()
	screen.deck.add("Forest")
	screen.refresh()
	assert_eq(screen._deck_area.finger_axis(), -1)
