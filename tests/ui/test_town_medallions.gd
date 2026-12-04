extends GutTest
## A TOWN'S CHOICES UNDER THEIR 1997 MEDALLIONS ([TownMedallion]; the owner,
## 2026-12-04: "lets try to use them above our buttons for decor"). With the
## skin's `town_medallions` and `town_rings` a village's, town's or city's
## five choices each stand under 1997's picture in its ring — the tent for
## Buy Cards, the arch of light for Edit deck, the door for the wise man,
## the stall for food, the path for Leave — lit while pointed at, grey when
## the choice cannot be taken; a click on the picture takes the choice, a
## letter still lights the button. Without the sheets the row is buttons,
## as before. The sheets here are made up: a colour per frame, no 1997 art.

const SCENE_SIZE := Vector2i(96, 72)
const RING_CELL := Vector2i(94, 56)

var _kept := {}


func before_each() -> void:
	TownMedallion.clear_cache()
	for key in [TownMedallion.SCENE_KEY, TownMedallion.RING_KEY]:
		_kept[key] = [GameSkin._texture_cache.get(key, "absent"), GameSkin._meta_cache.get(key, "absent")]


func after_each() -> void:
	for key in _kept:
		for pair in [[GameSkin._texture_cache, _kept[key][0]], [GameSkin._meta_cache, _kept[key][1]]]:
			var cache: Dictionary = pair[0]
			if pair[1] is String and pair[1] == "absent":
				cache.erase(key)
			else:
				cache[key] = pair[1]
	TownMedallion.clear_cache()


## The scenes: 24 frames of 96 x 72, six to a row, frame N filled with a
## grey of 10 x N; the rings: 4 rows of [ring 94 x 56, middle 64 x 20, caps
## 8 x 20], row R's ring red 60 x (R + 1).
func _sheets() -> void:
	var scenes := Image.create(SCENE_SIZE.x * 6, SCENE_SIZE.y * 4, false, Image.FORMAT_RGBA8)
	for frame in 24:
		var at := Vector2i((frame % 6) * SCENE_SIZE.x, (frame / 6) * SCENE_SIZE.y)
		scenes.fill_rect(Rect2i(at, SCENE_SIZE), Color8(10 * frame, 10 * frame, 10 * frame))
	var rings := Image.create(RING_CELL.x * 4, RING_CELL.y * 4, false, Image.FORMAT_RGBA8)
	var sizes: Array = []
	for row in 4:
		rings.fill_rect(Rect2i(Vector2i(0, row * RING_CELL.y), RING_CELL), Color8(60 * (row + 1), 0, 0))
		sizes.append_array([[94, 56], [64, 20], [8, 20], [8, 20]])
	GameSkin._texture_cache[TownMedallion.SCENE_KEY] = ImageTexture.create_from_image(scenes)
	GameSkin._meta_cache[TownMedallion.SCENE_KEY] = {"frame_width": 96, "frame_height": 72, "cols": 6}
	GameSkin._texture_cache[TownMedallion.RING_KEY] = ImageTexture.create_from_image(rings)
	GameSkin._meta_cache[TownMedallion.RING_KEY] = {"frame_width": 94, "frame_height": 56, "cols": 4,
		"sizes": sizes}


func _no_sheets() -> void:
	GameSkin._texture_cache[TownMedallion.SCENE_KEY] = null
	GameSkin._texture_cache[TownMedallion.RING_KEY] = null


func _town(food_ready := true) -> VisitPane:
	var pane := VisitPane.new()
	pane.place = {"kind": "town", "name": "Nowhere", "subtitle": "Town", "picture": "", "lines": [],
		"actions": [["buy", "Buy Cards", true], ["deck", "Edit deck/Sell cards", true],
			["wiseman", "Speak to Wise Man", true], ["food", "Buy 10 food for 20 gold", food_ready],
			["leave", "Leave the village", true]]}
	add_child_autofree(pane)
	await get_tree().process_frame
	await get_tree().process_frame
	return pane


func _holder(pane: VisitPane, action: String) -> TownMedallion:
	return pane._choices.get_node_or_null("Medallion_" + action) as TownMedallion


## The scene's grey inside a medallion texture: a pixel inside the scene
## below the ring (the scene stands 6 px lower than the ring and is 72 tall).
func _scene_grey(texture: Texture2D) -> int:
	return texture.get_image().get_pixel(50, 70).r8


func _ring_red(texture: Texture2D) -> int:
	return texture.get_image().get_pixel(1, 1).r8


