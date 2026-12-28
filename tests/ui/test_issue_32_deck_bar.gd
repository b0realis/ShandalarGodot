extends GutTest
## ISSUE #32, point 5 (28 December 2026, a player on a fold phone): *"the
## horizontal scroll bar at the bottom of the deckbuilder is difficult and
## unreliable to scroll with. Often I end up closing out the app because
## it's too close to and interferes with phone home switcher bar."* Where the
## touch layer is on, the Deck Builder's scroll bars are thick enough for a
## fingertip and the Inventory's lies over its cards; under a mouse the
## screen is as it was.

var screen: DeckBuilderScreen


func after_each() -> void:
	TouchControls.apply_settings()


func _open(touch: bool, room := Vector2(1280, 800)) -> void:
	TouchControls.set_active(touch)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(room)
	add_child_autofree(viewport)
	screen = (load("res://game/deck_builder/deck_builder_screen.tscn") as PackedScene).instantiate()
	viewport.add_child(screen)
	for i in 3:
		await get_tree().process_frame


func test_under_a_mouse_nothing_moved() -> void:
	await _open(false)
	for area: CardArea in [screen._deck_area, screen._sideboard_area, screen._inventory]:
		assert_eq(area.bar_thickness, CardArea.BAR_THICKNESS)
		assert_false(area.bar_on_top)
	assert_eq(screen._inventory.size.y, DeckBuilderScreen.INVENTORY_H)
	assert_eq(screen._sideboard_area.size.y, DeckBuilderScreen.SIDEBOARD_H)
	assert_eq(screen._inventory._bar.position.y, screen._inventory.size.y - 12.0, "under the cards")
	assert_eq(screen._inventory._grid.position.y, 0.0)


func test_under_a_finger_the_inventory_s_bar_is_thick_and_over_the_cards() -> void:
	for room in [Vector2(1280, 800), Vector2(1280, 1160), Vector2(1780, 800)]:
		await _open(true, room)
		var bar := screen._inventory._bar.get_global_rect()
		assert_eq(bar.size.y, CardArea.TOUCH_BAR_THICKNESS, "%s: a fingertip's" % room)
		assert_gte(room.y - bar.end.y, MiniCard.SIZE.y, "%s: a card's height from the screen's edge" % room)
		var cards := screen._inventory._grid.get_global_rect()
		assert_gte(cards.position.y, bar.end.y, "%s: the cards under it" % room)
		assert_gte(cards.size.y, MiniCard.SIZE.y, "%s: whole" % room)
		assert_lte(cards.end.y, room.y, "%s: on the screen" % room)
		assert_eq(screen._sideboard_area._bar.size.y, CardArea.TOUCH_BAR_THICKNESS, "%s: the sideboard's too" % room)
		assert_gte(screen._sideboard_area._grid.size.y, MiniCard.SIZE.y, "%s: its cards whole" % room)
		assert_lte(screen._deck_area._bar.size.x, screen._deck_area.side_width(), "%s: the deck's in its column" % room)
		assert_lte(screen._sideboard_area.get_global_rect().end.y, screen._command_row.get_global_rect().position.y,
			"%s: nothing over the buttons" % room)
		assert_lte(screen._deck_area.get_global_rect().end.y, screen._sideboard_area.get_global_rect().position.y,
			"%s: nor over the sideboard" % room)


func test_the_bar_still_scrolls_the_cards() -> void:
	await _open(true)
	var before := screen._inventory._offset
	screen._inventory._bar.value = 5.0
	assert_gt(screen._inventory._offset, before)


func test_the_touch_layer_switched_moves_the_bars_at_the_next_layout() -> void:
	await _open(false)
	TouchControls.set_active(true)
	screen._layout()
	assert_true(screen._inventory.bar_on_top)
	assert_eq(screen._inventory.size.y, DeckBuilderScreen.INVENTORY_H + 18.0)
	TouchControls.set_active(false)
	screen._layout()
	assert_false(screen._inventory.bar_on_top)
	assert_eq(screen._inventory.size.y, DeckBuilderScreen.INVENTORY_H)
