extends GutTest
## THE "NEW" SEALS OF AN OPENED BOOSTER ARE SEEN WHOLE (the owner,
## 2026-12-22). The red wax seal of a card new to the collection sat on the
## card's top right corner — in the fan, behind the next card: only the last
## card's seal could be read. The lead showed where it could sit, at real
## size; the owner's pick: "A: top edge, left". The seal now stands on the
## card's top edge, a quarter of the way in, where no later card of the fan
## lies — sideways (one row) and upright (two rows).

const BOOSTER := ["Grizzly Bears", "Unsummon", "Hurloon Minotaur", "Pearled Unicorn", "Scathe Zombies",
	"Giant Growth", "Healing Salve", "Gray Ogre", "Merfolk of the Pearl Trident", "Mesa Pegasus", "Forest",
	"Serra Angel", "Sengir Vampire", "Air Elemental", "Shivan Dragon"]

var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size


func after_each() -> void:
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	get_viewport().gui_release_focus()
	await get_tree().process_frame


func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame


func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1   # as a claim: a release an earlier file left cannot land here
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


## Every card new: the fan at its fullest of seals.
func _booster() -> InkBooster:
	var cards: Array = []
	for i in BOOSTER.size():
		cards.append({"card": BOOSTER[i], "rarity": "common" if i < 11 else ("uncommon" if i < 14 else "rare"), "new": true})
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return InkBooster.play(host, cards, {"R": 30, "G": 30})


## No later card of the fan lies over any part of a seal's wax, and the
## seal is on the screen.
func _assert_seals_whole(stage: InkBooster, where: String) -> void:
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for i in stage._cards.size():
		var seal := stage._cards[i].get_node_or_null("NewSeal_%d" % i) as InkDrawing.NewSeal
		assert_not_null(seal, "%s: card %d wears its seal" % [where, i])
		if seal == null: continue
		var to_canvas := seal.get_global_transform_with_canvas()
		var middle := seal.size * 0.5
		assert_true(view.has_point(to_canvas * middle), "%s: seal %d is on the screen" % [where, i])
		var covered := -1
		for j in range(i + 1, stage._cards.size()):
			var later: Control = stage._cards[j]
			var from_canvas := later.get_global_transform_with_canvas().affine_inverse()
			var box := Rect2(Vector2.ZERO, later.size)
			for step in 9:
				var point := middle if step == 8 else middle + Vector2.from_angle(TAU * step / 8.0) * seal.radius
				if box.has_point(from_canvas * (to_canvas * point)): covered = j
		assert_eq(covered, -1, "%s: the seal of card %d (%s) lies under card %d" % [where, i, BOOSTER[i], covered])


func test_every_seal_of_the_fan_is_seen_whole_sideways_and_upright() -> void:
	for size: Vector2i in [Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(720, 1280), Vector2i(720, 1560)]:
		await _canvas(size)
		var stage := _booster()
		await _frames(1)
		stage.show_all()
		await _frames(2)
		assert_eq(stage.stage, InkBooster.Stage.DONE)
		_assert_seals_whole(stage, "all shown %s" % size)
		stage.close()
		await _frames(1)


func test_a_seal_is_whole_from_the_turn_of_its_card() -> void:
	for size: Vector2i in [Vector2i(1280, 800), Vector2i(720, 1280)]:
		await _canvas(size)
		var stage := _booster()
		await _frames(1)
		stage.advance()
		stage.finish_tear()
		for i in 14: stage.turn_next()
		for i in stage._shown.size(): stage._shown[i] = 1.0 if i < 14 else 0.0
		stage._lay_out()
		await _frames(2)
		assert_eq(stage.stage, InkBooster.Stage.FAN)
		assert_eq(stage.turned, 14)
		assert_null(stage._cards[14].get_node_or_null("NewSeal_14"), "%s: a card not turned yet wears none" % size)
		stage._cards.resize(14)   # the fourteen turned, as the helper reads them
		_assert_seals_whole(stage, "turned one by one %s" % size)
		stage.close()
		await _frames(1)


func test_the_seal_stands_on_the_top_edge_at_the_left() -> void:
	await _canvas(Vector2i(1280, 800))
	var stage := _booster()
	await _frames(1)
	stage.show_all()
	await _frames(2)
	var seal := stage._cards[3].get_node("NewSeal_3") as InkDrawing.NewSeal
	var middle := seal.position + seal.size * 0.5   # in the card's own units
	assert_almost_eq(middle.y, -18.0, 0.5, "over the top edge, its foot on the card")
	assert_between(middle.x, InkDrawing.CARD_SIZE.x * 0.2, InkDrawing.CARD_SIZE.x * 0.35, "a quarter of the way in")
	stage.close()
	await _frames(1)


func test_the_card_lifted_out_keeps_its_seal_on_the_corner() -> void:
	await _canvas(Vector2i(1280, 800))
	var stage := _booster()
	await _frames(1)
	stage.advance()
	stage.finish_tear()
	for i in 15: stage.turn_next()
	await _frames(1)
	var lifted := stage.find_child("LiftedCard", true, false) as Control
	assert_not_null(lifted)
	var seal := lifted.get_node_or_null("NewSeal") as Control
	assert_not_null(seal, "the lifted card wears its seal")
	assert_gt(seal.position.x, InkDrawing.CARD_SIZE.x * 0.5, "on its top right, where nothing covers it")
	stage.close()
	await _frames(1)