func test_each_choice_stands_under_its_1997_picture() -> void:
	_sheets()
	var pane: VisitPane = await _town()
	var frames := {"buy": 3, "deck": 4, "wiseman": 2, "food": 0, "leave": 1}
	assert_eq(pane._choices.get_child_count(), 5)
	for action: String in frames:
		var holder := _holder(pane, action)
		assert_not_null(holder, action + " under a medallion")
		assert_eq(String(holder.button.name), "Choice_" + action)
		assert_eq(_scene_grey(holder._picture.texture), 10 * int(frames[action]), action + ": its scene")
		assert_eq(_ring_red(holder._picture.texture), 60, action + ": the blue ring (row 0)")
		var picture := holder._picture.get_global_rect()
		var button := holder.button.get_global_rect()
		assert_lt(picture.position.y, button.position.y, action + ": the picture over the button")
		assert_almost_eq(picture.get_center().x, button.get_center().x, 1.0, action + ": centred over it")


func test_a_medallion_is_the_picture_in_its_ring_as_1997_drew_it() -> void:
	_sheets()
	var made := TownMedallion.medallion(3, TownMedallion.RING_BLUE)
	assert_eq(made.get_size(), Vector2(104, 78), "ring 94 x 56, the scene 96 x 72 at (8, 6)")
	assert_eq(float(made.get_meta("feet")), 56.0, "the button's edge where 1997's bubble stood")
	assert_eq(made.get_image().get_pixel(4, 4).r8, 60, "the ring over the scene")
	assert_eq(made.get_image().get_pixel(100, 70).r8, 30, "the scene where the ring is not")


func test_pointing_lights_the_ring_and_a_choice_not_ready_is_grey() -> void:
	_sheets()
	var pane: VisitPane = await _town(false)
	var food := _holder(pane, "food")
	assert_true(food.button.disabled)
	assert_eq(_ring_red(food._picture.texture), 180, "grey ring (row 2) for food not affordable")
	var buy := _holder(pane, "buy")
	buy.button.mouse_entered.emit()
	assert_eq(_ring_red(buy._picture.texture), 120, "lit ring (row 1) while pointed at")
	food.button.disabled = false
	food.refresh()
	assert_eq(_ring_red(food._picture.texture), 60, "blue again once it can be taken")


func test_a_click_on_the_picture_takes_the_choice() -> void:
	_sheets()
	var pane: VisitPane = await _town()
	var went: Array = []
	pane.left.connect(func(then: String) -> void: went.append(then))
	var holder := _holder(pane, "deck")
	var at := holder._picture.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.global_position = at
		holder._picture_input(click)
	assert_eq(went, ["deck"], "Edit deck taken from its picture")


func test_a_letter_still_lights_its_button() -> void:
	_sheets()
	var pane: VisitPane = await _town()
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	assert_true(VisitPane.letter_choice(pane, pane._choices, key))
	assert_eq(pane.get_viewport().gui_get_focus_owner(), _holder(pane, "deck").button)


func test_without_the_sheets_the_choices_are_buttons_as_before() -> void:
	_no_sheets()
	var pane: VisitPane = await _town()
	for child in pane._choices.get_children():
		assert_true(child is Button, "%s is a plain button" % child.name)
	assert_eq(String(pane._choices.get_child(0).name), "Choice_buy")


func test_only_a_town_s_choices_wear_medallions() -> void:
	_sheets()
	var pane := VisitPane.new()
	pane.place = {"kind": "castle", "name": "A Castle", "subtitle": "Castle", "picture": "", "lines": [],
		"actions": [["leave", "Well... No.", true], ["enter", "Yes, enter the castle.", true]]}
	add_child_autofree(pane)
	await get_tree().process_frame
	for child in pane._choices.get_children():
		assert_true(child is Button, "1997 asked at a castle with words alone")


func test_a_2x_skin_composes_at_its_own_resolution() -> void:
	# The hi-res skin's sheets are pictures at twice the pixels, drawn at
	# 1997's size (GameSkin.texture_of): the medallion is made of their
	# pixels and drawn at 1997's 104 x 78 all the same.
	_sheets()
	for key in [TownMedallion.SCENE_KEY, TownMedallion.RING_KEY]:
		var small: Texture2D = GameSkin._texture_cache[key]
		var big := small.get_image()
		big.resize(big.get_width() * 2, big.get_height() * 2, Image.INTERPOLATE_NEAREST)
		GameSkin._texture_cache[key] = GameSkin.texture_of(big, Vector2i(small.get_width(), small.get_height()))
	var made := TownMedallion.medallion(3, TownMedallion.RING_BLUE)
	assert_eq(made.get_size(), Vector2(104, 78), "drawn at 1997's size")
	assert_eq(GameSkin.scale_of(made), 2, "made of the 2x pixels")
	assert_eq(made.get_image().get_size(), Vector2i(208, 156))
	assert_eq(float(made.get_meta("feet")), 56.0)
	assert_eq(made.get_image().get_pixel(200, 140).r8, 30, "the scene at its own place, doubled")
